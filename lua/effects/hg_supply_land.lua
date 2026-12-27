-- the crate comes down: a ring of dust, bits of the ground
function EFFECT:Init(data)
	local at = data:GetOrigin()
	local em = ParticleEmitter(at)
	if not em then return end
	local l = render.GetLightColor(at + Vector(0, 0, 10))
	local v = math.Clamp(60 + (l.x + l.y + l.z) / 3 * 190, 50, 190)
	for i = 1, 34 do
		local a = i / 34 * math.pi * 2 + math.Rand(-0.08, 0.08)
		local out = Vector(math.cos(a), math.sin(a), 0)
		local p = em:Add(("particle/smokesprites_00%02d"):format(math.random(16)), at + out * 12 + Vector(0, 0, 3))
		if p then
			p:SetVelocity(out * math.Rand(120, 250) + Vector(0, 0, math.Rand(4, 34)))
			p:SetDieTime(math.Rand(0.8, 1.7)) p:SetStartAlpha(120) p:SetEndAlpha(0)
			p:SetStartSize(7) p:SetEndSize(math.Rand(26, 46))
			p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-1, 1)) p:SetAirResistance(210)
			p:SetColor(v, v * 0.94, v * 0.84)
		end
	end
	for i = 1, 26 do
		local p = em:Add("effects/fleck_cement" .. math.random(1, 2), at + VectorRand() * 8 + Vector(0, 0, 4))
		if p then
			p:SetVelocity(VectorRand() * 120 + Vector(0, 0, math.Rand(80, 220)))
			p:SetDieTime(math.Rand(0.6, 1.3)) p:SetStartAlpha(255) p:SetEndAlpha(0)
			p:SetStartSize(math.Rand(0.6, 1.9)) p:SetEndSize(0.4) p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-8, 8))
			p:SetGravity(Vector(0, 0, -600)) p:SetCollide(true) p:SetBounce(0.25)
			p:SetColor(v * 0.6, v * 0.52, v * 0.42)
		end
	end
	em:Finish()
end
function EFFECT:Think() return false end
function EFFECT:Render() end