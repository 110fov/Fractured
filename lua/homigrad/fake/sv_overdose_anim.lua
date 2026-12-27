-- Overdosing on the floor (homigrad/sh_overdose.lua starts and stops it). Not a fit: a fit
-- is quick and beats time, this is slow and goes from one thing into another -
--   rigid    the chest locks as if it were made of wood: the back comes up off the floor by
--            and by, the head goes back, the wrists curl in, the toes point, all of it
--            trembling finely, no air going in. Then it lets go at once
--   sink     nothing left in the muscles, a breath like a snore, the head rolls over
--   choke    something is in the throat: hard heaves out of the belly, the knees jump, and
--            sometimes it comes up
--   writhe   slowly wringing round, one knee drawn up, a hand feeling its way over the floor
--   gasp     nothing for seconds, then one deep breath with the whole body, jaw wide open
--   jerks    single small starts, here and there
-- Never the same one twice in a row; the worse it is the more they are rigid and gasping.
--
-- overdose_floor_test [rigid|sink|choke|writhe|gasp|jerks]   (superadmin) on yourself

local M = hg and hg.Motor
if not M or not M.Programs then return end

local PROG, PRIO, INIT = M.Programs, M.Prio, M.Init
local K = M.Tools
local Set, Both, Tone, Other, Fist, Drift, Settle, Jerk, Smooth = K.Set, K.Both, K.Tone, K.Other, K.Fist, K.Drift, K.Settle, K.Jerk, K.Smooth
local rand, random, sin, clamp, max, min, pi = math.Rand, math.random, math.sin, math.Clamp, math.max, math.min, math.pi
local IsValid, CurTime = IsValid, CurTime

local LONG = { rigid = { 4, 7 }, sink = { 3.5, 7 }, choke = { 2.6, 4.4 }, writhe = { 5, 9 }, gasp = { 4.5, 7 }, jerks = { 2.5, 5 } }
-- how likely each is: a little of it, a lot of it
local ODDS = { rigid = { 0.5, 2 }, sink = { 1.6, 1.1 }, choke = { 0.9, 1.3 }, writhe = { 1.8, 0.5 }, gasp = { 0.15, 1.8 }, jerks = { 1, 0.8 } }

