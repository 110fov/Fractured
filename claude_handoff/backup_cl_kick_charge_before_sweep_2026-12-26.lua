-- The bodies of the charged kicks and of the leg sweep (sh_kick_charge.lua).
--
-- Charging: a fighting stance, side on with the right foot behind, fists at the chin, sinking
-- deeper; near the end the weight goes onto the left leg and the right knee is drawn up to
-- the side with the heel at the seat, and held there shaking.
-- Side kick (10): the hips turn all the way over and the heel is driven straight out.
-- Roundhouse (12): the left foot turns, the knee comes round first and the shin whips after
-- it at the height of a head, the body laid away from it and one arm thrown back.
-- Spinning hook kick (11): the back is turned, the head whips round first, the leg comes
-- after it nearly straight and hooks through with the heel.
-- Sweep (9): the left hand flat on the floor, the body hanging over it, the right leg swept
-- along the floor in one arc.
-- t = 1 is the moment it hits, as in cl_kick_pose.lua.
hg = hg or {}
hg.KickStyles = hg.KickStyles or {}
local ST = hg.KickStyles

local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local ORIGIN = Vector()
local sin, cos, rad, clamp, max, min = math.sin, math.cos, math.rad, math.Clamp, math.max, math.min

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
	-- on the move the legs walk: no stance, and nobody hops along on one leg
	st.go = Lerp(math.min(FrameTime() * 9, 1), st.go or 0, clamp((ply:GetVelocity():Length2D() - 12) / 40, 0, 1))
	local still = 1 - st.go
	sink, knee, shake = sink * w, knee * w * still, shake * w
	local set = sink * still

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
	local lfoot, lf, lyaw = Foot("L", 6.5, -4.2)
	local rfoot, rf, ryaw = Foot("R", -11.5, 5.5)
	s.L.foot = lfoot

	-- side on and low, the weight on the back leg; then up onto the left one, the hip turned in
	local by = (-36 * set * (1 - knee) + 34 * knee) * much
	local lean = -3 * sink * (1 - knee) + 13 * knee
	local tip = 2 * set * (1 - knee) + 12 * knee
	local shift = LerpVector(knee, (f * -2.6 + r * 0.6) * set - UP * ((4.2 + 0.45 * breath) * sink), Over(s, f, r, by, lean * 0.6, tip * 0.6, 1.2 - 0.4 * breath))
	shift = shift + r * (0.22 * shake)
	local kept = not free and T.KeepHands(ent, own, wep) or nil
	T.TurnBone(ent, B .. "Pelvis", s.pelvis, r, lean * 0.6, by, shift, nil, f, tip * 0.6)
	local waist = T.PosOf(ent, B .. "Spine1") or s.pelvis
	T.TurnBone(ent, B .. "Spine1", waist, r, lean * 0.2 - 4 * sink, -by * 0.2 - 3 * set * (1 - knee), ORIGIN, nil, f, -tip * 0.35 + 0.6 * shake)
	local chest = T.PosOf(ent, B .. "Spine2")
	if chest then T.TurnBone(ent, B .. "Spine2", chest, r, -4 * sink, -by * 0.2 - 4 * set * (1 - knee), ORIGIN) end
	local neck = T.PosOf(ent, B .. "Neck1")
	-- the chin down, the eyes on them
	if neck then T.TurnBone(ent, B .. "Neck1", neck, r, -lean * 0.7 + 4 * sink, -by * 0.6 + 7 * set * (1 - knee), ORIGIN, nil, f, -tip * 0.5) end
	if own then HoldNeck(ent, T, s.neck, UP * (-3.6 * sink * (1 - 0.7 * knee)), w) end
	if kept then
		T.PutHands(ent, kept)
	else
		local hr, hl = Guard(ent, T, f, r)
		if hr then
			local fists = IsValid(wep) and wep.GetFists and wep:GetFists() and own
			local a = fists and 0 or w
			-- (the right arm goes out and down a little to balance the leg)
			Fist(ent, T, "R", hr - f * (2 * sink) + UP * (0.4 * breath) + r * (0.2 * shake) + (r * 5 - UP * 5 - f * 3) * knee, r * 0.6 - UP, a)
			Fist(ent, T, "L", hl + UP * (0.3 * breath), -r * 0.5 - UP, a)
		end
	end

	-- the legs
	hg.ReachLimb(ent, B .. "L_Thigh", B .. "L_Calf", B .. "L_Foot", s.L.foot, lf - Dir(lyaw - 90) * 0.2)
	T.TurnFoot(ent, s.L.bone, FootAngle(s.L.ang, f, Dir(Lerp(set, yaw, lyaw + 10 + 40 * knee)), UP))
	local hip = T.PosOf(ent, B .. "R_Thigh")
	if not hip then return end
	-- drawn up to the side, the shin folded under it with the heel at the seat
	local a = Dir(yaw - 42)
	local back = Dir(yaw - 42 - 90)
	local raise, bend = rad(84 + 3 * breath + 2 * shake), rad(122)
	local thigh = a * sin(raise) - UP * cos(raise)
	local fold = (back * 0.75 - UP * 0.65):GetNormalized()
	local shin = (thigh * cos(bend) + fold * sin(bend)):GetNormalized()
	local up = hip + thigh * s.R.thigh + shin * s.R.shin
	local foot = LerpVector(knee, rfoot, up) + UP * (2 * sin(knee * math.pi))
	hg.ReachLimb(ent, B .. "R_Thigh", B .. "R_Calf", B .. "R_Foot", foot, LerpVector(knee, rf + Dir(ryaw - 90) * 0.5, a + UP * 0.8), 0.998)
	local toe = LerpVector(knee, Dir(Lerp(set, yaw, ryaw - 44)), (shin + a * 0.35):GetNormalized()):GetNormalized()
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
	knee = knee * (1 - (st.go or 0))
	local r = Angle(0, ply:EyeAngles().y, 0):Right()
	view.origin = view.origin + (UP * (-3.8 * sink * (1 - 0.7 * knee) + 0.3 * breath * sink + 0.12 * shake) + r * (1.4 * sink * (1 - knee) - 2.4 * knee)) * mul
	view.angles = Angle(view.angles.p + (0.8 * sink + 0.25 * shake) * mul, view.angles.y + (1.4 * sink * (1 - knee) - 1.2 * knee) * mul,
		view.angles.r + (1.4 * sink * (1 - knee) - 3.6 * knee + 0.35 * shake) * mul)
	view.fov = (view.fov or 90) - (4 * sink + 6 * st.c) * mul
