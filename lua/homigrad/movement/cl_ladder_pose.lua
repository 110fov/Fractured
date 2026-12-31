-- The whole body on a ladder (which way the ladder is: sh_ladder_anims.lua).
--   climbing   a hand and the other foot go up together, the other two after them. What has
--     hold of a rung stays on that rung while the body goes past it; the hips swing over the
--     foot that stands, the shoulder goes up behind the hand that reaches. Down is the same
--     backwards. Stopping, a hand or foot that was on its way takes the nearest rung
--   looking away   first the head, then the shoulders. Past that the hand of that side lets
--     go, and the body opens out from the ladder like a door, hung on the other arm and
--     standing on the foot under it, so that all the way behind can be seen. Moving off again
--     like that, the free hand comes back to climb and they look over the shoulder
--   something in the right hand: it stays there, the left one climbs alone. Aiming and
--     reloading take both
-- How far up the climb is comes from the height alone, so everybody sees the same.
-- hg.LadderBody is called from hg.MoveBody, hg.LadderArms from hg.MoveArms (cl_move_pose.lua).
-- MoveBody can run twice a frame: everything is set, nothing is added up.

hg = hg or {}
local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local sin, cos, abs, clamp, exp, max, min, floor, pi = math.sin, math.cos, math.abs, math.Clamp, math.exp, math.max, math.min, math.floor, math.pi
local cvOn = CreateClientConVar("hg_ladder_pose", "1", true, false, "The whole body climbs ladders (0 = only the old animation)", 0, 1)

local HOLD = 0.55 -- how much of a round a hand or foot has hold of its rung
-- where in the round each one starts, and how high above the soles it takes hold
local LIMBS = {
	haR = { ph = 0, top = 67 }, haL = { ph = 0.5, top = 67 },
	ftL = { ph = 0.05, top = 25 }, ftR = { ph = 0.55, top = 25 },
}

local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function Near(x, want, rate, dt) return x + (want - x) * (1 - exp(-rate * dt)) end
local function Own(ply) return ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes() end
local function Bare(wep) return not IsValid(wep) or wep.GetFists ~= nil or wep:GetClass() == "weapon_hg_coolhands" end

-- how far in front of them the rungs are
local see = { mins = Vector(-3, -3, -3), maxs = Vector(3, 3, 3), mask = bit.bor(MASK_PLAYERSOLID, CONTENTS_LADDER) }
local function Reach(ply, f)
	see.start = ply:GetPos() + UP * 44
	see.endpos = see.start + f * 34
	see.filter = ply
	local tr = util.TraceHull(see)
	return tr.Hit and not tr.StartSolid and clamp(tr.HitPos:Distance(see.start) + 4, 13, 23) or 18
end

