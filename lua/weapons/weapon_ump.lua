SWEP.Base = "homigrad_base"
SWEP.Spawnable = false -- hidden from the spawn menu: no spawn menu icon
SWEP.AdminOnly = false
SWEP.PrintName = "HK UMP"
SWEP.Author = "Heckler & Koch"
SWEP.Instructions = "The Heckler & Koch UMP is a submachine gun developed and manufactured by Heckler & Koch."
SWEP.Category = "Weapons - Machine-Pistols"
SWEP.Slot = 2
SWEP.SlotPos = 10
SWEP.ViewModel = ""
-- dropped / holstered model (the old models/weapons/w_iw4_ump45.mdl isn't installed, it showed as ERROR)
SWEP.WorldModel = "models/tfa_ins2_wpns/hkump45/w_ump45.mdl"
-- TFA INS2 UMP45 (ump addon, Insurgency rig): Weapon = 57, Mag = 60, Bolt = 61
SWEP.WorldModelFake = "models/tfa_ins2_wpns/hkump45/v_ump45.mdl"

-- right hand on the grip where the HK416's goes, gun centred like the HK416
SWEP.FakePos = Vector(-2.29, 2.54, 5.39)
SWEP.FakeAng = Angle(0, 0, 0)
SWEP.AttachmentPos = Vector(5,3.2,-22.05)
SWEP.AttachmentAng = Angle(0,0,0)

SWEP.FakeViewBobBone = "Weapon"
SWEP.ViewPunchDiv = 70

SWEP.AnimList = {
	["idle"] = "base_idle",
	["reload"] = "base_reload",
	["reload_empty"] = "base_reloadempty",
}

-- keys = reload progress (anim progress + ~0.16), timed to the model's animations:
-- base_reload:      mag release 0.25, mag out 0.27-0.33, new mag in 0.62, seated 0.76
-- base_reloadempty: bolt back + lock 0.12, mag release 0.30, mag out 0.35-0.40, mag in 0.60, bolt release 0.84
SWEP.FakeReloadSounds = {
	[0.41] = "weapons/tfa_ins2/ump45/handling/ump45_magrelease.wav",
	[0.45] = "weapons/hk_ump45/ump45_clipout1.mp3",
	[0.78] = "weapons/hk_ump45/ump45_clipin1.mp3",
	[0.97] = "weapons/universal/uni_crawl_l_04.wav",
}

SWEP.FakeEmptyReloadSounds = {
	[0.28] = "weapons/tfa_ins2/ump45/handling/ump45_boltback.wav",
	[0.31] = "weapons/tfa_ins2/ump45/handling/ump45_boltlock.wav",
	[0.46] = "weapons/tfa_ins2/ump45/handling/ump45_magrelease.wav",
	[0.51] = "weapons/hk_ump45/ump45_clipout1.mp3",
	[0.76] = "weapons/hk_ump45/ump45_clipin1.mp3",
	[1.0] = "weapons/tfa_ins2/ump45/handling/ump45_boltrelease.wav",
}

SWEP.FakeMagDropBone = 60
SWEP.lmagpos = Vector(0,0,0)
SWEP.lmagang = Angle(0,0,0)
SWEP.lmagpos2 = Vector(0,0,0)
SWEP.lmagang2 = Angle(0,0,0)

local vector_full = Vector(1,1,1)
local vecPochtiZero = Vector(0.01,0.01,0.01)
local MAG_BONE = 60

if CLIENT then
	-- empty reload: the empty mag is dropped as a prop, the fresh one shows once it's in the left hand
	SWEP.FakeReloadEvents = {
		[0.53] = function( self, timeMul )
			if self:Clip1() < 1 then
				hg.CreateMag( self, Vector(0,0,-50), nil, true )
				local wm = self:GetWM()
				if wm then wm:ManipulateBoneScale(MAG_BONE, vecPochtiZero) end
			end
		end,
		[0.66] = function( self, timeMul )
			local wm = self:GetWM()
			if wm then wm:ManipulateBoneScale(MAG_BONE, vector_full) end
		end,
	}
end

-- The UMP's idle holds the left hand rolled -92 degrees against its forearm, where other guns (HK416,
-- USP) sit at about -128. TPIK bends the player's arm the usual way, so that 37 degree difference showed
-- up as a twisted left wrist. Roll the left hand and fingers back about the forearm axis, around the wrist.
local LH_ROLL = math.rad(-36.8)
local LH_WRIST_DIST = 8.53 -- L Hand sits 8.53 along the L Forearm bone

local function rotateAboutAxis(k, v, c, s) -- Rodrigues: rotate v about unit axis k
	return v * c + k:Cross(v) * s + k * (k:Dot(v) * (1 - c))
end

