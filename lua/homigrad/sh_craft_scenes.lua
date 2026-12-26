-- What the hands do while something is made: one scene for each thing that can be crafted
-- (the clock and the server side: sh_craft_hands.lua).
--
-- A scene places the things first and then the hands on them: nothing is held next to the
-- hand. What gets wound up is turned by the left hand, a wrist at a time, while the right one
-- holds the roll and pulls: an arm cannot go round a thing it stands in front of.
--
-- hg.Craft.Make(ply, name, o)  server: o.take = classes out of the inventory (given back if it is
--   called off), o.ammo = { Nails = 3 }, o.give = function(ply), o.info = string for the scene,
--   o.off = function(ply)

hg = hg or {}
local C = hg.Craft
if not C then return end
local S = C.Scenes

local sin, cos, clamp, pi, max, min = math.sin, math.cos, math.Clamp, math.pi, math.max, math.min
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function K(t, a, b) return E((t - a) / (b - a)) end -- 0 at a, 1 at b
local function L(k, a, b) return a + (b - a) * k end

local TAPE, TEAR, CLOTH = "snd_jack_hmcd_ducttape.wav", "physics/cardboard/cardboard_box_impact_soft5.wav", "npc/footsteps/softshoe_generic6.wav"
local METAL = "physics/metal/weapon_impact_soft1.wav"

S.pipebomb = {
	len = 7.3,
	sounds = { { 0.55, "physics/metal/metal_solid_impact_soft1.wav", 60, 128 }, { 0.95, "physics/metal/metal_solid_impact_soft2.wav", 60, 134 }, { 1.38, "physics/metal/metal_box_break1.wav", 52, 150 },
		{ 1.95, CLOTH, 58, 104 }, { 2.62, "player/pl_shell1.wav", 60, 110 }, { 2.74, "player/pl_shell2.wav", 60, 118 }, { 3.05, CLOTH, 58, 112 }, { 3.62, "player/pl_shell3.wav", 60, 134 }, { 3.72, "player/pl_shell1.wav", 60, 140 },
		{ 4.02, CLOTH, 58, 100 }, { 4.42, METAL, 60, 120 }, { 4.75, "physics/metal/metal_solid_impact_soft3.wav", 56, 150 }, { 5.05, "physics/metal/metal_solid_impact_soft1.wav", 56, 156 }, { 5.35, CLOTH, 58, 108 },
		{ 5.7, TAPE, 62, 112 }, { 6.62, METAL, 62, 96 } },
	look = function(t) return 21 - 5 * K(t, 6.5, 6.9) end,
	lean = 7,
}
S.ied = {
	len = 7.4,
	sounds = { { 0.35, "physics/cardboard/cardboard_box_impact_soft2.wav", 60, 110 }, { 0.62, "physics/cardboard/cardboard_box_impact_soft4.wav", 60, 118 }, { 0.95, CLOTH, 58, 104 }, { 1.45, "player/pl_shell3.wav", 60, 130 }, { 1.55, "player/pl_shell1.wav", 60, 140 },
		{ 1.8, CLOTH, 58, 112 }, { 2.32, "player/pl_shell2.wav", 60, 126 }, { 2.4, "player/pl_shell3.wav", 60, 136 }, { 2.75, "physics/cardboard/cardboard_box_impact_soft1.wav", 60, 112 }, { 3.05, "physics/cardboard/cardboard_box_impact_soft3.wav", 60, 104 },
		{ 3.6, TAPE, 64, 104 }, { 4.27, TAPE, 64, 114 }, { 4.85, TAPE, 64, 108 }, { 5.35, CLOTH, 58, 104 }, { 5.95, "physics/plastic/plastic_box_impact_soft1.wav", 62, 100 }, { 6.5, "physics/cardboard/cardboard_box_impact_soft2.wav", 60, 96 } },
	look = function(t) return 27 - 6 * K(t, 6.35, 6.8) end,
	lean = 8,
}
S.molotov = {
	len = 6.5,
	sounds = { { 0.75, "physics/metal/metal_barrel_impact_soft1.wav", 62, 118 }, { 1.0, "ambient/water/water_spray1.wav", 58, 140 }, { 1.45, "player/footsteps/wade3.wav", 52, 150 }, { 2.35, CLOTH, 58, 104 }, { 2.95, "snd_jack_hmcd_bandage.wav", 56, 122 }, { 3.35, CLOTH, 60, 124 }, { 3.75, CLOTH, 60, 116 },
		{ 4.55, "player/footsteps/wade1.wav", 52, 146 }, { 5.0, "player/footsteps/wade2.wav", 52, 156 }, { 5.6, "physics/glass/glass_bottle_impact_hard1.wav", 52, 130 } },
	look = function(t) return 19 + 14 * K(t, 0.4, 0.85) * (1 - K(t, 2, 2.5)) + 6 * K(t, 2.35, 2.75) * (1 - K(t, 4.25, 4.55)) end,
	lean = 6,
	body = function(t) local d = K(t, 0.35, 0.85) * (1 - K(t, 1.95, 2.45)) return 6 * K(t, 0, 0.4) * (1 - K(t, 6.1, 6.5)) + 24 * d, 5 * d end,
}
S.prosthetic = {
	len = 5.4,
	sounds = { { 0.5, TAPE, 64, 100 }, { 1.35, TAPE, 62, 108 }, { 2.2, TAPE, 62, 104 }, { 3.35, TEAR, 62, 120 }, { 3.85, "physics/body/body_medium_impact_soft1.wav", 56, 130 }, { 4.15, "physics/body/body_medium_impact_soft3.wav", 56, 122 }, { 4.7, "physics/wood/wood_plank_impact_soft1.wav", 58, 110 } },
	look = function(t) return 15 end,
	lean = 8,
}
S.shard = {
	len = 4.5,
	sounds = { { 0.45, TAPE, 62, 118 }, { 1.2, TAPE, 60, 124 }, { 2.62, TEAR, 60, 140 }, { 2.95, CLOTH, 56, 110 }, { 3.35, "physics/glass/glass_sheet_impact_soft1.wav", 54, 120 }, { 3.7, "weapons/iceaxe/iceaxe_swing1.wav", 52, 150 }, { 3.98, "weapons/iceaxe/iceaxe_swing1.wav", 52, 140 } },
	look = function(t) return 11 end,
	lean = 5,
}
S.spear = {
	len = 5.8,
	sounds = { { 0.2, "physics/wood/wood_plank_impact_soft1.wav", 60, 96 }, { 0.98, METAL, 60, 116 }, { 1.7, TAPE, 64, 100 }, { 2.55, TAPE, 62, 106 }, { 3.72, TEAR, 62, 118 }, { 4.25, "physics/wood/wood_plank_impact_soft2.wav", 60, 110 }, { 4.5, "physics/wood/wood_plank_impact_soft3.wav", 60, 104 }, { 5.0, "physics/wood/wood_plank_impact_soft1.wav", 58, 90 } },
	look = function(t) return 15 - 15 * K(t, 4.85, 5.25) end,
	lean = 6,
}
for name in pairs({ pipebomb = 1, ied = 1, prosthetic = 1, shard = 1, spear = 1 }) do
	local s = S[name]
	s.body = function(t) return s.lean * K(t, 0, 0.45) * (1 - K(t, s.len - 0.4, s.len)), 0 end
end

