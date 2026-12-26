if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Vintage Chair"
SWEP.Instructions = "An old wooden chair with a cushion. It does not last forever.\n\nLMB to attack, hold it for a heavy blow.\nRMB to block.\nRMB + LMB for a second blow, hold them to throw it."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_interiors/furniture_chair01a.mdl"
SWEP.WorldModelReal = "models/viper/mw/weapons/v_cinderblock.mdl"
SWEP.WorldModelExchange = "models/props_interiors/furniture_chair01a.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/chair2.png")
	SWEP.IconOverride = "melgun/chair2.png"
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
SWEP.weaponPos = Vector(8, -1, 9)
SWEP.weaponAng = Angle(190, -180, 9)
SWEP.modelscale = 1.1
SWEP.setlh = true
SWEP.weight = 2.5

SWEP.AttackTime = 0.45
SWEP.AnimTime1 = 2.15
SWEP.WaitTime1 = 1.3
SWEP.ViewPunch1 = Angle(1, 2, 0)
SWEP.Attack2Time = 0.25
SWEP.AnimTime2 = 2
SWEP.WaitTime2 = 0.8
SWEP.ViewPunch2 = Angle(0, 0, -2)
SWEP.attack_ang = Angle(0, 0, -15)
SWEP.sprint_ang = Angle(15, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 15
SWEP.DamageSecondary = 9
SWEP.PenetrationPrimary = 2.5
SWEP.PenetrationSecondary = 2
SWEP.MaxPenLen = 5
SWEP.PenetrationSizePrimary = 3
SWEP.PenetrationSizeSecondary = 1.25
SWEP.PainMultiplier = 1
SWEP.BreakBoneMul = 0.9
SWEP.StaminaPrimary = 20
SWEP.StaminaSecondary = 12
SWEP.AttackLen1 = 70
SWEP.AttackLen2 = 65

SWEP.AttackHit = "physics/wood/wood_solid_impact_hard1.wav"
SWEP.Attack2Hit = "physics/wood/wood_solid_impact_hard2.wav"
SWEP.AttackHitFlesh = "physics/wood/wood_solid_impact_hard3.wav"
SWEP.Attack2HitFlesh = "physics/wood/wood_solid_impact_hard4.wav"
SWEP.DeploySnd = "physics/metal/metal_grenade_impact_soft1.wav"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.01
SWEP.AttackRads = 60
SWEP.AttackRads2 = 0
SWEP.SwingAng = -30
SWEP.SwingAng2 = 0
SWEP.BlockHoldPos = Vector(-7.5, 1, 10)
SWEP.BlockHoldAng = Angle(18, 15, -20)
SWEP.BlockTier = 2
SWEP.MinSensivity = 0.75

SWEP.HoldToThrow = true
SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.MeleeCharge = { delay = 0.15, wind = 0.9, min = 0.45, slow = 1.1, dmg = 1.8, pen = 1.5, stam = 1.8 }
SWEP.InspectKind = "bulk"
SWEP.MeleeMaterial = "wood"
SWEP.MeleeSize = 4
SWEP.ThrowSpeed = 620
SWEP.HitSounds = { "physics/wood/wood_solid_impact_hard1.wav", "physics/wood/wood_solid_impact_hard2.wav", "physics/wood/wood_solid_impact_hard3.wav" }
SWEP.BreakHits = { 10, 14 }
SWEP.BreakSounds = { "physics/wood/wood_crate_break3.wav", "physics/wood/wood_plank_break2.wav" }
SWEP.Chunks = { "models/gibs/furniture_gibs/furniture_chair01a_gib02.mdl", "models/gibs/furniture_gibs/furniture_chair01a_gib03.mdl", "models/gibs/furniture_gibs/furniture_chair01a_gib05.mdl" }
SWEP.BreakInto = "weapon_hg_chairbroken2"