end

---------------------------------------------------------------------------
-- the side kick and the roundhouse: the same body, other numbers
---------------------------------------------------------------------------
-- hips: { t, how far round to the left, laid back, over to the left, how far they sink }
-- chest: { t, how far it is ahead of the hips (left), laid back, how far the arms are open }
local SIDE = {
	hips = { { 0, 0, 0, 0, 0 }, { 0.32, 22, -5, 3, 2.2 }, { 0.6, 58, 10, 5, 0.5 }, { 0.84, 80, 30, 7, 0 }, { 1, 90, 41, 8, -0.2 }, { 1.18, 88, 37, 7, 0.4 }, { 1.55, 52, 13, 3, 1.5 }, { 1.92, 12, 1, 0, 1.7 }, { 2.3, 0, 0, 0, 0 } },
	chest = { { 0, 0, 0, 0 }, { 0.35, -8, 0, 0.2 }, { 0.7, -16, 0, 0.5 }, { 1, -30, 2, 1 }, { 1.2, -28, 2, 0.9 }, { 1.6, -10, 0, 0.3 }, { 2.3, 0, 0, 0 } },
	thrust = 5, last = 2.3,
}
-- leg: { t, where the thigh points (right), how far it is raised, how far the knee is bent }
local ROUND = {
	hips = { { 0, 0, 0, 0, 0 }, { 0.26, -12, -3, 3, 2.4 }, { 0.54, 30, 8, 9, 0.6 }, { 0.8, 74, 25, 13, 0 }, { 1, 98, 35, 14, -0.3 }, { 1.2, 112, 31, 12, 0.4 }, { 1.55, 66, 11, 6, 1.5 }, { 1.88, 18, 1, 0, 1.8 }, { 2.3, 0, 0, 0, 0 } },
	chest = { { 0, 0, 0, 0 }, { 0.3, -15, 0, 0.1 }, { 0.6, 14, 0, 0.3 }, { 0.84, 4, 2, 0.8 }, { 1, -18, 3, 1 }, { 1.25, -30, 2, 0.9 }, { 1.6, -10, 0, 0.35 }, { 2.3, 0, 0, 0 } },
	leg = { { 0, 24, 0, 0 }, { 0.3, 64, 24, 66 }, { 0.56, 68, 66, 116 }, { 0.78, 44, 98, 112 }, { 0.9, 20, 112, 62 }, { 1, 0, 121, 5 }, { 1.12, -16, 117, 12 }, { 1.36, -32, 84, 84 }, { 1.68, -8, 36, 60 }, { 2.05, 10, 0, 0 } },
	thrust = 2, last = 2.3,
}

