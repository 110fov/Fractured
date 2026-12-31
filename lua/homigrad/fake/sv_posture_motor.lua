-- What a hurt brain does with the muscles of a body that lies there. One system for all of
-- it, on the muscles of sv_body_motor.lua: a limb is only ever pushed off the body it hangs
-- on, so a pose cannot turn or lift anybody.
--
--   fence      one arm stretched out, head turned to it, the other bent up. Seconds
--   decort     arms drawn onto the chest, wrists rolled in, fists closed, legs straight
--              with the toes pointed
--   decereb    everything stretched: elbows locked, palms rolled out behind, back and neck
--              arched, legs like sticks
--   tuck       knees drawn up to the belly, folded over them
--   kneel      (falling) the knees give, sits down on the heels and folds forward over them
--
-- When it is held and when it lets go is decided by posturemaker/sv_tonic.lua.
--
-- hg.Posture.Gone(org): nothing is left up there that could move anything. Then nothing
-- moves: no poses, no seizures, no tremble, no twitching.

hg = hg or {}
local M = hg.Motor
if not M then return end
hg.Posture = hg.Posture or {}
local P = hg.Posture
local PROG, PRIO, INIT, T = M.Programs, M.Prio, M.Init, M.Tools
local Set, Tone, Other, Fist, Smooth = T.Set, T.Tone, T.Other, T.Fist, T.Smooth
local rand, random, sin, clamp, exp = math.Rand, math.random, math.sin, math.Clamp, math.exp
local WUP = Vector(0, 0, 1)

P.GONE = 0.6 -- org.brain from which there is no movement of any kind

function P.Gone(org)
	return org ~= nil and (org.headamputated or (org.brain or 0) >= P.GONE) and true or false
end

local function OrgOf(rag)
	return IsValid(rag) and (rag.organism or IsValid(rag.ply) and rag.ply.organism) or nil
end
function P.RagGone(rag)
	return IsValid(rag) and (rag.noHead or rag.headexploded) and true or P.Gone(OrgOf(rag))
end

---------------------------------------------------------------------------
-- shapes, in the degrees of sv_body_motor.lua
---------------------------------------------------------------------------
local LEGS = { h = 3, q = -1, b = 5, t = 46 }
local SHAPES = {
	decort = {
		-- fists one over the other on the breastbone
		{ sf = 9, hf = 13, R = { a = 34, o = 2, r = 58, e = 122, p = 25, w = 58 }, L = { a = 27, o = 2, r = 52, e = 112, p = 25, w = 62 } },
		-- up under the chin
		{ sf = 6, hf = 8, R = { a = 46, o = 8, r = 30, e = 142, p = 10, w = 66 }, L = { a = 42, o = 10, r = 34, e = 136, p = 10, w = 60 } },
		-- one side much stronger than the other
		{ sf = 7, st = 8, hf = 6, ht = 22, R = { a = 40, o = 3, r = 56, e = 130, p = 20, w = 64 }, L = { a = 14, o = 7, r = 24, e = 62, p = 30, w = 40 } },
	},
	decereb = {
		{ sf = -20, hf = -32, R = { a = 7, o = 17, r = -30, e = 4, p = 96, w = 52 }, L = { a = 9, o = 16, r = -30, e = 5, p = 96, w = 56 }, legs = { h = -7, q = 2, b = 2, t = 56 } },
		{ sf = -14, st = 6, hf = -26, ht = -16, R = { a = 6, o = 22, r = -34, e = 3, p = 100, w = 60 }, L = { a = 10, o = 15, r = -26, e = 8, p = 88, w = 46 }, legs = { h = -5, q = 4, b = 3, t = 52 } },
	},
	tuck = {
		{ sf = 40, hf = 30, R = { a = 42, o = 6, r = 46, e = 104, p = 10, w = 34 }, L = { a = 36, o = 8, r = 42, e = 112, p = 10, w = 38 }, legs = { h = 104, q = 4, b = 122, t = 34 } },
	},
}

