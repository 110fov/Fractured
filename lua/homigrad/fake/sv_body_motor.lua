-- Muscles for a body that is out of its owner's control: stiffening, seizures,
-- tasers, headshots, beheadings.
--
-- Nothing is locked and nothing is shoved with random forces. Every joint has a
-- strength (tone, 0..1) and is steered towards an angle seen from the part it
-- hangs on. A stiff arm still sags a little, gives way when somebody bends it and
-- comes back, and the body as a whole falls and rolls like any other.
-- (The old stiffening tied every bone to the hips with a ball socket. That is
-- what made people freeze like a plank.)
--
-- hg.Motor.Start(rag, name, data)    a program from PROG below
-- hg.Motor.Hold(rag, data)           tense up in the pose the body has right now
-- hg.Motor.Release(rag, seconds)     let go of that slowly
-- hg.Motor.Stop(rag, seconds)        end whatever runs
-- hg.Motor.Busy(rag, prio)           is something of at least this rank running
--
-- hg_motor_test <program> [player]   admins, see the bottom of the file
--
-- Bone axes, the same on every ValveBiped model:
--   pelvis X left, Y up, Z front   spine X up, Y front, Z left
--   head X up, Z right             limbs X along the bone, Z the hinge
--   hand X fingers, -Y palm

hg = hg or {}
hg.Motor = hg.Motor or {}
local M = hg.Motor
M.list = M.list or {}
local list = M.list

local IsValid, CurTime = IsValid, CurTime
local rand, random, sin, cos, clamp, exp, pi = math.Rand, math.random, math.sin, math.cos, math.Clamp, math.exp, math.pi
local min, max = math.min, math.max
local ZERO, WUP = Vector(0, 0, 0), Vector(0, 0, 1)
local TAU = pi * 2

local function Smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function Near(dt, rate) return 1 - exp(-dt * rate) end
local function Flat(v, axis) return v - axis * v:Dot(axis) end
-- one muscle jerk: pulls quickly, lets go slower. p runs 0..1
local function Jerk(p)
	p = p % 1
	if p < 0.2 then return Smooth(p / 0.2) end
	local x = 1 - (p - 0.2) / 0.8
	return x * x
end

---------------------------------------------------------------------------
-- parts
---------------------------------------------------------------------------
-- which strength moves which part, and how much of it
local GROUP = {
	spine = { "kT", 1 }, head = { "kH", 1 },
	upR = { "kAR", 1 }, foR = { "kAR", 0.95 }, haR = { "kAR", 0.7 },
	upL = { "kAL", 1 }, foL = { "kAL", 0.95 }, haL = { "kAL", 0.7 },
	thR = { "kLR", 1 }, caR = { "kLR", 0.95 }, ftR = { "kLR", 0.7 },
	thL = { "kLL", 1 }, caL = { "kLL", 0.95 }, ftL = { "kLL", 0.7 },
}

local function GetBody(rag)
	local body = hg.BodyDrive and hg.BodyDrive.Build(rag)
	if not body then return end
	for _, part in pairs(body.parts) do
		part.seed = rand(0, 100)
		part.bone = rag:GetBoneName(rag:TranslatePhysBoneToBone(part.id))
	end
	return body
end
---------------------------------------------------------------------------
-- steering
---------------------------------------------------------------------------
local delta = Matrix()

-- turn a part towards an angle; the motion of the part it hangs on is not
-- resisted. Returns how far off it is, in degrees.
local function AngTo(part, ang, gain, top, k)
	local p = part.phys
	local _, d = WorldToLocal(ZERO, ang, ZERO, p:GetAngles())
	delta:Identity()
	delta:SetAngles(d)
	local turn = math.acos(clamp((delta:GetField(1, 1) + delta:GetField(2, 2) + delta:GetField(3, 3) - 1) / 2, -1, 1))
	local off = math.deg(turn)
	if part.limp or k <= 0.002 then return off end

	local want = Vector(0, 0, 0)
	if turn > 0.004 then
		local axis = Vector(delta:GetField(3, 2) - delta:GetField(2, 3), delta:GetField(1, 3) - delta:GetField(3, 1),
			delta:GetField(2, 1) - delta:GetField(1, 2))
		if axis:LengthSqr() > 1e-8 then
			axis:Normalize()
			want = axis * math.min(off * gain, top)
		end
	end
	local parent = part.up
	if parent then
		local pp = parent.phys
		local spin = pp:LocalToWorldVector(pp:GetAngleVelocity())
		local n = spin:Length()
		if n > 400 then spin = spin * (400 / n) end
		want = want + p:WorldToLocalVector(spin)
	end
	p:Wake()
	p:AddAngleVelocity((want - p:GetAngleVelocity()) * math.min(k, 0.85))
	return off
end
M.AngTo = AngTo

local function SpineFrame(part)
	local a = part.phys:GetAngles()
	return a:Forward(), -a:Right(), a:Up() -- up, front, left
end
local function PelvisFrame(part)
	local a = part.phys:GetAngles()
	return -a:Right(), a:Up(), a:Forward()
end

---------------------------------------------------------------------------
-- a pose, in degrees
---------------------------------------------------------------------------
-- sf sl st   chest: forward, to the left, turned left       hf hl ht  head
-- per side (R / L at the end):
--   a arm raised forward (180 = overhead)  o out to the side  r elbow turned out (-) or
--   across the chest (+)  e elbow bent  p palm turned down  w wrist bent to the palm
--   h hip bent  q leg out  b knee bent  t toes pointed
-- kT kH kAR kAL kLR kLL   strength of torso, head, arms, legs
local REST = {
	sf = 4, sl = 0, st = 0, hf = 4, hl = 0, ht = 0,
	aR = 12, oR = 10, rR = 8, eR = 22, pR = 0, wR = 8, aL = 12, oL = 10, rL = 8, eL = 22, pL = 0, wL = 8,
	hR = 10, qR = 5, bR = 16, tR = 25, hL = 10, qL = 5, bL = 16, tL = 25,
	kT = 0, kH = 0, kAR = 0, kAL = 0, kLR = 0, kLL = 0,
}
M.Rest = REST

local function RotAbout(v, axis, deg)
	local r = math.rad(deg)
	local c, s = cos(r), sin(r)
	return v * c + axis:Cross(v) * s + axis * (axis:Dot(v) * (1 - c))
end

-- collected here, then the whole body is moved at once (sv_body_drive.lua): limbs
-- steered one by one only fight each other through the joints
local function Steer(m, key, ang, k)
	if not m.parts[key] then return end
	m.ang[key], m.k[key] = ang, k
end

local function Strength(m, v, key)
	local g = GROUP[key]
	local tone = clamp(v[g[1]] or 0, 0, 1) * g[2] * m.fade
	if tone < 0.02 then return 0 end
	return 0.05 + 0.6 * tone
end

