if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_grenade_tpik"
SWEP.PrintName = "Snowball"
SWEP.Instructions = [[LMB - Hold to prepare, release to throw
E+LMB - Taunt

A festive throwable that uses the snowball entity.]]
SWEP.Category = "ZCity Anims items"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Wait = 1.2
SWEP.Primary.Next = 0
SWEP.Primary.Ammo = "none"

SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = "none"

SWEP.HoldType = "grenade"
SWEP.ViewModel = ""
SWEP.WorkWithFake = true

SWEP.WorldModel = "models/zerochain/props_christmas/snowballswep/zck_w_snowballswep.mdl"
SWEP.WorldModelReal = "models/weapons/winterland/v_snowball.mdl"
SWEP.WorldModelExchange = false

SWEP.ENT = "ent_hg_snowball"

if CLIENT then
    SWEP.WepSelectIcon = Material("vgui/wep_jack_hmcd_snowball")
    SWEP.IconOverride = "vgui/wep_jack_hmcd_snowball"
    SWEP.BounceWeaponIcon = false
end

SWEP.Weight = 0
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false

SWEP.HoldPos = Vector(0,0,0)
SWEP.HoldAng = Angle(0,0,0)

SWEP.ViewBobCamBase = "ValveBiped.Bip01_R_UpperArm"
SWEP.ViewBobCamBone = "ValveBiped.Bip01_R_Hand"
SWEP.ViewPunchDiv = 50

SWEP.CallbackTimeAdjust = 0.1

SWEP.traceLen = 5

SWEP.throwsound = "weapons/throw_snowball.wav"

SWEP.setlh = false
SWEP.setrh = true
SWEP.setlhik = false
SWEP.setrhik = true

SWEP.AnimList = {
	["deploy"] = { "draw", 0.6, false },
	["prepare"] = { "fire", 0.8, false, false, function(self)
		self.ReadyToThrow = true
	end, 0.0 },
	["attack3"] = { "fire3", 2.0, false, false, function(self)
		self.taunting = false
		self:PlayAnim("idle")
	end, 0.0 },
	["attack"] = { "fire2", 0.25, false, false, function(self)
		if CLIENT then return end
		local owner = self:GetOwner()
		if IsValid(owner) then owner:EmitSound(self.throwsound or "") end
		self:Throw(900, CurTime(), nil, Vector(2,4,0), Angle(-25,0,0))
		self.InThrowing = false
		self.ReadyToThrow = false
		timer.Simple(0.5,function()
			if not IsValid(self) then return end
			self.count = self.count - 1
			if self.count < 1 then
				local owner = self:GetOwner()
				if IsValid(owner) then owner:SelectWeapon("weapon_hands_sh") end
				self:Remove()
				return
			end
			self:PlayAnim("idle")
		end)
	end, 0.125 },
	["idle"] = { "idle", 4.0, true }
}

function SWEP:Initialize()
	self:SetHold(self.HoldType)
	self.IsLowThrow = false
	self.ReadyToThrow = false
	self.InThrowing = false
	self.count = 1
	self.BaseHoldPos = Vector(self.HoldPos.x, self.HoldPos.y, self.HoldPos.z)
	self.holdDownLerp = 0
	self.tauntLerp = 0
	self:InitAdd()
end

function SWEP:InitAdd()
	if CLIENT then
		timer.Simple(0,function()
			if not IsValid(self) then return end
			local wm = self:GetWM()
			if not IsValid(wm) then return end
			if wm:GetModel() ~= self.WorldModelReal then
				wm:SetModel(self.WorldModelReal)
			end
			local idx = wm:LookupSequence("fire3")
			self.HasFire3 = idx and idx ~= -1
			if not self.HasFire3 and self.AnimList and self.AnimList["attack3"] then
				self.AnimList["attack3"][1] = "fire"
			end
		end)
	end
end
function SWEP:Deploy( wep )
	self:PlayAnim("deploy")
end

function SWEP:PrimaryAttack()
	if self:GetPlacedLOVUSHKA() then return end
	if self.InThrowing or (self.CoolDown or 0) > CurTime() then return end
	self.CoolDown = CurTime() + self.Primary.Wait
	local owner = self:GetOwner()
	local rag = IsValid(owner) and owner.GetNWEntity and owner:GetNWEntity("FakeRagdoll") or nil
	local isfaked = IsValid(owner) and (IsValid(owner.FakeRagdoll) or IsValid(rag)) or false
	if self:KeyDown(IN_USE) and not isfaked then
		self.preparing = false
		self.ReadyToThrow = false
		self.taunting = true
		self.tauntStart = CurTime()
		self.tauntDuration = (self.AnimList and self.AnimList["attack3"] and self.AnimList["attack3"][2]) or 2.0
		self:PlayAnim("attack3")
	else
		self.preparing = true
		self.prepareStart = CurTime()
		self.prepareDuration = (self.AnimList and self.AnimList["prepare"] and self.AnimList["prepare"][2]) or 0.8
		self:PlayAnim("prepare")
	end
end

function SWEP:ThinkAdd()
	self:SetHold(self.HoldType)
	local target = 0
	if self.taunting then
		target = 0
	else
	if self.preparing and self.prepareStart then
		local p = math.Clamp((CurTime() - self.prepareStart) / (self.prepareDuration or 0.8), 0, 1)
		if p >= 0.5 then
			target = 1
		elseif p >= 0.25 then
			target = 0.5
		else
			target = 0
		end
		elseif self:KeyDown(IN_ATTACK) or self.ReadyToThrow then
		target = 1
	end
	end
	self.holdDownLerp = qerp(0.02 * FrameTime() / engine.TickInterval(), self.holdDownLerp or 0, target)
	local tauntTarget = 0
	if self.taunting and self.tauntStart then
		local p2 = math.Clamp((CurTime() - self.tauntStart) / (self.tauntDuration or 2.0), 0, 1)
		if p2 >= 0.8 then
			tauntTarget = 1 - (p2 - 0.8) / 0.2
		else
			tauntTarget = 1
		end
	else
		tauntTarget = 0
	end
	self.tauntLerp = qerp(0.03 * FrameTime() / engine.TickInterval(), self.tauntLerp or 0, tauntTarget)
	self.HoldPos = self.BaseHoldPos + Vector(12.0, -8.0, -1.5) * self.holdDownLerp + Vector(-3.0, 0.0, 0.0) * self.tauntLerp
	if SERVER then
		if self.preparing and self.ReadyToThrow and not self:KeyDown(IN_ATTACK) and not self.InThrowing then
			self.InThrowing = true
			self:PlayAnim("attack")
			self.preparing = false
		end
	end
end

function SWEP:SecondaryAttack()
	return
end

function SWEP:CanSecondaryAttack()
	return false
end
