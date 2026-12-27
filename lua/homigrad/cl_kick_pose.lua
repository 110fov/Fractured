-- The standing kicks (hg_kick). The whole body is posed here, frame by frame, over
-- the ordinary standing animation: the weight goes onto the left leg, the right
-- knee is pulled up to the chest, and the leg is thrust straight out from the hip
-- while the body leans back away from it.
--
-- hg.StyledKick(ent, ply, wep) is called from hg.ApplyKickPose (cl_tpik.lua). The
-- server picks the style (legkick/sv_legkick.lua) and lands the blow at t = 1.
-- Stomps (styles 4 to 7) are posed the same way, onto the spot the server picked
-- (hg_StompAt). Crouched kicks are the recorded animation (style 1).

hg = hg or {}

-- lean: how far back at the end, in degrees. stand: how straight the leg under you
-- is. rise: how far above level the leg goes out. knee: where the foot is with the
-- knee drawn up, in leg lengths forward / up from the hip. turn: how far the
-- kicking hip comes round with it. thrust: how far the hips go into it. roll: how far
-- the body tips over the left leg, away from the one that is up
local KICKS = {
	-- the push kick of a boxer at the bag: well back, hands at the chin
	[2] = { lean = 34, stand = 0.96, rise = 6, turn = 24, thrust = 5, roll = 10, foot = 34, arms = "guard" },
	-- the big straight one: tall on the left leg, arms loose
	[3] = { lean = 20, stand = 0.965, rise = 2, turn = 16, thrust = 7, roll = 7, foot = 22, arms = "loose" },
	-- the side kick: the hips all the way round, the heel first, the body laid out behind it
	[8] = { lean = 42, stand = 0.96, rise = 3, turn = 44, thrust = 6, roll = 20, foot = 56, arms = "side", heel = true },
}

-- knee: where the foot is at the top, in leg lengths forward / up from the hip.
-- lean: the body before / as the foot lands. drop: how far the hips sink into it.
-- hop: how high you come off the floor first. twice: a short stamp before the real one.
-- twist: the heel is ground in afterwards
local STOMPS = {
	[4] = { knee = { 0.42, -0.26 }, lean = { -4, 17 }, drop = 4.5, hop = 0, twist = 24 },
	[5] = { knee = { 0.8, 0.1 }, lean = { -14, 14 }, drop = 3, hop = 0, twist = 0, swing = true },
	[6] = { knee = { 0.34, -0.36 }, lean = { 4, 24 }, drop = 9, hop = 11, twist = 0 },
	[7] = { knee = { 0.36, -0.34 }, lean = { 3, 19 }, drop = 5, hop = 0, twist = 0, twice = true },
}

-- what the arms do in a stomp: { t, forward, outward, up } from the shoulder. They go
-- through these points in one curve
STOMPS[4].arms = { -- both fists up, then driven down with the heel and on behind you
	R = { { 0, 1, 4, -20 }, { 0.36, 6, 6, -13 }, { 0.72, 9, 9, -2 }, { 1, 3, 8, -17 }, { 1.26, -6, 9, -17 }, { 2, 1, 4, -20 } },
	L = { { 0, 1, 4, -20 }, { 0.36, 8, 5, -12 }, { 0.76, 12, 8, -1 }, { 1.03, 5, 8, -16 }, { 1.3, -4, 10, -17 }, { 2.05, 1, 4, -20 } },
}
STOMPS[5].arms = { -- spread to balance the leg, and they change over as it comes down
	R = { { 0, 1, 4, -20 }, { 0.36, -4, 8, -16 }, { 0.72, -8, 13, -8 }, { 1.02, 7, 9, -11 }, { 1.3, 12, 5, -9 }, { 2.05, 1, 4, -20 } },
	L = { { 0, 1, 4, -20 }, { 0.36, 9, 6, -10 }, { 0.72, 13, 11, 0 }, { 1, 3, 13, -12 }, { 1.3, -7, 11, -15 }, { 2, 1, 4, -20 } },
}
STOMPS[6].arms = { -- thrown back for the jump, up with it, and slammed down
	R = { { 0, 1, 4, -20 }, { 0.24, -9, 6, -16 }, { 0.62, 10, 8, 6 }, { 0.84, 12, 7, 1 }, { 1.03, 6, 8, -16 }, { 1.3, -3, 11, -17 }, { 2, 1, 4, -20 } },
	L = { { 0, 1, 4, -20 }, { 0.26, -8, 7, -16 }, { 0.65, 12, 7, 5 }, { 0.86, 13, 7, 0 }, { 1.05, 7, 8, -16 }, { 1.33, -2, 11, -17 }, { 2.05, 1, 4, -20 } },
}
STOMPS[7].arms = { -- pumped twice, with both stamps
	R = { { 0, 1, 4, -20 }, { 0.24, 8, 6, -8 }, { 0.5, 0, 8, -17 }, { 0.78, 11, 8, -2 }, { 1, 3, 8, -17 }, { 1.26, -6, 9, -17 }, { 2, 1, 4, -20 } },
	L = { { 0, 1, 4, -20 }, { 0.27, 7, 6, -9 }, { 0.53, -2, 9, -17 }, { 0.81, 12, 8, -1 }, { 1.03, 5, 9, -16 }, { 1.3, -5, 10, -17 }, { 2.05, 1, 4, -20 } },
}

