SWEP.Base = "homigrad_base"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.PrintName = "Nailgun"
SWEP.Author = "Made In China"
SWEP.Instructions = "Гвоздемет который может убить"
SWEP.Category = "Weapons - Pistols"
SWEP.Slot = 2
SWEP.SlotPos = 10
SWEP.ViewModel = ""
SWEP.WorldModel = "models/weapons/nail_gun/w_smg1.mdl"

SWEP.WepSelectIcon2 = Material("vgui/entities/tfa_bocw_nailgun")
SWEP.IconOverride = "vgui/entities/tfa_bocw_nailgun"

SWEP.weaponInvCategory = 2
SWEP.CustomShell = "9x19"
SWEP.EjectPos = Vector(0,3,2)
SWEP.EjectAng = Angle(-80,-90,0)

SWEP.IsPistol = true
SWEP.podkid = 0.5

SWEP.ScrappersSlot = "Secondary"

SWEP.Primary.ClipSize = 50
SWEP.Primary.DefaultClip = 50
SWEP.Primary.Automatic = true
SWEP.Primary.Ammo = "Nail Gun Nails"
SWEP.Primary.Cone = 0
SWEP.Primary.Damage = 5
SWEP.Primary.Sound = {"weapons/tfa_ins2/m1911/m1911_fire.wav", 75, 90, 100}
SWEP.Primary.SoundEmpty = {"weapons/tfa_ins2/m1911/m1911_empty.wav", 75, 100, 105, CHAN_WEAPON, 2}
SWEP.Primary.Force = 2
SWEP.Primary.Wait = PISTOLS_WAIT
SWEP.ReloadTime = 4.5
SWEP.ReloadSoundes = {
	"none",
	"none",
	"weapons/tfa_ins2/mp5k/mp5k_magout.wav",
	"none",
	"none",
	"weapons/tfa_ins2/browninghp/magin.wav",
	"weapons/tfa_ins2/browninghp/maghit.wav",
	"weapons/tfa_ins2/browninghp/boltback.wav",
	"none",
	"none",
	"weapons/tfa_ins2/browninghp/boltrelease.wav",
	"none",
	"none",
	"none",
	"none"
}

SWEP.DeploySnd = {"homigrad/weapons/draw_pistol.mp3", 55, 100, 110}
SWEP.HolsterSnd = {"homigrad/weapons/holster_pistol.mp3", 55, 100, 110}
SWEP.HoldType = "rpg"
SWEP.ZoomPos = Vector(-3, 0.1224, 1.7109)
SWEP.RHandPos = Vector(-5, -0.5, -1)
SWEP.LHandPos = false
SWEP.SprayRand = {Angle(-0.05, -0.05, 0), Angle(-0.07, 0.07, 0)}
SWEP.Ergonomics = 0.7
SWEP.Penetration = 6
SWEP.WorldPos = Vector(5.5, -1, -4.5)
SWEP.WorldAng = Angle(0, 0, 0)
SWEP.UseCustomWorldModel = true
SWEP.lengthSub = 25
SWEP.DistSound = "m9/m9_dist.wav"
SWEP.shouldntDrawHolstered = true
SWEP.weight = 0.85
SWEP.PPSMuzzleEffect = false
SWEP.LocalMuzzlePos = Vector(6,0.15,0)
SWEP.LocalMuzzleAng = Angle(1.5,0.002,0)
SWEP.WeaponEyeAngles = Angle(0,0,0)

--local to head
SWEP.RHPos = Vector(8,-5,3)
SWEP.RHAng = Angle(0,-2,90)
--local to rh
SWEP.LHPos = Vector(4.5,-2,-2.5)
SWEP.LHAng = Angle(-5,0,-90)


local finger1 = Angle(-20, 40, 10)
local finger2 = Angle(10, -15, 10)
local finger3 = Angle(10, -70, 10)
local finger4 = Angle(-10, -10, 30)
local finger5 = Angle(10, -30, 10)
local finger6 = Angle(-20, 0, -10)

function SWEP:AnimHoldPost(model)

end

