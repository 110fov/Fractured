-- Beatdown: paint thrown up round somebody. Scale 1 they come in, 2 the fury lets go.
-- Start is the colour, 0..255
function EFFECT:Init(data)
	local at, c, kind = data:GetOrigin(), data:GetStart(), data:GetScale()
	local big = kind >= 2
	local em = ParticleEmitter(at)
	if not em then return end
	for i = 1, big and 46 or 30 do
		local a = i / (big and 46 or 30) * math.pi * 2
		local out = Vector(math.cos(a), math.sin(a), 0)
		local p = em:Add(("particle/smokesprites_00%02d"):format(math.random(16)), at + out * 6)
		if p then
			p:SetVelocity(out * math.Rand(big and 380 or 170, big and 520 or 240) + Vector(0, 0, math.Rand(4, 40)))
			p:SetDieTime(math.Rand(0.5, big and 1.1 or 0.8))
			p:SetStartAlpha(170) p:SetEndAlpha(0)
			p:SetStartSize(8) p:SetEndSize(math.Rand(24, big and 52 or 34))
			p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-2, 2))
			p:SetAirResistance(big and 260 or 300)
			p:SetColor(c.x, c.y, c.z)
		end
	end
	-- a column of it, and drops
	for i = 1, big and 26 or 14 do
		local p = em:Add(("particle/smokesprites_00%02d"):format(math.random(16)), at + VectorRand() * 8 + Vector(0, 0, math.Rand(0, 50)))
		if p then
			p:SetVelocity(Vector(0, 0, math.Rand(30, big and 260 or 120)) + VectorRand() * 30)
			p:SetDieTime(math.Rand(0.4, 0.9))
			p:SetStartAlpha(big and 90 or 120) p:SetEndAlpha(0)
			p:SetStartSize(10) p:SetEndSize(math.Rand(20, 36))
			p:SetRoll(math.Rand(0, 360)) p:SetAirResistance(120)
			if big then p:SetColor(200, 24, 16) else p:SetColor(c.x, c.y, c.z) end
		end
	end
	for i = 1, big and 60 or 36 do
		local p = em:Add("effects/fleck_cement" .. math.random(1, 2), at + Vector(0, 0, 10))
		if p then
			p:SetVelocity(VectorRand() * (big and 260 or 130) + Vector(0, 0, math.Rand(90, big and 420 or 260)))
			p:SetDieTime(math.Rand(0.7, 1.6))
			p:SetStartAlpha(255) p:SetEndAlpha(0)
			local s = math.Rand(0.7, 2.4)
			p:SetStartSize(s) p:SetEndSize(s * 0.5)
			p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-9, 9))
			p:SetGravity(Vector(0, 0, -620)) p:SetCollide(true) p:SetBounce(0.2)
			p:SetColor(c.x, c.y, c.z)
		end
	end
	em:Finish()
end
function EFFECT:Think() return false end
function EFFECT:Render() end