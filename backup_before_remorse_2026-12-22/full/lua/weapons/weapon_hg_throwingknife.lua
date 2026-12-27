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

function SWEP:DrawWorldModel()
	self.model = IsValid(self.model) and self.model or ClientsideModel(self.WorldModel)
	local WorldModel = self.model
	local owner = self:GetOwner()
	WorldModel:SetNoDraw(true)
	WorldModel:SetModelScale(self.ModelScale)
	if IsValid(owner) then
		local offsetVec = self.offsetVec
		local offsetAng = self.offsetAng
		local boneid = owner:LookupBone("ValveBiped.Bip01_R_Hand")
		if not boneid then return end
		local matrix = owner:GetBoneMatrix(boneid)
		if not matrix then return end
		local newPos, newAng = LocalToWorld(offsetVec, offsetAng, matrix:GetTranslation(), matrix:GetAngles())
		WorldModel:SetPos(newPos)
		WorldModel:SetAngles(newAng)
		WorldModel:SetupBones()
	else
		WorldModel:SetPos(self:GetPos())
		WorldModel:SetAngles(self:GetAngles())
	end
	if not self:GetNWBool("PlacedLOVUSHKA",false) then
		WorldModel:DrawModel()
	end

	if self.lefthandmodel then
		self.model2 = IsValid(self.model2) and self.model2 or ClientsideModel(self.lefthandmodel)
		local WorldModel = self.model2
		local owner = self:GetOwner()
		WorldModel:SetNoDraw(true)
		WorldModel:SetModelScale(1)
		if IsValid(owner) then
			local offsetVec = self.offsetVec2
			local offsetAng = self.offsetAng2
			local boneid = owner:LookupBone("ValveBiped.Bip01_L_Hand")
			if not boneid then return end
			local matrix = owner:GetBoneMatrix(boneid)
			if not matrix then return end
			local newPos, newAng = LocalToWorld(offsetVec, offsetAng, matrix:GetTranslation(), matrix:GetAngles())
			WorldModel:SetPos(newPos)
			WorldModel:SetAngles(newAng)
			WorldModel:SetupBones()
		else
			WorldModel:SetPos(self:GetPos())
			WorldModel:SetAngles(self:GetAngles())
			WorldModel:DrawModel()
		end
	
		if IsValid(owner.FakeRagdoll) or not IsValid(owner) or (IsValid(owner:GetActiveWeapon()) and owner:GetActiveWeapon() ~= self) then return end
		WorldModel:DrawModel()
	end
end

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

function SWEP:Animation()
	self:SetHold(self.HoldType)

	-- Pose every owner on both realms: the server networks the pose to everyone,
	-- and clients apply it locally to other players (like every other weapon).
	local owner = self:GetOwner()
	if not IsValid(owner) or owner:GetActiveWeapon() ~= self then return end

	self:BoneSet("r_upperarm", Vector(0,0,0), Angle(-90,0,-60))

	if self.startedattack then
		local animpos = math.max((self.startedattack + 0.5) - CurTime(),0) * 2
		
		self:BoneSet("l_upperarm", Vector(0,0,0), Angle(-90 * animpos,-60 * animpos,0))
		self:BoneSet("r_upperarm", Vector(0,0,0), Angle(-20 * animpos,-40 * animpos,0))
	end

	if self.starthold then
		local animpos = math.max((self.starthold + 0.5) - CurTime(),0) * 2

		self:BoneSet("r_finger0", Vector(0,0,0), Angle(70 * animpos,-10 * animpos,0))
		--self:BoneSet("r_hand", Vector(0,0,0), Angle(20 * animpos,0,0))
	end
end

function SWEP:SetHold(value)
	self:SetWeaponHoldType(value)
	self:SetHoldType(value)
	self.holdtype = value
end

function SWEP:PrimaryAttack()
	if CLIENT then return end
	local ply = self:GetOwner()
	if not IsValid(ply) or not ply:Alive() then return end
	if self.hgNextThrow and self.hgNextThrow > CurTime() then return end

	-- NPCs keep the instant throw; players get a short wind-up so the arm and
	-- body animation can actually play before the blade leaves the hand.
	if not ply:IsPlayer() then
		self:ReleaseThrow(ply)
		return
	end

	self.hgNextThrow = CurTime() + 1
	self.startedattack = CurTime()
	hg.SendHatchetThrowGesture(ply)

	-- The arm swing pose runs over 0.5s; release at the midpoint so the knife
	-- leaves the hand while the arm is still swinging through.
	timer.Simple(0.28, function()
		if not IsValid(self) then return end
		if not IsValid(ply) or not ply:Alive() then
			self:Remove()
			return
		end
		self:ReleaseThrow(ply)
	end)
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