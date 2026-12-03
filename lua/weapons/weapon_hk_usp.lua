SWEP.Base = "homigrad_base"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.PrintName = "HK USP"
SWEP.Author = "Heckler & Koch"
SWEP.Instructions = "Pistol chambered in 9x19 mm"
SWEP.Category = "Weapons - Pistols"
SWEP.Slot = 2
SWEP.SlotPos = 10
SWEP.ViewModel = ""
SWEP.WorldModel = "models/weapons/w_pist_usp.mdl"
-- TFA INS2 USP .45 (hkusp addon): bones Slide = 56, Magazine = 62, Bullet_1 = 63, Bullet_2 = 64
SWEP.WorldModelFake = "models/weapons/tfa_ins2/v_pyro_usp45.mdl"

-- The old c_usp_match was ~1.35x bigger; this keeps the new gun's Weapon bone where the old one sat
-- (old: Vector(-17, 2, 3.22))
SWEP.FakePos = Vector(-12.86, 1.54, 2.8)
SWEP.FakeAng = Angle(0, 0, 0)
SWEP.AttachmentPos = Vector(0,0,-0.2)
SWEP.AttachmentAng = Angle(0,0,90)

SWEP.FakeVPShouldUseHand = true
-- the gun bone moves smoothly; the hand snapped at the start of reloads and shook the camera
SWEP.FakeViewBobBone = "Weapon"
SWEP.ViewPunchDiv = 70
SWEP.AnimList = {
	["idle"] = "base_idle",
	["reload"] = "base_reload",
	["reload_empty"] = "base_reload_empty",
}

-- keys = reload progress (anim progress + ~0.16), timed to the model's animations:
-- base_reload:       mag out ~0.07-0.11, new mag seated ~0.60, old mag stowed ~0.70-0.90
-- base_reload_empty: mag ejected ~0.12-0.21, new mag seated ~0.53-0.64, slide release ~0.83
SWEP.FakeReloadSounds = {
	[0.23] = "weapons/tfa_ins2/pyro_uspt/magrelease.wav",
	[0.27] = "weapons/tfa_ins2/pyro_uspt/magout.wav",
	[0.76] = "weapons/tfa_ins2/pyro_uspt/magin.wav",
	[0.80] = "weapons/tfa_ins2/pyro_uspt/maghit.wav",
	[0.95] = "weapons/universal/uni_crawl_l_02.wav",
}

SWEP.FakeEmptyReloadSounds = {
	[0.28] = "weapons/tfa_ins2/pyro_uspt/magrelease.wav",
	[0.32] = "weapons/tfa_ins2/pyro_uspt/magout.wav",
	[0.42] = "weapons/universal/uni_crawl_l_05.wav",
	[0.69] = "weapons/tfa_ins2/pyro_uspt/magin.wav",
	[0.80] = "weapons/tfa_ins2/pyro_uspt/maghit.wav",
	[1.00] = "weapons/tfa_ins2/pyro_uspt/boltrelease.wav",
}
SWEP.MagModel = "models/weapons/upgrades/w_magazine_m45_8.mdl"
SWEP.FakeMagDropBone = 62

SWEP.lmagpos = Vector(2.,0,0)
SWEP.lmagang = Angle(-10,0,0)
SWEP.lmagpos2 = Vector(0,-1.5,0.7)
SWEP.lmagang2 = Angle(0,0,0)

if CLIENT then
	local vector_full = Vector(1, 1, 1)
	local MAG_BONES = {62, 63, 64} -- Magazine, Bullet_1, Bullet_2

	local function setMagVisible(self, visible)
		local wm = self:GetWM()
		if not wm then return end
		local scale = visible and vector_full or vector_origin
		for _, bone in ipairs(MAG_BONES) do
			wm:ManipulateBoneScale(bone, scale)
		end
	end

	-- empty reload: the ejected mag is dropped as a prop, then the fresh one shows up once the left hand has it
	SWEP.FakeReloadEvents = {
		[0.36] = function( self )
			if self:Clip1() < 1 then
				hg.CreateMag( self, Vector(0,0,-50) )
				setMagVisible(self, false)
			end
		end,
		[0.44] = function( self )
			setMagVisible(self, true)
		end,
	}
