-- The bodies of the charged kicks and of the leg sweep (sh_kick_charge.lua).
--
-- Charging: sunk into the back leg with the hips wound up, fists at the chin; past half way
-- the weight goes over to the left leg and the right knee is drawn up and held there.
-- Side kick (10): the hips come all the way round and the heel is driven out from the hip.
-- Spinning hook kick (11): the back is turned, the head whips round first, the leg comes
-- after it nearly straight and hooks through with the heel.
-- Sweep (9): down on the left hand, the right leg swept along the floor in one arc.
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

local function Stage(st, T)
	local c = st.c
	local sink = T.Smooth(c / 0.34)
	local knee = T.Ease((c - 0.5) / 0.36)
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
	sink, knee, shake = sink * w, knee * w, shake * w

	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	local own, free = Own(ply), FreeHands(wep)
	local much = free and 1 or 0.5

	-- wound up away from it, then round to the front with the knee
	local yaw = (-30 * sink * (1 - knee) + 26 * knee) * much
	local lean = (-7 * sink * (1 - knee) + 13 * knee) * much
	local tip = (4 * sink + 8 * knee) * much
	local over = LerpVector(knee, r * (2.6 * sink), -r * 3.4 + f * 0.5)
	local down = 5.4 * sink * (1 - 0.75 * knee) + 0.5 * breath * sink
	local kept = not free and T.KeepHands(ent, own, wep) or nil
	T.TurnBone(ent, B .. "Pelvis", s.pelvis, r, lean * 0.5, yaw, over - UP * down + r * (0.25 * shake), nil, f, tip)
	local waist = T.PosOf(ent, B .. "Spine1") or s.pelvis
	T.TurnBone(ent, B .. "Spine1", waist, r, lean * 0.2 - 5 * sink, -yaw * 0.2 - 9 * sink * (1 - knee), ORIGIN, nil, f, -tip * 0.4 + 0.6 * shake)
	local chest = T.PosOf(ent, B .. "Spine2")
	if chest then T.TurnBone(ent, B .. "Spine2", chest, r, -4 * sink, -yaw * 0.25 - 6 * sink * (1 - knee), ORIGIN) end
	local neck = T.PosOf(ent, B .. "Neck1")
	if neck then T.TurnBone(ent, B .. "Neck1", neck, r, -lean * 0.6 + 9 * sink, -yaw * 0.5 + 13 * sink * (1 - knee), ORIGIN, nil, f, -tip * 0.6) end
	if own then HoldNeck(ent, T, s.neck, UP * (-down * 0.8), w) end
	if kept then
		T.PutHands(ent, kept)
	else
		local hr, hl = Guard(ent, T, f, r)
		if hr then
			local fists = IsValid(wep) and wep.GetFists and wep:GetFists() and own
			local a = fists and 0 or w
			Fist(ent, T, "R", hr - f * (2 * sink) + UP * (0.4 * breath) + r * (0.2 * shake), r * 0.5 - UP, a)
			Fist(ent, T, "L", hl + UP * (0.3 * breath), -r * 0.5 - UP, a)
		end
	end

	-- the legs: both knees bent, then the right one drawn up to the side
	hg.ReachLimb(ent, B .. "L_Thigh", B .. "L_Calf", B .. "L_Foot", s.L.foot, f - r * 0.35)
	T.TurnFoot(ent, s.L.bone, FootAngle(s.L.ang, f, Dir(flat.y + 26 * sink), UP))
	local hip = T.PosOf(ent, B .. "R_Thigh")
	local up = hip and hip + f * (s.R.len * 0.3) + r * 2.5 - UP * (s.R.len * 0.34) + UP * (0.4 * shake + 0.5 * breath * knee)
	local foot = up and LerpVector(knee, s.R.foot + UP * (1.2 * sink * (1 - knee)), up) or s.R.foot
	hg.ReachLimb(ent, B .. "R_Thigh", B .. "R_Calf", B .. "R_Foot", foot, f + r * Lerp(knee, 0.35, 0.8) + UP * (1.1 * knee), 0.998)
	local toe = LerpVector(knee, Dir(flat.y - 34 * sink), (f * 0.55 - r * 0.35 + UP * 0.75)):GetNormalized()
	T.TurnFoot(ent, s.R.bone, FootAngle(s.R.ang, f, toe, LerpVector(knee, UP, (UP - f * 0.6)):GetNormalized()))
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
	local r = Angle(0, ply:EyeAngles().y, 0):Right()
	view.origin = view.origin + (UP * (-4.4 * sink * (1 - 0.7 * knee) + 0.3 * breath * sink + 0.12 * shake) + r * (1.8 * sink * (1 - knee) - 2.2 * knee)) * mul
	view.angles = Angle(view.angles.p + (0.8 * sink + 0.25 * shake) * mul, view.angles.y + (1.6 * sink * (1 - knee) - 1.2 * knee) * mul,
		view.angles.r + (1.6 * sink * (1 - knee) - 3.4 * knee + 0.35 * shake) * mul)
	view.fov = (view.fov or 90) - (4 * sink + 6 * st.c) * mul
