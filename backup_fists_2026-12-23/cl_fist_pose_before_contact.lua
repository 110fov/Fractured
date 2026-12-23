-- Where bare fists are, on every frame: the guard, the block, the four punches,
-- the right hook and the push (weapon_hands_sh.lua). Every position is measured
-- from the eyes, so nothing can pass through the face: no wrist or knuckle comes
-- nearer than about eight units to them.
--
-- Units are written for either hand: { forward, outward, up }, outward being away
-- from the middle of the body. A pose is one flat list:
--   1-3 wrist    4-6 where the knuckles point    7-9 where the thumb points
--   10-12 where the elbow is drawn to
-- One pose per hand is worked out once a frame; the fingers were read off the arms
-- model once, when they were first needed. No model is animated for it.

hg = hg or {}
local F = {}
local UP = Vector(0, 0, 1)
hg.FistPose = F

local IDLE = {
	L = { 10.2, 4.8, -5.7, 0.52, -0.3, 0.8, -0.6, -0.75, 0.2, -2, 12, -19 }, -- the lead hand, out in front
	R = { 8.4, 4.9, -6.3, 0.42, -0.34, 0.84, -0.62, -0.75, 0.1, -4, 12.5, -19 }, -- the rear one, by the chin
}
-- what you see of them yourself: the way GMod holds its own fists, big and close, the
-- thumbs to you and the forearms coming in from the corners
local OWN = {
	L = { 6.7, 4, -5.9, 0.5, -0.36, 0.79, -0.62, -0.74, 0.27, -3, 17, -15 },
	R = { 6.5, 4.4, -6.3, 0.64, -0.42, 0.64, -0.58, -0.6, 0.55, -4, 17, -15 },
}
-- both forearms upright in front of the face, the fists at the brow, elbows in
-- and down: you look out between them
local BLOCK = { 7.2, 3.9, -1.5, 0.06, -0.16, 0.98, -0.62, -0.75, 0.06, 7, 5, -24 }
-- the hand that is not punching
local CHIN = { 7.4, 6.2, -7.2, 0.34, -0.32, 0.88, -0.62, -0.75, 0.1, -3, 11, -20 }
local DOWN = { 5, 8, -17, 0.9, 0, -0.3, 0, -0.6, 0.8, 0, 12, -24 }
-- the uppercut, loaded: the fist low by the ribs, the elbow behind it
local LOW = { 8.6, 6.4, -9.8, 0.86, -0.2, 0.3, 0.1, 0.8, 0.55, -10, 9, -22 }
-- the other hand under a heavy blow: tucked in at the cheek, out of its way
local TUCK = { 7, 6.8, -8, 0.24, -0.25, 0.94, -0.62, -0.75, 0.1, 0, 9, -23 }
-- the right hook, drawn back
local COCKED = { 6.6, 7.8, -5.6, 0.5, -0.35, 0.78, -0.75, -0.2, 0.6, -10, 20, -14 }

