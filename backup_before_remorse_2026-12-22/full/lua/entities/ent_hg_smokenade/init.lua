AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

ENT.Exploded = false
function ENT:Initialize()
	self:SetModel(self.Model)
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)
	self:SetCollisionGroup(COLLISION_GROUP_NONE)
	self:SetUseType(USE_TOGGLE)
	self:DrawShadow(true)
	local phys = self:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetMass(5)
		phys:Wake()
		phys:EnableMotion(true)
	end
end

function ENT:Use(ply)
	if self:IsPlayerHolding() then return end

	ply:PickupObject(self)
end

function ENT:Think()
	if CLIENT then return end
	self:NextThink(CurTime())
	if not self.Exploded then self:Explode() end
	return true
end

function ENT:DoParticle()
	if not IsValid(self) then return end

	local effectData = EffectData()
	effectData:SetOrigin(self:GetPos() + Vector(0, 0, 6))
	effectData:SetEntity(self)

	-- Custom effect (lua/effects/eff_jack_smokebomb.lua) so the smoke collides
	-- with the world and can't clip through walls.
	util.Effect("eff_jack_smokebomb", effectData, true, true)
end

function ENT:Explode()
	self.Exploded = true
	self.snd = self:StartLoopingSound("Weapon_FlareGun.Burn")

	self:DoParticle()

	-- The effect handles the smoke for ~22 seconds; stop the loop with it.
	timer.Simple(22, function()
		if IsValid(self) then
			self:StopLoopingSound(self.snd or 0)
		end
	end)
end