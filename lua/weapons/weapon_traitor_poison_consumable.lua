--\\
--; https://ru.wikipedia.org/wiki/%D0%A6%D0%B8%D0%B0%D0%BD%D0%B8%D0%B4_%D0%BA%D0%B0%D0%BB%D0%B8%D1%8F
--; При больших дозах или поступлении яда натощак потеря сознания и смерть пострадавшего наступает практически мгновенно 
--; (отравленные мгновенно падают замертво) или через несколько секунд после мучительного удушья, судорог, которые часто сопровождаются пронзительными 
--; криками (иногда до хрипоты) и чрезвычайно сильным расширением зрачков.
--; Нейтрализуется от глюкозы и сам по себе т.к. нестабилен
--//

if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_base"
SWEP.PrintName = "Cyanide Capsule"
SWEP.InstructionsBasic = "Potassium cyanide powder in a capsule\nToxic (time to incapacitation ~90 seconds from 140mg)\nSugary drinks will decompose KCN upon consumption\nNOT to be mixed with food or applied to bandages, you don't want to kill anyone with it do you?\nLMB on somebody unconscious: pull their head back and empty all of it into their mouth. They foam, seize, and die or never wake up again."	--; TODO Mansion tea cup
SWEP.Instructions = SWEP.InstructionsBasic
SWEP.Category = "ZCity Other"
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
SWEP.ViewModel = ""
SWEP.WorldModel = "models/weapons/tfa_ins2/upgrades/phy_optic_eotech.mdl"
SWEP.Model = "models/Items/Flare.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/wep_jack_hmcd_poisonpowder")
	SWEP.IconOverride = "vgui/wep_jack_hmcd_poisonpowder"
	SWEP.BounceWeaponIcon = false
end

SWEP.Weight = 0
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.Slot = 3
SWEP.SlotPos = 4
SWEP.WorkWithFake = false
SWEP.offsetVec = Vector(5, -1.5, -0.6)
SWEP.offsetAng = Angle(0, 60, 90)
SWEP.ModelScale = 0.3

if SERVER then
	function SWEP:OnRemove() end
end

function SWEP:SetupDataTables()
	self:NetworkVar("Int", 0, "UsesLeft")
end

function SWEP:Initialize()
	self:SetHold(self.HoldType)
	
	if(SERVER)then
		self:SetUsesLeft(5)
	end
	
	self:MarkupUpdate()
end

function SWEP:MarkupUpdate()
	if(self:GetUsesLeft() == 0)then
		self.Instructions = self.InstructionsBasic .. "\n\nIt's empty."
		self.InfoMarkup = nil
	else
		self.Instructions = self.InstructionsBasic .. "\n\n" .. self:GetUsesLeft() * 140 .. " mg left"
		self.InfoMarkup = nil
	end
end

local mat, clr = "debug/env_cubemap_model", Color(185, 180, 180)
function SWEP:DrawWorldModel()
	self.model = IsValid(self.model) and self.model or ClientsideModel(self.Model)
	local WorldModel = self.model
	local owner = self:GetOwner()
	-- (being poured into somebody: homigrad/sh_poison_feed.lua draws it)
	if self.hgSpent or IsValid(owner) and hg.Fed and hg.Fed.Draws and hg.Fed.Draws(owner) then return end
	WorldModel:SetNoDraw(true)
	WorldModel:SetModelScale(self.ModelScale or 1)
	if IsValid(owner) then
		local offsetVec = self.offsetVec
		local offsetAng = self.offsetAng
		local boneid = owner:LookupBone(((owner.organism and owner.organism.rarmamputated) or (owner.zmanipstart ~= nil and owner.zmanipseq == "interact" and not owner.organism.larmamputated)) and "ValveBiped.Bip01_L_Hand" or "ValveBiped.Bip01_R_Hand")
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
	WorldModel:SetMaterial(mat)
	WorldModel:SetColor(clr)

	WorldModel:DrawModel()
end

function SWEP:SetHold(value)
	self:SetWeaponHoldType(value)
	self:SetHoldType(value)
	self.holdtype = value
end

function SWEP:Think()
	self:SetHold(self.HoldType)
	
	if(CLIENT)then
		self:MarkupUpdate()
	end
end

SWEP.traceLen = 5

function SWEP:GetEyeTrace()
	return hg.eyeTrace(self:GetOwner())
end

local poisonable_entities = {
	["weapon_bigconsumable"] = true,
	["weapon_smallconsumable"] = true,
	["weapon_bandage_sh"] = true,
	["weapon_painkillers"] = true,
	["weapon_betablock"] = true,
	["weapon_hg_beer"] = true,
	["weapon_hg_wine"] = true,
	["weapon_hg_whiskey"] = true,
	["weapon_hg_cigs"] = true,
}

if CLIENT then
	function SWEP:DrawHUD()
		if not hg.PoisonLook or LocalPlayer().hgCraft then return end
		local person = hg.Fed and hg.Fed.Person and hg.Fed.Person(LocalPlayer())
		local who = person and self:GetUsesLeft() > 0 and hg.Fed.Target(LocalPlayer())
		if who then
			hg.PoisonLook(self, { ent = hg.GetCurrentCharacter(who), tag = "Potassium cyanide", verb = "Empty it into their mouth",
				note = "Uses up the whole capsule", uses = self:GetUsesLeft(), maxUses = 5 })
			return
		end
		local tr = self:GetEyeTrace()
		local ent = tr and IsValid(tr.Entity) and self:CanPoison(tr.Entity) and tr.Entity or nil
		hg.PoisonLook(self, { ent = ent, tag = "Potassium cyanide", verb = "Pour a dose in",
			note = "Slow: about a minute and a half per dose", uses = self:GetUsesLeft(), maxUses = 5,
			idle = person and "They have to be unconscious" or "Look at food, drink, medicine or somebody unconscious" })
	end
