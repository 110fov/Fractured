AddCSLuaFile()
-- A hand, a foot, a forearm or a leg from the knee down that came off (homigrad/headgib/init_sv.lua).
-- The entity stands where the bone was and is turned the way it was: +X runs down the limb. What is
-- seen is drawn from the body it belonged to (homigrad/gib/cl_limbs.lua)
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Limb"
ENT.Spawnable = false

local BOX = {
	larm = { Vector(0, -1.7, -1.7), Vector(17, 1.7, 1.7), 3 },
	lleg = { Vector(0, -2.4, -2.4), Vector(18.5, 2.4, 2.4), 7 },
	larmend = { Vector(0, -1, -1.7), Vector(7, 1.2, 1.7), 1.5 },
	llegend = { Vector(-1.5, -2, -1.8), Vector(7.5, 2, 1.8), 2.5 },
}

if SERVER then
	function ENT:Initialize()
		self:SetModel("models/gibs/hgibs.mdl")
		self:DrawShadow(false)
		local box = BOX["l" .. string.sub(self.hgPart or "larm", 2)] or BOX.larm
		self:PhysicsInitBox(box[1], box[2], "flesh")
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:SetSolid(SOLID_VPHYSICS)
		self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
		self.Health_ = 45
		local phys = self:GetPhysicsObject()
		if not IsValid(phys) then return end
		phys:SetMass(box[3])
		phys:SetDamping(0.1, 1.2)
		phys:Wake()
	end

	local splats = 0
	function ENT:PhysicsCollide(data)
		local now = CurTime()
		if data.Speed < 60 or (self.NextHit or 0) > now then return end
		self.NextHit = now + 0.14
		local hard = math.Clamp((data.Speed - 60) / 450, 0, 1)
		self:EmitSound("physics/flesh/flesh_impact_hard" .. math.random(6) .. ".wav", 58 + 14 * hard, math.random(98, 114), 0.3 + 0.6 * hard)
		self.Splats = (self.Splats or 0) + 1
		if self.Splats > 9 or splats > now then return end
		splats = now + 0.05
		local at, n = data.HitPos, data.HitNormal
		timer.Simple(0, function() util.Decal("Blood", at - n * 4, at + n * 4) end)
	end

	function ENT:OnTakeDamage(dmg)
		self:TakePhysicsDamage(dmg)
		self.Health_ = self.Health_ - dmg:GetDamage()
		if self.Health_ > 0 or self.Broken then return end
		self.Broken = true
		local pos, dir = self:WorldSpaceCenter(), dmg:GetDamageForce():GetNormalized()
		if hg.SpawnBloodCloud then hg.SpawnBloodCloud(pos, dir, 0.6, 1) end
		if hg.SpawnNuggets then hg.SpawnNuggets(self, pos, 4, dir + Vector(0, 0, 0.5), 0.8) end
		self:Remove()
	end
	return
end

function ENT:Initialize() self:SetRenderBounds(Vector(-24, -24, -24), Vector(24, 24, 24)) end
function ENT:Draw() if hg.DrawLimb then hg.DrawLimb(self) end end
function ENT:OnRemove() if hg.FreeLimb then hg.FreeLimb(self) end end