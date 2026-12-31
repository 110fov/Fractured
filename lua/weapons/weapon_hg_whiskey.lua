if SERVER then AddCSLuaFile() end
-- Whiskey in a paper bag: like the beer (weapon_hg_beer.lua), but a few swallows are already a beer
SWEP.Base = "weapon_hg_beer"
SWEP.Category = "ZCity Medicine"
SWEP.Spawnable = true
SWEP.PrintName = "Whiskey"
SWEP.Instructions = "Hold LMB: open it, then drink. In a paper bag, so nobody knows. Very strong: half of it and the floor starts to move. The empty bottle is a weapon."
SWEP.WorldModel = "models/props_junk/garbage_glassbottle002a.mdl"
SWEP.modeNames = { [1] = "whiskey" }
SWEP.Bottle = { strength = 2.8, whole = 13, rad = 2.75, top = 8.5, grip = -1.6, turn = 0, fizz = false, twist = true, -- (left out they would come from the beer)
	cap = { 1.25, 0.5, Color(150, 140, 118) }, empty = "weapon_hg_bottle4" }
SWEP.offsetVec = Vector(3, -3.2, -1.6)
if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/bottle4.png")
	SWEP.IconOverride = "melgun/bottle4.png"
	SWEP.BounceWeaponIcon = false
end