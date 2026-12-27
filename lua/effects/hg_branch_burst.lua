-- a branch bursting: chips and splinters thrown out, dust and bark
local CHIPS = { "models/fractured/wood_splinter1.mdl", "models/fractured/wood_splinter2.mdl", "models/fractured/wood_splinter3.mdl" }
local floor = {}

function EFFECT:Init(data)
	local at, dir = data:GetOrigin(), data:GetNormal()
	local much = data:GetScale()
	if much <= 0 or much == 1 then much = 1 end
	local em = ParticleEmitter(at)
	if em then
		for i = 1, math.ceil(14 * much) do
			local p = em:Add(("particle/smokesprites_00%02d"):format(math.random(16)), at + VectorRand() * 2)
			if p then
				p:SetVelocity(dir * math.Rand(10, 60) + VectorRand() * 34 * much)
				p:SetDieTime(math.Rand(0.5, 1.1))
				p:SetStartAlpha(58) p:SetEndAlpha(0)
				p:SetStartSize(2) p:SetEndSize(math.Rand(7, 13) * much)
				p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-1, 1))
				p:SetColor(150, 124, 92) p:SetAirResistance(140) p:SetGravity(Vector(0, 0, -20))
			end
		end
		for i = 1, math.ceil(34 * much) do
			local p = em:Add("effects/fleck_wood" .. math.random(1, 2), at)
			if p then
				p:SetVelocity(dir * math.Rand(20, 170) + VectorRand() * 120)
				p:SetDieTime(math.Rand(1.2, 2.6))
				p:SetStartAlpha(255) p:SetEndAlpha(0)
				local s = math.Rand(0.4, 1.5)
				p:SetStartSize(s) p:SetEndSize(s * 0.8)
				p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-12, 12))
				local c = math.random(150, 235)
				p:SetColor(c, c * 0.8, c * 0.56)
				p:SetGravity(Vector(0, 0, -560)) p:SetAirResistance(30)
				p:SetCollide(true) p:SetBounce(0.25)
			end
		end
		em:Finish()
	end
	for i = 1, math.ceil(7 * much) do
		if #floor > 40 then SafeRemoveEntity(table.remove(floor, 1)) end
		local c = ents.CreateClientProp(CHIPS[math.random(#CHIPS)])
		if IsValid(c) then
			c:SetPos(at + VectorRand() * 2)
			c:SetAngles(AngleRand())
			c:SetModelScale(math.Rand(0.25, 0.55), 0)
			c:Spawn()
			c:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
			local phys = c:GetPhysicsObject()
			if IsValid(phys) then phys:SetVelocity(dir * math.Rand(30, 160) + VectorRand() * 130 + vector_up * 60) phys:AddAngleVelocity(VectorRand() * 700) end
			floor[#floor + 1] = c
			SafeRemoveEntityDelayed(c, math.Rand(14, 22))
		end
	end
end

function EFFECT:Think() return false end
function EFFECT:Render() end