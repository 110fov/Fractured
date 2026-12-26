if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_bandage_sh"
SWEP.PrintName = "Tourniquet"
SWEP.Instructions = "A rubber band for arteries. It is wound tight round the limb above the wound and the rest is torn off, or cut off cleanly if you have scissors on you. The limb is of little use afterwards.\nLMB: on yourself. RMB: on somebody else."
SWEP.Category = "ZCity Medicine"
SWEP.Spawnable = true
SWEP.Primary.Wait = 1
SWEP.Primary.Next = 0
SWEP.HoldType = "slam"
SWEP.ViewModel = ""
SWEP.WorldModel = "models/fractured/tourniquet_roll.mdl"
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/fractured/icon_tourniquet.png", "smooth mips")
	SWEP.IconOverride = "vgui/fractured/icon_tourniquet.png"
	SWEP.BounceWeaponIcon = false
	SWEP.WepSelectIcon2 = SWEP.WepSelectIcon

	function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
		surface.SetDrawColor(255, 255, 255, alpha)
		surface.SetMaterial(self.WepSelectIcon2)
		surface.DrawTexturedRect(x, y + 10, wide, wide / 2)
		self:PrintWeaponInfo(x + wide + 20, y + tall * 0.95, alpha)
	end
end

SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.Slot = 3
SWEP.SlotPos = 1
SWEP.WorkWithFake = true
SWEP.offsetVec = Vector(3.6, -2.2, 0)
SWEP.offsetAng = Angle(0, 0, 0)
SWEP.ModelScale = 1.1
SWEP.modeNames = {
	[1] = "tourniquet"
}

-- wound on by hand and snipped off (homigrad/sh_dress.lua)
SWEP.UseMinigame = true
SWEP.IsTourniquet = true

function SWEP:InitializeAdd()
	self:SetHold(self.HoldType)

	self.modeValues = {
		[1] = 1,
	}
end

SWEP.showstats = false

SWEP.modeValuesdef = {
	[1] = 1,
}

function SWEP:Think()
	self:SetHold(self.HoldType)
end

function SWEP:Animation()
	local owner = self:GetOwner()
	if owner.hgDress or owner.zmanipstart ~= nil and not owner.organism.larmamputated then return end
	local aimvec = owner:GetAimVector()
	self:BoneSet("r_upperarm", vector_origin, Angle(30, -30 + 20 * aimvec[3], 5))
	self:BoneSet("r_forearm", vector_origin, Angle(0, 0, 35))
end

function SWEP:OwnerChanged()
	local owner = self:GetOwner()
	if IsValid(owner) and owner:IsNPC() then
		self:NPCHeal(owner, 0.25)
	end
end

-- (only for whatever calls it directly; the hands go through hg.Dress)
function SWEP:Heal(ent, mode)
	if ent:IsNPC() then
		self:NPCHeal(ent, 0.25)
	end

	local org = ent.organism
	if not org then return end
	if self:Tourniquet(ent) then
		self.modeValues[1] = 0
		local owner = self:GetOwner()
		if IsValid(owner) then owner:SelectWeapon("weapon_hands_sh") end
		self:Remove()
	end
end