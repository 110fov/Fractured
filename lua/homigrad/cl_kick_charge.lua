-- The bodies of the charged kicks and of the leg sweep (sh_kick_charge.lua).
--
-- Charging: a fighting stance, side on with the right foot behind, fists at the chin, sinking
-- deeper; near the end the weight goes onto the left leg and the right knee is drawn up to
-- the side with the heel at the seat, and held there shaking.
-- Side kick (10): a flying one. Down into the knees, up off the left foot, turned side on in the
-- air with that leg folded under, the heel driven straight out at the top of it, and down into
-- the knees again.
-- Roundhouse (12): the left foot turns, the knee comes round first and the shin whips after
-- it at the height of a head, the body laid away from it and one arm thrown back.
-- Spinning hook kick (11): the back is turned, the head whips round first, the leg comes
-- after it nearly straight and hooks through with the heel.
-- Sweep (9): wound up to the right, the left hand flat on the floor, the body hanging over it;
-- the hips let go first, the right leg whips after them along the floor and carries them round.
-- Stomp (13): down into both knees with the arms drawn back, up with the knees at the chest and the
-- fists overhead, both feet driven down together, and all of the body folding over them.
-- t = 1 is the moment it hits, as in cl_kick_pose.lua.
hg = hg or {}
hg.KickStyles = hg.KickStyles or {}
local ST = hg.KickStyles

local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local ORIGIN = Vector()
local BALL = 5.6 -- from the ankle to the ball of the foot
local sin, cos, rad, abs, clamp, max, min = math.sin, math.cos, math.rad, math.abs, math.Clamp, math.max, math.min

local function Dir(yaw) return Angle(0, yaw, 0):Forward() end
local function Own(ply) return ply == LocalPlayer() and hg.ThroughOwnEyes() end

-- everything of the skeleton a pose needs, as it is now
local function Read(ent, T)
	local s = { pelvis = T.PosOf(ent, B .. "Pelvis"), neck = T.PosOf(ent, B .. "Neck1") }
	for _, side in ipairs({ "L", "R" }) do
		local hip, knee, foot = T.PosOf(ent, B .. side .. "_Thigh"), T.PosOf(ent, B .. side .. "_Calf"), T.PosOf(ent, B .. side .. "_Foot")
		local bone = ent:LookupBone(B .. side .. "_Foot")
		if not (hip and knee and foot and bone) then return end
		s[side] = { hip = hip, foot = foot, bone = bone, ang = ent:GetBoneMatrix(bone):GetAngles(), thigh = hip:Distance(knee), shin = knee:Distance(foot) }
		s[side].len = s[side].thigh + s[side].shin
	end
	if s.pelvis and s.neck then return s end
end

-- a foot (as it stands: toes along f, sole down) turned so that the toes point along
-- `toe` and its top looks along `up`
local function FootAngle(ang, f, toe, up)
	local _, l = WorldToLocal(ORIGIN, ang, ORIGIN, f:AngleEx(UP))
	local _, a = LocalToWorld(ORIGIN, l, ORIGIN, toe:AngleEx(up))
	return a
end

-- the whole body moved so that the neck is `off` away from where it was, w of the way
local function HoldNeck(ent, T, was, off, w)
	local neck = T.PosOf(ent, B .. "Neck1")
	if neck then T.TurnBone(ent, B .. "Pelvis", neck, UP, 0, 0, (was + off - neck) * w) end
end

-- an arm to a point, w of the way, with the fist closed
local function Fist(ent, T, side, want, bend, w)
	local hand = T.PosOf(ent, B .. side .. "_Hand")
	if not hand or w < 0.01 then return end
	hg.ReachLimb(ent, B .. side .. "_UpperArm", B .. side .. "_Forearm", B .. side .. "_Hand", LerpVector(w, hand, want), bend, 0.985)
	if hg.FistPose and hg.FistPose.Close then hg.FistPose.Close(ent, side, w) end
end

-- both fists at the chin: where, for a body that faces f
local function Guard(ent, T, f, r)
	local head = T.PosOf(ent, B .. "Head1")
	if not head then return end
	return head + f * 8.5 + r * 4.5 - UP * 6.5, head + f * 11 - r * 4 - UP * 5
end

local function FreeHands(wep) return not IsValid(wep) or wep.GetFists ~= nil end

---------------------------------------------------------------------------
-- winding up
---------------------------------------------------------------------------
-- how much of the stance there is (it goes over into the kick as that begins) and how far
-- it has been charged
local function Charge(ply)
	local st = ply.hgKickWind
	local c = hg.KickCharge and hg.KickCharge.Of(ply)
	if not st then
		if not c then return end
		st = { w = 0, c = 0, n = 0, t = CurTime() }
		ply.hgKickWind = st
	end
	if st.n ~= FrameNumber() then
		st.n = FrameNumber()
		local dt = clamp(CurTime() - st.t, 0, 0.1)
		st.t = CurTime()
		if c then st.c = c end
		st.w = math.Approach(st.w, c and 1 or 0, dt / (c and 0.4 or 0.2))
		if st.w <= 0 and not c then ply.hgKickWind = nil return end
	end
	return st
end

-- any number of columns along t, through the points in one curve (hg.PoseTools.Along has three)
local function Keys(keys, t)
	local n = #keys
	t = clamp(t, keys[1][1], keys[n][1])
	local i = 1
	while i < n - 1 and t > keys[i + 1][1] do i = i + 1 end
	local a, b = keys[i], keys[i + 1]
	local before, after = keys[i - 1] or a, keys[i + 2] or b
	local span = b[1] - a[1]
	local k = (t - a[1]) / span
	local k2, k3 = k * k, k * k * k
	local out = {}
	for c = 2, #a do
		local va = i > 1 and (b[c] - before[c]) / (b[1] - before[1]) * span or 0
		local vb = i < n - 1 and (after[c] - a[c]) / (after[1] - a[1]) * span or 0
		out[c - 1] = (2 * k3 - 3 * k2 + 1) * a[c] + (k3 - 2 * k2 + k) * va + (3 * k2 - 2 * k3) * b[c] + (k3 - k2) * vb
	end
	return unpack(out)
end

-- The hips over the left foot: how far they have to go for that, turned by `by` (left), laid
-- back by `lean`, over to the left by `tip`
local function Over(s, f, r, by, lean, tip, squat, thrust)
	local turn = Angle()
	turn:RotateAroundAxis(UP, by)
	turn:RotateAroundAxis(r, lean)
	turn:RotateAroundAxis(f, -tip)
	local off = s.L.hip - s.pelvis
	off:Rotate(turn)
	return s.L.foot + UP * (s.L.len * 0.99 - squat) + f * (thrust or 0) - s.pelvis - off
end

local function Stage(st, T)
	local c = st.c
	local sink = T.Smooth(c / 0.26)
	local knee = T.Ease((c - 0.66) / 0.26)
	-- it shakes more and more
	local shake = sin(CurTime() * 41) * 0.5 + sin(CurTime() * 57 + 1) * 0.5
	return sink, knee, shake * c * c, sin(CurTime() * 2.3)
end

