--\\ Conscious wound clutching.
-- A faked player who is conscious and idle clamps a hand over their worst
-- wound: the closest arm reaches for it (or the other arm when the wound is
-- on an arm) and the fingers of that hand close slightly, as if they are
-- trying to stop the bleeding.
-- Unconscious / stunned bodies stay limp, and the pose steps aside while the
-- player is attacking, aiming or grabbing, so it never fights combat.
-- The clutch is alive and drag-free: the hand eases onto the wound instead of
-- snapping, the fingers curl gradually, a fast fall loosens the grip (the arm
-- trails behind) and the low shadow damping keeps the body falling at normal
-- speed while it is held.

local ANGLE_ZERO = Angle(0, 0, 0)
local vecUp = Vector(0, 0, 1)

-- Only combat/aim input should take the clutch off the wound. Walking or
-- holding E/Shift used to disable the whole thing, which made it look like
-- wound grabbing never happened.
local HOLD_BUSY_KEYS = {
	IN_ATTACK, IN_ATTACK2,
}

-- Feel constants: how fast the fingers ease, how long the hand takes to
-- settle onto the wound, and how body speed loosens the grip.
local FINGER_EASE = 10          -- per-second approach rate of the finger curl
local SETTLE_TIME = 0.45        -- seconds for the hand to glide onto the wound
local LOOSE_GRIP_SPEED = 60     -- u/s of body motion where the grip loosens
local LOOSE_GRIP_RANGE = 160    -- u/s further before the grip is fully loose

local function Phys(rag, logical)
	local num = hg.realPhysNum and hg.realPhysNum(rag, logical) or logical
	local phys = rag:GetPhysicsObjectNum(num)
	return IsValid(phys) and phys or nil
end

-- All finger bones of one hand: 0 = thumb, 1-4 = the other digits, and the
-- "" / 1 / 2 suffix is the base / first / second phalanx of each digit.
-- Same layout and curl angles as the TPIK grip clench (ClenchHandC in
-- sh_arm_artery.lua), so the wound grip reads as a hand closing instead of
-- four slightly bent sticks.
local FINGER_BONES = {
	{ "Finger0", 0.5, true }, { "Finger01", 0.6, true }, { "Finger02", 0.5, true },
	{ "Finger1", 1.0 }, { "Finger11", 1.1 }, { "Finger12", 0.55 },
	{ "Finger2", 1.0 }, { "Finger21", 1.1 }, { "Finger22", 0.55 },
	{ "Finger3", 0.95 }, { "Finger31", 1.05 }, { "Finger32", 0.55 },
	{ "Finger4", 0.9 }, { "Finger41", 1.0 }, { "Finger42", 0.5 },
}
local FINGER_CURL = Angle(0, -72, 0)  -- digits fold into the palm
local THUMB_CURL = Angle(-38, 35, 0)  -- thumb tucks across the fingers
local THUMB_SCALE = 0.62

-- amount is clench progress, 0..1.2 (0 = open hand, 1 = full grip).
local function SetFingers(rag, side, amount)
	amount = math.Clamp(amount, 0, 1.2)
	for _, f in ipairs(FINGER_BONES) do
		local id = rag:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. f[1])
		if id then
			if amount > 0.01 then
				local curl = f[3] and THUMB_CURL or FINGER_CURL
				local scale = f[3] and THUMB_SCALE or f[2]
				rag:ManipulateBoneAngles(id, curl * (amount * scale))
			else
				rag:ManipulateBoneAngles(id, ANGLE_ZERO)
			end
		end
	end
end

-- ComputeShadowControl persists on a physics object until it is replaced.
-- The clutch is the last writer to its arm chain, so when it steps aside the
-- limbs must be explicitly released - otherwise the hand stays pinned to the
-- last wound position while the body moves on (the "frozen hand" seen when
-- entering fake).
local releaseParams = {}
local function ReleaseChain(rag, chain)
	for _, phys in ipairs(chain) do
		if IsValid(phys) then
			releaseParams.secondstoarrive = 0.01
			releaseParams.pos = phys:GetPos()
			releaseParams.angle = phys:GetAngles()
			releaseParams.maxangular = 0
			releaseParams.maxangulardamp = 0
			releaseParams.maxspeed = 0
			releaseParams.maxspeeddamp = 0
			releaseParams.teleportdistance = 0
			phys:ComputeShadowControl(releaseParams)
			phys:Wake()
		end
	end
