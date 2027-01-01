if SERVER then AddCSLuaFile() end
-- A bottle of wine: like the beer (weapon_hg_beer.lua), with a cork, and it goes further
SWEP.Base = "weapon_hg_beer"
SWEP.Category = "ZCity Medicine"
SWEP.Spawnable = true
SWEP.PrintName = "Wine"
SWEP.Instructions = "Hold LMB: pull the cork, then drink. Stronger than beer: a whole bottle and you are properly drunk. The empty bottle is a weapon."
SWEP.WorldModel = "models/fractured/drink_wine.mdl"
SWEP.modeNames = { [1] = "wine" }
SWEP.Bottle = { strength = 1.7, whole = 11, rad = 1.7, top = 6.86, grip = -1.6, turn = -60, fizz = false, twist = false, -- (left out they would come from the beer)
	cap = { "models/fractured/drink_wine_cork.mdl", 0.1, 0.84, "cork" }, empty = "weapon_hg_wine_empty" }
SWEP.offsetVec = Vector(3, -2.3, -1.6)
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/drink_wine.png")
	SWEP.IconOverride = "vgui/icons/drink_wine.png"
	SWEP.BounceWeaponIcon = false
end