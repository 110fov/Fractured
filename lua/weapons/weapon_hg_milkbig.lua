if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Milk Carton"
SWEP.Instructions = "A milk carton. It has seen better days.\n\nLMB to attack.\nRMB to block.\nRMB + LMB to throw."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_junk/garbage_milkcarton001a.mdl"
SWEP.WorldModelReal = "models/weapons/tfa_nmrih/v_me_hatchet.mdl"
SWEP.WorldModelExchange = "models/props_junk/garbage_milkcarton001a.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/milk.png")
	SWEP.IconOverride = "melgun/milk.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "Idle",
	deploy = "Draw",
	attack = "Attack_Quick",
	attack2 = "Attack_Quick",
}

SWEP.HoldType = "melee"
SWEP.HoldPos = Vector(-11, 1, 8)
SWEP.HoldAng = Angle(5, 0, -2)
SWEP.basebone = 94
SWEP.weaponPos = Vector(3.8, -2.8, -8)
SWEP.weaponAng = Angle(0, 50, -5)
SWEP.setlh = false
SWEP.TwoHanded = false
SWEP.weight = 0.5

SWEP.AttackTime = 0.3
SWEP.AnimTime1 = 1.2
SWEP.WaitTime1 = 0.9

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 2
SWEP.PenetrationPrimary = 0.3
SWEP.MaxPenLen = 0.5
SWEP.PenetrationSizePrimary = 0.3
SWEP.PainMultiplier = 0.1
SWEP.BreakBoneMul = 0.2
SWEP.StaminaPrimary = 5
SWEP.AttackLen1 = 45

SWEP.AttackHit = "Plastic_Barrel.ImpactHard"
SWEP.AttackHitFlesh = "Plastic_Box.ImpactSoft"
SWEP.DeploySnd = "Plastic_Box.ImpactSoft"

SWEP.AttackPos = Vector(-2, -5, -10)
SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.01
SWEP.AttackRads = 65
SWEP.AttackRads2 = 0
SWEP.SwingAng = -85
SWEP.SwingAng2 = 0

SWEP.ArmThrow = true
SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.InspectKind = "bottle"
SWEP.MeleeMaterial = "wood"
SWEP.MeleeSize = 1
SWEP.ThrowSpeed = 900