function hg.KickChargePose(ent, ply, wep)
	local T = hg.PoseTools
	local st = Charge(ply)
	if not st or not T or not T.Ease then return end
	local s = Read(ent, T)
	if not s then return end
	local w = T.Smooth(st.w)
	local sink, knee, shake, breath = Stage(st, T)
	-- looking down it is wound up for the stomp instead
	if st.downN ~= FrameNumber() then
		st.downN = FrameNumber()
		st.down = math.Approach(st.down or (hg.KickCharge.Stomping(ply) and 1 or 0), hg.KickCharge.Stomping(ply) and 1 or 0, FrameTime() * 3.5)
	end
	if st.down > 0.01 then
		hg.StompChargePose(ent, ply, wep, st, s, w * T.Smooth(st.down), T)
		if st.down > 0.99 then return end
		w = w * (1 - T.Smooth(st.down))
		s = Read(ent, T)
		if not s then return end
	end
	-- On the move it is the walk of somebody who comes at you: upright on their own legs, the
	-- right shoulder kept back and wound up further and further, the guard riding on the steps.
	-- No crouch and no stance under it, that is only for standing
	st.go = Lerp(math.min(FrameTime() * 9, 1), st.go or 0, clamp((ply:GetVelocity():Length2D() - 12) / 40, 0, 1))
	local still = 1 - st.go
	local move = sink * w * st.go
	sink, knee, shake = sink * w * still, knee * w * still, shake * w * (0.35 + 0.65 * still)
	local set = sink
	local wound = move * T.Smooth(st.c / 0.85)
	local gait = ply.hgWalk and (ply.hgWalk.p or 0) * (ply.hgWalk.step or 0) * move or 0

	local yaw = ply:EyeAngles().y
	local f, r = Dir(yaw), Dir(yaw - 90)
	local own, free = Own(ply), FreeHands(wep)
	local much = free and 1 or 0.55

	-- Where the feet stand: each keeps its own place on the floor while the body turns with the
	-- camera, and steps after it (the same steps as standing about, cl_walk_pose.lua)
	local walk = ply.hgWalk
	local origin = ply:GetPos()
	local function Foot(side, ahead, aside)
		local mine = walk and walk[side]
		local at = mine and mine.now or yaw
		local u = mine and mine.u or 1
		local ff, rr = Dir(at), Dir(at - 90)
		local pos = origin + ff * ahead + rr * aside
		pos.z = s[side].foot.z + (u < 1 and 16 * u * u * (1 - u) * (1 - u) * 2 or 0)
		-- (it is lifted on its way back into the stance)
		return LerpVector(set, s[side].foot, pos) + UP * (3 * sin(clamp(set, 0, 1) * math.pi)), ff, at
	end
	-- Neither foot is ever dead: the weight rocks from one to the other, the back heel is off
	-- the floor, and before the knee comes up the back foot is drawn in under the body
	local gather = T.Smooth((st.c - 0.42) / 0.2) * w
	local rock = sin(CurTime() * 3.6) * set * (1 - knee)
	local lfoot, lf, lyaw = Foot("L", 6.5, -4.2)
	local rfoot, rf, ryaw = Foot("R", Lerp(gather, -11.5, -3.5), Lerp(gather, 5.5, 4.2))
	rfoot = rfoot + UP * (3.6 * sin(gather * math.pi) * still + (1.9 + 0.5 * max(rock, 0)) * set)
	-- the standing foot is wound out with the hip: round its ball, the heel swinging in
	local lbase = Lerp(set, yaw, lyaw + 10)
	local lout = Lerp(set, yaw, lyaw + 10 + 46 * knee)
	local lheel = 0.9 * max(-rock, 0) + 1.1 * knee + 0.35 * knee * abs(shake)
	lfoot = lfoot + (Dir(lbase) - Dir(lout)) * BALL + UP * lheel
	s.L.foot = lfoot

	-- side on and low, the weight on the back leg; then up onto the left one, the hip turned in
	local by = (-36 * set * (1 - knee) + 34 * knee) * much
	local lean = -3 * sink * (1 - knee) + 13 * knee
	local tip = 2 * set * (1 - knee) + 12 * knee
	local shift = LerpVector(knee, (f * (-2.6 + 1.5 * rock + 2 * gather) + r * (0.6 - 0.4 * rock)) * set - UP * ((4.2 + 0.45 * breath + 0.5 * abs(rock)) * sink), Over(s, f, r, by, lean * 0.6, tip * 0.6, 1.2 - 0.4 * breath))
	shift = shift + r * (0.22 * shake)
	local kept = not free and T.KeepHands(ent, own, wep) or nil
	T.TurnBone(ent, B .. "Pelvis", s.pelvis, r, lean * 0.6, by - (4 + 5 * wound) * move * much, shift - UP * (0.5 * move), nil, f, tip * 0.6)
	local waist = T.PosOf(ent, B .. "Spine1") or s.pelvis
	T.TurnBone(ent, B .. "Spine1", waist, r, lean * 0.2 - 4 * sink - 2 * move, -by * 0.2 - 3 * set * (1 - knee) - (4 + 5 * wound) * move * much + 2 * gait, ORIGIN, nil, f, -tip * 0.35 + 0.6 * shake)
	local chest = T.PosOf(ent, B .. "Spine2")
	if chest then T.TurnBone(ent, B .. "Spine2", chest, r, -4 * sink - 3 * move, -by * 0.2 - 4 * set * (1 - knee) - (5 + 6 * wound) * move * much + 3 * gait, ORIGIN, nil, f, (1.5 + 1.5 * wound) * move) end
	local neck = T.PosOf(ent, B .. "Neck1")
	-- the chin down, the eyes on them
	if neck then T.TurnBone(ent, B .. "Neck1", neck, r, -lean * 0.7 + 4 * sink + 1.5 * move, -by * 0.6 + 7 * set * (1 - knee) + ((13 + 16 * wound) * much - 5 * gait) * move, ORIGIN, nil, f, -tip * 0.5 - 1.5 * move) end
	if own then HoldNeck(ent, T, s.neck, UP * (-3.6 * sink * (1 - 0.7 * knee)), w) end
	if kept then
		T.PutHands(ent, kept)
	else
		local hr, hl = Guard(ent, T, f, r)
		if hr then
			-- walking: the hands swing a little with the shoulders, the right one is drawn back and
			-- down to the ribs as it is wound up, the left one stays out in front of the face
			hr = hr + f * (1.6 * gait - 4.5 * wound) - UP * (1.2 * move + 4.5 * wound + 0.5 * abs(gait)) + r * (1.2 * wound)
			hl = hl + f * ((1 + 1.5 * wound) * move - 1.6 * gait) - UP * (1.5 * move + 0.5 * abs(gait))
			local fists = IsValid(wep) and wep.GetFists and wep:GetFists() and own
			local a = fists and 0 or w
			-- (the right arm goes out and down a little to balance the leg)
			Fist(ent, T, "R", hr - f * (2 * sink) + UP * (0.4 * breath) + r * (0.2 * shake) + (r * 5 - UP * 5 - f * 3) * knee, r * 0.6 - UP, a)
			Fist(ent, T, "L", hl + UP * (0.3 * breath), -r * 0.5 - UP, a)
		end
	end

	-- the legs
	hg.ReachLimb(ent, B .. "L_Thigh", B .. "L_Calf", B .. "L_Foot", s.L.foot, lf - Dir(lyaw - 90) * 0.2)
	T.TurnFoot(ent, s.L.bone, FootAngle(s.L.ang, f, (Dir(lout) - UP * (lheel * 0.17)):GetNormalized(), UP))
	local hip = T.PosOf(ent, B .. "R_Thigh")
	if not hip then return end
	-- drawn up to the side, the shin folded under it with the heel at the seat
	local a = Dir(yaw - 42)
	local back = Dir(yaw - 42 - 90)
	-- (cocked: it draws in tighter the longer it is held, and the foot circles a little)
	local tight = T.Smooth((st.c - 0.88) / 0.12)
	local raise, bend = rad(80 + 9 * tight + 3 * breath + 2 * shake), rad(116 + 10 * tight + 4 * sin(CurTime() * 3.1))
	local thigh = a * sin(raise) - UP * cos(raise)
	local fold = (back * 0.75 - UP * 0.65):GetNormalized()
	local shin = (thigh * cos(bend) + fold * sin(bend)):GetNormalized()
	local up = hip + thigh * s.R.thigh + shin * s.R.shin
	local foot = LerpVector(knee, rfoot, up) + UP * (2 * sin(knee * math.pi))
	hg.ReachLimb(ent, B .. "R_Thigh", B .. "R_Calf", B .. "R_Foot", foot, LerpVector(knee, rf + Dir(ryaw - 90) * 0.5, a + UP * 0.8), 0.998)
	local toe = LerpVector(knee, (Dir(Lerp(set, yaw, ryaw - 44)) - UP * (0.34 * set)):GetNormalized(), (shin + a * 0.35):GetNormalized()):GetNormalized()
	T.TurnFoot(ent, s.R.bone, FootAngle(s.R.ang, f, toe, LerpVector(knee, UP, (a - shin * 0.3):GetNormalized()):GetNormalized()))
end

-- the view sinks with it and gets narrow
function hg.KickChargeView(ply, view, mul)
	local T = hg.PoseTools
	local st = Charge(ply)
	if not st or not T or not T.Ease then return end
	local cv = GetConVar("hg_kick_camera")
	mul = (mul or 1) * (cv and cv:GetFloat() or 1) * T.Smooth(st.w)
	if mul <= 0 then return end
	local sink, knee, shake, breath = Stage(st, T)
	local down = T.Smooth(st.down or 0)
	knee = knee * (1 - (st.go or 0)) * (1 - down)
	sink = sink * (1 - 0.75 * (st.go or 0))
	local r = Angle(0, ply:EyeAngles().y, 0):Right()
	view.origin = view.origin + (UP * (-5 * down * sink * (0.35 + 0.65 * st.c)) + UP * (-3.8 * sink * (1 - 0.7 * knee) + 0.3 * breath * sink + 0.12 * shake) + r * (1.4 * sink * (1 - knee) - 2.4 * knee)) * mul
	view.angles = Angle(view.angles.p + (0.8 * sink + 0.25 * shake) * mul, view.angles.y + (1.4 * sink * (1 - knee) - 1.2 * knee) * mul,
		view.angles.r + (1.4 * sink * (1 - knee) - 3.6 * knee + 0.35 * shake) * mul)
	view.fov = (view.fov or 90) - (4 * sink + 6 * st.c) * mul
end

---------------------------------------------------------------------------
-- the roundhouse
---------------------------------------------------------------------------
-- hips: { t, how far round to the left, laid back, over to the left, how far they sink }
-- chest: { t, how far it is ahead of the hips (left), laid back, how far the arms are open }
-- leg: { t, where the thigh points (right), how far it is raised, how far the knee is bent }
local ROUND = {
	hips = { { 0, 0, 0, 0, 0 }, { 0.26, -12, -3, 3, 2.4 }, { 0.54, 30, 8, 9, 0.6 }, { 0.8, 74, 25, 13, 0 }, { 1, 98, 35, 14, -0.3 }, { 1.2, 112, 31, 12, 0.4 }, { 1.55, 66, 11, 6, 1.5 }, { 1.88, 18, 1, 0, 1.8 }, { 2.3, 0, 0, 0, 0 } },
	chest = { { 0, 0, 0, 0 }, { 0.3, -15, 0, 0.1 }, { 0.6, 14, 0, 0.3 }, { 0.84, 4, 2, 0.8 }, { 1, -18, 3, 1 }, { 1.25, -30, 2, 0.9 }, { 1.6, -10, 0, 0.35 }, { 2.3, 0, 0, 0 } },
	leg = { { 0, 24, 0, 0 }, { 0.3, 64, 24, 66 }, { 0.56, 70, 70, 122 }, { 0.78, 42, 101, 122 }, { 0.9, 17, 114, 74 }, { 1, -2, 121, 4 }, { 1.1, -16, 118, 9 }, { 1.32, -30, 90, 92 }, { 1.62, -10, 48, 74 }, { 2.05, 8, 0, 0 } },
	thrust = 2, last = 2.3,
}

