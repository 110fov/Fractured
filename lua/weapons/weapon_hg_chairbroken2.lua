if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Broken Vintage Chair"
SWEP.Instructions = "What is left of an old chair.\n\nLMB to attack, hold it for a heavy blow.\nRMB to block.\nRMB + LMB for a second blow, hold them to throw it."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/gibs/furniture_gibs/furniture_chair01a_gib01.mdl"
SWEP.WorldModelReal = "models/viper/mw/weapons/v_cinderblock.mdl"
SWEP.WorldModelExchange = "models/gibs/furniture_gibs/furniture_chair01a_gib01.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/chairb2.png")
	SWEP.IconOverride = "melgun/chairb2.png"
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
SWEP.weaponPos = Vector(5, -1, 1)
SWEP.weaponAng = Angle(190, -210, 15)
SWEP.modelscale = 1.1
SWEP.setlh = true
SWEP.weight = 0

SWEP.AttackTime = 0.4
SWEP.AnimTime1 = 2.15
SWEP.WaitTime1 = 1.1
SWEP.ViewPunch1 = Angle(1, 2, 0)
SWEP.Attack2Time = 0.25
SWEP.AnimTime2 = 2
SWEP.WaitTime2 = 0.7
SWEP.ViewPunch2 = Angle(0, 0, -2)
SWEP.attack_ang = Angle(0, 0, -15)
SWEP.sprint_ang = Angle(15, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 9
SWEP.DamageSecondary = 6
SWEP.PenetrationPrimary = 2
SWEP.PenetrationSecondary = 1.5
SWEP.MaxPenLen = 4
SWEP.PenetrationSizePrimary = 2
SWEP.PenetrationSizeSecondary = 1
SWEP.PainMultiplier = 1.1
SWEP.BreakBoneMul = 0.8
SWEP.StaminaPrimary = 13
SWEP.StaminaSecondary = 5
SWEP.AttackLen1 = 60
SWEP.AttackLen2 = 55

SWEP.AttackHit = "physics/wood/wood_solid_impact_hard1.wav"
SWEP.Attack2Hit = "physics/wood/wood_solid_impact_hard2.wav"
SWEP.AttackHitFlesh = "physics/wood/wood_solid_impact_hard3.wav"
SWEP.Attack2HitFlesh = "physics/wood/wood_solid_impact_hard4.wav"
SWEP.DeploySnd = "physics/wood/wood_plank_impact_soft1.wav"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.01
SWEP.AttackRads = 55
SWEP.AttackRads2 = 0
SWEP.SwingAng = -30
SWEP.SwingAng2 = 0
SWEP.BlockHoldPos = Vector(-7.5, 1, 10)
SWEP.BlockHoldAng = Angle(18, 15, -20)
SWEP.BlockTier = 0
SWEP.MinSensivity = 0.8

SWEP.HoldToThrow = true
SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.MeleeCharge = { delay = 0.15, wind = 0.9, min = 0.45, slow = 1.1, dmg = 1.8, pen = 1.5, stam = 1.8 }
SWEP.InspectKind = "bulk"
SWEP.MeleeMaterial = "wood"
SWEP.MeleeSize = 3
SWEP.ThrowSpeed = 750
SWEP.HitSounds = { "physics/wood/wood_solid_impact_hard1.wav", "physics/wood/wood_solid_impact_hard2.wav", "physics/wood/wood_solid_impact_hard3.wav" }
