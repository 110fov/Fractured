if SERVER then AddCSLuaFile() end

-- A taped-up prosthetic (lua/homigrad/sh_prosthetics.lua does the crafting,
-- the fitting rules and the drawing on the body). LMB: fit to yourself,
-- RMB: fit to the person you're looking at.
SWEP.Base = "weapon_bandage_sh"
SWEP.PrintName = "Prosthetic"
SWEP.Instructions = "A limb made from junk and duct tape. Fits an amputated arm or leg that has a tourniquet on it.\n\nLMB to fit it to yourself.\nRMB to fit it to someone else."
SWEP.Category = "ZCity Other"
SWEP.Spawnable = true
SWEP.AdminOnly = true

SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = "none"

SWEP.HoldType = "slam"
SWEP.ViewModel = ""
SWEP.WorldModel = "models/weapons/tfa_nmrih/w_me_bat_wood.mdl"
SWEP.DeploySnd = "physics/body/body_medium_impact_soft5.wav"
SWEP.UseMinigame = false
SWEP.ShouldDeleteOnFullUse = false

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/wep_jack_hmcd_ducttape")
	SWEP.IconOverride = "vgui/wep_jack_hmcd_ducttape"
	SWEP.BounceWeaponIcon = false
end

SWEP.Weight = 3
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.Slot = 4
SWEP.SlotPos = 2
SWEP.WorkWithFake = true -- fractured: can be held and fitted while in fake
SWEP.offsetVec = Vector(3, -1.5, 0)
SWEP.offsetAng = Angle(0, 0, 180)

SWEP.modeValuesdef = { [1] = { 1, true } }
SWEP.modeNames = { [1] = "prosthetic" }

function SWEP:SetupDataTablesAdd()
	self:NetworkVar("String", 0, "ProsBase")
end

function SWEP:Initialize()
	self:SetHold(self.HoldType)
	self.modeValues = { 1 }
	if SERVER and self:GetProsBase() == "" then self:SetProsBase("weapon_bat") end
end

function SWEP:Think()
	self:SetHold(self.HoldType)
	if CLIENT then
		local base = self:GetProsBase()
		if base ~= "" and base ~= self.hgShownBase and hg.Prosthetics then
			self.hgShownBase = base
			self.Model = hg.Prosthetics.WorldModelOf(base)
		end
	end
end

function SWEP:Heal() return false end
function SWEP:Bandage() return false end
function SWEP:Reload() end

if SERVER then
	-- player behind the entity (their fake ragdoll counts)
	local function OwnerOf(ent)
		if not IsValid(ent) then return end
		if ent:IsPlayer() then return ent end
		local org = ent.organism
		if org and org.isPly and IsValid(org.owner) then return org.owner end
	end

	function SWEP:Fit(target, aimPos)
		local P = hg.Prosthetics
		local owner = self:GetOwner()
		if not P or not IsValid(owner) or (self.hgNextFit or 0) > CurTime() then return end
		self.hgNextFit = CurTime() + 1
		target = OwnerOf(target)
		if not IsValid(target) or not target:Alive() then return end

		local limb, why = P.PickLimb(target, aimPos)
		if not limb then
			if owner.Notify then owner:Notify(why, 3) end
			return
		end

		P.Attach(target, limb, self:GetProsBase() ~= "" and self:GetProsBase() or "weapon_bat")
		if owner.Notify then
			owner:Notify(target == owner and ("I strapped the prosthetic onto my " .. P.LimbNames[limb] .. ".")
				or ("I strapped the prosthetic onto their " .. P.LimbNames[limb] .. "."), 3)
		end
		if target ~= owner and target.Notify then
			target:Notify("Someone strapped a prosthetic onto my " .. P.LimbNames[limb] .. ".", 3)
		end
		owner:StripWeapon(self:GetClass())
	end
end

function SWEP:PrimaryAttack()
	if SERVER then self:Fit(self:GetOwner()) end
end

function SWEP:SecondaryAttack()
	if not SERVER then return end
	local owner = self:GetOwner()
	local tr = hg.eyeTrace(owner)
	if not tr or not IsValid(tr.Entity) then return end
	if hg.GetCurrentCharacter(tr.Entity) == hg.GetCurrentCharacter(owner) then return end
	self:Fit(tr.Entity, tr.HitPos)
end