local function StrikeCam(ply, style, t)
	local T = hg.PoseTools
	local by, lean, tip, squat = Keys(style.hips, t)
	local shock = t > 1 and math.exp(-9 * (t - 1)) * sin((t - 1) * 24) or 0
	return -0.14 * lean - 1.6 * shock, -0.05 * lean - 0.06 * tip, -0.035 * lean - 0.9 * squat - 0.4 * shock, -0.05 * lean + 1.1 * squat - 2.6 * shock,
		0.03 * by, -0.2 * lean - 0.25 * tip + 1.6 * shock, 0.15 * lean - 1.2 * squat
end

-- The standing foot: a step out to the left and in to them before it, and back after it.
-- How far that step is taken, and how high the foot is on the way
local function Step(T, t)
	local out, home = clamp((t - 0.02) / 0.28, 0, 1), clamp((t - 1.74) / 0.4, 0, 1)
	return T.Smooth(out) * (1 - T.Smooth(home)), 3.4 * sin(out * math.pi) + 2.8 * sin(home * math.pi)
end

local function Strike(ent, ply, wep, style, t)
	if t < 0 or t > style.last then return end
	local T = hg.PoseTools
	local s = Read(ent, T)
	if not s then return end
	local yaw = ply.hgKickYawNow or ply:EyeAngles().y
	local f, r = Dir(yaw), Dir(yaw - 90)
	local own, free = Own(ply), FreeHands(wep)
	local by, lean, tip, squat = Keys(style.hips, t)
	local ahead, arch, open = Keys(style.chest, t)
	local w = T.Hump(t, 0, 0.3, 1.7, 0.55)
	local pitch = clamp(math.NormalizeAngle(ply:EyeAngles().p), -26, 48)
	local kept = not free and T.KeepHands(ent, own, wep) or nil
	-- what is held stays on them: the back turns less, the hips just as far
	local calm = free and 1 or 0.55
	-- somebody with a knife stands bowed over it: that is taken back first
	local bow = 0
	if not own then
		local d = s.neck - s.pelvis
		bow = clamp(math.deg(math.atan2(d:Dot(f), d.z)) - 7, 0, 65) * w * 0.8
	end

	-- The left foot turns until the heel points at them, on its ball: that stays where it was
	-- put, the ankle goes round it and the hips with the ankle
	local step, hop = Step(T, t)
	local lyaw = yaw + (by * 1.3 + 14) * w
	s.L.foot = s.L.foot + ((f * 5.5 - r * 4) * step + (Dir(yaw) - Dir(lyaw)) * BALL) * (own and 0.5 or 1)
	T.TurnBone(ent, B .. "Pelvis", s.pelvis, r, lean * 0.62 + bow * 0.3, by, Over(s, f, r, by, lean * 0.62 + bow * 0.3, tip * 0.6, squat, style.thrust * w) * w, nil, f, tip * 0.6)
	local turned = free and ahead or -by * 0.62
	local waist = T.PosOf(ent, B .. "Spine1")
	if waist then T.TurnBone(ent, B .. "Spine1", waist, r, (lean * 0.23 + arch) * calm + bow * 0.42, turned * 0.5, ORIGIN, nil, f, tip * 0.25 * calm) end
	local chest = T.PosOf(ent, B .. "Spine2")
	if chest then T.TurnBone(ent, B .. "Spine2", chest, r, lean * 0.15 * calm + bow * 0.28, turned * 0.5, ORIGIN) end
	-- the eyes never leave the target; the head stays off the shoulder
	local neck = T.PosOf(ent, B .. "Neck1")
	if neck then T.TurnBone(ent, B .. "Neck1", neck, r, -lean * 0.62 * calm - bow * 0.65, -clamp(by + turned, -68, 68), UP * (0.4 * open), nil, f, -tip * 0.5) end
	if own then
		local x, y, z = StrikeCam(ply, style, t)
		HoldNeck(ent, T, s.neck, f * x + r * y + UP * z, w)
	end

	if kept then
		T.PutHands(ent, kept)
	else
		local cy = yaw + by + turned
		local cf, cr = Dir(cy), Dir(cy - 90)
		local hr, hl = Guard(ent, T, LerpVector(0.5, f, cf), LerpVector(0.5, r, cr))
		local sr = T.PosOf(ent, B .. "R_UpperArm")
		if hr and sr then
			-- the right arm is thrown down and back against the leg, the left one covers the chin
			local far = sr + cr * 8 - cf * 9 - UP * 14
			local bend = cr * 0.7 - UP * 0.5 - cf * 0.4
			-- (through your own eyes the sleeve would be all you see)
			if own then far, bend = sr - UP * 21 + r * 3 - f * 6, r - f * 0.8 end
			Fist(ent, T, "R", LerpVector(open, hr, far), LerpVector(open, r * 0.7 - UP, bend), w)
			Fist(ent, T, "L", hl - UP * (1.5 * open), -cr * 0.6 - UP, w)
		end
	end

	-- (the heel is well off the floor while it turns)
	local ball = T.Hump(t, 0.24, 0.3, 1.2, 0.45)
	hg.ReachLimb(ent, B .. "L_Thigh", B .. "L_Calf", B .. "L_Foot", s.L.foot + UP * (2.3 * ball + hop), Dir(yaw + by * 0.95 * w))
	T.TurnFoot(ent, s.L.bone, FootAngle(s.L.ang, f, (Dir(lyaw) - UP * (0.42 * ball)):GetNormalized(), UP))

	-- the right leg
	local hip = T.PosOf(ent, B .. "R_Thigh")
	if not hip then return end
	local foot, pole, toe, top, lifted
	do
		local az, raise, bend = Keys(style.leg, t)
		raise = raise - pitch * 0.85 * clamp(raise / 90, 0, 1)
		if own then raise = raise * 1.05 end
		lifted = T.Ease(t / 0.34) * (1 - T.Ease((t - 1.7) / 0.38))
		local a = Dir(yaw - az)
		local travel = Dir(yaw - az + 90)
		raise, bend = rad(raise), rad(max(bend, 2))
		local thigh = a * sin(raise) - UP * cos(raise)
		-- bent, the shin trails behind the knee (and hangs, while the knee is low)
		local fold = LerpVector(clamp(raise / 1.5, 0, 1), -a, -travel - UP * 0.25):GetNormalized()
		local shin = (thigh * cos(bend) + fold * sin(bend)):GetNormalized()
		foot = hip + thigh * s.R.thigh + shin * s.R.shin
		pole = travel + UP * 0.2 + a * (1 - clamp(raise / 1.2, 0, 1))
		-- the instep strikes, the toes stretched away
		toe, top = shin + travel * 0.12, travel - shin * 0.1 + UP * 0.15
	end
	-- it pushes off over the toes, and comes down in front: from there it steps back
	local push = T.Hump(t, 0, 0.12, 0.12, 0.2)
	local home = clamp((t - 1.94) / 0.34, 0, 1)
	local down = T.Smooth((t - 1.4) / 0.3) * (1 - T.Smooth(home))
	local rest = s.R.foot + (f * 10 + r * 1.5) * down + UP * (2.4 * push + 3 * sin(home * math.pi))
	foot = LerpVector(T.Ease(lifted / 0.5), rest, foot)
	hg.ReachLimb(ent, B .. "R_Thigh", B .. "R_Calf", B .. "R_Foot", foot, LerpVector(lifted, f + r * 0.3, pole), 0.998)
	T.TurnFoot(ent, s.R.bone, FootAngle(s.R.ang, f, LerpVector(lifted, (f - UP * (0.5 * push + 0.3 * sin(home * math.pi))):GetNormalized(), toe:GetNormalized()):GetNormalized(), LerpVector(lifted, UP, top:GetNormalized()):GetNormalized()))
end
ROUND.pose, ROUND.cam = Strike, StrikeCam
ST[12] = ROUND
---------------------------------------------------------------------------
-- the spinning hook kick
---------------------------------------------------------------------------
-- { t, how far round the hips are, how far the leg is raised, how far the knee is bent }
local SPIN = { { 0, 0, 0, 0 }, { 0.3, 34, 4, 12 }, { 0.58, 122, 30, 62 }, { 0.82, 212, 80, 34 }, { 1, 268, 93, 5 }, { 1.22, 322, 84, 52 }, { 1.55, 352, 40, 66 }, { 2.05, 360, 0, 0 } }
-- { t, how far round the head is, how far the body lies away from the leg, how much the arms are open }
local HEADS = { { 0, 0, 0, 0 }, { 0.3, 6, 3, 0.1 }, { 0.55, 104, 14, 0.4 }, { 0.8, 312, 33, 0.8 }, { 1, 350, 40, 1 }, { 1.25, 358, 30, 0.7 }, { 1.6, 360, 10, 0.2 }, { 2.05, 360, 0, 0 } }

local function SpinCam(ply, style, t)
	local T = hg.PoseTools
	local _, lie, open = T.Along(HEADS, t)
	local head = T.Along(HEADS, t)
	local dip = T.Hump(t, 0, 0.4, 0.5, 0.5)
	-- (KickView takes the yaw off: once round to the right and back at the front)
	return -0.1 * lie, -0.05 * lie, -2.4 * dip - 0.06 * lie - 1.6 * T.Hump(t, 1.6, 0.25, 1.9, 0.3), 3 * dip - 0.05 * lie, head, 0.24 * lie - 3 * dip, 6 * open
