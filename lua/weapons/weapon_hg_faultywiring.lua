-- Faulty wiring (traitor item). Look at a metal melee weapon lying on the
-- ground (knife, pipe, crowbar, axe...) and left click to rig it. Whoever
-- picks it up next is electrocuted (lua/homigrad/sv_electrocution.lua). A
-- rigged weapon that kills stays gripped in the corpse's hand, still live.
-- Console (admin / singleplayer): faultywiring_test -> rig the weapon you look at.
--
-- Looks, sounds and is held exactly like weapon_fiberwire (same model,
-- hold, draw -> idle animations and deploy sound), but it never swings or
-- strangles. Based on weapon_melee, not on the fiber wire: the fiber wire's
-- methods call self.BaseClass, which recurses forever from a child class.

if SERVER then AddCSLuaFile() end

SWEP.Base = "weapon_melee"
SWEP.PrintName = "Faulty Wiring"
SWEP.Author = "Fractured"
SWEP.Instructions = "LMB on a metal melee weapon lying on the ground: rig it to electrocute whoever picks it up.\n\nLMB anywhere else: whip with the wire."
SWEP.Category = "ZCity Traitor"
SWEP.Spawnable = true
SWEP.AdminOnly = false

-- same as weapon_fiberwire
SWEP.WorldModel = "models/hmc/weapons/w_fibrewire.mdl"
SWEP.WorldModelReal = "models/hmc/weapons/v_fibrewire.mdl"
SWEP.ViewModel = ""
SWEP.HoldType = "melee"
SWEP.HoldPos = Vector(-6, 0, 0)
SWEP.basebone = 94
SWEP.weaponPos = Vector(0, 0, -8)
SWEP.weaponAng = Angle(0, -90, 0)
SWEP.attack_ang = Angle(0, 0, 0)
SWEP.sprint_ang = Angle(15, 0, 0)
SWEP.BlockHoldPos = Vector(-6, 0, 0)
SWEP.BlockHoldAng = Angle(0, 0, 0)
SWEP.setlh = true
SWEP.setrh = true
SWEP.DeploySnd = "Plastic_Box.ImpactSoft" -- weapon_melee's default is the knife draw

SWEP.AnimList = {
	["idle"] = "idle_1",
	["idle2"] = "idle_2",
	["deploy"] = "draw",
	["attack"] = "Swing",
	["attack2"] = "idle_1",
	["charge_idle"] = "charge_idle",
	["holster"] = "holster",
	["drop"] = "drop",
}

SWEP.holsteredBone = "ValveBiped.Bip01_Pelvis"
SWEP.holsteredPos = Vector(6, -1.5, -6)
SWEP.holsteredAng = Angle(65, 0, 0)

SWEP.AttackTime = 0.4
SWEP.AnimTime1 = 1.3
SWEP.WaitTime1 = 1
SWEP.AttackLen1 = 60
SWEP.AttackRads = 85
SWEP.ViewPunch1 = Angle(0, -5, 3)
SWEP.StaminaPrimary = 8
SWEP.DamageType = DMG_CLUB
SWEP.AttackHit = "Canister.ImpactSoft"
SWEP.AttackHitFlesh = "Flesh.ImpactHard"
SWEP.DamagePrimary = 7
SWEP.DamageSecondary = 0
SWEP.Slot = 4
SWEP.SlotPos = 3
SWEP.DrawAmmo = false
SWEP.weaponInvCategory = 5

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/wep_jack_hmcd_fibrewire")
	SWEP.IconOverride = "vgui/wep_jack_hmcd_fibrewire"
	SWEP.BounceWeaponIcon = false
end

