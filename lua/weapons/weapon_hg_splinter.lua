if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_glassshard"
SWEP.PrintName = "Wood Splinter"
SWEP.Instructions = "A long splinter of a broken branch. Good for one stab: it breaks in whatever it hits, and it goes into your own hand too.\n\nLMB to stab.\nRMB to block."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true

local LOOKS = { "models/fractured/wood_splinter1.mdl", "models/fractured/wood_splinter2.mdl", "models/fractured/wood_splinter3.mdl" }
SWEP.WorldModel = LOOKS[1]
SWEP.WorldModelExchange = LOOKS[1]
SWEP.modelscale = 1
SWEP.modelscale2 = 1
SWEP.weight = 0.3

SWEP.MeleeMaterial = "wood"
SWEP.MeleeSize = 1

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/fractured/wood_splinter.png")
	SWEP.IconOverride = "vgui/fractured/wood_splinter.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.DamagePrimary = 6
SWEP.BleedMultiplier = 1.3
SWEP.AttackHit = "physics/wood/wood_panel_impact_hard1.wav"
SWEP.AttackHitFlesh = "snd_jack_hmcd_knifestab.wav"
SWEP.DeploySnd = "physics/wood/wood_plank_impact_soft1.wav"

SWEP.CustomAttack2 = false
function SWEP:CanSecondaryAttack() return false end

-- no two look the same (from its number: the same one for everybody)
function SWEP:Initialize()
	local look = LOOKS[self:EntIndex() % #LOOKS + 1]
	self.WorldModel, self.WorldModelExchange = look, look
	local base = baseclass.Get("weapon_hg_glassshard")
	if base.Initialize then base.Initialize(self) end
end

function SWEP:PrimaryAttackAdd(ent, trace)
	if CLIENT or self.broken then return end
	self.broken = true
	local owner = self:GetOwner()
	sound.Play("physics/wood/wood_panel_break1.wav", trace.HitPos, 66, math.random(135, 155), 0.7)
	local fx = EffectData()
	fx:SetOrigin(trace.HitPos)
	fx:SetNormal(-trace.Normal)
	fx:SetScale(0.35)
	util.Effect("hg_branch_burst", fx, true, true)
	if IsValid(owner) then
		if owner.organism then hg.organism.AddWoundManual(owner, 9, vector_origin, angle_zero, "ValveBiped.Bip01_R_Hand", CurTime() + 1200) end
		if owner.Notify then owner:Notify("The splinter went into my own hand as well!", 15) end
		if owner:IsPlayer() then owner:SelectWeapon("weapon_hands_sh") end
	end
	timer.Simple(0, function() if IsValid(self) then self:Remove() end end)
end