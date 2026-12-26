if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Computer Monitor"
SWEP.Instructions = "A flat computer monitor. The first blow cracks the screen, two more and it is gone.\n\nLMB to attack, hold it for a heavy blow.\nRMB to block.\nRMB + LMB for a second blow, hold them to throw it."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props/cs_office/computer_monitor.mdl"
SWEP.WorldModelReal = "models/viper/mw/weapons/v_cinderblock.mdl"
SWEP.WorldModelExchange = "models/props/cs_office/computer_monitor.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/moneto.png")
	SWEP.IconOverride = "melgun/moneto.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "idle",
	deploy = "draw",
	attack = "melee_miss_01",
	attack2 = "melee_miss_01",
	holster = "holster",
}

SWEP.HoldType = "camera"
SWEP.HoldPos = Vector(-4, 2, 2)
SWEP.basebone = 93
SWEP.weaponPos = Vector(-1, 13, -5)
SWEP.weaponAng = Angle(-60, 30, 100)
SWEP.modelscale = 0.8
SWEP.setlh = true
SWEP.weight = 2.5

SWEP.AttackTime = 0.49
SWEP.AnimTime1 = 2.3
SWEP.WaitTime1 = 1.3
SWEP.ViewPunch1 = Angle(1, 2, 0)
SWEP.Attack2Time = 0.25
SWEP.AnimTime2 = 1
SWEP.WaitTime2 = 0.8
SWEP.ViewPunch2 = Angle(0, 0, -2)
SWEP.attack_ang = Angle(0, 0, -15)
SWEP.sprint_ang = Angle(15, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 16
SWEP.DamageSecondary = 7
SWEP.PenetrationPrimary = 4
SWEP.PenetrationSecondary = 2
SWEP.MaxPenLen = 5
SWEP.PenetrationSizePrimary = 3
SWEP.PenetrationSizeSecondary = 1.25
SWEP.PainMultiplier = 1.2
SWEP.BreakBoneMul = 1
SWEP.StaminaPrimary = 21
SWEP.StaminaSecondary = 15
SWEP.AttackLen1 = 65
SWEP.AttackLen2 = 30

SWEP.AttackHit = "Computer.ImpactHard"
SWEP.Attack2Hit = "Computer.ImpactHard"
SWEP.AttackHitFlesh = "Flesh.ImpactHard"
SWEP.Attack2HitFlesh = "Flesh.ImpactHard"
SWEP.DeploySnd = "physics/plastic/plastic_box_impact_soft1.wav"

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
SWEP.MeleeCharge = { delay = 0.15, wind = 0.9, min = 0.45, slow = 1.1, dmg = 1.8, pen = 1.5, stam = 1.8 }
SWEP.InspectKind = "bulk"
SWEP.MeleeMaterial = "glass"
SWEP.MeleeSize = 3
SWEP.ThrowSpeed = 620
SWEP.BreakSounds = { "physics/glass/glass_sheet_break1.wav", "physics/plastic/plastic_box_break1.wav" }
SWEP.Chunks = { "models/props/cs_office/computer_monitor_p2a.mdl", "models/props/cs_office/computer_monitor_p2.mdl" }
SWEP.CrackedModel = "models/props/cs_office/computer_monitor_p1.mdl"

function SWEP:Cracked()
	return self:GetNWBool("cracked", false)
end

function SWEP:PropModel()
	return self:Cracked() and self.CrackedModel or self.WorldModelExchange
end

function SWEP:PropThink()
	local held = self.worldModel2
	if SERVER or not IsValid(held) or self.shownCracked == self:Cracked() then return end
	self.shownCracked = self:Cracked()
	held:SetModel(self:PropModel())
end

function SWEP:OnPropHit(ent, trace)
	if self:Cracked() then
		self.hitsLeft = (self.hitsLeft or 2) - 1
		if self.hitsLeft <= 0 then self:BreakProp(trace) end
	elseif util.IsValidModel(self.CrackedModel) then
		self:SetNWBool("cracked", true)
		sound.Play("physics/glass/glass_impact_bullet" .. math.random(1, 4) .. ".wav", trace.HitPos, 75, math.random(95, 105))
		hg.PropChunks({ "models/props/cs_office/computer_monitor_p1a.mdl" }, trace.HitPos + trace.HitNormal * 4, trace.HitNormal * 40, 20)
	end
	return true
end

function SWEP:LoadProp(prop, state)
	self.hitsLeft = state.hits
	self:SetNWBool("cracked", string.lower(prop:GetModel()) == self.CrackedModel)
end