-- how strong: trunk, head, arms, legs
local POWER = {
	fence = { 0.4, 0.5, 0.6, 0.35 },
	decort = { 0.5, 0.45, 0.95, 0.62 },
	decereb = { 0.66, 0.6, 0.74, 0.72 },
	tuck = { 0.42, 0.34, 0.5, 0.52 },
}

local function Begin(m)
	m.sub = m.data.sub or 1
	m.flip = random(2) == 1 -- the other way round
	m.late, m.live = {}, {}
	for _, limb in ipairs({ "AR", "AL", "LR", "LL", "T", "H" }) do m.late[limb] = rand(0, 0.7) end
	m.clonus = CurTime() + rand(4, 9)
end
-- stab wounds: curled round it, both arms pressed on the belly, slowly letting go
POWER.clutch = { 0.3, 0.28, 0.52, 0.2 }
SHAPES.clutch = {
	{ sf = 26, st = 6, hf = 26, ht = 10, R = { a = 20, o = 3, r = 62, e = 96, p = 20, w = 6 }, L = { a = 13, o = 4, r = 58, e = 84, p = 20, w = 4 }, legs = { h = 46, q = 6, b = 70, t = 22 } },
}
PRIO.clutch, INIT.clutch = 3, Begin
INIT.fence, INIT.decort, INIT.decereb, INIT.tuck = Begin, Begin, Begin, Begin
PRIO.fence, PRIO.decort, PRIO.decereb, PRIO.tuck = 3, 3, 3, 3

-- one body, the pose creeping into it limb by limb, held with a fine tremble that gets
-- finer, tighter and slacker again with every slow breath
local function Hold(m, t, now, w, add, shape, name)
	local k = POWER[name]
	local legs = shape.legs or LEGS
	local function On(limb, len) return Smooth((t - m.late[limb]) / (len or 1.5)) end
	-- hurt while it is held: everything pulls tighter for a few seconds and trembles harder
	local hurt = m.rag.hgPostureHurt and now - m.rag.hgPostureHurt or 9
	local surge = hurt < 3.4 and Smooth(hurt / 0.25) * (1 - Smooth((hurt - 1.4) / 2)) or 0
	local wave = 0.86 + 0.14 * sin(now * 0.8 + m.seed) + 0.3 * surge
	w.sf, w.st, w.sl = shape.sf or 0, (shape.st or 0) * (m.flip and -1 or 1), 0
	w.hf, w.ht, w.hl = shape.hf or 0, (shape.ht or 0) * (m.flip and -1 or 1), 0
	w.kT, w.kH = k[1] * wave * On("T", 2), k[2] * wave * On("H", 1.8)
	local fine = (0.5 + 0.9 * exp(-t * 0.16) + 1.5 * surge) * wave
	if surge > 0 and name ~= "tuck" and name ~= "clutch" then
		w.sf, w.hf = w.sf - 9 * surge, w.hf - 13 * surge
	end
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local from = m.flip and Other(side) or side
		local arm = On("A" .. side)
		Set(w, side, shape[from])
		-- the elbow closes last: it is the wrist and the fist that start
		w["e" .. side] = 22 + (shape[from].e - 22) * Smooth((t - m.late["A" .. side] - 0.2) / 1.5)
		Set(w, side, legs)
		w["kA" .. side] = k[3] * wave * arm
		w["kL" .. side] = m.data.legs == false and 0 or k[4] * wave * On("L" .. side, 1.9)
		local s = i * 1.7
		add["e" .. side] = fine * arm * sin(now * 55 + s)
		add["w" .. side] = 1.7 * fine * arm * sin(now * 49 + s)
		add["t" .. side] = 1.3 * fine * sin(now * 46 + s)
	end
	add.hf = 0.8 * fine * sin(now * 51)
	-- a foot that beats for a second or two, and stops
	if now > m.clonus then
		m.clonus = now + rand(7, 16)
		m.beat, m.beatTill = random(2) == 1 and "R" or "L", now + rand(1, 2.2)
	end
	if m.beatTill and now < m.beatTill and name ~= "tuck" then
		add["t" .. m.beat] = (add["t" .. m.beat] or 0) - 13 * math.abs(sin(now * 19)) * Smooth((m.beatTill - now) / 0.4)
	end
	m.rate, m.gain, m.top = 3.4, 9, 380
	Fist(m, true)
