-- More kicks (sh_kick_charge.lua): one-leg stomps (14 knee to the chest, 15 heel from high up,
-- 16 stamped with the whole back in it), the axe kick (17) and the flying ones that end on the
-- floor (18 both feet, 19 roundhouse, 20 spinning hook).
-- The body is turned as one piece and the legs hang on it by their joints, so it holds together in
-- any position. t = 1 is the moment it hits, as in cl_kick_pose.lua.
hg = hg or {}
hg.KickStyles = hg.KickStyles or {}
local ST = hg.KickStyles
local B = "ValveBiped.Bip01_"
local UP, ORIGIN = Vector(0, 0, 1), Vector()
local sin, cos, rad, clamp, max, min = math.sin, math.cos, math.rad, math.Clamp, math.max, math.min

-- body: { t, round to the left, laid back, hips up or down from standing, forward }
-- chest: { t, curled in (forward), ahead of the hips (left) }
-- R, L: { t, how far the thigh is raised to the front, bent knee, out to its side }
-- arms: { t, open, on the floor behind }
-- foot: { t, how much each foot stands on its own place on the floor: R, L }
local AXE = {
	last = 2.6,
	body = { { 0, 0, 0, 0, 0 }, { 0.28, -10, -8, -4, -2 }, { 0.55, 4, 8, -1, 2 }, { 0.8, 10, 24, 0.5, 5 }, { 0.92, 6, 12, 0, 8 }, { 1, 2, -8, -2, 10 }, { 1.18, 0, -17, -5, 9 }, { 1.6, 0, -8, -4, 4 }, { 2.6, 0, 0, 0, 0 } },
	chest = { { 0, 0, 0 }, { 0.3, 8, -10 }, { 0.8, -4, 6 }, { 1, 16, 4 }, { 1.2, 22, 0 }, { 1.7, 8, 0 }, { 2.6, 0, 0 } },
	R = { { 0, 0, 4, 0 }, { 0.3, -14, 30, 4 }, { 0.55, 74, 58, 10 }, { 0.8, 142, 8, 5 }, { 0.9, 132, 4, 2 }, { 1, 84, 3, 0 }, { 1.12, 52, 6, 0 }, { 1.4, 28, 22, 0 }, { 2.6, 0, 0, 0 } },
	L = { { 0, 0, 0, 0 }, { 2.6, 0, 0, 0 } },
	arms = { { 0, 0, 0 }, { 0.4, 0.2, 0 }, { 0.8, 1, 0 }, { 1.05, 0.7, 0 }, { 1.6, 0.1, 0 }, { 2.6, 0, 0 } },
	foot = { { 0, 1, 1 }, { 0.3, 1, 1 }, { 0.46, 0, 1 }, { 1.3, 0, 1 }, { 1.7, 1, 1 }, { 2.6, 1, 1 } },
}
local KNEE = {
	last = 2.5, spot = true,
	body = { { 0, 0, 0, 0, 0 }, { 0.26, -6, -10, -5, -2 }, { 0.62, 6, 16, 0.5, -1 }, { 0.82, 8, 19, 1.5, 0 }, { 1, -3, -16, -5, 7 }, { 1.2, -5, -27, -9, 7 }, { 1.6, -2, -14, -6, 3 }, { 2.5, 0, 0, 0, 0 } },
	chest = { { 0, 0, 0 }, { 0.3, 10, -8 }, { 0.8, -6, 14 }, { 1, 22, -12 }, { 1.2, 30, -14 }, { 1.7, 12, -4 }, { 2.5, 0, 0 } },
	R = { { 0, 0, 4, 0 }, { 0.3, 10, 50, 4 }, { 0.62, 112, 118, 10 }, { 0.82, 124, 122, 8 }, { 1, 40, 20, 2 }, { 1.4, 30, 24, 0 }, { 2.5, 0, 0, 0 } },
	L = { { 0, 0, 0, 0 }, { 2.5, 0, 0, 0 } },
	arms = { { 0, 0, 0 }, { 0.5, 0.7, 0 }, { 0.82, 1, 0 }, { 1.05, 0.3, 0 }, { 1.4, 0.4, 0 }, { 2, 0, 0 }, { 2.5, 0, 0 } },
	foot = { { 0, 1, 1 }, { 0.24, 1, 1 }, { 0.42, 0, 1 }, { 1.45, 0, 1 }, { 1.85, 1, 1 }, { 2.5, 1, 1 } },
}
local HEEL = {
	last = 2.5, spot = true, chest = KNEE.chest, L = KNEE.L, arms = AXE.arms, foot = KNEE.foot,
	body = { { 0, 0, 0, 0, 0 }, { 0.26, -10, -9, -4, -2 }, { 0.6, 10, 18, 0.5, 0 }, { 0.8, 14, 29, 1, 1 }, { 1, -4, -14, -4, 7 }, { 1.2, -6, -25, -8.5, 7 }, { 1.6, -2, -12, -5, 3 }, { 2.5, 0, 0, 0, 0 } },
	R = { { 0, 0, 4, 0 }, { 0.3, 6, 40, 4 }, { 0.56, 82, 70, 12 }, { 0.8, 128, 18, 8 }, { 0.9, 112, 14, 4 }, { 1, 42, 12, 2 }, { 1.4, 30, 24, 0 }, { 2.5, 0, 0, 0 } },
}
local STAMP = {
	last = 2.5, spot = true, R = KNEE.R, L = KNEE.L, foot = KNEE.foot,
	body = { { 0, 0, 0, 0, 0 }, { 0.26, 14, -14, -6, -3 }, { 0.62, 30, 10, 0, -2 }, { 0.82, 34, 14, 2, -1 }, { 1, -10, -22, -7, 8 }, { 1.2, -16, -34, -11, 8 }, { 1.6, -6, -16, -7, 4 }, { 2.5, 0, 0, 0, 0 } },
	chest = { { 0, 0, 0 }, { 0.3, 14, 12 }, { 0.82, 0, 28 }, { 1, 26, -20 }, { 1.2, 36, -24 }, { 1.7, 14, -6 }, { 2.5, 0, 0 } },
	arms = { { 0, 0, 0 }, { 0.5, 0.4, 0 }, { 0.8, 0.9, 0 }, { 1.1, 0.9, 0 }, { 1.6, 0.3, 0 }, { 2.5, 0, 0 } },
}
-- (seconds: t * 0.34)
local TWO = {
	unit = 0.34, last = 7.2, floor = 8.5, low = -29,
	body = { { 0, 0, 0, 0, 0 }, { 0.4, 50, 16, 3, 0 }, { 0.8, 88, 62, 9, 0 }, { 1, 92, 76, 10, 6 }, { 1.4, 92, 84, 3, 4 }, { 1.95, 92, 88, -29, 0 }, { 2.3, 92, 84, -28, 0 }, { 3, 88, 84, -29, 0 }, { 3.9, 58, 40, -28, -8 }, { 4.7, 30, -8, -22, -5 }, { 5.8, 8, -14, -9, -2 }, { 7.2, 0, 0, 0, 0 } },
	chest = { { 0, 0, 0 }, { 0.6, 24, 0 }, { 1, 0, -14 }, { 2, 18, -10 }, { 3, 24, -10 }, { 4, 26, 0 }, { 5, 24, 0 }, { 7.2, 0, 0 } },
	R = { { 0, 0, 0, 0 }, { 0.4, 70, 100, 4 }, { 0.78, 96, 124, 3 }, { 1, 8, 3, 1 }, { 1.4, 16, 12, 2 }, { 2, 38, 50, 4 }, { 3, 58, 82, 4 }, { 3.9, 74, 104, 4 }, { 7.2, 0, 0, 0 } },
	L = { { 0, 0, 0, 0 }, { 0.42, 66, 96, 4 }, { 0.8, 92, 122, 3 }, { 1, 6, 4, 1 }, { 1.4, 10, 14, 0 }, { 2, 30, 60, 0 }, { 3, 66, 96, 0 }, { 3.9, 80, 112, 0 }, { 7.2, 0, 0, 0 } },
	arms = { { 0, 0, 0 }, { 0.5, 0.3, 0 }, { 1, 0.8, 0 }, { 1.7, 0.4, 0.8 }, { 2.4, 0.1, 1 }, { 4.2, 0, 1 }, { 5.2, 0.1, 0.2 }, { 6, 0.1, 0 }, { 7.2, 0, 0 } },
	foot = { { 0, 1, 1 }, { 0.3, 0, 0 }, { 3.1, 0, 0 }, { 4.1, 1, 1 }, { 7.2, 1, 1 } },
}
local SEAT_FOOT = { { 0, 1, 1 }, { 0.3, 0, 0 }, { 3.3, 0, 0 }, { 4.4, 1, 1 }, { 7.2, 1, 1 } }
local SEAT_ARMS = { { 0, 0, 0 }, { 0.5, 0.4, 0 }, { 1, 1, 0 }, { 1.6, 0.6, 0.7 }, { 2.1, 0.1, 1 }, { 3.8, 0, 1 }, { 4.8, 0.2, 0.2 }, { 5.6, 0.1, 0 }, { 7.2, 0, 0 } }
local SEAT_CHEST = { { 0, 0, 0 }, { 0.5, 14, 16 }, { 1, 0, -16 }, { 1.6, 14, -12 }, { 2, 26, 0 }, { 2.6, 10, 0 }, { 3.6, 18, 0 }, { 4.6, 30, 0 }, { 7.2, 0, 0 } }
local ROUND = {
	unit = 0.34, last = 7.2, floor = 7.5, low = -29.5, foot = SEAT_FOOT, arms = SEAT_ARMS, chest = SEAT_CHEST,
	body = { { 0, 0, 0, 0, 0 }, { 0.4, 10, 6, 5, 0 }, { 0.8, 72, 30, 12, 0 }, { 1, 104, 42, 13, 4 }, { 1.4, 210, 34, 4, 5 }, { 1.95, 338, 28, -29, 3 }, { 2.3, 352, 36, -27.5, 3 }, { 3.2, 358, 24, -29.5, 2 }, { 4.2, 360, -22, -27, -8 }, { 5.2, 360, -26, -17, -5 }, { 6.2, 360, -10, -6, -1 }, { 7.2, 360, 0, 0, 0 } },
	R = { { 0, 0, 0, 0 }, { 0.4, 70, 116, 40 }, { 0.8, 62, 70, 66 }, { 1, 26, 4, 76 }, { 1.4, 46, 50, 40 }, { 2, 78, 34, 10 }, { 3.2, 84, 66, 10 }, { 4.2, 90, 110, 8 }, { 7.2, 0, 0, 0 } },
	L = { { 0, 0, 0, 0 }, { 0.4, 40, 80, 4 }, { 0.8, 62, 112, 6 }, { 1, 58, 108, 4 }, { 1.4, 60, 80, 6 }, { 2, 86, 42, 12 }, { 3.2, 88, 88, 10 }, { 4.2, 94, 116, 8 }, { 7.2, 0, 0, 0 } },
}
local HOOK = {
	unit = 0.34, last = 7.2, floor = 7.5, low = -29.5, foot = SEAT_FOOT, arms = SEAT_ARMS, chest = SEAT_CHEST,
	body = { { 0, 0, 0, 0, 0 }, { 0.4, -96, 6, 5, 0 }, { 0.75, -196, 14, 12, 0 }, { 1, -270, 20, 13, 3 }, { 1.4, -330, 30, 3, 4 }, { 1.95, -352, 30, -29, 3 }, { 2.3, -358, 38, -27.5, 3 }, { 3.2, -360, 24, -29.5, 2 }, { 4.2, -360, -22, -27, -8 }, { 5.2, -360, -26, -17, -5 }, { 6.2, -360, -10, -6, -1 }, { 7.2, -360, 0, 0, 0 } },
	R = { { 0, 0, 0, 0 }, { 0.4, 30, 90, 20 }, { 0.75, 24, 50, 66 }, { 1, 6, 6, 84 }, { 1.4, 40, 60, 40 }, { 2, 78, 34, 10 }, { 3.2, 84, 66, 10 }, { 4.2, 90, 110, 8 }, { 7.2, 0, 0, 0 } },
	L = ROUND.L,
}