local function Pick(was, k)
	local sum, list = 0, {}
	for name, o in pairs(ODDS) do
		if name ~= was then
			sum = sum + Lerp(k, o[1], o[2])
			list[#list + 1] = { name, sum }
		end
	end
	local at = rand(0, sum)
	for _, v in ipairs(list) do if at <= v[2] then return v[1] end end
	return list[#list][1]
end

local function Owner(m)
	local ply = hg.RagdollOwner and hg.RagdollOwner(m.rag)
	return IsValid(ply) and ply:IsPlayer() and ply or nil
end

local DO = {}

-- u: how far through it (0..1), s: seconds into it
function DO.rigid(m, u, s, now, dt, w, add, k)
	local x = Smooth(s / 1.7) * (1 - Smooth((u - 0.86) / 0.06))
	m.rate = u > 0.86 and 9 or 2.6
	Tone(w, 0.12 + 0.7 * x)
	w.sf, w.hf, w.st = 4 - 30 * x, 4 - 40 * x, 7 * Drift(m, now, 0.6, 1) * x
	Both(w, { a = Lerp(x, 14, 26), o = Lerp(x, 12, 22), r = Lerp(x, 8, 38), e = Lerp(x, 24, 104), p = 50 * x, w = Lerp(x, 10, 66),
		h = Lerp(x, 10, -11), q = Lerp(x, 6, 3), b = Lerp(x, 16, 4), t = Lerp(x, 26, 52) })
	-- one arm is always worse
	w["e" .. m.side], w["o" .. m.side] = w["e" .. m.side] + 14 * x, w["o" .. m.side] + 12 * x
	-- the trembling: fine, quick, swelling and dying down
	local tr = x * (0.55 + 0.45 * sin(now * 2.6 + m.seed))
	local a, b = sin(now * 58), sin(now * 71 + 1.4)
	add.sf, add.hf = 1.5 * a * tr, 2.4 * b * tr
	for i, side in ipairs({ "R", "L" }) do
		add["e" .. side], add["w" .. side] = 3 * (i == 1 and a or b) * tr, 4.5 * (i == 1 and b or a) * tr
		add["b" .. side], add["t" .. side] = 2.2 * (i == 1 and b or a) * tr, 4 * a * tr
	end
	Fist(m, x > 0.4)
end

local function Breathe(m, w, dt, rate, deep)
	m.breath = (m.breath or 0) + dt * rate
	local p = m.breath % 1
	-- in with a catch, out with a long rattle
	local x = p < 0.3 and Smooth(p / 0.3) or 1 - Smooth((p - 0.34) / 0.5)
	w.sf = w.sf - deep * x
	w.hf = w.hf - deep * 1.2 * x
	return x
end

function DO.sink(m, u, s, now, dt, w, add, k)
	m.rate = 2.2
	Tone(w, 0.045)
	w.kT, w.kH = 0.16, 0.09
	w.sf, w.hf, w.ht, w.hl = 6, 8, 34 * m.roll, 10 * m.roll
	Breathe(m, w, dt, 0.24 - 0.1 * k, 9)
	Fist(m, false)
end

function DO.choke(m, u, s, now, dt, w, add, k)
	m.rate = 7
	local over = 1 - Smooth((u - 0.82) / 0.18)
	Tone(w, 0.2)
	w.kT, w.kH = 0.5 * over + 0.1, 0.45 * over + 0.08
	Both(w, { a = 34, o = 16, r = 34, e = 82, w = 28, p = 20, h = 34, b = 52, t = 10, q = 8 })
	-- each heave: the belly folds, the head is thrown forward, the knees come up a bit
	m.heaveAt = m.heaveAt or now + 0.15
	if now >= m.heaveAt + (m.heaveLong or 0.5) then
		m.heaveAt, m.heaveLong, m.heave = now, rand(0.36, 0.7), rand(0.55, 1)
		m.heaves = (m.heaves or 0) + 1
	end
	local j = now >= m.heaveAt and Jerk((now - m.heaveAt) / (m.heaveLong or 0.5)) * (m.heave or 0.8) * over or 0
	w.sf, w.hf = 8 - 12 * (1 - j) * over, 4 - 16 * (1 - j) * over
	add.sf, add.hf = 24 * j, 30 * j
	for i, side in ipairs({ "R", "L" }) do
		add["h" .. side], add["b" .. side] = (i == 1 and 13 or 8) * j, (i == 1 and 15 or 11) * j
		add["a" .. side], add["e" .. side] = 9 * j, 10 * j
		w["kL" .. side], w["kA" .. side] = 0.16 + 0.2 * j, 0.18 + 0.25 * j
	end
	add.st = 7 * j * m.roll
	if u > 0.7 and not m.brought then
		m.brought = true
		local ply = Owner(m)
		if ply and random() < 0.45 + 0.25 * k and hg.Puke then hg.Puke(ply, random(3) > 1 and hg.PUKE_BILE or hg.PUKE_FOOD, rand(0.3, 0.6)) end
	end
	Fist(m, j > 0.4)
end

function DO.writhe(m, u, s, now, dt, w, add, k)
	m.rate = 1.7
	local x = Smooth(s / 1.2) * (1 - Smooth((u - 0.8) / 0.2))
	local a, b = m.side, Other(m.side)
	local slow = sin(now * 0.95 + m.seed)
	Tone(w, 0.12 + 0.22 * x)
	w.sf, w.st, w.sl = -5 + 11 * slow * x, 26 * sin(now * 0.7 + m.seed * 2) * x, 12 * Drift(m, now, 0.8, 5) * x
	w.hf, w.ht, w.hl = -8 * x, -30 * sin(now * 0.55 + m.seed) * x, 14 * slow * x
	-- one knee comes up, and goes down again as the other one does
	local up = 0.5 + 0.5 * sin(now * 0.8 + m.seed)
	Set(w, a, { h = 14 + 46 * up * x, b = 20 + 78 * up * x, q = 8 + 10 * up, t = 26 - 18 * up })
	Set(w, b, { h = 8 + 22 * (1 - up) * x, b = 14 + 40 * (1 - up) * x, q = 7, t = 30 })
	-- that hand feels its way out over the floor and back, the fingers scraping
	local reach = 0.5 + 0.5 * sin(now * 1.1 + m.seed * 1.3)
	Set(w, a, { a = 40 + 72 * reach * x, o = 34 + 26 * reach, r = 10, e = 74 - 52 * reach * x, p = 70, w = 6 + 26 * (1 - reach) })
	Set(w, b, { a = 24, o = 12, r = 52, e = 96, p = 20, w = 34 })
	add["w" .. a] = 9 * sin(now * 6.5) * reach * x
	Breathe(m, w, dt, 0.42, 5)
	Fist(m, reach < 0.3)
end

function DO.gasp(m, u, s, now, dt, w, add, k)
	m.rate = 4.5
	local long = m.long
	-- one at the start, one more if there is time for it
	local t = s < long * 0.55 and s - 0.7 or s - long * 0.62
	local x = Smooth(t / 0.32) * (1 - Smooth((t - 0.62) / 1.15))
	Tone(w, 0.03 + 0.24 * x)
	w.kT, w.kH = 0.12 + 0.6 * x, 0.1 + 0.6 * x
	w.sf, w.hf = 6 - 27 * x, 8 - 44 * x
	w.ht = 16 * m.roll * (1 - x)
	Both(w, { a = 14 + 12 * x, o = 12 + 16 * x, e = 26 + 26 * x, w = 12 + 22 * x, t = 26 + 16 * x })
	if x > 0.3 and not m.drew then
		m.drew = true
		m.rag:EmitSound("breathing/agonalbreathing_" .. random(13) .. ".wav", 64, random(86, 98), 0.75, CHAN_STATIC)
	elseif x < 0.05 then m.drew = nil end
	Fist(m, false)
end

function DO.jerks(m, u, s, now, dt, w, add, k)
	m.rate = 3
	Tone(w, 0.06)
	w.kT = 0.14
	w.ht = 18 * m.roll
	Breathe(m, w, dt, 0.3, 6)
	if now >= (m.nextJerk or 0) then
		m.nextJerk, m.jerkAt, m.jerkSide, m.jerkWhat = now + rand(0.35, 1.2), now, random(2) == 1 and "R" or "L", random(4)
	end
	local x = (now - (m.jerkAt or 0)) / 0.36
	if x < 1 then
		-- (the muscles are tight at once, or it is over before anything has moved)
		m.rate = 22
		local j, d = Jerk(x), m.jerkSide
		if m.jerkWhat == 1 then
			w["kL" .. d] = 0.75
			add["h" .. d], add["b" .. d], add["t" .. d] = 24 * j, 34 * j, -14 * j
		elseif m.jerkWhat == 2 then
			w["kA" .. d] = 0.7
			add["e" .. d], add["w" .. d], add["a" .. d], add["o" .. d] = 46 * j, 34 * j, 20 * j, 12 * j
		elseif m.jerkWhat == 3 then
			w.kT, w.kH = 0.65, 0.6
			add.sf, add.hf, add.st = 17 * j, 24 * j, 9 * m.roll * j
			for _, side in ipairs({ "R", "L" }) do
				w["kA" .. side] = 0.35
				add["a" .. side], add["e" .. side] = 14 * j, 18 * j
			end
		else
			w["kL" .. d], w["kA" .. d] = 0.55, 0.5
			add["t" .. d], add["b" .. d] = 34 * j, 18 * j
			add["w" .. d], add["e" .. d] = 38 * j, 14 * j
		end
	end
	Fist(m, false)
end

PRIO.overdose = 4 -- (they may crawl or get up out of it, if they can)
INIT.overdose = function(m)
	m.ends = 1e9
	m.side = random(2) == 1 and "R" or "L"
	m.roll = random(2) == 1 and 1 or -1
	m.data.ease = 0.7
end
PROG.overdose = function(m, t, now, dt, w, add)
	local org = m.data.org
	local k = m.data.k or org and org.opioidOverdose or 0
	if k < 0.14 and m.ends > 1e8 then m.ends, m.fadeOut = now + 1, 1 end
	if not m.what or now >= m.untilT then
		m.what = m.data.only or Pick(m.what, k)
		m.at, m.long = now, rand(LONG[m.what][1], LONG[m.what][2])
		m.untilT = now + m.long
		if random(3) == 1 then m.side = Other(m.side) end
		if random(2) == 1 then m.roll = -m.roll end
		m.heaveAt, m.brought, m.drew, m.heaves = nil, nil, nil, 0
	end
	local s = now - m.at
	DO[m.what](m, clamp(s / m.long, 0, 1), s, now, dt, w, add, k)
	Settle(m, dt, 2.5)
end

concommand.Add("overdose_floor_test", function(ply, _, args)
	if not IsValid(ply) or not ply:IsSuperAdmin() then return end
	local only = DO[args[1] or ""] and args[1] or nil
	if hg.ForceDown then hg.ForceDown(ply, 20, "overdose test") else hg.Fake(ply) end
	timer.Simple(0.1, function()
		if IsValid(ply) and IsValid(ply.FakeRagdoll) then
			M.Start(ply.FakeRagdoll, "overdose", { k = 0.75, only = only, prio = 9 })
			timer.Simple(19, function() if IsValid(ply) and IsValid(ply.FakeRagdoll) then M.Stop(ply.FakeRagdoll, 1) end end)
		end
	end)
end)