-- load: drawn back a touch; through: the point the fist bends round; out: contact;
-- past: where it runs on to. body: the lean forward and the drop of the hips as it
-- lands, then both while it is drawn back
local PUNCH = {
	-- jab: snaps out and is back before you see it
	{ load = { 6.2, 6.4, -5 }, through = { 11, 6, -2.4 }, out = { 16, 1.5, -2.2, 0.99, -0.17, 0.05, -0.06, -0.99, 0.12, 2, 17, -14 }, past = { 16.8, 1.2, -2.3, 0.99, -0.16, 0.02, -0.05, -0.99, 0.1, 3, 16, -14 }, stay = 0.09, back = 0.27, twist = 1.2, body = { 6, 1.4, -1, 0.8 } },
	-- cross: the whole right side goes in behind it
	{ load = { 5.6, 7.4, -5 }, through = { 11, 8, -1.6 }, out = { 16.4, 1.6, -2, 0.86, -0.48, 0.12, -0.4, -0.91, 0, 2, 19, -12 }, past = { 17.6, 1, -2.4, 0.88, -0.46, 0.08, -0.38, -0.92, 0, 3, 18, -12 }, stay = 0.12, back = 0.34, twist = 2.4, body = { 12, 2.8, -5, 2 } },
	-- lead hook: a short whip with the elbow up behind it
	{ load = { 7.2, 8.4, -6.6 }, through = { 15, 13, -1 }, out = { 13.6, 1.6, -0.9, 0.34, -0.94, 0.05, -0.25, -0.1, 0.96, 4, 22, -6 }, past = { 12, -3.2, -1.2, 0, -0.98, 0, -0.2, 0, 0.97, 6, 20, -7 }, stay = 0.08, back = 0.36, twist = 1.9, body = { 6, 3, -2, 2.4 } },
	-- over the top: up beside the ear, then down through it
	{ load = { 6.4, 7.4, -1.4 }, through = { 12, 7.4, 4.4 }, out = { 15.8, 2.2, -2.6, 0.94, -0.3, -0.16, 0.1, -1, 0.3, 1, 20, -7 }, past = { 15.2, 0.4, -4.4, 0.88, -0.38, -0.26, 0.1, -1, 0.3, 2, 19, -10 }, stay = 0.1, back = 0.42, twist = 2.4, body = { 17, 4.5, -5, 0 } },
}
-- the right hook: wide, level, the elbow up behind it, and on across
local HOOK = {
	load = { 6, 10.6, -6 }, through = { 15.5, 13.5, 0.5 },
	out = { 14.8, 1.8, -0.8, 0.24, -0.97, 0.04, -0.2, -0.05, 0.97, 7, 24, -5 },
	past = { 13, -3.4, -1.4, -0.1, -0.98, -0.02, -0.2, 0.1, 0.96, 8, 20, -8 }, stay = 0.14, back = 0.5, twist = 3, body = { 11, 4, -5, 3 },
}
-- the uppercut: the knees go first, then straight up through the chin, the palm to
-- yourself, and on over the top
local UPPER = {
	load = { 7.8, 6.6, -11.5 }, through = { 14, 4.6, -12.5 },
	out = { 13, 1.8, -4.6, 0.3, -0.06, 0.95, 0.1, 1, 0.05, 5, 6, -25 },
	past = { 11.4, 1.4, 0.8, 0.02, -0.12, 0.99, 0.2, 1, 0.1, 6, 6, -25 }, stay = 0.17, back = 0.52, twist = 2.5, body = { -9, -2.5, 13, 8 }, ready = 0.5,
}
-- the shove: palms drawn in wide by the chest, driven out together, and the hands drop
-- over what they have just thrown away
local PUSH_LOAD = { 6.6, 6.6, -7, 0.55, -0.33, 0.76, -0.42, -0.86, 0.28, -7, 19, -15 }
local PUSH_OUT = { 17.4, 3.9, -4, 0.3, -0.28, 0.91, -0.36, -0.93, 0, 3, 14, -16 }
local PUSH_AFTER = { 16.6, 4.4, -7, 0.9, -0.3, 0.12, -0.18, -0.97, 0.12, 2, 15, -16 }

F.HIT, F.HOOK_HIT, F.UPPER_HIT = 0.11, 0.14, 0.2 -- when the server lands them (weapon_hands_sh)

local function Smooth(x)
	x = x < 0 and 0 or x > 1 and 1 or x
	return x * x * (3 - 2 * x)
end

local function Copy(out, a) for i = 1, 12 do out[i] = a[i] end return out end
local function Mix(out, a, b, k) for i = 1, 12 do out[i] = a[i] + (b[i] - a[i]) * k end return out end

-- one hand of a punch, t seconds in. from: where the hand was, base: where it goes back to.
-- Returns how far into it the body is: -1 drawn back, 1 through the target
local function Strike(out, way, from, base, t, hit)
	local ready = hit * (way.ready or 0.38)
	if t < ready then
		local k = Smooth(t / ready)
		Copy(out, from)
		for i = 1, 3 do out[i] = from[i] + (way.load[i] - from[i]) * k end
		return -k
	end
	local o = way.out
	if t < hit then
		local k = (t - ready) / (hit - ready)
		k = k * (0.4 + 0.6 * k) -- gathers speed and is fastest where it lands
		-- the elbow follows the shoulder, the fist only turns over at the end
		local turn, elbow = Smooth(k * k), Smooth(k)
		local g = 1 - k
		for i = 1, 3 do out[i] = g * g * way.load[i] + 2 * g * k * way.through[i] + k * k * o[i] end
		for i = 4, 9 do out[i] = from[i] + (o[i] - from[i]) * turn end
		for i = 10, 12 do out[i] = from[i] + (o[i] - from[i]) * elbow end
		return -1 + 2 * Smooth(k)
	end
	t = t - hit
	local stay = way.stay
	local k = 1 - (1 - math.min(t / stay, 1)) ^ 2
	Mix(out, o, way.past, k)
	if t <= stay then return 1 end
	-- quick away from the target, then eases into the guard
	k = math.min((t - stay) / way.back, 1)
	k = 1 - (1 - Smooth(k)) ^ 1.6
	Mix(out, out, base, k)
	-- home in a loop: out and low, drawn in behind the guard, then forward into it
	local arc = math.sin(k * math.pi)
	out[1] = out[1] - arc * 1.1
	out[2] = out[2] + arc * 1.3
	out[3] = out[3] - arc * 1.9
	return 1 - k
