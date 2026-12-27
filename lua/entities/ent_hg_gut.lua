AddCSLuaFile()
-- The end of a gut that somebody pulls at (homigrad/gib/sv_gut_pull.lua). Never seen itself.
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Intestine"
ENT.Spawnable = false

if SERVER then
	function ENT:Initialize()
		self:SetModel("models/props_junk/PopCan01a.mdl")
		self:PhysicsInitSphere(1.6, "flesh")
		self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
		self:DrawShadow(false)
		local phys = self:GetPhysicsObject()
		if IsValid(phys) then
			phys:SetMass(6)
			phys:SetDamping(0.6, 6)
			phys:Wake()
		end
	end
	return
end
function ENT:Draw() end