-- Forced / automatic unconscious postures.
--
-- Automatic selection happens once when a body becomes unconscious, based on
-- brain damage and the damage type that caused it:
--   0-5%   brain: 66% posture 1 (coin flip: slack pose / fencing response)
--   5-12%  brain: 37% posture 2
--   >12%   brain: 15% (melee) / 5% (gunshot) posture 3
--
-- Superadmin:
--   hg_posture_force 0     auto (no forced variant)
--   hg_posture_force 1|2|3 force that variant on unconscious bodies
if not SERVER then return end

local POSTURES = {
	-- Posture 1 has two equally likely bodies: the original slack pose and the
	-- fencing response (one arm up, the other down). The 66% trigger is rolled
	-- once; the sub-variant is then chosen once for that body.
	[1] = {
		{
			male09 = {
				[1] = Angle(0.000, 0.000, 0.000),
				[2] = Angle(-9.516, -71.500, 0.000),
				[3] = Angle(5.669, -93.543, 0.000),
				[4] = Angle(2.835, -96.378, 0.000),
				[5] = Angle(-90.709, 31.181, 0.000),
				[6] = Angle(42.500, 170.000, 0.000),
				[7] = Angle(-90.709, -138.898, 0.000),
				[8] = Angle(0.000, 0.000, 0.000),
				[9] = Angle(0.000, 0.000, 0.000),
				[10] = Angle(0.000, 0.000, 0.000),
				[11] = Angle(0.000, 0.000, 0.000),
				[12] = Angle(0.000, 0.000, 0.000),
				[13] = Angle(0.000, 0.000, 0.000),
				[14] = Angle(0.000, 0.000, 0.000),
			},
			female06 = {
				[1] = Angle(0.000, 0.000, 0.000),
				[2] = Angle(-9.516, -71.500, 0.000),
				[3] = Angle(5.669, -93.543, 0.000),
				[4] = Angle(2.835, -96.378, 0.000),
				[5] = Angle(-90.709, 31.181, 0.000),
				[6] = Angle(34.500, -170.000, 0.000),
				[7] = Angle(107.717, 25.512, 0.000),
				[8] = Angle(0.000, 0.000, 0.000),
				[9] = Angle(0.000, 0.000, 0.000),
				[10] = Angle(0.000, 0.000, 0.000),
				[11] = Angle(0.000, 0.000, 0.000),
				[12] = Angle(0.000, 0.000, 0.000),
				[13] = Angle(0.000, 0.000, 0.000),
				[14] = Angle(0.000, 0.000, 0.000),
			},
		},
		{
			-- Fencing response: arms flexed up, hands rotated, legs untouched.
			male09 = {
				[1] = Angle(0.000, 0.000, 0.000),
				[2] = Angle(-2.000, -96.000, 0.000),
				[3] = Angle(-2.000, -96.000, 0.000),
				[4] = Angle(-5.000, -88.000, 0.000),
				[5] = Angle(-68.031, 0.000, 42.520),
				[6] = Angle(-5.000, -88.000, 0.000),
				[7] = Angle(87.874, 0.000, -31.181),
				[8] = Angle(0.000, 0.000, 0.000),
				[9] = Angle(0.000, 0.000, 0.000),
				[10] = Angle(0.000, 0.000, 0.000),
				[11] = Angle(0.000, 0.000, 0.000),
				[12] = Angle(0.000, 0.000, 0.000),
				[13] = Angle(0.000, 0.000, 0.000),
				[14] = Angle(0.000, 0.000, 0.000),
			},
			female06 = {
				[1] = Angle(0.000, 0.000, 0.000),
				[2] = Angle(-2.000, -96.000, 0.000),
				[3] = Angle(-2.000, -96.000, 0.000),
				[4] = Angle(-5.000, -88.000, 0.000),
				[5] = Angle(-68.031, 0.000, 42.520),
				[6] = Angle(-5.000, -88.000, 0.000),
				[7] = Angle(87.874, 0.000, -31.181),
				[8] = Angle(0.000, 0.000, 0.000),
				[9] = Angle(0.000, 0.000, 0.000),
				[10] = Angle(0.000, 0.000, 0.000),
				[11] = Angle(0.000, 0.000, 0.000),
				[12] = Angle(0.000, 0.000, 0.000),
				[13] = Angle(0.000, 0.000, 0.000),
				[14] = Angle(0.000, 0.000, 0.000),
			},
		},
	},
	[2] = {
		male09 = {
			[1] = Angle(0.000, 0.000, 0.000),
			[2] = Angle(-28.346, 0.000, 0.000),
			[3] = Angle(34.016, 0.000, 0.000),
			[4] = Angle(-14.173, -127.559, 0.000),
			[5] = Angle(-180.000, 14.173, -59.528),
			[6] = Angle(0.000, -136.063, 0.000),
			[7] = Angle(180.000, -5.669, 59.528),
			[8] = Angle(0.000, 0.000, 0.000),
			[9] = Angle(0.000, 0.000, 0.000),
			[10] = Angle(0.000, 0.000, 0.000),
			[11] = Angle(0.000, 0.000, 0.000),
			[12] = Angle(0.000, 0.000, 0.000),
			[13] = Angle(0.000, 0.000, 0.000),
			[14] = Angle(0.000, 0.000, 0.000),
		},
		female06 = {
			[1] = Angle(0.000, 0.000, 0.000),
			[2] = Angle(-14.173, -2.835, 0.000),
			[3] = Angle(14.173, 0.000, 0.000),
			[4] = Angle(0.000, -141.732, 0.000),
			[5] = Angle(-167.244, 28.346, -59.528),
			[6] = Angle(0.000, -144.567, 0.000),
			[7] = Angle(180.000, 28.346, 56.693),
			[8] = Angle(0.000, 0.000, 0.000),
			[9] = Angle(0.000, 0.000, 0.000),
			[10] = Angle(0.000, 0.000, 0.000),
			[11] = Angle(0.000, 0.000, 0.000),
			[12] = Angle(0.000, 0.000, 0.000),
			[13] = Angle(0.000, 0.000, 0.000),
			[14] = Angle(0.000, 0.000, 0.000),
		},
	},
	[3] = {
		male09 = {
			[1] = Angle(0.000, 0.000, 0.000),
			[2] = Angle(-36.850, 0.000, 0.000),
			[3] = Angle(34.016, 0.000, 0.000),
			[4] = Angle(36.850, 0.000, 0.000),
			[5] = Angle(0.000, 48.189, 0.000),
			[6] = Angle(-34.016, 0.000, 0.000),
			[7] = Angle(0.000, 48.189, 0.000),
			[8] = Angle(0.000, 0.000, 0.000),
			[9] = Angle(0.000, 0.000, 0.000),
			[10] = Angle(0.000, 0.000, 0.000),
			[11] = Angle(0.000, 0.000, 0.000),
			[12] = Angle(0.000, 0.000, 0.000),
			[13] = Angle(0.000, 0.000, 0.000),
			[14] = Angle(0.000, 0.000, 0.000),
		},
		female06 = {
			[1] = Angle(0.000, 0.000, 0.000),
			[2] = Angle(-31.181, 0.000, 0.000),
			[3] = Angle(28.346, 0.000, 0.000),
			[4] = Angle(28.346, 0.000, 0.000),
			[5] = Angle(0.000, 48.189, 0.000),
			[6] = Angle(-25.512, 0.000, 0.000),
			[7] = Angle(0.000, 48.189, 0.000),
			[8] = Angle(0.000, 0.000, 0.000),
			[9] = Angle(0.000, 0.000, 0.000),
			[10] = Angle(0.000, 0.000, 0.000),
			[11] = Angle(0.000, 0.000, 0.000),
			[12] = Angle(0.000, 0.000, 0.000),
			[13] = Angle(0.000, 0.000, 0.000),
			[14] = Angle(0.000, 0.000, 0.000),
		},
	},
}

