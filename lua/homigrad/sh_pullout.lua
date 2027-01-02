-- Weapons that stay in people, and getting them back out.
--
-- A charged stab or chop can leave the weapon in the body (axes 1 in 10, knives 1 in 50,
-- see STICK), a thrown one stays anyway. It is one thing the whole time: it sits in the
-- body until it is out, and only then is it in somebody's hands again.
--
-- E on it: a small weapon is taken with the right hand while the left one holds the person
-- up by the side; a spear or a big axe is taken with both. Every E is a heave: in to it, then
-- the whole weight thrown back. It comes out a bit, the person is dragged along with it, it
-- hurts them and bleeds. Pulled again too early the grip is not there yet and it hardly
-- moves. E held keeps the strain on it. Walking away lets go of it.
-- Somebody awake holds on to it with both hands and fights it: fake/sv_pullout_victim.lua
-- (the body), cl_pullout_pose.lua (the hands, both faces, the way the one pulling moves).

hg = hg or {}
hg.Pullout = hg.Pullout or {}
local PO = hg.Pullout
local clamp, rand = math.Clamp, math.Rand
local UP = Vector(0, 0, 1)

local B = "ValveBiped.Bip01_"
local X, Y, Z = Vector(1, 0, 0), Vector(0, 1, 0), Vector(0, 0, 1)

-- chance: of staying in after a charged hit. chop: with the edge, not the point.
-- need: about how many good tugs it takes
local KNIFE = { chance = 0.02, need = 4 }
local AXE = { chance = 0.1, need = 5, chop = true }
local BIGAXE = { chance = 0.1, need = 6, chop = true, two = true }
PO.STICK = {
	weapon_melee = KNIFE, weapon_buck200knife = KNIFE, weapon_bayonet = KNIFE, weapon_kabar = KNIFE,
	weapon_kitchenknife = KNIFE, weapon_sogknife = KNIFE, weapon_tridagger = KNIFE, weapon_pocketknife = KNIFE,
	weapon_scalpel = KNIFE, weapon_screwdriver = KNIFE, weapon_hg_scissors = KNIFE,
	weapon_hatchet = AXE, weapon_hatchethmcd = AXE, weapon_tomahawk = AXE,
	weapon_hg_axe = BIGAXE, weapon_hg_fireaxe = BIGAXE, weapon_hg_pickaxe = BIGAXE,
	-- (swords, machetes and whatever else is made for a cut goes through and out again: it does not stay in)
	weapon_hg_spear = { chance = 0.12, need = 6, two = true },
	weapon_hg_spear_pro = { chance = 0.12, need = 6, two = true },
	weapon_hg_spear_knife = { chance = 0.12, need = 6, two = true },
	weapon_hg_pitchfork = { chance = 0.12, need = 7, two = true },
}

-- Made to be thrown: a short smooth blade with nothing to hold it, so it comes out again easily.
-- need: as above, long: seconds of pulling it out of yourself (sh_pull_self.lua; 4.4 for the others)
PO.THROWN = {
	weapon_hg_shuriken = { need = 0.7, long = 1.3 },
	weapon_hg_throwingknife = { need = 1.3, long = 2.2 },
	weapon_tomahawk = { need = 2.6, long = 3.2 },
}
-- (only when it was thrown: a charged chop with the same thing sits as deep as ever)
function PO.Thrown(entry) return not entry.StuckMelee and PO.THROWN[entry.takeent or ""] or nil end

-- The models: a = from the butt to the point / the head, butt, tip and where the blade
-- starts (from) on that line, mid = where the middle of the handle is beside it.
-- Chopped in: e = where the edge looks, head = where it is on the line, reach = how far out
local GEO = {
	["tactical_knife_iw7_wm"] = { a = X, butt = -3.1, from = 4.3, tip = 12.2, mid = Vector(0, 0, -0.4) },
	["buck"] = { a = -X, butt = -2.4, from = 1.9, tip = 8.9 },
	["w_marinebayonet"] = { a = Y, butt = -5.8, from = 1.4, tip = 8.6, mid = Vector(0.15, 0, 0.1) },
	["att_p33_me_tac_knife03_v0"] = { a = -Z, butt = -5.8, from = 1.8, tip = 9.5 },
	["w_sog_knife"] = { a = Z, butt = -4.2, from = 1.1, tip = 6.4 },
	["w_tridagger_dooktr"] = { a = Z, butt = 0.1, from = 9, tip = 19.2, mid = Vector(0, -0.7, 0) },
	["w_knife_swch"] = { a = Z, butt = -3.3, from = 1.6, tip = 4.5 },
	["scalpel_1"] = { a = -Y, butt = -4.6, from = 1.5, tip = 3.6 },
	["screwdriver"] = { a = Z, butt = -2.6, from = 2.3, tip = 7.2 },
	["scissors"] = { a = Z, butt = -1.1, from = 2.9, tip = 6.5 },
	["w_me_hatchet"] = { a = Z, butt = -9.1, tip = 9.3, e = -Y, head = 6.4, reach = 6 },
	["w_hatchet"] = { a = -X, butt = -8.9, tip = 6.8, e = -Y, head = 5, reach = 4.4 },
	["w_tomahawk_thrown"] = { a = X, butt = -9.4, tip = 9.6, e = -Y, head = 7.6, reach = 5.4 },
	["axe"] = { a = -Y, butt = -15.7, tip = 16, e = X, head = 12.4, reach = 4.4 },
	["w_me_axe_fire"] = { a = Z, butt = -15.3, tip = 15.5, e = -Y, head = 12.6, reach = 5.2 },
	["pickaxe01"] = { a = Z, butt = 0, tip = 40.3, e = X, head = 38, reach = 12, deep = 5 },
	["w_me_cleaver"] = { a = Z, butt = -1.3, tip = 12.7, e = -Y, head = 9, reach = 3.7, mid = Vector(1.05, -2.8, 0) },
	["w_me_machete"] = { a = Z, butt = -13.4, tip = 12.6, e = -Y, head = 6, reach = 1.5 },
	["w_gurkha"] = { a = Y, butt = -5.5, tip = 10, e = -Z, head = 6.5, reach = 4.2 },
	["w_knife_machete"] = { a = Z, butt = -3.3, tip = 15.4, e = -Y, head = 11, reach = 8.1, mid = Vector(0.2, 1.9, 0) },
	["w_kf2_katana"] = { a = X, butt = -24.6, tip = 22.2, e = -Z, head = 6, reach = 1.5, mid = Vector(0, 0, 1) },
	["w_zweihander"] = { a = Z, butt = -10, tip = 58.9, e = X, head = 38, reach = 1.1 },
	["dragonslayer"] = { a = Z, butt = 5.8, tip = 98, e = X, head = 64, reach = 6.3, mid = Vector(10.4, 0.4, 0) },
	["spear_wood"] = { a = -Y, butt = -35.4, from = 26, tip = 35.4 },
	["pro_spear"] = { a = -Y, butt = -35.2, from = 26, tip = 35.2 },
	["spear_wood_knife"] = { a = -Y, butt = -35.4, from = 26, tip = 35.4 },
	["w_pitchfork"] = { a = Z, butt = -26.3, from = 23.4, tip = 34.2 },
}

-- measured in the files of the models; these ones are drawn a quarter turn round from that
for _, name in ipairs({ "w_marinebayonet", "w_me_cleaver", "att_p33_me_tac_knife03_v0", "w_knife_machete", "spear_wood", "pro_spear",
	"spear_wood_knife", "scalpel_1", "w_tridagger_dooktr", "w_zweihander", "screwdriver", "w_tomahawk_thrown", "w_kf2_katana",
	"w_gurkha", "w_hatchet", "w_me_machete", "w_me_axe_fire", "w_me_hatchet", "buck" }) do
	local g = GEO[name]
	for _, k in ipairs({ "a", "e", "mid" }) do
		if g[k] then g[k] = Vector(-g[k].y, g[k].x, g[k].z) end
	end
end

function PO.Geo(model)
	return GEO[string.match(string.lower(model or ""), "([^/]+)%.mdl$") or ""]
end

-- how far it has to come before it is free
function PO.Deep(entry)
	local g, k = PO.Geo(entry.model), entry.scale or 1
	local deep = not g and 5 or g.from and math.min((g.tip - g.from) * k * 0.85, 9) or (g.deep or 3) * k
	-- Deliberately braced head strikes stop before the far side. The same depth
	-- drives the held pose, lodged model and distance needed to pull it free.
	if isnumber(entry.EmbedDepth) then deep = math.min(deep, math.max(entry.EmbedDepth, 0.5)) end
	return deep
end

function PO.Can(entry)
	return istable(entry) and not entry.CrossbowBolt and not entry.GlassShard and entry.takeent ~= "weapon_hg_glassshard"
		and entry.takeent ~= "weapon_hg_glassshard_taped"
