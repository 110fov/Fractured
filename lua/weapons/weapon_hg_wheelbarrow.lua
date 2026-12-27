if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Wheelbarrow"
SWEP.Instructions = "A wheelbarrow. Take it by the handles and run into people: they end up in it. Somebody can jump into it and ride along. Watch out for walls.\n\nLet go of it to leave it standing."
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

function SWEP:CanPrimaryAttack() return false end
function SWEP:CanSecondaryAttack() return false end
function SWEP:CanBlock() return false end
function SWEP:PrimaryAttack() end
function SWEP:SecondaryAttack() end
function SWEP:Barrow() local w = self:GetNWEntity("hgBarrow") return IsValid(w) and w or nil end

local function Pushing(ply)
	local wep = ply:GetActiveWeapon()
	return IsValid(wep) and wep.IsWheelbarrow and ply:Alive() and not IsValid(ply.FakeRagdoll) and not ply:InVehicle() and wep or nil
end

-- nobody ducks behind it, and it does not go through a wall
hook.Add("StartCommand", "hg_wheelbarrow", function(ply, cmd)
	if Pushing(ply) then cmd:RemoveKey(IN_DUCK) cmd:RemoveKey(IN_JUMP) end
end)

local function Wall(ply, yaw, far)
	local start = ply:GetPos() + vector_up * 24
	return util.TraceHull({
		start = start, endpos = start + yaw * far, mins = Vector(-10, -10, -4), maxs = Vector(10, 10, 14),
		filter = function(ent)
			if ent == ply or ent.IsWheelbarrowEnt or ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll() or ent:IsWeapon() then return false end
			local group = ent:GetCollisionGroup()
			if group == COLLISION_GROUP_DEBRIS or group == COLLISION_GROUP_WEAPON then return false end
			local phys = ent:GetPhysicsObject()
			return not (IsValid(phys) and phys:IsMotionEnabled() and phys:GetMass() < 70)
		end,
	})
end

hook.Add("SetupMove", "hg_wheelbarrow", function(ply, mv)
	local wep = Pushing(ply)
	if not wep then return end
	-- what lies in it has to be pushed as well
	local w = wep:Barrow()
	local load = w and w:GetNWFloat("hgLoad", 0) or 0
	if load > 5 then
		local k = Lerp(math.Clamp(load / 90, 0, 1), 1, 0.72)
		mv:SetMaxClientSpeed(mv:GetMaxClientSpeed() * k)
		mv:SetMaxSpeed(mv:GetMaxSpeed() * k)
	end
	local yaw = Angle(0, mv:GetAngles().y, 0):Forward()
	if mv:GetForwardSpeed() <= 0 and mv:GetVelocity():Dot(yaw) <= 0 then return end
	local tr = Wall(ply, yaw, 76)
	if not tr.Hit or tr.HitNormal.z > 0.5 then return end
	local into = mv:GetVelocity():Dot(yaw)
	if into > 0 then mv:SetVelocity(mv:GetVelocity() - yaw * into) end
	if mv:GetForwardSpeed() > 0 then mv:SetForwardSpeed(0) end
end)

if CLIENT then
	function SWEP:AdjustMouseSensitivity() return self.Turn end
	-- (what is seen is the real one in front of them)
	function SWEP:DrawWorldModel2(...)
		self.hgDrawHide = true
		return baseclass.Get("weapon_hg_prop").DrawWorldModel2(self, ...)
	end

	-- both hands round the handles (cl_tpik.lua)
	function hg.WheelbarrowHands(ply, ent, wpn)
		local w = wpn.Barrow and wpn:Barrow()
		if not w or ent ~= ply then return end
		local H = hg.FracHands
		local fr = H and H.Frame(ply)
		if not fr then return end
		local r, l = w:Grips()
		local along = w:GetForward()
		for side, at in pairs({ R = r, L = l }) do
			if side == "R" and hg.CanUseRightHand(ply) or side == "L" and hg.CanUseLeftHand(ply) then
				ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
				local s = side == "R" and 1 or -1
				-- fingers from outside under it, the palm turned in and up
				local palm = (-fr.right * s * 0.72 + fr.up * 0.55):GetNormalized()
				local fingers = (-fr.up * 0.62 - fr.right * s * 0.5 + along * 0.4):GetNormalized()
				fingers = (fingers - palm * fingers:Dot(palm)):GetNormalized()
				local ang = H.PalmAngle(fingers, palm)
				H.ElbowOut(ply, fr, side, 7, 13, -5)
				H.Place(ply, wpn, side, H.Reach(fr, side, H.WristFor(at - palm * 1.2, ang), 24), ang, 1)
				H.Fingers(ply, side, { -60, -72, -46, w = 1, tuck = 0.8 })
			end
		end
	end

	-- the whole body behind it: leaning in, harder with the pace and the load
	function SWEP:FracBody()
		local ply = self:GetOwner()
		if not IsValid(ply) or not self:Barrow() then return end
		local yaw = Angle(0, ply:EyeAngles().y, 0)
		local v = ply:GetVelocity()
		local push = math.Clamp(v:Dot(yaw:Forward()) / 220, -0.6, 1)
		local load = math.Clamp(self:Barrow():GetNWFloat("hgLoad", 0) / 90, 0, 1)
		self.push = Lerp(1 - math.exp(-FrameTime() * 6), self.push or 0, push)
		local p, step = self.push, math.sin(CurTime() * 9) * math.abs(self.push)
		return 9 + 13 * p + 6 * load * math.max(p, 0), 3 + 2.5 * math.max(p, 0) + 1.5 * load, 3.5 * step, 1.6 * step
	end
	return
end

function SWEP:Think()
	baseclass.Get("weapon_hg_prop").Think(self)
	local ply = self:GetOwner()
	if not IsValid(ply) or not ply:IsPlayer() or self.gone then return end
	if self:Barrow() then self.had = true return end
	-- (somebody took it away)
	if self.had then self.gone = true ply:StripWeapon(self:GetClass()) return end
	-- given to them (a menu, an admin): it comes with a wheelbarrow
	if Pushing(ply) ~= self then return end
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local w = ents.Create("ent_hg_wheelbarrow")
	if not IsValid(w) then return end
	w:SetPos(ply:GetPos() + yaw:Forward() * 52 + vector_up * 22)
	w:SetAngles(yaw)
	w:Spawn()
	w:Grab(ply)
	self:SetNWEntity("hgBarrow", w)
	self.had = true
end

function SWEP:Leave()
	local w = self:Barrow()
	if w and w:GetNWEntity("hgHolder") ~= NULL then w:LetGo() end
	return w
end

-- let go of (homigrad/sh_prop_weapons.lua): the one that stands there is the thing
function SWEP:ReplaceDrop()
	local w = self:Leave()
	self.gone = true
	return w
end

function SWEP:Holster(...)
	self:Leave()
	local ply = self:GetOwner()
	timer.Simple(0, function() if IsValid(self) and IsValid(ply) and self:GetOwner() == ply then ply:StripWeapon(self:GetClass()) end end)
	return baseclass.Get("weapon_hg_prop").Holster(self, ...)
end

function SWEP:OnRemove(...)
	self:Leave()
	return baseclass.Get("weapon_hg_prop").OnRemove(self, ...)
end