if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_bigconsumable"
SWEP.PrintName = "Pluvushka"
SWEP.Instructions = "PluvTown's Coolest. Best looking fluff ever. Edible."
SWEP.Category = "ZCity Other"
SWEP.Spawnable = true
SWEP.Primary.Wait = 1
SWEP.Primary.Next = 0
SWEP.HoldType = "slam"
SWEP.ViewModel = ""
SWEP.WorldModel = "models/props/pluv.mdl"
if CLIENT then
	SWEP.WepSelectIcon = Material("pluv/pluv.png")
	SWEP.IconOverride = "pluv/pluv.png"
	SWEP.BounceWeaponIcon = true
end
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.Slot = 3
SWEP.SlotPos = 1
SWEP.WorkWithFake = true
SWEP.offsetVec = Vector(4, -2, -1)
SWEP.offsetAng = Angle(0, 0, 180)
SWEP.showstats = false
SWEP.ofsV = Vector(-2,-10,8)
SWEP.ofsA = Angle(90,-90,90)
function SWEP:InitializeAdd()
	self:SetHold(self.HoldType)
	self:SetModel("models/props/pluv.mdl")
	self:SetCurModel("models/props/pluv.mdl")
	self.WorldModel = "models/props/pluv.mdl"
	if SERVER then
		self:PhysicsInit(SOLID_VPHYSICS)
		if IsValid(self:GetPhysicsObject()) then
			self:GetPhysicsObject():Wake()
		end
	end
end
function SWEP:DrawWorldModel2()
	self.model = IsValid(self.model) and self.model or ClientsideModel( self:GetCurModel() )
	self.model:SetNoDraw(true)
	local WorldModel = self.model
	local owner = self:GetOwner()
	
	if not IsValid(WorldModel) then return end
	if WorldModel:GetModel() ~= self:GetCurModel() then WorldModel:Remove() return end
	--WorldModel:SetMaterial("phoenix_storms/gear")
	--WorldModel:SetColor(Color(255, 84, 58))
	WorldModel:SetModelScale(1)
	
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
	
	WorldModel:DrawModel()
end
if SERVER then
	function SWEP:Heal(ent, mode, bone)
		local org = ent.organism
		if not org then return end
		self.Eating = self.Eating or 0
		self.CDEating = self.CDEating or 0
		if self.CDEating > CurTime() then return end
		org.satiety = org.satiety + 0.5
		hg.organism.FeedStamina(org, 2)
		local ply = self:GetOwner()
		ply:ViewPunch(Angle(3,0,0))
		ent:EmitSound("snd_jack_hmcd_eat4.wav", 60, math.random(95, 105))
		self.CDEating = CurTime() + 0.5
		self.Eating = self.Eating + 1
		--self:SetHolding(0.98)
		if self.Eating > 50 then
			self:GetOwner():SelectWeapon("weapon_hands_sh")
			self:Remove()
		end
		return true
	end
end