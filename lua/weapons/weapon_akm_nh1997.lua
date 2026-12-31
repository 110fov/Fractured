SWEP.Base = "homigrad_base"
SWEP.Spawnable = false -- hidden: its model is in no addon. Has it come back: set to true and take hgNoModel out
SWEP.hgNoModel = true
SWEP.AdminOnly = false
SWEP.PrintName = "AKM NH1997"
SWEP.Author = "Romanian WASR / Norinco"
SWEP.Instructions = "A Romanian civilian AK converted to full-auto fire. It has been modernized with a dong grip and a Romanian folding stock, and is equipped with a Chinese 75-round drum magazine. Chambered in 7.62x39mm."
SWEP.Category = "Weapons - Assault Rifles"
SWEP.Slot = 2
SWEP.SlotPos = 10
SWEP.ViewModel = ""
SWEP.WorldModel = "models/weapons/w_rif_ak47.mdl"
SWEP.WorldModelFake = "models/weapons/custom/akm_NH1997.mdl"

SWEP.FakePos = Vector(-8, 3.5, 6.5)
SWEP.FakeAng = Angle(-1, 0.25, 5.5)
SWEP.AttachmentPos = Vector(3,3,-26.8)
SWEP.AttachmentAng = Angle(0,-1.5,0)
SWEP.FakeAttachment = "1"
SWEP.FakeBodyGroups = "01010080102"
SWEP.holsteredPos = Vector(7, 9.5, -5)

SWEP.FakeEjectBrassATT = "2"
SWEP.FakeViewBobBone = "CAM_Homefield"
SWEP.FakeViewBobBone = "ValveBiped.Bip01_R_Hand"
SWEP.FakeViewBobBaseBone = "ValveBiped.Bip01_L_UpperArm"
SWEP.ViewPunchDiv = 300
SWEP.FakeMagDropBone = 57

SWEP.FakeReloadSounds = {
	[0.2] = "weapons/newakm/akmm_magout.wav",
	[0.38] = "weapons/newakm/akmm_magout_rattle.wav",
	[0.65] = "weapons/newakm/akmm_magin.wav",
	[0.81] = "weapons/universal/uni_crawl_l_03.wav",
	[0.99] = "weapons/universal/uni_crawl_l_04.wav",
}

SWEP.FakeEmptyReloadSounds = {
	[0.2] = "weapons/newakm/akmm_magout.wav",
	[0.4] = "weapons/newakm/akmm_magout_rattle.wav",
	[0.60] = "weapons/newakm/akmm_magin.wav",
	[0.83] = "weapons/newakm/akmm_boltback.wav",
	[0.86] = "weapons/newakm/akmm_boltrelease.wav",
	[1.01] = "weapons/universal/uni_crawl_l_04.wav",
}

SWEP.MagModel = "models/lzuhagany/dayz/akpack/ammo/drum mag.mdl"

SWEP.lmagpos = Vector(0,0,1)
SWEP.lmagang = Angle(30,0,0)
SWEP.lmagpos2 = Vector(0,-2.5,1)
SWEP.lmagang2 = Angle(0,0,-90)

SWEP.AnimList = {
    ["idle"] = "idle",
    ["fire"] = "fire",
    ["reload"] = "reload_drum",         -- Анимация для барабана
    ["reload_empty"] = "reload_drum_empty", -- Пустая для барабана
    ["sprint"] = "sprint_idle",
}

-- УДАЛЕНЫ: AnimsEvents, FakeReloadEvents, ModelCreated, DrawPost
-- Модель TFA сама управляет затвором через свои анимации

SWEP.GunCamPos = Vector(4,-15,-6)
SWEP.GunCamAng = Angle(190,-5,-100)

SWEP.ReloadHold = nil
SWEP.FakeVPShouldUseHand = false

