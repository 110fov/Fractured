-- Shared arm / hand posing for the scripted hand animations: holding a cut wrist
-- (autorun/sh_arm_artery.lua), holding a slit throat (autorun/sh_neck_slash.lua),
-- looting (hud/cl_frac_loot_menu.lua) and Evaluate (cl_evaluate.lua).
--
-- Everything here runs inside hg.MainTPIKFunction (cl_tpik.lua), on the bones
-- that are about to be drawn. Targets are given relative to the chest, with the
-- walk cycle's bob smoothed out of it, so the hands move with the body instead of
-- swinging against it.

local H = {}
hg = hg or {}
hg.FracHands = H

H.EMPTY = { weapon_hands_sh = true, weapon_hg_coolhands = true }

local function BoneMat(e, name)
	local b = e:LookupBone(name)
	if not b then return end
	return e:GetBoneMatrix(b), b
end
H.BoneMat = BoneMat

function H.Ease(x)
	x = math.Clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local Ease = H.Ease

---------------------------------------------------------------------------
-- the chest frame: mid (between the shoulders), fwd / right / up, both shoulders
---------------------------------------------------------------------------
function H.Frame(ply)
	local fr = ply.fracFrame
	local n = FrameNumber()
	if fr and fr.n == n then return fr end

	local ml, mr = BoneMat(ply, "ValveBiped.Bip01_L_UpperArm"), BoneMat(ply, "ValveBiped.Bip01_R_UpperArm")
	if not ml or not mr then return end
	local l, r = ml:GetTranslation(), mr:GetTranslation()
	local now = CurTime()
	if not fr or now - fr.at > 0.25 or now < fr.at then
		fr = { at = now, fresh = true }
		ply.fracFrame = fr
	end
	local dt = now - fr.at
	fr.at, fr.n = now, n

	local pos = ply:GetPos()
	local rel = (l + r) * 0.5 - pos
	if fr.fresh or fr.rel:DistToSqr(rel) > 1600 then
		fr.rel = rel
	else
		fr.rel = LerpVector(1 - math.exp(-dt * 11), fr.rel, rel)
	end

	-- the shoulders swing left and right with every step: only their average counts
	local eyeYaw = ply:EyeAngles().y
	local diff = math.Clamp(math.AngleDifference((r - l):Angle().y + 90, eyeYaw), -70, 70)
	fr.diff = fr.fresh and diff or Lerp(1 - math.exp(-dt * 4), fr.diff, diff)
	fr.fresh = nil

	local yaw = Angle(0, eyeYaw + fr.diff, 0)
	fr.mid = pos + fr.rel
	fr.fwd, fr.right, fr.up = yaw:Forward(), yaw:Right(), Vector(0, 0, 1)
	fr.L, fr.R = l, r
	return fr
end

-- a hand's angle from where the fingers point and where the palm faces
function H.PalmAngle(fingers, normal)
	local f = fingers:GetNormalized()
	local n = normal - f * normal:Dot(f)
	if n:LengthSqr() < 0.0001 then n = f:Angle():Up() end
	n:Normalize()
	return f:AngleEx(n:Cross(f))
end

-- where the wrist has to be for the middle of the palm to be at `palm`
function H.WristFor(palm, ang)
	return palm - ang:Forward() * 3.5 - ang:Right() * 0.9
end

-- keep a target close enough that the elbow stays bent
function H.Reach(fr, side, pos, len)
	local s = fr[side]
	local d = pos - s
	local l = d:Length()
	if l <= len then return pos end
	return s + d * (len / l)
end

-- move a hand `w` of the way from the animation to a wrist position / angle
function H.Place(ply, wpn, side, pos, ang, w)
	local m = BoneMat(ply, "ValveBiped.Bip01_" .. side .. "_Hand")
	if not m then return end
	if w < 1 then
		pos = LerpVector(w, m:GetTranslation(), pos)
		ang = LerpAngle(w, m:GetAngles(), ang)
	end
	if side == "L" then
		hg.DragLeftHand_Ex(ply, wpn, Vector(pos), ang)
	else
		hg.DragRightHand_Ex(ply, wpn, Vector(pos), ang)
	end
end

