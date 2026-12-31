-- How a seizure moves the body. sv_organism.lua decides when one starts and ends,
-- this picks what it looks like from the part of the brain that is hurt:
--
--   frontal    hyper    pedalling legs, thrashing arms, in bursts
--              fencing  one arm stretched out, head turned to it, the other bent up
--              march    jerking starts in one hand and climbs: forearm, shoulder,
--                       face, then the leg of that side
--   temporal   absent   far away: one hand picks at the clothes, the other arm twists
--   parietal   writhe   slow twisting of one side with jerks in between
--   occipital  turn     head and shoulders pulled round to one side
--   any        dog      a sleeping dog's legs
--   any        jolts    single jolts through the whole body (cold, fever, light injuries)
--   any        atonic   all the strength is gone at once, comes back halfway, is gone again
--   no air     hypoxic  slowly bent back like a bow, let go, single jerks here and there
--   a blow     concussive  stiff for a moment, then short jerks that die away by themselves
--   any        convulse the whole body shakes at once and does not stop: drumming, arching,
--                       folded up or thrown from side to side, one after the other
--
-- The deeper the damage the likelier it spreads to the whole body: a few seconds
-- with everything stiff (first bent, then stretched, shaking faster than the eye
-- can follow), then jerks of all limbs together that get wider and slower until
-- they stop. Afterwards the body lies limp and breathes hard.
--
-- hg_seizure_test <kind> [player] [seconds]    admins, no damage done

hg = hg or {}
local M = hg.Motor
if not M then return end
local PROG, PRIO, INIT, T = M.Programs, M.Prio, M.Init, M.Tools
local Set, Both, Tone, Other, Fist, Drift, Settle, Jerk, Smooth = T.Set, T.Both, T.Tone, T.Other, T.Fist, T.Drift, T.Settle, T.Jerk, T.Smooth
local rand, random, sin, cos, clamp = math.Rand, math.random, math.sin, math.cos, math.Clamp
local TAU = math.pi * 2

local FOCAL = {}

-- frontal -------------------------------------------------------------------
function FOCAL.hyper(m, t, now, dt, w, add)
	if not m.burst or now > m.burst then
		m.calm = m.burst and now + rand(0.5, 1.3) or now
		m.burst = m.calm + rand(3.5, 7.5)
		m.speed = rand(1.3, 2.1)
		m.style = random(3)
	end
	local go = Smooth((now - m.calm) / 0.5) * Smooth((m.burst - now) / 0.6)
	m.phase = (m.phase or 0) + dt * m.speed * (1 + 0.18 * sin(now * 1.7 + m.seed)) * (0.25 + 0.75 * go)
	m.rate = 13
	Tone(w, 0.2 + 0.42 * go)
	w.sf, w.st, w.sl = 8 + 10 * sin(m.phase * TAU * 0.5) * go, 16 * sin(m.phase * TAU * 0.5 + 1) * go, 7 * Drift(m, now, 1.3, 1) * go
	w.hf, w.ht = -6 + 10 * sin(m.phase * TAU * 0.5 + 2) * go, 34 * sin(m.phase * TAU * 0.33) * go
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local a = (m.phase + (m.style == 3 and 0 or (i - 1) * 0.5)) * TAU
		w["h" .. side], w["b" .. side], w["t" .. side] = 46 + 34 * go * sin(a), 72 + 42 * go * sin(a + 0.8), 15 + 14 * cos(a)
		w["q" .. side] = 8 + 7 * go * Drift(m, now, 2, i)
		local b = (m.phase * 0.83 + i * 0.47) * TAU
		if m.style == 1 then -- fighting something off
			w["a" .. side], w["e" .. side] = 62 + 34 * go * sin(b), 74 + 46 * go * cos(b)
		elseif m.style == 2 then -- grabbing and letting go
			w["a" .. side], w["e" .. side] = 34 + 20 * go * sin(b), 58 + 30 * go * sin(b + 1.4)
		else -- rocking
			w["a" .. side], w["e" .. side] = 26 + 14 * go * sin(a), 88 + 18 * go * sin(a + 0.5)
		end
		w["o" .. side], w["r" .. side], w["w" .. side] = 24 + 16 * go * Drift(m, now, 2.4, i + 3), 10 * Drift(m, now, 1.9, i), 15
	end
	Fist(m, true)
	Settle(m, dt, 5)
end

function FOCAL.fencing(m, t, now, dt, w, add)
	local s, o = m.side, Other(m.side)
	local sign = s == "L" and 1 or -1
	local cycle = 11
	local x = t % cycle
	local on = Smooth(x / 0.8) * Smooth((cycle - 1.4 - x) / 1.6)
	m.rate = 4.5
	Set(w, s, { a = 78 * on + 10, o = 48 * on + 10, r = 0, e = 34 - 30 * on, p = 45 * on, w = 26 * on, h = 8, b = 5, t = 42 * on, q = 5 })
	Set(w, o, { a = 62 * on + 10, o = 30 * on + 8, r = 30 * on, e = 40 + 82 * on, p = 0, w = 40 * on, h = 14 + 30 * on, b = 22 + 40 * on, t = 20, q = 8 })
	w.sf, w.st, w.sl = -8 * on, sign * 12 * on, sign * 6 * on
	w.ht, w.hf, w.hl = sign * 58 * on, -8 * on, sign * 8 * on
	Tone(w, 0.1 + 0.55 * on)
	local b = 1.8 * on
	add["e" .. s], add["a" .. s], add["e" .. o], add["b" .. s], add.ht = b * sin(now * 53), b * 0.8 * sin(now * 47), b * sin(now * 49), b * sin(now * 55), b * sin(now * 45)
	-- breaks up into jerks of the stretched side
	local late = Smooth((x - 6) / 1.5) * on
	m.phase = (m.phase or 0) + dt * Lerp(late, 5, 2.4)
	local j = 15 * late * Jerk(m.phase)
	add["e" .. s], add["w" .. s], add["b" .. s] = (add["e" .. s] or 0) + j, j, (add["b" .. s] or 0) + j * 0.8
	Fist(m, on > 0.3)
	Settle(m, dt, 5)