-- Extra stiffness, especially for hands/forearms.
local STIFFNESS = {
	[1] = 1.25,
	[2] = 1.45,
	[3] = 1.45,
	[4] = 1.9,
	[5] = 2.6,
	[6] = 1.9,
	[7] = 2.6,
	[8] = 1.2,
	[9] = 1.2,
	[10] = 1.25,
	[11] = 1.2,
	[12] = 1.2,
	[13] = 1.2,
	[14] = 1.2,
}

local forcedVariant = 0
local neutralBase = {}

local function realPhys(rag, physBone)
	return hg.realPhysNum and hg.realPhysNum(rag, physBone) or physBone
end

local function AngleError(a, b)
	local function d(x, y)
		local v = (x - y) % 360
		if v > 180 then v = v - 360 elseif v < -180 then v = v + 360 end
		return math.abs(v)
	end

	return d(a.p, b.p) + d(a.y, b.y) + d(a.r, b.r)
end

local function GetRagdoll(owner, org)
	if IsValid(owner) and owner:IsPlayer() then
		if IsValid(owner.FakeRagdoll) then return owner.FakeRagdoll end
		if IsValid(owner:GetNWEntity("RagdollDeath")) then return owner:GetNWEntity("RagdollDeath") end
	end

	if IsValid(owner) and owner:IsRagdoll() then return owner end
	if org and IsValid(org.owner) and org.owner:IsRagdoll() then return org.owner end
end

local function IsDeadPlayerBody(rag)
	if not IsValid(rag) then return false end
	local ply = rag.ply
		or (IsValid(rag.bull) and rag.bull.ply)
		or (rag.GetNWEntity and rag:GetNWEntity("ply"))
	return IsValid(ply) and ply:IsPlayer() and not ply:Alive()
