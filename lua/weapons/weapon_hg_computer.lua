if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Old Monitor"
SWEP.Instructions = "A heavy monitor from the last century.\n\nLMB to attack, hold it for a heavy blow.\nRMB to block.\nRMB + LMB for a second blow, hold them to throw it."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_lab/monitor01a.mdl"
SWEP.WorldModelReal = "models/viper/mw/weapons/v_cinderblock.mdl"
SWEP.WorldModelExchange = "models/props_lab/monitor01a.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/pcmon.png")
	SWEP.IconOverride = "melgun/pcmon.png"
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
SWEP.HoldPos = Vector(-5, 1, 2)
SWEP.basebone = 93
SWEP.weaponPos = Vector(10, 5, -0.6)
SWEP.weaponAng = Angle(-50, 20, -75)
SWEP.modelscale = 0.9
SWEP.setlh = true
SWEP.weight = 3

SWEP.AttackTime = 0.49
SWEP.AnimTime1 = 1.9
SWEP.WaitTime1 = 1.3
SWEP.ViewPunch1 = Angle(1, 2, 0)
SWEP.Attack2Time = 0.25
SWEP.AnimTime2 = 1
SWEP.WaitTime2 = 0.8
SWEP.ViewPunch2 = Angle(0, 0, -2)
SWEP.attack_ang = Angle(0, 0, -15)
SWEP.sprint_ang = Angle(15, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 19
SWEP.DamageSecondary = 13
SWEP.PenetrationPrimary = 4
SWEP.PenetrationSecondary = 2
SWEP.MaxPenLen = 5
SWEP.PenetrationSizePrimary = 3
SWEP.PenetrationSizeSecondary = 1.25
SWEP.PainMultiplier = 1.6
SWEP.BreakBoneMul = 1.1
SWEP.StaminaPrimary = 21
SWEP.StaminaSecondary = 15
SWEP.AttackLen1 = 65
SWEP.AttackLen2 = 30

SWEP.AttackHit = "Canister.ImpactHard"
SWEP.Attack2Hit = "Canister.ImpactHard"
SWEP.AttackHitFlesh = "Flesh.ImpactHard"
SWEP.Attack2HitFlesh = "Flesh.ImpactHard"
SWEP.DeploySnd = "physics/metal/metal_grenade_impact_soft1.wav"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.01
SWEP.AttackRads = 60
SWEP.AttackRads2 = 0
SWEP.SwingAng = -30
SWEP.SwingAng2 = 0
SWEP.BlockHoldPos = Vector(-15, 1, 7)
SWEP.BlockHoldAng = Angle(18, 15, -20)
SWEP.BlockTier = 2
SWEP.MinSensivity = 0.75

SWEP.HoldToThrow = true
SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.MeleeCharge = { delay = 0.15, wind = 0.9, min = 0.45, slow = 1.1, dmg = 1.8, pen = 1.5, stam = 1.8 }
SWEP.InspectKind = "bulk"
SWEP.MeleeMaterial = "metal"
SWEP.MeleeSize = 4
SWEP.ThrowSpeed = 540
