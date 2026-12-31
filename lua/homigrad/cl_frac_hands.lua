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
	H.Untwist(ply, side)
end

---------------------------------------------------------------------------
-- elbows: without a direction the solver may put them inside the body
---------------------------------------------------------------------------
-- w: how far the elbow is taken there from where it would be anyway
function H.Pole(ply, side, pos, w)
	local t = ply.fracPoles
	if not t then t = {} ply.fracPoles = t end
	t[side], t[side .. "w"] = pos, w or 1
	t[side .. "n"] = FrameNumber()
end

-- out to the side and down: clear of the ribs and of the other arm
function H.ElbowOut(ply, fr, side, out, down, fwd, w)
	local s = side == "R" and 1 or -1
	H.Pole(ply, side, fr[side] + fr.right * (s * out) - fr.up * down + fr.fwd * fwd, w)
end

local function PoleHook(side)
	return function(ply, _, pos)
		local t = ply.fracPoles
		if not t or t[side .. "n"] ~= FrameNumber() then return end
		local w = t[side .. "w"]
		if w >= 1 or not isvector(pos) then return t[side] end
		if w > 0 then return LerpVector(w, pos, t[side]) end
	end
end
hook.Add("IKPoleLeftArm", "frac_hands", PoleHook("L"))
hook.Add("IKPoleRightArm", "frac_hands", PoleHook("R"))

---------------------------------------------------------------------------
-- the wrist only bends so far. A hand is asked to lie some way; where the elbow
-- has to be for that is worked out first, and what is still too much for a wrist is
-- taken off the hand (and so off what it holds) instead of folding the arm
---------------------------------------------------------------------------
local FLEX, SIDEWAYS = 48, 30

-- where the arm solver will put the elbow (the same steps as cl_tpik.lua: solve)
function H.Elbow(ply, from, pole, hand)
	local b = ply:LookupBone("ValveBiped.Bip01_L_Forearm")
	local len = b and ply:BoneLength(b) or 0
	if len == 0 then len = 12 end
	local e = pole
	for _ = 1, 4 do
		e = hand + (e - hand):GetNormalized() * len
		e = from + (e - from):GetNormalized() * len
	end
	if from:DistToSqr(hand) < 225 then e = hand + (e - hand):GetNormalized() * len end
	return e
end

-- an elbow that lets the hand lie like that, as far as a shoulder allows
function H.ElbowFor(fr, side, pos, ang)
	local s = side == "R" and 1 or -1
	local d = pos - ang:Forward() * 13 - fr[side]
	return fr[side] + fr.right * (s * math.Clamp(d:Dot(fr.right) * s, 1.5, 15))
		+ fr.up * math.Clamp(d:Dot(fr.up), -17, -1.5) + fr.fwd * math.Clamp(d:Dot(fr.fwd), -7, 9)
end

-- nothing changes in the first two thirds of it, then it gets stiffer and stops
local function Stiff(x, lim)
	local a, free = math.abs(x), lim * 0.66
	if a <= free then return x end
	return (x < 0 and -1 or 1) * (lim - (lim - free) * math.exp((free - a) / (lim - free)))
end

-- ang, turned as little as possible to be a hand on that forearm. Second: by how much
function H.Bend(fore, ang, flexLim, sideLim)
	local f, r, u = ang:Forward(), ang:Right(), ang:Up()
	-- which way it is bent and how far; up and down it goes further than to the sides
	local y, z = fore:Dot(r), fore:Dot(u)
	local l = math.sqrt(y * y + z * z)
	if l < 0.0005 then return ang, 0 end
	y, z = y / l, z / l
	local bent = math.deg(math.atan2(l, fore:Dot(f)))
	local lim = 1 / math.sqrt((y / (flexLim or FLEX)) ^ 2 + (z / (sideLim or SIDEWAYS)) ^ 2)
	local a = math.rad(Stiff(bent, lim))
	local may = f * math.cos(a) + (r * y + u * z) * math.sin(a)
	local axis = may:Cross(fore)
	l = axis:Length()
	if l < 0.0005 then return ang, 0 end
	axis:Mul(1 / l)
	local by = math.deg(math.atan2(l, may:Dot(fore)))
	local out = Angle(ang)
	out:RotateAroundAxis(axis, by)
	return out, by
