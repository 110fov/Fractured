if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_melee"
SWEP.PrintName = "Scissors"
SWEP.Instructions = "A pair of sharp scissors. They go in better than they look, and with them on you a tourniquet is cut off cleanly instead of being torn off by hand.\n\nLMB to stab.\nRMB to block."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/fractured/scissors.mdl"
SWEP.WorldModelReal = "models/zac/c_kitchenknife.mdl"
SWEP.WorldModelExchange = "models/fractured/scissors.mdl"

-- on the hand itself: the fingers through one ring, the thumb through the other
SWEP.basebone = 4
SWEP.weaponPos = Vector(5.4, -1.2, 0.2)
SWEP.weaponAng = Angle(0, 158.2, 180)
SWEP.modelscale = 1.12
SWEP.modelscale2 = 1.12

SWEP.BreakBoneMul = 0.25

SWEP.AnimList = {
	["idle"] = "idle",
	["deploy"] = "draw",
	["attack"] = "attack_stab",
	["attack2"] = "attack",
}

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/fractured/scissors.png")
	SWEP.IconOverride = "vgui/fractured/scissors.png"
	SWEP.BounceWeaponIcon = false
end

if CLIENT then
	local HALVES = { "models/fractured/scissors_a.mdl", "models/fractured/scissors_b.mdl" }
	local SNIPS = { 1.02, 1.46, 3.62 } -- shut at these moments of the inspect
	-- how far they are open, -0.42 shut .. 1
	local function Open(self)
		local want = -0.42
		local look = self.hgLook
		if look and look.t then
			for i = 1, #SNIPS do
				local d = look.t - SNIPS[i]
				if d > -0.36 and d < 0.16 then
					want = math.max(want, d < 0 and math.ease.InOutSine(math.Clamp((d + 0.36) / 0.24, 0, 1)) * (1 - math.Clamp((d + 0.08) / 0.08, 0, 1)) or -0.42)
				end
			end
		end
		self.fracOpen = math.Approach(self.fracOpen or 0, want, FrameTime() * 12)
		return self.fracOpen
	end
	-- two halves that turn about their screw
	function SWEP:DrawExchange(model, pos, ang)
		self.fracHalves = self.fracHalves or {}
		local open, scale = Open(self), self.modelscale or 1
		local at = pos + ang:Up() * (3.2 * scale)
		for i = 1, 2 do
			local h = self.fracHalves[i]
			if not IsValid(h) then
				h = ClientsideModel(HALVES[i])
				if not IsValid(h) then return true end
				h:SetNoDraw(true)
				self.fracHalves[i] = h
				self:CallOnRemove("frac_half" .. i, function() if IsValid(h) then h:Remove() end end)
			end
			local a = Angle(ang)
			a:RotateAroundAxis(ang:Right(), (i == 1 and 1 or -1) * open * 15)
			h:SetModelScale(scale)
			h:SetRenderOrigin(at)
			h:SetRenderAngles(a)
			h:SetPos(at)
			h:SetAngles(a)
			h:SetupBones()
			h:DrawModel()
		end
	end
end

SWEP.setlh = false
SWEP.setrh = true
SWEP.HoldType = "melee"

SWEP.DeploySnd = "fractured/med/snip.wav"
SWEP.AttackHit = "weapons/knife/knife_hitwall1.wav"
SWEP.Attack2Hit = "snd_jack_hmcd_knifehit.wav"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.DamageType = DMG_SLASH
SWEP.DamagePrimary = 13

SWEP.PenetrationPrimary = 4
SWEP.PenetrationSecondary = 3
SWEP.BleedMultiplier = 1.25
SWEP.MaxPenLen = 3
SWEP.PainMultiplier = 0.9
SWEP.PenetrationSizePrimary = 1.5
SWEP.PenetrationSizeSecondary = 1

SWEP.StaminaPrimary = 9
SWEP.StaminaSecondary = 10

SWEP.AttackLen1 = 38
SWEP.AttackLen2 = 34

function SWEP:CanPrimaryAttack() return true end
function SWEP:CanSecondaryAttack() return false end

SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.1

SWEP.AttackRads = 80
SWEP.AttackRads2 = 55
SWEP.SwingAng = -90
SWEP.SwingAng2 = 0
SWEP.MultiDmg1 = false
SWEP.MultiDmg2 = true

SWEP.MeleeSize = 1
SWEP.BlockHoldPos = Vector(-9.5, 15, -0.95)
SWEP.BlockHoldAng = Angle(-5, 0, -45)
SWEP.BlockSound = "physics/metal/metal_solid_impact_bullet3.wav"