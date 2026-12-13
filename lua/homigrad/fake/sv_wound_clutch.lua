--\\ Conscious wound clutching, two independent hands.
-- A faked player who is conscious and idle clamps a hand over their wounds:
-- each hand can hold a different wound, a wound made while they are already
-- holding another is picked up by the free/closest hand, and the arm pose is
-- smoothed every tick so the hands sit on the wound instead of vibrating.
-- Unconscious / stunned bodies stay limp, and the pose steps aside while the
-- player is attacking, aiming or grabbing, so it never fights combat.
--
-- The clutch eases the hand onto the wound and uses filtered shadow targets;
-- raw physics positions are never fed straight back into the arm controls.

-- Bump this when the clutch logic changes. sv_control checks it and hot-reloads
-- this module if a listen server is still running an older copy after a Lua
-- refresh, so a stale copy cannot keep driving the arms in a live session.
hg.WoundClutchVersion = 10

--\\ hg_woundclutch_debug 1: prints (to the server console, once a second per
-- player) why the clutch is not holding, and each grab phase change.
local cvDebug = ConVarExists("hg_woundclutch_debug") and GetConVar("hg_woundclutch_debug")
	or CreateConVar("hg_woundclutch_debug", "0", FCVAR_ARCHIVE,
		"Print why wound clutching is or is not running", 0, 1)

-- hg_woundclutch_log 1 (default): the same messages are also appended to
-- garrysmod/data/zc_woundclutch_log.txt, so a test session can be read back
-- without the console. Throttled and size-capped.
local cvLog = ConVarExists("hg_woundclutch_log") and GetConVar("hg_woundclutch_log")
	or CreateConVar("hg_woundclutch_log", "1", FCVAR_ARCHIVE,
		"Write wound clutch decisions to data/zc_woundclutch_log.txt", 0, 1)
local LOG_FILE = "zc_woundclutch_log.txt"
local LOG_MAX = 400000

local function LogLine(line)
	if not cvLog:GetBool() then return end
	if (file.Size(LOG_FILE, "DATA") or 0) > LOG_MAX then
		file.Write(LOG_FILE, "[log restarted: size cap]\n")
	end
	file.Append(LOG_FILE, os.date("%H:%M:%S") .. string.format(" %.2f ", CurTime()) .. line .. "\n")
end
hg.WoundClutchLog = LogLine

function hg.WoundClutchDebug(ply, msg, force)
	if not IsValid(ply) then return end
	ply.hgWCLastMsg, ply.hgWCLastMsgT = msg, CurTime() -- for hg_woundclutch_status
	if not cvDebug:GetBool() and not cvLog:GetBool() then return end
	local now = CurTime()
	ply.hgWCDebugT = ply.hgWCDebugT or {}
	if not force and ply.hgWCDebugLast == msg and (ply.hgWCDebugT[msg] or 0) > now then return end
	ply.hgWCDebugT[msg] = now + 2
	ply.hgWCDebugLast = msg
	local line = string.format("[woundclutch] %s: %s", ply:Nick(), msg)
	if cvDebug:GetBool() then print(line) end
	LogLine(line)
end
local Debug = hg.WoundClutchDebug

LogLine("[woundclutch] module loaded, version " .. hg.WoundClutchVersion)