-- (more of them, with a pose of their own, in cl_kick_charge.lua: 9 the sweep, 10 the
-- charged side kick, 11 the spinning hook kick)
hg.KickStyles = hg.KickStyles or {}
for k, v in pairs(KICKS) do hg.KickStyles[k] = v end

-- where on such a curve at t (a hermite curve: no stops at the points)
local function Along(keys, t)
	local n = #keys
	if t <= keys[1][1] then t = keys[1][1] end
	if t >= keys[n][1] then t = keys[n][1] end
	local i = 1
	while i < n - 1 and t > keys[i + 1][1] do i = i + 1 end
	local a, b = keys[i], keys[i + 1]
	local before, after = keys[i - 1] or a, keys[i + 2] or b
	local span = b[1] - a[1]
	local k = (t - a[1]) / span
	local k2, k3 = k * k, k * k * k
	local out = {}
	for c = 2, 4 do
		local va = i > 1 and (b[c] - before[c]) / (b[1] - before[1]) * span or 0
		local vb = i < n - 1 and (after[c] - a[c]) / (after[1] - a[1]) * span or 0
		out[c - 1] = (2 * k3 - 3 * k2 + 1) * a[c] + (k3 - 2 * k2 + k) * va + (3 * k2 - 2 * k3) * b[c] + (k3 - k2) * vb
	end
	return out[1], out[2], out[3]
end

local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)

local function Smooth(x)
	x = math.Clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- starts and ends without a jerk: neither the speed nor the push behind it jumps
local function Ease(x)
	x = math.Clamp(x, 0, 1)
	return x * x * x * (x * (x * 6 - 15) + 10)
end

-- up over `inn`, down again over `out`, one flowing hump
local function Hump(t, from, inn, back, out) return Ease((t - from) / inn) * (1 - Ease((t - back) / out)) end

-- is a posed kick playing on them right now, and which
function hg.KickStyleOf(ply)
	if ply:GetNWFloat("InLegKick", 0) <= CurTime() then return end
	local style = hg.KickStyles[ply:GetNWInt("hg_KickStyle", 1)]
	local anim = ply:GetNWString("hg_CustomAnim", "")
	if style and string.StartWith(anim, "kick_") then return style end
	return anim == "curbstomp_base" and STOMPS[ply:GetNWInt("hg_KickStyle", 1)] or nil
end

-- turns a bone, and all that hangs on it, round a point and moves it
local function TurnBone(ent, name, pivot, axis, lean, yaw, shift, alone, fwd, roll)
	local b = ent:LookupBone(name)
	local m = b and ent:GetBoneMatrix(b)
	if not m then return end
	local turn = Angle()
	turn:RotateAroundAxis(UP, yaw)
	turn:RotateAroundAxis(axis, lean)
	if roll then turn:RotateAroundAxis(fwd, -roll) end
	local pos, ang, scale = m:GetTranslation(), m:GetAngles(), m:GetScale()
	local off = pos - pivot
	off:Rotate(turn)
	ang:RotateAroundAxis(UP, yaw)
	ang:RotateAroundAxis(axis, lean)
	if roll then ang:RotateAroundAxis(fwd, -roll) end
	m:SetTranslation(pivot + off + shift)
	m:SetAngles(ang)
	m:SetScale(scale)
	if alone then ent:SetBoneMatrix(b, m) else hg.bone_apply_matrix(ent, b, m) end
end

local function PosOf(ent, name)
	local b = ent:LookupBone(name)
	local m = b and ent:GetBoneMatrix(b)
	return m and m:GetTranslation()
end

-- where a gun is held from: the same point as hg.eye, taken off the neck
local function HeldFrom(ent)
	local b = ent:LookupBone(B .. "Neck1")
	local m = b and ent:GetBoneMatrix(b)
	if not m then return end
	local a = m:GetAngles()
	return m:GetTranslation() + a:Right() * 4 + a:Forward() * 4
end