end

SWEP.WepSelectIcon2 = Material("pwb2/vgui/weapons/usptactical.png")
SWEP.IconOverride = "pwb2/vgui/weapons/usptactical.png"

SWEP.CustomShell = "9x19"
--SWEP.EjectPos = Vector(-5,2,-6)
--SWEP.EjectAng = Angle(-45,-80,0)


SWEP.weight = 1

SWEP.punchmul = 1.5
SWEP.punchspeed = 3

SWEP.ScrappersSlot = "Secondary"

SWEP.LocalMuzzlePos = Vector(3.5,0,1.95) -- new muzzle sits at (4.84, 0, 1.95) in this frame (old: 5.759, 0, 2.18)
SWEP.LocalMuzzleAng = Angle(-0.1,0,0)
SWEP.WeaponEyeAngles = Angle(0,0,0)

SWEP.weaponInvCategory = 2
SWEP.ShellEject = "EjectBrass_9mm"
SWEP.Primary.ClipSize = 15
SWEP.Primary.DefaultClip = 15
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = "9x19 mm Parabellum"
SWEP.Primary.Cone = 0
SWEP.Primary.Damage = 25
SWEP.Primary.Sound = {"weapons/tfa_ins2/pyro_uspt/fp.wav", 75, 90, 100}
SWEP.SupressedSound = {"weapons/tfa_ins2/pyro_uspt/fp_suppressed.wav", 65, 90, 100}
SWEP.Primary.SoundEmpty = {"weapons/tfa_ins2/pyro_uspt/empty.wav", 75, 100, 105, CHAN_WEAPON, 2}
--models/weapons/tfa_ins2/upgrades/laser_pistol.mdl
SWEP.availableAttachments = {
	barrel = {
		[1] = {"supressor3", Vector(-0.2,0,-0.12), {}},
		[2] = {"supressor4", Vector(0,-0.15,0), {}},
		[3] = {"supressor6", Vector(0,0,0), {}},
		["mount"] = Vector(-0.2,0.6,0),
	},
	underbarrel = {
		["mount"] = Vector(12.8, -1.4, -1),
		["mountAngle"] = Angle(0, 0, 90),
		["mountType"] = "picatinny_small"
	},
	--[[grip = {
		["mount"] = Vector(15, 0, 0),
		["mountType"] = "picatinny"
	},--]]
}

SWEP.Primary.Force = 25
SWEP.Primary.Wait = PISTOLS_WAIT
SWEP.ReloadTime = 4
SWEP.ReloadSoundes = {
	"none",
	"weapons/tfa_ins2/usp_tactical/magout.wav",
	"none",
	"none",
	"weapons/tfa_ins2/browninghp/magin.wav",
	"pwb/weapons/fnp45/sliderelease.wav",
	"none",
	"none",
	"none"
}
SWEP.DeploySnd = {"homigrad/weapons/draw_pistol.mp3", 55, 100, 110}
SWEP.HolsterSnd = {"homigrad/weapons/holster_pistol.mp3", 55, 100, 110}
SWEP.HoldType = "revolver"
-- sight line = FakePos + top of the slide in the idle pose (y -1.537, z -0.18), minus the same 0.075
-- the old hand-tuned value sat below its slide top (old: Vector(-9, -0.0138, 2.8327))
SWEP.ZoomPos = Vector(-9, 0, 2.54)

SWEP.RHandPos = Vector(0, -0.5, -1)
SWEP.LHandPos = false
SWEP.SprayRand = {Angle(-0.03, -0.03, 0), Angle(-0.05, 0.03, 0)}
SWEP.Ergonomics = 1.2
SWEP.Penetration = 7
SWEP.WorldPos = Vector(-1, -1.3, -2.3)
SWEP.WorldAng = Angle(0, 0, 0)
SWEP.UseCustomWorldModel = true
SWEP.attPos = Vector(-0.7, -0.1, 0)
SWEP.attAng = Angle(0, 0, 0)
SWEP.lengthSub = 25
SWEP.DistSound = "m9/m9_dist.wav"
SWEP.holsteredBone = "ValveBiped.Bip01_R_Thigh"
SWEP.holsteredPos = Vector(0, -2, 0)
SWEP.holsteredAng = Angle(0, 20, 30)
SWEP.shouldntDrawHolstered = true

