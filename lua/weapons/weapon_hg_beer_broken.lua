if SERVER then AddCSLuaFile() end
-- the neck of a broken weapon_hg_beer_empty.lua
SWEP.Base = "weapon_hg_bottlebroken4"
SWEP.PrintName = "Broken Beer Bottle"
SWEP.Instructions = "The neck is still in one piece, the rest is sharp.\n\nLMB to stab.\nRMB to block."
SWEP.weaponPos = Vector(-0.05, 2.5, 0.5) -- (the neck in the middle of the fist)
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.WorldModel = "models/fractured/drink_beer_broken.mdl"
SWEP.WorldModelExchange = "models/fractured/drink_beer_broken.mdl"
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/drink_beer_broken.png")
	SWEP.IconOverride = "vgui/icons/drink_beer_broken.png"
	SWEP.BounceWeaponIcon = false
end