end

local function BoneOf(body, entry)
	if entry.LodgedBone then
		local b = body:LookupBone(entry.LodgedBone)
		if b then return b end
	end
	return body:TranslatePhysBoneToBone(entry.PhysBoneID or 0)
end

-- the wound, and which way out of it
function PO.Wound(body, entry)
	local b = BoneOf(body, entry)
	local m = b and b >= 0 and body:GetBoneMatrix(b)
	-- (somebody on their feet is bent over it: where it was drawn, not where the animation has it)
	if CLIENT and b == body.hgVicB and FrameNumber() - body.hgVicAt < 4 then m = body.hgVicM end
	if not m then return end
	local pos, ang = LocalToWorld(entry.OffsetPos, entry.OffsetAng, m:GetTranslation(), m:GetAngles())
	local out
	if entry.Into then
		out = -ang:Forward()
	elseif entry.OutDir then
		out = LocalToWorld(entry.OutDir, angle_zero, vector_origin, m:GetAngles())
	else
		out = pos - m:GetTranslation()
	end
	out:Normalize()
	return pos, ang, out, b
end

-- the way a chopped in one hangs out: back to where it was swung from
local function Hang(wang, out)
	local h = -wang:Up() * 0.8 + out * 0.6
	h:Normalize()
	return h
end
PO.Hang = Hang

-- the place on its handle that is nearest to these hands, and the wound
-- (tall: as if standing up)
function PO.Grip(ply, body, entry, tall)
	local wound, wang, out = PO.Wound(body, entry)
	if not wound then return end
	local g, k = PO.Geo(entry.model), entry.scale or 1
	if not g then return wound + out * 5, wound end
	local axis = entry.Chop and g.e and Hang(wang, out) or out
	local len = ((g.head or g.tip) - g.butt) * k
	local chest = tall and ply:GetPos() + UP * 46 or ply:EyePos() - UP * 16
	local grip = wound + axis * clamp((chest - wound):Dot(axis), math.min(entry.Two and 22 or 6, len * 0.5), math.max(len - 8, len * 0.6))
	-- where to stand for it: behind the end of it, or beside it when it points up
	local flat, me = Vector(axis.x, axis.y, 0), chest - grip
	me.z = 0
	me:Normalize()
	-- somebody lying there: beside them, not in them
	if entry.Two and body:IsRagdoll() then
		local p, n = body:LookupBone(B .. "Pelvis"), body:LookupBone(B .. "Neck1") or body:LookupBone(B .. "Head1")
		local a, b = p and body:GetBonePosition(p), n and body:GetBonePosition(n)
		local along = a and b and Vector(b.x - a.x, b.y - a.y, 0) or vector_origin
		if along:Length() > 12 then
			local side = UP:Cross(along:GetNormalized())
			me = (side * (side:Dot(me) < 0 and -1 or 1) + me * 0.3):GetNormalized()
		end
	end
	local l = flat:Length()
	-- (never round to the other side of it)
	if l > 0.1 then flat = flat / l * (clamp((l - 0.45) / 0.4, 0, 1) * clamp(flat:Dot(me) / l + 0.4, 0, 1)) end
	flat = flat + me * (1.02 - flat:Length())
	flat:Normalize()
	return grip, wound, grip + flat * 17
end

function PO.On(ply)
	local body = ply:GetNWEntity("hg_pull_on")
	return IsValid(body) and body or nil
end

-- both hands are busy: standing there, on one knee when the thing is down low
hook.Add("StartCommand", "hg_pullout", function(ply, cmd)
	if not PO.On(ply) then return end
	if SERVER then
		local st = PO.pulls and PO.pulls[ply]
		if st then
			-- (the keys: the steps below are not theirs)
			local moves = cmd:KeyDown(IN_FORWARD) or cmd:KeyDown(IN_BACK) or cmd:KeyDown(IN_MOVELEFT) or cmd:KeyDown(IN_MOVERIGHT)
			st.walk = moves and (st.walk or CurTime()) or nil
			local use = cmd:KeyDown(IN_USE)
			if use and st.use == false then st.tug = true end
			st.use = use
		end
	end
	cmd:ClearMovement()
	-- (a spear, a big axe: over to where both hands reach it)
	local at = ply:GetNWBool("hg_pull_two", false) and ply:GetNWVector("hg_pull_stand")
	-- (once they have come down with it)
	if at and CurTime() - ply:GetNWFloat("hg_pull_start", 0) > 0.55 then
		local to = at - ply:GetPos()
		to.z = 0
		local far = to:Length()
		if far > (ply.hgPullStep and 4 or 9) and far < 140 then
			ply.hgPullStep = true
			to:Normalize()
			local yaw = Angle(0, cmd:GetViewAngles().y, 0)
			local speed = clamp(far * 7, 40, 150)
			cmd:SetForwardMove(to:Dot(yaw:Forward()) * speed)
			cmd:SetSideMove(to:Dot(yaw:Right()) * speed)
		else
			ply.hgPullStep = nil
		end
	end	cmd:RemoveKey(IN_JUMP)
	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)
	cmd:RemoveKey(IN_RELOAD)
	if ply:GetNWBool("hg_pull_low", false) then cmd:AddKey(IN_DUCK) end
end)