end

-- The finger curl is eased per side, so a side switch or release opens the
-- old hand gradually while the new one closes. A fall-grab owns its fingers,
-- so the easing steps aside for it.
local function FingersTick(rag)
	local now = CurTime()
	local dt = math.Clamp(now - (rag.hgWoundClutchFingerLastT or now), 0, 0.1)
	rag.hgWoundClutchFingerLastT = now
	local k = 1 - math.exp(-FINGER_EASE * dt)

	local function Ease(side)
		local cur = rag["hgWoundClutchFinger" .. side]
		local target = rag["hgWoundClutchFingerTarget" .. side] or 0
		if (cur == nil or cur == 0) and target == 0 then return end
		if IsValid(side == "L" and rag.ConsLH or rag.ConsRH) then return end -- the grab owns the fingers
		cur = cur or 0
		cur = cur + (target - cur) * k
		if math.abs(cur - target) < 0.01 then cur = target end
		rag["hgWoundClutchFinger" .. side] = cur
		SetFingers(rag, side, cur)
		if cur == target and target == 0 then
			rag["hgWoundClutchFinger" .. side] = nil
		end
	end

	Ease("L")
	Ease("R")

	-- The bone manipulations above only move the server's own copy of the
	-- model; every client renders the ragdoll from its own simulation. The
	-- clench progress is synced as a netwearable and applied client-side
	-- (cl_wound_clutch.lua). Quantized to 0.01 so a settled grip does not
	-- resend a value every tick.
	local L = math.Round((rag.hgWoundClutchFingerL or 0) * 100) / 100
	local R = math.Round((rag.hgWoundClutchFingerR or 0) * 100) / 100
	local v = Vector(L, R, 0)
	local last = rag.hgWoundClutchFingersNW
	if last == nil or v ~= last then
		rag.hgWoundClutchFingersNW = v
		rag:SetNWVector("HG_WoundClutchFingers", v)
	end
end

function hg.ResetWoundClutch(rag)
	if not IsValid(rag) then return end

	rag.hgWoundClutchActive = nil
	if rag.SetNWBool and rag:GetNWBool("HG_WoundClutch", false) then
		rag:SetNWBool("HG_WoundClutch", false)
	end
	rag.hgWoundClutchSettle = 0
	rag.hgWoundClutchSettleLastT = nil

	local side = rag.hgWoundClutchSide or rag.hgWoundClutchLastSide
	rag.hgWoundClutchSide = nil
	if not side then return end
	rag.hgWoundClutchLastSide = side

	-- release the shadow control left on this arm chain (shoulder, elbow,
	-- hand) so the arm goes free instead of staying stuck at the wound
	local upper, fore, hand
	if side == "L" then
		upper, fore, hand = Phys(rag, 3), Phys(rag, 4), Phys(rag, 5)
	else
		upper, fore, hand = Phys(rag, 2), Phys(rag, 6), Phys(rag, 7)
	end
	ReleaseChain(rag, {upper, fore, hand})

	-- release the cradled arm's chain too (a wounded arm held across the
	-- chest while the worst wound faces the ground, see WoundClutch)
	local cradle = rag.hgWoundClutchCradleSide
	if cradle then
		rag.hgWoundClutchCradleSide = nil
		local cUpper, cFore, cHand
		if cradle == "L" then
			cUpper, cFore, cHand = Phys(rag, 3), Phys(rag, 4), Phys(rag, 5)
		else
			cUpper, cFore, cHand = Phys(rag, 2), Phys(rag, 6), Phys(rag, 7)
		end
		ReleaseChain(rag, {cUpper, cFore, cHand})
	end

	-- the fingers ease open on their own (FingersTick) instead of snapping
	-- flat; while that hand is in a grab the grab owns the fingers
	rag["hgWoundClutchFingerTarget" .. side] = 0
