if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_melee"
SWEP.PrintName = "Scissors"
SWEP.Instructions = "A pair of sharp scissors. They go in better than they look, and with them on you a tourniquet is cut off cleanly instead of being torn off by hand.\n\nLMB to stab.\nRMB to block."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/fractured/scissors.mdl"
SWEP.WorldModelReal = "models/zac/c_kitchenknife.mdl"
SWEP.WorldModelExchange = "models/fractured/scissors.mdl"

SWEP.basebone = 39
SWEP.weaponPos = Vector(0, 0, 0)
SWEP.weaponAng = Angle(0, 90, 180)
SWEP.modelscale = 1.12
SWEP.modelscale2 = 1.12

SWEP.BreakBoneMul = 0.25

SWEP.AnimList = {
	["idle"] = "idle",
	["deploy"] = "draw",
	["attack"] = "attack_stab",
	["attack2"] = "attack",
}

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/fractured/scissors.png")
	SWEP.IconOverride = "vgui/fractured/scissors.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.setlh = false
SWEP.setrh = true
SWEP.HoldType = "melee"

SWEP.DeploySnd = "fractured/med/snip.wav"
SWEP.AttackHit = "weapons/knife/knife_hitwall1.wav"
SWEP.Attack2Hit = "snd_jack_hmcd_knifehit.wav"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.DamageType = DMG_SLASH
SWEP.DamagePrimary = 13

SWEP.PenetrationPrimary = 4
SWEP.PenetrationSecondary = 3
SWEP.BleedMultiplier = 1.25
SWEP.MaxPenLen = 3
SWEP.PainMultiplier = 0.9
SWEP.PenetrationSizePrimary = 1.5
SWEP.PenetrationSizeSecondary = 1

SWEP.StaminaPrimary = 9
SWEP.StaminaSecondary = 10

SWEP.AttackLen1 = 38
SWEP.AttackLen2 = 34

function SWEP:CanPrimaryAttack() return true end
function SWEP:CanSecondaryAttack() return false end

SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.1

SWEP.AttackRads = 80
SWEP.AttackRads2 = 55
SWEP.SwingAng = -90
SWEP.SwingAng2 = 0
SWEP.MultiDmg1 = false
SWEP.MultiDmg2 = true

SWEP.MeleeSize = 1
SWEP.BlockHoldPos = Vector(-9.5, 15, -0.95)
SWEP.BlockHoldAng = Angle(-5, 0, -45)
SWEP.BlockSound = "physics/metal/metal_solid_impact_bullet3.wav"