local function Think(ply, wep)
	local st = ply.hgLadder
	local climbing = cvOn:GetBool() and hg.LadderClimbing and hg.LadderClimbing(ply) and ply:GetNW2Float("hg_LadderYaw", 1000) < 999
	if not st and not climbing then return end
	local now, frame = CurTime(), FrameNumber()
	if st and (now - st.at > 0.5 or now < st.at) then st = nil end
	if not st then
		if not climbing then ply.hgLadder = nil return end
		st = { at = now, w = 0, turn = 0, spin = 0, open = 0, rest = 1, mv = 0, gun = 0, L = 0, R = 0, pull = Vector(), yaw = ply:GetNW2Float("hg_LadderYaw", 0) }
		ply.hgLadder = st
	end
	if st.frame == frame then return st end
	st.frame = frame
	local dt = clamp(now - st.at, 0, 0.1)
	st.at = now
	st.w = math.Approach(st.w, climbing and 1 or 0, dt / (climbing and 0.28 or 0.22))
	if st.w <= 0 and not climbing then ply.hgLadder = nil return end
	st.on = Smooth(st.w)
	st.climbing = climbing
	if climbing then st.yaw = st.yaw + math.AngleDifference(ply:GetNW2Float("hg_LadderYaw", st.yaw), st.yaw) * (1 - exp(-10 * dt)) end
	st.f = Angle(0, st.yaw, 0):Forward()
	st.r = Angle(0, st.yaw, 0):Right()

	local speed = climbing and abs(ply:GetVelocity().z) or 0
	st.mv = Near(st.mv, speed > 12 and 1 or 0, speed > 12 and 12 or 6, dt)
	st.rest = Near(st.rest, speed > 8 and 0 or 1, speed > 8 and 16 or 9, dt)
	if (st.looked or 0) < now or not st.dist then
		st.looked = now + 0.25
		st.far = Reach(ply, st.f)
		st.dist = st.dist or st.far
	end
	st.dist = Near(st.dist, st.far, 8, dt)

	-- which hands there are for it
	local bare = Bare(wep)
	local busy = not bare and (wep.reload or hg.KeyDown(ply, IN_ATTACK2) or IsAimingNoScope and ishgweapon and ishgweapon(wep) and IsAimingNoScope(ply))
	local left = hg.CanUseLeftHand(ply) and not IsValid(ply:GetNetVar("carryent2")) and not busy
	local right = bare and hg.CanUseRightHand(ply) and not IsValid(ply:GetNetVar("carryent"))
	st.L, st.R = Near(st.L, left and 1 or 0, 10, dt), Near(st.R, right and 1 or 0, 10, dt)

	-- what is in the right hand: along the barrel only while it is used or there is room for it, away
	-- from the ladder; else it is carried upright in front of the shoulder (hg.LadderGun)
	st.away = math.AngleDifference(ply:EyeAngles().y, st.yaw)
	if busy or hg.KeyDown(ply, IN_ATTACK) then st.used = now end
	local room = abs(st.away) > (st.carry and st.carry < 0.5 and 58 or 72)
	st.carry = Near(st.carry or 0, (room or now - (st.used or -9) < 0.9) and 0 or 1, 7, dt)

	-- how far round they look: above zero to the left. Straight behind counts to the side they
	-- came from; with one hand to hold on with they open to the other side sooner
	local look = math.AngleDifference(ply:EyeAngles().y, st.yaw)
	local from, to = -215, 215
	if left and not right then from, to = -250, 110 elseif right and not left then from, to = -110, 250 end
	local want = look
	for i = -1, 1, 2 do
		local other = look + 360 * i
		if other >= from and other <= to and (want < from or want > to or abs(other - st.turn) < abs(want - st.turn)) then want = other end
	end
	want = clamp(want, -188, 188) * (climbing and 1 or 0)
	-- on a spring that does not swing over: it starts and stops softly
	local steps = max(math.ceil(dt / 0.016), 1)
	local h, k = dt / steps, 9.5
	for i = 1, steps do
		st.spin = st.spin + (k * k * (want - st.turn) - 2 * k * st.spin) * h
		st.turn = st.turn + st.spin * h
	end
	st.open = Smooth((abs(st.turn) - 52) / 62)
	-- climbing on they need the hand
	st.free = st.open * (1 - 0.92 * st.mv)
	st.side = st.turn > 0 and "L" or "R"

	-- the shoulders come after the head, the hips after them
	local way = st.turn > 0 and 1 or -1
	local much = Smooth((abs(st.turn) - 16) / 150)
	st.chest = way * 124 * much * (1 - 0.35 * st.mv)
	st.hips = way * 86 * Smooth((abs(st.turn) - 40) / 135) * (1 - 0.5 * st.mv)
	return st
end

-- is their body on it (sh_ladder_anims.lua holds the animation underneath still then)
function hg.LadderPosed(ply)
	local st = ply.hgLadder
	return st and st.drawn and CurTime() - st.drawn < 0.3
end

-- a hand or foot: how high (from the soles), how far off the rung, 0..1 how much it has hold
local function Limb(ply, st, name)
	local cv = GetConVar("hg_ladder_anim_stride")
	local S = cv and clamp(cv:GetFloat(), 16, 60) or 40
	local L = LIMBS[name]
	local h = ply:GetPos().z / S + L.ph
	local n = floor(h)
	local u = h - n
	local low = L.top - S * u
	if u < HOLD then return low, 0, 1 end
	local k = (u - HOLD) / (1 - HOLD)
	-- on its way: to the next rung, or stopped, onto the nearer one
	local up = Lerp(st.rest, Smooth(k), Smooth((k - 0.4) / 0.2))
	return low + S * up, sin(k * pi) * (1 - st.rest), 1 - sin(k * pi) * (1 - st.rest)
end

local function Turn(yaw, f, r)
	local a = yaw * pi / 180
	return f * cos(a) - r * sin(a), r * cos(a) + f * sin(a)
end

-- turns a part so that `from` points along `to`, w of the way
local function Swing(ent, name, from, to, w)
	local T = hg.PoseTools
	local at = T.PosOf(ent, B .. name)
	from, to = from:GetNormalized(), to:GetNormalized()
	local axis = from:Cross(to)
	if not at or axis:LengthSqr() < 0.00001 then return end
	T.TurnBone(ent, B .. name, at, axis:GetNormalized(), math.deg(math.acos(clamp(from:Dot(to), -1, 1))) * w, 0, vector_origin)
end