-- A body that trembles on the floor creeps round: every little push of an arm or a heel
-- finds more hold one way than the other. What it turns and slides as a whole is taken out
-- of it, and it goes back to how it lay. Being kicked, dragged or thrown is not touched.
local STILL = { fence = 1, decort = 1, decereb = 1, tuck = 1, clutch = 0.8, seizure = 0.5, spent = 1, gone = 1, hold = 1 }
local function Still(m, now, dt)
	local much = STILL[m.name]
	if not much or m.falling then m.rag.hgLay = nil return end
	if now - m.start < 0.8 and not m.rag.hgLay then return end
	-- (between two waves nothing holds it: a lie of long ago does not count)
	if m.rag.hgLay and now - (m.rag.hgLayAt or 0) > 12 then m.rag.hgLay = nil end
	m.rag.hgLayAt = now
	local mass, x, y, vx, vy = 0, 0, 0, 0, 0
	for _, part in pairs(m.parts) do
		local p = part.phys
		local kg, at, v = p:GetMass(), p:GetPos(), p:GetVelocity()
		mass, x, y = mass + kg, x + at.x * kg, y + at.y * kg
		vx, vy = vx + v.x * kg, vy + v.y * kg
	end
	x, y, vx, vy = x / mass, y / mass, vx / mass, vy / mass
	local turn, wide = 0, 0
	for _, part in pairs(m.parts) do
		local p = part.phys
		local kg, at, v = p:GetMass(), p:GetPos(), p:GetVelocity()
		local rx, ry = at.x - x, at.y - y
		turn = turn + kg * (rx * (v.y - vy) - ry * (v.x - vx))
		wide = wide + kg * (rx * rx + ry * ry)
	end
	if wide < mass * 30 then m.rag.hgLay = nil return end -- stood on end
	turn = turn / wide -- radians a second
	local held = m.rag:IsPlayerHolding() or IsValid(m.rag.hgHeldBy) or (m.rag.hgStillOff or 0) > now
	if held or math.abs(turn) > 1.6 or vx * vx + vy * vy > 55 * 55 or math.abs(m.parts.pelvis.phys:GetVelocity().z) > 70 then m.rag.hgLay = nil return end
	local from = m.parts.pelvis.phys:GetPos()
	local to = m.parts[m.parts.head and "head" or "spine"].phys:GetPos()
	local yaw = math.deg(math.atan2(to.y - from.y, to.x - from.x))
	local lay = m.rag.hgLay
	if not lay then m.rag.hgLay = { yaw, x, y } return end
	local off = math.AngleDifference(lay[1], yaw)
	-- (a head that only turns, or a body somebody has pulled round: this is how it lies now)
	if math.abs(off) > 25 or (lay[2] - x) ^ 2 + (lay[3] - y) ^ 2 > 144 then m.rag.hgLay = nil return end
	local back = math.rad(clamp(off * 1.5, -14, 14)) - turn
	local dx, dy = clamp((lay[2] - x) * 2, -6, 6) - vx, clamp((lay[3] - y) * 2, -6, 6) - vy
	back, dx, dy = back * much, dx * much, dy * much
	for _, part in pairs(m.parts) do
		local p = part.phys
		local at = p:GetPos()
		p:AddVelocity(Vector(dx - back * (at.y - y), dy + back * (at.x - x), 0))
	end
end

local function ApplyPose(m, v, dt)
	local P = m.parts
	local pu, pf, pl = PelvisFrame(P.pelvis)
	m.ang, m.k = {}, {}
	if m.hips then
		m.ang.pelvis, m.k.pelvis = m.hips, m.hipsK * m.fade
		local a = m.hips
		pu, pf, pl = -a:Right(), a:Up(), a:Forward()
	else
		m.ang.pelvis = P.pelvis.phys:GetAngles()
	end
	local u, f, l = SpineFrame(P.spine)

	local k = Strength(m, v, "spine")
	if k > 0 then
		u = RotAbout(RotAbout(pu, pl, v.sf), pf, -v.sl)
		l = Flat(RotAbout(pl, pu, v.st), u) l:Normalize()
		f = l:Cross(u)
		Steer(m, "spine", u:AngleEx(l), k * 0.8, dt)
	else
		m.ang.spine = P.spine.phys:GetAngles()
	end

	k = P.head and Strength(m, v, "head") or 0
	if k > 0 then
		local hu = RotAbout(RotAbout(u, l, v.hf), f, -v.hl)
		local hl = Flat(RotAbout(l, u, v.ht), hu) hl:Normalize()
		Steer(m, "head", hu:AngleEx(-hl), k * 0.7, dt)
	end

	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local s = i == 1 and -1 or 1

		k = P["up" .. side] and Strength(m, v, "up" .. side) or 0
		if k > 0 then
			local a, o = math.rad(v["a" .. side]), math.rad(v["o" .. side])
			local out = l * s
			local swing = u * sin(a) + f * cos(a) -- where the arm goes when it is raised
			local upper = (f * sin(a) - u * cos(a)) * cos(o) + out * sin(o)
			local inward = Flat(-out, upper)
			if inward:LengthSqr() < 0.01 then inward = Flat(-u, upper) end
			inward:Normalize()
			local r = math.rad(v["r" .. side])
			local bend = Flat(swing, upper)
			if bend:LengthSqr() < 0.01 then bend = Flat(f, upper) end
			bend:Normalize()
			bend = bend * cos(r) + inward * sin(r)
			bend = Flat(bend, upper) bend:Normalize()
			local e = math.rad(clamp(v["e" .. side], 1, 150))
			local fore = upper * cos(e) + bend * sin(e)
			local hinge = bend:Cross(upper) hinge:Normalize()
			Steer(m, "up" .. side, upper:AngleEx(hinge), k, dt)
			if P["fo" .. side] then Steer(m, "fo" .. side, fore:AngleEx(hinge), Strength(m, v, "fo" .. side), dt) end
			if P["ha" .. side] then
				local p, w = math.rad(v["p" .. side]), math.rad(v["w" .. side])
				local over = bend * cos(e) - upper * sin(e)
				local palm = hinge * (-s * cos(p)) - over * sin(p)
				local fingers = fore * cos(w) + palm * sin(w)
				palm = palm * cos(w) - fore * sin(w)
				Steer(m, "ha" .. side, fingers:AngleEx(fingers:Cross(-palm)), Strength(m, v, "ha" .. side), dt)
			end
		end

		k = P["th" .. side] and Strength(m, v, "th" .. side) or 0
		if k > 0 then
			local h, q, b = math.rad(v["h" .. side]), math.rad(v["q" .. side]), math.rad(clamp(v["b" .. side], 0, 145))
			local thigh = (pf * sin(h) - pu * cos(h)) * cos(q) + pl * (s * sin(q))
			local fwd = Flat(pu * sin(h) + pf * cos(h), thigh) fwd:Normalize()
			local calf = thigh * cos(b) - fwd * sin(b)
			local hinge = Flat(pl, thigh) hinge:Normalize()
			Steer(m, "th" .. side, thigh:AngleEx(hinge), k, dt)
			hinge = Flat(pl, calf) hinge:Normalize()
			if P["ca" .. side] then Steer(m, "ca" .. side, calf:AngleEx(hinge), Strength(m, v, "ca" .. side), dt) end
			if P["ft" .. side] then
				local t = math.rad(v["t" .. side])
				local toe = calf:Cross(hinge) * cos(t) + calf * sin(t)
				hinge = Flat(pl, toe) hinge:Normalize()
				Steer(m, "ft" .. side, toe:AngleEx(hinge), Strength(m, v, "ft" .. side), dt)
			end
		end
	end

	-- muscles only push one part of the body off another: neutral takes out
	-- whatever would move it as a whole
	local o = m.drive
	o.gain, o.top, o.spin = m.gain or 11, 420, m.top or 620
	hg.BodyDrive.Follow(m.body, nil, m.ang, m.k, dt, o)
	if hg.BodyDrive.Settle and not m.falling then hg.BodyDrive.Settle(m.body, dt) end
end

---------------------------------------------------------------------------
-- helpers for the programs
---------------------------------------------------------------------------
local function Set(w, side, t)
	for key, v in pairs(t) do w[key .. side] = v end
end
local function Both(w, t) Set(w, "R", t) Set(w, "L", t) end
local function Tone(w, v)
	w.kT, w.kH, w.kAR, w.kAL, w.kLR, w.kLL = v, v, v, v, v, v
end
local function Other(side) return side == "R" and "L" or "R" end
local function Fist(m, on)
	local v = on and 1 or 0
	if m.fist == v then return end
	m.fist = v
	if m.rag:GetNWInt("hgPostureClench", 0) ~= v then m.rag:SetNWInt("hgPostureClench", v) end
end
-- slow wandering, -1..1
local function Drift(m, now, rate, n) return 0.6 * sin(now * rate + m.seed + n * 1.7) + 0.4 * sin(now * rate * 2.13 + m.seed * 2 + n) end

