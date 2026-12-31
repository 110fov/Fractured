-- Forced / automatic unconscious postures.
--
-- Works together with organism/sv_brainfuckv2.lua (postures from 12% brain
-- damage) and sv_tonic.lua (stiffening, tremor and release of every pose).
--
-- Automatic selection happens once when a body becomes unconscious, based on
-- brain damage and the damage type that caused it:
--   0-5%   brain: 66% posture 1 (fencing response)
--   5-12%  brain: 37% posture 2
--   >12%   brain: 15% (melee) / 5% (gunshot) posture 3, if remorse poses nothing
--
-- Superadmin:
--   hg_posture_force 0     auto (no forced variant)
--   hg_posture_force 1|2|3 force that variant on unconscious bodies
--
-- When hg_euphoria is on, the pose is driven by the animated active ragdoll
-- (models/areanims/model_anim.mdl). The per-tick force poses below stay as the
-- fallback for hg_euphoria 0 or a missing model.
if not SERVER then return end

local POSTURES = {
	-- Posture 1 is the fencing response (one arm up, the other down).
	[1] = {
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
			[2] = Angle(-34.000, -5.500, 0.000),
			[3] = Angle(37.000, -8.000, 0.000),
			[4] = Angle(38.000, -12.500, 0.000),
			[5] = Angle(-13.500, -35.000, 180.000),
			[6] = Angle(-37.500, -6.500, 0.000),
			[7] = Angle(17.000, -36.500, 178.583),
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
			[2] = Angle(-24.000, -5.500, 0.000),
			[3] = Angle(26.000, -12.500, 0.000),
			[4] = Angle(28.500, 1.000, 0.000),
			[5] = Angle(-13.500, -36.000, 180.000),
			[6] = Angle(-31.000, -1.500, 0.000),
			[7] = Angle(7.500, -29.500, 178.583),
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

-- Fencing with one arm stretched out in front and the other still flexed.
for _, arm in ipairs({ { 6, 7 }, { 4, 5 } }) do -- right, left (forearm, hand)
	local body = {}
	for model, angles in pairs(POSTURES[1][1]) do
		body[model] = table.Copy(angles)
		body[model][arm[1]] = Angle(0, -8, 0)
		body[model][arm[2]] = Angle(0, 0, 0)
	end
	table.insert(POSTURES[1], body)
end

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

-- A neck cut owns its own posture and animation cycles. While it runs (and
-- for a short grace around cleanup, so death ordering cannot sneak a pose in),
-- brain-damage posturing must stay completely off the body.
local function NeckCutOwns(org)
	if not org then return false end
	if hg.BrainOverNeck and hg.BrainOverNeck(org) then return false end
	if org.hgNeckSlashActive then return true end
	local at = org.hgNeckSlashAt
	return at ~= nil and (CurTime() - at) < 3
end

-- Active-ragdoll sequences from models/areanims/model_anim.mdl.
-- Curl uses the Euphoria sequence. Fencing and decerebrate use the old angle
-- tables as custom targets for the same active-ragdoll drive.
--
-- Available sequences: ragdoll, DeathPose1-4, Dying1-6, Tumbling,
-- LEFT_Tumbling, HeadshotLeft, HeadshotRight, Seizure, Cower, StuntWall,
-- Falling, NewHeadshot, HeadshotCurl, Burning, Balance, Drowning, Crawling,
-- Falling2, Decerebrate, StumbleV2.
local cvCurl = ConVarExists("hg_euphoria_curl_seq") and GetConVar("hg_euphoria_curl_seq") or CreateConVar(
	"hg_euphoria_curl_seq", "HeadshotCurl", FCVAR_ARCHIVE,
	"Active-ragdoll sequence for the curled/decorticate posture")

local EUPHORIA_STRENGTH = { [1] = 2.5, [2] = 2.5, [3] = 4 }

-- Curl only needs the upper body. Driving the pelvis/legs made the body spin
-- and slide, so variant 3 (decerebrate) keeps the full bone list.
local UPPER_BONES = {
	"ValveBiped.Bip01_Spine", "ValveBiped.Bip01_Spine1", "ValveBiped.Bip01_Spine2",
	"ValveBiped.Bip01_Spine4", "ValveBiped.Bip01_Neck1", "ValveBiped.Bip01_Head1",
	"ValveBiped.Bip01_L_Clavicle", "ValveBiped.Bip01_L_UpperArm",
	"ValveBiped.Bip01_L_Forearm", "ValveBiped.Bip01_L_Hand",
	"ValveBiped.Bip01_R_Clavicle", "ValveBiped.Bip01_R_UpperArm",
	"ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_R_Hand",
}

local EUPHORIA_BONES = { [2] = UPPER_BONES }

-- The old angle tables only drive these bones. Feeding them to the active
-- ragdoll as custom targets keeps the old fencing/decerebrate poses but holds
-- them smoothly instead of correcting every tick.
local POSE_BONES = {
	"ValveBiped.Bip01_Spine2",
	"ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_L_UpperArm",
	"ValveBiped.Bip01_L_Forearm", "ValveBiped.Bip01_L_Hand",
	"ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_R_Hand",
	"ValveBiped.Bip01_Head1",
}

-- Decorticate is a family of poses, not one fixed shape. Each unconscious
-- event picks one of these once and keeps it for that body.
local function PickDecorticateMode(rag)
	if not rag.hgDecorticateMode then
		local seq = cvCurl:GetString()
		local modes = { "old", "Decerebrate" }
		if seq ~= "" and seq ~= "Decerebrate" then
			table.insert(modes, seq)
		end

		rag.hgDecorticateMode = modes[math.random(#modes)]
	end

	return rag.hgDecorticateMode
end

local function UseOldPose(rag, variant, sub)
	if variant == 1 then return true end
	if variant == 2 then return PickDecorticateMode(rag) == "old" end
	return variant == 3
end

-- Postures only lock the torso, head and upper arms. Legs, hands and feet stay
-- free so the body still settles naturally instead of becoming a statue.
local POSTURE_STIFF_BONES = {
	["ValveBiped.Bip01_Spine"] = true,
	["ValveBiped.Bip01_Spine1"] = true,
	["ValveBiped.Bip01_Spine2"] = true,
	["ValveBiped.Bip01_Spine4"] = true,
	["ValveBiped.Bip01_Neck1"] = true,
	["ValveBiped.Bip01_Head1"] = true,
	["ValveBiped.Bip01_L_UpperArm"] = true,
	["ValveBiped.Bip01_L_Forearm"] = true,
	["ValveBiped.Bip01_R_UpperArm"] = true,
	["ValveBiped.Bip01_R_Forearm"] = true,
}

local function GetEuphoriaSeq(rag, variant)
	if variant == 2 then
		local mode = PickDecorticateMode(rag)
		return mode == "old" and cvCurl:GetString() or mode
	end
end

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

hook.Add("HomigradDamage", "hg_posture_cause", function(victim, dmgInfo, hitgroup)
	local ply = victim
	if IsValid(ply) and not ply:IsPlayer() then ply = hg.RagdollOwner(ply) or ply end
	local org = IsValid(ply) and ply.organism or (IsValid(victim) and victim.organism)
	if not org then return end

	if IsMelee(dmgInfo) then
		org.hgPostureCause = "melee"
	elseif IsGunshot(dmgInfo) then
		org.hgPostureCause = "gunshot"
	end

	-- New head trauma on an already-postured body pushes it to the next stage.
	if hitgroup == HITGROUP_HEAD and org.hgPostureVariant and org.hgPostureVariant < 3 then
		local dmg = dmgInfo and dmgInfo.GetDamage and dmgInfo:GetDamage() or 0
		if dmg > 0 then
			org.hgPostureTrauma = (org.hgPostureTrauma or 0) + dmg
		end
	end
end)

local function ChooseVariant(org)
	if forcedVariant > 0 then return forcedVariant end
	if hg.Tonic and not hg.Tonic.Enabled() then return end

	local brain = org.brain or 0

	-- from 12% brain damage the remorse postures (sv_brainfuckv2.lua) own the
	-- body and sv_tonic.lua stiffens it. Only when remorse rolled "no posture"
	-- may the rare one below still happen.
	if hg.brainfuckv2 and brain >= 0.12 and org.brainfuckv2Allowed ~= false then return end

	-- the hit bruised the brain itself (sv_organs.lua): a sure fencing response
	if brain < 0.12 and (org.hgFencingAt or 0) + 3 > CurTime() then return 1 end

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
	-- fencing: both arms up, or one flexed and the other stretched out
	return variant == 1 and math.random(#POSTURES[1]) or 1
end

-- Postures climb one step at a time: fencing -> decorticate -> decerebrate.
-- They only climb when new head trauma or new brain damage is added; otherwise
-- the current posture is held indefinitely.
local POSTURE_TRAUMA_STEP = 10
local POSTURE_BRAIN_STEP = 0.03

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

-- Moves the body into the pose. Holding it is sv_tonic.lua's job.
local function DrivePose(rag, variant, sub)
	if not IsValid(rag) or (hg.Motor and hg.Motor.Busy(rag, 4)) then return end
	-- the muscles do it now (fake/sv_posture_motor.lua). What follows is only left for the
	-- death out of a neck cut, which keeps them off the body
	if hg.Posture and not NeckCutOwns(rag.organism or IsValid(rag.ply) and rag.ply.organism or {}) then
		return hg.Posture.Play(rag, variant, sub, 1.4)
	end

	-- Decorticate and decerebrate keep the hands clenched; the client applies
	-- the finger pose.
	local clench = (variant == 2 or variant == 3) and 1 or 0
	if rag:GetNWInt("hgPostureClench", 0) ~= clench then
		rag:SetNWInt("hgPostureClench", clench)
	end

	-- Preferred: the active-ragdoll drive holds the pose. No per-tick force
	-- spam, so it cannot twitch or fight the fake control loop.
	if hg.Euphoria and hg.Euphoria.Enabled() then
		if UseOldPose(rag, variant, sub) then
			-- Euphoria has no true fencing or decerebrate animation, so the old
			-- angle tables are fed into the same angular drive as custom targets.
			local offsets = GetOffsets(rag, variant, sub)
			local base = rag.hgForcedPostureBase

			if not base or rag.hgForcedPostureVariant ~= variant then
				base = GetNeutralBase(rag)
				rag.hgForcedPostureBase = base
				rag.hgForcedPostureVariant = variant
			end

			local reference = rag:GetPhysicsObjectNum(realPhys(rag, 0))
			if offsets and base and IsValid(reference) then
				local referenceAng = reference:GetAngles()
				local cache = rag.hgEuphoriaPoseCache

				if not cache or cache.variant ~= variant or cache.sub ~= sub
					or AngleError(cache.ref, referenceAng) > 5 then
					cache = { variant = variant, sub = sub, ref = referenceAng, targets = {} }

					for physBone = 1, 14 do
						local neutral = base[physBone]
						if neutral then
							local offset = offsets[physBone] or angle_zero
							local _, localAng = LocalToWorld(vector_origin, offset, vector_origin, neutral)
							local _, targetAng = LocalToWorld(vector_origin, localAng, vector_origin, cache.ref)
							cache.targets[realPhys(rag, physBone)] = targetAng
						end
					end

					rag.hgEuphoriaPoseCache = cache
				end

				if hg.Euphoria.Drive(rag, nil, {
					strength = EUPHORIA_STRENGTH[variant] or 2.5,
					bones = POSE_BONES,
					targets = cache.targets,
				}) then
					return
				end
			end
		else
			local seq = GetEuphoriaSeq(rag, variant)
			if rag.hgEuphoriaSeq ~= seq or rag.hgEuphoriaVariant ~= variant or rag.hgEuphoriaSub ~= sub then
				rag.hgEuphoriaSeq = seq
				rag.hgEuphoriaVariant = variant
				rag.hgEuphoriaSub = sub
			end

			if seq and hg.Euphoria.Drive(rag, seq, {
				strength = EUPHORIA_STRENGTH[variant] or 2.5,
				-- Freeze the animation: a looping reaction animation made the
				-- body keep twitching and read like a seizure.
				rate = 0,
				bones = EUPHORIA_BONES[variant],
			}) then
				return
			end
		end
	end

	if not hg.ShadowControl then return end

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

local function ClearRagdollCache(rag, keepStiffen)
	if not IsValid(rag) then return end
	rag.hgForcedPostureBase = nil
	rag.hgForcedPostureVariant = nil
	rag.hgForcedPostureTargets = nil
	rag.hgEuphoriaSeq = nil
	rag.hgEuphoriaVariant = nil
	rag.hgEuphoriaSub = nil
	rag.hgEuphoriaPoseCache = nil
	rag.hgDecorticateMode = nil
	rag.hgTonic = nil
	if rag:GetNWInt("hgPostureClench", 0) ~= 0 then
		rag:SetNWInt("hgPostureClench", 0)
	end
	if hg.Euphoria then
		hg.Euphoria.Stop(rag, true)
		if not keepStiffen and hg.Euphoria.Unstiffen then hg.Euphoria.Unstiffen(rag) end
	end
end

-- hg_posture_dead 1 lets fresh bodies posture and tremble too. Off: whatever was going
-- on in the body stops when it dies and it goes limp.
local cvDead = CreateConVar("hg_posture_dead", "0", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Posturing and trembling after death", 0, 1)
function hg.PostureDead() return cvDead:GetBool() end

-- Used when a heavier hit overrides an existing posture. Leaves the body as a
-- normal limp ragdoll instead of a posed/stiffened one.
function hg.ClearPosture(org, keepStiffen)
	if not org then return end
	local owner = org.owner

	org.hgPostureVariant = nil
	org.hgPostureSub = nil
	org.hgPostureCause = nil
	org.hgPostureRag = nil
	org.hgPostureTrauma = 0
	org.hgPostureBrainBase = nil
	org.hgPostureForced = nil
	-- While still unconscious, keep the "already postured" latch so the next
	-- think tick does not immediately choose a new posture.
	org.hgWasOtrub = org.otrub and true or false
	if org.hgDownReason == "posture" then org.hgDownUntil = nil end

	if IsValid(owner) then
		ClearRagdollCache(owner.FakeRagdoll, keepStiffen)
		ClearRagdollCache(owner:IsRagdoll() and owner or nil, keepStiffen)
		ClearRagdollCache(owner:GetNWEntity("RagdollDeath"), keepStiffen)
	end
end

-- Lazarus sign: a brief decorticate arm raise/drop in a brain-dead body.
-- The reflex must not fight an active posture or stiffening.
function hg.PlayLazarusSign(rag)
	if not hg.PostureDead() or not IsValid(rag) or not rag:IsRagdoll() or rag.hgLazarusActive then return false end
	local org = IsValid(rag.ply) and rag.ply.organism or rag.organism
	if NeckCutOwns(org) then return false end
	local tonic = rag.hgTonic
	if rag.hgForcedPostureVariant or (tonic and tonic.phase ~= "done") then return false end
	if rag.hgDecerebrateRigidity then return false end
	if hg.Euphoria and hg.Euphoria.Stiffened and hg.Euphoria.Stiffened[rag] then return false end

	rag.hgLazarusActive = true
	DrivePose(rag, 2, 1)

	timer.Simple(1.2, function()
		if not IsValid(rag) then return end
		-- the reflex must not start the stiffening waves over
		local keep = rag.hgTonic
		ClearRagdollCache(rag)
		rag.hgTonic = keep
		rag.hgLazarusActive = nil
	end)

	return true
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
	org.hgPostureRag = nil
	org.hgPostureTrauma = 0
	org.hgPostureBrainBase = nil
	org.hgPostureForced = nil
	org.hgPostureWant = nil
	org.hgFencingAt = nil
end)

-- Waking up releases the posture immediately. No fade, no continued pose while
-- the player is conscious again.
hook.Add("HG_OnWakeOtrub", "hg_posture_wake", function(owner)
	local org = IsValid(owner) and owner.organism
	if org then
		org.hgWasOtrub = false
		org.hgPostureVariant = nil
		org.hgPostureSub = nil
		org.hgPostureTrauma = 0
		org.hgPostureBrainBase = nil
		org.hgPostureForced = nil
		if org.hgDownReason == "posture" then org.hgDownUntil = nil end
		ClearRagdollCache(org.hgPostureRag)
		org.hgPostureRag = nil
	end

	if IsValid(owner) then
		ClearRagdollCache(owner.FakeRagdoll)
		ClearRagdollCache(owner:GetNWEntity("RagdollDeath"))
	end
end)

hook.Add("Org Think", "hg_posture_force", function(owner, org)
	if not org then return end

	-- Neck cut priority: clear any posture chosen before the cut and do not
	-- choose another one while the cut's procedural pose is running.
	if NeckCutOwns(org) then
		if org.hgPostureVariant or org.hgPostureSub or org.hgPostureRag then
			if hg.ClearPosture then
				hg.ClearPosture(org)
			else
				org.hgPostureVariant = nil
				org.hgPostureSub = nil
				org.hgPostureRag = nil
			end
		end
		return
	end

	if not org.otrub then
		if org.hgWasOtrub then
			org.hgWasOtrub = false
			org.hgPostureVariant = nil
			org.hgPostureSub = nil
			org.hgPostureTrauma = 0
			org.hgPostureBrainBase = nil
			org.hgPostureForced = nil
			if org.hgDownReason == "posture" then org.hgDownUntil = nil end
			ClearRagdollCache(org.hgPostureRag)
			org.hgPostureRag = nil
			ClearRagdollCache(IsValid(owner) and (owner.FakeRagdoll or owner:GetNWEntity("RagdollDeath")) or org.owner)
		end
		return
	end

	if not org.hgWasOtrub then
		org.hgWasOtrub = true

		-- Brain-caused only: a blood-loss or hypoxia faint must not posture.
		if org.hgPostureWant then -- hg_posture_test
			org.hgPostureVariant = org.hgPostureWant
			org.hgPostureSub = ChooseSubVariant(org.hgPostureVariant)
			org.hgPostureTrauma = 0
			org.hgPostureBrainBase = org.brain or 0
			org.hgPostureForced = true
			org.hgPostureWant = nil
		elseif hg.HasHeadTrauma and hg.HasHeadTrauma(org) and not org.headamputated and (org.hgPostureOff or 0) < CurTime() then
			org.hgPostureVariant = ChooseVariant(org)
			org.hgPostureSub = org.hgPostureVariant and ChooseSubVariant(org.hgPostureVariant) or nil
			org.hgPostureTrauma = 0
			org.hgPostureBrainBase = org.brain or 0
		else
			org.hgPostureVariant = nil
			org.hgPostureSub = nil
			org.hgPostureTrauma = 0
			org.hgPostureBrainBase = nil
		end
	end

	if forcedVariant > 0 and (org.hgPostureVariant ~= forcedVariant or not org.hgPostureSub) then
		org.hgPostureVariant = forcedVariant
		org.hgPostureSub = ChooseSubVariant(forcedVariant)
		org.hgPostureTrauma = 0
		org.hgPostureBrainBase = org.brain or 0
	end
	if forcedVariant > 0 then org.hgPostureForced = true end

	-- one owner per body: a seizure, or a remorse posture once the damage is
	-- deep enough for one, takes over from here
	if org.hgPostureVariant and org.seizureActive then
		local body = org.hgPostureRag
		if IsValid(body) and hg.Euphoria and hg.Euphoria.Unstiffen then hg.Euphoria.Unstiffen(body, 0) end
		hg.ClearPosture(org)
		return
	end

	-- Deepen only when further head trauma or brain damage is added. If nothing
	-- new happens, the body stays at its current stage indefinitely.
	if not org.hgPostureForced and org.hgPostureVariant and org.hgPostureVariant < 3 then
		local brain = org.brain or 0
		if not org.hgPostureBrainBase then org.hgPostureBrainBase = brain end

		local trauma = org.hgPostureTrauma or 0
		local brainGain = math.max(brain - org.hgPostureBrainBase, 0)

		if trauma >= POSTURE_TRAUMA_STEP or brainGain >= POSTURE_BRAIN_STEP then
			-- Mostly the next step in order, but keep the old rare chance that a
			-- fresh hit produces decerebrate immediately.
			local leap = org.hgPostureCause == "melee" and 0.15 or 0.05
			local nextVariant = math.random() < leap and 3 or (org.hgPostureVariant + 1)

			org.hgPostureVariant = math.min(nextVariant, 3)
			org.hgPostureSub = ChooseSubVariant(org.hgPostureVariant)
			org.hgPostureTrauma = 0
			org.hgPostureBrainBase = brain
		end
	end

	if not org.hgPostureVariant then return end
	org.hgPostureDone = math.max(org.hgPostureDone or 0, org.brain or 0)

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
		org.hgPostureRag = rag
		local T = hg.Tonic
		if not T or T.Step(rag, org, T.VariantKind[org.hgPostureVariant], false, false) == "pose" then
			DrivePose(rag, org.hgPostureVariant, org.hgPostureSub)
		end
	end
end)

-- Curl/decerebrate can also appear briefly after death. Fencing stays
-- unconscious-only.
hook.Add("RagdollDeath", "hg_posture_death", function(ply, rag)
	if not hg.PostureDead() then
		local org = IsValid(ply) and ply.organism
		if not org or NeckCutOwns(org) then return end
		if hg.StopSeizure then hg.StopSeizure(org) end
		if IsValid(rag) and rag:IsRagdoll() then
			local posed = org.hgPostureVariant or org.brainfuckv2Posture or rag.hgTonic
			hg.ClearPosture(org)
			if posed then ClearRagdollCache(rag) end
		end
		return
	end
	if hg.Tonic and not hg.Tonic.Enabled() then return end
	if hg.CorpseStiffeningEnabled and not hg.CorpseStiffeningEnabled() then return end
	if not IsValid(rag) or not rag:IsRagdoll() then return end

	local org = IsValid(ply) and ply.organism
	if not org then return end
	if NeckCutOwns(org) then return end
	if org.headamputated or rag.noHead or (rag.GetNWBool and rag:GetNWBool("HG_NoHead")) then return end
	if org.hgDecerebrateRigidity or rag.hgDecerebrateRigidity then return end
	if not (hg.HasHeadTrauma and hg.HasHeadTrauma(org)) then return end
	if math.random() >= 0.5 then return end

	local variant = math.random(2) == 1 and 2 or 3
	local duration = math.Rand(10, 20)

	-- a body still folding up from the shot (sv_body_motor.lua) goes down first
	local function Pose()
		if not IsValid(rag) or not rag:IsRagdoll() then return end
		if hg.Motor and hg.Motor.Busy(rag, 4) then timer.Simple(0.3, Pose) return end
		if rag.hgDecerebrateRigidity or rag.noHead or rag.headexploded then return end
		-- the corpse has its own copy of the organism by now. Deep enough brain
		-- damage: sv_brainfuckv2.lua poses it and sv_tonic.lua holds it
		local body = rag.organism
		if body and (body.brainfuckv2Posture or body.headamputated) then return end
		if hg.Euphoria and ((hg.Euphoria.Frozen and hg.Euphoria.Frozen[rag])
			or (hg.Euphoria.Stiffened and hg.Euphoria.Stiffened[rag])) then return end

		DrivePose(rag, variant, 1)

		-- Let the pose settle, then lock it and stop pulling on it.
		timer.Simple(1.2, function()
			if not IsValid(rag) or rag.hgDecerebrateRigidity or not hg.Euphoria then return end
			local bones = POSTURE_STIFF_BONES
			if hg.Tonic and rag.organism then bones = hg.Tonic.LockBones(rag.organism, true) end
			if bones then hg.Euphoria.Stiffen(rag, math.max(duration - 1.2, 1), 0, bones) end
			hg.Euphoria.Stop(rag)
		end)

		timer.Simple(duration, function()
			if IsValid(rag) and not rag.hgDecerebrateRigidity then ClearRagdollCache(rag) end
		end)
	end
	timer.Simple(0.2, Pose)
end)

-- For other systems that own the body (the neck cut's heavy-calibre death):
-- drive a brain posture directly, bypassing the NeckCutOwns gates, and lock it
-- for `duration` seconds the same way a postured corpse is locked.
--   variant 2 = decorticate (arms flexed to the chest), 3 = decerebrate
hg.DriveBrainPosture = DrivePose
hg.ClearBrainPostureRag = ClearRagdollCache
function hg.LockBrainPosture(rag, variant, duration)
	if not IsValid(rag) or not rag:IsRagdoll() then return false end
	variant = (variant == 3) and 3 or 2
	duration = math.max(tonumber(duration) or 6, 1)
	DrivePose(rag, variant, 1)
	timer.Simple(0.8, function()
		if IsValid(rag) and hg.Euphoria and hg.Euphoria.Stiffen then
			hg.Euphoria.Stiffen(rag, math.max(duration - 0.8, 1), 0, POSTURE_STIFF_BONES)
		end
	end)
	timer.Simple(duration, function()
		if IsValid(rag) then ClearRagdollCache(rag) end
	end)
	return true
end

concommand.Add("hg_posture_force", function(ply, cmd, args)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	if not ply:IsSuperAdmin() then return end

	local value = tonumber(args and args[1]) or 0
	forcedVariant = math.Clamp(math.floor(value), 0, 3)

	if forcedVariant == 0 then
		for _, org in pairs(hg.organism.list or {}) do
			org.hgPostureVariant = nil
			org.hgPostureSub = nil
			org.hgPostureTrauma = 0
			org.hgPostureBrainBase = nil
			org.hgPostureForced = nil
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
			.. (forcedVariant == 1 and " (fencing)" or ""))
	end
end)
