if SERVER then AddCSLuaFile() end
-- the neck of a broken weapon_hg_wine_empty.lua
SWEP.Base = "weapon_hg_bottlebroken4"
SWEP.PrintName = "Broken Wine Bottle"
SWEP.Instructions = "The neck is still in one piece, the rest is sharp.\n\nLMB to stab.\nRMB to block."
SWEP.weaponPos = Vector(-0.4, 3.75, 0.7) -- (the neck in the middle of the fist)
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.WorldModel = "models/fractured/drink_wine_broken.mdl"
SWEP.WorldModelExchange = "models/fractured/drink_wine_broken.mdl"
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/drink_wine_broken.png")
	SWEP.IconOverride = "vgui/icons/drink_wine_broken.png"
	SWEP.BounceWeaponIcon = false
end