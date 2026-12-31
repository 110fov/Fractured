SWEP.Base = "weapon_m4super"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.PrintName = "Winchester 1894"
SWEP.Author = "Winchester"
SWEP.Instructions = "The Winchester Model 1894 is one of the most famous and popular lever action rifles."
SWEP.Category = "Weapons - Sniper Rifles"
SWEP.Slot = 2
SWEP.SlotPos = 10
SWEP.ViewModel = ""
-- Killing Floor 2 Winchester 1894 (winchester addon)
-- dropped model. Its frame: barrel along +X, butt plate at X -10.2, stock wrist X -1..1, bore at Z 4.33,
-- sight tops at Z 5.16, muzzle at X 34.8
SWEP.WorldModel = "models/worldmodels/w_kf2_winchester.mdl"
SWEP.FloorBox = { Vector(-10.2, -0.9, -0.8), Vector(34.8, 0.9, 5.2) }
-- animated model (KF2 rig, has ValveBiped hand + finger helper bones for the hands to follow)
-- idle frame 0: RW_Weapon at (4.46, 0, -3.18), sight tops at Z -0.02, bore at Z -0.85, muzzle at X 35.65,
-- ValveBiped R Hand at (-0.52, -1.21, -2.71)
SWEP.WorldModelFake = "models/viewmodels/c_kf2_winchester.mdl"

-- lays the animated gun exactly over where the world model sits in the hands
SWEP.FakePos = Vector(-0.85, 0, 5.18)
SWEP.FakeAng = Angle(0, 0, 0)

-- the model has no attachments: the muzzle point comes from attPos (forward 35.65, bore 0.85 below the origin)
-- (the muzzle face is two rings: barrel on top Z -1.23..-0.48, magazine tube under it Z -2.18..-1.4)
SWEP.attPos = Vector(0, 0.85, 35.65)
SWEP.attAng = Angle(0, 0, 0)
SWEP.AttachmentPos = Vector(0, 0, 0)
SWEP.AttachmentAng = Angle(0, 0, 0)

SWEP.FakeViewBobBone = "RW_Weapon"
SWEP.ViewPunchDiv = 50
SWEP.FakeVPShouldUseHand = false

SWEP.WepSelectIcon2 = Material("entities/tfa_kf2_winchester.png")
SWEP.IconOverride = "entities/tfa_kf2_winchester.png"

if CLIENT then
	killicon.Add("weapon_winchester", "vgui/killicons/kf2_winchester", Color(255, 255, 255))
end

-- out of the top of the receiver (no attachment on the model), thrown up and a little to the right
SWEP.CustomShell = "EjectBrass_57"
SWEP.EjectPos = Vector(0, 9, -0.3)
SWEP.EjectAng = Angle(-70, -20, 0)

SWEP.weight = 3
SWEP.ScrappersSlot = "Primary"
SWEP.weaponInvCategory = 1
SWEP.ShellEject = "RifleShellEject"
SWEP.AutomaticDraw = false
SWEP.Primary.ClipSize = 6
SWEP.Primary.DefaultClip = 6
SWEP.Primary.Automatic = false
SWEP.Primary.Ammo = ".357 Magnum"
SWEP.Primary.Cone = 0
SWEP.Primary.Spread = 0
SWEP.Primary.Damage = 45
SWEP.Primary.Force = 125
SWEP.Primary.Sound = {"weapons/kf2_winchester/fire.wav", 80, 95, 105}
SWEP.availableAttachments = {}

SWEP.PenetrationMultiplier = 2
SWEP.PainMultiplier = 2

SWEP.CanSuicide = true

SWEP.ReloadHold = "pistol"

