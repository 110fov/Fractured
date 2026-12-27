-- The people who are not there (Homicide Fractured). The server only says "now, this kind,
-- looking like him" (hg.FracGhost, autorun/sh_weirdevents.lua) to the one who is to see it; the
-- figure itself lives on that one machine. So it moves with every frame instead of with every
-- packet, walks round corners, steps up kerbs, and costs nobody else anything.
--
-- pass    comes round a corner, runs close by you and round the next one
-- peek    stands at the edge of what you see; look at it and it bolts
-- follow  walks behind you, stands still while you look
-- circle  runs rings round you, closer and closer
-- crowd   people standing about, all of them facing you. Look away and they are gone
-- charge  stands there, then comes at you with everything it has
-- creep   the same, but not the way a person runs
-- behind  is right behind you. It waits until you turn round
if SERVER then return end
hg = hg or {}

local rand, random, sin, cos, min, max, abs, clamp = math.Rand, math.random, math.sin, math.cos, math.min, math.max, math.abs, math.Clamp
local UP = Vector(0, 0, 1)
local list = {}

---------------------------------------------------------------------------
-- black eyes. On a ghost for good, on real people for a few seconds
---------------------------------------------------------------------------
local eyeSlots = {}
local function Eyes(ent)
	local mdl = ent:GetModel() or ""
	local s = eyeSlots[mdl]
	if s then return s end
	s = {}
	for i, m in ipairs(ent:GetMaterials() or {}) do
		m = string.GetFileFromFilename(m:lower())
		if (m:find("eye", 1, true) or m:find("pupil", 1, true) or m:find("iris", 1, true)) and not m:find("brow", 1, true) and not m:find("lash", 1, true) and not m:find("glass", 1, true) and not m:find("wear", 1, true) and i <= 32 then s[#s + 1] = i - 1 end
	end
	eyeSlots[mdl] = s
	return s
end
local black
local function Black()
	black = black or CreateMaterial("FracBlackEye1", "VertexLitGeneric", { ["$basetexture"] = "vgui/black", ["$model"] = 1, ["$color2"] = "[0 0 0]", ["$envmap"] = "env_cubemap", ["$envmaptint"] = "[.05 .05 .055]" })
	return "!FracBlackEye1"
end
local dark = {} -- ent -> { until, { slot -> what was there } }
function hg.FracBlackEyes(ent, secs)
	if not IsValid(ent) then return end
	local slots = Eyes(ent)
	if #slots == 0 then return end
	local d = dark[ent]
	if not d then
		d = { 0, {} }
		dark[ent] = d
		for _, i in ipairs(slots) do d[2][i] = ent:GetSubMaterial(i) or "" end
	end
	d[1] = max(d[1], RealTime() + secs)
	for _, i in ipairs(slots) do ent:SetSubMaterial(i, Black()) end
end
local function Light(ent, d)
	if IsValid(ent) then for i, m in pairs(d[2]) do if ent:GetSubMaterial(i) == "!FracBlackEye1" then ent:SetSubMaterial(i, m ~= "!FracBlackEye1" and m or nil) end end end
	dark[ent] = nil
end

---------------------------------------------------------------------------
-- the ground, the walls and what can be seen
---------------------------------------------------------------------------
local MINS, MAXS = Vector(-13, -13, 0), Vector(13, 13, 50)
local MASK = MASK_PLAYERSOLID_BRUSHONLY
local function Floor(pos, up, down)
	local tr = util.TraceHull({ start = pos + UP * (up or 30), endpos = pos - UP * (down or 110), mins = Vector(-8, -8, 0), maxs = Vector(8, 8, 1), mask = MASK })
	if tr.Hit and not tr.StartSolid and tr.HitNormal.z > 0.6 then return tr.HitPos, tr.SurfaceProps end
end
-- how far you can go that way
local function Room(from, dir, dist)
	local tr = util.TraceHull({ start = from + UP * 20, endpos = from + UP * 20 + dir * dist, mins = MINS, maxs = MAXS, mask = MASK })
	return tr.StartSolid and 0 or tr.Fraction * dist
end
local function Sees(from, to)
	return not util.TraceLine({ start = from, endpos = to, mask = MASK_OPAQUE }).Hit
end
local function Dir(yaw) return Angle(0, yaw, 0):Forward() end

-- somewhere you can walk to from here in a straight line, at this angle from the view
local function Spot(at, yaw, near, far)
	for _ = 1, 3 do
		local d = Dir(yaw + rand(-12, 12))
		local room = Room(at, d, rand(near, far)) - 6
		if room >= near then
			local p = Floor(at + d * room, 40, 160)
			if p and abs(p.z - at.z) < 130 then return p end
		end
	end
end
-- out of sight, and round one corner from `corner`
local function Hidden(eye, corner, from)
	for i = 0, 11 do
		local yaw = (corner - from):Angle().y + (i % 2 == 0 and 1 or -1) * (20 + i * 13)
		local d = Dir(yaw)
		local room = Room(corner, d, rand(160, 420)) - 6
		if room > 90 then
			local p = Floor(corner + d * room, 40, 160)
			if p and not Sees(eye, p + UP * 55) and not Sees(eye, p + UP * 12) then return p end
		end
	end
end

---------------------------------------------------------------------------
-- one of them
---------------------------------------------------------------------------
local function Seq(e, ...)
	for _, n in ipairs({ ... }) do
		local s = e:LookupSequence(n)
		if s and s > 0 then return s end
	end
	return 0
end
local GAITS = {
	-- (the one the players themselves run with, as fast as it goes for them)
	run = { { "run_all_02", "run_all_01", "run_all" }, 265, 62, 1.1 },
	panic = { { "run_all_panicked_01", "run_all_panicked_02", "run_all_01" }, 265, 62 },
	walk = { { "walk_all", "walk_all_moderate" }, 100, 36 },
	stand = { { "idle_all_01", "idle_all_02" }, 0, 0 },
	scared = { { "idle_all_scared", "idle_all_01" }, 0, 0 },
	creep = { { "zombie_run_fast", "zombie_run", "run_all_panicked_01" }, 230, 44 },
	loom = { { "zombie_idle_01", "idle_all_01" }, 0, 0 },
}

local function Look(who)
	local out = { mdl = who:GetModel(), skin = who:GetSkin(), col = who.GetPlayerColor and who:GetPlayerColor() or Vector(0.4, 0.4, 0.4), bg = {}, sub = {} }
	for i = 0, who:GetNumBodyGroups() - 1 do out.bg[i] = who:GetBodygroup(i) end
	for i = 0, 31 do local m = who:GetSubMaterial(i) if m and m ~= "" and m:sub(1, 5) ~= "!Frac" then out.sub[i] = m end end
	out.acc = who.GetNetVar and who:GetNetVar("Accessories") or who.PredictedAccessories
	return out
end

local FLAT = Material("models/debug/debugwhite")
local function Make(who, pos, yaw)
	local l = Look(IsValid(who) and who or LocalPlayer())
	if not l.mdl or l.mdl == "" then return end
	local e = ClientsideModel(l.mdl, RENDERGROUP_BOTH)
	if not IsValid(e) then return end
	e:SetSkin(l.skin or 0)
	for i, v in pairs(l.bg) do e:SetBodygroup(i, v) end
	for i, v in pairs(l.sub) do e:SetSubMaterial(i, v) end
	e.GetPlayerColor = function() return l.col end
	e.shouldTransmit, e.hgGhost = true, true
	e:SetPos(pos)
	e:SetAngles(Angle(0, yaw, 0))
	local g = { e = e, pos = pos, z = pos.z, yaw = yaw, face = yaw, alpha = 0, want = 1, fadeIn = 0.35, fadeOut = 0.5, at = CurTime(), gone = 0, turn = 0, acc = l.acc, speed = 0, twitch = 0, seed = random(999) }
	e.RenderOverride = function(self, flags)
		if g.alpha <= 0.004 then return end
		if g.black then
			render.SuppressEngineLighting(true)
			render.SetColorModulation(0, 0, 0)
			render.MaterialOverride(FLAT)
			self:DrawModel(flags)
			render.MaterialOverride()
			render.SetColorModulation(1, 1, 1)
			render.SuppressEngineLighting(false)
			return
		end
		render.SetBlend(g.alpha)
		self:DrawModel(flags)
		if g.acc and RenderAccessories then pcall(RenderAccessories, self, g.acc) end
		render.SetBlend(1)
	end
	list[#list + 1] = g
	return g
end

local function Drop(g)
	if IsValid(g.e) then
		for _, m in pairs(g.e.modelAccess or {}) do if IsValid(m) then m:Remove() end end
		dark[g.e] = nil
		g.e:Remove()
	end
	g.e, g.dead = nil, true
end

local function Gait(g, name, rate)
	g.rate = (rate or 1) * (GAITS[name][4] or 1)
	if g.gait == name then return end
	g.gait = name
	local d = GAITS[name]
	g.e:ResetSequence(Seq(g.e, unpack(d[1])))
	g.e:SetCycle(rand(0, 1))
	g.stride, g.own = d[3], d[2]
end

local function Fade(g, secs) g.want, g.fadeOut = 0, secs or 0.5 end

local STEPS = { "player/footsteps/concrete1.wav", "player/footsteps/concrete2.wav", "player/footsteps/concrete3.wav", "player/footsteps/concrete4.wav" }
-- towards goal, round whatever stands in the way. true: there. nil: no way on
local function Walk(g, goal, speed, dt, reach)
	local to = goal - g.pos
	to.z = 0
	local far = to:Length()
	if far < (reach or 14) then g.speed = 0 return true end
	g.speed = math.Approach(g.speed, speed, dt * 900)
	local now = CurTime()
	if now > (g.look or 0) then
		g.look = now + 0.09
		local want = to:Angle().y
		local best
		local side = g.side or 1
		for _, off in ipairs({ 0, 22, -22, 46, -46, 74, -74, 104, -104, 140 }) do
			local y = want + off * side
			if Room(g.pos, Dir(y), min(58, far)) >= min(56, far) - 1 then best = y if abs(off) > 40 then g.side = off * side > 0 and 1 or -1 end break end
		end
		if not best then g.stuck = (g.stuck or 0) + 1 g.speed = 0 if g.stuck > 6 then return nil end else g.stuck, g.heading = 0, best end
	end
	if not g.heading then return false end
	g.yaw = math.ApproachAngle(g.yaw, g.heading, dt * 420)
	local step = Dir(g.yaw) * g.speed * dt
	local p, prop = Floor(g.pos + step, 26, 90)
	if not p then
		-- a drop: it does not fall off things, it stops being there
		g.stuck = (g.stuck or 0) + 1
		if g.stuck > 6 then return nil end
		return false
	end
	g.pos = p
	g.z = Lerp(min(dt * 13, 1), g.z, p.z)
	g.gone = g.gone + step:Length2D()
	if g.stride > 0 and g.gone > g.stride and not g.quiet then
		g.gone = 0
		local d = util.GetSurfaceData(prop or 0)
		g.foot = not g.foot
		local snd = d and (g.foot and d.stepLeftSound or d.stepRightSound)
		if snd and snd ~= "" then EmitSound(snd, p, 0, CHAN_AUTO, 0.75 * g.alpha, 74, 0, random(94, 106)) else sound.Play(STEPS[random(4)], p, 72, random(94, 106), 0.7 * g.alpha) end
	end
	g.face = g.yaw
	return false
end

local function Turn(g, at, dt, rate)
	g.face = math.ApproachAngle(g.face, (at - g.pos):Angle().y, dt * (rate or 240))
	g.yaw = g.face
	g.speed = 0
end

---------------------------------------------------------------------------
-- when it gets you
---------------------------------------------------------------------------
local SCARE = {}
for _, p in ipairs({ "npc/fast_zombie/fz_scream1.wav", "npc/stalker/go_alert2a.wav", "npc/fast_zombie/fz_frenzy1.wav", "npc/zombie/zombie_alert1.wav", "lurker_scream.wav", "npc/antlion_guard/angry1.wav" }) do
	if file.Exists("sound/" .. p, "GAME") then SCARE[#SCARE + 1] = p end
end
local face -- { g, at }
local function Jump(g)
	if face then return end
	face = { g = g, at = RealTime(), len = rand(0.42, 0.62) }
	g.jump, g.alpha, g.want = true, 1, 1
	Gait(g, "loom")
	hg.FracBlackEyes(g.e, 60)
	if #SCARE > 0 then surface.PlaySound(SCARE[random(#SCARE)]) end
	surface.PlaySound("physics/body/body_medium_impact_hard" .. random(6) .. ".wav")
	if ViewPunch then ViewPunch(Angle(rand(-9, -5), rand(-5, 5), rand(-6, 6))) end
	if hg.FracGlitch then hg.FracGlitch(1, 0.75) end
	util.ScreenShake(LocalPlayer():GetPos(), 9, 22, 0.7, 200)
	net.Start("frac_ghost")
	net.SendToServer()
end

---------------------------------------------------------------------------
-- what they do. c: everything about you this frame
---------------------------------------------------------------------------
local KINDS = {}

KINDS.pass = {
	start = function(c, who)
		local s = random(2) == 1 and 1 or -1
		for try = 1, 6 do
			local A = Spot(c.pos, c.yaw + s * rand(22, 62), 170, 620)
			local from = A and Hidden(c.eye, A, c.pos)
			if from or A and try > 4 and A:Distance(c.pos) > 420 then
				local g = Make(who, from or A, 0)
				if not g then return end
				local near = Floor(c.pos + c.fwd * rand(70, 170) - c.right * (s * rand(20, 70)), 40, 120) or c.pos
				local B = Spot(c.pos, c.yaw - s * rand(35, 110), 170, 620) or A
				g.path = { A, near, B, Hidden(c.eye, B, c.pos) }
				g.fadeIn = from and 0.01 or 0.5
				g.yaw = (A - g.pos):Angle().y
				g.pace = rand(225, 285)
				Gait(g, random(3) == 1 and "panic" or "run", g.pace / 265)
				return g
			end
			s = -s
		end
	end,
	think = function(g, c, dt)
		local there = Walk(g, g.path[1], g.pace, dt, 40)
		-- close enough to feel it go by
		if not g.brushed and g.pos:DistToSqr(c.pos) < 75 * 75 then
			g.brushed = true
			sound.Play("player/clothes_generic_foley_0" .. random(5) .. ".wav", g.pos + UP * 45, 75, random(90, 105), 1)
			if ViewPunch then ViewPunch(Angle(0, 0, rand(-2.5, 2.5))) end
		end
		if there then table.remove(g.path, 1) g.look = 0 end
		if there == nil or #g.path == 0 or g.age > 9 then Fade(g, Sees(c.eye, g.pos + UP * 50) and 0.45 or 0.05) end
	end,
}

KINDS.peek = {
	start = function(c, who)
		for _ = 1, 8 do
			local s = random(2) == 1 and 1 or -1
			local A = Spot(c.pos, c.yaw + s * rand(26, 50), 210, 760)
			if A and Sees(c.eye, A + UP * 55) then
				local away = Hidden(c.eye, A, c.pos)
				if away or random(3) == 1 then
					local g = Make(who, A, (c.pos - A):Angle().y)
					if not g then return end
					g.away = away
					Gait(g, random(2) == 1 and "scared" or "stand")
					return g
				end
			end
		end
	end,
	think = function(g, c, dt)
		if not g.run then
			Turn(g, c.pos, dt)
			g.seen = (g.seen or 0) + (c.Look(g) > 0.965 and c.Clear(g) and dt or 0)
			if g.seen > g.nerve or c.pos:DistToSqr(g.pos) < 110 * 110 or g.age > 16 then
				g.run = true
				sound.Play("player/clothes_generic_foley_0" .. random(5) .. ".wav", g.pos + UP * 45, 75, 110, 1)
				if g.away then Gait(g, "run", 1.12) else Fade(g, 0.35) end
			end
		elseif g.away then
			local there = Walk(g, g.away, 295, dt, 30)
			if there or there == nil or g.age > 22 then Fade(g, 0.1) end
		end
	end,
	init = function(g) g.nerve = rand(0.25, 0.7) end,
}

KINDS.follow = {
	start = function(c, who)
		local A = Spot(c.pos, c.yaw + 180 + rand(-40, 40), 190, 420)
		if not A then return end
		local g = Make(who, A, c.yaw)
		if g then Gait(g, "walk") g.gap = rand(95, 150) end
		return g
	end,
	think = function(g, c, dt)
		local seen = c.Look(g) > 0.5 and c.Clear(g)
		if seen then
			Gait(g, "stand")
			g.speed = 0
			g.seen = (g.seen or 0) + dt
			if g.seen > 0.5 and not g.dark then g.dark = true hg.FracBlackEyes(g.e, 60) end
			if g.seen > 1.6 then
				if hg.FracGlitch then hg.FracGlitch(0.5, 0.2) end
				Fade(g, 0.12)
			end
		else
			local far = g.pos:Distance(c.pos)
			if far > g.gap then
				local fast = far > 330
				Gait(g, fast and "run" or "walk", fast and 0.9 or 1.15)
				if Walk(g, c.pos, fast and 240 or 118, dt, g.gap) == nil then Fade(g, 0.2) end
			else
				Gait(g, "stand")
				Turn(g, c.pos, dt)
			end
			-- it has been there the whole time
			if g.age > 13 and not g.said then
				g.said = true
				sound.Play("ambient/levels/citadel/strange_talk" .. random(3, 11) .. ".wav", c.eye - c.fwd * 30, 70, random(74, 90), 1)
			elseif g.age > 24 then Fade(g, 0.3) end
		end
	end,
}

KINDS.circle = {
	start = function(c, who)
		local A = Spot(c.pos, c.yaw + rand(-60, 60), 190, 520)
		if not A then return end
		local g = Make(who, A, 0)
		if not g then return end
		g.a, g.way, g.r, g.turns = (A - c.pos):Angle().y, random(2) == 1 and 1 or -1, 240, rand(5, 8.5)
		Gait(g, "run", 1.1)
		return g
	end,
	think = function(g, c, dt)
		local a = (g.pos - c.pos):Angle().y
		g.r = max(g.r - dt * 17, 105)
		local want = Floor(c.pos + Dir(a + g.way * 38) * g.r, 40, 120) or c.pos + Dir(a + g.way * 38) * g.r
		local there = Walk(g, want, 290, dt, 6)
		if there == nil then g.way, g.stuck, g.bumps = -g.way, 0, (g.bumps or 0) + 1 end
		if g.age > g.turns or (g.bumps or 0) > 2 then
			if g.mean then g.kind, g.t0, g.wait = KINDS.charge, CurTime(), 0.15 g.mean = nil return end
			Fade(g, 0.4)
		end
	end,
	init = function(g, d) g.mean = d > 0.5 and random() < 0.4 end,
}

KINDS.crowd = {
	many = function(d) return random(3, 4 + math.floor(4 * d)) end,
	start = function(c, who, i)
		for _ = 1, 4 do
			local A = Spot(c.pos, c.yaw + rand(-48, 48), 150, 620)
			if A and Sees(c.eye, A + UP * 50) then
				for _, o in ipairs(list) do if o.pos:DistToSqr(A) < 42 * 42 then A = nil break end end
			end
			if A then
				local g = Make(who, A, (c.pos - A):Angle().y)
				if g then Gait(g, "stand", 0.25) g.fadeIn = 0.05 end
				return g
			end
		end
	end,
	think = function(g, c, dt)
		Turn(g, c.pos, dt, 900)
		if g.age > 0.8 and not g.dark then g.dark = true hg.FracBlackEyes(g.e, 60) end
		-- not while you watch
		if g.age > 0.7 and c.Look(g) < 0.42 or g.age > 5.5 then Fade(g, 0.02) end
		if g.pos:DistToSqr(c.pos) < 80 * 80 then Fade(g, 0.02) end
	end,
}

KINDS.charge = {
	start = function(c, who)
		for _ = 1, 8 do
			local A = Spot(c.pos, c.yaw + rand(-34, 34), 330, 950)
			if A and Sees(c.eye, A + UP * 50) then
				local g = Make(who, A, (c.pos - A):Angle().y)
				if g then Gait(g, "stand") g.wait = rand(0.9, 1.9) end
				return g
			end
		end
	end,
	think = function(g, c, dt)
		local t = CurTime() - (g.t0 or g.at)
		if t < g.wait then
			Turn(g, c.pos, dt)
			if t > g.wait - 0.45 and not g.dark then g.dark = true hg.FracBlackEyes(g.e, 60) end
			return
		end
		if not g.off then
			g.off = CurTime()
			Gait(g, g.creepy and "creep" or random(2) == 1 and "panic" or "run", g.creepy and 1.5 or 1.3)
			sound.Play(g.creepy and "npc/fast_zombie/fz_alert_close1.wav" or "ambient/creatures/town_child_scream1.wav", g.pos + UP * 60, 82, g.creepy and 80 or random(55, 70), 0.9)
		end
		-- the nearer, the faster
		local far = g.pos:Distance(c.pos)
		local there = Walk(g, c.pos, 330 + 90 * clamp(1 - far / 500, 0, 1), dt, 44)
		if there or far < 48 then
			if not c.busy then Jump(g) else Fade(g, 0.1) end
		elseif there == nil or CurTime() - g.off > 7 then Fade(g, 0.25) end
	end,
}
KINDS.creep = {
	start = function(c, who)
		local g = KINDS.charge.start(c, who)
		if g then g.creepy = true Gait(g, "loom") hg.FracBlackEyes(g.e, 60) end
		return g
	end,
	think = KINDS.charge.think,
}

KINDS.behind = {
	start = function(c, who)
		local A = Spot(c.pos, c.yaw + 180, 40, 58)
		if not A then return end
		local g = Make(who, A, c.yaw)
		if not g then return end
		g.quiet = true
		hg.FracBlackEyes(g.e, 60)
		Gait(g, "loom", 0.4)
		sound.Play("ambient/creatures/town_scared_breathing" .. random(2) .. ".wav", c.eye - c.fwd * 24, 62, 78, 0.9)
		return g
	end,
	think = function(g, c, dt)
		-- it keeps its place at your back as you walk
		if c.Look(g) < 0.25 then
			local far = g.pos:Distance(c.pos)
			if far > 62 then
				Gait(g, "walk", 1.2)
				if Walk(g, c.pos, min(80 + (far - 62) * 6, 330), dt, 50) == nil then Fade(g, 0.1) end
			else Gait(g, "loom", 0.4) Turn(g, c.pos, dt, 700) end
			if g.age > 17 then Fade(g, 0.2) end
		elseif c.Clear(g) and g.pos:Distance(c.pos) < 130 then
			if not c.busy then Jump(g) else Fade(g, 0.05) end
		else Fade(g, 0.05) end
	end,
}

-- yourself, a long way off, looking at you. Half a second in the corner of your eye and it is gone
KINDS.self = {
	start = function(c)
		for _ = 1, 10 do
			local s = random(2) == 1 and 1 or -1
			local A = Spot(c.pos, c.yaw + s * rand(48, 150), 300, 1100)
			if A and Sees(c.eye, A + UP * 55) then
				local g = Make(c.lp, A, (c.pos - A):Angle().y)
				if not g then return end
				g.quiet, g.fadeIn, g.nerve = true, 0.01, rand(0.45, 1)
				Gait(g, "stand")
				return g
			end
		end
	end,
	think = function(g, c, dt)
		Turn(g, c.pos, dt)
		if c.Look(g) > 0.62 and c.Clear(g) then g.seen = (g.seen or 0) + dt end
		if (g.seen or 0) > g.nerve or g.age > 45 or c.pos:DistToSqr(g.pos) < 160 * 160 then Fade(g, 0.01) end
	end,
}
-- a black figure that watches from afar. It does not fade when you see it, it is not there
KINDS.watch = {
	start = function(c, who)
		for _ = 1, 10 do
			local s = random(2) == 1 and 1 or -1
			local A = Spot(c.pos, c.yaw + s * rand(46, 140), 380, 1500)
			if A and Sees(c.eye, A + UP * 55) then
				local g = Make(who, A, (c.pos - A):Angle().y)
				if not g then return end
				g.black, g.quiet, g.fadeIn = true, true, 0.01
				Gait(g, "stand")
				return g
			end
		end
	end,
	think = function(g, c, dt)
		Turn(g, c.pos, dt)
		if c.Look(g) > 0.72 and c.Clear(g) then g.seen = (g.seen or 0) + dt end
		if (g.seen or 0) > 0.13 or g.age > 60 or c.pos:DistToSqr(g.pos) < 200 * 200 then Fade(g, 0.01) end
	end,
}
-- and the same one, when it does not stay where it is
KINDS.blackcharge = {
	start = function(c, who) local g = KINDS.charge.start(c, who) if g then g.black = true end return g end,
	think = KINDS.charge.think,
}
KINDS.blackbehind = {
	start = function(c, who) local g = KINDS.behind.start(c, who) if g then g.black = true end return g end,
	think = KINDS.behind.think,
}

---------------------------------------------------------------------------
local function You()
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	local rag = lp:GetNWEntity("FakeRagdoll")
	local eye, ang = hg.viewAt or EyePos(), lp:EyeAngles()
	local c = { lp = lp, eye = eye, yaw = ang.y, fwd = Dir(ang.y), aim = ang:Forward(), pos = IsValid(rag) and rag:GetPos() or lp:GetPos(), busy = IsValid(rag) or lp:InVehicle() }
	c.right = Dir(ang.y - 90)
	c.pos = Floor(c.pos, 40, 200) or c.pos
	function c.Look(g) return (g.pos + UP * 52 - eye):GetNormalized():Dot(c.aim) end
	function c.Clear(g) return Sees(eye, g.pos + UP * 58) or Sees(eye, g.pos + UP * 30) end
	return c
end

local function Spawn(kind, looks)
	local k = KINDS[kind]
	local c = k and You()
	if not c or not c.lp:Alive() then return end
	local d = hg.FracDecay and hg.FracDecay() or 0
	for i = 1, k.many and k.many(d) or 1 do
		local who = looks[(i - 1) % max(#looks, 1) + 1]
		local g = k.start(c, who, i)
		if g then
			g.kind = k
			if k.init then k.init(g, d) end
		end
	end
end

local NAMES = { "pass", "peek", "follow", "circle", "crowd", "charge", "creep", "behind", "self", "watch", "blackcharge", "blackbehind" }
hg.FracGhostKinds = NAMES
net.Receive("frac_ghost", function()
	local kind, looks = NAMES[net.ReadUInt(4)], {}
	for i = 1, net.ReadUInt(4) do looks[i] = net.ReadEntity() end
	if kind and #list < 12 then Spawn(kind, looks) end
end)

local nextDark, lastAt = 0, 0
hook.Add("Think", "FracGhosts", function()
	local now = CurTime()
	local dt = clamp(now - lastAt, 0, 0.1)
	lastAt = now
	-- black eyes run out
	local rt = RealTime()
	for e, d in pairs(dark) do if not IsValid(e) or rt > d[1] then Light(e, d) end end
	-- the people around you have them as well, sometimes, and you are the only one who sees it
	if rt > nextDark then
		local k = hg.FracDecay and hg.FracDecay() or 0
		local lp = LocalPlayer()
		nextDark = rt + Lerp(k, rand(9, 16), rand(2, 6))
		if k > 0.1 and IsValid(lp) and lp:Alive() and random() < 0.15 + 0.6 * k + (lp:GetNWBool("ZC_Hallu", false) and 0.35 or 0) then
			local near = {}
			for _, p in player.Iterator() do
				if p ~= lp and p:Alive() then
					local body = p:GetNWEntity("FakeRagdoll")
					body = IsValid(body) and body or p
					if not body:IsDormant() and body:GetPos():DistToSqr(lp:GetPos()) < 800 * 800 then near[#near + 1] = body end
				end
			end
			if #near > 0 then hg.FracBlackEyes(near[random(#near)], rand(1.5, 3 + 7 * k)) end
		end
	end
	if #list == 0 then face = nil return end

	local c = You()
	if not c then return end
	local alive = c.lp:Alive()
	local hit = c.lp:KeyDown(IN_ATTACK)
	for i = #list, 1, -1 do
		local g = list[i]
		if g.dead or not IsValid(g.e) or not alive then
			Drop(g)
			table.remove(list, i)
		else
			g.age = now - g.at
			if g.jump then
				-- right in front of your eyes, and it does not hold still
				local t = RealTime() - face.at
				if t > face.len then
					Drop(g)
					face = nil
				else
					local e = g.e
					local ang = c.lp:EyeAngles()
					local b = e:LookupBone("ValveBiped.Bip01_Head1")
					local m = b and e:GetBoneMatrix(b)
					local up = m and m:GetTranslation() - e:GetPos() or UP * 63
					local near = Lerp(min(t / 0.07, 1), 40, 15)
					local eye = EyePos()
					e:SetAngles(Angle(0, ang.y + 180 + rand(-5, 5), 0))
					e:SetPos(eye + ang:Forward() * near - up + UP * -2.5 + VectorRand() * 1.1)
				end
			else
				if g.want > 0 then g.kind.think(g, c, dt) end
				-- strike at it and there was never anything there
				if g.want > 0 and hit and not c.busy and g.age > 0.3 and c.Look(g) > 0.985 and g.pos:Distance(c.pos) < 1400 and c.Clear(g) then
					if hg.FracGlitch then hg.FracGlitch(0.6, 0.2) end
					Fade(g, 0.09)
				end
				g.alpha = math.Approach(g.alpha, g.want, dt / max(g.want > 0 and g.fadeIn or g.fadeOut, 0.01))
				if g.want <= 0 and g.alpha <= 0 then Drop(g) end
			end
			if g.e and not g.jump then
				local e = g.e
				local pos = Vector(g.pos.x, g.pos.y, g.z)
				local yaw = g.face
				e:SetPos(pos)
				e:SetAngles(Angle(0, yaw, 0))
				e:SetPoseParameter("move_x", g.speed > 1 and 1 or 0)
				e:SetPoseParameter("move_y", 0)
				-- the head stays on you, whatever the rest of it does
				local to = (c.eye - pos - UP * 62):Angle()
				local turn, nod = math.AngleDifference(to.y, yaw), math.NormalizeAngle(to.p)
				local held = abs(turn) < 100 and 1 or 0
				g.turn = Lerp(min(dt * 7, 1), g.turn, clamp(turn, -72, 72) * held)
				-- a jerk of it now and then
				if now > g.twitch then g.twitch = now + rand(0.6, 3) g.jerk = now + 0.09 end
				local jerk = now < (g.jerk or 0) and (g.dark or g.creepy) and rand(-28, 28) or 0
				e:SetPoseParameter("head_yaw", g.turn + jerk)
				e:SetPoseParameter("head_pitch", clamp(nod, -40, 40))
				e:SetEyeTarget(c.eye)
				e:SetPlaybackRate(g.rate)
				e:FrameAdvance(dt)
				e:InvalidateBoneCache()
			elseif g.e then
				g.e:SetPlaybackRate(4)
				g.e:FrameAdvance(dt)
				g.e:InvalidateBoneCache()
				local jaw = g.e:GetFlexIDByName("jaw_drop")
				if jaw then g.e:SetFlexWeight(jaw, 1) end
			end
			if g.dead then table.remove(list, i) end
		end
	end
end)
hook.Add("PostCleanupMap", "FracGhosts", function() for _, g in ipairs(list) do Drop(g) end list = {} face = nil end)

-- hg_ghost <kind>: shows one here and now
concommand.Add("hg_ghost", function(ply, _, args)
	if not ply:IsAdmin() then return end
	local all = {}
	for _, p in player.Iterator() do if p ~= ply then all[#all + 1] = p end end
	if #all == 0 then all[1] = ply end
	table.Shuffle(all)
	Spawn(args[1] or NAMES[random(#NAMES)], all)
	print("[ghost] " .. #list)
end, function(cmd) local o = {} for i, n in ipairs(NAMES) do o[i] = cmd .. " " .. n end return o end)