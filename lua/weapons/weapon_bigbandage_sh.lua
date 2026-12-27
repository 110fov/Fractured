if SERVER then AddCSLuaFile() end

SWEP.Base = "weapon_bandage_sh"
SWEP.PrintName = "Big bandage"
SWEP.Instructions = "A wad of gauze bandage, can help stop light bleeding. Since the bandage is not in its packaging, there is little chance that it is sterilized. RMB to use on someone else."
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.modeValuesdef = {
	[1] = {150, true},
}

SWEP.ModelScale = 1
SWEP.WorldModel = "models/fractured/bandage_big.mdl"
SWEP.offsetVec = Vector(3.8, -2.7, 0)
SWEP.offsetAng = Angle(0, 0, 0)
SWEP.Category = "ZCity Medicine"

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/wep_jack_hmcd_bandage")
	SWEP.IconOverride = "vgui/wep_jack_hmcd_bandage.png"
	SWEP.BounceWeaponIcon = false
end

function SWEP:OwnerChanged()
	local owner = self:GetOwner()
	if IsValid(owner) and owner:IsNPC() then
		self:NPCHeal(owner, 0.25, "weapons/nmrih/items/bandage/bandage_apply_01.wav")
	end
end

function SWEP:Initialize()
	self.UseMinigame = true
	self:SetHold(self.HoldType)

	self.ModelScale = 1
	self.modeValues = {
		[1] = 150,
	}
end

local math = math
local hg_healanims = ConVarExists("hg_healanims") and GetConVar("hg_healanims") or CreateConVar("hg_healanims", 1, FCVAR_REPLICATED + FCVAR_ARCHIVE, "Toggle heal/food animations", 0, 1)
function SWEP:Think()
	if not self:GetOwner():KeyDown(IN_ATTACK) and hg_healanims:GetBool() then
		self:SetHolding(math.max(self:GetHolding() - 12, 0))
	end

	self:SetHold(self.HoldType)
	self.ModelScale = math.Clamp((self.modeValues[1] / (self.modeValuesdef[1][1] * 0.8)), 0.55, 1)
end

SWEP.isFirstDeploy = true
function SWEP:Deploy()
	if SERVER or CLIENT and self:IsLocal() then
		self:EmitSound(self.DeploySnd,50,math.random(90,110))
	end

	if self.DeployAdd then self:DeployAdd() end

	if self.isFirstDeploy then
		local owner = self:GetOwner()
		if IsValid(owner) and hg.occs and hg.occs.Active(owner, "doctor") then
			self.modeValuesdef = {
				[1] = {150, true},
			}
			self.modeValues = {
				[1] = 150,
			}
		end
		self.isFirstDeploy = false
	end

	return true
end

if SERVER then
	function SWEP:Heal(ent, mode, bone)
		if ent:IsNPC() then
			self:NPCHeal(ent, 0.25, "weapons/nmrih/items/bandage/bandage_apply_01.wav")
		end
	
		local org = ent.organism
		if not org then return end

		local owner = self:GetOwner()
		if ent == hg.GetCurrentCharacter(owner) and hg_healanims:GetBool() then
			self:SetHolding(math.min(self:GetHolding() + 10, 100))

			if self:GetHolding() < 100 then return end
		end
	
		local done = self:Bandage(ent, bone)
		if self.modeValues[1] <= 0 and self.ShouldDeleteOnFullUse then
			self:GetOwner():SelectWeapon("weapon_hands_sh")
			self:Remove()
		end
		
		return done
	end
end