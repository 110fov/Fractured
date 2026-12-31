-- What a body does on the floor with its throat open. Blood, sounds, screen and
-- the standing part are in autorun/sh_neck_slash.lua, staggering and going down
-- in autorun/server/hg_stumble.lua; this only moves the ragdoll once it lies.
--
-- One pose is worked out for the whole body every tick, from the hips to the
-- fingertips, and handed to sv_body_drive.lua. What goes into it:
--
--   acts     what the body is busy with (ACTS), picked by how much it hurts
--   roll     one turn at a time, always to the other side than the last
--   legs     where each foot should be, seen from the hip (LEG); the knee follows
--   arms     both hands on the throat, unless one is held out to somebody
--   twitch   short jerks on top, tense = shaking, breath = chest and head
--   energy   everything gets slower and weaker as the blood runs out

hg.NeckAnim = hg.NeckAnim or {}
local NA = hg.NeckAnim

local WUP = Vector(0, 0, 1)
local rand, random, sin, cos, abs, max, min = math.Rand, math.random, math.sin, math.cos, math.abs, math.max, math.min
local clamp, exp, pi, rad = math.Clamp, math.exp, math.pi, math.rad

local function Smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
-- starts and stops without any jerk
local function Smoother(x)
	x = clamp(x, 0, 1)
	return x * x * x * (x * (x * 6 - 15) + 10)
end
local function Near(dt, rate) return 1 - exp(-dt * rate) end
local function Flat(v, axis) return v - axis * v:Dot(axis) end

---------------------------------------------------------------------------
-- setup
---------------------------------------------------------------------------
local running = {} -- [ply] = st, driven every tick by the Think hook at the end

function NA.Setup(st, ply, rag)
	local BD = hg.BodyDrive
	local body = BD and BD.Build(rag)
	local old = st.anim
	st.anim = nil
	if not body or not body.parts.head then return false end
	st.anim = {
		rag = rag, body = body, parts = body.parts,
		-- a new ragdoll goes on with what the old one was doing
		phase = old and old.phase or rand(0, 6.28), breath = old and old.breath or 0, shake = 0,
		legW = {}, arch = 0, curl = 0, tense = 0, rate = 0, sit = 0, twist = 0, grab = 0, blend = 0,
		arm = { R = { neck = 1, swim = 0, reach = 0 }, L = { neck = 1, swim = 0, reach = 0 } },
		twitch = {}, nextTwitch = 0, side = old and old.side or (random(2) == 1 and 1 or -1),
		wind = 0, nextWind = CurTime() + rand(5, 9), seed = rand(0, 100),
	}
	return true
end

---------------------------------------------------------------------------
-- acts
---------------------------------------------------------------------------
-- pain: from, to    weight    len: seconds    roll: back / side / over / front
-- legs: blend of LEG    rate: kicks a second
local ACTS = {
	-- on the side around the wound, knees creeping up
	clutch  = { 0, 0.8, weight = 3, len = { 2.2, 3.8 }, roll = "side", legs = { draw = 1 }, curl = 0.8, arch = 0, rate = 0.5 },
	-- on the back, heels dragging along the floor, pushing the body away from it all
	scoot   = { 0, 0.85, weight = 4, len = { 2.6, 4.2 }, roll = "back", legs = { stomp = 1 }, curl = 0.35, arch = 0, rate = 0.85, slide = 75 },
	-- over from one side to the other and back
	roll    = { 0.12, 1, weight = 5, len = { 3.6, 6 }, roll = "over", legs = { draw = 0.6, stomp = 0.4 }, curl = 0.4, arch = 0, rate = 0.8 },
	-- riding a bike that isn't there
	pedal   = { 0.2, 1, weight = 8, len = { 3, 5.2 }, roll = "back", legs = { pedal = 1 }, curl = 0.25, arch = 0, rate = 1.45 },
	-- heels hammering the floor
	stomp   = { 0.32, 1, weight = 4, len = { 2.2, 3.8 }, roll = "back", legs = { stomp = 1 }, curl = 0, arch = 0.35, rate = 1.5 },
	-- one leg pulled in and shot out, again and again
	kick    = { 0.3, 0.95, weight = 3, len = { 1.8, 3 }, roll = "side", legs = { kick = 1 }, curl = 0.35, arch = 0, rate = 1.15 },
	-- up on heels and shoulders, head thrown back
	arch    = { 0.5, 1, weight = 2, len = { 1.2, 2.2 }, roll = "back", legs = { dig = 1 }, curl = 0, arch = 1, rate = 0.6, tense = 0.35 },
	-- knees one way, shoulders the other
	writhe  = { 0.25, 1, weight = 5, len = { 2.4, 4.2 }, roll = "back", legs = { draw = 0.7, pedal = 0.3 }, curl = 0.3, arch = 0.1, rate = 0.8, twist = 1 },
	-- wants to get up, gets halfway and falls back
	situp   = { 0.1, 0.9, weight = 3, len = { 1.7, 2.5 }, roll = "back", legs = { dig = 1 }, curl = 0.2, arch = 0, rate = 0.5, sit = 1 },
	-- too much of it: swimming on dry land
	swim    = { 0.8, 1, weight = 3, len = { 2.6, 4 }, roll = "front", legs = { scissor = 1 }, curl = 0, arch = 0.45, rate = 1.5, swim = true },
	-- everything locks and shakes
	spasm   = { 0.6, 1, weight = 3, len = { 0.6, 1.3 }, roll = "stay", legs = { stiff = 1 }, curl = 0.1, arch = 0.45, rate = 1, tense = 1 },
	-- the hit itself (bullets)
	brace   = { 9, 9, weight = 0, len = { 0.7, 1.3 }, roll = "stay", legs = { stiff = 1 }, curl = 0.1, arch = 0.4, rate = 1, tense = 1, locked = true },
	-- shot: down and the legs go wild
	flail   = { 9, 9, weight = 0, len = { 2.6, 4 }, roll = "back", legs = { pedal = 0.55, stomp = 0.45 }, curl = 0.1, arch = 0.3, rate = 2.1, tense = 0.25 },
}

