-- A piece of a burst tank. It cuts whoever it hits and throws them back, sticks in walls or
-- clatters over the floor, and stays there for a while.
AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Shrapnel"
ENT.Spawnable = false
ENT.RenderGroup = RENDERGROUP_OPAQUE

local MODEL = "models/fractured/tank_shard%d.mdl"
for i = 1, 4 do util.PrecacheModel(MODEL:format(i)) end

if SERVER then
	local THROW = 1 -- one throw per person and explosion
	function ENT:Initialize()
		self:SetModel(MODEL:format(self.kind or 1))
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:SetSolid(SOLID_VPHYSICS)
		self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
		self.born = CurTime()
		self.last = self:GetPos()
		self.done = {}
		local phys = self:GetPhysicsObject()
		if IsValid(phys) then phys:SetMass(4) phys:SetMaterial("metal") phys:SetDragCoefficient(0.4) phys:Wake() end
		SafeRemoveEntityDelayed(self, math.Rand(55, 80))
	end

	function ENT:Hit(ent, pos, dir, speed)
		local ply = ent:IsPlayer() and ent or hg.RagdollOwner(ent)
		local who = IsValid(ply) and ply or ent
		if self.done[who] then return end
		self.done[who] = true
		local k = math.Clamp(speed / 1500, 0.2, 1.2)
		local d = DamageInfo()
		d:SetDamage(30 * k)
		d:SetDamageType(DMG_SLASH)
		d:SetAttacker(IsValid(self.owner) and self.owner or self)
		d:SetInflictor(self)
		d:SetDamagePosition(pos)
		d:SetDamageForce(dir * speed * 6)
		ent:TakeDamageInfo(d)
		ent:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", 78, math.random(80, 100))
		-- the blow
		if self.blast and self.blast[who] then return end
		if self.blast then self.blast[who] = THROW end
		local push = dir * (260 + 220 * k) + Vector(0, 0, 130)
		timer.Simple(0, function()
			if IsValid(ply) and ply:IsPlayer() and ply:Alive() then
				if not IsValid(ply.FakeRagdoll) then hg.ForceDown(ply, 1.4, "shrapnel") end
				ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ent
			end
			if IsValid(ent) and ent:IsRagdoll() then
				for i = 0, ent:GetPhysicsObjectCount() - 1 do
					local ph = ent:GetPhysicsObjectNum(i)
					if IsValid(ph) then ph:SetVelocity(ph:GetVelocity() * 0.4 + push) end
				end
			end
		end)
	end

	function ENT:Think()
		if self.still then self:NextThink(CurTime() + 5) return true end
		local pos, vel = self:GetPos(), self:GetVelocity()
		local speed = vel:Length()
		if speed > 330 and CurTime() - self.born < 3 then
			local dir = (pos - self.last):GetNormalized()
			local tr = util.TraceHull({ start = self.last, endpos = pos + vel * FrameTime(), mins = Vector(-3, -3, -3), maxs = Vector(3, 3, 3), mask = MASK_SHOT,
				filter = function(e) return e ~= self and (e:IsPlayer() or e:IsRagdoll() or e:IsNPC()) and not self.done[e] end })
			if IsValid(tr.Entity) then
				self:Hit(tr.Entity, tr.HitPos, dir, speed)
				local phys = self:GetPhysicsObject()
				if IsValid(phys) then phys:SetVelocity(vel * 0.35 + VectorRand() * 60) end
			end
			self.last = pos
			self:NextThink(CurTime())
			return true
		end
		if speed < 8 and CurTime() - self.born > 4 then
			self.still = true
			local phys = self:GetPhysicsObject()
			if IsValid(phys) then phys:Sleep() end
		end
		self:NextThink(CurTime() + 0.2)
		return true
	end

	function ENT:PhysicsCollide(data, phys)
		if data.Speed < 90 or (self.nextSound or 0) > CurTime() then return end
		self.nextSound = CurTime() + 0.09
		self:EmitSound("physics/metal/metal_sheet_impact_" .. (data.Speed > 500 and "bullet" .. math.random(2) or "hard" .. ({ 2, 6, 7, 8 })[math.random(4)]) .. ".wav", 72, math.random(95, 130), 0.75)
		-- fast and straight on: it stays in the wall
		if data.Speed > 750 and data.HitEntity:IsWorld() and math.abs(data.OurOldVelocity:GetNormalized():Dot(data.HitNormal)) > 0.6 and math.random(2) == 1 then
			local ed = EffectData()
			ed:SetOrigin(data.HitPos) ed:SetNormal(-data.HitNormal) ed:SetMagnitude(1.5) ed:SetScale(1) ed:SetRadius(3)
			util.Effect("Sparks", ed)
			timer.Simple(0, function() if IsValid(self) and IsValid(phys) then phys:EnableMotion(false) self.still = true end end)
		end
	end
	return
end

local smoke = Material("trails/smoke")
function ENT:Initialize() self.born, self.way = CurTime(), {} end

function ENT:Draw()
	-- hot from the fire at first
	local heat = math.Clamp(1 - (CurTime() - self.born) / 5, 0, 1)
	if heat > 0 then
		local c = self:GetColor()
		render.SetColorModulation(c.r / 255 * (1 + heat * 1.6), c.g / 255 * (1 + heat * 0.35), c.b / 255 * (1 - heat * 0.3))
		self:DrawModel()
		render.SetColorModulation(1, 1, 1)
	else
		self:DrawModel()
		return
	end
	-- the smoke it pulls behind it
	local now = CurTime()
	local w = self.way
	if (self.nextWay or 0) < now and now - self.born < 2.2 and self:GetVelocity():LengthSqr() > 120 * 120 then
		self.nextWay = now + 0.025
		w[#w + 1] = { self:GetPos(), now }
	end
	while w[1] and now - w[1][2] > 0.9 do table.remove(w, 1) end
	if #w > 2 then
		render.SetMaterial(smoke)
		render.StartBeam(#w)
		for i, p in ipairs(w) do
			local a = 1 - (now - p[2]) / 0.9
			local g = 45 + 120 * a * a * heat
			render.AddBeam(p[1] + Vector(0, 0, (1 - a) * 9), 3 + (1 - a) * 9, i / 6, Color(g + 30 * a, g, g * 0.9, 130 * a * i / #w))
		end
		render.EndBeam()
	end
end