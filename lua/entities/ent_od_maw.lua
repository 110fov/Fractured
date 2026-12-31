AddCSLuaFile()
-- What is in one crate out of ten (Overdrive). It comes up through the floor under the crate, a throat
-- with rings of teeth, takes a look, comes down over whoever opened it, swallows, thinks about it -
-- and gives them back, whole, with something of its own on top (OD.SpatOut in sv_overdrive.lua).
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Something"
ENT.Spawnable = false
ENT.RenderGroup = RENDERGROUP_BOTH

--    up, looking, down on them, closed, back up, spits, under again
local UP, LOOK, DOWN, SHUT, RISE, SPIT, SINK, GONE = 0.42, 0.95, 1.22, 1.34, 1.95, 4.15, 4.9, 5.7
local TALL, FAT = 132, 24
local clamp, sin, cos, pi, max, min, rand = math.Clamp, math.sin, math.cos, math.pi, math.max, math.min, math.Rand
local Z = Vector(0, 0, 1)
local function Ease(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

-- where the head is and which way it looks, t seconds in
local function Head(self, t, now)
	local at = self:GetPos()
	local who = self:GetNWVector("who", at + Vector(60, 0, 40))
	local out = self:GetNWVector("out", Vector(1, 0, 0))
	local flat = Vector(who.x - at.x, who.y - at.y, 0)
	local l = max(flat:Length(), 1)
	flat = flat / l
	local side = flat:Cross(Z)
	local sway = side * (9 * sin(now * 2.3)) + flat * (6 * sin(now * 1.7 + 1))
	local high = at + Z * TALL + sway
	local up = Ease(t / UP)
	local pos, dir = at + Z * (TALL * (up + 0.1 * sin(up * pi)) - 30 * (1 - up)) + sway * up, Z + flat * 0.15
	if t > UP * 0.7 then
		-- turns to them
		local k = Ease((t - UP * 0.7) / 0.35)
		pos = LerpVector(k, pos, high - flat * 16 + Z * 8)
		dir = LerpVector(k, dir, (who + Z * 20 - pos):GetNormalized())
	end
	if t > LOOK then
		-- and comes down on them
		local k = clamp((t - LOOK) / (DOWN - LOOK), 0, 1) ^ 1.8
		local over = who + Z * 74
		local a = high - flat * 16 + Z * 8
		pos = LerpVector(k, a, Vector(over.x, over.y, Lerp(k, a.z + 22 * sin(k * pi), who.z + 12)))
		dir = LerpVector(k, dir, -Z)
	end
	if t > SHUT then
		local k = Ease((t - SHUT) / (RISE - SHUT))
		-- (heavy with it: it hangs over and rolls about)
		local roll = side * (26 * sin(now * 1.9)) + flat * (18 + 12 * sin(now * 2.7))
		pos = LerpVector(k, Vector(who.x, who.y, who.z + 12), high - Z * (8 + 7 * sin(now * 3.8)) + roll)
		dir = LerpVector(k, -Z, Z * 0.7 + flat * 0.75 + side * 0.6 * sin(now * 1.9 + 0.7))
	end
	if t > SPIT - 0.5 then
		-- a deep one, then out with it
		local k, k2 = Ease((t - SPIT + 0.5) / 0.4), clamp((t - SPIT) / 0.12, 0, 1)
		local base = high + Z * 6
		pos = LerpVector(k, pos, base - Z * 34 - out * 26)
		pos = LerpVector(k2, pos, base + Z * 2 + out * 34)
		dir = LerpVector(k, dir, (out + Z * 0.9):GetNormalized())
	end
	if t > SINK then
		local k = Ease((t - SINK) / (GONE - SINK))
		pos = LerpVector(k, pos, at - Z * 60)
		dir = LerpVector(k, dir, Z)
	end
	return pos, dir:GetNormalized(), flat
end
-- how far open it is, 0..1
local function Open(t)
	if t < UP * 0.5 then return 0.15 end
	if t < LOOK then return 0.15 + 0.85 * Ease((t - UP * 0.5) / 0.3) end
	if t < DOWN then return 1 end
	if t < SHUT then return 1 - 0.95 * Ease((t - DOWN) / (SHUT - DOWN)) end
	if t < SPIT - 0.08 then return 0.05 end
	if t < SPIT + 0.35 then return Ease((t - SPIT + 0.08) / 0.1) end
	return 1 - 0.8 * Ease((t - SPIT - 0.35) / 0.4)
end

if SERVER then
	-- what it has swallowed is not there
	local function Hide(ply, on)
		ply:SetNoDraw(on)
		ply:DrawShadow(not on)
		for _, w in ipairs(ply:GetWeapons()) do w:SetNoDraw(on) end
	end
	function ENT:Free()
		local o = self.Who
		if not self.Held then return end
		self.Held = nil
		if not IsValid(o) then return end
		o.odEaten, o.hg_no_fake_until = nil, nil
		o:Freeze(false)
		Hide(o, false)
		if o:Alive() then
			o:SetMoveType(MOVETYPE_WALK)
			o:SetCollisionGroup(COLLISION_GROUP_PLAYER)
		end
	end

	function ENT:Initialize()
		self:SetModel("models/props_junk/popcan01a.mdl")
		self:DrawShadow(false)
		self:SetMoveType(MOVETYPE_NONE)
		self:SetSolid(SOLID_NONE)
		self.Born = CurTime()
		self:SetNWFloat("born", self.Born)
		local o = self.Who
		if not IsValid(o) then self:Remove() return end
		self.Held = true
		o.odEaten, o.hg_no_fake_until = true, CurTime() + GONE
		self.Home = o:GetPos()
		-- where there is the most room to land
		local best, dir
		for i = 0, 11 do
			local d = Angle(0, i * 30, 0):Forward()
			local a = self:GetPos() + Z * 120
			local tr = util.TraceHull({ start = a, endpos = a + d * 420, mins = Vector(-16, -16, -30), maxs = Vector(16, 16, 30), mask = MASK_PLAYERSOLID_BRUSHONLY })
			local s = tr.StartSolid and 0 or tr.Fraction * 420
			local drop = util.TraceLine({ start = a + d * s * 0.7, endpos = a + d * s * 0.7 - Z * 500, mask = MASK_SOLID_BRUSHONLY })
			if not drop.Hit then s = 0 end
			s = s + rand(0, 60)
			if not best or s > best then best, dir = s, d end
		end
		self.Dir, self.Room = dir, best
		self:SetNWVector("out", dir)
		self:SetNWVector("who", o:GetPos())
		self:SetNWEntity("whom", o)
		local A = hg.BeatdownMode and hg.BeatdownMode.API
		if A then A.SetSafe(o, CurTime() + SPIT + 2) end
		o:SetVelocity(-o:GetVelocity())
		o:Freeze(true)
		util.ScreenShake(self:GetPos(), 9, 18, 1, 700)
		self:EmitSound("npc/antlion_guard/angry" .. math.random(1, 3) .. ".wav", 90, 76)
		self:EmitSound("physics/concrete/boulder_impact_hard" .. math.random(1, 4) .. ".wav", 90, 74)
	end

	function ENT:At(t, fn) self.Did = self.Did or {} if not self.Did[t] and CurTime() - self.Born >= t then self.Did[t] = true fn() end end

	function ENT:Think()
		local now = CurTime()
		local t = now - self.Born
		local o = self.Who
		if t > GONE then self:Remove() return end
		if self.Held and (not IsValid(o) or not o:Alive()) then self:Free() end
		if self.Held and t < SHUT then
			self:SetNWVector("who", o:GetPos())
			if t < DOWN then o:SetEyeAngles((self:GetPos() + Z * 110 - o:EyePos()):Angle()) end
		end
		self:At(LOOK - 0.3, function() self:EmitSound("npc/antlion_guard/frustrated_growl" .. math.random(1, 3) .. ".wav", 88, 80) end)
		self:At(DOWN - 0.04, function()
			self:EmitSound("npc/barnacle/barnacle_crunch" .. math.random(2, 3) .. ".wav", 90, 76)
			self:EmitSound("npc/antlion_grub/squashed.wav", 84, 74)
			util.ScreenShake(self:GetPos(), 12, 24, 0.5, 600)
			if self.Held then
				Hide(o, true)
				o:SetMoveType(MOVETYPE_NONE)
				o:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
			end
		end)
		for i, q in ipairs({ SHUT + 0.12, SHUT + 0.5 }) do self:At(q, function() self:EmitSound("npc/barnacle/barnacle_gulp" .. i .. ".wav", 88, 78) end) end
		self:At(2.3, function() self:EmitSound("npc/barnacle/barnacle_digesting" .. math.random(1, 2) .. ".wav", 84, 80) end)
		for i, q in ipairs({ 2.75, 3.15, 3.45, 3.68 }) do self:At(q, function() self:EmitSound("ambient/energy/zap" .. (4 + i) .. ".wav", 72 + i * 3, 70 + i * 9, 0.4 + i * 0.12) end) end
		self:At(SPIT - 0.5, function() self:EmitSound("npc/barnacle/barnacle_bark" .. math.random(1, 2) .. ".wav", 88, 70) end)
		if self.Held and t >= DOWN and t < SPIT then
			-- (whatever makes them seen again)
			if (self.NextHide or 0) < now then self.NextHide = now + 0.1 Hide(o, true) end
			o:SetPos(self:GetPos() + Z * 2)
		end
		self:At(SPIT, function()
			self:EmitSound("npc/antlion_guard/angry" .. math.random(1, 3) .. ".wav", 90, 96)
			self:EmitSound("npc/barnacle/barnacle_die2.wav", 88, 88)
			self:EmitSound("ambient/levels/labs/electric_explosion1.wav", 84, 120, 0.7)
			util.ScreenShake(self:GetPos(), 10, 24, 0.6, 700)
			if not self.Held then return end
			local from = self:GetPos() + Z * 118 + self.Dir * 30
			local tr = util.TraceHull({ start = self:GetPos() + Z * 40, endpos = from, mins = Vector(-16, -16, 0), maxs = Vector(16, 16, 72), mask = MASK_PLAYERSOLID_BRUSHONLY })
			self:Free()
			-- (not in there after all: back to where they stood)
			if tr.StartSolid then o:SetPos(self.Home + Z * 2) else o:SetPos(tr.HitPos) end
			local far = clamp(self.Room or 300, 60, 420)
			o:SetEyeAngles(self.Dir:Angle())
			o:SetLocalVelocity(self.Dir * (far * 0.95) + Z * 235)
			if hg.Overdrive and hg.Overdrive.SpatOut then hg.Overdrive.SpatOut(o) end
		end)
		self:NextThink(now)
		return true
	end
	function ENT:OnRemove() self:Free() end
	hook.Add("PlayerDeath", "ent_od_maw", function(ply) if ply.odEaten then for _, e in ipairs(ents.FindByClass("ent_od_maw")) do if e.Who == ply then e:Free() end end end end)
	return
end

---------------------------------------------------------------------------
-- all of it is made here: a tube of rings along a curve, folds in it, lips, teeth
---------------------------------------------------------------------------
local FLESH = CreateMaterial("od_maw_flesh2", "UnlitGeneric", { ["$basetexture"] = "models/flesh", ["$vertexcolor"] = "1", ["$nocull"] = "1", ["$model"] = "0" })
local SHEEN = CreateMaterial("od_maw_sheen3", "UnlitGeneric", { ["$basetexture"] = "sprites/light_glow02", ["$vertexcolor"] = "1", ["$vertexalpha"] = "1", ["$additive"] = "1", ["$nocull"] = "1" })
local TOOTH = CreateMaterial("od_maw_tooth2", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = "1", ["$nocull"] = "1" })
local GLOW = Material("sprites/light_glow02_add")
local SIDES, LONG, FOLD, DEEP = 22, 64, 0.78, 21 -- rings: enough of them that a fold is round

