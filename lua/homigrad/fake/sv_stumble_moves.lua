-- What somebody who is stumbling is trying to do next.
--
-- autorun/server/hg_stumble.lua keeps the body up: it puts a foot where the hips
-- are falling to. This file only gives it somewhere to go. A stumble is a chain of
-- short moves, picked one after the other from a deck that depends on what hit
-- them, each with its own length, speed, direction and bend, so two stumbles are
-- never the same. Between moves everything glides, nothing switches.
--
-- st.go       velocity they are trying to keep, units/s
-- st.mv       the rest of it, smoothed: sag, sway, wild, wide, run, high, bend
-- st.faceTo   yaw they are turning to, nil = as they are
-- st.steer    what the player does about it: yaw = where they look, ctl = how much of
--             it the body obeys (pain, a ringing head), 0-1
-- st.haste    1 = pushing on the way they are already going, -1 = holding back

hg = hg or {}
hg.StumbleMoves = hg.StumbleMoves or {}
local SM = hg.StumbleMoves

local rand, random, sin, clamp, exp, max, min, abs = math.Rand, math.random, math.sin, math.Clamp, math.exp, math.max, math.min, math.abs
local function Near(dt, rate) return 1 - exp(-dt * rate) end

-- secs, speed   ranges
-- way           degrees off the way they face; both = left or right at random
-- wander, spin  how much the heading drifts by itself / keeps turning, deg/s
-- weave, freq   side to side while going, units/s and rad/s
-- lean          the body hangs over this much in the direction of the move
-- sag           hips lower, units      bend  folded forward
-- sway          rocking on the spot    wild  arms thrown about, 0-1
-- wide          feet further apart     high  steps higher
-- face          turns to where they go
SM.Moves = {
	drift  = { secs = {0.7, 1.6}, speed = {42, 78},   way = {0, 25},  both = true, wander = 60, weave = {0, 16}, freq = {2, 4}, sway = 0.10, wild = 0.2, face = true },
	veer   = { secs = {0.5, 1.2}, speed = {62, 112},  way = {55, 105}, both = true, wander = 25, lean = 0.20, wild = 0.7, high = 1 },
	back   = { secs = {0.5, 1.2}, speed = {50, 92},   way = {155, 180}, both = true, wander = 40, lean = 0.12, wild = 0.8 },
	circle = { secs = {0.8, 1.8}, speed = {42, 76},   way = {0, 15},  both = true, spin = {70, 150}, lean = 0.08, sway = 0.12, wild = 0.45, face = true },
	lurch  = { secs = {0.35, 0.75}, speed = {115, 170}, way = {0, 22}, both = true, lean = 0.32, bend = 0.12, wild = 0.8, high = 2, face = true },
	dip    = { secs = {0.35, 0.8}, speed = {22, 55},  way = {0, 60},  both = true, sag = {6, 11}, bend = 0.22, sway = 0.12, wild = 0.35, wide = 2 },
	hold   = { secs = {0.5, 1.2}, speed = {0, 14},    way = {0, 180}, both = true, wander = 90, sway = 0.32, wild = 0.9, wide = 5 },
	weave  = { secs = {1.0, 2.2}, speed = {62, 100},  way = {0, 15},  both = true, wander = 40, weave = {42, 78}, freq = {2.6, 4.4}, sway = 0.10, wild = 0.45, face = true },
	run    = { secs = {0.8, 1.8}, speed = {150, 215}, way = {0, 12},  both = true, wander = 45, weave = {38, 90}, freq = {3, 5.5}, lean = 0.10, run = 1, wild = 0.3, high = 4, face = true },
	limp   = { secs = {0.6, 1.4}, speed = {48, 82},   way = {0, 45},  both = true, wander = 45, limp = true, sag = {1, 4}, wild = 0.6, high = 2, face = true },
	-- on fire: away from it as fast as the legs go, which does not help
	blaze  = { secs = {0.9, 2.0}, speed = {165, 228}, way = {0, 35},  both = true, wander = 95, weave = {45, 105}, freq = {3.5, 6}, lean = 0.13, run = 1, wild = 1, high = 5, face = true },
	whirl  = { secs = {0.5, 1.1}, speed = {60, 105},  way = {0, 40},  both = true, spin = {190, 320}, lean = 0.10, sway = 0.16, wild = 1, high = 2, face = true },
	beat   = { secs = {0.4, 0.8}, speed = {15, 50},   way = {0, 180}, both = true, wander = 120, sway = 0.28, bend = 0.2, sag = {2, 7}, wild = 1, wide = 3 },
	-- kicked: bent over it, short steps one after the other, on in the direction of the
	-- kick (along). No arms in the air
	catch  = { secs = {0.5, 1.0}, speed = {48, 84},   way = {0, 16},  both = true, along = true, wander = 25, sag = {2, 5}, bend = 0.16, sway = 0.05, wild = 0.1 },
	hunch  = { secs = {0.5, 1.1}, speed = {6, 26},    way = {0, 40},  both = true, along = true, wander = 40, sag = {4, 8}, bend = 0.3, sway = 0.12, wild = 0.1, wide = 1.5 },
	totter = { secs = {0.6, 1.2}, speed = {32, 60},   way = {0, 25},  both = true, along = true, wander = 60, weave = {14, 30}, freq = {3, 5}, sag = {2, 6}, bend = 0.2, sway = 0.1, wild = 0.15 },
	-- knocked sideways: one leg across the other
	crossing = { secs = {0.5, 0.95}, speed = {72, 108}, way = {0, 9}, both = true, along = true, cross = true, lean = 0.13, sag = {1, 4}, bend = 0.05, wild = 0.12, high = 0.5 },
	sidecatch = { secs = {0.45, 0.8}, speed = {34, 62}, way = {0, 14}, both = true, along = true, cross = true, sag = {4, 8}, bend = 0.12, sway = 0.1, wild = 0.2, wide = 3 },
	-- a limb gone: bent over it, turning away from it
	recoil = { secs = {0.4, 0.8}, speed = {34, 70},   way = {90, 170}, both = true, spin = {50, 110}, sag = {5, 10}, bend = 0.3, sway = 0.08, wild = 0.15, wide = 1 },
	-- hit again and again: hardly standing any more
	buckle = { secs = {0.35, 0.75}, speed = {18, 50}, way = {0, 70},  both = true, wander = 60, sag = {8, 14}, bend = 0.26, sway = 0.2, wild = 0.4, wide = 4 },
	reeling = { secs = {0.5, 1.0}, speed = {55, 95},  way = {0, 110}, both = true, wander = 70, weave = {20, 50}, freq = {2.5, 4}, sag = {4, 9}, bend = 0.18, lean = 0.2, sway = 0.18, wild = 0.55, wide = 3 },
	-- met by a foot while they were going the other way: thrown back, short quick steps
	-- after the hips, arms out for something to hold
	flung  = { secs = {0.6, 1.1}, speed = {92, 140},  way = {0, 9},   both = true, along = true, lean = 0.15, sag = {2, 5}, bend = 0.12, sway = 0.08, wild = 0.8, high = 1 },
	-- the same down a slope: the feet cannot keep up with it any more
	downhill = { secs = {0.6, 1.2}, speed = {150, 215}, way = {0, 12}, both = true, along = true, wander = 30, weave = {18, 46}, freq = {4, 7}, lean = 0.26, sag = {3, 8}, sway = 0.16, wild = 1, high = 2.5, wide = 2 },
	stagger = { secs = {0.4, 0.8}, speed = {110, 165}, way = {0, 26}, both = true, along = true, wander = 60, lean = 0.2, sag = {6, 11}, bend = 0.18, sway = 0.24, wild = 1, high = 1, wide = 4 },
	-- the blow itself carries them, they only try to get their feet under it
	reel   = { secs = {0.25, 0.55}, carried = true, wild = 0.9, high = 1.5 },
	-- struck on the back of the head: head and shoulders first, the feet run after them
	pitch  = { secs = {0.5, 0.95}, speed = {115, 165}, way = {0, 12}, both = true, along = true, wander = 25, lean = 0.3, bend = 0.26, sag = {3, 7}, sway = 0.08, wild = 0.9, high = 1.5 },
	-- struck in the back: the chest is pushed out, the arms go behind it, short steps on
	arch   = { secs = {0.45, 0.85}, speed = {80, 125}, way = {0, 14}, both = true, along = true, wander = 25, lean = 0.1, bend = -0.24, sway = 0.08, wild = 1, high = 1 },
	-- a hook: round on the spot with the head, one foot crossing over the other
	spinout = { secs = {0.45, 0.85}, speed = {35, 70}, way = {0, 50}, both = true, spin = {190, 290}, lean = 0.12, sag = {2, 6}, sway = 0.2, wild = 0.8, high = 0.5, wide = 1 },
	-- from below: up on the toes, back on stiff legs
	heels  = { secs = {0.4, 0.75}, speed = {65, 105}, way = {165, 180}, both = true, along = false, lean = 0.2, bend = -0.2, sway = 0.12, wild = 0.9, high = 0.5 },
	-- all but down on one knee, and up again
	kneedip = { secs = {0.55, 0.95}, speed = {10, 32}, way = {0, 40}, both = true, sag = {13, 18}, bend = 0.3, sway = 0.1, wild = 0.45, wide = 5 },
	-- rubber legs: every step comes down somewhere else
	noodle = { secs = {0.7, 1.4}, speed = {38, 70}, way = {0, 60}, both = true, wander = 110, weave = {35, 70}, freq = {4, 6.5}, sag = {5, 9}, sway = 0.24, wild = 0.6, wide = 4 },
	-- pattering after their own weight on short quick steps
	patter = { secs = {0.45, 0.95}, speed = {95, 135}, way = {0, 18}, both = true, wander = 45, weave = {10, 26}, freq = {5, 8}, lean = 0.2, sag = {1, 4}, bend = 0.1, wild = 0.75, high = 0.4, face = true, pulse = 0.2, after = { "hold", "kneedip", "skid" } },
	-- it goes too fast: the heels dug in, hanging back against it
	skid   = { secs = {0.35, 0.7}, speed = {12, 34}, way = {0, 20}, both = true, lean = -0.2, sag = {5, 9}, sway = 0.16, wild = 1, wide = 6, after = { "wobble", "sidestep" } },
	-- all but on all fours and running to get up from under it
	scramble = { secs = {0.5, 0.95}, speed = {95, 145}, way = {0, 14}, both = true, wander = 30, lean = 0.26, sag = {8, 13}, bend = 0.4, sway = 0.08, wild = 0.5, high = 1.5, face = true, pulse = 0.25, after = { "hold", "drift", "patter" } },
	-- on the spot, round the middle, the knees give and hold in turn
	wobble = { secs = {0.7, 1.4}, speed = {12, 32}, way = {0, 180}, both = true, wander = 110, spin = {25, 70}, sag = {3, 8}, sway = 0.36, wild = 0.75, wide = 4, pulse = 0.4 },
	-- two or three quick ones to the side, the shoulders ahead of the hips
	sidestep = { secs = {0.4, 0.8}, speed = {78, 118}, way = {78, 102}, both = true, lean = 0.26, sag = {2, 6}, sway = 0.08, wild = 0.8, high = 1.2, wide = 2, after = { "wobble", "back", "drift" } },
	-- running backwards after their own shoulders
	backpedal = { secs = {0.5, 0.95}, speed = {105, 150}, way = {165, 180}, both = true, wander = 30, lean = 0.22, bend = -0.08, sag = {2, 6}, wild = 1, high = 0.8, pulse = 0.2, after = { "skid", "kneedip", "circle" } },
	-- turns half round to find something to hold on to
	about  = { secs = {0.55, 1.0}, speed = {24, 52}, way = {0, 40}, both = true, spin = {130, 210}, sag = {1, 5}, sway = 0.2, wild = 0.55, wide = 2.5, face = true, after = { "patter", "hold", "veer" } },
	-- got it: feet together, up straight
	settle = { secs = {5, 5}, speed = {0, 0}, way = {0, 0}, wild = 0.15 },
}

