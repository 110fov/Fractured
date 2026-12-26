if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Paint Can"
SWEP.Instructions = "A can of paint. What is left in it goes over whatever it hits.\n\nLMB to attack, hold it for a heavy blow.\nRMB to block.\nRMB + LMB for a second blow, hold them to throw it."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_junk/metal_paintcan001a.mdl"
SWEP.WorldModelReal = "models/weapons/tfa_nmrih/tool_extinguisher/v_tool_extinguisherwile.mdl"
SWEP.WorldModelExchange = "models/props_junk/metal_paintcan001a.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/paint.png")
	SWEP.IconOverride = "melgun/paint.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "idle",
	deploy = "draw",
	attack = "Attack_Quick",
	attack2 = "Attack_Quick",
	holster = "HoseUnquip",
}

SWEP.HoldType = "revolver"
SWEP.HoldPos = Vector(-10, 1, 0)
SWEP.basebone = 93
SWEP.weaponPos = Vector(0.1, 0, 0.3)
SWEP.weaponAng = Angle(0, 10, -90)
SWEP.modelscale = 1
SWEP.setlh = true
SWEP.weight = 1.5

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
SWEP.DamagePrimary = 18
SWEP.DamageSecondary = 6
SWEP.PenetrationPrimary = 1.5
SWEP.PenetrationSecondary = 1
SWEP.MaxPenLen = 3
SWEP.PenetrationSizePrimary = 2
SWEP.PenetrationSizeSecondary = 1
SWEP.PainMultiplier = 0.9
SWEP.BreakBoneMul = 0.7
SWEP.StaminaPrimary = 17
SWEP.StaminaSecondary = 8
SWEP.AttackLen1 = 60
SWEP.AttackLen2 = 55

SWEP.AttackHit = "physics/metal/paintcan_impact_hard1.wav"
SWEP.Attack2Hit = "physics/metal/paintcan_impact_hard3.wav"
SWEP.AttackHitFlesh = "physics/metal/paintcan_impact_hard1.wav"
SWEP.Attack2HitFlesh = "physics/metal/paintcan_impact_hard3.wav"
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
SWEP.BlockTier = 1
SWEP.MinSensivity = 0.75

SWEP.HoldToThrow = true
SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.InspectKind = "pot"
SWEP.MeleeMaterial = "metal"
SWEP.MeleeSize = 2
SWEP.ThrowSpeed = 820
SWEP.Charges = 10
-- found on the floor, every second one still has something in it
function SWEP:LoadProp(prop, state)
	self.hitsLeft = state.hits
	self.Fill = state.fill or math.random() < 0.5 and self.Charges or 0
	self.style = state.style
end

function SWEP:Initialize()
	baseclass.Get("weapon_hg_prop").Initialize(self)
	if SERVER then self.Fill = self.Fill or self.Charges end
end

function SWEP:OnPropHit(ent, trace)
	if (self.Fill or 0) <= 0 then return true end
	self.Fill = self.Fill - 1
	self.style = self.style or math.random(4)
	local ply = self:GetOwner()
	local L = hg.Liquid
	L.Splash(ply:EyePos() + ply:GetAimVector() * 16 - vector_up * 8, trace.HitPos, L.PAINT, self.style)
	sound.Play("ambient/water/water_splash" .. math.random(1, 3) .. ".wav", trace.HitPos, 60, math.random(105, 120), 0.6)
	util.Decal(L.PAINTS[self.style].decal, trace.HitPos + trace.HitNormal * 3, trace.HitPos - trace.HitNormal * 6, ply)
	-- and on the floor under it
	local down = util.QuickTrace(trace.HitPos + trace.HitNormal * 8, vector_up * -90, { ent, ply })
	if down.Hit and math.random() < 0.6 then util.Decal(L.PAINTS[self.style].decal, down.HitPos + down.HitNormal, down.HitPos - down.HitNormal * 3) end
	local hit = L.HeadAt(ent, trace.HitPos)
	if hit then L.Face(hit, L.PAINT, self.style, 10) end
	return true
end

function SWEP:PropModel()
	return self.canModel or self.WorldModelExchange
end

function SWEP:SaveProp(prop)
	return { hits = self.hitsLeft, fill = self.Fill, style = self.style }
end
