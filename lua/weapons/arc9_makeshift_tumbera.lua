AddCSLuaFile()

-- ARC9 is a separate workshop addon; if it is not mounted this file would
-- error on every ARC9 reference below, so bail out quietly.
if not ARC9 then return end

resource.AddFile("sound/tumbera_dry_shot.wav")
resource.AddFile("sound/tumbera_shot_sound.wav")
resource.AddFile("sound/tumbera_reloading.wav")


SWEP.Base = "arc9_eft_base"
SWEP.Spawnable = false -- hidden from the spawn menu: no spawn menu icon
SWEP.Category = "ARC9 - Makeshift Weapons"
SWEP.SubCategory = "Slot 4"
SWEP.Credits = {
	[ARC9:GetPhrase("eft_trivia_author") .. "1"] = "NOOTPanton / Ronald",
    [ARC9:GetPhrase("eft_trivia_assets") .. "2"] = "NOOTPanton / Ronald"
}

SWEP.PrintName = "Tumbera"
SWEP.Class = "Shotgun"
SWEP.Trivia = {
	Caliber = "12 Gauge",
	Mechanism = "Short Recoil",
	Year = "20??"
}

SWEP.Description = [[The Tumbera is a pipe welded makeshift shotgun from Argentine Republic used by gang.]]

-- SWEP.StandardPresets = {}

SWEP.BarrelLength = 32
SWEP.Slot = 3
SWEP.WorldModel = "models/weapons/w_rif_ak47.mdl"
SWEP.ViewModel = "models/weapons/w_makeshift/tumbera.mdl"
SWEP.ViewModelFOVBase = 54
SWEP.MirrorVMWM = true
SWEP.DefaultBodygroups = "00000000000000"


------------------------- [[[           STATS            ]]] -------------------------

--          Damage
-- default ps
SWEP.DamageMax = 24
SWEP.DamageMin = 3
SWEP.PhysBulletMuzzleVelocity = 200 /0.0254

SWEP.HeatPerShotMult = 1.1
SWEP.RangeMin = 3 /0.0254
SWEP.RangeMax = 6 /0.0254

SWEP.Penetration =      45 *0.0254
SWEP.PenetrationDelta = 0.25
SWEP.ArmorPiercing =    25/100
SWEP.RicochetChance =   40/100

SWEP.BodyDamageMults = {
    [HITGROUP_HEAD] = 2.5,
    [HITGROUP_CHEST] = 1.2,
    [HITGROUP_STOMACH] = 0.9,
    [HITGROUP_LEFTARM] = 0.5,
    [HITGROUP_RIGHTARM] = 0.5,
    [HITGROUP_LEFTLEG] = 0.5,
    [HITGROUP_RIGHTLEG] = 0.5,
}

SWEP.Num = 12

--SWEP.DamageLookupTable = {}



--          Spread
SWEP.Spread = 175 * ARC9.MOAToAcc
SWEP.SpreadAddHipFire = 0 * ARC9.MOAToAcc
SWEP.SpreadAddMove = 0 * ARC9.MOAToAcc

--          Recoil

SWEP.Recoil = 10

SWEP.RecoilMultHipFire = 1.25
SWEP.RecoilMultCrouch = 0.9
SWEP.RecoilAutoControlMultHipFire = 0.5

SWEP.RecoilUp = 0.7
SWEP.RecoilSide = 0.3
SWEP.RecoilRandomUp = 0.9
SWEP.RecoilRandomSide = 0.1

SWEP.RecoilDissipationRate = 11
SWEP.RecoilAutoControl = 10
SWEP.RecoilResetTime = 0.03
SWEP.RecoilFullResetTime = 0.15

SWEP.UseVisualRecoil = true 
SWEP.VisualRecoil = 0.4
SWEP.VisualRecoilMultHipFire = 0.3
SWEP.VisualRecoilMultSights = 0.3
SWEP.VisualRecoilMultCrouch = 0.5

SWEP.VisualRecoilCenter = Vector(2, 16, 2)
SWEP.VisualRecoilUp = 200 -- Vertical tilt
SWEP.VisualRecoilSide = 20 -- Horizontal tilt
SWEP.VisualRecoilRoll = 50 -- Roll tilt

SWEP.VisualRecoilPunch = 100 -- How far back visual recoil moves the gun
SWEP.VisualRecoilPunchSights = 100 -- How far back visual recoil moves the gun

SWEP.VisualRecoilSpringPunchDamping = 5
SWEP.VisualRecoilDampingConst = 100
SWEP.VisualRecoilSpringMagnitude = 1.2
SWEP.VisualRecoilPositionBumpUp = -0.13
SWEP.VisualRecoilPositionBumpUpRTScope = -0.04
SWEP.VisualRecoilPositionBumpUpHipFire = 0.001

SWEP.RecoilKick = 0.6



--          Heating

SWEP.Malfunction = false 
SWEP.MalfunctionNeverLastShoot = false 
SWEP.MalfunctionMeanShotsToFail = 1.5 * 450
SWEP.MalfunctionMeanShotsToFailMultHot = -0.2
SWEP.Overheat = false
SWEP.HeatCapacity = 240
SWEP.HeatDissipation = 2.5
SWEP.HeatPerShot = 1
SWEP.HeatLockout = false


