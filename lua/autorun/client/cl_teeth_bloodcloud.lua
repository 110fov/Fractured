-- Fractured: a very small blood cloud at the mouth when a hit knocks teeth out
-- (sent by homigrad/organism/tier_1/modules/sv_teeth.lua). It keeps puffing
-- from wherever the mouth is for a moment, so it follows the player whether
-- they stand, fall into a ragdoll or get up again.

if not CLIENT then return end

local MAT = "particle/particle_smokegrenade"
local clouds = {} -- { owner, untilT, nextT, n }
local emitter

-- the body showing the face right now (death ragdoll, fake ragdoll, player)
local function FaceBody(owner)
	if not IsValid(owner) then return nil end
	if not owner:IsPlayer() then return owner end
	local ent = owner:GetNWEntity("RagdollDeath")
	if not IsValid(ent) then ent = owner:GetNWEntity("FakeRagdoll") end
	if not IsValid(ent) then ent = owner end
	return ent
end

local function MouthPos(body)
	local att = body:LookupAttachment("mouth")
	if att and att > 0 then
		local a = body:GetAttachment(att)
		if a then return a.Pos, a.Ang:Forward() end
	end
	local eyes = body:LookupAttachment("eyes")
	if eyes and eyes > 0 then
		local a = body:GetAttachment(eyes)
		if a then return a.Pos - a.Ang:Up() * 4.5, a.Ang:Forward() end
	end
	local head = body:LookupBone("ValveBiped.Bip01_Head1")
	if head then
		local pos, ang = body:GetBonePosition(head)
		if pos then return pos + ang:Forward() * 4 - ang:Up() * 2, ang:Right() end
	end
end

net.Receive("hg_teeth_bloodcloud", function()
	local owner = net.ReadEntity()
	local n = net.ReadUInt(4)
	if not IsValid(owner) then return end
	local now = CurTime()
	clouds[owner] = { untilT = now + math.Clamp(0.7 + n * 0.15, 0.7, 1.4), nextT = now, n = n, startT = now }
end)

hook.Add("Think", "HG_TeethBloodCloud", function()
	if next(clouds) == nil then return end
	local now = CurTime()

	for owner, c in pairs(clouds) do
		if not IsValid(owner) or now > c.untilT then
			clouds[owner] = nil
			continue
		end
		if now < c.nextT then continue end
		c.nextT = now + 0.045

		local body = FaceBody(owner)
		if not IsValid(body) or body:IsDormant() then continue end
		local pos, face = MouthPos(body)
		if not pos then continue end
		face = face or vector_up

		if not IsValid(emitter) then emitter = ParticleEmitter(pos, false) end
		if not IsValid(emitter) then continue end
		emitter:SetPos(pos)

		-- thinner as it ends
		local life = 1 - (now - c.startT) / (c.untilT - c.startT)
		local bodyVel = body:GetVelocity()
		local count = (c.n >= 3 and life > 0.5) and 2 or 1
		for _ = 1, count do
			local p = emitter:Add(MAT, pos + VectorRand() * 0.6)
			if p then
				p:SetVelocity(bodyVel * 0.9 + face * math.Rand(6, 16) + VectorRand() * 4)
				p:SetAirResistance(120)
				p:SetGravity(Vector(0, 0, -18))
				p:SetDieTime(math.Rand(0.45, 0.8))
				p:SetStartAlpha(math.Rand(90, 140) * (0.5 + 0.5 * life))
				p:SetEndAlpha(0)
				p:SetStartSize(math.Rand(0.8, 1.6))
				p:SetEndSize(math.Rand(3.5, 5.5) + math.min(c.n, 4) * 0.4)
				p:SetRoll(math.Rand(0, 360))
				p:SetRollDelta(math.Rand(-1.5, 1.5))
				local r = math.random(95, 135)
				p:SetColor(r, 0, 0)
				p:SetLighting(true)
			end
		end
	end
end)