function ENT:Initialize()
	self:SetRenderBounds(Vector(-260, -260, -80), Vector(260, 260, 260))
end

local function Bits(at, n, tex, fn)
	local em = ParticleEmitter(at)
	if not em then return end
	for i = 1, n do local p = em:Add(isfunction(tex) and tex(i) or tex, at) if p then fn(p, i) end end
	em:Finish()
end
local function Smoke() return ("particle/smokesprites_00%02d"):format(math.random(16)) end

function ENT:Dirt(k)
	local at = self:GetPos()
	Bits(at, math.floor(46 * k), "effects/fleck_cement" .. math.random(1, 2), function(p)
		local d = Angle(0, rand(0, 360), 0):Forward()
		p:SetPos(at + d * rand(14, 34)) p:SetVelocity(d * rand(30, 200) + Z * rand(120, 380) * k) p:SetGravity(Z * -600) p:SetCollide(true) p:SetBounce(0.2)
		p:SetDieTime(rand(0.9, 2)) p:SetStartAlpha(255) p:SetEndAlpha(0) local s = rand(1, 4.4) p:SetStartSize(s) p:SetEndSize(s * 0.7)
		p:SetRoll(rand(0, 360)) p:SetRollDelta(rand(-10, 10)) local v = rand(60, 120) p:SetColor(v, v * 0.88, v * 0.74)
	end)
	Bits(at, math.floor(26 * k), Smoke, function(p)
		local d = Angle(0, rand(0, 360), 0):Forward()
		p:SetPos(at + d * 20) p:SetVelocity(d * rand(60, 190) + Z * rand(10, 90)) p:SetAirResistance(120) p:SetDieTime(rand(0.9, 1.8))
		p:SetStartAlpha(130) p:SetEndAlpha(0) p:SetStartSize(12) p:SetEndSize(rand(40, 74)) p:SetRoll(rand(0, 360)) p:SetColor(128, 114, 98)
	end)