-- the hands as they were (on a weapon), to be put back once the chest has moved
-- (in your own view the gun goes with the camera, not with the neck: they stay put)
-- A blade is where it was drawn last, with the neck of the last frame.
local function KeepHands(ent, own, wep)
	local out = { blade = not own and wep.ismelee }
	if out.blade then
		out.from = (ent.hgKickHeldAt or 0) >= FrameNumber() - 1 and ent.hgKickHeld or nil
	elseif not own then
		out.from = HeldFrom(ent)
	end
	for _, side in ipairs({ "R", "L" }) do
		local b = ent:LookupBone(B .. side .. "_Hand")
		local m = b and ent:GetBoneMatrix(b)
		local shoulder, elbow = PosOf(ent, B .. side .. "_UpperArm"), PosOf(ent, B .. side .. "_Forearm")
		if m and shoulder and elbow then
			local pos = m:GetTranslation()
			-- the arm was reached out before the body leaned and may have fallen short of the grip
			local wm = out.from and out.blade and wep.worldModel
			if IsValid(wm) and (side == "R" and wep.setrh or side == "L" and wep.setlh) then
				local grip = wm:LookupBone(B .. side .. "_Hand")
				local gm = grip and (wep.hgHold and wep.hgHold[grip] or wm:GetBoneMatrix(grip))
				local gp = gm and gm:GetTranslation()
				if gp and gp:DistToSqr(pos) < 196 then pos = gp end
			end
			out[#out + 1] = { side, b, pos, m:GetAngles(), elbow - (shoulder + pos) * 0.5 }
		end
	end
	return out
end

local function PutHands(ent, kept)
	-- the gun is drawn after this and goes where the neck went: so do the hands
	local now = (kept.from or kept.blade) and HeldFrom(ent)
	local by = now and kept.from and now - kept.from or vector_origin
	if kept.blade then ent.hgKickHeld, ent.hgKickHeldAt = now, FrameNumber() end
	for _, h in ipairs(kept) do
		local at = h[3] + by
		hg.ReachLimb(ent, B .. h[1] .. "_UpperArm", B .. h[1] .. "_Forearm", B .. h[1] .. "_Hand", at, h[5], 0.998)
		local m = ent:GetBoneMatrix(h[2])
		if m then
			m:SetTranslation(at)
			m:SetAngles(h[4])
			hg.bone_apply_matrix(ent, h[2], m)
		end
	end
end

local function TurnFoot(ent, bone, ang)
	local m = ent:GetBoneMatrix(bone)
	if not m then return end
	m:SetAngles(ang)
	hg.bone_apply_matrix(ent, bone, m)
end

hg.PoseTools = { TurnBone = TurnBone, PosOf = PosOf, Smooth = Smooth, Ease = Ease, Hump = Hump, Along = Along, TurnFoot = TurnFoot, KeepHands = KeepHands, PutHands = PutHands }

-- Where a kick goes is settled as the leg leaves the floor. Turn the camera after that and the
-- body does not spin round on one leg with it: it finishes where it was going, the head and
-- what is held stay with your eyes, and the rest comes round as the foot is set down.
local function KickYaw(ply, t, last)
	local start = ply:GetNWFloat("hg_CustomAnimStartTime", 0)
	local eye = ply:EyeAngles().y
	local now = CurTime()
	if ply.hgKickYawAt ~= start then ply.hgKickYawAt, ply.hgKickYaw, ply.hgKickYawT = start, eye, now end
	if t < 0.5 then
		ply.hgKickYaw = math.ApproachAngle(ply.hgKickYaw, eye, 300 * (now - ply.hgKickYawT))
		ply.hgKickYawT = now
	end
	local off = math.Clamp(math.AngleDifference(ply.hgKickYaw, eye), -100, 100) * (1 - Ease((t - 1.35) / (last - 1.35)))
	ply.hgKickYawNow = eye + off
	return eye + off, off
end

local function Face(ent, ply, wep, off)
	if math.abs(off) < 0.5 then return end
	local own = ply == LocalPlayer() and hg.ThroughOwnEyes()
	local armed = IsValid(wep) and not wep.GetFists
	local kept = armed and KeepHands(ent, own, wep) or nil
	local r = Angle(0, ply:EyeAngles().y + off, 0):Right()
	TurnBone(ent, B .. "Pelvis", ply:GetPos(), r, 0, off, vector_origin)
	local back = armed and math.Clamp(-off, -72, 72) or math.Clamp(-off, -30, 30)
	for _, name in ipairs({ "Spine1", "Spine2" }) do
		local at = PosOf(ent, B .. name)
		if at then TurnBone(ent, B .. name, at, r, 0, back * 0.5, vector_origin) end
	end
	local neck = PosOf(ent, B .. "Neck1")
	if neck then TurnBone(ent, B .. "Neck1", neck, r, 0, math.Clamp(-off - back, -55, 55), vector_origin) end
	if kept then PutHands(ent, kept) end
end

-- how far into the kick; 1 is the moment it hits (cycle 0.33 on the server). It
-- stands still for a moment when it lands on something (sh_hitstop.lua)
local function KickTime(ply, start, len)
	if ply.hgKickClock ~= start then
		ply.hgKickClock = start
		ply.hgHitstopOffset = nil
		ply.hgKickHitAt = nil
	end
	if ply.hgHitstopOffset and not ply.hgKickHitAt then ply.hgKickHitAt = CurTime() end
	local now = ply.hgHitstopOffset and hg.HitstopVisualTime(ply) or CurTime()
	local style = hg.KickStyles[ply:GetNWInt("hg_KickStyle", 1)]
	return (now - start) / (style and style.unit or len * 0.33)
end

-- what comes back up the leg: a hard knock out of what it hit, hardly anything out of
-- thin air. And how much of a miss it was, which pulls you after your own leg
local function Shock(ply, t, len)
	local function Ring(s) return s > 0 and math.exp(-8 * s) * math.sin(s * 30) or 0 end
	local at = ply.hgKickHitAt
	return Ring((t - 1) * len * 0.33) * 0.22 + (at and Ring(CurTime() - at) or 0),
		at and math.max(1 - (CurTime() - at) / 0.15, 0) or 1
end

---------------------------------------------------------------------------
-- your own eyes go with the body
---------------------------------------------------------------------------
local cvCam = CreateClientConVar("hg_kick_camera", "1", true, false, "How much the view moves with a kick (0 = not at all)", 0, 2)

local function CamMul(ply, wep)
	return cvCam:GetFloat() * (IsValid(wep) and not wep.GetFists and 0.6 or 1)
end

-- where the eyes are (forward, right, up) and how the head is held (pitch, yaw, roll, fov)
local function Cam(ply, style, t, len)
	local shock, miss = Shock(ply, t, len)
	if style.hop then
		local lift = Hump(t, 0, 0.74, 1.3, 0.85) * (1 - Ease((t - 0.62) / 0.4))
		local sink = Hump(t, 0.74, 0.36, 1.12, 0.9)
		local air = style.hop > 0 and math.sin(math.Clamp((t - 0.36) / 0.62, 0, 1) * math.pi) ^ 1.5 * style.hop or 0
		local crouch = style.hop > 0 and 4 * Hump(t, 0, 0.3, 0.24, 0.26) or 0
		local first = style.twice and Hump(t, 0.3, 0.2, 0.46, 0.26) or 0
		local deep = 3 + style.drop * 0.45
		return 3 * sink - 1.8 * lift, -1.6 * lift + 0.6 * sink, air * 0.8 - crouch + 1.3 * lift - deep * sink - 1.6 * first - 1.4 * shock,
			5 * sink - 3 * lift + 1.6 * first + 2.6 * shock, -0.8 * lift, -2.6 * lift + 2 * sink + 1.2 * shock, 3.5 * lift - 2.5 * sink
	end
	-- gathered over the knee, thrown back off the hips, knocked by the blow (or dragged
	-- after a miss), and down again onto the foot
	local coil = Hump(t, 0, 0.46, 0.4, 0.4)
	local back = Hump(t, 0.5, 0.5, 1.14, 0.94)
	local over = Hump(t, 1, 0.36, 1.3, 0.7) * miss
	local land = Hump(t, 1.8, 0.26, 2.04, 0.34)
	local weight = Hump(t, 0, 0.6, 1.5, 0.88)
	return 0.8 * coil - style.lean * 0.14 * back + 3.2 * over - 2 * shock,
		-(1 + style.roll * 0.1) * weight,
		-1.6 * coil + 0.8 * weight - 1.6 * back - 0.8 * over - 1.5 * land - 0.5 * shock,
		2.4 * coil - 2.6 * back + 2.2 * over - 3.4 * shock + 1.4 * land,
		-1.2 * coil + style.turn * 0.07 * back + 0.8 * shock,
		-1.2 * coil - style.roll * 0.42 * back + 1.6 * over + 1.8 * shock,
		-2 * coil + 5 * back
end

-- called at the end of the camera (cl_camera.lua)
function hg.KickView(ply, view, mul)
	if hg.FistPose and hg.FistPose.View then hg.FistPose.View(ply, view) end
	if hg.KickChargeView then hg.KickChargeView(ply, view, mul) end
	if hg.BhopView then hg.BhopView(ply, view, mul or 1) end
	if ply:GetNWFloat("InLegKick", 0) <= CurTime() or IsValid(ply:GetNWEntity("FakeRagdoll")) then return end
	local anim = ply:GetNWString("hg_CustomAnim", "")
	local style = hg.KickStyleOf(ply) or anim == "curbstomp_base" and STOMPS[4] or string.StartWith(anim, "kick_") and KICKS[3]
	local start, len = ply:GetNWFloat("hg_CustomAnimStartTime", 0), ply:GetNWFloat("hg_CustomAnimDelay", 0)
	mul = (mul or 1) * CamMul(ply, ply:GetActiveWeapon())
	if not style or len <= 0 or mul <= 0 then return end
	local t = KickTime(ply, start, len)
	if t < 0 or t > (style.last or 2.42) then return end
	local x, y, z, p, yaw, roll, fov = (style.cam or Cam)(ply, style, t, len)
	-- a recorded animation does not bring the chest along: never back into your own collar
	if not hg.KickStyleOf(ply) then x, y = math.max(x, 0), y * 0.3 end
	local flat = Angle(0, ply:EyeAngles().y, 0)
	view.origin = util.TraceHull({ start = view.origin, endpos = view.origin + (flat:Forward() * x + flat:Right() * y + UP * z) * mul,
		mins = Vector(-3, -3, -3), maxs = Vector(3, 3, 3), filter = ply, mask = MASK_SOLID_BRUSHONLY }).HitPos
	-- (a new one: the old one may be somebody else's)
	view.angles = Angle(view.angles.p + p * mul, view.angles.y - yaw * mul, view.angles.r + roll * mul)
	view.fov = (view.fov or 90) + fov * mul
end

-- your own chest goes where your eyes go, or you would leave it behind
local function OwnChest(ent, f, r, pelvis, x, y, z, mul, armed)
	local want = (f * x + r * y + UP * z) * mul
	local kept = armed and KeepHands(ent, true) or nil
	TurnBone(ent, B .. "Spine2", pelvis, r, 0, 0, want)
	if kept then PutHands(ent, kept) end
	return want
end

-- both arms of a stomp, fists clenched
local function StompArms(ent, style, t, f, r, shock, w, own, blade)
	for _, side in ipairs({ "R", "L" }) do
		local s = side == "R" and 1 or -1
		local shoulder, hand = PosOf(ent, B .. side .. "_UpperArm"), PosOf(ent, B .. side .. "_Hand")
		if shoulder and hand then
			local x, y, z = Along(style.arms[side], t)
			-- your own stay low enough to be seen while you look down at the spot
			if own and z > -9 then z = -9 + (z + 9) * 0.35 end
			if own then y = y * 0.85 end
			local want = shoulder + f * x + r * (y * s) + UP * (z - 5 * shock)
			-- the elbows out while the fists are up, behind you as they are driven down
			local high = math.Clamp((z + 17) / 16, 0, 1)
			hg.ReachLimb(ent, B .. side .. "_UpperArm", B .. side .. "_Forearm", B .. side .. "_Hand",
				LerpVector(w, hand, want), r * (Lerp(high, 0.6, 1) * s) - f * Lerp(high, 0.9, 0.3) - UP * (0.6 * high), 0.985)
			-- (the hand with the knife is closed round it already)
			if not (blade and side == "R") and hg.FistPose and hg.FistPose.Close then hg.FistPose.Close(ent, side, w) end
		end
	end
end

local function Stomp(ent, ply, wep, style, t, len)
	local pelvis, planted, rest = PosOf(ent, B .. "Pelvis"), PosOf(ent, B .. "L_Foot"), PosOf(ent, B .. "R_Foot")
	local hipL, kneeL = PosOf(ent, B .. "L_Thigh"), PosOf(ent, B .. "L_Calf")
	if not (pelvis and planted and rest and hipL and kneeL) then return end
	local legLen = hipL:Distance(kneeL) + kneeL:Distance(planted)
	local lb, rb = ent:LookupBone(B .. "L_Foot"), ent:LookupBone(B .. "R_Foot")
	local angL, angR = ent:GetBoneMatrix(lb):GetAngles(), ent:GetBoneMatrix(rb):GetAngles()

	local flat = Angle(0, ply.hgKickYawNow or ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()

	-- One movement: the knee is still coming up as the hips start to drop, the foot is
	-- down at 1, and the body only comes to rest on it afterwards
	local lift = Hump(t, 0, 0.74, 1.3, 0.85)
	local down = t < 0.6 and 0 or math.min(((t - 0.6) / 0.4) ^ 2 * (1.6 - 0.6 * math.min((t - 0.6) / 0.4, 1)), 1)
	if style.twice then
		-- the first one only grazes it
		lift = Hump(t, 0, 0.4, 1.3, 0.85)
		down = math.max(down, 0.8 * Hump(t, 0.28, 0.22, 0.46, 0.26))
	end
	local weight = Hump(t, 0, 0.66, 1.3, 0.85)
	-- the body gives as the foot lands and comes up again
	local sink = Hump(t, 0.72, 0.42, 1.12, 0.95)
	local air = style.hop > 0 and math.sin(math.Clamp((t - 0.36) / 0.62, 0, 1) * math.pi) ^ 1.5 * style.hop or 0

	local own = ply == LocalPlayer() and hg.ThroughOwnEyes()
	local armed = IsValid(wep) and not wep.GetFists
	local lean = Lerp(Ease((t - 0.5) / 0.62), style.lean[1], style.lean[2]) * weight
	-- a squat before the jump
	local crouch = style.hop > 0 and 4 * Hump(t, 0, 0.3, 0.24, 0.26) or 0

	-- The shoulders wind up against the leg, come round over it, hunch as it lands and
	-- take the jolt. With two stamps, twice
	-- (raised fists are a stance that is bent forward already)
	local fists = not armed and IsValid(wep) and wep:GetFists()
	local blade = armed and wep.ismelee
	local much = blade and 0.75 or armed and 0.55 or fists and 0.7 or 1
	local shock = Shock(ply, t, len) * much
	local up = lift * (1 - down)
	local wind = Lerp(Ease((t - 0.52) / 0.56), -15, 14) * weight * much
	local hunch = (13 * sink - 7 * up) * much
	local tip = (11 * up - 6 * sink) * much
	-- the arms start a little before the leg and are the last to come to rest
	local swing = Hump(t, 0, 0.36, 1.45, 0.75)
	local free = not armed and IsValid(wep)
	-- somebody with a knife stands bowed over it, legs apart, more so the further down they
	-- look: for a stomp they come up over the left foot, or the knee ends up in the chest.
	-- What is held in one hand goes along with that arm (it hangs on the hand, as in a throw)
	local bow, over = 0, vector_origin
	local loose = blade and not own and not wep.TwoHanded and not wep.hgLook and not wep.hgSwapAt and not wep.hgCharge
	if blade and not own then
		local neck = PosOf(ent, B .. "Neck1")
		if neck then
			local d = neck - pelvis
			bow = math.Clamp(math.deg(math.atan2(d:Dot(f), d.z)) - 7, 0, 65) * weight
		end
		local d = planted - pelvis
		over = (f * (d:Dot(f) * 0.75) + r * (d:Dot(r) * 0.45) + UP * math.Clamp(legLen * 0.96 - math.abs(d.z), 0, 9)) * weight
	end
	if loose then wep.hgTossHand = math.max(wep.hgTossHand or 0, CurTime() + 0.05) end

	local spot = ply:GetNWVector("hg_StompAt", planted + f * 18) + UP * 4.5
	local shift = over + UP * (air - style.drop * sink - crouch + 0.8 * lift * (1 - down)) + f * ((own and 2 or 5) * sink) - r * (1.6 * lift * (1 - down))
	if own then
		-- the chest goes with the camera
		local l = shift:Length()
		if l > 6 then shift = shift * (6 / l) end
		local x, y, z = Cam(ply, style, t, len)
		local chest = own and OwnChest(ent, f, r, pelvis, x, y, z, CamMul(ply, wep), armed) or vector_origin
		for _, side in ipairs({ "R", "L" }) do
			TurnBone(ent, B .. side .. "_Thigh", pelvis, r, -lean * 0.2, 0, shift)
		end
		TurnBone(ent, B .. "Pelvis", pelvis, r, -lean * 0.2, 0, shift, true)
		TurnBone(ent, B .. "Spine", pelvis, r, -lean * 0.15, 0, LerpVector(0.35, shift, chest), true)
		TurnBone(ent, B .. "Spine1", pelvis, r, -lean * 0.1, wind * 0.4, LerpVector(0.7, shift, chest), true)
		-- and it works round the neck, which stays under your eyes
		local neck = PosOf(ent, B .. "Neck1")
		if neck then
			local kept = armed and KeepHands(ent, true) or nil
			TurnBone(ent, B .. "Spine2", neck, r, -hunch * 0.6 - 4 * shock, wind, UP * (0.8 * up - 1.2 * sink), nil, f, tip * 0.6)
			if kept then PutHands(ent, kept) end
		end
	else
		local kept = armed and not loose and KeepHands(ent, false, wep) or nil
		lean = lean * (blade and 0.7 or fists and 0.4 or much)
		TurnBone(ent, B .. "Pelvis", pelvis, r, bow * 0.3 - lean * 0.4, -wind * 0.6, shift, nil, f, tip * 0.6)
		local waist = PosOf(ent, B .. "Spine1") or pelvis
		TurnBone(ent, B .. "Spine1", waist, r, bow * 0.45 - lean * 0.35 - hunch * 0.5 - 5 * shock, wind * 0.9, vector_origin, nil, f, tip * 0.4)
		local chest = PosOf(ent, B .. "Spine2")
		if chest then TurnBone(ent, B .. "Spine2", chest, r, bow * 0.25 - lean * 0.25 - hunch * 0.5 - 4 * shock, wind * 0.8, vector_origin) end
		-- the eyes never leave the spot
		local neck = PosOf(ent, B .. "Neck1")
		if neck then TurnBone(ent, B .. "Neck1", neck, r, lean * 0.3 - bow * 0.6 + hunch * 0.6 - 9 * weight - 6 * shock, -wind * 1.1, vector_origin, nil, f, -tip * 0.8) end
		if kept then PutHands(ent, kept) end
	end
	if free or loose then StompArms(ent, style, t, f, r, shock, swing, own, loose) end

	hg.ReachLimb(ent, B .. "L_Thigh", B .. "L_Calf", B .. "L_Foot", planted + UP * (air * 0.9) - f * (air * 0.35), f - r * 0.2)
	-- up on the ball of the foot at the top, flat again for the weight
	local tip = 5 * lift * (1 - down)
	angL:RotateAroundAxis(r, -tip - (air > 0 and 24 * math.min(air / 6, 1) or 0))
	TurnFoot(ent, lb, angL)

	local hip = PosOf(ent, B .. "R_Thigh")
	if not hip then return end
	local top = hip + f * (style.knee[1] * legLen) + UP * (style.knee[2] * legLen)
	local path = LerpVector(down, top, spot)
	if style.swing then
		-- a leg swung over the top comes down in an arc in front of you
		path = path + f * (math.sin(down * math.pi) * 7)
	end
	local foot = LerpVector(lift, rest, path)
	-- on the way home it steps, it does not slide
	if t > 1.3 then foot = foot + UP * (math.sin(Ease((t - 1.3) / 0.85) * math.pi) * 4) end
	hg.ReachLimb(ent, B .. "R_Thigh", B .. "R_Calf", B .. "R_Foot", foot, f * Lerp(lift, 1, 0.75) + UP * (0.7 * lift) + r * 0.12, 0.998)
	-- toes up on the way, the sole flat when it is there
	angR:RotateAroundAxis(r, 24 * lift * (1 - Ease((t - 0.62) / 0.4)))
	angR:RotateAroundAxis(UP, style.twist * Ease((t - 1.06) / 0.4) * lift)
	TurnFoot(ent, rb, angR)
end

function hg.StyledKick(ent, ply, wep, style)
	local start, len = ply:GetNWFloat("hg_CustomAnimStartTime", 0), ply:GetNWFloat("hg_CustomAnimDelay", 0)
	if len <= 0 then return end
	local t = KickTime(ply, start, len)
	if t < 0 or t > (style.last or 2.42) then return end
	local _, off = KickYaw(ply, t, style.last or 2.42)
	Face(ent, ply, wep, off)
	if style.hop then
		if t >= 0 and t < 2.2 then Stomp(ent, ply, wep, style, t, len) end
		return
	end
	if style.pose then return style.pose(ent, ply, wep, style, t, len) end
	if t < 0 or t > 2.42 then return end

	local pelvis, planted, rest = PosOf(ent, B .. "Pelvis"), PosOf(ent, B .. "L_Foot"), PosOf(ent, B .. "R_Foot")
	local hipL, kneeL = PosOf(ent, B .. "L_Thigh"), PosOf(ent, B .. "L_Calf")
	if not (pelvis and planted and rest and hipL and kneeL) then return end
	local legLen = hipL:Distance(kneeL) + kneeL:Distance(planted)
	local lf = ent:LookupBone(B .. "L_Foot")
	local footAng = ent:GetBoneMatrix(lf):GetAngles()
	local rf = ent:LookupBone(B .. "R_Foot")
	local kickAng = ent:GetBoneMatrix(rf):GetAngles()

	-- One movement, but not one speed: the knee swings up, and only from there the shin is
	-- thrown out, faster and faster until the sole is there at 1. What it hits stops it.
	-- Then the leg folds the way it came, and the foot is set down.
	local lift = Hump(t, 0, 0.68, 1.4, 0.84)
	local throw = math.Clamp((t - 0.58) / 0.42, 0, 1)
	local out = throw * throw * (1.7 - 0.7 * throw) * (1 - Ease((t - 1.1) / 0.56))
	-- it gives a little against what it hit
	local shock, miss = Shock(ply, t, len)
	-- nothing there: the leg takes you along with it, and the foot comes down hard
	local over = Hump(t, 1, 0.36, 1.3, 0.7) * miss
	local jolt = t > 1 and t < 1.3 and math.sin((t - 1) / 0.3 * math.pi) * (1.3 - t) / 0.3 or 0
	local weight = Hump(t, 0, 0.6, 1.5, 0.9)
	-- the hips are driven through it, the shoulders fall back against them
	local back = Hump(t, 0.4, 0.6, 1.16, 0.96)
	-- the arms come a little after the hips
	local arms = Hump(t, 0.5, 0.54, 1.16, 0.9)
	-- the left knee gives as the weight comes onto it, and again as the foot comes down
	local dip = 1.7 * Hump(t, 0, 0.24, 0.2, 0.36) + 1.1 * jolt + (1.8 + 1.2 * miss) * Hump(t, 1.82, 0.3, 2.06, 0.34) + 0.8 * shock

	local look = ply:EyeAngles()
	local pitch = math.NormalizeAngle(look.p)
	local flat = Angle(0, ply.hgKickYawNow or look.y, 0)
	local f, r = flat:Forward(), flat:Right()

	local own = ply == LocalPlayer() and hg.ThroughOwnEyes()
	local armed = IsValid(wep) and not wep.GetFists
	-- curled over the knee first, then thrown open
	local lean = Lerp(back, -10, style.lean) * weight - 13 * over
	local yaw = Lerp(back, -9, style.turn) * weight + 5 * over
	local tip = Lerp(back, 4, style.roll) * weight - 4 * over

	-- where the hips have to be for the left leg to stand under them
	local function Shift(part, lim)
		local turn = Angle()
		turn:RotateAroundAxis(UP, yaw * part)
		turn:RotateAroundAxis(r, lean * 0.55 * part)
		turn:RotateAroundAxis(f, -tip * 0.6 * part)
		local off = hipL - pelvis
		off:Rotate(turn)
		local want = planted + UP * (legLen * Lerp(back, 0.95, style.stand)) + f * (Lerp(back, -1.5, style.thrust) + 2 * over)
		local d = (want - pelvis - off) * weight - UP * dip
		local l = d:Length()
		return l > lim and d * (lim / l) or d
	end

	if own then
		-- The chest goes where your eyes go. The hips and the waist go with the leg.
		local x, y, z = Cam(ply, style, t, len)
		local chest = own and OwnChest(ent, f, r, pelvis, x, y, z, CamMul(ply, wep), armed) or vector_origin
		local shift = Shift(0.8, 6)
		for _, side in ipairs({ "R", "L" }) do
			TurnBone(ent, B .. side .. "_Thigh", pelvis, r, lean * 0.3, yaw * 0.8, shift, nil, f, tip * 0.5)
		end
		TurnBone(ent, B .. "Pelvis", pelvis, r, lean * 0.3, yaw * 0.8, shift, true, f, tip * 0.5)
		TurnBone(ent, B .. "Spine", pelvis, r, lean * 0.2, yaw * 0.5, LerpVector(0.35, shift, chest), true, f, tip * 0.3)
		TurnBone(ent, B .. "Spine1", pelvis, r, lean * 0.1, yaw * 0.25, LerpVector(0.7, shift, chest), true, f, tip * 0.15)
	else
		local kept = armed and KeepHands(ent, false, wep) or nil
		if armed then lean, yaw, tip, shock = lean * 0.5, yaw * 0.6, tip * 0.6, shock * 0.5 end
		-- the hips lead, the shoulders wind up against them and only then let go
		local wind = Lerp(arms, -11, 10) * weight * (armed and 0.5 or 1)
		TurnBone(ent, B .. "Pelvis", pelvis, r, lean * 0.55, yaw, Shift(1, 14), nil, f, tip * 0.6)
		local waist = PosOf(ent, B .. "Spine1") or pelvis
		TurnBone(ent, B .. "Spine1", waist, r, lean * 0.25 + 5 * shock, -yaw * 0.35 - wind * 0.5, vector_origin, nil, f, tip * 0.4)
		local chest = PosOf(ent, B .. "Spine2")
		if chest then TurnBone(ent, B .. "Spine2", chest, r, lean * 0.2 + 5 * shock, -yaw * 0.25 - wind * 0.6, vector_origin) end
		-- the head stays level: the eyes never leave the target
		local neck = PosOf(ent, B .. "Neck1")
		if neck then TurnBone(ent, B .. "Neck1", neck, r, -lean * 0.85 - 3 * weight - 6 * shock, -yaw * 0.4 + wind * 1.1, vector_origin, nil, f, -tip * 0.8) end

		if kept then
			PutHands(ent, kept)
		elseif IsValid(wep) and wep.GetFists then
			local fists = wep:GetFists()
			local head = PosOf(ent, B .. "Head1")
			for _, side in ipairs({ "R", "L" }) do
				local s = side == "R" and 1 or -1
				local shoulder, hand = PosOf(ent, B .. side .. "_UpperArm"), PosOf(ent, B .. side .. "_Hand")
				if head and shoulder and hand then
					local want, bend
					-- drawn up with the knee, then the arm on the kicking side is thrown down
					-- and back past the hip while the other one covers
					local high, low
					if side == "L" then
						high = head + f * 10 - r * 4 - UP * 8
						low = head + f * 9.5 - r * 3 - UP * 5
						bend = -r * 0.6 - UP
					else
						high = head + f * 8.5 + r * 6 - UP * 10
						low = shoulder - f * 3 + r * 9 - UP * 17
						bend = r * 0.7 - f - UP * 0.1
					end
					if style.arms == "guard" then
						low = LerpVector(0.8, low, head + f * (side == "L" and 11 or 8.5) + r * (3.4 * s) - UP * 1.5)
						bend = r * (0.6 * s) - UP
					elseif style.arms == "side" and side == "L" then
						-- held out behind them to balance the leg
						low = shoulder - r * 10 + f * 1 - UP * 14
						bend = -r * 0.5 - f * 0.4 - UP * 0.6
					end
					want = LerpVector(arms, high, low)
					hg.ReachLimb(ent, B .. side .. "_UpperArm", B .. side .. "_Forearm", B .. side .. "_Hand",
						LerpVector(fists and weight * arms * 0.6 or weight, hand, want), bend)
				end
			end
		end
	end

	-- the left leg: the foot stays where it stood, turned out to let the hips round
	hg.ReachLimb(ent, B .. "L_Thigh", B .. "L_Calf", B .. "L_Foot", planted, f - r * 0.25)
	local fm = ent:GetBoneMatrix(lf)
	if fm then
		footAng:RotateAroundAxis(UP, style.foot * weight)
		footAng:RotateAroundAxis(r, -5 * back) -- up on the ball of it as the hips go
		fm:SetAngles(footAng)
		hg.bone_apply_matrix(ent, lf, fm)
	end

	-- the right leg
	local hip = PosOf(ent, B .. "R_Thigh")
	if not hip then return end
	local rise = style.rise - math.max(pitch - 10, 0) + math.max(-pitch, 0) * 0.3
	if own then rise = rise + 17 end -- or you would never see it
	rise = math.rad(math.Clamp(rise, -35, 26))
	-- straight ahead of the middle of you, not of the hip it hangs from
	local ahead = f - r * 0.1
	-- the leg by its two joints, the way it really moves: how far the thigh is raised and
	-- how far the knee is bent. The foot goes where they take it, always in an arc
	local thighLen, shinLen = hipL:Distance(kneeL), kneeL:Distance(planted)
	local raise = lift * Lerp(out, 78, 88 + math.deg(rise)) -- from hanging down
	local bend = lift * Lerp(out, 112, 3) + 8 * lift * (1 - lift) + 13 * jolt
	raise, bend = math.rad(raise), math.rad(bend)
	local kneeAt = ahead * (math.sin(raise) * thighLen) - UP * (math.cos(raise) * thighLen)
	local foot = hip + kneeAt + ahead * (math.sin(raise - bend) * shinLen) - UP * (math.cos(raise - bend) * shinLen)
	-- off the ground and back onto it from where it stood
	foot = LerpVector(Ease(lift / 0.45), rest, foot)
	hg.ReachLimb(ent, B .. "R_Thigh", B .. "R_Calf", B .. "R_Foot", foot, f + UP * Lerp(lift, 0.1, 0.9) + (style.heel and r * (0.6 * lift) or vector_origin), 0.998)
	-- the foot belongs to the shin: it hangs from it a little while the knee comes up, then
	-- the toes are pulled up and back so that the sole gets there first
	kickAng:RotateAroundAxis(r, (math.deg(raise - bend) + Lerp(out, -16, 4)) * Ease(lift / 0.5))
	if style.heel then kickAng:RotateAroundAxis(f, 38 * out * lift) end
	TurnFoot(ent, rf, kickAng)
end