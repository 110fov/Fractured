-- How a body moves while the current runs through it. Takes over the "electro"
-- program of sv_body_motor.lua (hg.Motor), which still does the steering.
--
-- 1  on their feet: every muscle shuts at once, up on the toes. The hand that took a
--    live item is shut round it: first the arm shoots out, then the stronger muscles
--    win and it is reeled in to the chest, the other hand maybe clutching at it.
-- 2  down, one of these (never the same twice in a row):
--      plank    tips over in one piece
--      buckle   the knees are torn away
--      kneel    sinks to the knees, bent over what it holds, then over on the side
--      arch     the back bends like a bow until it goes over backwards
--      stagger  the legs try to get away and trip over themselves
--      throw    everything fires at once and flings it off backwards
-- 3  on the floor: rigid, then the rhythmic jerks of a seizure with the current
--    grabbing hold again in between, each in the shape it went down in
-- 4  switched off: slack, a few shocks after it
--
-- data: time, power, stay (seconds on their feet), grip (something live in the right
--       hand), fall (one of the names above), thrown = function(rag) when it lets go

if not (hg and hg.Motor and hg.Motor.Programs and hg.BodyDrive) then return end
local M, BD = hg.Motor, hg.BodyDrive
local T = M.Tools
local Set, Both, Tone, Other, Fist, Settle, Jerk, Smooth, Near = T.Set, T.Both, T.Tone, T.Other, T.Fist, T.Settle, T.Jerk, T.Smooth, T.Near
local Turn, Flat = BD.Turn, BD.Flat
local rand, random, sin, cos, clamp, max, min = math.Rand, math.random, math.sin, math.cos, math.Clamp, math.max, math.min
local rad = math.rad
local WUP = Vector(0, 0, 1)
local SHOCK = { gain = 13, top = 420, spin = 950, push = 7500 }

-- stay: seconds on their feet (times this), len: how long going down takes,
-- bow: bend of the back (minus = hollow), draw: how far the locked arm is pulled in
local FALLS = {
	plank = { stay = 1, len = { 0.8, 1 }, bow = -9, draw = 0.55, floor = 1 },
	buckle = { stay = 0.9, len = { 0.8, 1.05 }, bow = -6, draw = 0.8, floor = 2 },
	kneel = { stay = 0.8, len = { 1.7, 2.2 }, bow = 24, draw = 1, floor = 5 },
	arch = { stay = 1.1, len = { 0.85, 1.05 }, bow = -30, draw = 0.7, floor = 4 },
	stagger = { stay = 1.35, len = { 0.7, 0.9 }, bow = -4, draw = 0.15, floor = 3 },
	throw = { stay = 0.75, len = { 0.62, 0.75 }, bow = -8, draw = 0.35, floor = 3 },
}
local NAMES = { "plank", "buckle", "kneel", "arch", "stagger", "throw" }
hg.ElectroFalls = FALLS
local lastFall

local function FloorUnder(m)
	local at = m.parts.pelvis.phys:GetPos()
	local tr = util.TraceLine({ start = at, endpos = at - WUP * 90, filter = { m.rag, m.rag.ply }, mask = MASK_PLAYERSOLID })
	return tr.Hit and at.z - tr.HitPos.z or nil
end