SM.Decks = {
	blunt    = { drift = 3, circle = 2, dip = 3, hold = 2, veer = 2, weave = 2, back = 1, kneedip = 1.5, noodle = 1.5, patter = 1.5, wobble = 2, about = 1.5, scramble = 1, sidestep = 1.5 },
	sharp    = { back = 3, veer = 3, hold = 2, drift = 2, lurch = 1, dip = 1, sidestep = 2, backpedal = 1.5, about = 1 },
	punch    = { hold = 2, dip = 2, drift = 3, circle = 2, veer = 2, back = 1, kneedip = 2, noodle = 2.5, spinout = 1, wobble = 2.5, backpedal = 1.5, sidestep = 1.5, about = 1 },
	kick     = { catch = 4, hunch = 3, totter = 3, scramble = 1.5 },
	side     = { crossing = 4, sidecatch = 3 },
	slope    = { downhill = 4, stagger = 3 },
	stump    = { recoil = 4, hunch = 2 },
	worn     = { buckle = 4, reeling = 4, dip = 1, totter = 1.5, wobble = 2, scramble = 1 },
	drop     = { lurch = 4, veer = 2, back = 2, weave = 1, scramble = 3, patter = 2, skid = 1.5 },
	legs     = { limp = 5, dip = 3, veer = 2, lurch = 1, hold = 1 },
	bullet   = { dip = 3, veer = 2, lurch = 2, hold = 2, drift = 2, back = 1, sidestep = 1.5, wobble = 1.5, about = 1 },
	shove    = { lurch = 2, hold = 3, veer = 2, back = 2, drift = 2, patter = 2.5, backpedal = 2, skid = 1.5, sidestep = 1.5 },
	neck     = { drift = 3, weave = 3, veer = 3, circle = 2.5, back = 2, dip = 1.5, hold = 1.5, lurch = 1.5 },
	fire     = { blaze = 6, whirl = 2, beat = 1.5, lurch = 2, veer = 1.5 },
	neckrun  = { run = 4, weave = 2.5, lurch = 2.5, veer = 1.5, drift = 1 },
}