end

-- a weight on a spring: x runs after want and swings a little past it
local function Spring(st, name, want, dt, stiff, damp)
	local x, v = st[name] or 0, st[name .. "V"] or 0
	for _ = 1, 3 do
		local d = dt / 3
		v = v + ((want - x) * stiff - v * damp) * d
		x = x + v * d
	end
	st[name], st[name .. "V"] = x, v
	return x
end

local tmpBase = { L = {}, R = {} }

-- the pose of both hands. st holds what is carried from frame to frame:
-- st.L, st.R are the result. in: now, clock (slowed by a hit), dt, wind 0-1,
-- block, pace 0-1, act, at, kind, right, stop, stopPow, sx, sz
function F.Eval(st, s)
	local L, R = st.L, st.R
	if not L then
		L, R = Copy({}, DOWN), Copy({}, DOWN)
		st.L, st.R, st.fromL, st.fromR = L, R, Copy({}, DOWN), Copy({}, DOWN)
		st.hands = { L = L, R = R }
		st.block, st.wind, st.up = 0, 0, 0
	end
	local dt = s.dt
	st.up = math.min(st.up + dt / 0.28, 1)
	st.block = st.block + ((s.block and 1 or 0) - st.block) * (1 - math.exp(-dt * (s.block and 17 or 11)))
	if s.wind > 0 then st.windKind = s.windKind end
	st.wind = s.wind > 0 and s.wind or math.max(st.wind - dt * 5, 0)

	local up, block, wind = Smooth(st.up), st.block, Smooth(st.wind)
	-- breathing, and a little life in them when you walk
	local calm = 1 - math.max(block * 0.7, wind * 0.6)
	local pace = s.pace * calm
	for side, B in pairs(tmpBase) do
		local lead = side == "L"
		Mix(B, DOWN, (s.own and OWN or IDLE)[side], up)
		if wind > 0 then Mix(B, B, st.windKind == 2 and PUSH_LOAD or lead and TUCK or st.windKind == 1 and LOW or COCKED, wind) end
		if block > 0.001 then Mix(B, B, BLOCK, block) end
		local lag = lead and 0 or 0.8
		-- never quite still: a breath, no more
		local side2 = lead and 1 or -1
		B[1] = B[1] + math.sin(s.now * 1.5 - lag) * 0.16 * calm
		B[2] = B[2] + math.sin(s.now * 0.9) * 0.1 * side2 * calm + math.sin(s.now * 4.2 - lag) * 0.3 * pace
		B[3] = B[3] + math.cos(s.now * 1.5 - lag) * 0.2 * calm + math.sin(s.now * 8.4 - lag) * 0.36 * pace
		if wind > 0.95 and (not lead or st.windKind == 2) then B[1] = B[1] + math.sin(s.now * 34) * 0.05 end
	end
	local BL, BR = tmpBase.L, tmpBase.R

	-- a new blow sets off from wherever the hands are
	if s.at ~= st.at then
		st.at = s.at
		Copy(st.fromL, L) Copy(st.fromR, R)
		st.wasOpen = st.open or 0
		if s.act ~= "punch" then st.wind = 0 end
	end
	local t = s.at and math.max(s.clock - s.at, 0) or 99
	st.open, st.twist = st.windKind == 2 and wind or 0, (st.windKind == 2 and 0 or -1.7) * wind
	st.squeezeL, st.squeezeR = block * 0.6, math.max(block * 0.6, wind)
	st.lean, st.drop = st.windKind == 2 and -6 * wind or -3 * wind + 4 * block, 2.5 * wind + 2 * block
	local striking
	local act = s.act
	if act == "punch" and t < 0.66 or act == "hook" and t < 0.95 then
		local hook = act == "hook"
		local up = hook and s.upKind == 1
		local way = up and UPPER or hook and HOOK or PUNCH[s.kind] or PUNCH[1]
		local right = hook or s.right
		local k = Strike(right and R or L, way, right and st.fromR or st.fromL, right and BR or BL, t, up and F.UPPER_HIT or hook and F.HOOK_HIT or F.HIT)
		-- the other hand covers the chin meanwhile
		local other, from, base = right and L or R, right and st.fromL or st.fromR, right and BL or BR
		local cover = math.max(k, 0)
		striking = right and "R" or "L"
		Mix(other, from, base, Smooth(t / 0.16))
		Mix(other, other, hook and TUCK or CHIN, cover * (1 - block))
		-- two of the same are never quite the same
		local vary = math.min(1 - math.abs(k), 1)
		vary = 1 - vary * vary
		if st.varyAt ~= s.at then
			st.varyAt = s.at
			local seed = s.at * 37.3
			st.varyY, st.varyZ = math.sin(seed) * 0.8, math.sin(seed * 1.7 + 2) * 0.9
		end
		-- loose until it lands, then hard
		local hard = math.Clamp(k * 1.6 + 0.3, 0, 1)
		if right then st.squeezeR = math.max(st.squeezeR, hard) else st.squeezeL = math.max(st.squeezeL, hard) end
		local H = right and R or L
		H[2], H[3] = H[2] + st.varyY * vary, H[3] + st.varyZ * vary
		local body = way.body
		st.twist = (right and 1 or -1) * (k > 0 and k or k * 0.45) * way.twist
		st.lean = k > 0 and body[1] * k or -body[3] * k
		st.drop = k > 0 and body[2] * k or -body[4] * k
	elseif act == "push" and t < 0.75 then
		for i = 1, 2 do
			local H, from, base = i == 1 and L or R, i == 1 and st.fromL or st.fromR, i == 1 and BL or BR
			-- one hand a blink behind the other
			local tt = i == 1 and t or t - 0.018
			if tt < 0.1 then
				Mix(H, from, PUSH_LOAD, Smooth(tt / 0.1))
			elseif tt < 0.19 then
				local k = (tt - 0.1) / 0.09
				k = k * (0.5 + 0.5 * k)
				Mix(H, PUSH_LOAD, PUSH_OUT, k)
				-- up from the chest, not along a rail
				H[3] = H[3] - math.sin(k * math.pi) * 1.6
			else
				-- the arms lock behind it for a moment and run on, then come away
				local on = 1 - math.exp(-(tt - 0.19) * 14)
				local k = Smooth((tt - 0.36) / 0.38)
				Mix(H, PUSH_OUT, PUSH_AFTER, Smooth((tt - 0.22) / 0.16))
				Mix(H, H, base, k)
				H[1] = H[1] + 1.3 * on * (1 - k)
				H[3] = H[3] - math.sin(k * math.pi) * 1.2
			end
		end
		local go = t < 0.1 and -Smooth(t / 0.1) or t < 0.19 and -1 + 2 * Smooth((t - 0.1) / 0.09) or 1 - Smooth((t - 0.34) / 0.38)
		st.lean, st.drop = go > 0 and 17 * go or 7 * go, 3.4 * math.abs(go)
		st.open = t < 0.13 and math.max(Smooth(t / 0.13), st.wasOpen or 0) or 1 - Smooth((t - 0.36) / 0.3)
	else
		-- nothing going on: the hands rest where they belong
		Copy(L, BL) Copy(R, BR)
	end

	-- the shoulders carry both hands: one goes in, the other is drawn back with its
	-- side, and they swing a little when the weight comes home
	local turn = Spring(st, "sway", st.twist or 0, dt, 260, 21)
	local dip = Spring(st, "dip", (st.drop or 0) + (s.fall or 0), dt, 210, 19)
	for side, H in pairs(st.hands) do
		local own = side == "R" and 1 or -1
		local part = striking == side and 0.12 or 1
		H[1] = H[1] + math.Clamp(turn * own * 0.9, -1.3, 1.6) * part
		H[2] = H[2] - turn * own * 0.35 * part
		H[3] = H[3] - math.Clamp(dip * 0.2, -1.6, 1.6) * (striking == side and 0.3 or 1)
	end

	-- what the fist ran into pushes it back once
	local j = s.stop and s.now - s.stop or 99
	if j >= 0 and j < 0.3 and act ~= "push" then
		local H = (act == "hook" or s.right) and R or L
		local kick = 1.9 * math.exp(-j * 13) * math.cos(j * 26) * (s.stopPow or 1)
		if act == "hook" and s.upKind == 1 then H[3] = H[3] - kick else H[1] = H[1] - kick end
	end
	return L, R
