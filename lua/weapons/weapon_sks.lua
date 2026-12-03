SWEP.Base = "homigrad_base"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.PrintName = "SKS"
SWEP.Author = "Sergei Gavrilovich Simonov"
SWEP.Instructions = "Semi-automatic carabine chambered in 7.62x39 mm"
SWEP.Category = "Weapons - Sniper Rifles"
SWEP.Slot = 2
SWEP.SlotPos = 10
SWEP.ViewModel = ""
-- [TFA][AT] SKS (sks addon). The old models/weapons/tfa_ins2/w_b2k_sks.mdl isn't installed.
SWEP.WorldModel = "models/smc/weapons/sks/w_sks.mdl"
-- Insurgency rig: Weapon = 0, Magazine = 16, Bullet = 17, Bolt = 18, muzzle attachment on A_Muzzle
-- idle: gun centred at Y -2.3, bore Z -2.86, sight line Z -1.3, muzzle at X 31.82, R Hand (2.56, -3.98, -3.83)
SWEP.WorldModelFake = "models/smc/weapons/sks/v_sks.mdl"

-- same frame as the UMP: right hand where the UMP's sits, gun on the centreline
SWEP.FakePos = Vector(1.17, 2.3, 3.3)
SWEP.FakeAng = Angle(0, 0, 0)
SWEP.FakeAttachment = "muzzle"
SWEP.AttachmentPos = Vector(0, 0, 0)
SWEP.AttachmentAng = Angle(0, 0, 0)
SWEP.attPos = Vector(0, 0, 0)
SWEP.attAng = Angle(0, 0, 0)

SWEP.FakeViewBobBone = "Weapon"
SWEP.ViewPunchDiv = 60

SWEP.AnimList = {
	["idle"] = "base_idle",
	["reload"] = "base_reload",
	["reload_empty"] = "base_reloadempty",
}

-- keys = reload progress (anim progress + ~0.16), timed to the model's animations:
-- base_reload (3.3 s):      mag out 0.24-0.39, new mag in 0.58, seated 0.79
-- base_reloadempty (4.6 s): mag out 0.20-0.32, new mag in 0.46, seated 0.63, bolt release 0.83-0.89
SWEP.FakeReloadSounds = {
	[0.40] = "weapons/ak74/ak74_magout.wav",
	[0.48] = "weapons/ak74/ak74_magout_rattle.wav",
	[0.93] = "weapons/ak74/ak74_magin.wav",
	[0.99] = "weapons/universal/uni_crawl_l_05.wav",
}

SWEP.FakeEmptyReloadSounds = {
	[0.36] = "weapons/ak74/ak74_magout.wav",
	[0.44] = "weapons/ak74/ak74_magout_rattle.wav",
	[0.78] = "weapons/ak74/ak74_magin.wav",
	[0.86] = "weapons/universal/uni_crawl_l_05.wav",
	[1.0] = "weapons/ak74/ak74_boltrelease.wav",
}

SWEP.FakeMagDropBone = 16
SWEP.lmagpos = Vector(0,0,0)
SWEP.lmagang = Angle(0,0,0)
SWEP.lmagpos2 = Vector(0,0,0)
SWEP.lmagang2 = Angle(0,0,0)

local vector_full = Vector(1,1,1)
local vecPochtiZero = Vector(0.01,0.01,0.01)
local MAG_BONE = 16
local BOLT_BONE = 18

if CLIENT then
	-- empty reload: the empty mag is dropped as a prop, the fresh one shows once it's coming back
	SWEP.FakeReloadEvents = {
		[0.48] = function( self, timeMul )
			if self:Clip1() < 1 then
				hg.CreateMag( self, Vector(0,0,-50), nil, true )
				local wm = self:GetWM()
				if wm then wm:ManipulateBoneScale(MAG_BONE, vecPochtiZero) end
			end
		end,
		[0.62] = function( self, timeMul )
			local wm = self:GetWM()
			if wm then wm:ManipulateBoneScale(MAG_BONE, vector_full) end
		end,
	}
end

-- Insurgency arm rig: turn its hand bones into the ValveBiped ones the hands follow
function SWEP:ModelCreated(model)
	if not CLIENT or not IsValid(model) then return end
	if hg.FixIns2Hands then hg.FixIns2Hands(model) end
end

SWEP.ScrappersSlot = "Primary"
SWEP.WepSelectIcon2 = Material("entities/tfa_smc_sks.png")
SWEP.WepSelectIcon2box = false
SWEP.IconOverride = "entities/tfa_smc_sks.png"

if CLIENT then
	killicon.Add("weapon_sks", "vgui/killicons/tfa_smc_sks", Color(255, 255, 255))
end

SWEP.weight = 4
SWEP.weaponInvCategory = 1
SWEP.CustomShell = "762x39"
SWEP.EjectAng = Angle(0,0,0)