end

-- the wrist, the bent hand and the elbow for a palm that has to end up exactly at `palm`:
-- a hand that is bent afterwards slides off the thing, so they are found together
function H.Settle(ply, fr, side, palm, want, len)
	local ang, wrist, pole = want, nil, nil
	for _ = 1, 3 do
		wrist = H.Reach(fr, side, H.WristFor(palm, ang), len)
		pole = H.ElbowFor(fr, side, wrist, ang)
		ang = H.Bend((wrist - H.Elbow(ply, fr[side], pole, wrist)):GetNormalized(), want)
	end
	return H.Reach(fr, side, H.WristFor(palm, ang), len), ang, pole
end

---------------------------------------------------------------------------
-- fingers, after the arm IK. y1..y3: how far each joint bends (negative closes)
---------------------------------------------------------------------------
local JOINTS = { "", "1", "2" }

-- o: { y1, y2, y3, w =, amp =, rate =, lag =, thumb = Angle, tuck = 0..1: the thumb over the closed fingers }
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
	-- (fingers taken from an animation: sh_smoke.lua)
	if o.copy then return o.copy(ent, side, w) end
	local hand = BoneMat(ent, "ValveBiped.Bip01_" .. side .. "_Hand")
	if not hand then return end
	local now = CurTime()
	local prefix = "ValveBiped.Bip01_" .. side .. "_Finger"
	for f = 1, 4 do
		local k = 1 + (o.amp or 0) * math.sin(now * (o.rate or 0) - f * (o.lag or 0.45))
		Chain(ent, prefix .. f, hand, function(la, j)
			la.p = Lerp(w, la.p, math.Clamp(la.p, -12, 12))
			la.r = Lerp(w, la.r, math.Clamp(la.r, -20, 20))
			la.y = Lerp(w, la.y, (o.each and o.each[f] or o)[j] * k)
			-- (away from the middle finger: to the thumb's side is above zero)
			if j == 1 and o.spread then la.p = la.p + (side == "R" and 1 or -1) * o.spread[f] * w end
		end)
	end
	if o.thumb then
		Chain(ent, prefix .. "0", hand, function(la, j)
			la.p = la.p + o.thumb.p * w
			-- (only its base opens. The other two bend towards the pad: above zero)
			la.y = j == 1 and la.y + o.thumb.y * w or Lerp(w, la.y, math.max(la.y + o.thumb.y, j == 2 and 6 or 12))
			la.r = la.r + o.thumb.r * w
		end)
	end
	-- the thumb at a place of its own: along the fingers, out of the palm, to its own side
	if o.localw and o.localw * w > 0.01 then
		local hp, ha, v = hand:GetTranslation(), hand:GetAngles(), o.local_
		H.ThumbTo(ent, side, hp + ha:Forward() * v.x + ha:Right() * v.y + ha:Up() * (side == "R" and -v.z or v.z), w * o.localw, 0.9)
	end
	-- on a fingertip (1.5: between the first two)
	if o.pinchw and o.pinchw * w > 0.01 then
		local lo = math.Clamp(math.floor(o.pinch), 1, 4)
		local a, b = BoneMat(ent, prefix .. lo .. "2"), BoneMat(ent, prefix .. math.min(lo + 1, 4) .. "2")
		if a and b then
			local tip = LerpVector(o.pinch - lo, a:GetTranslation() + a:GetAngles():Forward() * 0.8, b:GetTranslation() + b:GetAngles():Forward() * 0.8)
			H.ThumbTo(ent, side, tip + hand:GetAngles():Right() * 0.3, w * o.pinchw, 0.8)
		end
	end
	-- the thumb on a button
	if o.at then H.ThumbTo(ent, side, o.at, w * (o.atw or 1), o.tip or 0.9) end
	if o.tuck and o.tuck * w > 0.01 then
		local b, d = BoneMat(ent, prefix .. "12"), BoneMat(ent, prefix .. "22")
		if not b or not d then return end
		local at = (b:GetTranslation() + d:GetTranslation() * 2) / 3
		H.ThumbTo(ent, side, at + hand:GetAngles():Right() * 0.6, w * o.tuck, 0.9)
	end
end

H.Curl = Curl
H.Chain = Chain

-- the thumb's tip goes to a point (after the arm IK), w of the way.
-- Only its base turns freely. The two joints after it are hinges: they bend towards the pad
-- (positive yaw on these skeletons, both hands) and never backwards, the last one a little more
-- than the one before it, as when something is pressed down
local THUMB = { "0", "01", "02" }
local function Flex(s) return 3 + 49 * s, 9 + 55 * s end
local function Chain(s, l1, l2, l3)
	local a, b = Flex(s)
	a, b = math.rad(a), math.rad(a + b)
	return l1 + l2 * math.cos(a) + l3 * math.cos(b), l2 * math.sin(a) + l3 * math.sin(b)
end
function H.ThumbTo(ent, side, target, w, tipLen)
	if w <= 0.01 then return end
	w = math.min(w, 1)
	local P, A, M, I = {}, {}, {}, {}
	for j = 1, 3 do
		local m, id = BoneMat(ent, "ValveBiped.Bip01_" .. side .. "_Finger" .. THUMB[j])
		if not m then return end
		P[j], A[j], M[j], I[j] = m:GetTranslation(), m:GetAngles(), m, id
	end
	local l1, l2, l3 = P[1]:Distance(P[2]), P[2]:Distance(P[3]), tipLen or 1.1
	local way = target - P[1]
	local far = way:Length()
	if far < 0.05 then return end
	way:Mul(1 / far)
	-- how far it has to bend for the tip to be as far away as the point is
	local lo, hi = 0, 1
	for _ = 1, 9 do
		local mid = (lo + hi) / 2
		local x, y = Chain(mid, l1, l2, l3)
		if x * x + y * y > far * far then lo = mid else hi = mid end
	end
	local bend = (lo + hi) / 2
	local x, y = Chain(bend, l1, l2, l3)
	local f1, f2 = Flex(bend)
	-- how the joints are now, seen from the one before
	local _, a1 = WorldToLocal(vector_origin, A[2], vector_origin, A[1])
	local _, a2 = WorldToLocal(vector_origin, A[3], vector_origin, A[2])
	a1, a2 = LerpAngle(w, a1, Angle(0, f1, 0)), LerpAngle(w, a2, Angle(0, f2, 0))
	-- the base turns until the tip points there
	local tip = A[1]:Forward() * x - A[1]:Right() * y
	tip:Normalize()
	local axis = tip:Cross(way)
	local s = axis:Length()
	if s > 0.0005 then
		axis:Mul(1 / s)
		A[1]:RotateAroundAxis(axis, math.min(math.deg(math.atan2(s, tip:Dot(way))), 75) * w)
	end
	P[2] = P[1] + A[1]:Forward() * l1
	_, A[2] = LocalToWorld(vector_origin, a1, vector_origin, A[1])
	P[3] = P[2] + A[2]:Forward() * l2
	_, A[3] = LocalToWorld(vector_origin, a2, vector_origin, A[2])
	for j = 1, 3 do
		M[j]:SetTranslation(P[j])
		M[j]:SetAngles(A[j])
		ent:SetBoneMatrix(I[j], M[j])
	end
end
---------------------------------------------------------------------------
-- the wrist's twist. The arm solver rolls the forearm by its own rule and the
-- hold rolls the hand; more than about a quarter turn between the two and the
-- skin of the wrist pinches to a thread. The forearm turns with the hand here,
-- and the upper arm takes part of that, like a real arm.
---------------------------------------------------------------------------
-- how far b is rolled around its own length, seen from a (degrees)
local function Roll(a, b)
	local f, g = a:Forward(), b:Forward()
	local up = b:Up()
	local axis = g:Cross(f)
	local s = axis:Length()
	if s > 0.001 then
		axis:Mul(1 / s)
		local c = math.Clamp(g:Dot(f), -1, 1)
		up = up * c + axis:Cross(up) * s + axis * (axis:Dot(up) * (1 - c))
	end
	return math.deg(math.atan2(up:Dot(a:Right()), up:Dot(a:Up())))
end

-- how the model itself was built, from its first (reference) pose: the roll of the
-- hand on the forearm, and how the two small bones inside the forearm lie in it
local SMALL = { Ulna = 0.42, Wrist = 0.86 } -- how much of the hand's twist each one takes
local natural = {}
local function Natural(ply, side)
	local mdl = ply:GetModel() or ""
	local n = natural[mdl]
	if not n then
		n = {}
		natural[mdl] = n
		local cs = ClientsideModel(mdl)
		if IsValid(cs) then
			cs:SetNoDraw(true)
			cs:ResetSequence(0)
			cs:SetCycle(0)
			cs:SetupBones()
			for _, s in ipairs({ "L", "R" }) do
				local pre = "ValveBiped.Bip01_" .. s .. "_"
				local fm, hm = BoneMat(cs, pre .. "Forearm"), BoneMat(cs, pre .. "Hand")
				if fm and hm then
					n[s] = { roll = Roll(fm:GetAngles(), hm:GetAngles()) }
					for name in pairs(SMALL) do
						local sm = BoneMat(cs, pre .. name)
						if sm then n[s][name] = select(2, WorldToLocal(vector_origin, sm:GetAngles(), vector_origin, fm:GetAngles())) end
					end
				end
			end
			cs:Remove()
		end
	end
	return n[side]
end

local TWIST_OK = 35
function H.Untwist(ply, side)
	local t = ply.fracUntwist
	if not t then t = {} ply.fracUntwist = t end
	t[side] = FrameNumber()
end

-- w: it comes and goes with the pose that asked for it
local function Untwist(ply, side, w)
	local rest = Natural(ply, side)
	if not rest then return end
	local pre = "ValveBiped.Bip01_" .. side
	local um, uid = BoneMat(ply, pre .. "_UpperArm")
	local fm, fid = BoneMat(ply, pre .. "_Forearm")
	local hm, hid = BoneMat(ply, pre .. "_Hand")
	if not um or not fm or not hm then return end

	local t = ply.fracUntwist
	local ang, ha = fm:GetAngles(), hm:GetAngles()
	local off = math.NormalizeAngle(Roll(ang, ha) - rest.roll)
	-- past half a turn it goes on the same way instead of jumping to the other side
	local was = t[side .. "off"]
	if was then
		off = was + math.NormalizeAngle(off - was)
		if math.abs(off) > 230 then off = math.NormalizeAngle(off) end
	end
	t[side .. "off"] = off
	local over = off - math.Clamp(off, -TWIST_OK, TWIST_OK)

	-- which way RotateAroundAxis turns Up relative to Right is settled by
	-- trying: the roll that leaves less twist is the right one
	local dir = 1
	if math.abs(off) > 1 then
		local by = math.Clamp(off, -60, 60)
		local a1, a2 = Angle(ang), Angle(ang)
		a1:RotateAroundAxis(ang:Forward(), by)
		a2:RotateAroundAxis(ang:Forward(), -by)
		if math.abs(math.NormalizeAngle(Roll(a1, ha) - rest.roll - (off - by))) > math.abs(math.NormalizeAngle(Roll(a2, ha) - rest.roll - (off - by))) then dir = -1 end
	end

	if math.abs(over) >= 1 then
		local ua = um:GetAngles()
		ua:RotateAroundAxis(ua:Forward(), over * dir * 0.35 * w)
		um:SetAngles(ua)
		hg.bone_apply_matrix(ply, uid, um, fid)
		ang:RotateAroundAxis(ang:Forward(), over * dir * w)
		fm:SetAngles(ang)
		hg.bone_apply_matrix(ply, fid, fm, hid)
	end

	-- the skin just behind the hand hangs on these two: each takes its part of what is left
	for name, part in pairs(SMALL) do
		local own = rest[name]
		local sm, sid = BoneMat(ply, pre .. "_" .. name)
		if own and sm then
			local base = Angle(ang)
			base:RotateAroundAxis(ang:Forward(), (off - over) * dir * part)
			local _, want = LocalToWorld(vector_origin, own, vector_origin, base)
			sm:SetAngles(w < 1 and LerpAngle(w, sm:GetAngles(), want) or want)
			ply:SetBoneMatrix(sid, sm)
		end
	end
end
-- the same for an arm that was put somewhere after the arm solver (LimpKit.PutArm). keep: a table
-- of its own to remember the turn in
function H.Twist(ply, side, w, keep)
	local was = ply.fracUntwist
	ply.fracUntwist = keep
	Untwist(ply, side, w)
	ply.fracUntwist = was
end
function H.AfterIK(ply, ent)
	if ent ~= ply then return end
	local tw = ply.fracUntwist
	if tw then
		local n, now = FrameNumber(), CurTime()
		local dt = math.Clamp(now - (tw.at or 0), 0, 0.1)
		tw.at = now
		for _, side in ipairs({ "L", "R" }) do
			local w = math.Approach(tw[side .. "w"] or 0, tw[side] == n and 1 or 0, dt / 0.22)
			tw[side .. "w"] = w
			if w > 0 then Untwist(ply, side, Ease(w)) else tw[side .. "off"] = nil end
		end
	end
	local t = ply.fracFingers
	if t then
		local n = FrameNumber()
		if t.L and t.L.n == n then Curl(ent, "L", t.L) end
		if t.R and t.R.n == n then Curl(ent, "R", t.R) end
	end

	if ply.hgCraft and hg.CraftAfterIK then hg.CraftAfterIK(ply) end
	if hg.Give and hg.Give.AfterIK then hg.Give.AfterIK(ply) end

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
local LIMP = { 5, 1, -3, -7 }
-- it comes in waves: harder, a pause, harder again
local function Squeeze(ply) return math.max(0, math.sin(CurTime() * 1.15 + ply:EntIndex())) ^ 3 end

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
	local sq = Squeeze(ply)
	-- a breath that comes in pieces and a shiver, shared by both hands so the grip never slides
	local shake = up * (math.sin(now * 2.3) * 0.26 + math.sin(now * 23) * (0.05 + 0.05 * sq))
		+ right * (math.sin(now * 19 + 1) * (0.05 + 0.06 * sq))
	-- it is torn up when it happens, then drawn in to the belly and held there
	local jerk = math.sin(math.Clamp(ease / 0.55, 0, 1) * math.pi)

	local wrist = fr.mid + fwd * (11.4 - 1.3 * sq + 1.5 * jerk) - up * (6.4 - 0.7 * sq - 3.2 * jerk) + right * (s * 1.1) + shake
	-- (bent over it your own eyes would look over the top of it)
	if ply == LocalPlayer() and GetViewEntity() == ply then wrist = wrist + up * 3.6 + fwd * 1.6 end
	wrist = H.Reach(fr, cut, wrist, 20)
	local pole = fr[cut] + right * (s * 6) - up * 17 + fwd * 1.5
	-- the direction the forearm then has
	local fore = (wrist - H.Elbow(ply, fr[cut], pole, wrist)):GetNormalized()

	if canCut then
		-- the inside of it up, the hand hangs back from it and will not close
		local flop = 0.1 * math.sin(now * 2.3 + 0.8)
		local fingers = fore * 0.8 - up * (0.18 + flop) - right * (s * 0.25)
		local ang = H.Bend(fore, H.PalmAngle(fingers, up * 0.85 - fwd * 0.4 + right * (s * 0.12)), 46, 26)
		H.Pole(ply, cut, pole, wCut)
		H.Place(ply, wpn, cut, wrist, ang, wCut)
		H.Fingers(ply, cut, { -17 - 6 * sq, -36 - 8 * sq, -26, w = wCut * 0.95, amp = 0.14, rate = 6, lag = 1.1, spread = LIMP })
		ply.fracWristSide = wCut > 0.4 and cut or nil
	end

	if canOther then
		-- the other hand is clamped over the inside of the wrist: palm on the cut, fingers round
		-- the outer edge, the thumb along it
		local across = right * s - fore * (right * s):Dot(fore)
		across:Normalize()
		local press = fore:Cross(across)
		if press.z > 0 then press = -press end
		local palm = wrist - fore * 2.5 - press * (1.5 - 0.18 * sq) - across * 0.35
		-- it comes in from above, not through the other arm
		palm = palm + (up * 5.5 + fwd * 2) * (1 - wGrab) * Ease(wGrab * 3)
		local pos, ang, elbow = H.Settle(ply, fr, other, palm, H.PalmAngle(across + fore * 0.22, press), 21)
		H.Pole(ply, other, elbow - up * 5 - right * (s * 1.5), wGrab)
		H.Place(ply, wpn, other, pos, ang, wGrab)
		local k = 1 + sq * 0.14
		H.Fingers(ply, other, { Lerp(wGrip, -6, -38 * k), Lerp(wGrip, -10, -56 * k), Lerp(wGrip, -8, -34 * k),
			w = wGrab, amp = 0.03, rate = 9, lag = 1.7,
			thumb = other == "R" and THUMB_GRIP * wGrip or nil })
	end
end

-- all of him is bent over it: lean, drop, twist, roll, shift, nod, look for hg.BodyDip
-- (cl_item_hands.lua). With every wave of it he folds a little more and the head goes back
function hg.WristBody(ply)
	local ease = ply.ZC_AA_Ease or 0
	if ease <= 0 or ply.ZC_AA_FumblePosed then return end
	local s = ply:GetNWBool("ZC_AA_SideR", false) and 1 or -1
	local w = Ease(ease / 0.8)
	local now, sq = CurTime(), Squeeze(ply)
	local jerk = math.sin(math.Clamp(ease / 0.55, 0, 1) * math.pi)
	-- (on the move the legs need the back)
	local still = math.Clamp(1.25 - ply:GetVelocity():Length2D() / 240, 0.45, 1)
	local breath = math.sin(now * 2.3)
	return (9 + 5 * sq + 1.2 * breath - 7 * jerk) * w * still, (1.8 + 1.5 * sq + 1.2 * jerk) * w * still,
		s * (-7 - 2.5 * sq + 5 * jerk) * w, s * (3.5 + 1.5 * sq) * w, s * -0.5 * w * still,
		(15 - 13 * sq + 1.5 * breath - 6 * jerk) * w, s * (-4 + 9 * sq) * w, 0, 0
end

local mien = {}
function hg.WristFace(ply)
	local ease = ply.ZC_AA_Ease or 0
	if ease <= 0 then return end
	local sq = Squeeze(ply)
	mien.pain, mien.grimace, mien.squint = (0.35 + 0.4 * sq) * ease, (0.3 + 0.6 * sq) * ease, 0.6 * sq * ease
	return mien, 0.05 * ease, 0.55 * sq * ease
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