end

local function GetNeutralBase(rag)
	local model = string.lower(rag:GetModel() or "")
	if neutralBase[model] then return neutralBase[model] end

	local probe = ents.Create("prop_ragdoll")
	if not IsValid(probe) then return end

	probe:SetModel(rag:GetModel())
	probe:SetPos(rag:GetPos())
	probe:SetAngles(angle_zero)
	probe:SetNoDraw(true)
	probe:SetSolid(SOLID_NONE)
	probe:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
	probe:Spawn()

	local reference = probe:GetPhysicsObjectNum(realPhys(probe, 0))
	if not IsValid(reference) then
		probe:Remove()
		return
	end

	local referenceAng = reference:GetAngles()
	local base = {}

	for physBone = 1, 14 do
		local phys = probe:GetPhysicsObjectNum(realPhys(probe, physBone))
		if IsValid(phys) then
			local _, ang = WorldToLocal(vector_origin, phys:GetAngles(), vector_origin, referenceAng)
			base[physBone] = ang
		end
	end

	probe:Remove()
	neutralBase[model] = base
	return base
end

local function IsMelee(dmgInfo)
	return dmgInfo ~= nil and dmgInfo:IsDamageType(DMG_CLUB + DMG_SLASH)
end

local function IsGunshot(dmgInfo)
	return dmgInfo ~= nil and dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT)
end

hook.Add("HomigradDamage", "hg_posture_cause", function(victim, dmgInfo)
	local ply = victim
	if IsValid(ply) and not ply:IsPlayer() then ply = hg.RagdollOwner(ply) or ply end
	local org = IsValid(ply) and ply.organism or (IsValid(victim) and victim.organism)
	if not org then return end

	if IsMelee(dmgInfo) then
		org.hgPostureCause = "melee"
	elseif IsGunshot(dmgInfo) then
		org.hgPostureCause = "gunshot"
	end
end)

local function ChooseVariant(org)
	if forcedVariant > 0 then return forcedVariant end

	local brain = org.brain or 0

	-- Posture 1 has no minimum brain damage; it can happen on any knockout
	-- below the posture 2 range.
	if brain <= 0.05 then
		if math.random() < 0.66 then return 1 end
	elseif brain <= 0.12 then
		if math.random() < 0.37 then return 2 end
	elseif brain > 0.12 then
		if org.hgPostureCause == "melee" and math.random() < 0.15 then return 3 end
		if org.hgPostureCause == "gunshot" and math.random() < 0.05 then return 3 end
	end
end

local function ChooseSubVariant(variant)
	-- Posture 1 is a coin flip between the slack body and the fencing response.
	if variant == 1 then return math.random(2) end
	return 1
end

