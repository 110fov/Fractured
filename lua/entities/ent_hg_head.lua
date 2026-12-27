AddCSLuaFile()
-- Somebody's head (homigrad/gib/sh_heads.lua). The skull is only what it rolls on: what is seen is
-- drawn in homigrad/gib/cl_heads.lua
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Head"
ENT.Spawnable = false

local SKULL = "models/gibs/hgibs.mdl"

if SERVER then
	function ENT:Initialize()
		self:SetModel(SKULL)
		self:SetUseType(SIMPLE_USE)
		self:DrawShadow(false)
		self:Solid()
		self.Health_ = 70
	end

	function ENT:Solid()
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:SetSolid(SOLID_VPHYSICS)
		self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
		local phys = self:GetPhysicsObject()
		if not IsValid(phys) then return end
		phys:SetMass(5)
		phys:SetMaterial("flesh")
		-- (round, but it does not roll for ever)
		phys:SetDamping(0.15, 1.4)
		phys:Wake()
	end

	function ENT:Use(ply)
		if IsValid(ply) and ply:IsPlayer() then hg.TakeHead(ply, self) end
	end

	local splats = 0
	function ENT:PhysicsCollide(data)
		local now = CurTime()
		if data.Speed < 70 or (self.NextHit or 0) > now then return end
		self.NextHit = now + 0.12
		local hard = math.Clamp((data.Speed - 70) / 500, 0, 1)
		self:EmitSound("physics/flesh/flesh_impact_hard" .. math.random(6) .. ".wav", 62 + 14 * hard, math.random(92, 108), 0.35 + 0.65 * hard)
		if hard > 0.35 then self:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 66, 100, 0.6 * hard) end
		self.Splats = (self.Splats or 0) + 1
		if self.Splats > 14 and hard < 0.4 or splats > now then return end
		splats = now + 0.05
		local at, n = data.HitPos, data.HitNormal
		timer.Simple(0, function() util.Decal("Blood", at - n * 4, at + n * 4) end)
	end

	function ENT:OnTakeDamage(dmg)
		self:TakePhysicsDamage(dmg)
		local at = dmg:GetDamagePosition()
		if at:IsZero() then at = self:GetPos() end
		if hg.SpawnBloodCloud and (self.NextCloud or 0) < CurTime() then
			self.NextCloud = CurTime() + 0.3
			hg.SpawnBloodCloud(at, -dmg:GetDamageForce():GetNormalized(), 0.4, 1)
		end
		self.Health_ = self.Health_ - dmg:GetDamage()
		if self.Health_ > 0 or self.Broken then return end
		-- there is nothing left of it
		self.Broken = true
		local pos, dir = self:GetPos(), dmg:GetDamageForce():GetNormalized()
		if hg.SpawnBloodCloud then hg.SpawnBloodCloud(pos, dir, 1, 2) end
		if hg.SpawnNuggets then hg.SpawnNuggets(self, pos, 7, dir + Vector(0, 0, 0.5), 1) end
		if hg.HeadGibSound then hg.HeadGibSound(self) end
		self:Remove()
	end
	return
end

function ENT:Initialize()
	self:SetRenderBounds(Vector(-34, -34, -34), Vector(34, 34, 34))
end
function ENT:Draw()
	if hg.DrawHead and not IsValid(self:GetNWEntity("hgBy")) then hg.DrawHead(self, self:GetPos(), self:GetAngles()) end
end
function ENT:OnRemove()
	if hg.FreeHead then hg.FreeHead(self) end
end