end

---------------------------------------------------------------------------
-- fingers: read once from the arms model, relative to its hand
---------------------------------------------------------------------------
local refs = {}
local tries = {}

local function ReadHand(m, side)
	local hand = m:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	local hm = hand and m:GetBoneMatrix(hand)
	if not hm then return end
	local hp, ha = hm:GetTranslation(), hm:GetAngles()
	local out = { bones = {} }
	for _, name in ipairs(side == "R" and hg.TPIKBonesRH or hg.TPIKBonesLH) do
		if string.find(name, "Finger", 1, true) then
			local b = m:LookupBone(name)
			local bm = b and m:GetBoneMatrix(b)
			if bm then
				local p, a = WorldToLocal(bm:GetTranslation(), bm:GetAngles(), hp, ha)
				if p:LengthSqr() < 400 then out.bones[name] = { p, a } end
			end
		end
	end
	-- which way this hand points: from the wrist to the middle knuckle, and across
	-- the knuckles from the little finger to the first
	local pre = "ValveBiped.Bip01_" .. side .. "_Finger"
	local mid, first, last = out.bones[pre .. "2"], out.bones[pre .. "1"], out.bones[pre .. "4"]
	if not mid or not first or not last then return end
	local f, th = mid[1]:GetNormalized(), first[1] - last[1]
	th = th - f * th:Dot(f)
	if th:LengthSqr() < 0.01 then return end
	local _, turn = WorldToLocal(vector_origin, angle_zero, vector_origin, f:AngleEx(th:GetNormalized()))
	out.turn = turn
	return out