end

function FOCAL.march(m, t, now, dt, w, add)
	local s = m.side
	local sign = s == "L" and 1 or -1
	local round = m.len or 30
	local x = (t % round) / round * 30
	local fade = Smooth((30 - x) / 3)
	local function reach(at) return Smooth((x - at) / 3) * fade end
	local hand, fore, arm, face, leg = Smooth(x / 1.2) * fade, reach(3), reach(7), reach(10.5), reach(15)
	m.phase = (m.phase or 0) + dt * Lerp(clamp(x / 30, 0, 1), 3.2, 1.7)
	m.rate = 6
	Set(w, s, { a = 18 + 18 * arm, o = 12 + 16 * arm, r = 14, e = 36 + 34 * fore, w = 20 + 12 * hand, p = 30, h = 14 + 10 * leg, b = 20 + 16 * leg, t = 25 })
	w["kA" .. s] = 0.12 + 0.2 * hand + 0.22 * fore + 0.1 * arm
	w["kL" .. s] = 0.05 + 0.5 * leg
	w.kH, w.kT = 0.1 + 0.4 * face, 0.1 + 0.25 * arm
	w.ht = sign * 32 * face
	local j = Jerk(m.phase)
	add["w" .. s] = 30 * hand * j
	add["e" .. s] = 24 * fore * Jerk(m.phase - 0.05)
	add["a" .. s], add["o" .. s] = 13 * arm * Jerk(m.phase - 0.09), 8 * arm * Jerk(m.phase - 0.09)
	add.ht, add.hl = sign * 10 * face * Jerk(m.phase - 0.1), sign * 7 * face * j
	add.sl = sign * 4 * arm * j
	add["h" .. s], add["b" .. s], add["t" .. s] = 13 * leg * Jerk(m.phase - 0.14), 22 * leg * Jerk(m.phase - 0.16), 18 * leg * Jerk(m.phase - 0.2)
	Fist(m, true)
	Settle(m, dt, 4)
end

-- temporal --------------------------------------------------------------------
function FOCAL.absent(m, t, now, dt, w, add)
	local s, o = m.side, Other(m.side)
	local sign = s == "L" and 1 or -1
	if not m.fumble or now > m.fumble then
		m.fumble = now + rand(1.6, 4)
		m.what, m.speed = random(3), rand(1.2, 2.2)
	end
	m.phase = (m.phase or 0) + dt * m.speed
	m.rate = 2.6
	local p = m.phase * TAU
	-- the hand that fumbles
	local go = { a = 34, o = 6, r = 46, e = 102, w = 24, p = 20 }
	if m.what == 1 then -- picking at the shirt
		go.e, go.w = 104 + 9 * sin(p), 30 + 24 * sin(p * 2)
	elseif m.what == 2 then -- rubbing the leg
		go.a, go.e, go.r = 24 + 13 * sin(p), 34 - 10 * sin(p), 14
	else -- patting around
		go.a, go.e, go.w = 40 + 8 * sin(p * 1.5), 82 + 17 * sin(p * 1.5 + 0.6), 14
	end
	Set(w, o, go)
	w["kA" .. o] = 0.4
	-- the other one is slowly wrung
	local slow = Smooth(t / 5)
	Set(w, s, { a = 28 * slow + 10, o = 26 * slow, r = -22 * slow + 18 * Drift(m, now, 0.5, 3), e = 82 * slow + 14 * Drift(m, now, 0.7, 4), w = 52 * slow, p = 72 * slow })
	w["kA" .. s] = 0.42 * slow
	w.ht, w.hf = -sign * 20 * slow + 8 * Drift(m, now, 0.4, 1), 4 + 5 * Drift(m, now, 0.6, 2)
	w.sf, w.st = 6, 5 * Drift(m, now, 0.35, 5)
	w.kT, w.kH = 0.22, 0.3
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		w["h" .. side], w["b" .. side] = 18 + 7 * Drift(m, now, 0.8, i * 2), 30 + 14 * Drift(m, now, 0.8, i * 2 + 1)
		w["kL" .. side] = 0.22
	end
	add.hf = 2.5 * math.max(sin(now * 7.5), 0) -- chewing
	Fist(m, false)
	Settle(m, dt, 3)
end

-- parietal --------------------------------------------------------------------
function FOCAL.writhe(m, t, now, dt, w, add)
	local s = m.side
	local sign = s == "L" and 1 or -1
	m.rate = 2.4
	local go = Smooth(t / 2)
	Set(w, s, {
		a = 40 + 34 * Drift(m, now, 0.9, 1), o = 26 + 20 * Drift(m, now, 0.75, 2), r = 34 * Drift(m, now, 1.05, 3), e = 66 + 42 * Drift(m, now, 1.15, 4),
		w = 46 * Drift(m, now, 1.6, 5), p = 40 + 50 * Drift(m, now, 1.2, 6),
		h = 26 + 18 * Drift(m, now, 0.8, 7), b = 42 + 28 * Drift(m, now, 0.95, 8), t = 20 + 22 * Drift(m, now, 1.4, 9), q = 10,
	})
	w["kA" .. s], w["kL" .. s] = 0.48 * go, 0.42 * go
	-- the good hand goes to the arm that feels wrong
	Set(w, Other(s), { a = 40, o = 0, r = 66, e = 78 + 8 * sin(now * 3.1), w = 25, p = 10 })
	w["kA" .. Other(s)] = 0.36 * Smooth((t - 1.5) / 2)
	w.sl, w.st, w.sf = sign * (6 + 6 * Drift(m, now, 0.7, 11)), sign * 12 * Drift(m, now, 0.6, 12), 6
	w.ht, w.hl = sign * (14 + 16 * Drift(m, now, 0.55, 13)), sign * 8
	w.kT, w.kH = 0.36 * go, 0.34 * go
	if now >= (m.nextJerk or 0) then m.nextJerk, m.jerkAt, m.jerkPow = now + rand(0.5, 2), now, rand(0.4, 1) end
	local x = (now - m.jerkAt) / 0.36
	if x < 1 then
		local j = Jerk(x) * m.jerkPow
		add["e" .. s], add["w" .. s], add["b" .. s], add.sl = 26 * j, 22 * j, 18 * j, sign * 5 * j
	end
	Fist(m, false)
	Settle(m, dt, 4)
