if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Propane Canister"
SWEP.Instructions = "A tall gas cylinder. It hits very hard, but the valve does not like it: after a few blows the gas shoots out and takes you with it.\n\nLMB to attack, hold it for a heavy blow.\nRMB to block.\nRMB + LMB for a second blow, hold them to throw it."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_c17/canister01a.mdl"
SWEP.WorldModelReal = "models/weapons/tfa_nmrih/v_tool_extinguisher.mdl"
SWEP.WorldModelExchange = "models/props_c17/canister01a.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/propane_canister.png")
	SWEP.IconOverride = "melgun/propane_canister.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "Idle",
	deploy = "Draw",
	attack = "Attack_Quick",
	attack2 = "Attack_Quick",
}

SWEP.HoldType = "revolver"
SWEP.HoldPos = Vector(-15, 1, 2)
SWEP.HoldAng = Angle(0, 0, 0)
SWEP.basebone = 93
SWEP.weaponPos = Vector(1, 3, 0.2)
SWEP.weaponAng = Angle(-50, 0, -90)
SWEP.modelscale = 0.8
SWEP.setlh = true
SWEP.TwoHanded = true
SWEP.weight = 5

SWEP.AttackTime = 0.45
SWEP.AnimTime1 = 1.9
SWEP.WaitTime1 = 1.3
SWEP.ViewPunch1 = Angle(1, 2, 0)
SWEP.Attack2Time = 0.25
SWEP.AnimTime2 = 1
SWEP.WaitTime2 = 0.8
SWEP.ViewPunch2 = Angle(0, 0, -2)
SWEP.attack_ang = Angle(0, 0, -15)
SWEP.sprint_ang = Angle(15, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 38
SWEP.DamageSecondary = 15
SWEP.PenetrationPrimary = 6
SWEP.PenetrationSecondary = 4
SWEP.MaxPenLen = 5
SWEP.PenetrationSizePrimary = 3
SWEP.PenetrationSizeSecondary = 1.25
SWEP.StaminaPrimary = 45
SWEP.StaminaSecondary = 15
SWEP.AttackLen1 = 65
SWEP.AttackLen2 = 30

SWEP.AttackHit = "Canister.ImpactHard"
SWEP.Attack2Hit = "Canister.ImpactHard"
SWEP.AttackHitFlesh = "Flesh.ImpactHard"
SWEP.Attack2HitFlesh = "Flesh.ImpactHard"
SWEP.DeploySnd = "physics/metal/metal_grenade_impact_soft1.wav"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.01
SWEP.AttackRads = 60
SWEP.AttackRads2 = 0
SWEP.SwingAng = -30
SWEP.SwingAng2 = 0
SWEP.MinSensivity = 0.75

SWEP.bloodID = 3

SWEP.HoldToThrow = true
SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.InspectKind = "shake"
SWEP.MeleeMaterial = "metal"
SWEP.MeleeSize = 5
SWEP.ThrowSpeed = 460
SWEP.HitsToLeak = 6
SWEP.JamChance = 0.05
SWEP.FuseTime = 5
SWEP.GasTime = 10

function SWEP:CustomBlockAnim(pos, ang)
	if self:GetBlocking() then
		pos.z, pos.y = pos.z - 5, pos.y - 5
		ang.y, ang.r = ang.y + 30, ang.r - 60
	end
	return true
end

function SWEP:PropModel()
	return self:GetNWString("model") ~= "" and self:GetNWString("model") or self.WorldModelExchange
end

function SWEP:PropThink()
	local held = self.worldModel2
	if SERVER or not IsValid(held) then return end
	local model = self:PropModel()
	if self.shownModel ~= model then
		self.shownModel = model
		held:SetModel(model)
	end
end

function SWEP:OnPropHit(ent, trace)
	if self.Empty or hg.PropGas.Left(self) then return true end
	local ply = self:GetOwner()
	if math.random() < self.JamChance then
		self:EmitSound("physics/metal/metal_solid_strain3.wav", 75, 120)
		hg.PropGas.Start(self, self.FuseTime, true, ply)
		return true
	end
	self.leakIn = (self.leakIn or self.HitsToLeak) - 1
	if self.leakIn <= 0 then
		self:EmitSound("physics/metal/metal_box_break" .. math.random(1, 2) .. ".wav", 80, 130)
		hg.PropGas.Start(self, self.GasTime, false, ply)
	end
	return true
end

function SWEP:SaveProp(prop)
	local left, fuse, owner = hg.PropGas.Left(self)
	if left then
		hg.PropGas.Stop(self)
		hg.PropGas.Start(prop, left, fuse, owner)
	end
	if self.Empty then prop.hgGasEmpty, prop.babahnut = true, true end
	return { leak = self.leakIn, empty = self.Empty }
end

function SWEP:LoadProp(prop, state)
	self:SetNWString("model", string.lower(prop:GetModel()))
	self.leakIn, self.Empty = state.leak, state.empty or prop.hgGasEmpty
	local left, fuse, owner = hg.PropGas.Left(prop)
	if left then
		hg.PropGas.Stop(prop)
		hg.PropGas.Start(self, left, fuse, owner)
	end
end