end

function PROG.decort(m, t, now, dt, w, add)
	Hold(m, t, now, w, add, SHAPES.decort[(m.sub - 1) % #SHAPES.decort + 1], "decort")
end
function PROG.decereb(m, t, now, dt, w, add)
	Hold(m, t, now, w, add, SHAPES.decereb[(m.sub - 1) % #SHAPES.decereb + 1], "decereb")
end
function PROG.tuck(m, t, now, dt, w, add)
	Hold(m, t, now, w, add, SHAPES.tuck[1], "tuck")
	-- it runs out of strength by itself
	local tired = 1 - 0.8 * Smooth((t - 2) / math.max(m.dur - 2, 2))
	for _, key in ipairs({ "kT", "kH", "kAR", "kAL", "kLR", "kLL" }) do w[key] = w[key] * tired end
	-- straight out of the fall: the arms are left behind, so that they go down on their face and
	-- not on their hands, and are only pulled in after that
	if m.data.fall then
		-- (nothing holds the hips either, or they would be pulled up and tip over backwards)
		local x = Smooth((t - 1.3) / 1.6)
		local trail = 1 - Smooth((t - 0.35) / 0.4)
		m.falling = t < 1.3
		for i = 1, 2 do
			local side = i == 1 and "R" or "L"
			if t < 1.3 then w["a" .. side], w["o" .. side], w["e" .. side], w["r" .. side] = 14, 22, 14, 0 end
			w["kA" .. side] = math.max(0.4 * trail, 0.4 * w["kA" .. side] * x)
			w["kL" .. side] = 0.2 * w["kL" .. side] * x
			w["h" .. side], w["b" .. side] = 80, 104 -- strong legs would push them up off the floor
		end
		w.kT, w.kH = 0.2 * w.kT * x, 0.35 * w.kH * x
	end
	Fist(m, tired > 0.5 and t > 1.4)
end

function PROG.clutch(m, t, now, dt, w, add)
	Hold(m, t, now, w, add, SHAPES.clutch[1], "clutch")
	local fall = m.data.fall and Smooth((t - 0.4) / 1.4) or 1
	-- one leg draws up and slides back out, again and again, slower every time
	local tired = Smooth((t - 1) / math.max(m.dur - 1.5, 3))
	m.walk = (m.walk or m.seed) + dt * Lerp(tired, 2.6, 0.7)
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local s = 0.5 + 0.5 * sin(m.walk + i * 2.4)
		w["h" .. side], w["b" .. side] = Lerp(s, 18, 62), Lerp(s, 26, 92)
		w["kL" .. side] = w["kL" .. side] * (1 - 0.75 * tired) * fall
		w["kA" .. side] = w["kA" .. side] * (1 - 0.6 * tired)
		add["t" .. side] = nil
	end
	-- short, hard breaths
	local breath = sin(now * Lerp(tired, 6.5, 2.4))
	add.sf, add.hf = 4 * breath * (1 - 0.5 * tired), 3 * breath
	w.st = 9 * sin(m.walk * 0.6) * (1 - tired)
	w.kT, w.kH = w.kT * (1 - 0.7 * tired) * fall, w.kH * (1 - 0.7 * tired)
	m.falling = m.data.fall and t < 1
	m.rate = m.data.fall and t < 1 and 9 or 4
	Fist(m, tired < 0.6)
end

function PROG.fence(m, t, now, dt, w, add)
	local s = m.flip and "L" or "R"
	local o = Other(s)
	local sign = s == "L" and 1 or -1
	local on = Smooth(t / 0.7)
	local k = POWER.fence
	-- the far arm sinks after a while, the bent one last
	local sink = Smooth((t - 3.5) / 4)
	Set(w, s, { a = 82 - 30 * sink, o = 34, r = 0, e = 9 + 14 * sink, p = 35, w = 30, h = 6, b = 7, t = 40, q = 3 })
	Set(w, o, { a = 58 - 14 * sink, o = 12, r = 34, e = 118 - 24 * sink, p = 10, w = 48, h = 24, b = 38, t = 26, q = 6 })
	w.st, w.sf, w.ht, w.hf = sign * 10, -5, sign * 52 * (1 - 0.5 * sink), -6
	w.kT, w.kH = k[1] * on, k[2] * on
	w["kA" .. s], w["kA" .. o] = k[3] * on * (1 - 0.6 * sink), k[3] * on * (1 - 0.35 * sink)
	w.kLR, w.kLL = k[4] * on * (1 - 0.5 * sink), k[4] * on * (1 - 0.5 * sink)
	-- knocked out on their feet: goes over like a board
	if m.data.fall and t < 1.1 then
		m.falling = true
		w.kT, w.kH, w.kLR, w.kLL = 0.75, 0.6, 0.8, 0.8
		w.hR, w.hL, w.bR, w.bL, w.tR, w.tL = 2, 4, 3, 4, 10, 10
		m.rate = 14
	else
		m.falling = nil
	end
	if m.data.legs == false then w.kLR, w.kLL = 0, 0 end
	local fine = 1.3 * on * (1 - 0.6 * sink)
	add["e" .. s], add["e" .. o], add["w" .. s] = fine * sin(now * 53), fine * sin(now * 47), 1.6 * fine * sin(now * 50)
	m.rate, m.gain, m.top = 6, 11, 480
	Fist(m, true)
end

---------------------------------------------------------------------------
-- the knees give and they fold forward over them
---------------------------------------------------------------------------
PRIO.kneel = 7
INIT.kneel = function(m)
	if INIT.fold(m) == false then return false end
	m.dur = rand(0.62, 0.78) * (m.data.slow or 1)
	m.ends = m.start + m.dur + 0.12
	m.pitch, m.bend, m.lean = rand(98, 112), rand(20, 34), rand(-12, 12)
	-- the legs stay drawn up under them for a while
	m.next = m.next or m.data.clutch and { "clutch", { time = rand(9, 15), prio = 3, ease = 0.02, wait = true, fall = true } } or { "tuck", { time = rand(4, 8), prio = 3, ease = 0.02, wait = true, fall = true } }
end
local KNEEL = { gain = 20, top = 560, spin = 1000, push = 10500 }
PROG.kneel = function(m, t, now, dt)
	local BD, body, Pt = hg.BodyDrive, m.body, m.parts
	local x = t / m.dur
	Fist(m, false)
	if x >= 1 then return end
	-- down first, straight; the head only nods. Then all of it goes over
	local down = clamp(x / 0.5, 0, 1) ^ 1.7
	local over = clamp((x - 0.36) / 0.6, 0, 1)
	over = over * over * (1.6 - 0.6 * over)
	local hold = 1 - 0.7 * Smooth((x - 0.86) / 0.14)
	m.at = m.at + m.go * dt
	m.go = m.go * exp(-dt * 4)
	local root = Vector(m.at.x, m.at.y, m.floor + Lerp(down, m.h0, 13) + 5 * over) + m.front * (3 * down + 12 * over)
	local up = M.RotAbout(M.RotAbout(WUP, m.left, 7 * down + m.pitch * over), m.front, m.lean * over)
	local front = m.front - up * m.front:Dot(up)
	if front:LengthSqr() < 0.02 then front = -WUP end
	front:Normalize()
	local ang, k = { pelvis = BD.PelvisAng(up, front) }, {}
	local left = up:Cross(front)
	local chest = M.RotAbout(up, left, 10 * down + m.bend * over)
	ang.spine = BD.SpineAng(chest, left:Cross(chest))
	local head = M.RotAbout(chest, left, 26 * down + 12 * over)
	ang.head = BD.HeadAng(head, left:Cross(head))
	BD.Place(body, root, ang)
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local th = Pt["th" .. side]
		if th then
			local hip = LocalToWorld(th.off, angle_zero, root, ang.pelvis)
			-- the feet are left behind under the seat, soles up
			local foot = m.feet[side]
			-- they stay where the knees came down, the hips go on over them
			local under = Vector(hip.x, hip.y, foot.z) - m.front * (11 + 12 * over)
			foot = LerpVector(down, foot, under)
			local toe = (m.front * (1 - 1.5 * down) - WUP * (0.4 + 0.6 * down)):GetNormalized()
			BD.Leg(body, ang, side, hip, foot + WUP * (2.5 * down), m.front, m.left, toe)
			local s = 0.75 * hold
			k["th" .. side], k["ca" .. side], k["ft" .. side] = s, s, s
		end
	end
	-- the arms hang down beside them, they catch nothing. Or both hands go to the wound
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		if m.data.clutch and Pt["up" .. side] then
			BD.ArmPose(ang, side, chest, left:Cross(chest), left, 24, 6, 60, 92)
			local s = 0.5 * hold * Smooth(t / 0.25)
			k["up" .. side], k["fo" .. side], k["ha" .. side] = s, s, s * 0.6
		elseif Pt["up" .. side] then
			local s = i == 1 and -1 or 1
			local arm = (M.RotAbout(-chest, left, -24 * over) + left * (0.26 * s)):GetNormalized()
			local hinge = (left - arm * left:Dot(arm)):GetNormalized()
			ang["up" .. side], k["up" .. side] = arm:AngleEx(hinge), 0.35 * hold
			if Pt["fo" .. side] then ang["fo" .. side], k["fo" .. side] = arm:AngleEx(hinge), 0.3 * hold end
		end
	end
	k.pelvis, k.spine, k.head = 0.62 * hold, 0.5 * hold, 0.2 * hold
	BD.Follow(body, root, ang, k, dt, KNEEL)
end

---------------------------------------------------------------------------
-- used by the rest
---------------------------------------------------------------------------
P.Kinds = { fencing = "fence", decorticate = "decort", decerebrate = "decereb", "fence", "decort", "decereb" }

-- A cut throat has its own way of lying there (sv_neck_anim.lua), but only as long as the brain still
-- sends anything sensible. Hurt in the head and out, or in a fit, the body does what the brain does:
-- every posture and every kind of seizure goes over it, and the hands come off the neck
function hg.BrainOverNeck(org)
	if not org or org.headamputated then return false end
	if org.seizureActive or org.brainfuckv2Posture then return true end
	if not org.otrub then return false end
	return (org.hgPostureForced or org.hgPostureWant or org.hgPostureVariant or hg.HasHeadTrauma and hg.HasHeadTrauma(org)) and true or false
end

-- keeps the pose going for `secs` more. kind: a name or number of P.Kinds
function P.Play(rag, kind, sub, secs, o)
	local name = P.Kinds[kind] or kind
	if not PROG[name] or not IsValid(rag) or P.RagGone(rag) then return false end
	local m = M.Get(rag)
	if m and m.name == name then
		m.ends = math.max(m.ends, CurTime() + secs)
		m.fadeOut = 0.45
		return true
	end
	o = o or {}
	return M.Start(rag, name, { time = secs, ease = o.ease or 0.3, sub = sub, legs = o.legs })
end

function P.Stop(rag, secs)
	local m = IsValid(rag) and M.Get(rag)
	if not m or m.prio ~= 3 or not SHAPES[m.name] and m.name ~= "fence" then return end
	m.fadeOut = math.max(secs or 1.2, 0.1)
	m.ends = math.min(m.ends, CurTime() + m.fadeOut)
end

---------------------------------------------------------------------------
-- what it was that brought them down decides how they go
--   blunt   hit on the head: stiff as a board, arms up, then the arms drawn in
--   gun     sv_body_motor.lua (fold, crumple) and kneel; everything stretched afterwards
--   stab    both hands on the wound, down on the knees and over it, curled up
---------------------------------------------------------------------------
hook.Add("HomigradDamage", "hg_trauma_kind", function(victim, dmgInfo, hitgroup)
	if not IsValid(victim) then return end
	local org = victim.organism
	if not victim:IsPlayer() and hg.RagdollOwner then
		local ply = hg.RagdollOwner(victim)
		org = IsValid(ply) and ply.organism or org
	end
	if not org or dmgInfo:GetDamage() < 4 then return end
	local kind = dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) and "gun" or dmgInfo:IsDamageType(DMG_SLASH) and "stab" or dmgInfo:IsDamageType(DMG_CLUB + DMG_CRUSH) and "blunt"
	if not kind then return end
	org.hgTrauma, org.hgTraumaAt, org.hgTraumaHead = kind, CurTime(), hitgroup == HITGROUP_HEAD
	org.hgTraumaUp = victim:IsPlayer() and not IsValid(victim.FakeRagdoll)
end)
hook.Add("Org Clear", "hg_trauma_kind", function(org) org.hgTrauma, org.hgTraumaAt, org.hgTraumaHead, org.hgTraumaUp = nil, nil, nil, nil end)

local function GoDown(rag, org, dead)
	if not IsValid(rag) or not rag:IsRagdoll() or not org or rag.hgFellFrom or org.hgNeckSlashActive and not hg.BrainOverNeck(org) then return end
	if P.RagGone(rag) and org.hgTrauma ~= "stab" or M.Busy(rag, 4) then return end
	local ago = CurTime() - (org.hgTraumaAt or 0)
	if org.hgTrauma == "blunt" and org.hgTraumaHead and org.hgTraumaUp and ago < 0.7 then
		rag.hgFellFrom = "blunt"
		M.Start(rag, "fence", { time = rand(6, 11), ease = 0.03, fall = true })
	elseif org.hgTrauma == "stab" and not org.hgTraumaHead and ago < (dead and 4 or 2) then
		rag.hgFellFrom = "stab"
		if not M.Start(rag, "kneel", { clutch = true, slow = 1.5 }) then
			M.Start(rag, "clutch", { time = rand(8, 13), ease = 0.3 })
		end
	end
end
hook.Add("RagdollDeath", "hg_trauma_fall", function(ply, rag)
	GoDown(rag, IsValid(rag) and rag.organism or IsValid(ply) and ply.organism, true)
end)
hook.Add("Fake", "hg_trauma_fall", function(ply, rag)
	local org = IsValid(ply) and ply.organism
	if not org or CurTime() - (org.hgTraumaAt or 0) > 2 then return end
	timer.Simple(0, function()
		if IsValid(ply) and IsValid(rag) and ply:Alive() and (org.otrub or (org.consciousness or 1) < 0.4) then GoDown(rag, org) end
	end)
end)

-- which pose a hurt brain takes, once per body
function P.KindFor(rag, org, kind)
	if kind == "fencing" or not org or not org.hgTrauma then return kind end
	if org.hgPostureForced then return kind end
	local how = org.hgTrauma
	if rag.hgPostureHow ~= how then
		rag.hgPostureHow, rag.hgPostureKind = how, nil
	end
	-- the arms come off the chest and everything stretches once it has gone deeper
	if rag.hgPostureKind == "decorticate" and (org.brain or 0) >= 0.46 then rag.hgPostureKind = "decerebrate" end
	if not rag.hgPostureKind then
		local r = random()
		rag.hgPostureKind = how == "gun" and (r < 0.65 and "decerebrate" or "decorticate") or how == "blunt" and (r < 0.2 and "decerebrate" or "decorticate") or "decorticate"
	end
	return rag.hgPostureKind
end

-- the brain is gone: whatever still ran in the body ends with it
hook.Add("Org Think", "hg_brain_gone", function(owner, org)
	if not org or not P.Gone(org) then
		if org then org.hgBrainGone = nil end
		return
	end
	if org.hgBrainGone then return end
	org.hgBrainGone = true
	if org.seizureActive and hg.StopSeizure then hg.StopSeizure(org) end
	org.seizure = 0
	if hg.ClearPosture then hg.ClearPosture(org) end
	local rag = IsValid(owner) and (owner:IsRagdoll() and owner or owner:IsPlayer() and owner.FakeRagdoll) or nil
	if IsValid(rag) and hg.Euphoria and hg.Euphoria.Stop then hg.Euphoria.Stop(rag, true) end
end)