-- who gets ragdolled, and whether the fake control loop is alive
hook.Add("Fake", "HG_WoundClutchLog", function(ply, rag)
	if not IsValid(ply) then return end
	local o = ply.organism
	LogLine(string.format("[event] %s ragdolled, in fake table=%s, wounds=%d arterial=%d",
		ply:Nick(), tostring(hg.ragdollFake and hg.ragdollFake[ply] == rag),
		#(o and o.wounds or {}), #(o and o.arterialwounds or {})))
end)

-- hg_woundclutch_status: type it in the console while ragdolled to see, right
-- there, whether the clutch sees you and why it is (not) holding.
concommand.Add("hg_woundclutch_status", function(caller)
	local targets = IsValid(caller) and { caller } or player.GetAll()
	for _, p in ipairs(targets) do
		local o = p.organism
		local line = string.format(
			"[woundclutch] %s: ragdolled=%s, in fake loop=%s (loop ran %.1fs ago), wounds=%d arterial=%d, last: %s (%.1fs ago)",
			p:Nick(), tostring(IsValid(p.FakeRagdoll)),
			tostring(hg.ragdollFake and hg.ragdollFake[p] ~= nil),
			CurTime() - (hg.FakeLoopRanAt or -999),
			#(o and o.wounds or {}), #(o and o.arterialwounds or {}),
			tostring(p.hgWCLastMsg or "nothing yet"), CurTime() - (p.hgWCLastMsgT or CurTime()))
		if IsValid(caller) then caller:PrintMessage(HUD_PRINTCONSOLE, line) else print(line) end
		LogLine(line)
	end
end)

timer.Create("HG_WoundClutchHeartbeat", 15, 0, function()
	if not cvLog:GetBool() then return end
	local inTable, faked = {}, {}
	for p in pairs(hg.ragdollFake or {}) do
		if IsValid(p) then inTable[#inTable + 1] = p:Nick() end
	end
	for _, p in ipairs(player.GetAll()) do
		if IsValid(p.FakeRagdoll) then faked[#faked + 1] = p:Nick() end
	end
	LogLine(string.format("[heartbeat] fake loop last ran %.1fs ago, fake table={%s}, ragdolled={%s}",
		CurTime() - (hg.FakeLoopRanAt or -999), table.concat(inTable, ","), table.concat(faked, ",")))
end)

--\\ v9: Artagdoll-style grab.
-- Artagdoll's woundgrab pulls the hand onto the wound with an elastic
-- (constant 2000, spring length 0) and after 0.4s WELDS the hand to the
-- wounded bone. Once welded the hand rides the body exactly - no motor
-- chasing a moving target, so no buzz and no sliding off. Here:
--   reach  - elastic + a soft IK assist bring the palm onto the wound
--   hold   - welded; the arm is left limp (zero-force controls) so it just
--            hangs off the weld, the fingers press and tremble (client)
--   check  - now and then the hand lifts off for a moment (looking at the
--            blood) and presses back down
--   loose  - tumbling fast: the grip lets go, regrabs once things calm down
-- A single wound is sometimes held with BOTH hands (Artagdoll: 40%).
-- On death the hand stays on the wound for a moment, then slides off.
local GRAB_FORCE = 2000            -- Artagdoll's elastic constant
local GRAB_DAMP = 40
local WELD_AFTER = 0.4             -- Artagdoll welds after 0.4s
local WELD_DIST = 5                -- ...when the palm is this close
local GIVE_UP_AFTER = 2.5          -- unreachable: drop and retry
local HAND_OFFSET = Vector(2, 0, 0) -- palm, in the hand bone's frame
local DOUBLE_GRAB = 0.4
local LOOSE_SPEED = 320            -- body speed that tears the grip off
local REGRAB_SPEED = 140
local CHECK_EVERY = { 5, 11 }
local CHECK_CHANCE = 0.4
local CHECK_TIME = { 0.5, 0.9 }

-- Seconds a fresh body must exist before hands may reach for a wound.
local CLUTCH_DELAY = 0.8

local ANGLE_ZERO = Angle(0, 0, 0)
local vecZero = Vector(0, 0, 0)
local vecUp = Vector(0, 0, 1)

-- Logical physics indexes used by hg.realPhysNum, mapped back to the bone
-- they are supposed to represent. A custom/bot model can be missing a stock
-- bone; realPhysNum then returns object 0, which must never be used as a hand.
local PHYS_BONE_NAME = {
	[1] = "ValveBiped.Bip01_Spine2",
	[2] = "ValveBiped.Bip01_R_UpperArm",
	[3] = "ValveBiped.Bip01_L_UpperArm",
	[4] = "ValveBiped.Bip01_L_Forearm",
	[5] = "ValveBiped.Bip01_L_Hand",
	[6] = "ValveBiped.Bip01_R_Forearm",
	[7] = "ValveBiped.Bip01_R_Hand",
}

-- The clutch is cancelled while the player is actively controlling the
-- ragdoll: moving, jumping, attacking, using, or otherwise acting on input.
local HOLD_BUSY_KEYS = {
	IN_ATTACK, IN_ATTACK2, IN_USE, IN_RELOAD,
	IN_FORWARD, IN_BACK, IN_MOVELEFT, IN_MOVERIGHT, IN_JUMP, IN_DUCK,
	IN_SPEED, IN_WALK,
}

-- Feel constants. The two smoothing constants are the important part: the
-- desired hand point is low-pass filtered before it reaches the physics
-- object, and the elbow gets a shorter filter. Reusing raw bone positions
-- every tick made the arm controls fight the solver and visibly shake.
local FINGER_EASE = 12          -- per-second approach rate of the finger curl
local SETTLE_TIME = 0.40        -- seconds for the hand to glide onto a wound
local HAND_SMOOTH = 0.14        -- seconds of hand-target smoothing
local ELBOW_SMOOTH = 0.09       -- seconds of elbow-target smoothing
local LOOSE_GRIP_SPEED = 60     -- u/s of body motion where the grip loosens
local LOOSE_GRIP_RANGE = 160    -- u/s further before the grip is fully loose
local MAX_WOUND_OFFSET = 48     -- corrupt local wound offsets are clamped here

local ARM = {
	L = {
		upper = 3, fore = 4, hand = 5, sign = -1,
		upperBone = "ValveBiped.Bip01_L_UpperArm",
		foreBone = "ValveBiped.Bip01_L_Forearm",
		handBone = "ValveBiped.Bip01_L_Hand",
	},
	R = {
		upper = 2, fore = 6, hand = 7, sign = 1,
		upperBone = "ValveBiped.Bip01_R_UpperArm",
		foreBone = "ValveBiped.Bip01_R_Forearm",
		handBone = "ValveBiped.Bip01_R_Hand",
	},
}
local ARM_ORDER = { "L", "R" }

local function Phys(rag, logical)
	local expected = PHYS_BONE_NAME[logical]
	local bone = expected and rag:LookupBone(expected)
	if expected and (not bone or bone < 0) then return nil end

	local num = hg.realPhysNum and hg.realPhysNum(rag, logical) or logical
	local phys = num and rag:GetPhysicsObjectNum(num)
	if IsValid(phys) then
		local physBone = rag:TranslatePhysBoneToBone(num)
		local physName = physBone and rag:GetBoneName(physBone)
		-- realPhysNum falls back to physics object 0 (the pelvis) when a
		-- custom model is missing a bone. Never drive the pelvis as a hand:
		-- resolve the bone directly in that case.
		if not expected or physName == expected then return phys end
	end

	if bone then
		local direct = rag:TranslateBoneToPhysBone(bone)
		phys = rag:GetPhysicsObjectNum(direct)
		if IsValid(phys) then return phys end
	end

	return nil
end

-- ComputeShadowControl persists on a physics object until it is replaced.
-- The clutch is the last writer to its arm chain, so when it steps aside the
-- limbs must be explicitly released - otherwise the hand stays pinned to the
-- last wound position while the body moves on.
local releaseParams = {}
local function ReleaseChain(chain)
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

local function ReleaseHandChain(rag, side)
	local a = ARM[side]
	if not a then return end
	ReleaseChain({
		Phys(rag, a.upper),
		Phys(rag, a.fore),
		Phys(rag, a.hand),
	})
end

-- Position-only shadow drive at full strength. hg.ShadowControl scales its
-- speed by ragdoll.power, which drops to 0.3-0.5 when the body is in pain
-- (i.e. exactly when it is wounded) - the reach was too weak to ever arrive.
local driveParams = {}
local function DriveTo(phys, pos, secs, maxspeed, damp)
	if not IsValid(phys) or not pos then return end
	driveParams.secondstoarrive = secs
	driveParams.pos = pos
	driveParams.angle = phys:GetAngles()
	driveParams.maxangular = 0
	driveParams.maxangulardamp = 0
	driveParams.maxspeed = maxspeed
	driveParams.maxspeeddamp = damp
	driveParams.dampfactor = 0.8
	driveParams.teleportdistance = 0
	phys:Wake()
	phys:ComputeShadowControl(driveParams)
end

-- the elastic / rope / weld of one hand
local function RemoveCons(h)
	if not h then return end
	if IsValid(h.elastic) then h.elastic:Remove() end
	if IsValid(h.rope) then h.rope:Remove() end
	if IsValid(h.weld) then h.weld:Remove() end
	h.elastic, h.rope, h.weld = nil, nil, nil
end

-- Physics object index of a bone (constraints take indexes). Resolved from
-- the bone, never by comparing PhysObj userdata.
local function PhysIndexOfBone(rag, boneName)
	local bone = rag:LookupBone(boneName)
	if not bone or bone < 0 then return end
	local num = rag:TranslateBoneToPhysBone(bone)
	if num and num >= 0 and IsValid(rag:GetPhysicsObjectNum(num)) then return num end
end

-- The finger curl is eased per side, so a side switch or release opens the
-- old hand gradually while the new one closes. A fall-grab owns its fingers,
-- so the easing steps aside for it.
local function FingersTick(rag)
	local now = CurTime()
	local dt = math.Clamp(now - (rag.hgWCFingerLastT or now), 0, 0.1)
	rag.hgWCFingerLastT = now
	local k = 1 - math.exp(-FINGER_EASE * dt)

	local function Ease(side)
		local cur = rag["hgWCFinger" .. side]
		local target = rag["hgWCFingerTarget" .. side] or 0
		if (cur == nil or cur == 0) and target == 0 then return end
		local cons = (side == "L") and rag.ConsLH or rag.ConsRH
		if IsValid(cons) then return end -- the grab owns the fingers
		cur = cur or 0
		cur = cur + (target - cur) * k
		if math.abs(cur - target) < 0.01 then cur = target end
		rag["hgWCFinger" .. side] = cur
		if cur == target and target == 0 then
			rag["hgWCFinger" .. side] = nil
		end
	end

	Ease("L")
	Ease("R")

	-- The finger pose itself is applied client-side (cl_wound_pose.lua) from
	-- this synced value. Server ManipulateBoneAngles would be networked too
	-- and fight the client's flat-hand pose, so the server never poses the
	-- fingers. Quantized to 0.01 so a settled grip does not resend a value
	-- every tick.
	local L = math.Round((rag.hgWCFingerL or 0) * 100) / 100
	local R = math.Round((rag.hgWCFingerR or 0) * 100) / 100
	local v = Vector(L, R, 0)
	local last = rag.hgWoundClutchFingersNW
	if last == nil or v ~= last then
		rag.hgWoundClutchFingersNW = v
		rag:SetNWVector("HG_WoundClutchFingers", v)
	end
end

function hg.ResetWoundClutch(rag)
	if not IsValid(rag) then return end
	-- the dying hand keeps holding until its timer lets go
	if rag.hgWCDeathHoldUntil and CurTime() < rag.hgWCDeathHoldUntil then return end

	local wasActive = rag.hgWoundClutchActive
	rag.hgWoundClutchActive = nil
	if rag.SetNWBool and rag:GetNWBool("HG_WoundClutch", false) then
		rag:SetNWBool("HG_WoundClutch", false)
	end

	-- Release only a chain this module was actually driving. Calling this
	-- every tick (the busy/getup guard does) must not stamp zeroed controls
	-- over an arm that another system now owns.
	local state = rag.hgWC
	rag.hgWC = nil
	if state then
		for _, side in ipairs(ARM_ORDER) do
			if state.hands[side] then
				RemoveCons(state.hands[side])
				ReleaseHandChain(rag, side)
			end
		end
	end

	rag.hgWCFingerTargetL = 0
	rag.hgWCFingerTargetR = 0

	-- A grip that was really active must not stay curled on the client while
	-- the getup animator or a grab owns the body and no FingersTick runs to
	-- ease it open.
	if wasActive then
		rag.hgWCFingerL = 0
		rag.hgWCFingerR = 0
		if rag.SetNWVector and rag.hgWoundClutchFingersNW ~= vecZero then
			rag.hgWoundClutchFingersNW = vecZero
			rag:SetNWVector("HG_WoundClutchFingers", vecZero)
		end
	end

	-- hgWCSeen / hgWCNewWound deliberately survive a reset: a wound made while
	-- the player was busy must still be picked up when they calm down.
end

local function ClearClutchState(rag)
	if not IsValid(rag) then return end
	hg.ResetWoundClutch(rag)
	rag.hgWCFingerL = 0
	rag.hgWCFingerR = 0
	rag.hgWCFingerTargetL = 0
	rag.hgWCFingerTargetR = 0
	rag.hgWoundClutchFingersNW = vecZero
	rag:SetNWVector("HG_WoundClutchFingers", vecZero)
	rag.hgWCSeen = nil
	rag.hgWCNewWound = nil
	rag.hgWCNewWoundAt = nil
end

local function ClampReach(from, to, minLen, maxLen)
	local diff = to - from
	local len = diff:Length()
	if len < 0.001 then return from + vecUp * minLen end
	if len > maxLen then return from + diff * (maxLen / len) end
	if len < minLen then return from + diff * (minLen / len) end
	return to
end

local function SmoothStep(t)
	t = math.Clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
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

-- "L"/"R" when the bone belongs to a leg. Limb wounds are pressed directly
-- even when the wound faces the ground; only torso/head wounds use the
-- "can't reach under the body" chest fallback.
local function LegWoundSide(boneName)
	if not boneName then return end

	local leg = boneName:find("Thigh", 1, true)
		or boneName:find("Calf", 1, true)
		or boneName:find("Foot", 1, true)
	if not leg then return end

	if boneName:find("_L_", 1, true) then return "L" end
	if boneName:find("_R_", 1, true) then return "R" end
end

-- Every valid wound on this ragdoll, newest and most severe first. Normal
-- and arterial wound entries both use
-- {severity, localPos, localAng, boneName/boneIndex, time}.
local function PickWounds(org, rag)
	local list = {}
	if not org then return list end

	local seen = {}
	local function consider(wounds, arterial)
		for i = 1, #(wounds or {}) do
			local w = wounds[i]
			if w and not seen[w] and w[1] and w[1] >= 1 and isvector(w[2]) and w[4] then
				local boneName = isstring(w[4]) and w[4] or rag:GetBoneName(w[4])
				local boneId = boneName and rag:LookupBone(boneName)
				if boneId and boneId >= 0 then
					local bonePos, boneAng = rag:GetBonePosition(boneId)
					if bonePos and boneAng then
						local ok, woundPos = pcall(LocalToWorld, w[2], w[3] or ANGLE_ZERO, bonePos, boneAng)
						if ok and isvector(woundPos) then
							-- Wound positions come from old saves/network copies too.
							-- Keep a corrupt/stale offset from sending the hand into space.
							local dist = woundPos:Distance(bonePos)
							if dist > MAX_WOUND_OFFSET then
								woundPos = bonePos + (woundPos - bonePos) * (MAX_WOUND_OFFSET / dist)
							end

							local outward = woundPos - bonePos
							if outward:LengthSqr() < 0.01 then
								outward = vecUp
							else
								outward:Normalize()
							end

							seen[w] = true
							list[#list + 1] = {
								wound = w,
								boneId = boneId,
								boneName = boneName,
								surface = woundPos,
								press = woundPos + outward * 1.0,
								outward = outward,
								armSide = ArmWoundSide(boneName),
								legSide = LegWoundSide(boneName),
								score = w[1] * (arterial and 100 or 1),
								time = w[5] or 0,
								arterial = arterial and true or false,
							}
						end
					end
				end
			end
		end
	end

	consider(org.arterialwounds, true)
	consider(org.wounds, false)

	-- Prefer the visible stab mark's surface point. ZCity's wound record can
	-- hold vector_origin for melee/manual wounds, which is the bone centre:
	-- the hands then pressed the forearm instead of the actual stab.
	if hg.GetStabDecals then
		local marks = hg.GetStabDecals(rag)
		for _, rec in ipairs(marks or {}) do
			local boneName = rec.bone
			local bone = boneName and rag:LookupBone(boneName)
			if bone and bone >= 0 and isvector(rec.pos) then
				local bonePos, boneAng = rag:GetBonePosition(bone)
				if bonePos and boneAng then
					local surface = LocalToWorld(rec.pos,
						isangle(rec.ang) and rec.ang or ANGLE_ZERO, bonePos, boneAng)
					local outward = surface - bonePos
					if outward:LengthSqr() < 0.01 then outward = vecUp else outward:Normalize() end

					local match
					for _, e in ipairs(list) do
						if e.boneName == boneName and e.surface:DistToSqr(surface) < 8 * 8 then
							match = e
							break
						end
					end

					if match then
						match.surface = surface
						match.press = surface + outward * 1.0
						match.outward = outward
					else
						list[#list + 1] = {
							wound = rec,
							boneId = bone,
							boneName = boneName,
							surface = surface,
							press = surface + outward * 1.0,
							outward = outward,
							armSide = ArmWoundSide(boneName),
							legSide = LegWoundSide(boneName),
							score = 25,
							time = tonumber(rec.time) or 0,
							arterial = false,
						}
					end
				end
			end
		end
	end

	return list
end

local function HandUsable(org, rag, side)
	if side == "L" and (org.larmamputated or (org.larm or 0) >= 1) then return false end
	if side == "R" and (org.rarmamputated or (org.rarm or 0) >= 1) then return false end
	local a = ARM[side]
	return IsValid(Phys(rag, a.upper)) and IsValid(Phys(rag, a.fore)) and IsValid(Phys(rag, a.hand))
end

-- Prefer the hand opposite an arm wound, then the hand closest to the wound.
local function ChooseHandFor(rag, entry, sides)
	local best, bestScore
	for _, side in ipairs(sides) do
		local a = ARM[side]
		local upper = Phys(rag, a.upper)
		if IsValid(upper) then
			local score = -upper:GetPos():Distance(entry.press)
			if entry.armSide then
				if entry.armSide ~= side then
					score = score + 1000
				else
					score = score - 1000
				end
			end
			if not best or score > bestScore then
				best, bestScore = side, score
			end
		end
	end
	return best
end

local function RestBoneLength(rag, boneName, fallback)
	local id = rag:LookupBone(boneName)
	local len = id and rag.BoneLength and rag:BoneLength(id)
	if len and len > 1 and len < 80 then return len end
	return fallback
end

function hg.WoundClutch(rag, ply)
	if not IsValid(rag) or not IsValid(ply) or not ply:IsPlayer() then return end

	-- Ease both hands' fingers toward their goal every tick, so a release or
	-- wound switch never pops the curl flat.
	-- a body that just died keeps its hand on the wound for a moment
	if rag.hgWCDeathHoldUntil and CurTime() < rag.hgWCDeathHoldUntil then return end

	FingersTick(rag)

	local function Skip(reason)
		hg.ResetWoundClutch(rag)
		Debug(ply, "not holding - " .. reason)
	end

	local org = ply.organism
	if not org then return Skip("no organism") end
	if not ply:Alive() then return Skip("dead") end
	if ply.FakeRagdoll ~= rag then return Skip("not this player's fake body") end

	-- No clutching on an instant death: the body gets a short grace period to
	-- fall before the hands are allowed to reach for a wound. A lethal headshot
	-- that ends the player inside the window never clutches at all.
	local born = rag.hgFakeStartTime or (rag.GetCreationTime and rag:GetCreationTime())
	if born and CurTime() - born < CLUTCH_DELAY then
		return Skip("body just fell (grace period)")
	end

	-- A fast fall no longer releases the clutch: the grip loosens with body
	-- speed (see below), so the hand stays with the wound while the body
	-- falls at normal speed and re-tightens on landing.
	local now0 = CurTime()
	local reason = (org.otrub and "unconscious")
		or (org.incapacitated and "incapacitated")
		or (org.alive == false and "organism dead")
		or (rag.StrangleLocked == true and "being strangled")
		or (rag.hgNoControl == true and "no control flag")
		or (IsValid(rag.AnimModule) and "animation module owns the body")
		or (ply:GetNWFloat("InGetup", 0) > now0 and "getting up")
		or (ply:GetNWFloat("WWE_AnimUntil", 0) > now0 and "WWE animation")
		or ((ply.WWE_HoldDownUntil or 0) > now0 and "held down")
		or (ply:GetNWBool("BeingChoked", false) and "being choked")
		or (ply:GetNWBool("zc_fakefists", false) and "fake fists raised")
		or (ply:InVehicle() and "in a vehicle")
		or ((IsValid(rag.ConsLH) or IsValid(rag.ConsRH)
			or IsValid(rag.envConsLH_auto) or IsValid(rag.envConsRH_auto)) and "a hand is grabbing something")

	if not reason then
		for i = 1, #HOLD_BUSY_KEYS do
			if ply:KeyDown(HOLD_BUSY_KEYS[i]) then
				reason = "player is pressing a control key (move/attack/use/duck/sprint/walk/jump/reload)"
				break
			end
		end
	end

	if reason then return Skip(reason) end

	local list = PickWounds(org, rag)
	if #list == 0 then
		return Skip("no bleeding wound on the body (wounds=" .. #(org.wounds or {})
			.. ", arterial=" .. #(org.arterialwounds or {}) .. ")")
	end

	-- Remember which wounds existed, and mark a wound made while holding as
	-- the one a hand must switch to.
	local seen = rag.hgWCSeen
	if not seen then
		seen = {}
		rag.hgWCSeen = seen
	end
	local newestNew, newestNewTime
	for _, e in ipairs(list) do
		if not seen[e.wound] then
			seen[e.wound] = true
			if not newestNewTime or e.time >= newestNewTime then
				newestNew, newestNewTime = e.wound, e.time
			end
		end
	end
	if newestNew then
		rag.hgWCNewWound = newestNew
		rag.hgWCNewWoundAt = CurTime()
	end
	if rag.hgWCNewWound and not rag.hgWCNewWoundAt then
		rag.hgWCNewWoundAt = CurTime()
	end

	-- Newest/strongest first for the free-hand fill.
	local newWound = rag.hgWCNewWound
	table.sort(list, function(a, b)
		local an = a.wound == newWound
		local bn = b.wound == newWound
		if an ~= bn then return an end
		if a.score ~= b.score then return a.score > b.score end
		return a.time > b.time
	end)

	local byWound = {}
	for _, e in ipairs(list) do byWound[e.wound] = e end

	local state = rag.hgWC
	if not state then
		state = { hands = {} }
		rag.hgWC = state
	end

	local usable = {}
	for _, side in ipairs(ARM_ORDER) do
		usable[side] = HandUsable(org, rag, side)
	end

	local assigned = {}
	for _, side in ipairs(ARM_ORDER) do
		local h = state.hands[side]
		if h then
			if not usable[side] or not byWound[h.wound] then
				RemoveCons(h)
				ReleaseHandChain(rag, side)
				state.hands[side] = nil
			else
				assigned[h.wound] = side
			end
		end
	end

	local function Assign(side, entry)
		local h = state.hands[side]
		if not h then
			h = {}
			state.hands[side] = h
		end
		if h.wound ~= entry.wound then
			if h.wound and assigned[h.wound] == side then
				assigned[h.wound] = nil
			end
			RemoveCons(h)
			h.phase = nil
			h.lpos = nil
			h.double = nil
			h.wound = entry.wound
			h.settle = 0
			h.lastT = nil
			h.handSmooth = nil
			h.elbowSmooth = nil
			h.lengths = nil
			h.perp = nil
		end
		assigned[entry.wound] = side
	end

	-- A fresh wound takes a hand. If both are busy, the least important
	-- current wound is released for it (never an arterial one first).
	local newEntry = newWound and byWound[newWound]
	if newWound and not newEntry then
		rag.hgWCNewWound = nil
		rag.hgWCNewWoundAt = nil
		newWound = nil
	end

	if newEntry and not assigned[newEntry.wound] then
		local free = {}
		for _, side in ipairs(ARM_ORDER) do
			if usable[side] and not (state.hands[side] and state.hands[side].wound) then
				free[#free + 1] = side
			end
		end
		local side = ChooseHandFor(rag, newEntry, free)
		if not side then
			local bestSide, bestScore
			for _, s in ipairs(ARM_ORDER) do
				local h = usable[s] and state.hands[s]
				if h and h.wound then
					local cur = byWound[h.wound]
					local score = 0
					if cur and cur.arterial then score = score + 1000 end
					if cur then score = score + cur.score * 0.01 end
					local upper = Phys(rag, ARM[s].upper)
					if IsValid(upper) then
						score = score + upper:GetPos():Distance(newEntry.press) * 0.1
					end
					if not bestSide or score < bestScore then
						bestSide, bestScore = s, score
					end
				end
			end
			side = bestSide
		end
		if side then
			Assign(side, newEntry)
			rag.hgWCNewWound = nil
			rag.hgWCNewWoundAt = nil
		end
	elseif newEntry then
		rag.hgWCNewWound = nil
		rag.hgWCNewWoundAt = nil
	end

	-- Keep two separate wounds held: each hand can only take an unassigned
	-- wound, so both hands never fight over the same spot.
	for _, entry in ipairs(list) do
		if not assigned[entry.wound] then
			local free = {}
			for _, side in ipairs(ARM_ORDER) do
				if usable[side] and not (state.hands[side] and state.hands[side].wound) then
					free[#free + 1] = side
				end
			end
			if #free == 0 then break end
			local side = ChooseHandFor(rag, entry, free)
			if side then Assign(side, entry) end
		end
	end

	-- Artagdoll's double grab: one non-arm wound and a free hand left over ->
	-- 40% of the time both hands press it (decided once per wound).
	local held, heldSide = nil, nil
	local freeSide
	for _, side in ipairs(ARM_ORDER) do
		local h = state.hands[side]
		if h and h.wound then
			if held == nil then held, heldSide = h.wound, side
			elseif held ~= h.wound then held = false end
		elseif usable[side] then
			freeSide = side
		end
	end
	if held and freeSide and byWound[held] and not byWound[held].armSide then
		rag.hgWCDouble = rag.hgWCDouble or setmetatable({}, { __mode = "k" })
		if rag.hgWCDouble[held] == nil then
			rag.hgWCDouble[held] = math.random() < DOUBLE_GRAB
		end
		if rag.hgWCDouble[held] then
			Assign(freeSide, byWound[held])
			state.hands[freeSide].double = true
			assigned[held] = heldSide
		end
	end

	-- Shared torso frame. The ragdoll keeps its entity angles, which stop
	-- matching the body once it topples over, so use the spine's own axes.
	local spine = Phys(rag, 1)
	local spinePos = spine and spine:GetPos() or rag:GetPos()
	local spineAng = spine and spine:GetAngles() or rag:GetAngles()
	local bodyRight = spineAng:Right()
	local headId = rag:LookupBone("ValveBiped.Bip01_Head1")
	local headPos = headId and rag:GetBonePosition(headId)

	local main = rag:GetPhysicsObject()
	local mainVel = IsValid(main) and main:GetVelocity():Length() or 0
	local grip = 1
	if mainVel > LOOSE_GRIP_SPEED then
		grip = math.Clamp(1 - (mainVel - LOOSE_GRIP_SPEED) / LOOSE_GRIP_RANGE, 0.25, 1)
	end

	local anyHeld = false

	for _, side in ipairs(ARM_ORDER) do
		local h = state.hands[side]
		local entry = h and h.wound and byWound[h.wound]
		if not entry then
			rag["hgWCFingerTarget" .. side] = 0
			continue
		end

		local a = ARM[side]
		local upper, fore, hand = Phys(rag, a.upper), Phys(rag, a.fore), Phys(rag, a.hand)
		if not (IsValid(upper) and IsValid(fore) and IsValid(hand)) then
			rag["hgWCFingerTarget" .. side] = 0
			continue
		end

		local now = CurTime()
		local dt = math.Clamp(now - (h.lastT or now), 0, 0.1)
		h.lastT = now
		h.settle = math.min(1, (h.settle or 0) + dt / SETTLE_TIME)
		local settle = SmoothStep(h.settle)

		-- Rest lengths come from the child bone (Forearm = upper arm length,
		-- Hand = forearm length). Measuring the current, possibly stretched
		-- pose instead baked solver noise into every target.
		if not h.lengths then
			local shoulder = upper:GetPos()
			local elbow = fore:GetPos()
			local handPos = hand:GetPos()
			h.lengths = {
				upper = math.Clamp(RestBoneLength(rag, a.foreBone, shoulder:Distance(elbow)), 4, 64),
				fore = math.Clamp(RestBoneLength(rag, a.handBone, elbow:Distance(handPos)), 4, 64),
			}
		end
		local upperLen, foreLen = h.lengths.upper, h.lengths.fore
		local total = upperLen + foreLen
		local minReach = math.abs(upperLen - foreLen) + 0.5
		local maxReach = total - 0.5
		if maxReach < minReach then maxReach = minReach + 0.5 end

		-- Where to press for this wound. A wound facing the floor is pressed
		-- from its raised side (limbs) or from the accessible side of the
		-- chest (torso/head) instead of putting the hand under the body.
		local pressPos = entry.press
		local pressOut = entry.outward
		if entry.armSide or entry.legSide then
			if entry.outward.z < -0.5 then
				local lift = vecUp - entry.outward * vecUp:Dot(entry.outward)
				if lift:LengthSqr() > 0.01 then
					lift:Normalize()
					pressPos = entry.surface + lift * 2
					pressOut = lift
				end
			end
		elseif entry.outward.z < -0.5 then
			local pressDir = spineAng:Forward()
			if pressDir.z < 0 then pressDir = -pressDir end
			local toward = headPos and headPos - spinePos or vecUp
			if toward:LengthSqr() > 1 then toward:Normalize() else toward = vecUp end
			pressPos = spinePos + pressDir * 4 + toward * 6
			pressOut = pressDir
		end

		-- Put the hand on the wound, not the forearm beside it. The old
		-- +0.8 outward / +2 sideways offset left the palm visibly off the
		-- stab and made the elbow look like it was the part doing the press.
		local shoulder = upper:GetPos()
		local desired = pressPos + pressOut * 0.35 + bodyRight * (a.sign * 0.8)
		desired = ClampReach(shoulder, desired, minReach, maxReach)

		-- Only torso/head targets need to be kept off the back side of the
		-- chest. Shifting a limb target forward would move the hand off the
		-- actual wound.
		if not entry.armSide and not entry.legSide then
			local frontDir = Vector(pressOut.x, pressOut.y, 0)
			if frontDir:LengthSqr() < 0.01 then
				frontDir = Vector(spineAng:Forward().x, spineAng:Forward().y, 0)
			end
			if frontDir:LengthSqr() > 0.01 then
				frontDir:Normalize()
				local dot = (desired - spinePos):Dot(frontDir)
				if dot < 4 then
					desired = desired + frontDir * (4 - dot)
					desired = ClampReach(shoulder, desired, minReach, maxReach)
				end
			end
		end

		-- Filter the target. This is what removes the vibration: the arm no
		-- longer chases raw per-tick bone positions. A sub-0.2u deadband
		-- swallows solver noise without making the hand lag visibly.
		local handK = 1 - math.exp(-dt / HAND_SMOOTH)
		if h.handSmooth then
			if (desired - h.handSmooth):LengthSqr() < 0.04 then
				desired = h.handSmooth
			end
			h.handSmooth = LerpVector(handK, h.handSmooth, desired)
		else
			h.handSmooth = desired
		end

		local toHand = h.handSmooth - shoulder
		local reach = math.max(toHand:Length(), 0.01)
		local dir = toHand / reach
		local along = (upperLen * upperLen - foreLen * foreLen + reach * reach) / (2 * reach)
		along = math.Clamp(along, 0, upperLen)

		-- Keep the elbow on its current bend side; a fixed world-space pole
		-- can flip when the body rolls and snap the arm across the chest. The
		-- stored perpendicular adds hysteresis when the arm is almost straight.
		local bendHint = fore:GetPos() - shoulder
		local perp = bendHint - dir * bendHint:Dot(dir)
		if perp:LengthSqr() < 4 and h.perp then
			perp = h.perp - dir * h.perp:Dot(dir)
		end
		if perp:LengthSqr() < 4 then
			perp = bodyRight * a.sign - vecUp * 0.5
			perp = perp - dir * perp:Dot(dir)
		end
		if perp:LengthSqr() < 0.01 then
			perp = dir:Cross(vecUp)
			if perp:LengthSqr() < 0.01 then perp = Vector(1, 0, 0) end
		end
		perp:Normalize()
		h.perp = perp

		local bend = math.sqrt(math.max(upperLen * upperLen - along * along, 0))
		local elbowDesired = shoulder + dir * along + perp * bend

		local elbowK = 1 - math.exp(-dt / ELBOW_SMOOTH)
		if h.elbowSmooth then
			if (elbowDesired - h.elbowSmooth):LengthSqr() < 0.04 then
				elbowDesired = h.elbowSmooth
			end
			h.elbowSmooth = LerpVector(elbowK, h.elbowSmooth, elbowDesired)
		else
			h.elbowSmooth = elbowDesired
		end

		local fingerKey = "hgWCFingerTarget" .. side
		anyHeld = true

		-- The old motor-only press: used when the wound cannot take a weld
		-- (it is on this very arm, or out of reach).
		local function MotorPress()
			DriveTo(upper, shoulder, 0.18, 60 + 60 * grip, 12)
			DriveTo(fore, h.elbowSmooth, 0.20, 80 + 80 * grip, 14)
			DriveTo(hand, h.handSmooth, 0.15, (120 + 220 * grip) * (0.4 + 0.6 * settle), 20)
			rag[fingerKey] = math.Clamp(grip * (0.25 + 0.55 * settle), 0, 0.8)
		end

		-- ===== Artagdoll grab: elastic -> weld =====
		local handNum = PhysIndexOfBone(rag, a.handBone)
		local woundNum = rag:TranslateBoneToPhysBone(entry.boneId)
		local woundPhys = woundNum and woundNum >= 0 and rag:GetPhysicsObjectNum(woundNum)
		if not handNum or not IsValid(woundPhys)
			or woundNum == handNum
			or woundNum == PhysIndexOfBone(rag, a.foreBone)
			or woundNum == PhysIndexOfBone(rag, a.upperBone) then
			-- the wound is on this very arm: no weld, just press it
			if h.phase ~= "motor" then
				Debug(ply, side .. " hand: pressing " .. tostring(entry.boneName) .. " (same arm / no weld)", true)
			end
			RemoveCons(h)
			h.phase = "motor"
			MotorPress()
			continue
		end
		if h.phase == "motor" then h.phase = nil end

		-- body tumbling: the grip tears off, regrab when it settles
		if mainVel > LOOSE_SPEED and h.phase ~= "loose" then
			RemoveCons(h)
			h.phase = "loose"
		end
		if h.phase == "loose" then
			if mainVel < REGRAB_SPEED then
				h.phase = nil
			else
				ReleaseHandChain(rag, side)
				rag[fingerKey] = 0.25
				continue
			end
		end

		if h.phase == nil then
			if (h.retryAt or 0) > now then
				MotorPress()
				continue
			end
			RemoveCons(h)
			h.phase = "reach"
			h.t0 = now
			h.lpos = nil
			Debug(ply, side .. " hand: reaching for " .. tostring(entry.boneName)
				.. (entry.arterial and " (artery)" or ""), true)
		end

		-- where the palm goes: the wound, refined onto the real skin surface
		-- (Artagdoll traces from the damage point into the bone)
		if not h.lpos then
			local target = pressPos + pressOut * 0.35
			if h.double then
				local tan = pressOut:Cross(vecUp)
				if tan:LengthSqr() < 0.01 then tan = bodyRight * 1 end
				tan:Normalize()
				target = target + tan * (a.sign * 3)
			end
			local tr = util.TraceLine({
				start = target + pressOut * 10,
				endpos = target - pressOut * 6,
				filter = function(e) return e == rag end,
				ignoreworld = true,
			})
			if tr.Hit and tr.Entity == rag then target = tr.HitPos + pressOut * 0.6 end
			h.lpos = woundPhys:WorldToLocal(target)
		end
		local goal = woundPhys:LocalToWorld(h.lpos)

		-- a weld the arm cannot reach would fold the body: press instead
		if goal:Distance(shoulder) > total * 1.12 then
			Debug(ply, side .. " hand: wound out of reach, pressing toward it")
			RemoveCons(h)
			h.phase = nil
			h.retryAt = now + 1
			MotorPress()
			continue
		end

		local palm = hand:LocalToWorld(HAND_OFFSET)

		if h.phase == "reach" then
			if not IsValid(h.elastic) then
				local c, rope = constraint.Elastic(rag, rag, woundNum, handNum, h.lpos, HAND_OFFSET,
					GRAB_FORCE * (0.4 + 0.6 * grip), GRAB_DAMP, 0, "", 0, false)
				h.elastic, h.rope = c, rope
				if IsValid(c) then c:Fire("SetSpringLength", 0, 0) end
			end
			-- soft IK assist: the elastic does the pulling, this keeps the
			-- elbow bending the right way while it does
			DriveTo(upper, shoulder, 0.2, 60 + 40 * grip, 12)
			DriveTo(fore, h.elbowSmooth, 0.2, 90 + 60 * grip, 14)
			DriveTo(hand, goal, 0.12, 200 + 200 * grip, 30)
			rag[fingerKey] = 0.35

			local d = palm:Distance(goal)
			local el = now - h.t0
			if (el >= WELD_AFTER and d < WELD_DIST) or (el > 1.2 and d < 9) then
				woundPhys:Wake()
				hand:Wake()
				local w = constraint.Weld(rag, rag, woundNum, handNum, 0, false, false)
				-- Weld refuses when one already joins these bones (a leftover):
				-- take that one over instead of reaching forever
				if not IsValid(w) then
					w = constraint.Find(rag, rag, "Weld", woundNum, handNum)
						or constraint.Find(rag, rag, "Weld", handNum, woundNum)
				end
				if IsValid(w) then
					if IsValid(h.elastic) then h.elastic:Remove() end
					if IsValid(h.rope) then h.rope:Remove() end
					h.elastic, h.rope = nil, nil
					h.weld = w
					h.phase = "hold"
					h.nextCheck = now + math.Rand(CHECK_EVERY[1], CHECK_EVERY[2])
					Debug(ply, side .. " hand: holding " .. tostring(entry.boneName), true)
				else
					Debug(ply, side .. " hand: weld could not be created")
				end
			elseif el > GIVE_UP_AFTER then
				Debug(ply, string.format("%s hand: gave up reaching (palm %.1f from wound), retrying", side, d), true)
				RemoveCons(h)
				h.phase = nil
				h.retryAt = now + 0.8
			end
		elseif h.phase == "hold" then
			if not IsValid(h.weld) then
				h.phase = nil -- the weld broke: reach again
			else
				-- the arm hangs limp off the weld; zero-force controls also
				-- override the normal arm pose written earlier this tick
				ReleaseHandChain(rag, side)
				local squeeze = entry.arterial and 0.95 or 0.7
				rag[fingerKey] = squeeze + 0.06 * math.sin(now * 2.3 + a.sign)
				if now >= h.nextCheck then
					if math.random() < CHECK_CHANCE then
						RemoveCons(h)
						h.phase = "check"
						h.checkUntil = now + math.Rand(CHECK_TIME[1], CHECK_TIME[2])
					else
						h.nextCheck = now + math.Rand(CHECK_EVERY[1], CHECK_EVERY[2])
					end
				end
			end
		elseif h.phase == "check" then
			-- lift the hand off the wound a little, toward the eyes
			local look = goal + pressOut * 7
			if headPos then
				local toHead = headPos - goal
				if toHead:LengthSqr() > 1 then look = look + toHead:GetNormalized() * 3 end
			end
			DriveTo(upper, shoulder, 0.2, 60, 12)
			DriveTo(hand, look, 0.2, 140, 20)
			rag[fingerKey] = 0.3
			if now >= h.checkUntil then h.phase = nil end
		end
	end

	if (ply.hgWCStatusT or 0) < CurTime() then
		ply.hgWCStatusT = CurTime() + 3
		local hL, hR = state.hands.L, state.hands.R
		Debug(ply, string.format("status: %d wound(s), L=%s R=%s, body speed %.0f, power %.2f",
			#list, hL and tostring(hL.phase) or "-", hR and tostring(hR.phase) or "-",
			mainVel, rag.power or 1), true)
	end

	if not anyHeld then
		hg.ResetWoundClutch(rag)
		return
	end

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
hook.Add("PlayerDeath", "HG_WoundClutchReset", function(ply)
	if not IsValid(ply) then return end
	local rag = ply.FakeRagdoll

	-- Dying while a hand is welded on the wound: it stays there for a moment,
	-- then the grip goes slack and the hand slides off (Artagdoll keeps the
	-- grab until the body dies; this lets the death read).
	local holding = false
	if IsValid(rag) and rag.hgWC then
		for _, h in pairs(rag.hgWC.hands) do
			if IsValid(h.weld) then holding = true break end
		end
	end
	if holding then
		local hold = math.Rand(0.8, 2.5)
		rag.hgWCDeathHoldUntil = CurTime() + hold
		timer.Simple(hold, function()
			if not IsValid(rag) then return end
			rag.hgWCDeathHoldUntil = nil
			ClearClutchState(rag)
		end)
		local death = ply:GetNWEntity("RagdollDeath")
		if IsValid(death) and death ~= rag then ClearClutchState(death) end
		return
	end

	ClearClutchState(rag)
	ClearClutchState(ply:GetNWEntity("RagdollDeath"))
end)

-- clean up the grab constraints with the body
hook.Add("EntityRemoved", "HG_WoundClutchCons", function(ent)
	local state = ent.hgWC
	if not state then return end
	for _, h in pairs(state.hands) do RemoveCons(h) end
end)

hook.Add("Fake Up", "HG_WoundClutchReset", function(ply, rag)
	ClearClutchState(rag or (IsValid(ply) and ply.FakeRagdoll))
end)
