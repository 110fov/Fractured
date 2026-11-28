if true then return end
if SERVER then
    AddCSLuaFile()
end
SWEP.Base = "weapon_hg_grenade_tpik"
SWEP.PrintName = "Bugbait"
SWEP.Instructions = "Bugbait"
SWEP.Category = "Weapons - Other"
SWEP.Spawnable = false
SWEP.AdminOnly = false
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Wait = 2
SWEP.Primary.Next = 0
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = "none"
SWEP.HoldType = "slam"
SWEP.ViewModel = ""
SWEP.WorkWithFake = true
SWEP.setlh = false

SWEP.WorldModel = "models/mmod/weapons/w_bugbait.mdl"
SWEP.WorldModelReal = "models/mmod/weapons/c_bugbait.mdl"
SWEP.WorldModelExchange = false

SWEP.ENT = "ent_hg_bugbait"

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/wep_jack_hmcd_snowball")
    SWEP.IconOverride = "entities/weapon_bugbait.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.Weight = 0
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
function SWEP:CreateSpoon(entownr)
end

SWEP.AnimList = {
    -- self:PlayAnim( anim,time,cycling,callback,reverse,sendtoclient )
	["deploy"] = { "draw", 0.6, false, false },
    ["attack"] = { "throw", 0.6, false, false, function(self)

		if CLIENT then return end
		--local tr = self:GetEyeTrace()
		--self:Tie(tr)
		
		self:Throw(1200, self.SpoonTime or CurTime(),nil,Vector(2,4,0),Angle(-40,0,0))
		self.InThrowing = false
		self.ReadyToThrow = false
		timer.Simple(0.6,function()
			if not IsValid(self) then return end
			self.count = self.count - 1
			if self.count < 1 then
				self:GetOwner():SelectWeapon("weapon_hands_sh")
				self:Remove()
			end
			self:PlayAnim("idle")
			self:SetShowGrenade(true)
		end)
	end, 0.65 },
	["attack2"] = { "throw", 0.6, false, false, function(self)
		--local tr = self:GetEyeTrace()
		--self:Tie(tr)
		if CLIENT then return end
		self:Throw(600, self.SpoonTime or CurTime(),nil,Vector(0,4,-6),Angle(40,0,0))
		self.InThrowing = false
		self.ReadyToThrow = false
		self.IsLowThrow = false
		self.SpoonTime = false
		self.Spoon = true
		timer.Simple(0.6,function()
			if not IsValid(self) then return end
			self.count = self.count - 1
			if self.count < 1 then
				self:GetOwner():SelectWeapon("weapon_hands_sh")
				self:Remove()
			end

			self:PlayAnim("idle")
			self:SetShowSpoon(true)
			self:SetShowGrenade(true)
			self:SetShowPin(true)
		end)
	end, 0.6 },
	["pullbackhigh"] = {"drawback", 0.2, false, false, function(self) 
		self:SetShowPin(false)
		--self:PlayAnim("attack")
		self.ReadyToThrow = true
	end,0.8},
	["pullbacklow"] = {"drawback", 0.2, false, false, function(self) 
		--self:PlayAnim("attack2")
		self:SetShowPin(false)
		self.IsLowThrow = true
		self.ReadyToThrow = true
	end,0.8},
	["idle"] = {"idle01", 1, true,false}
}

SWEP.AnimsSounds = {
	["deploy"] = {
		[0.35] = function(self)
			self:EmitSound("weapons/m67/handling/m67_armdraw.wav",65)
			--
			--self:GetWM():ManipulateBoneScale(47, vector_full)
		end,
	},
	["drawbacklow"] = {
		[0.42] = function(self)
			self:EmitSound("weapons/m67/handling/m67_armdraw.wav",65)
		end,
	},
	["drawbackhigh"] = {
		[0.42] = function(self)
			self:EmitSound("weapons/m67/handling/m67_armdraw.wav",65)
		end,
	},
}

function SWEP:Deploy( wep )
	self:PlayAnim("deploy")
end

function SWEP:InitAdd()
	self:PlayAnim("deploy")
end

SWEP.HoldPos = Vector(-8,0,0)
SWEP.HoldAng = Angle(0,0,0)

SWEP.ViewBobCamBase = "ValveBiped.Bip01_R_UpperArm"
SWEP.ViewBobCamBone = "ValveBiped.Bip01_R_Hand"
SWEP.ViewPunchDiv = 50

SWEP.CallbackTimeAdjust = 0.1

SWEP.traceLen = 5

SWEP.ItemsBones = {
	["Grenade"] = {39},
	["Spoon"] = {},
	["Pin"] = {},
}

SWEP.spoon = ""

SWEP.CoolDown = 0