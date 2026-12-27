-- Fractured: people on fire.
--
-- On their feet   after a moment the panic takes over: they run, spin, beat at the
--                 flames, trip over things and go down. The legs are the stumble's
--                 (autorun/server/hg_stumble.lua, deck "fire" in sv_stumble_moves.lua),
--                 the arms are StandArm below. Holding W steers them, roughly.
-- On the floor    rolling over and over, kicking, hammering the heels, beating the
--                 flames out with their hands, curling up. One pose for the whole
--                 body every tick, handed to sv_body_drive.lua, like sv_neck_anim.lua.
-- Dying           everything gets slower and weaker with the time in the fire, the
--                 air and the consciousness that are left, until they only lie curled
--                 up and twitch.
-- Unconscious     and dead bodies: the heat pulls the muscles together (Motor "burned").
--
-- A / D still roll them by hand (fake/sv_control.lua) and the attack keys give
-- the arms back.
--
-- cvars: hg_burnfake_anims 0/1, hg_burnfake_strength 0-3, hg_burn_panic 0/1
-- test:  burnfake_test [seconds] [floor]   (admin / singleplayer) on whoever you look
--        at, else yourself; "floor" starts lying down

hg = hg or {}
hg.BurnAnim = hg.BurnAnim or {}
local BA = hg.BurnAnim

local cvAnims = CreateConVar("hg_burnfake_anims", "1", FCVAR_ARCHIVE, "Burning people thrash and roll on the floor", 0, 1)
local cvPower = CreateConVar("hg_burnfake_strength", "1", FCVAR_ARCHIVE, "Strength of the burning thrashing", 0, 3)
local cvPanic = CreateConVar("hg_burn_panic", "1", FCVAR_ARCHIVE, "People on fire run in panic until they fall", 0, 1)

local WUP = Vector(0, 0, 1)
local rand, random, sin, cos, abs, max, min = math.Rand, math.random, math.sin, math.cos, math.abs, math.max, math.min
local clamp, exp, pi, rad = math.Clamp, math.exp, math.pi, math.rad
local function Smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function Near(dt, rate) return 1 - exp(-dt * rate) end
local function Flat(v, axis) return v - axis * v:Dot(axis) end

---------------------------------------------------------------------------
-- hands beating at the flames
---------------------------------------------------------------------------
-- where it burns, seen from the chest: up, front, to the side of the hand
local SPOTS = {
	{ 1, 7, 1 }, { -7, 7, 2 }, { -3, 6.5, -4 }, { -1, 5, -8 }, { 3, 4, -7.5 }, { 11, 5.5, 2 }, { -13, 6, 4 }, { 13, -1, 4 },
}

