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

-- the guard: fists closed tight at the height of the chin and as wide as the shoulders, the
-- thumb side up and the knuckles to the front, the elbows a little outside the body. The
-- lead hand is higher and further out. (A punch turns the fist over on its way.)
local IDLE = {
	L = { 10.6, 5.4, -6.2, 0.62, -0.24, 0.75, -0.6, -0.4, 0.7, -3, 15.5, -21 }, -- the lead hand, out in front
	R = { 8.8, 5.4, -7.9, 0.64, -0.26, 0.72, -0.6, -0.42, 0.68, -4, 16, -21 }, -- the rear one, by the chin
}
-- what you see of them yourself: the way GMod holds its own fists, big and close, the
-- thumbs to you and the forearms coming in from the corners
local OWN = {
	L = { 14, 5.4, -5.6, 0.76, -0.28, 0.59, -0.5, -0.4, 0.77, -3, 16, -21 },
	R = { 12.4, 5.5, -6.7, 0.75, -0.29, 0.6, -0.5, -0.42, 0.76, -4, 16, -21 },
}
-- covered up: the lead hand out in front at the brow, the rear one tight against the
-- cheek and lower, never the same twice over. The elbows hang outside the shoulders, or
-- the forearms would cross as you look down
local BLOCK = {
	L = { 8.8, 3.3, -2, 0.2, -0.34, 0.92, -0.62, -0.75, 0.1, 3, 11, -21 },
	R = { 6.6, 4.4, -3.6, 0.1, -0.24, 0.96, -0.64, -0.74, 0.06, 0, 10, -22 },
}
local OWN_BLOCK = {
	L = { 11.4, 3.3, -3.4, 0.42, -0.3, 0.86, -0.5, -0.82, 0.24, 1, 12, -24 },
	R = { 9.8, 4.5, -4.6, 0.36, -0.28, 0.89, -0.52, -0.82, 0.24, 0, 12, -24 },
}
-- the hand that is not punching
local CHIN = { 7.8, 5.8, -6.8, 0.46, -0.3, 0.84, -0.66, -0.45, 0.6, -2, 13.5, -22 }
local DOWN = { 5, 8, -17, 0.9, 0, -0.3, 0, -0.6, 0.8, 0, 12, -24 }
-- the uppercut, loaded: the fist low by the ribs, the elbow behind it
local LOW = { 8, 6.2, -10, 0.86, -0.2, 0.3, 0.1, 0.8, 0.55, -10, 9, -22 }
-- the other hand under a heavy blow: tucked in at the cheek, out of its way
local TUCK = { 7.2, 6.4, -7.6, 0.34, -0.27, 0.9, -0.68, -0.48, 0.55, -1, 12.5, -22 }
-- the right hook, drawn back
local COCKED = { 6.6, 7.8, -5.6, 0.5, -0.35, 0.78, -0.75, -0.2, 0.6, -10, 16, -17 }