end

-- a closed fist, joint by joint (the ones that come with the arms model stay half
-- open: you can look into them). The palm is on the -y side of a hand, the thumb on
-- the -z side of the right one and on the +z side of the left
local CURL = {
	tight = { 88, 128, 62 },
	loose = { 84, 122, 66 },
}
local THUMB = { Vector(0.88, -0.3, -0.4), Vector(0.55, -0.8, 0.18), Vector(0.05, -0.42, 0.9) }
local JOINTS = { "", "1", "2" }
local function CloseHand(bones, side, how)
	local pre = "ValveBiped.Bip01_" .. side .. "_Finger"
	local out = {}
	local s = side == "R" and 1 or -1
	local curl = CURL[how]
	for f = 0, 4 do
		local pos, ang, was
		local turned = 0
		for j, joint in ipairs(JOINTS) do
			local b = bones[pre .. f .. joint]
			if not b then break end
			-- as long as this finger is
			pos = was and pos + ang:Forward() * b[1]:Distance(was) or b[1]
			was = b[1]
			if f == 0 then
				local d = Vector(THUMB[j].x, THUMB[j].y, THUMB[j].z * s):GetNormalized()
				-- it bends over the fingers
				ang = d:AngleEx(d:Cross(Vector(0, 0, s)))
			else
				turned = turned + curl[j]
				ang = Angle(0, -turned, 0)
			end
			out[pre .. f .. joint] = { pos, ang }
		end
	end
	return out
end

local function Reference(kind)
	local r = refs[kind]
	if r or (tries[kind] or 0) > 12 then return r end
	tries[kind] = (tries[kind] or 0) + 1
	local open = kind == "open"
	local m = ClientsideModel(open and "models/weapons/tfa_nmrih/v_me_fists.mdl" or "models/weapons/c_arms.mdl")
	if not IsValid(m) then return end
	m:SetNoDraw(true)
	m:SetPos(vector_origin)
	m:SetAngles(angle_zero)
	local seq = m:LookupSequence(open and "Shove" or "fists_idle_01") or -1
	if seq < 0 then seq = m:LookupSequence("Idle") or -1 end
	if seq >= 0 then
		m:ResetSequence(seq)
		m:SetCycle(open and 0.35 or 0.5)
		m:SetupBones()
		local rh, lh = ReadHand(m, "R"), ReadHand(m, "L")
		if rh and lh then
			if not open then
				for side, h in pairs({ R = rh, L = lh }) do
					h.held = h.bones -- as the arms model has them: loosely curled, the thumb beside
					h.loose, h.bones = CloseHand(h.bones, side, "loose"), CloseHand(h.bones, side, "tight")
				end
			end
			refs[kind] = { R = rh, L = lh }
		end
	end
	m:Remove()
	return refs[kind]
end