end

local function ClampReach(from, to, minLen, maxLen)
	local diff = to - from
	local len = diff:Length()
	if len < 0.001 then return from + vecUp * minLen end
	if len > maxLen then return from + diff * (maxLen / len) end
	if len < minLen then return from + diff * (minLen / len) end
	return to
end

-- "L"/"R" when the bone belongs to an arm, nil for every other body part.
local function ArmWoundSide(boneName)
	if not boneName then return end

	local arm = boneName:find("UpperArm", 1, true)
		or boneName:find("Forearm", 1, true)
		or boneName:find("Hand", 1, true)
		or boneName:find("Finger", 1, true)
	if not arm then return end

	if boneName:find("_L_", 1, true) then return "L" end
	if boneName:find("_R_", 1, true) then return "R" end
end

-- Worst wound on a bone this ragdoll actually has, newest wins ties.
-- Normal and arterial wound entries both use
-- {severity, localPos, localAng, boneName/boneIndex, time}.
local function PickWound(org, rag)
	if not org then return end

	local best, bestId, bestName

	local function consider(list)
		for i = 1, #(list or {}) do
			local w = list[i]
			if w and w[1] and w[1] >= 1 and w[2] and w[4] then
				local boneName = isstring(w[4]) and w[4] or rag:GetBoneName(w[4])
				local boneId = boneName and rag:LookupBone(boneName)
				if boneId then
					if not best or w[1] > best[1]
						or (w[1] == best[1] and (w[5] or 0) > (best[5] or 0)) then
						best, bestId, bestName = w, boneId, boneName
					end
				end
			end
		end
	end

	consider(org.wounds)
	consider(org.arterialwounds)
	return best, bestId, bestName
end

