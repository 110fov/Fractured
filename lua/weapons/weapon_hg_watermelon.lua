if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Watermelon"
SWEP.Instructions = "A watermelon. Good for one or two blows.\n\nLMB to attack, hold it for a heavy blow.\nRMB to block.\nRMB + LMB for a second blow, hold them to throw it."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_junk/watermelon01.mdl"
SWEP.WorldModelReal = "models/viper/mw/weapons/v_cinderblock.mdl"
SWEP.WorldModelExchange = "models/props_junk/watermelon01.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/watermelon.png")
	SWEP.IconOverride = "melgun/watermelon.png"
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
SWEP.weaponPos = Vector(1, 0, 0.5)
SWEP.weaponAng = Angle(0, 0, 1)
SWEP.modelscale = 1
SWEP.setlh = true
SWEP.weight = 2

SWEP.AttackTime = 0.35
SWEP.AnimTime1 = 2.15
SWEP.WaitTime1 = 1.3
SWEP.ViewPunch1 = Angle(1, 2, 0)
SWEP.Attack2Time = 0.23
SWEP.AnimTime2 = 1.5
SWEP.WaitTime2 = 0.8
SWEP.ViewPunch2 = Angle(0, 0, -2)
SWEP.attack_ang = Angle(0, 0, -15)
SWEP.sprint_ang = Angle(15, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 9
SWEP.DamageSecondary = 8
SWEP.PenetrationPrimary = 2.5
SWEP.PenetrationSecondary = 2
SWEP.MaxPenLen = 5
SWEP.PenetrationSizePrimary = 3
SWEP.PenetrationSizeSecondary = 1.25
SWEP.PainMultiplier = 1
SWEP.BreakBoneMul = 0
SWEP.StaminaPrimary = 15
SWEP.StaminaSecondary = 15
SWEP.AttackLen1 = 50
SWEP.AttackLen2 = 45

SWEP.AttackHit = "physics/flesh/flesh_squishy_impact_hard1.wav"
SWEP.Attack2Hit = "physics/flesh/flesh_squishy_impact_hard2.wav"
SWEP.AttackHitFlesh = "physics/flesh/flesh_squishy_impact_hard3.wav"
SWEP.Attack2HitFlesh = "physics/flesh/flesh_squishy_impact_hard4.wav"
SWEP.DeploySnd = "physics/flesh/flesh_squishy_impact_hard1.wav"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.01
SWEP.AttackRads = 60
SWEP.AttackRads2 = 0
SWEP.SwingAng = -30
SWEP.SwingAng2 = 0
SWEP.BlockHoldPos = Vector(-7.5, 1, 10)
SWEP.BlockHoldAng = Angle(18, 15, -20)
SWEP.BlockTier = 0
SWEP.MinSensivity = 0.75

SWEP.HoldToThrow = true
SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.InspectKind = "bulk"
SWEP.MeleeMaterial = "wood"
SWEP.MeleeSize = 2
SWEP.ThrowSpeed = 820
SWEP.MeleeCharge = { delay = 0.15, wind = 0.8, min = 0.45, slow = 1.1, dmg = 1.6, pen = 1.3, stam = 1.6 }
SWEP.HitSounds = { "physics/flesh/flesh_squishy_impact_hard1.wav", "physics/flesh/flesh_squishy_impact_hard2.wav", "physics/flesh/flesh_squishy_impact_hard3.wav", "physics/flesh/flesh_squishy_impact_hard4.wav" }
SWEP.BreakHits = { 1, 2 }
SWEP.BreakSounds = { "physics/flesh/flesh_bloody_break.wav" }
SWEP.Chunks = {
	"models/props_junk/watermelon01_chunk01a.mdl", "models/props_junk/watermelon01_chunk01b.mdl", "models/props_junk/watermelon01_chunk01c.mdl",
	"models/props_junk/watermelon01_chunk02a.mdl", "models/props_junk/watermelon01_chunk02b.mdl", "models/props_junk/watermelon01_chunk02c.mdl",
}

function SWEP:OnBreak(trace)
	-- the juice on what stands round it
	for i = 1, 8 do
		local way = (trace.HitNormal * 0.4 + VectorRand()):GetNormalized()
		local tr = util.QuickTrace(trace.HitPos + trace.HitNormal * 4, way * 90, self:GetOwner())
		if tr.Hit then util.Decal("Blood", tr.HitPos + tr.HitNormal, tr.HitPos - tr.HitNormal * 3, self:GetOwner()) end
	end
	local fx = EffectData()
	fx:SetOrigin(trace.HitPos)
	fx:SetNormal(trace.HitNormal)
	util.Effect("BloodImpact", fx, true, true)
end
