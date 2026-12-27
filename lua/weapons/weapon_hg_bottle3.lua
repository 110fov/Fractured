if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Beer Bottle"
SWEP.Instructions = "A dirty beer bottle. Will break if hit too hard.\n\nLMB to attack.\nRMB to block.\nRMB + LMB to throw."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_junk/garbage_glassbottle001a.mdl"
SWEP.WorldModelReal = "models/weapons/tfa_nmrih/v_me_hatchet.mdl"
SWEP.WorldModelExchange = "models/props_junk/garbage_glassbottle001a.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/bottle3.png")
	SWEP.IconOverride = "melgun/bottle3.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "Idle",
	deploy = "Draw",
	attack = "Attack_Quick",
	attack2 = "Attack_Quick",
}

SWEP.HoldType = "melee"
SWEP.HoldPos = Vector(-11, 1, 5)
SWEP.HoldAng = Angle(5, 0, -2)
SWEP.basebone = 94
SWEP.weaponPos = Vector(-0.2, -0.5, 1.8)
SWEP.weaponAng = Angle(180, 0, -5)
SWEP.setlh = false
SWEP.TwoHanded = false
SWEP.weight = 0.8

SWEP.AttackTime = 0.3
SWEP.AnimTime1 = 1.2
SWEP.WaitTime1 = 0.9

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 15
SWEP.PenetrationPrimary = 1.3
SWEP.MaxPenLen = 1.5
SWEP.PenetrationSizePrimary = 0.8
SWEP.PainMultiplier = 0.45
SWEP.BreakBoneMul = 0.2
SWEP.StaminaPrimary = 8
SWEP.AttackLen1 = 45

SWEP.AttackHit = "GlassBottle.ImpactHard"
SWEP.AttackHitFlesh = "Flesh.ImpactHard"
SWEP.DeploySnd = "GlassBottle.ImpactSoft"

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
SWEP.MeleeMaterial = "glass"
SWEP.MeleeSize = 1
SWEP.ThrowSpeed = 1100
SWEP.Chunks = { "models/props_junk/garbage_glassbottle001a_chunk02.mdl", "models/props_junk/garbage_glassbottle001a_chunk03.mdl", "models/props_junk/garbage_glassbottle001a_chunk04.mdl" }
SWEP.BreakInto = "weapon_hg_bottlebroken3"

-- half of the blows break it: the neck stays in the hand
function SWEP:OnPropHit(ent, trace)
	if math.random() < 0.5 then self:BreakProp(trace) end
	return true
end

function SWEP:OnBreak(trace)
	sound.Play("physics/glass/glass_pottery_break" .. math.random(1, 4) .. ".wav", trace.HitPos, 75, math.random(95, 105))
	local fx = EffectData()
	fx:SetOrigin(trace.HitPos)
	fx:SetNormal(trace.HitNormal)
	fx:SetScale(0.6)
	util.Effect("GlassImpact", fx, true, true)
end