-- hit: seconds until it lands, the same as on the server (weapon_hands_sh.lua). load:
-- drawn back; through: the point the fist bends round; out: contact; past: where it runs
-- on to when nothing is in the way. sink: how far it goes on into somebody. body: the lean
-- forward and the drop of the hips as it lands, then both while it is drawn back.
-- own: the same blow laid out for your own view: just as long an arm, driven straight away
-- from you out of the corner, the back of the fist up and the wrist in line behind it.
-- lunge: how far your eyes go in behind it. lift: how much of the way the elbow is up already
-- as it sets off (hooks); without it the elbow stays down behind the fist until the arm is
-- nearly out
local PUNCH = {
	-- jab: snaps out and is back before you see it
	{
		hit = 0.11, stay = 0.035, back = 0.32, sink = 1.4, twist = 1.8, body = { 9, 1.6, -1.5, 1 },
		load = { 6.6, 5.4, -6.2 }, through = { 11.5, 4.2, -4 },
		out = { 16, 1.5, -2.2, 0.99, -0.17, 0.05, -0.06, -0.99, 0.12, 4, 11.5, -22 },
		past = { 17.2, 1.1, -2.2, 0.99, -0.16, 0.02, -0.05, -0.99, 0.1, 4, 12, -21 },
		own = {
			lunge = 1.5, load = { 10, 5.2, -6.4 }, through = { 12, 3.9, -5 },
			out = { 18.6, 1.5, -3.5, 0.98, -0.14, 0.12, -0.12, -0.97, 0.2, 4, 12, -22 },
			past = { 20.4, 1.1, -3.4, 0.98, -0.12, 0.1, -0.1, -0.98, 0.18, 4, 12.5, -21 },
		},
	},
	-- cross: the whole right side goes in behind it
	{
		hit = 0.13, stay = 0.05, back = 0.4, sink = 2.2, twist = 3.2, body = { 16, 3.2, -6, 2.4 },
		load = { 5.4, 6.6, -5.8 }, through = { 11, 6, -3.6 },
		out = { 16.6, 1.5, -2, 0.93, -0.34, 0.1, -0.2, -0.97, 0.08, 4, 12.5, -21 },
		past = { 18.2, 0.8, -2.4, 0.93, -0.34, 0.05, -0.18, -0.98, 0.04, 4, 13, -20 },
		own = {
			lunge = 2.6, load = { 7.4, 6.4, -6 }, through = { 12.4, 5.4, -4.2 },
			out = { 19.4, 0.9, -3.3, 0.96, -0.24, 0.1, -0.2, -0.96, 0.18, 4, 12.8, -21 },
			past = { 21.4, 0.1, -3.6, 0.96, -0.24, 0.06, -0.18, -0.97, 0.14, 4, 13.2, -20 },
		},
	},
	-- lead hook: a short whip with the elbow up behind it
	{
		hit = 0.15, stay = 0.09, back = 0.42, sink = 2.2, twist = 2.9, body = { 9, 3.4, -4, 2.8 }, carry = 0.5, lift = 0.3,
		load = { 6.6, 8.6, -5.4 }, through = { 15.5, 13, -1 },
		out = { 13.6, 1.6, -0.9, 0.34, -0.94, 0.05, -0.25, -0.1, 0.96, 3, 21, -10 },
		past = { 11, -4.4, -1.6, -0.12, -0.98, -0.04, -0.2, 0.05, 0.97, 6, 20, -7 },
		own = {
			lunge = 1.6, load = { 9, 7.8, -5.6 }, through = { 17.5, 11.5, -2 },
			out = { 14.6, 1.2, -2.2, 0.42, -0.9, 0.06, -0.28, -0.08, 0.95, 3, 21, -10 },
			past = { 11.4, -4.6, -3, -0.05, -0.99, -0.06, -0.2, 0.05, 0.97, 7, 20, -6 },
		},
	},
	-- over the top: up beside the ear, then down through it
	{
		hit = 0.16, stay = 0.08, back = 0.44, sink = 2.4, twist = 3, body = { 21, 5, -6, 0 }, carry = 0.45, lift = 0.3,
		load = { 5.8, 7.2, -1 }, through = { 12, 6.6, 4.6 },
		out = { 15.8, 2, -2.4, 0.93, -0.3, -0.18, 0, -0.99, 0.12, 2, 18, -10 },
		past = { 14.4, -0.6, -6.4, 0.78, -0.42, -0.45, 0, -0.98, 0.2, 3, 17, -13 },
		own = {
			lunge = 2.8, load = { 7.6, 6.8, -3 }, through = { 13.5, 5.6, 3.6 },
			out = { 18.6, 1.1, -3.4, 0.94, -0.26, -0.12, -0.04, -0.98, 0.16, 2, 18, -10 },
			past = { 17.4, -0.8, -7.6, 0.84, -0.36, -0.34, 0, -0.97, 0.22, 3, 17, -13 },
		},
	},
}
-- the right hook: wide, level, the elbow up behind it, and on across
local HOOK = {
	hit = 0.17, stay = 0.12, back = 0.52, sink = 3, twist = 3.9, body = { 15, 4.6, -6, 3.6 }, carry = 0.6, ready = 0.42, lift = 0.35,
	load = { 5.8, 9.4, -5.6 }, through = { 17, 15, 0 },
	out = { 14.8, 1.8, -0.8, 0.24, -0.97, 0.04, -0.2, -0.05, 0.97, 4, 22, -10 },
	past = { 10.8, -6, -2.4, -0.42, -0.9, -0.05, -0.2, 0.1, 0.97, 8, 20, -8 },
	own = {
		lunge = 2.6, load = { 7.6, 8.8, -5.4 }, through = { 18.5, 13.5, -1.4 },
		out = { 15, 1.2, -2, 0.34, -0.93, 0.05, -0.22, -0.05, 0.97, 4, 22, -10 },
		past = { 11, -5.6, -3.2, -0.34, -0.93, -0.06, -0.2, 0.1, 0.97, 8, 20, -6 },
	},
}
-- the uppercut: the knees go first, then straight up through the chin, the palm to
-- yourself, and on over the top
local UPPER = {
	hit = 0.2, stay = 0.14, back = 0.55, sink = 2.8, twist = 3.2, body = { -11, -2.5, 15, 8.8 }, carry = 0.9, ready = 0.54,
	load = { 7.2, 6.4, -12 }, through = { 14.5, 4.4, -12.5 },
	out = { 13, 1.8, -4.6, 0.3, -0.06, 0.95, 0.1, 1, 0.05, 4, 9, -25 },
	past = { 10.6, 1.2, 2.6, -0.06, -0.12, 0.99, 0.2, 1, 0.1, 6, 10, -23 },
	own = {
		lunge = 1.8, load = { 8.4, 5, -10.4 }, through = { 14, 3.6, -11 },
		out = { 12.6, 1.2, -3.4, 0.26, -0.08, 0.96, 0.1, 1, 0.05, 4, 10, -25 },
		past = { 8.8, 0.8, 3.4, -0.1, -0.12, 0.98, 0.2, 1, 0.1, 6, 11, -22 },
	},
}
-- the shove: palms drawn in wide by the chest, driven out together, and the hands drop
-- over what they have just thrown away
local PUSH_LOAD = { 6.6, 6.6, -7, 0.55, -0.33, 0.76, -0.42, -0.86, 0.28, -5, 13.5, -20 }
local PUSH_OUT = { 17.4, 3.9, -4, 0.3, -0.28, 0.91, -0.36, -0.93, 0, 3, 14, -16 }
local PUSH_AFTER = { 16.6, 4.4, -7, 0.9, -0.3, 0.12, -0.18, -0.97, 0.12, 2, 15, -16 }