local function StrikeCam(ply, style, t)
	local T = hg.PoseTools
	local by, lean, tip, squat = Keys(style.hips, t)
	local shock = t > 1 and math.exp(-9 * (t - 1)) * sin((t - 1) * 24) or 0
	return -0.14 * lean - 1.6 * shock, -0.05 * lean - 0.06 * tip, -0.035 * lean - 0.9 * squat - 0.4 * shock, -0.05 * lean + 1.1 * squat - 2.6 * shock,
		0.03 * by, -0.2 * lean - 0.25 * tip + 1.6 * shock, 0.15 * lean - 1.2 * squat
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
			local far = style.leg and sr + cr * 8 - cf * 9 - UP * 14 or sr + f * 5 + cr * 3 - UP * 17
			local bend = cr * 0.7 - UP * 0.5 - cf * 0.4
			-- (through your own eyes the sleeve would be all you see)
			if own then far, bend = sr - UP * 21 + r * 3 - f * 6, r - f * 0.8 end
			Fist(ent, T, "R", LerpVector(open, hr, far), LerpVector(open, r * 0.7 - UP, bend), w)
			Fist(ent, T, "L", hl - UP * (1.5 * open), -cr * 0.6 - UP, w)
		end
	end

	-- the left foot turns on its ball until the heel points at them
	local ball = T.Hump(t, 0.24, 0.3, 1.2, 0.45)
	local lyaw = yaw + (by * 1.25 + 14) * w
	hg.ReachLimb(ent, B .. "L_Thigh", B .. "L_Calf", B .. "L_Foot", s.L.foot + UP * (1.3 * ball), Dir(yaw + by * 0.95 * w))
	T.TurnFoot(ent, s.L.bone, FootAngle(s.L.ang, f, (Dir(lyaw) - UP * (0.26 * ball)):GetNormalized(), UP))

	-- the right leg
	local hip = T.PosOf(ent, B .. "R_Thigh")
	if not hip then return end
	local foot, pole, toe, top, lifted
	if style.leg then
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
	else
		lifted = T.Hump(t, 0, 0.5, 1.42, 0.84)
		local throw = clamp((t - 0.6) / 0.4, 0, 1)
		local out = throw * throw * (1.7 - 0.7 * throw) * (1 - T.Ease((t - 1.12) / 0.52))
		local e = rad(clamp(9 - pitch * 0.9, -34, 30))
		-- drawn up in front of the chest with the sole at them, then straight out
		local full = hip + (f * cos(e) + UP * sin(e)) * (s.R.len * 0.99)
		local near = hip + f * (s.R.len * 0.36) - r * 1.5 + UP * (s.R.len * 0.06)
		foot = LerpVector(out, near, full)
		pole = UP * 0.75 - r * 0.75
		toe, top = -r + UP * 0.12, -f + UP * 0.25
	end
	foot = LerpVector(T.Ease(lifted / 0.5), s.R.foot, foot)
	hg.ReachLimb(ent, B .. "R_Thigh", B .. "R_Calf", B .. "R_Foot", foot, LerpVector(lifted, f + r * 0.3, pole), 0.998)
	T.TurnFoot(ent, s.R.bone, FootAngle(s.R.ang, f, LerpVector(lifted, f, toe:GetNormalized()):GetNormalized(), LerpVector(lifted, UP, top:GetNormalized()):GetNormalized()))
end
SIDE.pose, SIDE.cam = Strike, StrikeCam
ROUND.pose, ROUND.cam = Strike, StrikeCam
ST[10] = SIDE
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
-- { t, where the leg points (right = above zero), how far it is out, how far the body is down }
local SWEEP = { { 0, 22, 0, 0 }, { 0.3, 62, 0.3, 0.55 }, { 0.62, 100, 0.95, 1 }, { 0.8, 88, 1, 1 }, { 1, 18, 1, 1 }, { 1.16, -36, 1, 1 }, { 1.34, -56, 0.86, 0.92 }, { 1.68, -28, 0.3, 0.45 }, { 2.2, 6, 0, 0 } }

local function SweepCam(ply, style, t)
	local at, _, low = Keys(SWEEP, t)
	return -2.5 * low, -5.5 * low, -7 * low, 7 * low, at * 0.12 * low, -9 * low - at * 0.03 * low, 6 * low
