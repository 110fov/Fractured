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

-- Lines are buffered and written once a second in one append. Writing (and
-- stat-ing) the file for every line hit the disk on the game thread several
-- times per shot, which stuttered the server with many bots.
local logBuf, logSize = {}, nil
local function FlushLog()
	if #logBuf == 0 then return end
	local chunk = table.concat(logBuf)
	logBuf = {}
	if logSize == nil then logSize = file.Size(LOG_FILE, "DATA") or 0 end
	if logSize + #chunk > LOG_MAX then
		file.Write(LOG_FILE, "[log restarted: size cap]\n")
		logSize = 26
	end
	file.Append(LOG_FILE, chunk)
	logSize = logSize + #chunk
end
timer.Create("HG_WoundClutchLogFlush", 1, 0, FlushLog)
hook.Add("ShutDown", "HG_WoundClutchLogFlush", FlushLog)

local function LogLine(line)
	if not cvLog:GetBool() then return end
	logBuf[#logBuf + 1] = os.date("%H:%M:%S") .. string.format(" %.2f ", CurTime()) .. line .. "\n"
	if #logBuf >= 300 then FlushLog() end
end
hg.WoundClutchLog = LogLine

function hg.WoundClutchDebug(ply, msg, force)
	if not IsValid(ply) then return end
	ply.hgWCLastMsg, ply.hgWCLastMsgT = msg, CurTime() -- for hg_woundclutch_status
	if not cvDebug:GetBool() and not cvLog:GetBool() then return end
	local now = CurTime()
	-- (messages carry numbers: empty the throttle table now and then so it
	-- doesn't grow for the whole session)
	if not ply.hgWCDebugT or (ply.hgWCDebugReset or 0) < now then
		ply.hgWCDebugT = {}
		ply.hgWCDebugReset = now + 30
	end
	if not force and ply.hgWCDebugLast == msg and (ply.hgWCDebugT[msg] or 0) > now then return end
	ply.hgWCDebugT[msg] = now + 2
	ply.hgWCDebugLast = msg
	local line = string.format("[woundclutch] %s: %s", ply:Nick(), msg)
	if cvDebug:GetBool() then print(line) end
	LogLine(line)
end
local Debug = hg.WoundClutchDebug

LogLine("[woundclutch] module loaded, version " .. hg.WoundClutchVersion)

-- the code that ragdolled them (file:line, newest first), skipping the hook
-- dispatch layers, so an unexpected instant knockdown names its source
local function CallerTrace()
	local out = {}
	for lvl = 3, 20 do
		local info = debug.getinfo(lvl, "Sl")
		if not info then break end
		local src = info.short_src or "?"
		if src ~= "[C]" and not src:find("hook.lua", 1, true) and not src:find("hookguard", 1, true) then
			out[#out + 1] = (src:match("([^/\\]+)$") or src) .. ":" .. tostring(info.currentline or 0)
			if #out >= 5 then break end
		end
	end
	return table.concat(out, " <- ")
end

-- who gets ragdolled, by what, and whether the fake control loop is alive
hook.Add("Fake", "HG_WoundClutchLog", function(ply, rag)
	if not IsValid(ply) then return end
	local o = ply.organism
	LogLine(string.format("[event] %s ragdolled, in fake table=%s, wounds=%d arterial=%d, by: %s",
		ply:Nick(), tostring(hg.ragdollFake and hg.ragdollFake[ply] == rag),
		#(o and o.wounds or {}), #(o and o.arterialwounds or {}), CallerTrace()))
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
local CHECK_EVERY = { 9, 16 }      -- (was 5-11 at 40%: the hands kept lifting)
local CHECK_CHANCE = 0.2
local CHECK_TIME = { 0.5, 0.9 }

-- Seconds a fresh body must exist before hands may reach for a wound.
local CLUTCH_DELAY = 0.8
-- how often a body that is not holding a wound checks again
local IDLE_RECHECK = 0.2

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
-- corrupt local wound offsets are clamped here. 48 let a bad offset put the
-- target well outside the body: the hand reached into thin air, gave up and
-- reached again (part of the "dancing"). A body is never thicker than this.
local MAX_WOUND_OFFSET = 14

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

local function PhysLookup(rag, logical)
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

-- A ragdoll's physics objects never change, so each lookup (bone name ->
-- phys object: 4-5 engine calls) is done once per body, not ~20x per tick.
local function Phys(rag, logical)
	local cache = rag.hgWCPhys
	if not cache then cache = {} rag.hgWCPhys = cache end
	local c = cache[logical]
	if c and IsValid(c) then return c end
	if c == false then return nil end
	c = PhysLookup(rag, logical)
	cache[logical] = c or false
	return c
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
	local cache = rag.hgWCPIdx
	if not cache then cache = {} rag.hgWCPIdx = cache end
	local c = cache[boneName]
	if c ~= nil then return c or nil end
	local bone = rag:LookupBone(boneName)
	local num = bone and bone >= 0 and rag:TranslateBoneToPhysBone(bone)
	if not (num and num >= 0 and IsValid(rag:GetPhysicsObjectNum(num))) then num = nil end
	cache[boneName] = num or false
	return num
end

--\\ A shin or foot wound is far beyond arm's reach on a body lying flat, so
-- the hands used to flail at it forever. A real person draws the hurt leg
-- up: the knee is pulled toward the chest (the shin and foot follow on the
-- joints) until the wound comes into reach. strength 0..1.
local CURL_TIME = 2.5   -- seconds of drawing the leg up before giving up
local function CurlLeg(rag, legSide, boneName, shoulder, strength, front)
	local thighNum = PhysIndexOfBone(rag, "ValveBiped.Bip01_" .. legSide .. "_Thigh")
	local calfNum = PhysIndexOfBone(rag, "ValveBiped.Bip01_" .. legSide .. "_Calf")
	if not thighNum or not calfNum then return false end
	local thigh, calf = rag:GetPhysicsObjectNum(thighNum), rag:GetPhysicsObjectNum(calfNum)
	if not IsValid(thigh) or not IsValid(calf) then return false end

	local hip, knee = thigh:GetPos(), calf:GetPos()
	local thighLen = math.Clamp(hip:Distance(knee), 8, 30)
	local up = shoulder - hip
	if up:LengthSqr() < 1 then return false end
	up:Normalize()

	-- remembered so the leg is let go again once nothing drives it (a shadow
	-- control would otherwise keep the knee hanging in the air)
	rag.hgWCCurled = rag.hgWCCurled or {}
	rag.hgWCCurled["leg" .. legSide] = {
		t = CurTime(),
		bones = { "ValveBiped.Bip01_" .. legSide .. "_Calf", "ValveBiped.Bip01_" .. legSide .. "_Foot" },
	}

	-- knee up and toward the chest, the way you hug a hurt shin. The knee is
	-- raised out in FRONT of the body: aiming it straight along the spine put
	-- it inside the belly, and the collision threw the whole ragdoll about.
	-- Speeds are kept gentle for the same reason.
	local kneeGoal = hip + up * thighLen * 0.9
	if front then kneeGoal = hip + up * thighLen * 0.45 + front * thighLen * 0.75 end
	DriveTo(calf, kneeGoal, 0.45, 45 + 65 * strength, 10)

	-- a foot wound also brings the foot in, tucked near the hip
	if boneName and boneName:find("Foot", 1, true) then
		local footNum = PhysIndexOfBone(rag, "ValveBiped.Bip01_" .. legSide .. "_Foot")
		local foot = footNum and rag:GetPhysicsObjectNum(footNum)
		if IsValid(foot) then
			local footGoal = hip + up * thighLen * 0.45
			if front then footGoal = hip + up * thighLen * 0.1 + front * thighLen * 0.4 end
			DriveTo(foot, footGoal, 0.5, 35 + 50 * strength, 8)
		end
	end
	return true
end

--\\ An arm wound is held by the OTHER hand, but a forearm lying out at the
-- side is beyond its reach. Like a real person, bring the hurt arm in: its
-- hand is drawn onto the front of the chest (the elbow folds on the joint),
-- which puts the forearm and upper arm in front of the good hand.
local function CurlArm(rag, armSide, chestPoint, strength)
	local a = ARM[armSide]
	if not a then return false end
	local fore, hand = Phys(rag, a.fore), Phys(rag, a.hand)
	local upper = Phys(rag, a.upper)
	if not IsValid(fore) or not IsValid(hand) or not IsValid(upper) then return false end

	rag.hgWCCurled = rag.hgWCCurled or {}
	rag.hgWCCurled["arm" .. armSide] = { t = CurTime(), bones = { a.foreBone, a.handBone } }

	-- hand onto the chest, elbow halfway there so the arm folds, not swings
	DriveTo(hand, chestPoint, 0.4, 45 + 55 * strength, 10)
	DriveTo(fore, LerpVector(0.5, upper:GetPos(), chestPoint), 0.45, 30 + 30 * strength, 8)
	return true
end

-- let go of curled limbs; onlyStale: just the ones not driven this tick
local function ReleaseCurledLegs(rag, onlyStale)
	local curled = rag.hgWCCurled
	if not curled then return end
	local now = CurTime()
	for key, c in pairs(curled) do
		if not onlyStale or c.t ~= now then
			curled[key] = nil
			local chain = {}
			for _, boneName in ipairs(c.bones) do
				local num = PhysIndexOfBone(rag, boneName)
				if num then chain[#chain + 1] = rag:GetPhysicsObjectNum(num) end
			end
			ReleaseChain(chain)
		end
	end
	if next(curled) == nil then rag.hgWCCurled = nil end
end

-- The finger curl is eased per side, so a side switch or release opens the
-- old hand gradually while the new one closes. A fall-grab owns its fingers,
-- so the easing steps aside for it.
local function FingersTick(rag)
	local now = CurTime()
	-- fast path: open hands with nothing to ease (almost every body, every tick)
	if (rag.hgWCFingerL or 0) == 0 and (rag.hgWCFingerR or 0) == 0
		and (rag.hgWCFingerTargetL or 0) == 0 and (rag.hgWCFingerTargetR or 0) == 0 then
		local last = rag.hgWoundClutchFingersNW
		if last == nil or (last[1] == 0 and last[2] == 0) then
			rag.hgWCFingerLastT = now
			return
		end
	end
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
	local last = rag.hgWoundClutchFingersNW
	-- (a Vector holds 32-bit floats: compare with a tolerance, not ==)
	if last == nil or math.abs(last[1] - L) > 0.001 or math.abs(last[2] - R) > 0.001 then
		local v = Vector(L, R, 0)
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
	ReleaseCurledLegs(rag)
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

--\\ A short stun (ZCity's pain stun hits every ~6s at high pain) used to
-- reset the whole clutch, so the hands let go and had to reach again each
-- time. A pause keeps the grip: welds/elastics and the hand assignments stay,
-- only the motors are let go so nothing is pinned while the body is stunned.
function hg.PauseWoundClutch(rag)
	if not IsValid(rag) then return end
	local state = rag.hgWC
	if not state then return end
	for _, side in ipairs(ARM_ORDER) do
		if state.hands[side] then ReleaseHandChain(rag, side) end
	end
	ReleaseCurledLegs(rag)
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

--\\ Body safety. A hand welded to its own body closes a loop in the
-- ragdoll's joints; a bullet or kick impulse into that loop can make the
-- physics solver explode and fling the body out of the world (it "vanished"
-- when shot on the ground). The grip now lets go on every hit (and grabs
-- again a moment later), and a guard calms any body whose limbs fly apart.
local function BreakGrip(rag, regrabIn)
	local state = rag.hgWC
	if state then
		local now = CurTime()
		for side, h in pairs(state.hands) do
			if IsValid(h.weld) or IsValid(h.elastic) or IsValid(h.rope) then
				RemoveCons(h)
				ReleaseHandChain(rag, side)
				h.phase = nil
				h.retryAt = now + (regrabIn or 0.6)
				-- knocked off: the arm goes slack until it grabs again (it
				-- used to press toward the wound at full speed meanwhile)
				h.resting = true
			end
		end
	end
	ReleaseCurledLegs(rag)
end

-- limbs moving wildly relative to the body are slowed to a sane speed; the
-- body as a whole keeps its own motion (a real fall is untouched)
local LIMB_CALM = 500
local function CalmBody(rag)
	local main = rag:GetPhysicsObject()
	if not IsValid(main) then return end
	local mv = main:GetVelocity()
	if mv ~= mv or mv:LengthSqr() > 4000 * 4000 then mv = Vector(0, 0, 0) main:SetVelocity(mv) end
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local p = rag:GetPhysicsObjectNum(i)
		if IsValid(p) then
			local rv = p:GetVelocity() - mv
			local l = rv:Length()
			if l ~= l then
				p:SetVelocity(mv)
			elseif l > LIMB_CALM then
				p:SetVelocity(mv + rv * (LIMB_CALM / l))
			end
			local av = p:GetAngleVelocity()
			if av:LengthSqr() > 1500 * 1500 then p:AddAngleVelocity(-av * 0.8) end
		end
	end
end

-- 0 fine, otherwise how badly the body is flying apart
local function BodyBlowingUp(rag)
	local main = rag:GetPhysicsObject()
	if not IsValid(main) then return false end
	local mp, mv = main:GetPos(), main:GetVelocity()
	if mp ~= mp or mv ~= mv then return true end
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local p = rag:GetPhysicsObjectNum(i)
		if IsValid(p) and p ~= main then
			local pos = p:GetPos()
			if pos ~= pos then return true end
			if pos:DistToSqr(mp) > 150 * 150 then return true end            -- torn apart
			if (p:GetVelocity() - mv):LengthSqr() > 2500 * 2500 then return true end -- flung
		end
	end
	return false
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

-- true while this hand has marked this wound as out of its reach
local function Unreachable(rag, wound, side)
	local m = rag.hgWCUnreach and rag.hgWCUnreach[wound]
	return m ~= nil and (m[side] or 0) > CurTime()
end

-- Prefer the hand opposite an arm wound, then the hand closest to the wound.
local function ChooseHandFor(rag, entry, sides)
	local best, bestScore
	for _, side in ipairs(sides) do
		local a = ARM[side]
		local upper = Phys(rag, a.upper)
		-- (a hand that just found this wound out of reach takes another one)
		if IsValid(upper) and entry.armSide ~= side and not Unreachable(rag, entry.wound, side) then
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

	-- A body that is not holding anything (unconscious, no wound, busy...)
	-- re-checks a few times a second instead of redoing every check each tick.
	if (rag.hgWCIdleUntil or 0) > CurTime() then return end

	local function Skip(reason)
		rag.hgWCIdleUntil = CurTime() + IDLE_RECHECK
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
	local reason = (ply.ZC_Neck and "neck cut owns the hands")
		or (org.otrub and "unconscious")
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
			-- (a hand can't press a wound on its own arm: drop such a stale pick)
			if not usable[side] or not byWound[h.wound] or byWound[h.wound].armSide == side then
				RemoveCons(h)
				ReleaseHandChain(rag, side)
				state.hands[side] = nil
			else
				assigned[h.wound] = side
			end
		end
	end

	local function Assign(side, entry)
		-- never the hand on the wounded arm itself: the other hand holds it,
		-- and the hurt arm is drawn in to meet it (CurlArm)
		if entry.armSide == side then return end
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
			h.alt = nil
			h.resting = nil
			h.gaveUp = nil
			h.since = CurTime()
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
				local cur = h and h.wound and byWound[h.wound]
				-- a hand stays on its wound for a while: every new bullet used
				-- to pull a hand across the body, so under fire both hands
				-- hopped from wound to wound like a dance. Only a fresh
				-- arterial bleed takes a hand off an ordinary wound at once.
				local settled = h and (CurTime() - (h.since or 0)) >= 4
				local urgent = newEntry.arterial and not (cur and cur.arterial)
				if h and h.wound and newEntry.armSide ~= s and (settled or urgent)
				and not Unreachable(rag, newEntry.wound, s) then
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
		end
		-- (no hand free to switch: it simply joins the list of wounds)
		rag.hgWCNewWound = nil
		rag.hgWCNewWoundAt = nil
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
	if held and freeSide and byWound[held] and not byWound[held].armSide
		and not Unreachable(rag, held, freeSide) then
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

	-- front of the chest, from the shoulders and head (works however the
	-- body lies): where a hurt arm is drawn in to be held by the other hand
	local chestPoint, chestFront
	do
		local uL, uR = Phys(rag, ARM.L.upper), Phys(rag, ARM.R.upper)
		if IsValid(uL) and IsValid(uR) and headPos then
			local up = headPos - spinePos
			local front = (uL:GetPos() - uR:GetPos()):Cross(up)
			if front:LengthSqr() > 0.01 and up:LengthSqr() > 0.01 then
				front:Normalize()
				up:Normalize()
				chestPoint = spinePos + front * 7 + up * 3
				chestFront = front
			end
		end
	end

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
			DriveTo(hand, h.handSmooth, 0.18, (90 + 130 * grip) * (0.4 + 0.6 * settle), 18)
			rag[fingerKey] = math.Clamp(grip * (0.25 + 0.55 * settle), 0, 0.8)
		end

		-- ===== Artagdoll grab: elastic -> weld =====
		local handNum = PhysIndexOfBone(rag, a.handBone)
		local woundNum = rag:TranslateBoneToPhysBone(entry.boneId)
		-- an unreachable limb wound is held higher up the same limb instead
		-- (thigh above a shin wound, upper arm above a forearm wound)
		local alt = h.alt and h.alt.wound == entry.wound and h.alt or nil
		if alt then woundNum = alt.num end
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
				if h.resting then
					ReleaseHandChain(rag, side)
					rag[fingerKey] = 0.3
				else
					MotorPress()
				end
				continue
			end
			h.resting = nil
			RemoveCons(h)
			h.phase = "reach"
			h.t0 = now
			h.lpos = nil
			Debug(ply, side .. " hand: reaching for " .. tostring(entry.boneName)
				.. (entry.arterial and " (artery)" or ""), true)
		end

		-- where the palm goes: the wound, refined onto the real skin surface
		-- (Artagdoll traces from the damage point into the bone)
		if not h.lpos and alt then
			h.lpos = alt.lpos
		elseif not h.lpos then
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

		-- Limbs are no longer pulled in to meet the hand (drawing the leg up /
		-- the arm to the chest): motors on the legs and the hurt arm made the
		-- whole body kick and dance. An unreachable limb wound is held higher
		-- up the same limb instead (the out-of-reach branch below).
		local curling = false

		-- a weld the arm cannot reach would fold the body: press instead
		if goal:Distance(shoulder) > total * 1.12 then
			RemoveCons(h)
			if curling then
				-- the leg is coming up to the hands: keep reaching for it
				h.curlT0 = h.curlT0 or now
				if now - h.curlT0 < CURL_TIME then
					if h.phase ~= "curl" then
						Debug(ply, side .. " hand: drawing the hurt " .. (entry.legSide and "leg" or "arm")
						.. " in to reach " .. tostring(entry.boneName), true)
					end
					h.phase = "curl"
					MotorPress()
					continue
				end
				h.curlFails = (h.curlFails or 0) + 1
			end
			h.phase = nil
			h.curlT0 = nil
			-- still out of reach: hold the limb higher up, where the hand gets to
			-- (it used to retry the wound every 3s forever, jerking the arm)
			local limbSide = entry.legSide or entry.armSide
			if not alt and limbSide then
				local isLeg = entry.legSide ~= nil
				local nearNum = PhysIndexOfBone(rag, "ValveBiped.Bip01_" .. limbSide .. (isLeg and "_Thigh" or "_UpperArm"))
				local farNum = PhysIndexOfBone(rag, "ValveBiped.Bip01_" .. limbSide .. (isLeg and "_Calf" or "_Forearm"))
				local nearPhys = nearNum and rag:GetPhysicsObjectNum(nearNum)
				local farPhys = farNum and rag:GetPhysicsObjectNum(farNum)
				if IsValid(nearPhys) and IsValid(farPhys) then
					local np, fp = nearPhys:GetPos(), farPhys:GetPos()
					local lift = (chestFront or vecUp) * (isLeg and 3 or 2)
					for f = 0.8, 0.15, -0.13 do
						local pt = LerpVector(f, np, fp) + lift
						if pt:Distance(shoulder) <= total * 1.02 then
							h.alt = { wound = entry.wound, num = nearNum, lpos = nearPhys:WorldToLocal(pt) }
							h.lpos = nil
							h.retryAt = 0
							h.resting = nil
							Debug(ply, side .. " hand: " .. tostring(entry.boneName)
								.. " out of reach, holding the " .. (isLeg and "thigh" or "upper arm") .. " above it", true)
							break
						end
					end
					if h.alt and h.alt.wound == entry.wound then
						ReleaseHandChain(rag, side)
						continue
					end
				end
			end
			-- nothing reachable: this hand lets that wound go (for 10s) and is
			-- free to hold another one; with none it just rests
			Debug(ply, side .. " hand: wound out of reach, letting it go")
			rag.hgWCUnreach = rag.hgWCUnreach or setmetatable({}, { __mode = "k" })
			local marks = rag.hgWCUnreach[entry.wound] or {}
			rag.hgWCUnreach[entry.wound] = marks
			marks[side] = now + 10
			RemoveCons(h)
			ReleaseHandChain(rag, side)
			state.hands[side] = nil
			rag[fingerKey] = 0.3
			continue
		end
		h.curlT0 = nil
		if h.phase == "curl" then
			-- the wound came into reach: start the real reach from here
			h.phase = "reach"
			h.t0 = now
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
			-- (eased over the first 0.3s: going from slack to full speed in one
			-- tick snapped the arm, which read as flailing)
			local ease = math.Clamp((now - h.t0) / 0.3, 0.3, 1)
			DriveTo(upper, shoulder, 0.2, (50 + 30 * grip) * ease, 12)
			DriveTo(fore, h.elbowSmooth, 0.22, (70 + 50 * grip) * ease, 14)
			DriveTo(hand, goal, 0.16, (140 + 120 * grip) * ease, 24)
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
					h.gaveUp = nil
					h.nextCheck = now + math.Rand(CHECK_EVERY[1], CHECK_EVERY[2])
					Debug(ply, side .. " hand: holding " .. tostring(entry.boneName), true)
				else
					Debug(ply, side .. " hand: weld could not be created")
				end
			elseif el > GIVE_UP_AFTER then
				RemoveCons(h)
				h.phase = nil
				h.gaveUp = (h.gaveUp or 0) + 1
				if h.gaveUp >= 2 then
					-- twice short of it: this hand leaves that wound for 10s
					Debug(ply, string.format("%s hand: can't get onto the wound (palm %.1f from it), letting it go", side, d), true)
					rag.hgWCUnreach = rag.hgWCUnreach or setmetatable({}, { __mode = "k" })
					local marks = rag.hgWCUnreach[entry.wound] or {}
					rag.hgWCUnreach[entry.wound] = marks
					marks[side] = now + 10
					ReleaseHandChain(rag, side)
					state.hands[side] = nil
					rag[fingerKey] = 0.3
					continue
				end
				Debug(ply, string.format("%s hand: gave up reaching (palm %.1f from wound), retrying", side, d), true)
				h.retryAt = now + 0.8
				h.resting = true -- the arm drops for a moment, no full-speed press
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

	-- a leg that was curled for a hand that let go / moved on is let go
	ReleaseCurledLegs(rag, true)

	if (ply.hgWCStatusT or 0) < CurTime() then
		ply.hgWCStatusT = CurTime() + 3
		local hL, hR = state.hands.L, state.hands.R
		Debug(ply, string.format("status: %d wound(s), L=%s R=%s, body speed %.0f, power %.2f",
			#list, hL and tostring(hL.phase) or "-", hR and tostring(hR.phase) or "-",
			mainVel, rag.power or 1), true)
	end

	if not anyHeld then
		rag.hgWCIdleUntil = CurTime() + IDLE_RECHECK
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

-- A hit knocks the hand off the wound before the impulse reaches a body
-- that is welded to itself (see BreakGrip); it grabs again a moment later.
hook.Add("EntityTakeDamage", "HG_WoundClutchHitRelease", function(ent, dmg)
	if not (ent.hgWC or ent.hgWCDeathHoldUntil or ent.hgWCCurled) then return end
	if not ent:IsRagdoll() then return end
	if dmg:GetDamage() < 1 and dmg:GetDamageForce():LengthSqr() < 100 then return end
	if ent.hgWCDeathHoldUntil then
		-- a corpse still holding its wound just lets go
		ent.hgWCDeathHoldUntil = nil
		ClearClutchState(ent)
		return
	end
	BreakGrip(ent, 0.6)
	ent.hgWCIdleUntil = nil -- pick the (new) wound up again right away
end)

-- Every 0.1s: live fake bodies and fresh corpses whose limbs are flying apart
-- are calmed before the physics can throw them out of the map.
local guardFresh = setmetatable({}, { __mode = "k" }) -- [corpse] = watch until
hook.Add("PlayerDeath", "HG_WoundClutchGuard", function(ply)
	timer.Simple(0, function()
		if not IsValid(ply) then return end
		local corpse = ply:GetNWEntity("RagdollDeath")
		if IsValid(corpse) then guardFresh[corpse] = CurTime() + 6 end
	end)
end)

local function GuardBody(rag)
	if not BodyBlowingUp(rag) then return end
	BreakGrip(rag, 1.5)
	if rag.hgWCDeathHoldUntil then rag.hgWCDeathHoldUntil = nil ClearClutchState(rag) end
	CalmBody(rag)
	if (rag.hgWCGuardLogT or 0) < CurTime() then
		rag.hgWCGuardLogT = CurTime() + 2
		local owner = hg.RagdollOwner and hg.RagdollOwner(rag)
		LogLine("[guard] calmed a body flying apart" .. (IsValid(owner) and owner.Nick and (" (" .. owner:Nick() .. ")") or ""))
	end
end

timer.Create("HG_WoundClutchGuard", 0.1, 0, function()
	for _, rag in pairs(hg.ragdollFake or {}) do
		if IsValid(rag) then GuardBody(rag) end
	end
	local now = CurTime()
	for corpse, untilT in pairs(guardFresh) do
		if not IsValid(corpse) or now > untilT then
			guardFresh[corpse] = nil
		else
			GuardBody(corpse)
		end
	end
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