-- where the palm of a hand that has hold is, and how far off it is
local function Grip(ply, st, side)
	local s = side == "R" and 1 or -1
	local z, off, hold = Limb(ply, st, "ha" .. side)
	-- hung on one arm: about as high as the shoulder
	local hung = st.side ~= side and st.free or 0
	z = Lerp(hung, z, 60)
	return ply:GetPos() + st.f * (st.dist - 4.5 * off) + st.r * (s * (6.4 + 1.6 * off)) + UP * z, off * (1 - hung), hold
end

local function Leg(ent, ply, st, side, bf, br, w)
	local T = hg.PoseTools
	local s = side == "R" and 1 or -1
	local hip, foot = T.PosOf(ent, B .. side .. "_Thigh"), T.PosOf(ent, B .. side .. "_Foot")
	if not hip or not foot then return end
	local z, off = Limb(ply, st, "ft" .. side)
	local free = st.side == side and st.free or 0
	local stands = st.side ~= side and st.free or 0
	-- hung on one arm the foot that stands is low and in the middle, the leg nearly straight
	z = Lerp(stands, z, min(z, 8))
	-- the ball of the foot is on the rung, the heel behind it
	local want = ply:GetPos() + st.f * (st.dist - 7.5 - 4.5 * off) + st.r * (s * Lerp(stands, 5, 2.4)) + UP * z
	if free > 0.01 then
		-- the other one swings out behind with the hips and rests against the side of it
		local idle = sin(CurTime() * 1.5 + ply:EntIndex()) * 0.8
		want = LerpVector(free, want, hip - UP * 31 - bf * (4 - idle) + br * (s * 1.5) + UP * (sin(free * pi) * 5))
	end
	hg.ReachLimb(ent, B .. side .. "_Thigh", B .. side .. "_Calf", B .. side .. "_Foot", LerpVector(w, foot, want),
		st.f * (0.45 - 0.6 * min(abs(st.hips) / 86, 1)) + bf * 0.35 + br * (s * 0.7) + UP * 0.2, 0.985)
	-- the sole flat on the rung, the toes a little out; the free one hangs
	local ankle, toe = T.PosOf(ent, B .. side .. "_Foot"), T.PosOf(ent, B .. side .. "_Toe0")
	if ankle and toe then
		local dir = Turn(-s * 9 + st.hips * 0.45 * stands, st.f, st.r)
		local at = dir * 0.88 - UP * (0.42 + 0.35 * off)
		if free > 0.01 then at = LerpVector(free, at, bf * 0.72 - UP * 0.7) end
		Swing(ent, side .. "_Foot", toe - ankle, at, w)
	end
end

-- closed round the rung, open on the way to the next (put on when the arms are: before LadderArms)
local function Fingers(ply, st, side)
	local H = hg.FracHands
	local w = st.on * st[side]
	if not H or not H.Fingers or w < 0.05 then return end
	local _, off = Grip(ply, st, side)
	local bend = Lerp(st.side == side and st.free or 0, Lerp(off, 62, 20), 24)
	local c = st["f" .. side] or { thumb = nil }
	st["f" .. side] = c
	c[1], c[2], c[3], c.w = -bend, -bend * 1.15, -bend * 0.7, w
	H.Fingers(ply, side, c)
end