-- lying bodies may twist and kick, but they don't slide across the room
local function Settle(m, dt, rate)
	for i = 1, 2 do
		local part = m.parts[i == 1 and "pelvis" or "spine"]
		local v = part.phys:GetVelocity()
		if v:LengthSqr() < 200 * 200 and v.z > -120 then
			local keep = exp(-dt * rate)
			part.phys:SetVelocity(Vector(v.x * keep, v.y * keep, math.min(v.z, 45)))
		end
	end
end

local function FloorUnder(m)
	local at = m.parts.pelvis.phys:GetPos()
	local tr = util.TraceLine({ start = at, endpos = at - WUP * 90, filter = { m.rag, m.rag.ply }, mask = MASK_PLAYERSOLID })
	return tr.Hit and at.z - tr.HitPos.z or nil
end

---------------------------------------------------------------------------
-- programs: PROG[name] = function(m, t, now, dt, w, add)
--   m: state, m.data what Start was given    t: seconds since it began
--   w: the pose to go to (starts as REST every time)    add: put on top, not smoothed
---------------------------------------------------------------------------
local PROG, PRIO, INIT = {}, {}, {}
M.Programs, M.Prio, M.Init = PROG, PRIO, INIT
M.Tools = { Set = Set, Both = Both, Tone = Tone, Other = Other, Fist = Fist, Drift = Drift, Settle = Settle, Jerk = Jerk, Smooth = Smooth, Near = Near }

-- tense in the pose it has -------------------------------------------------
PRIO.hold = 2
local HOLD_MUL = { spine = 0.8, head = 0.55, haR = 0.45, haL = 0.45, foR = 0.85, foL = 0.85, caR = 0.9, caL = 0.9, ftR = 0.6, ftL = 0.6 }

local function Capture(m)
	for _, part in pairs(m.parts) do
		if part.up then
			local _, rel = WorldToLocal(ZERO, part.phys:GetAngles(), ZERO, part.up.phys:GetAngles())
			part.rel = rel
		end
	end
end
INIT.hold = Capture

-- (held on every other tick: as firm as on both of them)
local function Firm(m, k) return m.body.twice and 1 - (1 - math.min(k, 1)) ^ 2 or k end
local function HoldStep(m, now, dt)
	local data = m.data
	-- a corpse that has come to rest is left alone until something moves it
	if data.corpse then
		if m.idle then
			local moving = false
			if now >= (m.nextLook or 0) then
				m.nextLook = now + 0.15
				for _, part in pairs(m.parts) do
					if part.phys:GetVelocity():LengthSqr() > 14 * 14 then moving = true break end
				end
			end
			if not moving then return end
			m.idle, m.quiet = nil, nil
		else
			local quiet = true
			for _, part in pairs(m.parts) do
				if part.phys:GetVelocity():LengthSqr() > 7 * 7 then quiet = false break end
			end
			if not quiet or m.fade < 1 then
				m.quiet = nil
			else
				m.quiet = m.quiet or now
				if now - m.quiet > 2.5 then
					Capture(m)
					m.idle = true
					return
				end
			end
		end
	end

	local tones = data.tones
	local tone = (data.tone or 0.6) * m.fade
	local shiver = data.corpse and 0 or (data.tremor or 0.6)
	for key, part in pairs(m.parts) do
		if tones and part.rel then
			-- a dead joint (sv_rigor.lua): sets in the place it has, lets go for good when it is forced
			local set = (tones[key] or 0) * m.fade
			if set < 0.04 or part.limp then
				local _, is = WorldToLocal(ZERO, part.phys:GetAngles(), ZERO, part.up.phys:GetAngles())
				part.rel, part.forced = is, nil
			else
				local _, ang = LocalToWorld(ZERO, part.rel, ZERO, part.up.phys:GetAngles())
				local far = AngTo(part, ang, 13, 420, Firm(m, 0.05 + 0.78 * set))
				local most = 16 + 26 * set
				if far > most then
					part.forced = (part.forced or 0) + dt
					if part.forced > 0.3 then
						part.forced = nil
						if data.broke then data.broke(m.rag, key) end
					end
				elseif part.forced then
					part.forced = part.forced > dt and part.forced - dt or nil
				end
				-- not set yet: it creeps along with the weight that pulls on it
				if set < 0.75 then
					local _, is = WorldToLocal(ZERO, part.phys:GetAngles(), ZERO, part.up.phys:GetAngles())
					part.rel = LerpAngle(Near(dt, 2.2 * (1 - set / 0.75)), part.rel, is)
				end
			end
		elseif part.rel and (not data.bones or data.bones[part.bone]) then
			-- no muscle pulls evenly: each one swells and slackens at its own pace
			local k = tone * (HOLD_MUL[key] or 1) * (0.84 + 0.16 * sin(now * 0.9 + part.seed))
			local rel = part.rel
			if shiver > 0 then
				rel = Angle(rel)
				rel.p = rel.p + shiver * sin(now * 51 + part.seed)
				rel.y = rel.y + shiver * sin(now * 44 + part.seed * 2)
			end
			local _, ang = LocalToWorld(ZERO, rel, ZERO, part.up.phys:GetAngles())
			-- bent by force it gives way and stays a little where it was put
			local yield = part.bent and part.bent > 28
			part.bent = AngTo(part, ang, 8, 260, Firm(m, (0.04 + 0.5 * k) * (yield and 0.45 or 1)))
			if yield then
				local _, is = WorldToLocal(ZERO, part.phys:GetAngles(), ZERO, part.up.phys:GetAngles())
				part.rel = LerpAngle(Near(dt, 1.6), part.rel, is)
			end
		end
	end
end

-- dying nerves --------------------------------------------------------------
-- single jerks, further and further apart
PRIO.twitch = 1
PROG.twitch = function(m, t, now, dt, w, add)
	local left = 1 - clamp(t / m.dur, 0, 1)
	m.rate = 2
	Tone(w, 0.1 * left)
	if now >= (m.nextJerk or 0) then
		m.nextJerk = now + rand(0.25, 1.1) / (0.25 + 0.75 * left)
		m.jerkAt, m.jerkSide, m.jerkWhat = now, random(2) == 1 and "R" or "L", random(4)
	end
	local x = m.jerkAt and (now - m.jerkAt) / 0.38 or 1
	if x < 1 then
		local j, s = Jerk(x) * (0.35 + 0.65 * left), m.jerkSide
		if m.jerkWhat == 1 then
			w["kL" .. s] = 0.5
			add["h" .. s], add["b" .. s] = 16 * j, 24 * j
		elseif m.jerkWhat == 2 then
			w["kA" .. s] = 0.45
			add["e" .. s], add["w" .. s], add["a" .. s] = 26 * j, 20 * j, 10 * j
		elseif m.jerkWhat == 3 then
			w["kL" .. s] = 0.35
			add["t" .. s] = 30 * j
		else
			w.kT, w.kH = 0.35, 0.3
			add.sf, add.hf = 8 * j, -10 * j
		end
	end
	Settle(m, dt, 3)
end