local OWN_PUSH_OUT = { 11.4, 5.3, -4.4, 0.3, -0.28, 0.91, -0.36, -0.93, 0, 3, 14, -16 }
local OWN_PUSH_AFTER = { 11.2, 5.6, -7.4, 0.9, -0.3, 0.4, -0.18, -0.97, 0.12, 2, 15, -16 }
local OWN_CHIN = { 11.2, 5.5, -5.9, 0.64, -0.29, 0.71, -0.56, -0.44, 0.7, -3, 15, -22 }
local OWN_TUCK = { 10.4, 5.9, -6.3, 0.58, -0.28, 0.77, -0.6, -0.46, 0.65, -3, 14.5, -22 }
local function Smooth(x)
	x = x < 0 and 0 or x > 1 and 1 or x
	return x * x * (3 - 2 * x)
end

local function Copy(out, a) for i = 1, 12 do out[i] = a[i] end return out end
local function Mix(out, a, b, k) for i = 1, 12 do out[i] = a[i] + (b[i] - a[i]) * k end return out end

-- pulled home by a spring: off at once, quick, a hair past the guard and still
local function Home(x)
	if x <= 0 then return 0 elseif x >= 1 then return 1 end
	return 1 - math.exp(-7.5 * x) * (math.cos(7.5 * x) + math.sin(7.5 * x))
end

-- What a blow meets decides how it ends:
--   soft   somebody: the fist sinks in, sticks, and comes away heavy
--   guard  a raised guard: it glances off outwards
--   hard   a wall: stopped dead, thrown back, the wrist gives and the hand is sore
--   prop   something that can move: a short knock, a little of both
-- nil: nothing at all, and it runs on to where the arm ends
local META = {
	soft = { hold = 0.045, slow = 1, jolt = 0.8 },
	guard = { hold = 0.02, slow = 1, jolt = 0.95, bounce = 2, glance = 3 },
	prop = { hold = 0.015, slow = 1, jolt = 0.95, bounce = 1.9 },
	hard = { hold = 0, slow = 1.25, jolt = 1.3, bounce = 3.8, sore = 1 },
}

