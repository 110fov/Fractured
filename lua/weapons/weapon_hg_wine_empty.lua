if SERVER then AddCSLuaFile() end
-- what is left of weapon_hg_wine.lua when it has been drunk
SWEP.Base = "weapon_hg_bottle5"
SWEP.PrintName = "Empty Wine Bottle"
SWEP.Instructions = "Nothing left in it. Will break if hit too hard.\n\nLMB to attack.\nRMB to block.\nRMB + LMB to throw."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.WorldModel = "models/fractured/drink_wine_empty.mdl"
SWEP.WorldModelExchange = "models/fractured/drink_wine_empty.mdl"
SWEP.weaponPos = Vector(-0.24, -1.1, -0.5)
SWEP.Chunks = {}
SWEP.BreakInto = "weapon_hg_wine_broken"
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/drink_wine_empty.png")
	SWEP.IconOverride = "vgui/icons/drink_wine_empty.png"
	SWEP.BounceWeaponIcon = false
end