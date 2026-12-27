if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_melee"
SWEP.PrintName = "Hooked Wrench"
SWEP.Instructions = "A modified pipe wrench with two sharp sickles on its head. It used to fix broken pipes, now it breaks people.\n\nLMB to attack.\nRMB to block.\nRMB + LMB to throw."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/mosi/fallout4/props/weapons/melee/pipewrench.mdl"
SWEP.WorldModelReal = "models/weapons/tfa_nmrih/v_me_wrench.mdl"
SWEP.WorldModelExchange = "models/mosi/fallout4/props/weapons/melee/pipewrench.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/hook.png")
	SWEP.IconOverride = "melgun/hook.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "Idle",
	deploy = "Draw",
	attack = "Attack_Quick",
	attack2 = "Shove",
}

SWEP.HoldType = "melee"
SWEP.HoldPos = Vector(-15, 0, 0)
SWEP.HoldAng = Angle(8, 6, -12)
SWEP.basebone = 94
SWEP.weaponPos = Vector(0, 0, -8)
SWEP.weaponAng = Angle(0, 0, 0)
SWEP.setlh = false
SWEP.TwoHanded = false
SWEP.weight = 2
SWEP.FracCarry = true

SWEP.AttackTime = 0.6
SWEP.AnimTime1 = 1.6
SWEP.WaitTime1 = 1
SWEP.ViewPunch1 = Angle(0, -5, 3)
SWEP.Attack2Time = 0.3
SWEP.AnimTime2 = 1
SWEP.WaitTime2 = 0.8
SWEP.ViewPunch2 = Angle(0, 0, -4)
SWEP.sprint_ang = Angle(15, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 23
SWEP.DamageSecondary = 13
SWEP.PenetrationPrimary = 3
SWEP.PenetrationSecondary = 3
SWEP.MaxPenLen = 3
SWEP.PenetrationSizePrimary = 2
SWEP.PenetrationSizeSecondary = 2
SWEP.PainMultiplier = 1.3
SWEP.BreakBoneMul = 0.7
SWEP.StaminaPrimary = 30
SWEP.StaminaSecondary = 8
SWEP.AttackLen1 = 60
SWEP.AttackLen2 = 30

SWEP.AttackHit = "SolidMetal.ImpactHard"
SWEP.Attack2Hit = "SolidMetal.ImpactHard"
SWEP.AttackHitFlesh = "snd_jack_hmcd_axehit.wav"
SWEP.Attack2HitFlesh = "Flesh.ImpactHard"
SWEP.DeploySnd = "SolidMetal.ImpactSoft"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.AttackTimeLength = 0.155
SWEP.Attack2TimeLength = 0.1
SWEP.AttackRads = 100
SWEP.AttackRads2 = 0
SWEP.SwingAng = -90
SWEP.SwingAng2 = 0
SWEP.BlockHoldPos = Vector(-15, 7, -11)
SWEP.BlockHoldAng = Angle(-5, 0, -45)
SWEP.BlockTier = 2

SWEP.CanSuicide = true
SWEP.SuicideAng = Angle(-90, -150, 50)
SWEP.SuicideCutAng = Angle(10, 0, 0)
SWEP.SuicideCutVec = Vector(3, -6, 3)
SWEP.SuicideNoLH = true
SWEP.SuicidePos = Vector(29, -9, -29)
SWEP.SuicidePunchAng = Angle(5, -15, 0)
SWEP.SuicideSound = "player/flesh/flesh_bullet_impact_03.wav"
SWEP.SuicideTime = 0.5
SWEP.bloodID = 3

SWEP.NoHolster = true
SWEP.InspectKind = "axe"
SWEP.MeleeMaterial = "metal"
SWEP.MeleeSize = 3
SWEP.Hooks = 6 -- the two sickles, a bodygroup of the model

function SWEP:CanSecondaryAttack()
	return true
end

function SWEP:InitAdd()
	self:SetBodygroup(0, self.Hooks)
end

function SWEP:ThinkAdd()
	local held = self.worldModel2
	if SERVER or not IsValid(held) or held == self.hooked then return end
	self.hooked = held
	held:SetBodygroup(0, self.Hooks)
end

-- the hooks cut as well
function SWEP:PrimaryAttackAdd(ent, trace)
	if CLIENT or not IsValid(ent) or not self:IsEntSoft(ent) then return end
	local dmg = DamageInfo()
	dmg:SetAttacker(self:GetOwner())
	dmg:SetInflictor(self)
	dmg:SetDamage(self.DamagePrimary * 0.5)
	dmg:SetDamageType(DMG_SLASH)
	dmg:SetDamagePosition(trace.HitPos)
	dmg:SetDamageForce(trace.Normal * 50)
	ent:TakeDamageInfo(dmg)
end
