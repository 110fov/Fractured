-- Going through somebody's pockets: the one who searches has them by the clothes at the
-- chest. The upper body is pulled up off the floor and closer, held there while the loot
-- screen is open, tugged at when something comes out, and let down again.
-- Started and stopped by sv_inventory.lua (LootGrab / SetLooting), the arms that go with it
-- are in hud/cl_frac_loot_menu.lua. hg_loot_pull 0: held the old way.

hg = hg or {}

-- where on a body a thing is looked for (numbers: SPOTS in cl_frac_loot_menu.lua)
local HIPS, BELLY, CHEST, POCKET_R, POCKET_L, HEAD = 1, 2, 3, 4, 5, 10
local LONG = { ar2 = true, smg = true, shotgun = true, rpg = true, crossbow = true, physgun = true, melee2 = true }
local ON_HEAD = { head = true, face = true, ears = true }

function hg.LootSpot(tab, key)
	if tab == "Armor" then return ON_HEAD[key] and HEAD or CHEST end
	if tab == "Attachments" then return CHEST end
	if tab == "Ammo" then return HIPS end
	key = tostring(key)
	local wep = weapons.GetStored(key)
	if wep and LONG[wep.HoldType or ""] then return BELLY end
	-- always the same pocket for the same thing
	local n = #key + (string.byte(key, -1) or 0)
	return n % 3 == 0 and POCKET_L or n % 3 == 1 and POCKET_R or HIPS
end

if CLIENT then return end

local cvOn = CreateConVar("hg_loot_pull", "1", FCVAR_ARCHIVE, "Pull somebody up by the chest while searching them", 0, 1)

local IN, OUT = 0.9, 1.1       -- seconds to pull up / to let down
local AWAY, HIGH = 25, 27      -- where the chest is held: in front of you, above the hips
local DRAG = 28                -- the body never comes further along the floor than this
local pulls = {}               -- [body] = what is going on with it

local function Ease(x)
	x = math.Clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function PhysOf(body, name)
	local b = body:LookupBone("ValveBiped.Bip01_" .. name)
	local pb = b and body:TranslateBoneToPhysBone(b)
	local phys = pb and pb >= 0 and body:GetPhysicsObjectNum(pb)
	return IsValid(phys) and phys or nil
end

-- true: this body is taken hold of (or already is, by somebody else: hands off)
function hg.LootPullStart(ply, body)
	if not cvOn:GetBool() or not IsValid(body) or not body:IsRagdoll() then return false end
	local p = pulls[body]
	if p then
		if p.ply ~= ply and not p.out and IsValid(p.ply) then return true end
		-- taken hold of again while it was going down
		p.back = p.w or 0
		p.ply, p.out, p.born = ply, nil, CurTime()
		ply.fracLootPull = body
		ply:SetNWBool("FracLootPull", true)
		return true
	end
	local chest, hips = PhysOf(body, "Spine2"), PhysOf(body, "Pelvis")
	if not chest or not hips or chest == hips or not chest:IsMotionEnabled() then return false end
	local lay = chest:GetPos() - hips:GetPos()
	lay.z = 0
	if lay:LengthSqr() < 9 then lay = body:GetPos() - ply:GetPos() lay.z = 0 end
	lay:Normalize()
	pulls[body] = {
		ply = ply, born = CurTime(), back = 0, lay = lay, chest = chest, hips = hips,
		len = math.Clamp(chest:GetPos():Distance(hips:GetPos()), 8, 24), from = hips:GetPos(), bad = 0,
		legs = { PhysOf(body, "R_Thigh") or NULL, PhysOf(body, "L_Thigh") or NULL },
		-- what hangs on the chest comes along, but the head and the arms stay limp
		limp = { { PhysOf(body, "Head1"), 0.72 }, { PhysOf(body, "R_UpperArm"), 0.6 }, { PhysOf(body, "L_UpperArm"), 0.6 } },
	}
	ply.fracLootPull = body
	ply:SetNWBool("FracLootPull", true)
	body:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 58, math.random(90, 100))
	return true
end

function hg.LootPullStop(ply)
	local body = ply.fracLootPull
	ply.fracLootPull = nil
	if ply:GetNWBool("FracLootPull", false) then ply:SetNWBool("FracLootPull", false) end
	local p = body and pulls[body]
	if p and p.ply == ply and not p.out then p.out, p.high = CurTime(), p.w or 0 end
end

-- something is pulled out of / pushed into a pocket. False: nobody has hold of it
function hg.LootPullTug(body, strength)
	local p = pulls[body]
	if not p or p.out then return false end
	p.tug, p.hard = CurTime(), math.Clamp(strength or 1, 0.3, 1.2)
	return true
end

