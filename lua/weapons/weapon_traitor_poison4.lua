if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_base"
SWEP.PrintName = "Curare vial"
SWEP.Instructions = "Curare only becomes active when it contaminates a wound or is introduced directly to the bloodstream; it is not active when ingested orally. This poison causes weakness of the skeletal muscles and, when administered in a sufficient dose, eventual death by asphyxiation due to paralysis of the diaphragm.\n\nNote: one of Dante's favorite weapons."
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
SWEP.WorldModel = "models/props_junk/PopCan01a.mdl"
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/wep_jack_hmcd_poisongoo")
	SWEP.IconOverride = "vgui/wep_jack_hmcd_poisongoo"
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
SWEP.offsetAng = Angle(0, 0, -10)
SWEP.ModelScale = 0.3

if SERVER then
    function SWEP:OnRemove() end
end

local mat = "models/mat_jack_hmcd_armor"
function SWEP:DrawWorldModel()
	self.model = IsValid(self.model) and self.model or ClientsideModel(self.WorldModel)
	local WorldModel = self.model
	local owner = self:GetOwner()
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
		WorldModel:SetMaterial(mat)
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

SWEP.traceLen = 5

function SWEP:GetEyeTrace()
	return hg.eyeTrace( self:GetOwner())
end

local OpenMenu

local whitelist = {
	["weapon_bandage_sh"] = true,
	["weapon_buck200knife"] = true,
	["weapon_hammer"] = true,
	["weapon_hatchet"] = true,
	["weapon_hg_axe"] = true,
	["weapon_hg_bottlebroken"] = true,
	["weapon_hg_crowbar"] = true,
	["weapon_hg_shuriken"] = true,
	["weapon_hg_spear"] = true,
	["weapon_hg_spear_knife"] = true,
	["weapon_hg_spear_pro"] = true,
	["weapon_mannitol"] = true,
	["weapon_medkit_sh"] = true,
	["weapon_melee"] = true,
	["weapon_morphine"] = true,
	["weapon_needle"] = true,
	["weapon_pocketknife"] = true,
	["weapon_sogknife"] = true,
	["weapon_tomahawk"] = true,
	["weapon_adrenaline"] = true,
	["weapon_bloodbag"] = true,
	["weapon_naloxone"] = true,
	--["weapon_tourniquet"] = true,--it doesnt actually touch the wound
	["weapon_bigbandage_sh"] = true,
	["weapon_fentanyl"] = true,
	["weapon_hg_glassshard"] = true,
	["weapon_hg_glassshard_taped"] = true,
	["weapon_hg_machete"] = true,
	["weapon_hg_shovel"] = true,
	-- anything else with an edge or a point that goes in
	["weapon_bayonet"] = true,
	["weapon_kabar"] = true,
	["weapon_kitchenknife"] = true,
	["weapon_scalpel"] = true,
	["weapon_screwdriver"] = true, ["weapon_hg_scissors"] = true,
	["weapon_tridagger"] = true,
	["weapon_drill"] = true,
	["weapon_hatchethmcd"] = true,
	["weapon_hg_cleaver"] = true,
	["weapon_hg_boxcutter"] = true, ["weapon_hg_pushdagger"] = true, ["weapon_hg_swissknife"] = true, ["weapon_hg_sickle"] = true, ["weapon_hg_hookedwrench"] = true,
	["weapon_hg_bottlebroken2"] = true, ["weapon_hg_bottlebroken3"] = true, ["weapon_hg_bottlebroken4"] = true,
	["weapon_hg_beer_broken"] = true, ["weapon_hg_wine_broken"] = true, ["weapon_hg_whiskey_broken"] = true,
	["weapon_hg_crovel"] = true,
	["weapon_hg_crowbar_gordon"] = true,
	["weapon_hg_dragonslayer"] = true,
	["weapon_hg_fireaxe"] = true,
	["weapon_hg_katana"] = true,
	["weapon_hg_kukri"] = true,
	["weapon_hg_mace"] = true,
	["weapon_hg_pickaxe"] = true,
	["weapon_hg_pitchfork"] = true,
	["weapon_hg_razor"] = true,
	["weapon_hg_taiga"] = true,
	["weapon_hg_zweihander"] = true,
	["weapon_hg_throwingknife"] = true,
	["weapon_hg_beartrap"] = true,
	-- injections
	["weapon_heroin"] = true,
	["weapon_fury13"] = true,
	["weapon_fury16"] = true,
}

