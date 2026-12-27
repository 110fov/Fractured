if SERVER then AddCSLuaFile() end
-- What it does: homigrad/sh_frac_drugs.lua. How it is injected: homigrad/sh_inject.lua
SWEP.Base = "weapon_morphine"
SWEP.PrintName = "Oxymorphone"
SWEP.Instructions = "A very strong opioid for after surgery. It lasts. One vial is a full dose. LMB: inject. RMB: into someone else, or into food, drink, pills or cigarettes."
SWEP.Category = "ZCity Medicine"
SWEP.Spawnable = true
SWEP.WorldModel = "models/fractured/vial_oxymorphone.mdl"
SWEP.offsetVec = Vector(3.8, -1.6, 0)
SWEP.offsetAng = Angle(0, 0, 180)
SWEP.modeNames = { [1] = "oxymorphone" }
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/ico_vial_oxymorphone.png")
	SWEP.IconOverride = "vgui/icons/ico_vial_oxymorphone.png"
	SWEP.BounceWeaponIcon = false
	function SWEP:DrawHUD()
		weapons.GetStored("weapon_bandage_sh").DrawHUD(self)
		hg.Drugs.LookHUD(self)
	end
end
if SERVER then
	function SWEP:Heal(ent)
		local org = ent.organism
		local left = self.modeValues[1] or 0
		if not org or left <= 0 or not IsValid(org.owner) then return end
		local k = math.min(FrameTime() * 0.5, left)
		hg.Drugs.Give(org.owner, "oxymorphone", k)
		if self.poisoned2 then org.poison4 = CurTime() self.poisoned2 = nil end
		self.modeValues[1] = left - k
		self:EmitSound("pshiksnd")
		if self.modeValues[1] <= 0 then
			local ply = self:GetOwner()
			if IsValid(ply) then ply:SelectWeapon("weapon_hands_sh") end
			self:Remove()
		end
		return true
	end
	function SWEP:SecondaryAttack()
		local ent = hg.eyeTrace(self:GetOwner()).Entity
		if hg.Drugs.CanLace(ent) then
			hg.Drugs.PourStart(self, ent, function()
				local ply = self:GetOwner()
				hg.Drugs.Lace(ent, "oxymorphone", self.modeValues[1] or 1, ply)
				ply:SelectWeapon("weapon_hands_sh")
				self:Remove()
			end)
			return
		end
		return weapons.GetStored("weapon_bandage_sh").SecondaryAttack(self)
	end
end