-- one hand of a punch, t seconds in. from: where the hand was, base: where it goes back to,
-- met: what it hit (above). Returns how far into it the body is: -1 drawn back, 1 through
-- the target; and how sore the hand is
local function Strike(out, way, set, from, base, t, met)
	local hit = way.hit
	local ready = hit * (way.ready or 0.48)
	local load, through, o = set.load, set.through, set.out
	local lift = way.lift or 0
	if t < ready then
		local k = Smooth(t / ready)
		Copy(out, from)
		for i = 1, 3 do out[i] = from[i] + (load[i] - from[i]) * k end
		for i = 10, 12 do out[i] = from[i] + (o[i] - from[i]) * lift * k end
		return -k, 0
	end
	if t < hit then
		local lin = (t - ready) / (hit - ready)
		local k = lin * (0.2 + 0.8 * lin) -- thrown: gathers speed and is fastest where it lands
		-- a hook is led by its elbow, a straight keeps it down; the fist turns over at the end
		local turn = Smooth(k * k)
		local elbow = lift > 0 and lift + (1 - lift) * Smooth(lin * 1.4) or Smooth((lin - 0.25) / 0.75)
		local g = 1 - k
		for i = 1, 3 do out[i] = g * g * load[i] + 2 * g * k * through[i] + k * k * o[i] end
		for i = 4, 9 do out[i] = from[i] + (o[i] - from[i]) * turn end
		for i = 10, 12 do out[i] = from[i] + (o[i] - from[i]) * elbow end
		-- the hips and the shoulder go first and the fist is whipped along behind them
		return -1 + 2 * Smooth(lin * 1.2), 0
	end

	t = t - hit
	-- the way it was going as it landed
	local dx, dy, dz = o[1] - through[1], o[2] - through[2], o[3] - through[3]
	local len = math.max(math.sqrt(dx * dx + dy * dy + dz * dz), 0.01)
	dx, dy, dz = dx / len, dy / len, dz / len

	local m = met and META[met]
	local stay = way.stay
	local sore, body = 0, 1
	if not m then
		Mix(out, o, set.past, 1 - (1 - math.min(t / stay, 1)) ^ 3)
	else
		stay = m.bounce and 0.06 + m.hold or stay + m.hold
		local along
		if m.bounce then
			-- off it like a ball off a wall: fast first, then the arm catches it
			Copy(out, o)
			along = -m.bounce * (1 - math.exp(-t * 42))
			body = 1 - 0.5 * (1 - math.exp(-t * 24))
		else
			-- into it, slower and slower
			Mix(out, o, set.past, (way.carry or 0) * (1 - math.exp(-t * 17)))
			along = way.sink * (1 - math.exp(-t * 38)) * (way.carry and 0.4 or 1)
		end
		-- the shock runs up the arm
		local shake = m.jolt * math.exp(-t * 20)
		out[1] = out[1] + dx * along - math.sin(t * 95) * 0.5 * shake
		out[2] = out[2] + dy * along + math.sin(t * 120 + 1) * 0.35 * shake
		out[3] = out[3] + dz * along + math.sin(t * 105) * 0.5 * shake
		-- and the wrist folds back a little under it
		local fold = m.jolt * math.min(t / 0.025, 1) * math.exp(-t * 9)
		out[5] = out[5] + 0.16 * fold
		out[6] = out[6] + 0.3 * fold
		if m.glance then
			local g = m.glance * (1 - math.exp(-t * 20))
			out[2], out[3] = out[2] + g, out[3] + g * 0.45
		end
		if m.sore then sore = math.min(t / 0.05, 1) * (1 - Smooth((t - 0.3) / 0.3)) end
	end
	if t <= stay then return body, sore end

	local x = (t - stay) / (way.back * (m and m.slow or 1))
	local k = Home(x)
	local e1, e2, e3 = out[10], out[11], out[12]
	Mix(out, out, base, k)
	-- the elbow falls back to the ribs first and the fist follows it
	local e = Smooth(x * 2.6)
	out[10], out[11], out[12] = e1 + (base[10] - e1) * e, e2 + (base[11] - e2) * e, e3 + (base[12] - e3) * e
	-- home below the line it went out on, the elbow coming down first
	local arc = math.sin(math.Clamp(k, 0, 1) * math.pi)
	out[2] = out[2] + arc * 0.7
	out[3] = out[3] - arc * (way.carry and 1.9 or 1.3)
	-- a sore hand is shaken off, only just
	if sore > 0 then
		out[3] = out[3] + math.sin(t * 52) * 0.3 * sore
		out[6] = out[6] + math.sin(t * 52 + 0.8) * 0.13 * sore
	end
	return body * (1 - math.Clamp(k, 0, 1)), sore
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
		st.froms = { L = st.fromL, R = st.fromR }
		st.off = { L = { 0, 0, 0 }, R = { 0, 0, 0 } }
		st.part = { L = 1, R = 1 }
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
		if wind > 0 then Mix(B, B, st.windKind == 2 and PUSH_LOAD or lead and (s.own and OWN_TUCK or TUCK) or st.windKind == 1 and LOW or COCKED, wind) end
		if block > 0.001 then Mix(B, B, (s.own and OWN_BLOCK or BLOCK)[side], block) end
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
		-- without what the shoulders added to it: that is added again below
		for side, from in pairs(st.froms) do
			local off = st.off[side]
			for i = 1, 3 do from[i] = from[i] - off[i] end
		end
		st.wasOpen = st.open or 0
		if s.act ~= "punch" then st.wind = 0 end
	end
	local t = s.at and math.max(s.clock - s.at, 0) or 99
	st.open, st.twist = st.windKind == 2 and wind or 0, (st.windKind == 2 and 0 or -1.7) * wind
	st.openL, st.openR = 0, 0
	st.longL, st.longR = 0, 0
	st.firmL, st.firmR, st.lunge = 0, 0, st.windKind ~= 2 and -0.8 * wind or 0
	st.squeezeL, st.squeezeR = 0.9, math.max(0.9, wind)
	st.lean, st.drop = st.windKind == 2 and -6 * wind or -3 * wind + 4 * block, 2.5 * wind + 2 * block
	local striking
	local act = s.act
	local way = act == "hook" and (s.upKind == 1 and UPPER or HOOK) or act == "punch" and (PUNCH[s.kind] or PUNCH[1]) or nil
	if way and t < way.hit + way.stay + way.back * 1.35 + 0.1 then
		local hook = act == "hook"
		local set = s.own and way.own or way
		local right = hook or s.right
		-- looked at as it sets off (how near is it?) and once more as it lands (what is it?)
		if s.probe and st.probed ~= s.at and t >= way.hit * 0.4 then
			st.probed = s.at
			st.met, st.metDist = s.probe(hook)
			st.landed = nil
		end
		if s.probe and st.landed ~= s.at and t >= way.hit then
			st.landed = s.at
			st.met, st.metDist = s.probe(hook)
			if s.onLand then s.onLand(st.met, hook, s.upKind == 1, right, s.kind) end
		end
		local mine = st.probed == s.at
		local met, dist = mine and st.landed == s.at and st.met or s.met, mine and st.metDist or nil
		local H = right and R or L
		local k, sore = Strike(H, way, set, right and st.fromR or st.fromL, right and BR or BL, t, met)
		-- never through what is in front of it; and if they are a bit further off, a bit further
		if dist then
			local room = dist - (hook and s.upKind ~= 1 and 3 or 5)
			if H[1] > room then H[1] = math.max(room, 3.5)
			elseif met and room > set.out[1] then H[1] = H[1] + math.min(room - set.out[1], 2.6) * math.Clamp(k, 0, 1) end
		end
		-- the other hand covers the chin meanwhile
		local other, from, base = right and L or R, right and st.fromL or st.fromR, right and BL or BR
		local cover = math.max(k, 0)
		striking = right and "R" or "L"
		Mix(other, from, base, Smooth(t / 0.16))
		Mix(other, other, s.own and (hook and OWN_TUCK or OWN_CHIN) or hook and TUCK or CHIN, cover * (1 - block))
		-- two of the same are never quite the same
		local vary = math.min(1 - math.abs(k), 1)
		vary = 1 - vary * vary
		if st.varyAt ~= s.at then
			st.varyAt = s.at
			local seed = s.at * 37.3
			st.varyY, st.varyZ = math.sin(seed) * 0.5, math.sin(seed * 1.7 + 2) * 0.55
		end
		-- loose until it lands, then hard; a sore hand comes open a little
		local hard = math.Clamp(k * 1.1 + 0.75, 0.45, 1) * (1 - 0.8 * sore)
		local idle = right and "squeezeL" or "squeezeR"
		st[idle] = math.max(st[idle], 0.6 * math.max(k, 0))
		if right then st.squeezeR = math.max(st.squeezeR, hard) else st.squeezeL = math.max(st.squeezeL, hard) end
		st[right and "openR" or "openL"] = 0.24 * sore
		H[2], H[3] = H[2] + st.varyY * vary, H[3] + st.varyZ * vary
		local body = way.body
		st[right and "firmR" or "firmL"] = math.max(k, 0)
		if not hook and not way.lift then st[right and "longR" or "longL"] = Smooth((H[1] - 11) / 5) end
		st.lunge = (set.lunge or 0) * (k > 0 and k or k * 0.35)
		st.twist = (right and 1 or -1) * (k > 0 and k or k * 0.45) * way.twist
		st.lean = k > 0 and body[1] * k or -body[3] * k
		st.drop = k > 0 and body[2] * k or -body[4] * k
	elseif act == "push" and t < 0.75 then
		local PUSH_OUT, PUSH_AFTER = s.own and OWN_PUSH_OUT or PUSH_OUT, s.own and OWN_PUSH_AFTER or PUSH_AFTER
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
				H[1] = H[1] + (s.own and 0.6 or 1.3) * on * (1 - k)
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
	Spring(st, "cam", st.lunge, dt, 700, 38)
	local turn = Spring(st, "sway", st.twist or 0, dt, 460, 28)
	local dip = Spring(st, "dip", (st.drop or 0) + (s.fall or 0), dt, 300, 23)
	for side, H in pairs(st.hands) do
		local own = side == "R" and 1 or -1
		-- (hardly the one that strikes, which has a way of its own)
		local part = math.Approach(st.part[side], striking == side and 0.15 or 1, dt * 9)
		st.part[side] = part
		local off = st.off[side]
		off[1] = math.Clamp(turn * own * 0.9, -1.3, 1.6) * part
		off[2] = -turn * own * 0.35 * part
		off[3] = -math.Clamp(dip * 0.2, -1.6, 1.6) * part
		for i = 1, 3 do H[i] = H[i] + off[i] end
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
F.OwnEyes = OwnEyes