-- Metal melee weapons a wire can be wrapped around. Explicit list of the
-- Fractured classes (the old substring list missed ~20, the metal bat among
-- them), plus a substring fallback for melee weapons from other addons.
local METAL_CLASS = {}
for _, c in ipairs({
	"weapon_batmetal", "weapon_bayonet", "weapon_buck200knife", "weapon_drill", "weapon_fiberwire",
	"weapon_golfclub", "weapon_hammer", "weapon_hatchet", "weapon_hatchethmcd", "weapon_hg_axe",
	"weapon_hg_cleaver", "weapon_hg_crovel", "weapon_hg_crowbar",
	"weapon_hg_crowbar_gordon", "weapon_hg_dragonslayer", "weapon_hg_extinguisher",
	"weapon_hg_fireaxe", "weapon_hg_fubar", "weapon_hg_katana", "weapon_hg_kukri", "weapon_hg_mace",
	"weapon_hg_machete", "weapon_hg_metalpot", "weapon_hg_pickaxe", "weapon_hg_pitchfork", "weapon_hg_razor",
	"weapon_hg_shovel", "weapon_hg_sledgehammer", "weapon_hg_spear_knife", "weapon_hg_spear_pro",
	"weapon_hg_stunstick", "weapon_hg_taiga", "weapon_hg_wrench", "weapon_hg_zweihander", "weapon_kabar",
	"weapon_kitchenknife", "weapon_leadpipe", "weapon_pan", "weapon_pocketknife", "weapon_scalpel",
	"weapon_screwdriver", "weapon_sogknife", "weapon_tomahawk", "weapon_tridagger", "weapon_ballistic_shield",
}) do METAL_CLASS[c] = true end

local METAL_PART = { "knife", "pipe", "crowbar", "machete", "axe", "hatchet", "sledge", "hammer", "blade",
	"wrench", "shovel", "katana", "sword", "cleaver", "screwdriver", "dagger", "razor", "scalpel", "metal" }

function hg.IsMetalMelee(wep)
	if not IsValid(wep) or not wep:IsWeapon() then return false end
	local c = string.lower(wep:GetClass())
	if c == "weapon_hg_faultywiring" then return false end
	if METAL_CLASS[c] then return true end
	for _, part in ipairs(METAL_PART) do
		if string.find(c, part, 1, true) then return true end
	end
	return false
end

local REACH = 80

-- Weapon lying on the ground that the player is aiming at, or nil. The
-- direct trace can miss a dropped weapon (debris collision group), so a
-- small search around the aim point picks the weapon closest to the aim line.
local function TargetOf(owner)
	local eye = owner:EyePos()
	local aim = owner:GetAimVector()
	local char = hg.GetCurrentCharacter and hg.GetCurrentCharacter(owner) or owner
	local tr = util.TraceLine({
		start = eye,
		endpos = eye + aim * REACH,
		filter = { owner, char },
		mask = MASK_SHOT,
	})
	local ent = tr.Entity
	if IsValid(ent) and ent:IsWeapon() and not IsValid(ent:GetOwner()) then return ent end

	local best, bestD
	for _, e in ipairs(ents.FindInSphere(tr.HitPos, 28)) do
		if e:IsWeapon() and not IsValid(e:GetOwner()) then
			local p = e:WorldSpaceCenter()
			local along = (p - eye):Dot(aim)
			if along > 0 and along <= REACH + 16 then
				local d = (eye + aim * along):DistToSqr(p)
				if d < 18 * 18 and (not bestD or d < bestD) then best, bestD = e, d end
			end
		end
	end
	return best
end

function SWEP:PlayAnim(anim, time, cycling, callback, reverse, sendtoclient)
	if CLIENT then
		self.setlh = not (anim == "idle" or anim == "idle2" or anim == "charge_idle")
		self:HideDummyBone()
	end
	return self.BaseClass.PlayAnim(self, anim, time, cycling, callback, reverse, sendtoclient)
end

