if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Metal Bucket"
SWEP.Instructions = "A metal bucket. Rings nicely.\n\nLMB to attack, hold it for a heavy blow.\nRMB to block.\nRMB + LMB for a second blow, hold them to throw it."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_junk/MetalBucket01a.mdl"
SWEP.WorldModelReal = "models/weapons/tfa_nmrih/tool_extinguisher/v_tool_extinguisherwile.mdl"
SWEP.WorldModelExchange = "models/props_junk/MetalBucket01a.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/bucket.png")
	SWEP.IconOverride = "melgun/bucket.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "Idle",
	deploy = "Draw",
	attack = "Attack_Quick",
	attack2 = "Attack_Quick",
	holster = "Draw",
}

SWEP.HoldType = "camera"
SWEP.HoldPos = Vector(-10, 1, 2)
SWEP.basebone = 93
SWEP.weaponPos = Vector(-0.5, 0, -0.6)
SWEP.weaponAng = Angle(0, 0, -75)
SWEP.modelscale = 0.9
SWEP.setlh = true
SWEP.weight = 1.5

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
SWEP.InspectKind = "pot"
SWEP.MeleeMaterial = "metal"
SWEP.MeleeSize = 3
SWEP.ThrowSpeed = 780