--          Firemodes

SWEP.RPM = 450
-- SWEP.Firemodes = { { Mode = -1 }, { Mode = 1 } } -- auto, semi
SWEP.Firemodes = {
    { Mode = 1 } -- single shot
}

--          Speed

SWEP.AimDownSightsTime = 0.1
SWEP.SprintToFireTime = 0.1

SWEP.SpeedMult = 1
SWEP.SpeedMultSights = 0.75
SWEP.SpeedMultShooting = 0.975
SWEP.SpeedMultMelee = 0.75
SWEP.SpeedMultCrouch = 1
SWEP.SpeedMultBlindFire = 1


--          Other

SWEP.FreeAimRadius = 2
SWEP.FreeAimRadiusSights = 0

SWEP.Sway = 1
SWEP.SwayMove = 0.5
SWEP.SwayMidAir = 10
SWEP.SwayMultCrouch = 0.75
SWEP.SwayMultHipFire = 0.2
SWEP.SwayMultSights = 0.25
SWEP.HoldBreathTime = 40
SWEP.RestoreBreathTime = 30
SWEP.BreathInSound = false 
SWEP.BreathOutSound = false
SWEP.BreathRunOutSound = "arc9_eft_shared/bear3_breath_sprint.ogg"


--          Generic stats

SWEP.Ammo = "buckshot"
SWEP.ChamberSize = 0 -- no mag
SWEP.ClipSize = 1-- actual chamber (no mag)
SWEP.SupplyLimit = 0
SWEP.ReloadInSights = true
SWEP.Bash = true
SWEP.PrimaryBash = false
SWEP.TracerNum = 0
SWEP.TracerColor = Color(255, 225, 200)

SWEP.TriggerDelay = true
SWEP.TriggerDelayTime = 9/30
SWEP.TriggerDelayCancellable = false
SWEP.TriggerStartFireAnim = true



------------------------- [[[           Other            ]]] -------------------------

--          Positions and offsets

SWEP.IronSights = {
    Pos = Vector(0, -5, 0),
    Ang = Vector(0, 0, 0),
    Magnification = 1.1,
    ViewModelFOV = 54,
}

SWEP.ActivePos = Vector(0, 0, 0)
SWEP.ActiveAng = Angle(0, 0, 0)

SWEP.HolsterPos = Vector(0, 0, 0)
SWEP.HolsterAng = Angle(0, 0, 0)

SWEP.SprintAng = Angle(0, 45, 0)
SWEP.SprintPos = Vector(0, 0, -15)

SWEP.NearWallAng = Angle(0, 45, 0)
SWEP.NearWallPos = Vector(0, 0, -15)

SWEP.CrouchPos = Vector(-0.7, -3.8, .35)
SWEP.CrouchAng = Angle(0, 0, -1)

SWEP.CustomizeAng = Angle(90, 0, 0)
SWEP.CustomizePos = Vector(19, 30, 4)
SWEP.CustomizeSnapshotFOV = 95
SWEP.CustomizeRotateAnchor = Vector(19, -4.28, -5.23)


--          Third person stuff

SWEP.HoldType = "ar2"
SWEP.HoldTypeSprint = "ar2"
SWEP.HoldTypeHolstered = "ar2"
SWEP.HoldTypeSights = "ar2"
SWEP.HoldTypeCustomize = "physgun"

SWEP.WorldModelOffset = {
    Pos = Vector(-8.3, 4, -6),
    Ang = Angle(-7, 0, 180),
    TPIKPos = Vector(-5, 5, -5), -- rpg
    TPIKAng = Angle(-11.5, 0, 180),
    Scale = 1
}

SWEP.AnimShoot = ACT_HL2MP_GESTURE_RANGE_ATTACK_SMG1
SWEP.AnimReload = ACT_HL2MP_GESTURE_RELOAD_MAGIC
SWEP.AnimDraw = ACT_HL2MP_GESTURE_RANGE_ATTACK_SHOTGUN


--          Effects

SWEP.CamQCA = 2
SWEP.CamOffsetAng = Angle(0, 0, 0)
SWEP.CamQCA_Mult = 1
SWEP.CamQCA_Mult_ADS = 0.5    

SWEP.MuzzleParticle = "MuzzleFlash_shotgun"

SWEP.CaseEffectQCA = 4
SWEP.ShellModel = "models/weapons/shell.mdl"
SWEP.ShellScale = 0.5
SWEP.ShellCorrectAng = Angle(0, 180, 180)
SWEP.ShellPhysBox = Vector(0.5, 0.5, 2)

SWEP.BulletBones = {}


-- SWEP.HideBones = { -- please do it later
--     "vm_mag2",
--     "tag_mag2"
-- }

-- SWEP.ReloadHideBoneTables = {
--     [1] = {
--         "vm_mag",
--         "tag_mag"
--     },
--     [2] = {
--         "vm_mag2",
--         "tag_mag2"
--     }
-- }


------------------------- [[[           Sounds            ]]] -------------------------

