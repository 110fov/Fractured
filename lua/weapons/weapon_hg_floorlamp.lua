if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Floor Lamp"
SWEP.Instructions = "A tall floor lamp. It still works, do not ask how.\n\nLMB to attack, hold it for a heavy blow.\nRMB to block.\nRMB + LMB to turn it on and off."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_interiors/Furniture_Lamp01a.mdl"
SWEP.WorldModelReal = "models/weapons/tfa_nmrih/v_me_sledge.mdl"
SWEP.WorldModelExchange = "models/props_interiors/Furniture_Lamp01a.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/lamp.png")
	SWEP.IconOverride = "melgun/lamp.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "Idle",
	deploy = "Draw",
	attack = "Attack_Quick",
	attack2 = "Shove",
}

SWEP.HoldType = "revolver"
SWEP.HoldPos = Vector(-14, -2, 1)
SWEP.HoldAng = Angle(0, 0, 0)
SWEP.basebone = 94
SWEP.weaponPos = Vector(0, 0, 0)
SWEP.weaponAng = Angle(0, -90, 0)
SWEP.setlh = true
SWEP.TwoHanded = true
SWEP.weight = 2.6

SWEP.AttackTime = 0.43
SWEP.AnimTime1 = 1.9
SWEP.WaitTime1 = 1.3
SWEP.ViewPunch1 = Angle(1, 2, 0)
SWEP.Attack2Time = 0.3
SWEP.AnimTime2 = 1
SWEP.WaitTime2 = 0.8
SWEP.ViewPunch2 = Angle(0, 0, -2)
SWEP.attack_ang = Angle(0, 0, -15)
SWEP.sprint_ang = Angle(15, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 12
SWEP.DamageSecondary = 0
SWEP.PenetrationPrimary = 2
SWEP.PenetrationSecondary = 0
SWEP.MaxPenLen = 3
SWEP.PenetrationSizePrimary = 4
SWEP.PenetrationSizeSecondary = 1
SWEP.BleedMultiplier = 0
SWEP.PainMultiplier = 0.8
SWEP.BreakBoneMul = 0.1
SWEP.StaminaPrimary = 28
SWEP.StaminaSecondary = 2
SWEP.AttackLen1 = 68
SWEP.AttackLen2 = 10

SWEP.AttackHit = "physics/metal/metal_sheet_impact_bullet1.wav"
SWEP.Attack2Hit = "physics/metal/metal_sheet_impact_bullet1.wav"
SWEP.AttackHitFlesh = "physics/metal/metal_box_impact_soft2.wav"
SWEP.Attack2HitFlesh = "physics/metal/metal_box_impact_soft2.wav"
SWEP.DeploySnd = "physics/metal/metal_canister_impact_soft2.wav"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.AttackTimeLength = 0.155
SWEP.Attack2TimeLength = 0.01
SWEP.AttackRads = 95
SWEP.AttackRads2 = 0
SWEP.SwingAng = -165
SWEP.SwingAng2 = 0
SWEP.BlockTier = 1
SWEP.MinSensivity = 0.87

SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.InspectKind = "head"
SWEP.MeleeMaterial = "metal"
SWEP.MeleeSize = 3

function SWEP:LampOn()
	return self:GetNWBool("lamp", false)
end

function SWEP:PrimaryAttack()
	local ply = self:GetOwner()
	if IsValid(ply) and ply:IsPlayer() and hg.KeyDown(ply, IN_ATTACK2) then
		if SERVER and not self.lampKey and (self.nextLamp or 0) < CurTime() then
			self.lampKey, self.nextLamp = true, CurTime() + 0.35
			self:SetNWBool("lamp", not self:LampOn())
			self:EmitSound("buttons/lightswitch2.wav", 60, self:LampOn() and 105 or 92)
		end
		return
	end
	return baseclass.Get("weapon_melee").PrimaryAttack(self)
end

function SWEP:PropThink(ply)
	if SERVER and self.lampKey and not hg.KeyDown(ply, IN_ATTACK) then self.lampKey = nil end
end

function SWEP:SaveProp(prop)
	prop:SetSkin(self:LampOn() and 1 or 0)
	return {}
end

function SWEP:LoadProp(prop)
	self:SetNWBool("lamp", prop:GetSkin() == 1)
end

function SWEP:CustomBlockAnim(pos, ang)
	if self:GetBlocking() then
		pos.z, pos.x, pos.y = pos.z - 2, pos.x + 2, pos.y - 5
		ang.p, ang.r = ang.p + 15, ang.r + 45
	end
	return true
end

if CLIENT then
	local glow = Material("sprites/light_glow02_add")
	local warm = Color(255, 215, 145)
	function SWEP:DrawPostWorldModel()
		local held = self.worldModel2
		if not IsValid(held) then return end
		local on = self:LampOn()
		held:SetSkin(on and 1 or 0)
		if not on then return end
		local at = held:GetPos() + held:GetUp() * 26
		local light = DynamicLight(self:EntIndex())
		if light then
			light.pos = at
			light.r, light.g, light.b = 255, 215, 145
			light.brightness, light.Size, light.Decay = 2.4, 240, 1000
			light.DieTime = CurTime() + 0.1
		end
		render.SetMaterial(glow)
		render.DrawSprite(at, 26, 26, warm)
	end
end