local function MoreCam(ply, style, t)
	local K = hg.KickKit
	local by, lean, high, ahead = K.Keys(style.body, t)
	local shock = t > 1 and t < 2 and math.exp(-9 * (t - 1)) * sin((t - 1) * 24) or 0
	-- (looking on, not spun round with it)
	local turn = by > 180 and by - 360 or by < -180 and by + 360 or by
	local low = clamp(-high / 29, 0, 1)
	return ahead * 0.7 - lean * 0.1, -0.05 * lean, high * 0.86 - 1.6 * shock, -0.1 * lean * (1 - low) - 6 * low - 2.6 * shock, 0.04 * turn, -0.12 * lean + 8 * low * (style == TWO and 1 or 0.2) + 1.6 * shock, 0.14 * lean
end

local function More(ent, ply, wep, style, t)
	local T, K = hg.PoseTools, hg.KickKit
	if t < 0 or t > style.last or not K or not T then return end
	local s = K.Read(ent, T)
	if not s then return end
	local yaw = ply.hgKickYawNow or ply:EyeAngles().y
	local f, r = K.Dir(yaw), K.Dir(yaw - 90)
	local own, free = K.Own(ply), K.FreeHands(wep)
	local by, lean, high, ahead = K.Keys(style.body, t)
	local curl, lead = K.Keys(style.chest, t)
	local w = T.Smooth(t / 0.3) * (1 - T.Smooth((t - style.last + 0.6) / 0.6))
	local pitch = clamp(math.NormalizeAngle(ply:EyeAngles().p), -30, 48)
	local kept = not free and T.KeepHands(ent, own, wep) or nil
	local calm = free and 1 or 0.6
	local low = style.low and clamp(high / style.low, 0, 1) or 0

	-- somebody who stands bowed over what they hold: that is taken back first
	local d = s.neck - s.pelvis
	local bow = own and 0 or clamp(math.deg(math.atan2(d:Dot(f), d.z)) - 7, 0, 65) * w * 0.8

	-- the hips: where they go, and on the floor once it comes to that
	local to = UP * high + f * ahead
	if style.floor then
		local tr = util.TraceLine({ start = ply:GetPos() + UP * 20, endpos = ply:GetPos() - UP * 60, filter = { ply, ent }, mask = MASK_PLAYERSOLID })
		local ground = tr.Hit and tr.HitPos.z or ply:GetPos().z
		local z = s.pelvis.z + high
		to.z = max(z, ground + style.floor) - s.pelvis.z
	end
	T.TurnBone(ent, B .. "Pelvis", s.pelvis, r, lean + bow * 0.3, by * w, to * w)

	-- the body as it lies now
	local turn = Angle()
	turn:RotateAroundAxis(UP, by * w)
	turn:RotateAroundAxis(r, lean)
	local bu, bf = Vector(0, 0, 1), Vector(f)
	bu:Rotate(turn)
	bf:Rotate(turn)
	local br = bf:Cross(bu)

	local waist = T.PosOf(ent, B .. "Spine1")
	if waist then T.TurnBone(ent, B .. "Spine1", waist, br, (-curl * 0.45) * calm + bow * 0.42, lead * 0.5 * calm, ORIGIN) end
	local chest = T.PosOf(ent, B .. "Spine2")
	if chest then T.TurnBone(ent, B .. "Spine2", chest, br, (-curl * 0.55) * calm + bow * 0.28, lead * 0.5 * calm, ORIGIN) end
	-- the eyes stay on them as far as the neck goes
	local neck = T.PosOf(ent, B .. "Neck1")
	local seen = math.NormalizeAngle(-(by * w) - lead)
	if neck then T.TurnBone(ent, B .. "Neck1", neck, r, (-lean * 0.55 + curl * 0.5) * calm - bow * 0.6, clamp(seen, -62, 62), ORIGIN) end
	if own then
		local x, y, z = MoreCam(ply, style, t)
		K.HoldNeck(ent, T, s.neck, f * x + r * y + UP * z, w)
	end

	if kept then
		T.PutHands(ent, kept)
	else
		local open, down = K.Keys(style.arms, t)
		open, down = clamp(open, 0, 1), clamp(down, 0, 1)
		local cf = LerpVector(low, LerpVector(0.5, f, bf), bf):GetNormalized()
		local cr = cf:Cross(UP):GetNormalized()
		local hr, hl = K.Guard(ent, T, cf, cr)
		local ground = ply:GetPos().z
		for _, side in ipairs({ "R", "L" }) do
			local o = side == "R" and 1 or -1
			local shoulder = T.PosOf(ent, B .. side .. "_UpperArm")
			if shoulder and hr then
				local at = side == "R" and hr or hl
				-- thrown out for balance, the right one lower and further back
				at = LerpVector(open, at, shoulder + br * (o * 17) + bu * (side == "R" and -9 or 3) - bf * (side == "R" and 7 or -6))
				if own then at = LerpVector(open, at, shoulder + r * (o * 12) - UP * 14 + f * 6) end
				-- caught on the hands behind the seat
				local flat = Vector(bf.x, bf.y, 0)
				flat:Normalize()
				local side2 = flat:Cross(UP)
				local put = shoulder - flat * 9 + side2 * (o * 9)
				if style == TWO then put = shoulder + flat * (o > 0 and 12 or 5) + side2 * (o * 2) end
				put.z = max(ground + 2.5, shoulder.z - 22)
				at = LerpVector(down * low, at, put)
				K.Fist(ent, T, side, at, LerpVector(down * low, br * (o * 0.7) - UP, -flat + side2 * (o * 0.4)), w)
			end
		end
	end

	local onR, onL = K.Keys(style.foot, t)
	for _, side in ipairs({ "L", "R" }) do
		local o = side == "R" and 1 or -1
		local leg = s[side]
		local hip = T.PosOf(ent, B .. side .. "_Thigh")
		if hip then
			local raise, bend, out = K.Keys(style[side], t)
			local stand = clamp(side == "R" and onR or onL, 0, 1)
			if side == "R" and not style.floor then raise = raise - pitch * 0.35 * clamp(raise / 90, 0, 1) end
			raise, bend, out = rad(raise), rad(max(bend, 2)), rad(out)
			local th = bf * sin(raise) - bu * cos(raise)
			local back = -bf * cos(raise) - bu * sin(raise)
			th = th * cos(out) + br * (o * sin(out))
			local sh = (th * cos(bend) + back * sin(bend)):GetNormalized()
			local toe = (th * sin(bend) - back * cos(bend)):GetNormalized()
			local foot = hip + th * leg.thigh + sh * leg.shin
			if style.spot and side == "R" then
				-- driven down onto the spot, and off it again
				local spot = ply:GetNWVector("hg_StompAt", ply:GetPos() + f * 20) + UP * 5
				local q = clamp((t - 0.82) / 0.18, 0, 1)
				foot = LerpVector(q * q * (1 - T.Ease((t - 1.3) / 0.35)), foot, spot)
				toe = LerpVector(q, toe, f + r * 0.15 + UP * 0.1):GetNormalized()
				sh = LerpVector(q, sh, -UP):GetNormalized()
			end
			local rest = leg.foot + UP * (4 * sin(stand * math.pi))
			foot = LerpVector(w, leg.foot, LerpVector(stand, foot, rest))
			K.Leg(ent, side, foot, LerpVector(stand, -back, f + r * (o * 0.3) + UP * 0.1), w * (1 - 0.6 * stand), 90)
			local k = w * (1 - stand)
			T.TurnFoot(ent, leg.bone, K.FootAngle(leg.ang, f, LerpVector(k, f, toe):GetNormalized(), LerpVector(k, UP, -sh):GetNormalized()))
		end
	end
end

for id, style in pairs({ [14] = KNEE, [15] = HEEL, [16] = STAMP, [17] = AXE, [18] = TWO, [19] = ROUND, [20] = HOOK }) do
	style.pose, style.cam = More, MoreCam
	ST[id] = style
end