local path = "weapons/darsu_eft/generic_pistol/"

SWEP.ShootPitchVariation = 0
SWEP.DistantShootVolume = 0.05
SWEP.DistantShootVolumeActual = 0.05

sound.Add({
    name = "Tumbera.Shot",
    channel = CHAN_AUTO,
    volume = 1,
    level = 120,
    pitch = 100,
    sound = { "tumbera_shot_sound.wav" }
})

sound.Add({
    name = "Tumbera.Reload",
    channel = CHAN_AUTO,
    volume = 2,
    level = 90,
    pitch = 100,
    sound = { "tumbera_reloading.wav" }
})

sound.Add({
    name = "Tumbera.DryFire",
    channel = CHAN_AUTO,
    volume = 1,
    level = 70,
    pitch = 100,
    sound = { "tumbera_dry_shot.wav" }
})

SWEP.ShootSound = "Tumbera.Shot"
SWEP.ShootSoundIndoor = "Tumbera.Shot"

-- 볼륨 및 피치 설정
SWEP.ShootVolume = 110

-- 원거리 사격 사운드
SWEP.FiremodeSound = "" -- we will have own in sound tables
SWEP.ToggleAttSound = "" -- we will have own in sound tables
SWEP.DryFireSound = "Tumbera.DryFire"

SWEP.EnterSightsSound = "arc9_eft_shared/weap_in.ogg"
SWEP.ExitSightsSound = "arc9_eft_shared/weap_handoff.ogg"


------------------------- [[[           Hooks & functions            ]]] -------------------------



------------------------- [[[           Animations            ]]] -------------------------

SWEP.ReloadHideBoneTables = {
    [1] = {
        "mod_magazine",
        "patron_in_mag0",
        "patron_in_mag1",
        "patron_in_mag2"
    },
}

local randspin = {"arc9_eft_shared/weapon_generic_rifle_spin1.ogg","arc9_eft_shared/weapon_generic_rifle_spin2.ogg","arc9_eft_shared/weapon_generic_rifle_spin3.ogg","arc9_eft_shared/weapon_generic_rifle_spin4.ogg","arc9_eft_shared/weapon_generic_rifle_spin5.ogg","arc9_eft_shared/weapon_generic_rifle_spin6.ogg","arc9_eft_shared/weapon_generic_rifle_spin7.ogg","arc9_eft_shared/weapon_generic_rifle_spin8.ogg","arc9_eft_shared/weapon_generic_rifle_spin9.ogg","arc9_eft_shared/weapon_generic_rifle_spin10.ogg"}
local pouchin = {"arc9_eft_shared/generic_mag_pouch_in1.ogg","arc9_eft_shared/generic_mag_pouch_in2.ogg","arc9_eft_shared/generic_mag_pouch_in3.ogg","arc9_eft_shared/generic_mag_pouch_in4.ogg","arc9_eft_shared/generic_mag_pouch_in5.ogg","arc9_eft_shared/generic_mag_pouch_in6.ogg","arc9_eft_shared/generic_mag_pouch_in7.ogg"}
local pouchout = {"arc9_eft_shared/generic_mag_pouch_out1.ogg","arc9_eft_shared/generic_mag_pouch_out2.ogg","arc9_eft_shared/generic_mag_pouch_out3.ogg","arc9_eft_shared/generic_mag_pouch_out4.ogg","arc9_eft_shared/generic_mag_pouch_out5.ogg","arc9_eft_shared/generic_mag_pouch_out6.ogg","arc9_eft_shared/generic_mag_pouch_out7.ogg"}

SWEP.Animations = {
    ["idle"] = {
        Source = "idle"
    },

    ["draw"] = {
        Source = "draw",
        EventTable = {
            { s = "arc9_eft_shared/weap_in.ogg", t = 0 },
        }
    },

    ["holster"] = {
        Source = "holster",
        EventTable = {
            { s = "arc9_eft_shared/weap_out.ogg", t = 0/30 },
        }
    },

    ["reload"] = {
        Source = "reload",
        MinProgress = 0.85,
        FireASAP = true,
        IKTimeLine = rik_single,
		EventTable = {
			{ s = "Tumbera.Reload", t = 0 },
		}
    },

    ["bash"] = {
        Source = {"melee"},
        MinProgress = 0.85,
        IKTimeLine = rik_single,
        EventTable = {},
    },

    ["enter_sights"] = {
        Source = "idle_sights",
        EventTable = {},
    },

    ["exit_sights"] = {
        Source = "idle_sights",
        EventTable = {},
    },
    
}


------------------------- [[[           Attachments            ]]] -------------------------
-- there is no attachment for pipe gun fool!
-- SWEP.AttachmentElements = {}

-- SWEP.Attachments = {
--     {
--        PrintName = "Custom slot",
--        Category = {"eft_custom_slot"},
--        Bone = "weapon_shape",
--        Pos = Vector(0, 0, 0),
--        Ang = Angle(0, 0, 0),
--    },
--}

-- SWEP.EFTErgo = 60

-- SWEP.RicochetSounds = ARC9EFT.RicochetSounds
-- SWEP.ShellSounds = ARC9EFT.Shells556