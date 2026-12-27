if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_melee"
SWEP.PrintName = "Push Dagger"
SWEP.Instructions = "A short double-edged blade on a T handle. The handle is in the fist, the blade comes out between the knuckles: you punch with it. Nobody hears it being drawn.\n\nLMB to attack.\nR + LMB to change attack mode.\nRMB to block."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/fractured/pushdagger.mdl"
SWEP.WorldModelReal = "models/weapons/gleb/c_knife_t.mdl"
SWEP.WorldModelExchange = "models/fractured/pushdagger.mdl"
SWEP.DontChangeDropped = true
SWEP.modelscale = 1
SWEP.modelscale2 = 1
SWEP.basebone = 76
SWEP.weaponPos = Vector(0, 0, 0)
SWEP.weaponAng = Angle(0, 0, 0)
-- out of the knuckles (homigrad/cl_melee_inspect.lua measures it, and would take the handle for it)
SWEP.BladeAxis = Vector(1, 0, 0)

SWEP.HoldPos = Vector(-2, -5, -5)
SWEP.HoldAng = Angle(-15, 20, -10)
SWEP.AttackPos = Vector(0, 0, 0)
SWEP.AttackingPos = Vector(0, 0, 0)
SWEP.HoldType = "knife"
SWEP.setlh = false
SWEP.setrh = true
SWEP.TwoHanded = false

-- it goes in deep for what it is: there is a fist behind it
SWEP.DamagePrimary = 19
SWEP.DamageSecondary = 9
SWEP.PenetrationPrimary = 9
SWEP.PenetrationSecondary = 3
SWEP.BleedMultiplier = 1.6
SWEP.PainMultiplier = 1.5
SWEP.BreakBoneMul = 0.35
SWEP.ImmobilizationMul = 0.45
SWEP.StaminaMul = 0.45
SWEP.StaminaPrimary = 7
SWEP.StaminaSecondary = 6
SWEP.HadBackBonus = true

SWEP.AttackTime = 0.14
SWEP.AnimTime1 = 0.62
SWEP.WaitTime1 = 0.44
SWEP.Attack2Time = 0.13
SWEP.AnimTime2 = 0.6
SWEP.WaitTime2 = 0.38
SWEP.AttackLen1 = 42
SWEP.AttackLen2 = 38
SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.1
SWEP.AttackRads = 25
SWEP.AttackRads2 = 50
SWEP.SwingAng = -90
SWEP.SwingAng2 = 0
SWEP.MultiDmg1 = false
SWEP.MultiDmg2 = true

SWEP.DeploySnd = "fractured/pushdagger/draw.wav"
SWEP.AttackHit = "weapons/knife/knife_hitwall1.wav"
SWEP.Attack2Hit = "snd_jack_hmcd_knifehit.wav"

SWEP.SuicidePos = Vector(16, -1, -3)
SWEP.SuicideAng = Angle(-40, 180, 0)
SWEP.SuicideCutVec = Vector(1, -5, 4)
SWEP.SuicideCutAng = Angle(10, 0, 0)
SWEP.SuicideTime = 0.5
SWEP.CanSuicide = true

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/ico_pushdagger.png")
	SWEP.IconOverride = "vgui/icons/ico_pushdagger.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	["idle"] = "idle",
	["deploy"] = "draw",
	["attack"] = "stab_miss",
	["attack2"] = "midslash1",
}

function SWEP:Initialize()
	self.attackanim = 0
	self.sprintanim = 0
	self.animtime = 0
	self.animspeed = 1
	self.reverseanim = false
	self.Initialzed = true
	self:PlayAnim("idle", 10, true)
	self:SetHold(self.HoldType)
	self:InitAdd()
end

-- the handle lies across the closed hand, wherever that is
function SWEP:DrawExchange(model)
	local held = self.worldModel
	if not IsValid(self:GetOwner()) or not IsValid(held) then return true end
	local b = held:LookupBone("ValveBiped.Bip01_R_Hand")
	local m = b and held:GetBoneMatrix(b)
	if not m then return true end
	local pos, ang = LocalToWorld(self.InHand, self.InHandAng, m:GetTranslation(), m:GetAngles())
	model:SetRenderOrigin(pos)
	model:SetRenderAngles(ang)
	model:SetPos(pos)
	model:SetAngles(ang)
	model:SetupBones()
	return true
end
SWEP.InHand = Vector(3.1, -1.1, 0)
SWEP.InHandAng = Angle(0, -90, 0)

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