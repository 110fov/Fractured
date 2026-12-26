if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Oil Bucket"
SWEP.Instructions = "A bucket of oil. What is left in it goes over whatever it hits, and people slip on it. It burns, too.\n\nLMB to attack, hold it for a heavy blow.\nRMB to block.\nRMB + LMB for a second blow, hold them to throw it."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_junk/plasticbucket001a.mdl"
SWEP.WorldModelReal = "models/weapons/tfa_nmrih/tool_extinguisher/v_tool_extinguisherwile.mdl"
SWEP.WorldModelExchange = "models/props_junk/plasticbucket001a.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/oil.png")
	SWEP.IconOverride = "melgun/oil.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "Idle",
	deploy = "Draw",
	attack = "Attack_Quick",
	attack2 = "Attack_Quick",
	holster = "HoseUnequip",
}

SWEP.HoldType = "revolver"
SWEP.HoldPos = Vector(-10, 1, 0)
SWEP.basebone = 93
SWEP.weaponPos = Vector(0.1, -4, 0.3)
SWEP.weaponAng = Angle(0, 10, -90)
SWEP.modelscale = 0.8
SWEP.setlh = true
SWEP.weight = 1.8

SWEP.AttackTime = 0.45
SWEP.AnimTime1 = 1.9
SWEP.WaitTime1 = 1.3
SWEP.ViewPunch1 = Angle(1, 2, 0)
SWEP.Attack2Time = 0.3
SWEP.AnimTime2 = 1.5
SWEP.WaitTime2 = 1.3
SWEP.ViewPunch2 = Angle(0, 0, -2)
SWEP.attack_ang = Angle(0, 0, -15)
SWEP.sprint_ang = Angle(15, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 8
SWEP.DamageSecondary = 4
SWEP.PenetrationPrimary = 1
SWEP.PenetrationSecondary = 0.5
SWEP.MaxPenLen = 2
SWEP.PenetrationSizePrimary = 2
SWEP.PenetrationSizeSecondary = 1
SWEP.PainMultiplier = 0.6
SWEP.BreakBoneMul = 0.3
SWEP.StaminaPrimary = 12
SWEP.StaminaSecondary = 6
SWEP.AttackLen1 = 60
SWEP.AttackLen2 = 55

SWEP.AttackHit = "physics/plastic/plastic_barrel_impact_hard1.wav"
SWEP.Attack2Hit = "physics/plastic/plastic_barrel_impact_hard3.wav"
SWEP.AttackHitFlesh = "physics/plastic/plastic_barrel_impact_hard1.wav"
SWEP.Attack2HitFlesh = "physics/plastic/plastic_barrel_impact_hard3.wav"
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

SWEP.OilCharges = 5

SWEP.HoldToThrow = true
SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.InspectKind = "pot"
SWEP.MeleeMaterial = "metal"
SWEP.MeleeSize = 2
SWEP.ThrowSpeed = 720
SWEP.Charges = 5
-- found on the floor, every second one still has something in it
function SWEP:LoadProp(prop, state)
	self.hitsLeft = state.hits
	self.Fill = state.fill or math.random() < 0.5 and self.Charges or 0
end

function SWEP:Initialize()
	baseclass.Get("weapon_hg_prop").Initialize(self)
	if SERVER then self.Fill = self.Fill or self.Charges end
end

function SWEP:OnPropHit(ent, trace)
	if (self.Fill or 0) <= 0 or (self.nextSplash or 0) > CurTime() then return true end
	self.nextSplash = CurTime() + 0.6
	self.Fill = self.Fill - 1
	local ply = self:GetOwner()
	local L = hg.Liquid
	L.Splash(ply:EyePos() + ply:GetAimVector() * 16 - vector_up * 8, trace.HitPos, L.OIL)
	sound.Play("ambient/water/water_splash" .. math.random(1, 3) .. ".wav", trace.HitPos, 65, math.random(75, 88), 0.8)
	L.Slick(trace.HitPos, ply)
	local hit = L.HeadAt(ent, trace.HitPos)
	if hit then L.Face(hit, L.OIL, 1, 10) end
	return true
end
