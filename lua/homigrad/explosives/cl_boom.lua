-- What every explosion gets on top of its own cloud: the flash, the pressure wave, dust pushed over
-- the ground, sparks, torn up dirt and smoke that hangs there afterwards. And the burning jets of
-- a gas tank with a hole in it (sv_propane.lua).
-- hg.BoomFX(pos, size, kind)     kind: "fire" more flames, "metal" more sparks
-- hg_boom_fx 0 / 1 / 2           none, light, full

local cv = CreateClientConVar("hg_boom_fx", "2", true, false, "Extra explosion effects: 0 none, 1 light, 2 full", 0, 2)
local rand, random, clamp = math.Rand, math.random, math.Clamp

local glow = Material("sprites/light_glow02_add")
local ringMat = Material("fractured/oil/shock.png", "smooth mips")
local SMOKE = {}
for i = 1, 9 do SMOKE[i] = string.format("particle/smokesprites_%04d", i) end
local FIRE = { "effects/fire_cloud1", "effects/fire_cloud2" }

local rings, recent = {}, 0

function hg.BoomFX(pos, size, kind)
	local q = cv:GetInt()
	if q <= 0 then return end
	size = clamp(size or 1, 0.4, 2.2)
	local dist = EyePos():Distance(pos)
	if dist > 9000 then return end
	recent = recent + 1
	timer.Simple(0.4, function() recent = recent - 1 end)
	if recent > 5 then return end
	local k = (q == 1 and 0.45 or 1) * (dist > 3000 and 0.4 or 1) * (recent > 2 and 0.5 or 1)

	local ground = util.TraceLine({ start = pos + Vector(0, 0, 6), endpos = pos - Vector(0, 0, 90 * size), mask = MASK_SOLID_BRUSHONLY })
	local up = ground.Hit and ground.HitNormal or Vector(0, 0, 1)
	local base = ground.Hit and ground.HitPos + up * 2 or pos
	local light = render.GetLightColor(pos + Vector(0, 0, 40))
	local lum = clamp((light.x + light.y + light.z) / 3 * 1.7, 0.12, 1)

	rings[#rings + 1] = { pos = pos, base = ground.Hit and base, n = up, at = CurTime(), size = size }

	local dl = DynamicLight(8200 + random(6))
	if dl then
		dl.pos, dl.r, dl.g, dl.b = pos + up * 30, 255, 170, 90
		dl.brightness, dl.decay, dl.size, dl.dietime = 6, 2600 * size, 1100 * size, CurTime() + 0.6
	end

	local em = ParticleEmitter(pos)
	if not em then return end
	-- the fireball rolls up into itself
	for i = 1, (kind == "fire" and 22 or 13) * k do
		local p = em:Add(FIRE[random(2)], pos + VectorRand() * 14 * size)
		if p then
			p:SetVelocity(VectorRand() * 190 * size + Vector(0, 0, rand(60, 210) * size))
			p:SetDieTime(rand(0.3, 0.75)) p:SetStartAlpha(255) p:SetEndAlpha(0)
			p:SetStartSize(rand(14, 30) * size) p:SetEndSize(rand(60, 105) * size)
			p:SetRoll(rand(0, 6.28)) p:SetRollDelta(rand(-2, 2)) p:SetAirResistance(190) p:SetGravity(Vector(0, 0, 150))
			p:SetColor(255, random(190, 235), random(130, 180))
		end
	end
	-- smoke that rises and hangs
	for i = 1, 15 * k do
		local p = em:Add(SMOKE[random(9)], pos + VectorRand() * 26 * size + Vector(0, 0, 20))
		if p then
			local g = rand(18, 46) * (0.5 + lum * 0.6)
			p:SetVelocity(VectorRand() * 100 * size + Vector(0, 0, rand(70, 240) * size))
			p:SetDieTime(rand(3.2, 7)) p:SetStartAlpha(rand(150, 215)) p:SetEndAlpha(0)
			p:SetStartSize(rand(22, 40) * size) p:SetEndSize(rand(130, 240) * size)
			p:SetRoll(rand(0, 360)) p:SetRollDelta(rand(-0.35, 0.35)) p:SetAirResistance(70) p:SetGravity(Vector(rand(-9, 9), rand(-9, 9), 26))
			p:SetColor(g, g * 0.96, g * 0.92)
		end
	end
	if ground.Hit then
		-- dust pushed over the ground
		local side = up:Angle()
		local n = math.floor(26 * k)
		for i = 1, n do
			local a = i / n * 6.283 + rand(-0.1, 0.1)
			local dir = side:Right() * math.cos(a) + side:Up() * math.sin(a)
			local p = em:Add(SMOKE[random(9)], base + dir * 18 * size + up * 6)
			if p then
				local g = rand(95, 135) * lum
				p:SetVelocity(dir * rand(520, 900) * size + up * rand(10, 60))
				p:SetDieTime(rand(1.1, 2.4)) p:SetStartAlpha(rand(80, 130)) p:SetEndAlpha(0)
				p:SetStartSize(rand(10, 18) * size) p:SetEndSize(rand(60, 100) * size)
				p:SetRoll(rand(0, 360)) p:SetRollDelta(rand(-0.6, 0.6)) p:SetAirResistance(330) p:SetGravity(up * 12)
				p:SetColor(g, g * 0.93, g * 0.83)
			end
		end
		-- torn up dirt
		for i = 1, 26 * k do
			local p = em:Add("effects/fleck_cement" .. random(2), base + VectorRand() * 10)
			if p then
				local g = rand(45, 95) * lum
				p:SetVelocity((VectorRand() * 0.75 + up * rand(0.5, 1.5)) * rand(180, 520) * size)
				p:SetDieTime(rand(1.6, 3)) p:SetStartAlpha(255) p:SetEndAlpha(0)
				local s = rand(0.8, 2.8) * size
				p:SetStartSize(s) p:SetEndSize(s) p:SetRoll(rand(0, 360)) p:SetRollDelta(rand(-14, 14))
				p:SetGravity(Vector(0, 0, -620)) p:SetCollide(true) p:SetBounce(0.3) p:SetColor(g, g * 0.88, g * 0.74)
			end
		end
	end
	-- sparks drawn out by their own speed, and embers that take their time
	for i = 1, (kind == "metal" and 60 or 34) * k do
		local p = em:Add("effects/spark", pos)
		if p then
			p:SetVelocity((VectorRand() + up * 0.35):GetNormalized() * rand(380, 1250) * size)
			p:SetDieTime(rand(0.4, 1.3)) p:SetStartAlpha(255) p:SetEndAlpha(60)
			p:SetStartSize(rand(1.2, 2.4)) p:SetEndSize(0) p:SetStartLength(rand(14, 34)) p:SetEndLength(3)
			p:SetGravity(Vector(0, 0, -560)) p:SetAirResistance(55) p:SetCollide(true) p:SetBounce(0.45) p:SetColor(255, random(180, 225), random(100, 150))
		end
	end
	for i = 1, 20 * k do
		local p = em:Add("effects/fire_embers" .. random(3), pos + VectorRand() * 30 * size)
		if p then
			p:SetVelocity(VectorRand() * 210 * size + Vector(0, 0, rand(60, 260)))
			p:SetDieTime(rand(1.6, 4.2)) p:SetStartAlpha(255) p:SetEndAlpha(0) p:SetStartSize(rand(1, 3)) p:SetEndSize(0)
			p:SetRoll(rand(0, 360)) p:SetRollDelta(rand(-3, 3)) p:SetAirResistance(60) p:SetGravity(Vector(rand(-30, 30), rand(-30, 30), rand(-40, 20)))
		end
	end
	em:Finish()
end

net.Receive("hg_boom_fx", function()
	local pos, size, kind = net.ReadVector(), net.ReadFloat(), net.ReadUInt(2)
	hg.BoomFX(pos, size, kind == 1 and "fire" or kind == 2 and "metal" or nil)
end)

hook.Add("PostDrawTranslucentRenderables", "hg_boom_fx", function(depth, sky)
	if depth or sky or not rings[1] then return end
	for i = #rings, 1, -1 do
		local r = rings[i]
		local t = (CurTime() - r.at) / 0.42
		if t >= 1 or t < 0 then table.remove(rings, i) continue end
		local out = 1 - (1 - t) ^ 3
		-- the flash
		if t < 0.3 then
			local f = 1 - t / 0.3
			render.SetMaterial(glow)
			render.DrawSprite(r.pos, 900 * r.size * (0.5 + f * 0.5), 900 * r.size * (0.5 + f * 0.5), Color(255, 215, 165, 255 * f))
			render.DrawSprite(r.pos, 340 * r.size, 340 * r.size, Color(255, 255, 240, 255 * f))
		end
		-- the pressure wave: through the air and over the ground
		local a = (1 - t) ^ 1.5
		render.SetMaterial(ringMat)
		if r.base then
			render.DrawQuadEasy(r.base + r.n * 2, r.n, 1500 * out * r.size, 1500 * out * r.size, Color(255, 236, 214, 120 * a), 0)
		end
		local look = (EyePos() - r.pos):GetNormalized()
		render.DrawQuadEasy(r.pos + look * 20, look, 980 * out * r.size, 980 * out * r.size, Color(255, 240, 225, 85 * a), 0)
	end
end)

-- the jets of a gas tank ---------------------------------------------------------------------------
local tanks = {}
net.Receive("hg_propane", function()
	local ent = net.ReadEntity()
	local from, ends = net.ReadFloat(), net.ReadFloat()
	local jets = {}
	for i = 1, net.ReadUInt(3) do jets[i] = { net.ReadVector(), net.ReadNormal() } end
	if not IsValid(ent) then return end
	tanks[ent] = tanks[ent] or { acc = 0 }
	local t = tanks[ent]
	t.from, t.ends, t.jets = from, ends, jets
end)

local core = Material("effects/blueblackflash")
hook.Add("Think", "hg_propane_jets", function()
	if not next(tanks) then return end
	local ft = FrameTime()
	if ft <= 0 then return end
	for ent, t in pairs(tanks) do
		if not IsValid(ent) or CurTime() > t.ends + 0.3 then tanks[ent] = nil continue end
		local f = clamp((CurTime() - t.from) / (t.ends - t.from), 0, 1)
		local dist = EyePos():DistToSqr(ent:GetPos())
		if dist > 4000 * 4000 then continue end
		local grow = Lerp(f ^ 1.3, 0.32, 1.75)
		t.acc = t.acc + ft * (dist > 1500 * 1500 and 35 or 90 + 90 * grow)
		local n = math.min(math.floor(t.acc), 16)
		t.acc = t.acc - n
		local em = n > 0 and ParticleEmitter(ent:GetPos())
		local vel = ent:GetVelocity()
		for j, jet in ipairs(t.jets) do
			local at = ent:LocalToWorld(jet[1])
			local dir = (ent:LocalToWorld(jet[2]) - ent:GetPos()):GetNormalized()
			if em then
				for i = 1, n do
					local s = i / n
					local go = dir * rand(330, 430) * grow
					local p = em:Add(FIRE[random(2)], at + go * ft * s)
					if p then
						-- blue at the hole, white and orange further out
						p:SetVelocity(vel + go + VectorRand() * 24 * grow)
						p:SetDieTime(rand(0.2, 0.42)) p:SetStartAlpha(245) p:SetEndAlpha(0)
						p:SetStartSize(rand(1.4, 2.6) * (0.7 + grow * 0.5)) p:SetEndSize(rand(13, 24) * grow)
						p:SetRoll(rand(0, 6.28)) p:SetRollDelta(rand(-5, 5)) p:SetAirResistance(120) p:SetGravity(Vector(0, 0, 170))
						p:SetCollide(true) p:SetBounce(0.15)
						p:SetColor(255, random(175, 235), random(120, 190))
					end
				end
				if random(3) == 1 then
					local p = em:Add("effects/blueflare1", at + dir * 3)
					if p then p:SetVelocity(vel + dir * 200 * grow) p:SetDieTime(0.08) p:SetStartAlpha(255) p:SetEndAlpha(0) p:SetStartSize(4 * grow) p:SetEndSize(9 * grow) p:SetColor(150, 180, 255) end
					p = em:Add(SMOKE[random(9)], at + dir * 90 * grow)
					if p then p:SetVelocity(dir * 80 * grow + Vector(0, 0, 60)) p:SetDieTime(rand(0.9, 1.8)) p:SetStartAlpha(70) p:SetEndAlpha(0) p:SetStartSize(12 * grow) p:SetEndSize(46 * grow) p:SetRoll(rand(0, 360)) p:SetColor(30, 28, 26) p:SetAirResistance(60) end
				end
			end
			local dl = DynamicLight(ent:EntIndex() * 8 + j)
			if dl then
				dl.pos, dl.r, dl.g, dl.b = at + dir * 40 * grow, 255, 145, 60
				dl.brightness, dl.decay, dl.size, dl.dietime = 2 + grow + rand(-0.4, 0.4), 1500, 170 + 240 * grow, CurTime() + 0.12
			end
		end
		if em then em:Finish() end
	end
end)