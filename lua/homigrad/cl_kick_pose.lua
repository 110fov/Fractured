-- The standing kicks (hg_kick). The whole body is posed here, frame by frame, over
-- the ordinary standing animation: the weight goes onto the left leg, the right
-- knee is pulled up to the chest, and the leg is thrust straight out from the hip
-- while the body leans back away from it.
--
-- hg.StyledKick(ent, ply, wep) is called from hg.ApplyKickPose (cl_tpik.lua). The
-- server picks the style (legkick/sv_legkick.lua) and lands the blow at t = 1.
-- Stomps (styles 4 to 7) are posed the same way, onto the spot the server picked
-- (hg_StompAt). Crouched kicks and one of the stomps are the recorded animations (style 1).

hg = hg or {}

-- lean: how far back at the end, in degrees. stand: how straight the leg under you
-- is. rise: how far above level the leg goes out. knee: where the foot is with the
-- knee drawn up, in leg lengths forward / up from the hip. turn: how far the
-- kicking hip comes round with it. thrust: how far the hips go into it
local KICKS = {
	-- the push kick of a boxer at the bag: well back, hands at the chin
	[2] = { lean = 29, stand = 0.965, rise = 6, knee = { 0.43, -0.28 }, turn = 20, thrust = 2.5, foot = 30, arms = "guard" },
	-- the big straight one: tall on the left leg, arms loose
	[3] = { lean = 18, stand = 0.98, rise = 2, knee = { 0.46, -0.36 }, turn = 12, thrust = 4, foot = 18, arms = "loose" },
	-- the side kick: the hips all the way round, the heel first, the body laid out behind it
	[8] = { lean = 32, stand = 0.97, rise = 3, knee = { 0.36, -0.2 }, turn = 40, thrust = 4, foot = 52, arms = "side", heel = true },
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
	local style = KICKS[ply:GetNWInt("hg_KickStyle", 1)]
	local anim = ply:GetNWString("hg_CustomAnim", "")
	if style and string.StartWith(anim, "kick_") then return style end
	return anim == "curbstomp_base" and STOMPS[ply:GetNWInt("hg_KickStyle", 1)] or nil
end

-- turns a bone, and all that hangs on it, round a point and moves it
local function TurnBone(ent, name, pivot, axis, lean, yaw, shift, alone)
	local b = ent:LookupBone(name)
	local m = b and ent:GetBoneMatrix(b)
	if not m then return end
	local turn = Angle()
	turn:RotateAroundAxis(UP, yaw)
	turn:RotateAroundAxis(axis, lean)
	local pos, ang, scale = m:GetTranslation(), m:GetAngles(), m:GetScale()
	local off = pos - pivot
	off:Rotate(turn)
	ang:RotateAroundAxis(UP, yaw)
	ang:RotateAroundAxis(axis, lean)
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

-- the hands as they were (on a weapon), to be put back once the chest has moved
local function KeepHands(ent)
	local out = {}
	for _, side in ipairs({ "R", "L" }) do
		local b = ent:LookupBone(B .. side .. "_Hand")
		local m = b and ent:GetBoneMatrix(b)
		local shoulder, elbow = PosOf(ent, B .. side .. "_UpperArm"), PosOf(ent, B .. side .. "_Forearm")
		if m and shoulder and elbow then
			local pos = m:GetTranslation()
			out[#out + 1] = { side, b, pos, m:GetAngles(), elbow - (shoulder + pos) * 0.5 }
		end
	end
	return out
end

local function PutHands(ent, kept)
	for _, h in ipairs(kept) do
		hg.ReachLimb(ent, B .. h[1] .. "_UpperArm", B .. h[1] .. "_Forearm", B .. h[1] .. "_Hand", h[3], h[5], 0.998)
		local m = ent:GetBoneMatrix(h[2])
		if m then
			m:SetTranslation(h[3])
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

hg.PoseTools = { TurnBone = TurnBone, PosOf = PosOf, Smooth = Smooth }

-- how far into the kick; 1 is the moment it hits (cycle 0.33 on the server). It
-- stands still for a moment when it lands on somebody (sh_hitstop.lua)
local function KickTime(ply, start, len)
	if ply.hgKickClock ~= start then
		ply.hgKickClock = start
		ply.hgHitstopOffset = nil
	end
	local now = ply.hgHitstopOffset and hg.HitstopVisualTime(ply) or CurTime()
	return (now - start) / (len * 0.33)
end

local cvThird
local function Stomp(ent, ply, wep, style, t)
	local pelvis, planted, rest = PosOf(ent, B .. "Pelvis"), PosOf(ent, B .. "L_Foot"), PosOf(ent, B .. "R_Foot")
	local hipL, kneeL = PosOf(ent, B .. "L_Thigh"), PosOf(ent, B .. "L_Calf")
	if not (pelvis and planted and rest and hipL and kneeL) then return end
	local legLen = hipL:Distance(kneeL) + kneeL:Distance(planted)
	local lb, rb = ent:LookupBone(B .. "L_Foot"), ent:LookupBone(B .. "R_Foot")
	local angL, angR = ent:GetBoneMatrix(lb):GetAngles(), ent:GetBoneMatrix(rb):GetAngles()

	local flat = Angle(0, ply:EyeAngles().y, 0)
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

	cvThird = cvThird or GetConVar("hg_thirdperson")
	local own = ply == LocalPlayer() and not (cvThird and cvThird:GetBool())
	local armed = IsValid(wep) and not wep.GetFists
	local lean = Lerp(Ease((t - 0.5) / 0.62), style.lean[1], style.lean[2]) * weight
	-- a squat before the jump
	local crouch = style.hop > 0 and 4 * Hump(t, 0, 0.3, 0.24, 0.26) or 0

	local spot = ply:GetNWVector("hg_StompAt", planted + f * 18) + UP * 4.5
	local shift = UP * (air - style.drop * sink - crouch + 0.8 * lift * (1 - down)) + f * ((own and 2 or 5) * sink) - r * (1.6 * lift * (1 - down))
	if own or armed then
		-- the chest stays with the camera and the weapon
		local l = shift:Length()
		if l > 6 then shift = shift * (6 / l) end
		for _, side in ipairs({ "R", "L" }) do
			TurnBone(ent, B .. side .. "_Thigh", pelvis, r, -lean * 0.2, 0, shift)
		end
		TurnBone(ent, B .. "Pelvis", pelvis, r, -lean * 0.2, 0, shift, true)
		TurnBone(ent, B .. "Spine", pelvis, r, -lean * 0.15, 0, shift * 0.6, true)
		TurnBone(ent, B .. "Spine1", pelvis, r, -lean * 0.1, 0, shift * 0.25, true)
	else
		-- the shoulders wind up against the leg, come round over it and take the jolt
		local kept = armed and KeepHands(ent) or nil
		local much = armed and 0.6 or 1
		local wind = Lerp(Ease((t - 0.5) / 0.6), -8, 9) * weight * much
		lean = lean * much
		TurnBone(ent, B .. "Pelvis", pelvis, r, -lean * 0.4, -wind * 0.6, shift)
		local waist = PosOf(ent, B .. "Spine1") or pelvis
		TurnBone(ent, B .. "Spine1", waist, r, -lean * 0.35, wind * 0.9, vector_origin)
		local chest = PosOf(ent, B .. "Spine2")
		if chest then TurnBone(ent, B .. "Spine2", chest, r, -lean * 0.25, wind * 0.7, vector_origin) end
		-- the eyes never leave the spot
		local neck = PosOf(ent, B .. "Neck1")
		if neck then TurnBone(ent, B .. "Neck1", neck, r, lean * 0.3 - 9 * weight, -wind, vector_origin) end
		if kept then
			PutHands(ent, kept)
		elseif IsValid(wep) and wep.GetFists and not wep:GetFists() then
			-- arms up and out for balance as the knee comes up, thrown down and back with
			-- the foot, then swinging loose
			for _, side in ipairs({ "R", "L" }) do
				local s = side == "R" and 1 or -1
				local shoulder, hand = PosOf(ent, B .. side .. "_UpperArm"), PosOf(ent, B .. side .. "_Hand")
				if shoulder and hand then
					local high = shoulder + r * (11 * s) + f * (side == "L" and 9 or -2) - UP * (side == "L" and 9 or 12)
					local low = shoulder + r * (9 * s) - f * (side == "L" and 1 or 7) - UP * 17
					local want = LerpVector(Ease((t - 0.52) / 0.72), high, low)
					hg.ReachLimb(ent, B .. side .. "_UpperArm", B .. side .. "_Forearm", B .. side .. "_Hand",
						LerpVector(weight, hand, want), r * (0.7 * s) - f * 0.7 - UP * 0.3)
				end
			end
		end
	end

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
	if style.hop then
		if t >= 0 and t < 2.2 then Stomp(ent, ply, wep, style, t) end
		return
	end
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
	local jolt = t > 1 and t < 1.3 and math.sin((t - 1) / 0.3 * math.pi) * (1.3 - t) / 0.3 or 0
	local weight = Hump(t, 0, 0.6, 1.5, 0.9)
	-- the hips are driven through it, the shoulders fall back against them
	local back = Hump(t, 0.4, 0.6, 1.16, 0.96)
	-- the arms come a little after the hips
	local arms = Hump(t, 0.5, 0.54, 1.16, 0.9)
	-- the left knee gives as the weight comes onto it, and again as the foot comes down
	local dip = 1.7 * Hump(t, 0, 0.24, 0.2, 0.36) + 1.1 * jolt + 1.6 * Hump(t, 1.82, 0.36, 2.1, 0.32)

	local look = ply:EyeAngles()
	local pitch = math.NormalizeAngle(look.p)
	local flat = Angle(0, look.y, 0)
	local f, r = flat:Forward(), flat:Right()

	cvThird = cvThird or GetConVar("hg_thirdperson")
	local own = ply == LocalPlayer() and not (cvThird and cvThird:GetBool())
	local armed = IsValid(wep) and not wep.GetFists
	local lean = Lerp(back, -4, style.lean) * weight
	local yaw = Lerp(back, -5, style.turn) * weight

	-- where the hips have to be for the left leg to stand under them
	local function Shift(part, lim)
		local turn = Angle()
		turn:RotateAroundAxis(UP, yaw * part)
		turn:RotateAroundAxis(r, lean * 0.55 * part)
		local off = hipL - pelvis
		off:Rotate(turn)
		local want = planted + UP * (legLen * Lerp(back, 0.95, style.stand)) + f * Lerp(back, 0, style.thrust)
		local d = (want - pelvis - off) * weight - UP * dip
		local l = d:Length()
		return l > lim and d * (lim / l) or d
	end

	if own or armed then
		-- The chest has to stay where it is: the weapon was put there, and your own
		-- camera sits on it. Only the hips and the waist go with the leg.
		local shift = Shift(0.8, 5)
		for _, side in ipairs({ "R", "L" }) do
			TurnBone(ent, B .. side .. "_Thigh", pelvis, r, lean * 0.3, yaw * 0.8, shift)
		end
		TurnBone(ent, B .. "Pelvis", pelvis, r, lean * 0.3, yaw * 0.8, shift, true)
		TurnBone(ent, B .. "Spine", pelvis, r, lean * 0.2, yaw * 0.5, shift * 0.6, true)
		TurnBone(ent, B .. "Spine1", pelvis, r, lean * 0.1, yaw * 0.25, shift * 0.25, true)
	else
		local kept = armed and KeepHands(ent) or nil
		if armed then lean, yaw = lean * 0.62, yaw * 0.75 end
		-- the hips lead, the shoulders wind up against them and only then let go
		local wind = Lerp(arms, -5, 6) * weight * (armed and 0.5 or 1)
		TurnBone(ent, B .. "Pelvis", pelvis, r, lean * 0.55, yaw, Shift(1, 12))
		local waist = PosOf(ent, B .. "Spine1") or pelvis
		TurnBone(ent, B .. "Spine1", waist, r, lean * 0.25, -yaw * 0.35 - wind * 0.5, vector_origin)
		local chest = PosOf(ent, B .. "Spine2")
		if chest then TurnBone(ent, B .. "Spine2", chest, r, lean * 0.2, -yaw * 0.25 - wind * 0.6, vector_origin) end
		-- the head stays level: the eyes never leave the target
		local neck = PosOf(ent, B .. "Neck1")
		if neck then TurnBone(ent, B .. "Neck1", neck, r, -lean * 0.85 - 3 * weight, -yaw * 0.4 + wind * 1.1, vector_origin) end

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