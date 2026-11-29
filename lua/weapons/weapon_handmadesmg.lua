SWEP.Base = "homigrad_base"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.PrintName = "Handmade SMG"
SWEP.Author = "S-199 Smirnof/Vasilisk"
SWEP.Instructions = "Improvised submachine gun chambered in .22 LR\n\nRate of fire 444 rounds per minute"
SWEP.Category = "Weapons - Machine-Pistols"
SWEP.Slot = 2
SWEP.SlotPos = 11
SWEP.ViewModel = ""
SWEP.WorldModel = "models/weapons/handmadesmg/w_handmadesmg1.mdl"
SWEP.WorldModelFake = "models/weapons/handmadesmg/c_handmadesmg1.mdl"

-- Model space (c_handmadesmg1.mdl, taken from the vertex data):
--   pistol grip / magwell ~ Vector(29, 0, -27)
--   muzzle tip            ~ Vector(38.4, 0, -24.7)
-- FakePos puts the grip where the right hand bone is, so the gun is held correctly.
SWEP.FakePos = Vector(-6, 2.5, 3.5)
SWEP.FakeAng = Angle(0, 0, 0)
SWEP.WorldPos = Vector(0, 0, 0)
SWEP.WorldAng = Angle(0, 0, 0)
SWEP.AttachmentPos = Vector(0, 0, 0)
SWEP.AttachmentAng = Angle(0, 0, 0)
SWEP.FakeAttachment = "1"
SWEP.FakeEjectBrassATT = "2"

-- LocalMuzzlePos is measured in the frame before FakePos is applied,
-- so it is (model muzzle + FakePos).
-- Model muzzle is the "1" attachment at (36.23, 0.15, -25.07).
SWEP.LocalMuzzlePos = Vector(7.2, 0.15, 1.9)
SWEP.LocalMuzzleAng = Angle(0, 0, 0)
SWEP.WeaponEyeAngles = Angle(0, 0, 0)

SWEP.AnimList = {
	["idle"] = "idle",
	["reload"] = "reload_tac",
	["reload_empty"] = "reload_empty",
}

SWEP.FakeReloadSounds = {
	[0.35] = "weapons/handmadesmg/out.wav",
	[0.70] = "weapons/handmadesmg/in.wav",
}

SWEP.FakeEmptyReloadSounds = {
	[0.35] = "weapons/handmadesmg/out.wav",
	[0.70] = "weapons/handmadesmg/in.wav",
	[0.90] = "weapons/handmadesmg/release.wav",
}

SWEP.FakeViewBobBone = "ValveBiped.Bip01_R_Hand"
SWEP.FakeViewBobBaseBone = "ValveBiped.Bip01_R_UpperArm"
SWEP.ViewPunchDiv = 70

SWEP.WepSelectIcon2 = Material("entities/tfa_handmadesmg_2.png")
SWEP.WepSelectIcon2box = true
SWEP.IconOverride = "entities/tfa_handmadesmg_2.png"

SWEP.CustomShell = ".22lr"
SWEP.ShellEject = "ShellEject"
SWEP.punchmul = 0.4
SWEP.punchspeed = 3
SWEP.weight = 1.3
SWEP.AnimShootHandMul = 0.05
SWEP.ScrappersSlot = "Secondary"
SWEP.weaponInvCategory = 2

SWEP.PPSMuzzleEffect = "pcf_jack_mf_tpistol"

SWEP.HoldType = "revolver"
-- Iron sights: camera sits behind the receiver on the sight line
-- (hg.ZoomPos is in the pre-FakePos frame, i.e. model point + FakePos).
SWEP.ZoomPos = Vector(-1, 0.2, 2.7)
SWEP.RHandPos = Vector(3, -1, 2)
SWEP.LHandPos = Vector(7, -2, -2)
SWEP.Spray = {}
for i = 1, 20 do
	SWEP.Spray[i] = Angle(-0.01 - math.cos(i) * 0.02, math.cos(i ^ 3) * 0.04, 0)
end

SWEP.Ergonomics = 1.2
SWEP.Penetration = 4
SWEP.UseCustomWorldModel = true
SWEP.lengthSub = 20

--local to head
SWEP.RHPos = Vector(10, -5, 4)
SWEP.RHAng = Angle(0, -5, 90)
--local to rh
SWEP.LHPos = Vector(11, 1, -2.5)
SWEP.LHAng = Angle(-110, -180, 0)

SWEP.AmmoTypes2 = {
	[".22 Long Rifle"] = {
		[1] = {".22 Long Rifle"},
	},
}

SWEP.Primary.ClipSize = 20
SWEP.Primary.DefaultClip = 20
SWEP.Primary.Automatic = true
SWEP.Primary.Ammo = ".22 Long Rifle"
SWEP.Primary.Cone = 0
SWEP.Primary.Damage = 16
SWEP.Primary.Spread = 0
SWEP.Primary.Force = 20
SWEP.Primary.Sound = {"weapons/handmadesmg/fire.wav", 80, 95, 105}
SWEP.Primary.SoundEmpty = {"weapons/handmadesmg/release.wav", 70, 100, 105}
SWEP.Primary.Wait = 60 / 444
SWEP.ReloadTime = 4

SWEP.DeploySnd = {"weapons/handmadesmg/deploy1.wav", 55, 100, 110}
SWEP.HolsterSnd = {"homigrad/weapons/holster_pistol.mp3", 55, 100, 110}
SWEP.DistSound = ""

SWEP.ReloadAnimLH = {
	Vector(0, 0, 0),
	Vector(0, -2, -2),
	Vector(-15, -2, -7),
	Vector(-15, -2, -15),
	Vector(0, 0, 0),
	Vector(0, 0, 0),
	Vector(0, 0, 0),
	"fastreload",
	Vector(5, 0, 5),
	Vector(-2, 1, 1),
	Vector(-2, 1, 1),
	Vector(-2, 1, 1),
	Vector(0, 0, 0),
	"reloadend",
	Vector(0, 0, 0)
}

SWEP.ReloadAnimLHAng = {
	Angle(0, 0, 0),
	Angle(0, 0, -40),
	Angle(0, 0, -90),
	Angle(0, 0, -90),
	Angle(0, 0, -60),
	Angle(0, 0, -20),
	Angle(0, 0, 0),
	Angle(-35, 0, 0),
	Angle(-55, 0, 0),
	Angle(-75, 0, 0),
	Angle(-75, 0, 0),
	Angle(-75, 0, 0),
	Angle(-25, 0, 0),
	Angle(0, 0, 0),
}

SWEP.ReloadAnimRH = {
	Vector(0, 0, 0)
}

SWEP.ReloadAnimRHAng = {
	Angle(0, 0, 0)
}

SWEP.ReloadAnimWepAng = {
	Angle(0, 0, 0),
	Angle(0, 15, 15),
	Angle(15, 15, 15),
	Angle(-5, 15, 15),
	Angle(0, 0, -5),
	Angle(0, 0, -15),
	Angle(-25, 0, -15),
	Angle(-15, 0, -15),
	Angle(0, 0, 0)
}

SWEP.InspectAnimWepAng = {
	Angle(0, 0, 0),
	Angle(4, 4, 15),
	Angle(10, 15, 25),
	Angle(10, 15, 25),
	Angle(10, 15, 25),
	Angle(-6, -15, -15),
	Angle(1, 15, -45),
	Angle(15, 25, -55),
	Angle(15, 25, -55),
	Angle(15, 25, -55),
	Angle(0, 0, 0),
	Angle(0, 0, 0)
}
