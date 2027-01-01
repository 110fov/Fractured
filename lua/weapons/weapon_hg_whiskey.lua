if SERVER then AddCSLuaFile() end
-- Whiskey: like the beer (weapon_hg_beer.lua), but a few swallows are already a beer
SWEP.Base = "weapon_hg_beer"
SWEP.Category = "ZCity Medicine"
SWEP.Spawnable = true
SWEP.PrintName = "Whiskey"
SWEP.Instructions = "Hold LMB: open it, then drink. Very strong: half of it and the floor starts to move. The empty bottle is a weapon."
SWEP.WorldModel = "models/fractured/drink_whiskey.mdl"
SWEP.modeNames = { [1] = "whiskey" }
SWEP.Bottle = { strength = 2.8, whole = 13, rad = 1.75, top = 5.42, grip = -1.5, turn = -90, fizz = false, twist = true, -- (left out they would come from the beer)
	cap = { "models/fractured/drink_whiskey_cap.mdl", 0.37, 0.8, "plastic" }, empty = "weapon_hg_whiskey_empty" }
SWEP.offsetVec = Vector(3, -2.3, -1.5)
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/drink_whiskey.png")
	SWEP.IconOverride = "vgui/icons/drink_whiskey.png"
	SWEP.BounceWeaponIcon = false
end