function hg.WoundClutch(rag, ply)
	if not IsValid(rag) or not IsValid(ply) or not ply:IsPlayer() then return end

	-- Ease both hands' fingers toward their goal every tick, so a release or
	-- side switch never pops the curl flat.
	FingersTick(rag)

	local org = ply.organism
	if not org or not ply:Alive() or ply.FakeRagdoll ~= rag then
		hg.ResetWoundClutch(rag)
		return
	end

	local main = rag:GetPhysicsObject()
	local mainVel = IsValid(main) and main:GetVelocity():Length() or 0

	-- A fast fall no longer releases the clutch: the grip loosens with body
	-- speed (see below), so the hand stays with the wound while the body
	-- falls at normal speed and re-tightens on landing.
	local busy = org.otrub or org.incapacitated or org.alive == false
		or rag.StrangleLocked == true
		or rag.hgNoControl == true
		or IsValid(rag.AnimModule)
		or (ply.GetNWFloat and ply:GetNWFloat("InGetup", 0) > CurTime())
		or (ply.GetNWFloat and ply:GetNWFloat("WWE_AnimUntil", 0) > CurTime())
		or (ply.WWE_HoldDownUntil or 0) > CurTime()
		or (ply.GetNWBool and ply:GetNWBool("zc_fakefists", false))
		or ply:InVehicle()
		or IsValid(rag.ConsLH) or IsValid(rag.ConsRH)
		or IsValid(rag.envConsLH_auto) or IsValid(rag.envConsRH_auto)

	if not busy then
		for i = 1, #HOLD_BUSY_KEYS do
			if ply:KeyDown(HOLD_BUSY_KEYS[i]) then
				busy = true
				break
			end
		end
	end

	if busy then
		hg.ResetWoundClutch(rag)
		return
	end

	local wound, boneId, boneName = PickWound(org, rag)
	if not wound or not boneId then
		hg.ResetWoundClutch(rag)
		return
	end

	boneName = boneName or wound[4]
	local bonePos, boneAng = rag:GetBonePosition(boneId)
	if not bonePos or not boneAng then
		hg.ResetWoundClutch(rag)
		return
	end

	local woundPos = LocalToWorld(wound[2], ANGLE_ZERO, bonePos, boneAng)

	-- lift the hand a hair off the skin, along the wound normal
	local outward = woundPos - bonePos
	if outward:LengthSqr() < 0.01 then
		outward = vecUp
	else
		outward:Normalize()
	end
	woundPos = woundPos + outward * 1.5

	local lOK = not (org.larmamputated or (org.larm or 0) >= 1)
	local rOK = not (org.rarmamputated or (org.rarm or 0) >= 1)

	local lUpper, lFore, lHand = Phys(rag, 3), Phys(rag, 4), Phys(rag, 5)
	local rUpper, rFore, rHand = Phys(rag, 2), Phys(rag, 6), Phys(rag, 7)

	lOK = lOK and lUpper and lFore and lHand
	rOK = rOK and rUpper and rFore and rHand

	if not lOK and not rOK then
		hg.ResetWoundClutch(rag)
		return
	end

	-- Wound on an arm: use the other arm. Anywhere else: the closest arm.
	local side
	local woundSide = ArmWoundSide(boneName)
	if woundSide == "L" then
		side = rOK and "R" or (lOK and "L" or nil)
	elseif woundSide == "R" then
		side = lOK and "L" or (rOK and "R" or nil)
	elseif lOK and (not rOK or lUpper:GetPos():DistToSqr(woundPos) <= rUpper:GetPos():DistToSqr(woundPos)) then
		side = "L"
	else
		side = "R"
	end

	if not side then
		hg.ResetWoundClutch(rag)
		return
	end

	local isLeft = side == "L"
	local upper = isLeft and lUpper or rUpper
	local fore = isLeft and lFore or rFore
	local hand = isLeft and lHand or rHand

	local shoulderPos = upper:GetPos()
	local elbowPos = fore:GetPos()
	local upperLen = shoulderPos:Distance(elbowPos)
	local foreLen = elbowPos:Distance(hand:GetPos())
	local total = upperLen + foreLen
	if total < 2 then
		hg.ResetWoundClutch(rag)
		return
	end

	local spine = Phys(rag, 1)

	-- Use the torso's own frame when possible: a ragdoll keeps its entity
	-- angles, which stop matching the body once it topples over.
	local bodyRight = (spine and spine:GetAngles():Right()) or rag:GetAngles():Right()
	local sideSign = isLeft and -1 or 1

	-- A fast fall must not be slowed by the clutch: the grip loosens with
	-- body speed, so the arm trails behind while airborne and only
	-- re-tightens once the body settles.
	local grip = 1
	if mainVel > LOOSE_GRIP_SPEED then
		grip = math.Clamp(1 - (mainVel - LOOSE_GRIP_SPEED) / LOOSE_GRIP_RANGE, 0.25, 1)
	end

	-- A fresh engagement (or side switch) eases the hand onto the wound
	-- instead of teleporting it there.
	local now = CurTime()
	local settleDt = math.Clamp(now - (rag.hgWoundClutchSettleLastT or now), 0, 0.1)
	rag.hgWoundClutchSettleLastT = now
	local settleLin = math.min(1, (rag.hgWoundClutchSettle or 0) + settleDt / SETTLE_TIME)
	rag.hgWoundClutchSettle = settleLin
	local settle = settleLin * settleLin * (3 - 2 * settleLin)

	if rag.hgWoundClutchSide ~= side then
		hg.ResetWoundClutch(rag)
		rag.hgWoundClutchSide = side
		rag.hgWoundClutchSettle = 0
		rag.hgWoundClutchSettleLastT = now
		settleLin = 0
		settle = 0
	end

	-- When the worst wound faces the ground (face-up with a back wound,
	-- face-down with a belly wound, ...), the hand cannot press it from the
	-- front: the arms are raised to a suitable place ahead of the chest
	-- instead. The clutching hand presses the upper chest, and if the wound
	-- is on an arm, that wounded arm is cradled across the chest in front
	-- of it.
	local chestPos = spine and spine:GetPos() or rag:GetPos()
	local chestDir = (spine and spine:GetAngles():Forward()) or rag:GetAngles():Forward()
	local behind = outward:Z() < -0.5
	local headDir
	local pressPos, pressOut, cradleSide = woundPos, outward, nil
	if behind then
		local headId = rag:LookupBone("ValveBiped.Bip01_Head1")
		local headPos = headId and rag:GetBonePosition(headId)
		local toward = headPos and headPos - chestPos
		if toward and toward:Length() > 1 then
			toward:Normalize()
		else
			toward = (spine and spine:GetAngles():Up()) or vecUp
		end
		headDir = toward
		pressPos = chestPos + chestDir * 4 + headDir * 6
		pressOut = chestDir
		if woundSide and woundSide ~= side then
			cradleSide = woundSide
		end
	end

	-- release or (re)bind the cradled arm's shadow controls when the cradle
	-- state changes (the body rolled, the wound moved, ...); the controls
	-- persist on the physics objects until explicitly released
	if rag.hgWoundClutchCradleSide ~= cradleSide then
		local oldCradle = rag.hgWoundClutchCradleSide
		if oldCradle then
			local oUpper, oFore, oHand
			if oldCradle == "L" then
				oUpper, oFore, oHand = Phys(rag, 3), Phys(rag, 4), Phys(rag, 5)
			else
				oUpper, oFore, oHand = Phys(rag, 2), Phys(rag, 6), Phys(rag, 7)
			end
			ReleaseChain(rag, {oUpper, oFore, oHand})
		end
		rag.hgWoundClutchCradleSide = cradleSide
	end

	-- A living grip: slow presses against the wound plus a tiny finger
	-- wobble, so the hand reads as holding rather than welded.
	rag.hgWoundClutchPhase = rag.hgWoundClutchPhase or math.Rand(0, math.pi * 2)
	local phase = rag.hgWoundClutchPhase
	local press = (math.sin(now * 2.3 + phase) * 0.4 + math.sin(now * 4.1 + phase * 1.7) * 0.15) * grip * settle
	local curlWobble = math.sin(now * 2.3 + phase) * 0.03 * grip

	-- Arm chain: keep the shoulder planted, let the elbow fold and pull the
	-- hand onto the wound (or onto the chest press point while the wound
	-- faces the ground, see above). The low speed damping is deliberate -
	-- the clutch used to filter the arm's velocity (damp 100/80/220), which
	-- fed back through the stiff joints and slowed the whole body's fall.
	local handTarget = ClampReach(
		shoulderPos,
		pressPos + pressOut * press + bodyRight * (sideSign * 2),
		math.abs(upperLen - foreLen) + 0.5,
		total - 0.5
	)

	-- Put the elbow in the natural bend plane between shoulder and wound.
	-- The old target only nudged the current elbow two units sideways, so the
	-- hand was pulled while the upper arm stayed wherever physics left it.
	local toHand = handTarget - shoulderPos
	local reach = math.max(toHand:Length(), 0.01)
	local dir = toHand / reach
	local along = (upperLen * upperLen - foreLen * foreLen + reach * reach) / (2 * reach)
	along = math.Clamp(along, 0, upperLen)
	local pole = bodyRight * (sideSign * 2) - vecUp * (behind and 0.25 or 0.75)
	local perp = pole - dir * pole:Dot(dir)
	if perp:LengthSqr() < 0.01 then
		perp = vecUp - dir * vecUp:Dot(dir)
	end
	perp:Normalize()
	local bend = math.sqrt(math.max(upperLen * upperLen - along * along, 0))
	local elbowTarget = shoulderPos + dir * along + perp * bend
	hg.ShadowControl(rag, isLeft and 3 or 2, 0.10, nil, nil, nil, shoulderPos, 60 + 60 * grip, 12)
	hg.ShadowControl(rag, isLeft and 4 or 6, 0.14, nil, nil, nil, elbowTarget, 50 + 40 * grip, 10)
	hg.ShadowControl(rag, isLeft and 5 or 7, 0.10, nil, nil, nil, handTarget, (40 + 280 * grip) * (0.25 + 0.75 * settle), 18)

	-- The wounded arm, cradled across the front of the chest while the
	-- clutching hand presses over it (only while the wound faces the
	-- ground, see above).
	if cradleSide then
		local cUpper, cFore, cHand, cU, cF, cH
		if cradleSide == "L" then
			cUpper, cFore, cHand, cU, cF, cH = lUpper, lFore, lHand, 3, 4, 5
		else
			cUpper, cFore, cHand, cU, cF, cH = rUpper, rFore, rHand, 2, 6, 7
		end
		if cUpper and cFore and cHand then
			local cShoulder = cUpper:GetPos()
			local cElbow = cFore:GetPos()
			local cUpperLen = cShoulder:Distance(cElbow)
			local cForeLen = cElbow:Distance(cHand:GetPos())
			local cTotal = cUpperLen + cForeLen
			if cTotal >= 2 then
				local cHandTarget = ClampReach(
					cShoulder,
					chestPos + chestDir * 3 + headDir * 3 + bodyRight * (sideSign * 8),
					math.abs(cUpperLen - cForeLen) + 0.5,
					cTotal - 0.5
				)
				hg.ShadowControl(rag, cU, 0.10, nil, nil, nil, cShoulder, 40 + 40 * grip, 10)
				hg.ShadowControl(rag, cF, 0.14, nil, nil, nil, cElbow + bodyRight * (sideSign * 2), 40 + 40 * grip, 8)
				hg.ShadowControl(rag, cH, 0.10, nil, nil, nil, cHandTarget, 30 + 100 * grip, 10)
			end
		end
	end

	-- The hand clenches as it grabs the wound: a full grip once the hand
	-- has settled, loosening in the air. The target is clench progress
	-- (0..1.2, see SetFingers); FingersTick eases it and syncs it to the
	-- clients.
	rag["hgWoundClutchFingerTarget" .. side] = math.Clamp(grip * (0.35 + 0.65 * settle) + curlWobble, 0, 1.2)

	rag.hgWoundClutchActive = true
	-- Clients must not run weapon/arm TPIK on top of the server-driven clutch.
	if rag.SetNWBool and not rag:GetNWBool("HG_WoundClutch", false) then
		rag:SetNWBool("HG_WoundClutch", true)
	end
