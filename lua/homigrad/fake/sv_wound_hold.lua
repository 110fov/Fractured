-- Hands that go to the place that was hit, and stay on it while the body moves.
--
-- Only while somebody stumbles or lies on the floor, never while they stand. Every
-- hit is kept as a bone and a spot on it, seen from that bone. The pose of the body
-- is worked out by whoever moves it (hg_stumble.lua, sv_floor_pain.lua, the neck
-- cut); this only bends the arms of that pose towards the wounds.
--
-- hg.WoundHold.Note(ply, part, spot, power, o)   remember a wound (hits do it by themselves)
-- hg.WoundHold.Arms(body, ang, k, o)             put free hands on wounds, last thing before
--                                                BodyDrive.Follow. o.neck: both hands are on the
--                                                throat, one may leave for something newer
--                                                o.busy = {R = true}: this hand is needed elsewhere
-- hg.WoundHold.Claim(rag, side)                  the wound this hand is on, or nil
-- hg.WoundHold.Worst(ply)                        the wound that counts most, or nil
--
-- hg_wound_hold 0/1

hg = hg or {}
hg.WoundHold = hg.WoundHold or {}
local WH = hg.WoundHold
WH.hands = WH.hands or setmetatable({}, { __mode = "k" }) -- [rag] = what each hand is doing
local hands = WH.hands

local cvOn = CreateConVar("hg_wound_hold", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "People who stumble or lie on the floor hold their wounds", 0, 1)

local IsValid, CurTime = IsValid, CurTime
local clamp, exp, sin, abs, max, min, sqrt, rand, random = math.Clamp, math.exp, math.sin, math.abs, math.max, math.min, math.sqrt, math.Rand, math.random
local NOANG = Angle(0, 0, 0)
local function Near(dt, rate) return 1 - exp(-dt * rate) end
local function Flat(v, axis) return v - axis * v:Dot(axis) end
local function Smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local PART = {
	["ValveBiped.Bip01_Pelvis"] = "pelvis", ["ValveBiped.Bip01_Spine"] = "spine", ["ValveBiped.Bip01_Spine1"] = "spine",
	["ValveBiped.Bip01_Spine2"] = "spine", ["ValveBiped.Bip01_Spine4"] = "spine", ["ValveBiped.Bip01_Neck1"] = "head", ["ValveBiped.Bip01_Head1"] = "head",
}
for key, name in pairs({ up = "UpperArm", fo = "Forearm", ha = "Hand", th = "Thigh", ca = "Calf", ft = "Foot" }) do
	PART["ValveBiped.Bip01_R_" .. name], PART["ValveBiped.Bip01_L_" .. name] = key .. "R", key .. "L"
end
WH.Part = PART