local function GetOffsets(rag, variant, sub)
	local set = POSTURES[variant]
	if not set then return end

	-- Variant 1 stores a list of equally likely bodies instead of one set.
	if set[1] then
		set = set[math.Clamp(sub or 1, 1, #set)]
		if not set then return end
	end

	local female = string.find(string.lower(rag:GetModel() or ""), "female", 1, true) ~= nil
	return female and set.female06 or set.male09
end

local function DrivePose(rag, variant, sub)
	if not IsValid(rag) or not hg.ShadowControl then return end

	-- Posture 2 keeps the hands clenched; the client applies the finger pose.
	local clench = variant == 2 and 1 or 0
	if rag:GetNWInt("hgPostureClench", 0) ~= clench then
		rag:SetNWInt("hgPostureClench", clench)
	end

	local reference = rag:GetPhysicsObjectNum(realPhys(rag, 0))
	if not IsValid(reference) then return end

	local offsets = GetOffsets(rag, variant, sub)
	if not offsets then return end

	local base = rag.hgForcedPostureBase
	if not base or rag.hgForcedPostureVariant ~= variant then
		base = GetNeutralBase(rag)
		rag.hgForcedPostureBase = base
		rag.hgForcedPostureVariant = variant
	end
	if not base then return end

	local referenceAng = reference:GetAngles()

	-- The pelvis micro-rotates every physics tick. Rebuilding every target
	-- from that noise moved the hands each tick, which read as jitter. Keep
	-- the last target set until the pelvis actually rotates.
	local cache = rag.hgForcedPostureTargets
	if not cache or cache.variant ~= variant or cache.sub ~= sub then
		cache = { variant = variant, sub = sub, ref = referenceAng, targets = {} }
		rag.hgForcedPostureTargets = cache
	elseif AngleError(cache.ref, referenceAng) > 1.5 then
		cache.ref = referenceAng
		cache.targets = {}
	end

	for physBone = 1, 14 do
		local offset = offsets[physBone]
		local neutral = base[physBone]

		if offset and neutral then
			local targetAng = cache.targets[physBone]
			if not targetAng then
				local _, localAng = LocalToWorld(vector_origin, offset, vector_origin, neutral)
				_, targetAng = LocalToWorld(vector_origin, localAng, vector_origin, cache.ref)
				cache.targets[physBone] = targetAng
			end

			local phys = rag:GetPhysicsObjectNum(realPhys(rag, physBone))
			if IsValid(phys) then
				local stiffness = STIFFNESS[physBone] or 1.2

				-- Deadband: if the bone is already close, leave it alone. This
				-- removes the per-tick micro-corrections that read as jitter.
				if AngleError(phys:GetAngles(), targetAng) > 0.9 then
					hg.ShadowControl(rag, physBone, 0.001, targetAng,
						1700 * stiffness, 110 * stiffness)
				end
			end
		end
	end
end

local function ClearRagdollCache(rag)
	if not IsValid(rag) then return end
	rag.hgForcedPostureBase = nil
	rag.hgForcedPostureVariant = nil
	rag.hgForcedPostureTargets = nil
	if rag:GetNWInt("hgPostureClench", 0) ~= 0 then
		rag:SetNWInt("hgPostureClench", 0)
	end
end

hook.Add("Org Clear", "hg_posture_force_clear", function(org)
	local owner = org.owner
	if IsValid(owner) then
		ClearRagdollCache(owner.FakeRagdoll)
		ClearRagdollCache(owner:IsRagdoll() and owner or nil)
	end

	org.hgPostureVariant = nil
	org.hgPostureSub = nil
	org.hgWasOtrub = false
	org.hgPostureCause = nil
end)

hook.Add("Org Think", "hg_posture_force", function(owner, org)
	if not org then return end

	if not org.otrub then
		if org.hgWasOtrub then
			org.hgWasOtrub = false
			org.hgPostureVariant = nil
			org.hgPostureSub = nil
			ClearRagdollCache(IsValid(owner) and (owner.FakeRagdoll or owner:GetNWEntity("RagdollDeath")) or org.owner)
		end
		return
	end

	if not org.hgWasOtrub then
		org.hgWasOtrub = true

		-- Brain-caused only: a blood-loss or hypoxia faint must not posture.
		if hg.HasHeadTrauma and hg.HasHeadTrauma(org) then
			org.hgPostureVariant = ChooseVariant(org)
			org.hgPostureSub = org.hgPostureVariant and ChooseSubVariant(org.hgPostureVariant) or nil
		else
			org.hgPostureVariant = nil
			org.hgPostureSub = nil
		end
	end

	if forcedVariant > 0 and (org.hgPostureVariant ~= forcedVariant or not org.hgPostureSub) then
		org.hgPostureVariant = forcedVariant
		org.hgPostureSub = ChooseSubVariant(forcedVariant)
	end

	if not org.hgPostureVariant then return end

	-- A posture keeps the victim down: force the ragdoll and block getup while
	-- the posture is active. Released when the posture clears (on waking).
	if hg.ForceDown and IsValid(owner) and owner:IsPlayer() then
		hg.ForceDown(owner, 0.5, "posture")
	end

	-- Player corpses are left alone; organism NPCs become their ragdoll when
	-- down (their organism always reports alive = false, so check the owner).
	if IsValid(owner) and owner:IsPlayer() and not owner:Alive() then return end

	local rag = GetRagdoll(owner, org)
	-- Ragdoll_Create bodies (hgFakeStartTime) keyed on a ragdoll are player
	-- corpses, not organism NPCs. Player corpses are deliberately left alone.
	local playerCorpse = IsValid(owner) and not owner:IsPlayer()
		and IsValid(rag) and rag.hgFakeStartTime
	if IsValid(rag) and not playerCorpse and not IsDeadPlayerBody(rag) then
		DrivePose(rag, org.hgPostureVariant, org.hgPostureSub)
	end
end)

concommand.Add("hg_posture_force", function(ply, cmd, args)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	if not ply:IsSuperAdmin() then return end

	local value = tonumber(args and args[1]) or 0
	forcedVariant = math.Clamp(math.floor(value), 0, 3)

	if forcedVariant == 0 then
		for _, org in pairs(hg.organism.list or {}) do
			org.hgPostureVariant = nil
			org.hgPostureSub = nil
			org.hgWasOtrub = false
			local owner = org.owner
			if IsValid(owner) then
				ClearRagdollCache(owner.FakeRagdoll)
				ClearRagdollCache(owner:IsRagdoll() and owner or nil)
			end
		end
		ply:ChatPrint("[PostureMaker] automatic postures enabled")
	else
		ply:ChatPrint("[PostureMaker] forcing posture " .. forcedVariant
			.. (forcedVariant == 1 and " (random slack/fencing)" or ""))
	end
end)