local ARM = 22.3 -- a little less than a whole arm: the elbow never locks
local LONG = 22.95 -- a straight as it lands: all but locked

-- The fist hold pulls the shoulders up to the ears and back, which leaves nothing of
-- the arm for a punch. They come down to where shoulders are, and go in with the fist
-- straight: 0-1, a jab or a cross at the end of its way; the arm is stretched for it
local function Shoulder(wep, ply, side, wrist, eye, ang, straight)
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
	local arm2 = ARM + (LONG - ARM) * straight
	if far > arm2 then pos = pos + d * (math.min(far - arm2, 5) / far)
	elseif far > 18 then pos = pos - d * (math.min(arm2 - far, 1.8) * straight / far) end
	local by = pos - was
	-- (kept within reach, never let go of: that was a twitch)
	local by2 = by:LengthSqr()
	if by2 > 200 then
		by:Mul(math.sqrt(200 / by2))
		pos = was + by
	end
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

local function PutHand(wep, ply, side, pose, open, hard, firm, straight, eye, ang)
	local fist = Reference("fist")
	if not fist then return false end
	local s = side == "R" and 1 or -1
	local f, r, u = ang:Forward(), ang:Right() * s, ang:Up()
	local out, own = pose[1], OwnEyes(wep)
	-- the camera moves well forward as you look down (hg.viewAt): the hands go with it, or
	-- they would be cut off at the lens
	local from = eye
	if own and ang.p > 10 and isvector(hg.viewAt) then
		local off = hg.viewAt - eye
		local long = off:Length()
		if long > 12 then off:Mul(12 / long) end
		from = eye + off * Smooth((ang.p - 10) / 25)
	end
	local pos = from + f * out + r * pose[2] + u * pose[3]
	local point = (f * pose[4] + r * pose[5] + u * pose[6]):GetNormalized()
	local thumb = f * pose[7] + r * pose[8] + u * pose[9]
	local ref = fist[side]
	-- looking down the elbows stay out at the sides
	local pole = eye + f * pose[10] + r * (pose[11] + (own and 9 * Smooth((ang.p - 15) / 45) or 0)) + u * pose[12]
	local shoulder = Shoulder(wep, ply, side, pos, eye, ang, straight)
	if shoulder then point = Straight(ply, side, shoulder, pos, pole, point, open * 50 + (own and 4 * (1 - firm) or 0) - 9 * firm) end
	local _, handAng = LocalToWorld(vector_origin, ref.turn, vector_origin, point:AngleEx(thumb))

	local hand = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	local hm = hand and ply:GetBoneMatrix(hand)
	if not hm then return false end
	hm:SetTranslation(pos)
	hm:SetAngles(handAng)
	-- seen from behind an arm that reaches out, a fist all but vanishes in its sleeve
	local big = own and 1 + Smooth((out - 6.8) / 3.6) * (0.16 + 0.26 * firm) or 1
	if big > 1 then hm:SetScale(Vector(big, big, big)) end
	ply:SetBoneMatrix(hand, hm)

	local flat = open > 0.01 and Reference("open") or nil
	flat = flat and flat[side].bones
	for name, v in pairs(ref.bones) do
		local b = ply:LookupBone(name)
		local m = b and ply:GetBoneMatrix(b)
		if m then
			local lp, la = v[1], v[2]
			local soft = hard < 0.99 and ref.loose[name]
			if soft then lp, la = LerpVector(hard, soft[1], lp), LerpAngle(hard, soft[2], la) end
			local o = flat and flat[name]
			if o then lp, la = LerpVector(open, lp, o[1]), LerpAngle(open, la, o[2]) end
			local p, a = LocalToWorld(lp * big, la, pos, handAng)
			m:SetTranslation(p)
			m:SetAngles(a)
			if big > 1 then m:SetScale(Vector(big, big, big)) end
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
		Spring(st, "bTurn", st.twist or 0, dt, 620, 36)
		Spring(st, "bLean", st.lean or 0, dt, 560, 36)
		Spring(st, "bDrop", st.drop or 0, dt, 460, 33)
	end
	local turn, lean, drop = math.Clamp(st.bTurn, -4.4, 4.4), math.Clamp(st.bLean, -15, 24), math.Clamp(st.bDrop, -2.5, 9)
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