if SERVER then
	local function Save(wep)
		local info = wep.GetInfo and wep:GetInfo()
		return { class = wep:GetClass(), clip = wep:Clip1(), tape = wep.TapeAmount, info = istable(info) and table.Copy(info) or info }
	end

	local function Return(ply, list, ammo)
		if not IsValid(ply) then return end
		for _, s in ipairs(list) do
			local wep
			if ply:Alive() and not ply:HasWeapon(s.class) then
				wep = ply:Give(s.class, true)
			else
				local at = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
				wep = ents.Create(s.class)
				if IsValid(wep) then
					wep:SetPos(at:WorldSpaceCenter())
					wep.IsSpawned = true
					wep:Spawn()
				end
			end
			if IsValid(wep) then
				if s.clip and s.clip >= 0 then wep:SetClip1(s.clip) end
				if s.tape then wep.TapeAmount = s.tape end
				if s.info ~= nil and wep.SetInfo then wep:SetInfo(s.info) end
			end
		end
		if ply:Alive() then for name, n in pairs(ammo or {}) do ply:GiveAmmo(n, name, true) end end
	end

	function C.Make(ply, name, o)
		if ply.hgCraft or (ply.hgCraftNext or 0) > CurTime() then return false end
		ply.hgCraftNext = CurTime() + 0.8
		local org = ply.organism
		if org and (org.larmamputated or org.rarmamputated) then ply:Notify("I need both hands for that.", 3) return false end
		local hands = ply:GetWeapon("weapon_hands_sh")
		if IsValid(hands) and ply:GetActiveWeapon() ~= hands then
			ply:SelectWeapon("weapon_hands_sh")
			ply:SetActiveWeapon(hands)
		end
		if IsValid(hands) and hands.SetFists then hands:SetFists(false) end
		if not C.Fit(ply) then return false end
		local kept = {}
		for _, class in ipairs(o.take or {}) do
			local wep = ply:GetWeapon(class)
			if not IsValid(wep) then Return(ply, kept) return false end
			kept[#kept + 1] = Save(wep)
			ply:StripWeapon(class)
		end
		for ammo, n in pairs(o.ammo or {}) do ply:RemoveAmmo(n, ammo) end
		local function Off() Return(ply, kept, o.ammo) if o.off then o.off(ply) end end
		local ok = C.Start(ply, name, function() o.give(ply, kept) end, Off, nil, o.info)
		if not ok then Return(ply, kept, o.ammo) end -- (o.off is for one that had begun)
		return ok
	end

	-- what was made comes straight into the hand
	function C.Give(ply, class)
		local wep = ply:Give(class)
		if IsValid(wep) then ply:SelectWeapon(class) end
		return wep
	end
	return
end

---------------------------------------------------------------------------
-- client: things and hands
---------------------------------------------------------------------------
local V = Vector
local FM = "models/fractured/"

-- the angle that turns a model so that its own direction `a` (and, as far as it goes, `b`)
-- points along A (and B)
local function Orient(a, b, A, B)
	local a2 = a:GetNormalized()
	local b2 = (b - a2 * b:Dot(a2)):GetNormalized()
	local c2 = a2:Cross(b2)
	local A2 = A:GetNormalized()
	local B2 = B - A2 * B:Dot(A2)
	if B2:LengthSqr() < 0.0001 then B2 = A2:Angle():Up() end
	B2:Normalize()
	local C2 = A2:Cross(B2)
	local fwd = A2 * a2.x + B2 * b2.x + C2 * c2.x
	local up = A2 * a2.z + B2 * b2.z + C2 * c2.z
	return fwd:AngleEx(up)
end
C.Orient = Orient

local A = {} -- what a scene is given
local hold = { R = {}, L = {} }

function A.P(x, y, z) return A.fr.mid + A.fr.fwd * x + A.fr.right * y + A.fr.up * z end
function A.D(x, y, z) return (A.fr.fwd * x + A.fr.right * y + A.fr.up * z):GetNormalized() end
-- a thing: long axis `a` of the model along A, `b` along B
function A.Thing(key, mdl, pos, ang, scale, dark, skin)
	local c = A.c
	local o = c.things[key]
	if not o then o = {} c.things[key] = o end
	o.mdl, o.pos, o.ang, o.scale, o.dark, o.skin, o.n = mdl, pos, ang, scale, dark, skin, FrameNumber()
	return o
end
-- the palm at a point, the fingers that way, the palm looking that way
function A.Hand(side, palm, fingers, normal, curl, thumbTo)
	local h = hold[side]
	h.at, h.f, h.nrm, h.g, h.to, h.n = palm, fingers, normal, curl, thumbTo, FrameNumber()
end
-- closed round a rod of radius r at `at`: thumb = the way the thumb's side looks, normal = from the palm to the rod
function A.Rod(side, at, thumb, normal, r, curl)
	local n = normal - thumb * normal:Dot(thumb)
	n:Normalize()
	local f = side == "R" and n:Cross(thumb) or thumb:Cross(n)
	A.Hand(side, at - n * r, f, n, curl or 1)
end
-- from one hold to another: two calls of A.Hand / A.Rod with the first one kept
function A.Blend(side, k, first, second)
	local h = hold[side]
	if k <= 0 then first() return end
	if k >= 1 then second() return end
	first()
	local at, f, n, g = h.at, h.f, h.nrm, h.g
	second()
	h.at = LerpVector(k, at, h.at)
	h.f = LerpVector(k, f, h.f):GetNormalized()
	h.nrm = LerpVector(k, n, h.nrm):GetNormalized()
	h.g = L(k, g, h.g)
end
local function Turn(v, axis, deg)
	local a = v:Angle()
	a:RotateAroundAxis(axis, deg)
	return a:Forward()
end

-- a wrist at a time: returns how far the thing has been turned, the wrist, and how open the hand is
local STEP = 74
local function Wrist(t, from, period, n)
	local x = clamp((t - from) / period, 0, n)
	if x >= n then return n * STEP, STEP / 2, 0 end
	local i, u = math.floor(x), x % 1
	if u < 0.64 then
		local k = E(u / 0.64)
		return (i + k) * STEP, (k - 0.5) * STEP, 0
	end
	local k = (u - 0.64) / 0.36
	return (i + 1) * STEP, (0.5 - E(k)) * STEP, sin(k * pi)
end

local function Hip(curl) A.Hand("R", A.P(1.5, 11.5, -19), A.D(0.35, -0.2, -1), A.D(0, -1, 0), curl or 0.9) end

-- a strip of tape from a to b, with a little slack
local function Strip(a, b, slack, width, r, g, bl)
	local c = A.c
	c.strips[#c.strips + 1] = { a, b, slack or 0, width or 1.9, r or 158, g or 160, bl or 164 }
end
-- tape wound on in layers, from r0 to r1 thick: rings on its end instead of a hollow
local function Layers(at, axis, side, on, len, r0, r1, flat)
	for i = 1, 5 do
		local grown = clamp(on * 5 - i + 1, 0, 1)
		local long = len * (i == 1 and 1 or grown) - (i - 1) * 0.14
		if grown > 0 and long > 0.2 then
			local wide = L((i - 1) / 4, r0, r1)
			A.Thing("wrap" .. i, FM .. "tape_wrap.mdl", at + axis * ((i % 2) * 0.08), Orient(V(0, 0, 1), V(1, 0, 0), axis, flat and side or Turn(side, axis, i * 67)), V(wide, wide * (flat or 1), long))
		end
	end
end
-- a soft piece of cloth: a curve from a through b and d to e, its width by how far along it is
local function Cloth(a, b, d, e, width, r, g, bl)
	local c, pts = A.c, {}
	for i = 0, 12 do
		local k = i / 12
		local q = 1 - k
		pts[i + 1] = a * (q * q * q) + b * (3 * q * q * k) + d * (3 * q * k * k) + e * (k * k * k)
	end
	c.strips[#c.strips + 1] = { pts = pts, w = width, r, g, bl }
end
-- little things that fall out of a hand
local function Falling(key, mdl, from, to, t, t0, n, scale)
	for i = 1, n do
		local u = (t - t0 - i * 0.055) / 0.2
		if u > 0 and u < 1 then
			local p = LerpVector(u, from, V(to.x, to.y, L(u * u, from.z, to.z)))
			local a = Angle(i * 77 + u * 300, i * 131, u * 200)
			A.Thing(key .. i, mdl, p + a:Forward() * 0.4, a, scale or 1)
		end
	end
end
local SHELL = "models/shells/shell_9mm.mdl"

-- a little something in the air at one moment of a scene: filings, dust, flecks of tape, drops,
-- glints. It is also what hides one model being swapped for another.
local FX = {
	spark = { mat = "effects/spark", n = 7, v = 34, up = 14, life = 0.32, s0 = 0.55, s1 = 0, len = 1.6, r = 255, g = 214, b = 150, a = 255, grav = -260, glow = true },
	filings = { mat = "effects/fleck_cement1", n = 9, v = 16, up = 4, life = 0.6, s0 = 0.16, s1 = 0.1, r = 120, g = 122, b = 126, a = 255, grav = -420, roll = 9 },
	dust = { mat = "particle/smokesprites_0001", n = 5, v = 5, up = 3, life = 0.9, s0 = 0.9, s1 = 3.4, r = 168, g = 162, b = 150, a = 62, grav = 5, roll = 1, drag = 90 },
	powder = { mat = "particle/smokesprites_0001", n = 6, v = 4, up = 2, life = 0.8, s0 = 0.5, s1 = 2.4, r = 70, g = 68, b = 66, a = 90, grav = -14, roll = 1, drag = 90 },
	fleck = { mat = "effects/fleck_cement1", n = 6, v = 12, up = 8, life = 0.7, s0 = 0.22, s1 = 0.16, r = 196, g = 198, b = 200, a = 255, grav = -190, roll = 12, drag = 60 },
	lint = { mat = "effects/fleck_cement1", n = 6, v = 7, up = 4, life = 1.1, s0 = 0.14, s1 = 0.1, r = 226, g = 220, b = 204, a = 220, grav = -45, roll = 6, drag = 140 },
	card = { mat = "effects/fleck_wood1", n = 5, v = 10, up = 7, life = 0.7, s0 = 0.24, s1 = 0.18, r = 176, g = 140, b = 96, a = 255, grav = -230, roll = 10, drag = 40 },
	wood = { mat = "effects/fleck_wood1", n = 5, v = 13, up = 9, life = 0.6, s0 = 0.26, s1 = 0.2, r = 150, g = 116, b = 78, a = 255, grav = -300, roll = 12 },
	drop = { mat = "effects/splash2", n = 6, v = 13, up = 10, life = 0.42, s0 = 0.34, s1 = 0.2, r = 206, g = 178, b = 96, a = 190, grav = -430 },
	blood = { mat = "effects/blood_core", n = 3, v = 4, up = 2, life = 0.42, s0 = 0.35, s1 = 1.5, r = 120, g = 8, b = 6, a = 120, grav = -30, roll = 2, drag = 60 },
	bead = { mat = "effects/blood_drop", n = 5, v = 11, up = 8, life = 0.55, s0 = 0.22, s1 = 0.12, r = 120, g = 6, b = 6, a = 255, grav = -420 },
	squirt = { mat = "effects/splash2", n = 8, v = 5, up = 0, life = 0.38, s0 = 0.16, s1 = 0.1, r = 214, g = 226, b = 232, a = 210, grav = -330, along = 9 },
	spit = { mat = "effects/splash2", n = 9, v = 14, up = 2, life = 0.4, s0 = 0.14, s1 = 0.1, r = 216, g = 222, b = 224, a = 170, grav = -200, along = 5 },
	breath = { mat = "particle/smokesprites_0001", n = 4, v = 5, up = 1, life = 0.8, s0 = 0.8, s1 = 4.2, r = 208, g = 212, b = 216, a = 26, grav = 6, roll = 1, drag = 70, along = 4 },
	glint = { mat = "effects/yellowflare", n = 1, v = 0, up = 0, life = 0.16, s0 = 0.4, s1 = 2.1, r = 214, g = 236, b = 255, a = 210, grav = 0, roll = 4, glow = true },
}
function A.Fx(t, at, kind, pos, dir)
	local c = A.c
	c.fx = c.fx or {}
	local key = kind .. at
	if t < at or t > at + 0.2 or c.fx[key] then return end
	c.fx[key] = true
	pos = Vector(pos)
	timer.Simple(0, function()
		if EyePos():DistToSqr(pos) > 700 * 700 then return end
		local f = FX[kind]
		local em = ParticleEmitter(pos)
		if not em then return end
		local lit = f.glow and 1 or clamp(render.GetLightColor(pos):Dot(V(0.33, 0.33, 0.33)) * 2.2 + 0.12, 0.12, 1)
		for i = 1, f.n do
			local p = em:Add(f.mat, pos + VectorRand() * 0.35)
			if p then
				local v = VectorRand() * f.v * math.Rand(0.4, 1)
				v.z = math.abs(v.z) * 0.5 + f.up * math.Rand(0.3, 1)
				if dir then v = v + dir * f.v * (f.along or 1) * (f.along and math.Rand(0.55, 1) or 1) end
				p:SetVelocity(v)
				p:SetDieTime(f.life * math.Rand(0.7, 1.15))
				p:SetStartAlpha(f.a) p:SetEndAlpha(0)
				local s = math.Rand(0.75, 1.25)
				p:SetStartSize(f.s0 * s) p:SetEndSize(f.s1 * s)
				if f.len then p:SetStartLength(f.len) p:SetEndLength(0.2) end
				if f.roll then p:SetRoll(math.Rand(0, 6)) p:SetRollDelta(math.Rand(-f.roll, f.roll)) end
				p:SetGravity(V(0, 0, f.grav))
				if f.drag then p:SetAirResistance(f.drag) end
				p:SetColor(f.r * lit, f.g * lit, f.b * lit)
			end
		end
		em:Finish()
	end)
end

-- for the scenes that are written elsewhere (sh_inject.lua)
function C.Fx(c, t, at, kind, pos, dir) A.c = c A.Fx(t, at, kind, pos, dir) end

---------------------------------------------------------------------------
-- a pipe bomb: the pipe is wrenched in two, filled, capped, taped
---------------------------------------------------------------------------
S.pipebomb.act = function(t, c)
	local P, D = A.P, A.D
	local up, right, fwd = D(0, 0, 1), D(0, 1, 0), D(1, 0, 0)
	if t < 1.42 then
		-- both hands on it, twisted against each other, a new hold, twisted again
		local mid = P(14.5, 0.4, -4.6)
		local a, b = K(t, 0.42, 0.68), K(t, 0.9, 1.14)
		local back = K(t, 0.7, 0.86)
		local tw = 34 * (a - back + b)
		local strain = sin(clamp((t - 0.45) / 0.2, 0, 1) * pi) + sin(clamp((t - 0.92) / 0.2, 0, 1) * pi)
		mid = mid + up * 0.25 * strain
		local open = sin(clamp((t - 0.68) / 0.2, 0, 1) * pi)
		A.Thing("lead", "models/weapons/tfa_nmrih/w_me_pipe_lead.mdl", mid, Orient(V(0, 0, 1), V(0, 1, 0), right, Turn(-up, right, -tw * 0.5)), 0.72)
		local n = (-up + fwd * 0.25):GetNormalized()
		A.Rod("L", mid - right * 5.6, right, Turn(n, right, tw * 0.9), 0.9 + 0.9 * open, 1 - 0.45 * open)
		A.Rod("R", mid + right * 5.6, -right, Turn(n, right, -tw * 0.9), 0.9 + 0.9 * open, 1 - 0.45 * open)
		A.Fx(t, 0.55, "filings", mid) A.Fx(t, 1.02, "filings", mid) A.Fx(t, 1.36, "spark", mid) A.Fx(t, 1.38, "dust", mid)
		return
	end
	-- the left half is stood up
	local up1 = K(t, 1.6, 2.1)
	local axis = LerpVector(up1, right, up):GetNormalized()
	local shake = (sin(clamp((t - 2.95) / 0.3, 0, 1) * pi * 4) + sin(clamp((t - 3.85) / 0.3, 0, 1) * pi * 4)) * 0.35
	local mid = LerpVector(up1, P(14.5, -5.2, -4.6), P(14.5, -1.8, -5)) + up * shake
	-- wrapped
	local tape0 = 5.68
	local spin, wrist, open = Wrist(t, tape0, 0.27, 3)
	local show = K(t, 6.55, 6.95)
	mid = mid + up * (2 * show) + fwd * show
	local face = Turn(right, up, spin * (1 - show))
	if t < 6.6 then
		A.Thing("pipe", FM .. "craft_pipe.mdl", mid, Orient(V(0, 0, 1), V(1, 0, 0), axis, up1 >= 1 and face or -up), 1, 0.5)
	else
		A.Thing("bomb", "models/w_models/weapons/w_jj_pipebomb.mdl", mid - up * 1.2, Orient(V(0, 0, 1), V(1, 0, 0), (up + right * 0.25 * show - fwd * 0.12 * show), -fwd), 1.05)
	end
	local ln = LerpVector(up1, -up + fwd * 0.25, right + fwd * 0.1):GetNormalized()
	if t > tape0 and t < 6.5 then ln = Turn(ln, up, wrist) end
	A.Rod("L", mid - axis * (2.6 * up1 + 0.4), axis, ln, 1.1 + 0.8 * open, 0.95 - 0.4 * open)

	-- the other half goes in the pocket
	if t < 2.05 then
		local k = K(t, 1.42, 2)
		local p = LerpVector(k, P(14.5, 5.6, -4.6), P(3, 12, -18)) + right * (2.5 * sin(k * pi))
		local ax = LerpVector(k, right, D(0.3, 0.3, -1)):GetNormalized()
		if k < 0.96 then A.Thing("half", FM .. "craft_pipe.mdl", p, Orient(V(0, 0, 1), V(1, 0, 0), ax, -fwd), 1, 0.5) end
		A.Blend("R", k, function() A.Rod("R", p, -ax, (-up + fwd * 0.25), 1.05, 1) end, function() Hip(1) end)
		return
	end

	local top = mid + up * 4.8
	-- two handfuls
	for i = 0, 1 do
		local a = 2.05 + i * 1.0
		if t >= a and t < a + 1.0 then
			local k = K(t, a, a + 0.42) * (1 - K(t, a + 0.72, a + 1.0))
			local tip = K(t, a + 0.42, a + 0.56)
			A.Blend("R", k, function() Hip(1) end, function()
				A.Hand("R", top + up * (2.9 + 0.6 * (1 - tip)) + right * 1.5 - fwd * 0.4, D(0.35, -1, -0.25 - 0.55 * tip), D(-0.15, -0.35, -1), 0.95 - 0.3 * tip)
			end)
			A.Fx(t, a + 0.62, "powder", top + up * 0.3)
			Falling("f" .. i, i == 0 and SHELL or "models/crossbow_bolt.mdl", top + up * 1.7 + right * 0.2, top - up * 0.6, t, a + 0.47, i == 0 and 5 or 4, i == 0 and 0.9 or 0.09)
			return
		end
	end
	-- the cap: on, and three times round
	if t < 5.35 then
		local k = K(t, 4.05, 4.42)
		local s, w, o = Wrist(t, 4.45, 0.27, 3)
		local off = K(t, 5.27, 5.35)
		local cap = LerpVector(k, P(2.5, 12, -17), top - up * (0.1 + 0.95 * clamp(s / (3 * STEP), 0, 1))) + up * (3 * sin(k * pi) * (k < 1 and 1 or 0))
		if k > 0.1 then A.Thing("cap", FM .. "craft_cap.mdl", cap, Orient(V(0, 0, 1), V(1, 0, 0), up, Turn(fwd, up, -s)), 1, 0.62) end
		A.Blend("R", min(k * 6, 1 - off), function() Hip(1) end, function() -- (in the hand from the pocket on)
			A.Hand("R", cap + up * (2.0 + 0.7 * o), Turn(D(0.9, -0.5, -0.25), up, -w * 0.9), D(0.05, 0, -1), 0.72 - 0.35 * o)
		end)
		return
	end
	if t >= 4.4 and t < 6.6 then A.Thing("cap", FM .. "craft_cap.mdl", top - up * 1.05, Orient(V(0, 0, 1), V(1, 0, 0), up, Turn(face, up, 40)), 1, 0.62) end
	A.Fx(t, 6.5, "fleck", mid + up * 1.5) A.Fx(t, 6.57, "dust", mid) -- (torn off, and the finished one in its place)
	-- tape
	local k = K(t, 5.35, tape0) * (1 - K(t, 6.5, 6.62))
	local on = clamp((t - tape0) / 0.8, 0, 1)
	local band = mid + up * L(on, 1.2, 2.6)
	if on > 0 and t < 6.6 then A.Thing("wrap", FM .. "tape_wrap.mdl", mid + up * L(on, 1.2, 1.9), Orient(V(0, 0, 1), V(1, 0, 0), up, face), V(1.32, 1.32, 1 + 1.6 * on)) end
	local roll = band + right * L(K(t, 6.44, 6.6), 6.4, 8) + fwd * 0.6
	if t < 6.62 then
		if k > 0.12 then A.Thing("roll", FM .. "tape_roll.mdl", LerpVector(k, P(2.5, 12, -17), roll), Orient(V(0, 0, 1), V(1, 0, 0), up, Turn(fwd, up, t * 260)), 0.72) end
		if on > 0 and t < 6.44 then Strip(band - fwd * 1.25, roll - fwd * 1.5 - right * 0.6, 0, 1.3) end
		A.Blend("R", k, function() Hip(1) end, function() A.Rod("R", roll, up, D(0.15, -1, 0) , 1.6, 0.7) end)
	else
		-- both hands show it round
		local j = K(t, 6.62, 6.85)
		A.Blend("R", j, function() A.Hand("R", roll, D(1, 0, 0), D(0, -1, 0), 0.7) end, function() A.Rod("R", mid + up * 0.9, D(-0.1, 0.2, 1), D(-0.35, -1, 0), 1.35, 0.85) end)
	end
end

---------------------------------------------------------------------------
-- the shitty IED: nails into a box, shut, taped three times, a phone on it
---------------------------------------------------------------------------
S.ied.act = function(t, c)
	local P, D = A.P, A.D
	local up, right, fwd = D(0, 0, 1), D(0, 1, 0), D(1, 0, 0)
	local show = K(t, 6.35, 6.8)
	local press = sin(clamp((t - 2.95) / 0.3, 0, 1) * pi) + sin(clamp((t - 5.92) / 0.3, 0, 1) * pi)
	local tilt = 0.16 * (K(t, 3.6, 3.75) - K(t, 4.1, 4.25)) + 0.32 * show
	local mid = P(14 + show, 0, -9.8 + 2.6 * show) - up * (0.5 * press) + up * 0.12 * sin(t * 2.1)
	local bx = (right + up * tilt * 0.4):GetNormalized()
	local bz = (up - fwd * tilt * 1.6 - right * tilt * 0.4):GetNormalized()
	local by = bz:Cross(bx)
	local ang = Orient(V(1, 0, 0), V(0, 0, 1), bx, bz)
	local X, Y, Z = 4.8, 3.5, 2.7
	-- by looks away from them or at them? taken from the box itself
	local my = LocalToWorld(V(0, 1, 0), angle_zero, vector_origin, ang)

	if t < 5.98 then
		local o = A.Thing("box", FM .. "craft_box.mdl", mid, ang)
		local open = K(t, 0.3, 0.75)
		o.flaps = { open * (1 - K(t, 2.55, 2.75)), open * (1 - K(t, 2.65, 2.85)), K(t, 0.42, 0.85) * (1 - K(t, 2.8, 2.98)), K(t, 0.42, 0.85) * (1 - K(t, 2.88, 3.06)) }
	else
		A.Thing("ied", FM .. "ied_shit.mdl", mid, ang)
	end

	-- under it
	local lowL = mid - bz * (Z + 0.1) - bx * 1.7 - fwd * 0.4
	A.Hand("L", lowL, D(0.75, 0.65, 0.12), bz, 0.12)

	local top = mid + bz * (Z + 0.2)
	A.Fx(t, 0.55, "card", top) A.Fx(t, 0.62, "dust", top) A.Fx(t, 2.98, "dust", top) A.Fx(t, 4.14, "fleck", top + bx * X)
	A.Fx(t, 4.7, "fleck", top - fwd * Y) A.Fx(t, 5.26, "fleck", top - fwd * Y) A.Fx(t, 5.93, "dust", top) A.Fx(t, 5.95, "card", top)
	local function Strips()
		-- three lengths of tape follow the hand: along the box, then twice across it
		local a, b, d = K(t, 3.6, 4.05), K(t, 4.27, 4.62), K(t, 4.85, 5.2)
		local function Lay(k, from, to, down, side)
			if k <= 0 then return end
			local over = min(k / 0.72, 1)
			A.Thing("s" .. side, FM .. "tape_strip.mdl", LerpVector(over * 0.5, from, to), Orient(V(1, 0, 0), V(0, 0, 1), to - from, bz), V((to - from):Length() * max(over, 0.02), 1.9, 1))
			if k > 0.72 then
				local e = (k - 0.72) / 0.28
				local out = (to - from):GetNormalized()
				A.Thing("e" .. side, FM .. "tape_strip.mdl", to - bz * (down * e * 0.5), Orient(V(1, 0, 0), V(0, 0, 1), -bz, out), V(down * e, 1.9, 1))
			end
		end
		if t < 5.98 then
			Lay(a, top - bx * (X + 0.05), top + bx * (X + 0.05), 4.4, 1)
			Lay(b, top + my * (my:Dot(fwd) > 0 and Y or -Y) - bx * 1.9, top - my * (my:Dot(fwd) > 0 and Y or -Y) - bx * 1.9, 3.6, 2)
			Lay(d, top + my * (my:Dot(fwd) > 0 and Y or -Y) + bx * 2.3, top - my * (my:Dot(fwd) > 0 and Y or -Y) + bx * 2.3, 3.6, 3)
		end
	end

	if t < 0.92 then
		-- the flaps are flicked open
		local k = K(t, 0.12, 0.4)
		A.Blend("R", k, function() A.Hand("R", P(13, 8, -9), D(1, -0.2, 0), D(0, -1, 0), 0.4) end, function()
			local s = K(t, 0.38, 0.85)
			A.Hand("R", top + bx * L(s, -1.5, 6.5) + up * (1.2 + 2.4 * sin(s * pi)) - fwd * 0.5, D(0.8, -0.6, -0.25), D(-0.1, L(s, 0.3, 0.8), -0.8), 0.25)
		end)
		return
	end
	for i = 0, 1 do
		local a = 0.92 + i * 0.86
		if t >= a and t < a + 0.86 then
			local k = K(t, a, a + 0.4) * (i == 0 and 1 - K(t, a + 0.66, a + 0.86) or 1)
			local tip = K(t, a + 0.4, a + 0.52)
			A.Blend("R", k, function() Hip(1) end, function()
				A.Hand("R", top + up * (3.6 - 0.5 * tip) + bx * (1 - i * 1.5), D(0.7, -0.75, -0.2 - 0.3 * tip), D(-0.1, -0.2, -1), 0.95 - 0.45 * tip)
			end)
			Falling("n" .. i, "models/crossbow_bolt.mdl", top + up * 2 + bx * (0.2 - i * 1.5) + fwd, mid - bz * 1.5, t, a + 0.44, 7, 0.09)
			return
		end
	end
	if t < 3.25 then
		-- shut with the flat of the hand, and pressed down
		local k = K(t, 2.6, 3.0)
		A.Hand("R", top + up * (0.35 + 3.2 * (1 - K(t, 2.55, 2.9))) + bx * (L(k, 3.6, 0.6)) , D(0.85, -0.5, -0.08), D(0, -0.1 * (1 - k), -1), 0.08)
		return
	end
	Strips()
	if t < 5.35 then
		local fetch = K(t, 3.25, 3.58)
		local pos
		if t < 4.16 then
			local a = K(t, 3.6, 4.05)
			pos = a < 0.72 and LerpVector(a / 0.72, top - bx * (X - 0.6), top + bx * (X + 1.6)) + up * 2.2 or top + bx * (X + 2.4) + up * (2.2 - 5 * (a - 0.72) / 0.28)
		else
			local second = t >= 4.72
			local off = second and 2.3 or -1.9
			local a = second and K(t, 4.85, 5.2) or K(t, 4.27, 4.62)
			local go = second and K(t, 4.66, 4.85) or K(t, 4.1, 4.27)
			local start = second and top - fwd * (Y + 2.2) - up * 2.4 - bx * 1.9 or top + bx * (X + 2.4) - up * 2.8
			local line = a < 0.72 and LerpVector(a / 0.72, top + fwd * (Y - 0.4), top - fwd * (Y + 0.8)) + up * 2.4 or top - fwd * (Y + 1.9) + up * (2.4 - 4 * (a - 0.72) / 0.28)
			pos = LerpVector(go, start, line + bx * off) + up * (3 * sin(go * pi))
		end
		local axis = t < 4.16 and fwd or LerpVector(K(t, 4.1, 4.27), fwd, right):GetNormalized()
		if fetch > 0.12 then A.Thing("roll", FM .. "tape_roll.mdl", LerpVector(fetch, P(2.5, 12, -17), pos), Orient(V(0, 0, 1), V(1, 0, 0), axis, Turn(up, axis, t * 330)), 0.8) end
		A.Blend("R", fetch, function() Hip(1) end, function()
			-- from above, on the side they stand on
			local n = t < 4.16 and D(-0.15, -0.55, -0.8) or D(0.1, -0.75, -0.65)
			A.Hand("R", pos - n * 1.9, t < 4.16 and D(1, -0.25, 0) or D(0.75, -0.55, 0.1), n, 0.62)
		end)
		return
	end
	if t < 6.35 then
		-- the phone, and a good push
		local k = K(t, 5.55, 5.9)
		local at = LerpVector(k, P(2.5, 12, -17), top + bz * 0.5 + bx * 0.5) + up * (3.4 * sin(k * pi))
		if k > 0.1 and t < 5.98 then A.Thing("phone", FM .. "old_phone.mdl", at, Orient(V(1, 0, 0), V(0, 0, 1), Turn(bx, bz, -17), bz)) end
		A.Blend("R", min(k * 6, 1), function() Hip(1) end, function() A.Hand("R", at + bz * 1.0 - fwd * 0.2, D(0.85, -0.5, -0.05), -bz, 0.2) end)
		return
	end
	-- a last look, both hands on it
	local side = mid + bx * (X + 0.4) - bz * 0.6
	A.Blend("R", K(t, 6.35, 6.6), function() A.Hand("R", top + bz * 1.5, D(0.85, -0.5, -0.05), -bz, 0.2) end, function() A.Hand("R", side, D(0.9, 0, 0.25), -bx, 0.18) end)
end

---------------------------------------------------------------------------
-- a molotov: filled at the barrel, the rag stuffed in, turned over once to wet it
---------------------------------------------------------------------------
S.molotov.act = function(t, c)
	local P, D = A.P, A.D
	local up, right, fwd = D(0, 0, 1), D(0, 1, 0), D(1, 0, 0)
	local down = K(t, 0.35, 0.85) * (1 - K(t, 1.95, 2.45))
	local over = K(t, 4.35, 4.75) * (1 - K(t, 5.05, 5.4))
	local show = K(t, 5.5, 5.85)
	local stuff = K(t, 2.35, 2.75) * (1 - K(t, 4.25, 4.55))
	local mid = LerpVector(down, P(14, -2.4, -5.2), P(15, -2.5, -13)) + up * (1.5 * show + 1.4 * over - 5.2 * stuff) + right * (1.2 * over)
	-- the way the neck looks
	local axis = LerpVector(down, up, D(0.55, 0.12, 0.8)):GetNormalized()
	if over > 0 then axis = Turn(axis, fwd, 112 * over) end
	if show > 0 then axis = (axis + right * 0.14 * show + fwd * 0.05 * sin(t * 5) * show):GetNormalized() end
	local glug = down > 0.95 and sin(t * 21) * 0.12 or 0
	mid = mid + up * glug
	local x = clamp((t - 2.9) / 0.38, 0, 3)
	local wet = K(t, 4.6, 5.2)
	A.Thing("bottle", "models/props_junk/glassbottle01a.mdl", mid, Orient(V(0, 0, 1), V(1, 0, 0), axis, -fwd), 1)
	local n = (right + fwd * 0.12)
	if over > 0 then n = Turn(n, fwd, 112 * over) end
	A.Rod("L", mid - axis * 2.4, axis, n, 1.9, 0.62)
	local neck = mid + axis * 6.2
	-- the rag: what is in already sticks out of the neck and hangs over, dark once it is soaked
	if x > 0.3 then
		local m = clamp(x / 3, 0, 1)
		local cr, cg, cb = L(wet, 214, 150), L(wet, 208, 128), L(wet, 194, 78)
		local hang = (right * 0.75 - fwd * 0.65):GetNormalized()
		local sway = (right * (0.35 * sin(t * 5.2)) + fwd * (0.25 * sin(t * 4.1 + 1))) * (x >= 3 and 1 or 0)
		local free = x >= 3 and 1 or 0 -- (until then the rest of it is in the hand)
		local over2 = neck + axis * (1.7 * m)
		Cloth(neck - axis * 1.4, over2 + axis * 0.5, over2 + hang * (1.5 * free) + axis * 0.5 * free + sway * 0.5,
			over2 + hang * (1.25 * free) - up * (2.9 * free) + sway, function(k) return 0.72 + 0.75 * E(k * 2) + 0.12 * sin(k * 19) end, cr, cg, cb)
	end
	for i = 0, 2 do A.Fx(t, 2.98 + i * 0.38, "lint", neck + axis) end
	A.Fx(t, 1.0, "drop", neck) A.Fx(t, 1.45, "drop", neck) A.Fx(t, 1.86, "drop", neck) A.Fx(t, 4.85, "drop", neck) A.Fx(t, 5.08, "drop", neck)
	A.Fx(t, 5.62, "drop", P(12, 9, -13)) A.Fx(t, 5.86, "drop", P(12, 9, -13)) A.Fx(t, 5.72, "glint", mid + axis * 3 + right)

	if t < 2.35 then
		-- the other hand on the barrel tips it
		local k = K(t, 0.3, 0.8) * (1 - K(t, 1.95, 2.3))
		A.Blend("R", k, function() if t < 1.4 then A.Hand("R", P(12, 6, -8), D(1, -0.3, 0), D(0, -0.6, -0.8), 0.3) else Hip(1) end end,
			function() A.Hand("R", P(17, 7, -12.5) + up * glug, D(0.8, -0.35, 0.35), D(0.8, 0, -0.6), 0.1) end)
		if down > 0.9 and t > 0.95 and t < 1.9 then Strip(neck + D(0.3, 0.6, 1) * 3, neck, 0, 0.35, 176, 150, 60) end
		return
	end
	if t < 4.3 then
		-- a strip of bandage, pushed in three times
		local k = K(t, 2.4, 2.85)
		local u = x % 1
		local push = x > 0 and x < 3 and (u < 0.45 and E(u / 0.45) or 1 - E((u - 0.45) / 0.55)) or 0
		local left = 1 - clamp(x / 3, 0, 1)
		local tip = neck + axis * (1.9 - 1.1 * push) + right * 0.7 - fwd * 0.3
		A.Blend("R", k, function() Hip(1) end, function()
			-- pinched from the side and above, the elbow stays down
			A.Hand("R", tip + axis * 1.5 + right * 1.7 - fwd * 0.9, D(0.62, -0.78, -0.3), D(-0.05, -0.42, -0.9), 0.66 - 0.12 * push)
		end)
		if k > 0.15 and left > 0.02 then
			local a = LerpVector(k, P(4, 11, -20), tip)
			local low = 1 + 6.5 * left
			local swing = right * (0.7 * sin(t * 6))
			Cloth(a + up * 0.3, a - up * low * 0.3 + right * 0.5, a - up * low * 0.7 + right * 0.2 + swing * 0.5, a - up * low + right * 0.7 - fwd * 0.4 + swing,
				function(w) return 0.7 + 0.95 * E(w * 2.5) + 0.12 * sin(w * 23) end, 214, 208, 194)
			if k >= 1 and x < 0.3 then Strip(a, neck - axis * 0.4, 0, 1.1, 214, 208, 194) end
		end
		return
	end
	-- held at the neck while it is turned over, then let go and the fingers are shaken dry
	local off = K(t, 5.3, 5.5)
	A.Blend("R", off, function()
		A.Rod("R", neck - axis * 1.6, axis, Turn(-right + fwd * 0.1, fwd, 112 * over), 1.0, 0.95)
	end, function()
		local f = sin(clamp((t - 5.5) / 0.5, 0, 1) * pi * 4) * (1 - K(t, 5.8, 6.05))
		A.Hand("R", P(12, 9, -12.5 + 1.1 * f), D(1, -0.1, -0.35 + 0.4 * f), D(0, -0.6, -0.8), 0.15 + 0.3 * math.abs(f))
	end)
end

---------------------------------------------------------------------------
-- a prosthetic: the end of a bat (a pipe, a stick) is wound up thick, pressed and tried
---------------------------------------------------------------------------
local sizes = {}
local function LongAxis(c, mdl)
	local s = sizes[mdl]
	if s then return s end
	local m = C.Model(c, "size", mdl)
	if not m then return end
	local a, b = m:GetModelBounds()
	local d = b - a
	local i = d.x > d.y and d.x > d.z and 1 or d.y > d.z and 2 or 3
	local ax = V(i == 1 and 1 or 0, i == 2 and 1 or 0, i == 3 and 1 or 0)
	s = { a = a[i], b = b[i], axis = ax, side = i == 1 and V(0, 0, 1) or V(1, 0, 0), mid = (a + b) / 2 }
	s.mid[i] = 0
	sizes[mdl] = s
	return s
end

S.prosthetic.act = function(t, c)
	local P, D = A.P, A.D
	local up, right, fwd = D(0, 0, 1), D(0, 1, 0), D(1, 0, 0)
	local base = c.info ~= "" and c.info or "weapon_bat"
	local Pr = hg.Prosthetics
	local mdl = Pr and Pr.WorldModelOf(base) or "models/weapons/tfa_nmrih/w_me_bat_wood.mdl"
	local s = LongAxis(c, mdl)
	if not s then return end
	local atMax = Pr and Pr.HandleAtMax[base]
	local n, per = 7, 0.4
	local spin, wrist, open = Wrist(t, 0.5, per, n)
	local show = K(t, 4.4, 4.9)
	local axis = (right + up * (0.12 + 0.9 * show) + fwd * 0.18):GetNormalized()
	local endAt = P(14.5, 6.6 - 1.5 * show, -4.6 + 3 * show) + up * 0.08 * sin(t * 9) * (t < 3.3 and 1 or 0)
	local press = sin(clamp((t - 3.78) / 0.24, 0, 1) * pi) + sin(clamp((t - 4.08) / 0.24, 0, 1) * pi)
	endAt = endAt - up * (0.4 * press)
	local dir = atMax and s.axis or -s.axis
	local tip = atMax and s.b or s.a
	local side = Turn(-fwd, axis, -spin)
	local ang = Orient(dir, s.side, axis, side)
	-- where the model's middle has to be for that end to be there
	local far = LocalToWorld(s.mid + s.axis * tip, angle_zero, vector_origin, ang)
	A.Thing("base", mdl, endAt - far, ang)

	local on = clamp((t - 0.5) / (n * per), 0, 1)
	local len = 0.9 + 4.6 * on
	if on > 0 then Layers(endAt - axis * (0.25 + len / 2), axis, side, on, len, 0.9, 1.65) end
	A.Fx(t, 3.36, "fleck", endAt - axis * 4) A.Fx(t, 3.86, "dust", endAt - axis * 2.8) A.Fx(t, 4.16, "dust", endAt - axis * 2.8) A.Fx(t, 4.72, "lint", endAt)

	local ln = Turn((-up + fwd * 0.3):GetNormalized(), axis, -wrist * 0.85)
	A.Rod("L", endAt - axis * 11.5, axis, ln, 1.1 + 0.9 * open, 1 - 0.45 * open)

	local band = endAt - axis * L(on, 0.7, 4.9)
	local jerk = K(t, 3.3, 3.42)
	local roll = band + fwd * 1.4 - up * L(jerk, 5.6, 8.5) + axis * (0.3 + 3 * jerk) - up * 0.25 * sin(t * 15) * (on < 1 and on > 0 and 1 or 0)
	if t < 3.72 then
		local k = K(t, 0.05, 0.42) * (1 - K(t, 3.45, 3.72))
		if k > 0.12 then A.Thing("roll", FM .. "tape_roll.mdl", LerpVector(k, P(2.5, 12, -17), roll), Orient(V(0, 0, 1), V(1, 0, 0), axis, Turn(up, axis, spin * 1.4)), 0.8) end
		if on > 0 and jerk < 0.35 then Strip(band + fwd * 1.5, roll + fwd * 1.7, 0, 1.6) end
		A.Blend("R", k, function() Hip(1) end, function() A.Rod("R", roll, axis, D(0.1, 0, 1), 1.75, 0.68) end)
	else
		-- the flat hand on it, twice, then both hold it up
		local k = K(t, 3.72, 3.85)
		local mid = endAt - axis * 2.8
		A.Blend("R", K(t, 4.36, 4.6), function()
			A.Blend("R", k, function() Hip(0.5) end, function() A.Hand("R", mid + up * (1.8 + 1.5 * (1 - min(press, 1))) , D(0.95, -0.3, 0), D(0, 0, -1), 0.2) end)
		end, function() A.Rod("R", mid, -axis, D(0.35, 0, -1), 1.45, 0.85) end)
	end
end

---------------------------------------------------------------------------
-- a shard of glass gets a handle: rolled between the fingers, the tape bitten off
---------------------------------------------------------------------------
S.shard.act = function(t, c)
	local P, D = A.P, A.D
	local up, right, fwd = D(0, 0, 1), D(0, 1, 0), D(1, 0, 0)
	local n, per = 6, 0.27
	local spin, wrist, open = Wrist(t, 0.42, per, n)
	local bite = K(t, 2.12, 2.42) * (1 - K(t, 2.66, 2.95))
	local try = K(t, 3.2, 3.45)
	local cut = (sin(clamp((t - 3.62) / 0.24, 0, 1) * pi) - sin(clamp((t - 3.9) / 0.24, 0, 1) * pi)) * try
	local mid = LerpVector(bite, P(14, -1, -3.8), P(9.2, -2.2, -0.6)) + right * (3.2 * try + 3 * cut) + up * (1.2 * try) + fwd * 1.5 * math.abs(cut)
	local axis = (up + fwd * (0.1 + 0.55 * try) - right * (0.1 + 0.25 * try) + right * 0.4 * cut):GetNormalized()
	local side = Turn(right, up, spin)
	local taped = t >= 3.25
	A.Thing(taped and "taped" or "glass", taped and "models/z_city/wep_ducttaped_glass_shard.mdl" or "models/z_city/wep_glass_shard.mdl", mid, Orient(V(0, 1, 0), V(1, 0, 0), axis, side), 0.5)
	local on = clamp((t - 0.42) / (n * per), 0, 1)
	local len = 0.7 + 3.1 * on
	local foot = mid - axis * 4.7
	if on > 0 and not taped then A.Thing("wrap", FM .. "tape_wrap.mdl", foot + axis * (len / 2), Orient(V(0, 0, 1), V(1, 0, 0), axis, side), V(1.5, 0.62, len)) end

	A.Fx(t, 3.22, "dust", foot + axis * 2) A.Fx(t, 3.3, "glint", mid + axis * 3.5) A.Fx(t, 3.76, "glint", mid + axis * 4) A.Fx(t, 4.04, "glint", mid + axis * 4)
	-- the left one has it by the upper half, by the flats
	local let = K(t, 3.3, 3.55)
	A.Blend("L", let, function()
		A.Rod("L", mid + axis * 2.3, axis, Turn(right + fwd * 0.15, axis, wrist * 0.8), 0.75 + 0.6 * open, 0.9 - 0.4 * open)
	end, function() A.Hand("L", P(11, -8.5, -9), D(1, 0.25, -0.2), D(0.1, 0.8, -0.6), 0.35) end)

	local band = foot + axis * L(on, 0.5, 3.4)
	local pull = K(t, 2.46, 2.6)
	local roll = LerpVector(bite, band + right * 6.2 + fwd * 0.8, P(11.5, 7 + 2.8 * pull, -0.4 - 1.2 * pull))
	if t < 2.98 then
		local k = K(t, 0.02, 0.36) * (1 - K(t, 2.7, 2.98))
		if k > 0.12 then A.Thing("roll", FM .. "tape_roll.mdl", LerpVector(k, P(2.5, 12, -17), roll), Orient(V(0, 0, 1), V(1, 0, 0), up, Turn(fwd, up, spin * 1.2)), 0.72) end
		if on > 0 and t < 2.62 then
			local lips = P(7.6, 0.2, 4.6)
			A.Fx(t, 2.53, "fleck", lips)
			if bite > 0.8 then Strip(foot + axis * 2.4, lips, 0.2, 1.1) Strip(lips, roll - fwd * 1.5, 0, 1.1)
			else Strip(band - fwd * 0.9, roll - fwd * 1.5, 0, 1.3) end
		end
		A.Blend("R", k, function() Hip(1) end, function() A.Rod("R", roll, up, D(0.2, -1, 0), 1.6, 0.7) end)
	else
		A.Blend("R", K(t, 2.98, 3.28), function() Hip(0.5) end, function() A.Rod("R", foot + axis * 1.6, axis, D(0.3, -1, 0), 0.9, 1) end)
	end
end

---------------------------------------------------------------------------
-- a knife on a spear: the butt on the floor, the knife laid on, wound round, tried
---------------------------------------------------------------------------
S.spear.act = function(t, c)
	local P, D = A.P, A.D
	local up, right, fwd = D(0, 0, 1), D(0, 1, 0), D(1, 0, 0)
	local n, per = 5, 0.4
	local spin, wrist, open = Wrist(t, 1.62, per, n)
	local tug = sin(clamp((t - 4.18) / 0.5, 0, 1) * pi * 4) * (1 - K(t, 4.55, 4.72))
	local show = K(t, 4.85, 5.25)
	-- (the butt stands on the floor out in front of the feet, the end to be lashed comes to the chest)
	local axis = (up * L(show, 0.79, 1) - fwd * L(show, 0.61, 0.04) + right * (0.03 + 0.06 * tug + 0.12 * show)):GetNormalized()
	local top = LerpVector(show, P(11.8, -1.2, 2.2), P(15, -1.4, 13)) + right * (0.6 * tug)
	local function At(z) return top - axis * (15 - z) end
	local side = -fwd - axis * (-fwd):Dot(axis)
	side:Normalize()
	side = Turn(side, axis, spin)
	local done = t >= 4.12
	A.Fx(t, 0.99, "wood", At(11)) A.Fx(t, 3.73, "fleck", At(11)) A.Fx(t, 4.09, "dust", At(10.5)) A.Fx(t, 4.11, "lint", At(10.5))
	A.Fx(t, 4.3, "wood", At(9)) A.Fx(t, 5.2, "glint", At(17))
	A.Thing(done and "spearknife" or "spear", done and "models/distac/spear_wood_knife.mdl" or "models/distac/spear_wood.mdl", top - axis * 35.4, Orient(V(1, 0, 0), V(0, 0, 1), axis, side))

	-- the knife comes out of the pocket and is laid on the shaft
	local kn = K(t, 0.45, 0.98)
	local knife = At(11.6) + side * 1.25
	if t > 0.5 and not done then
		local p = LerpVector(kn, P(3, 12, -17), knife) + right * (3 * sin(kn * pi))
		A.Thing("knife", "models/weapons/w_knife_swch.mdl", p, Orient(V(0, 0, 1), V(1, 0, 0), LerpVector(kn, D(0.6, 0, 0.8), axis), LerpVector(kn, right, -side)))
	end
	local on = clamp((t - 1.62) / (n * per), 0, 1)
	local len = 0.7 + 3 * on
	if on > 0 and not done then Layers(At(8.7) + axis * (len / 2) + side * 0.35, axis, side, on, len, 0.85, 1.25) end

	-- the left hand: on the shaft, then up to keep the knife there
	local pin = K(t, 0.95, 1.15)
	local z = L(pin, 2.5, 5.4)
	A.Rod("L", At(z) - up * 2.5 * show, axis, Turn(right + fwd * 0.2, up, wrist * 0.85), 1.0 + 0.9 * open, 0.98 - 0.4 * open)

	if t < 1.2 then
		A.Blend("R", kn * (1 - K(t, 1.08, 1.2) * 0.4), function() Hip(1) end, function() A.Rod("R", knife - axis * 1.6, axis, D(0.25, -1, 0), 0.8, 0.95) end)
		return
	end
	local band = At(L(on, 9.1, 11.8))
	local jerk = K(t, 3.66, 3.8)
	local roll = band + right * L(jerk, 6.6, 9) - up * (2.5 * jerk) - fwd * 0.5
	if t < 4.12 then
		local fetch = K(t, 1.32, 1.6)
		local k = fetch * (1 - K(t, 3.84, 4.1))
		if k > 0.12 then A.Thing("roll", FM .. "tape_roll.mdl", LerpVector(k, P(2.5, 12, -17), roll), Orient(V(0, 0, 1), V(1, 0, 0), up, Turn(fwd, up, spin * 1.3)), 0.8) end
		if on > 0 and jerk < 0.35 then Strip(band - fwd * 1.4, roll - fwd * 1.7, 0, 1.6) end
		A.Blend("R", k, function()
			if t < 1.4 then A.Blend("R", K(t, 1.2, 1.34), function() A.Rod("R", LerpVector(0.4, knife, P(1.5, 11.5, -19)), axis, D(0.25, -1, 0), 0.8, 0.7) end, function() Hip(1) end)
			elseif t > 3.9 then A.Rod("R", At(9.9), axis, D(0.25, -1, 0), 1.5, 0.9) else Hip(1) end
		end, function() A.Rod("R", roll, up, D(0.2, -1, 0), 1.7, 0.68) end)
	else
		-- it holds
		A.Rod("R", At(L(show, 9.9, 9)), axis, D(0.25, -1, 0), 1.45, 0.92)
	end
end

---------------------------------------------------------------------------
-- the hands of all of them, and the things drawn
---------------------------------------------------------------------------
local MINE = { "pipebomb", "ied", "molotov", "prosthetic", "shard", "spear" }

local function Hands(ply, wpn, c, t, fr, H)
	A.c, A.fr, A.ply = c, fr, ply
	c.things, c.strips = c.things or {}, {}
	local scene = S[c.name]
	hold.R.n, hold.L.n = nil, nil
	scene.act(t, c)
	local w = K(t, 0, 0.28) * (1 - K(t, scene.len - 0.3, scene.len))
	c.w, c.n = w, FrameNumber()
	if w <= 0 then return end
	C.Watch(c, fr, hold.R.n and hold.R.at, hold.L.n and hold.L.at)
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local h = hold[side]
		if h.n == FrameNumber() then
			if C.Wished then C.Wished[side] = Vector(h.at) end -- (only while it is measured)
			local ang = H.PalmAngle(h.f, h.nrm)
			ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
			local wrist, pole
			wrist, ang, pole = H.Settle(ply, fr, side, h.at, ang, 23)
			H.Pole(ply, side, pole, w)
			H.Place(ply, wpn, side, wrist, ang, w)
			local g = h.g
			H.Fingers(ply, side, { -6 - 34 * g, -8 - 44 * g, -5 - 30 * g, w = w, thumb = g < 0.8 and Angle(0, -14 * (1 - g), 0) or nil, tuck = g > 0.8 and (g - 0.8) * 4 or nil })
		end
	end
end

local flat = Matrix()
local function Draw(ply, c, t)
	local fn = c.n
	if not c.things or not fn or FrameNumber() - fn > 1 then return end
	for key, o in pairs(c.things) do
		if o.n == fn then
			local m = C.Model(c, key, o.mdl)
			if m then
				if m:GetModel() ~= o.mdl then m:SetModel(o.mdl) end
				if isvector(o.scale) then
					flat:Identity()
					flat:SetScale(o.scale)
					m:EnableMatrix("RenderMultiply", flat)
				elseif m.hgScale ~= (o.scale or 1) then
					m:SetModelScale(o.scale or 1)
					m.hgScale = o.scale or 1
				end
				m:SetPos(o.pos)
				m:SetAngles(o.ang)
				m:SetRenderOrigin(o.pos)
				m:SetRenderAngles(o.ang)
				if o.flaps then
					local f = o.flaps
					m:ManipulateBoneAngles(1, Angle(0, 0, 0))
					for i = 1, 4 do
						local d = 118 * f[i]
						m:ManipulateBoneAngles(i, i == 1 and Angle(d, 0, 0) or i == 2 and Angle(-d, 0, 0) or i == 3 and Angle(0, 0, -d) or Angle(0, 0, d))
					end
				end
				m:SetupBones()
				if o.dark then render.SetColorModulation(o.dark, o.dark, o.dark) end
				m:DrawModel()
				if o.dark then render.SetColorModulation(1, 1, 1) end
			end
		end
	end
	for _, s in ipairs(c.strips) do
		if s.pts then C.Band(s.pts, s.w, s[1], s[2], s[3], "gauze") continue end
		local pts = {}
		for i = 0, 5 do
			local k = i / 5
			pts[i + 1] = LerpVector(k, s[1], s[2]) - V(0, 0, s[3] * sin(k * pi))
		end
		-- (tape has its own look, a stream of fuel does not)
		if s[7] == 164 then C.Band(pts, s[4], 236, 238, 242, "duct_tape") else C.Band(pts, s[4], s[5], s[6], s[7]) end
	end
end

for _, name in ipairs(MINE) do
	S[name].hands, S[name].draw = Hands, Draw
end

-- the eyes go down to the work
local function LookAtIt(ply, view)
	local c = ply.hgCraft
	local scene = c and S[c.name]
	if not scene or not scene.look or not view.angles then return end
	if hg.ThroughOwnEyes and not hg.ThroughOwnEyes() then return end
	local t = CurTime() - c.at
	if t < 0 or t > scene.len then return end
	local k = K(t, 0, 0.5) * (1 - K(t, scene.len - 0.45, scene.len))
	local q = c.q
	-- (a pull or a push goes through the head as well)
	local kick, tilt, turn = 0, 0, 0
	if q then kick, tilt, turn = q.push * 0.35, q.side * 0.22 + q.y * 0.16, -q.y * 0.35 end
	view.angles.p = clamp(view.angles.p * (1 - 0.75 * k) + (scene.look(t) + kick) * k, -89, 89)
	view.angles.y = view.angles.y + clamp(turn, -5, 5) * k
	view.angles.r = view.angles.r + clamp(tilt, -4, 4) * k
end
hook.Add("PostHGCalcView", "hg_craft_scenes", LookAtIt)
hook.Add("PostPostHGCalcView", "hg_craft_scenes", LookAtIt) -- (things without a camera of their own, all the medicine: cl_camera.lua)