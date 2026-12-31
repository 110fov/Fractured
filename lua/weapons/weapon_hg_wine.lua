if SERVER then AddCSLuaFile() end
-- A bottle of wine: like the beer (weapon_hg_beer.lua), with a cork, and it goes further
SWEP.Base = "weapon_hg_beer"
SWEP.Category = "ZCity Medicine"
SWEP.Spawnable = true
SWEP.PrintName = "Wine"
SWEP.Instructions = "Hold LMB: pull the cork, then drink. Stronger than beer: a whole bottle and you are properly drunk. The empty bottle is a weapon."
SWEP.WorldModel = "models/props_junk/garbage_glassbottle003a.mdl"
SWEP.modeNames = { [1] = "wine" }
SWEP.Bottle = { strength = 1.7, whole = 11, rad = 2.2, top = 8.3, grip = -1.8, turn = 0, fizz = false, twist = false, -- (left out they would come from the beer)
	cap = { 0.75, 0.9, Color(186, 146, 100) }, empty = "weapon_hg_bottle5" }
SWEP.offsetVec = Vector(3, -2.7, -1.8)
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/ico_botle.png")
	SWEP.IconOverride = "vgui/icons/ico_botle.png"
	SWEP.BounceWeaponIcon = false
end