end

local function Spin(ent, ply, wep, style, t)
	if t < 0 or t > 2.05 then return end
	local T = hg.PoseTools
	local s = Read(ent, T)
	if not s then return end
	local yaw = ply.hgKickYawNow or ply:EyeAngles().y
	local f, r = Dir(yaw), Dir(yaw - 90)
	local own = Own(ply)
	local round, raise, bend = T.Along(SPIN, t)
	local head, lie, open = T.Along(HEADS, t)
	local w = T.Hump(t, 0, 0.3, 1.6, 0.44)
	local pitch = clamp(math.NormalizeAngle(ply:EyeAngles().p), -22, 32)
	raise = raise - pitch * clamp(raise / 90, 0, 1)

	-- the way the leg goes out: from the right hip of a body that has turned that far
	local out = clamp(raise / 40, 0, 1)
	local a = Dir(yaw - round - 90 * out)
	local ar = Dir(yaw - round - 90 * out - 90) -- and the way it travels
	local bf = Dir(yaw - round)
	local br = Dir(yaw - round - 90)

	-- the hips stand over the left foot, the back lies away from the leg
	local turn = Angle()
	turn:RotateAroundAxis(UP, -round)
	turn:RotateAroundAxis(ar, lie * 0.62)
	local off = s.L.hip - s.pelvis
	off:Rotate(turn)
	local squat = 2.2 * T.Hump(t, 0, 0.4, 0.45, 0.4) + 1.6 * T.Hump(t, 1.62, 0.2, 1.84, 0.2)
	local want = s.L.foot + UP * (s.L.len * 0.965 - squat) - a * (1.5 * out)
	T.TurnBone(ent, B .. "Pelvis", s.pelvis, ar, lie * 0.62, -round, (want - s.pelvis - off) * w)
	-- the shoulders run ahead of the hips until it lands, then stay behind
	local ahead = (t < 1 and 26 * sin(clamp(t, 0, 1) * math.pi) or -16 * T.Hump(t, 1, 0.25, 1.3, 0.5))
	local waist = T.PosOf(ent, B .. "Spine1")
	if waist then T.TurnBone(ent, B .. "Spine1", waist, ar, lie * 0.1, -ahead * 0.5, ORIGIN) end
	local chest = T.PosOf(ent, B .. "Spine2")
	if chest then T.TurnBone(ent, B .. "Spine2", chest, ar, -lie * 0.1, -ahead * 0.5, ORIGIN) end
	-- over the shoulder first, and round to the target before anything else is there
	local neck = T.PosOf(ent, B .. "Neck1")
	if neck then T.TurnBone(ent, B .. "Neck1", neck, ar, -lie * 0.45, -clamp(head - round - ahead, -72, 72), ORIGIN) end
	if own then
		local x, y, z = SpinCam(ply, style, t)
		-- (out of the way of eyes that look over the shoulder)
		local side = clamp(math.abs(head - round - ahead) / 60, 0, 1)
		HoldNeck(ent, T, s.neck, f * x + r * y + UP * (z - 13 * side) - Dir(yaw - head) * (3 * side), w)
	end

	-- arms: in tight to turn fast, opened as the leg comes out
	local cf, cr = Dir(yaw - round - ahead), Dir(yaw - round - ahead - 90)
	local hr, hl = Guard(ent, T, cf, cr)
	local sr, sl = T.PosOf(ent, B .. "R_UpperArm"), T.PosOf(ent, B .. "L_UpperArm")
	if hr and sr and sl then
		Fist(ent, T, "R", LerpVector(open, hr - UP * 3, sr + a * 9 - UP * 13 + cf * 3), cr - UP * 0.6, w)
		Fist(ent, T, "L", LerpVector(open, hl - UP * 3, sl + cf * 13 - cr * 4 - UP * 3), -cr * 0.7 - UP, w)
	end

	-- the left foot turns on its ball
	hg.ReachLimb(ent, B .. "L_Thigh", B .. "L_Calf", B .. "L_Foot", s.L.foot + UP * (1.6 * T.Hump(t, 0.2, 0.3, 1.1, 0.4)), bf - br * 0.2)
	local lt = Dir(yaw - round + 20 * w)
	T.TurnFoot(ent, s.L.bone, FootAngle(s.L.ang, f, (lt - UP * (0.32 * T.Hump(t, 0.2, 0.3, 1.1, 0.4))):GetNormalized(), UP))

	-- the right leg
	local hip = T.PosOf(ent, B .. "R_Thigh")
	if not hip then return end
	raise, bend = rad(raise), rad(bend)
	local thigh = a * sin(raise) - UP * cos(raise)
	-- bent, the heel goes on the way it was going (or to the seat while it hangs)
	local back = LerpVector(out, -bf, ar)
	local shin = (thigh * cos(bend) + back * sin(bend)):GetNormalized()
	local foot = hip + thigh * s.R.thigh + shin * s.R.shin
	local lifted = T.Ease(t / 0.42) * (1 - T.Ease((t - 1.66) / 0.36))
	foot = LerpVector(lifted, s.R.foot, foot)
	hg.ReachLimb(ent, B .. "R_Thigh", B .. "R_Calf", B .. "R_Foot", foot, LerpVector(out, bf, -ar) + UP * 0.05, 0.998)
	-- the heel first: the toes are pulled back, away from where it is going
	local toe = LerpVector(lifted, f, LerpVector(out, bf, -ar * 0.9 - shin * 0.1)):GetNormalized()
	T.TurnFoot(ent, s.R.bone, FootAngle(s.R.ang, f, toe, LerpVector(lifted, UP, -shin):GetNormalized()))
end
ST[11] = { pose = Spin, cam = SpinCam, last = 2.05 }

---------------------------------------------------------------------------
-- the sweep
---------------------------------------------------------------------------
-- { t, where the leg points (right = above zero), how far it is out, how far the body is down,
--   where the hips face (left = above zero), how far the knee is bent }
-- Gathered: the weight onto the left foot, the hips wound up to the right, the knee drawn up.
-- The leg is laid out bent behind the hip, the hips let go first and drag it after them, the
-- shin is the last to come and snaps straight as it hits. It carries the body round with it,
-- folds, and is set down under the hips as the hand pushes the body up again.
local SWEEP = {
	{ 0, 22, 0, 0, 0, 24 }, { 0.3, 62, 0.34, 0.62, -32, 66 }, { 0.58, 104, 0.86, 1, -54, 58 }, { 0.78, 90, 1, 1, -34, 42 },
	{ 1, 18, 1, 1, 14, 9 }, { 1.17, -38, 1, 1, 44, 5 }, { 1.36, -64, 0.88, 0.96, 58, 26 }, { 1.62, -48, 0.42, 0.66, 40, 70 },
	{ 1.92, -10, 0.08, 0.24, 13, 40 }, { 2.2, 8, 0, 0, 0, 24 },
}

local function SweepCam(ply, style, t)
	local at, _, low, hips = Keys(SWEEP, t)
	return -2.5 * low, -5.5 * low, -7 * low, 7 * low, -hips * 0.17 * low, -9 * low + hips * 0.05 * low, 6 * low
end

-- A leg by its joints. hg.ReachLimb only swings the bones to where they have to be: the knee
-- can end up bent to the side of the shin. Here thigh and shin are rolled along with it, so that
-- it stays a hinge. bend: where the knee points, w: how much of that
local function Leg(ent, side, foot, bend, w, most)
	local names = { B .. side .. "_Thigh", B .. side .. "_Calf", B .. side .. "_Foot" }
	local bt, bc, bf = ent:LookupBone(names[1]), ent:LookupBone(names[2]), ent:LookupBone(names[3])
	local mt, mc, mf = bt and ent:GetBoneMatrix(bt), bc and ent:GetBoneMatrix(bc), bf and ent:GetBoneMatrix(bf)
	if not (mt and mc and mf) then return end
	local hip, knee, ankle = mt:GetTranslation(), mc:GetTranslation(), mf:GetTranslation()
	-- as the animation bends it: that is where the knee of this body is
	local hinge = (knee - hip):Cross(ankle - knee)
	local bent = hinge:Length() > 12
	local along = (ankle - hip):GetNormalized()
	local own = knee - hip
	own = own - along * own:Dot(along)
	if bent and own:Length() > 1 then bend = LerpVector(w, own:GetNormalized(), bend:GetNormalized()) end
	local ta = mt:GetAngles()
	local _, rest = WorldToLocal(ORIGIN, mc:GetAngles(), ORIGIN, ta)
	hinge:Normalize()
	local hx, hy, hz = hinge:Dot(ta:Forward()), hinge:Dot(ta:Right()), hinge:Dot(ta:Up())
	hg.ReachLimb(ent, names[1], names[2], names[3], foot, bend, 0.998)
	if not bent then return end
	mt, mc = ent:GetBoneMatrix(bt), ent:GetBoneMatrix(bc)
	if not (mt and mc) then return end
	local dir = (mc:GetTranslation() - mt:GetTranslation()):GetNormalized()
	ta = mt:GetAngles()
	local have = ta:Forward() * hx + ta:Right() * hy + ta:Up() * hz
	local want = bend:Cross(dir)
	if want:LengthSqr() < 0.01 then return end
	want:Normalize()
	local roll = clamp(math.deg(math.atan2(dir:Dot(have:Cross(want)), have:Dot(want))), -most, most)
	local scale = mt:GetScale()
	ta:RotateAroundAxis(dir, roll)
	mt:SetAngles(ta)
	mt:SetScale(scale)
	hg.bone_apply_matrix(ent, bt, mt)
	mc = ent:GetBoneMatrix(bc)
	if mc then
		scale = mc:GetScale()
		local _, ca = LocalToWorld(ORIGIN, rest, ORIGIN, ta)
		mc:SetAngles(ca)
		mc:SetScale(scale)
		hg.bone_apply_matrix(ent, bc, mc)
	end
	hg.ReachLimb(ent, names[1], names[2], names[3], foot, bend, 0.998)