-- bore at the muzzle, in the hand frame (FakePos + the animated model's muzzle)
SWEP.LocalMuzzlePos = Vector(34.8, 0, 4.33)
SWEP.LocalMuzzleAng = Angle(0.1, 0, 0)
SWEP.WeaponEyeAngles = Angle(0, 0, 0)

-- muzzle (flash, smoke, effects) pinned to the animated gun bone, so it stays on the barrel while the
-- fire / lever / reload animations move the gun (RW_Weapon travels up to ~7.7 units during @fire).
-- barrel ring centre in the RW_Weapon bone frame, bore along the bone's +X
local MUZZLE_IN_BONE = Vector(31.186, 0, 2.332)
local muzzleOut = {Pos = Vector(), Ang = Angle()}

function SWEP:GetMuzzleAtt(ent, trueAtt, supressorAdd)
	local gun = ent or self:GetWeaponEntity()
	if CLIENT and IsValid(gun) and self:ShouldUseFakeModel() and gun:GetModel() == self.WorldModelFake then
		local bone = gun:LookupBone("RW_Weapon")
		local mat = bone and gun:GetBoneMatrix(bone)
		if mat then
			local pos = mat * MUZZLE_IN_BONE
			local ang = mat:GetAngles()
			-- same roll the base gives a muzzle without an attachment
			ang:RotateAroundAxis(ang:Forward(), 90)
			if supressorAdd and self:HasAttachment("barrel", "supressor") then pos:Add(ang:Forward() * 10) end
			muzzleOut.Pos = pos
			muzzleOut.Ang = ang
			return muzzleOut
		end
	end
	return weapons.GetStored("homigrad_base").GetMuzzleAtt(self, ent, trueAtt, supressorAdd)
end

SWEP.AnimShootMul = 1
SWEP.AnimShootHandMul = 1

SWEP.AnimStart_Draw = 0
SWEP.AnimStart_Insert = 0
SWEP.AnimInsert = 0.3
SWEP.AnimDraw = 0.3

SWEP.CockSound = "weapons/kf2_winchester/lever.wav"
SWEP.ReloadSound = "weapons/kf2_winchester/bulletinsert.wav"

SWEP.Primary.Wait = 0.25
SWEP.NumBullet = 1
SWEP.addSprayMul = 1
SWEP.ReloadTime = 1
SWEP.DeploySnd = {"weapons/kf2_winchester/deploy.wav", 55, 100, 110}
SWEP.HolsterSnd = {"weapons/kf2_winchester/holster.wav", 55, 100, 110}
SWEP.HoldType = "rpg"
-- along the tops of the rear and front sights
SWEP.ZoomPos = Vector(3, -0.0256, 5.088)
SWEP.RHandPos = Vector(-12, -2, 4)
SWEP.LHandPos = Vector(15, 1, -2)
SWEP.AimHands = Vector(-3, 1.95, -4.2)
SWEP.SprayRand = {Angle(-0.6, -0.1, 0), Angle(-0.7, 0.2, 0)}
SWEP.Ergonomics = 0.75
SWEP.Penetration = 15
SWEP.ZoomFOV = 20
-- right hand on the stock wrist, bore about 3.9 above the hand (same as the Remington 870)
SWEP.WorldPos = Vector(-3, -0, 1)
SWEP.WorldAng = Angle(0, 0, 0)
SWEP.UseCustomWorldModel = true
SWEP.handsAng = Angle(-1, 1, 0)
SWEP.scopemat = Material("decals/scope.png")
SWEP.perekrestie = Material("decals/perekrestie6.png")
SWEP.localScopePos = Vector(-27.5, 5.575, -0.09)
SWEP.scope_blackout = 400
SWEP.rot = 191
SWEP.FOVMin = 2
SWEP.FOVMax = 10
SWEP.FOVScoped = 40
SWEP.blackoutsize = 2500
SWEP.sizeperekrestie = 2048
SWEP.ShockMultiplier = 1.5

if CLIENT then
	function SWEP:DrawHUDAdd()
	end
end

SWEP.lengthSub = 5

SWEP.holsteredBone = "ValveBiped.Bip01_Spine2"
SWEP.holsteredPos = Vector(5, 9.8, -4)
SWEP.holsteredAng = Angle(-30, 180, 0)

SWEP.DistSound = "mosin/mosin_dist.wav"
SWEP.bipodAvailable = true

--local to head
SWEP.RHPos = Vector(3,-4.8,3)
SWEP.RHAng = Angle(-8,0,65)

--local to rh
SWEP.LHPos = Vector(16,0.5,-3.1)
SWEP.LHAng = Angle(-90,-10,-180)

-- ============================================================================
-- animations (the model's own: lever, loading gate, chambering)
-- ============================================================================

-- sequence lengths in seconds
local T_IDLE = 5.07
local T_FIRE = 1.25        -- shot + lever: opens at 0.18-0.22, closed again by 0.40
local T_START = 1       -- hand to the loading gate
local T_START_EMPTY = 1.04 -- lever open 0.06-0.11, round dropped into the chamber 0.38-0.54, lever shut 0.70-0.76
local T_LOOP = 0.45        -- round pushed through the gate 0.12-0.62, then the hand fetches the next one
local T_END = 1.49         -- hand back on the forend by 0.30

-- how much slower than the model's own speed the lever is worked after a shot (1 = KF2 speed)
local LEVER_SLOW = 1.7

SWEP.AnimList = {
	["idle"] = "idle",
	["start"] = "reload_start",
	["start_empty"] = "reload_start_empty",
	["insert"] = "reload_loop",
	["finish"] = "reload_end",
	["cycle"] = "fire",
}

-- the base asks for "idle" with a length of 0 or 1 second; the KF2 idle is 5 s long (0 would divide by zero)
function SWEP:PlayAnim(anim, data, ...)
	if anim == "idle" and not istable(data) then data = T_IDLE end
	return weapons.GetStored("homigrad_base").PlayAnim(self, anim, data, ...)
end

-- no procedural hand swing: the model animates the lever itself
function SWEP:GetAnimPos_Insert(time)
	return 0
end

function SWEP:GetAnimPos_Draw(time)
	return 0
end

function SWEP:AnimationPost()
	self.inanim = nil
end

local function pick(path, n)
	local i = math.random(n)
	return i == 1 and (path .. ".wav") or (path .. i .. ".wav")
end

-- sounds are played by the server so everyone hears them in time with the animation
local function snd(self, delay, path)
	if not SERVER then return end
	timer.Simple(delay, function()
		if not IsValid(self) then return end
		local owner = self:GetOwner()
		if not IsValid(owner) or owner:GetActiveWeapon() ~= self then return end
		self:EmitSound(path, 65, math.random(97, 103), 1, CHAN_AUTO)
	end)
end

local function syncDraw(self)
	net.Start("hgwep draw")
		net.WriteEntity(self)
		net.WriteBool(self.drawBullet)
		net.WriteFloat(CurTime())
	net.Broadcast()
end

-- work the lever: spent case out, next round in
local function cock(self)
	self:Draw(true)
	if self:Clip1() == 0 then self.drawBullet = nil end
	syncDraw(self)
	self.Primary.Next = CurTime() + self.AnimDraw + self.Primary.Wait
end

local function cycle(self)
	-- the lever half of the fire animation (starts just before the lever opens), slowed by LEVER_SLOW
	local s = LEVER_SLOW
	cock(self)
	self.Primary.Next = CurTime() + 0.4 * s
	snd(self, 0.04 * s, pick("weapons/kf2_winchester/leveropen", 2))
	snd(self, 0.10 * s, pick("weapons/kf2_winchester/eject", 2))
	snd(self, 0.27 * s, pick("weapons/kf2_winchester/leverclose", 2))
	self:SetNetVar("shootgunReload", CurTime() + 0.4 * s)
	self:PlayAnim("cycle", {T_FIRE * s, 0.18 * s, 0}, false, nil, false, true)
end

local function finish(self)
	self:SetNetVar("shootgunReload", CurTime() + 0.45)
	self:PlayAnim("finish", T_END, false, function(self) self:SetNetVar("shootgunReload", 0) end, false, true)
end

local function insertLoop(self)
	if not SERVER then return end

	self:SetNetVar("shootgunReload", CurTime() + T_LOOP + 0.1)
	snd(self, T_LOOP * 0.55, pick("weapons/kf2_winchester/bulletinsert", 5))

	self:PlayAnim("insert", {T_LOOP, 0, 0.02}, false, function()
		self:InsertAmmo(1)
		-- a round loaded into an empty, open gun goes straight into the chamber
		if not self.drawBullet then self:Draw(true, true) syncDraw(self) end

		if hg.KeyDown(self:GetOwner(), IN_RELOAD) and self:CanReload() then
			insertLoop(self)
			return
		end

		finish(self)
	end, false, true)
end

local function reloadEmpty(self)
	-- the lever opens (throwing out a spent case if there is one), a round goes into the chamber, lever shut
	local spent = self.drawBullet == false
	self:SetNetVar("shootgunReload", CurTime() + T_START_EMPTY + 0.1)

	snd(self, 0.08, pick("weapons/kf2_winchester/leveropen", 2))
	if spent then
		timer.Simple(0.1, function()
			if IsValid(self) then self:Draw(true) syncDraw(self) end
		end)
	end
	snd(self, 0.50, pick("weapons/kf2_winchester/bulletinsert", 5))
	snd(self, 0.75, pick("weapons/kf2_winchester/leverclose", 2))

	self:PlayAnim("start_empty", {T_START_EMPTY, 0, 0.02}, false, function()
		self:InsertAmmo(1)
		self:Draw(true, true)
		syncDraw(self)

		if hg.KeyDown(self:GetOwner(), IN_RELOAD) and self:CanReload() then
			insertLoop(self)
			return
		end

		finish(self)
	end, false, true)
end

function SWEP:Reload(time)
	if not SERVER then return end
	if not self:CanUse() then return end
	if self.reloadCoolDown > CurTime() then return end
	if self.Primary.Next > CurTime() then return end
	if self:GetNetVar("shootgunReload", 0) > CurTime() then return end
	local ply = self:GetOwner()
	if ply.organism and (ply.organism.larmamputated or ply.organism.rarmamputated) then return end

	-- nothing left in the gun: open it up and load straight into the chamber
	if self:Clip1() == 0 and not self.drawBullet and self:CanReload() then
		reloadEmpty(self)
		return
	end

	-- a spent case in the chamber: work the lever
	if self.drawBullet == false then
		cycle(self)
		return
	end

	if not self:CanReload() then return end

	self:SetNetVar("shootgunReload", CurTime() + T_START + 0.1)
	self:PlayAnim("start", {T_START, 0, 0.02}, false, function()
		insertLoop(self)
	end, false, true)
end

function SWEP:CanPrimaryAttack()
	return not (self:GetNetVar("shootgunReload", 0) > CurTime())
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