function SWEP:Shoot(override)
	if not self:CanPrimaryAttack() then return false end
	if not self:CanUse() then return false end
	if self:Clip1() == 0 then return end
	local primary = self.Primary
	if not self.drawBullet then
		self.LastPrimaryDryFire = CurTime()
		self:PrimaryShootEmpty()
		primary.Automatic = false
		return false
	end
	local owner = self:GetOwner()
	if primary.Next > CurTime() then return false end
	if (primary.NextFire or 0) > CurTime() then return false end
	primary.Next = CurTime() + primary.Wait
	self:SetLastShootTime(CurTime())
	primary.Automatic = weapons.Get(self:GetClass()).Primary.Automatic
	
	local tr,pos,ang = self:GetTrace(true)
	local owner = self:GetOwner()
	
	if SERVER then
		local dist, point = util.DistanceToLine(pos, pos - ang:Forward() * 50, owner:EyePos())

		--if(GetGlobalBool("PhysBullets_ReplaceDefault", false))then
		local bullet = {}
			-- bullet.Num = 1
		bullet.Pos = point
		bullet.Dir = ang:Forward()
		bullet.Speed = 500
			-- bullet.Force = ammotype.Force or primary.Force
		bullet.Damage = 5
		bullet.Force = 3
		bullet.Size = 0.5
			-- bullet.Spread = ammotype.Spread or self.Primary.Spread or 0
		bullet.AmmoType = "Nail Gun Nails"
		bullet.Attacker = owner.suiciding and Entity(0) or owner
		bullet.IgnoreEntity = not owner.suiciding and (owner.InVehicle and owner:InVehicle() and owner:GetVehicle() or hg.GetCurrentCharacter(owner)) or nil
			-- bullet.Callback = bulletHit
			-- bullet.TracerName = self.Tracer or "nil"
			-- bullet.Speed = ammotype.Speed
			-- bullet.Distance = ammotype.Distance or 56756
		bullet.Penetration = 10

		hg.PhysBullet.CreateBullet(bullet)
			-- self:FireBullets(bullet)
		--else
		--	local projectile = ents.Create("crossbow_projectile")
		--	projectile:SetPos(point)
		--	projectile:SetAngles(ang)
		--	projectile:Spawn()
		--	projectile.Penetration = -(-self.Penetration)
--
		--	local phys = projectile:GetPhysicsObject()
		--	if IsValid(phys) then
		--		phys:SetVelocity(self:GetOwner():GetVelocity() + ang:Forward() * 9000)
		--	end
		--end
	end

	self:EmitShoot()
	self:PrimarySpread()
	self:TakePrimaryAmmo(1)
	self:GetWM():SetSkin(0)
	self:PlayAnim("fire",1,false,nil,false,false,true)
end

--RELOAD ANIMS SMG????

SWEP.ReloadAnimLH = {
	Vector(0,0,0),
	Vector(0,-2,-2),
	Vector(-15,5,-7),
	Vector(-15,5,-15),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(0,0,0),
	Vector(5,0,5),
	Vector(-2,1,1),
	Vector(-2,1,1),
	Vector(-2,1,1),
	Vector(0,0,0),
	Vector(0,0,0)
}
SWEP.ReloadAnimLHAng = {
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(0,0,0),
	Angle(-35,0,0),
	Angle(-55,0,0),
	Angle(-75,0,0),
	Angle(-75,0,0),
	Angle(-75,0,0),
	Angle(-25,0,0),
	Angle(0,0,0),
}

SWEP.ReloadAnimRH = {
	Vector(0,0,0)
}
SWEP.ReloadAnimRHAng = {
	Angle(0,0,0)
}
SWEP.ReloadAnimWepAng = {
	Angle(0,0,0),
	Angle(0,25,45),
	Angle(15,25,45),
	Angle(-15,25,45),
	Angle(0,0,-25),
	Angle(0,0,-45),
	Angle(-35,0,-25),
	Angle(-35,2,-24),
	Angle(-15,0,-45),
	Angle(0,0,0)
}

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
	Angle(6,0,5),
	Angle(15,0,14),
	Angle(16,0,16),
	Angle(4,0,12),
	Angle(-6,0,-2),
	Angle(-15,7,-15),
	Angle(-16,18,-35),
	Angle(-17,17,-42),
	Angle(-18,16,-44),
	Angle(-14,10,-46),
	Angle(-2,2,-4),
	Angle(0,0,0)
}