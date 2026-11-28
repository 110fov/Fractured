SWEP.Base = "weapon_hg_grenade_tpik"
SWEP.PrintName = "Poop"
SWEP.Instructions = "A warm handful of poop. Throw it at people."
SWEP.Category = "Weapons - Other"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Wait = 5
SWEP.Primary.Next = 0
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Wait = 5
SWEP.Secondary.Ammo = "none"
SWEP.HoldType = "slam"
SWEP.ViewModel = ""
SWEP.Weight = 0
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.WorldModel = "models/mmod/weapons/w_bugbait.mdl"
-- The old custom bugbait content is optional. If it is not mounted, use the
-- stock HL2 poop/bugbait model instead of showing an ERROR prop in the hand.
if not file.Exists(SWEP.WorldModel, "GAME") then
	SWEP.WorldModel = "models/weapons/w_bugbait.mdl"
end
SWEP.throwsound = "poop_throw.mp3"
local av,aa,av2,aa2 = Vector(0,0,0),Angle(0,0,0),Vector(0,0,0),Angle(0,0,0)
SWEP.AnimList = {
	["deploy"] = { "draw", 0.6, false, false },
	-- The throw callback fires `animspeed - tAnim[6]` seconds into the clip.
	-- Keeping 0.3 here releases the poop (and its throw sound) at the hand's
	-- release frame instead of at the very start of the animation.
    ["attack"] = { "throw", 0.6, false, false, function(self)
		if CLIENT then return end
		if (self.PoopThrowCD or 0) > CurTime() then
			self.InThrowing = false
			self.ReadyToThrow = false
			self.SpoonTime = false
			self:SetShowGrenade(true)
			self:SetShowSpoon(true)
			self:SetShowPin(true)
			return
		end
		self.PoopThrowCD = CurTime() + 5
		-- Play the throw sound in the same callback that releases the entity,
		-- so it lands on the hand's release frame. Suppress the base Throw
		-- sound so it cannot play at a different point in the animation.
		local owner = self:GetOwner()
		if IsValid(owner) then
			local emitter = IsValid(owner.FakeRagdoll) and owner.FakeRagdoll or owner
			emitter:EmitSound("poop_throw.mp3", 90, math.random(95, 105))
		end
		self:Throw(900, self.SpoonTime or CurTime(), true, Vector(2,4,0), Angle(-40,0,0))
		self.InThrowing = false
		self.ReadyToThrow = false
		self.IsLowThrow = false
		self.SpoonTime = false
		self.Spoon = true
		timer.Simple(0.6, function()
			if not IsValid(self) then return end
			self:PlayAnim("deploy")
			self:SetShowGrenade(true)
		end)
	end, 0.3 },
	["attack2"] = { "throw", 0.6, false, false, function(self)
		if CLIENT then return end
		if (self.PoopThrowCD or 0) > CurTime() then
			self.InThrowing = false
			self.ReadyToThrow = false
			self.SpoonTime = false
			self:SetShowGrenade(true)
			self:SetShowSpoon(true)
			self:SetShowPin(true)
			return
		end
		self.PoopThrowCD = CurTime() + 5
		self:Throw(600, self.SpoonTime or CurTime(),nil,Vector(-2,4,0),Angle(40,0,0))
		self.InThrowing = false
		self.ReadyToThrow = false
		self.IsLowThrow = false
		self.SpoonTime = false
		self.Spoon = true
		timer.Simple(0.6, function()
			if not IsValid(self) then return end
			self:PlayAnim("deploy")
			self:SetShowSpoon(true)
			self:SetShowGrenade(true)
			self:SetShowPin(true)
		end)
	end, 0.3 },
	["pullbackhigh"] = {"drawback", 0.2, false, false, function(self)
		self:SetShowPin(false)
		self.ReadyToThrow = true
	end,0.8},
	["pullbacklow"] = {"drawback", 0.2, false, false, function(self)
		self:SetShowPin(false)
		self.IsLowThrow = true
		self.ReadyToThrow = true
	end,0.8},
	["idle"] = {"idle01", 1, true,false},
	["special"] = {"squeeze", 1, false,false}
}

SWEP.NoTrap = true
SWEP.HoldPos = Vector(-10,-2,0)
SWEP.HoldAng = Angle(-3,0,5)
SWEP.ViewBobCamBase = "ValveBiped.Bip01_R_UpperArm"
SWEP.ViewBobCamBone = "ValveBiped.Bip01_R_Hand"
SWEP.ViewPunchDiv = 100
SWEP.CallbackTimeAdjust = 0.1
SWEP.traceLen = 5
SWEP.ItemsBones = {
	["Grenade"] = {39},
	["Spoon"] = {},
	["Pin"] = {}
}
SWEP.spoon = ""
SWEP.CoolDown = 0
SWEP.SqueezeCD = 0






-- read if cute :3