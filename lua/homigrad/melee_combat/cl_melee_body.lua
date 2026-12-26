-- The body behind a blow. The arms are posed elsewhere (cl_heavy_swing.lua, cl_mace_pose.lua,
-- cl_melee_swap.lua, or a clip of the weapon's own model); what the rest does is the same for all
-- of them and is here: the weight goes back onto one leg, the front foot steps in, the hips turn
-- first, the back comes after them, the shoulders and the weapon last. The heel of the back foot
-- leaves the floor and turns with the hips, and afterwards the weight is caught on the front leg.
--
-- MB.At(kind, t, k)    kind: MB.RIGHT.. (which way it goes), t: 0 standing, 0.5 wound up, 1 on what it
--                      hits, 2 over. k: how much of it. Gives what hg.BodyDip (cl_item_hands.lua) takes
-- MB.Clip(wep)         the same for a weapon that is swung by a clip of its own model
--
-- melee_body_test <right|left|over|low|chop|stab|rise> <0..2> [0..1.2] | off     holds a moment of it

hg = hg or {}
hg.MeleeBody = hg.MeleeBody or {}
local MB = hg.MeleeBody
local CurTime, IsValid = CurTime, IsValid
local sin, max, min, abs, pi = math.sin, math.max, math.min, math.abs, math.pi

-- lean: forward. tw: the back turned to the left on the hips, hip: the hips themselves. drop: down
-- into the knees. roll: over to the right. sl, sr: the left and the right foot forward. hl, hr: that
-- heel off the floor (degrees). fwd, across: the weight, forward and to the right. nod: the chin down
local F = { "lean", "tw", "drop", "roll", "sl", "nod", "hip", "fwd", "across", "sr", "hr", "hl" }
local N = #F
local LEAN, TW, DROP, ROLL, SL, NOD, HIP, FWD, ACROSS, SR, HR, HL = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12
local function K(t, o)
	local k = { t = t }
	for i, name in ipairs(F) do k[i] = o[name] or 0 end
	return k
end

MB.RIGHT, MB.LEFT, MB.OVER, MB.LOW, MB.CHOP, MB.STAB, MB.RISE = 1, 2, 3, 4, 5, 6, 7
local WAYS = {
	-- from the right, level: off the right leg onto the left one
	[1] = {
		K(0, {}),
		K(0.5, { hip = -20, tw = -26, lean = 2, roll = 6, drop = 2.4, fwd = -3.5, across = 2.2, sl = 3, hl = 16 }),
		K(0.8, { hip = 6, tw = -24, lean = 7, roll = 2, drop = 3.4, fwd = 1.5, across = 0.6, sl = 12, hr = 22, nod = 3 }),
		K(1, { hip = 24, tw = 2, lean = 12, roll = -3, drop = 3.4, fwd = 5, across = -0.8, sl = 14, hr = 38, nod = 4 }),
		K(1.16, { hip = 32, tw = 23, lean = 13, roll = -8, drop = 3, fwd = 6, across = -1.6, sl = 14, hr = 46, nod = 3 }),
		K(1.42, { hip = 27, tw = 28, lean = 8, roll = -7, drop = 2, fwd = 4.6, across = -1.4, sl = 11, hr = 34 }),
		K(1.74, { hip = 9, tw = 9, lean = 2, roll = -2, drop = 0.8, fwd = 1.5, sl = 3, hr = 8 }),
		K(2, {}),
	},
	-- straight down: up onto the toes, then all of the weight falls into it
	[3] = {
		K(0, {}),
		K(0.5, { hip = -9, tw = -12, lean = -13, roll = 3, drop = 0.4, fwd = -3, sl = 2, hl = 14, nod = -5 }),
		K(0.8, { hip = 4, tw = -3, lean = 5, roll = 1, drop = 0.8, fwd = 2.5, sl = 11, hr = 24, nod = -2 }),
		K(1, { hip = 11, tw = 4, lean = 23, drop = 4.4, fwd = 5.5, sl = 14, hr = 34, nod = 5 }),
		K(1.16, { hip = 13, tw = 6, lean = 34, roll = -2, drop = 7.4, fwd = 5, sl = 14, hr = 38, nod = 8 }),
		K(1.42, { hip = 11, tw = 5, lean = 29, roll = -2, drop = 6.2, fwd = 4, sl = 12, hr = 28, nod = 5 }),
		K(1.74, { hip = 4, tw = 2, lean = 9, drop = 2, fwd = 1.4, sl = 4, hr = 8 }),
		K(2, {}),
	},
	-- out of the knees and up from the right hip
	[4] = {
		K(0, {}),
		K(0.5, { hip = -22, tw = -20, lean = 19, roll = 9, drop = 7.6, fwd = -1.5, across = 2.4, sl = 4, hl = 10, nod = 4 }),
		K(0.8, { hip = 5, tw = -14, lean = 11, roll = 4, drop = 5.6, fwd = 2, across = 0.6, sl = 11, hr = 24 }),
		K(1, { hip = 22, tw = 6, lean = 1, roll = -3, drop = 2, fwd = 5, across = -0.6, sl = 13, hr = 42, nod = -3 }),
		K(1.16, { hip = 30, tw = 20, lean = -9, roll = -9, drop = 0.4, fwd = 6, across = -1.4, sl = 13, hr = 52, nod = -8 }),
		K(1.42, { hip = 24, tw = 22, lean = -8, roll = -8, drop = 0.6, fwd = 4.4, across = -1.2, sl = 10, hr = 36, nod = -6 }),
		K(1.74, { hip = 8, tw = 7, lean = -2, roll = -2, drop = 0.6, fwd = 1.4, sl = 3, hr = 8, nod = -1 }),
		K(2, {}),
	},
	-- from above the right shoulder down to the left knee
	[5] = {
		K(0, {}),
		K(0.5, { hip = -17, tw = -22, lean = -7, roll = 8, drop = 1.2, fwd = -3.4, across = 1.8, sl = 3, hl = 16, nod = -3 }),
		K(0.8, { hip = 6, tw = -18, lean = 6, roll = 4, drop = 2.4, fwd = 2, across = 0.4, sl = 12, hr = 24 }),
		K(1, { hip = 20, tw = 3, lean = 19, roll = -4, drop = 4.4, fwd = 5.4, across = -0.8, sl = 14, hr = 38, nod = 5 }),
		K(1.16, { hip = 27, tw = 20, lean = 26, roll = -10, drop = 6, fwd = 5.6, across = -1.8, sl = 14, hr = 44, nod = 7 }),
		K(1.42, { hip = 23, tw = 22, lean = 20, roll = -8, drop = 4.8, fwd = 4.4, across = -1.4, sl = 11, hr = 32, nod = 4 }),
		K(1.74, { hip = 8, tw = 7, lean = 6, roll = -2, drop = 1.6, fwd = 1.4, sl = 3, hr = 8 }),
		K(2, {}),
	},
	-- a point driven in: the right shoulder and the hip behind it, and out again
	[6] = {
		K(0, {}),
		K(0.5, { hip = -18, tw = -20, lean = -2, roll = 3, drop = 2.6, fwd = -4, across = 1, sl = 2, hl = 12 }),
		K(0.8, { hip = 8, tw = -6, lean = 9, drop = 3.2, fwd = 3.5, sl = 13, hr = 28, nod = 3 }),
		K(1, { hip = 24, tw = 16, lean = 17, roll = -3, drop = 3.6, fwd = 8, across = -0.6, sl = 16, hr = 46, nod = 5 }),
		K(1.16, { hip = 25, tw = 18, lean = 18, roll = -4, drop = 3.8, fwd = 8.4, across = -0.8, sl = 16, hr = 48, nod = 5 }),
		K(1.42, { hip = 14, tw = 7, lean = 9, roll = -2, drop = 2.4, fwd = 4, sl = 11, hr = 26, nod = 2 }),
		K(1.74, { hip = 4, tw = 1, lean = 2, drop = 0.8, fwd = 1, sl = 3, hr = 6 }),
		K(2, {}),
	},
	-- a point driven up from below, the legs push it
	[7] = {
		K(0, {}),
		K(0.5, { hip = -20, tw = -18, lean = 14, roll = 7, drop = 6.4, fwd = -2, across = 1.6, sl = 3, hl = 8, nod = 2 }),
		K(0.8, { hip = 7, tw = -8, lean = 10, roll = 2, drop = 4.8, fwd = 3, sl = 12, hr = 26 }),
		K(1, { hip = 24, tw = 14, lean = 6, roll = -4, drop = 1.4, fwd = 7.4, across = -0.8, sl = 15, hr = 50, nod = -4 }),
		K(1.16, { hip = 26, tw = 17, lean = 4, roll = -5, drop = 0.8, fwd = 7.8, across = -1, sl = 15, hr = 54, nod = -5 }),
		K(1.42, { hip = 14, tw = 7, lean = 4, roll = -2, drop = 1.6, fwd = 3.8, sl = 10, hr = 28, nod = -1 }),
		K(1.74, { hip = 4, tw = 1, lean = 1, drop = 0.8, fwd = 1, sl = 3, hr = 6 }),
		K(2, {}),
	},
}
-- the other way round, off the left leg onto the right one
local function Mirror(keys)
	local out = {}
	for i, k in ipairs(keys) do
		local q = { t = k.t }
		for j = 1, N do q[j] = k[j] end
		q[TW], q[ROLL], q[HIP], q[ACROSS] = -k[TW], -k[ROLL], -k[HIP], -k[ACROSS]
		q[SL], q[SR], q[HL], q[HR] = k[SR], k[SL], k[HR], k[HL]
		out[i] = q
	end
	return out
end
WAYS[2] = Mirror(WAYS[1])
-- (the short one that comes up from the left hip)
WAYS[8], WAYS[9], WAYS[10] = Mirror(WAYS[4]), Mirror(WAYS[5]), Mirror(WAYS[6])
MB.LOWLEFT, MB.CHOPLEFT, MB.STABLEFT = 8, 9, 10

---------------------------------------------------------------------------
-- curves
---------------------------------------------------------------------------
local function Slope(p, q, d1, d2) return p * q <= 0 and 0 or (d1 + d2) * p * q / (d2 * p + d1 * q) end
-- one unbroken movement through all the keys; j: one of the values
local function Val(keys, t, j)
	local n = #keys
	if t <= keys[1].t then return keys[1][j] end
	if t >= keys[n].t then return keys[n][j] end
	local i = 1
	while keys[i + 1].t < t do i = i + 1 end
	local a, b, z, y = keys[i], keys[i + 1], keys[i - 1], keys[i + 2]
	local h = b.t - a.t
	local x = (t - a.t) / h
	local s = (b[j] - a[j]) / h
	local m0 = z and Slope((a[j] - z[j]) / (a.t - z.t), s, a.t - z.t, h) or 0
	local m1 = y and Slope(s, (y[j] - b[j]) / (y.t - b.t), h, y.t - b.t) or 0
	local x2 = x * x
	local x3 = x2 * x
	return (2 * x3 - 3 * x2 + 1) * a[j] + (x3 - 2 * x2 + x) * h * m0 + (3 * x2 - 2 * x3) * b[j] + (x3 - x2) * h * m1
end

local function Smooth(x)
	x = math.Clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

--[[ The time of a blow. It used to go at one speed from the shoulder to the target, which is what made
	it look like something pushed through the air. Now it is drawn back, waits there for a moment and
	then gets faster until it lands; it runs on fast behind that and comes home slowly.
	Phase in (0 begins, 1 lands, 2 over, even in time), phase out. wound: it was drawn back already ]]
function MB.Warp(p, wound)
	if p >= 1 then
		local y = p - 1
		if y < 0.2 then local k = 1 - y / 0.2 return 1 + 0.36 * (1 - k * k) end
		local k = (y - 0.2) / 0.8
		return 1.36 + 0.64 * (k * k * (3 - 2 * k) * 0.6 + k * 0.4)
	end
	if p <= 0 then return 0 end
	if wound then return p ^ 1.7 end
	if p < 0.5 then local k = 1 - p / 0.5 return 0.48 * (1 - k * k) end
	if p < 0.6 then return 0.48 + 0.02 * (p - 0.5) / 0.1 end
	return 0.5 + 0.5 * ((p - 0.6) / 0.4) ^ 1.7
end

-- before the arms get there the hips have been: they run ahead of the back, the feet with them
local AHEAD = { [HIP] = 0.07, [SL] = 0.08, [SR] = 0.08, [FWD] = 0.05, [DROP] = 0.03, [NOD] = -0.03 }
function MB.At(kind, t, k, out)
	local keys = WAYS[kind] or WAYS[1]
	out = out or {}
	local ahead = Smooth(t / 0.4)
	local late2 = 1 - Smooth((t - 1.2) / 0.5)
	for j = 1, N do
		local a = AHEAD[j]
		out[j] = Val(keys, a and t + a * ahead * late2 or t, j) * k
	end
	-- a foot that goes somewhere is lifted for it
	local up = 0
	if t > 0.5 and t < 0.94 then up = 2.6 * sin((t - 0.5) / 0.44 * pi) elseif t > 1.36 and t < 1.92 then up = 1.5 * sin((t - 1.36) / 0.56 * pi) end
	out.up = up * min(k, 1)
	return out
end

-- For the posed ones: st.body goes after where the blow wants it (nil: nothing, back to standing), so
-- whatever begins or is broken off begins from where the body is. st.bw: how much it is in use
local aim = {}
function MB.Follow(st, kind, t, k, dt)
	local b = st.body
	if not b then b = { up = 0 } for j = 1, N do b[j] = 0 end st.body, st.bw = b, 0 end
	if kind then MB.At(kind, t, k, aim) end
	local e = 1 - math.exp(-dt * (kind and 30 or 9))
	for j = 1, N do b[j] = b[j] + ((kind and aim[j] or 0) - b[j]) * e end
	b.up = b.up + ((kind and aim.up or 0) - b.up) * e
	st.bw = st.bw + ((kind and 1 or 0) - st.bw) * e
end

-- the heavy end trails behind the hands and is thrown past them at the last moment: where it points
-- (the values from..to of a pose) is read a little earlier in the blow than where the hands are
local late = {}
function MB.Whip(along, keys, p, out, ...)
	if p <= 0.4 or p >= 1 then return end
	along(keys, p - 0.075 * sin((p - 0.4) / 0.6 * pi), late)
	for _, j in ipairs({ ... }) do out[j] = late[j] end
end

-- what is handed to hg.BodyDip: lean, twist, knees, roll, left foot, nod, and the rest in a table
function MB.Give(s, w)
	w = w or 1
	s.w = w
	return s[LEAN] * w, s[TW] * w, s[DROP] * w, s[ROLL] * w, s[SL] * w, s[NOD] * w, s
end

---------------------------------------------------------------------------
-- weapons that are swung by a clip of their own model (hatchets, machetes, pipes, swords, spears...)
---------------------------------------------------------------------------
-- which way its clip goes, by the way its blow is traced
local function KindOf(wep, second)
	local MH = hg.MeleeHit
	if MH and MH.IsThrust(wep, second and 2 or 1) then return MB.STAB end
	local rads = tonumber(second and wep.AttackRads2 or wep.AttackRads) or 65
	if rads < 12 then return MB.STAB end
	local a = math.NormalizeAngle(tonumber(second and wep.SwingAng2 or wep.SwingAng) or -90)
	if a > 40 and a < 140 then return a > 100 and MB.LOWLEFT or MB.LOW end
	if a > -25 and a <= 40 then return MB.RIGHT end
	if a >= 140 or a < -155 then return MB.LEFT end
	if a > -65 then return MB.CHOP end
	if a < -115 then return MB.CHOPLEFT end
	return MB.OVER
end

local sum = {}
local function ClipState(wep)
	local s = wep.hgClipBody
	if not s then s = { hitAt = wep:GetLastAttack(), w = 0 } wep.hgClipBody = s end
	return s
end

function MB.Clip(wep)
	if not wep.ismelee or not wep.GetLastAttack or not wep.GetAttackType or wep.hgStance or wep.HeavyGeo then return end
	local s = ClipState(wep)
	local now = CurTime()
	local hitAt = wep:GetLastAttack()
	local CH = hg.MeleeCharge
	local kind, start = 0, 0
	if CH and CH.Read then kind, start = CH.Read(wep) end
	local prof = kind ~= 0 and CH.GetProfile(wep)
	if prof then
		-- drawn back: into the back leg
		s.kind, s.wound = KindOf(wep, kind == 2), now
		s.k = Smooth(min((now - start) / prof.wind * 1.3, 1))
		s.run = nil
		MB.At(s.kind, 0.5 * s.k, 1, sum)
		return sum
	end
	if s.hitAt ~= hitAt then
		s.hitAt = hitAt
		if hitAt > now - 0.2 then
			local second = wep:GetAttackType() == 2
			s.run, s.kind, s.charged = now, KindOf(wep, second), s.wound and now - s.wound < 0.3
			local half = (tonumber(second and wep.Attack2TimeLength or wep.AttackTimeLength) or 0.1) * 0.5
			s.lead = max(hitAt + half - now, 0.06)
			s.after = math.Clamp((tonumber(second and wep.AnimTime2 or wep.AnimTime1) or 0.8) - s.lead, 0.4, 0.9)
		end
	end
	if not s.run then
		-- let go without a blow
		if s.wound and now - s.wound < 0.3 and s.k then MB.At(s.kind, 0.5 * s.k * (1 - (now - s.wound) / 0.3), 1, sum) return sum end
		return
	end
	local t = now - s.run
	local p = t < s.lead and t / s.lead or 1 + (t - s.lead) / s.after
	if p >= 2 or p < 0 then s.run = nil return end
	-- light things are not swung with everything
	local k = (s.charged and 1 or 0.72) * math.Clamp(0.7 + (wep.weight or 1) * 0.25, 0.75, 1.1)
	MB.At(s.kind, s.charged and (p < 1 and 0.5 + 0.5 * MB.Warp(p, true) or MB.Warp(p)) or MB.Warp(p), k, sum)
	return sum
end
function MB.ClipBody(wep) return MB.Give(sum) end
MB.CLIP = { Body = MB.ClipBody }
MB.TEST = { Body = function() return MB.Give(MB.Test) end }

---------------------------------------------------------------------------
-- your own eyes: the head sits on that body
---------------------------------------------------------------------------
-- (what BodyDip was given for your own body, kept for the picture after it)
function MB.Own(lean, twist, drop, roll, x)
	MB.own = MB.own or {}
	local o = MB.own
	o.at, o.lean, o.turn, o.drop, o.roll = FrameNumber(), lean, twist + (x and x[HIP] * (x.w or 1) or 0), drop, roll
	o.fwd, o.across = x and x[FWD] * (x.w or 1) or 0, x and x[ACROSS] * (x.w or 1) or 0
end

local cvView = CreateClientConVar("hg_melee_view", "1", true, false, "How much your view goes with the body when you swing a melee weapon (0 = not at all)", 0, 2)
local shown = { f = 0, r = 0, u = 0, roll = 0, p = 0 }
hook.Add("PostHGCalcView", "hg_melee_body", function(ply, view)
	local o = MB.own
	local on = o and FrameNumber() - o.at < 3 and ply == LocalPlayer() and hg.GetCurrentCharacter(ply) == ply
	if not on and abs(shown.f) + abs(shown.r) + abs(shown.u) + abs(shown.roll) < 0.02 then return end
	local k = on and cvView:GetFloat() or 0
	local e = 1 - math.exp(-min(RealFrameTime(), 0.05) * 26)
	shown.f = Lerp(e, shown.f, k > 0 and (o.fwd * 0.42 + o.lean * 0.05) * k or 0)
	shown.r = Lerp(e, shown.r, k > 0 and (o.across * 0.35 + o.roll * 0.07 - o.turn * 0.018) * k or 0)
	shown.u = Lerp(e, shown.u, k > 0 and -(o.drop * 0.3 + max(o.lean, 0) * 0.035) * k or 0)
	shown.roll = Lerp(e, shown.roll, k > 0 and (o.roll * 0.28 - o.turn * 0.035) * k or 0)
	shown.p = Lerp(e, shown.p, k > 0 and o.lean * 0.07 * k or 0)
	local yaw = Angle(0, view.angles.y, 0)
	local off = yaw:Forward() * shown.f + yaw:Right() * shown.r + Vector(0, 0, shown.u)
	local tr = util.TraceHull({ start = view.origin, endpos = view.origin + off, mins = Vector(-3, -3, -3), maxs = Vector(3, 3, 3), filter = ply, mask = MASK_SOLID_BRUSHONLY })
	view.origin = tr.HitPos
	view.angles.r = view.angles.r + shown.roll
	view.angles.p = view.angles.p + shown.p
end)

local NAMES = { right = 1, left = 2, over = 3, low = 4, chop = 5, stab = 6, rise = 7 }
concommand.Add("melee_body_test", function(_, _, args)
	local kind = NAMES[args[1] or ""]
	MB.Test = kind and MB.At(kind, tonumber(args[2]) or 1, tonumber(args[3]) or 1) or nil
end)