-- a dog dreaming of a hunt: quick little runs with the legs, the hands flick
-- along, then nothing, then another run
PRIO.dog = 1
PROG.dog = function(m, t, now, dt, w, add)
	local left = m.data.fade and 1 - clamp(t / m.dur, 0, 1) or 1
	m.rate = 5
	if not m.runEnds or now >= m.runEnds + m.rest then
		m.runAt, m.runEnds = now, now + rand(0.7, 2.6)
		m.rest = rand(0.35, 1.8) * (2 - left)
		m.runRate, m.runPow = rand(3, 4.6), rand(0.55, 1)
		if not m.lead or random(3) == 1 then m.lead = random(2) == 1 and "R" or "L" end
	end
	local run = now < m.runEnds and Smooth((now - m.runAt) / 0.18) * Smooth((m.runEnds - now) / 0.3) * m.runPow * (0.35 + 0.65 * left) or 0
	m.phase = (m.phase or 0) + dt * m.runRate * (0.85 + 0.3 * sin(now * 2.3 + m.seed))

	Both(w, { a = 38, o = 12, r = 22, e = 78, w = 34, p = 30, h = 34, b = 58, t = 12, q = 3 })
	w.sf, w.hf = 16, 8
	w.kT, w.kH, w.kAR, w.kAL = 0.16 + 0.12 * run, 0.12 + 0.2 * run, 0.12 + 0.4 * run, 0.12 + 0.4 * run
	w.kLR, w.kLL = 0.14 + 0.55 * run, 0.14 + 0.55 * run
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local mine = side == m.lead
		local p = m.phase + (mine and 0 or 0.45)
		local j = Jerk(p) * run * (mine and 1 or 0.4)
		add["h" .. side] = 24 * j - 6 * run
		add["b" .. side] = 40 * Jerk(p - 0.1) * run * (mine and 1 or 0.4) - 14 * run
		add["t" .. side] = 26 * Jerk(p - 0.25) * run
		local q = Jerk(p * 0.5 + (mine and 0.3 or 0)) * run
		add["w" .. side], add["e" .. side], add["a" .. side] = 24 * q, 11 * q, 5 * q
	end
	add.hf, add.ht = 6 * Jerk(m.phase * 0.5) * run, 5 * sin(now * 6 + m.seed) * run
	Fist(m, true)
	Settle(m, dt, 5)
end

-- the current from a taser ---------------------------------------------------
-- every muscle pulls at once and the stronger one of each pair wins: elbows bent,
-- wrists curled, legs straight, back arched, all of it buzzing
PRIO.tased = 6
INIT.tased = function(m)
	m.style = random(3)
	m.side = random(2) == 1 and "R" or "L"
	m.surgeAt = CurTime()
	m.knee = rand(6, 24)
	-- caught on their feet: they go over stiff, like a board
	local h = FloorUnder(m)
	local up, front = PelvisFrame(m.parts.pelvis)
	if h and h > 28 and h < 60 and up.z > 0.75 then
		front.z = 0
		front:Normalize()
		m.front, m.stay = front, m.data.stay or rand(0.25, 0.6)
		local d = m.data.dir and Vector(m.data.dir.x, m.data.dir.y, 0) or front * (random(3) == 1 and 1 or -1) + WUP:Cross(front) * rand(-0.7, 0.7)
		if d:LengthSqr() < 0.01 then d = front end
		m.over = d:GetNormalized()
	end
end
PROG.tased = function(m, t, now, dt, w, add)
	local pow = m.data.power or 1
	m.rate, m.gain, m.top = 13, 13, 700
	if t > m.dur - 0.9 then
		-- switched off: the strings are cut, a few shocks after it
		m.rate = 6
		Tone(w, 0.08)
		local x = (m.dur - t) / 0.9
		local j = Jerk(t * 2.6) * x
		w.kAR, w.kAL = 0.3 * x, 0.3 * x
		add.eR, add.eL, add.sf = 18 * j, 14 * j, 5 * j
		Fist(m, false)
		return
	end
	if now >= m.surgeAt + 0.55 and random() < dt * 1.5 then m.surgeAt = now end
	local surge = Jerk(clamp((now - m.surgeAt) / 0.55, 0, 0.999))

	Both(w, { h = 6, b = 7, t = 38, q = 4, p = 55, w = 48 })
	if m.style == 1 then
		Both(w, { a = 34, o = 16, r = 42, e = 112 }) -- both fists at the chest
	elseif m.style == 2 then
		Both(w, { a = 14, o = 20, r = 10, e = 34 }) -- arms straight down, off the body
	else
		Set(w, m.side, { a = 42, o = 14, r = 46, e = 118 })
		Set(w, Other(m.side), { a = 8, o = 26, r = 0, e = 24 })
	end
	w.sf, w.hf, w.sl = -11 - 7 * surge, -16 - 8 * surge, (m.side == "R" and -1 or 1) * 6
	-- the knees can't lock for long, so it goes down in a crooked heap
	local give = Smooth((t - 0.6) / 0.6) * (1 - Smooth((t - 2) / 0.8))
	local s = m.side
	w["b" .. s], w["h" .. s] = 7 + m.knee * 2 * give, 6 + m.knee * give
	w["b" .. Other(s)] = 7 + m.knee * give
	Tone(w, 0.62 + 0.25 * surge)
	w.kLR, w.kLL = 0.72, 0.72
	m.hips = nil
	if m.stay then
		local tip = clamp((t - m.stay) / 0.75, 0, 1) ^ 1.8
		local axis = WUP:Cross(m.over)
		local up = RotAbout(WUP, axis, 86 * tip + 1.5 * sin(now * 55))
		m.hips, m.hipsK = hg.BodyDrive.PelvisAng(up, RotAbout(m.front, axis, 86 * tip)), 0.55
		w["b" .. s], w["h" .. s], w["b" .. Other(s)] = 5, 4, 5
		if t > m.stay and not m.pushed then
			m.pushed = true
			for key, much in pairs({ pelvis = 26, spine = 60, head = 70 }) do
				if m.parts[key] then m.parts[key].phys:AddVelocity(m.over * much) end
			end
		end
		if t > m.stay + 1.05 then m.stay = nil end
	end

	local buzz = (2.2 + 2.4 * surge) * pow
	local a, b = sin(now * 57), sin(now * 63 + 1)
	add.eR, add.eL, add.aR, add.aL = buzz * a, buzz * b, buzz * 0.6 * b, buzz * 0.6 * a
	add.bR, add.bL, add.hR, add.hL = buzz * 0.8 * b, buzz * 0.8 * a, buzz * 0.4 * a, buzz * 0.4 * b
	add.sf, add.hf, add.ht = buzz * 0.5 * a, buzz * 0.7 * b, buzz * 0.7 * a
	Fist(m, true)
	if t > 1 then Settle(m, dt, 4) end
end

-- electrocuted -----------------------------------------------------------------
-- 1  on their feet: every muscle shuts at once, up on the toes, shaking, one hand
--    maybe stuck to whatever is live
-- 2  down: stiff like a board, or the knees are torn away, or thrown back by it
-- 3  on the floor: rigid and arched, then the big rhythmic jerks of a seizure, with
--    the current grabbing hold again in between
-- 4  switched off: slack, a few shocks after it
PRIO.electro = 6
local SHOCK = { gain = 13, top = 420, spin = 950, push = 7500 }

INIT.electro = function(m)
	m.live = m.dur - 0.9
	m.side = m.data.grip and "R" or random(2) == 1 and "R" or "L"
	m.style = random(3)
	m.phase, m.surgeAt, m.nextTonic = 0, CurTime(), 0
	local P = m.parts
	local h = FloorUnder(m)
	local up, front = PelvisFrame(P.pelvis)
	front.z = 0
	if not h or h < 9 or h > 62 or up.z < 0.35 or front:LengthSqr() < 0.04 or not (P.ftR and P.ftL and P.caR and P.caL and P.head) then return end
	front:Normalize()
	local at = P.pelvis.phys:GetPos()
	m.front, m.left, m.h0, m.floor, m.at = front, WUP:Cross(front), h, at.z - h, Vector(at.x, at.y, 0)
	m.stay = m.data.stay or rand(0.9, 1.6)
	m.fall = random() < 0.45 and "plank" or random() < 0.6 and "buckle" or "throw"
	m.fallLen = m.fall == "buckle" and rand(0.8, 1.05) or m.fall == "throw" and rand(0.6, 0.75) or rand(0.8, 1)
	local d = m.fall == "throw" and front * -1 + m.left * rand(-0.3, 0.3) or front * (random(3) == 1 and 1 or -1) + m.left * rand(-0.8, 0.8)
	m.over = d:GetNormalized()
	m.feet = {}
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local ank = P["ft" .. side].phys:GetPos()
		m.feet[side] = Vector(ank.x, ank.y, m.floor + m.body.ankle)
	end
	m.own = true
end

