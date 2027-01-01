if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_melee"
SWEP.PrintName = "Katana"
SWEP.Instructions = "The katana is a traditional Japanese sword known for its curved, single-edged blade and unmatched sharpness. Originally wielded by samurai, it symbolizes honor, precision, and deadly efficiency in combat."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/weapons/tfa_l4d2/w_kf2_katana.mdl"
SWEP.WorldModelReal = "models/weapons/tfa_l4d2/c_kf2_katana.mdl"
SWEP.ViewModel = ""

SWEP.NoHolster = true

SWEP.HoldType = "slam"

SWEP.DamageType = DMG_SLASH

SWEP.HoldPos = Vector(-7.5,0,-2.5)

SWEP.AttackTime = 0.25
SWEP.AnimTime1 = 1.1
SWEP.WaitTime1 = 0.9
SWEP.ViewPunch1 = Angle(1,2,0)



SWEP.attack_ang = Angle(0,0,0)
SWEP.sprint_ang = Angle(15,0,0)

SWEP.basebone = 94

SWEP.weaponPos = Vector(0,0,0)
SWEP.weaponAng = Angle(0,0,0)

SWEP.DamageType = DMG_SLASH
SWEP.DamagePrimary = 37

SWEP.BleedMultiplier = 2.5
SWEP.PainMultiplier = 1.6

SWEP.PenetrationPrimary = 7

SWEP.MaxPenLen = 6

SWEP.PenetrationSizePrimary = 1.5

SWEP.StaminaPrimary = 23

SWEP.AttackLen1 = 50

-- Blocking configuration
SWEP.BlockHoldPos = Vector(-8, 1, -10)
SWEP.BlockHoldAng = Angle(-15, 2, -55)
SWEP.BlockSound = "physics/metal/metal_solid_impact_bullet3.wav"

SWEP.AnimList = {
    ["idle"] = "idle",
    ["deploy"] = "deploy",
    ["attack"] = "swing_l",

}

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/wep_viz_hmcd_katana.png")
	SWEP.IconOverride = "vgui/wep_viz_hmcd_katana.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.setlh = true
SWEP.setrh = true


SWEP.AttackHit = "snd_jack_hmcd_knifehit.wav"
SWEP.AttackHitFlesh = "weapons/knife/knife_hit1.wav"
SWEP.DeploySnd = "physics/metal/metal_grenade_impact_soft2.wav"

SWEP.AttackPos = Vector(0,0,0)

function SWEP:CanSecondaryAttack()
    return false
end

function SWEP:CanPrimaryAttack()
    self.DamageType = DMG_SLASH
    self.AttackHit = "snd_jack_hmcd_knifehit.wav"
    self.AttackHitFlesh = "katana/katanahit"..math.random(3)..".wav"
    return true
end

SWEP.AttackTimeLength = 0.15

SWEP.AttackRads = 65

SWEP.SwingAng = -15

SWEP.MultiDmg1 = false -- (one whole blow. In slices most of it was lost: only a few of them ever landed)


SWEP.LastAxeHitSoundTime = 0
SWEP.AxeHitSoundCooldown = 0.5 

function SWEP:PrimaryAttackAdd(ent, trace)
    if SERVER and IsValid(ent) and self:IsEntSoft(ent) then
        local owner = self:GetOwner()
        if IsValid(owner) then
            local currentTime = CurTime()
            if currentTime - self.LastAxeHitSoundTime >= self.AxeHitSoundCooldown then
                owner:EmitSound("snd_jack_hmcd_axehit.wav", 48, math.random(95, 105), 0.35)
                self.LastAxeHitSoundTime = currentTime
            end
        end
    end
end

SWEP.MinSensivity = 0.25

SWEP.holsteredBone = "ValveBiped.Bip01_Pelvis" -- Different attachment point
SWEP.holsteredPos = Vector(3.5, -14, -5.3) -- Adjust position
SWEP.holsteredAng = Angle(205, 75, 230) -- Adjust rotation
SWEP.Concealed = false -- wont show up on the body
SWEP.HolsterIgnored = false -- the holster system will ignore

-- every cut with it: homigrad/melee_combat/sh_heavy_swing.lua
if not hg.HeavyMelee then include("homigrad/melee_combat/sh_heavy_swing.lua") end
hg.HeavyMelee(SWEP, { wind = 0.7, hit = 0.24, dmg = 2, stam = 1.7, whoosh = hg.HeavySwing.CUT, geo = { sword = true, axis = Vector(0.02, 0.006, -1), line = Vector(3.1, -1.2, 0), edge = Vector(0.989, 0.139, 0.02), r = -0.5, l = -7.2, l2 = -6.8 } })