---------------------------------------------------------------------------
-- onto the body
---------------------------------------------------------------------------
local cvThird
-- Are you looking out of your own eyes? A camera, a view through something else or the
-- third person show you the way everybody else sees you.
function hg.ThroughOwnEyes()
	cvThird = cvThird or GetConVar("hg_thirdperson")
	if cvThird and cvThird:GetBool() then return false end
	local me = LocalPlayer()
	local through = GetViewEntity()
	if IsValid(through) and through ~= me then return false end
	return not isvector(hg.viewAt) or hg.viewAt:DistToSqr(me:EyePos()) < 3600
end

local function OwnEyes(wep)
	return wep:IsLocal() and hg.ThroughOwnEyes()
end

local ARM = 21 -- a little less than a whole arm: the elbow never locks

-- The fist hold pulls the shoulders up to the ears and back, which leaves nothing of
-- the arm for a punch. They come down to where shoulders are, and go in with the fist
local function Shoulder(wep, ply, side, wrist, eye, ang)
	local arm = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_UpperArm")
	local m = arm and ply:GetBoneMatrix(arm)
	if not m then return end
	local was = m:GetTranslation()
	local pos
	if OwnEyes(wep) then
		local flat = Angle(ang.p * 0.35, ang.y, 0)
		pos = eye - flat:Forward() * 4 + flat:Right() * (side == "R" and 7.6 or -7.6) - flat:Up() * 9.6
	else
		pos = Vector(was)
		pos.z = math.min(pos.z, math.max(eye.z - 6, pos.z - 3))
	end
	local d = wrist - pos
	local far = d:Length()
	if far > ARM then pos = pos + d * (math.min(far - ARM, 5) / far) end
	local by = pos - was
	if by:LengthSqr() > 200 then return was end
	-- (most clothes hang on small bones round the shoulder, the bicep and the elbow as well:
	-- they have to come along, or the sleeve is torn apart)
	local collar = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_Clavicle")
	local cm = collar and ply:GetBoneMatrix(collar)
	if cm then
		cm:SetTranslation(cm:GetTranslation() + by * 0.4)
		hg.bone_apply_matrix(ply, collar, cm, arm)
	end
	m:SetTranslation(pos)
	hg.bone_apply_matrix(ply, arm, m, ply:LookupBone("ValveBiped.Bip01_" .. side .. "_Forearm"))
	return pos
end

-- a fist sits in line with the forearm: how far the wrist may bend, in degrees
local WRIST = 17
local function Straight(ply, side, shoulder, wrist, pole, point, more)
	local fore = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_Forearm")
	local len = fore and ply:BoneLength(fore) or 0
	if len < 5 then len = 11.6 end
	local d = wrist - shoulder
	local far = d:Length()
	if far < 1 then return point end
	d:Mul(1 / far)
	local bend = pole - shoulder
	bend = bend - d * bend:Dot(d)
	bend:Normalize()
	local half = math.min(far * 0.5, len * 0.995)
	local elbow = shoulder + d * half + bend * math.sqrt(len * len - half * half)
	local arm = (wrist - elbow):GetNormalized()
	local off = math.deg(math.acos(math.Clamp(arm:Dot(point), -1, 1)))
	local may = WRIST + more
	if off <= may or off > 175 then return point end
	local side2 = point - arm * arm:Dot(point)
	side2:Normalize()
	return arm * math.cos(math.rad(may)) + side2 * math.sin(math.rad(may))
end