---------------------------------------------------------------------------
-- elbows: without a direction the solver may put them inside the body
---------------------------------------------------------------------------
function H.Pole(ply, side, pos)
	local t = ply.fracPoles
	if not t then t = {} ply.fracPoles = t end
	t[side] = pos
	t[side .. "n"] = FrameNumber()
end

-- out to the side and down: clear of the ribs and of the other arm
function H.ElbowOut(ply, fr, side, out, down, fwd)
	local s = side == "R" and 1 or -1
	H.Pole(ply, side, fr[side] + fr.right * (s * out) - fr.up * down + fr.fwd * fwd)
end

local function PoleHook(side)
	return function(ply)
		local t = ply.fracPoles
		if t and t[side .. "n"] == FrameNumber() then return t[side] end
	end
end
hook.Add("IKPoleLeftArm", "frac_hands", PoleHook("L"))
hook.Add("IKPoleRightArm", "frac_hands", PoleHook("R"))

---------------------------------------------------------------------------
-- fingers, after the arm IK. y1..y3: how far each joint bends (negative closes)
---------------------------------------------------------------------------
local JOINTS = { "", "1", "2" }

-- o: { y1, y2, y3, w =, amp =, rate =, lag =, thumb = Angle }
function H.Fingers(ply, side, o)
	local t = ply.fracFingers
	if not t then t = {} ply.fracFingers = t end
	o.n = FrameNumber()
	t[side] = o
end

local function Chain(ent, prefix, hand, fn)
	local oldP, oldA = hand:GetTranslation(), hand:GetAngles()
	local newP, newA = oldP, oldA
	for j = 1, 3 do
		local m, id = BoneMat(ent, prefix .. JOINTS[j])
		if not m then return end
		local mp, ma = m:GetTranslation(), m:GetAngles()
		local lp, la = WorldToLocal(mp, ma, oldP, oldA)
		fn(la, j)
		oldP, oldA = mp, ma
		newP, newA = LocalToWorld(lp, la, newP, newA)
		m:SetTranslation(newP)
		m:SetAngles(newA)
		ent:SetBoneMatrix(id, m)
	end
end

local function Curl(ent, side, o)
	local w = o.w or 1
	if w <= 0.01 then return end
	local hand = BoneMat(ent, "ValveBiped.Bip01_" .. side .. "_Hand")
	if not hand then return end
	local now = CurTime()
	local prefix = "ValveBiped.Bip01_" .. side .. "_Finger"
	for f = 1, 4 do
		local k = 1 + (o.amp or 0) * math.sin(now * (o.rate or 0) - f * (o.lag or 0.45))
		Chain(ent, prefix .. f, hand, function(la, j)
			la.p = Lerp(w, la.p, math.Clamp(la.p, -12, 12))
			la.r = Lerp(w, la.r, math.Clamp(la.r, -20, 20))
			la.y = Lerp(w, la.y, o[j] * k)
		end)
	end
	if o.thumb then
		Chain(ent, prefix .. "0", hand, function(la)
			la.p = la.p + o.thumb.p * w
			la.y = la.y + o.thumb.y * w
			la.r = la.r + o.thumb.r * w
		end)
	end
end

function H.AfterIK(ply, ent)
	if ent ~= ply then return end
	local t = ply.fracFingers
	if t then
		local n = FrameNumber()
		if t.L and t.L.n == n then Curl(ent, "L", t.L) end
		if t.R and t.R.n == n then Curl(ent, "R", t.R) end
	end

	-- where a held wrist ended up: its blood starts here (organism/tier_1/cl_main.lua)
	local side = ply.fracWristSide
	if side then
		local hand = BoneMat(ent, "ValveBiped.Bip01_" .. side .. "_Hand")
		local fore = BoneMat(ent, "ValveBiped.Bip01_" .. side .. "_Forearm")
		if hand and fore then
			local wrist, elbow = hand:GetTranslation(), fore:GetTranslation()
			ply.fracWristAt = {
				side = side, at = CurTime(),
				pos = wrist + (elbow - wrist):GetNormalized() * 1.8 - Vector(0, 0, 1.2),
				elbow = elbow - Vector(0, 0, 1.4),
			}
		end
	end
end

