SWEP.Base = "homigrad_base"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.PrintName = "SG 552 Commando"
SWEP.Author = "Swiss Arms AG"
SWEP.Instructions = "Automatic rifle chambered in 5.56×45 mm\n\nRate of fire 700 rounds per minute"
SWEP.Category = "Weapons - Assault Rifles"
SWEP.Slot = 2
SWEP.SlotPos = 10
SWEP.ViewModel = ""
SWEP.WorldModel = "models/weapons/w_rif_sg552.mdl"
-- animated model with hands rig: sequences idle / shoot1 / reload / reload_empty
SWEP.WorldModelFake = "models/pwb/weapons/w_sg552.mdl"
SWEP.FakePos = Vector(-20, 6, 4)
SWEP.FakeAng = Angle(0, 0, 0)
-- the model's "muzzle" attachment is exported at the wrong scale, this offset compensates for it
SWEP.AttachmentPos = Vector(-565.5,-49,221.81)
SWEP.AttachmentAng = Angle(180,0,0)
SWEP.FakeAttachment = "muzzle"
SWEP.FakeEjectBrassATT = "ejectbrass"

SWEP.FakeViewBobBone = "ValveBiped.Bip01_R_Hand"
SWEP.FakeViewBobBaseBone = "ValveBiped.Bip01_L_UpperArm"
SWEP.ViewPunchDiv = 70

SWEP.AnimList = {
	["idle"] = "idle",
	["shoot"] = "shoot1",
	["reload"] = "reload",
	["reload_empty"] = "reload_empty",
}

-- keys are reload progress (anim progress + ~0.16), timed to the model's animations:
-- reload:       mag out ~0.30, mag seated ~0.80
-- reload_empty: mag out ~0.24, mag seated ~0.62, bolt back ~0.81, bolt forward ~0.88
SWEP.FakeReloadSounds = {
	[0.30] = "weapons/universal/uni_crawl_l_03.wav",
	[0.46] = "pwb2/weapons/m4a1/ru-556 clip out 1.wav",
	[0.96] = "pwb2/weapons/m4a1/ru-556 clip in 2.wav",
	[1.10] = "weapons/universal/uni_crawl_l_04.wav",
}

SWEP.FakeEmptyReloadSounds = {
	[0.26] = "weapons/universal/uni_crawl_l_03.wav",
	[0.40] = "pwb2/weapons/m4a1/ru-556 clip out 1.wav",
	[0.78] = "pwb2/weapons/m4a1/ru-556 clip in 2.wav",
	[0.97] = "pwb2/weapons/m4a1/ru-556 bolt back.wav",
	[1.04] = "pwb2/weapons/m4a1/ru-556 bolt forward.wav",
}
SWEP.DOZVUK = true

if CLIENT then
	-- the empty mag leaves the gun and the fresh one comes back in around 0.55
	SWEP.FakeReloadEvents = {
		[0.16] = function(self, timeMul)
			self.sg552NewMag = false
		end,
		[0.55] = function(self, timeMul)
			self.sg552NewMag = true
		end,
	}
end

SWEP.GetDebug = false
SWEP.CanEpicRun = false
SWEP.lmagpos = Vector(0,0,0)
SWEP.lmagang = Angle(0,0,0)
SWEP.lmagpos2 = Vector(0,2,-6)
SWEP.lmagang2 = Angle(0,0,-90)

SWEP.WepSelectIcon2 = Material("pwb/sprites/sg552.png")
SWEP.IconOverride = "entities/weapon_pwb_sg552.png"
SWEP.ScrappersSlot = "Primary"
SWEP.weaponInvCategory = 1
SWEP.dwr_customIsSuppressed = true
SWEP.Primary.ClipSize = 30
SWEP.Primary.DefaultClip = 30
SWEP.Primary.Automatic = true
SWEP.Primary.Ammo = "5.56x45 mm"
SWEP.Primary.Cone = 0
SWEP.Primary.Damage = 44
SWEP.Primary.Spread = 0
SWEP.Primary.Force = 35
SWEP.Primary.Sound = {"m16a4/m16a4_fp.wav", 85, 80, 90}
SWEP.SupressedSound = {"sounds_zcity/sg552/supressor.wav", 65, 90, 100}
SWEP.Primary.Wait = 0.07
SWEP.ReloadTime = 3.8
-- fallback (non-animated) reload sounds
SWEP.ReloadSoundes = {
	"none",
	"none",
	"pwb2/weapons/m4a1/ru-556 clip out 1.wav",
	"none",
	"none",
	"pwb2/weapons/m4a1/ru-556 clip in 2.wav",
	"none",
	"none",
	"none",
	"pwb2/weapons/m4a1/ru-556 bolt back.wav",
	"none",
	"pwb2/weapons/m4a1/ru-556 bolt forward.wav",
	"none",
	"none",
	"none",
	"none"
}
SWEP.PPSMuzzleEffect = "pcf_jack_mf_mrifle1"
SWEP.LocalMuzzlePos = Vector(0,0,5)
SWEP.LocalMuzzleAng = Angle(0,0,0)
SWEP.WeaponEyeAngles = Angle(0,0,0)

SWEP.HoldType = "rpg"
SWEP.ZoomPos = Vector(0, 0.36, 5.55)
SWEP.RHandPos = Vector(-5, -1, 1)
SWEP.LHandPos = Vector(7, -2, -2)
SWEP.ShockMultiplier = 3
SWEP.CustomShell = "556x45"
SWEP.EjectPos = Vector(6,20,0)
SWEP.EjectAng = Angle(0,90,0)