end

local function Sweep(ent, ply, wep, style, t)
	if t < 0 or t > 2.2 then return end
	local T = hg.PoseTools
	local s = Read(ent, T)
	if not s then return end
	local yaw = ply.hgKickYawNow or ply:EyeAngles().y
	local f, r = Dir(yaw), Dir(yaw - 90)
	local own, free = Own(ply), FreeHands(wep)
	local at, out, low = Keys(SWEEP, t)
	low, out = clamp(low, 0, 1), clamp(out, 0, 1)
	local floor = ply:GetPos().z
	local kept = not free and T.KeepHands(ent, own, wep) or nil

	-- down over the left heel, the whole back hung out to the left and behind, over the hand
	-- that carries it; the hips are dragged round after the leg
	local side = (-r * 0.92 - f * 0.4):GetNormalized()
	local axis = side:Cross(UP)
	local hang = (own and 16 or 50) * low
	local hips = -at * 0.46 * low
	if own then hips = -at * 0.4 * low end
	-- (somebody who crouches is bent forward: that is taken back first)
	local bow = 0
	do
		local n = T.PosOf(ent, B .. "Neck1")
		if n then local d = n - s.pelvis bow = clamp(math.deg(math.atan2(d:Dot(f), d.z)) - 6, 0, 60) * low * 0.85 end
	end
	local seat = Vector(s.L.foot.x, s.L.foot.y, floor + 13) - f * 6 + r * 2
	T.TurnBone(ent, B .. "Pelvis", s.pelvis, axis, -hang * 0.42, hips, (seat - s.pelvis) * low)
	local waist = T.PosOf(ent, B .. "Spine1")
	if waist then
		T.TurnBone(ent, B .. "Spine1", waist, r, bow * 0.6, -hips * 0.4, ORIGIN)
		T.TurnBone(ent, B .. "Spine1", waist, axis, -hang * 0.33, 0, ORIGIN)
	end
	local chest = T.PosOf(ent, B .. "Spine2")
	if chest then
		T.TurnBone(ent, B .. "Spine2", chest, r, bow * 0.4, -hips * 0.35, ORIGIN)
		T.TurnBone(ent, B .. "Spine2", chest, axis, -hang * 0.25, 0, ORIGIN)
	end
	-- the left hand: put down once, on one spot of the floor, and left there until it pushes
	-- the body up again. The body goes to it, not the hand to the body
	local down = T.Hump(t, 0.08, 0.4, 1.3, 0.5)
	local spot = Vector(s.L.foot.x, s.L.foot.y, floor + 2) - r * 21 - f * 13
	local sl = T.PosOf(ent, B .. "L_UpperArm")
	if sl and not own then
		local d = spot - sl
		local short = d:Length() - 22.5
		if short > 0 then T.TurnBone(ent, B .. "Pelvis", s.pelvis, UP, 0, 0, d:GetNormalized() * (min(short, 9) * down)) end
	end
	-- the eyes stay on whoever it is meant for
	local neck = T.PosOf(ent, B .. "Neck1")
	if neck then
		T.TurnBone(ent, B .. "Neck1", neck, axis, hang * 0.62, -hips * 0.25, ORIGIN)
		T.TurnBone(ent, B .. "Neck1", neck, r, -bow * 0.5, 0, ORIGIN)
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
			spot = sl - r * 5 + f * 5
			spot.z = floor + 2
		end
		-- (over the floor on its way there, not through it)
		local to = LerpVector(down, hand, spot)
		to.z = max(to.z, floor + 2)
		hg.ReachLimb(ent, B .. "L_UpperArm", B .. "L_Forearm", B .. "L_Hand", to, -f * 0.7 - r * 0.3 + UP * 0.1, 0.995)
		local b = ent:LookupBone(B .. "L_Hand")
		local m = b and ent:GetBoneMatrix(b)
		if m and down > 0.05 then
			-- flat on it, the fingers spread and away from the body
			m:SetAngles(LerpAngle(down, m:GetAngles(), hg.FracHands.PalmAngle((-r * 0.8 + f * 0.6):GetNormalized(), -UP)))
			hg.bone_apply_matrix(ent, b, m)
			if hg.FracHands.Fingers and ent == ply then hg.FracHands.Fingers(ply, "L", { -5, -7, -4, w = down, spread = 9 }) end
		end
	end
	-- the right arm is carried low and open and swings against the leg
	if free and sr then
		local a = Dir(yaw + 24 - 58 * T.Smooth((t - 0.72) / 0.5))
		local reach = (own and 15 or 13) + 3 * sin(clamp((t - 0.7) / 0.6, 0, 1) * math.pi)
		Fist(ent, T, "R", sr + a * reach - UP * (own and 3 or 7), r * 0.7 - UP * 0.8, low)
	end

	-- the left leg folded under it, up on the ball of the foot, turning with the hips
	hg.ReachLimb(ent, B .. "L_Thigh", B .. "L_Calf", B .. "L_Foot", s.L.foot + UP * (2 * low), Dir(yaw + 24 + hips * 0.4) + UP * 0.25)
	T.TurnFoot(ent, s.L.bone, FootAngle(s.L.ang, f, (Dir(yaw + (26 + hips * 0.5) * low) - UP * (0.45 * low)):GetNormalized(), UP))

	-- the leg along the floor
	local hip = T.PosOf(ent, B .. "R_Thigh")
	if not hip then return end
	local a = Dir(yaw - at)
	local travel = Dir(yaw - at + 90)
	local h = floor + 4.2
	local flat = math.sqrt(max((s.R.len * 0.992) ^ 2 - (hip.z - h) ^ 2, 100))
	local far = hip + a * flat
	far.z = h
	local foot = LerpVector(T.Smooth(out), s.R.foot, far)
	foot.z = max(foot.z, h - 1 + 3 * sin(clamp(out, 0, 1) * math.pi))
	hg.ReachLimb(ent, B .. "R_Thigh", B .. "R_Calf", B .. "R_Foot", foot, UP + f * (0.8 * (1 - out)) + travel * 0.25, 0.998)
	-- the instep leads, the foot hooked
	local toe = LerpVector(out, f, (a * 0.3 + travel * 0.6 + UP * 0.7)):GetNormalized()
	T.TurnFoot(ent, s.R.bone, FootAngle(s.R.ang, f, toe, LerpVector(out, UP, (-a + UP * 0.6)):GetNormalized()))