-- drop points for a wrist wound: under the wrist, and the elbow the blood runs down to
function hg.WristBloodPoint(ent, kind)
	local w = ent.fracWristAt
	if not w or CurTime() - w.at > 0.1 or w.at > CurTime() then return end
	if w.side ~= (kind == "lwristartery" and "L" or "R") then return end
	return w.pos, w.elbow
end

---------------------------------------------------------------------------
-- holding an opened wrist (state and timing: autorun/sh_arm_artery.lua)
---------------------------------------------------------------------------
-- true when the arm IK can do the hold; otherwise sh_arm_artery's bone pose does
function hg.WristUsesIK(ply)
	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) or not H.EMPTY[wep:GetClass()] or ply:InVehicle() then return false end
	return hg.ShouldTPIK and hg.ShouldTPIK(ply) or false
end

local THUMB_GRIP = Angle(-24, 22, 0)

function hg.WristHands(ply, ent, wpn)
	ply.fracWristSide = nil
	if ent ~= ply or not IsValid(wpn) or not H.EMPTY[wpn:GetClass()] or ply:InVehicle() then return end
	local ease = ply.ZC_AA_Ease or 0
	if ease <= 0 or ply.ZC_AA_FumblePosed then return end
	if ply:GetNWBool("ZC_NeckStagger", false) or IsValid(ply:GetNWEntity("FracLootEnt")) then return end
	local fr = H.Frame(ply)
	if not fr then return end

	local cut = ply:GetNWBool("ZC_AA_SideR", false) and "R" or "L"
	local other = cut == "R" and "L" or "R"
	local s = cut == "R" and 1 or -1
	local canCut = cut == "R" and hg.CanUseRightHand(ply) or cut == "L" and hg.CanUseLeftHand(ply)
	local canOther = other == "R" and hg.CanUseRightHand(ply) or other == "L" and hg.CanUseLeftHand(ply)

	-- the cut arm comes up first, the other hand reaches over, then the fingers
	-- close. Letting go runs the same thing backwards.
	local wCut = Ease(ease / 0.65)
	local wGrab = Ease((ease - 0.25) / 0.6)
	local wGrip = Ease((ease - 0.72) / 0.28)

	local now = CurTime()
	local fwd, right, up = fr.fwd, fr.right, fr.up
	-- one slow breath and a faint shiver, shared by both hands so the grip never slides
	local shake = up * (math.sin(now * 1.5) * 0.22 + math.sin(now * 23) * 0.05)
		+ right * (math.sin(now * 19 + 1) * 0.06)

	local wrist = fr.mid + fwd * 12.5 - up * 4.5 + right * (s * 1.5) + shake
	wrist = H.Reach(fr, cut, wrist, 20)
	-- the elbow hangs at the side: this is the direction the forearm then has
	local fore = (fwd * 0.69 - right * (s * 0.6) + up * 0.4):GetNormalized()

	if canCut then
		local fingers = fwd * 0.5 - right * (s * 0.55) + up * 0.62
		H.ElbowOut(ply, fr, cut, 9, 18, 2)
		H.Place(ply, wpn, cut, wrist, H.PalmAngle(fingers, up * 0.8 - fwd * 0.6), wCut)
		-- limp, half closed
		H.Fingers(ply, cut, { -20, -30, -20, w = wCut * 0.9, amp = 0.12, rate = 5, lag = 1.1 })
		ply.fracWristSide = wCut > 0.4 and cut or nil
	end

	if canOther then
		-- the other hand lies across the inside of the wrist, palm on the cut,
		-- fingers round the outer edge
		local across = right * s - fore * (right * s):Dot(fore)
		across:Normalize()
		local press = fore:Cross(across)
		if press.z > 0 then press = -press end
		local squeeze = math.max(0, math.sin(now * 1.15)) ^ 3
		local grip = wrist - fore * 2.3
		local ang = H.PalmAngle(across, press)
		local pos = grip - ang:Forward() * 3.3 - ang:Right() * (2.1 - squeeze * 0.15)
		-- it comes in from above, not through the other arm
		pos = pos + (up * 5 + fwd * 1.5) * (1 - wGrab) * Ease(wGrab * 3)
		pos = H.Reach(fr, other, pos, 21)
		H.ElbowOut(ply, fr, other, 11, 17, 1)
		H.Place(ply, wpn, other, pos, ang, wGrab)
		local k = 1 + squeeze * 0.12
		H.Fingers(ply, other, { Lerp(wGrip, -8, -44 * k), Lerp(wGrip, -12, -58 * k), Lerp(wGrip, -8, -36 * k),
			w = wGrab, amp = 0.03, rate = 9, lag = 1.7,
			thumb = other == "R" and THUMB_GRIP * wGrip or nil })
	end