local function ShockArms(m, ang, up, front, left, buzz, now, surge)
	local BD = hg.BodyDrive
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local b = buzz * sin(now * 57 + i * 1.9)
		if m.data.grip and side == "R" then
			-- can't let go of it
			BD.ArmPose(ang, side, up, front, left, 58 + b * 0.6, 12, 18, 74 + b)
		elseif m.style == 1 or m.style == 3 and side == m.side then
			BD.ArmPose(ang, side, up, front, left, 40 + 8 * surge + b * 0.6, 24, 42, 122 + b)
		else
			BD.ArmPose(ang, side, up, front, left, 6 + 12 * surge + b * 0.6, 30 + 10 * surge, 0, 26 + b)
		end
	end
end

local function ElectroUp(m, t, now, dt)
	local BD, body, P = hg.BodyDrive, m.body, m.parts
	local pow = m.data.power or 1
	local surge = Jerk(clamp((now - m.surgeAt) / 0.4, 0, 0.999))
	if now >= m.surgeAt + 0.3 and random() < dt * 4 then m.surgeAt, m.jolt = now, rand(-1, 1) end
	local buzz = (2.4 + 2.6 * surge) * pow
	local on = Smooth(t / 0.1)
	local u = clamp((t - m.stay) / m.fallLen, 0, 1)
	-- the legs shoot straight, out of a crouch as well, and up on the toes
	local tall = Lerp(Smooth(t / 0.28), min(m.h0, body.hip), body.hip * 0.99) + 2.2 * Smooth(t / 0.35) * (1 - u)
	local axis = WUP:Cross(m.over)

	-- swaying more and more towards where it is going to go
	local lean = 5 * Smooth(t / m.stay) ^ 2 + 1.2 * sin(now * 4.7 + m.seed) + 0.35 * buzz * sin(now * 49)
	local deg, high, along, knees = lean, tall, 0, 0
	if u > 0 then
		if m.fall == "buckle" then
			knees = Smooth(u / 0.5)
			local b = Smooth((u - 0.42) / 0.58)
			deg = lean + 80 * b * b
			high = Lerp(b, Lerp(knees, tall, 17), 7)
			along = 4 * knees + 10 * b
		else
			deg = Lerp(u, lean, 0) + 86 * u ^ (m.fall == "throw" and 1.5 or 2)
			high = max(tall * cos(math.rad(deg)), 7)
			along = tall * (m.fall == "throw" and 1.15 or 0.85) * sin(math.rad(deg)) + (m.fall == "throw" and 16 * u or 0)
		end
	end
	local root = m.at + m.over * along + WUP * (m.floor + high)
	local up = RotAbout(WUP, axis, deg)
	local front = Flat(RotAbout(m.front, axis, deg), up)
	front:Normalize()
	local left = up:Cross(front)
	-- back hollow, chin up, wrenched to one side by every surge
	local chest = RotAbout(RotAbout(up, left, -9 - 7 * surge), front, (m.jolt or 0) * 7 * surge)
	local cf = Flat(front, chest)
	cf:Normalize()
	local head = RotAbout(chest, chest:Cross(cf), -14 - 9 * surge + buzz * 0.7 * sin(now * 63))
	local hf = Flat(RotAbout(cf, chest, (m.jolt or 0) * 18 * surge), head)
	hf:Normalize()
	local ang, k = { pelvis = BD.PelvisAng(up, front), spine = BD.SpineAng(chest, cf), head = BD.HeadAng(head, hf) }, {}
	BD.Place(body, root, ang)

	local tight = u < 0.85 and 1 or 1 - 0.6 * (u - 0.85) / 0.15
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local hip = LocalToWorld(P["th" .. side].off, angle_zero, root, ang.pelvis)
		local foot = m.feet[side]
		local ank, toe
		if u > 0 and m.fall ~= "buckle" then
			-- in one piece with the rest
			ank = hip - up * (body.leg * 0.985) + left * ((i == 1 and -1 or 1) * 1.5) + front * (0.12 * buzz * sin(now * 53 + i))
			toe = (front * 0.7 - up * 0.7):GetNormalized()
		else
			-- the feet slide in under them
			local under = m.at + m.left * ((i == 1 and -1 or 1) * 4.5)
			foot.x, foot.y = Lerp(Near(dt, 3.5), foot.x, under.x), Lerp(Near(dt, 3.5), foot.y, under.y)
			ank = foot + WUP * (2.4 * Smooth(t / 0.35) + 5 * knees) + m.front * (0.1 * buzz * sin(now * 53 + i))
			toe = (m.front * (0.8 - 0.3 * knees) - WUP * (0.6 + 0.3 * knees)):GetNormalized()
		end
		BD.Leg(body, ang, side, hip, ank, front, left, toe)
		local g = 0.8 * on * tight
		k["th" .. side], k["ca" .. side], k["ft" .. side] = g, g, g
	end
	ShockArms(m, ang, chest, cf, chest:Cross(cf), buzz, now, surge)
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		k["up" .. side], k["fo" .. side], k["ha" .. side] = 0.62 * on, 0.62 * on, 0.45 * on
	end
	k.pelvis, k.spine, k.head = 0.6 * on * tight, 0.6 * on, 0.5 * on
	Fist(m, true)
	BD.Follow(body, root, ang, k, dt, SHOCK)
	return u >= 1 or u > 0.55 and (FloorUnder(m) or 0) < 9
end

PROG.electro = function(m, t, now, dt, w, add)
	local pow = m.data.power or 1
	if m.own then
		if t < m.live and not ElectroUp(m, t, now, dt) then return end
		m.own, m.floorAt, m.fresh = nil, t, true
		hg.BodyDrive.Reset(m.body)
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
	local tonic = m.tonic
	m.phase = m.phase + dt * Lerp(x, 3.9, 2.5) * (1 + 0.15 * sin(now * 3.3 + m.seed))
	local j = Jerk(m.phase) * (1 - tonic) * (0.75 + 0.25 * sin(m.phase * 2.1)) * min(0.75 + 0.2 * pow, 1.15)

	m.rate = 13
	Both(w, { h = 8, b = 14, t = 40, q = 5, p = 50, w = 52, a = 30, o = 18, r = 30, e = 88 })
	if m.style == 2 then Both(w, { a = 12, o = 24, r = 6, e = 42 })
	elseif m.style == 3 then Set(w, Other(m.side), { a = 6, o = 30, r = 0, e = 30 }) end
	w.sf, w.hf, w.sl = -8 - 13 * tonic, -10 - 14 * tonic, (m.side == "R" and -1 or 1) * 6
	-- face down there is no push-up: the arms are caught under the chest, the legs lie flat
	local _, belly = SpineFrame(m.parts.spine)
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
		local jj = Jerk(m.phase - (i == 1 and 0 or 0.07)) / max(Jerk(m.phase), 0.05) * j
		jj = min(jj, 1.2)
		add["e" .. side], add["a" .. side], add["w" .. side] = 58 * jj + buzz * a, 30 * jj + buzz * 0.6 * b, 20 * jj
		add["h" .. side], add["b" .. side], add["t" .. side] = 40 * jj + buzz * 0.4 * b, 66 * jj + buzz * 0.8 * a, -24 * jj
	end
	add.sf, add.hf = 30 * j + buzz * 0.5 * a, 34 * j + buzz * 0.7 * b
	add.ht, add.hl = 12 * sin(m.phase * 3.1 + m.seed) * (1 - tonic) + buzz * 0.6 * a, 6 * sin(m.phase * 2.3) * (1 - tonic)
	Fist(m, true)
	Settle(m, dt, 4)
end