local function PutHand(wep, ply, side, pose, open, hard, eye, ang)
	local fist = Reference("fist")
	if not fist then return false end
	local s = side == "R" and 1 or -1
	local f, r, u = ang:Forward(), ang:Right() * s, ang:Up()
	local out = pose[1]
	-- looking down your own straight arm you would only see the sleeve
	local tilt, own = 0, OwnEyes(wep)
	if out > 9 and own then
		tilt = math.Clamp((out - 9) / 6, 0, 1) * math.Clamp((pose[4] - 0.6) * 3.5, 0, 1)
		out = 9 + (out - 9) * 0.34
	end
	-- the camera moves well forward as you look down (hg.viewAt): the hands go with it, or
	-- they would be cut off at the lens
	local from = eye
	if own and ang.p > 10 and isvector(hg.viewAt) then
		local off = hg.viewAt - eye
		if off:LengthSqr() < 144 then from = eye + off * Smooth((ang.p - 10) / 25) end
	end
	local pos = from + f * out + r * pose[2] + u * (pose[3] - 1.6 * tilt)
	local point = (f * pose[4] + r * pose[5] + u * (pose[6] + 0.8 * tilt)):GetNormalized()
	local thumb = f * pose[7] + r * pose[8] + u * pose[9]
	local ref = fist[side]
	local pole = eye + f * pose[10] + r * pose[11] + u * pose[12]
	local shoulder = Shoulder(wep, ply, side, pos, eye, ang)
	if shoulder then point = Straight(ply, side, shoulder, pos, pole, point, tilt * 24 + open * 50 + (own and (1 - tilt) * 22 or 0)) end
	local _, handAng = LocalToWorld(vector_origin, ref.turn, vector_origin, point:AngleEx(thumb))

	local hand = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	local hm = hand and ply:GetBoneMatrix(hand)
	if not hm then return false end
	hm:SetTranslation(pos)
	hm:SetAngles(handAng)
	ply:SetBoneMatrix(hand, hm)

	local flat = open > 0.01 and Reference("open") or nil
	flat = flat and flat[side].bones
	for name, v in pairs(ref.bones) do
		local b = ply:LookupBone(name)
		local m = b and ply:GetBoneMatrix(b)
		if m then
			local lp, la = v[1], v[2]
			local soft = hard < 0.99 and (own and ref.held or ref.loose)[name]
			if soft then lp, la = LerpVector(hard, soft[1], lp), LerpAngle(hard, soft[2], la) end
			local o = flat and flat[name]
			if o then lp, la = LerpVector(open, lp, o[1]), LerpAngle(open, la, o[2]) end
			local p, a = LocalToWorld(lp, la, pos, handAng)
			m:SetTranslation(p)
			m:SetAngles(a)
			ply:SetBoneMatrix(b, m)
		end
	end

	-- the forearm takes its share when the fist turns over, or the wrist is wrung thin
	if hg.FracHands and hg.FracHands.Untwist then hg.FracHands.Untwist(ply, side) end
	if hg.FracHands and hg.FracHands.Pole then
		hg.FracHands.Pole(ply, side, pole)
	end
	return true
end

-- closes a hand that something else has put somewhere (the stomps, cl_kick_pose.lua)
function F.Close(ent, side, w)
	local fist = w > 0.01 and Reference("fist")
	local hand = fist and ent:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	local hm = hand and ent:GetBoneMatrix(hand)
	if not hm then return end
	local hp, ha = hm:GetTranslation(), hm:GetAngles()
	for name, v in pairs(fist[side].bones) do
		local b = ent:LookupBone(name)
		local m = b and ent:GetBoneMatrix(b)
		if m then
			local p, a = LocalToWorld(v[1], v[2], hp, ha)
			m:SetTranslation(LerpVector(w, m:GetTranslation(), p))
			m:SetAngles(LerpAngle(w, m:GetAngles(), a))
			ent:SetBoneMatrix(b, m)
		end
	end
end