SWEP.weaponInvCategory = 1
SWEP.Primary.ClipSize = 75
SWEP.Primary.DefaultClip = 75
SWEP.Primary.Automatic = true
SWEP.Primary.Ammo = "7.62x39 mm"
SWEP.Primary.Cone = 0
SWEP.Primary.Damage = 50
SWEP.Primary.Spread = 0
SWEP.Primary.Force = 50
SWEP.ShockMultiplier = 2

SWEP.Primary.Sound = {"weapons/newakm/akmm_tp.wav", 85, 90, 100}
SWEP.Primary.SoundFP = {"weapons/newakm/akmm_fp.wav", 85, 90, 100}
SWEP.SupressedSound = {"weapons/newakm/akmm_suppressed_tp.wav", 65, 90, 100}
SWEP.SupressedSoundFP = {"weapons/newakm/akmm_suppressed_fp.wav", 65, 90, 100}
SWEP.Primary.SoundEmpty = {"weapons/newakm/akmm_empty.wav", 75, 100, 105, CHAN_WEAPON, 2}
SWEP.DistSound = "weapons/newakm/akmm_dist.wav"

SWEP.WepSelectIcon2 = Material("pwb/sprites/akm.png")
SWEP.IconOverride = "entities/AK_NH1997.png"
SWEP.ScrappersSlot = "Primary"

SWEP.StartAtt = {"grip_akdong"}

SWEP.availableAttachments = {
	grip = {
		["mount"] = Vector(-15.8, -1.2, -0.5), 
		["mountType"] = "ak74", -- ОБЯЗАТЕЛЬНО ak74, иначе игра сломает слот!
		[1] = {"grip_akdong", Vector(0,0,0), {}}, -- Оставляем в списке
	},
}
SWEP.Primary.Wait = 0.095
SWEP.ReloadTime = 6.5

SWEP.LocalMuzzlePos = Vector(27,1,4.741)
SWEP.LocalMuzzleAng = Angle(-2,0,0)
SWEP.WeaponEyeAngles = Angle(0,0,0)

SWEP.PPSMuzzleEffect = "pcf_jack_mf_mrifle1"

SWEP.HoldType = "rpg"
SWEP.ZoomPos = Vector(0, 0.95, 5.15)

SWEP.RHandPos = Vector(-12, -1, 4)
SWEP.LHandPos = Vector(7, -3, -2)
SWEP.Spray = {}
for i = 1, 30 do
	SWEP.Spray[i] = Angle(-0.02 - math.cos(i) * 0.03, math.cos(i * i) * 0.02, 0) * 2
end

SWEP.Ergonomics = 0.8
SWEP.CustomShell = "762x39"
SWEP.Penetration = 15
SWEP.WorldPos = Vector(4, -1, -1.5)
SWEP.WorldAng = Angle(0, 0, 0)
SWEP.UseCustomWorldModel = true
SWEP.attPos = Vector(0.2, -2.6, 27)
SWEP.attAng = Angle(-0, 0.3, 0)
SWEP.lengthSub = 20
SWEP.handsAng = Angle(3, -1, 0)
SWEP.AimHands = Vector(-4, 0.5, -4)

SWEP.weight = 4

SWEP.RHPos = Vector(3,-6.5,3.5)
SWEP.RHAng = Angle(0,-8,90)
SWEP.LHPos = Vector(15,1.5,-3.5)
SWEP.LHAng = Angle(-110,-180,0)

SWEP.ShootAnimMul = 7

function SWEP:AnimHoldPost()
end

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
function SWEP:DrawPost()
	local wep = self:GetWeaponEntity()
	if CLIENT and IsValid(wep) then
		-- Двигаем затвор при выстреле (используем кость vm_bolt из твоего QC)
		local boltID = wep:LookupBone("vm_bolt") or wep:LookupBone("bolt")
        
		if boltID then
			self.shooanim = Lerp(FrameTime()*15, self.shooanim or 0, self.ReloadSlideOffset)
			-- Двигаем затвор назад по оси Y (если дергается вверх/вниз, поменяй на vec[3] = -2)
			wep:ManipulateBonePosition(boltID, Vector(0, 1 * self.shooanim, 0), false)
		end
	end
end