end

function SWEP:CanPoison(ent)
	if(poisonable_entities[ent:GetClass()])then
		return true
	end
	
	return false
end

function SWEP:DoPoison(ent)
	local owner = self:GetOwner()

	ent.ConsumePoisoned_KCN = (ent.ConsumePoisoned_KCN or 0) + 1
	
	if hg.PoisonDone then
		hg.PoisonDone(owner, ent, ent.ConsumePoisoned_KCN > 1 and (ent.ConsumePoisoned_KCN .. " doses of cyanide in it") or "Laced with cyanide")
	end

	self:SetUsesLeft(math.max(self:GetUsesLeft() - 1, 0))
end

--\\Chemical resistance
function DegradeChemicalsOfPlayer(ply)
	ply.PassiveAbility_ChemicalAccumulation = ply.PassiveAbility_ChemicalAccumulation or {}
	
	for chemical_name, amt in pairs(ply.PassiveAbility_ChemicalAccumulation) do
		ply.PassiveAbility_ChemicalAccumulation[chemical_name] = math.max(amt - FrameTime() * (chemical_degrade_speeds[chemical_name] or 1), 0)
	end
end

function CleanChemicalsOfPlayer(ply)
	ply.PassiveAbility_ChemicalAccumulation = {}
end

function GetChemicalOfPlayer(ply, chemical_name)
	ply.PassiveAbility_ChemicalAccumulation = ply.PassiveAbility_ChemicalAccumulation or {}
	ply.PassiveAbility_ChemicalAccumulation[chemical_name] = (ply.PassiveAbility_ChemicalAccumulation[chemical_name] or 0)
	
	return ply.PassiveAbility_ChemicalAccumulation[chemical_name]
end

function SetChemicalToPlayer(ply, chemical_name, amt)
	amt = amt or 1
	ply.PassiveAbility_ChemicalAccumulation = ply.PassiveAbility_ChemicalAccumulation or {}
	ply.PassiveAbility_ChemicalAccumulation[chemical_name] = amt
end

function AddChemicalToPlayer(ply, chemical_name, amt)
	amt = amt or 1
	ply.PassiveAbility_ChemicalAccumulation = ply.PassiveAbility_ChemicalAccumulation or {}
	ply.PassiveAbility_ChemicalAccumulation[chemical_name] = (ply.PassiveAbility_ChemicalAccumulation[chemical_name] or 0) + amt
	
	return ply.PassiveAbility_ChemicalAccumulation[chemical_name]
end
--//

if(SERVER)then
    hook.Add("Org Clear", "RemovePoison_KCN", function(org)
        org.Poison_KCN = nil
    end)

	hook.Add("Org Think", "Poison_KCN",function(owner, org, timeValue)
		if not owner:IsPlayer() or not owner:Alive() then return end
		if((not org.Poison_KCN) or (not org.alive))then return end
		
		local poison = org.Poison_KCN
		local poison_start_time = poison.StartTime
		local poison_potency = poison.Potency or 1
		
		if((poison_start_time + (20 / poison_potency)) < CurTime() and (!poison.NextNotification1 or poison.NextNotification1 <= CurTime()))then
			poison.NextNotification1 = CurTime() + math.max(5 / poison_potency, 1)
			
			if not org.otrub then org.owner:EmitSound((ThatPlyIsFemale(org.owner) and "vo/npc/female01/moan0"..math.random(5)..".wav" ) or "vo/npc/male01/moan0"..math.random(5)..".wav") end
		end
		
		if((poison_start_time + (22 / poison_potency)) < CurTime())then
			org.stamina[1] = math.min(org.stamina[1], 50 / poison_potency)
			org.o2[1] = math.min(org.o2[1], org.o2.range / poison_potency)
			org.disorientation = math.max(org.disorientation, 10 * poison_potency)
			//org.pulse = math.max(org.pulse, 120 + 10 * poison_potency)
		end

		if((poison_start_time + (90 / poison_potency)) < CurTime())then
			-- org.o2[1] = math.max(org.o2[1] - (poison_potency - 1) * 5, 5)
        	org.o2.regen = 0
		end
	end)
end

-- down on the knees beside them (hg.BodyDip in homigrad/cl_item_hands.lua; the rest of the body: hg.Craft.Body)
function SWEP:FracBody()
	if hg.Fed and hg.Fed.Kneels and hg.Fed.Kneels(self:GetOwner()) then return 0, 0, 0 end
	self.hgKneel = 0
end

function SWEP:SecondaryAttack()
end

function SWEP:PrimaryAttack()
	if self:GetNextPrimaryFire() > CurTime() then return end
	if SERVER then
		if(self:GetUsesLeft() == 0)then
			self:GetOwner():ChatPrint("The capsule is empty.")
			self:SetNextPrimaryFire(CurTime() + 0.8)

			return
		end

		-- somebody out cold in front of you: straight into the mouth (homigrad/sh_poison_feed.lua)
		local who = hg.Fed and hg.Fed.Person and hg.Fed.Person(self:GetOwner())
		if who and hg.Fed.Begin(self, who) then
			self:SetNextPrimaryFire(CurTime() + 0.3)

			return
		end

		local tr = self:GetEyeTrace()

		if(IsValid(tr.Entity) and self:CanPoison(tr.Entity))then
			-- (the hand goes over it first, homigrad/sh_frac_drugs.lua)
			local ent = tr.Entity
			hg.Drugs.PourStart(self, ent, function() self:DoPoison(ent) end)
			self:SetNextPrimaryFire(CurTime() + 0.2)
		end
	end
end

function SWEP:Reload()
end