end

function ENT:Think()
	local born = self:GetNWFloat("born", 0)
	if born <= 0 then return end
	local now = CurTime()
	local t = now - born
	if not self.Began then
		self.Began = true
		self:Dirt(1)
		util.Decal("Scorch", self:GetPos() + Z * 10, self:GetPos() - Z * 20)
		-- whoever is in it sees it from outside
		local who = self:GetNWEntity("whom")
		if who == LocalPlayer() and hg.ShotCamera then
			local way = math.random(2) == 1 and 1 or -1
			local look
			hg.ShotCamera(SPIT + 0.3, function(p, view, s)
				if not IsValid(self) then return end
				local h, _, flat = Head(self, s, CurTime())
				local at = self:GetPos()
				local yaw = flat:Angle().y + way * (62 + 30 * s)
				local aim = s < DOWN and LerpVector(0.55, h, p:GetPos() + Z * 40) or LerpVector(0.7, at + Z * 20, h)
				look = look and LerpVector(1 - math.exp(-RealFrameTime() * 8), look, aim) or aim
				local far = Lerp(Ease(s / 0.8), 190, 235) - 40 * Ease((s - 2.4) / 1.4)
				local to = look + Angle(0, yaw, 0):Forward() * far + Z * Lerp(Ease(s / 3.5), 6, -44)
				local tr = util.TraceHull({ start = look, endpos = to, mins = Vector(-5, -5, -5), maxs = Vector(5, 5, 5), mask = MASK_SOLID_BRUSHONLY })
				view.origin = tr.StartSolid and to or tr.HitPos
				view.origin.z = max(view.origin.z, at.z + 10)
				local hit = max(0, 1 - math.abs(s - DOWN) / 0.25)
				view.origin = view.origin + VectorRand() * 3 * hit
				view.angles = (look - view.origin):Angle()
				view.angles.r = 4 * way * sin(s * 0.9)
				view.fov = 74 - 10 * Ease((s - 2.4) / 1.4)
			end)
		end
	end
	if not self.Spat and t > SPIT then
		self.Spat = true
		local h, d = Head(self, t, now)
		Bits(h, 70, "effects/blood_core", function(p)
			p:SetVelocity(d * rand(120, 480) + VectorRand() * 90) p:SetGravity(Z * -520) p:SetCollide(true) p:SetDieTime(rand(0.6, 1.5))
			p:SetStartAlpha(210) p:SetEndAlpha(0) p:SetStartSize(rand(1.5, 5)) p:SetEndSize(rand(4, 12)) p:SetRoll(rand(0, 360)) p:SetColor(150, 190, 70)
		end)
	end
	if not self.Under and t > SINK + 0.3 then self.Under = true self:Dirt(0.6) sound.Play("physics/concrete/boulder_impact_hard2.wav", self:GetPos(), 84, 70, 0.8) end
	-- it dribbles
	if t > UP and t < SINK and (self.Drip or 0) < now then
		self.Drip = now + rand(0.04, 0.12)
		local h = Head(self, t, now)
		Bits(h, 1, "effects/splash2", function(p)
			p:SetPos(h + VectorRand() * 14) p:SetGravity(Z * -500) p:SetDieTime(0.9) p:SetStartAlpha(180) p:SetEndAlpha(60) p:SetStartSize(rand(1, 2.4)) p:SetEndSize(1) p:SetColor(190, 205, 130)
		end)
	end
	-- something is being made in there
	if t > 2.3 and t < SPIT + 0.2 then
		local k = Ease((t - 2.3) / 1.5) * (0.5 + 0.5 * sin(t * (6 + t * 5)))
		local d = DynamicLight(self:EntIndex())
		if d then d.pos, d.r, d.g, d.b, d.brightness, d.size, d.decay, d.dietime = self:GetPos() + Z * 70, 110, 190, 255, 4 * k, 380, 1200, now + 0.1 end
	end