-- what the fist in front of these eyes is about to run into, and how far off it is.
-- Asked for once or twice a punch, by whoever sees it: the blow itself is the server's
local pWep, pPly
local MOVES = { prop_physics = true, prop_physics_multiplayer = true, prop_physics_override = true, func_physbox = true, func_physbox_multiplayer = true, prop_dynamic = true }
local function Probe(heavy)
	local tr = hg.eyeTrace(pPly, heavy and 54 or 45)
	if not tr or not tr.Hit or tr.HitSky then return end
	local dist = tr.StartPos:Distance(tr.HitPos)
	local ent = tr.Entity
	if not IsValid(ent) then return "hard", dist end
	if ent:IsPlayer() then
		local wep = ent:GetActiveWeapon()
		if IsValid(wep) and wep.GetBlocking and wep:GetBlocking() and ent:GetAimVector():Dot(pPly:GetAimVector()) < -0.3 then return "guard", dist end
		return "soft", dist
	end
	if ent:IsNPC() or ent:IsNextBot() or ent:IsRagdoll() then return "soft", dist end
	if MOVES[ent:GetClass()] or ent:IsWeapon() then return "prop", dist end
	return "hard", dist
end

-- your own head feels it land
local function OnLand(met, heavy, upper, right, kind)
	if not met or not pWep:IsLocal() or not ViewPunch then return end
	local side = right and 1 or -1
	local much = (heavy and 2.3 or kind == 1 and 0.9 or 1.35) * (met == "hard" and 1.5 or met == "guard" and 1.2 or 1)
	if upper then ViewPunch(Angle(-0.7 * much, 0.2, 0.3 * much)) return end
	-- thrown back the way it came
	ViewPunch(Angle(-0.45 * much, (met == "soft" and -0.3 or 0.5) * side * much, -0.7 * side * much))