end

---------------------------------------------------------------------------
-- the flying side kick
---------------------------------------------------------------------------
-- { t, how far round to the left, laid back, over to the left, how high the hips are }
local FLY = {
	{ 0, 0, 0, 0, 0 }, { 0.27, -18, -15, 0, -8.5 }, { 0.46, 8, -7, 1, -1 }, { 0.64, 50, 10, 2, 10 }, { 0.84, 84, 28, 4, 16.5 },
	{ 1, 95, 40, 5, 17 }, { 1.17, 93, 36, 4, 14 }, { 1.4, 70, 9, 2, 3 }, { 1.58, 48, -15, 0, -8.5 }, { 1.86, 20, -9, 0, -4.5 }, { 2.3, 0, 0, 0, 0 },
}
-- { t, how far the chest is ahead of the hips (left), laid back, how far the arms are open }
local FLY_CHEST = {
	{ 0, 0, 0, 0 }, { 0.27, -16, -4, 0 }, { 0.5, -24, 3, 0.1 }, { 0.8, -22, 0, 0.45 }, { 1, -38, 3, 1 }, { 1.2, -33, 2, 0.9 },
	{ 1.45, -16, -4, 0.3 }, { 1.62, -10, -6, 0 }, { 2.3, 0, 0, 0 },
}

local function FlyCam(ply, style, t)
	local by, lean, tip, high = Keys(FLY, t)
	local wep = ply:GetActiveWeapon()
	-- (what is held stays before the eyes: they do not go as high with it)
	local much = FreeHands(wep) and 0.9 or 0.4
	local shock = t > 1 and math.exp(-9 * (t - 1)) * sin((t - 1) * 24) or 0
	return -0.13 * lean - 1.6 * shock, -0.04 * lean, high * much - 0.04 * lean - 0.4 * shock, -0.05 * lean - 0.35 * min(high, 0) - 2.6 * shock,
		0.03 * by, -0.2 * lean + 1.6 * shock, 0.16 * lean + 0.2 * high
end

local function Fly(ent, ply, wep, style, t)
	if t < 0 or t > 2.3 then return end
	local T = hg.PoseTools
	local s = Read(ent, T)
	if not s then return end
	local yaw = ply.hgKickYawNow or ply:EyeAngles().y
	local f, r = Dir(yaw), Dir(yaw - 90)
	local own, free = Own(ply), FreeHands(wep)
	local by, lean, tip, high = Keys(FLY, t)
	local ahead, arch, open = Keys(FLY_CHEST, t)
	open = clamp(open, 0, 1)
	local w = T.Hump(t, 0, 0.2, 1.8, 0.5)
	local pitch = clamp(math.NormalizeAngle(ply:EyeAngles().p), -30, 48)
	local kept = not free and T.KeepHands(ent, own, wep) or nil
	local calm = free and 1 or 0.55
	local bow = 0
	if not own then
		local d = s.neck - s.pelvis
		bow = clamp(math.deg(math.atan2(d:Dot(f), d.z)) - 7, 0, 65) * w * 0.8
	end
	-- off the floor, and on it again
	local air = T.Ease((t - 0.46) / 0.2) * (1 - T.Ease((t - 1.24) / 0.22))
	local land = T.Hump(t, 1.32, 0.22, 1.66, 0.46)

	T.TurnBone(ent, B .. "Pelvis", s.pelvis, r, lean * 0.62 + bow * 0.3, by, UP * high + f * (5 * T.Hump(t, 0.4, 0.4, 1.15, 0.6)), nil, f, tip * 0.6)
	local turned = free and ahead or -by * 0.62
	local waist = T.PosOf(ent, B .. "Spine1")
	if waist then T.TurnBone(ent, B .. "Spine1", waist, r, (lean * 0.23 + arch) * calm + bow * 0.42, turned * 0.5, ORIGIN, nil, f, tip * 0.3 * calm) end
	local chest = T.PosOf(ent, B .. "Spine2")
	if chest then T.TurnBone(ent, B .. "Spine2", chest, r, (lean * 0.15 + arch * 0.6) * calm + bow * 0.28, turned * 0.5, ORIGIN) end
	-- the eyes never leave the target
	local neck = T.PosOf(ent, B .. "Neck1")
	if neck then T.TurnBone(ent, B .. "Neck1", neck, r, -lean * 0.66 * calm - arch - bow * 0.65, -clamp(by + turned, -68, 68), UP * (0.4 * open), nil, f, -tip * 0.5) end
	if own then
		local x, y, z = FlyCam(ply, style, t)
		HoldNeck(ent, T, s.neck, f * x + r * y + UP * z, w)
	end

	if kept then
		T.PutHands(ent, kept)
	else
		local cy = yaw + by + turned
		local cf, cr = Dir(cy), Dir(cy - 90)
		local hr, hl = Guard(ent, T, LerpVector(0.5, f, cf), LerpVector(0.5, r, cr))
		local sr, sl = T.PosOf(ent, B .. "R_UpperArm"), T.PosOf(ent, B .. "L_UpperArm")
		if hr and sr and sl then
			-- both swing down and back as the knees give, and are thrown up with the jump
			local back = T.Hump(t, 0.04, 0.22, 0.3, 0.2)
			local throw = T.Hump(t, 0.4, 0.18, 0.62, 0.26)
			local toR = LerpVector(back, hr + UP * (5 * throw), sr - UP * 16 - f * 11 + r * 4)
			local toL = LerpVector(back, hl + UP * (6 * throw), sl - UP * 16 - f * 9 - r * 4)
			-- the right arm goes out along the leg, the left fist is drawn in to the ribs
			toR = LerpVector(open, toR, own and sr - UP * 20 - f * 5 + r * 4 or sr + f * 17 - UP * 9 + cf * 1)
			toL = LerpVector(open * 0.75, toL, sl + cf * 9 + cr * 5 - UP * 8)
			-- and both spread out as the feet come down
			toR = LerpVector(land * 0.85, toR, sr + cr * 16 + cf * 5 - UP * 6)
			toL = LerpVector(land * 0.85, toL, sl - cr * 15 + cf * 7 - UP * 8)
			Fist(ent, T, "R", toR, LerpVector(open, cr * 0.7 - UP, UP * 0.5 - cf * 0.7), w)
			Fist(ent, T, "L", toL, -cr * 0.7 - UP, w)
		end
	end

	-- the left leg jumps, folds up under the hips with the knee where the belly looks, and lands
	local hf, hr2 = Dir(yaw + by), Dir(yaw + by - 90)
	local hip = T.PosOf(ent, B .. "L_Thigh")
	if hip then
		local tuck = hip + hf * 3 + hr2 * 7 - UP * 12.5
		local up = T.Hump(t, 0.36, 0.14, 1.36, 0.14)
		local foot = LerpVector(air, s.L.foot + UP * (2.2 * up * (1 - air)), tuck)
		Leg(ent, "L", foot, hf + f * 0.35 - UP * (0.1 * air), w, 80)
		local flat = Dir(yaw + by * 0.85 * w)
		local toe = LerpVector(air, flat - UP * (0.5 * up * (1 - air)), hf * 0.45 - UP - hr2 * 0.2):GetNormalized()
		local top = LerpVector(air, UP, hf + UP * 0.4):GetNormalized()
		T.TurnFoot(ent, s.L.bone, FootAngle(s.L.ang, f, toe, top))
	end

	-- the right one: the knee drawn up to the chest on the way up, then all of it straight out
	hip = T.PosOf(ent, B .. "R_Thigh")
	if not hip then return end
	local lifted = T.Hump(t, 0.42, 0.26, 1.28, 0.3)
	local throw = clamp((t - 0.72) / 0.28, 0, 1)
	local out = throw * throw * (1.7 - 0.7 * throw) * (1 - T.Ease((t - 1.15) / 0.24))
	local e = rad(clamp(-3 - pitch * 0.9, -38, 28))
	local full = hip + (f * cos(e) + UP * sin(e)) * (s.R.len * 0.99)
	local near = hip + f * (s.R.len * 0.3) + hf * 7 + UP * 3
	local foot = LerpVector(T.Ease(lifted / 0.7), s.R.foot, LerpVector(out, near, full))
	Leg(ent, "R", foot, LerpVector(lifted, f + r * 0.3, hf * 0.9 + UP * 0.6), w, 90)
	-- the edge of the foot first, the toes drawn back
	T.TurnFoot(ent, s.R.bone, FootAngle(s.R.ang, f, LerpVector(lifted, f, (hf + UP * 0.1):GetNormalized()):GetNormalized(), LerpVector(lifted, UP, (UP * 0.2 - f):GetNormalized()):GetNormalized()))
end
ST[10] = { pose = Fly, cam = FlyCam, last = 2.3 }