function hg.LadderBody(ent, ply, wep)
	if ent ~= ply or IsValid(ply:GetNWEntity("FakeRagdoll")) then ply.hgLadder = nil return end
	local st = Think(ply, wep)
	local T = hg.PoseTools
	if not st or not T or EyePos():DistToSqr(ply:GetPos()) > 6250000 then return end
	local pelvis, neck = T.PosOf(ent, B .. "Pelvis"), T.PosOf(ent, B .. "Neck1")
	local hipL, hipR = T.PosOf(ent, B .. "L_Thigh"), T.PosOf(ent, B .. "R_Thigh")
	if not pelvis or not neck or not hipL or not hipR then return end
	st.drawn = CurTime()
	local own, w = Own(ply), st.on
	-- (your own neck would be in front of you if the shoulders stayed behind)
	if own then st.chest = st.turn - clamp(st.turn - st.chest, -14, 14) end
	Fingers(ply, st, "L")
	Fingers(ply, st, "R")
	local f, r, origin = st.f, st.r, ply:GetPos()
	local before = Vector(neck)

	-- over the foot that stands, the shoulder up behind the hand that reaches
	local cv = GetConVar("hg_ladder_anim_stride")
	local round = origin.z / (cv and clamp(cv:GetFloat(), 16, 60) or 40) * pi * 2
	local climb = (0.35 + 0.65 * st.mv) * (1 - st.open)
	local sway, reach = sin(round - 0.6) * climb, cos(round + 0.5) * climb
	local breath = sin(CurTime() * 1.7 + ply:EntIndex())
	local way = st.turn > 0 and 1 or -1
	local open = max(st.free, st.open * 0.35)

	-- the hips
	local bf, br = Turn(st.hips + 5 * sway, f, r)
	local now = hipR - hipL
	now.z = 0
	local yaw = now:LengthSqr() > 0.5 and math.AngleDifference(math.deg(math.atan2(br.y, br.x)), math.deg(math.atan2(now.y, now.x))) or 0
	local at = origin + f * (st.dist - 19.5 - 1.5 * open) + r * (-1.7 * sway + way * 3.2 * open)
		+ UP * (36.6 + 0.9 * sin(round * 2 + 0.4) * climb - 1.6 * open + 0.25 * breath)
	T.TurnBone(ent, B .. "Pelvis", pelvis, r, 0, yaw * w, (at - pelvis) * w, false, f, 0)
	pelvis = T.PosOf(ent, B .. "Pelvis")
	neck = T.PosOf(ent, B .. "Neck1")

	-- the back: in towards the ladder, out from it when hung on one arm
	local back = UP + f * Lerp(open, 0.1 + 0.03 * st.mv, -0.15) + r * (-0.05 * sway - way * 0.13 * open)
	Swing(ent, "Spine", neck - pelvis, back, w)
	local cf, cr = Turn(st.chest, f, r)
	local twist = (st.chest - st.hips + (7 * reach - 5 * sway)) * w
	for name, part in pairs({ Spine1 = 0.45, Spine2 = 0.55 }) do
		local p = T.PosOf(ent, B .. name)
		if p then T.TurnBone(ent, B .. name, p, cr, 0, twist * part, vector_origin, false, cf, -4 * reach * part * w) end
	end
	-- and the head all the rest of the way
	local pitch = clamp(math.NormalizeAngle(ply:EyeAngles().p), -70, 70)
	local rest = clamp(st.turn - st.chest, -72, 72) - 6 * reach
	local seen = Turn(st.turn, f, r)
	local side = seen:Cross(UP)
	for _, part in ipairs({ { "Neck1", 0.42, 0.3 }, { "Head1", 0.58, 0.45 } }) do
		local p = T.PosOf(ent, B .. part[1])
		if p then T.TurnBone(ent, B .. part[1], p, side, -pitch * part[3] * w, rest * part[2] * w, vector_origin, false, seen, 3 * reach * part[2] * w) end
	end

	if own then
		-- your eyes are on this neck: it goes round them as you turn, or it would be in front of
		-- them, and a little of the climbing is left
		local eye = isvector(hg.viewAt) and hg.viewAt - before or f * 5
		eye.z = 0
		local far = eye:Length()
		if far > 14 then eye, far = f * 5, 5 end
		local stay = before + (eye - seen * clamp(far, 5.5, 9)) * (w * Smooth((abs(st.turn) - 25) / 60)) + (r * (-0.7 * sway) + UP * (0.35 * sin(round * 2 + 0.4) * climb)) * w
		pelvis, neck = T.PosOf(ent, B .. "Pelvis"), T.PosOf(ent, B .. "Neck1")
		T.TurnBone(ent, B .. "Pelvis", pelvis, r, 0, 0, stay - neck)
	else
		-- an arm is only so long: the body is pulled in to what it hangs on
		local pull = Vector()
		for _, s in ipairs({ "L", "R" }) do
			local has = st[s] * (st.side == s and 1 - st.free or 1)
			local shoulder = T.PosOf(ent, B .. s .. "_UpperArm")
			if has > 0.3 and shoulder then
				local palm, _, hold = Grip(ply, st, s)
				local d = palm - f * 1.5 - UP * 3 - shoulder
				local len = d:Length()
				if len > 21 then pull = pull + d * ((len - 21) / len * has * hold) end
			end
		end
		if pull:Length() > 7 then pull = pull:GetNormalized() * 7 end
		if st.pulled ~= st.frame then
			st.pulled = st.frame
			st.pull = LerpVector(1 - exp(-14 * FrameTime()), st.pull, pull)
		end
		T.TurnBone(ent, B .. "Pelvis", T.PosOf(ent, B .. "Pelvis"), r, 0, 0, st.pull * w)
	end

	local shoulder, head = T.PosOf(ent, B .. "R_UpperArm"), T.PosOf(ent, B .. "Head1")
	if shoulder then st.shoulder = shoulder - origin end
	if head then st.eye = head - origin + seen * 3.6 + UP * 2.6 end

	Leg(ent, ply, st, "L", bf, br, w)
	Leg(ent, ply, st, "R", bf, br, w)
