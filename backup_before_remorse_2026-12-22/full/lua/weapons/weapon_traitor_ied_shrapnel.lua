if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_base"
SWEP.PrintName = "Better Ied"
SWEP.Instructions = "A handmade C4 explosive packed with bolts, nuts, scraps and metal junk and put in a small cardboard box. The detonator is an old nokia phone. The casing is packed with shrapnel, so it always explodes with deadly fragments. It cant be planted into objects. RMB to place the bomb. LMB to activate it after it's placed."
SWEP.Category = "Weapons - Explosive"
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
SWEP.HoldType = "normal"
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/wep_jack_hmcd_ied")
	SWEP.IconOverride = "vgui/wep_jack_hmcd_ied"
	SWEP.BounceWeaponIcon = false
end

SWEP.Weight = 0
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.Slot = 4
SWEP.SlotPos = 3
SWEP.WorkWithFake = true
SWEP.offsetVec = Vector(3, -3, 0)
SWEP.offsetAng = Angle(0, 0, 0)
SWEP.ModelScale = 0.4

SWEP.traceLen = 5

function SWEP:SetupDataTables()

	self:NetworkVar( "Bool", 0, "Planted" )
	if SERVER then
		self:SetPlanted(false)
	end
end

if SERVER then
	function SWEP:OnRemove() end
end

SWEP.ViewModel = ""

function SWEP:DrawWorldModel()
	if not IsValid(self:GetOwner()) then
		self:DrawWorldModel2()
	end
end

function SWEP:DrawWorldModel2()
	self.model = IsValid(self.model) and self.model or ClientsideModel(self.WorldModel)
	local WorldModel = self.model
	local owner = self:GetOwner()
	WorldModel:SetNoDraw(true)
	WorldModel:SetModelScale(self.ModelScale or 1)
	local renderGuy = hg.GetCurrentCharacter(owner)
	if IsValid(owner) then
		local offsetVec = self.offsetVec
		local offsetAng = self.offsetAng

		local boneid = renderGuy:LookupBone("ValveBiped.Bip01_R_Hand")
		if not boneid then return end
		local matrix = renderGuy:GetBoneMatrix(boneid)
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

function SWEP:SetHold(value)
	self:SetWeaponHoldType(value)
	self:SetHoldType(value)
	self.holdtype = value
end

function SWEP:Think()
	self:SetHold(self.HoldType)
end

function SWEP:GetEyeTrace()
	return hg.eyeTrace(self:GetOwner())
end

SWEP.BlastDis = 12
SWEP.BlastDamage = 350
-- Shrapnel IED: it always bursts into fragments, even when placed on the ground.
-- Tune these three values if you want more/less shrapnel.
SWEP.Fragmentation = 450
SWEP.ShrapnelDamage = 35
SWEP.ShrapnelDistance = 850
SWEP.KABOOM = false

SWEP.SoundFar = {"iedins/ied_detonate_dist_01.wav","ied/ied_detonate_dist_02.wav","ied/ied_detonate_dist_03.wav"}
SWEP.Sound = {"ied/ied_detonate_01.wav", "ied/ied_detonate_02.wav", "ied/ied_detonate_03.wav"}
SWEP.SoundWater = "iedins/water/ied_water_detonate_01.wav"

if CLIENT then
	local colWhite = Color(255, 255, 255, 255)
	local lerpthing = 0
	function SWEP:DrawHUD()
		if GetViewEntity() ~= LocalPlayer() then return end
		if LocalPlayer():InVehicle() then return end
		local tr = self:GetEyeTrace()

		if not tr then return end
		local toScreen = tr.HitPos:ToScreen()
		local Size = math.max(math.min(1 - (tr and tr.Fraction or 0), 1), 0.1)
		local x, y = tr.HitPos:ToScreen().x, tr.HitPos:ToScreen().y
	
		lerpthing = Lerp(0.1, lerpthing, tr.Hit and 1 or 0)
		colWhite.a = 255 * Size * lerpthing
		surface.SetDrawColor(colWhite)
		surface.DrawRect(x - 25 * lerpthing * 0.1, y - 2.5, 50 * lerpthing * 0.1, 5)
		surface.DrawRect(x - 2.5, y - 25 * lerpthing * 0.1, 5, 50 * lerpthing * 0.1)

		if self:GetPlanted() then
			local xrand,yrand = math.random(-1,1),math.random(-1,1)
			draw.SimpleText( "LMB to explode.", "HomigradFontMedium", toScreen.x + 2 + xrand, toScreen.y + 26 + yrand, color_black, TEXT_ALIGN_CENTER )
			draw.SimpleText( "LMB to explode.", "HomigradFontMedium", toScreen.x + xrand, toScreen.y + 25 + yrand, color_red, TEXT_ALIGN_CENTER )
		elseif IsValid(tr.Entity) and not tr.Entity:IsPlayer() and not tr.Entity:IsRagdoll() then
			local min, max = tr.Entity:GetModelBounds()
			local minmaxs = (max - min)
			local size = minmaxs[1] + minmaxs[2] + minmaxs[3]
			if size <= 15 then return end

			draw.SimpleText( "cannot plant in object", "HomigradFont", toScreen.x + 3, toScreen.y + 27, color_black, TEXT_ALIGN_CENTER )
			draw.SimpleText( "cannot plant in object", "HomigradFont", toScreen.x, toScreen.y + 25, color_white, TEXT_ALIGN_CENTER )
		end
	end