---------------------------------------------------------------------------
-- the stomp: a jump and both feet at once
---------------------------------------------------------------------------
-- { t, laid back, how high the hips are, how far they go to the spot (0-1), how round the back is }
local SLAM = {
	{ 0, 0, 0, 0, 0 }, { 0.27, -30, -14, 0, 8 }, { 0.42, -12, -3, 0.1, 2 }, { 0.62, 7, 17, 0.45, -8 }, { 0.8, 5, 25, 0.8, -3 }, { 0.92, -9, 17, 0.95, 10 },
	{ 1, -20, 3, 1, 16 }, { 1.14, -34, -13, 1, 20 }, { 1.34, -31, -14.5, 0.95, 17 }, { 1.66, -15, -7, 0.55, 8 }, { 2, -4, -1.5, 0.12, 2 }, { 2.3, 0, 0, 0, 0 },
}
-- from the shoulder: { t, forward, outward, up }
local SLAM_ARMS = {
	R = { { 0, 1, 4, -20 }, { 0.26, -15, 6, -13 }, { 0.44, -1, 9, -14 }, { 0.62, 11, 7, 7 }, { 0.82, 8, 9, 14 }, { 0.93, 13, 8, 4 }, { 1.04, 9, 8, -13 }, { 1.2, 0, 14, -14 }, { 1.45, 2, 13, -14 }, { 1.8, 3, 8, -17 }, { 2.3, 1, 4, -20 } },
	L = { { 0, 1, 4, -20 }, { 0.28, -14, 7, -13 }, { 0.46, 0, 10, -13 }, { 0.65, 12, 8, 5 }, { 0.84, 9, 10, 12 }, { 0.95, 13, 8, 2 }, { 1.06, 8, 9, -13 }, { 1.24, 1, 15, -13 }, { 1.5, 4, 13, -13 }, { 1.85, 4, 8, -16 }, { 2.3, 1, 4, -20 } },
}

-- higher the longer it was charged
local function Lift(ply, high) return high > 0 and high * (0.6 + 0.4 * clamp(ply:GetNWFloat("hg_KickPower", 1), 0, 1)) or high end

local function SlamCam(ply, style, t)
	local lean, high, near = Keys(SLAM, t)
	local much = FreeHands(ply:GetActiveWeapon()) and 1 or 0.55
	local shock = t > 1 and math.exp(-8 * (t - 1)) * sin((t - 1) * 22) or 0
	high = Lift(ply, high)
	return (2.5 * near - 0.07 * lean) * much, 0.5 * shock, (high > 0 and high * 0.8 or high * 0.62) * much - 2.2 * shock,
		(-0.1 * lean - 0.12 * max(high, 0)) * much + 4 * shock, 0.6 * shock, -1.8 * shock, 0.22 * high - 2 * shock
end

-- one leg of it: standing, drawn up, driven down on the spot, off it to its own side, and back
local function SlamLeg(ent, T, side, s, t, f, r, spot, floor, w)
	local o = side == "R" and 1 or -1
	local leg = s[side]
	local hip = T.PosOf(ent, B .. side .. "_Thigh")
	if not hip then return end
	-- (nothing on a body happens on both sides in the same moment)
	local late = side == "R" and 0 or 0.018
	local air = T.Ease((t - late - 0.4) / 0.24)
	local d = clamp((t - late - 0.79) / 0.21, 0, 1)
	local drive = d * d * (1.5 - 0.5 * d)
	local slip = T.Ease((t - 1.08 - late) / 0.2)
	local home = T.Ease((t - (side == "R" and 1.48 or 1.66)) / 0.42)
	local push = T.Hump(t, 0.3, 0.12, 0.42, 0.1)

	local stand = leg.foot + UP * (3.2 * push)
	-- the heels at the seat, the knees before the chest
	local tuck = hip + f * 8.5 + r * (o * 1.2) - UP * (leg.len * 0.36)
	local hit = spot + r * (o * 3.6) + UP * 5
	local beside = Vector(spot.x, spot.y, leg.foot.z) + r * (o * 8) - f * (side == "R" and 1 or 4)
	local foot = LerpVector(air, stand, tuck)
	foot = LerpVector(drive, foot, LerpVector(slip, hit, beside))
	foot = LerpVector(home, foot, leg.foot) + UP * (5 * sin(home * math.pi))
	foot.z = max(foot.z, floor + 3.4)
	local up = air * (1 - drive)
	Leg(ent, side, LerpVector(w, leg.foot, foot), (f + r * (o * (0.18 + 0.3 * drive * (1 - home))) + UP * (0.7 * up)):GetNormalized(), w, 80)
	-- the toes hang on the way up, are pulled back for the heels, and slap down
	local heel = T.Hump(t, 0.7, 0.18, 0.99, 0.08)
	local toe = (f + r * (o * 0.22 * drive * (1 - home)) - UP * (0.55 * push + 0.6 * up * (1 - heel)) + UP * (0.45 * heel)):GetNormalized()
	T.TurnFoot(ent, leg.bone, FootAngle(leg.ang, f, toe, (UP + f * (0.5 * up * (1 - heel)) - f * (0.4 * heel)):GetNormalized()))
end

local function SlamArms(ent, T, t, f, r, w, own, breath)
	for _, side in ipairs({ "R", "L" }) do
		local o = side == "R" and 1 or -1
		local shoulder = T.PosOf(ent, B .. side .. "_UpperArm")
		if shoulder then
			local x, y, z = Keys(SLAM_ARMS[side], t)
			-- (your own are kept where you see them while you look down)
			if own then x, z = max(x, -6) + 3, min(z, -5) end
			local high = clamp((z + 16) / 24, 0, 1)
			Fist(ent, T, side, shoulder + f * x + r * (y * o) + UP * (z + (breath or 0)), r * (o * Lerp(high, 0.7, 1)) - f * Lerp(high, 0.9, 0.1) - UP * (0.5 * (1 - high)), w)
		end
	end
end

local function Slam(ent, ply, wep, style, t)
	if t < 0 or t > 2.3 then return end
	local T = hg.PoseTools
	local s = Read(ent, T)
	if not s then return end
	local yaw = ply.hgKickYawNow or ply:EyeAngles().y
	local f, r = Dir(yaw), Dir(yaw - 90)
	local own, free = Own(ply), FreeHands(wep)
	local lean, high, near, round = Keys(SLAM, t)
	high = Lift(ply, high)
	near = clamp(near, 0, 1)
	local w = T.Hump(t, 0, 0.16, 1.85, 0.45)
	local floor = ply:GetPos().z
	local kept = not free and T.KeepHands(ent, own, wep) or nil
	local calm = free and 1 or 0.6
	-- (raised fists or a knife are a stance that is bowed already)
	local d = s.neck - s.pelvis
	local bow = own and 0 or clamp(math.deg(math.atan2(d:Dot(f), d.z)) - 7, 0, 65) * w * 0.8
	local spot = ply:GetNWVector("hg_StompAt", ply:GetPos() + f * 18)
	-- over the spot: the hips a little behind it
	local over = spot - f * 7 - s.pelvis
	over.z = 0
	local far = over:Length()
	if far > 26 then over:Mul(26 / far) end
	-- the blow comes back up through both legs
	local hit = ply.hgKickHitAt and CurTime() - ply.hgKickHitAt or t > 1 and (t - 1) * 0.6 or -1
	local jolt = hit > 0 and hit < 0.6 and math.exp(-9 * hit) * sin(hit * 32) or 0

	T.TurnBone(ent, B .. "Pelvis", s.pelvis, r, (lean * 0.4 - 0.35 * round) * calm + bow * 0.3, 2 * jolt, over * near + UP * (high - 1.4 * jolt), nil, f, 1.5 * jolt)
	local waist = T.PosOf(ent, B .. "Spine1")
	if waist then T.TurnBone(ent, B .. "Spine1", waist, r, (lean * 0.33 - round * 0.4 - 5 * jolt) * calm + bow * 0.42, 0, ORIGIN) end
	local chest = T.PosOf(ent, B .. "Spine2")
	if chest then T.TurnBone(ent, B .. "Spine2", chest, r, (lean * 0.27 - round * 0.5 - 6 * jolt) * calm + bow * 0.28, 0, ORIGIN) end
	-- the eyes stay on what is under the feet
	local neck = T.PosOf(ent, B .. "Neck1")
	if neck then T.TurnBone(ent, B .. "Neck1", neck, r, (-lean * 0.4 + round * 0.35 + 9 * jolt) * calm - bow * 0.65, 0, ORIGIN) end
	if own then
		local x, y, z = SlamCam(ply, style, t)
		HoldNeck(ent, T, s.neck, f * x + r * y + UP * z, w)
	end

	if kept then T.PutHands(ent, kept) else SlamArms(ent, T, t, f, r, w, own, -2.5 * jolt) end
	SlamLeg(ent, T, "L", s, t, f, r, spot, floor, w)
	SlamLeg(ent, T, "R", s, t, f, r, spot, floor, w)
end
ST[13] = { pose = Slam, cam = SlamCam, last = 2.3 }