end
ST[9] = { pose = Sweep, cam = SweepCam, last = 2.2 }

---------------------------------------------------------------------------
-- how far it is, under the crosshair
---------------------------------------------------------------------------
local shown, word, kind = 0, nil, nil
hook.Add("HUDPaint", "hg_kick_charge", function()
	local K, KC = hg.Kit, hg.KickCharge
	local ply = LocalPlayer()
	local c = K and KC and IsValid(ply) and ply:Alive() and KC.Of(ply)
	shown = math.Approach(shown, c and 1 or 0, FrameTime() * (c and 5 or 7))
	if shown <= 0 then kind = nil return end
	if not c then c = ply.hgKickWind and ply.hgKickWind.c or 0 end
	local a = shown * 255
	local U = K.U
	local x, y, w = ScrW() / 2, ScrH() / 2 + U(96), U(190)
	local spin = (ply:KeyDown(IN_MOVELEFT) or ply:KeyDown(IN_MOVERIGHT)) and KC.CanSpin(ply)
	local now = c < KC.LEAST and "KICK" or spin and "SPINNING HOOK KICK" or c >= KC.FULL and "ROUNDHOUSE" or "SIDE KICK"
	if now ~= kind then kind = now word = K.Dec(now, 0, 0.28) end
	local full = c >= 1
	local jx = full and math.sin(CurTime() * 60) * U(1) or 0
	draw.SimpleText(K.DecText(word), "FracK_Small", x + jx + 1, y + 1, Color(0, 0, 0, a * 0.8), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
	draw.SimpleText(K.DecText(word), "FracK_Small", x + jx, y, Color(230, 222, 208, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
	-- a worn strip that fills from the middle
	surface.SetDrawColor(0, 0, 0, a * 0.55)
	surface.DrawRect(x - w / 2 - 1, y + U(5) - 1, w + 2, U(4) + 2)
	local red = Lerp(c, 0, 1)
	surface.SetDrawColor(Lerp(red, 205, 190), Lerp(red, 196, 34), Lerp(red, 180, 28), a)
	surface.DrawRect(x - w / 2 * c + jx, y + U(5), w * c, U(4))
	surface.SetDrawColor(230, 222, 208, a * 0.5)
	local least = w / 2 * KC.LEAST
	surface.DrawRect(x - least, y + U(3), 1, U(8))
	surface.DrawRect(x + least, y + U(3), 1, U(8))
end)