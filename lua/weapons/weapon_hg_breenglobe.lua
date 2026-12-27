if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Globe"
SWEP.Instructions = "A globe from somebody's desk. The whole world in your hands.\n\nLMB to attack, hold it for a heavy blow.\nRMB to block.\nRMB + LMB for a second blow, hold them to throw it."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_combine/breenglobe.mdl"
SWEP.WorldModelReal = "models/viper/mw/weapons/v_cinderblock.mdl"
SWEP.WorldModelExchange = "models/props_combine/breenglobe.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/globe.png")
	SWEP.IconOverride = "melgun/globe.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "idle",
	deploy = "draw",
	attack = "melee_miss_01",
	attack2 = "melee_miss_02",
	holster = "holster",
}

SWEP.HoldType = "camera"
SWEP.HoldPos = Vector(-5, 1, 0)
SWEP.basebone = 115
SWEP.weaponPos = Vector(2, 1, 2)
SWEP.weaponAng = Angle(40, 76, 9)
SWEP.modelscale = 1
SWEP.setlh = true
SWEP.weight = 1.8

SWEP.AttackTime = 0.5
SWEP.AnimTime1 = 2.6
SWEP.WaitTime1 = 1.3
SWEP.ViewPunch1 = Angle(1, 2, 0)
SWEP.Attack2Time = 0.25
SWEP.AnimTime2 = 2
SWEP.WaitTime2 = 0.8
SWEP.ViewPunch2 = Angle(0, 0, -2)
SWEP.attack_ang = Angle(0, 0, -15)
SWEP.sprint_ang = Angle(15, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 16
SWEP.DamageSecondary = 6
SWEP.PenetrationPrimary = 1.5
SWEP.PenetrationSecondary = 1
SWEP.MaxPenLen = 3
SWEP.PenetrationSizePrimary = 2
SWEP.PenetrationSizeSecondary = 1
SWEP.PainMultiplier = 0.85
SWEP.BreakBoneMul = 0.5
SWEP.StaminaPrimary = 17
SWEP.StaminaSecondary = 8
SWEP.AttackLen1 = 60
SWEP.AttackLen2 = 55

SWEP.AttackHit = "physics/plastic/plastic_box_impact_hard1.wav"
SWEP.Attack2Hit = "physics/plastic/plastic_barrel_impact_hard1.wav"
SWEP.AttackHitFlesh = "physics/plastic/plastic_box_impact_bullet1.wav"
SWEP.Attack2HitFlesh = "physics/plastic/plastic_box_impact_soft2.wav"
SWEP.DeploySnd = "physics/plastic/plastic_box_impact_soft1.wav"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.01
SWEP.AttackRads = 60
SWEP.AttackRads2 = 0
SWEP.SwingAng = -30
SWEP.SwingAng2 = 0
SWEP.BlockHoldPos = Vector(-7.5, 1, 10)
SWEP.BlockHoldAng = Angle(18, 15, -20)
SWEP.BlockTier = 1
SWEP.MinSensivity = 0.75

SWEP.HoldToThrow = true
SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.MeleeCharge = { delay = 0.15, wind = 0.9, min = 0.45, slow = 1.1, dmg = 1.8, pen = 1.5, stam = 1.8 }
SWEP.InspectKind = "bulk"
SWEP.MeleeMaterial = "wood"
SWEP.MeleeSize = 3
SWEP.ThrowSpeed = 720