end

function hg.ExplosionDisorientation(enta, tinnitus, disorientation)
	enta.organism.owner:AddTinnitus(tinnitus)
	enta.organism.disorientation = enta.organism.disorientation + (disorientation)

	net.Start("organism_send") // отправляем только дизориентацию (чтобы не нагружать нет), и сразу
	local tbl = {}
	tbl.disorientation = enta.organism.disorientation
	tbl.shock = enta.organism.shock
	tbl.owner = enta.organism.owner
	net.WriteTable(tbl)
	net.WriteBool(true)
	net.WriteBool(false)
	net.WriteBool(false)
	net.WriteBool(true) // вот эта шняга отвечает за то чтобы оно просто мерджнуло и всё
	net.Send(enta.organism.owner)
end

function SWEP:CreateFake() end

local function ExplodeTheItem(self,ent)
	if not IsValid(ent) then self:Remove() return end

	local ent = ent

	local EntPos = ent:GetPos() + ent:OBBCenter()
	self.KABOOM = true
	local BlastDamage = self.BlastDamage
	local BlastDis = self.BlastDis
	local owner = self:GetOwner()
	local attacker = IsValid(owner) and owner or ent
	ent:EmitSound("nokia.mp3",55,100,1,CHAN_AUTO)
	timer.Simple(0.4,function()
		if not IsValid(ent) then return end
		timer.Simple(0.1,function()
			net.Start("projectileFarSound")
				net.WriteString(self.Sound[math.random(#self.Sound)])
				net.WriteString(self.SoundFar[math.random(#self.SoundFar)])
				net.WriteVector(EntPos)
				net.WriteEntity(ent)
				net.WriteBool(ent:WaterLevel() > 0)
				net.WriteString(self.SoundWater)
			net.Broadcast()

			if self:WaterLevel() == 0 then
				ParticleEffect("pcf_jack_groundsplode_medium",ent:GetPos(),-vector_up:Angle())
			else
				local effectdata = EffectData()
				effectdata:SetOrigin(ent:GetPos())
				effectdata:SetScale(3)
				effectdata:SetNormal(-ent:GetAngles():Forward())
				util.Effect("eff_jack_genericboom", effectdata)
			end
			hg.ExplosionEffect(EntPos, BlastDis / 0.2, 80)

			local Poof=EffectData()
			Poof:SetOrigin(EntPos)
			Poof:SetScale(1)
			util.Effect("eff_jack_hmcd_shrapnel",Poof,true,true)
		end)

		timer.Simple(0.2,function()
			if not IsValid(ent) then self:Remove() return end
			util.BlastDamage(self, attacker, EntPos, BlastDis / 0.01905, BlastDamage * 0.1) -- эта функция полное говно кстати. бьет сковзь любые пропы...
			
			local dis = BlastDis / 0.01905
			local disorientation_dis = 10 / 0.01905  
			for _, enta in ipairs(ents.FindInSphere(EntPos, disorientation_dis)) do
				local tracePos = enta:IsPlayer() and (enta:GetPos() + enta:OBBCenter()) or enta:GetPos()
				local tr = hg.ExplosionTrace(EntPos, tracePos, {ent})

				local phys = enta:GetPhysicsObject()
				local force = (enta:GetPos() - EntPos)
				local len = force:Length()
				force:Div(len)
				local frac = math.Clamp((disorientation_dis - len) / disorientation_dis, 0.1, 1)  
				local physics_frac = math.Clamp((dis - len) / dis, 0.5, 1)  
				local forceadd = force * physics_frac * 50000  

				if enta.organism then
					local behindwall = tr.Entity != enta and tr.MatType != MAT_GLASS
					if IsValid(enta.organism.owner) and enta.organism.owner:IsPlayer() and not behindwall then
						hg.ExplosionDisorientation(enta, 5 * frac * 1.5, 6 * frac * 1.5)
						hg.RunZManipAnim(enta.organism.owner, "shieldexplosion")
					end
				end

				if len > dis then continue end
				if tr.Entity != enta then 					
					if IsValid(phys) then
						phys:ApplyForceCenter((forceadd/20) + vector_up * math.random(500,550))
					end

					continue
				end

				if enta:IsPlayer() then
					hg.AddForceRag(enta, 0, forceadd * 0.5, 0.5)
					hg.AddForceRag(enta, 1, forceadd * 0.5, 0.5)

					hg.LightStunPlayer(enta)
				end

				if not IsValid(phys) then continue end
				phys:ApplyForceCenter(forceadd)
			end

			--hgWreckBuildings(ent, EntPos, BlastDamage / 400, BlastDis/8, false)
			hgBlastDoors(ent, EntPos, BlastDamage / 400, BlastDis/8, false)
			util.ScreenShake( EntPos, 45, 225, 2.5, 3000 )

			local co = coroutine.create(function()
				local LastShrapnel = SysTime()
				local fragCount = self.Fragmentation or 300
				local fragDamage = self.ShrapnelDamage or (BlastDamage * 0.1)
				local fragDistance = self.ShrapnelDistance or 400

				for i = 1, fragCount do
					LastShrapnel = SysTime()
					if not IsValid(ent) then return end

					local dir = VectorRand(-1,1):GetNormalized()

					local bullet = {}
					bullet.Dir = dir
					bullet.Src = EntPos
					bullet.Force = 0.01
					bullet.Damage = fragDamage
					bullet.AmmoType = "Metal Debris"
					bullet.Attacker = attacker
					bullet.Distance = fragDistance
					bullet.DisableLagComp = true
					bullet.Filter = {ent}
					bullet.Penetration = 4
					ent:FireLuaBullets(bullet, true)

					LastShrapnel = SysTime() - LastShrapnel

					if LastShrapnel > 0.001 then
						coroutine.yield()
					end
				end

				ent.ShrapnelDone = true
			end)

			coroutine.resume(co)

			local index = ent:EntIndex()

			if IsValid(self) then
				self:Remove()
			end

			timer.Create("IEDShrapnelCheck_" .. index, 0, 0, function()
				if not IsValid(ent) then
					timer.Remove("IEDShrapnelCheck_" .. index)
					return
				end

				coroutine.resume(co)
				if ent.ShrapnelDone then
					ent:Remove()
					timer.Remove("IEDShrapnelCheck_" .. index)
				end
			end)
		end)
	end)
end

function SWEP:CanSecondaryAttack()
	local owner = self:GetOwner()
	if not IsValid(owner) then return false end

	local character = hg.GetCurrentCharacter(owner)
	return IsValid(character) and not character:IsRagdoll()
end

function SWEP:SecondaryAttack(calledFrom)
	if SERVER then
		if not calledFrom then
			if not self:CanSecondaryAttack() then
				return
			end
		end
		if not self.Planted then
			local Owner = self:GetOwner()
			local Tr = self:GetEyeTrace()

			local bomb = ents.Create("prop_physics")
			bomb:SetModel("models/props_junk/cardboard_jox004a.mdl")
			bomb:SetPos(Tr.HitPos + Tr.HitNormal * 4)
			bomb:SetModelScale(0.4)
			bomb:Spawn()
			bomb:Activate()

			if IsValid(bomb:GetPhysicsObject()) then
				bomb:GetPhysicsObject():SetMass(20)
			end

			self.Planted = true
			self.HaveTheBomb = bomb

			self.WorldModel = "models/saraphines/insurgency explosives/ied/insurgency_ied_phone.mdl"

			net.Start("ied_shrapnel_have_the_bomb")
			net.WriteEntity(self)
			net.Broadcast()

			Owner:EmitSound("snd_jack_hmcd_bombrig.wav",60,100,1,CHAN_AUTO)
			self.nextattackhuy = CurTime() + 2
			self:SetPlanted(true)
		end
	end
end

function SWEP:Initialize()
	self:SetHold(self.HoldType)
	self.Planted = false
	self.HaveTheBomb = false
	self.WorldModel = "models/props_junk/cardboard_jox004a.mdl"
end

if CLIENT then
	net.Receive("ied_shrapnel_have_the_bomb",function(len)
		local self = net.ReadEntity()
		if not IsValid(self) then return end

		self.WorldModel = "models/saraphines/insurgency explosives/ied/insurgency_ied_phone.mdl"
		if IsValid(self.model) then
			self.model:Remove()
			self.model = nil
		end
		self.model = ClientsideModel(self.WorldModel or "models/saraphines/insurgency explosives/ied/insurgency_ied_phone.mdl")
		self.model:SetSkin(1)
		self.offsetVec = Vector(5, 0.5, -15)
		self.offsetAng = Angle(0, 70, 180)
		self.ModelScale = 1
	end)

	function SWEP:PrimaryAttack()
	end
end

if SERVER then
	util.AddNetworkString("ied_shrapnel_have_the_bomb")
	SWEP.nextattackhuy = 0
	SWEP.PlantedOnSelf = false

	function SWEP:PrimaryAttack()
		self:AttackHuy()
	end

	function SWEP:AttackHuy()
		if not (self.Planted or self.HaveTheBomb or self.PlantedOnSelf) then
			local Owner = self:GetOwner()
			local character = IsValid(Owner) and hg.GetCurrentCharacter(Owner)

			if IsValid(character) and character:IsRagdoll() then
				self:SecondaryAttack(true)
				return
			end
		end

		if (self.nextattackhuy or 0) <= CurTime() and (self.Planted or self.HaveTheBomb or self.PlantedOnSelf) and not self.KABOOM then
			if self.PlantedOnSelf then
				ExplodeTheItem(self, self:GetOwner())
			else
				ExplodeTheItem(self, self.HaveTheBomb)
			end
			self:EmitSound("keypad"..math.random(1,3)..".mp3",55)
			self.HaveTheBomb = nil
		end
	end
end
