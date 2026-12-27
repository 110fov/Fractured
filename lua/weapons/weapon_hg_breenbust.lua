if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Stone Bust"
SWEP.Instructions = "A heavy stone bust of Dr. Breen. Breaks after five blows.\n\nLMB to attack, hold it for a heavy blow.\nRMB to block.\nRMB + LMB for a second blow, hold them to throw it."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_combine/breenbust.mdl"
SWEP.WorldModelReal = "models/weapons/tfa_nmrih/v_tool_extinguisher.mdl"
SWEP.WorldModelExchange = "models/props_combine/breenbust.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/like/bree2.png")
	SWEP.IconOverride = "melgun/like/bree2.png"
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
SWEP.HoldPos = Vector(-13, 1, 2)
SWEP.basebone = 93
SWEP.weaponPos = Vector(-0.5, 9, 4)
SWEP.weaponAng = Angle(0, 0, -62)
SWEP.modelscale = 0.9
SWEP.setlh = true
SWEP.weight = 4

SWEP.AttackTime = 0.49
SWEP.AnimTime1 = 1.9
SWEP.WaitTime1 = 1.3
SWEP.ViewPunch1 = Angle(2, 3, 0)
SWEP.Attack2Time = 0.25
SWEP.AnimTime2 = 1
SWEP.WaitTime2 = 0.8
SWEP.ViewPunch2 = Angle(0, 0, -3)
SWEP.attack_ang = Angle(0, 0, -15)
SWEP.sprint_ang = Angle(15, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 32
SWEP.DamageSecondary = 10
SWEP.PenetrationPrimary = 4.5
SWEP.PenetrationSecondary = 2.5
SWEP.MaxPenLen = 5
SWEP.PenetrationSizePrimary = 3.5
SWEP.PenetrationSizeSecondary = 1.5
SWEP.PainMultiplier = 2.1
SWEP.BreakBoneMul = 1.8
SWEP.StaminaPrimary = 30
SWEP.StaminaSecondary = 18
SWEP.AttackLen1 = 65
SWEP.AttackLen2 = 30

SWEP.AttackHit = "Concrete.ImpactHard"
SWEP.Attack2Hit = "Concrete.ImpactHard"
SWEP.AttackHitFlesh = "Concrete.ImpactHard"
SWEP.Attack2HitFlesh = "Concrete.ImpactHard"
SWEP.DeploySnd = "physics/concrete/rock_impact_soft1.wav"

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
SWEP.InspectKind = "shake"
SWEP.MeleeMaterial = "stone"
SWEP.MeleeSize = 5
SWEP.ThrowSpeed = 480
SWEP.HitSounds = { "physics/concrete/concrete_block_impact_hard1.wav", "physics/concrete/concrete_block_impact_hard2.wav", "physics/concrete/concrete_block_impact_hard3.wav" }
SWEP.BreakHits = { 5, 5 }
SWEP.BreakSounds = { "physics/concrete/concrete_break2.wav", "physics/concrete/concrete_break3.wav" }
SWEP.Chunks = {
	"models/props_combine/breenbust_chunk01.mdl", "models/props_combine/breenbust_chunk02.mdl", "models/props_combine/breenbust_chunk04.mdl",
	"models/props_combine/breenbust_chunk05.mdl", "models/props_combine/breenbust_chunk07.mdl",
}
