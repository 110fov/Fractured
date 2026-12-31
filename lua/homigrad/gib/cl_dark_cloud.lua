-- A big dark cloud of blood: a head that comes off, a torso that is opened (hg.DarkCloud in
-- headgib/init_sv.lua). It shoots out, swells, hangs in the air for a few seconds and sinks.
local SMOKE = { "particle/smokesprites_0001", "particle/smokesprites_0004", "particle/smokesprites_0007", "particle/smokesprites_0010", "particle/smokesprites_0013" }
local DROPS = { "effects/blood_core", "effects/blood" }
local rand = math.Rand
local last, count = 0, 0

function hg.DrawDarkCloud(pos, dir, scale)
	-- (three at the same time are enough for anybody)
	local now = CurTime()
	if now - last > 0.5 then last, count = now, 0 end
	count = count + 1
	if count > 3 then return end
	local far = EyePos():DistToSqr(pos)
	if far > 3000 * 3000 then return end
	local much = far > 1200 * 1200 and 0.5 or 1
	local em = ParticleEmitter(pos, false)
	if not em then return end
	local light = render.GetLightColor(pos + Vector(0, 0, 8))
	local lit = math.Clamp(math.max(light.x, light.y, light.z) * 1.6 + 0.12, 0.15, 1)
	-- the cloud itself
	for i = 1, math.ceil(24 * much) do
		local p = em:Add(SMOKE[math.random(#SMOKE)], pos + VectorRand(-4, 4) * scale)
		if p then
			-- (it stays about them: most of it goes a hand's breadth or two, a little of it far)
			local out = dir * (i % 5 == 0 and rand(60, 150) or rand(5, 60)) + VectorRand(-62, 62)
			p:SetVelocity(out * scale)
			p:SetAirResistance(rand(140, 220))
			p:SetGravity(Vector(0, 0, rand(-48, -16)))
			p:SetDieTime(rand(2.2, 5))
			p:SetStartSize(rand(6, 12) * scale)
			p:SetEndSize(rand(26, 48) * scale)
			p:SetStartAlpha(rand(170, 235))
			p:SetEndAlpha(0)
			p:SetRoll(rand(0, 360))
			p:SetRollDelta(rand(-0.6, 0.6))
			local k = rand(0.65, 1) * lit
			p:SetColor(66 * k, 3 * k, 2 * k)
			p:SetCollide(true)
			p:SetBounce(0.05)
		end
	end
	-- and what is too heavy to hang
	for i = 1, math.ceil(16 * much) do
		local p = em:Add(DROPS[math.random(#DROPS)], pos + VectorRand(-3, 3))
		if p then
			p:SetVelocity((dir * rand(60, 260) + VectorRand(-90, 90) + Vector(0, 0, rand(0, 90))) * scale)
			p:SetAirResistance(30)
			p:SetGravity(Vector(0, 0, -520))
			p:SetDieTime(rand(0.5, 1.1))
			p:SetStartSize(rand(1.5, 4) * scale)
			p:SetEndSize(rand(3, 7) * scale)
			p:SetStartLength(rand(4, 10))
			p:SetEndLength(rand(8, 16))
			p:SetStartAlpha(240)
			p:SetEndAlpha(0)
			p:SetRoll(rand(0, 360))
			p:SetColor(84 * lit, 4 * lit, 3 * lit)
		end
	end
	em:Finish()
end

net.Receive("hg_dark_cloud", function() hg.DrawDarkCloud(net.ReadVector(), net.ReadNormal(), net.ReadFloat()) end)