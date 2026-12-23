if SERVER then AddCSLuaFile() end

SWEP.Base = "weapon_bandage_sh"
SWEP.PrintName = "Scrap Metal"
SWEP.Instructions = "A piece of rusty scrap metal. Useless on its own but might be useful for crafting."
SWEP.Category = "ZCity Junk"
SWEP.Spawnable = true
SWEP.AdminOnly = false

-- Basic weapon properties
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Wait = 1
SWEP.Primary.Next = 0
SWEP.Primary.Ammo = "none"

SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = "none"

SWEP.HoldType = "slam"
SWEP.ViewModel = ""
SWEP.WorldModel = "models/props_junk/garbage_metalcan002a.mdl"
SWEP.DeploySnd = ""

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/junk.png") 
	SWEP.IconOverride = "vgui/junk.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.ScrappersSlot = "Junk"

SWEP.Weight = 2
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.Slot = 4
SWEP.SlotPos = 1

SWEP.WorkWithFake = false
SWEP.offsetVec = Vector(2, -2, 0)
SWEP.offsetAng = Angle(-45, 0, 0)

function SWEP:Initialize()
	self:SetHold(self.HoldType)
end

function SWEP:PrimaryAttack()
end

function SWEP:SecondaryAttack()
end

function SWEP:Think()
	self:SetHold(self.HoldType)
end

function SWEP:Heal(ent, mode, bone)
	return false
end

function SWEP:Bandage(ent, bone)
	return false
end