-- burnt, and past feeling it ---------------------------------------------------
-- heat shortens the muscles: elbows, knees and fingers slowly pull in
PRIO.burned = 1
PROG.burned = function(m, t, now, dt, w, add)
	m.rate, m.fadeOut = 0.7, 5
	local x = Smooth(t / 9)
	Both(w, { a = 16 + 34 * x, o = 16 + 10 * x, r = 8 + 24 * x, e = 26 + 76 * x, w = 12 + 38 * x, h = 12 + 24 * x, b = 18 + 40 * x, t = 26 })
	w.sf, w.hf = -4 * x, -8 * x
	w.kT, w.kH = 0.06 + 0.1 * x, 0.06 + 0.1 * x
	w.kAR, w.kAL, w.kLR, w.kLL = 0.08 + 0.2 * x, 0.08 + 0.2 * x, 0.06 + 0.15 * x, 0.06 + 0.15 * x
	-- a last few jerks, further and further apart
	if t < 8 then
		if now >= (m.nextJerk or 0) then
			m.nextJerk = now + rand(0.4, 1.2) * (1 + t * 0.4)
			m.jerkAt, m.jerkSide, m.jerkLeg = now, random(2) == 1 and "R" or "L", random(2) == 1
		end
		local j = Jerk(clamp((now - m.jerkAt) / 0.42, 0, 0.999)) * (1 - t / 8)
		local s = m.jerkSide
		if m.jerkLeg then
			w["kL" .. s] = 0.4
			add["h" .. s], add["b" .. s] = 16 * j, 26 * j
		else
			w["kA" .. s] = 0.4
			add["e" .. s], add["a" .. s] = 26 * j, 14 * j
		end
	end
	Fist(m, x > 0.35)
	Settle(m, dt, 4)
end

-- shot through the head on their feet -----------------------------------------
-- fold: the body closes at the waist like a knife, legs still straight, an L for
-- a moment. Then the knees go and it drops on its knees and face.
-- crumple: the legs simply stop, straight down.
PRIO.fold = 7
INIT.fold = function(m)
	local P = m.parts
	local h = FloorUnder(m)
	if not h or h < 24 or h > 60 or P.spine.phys:GetPos().z < P.pelvis.phys:GetPos().z + 6 or not (P.ftR and P.ftL and P.caR and P.caL and P.head) then return false end
	local _, front = PelvisFrame(P.pelvis)
	front.z = 0
	if front:LengthSqr() < 0.04 then return false end
	front:Normalize()
	local at = P.pelvis.phys:GetPos()
	m.front, m.left, m.h0 = front, WUP:Cross(front), math.min(h, m.body.hip)
	m.floor, m.at = at.z - h, at
	m.feet = {}
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local ank = P["ft" .. side].phys:GetPos()
		m.feet[side] = Vector(ank.x, ank.y, m.floor + m.body.ankle)
	end
	-- a run is carried on into it, but only so far
	local v = P.pelvis.phys:GetVelocity()
	v.z = 0
	m.go = v:Length() > 110 and v:GetNormalized() * 110 or v
	local c = m.data.crumple
	m.pitch, m.fold = c and rand(6, 16) or rand(42, 56), c and rand(8, 22) or rand(34, 48)
	m.stay = c and rand(0.03, 0.08) or rand(0.2, 0.3)
	m.lean, m.first = rand(-9, 9), random(2) == 1 and "R" or "L"
	m.dur = c and rand(0.4, 0.52) or rand(0.6, 0.78)
	m.ends = m.start + m.dur + 0.3
	m.own = true -- moves the body itself
end
local FOLD = { gain = 19, top = 560, spin = 1000, push = 10500 }
PROG.fold = function(m, t, now, dt)
	local BD, body = hg.BodyDrive, m.body
	local P, x = m.parts, t / m.dur
	Fist(m, false)
	if x >= 1 then return end
	local bow = Smooth(x / (m.stay + 0.2))
	local knees = Smooth((x - m.stay) / (0.96 - m.stay)) ^ 1.3
	local hold = 1 - Smooth((x - 0.8) / 0.2)

	-- the bottom goes back while the head goes down; then the knees fold forward
	m.at = m.at + m.go * dt
	m.go = m.go * exp(-dt * 3.5)
	local deep = m.data.crumple and 11 or 17
	local root = Vector(m.at.x, m.at.y, m.floor + Lerp(knees, m.h0 * (1 - 0.04 * bow), deep)) + m.front * (-5 * bow * (1 - knees) + (m.data.crumple and -4 or 9) * knees)
	local pitch = m.pitch * bow
	local up = RotAbout(RotAbout(WUP, m.left, pitch), m.front, m.lean * bow)
	local front = Flat(m.front, up)
	if front:LengthSqr() < 0.02 then front = -WUP end
	front:Normalize()
	local ang, k = { pelvis = BD.PelvisAng(up, front) }, {}
	local left = up:Cross(front)
	local chest = RotAbout(up, left, m.fold * bow)
	local cf = left:Cross(chest)
	ang.spine = BD.SpineAng(chest, cf)
	local head = RotAbout(chest, left, 24 * bow)
	ang.head = BD.HeadAng(head, left:Cross(head))
	BD.Place(body, root, ang)
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local th = P["th" .. side]
		if th then
			local hip = LocalToWorld(th.off, angle_zero, root, ang.pelvis)
			local foot = m.feet[side]
			-- dragged along when the hips get too far away
			local reach = Vector(hip.x - foot.x, hip.y - foot.y, 0)
			local n = reach:Length()
			if n > 20 then foot = foot + reach * ((n - 20) / n) m.feet[side] = foot end
			local lift = 7 * knees
			local toe = (m.front * (0.9 - 0.5 * knees) - WUP * (0.42 + 0.5 * knees)):GetNormalized()
			BD.Leg(body, ang, side, hip, foot + WUP * lift, m.front, m.left, toe)
			local w = 0.7 * hold * (side == m.first and 1 - 0.35 * knees or 1)
			k["th" .. side], k["ca" .. side], k["ft" .. side] = w, w, w
		end
	end
	-- the arms just hang and swing
	k.pelvis, k.spine, k.head = 0.6 * hold, 0.45 * hold, 0.12 * hold
	BD.Follow(body, root, ang, k, dt, FOLD)
end
-- crushed from the inside (gib/sv_implode.lua): lifted off the floor and folded
-- together, every joint past what it can do
PRIO.implode = 20
INIT.implode = function(m)
	m.at = m.parts.pelvis.phys:GetPos()
	m.floorAt = FloorUnder(m) or 30
	m.yaw = m.parts.pelvis.phys:GetAngles().y
	m.turn = random(2) == 1 and 1 or -1
end
PROG.implode = function(m, t, now, dt, w, add)
	local x = clamp(t / 1.3, 0, 1)
	m.rate, m.gain, m.top = 9, 15, 800
	local fold = Smooth((x - 0.22) / 0.7)
	-- first pulled open, then shut
	local open = Smooth(x / 0.2) * (1 - fold)
	Both(w, { a = 18 + 60 * open + 70 * fold, o = 10 + 50 * open, r = 8 + 60 * fold, e = 20 + 125 * fold, w = 70 * fold,
		h = 8 + 122 * fold, q = 4 + 12 * open, b = 14 + 128 * fold, t = 40 })
	w.sf, w.hf, w.ht = -28 * open + 74 * fold, -34 * open + 62 * fold, 50 * fold * m.turn
	Tone(w, 0.35 + 0.6 * x)
	local shake = 3 + 7 * x
	add.eR, add.eL, add.bR, add.bL = shake * sin(now * 61), shake * sin(now * 53), shake * sin(now * 57), shake * sin(now * 49)
	add.sf, add.hf = shake * 0.5 * sin(now * 44), shake * sin(now * 66)
	Fist(m, true)
	-- held in the air: this one may move the body
	local goal = m.at + WUP * math.max(38 - m.floorAt, 0) * Smooth(x / 0.5)
	local p = m.parts.pelvis.phys
	local push = (goal - p:GetPos()) * 7
	local n = push:Length()
	if n > 160 then push = push * (160 / n) end
	for _, part in pairs(m.parts) do
		local v = part.phys:GetVelocity()
		part.phys:AddVelocity((push - v) * Near(dt, 7) + WUP * (600 * dt * 0.9))
	end
end

-- a body without a head --------------------------------------------------------
-- the spine still has reflexes of its own for a while
PRIO.behead = 8
INIT.behead = function(m)
	m.mode = m.data.mode or random(4)
	m.side = random(2) == 1 and "R" or "L"
	m.phase = 0
	m.active = m.dur * rand(0.5, 0.7)