end

-- Never leave the hand curled on a body that stopped clutching. The eased
-- clench only decays while WoundClutch keeps ticking (a live fake body); on
-- these terminal paths no more ticks come, so the synced NW vector is
-- zeroed outright - a corpse or a fresh spawn must not keep the dead grip.
local function ClearClutchState(rag)
	if not IsValid(rag) then return end
	hg.ResetWoundClutch(rag)
	rag.hgWoundClutchFingersNW = vector_origin
	rag:SetNWVector("HG_WoundClutchFingers", vector_origin)
end

hook.Add("PlayerDeath", "HG_WoundClutchReset", function(ply)
	if not IsValid(ply) then return end
	ClearClutchState(ply.FakeRagdoll)
	ClearClutchState(ply:GetNWEntity("RagdollDeath"))
end)

hook.Add("Fake Up", "HG_WoundClutchReset", function(ply, rag)
	ClearClutchState(rag or (IsValid(ply) and ply.FakeRagdoll))
end)

-- Drive the server-side clutch. It was defined but never called before, so the
-- arm shadow controls never ran and the hand stayed wherever physics left it.
hook.Add("Think", "HG_WoundClutchDrive", function()
	for _, ply in ipairs(player.GetAll()) do
		local rag = ply.FakeRagdoll
		if IsValid(rag) and hg.WoundClutch then
			hg.WoundClutch(rag, ply)
		end
	end
end)