---------------------------------------------------------------------------
-- wounds
---------------------------------------------------------------------------
local KEEP = 6
-- power: about 0.3 for a punch, 1 for a bullet. o: blunt (forgotten soon), stump, secs
function WH.Note(ply, key, spot, power, o)
	if not IsValid(ply) or not key then return end
	o = o or {}
	local now = CurTime()
	local list = ply.hgHoldWounds or {}
	ply.hgHoldWounds = list
	-- one bullet reports itself several times, and a second cut beside the first is one place to hold
	for _, w in ipairs(list) do
		if w.key == key and not w.stump and (now - w.at < 0.1 or (w.spot - spot):LengthSqr() < 16) then
			w.power, w.at = min(max(w.power, power) + (now - w.at < 0.1 and 0 or 0.15), 1.6), now
			w.blunt = w.blunt and o.blunt
			w.secs = max(w.secs, o.secs or 0)
			return w
		end
	end
	local w = { key = key, spot = spot, power = power, at = now, blunt = o.blunt, stump = o.stump, secs = o.secs or (o.blunt and rand(2.2, 4) or 45) }
	list[#list + 1] = w
	if #list > KEEP then
		local low
		for i, v in ipairs(list) do
			if not v.stump and (not low or v.power < list[low].power) and v ~= w then low = i end
		end
		table.remove(list, low or 1)
	end
	return w
end

-- the newest pulls hardest, then the worst
local function Score(w, now)
	local age = now - w.at
	if age > w.secs then return 0 end
	if w.stump then return 3 end
	local fade = 1 - Smooth((age - w.secs * 0.6) / (w.secs * 0.4))
	return (w.power * (0.55 + 0.45 * exp(-age / 9)) + 0.55 * exp(-age / 2.5)) * fade
end

local function Tidy(ply, now)
	local list = ply.hgHoldWounds
	if not list then return end
	for i = #list, 1, -1 do
		if now - list[i].at > list[i].secs then table.remove(list, i) end
	end
	if #list == 0 then ply.hgHoldWounds = nil return end
	return list
end

function WH.Worst(ply)
	local now, best, top = CurTime(), nil, 0
	for _, w in ipairs(IsValid(ply) and ply.hgHoldWounds or {}) do
		local s = Score(w, now)
		if s > top then best, top = w, s end
	end
	return best, top
end

function WH.Forget(ply, stumps)
	local list = IsValid(ply) and ply.hgHoldWounds
	if not list then return end
	if not stumps then ply.hgHoldWounds = nil return end
	for i = #list, 1, -1 do if list[i].stump then table.remove(list, i) end end
end

hook.Add("HomigradDamage", "hg_wound_hold", function(victim, dmgInfo, hitgroup, ent)
	if not IsValid(victim) or not dmgInfo or not cvOn:GetBool() then return end
	local ply = victim:IsPlayer() and victim or hg.RagdollOwner and hg.RagdollOwner(victim)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
	local dmg = hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage()
	if not dmg or dmg < 3 then return end
	local bullet = dmgInfo:IsBulletDamage() or dmgInfo:IsDamageType(DMG_BUCKSHOT)
	local cut = dmgInfo:IsDamageType(DMG_SLASH)
	if not bullet and not cut and not dmgInfo:IsDamageType(DMG_CLUB + DMG_CRUSH + DMG_BLAST) then return end

	local char = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or IsValid(ent) and (ent:IsRagdoll() or ent:IsPlayer()) and ent or ply
	local pos = dmgInfo:GetDamagePosition()
	if not pos or pos:DistToSqr(char:WorldSpaceCenter()) > 90 * 90 then return end
	local phys = hg.HitPhysBone and hg.HitPhysBone(char, pos, hitgroup)
	local bone = phys and char:TranslatePhysBoneToBone(phys)
	local key = bone and bone >= 0 and PART[char:GetBoneName(bone) or ""]
	if not key then return end
	local at, ang = char:GetBonePosition(bone)
	if not at then return end
	local spot = WorldToLocal(pos, NOANG, at, ang)
	if spot:LengthSqr() > 26 * 26 then return end
	local power = bullet and 0.75 + dmg / 90 or cut and 0.6 + dmg / 70 or 0.25 + dmg / 80
	WH.Note(ply, key, spot, min(power, 1.4), { blunt = not bullet and not cut })
end)

---------------------------------------------------------------------------
-- where a hand can take hold: on the skin, on a side the arm gets to
---------------------------------------------------------------------------
local THICK = { up = 2.6, fo = 2.1, ha = 1.6, th = 4.4, ca = 3, ft = 2.4 }

-- both in the axes of the part; second: which way the skin faces there
local function Surface(body, w)
	local key, s = w.key, w.spot
	if key == "spine" then -- x up, y front, z left
		local x, y, z = clamp(s.x, -4, 9), s.y, clamp(s.z, -7, 7)
		-- between the shoulder blades nobody gets to: over the shoulder, or round the side
		if y < 0 then
			if x > 1 then y, z = 2.5, (z >= 0 and 1 or -1) * max(abs(z), 5) else y = max(y, -2.5) z = (z >= 0 and 1 or -1) * max(abs(z), 5) end
		end
		local n = sqrt((y / 5.4) ^ 2 + (z / 7.6) ^ 2)
		if n < 0.05 then y, z, n = 1, 0, 1 / 5.4 end
		local p = Vector(x, y / n, z / n)
		return p, Vector(0, p.y / 29, p.z / 58):GetNormalized()
	elseif key == "pelvis" then -- x left, y up, z front
		local x, z = clamp(s.x, -6.5, 6.5), max(s.z, -2)
		local n = sqrt((x / 7) ^ 2 + (z / 5.4) ^ 2)
		if n < 0.05 then x, z, n = 0, 1, 1 / 5.4 end
		local p = Vector(x / n, clamp(s.y, -3, 6), z / n)
		return p, Vector(p.x / 49, 0, p.z / 29):GetNormalized()
	elseif key == "head" then -- x up, y back, z right
		if s.x < 0.5 then return Vector(-1, -2.2, clamp(s.z, -2, 2)), Vector(0, -1, clamp(s.z, -2, 2) * 0.3):GetNormalized() end
		local mid = Vector(3.5, -0.5, 0)
		local out = Vector(s.x, min(s.y, 1.5), s.z) - mid
		if out:LengthSqr() < 0.5 then out = Vector(0.4, -1, 0.4) end
		out:Normalize()
		return mid + out * 4.6, out
	end
	local kind, side = string.sub(key, 1, 2), string.sub(key, 3) == "L" and 1 or -1
	local long = kind == "up" and body.upper or kind == "fo" and body.fore or kind == "th" and body.thigh or kind == "ca" and body.calf or 4
	local x = w.stump and long - 0.8 or clamp(s.x, 1.5, long - 1.5)
	-- a shin is out of reach on two legs: the knee has to do
	if kind == "ca" then x = min(x, 6) elseif kind == "ft" then x = 2 end
	local out = Vector(0, s.y, s.z)
	if out:LengthSqr() < 0.3 then out = Vector(0, 1, side * 0.6) end
	out:Normalize()
	if kind == "th" or kind == "ca" then
		-- the inside and the back of a leg are held from the front and the outside
		out = Vector(0, -abs(out.y) - 0.35, side * max(out.z * side, 0.15))
		out:Normalize()
	end
	return Vector(x, 0, 0) + out * (THICK[kind] or 3), out
end

-- which hand for which wound: how badly it suits, nil = it can't
local function Suits(w, side)
	local key = w.key
	local kind, own = string.sub(key, 1, 2), string.sub(key, 3)
	if kind == "up" or kind == "fo" or kind == "ha" then
		if own == side then return end
		return 0
	elseif kind == "th" or kind == "ca" or kind == "ft" then
		return own == side and 0 or 0.45
	end
	local s = side == "L" and 1 or -1
	if key == "spine" then
		local z = w.spot.z * s -- + on the side of this hand
		-- nobody can hold their own shoulder
		if w.spot.x > 3 and z > 4.2 then return end
		return w.spot.x > 0 and clamp(z * 0.06, -0.2, 0.3) or clamp(-z * 0.06, -0.2, 0.4)
	elseif key == "pelvis" then return clamp(-w.spot.x * s * 0.06, -0.2, 0.4)
	end
	return clamp(w.spot.z * s * 0.1, -0.2, 0.4) -- head: z is to the right
end

local ARMS = { L = "larm", R = "rarm" }
local GRAB = { L = { IN_ATTACK, IN_SPEED, "ConsLH" }, R = { IN_ATTACK2, IN_WALK, "ConsRH" } }
local EMPTY = { weapon_hands_sh = true, weapon_hg_coolhands = true }

-- can this hand do anything at all
local function Usable(ply, rag, side)
	local org, arm = ply.organism, ARMS[side]
	if not org or org[arm .. "amputated"] or (org[arm] or 0) >= 1 or org[arm .. "dislocation"] then return false end
	local keys = GRAB[side]
	if ply:KeyDown(keys[1]) or ply:KeyDown(keys[2]) or IsValid(rag[keys[3]]) then return false end
	if side == "R" then
		local wep = ply:GetActiveWeapon()
		if IsValid(wep) and not EMPTY[wep:GetClass()] then return false end
	end
	return true
end
WH.Usable = Usable

---------------------------------------------------------------------------
-- who takes what, looked at a few times a second
---------------------------------------------------------------------------
local function Choose(st, ply, rag, now, o)
	local list = Tidy(ply, now)
	local L, R = st.L, st.R
	local old = { L = L.wound, R = R.wound }
	L.wound, R.wound = nil, nil
	if not list or not cvOn:GetBool() then return end
	if hg.BrainOverNeck and hg.BrainOverNeck(ply.organism) then return end

	local can, any = {}, false
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		can[side] = not (o.busy and o.busy[side]) and Usable(ply, rag, side) or nil
		any = any or can[side]
	end
	if not any then return end

	-- what is worth letting go of the throat for: newer than the cut, and not a scratch
	-- (org.hgNeckSlashAt is kept fresh for as long as the cut lasts, so not that one)
	local since = o.neck and (ply.ZC_Neck and ply.ZC_Neck.start or 0) + 0.25 or -1
	local function Best(side, skip)
		local best, top
		for _, w in ipairs(list) do
			local bad = w ~= skip and Suits(w, side)
			if bad and o.neck and (w.at < since or w.key == "head" or w.power < 0.5 or now - w.at > (w.stump and 99 or 9)) then bad = nil end
			if bad then
				local s = Score(w, now) - bad * 0.5
				if old[side] == w then s = s + 0.18 end -- don't dither
				if s > 0.12 and (not top or s > top) then best, top = w, s end
			end
		end
		return best, top
	end

	local wr, sr, wl, sl
	if can.R then wr, sr = Best("R") end
	if can.L then wl, sl = Best("L") end
	if wr and wr == wl then
		-- the hand that suits it better takes it, the other one helps or takes the next
		local first = sr >= sl and "R" or "L"
		local other = first == "R" and "L" or "R"
		if (o.neck and not wr.stump) then
			if first == "R" then wl = nil else wr = nil end
		else
			local w = wr
			local nextW, s2 = Best(other, w)
			local help = (w.stump or w.power > 0.85 and w.key ~= "head") and Suits(w, other) ~= nil
			local pick = nextW and (s2 > 0.55 or not help) and nextW or help and w or nil
			if other == "R" then wr = pick else wl = pick end
		end
	elseif o.neck and wr and wl then
		if sr >= sl then wl = nil else wr = nil end
	end
	R.wound, L.wound = wr, wl
	R.second = wr ~= nil and wr == wl and (sr or 0) < (sl or 0)
	L.second = wr ~= nil and wr == wl and not R.second
end

function WH.Claim(rag, side)
	local st = hands[rag]
	return st and CurTime() - st.at < 0.2 and st[side].wound or nil
end

---------------------------------------------------------------------------
-- the arms
---------------------------------------------------------------------------
local function Frame(body, ang, key)
	local part = body.parts[key]
	if not part then return end
	-- a limp part hangs where it hangs, whatever the pose says
	if part.limp or not ang[key] then return part.phys:GetPos(), part.phys:GetAngles() end
	return body.pos[key], ang[key]
end

local function HurtArm(st)
	for i = 1, 2 do
		local hold, own = st[i == 1 and "R" or "L"], i == 1 and "L" or "R"
		local w = hold.wound
		if w and string.sub(w.key, 3) == own then
			local kind = string.sub(w.key, 1, 2)
			if kind == "up" or kind == "fo" or kind == "ha" then return own, hold, w end
		end
	end
end

function WH.Arms(body, ang, k, o)
	local rag = body.rag
	local ply = rag.ply
	if not IsValid(ply) then ply = hg.RagdollOwner and hg.RagdollOwner(rag) end
	if not IsValid(ply) or not ply.organism then return end
	o = o or {}
	local now, tick = CurTime(), engine.TickCount()
	local st = hands[rag]
	if not st then
		if not ply.hgHoldWounds then return end
		st = { R = { on = 0 }, L = { on = 0 }, at = now, next = 0, seed = rand(0, 50), hurt = 0 }
		hands[rag] = st
	end
	local dt = clamp(now - st.at, 0, 0.1)
	st.at = now
	if now >= st.next then
		st.next = now + 0.12
		Choose(st, ply, rag, now, o)
	end
	if o.busy then
		if o.busy.R then st.R.wound = nil end
		if o.busy.L then st.L.wound = nil end
	end
	if not st.R.wound and not st.L.wound and st.R.on < 0.01 and st.L.on < 0.01 and st.hurt < 0.01 then return end

	local BD, P = hg.BodyDrive, body.parts
	local pos = BD.Place(body, body.pos and body.pos.pelvis or P.pelvis.phys:GetPos(), ang)
	local sAt, sAng = pos.spine, ang.spine or P.spine.phys:GetAngles()
	local up, front, left = sAng:Forward(), -sAng:Right(), sAng:Up()

	-- the arm that was hit is kept in front of the belly, for the other one to hold
	local own, by = HurtArm(st)
	st.hurt = st.hurt + ((own and by.on > 0.05 and 1 or 0) - st.hurt) * Near(dt, 5)
	st.hurtSide = own or st.hurtSide
	if st.hurtSide and st.hurt > 0.02 and P["up" .. st.hurtSide] and not (o.busy and o.busy[st.hurtSide]) then
		local side = st.hurtSide
		local s = side == "L" and 1 or -1
		local a = st.hurt
		local shoulder = pos["up" .. side]
		local wrist = sAt - up * (4.5 + 0.5 * sin(now * 2.1 + st.seed)) + front * 9 + left * (s * 0.8)
		if ang["fo" .. side] and pos["ha" .. side] then wrist = LerpVector(a, pos["ha" .. side], wrist) end
		BD.Arm(body, ang, side, shoulder, wrist, left * (s * 0.55) - up * 0.8, -front * 0.4 - up * 0.3 - left * (s * 0.6))
		for _, part in ipairs({ "up", "fo", "ha" }) do
			local id = part .. side
			k[id] = max(k[id] or 0, 0.42 * a * (o.strong or 1) * ((ply.organism[ARMS[side]] or 0) >= 1 and 0.35 or 1))
		end
		pos = BD.Place(body, pos.pelvis, ang, side == "R" and 4 or 7, side == "R" and 6 or 9)
	end

	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local h = st[side]
		local w = h.wound
		local upper = P["up" .. side]
		if w and P[w.key] and upper then
			local s = side == "L" and 1 or -1
			local at, wAng = Frame(body, ang, w.key)
			local spot, outL = Surface(body, w)
			local on = LocalToWorld(spot, NOANG, at, wAng)
			local out = LocalToWorld(outL, NOANG, vector_origin, wAng)
			local axis = wAng:Forward()
			local kind = string.sub(w.key, 1, 2)
			local limb = kind == "up" or kind == "fo" or kind == "th" or kind == "ca"
			local shoulder = pos["up" .. side]
			-- presses, slackens, presses again
			local squeeze = 0.5 + 0.5 * sin(now * 2.6 + st.seed + s)
			on = on + out * (0.35 - 0.7 * squeeze)
			if w.stump and limb then
				-- both hands round the end of it
				on = on + left * (s * 2.4) - axis * (h.second and 2.6 or 0.4)
				out = (out + left * (s * 1.4)):GetNormalized()
			elseif h.second then
				if limb then on = on - axis * 3.6 else on = on + out * 1.3 + left * (s * 1.8) - up end
			end
			local fingers = Flat(on - shoulder, out)
			if limb then
				-- round the limb, not along it
				local round = axis:Cross(out)
				if round:Dot(fingers) < 0 then round = -round end
				if fingers:LengthSqr() > 0.01 then fingers:Normalize() end
				fingers = fingers * 0.45 + round
			end
			if fingers:LengthSqr() < 0.01 then fingers = Flat(up, out) end
			fingers:Normalize()
			local wrist = on + out * 1.7 - fingers * 3.3
			local goal = WorldToLocal(wrist, NOANG, sAt, sAng)
			if not h.at then
				-- starts from where the hand really is
				local hand = P["ha" .. side]
				h.at = WorldToLocal(hand and hand.phys:GetPos() or wrist, NOANG, sAt, sAng)
				h.v = Vector(0, 0, 0)
			end
			-- a hand has weight: it swings over to the wound and settles on it
			for _ = 1, 2 do
				h.v = h.v + ((goal - h.at) * 115 - h.v * 16.5) * (dt * 0.5)
				h.at = h.at + h.v * (dt * 0.5)
			end
			h.fingers, h.palm = fingers, -out
			-- across the chest the elbow stays down in front, else it points away from the body
			local cross = clamp(-goal.z * s / 6, 0, 1)
			h.pole = left * (s * (0.8 - 0.75 * cross)) - up * (0.55 + 0.35 * cross) + front * (0.1 + 0.4 * cross)
			h.on = min(h.on + dt / 0.28, 1)
		else
			h.on = max(h.on - dt / 0.35, 0)
			if h.on <= 0 then h.at = nil end
		end

		if h.on > 0.01 and h.at and upper then
			local a = Smooth(h.on)
			local shoulder = pos["up" .. side]
			local wrist = LocalToWorld(h.at, NOANG, sAt, sAng)
			-- round the ribs, not through them
			local reach = Smooth((wrist - (P["ha" .. side] and P["ha" .. side].phys:GetPos() or wrist)):Length() / 12)
			wrist = wrist + front * (3.2 * reach * clamp(-h.at.y / 5 + 1.2, 0, 1))
			if ang["fo" .. side] and pos["ha" .. side] then wrist = LerpVector(a, pos["ha" .. side], wrist) end
			BD.Arm(body, ang, side, shoulder, wrist, h.pole, h.palm, h.fingers)
			local strong = (o.strong or 1) * 0.6
			for _, part in ipairs({ "up", "fo", "ha" }) do
				local id = part .. side
				k[id] = Lerp(a, k[id] or 0, strong * (part == "ha" and 0.85 or 1))
			end
			pos = BD.Place(body, pos.pelvis, ang, i == 1 and 4 or 7, i == 1 and 6 or 9)
		end
	end
	WH.Grip(rag, st)
end

-- how much the body bends for it: to the left, forward, 0..1 each, for whoever poses it
function WH.Bend(rag)
	local st = hands[rag]
	if not st then return 0, 0 end
	local fw, sd = 0, 0
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local h = st[side]
		local w = h.wound
		if w and h.on > 0 then
			local kind = string.sub(w.key, 1, 2)
			local s = string.sub(w.key, 3) == "L" and 1 or -1
			if kind == "th" then fw, sd = max(fw, 0.45 * h.on), s * 0.35 * h.on
			elseif kind == "ca" or kind == "ft" then fw, sd = max(fw, 0.8 * h.on), s * 0.45 * h.on
			elseif w.key == "pelvis" or w.key == "spine" and w.spot.x < 1 then fw = max(fw, 0.4 * h.on)
			else fw = max(fw, 0.15 * h.on) end
		end
	end
	return fw, sd
end

-- fingers close while the hand is on something; only sent when it changes
function WH.Grip(rag, st)
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local shut = st[side].wound ~= nil and st[side].on > 0.6
		if st[side].shut ~= shut then
			st[side].shut = shut
			for f = 1, 4 do
				for j = 0, 1 do
					local bone = rag:LookupBone("ValveBiped.Bip01_" .. side .. "_Finger" .. f .. (j == 0 and "" or "1"))
					if bone then rag:ManipulateBoneAngles(bone, Angle(0, shut and (j == 0 and -24 or -38) or 0, 0)) end
				end
			end
		end
	end
end

function WH.Release(rag)
	local st = hands[rag]
	if not st then return end
	st.R.wound, st.L.wound = nil, nil
	if IsValid(rag) then WH.Grip(rag, st) end
	hands[rag] = nil
end

hook.Add("Fake Up", "hg_wound_hold", function(_, rag) if IsValid(rag) then WH.Release(rag) end end)
hook.Add("PlayerDeath", "hg_wound_hold", function(ply) ply.hgHoldWounds = nil end)
hook.Add("PlayerSpawn", "hg_wound_hold", function(ply)
	if not OverrideSpawn then ply.hgHoldWounds = nil end -- getting up is a spawn as well
end)
hook.Add("Org Clear", "hg_wound_hold", function(org)
	local ply = org.owner
	if IsValid(ply) and ply:IsPlayer() then ply.hgHoldWounds = nil end
end)
