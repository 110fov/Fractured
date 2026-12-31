SWEP.Base = "homigrad_base"
SWEP.Spawnable = false -- hidden: its model is in no addon. Has it come back: set to true and take hgNoModel out
SWEP.hgNoModel = true
SWEP.AdminOnly = false
SWEP.PrintName = "Browning Hi-Power"
SWEP.Author = "Browning Arms Company"
SWEP.Instructions = "The Browning Hi-Power is a single-action, semi-automatic pistol chambered in 9×19mm Parabellum and .40 S&W cartridges."
SWEP.Category = "Weapons - Pistols"
SWEP.Slot = 2
SWEP.SlotPos = 10
SWEP.ViewModel = ""
SWEP.WorldModel = "models/weapons/w_baseplategsh18.mdl"
-- animated Browning Hi-Power (browning addon, bledo's BHP on a CS:GO style arm rig: r_wrist, r_index_low, ...)
-- bones: Base 46, Slidez 49, Mag 50, Bullets 51; materials: 0 hands, 1 sleeves, 2 gun
-- attachment "1" (muzzle) is turned to match the M9's in the fractured copy of the model
SWEP.WorldModelFake = "models/weapons/v_baseplategsh18.mdl"

-- right hand where the M9's goes, gun centred like the M9
SWEP.FakePos = Vector(-11.56, 2.18, 4.23)
SWEP.FakeAng = Angle(0, 0, 0)
SWEP.AttachmentPos = Vector(0,-0.1,0)
SWEP.AttachmentAng = Angle(0,90,0)
SWEP.FakeAttachment = "1"
SWEP.FakeEjectBrassATT = "2"

SWEP.FakeViewBobBone = "Base"
SWEP.ViewPunchDiv = 70

SWEP.AnimList = {
	["idle"] = "idle",
	["reload"] = "reload",
	["reload_empty"] = "reload", -- the model has one reload (starts slide-locked, releases the slide)
}

-- keys = reload progress (anim progress + ~0.16): mag out 0.10-0.15, new mag seated 0.45, slide release 0.65-0.70
-- reload with rounds left: the slide stays forward (see DrawPost), so no slide release
SWEP.FakeReloadSounds = {
	[0.28] = "weapons/tfa_ins2/browninghp/magrelease.wav",
	[0.59] = "weapons/tfa_ins2/browninghp/magin.wav",
}
SWEP.FakeEmptyReloadSounds = {
	[0.28] = "weapons/tfa_ins2/browninghp/magrelease.wav",
	[0.59] = "weapons/tfa_ins2/browninghp/magin.wav",
	[0.82] = "weapons/tfa_ins2/browninghp/boltrelease.wav",
}

SWEP.FakeMagDropBone = 50
SWEP.lmagpos = Vector(0,0,0)
SWEP.lmagang = Angle(0,0,0)
SWEP.lmagpos2 = Vector(0,0,0)
SWEP.lmagang2 = Angle(0,0,0)

if CLIENT then
	local vector_full = Vector(1, 1, 1)
	local vecPochtiZero = Vector(0.01, 0.01, 0.01)
	local MAG_BONES = {50, 51} -- Mag, Bullets

	local function setMagScale(self, scale)
		local wm = self:GetWM()
		if not wm then return end
		for _, bone in ipairs(MAG_BONES) do wm:ManipulateBoneScale(bone, scale) end
	end

	-- empty reload: the ejected mag drops as a prop, the fresh one shows once it's on its way in
	SWEP.FakeReloadEvents = {
		[0.30] = function(self)
			if self:Clip1() < 1 then
				hg.CreateMag(self, Vector(0, 0, -50))
				setMagScale(self, vecPochtiZero)
			end
		end,
		[0.45] = function(self)
			setMagScale(self, vector_full)
		end,
	}
end

SWEP.WepSelectIcon2 = Material("vgui/icons/ico_browning_hi_power.png")
SWEP.IconOverride = "vgui/icons/ico_browning_hi_power.png"

SWEP.CustomShell = "45acp"
SWEP.EjectPos = Vector(0,5,4)
SWEP.EjectAng = Angle(-70,-85,0)
SWEP.punchmul = 2
SWEP.punchspeed = 1
SWEP.weight = 1

SWEP.ScrappersSlot = "Secondary"

SWEP.weaponInvCategory = 2
SWEP.ShellEject = "EjectBrass_9mm"
SWEP.Primary.ClipSize = 10
SWEP.Primary.DefaultClip = 10
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = ".40 SW"
SWEP.Primary.Cone = 0
SWEP.Primary.Damage = 30
SWEP.Primary.Sound = {"weapons/tfa_ins2/usp_tactical/fp1.wav", 75, 90, 100}
SWEP.SupressedSound = {"weapons/tfa_ins2/usp_tactical/fp_suppressed1.wav", 65, 90, 100}
SWEP.Primary.SoundEmpty = {"zcitysnd/sound/weapons/m1911/handling/m1911_empty.wav", 75, 100, 105, CHAN_WEAPON, 2}
SWEP.Primary.Force = 30
SWEP.Primary.Wait = PISTOLS_WAIT
SWEP.ReloadTime = 4 -- the model's reload animation is stretched over this
-- fallback (non-animated) reload sounds
SWEP.ReloadSoundes = {
	"none",
	"weapons/tfa_ins2/browninghp/magrelease.wav",
	"weapons/tfa_ins2/browninghp/magin.wav",
	"weapons/tfa_ins2/browninghp/boltrelease.wav",
	"none",
	"none"
}
SWEP.DeploySnd = {"weapons/tfa_ins2/browninghp/safety.wav", 55, 100, 110}
SWEP.HolsterSnd = {"homigrad/weapons/holster_pistol.mp3", 55, 100, 110}
SWEP.HoldType = "revolver"
-- top of the slide in the idle pose (centre y -2.243, top z -0.517) minus the 0.063 the M9's tuned value sits below its slide
SWEP.ZoomPos = Vector(0, -0.064, 3.65)
SWEP.SprayRand = {Angle(-0.03, -0.03, 0), Angle(-0.05, 0.03, 0)}
SWEP.Ergonomics = 1
SWEP.Penetration = 9
SWEP.WorldPos = Vector(1, -1.5, -1)
SWEP.WorldAng = Angle(0, 0, 0)

-- the model's muzzle sits at (4.81, -0.06, 3.12) in this frame (same offset from it as the M9's value)
SWEP.LocalMuzzlePos = Vector(1.59,0,2.8)
SWEP.LocalMuzzleAng = Angle(0,0,0)
SWEP.WeaponEyeAngles = Angle(0,0,0)