--local to head
SWEP.RHPos = Vector(14,-4.5,3)
SWEP.RHAng = Angle(0,-5,90)
--local to rh
SWEP.LHPos = Vector(-1.2,-1.4,-2.8)
SWEP.LHAng = Angle(5,9,-100)

local finger1 = Angle(-25,10,25)
local finger2 = Angle(0,25,0)
local finger3 = Angle(31,1,-25)
local finger4 = Angle(-10,-5,-5)
local finger5 = Angle(0,-65,-15)
local finger6 = Angle(15,-5,-15)

function SWEP:AnimHoldPost()
	--self:BoneSet("r_finger0", vector_zero, finger6)
	--self:BoneSet("l_finger0", vector_zero, finger1)
    --self:BoneSet("l_finger02", vector_zero, finger2)
	--self:BoneSet("l_finger1", vector_zero, finger3)
	--self:BoneSet("r_finger1", vector_zero, finger4)
	--self:BoneSet("r_finger11", vector_zero, finger5)
end

SWEP.ShootAnimMul = 5
SWEP.SightSlideOffset = 1.2

-- Insurgency arm rig: turn its hand bones into the ValveBiped ones TPIK expects (homigrad/cl_ins2_hands.lua)
function SWEP:ModelCreated(model)
	if CLIENT and hg.FixIns2Hands then
		hg.FixIns2Hands(model)
	end
end

-- Slide (bone 56) locks back 1.58 units along its local +Y when empty (matches the model's empty_idle)
local slideOffset = Vector(0, 0, 0)
function SWEP:DrawPost()
	local wep = self:GetWeaponEntity()
	if CLIENT and IsValid(wep) then
		self.shooanim = LerpFT(0.4,self.shooanim or 0,(self:Clip1() > 0 or self.reload) and 0 or 2.2)
		slideOffset[2] = 0.717 * self.shooanim
		wep:ManipulateBonePosition(56, slideOffset, false)
	end
end

--RELOAD ANIMS PISTOL

SWEP.ReloadAnimLH = {
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(-3,-1,-5),
	Vector(-12,1,-22),
	Vector(-12,1,-22),
	Vector(-12,1,-22),
	Vector(-12,1,-22),
	Vector(-2,-1,-3),
	"fastreload",
	Vector(0,0,0),
	"reloadend",
	"reloadend",
}
SWEP.ReloadAnimLHAng = {
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(30,-10,0),
	Angle(60,-20,0),
	Angle(70,-40,0),
	Angle(90,-30,0),
	Angle(40,-20,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
}

SWEP.ReloadAnimRH = {
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(-2,0,0),
	Vector(-1,0,0),
	Vector(0,0,0)
}
SWEP.ReloadAnimRHAng = {
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(15,2,20),
	Angle(15,2,20),
	Angle(0,0,0)
}
SWEP.ReloadAnimWepAng = {
	Angle(0,0,0),
	Angle(5,15,15),
	Angle(-5,21,14),
	Angle(-5,21,14),
	Angle(5,20,13),
	Angle(5,22,13),
	Angle(1,22,13),
	Angle(1,21,13),
	Angle(2,22,12),
	Angle(-5,21,16),
	Angle(-5,22,14),
	Angle(-4,23,13),
	Angle(7,22,8),
	Angle(7,12,3),
	Angle(2,6,1),
	Angle(0,0,0)
}


-- Inspect Assault

SWEP.InspectAnimWepAng = {
	Angle(0,0,0),
	Angle(4,4,15),
	Angle(10,15,25),
	Angle(10,15,25),
	Angle(10,15,25),
	Angle(-6,-15,-15),
	Angle(1,15,-45),
	Angle(15,25,-55),
	Angle(15,25,-55),
	Angle(15,25,-55),
	Angle(0,0,0),
	Angle(0,0,0)
}