local function Range(r) return r and rand(r[1], r[2]) or 0 end
local function Dir(yaw) return Angle(0, yaw, 0):Forward() end

local function Pick(deck, last)
	local sum = 0
	for name, w in pairs(deck) do if name ~= last then sum = sum + w end end
	local r = rand(0, sum)
	for name, w in pairs(deck) do
		if name ~= last then
			r = r - w
			if r <= 0 then return name end
		end
	end
	return next(deck)
end

-- start a move now. way: world yaw to go to, else it is picked
function SM.Set(st, name, time, yaw)
	local M = SM.Moves[name]
	if not M then return end
	local face = st.front:Angle().y
	local side = M.both and random(2) == 1 and -1 or 1
	-- not three times to the same side
	if M.both and st.lastSide == side and random() < 0.6 then side = -side end
	st.lastSide = side
	if M.along and st.push then face = st.push:Angle().y end
	local m = {
		name = name, def = M, at = time, till = time + Range(M.secs),
		speed = Range(M.speed), yaw = yaw or face + Range(M.way) * side,
		spin = Range(M.spin) * side, weave = Range(M.weave), freq = M.freq and Range(M.freq) or 3,
		phase = rand(0, 6.28), sag = Range(M.sag), drift = 0,
	}
	if M.limp then
		m.leg = st.weak.L > st.weak.R + 0.1 and "L" or st.weak.R > st.weak.L + 0.1 and "R" or st.limpLeg or (random(2) == 1 and "L" or "R")
		st.limpLeg = m.leg
	end
	st.move = m
	-- one thing leads to another: running after it ends in a dip, digging the heels in ends in a sway
	if M.after and not st.nextMove and not st.neck and random() < 0.6 then st.nextMove = M.after[random(#M.after)] end
	st.moves = (st.moves or 0) + 1
	return m
end

function SM.Begin(st, kind, time)
	st.kind = SM.Decks[kind] and kind or "blunt"
	st.go = Vector(0, 0, 0)
	st.mv = { sag = 0, sway = 0, wild = 0.4, wide = 0, run = 0, high = 0, bend = 0, lean = Vector(0, 0, 0) }
	st.vigor = rand(0.85, 1.15) -- some people are just livelier
	-- the speed they came in with does not vanish: it runs out over the first steps
	st.carry = st.V:LengthSqr() > 80 * 80 and Vector(st.V) or nil
	if st.kind == "fire" then
		st.mv.run, st.mv.wild = 0.6, 1
		st.go = Vector(st.V)
		SM.Set(st, "blaze", time, st.V:Length() > 60 and st.V:Angle().y or nil)
	elseif st.kind == "neckrun" then
		st.mv.run = 1
		st.go = Vector(st.V)
		SM.Set(st, "run", time, st.V:Angle().y)
		st.move.speed = clamp(st.V:Length(), 140, 230)
	elseif st.neck then
		SM.Set(st, Pick(SM.Decks.neck), time)
	else
		SM.Set(st, "reel", time)
	end
end

-- turn round to whoever did it, or to a place
function SM.LookAt(st, ent, time, secs)
	st.look = { ent = ent, from = time + rand(0.15, 0.45), till = time + (secs or rand(0.9, 1.9)) }
end

-- something new hit them: thrown off what they were doing, and on from there
function SM.Hit(st, kind, time)
	if SM.Decks[kind] and not st.neck and not st.fire then st.kind = kind end
	SM.Set(st, "reel", time)
	-- already going: it only cuts into what they were doing
	st.move.till = time + rand(0.14, 0.3)
	if st.flung then
		st.nextMove, st.flung = st.flung, nil
		st.move.till = time + 0.08
	end
end

-- The player has a say in it: the body turns to where they look and the feet follow,
-- and the movement keys push on or hold back. Badly hurt they hardly get it round.
local cvSteer = CreateConVar("hg_stumble_steer", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Players steer their stumble: view turns them, movement keys push on or hold back", 0, 1)
local function Steer(st, dt)
	local ply = st.ply
	local org = IsValid(ply) and ply.organism
	st.steer = nil
	local want = 0
	if org and cvSteer:GetBool() and not st.fire and not ply:IsBot() and not org.otrub then
		local hurt = clamp(((org.pain or 0) - 20) / 60, 0, 1)
		local ctl = (1 - 0.82 * hurt) * (1 - 0.35 * st.daze) * (1 - 0.25 * st.worn) * clamp(org.consciousness or 1, 0.3, 1)
		-- looking down the sights they mean it
		if st.armed and ply:KeyDown(IN_ATTACK2) then ctl = ctl * 1.2 end
		ctl = clamp(ctl, 0.1, 1)
		st.steer = {yaw = ply:EyeAngles().y, ctl = ctl}

		local f = (ply:KeyDown(IN_FORWARD) and 1 or 0) - (ply:KeyDown(IN_BACK) and 1 or 0)
		local l = st.bal and 0 or (ply:KeyDown(IN_MOVELEFT) and 1 or 0) - (ply:KeyDown(IN_MOVERIGHT) and 1 or 0) -- (they keep the balance: sh_balance.lua)
		if f ~= 0 or l ~= 0 then
			local keys = st.front * f + st.left * l
			keys:Normalize()
			st.steer.keys = keys
			-- with the way they are going, or against it
			if st.V:LengthSqr() > 20 * 20 then want = keys:Dot(st.V:GetNormalized()) * (0.5 + 0.5 * ctl) end
		end
	end
	st.haste = (st.haste or 0) + (want - (st.haste or 0)) * Near(dt, 5)
end

function SM.Think(st, time, dt)
	Steer(st, dt)	local m = st.move
	if time >= m.till and not st.fall then
		local deck = SM.Decks[st.kind]
		if st.side and time < st.side.till - 0.3 and not st.neck and not st.fire then deck = SM.Decks.side
		elseif st.worn > 0.3 and not st.neck and not st.fire and random() < st.worn then deck = SM.Decks.worn end
		if st.slopeKick and st.slope and not st.neck and not st.fire then deck = SM.Decks.slope end
		local then_ = st.nextMove
		st.nextMove = nil
		SM.Set(st, then_ or Pick(deck, m.name), time)
		m = st.move
	end
	local M, mv = m.def, st.mv

	-- they get slower as it goes on; blood loss does it faster
	local life = clamp((time - st.startTime) / max(st.endTime - st.startTime, 0.1), 0, 1)
	local energy = st.vigor * (1 - (st.neck and 0.45 or 0.25) * life)

	m.drift = clamp(m.drift + rand(-1, 1) * (M.wander or 0) * 6 * dt, -(M.wander or 0), M.wander or 0)
	local steer, haste = st.steer, st.haste
	m.yaw = m.yaw + (m.drift + m.spin * (steer and 1 - 0.6 * steer.ctl or 1)) * dt
	if steer and not M.carried then
		if steer.keys and m.speed < 30 and m.name ~= "settle" then
			-- all but standing: they go where they want to
			m.yaw = m.yaw + math.AngleDifference(steer.keys:Angle().y, m.yaw) * Near(dt, 3 * steer.ctl)
		else
			-- the way bends round to where they look, or away from it when they go backwards
			local off = math.AngleDifference(steer.yaw, m.yaw)
			if abs(off) > 100 then off = math.AngleDifference(steer.yaw + 180, m.yaw) end
			m.yaw = m.yaw + off * Near(dt, (M.along and 0.9 or 1.7) * steer.ctl)
		end
	end
	-- burning they still run where they mean to, more or less
	if st.fire and IsValid(st.ply) and not M.spin and st.ply:KeyDown(IN_FORWARD) then
		m.yaw = m.yaw + math.AngleDifference(st.ply:EyeAngles().y, m.yaw) * Near(dt, 2.2)
	end

	-- a wall in the way: along it or back off, not on and on into it
	if st.wall and not M.carried then
		local dir = Dir(m.yaw)
		local into = -dir:Dot(st.wall.normal)
		if into > 0.3 then
			st.wallTime = (st.wallTime or 0) + dt
			if st.wallTime > 0.35 then
				local along = st.wall.along * (dir:Dot(st.wall.along) >= 0 and 1 or -1)
				local off = (along + st.wall.normal * rand(0.25, 1)):Angle().y
				m.yaw = m.yaw + math.AngleDifference(off, m.yaw) * Near(dt, 7)
			end
		end
	else
		st.wallTime = max((st.wallTime or 0) - dt, 0)
	end

	local dir = Dir(m.yaw)
	local goal
	if M.carried then
		goal = st.V * 0.55
	else
		local speed = m.speed * energy
		-- nobody falls about at one pace: every step catches some of it and lets it go again
		speed = speed * (1 + (M.pulse or 0.1) * sin((time - m.at) * 7.5 + m.phase))
		if haste > 0 then speed = speed * (1 + 0.35 * haste) + (m.name ~= "settle" and 22 * haste or 0)
		else speed = speed * (1 + 0.5 * haste) end
		goal = dir * speed		if m.weave > 0 then
			goal = goal + Vector(-dir.y, dir.x, 0) * (m.weave * sin((time - m.at) * m.freq + m.phase) * min((time - m.at) * 2, 1))
		end
	end
	local carry = st.carry
	if carry then
		st.carry = carry * exp(-dt * 1.15)
		local left = st.carry:Length()
		if left < 30 or st.settleAt then st.carry = nil
		else
			local way = st.carry / left
			local along = goal:Dot(way)
			if along < left then goal = goal + way * (left - along) end
		end
	end
	if st.teeter then goal = Vector(0, 0, 0) end
	st.go = LerpVector(Near(dt, M.run and 5 or 4), st.go, goal)

	local n = Near(dt, 4.5)
	mv.sag = mv.sag + (m.sag - mv.sag) * n
	mv.sway = mv.sway + ((M.sway or 0.04) - mv.sway) * n
	mv.wild = mv.wild + ((st.teeter and 1 or M.wild or 0.3) - mv.wild) * n
	mv.wide = mv.wide + ((M.wide or 0) + 3.5 * st.worn - mv.wide) * n
	mv.run = mv.run + ((M.run or 0) - mv.run) * Near(dt, 3)
	mv.high = mv.high + ((M.high or 0) - mv.high) * n
	mv.bend = mv.bend + ((M.bend or 0) - mv.bend) * n
	mv.lean = LerpVector(n, mv.lean, dir * (M.lean or 0))
	if m.leg then st.weak[m.leg] = max(st.weak[m.leg], 0.55) end

	-- which way they turn
	st.faceTo = M.face and m.yaw or nil
	local look = st.look
	if look then
		if time > look.till or not IsValid(look.ent) then
			st.look = nil
		elseif time > look.from and mv.run < 0.5 then
			local to = look.ent:GetPos() - st.X
			to.z = 0
			if to:LengthSqr() > 100 then
				st.faceTo = to:Angle().y
				-- keeps going where they were going, only the front comes round
				if M.face then m.yaw = m.yaw + math.AngleDifference(st.faceTo + 180, m.yaw) * Near(dt, 0.8) end
			end
		end
	end
end

function SM.Settle(st, time)
	if st.move.name ~= "settle" then SM.Set(st, "settle", time) st.settleAt = time end
end

---------------------------------------------------------------------------
-- going down: how the hips and the back move on the way to the floor
---------------------------------------------------------------------------
local function Smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- each gives, for u = 0..1: hips above the floor, degrees tipped over, how far the
-- hips travelled. z0 = how high the hips were. All of them start slowly, like
-- anything that tips over, and get faster.
SM.Falls = {
	-- down a wall with the shoulders on it: the knees give, and at the bottom they go over along it
	wall = { secs = {1.3, 1.9}, f = function(u, z0)
		local down = Smooth(u / 0.78)
		return max(z0 + (9 - z0) * down, 8), 9 * Smooth(u / 0.4) + 58 * Smooth((u - 0.68) / 0.32), 11 * Smooth((u - 0.68) / 0.32)
	end },
	-- the knees go first, a moment on them, then forward onto the hands
	knees = { secs = {1.05, 1.55}, f = function(u, z0)
		local a, b = Smooth(u / 0.5), Smooth((u - 0.48) / 0.52)
		return Lerp(b, Lerp(a, z0, 18.5), 7), 14 * a + 70 * b * b, 5 * a + 9 * b
	end },
	-- down on the knees, stays there swaying while it runs out of them, then over
	kneel = { secs = {2.1, 3.6}, f = function(u, z0)
		local a, b = Smooth(u / 0.22), Smooth((u - 0.74) / 0.26)
		return Lerp(b, Lerp(a, z0, 18.5), 7), 7 * a + 5 * sin(u * 13) * a * (1 - b) + 74 * b * b, 4 * a + 9 * b
	end },
	-- over their own feet at speed
	dive = { secs = {0.62, 0.9}, f = function(u, z0)
		local deg = 84 * u ^ 1.8
		local r = math.rad(deg)
		return max(z0 * math.cos(r), 7), deg, z0 * 0.72 * sin(r)
	end },
	-- sits down hard and rolls onto the back
	sit = { secs = {0.95, 1.35}, f = function(u, z0)
		local a, b = Smooth(u / 0.68), Smooth((u - 0.55) / 0.45)
		return Lerp(a, z0, 7), -20 * sin(math.pi * clamp(u / 0.62, 0, 1)) + 78 * b, 12 * a
	end },
	back = { secs = {0.8, 1.1}, f = function(u, z0)
		local deg = 84 * u ^ 1.9
		local r = math.rad(deg)
		return max(z0 * math.cos(r), 7), deg, z0 * 0.6 * sin(r)
	end },
	-- an arm gone: the knees give at once, and from there onto the shoulder that is still whole
	stump = { secs = {0.95, 1.25}, f = function(u, z0)
		local a, b = Smooth(u / 0.42), Smooth((u - 0.36) / 0.64)
		return Lerp(b, Lerp(a, z0, 18), 7), 15 * a + 70 * b ^ 1.5, 3 * a + 9 * b
	end },
	-- a leg gone: nothing there to step on, straight over that side
	topple = { secs = {0.65, 0.85}, f = function(u, z0)
		local deg = 84 * u ^ 1.6
		local r = math.rad(deg)
		return max(z0 * math.cos(r) * (1 - 0.35 * sin(math.pi * u)), 7), deg, z0 * 0.42 * sin(r)
	end },
	-- one leg folds and they go down over that side
	side = { secs = {0.85, 1.25}, f = function(u, z0)
		local deg = 82 * u ^ 1.7
		local r = math.rad(deg)
		return max(z0 * math.cos(r) * (1 - 0.3 * sin(math.pi * u)), 7), deg, z0 * 0.5 * sin(r)
	end },
}

function SM.PickFall(st, dir)
	local f, v = dir:Dot(st.front), st.V:Length()
	local name
	if f > 0.35 then
		name = v > 125 and "dive" or random() < 0.62 and "knees" or "dive"
	elseif f < -0.35 then
		name = v > 100 and "back" or random() < 0.62 and "sit" or "back"
	else
		name = random() < 0.75 and "side" or "knees"
	end
	-- a cut throat, or already half down: slower, on the knees first
	if st.neck and f > -0.6 and v < 110 and random() < (st.crouch and 0.6 or 0.3) then name = "kneel" end
	local F = SM.Falls[name]
	return name, F.f, Range(F.secs)
end