end

---------------------------------------------------------------------------
-- holding a slit throat on your feet (state: autorun/sh_neck_slash.lua)
---------------------------------------------------------------------------
function hg.NeckUsesIK(ply)
	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) or ply:InVehicle() then return false end
	return hg.ShouldTPIK and hg.ShouldTPIK(ply) or false
end

function hg.NeckHands(ply, ent, wpn)
	if ent ~= ply or not IsValid(wpn) or ply:InVehicle() then return end
	local st = ply.fracNeckHold
	local on = ply:GetNWBool("ZC_NeckStagger", false) and ply:Alive()
	if not on and not st then return end
	if not st then
		st = { L = 0, R = 0, at = CurTime() }
		ply.fracNeckHold = st
	end
	local now = CurTime()
	if now ~= st.at then
		local dt = math.Clamp(now - st.at, 0, 0.1)
		st.at = now
		local both = on and ply:GetNWBool("ZC_NeckBoth", false)
		-- the first hand flies up, the second follows; they come off slower
		st.L = math.Approach(st.L, on and 1 or 0, dt / (on and 0.38 or 0.55))
		st.R = math.Approach(st.R, (both and st.L > 0.45) and 1 or 0, dt / (both and 0.45 or 0.55))
	end
	if st.L <= 0 and st.R <= 0 then
		if not on then ply.fracNeckHold = nil end
		return
	end

	local neckM = BoneMat(ply, "ValveBiped.Bip01_Neck1")
	local headM = BoneMat(ply, "ValveBiped.Bip01_Head1")
	local fr = H.Frame(ply)
	if not neckM or not headM or not fr then return end

	-- the throat itself, from the bones being drawn: the hands stay on the skin
	-- however the head hangs or the body sways
	local neck, head = neckM:GetTranslation(), headM:GetTranslation()
	local axis = head - neck
	if axis:LengthSqr() < 0.1 then axis = Vector(0, 0, 1) end
	axis:Normalize()
	local face = fr.fwd - axis * fr.fwd:Dot(axis)
	face:Normalize()
	local side = axis:Cross(face) -- to the left
	local throat = neck + axis * 0.9 + face * 2.9

	-- clamping hard, slackening, clamping again
	local pulse = 0.5 + 0.5 * math.sin(now * 3.4)
	local shiver = side * (math.sin(now * 21) * 0.07) + axis * (math.sin(now * 17 + 1) * 0.07)

	for i = 1, 2 do
		local S = i == 1 and "L" or "R"
		local w = Ease(st[S])
		local free = S == "L" and hg.CanUseLeftHand(ply) or S == "R" and hg.CanUseRightHand(ply)
		if w > 0.01 and free then
			local s = S == "R" and 1 or -1
			-- fingers run round the far side of the neck; the right hand lies over the left
			local palm = throat + side * (s * -0.5) + face * (0.5 + (i - 1) * 1.5 - pulse * 0.15)
				- axis * ((i - 1) * 1.1) + shiver
			local fingers = side * s + axis * 0.38 - face * 0.12
			local ang = H.PalmAngle(fingers, -face)
			local pos = H.WristFor(palm, ang)
			-- up in front of the chest rather than through it
			pos = pos + fr.fwd * (5 * math.sin(math.min(w, 1) * math.pi) * (1 - w * 0.5))
			H.ElbowOut(ply, fr, S, 8, 16, 7)
			H.Place(ply, wpn, S, pos, ang, w)
			local c = 0.75 + 0.35 * pulse
			H.Fingers(ply, S, { -26 * c, -36 * c, -22 * c, w = Ease((st[S] - 0.5) / 0.5), amp = 0.06, rate = 8, lag = 1.3 })
		end
	end
end