end
PROG.behead = function(m, t, now, dt, w, add)
	local left = 1 - clamp(t / m.active, 0, 1)
	m.rate = 7
	local go = Smooth(t / 0.25)
	if left <= 0 then
		-- the last of it: toes and fingers
		Tone(w, 0.05)
		if now >= (m.nextJerk or 0) then
			m.nextJerk = now + rand(0.7, 2.2)
			m.jerkAt, m.jerkSide = now, random(2) == 1 and "R" or "L"
		end
		local x = (now - (m.jerkAt or 0)) / 0.35
		if x < 1 then
			local s = m.jerkSide
			w["kL" .. s], w["kA" .. s] = 0.3, 0.25
			add["t" .. s], add["w" .. s], add["b" .. s] = 26 * Jerk(x), 22 * Jerk(x), 9 * Jerk(x)
		end
		Fist(m, false)
		return
	end

	if m.mode == 1 then
		-- all four shake together, slower and slower
		m.phase = m.phase + dt * Lerp(left, 1.1, 6.5)
		local amp = Lerp(left, 16, 24) * go * (0.4 + 0.6 * left)
		Both(w, { a = 26, o = 24, r = 14, e = 62, w = 34, p = 40, h = 12, b = 22, t = 34 })
		w.sf = -6
		Tone(w, 0.32 + 0.3 * left)
		for i = 1, 2 do
			local side = i == 1 and "R" or "L"
			local j = Jerk(m.phase + (i - 1) * 0.12)
			add["e" .. side], add["a" .. side], add["w" .. side] = amp * j, amp * 0.5 * j, amp * 0.6 * j
			add["h" .. side], add["b" .. side] = amp * 0.45 * j, amp * 0.7 * j
		end
		add.sf = amp * 0.25 * Jerk(m.phase)
	elseif m.mode == 2 then
		-- the arms lift by themselves, cross over the chest, shake and fall
		local lift = Smooth(t / 1.3) * Smooth(left / 0.35)
		Both(w, { a = 12 + 62 * lift, o = 10, r = 12 + 48 * lift, e = 26 + 76 * lift, w = 30, p = 25, h = 14, b = 26, t = 25 })
		w.sf = 4 - 8 * lift
		w.kAR, w.kAL, w.kT = 0.42 * lift + 0.08, 0.42 * lift + 0.08, 0.3 * lift
		w.kLR, w.kLL = 0.18, 0.18
		add.eR, add.eL = 3 * lift * sin(now * 47), 3 * lift * sin(now * 43)
		m.phase = m.phase + dt * 0.8
		add["b" .. m.side], add["t" .. m.side] = 18 * Jerk(m.phase) * left, 20 * Jerk(m.phase) * left
		if Jerk(m.phase) > 0.2 then w["kL" .. m.side] = 0.4 end
	elseif m.mode == 3 then
		-- the hands close and drag themselves up to the chest, one heel is drawn in once, slowly, and
		-- slides away again. (The legs used to keep running here: it looked like it was walking.)
		local s, o = m.side, m.side == "R" and "L" or "R"
		m.pull = m.pull or rand(0.9, 2.2)
		local draw = Smooth((t - m.pull) / 1.5) * Smooth((m.pull + 3.4 - t) / 1.7)
		local close = Smooth(t / 0.9) * Smooth(left / 0.4)
		Both(w, { a = 14 + 26 * close, o = 14, r = 10 + 40 * close, e = 24 + 74 * close, w = 46, p = 35, h = 6, b = 12, t = 30 })
		w["h" .. s], w["b" .. s], w["t" .. s] = 6 + 40 * draw, 12 + 66 * draw, 30 - 22 * draw
		w.sf = -4 + 10 * close
		w.kT, w.kAR, w.kAL = 0.3 * close, 0.38 * close + 0.05, 0.38 * close + 0.05
		w["kL" .. s], w["kL" .. o] = 0.1 + 0.34 * draw, 0.12 * left
		local shake = 2.4 * left
		add.eR, add.eL, add.wR, add.wL = shake * sin(now * 46), shake * sin(now * 41), shake * sin(now * 58), shake * sin(now * 52)
		m.rate = 4
	else
		-- everything stretches out, back hollow, then slackens limb by limb
		Both(w, { a = -6, o = 16, r = -10, e = 9, w = 52, p = 85, h = -8, b = 3, t = 48, q = 2 })
		w.sf = -24
		w.kT, w.kAR, w.kAL = 0.6 * Smooth(left / 0.4), 0.6 * Smooth(left / 0.55), 0.6 * Smooth(left / 0.55)
		w.kLR, w.kLL = 0.65 * Smooth(left / 0.3), 0.65 * Smooth(left / 0.25)
		local b = 2 * left
		add.eR, add.eL, add.bR, add.bL = b * sin(now * 53), b * sin(now * 47), b * sin(now * 49), b * sin(now * 55)
	end
	Fist(m, left > 0.12)
	Settle(m, dt, 4)
end

---------------------------------------------------------------------------
-- running them
---------------------------------------------------------------------------
local function NeckCutOwns(rag)
	local ply = rag.ply
	local org = rag.organism or (IsValid(ply) and ply.organism) or nil
	if not org then return false end
	if hg.BrainOverNeck and hg.BrainOverNeck(org) then return false end
	return org.hgNeckSlashActive or (org.hgNeckSlashAt ~= nil and CurTime() - org.hgNeckSlashAt < 3)
end

function M.Get(rag) return list[rag] end
M.RotAbout = RotAbout

-- falling, burning, being shocked or cut need no brain. Everything else does
-- (hg.Posture.Gone, sv_posture_motor.lua)
local NO_BRAIN = { fold = true, kneel = true, behead = true, implode = true, electro = true, tased = true }
local function Lifeless(rag, name, data)
	if NO_BRAIN[name] or data and data.corpse then return false end
	return hg.Posture ~= nil and hg.Posture.RagGone(rag)
end

function M.Busy(rag, prio)
	local m = list[rag]
	return m ~= nil and m.prio >= (prio or 5)
end

local function End(rag, m)
	if list[rag] == m then list[rag] = nil end
	if not IsValid(rag) then return end
	if m.fist == 1 then Fist(m, false) end
	local n = m.next
	if n then timer.Simple(0, function() if IsValid(rag) and not list[rag] then M.Start(rag, n[1], n[2]) end end) end
	if m.data.done then m.data.done(rag) end
end

function M.Start(rag, name, data)
	if not IsValid(rag) or not rag:IsRagdoll() or NeckCutOwns(rag) then return false end
	if name ~= "hold" and not PROG[name] then return false end
	data = data or {}
	if Lifeless(rag, name, data) then return false end
	local prio = data.prio or PRIO[name] or 1
	local old = list[rag]
	if old and old.prio > prio then
		-- waits its turn, as long as nothing better comes along
		if data.wait then old.next = { name, data } end
		return false
	end
	local body = GetBody(rag)
	if not body then return false end
	local parts = body.parts

	local now = CurTime()
	local m = {
		rag = rag, name = name, data = data, prio = prio, body = body, parts = parts, start = now,
		drive = { push = 7000, neutral = true },
		dur = data.time or 5, ends = data.time and now + data.time or (name == "hold" and 1e9 or now + 5),
		seed = rand(0, 100), fade = 0, v = {}, w = {}, add = {}, rate = 6, nextLimp = 0,
	}
	if INIT[name] and INIT[name](m) == false then return false end
	for key, value in pairs(REST) do m.v[key] = old and old.v[key] or value end
	if old then m.fist = old.fist end
	if old and old.name == "hold" and name == "hold" then data.ease = 0.01 end -- stays tense in between
	list[rag] = m
	-- one hand on the wheel
	if hg.Euphoria and hg.Euphoria.Stop and prio >= 5 then hg.Euphoria.Stop(rag, true) end
	return true
end