end

-- occipital -------------------------------------------------------------------
function FOCAL.turn(m, t, now, dt, w, add)
	local s = m.side
	local sign = s == "L" and 1 or -1
	local pull = 0.6 * Smooth(t / 3) + 0.4 * (0.5 + 0.5 * sin(t * 0.5 - 1))
	m.phase = (m.phase or 0) + dt * 2.6
	m.rate = 2.2
	w.ht, w.hl, w.hf = sign * 66 * pull, sign * 10 * pull, -8 * pull
	w.st, w.sl, w.sf = sign * 24 * pull, sign * 5 * pull, -3
	w.kH, w.kT = 0.2 + 0.42 * pull, 0.15 + 0.35 * pull
	local late = Smooth((t - 5) / 4) * pull
	Set(w, s, { a = 18 + 44 * late, o = 14 + 30 * late, e = 26 + 26 * late, w = 26, p = 40, h = 10, b = 14 })
	Set(w, Other(s), { a = 16, o = 8, e = 30 + 30 * late, r = 20, w = 20, h = 18, b = 30 })
	w["kA" .. s], w["kA" .. Other(s)] = 0.1 + 0.4 * late, 0.1 + 0.2 * late
	w.kLR, w.kLL = 0.12 + 0.2 * late, 0.12 + 0.2 * late
	add.ht = -sign * 11 * Jerk(m.phase) * pull -- slips back and is pulled round again
	add["e" .. s] = 9 * late * Jerk(m.phase - 0.1)
	Fist(m, late > 0.5)
	Settle(m, dt, 4)
end

-- anywhere ----------------------------------------------------------------------
FOCAL.dog = PROG.dog

function FOCAL.jolts(m, t, now, dt, w, add)
	Both(w, { a = 22, o = 14, r = 16, e = 46, w = 22, p = 30, h = 14, b = 24, t = 20 })
	w.sf = 8
	Tone(w, 0.16)
	if now >= (m.nextJerk or 0) then
		m.jerkAt, m.jerkPow = now, rand(0.45, 1)
		-- they come in pairs and threes
		m.nextJerk = now + (random(3) == 1 and rand(0.9, 2.4) or rand(0.28, 0.6))
	end
	local x = (now - m.jerkAt) / 0.32
	if x < 1 then
		local j = Jerk(x) * m.jerkPow
		w.kAR, w.kAL, w.kT, w.kH, w.kLR, w.kLL = 0.6, 0.6, 0.5, 0.4, 0.45, 0.45
		add.aR, add.aL, add.oR, add.oL, add.eR, add.eL = 26 * j, 22 * j, 16 * j, 18 * j, 32 * j, 28 * j
		add.sf, add.hf = 13 * j, 12 * j
		add.hR, add.hL, add.bR, add.bL = 13 * j, 9 * j, 17 * j, 13 * j
	end
	m.rate = 8
	Fist(m, true)
	Settle(m, dt, 4)
end

-- the strength goes out of them, all of it, head first; they gather themselves and it goes again
function FOCAL.atonic(m, t, now, dt, w, add)
	if not m.dropEnd or now > m.dropEnd then
		m.dropAt = m.dropEnd and now + rand(0.7, 1.8) or now
		m.dropEnd = m.dropAt + rand(2.4, 5)
		m.lift = rand(0.5, 1)
	end
	-- up: slowly, with effort. Down: at once
	local up = now < m.dropAt and Smooth(1 - (m.dropAt - now) / 1.8) * m.lift or m.lift * clamp(1 - (now - m.dropAt) / 0.12, 0, 1)
	m.rate = up > 0.05 and 4 or 14
	Both(w, { a = 14 + 18 * up, o = 14, r = 10, e = 24 + 34 * up, w = 8, p = 20, h = 8 + 14 * up, b = 14 + 20 * up, t = 10 })
	w.sf, w.hf, w.ht = 6 + 8 * up, 24 - 34 * up, 14 * Drift(m, now, 0.6, 5)
	Tone(w, 0.02 + 0.3 * up)
	local shake = 3 * up
	add["e" .. m.side], add.hf = shake * sin(now * 31), shake * 0.7 * sin(now * 27)
	Fist(m, false)
	Settle(m, dt, 4)
end

-- the brain runs out of air: the body draws itself out long and bends back, holds, sinks together
-- again, and in between one limb or another jerks on its own
function FOCAL.hypoxic(m, t, now, dt, w, add)
	local x = (t + m.seed) % 9
	local on = Smooth(x / 1.6) * Smooth((5.2 - x) / 1.5)
	m.rate = 4
	Both(w, { a = 12 + 8 * on, o = 15 + 5 * on, r = 26 * on, e = 34 - 26 * on, w = 12 + 38 * on, p = 30 + 45 * on, h = 10 - 14 * on, b = 20 - 14 * on, t = 16 + 30 * on, q = 6 })
	w.sf, w.hf = 5 - 25 * on, 8 - 34 * on
	Tone(w, 0.06 + 0.52 * on)
	local s = 1.4 * on
	add.eR, add.eL, add.sf = s * sin(now * 47), s * sin(now * 51), s * 0.6 * sin(now * 43)
	if now >= (m.nextJerk or 0) then
		m.jerkAt, m.nextJerk = now, now + rand(0.35, 1.3)
		m.which, m.jerkPow = ({ "aR", "aL", "hR", "hL", "eR", "eL", "hf" })[random(7)], rand(0.4, 1)
	end
	local j = (now - m.jerkAt) / 0.26
	if j < 1 then
		add[m.which] = (add[m.which] or 0) + 26 * m.jerkPow * Jerk(j)
		w.kAR, w.kAL, w.kLR, w.kLL = math.max(w.kAR or 0, 0.4), math.max(w.kAL or 0, 0.4), math.max(w.kLR or 0, 0.35), math.max(w.kLL or 0, 0.35)
	end
	Fist(m, on > 0.4)
	Settle(m, dt, 4)