end

-- your eyes go in behind the blow a little, and come back with it (hg.KickView)
function F.View(ply, view)
	local wep = ply:GetActiveWeapon()
	local st = IsValid(wep) and wep.fistState
	if not st or not st.cam or CurTime() - (st.seen or 0) > 0.1 or IsValid(ply:GetNWEntity("FakeRagdoll")) then return end
	local by = math.Clamp(st.cam, -1.5, 3.5)
	if math.abs(by) < 0.02 then return end
	local f = view.angles:Forward()
	f.z = f.z * 0.4
	view.origin = view.origin + f * by - UP * math.max(by, 0) * 0.22
end

local input = {}
-- once a frame: what the hands are doing. body: the ragdoll, for someone who is down
function F.Step(wep, ply, st, own, body)
	if st.frame == FrameNumber() then return end
	st.frame = FrameNumber()
	local now = CurTime()
	local s = input
	s.now, s.dt = now, math.Clamp(now - (st.seen or now), 0, 0.1)
	s.clock = now -- a blow has its own way of stopping (META)
	s.wind, s.block = wep:PowerWind(), wep:GetBlocking()
	s.own = own
	s.windKind, s.upKind = wep:WindKind(), wep.upKind
	local vel = (body or ply):GetVelocity()
	local ground = body ~= nil or ply:OnGround()
	s.pace = math.Clamp(vel:Length2D() / 220, 0, 1) * (ground and 1 or 0)
	-- whichever came last is the one you see
	s.act, s.at, s.kind, s.right = nil, nil, wep.jabKind, wep.jabRight
	if wep.jabAt then s.act, s.at = "punch", wep.jabAt end
	if wep.upAt and wep.upAt > (s.at or 0) then s.act, s.at = "hook", wep.upAt end
	if wep.pushAt and wep.pushAt > (s.at or 0) then s.act, s.at = "push", wep.pushAt end
	pWep, pPly = wep, ply
	s.probe, s.onLand = Probe, OnLand
	-- they drop as you land and float as you fall
	local vz = ground and 0 or vel.z
	s.fall = math.Clamp((st.vz or 0) < -120 and ground and -st.vz * 0.05 or -vz * 0.012, -5, 14)
	st.vz = Lerp(math.min(s.dt * (ground and 9 or 40), 1), st.vz or 0, vz)
	F.Eval(st, s)
	-- they trail a little when you look round
	local sx, sz = 0, 0
	if wep:IsLocal() and angle_difference then
		sx, sz = math.Clamp(angle_difference.y * 0.5, -1.2, 1.2), math.Clamp(angle_difference.p * 0.4, -0.9, 0.9)
	end
	st.sx, st.sz = LerpFT(0.2, st.sx or 0, sx), LerpFT(0.2, st.sz or 0, sz)
	st.seen = now
end

