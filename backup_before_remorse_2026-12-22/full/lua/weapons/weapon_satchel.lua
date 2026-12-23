if SERVER then AddCSLuaFile() end

SWEP.Base = "weapon_bandage_sh"
SWEP.PrintName = "Satchel"
SWEP.Instructions = "A satchel, It probably contains something."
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
SWEP.WorldModel = "models/mosi/fallout4/props/junk/ammobag.mdl"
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
SWEP.offsetVec = Vector(1, -2, 0)
SWEP.offsetAng = Angle(105, 0, 0)

function SWEP:Initialize()
	self:SetHold(self.HoldType)
end

function SWEP:PrimaryAttack()
	if CLIENT then return end
	
	local owner = self:GetOwner()
	if not IsValid(owner) then return end
	
	-- 20% chance to find ammo
	if math.random(1, 100) <= 20 then
		-- Choose random ammo type
		local ammoTypes = {".22 Long Rifle", "9x19 mm Parabellum"}
		local chosenAmmo = ammoTypes[math.random(1, #ammoTypes)]
		
		-- Random quantity between 1 and 20
		local ammoCount = math.random(1, 20)
		
		-- Give ammo directly to player
		owner:GiveAmmo(ammoCount, chosenAmmo)
		
		-- Notify player
		owner:ChatPrint("You found " .. ammoCount .. " rounds of " .. chosenAmmo .. "!")
	else
		-- No ammo found
		owner:ChatPrint("The satchel is empty.")
	end
	
	-- Remove the satchel after use
	self:Remove()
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