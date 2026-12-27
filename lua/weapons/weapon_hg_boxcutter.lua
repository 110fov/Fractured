if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_melee"
SWEP.PrintName = "Box Cutter"
SWEP.Instructions = "A cheap plastic box cutter meant for opening deliveries. Turns out it is just as good for throats.\n\nLMB to attack.\nR + LMB to change between slash and stab.\nRMB to block."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/weapons/krutoiskilet/w_boxcutter.mdl"
SWEP.WorldModelReal = "models/weapons/salat/reanim/c_s&wch0014.mdl"
SWEP.WorldModelExchange = "models/weapons/krutoiskilet/w_boxcutter.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/box_cutter.png")
	SWEP.IconOverride = "melgun/box_cutter.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "idle",
	deploy = "draw",
	attack = "stab",
	attack2 = "midslash1",
}

SWEP.HoldPos = Vector(-4, 0, -2)
SWEP.basebone = 39
SWEP.weaponPos = Vector(5, 0.5, -0.9)
SWEP.weaponAng = Angle(165, 260, 180)
SWEP.setlh = true
SWEP.weight = 0.3

SWEP.DamageType = DMG_SLASH
SWEP.DamagePrimary = 10
SWEP.DamageSecondary = 15
SWEP.PenetrationPrimary = 5
SWEP.PenetrationSecondary = 3
SWEP.MaxPenLen = 3
SWEP.PenetrationSizePrimary = 1.5
SWEP.PenetrationSizeSecondary = 1
SWEP.BleedMultiplier = 4
SWEP.PainMultiplier = 0.6
SWEP.BreakBoneMul = 0.2
SWEP.StaminaPrimary = 5
SWEP.StaminaSecondary = 10
SWEP.AttackLen1 = 42
SWEP.AttackLen2 = 35

SWEP.DeploySnd = "weapons/knife/knife_deploy1.wav"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.1
SWEP.AttackRads = 80
SWEP.AttackRads2 = 55
SWEP.SwingAng = -90
SWEP.SwingAng2 = 0
SWEP.MultiDmg1 = false
SWEP.MultiDmg2 = true

SWEP.CanSuicide = true
SWEP.SuicideAng = Angle(-30, 0, 0)
SWEP.SuicideCutAng = Angle(10, 0, 0)
SWEP.SuicideCutVec = Vector(-1, -5, 1)
SWEP.SuicideNoLH = true
SWEP.SuicidePos = Vector(-6, 2, -9)
SWEP.SuicidePunchAng = Angle(5, -15, 0)
SWEP.SuicideTime = 0.5

SWEP.AnimList.duct_cut = "cut"
SWEP.AnimList.inspect = "inspect"
SWEP.AttackTime = 0.2
SWEP.AnimTime1 = 0.7
SWEP.WaitTime1 = 0.5
SWEP.Attack2Time = 0.1
SWEP.AnimTime2 = 0.5
SWEP.WaitTime2 = 0.4
SWEP.AttackHit = "weapons/knife/knife_hitwall1.wav"
SWEP.Attack2Hit = "snd_jack_hmcd_knifehit.wav"
SWEP.InspectKind = "fine"
SWEP.MeleeMaterial = "metal"
SWEP.MeleeSize = 1
SWEP.ChargeCross = true

function SWEP:Reload()
	if SERVER and self:GetOwner():KeyPressed(IN_ATTACK) then
		self:SetNetVar("mode", not self:GetNetVar("mode"))
		self:GetOwner():ChatPrint("Changed mode to " .. (self:GetNetVar("mode") and "slash." or "stab."))
	end
end

function SWEP:CanPrimaryAttack()
	if self:GetOwner():KeyDown(IN_RELOAD) then return end
	if not self:GetNetVar("mode") then return true end
	self.allowsec = true
	self:SecondaryAttack(true)
	self.allowsec = nil
	return false
end

function SWEP:CanSecondaryAttack()
	return self.allowsec and true or false
end

function SWEP:CustomBlockAnim(pos, ang)
	local wm = self:GetWM()
	if self:GetBlocking() and IsValid(wm) and wm:GetSequenceName(wm:GetSequence()) ~= "cut" then
		pos.z, pos.y = pos.z + 2, pos.y + 3
		ang.r, ang.y = ang.r - 15, ang.y + 8
	end
	return true
end