SWEP.AutomaticDraw = true
SWEP.Primary.ClipSize = 10
SWEP.Primary.DefaultClip = 10
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = "7.62x39 mm"
SWEP.Primary.Cone = 0
SWEP.Primary.Spread = 0
SWEP.Primary.Damage = 65
SWEP.Primary.Force = 45
SWEP.Primary.Sound = {"smc/sks/sks_1.wav", 80, 92, 102}
SWEP.SupressedSound = {"smc/sks/sks_s1.wav", 65, 92, 102}
SWEP.Primary.SoundEmpty = {"smc/sks/sks_empty.wav", 75, 100, 105, CHAN_WEAPON, 2}

-- suppressors screw onto the muzzle; the old sight / dovetail mounts were for the previous model
SWEP.availableAttachments = {
	barrel = {
		[1] = {"supressor1", Vector(0,0,0), {}},
		[2] = {"supressor6", Vector(0,0,0), {}},
		["mount"] = Vector(0,0,0),
	},
}

SWEP.addSprayMul = 1
SWEP.cameraShakeMul = 2

SWEP.PPSMuzzleEffect = "muzzleflash_m14" -- shared in sh_effects.lua

SWEP.punchmul = 1
SWEP.punchspeed = 1

SWEP.ShockMultiplier = 2

SWEP.handsAng = Angle(3, -0.5, 0)
SWEP.handsAng2 = Angle(-3, -2, 0)

SWEP.Primary.Wait = 0.15
SWEP.NumBullet = 1
SWEP.AnimShootMul = 1
SWEP.AnimShootHandMul = 5
SWEP.ReloadTime = 3.8 -- the model's reloads run 3.3 s / 4.6 s
-- fallback (non-animated) reload sounds
SWEP.ReloadSoundes = {
	"none",
	"none",
	"weapons/ak74/ak74_magout.wav",
	"none",
	"none",
	"weapons/ak74/ak74_magin.wav",
	"none",
	"none",
	"weapons/ak74/ak74_boltrelease.wav",
	"none",
}

-- the model's muzzle in the hand frame (FakePos + A_Muzzle at (31.82, -2.3, -2.86))
SWEP.LocalMuzzlePos = Vector(32.99, 0, 0.44)
SWEP.LocalMuzzleAng = Angle(0,0,0)
SWEP.WeaponEyeAngles = Angle(0,0,0)

SWEP.DeploySnd = {"homigrad/weapons/draw_hmg.mp3", 55, 100, 110}
SWEP.HolsterSnd = {"homigrad/weapons/hmg_holster.mp3", 55, 100, 110}
SWEP.HoldType = "rpg"
-- sight line (rear sight notch to front post) in the hand frame
SWEP.ZoomPos = Vector(-3, 0, 2.0)
SWEP.RHandPos = Vector(-12, -1, 4)
SWEP.LHandPos = Vector(7, -2, -2)
SWEP.SprayRand = {Angle(0.01, -0.01, 0), Angle(-0.01, 0.01, 0)}
SWEP.Ergonomics = 0.7
SWEP.Penetration = 15
SWEP.ZoomFOV = 20
SWEP.WorldPos = Vector(-4, -1, -4)
SWEP.WorldAng = Angle(0, 0, 0)
SWEP.UseCustomWorldModel = true
SWEP.scopemat = Material("decals/scope.png")
SWEP.perekrestie = Material("decals/perekrestie8.png", "smooth")
SWEP.localScopePos = Vector(-21, 3.95, -0.2)
SWEP.scope_blackout = 400
SWEP.maxzoom = 3.5
SWEP.rot = 37
SWEP.FOVMin = 3.5
SWEP.FOVMax = 10
SWEP.huyRotate = 25
SWEP.FOVScoped = 40

SWEP.DistSound = "weapons/tfa_ins2/sks/sks_dist.wav"

SWEP.lengthSub = 15

SWEP.holsteredBone = "ValveBiped.Bip01_Spine2"
SWEP.holsteredPos = Vector(-2, 8, -11)
SWEP.holsteredAng = Angle(210, 0, 180)

--local to head (same hold as the UMP / HK416)
SWEP.RHPos = Vector(2,-7,3.5)
SWEP.RHAng = Angle(0,0,90)
--local to rh
SWEP.LHPos = Vector(12.5,2.2,-4)
SWEP.LHAng = Angle(-110,-180,0)

function SWEP:AnimationPost()
end

-- the bolt kicks back on each shot and stays locked back on an empty magazine
-- (Bolt bone: local +Y is backwards along the barrel)
local boltVec = Vector(0, 0, 0)
function SWEP:DrawPost()
	if not CLIENT then return end
	local wm = self:GetWM()
	if not IsValid(wm) then return end

	self.boltKick = Lerp(FrameTime() * 12, self.boltKick or 0, 0)
	if (self.lastShootSeen or 0) ~= (self.lastShoot or 0) then
		self.lastShootSeen = self.lastShoot
		self.boltKick = 1
	end

	local back
	if self.reload then
		back = 0 -- the reload animations move the bolt themselves
	elseif self:Clip1() < 1 then
		back = 3.5
	else
		back = 3.5 * self.boltKick
	end

	boltVec[2] = back
	wm:ManipulateBonePosition(BOLT_BONE, boltVec, false)
end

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