-- Wound up for it: side by side on both feet, lower and lower into the knees, the chest over them and
-- the arms out for balance, the heels coming off the floor as it gets near the end
function hg.StompChargePose(ent, ply, wep, st, s, w, T)
	local yaw = ply:EyeAngles().y
	local f, r = Dir(yaw), Dir(yaw - 90)
	local own, free = Own(ply), FreeHands(wep)
	local still = 1 - clamp((ply:GetVelocity():Length2D() - 12) / 40, 0, 1)
	st.still = Lerp(math.min(FrameTime() * 9, 1), st.still or still, still)
	still = 0.35 + 0.65 * st.still
	local sink, _, shake, breath = Stage(st, T)
	local deep = sink * (0.45 + 0.55 * T.Smooth(st.c)) * w * still
	local sway = sin(CurTime() * 2.9) * deep
	shake = shake * w
	local kept = not free and T.KeepHands(ent, own, wep) or nil
	local calm = free and 1 or 0.6
	local down = 12.5 * deep + 0.6 * breath * deep

	T.TurnBone(ent, B .. "Pelvis", s.pelvis, r, -13 * deep * calm, 0, UP * -down - f * (4.5 * deep) + r * (0.6 * sway + 0.18 * shake), nil, f, 0.8 * sway)
	local waist = T.PosOf(ent, B .. "Spine1")
	if waist then T.TurnBone(ent, B .. "Spine1", waist, r, (-11 * deep - 0.7 * shake) * calm, 0, ORIGIN, nil, f, -sway) end
	local chest = T.PosOf(ent, B .. "Spine2")
	if chest then T.TurnBone(ent, B .. "Spine2", chest, r, (-9 * deep + 1.2 * breath * deep) * calm, 0, ORIGIN, nil, f, 0.6 * shake) end
	local neck = T.PosOf(ent, B .. "Neck1")
	if neck then T.TurnBone(ent, B .. "Neck1", neck, r, 13 * deep * calm, 0, ORIGIN) end
	if own then HoldNeck(ent, T, s.neck, UP * -(3.8 * sink + 5 * sink * (0.35 + 0.65 * st.c)), w) end

	if kept then
		T.PutHands(ent, kept)
	else
		for _, side in ipairs({ "R", "L" }) do
			local o = side == "R" and 1 or -1
			local shoulder = T.PosOf(ent, B .. side .. "_UpperArm")
			if shoulder then
				-- held out beside them and a little ahead, the way anybody keeps their balance before a jump.
				-- They come up as it is wound up, and tip with the hips
				local c = T.Smooth(st.c)
				local wide = own and 0.6 or 1
				local to = shoulder + f * (7 + 3 * deep + (side == "L" and 2 or 0)) + r * (o * (5 + (5 + 4 * c) * deep) * wide)
					- UP * (17.5 - (4 + 4 * c) * deep + 0.4 * breath - o * 1.6 * sway) + r * (0.15 * shake)
				local up = IsValid(wep) and wep.GetFists and wep:GetFists() and own
				Fist(ent, T, side, to, r * (o * 0.8) - f * 0.35 - UP * 0.35, up and 0 or w)
			end
		end
	end

	local heel = 2.2 * T.Smooth((st.c - 0.6) / 0.4) * w * still + 0.3 * abs(shake)
	for _, side in ipairs({ "L", "R" }) do
		local o = side == "R" and 1 or -1
		local leg = s[side]
		local at = ply:GetPos() + r * (o * 6) + f * (side == "L" and 1.5 or -0.5)
		at.z = leg.foot.z
		local put = w * sink * st.still
		local foot = LerpVector(put, leg.foot, at) + UP * (heel * st.still + 2.4 * sin(clamp(put, 0, 1) * math.pi))
		hg.ReachLimb(ent, B .. side .. "_Thigh", B .. side .. "_Calf", B .. side .. "_Foot", foot, f + r * (o * 0.35), 0.998)
		if st.still > 0.5 then T.TurnFoot(ent, leg.bone, FootAngle(leg.ang, f, (f + r * (o * 0.25 * put) - UP * (0.12 * heel)):GetNormalized(), UP)) end
	end
end

-- { t, where the arm goes (left = above zero), how far, how high from the shoulder }: across the
-- body while it is wound up, then thrown open to the other side of the leg
local SWEEP_ARM = { { 0, 10, 11, -13 }, { 0.36, 44, 13, -7 }, { 0.68, 58, 14, -5 }, { 1, -30, 18, -5 }, { 1.22, -88, 20, 0 }, { 1.44, -92, 19, 1 }, { 1.76, -36, 14, -8 }, { 2.2, 0, 11, -13 } }

local function Sweep(ent, ply, wep, style, t)
	if t < 0 or t > 2.2 then return end
	local T = hg.PoseTools
	local s = Read(ent, T)
	if not s then return end
	local yaw = ply.hgKickYawNow or ply:EyeAngles().y
	local f, r = Dir(yaw), Dir(yaw - 90)
	local own, free = Own(ply), FreeHands(wep)
	local at, out, low, hips, bent = Keys(SWEEP, t)
	low, out, bent = clamp(low, 0, 1), clamp(out, 0, 1), max(bent, 2)
	-- the shoulders come after the hips, and the head hardly turns at all
	local _, _, _, chest = Keys(SWEEP, max(t - 0.11, 0))
	-- what it hit knocks back through the whole body
	local hit = ply.hgKickHitAt and CurTime() - ply.hgKickHitAt or -1
	local jolt = hit > 0 and hit < 0.6 and math.exp(-8 * hit) * sin(hit * 30) or 0
	at, hips = at + 7 * jolt, hips - 5 * jolt
	local floor = ply:GetPos().z
	local kept = not free and T.KeepHands(ent, own, wep) or nil
	local much = own and 0.62 or free and 1 or 0.7
	hips, chest = hips * much, chest * much * (free and 0.8 or 0.5)

	-- Down over the left heel, the back hung out to the left and behind, over the hand that
	-- carries it. The whole of it leans away from wherever the leg is just now
	local a = Dir(yaw - at)
	local side = (-r * 0.92 - f * 0.4):GetNormalized()
	local axis = side:Cross(UP)
	local hang = (own and 16 or 46 + 8 * sin(clamp((t - 0.7) / 0.7, 0, 1) * math.pi)) * low
	-- (somebody who crouches is bent forward: that is taken back first)
	local bow = 0
	do
		local n = T.PosOf(ent, B .. "Neck1")
		if n then local d = n - s.pelvis bow = clamp(math.deg(math.atan2(d:Dot(f), d.z)) - 6, 0, 60) * low * 0.8 end
	end
	-- (deepest as the leg goes by)
	local deep = T.Hump(t, 0.45, 0.4, 1.1, 0.4)
	local seat = Vector(s.L.foot.x, s.L.foot.y, floor + 14.5 - 2 * deep + 1.2 * jolt) - f * 5 + r * 2 - a * (2.6 * out)
	T.TurnBone(ent, B .. "Pelvis", s.pelvis, axis, -hang * 0.4, hips, (seat - s.pelvis) * low)
	local waist = T.PosOf(ent, B .. "Spine1")
	local lag = chest - hips
	if waist then
		T.TurnBone(ent, B .. "Spine1", waist, r, bow * 0.6, lag * 0.5, ORIGIN)
		T.TurnBone(ent, B .. "Spine1", waist, axis, -hang * 0.33, 0, ORIGIN)
	end
	local ribs = T.PosOf(ent, B .. "Spine2")
	if ribs then
		-- (curled in while it is wound up, thrown open by the swing)
		T.TurnBone(ent, B .. "Spine2", ribs, r, bow * 0.4 + (own and 0 or 7 * deep - 8 * (low - deep)), lag * 0.5, ORIGIN)
		T.TurnBone(ent, B .. "Spine2", ribs, axis, -hang * 0.27, 0, ORIGIN)
	end
	-- the left hand: put down once, on one spot of the floor, and left there until it pushes
	-- the body up again. The body goes to it, not the hand to the body
	local down = T.Hump(t, 0.06, 0.4, 1.36, 0.5)
	local spot = Vector(s.L.foot.x, s.L.foot.y, floor + 2) - r * 19 - f * 11.5
	local sl = T.PosOf(ent, B .. "L_UpperArm")
	if sl and not own then
		-- the back bends over it first
		for _ = 1, 2 do
			local d = spot - sl
			local short = d:Length() - 22
			if short <= 0 then break end
			local lean = min(short * 3.2, 24) * down
			T.TurnBone(ent, B .. "Spine1", T.PosOf(ent, B .. "Spine1"), axis, -lean, 0, ORIGIN)
			sl = T.PosOf(ent, B .. "L_UpperArm")
			hang = hang + lean * 0.9
		end
		-- and the hips give the rest, as far as there is room under them
		local d = spot - sl
		local short = d:Length() - 22
		if short > 0 then
			d = d:GetNormalized() * (min(short, 12) * down)
			local p = T.PosOf(ent, B .. "Pelvis")
			d.z = max(d.z, min(floor + 7 - p.z, 0))
			T.TurnBone(ent, B .. "Pelvis", p, UP, 0, 0, d)
		end
	end
	-- the eyes stay on whoever it is meant for
	local neck = T.PosOf(ent, B .. "Neck1")
	if neck then
		T.TurnBone(ent, B .. "Neck1", neck, axis, hang * (own and 0.66 or 0.9), clamp(-chest * 0.8, -48, 48), ORIGIN)
		T.TurnBone(ent, B .. "Neck1", neck, r, -bow * 0.5 - (own and 0 or 6 * deep) + 6 * jolt, 0, ORIGIN)
	end
	if own then
		local x, y, z = SweepCam(ply, style, t)
		HoldNeck(ent, T, s.neck, f * x + r * y + UP * z, low)
	end

	if kept then
		-- what is held stays in the right hand, the left one lets go of it
		for i = #kept, 1, -1 do if kept[i][1] == "L" then table.remove(kept, i) end end
		T.PutHands(ent, kept)
	end
	sl = T.PosOf(ent, B .. "L_UpperArm")
	local sr, hand = T.PosOf(ent, B .. "R_UpperArm"), T.PosOf(ent, B .. "L_Hand")
	if sl and hand then
		if own then
			-- (as far under your own shoulder as the arm goes)
			spot = s.neck - r * 17.5
			spot.z = floor + 2
		end
		-- (over the floor on its way there and back, not along it)
		local to = LerpVector(down, hand, spot) + (own and ORIGIN or -r * (4 * sin(down * math.pi)))
		to.z = max(to.z, floor + 2 + 2.5 * sin(down * math.pi))
		hg.ReachLimb(ent, B .. "L_UpperArm", B .. "L_Forearm", B .. "L_Hand", to, -f * 0.7 - r * 0.3 + UP * 0.1, 0.995)
		local b = ent:LookupBone(B .. "L_Hand")
		local m = b and ent:GetBoneMatrix(b)
		if m and down > 0.05 then
			-- flat on it, the fingers spread and away from the body
			m:SetAngles(LerpAngle(down, m:GetAngles(), hg.FracHands.PalmAngle((-r * 0.8 + f * 0.6):GetNormalized(), -UP)))
			hg.bone_apply_matrix(ent, b, m)
			if hg.FracHands.Fingers and ent == ply then hg.FracHands.Fingers(ply, "L", { -5, -7, -4, w = down, spread = { 9, 3, -4, -10 } }) end
		end
	end
	-- the right arm goes against the leg: that is what turns the hips
	if free and sr then
		local way, far, high = Keys(SWEEP_ARM, t)
		if own then way, far, high = way * 0.6, far * 0.85, min(high, -2) end
		local d = Dir(yaw + way)
		Fist(ent, T, "R", sr + d * far + UP * (high + 2 * jolt), r * 0.5 - UP - d * 0.5, T.Hump(t, 0, 0.3, 1.6, 0.6))
	end

	-- the left leg folded under it. It turns with the hips on the ball of the foot, the heel
	-- goes round that
	local turned = (14 + hips * 0.72) * low
	local rise = 24 * low + 8 * deep
	local ball = s.L.foot + f * 5
	local td = Dir(yaw + turned)
	local ankle = ball - td * (5 * cos(rad(rise))) + UP * (5 * sin(rad(rise)))
	Leg(ent, "L", ankle, Dir(yaw + 20 + turned * 0.7) + UP * 0.25, low, 40)
	T.TurnFoot(ent, s.L.bone, FootAngle(s.L.ang, f, (td * cos(rad(rise)) - UP * sin(rad(rise))):GetNormalized(), UP))

	-- The leg along the floor: the knee looks where it is going, the shin trails after it
	local hip = T.PosOf(ent, B .. "R_Thigh")
	if not hip then return end
	local travel = Dir(yaw - at + 90)
	local swing = T.Hump(t, 0.26, 0.4, 1.2, 0.4)
	local h = floor + 4
	local th, sh = s.R.thigh, s.R.shin
	local long = math.sqrt(th * th + sh * sh + 2 * th * sh * cos(rad(bent)))
	local flat = math.sqrt(max(min(long, s.R.len * 0.994) ^ 2 - (hip.z - h) ^ 2, 100))
	local far = hip + a * flat
	far.z = h
	local gone = T.Smooth(out)
	local foot = LerpVector(gone, s.R.foot, far)
	-- picked up on the way out and on the way home, low over the floor in between
	foot.z = max(foot.z, h - 1) + 5 * sin(gone * math.pi)
	Leg(ent, "R", foot, LerpVector(swing, UP * 0.9 + a * 0.25 + f * 0.6, travel + UP * 0.3), T.Smooth(out / 0.4), 115)
	-- the foot hooked, the instep in front, its outer edge along the floor
	local toe = LerpVector(swing, (a * 0.4 + f * 0.6 + UP * 0.3 * out), (travel * 0.72 + a * 0.55 + UP * 0.22))
	local top = LerpVector(swing, UP * 0.9 - a * 0.25, (travel * 0.55 - a * 0.7 + UP * 0.4))
	T.TurnFoot(ent, s.R.bone, FootAngle(s.R.ang, f, LerpVector(gone, f, toe:GetNormalized()):GetNormalized(), LerpVector(gone, UP, top:GetNormalized()):GetNormalized()))
