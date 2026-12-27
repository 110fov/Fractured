AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

function ENT:Initialize()
	self:SetModel(self.Model)
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)
	self:SetUseType(SIMPLE_USE)
	-- not into the one who throws it
	if IsValid(self.owner) then self:SetOwner(self.owner) end
	local phys = self:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetMass(2)
		phys:SetDragCoefficient(0.05)
		phys:Wake()
	end
	self.born = CurTime()
end

function ENT:PhysicsCollide(data)
	if self.Broken or self.hit then return end
	if data.Speed > self.BreakSpeed then
		-- (not in here: this is the middle of the physics)
		self.hit = { ent = data.HitEntity, pos = data.HitPos, normal = -data.HitNormal, dir = data.OurOldVelocity:GetNormalized() }
		self:NextThink(CurTime())
	elseif data.Speed > 20 then
		self:EmitSound("physics/glass/glass_impact_bullet" .. math.random(4) .. ".wav", 55, math.random(95, 105), 0.5)
	end
end

function ENT:OnTakeDamage()
	if not self.Broken and not self.hit then self.hit = { pos = self:GetPos(), normal = vector_up, dir = vector_up } self:NextThink(CurTime()) end
end

function ENT:Think()
	if self.Broken then return end
	local h = self.hit
	if not h and self.thrown and CurTime() - self.born > 6 then h = { pos = self:GetPos(), normal = vector_up, dir = vector_up } end
	if h then
		self.Broken = true
		hg.Acid.Shatter(h.pos, h.normal, h.dir, h.ent, self.owner, self)
		self:Remove()
		return
	end
	self:NextThink(CurTime() + 0.05)
	return true
end