-- the viewmodel's bone 60 is a dummy (same as weapon_fiberwire)
function SWEP:HideDummyBone()
	if not CLIENT then return end
	local owner = self:GetOwner()
	if not IsValid(owner) then return end
	local vm = owner:GetViewModel()
	if not IsValid(vm) then return end
	vm:ManipulateBoneScale(60, vector_origin)
	vm:ManipulateBonePosition(60, vector_origin)
end

-- base Deploy plays the draw (unfolding) animation and the deploy sound,
-- then it settles into the idle hold
function SWEP:Deploy()
	local ok = self.BaseClass.Deploy(self)
	timer.Simple(1, function()
		if not IsValid(self) then return end
		local owner = self:GetOwner()
		if not IsValid(owner) or owner:GetActiveWeapon() ~= self then return end
		self:PlayAnim("idle", 10, true)
	end)
	return ok
end

function SWEP:CanBlock() return false end
function SWEP:CanSecondaryAttack() return false end
function SWEP:CanPrimaryAttack() return true end
function SWEP:SecondaryAttack() end
function SWEP:Reload() end

function SWEP:TryRig()
	local owner = self:GetOwner()
	if not IsValid(owner) or not owner:Alive() then return end
	if IsValid(owner.FakeRagdoll) then return end
	local target = TargetOf(owner)
	-- no target: nothing (the prompt only shows while aiming at one)
	if not target then return end
	if not hg.IsMetalMelee(target) then
		owner:ChatPrint("The wire needs something metal to live in.")
		return
	end
	if target:GetNWBool("hgFaultyWired", false) then
		owner:ChatPrint("That one is already rigged.")
		return
	end
	if not hg.RigFaultyWeapon then return end
	hg.RigFaultyWeapon(target, owner)
	owner:EmitSound("buttons/lever7.wav", 55, 120)
	owner:ChatPrint("Rigged: " .. (target.PrintName or target:GetClass()))
	owner:StripWeapon(self:GetClass())
end

-- The rig is done here, from the server's own key state, instead of relying
-- on PrimaryAttack: weapon_melee's attack pipeline swallowed the click.
-- With nothing to rig in front of it the wire is a whip.
function SWEP:PrimaryAttack()
	local owner = self:GetOwner()
	if not IsValid(owner) or TargetOf(owner) then
		self:SetNextPrimaryFire(CurTime() + 0.5)
		return
	end

	local before = self:GetLastAttack()
	self.BaseClass.PrimaryAttack(self)
	local mine = self:GetLastAttack()
	if mine == before then return end

	timer.Simple(self.WaitTime1, function()
		if IsValid(self) and self:GetLastAttack() == mine then self:PlayAnim("idle", 10, true) end
	end)
end

function SWEP:Think()
	if self.BaseClass.Think then self.BaseClass.Think(self) end
	if CLIENT then return end
	local owner = self:GetOwner()
	if not IsValid(owner) or owner:GetActiveWeapon() ~= self then return end
	if owner:KeyPressed(IN_ATTACK) and (self.hgNextRig or 0) < CurTime() then
		self.hgNextRig = CurTime() + 0.5
		self:TryRig()
	end
end

if CLIENT then
	local colText = Color(220, 220, 220, 220)
	local colShadow = Color(0, 0, 0, 200)

	-- Prompt only while aiming at a weapon on the ground.
	function SWEP:DrawHUD()
		local owner = self:GetOwner()
		if not IsValid(owner) then return end
		local target = TargetOf(owner)
		if not target then return end
		local txt
		if not hg.IsMetalMelee(target) then
			txt = "Not metal - the wire won't hold"
		elseif target:GetNWBool("hgFaultyWired", false) then
			txt = "Already rigged"
		else
			txt = "LMB: rig " .. (target.PrintName or "weapon")
		end
		local x, y = ScrW() * 0.5, ScrH() * 0.5 + 40
		draw.SimpleText(txt, "DermaDefaultBold", x + 1, y + 1, colShadow, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		draw.SimpleText(txt, "DermaDefaultBold", x, y, colText, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	end
end