SWEP.weight = 3

SWEP.Spray = {}
for i = 1, 30 do
	SWEP.Spray[i] = Angle(-0.02 - math.cos(i) * 0.01, math.cos(i * i) * 0.04, 0) * 1
end

SWEP.Ergonomics = 0.9
SWEP.Penetration = 13
SWEP.WorldPos = Vector(7, -0, 0)
SWEP.WorldAng = Angle(0, 0, 0)
SWEP.UseCustomWorldModel = true
SWEP.attPos = Vector(-12, -0, 0.5)
SWEP.attAng = Angle(-0, 0, 0)
SWEP.lengthSub = 25
SWEP.handsAng = Angle(0, 0, 0)
SWEP.Supressor = true
SWEP.SetSupressor = false
SWEP.availableAttachments = {
	barrel = {
		[1] = {"supressor2", Vector(0,0,0), {}},
		["mount"] = Vector(-0.8, -0.3, 0.5),
		["mountAngle"] = Angle(0,0,0),
	},
	sight = {
		["mountType"] = {"picatinny","dovetail",},
		["mount"] = {["picatinny"] = Vector(-14, 1.26, 0.37), ["dovetail"] = Vector(-2.2, -0.9, 0.5), },
		["mountAngle"] = Angle(0,0,0),
	},
}

--local to head
SWEP.RHPos = Vector(4,-5.5,3.5)
SWEP.RHAng = Angle(0,-15,90)
--local to rh
SWEP.LHPos = Vector(12,0.2,-3.5)
SWEP.LHAng = Angle(-110,-180,5)

SWEP.ShootAnimMul = 4

function SWEP:AnimHoldPost()

end

local vector_full = Vector(1,1,1)
local vector_hidden = Vector(0,0,0)

-- hide the rounds in the mag when it's empty (until a fresh mag is inserted)
function SWEP:DrawPost()
	if not CLIENT then return end
	local wm = self:GetWM()
	if not wm then return end

	if wm.sg552Bullets == nil then
		local b1, b2 = wm:LookupBone("bullet1"), wm:LookupBone("bullet2")
		wm.sg552Bullets = (b1 and b2) and {b1, b2} or false
	end
	if not wm.sg552Bullets then return end

	local show = self:Clip1() > 0 or (self.reload ~= nil and self.sg552NewMag)
	local scale = show and vector_full or vector_hidden
	for _, bone in ipairs(wm.sg552Bullets) do
		wm:ManipulateBoneScale(bone, scale)
	end
end

-- RELOAD ANIM (fallback when the animated model isn't used)
SWEP.ReloadAnimLH = {
	Vector(0,0,0),
	Vector(-0.5,1.5,-5),
	Vector(-0.5,1.5,-5),
	Vector(-0.5,1.5,-5),
	Vector(-6,7,-9),
	Vector(-15,7,-15),
	Vector(-15,6,-15),
	Vector(-13,5,-5),
	Vector(-0.5,1.5,-5),
	Vector(-0.5,1.5,-5),
	Vector(-0.5,1.5,-5),
	"fastreload",
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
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
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,1),
	Vector(8,1,2),
	Vector(6,4.5,-4),
	Vector(6,4.5,-4),
	Vector(6,4.5,-4),
	Vector(1,4.5,-3),
	Vector(1,4.5,-2),
	Vector(0,4,-2),
	Vector(0,5,0),
	"reloadend",
	Vector(-2,2,1),
	Vector(0,0,0),
}

SWEP.ReloadAnimLHAng = {
	Angle(0,0,0),
	Angle(-90,0,110),
	Angle(-90,0,110),
	Angle(-90,0,110),
	Angle(-70,0,110),
	Angle(-50,0,110),
	Angle(-90,0,110),
	Angle(-90,0,110),
	Angle(-90,0,110),
	Angle(-90,0,110),
	Angle(-90,0,110),
	Angle(-60,0,95),
	Angle(0,0,60),
	Angle(0,0,30),
	Angle(0,0,2),
	Angle(0,0,0),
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
	Angle(20,0,-60),
	Angle(20,0,-60),
	Angle(20,0,-60),
	Angle(0,0,0),
}

SWEP.ReloadAnimWepAng = {
	Angle(0,0,0),
	Angle(-15,15,-17),
	Angle(-14,14,-22),
	Angle(-10,15,-24),
	Angle(12,14,-23),
	Angle(11,15,-20),
	Angle(12,14,-19),
	Angle(11,14,-20),
	Angle(7,17,-22),
	Angle(0,14,-21),
	Angle(0,15,-22),
	Angle(0,24,-23),
	Angle(0,25,-22),
	Angle(-15,24,-25),
	Angle(-15,25,-23),
	Angle(5,0,2),
	Angle(0,0,0),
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

local function backToIdle(self)
	if IsValid(self) and not self.reload then
		self:PlayAnim("idle", 1, not self.NoIdleLoop)
	end
end

function SWEP:PostFireBullet(bullet)
	if CLIENT and self:ShouldUseFakeModel() then
		-- shoot1 ends with the bolt held back, so return to idle once it finishes
		self:PlayAnim("shoot", 0.1, false, backToIdle)
	end
end