-- one hand: quick slaps on one spot, then the next
local function Slap(h, now, speed)
	if not h.spot or now >= h.till then
		h.spot = SPOTS[random(#SPOTS)]
		h.beat = rand(0.2, 0.32) / max(speed, 0.25)
		h.at, h.till = now, now + h.beat * random(2, 4)
	end
	local s = h.spot
	local off = abs(sin((now - h.at) / h.beat * pi)) ^ 0.7
	return s[1] + 2.5 * off, s[2] + 8 * off, s[3] + 3 * off
end

local function Hand(t, side)
	t.hands = t.hands or {}
	t.hands[side] = t.hands[side] or {}
	return t.hands[side]
end

-- on their feet (called from the stumble)
function BA.StandArm(st, ang, side, shoulder, chest, up, front, left, now)
	local BD, h = hg.BodyDrive, Hand(st, side)
	local s = side == "L" and 1 or -1
	if now >= (h.modeTill or 0) then
		h.flail = random() < 0.6
		h.modeTill = now + rand(0.35, 1.1)
	end
	h.mix = Lerp(Near(FrameTime(), 9), h.mix or 0, h.flail and 1 or 0)
	-- thrown about over the head and out to the sides, never the same circle twice
	local p, q = now * (7.1 + 1.3 * sin(st.seed + s)) + st.seed * s, now * 5.3 + st.seed * 2 - s
	local len = st.body.arm
	local wide = shoulder + up * (len * (0.3 + 0.55 * sin(p))) + front * (len * (0.42 + 0.35 * cos(q))) + left * (s * len * (0.42 + 0.3 * cos(p * 0.8)))
	local u, f, l = Slap(h, now, 1)
	local wrist = LerpVector(h.mix, chest + up * u + front * f + left * (s * l), wide)
	BD.Arm(st.body, ang, side, shoulder, wrist, left * s - up * 0.5 + front * 0.15, Flat(chest - wrist, up) * (1 - h.mix) - up * h.mix, nil)
end

---------------------------------------------------------------------------
-- on the floor
---------------------------------------------------------------------------
-- roll: back / side / front, or spin = keeps turning over, deg/s
-- legs: blend of NeckAnim.Leg    rate: kicks a second    calm: weight once they are weak
local ACTS = {
	roll  = { weight = 8, calm = 1, len = { 1.8, 3.6 }, spin = { 230, 340 }, legs = { draw = 0.45, kick = 0.55 }, arms = "tuck", curl = 0.25, rate = 1.5 },
	pedal = { weight = 4, calm = 0.5, len = { 1.1, 2.3 }, roll = "back", legs = { pedal = 0.7, stomp = 0.3 }, arms = "beat", curl = 0.35, rate = 2.4 },
	stomp = { weight = 3, calm = 0.5, len = { 1, 2 }, roll = "back", legs = { stomp = 1 }, arms = "flail", arch = 0.5, rate = 2.3 },
	kick  = { weight = 3, calm = 1, len = { 1.1, 2.2 }, roll = "side", legs = { kick = 1 }, arms = "beat", curl = 0.55, rate = 1.8 },
	crawl = { weight = 2, calm = 1, len = { 1.3, 2.4 }, roll = "front", legs = { scissor = 0.5, draw = 0.5 }, arms = "flail", arch = 0.35, rate = 1.7, slide = 42 },
	arch  = { weight = 1.5, calm = 0.5, len = { 0.6, 1.1 }, roll = "back", legs = { dig = 1 }, arms = "face", arch = 1, rate = 0.8, tense = 0.8 },
	curl  = { weight = 0.4, calm = 9, len = { 2.2, 4.2 }, roll = "side", legs = { draw = 1 }, arms = "face", curl = 0.9, rate = 0.55, tense = 0.25 },
}
local ROLL_TO = { back = { 0, 24 }, side = { 65, 88 }, front = { 145, 170 } }

local function StartAct(A, now, energy, name)
	if not name then
		local total, list = 0, {}
		for n, a in pairs(ACTS) do
			if n ~= A.act then
				local w = Lerp(energy, a.calm, a.weight)
				total = total + w
				list[#list + 1] = { n, w }
			end
		end
		local at = rand(0, total)
		name = list[1][1]
		for _, v in ipairs(list) do
			at = at - v[2]
			if at <= 0 then name = v[1] break end
		end
	end
	local a = ACTS[name]
	A.act, A.def = name, a
	A.actUntil = now + rand(a.len[1], a.len[2]) * (1.5 - 0.5 * energy)
	A.kickLeg, A.stuck = random(2), 0
	if random(3) > 1 then A.side = -A.side end
	if a.spin then
		A.spin, A.goal = rand(a.spin[1], a.spin[2]), nil
	else
		local r = ROLL_TO[a.roll]
		local to = A.side * rand(r[1], r[2])
		A.spin, A.goal = nil, A.roll + math.NormalizeAngle(to - A.roll) -- the short way round
	end
end

-- 1 = just caught fire, near 0 = nearly gone
local function Energy(ply, org, now)
	local since = now - (ply.hgBurnSince or now)
	local o2 = istable(org.o2) and clamp((org.o2[1] or 30) / (org.o2.range or 30), 0, 1) or 1
	local mind = clamp(org.consciousness or 1, 0, 1)
	local blood = clamp(((org.blood or 5000) - 2400) / 2000, 0, 1)
	return clamp((1 - 0.72 * Smooth((since - 3) / 26)) * (0.3 + 0.7 * mind) * (0.4 + 0.6 * o2) * (0.5 + 0.5 * blood), 0.06, 1)
end

local FLOOR = { gain = 10, top = 270, spin = 760, push = 5400 }
local AIR = { gain = 7, top = 200, spin = 420, push = 3000, neutral = true }

local function Arms(A, ply, ang, k, now, up, front, left, energy, strong)
	local BD, body, P, org = hg.BodyDrive, A.body, A.parts, ply.organism
	local rag = A.rag
	local chest = body.pos.spine
	local head = LocalToWorld(P.head.off, angle_zero, chest, ang.spine)
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local s = side == "L" and 1 or -1
		local upper = P["up" .. side]
		if upper then
			local h = Hand(A, side)
			local shoulder = LocalToWorld(upper.off, angle_zero, chest, ang.spine)
			local len, mode = body.arm, A.def.arms
			-- one hand does something else now and then
			if mode == "beat" and A.kickLeg == i and energy > 0.5 then mode = "flail" end
			local to
			if mode == "beat" then
				local u, f, l = Slap(h, now, 0.3 + 0.7 * energy)
				to = up * u + front * f + left * (s * l)
			elseif mode == "face" then
				to = head - chest + up * (3 + sin(now * 2.7 + s)) + front * 5.5 + left * (s * 2.4)
			elseif mode == "tuck" then
				to = up * (2 + 2 * sin(now * 6 + s)) + front * 7 - left * (s * 1.5)
			else
				local a = A.phase * 0.8 + (s == 1 and pi or 0)
				to = shoulder - chest + up * (len * (0.25 + 0.6 * cos(a))) + front * (len * (0.4 + 0.3 * sin(a))) + left * (s * len * (0.38 + 0.25 * sin(a * 0.7)))
			end
			-- kept in the frame of the chest, so that changing from one to the other glides
			local want = Vector(to:Dot(up), to:Dot(front), to:Dot(left))
			h.p = h.p and LerpVector(Near(A.dt, 7 + 12 * energy), h.p, want) or want
			local wrist = chest + up * h.p.x + front * h.p.y + left * h.p.z
			if A.floor then wrist.z = max(wrist.z, A.floor + 1.6) end
			BD.Arm(body, ang, side, shoulder, wrist, left * (s * 0.85) - up * 0.5 + front * 0.2, chest - wrist, nil)

			local w = 0.6 * strong * (0.35 + 0.65 * energy)
			if ply:KeyDown(side == "L" and IN_ATTACK or IN_ATTACK2) or IsValid(rag[side == "L" and "ConsLH" or "ConsRH"])
				or org[(side == "L" and "larm" or "rarm") .. "amputated"] then w = 0 end
			k["up" .. side], k["fo" .. side], k["ha" .. side] = w, w, w * 0.7
		end
	end
end

local function Floor(ply, A, rag, now, dt)
	local BD, NA, org = hg.BodyDrive, hg.NeckAnim, ply.organism
	local P, body = A.parts, A.body
	BD.Limp(body, now)
	A.dt = dt
	local energy = Energy(ply, org, now)
	local power = min(cvPower:GetFloat(), 1.5)
	-- the flames are out: it dies down
	local strong = power
	if A.outAt then
		strong = strong * (1 - Smooth((now - A.outAt) / 2.2))
		energy = energy * 0.5
		if strong < 0.02 then return true end
	end

	local low, upright = NA.Lie(A, dt)
	A.breath = A.breath + dt * (0.8 + 0.7 * energy) * pi * 2
	A.shake = A.shake + dt * 58

	if not low or low > 21 then
		-- still falling, or off an edge: only arms and legs
		A.roll, A.blend, A.floor = nil, 0, nil
		A.phase = A.phase + dt * 1.8 * pi * 2 * energy
		A.def = A.def or ACTS.pedal
		local up, front, left = BD.SpineFrame(body)
		local pup, pf, pl = BD.PelvisFrame(body)
		local ang, k = { pelvis = P.pelvis.phys:GetAngles(), spine = P.spine.phys:GetAngles() }, {}
		BD.Place(body, P.pelvis.phys:GetPos(), ang)
		for i = 1, 2 do
			local side = i == 1 and "R" or "L"
			local th = P["th" .. side]
			if th then
				local hip = LocalToWorld(th.off, angle_zero, body.pos.pelvis, ang.pelvis)
				local s, h = NA.Leg.pedal(A.phase + i * pi)
				BD.Leg(body, ang, side, hip, hip - pup * (s * body.leg) + pf * (h * body.leg * 0.7), pf, pl)
				k["th" .. side], k["ca" .. side] = 0.15 * strong, 0.18 * strong
			end
		end
		Arms(A, ply, ang, k, now, up, front, left, energy, 0.6 * strong)
		BD.Follow(body, nil, ang, k, dt, AIR)
		return
	end

	------------------------------------------------------------- what to do
	local _, bodyFront = BD.SpineFrame(body)
	local real = math.deg(math.atan2(bodyFront:Dot(A.left0), bodyFront:Dot(A.front0)))
	if not A.roll then
		A.roll, A.rollLag, A.rollV = real, real, 0
		A.side = real >= 0 and 1 or -1
		A.X = nil
		StartAct(A, now, energy, energy > 0.35 and "roll" or nil)
		BD.Reset(body)
	end
	if A.outAt and A.act ~= "curl" then StartAct(A, now, energy, "curl")
	elseif now >= A.actUntil then StartAct(A, now, energy) end

	local def, pace = A.def, 0.25 + 0.75 * energy
	local want
	if A.spin then want = A.side * A.spin * pace * (1 + 0.25 * sin(now * 5 + A.seed))
	else want = clamp((A.goal - A.roll) * 4, -190 * pace, 190 * pace) end
	A.rollV = Lerp(Near(dt, 5), A.rollV, want)
	A.roll = A.roll + A.rollV * dt
	-- held back by a wall or somebody: wait for the body, and then the other way
	local off = math.NormalizeAngle(A.roll - real)
	if abs(off) > 75 then
		A.roll = A.roll - (off - (off > 0 and 75 or -75))
		A.stuck = A.stuck + dt
		if A.stuck > 0.55 then
			A.stuck, A.side = 0, -A.side
			if A.goal then A.goal = A.roll end
		end
	end
	local lag = (A.roll - A.rollLag) * Near(dt, 8)
	A.rollLag = A.rollLag + lag

	------------------------------------------------------------- blend to it
	local soft = Near(dt, 5)
	for name in pairs(NA.Leg) do
		local w = Lerp(soft, A.legW[name] or 0, def.legs[name] or 0)
		A.legW[name] = w > 0.005 and w or nil
	end
	A.arch = Lerp(soft, A.arch, (def.arch or 0) * pace)
	A.curl = Lerp(soft, A.curl, def.curl or 0)
	A.tense = Lerp(Near(dt, 8), A.tense, (def.tense or 0) * energy)
	A.rate = Lerp(Near(dt, 3.5), A.rate, def.rate * pace * (1 + 0.22 * sin(now * 1.9 + A.seed) + 0.12 * sin(now * 4.3 + A.seed * 2)))
	A.phase = A.phase + dt * A.rate * pi * 2
	A.blend = min(A.blend + dt / 0.3, 1)

	-- turned over by hand
	local torso = strong
	if ply:KeyDown(IN_MOVELEFT) or ply:KeyDown(IN_MOVERIGHT) or ply:KeyDown(IN_USE) then
		torso, A.roll, A.rollLag = 0.08 * strong, real, real
		if A.goal then A.goal = real end
	end

	------------------------------------------------------------- hips and chest
	local at = P.pelvis.phys:GetPos()
	A.X = A.X or Vector(at.x, at.y, 0)
	A.X = A.X + A.left0 * (-rad(clamp(lag, -14, 14)) * 6.2) + A.dir * ((def.slide or 0) * energy * max(sin(A.phase), 0) * dt)
	A.X = A.X + (Vector(at.x, at.y, 0) - A.X) * Near(dt, 7)
	local axis = A.flat
	local function Belly(deg)
		local r = rad(deg)
		return A.front0 * cos(r) + A.left0 * sin(r)
	end
	local breath, shake = sin(A.breath), A.tense * sin(A.shake)
	local onBack = (Belly(A.roll).z + 1) * 0.5
	-- writhing: shoulders one way, hips the other
	local twist = 22 * sin(A.phase * 0.55 + A.seed) * pace
	local bend = A.curl * 30 * onBack - A.arch * (26 - 8 * onBack) + 3 * breath + 3 * shake
	local f = Belly(A.roll + twist + clamp(A.rollV * 0.06, -20, 20) + 3 * shake)
	local up = axis * cos(rad(bend)) + f * sin(rad(bend))
	local cf = Flat(f, up)
	cf:Normalize()
	local pf0 = Belly(A.rollLag - twist * 0.7)
	local pbend = A.curl * 14 * onBack - A.arch * 14
	local pup = axis * cos(rad(pbend)) - pf0 * (0.6 * sin(rad(pbend)))
	pup:Normalize()
	local pf = Flat(pf0, pup)
	pf:Normalize()
	local pleft, cl = pup:Cross(pf), up:Cross(cf)

	local ang, k = {}, {}
	ang.pelvis, ang.spine = BD.PelvisAng(pup, pf), BD.SpineAng(up, cf)
	-- the head is thrown from side to side
	local rock = (20 * sin(now * 6.1 * pace + A.seed) + 9 * sin(now * 9.7 * pace)) * (0.25 + 0.75 * energy)
	local hup = BD.Turn(BD.Turn(up, cl, 16 * A.curl - 26 * A.arch - 6 * max(breath, 0)), cf, rock * 0.6)
	local hf = Flat(BD.Turn(cf, up, rock * 1.5), hup)
	hf:Normalize()
	ang.head = BD.HeadAng(hup, hf)

	local height = 5.2 + 2.8 * abs(sin(rad(A.rollLag))) + 6 * max(A.arch - 0.25, 0) * onBack + 0.4 * breath
	local root = Vector(A.X.x, A.X.y, A.floor + height)
	BD.Place(body, root, ang)
	local lie = (1 - Smooth((upright - 0.6) / 0.35)) * Smooth(A.blend)
	local kt = torso * lie * (0.35 + 0.65 * energy)
	k.pelvis, k.spine, k.head = 0.42 * kt, 0.44 * kt, 0.42 * kt

	------------------------------------------------------------- legs
	local fz = clamp(pf.z, -1, 1)
	local kl = 0.74 * strong * (0.25 + 0.75 * energy) * Smooth(A.blend)
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local th = P["th" .. side]
		if th then
			local s, h, total = 0, 0, 0
			for name, w in pairs(A.legW) do
				local a, b = NA.Leg[name](A.phase + (i == 2 and pi or 0), fz, (i == 2) == (A.kickLeg == 1))
				s, h, total = s + a * w, h + b * w, total + w
			end
			if total > 0.05 then
				s, h = s / total, h / total
				-- face down the knees have nowhere to go
				if fz < 0 then s, h = Lerp(-fz, s, max(s, 0.86)), h * (1 + 0.75 * fz) end
				local m = i == 2 and 1 or -1
				local hip = LocalToWorld(th.off, angle_zero, root, ang.pelvis)
				local ankle = hip + (pup * -s + pf * h) * body.leg + pleft * (m * body.leg * 0.07)
				ankle.z = max(ankle.z, A.floor + 2.6)
				local lower = (ankle - hip):GetNormalized()
				local toe = (lower * 0.5 + Flat(pf, lower):GetNormalized()):GetNormalized()
				BD.Leg(body, ang, side, hip, ankle, pf, pleft, toe)
				k["th" .. side], k["ca" .. side], k["ft" .. side] = kl, kl, kl * 0.7
			end
		end
	end
	Arms(A, ply, ang, k, now, up, cf, cl, energy, strong * Smooth(A.blend))

	BD.Follow(body, root, ang, k, dt, FLOOR)
	BD.Settle(body, dt, A.spin and 0.3 or 0.8)
end

---------------------------------------------------------------------------
-- who
---------------------------------------------------------------------------
local active = {}

local function CanThrash(ply, rag)
	local org = ply.organism
	if not org or org.otrub or org.canmove == false or org.alive == false then return false end
	if rag:WaterLevel() >= 2 or ply.ZC_Neck or org.seizureActive then return false end
	if hg.IsStumbling and hg.IsStumbling(ply) then return false end
	if hg.Motor and hg.Motor.Busy(rag, 2) or hg.Euphoria and hg.Euphoria.Get and hg.Euphoria.Get(rag) then return false end
	if rag.hgChoke or IsValid(rag.AnimModule) or rag.fakeLegKick or rag.fracKicking then return false end
	if hg.RagdollCombatInUse and hg.RagdollCombatInUse(ply) then return false end
	return true
end

local broken = 0
hook.Add("Think", "FRAC_BurningFake", function()
	if next(active) == nil then return end
	local now, dt = CurTime(), min(FrameTime(), 0.05)
	if dt <= 0 then return end
	for ply, A in pairs(active) do
		local rag = A.rag
		if not IsValid(ply) or not ply:Alive() or not IsValid(rag) or ply.FakeRagdoll ~= rag or not hg.BodyDrive.Alive(A.body) then
			active[ply] = nil
		elseif CanThrash(ply, rag) then
			A.outAt = not rag:IsOnFire() and (A.outAt or now) or nil
			local ok, done = pcall(Floor, ply, A, rag, now, dt)
			if not ok and now > broken then
				broken = now + 10
				ErrorNoHalt("[burning] " .. tostring(done) .. "\n")
			end
			if done then active[ply] = nil end
		else
			A.roll, A.blend = nil, 0 -- something else had the body: start again softly
		end
	end
end)

local function Busy(ply)
	local org = ply.organism
	return not org or org.otrub or org.godmode or org.canmove == false or ply:InVehicle() or ply:WaterLevel() >= 1
		or ply:GetMoveType() ~= MOVETYPE_WALK or ply.ZC_Neck or IsValid(ply.OldRagdoll) or (ply.MH_HoldUntil or 0) > CurTime()
end

-- up and running, body and all
function BA.Panic(ply)
	local vel = ply:GetVelocity()
	hg.Fake(ply)
	local rag = ply.FakeRagdoll
	if not IsValid(rag) then return end
	rag.hgStumbleTest = true -- (the knockdown stumble stays out of it)
	timer.Simple(0, function()
		if not IsValid(ply) or not IsValid(rag) or not ply:Alive() or ply.FakeRagdoll ~= rag or not hg.RagdollStumble then return end
		vel.z = 0
		hg.RagdollStumble(ply, rag, nil, nil, true, rand(2.8, 6.2) * Lerp(Energy(ply, ply.organism, CurTime()), 0.35, 1),
			{ fire = true, noRecover = true, vel = vel, skill = rand(0.85, 1.05) })
		local st = hg.GetStumbleState and hg.GetStumbleState(ply)
		if st and st.fire and st.vigor then st.vigor = st.vigor * Lerp(Energy(ply, ply.organism, CurTime()), 0.45, 1) end
	end)
end

timer.Create("FRAC_BurningFake", 0.1, 0, function()
	local now = CurTime()
	for _, ply in player.Iterator() do
		local rag = ply.FakeRagdoll
		local down = IsValid(rag)
		local body = down and rag or ply
		if not ply:Alive() or not body:IsOnFire() then
			-- the flames move over to the ragdoll a moment after the fall
			if ply.hgBurnSeen and now - ply.hgBurnSeen > 0.5 then
				ply.hgBurnFor, ply.hgPanicAt = nil, nil
				-- out: whoever is still on their feet gets a chance to stay there
				local st = down and hg.GetStumbleState and hg.GetStumbleState(ply)
				if st and st.fire and not st.fall then
					st.fire, st.kind, st.willFall = nil, "shove", random() < 0.5
					st.endTime = min(st.endTime, now + rand(0.4, 1.2))
				end
				if now - ply.hgBurnSeen > 12 then ply.hgBurnSince, ply.hgBurnSeen = nil, nil end
			end
			continue
		end
		ply.hgBurnSeen = now
		ply.hgBurnSince = ply.hgBurnSince or now

		if not down then
			if cvPanic:GetBool() and not Busy(ply) and GetConVar("stumbling_enabled"):GetBool() then
				-- a small flame can still be patted out, a big one cannot
				local fire = hg.Burn and hg.Burn.Intensity and hg.Burn.Intensity(ply) or 1
				ply.hgPanicAt = ply.hgPanicAt or rand(0.6, 1.3)
				ply.hgBurnFor = (ply.hgBurnFor or 0) + 0.1 * (fire > 0.9 and 1 or 0.4)
				if ply.hgBurnFor > ply.hgPanicAt then
					ply.hgBurnFor, ply.hgPanicAt = nil, nil
					BA.Panic(ply)
				end
			end
		elseif cvAnims:GetBool() then
			local A, org = active[ply], ply.organism
			if (not A or A.rag ~= rag) and org and not org.otrub and hg.NeckAnim and hg.NeckAnim.Lie then
				local b = hg.BodyDrive.Build(rag)
				if b and b.parts.head then
					active[ply] = { rag = rag, body = b, parts = b.parts, seed = rand(0, 100), phase = rand(0, 6.28), breath = 0, shake = 0,
						legW = {}, arch = 0, curl = 0, tense = 0, rate = 1, blend = 0, side = 1, stuck = 0, start = now }
				end
			elseif org and org.otrub and hg.Motor and not rag.hgBurnedPose and not hg.Motor.Busy(rag, 1) then
				rag.hgBurnedPose = true
				hg.Motor.Start(rag, "burned", { time = 16 })
			end
		end
	end
end)

-- nobody simply stands up out of it
hook.Add("Should Fake Up", "FRAC_BurningFake", function(ply)
	local A = active[ply]
	if not A or A.outAt or not IsValid(A.rag) or not A.rag:IsOnFire() then return end
	-- the weaker they are, the longer it keeps them down (never for ever)
	local down = CurTime() - A.start
	if down < 4 or down < 25 and ply.organism and Energy(ply, ply.organism, CurTime()) < 0.6 then return false end
end)

hook.Add("RagdollDeath", "FRAC_BurningFake", function(ply, rag)
	if IsValid(ply) then active[ply] = nil end
	timer.Simple(0.2, function()
		if not cvAnims:GetBool() or not IsValid(rag) or not rag:IsOnFire() or not hg.Motor or hg.Motor.Busy(rag, 1) then return end
		hg.Motor.Start(rag, "burned", { time = 16 })
	end)
end)

hook.Add("PlayerSpawn", "FRAC_BurningFake", function(ply)
	if OverrideSpawn then return end
	ply.hgBurnSince, ply.hgBurnSeen, ply.hgBurnFor, ply.hgPanicAt = nil, nil, nil, nil
	active[ply] = nil
end)
hook.Add("PlayerDisconnected", "FRAC_BurningFake", function(ply) active[ply] = nil end)

concommand.Add("burnfake_test", function(ply, _, args)
	if not IsValid(ply) or not game.SinglePlayer() and not ply:IsAdmin() then return end
	local who = ply:GetEyeTrace().Entity
	if not IsValid(who) or not who:IsPlayer() then who = ply end
	if not who:Alive() then return end
	local secs = clamp(tonumber(args[1]) or 12, 1, 60)
	if args[1] == "floor" or args[2] == "floor" then
		if not IsValid(who.FakeRagdoll) then hg.Fake(who, nil, nil, true) end
		if IsValid(who.FakeRagdoll) then who.FakeRagdoll.hgStumbleTest = true end
	end
	timer.Simple(0.1, function()
		if not IsValid(who) or not who:Alive() then return end
		(IsValid(who.FakeRagdoll) and who.FakeRagdoll or who):Ignite(secs)
	end)
end)