end

local function Cone(at, dir, side, w, l, lit, col)
	local s2 = dir:Cross(side)
	local tip = at + dir * l
	for i = 0, 3 do
		local a, b = i / 4 * pi * 2, (i + 1) / 4 * pi * 2
		local p1, p2 = at + (side * cos(a) + s2 * sin(a)) * w, at + (side * cos(b) + s2 * sin(b)) * w
		local v = lit * (0.62 + 0.38 * cos(a + 0.6))
		mesh.Position(p1) mesh.TexCoord(0, 0, 0) mesh.Color(150 * v * col, 118 * v * col, 78 * v * col, 255) mesh.AdvanceVertex()
		mesh.Position(p2) mesh.TexCoord(0, 1, 0) mesh.Color(150 * v * col, 118 * v * col, 78 * v * col, 255) mesh.AdvanceVertex()
		mesh.Position(tip) mesh.TexCoord(0, 0, 1) mesh.Color(255 * v, 244 * v, 214 * v, 255) mesh.AdvanceVertex()
	end
end

function ENT:DrawTranslucent() end
function ENT:Draw()
	local born = self:GetNWFloat("born", 0)
	if born <= 0 then return end
	local now, eye = CurTime(), EyePos()
	local t = now - born
	if t > GONE then return end
	local at = self:GetPos()
	local head, dir = Head(self, t, now)
	local open = Open(t)
	-- the curve: up out of the floor, then over
	local a, d = at - Z * 34, head
	local l = max((d - a):Length(), 20)
	local b, c = a + Z * l * 0.5, d - dir * l * 0.42
	local function Spine(k)
		local q = 1 - k
		return a * (q * q * q) + b * (3 * q * q * k) + c * (3 * q * k * k) + d * (k * k * k)
	end
	-- the light where it is
	local l0 = render.GetLightColor(at + Z * 60)
	local amb = clamp(0.34 + (l0.x + l0.y + l0.z) / 3 * 1.5, 0.34, 1.15)
	local sun = Vector(0.35, 0.25, 0.9):GetNormalized()
	-- the lump going down it, and up again
	local lump = t > SHUT and t < SPIT and (t < 2.5 and Lerp(Ease((t - SHUT) / 1.1), 0.98, 0.42) or Lerp(Ease((t - SPIT + 0.55) / 0.5), 0.42, 0.97)) or -1
	local fire = t > 2.3 and t < SPIT and Ease((t - 2.3) / 1.5) * (0.5 + 0.5 * sin(t * (6 + t * 5))) or 0
	local rings = {}
	local side = dir:Cross(Z)
	if side:LengthSqr() < 0.01 then side = Vector(1, 0, 0) end
	side:Normalize()
	local ref = self.Ref or side
	for i = 0, LONG do
		local k = i / LONG
		local p = Spine(k)
		local f = (Spine(min(k + 0.02, 1)) - Spine(max(k - 0.02, 0))):GetNormalized()
		if i == LONG then f = dir end
		-- (carried along, so that it does not twist)
		ref = (ref - f * ref:Dot(f)):GetNormalized()
		if i == 0 then self.Ref = ref end
		local up = f:Cross(ref)
		local w = FAT * (1.34 - 0.42 * k)
		w = w * (1 + 0.07 * sin(i * FOLD) + 0.045 * sin(now * 5 - i * 0.3))
		local bulge = 0
		if lump > 0 then bulge = math.exp(-((k - lump) / 0.13) ^ 2) w = w + 13 * bulge * (1 + 0.12 * sin(now * 13)) end
		-- the lips
		local lip = clamp((k - 0.8) / 0.2, 0, 1)
		w = Lerp(lip * lip, w, Lerp(open, 7, 37))
		rings[i] = { p, ref, up, w, f, bulge }
	end
	local function Vert(i, s, inside)
		local r = rings[i]
		local an = s / SIDES * pi * 2
		local n = r[2] * cos(an) + r[3] * sin(an)
		-- folds run along it as well
		local w = r[4] * (1 + 0.035 * sin(an * 5 + i * 0.16)) * (inside and 0.86 or 1)
		local pos = r[1] + n * w
		local dn = inside and -n or n
		local shade = amb * (0.42 + 0.58 * max(dn:Dot(sun), 0) + 0.14 * max(-dn:Dot(sun), 0))
		-- darker in the grooves, and down in the throat
		shade = shade * (0.76 + 0.24 * sin(i * FOLD))
		if inside then shade = shade * clamp((i - LONG + DEEP) / DEEP, 0.05, 1) end
		local g = fire * (0.25 + 0.75 * r[6])
		local cr, cg, cb = 236 * shade, (inside and 96 or 158) * shade, (inside and 88 or 138) * shade
		mesh.Position(pos)
		mesh.TexCoord(0, s / SIDES * 3, i / LONG * 5)
		mesh.Color(clamp(cr * (1 - g * 0.5) + 60 * g, 0, 255), clamp(cg + 130 * g, 0, 255), clamp(cb + 190 * g, 0, 255), 255)
		mesh.AdvanceVertex()
	end
	render.SetMaterial(FLESH)
	mesh.Begin(MATERIAL_QUADS, LONG * SIDES + DEEP * SIDES)
	for i = 0, LONG - 1 do for s = 0, SIDES - 1 do Vert(i, s) Vert(i + 1, s) Vert(i + 1, s + 1) Vert(i, s + 1) end end
	for i = LONG - DEEP, LONG - 1 do for s = 0, SIDES - 1 do Vert(i, s, true) Vert(i, s + 1, true) Vert(i + 1, s + 1, true) Vert(i + 1, s, true) end end
	mesh.End()
	-- the rim itself, thick and wet
	local e = rings[LONG]
	local function Rim(s, j)
		local an = s / SIDES * pi * 2
		local n = e[2] * cos(an) + e[3] * sin(an)
		local q = j / 5 * pi
		local mid = e[4] * 0.93 * (1 + 0.035 * sin(an * 5 + LONG * 0.16))
		local v = n * cos(q) + e[5] * sin(q)
		local shade = amb * (0.5 + 0.6 * max(v:Dot(sun), 0))
		mesh.Position(e[1] + n * mid + v * (e[4] * 0.075 + 1.8))
		mesh.TexCoord(0, s / SIDES * 4, j / 5)
		mesh.Color(clamp(250 * shade, 0, 255), clamp(112 * shade + 80 * fire, 0, 255), clamp(104 * shade + 120 * fire, 0, 255), 255)
		mesh.AdvanceVertex()
	end
	mesh.Begin(MATERIAL_QUADS, SIDES * 5)
	for s = 0, SIDES - 1 do for j = 0, 4 do Rim(s, j) Rim(s, j + 1) Rim(s + 1, j + 1) Rim(s + 1, j) end end
	mesh.End()
	-- teeth: three rows, each further down, they fold in when it shuts
	render.SetMaterial(TOOTH)
	mesh.Begin(MATERIAL_TRIANGLES, (18 + 15 + 12) * 4)
	for row, n in ipairs({ 18, 15, 12 }) do
		local r = rings[LONG - (row - 1) * 4]
		for i = 1, n do
			local an = (i + row * 0.5) / n * pi * 2
			local out = r[2] * cos(an) + r[3] * sin(an)
			local tilt = Lerp(open, 1.25, 0.5 + row * 0.16)
			local td = (r[5] * cos(tilt) - out * sin(tilt)):GetNormalized()
			local long = (12.5 - row * 1.8) * (0.8 + 0.4 * hg.Kit.Hash(i, row)) * (0.55 + 0.45 * open)
			Cone(r[1] + out * r[4] * 0.88, td, out:Cross(td):GetNormalized(), 2.5 - row * 0.3, long, amb * (1.1 - row * 0.16), 1)
		end
	end
	mesh.End()
	-- light on wet skin
	render.SetMaterial(SHEEN)
	mesh.Begin(MATERIAL_QUADS, LONG)
	for i = 0, LONG - 1 do
		for _, q in ipairs({ { i, -1 }, { i + 1, -1 }, { i + 1, 1 }, { i, 1 } }) do
			local r = rings[q[1]]
			local to = (eye - r[1]):GetNormalized()
			local n = (to + sun * 0.9)
			n = (n - r[5] * n:Dot(r[5])):GetNormalized()
			local x = r[5]:Cross(n)
			local v = 74 * amb * (0.6 + 0.4 * sin(q[1] * FOLD))
			mesh.Position(r[1] + n * (r[4] + 0.6) + x * (q[2] * r[4] * 0.3))
			mesh.TexCoord(0, 0.5 + q[2] * 0.32, 0.5) mesh.Color(v, v * 0.92, v * 0.86, 255) mesh.AdvanceVertex()
		end
	end
	mesh.End()
	-- strings of it between the lips
	if open > 0.3 then
		render.SetMaterial(TOOTH)
		for i = 1, 4 do
			local a1 = i * 1.55
			local o1, o2 = e[2] * cos(a1) + e[3] * sin(a1), e[2] * cos(a1 + 2.4) + e[3] * sin(a1 + 2.4)
			local p1, p2 = e[1] + o1 * e[4] * 0.86, e[1] + o2 * e[4] * 0.86
			local m = (p1 + p2) / 2 - Z * (9 + 3 * sin(now * 7 + i))
			render.DrawBeam(p1, m, 0.7, 0, 1, Color(206, 214, 150)) render.DrawBeam(m, p2, 0.7, 0, 1, Color(206, 214, 150))
		end
	end
	if fire > 0 then
		render.SetMaterial(GLOW)
		local m = Spine(max(lump, 0.42))
		render.DrawSprite(m + (eye - m):GetNormalized() * 34, 150 * fire, 150 * fire, Color(110, 190, 255, 150))
	end
end