end

-- knocked: stiff at once, one arm up and one out, then jerks that get weaker until nothing is left
function FOCAL.concussive(m, t, now, dt, w, add)
	local s, o = m.side, Other(m.side)
	local sign = s == "L" and 1 or -1
	local stiff = Smooth(t / 0.15) * Smooth((3 - t) / 1.2)
	local jerks = Smooth((t - 1.8) / 0.8) * clamp(1 - (t - 2.6) / 13, 0, 1)
	m.rate = 9
	Set(w, s, { a = 24 + 56 * stiff, o = 18 + 22 * stiff, r = 6, e = 36 - 26 * stiff, p = 40 * stiff, w = 24, h = 8, b = 14, t = 14 + 34 * stiff, q = 5 })
	Set(w, o, { a = 24 + 44 * stiff, o = 18, r = 24 * stiff, e = 40 + 72 * stiff, p = 10, w = 34, h = 10, b = 18, t = 14 + 30 * stiff, q = 5 })
	w.sf, w.hf, w.ht = -6 * stiff, -12 * stiff, sign * 26 * stiff
	Tone(w, 0.05 + 0.6 * stiff + 0.25 * jerks)
	m.phase = (m.phase or 0) + dt * Lerp(jerks, 1.6, 4.2)
	local j = 20 * jerks * Jerk(m.phase)
	add.eR, add.eL, add.aR, add.aL = j, j * 0.85, j * 0.5, j * 0.6
	add.bR, add.bL, add.sf, add.hf = j * 0.7, j * 0.6, j * 0.3, j * 0.4
	Fist(m, stiff + jerks > 0.3)
	Settle(m, dt, 5)
end

-- the names doctors have for them
local NAMES = { focal = "march", myoclonic = "jolts", hypermotor = "hyper", absence = "absent", tonic = "fencing", twitch = "jolts", twitching = "jolts" }

-- everything at once, right from the start ----------------------------------------
-- Four ways of it that go over into each other. What stays the same in all of them is
-- what a body really does there: the fists shut with the thumbs in, wrists bent, elbows
-- and knees jerking together with the back, feet pointed, one side a little stronger, and
-- a fine shiver on top of every jerk that no muscle can hold back.
local CONVULSE = {
	-- flat on the back or belly: heels and fists hammer on the floor
	drum = { secs = { 3, 5.5 }, beat = { 4.4, 5.6 },
		pose = { a = 22, o = 26, r = 18, e = 44, w = 48, p = 60, h = 12, b = 26, t = 40, q = 9 }, sf = -4, hf = -10,
		jerk = { a = 13, e = 30, w = 22, h = 19, b = 34, t = 12, sf = 6, hf = 9 }, across = 0.5 },
	-- the back bends like a bow, only heels and head touch the floor, the arms are locked out
	arch = { secs = { 2.2, 4 }, beat = { 6, 7.5 },
		pose = { a = 16, o = 14, r = 40, e = 14, w = 58, p = 85, h = -9, b = 8, t = 52, q = 4 }, sf = -27, hf = -30,
		jerk = { a = 9, e = 13, w = 14, h = 8, b = 13, t = 9, sf = 9, hf = 7 }, across = 0 },
	-- pulled together: fists under the chin, knees up, all of it shaking
	fold = { secs = { 2.2, 4.2 }, beat = { 4.8, 6 },
		pose = { a = 58, o = 24, r = 34, e = 118, w = 62, p = 40, h = 58, b = 84, t = 22, q = 7 }, sf = 22, hf = 16,
		jerk = { a = 14, e = 17, w = 18, h = 20, b = 24, t = 14, sf = 10, hf = 11 }, across = 0.12 },
	-- thrown from one side to the other, arms and legs flying after
	thrash = { secs = { 2.6, 4.6 }, beat = { 3, 4 },
		pose = { a = 44, o = 36, r = 10, e = 62, w = 40, p = 45, h = 26, b = 46, t = 30, q = 14 }, sf = 2, hf = -4,
		jerk = { a = 27, e = 38, w = 24, h = 27, b = 38, t = 18, sf = 9, hf = 12 }, across = 0.5, roll = 26 },
}
local CONVULSE_LIST = { "drum", "arch", "fold", "thrash", "drum", "thrash" }