-- everything else that cuts or goes in (Curare only works from a blade)
local function CanLace(wep)
	local class = wep:GetClass()
	if whitelist[class] then return true end
	if not (wep.ismelee2 or wep.Base == "weapon_melee" or class == "weapon_melee") then return false end
	return wep.DamageType == DMG_SLASH or wep.DamageTypeSecondary == DMG_SLASH or wep.DamageSecondaryType == DMG_SLASH
end

if CLIENT then
	-- pick what to lace (homigrad/hud/cl_frac_look_ui.lua)
	OpenMenu = function()
		if hg.OpenCurareMenu then
			hg.OpenCurareMenu(CanLace)
		end
	end

	function SWEP:DrawHUD()
		if GetViewEntity() ~= LocalPlayer() or LocalPlayer():InVehicle() or not hg.PoisonLook then return end
		hg.PoisonLook(self, { idle = "Attack: choose a weapon to lace" })
	end
end

if SERVER then
	util.AddNetworkString("choose_poison")

	net.Receive("choose_poison", function(len, ply)
		local wep = net.ReadEntity()
		if not IsValid(ply) or not ply:Alive() or not ply.organism or ply.organism.otrub then return end
		if not IsValid(wep) then return end

		local weps = ply:GetWeapons()
		for i, wep in ipairs(ents.FindInSphere(ply:GetPos(), 64)) do
			if !wep:IsWeapon() or IsValid(wep:GetOwner()) then continue end
			
			table.insert(weps, wep)
		end

		local plywep = ply:GetActiveWeapon()
		if table.HasValue(weps, wep) and IsValid(plywep) and plywep ~= NULL and plywep ~= nil and plywep:GetClass() == "weapon_traitor_poison4" and plywep:GetOwner() == ply and CanLace(wep) then
			hg.Drugs.PourStart(plywep, wep, function()
				plywep:DoPoison(wep)
				if hg.PoisonDone then hg.PoisonDone(ply, wep, "Laced with curare") end
				-- (something on the floor stays there)
				if wep:GetOwner() == ply then ply:SelectWeapon(wep:GetClass()) end
			end)
		end
	end)
end

function SWEP:DoPoison(ent)
    local owner = self:GetOwner()

    owner:EmitSound("snd_jack_hmcd_needleprick.wav",30)
	
	ent.poisoned2 = true

    self:Remove()
	owner:SelectWeapon("weapon_hands_sh")
end

if SERVER then
    hook.Add("Org Clear", "RemovePoison4", function(org)
        org.poison4 = nil
		org.poison4notificate = nil
    end)

	hook.Add("Org Think", "poison4",function(owner, org, timeValue)
		if not IsValid(owner) or not owner:IsPlayer() or not owner:Alive() then return end
		if (not org.poison4) or (not org.alive) then return end
		
		if (not org.poison4notificate) and ((org.poison4 + 20) < CurTime()) then
			org.poison4notificate = true
			org.owner:Notify("Breathing is... oddly harder...", true, "poison4", 3)
			org.owner:EmitSound( ( ThatPlyIsFemale(org.owner) and "vo/npc/female01/moan0"..math.random(5)..".wav" ) or "vo/npc/male01/moan0"..math.random(5)..".wav")
		end

		if (org.poison4 + 30) < CurTime() then
        	org.o2.regen = 0
		end
	end)
end

function SWEP:SecondaryAttack()
end

function SWEP:Initialize()
	self:SetHold(self.HoldType)
	self:SetModelScale(self.ModelScale)
	self:Activate()
	if IsValid(self:GetPhysicsObject()) then
		self:GetPhysicsObject():SetMass(5)
	end
end

function SWEP:PrimaryAttack()
	if CLIENT then
		if not IsFirstTimePredicted() then return end
		OpenMenu()
	end
end

function SWEP:Reload()
end