if SERVER then
	util.AddNetworkString("hg_pullout_sound")
	PO.pulls = PO.pulls or {}
	local pulls = PO.pulls
	local RANGE = 66          -- eye to the wound
	local GRIP = 0.7          -- seconds until the grip is good again after a tug
	local MOST = 4            -- in one body
	local cvChance = CreateConVar("hg_pullout_chance", "1", FCVAR_ARCHIVE, "Multiplier of the chance that a weapon stays in after a charged hit", 0, 100)

	for _, s in ipairs({ "pull_out_1.ogg", "pull_out_2.wav", "pull_out_3.wav", "pull_out_5.ogg" }) do resource.AddSingleFile("sound/stuckmelee/" .. s) end

	local function Say(ply, text, key)
		if IsValid(ply) and ply.Notify then ply:Notify(text, 4, "pullout_" .. key, 0) end
	end

	-- everybody gets the list of what is in this body
	local function Tell(org)
		net.Start("organism_send")
			net.WriteTable({ LodgedEntities = org.LodgedEntities or {}, owner = org.owner })
			net.WriteBool(true)
			net.WriteBool(false)
			net.WriteBool(false)
			net.WriteBool(true)
		net.Broadcast()
	end

	-- the body somebody is in right now (or left behind)
	local function BodyOf(ent)
		if not IsValid(ent) then return end
		if ent:IsPlayer() then
			if not ent:Alive() then
				local dead = ent:GetNWEntity("RagdollDeath")
				return IsValid(dead) and dead or ent.FakeRagdoll
			end
			return IsValid(ent.FakeRagdoll) and ent.FakeRagdoll or ent
		end
		return ent
	end
	local function OwnerOf(body)
		if body:IsPlayer() then return body end
		local p = hg.RagdollOwner and hg.RagdollOwner(body)
		return IsValid(p) and p:IsPlayer() and p or nil
	end
	local function OrgOf(body)
		local p = OwnerOf(body)
		return body.organism or (p and p.organism)
	end
	local function Awake(body)
		local p = OwnerOf(body)
		if not p or not p:Alive() or BodyOf(p) ~= body then return end
		local org = p.organism
		return org and not org.otrub and p or nil
	end

	local count = PO.count or 0
	local function Number(entry)
		if not entry.PullId then
			count = count + 1
			PO.count = count
			entry.PullId = count
		end
		return entry.PullId
	end

	---------------------------------------------------------------------------
	-- it stays in
	---------------------------------------------------------------------------
	local HITBONE = {
		[HITGROUP_HEAD] = "Head1", [HITGROUP_CHEST] = "Spine2", [HITGROUP_STOMACH] = "Spine1",
		[HITGROUP_LEFTARM] = "L_UpperArm", [HITGROUP_RIGHTARM] = "R_UpperArm",
		[HITGROUP_LEFTLEG] = "L_Thigh", [HITGROUP_RIGHTLEG] = "R_Thigh",
	}
	local function NearestBone(body, tr)
		local b
		if body:IsRagdoll() and tr.PhysicsBone and tr.PhysicsBone >= 0 then b = body:TranslatePhysBoneToBone(tr.PhysicsBone) end
		if (not b or b < 0) and HITBONE[tr.HitGroup] then b = body:LookupBone(B .. HITBONE[tr.HitGroup]) end
		return b and b >= 0 and b or body:LookupBone(B .. "Spine2")
	end

	function PO.Stick(owner, target, wep, tr, dmg, force, keepActive)
		local kind = PO.STICK[wep.hgTwinOf or wep:GetClass()]
		if not kind or wep.hgLodging or not PO.Can({}) then return end
		local body = target
		local victim = OwnerOf(target)
		if victim == owner then return end
		if victim and hg.StaysUp(victim) then return end -- (they cannot be held by it)
		-- the blow that kills leaves it in the corpse
		if victim and not victim:Alive() then body = BodyOf(victim) or target end
		local org = IsValid(body) and OrgOf(body)
		if not org then return end
		local n = 0
		for _, e in ipairs(org.LodgedEntities or {}) do if PO.Can(e) then n = n + 1 end end
		if n >= MOST then return end
		if not force and math.random() >= kind.chance * cvChance:GetFloat() then return end

		local bone = NearestBone(body, tr)
		local m = bone and body:GetBoneMatrix(bone)
		if not m then return end
		local into = isvector(tr.Normal) and tr.Normal:LengthSqr() > 0.01 and tr.Normal:GetNormalized() or owner:GetAimVector()
		local ang = into:Angle()
		if keepActive and isangle(tr.LodgeAngle) then
			ang = Angle(tr.LodgeAngle)
		else
			ang:RotateAroundAxis(into, kind.chop and rand(-35, 35) or rand(-180, 180))
		end
		local at = tr.HitPos
		if body:IsPlayer() and hg.LodgeSpot then
			local spot, b = hg.LodgeSpot(body, at, into)
			local bm = b and body:GetBoneMatrix(b)
			if bm then at, bone, m = spot, b, bm end
		end
		local lpos, lang = WorldToLocal(at, ang, m:GetTranslation(), m:GetAngles())
		local exchange = isstring(wep.WorldModelExchange) and wep.WorldModelExchange ~= ""
		local entry = {
			PhysBoneID = math.max(body:TranslateBoneToPhysBone(bone), 0),
			LodgedBone = body:GetBoneName(bone),
			OffsetPos = lpos, OffsetAng = lang,
			model = wep.ResolveLodgedModel and wep:ResolveLodgedModel() or wep.WorldModel,
			scale = tonumber(exchange and wep.modelscale or wep.modelscale2) or 1,
			takeent = wep.hgTwinOf or wep:GetClass(),
			StuckMelee = true, Into = true, Out = 0,
			EmbedDepth = keepActive and tonumber(tr.LodgeDepth) or nil,
			Chop = kind.chop, Two = kind.two, Need = kind.need,
		}
		Number(entry)
		org.LodgedEntities = org.LodgedEntities or {}
		org.LodgedEntities[#org.LodgedEntities + 1] = entry
		wep.hgLodging = true
		Tell(org)

		-- out of the hand that swung it (not in the middle of its own code)
		timer.Simple(0, function()
			if IsValid(wep) then wep:Remove() end
			if not IsValid(owner) then return end
			if not keepActive and owner:HasWeapon("weapon_hands_sh") then owner:SelectWeapon("weapon_hands_sh") end
			Say(owner, "It's stuck in there.", "stuck")
			if victim and IsValid(victim) and victim:Alive() then
				Say(victim, "It's still in me.", "in")
				-- held by it, unless the hand that did it is too far off by now
				victim.hgPulledAt = CurTime()
				if not IsValid(victim.FakeRagdoll) and hg.Fake then hg.Fake(victim, nil, nil, true) end
			end
		end)
		-- they never let go of it
		-- The combo leaves the knife in place until somebody chooses to pull it.
		-- keepActive only keeps the hammer selected; the knife is still consumed.
		if not keepActive then
			timer.Simple(0.12, function()
				local now = IsValid(victim) and BodyOf(victim) or body
				if IsValid(owner) and IsValid(now) then PO.Start(owner, now, entry) end
			end)
		end
		return entry
	end

	local BRAIN = { brainFrontal = true, brainParietal = true, brainTemporal = true, brainOccipital = true }
	-- Only the part of the point's travel that enters an organ counts. The
	-- model's organ boxes and the head bone move together as the body reacts.
	local function ThroughBox(from, to, pos, ang, size)
		local a = WorldToLocal(from, angle_zero, pos, ang)
		local b = WorldToLocal(to, angle_zero, pos, ang)
		local d, first, last = b - a, 0, 1
		for i = 1, 3 do
			if math.abs(d[i]) < 0.00001 then
				if math.abs(a[i]) > size[i] then return 0 end
			else
				local near, far = (-size[i] - a[i]) / d[i], (size[i] - a[i]) / d[i]
				if near > far then near, far = far, near end
				first, last = math.max(first, near), math.min(last, far)
				if first >= last then return 0 end
			end
		end
		return (last - first) * d:Length()
	end

	local function BrainTravel(body, head, tr, previous, depth)
		local matrix = body:GetBoneMatrix(head)
		local O = hg.organism
		local organs = O and O.GetHitBoxOrgans and O.GetHitBoxOrgans(body:GetModel(), body)
		local parts = organs and organs[B .. "Head1"]
		if not matrix or not parts or depth <= previous then return {}, 0 end
		local pos, ang = matrix:GetTranslation(), matrix:GetAngles()
		local into = tr.Normal:GetNormalized()
		local from = WorldToLocal(tr.HitPos + into * previous, angle_zero, pos, ang)
		local to = WorldToLocal(tr.HitPos + into * depth, angle_zero, pos, ang)
		local hits, total = {}, 0
		for _, part in ipairs(parts) do
			if BRAIN[part[1]] and isvector(part[3]) and isvector(part[5]) then
				local distance = ThroughBox(from, to, part[3], part[4] or angle_zero, part[5])
				if distance > 0.0001 then
					hits[part[1]] = (hits[part[1]] or 0) + distance
					total = total + distance
				end
			end
		end
		-- Adjacent organ boxes can overlap. They must not multiply global injury.
		return hits, math.min(total, depth - previous)
	end

	-- Each deliberate click is one blow. Only the last blow releases the knife.
	function hg.TryHammerKnife(owner, target, hammer, tr, dmg)
		local dual, combo = hg.Dual, hg.HammerKnife
		if not dual or not combo or not dual.IsHammer(hammer) or not dmg or dmg <= 0 then return end
		local action = hammer.hgHammerKnife
		if not action or action.body ~= target or action.done or not action.hit
			or CurTime() < action.strike + combo.HIT or action.applied == action.strike then return end
		if not IsValid(owner) or not owner:IsPlayer() or not owner:Alive() or not dual.CanHold(owner) then return end
		if owner:GetActiveWeapon() ~= hammer or hammer:GetNetVar("AttackMode", 1) ~= 1 then return end
		if not IsValid(target) or not target:IsRagdoll() then return end
		local knife = dual.Left(owner)
		if not IsValid(knife) or knife ~= action.knife or knife.NoStuckMelee then return end
		local kind = PO.STICK[knife.hgTwinOf or knife:GetClass()]
		if not kind or kind.chop or kind.two then return end
		local head = target:LookupBone(B .. "Head1")
		local phys = head and target:TranslateBoneToPhysBone(head)
		if not phys or phys < 0 or tr.PhysicsBone ~= phys then return end
		local org = OrgOf(target)
		if not org or org.godmode then return end

		local count = action.count + 1
		local final = count >= action.need
		local model = knife.ResolveLodgedModel and knife:ResolveLodgedModel() or knife.WorldModel
		local exchange = isstring(knife.WorldModelExchange) and knife.WorldModelExchange ~= ""
		local scale = tonumber(exchange and knife.modelscale or knife.modelscale2) or 1
		local deep = PO.Deep({ model = model, scale = scale, EmbedDepth = tr.LodgeDepth })
		local inserted = deep * math.min(count / action.need, 1)
		local lobes, travel = BrainTravel(target, head, tr, action.inserted or 0, inserted)
		local trace = { HitPos = tr.HitPos, Normal = tr.Normal, LodgeAngle = tr.LodgeAngle, LodgeDepth = tr.LodgeDepth, PhysicsBone = phys, HitGroup = HITGROUP_HEAD }
		if final then
			local entry = PO.Stick(owner, target, knife, trace, dmg, true, true)
			if not entry then return end
		end
		action.count, action.applied, action.inserted = count, action.strike, inserted
		org.lastAttacker = owner
		target:SetPhysicsAttacker(owner, 15)
		org.skull = math.min((org.skull or 0) + 0.04, 1)
		org.painadd = (org.painadd or 0) + 5
		org.shock = (org.shock or 0) + 2
		local victim = OwnerOf(target)
		if travel > 0 then
			local progress = count / action.need
			local injury = clamp(travel * 0.16, 0.025, 0.24)
			for lobe, distance in pairs(lobes) do
				org[lobe] = math.min((org[lobe] or 0) + clamp(distance * 0.18 + 0.025, 0.025, 0.35), 1)
			end
			-- Advance the existing brain state on contact, while keeping a healthy
			-- survivor below the automatic respiratory/heart-stop thresholds.
			org.brain = math.min((org.brain or 0) + injury * 0.4, 1)
			org.consciousness = math.min(org.consciousness or 1, 0.65 - progress * 0.35)
			org.disorientation = math.max(org.disorientation or 0, 0.6 + progress * 0.8)
			org.painadd = org.painadd + 4 + injury * 18
			org.shock = org.shock + 3 + injury * 8
			org.unconUntil = math.max(org.unconUntil or 0, CurTime() + 0.6 + progress * 0.6)
			org.hgFencingAt, org.needotrub = CurTime(), true
			if IsValid(victim) and victim:Alive() and victim.AddTinnitus then victim:AddTinnitus(1.5 + progress * 2, true) end
		end
		-- A single entrance wound persists when the move is interrupted. Repeated
		-- blows deepen that track instead of manufacturing another full head stab.
		if not action.wounded and IsValid(victim) and victim:Alive() and hg.organism and hg.organism.AddWoundManual then
			local matrix = target:GetBoneMatrix(head)
			if matrix then
				local pos, ang = WorldToLocal(tr.HitPos, tr.LodgeAngle or tr.Normal:Angle(), matrix:GetTranslation(), matrix:GetAngles())
				hg.organism.AddWoundManual(victim, 6, pos, ang, B .. "Head1", CurTime())
				action.wounded = true
			end
		end
		local headPhys = target:GetPhysicsObjectNum(phys)
		if IsValid(headPhys) then
			headPhys:ApplyForceOffset(tr.Normal:GetNormalized() * clamp(headPhys:GetMass(), 1, 12) * (travel > 0 and 125 or 75), tr.HitPos)
		end
		if owner.ViewPunch then owner:ViewPunch(Angle(1.8, count % 2 == 0 and 0.35 or -0.35, -0.5)) end
		if final then
			action.done = true
			org.skull = math.max(org.skull, 0.55)
			if math.Rand(0, 1) < combo.LETHAL_CHANCE then
				org.brain = 1
				org.alive = false
			else
				-- Severe lasting lobe damage, below the global brain damage levels
				-- that automatically stop breathing/the heart. Existing injuries remain.
				org.brainFrontal = math.max(org.brainFrontal or 0, math.Rand(0.8, 0.95))
				org.brainParietal = math.max(org.brainParietal or 0, math.Rand(0.3, 0.45))
				org.brain = math.max(org.brain or 0, math.Rand(0.28, 0.38))
				org.consciousness = math.min(org.consciousness or 1, 0.2)
				org.disorientation = math.max(org.disorientation or 0, 1.2)
				org.needotrub = true
			end
			dual.Stop(owner)
		end
		if IsValid(victim) then
			victim.fullsend = true
			victim.hgLastHitBy, victim.hgLastHitAt = owner, CurTime()
		end
		-- Feedback/attribution without a full ordinary head stab on every tap, which
		-- would kill the survival branch before the chosen injury could take effect.
		if hg.AddHarm then hg.AddHarm(owner, final and 15 or 1, "Hammer and knife head injury") end
		target:EmitSound("snd_jack_hmcd_hammerhit.wav", 65, math.random(90, 105))
		if hg.MeleeImpactFeedback then hg.MeleeImpactFeedback(owner, target, tr.HitPos, trace.Normal, final and 15 or 4, DMG_SLASH, hammer.weight, trace) end
		return true
	end

	-- weapon_melee.lua, after a hit
	function hg.TryStickMelee(owner, target, wep, tr, secondary, dmg)
		if not wep.hgSwing or not dmg or dmg <= 0 or wep.NoStuckMelee then return end
		local kind = PO.STICK[wep:GetClass()]
		if not kind or not IsValid(owner) or not owner:IsPlayer() or not IsValid(target) then return end
		if not target:IsPlayer() and not target:IsRagdoll() then return end
		-- a knife goes in with the point: a cut across does not leave it there
		if not kind.chop and (secondary or wep.GetNetVar and wep:GetNetVar("mode")) then return end
		-- one try for every swing, whatever it goes through
		if wep.hgStickSwing == wep.hgSwing then return end
		wep.hgStickSwing = wep.hgSwing
		return PO.Stick(owner, target, wep, tr, dmg)
	end

	---------------------------------------------------------------------------
	-- getting it out
	---------------------------------------------------------------------------
	-- down to them for it, or standing
	local function Low(ply, body, entry)
		if body:IsPlayer() then return false end
		if entry.Two then return PO.Grip(ply, body, entry, true).z < ply:GetPos().z + 27 end
		return not string.find(body:GetBoneName(BoneOf(body, entry)) or "", "Head1", 1, true)
	end
	local function Clear(ply, body)
		if IsValid(ply) then
			ply:SetNWEntity("hg_pull_on", NULL)
			ply:SetNWBool("hg_pull_low", false)
			ply:SetNWFloat("hg_pull_strain", 0)
		end
		if IsValid(body) then body:SetNWInt("hg_pull_id", 0) body:SetNWBool("hg_pull_awake", false) end
	end

	function PO.Stop(ply)
		local st = pulls[ply]
		if not st then return end
		pulls[ply] = nil
		st.over = CurTime()
		Clear(ply, st.body)
		local org = IsValid(st.body) and OrgOf(st.body)
		if org and not st.free then
			-- what came out stays out
			st.entry.Out = st.out
			Tell(org)
		end
		if IsValid(st.victim) then st.victim.hgPulledAt = nil end
	end

	function PO.Start(ply, body, entry)
		if pulls[ply] or not IsValid(ply) or not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:InVehicle() then return false end
		if (ply.hgPullNext or 0) > CurTime() then return false end
		if ply:GetNWFloat("InLegKick", 0) > CurTime() or ply:GetNWFloat("InGetup", 0) > CurTime() then return false end
		local org = IsValid(body) and OrgOf(body)
		if not org or not table.HasValue(org.LodgedEntities or {}, entry) then return false end
		local aorg = ply.organism
		if aorg and (aorg.otrub or aorg.rarmamputated or aorg.larmamputated) then return false end
		for _, st in pairs(pulls) do if st.entry == entry then return false end end
		local grip, pos, stand = PO.Grip(ply, body, entry)
		if not grip or grip:DistToSqr(ply:EyePos()) > RANGE * RANGE then return false end

		local wep = ply:GetActiveWeapon()
		if not IsValid(wep) or wep:GetClass() ~= "weapon_hands_sh" then ply:SelectWeapon("weapon_hands_sh") end
		local kind = PO.STICK[entry.takeent or ""] or {}
		if entry.Two == nil then entry.Two = kind.two or false end
		local light = PO.Thrown(entry)
		entry.Need = light and light.need or entry.Need or kind.need or 4
		Number(entry)
		Tell(org)
		local victim = OwnerOf(body)
		if hg.StopRagdollStumble and body:IsRagdoll() then hg.StopRagdollStumble(body, "held by the weapon") end
		if victim then victim.hgPulledAt = CurTime() end
		pulls[ply] = {
			entry = entry, body = body, victim = victim, out = entry.Out or 0, at = CurTime(), last = CurTime() - GRIP * 0.4,
			tugs = 0, deep = PO.Deep(entry), strain = 0,
		}
		ply:SetNWFloat("hg_pull_heave", 0)
		ply:SetNWFloat("hg_pull_strain", 0)
		body:SetNWFloat("hg_pull_jerk", 0)
		body:SetNWBool("hg_pull_awake", Awake(body) ~= nil)
		ply:SetNWFloat("hg_pull_start", CurTime())
		ply:SetNWFloat("hg_pull_at", 0)
		ply:SetNWFloat("hg_pull_free", 0)
		body:SetNWFloat("hg_pull_out", entry.Out or 0)
		body:SetNWInt("hg_pull_id", entry.PullId)
		ply:SetNWBool("hg_pull_low", Low(ply, body, entry))
		ply:SetNWBool("hg_pull_two", entry.Two and true or false)
		ply:SetNWVector("hg_pull_stand", stand)
		ply:SetNWEntity("hg_pull_on", body)
		return true
	end

	-- the one that is looked at
	function hg.TryStartLodgedPull(ply, ent)
		if pulls[ply] then return true end
		if not IsValid(ent) or ent == ply then return false end
		local body = BodyOf(ent)
		local org = IsValid(body) and OrgOf(body)
		if not org or not org.LodgedEntities then return false end
		local eye, aim = ply:EyePos(), ply:GetAimVector()
		local best, far
		for _, e in ipairs(org.LodgedEntities) do
			if PO.Can(e) then
				local pos, _, out = PO.Wound(body, e)
				if pos then
					-- it sticks out: the handle counts as much as the wound
					local to = pos + out * 4 - eye
					local d = (to - aim * math.max(to:Dot(aim), 0)):Length()
					if d < (e.Two and 26 or 13) and (not far or d < far) then best, far = e, d end
				end
			end
		end
		return best and PO.Start(ply, body, best) or false
	end

	local function Force(body, bone, dir, power)
		if body:IsPlayer() then
			body:SetVelocity(Vector(dir.x, dir.y, 0) * 110 * power)
			return
		end
		for i = 0, body:GetPhysicsObjectCount() - 1 do
			local p = body:GetPhysicsObjectNum(i)
			if IsValid(p) then p:ApplyForceCenter(dir * p:GetMass() * (i == bone and 95 or 30) * power) end
		end
	end

	local function Hurt(st, body, power, last)
		local victim = Awake(body)
		local owner = OwnerOf(body)
		local org = OrgOf(body)
		if not org then return end
		local alive = owner and owner:Alive() and BodyOf(owner) == body
		local bone = body:GetBoneName(BoneOf(body, st.entry))
		if hg.organism and hg.organism.AddWoundManual then
			hg.organism.AddWoundManual(alive and owner or body, (last and 45 or 14) * power, vector_origin, AngleRand(-180, 180), bone, CurTime() + rand(0, 1))
		end
		if not alive then return end
		org.painadd = (org.painadd or 0) + (last and 34 or 16) * power
		org.shock = (org.shock or 0) + (last and 5 or 2) * power
		if victim and (victim.hgPullCry or 0) < CurTime() then
			victim.hgPullCry = CurTime() + rand(1.1, 2)
			body:EmitSound("zcitysnd/" .. (ThatPlyIsFemale(victim) and "female" or "male") .. "/pain_" .. math.random(8) .. ".mp3", 72, hg.VoicePitch and hg.VoicePitch(victim) or 100, 0.55 + 0.35 * power, CHAN_VOICE)
		end
	end

	local function Sound(body, pos, i)
		net.Start("hg_pullout_sound")
			net.WriteUInt(i or math.random(4), 3)
			net.WriteVector(pos)
		net.SendPAS(pos)
	end

	local function Tug(ply, st)
		local body, now = st.body, CurTime()
		if st.free or now - st.at < 0.45 or now - st.last < 0.18 then return end
		-- how well it is held again
		local power = clamp((now - st.last) / GRIP, 0.15, 1)
		st.last = now
		st.tugs = st.tugs + 1
		local pos, _, out, bone = PO.Wound(body, st.entry)
		if not pos then return PO.Stop(ply) end
		-- weak arms, a hurt one: less of it
		local org = ply.organism
		local arms = org and 1 - 0.35 * clamp(math.max(org.larm or 0, org.rarm or 0), 0, 1) or 1
		st.out = st.out + power * power * arms * rand(0.75, 1.3) / st.entry.Need
		ply:SetNWFloat("hg_pull_power", power)
		ply:SetNWFloat("hg_pull_at", now)
		local free = st.out >= 1
		-- (not one shove: the weight goes into it and comes off it again, Think below)
		st.power = power
		st.yank = { at = now, power = power, bone = body:IsPlayer() and 0 or body:TranslateBoneToPhysBone(bone), dir = st.entry.Two and (out + UP * 0.35):GetNormalized() or (out + (ply:EyePos() - pos):GetNormalized()):GetNormalized() }
		body:SetNWFloat("hg_pull_jerk", now)
		body:SetNWFloat("hg_pull_hard", power)
		Hurt(st, body, free and 1 or power, free)
		if power > 0.4 then Sound(body, pos, free and 4) end
		if org and org.stamina then org.stamina.subadd = (org.stamina.subadd or 0) + 2 * power end
		ply:ViewPunch(Angle(-2.2 * power, rand(-1.2, 1.2), rand(-1, 1)))
		body:SetNWFloat("hg_pull_out", math.min(st.out, 1))
		if free then
			st.free = now
			ply:SetNWFloat("hg_pull_free", now)
		end
	end

	-- E: in to it first, the pull comes a moment later
	local WIND, YANK = 0.17, 0.26
	local function Heave(ply, st)
		local now = CurTime()
		if st.free or st.heave or now - st.at < 0.45 or now - st.last < 0.18 then return end
		st.heave = now
		ply:SetNWFloat("hg_pull_heave", now)
		ply:SetNWInt("hg_pull_count", st.tugs)
	end

	-- the weight of the one pulling, spread over the time it takes
	local function Weight(ply, st, now, dt)
		local body, y = st.body, st.yank
		if y then
			local x = (now - y.at) / YANK
			if x >= 1 then st.yank = nil
			else Force(body, y.bone, y.dir, y.power * math.sin(math.sqrt(x) * math.pi) * 2 * dt / YANK) end
		end
		-- held: leaning back on it with everything, trembling, a hair at a time
		local on = st.use and st.tugs > 0 and not st.heave and now - st.last > 0.4 and not st.free
		st.strain = math.Approach(st.strain, on and 1 or 0, dt * (on and 2.4 or 5))
		local shown = math.Round(st.strain, 1)
		if shown ~= st.shown then st.shown = shown ply:SetNWFloat("hg_pull_strain", shown) end
		if st.strain > 0.2 then
			local org = ply.organism
			local arms = org and 1 - 0.35 * clamp(math.max(org.larm or 0, org.rarm or 0), 0, 1) or 1
			st.out = math.min(st.out + dt * 0.22 * st.strain * arms / st.entry.Need, 0.995)
			st.last = math.max(st.last, now - 1.3)
			if org and org.stamina then org.stamina.subadd = (org.stamina.subadd or 0) + 2.4 * dt * st.strain end
			local pos, _, out, bone = PO.Wound(body, st.entry)
			if pos then Force(body, body:IsPlayer() and 0 or body:TranslateBoneToPhysBone(bone), out, st.strain * dt * (1 + 0.8 * math.sin(now * 23))) end
			local vorg, owner = OrgOf(body), OwnerOf(body)
			if vorg and owner and owner:Alive() then vorg.painadd = (vorg.painadd or 0) + 5 * dt * st.strain end
			if now > (st.told or 0) then st.told = now + 0.15 body:SetNWFloat("hg_pull_out", math.min(st.out, 1)) end
		end
	end

	-- the hands close on them: they feel it
	local function Grab(ply, st, now)
		st.grabbed = true
		local body = st.body
		local pos, _, _, bone = PO.Wound(body, st.entry)
		if not pos then return end
		body:EmitSound("physics/body/body_medium_impact_soft" .. math.random(7) .. ".wav", 62, math.random(92, 108), 0.55)
		if not st.entry.Two then Force(body, body:IsPlayer() and 0 or body:TranslateBoneToPhysBone(bone), (ply:EyePos() - pos):GetNormalized(), 0.45) end
		ply:ViewPunch(Angle(1.4, rand(-0.6, 0.6), 0))
	end

	-- in the hands
	local function Take(ply, st)
		local body, entry = st.body, st.entry
		local org = OrgOf(body)
		local pos, _, out = PO.Wound(body, entry)
		if org then
			table.RemoveByValue(org.LodgedEntities or {}, entry)
			Tell(org)
		end
		pulls[ply] = nil
		st.over, st.clear = CurTime(), true
		Clear(ply, body)
		ply.hgPullNext = CurTime() + 0.4
		if IsValid(st.victim) then st.victim.hgPulledAt = nil end
		local class = entry.takeent
		if not class then
			ply:GiveAmmo(1, "Arrow", true)
		elseif ply:HasWeapon(class) then
			local e = ents.Create(class)
			if IsValid(e) then
				e:SetPos((pos or ply:EyePos()) + (out or UP) * 10)
				e.IsSpawned = true
				e:Spawn()
				if hg.WeaponBlood then hg.WeaponBlood(e, 0.45) end
			end
		else
			local w = ply:Give(class)
			if IsValid(w) then
				ply:SelectWeapon(class)
				if hg.WeaponBlood then hg.WeaponBlood(w, 0.45) end
			end
		end
	end

	-- the left hand holds them up in front of you, chest up, the wound turned your way
	local function PhysOf(body, bone)
		local b = body:LookupBone(B .. bone)
		local p = b and body:TranslateBoneToPhysBone(b)
		p = p and p >= 0 and body:GetPhysicsObjectNum(p)
		return IsValid(p) and p or nil
	end
	local LEG = { L_Thigh = true, L_Calf = true, L_Foot = true, R_Thigh = true, R_Calf = true, R_Foot = true, L_Toe0 = true, R_Toe0 = true }
	local function TurnTo(phys, turn, k)
		phys:AddAngleVelocity((phys:WorldToLocalVector(turn) - phys:GetAngleVelocity()) * 0.2 * k)
	end
	local function HoldUp(ply, st, dt)
		local body = st.body
		if body:IsPlayer() then return end
		local pos, wang, out, bone = PO.Wound(body, st.entry)
		if not pos then return end
		if st.entry.Two then
			-- both hands on a long shaft: it stays pointed at them, whoever it is in turns with it
			local own = body:GetPhysicsObjectNum(math.max(body:TranslateBoneToPhysBone(bone), 0))
			if not IsValid(own) then return end
			local axis = st.entry.Chop and Hang(wang, out) or out
			local to = (ply:GetPos() + UP * (ply:GetNWBool("hg_pull_low", false) and 26 or 46) - pos):GetNormalized()
			local turn = axis:Cross(to)
			local l = turn:Length()
			if l < 0.05 then return end
			local way = math.deg(math.acos(clamp(axis:Dot(to), -1, 1)))
			turn = turn / l * math.min(way * 5, 260)
			local k = math.min((CurTime() - st.at) / 0.5, 1)
			-- (lying on it the wrong way: the shaft lifts them round)
			own:ApplyForceCenter(UP * (own:GetMass() * 600 * dt * 4.5 * clamp((way - 30) / 60, 0, 1) * k))
			TurnTo(own, turn, k * 1.6)
			local hips = PhysOf(body, "Pelvis")
			if hips and hips ~= own then TurnTo(hips, turn, k * 0.6) end
			return
		end
		local leg = LEG[string.sub(body:GetBoneName(bone) or "", #B + 1)]
		local chest, hips = PhysOf(body, "Spine2"), PhysOf(body, "Pelvis")
		local own = body:GetPhysicsObjectNum(math.max(body:TranslateBoneToPhysBone(bone), 0))
		if not chest or not hips or not IsValid(own) then return end
		local mass = st.mass
		if not mass then
			mass = 0
			for i = 0, body:GetPhysicsObjectCount() - 1 do mass = mass + body:GetPhysicsObjectNum(i):GetMass() end
			st.mass = mass
		end
		local k = math.min((CurTime() - st.at) / 0.5, 1)
		local eye, feet = ply:EyePos(), ply:GetPos().z
		local fwd = Angle(0, ply:EyeAngles().y, 0):Forward()
		-- a leg only comes up a little way, the rest of them stays where it lies
		local phys = leg and own or chest
		local want = eye + fwd * ((ply:GetNWBool("hg_pull_low", false) and (st.entry.Chop and 31 or 29) or 25) + st.deep * math.min(st.out, 1) + (st.tugs > 0 and 5 * math.exp(-(CurTime() - st.last) * 5) or 0))
		-- (the left hand pushes them off while the right one pulls)
		-- as high as that part of somebody sunk back on their heels is: in front of your chest
		local name = string.sub(body:GetBoneName(bone) or "", #B + 1)
		want.z = feet + (leg and 22 or (name == "Head1" or name == "Neck1") and 40 or (name == "Spine2" or name == "Spine4") and 28 or 23)
		local v = (want - pos) * 7
		if v:LengthSqr() > 130 * 130 then v = v:GetNormalized() * 130 end
		mass = leg and mass * 0.3 or mass
		phys:Wake()
		phys:ApplyForceCenter((v - phys:GetVelocity() * 0.8) * mass * 0.16 * k + UP * (mass * 600 * dt * 0.85 * k))
		if leg then return end
		-- upright, leaning back a little off the hand, and round to you
		local up = (chest:GetPos() - hips:GetPos()):GetNormalized()
		local flat, me = Vector(out.x, out.y, 0), Vector(-fwd.x, -fwd.y, 0)
		local turn = up:Cross((UP + fwd * 0.22):GetNormalized()) * 330
		if flat:LengthSqr() > 0.09 then turn = turn + UP * (flat:GetNormalized():Cross(me).z * 200 * math.max(up.z, 0)) end
		if up.z < -0.8 then turn = fwd:Cross(UP) * 300 end
		TurnTo(chest, turn, k)
		TurnTo(hips, turn, k * 0.6)
		-- on their knees: under the hips, the feet behind them and out of your way
		local hp, side = hips:GetPos(), fwd:Cross(UP)
		for _, s in ipairs({ "L", "R" }) do
			local shin, foot = PhysOf(body, s .. "_Calf"), PhysOf(body, s .. "_Foot")
			local w = side * (side:Dot((shin or hips):GetPos() - hp) >= 0 and 5 or -5)
			for i, p in ipairs({ shin or false, foot or false }) do
				if p then
					local to = hp + w - fwd * (i == 1 and 3 or -12)
					to.z = feet + (i == 1 and 4 or 3)
					local lv = (to - p:GetPos()) * 6
					if lv:LengthSqr() > 90 * 90 then lv = lv:GetNormalized() * 90 end
					p:ApplyForceCenter((lv - p:GetVelocity()) * p:GetMass() * 0.3 * k)
				end
			end
		end
	end
	hook.Add("Think", "hg_pullout", function()
		local now = CurTime()
		for ply, st in pairs(pulls) do
			local body = IsValid(st.victim) and BodyOf(st.victim) or st.body
			if IsValid(body) and body ~= st.body then
				-- they went down, got up or died in the middle of it
				if IsValid(st.body) then st.body:SetNWInt("hg_pull_id", 0) end
				st.body, st.mass = body, nil
				body:SetNWFloat("hg_pull_out", math.min(st.out, 1))
				body:SetNWInt("hg_pull_id", st.entry.PullId)
				st.awakeAt = nil
				if IsValid(ply) then
					ply:SetNWEntity("hg_pull_on", body)
					if PO.Wound(body, st.entry) then ply:SetNWBool("hg_pull_low", Low(ply, body, st.entry)) end
				end
			end
			local org = IsValid(body) and OrgOf(body)
			-- (a corpse has a copy of what they had)
			if org and not table.HasValue(org.LodgedEntities or {}, st.entry) then
				for _, e in ipairs(org.LodgedEntities or {}) do if e.PullId == st.entry.PullId then st.entry = e end end
			end
			local pos = org and table.HasValue(org.LodgedEntities or {}, st.entry) and PO.Wound(body, st.entry)
			local grip, stand, _
			if pos and IsValid(ply) then grip, _, stand = PO.Grip(ply, body, st.entry) end
			if not IsValid(ply) or not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:InVehicle() or not pos
				or grip:DistToSqr(ply:EyePos()) > (RANGE + (st.entry.Two and now - st.at < 1.8 and 60 or 20)) ^ 2 or (st.walk and now - st.walk > 0.25 and now - st.at > 0.6 and not st.free) then
				PO.Stop(ply)
			elseif st.free then
				Weight(ply, st, now, FrameTime())
				if now - st.free > 0.3 then Take(ply, st) end
			else
				if IsValid(st.victim) then st.victim.hgPulledAt = now end
				-- let go of, it slides back a little
				if now - st.last > 1.4 then
					st.out = math.max(st.out - FrameTime() * 0.03, 0)
					body:SetNWFloat("hg_pull_out", math.Round(st.out, 2))
				end
				if st.tug then
					st.tug = nil
					Heave(ply, st)
				end
				if st.heave and now - st.heave >= WIND then
					st.heave = nil
					Tug(ply, st)
				end
				if not st.grabbed and now - st.at > 0.32 then Grab(ply, st, now) end
				Weight(ply, st, now, FrameTime())
				-- awake: they hold on to it and fight
				if now > (st.awakeAt or 0) then
					st.awakeAt = now + 0.2
					local awake = Awake(body) ~= nil
					if body:GetNWBool("hg_pull_awake", false) ~= awake then body:SetNWBool("hg_pull_awake", awake) end
					if awake and PO.Fight then PO.Fight(body, st) end
				end
				HoldUp(ply, st, FrameTime())
				if st.entry.Two and now > (st.look or 0) then
					st.look = now + 0.1
					ply:SetNWVector("hg_pull_stand", stand)
					local up, low = PO.Grip(ply, body, st.entry, true).z - ply:GetPos().z, ply:GetNWBool("hg_pull_low", false)
					if up < 25 and not low or up > 32 and low then ply:SetNWBool("hg_pull_low", not low) end
				end
			end
		end
	end)

	-- E on something that sticks in somebody
	hook.Add("KeyPress", "hg_pullout", function(ply, key)
		if key ~= IN_USE or pulls[ply] or not ply:Alive() or IsValid(ply.FakeRagdoll) then return end
		if not ply.organism or not ply.organism.canmove then return end
		local tr = hg.eyeTrace(ply, 90)
		if tr and IsValid(tr.Entity) then hg.TryStartLodgedPull(ply, tr.Entity) end
	end)
	-- held down by somebody who is at it
	local function Held(ply) if IsValid(ply) and ply.hgPulledAt and CurTime() - ply.hgPulledAt < 0.3 then return false end end
	hook.Add("Should Fake Up", "hg_pullout", Held)
	hook.Add("HomigradDamage", "hg_pullout", function(ply, dmg)
		if IsValid(ply) and pulls[ply] and dmg and dmg:GetDamage() > 4 then PO.Stop(ply) end
	end)
	hook.Add("PlayerDisconnected", "hg_pullout", PO.Stop)
	hook.Add("PlayerDeath", "hg_pullout", function(ply) PO.Stop(ply) end)
	hook.Add("PostCleanupMap", "hg_pullout", function()
		for ply in pairs(pulls) do pulls[ply] = nil Clear(ply) end
	end)

	-- the weapon in your hands into whoever you look at
	concommand.Add("hg_pullout_test", function(ply)
		if not IsValid(ply) or not (ply:IsAdmin() or game.SinglePlayer()) then return end
		local wep, tr = ply:GetActiveWeapon(), hg.eyeTrace(ply, 120)
		if not IsValid(wep) or not tr or not IsValid(tr.Entity) then return end
		if not PO.Stick(ply, tr.Entity, wep, { HitPos = tr.HitPos, HitGroup = tr.HitGroup, Normal = tr.Normal, PhysicsBone = tr.PhysicsBone }, 10, true) then
			ply:ChatPrint("This one does not get stuck.")
		end
	end)
	return
end

---------------------------------------------------------------------------
-- client: where it sits
---------------------------------------------------------------------------
local view = {} -- how far out it is drawn, by its number

-- out: how far, tug: how much of the last tug is still in it
local function OutOf(body, entry)
	local id = entry.PullId
	local want, tug, free = entry.Out or 0, 0, 0
	if not id then return want, 0, 0 end
	local v = view[id]
	if body:GetNWInt("hg_pull_id", 0) == id then
		want = body:GetNWFloat("hg_pull_out", want)
		if not v then v = { out = entry.Out or 0, at = CurTime() } view[id] = v end
	end
	if not v then return want, 0, 0 end
	if v.n ~= FrameNumber() then
		local dt = clamp(CurTime() - v.at, 0, 0.1)
		v.n, v.at = FrameNumber(), CurTime()
		v.out = Lerp(1 - math.exp(-dt * (want > v.out and 18 or 5)), v.out, want)
		v.tug, v.free = 0, 0
		if IsValid(v.by) and PO.On(v.by) == body then
			local t = CurTime() - v.by:GetNWFloat("hg_pull_at", 0)
			local p = v.by:GetNWFloat("hg_pull_power", 1)
			-- jerked at once, given back slowly
			v.tug = t < 0 and 0 or p * (t < 0.09 and t / 0.09 or math.exp(-(t - 0.09) * 7))
			local f = v.by:GetNWFloat("hg_pull_free", 0)
			v.free = f > 0 and clamp((CurTime() - f) / 0.3, 0, 1) or 0
		end
	end
	return v.out, v.tug or 0, v.free or 0
end

local function Turned(ang, v) return ang:Forward() * v.x - ang:Right() * v.y + ang:Up() * v.z end

-- the angle that takes a onto wa and b onto wb (both pairs square to each other)
local function Basis(a, b, wa, wb)
	local m, w = Matrix(), Matrix()
	m:SetForward(a) m:SetRight(-b) m:SetUp(a:Cross(b))
	w:SetForward(wa) w:SetRight(-wb) w:SetUp(wa:Cross(wb))
	return (w * m:GetInverseTR()):GetAngles()
end

local bounds = {}
-- Everything about it in the world: where it is drawn, where its handle is, which way out
function PO.Seat(body, entry, pos, ang)
	local g, k = PO.Geo(entry.model), entry.scale or 1
	local wound, wang, out = PO.Wound(body, entry)
	if not wound then return end
	local far, tug, free = OutOf(body, entry)
	local deep = PO.Deep(entry)
	local s = { out = out, wound = wound, tug = tug }
	if entry.Into and g then
		local into = -out
		if entry.Chop and g.e then
			-- the handle hangs back to where it was swung from
			local hang = Hang(wang, out)
			local edge = into - hang * into:Dot(hang)
			edge:Normalize()
			ang = Basis(g.a, g.e, -hang, edge)
			pos = wound + into * (deep * 0.9) - Turned(ang, g.a * g.head + g.e * g.reach + (g.mid or vector_origin)) * k
		else
			local side = math.abs(g.a.z) > 0.5 and X or Z
			local ws = wang:Up()
			ang = Basis(g.a, side, into, ws)
			local tip = g.tip * k - (deep)
			pos = wound - Turned(ang, g.a) * tip - Turned(ang, g.mid or vector_origin) * k
		end
	end
	if g then
		s.axis = -Turned(ang, g.a)
		local mid = pos + Turned(ang, g.mid or vector_origin) * k
		local blade = g.from or g.head - 4
		s.butt = mid - s.axis * (g.butt * k)
		s.neck = mid - s.axis * (blade * k)
	else
		-- a model nobody measured: its longest side, the end that sticks out
		local b = bounds[entry.model]
		if not b then
			local mdl = hg.lodgedmodels and hg.lodgedmodels[entry.model]
			if not IsValid(mdl) then return end
			local mn, mx = mdl:GetModelBounds()
			b = { c = (mn + mx) * 0.5, d = mx - mn }
			b.a = b.d.x >= b.d.y and b.d.x >= b.d.z and X or b.d.y >= b.d.z and Y or Z
			b.l = math.max(b.d.x, b.d.y, b.d.z)
			bounds[entry.model] = b
		end
		local mid = pos + Turned(ang, b.c) * k
		s.axis = Turned(ang, b.a)
		if s.axis:Dot(out) < 0 then s.axis = -s.axis end
		s.butt = mid + s.axis * (b.l * 0.5 * k)
		s.neck = mid
	end
	-- pulled: out along the way it went in, a touch of play in the wound
	local by = out * (deep * far + 1.6 * tug + 9 * free) + vector_up * (2 * free)
	if tug > 0.02 then
		local r = math.sin(CurTime() * 34) * 3.5 * tug
		ang = Angle(ang)
		ang:RotateAroundAxis(out, r)
	end
	s.pos, s.ang = pos + by, ang
	s.butt, s.neck = s.butt + by, s.neck + by
	return s
end

-- (hg.ProjectilesDraw, entities/projectile_nonexplosive_base.lua)
function PO.Draw(body, entry, pos, ang)
	if not entry.Into and not (entry.PullId and view[entry.PullId]) then return pos, ang end
	local s = PO.Seat(body, entry, pos, ang)
	if s then return s.pos, s.ang end
	return pos, ang
end

---------------------------------------------------------------------------
-- client: the hands
---------------------------------------------------------------------------
local H
local function FindEntry(body)
	local id = body:GetNWInt("hg_pull_id", 0)
	if id == 0 then return end
	local owner = hg.RagdollOwner and hg.RagdollOwner(body)
	local org = body.organism or IsValid(owner) and owner.organism
	for _, e in ipairs(org and org.LodgedEntities or {}) do if e.PullId == id then return e end end
end

-- a fist round a handle: axis towards its end, the thumb to one of its two ends
-- (r: how far the palm is from the middle of it)
local function Fist(fr, side, at, axis, st, r)
	local s = side == "R" and 1 or -1
	local elbow = fr[side] + fr.right * (s * 7) - fr.up * 14 + fr.fwd * 1
	local f = at - elbow
	f = f - axis * f:Dot(axis)
	if f:LengthSqr() < 1 then f = fr.up - axis * fr.up:Dot(axis) end
	f:Normalize()
	local key = "thumb" .. side
	local like = fr.right * (-0.6 * s) - fr.up * 0.8
	if not st[key] then st[key] = (axis:Cross(f) * s):Dot(like) >= 0 and 1 or -1 end
	local n = axis:Cross(f) * (s * st[key])
	return H.PalmAngle(f, n), at - n * (r or 1.15)
end
-- (cl_pullout_pose.lua)
PO.FindEntry, PO.BoneOf = FindEntry, BoneOf
function PO.Fist(...) H = H or hg.FracHands return Fist(...) end

local FIST = { -58, -70, -44 }
local function Shut(ply, side, st, w, tuck)
	local key = "f" .. side
	local c = st[key] or {}
	st[key] = c
	c[1], c[2], c[3], c.w, c.tuck = FIST[1], FIST[2], FIST[3], w, tuck
	H.Fingers(ply, side, c)
end

function PO.Hands(ply, ent, wpn)
	local body = PO.On(ply)
	local st = ply.hgPull
	if not body and not st then return end
	H = H or hg.FracHands
	if ent ~= ply or not H or not IsValid(wpn) or not ply:Alive() then ply.hgPull = nil return end
	local now = CurTime()
	if body and (not st or st.start ~= ply:GetNWFloat("hg_pull_start", 0)) then
		st = { start = ply:GetNWFloat("hg_pull_start", 0), at = now, w = 0 }
		ply.hgPull = st
	end
	local dt = clamp(now - st.at, 0, 0.1)
	st.at = now
	local entry = body and FindEntry(body)
	st.w = math.Approach(st.w, entry and 1 or 0, dt / (entry and 0.32 or 0.25))
	if st.w <= 0 then if not body then ply.hgPull = nil end return end
	local fr = H.Frame(ply)
	if not fr then return end
	local w = H.Ease(st.w)

	if entry then
		local id = entry.PullId
		view[id] = view[id] or { out = entry.Out or 0, at = now }
		view[id].by = ply
		local b = BoneOf(body, entry)
		local m = b and body:GetBoneMatrix(b)
		if not m then return end
		local pos, ang = LocalToWorld(entry.OffsetPos, entry.OffsetAng, m:GetTranslation(), m:GetAngles())
		local s = PO.Seat(body, entry, pos, ang)
		if not s then return end
		st.tug = s.tug
		local len = s.butt:Distance(s.neck)
		local axis = s.axis
		if entry.Two then
			-- both on the shaft, as near as it comes to the chest
			local chest = fr.mid + fr.fwd * 15 - fr.up * 7
			local near = clamp((s.butt - chest):Dot(axis), 3, math.max(len - 14, 3))
			st.near = st.near and Lerp(1 - math.exp(-dt * 5), st.near, near) or near
			local a, c = s.butt - axis * st.near, s.butt - axis * (st.near + math.min(12, math.max(len - st.near - 2, 5)))
			if st.swap == nil then st.swap = (a - c):Dot(fr.right) < -2 end
			if st.swap then a, c = c, a end
			local ra, rp = Fist(fr, "R", a, axis, st)
			local la, lp = Fist(fr, "L", c, axis, st)
			st.R, st.L = { rp, ra }, { lp, la }
			st.shutL = 1
		else
			local ra, rp = Fist(fr, "R", s.butt - axis * math.min(len * 0.5, 2.6), axis, st)
			st.R = { rp, ra }
			-- the left one round their side, next to it
			local deep = s.wound + fr.fwd * 3.5 + fr.up * 2.5
			local tr = util.TraceLine({ start = deep - fr.right * 17, endpos = deep, filter = ply, mask = MASK_SHOT })
			local at = tr.Entity == body and tr.HitPos or deep - fr.right * 7
			local rel = at - s.wound
			st.rel = st.rel and LerpVector(1 - math.exp(-dt * 9), st.rel, rel) or rel
			st.L = { s.wound + st.rel - fr.right * 0.4, H.PalmAngle(fr.fwd * 0.75 + fr.up * 0.55 + fr.right * 0.15, fr.right + fr.fwd * 0.25) }
			-- on their feet: by the shoulder
			local sh = body:IsPlayer() and body.hgVicS
			if sh then
				local near = sh[1]:Dot(fr.right) < sh[2]:Dot(fr.right) and sh[1] or sh[2]
				st.L = { near - fr.fwd * 3.6 - fr.up * 0.6 + fr.right * 0.8, H.PalmAngle(fr.up * 0.85 + fr.fwd * 0.35 - fr.right * 0.2, fr.fwd + fr.up * -0.25) }
			end
			-- a handful of them: open as it goes there, then the fingers dig in
			st.shutL = 0.25 + 0.5 * H.Ease((st.w - 0.7) / 0.3)
		end
		if PO.Brace then PO.Brace(ply, body, fr, st, entry) end
	end
	if not st.R or not st.L then return end

	-- the right hand comes over it, then closes
	local close = H.Ease((st.w - 0.55) / 0.45)
	for _, side in ipairs({ "R", "L" }) do
		local h = st[side]
		if side == "R" and hg.CanUseRightHand(ply) or side == "L" and hg.CanUseLeftHand(ply) then
			ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
			H.ElbowOut(ply, fr, side, 10, 11, 2)
			H.Place(ply, wpn, side, H.Reach(fr, side, H.WristFor(h[1], h[2]), 23), h[2], w)
			Shut(ply, side, st, close * w * (side == "L" and st.shutL or 1), (side == "R" or st.shutL == 1) and 0.8 or nil)
		end
	end
end

-- (PO.Body, the weight behind it: cl_pullout_pose.lua)

---------------------------------------------------------------------------
-- client: sound, blood and the prompt
---------------------------------------------------------------------------
local SOUNDS = { "pull_out_1.ogg", "pull_out_2.wav", "pull_out_3.wav", "pull_out_5.ogg" }
net.Receive("hg_pullout_sound", function()
	local i, pos = net.ReadUInt(3), net.ReadVector()
	sound.PlayFile("sound/stuckmelee/" .. (SOUNDS[i] or SOUNDS[1]), "3d", function(ch)
		if not IsValid(ch) then return end
		ch:SetPos(pos)
		ch:Set3DFadeDistance(90, 1200)
		ch:SetVolume(0.8)
	end)
	if not hg.addBloodPart or pos:DistToSqr(EyePos()) > 900 * 900 then return end
	for _ = 1, i == 4 and 16 or 6 do
		hg.addBloodPart(pos + VectorRand(-1, 1), VectorRand(-38, 38) + UP * rand(5, 45), nil, rand(0.6, 1.5), rand(0.6, 1.5), false, false)
	end
end)

-- the head turns to it as the hands go there
hook.Add("CreateMove", "hg_pullout", function(cmd)
	local ply = LocalPlayer()
	local body = IsValid(ply) and PO.On(ply)
	if not body then return end
	local t = CurTime() - ply:GetNWFloat("hg_pull_start", 0)
	if t < 0 or t > (ply:GetNWBool("hg_pull_two", false) and 1.6 or 0.7) then return end
	local entry = FindEntry(body)
	if not entry then return end
	local pos, wound = PO.Grip(ply, body, entry)
	if not pos then return end
	if entry.Two then pos = (pos + wound) * 0.5 end
	local a, want = cmd:GetViewAngles(), (pos - ply:EyePos()):Angle()
	local k = 1 - math.exp(-RealFrameTime() * 7)
	a.p, a.y = math.ApproachAngle(a.p, want.p, math.abs(math.AngleDifference(want.p, a.p)) * k), math.ApproachAngle(a.y, want.y, math.abs(math.AngleDifference(want.y, a.y)) * k)
	cmd:SetViewAngles(a)
end)

local K = hg.Kit
if K and K.Fonts then
	K.Fonts("pullout", function(mk)
		mk("FracPull", 40, 500, K.HEAD)
		mk("FracPullS", 15, 500)
	end)
end
local shown, shownOut, col = 0, 0, Color(255, 255, 255)
hook.Add("HUDPaint", "hg_pullout", function()
	local ply = LocalPlayer()
	local body = IsValid(ply) and PO.On(ply)
	local on = body and ply:GetNWFloat("hg_pull_free", 0) == 0
	shown = math.Approach(shown, on and 1 or 0, RealFrameTime() * 5)
	if shown <= 0 then return end
	K = K or hg.Kit
	if not K then return end
	local U = K.U
	local x, y = ScrW() / 2, ScrH() * 0.72
	local grip = clamp((CurTime() - ply:GetNWFloat("hg_pull_at", 0)) / 0.7, 0, 1)
	local strain = ply:GetNWFloat("hg_pull_strain", 0)
	local a = shown
	-- the word is painted over again as the grip comes back: whole, it is time to pull
	local jolt = math.exp(-math.max(CurTime() - ply:GetNWFloat("hg_pull_at", 0), 0) * 9)
	local jx, jy = math.sin(CurTime() * 47) * U(2.5) * strain, U(7) * jolt + math.cos(CurTime() * 41) * U(1.5) * strain
	K.Painted("PULL", "FracPull", x + U(22) + jx, y + jy, 1, math.max(grip, strain), a)
	local tip = hg.Tip("struggle")
	if tip then K.Key(x - U(104) + jx * 0.4, y - U(13), "E", 255 * a, grip >= 1 or strain > 0) end
	-- the thing itself: how much of it is still in there
	local out = body and body:GetNWFloat("hg_pull_out", 0) or 0
	shownOut = Lerp(1 - math.exp(-RealFrameTime() * 12), body and shownOut or 0, out)
	local w, by = U(210), y + U(40)
	K.Stroke(x - w / 2 - U(6), by - U(7), w * 1.06 * (1 - shownOut * 0.94), U(17), 1, 126, 20, 16, 235 * a)
	local slide = w * 0.5 * shownOut
	surface.SetDrawColor(214, 210, 200, 225 * a)
	surface.DrawRect(x - w / 2 + slide, by, w - slide, U(2))
	surface.DrawRect(x + w / 2 - U(1), by - U(5), U(2), U(12))
	surface.DrawRect(x + w / 2, by - U(1), U(34), U(4))
	col.a = 120 * a
	if tip then draw.SimpleText("press it over and over to pull, walk away to let go", "FracPullS", x, by + U(22), col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
end)