function FOCAL.convulse(m, t, now, dt, w, add)
	if not m.cv or now > m.cvEnd then
		local name
		repeat name = CONVULSE_LIST[random(#CONVULSE_LIST)] until name ~= m.cvName
		m.cvOld, m.cvAt, m.cvName, m.cv = m.cv, now, name, CONVULSE[name]
		m.cvEnd = now + rand(unpack(m.cv.secs))
		m.cvBeat = rand(unpack(m.cv.beat))
		m.cvRoll = random(2) == 1 and 1 or -1
		m.lean = m.lean or rand(0.12, 0.3) * (random(2) == 1 and 1 or -1)
	end
	local C, O = m.cv, m.cvOld or m.cv
	local k = Smooth((now - m.cvAt) / 0.7)
	local len = m.dur or 25
	-- it tires towards the end: slower, with gaps, but as wide as before
	local tired = Smooth((t / len - 0.72) / 0.28)
	local start = Smooth(t / 0.6)
	m.phase = (m.phase or 0) + dt * Lerp(tired, m.cvBeat, 1.6) * (1 + 0.24 * Drift(m, now, 1.9, 41))
	m.rate = 13
	for key, v in pairs(C.pose) do
		local base = Lerp(k, O.pose[key], v)
		w[key .. "R"], w[key .. "L"] = base * (1 + m.lean * 0.4), base * (1 - m.lean * 0.4)
	end
	w.sf, w.hf = Lerp(k, O.sf, C.sf), Lerp(k, O.hf, C.hf)

	-- every beat has a strength of its own, now and then one goes right through them
	local n = math.floor(m.phase)
	if m.beat ~= n then
		m.beat, m.beatPow = n, random(6) == 1 and rand(1.3, 1.6) or rand(0.65, 1.15)
	end
	local amp = m.beatPow * start
	local p = m.phase % 1
	local roll = Lerp(k, O.roll or 0, C.roll or 0)
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		-- drumming goes left and right in turn, the rest pulls together
		local at = (p + (i == 2 and C.across or 0)) % 1
		local s = amp * (1 + (i == 1 and m.lean or -m.lean))
		local arm, leg = Jerk(at) * s, Jerk((at + 0.93) % 1) * s
		local hand = Jerk((at + 0.88) % 1) * s
		local seed = i * 17
		-- too fast to see as single movements
		local fine = 2.6 + 1.6 * Drift(m, now, 1.1, seed)
		local J, j = C.jerk, O.jerk
		add["a" .. side] = Lerp(k, j.a, J.a) * arm + fine * 0.7 * sin(now * 58 + seed)
		add["e" .. side] = Lerp(k, j.e, J.e) * arm + fine * sin(now * 63 + seed)
		add["w" .. side] = Lerp(k, j.w, J.w) * hand + fine * 1.8 * sin(now * 71 + seed)
		add["o" .. side] = 7 * arm
		add["h" .. side] = Lerp(k, j.h, J.h) * leg + fine * 0.6 * sin(now * 55 + seed)
		add["b" .. side] = Lerp(k, j.b, J.b) * leg + fine * sin(now * 60 + seed)
		add["t" .. side] = -Lerp(k, j.t, J.t) * Jerk((at + 0.86) % 1) * s + fine * sin(now * 67 + seed)
	end
	local body = Jerk(p) * amp
	add.sf, add.hf = Lerp(k, O.jerk.sf, C.jerk.sf) * body + 1.3 * sin(now * 49), Lerp(k, O.jerk.hf, C.jerk.hf) * Jerk((p + 0.9) % 1) * amp + 1.8 * sin(now * 57)
	add.sl = m.lean * 14 * body
	add.ht = (m.side == "L" and 1 or -1) * (9 * body + 5 * sin(now * 5.3)) + 1.6 * sin(now * 52)
	if roll > 0 then
		local r = sin(m.phase * TAU * 0.25) * m.cvRoll
		w.st, w.sl, w.ht = roll * r, roll * 0.35 * r, roll * 1.3 * sin(m.phase * TAU * 0.25 - 0.7) * m.cvRoll
	end
	-- limp for a breath between the last ones
	Tone(w, Lerp(tired, 0.7, 0.2 + 0.55 * math.max(Jerk(p), 0)) * (0.35 + 0.65 * start))
	Fist(m, true)
	Settle(m, dt, 5)
end

-- the whole body ------------------------------------------------------------------
local function General(m, t, now, dt, w, add, len)
	-- one side always has it worse, by how much shifts as it goes on
	m.lean = m.lean or rand(0.14, 0.34) * (random(2) == 1 and 1 or -1)
	local lean = m.lean + 0.12 * Drift(m, now, 0.45, 31)
	-- (filmed ones: stiff for ten to twenty seconds, about a quarter of the whole, then the jerks)
	m.stiff = m.stiff or clamp(rand(0.2, 0.3) * len, 7, 19)
	m.bent = m.bent or m.stiff * rand(0.18, 0.28)
	local BEND, STIFF = m.bent, m.stiff
	if t < STIFF then
		-- tonic: bent for a breath, then stretched out as far as it goes
		local bend = 1 - Smooth((t - BEND) / 1.4)
		local ends = Smooth((STIFF - t) / 1.5)
		m.rate = 5
		local st = 1 - bend
		Both(w, {
			a = 62 * bend + 30 * st, o = 48 * bend + 8 * st, r = 12 * bend + 34 * st, e = 96 * bend + 26 * st, w = 44, p = 60 * st,
			h = 42 * bend - 4 * st, b = 62 * bend + 3 * st, t = 12 * bend + 46 * st, q = 9 * bend + 1,
		})
		w.eL, w.aL = w.eL + 14, w.aL + 7
		w.sf, w.hf = 22 * bend - 18 * st, 14 * bend - 24 * st
		w.ht = (m.side == "L" and 1 or -1) * 16
		Tone(w, 0.78)
		-- the shaking starts too fine to see and grows into the jerks
		local grow = Smooth((t - 4) / (STIFF - 4))
		m.phase = (m.phase or 0) + dt * Lerp(grow, 9, 5)
		local a = Lerp(grow, 1.4, 7) * Jerk(m.phase)
		local aR, aL = a * (1 + lean), a * (1 - lean)
		add.eR, add.eL, add.aR, add.aL = aR, aL * 1.1, aR * 0.5, aL * 0.5
		add.bR, add.bL, add.sf, add.hf = aR, aL, a * 0.4, a * 0.6
		w.st = lean * 26 * st -- pulled round towards the stronger side
		w.kAR, w.kAL = 0.78 - 0.1 * (1 - ends), 0.78 - 0.1 * (1 - ends)
		Fist(m, true)
		Settle(m, dt, 5)
		return
	end

	-- clonic: everything pulls together, rests, pulls again
	local x = clamp((t - STIFF) / math.max(len - STIFF, 1), 0, 1)
	-- slower and slower, never like a clock: it stumbles, and leaves gaps near the end
	if (m.gap or 0) < now then m.phase = (m.phase or 0) + dt * Lerp(x ^ 0.7, 4.6, 0.75) * (1 + 0.22 * Drift(m, now, 1.3, 32)) end
	m.rate = 6
	local p = m.phase % 1
	local amp = Lerp(Smooth(x / 0.35), 0.35, 1) * (1 - 0.55 * Smooth((x - 0.8) / 0.2))
	-- no two jerks are the same size
	local n = math.floor(m.phase)
	if m.beat ~= n then
		m.beat, m.beatPow, m.beatSide = n, rand(0.62, 1.15), lean + rand(-0.16, 0.16)
		if x > 0.6 and random() < 0.3 then m.gap = now + rand(0.3, 1.1) * x end
	end
	amp = amp * m.beatPow
	local pull = Jerk(p)
	Both(w, { a = 24, o = 16, r = 26, e = 52, w = 36, p = 45, h = 14, b = 20, t = 36, q = 5 })
	w.sf, w.hf = -3, -10
	-- limp between the jerks once they slow down
	local rest = Lerp(Smooth(x / 0.6), 0.5, 0.14)
	Tone(w, rest + (0.72 - rest) * math.max(pull, p < 0.3 and 0.8 or 0))
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		-- the weaker side comes a moment after the other
		local j = Jerk(p - ((lean > 0) == (i == 1) and 0 or 0.03 + 0.05 * x)) * amp * (1 + (i == 1 and m.beatSide or -m.beatSide))
		add["e" .. side], add["a" .. side], add["w" .. side], add["o" .. side] = 42 * j, 17 * j, 18 * j, 6 * j
		add["h" .. side], add["b" .. side], add["t" .. side] = 17 * j, 30 * j, -16 * j
	end
	-- air is only had between two jerks, in short snorts
	local snort = math.max(sin((p - 0.45) / 0.55 * math.pi), 0) * (p > 0.45 and 1 or 0) * x
	add.sf, add.hf = 9 * pull * amp - 7 * snort, 15 * pull * amp - 4 * snort
	w.kT = math.max(w.kT, 0.26 * snort)
	add.ht = (m.side == "L" and 1 or -1) * 7 * pull * amp
	Fist(m, true)
	Settle(m, dt, 5)
end

-- hit in the head in the middle of it: the rhythm is gone. The arms and legs lock
-- out straight and turn in, shivering, give way all at once, lock again. Every
-- further blow leaves less of it.
function FOCAL.broken(m, t, now, dt, w, add)
	local z = m.data.info
	local left = z.left or 1
	if not m.lockEnd or now > m.lockEnd + m.give then
		m.lockAt = now
		m.lockEnd = now + rand(0.7, 2.2) * (0.5 + 0.5 * left)
		m.give = rand(0.25, 0.8) + (1 - left) * rand(0.4, 1.4)
		m.weak = random(2) == 1 and "R" or "L"
	end
	local on = Smooth((now - m.lockAt) / 0.22) * Smooth((m.lockEnd - now) / 0.16) * (0.35 + 0.65 * left)
	m.rate = 7
	Both(w, { a = 14, o = 10 + 8 * on, r = 20 + 34 * on, e = 34 - 24 * on, w = 46 * on, p = 70 * on, h = 8 - 10 * on, b = 16 - 13 * on, t = 20 + 28 * on, q = 3 })
	w.sf, w.hf = -16 * on, 6 - 28 * on
	w.ht = (m.side == "L" and 1 or -1) * 24 * on
	Tone(w, 0.05 + 0.68 * on)
	-- one arm drops out of it
	w["kA" .. m.weak] = w["kA" .. m.weak] * 0.45
	local b = 3.2 * on
	add.eR, add.eL, add.bR, add.bL = b * sin(now * 61), b * sin(now * 57), b * sin(now * 52), b * sin(now * 48)
	add.hf, add.sf = b * 0.8 * sin(now * 44), b * 0.5 * sin(now * 50)
	Fist(m, on > 0.3)
	Settle(m, dt, 5)
end

-- what the floor does to all of the above. A knee pulled up under someone who lies
-- on their face lifts the hips and left them folded over their own head; now the
-- legs work along the floor, the hips stay low and the body rolls off its face
-- onto its side, as it does with somebody who really jerks like that.
local SIDES = { "R", "L" }
local function Floor(m, t, now, dt, w, add)
	local P = m.parts
	local pel, chest = P.pelvis.phys, P.spine.phys
	local a = pel:GetAngles()
	local up, front = -a:Right(), a:Up()
	if now >= (m.floorAt or 0) then
		m.floorAt = now + 0.1
		local at = pel:GetPos()
		local tr = util.TraceLine({ start = at, endpos = at - Vector(0, 0, 70), filter = { m.rag, m.rag.ply }, mask = MASK_PLAYERSOLID })
		m.high = tr.Hit and at.z - tr.HitPos.z or nil
	end
	local high = m.high
	-- still falling, or held up by something: only the muscles
	if not high or high > 34 or math.abs(up.z) > 0.75 and high > 22 then m.lying = 0 return end
	m.lying = math.min((m.lying or 0) + dt * 2, 1)
	local prone = Smooth((-front.z - 0.05) / 0.6) * m.lying
	m.prone = (m.prone or 0) + (prone - (m.prone or 0)) * clamp(dt * 6, 0, 1)
	prone = m.prone

	if prone > 0.02 then
		for i = 1, 2 do
			local s = SIDES[i]
			w["h" .. s] = Lerp(prone, w["h" .. s], w["h" .. s] * 0.22)
			w["q" .. s] = w["q" .. s] * (1 - 0.7 * prone) -- legs spread wide are what keeps a body from rolling
			w["b" .. s] = Lerp(prone, w["b" .. s], math.min(w["b" .. s], 78))
			w["a" .. s] = Lerp(prone, w["a" .. s], w["a" .. s] * 0.45)
			w["o" .. s] = w["o" .. s] * (1 - 0.6 * prone)
			if add["h" .. s] then add["h" .. s] = add["h" .. s] * (1 - 0.75 * prone) end
			if add["a" .. s] then add["a" .. s] = add["a" .. s] * (1 - 0.5 * prone) end
		end
		w.sf = Lerp(prone, w.sf, math.min(w.sf, 0) - 5)
		w.hf = Lerp(prone, w.hf, math.min(w.hf, -4))
		-- off the face, over the side that is up already
		m.rollTo = m.rollTo or (a:Forward().z >= 0 and 1 or -1)
		if now >= (m.rollAt or 0) then
			m.rollAt = now + rand(1.2, 2.6)
			if m.rolledFrom and front.z < -0.8 then m.rollTo = -m.rollTo end -- something is in the way
			m.rolledFrom = true
		end
		local want = m.rollTo * 190 * prone
		local axis, mid = up, pel:GetPos()
		for _, part in pairs(P) do
			-- the body turns as one piece round its own length: every part gets
			-- the spin and the speed that goes with it
			local p = part.phys
			local short = want - axis:Dot(p:LocalToWorldVector(p:GetAngleVelocity()))
			local push = clamp(dt * 9, 0, 0.6)
			if short * m.rollTo > 0 then
				p:AddAngleVelocity(p:WorldToLocalVector(axis * (short * push)))
				local arm = p:GetPos() - mid
				local v = (axis * math.rad(want)):Cross(arm)
				p:AddVelocity(Vector(v.x, v.y, math.max(v.z, 0) + 6) * (push * 0.7))
			end
		end
	else
		m.rolledFrom, m.rollTo = nil, nil
	end

	-- hips that got up anyway come down, and the legs let go for a moment
	if high > 14 then
		local over = clamp((high - 14) / 12, 0, 1) * m.lying
		w.kLR, w.kLL = w.kLR * (1 - 0.7 * over), w.kLL * (1 - 0.7 * over)
		local v = pel:GetVelocity()
		local down = -46 * over
		if v.z > down then pel:SetVelocity(Vector(v.x, v.y, v.z + (down - v.z) * clamp(dt * 9, 0, 0.7))) end
	end

	-- every limb gets stronger and tires at its own pace, so nothing repeats
	w.kAR, w.kAL = w.kAR * (0.86 + 0.24 * Drift(m, now, 0.9, 21)), w.kAL * (0.86 + 0.24 * Drift(m, now, 0.8, 22))
	w.kLR, w.kLL = w.kLR * (0.86 + 0.24 * Drift(m, now, 0.7, 23)), w.kLL * (0.86 + 0.24 * Drift(m, now, 0.85, 24))
end

PRIO.seizure = 5
INIT.seizure = function(m)
	local z = m.data.info
	m.side, m.kind = z.side, z.kind
	m.off = CurTime() - z.start
	m.dur = z.len
	m.start = z.start -- a new ragdoll goes on where the old one was
	m.data.ease = m.off + 0.4
	m.ends = z.start + z.len + 0.5
end
PROG.seizure = function(m, t, now, dt, w, add)
	local z = m.data.info
	if (z.limpUntil or 0) > now then -- the blow itself: everything lets go
		m.rate = 9
		Tone(w, 0.02)
		m.phase, m.lockEnd = 0, nil
	elseif z.broken then
		FOCAL.broken(m, t, now, dt, w, add)
	elseif z.spread and t >= z.spread then
		if not m.spreading then m.spreading, m.phase, m.gain, m.top = true, 0, 12, 720 end
		General(m, t - z.spread, now, dt, w, add, z.len - z.spread)
	else
		(FOCAL[m.kind] or FOCAL.jolts)(m, t, now, dt, w, add)
	end
	Floor(m, t, now, dt, w, add)
end

-- after it: nothing left in the muscles, deep snoring breaths
PRIO.spent = 4
PROG.spent = function(m, t, now, dt, w, add)
	m.rate = 3
	local left = 1 - clamp(t / m.dur, 0, 1)
	Tone(w, 0.04)
	w.kT = 0.2
	-- gasping at first, then slower and deeper
	m.breath = (m.breath or 0) + dt * Lerp(clamp(t / m.dur, 0, 1), 4.6, 2)
	w.sf = 5 + 5.5 * sin(m.breath + 0.5 * sin(m.breath))
	w.hf = 3 * sin(m.breath - 0.6)
	w.kH = 0.1
	if now >= (m.nextJerk or 0) then m.nextJerk, m.jerkAt, m.jerkSide = now + rand(1.5, 4), now, random(2) == 1 and "R" or "L" end
	local x = (now - (m.jerkAt or 0)) / 0.35
	if x < 1 then
		w["kA" .. m.jerkSide] = 0.3
		add["w" .. m.jerkSide], add["e" .. m.jerkSide] = 22 * Jerk(x) * left, 12 * Jerk(x) * left
	end
	Fist(m, false)
end

-- beaten out of it: a few shallow breaths further and further apart, then nothing
PRIO.gone = 4
PROG.gone = function(m, t, now, dt, w, add)
	m.rate = 3
	Tone(w, 0.02)
	m.breath = (m.breath or 0) + dt * Lerp(clamp(t / m.dur, 0, 1), 0.55, 0.2)
	local p = m.breath % 1
	local gasp = p < 0.35 and sin(p / 0.35 * math.pi) or 0
	w.kT, w.kH = 0.2 * gasp, 0.12 * gasp
	w.sf, w.hf = 4 - 9 * gasp * (1 - t / m.dur), -8 * gasp * (1 - t / m.dur)
	Fist(m, false)
end

---------------------------------------------------------------------------
-- what it will look like
---------------------------------------------------------------------------
local LOBES = {
	brainFrontal = { "hyper", "fencing", "march", "hyper", "convulse" },
	brainTemporal = { "absent", "absent", "fencing", "convulse" },
	brainParietal = { "writhe", "march", "convulse" },
	brainOccipital = { "turn" },
}

local function Choose(org)
	local best, total = nil, 0
	local roll = {}
	for lobe in pairs(LOBES) do
		local d = org[lobe] or 0
		total = total + d
		if d > 0.01 then roll[#roll + 1] = { lobe, d } end
	end
	local at = rand(0, total)
	for _, v in ipairs(roll) do
		at = at - v[2]
		if at <= 0 then best = v[1] break end
	end
	local hurt = math.max(total, org.brain or 0)
	local kind
	if best then
		local kinds = LOBES[best]
		kind = kinds[random(#kinds)]
	end
	if not kind or random() < 0.16 then kind = ({ "dog", "jolts", "atonic" })[random(3)] end
	-- badly hurt: more often than not all of it at once
	-- (and most of the time anyway: stiff, then jerking, is what a seizure looks like)
	if random() < clamp(0.35 + hurt * 0.9, 0.35, 0.75) then kind = "convulse" end
	-- no air for long: that looks like nothing else. And a blow that did little damage is over quickly
	local air = org.o2 and org.o2[1]
	if air and air < 8 then kind = "hypoxic"
	elseif org.hgFencingAt and CurTime() - org.hgFencingAt < 4 and hurt < 0.2 then kind = "concussive" end
	return kind, hurt
end

-- called by sv_organism.lua when a seizure starts and on every think of one
function hg.SeizureBegin(org, len, kind, spread)
	local hurt
	local now = CurTime()
	kind = kind and NAMES[kind] or kind
	local whole = kind and not FOCAL[kind]
	if whole then kind = nil spread = true end
	if not kind then kind, hurt = Choose(org) end
	if spread == nil then spread = random() < (kind == "convulse" and 0.55 or 0.5 + 1.4 * (hurt or 0)) end
	-- a deep wound skips the warning
	local at = whole and 0 or spread and ((hurt or 0) > 0.45 and rand(1.5, 4) or math.min(rand(9, 18), len * 0.3)) or nil
	org.hgSeizure = { kind = kind, side = random(2) == 1 and "R" or "L", start = now, len = len, spread = at }
	return org.hgSeizure
end

function hg.SeizureThink(owner, org)
	local z = org.hgSeizure
	local rag = IsValid(owner) and owner.FakeRagdoll
	if not z or not IsValid(rag) or CurTime() >= z.start + z.len then return end
	-- once the whole body goes, the hands cannot keep hold of anything
	if z.spread and not z.let and CurTime() > z.start + z.spread + 0.5 then
		z.let = true
		local w = owner:GetActiveWeapon()
		if IsValid(w) and w:GetClass() ~= "weapon_hands_sh" and not w.NoDrop then owner:DropWeapon(w) owner:SelectWeapon("weapon_hands_sh") end
	end
	local m = M.Get(rag)
	if m and (m.name == "seizure" or m.prio > PRIO.seizure) then return end
	M.Start(rag, "seizure", { info = z })
end

function hg.SeizureEnd(owner, org)
	org.hgSeizure = nil
	-- it is over, and so is the body: slack, not stiffened into a pose straight after.
	-- Only clearly more damage to the brain brings one on again
	org.hgPostureDone = math.max(org.hgPostureDone or 0, org.brain or 0)
	org.hgPostureOff = CurTime() + 45
	if org.otrub then org.hgWasOtrub = true end
	if hg.ClearPosture and not org.hgPostureForced then hg.ClearPosture(org) end
	local over = (org.hgSeizureOver or 0) > CurTime()
	local rag = IsValid(owner) and owner.FakeRagdoll
	local m = IsValid(rag) and M.Get(rag)
	if not m or m.name ~= "seizure" then return end
	M.Stop(rag, 0)
	timer.Simple(0.05, function()
		if IsValid(rag) and IsValid(owner) and owner.FakeRagdoll == rag then M.Start(rag, over and "gone" or "spent", { time = 7 }) end
	end)
end

-- Hit in the head while it runs. The first blows knock it into something else
-- (FOCAL.broken), then the brain has nothing left to do it with: the body goes
-- still, and with enough damage by then it does not come back.
local HIT_MIN, HITS_MAX, SUM_MAX = 8, 4, 110
local BRAIN_DEEP, BRAIN_DEAD = 0.35, 0.7 -- sv_pulse.lua stops the heart from 0.6 on
hook.Add("HomigradDamage", "hg_seizure_headhit", function(victim, dmgInfo, hitgroup)
	if hitgroup ~= HITGROUP_HEAD or not IsValid(victim) then return end
	local ply = victim:IsPlayer() and victim or hg.RagdollOwner and hg.RagdollOwner(victim)
	local org = IsValid(ply) and ply:IsPlayer() and ply:Alive() and ply.organism
	local z = org and org.seizureActive and org.hgSeizure
	if not z then return end
	local now = CurTime()
	local dmg = hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage()
	if dmg < HIT_MIN or now - (z.hitAt or 0) < 0.15 then return end
	z.hitAt, z.hits, z.sum = now, (z.hits or 0) + 1, (z.sum or 0) + dmg
	z.left = clamp(1 - math.max(z.hits / HITS_MAX, z.sum / SUM_MAX), 0, 1)
	z.broken = true
	z.limpUntil = now + rand(0.35, 0.6) + z.hits * 0.25
	if z.left > 0 then return end
	org.hgSeizureOver = now + 30
	org.unconUntil = math.max(org.unconUntil or 0, now + rand(12, 20)) -- out cold, not getting up
	if not org.hgSeizureTest and (org.brain or 0) >= BRAIN_DEEP then org.brain = math.max(org.brain, BRAIN_DEAD) end
	timer.Simple(0, function() if IsValid(ply) and ply.organism == org and org.seizureActive then hg.StopSeizure(org) end end)
end)

-- the damage of those blows must not start the next one at once
hook.Add("Org Think", "hg_seizure_over", function(_, org)
	if org and org.hgSeizureOver then
		if org.hgSeizureOver > CurTime() then org.seizure = 0 else org.hgSeizureOver = nil end
	end
end)
hook.Add("Org Clear", "hg_seizure_over", function(org) org.hgSeizureOver = nil end)

concommand.Add("hg_seizure_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsSuperAdmin() then return end
	local function Say(msg) if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, "[seizure] " .. msg) else print("[seizure] " .. msg) end end
	local kind = string.lower(args[1] or "")
	kind = NAMES[kind] or kind
	if kind ~= "general" and not FOCAL[kind] then
		Say("kinds: general convulse hyper fencing march absent writhe turn dog jolts atonic hypoxic concussive (also focal, myoclonic, hypermotor, absence, tonic, twitch)")
		return
	end
	local target = ply
	if args[2] and args[2] ~= "" and args[2] ~= "me" then
		target = nil
		for _, v in ipairs(player.GetAll()) do
			if string.find(string.lower(v:Nick()), string.lower(args[2]), 1, true) then target = v break end
		end
	end
	if not IsValid(target) or not target:Alive() or not target.organism then Say("no living player found") return end
	local len = clamp(tonumber(args[3]) or 25, 5, 90)
	hg.StartSeizure(target, len, kind)
	Say(kind .. " on " .. target:Nick() .. " for " .. len .. " s")
end)