SWEP.handsAng = Angle(-1, 10, 0)
SWEP.UseCustomWorldModel = true
SWEP.attPos = Vector(0, 0, 0)
SWEP.attAng = Angle(-90.125, -90.1, 0)
SWEP.lengthSub = 6
SWEP.DistSound = "m9/m9_dist.wav"
SWEP.holsteredBone = "ValveBiped.Bip01_R_Thigh"
SWEP.holsteredPos = Vector(0, -2, 0)
SWEP.holsteredAng = Angle(0, 20, 30)
SWEP.shouldntDrawHolstered = true
SWEP.availableAttachments = {
	barrel = {
		[1] = {"supressor6", Vector(0,0,0), {}},
		[2] = {"supressor4", Vector(0,0,0), {}},
		["mount"] = Vector(-0.1,0.4,0.03),
	},
}

SWEP.RHandPos = Vector(3, -1, 0)
SWEP.LHandPos = false

--local to head (same hold as the M9)
SWEP.RHPos = Vector(10,-4.5,3)
SWEP.RHAng = Angle(0,-5,90)
--local to rh
SWEP.LHPos = Vector(-1.2,-1.4,-2.8)
SWEP.LHAng = Angle(5,9,-100)

function SWEP:AnimHoldPost()
end
SWEP.ShootAnimMul = 4

local invisible
function SWEP:ModelCreated(model)
	if not CLIENT or not IsValid(model) then return end

	-- the model carries its own arms and sleeves (materials 0 and 1); TPIK uses the player's arms.
	-- engine/occlusionproxy draws nothing (a home-made alpha 0 material showed up as white arms)
	model:SetSubMaterial(0, "engine/occlusionproxy")
	model:SetSubMaterial(1, "engine/occlusionproxy")

	-- CS:GO style arm bones: register them with TPIK and turn them into ValveBiped hands (cl_ins2_hands.lua)
	if hg.FixCsgoHands then hg.FixCsgoHands(model) end
end

-- remember whether this reload started empty (the model has only one, empty-style, reload animation)
function SWEP:ReloadStartPost()
	self.hg_emptyReload = self:Clip1() < 1
end

-- slide (Slidez, bone 49, a root bone) goes back 1.117 along the model's -X (the model's last-shot pose):
-- kicks on each shot, locks back when empty.
-- The reload animation holds the slide back 1.039 until it releases it at 65-70% of the animation; on a
-- reload with rounds left that looks wrong, so the slide is pushed forward by the same amount until then.
local SLIDE_BONE = 49
local RELOAD_SLIDE_BACK = 1.039
local slideOffset = Vector(0, 0, 0)
function SWEP:DrawPost()
	local wep = self:GetWeaponEntity()
	if CLIENT and IsValid(wep) then
		self.shooanim = LerpFT(0.4, self.shooanim or 0, (self:Clip1() > 0 or self.reload) and 0 or 1.8)
		local x = -1.117 * math.Clamp(self.shooanim / 1.8, 0, 1)

		if self.reload and not self.hg_emptyReload and wep:GetSequenceName(wep:GetSequence()) == "reload" then
			local cycle = wep:GetCycle()
			x = x + RELOAD_SLIDE_BACK * math.Clamp((0.70 - cycle) / 0.05, 0, 1)
		end

		slideOffset[1] = x
		wep:ManipulateBonePosition(SLIDE_BONE, slideOffset, false)
	end
end

--RELOAD ANIMS PISTOL (fallback when the animated model isn't used)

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