-- everyone else sees all of the body go with the blow: the back foot pushes, the hips
-- come round, the knees give and the shoulders follow (your own camera sits on this
-- body, so not on yours)
local B = "ValveBiped.Bip01_"
local function Body(wep, ply, st)
	if OwnEyes(wep) then return end
	local T = hg.PoseTools
	if not T then return end
	if st.bodyFrame ~= FrameNumber() then
		st.bodyFrame = FrameNumber()
		local dt = math.Clamp(FrameTime(), 0, 0.05)
		Spring(st, "bTurn", st.twist or 0, dt, 300, 24)
		Spring(st, "bLean", st.lean or 0, dt, 300, 26)
		Spring(st, "bDrop", st.drop or 0, dt, 260, 24)
	end
	local turn, lean, drop = math.Clamp(st.bTurn, -4, 4), math.Clamp(st.bLean, -14, 22), math.Clamp(st.bDrop, -2.5, 9)
	if math.abs(turn) < 0.03 and math.abs(lean) < 0.4 and math.abs(drop) < 0.15 then return end
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	local pelvis = T.PosOf(ply, B .. "Pelvis")
	if not pelvis then return end

	-- the legs only while standing: walking has steps of its own
	if ply:OnGround() and not ply:Crouching() and ply:GetVelocity():Length2DSqr() < 1600 then
		local feet = {}
		for _, s in ipairs({ "L", "R" }) do
			local b = ply:LookupBone(B .. s .. "_Foot")
			local m = b and ply:GetBoneMatrix(b)
			if m then feet[s] = { b, m:GetTranslation(), m:GetAngles() } end
		end
		if feet.L and feet.R then
			T.TurnBone(ply, B .. "Pelvis", pelvis, r, -lean * 0.3, turn * 6, f * (lean * 0.22) - UP * math.max(drop, -0.8))
			for s, foot in pairs(feet) do
				-- the foot under the punching side comes round on its ball
				local mine = (s == "R") == (turn > 0)
				local spin = turn * (mine and 11 or 3)
				hg.ReachLimb(ply, B .. s .. "_Thigh", B .. s .. "_Calf", B .. s .. "_Foot", foot[2] + UP * (mine and math.min(math.abs(turn), 3) * 0.9 or 0), f + r * (s == "R" and 0.3 or -0.3), 0.998)
				local m = ply:GetBoneMatrix(foot[1])
				if m then
					local a = foot[3]
					a:RotateAroundAxis(UP, spin)
					if mine then a:RotateAroundAxis(r, -5 * math.min(math.abs(turn), 3)) end
					m:SetAngles(a)
					hg.bone_apply_matrix(ply, foot[1], m)
				end
			end
		end
	end
	local waist = T.PosOf(ply, B .. "Spine1")
	if waist then T.TurnBone(ply, B .. "Spine1", waist, r, -lean * 0.45, turn * 5, vector_origin) end
	local chest = T.PosOf(ply, B .. "Spine2")
	if chest then T.TurnBone(ply, B .. "Spine2", chest, r, -lean * 0.25, turn * 7, vector_origin) end
	-- the chin stays down and the eyes on them
	local neck = T.PosOf(ply, B .. "Neck1")
	if neck then T.TurnBone(ply, B .. "Neck1", neck, r, lean * 0.7, -turn * 14, vector_origin) end
end

local input = {}
function F.Apply(wep, ply)
	local st = wep.fistState
	local now = CurTime()
	-- fists that were not up a moment ago come up from below
	if not st or now - (st.seen or 0) > 0.25 or now < st.seen then
		st = {}
		wep.fistState = st
	end

	local eye = hg.eye(ply)
	if not eye then return end
	local ang = ply:EyeAngles()

	if st.frame ~= FrameNumber() then
		st.frame = FrameNumber()
		local s = input
		s.now, s.dt = now, math.Clamp(now - (st.seen or now), 0, 0.1)
		s.clock = hg.HitstopVisualTime and hg.HitstopVisualTime(wep) or now
		s.wind, s.block = wep:PowerWind(), wep:GetBlocking()
		s.own = OwnEyes(wep)
		s.windKind, s.upKind = wep:WindKind(), wep.upKind
		s.pace = math.Clamp(ply:GetVelocity():Length2D() / 220, 0, 1) * (ply:OnGround() and 1 or 0)
		-- whichever came last is the one you see
		s.act, s.at, s.kind, s.right = nil, nil, wep.jabKind, wep.jabRight
		if wep.jabAt then s.act, s.at = "punch", wep.jabAt end
		if wep.upAt and wep.upAt > (s.at or 0) then s.act, s.at = "hook", wep.upAt end
		if wep.pushAt and wep.pushAt > (s.at or 0) then s.act, s.at = "push", wep.pushAt end
		s.stop, s.stopPow = wep.hgFistStop, wep.hgFistStopPow
		-- they drop as you land and float as you fall
		local vz = ply:OnGround() and 0 or ply:GetVelocity().z
		s.fall = math.Clamp((st.vz or 0) < -120 and ply:OnGround() and -st.vz * 0.05 or -vz * 0.012, -5, 14)
		st.vz = Lerp(math.min(s.dt * (ply:OnGround() and 9 or 40), 1), st.vz or 0, vz)
		F.Eval(st, s)
		-- they trail a little when you look round
		local sx, sz = 0, 0
		if wep:IsLocal() and angle_difference then
			sx, sz = math.Clamp(angle_difference.y * 0.5, -1.2, 1.2), math.Clamp(angle_difference.p * 0.4, -0.9, 0.9)
		end
		st.sx, st.sz = LerpFT(0.2, st.sx or 0, sx), LerpFT(0.2, st.sz or 0, sz)
		st.seen = now
	end

	Body(wep, ply, st)
	eye = eye + ang:Right() * st.sx + ang:Up() * st.sz
	if wep.rhandik then PutHand(wep, ply, "R", st.R, st.open, st.squeezeR, eye, ang) end
	if wep.lhandik then PutHand(wep, ply, "L", st.L, st.open, st.squeezeL, eye, ang) end
end