local function Pick(A, pain, energy)
	local tired = energy < 0.3
	local total, list = 0, {}
	for name, a in pairs(ACTS) do
		if name ~= A.act and name ~= A.before and pain >= a[1] and pain <= a[2] then
			local w = a.weight
			if tired and (a.rate > 1.2 or a.tense or a.sit) then w = w * 0.2 end
			total = total + w
			list[#list + 1] = { name, w }
		end
	end
	local at = rand(0, total)
	for _, v in ipairs(list) do
		at = at - v[2]
		if at <= 0 then return v[1] end
	end
	return "clutch"
end

local ROLL_TO = { back = { 4, 26 }, side = { 62, 84 }, over = { 58, 86 }, front = { 140, 165 } }

local function StartRoll(A, now, to, speed)
	to = A.roll + math.NormalizeAngle(to - A.roll) -- the short way round
	A.rollFrom, A.rollTo, A.rollAt = A.roll, to, now
	A.rollLen = max(abs(to - A.roll) / speed, 0.55)
end

local function NextRoll(A, now, kind, pain, energy)
	local r = ROLL_TO[kind]
	if not r then return end
	A.side = -A.side -- never the same way twice
	StartRoll(A, now, A.side * rand(r[1], r[2]), (62 + 70 * pain) * (0.45 + 0.55 * energy))
	A.rollNext = now + A.rollLen + rand(0.4, 1.2) + (1 - pain) * rand(0.4, 1.2) + (1 - energy) * 1.2
end

local function StartAct(A, now, name, pain, energy)
	local a = ACTS[name]
	A.before, A.act, A.def = A.act, name, a
	A.actAt = now
	A.actUntil = now + rand(a.len[1], a.len[2]) * (1.4 - 0.4 * energy)
	A.kickLeg = random(2)
	NextRoll(A, now, a.roll, pain, energy)
end

---------------------------------------------------------------------------
-- legs: a foot, seen from the hip, in leg lengths: down along the body, out to
-- the front. fz = how much the belly faces the ceiling (1 on the back).
---------------------------------------------------------------------------
local LEG = {}

NA.Leg = LEG -- the burning uses them too (sv_burning_fake.lua)

function LEG.pedal(a) return 0.60 + 0.27 * cos(a), 0.42 + 0.25 * sin(a) end

-- the push goes along the floor, the way back is lifted off it
function LEG.stomp(a, fz)
	local p = (a / (2 * pi)) % 1
	local floor = -0.1 * fz
	if p < 0.38 then return Lerp(Smooth(p / 0.38), 0.40, 0.97), floor end
	local u = Smooth((p - 0.38) / 0.62)
	return Lerp(u, 0.97, 0.40), floor + 0.26 * sin(u * pi)
end

function LEG.draw(a) return 0.52 + 0.14 * sin(a * 0.7), 0.30 + 0.09 * cos(a * 0.7) end
function LEG.dig(a, fz) return 0.55 + 0.05 * sin(a), -0.1 * fz end
function LEG.scissor(a) return 0.88 + 0.05 * cos(a * 2), 0.26 * sin(a) end
function LEG.stiff() return 0.985, 0.03 end

function LEG.kick(a, fz, mine)
	if not mine then return LEG.stomp(a * 0.5, fz) end
	local p = (a / (2 * pi)) % 1
	if p < 0.5 then
		local u = Smooth(p / 0.5)
		return Lerp(u, 0.92, 0.36), Lerp(u, 0.1, 0.36)
	end
	local u = Smooth((p - 0.5) / 0.16)
	return Lerp(u, 0.36, 0.97), Lerp(u, 0.36, 0.14)
end

---------------------------------------------------------------------------
-- twitches, fingers
---------------------------------------------------------------------------
local WHERE = { "R", "L", "R", "L", "head", "torso", "haR", "haL" }
local function Twitch(A, now, name)
	local t = A.twitch[name]
	if not t then return 0 end
	local x = now - t.at
	if x > 0.7 then A.twitch[name] = nil return 0 end
	return t.k * (x < 0.05 and x / 0.05 or exp(-(x - 0.05) * 9))
end
local function NewTwitch(A, now, k)
	A.twitch[WHERE[random(#WHERE)]] = { at = now, k = k * rand(0.5, 1) * (random(2) == 1 and 1 or -1) }
end

-- what the fingers do is drawn by the clients (cl_neck_anim.lua)
local LOOSE, NECK, GRASP, FIST, SPLAY, LIMP = 0, 1, 2, 3, 4, 5
local function Fingers(ply, right, left, pain)
	local v = right * 8 + left
	if ply.hgNeckFingers ~= v then
		ply.hgNeckFingers = v
		ply:SetNWInt("ZC_NeckHands", v)
	end
	pain = math.Round(pain, 1)
	if ply.hgNeckPain ~= pain then
		ply.hgNeckPain = pain
		ply:SetNWFloat("ZC_NeckPain", pain)
	end
end
NA.Fingers = Fingers

-- the victim of a smaller cut keeps some say over their own body
function NA.HasControl(ply, st)
	if not st or not st.fallen or not st.profile or st.out or st.otrubSince then return false end
	if st.profile.name ~= "small" or (st.pain or 0) > 0.72 then return false end
	return st.floorTime ~= nil and CurTime() > st.floorTime + 1
end

-- pain and what is left in the body
local function State(st, org, now)
	local pain = clamp(st.pain or 0.5, 0, 1) * (1 - 0.5 * clamp(org.analgesia or 0, 0, 1))
	local blood = clamp(((org.blood or 5000) - 2400) / 2400, 0, 1)
	local since = now - (st.floorTime or st.fallTime or now)
	local last = st.profile.name == "small" and 26 or 19
	-- the last of it goes quickly
	return pain, blood, since, clamp((0.22 + 0.78 * Smooth(blood * 1.25)) * (1 - 0.7 * Smooth(since / last)), 0.08, 1)
end

---------------------------------------------------------------------------
-- how the body lies: along = hips to chest, front0 = straight up from the floor
---------------------------------------------------------------------------
local function Lie(A, dt)
	local BD, P = hg.BodyDrive, A.parts
	local at, chest = P.pelvis.phys:GetPos(), P.spine.phys:GetPos()
	local along = chest - at
	local n = along:Length()
	if n < 1 then return end
	local upright = abs(along.z) / n
	along.z = 0
	if along:LengthSqr() < 4 then
		-- folded up or standing on its head: go by the hips
		local up = BD.PelvisFrame(A.body)
		along = Vector(up.x, up.y, 0)
		if along:LengthSqr() < 0.01 then along = A.dir or Vector(1, 0, 0) end
	end
	along:Normalize()
	A.dir = A.dir and (A.dir + (along - A.dir) * Near(dt, 5)) or along
	A.dir.z = 0
	if A.dir:LengthSqr() < 0.01 then A.dir = Vector(along) end
	A.dir:Normalize()

	local low = BD.Floor(at.x, at.y, at.z, 4, 60) or BD.Floor(at.x, at.y, at.z, 14, 60)
	if not low then return nil, upright end
	-- stairs and slopes: the back lies on what is under it
	local c = at + A.dir * 12
	local high = BD.Floor(c.x, c.y, at.z, 10, 30) or low
	local slope = clamp((high - low) / 12, -0.7, 0.7)
	A.slope = A.slope and Lerp(Near(dt, 6), A.slope, slope) or slope
	A.floor = A.floor and abs(A.floor - low) < 12 and Lerp(Near(dt, 14), A.floor, low) or low

	local axis = Vector(A.dir.x, A.dir.y, A.slope)
	axis:Normalize()
	local front0 = Flat(WUP, axis)
	front0:Normalize()
	A.flat, A.front0, A.left0 = axis, front0, axis:Cross(front0)
	return at.z - low, upright
end
NA.Lie = Lie

---------------------------------------------------------------------------
-- arms
---------------------------------------------------------------------------
local function DriveArms(A, st, ply, ang, k, now, dt, up, front, left, pain, blood, energy, o)
	local BD, body, P = hg.BodyDrive, A.body, A.parts
	local org = ply.organism
	local pos = body.pos
	local head = LocalToWorld(P.head.off, angle_zero, pos.spine, ang.spine)
	local neck = head - up * 2 + front * 0.9
	local grip = clamp((st.profile.holdGrip or 0.9) * (0.35 + 0.65 * blood) + 0.15, 0.3, 1) * (0.55 + 0.45 * energy)
	local hold = {}

	for i = 1, 2 do
		local key = i == 1 and "R" or "L"
		local w, s = A.arm[key], key == "L" and 1 or -1
		local upper = P["up" .. key]
		local armed = key == "R" and not st.dropped
		local want = o.reach == key and "reach" or o.swim and (key ~= (A.kickLeg == 1 and "R" or "L") or pain > 0.93) and "swim" or "neck"
		for name in pairs(w) do w[name] = Lerp(Near(dt, 6), w[name], name == want and 1 or 0) end

		if upper then
			local shoulder = LocalToWorld(upper.off, angle_zero, pos.spine, ang.spine)
			local len = body.arm
			-- the grip slips on the blood and is taken again
			local slip = max(sin(now * (1.5 + pain) + (key == "L" and 0 or 2.2) + A.seed), 0) ^ 6 * (0.5 + pain)
			local tight = 0.5 + 0.5 * sin(now * 3.1 + s)
			local on = neck + front * (2.9 - 0.4 * tight + 3 * slip) + left * (s * (3.7 + 1.5 * slip)) - up * (1.5 + 2 * slip)
			local a = A.phase * 0.62 + (key == "L" and pi or 0)
			local stroke = shoulder + up * (len * (0.28 + 0.62 * cos(a))) + front * (len * 0.5 * sin(a)) + left * (s * len * (0.34 + 0.2 * sin(a)))
			-- the arm sinks as the strength goes, and is lifted again
			local dir = A.reachDir or up
			local out = shoulder + dir * (len * (0.9 + 0.07 * sin(now * 2.1))) + WUP * (sin(now * 7.3) * 0.7 - 5 * (1 - energy) * (0.5 + 0.5 * sin(now * 1.7))) + left * (sin(now * 9) * 0.7)
			local total = max(w.neck + w.swim + w.reach, 0.01)
			local wrist = (on * w.neck + stroke * w.swim + out * w.reach) / total
			wrist = wrist + front * (3 * Twitch(A, now, "ha" .. key)) + left * (A.tense * 0.6 * sin(A.shake * 1.3 + s))
			if A.floor then wrist.z = max(wrist.z, A.floor + 1.6) end

			-- caught under the body or behind something: out to the side first, then back in
			local hand = P["ha" .. key]
			if hand and w.neck > 0.7 then
				local lost = (hand.phys:GetPos() - wrist):LengthSqr() > 11 * 11
				A.lost = A.lost or {}
				A.lost[key] = lost and (A.lost[key] or 0) + dt or max((A.lost[key] or 0) - dt * 3, 0)
				if A.lost[key] > 0.5 and (A.lost[key] % 0.9) < 0.45 then
					wrist = shoulder + left * (s * len * 0.72) + front * (len * 0.5) + WUP * 3
				end
			end

			local palm, fingers
			if w.reach > 0.5 then
				palm, fingers = Flat(-WUP * 0.4 + dir, dir) + left * (s * -0.3), dir
			else
				palm, fingers = neck - wrist, left * -s + up * 0.45
				if palm:LengthSqr() > 1 then palm:Normalize() end
			end
			fingers:Normalize()
			local pole = left * (s * 0.85) - up * 0.55 + front * (0.2 + 0.3 * w.swim)
			BD.Arm(body, ang, key, shoulder, wrist, pole, palm, fingers)

			local n = (key == "R" and o.armR or key == "L" and o.armL or 0) * (armed and 0 or 1)
			if org[(key == "L" and "larm" or "rarm") .. "amputated"] then n = 0 end
			if w.reach > 0.5 then n = n * (0.45 + 0.55 * energy) else n = n * grip end
			k["up" .. key], k["fo" .. key], k["ha" .. key] = 0.6 * n, 0.65 * n, 0.55 * n
		end
		hold[key] = armed and LOOSE or A.tense > 0.45 and (w.neck > 0.5 and NECK or FIST)
			or w.neck > 0.55 and NECK or w.reach > 0.5 and SPLAY or GRASP
	end
	-- a fresh wound somewhere else takes one hand off the throat (sv_wound_hold.lua)
	if hg.WoundHold then hg.WoundHold.Arms(body, ang, k, { neck = true }) end
	Fingers(ply, hold.R, hold.L, pain)
end

---------------------------------------------------------------------------
-- a bullet through the neck can lock every muscle at once: the body goes stiff,
-- arms drawn up in front of the chest, and tips over the way it stood
-- (after: what it does on the floor then)
---------------------------------------------------------------------------
local LOCKED = { gain = 12, top = 420, spin = 900, push = 6000, up = false, lift = 0.45 }

function NA.Lock(st, dir, secs, after)
	local A = st.anim
	if not A then return end
	local BD = hg.BodyDrive
	local _, front = BD.PelvisFrame(A.body)
	front.z = 0
	if front:LengthSqr() < 0.05 then front = Vector(1, 0, 0) end
	front:Normalize()
	dir = dir and Vector(dir.x, dir.y, 0) or -front
	if dir:LengthSqr() < 0.01 then dir = -front end
	dir:Normalize()
	A.lock = { at = CurTime(), hold = secs or rand(0.25, 0.6), dir = dir, front = front, legs = rand(0.6, 1), after = after }
end

-- Knocked over from the side with the throat open. No two of them alike: stiff as
-- a board onto the shoulder, or the knees go and the body turns in on itself.
-- (the third way, reeling across, is hg_stumble.lua)
local SIDE_ACTS = { "clutch", "kick", "roll", "clutch" }
function NA.SideFall(st, dir, how)
	local A = st.anim
	if not A then return end
	local act = SIDE_ACTS[random(#SIDE_ACTS)]
	if how == "topple" then NA.Lock(st, dir, rand(0.06, 0.2), act) return end
	A.nextAct = act
	local twist = (random(2) == 1 and 1 or -1) * rand(90, 170)
	for name, part in pairs(A.parts) do
		local p = part.phys
		if IsValid(p) then
			local legs = name:find("^th") or name:find("^ca") or name:find("^ft")
			-- the feet stay behind, the shoulders go
			p:AddVelocity(dir * (legs and -10 or name == "pelvis" and 90 or 190) - WUP * 30)
			if name == "spine" or name == "pelvis" then p:AddAngleVelocity(p:WorldToLocalVector(WUP * twist)) end
		end
	end
end

-- kicked while down: what it was doing breaks off, it curls up or rolls over
function NA.Hurt(st, hard)
	local A = st.anim
	if not A or A.lock or not A.act then return end
	A.hurt = hard and "spasm" or random(2) == 1 and "clutch" or "roll"
	A.actUntil = math.min(A.actUntil or 0, CurTime() + 0.08)
end

local function DriveLock(A, st, ply, now, dt, low, pain)
	local BD, body, L = hg.BodyDrive, A.body, A.lock
	local t = now - L.at
	local tip = clamp((t - L.hold) / 0.8, 0, 1) ^ 1.7
	if t > L.hold + 1.5 or (low and low < 12 and t > 0.4) then
		A.lock = nil
		A.nextAct = L.after or "brace"
		return
	end
	A.shake = A.shake + dt * 70
	local tremor = sin(A.shake) * 1.6
	local axis = WUP:Cross(L.dir)
	local up = BD.Turn(WUP, axis, 84 * tip + tremor * 0.4)
	local front = BD.Turn(L.front, axis, 84 * tip)
	local ang, k = {}, {}
	ang.pelvis = BD.PelvisAng(up, front)
	local chest = BD.Turn(up, up:Cross(front), -7)
	ang.spine = BD.SpineAng(chest, Flat(front, chest):GetNormalized())
	local head = BD.Turn(up, up:Cross(front), -16 + tremor)
	ang.head = BD.HeadAng(head, Flat(front, head):GetNormalized())
	BD.Place(body, body.parts.pelvis.phys:GetPos(), ang)
	local left = up:Cross(front)
	local on = Smooth(t / 0.12)
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local th = body.parts["th" .. side]
		if th then
			local hip = LocalToWorld(th.off, angle_zero, body.pos.pelvis, ang.pelvis)
			local toe = (front * 0.75 - up * 0.65):GetNormalized()
			BD.Leg(body, ang, side, hip, hip - up * (body.leg * 0.99) + left * ((i == 1 and -1 or 1) * 1.2), front, left, toe)
		end
		BD.ArmPose(ang, side, chest, front, left, 34 + tremor, 14, 34, 128 - tremor)
		local a = 0.62 * on * ((side == "R" and not st.dropped) and 0.4 or 1)
		k["up" .. side], k["fo" .. side], k["ha" .. side] = a, a, a * 0.8
		k["th" .. side], k["ca" .. side], k["ft" .. side] = 0.55 * on * L.legs, 0.55 * on * L.legs, 0.5 * on
	end
	k.pelvis, k.spine, k.head = 0.5 * on, 0.5 * on, 0.5 * on
	BD.Follow(body, nil, ang, k, dt, LOCKED)
	Fingers(ply, FIST, FIST, pain)
	return true
end

---------------------------------------------------------------------------
-- awake
---------------------------------------------------------------------------
local FLOOR = { gain = 10, top = 230, spin = 620, push = 4600 }
local AIR = { gain = 7, top = 200, spin = 420, push = 3000, neutral = true }

function NA.Awake(ply, st, rag, now, dt)
	local A, org, BD = st.anim, ply.organism, hg.BodyDrive
	if not A or A.rag ~= rag or not BD.Alive(A.body) then return end
	local P, body = A.parts, A.body
	BD.Limp(body, now)

	local pain, blood, since, energy = State(st, org, now)
	-- a second wind now and then, before it runs down again
	if now >= A.nextWind then
		A.wind, A.nextWind = 0.35 * blood, now + rand(5, 9)
	end
	A.wind = max(A.wind - dt * 0.2, 0)
	energy = min(energy + A.wind, 1)

	local low, upright = Lie(A, dt)
	if A.lock and DriveLock(A, st, ply, now, dt, low, pain) then return end

	A.shake = A.shake + dt * 62
	A.breath = A.breath + dt * (0.55 + 0.5 * pain) * (0.5 + 0.5 * energy) * pi * 2
	local breath = sin(A.breath) + 0.35 * sin(A.breath * 2.3 + A.seed)

	------------------------------------------------------------- in the air
	-- Only the pose: hands on the throat, legs looking for the ground. The fall
	-- itself is left to the engine (neutral), at any height and any speed.
	if st.air or not low or low > 21 then
		A.roll, A.act, A.def = nil, nil, nil
		A.blend = 0
		A.phase = A.phase + dt * 1.6 * pi * 2 * (0.4 + 0.6 * energy)
		local up, front, left = BD.SpineFrame(body)
		local pup, pfront, pleft = BD.PelvisFrame(body)
		local ang, k = { pelvis = P.pelvis.phys:GetAngles(), spine = P.spine.phys:GetAngles() }, {}
		BD.Place(body, P.pelvis.phys:GetPos(), ang)
		A.floor = nil
		for i = 1, 2 do
			local side = i == 1 and "R" or "L"
			local th = P["th" .. side]
			if th then
				local hip = LocalToWorld(th.off, angle_zero, body.pos.pelvis, ang.pelvis)
				local s, h = LEG.pedal(A.phase + i * pi)
				BD.Leg(body, ang, side, hip, hip - pup * (s * body.leg) + pfront * (h * body.leg * 0.7), pfront, pleft)
				k["th" .. side], k["ca" .. side] = 0.14, 0.16
			end
		end
		DriveArms(A, st, ply, ang, k, now, dt, up, front, left, pain, blood, energy, { armR = 0.6, armL = 0.6 })
		BD.Follow(body, nil, ang, k, dt, AIR)
		return
	end

	------------------------------------------------------------- what to do
	local _, front = BD.SpineFrame(body)
	local real = math.deg(math.atan2(front:Dot(A.left0), front:Dot(A.front0)))
	if not A.roll then
		A.roll, A.rollLag, A.rollTo = real, real, real
		A.rollAt, A.rollLen, A.rollFrom = now, 1, real
		A.side = real >= 0 and 1 or -1
		A.act = nil
		local first = A.nextAct or st.isBullet and (st.profile.caliber == "light" and "pedal" or "flail") or Pick(A, pain, energy)
		A.nextAct = nil
		StartAct(A, now, first, pain, energy)
		BD.Reset(body)
		A.X = nil
	end
	if now >= A.actUntil then
		local nextAct = A.hurt or Pick(A, pain, energy)
		A.hurt = nil
		if A.act == "brace" and energy > 0.4 then nextAct = "flail" end
		StartAct(A, now, nextAct, pain, energy)
	end
	if A.def.roll ~= "stay" and now >= (A.rollNext or 0) then
		NextRoll(A, now, A.def.roll == "side" and "over" or A.def.roll, pain, energy)
	end
	local was = A.roll
	A.roll = Lerp(Smoother((now - A.rollAt) / A.rollLen), A.rollFrom, A.rollTo)
	-- held back by a wall or someone's foot: wait for the body, don't wind up
	local off = math.NormalizeAngle(A.roll - real)
	if abs(off) > 80 then
		A.roll = real + (off > 0 and 80 or -80)
		StartRoll(A, now, A.rollTo, 70)
	end
	local turned = clamp(math.NormalizeAngle(A.roll - was), -12, 12)

	------------------------------------------------------------- blend to it
	local def = A.def
	local soft = Near(dt, 4.5)
	for name in pairs(LEG) do
		local w = Lerp(soft, A.legW[name] or 0, def.legs[name] or 0)
		A.legW[name] = w > 0.005 and w or nil
	end
	local strong = 0.45 + 0.55 * energy
	A.arch = Lerp(soft, A.arch, def.arch * strong)
	A.curl = Lerp(soft, A.curl, def.curl)
	local t = clamp((now - A.actAt) / max(A.actUntil - A.actAt, 0.1), 0, 1)
	A.sit = Lerp(Near(dt, 6), A.sit, def.sit and sin(min(t * 1.25, 1) * pi) ^ 1.5 * strong or 0)
	A.twist = Lerp(soft, A.twist, def.twist and sin(A.phase * 0.6) * strong or 0)
	A.tense = Lerp(Near(dt, 8), A.tense, (def.tense or 0) * (0.35 + 0.65 * pain) * energy)
	-- the legs run down: slower and slower, never at one steady beat
	local rate = def.rate * (0.6 + 0.4 * pain) * (0.2 + 0.8 * energy)
		* (1 + 0.18 * sin(now * 1.3 + A.seed) + 0.1 * sin(now * 3.1 + A.seed * 2))
	A.rate = Lerp(Near(dt, 3), A.rate, rate)
	A.phase = A.phase + dt * A.rate * pi * 2
	if now >= A.nextTwitch then
		A.nextTwitch = now + rand(0.35, 1.5) / (0.35 + 0.9 * pain)
		NewTwitch(A, now, (0.35 + 0.65 * pain) * strong)
	end

	-- their own keys, when the cut leaves them any strength
	local torsoK, armR, armL, legMul = 1, 1, 1, 1
	if NA.HasControl(ply, st) then
		if ply:KeyDown(IN_USE) or ply:KeyDown(IN_FORWARD) or ply:KeyDown(IN_BACK) or ply:KeyDown(IN_MOVELEFT) or ply:KeyDown(IN_MOVERIGHT) then torsoK, legMul = 0.08, 0.3 end
		if ply:KeyDown(IN_ATTACK2) then armR, torsoK = 0, 0.15 end
		if ply:KeyDown(IN_ATTACK) then armL, torsoK = 0, 0.15 end
	end

	------------------------------------------------------------- hips and chest
	local at = P.pelvis.phys:GetPos()
	A.X = A.X or Vector(at.x, at.y, 0)
	-- turning over carries them sideways, pushing with the heels carries them back
	local slide = (def.slide or 0) * energy * ((A.phase / (2 * pi)) % 0.5 < 0.2 and 1 or 0.1) * max(cos(rad(A.roll)), 0)
	A.X = A.X + A.left0 * (-rad(turned) * 5.5 * torsoK) + A.dir * (slide * dt)
	A.X = A.X + (Vector(at.x, at.y, 0) - A.X) * Near(dt, 7)
	A.rollLag = A.rollLag + math.NormalizeAngle(A.roll - A.rollLag) * Near(dt, 7)

	local shake = A.tense * sin(A.shake)
	local jerk = Twitch(A, now, "torso")
	local axis = A.flat
	local function Belly(deg)
		local r = rad(deg)
		return A.front0 * cos(r) + A.left0 * sin(r)
	end
	local onBack = (Belly(A.roll).z + 1) * 0.5
	-- on the belly there is no room to curl up
	local bend = (A.curl * 26 * onBack - A.arch * (24 - 6 * onBack) + 40 * A.sit * onBack + 3 * breath * (0.4 + 0.6 * energy) + 3 * shake)
	local f = Belly(A.roll + 26 * A.twist + 8 * jerk + 2.5 * shake) -- shoulders lead, hips follow
	local up = axis * cos(rad(bend)) + f * sin(rad(bend))
	local cf = Flat(f, up)
	cf:Normalize()
	local pf0 = Belly(A.rollLag - 30 * A.twist - 4 * jerk)
	local pbend = A.curl * 14 * onBack - A.arch * 14
	local pup = axis * cos(rad(pbend)) + pf0 * sin(rad(pbend))
	-- curling up tips the hips the other way: the seat stays on the floor
	pup = pup - pf0 * (sin(rad(pbend)) * 1.6)
	pup:Normalize()
	local pf = Flat(pf0, pup)
	pf:Normalize()
	local pleft = pup:Cross(pf)

	local ang, k = {}, {}
	ang.pelvis, ang.spine = BD.PelvisAng(pup, pf), BD.SpineAng(up, cf)
	local nod = 14 * A.curl - 24 * A.arch - 8 * max(breath, 0) - 14 * Twitch(A, now, "head") + 12 * A.sit
	local rock = 14 * sin(now * (1.1 + pain) * strong + A.seed) * (0.4 + 0.6 * pain) + 3 * A.tense * sin(A.shake * 0.9)
	local cl = up:Cross(cf)
	local hup = BD.Turn(BD.Turn(up, cl, nod), cf, rock)
	local hf = Flat(BD.Turn(cf, up, rock * 1.6), hup)
	hf:Normalize()
	ang.head = BD.HeadAng(hup, hf)

	local height = 5.2 + 2.6 * abs(sin(rad(A.rollLag))) + 6.5 * max(A.arch - 0.25, 0) * onBack + 0.4 * breath * energy
	local root = Vector(A.X.x, A.X.y, A.floor + height)
	BD.Place(body, root, ang)

	-- comes on softly after the landing, and lets go while they are still upright
	A.blend = min(A.blend + dt / 0.35, 1)
	local lie = 1 - Smooth((upright - 0.6) / 0.35)
	local kt = torsoK * (0.25 + 0.75 * lie) * Smooth(A.blend)
	k.pelvis, k.spine, k.head = 0.34 * kt * (0.5 + 0.5 * energy), 0.36 * kt * (0.5 + 0.5 * energy), 0.4 * kt * (0.4 + 0.6 * energy)

	------------------------------------------------------------- legs
	local fz = clamp(pf.z, -1, 1)
	local kl = clamp((0.35 + 0.65 * energy) * (0.55 + 0.45 * pain) * legMul, 0.06, 1) * Smooth(A.blend) * 0.72
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local th = P["th" .. side]
		if th then
			local s, h, total = 0, 0, 0
			for name, w in pairs(A.legW) do
				local a, b = LEG[name](A.phase + (i == 2 and pi or 0), fz, (i == 2) == (A.kickLeg == 1))
				s, h, total = s + a * w, h + b * w, total + w
			end
			if total > 0.05 then
				s, h = s / total + 0.14 * Twitch(A, now, side), h / total
				-- face down the knees have nowhere to go
				if fz < 0 then s, h = Lerp(-fz, s, max(s, 0.86)), h * (1 + 0.75 * fz) end
				local hip = LocalToWorld(th.off, angle_zero, root, ang.pelvis)
				local m = i == 2 and 1 or -1
				local ankle = hip + (pup * -s + pf * h) * body.leg + pleft * (m * body.leg * (0.05 + 0.05 * (1 - energy)))
				ankle = ankle + pf * (A.tense * 0.6 * sin(A.shake * 1.13 + m))
				ankle.z = max(ankle.z, A.floor + 2.6)
				local lower = (ankle - hip):GetNormalized()
				local ext = clamp(((ankle - hip):Length() / body.leg - 0.45) / 0.5, 0, 1)
				-- toes point when the leg is out, and pull up when it is in
				local toe = (lower * Lerp(ext, 0.15, 0.75) + Flat(pf, lower):GetNormalized()):GetNormalized()
				BD.Leg(body, ang, side, hip, ankle, pf, pleft, toe)
				k["th" .. side], k["ca" .. side], k["ft" .. side] = kl, kl, kl * 0.7
			end
		end
	end

	------------------------------------------------------------- arms
	-- One hand held out to whoever is nearest. Only when there is somebody
	local reach = st.reach
	if not reach and st.floorTime then
		reach = { from = max(now, st.floorTime + rand(1.8, 4)), hand = random(2) == 1 and "R" or "L" }
		reach.to = reach.from + rand(2.4, 4)
		st.reach = reach
	end
	local reaching
	if reach and now >= reach.from then
		if now >= reach.to then
			st.reach = { from = now + rand(3.5, 8), hand = reach.hand == "R" and "L" or "R" }
			st.reach.to = st.reach.from + rand(2.4, 4)
		else
			if reach.go == nil then
				reach.helper = st.findHelper and st.findHelper(ply)
				reach.go = IsValid(reach.helper) and not def.swim and energy > 0.12
				if reach.go and not st.askedHelp and st.sayHelp then st.askedHelp = true st.sayHelp() end
			end
			if reach.go and IsValid(reach.helper) and reach.helper:Alive() then
				local him = IsValid(reach.helper.FakeRagdoll) and reach.helper.FakeRagdoll or reach.helper
				local dir = (him:WorldSpaceCenter() - P.spine.phys:GetPos()):GetNormalized()
				dir.z = max(dir.z, 0.2)
				-- not through their own back
				local behind = dir:Dot(cf)
				if behind < 0 then dir = dir - cf * behind + up * 0.25 end
				dir:Normalize()
				A.reachDir = A.reachDir and (A.reachDir + (dir - A.reachDir) * Near(dt, 5)):GetNormalized() or dir
				reaching = reach.hand
			end
		end
	end
	DriveArms(A, st, ply, ang, k, now, dt, up, cf, cl, pain, blood, energy,
		{ reach = reaching, swim = def.swim, armR = armR * Smooth(A.blend), armL = armL * Smooth(A.blend) })

	-- turned over by hand: only the parts they are not using follow
	BD.Follow(body, root, ang, k, dt, FLOOR)
	BD.Settle(body, dt)
end

---------------------------------------------------------------------------
-- under: a posture that locks and slowly lets go, a few last twitches, nothing
---------------------------------------------------------------------------
local UNDER = { gain = 6, top = 130, spin = 260, push = 2600, up = false, lift = 0.5 }

function NA.Out(ply, st, rag, now, dt, since)
	local A, BD = st.anim, hg.BodyDrive
	if not A or A.rag ~= rag or not BD.Alive(A.body) then return end
	local P, body = A.parts, A.body
	BD.Limp(body, now)

	local o = A.out
	if not o then
		local hard = st.isBullet and 0.75 or 0.25 + 0.45 * (st.sev or 0.5)
		local kinds = { "fencing", "flexed", "straight" }
		o = { kind = not st.air and random() < hard and kinds[random(#kinds)] or "limp", hold = rand(1.1, 2.6), arm = random(2) == 1 and "R" or "L", last = rand(4, 8) }
		A.out = o
		A.lock, A.twitch = nil, {}
		BD.Reset(body)
	end

	local k = (o.kind == "limp" or st.air) and 0 or Smooth(since / 0.4) * (1 - Smooth((since - o.hold) / 1.6))
	A.shake = A.shake + dt * 55
	if k > 0.02 then
		local up, front, left = BD.SpineFrame(body)
		local pup, pf, pleft = BD.PelvisFrame(body)
		local ang, w = { pelvis = P.pelvis.phys:GetAngles(), spine = P.spine.phys:GetAngles() }, {}
		BD.Place(body, P.pelvis.phys:GetPos(), ang)
		local tremor = sin(A.shake) * 1.5 * k
		local turn = o.kind == "fencing" and (o.arm == "L" and 1 or -1) * 32 or 0
		local hup = BD.Turn(up, left, -14 * k + tremor)
		ang.head = BD.HeadAng(hup, Flat(BD.Turn(front, up, turn), hup):GetNormalized())
		w.head = 0.35 * k
		for i = 1, 2 do
			local side = i == 1 and "R" or "L"
			local th = P["th" .. side]
			if th then
				local hip = LocalToWorld(th.off, angle_zero, body.pos.pelvis, ang.pelvis)
				BD.Leg(body, ang, side, hip, hip - pup * (body.leg * 0.98) + pleft * ((i == 2 and 1 or -1) * 1.5), pf, pleft, (pf * 0.5 - pup * 0.86):GetNormalized())
				w["th" .. side], w["ca" .. side], w["ft" .. side] = 0.35 * k, 0.35 * k, 0.3 * k
			end
			if o.kind == "straight" then BD.ArmPose(ang, side, up, front, left, 8, 16, 0, 6 + tremor)
			elseif o.kind == "fencing" and side == o.arm then BD.ArmPose(ang, side, up, front, left, 92 + tremor, 28, 0, 14)
			elseif o.kind == "fencing" then BD.ArmPose(ang, side, up, front, left, 48, 40, 0, 118 + tremor)
			else BD.ArmPose(ang, side, up, front, left, 32, 10, 30, 124 + tremor) end
			w["up" .. side], w["fo" .. side], w["ha" .. side] = 0.42 * k, 0.42 * k, 0.32 * k
		end
		BD.Follow(body, nil, ang, w, dt, UNDER)
	elseif since < o.last and not st.air and now >= A.nextTwitch then
		-- a foot, a hand, less and less
		local fade = 1 - since / o.last
		A.nextTwitch = now + rand(0.5, 1.6) / (0.4 + fade)
		local part = P[({ "ftR", "ftL", "haR", "haL", "caR", "caL" })[random(6)]]
		if part and not part.limp then
			part.phys:Wake()
			part.phys:AddAngleVelocity(Vector(0, 0, rand(120, 260) * fade * (random(2) == 1 and 1 or -1)))
		end
	end
	local f = k > 0.3 and (o.kind == "straight" and SPLAY or FIST) or LIMP
	Fingers(ply, f, f, k > 0.3 and 0.6 or 0)
end

---------------------------------------------------------------------------
-- driven every tick. The neck timer (sh_neck_slash.lua, 33 a second) says who and
-- in which state; steering at that rate was too coarse to move a body with
---------------------------------------------------------------------------
function NA.Run(ply, st, rag, out)
	st.animOut, st.animRag, st.animAt = out, rag, CurTime()
	running[ply] = st
end

local lastError, turn = 0, 0
hook.Add("Think", "hg_neck_anim", function()
	if next(running) == nil then return end
	local now, dt = CurTime(), min(FrameTime(), 0.05)
	if dt <= 0 then return end
	-- (several of them on the floor take turns, each on every other tick over the time of both)
	turn = turn + 1
	local several = next(running, (next(running))) ~= nil
	for ply, st in pairs(running) do
		local rag, A = st.animRag, st.anim
		if not IsValid(ply) or ply.ZC_Neck ~= st or not ply:Alive() or not ply.organism or not IsValid(rag)
			or ply.FakeRagdoll ~= rag or now - st.animAt > 0.15 then
			running[ply] = nil
		elseif several and A and not A.owed and not A.lock and not st.air and (A.blend or 0) >= 1 and (ply:EntIndex() + turn) % 2 == 0 then
			A.owed = dt
		elseif not (hg.IsStumbling and hg.IsStumbling(ply)) then
			local ok, err
			local dt = min(dt + (A and A.owed or 0), 0.05)
			if A then A.body.twice, A.owed = A.owed ~= nil, nil end
			if st.animOut then ok, err = pcall(NA.Out, ply, st, rag, now, dt, now - (st.otrubSince or now))
			else ok, err = pcall(NA.Awake, ply, st, rag, now, dt) end
			if not ok and now > lastError then
				lastError = now + 5
				ErrorNoHalt("[neckslash] " .. tostring(err) .. "\n")
			end
		end
	end
end)