-- the same hands on a ragdoll: its arms are its own, so they are bent to where the fist
-- is, never further than they reach. w: how much of it, for coming and going
function F.PutOn(ent, st, side, eye, ang, w)
	local fist = Reference("fist")
	if not fist then return end
	local pose = side == "R" and st.R or st.L
	local open, hard = math.max(st.open, side == "R" and st.openR or st.openL), side == "R" and st.squeezeR or st.squeezeL
	local s = side == "R" and 1 or -1
	local pre = B .. side
	local arm, hand = ent:LookupBone(pre .. "_UpperArm"), ent:LookupBone(pre .. "_Hand")
	local am, hm = arm and ent:GetBoneMatrix(arm), hand and ent:GetBoneMatrix(hand)
	if not am or not hm then return end
	local f, r, u = ang:Forward(), ang:Right() * s, ang:Up()
	local shoulder = am:GetTranslation()
	local to = eye + f * pose[1] + r * pose[2] + u * pose[3]
	local pole = eye + f * pose[10] + r * pose[11] + u * pose[12]
	local was = hm:GetTranslation()
	hg.ReachLimb(ent, pre .. "_UpperArm", pre .. "_Forearm", pre .. "_Hand", LerpVector(w, was, to), pole - shoulder, 0.985)
	hm = ent:GetBoneMatrix(hand)
	if not hm then return end
	local pos = hm:GetTranslation()
	local point = (f * pose[4] + r * pose[5] + u * pose[6]):GetNormalized()
	point = Straight(ent, side, shoulder, pos, pole, point, open * 50)
	local ref = fist[side]
	local _, handAng = LocalToWorld(vector_origin, ref.turn, vector_origin, point:AngleEx(f * pose[7] + r * pose[8] + u * pose[9]))
	if w < 0.999 then
		local a, b, q = Quaternion(), Quaternion(), nil
		a:SetAngle(hm:GetAngles()) b:SetAngle(handAng)
		q = a:SLerp(b, w)
		handAng = q:Angle()
	end
	hm:SetAngles(handAng)
	ent:SetBoneMatrix(hand, hm)
	local flat = open > 0.01 and Reference("open") or nil
	flat = flat and flat[side].bones
	for name, v in pairs(ref.bones) do
		local b = ent:LookupBone(name)
		local m = b and ent:GetBoneMatrix(b)
		if m then
			local lp, la = v[1], v[2]
			local soft = hard < 0.99 and ref.loose[name]
			if soft then lp, la = LerpVector(hard, soft[1], lp), LerpAngle(hard, soft[2], la) end
			local o = flat and flat[name]
			if o then lp, la = LerpVector(open, lp, o[1]), LerpAngle(open, la, o[2]) end
			local p, a = LocalToWorld(lp, la, pos, handAng)
			m:SetTranslation(p)
			m:SetAngles(w < 0.999 and LerpAngle(w, m:GetAngles(), a) or a)
			ent:SetBoneMatrix(b, m)
		end
	end
end

-- the back goes with it, whichever way up they are: turned about its own length
function F.TwistOn(ent, st, eye, ang, w)
	local T = hg.PoseTools
	if not T then return end
	if st.bodyFrame ~= FrameNumber() then
		st.bodyFrame = FrameNumber()
		local dt = math.Clamp(FrameTime(), 0, 0.05)
		Spring(st, "bTurn", st.twist or 0, dt, 620, 36)
		Spring(st, "bLean", st.lean or 0, dt, 560, 36)
	end
	local turn, lean = math.Clamp(st.bTurn, -4.4, 4.4) * w, math.Clamp(st.bLean, -15, 24) * w
	if math.abs(turn) < 0.03 and math.abs(lean) < 0.4 then return end
	local right = ang:Right()
	for _, part in ipairs({ "Spine1", "Spine2" }) do
		local b = ent:LookupBone(B .. part)
		local m = b and ent:GetBoneMatrix(b)
		if m then
			local at = m:GetTranslation()
			T.TurnBone(ent, B .. part, at, m:GetAngles():Forward(), turn * 6.5, 0, vector_origin)
			T.TurnBone(ent, B .. part, at, right, -lean * 0.3, 0, vector_origin)
		end
	end
	local b = ent:LookupBone(B .. "Neck1")
	local m = b and ent:GetBoneMatrix(b)
	if m then T.TurnBone(ent, B .. "Neck1", m:GetTranslation(), m:GetAngles():Forward(), -turn * 11, 0, vector_origin) end
end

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

	F.Step(wep, ply, st, OwnEyes(wep))

	Body(wep, ply, st)
	eye = eye + ang:Right() * st.sx + ang:Up() * st.sz
	if wep.rhandik then PutHand(wep, ply, "R", st.R, math.max(st.open, st.openR), st.squeezeR, st.firmR, st.longR, eye, ang) end
	if wep.lhandik then PutHand(wep, ply, "L", st.L, math.max(st.open, st.openL), st.squeezeL, st.firmL, st.longL, eye, ang) end
end