M.Init.electro = function(m)
	m.live = m.dur - 0.9
	m.side = m.data.grip and "R" or random(2) == 1 and "R" or "L"
	m.phase, m.surgeAt, m.nextTonic, m.surge = 0, CurTime(), 0, 0
	local fall = m.data.fall
	if not FALLS[fall] then
		repeat fall = NAMES[random(#NAMES)] until fall ~= lastFall
	end
	lastFall = fall
	m.fall, m.how = fall, FALLS[fall]
	-- arms: 1 both pulled up to the chest, 2 straight down and stiff, 3 one of each
	m.style = fall == "kneel" and 1 or fall == "arch" and 2 or random(3)
	m.floorPose = m.how.floor
	m.clutch = m.data.grip and fall ~= "throw" and fall ~= "stagger" and random() < 0.6

	local P = m.parts
	local h = FloorUnder(m)
	local up, front = BD.PelvisFrame(m.body)
	front = Vector(front.x, front.y, 0)
	if not h or h < 9 or h > 62 or up.z < 0.35 or front:LengthSqr() < 0.04 or not (P.ftR and P.ftL and P.caR and P.caL and P.thR and P.thL and P.head and P.spine) then return end
	front:Normalize()
	local at = P.pelvis.phys:GetPos()
	m.front, m.left, m.h0, m.floor, m.at = front, WUP:Cross(front), h, at.z - h, Vector(at.x, at.y, 0)
	m.stay = (m.data.stay or rand(0.9, 1.6)) * m.how.stay
	m.fallLen = rand(m.how.len[1], m.how.len[2])
	local d
	if fall == "throw" or fall == "arch" or fall == "stagger" then d = front * -1 + m.left * rand(-0.3, 0.3)
	elseif fall == "kneel" then d = front * 0.55 + m.left * (random(2) == 1 and 1 or -1)
	else d = front * (random(3) == 1 and 1 or -1) + m.left * rand(-0.8, 0.8) end
	m.over = d:GetNormalized()
	m.feet, m.lift = {}, { R = 0, L = 0 }
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local ank = P["ft" .. side].phys:GetPos()
		m.feet[side] = Vector(ank.x, ank.y, m.floor + m.body.ankle)
	end
	m.bow, m.draw, m.sink = 0, 0, 0
	m.own = true
end

local function Arms(m, ang, root, up, front, left, buzz, now, surge, loose)
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local b = buzz * sin(now * 57 + i * 1.9)
		local a, o, r, e
		if m.data.grip and side == "R" then
			-- can't let go of it: out in front, then hauled in to the chest
			local d = m.draw
			a, o, r, e = Lerp(d, 60, 32) + 6 * surge * (1 - d), Lerp(d, 10, 17), Lerp(d, 14, 50), Lerp(d, 40, 122) + 12 * surge * d
		elseif m.style == 1 or m.style == 3 and side == m.side then
			a, o, r, e = 40 + 8 * surge, 24, 42, 122
		else
			a, o, r, e = 6 + 12 * surge, 30 + 10 * surge, 0, 26
		end
		if loose > 0 then -- flung off: the arms trail behind the body
			a, o, r, e = Lerp(loose, a, 84 + i * 7), Lerp(loose, o, 30), Lerp(loose, r, 0), Lerp(loose, e, 24)
		end
		BD.ArmPose(ang, side, up, front, left, a + b * 0.6, o, r, e + b)
	end
	-- the free hand tries to tear the other one off
	if m.clutch and m.draw > 0.12 and m.body.upper and m.body.fore and m.body.arm then
		local pos = BD.Place(m.body, root, ang)
		if pos.haR and pos.upL then
			local to = pos.haR - front * 1.5 + left * 1.5 + up * (1.2 * surge)
			BD.Arm(m.body, ang, "L", pos.upL, to, left - up * 0.6, -left, (front - left * 0.6 + up * 0.2):GetNormalized())
		end
	end
end

local function OnFeet(m, t, now, dt)
	local body, P, fall, how = m.body, m.parts, m.fall, m.how
	local pow = m.data.power or 1
	if now >= m.surgeAt + 0.3 and random() < dt * 4 then m.surgeAt, m.jolt = now, rand(-1, 1) end
	-- eased, or every surge is a tick in the picture
	m.surge = m.surge + (Jerk(clamp((now - m.surgeAt) / 0.4, 0, 0.999)) - m.surge) * Near(dt, 28)
	m.twist = Lerp(Near(dt, 14), m.twist or 0, m.jolt or 0)
	local surge = m.surge
	local buzz = (2.4 + 2.6 * surge) * pow
	local on = Smooth(t / 0.1)
	local u = clamp((t - m.stay) / m.fallLen, 0, 1)
	if u > 0 and not m.went then
		m.went = true
		if fall == "throw" and m.data.thrown then m.data.thrown(m.rag) end
	end
	-- hauled in by the surges, not in one smooth pull
	if t > 0.22 then m.draw = Lerp(Near(dt, 1.1 + 6 * surge), m.draw, how.draw) end
	local bow = how.bow * (fall == "arch" and Smooth(t / (m.stay + 0.3)) or fall == "kneel" and Smooth((u - 0.05) / 0.4) or 1)
	m.bow = Lerp(Near(dt, 9), m.bow, bow)

	-- the legs shoot straight, out of a crouch as well, and up on the toes
	local tall = Lerp(Smooth(t / 0.28), min(m.h0, body.hip), body.hip * 0.99) + 2.2 * Smooth(t / 0.35) * (1 - u)
	local axis = WUP:Cross(m.over)
	local along, knees, hop = 0, 0, 0
	-- swaying more and more towards where it is going to go
	local lean = 5 * Smooth(t / m.stay) ^ 2 + 1.2 * sin(now * 4.7 + m.seed) + 0.35 * buzz * sin(now * 49)

	if fall == "stagger" then
		-- one foot after the other, dragged back
		local n = t / 0.36
		if t > 0.2 and u < 0.6 then
			local side = math.floor(n) % 2 == 0 and "R" or "L"
			local p = n % 1
			m.at = m.at + m.over * (dt * 26 * Smooth(p / 0.4) * (1 - u))
			local under = m.at + m.left * ((side == "R" and -1 or 1) * 5) + m.over * 7
			local foot = m.feet[side]
			foot.x, foot.y = Lerp(Near(dt, 11), foot.x, under.x), Lerp(Near(dt, 11), foot.y, under.y)
			m.lift[side] = 4 * sin(math.pi * p)
			m.lift[side == "R" and "L" or "R"] = 0
		end
		lean = lean + 4 * Smooth(t / 0.5)
		knees = 0.22 * Smooth(t / 0.5)
	elseif fall == "throw" then
		-- sinks a little into the knees, then everything goes off
		knees = 0.3 * Smooth((t - m.stay + 0.22) / 0.2) * (1 - Smooth(u / 0.15))
	end

	local deg, high = lean, Lerp(knees, tall, 17)
	if u > 0 then
		if fall == "buckle" or fall == "kneel" then
			-- onto the knees, a while there, over
			local down, over = fall == "kneel" and 0.24 or 0.5, fall == "kneel" and 0.62 or 0.42
			knees = Smooth(u / down)
			local b = Smooth((u - over) / (1 - over))
			deg = lean * (1 - b) + 82 * b * b
			high = Lerp(b, Lerp(knees, tall, 17), 7)
			along = 4 * knees + 10 * b
		elseif fall == "throw" then
			hop = 9 * sin(math.pi * min(u * 1.25, 1))
			deg = Lerp(u, lean, 0) + 84 * u ^ 1.6
			high = max(high * cos(rad(deg)) + hop, 7)
			along = tall * 1.1 * sin(rad(deg)) + 34 * (1 - (1 - u) ^ 1.8)
		else
			deg = Lerp(u, lean, 0) + 86 * u ^ 2
			high = max(high * cos(rad(deg)), 7)
			along = tall * 0.85 * sin(rad(deg))
		end
	end
	local root = m.at + m.over * along + WUP * (m.floor + high)
	if fall == "arch" then root = root + m.front * (5 * Smooth(t / m.stay) * (1 - u)) end -- hips forward, or it would be over already
	local up = Turn(WUP, axis, deg)
	local front = Flat(Turn(m.front, axis, deg), up)
	front:Normalize()
	local left = up:Cross(front)
	-- the chest: hollow or bent over, wrenched to one side by every surge
	local twist = m.twist * surge
	local chest = Turn(Turn(up, left, m.bow - (m.bow > 0 and -5 or 7) * surge), front, twist * 7)
	local cf = Flat(front, chest)
	cf:Normalize()
	local head = Turn(chest, chest:Cross(cf), (m.bow > 5 and 14 or -14) - (fall == "arch" and 12 or 0) - 9 * surge + buzz * 0.7 * sin(now * 63))
	local hf = Flat(Turn(cf, chest, twist * 18), head)
	hf:Normalize()
	local ang, k = { pelvis = BD.PelvisAng(up, front), spine = BD.SpineAng(chest, cf), head = BD.HeadAng(head, hf) }, {}
	BD.Place(body, root, ang)

	local rigid = u > 0 and fall ~= "buckle" and fall ~= "kneel"
	local tight = u < 0.85 and 1 or 1 - 0.6 * (u - 0.85) / 0.15
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local s = i == 1 and -1 or 1
		local hip = LocalToWorld(P["th" .. side].off, angle_zero, root, ang.pelvis)
		local foot = m.feet[side]
		-- where the foot is while it still stands on the floor
		local plant = foot + WUP * (2.4 * Smooth(t / 0.35) + 5 * knees + m.lift[side]) + m.front * (0.1 * buzz * sin(now * 53 + i))
		local ptoe = (m.front * (0.8 - 0.3 * knees) - WUP * (0.6 + 0.3 * knees)):GetNormalized()
		local ank, toe = plant, ptoe
		if rigid then
			-- in one piece with the rest; thrown or tripping, the knees are not locked
			local bend = fall == "throw" and 0.8 + 0.06 * i or fall == "stagger" and 0.86 or 0.985
			local kick = fall == "throw" and 9 * sin(math.pi * u) or fall == "stagger" and 6 * sin(math.pi * u + i * 0.5) or 0
			local x = Smooth(u / 0.3)
			ank = LerpVector(x, plant, hip - up * (body.leg * bend) + left * (s * 1.5) + front * (kick + 0.12 * buzz * sin(now * 53 + i)))
			toe = LerpVector(x, ptoe, (front * 0.7 - up * 0.7):GetNormalized()):GetNormalized()
		elseif fall ~= "stagger" then
			-- the feet slide in under them
			local under = m.at + m.left * (s * 4.5)
			foot.x, foot.y = Lerp(Near(dt, 3.5), foot.x, under.x), Lerp(Near(dt, 3.5), foot.y, under.y)
		end
		BD.Leg(body, ang, side, hip, ank, front, left, toe)
		local g = 0.8 * on * tight
		k["th" .. side], k["ca" .. side], k["ft" .. side] = g, g, g
	end
	local loose = fall == "throw" and Smooth(u / 0.35) or fall == "stagger" and 0.45 * Smooth(u / 0.4) or 0
	Arms(m, ang, root, chest, cf, chest:Cross(cf), buzz, now, surge, loose)
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		k["up" .. side], k["fo" .. side], k["ha" .. side] = 0.62 * on, 0.62 * on, 0.45 * on
	end
	k.pelvis, k.spine, k.head = 0.6 * on * tight, 0.6 * on, 0.5 * on
	Fist(m, not (fall == "throw" and u > 0.05))
	BD.Follow(body, root, ang, k, dt, SHOCK)
	return u >= 1 or u > 0.55 and (FloorUnder(m) or 0) < 9
end

M.Programs.electro = function(m, t, now, dt, w, add)
	local pow = m.data.power or 1
	if m.own then
		if t < m.live and not OnFeet(m, t, now, dt) then return end
		m.own, m.floorAt, m.fresh = nil, t, true
		BD.Reset(m.body)
	end
	m.floorAt = m.floorAt or t
	m.gain, m.top, m.drive.push = 21, 1200, 14000
	if t > m.live then
		-- switched off: the strings are cut
		m.rate = 6
		Tone(w, 0.07)
		local x = clamp((m.dur - t) / 0.9, 0, 1)
		local j = Jerk(t * 2.3) * x
		w.kAR, w.kAL, w.kLR = 0.3 * x, 0.25 * x, 0.2 * x
		add.eR, add.eL, add.sf, add.bR = 20 * j, 14 * j, 6 * j, 12 * j
		Fist(m, false)
		return
	end

	local x = clamp((t - m.floorAt) / max(m.live - m.floorAt, 0.1), 0, 1)
	-- it starts rigid; later the current only grabs hold for a moment
	if now >= m.nextTonic then
		m.tonicTill = now + (m.fresh and rand(0.35, 0.75) or rand(0.2, 0.45))
		m.nextTonic, m.fresh = m.tonicTill + rand(0.7, 1.6), nil
	end
	m.tonic = Lerp(Near(dt, 12), m.tonic or 1, now < m.tonicTill and 1 or 0)
	local tonic, shape = m.tonic, m.floorPose
	m.phase = m.phase + dt * Lerp(x, 3.9, 2.5) * (1 + 0.15 * sin(now * 3.3 + m.seed))
	local j = Jerk(m.phase) * (1 - tonic) * (0.75 + 0.25 * sin(m.phase * 2.1)) * min(0.75 + 0.2 * pow, 1.15)

	m.rate = 13
	Both(w, { h = 8, b = 14, t = 40, q = 5, p = 50, w = 52, a = 30, o = 18, r = 30, e = 88 })
	w.sf, w.hf, w.sl = -8 - 13 * tonic, -10 - 14 * tonic, (m.side == "R" and -1 or 1) * 6
	if shape == 2 then Both(w, { a = 12, o = 24, r = 6, e = 42 })
	elseif shape == 3 then Set(w, Other(m.side), { a = 6, o = 30, r = 0, e = 30 })
	elseif shape == 4 then
		-- bent like a bow, on the heels and the back of the head
		Both(w, { a = 4, o = 14, r = -14, e = 14, p = 70, w = 60, h = -4 - 8 * tonic, b = 10, t = 55 })
		w.sf, w.hf, w.sl = -16 - 16 * tonic, -20 - 14 * tonic, 0
	elseif shape == 5 then
		-- rolled up round what it holds
		Both(w, { a = 34, o = 12, r = 42, e = 118, h = 48, b = 72, t = 20 })
		w.hR, w.bR = 34, 54
		w.sf, w.hf = 20 - 14 * tonic, 16 - 20 * tonic
	end
	if m.data.grip and shape ~= 5 and m.fall ~= "throw" then Set(w, "R", { a = 36, o = 14, r = 46, e = 112 }) end
	-- face down there is no push-up: the arms are caught under the chest, the legs lie flat
	local _, belly = BD.SpineFrame(m.body)
	local down = clamp(-belly.z * 1.4 - 0.2, 0, 1)
	if down > 0 then
		for i = 1, 2 do
			local side = i == 1 and "R" or "L"
			w["a" .. side], w["e" .. side], w["o" .. side] = Lerp(down, w["a" .. side], 4), Lerp(down, w["e" .. side], 132), Lerp(down, w["o" .. side], 26)
			w["h" .. side], w["b" .. side] = Lerp(down, w["h" .. side], 1), Lerp(down, w["b" .. side], 8)
		end
		w.sf = w.sf * (1 - 0.6 * down)
	end
	Tone(w, 0.6 + 0.25 * tonic)
	w.kAR, w.kAL = w.kAR * (1 - 0.35 * down), w.kAL * (1 - 0.35 * down)
	-- stiff: a fast fine shake. Between: everything bends at once and is thrown out again
	local buzz = (0.8 + 2.6 * tonic) * pow
	local a, b = sin(now * 57), sin(now * 63 + 1)
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local jj = min(Jerk(m.phase - (i == 1 and 0 or 0.07)) / max(Jerk(m.phase), 0.05) * j, 1.2)
		add["e" .. side], add["a" .. side], add["w" .. side] = 58 * jj + buzz * a, 30 * jj + buzz * 0.6 * b, 20 * jj
		add["h" .. side], add["b" .. side], add["t" .. side] = 40 * jj + buzz * 0.4 * b, 66 * jj + buzz * 0.8 * a, -24 * jj
	end
	add.sf, add.hf = 30 * j + buzz * 0.5 * a, 34 * j + buzz * 0.7 * b
	add.ht, add.hl = 12 * sin(m.phase * 3.1 + m.seed) * (1 - tonic) + buzz * 0.6 * a, 6 * sin(m.phase * 2.3) * (1 - tonic)
	Fist(m, true)
	Settle(m, dt, 4)
end