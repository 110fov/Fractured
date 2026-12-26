if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Wheelbarrow"
SWEP.Instructions = "A wheelbarrow. Hold it with both hands and run into people to knock them down. Watch out for walls.\n\nLet go of it to leave it standing."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_junk/wheebarrow01a.mdl"
SWEP.WorldModelReal = "models/weapons/wee/mw/weapons/v_wheelbarrow.mdl"
SWEP.WorldModelExchange = "models/props_junk/wheebarrow01a.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/wheel.png")
	SWEP.IconOverride = "melgun/wheel.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "idle",
	deploy = "draw",
	attack = "melee_miss_01",
	attack2 = "melee_miss_02",
	holster = "holster",
}

SWEP.HoldType = "duel"
SWEP.HoldPos = Vector(0, 1, 0)
SWEP.HoldAng = Angle(-10, 5, -5.5)
SWEP.basebone = 115
SWEP.weaponPos = Vector(19, -3, -40)
SWEP.weaponAng = Angle(25, 0, 0)
SWEP.modelscale = 1
SWEP.setlh = true
SWEP.TwoHanded = true
SWEP.weight = 2.5

SWEP.AttackTime = 0.45
SWEP.AnimTime1 = 2.15
SWEP.WaitTime1 = 1.3
SWEP.ViewPunch1 = Angle(1, 2, 0)
SWEP.Attack2Time = 0.25
SWEP.AnimTime2 = 2
SWEP.WaitTime2 = 0.8
SWEP.ViewPunch2 = Angle(0, 0, -2)
SWEP.attack_ang = Angle(0, 0, -15)
SWEP.sprint_ang = Angle(0, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 10
SWEP.DamageSecondary = 8
SWEP.PenetrationPrimary = 2
SWEP.PenetrationSecondary = 2
SWEP.MaxPenLen = 5
SWEP.PenetrationSizePrimary = 3
SWEP.PenetrationSizeSecondary = 1.25
SWEP.PainMultiplier = 1.2
SWEP.BreakBoneMul = 0.6
SWEP.StaminaPrimary = 10
SWEP.StaminaSecondary = 10
SWEP.AttackLen1 = 70
SWEP.AttackLen2 = 65

SWEP.AttackHit = "physics/metal/metal_barrel_impact_hard1.wav"
SWEP.Attack2Hit = "physics/metal/metal_barrel_impact_hard2.wav"
SWEP.AttackHitFlesh = "Flesh.ImpactHard"
SWEP.Attack2HitFlesh = "Flesh.ImpactHard"
SWEP.DeploySnd = "physics/metal/metal_barrel_impact_soft1.wav"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.01
SWEP.AttackRads = 60
SWEP.AttackRads2 = 0
SWEP.SwingAng = -30
SWEP.SwingAng2 = 0
SWEP.BlockHoldPos = Vector(-7.5, 1, 10)
SWEP.BlockHoldAng = Angle(18, 15, -20)
SWEP.BlockTier = 3

SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.InspectKind = "bulk"
SWEP.MeleeMaterial = "metal"
SWEP.MeleeSize = 5
SWEP.MeleeCharge = false
SWEP.IsWheelbarrow = true
SWEP.Turn = 0.45       -- how fast it lets itself be turned
SWEP.RamSpeed = 170    -- people fall from here
SWEP.WallSpeed = 110   -- and it bounces off walls from here
SWEP.RamDamage = 28
SWEP.RamPush = 420
SWEP.RamStun = 2

function SWEP:CanPrimaryAttack() return false end
function SWEP:CanSecondaryAttack() return false end
function SWEP:CanBlock() return false end
function SWEP:PrimaryAttack() end
function SWEP:SecondaryAttack() end
if CLIENT then
	function SWEP:AdjustMouseSensitivity() return self.Turn end
end

local function Pushing(ply)
	local wep = ply:GetActiveWeapon()
	return IsValid(wep) and wep.IsWheelbarrow and ply:Alive() and not IsValid(ply.FakeRagdoll) and not ply:InVehicle() and wep or nil
end

function SWEP:PropPlace(pos, ang)
	local ply = self.lastPusher
	if not IsValid(ply) or ply:GetPos():DistToSqr(pos) > 22500 then return pos, ang end
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	return ply:GetPos() + yaw:Forward() * 40 + vector_up * 22, yaw
end

-- it rocks with the steps, and leans the other way in a turn
function SWEP:ModelAnimAdd(model, pos, ang)
	local ply = self:GetOwner()
	if not IsValid(ply) then return pos, ang end
	local dt = FrameTime()
	self.sway = Lerp(math.min(dt * 8, 1), self.sway or 0, math.Clamp(ply:GetVelocity():Length2D() / 250, 0, 1))
	local s, t = self.sway, CurTime() * 9
	pos = pos + ang:Up() * (math.abs(math.sin(t)) * 0.8 * s)
	ang:RotateAroundAxis(ang:Forward(), math.sin(t) * 3 * s)
	ang:RotateAroundAxis(ang:Right(), math.sin(t * 2) * 1.5 * s)
	if CLIENT and dt > 0 then
		local yaw = ply:EyeAngles().y
		local diff = math.AngleDifference(yaw, self.lastYaw or yaw) / dt / 60
		self.lastYaw = yaw
		self.turning = Lerp(math.min(dt * 10, 1), self.turning or 0, math.Clamp(diff, -12, 12))
		pos = pos - ang:Right() * (self.turning * 0.4)
		ang:RotateAroundAxis(ang:Up(), self.turning * 1.2)
	end
	return pos, ang
end

-- nobody ducks behind it, and it does not go through a wall
hook.Add("StartCommand", "hg_wheelbarrow", function(ply, cmd)
	if Pushing(ply) then cmd:RemoveKey(IN_DUCK) end
end)

local function Wall(ply, yaw, far)
	local start = ply:GetPos() + vector_up * 26
	return util.TraceHull({
		start = start,
		endpos = start + yaw * far,
		mins = Vector(-16, -16, -12),
		maxs = Vector(16, 16, 22),
		filter = function(ent)
			if ent == ply or ent.IsWheelbarrowPhys or ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll() or ent:IsWeapon() then return false end
			local group = ent:GetCollisionGroup()
			if group == COLLISION_GROUP_DEBRIS or group == COLLISION_GROUP_WEAPON then return false end
			local phys = ent:GetPhysicsObject()
			return not (IsValid(phys) and phys:IsMotionEnabled() and phys:GetMass() < 70)
		end,
	})
end

hook.Add("SetupMove", "hg_wheelbarrow", function(ply, mv)
	if not Pushing(ply) then return end
	local yaw = Angle(0, mv:GetAngles().y, 0):Forward()
	if mv:GetForwardSpeed() <= 0 and mv:GetVelocity():Dot(yaw) <= 0 then return end
	local tr = Wall(ply, yaw, 50)
	if not tr.Hit or tr.HitNormal.z > 0.5 then return end
	local into = mv:GetVelocity():Dot(yaw)
	if into > 0 then mv:SetVelocity(mv:GetVelocity() - yaw * into) end
	if mv:GetForwardSpeed() > 0 then mv:SetForwardSpeed(0) end
end)

if CLIENT then return end

-- (what stands in front of them is a real prop, so loose things are pushed out of the way)
hook.Add("ShouldCollide", "hg_wheelbarrow", function(a, b)
	local barrow = a.IsWheelbarrowPhys and a or b.IsWheelbarrowPhys and b
	if not barrow then return end
	local other, ply = barrow == a and b or a, barrow.holder
	if IsValid(ply) and (other == ply or other == ply.FakeRagdoll) then return false end
end)

function SWEP:LeaveBody()
	if IsValid(self.body) then self.body:Remove() end
	self.body = nil
	if self.wheel then self.wheel:Stop() self.wheel = nil end
end

function SWEP:MoveBody(ply)
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local at = ply:GetPos() + yaw:Forward() * 44 + vector_up * 20
	local body = self.body
	if not IsValid(body) then
		body = ents.Create("prop_physics")
		if not IsValid(body) then return end
		body:SetModel(self.WorldModelExchange)
		body:SetPos(at)
		body:SetAngles(yaw)
		body.dontPickup, body.IsWheelbarrowPhys, body.holder = true, true, ply
		body:Spawn()
		body:SetNoDraw(true)
		body:DrawShadow(false)
		body:SetCustomCollisionCheck(true)
		body:CollisionRulesChanged()
		local phys = body:GetPhysicsObject()
		if IsValid(phys) then
			phys:SetMass(45)
			phys:EnableDrag(false)
			phys:EnableGravity(false)
		end
		self.body = body
	end
	local phys = body:GetPhysicsObject()
	if not IsValid(phys) then return end
	phys:Wake()
	phys:ComputeShadowControl({
		secondstoarrive = 0.05, pos = at, angle = yaw, maxangular = 5000, maxangulardamp = 10000, maxspeed = 2500,
		maxspeeddamp = 10000, dampfactor = 0.85, teleportdistance = 120, deltatime = FrameTime(),
	})
end

function SWEP:Crash(ply, dir, speed)
	if (self.nextCrash or 0) > CurTime() then return end
	local tr = Wall(ply, dir, 58)
	if not tr.Hit or tr.HitSky or tr.HitNormal.z > 0.5 then return end
	self.nextCrash = CurTime() + 0.55
	local back = tr.HitNormal - dir * 0.4
	back.z = 0
	back:Normalize()
	ply:SetVelocity(-ply:GetVelocity() + back * math.Clamp(speed * 1.1, 180, 340) + vector_up * 95)
	ply:ViewPunch(Angle(-4, math.random(-3, 3), 0))
	ply:EmitSound("physics/metal/metal_barrel_impact_hard" .. math.random(1, 3) .. ".wav", 75, math.random(92, 108))
end

function SWEP:Ram(ply, dir)
	local start = ply:GetPos() + vector_up * 20
	local tr = util.TraceHull({ start = start, endpos = start + dir * 55, mins = Vector(-20, -20, -10), maxs = Vector(20, 20, 45), filter = { ply, self, self.body } })
	local hit = tr.Entity
	if not IsValid(hit) or not (hit:IsPlayer() and hit:Alive() or hit:IsNPC()) or (hit.hgRammed or 0) > CurTime() then return end
	hit.hgRammed = CurTime() + 1.2
	local push = dir * self.RamPush + vector_up * 150
	local dmg = DamageInfo()
	dmg:SetAttacker(ply)
	dmg:SetInflictor(self)
	dmg:SetDamage(self.RamDamage)
	dmg:SetDamageType(DMG_CRUSH)
	dmg:SetDamagePosition(tr.HitPos)
	dmg:SetDamageForce(push)
	hit:TakeDamageInfo(dmg)
	hit:EmitSound("physics/metal/metal_barrel_impact_hard" .. math.random(1, 3) .. ".wav", 72, math.random(90, 110))
	hit:SetVelocity(push)
	ply:SetVelocity(ply:GetVelocity() * -0.35)
	if not hit:IsPlayer() then return end
	if hg.NoteKnock then hg.NoteKnock(hit, dir, 90) end
	hg.LightStunPlayer(hit, self.RamStun)
	timer.Simple(0.05, function()
		local rag = IsValid(hit) and hit.FakeRagdoll
		if not IsValid(rag) then return end
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local phys = rag:GetPhysicsObjectNum(i)
			if IsValid(phys) then phys:Wake() phys:SetVelocity(push) end
		end
	end)
end

function SWEP:Think()
	baseclass.Get("weapon_hg_prop").Think(self)
	local ply = self:GetOwner()
	if not IsValid(ply) or not ply:IsPlayer() or Pushing(ply) ~= self then self:LeaveBody() return end
	self.lastPusher = ply
	self:MoveBody(ply)
	local vel = ply:GetVelocity()
	local speed = vel:Length2D()
	if ply:OnGround() and speed > 40 then
		if not self.wheel then
			self.wheel = CreateSound(ply, "physics/metal/metal_box_scrape_smooth_loop1.wav")
			self.wheel:PlayEx(0, 80)
		end
		local f = math.Clamp(speed / 250, 0, 1)
		self.wheel:ChangeVolume(f * 0.8, 0.1)
		self.wheel:ChangePitch(70 + f * 60, 0.1)
	elseif self.wheel then
		self.wheel:Stop()
		self.wheel = nil
	end
	if speed < self.WallSpeed then return end
	local dir = Vector(vel.x, vel.y, 0):GetNormalized()
	self:Crash(ply, dir, speed)
	if ply:OnGround() and speed >= self.RamSpeed then self:Ram(ply, dir) end
end

function SWEP:Holster(...)
	self:LeaveBody()
	return baseclass.Get("weapon_hg_prop").Holster(self, ...)
end

function SWEP:OwnerChanged(...)
	self:LeaveBody()
	return baseclass.Get("weapon_hg_prop").OwnerChanged(self, ...)
end

function SWEP:OnRemove(...)
	self:LeaveBody()
	return baseclass.Get("weapon_hg_prop").OnRemove(self, ...)
end
