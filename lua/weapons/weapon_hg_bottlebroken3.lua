if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Broken Beer Bottle"
SWEP.Instructions = "The neck of a broken beer bottle, looks like someone was too drunk.\n\nLMB to stab.\nRMB to block."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_junk/garbage_glassbottle001a_chunk01.mdl"
SWEP.WorldModelReal = "models/weapons/salat/reanim/c_s&wch0014.mdl"
SWEP.WorldModelExchange = "models/props_junk/garbage_glassbottle001a_chunk01.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/bottleb3.png")
	SWEP.IconOverride = "melgun/bottleb3.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "idle",
	deploy = "draw",
	attack = "stab",
	attack2 = "midslash1",
	duct_cut = "cut",
	inspect = "inspect",
}

SWEP.HoldType = "knife"
SWEP.HoldPos = Vector(-4, 0, -1)
SWEP.HoldAng = Angle(0, 0, 0)
SWEP.basebone = 39
SWEP.weaponPos = Vector(2, 6.5, 0)
SWEP.weaponAng = Angle(100, -10, 99)
SWEP.setlh = false
SWEP.TwoHanded = false
SWEP.weight = 0.5

SWEP.AttackTime = 0.2
SWEP.AnimTime1 = 1
SWEP.WaitTime1 = 0.5

SWEP.DamageType = DMG_SLASH
SWEP.DamagePrimary = 13
SWEP.PenetrationPrimary = 1.3
SWEP.MaxPenLen = 0.7
SWEP.PenetrationSizePrimary = 1.2
SWEP.BleedMultiplier = 1.6
SWEP.PainMultiplier = 0.4
SWEP.BreakBoneMul = 0.1
SWEP.StaminaPrimary = 15
SWEP.AttackLen1 = 40

SWEP.AttackHit = "GlassBottle.ImpactHard"
SWEP.AttackHitFlesh = "snd_jack_hmcd_knifestab.wav"
SWEP.DeploySnd = "GlassBottle.ImpactSoft"

SWEP.AttackPos = Vector(-3, 8, -20)
SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.01
SWEP.AttackRads = 65
SWEP.AttackRads2 = 0
SWEP.SwingAng = -35
SWEP.SwingAng2 = 0

SWEP.CanSuicide = true
SWEP.SuicideAng = Angle(-40, 0, 0)
SWEP.SuicideCutAng = Angle(10, 0, 0)
SWEP.SuicideCutVec = Vector(-1, 5, 4)
SWEP.SuicideNoLH = true
SWEP.SuicidePos = Vector(-10, 1, -11)
SWEP.SuicideSound = "snd_jack_hmcd_knifestab.wav"
SWEP.SuicideTime = 0.5

SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.InspectKind = "glass"
SWEP.MeleeMaterial = "glass"
SWEP.MeleeSize = 1

function SWEP:CanSecondaryAttack()
	return false
end

-- the hand shut round the neck, the thumb over the fingers (cl_tpik.lua)
if CLIENT then
	local GRIP = { -74, -76, -52, tuck = 0.85 }
	function SWEP:FracHold(ply, ent)
		local H = hg.FracHands
		if not H or ent ~= ply or self.hgSwapAt then return end
		GRIP.w = 1
		H.Fingers(ply, "R", GRIP)
	end
end

-- sooner or later it is only splinters
function SWEP:OnPropHit(ent, trace)
	if math.random(1, self:IsEntSoft(ent) and 30 or 10) == 1 then self:BreakProp(trace) end
	return true
end

function SWEP:OnBreak(trace)
	self:PrecacheGibs()
	self:GibBreakServer(trace.HitNormal * -100)
	sound.Play("physics/glass/glass_pottery_break" .. math.random(1, 4) .. ".wav", trace.HitPos, 75, math.random(95, 105))
end