function M.Stop(rag, seconds)
	local m = list[rag]
	if not m then return end
	m.next = nil
	m.ends = math.min(m.ends, CurTime() + (seconds or 0.4))
end

-- data: bones = { [bone name] = true }, tone 0..1, corpse, time
function M.Hold(rag, data)
	data.wait = true
	return M.Start(rag, "hold", data)
end

function M.Release(rag, seconds)
	local m = list[rag]
	if not m then return end
	if m.next and m.next[1] == "hold" then m.next = nil end
	if m.name ~= "hold" then return end
	m.fadeOut = math.max(seconds or 1.8, 0.05)
	m.ends = math.min(m.ends, CurTime() + m.fadeOut)
	m.idle = nil
end

local warned = false
local function Step(rag, m, now, dt)
	for _, part in pairs(m.parts) do
		if not IsValid(part.phys) then End(rag, m) return end
	end
	if now >= m.ends or (NeckCutOwns(rag) and m.name ~= "behead") then End(rag, m) return end

	-- broken and cut limbs hang loose
	if now >= m.nextLimp then
		m.nextLimp = now + 0.4
		if hg.IsFloppyPhys then
			for _, part in pairs(m.parts) do part.limp = hg.IsFloppyPhys(rag, part.id, true) end
		end
		if not m.dying and Lifeless(rag, m.name, m.data) then
			m.dying, m.next, m.fadeOut = true, nil, 0.7
			m.ends = math.min(m.ends, now + 0.7)
		end
	end
	m.fade = Smooth((now - m.start) / (m.data.ease or 0.18)) * Smooth((m.ends - now) / (m.fadeOut or 0.45))

	if m.name == "hold" then HoldStep(m, now, dt) return end

	local v, w, add = m.v, m.w, m.add
	for key, value in pairs(REST) do w[key] = value add[key] = nil end
	PROG[m.name](m, now - m.start, now, dt, w, add)
	if m.own then return end
	local n, kn = Near(dt, m.rate or 6), Near(dt, 10)
	for key in pairs(REST) do
		local r = string.byte(key) == 107 and kn or n -- k..: strengths
		v[key] = v[key] + (w[key] - v[key]) * r
	end
	local pose = m.pose or {}
	m.pose = pose
	for key, value in pairs(v) do pose[key] = value + (add[key] or 0) end
	-- no hand ever ends up behind the back: an arm goes back no further than beside the body
	if m.prio <= 5 then
		for i = 1, 2 do
			local side = i == 1 and "R" or "L"
			if pose["a" .. side] < 5 then
				pose["a" .. side] = 5
				if pose["o" .. side] < 12 then pose["o" .. side] = 12 end
			end
		end
	end
	ApplyPose(m, pose, dt)
	Still(m, now, dt)
end

-- Bodies that only lie there take turns when there are several of them: each on every other tick,
-- over the time of both. Falling, burning, being shocked and all else that moves far is done on every one
local CALM = { fence = true, decort = true, decereb = true, tuck = true, clutch = true, seizure = true,
	spent = true, gone = true, hold = true, twitch = true, dog = true }
local turn = 0
hook.Add("Think", "hg_body_motor", function()
	if next(list) == nil then return end
	turn = turn + 1
	local several = next(list, (next(list))) ~= nil
	local now, dt = CurTime(), math.min(FrameTime(), 0.05)
	for rag, m in pairs(list) do
		if not IsValid(rag) then
			list[rag] = nil
		elseif several and not m.owed and CALM[m.name] and not m.falling and not m.own and now - m.start > 0.6
			and (rag:EntIndex() + turn) % 2 == 0 then
			m.owed = dt
		else
			m.body.twice = m.owed ~= nil
			local dt = math.min(dt + (m.owed or 0), 0.05)
			m.owed = nil
			local ok, err = pcall(Step, rag, m, now, dt)
			if not ok then
				list[rag] = nil
				if not warned then warned = true ErrorNoHalt("[body motor] " .. m.name .. ": " .. tostring(err) .. "\n") end
			end
		end
	end
end)

hook.Add("EntityRemoved", "hg_body_motor", function(ent) list[ent] = nil end)

-- the owner has no say while a program runs
hook.Add("CanControlFake", "hg_body_motor", function(_, rag)
	if M.Busy(rag, 5) then return false end
end)
hook.Add("Should Fake Up", "hg_body_motor", function(ply)
	local rag = IsValid(ply) and ply.FakeRagdoll
	if IsValid(rag) and M.Busy(rag, 5) then return false end
end)

---------------------------------------------------------------------------
-- headshots
---------------------------------------------------------------------------
local cvFold = CreateConVar("hg_headshot_fold", "0.5", FCVAR_ARCHIVE,
	"Share of standing people shot in the head who fold forward in an L before the legs go (the rest crumple or just drop)", 0, 1)

hook.Add("HomigradDamage", "hg_headshot_fold", function(victim, dmgInfo, hitgroup)
	if hitgroup ~= HITGROUP_HEAD or not dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) then return end
	local org = IsValid(victim) and victim.organism
	if org and victim:IsPlayer() and not IsValid(victim.FakeRagdoll) then org.hgHeadShotAt = CurTime() end
end)

local function HeadshotFall(rag, org)
	if not IsValid(rag) or not rag:IsRagdoll() or not org or rag.hgFellFrom then return end
	if not org.hgHeadShotAt or CurTime() - org.hgHeadShotAt > 0.7 then return end
	if org.headamputated or rag.noHead then return end
	rag.hgFellFrom = "headshot"
	local r = random()
	if r < 0.3 then
		-- the knees give and they fold forward over them (sv_posture_motor.lua)
		if M.Start(rag, "kneel", {}) then return end
	end
	if r < cvFold:GetFloat() then
		M.Start(rag, "fold", {})
	elseif r < cvFold:GetFloat() + (1 - cvFold:GetFloat()) * 0.6 then
		M.Start(rag, "fold", { crumple = true })
	end
end

hook.Add("RagdollDeath", "hg_headshot_fold", function(ply, rag)
	HeadshotFall(rag, IsValid(rag) and rag.organism or (IsValid(ply) and ply.organism) or nil)
end)
-- knocked out by it
hook.Add("Fake", "hg_headshot_fold", function(ply, rag)
	local org = IsValid(ply) and ply.organism
	if not org or not org.hgHeadShotAt then return end
	timer.Simple(0, function()
		if not IsValid(ply) or not IsValid(rag) or not ply:Alive() then return end
		if org.otrub or (org.brain or 0) > 0.05 or (org.consciousness or 1) < 0.4 then HeadshotFall(rag, org) end
	end)
end)
hook.Add("Org Clear", "hg_headshot_fold", function(org) org.hgHeadShotAt = nil end)

---------------------------------------------------------------------------
-- hg_motor_test fold|crumple|tased|electro|burned|behead|dog|twitch|hold [name]
---------------------------------------------------------------------------
concommand.Add("hg_motor_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsSuperAdmin() then return end
	local function Say(msg) if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, "[motor] " .. msg) else print("[motor] " .. msg) end end
	local what = string.lower(args[1] or "")
	local target = ply
	if args[2] and args[2] ~= "" then
		target = nil
		for _, v in ipairs(player.GetAll()) do
			if string.find(string.lower(v:Nick()), string.lower(args[2]), 1, true) then target = v break end
		end
	end
	local name = what == "crumple" and "fold" or what
	if name ~= "hold" and not PROG[name] then Say("fold crumple tased behead dog twitch hold") return end
	if not IsValid(target) or not target:Alive() then Say("no living player found") return end
	hg.ForceDown(target, 9, "motor test")
	timer.Simple(0, function()
		local rag = IsValid(target) and target.FakeRagdoll
		if not IsValid(rag) then Say("no ragdoll") return end
		local ok = name == "hold" and M.Hold(rag, { time = 8 }) or M.Start(rag, name, { crumple = what == "crumple", time = name ~= "fold" and 8 or nil, prio = 9 })
		Say(what .. " on " .. target:Nick() .. ": " .. tostring(ok))
	end)
end)