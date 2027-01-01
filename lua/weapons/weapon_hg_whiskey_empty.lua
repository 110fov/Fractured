if SERVER then AddCSLuaFile() end
-- what is left of weapon_hg_whiskey.lua when it has been drunk
SWEP.Base = "weapon_hg_bottle4"
SWEP.PrintName = "Empty Whiskey Bottle"
SWEP.Instructions = "Nothing left in it. Will break if hit too hard.\n\nLMB to attack.\nRMB to block.\nRMB + LMB to throw."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.WorldModel = "models/fractured/drink_whiskey_empty.mdl"
SWEP.WorldModelExchange = "models/fractured/drink_whiskey_empty.mdl"
SWEP.weaponPos = Vector(-0.24, -1.05, -1.3)
SWEP.Chunks = {}
SWEP.BreakInto = "weapon_hg_whiskey_broken"
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/drink_whiskey_empty.png")
	SWEP.IconOverride = "vgui/icons/drink_whiskey_empty.png"
	SWEP.BounceWeaponIcon = false
end