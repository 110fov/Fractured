if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Cash Register"
SWEP.Instructions = "Here comes the money.\n\nLMB to attack, hold it for a heavy blow.\nRMB to block.\nRMB + LMB for a second blow, hold them to throw it."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_c17/cashregister01a.mdl"
SWEP.WorldModelReal = "models/viper/mw/weapons/v_cinderblock.mdl"
SWEP.WorldModelExchange = "models/props_c17/cashregister01a.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/money.png")
	SWEP.IconOverride = "melgun/money.png"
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
SWEP.weaponPos = Vector(2, -3, 2)
SWEP.weaponAng = Angle(0, 90, 9)
SWEP.modelscale = 0.9
SWEP.setlh = true
SWEP.weight = 3.5

SWEP.AttackTime = 0.5
SWEP.AnimTime1 = 2.6
SWEP.WaitTime1 = 1.3
SWEP.ViewPunch1 = Angle(1, 2, 0)
SWEP.Attack2Time = 0.25
SWEP.AnimTime2 = 2
SWEP.WaitTime2 = 0.8
SWEP.ViewPunch2 = Angle(0, 0, -2)
SWEP.attack_ang = Angle(0, 0, -15)
SWEP.sprint_ang = Angle(15, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 20
SWEP.DamageSecondary = 12
SWEP.PenetrationPrimary = 2.5
SWEP.PenetrationSecondary = 2
SWEP.MaxPenLen = 5
SWEP.PenetrationSizePrimary = 3
SWEP.PenetrationSizeSecondary = 1.25
SWEP.PainMultiplier = 1.3
SWEP.BreakBoneMul = 1.5
SWEP.StaminaPrimary = 29
SWEP.StaminaSecondary = 16
SWEP.AttackLen1 = 70
SWEP.AttackLen2 = 65

SWEP.AttackHit = "physics/metal/metal_solid_impact_hard4.wav"
SWEP.Attack2Hit = "physics/metal/metal_solid_impact_hard5.wav"
SWEP.AttackHitFlesh = "physics/metal/metal_solid_impact_hard4.wav"
SWEP.Attack2HitFlesh = "physics/metal/metal_solid_impact_hard5.wav"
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
SWEP.BlockTier = 3
SWEP.MinSensivity = 0.75

SWEP.HoldToThrow = true
SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.MeleeCharge = { delay = 0.15, wind = 0.9, min = 0.45, slow = 1.1, dmg = 1.8, pen = 1.5, stam = 1.8 }
SWEP.InspectKind = "bulk"
SWEP.MeleeMaterial = "metal"
SWEP.MeleeSize = 4
SWEP.ThrowSpeed = 520
SWEP.MoneyTimes = 5

-- every fourth blow the drawer jumps open
function SWEP:OnPropHit(ent, trace)
	self.money = self.money or self.MoneyTimes
	if self.money <= 0 or math.random() > 0.25 then return true end
	self.money = self.money - 1
	sound.Play("cash/kassa.mp3", trace.HitPos, 75, math.random(97, 104))
	local model = "models/props/cs_assault/dollar.mdl"
	if not util.IsValidModel(model) then return true end
	local bills = {}
	for i = 1, math.random(3, 10) do bills[i] = model end
	hg.PropChunks(bills, trace.HitPos + trace.HitNormal * 6, trace.HitNormal * 60 + vector_up * 60, 20, COLLISION_GROUP_DEBRIS)
	return true
end

function SWEP:SaveProp(prop) return { money = self.money } end
function SWEP:LoadProp(prop, state) self.money = state.money end
