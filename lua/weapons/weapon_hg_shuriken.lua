if SERVER then AddCSLuaFile() end
SWEP.PrintName = "Shuriken"
SWEP.Category = "ZCity Other"
SWEP.Instructions = "Shuriken, also called throwing stars, or ninja stars, are a Japanese concealed weapon used by samurai or ninja or in martial arts as a hidden dagger to distract or misdirect."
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
SWEP.WorldModel = "models/jaanus/shuriken_small.mdl"

SWEP.ScrappersSlot = "Other"

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/wep_jack_hmcd_shuriken")
	SWEP.IconOverride = "vgui/wep_jack_hmcd_shuriken"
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

SWEP.offsetVec = Vector(4,-3,1)
SWEP.offsetAng = Angle(90, 0, 0)
SWEP.ModelScale = 1

function SWEP:Initialize()
	self:SetHold(self.HoldType)

	if self:GetOwner():IsNPC() then
		self.HoldType = "melee"
		self:SetHold(self.HoldType)
	end
	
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

local veczero = Vector(0, 0, 0)
function SWEP:ReleaseThrow(ply)
	if not IsValid(ply) or not ply:Alive() then
		if IsValid(self) then self:Remove() end
		return
	end

	local ent = ents.Create("ent_throwable")
	if not ply:IsNPC() then
		ent:SetPos(select(1, hg.eye(ply,60,hg.GetCurrentCharacter(ply))) - ply:GetAimVector() * 2)
	else
		ent:SetPos(ply:EyePos() + ply:EyeAngles():Forward() * 2)
	end

	ent:SetAngles(ply:EyeAngles())
	ent:Spawn()
	ent.wep = self:GetClass()
	ent.owner = ply
	ent.localshit = veczero
	ent.poisoned2 = self.poisoned2

	if self.bombowner then
		ent.bombowner = self.bombowner
		ent.bombowner.HaveTheBomb = ent
	end

	ent.damage = 15
	ent.AttackHitFlesh = "snd_jack_hmcd_knifestab.wav"
	ent.AttackHit = "snd_jack_hmcd_knifehit.wav"
	ent.dont_account_for_placement = true
	local phys = ent:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetVelocity(ply:GetAimVector() * ent.MaxSpeed)
		phys:AddAngleVelocity(Vector(0,0, -ent.MaxSpeed) )
	end
	ply:EmitSound("weapons/knife/knife_slash1.wav",50,math.random(95,105))

	if not ply:IsNPC() then
		self:ClearThrowBones(ply)
		ply:SelectWeapon("weapon_hands_sh")
		self:Remove()
	end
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

function SWEP:Deploy()
	self.BaseClass.Deploy(self)

	if !IsFirstTimePredicted() then return end

	self.cooldowndeploy = CurTime() + 1
end

function SWEP:SecondaryAttack()
end

function SWEP:CanBePickedUpByNPCs()
	return true -- why not lol
end

function SWEP:GetNPCRestTimes()
	return 0.5, 1
end

-- how it is held and thrown (homigrad/sh_small_throw.lua)
hg.SmallThrow(SWEP, { fingers = { -26, -40, -24 } })
