SWEP.Base = "homigrad_base"
SWEP.Spawnable = false -- hidden: its model is in no addon. Has it come back: set to true and take hgNoModel out
SWEP.hgNoModel = true
SWEP.AdminOnly = false
SWEP.PrintName = "Dissipator NH1997"
SWEP.Author = "Bushmaster Firearms"
SWEP.Instructions = "The Bushmaster-manufactured XM15 Dissipator features a long gas system, a 16-inch barrel, A1-style handguards, a carbine buttstock, and a 100-round Beta C-Mag. Converted for full-auto fire. Chambered in 5.56x45mm."
SWEP.Category = "Weapons - Assault Rifles"
SWEP.Slot = 2
SWEP.SlotPos = 10
SWEP.ViewModel = ""
SWEP.WorldModel = "models/weapons/w_rif_ak47.mdl"
SWEP.WorldModelFake = "models/weapons/custom/xm15_dissipator_NH1997.mdl"

SWEP.FakePos = Vector(-12, 4.3, 7)
SWEP.FakeAng = Angle(0, 0, 0.0)
SWEP.AttachmentPos = Vector(4,1,-27.8)
SWEP.AttachmentAng = Angle(0,0,0)
SWEP.FakeAttachment = "1"
SWEP.ZoomPos = Vector(0, 0.13, 6.25)
SWEP.holsteredPos = Vector(7, 7.5, -5)
SWEP.holsteredAng = Angle(-145, -10, 180)
SWEP.GunCamPos = Vector(4,-15,-6)
SWEP.GunCamAng = Angle(190,-5,-100)

SWEP.FakeEjectBrassATT = "2"

SWEP.FakeViewBobBone = "ValveBiped.Bip01_R_Hand"
SWEP.FakeViewBobBaseBone = "ValveBiped.Bip01_L_UpperArm"
SWEP.ViewPunchDiv = 250

SWEP.FakeReloadSounds = {
	[0.22] = "weapons/universal/uni_crawl_l_03.wav",
	[0.29] = "weapons/arccw_ud/m16/grab.ogg",
	[0.34] = "weapons/arccw_ud/m16/magout.ogg",
	[0.38] = "weapons/ak74/ak74_magout_rattle.wav",
	[0.64] = "weapons/arccw_ud/m16/grab.ogg",
	[0.64] = "weapons/arccw_ud/m16/magin.ogg",
	[0.81] = "weapons/universal/uni_crawl_l_03.wav",
	[0.99] = "weapons/universal/uni_crawl_l_04.wav",
}

SWEP.FakeEmptyReloadSounds = {
	[0.22] = "weapons/universal/uni_crawl_l_03.wav",
	[0.29] = "weapons/arccw_ud/m16/magout_empty.ogg",
	[0.32] = "weapons/ak74/ak74_magout_rattle.wav",
	[0.59] = "weapons/arccw_ud/m16/grab.ogg",
	[0.62] = "weapons/arccw_ud/m16/magin.ogg",
	[0.85] = "weapons/darsu_eft/m4a1/mcx_bolt_out.ogg",    -- Тянем рукоятку назад
	[0.92] = "weapons/darsu_eft/m4a1/mcx_bolt_in.ogg",     -- Отпускаем
}

SWEP.availableAttachments = {
	sight = {
		["mountType"] = {"dovetail","picatinny"},
		["mount"] = {["dovetail"] = Vector(-25, 2.5, -0.45),["picatinny"] = Vector( -25.21, 2.72, -0.25 )},
	},
}

SWEP.AnimList = {
	["idle"] = "idle",
	["reload"] = "reload7",
	["reload_empty"] = "reload_empty7",
}

SWEP.lmagpos = Vector(0,0,0)
SWEP.lmagang = Angle(0,0,0)
SWEP.lmagpos2 = Vector(3,9.5,-16.5)
SWEP.lmagang2 = Angle(0,0,-90)
SWEP.FakeMagDropBone = "magaz"

local vector_full = Vector(1,1,1)
local vector_origin = Vector(0,0,0)

SWEP.MagModel = "models/weapons/arc9/darsu_eft/mods/mag_stanag_beta_c_mag_556x45_100.mdl" 