end

---------------------------------------------------------------------------
-- the side kick
---------------------------------------------------------------------------
-- (posed like the others, only more of it)
ST[10] = { lean = 54, stand = 0.968, rise = 6, turn = 66, thrust = 9, roll = 27, foot = 84, arms = "side", heel = true }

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
	local yaw = ply:EyeAngles().y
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
local SWEEP = { { 0, 24, 0, 0 }, { 0.3, 70, 0.25, 0.55 }, { 0.62, 104, 0.92, 1 }, { 0.8, 80, 1, 1 }, { 1, 6, 1, 1 }, { 1.2, -62, 1, 0.96 }, { 1.42, -84, 0.7, 0.8 }, { 1.75, -36, 0.25, 0.4 }, { 2.3, 8, 0, 0 } }

local function SweepCam(ply, style, t)
	local T = hg.PoseTools
	local at, _, low = T.Along(SWEEP, t)
	return -2 * low, -4.5 * low, -5.5 * low, 7 * low, at * 0.13 * low, -9 * low - at * 0.03 * low, 6 * low
end

local function Sweep(ent, ply, wep, style, t)
	if t < 0 or t > 2.3 then return end
	local T = hg.PoseTools
	local s = Read(ent, T)
	if not s then return end
	local yaw = ply:EyeAngles().y
	local f, r = Dir(yaw), Dir(yaw - 90)
	local own, free = Own(ply), FreeHands(wep)
	local at, out, low = T.Along(SWEEP, t)
	low, out = clamp(low, 0, 1), clamp(out, 0, 1)
	local floor = ply:GetPos().z
	local kept = not free and T.KeepHands(ent, own, wep) or nil

	-- The whole body swings the leg round. It sits down over the left heel and hangs back away
	-- from the leg, on the other side of it all the way round, the shoulders ahead of the hips
	-- and the hips ahead of the leg; at the end it is flung round after it and unwinds
	local next = T.Along(SWEEP, math.min(t + 0.13, 2.3)) -- where the leg will be in a moment
	local hips = -(at * 0.3 + next * 0.2) * low
	local twist = -next * 0.62 * low - hips * 0.5
	-- (through your own eyes the shoulders would swing across the view)
	if own then hips, twist = -at * 0.42 * low, at * 0.12 * low + 14 * low end
	local away = Dir(yaw - at + 180)
	local axis = away:Cross(UP)
	local hang = (own and 16 or 64) * low * (0.45 + 0.55 * out)
	-- (somebody who crouches is bent forward: that is taken back first)
	local bow = 0
	do
		local n = T.PosOf(ent, B .. "Neck1")
		if n then local d = n - s.pelvis bow = clamp(math.deg(math.atan2(d:Dot(f), d.z)) - 8, 0, 60) * low * 0.8 end
	end
	local seat = Vector(s.L.foot.x, s.L.foot.y, floor + 13.5) - f * 5 + r * 3 + away * (3.5 * out)
	T.TurnBone(ent, B .. "Pelvis", s.pelvis, axis, -hang * 0.4, hips, (seat - s.pelvis) * low)
	local waist = T.PosOf(ent, B .. "Spine1")
	if waist then
		T.TurnBone(ent, B .. "Spine1", waist, r, bow * 0.6, twist * 0.5, ORIGIN)
		T.TurnBone(ent, B .. "Spine1", waist, axis, -hang * 0.35, 0, ORIGIN)
	end
	local chest = T.PosOf(ent, B .. "Spine2")
	if chest then
		T.TurnBone(ent, B .. "Spine2", chest, r, bow * 0.4, twist * 0.5, ORIGIN)
		T.TurnBone(ent, B .. "Spine2", chest, axis, -hang * 0.25, 0, ORIGIN)
	end
	-- the eyes stay on whoever it is meant for
	local neck = T.PosOf(ent, B .. "Neck1")
	if neck then
		T.TurnBone(ent, B .. "Neck1", neck, axis, hang * 0.6, -(hips + twist) * 0.72, ORIGIN)
		T.TurnBone(ent, B .. "Neck1", neck, r, -bow * 0.55, 0, ORIGIN)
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
	-- the left hand flat on the floor, all the weight on it
	local sl, sr = T.PosOf(ent, B .. "L_UpperArm"), T.PosOf(ent, B .. "R_UpperArm")
	local hand = T.PosOf(ent, B .. "L_Hand")
	if sl and hand then
		-- (planted once, on one spot of the floor: the body turns over it)
		local down = T.Hump(t, 0.1, 0.36, 1.12, 0.42)
		local spot = Vector(s.L.foot.x, s.L.foot.y, floor + 2.2) - r * 19 - f * 12
		if own then spot = sl - r * 6 - f * 3 spot.z = floor + 2.2 end
		hg.ReachLimb(ent, B .. "L_UpperArm", B .. "L_Forearm", B .. "L_Hand", LerpVector(down, hand, spot), -r * 0.4 - f, 0.995)
		local b = ent:LookupBone(B .. "L_Hand")
		local m = b and ent:GetBoneMatrix(b)
		if m and down > 0.05 then
			local flat = (f * 0.75 - r * 0.65):GetNormalized()
			m:SetAngles(LerpAngle(down, m:GetAngles(), hg.FracHands.PalmAngle(flat, -UP)))
			hg.bone_apply_matrix(ent, b, m)
		end
	end
	-- the right arm swings against the leg
	if free and sr then
		-- first across in front of you, then flung out and back to the right as the leg goes left
		local a = Dir(own and yaw - at * 0.35 - 8 or yaw + next * 0.55 - 12)
		local reach = 15 + 4 * sin(clamp((t - 0.6) / 0.7, 0, 1) * math.pi)
		Fist(ent, T, "R", sr + a * reach + UP * ((own and -2 or 3) - 7 * T.Smooth((t - 1) / 0.5)), r * 0.6 - UP, low)
		-- the left one comes off the floor and up in front as the body comes round
		if sl and not own then
			local up = T.Hump(t, 1.2, 0.3, 1.6, 0.6)
			if up > 0.02 then
				local h2 = T.PosOf(ent, B .. "L_UpperArm")
				Fist(ent, T, "L", h2 + Dir(yaw + 25) * 13 + UP * 1, -r * 0.6 - UP, up)
			end
		end
	end

	hg.ReachLimb(ent, B .. "L_Thigh", B .. "L_Calf", B .. "L_Foot", s.L.foot + UP * (2 * low), f - r * 0.75)
	T.TurnFoot(ent, s.L.bone, FootAngle(s.L.ang, f, (Dir(yaw + 42 * low) - UP * (0.45 * low)):GetNormalized(), UP))

	-- the leg along the floor
	local hip = T.PosOf(ent, B .. "R_Thigh")
	if not hip then return end
	local a = Dir(yaw - at)
	local travel = Dir(yaw - at + 90)
	local h = floor + 4.4
	local flat = math.sqrt(max((s.R.len * 0.99) ^ 2 - (hip.z - h) ^ 2, 100))
	local far = hip + a * flat
	far.z = h
	local foot = LerpVector(T.Smooth(out), s.R.foot, far)
	foot.z = max(foot.z, h - 1 + 3 * sin(clamp(out, 0, 1) * math.pi))
	hg.ReachLimb(ent, B .. "R_Thigh", B .. "R_Calf", B .. "R_Foot", foot, UP + f * (0.8 * (1 - out)) + r * 0.2, 0.998)
	-- the instep leads
	local toe = LerpVector(out, f, (a * 0.35 + travel * 0.55 + UP * 0.7)):GetNormalized()
	T.TurnFoot(ent, s.R.bone, FootAngle(s.R.ang, f, toe, LerpVector(out, UP, (-a + UP * 0.6)):GetNormalized()))
end
ST[9] = { pose = Sweep, cam = SweepCam, last = 2.3 }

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
	local now = c < KC.LEAST and "KICK" or spin and "SPINNING HOOK KICK" or "SIDE KICK"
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