local function Hold(body, p, now, dt)
	local ply = p.ply
	if not p.out then
		if not IsValid(ply) then
			p.out, p.high = now, p.w or 0
		elseif not ply:Alive() or IsValid(ply.FakeRagdoll) or ply.organism and ply.organism.otrub
			or p.chest:GetPos():DistToSqr(ply:GetPos()) > 95 * 95 or p.bad > 12
			-- on the way up by themselves
			or p.hips:GetPos().z - p.from.z > 16 then
			hg.LootPullStop(ply)
		end
	end
	local w
	if p.out then
		w = p.high * (1 - Ease((now - p.out) / OUT))
		if now - p.out >= OUT then return false end
	else
		w = p.back + (1 - p.back) * Ease((now - p.born) / IN)
	end
	p.w = w

	local chest, hips = p.chest, p.hips
	if not IsValid(chest) or not IsValid(hips) then return false end
	local at, base = chest:GetPos(), hips:GetPos()
	-- caught on something: rather let it slip than stretch it
	local apart = at:Distance(base)
	if apart > p.len * 1.45 then p.bad = p.bad + 1 return true end
	p.bad = math.max(p.bad - 0.2, 0)

	local g = -physenv.GetGravity().z * dt
	chest:AddVelocity(Vector(0, 0, g * 0.9 * w))
	for _, l in ipairs(p.limp) do
		if IsValid(l[1]) then l[1]:AddVelocity(Vector(0, 0, g * l[2] * w)) end
	end

	local goal
	if IsValid(ply) and not p.out then
		local me = ply:GetPos()
		local dir = Vector(base.x + at.x - me.x * 2, base.y + at.y - me.y * 2, 0)
		if dir:LengthSqr() < 4 then dir = ply:GetForward() dir.z = 0 end
		dir:Normalize()
		-- (from where they lay at first: else the body wanders off round you)
		p.dir = p.dir and LerpVector(math.min(dt * 0.4, 1), p.dir, dir) or dir
		p.dir:Normalize()
		dir = p.dir
		goal = me + dir * AWAY
		goal.z = base.z + HIGH
		-- tugged at while something is worked out of a pocket, a little while searching
		local t = p.tug and now - p.tug or 9
		if t < 0.5 then
			local k = math.sin(t / 0.5 * math.pi) ^ 2 * p.hard
			goal = goal - dir * (5 * k) + Vector(0, 0, 2.5 * k)
		end
		if ply:GetNWBool("FracLootDig", false) then
			goal = goal + dir:Cross(vector_up) * (math.sin(now * 7) * 0.9) - dir * (0.8 + 0.8 * math.sin(now * 5.3))
		end
		-- the rest of it slides after the chest, slowly and not far
		-- (and the hips never end up under you)
		local side = dir:Cross(vector_up)
		local gap = math.min((at - me):Dot(dir) - AWAY - 2, (base - me):Dot(dir) - AWAY)
		local off = math.Clamp((base - me):Dot(side) * -2, -18, 18) * w - hips:GetVelocity():Dot(side)
		hips:AddVelocity(side * math.Clamp(off, -500 * dt, 500 * dt))
		local close = AWAY - 3 - (base - me):Dot(dir)
		if close > 0 then
			local push = math.min(close * 3, 22) * w - hips:GetVelocity():Dot(dir)
			if push > 0 then hips:AddVelocity(dir * math.min(push, 700 * dt)) end
		end
		local moved = Vector(base.x - p.from.x, base.y - p.from.y, 0)
		if gap > 0 and (moved:LengthSqr() < DRAG * DRAG or moved:Dot(dir) > 0) then
			local have = hips:GetVelocity():Dot(-dir)
			local want = math.min(gap * 3, 26) * w
			if have < want then
				local pull = -dir * math.min(want - have, 1000 * dt)
				hips:AddVelocity(pull)
				for _, leg in ipairs(p.legs) do if IsValid(leg) then leg:AddVelocity(pull * 0.7) end end
			end
		end
		p.goal = goal - base
	elseif p.goal then
		-- let down: back onto the floor the way they lay
		local k = p.high > 0.05 and w / p.high or 0
		goal = base + p.goal * k + p.lay * (HIGH * (1 - k))
	else
		return true
	end

	-- an upper body only turns about its hips
	local off = goal - base
	off.z = math.max(off.z, 1)
	off:Normalize()
	goal = base + off * p.len
	local want = (goal - at) * 6
	local speed = want:Length()
	if speed > 55 then want = want * (55 / speed) end
	local add = (want - (chest:GetVelocity() - hips:GetVelocity() * 0.5)) * math.min(dt * 20, 1)
	local most = 2200 * dt
	local len = add:Length()
	if len > most then add = add * (most / len) end
	if p.out then w = math.max(w, 0.25) end -- (enough to tip over)
	chest:AddVelocity(add * w)
	-- (they hang on it: without a share of it they hold it down)
	for _, l in ipairs(p.limp) do
		if IsValid(l[1]) then l[1]:AddVelocity(add * (0.55 * w)) end
	end
	chest:Wake()
	return true
end

hook.Add("Think", "hg_loot_pull", function()
	if not next(pulls) then return end
	local now = CurTime()
	for body, p in pairs(pulls) do
		local dt = math.Clamp(now - (p.at or now), 0, 0.05)
		p.at = now
		if not IsValid(body) or dt > 0 and not Hold(body, p, now, dt) then
			pulls[body] = nil
			if IsValid(p.ply) and p.ply.fracLootPull == body then hg.LootPullStop(p.ply) end
		end
	end
end)