if CLIENT then
	SWEP.FakeReloadEvents = {	
		-- 1. Прячем магазин на оружии, когда рука его вытаскивает
		[0.25] = function(self,timeMul)
			if self:Clip1() < 1 then
				self:GetWM():ManipulateBoneScale(52, vector_origin) -- 52 - это кость магазина
			end
		end,
        
		-- 2. Спавним физический магазин, который падает на пол
		[0.30] = function(self,timeMul)
			if self:Clip1() < 1 then
				-- Вектор(0,0,-12) - это смещение вниз от кости. Если падает криво, подгони цифры.
				hg.CreateMag( self, Vector(0,0,100) )
			end
		end,
        
		-- 3. Вставляем новый магазин (возвращаем его на оружие)
		[0.60] = function(self,timeMul)
			if self:Clip1() < 1 then
				self:GetWM():ManipulateBoneScale(52, vector_full)
			end
		end
	}
end

function SWEP:ModelCreated(model)
	if CLIENT and self:GetWM() and not isbool(self:GetWM()) and isstring(self.FakeBodyGroups) then
		self:GetWM():SetBodyGroups(self.FakeBodyGroups)
	end
end

SWEP.ReloadHold = nil
SWEP.FakeVPShouldUseHand = false

SWEP.weaponInvCategory = 1
SWEP.CustomEjectAngle = Angle(0, 0, 90)
SWEP.Primary.ClipSize = 100
SWEP.Primary.DefaultClip = 100
SWEP.Primary.Automatic = true
SWEP.Primary.Ammo = "5.56x45 mm"

SWEP.CustomShell = "556x45"

SWEP.ScrappersSlot = "Primary"
SWEP.Primary.Cone = 0
SWEP.Primary.Damage = 35
SWEP.Primary.Spread = 0
SWEP.Primary.Force = 35
SWEP.Primary.Sound = {"m16a4/m16a4_fp.wav", 75, 120, 140}
SWEP.Primary.SoundEmpty = {"zcitysnd/sound/weapons/ak74/handling/ak74_empty.wav", 75, 100, 105, CHAN_WEAPON, 2}
SWEP.Primary.Wait = 0.068
SWEP.ReloadTime = 5.5

SWEP.PPSMuzzleEffect = "pcf_jack_mf_mrifle2"

SWEP.LocalMuzzlePos = Vector(24.985,0.1,3)
SWEP.LocalMuzzleAng = Angle(0.02,0,1)
SWEP.WeaponEyeAngles = Angle(0,0,0)

SWEP.HoldType = "rpg"

SWEP.RHandPos = Vector(-12, -1, 4)
SWEP.LHandPos = Vector(7, -2, -2)
SWEP.Penetration = 11
SWEP.Spray = {}
for i = 1, 30 do
	SWEP.Spray[i] = Angle(-0.01 - math.cos(i) * 0.02, math.cos(i * i) * 0.02, 0) * 0.5
end

SWEP.WepSelectIcon2 = Material("icons/Dissipator_NH1997.png")
SWEP.WepSelectIcon2box = false
SWEP.IconOverride = "entities/arc9_eft_m16a2.png"

SWEP.Ergonomics = 1
SWEP.WorldPos = Vector(5, -0.8, -1.1)
SWEP.WorldAng = Angle(0, 0, 0)
SWEP.UseCustomWorldModel = true
SWEP.attPos = Vector(0.25, -2.1, 28)
SWEP.attAng = Angle(0, 0.4, 0)
SWEP.lengthSub = 25
SWEP.handsAng = Angle(1, -1.5, 0)
SWEP.DistSound = "m16a4/m16a4_dist.wav"

SWEP.weight = 3

SWEP.RHPos = Vector(3,-6,3.5)
SWEP.RHAng = Angle(0,-12,90)
SWEP.LHPos = Vector(15,1,-3.3)
SWEP.LHAng = Angle(-110,-180,0)

SWEP.ShootAnimMul = 3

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

-- Твоя функция обновления костей (оставлена как есть, она правильная)
function SWEP:DrawPost()
    if CLIENT then
        local wm = self:GetWM()
        if IsValid(wm) then
            wm:SetupBones()
        end
    end

    if self.BaseClass and self.BaseClass.DrawPost then
        self.BaseClass.DrawPost(self)
    end
end