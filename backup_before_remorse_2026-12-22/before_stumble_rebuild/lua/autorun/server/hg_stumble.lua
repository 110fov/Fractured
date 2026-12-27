-- Fractured: ragdoll stumbling. A body that is knocked down tries to catch its
-- balance first: the legs step under it (hg_stumble_ikchain.lua) while the hips
-- are held up, then the strength fades and it goes down.
--
-- stumbling_enabled 0/1    master switch
-- hg_stumble_chance 0-1    share of knockdowns that stumble (1 = every one)
-- hg_stumble_debug 0/1     prints why a stumble started, did not start, ended
-- hg_stumble_test [speed]  admins: fall and stumble the way you are looking
-- hg_manual_stumble 0/1    pressing the fake key twice quickly stumbles
if not SERVER then return end

hg = hg or {}

local IKSystem = include("autorun/server/hg_stumble_ikchain.lua")

local cvDebug = CreateConVar("hg_stumble_debug", "0", 0, "Print why stumbles start, fail and end", 0, 1)
local cvEnabled = CreateConVar("stumbling_enabled", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Ragdoll stumbling on (1) / off (0)", 0, 1)
local cvChance = CreateConVar("hg_stumble_chance", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Share of knockdowns that stumble", 0, 1)
local cvManual = CreateConVar("hg_manual_stumble", "0", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Pressing the fake key twice quickly stumbles", 0, 1)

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
local math_min = math.min
local math_sin = math.sin
local math_abs = math.abs
local math_acos = math.acos
local math_deg = math.deg
local LerpVector = LerpVector
local util_TraceLine = util.TraceLine
local util_TraceHull = util.TraceHull
local hook_Add = hook.Add
local hook_Run = hook.Run
local timer_Simple = timer.Simple
local isvector = isvector

local vector_up = Vector(0, 0, 1)
local vec_origin = Vector(0, 0, 0)

hg.RagdollReactions = hg.RagdollReactions or {}
hg.RagdollReactions.Stumble = {
	Cooldown = 1,            -- after the longest possible stumble, same body
	Duration = {2.6, 4.6},
	FullStrength = 0.45,     -- of that time at full strength, then the legs give out
	DoubleFakeWindow = 0.5,
	PushDuration = 2,
	PushSpeed = {70, 170},
	MaxStartSpeed = 750,     -- faster than this the body was thrown
	RunSpeed = 280,          -- what the feet can keep up with: slowed to this at the start
	DisruptMax = 40,         -- damage during a stumble that ends it
	DamageFailChance = 0.2, -- chance that one real hit ends it
	MinDamage = 15,          -- what counts as a real hit
	InstantDamage = 140,     -- a hit this big drops the body on the spot
	MaxVelocityClamp = 350,
	VelocitySmoothing = 10,
	MaxStepUpHeight = 18,
	MaxStepDownHeight = 80,
	SearchHeightBuffer = 25,
	FootHullMins = Vector(-2, -2, 0),
	FootHullMaxs = Vector(2, 2, 2),
	MaxSlopeAngle = 45,
	HipTargetHeight = 38,
	StepHeight = 20,
	PredictionTime = 0.35,
	MinStepInterval = 0.25,
	StepTrigger = 15,
	StationaryThreshold = 15,
	MinMovementSpeed = 15,
	AirCheckHeight = 110,
	AirGraceTime = 0.2,
	AirCancelFallSpeed = 300,
	AbsoluteTraceDepth = 8192,
	-- upper body pose; the legs belong to the stepping, so no leg bones here
	Anim = "Cower",
	AnimRate = 0.5,
	AnimStrength = 3,
	AnimBones = {"ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Head1"},
}

local Cfg = hg.RagdollReactions.Stumble
local stumbling = setmetatable({}, {__mode = "k"})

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

-- what a foot can stand on: the map and props, never a person or a weapon
local function GroundFilter(ent)
	return not (ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll() or ent:IsWeapon() or IsValid(ent:GetParent()))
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
		mask = MASK_SOLID,
		filter = GroundFilter,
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
		mask = MASK_SOLID,
		filter = GroundFilter,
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
		mask = MASK_SOLID,
		filter = GroundFilter,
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

-- Is something else moving this body, or can it not stand at all? Returns why.
local function BodyBusy(ply, rag)
	local time = CurTime()
	local org = ply.organism

	if not org then return "no organism" end
	if org.otrub then return "unconscious" end
	if not org.canmove or (org.spine1 or 0) >= (hg.organism and hg.organism.fake_spine1 or 1) then return "paralysed" end
	if org.llegamputated or org.rlegamputated then return "leg amputated" end
	if (org.lleg or 0) >= 1 or (org.rleg or 0) >= 1 or org.llegdislocation or org.rlegdislocation then return "leg broken" end
	if org.seizureActive then return "seizure" end
	if ply.ZC_Neck or org.hgNeckSlashActive then return "neck cut" end
	if hg.IsForcedDown and hg.IsForcedDown(ply) then return "forced down" end
	if ply:InVehicle() then return "in a vehicle" end
	if ply:WaterLevel() >= 2 or rag:WaterLevel() >= 2 then return "in water" end
	if IsValid(rag.AnimModule) or IsValid(ply.GetupAnim) or ply.GetupRaising or (ply.WWE_HoldDownUntil or 0) > time then return "an animation has the body" end
	if (ply.MH_HoldUntil or 0) > time then return "execution" end
	if IsValid(rag.Strangler) or rag.StrangleLocked then return "being choked" end
	if rag.fakeLegKick or rag.fracKicking or ply:GetNWFloat("InLegKick", 0) > time then return "kicking" end
	if hg.RagdollCombatInUse and hg.RagdollCombatInUse(ply) then return "ragdoll combat" end

	local E = hg.Euphoria
	if E then
		if E.Stiffened and E.Stiffened[rag] then return "stiffened" end
		local drive = E.Get and E.Get(rag)
		if drive and drive.seq ~= Cfg.Anim then return "posture" end
	end

	-- a bullet's half second stun does not lock the legs, a taser does; every
	-- other blocked control means another system owns the body
	local stun = (org.stun or 0) - time
	if stun > 1.5 then return "stunned" end
	if stun <= 0 and hook_Run("CanControlFake", ply, rag) ~= nil then return "another system has the body" end
end

local function BeingCarried(rag)
	if rag:IsPlayerHolding() then return true end

	for _, p in player.Iterator() do
		local wep = p:GetActiveWeapon()
		if IsValid(wep) and wep.GetCarrying then
			local ok, carried = pcall(wep.GetCarrying, wep)
			if ok and carried == rag then return true end
		end
	end

	return false
end

-- the hunched upper body, played by the Euphoria driver. hgStumblePose tells
-- hg_euphoria.lua this is no posture: fake control stays with the player.
local function StartPose(rag)
	local E = hg.Euphoria
	if not (E and E.Drive and E.Enabled and E.Enabled()) then return end

	rag.hgStumblePose = Cfg.Anim
	E.Drive(rag, Cfg.Anim, {bones = Cfg.AnimBones, rate = Cfg.AnimRate, strength = Cfg.AnimStrength})
end

local function StopPose(rag)
	local E = hg.Euphoria
	if not (E and E.Get and E.Stop) then return end

	local function stop()
		if not IsValid(rag) or stumbling[rag] then return end
		local drive = E.Get(rag)
		if drive and drive.seq == Cfg.Anim then E.Stop(rag) end
	end

	stop()
	timer_Simple(0.1, stop) -- a driver that was still being created
end

local function TryStart(rag, ply, pushDir, speed, force, duration)
	if not cvEnabled:GetBool() then return false, "stumbling_enabled is 0" end
	if not IsValid(rag) or not IsValid(ply) or not ply:Alive() then return false, "no body" end
	if ply.FakeRagdoll ~= rag then return false, "not this player's body" end
	if stumbling[rag] then return false, "already stumbling" end

	local time = CurTime()
	if not force and (rag.stumbleCD or 0) > time then return false, "cooldown" end

	local busy = BodyBusy(ply, rag)
	if busy then return false, busy end
	if BeingCarried(rag) then return false, "being carried" end

	local pelvisPhys = GetBonePhys(rag, "ValveBiped.Bip01_Pelvis")
	local spinePhys = GetBonePhys(rag, "ValveBiped.Bip01_Spine2")
	if not IsValid(pelvisPhys) or not IsValid(spinePhys) then return false, "model has no hips / chest physics" end

	local vel = pelvisPhys:GetVelocity()
	if math_abs(vel.z) > 260 or vel:Length2D() > Cfg.MaxStartSpeed then return false, "thrown or falling" end

	local pelvisPos = pelvisPhys:GetPos()
	local tr = util_TraceLine({
		start = pelvisPos,
		endpos = pelvisPos - vector_up * 70,
		filter = GroundFilter,
		mask = MASK_SOLID,
	})
	if not tr.Hit then return false, "no ground under the hips" end
	if pelvisPos.z - tr.HitPos.z < 22 then return false, "already down" end

	local st = {
		ply = ply,
		startTime = time,
		endTime = time + (duration or math_Rand(Cfg.Duration[1], Cfg.Duration[2])),
		disrupt = 0,
		smoothedVelocity = Vector(vel.x, vel.y, 0),
		lastGroundCheckTime = 0,
		nextBusyCheck = time + 0.1,
		pelvisPhys = pelvisPhys,
		spinePhys = spinePhys,
		headPhys = GetBonePhys(rag, "ValveBiped.Bip01_Head1"),
	}

	if isvector(pushDir) and IsFiniteVector(pushDir) then
		local dir = Vector(pushDir.x, pushDir.y, 0)
		if dir:LengthSqr() > 0.0001 then
			dir:Normalize()
			st.pushData = {
				dir = dir,
				startTime = time,
				duration = Cfg.PushDuration,
				speed = math_Clamp(speed or 120, Cfg.PushSpeed[1], Cfg.PushSpeed[2]),
			}
		end
	end

	-- a hard hit: the first step takes the speed the legs cannot follow
	local over = vel:Length2D()
	if over > Cfg.RunSpeed then
		local cut = Vector(vel.x, vel.y, 0) * (1 - Cfg.RunSpeed / over)
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local phys = rag:GetPhysicsObjectNum(i)
			if IsValid(phys) then phys:SetVelocity(phys:GetVelocity() - cut) end
		end
		st.smoothedVelocity:Mul(Cfg.RunSpeed / over)
	end

	-- the arms: out for balance, then ahead to catch the fall
	st.armPhase = math_Rand(0, 6)
	st.arms = {}
	for i = 1, 2 do
		local side = i == 1 and "L" or "R"
		local shoulder = GetBonePhys(rag, "ValveBiped.Bip01_" .. side .. "_UpperArm")
		local elbow = GetBonePhys(rag, "ValveBiped.Bip01_" .. side .. "_Forearm")
		local hand = GetBonePhys(rag, "ValveBiped.Bip01_" .. side .. "_Hand")
		if IsValid(shoulder) and IsValid(elbow) and IsValid(hand) then
			st.arms[i] = {side = side, shoulder = shoulder, elbow = elbow, hand = hand}
		end
	end

	-- this body's own standing hip height and weight
	local lf, rf = GetBonePhys(rag, "ValveBiped.Bip01_L_Foot"), GetBonePhys(rag, "ValveBiped.Bip01_R_Foot")
	local footZ = math_min(IsValid(lf) and lf:GetPos().z or pelvisPos.z - 38, IsValid(rf) and rf:GetPos().z or pelvisPos.z - 38)
	st.hipHeight = math_Clamp(pelvisPos.z - footZ - 2, 28, 44)

	local mass = 0
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then mass = mass + phys:GetMass() end
	end
	st.bodyMass = mass > 0 and mass or 60

	initLegs(rag, st, Cfg)

	if IKSystem and rag:LookupBone("ValveBiped.Bip01_L_Thigh") and rag:LookupBone("ValveBiped.Bip01_R_Thigh") then
		IKSystem.RemoveEntityChains(rag)
		st.ikChains = {
			IKSystem.CreateChain(rag, {"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_L_Foot"}, "StumbleLegL", Vector(0, 0, 50)),
			IKSystem.CreateChain(rag, {"ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_R_Foot"}, "StumbleLegR", Vector(0, 0, 50)),
		}
	end

	stumbling[rag] = st
	rag.stumbleCD = time + Cfg.Duration[2] + Cfg.Cooldown
	StartPose(rag)

	return true
end

local function StartStumble(rag, ply, ...)
	local ok, why = TryStart(rag, ply, ...)
	local who = IsValid(ply) and ply:Nick() or "?"

	if ok then
		local st = stumbling[rag]
		SDebug(string.format("%s: stumble started (push %s, up to %.1fs)", who,
			st.pushData and math.Round(st.pushData.speed) or "none", st.endTime - CurTime()))
	else
		SDebug(who .. ": no stumble: " .. tostring(why))
	end

	return ok, why
end

local function EndStumble(rag, why)
	local st = stumbling[rag]
	if not st then return end

	stumbling[rag] = nil
	if IKSystem and IsValid(rag) then IKSystem.RemoveEntityChains(rag) end
	StopPose(rag)

	SDebug(string.format("%s: stumble ended after %.1fs: %s", IsValid(st.ply) and st.ply:Nick() or "?", CurTime() - st.startTime, why or "stopped"))
end

-- ===== for other systems =====

-- force skips the chance roll and the cooldown, never the "can they stand" checks
function hg.RagdollStumble(ply, rag, pushDir, speed, force, duration)
	if not force and math_random() >= cvChance:GetFloat() then
		SDebug((IsValid(ply) and ply:Nick() or "?") .. ": no stumble: chance roll")
		return false, "chance roll"
	end

	return StartStumble(rag, ply, pushDir, speed, force, duration)
end

function hg.StopRagdollStumble(rag, why)
	EndStumble(rag, why or "stopped by another system")
end

function hg.GetStumbleState(ply)
	local rag = IsValid(ply) and ply.FakeRagdoll
	return IsValid(rag) and stumbling[rag] or nil
end

function hg.IsStumbling(ply)
	return hg.GetStumbleState(ply) ~= nil
end

-- Something shoved this player (a push, a thrown thing) and they are about to go
-- down: which way, and how hard (0-100). No damage is needed for a stumble.
function hg.NoteKnock(ply, dir, power)
	if not IsValid(ply) or not isvector(dir) then return end
	dir = Vector(dir.x, dir.y, 0)
	if dir:LengthSqr() < 0.0001 then return end
	ply.hgStumbleHit = {damage = math_Clamp(power or 40, 0, 100), biggest = 0, dir = dir:GetNormalized(), time = CurTime()}
end

-- The fake key while already down (fake/sv_input.lua). True = key used here.
function hg.FakeDoubleStumble(ply)
	local rag = IsValid(ply) and ply.FakeRagdoll
	if not IsValid(rag) then return false end

	local st = stumbling[rag]
	if st then
		-- lets go and drops; the first second is ignored so that mashing the
		-- key on the way down does not cancel every stumble
		if CurTime() - st.startTime > 1 then EndStumble(rag, "let go (fake key)") end
		return true
	end

	if not cvManual:GetBool() or CurTime() - (ply.hgFakedAt or 0) > Cfg.DoubleFakeWindow then return false end

	return (StartStumble(rag, ply, ply:GetForward(), 120, true))
end

-- ===== the stumble itself =====

-- How much is left in the legs: all of it at first, nothing at the end.
local function Strength(st, time)
	local life = math_Clamp((time - st.startTime) / (st.endTime - st.startTime), 0, 1)
	local k = math_Clamp((life - Cfg.FullStrength) / (1 - Cfg.FullStrength), 0, 1)
	return 1 - k * k
end

-- Each arm swings against the other for balance. When the legs go, both reach
-- for the ground in front of the fall. An arm that is held, holds something,
-- is used by the player or is broken is left alone.
local function DriveArms(rag, st, time, dt, strength)
	local l, r = st.arms[1], st.arms[2]
	if not l or not r or not IsValid(l.shoulder) or not IsValid(r.shoulder) then return end

	local right = r.shoulder:GetPos() - l.shoulder:GetPos()
	right.z = 0
	if right:LengthSqr() < 1 then return end
	right:Normalize()

	local going = Vector(st.smoothedVelocity.x, st.smoothedVelocity.y, 0)
	local speed = going:Length()
	if speed > 5 then going:Normalize() else going = vector_up:Cross(right) end

	local ply, org = st.ply, st.ply.organism or {}
	local reach = math_Clamp((0.55 - strength) / 0.35, 0, 1)
	local chest = st.spinePhys:GetPos()
	local chestVel = st.spinePhys:GetVelocity()
	local wild = math_Clamp(0.5 + speed / 200, 0.5, 1.2)

	for i = 1, 2 do
		local arm = st.arms[i]
		local key = i == 1 and IN_ATTACK or IN_ATTACK2
		local bone = i == 1 and "larm" or "rarm"
		if not ply:KeyDown(key) and not IsValid(rag[i == 1 and "ConsLH" or "ConsRH"])
			and (org[bone] or 0) < 1 and not org[bone .. "amputated"] and IsValid(arm.hand) and IsValid(arm.elbow) then
			local sign = i == 1 and -1 or 1
			local swing = math_sin(time * 6.5 + st.armPhase + (i == 1 and 0 or math.pi * 0.8))
			local balance = arm.shoulder:GetPos() + right * (sign * (16 + 3 * swing)) + going * (5 + 5 * swing) + vector_up * (1 + 11 * swing * wild)
			local catch = chest + going * 22 + right * (sign * 8) - vector_up * 16
			local target = LerpVector(reach, balance, catch)

			for n = 1, 2 do
				local phys = n == 1 and arm.hand or arm.elbow
				local goal = n == 1 and target or LerpVector(0.55, arm.shoulder:GetPos(), target)
				local want = (goal - phys:GetPos()) * 9
				if want:LengthSqr() > 240 * 240 then want = want:GetNormalized() * 240 end
				local change = want - (phys:GetVelocity() - chestVel)
				local most = 1700 * dt
				if change:LengthSqr() > most * most then change = change:GetNormalized() * most end
				if IsFiniteVector(change) then phys:AddVelocity(change) end
			end
		end
	end
end

local function UpdateStumble(rag, st, time, dt)
	local pelvisPhys, spinePhys = st.pelvisPhys, st.spinePhys
	if not IsValid(pelvisPhys) or not IsValid(spinePhys) then return "bones gone" end

	local pelvisPos = pelvisPhys:GetPos()
	local rawVel = pelvisPhys:GetVelocity()
	if not IsFiniteVector(pelvisPos) then return "bad position" end

	local groundCheck = time - st.lastGroundCheckTime > 0.05

	if groundCheck then
		local airTr = util_TraceLine({
			start = pelvisPos,
			endpos = pelvisPos - vector_up * Cfg.AirCheckHeight,
			filter = GroundFilter,
			mask = MASK_SOLID,
		})

		if airTr.Hit then
			st.airSince = nil
		else
			st.airSince = st.airSince or time
			if time - st.airSince > Cfg.AirGraceTime or rawVel.z < -Cfg.AirCancelFallSpeed then return "off the ground" end
		end
	end

	-- the push eases the body up to a stagger pace and never beyond it, so the
	-- feet can keep up
	local push = st.pushData
	if push then
		local t = (time - push.startTime) / push.duration

		if t < 1 then
			local want = push.speed * math_sin(math_Clamp(t * 1.6, 0, 1) * math.pi * 0.5)
			want = want * (1 - math_Clamp((t - 0.6) / 0.4, 0, 1))

			for i = 1, 2 do
				local phys = i == 1 and pelvisPhys or spinePhys
				local along = phys:GetVelocity():Dot(push.dir)
				if along < want then
					phys:ApplyForceCenter(push.dir * (math_min(want - along, 420 * dt) * phys:GetMass()))
				end
			end
		else
			st.pushData = nil
		end
	end

	st.smoothedVelocity = LerpVector(math_min(dt * Cfg.VelocitySmoothing, 1), st.smoothedVelocity, Vector(rawVel.x, rawVel.y, 0))
	local safeVel = Vector(st.smoothedVelocity.x, st.smoothedVelocity.y, 0)
	local speed = safeVel:Length()

	if speed > Cfg.MaxVelocityClamp then
		safeVel = safeVel:GetNormalized() * Cfg.MaxVelocityClamp
		speed = Cfg.MaxVelocityClamp
	end

	if groundCheck then
		updateGhostPositions(rag, st, speed > Cfg.MinMovementSpeed, safeVel, Cfg)
		st.lastGroundCheckTime = time
	end

	-- steps
	local stepSpeed = math_Clamp(3 + speed / 40, 3, 10)

	for i = 1, 2 do
		local state = st.legState[i]

		if state.isStepping then
			state.progress = state.progress + dt * stepSpeed

			if state.progress >= 1 then
				state.isStepping = false
				state.lastStepTime = time
				st.footPositions[i] = state.targetPos
				st.lockedFootPositions[i] = state.targetPos
			else
				local nextPos = LerpVector(state.progress, state.startPos, state.targetPos)
				nextPos.z = nextPos.z + math_sin(state.progress * math.pi) * Cfg.StepHeight
				st.footPositions[i] = nextPos
			end
		elseif speed < Cfg.StationaryThreshold then
			if state.isLocked then
				st.footPositions[i] = LerpVector(0.3, st.footPositions[i], st.lockedFootPositions[i])
			else
				state.isLocked = true
				st.lockedFootPositions[i] = st.footPositions[i]
			end
		else
			state.isLocked = false

			local other = st.legState[i == 1 and 2 or 1]
			if not other.isStepping and time - state.lastStepTime > Cfg.MinStepInterval
				and st.footPositions[i]:DistToSqr(st.ghostPositions[i]) > Cfg.StepTrigger * Cfg.StepTrigger then
				local target = st.ghostPositions[i]
				state.isStepping = true
				state.progress = 0
				state.startPos = st.footPositions[i]
				state.targetPos = findGroundPosition(target, rag, target.z, pelvisPos.z, Cfg) or target
			end
		end
	end

	if st.ikChains then
		for i = 1, 2 do
			local chain, target = st.ikChains[i], st.footPositions[i]
			if chain and IsFiniteVector(target) then chain:SetTarget(target) end
		end
	end

	local strength = Strength(st, time)
	DriveArms(rag, st, time, dt, strength)

	-- hold the hips up over the feet, weaker and weaker
	if st.hasGroundContact[1] or st.hasGroundContact[2] then
		local between = (st.footPositions[1] + st.footPositions[2]) / 2
		local ground = findGroundForBalance(between, rag)

		if ground then
			-- an acceleration on the whole body's weight: carries it below its
			-- own standing height, nothing above, so it can never float
			local diffZ = ground.z + (st.hipHeight or Cfg.HipTargetHeight) - pelvisPos.z
			local support = math_Clamp(1 + diffZ / 8, 0, 1)
			local accel = math_Clamp(480 * support + diffZ * 30 - rawVel.z * 5 * support, 0, 1400) * strength

			if accel > 0 and accel == accel then
				spinePhys:ApplyForceCenter(Vector(0, 0, accel * st.bodyMass * dt))
			end
		end

		if not st.pushData then
			local off = pelvisPos - between
			off.z = 0
			if off:LengthSqr() > 4 and IsFiniteVector(off) then
				pelvisPhys:ApplyForceCenter(off * (-530 * dt * strength))
			end
		end
	end

	-- a loose neck would drop the head on the chest: hold it up while there is strength
	if IsValid(st.headPhys) and st.headPhys:GetPos().z < spinePhys:GetPos().z + 9 then
		st.headPhys:AddVelocity(vector_up * (900 * dt * strength))
	end

	-- hips near the feet, or the head well below the hips: the body is down
	local feetZ = math_min(st.footPositions[1].z, st.footPositions[2].z)
	if pelvisPos.z - feetZ < 13 or (IsValid(st.headPhys) and st.headPhys:GetPos().z - pelvisPos.z < -4) then
		st.headLowSince = st.headLowSince or time
		if time - st.headLowSince > 0.35 then return "down" end
	else
		st.headLowSince = nil
	end
end

local function EndReason(rag, st, time)
	local ply = st.ply
	if not IsValid(ply) or not ply:Alive() or ply.FakeRagdoll ~= rag then return "died or got up" end
	if st.disrupt >= Cfg.DisruptMax then return "knocked off balance" end
	if time >= st.endTime then return "time up" end

	if time >= st.nextBusyCheck then
		st.nextBusyCheck = time + 0.1
		if time - st.startTime > 0.3 and ply:KeyDown(IN_DUCK) then return "let go (crouch key)" end
		return BodyBusy(ply, rag) or (BeingCarried(rag) and "picked up") or nil
	end
end

hook_Add("Think", "hg_ragdollreactions_stumble", function()
	if next(stumbling) == nil then return end

	local time, dt = CurTime(), FrameTime()

	for rag, st in pairs(stumbling) do
		if not IsValid(rag) then
			stumbling[rag] = nil
		else
			local why = EndReason(rag, st, time) or UpdateStumble(rag, st, time, dt)
			if why then EndStumble(rag, why) end
		end
	end
end)

-- ===== what starts and ends one =====

hook_Add("Should Fake Up", "hg_reactions_stumble", function(ply)
	if hg.IsStumbling(ply) then return false end
end)

hook_Add("Fake", "hg_reactions_stumble", function(ply, rag)
	if not IsValid(ply) or not IsValid(rag) or ply.FakeRagdoll ~= rag then return end

	local time = CurTime()
	ply.hgFakedAt = time
	if not cvEnabled:GetBool() then return end

	if time - (ply.hgVoluntaryFakeAt or -1) < 0.1 then
		SDebug(ply:Nick() .. ": no stumble: went down on purpose")
		return
	end

	-- a tick later: whatever knocked them down has set its stun / animation by then
	timer_Simple(0, function()
		if not IsValid(ply) or not IsValid(rag) or ply.FakeRagdoll ~= rag then return end
		if rag.hgStumbleTest then return end

		local hit = ply.hgStumbleHit
		if hit and CurTime() - hit.time > 1 then hit = nil end
		if hit and (hit.blast or hit.damage >= Cfg.InstantDamage) then
			SDebug(ply:Nick() .. ": no stumble: hit too hard")
			return
		end

		-- away from the hit, else the way they were moving, else anywhere
		local vel = rag:GetVelocity()
		local dir, speed
		if hit and hit.dir then
			dir, speed = hit.dir, 60 + hit.damage * 1.5
		elseif vel:Length2D() > 30 then
			dir, speed = vel, vel:Length2D()
		else
			dir, speed = Angle(0, math_Rand(-180, 180), 0):Forward(), Cfg.PushSpeed[1]
		end

		hg.RagdollStumble(ply, rag, dir, speed)
	end)
end)

hook_Add("HomigradDamage", "hg_reactions_damage", function(victim, dmgInfo)
	if not IsValid(victim) or not dmgInfo or not cvEnabled:GetBool() then return end

	-- the organ code spends the damage before this hook runs
	local dmg = hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage()
	if not dmg or dmg <= 0 then return end

	local ply = victim
	if not victim:IsPlayer() then
		ply = victim:IsRagdoll() and hg.RagdollOwner and hg.RagdollOwner(victim) or nil
	end
	if not IsValid(ply) then return end

	local blast = dmgInfo:IsDamageType(DMG_BLAST)
	local rag = ply.FakeRagdoll

	if not IsValid(rag) then
		-- still standing: remembered for the fall that may follow
		local time = CurTime()
		local hit = ply.hgStumbleHit
		if not hit or time - hit.time > 1 then
			hit = {damage = 0, biggest = 0}
			ply.hgStumbleHit = hit
		end
		hit.time = time
		hit.damage = hit.damage + dmg
		hit.blast = hit.blast or (blast and dmg >= Cfg.MinDamage)

		if dmg >= hit.biggest then
			hit.biggest = dmg
			local dir = dmgInfo:GetDamageForce()
			dir = Vector(dir.x, dir.y, 0)
			if dir:LengthSqr() < 1 then
				local att = dmgInfo:GetAttacker()
				if IsValid(att) and att ~= ply then
					dir = ply:GetPos() - att:GetPos()
					dir.z = 0
				end
			end
			hit.dir = dir:LengthSqr() >= 1 and dir:GetNormalized() or hit.dir
		end
		return
	end

	local st = stumbling[rag]
	if not st then return end

	local att = dmgInfo:GetAttacker()
	local kicked = false
	if IsValid(att) and att:IsPlayer() and att ~= ply then
		local attRag = att.FakeRagdoll
		kicked = att:GetNWFloat("InLegKick", 0) > CurTime() or (IsValid(attRag) and attRag.fracKicking) or false
	end

	if kicked or (blast and dmg >= 30) or (dmg >= Cfg.MinDamage and math_random() < Cfg.DamageFailChance) then
		st.disrupt = Cfg.DisruptMax
	else
		st.disrupt = st.disrupt + dmg * (dmgInfo:IsDamageType(DMG_CLUB) and 1.5 or 1)
	end
end)

hook_Add("PlayerDeath", "hg_reactions_stumble", function(ply)
	EndStumble(ply.FakeRagdoll or NULL, "died")
	ply.hgStumbleHit = nil
end)

-- ===== settings and test =====

cvars.AddChangeCallback("stumbling_enabled", function(_, _, new)
	local on = tonumber(new) == 1
	if not on then
		local list = {}
		for rag in pairs(stumbling) do list[#list + 1] = rag end
		for _, rag in ipairs(list) do EndStumble(rag, "stumbling disabled") end
	end
	print("[hg_stumble] stumbling " .. (on and "enabled" or "disabled"))
end, "hg_stumble_master")

hook_Add("InitPostEntity", "hg_stumble_setup", function()
	-- the server still had a saved "0" from when stumbling was switched off, and
	-- some addons block RunConsoleCommand, so it is set directly.
	-- Once only: after this, whatever the owner sets stays.
	if cookie.GetNumber("hg_stumble_build", 0) < 4 then
		cookie.Set("hg_stumble_build", "4")
		cvEnabled:SetBool(true)
		cvChance:SetFloat(1)
	end
	print("[hg_stumble] stumbling is " .. (cvEnabled:GetBool() and "on" or "OFF (stumbling_enabled 1 turns it on)"))

	-- the workshop Fedhoria takes over every ragdoll and fights this
	if ConVarExists("fedhoria_enabled") and GetConVar("fedhoria_enabled"):GetBool() then
		if not pcall(function() GetConVar("fedhoria_enabled"):SetBool(false) end) then RunConsoleCommand("fedhoria_enabled", "0") end
		print("[hg_stumble] workshop Fedhoria switched off (it fights the fake ragdoll)")
	end
end)

concommand.Add("hg_stumble_test", function(ply, _, args)
	if not IsValid(ply) or not ply:IsAdmin() then return end
	if not ply:Alive() then ply:ChatPrint("[stumble test] you are dead") return end
	if IsValid(ply.FakeRagdoll) then ply:ChatPrint("[stumble test] stand up first") return end

	hg.Fake(ply)
	local rag = ply.FakeRagdoll
	if not IsValid(rag) then ply:ChatPrint("[stumble test] could not go down") return end
	rag.hgStumbleTest = true -- no random roll on top

	timer_Simple(0, function()
		if not IsValid(ply) or not IsValid(rag) then return end
		local dir = Angle(0, ply:EyeAngles().y, 0):Forward()
		local ok, why = hg.RagdollStumble(ply, rag, dir, tonumber(args[1] or "") or 140, true)
		ply:ChatPrint("[stumble test] " .. (ok and "started" or "did not start: " .. tostring(why)))
	end)
end)
