if SERVER then AddCSLuaFile() end
-- the neck of a broken weapon_hg_whiskey_empty.lua
SWEP.Base = "weapon_hg_bottlebroken4"
SWEP.PrintName = "Broken Whiskey Bottle"
SWEP.Instructions = "The neck is still in one piece, the rest is sharp.\n\nLMB to stab.\nRMB to block."
SWEP.weaponPos = Vector(-0.2, 3.1, 0.6) -- (the neck in the middle of the fist)
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.WorldModel = "models/fractured/drink_whiskey_broken.mdl"
SWEP.WorldModelExchange = "models/fractured/drink_whiskey_broken.mdl"
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/drink_whiskey_broken.png")
	SWEP.IconOverride = "vgui/icons/drink_whiskey_broken.png"
	SWEP.BounceWeaponIcon = false
end