end

-- where the gun is (from PosAngChanges, homigrad_base/sh_worldmodel.lua). That works it out from where
-- the eyes of the plain animation are, and it hung in the air beside the hands of the body on the ladder.
-- (That frame is upside down: its up is the belly of the gun)
function hg.LadderGun(wep, ply, pos, ang)
	local st = ply.hgLadder
	if not st or not st.on or not st.shoulder or CurTime() - (st.drawn or 0) > 0.3 then return pos, ang end
	-- (your own eyes hang on the gun: it stays where they expect it)
	if Own(ply) then return pos, ang end
	-- (from the eyes as they are on the ladder. Where they are in the plain animation is known one time
	-- with the body bent already and one time without)
	if st.eye and wep.fuckingfuckpos then
		pos = LerpVector(st.on, pos, ply:GetPos() + st.eye + (pos - wep.fuckingfuckpos))
	end
	-- (no further off than the arm reaches)
	do
		local sh = ply:GetPos() + st.shoulder
		local len = pos:Distance(sh)
		if len > 17.5 then pos = pos + (sh - pos) * ((len - 17.5) / len * st.on) end
	end
	local w = st.on * Smooth(st.carry or 0)
	if w < 0.01 then return pos, ang end
	local cf, cr = Turn(st.chest, st.f, st.r)
	local long = not (wep.IsPistolHoldType and wep:IsPistolHoldType())
	local d = (UP - cf * (long and 0.1 or 0.02) + cr * (long and 0.26 or 0.1)):GetNormalized()
	local belly = cf - d * cf:Dot(d)
	belly:Normalize()
	local at = ply:GetPos() + st.shoulder + cr * (long and 2.5 or 0.5) + cf * (long and 7.5 or 8.5) - UP * (long and 12 or 7)
	-- (it goes along with the climbing a little)
	at = at + UP * (0.8 * sin(CurTime() * 1.7 + ply:EntIndex()) * st.rest)
	return LerpVector(w, pos, at), LerpAngle(w, ang, d:AngleEx(belly))
end

function hg.LadderArms(ent, ply, wep)
	local st = ply.hgLadder
	local T, H = hg.PoseTools, hg.FracHands
	if not st or not st.on or ent ~= ply or not T or st.drawn ~= CurTime() then return end
	local f, r = st.f, st.r
	local cf, cr = Turn(st.chest, f, r)
	for _, side in ipairs({ "L", "R" }) do
		local w = st.on * st[side]
		local b = ent:LookupBone(B .. side .. "_Hand")
		local m = w > 0.01 and b and ent:GetBoneMatrix(b)
		local shoulder = T.PosOf(ent, B .. side .. "_UpperArm")
		if m and shoulder then
			local s = side == "R" and 1 or -1
			local palm, off = Grip(ply, st, side)
			local free = st.side == side and st.free or 0
			-- over the rung with the fingers, the palm against it
			local ang = H and H.PalmAngle and H.PalmAngle(UP * (0.9 - 0.25 * off) + f * 0.42 - r * (s * 0.12), f - UP * 0.3)
			local want = ang and H.WristFor(palm, ang) or palm - UP * 3 - f
			local bend = -UP * 0.75 + r * (s * 0.6) - f * 0.25
			if free > 0.01 then
				-- let go: it hangs, out a little while they swing round, and never quite still
				local t = CurTime() + ply:EntIndex()
				local fling = clamp(abs(st.spin) / 260, 0, 1)
				local hang = shoulder + cr * (s * (5 + 7 * fling + 0.5 * sin(t * 1.3))) + cf * (3.5 + 3 * fling + 0.9 * sin(t * 1.7)) - UP * (20.5 - 4 * fling)
				-- (out from the rung first, then down)
				want = LerpVector(free, want, hang) + (cr * (s * 4) - f * 2) * sin(free * pi)
				if ang then ang = LerpAngle(free, ang, H.PalmAngle(-UP + cf * 0.25, -cr * s - cf * 0.2)) end
				bend = LerpVector(free, bend, cr * (s * 0.45) - cf * 0.9 - UP * 0.1)
			end
			local hand, was = m:GetTranslation(), m:GetAngles()
			hg.ReachLimb(ent, B .. side .. "_UpperArm", B .. side .. "_Forearm", B .. side .. "_Hand", LerpVector(w, hand, want), bend, 0.985)
			m = ent:GetBoneMatrix(b)
			if m and ang then
				m:SetAngles(LerpAngle(w, was, ang))
				hg.bone_apply_matrix(ent, b, m)
			end
		end
	end
end