end
ST[9] = { pose = Sweep, cam = SweepCam, last = 2.2 }

hg.KickKit = { Read = Read, FootAngle = FootAngle, HoldNeck = HoldNeck, Fist = Fist, Guard = Guard, FreeHands = FreeHands, Keys = Keys, Leg = Leg, Dir = Dir, Own = Own }

---------------------------------------------------------------------------
-- how far it is, under the crosshair
---------------------------------------------------------------------------
local shown, word, kind, pick = 0, nil, nil, {}
local NAMES = { kick = "KICK", side = "SIDE KICK", round = "ROUNDHOUSE", hook = "SPINNING HOOK KICK", axe = "AXE KICK", stomp = "STOMP", slam = "TWO-FOOT STOMP",
	fly = "FLYING TWO-FOOT KICK", flyround = "FLYING ROUNDHOUSE", flyhook = "FLYING HOOK KICK" }
local KEYS = { { "W", "side", 0 }, { "A / D", "hook", 1 }, { "S", "axe", 2 }, { "SPACE", "in the air" } }

-- a bar with slanted ends
local function Slab(x, y, w, h, cut)
	surface.DrawPoly({ { x = x + cut, y = y }, { x = x + w, y = y }, { x = x + w - cut, y = y + h }, { x = x, y = y + h } })
end

hook.Add("HUDPaint", "hg_kick_charge", function()
	local K, KC = hg.Kit, hg.KickCharge
	local ply = LocalPlayer()
	local c = K and KC and IsValid(ply) and ply:Alive() and hg.Tip("kick") and KC.Of(ply)
	-- kicks in the air belong to the brawler: nobody else gets to see one offered
	if c and not ply:IsOnGround() and not KC.Brawler(ply) then c = nil end
	shown = math.Approach(shown, c and 1 or 0, FrameTime() * (c and 5 or 7))
	if shown <= 0 then kind = nil return end
	local on = c and true or false
	if not c then c = ply.hgKickWind and ply.hgKickWind.c or 0 end
	local T = hg.PoseTools
	local ease = T and T.Smooth(shown) or shown
	local a = ease * 255
	local U = K.U
	local x, y, w, h = ScrW() / 2, ScrH() / 2 + U(100) + U(8) * (1 - ease), U(214) * (0.9 + 0.1 * ease), U(7)
	if on then
		local now = c < KC.LEAST and ply:IsOnGround() and "kick" or KC.Kind(ply, c)
		if now ~= kind then kind = now word = K.Dec(NAMES[now] or now, 0, 0.28) end
	end
	local full = c >= 1
	local jx = full and math.sin(CurTime() * 60) * U(1) or 0
	draw.SimpleText(K.DecText(word), "FracK_Small", x + jx + 1, y - U(1), Color(0, 0, 0, a * 0.8), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
	draw.SimpleText(K.DecText(word), "FracK_Small", x + jx, y - U(2), full and Color(236, 92, 74, a) or Color(230, 222, 208, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)

	-- the bar: filled from the left, dark red to bright, a hair of light on its front edge
	draw.NoTexture()
	local by = y + U(4)
	surface.SetDrawColor(0, 0, 0, a * 0.62)
	Slab(x - w / 2 - 2, by - 2, w + 4, h + 4, U(5) + 1)
	surface.SetDrawColor(52, 46, 42, a * 0.7)
	Slab(x - w / 2, by, w, h, U(5))
	local fill = max(w * c, U(6))
	surface.SetDrawColor(Lerp(c, 150, 206), Lerp(c, 138, 40), Lerp(c, 122, 32), a)
	Slab(x - w / 2 + jx, by, fill, h, U(5))
	surface.SetDrawColor(255, 236, 214, a * (0.55 + 0.45 * (full and abs(sin(CurTime() * 9)) or 0)))
	Slab(x - w / 2 + jx + fill - U(6), by, U(6), h, U(5))
	-- where it becomes something else
	for _, at in ipairs({ KC.LEAST, 0.6 }) do
		surface.SetDrawColor(12, 10, 9, a * 0.75)
		surface.DrawRect(x - w / 2 + w * at, by, 1, h)
	end

	-- what the keys make of it, the chosen one lit
	if KC.Stomping(ply) and ply:IsOnGround() then return end
	surface.SetFont("FracK_Hint")
	local total, parts = 0, {}
	for i, key in ipairs(KEYS) do
		if (key[3] ~= 1 or KC.CanSpin(ply)) and (key[3] or KC.Brawler(ply)) then
			local kw, tw = surface.GetTextSize(key[1]), surface.GetTextSize(key[2])
			parts[#parts + 1] = { key, kw, tw, i }
			total = total + kw + tw + U(18)
		end
	end
	local px, py = x - (total - U(12)) / 2, by + h + U(7)
	local sel = ply:GetNWInt("hg_KickSel", 0)
	for _, p in ipairs(parts) do
		local key, kw, tw, i = p[1], p[2], p[3], p[4]
		local lit = key[3] == sel or not key[3] and not ply:IsOnGround()
		pick[i] = Lerp(min(FrameTime() * 14, 1), pick[i] or 0, lit and 1 or 0)
		local v = pick[i]
		local alpha = a * (0.42 + 0.58 * v)
		draw.SimpleText(key[1], "FracK_Hint", px + 1, py + 1, Color(0, 0, 0, alpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(key[1], "FracK_Hint", px, py, Color(236, Lerp(v, 220, 110), Lerp(v, 204, 88), alpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(key[2], "FracK_Hint", px + kw + U(5), py, Color(196, 188, 176, alpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		px = px + kw + tw + U(18)
	end
end)