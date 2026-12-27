if SERVER then AddCSLuaFile() end
SWEP.PrintName = "Throwing Knife"
SWEP.Category = "ZCity Other"
SWEP.Instructions = "A sharp handcrafted knife suitable for throwing."
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Wait = 1
SWEP.Primary.Next = 0
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = "none"
SWEP.HoldType = "grenade"
SWEP.ViewModel = ""
SWEP.WorldModel = "models/weapons/fc5/throwingknife.mdl"

SWEP.ScrappersSlot = "Other"

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/fc5_tk")
	SWEP.IconOverride = "vgui/fc5_tk"
	SWEP.BounceWeaponIcon = false
end

SWEP.Weight = 0
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.Slot = 2
SWEP.SlotPos = 1

function SWEP:GetEyeTrace()
	return hg.eyeTrace(self:GetOwner())
end

SWEP.offsetVec = Vector(3.3,-1,1)
SWEP.offsetAng = Angle(180, 0, 0)
SWEP.ModelScale = 1

function SWEP:Initialize()
	self:SetHold(self.HoldType)
	hg.weapons2 = hg.weapons2 or {}
	hg.weapons2[self] = true
	self.count = 1
end

local bone, name
function SWEP:BoneSet(layerID, lookup_name, vec, ang)
	hg.bone.Set(self:GetOwner(), layerID, lookup_name, vec, ang)
end

function SWEP:BoneGet(lookup_name)
	return hg.bone.Get(self:GetOwner(), lookup_name)
end

function SWEP:SetHold(value)
	self:SetWeaponHoldType(value)
	self:SetHoldType(value)
	self.holdtype = value
end

function SWEP:ReleaseThrow(ply)
	if not IsValid(ply) or not ply:Alive() then
		if IsValid(self) then self:Remove() end
		return
	end

	local ent = ents.Create("ent_throwable")
	ent.WorldModel = "models/weapons/fc5/throwingknife.mdl"
	ent:SetPos(select(1, hg.eye(ply,60,hg.GetCurrentCharacter(ply))) - ply:GetAimVector() * 2)
	ent:SetAngles(ply:EyeAngles())
	ent.PointFirst = true
	ent.mass = 0.45
	ent.MaxSpeed = 1900
	ent.dragcoef = 0.02
	ent.knockback = 450
	ent:Spawn()
	ent.wep = self:GetClass()
	ent.owner = ply
	ent.localshit = Vector(0,0,0)
	ent.poisoned2 = self.poisoned2
	ent.damage = 25
	ent.AttackHitFlesh = "snd_jack_hmcd_knifestab.wav"
	ent.AttackHit = "snd_jack_hmcd_knifehit.wav"
	ent.dont_account_for_placement = true
	local phys = ent:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetVelocity(ply:GetAimVector() * ent.MaxSpeed)
		phys:SetAngleVelocity(Vector(0, 0, 0))
		if ent.UpdatePointFirst then ent:UpdatePointFirst() end
	end
	ply:EmitSound("weapons/knife/knife_slash1.wav",50,math.random(95,105))
	self:ClearThrowBones(ply)
	ply:SelectWeapon("weapon_hands_sh")
	self:Remove()
end

-- The throw pose lives on the default bone layer. Zeroing it hands the arm
-- back to the animation; without this the raised arm stuck after the weapon
-- was removed.
function SWEP:ClearThrowBones(ply)
	ply = IsValid(ply) and ply or self:GetOwner()
	if not IsValid(ply) or not hg.bone or not hg.bone.Set then return end

	hg.bone.Set(ply, "r_upperarm", vector_origin, angle_zero)
	hg.bone.Set(ply, "l_upperarm", vector_origin, angle_zero)
end

function SWEP:OnRemove()
	self:ClearThrowBones()
end

function SWEP:SecondaryAttack()
end

-- how it is held and thrown (homigrad/sh_small_throw.lua)
hg.SmallThrow(SWEP, { fingers = { -30, -48, -26 } })