local function fixLeftWrist(ent)
	local bones = ent.hg_umpLeftHand
	if not bones then
		bones = {forearm = ent:LookupBone("L Forearm"), list = {}}
		for i = 0, ent:GetBoneCount() - 1 do
			local name = ent:GetBoneName(i)
			if name == "L Hand" or (name and string.StartWith(name, "L Finger")) then
				bones.list[#bones.list + 1] = i
			end
		end
		ent.hg_umpLeftHand = bones
	end
	if not bones.forearm then return end

	local fm = ent:GetBoneMatrix(bones.forearm)
	if not fm then return end
	local axis = Vector(fm:GetField(1, 1), fm:GetField(2, 1), fm:GetField(3, 1)) -- forearm x (along the arm)
	axis:Normalize()
	local pivot = fm:GetTranslation() + axis * LH_WRIST_DIST
	local c, s = math.cos(LH_ROLL), math.sin(LH_ROLL)

	for _, bone in ipairs(bones.list) do
		local m = ent:GetBoneMatrix(bone)
		if m then
			for col = 1, 3 do
				local v = rotateAboutAxis(axis, Vector(m:GetField(1, col), m:GetField(2, col), m:GetField(3, col)), c, s)
				m:SetField(1, col, v.x)
				m:SetField(2, col, v.y)
				m:SetField(3, col, v.z)
			end
			m:SetTranslation(pivot + rotateAboutAxis(axis, m:GetTranslation() - pivot, c, s))
			ent:SetBoneMatrix(bone, m)
		end
	end
end

-- Insurgency arm rig: turn its hand bones into the ValveBiped ones TPIK expects (homigrad/cl_ins2_hands.lua),
-- then straighten the left wrist (runs after, callbacks run in the order they were added)
function SWEP:ModelCreated(model)
	if not CLIENT or not IsValid(model) then return end
	if hg.FixIns2Hands then hg.FixIns2Hands(model) end
	if not model.hg_umpWristFixed then
		model.hg_umpWristFixed = true
		model:AddCallback("BuildBonePositions", fixLeftWrist)
	end
end

SWEP.WepSelectIcon2 = Material("entities/tfa_ins2_wpn_hkump45.png")
SWEP.IconOverride = "entities/tfa_ins2_wpn_hkump45.png"
SWEP.weight = 3
SWEP.weaponInvCategory = 1
SWEP.Primary.ClipSize = 30
SWEP.Primary.DefaultClip = 30
SWEP.Primary.Automatic = true
SWEP.Primary.Ammo = ".45 ACP"
SWEP.Primary.Cone = 0
SWEP.Primary.Damage = 44
SWEP.Primary.Spread = 0
SWEP.Primary.Force = 35
SWEP.Primary.Sound = {"weapons/tfa_ins2/ump45/ump45_fp.wav", 85, 90, 100}
SWEP.SupressedSound = {"weapons/tfa_ins2/usp_tactical/fp_suppressed1.wav", 65, 90, 100}
SWEP.Primary.SoundEmpty = {"weapons/tfa_ins2/usp_tactical/empty.wav", 75, 100, 105, CHAN_WEAPON, 2}
SWEP.Primary.Wait = 0.07
SWEP.ReloadTime = 4 -- the model's reloads run 3.3 s / 4.6 s
-- fallback (non-animated) reload sounds
SWEP.ReloadSoundes = {
	"none",
	"none",
	"weapons/hk_ump45/ump45_clipout1.mp3",
	"none",
	"none",
	"weapons/hk_ump45/ump45_clipin1.mp3",
	"none",
	"none",
	"none",
	"none",
	"weapons/tfa_ins2/ump45/handling/ump45_boltrelease.wav",
	"none",
	"none",
	"none",
	"none",
	"none"
}

SWEP.PPSMuzzleEffect = "pcf_jack_mf_mrifle1" -- shared in sh_effects.lua

-- the model's muzzle sits at (20.22, -0.05, 2.32) in this frame
SWEP.LocalMuzzlePos = Vector(20.1, 0, 2.3)
SWEP.LocalMuzzleAng = Angle(0,0,0)
SWEP.WeaponEyeAngles = Angle(0,0,0)

SWEP.holsteredBone = "ValveBiped.Bip01_Spine2"
SWEP.holsteredPos = Vector(-2, 8, -11)
SWEP.holsteredAng = Angle(210, 0, 180)

SWEP.HoldType = "rpg"
-- sight line (rear drum aperture to front post, 1.42 above the gun bone) in this frame
SWEP.ZoomPos = Vector(-8, -0.02, 4.75)
SWEP.RHandPos = Vector(-12, -1, 4)
SWEP.LHandPos = Vector(7, -2, -2)
SWEP.Spray = {}
for i = 1, 30 do
	SWEP.Spray[i] = Angle(-0.02 - math.cos(i) * 0.01, math.cos(i * i) * 0.04, 0) * 1
end

SWEP.ShockMultiplier = 3

SWEP.ScrappersSlot = "Primary"

SWEP.CustomShell = "45acp"
SWEP.EjectAng = Angle(-5,180,0)

SWEP.Ergonomics = 0.9
SWEP.Penetration = 13
SWEP.WorldPos = Vector(-2, -1, -3)
SWEP.WorldAng = Angle(0, 0, 0)
SWEP.UseCustomWorldModel = true
SWEP.attPos = Vector(0, -3.25, 22)
SWEP.attAng = Angle(0, 0, 0)
SWEP.lengthSub = 25
SWEP.handsAng = Angle(3, -0.5, 0)

-- mounts are relative to the muzzle, measured from the model's attachment points the same way the
-- HK416's tuned mounts relate to its model
SWEP.availableAttachments = {
	barrel = {
		[1] = {"supressor2", Vector(0,0,0), {}},
		[2] = {"supressor6", Vector(0,0,0), {}},
		["mount"] = Vector(-7.0, 0.44, 0.24),
	},
	sight = {
		["mount"] = { picatinny = Vector(-16.7, 1.85, 0.09) },
		["mountType"] = {"picatinny"},
	},
	underbarrel = {
		["mount"] = {["picatinny_small"] = Vector(3, 0.2, -1.65),["picatinny"] = Vector(8,.5,0.2)},
		["mountAngle"] = {["picatinny_small"] = Angle(-1, 0, 180),["picatinny"] = Angle(0, 0.5, 0)},
		["mountType"] = {"picatinny_small","picatinny"},
		["noblock"] = true,
	},
}

--local to head (same hold as the HK416)
SWEP.RHPos = Vector(2,-7,3.5)
SWEP.RHAng = Angle(0,0,90)
--local to rh
SWEP.LHPos = Vector(12.5,2.2,-4)
SWEP.LHAng = Angle(-110,-180,0)

function SWEP:AnimationPost()

end

-- RELOAD ANIM (fallback when the animated model isn't used)
SWEP.ReloadAnimLH = {
	Vector(0,0,0),
	Vector(0,1,-2),
	Vector(0,2,-2),
	Vector(0,3,-2),
	Vector(0,3,-8),
	Vector(-8,15,-15),
	Vector(-15,20,-25),
	Vector(-13,12,-5),
	Vector(-6,6,-3),
	Vector(-2,5,-1),
	Vector(-2,1,-1),
	"fastreload",
	Vector(-1,5,-1),
	Vector(-2,-2,-2),
	Vector(-2,-2,-2),
	Vector(-2,-2,-2),
	Vector(-2,-2,-15),
	Vector(-2,-2,-5),
	"reloadend",
	Vector(0,0,0),
}

SWEP.ReloadAnimRH = {
	Vector(0,0,0)
}

SWEP.ReloadAnimLHAng = {
	Angle(0,0,0),
	Angle(0,0,110),
	Angle(0,0,110),
	Angle(0,0,110),
	Angle(0,0,110),
	Angle(0,0,110),
	Angle(0,0,110),
	Angle(0,0,110),
	Angle(0,0,110),
	Angle(0,0,110),
	Angle(0,0,110),
	Angle(0,0,95),
	Angle(0,0,60),
	Angle(0,0,30),
	Angle(0,0,2),
	Angle(0,0,0),
}

SWEP.ReloadAnimRHAng = {
	Angle(0,0,0),
}

SWEP.ReloadAnimWepAng = {
	Angle(0,0,0),
	Angle(-15,15,-5),
	Angle(-15,15,-15),
	Angle(-10,15,-15),
	Angle(15,0,-15),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,-5),
	Angle(0,5,15),
	Angle(0,5,20),
	Angle(0,5,15),
	Angle(0,5,-15),
	Angle(0,0,2),
	Angle(0,0,0),
}

-- Inspect Assault

SWEP.InspectAnimLH = {
	Vector(0,0,0)
}
SWEP.InspectAnimLHAng = {
	Angle(0,0,0)
}
SWEP.InspectAnimRH = {
	Vector(0,0,0)
}
SWEP.InspectAnimRHAng = {
	Angle(0,0,0)
}
SWEP.InspectAnimWepAng = {
	Angle(0,0,0),
	Angle(15,15,15),
	Angle(15,15,24),
	Angle(15,15,24),
	Angle(15,15,24),
	Angle(15,7,24),
	Angle(10,3,-5),
	Angle(2,3,-15),
	Angle(0,4,-22),
	Angle(0,3,-45),
	Angle(0,3,-45),
	Angle(0,-2,-2),
	Angle(0,0,0)
}
