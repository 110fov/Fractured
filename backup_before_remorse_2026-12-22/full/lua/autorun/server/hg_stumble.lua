-- Fractured: ragdoll stumbling (procedural foot placement + leg IK).
-- Fractured changes are marked "Fractured:"; the rest is the stumble as given.
if not SERVER then return end

hg = hg or {}

local IKSystem = include("autorun/server/hg_stumble_ikchain.lua")

-- Fractured: hg_stumble_debug 1 prints why stumbles start, fail and end
local cvDebug = CreateConVar("hg_stumble_debug", "0", 0, "Print stumble starts / ends", 0, 1)
-- Fractured: master switch, off for now. stumbling_enabled 1 turns it on
-- (saved across restarts). Off = every fall drops / topples as before.
local cvEnabled = CreateConVar("stumbling_enabled", "0", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Ragdoll stumbling on (1) / off (0)", 0, 1)
local function StumbleOn() return cvEnabled:GetBool() end
local function SDebug(msg)
	if cvDebug:GetBool() then print("[hg_stumble] " .. msg) end
end

local IsValid = IsValid
local CurTime = CurTime
local FrameTime = FrameTime
local math_random = math.random
local math_Rand = math.Rand
local math_Clamp = math.Clamp
local math_max = math.max
local math_sin = math.sin
local math_abs = math.abs
local math_acos = math.acos
local math_deg = math.deg
local LerpVector = LerpVector
local util_TraceLine = util.TraceLine
local util_TraceHull = util.TraceHull
local hook_Add = hook.Add
local timer_Simple = timer.Simple
local isvector = isvector

local vector_up = Vector(0, 0, 1)
local vec_origin = Vector(0, 0, 0)

local Config = hg.RagdollReactions or {}
hg.RagdollReactions = Config

local hg_manual_stumble = CreateConVar("hg_manual_stumble", "0", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Enable manual double-press fake stumbling (server/admin only)", 0, 1)

Config.Stumble = Config.Stumble or {
	Chance = 0.6,
	Cooldown = 4,
	Duration = {6, 6},
	DoubleFakeWindow = 0.5,
	MinImpactSpeed = 450,
	MinDamage = 15,
	DisruptMax = 40,
	FentRiseDelay = 0.8,
	FentRiseTime = 3.5,
	FentStepMul = 0.6,
	FentTripChance = 0.8,
	FentTripMinDamage = 8,
	PushDuration = 2,
	PushPeakForce = 100,
	MaxVelocityClamp = 350,
	VelocitySmoothing = 10,
	MaxStepUpHeight = 18,
	MaxStepDownHeight = 80,
	DamageFailChance = 0.35,
	SearchHeightBuffer = 25,
	FootHullMins = Vector(-2, -2, 0),
	FootHullMaxs = Vector(2, 2, 2),
	MaxSlopeAngle = 45,
	HipTargetHeight = 50,
	uprightForce = 425,
	StepHeight = 20,
	TimeBeforeDecay = 4.5,
	DecayDuration = 1.5,
	PredictionTime = 0.35,
	MinStepInterval = 0.25,
	StepTrigger = 15,
	StationaryThreshold = 15,
	MinMovementSpeed = 15,
	AirCheckHeight = 110,
	AirGraceTime = 0.2,
	AirCancelFallSpeed = 300,
	AbsoluteTraceDepth = 8192,
	Anim = "Cower",
	AnimRate = 0.5,
	AnimStrength = 3,
	AnimModel = "models/areanims/model_anim.mdl",
	AnimBones = {
		"ValveBiped.Bip01_Spine2",
		"ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_R_Calf",
		"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_L_Calf",
		"ValveBiped.Bip01_Head1",
	},
}

local StumbleCfg = Config.Stumble

StumbleCfg.Duration = {2, 4}
StumbleCfg.DoubleFakeWindow = 0.5
StumbleCfg.TimeBeforeDecay = 1.5
StumbleCfg.DecayDuration = 2.5
StumbleCfg.DamageFailChance = 0.35
StumbleCfg.AirCheckHeight = 110
StumbleCfg.AirGraceTime = 0.2
StumbleCfg.AirCancelFallSpeed = 300
StumbleCfg.AnimBones = {
	"ValveBiped.Bip01_Spine2",
	"ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_R_Calf",
	"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_L_Calf",
	"ValveBiped.Bip01_Head1",
}

local stumbling = {}
setmetatable(stumbling, {__mode = "k"})

local function rearmAutoDrive(rag)
	if not IsValid(rag) then return end

	local cv_auto = GetConVar("hg_active_ragdolls")
	if not cv_auto or not cv_auto:GetBool() then return end

	local Manager = hg.ActiveRagdollManager
	if Manager and Manager.Run then Manager.Run(rag) end
end

local function IsFiniteVector(v)
	return v.x == v.x and v.y == v.y and v.z == v.z
end

local function GetBonePhys(rag, boneName)
	local boneID = rag:LookupBone(boneName)
	if not boneID then return nil end

	local pb = rag:TranslateBoneToPhysBone(boneID)
	if not pb or pb < 0 or pb >= rag:GetPhysicsObjectCount() then return nil end

	return rag:GetPhysicsObjectNum(pb)
end

local function canAttachAnim(rag)
	if IsValid(rag.AnimModule) or IsValid(rag.StaggerAnim) then return false end

	local Posturing = hg.Posturing
	if Posturing and Posturing.Drives and Posturing.Drives[rag] then return false end

	-- Fractured: a posture / stiffening already drives this body (hg_euphoria)
	-- (a stumble's own pose still fading out does not count)
	local drive = hg.Euphoria and hg.Euphoria.Get and hg.Euphoria.Get(rag)
	if drive and drive.seq ~= (hg.RagdollReactions.Stumble or {}).Anim then return false end

	return true
end

-- Fractured: no hg.ActiveRagdoll here; the upper-body pose plays through the
-- Euphoria animation driver (same rig, models/areanims/model_anim.mdl)
local EUPHORIA_ANIM = {}
local function euphoriaAnim(rag, seqName, rate, strength, boneList)
	local E = hg.Euphoria
	if not (E and E.Drive and E.Enabled and E.Enabled()) then return nil end
	-- marks this pose as a stumble, not a posture: Euphoria then leaves fake
	-- control and getting up alone (hg_euphoria.lua Blocks)
	rag.hgStumblePose = seqName
	-- the first call spawns the driver a moment later and plays the sequence then
	E.Drive(rag, seqName, {bones = boneList, rate = rate, strength = strength})
	EUPHORIA_ANIM[rag] = seqName
	return {
		IsValid = function() return IsValid(rag) end,
		Destroy = function()
			EUPHORIA_ANIM[rag] = nil
			if not IsValid(rag) then return end
			local function stop()
				local d = IsValid(rag) and E.Get(rag)
				if d and d.seq == seqName and not EUPHORIA_ANIM[rag] then E.Stop(rag) end
			end
			stop()
			timer_Simple(0.1, stop) -- a driver that was still spawning
		end,
	}
end

local function attachAnim(rag, model, seqName, rate, strength, boneList)
	local ActiveRagdoll = hg.ActiveRagdoll
	if not ActiveRagdoll then return euphoriaAnim(rag, seqName, rate, strength, boneList) end

	local ar = ActiveRagdoll.new(rag, model)
	if not ar then return nil end

	local function play()
		if ar.IsDestroying then return end

		local controller = ar.controller
		local id = IsValid(controller) and controller:LookupSequence(seqName) or nil

		if not id or id == -1 or id < 0 then
			ar:Destroy()
			return
		end

		ar:ApplyBoneList(boneList or (hg.ActiveRagdollManager and hg.ActiveRagdollManager.Config.BoneList))
		ar:SetStrength(strength)
		ar:PlayAnimation(seqName, rate)
	end

	if ar.deferred then
		timer_Simple(0, play)
		return ar
	end

	play()

	return ar:IsValid() and ar or nil
end

local function findGroundPosition(pos, rag, currentFootZ, pelvisZ, cfg)
	if not IsFiniteVector(pos) then return nil, nil end

	currentFootZ = currentFootZ == currentFootZ and currentFootZ or pos.z
	pelvisZ = pelvisZ == pelvisZ and pelvisZ or currentFootZ

	local heightDiff = math_abs(pelvisZ - currentFootZ)
	local searchUp = math_max(cfg.MaxStepUpHeight, heightDiff * 0.5)

	local searchStart = Vector(pos.x, pos.y, pos.z + searchUp + cfg.SearchHeightBuffer)
	local searchEnd = Vector(pos.x, pos.y, pos.z - cfg.AbsoluteTraceDepth)

	local tr = util_TraceHull({
		start = searchStart,
		endpos = searchEnd,
		mins = cfg.FootHullMins,
		maxs = cfg.FootHullMaxs,
		mask = MASK_SOLID_BRUSHONLY,
		filter = rag,
	})

	if tr.Hit then
		local normal = tr.HitNormal
		local slopeAngle = math_deg(math_acos(math_Clamp(normal:Dot(vector_up), -1, 1)))

		if slopeAngle < 90 and slopeAngle <= cfg.MaxSlopeAngle then
			local heightChange = tr.HitPos.z - currentFootZ

			if heightChange <= cfg.MaxStepUpHeight and heightChange >= -cfg.MaxStepDownHeight then
				return tr.HitPos, normal
			end
		end
	end

	local trLine = util_TraceLine({
		start = searchStart,
		endpos = searchEnd,
		mask = MASK_SOLID_BRUSHONLY,
		filter = rag,
	})

	if trLine.Hit then
		local normal = trLine.HitNormal
		local slopeAngle = math_deg(math_acos(math_Clamp(normal:Dot(vector_up), -1, 1)))

		if slopeAngle < 90 and slopeAngle <= cfg.MaxSlopeAngle then
			local heightChange = trLine.HitPos.z - currentFootZ

			if heightChange <= cfg.MaxStepUpHeight and heightChange >= -cfg.MaxStepDownHeight then
				return trLine.HitPos, normal
			end
		end
	end

	return Vector(pos.x, pos.y, currentFootZ), Vector(0, 0, 1)
end

local function findGroundForBalance(pos, rag)
	if not IsFiniteVector(pos) then return nil end

	local tr = util_TraceLine({
		start = Vector(pos.x, pos.y, pos.z + 10),
		endpos = Vector(pos.x, pos.y, pos.z - 200),
		mask = MASK_SOLID_BRUSHONLY,
		filter = rag,
	})

	if tr.Hit then return tr.HitPos end

	return Vector(pos.x, pos.y, pos.z - 200)
end

local function initLegs(rag, st, cfg)
	st.footPositions = {}
	st.ghostPositions = {}
	st.lockedFootPositions = {}
	st.footPhys = {}
	st.groundNormals = {Vector(0, 0, 1), Vector(0, 0, 1)}
	st.hasGroundContact = {false, false}
	st.legState = {
		[1] = {isStepping = false, progress = 0, isLocked = false, lastStepTime = 0},
		[2] = {isStepping = false, progress = 0, isLocked = false, lastStepTime = 0},
	}
	st.lastSteppedLeg = 0

	local pelvisPhys = st.pelvisPhys
	local pelvisPos = IsValid(pelvisPhys) and pelvisPhys:GetPos() or rag:GetPos()
	local pelvisAng = IsValid(pelvisPhys) and pelvisPhys:GetAngles() or rag:GetAngles()
	pelvisAng = Angle(0, pelvisAng.y, 0)

	local startVel = IsValid(pelvisPhys) and pelvisPhys:GetVelocity() or vec_origin
	local flatStartVel = Vector(startVel.x, startVel.y, 0)

	local legSeparation = 6

	for i = 1, 2 do
		local bone = (i == 1) and "ValveBiped.Bip01_L_Foot" or "ValveBiped.Bip01_R_Foot"
		local phys = GetBonePhys(rag, bone)
		local sideDir = (i == 1) and 1 or -1
		local localOffset = Vector(sideDir * legSeparation, 0, 0)
		local idealPos = LocalToWorld(localOffset, angle_zero, pelvisPos, pelvisAng)

		if not IsFiniteVector(idealPos) then idealPos = pelvisPos end

		if flatStartVel:Length() > 20 then
			local offset = flatStartVel * 0.4
			if offset:Length() > 45 then offset = offset:GetNormalized() * 45 end
			idealPos = idealPos + offset
		end

		local currentFootZ = (IsValid(phys) and phys:GetPos().z) or pelvisPos.z
		local searchPos = Vector(idealPos.x, idealPos.y, currentFootZ)

		local ground, normal = findGroundPosition(searchPos, rag, currentFootZ, pelvisPos.z, cfg)
		local finalPos = ground or (IsValid(phys) and phys:GetPos() or searchPos)

		st.footPhys[i] = phys
		st.groundNormals[i] = normal or vector_up
		st.hasGroundContact[i] = ground ~= nil

		if IsValid(phys) then
			st.footPositions[i] = phys:GetPos()
		else
			st.footPositions[i] = Vector(finalPos.x, finalPos.y, finalPos.z)
		end

		local fp = st.footPositions[i]
		st.lockedFootPositions[i] = Vector(fp.x, fp.y, fp.z)
		st.ghostPositions[i] = Vector(finalPos.x, finalPos.y, finalPos.z)
	end
end

local function updateGhostPositions(rag, st, isMoving, horizontalVel, cfg)
	local pelvisPhys = st.pelvisPhys
	if not IsValid(pelvisPhys) then return end

	local pelvisPos = pelvisPhys:GetPos()
	local pelvisAng = pelvisPhys:GetAngles()
	pelvisAng = Angle(0, pelvisAng.y, 0)

	local legSeparation = 7
	local prediction = Vector(horizontalVel.x, horizontalVel.y, 0) * cfg.PredictionTime

	if prediction:Length() > 60 then
		prediction = prediction:GetNormalized() * 60
	end

	for i = 1, 2 do
		if not isMoving and st.legState[i].isLocked then continue end

		local sideDir = (i == 1) and 1 or -1
		local basePos = LocalToWorld(Vector(sideDir * legSeparation, 0, 0), angle_zero, pelvisPos, pelvisAng)

		if not IsFiniteVector(basePos) then basePos = pelvisPos end

		local idealPos = basePos + prediction
		local currentZ = (st.ghostPositions[i] and st.ghostPositions[i].z) or pelvisPos.z
		local searchPos = Vector(idealPos.x, idealPos.y, currentZ)

		local ground, normal = findGroundPosition(searchPos, rag, currentZ, pelvisPos.z, cfg)

		st.hasGroundContact[i] = ground ~= nil

		if ground then
			local blendSpeed = isMoving and 20 or 5
			st.ghostPositions[i] = LerpVector(FrameTime() * blendSpeed, st.ghostPositions[i], ground)
			st.groundNormals[i] = normal or vector_up
		elseif not st.ghostPositions[i] then
			st.ghostPositions[i] = Vector(idealPos.x, idealPos.y, pelvisPos.z - cfg.HipTargetHeight)
			st.groundNormals[i] = vector_up
		end
	end
end

local wound_left = {
	["ValveBiped.Bip01_L_UpperArm"] = true,
	["ValveBiped.Bip01_L_Forearm"] = true,
	["ValveBiped.Bip01_L_Hand"] = true,
}

local wound_right = {
	["ValveBiped.Bip01_R_UpperArm"] = true,
	["ValveBiped.Bip01_R_Forearm"] = true,
	["ValveBiped.Bip01_R_Hand"] = true,
}

local function shadowWoundPhys(phys, pos, params)
	params.secondstoarrive = 0.12
	params.pos = pos
	params.angle = phys:GetAngles()
	params.maxangular = 15
	params.maxangulardamp = 30
	params.maxspeed = 60
	params.maxspeeddamp = 12
	params.dampfactor = 0.9

	phys:Wake()
	phys:ComputeShadowControl(params)
end

local function closestPhysPoint(phys, pos)
	local mins, maxs = phys:GetAABB()

	if not mins or not maxs then return phys:GetPos() end

	local localPos = phys:WorldToLocal(pos)

	return phys:LocalToWorld(Vector(
		math_Clamp(localPos.x, mins.x, maxs.x),
		math_Clamp(localPos.y, mins.y, maxs.y),
		math_Clamp(localPos.z, mins.z, maxs.z)
	))
end

local function adjustArmHold(woundedPhys, handPhys, holdPos, shoulderPhys)
	local sideDir = handPhys:GetPos() - holdPos
	sideDir.z = 0

	if sideDir:LengthSqr() > 1 then
		holdPos = holdPos + sideDir:GetNormalized() * 5
	end

	if IsValid(shoulderPhys) then
		holdPos = LerpVector(0.2, holdPos, shoulderPhys:GetPos())
	end

	return holdPos
end

local function holdWoundHand(armPhys, handPhys, holdPos, params)
	local target = holdPos
	local dir = target - handPhys:GetPos()

	if dir:LengthSqr() > 1 then
		target = holdPos + dir:GetNormalized() * 2
	end

	local reach = target - armPhys:GetPos()

	if reach:LengthSqr() > 3025 then
		target = armPhys:GetPos() + reach:GetNormalized() * 55
	end

	shadowWoundPhys(handPhys, target, params)
end

local function stumbleWoundHold(rag, st, ply)
	local org = ply.organism
	local wounds = org and org.wounds

	if not wounds or not wounds[1] then return end

	local n = #wounds
	local wound = wounds[n - 1] or wounds[n]
	if not wound then return end

	local boneName = wound[4]
	local bone = boneName and rag:LookupBone(boneName)
	if not bone then return end

	local bonePos, boneAng = rag:GetBonePosition(bone)
	if not bonePos then return end

	local params = st.woundParams
	local isLeftArm = wound_left[boneName]
	local isRightArm = wound_right[boneName]
	local pos = LocalToWorld(wound[2], wound[3], bonePos, boneAng)

	if not isLeftArm and not org.larmamputated and not ply:KeyDown(IN_ATTACK) then
		local armPhys = GetBonePhys(rag, "ValveBiped.Bip01_L_UpperArm")
		local handPhys = GetBonePhys(rag, "ValveBiped.Bip01_L_Hand")

		if IsValid(handPhys) and IsValid(armPhys) then
			local holdPos = pos

			if isRightArm then
				local woundedPhys = GetBonePhys(rag, boneName)
				local shoulderPhys = GetBonePhys(rag, "ValveBiped.Bip01_R_UpperArm")

				if IsValid(woundedPhys) then
					holdPos = adjustArmHold(woundedPhys, handPhys, closestPhysPoint(woundedPhys, handPhys:GetPos()), shoulderPhys)
				end
			end

			holdWoundHand(armPhys, handPhys, holdPos, params)
		end
	end

	if not isRightArm and not org.rarmamputated and not ply:KeyDown(IN_ATTACK2) then
		local armPhys = GetBonePhys(rag, "ValveBiped.Bip01_R_UpperArm")
		local handPhys = GetBonePhys(rag, "ValveBiped.Bip01_R_Hand")

		if IsValid(handPhys) and IsValid(armPhys) then
			local holdPos = pos

			if isLeftArm then
				local woundedPhys = GetBonePhys(rag, boneName)
				local shoulderPhys = GetBonePhys(rag, "ValveBiped.Bip01_L_UpperArm")

				if IsValid(woundedPhys) then
					holdPos = adjustArmHold(woundedPhys, handPhys, closestPhysPoint(woundedPhys, handPhys:GetPos()), shoulderPhys)
				end
			end

			holdWoundHand(armPhys, handPhys, holdPos, params)
		end
	end
end

local startStumbleRaw
-- Fractured: wrapper that reports why a stumble did not start (hg_stumble_debug)
local function startStumble(rag, ply, pushDir, speed, noAnim, force, opts)
	if not StumbleOn() then return false end
	local ok, why = startStumbleRaw(rag, ply, pushDir, speed, noAnim, force, opts)
	if ok then
		SDebug(string.format("stumble started on %s (push %s, %.1fs)", tostring(rag),
			isvector(pushDir) and string.format("%.0f", speed or 300) or "none", stumbling[rag].endTime - CurTime()))
	else
		SDebug("no stumble: " .. tostring(why))
	end
	return ok
end

-- Fractured: opts = {time = seconds, steer = fn() -> dir|nil, onEnd = fn()}
startStumbleRaw = function(rag, ply, pushDir, speed, noAnim, force, opts)
	if not IsValid(rag) or not IsValid(ply) then return false, "no ragdoll / player" end

	local cfg = StumbleCfg
	local time = CurTime()

	-- Fractured: a stumble another system asks for (the neck cut) skips the
	-- "can they act" checks: that system already decided the body staggers
	local forced = opts and opts.forced
	local org = ply.organism
	if not org or not ply:Alive() then return false, "dead / no organism" end
	if not forced and org.otrub then return false, "unconscious" end
	if not forced and hg.IsParalyzed and hg.IsParalyzed(org) then return false, "paralysed" end
	if org.llegamputated or org.rlegamputated then return false, "leg amputated" end
	if ply.tsStagger then return false, "staggering" end
	if (ply:GetNWFloat("InDropkick", 0) > time) or (ply:GetNWFloat("InLegKick", 0) > time) then return false, "kicking" end
	if ply.FakeRagdoll ~= rag then return false, "not this player's fake ragdoll" end
	if ply:WaterLevel() >= 2 then return false, "in water" end
	if (not force and (rag.stumbleCD or 0) > time) then return false, "cooldown" end
	if not canAttachAnim(rag) then
		if not forced then return false, "body already driven (posture / stiffening)" end
		noAnim = true -- forced: stumble without the upper-body pose
	end
	if hg.RagdollCombatInUse and hg.RagdollCombatInUse(ply) then return false, "ragdoll combat" end
	-- Fractured: a seizure / head-hit stiffening owns the body
	if not forced and hg.IsForcedDown and hg.IsForcedDown(ply) then return false, "forced down (seizure / stiffening)" end
	if rag:IsPlayerHolding() then return false, "being carried" end

	local pelvisPhys = GetBonePhys(rag, "ValveBiped.Bip01_Pelvis")
	local spinePhys = GetBonePhys(rag, "ValveBiped.Bip01_Spine2")
	if not IsValid(pelvisPhys) or not IsValid(spinePhys) then return false, "no pelvis / spine physics bone" end

	local pelvisPos = pelvisPhys:GetPos()
	local tr = util_TraceLine({
		start = pelvisPos,
		endpos = pelvisPos - vector_up * 70,
		filter = {rag, ply},
		mask = MASK_SOLID,
	})
	if not tr.Hit then return false, "no ground under the hips" end
	-- Fractured: a body already lying down does not get stood back up
	if pelvisPos.z - tr.HitPos.z < 22 then return false, "already down" end

	if hg.IsFalling and hg.IsFalling(rag) then return false, "falling" end

	local st = {
		ply = ply,
		startTime = time,
		endTime = time + ((opts and opts.time) or math_Rand(cfg.Duration[1], cfg.Duration[2])),
		steer = opts and opts.steer, -- Fractured
		onEnd = opts and opts.onEnd, -- Fractured
		disrupt = 0,
		smoothedVelocity = Vector(0, 0, 0),
		lastGroundCheckTime = 0,
		airSince = nil,
		pelvisPhys = pelvisPhys,
		spinePhys = spinePhys,
		pushData = nil,
		woundParams = {},
	}

	if isvector(pushDir) and IsFiniteVector(pushDir) then
		local dir = Vector(pushDir.x, pushDir.y, 0)
		if dir:LengthSqr() > 1 then
			dir:Normalize()
			st.pushData = {
				dir = dir,
				startTime = time,
				duration = cfg.PushDuration,
				peak = math_Clamp((speed or 300) * 1.5, 300, 1200),
				-- Fractured: stagger pace the push eases the hips up to
				speed = math_Clamp(speed or 120, 70, 170),
			}
		end
	end

	-- Fractured: this body's standing hip height (pelvis over the lower foot)
	-- and total mass, for the hip spring
	do
		local lf, rf = GetBonePhys(rag, "ValveBiped.Bip01_L_Foot"), GetBonePhys(rag, "ValveBiped.Bip01_R_Foot")
		local footZ = math.min(IsValid(lf) and lf:GetPos().z or pelvisPos.z - 38, IsValid(rf) and rf:GetPos().z or pelvisPos.z - 38)
		st.hipHeight = math_Clamp(pelvisPos.z - footZ - 2, 28, 44)
		local m = 0
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local p = rag:GetPhysicsObjectNum(i)
			if IsValid(p) then m = m + p:GetMass() end
		end
		st.bodyMass = m > 0 and m or 60
	end

	initLegs(rag, st, cfg)

	st.ikChains = nil
	if IKSystem then
		local l = rag:LookupBone("ValveBiped.Bip01_L_Thigh")
		local r = rag:LookupBone("ValveBiped.Bip01_R_Thigh")

		if l and r then
			st.ikChains = {
				IKSystem.CreateChain(rag, {"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_L_Foot"}, "StumbleLegL", Vector(0, 0, 50)),
				IKSystem.CreateChain(rag, {"ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_R_Foot"}, "StumbleLegR", Vector(0, 0, 50)),
			}
		end
	end

	st.ar = noAnim and nil or attachAnim(rag, cfg.AnimModel, cfg.Anim, cfg.AnimRate, cfg.AnimStrength, cfg.AnimBones)

	stumbling[rag] = st
	rag.stumbleCD = time + cfg.Duration[2] + cfg.Cooldown

	return true
end

function hg.RagdollStumble(ply, rag, pushDir, speed, force)
	if not IsValid(ply) or not IsValid(rag) then return false end
	if not force and math_random() >= StumbleCfg.Chance then return false end

	return startStumble(rag, ply, pushDir, speed, nil, force)
end

function hg.GetStumbleState(ply)
	if not IsValid(ply) then return nil end

	local rag = ply.FakeRagdoll

	return IsValid(rag) and stumbling[rag] or nil
end

-- Fractured: why (debug) and keepCallback (skip opts.onEnd) added
local function endStumble(rag, why, keepCallback)
	local st = stumbling[rag]
	if not st then return end

	stumbling[rag] = nil

	if IKSystem then IKSystem.RemoveEntityChains(rag) end

	local ar = st.ar
	if ar and ar:IsValid() then ar:Destroy() end

	rearmAutoDrive(rag)

	SDebug("stumble ended: " .. tostring(why or "stopped"))
	if st.onEnd and not keepCallback then
		local ok, err = pcall(st.onEnd)
		if not ok then ErrorNoHalt("[hg_stumble] onEnd: " .. tostring(err) .. "\n") end
	end
end

function hg.IsStumbling(ply)
	if not IsValid(ply) then return false end

	local rag = ply.FakeRagdoll
	return IsValid(rag) and stumbling[rag] ~= nil or false
end

function hg.FakeDoubleStumble(ply)
	if not IsValid(ply) then return false end

	local rag = ply.FakeRagdoll

	if IsValid(rag) and stumbling[rag] then
		endStumble(rag)
		return true
	end

	if not hg_manual_stumble:GetBool() then return false end

	if not IsValid(rag) then return false end

	local time = CurTime()
	if (ply.fakedAt or 0) + StumbleCfg.DoubleFakeWindow < time then return false end

	return startStumble(rag, ply, nil, nil, true)
end

local stumble_update = function(rag, st, time, dt, cfg)
	local pelvisPhys = st.pelvisPhys
	local spinePhys = st.spinePhys
	if not IsValid(pelvisPhys) then endStumble(rag, "pelvis gone") return end

	local stOrg = st.ply and IsValid(st.ply) and st.ply.organism or nil
	if stOrg and (stOrg.llegamputated or stOrg.rlegamputated) then endStumble(rag, "leg amputated") return end

	local pelvisPos = pelvisPhys:GetPos()
	local rawVel = pelvisPhys:GetVelocity()

	if not IsFiniteVector(pelvisPos) then endStumble(rag, "bad position") return end

	if time - st.lastGroundCheckTime > 0.05 then
		local airTr = util_TraceLine({
			start = pelvisPos,
			endpos = pelvisPos - vector_up * cfg.AirCheckHeight,
			filter = rag,
			mask = MASK_SOLID_BRUSHONLY,
		})

		if airTr.Hit then
			st.airSince = nil
		else
			st.airSince = st.airSince or time

			if time - st.airSince > cfg.AirGraceTime or rawVel.z < -cfg.AirCancelFallSpeed then
				endStumble(rag, "off the ground")
				return
			end
		end
	end

	if st.pushData then
		local elapsed = time - st.pushData.startTime

		if elapsed < st.pushData.duration then
			-- Fractured: the push was a raw force every frame (300-1200 on the
			-- pelvis, ~66 times a second), which flung the body and ended the
			-- stumble at once ("off the ground"). Now it is a speed target:
			-- the hips are eased up to a stagger pace along the push, never
			-- beyond it, so the feet can keep up.
			local t = elapsed / st.pushData.duration
			local want = st.pushData.speed * math_sin(math_Clamp(t * 1.6, 0, 1) * math.pi * 0.5)
			want = want * (1 - math_Clamp((t - 0.6) / 0.4, 0, 1))
			local dir = st.pushData.dir
			for _, phys in ipairs({pelvisPhys, spinePhys}) do
				if IsValid(phys) then
					local along = phys:GetVelocity():Dot(dir)
					if along < want then
						local dv = math.min(want - along, 420 * dt)
						phys:ApplyForceCenter(dir * (dv * phys:GetMass()))
					end
				end
			end
		else
			st.pushData = nil
		end
	end

	local flatRawVel = Vector(rawVel.x, rawVel.y, 0)
	st.smoothedVelocity = LerpVector(dt * cfg.VelocitySmoothing, st.smoothedVelocity, flatRawVel)
	local safeVel = Vector(st.smoothedVelocity.x, st.smoothedVelocity.y, 0)
	local speed = safeVel:Length()

	if speed > cfg.MaxVelocityClamp then
		safeVel = safeVel:GetNormalized() * cfg.MaxVelocityClamp
		speed = cfg.MaxVelocityClamp
	end

	if time - st.lastGroundCheckTime > 0.05 then
		updateGhostPositions(rag, st, speed > cfg.MinMovementSpeed, safeVel, cfg)
		st.lastGroundCheckTime = time
	end

	local dynamicSpeed = math_Clamp(3 + speed / 40, 3, 10)

	if st.fent then
		dynamicSpeed = dynamicSpeed * (cfg.FentStepMul or 0.4)
	end

	for i = 1, 2 do
		local state = st.legState[i]

		if state.isStepping then
			state.progress = state.progress + dt * dynamicSpeed

			if state.progress >= 1 then
				state.isStepping = false
				state.lastStepTime = time
				st.footPositions[i] = state.targetPos
				st.lockedFootPositions[i] = state.targetPos
			else
				local t = state.progress
				local nextPos = LerpVector(t, state.startPos, state.targetPos)
				nextPos.z = nextPos.z + math_sin(t * math.pi) * cfg.StepHeight
				st.footPositions[i] = nextPos
			end
		else
			if speed < cfg.StationaryThreshold then
				if state.isLocked then
					st.footPositions[i] = LerpVector(0.3, st.footPositions[i], st.lockedFootPositions[i])
				else
					state.isLocked = true
					st.lockedFootPositions[i] = st.footPositions[i]
				end
			else
				state.isLocked = false

				local distSqr = st.footPositions[i]:DistToSqr(st.ghostPositions[i])
				local other = (i == 1) and 2 or 1

				if distSqr > cfg.StepTrigger * cfg.StepTrigger and not st.legState[other].isStepping and time - state.lastStepTime > cfg.MinStepInterval then
					state.isStepping = true
					state.progress = 0
					state.startPos = st.footPositions[i]

					local targetVec = st.ghostPositions[i]
					local grounded = findGroundPosition(targetVec, rag, targetVec.z, pelvisPos.z, cfg)
					state.targetPos = grounded or targetVec
				end
			end
		end
	end

	if st.ikChains then
		for i = 1, 2 do
			local chain = st.ikChains[i]
			if chain and chain.SetTarget then
				local target = st.footPositions[i]
				if IsFiniteVector(target) then chain:SetTarget(target) end
			end
		end
	end

	if IsValid(pelvisPhys) and IsValid(spinePhys) then
		local timeAlive = time - st.startTime
		local decayMult = math_Clamp(1 - (timeAlive - cfg.TimeBeforeDecay) / cfg.DecayDuration, 0, 1)

		if st.fent then
			local rise = math_Clamp((timeAlive - (cfg.FentRiseDelay or 0.8)) / (cfg.FentRiseTime or 2.5), 0, 1)
			decayMult = rise * rise
		end
		local groundedLegs = (st.hasGroundContact[1] and 1 or 0) + (st.hasGroundContact[2] and 1 or 0)

		if groundedLegs > 0 then
			local balanceCheckPos = (st.footPositions[1] + st.footPositions[2]) / 2
			local groundBelowFeet = findGroundForBalance(balanceCheckPos, rag)

			if groundBelowFeet then
				-- Fractured: the target was a fixed 50 above the ground, higher
				-- than a player's hips (~38-40), and the spring was a raw force
				-- every frame regardless of weight: it lifted the feet off the
				-- floor and the body floated. Now the target is this body's own
				-- standing hip height (measured at the start) and the spring is
				-- an acceleration on the whole body's mass, scaled by frame time,
				-- that only carries weight below that height and none above it.
				local targetPelvisZ = groundBelowFeet.z + (st.hipHeight or cfg.HipTargetHeight)
				local diffZ = targetPelvisZ - pelvisPos.z

				local support = math_Clamp(1 + diffZ / 8, 0, 1) -- 0 once 8 above the target
				local accel = 600 * 0.8 * support + diffZ * 30 * (cfg.uprightForce / 425) - rawVel.z * 5 * support
				accel = math_Clamp(accel, 0, 1400) * decayMult

				if accel > 0 and accel == accel then
					spinePhys:ApplyForceCenter(Vector(0, 0, accel * (st.bodyMass or 60) * dt))
				end
			end

			local lateralOffset = pelvisPos - (st.footPositions[1] + st.footPositions[2]) / 2
			lateralOffset.z = 0

			if lateralOffset:Length() > 2 and not st.pushData then
				local correctionForce = lateralOffset * -8 * decayMult

				if IsFiniteVector(correctionForce) then
					pelvisPhys:ApplyForceCenter(correctionForce)
				end
			end
		end
	end

	if not IsValid(st.pelvisPhys) or not IsValid(st.spinePhys) then endStumble(rag, "bones gone") return end

	-- Fractured: the neck cut clamps the hands on the throat itself; two
	-- systems pulling the same hands made them flail
	if not (stOrg and stOrg.hgNeckSlashActive) and not (IsValid(st.ply) and st.ply.ZC_Neck) then
		stumbleWoundHold(rag, st, st.ply)
	end

	-- Fractured: steering (neck cut) bends the push towards the keys held
	if st.steer and st.pushData then
		local want = st.steer()
		if isvector(want) then
			want = Vector(want.x, want.y, 0)
			if want:LengthSqr() > 0.01 then
				want:Normalize()
				local d = LerpVector(math_Clamp(dt * 2, 0, 1), st.pushData.dir, want)
				if d:LengthSqr() > 0.01 then d:Normalize() st.pushData.dir = d end
			end
		end
	end

	local headPos = rag:GetBonePosition(rag:LookupBone("ValveBiped.Bip01_Head1") or 0)

	-- Fractured: was "spinePos and ..." (spinePos never existed, so this never
	-- ran): end the stumble once the head is down at hip height
	if headPos and (headPos.z - pelvisPos.z) < 12 then
		endStumble(rag, "down (head at hip height)")
		return
	end
end

hook_Add("Should Fake Up", "hg_reactions_stumble", function(ply)
	local rag = ply.FakeRagdoll
	if IsValid(rag) and stumbling[rag] then return false end
end)

hook_Add("Fake", "hg_reactions_stumble", function(ply, rag)
	if not IsValid(ply) or not IsValid(rag) then return end
	if ply.FakeRagdoll ~= rag then return end

	ply.fakedAt = CurTime()

	-- Fractured: hg.StumbleTakeover (called while the body was built) already
	-- rolled the chance and kept the fall's momentum as the push
	local pending = rag.hgStumblePending
	rag.hgStumblePending = nil
	if pending == false then return end

	if StumbleCfg.Chance <= 0 then return end
	-- Fractured: a deliberate fall (the fake key) from standing does not stumble
	if (ply.hgVoluntaryFakeAt or 0) > CurTime() - 0.3 and rag:GetVelocity():Length2D() < 120 then return end

	timer_Simple(0, function()
		if not IsValid(ply) or not IsValid(rag) or ply.FakeRagdoll ~= rag then return end
		if hg.IsFentPose and hg.IsFentPose(ply) then return end
		if pending then
			startStumble(rag, ply, pending.dir, pending.speed, nil, false)
		else
			hg.RagdollStumble(ply, rag)
		end
	end)
end)

hook_Add("HomigradDamage", "hg_reactions_damage", function(victim, dmgInfo)
	if not IsValid(victim) or not IsValid(dmgInfo) then return end

	local dmg = dmgInfo:GetDamage()
	if dmg <= 0 then return end

	local rag, ply

	if victim:IsPlayer() then
		ply = victim
		rag = victim.FakeRagdoll
	else
		rag = victim:IsRagdoll() and victim or nil
		ply = IsValid(rag) and hg.RagdollOwner and hg.RagdollOwner(rag) or nil
	end

	if not IsValid(rag) or not IsValid(ply) or not ply:IsPlayer() then return end
	if ply.FakeRagdoll ~= rag then return end

	local st = stumbling[rag]

	if st then
		if st.fent then
			local att = dmgInfo:GetAttacker()
			local dropkick = IsValid(att) and att:IsPlayer() and (att:GetNWFloat("InDropkick", 0) > CurTime() or att:GetNWFloat("InLegKick", 0) > CurTime())
			local trip = dropkick
				or (dmgInfo:IsDamageType(DMG_BLAST) and dmg >= 15)
				or (dmg >= StumbleCfg.FentTripMinDamage and math_random() < StumbleCfg.FentTripChance)

			if trip then
				st.disrupt = StumbleCfg.DisruptMax

				if hg.FentPose and hg.FentPose.SetTrip then hg.FentPose.SetTrip(ply) end
			end

			return
		end

		local att = dmgInfo:GetAttacker()

		if IsValid(att) and att:IsPlayer() and (att:GetNWFloat("InDropkick", 0) > CurTime() or att:GetNWFloat("InLegKick", 0) > CurTime()) then
			st.disrupt = StumbleCfg.DisruptMax
		elseif dmgInfo:IsDamageType(DMG_BLAST) and dmg >= 30 then
			st.disrupt = StumbleCfg.DisruptMax
		elseif math_random() < StumbleCfg.DamageFailChance then
			st.disrupt = StumbleCfg.DisruptMax
		else
			st.disrupt = st.disrupt + dmg * (dmgInfo:IsDamageType(DMG_CLUB) and 1.5 or 1)
		end
	end
end)

hook_Add("PlayerDeath", "hg_reactions_stumble", function(ply)
	local rag = ply.FakeRagdoll

	if IsValid(rag) then
		endStumble(rag)
	end
end)

-- Fractured: someone picked the body up (+use / physgun, or the hands SWEP
-- carrying it): the stumble lets go, or it fought the carry
local function BeingCarried(rag)
	if rag:IsPlayerHolding() then return true end
	for _, p in player.Iterator() do
		local wep = p:GetActiveWeapon()
		if IsValid(wep) and wep.GetCarrying then
			local ok, c = pcall(wep.GetCarrying, wep)
			if ok and c == rag then return true end
		end
	end
	return false
end

hook_Add("Think", "hg_ragdollreactions_stumble", function()
	local time = CurTime()
	local dt = FrameTime()

	if next(stumbling) ~= nil then
		for rag, st in pairs(stumbling) do
			if not IsValid(rag) then
				stumbling[rag] = nil
			else
				local ply = st.ply

				if not IsValid(ply) or not ply:Alive() or ply.FakeRagdoll ~= rag then
					endStumble(rag, "owner dead / got up")
				elseif BeingCarried(rag) then
					endStumble(rag, "picked up")
				elseif ply.ZC_Neck and not st.onEnd then
					-- a random stumble that was running when the throat was cut:
					-- the neck cut's own animation owns the body from now on
					endStumble(rag, "neck cut took the body")
				elseif ply.tsStagger or IsValid(rag.AnimModule) or IsValid(rag.StaggerAnim) then
					endStumble(rag, "animation / stagger took the body")
				elseif st.disrupt >= StumbleCfg.DisruptMax or (time >= st.endTime and not st.fent) then
					endStumble(rag, st.disrupt >= StumbleCfg.DisruptMax and "knocked off balance (damage)" or "time up")
				else
					stumble_update(rag, st, time, dt, StumbleCfg)
				end
			end
		end
	end
end)

-- ===========================================================================
-- Fractured integration
-- ===========================================================================

-- Knockdown launch handoff: sh_knockdown_stagger.lua hands the knockdown
-- velocity to the fake body being built (sv_tier_0 hg.Ragdoll_Create) instead
-- of setting it on the player the same tick
local LAUNCH_TTL = 0.25
function hg.SetFakeLaunch(ply, vel)
	if IsValid(ply) and isvector(vel) then ply.hgFakeLaunch = {vel = Vector(vel), at = CurTime()} end
end
function hg.TakeFakeLaunch(ply)
	local l = IsValid(ply) and ply.hgFakeLaunch
	if not l then return end
	ply.hgFakeLaunch = nil
	if CurTime() - l.at <= LAUNCH_TTL then return l.vel end
end

-- Called by hg.Ragdoll_Create for a fake body: rolls the stumble chance here so
-- a stumbling body skips the random collapse topple (it would knock the legs
-- out before the first step). The fall's momentum becomes the stumble push.
function hg.StumbleTakeover(ply, rag, dir, velocity)
	if not IsValid(ply) or not IsValid(rag) then return false end
	if not StumbleOn() then
		-- off: the normal topple happens and the Fake hook starts nothing
		rag.hgStumblePending = false
		return false
	end
	-- a deliberate drop from standing just drops; from a run it stumbles
	local voluntary = (ply.hgVoluntaryFakeAt or 0) > CurTime() - 0.3
	local v2d = isvector(velocity) and velocity:Length2D() or 0
	if voluntary and v2d < 120 then
		rag.hgStumblePending = false
		SDebug("no stumble: deliberate drop while standing")
		return false
	end
	-- the neck cut decides itself whether the body stumbles (NX.StartStumble):
	-- no random stumble on top, and no random topple either
	if ply.ZC_Neck then
		rag.hgStumblePending = false
		return true
	end
	local org = ply.organism
	-- (knocked-down bodies are usually flagged "can't move": that is exactly
	-- when a stumble belongs, so only unconsciousness / no legs rule it out)
	local why
	if StumbleCfg.Chance <= 0 or math_random() >= StumbleCfg.Chance then why = "chance roll"
	elseif not org then why = "no organism"
	elseif org.otrub then why = "unconscious"
	elseif org.llegamputated or org.rlegamputated then why = "leg amputated"
	elseif ply:WaterLevel() >= 2 then why = "in water"
	elseif hg.IsForcedDown and hg.IsForcedDown(ply) then why = "forced down" end
	if why then
		rag.hgStumblePending = false
		SDebug("no stumble: " .. why)
		return false
	end
	local push, speed
	local v = isvector(velocity) and Vector(velocity.x, velocity.y, 0) or nil
	if v and v:Length() > 30 then
		push, speed = v, v:Length()
	elseif isvector(dir) then
		push = Vector(dir.x, dir.y, 0)
		if push:LengthSqr() > 0.0001 then push:Normalize() push = push * 100 else push = nil end
	end
	rag.hgStumblePending = {dir = push, speed = speed}
	return true
end

-- Forced stumble API used by the neck cut (sh_neck_slash), Euphoria stiffening
-- and the context menu. opts = {time, dir, speed, steer, onEnd}
function hg.StartRagdollStumble(rag, opts)
	if not StumbleOn() then return nil end
	opts = opts or {}
	local ply = IsValid(rag) and hg.RagdollOwner and hg.RagdollOwner(rag)
	if not IsValid(ply) or not ply:IsPlayer() then return nil end
	if stumbling[rag] then endStumble(rag, "restarted", true) end
	local push
	if isvector(opts.dir) then
		push = Vector(opts.dir.x, opts.dir.y, 0)
		if push:LengthSqr() > 0.0001 then push:Normalize() push = push * 100 else push = nil end
	end
	opts.forced = true
	-- the neck cut poses the head and arms itself: no upper-body pose then
	local noAnim = ply.ZC_Neck ~= nil or nil
	if startStumble(rag, ply, push, opts.speed, noAnim, true, opts) then return rag end
end

function hg.StopRagdollStumble(rag, keepCallback)
	if IsValid(rag) and stumbling[rag] then endStumble(rag, "stopped by another system", keepCallback) end
end

function hg.IsRagdollStumbling(rag)
	return IsValid(rag) and stumbling[rag] ~= nil or false
end

-- turning stumbling off ends the ones running right now (their end callbacks
-- still run, so a neck cut carries on into its floor animation)
cvars.AddChangeCallback("stumbling_enabled", function(_, _, new)
	if tonumber(new) == 1 then
		print("[hg_stumble] stumbling enabled")
		return
	end
	local list = {}
	for rag in pairs(stumbling) do list[#list + 1] = rag end
	for _, rag in ipairs(list) do
		if IsValid(rag) and stumbling[rag] then endStumble(rag, "stumbling disabled") end
	end
	print("[hg_stumble] stumbling disabled")
end, "hg_stumble_master")

-- A mounted workshop Fedhoria (2401084957) replaces PLAYER.CreateRagdoll and
-- hooks every ragdoll; Fractured's fake body and this stumble need it off
local function NeutraliseWorkshopFedhoria()
	local found = false
	for _, ev in ipairs({"CreateEntityRagdoll", "EntityTakeDamage", "OnEntityCreated", "PostPlayerDeath", "RM_RagdollReady"}) do
		local t = hook.GetTable()[ev]
		if t and t.Fedhoria then hook.Remove(ev, "Fedhoria") found = true end
	end
	if ConVarExists("fedhoria_enabled") and GetConVar("fedhoria_enabled"):GetBool() then
		RunConsoleCommand("fedhoria_enabled", "0")
		found = true
	end
	if found then print("[hg_stumble] workshop Fedhoria found and switched off (it conflicts with Fractured's fake ragdoll)") end
end
hook_Add("InitPostEntity", "hg_stumble_workshop_fedhoria", function()
	NeutraliseWorkshopFedhoria()
	timer_Simple(1, NeutraliseWorkshopFedhoria)
end)

-- hg_stumble_test [speed]: admins fall and stumble along their aim
concommand.Add("hg_stumble_test", function(ply, _, args)
	if not IsValid(ply) or not ply:IsAdmin() then return end
	if not StumbleOn() then ply:ChatPrint("[hg_stumble_test] stumbling is off: stumbling_enabled 1") return end
	if not IsValid(ply.FakeRagdoll) and hg.Fake then hg.Fake(ply) end
	local rag = ply.FakeRagdoll
	if not IsValid(rag) then ply:ChatPrint("[hg_stumble_test] could not ragdoll") return end
	local speed = tonumber(args[1] or "") or 180
	timer_Simple(0.05, function()
		if not IsValid(ply) or ply.FakeRagdoll ~= rag then return end
		local a = ply:EyeAngles()
		local started = hg.StartRagdollStumble(rag, {dir = Angle(0, a.y, 0):Forward(), speed = speed})
		ply:ChatPrint("[hg_stumble_test] stumble " .. (started and "started" or "did not start")
			.. " (hg_stumble_debug 1 prints why)")
	end)
end)