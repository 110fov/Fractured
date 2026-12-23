if SERVER then AddCSLuaFile() end
-- override attacks for furry_fists: no charge attack, use custom anims
function SWEP:DoPrimaryAttack()
	local owner = self:GetOwner()
	if not IsValid(owner) then return end
	
	-- if furry_fists, use custom anim set and skip charge attack
	if owner.PlayerClassName == "furry" then
		local anims = self:GetFurryAnimSet()
		self:PlayAnim(anims.attack, self.AnimTime1, false, nil, false)
		self:SetAttackType(1)
		self:SetLastAttack(CurTime() + self.AttackTime)
		self:SetAttackTime(self:GetLastAttack() + self.AttackTimeLength)
		self:SetAttackLength(self.AttackLen1)
		self:SetAttackWait(self.WaitTime1)
		if self.SetInAttack then self:SetInAttack(true) end
		if CLIENT and not self:IsLocal() and owner.AnimRestartGesture then
			owner:AnimRestartGesture(GESTURE_SLOT_ATTACK_AND_RELOAD, ACT_HL2MP_GESTURE_RANGE_ATTACK_SLAM, true)
		end

		self:EndBlock()
		return
	end
	
	-- otherwise do normal primary attack (including charge)
	self.BaseClass.DoPrimaryAttack(self)
end

function SWEP:DoSecondaryAttack()
	local owner = self:GetOwner()
	if not IsValid(owner) then return end
	
	-- if furry_fists, use custom anim set and skip charge attack
	if owner.PlayerClassName == "furry" then
		local anims = self:GetFurryAnimSet()
		self:PlayAnim(anims.attack2, self.AnimTime2, false, nil, false)
		self:SetAttackType(2)
		self:SetLastAttack(CurTime() + self.AttackTime)
		self:SetAttackTime(self:GetLastAttack() + self.Attack2TimeLength)
		self:SetAttackLength(self.AttackLen2)
		self:SetAttackWait(self.WaitTime2)
		if self.SetInAttack then self:SetInAttack(true) end
		if CLIENT and not self:IsLocal() and owner.AnimRestartGesture then
			owner:AnimRestartGesture(GESTURE_SLOT_ATTACK_AND_RELOAD, ACT_HL2MP_GESTURE_RANGE_ATTACK_SLAM, true)
		end

		self:EndBlock()
		return
	end
	
	-- otherwise do normal secondary attack (including charge)
	self.BaseClass.DoSecondaryAttack(self)
end

function SWEP:Think()
	local owner = self:GetOwner()
	if not IsValid(owner) then return end
	
	-- reset assimilation progress when not carrying a player
	if owner.PlayerClassName == "furry" and (not self.CarryEnt or not self.CarryEnt:IsPlayer()) then
		owner.assimProgress = 0
	end
	
	-- idle animation override for furry_fists
	if owner.PlayerClassName == "furry" and self:GetFists() and not (self.GetInAttack and self:GetInAttack()) and not self:GetBlocking() then
		local anims = self:GetFurryAnimSet()
		-- only play idle if not already playing it
		if not self.lastIdleAnim or self.lastIdleAnim ~= anims.idle then
			self:DoBFSAnimation(anims.idle, 1)
			self.lastIdleAnim = anims.idle
		end
	else
		self.lastIdleAnim = nil
	end
end
if SERVER then util.AddNetworkString("FurryAssimProgress") end
SWEP.Base = "weapon_base"

-- Global table for ragdoll impact damage cooldowns
if not RagdollImpactCooldowns then
	RagdollImpactCooldowns = {}
end

local function RagdollOwner(ent)
	return hg.RagdollOwner(ent)
end

SWEP.Category = "ZCity Other"
SWEP.Instructions = "LMB / Reload - raise / lower fists\n\nIn the raised state: LMB - strike, hold LMB - wind up an uppercut, RMB - block, E + LMB - push\n\nIn the lowered state: RMB - raise the object, R - check the pulse\n\nWhen holding the object: Reload - fix the object in air, E - spin the object in the air."
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.HoldType = "normal"
SWEP.ViewModel = ""
-- v1 fists model, copied into this addon. It carries the full v1 animation
-- set: fists_draw/left/right/uppercut/holster/idle and the dedicated Shove
-- sequence used by the two-handed push. The arm IK reads this model's bones
-- every frame, so the visible animation and the TPIK target always agree.
SWEP.WorldModel = "models/weapons/tfa_nmrih/v_me_fists.mdl"
-- Draw, holster, idle, punches and uppercut come from the stock arms model, whose fists_* sequences
-- are provided by models/weapons/c_arms_animations.mdl (the added fists animations).
-- The shove keeps its original animation: the Shove sequence on the v1 model above.
SWEP.FistsAnimModel = "models/weapons/c_arms.mdl"
SWEP.ShoveAnimModel = "models/weapons/tfa_nmrih/v_me_fists.mdl"
SWEP.UseHands = false -- fists are TPIK; do not spawn the stock gmod_hands
SWEP.AttackSlowDown = .5
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = true
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = false
SWEP.Secondary.Ammo = "none"
SWEP.ReachDistance = 40
SWEP.HomicideSWEP = true
SWEP.NoDrop = true
SWEP.ShockMultiplier = 1
SWEP.PainMultiplier = 1
SWEP.BreakBoneMul = 0.4
SWEP.Penetration = 1
SWEP.DamageMul = 1
SWEP.ParryStaminaCost = 6  -- Stamina cost for blocking with hands (lower than melee weapons)

-- Blocking configuration for hands (hand-to-hand combat blocking)
SWEP.BlockHoldPos = Vector(-5, 5, 3)  -- Closer blocking position for hands
SWEP.BlockHoldAng = Angle(0, 0, 10)   -- Slight angle for hand blocking
SWEP.BlockDamageReduction = 0.3       -- 30% damage reduction (less than weapons)
SWEP.BlockStaminaCost = 1             -- lower stamina cost per blocked damage (was 12)
SWEP.BlockStaminaThreshold = 30       -- Minimum stamina required to block (lower for hands)
SWEP.ParryWindow = 0.3                -- Shorter parry window for hands
SWEP.ParryCooldown = 1.5              -- Shorter cooldown for hand blocking
SWEP.BlockSound = "Flesh.ImpactHard"  -- Flesh impact sound for hand blocking

-- Advanced Directional Hitbox Blocking System Configuration for Hands
SWEP.BlockHitboxWidth = 60            -- Narrower blocking hitbox for hands
SWEP.BlockHitboxHeight = 55           -- Lower height for hand blocking
SWEP.BlockHitboxDepth = 35            -- Shorter reach for hand blocking
SWEP.BlockHitboxOffset = Vector(20, 0, 0)  -- Closer offset for hand blocking
SWEP.BlockArcAngle = 120              -- Smaller blocking arc for hands (60 degrees each side)
SWEP.BlockVerticalRange = 90          -- Increased vertical range for hand blocking (matches base melee weapon)
SWEP.BlockMinDistance = 3             -- Very close minimum distance for hand blocking
SWEP.BlockMaxDistance = 80            -- Increased maximum distance for hand blocking (was 60, now matches typical combat range)
SWEP.BlockPrecisionSamples = 4        -- Same precision samples as other weapons

SWEP.animtime = 0

-- Carrying optimization settings
SWEP.RagdollCarryForceMultiplier = 1.5 -- Make ragdolls much easier to carry

SWEP.lefthandmodel = "models/weapons/gleb/w_firematch.mdl"
SWEP.offsetVec2 = Vector(4,-1.2,1)
SWEP.offsetAng2 = Angle(10,0,90)
SWEP.ModelScale2 = 1.5

SWEP.blockinganim = 0

-- Attack timing configuration (faster charge attack)
SWEP.AttackTime = 0.15 -- Faster than default 0.2
SWEP.AttackTimeLength = 0.12 -- Faster than default 0.15
SWEP.AnimTime1 = 0.6 -- Slightly faster animation
SWEP.WaitTime1 = 0.4 -- Faster wait time
SWEP.AttackLen1 = 45 -- Slightly shorter attack length

SWEP.AnimTime2 = 0.5 -- Faster secondary animation  
SWEP.WaitTime2 = 0.3 -- Faster secondary wait time
SWEP.AttackLen2 = 40 -- Slightly shorter secondary attack length

local function qerp(delta, a, b)
    local qdelta = -(delta ^ 2) + (delta * 2)
    qdelta = math.Clamp(qdelta, 0, 1)

    return Lerp(qdelta, a, b)
end

function SWEP:Initialize()
	self:SetNextIdle(CurTime() + 5)
	self:SetNextDown(CurTime() + 5)
	self:SetHoldType(self.HoldType)
	self:SetFists(false)
	self:SetBlocking(false)
	self:SetIsShoving(false)
	self:SetBlockCounter(0)
	self:SetLastBlockTime(0)
end

function SWEP:OnRemove()
	if SERVER and self.GetIsChoking and self:GetIsChoking() then
		self:StopChoke()
	end
end

if CLIENT then
	local blocking_ang = Angle(-40,0,0)

	--[[if IsValid(modelHands) then
		modelHands:Remove()
	end--]]

	function SWEP:GetWM()
		return self.worldModel
	end

	-- which model plays a given animation (furry claws are handled separately)
	function SWEP:GetAnimModelFor(anim)
		if anim == "Shove" and file.Exists(self.ShoveAnimModel, "GAME") then
			return self.ShoveAnimModel
		end
		if file.Exists(self.FistsAnimModel, "GAME") then
			return self.FistsAnimModel
		end
		return file.Exists(self.WorldModel, "GAME") and self.WorldModel or "models/weapons/c_arms.mdl"
	end

	-- Settings...

	-- 0..1: how far the uppercut is wound up (the owner knows it first)
	function SWEP:UpperWind()
		local start = self.hgFistWound
		if not self:IsLocal() or game.SinglePlayer() then
			start = self.GetUpperStart and self:GetUpperStart() or 0
			if start == 0 or start == self.upDone then start = nil end
		end
		if not start then return 0 end
		return math.ease.OutCubic(math.Clamp((CurTime() - start) / 0.55, 0, 1))
	end

	function SWEP:DrawWorldModel()
		local owner = self:GetOwner()
		if not IsValid(owner) then return end
		
		if not IsValid(self.worldModel) then
			-- Fall back to the stock arms model, which carries the fists_*
			-- sequences (c_arms_citizen only has "idle").
			local mdl = self:GetAnimModelFor("Idle")
			self.worldModel = ClientsideModel(mdl)

			if IsValid(self.worldModel) and IsValid(owner) then
				-- match the owner's skin tint (same pattern as the gloves system)
				self.worldModel.GetPlayerColor = function()
					return IsValid(owner) and owner:GetPlayerColor() or Vector(1, 1, 1)
				end
			end
		end

		if not self:GetFists() then return end

		local WorldModel = self.worldModel
		
		-- furry claws model
		-- Only call SetModel when the model really changes: SetModel resets
		-- the sequence, so doing it every frame left the reference model in
		-- its bind pose during draw/punch/shove animations and the fists
		-- vanished until the idle guard restored them.
		local active = self.animtime and self.animtime > CurTime()
		local wantModel
		if owner.PlayerClassName == "furry" and file.Exists("models/weapons/salat/anims/furry_fists.mdl", "GAME") then
			wantModel = "models/weapons/salat/anims/furry_fists.mdl"
		else
			wantModel = self:GetAnimModelFor(active and self.animseq or "Idle")
		end
		if WorldModel:GetModel() ~= wantModel then
			WorldModel:SetModel(wantModel)
		end
		WorldModel:SetModelScale(owner.PlayerClassName == "furry" and 1.2 or 1, 0)

		-- Keep the reference model on a valid sequence every frame. A missing
		-- sequence is -1 and collapses the entire skeleton, which is why the
		-- fists disappeared for the duration of any animation.
		local wantSeq = (active and self.animseq) or "fists_idle_01"
		local seq = WorldModel:LookupSequence(wantSeq) or -1
		if seq < 0 then seq = WorldModel:LookupSequence("fists_idle_01") or -1 end
		if seq < 0 then seq = WorldModel:LookupSequence("Idle") or -1 end
		if seq >= 0 and WorldModel:GetSequence() ~= seq then
			WorldModel:SetSequence(seq)
		end

		-- an impact holds the fist for a moment (sh_hitstop.lua)
		local clock = hg.HitstopVisualTime and hg.HitstopVisualTime(self) or CurTime()
		local dur = self.animdur or 1
		local wound = self:UpperWind()
		if wound > 0 and not active and owner.PlayerClassName ~= "furry" then
			local up = WorldModel:LookupSequence("fists_uppercut") or -1
			if up >= 0 then
				if WorldModel:GetSequence() ~= up then WorldModel:SetSequence(up) end
				WorldModel:SetCycle(0.07 * wound)
			end
		elseif active and dur > 0 then
			WorldModel:SetCycle(math.Clamp(1 - (self.animtime - clock) / dur, 0, 1))
		else
			WorldModel:SetCycle(1)
		end

		self.poseState = active and (self.animserial or 0) or wound > 0 and "wind" or "idle"

		self.blockinganim = qerp(0.05 * FrameTime() / engine.TickInterval(),self.blockinganim,self:GetBlocking() and 1 or 0)

		if (IsValid(owner)) then
			local ang = owner:EyeAngles()
			local tr = hg.eyeTrace(owner)

			local pos = tr.StartPos + ang:Forward() * (-14) + ang:Up() * -9 * self.blockinganim
			if owner.PlayerClassName == "sc_infiltrator" then
				pos = tr.StartPos + ang:Forward() * (-18) + ang:Up() * -5 -- этим кулакам никакой оффсет не поможет
			end
			local ang = owner:EyeAngles()
			
			local _,ang = LocalToWorld(vector_origin,blocking_ang * self.blockinganim,vector_origin,ang)

			local pos, ang = self:ModelAnim(WorldModel, pos, ang)

			WorldModel:SetRenderOrigin(pos)
			WorldModel:SetRenderAngles(ang)
		else
			WorldModel:SetPos(self:GetPos())
			WorldModel:SetAngles(self:GetAngles())
		end

		WorldModel:SetupBones()
		--WorldModel:DrawModel()
	end
end

local host_timescale = game.GetTimeScale

local addAng = Angle()
local addPos = Vector()
//local velpunch = Vector()

-- base fists offset from the eyes (x forward, z up): a bit closer and lower than before (was -12, 0, 0)
local vechuy = Vector(-15, 0, -1.5)

function SWEP:ModelAnim(model, pos, ang)
    local owner = self:GetOwner()

    if !IsValid(owner) or !owner:IsPlayer() then return end

    local ent = hg.GetCurrentCharacter(owner)
    local tr = hg.eyeTrace(owner, 60, ent)
    local eyeAng = owner:EyeAngles()

    local vel = ent:GetVelocity()
    local vellen = vel:Length()

    local vellenlerp = self.velocityAdd and self.velocityAdd:Length() or vellen

    if !tr then return end

    self.walkLerped = LerpFT(0.1, self.walkLerped or 0, (owner:InVehicle()) and 0 or vellenlerp * 200)
	self.walkTime = self.walkTime or 0
    
	local walk = math.Clamp(self.walkLerped / 200, 0, 1)
	
	self.walkTime = self.walkTime + walk * FrameTime() * 1 * game.GetTimeScale() * (owner:OnGround() and 1 or 0)

    self.velocityAdd = self.velocityAdd or Vector()
    self.velocityAddVel = self.velocityAddVel or Vector()

    self.velocityAddVel = LerpFT(0.9, self.velocityAddVel * 0.99, -vel * 0.01)
    self.velocityAddVel[3] = self.velocityAddVel[3]

    self.velocityAdd = LerpFT(0.03, self.velocityAdd, self.velocityAddVel)

	local huy = self.walkTime
	
	local x, y = math.cos(huy) * math.sin(huy) * walk + math.cos(CurTime() * 5) * walk * math.sin(CurTime() * 2) * 0.5, math.sin(huy) * walk * 1 + math.sin(CurTime() * 5) * walk * math.cos(CurTime() * 4) * 0.5

	x = x * 0.5
	y = y * 0.5

    if self:IsLocal() then
		addPos:Zero()
		addAng:Zero()

        addPos.z = x * 2 * vellenlerp * 0.3 - vellenlerp * 1
        addPos.y = y * 2 * vellenlerp * 0.3
    
        addAng.z = -x * 2// * vellenlerp * 0.3
        addAng.y = -y * 2// * vellenlerp * 0.3

        addPos.y = addPos.y - angle_difference.y * 2
        addAng.y = addAng.y + angle_difference.y * 4

        addPos.z = addPos.z + angle_difference.p * 2
        addAng.p = addAng.p + angle_difference.p * 4

        addAng.p = addAng.p + math.cos(CurTime() * 2) * 1

        //addPos.z = addPos.z + eyeAng[1] * 0.05
        addPos.x = addPos.x + eyeAng[1] * 0.05

        local veldot = self.velocityAdd:Dot(tr.Normal:Angle():Right())
        
        addAng.r = addAng.r - veldot * 5 + math.cos(CurTime() * 5) * walk * 2

        //addAng.p = addAng.p + math.cos(CurTime() * 2) * 1
		
        self.lastAddPos = addPos
	end


    //local inattack1 = self:GetAttackType() == 1 and math.max(self:GetLastAttack() - CurTime(),0) / self.AttackTime > 0 or false
    //local inattack2 = self:GetAttackType() == 2 and math.max(self:GetLastAttack() - CurTime(),0) / self.AttackTime > 0 or false

    //self.attackanim = LerpFT(0.1, self.attackanim, (inattack1 and 0.8 or 0) - (inattack2 and 0.3 or 0))
    //self.sprintanim = LerpFT(0.05, self.sprintanim, self:IsSprinting() and 1 or 0)

    local hpos = (self.HoldPos or vector_origin) + vechuy
    local hang = (self.HoldAng or angle_zero)

    local pos, ang = LocalToWorld(hpos + addPos, hang + addAng, tr.StartPos + self.velocityAdd, eyeAng)

    return pos, ang
end

-- furry claw animation set helper
function SWEP:GetFurryAnimSet()
	return {
		idle = "fists_idle_01",
		deploy = "fists_draw",
		attack = "fists_right",
		attack2 = "fists_left"
	}
end

SWEP.supportTPIK = true
SWEP.ismelee = true
-- ZCity main has this call commented out; the fork runs the hand IK (and a
-- forced ply:SetupBones) from the camera every frame. Toggle for testing
-- whether it is what hides the drop arm gesture in first person.
local cvHandsCameraIK = CLIENT and CreateClientConVar("hg_hands_camera_ik", "1", true, false,
	"1 = fork behaviour (hand IK from the camera), 0 = ZCity main behaviour", 0, 1)
function SWEP:Camera(eyePos, eyeAng, view, vellen)
	if not cvHandsCameraIK or cvHandsCameraIK:GetBool() then
		self:SetHandPos()
	end
	self:DrawWorldModel()
    local owner = self:GetOwner()
	if not IsValid(owner) then return end
	
	self.walkinglerp = Lerp(hg.lerpFrameTime2(0.1),self.walkinglerp or 0, owner.InVehicle and owner:InVehicle() and 0 or hg.GetCurrentCharacter(owner):GetVelocity():LengthSqr())
	self.huytime = self.huytime or 0
	local walk = math.Clamp(self.walkinglerp / 10000,0,1)
	
	self.huytime = self.huytime + walk * FrameTime() * 4 * host_timescale()
	if owner:IsSprinting() then
		walk = walk * 2
	end

	local huy = self.huytime
	
	local x,y = math.cos(huy) * math.sin(huy) * walk * 1,math.sin(huy) * walk * 1
	eyePos = eyePos - eyeAng:Up() * walk
	eyePos = eyePos - eyeAng:Up() * x * 0.5
	eyePos = eyePos - eyeAng:Right() * y * 0.5

    view.origin = (eyePos - (angle_difference_localvec * 150) - (position_difference * 0.5))
    
	return view
end

SWEP.rhandik = false
SWEP.lhandik = false

if CLIENT then
	if IsValid(handcuffmodel) then
		handcuffmodel:Remove()
	end

	local lpos,lang = Vector(-3.5,0,0),Angle(0,0,-90)

	--hook.Add("PostDrawPlayerRagdoll","Drawhandcuffs", function(ply,ent)
	function hg.CuffedAnim(ent, ply)
		if ply:IsRagdoll() or ent:IsRagdoll() then return end
		if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or not ply:GetNetVar("handcuffed",false) then return end
		
		local rh,lh = ply:LookupBone("ValveBiped.Bip01_R_Hand"),ply:LookupBone("ValveBiped.Bip01_L_Hand")
		local rhmat,lhmat = ply:GetBoneMatrix(rh),ply:GetBoneMatrix(lh)
				
		if not rhmat then return end
		
		handcuffmodel = IsValid(handcuffmodel) and handcuffmodel or ClientsideModel( "models/weapons/spy/w_handcuffs.mdl" )
		handcuffmodel:SetNoDraw( true )

		local model = handcuffmodel

		model:SetModelScale(1, 0)

		local angle = (rhmat:GetTranslation() - lhmat:GetTranslation()):Angle()
		angle[3] = -rhmat:GetAngles()[1]
		local pos,ang = LocalToWorld(lpos,lang,rhmat:GetTranslation(),angle)

		model:SetPos(pos)
		model:SetAngles(ang)

		model:SetRenderOrigin(pos)
		model:SetRenderAngles(ang)
		model:SetupBones()
		model:DrawModel()
		--model:SetRenderOrigin()
		--model:SetRenderAngles()
		return
	end
	--end)
end

local ang1 = Angle(90,-15,180)
local ang2 = Angle(90,15,0)

local ang4 = Angle(0,0,180)
local ang5 = Angle(0,0,0)

local ang3 = Angle(0,0,180)
local clamp = math.Clamp

function hg.handcuffedhands(ply)
	local posi, ang = ply:GetBonePosition(0)
	local dtime = SysTime() - (ply.dtimehandcuffs or SysTime())
	ply.crouchinglerp = Lerp(hg.lerpFrameTime2(0.1,dtime),ply.crouchinglerp or 0, (ply:IsFlagSet(FL_ANIMDUCKING)) and 1 or 0)
	ply.dtimehandcuffs = SysTime()
	ang1[1] = 90 - 50 * ply.crouchinglerp
	ang2[1] = 90 - 50 * ply.crouchinglerp

	local pos = posi + ang:Up() * (6 + 12 * ply.crouchinglerp) + ang:Right() * (2 + -14 * ply.crouchinglerp) + ang:Forward() * 4 * ply.crouchinglerp
	local pointpos = hg.torsoTrace(ply,20)
	--[[if hg.KeyDown(ply,IN_ATTACK2) then
		pos = pointpos.HitPos
		ply.lerphandpos = Lerp(hg.lerpFrameTime2(0.1,dtime), ply.lerphandpos or Vector(0,0,0), pos)
		hg.DragHandsToPos(ply,ply:GetActiveWeapon(),ply.lerphandpos,true,4.5,pointpos.Normal,ang3,angle_zero)
	else
		ply.lerphandpos = Lerp(hg.lerpFrameTime2(0.1,dtime), ply.lerphandpos or Vector(0,0,0), pos)
		hg.DragHandsToPos(ply,ply:GetActiveWeapon(),ply.lerphandpos,true,4.5,ang:Up(),ang1,ang2)
	end--]]
	hg.DragHandsToPos(ply, ply:GetActiveWeapon(), pos, true, 3.5, ang:Up(), ang1, ang2)
end

SWEP.KnuckleModel = "models/mosi/fallout4/props/weapons/melee/knuckles.mdl"
SWEP.offsetVec = Vector(2.2, -0.5, 0)
SWEP.offsetAng = Angle(0, 90, 90)
SWEP.idleVec = Vector(4.5, -2, -0.2)
SWEP.idleAng = Angle(0, 0, -80)

-- TPIK blocking vectors
-- (eye space: x forward, y left, z up) - closer and lower than before (was -2,3,6 / -2,-3,8)
local vecBlockingR = Vector(-2.5, 3, 2)
local vecBlockingL = Vector(-2.5, -3, 4)

-- Custom idle positioning vectors and angles for higher hand positions
local customIdleVecR = Vector(0,0,2)  -- Right hand higher position
local customIdleAngR = Angle(0,0,0)
local customIdleVecL = Vector(0,0,2) -- Left hand higher position  
local customIdleAngL = Angle(0,0,0)

if CLIENT then
	local function Smooth(x)
		x = math.Clamp(x, 0, 1)
		return x * x * (3 - 2 * x)
	end
	local function Mix(k, a, b) return LerpVector(k, a, b) end

	-- eye space: x forward, y left, z up
	local UP_LOAD_R, UP_LOAD_L = Vector(-6.5, -2.2, -9.5), Vector(1.5, -1, 2.2)
	local UP_PEAK_R, UP_PEAK_L = Vector(8, 3.5, 7), Vector(-3, -0.5, -1.5)
	local PUSH_LOAD, PUSH_OUT = Vector(-5.5, 0, -2), Vector(8.5, 0, 1.5)

	-- how a straight, a hook and a body shot travel (right hand; the left mirrors)
	-- twist: how far the shoulders go with it; back: how long it takes to come home
	local JAB = {
		-- the lead hand snaps straight out and back
		{ load = Vector(-1.6, -0.4, -0.4), out = Vector(7.4, 2.0, 1.2), arc = Vector(0, 0, 0.5), roll = 34, twist = 0.7, back = 0.24 },
		-- the rear hand, with the whole shoulder behind it
		{ load = Vector(-4.4, -1.2, -1.0), out = Vector(9.0, 3.6, 0.8), arc = Vector(0, -0.6, 0.8), roll = 40, twist = 1.5, back = 0.36 },
		-- round from the side, the elbow up
		{ load = Vector(-2.6, -4.6, -0.8), out = Vector(4.6, 8.4, 1.8), arc = Vector(3.4, -6.0, 1.6), roll = -58, twist = 1.35, back = 0.38 },
		-- up over the top and down onto it
		{ load = Vector(-4.2, -2.4, 3.4), out = Vector(8.0, 4.2, -2.6), arc = Vector(1.0, -1.8, 5.4), roll = 26, twist = 1.6, back = 0.42 },
	}
	local GUARD = Vector(-3.4, 1.6, 2.6)
	local HIT = 0.08 -- when the server lands it (FIST_HIT)

	local function Side(v, right)
		return right and v or Vector(v.x, -v.y, v.z)
	end

	-- load -> strike -> back, as an offset and a turn of the fist
	-- returns: right offset, left offset, right turn, left turn (pitch, roll)
	function SWEP:ActionPose()
		local r, l = Vector(), Vector()
		local rp, rr, lp, lr = 0, 0, 0, 0
		local clock = hg.HitstopVisualTime and hg.HitstopVisualTime(self) or CurTime()
		local now = CurTime()

		-- the uppercut
		local w = self:UpperWind()
		local t = self.upAt and clock - self.upAt or 99
		if t < 0.62 and t >= -0.2 then
			t = math.max(t, 0)
			local from = self.upFrom or 0
			if t < 0.12 then
				-- low and close to the body first, then up: a curve, not a line
				local k = Smooth(t / 0.12)
				r = Mix(k, UP_LOAD_R * from, UP_PEAK_R) + Vector(2.5, 0, -2.5) * math.sin(k * math.pi)
				l = Mix(k, UP_LOAD_L * from, UP_PEAK_L)
				rr, rp = Lerp(k, 55 * from, 20), Lerp(k, 20 * from, -28)
			else
				-- hangs at the top for a moment, then sinks back to the guard
				local k = Smooth((t - 0.19) / 0.43)
				r, l = Mix(k, UP_PEAK_R, r), Mix(k, UP_PEAK_L, l)
				rr, rp = Lerp(k, 20, 0), Lerp(k, -28, 0)
			end
			w = 0
		elseif w > 0 or (self.upW or 0) > 0.01 then
			-- the fist swings out and round on its way down to the hip while the
			-- other hand comes up to the chin; let go of early it just comes home
			local v = w > 0 and w or math.max((self.upW or 0) - FrameTime() * 5, 0)
			local round = math.sin(v * math.pi)
			r = UP_LOAD_R * Smooth(v) + Vector(-0.6, -2.4, 1.6) * round
			l = UP_LOAD_L * Smooth(v) + Vector(0.8, 0, 0) * round
			rr, rp = 62 * v, 24 * v
			lr = -10 * v
			if w > 0.8 then
				-- wound right up: it keeps coiling, and the arm strains to hold it
				local s = (w - 0.8) / 0.2
				local breath = math.sin(now * 3.1)
				r = r + Vector(-0.5 + breath * 0.35, 0, -0.5 - breath * 0.3) * s
				l = l + Vector(breath * 0.15, 0, breath * 0.2) * s
				r = r + Vector(math.sin(now * 37) * 0.08, math.cos(now * 43) * 0.08, math.sin(now * 31) * 0.1) * s
			end
			w = v
		end
		self.upW = w

		-- a punch: a short load, the shoulder drives it out, the other hand
		-- snaps back to guard, and the fist comes home the way it went
		local j = self.jabAt and clock - self.jabAt or 99
		if j < 0.58 and j >= -0.2 and w == 0 then
			j = math.max(j, 0)
			local way = JAB[self.jabKind or 1]
			local at, k
			if j < HIT * 0.4 then
				k = Smooth(j / (HIT * 0.4))
				at, k = way.load * k, -0.25 * k
			elseif j < HIT * 1.15 then
				k = math.ease.OutQuad((j - HIT * 0.4) / (HIT * 0.75))
				at = Mix(k, way.load, way.out) + way.arc * math.sin(k * math.pi)
				k = Lerp(k, -0.25, 1)
			else
				-- stays out there for a blink, then home the short way
				k = 1 - Smooth((j - HIT * 1.8) / way.back)
				at = way.out * k + way.arc * (math.sin(k * math.pi) * 0.3)
			end
			local right = self.jabRight
			local mine, other = Side(at, right), Side(GUARD, not right) * math.max(k, 0)
			local roll = way.roll * math.max(k, 0)
			if right then
				r, l, rr = r + mine, l + other, rr + roll
			else
				l, r, lr = l + mine, r + other, lr - roll
			end
			self.jabTwist = (right and 1 or -1) * k * way.twist
		else
			self.jabTwist = 0
		end

		-- between punches the hands don't stand still: they ride up and down with
		-- the feet, one a little behind the other
		local calm = math.Clamp((math.min(j, t, self.pushAt and clock - self.pushAt or 99) - 0.5) / 0.5, 0, 1) * (1 - math.min(w, 1))
		if calm > 0 then
			local ply = self:GetOwner()
			local pace = IsValid(ply) and math.Clamp(ply:GetVelocity():Length2D() / 120, 0, 1) or 0
			local beat = now * (4.4 + 1.6 * pace)
			local amp = calm * (0.55 + 0.3 * pace)
			r = r + Vector(math.sin(beat) * 0.7, math.sin(beat * 0.5) * 0.5, math.abs(math.sin(beat)) * 0.9 - 0.4) * amp
			l = l + Vector(math.sin(beat - 0.7) * 0.7, math.sin(beat * 0.5 - 0.4) * 0.5, math.abs(math.sin(beat - 0.5)) * 0.9 - 0.4) * amp
		end

		-- the push: elbows back, both palms drive out, then the hands come home
		local p = self.pushAt and clock - self.pushAt or 99
		if p < 0.75 and p >= -0.2 then
			p = math.max(p, 0)
			local at, turn
			if p < 0.13 then
				at = PUSH_LOAD * Smooth(p / 0.13)
				turn = 0.5 * Smooth(p / 0.13)
			elseif p < 0.23 then
				local k = math.ease.OutQuad((p - 0.13) / 0.1)
				at, turn = Mix(k, PUSH_LOAD, PUSH_OUT), Lerp(k, 0.5, 1)
			else
				local k = Smooth((p - 0.32) / 0.43)
				at, turn = Mix(k, PUSH_OUT, vector_origin), 1 - k
			end
			-- the hands spread a little on the way back and meet at the target
			r, l = r + at + Vector(0, -1.2 * (1 - turn), 0), l + at + Vector(0, 1.2 * (1 - turn), 0)
			rp, lp = rp - 38 * turn, lp - 38 * turn
		end

		-- something solid stopped the fist: it is knocked back and shudders
		local s = self.hgFistStop and now - self.hgFistStop or 99
		if s >= 0 and s < 0.35 then
			local k = math.exp(-s * 13) * (self.hgFistStopPow or 1)
			local jolt = Vector(-2.4 * k, math.sin(s * 88) * 0.4 * k, math.sin(s * 71) * 0.35 * k)
			-- the hand that hit takes it
			if self.jabAt and not self.jabRight and now - self.jabAt < 0.6 then
				l, r = l + jolt, r + jolt * 0.3
				lp = lp + math.sin(s * 76) * 6 * k
			else
				r, l = r + jolt, l + jolt * 0.35
				rp = rp + math.sin(s * 76) * 6 * k
			end
		end

		return r, l, rp, rr, lp, lr
	end
end

if CLIENT then
	-- The hands come from different models and sequences (the push has its own),
	-- and a change of either jumped. Every change now fades from the pose that
	-- was on screen, kept relative to the arms model so looking around is fine.
	local FADE = { idle = 0.26, wind = 0.16, Shove = 0.12, fists_draw = 0.14 }
	local HIT_FADE = 0.05

	function SWEP:PoseBegin(wm)
		local now = CurTime()
		local rootP, rootA = wm:GetRenderOrigin() or wm:GetPos(), wm:GetRenderAngles() or wm:GetAngles()
		local last = self.poseLast
		if self.poseShown ~= self.poseState then
			self.poseFrom = nil
			if last and next(last) and now - (self.poseLastAt or 0) < 0.2 and self.poseShown ~= nil then
				local from = {}
				for bone, v in pairs(last) do
					local p, a = WorldToLocal(v[1], v[2], self.poseRootP, self.poseRootA)
					from[bone] = { p, a }
				end
				self.poseFrom, self.poseFadeAt = from, now
				self.poseFade = FADE[self.poseState] or FADE[self.animseq or ""] or HIT_FADE
			end
			self.poseShown = self.poseState
		end
		if self.poseFrom then
			local k = (now - self.poseFadeAt) / self.poseFade
			if k >= 1 or k < 0 then self.poseFrom = nil else self.poseK = k * k * (3 - 2 * k) end
		end
		self.poseLast = last or {}
		self.poseLastAt, self.poseRootP, self.poseRootA = now, rootP, rootA
	end

	function SWEP:PoseFade(bone, pos, ang)
		local from = self.poseFrom and self.poseFrom[bone]
		if from then
			local p, a = LocalToWorld(from[1], from[2], self.poseRootP, self.poseRootA)
			pos, ang = LerpVector(self.poseK, p, pos), LerpAngle(self.poseK, a, ang)
		end
		local v = self.poseLast[bone]
		if v then v[1], v[2] = pos, ang else self.poseLast[bone] = { pos, ang } end
		return pos, ang
	end

	-- everyone else sees the shoulders go with the blow (your own camera sits
	-- on this body, so not on yours)
	function SWEP:BodyTwist(ply)
		if self:IsLocal() or self.twistFrame == FrameNumber() then return end
		self.twistFrame = FrameNumber()
		local yaw = 15 * (self.jabTwist or 0) - 20 * (self.upW or 0)
		local t = self.upAt and CurTime() - self.upAt or 99
		if t >= 0 and t < 0.5 then yaw = yaw + 26 * (1 - t / 0.5) end
		self.twist = LerpFT(0.35, self.twist or 0, yaw)
		if math.abs(self.twist) < 0.3 or not hg.bone_apply_matrix then return end
		local spine = ply:LookupBone("ValveBiped.Bip01_Spine2")
		local m = spine and ply:GetBoneMatrix(spine)
		if not m then return end
		local a, scale = m:GetAngles(), m:GetScale()
		a:RotateAroundAxis(vector_up, self.twist)
		m:SetAngles(a)
		m:SetScale(scale)
		hg.bone_apply_matrix(ply, spine, m)
	end
end

-- turns a whole hand around its wrist: every finger keeps its place on it
local function TurnHand(bonepos, boneang, wrist, from, to)
	local lp, la = WorldToLocal(bonepos, boneang, wrist, from)
	return LocalToWorld(lp, la, wrist, to)
end

local function HandTurn(wm, name, eye, pitch, roll)
	if math.abs(pitch) < 0.1 and math.abs(roll) < 0.1 then return end
	local b = wm:LookupBone(name)
	local m = b and wm:GetBoneMatrix(b)
	if not m then return end
	local from = m:GetAngles()
	local to = Angle(from)
	to:RotateAroundAxis(eye:Right(), -pitch)
	to:RotateAroundAxis(from:Forward(), roll)
	return m:GetTranslation(), from, to
end

function SWEP:SetHandPos(noset)
	local ply = self:GetOwner()
	
    if not IsValid(ply) or not IsValid(self.worldModel) then return end
	if IsValid(ply) and (not ply.shouldTransmit or ply.NotSeen) then return end
	ply:SetupBones()

	local ent = ply:GetNWEntity("carryent")
	local twohands = (ply:GetNetVar("carrymass",0) ~= 0 and ply:GetNetVar("carrymass",0) or ply:GetNetVar("carrymass2",0)) > 15
	self.rhandik = (self:GetFists()) or (IsValid(ent) and twohands)
	self.lhandik = (self:GetFists() and hg.CanUseLeftHand(ply)) or IsValid(ent)

	local bones2 = hg.TPIKBonesOther
	
    local ply_spine_index = ply:LookupBone("ValveBiped.Bip01_Spine4")
    if !ply_spine_index then return end
    local ply_spine_matrix = ply:GetBoneMatrix(ply_spine_index)
    local wmpos = ply_spine_matrix:GetTranslation()

	local wm = self:GetWM()
	if !IsValid(wm) then return end

	local inv = ply:GetNetVar("Inventory",{})
	local havekastet = inv["Weapons"] and inv["Weapons"]["hg_brassknuckles"]

	if havekastet then
		self.model = IsValid(self.model) and self.model or ClientsideModel(self.KnuckleModel)
		self.model:SetNoDraw(true)
	end

	if ply:GetNetVar("handcuffed",false) then
		hg.handcuffedhands(ply)

		return
	end

	local break_data = ply.Ability_NeckBreak

	if(break_data and IsValid(break_data.Victim))then
		local victim = break_data.Victim
		local head, anga = victim:GetBonePosition(victim:LookupBone("ValveBiped.Bip01_Head1"))
		head = head + anga:Right() * -3 + anga:Forward() * 2 - anga:Up() * break_data.Progress / 40
		local ang = victim:EyeAngles()

		ang[2] = ang[2] - break_data.Progress / 5
		
		hg.DragHandsToPos(ply, ply:GetActiveWeapon(), head, true, 2, ang:Forward(), ang4, ang5)
	end

	local ang = ply:EyeAngles()

	if self:GetFists() then
		local bones = hg.TPIKBonesRH

		local lastaddpos = self:IsLocal() and self.lastAddPos or vector_origin
		local posadd, _ = LocalToWorld(lastaddpos, angle_zero, vector_origin, ply:EyeAngles())
		//local posadd = self:IsLocal() and self.lastAddPos and -(-self.lastAddPos) or -(-vector_origin)

		-- TPIK blocking for right hand
		self.blockingR = LerpFT(0.1, self.blockingR or vector_origin, (self:GetBlocking() and vecBlockingR or vector_origin))
		local blocking = -(-self.blockingR)
		blocking:Rotate(ang)
		
		self:PoseBegin(wm)
		self:BodyTwist(ply)

		-- punches, the uppercut, the push and hits (ActionPose)
		local actR, actL, turnRP, turnRR, turnLP, turnLR = self:ActionPose()
		local shoving = Vector(actR)
		shoving:Rotate(ang)
		local wristR, fromR, toR = HandTurn(wm, "ValveBiped.Bip01_R_Hand", ang, turnRP, turnRR)
		local wristL, fromL, toL = HandTurn(wm, "ValveBiped.Bip01_L_Hand", ang, turnLP, turnLR)
		
		-- Custom idle positioning for right hand
		local targetIdleR = self:GetIsSwinging() and vector_origin or customIdleVecR
		self.customIdleR = LerpFT(0.15, self.customIdleR or vector_origin, targetIdleR)
		local customIdle = -(-self.customIdleR)
		customIdle:Rotate(ang)

		if self.rhandik then
			for _, bone in ipairs(bones) do
				local wm_boneindex = wm:LookupBone(self.fuckyoubones and self.fuckyoubones[bone] or bone)
				if !wm_boneindex then continue end
				local wm_bonematrix = wm:GetBoneMatrix(wm_boneindex)
				if !wm_bonematrix then continue end
				
				local ply_boneindex = ply:LookupBone(bone)
				if !ply_boneindex then continue end
				local ply_bonematrix = ply:GetBoneMatrix(ply_boneindex)
				if !ply_bonematrix then continue end

				local bonepos = wm_bonematrix:GetTranslation()
				local boneang = wm_bonematrix:GetAngles()

				bonepos.x = clamp(bonepos.x, wmpos.x - 38, wmpos.x + 38) -- clamping if something gone wrong so no stretching (or animator is fleshy)
				bonepos.y = clamp(bonepos.y, wmpos.y - 38, wmpos.y + 38)
				bonepos.z = clamp(bonepos.z, wmpos.z - 38, wmpos.z + 38)

				if wristR then bonepos, boneang = TurnHand(bonepos, boneang, wristR, fromR, toR) end
				bonepos, boneang = self:PoseFade(bone, bonepos, boneang)
				ply_bonematrix:SetTranslation(bonepos + posadd * -0.2 - ang:Right() * 2 + blocking + shoving + customIdle)
				ply_bonematrix:SetAngles(boneang)

				ply:SetBoneMatrix(ply_boneindex, ply_bonematrix)
				--ply:SetBonePosition(ply_boneindex, bonepos, boneang)
			end
		end

		local bones = hg.TPIKBonesLH

		posadd:Rotate(Angle(0,0,0))

		-- TPIK blocking for left hand
		self.blockingL = LerpFT(0.1, self.blockingL or vector_origin, (self:GetBlocking() and vecBlockingL or vector_origin))
		local blocking = -(-self.blockingL)
		blocking:Rotate(ang)
		
		local shovingL = Vector(actL)
		shovingL:Rotate(ang)
		
		-- Custom idle positioning for left hand
		local targetIdleL = self:GetIsSwinging() and vector_origin or customIdleVecL
		self.customIdleL = LerpFT(0.15, self.customIdleL or vector_origin, targetIdleL)
		local customIdleL = -(-self.customIdleL)
		customIdleL:Rotate(ang)

		if self.lhandik then
			for _, bone in ipairs(bones) do
				local wm_boneindex = wm:LookupBone(self.fuckyoubones and self.fuckyoubones[bone] or bone)
				if !wm_boneindex then continue end
				local wm_bonematrix = wm:GetBoneMatrix(wm_boneindex)
				if !wm_bonematrix then continue end
				
				local ply_boneindex = ply:LookupBone(bone)
				if !ply_boneindex then continue end
				local ply_bonematrix = ply:GetBoneMatrix(ply_boneindex)
				if !ply_bonematrix then continue end

				local bonepos = wm_bonematrix:GetTranslation()
				local boneang = wm_bonematrix:GetAngles()

				bonepos.x = clamp(bonepos.x, wmpos.x - 38, wmpos.x + 38) -- clamping if something gone wrong so no stretching (or animator is fleshy)
				bonepos.y = clamp(bonepos.y, wmpos.y - 38, wmpos.y + 38)
				bonepos.z = clamp(bonepos.z, wmpos.z - 38, wmpos.z + 38)

				if wristL then bonepos, boneang = TurnHand(bonepos, boneang, wristL, fromL, toL) end
				bonepos, boneang = self:PoseFade(bone, bonepos, boneang)
				ply_bonematrix:SetTranslation(bonepos + posadd * -0.7 + ang:Right() * 2 + blocking + shovingL + customIdleL)
				ply_bonematrix:SetAngles(boneang)
				
				ply:SetBoneMatrix(ply_boneindex, ply_bonematrix)
				--ply:SetBonePosition(ply_boneindex, bonepos, boneang)
			end
		end

	end

	if IsValid(ply) and havekastet then
		local offsetVec = self:GetFists() and self.offsetVec or self.idleVec
		local offsetAng = self:GetFists() and self.offsetAng or self.idleAng
		local boneid = ply:LookupBone("ValveBiped.Bip01_R_Hand")
		if not boneid then return end
		local matrix = ply:GetBoneMatrix(boneid)
		if not matrix then return end
		local newPos, newAng = LocalToWorld(offsetVec, offsetAng, matrix:GetTranslation(), matrix:GetAngles())
		local kastet = self.model
		kastet:SetPos(newPos)
		kastet:SetAngles(newAng)
		kastet:SetupBones()
		kastet:DrawModel()
		kastet:SetModelScale(0.9) -- с новыми руками можно будет 1 оставить
	end

	hg.DragHands(self:GetOwner(),self)
end

function SWEP:IsLocal()
	if SERVER then return end
	return self:GetOwner() == LocalPlayer()
end

if SERVER then
	SWEP.Weight = 0
	SWEP.AutoSwitchTo = false
	SWEP.AutoSwitchFrom = false
else
	SWEP.PrintName = "Hands"
	SWEP.Slot = 0
	SWEP.SlotPos = 1
	SWEP.DrawAmmo = false
	SWEP.DrawCrosshair = false
	SWEP.ViewModelFOV = 45
	SWEP.BounceWeaponIcon = false
	SWEP.WepSelectIcon = Material("vgui/wep_jack_hmcd_hands")
	SWEP.IconOverride = "vgui/wep_jack_hmcd_hands.png"
	local colWhite = Color(255, 255, 255, 255)
	local colGray = Color(200, 200, 200, 200)
	local lerpthing = 1
	local lerpalpha = 0
	local colwhite = Color(0, 0, 0, 0)
	local colred = Color(122, 0, 0, 0)
	function SWEP:DrawHUD()
		local owner = LocalPlayer()
		if GetViewEntity() ~= owner then return end
		if owner:InVehicle() then return end
		local Tr = hg.eyeTrace(owner,self.ReachDistance)
		if not Tr then return end
		local Size = math.max(math.min(1 - (Tr and Tr.Fraction or 0), 1), 0.1)
		local x, y = Tr.HitPos:ToScreen().x, Tr.HitPos:ToScreen().y

		if Tr.Hit and not self:GetFists() then
			if self:CanPickup(Tr.Entity) then
				lerpthing = Lerp(0.1, lerpthing, 0.1)
				colWhite.a = 255 * Size
				surface.SetDrawColor(colWhite)
				surface.DrawRect(x - 25 * lerpthing, y - 2.5, 50 * lerpthing, 5)
				surface.DrawRect(x - 2.5, y - 25 * lerpthing, 5, 50 * lerpthing)
			else
				lerpthing = Lerp(0.1, lerpthing, 1)
				colWhite.a = 255 * Size
				surface.SetDrawColor(colGray)
				draw.NoTexture()
				surface.SetDrawColor(colWhite)
				draw.NoTexture()
				surface.DrawRect(x - 25 * lerpthing, y - 2.5, 50 * lerpthing, 5)
				surface.DrawRect(x - 2.5, y - 25 * lerpthing, 5, 50 * lerpthing)
			end
		end

		do return end

		local ent = IsValid(Tr.Entity) and Tr.Entity.organism and Tr.Entity or owner
		if ent.organism then
			if Tr.Entity == ent then ent.is_lookedat = hg.KeyDown(owner, IN_RELOAD) end
			lerpalpha = LerpFT(0.1, lerpalpha, hg.KeyDown(owner, IN_RELOAD) and 255 + 2000 or 0)
			local lerpalpha = lerpalpha - 2000
			local org = ent.organism
			local add_x = 0
			local scrw, scrh = ScrW(), ScrH()
			local w, h = ScreenScale(30), ScreenScale(30)
			local add = ScreenScale(2)
			local posx, posy = scrw * 0.05, scrh * 0.95
			colwhite.a = lerpalpha / 1.1
			colred.a = lerpalpha / 1.1

			draw.RoundedBox(0, posx - 4, posy - h * 1.5 - 4, w * 10 + add * 10 + 8, 1.5 * h + 8, colred)
			draw.RoundedBox(0, posx, posy - h * 1.5, w * 10 + add * 10, 1.5 * h, colwhite)

			surface.SetFont("HomigradFontLarge")
			surface.SetTextColor(255, 255, 255, lerpalpha)
			local txt = "Afflictions shown for "..ent:GetPlayerName()..":"
			local w1, h1 = surface.GetTextSize(txt)
			surface.SetTextPos(scrw * 0.05, scrh * 0.95 - h - h1)
			surface.DrawText(txt)

			if org.blood and org.blood < 4000 then
				hg.DrawAffliction(posx + add_x, posy - h, w, h, (4000 - org.blood) / 4000, hg.afflictions.pale, lerpalpha, "Pale skin")

				add_x = add_x + w + add
			end

			if org.bleed and org.bleed > 0.1 then
				hg.DrawAffliction(posx + add_x, posy - h, w, h, math.min(org.bleed / 10, 1), hg.afflictions.bleeding, lerpalpha, "Bleeding")

				add_x = add_x + w + add
			end

			if org.disorientation and org.disorientation > 0.1 and ent == owner then
				hg.DrawAffliction(posx + add_x, posy - h, w, h, math.min(org.disorientation / 2, 1), hg.afflictions.concussion, lerpalpha, "Concussion")

				add_x = add_x + w + add
			end

			if org.rleg and org.rleg > 0 then
				hg.DrawAffliction(posx + add_x, posy - h, w, h, org.rleg, org.rleg > 0.999 and hg.afflictions.lfracture or hg.afflictions.lblunt, lerpalpha, org.rleg > 0.999 and "Right leg fracture" or "Right leg blunt trauma")
				
				add_x = add_x + w + add
			end

			if org.lleg and org.lleg > 0 then
				hg.DrawAffliction(posx + add_x, posy - h, w, h, org.lleg, org.lleg > 0.999 and hg.afflictions.lfracture or hg.afflictions.lblunt, lerpalpha, org.lleg > 0.999 and "Left leg fracture" or "Left leg blunt trauma")
				
				add_x = add_x + w + add
			end

			if org.rarm and org.rarm > 0 then
				hg.DrawAffliction(posx + add_x, posy - h, w, h, org.rarm, org.rarm > 0.999 and hg.afflictions.afracture or hg.afflictions.ablunt, lerpalpha, org.rarm > 0.999 and "Right arm fracture" or "Right arm blunt trauma")

				add_x = add_x + w + add
			end

			if org.larm and org.larm > 0 then
				hg.DrawAffliction(posx + add_x, posy - h, w, h, org.larm, org.larm > 0.999 and hg.afflictions.afracture or hg.afflictions.ablunt, lerpalpha, org.larm > 0.999 and "Left arm fracture" or "Left arm blunt trauma")

				add_x = add_x + w + add
			end

			if org.pain and org.pain > 20 and not org.otrub then
				hg.DrawAffliction(posx + add_x, posy - h, w, h, (org.pain - 20) / 30, hg.afflictions.pain, lerpalpha, "Pain")

				add_x = add_x + w + add
			end

			if org.o2 and org.o2[1] < 5 then
				hg.DrawAffliction(posx + add_x, posy - h, w, h, (5 - org.o2[1]) / 5, hg.afflictions.lung_failure, lerpalpha, "Lung failure")

				add_x = add_x + w + add
			end

			//hg.DrawAffliction(scrw * 0.05 + add_x, scrh * 0.95 - h, w, h, 1, 3, 255)

			if add_x == 0 then
				surface.SetFont("HomigradFontLarge")
				surface.SetTextColor(255, 255, 255, lerpalpha)
				surface.SetTextPos(scrw * 0.05, scrh * 0.95 - h)
				surface.DrawText("No afflictions.")
			end
		end
	end
end

local function WhomILookinAt(ply, cone, dist)
	local CreatureTr, ObjTr, OtherTr = nil, nil, nil
	for i = 1, 150 * cone do
		local Tr = hg.eyeTrace(ply,dist)
		if Tr.Hit and not Tr.HitSky and Tr.Entity then
			local Ent, Class = Tr.Entity, Tr.Entity:GetClass()
			if Ent:IsPlayer() or Ent:IsNPC() then
				CreatureTr = Tr
			elseif (Class == "prop_physics") or (Class == "prop_physics_multiplayer") or (Class == "prop_ragdoll") then
				ObjTr = Tr
			else
				OtherTr = Tr
			end
		end
	end

	if CreatureTr then return CreatureTr.Entity, CreatureTr.HitPos, CreatureTr.HitNormal, CreatureTr.PhysicsBone end
	if ObjTr then return ObjTr.Entity, ObjTr.HitPos, ObjTr.HitNormal, ObjTr.PhysicsBone end
	if OtherTr then return OtherTr.Entity, OtherTr.HitPos, OtherTr.HitNormal, OtherTr.PhysicsBone end
	return nil, nil, nil, nil
end


function SWEP:SetupDataTables()
	self:NetworkVar("Float", 0, "NextIdle")
	self:NetworkVar("Bool", 2, "Fists")
	self:NetworkVar("Float", 1, "NextDown")
	self:NetworkVar("Bool", 3, "Blocking")
	self:NetworkVar("Bool", 4, "IsCarrying")
	self:NetworkVar("Bool", 5, "IsSwinging")
	self:NetworkVar("Float", 3, "NextShove")
	self:NetworkVar("Bool", 6, "IsShoving")  -- Track shove animation state
	self:NetworkVar("Int", 0, "BlockCounter")  -- Track consecutive blocks
	self:NetworkVar("Float", 4, "LastBlockTime")  -- Track when last block occurred
	self:NetworkVar("Bool", 7, "IsChoking")
	self:NetworkVar("Entity", 0, "ChokeTarget")
	self:NetworkVar("Float", 5, "StartedBlocking")  -- when the guard went up (timed blocks, melee_combat)
	self:NetworkVar("Float", 6, "UpperStart")  -- when an uppercut began to be wound up, 0 = not
end

function SWEP:Deploy()
	local owner = self:GetOwner()
	if not IsValid(owner) then return true end

	if not IsFirstTimePredicted() then
		if owner.PlayerClassName == "furry" then
			local anims = self:GetFurryAnimSet()
			self:DoBFSAnimation(anims.deploy,1)
		else
			self:DoBFSAnimation("Draw",1)
		end
		local vm = owner:GetViewModel()
		if IsValid(vm) then
			vm:SetPlaybackRate(.1)
		end
		return true
	end

	self:SetNextPrimaryFire(CurTime() + .5)
	self:SetFists(false)
	self:SetIsShoving(false)
	self:UppercutStop()
	self:SetBlockCounter(0)
	self:SetLastBlockTime(0)
	self:SetNextDown(CurTime())
	self:SetNextShove(CurTime())
	if owner.PlayerClassName == "furry" then
		local anims = self:GetFurryAnimSet()
		self:DoBFSAnimation(anims.deploy,1)
	else
		self:DoBFSAnimation("Draw",1)
	end
	if owner.PlayerClassName == "sc_infiltrator" then
		self.PrintName = "CQC"
		self.WepSelectIcon = Material("vgui/inventory/perk_quick_reload")
	end
	return true
end

-- function SWEP:Holster()
	-- self:OnRemove()
	-- return true
-- end

function SWEP:CanPrimaryAttack()
	return true
end

function SWEP:CanSecondaryAttack()
	return true
end

local pickupWhiteList = {
	["prop_ragdoll"] = true,
	["prop_physics"] = true,
	["prop_physics_multiplayer"] = true
}

function SWEP:CanPickup(ent)
	if ent:IsNPC() then return false end
	if ent:IsPlayer() then return false end
	if ent:IsWorld() then return true end
	local class = ent:GetClass()
	if pickupWhiteList[class] then return true end
	if CLIENT then return true end
	if IsValid(ent:GetPhysicsObject()) then return true end
	return false
end

function SWEP:SecondaryAttack()
	local owner = self:GetOwner()
	if owner:InVehicle() then return end
	-- While faked and holding Ctrl the hands cannot shove: the mouse buttons
	-- are the ragdoll leg kicks then (same as the melee weapons).
	if IsValid(owner.FakeRagdoll) and owner:KeyDown(IN_DUCK) then return end
	if not IsFirstTimePredicted() then return end
	if self:GetFists() and self:GetOwner().PlayerClassName == "sc_infiltrator" then
		self:PrimaryAttack(true)
	end
	if self:GetFists() then return end
	if self:GetOwner():GetNetVar("handcuffed",false) then return end
	if SERVER then
		self:SetCarrying()
		local ply = self:GetOwner()
		local tr = util.QuickTrace(select(1, hg.eye(self:GetOwner())), self:GetOwner():GetAimVector() * self.ReachDistance, {self:GetOwner()})
		--if (IsValid(tr.Entity) or game.GetWorld() == tr.Entity) and self:CanPickup(tr.Entity) and not tr.Entity:IsPlayer() then
		if (IsValid(tr.Entity)) and self:CanPickup(tr.Entity) and not tr.Entity:IsPlayer() then
			local Dist = (select(1, hg.eye(self:GetOwner())) - tr.HitPos):Length()
			--if Dist < self.ReachDistance then
				sound.Play("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", self:GetOwner():GetShootPos(), 65, math.random(90, 110))
				local gBone, gPos = tr.PhysicsBone, tr.HitPos
				if tr.Entity:IsRagdoll() then
					local num, pos = hg.PickGrabPart(ply, tr.Entity, tr.PhysicsBone, tr.HitPos)
					if num then gBone, gPos = num, pos end
				end
				self:SetCarrying(tr.Entity, gBone, gPos, Dist)
				tr.Entity.Touched = true
				self:ApplyForce()
			--end
		elseif IsValid(tr.Entity) and tr.Entity:IsPlayer() then
			local Dist = (select(1, hg.eye(self:GetOwner())) - tr.HitPos):Length()
			if Dist < self.ReachDistance then
				sound.Play("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", self:GetOwner():GetShootPos(), 65, math.random(90, 110))
				self:GetOwner():SetVelocity(self:GetOwner():GetAimVector() * 20)
				tr.Entity:SetVelocity(-self:GetOwner():GetAimVector() * 50)
				self:SetNextSecondaryFire(CurTime() + .25)
				
				-- Check if target can be grabbed (superfighter OR Fury-13 OR target has low stamina/blood)
				local grabOwner = self:GetOwner()
				local canGrab = grabOwner.organism and grabOwner.organism.superfighter
				local isFury13 = self:GetOwner():GetNetVar("Fury13_Active", false)
				
				-- Fury-13 allows grabbing anyone regardless of stamina
				if isFury13 then
					canGrab = true
				elseif not canGrab and tr.Entity.organism then
					local targetStamina = tr.Entity.organism.stamina and tr.Entity.organism.stamina[1] or 0
					local targetBlood = tr.Entity.organism.blood or 5000
					canGrab = (targetStamina < 75) or (targetBlood < 3200)
				end
				
				if canGrab then
					hg.LightStunPlayer(tr.Entity, 3)
					timer.Simple(0,function()
						local rag = hg.GetCurrentCharacter(tr.Entity)
						if IsValid(rag) and rag ~= tr.Entity then
							local gBone, gPos = hg.ResolveGrabBone(owner, rag, tr.HitPos)
							self:SetCarrying(rag, gBone, gPos, Dist)
						end
					end)
				end
			end
		end
	end
end

SWEP.Checking = 0

function SWEP:ApplyForce()
	local ply = self:GetOwner()
	local target = self:GetOwner():GetAimVector() * self.CarryDist + select(1, hg.eye(ply))
	if not IsValid(self.CarryEnt) then return end
	local phys = self.CarryEnt:GetPhysicsObjectNum(self.CarryBone)
	if IsValid(phys) then
		local TargetPos = phys:GetPos()

		if self.CarryEnt.organism and ((ply.sendTimeOrg or 0) < CurTime()) then
			ply.sendTimeOrg = CurTime() + 0.5

			//hg.send_organism(self.CarryEnt.organism, ply)
		end

		if self.CarryPos then
			if self.CarryEnt:IsRagdoll() then
				TargetPos = LocalToWorld(self.CarryPos, angle_zero, phys:GetPos(), phys:GetAngles())
			else
				TargetPos = self.CarryEnt:LocalToWorld(self.CarryPos)
			end
		end

		local vec = target - TargetPos
		local len, mul = vec:Length(), phys:GetMass()
		
		vec:Normalize()

		-- Make ragdolls easier to carry
		if self.CarryEnt:GetClass() == "prop_ragdoll" then
			mul = mul * self.RagdollCarryForceMultiplier
		end

		if (ply.organism and ply.organism.superfighter) then
			mul = mul * 5
		end
		
		-- Fury-13 provides enhanced carrying force (3x multiplier)
		local isFury13 = ply:GetNetVar("Fury13_Active", false)
		if isFury13 then
			mul = mul * 3
		end
		
		local avec = vec * len * 3 - phys:GetVelocity()
		
		local Force = avec * mul
		-- Increase force limit for ragdolls to make them more responsive
		local forceLimit = 2000
		if self.CarryEnt:GetClass() == "prop_ragdoll" then
			forceLimit = forceLimit * 1.8
		end
		local ForceMagnitude = math.min(Force:Length(), forceLimit)
		
		Force = Force:GetNormalized() * ForceMagnitude
		
		if len > 15000 then
			self:SetCarrying()
			return
		end

		phys:Wake()
		self.CarryEnt:SetPhysicsAttacker(ply, 5)

		if SERVER then
			if self.CarryEnt.welds then
				for i, weld in pairs(self.CarryEnt.welds) do
					if IsValid(weld) then weld:Remove() end
				end
				self.CarryEnt.welds = nil
			end
			if (ply:GetGroundEntity() == self.CarryEnt) or (ply:GetEntityInUse() == self.CarryEnt) or IsValid(ply.FakeRagdoll) or self.CarryEnt:IsPlayerHolding() then
				self:SetCarrying()
				return
			end
		end

		if self.CarryEnt:GetClass() == "ent_hg_cyanide_canister" then
			ply.Guilt = math.max(ply.Guilt, 5)
		end

		if self.CarryEnt:GetClass() == "prop_ragdoll" then
			local ply2 = RagdollOwner(self.CarryEnt) or self.CarryEnt
			local bone = self.CarryEnt:GetBoneName(self.CarryEnt:TranslatePhysBoneToBone(self.CarryBone))
			
			if ply:KeyPressed(IN_RELOAD) then
				if SERVER and hg.DoctorPulse then hg.DoctorPulse(ply, self, self.CarryEnt, ply2, bone) end
				if not ply2.noHead and ply2.organism then
					
					if ply2.organism.CantCheckPulse then
						ply:ChatPrint("The armor is too thick to feel the pulse.")
					elseif ((bone == "ValveBiped.Bip01_L_Hand") or (bone == "ValveBiped.Bip01_R_Hand") or (bone == "ValveBiped.Bip01_Head1")) then
						local org = ply2.organism

						if org.heartstop then
							ply:ChatPrint("No pulse.")
						else
							ply:ChatPrint(org.pulse < 20 and "Barely can feel the pulse." or (org.pulse <= 50 and "Low pulse.") or (org.pulse <= 90 and "Normal pulse.") or "High pulse.")
						end

						if (org.last_heartbeat + 60) > CurTime() then
							ply:ChatPrint("The body is still warm.")
						else
							ply:ChatPrint((org.last_heartbeat + 180) < CurTime() and "The body has been here for awhile." or "The body is slightly warm")
						end
						
						if org.blood < 3500 then
							if org.blood < 1000 then
								ply:ChatPrint("Blood is barely present in this body.")
							else
								ply:ChatPrint("Pale skin.")
							end
						end

						if org.bleed > 0 then
							ply:ChatPrint("The body is bleeding "..((org.bleed > 10 and "profusely.") or (org.bleed > 5 and "moderately.") or "slightly."))
						end
						
						//org.bulletwounds = 0
						//org.stabwounds = 0
						//org.slashwounds = 0
						//org.bruises = 0
						//org.burns = 0
						//org.explosionwounds = 0

						if org.bulletwounds > 0 then
							ply:ChatPrint("You notice "..org.bulletwounds.." bullet wounds on this body.")
						end

						if org.stabwounds > 0 then
							ply:ChatPrint("You notice "..org.stabwounds.." stab wounds on this body.")//28 STAB WOUNDS. YOU WOULDNT LEAVE HIM A CHANCE, HUH?
						end

						if org.slashwounds > 0 then
							ply:ChatPrint("You notice "..org.slashwounds.." slashes on this body.")
						end

						local nBruises = math.Round(org.bruises or 0)
						if nBruises > 0 then
							ply:ChatPrint("You notice "..nBruises..(nBruises == 1 and " bruise" or " bruises").." on this body.")
						end

						if org.burns > 0 then
							ply:ChatPrint("The body was burned.")
						end

						if org.explosionwounds > 0 then
							ply:ChatPrint("The body appears to have blast trauma.")
						end

						if (bone == "ValveBiped.Bip01_Head1") then
							if (org.o2[1] < 10 or not org.alive) then
								ply:ChatPrint("Not breathing.")
							else
								ply:ChatPrint("Breathing.")
							end

							ply:ChatPrint(org.otrub and "No reaction." or "Reaction present.")

							if org.isPly and not org.otrub then
								org.owner:ChatPrint("You were checked for reaction.")
							end
						end
					end
					
					self.Checking = math.min(self.Checking + FrameTime() * 2, 10)
				else
					ply:ChatPrint("I dont think I need to check their vitals.")
				end
			end
		end

		if SERVER then
			local ply2 = self.CarryEnt
			local org = ply2.organism
			if ply:KeyDown(IN_ATTACK) and not (ply.organism and ply.organism.superfighter)
				and not (self.GetIsChoking and self:GetIsChoking()) then
				-- furry assimilation while carrying
				if ply.PlayerClassName == "furry" and self.CarryEnt:IsPlayer() then
					local victim = self.CarryEnt
					ply.assimProgress = (ply.assimProgress or 0) + FrameTime()
					net.Start("FurryAssimProgress")
						net.WriteFloat(ply.assimProgress)
					net.Send(ply)
					if ply.assimProgress >= 5 then
						victim.PlayerClassName = "furry"
						victim:SetModel("models/eradium/protogen_player.mdl")
						victim:EmitSound("furry/assimilation"..math.random(1,3)..".wav", 75)
						victim:SetNetVar("assimilated", true)
						victim:ViewPunch(Angle(math.random(-10,10),math.random(-10,10),0))
						ply.assimProgress = 0
					end
					return -- skip throw while assimilating
				end
				
				local bone = self.CarryEnt:GetBoneName(self.CarryEnt:TranslatePhysBoneToBone(self.CarryBone))

				local tr = {}
				tr.start = TargetPos
				tr.endpos = TargetPos - vector_up * 16
				tr.mask = MASK_SOLID_BRUSHONLY
				local trace = util.TraceLine(tr)

				if bone != "ValveBiped.Bip01_Spine2" or not trace.Hit then
					-- Adrenaline-based throwing force system
					local baseForce = 10000
					local maxForce = 16500
					local adrenalineLevel = ply.organism and ply.organism.adrenaline or 0
					local adrenalineMultiplier = math.min(adrenalineLevel / 3, 1) -- Cap at adrenaline level 3
					local throwForce = baseForce + (maxForce - baseForce) * adrenalineMultiplier
					
					-- Fury-13 provides 3x throw power
					local isFury13 = ply:GetNetVar("Fury13_Active", false)
					if isFury13 then
						throwForce = throwForce * 3
					end
					-- Bryant Moreland throws 1.5x harder.
					if ply.Profession == "cupcake" then
						throwForce = throwForce * 1.5
					end
					local builder = hg.occs and hg.occs.BuilderThrowMul(ply) or 1
					throwForce = throwForce * builder
					if hg.BrawlerMul then throwForce = throwForce * hg.BrawlerMul(ply, "throw") end
					phys:ApplyForceCenter(ply:GetAimVector() * throwForce)
					-- Removed body impact sound for throwing
					
					-- Set up ragdoll impact damage system
					if SERVER and self.CarryEnt:IsValid() and self.CarryEnt:GetClass() == "prop_ragdoll" then
						local ragdoll = self.CarryEnt
						local ragdollOwner = RagdollOwner(ragdoll)
						
						if ragdollOwner and ragdollOwner:IsValid() and ragdollOwner:IsPlayer() then
						-- Set up collision detection for thrown ragdoll
						timer.Simple(0.05, function()
							if IsValid(ragdoll) then
								ragdoll.IsThrownRagdoll = true
								ragdoll.ThrownTime = CurTime()
							end
						end)
						end
					end
					
					self:SetCarrying()
					return
				end

				if org and bone == "ValveBiped.Bip01_Spine2" and trace.Hit then
					if self.firstTimePrint then
						if not ply2.noHead then
							ply:ChatPrint("You are beginning to perform CPR.")
						else
							ply:ChatPrint("I dont think CPR would help here...")
						end
					end

					self.firstTimePrint = false
					if (self.CPRThink or 0) < CurTime() then
						self.CPRThink = CurTime() + (1 / 120) * 60
						if org.alive then
							//org.o2[1] = math.min(org.o2[1] + hg.organism.OxygenateBlood(org) * 2 * (ply.Profession == "doctor" and 2 or 1), org.o2.range)
							local cprMul = hg.occs and hg.occs.DoctorCPRMul(ply) or 1
							org.pulse = math.min(org.pulse + 5 * cprMul,70)
							org.CO = math.Approach(org.CO, 0, cprMul)
							org.COregen = math.Approach(org.COregen, 0, cprMul)
							
							if math.random(3) == 1 then
								org.lungsfunction = true
							end

							if math.random(50) == 1 and not (hg.occs and hg.occs.Active(ply, "doctor")) then
								local dmginfo = DamageInfo()
								dmginfo:SetDamageType(DMG_CRUSH)
								dmginfo:SetInflictor(self)
								hg.organism.input_list.chest(org, 1, 5, dmginfo)
							end

							if org.pulse > 15 then org.heartstop = false end
						end

						phys:ApplyForceCenter(-vector_up * 6000)

						--self.CarryEnt:EmitSound("physics/body/body_medium_impact_soft" .. tostring(math.random(7)) .. ".wav")
					end
				end
			else
				self.firstTimePrint = true
				self.firstTimePrint2 = true
			end

			if ply:KeyDown(IN_ATTACK) and (ply.organism and ply.organism.superfighter)
				and not (self.GetIsChoking and self:GetIsChoking()) then
				-- Adrenaline-based superfighter throwing force - extremely powerful
				local baseForce = 15000
				local maxForce = 20000
				local adrenalineLevel = ply.organism and ply.organism.adrenaline or 0
				local adrenalineMultiplier = math.min(adrenalineLevel / 3, 1) -- Cap at adrenaline level 3
				local adrenalineThrowForce = baseForce + (maxForce - baseForce) * adrenalineMultiplier
				local superThrowForce = adrenalineThrowForce * self.Penetration * 2 -- Superfighter multiplier
				
				-- Fury-13 provides additional 3x throw power even for superfighters
				local isFury13 = ply:GetNetVar("Fury13_Active", false)
				if isFury13 then
					superThrowForce = superThrowForce * 3
				end
				if ply.Profession == "cupcake" then
					superThrowForce = superThrowForce * 1.5
				end
				local builder = hg.occs and hg.occs.BuilderThrowMul(ply) or 1
				superThrowForce = superThrowForce * builder
				if hg.BrawlerMul then superThrowForce = superThrowForce * hg.BrawlerMul(ply, "throw") end
				phys:ApplyForceCenter(ply:GetAimVector() * superThrowForce)
				-- Removed body impact sound for throwing
				
				-- Set up ragdoll impact damage system for superfighter throws
				if SERVER and self.CarryEnt:IsValid() and self.CarryEnt:GetClass() == "prop_ragdoll" then
					local ragdoll = self.CarryEnt
					local ragdollOwner = RagdollOwner(ragdoll)
					
					if ragdollOwner and ragdollOwner:IsValid() and ragdollOwner:IsPlayer() then
						-- Set up collision detection for thrown ragdoll
						timer.Simple(0.05, function()
							if IsValid(ragdoll) then
								ragdoll.IsThrownRagdoll = true
								ragdoll.ThrownTime = CurTime()
							end
						end)
					end
				end
				
				self:SetCarrying()
				return
			end
		end
		
		-- A throw above clears CarryEnt; nothing below may touch it then.
		if not IsValid(self.CarryEnt) and self.CarryEnt ~= game.GetWorld() then return end

		if self.CarryPos then
			phys:ApplyForceOffset(Force, TargetPos)
		else
			phys:ApplyForceCenter(Force)
		end

		//hg.ShadowControl(self.CarryEnt, self.CarryBone, 0.1, angle_zero, 0, 0, target, 60, 40)

		if ply:KeyDown(IN_USE) and not ply:KeyDown(IN_WALK) then
			SetAng = SetAng or ply:EyeAngles()
			local commands = ply:GetCurrentCommand()
			local x, y = commands:GetMouseX(), commands:GetMouseY()
			if IsValid(self.CarryEnt) and self.CarryEnt:IsRagdoll() then
				rotate = Vector(0, -x, -y) / 6
			else
				rotate = Vector(0, -x, -y) / 4
			end

			//phys:AddAngleVelocity(rotate * phys:GetMass() / 10)
		end

		phys:ApplyForceCenter(Vector(0, 0, mul))
		phys:AddAngleVelocity(-phys:GetAngleVelocity() / 10)
	end
end

function SWEP:GetCarrying()
	return self.CarryEnt
end

-- the head within reach that the owner is looking at, of someone on the floor
local CHOKE_REACH = 74
local function HeadInReach(owner)
	local eye, aim = select(1, hg.eye(owner)), owner:GetAimVector()
	local best, bestOff
	for _, ply in player.Iterator() do
		local rag = ply.FakeRagdoll
		if ply ~= owner and IsValid(rag) and ply:Alive() and ply.organism then
			local num = hg.realPhysNum(rag, 10)
			local phys = num and rag:GetPhysicsObjectNum(num)
			if IsValid(phys) then
				local to = phys:GetPos() - eye
				local along = to:Dot(aim)
				if along > 0 and to:LengthSqr() < CHOKE_REACH * CHOKE_REACH then
					local off = (to - aim * along):LengthSqr()
					if off < 13 * 13 and (not bestOff or off < bestOff) then
						local tr = util.TraceLine({ start = eye, endpos = phys:GetPos(), filter = { owner, rag }, mask = MASK_SOLID_BRUSHONLY })
						if not tr.Hit then best, bestOff = rag, off end
					end
				end
			end
		end
	end
	return best
end

-- Alt+E held on the head: down on your haunches, then the arm goes round
local CHOKE_HOLD = 0.45
function SWEP:ChokeAim(owner, held)
	local rag = held and not IsValid(owner.FakeRagdoll) and HeadInReach(owner) or nil
	if not rag then
		if self.chokeAim then
			self.chokeAim = nil
			owner:SetNWFloat("ChokeAim", 0)
		end
		return
	end
	if not owner:Crouching() and not owner:KeyDown(IN_DUCK) then
		if (self.chokeTold or 0) < CurTime() then
			self.chokeTold = CurTime() + 4
			owner:Notify("I have to get down to their head.", 4, "choke_crouch", 0)
		end
		return
	end
	if self.chokeAim ~= rag then
		self.chokeAim, self.chokeAimAt = rag, CurTime()
		owner:SetNWFloat("ChokeAim", CurTime())
	elseif CurTime() - self.chokeAimAt >= CHOKE_HOLD then
		self.chokeAim = nil
		owner:SetNWFloat("ChokeAim", 0)
		self:StartChoke(rag)
	end
end

function SWEP:StartChoke(rag, test)
	if CLIENT then return end
	local owner = self:GetOwner()
	if not IsValid(owner) or IsValid(owner.FakeRagdoll) then return end
	if not IsValid(rag) or not rag:IsRagdoll() or rag.StrangleLocked then return end
	local org = owner.organism
	if org then
		if org.otrub or org.incapacitated then return end
		local arms = 0
		if org.larmamputated or (org.larm or 0) >= 1 then arms = arms + 1 end
		if org.rarmamputated or (org.rarm or 0) >= 1 then arms = arms + 1 end
		if arms > 0 then owner:Notify("Not with this arm.", 4, "choke_arm", 0) return end
		if not test and org.stamina and org.stamina[1] and org.stamina[1] < 45 then
			owner:Notify("I'm too worn out for that.", 4, "choke_tired", 0)
			return
		end
	end
	local ragOwner = RagdollOwner(rag)
	if not ragOwner or not ragOwner:IsPlayer() or ragOwner == owner or not ragOwner:Alive() then return end
	-- modes that use Alt+E on a downed player for something else return false
	if hook.Run("HG_CanChoke", owner, ragOwner, rag) == false then return end

	self:SetCarrying()
	self.ChokeRagdoll = rag
	self:SetChokeTarget(rag)
	self:SetIsChoking(true)
	self:SetFists(false)
	rag.Strangler = owner
	rag.StrangleLocked = true
	if not rag._oldCollisionGroup then
		rag._oldCollisionGroup = rag:GetCollisionGroup()
	end
	rag:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	hg.Choke.Begin(owner, rag, "arm")
end
function SWEP:StopChoke()
	if CLIENT then return end
	if not self.GetIsChoking or not self:GetIsChoking() then return end
	local rag = self.ChokeRagdoll or (self.GetChokeTarget and self:GetChokeTarget()) or nil
	if IsValid(rag) then
		rag.Strangler = nil
		rag.StrangleLocked = nil
		if rag._oldCollisionGroup then
			rag:SetCollisionGroup(rag._oldCollisionGroup)
			rag._oldCollisionGroup = nil
		end
		if hg.Choke then hg.Choke.End(rag) end
	end
	self.ChokeRagdoll = nil
	if self.SetChokeTarget then
		self:SetChokeTarget(NULL)
	end
	if self.SetIsChoking then
		self:SetIsChoking(false)
	end
end

function SWEP:SetCarrying(ent, bone, pos, dist)
	local owner = self:GetOwner()
	if not IsValid(owner) then return end

	if IsValid(ent) or game.GetWorld() == ent then
		self.CarryEnt = ent
		self.CarryBone = bone
		self.CarryDist = dist * 0.7
		if SERVER and hg.StopGetupOnGrab then hg.StopGetupOnGrab(ent, bone or 0, owner) end

		local phys = self.CarryEnt:GetPhysicsObjectNum(self.CarryBone)

		if ent:GetClass() ~= "prop_ragdoll" then
			self.CarryPos = ent:WorldToLocal(pos)
		else
			self.CarryPos = WorldToLocal(pos, angle_zero, phys:GetPos(), phys:GetAngles())
		end
		
		if not IsValid(owner:GetNetVar("carryent")) then
			owner:SetNetVar("carryent", self.CarryEnt)
			owner:SetNetVar("carrybone", self.CarryBone)
			owner:SetNetVar("carrymass", phys:GetMass())
			owner:SetNetVar("carrypos", self.CarryPos)
		end

		if not self.CarryEnt:GetCustomCollisionCheck() then
			self.CarryEnt:SetCustomCollisionCheck(true)
			self.CarryEnt:CollisionRulesChanged()
			owner:CollisionRulesChanged()

			self.CarryEnt:CallOnRemove("removenarsla",function()
				if not IsValid(owner) then return end
				owner:CollisionRulesChanged()
				owner:SetNetVar("carryent",nil)
				owner:SetNetVar("carrybone",nil)
				owner:SetNetVar("carrymass",nil)
				owner:SetNetVar("carrypos",nil)
			end)

			owner:SetNetVar("carrymass",self.CarryEnt:GetPhysicsObjectNum(self.CarryBone):GetMass())
		end
	else
		if SERVER and self.GetIsChoking and self:GetIsChoking() then
			self:StopChoke()
		end
		-- let go of or thrown: a thing that flies into someone knocks them over
		if SERVER and hg.NoteThrownProp then hg.NoteThrownProp(self.CarryEnt, owner) end
		if IsValid(self.CarryEnt) and self.CarryEnt:GetCustomCollisionCheck() then
			self.CarryEnt:CollisionRulesChanged()
			owner:CollisionRulesChanged()
			//self.CarryEnt:SetCustomCollisionCheck(false)
		end

		if IsValid(owner:GetNetVar("carryent")) then
			owner:SetNetVar("carryent",nil)
			owner:SetNetVar("carrybone",nil)
			owner:SetNetVar("carrypos",nil)
			owner:SetNetVar("carrymass",0)
		end

		self.CarryEnt = nil
		self.CarryBone = nil
		self.CarryPos = nil
		self.CarryDist = nil
	end
end

-- Removed ACT_HL2MP_FIST_BLOCK animation hook - using TPIK blocking only

function SWEP:Think()
	local owner = self:GetOwner()

	self.Checking = math.max(self.Checking - FrameTime(), 0)
	if IsValid(owner) and owner:IsPlayer() then
		self:UppercutThink(owner)
		if SERVER then self:FistHitThink(owner) end
	end

	if self:GetOwner():GetNWBool("TauntHolsterWeapons", false) then
		self:SetFists(false)
		self:SetBlocking(false)
		self:SetIsShoving(false)
		self:SetBlockCounter(0)
		self:SetCarrying()
		self:Reload()
		return
	end

	if SERVER and IsValid(owner) then
		local altUseNow = owner:KeyDown(IN_USE) and owner:KeyDown(IN_WALK)
		-- Alt+E: let go, or (held on the head of someone on the floor) take hold
		if self:GetIsChoking() then
			if altUseNow and not self._altUseHeld then
				self:StopChoke()
				self._altUseSpent = true
			end
		elseif not self._altUseSpent then
			self:ChokeAim(owner, altUseNow)
		end
		if not altUseNow then self._altUseSpent = nil end
		self._altUseHeld = altUseNow

		-- what moves and hurts the one being held: homigrad/fake/sv_chokehold.lua
		if self:GetIsChoking() then
			local rag, org = self:GetChokeTarget(), owner.organism
			local stamina = org and org.stamina
			if not IsValid(rag) or not IsValid(rag.hgChoke and rag.hgChoke.by) or IsValid(owner.FakeRagdoll)
				or org and (org.otrub or org.incapacitated) then
				self:StopChoke()
			elseif stamina and stamina[1] then
				stamina[1] = math.max(stamina[1] - 3 * FrameTime(), 0)
				if stamina[1] < 12 then
					owner:Notify("I can't hold on.", 4, "choke_tired", 0)
					self:StopChoke()
				end
			end
		end
	end
	-- Ctrl while ragdolled is the kick modifier, not a block: RMB must not
	-- raise the guard then (the fake punch system reads the raw keys).
	local ducked = IsValid(owner.FakeRagdoll) and owner:KeyDown(IN_DUCK)

	-- fracLootHold: the loot screen is holding this (sv_inventory.lua LootGrab)
	local lootHold = self.fracLootHold ~= nil and self.fracLootHold == self.CarryEnt
	if IsValid(owner) and (owner:KeyDown(IN_ATTACK2) or lootHold) and not self:GetFists() then
		if IsValid(self.CarryEnt) or game.GetWorld() == self.CarryEnt then self:ApplyForce() end
	elseif self.CarryEnt then
		self:SetCarrying()
	end

	local MC = hg.MeleeCombat
	local blockPressTime = MC and MC.TrackBlockPress and MC.TrackBlockPress(self, owner:KeyDown(IN_ATTACK2))

	if (self.GetIsChoking and self:GetIsChoking()) then
		self:SetFists(false)
	elseif self:GetFists() and not ducked and owner:KeyDown(IN_ATTACK2) and (self:GetNextSecondaryFire() < CurTime()) and owner.PlayerClassName ~= "sc_infiltrator" then
		self:SetNextPrimaryFire(CurTime() + .5)
		if not self:GetBlocking() then
			-- remember when the guard went up: a freshly timed guard blocks strongly, a held one weakly
			-- SetStartedBlocking can be missing on fists that existed before a Lua refresh
			-- (their data table predates it); it is there again once they are re-created
			if MC and MC.MarkGuardRaised then
				MC.MarkGuardRaised(self, blockPressTime)
			elseif self.SetStartedBlocking then
				self:SetStartedBlocking(CurTime())
			end
		end
		self:SetBlocking(true)
	else
		self:SetBlocking(false)
		if SERVER then
			self:SetBlockCounter(0)
		end
	end

	local HoldType = "normal"
	if self:GetFists() then
		if CLIENT and self:GetHoldType() != "camera" then
			self:DoBFSAnimation("Draw",1)
		end
		HoldType = "camera"
		local Time = CurTime()
		if self:GetNextIdle() < Time then
			self:UpdateNextIdle()
		end

		if self:GetBlocking() then
			self:SetNextDown(Time + 1)
		end
	else
		HoldType = "normal"
	end

	if IsValid(self.CarryEnt) or self.CarryEnt then HoldType = "normal" end
	if SERVER then self:SetHoldType(HoldType) end
end

--\\ uppercut: hold LMB to wind it up, let go to throw it. A tap is a punch,
-- same as the charged swings of the melee weapons (melee_combat/sh_melee_charge.lua)
local UPPER = { DELAY = 0.14, WIND = 0.55, MIN = 0.12, HIT = 0.09, LEN = 0.85, FROM = 0.07 }

local function CanUppercut(self, owner)
	if not owner:IsPlayer() or owner:IsBot() or owner.PlayerClassName == "furry" then return false end
	if IsValid(owner.FakeRagdoll) or self:GetIsChoking() or not owner:KeyDown(IN_ATTACK) then return false end
	if hg.MeleeCharge and hg.MeleeCharge.Enabled and not hg.MeleeCharge.Enabled:GetBool() then return false end
	local org = owner.organism
	if istable(org) and (org.rarmamputated or org.otrub or (org.rarm or 0) >= 1) then return false end
	return true
end

-- The blow lands when the fist is out there, not on the click: that is also what
-- the hit stop holds. Run from Think, so the lag compensation is the attacker's own.
local FIST_HIT = 0.08

-- the four of a combination: jab, cross, hook, overhand
function SWEP:NextPunch()
	if CurTime() - (self.hgPunchAt or -10) > 1.5 then return 1 end
	return (self.hgPunchN or 0) % 4 + 1
end

function SWEP:FistHit(delay, special, rand, pow)
	if CLIENT then return end
	self.hgFistHit = { CurTime() + delay, special, rand, pow }
end

function SWEP:FistHitThink(owner)
	local hit = self.hgFistHit
	if not hit or CurTime() < hit[1] then return end
	self.hgFistHit = nil
	if CurTime() - hit[1] > 0.3 or not owner:Alive() or owner:GetActiveWeapon() ~= self then return end
	if IsValid(owner.FakeRagdoll) or (owner.organism and owner.organism.otrub) then return end
	self:AttackFront(hit[2], hit[3], hit[4])
end

function SWEP:UppercutStop(lock)
	self.hgFistHold, self.hgFistWound = nil, nil
	self.hgFistLock = lock or nil
	if SERVER and self.SetUpperStart and self:GetUpperStart() ~= 0 then self:SetUpperStart(0) end
end

function SWEP:UppercutThink(owner)
	if not self.hgFistHold and not self.hgFistLock then return end
	if CLIENT and (owner ~= LocalPlayer() or not IsFirstTimePredicted()) then return end

	local down = owner:KeyDown(IN_ATTACK)
	if not down then self.hgFistLock = nil end
	local hold = self.hgFistHold
	if not hold then return end

	if not self:GetFists() or self:GetBlocking() or self:GetIsShoving() or owner:KeyDown(IN_ATTACK2) or owner:KeyDown(IN_RELOAD)
		or owner:KeyDown(IN_USE) or IsValid(owner.FakeRagdoll) or owner:InVehicle() then
		self:UppercutStop(down)
		return
	end

	local wound = CurTime() - hold - UPPER.DELAY
	if down then
		if wound >= 0 and not self.hgFistWound then
			self.hgFistWound = CurTime()
			if SERVER and self.SetUpperStart then self:SetUpperStart(CurTime()) end
			if CLIENT then ViewPunch(Angle(1.6, 1.4, 1)) end
		end
		return
	end

	self:UppercutStop()
	self.hgFistGo = true
	if wound >= UPPER.MIN then
		self.hgUpperPow = math.Clamp(wound / UPPER.WIND, 0.25, 1)
		self:PrimaryAttack(true)
	else
		self:PrimaryAttack()
	end
	self.hgFistGo = nil
end
--//

function SWEP:PrimaryAttack(forcespecial)
	local owner = self:GetOwner()
	if owner:InVehicle() then return end
	if self:GetIsChoking() then return end -- the arms are busy
	-- While faked and holding Ctrl the fists stay up but cannot punch: the
	-- mouse buttons drive the ragdoll leg kicks instead (same as melee weapons).
	if IsValid(owner.FakeRagdoll) and owner:KeyDown(IN_DUCK) then return end
	if (self.attacked or 0) > CurTime() then return end
	local side = "fists_left"
	local ply = self:GetOwner()
	-- left, right, left, right: it starts over after a pause
	local rand = self:NextPunch() % 2 == 0
	local twohands = (ply:GetNetVar("carrymass",0) ~= 0 and ply:GetNetVar("carrymass",0) or ply:GetNetVar("carrymass2",0)) > 15

	local inv = ply:GetNetVar("Inventory",{})
	local havekastet = inv["Weapons"] and inv["Weapons"]["hg_brassknuckles"]

	if rand or (CLIENT and ((self:GetOwner():GetTable().ChatGestureWeight >= 0.1) or twohands)) or havekastet then
		side = "fists_right"
	end
	if self:GetOwner():KeyDown(IN_ATTACK2) and self:GetOwner().PlayerClassName ~= "sc_infiltrator" then return end
	if self:GetOwner():GetNetVar("handcuffed",false) then return end
	local olddown = self:GetNextDown()
	self:SetNextDown(CurTime() + 7)
	if not self:GetFists() then
		self:SetFists(true)
		self:DoBFSAnimation("Draw",1)
		self:SetNextPrimaryFire(CurTime() + .35)
		return
	end
	
	if self:GetBlocking() then return end
	-- Commented out to allow punching while running
	--if self:GetOwner():KeyDown(IN_SPEED) then return end
	
	-- Check for shove input: E key held while fists are raised. Alt+E is the
	-- choke, so it must not also shove.
	if self:GetOwner():KeyDown(IN_USE) and self:GetFists()
		and not self:GetOwner():KeyDown(IN_WALK) then
		if (self:GetNextShove() or 0) <= CurTime() then
			self:ShoveAttack()
			return
		else
			return -- Still on cooldown
		end
	end
	
	-- held: maybe an uppercut. UppercutThink decides when the button comes up.
	if not forcespecial and not self.hgFistGo and CanUppercut(self, owner) then
		if not self.hgFistLock and not self.hgFistHold and (SERVER or IsFirstTimePredicted()) then self.hgFistHold = CurTime() end
		return
	end

	if not IsFirstTimePredicted() then return end
	local attackDelay = 0.5
	if ply.PlayerClassName ~= "furry" then
		attackDelay = 0.45
	end
	self.attacked = CurTime() + attackDelay
	
	-- bots hold the button down and never wind up: now and then they throw one
	local special_attack = forcespecial == true or (ply:IsBot() and math.random(6) == 1)
	local pow = self.hgUpperPow or 0.6
	self.hgUpperPow = nil
	if special_attack then rand = true end
	self.hgPunchN, self.hgPunchAt = special_attack and 0 or self:NextPunch(), CurTime()

	-- Set swinging state for custom idle positioning
	self:SetIsSwinging(true)
	timer.Simple(0.7, function()
		if IsValid(self) then self:SetIsSwinging(false) end
	end)

	if CLIENT and self:IsLocal() then
		if special_attack then
			-- drops with the shoulder, then drives up with the fist
			ViewPunch(Angle(-4 - 3 * pow, 2.5, -3 * pow))
		else
			local n = self.hgPunchN or 1
			local side = rand and 1 or -1
			-- each one moves the head its own way
			if n == 3 then ViewPunch(Angle(-0.5, -4.5 * side, 7 * side))
			elseif n == 4 then ViewPunch(Angle(3.5, -2.5 * side, 7 * side))
			else ViewPunch(Angle(-1.2, -2.2 * side, (n == 2 and 6.5 or 4) * side)) end
		end
	end

	local furry = ply.PlayerClassName == "furry"
	if special_attack then
		self:DoBFSAnimation(furry and self:GetFurryAnimSet().attack or "Attack_Charge_End", UPPER.LEN)
		if SERVER then
			SuppressHostEvents(NULL)
			sound.Play("weapons/nmrih/items/shove_0" .. math.random(1,5) .. ".wav", self:GetPos(), 68, math.random(112, 126))
			-- lands as the fist comes up past the chin
			self:FistHit(UPPER.HIT, true, true, pow)
		end
	else
		if furry then
			local anims = self:GetFurryAnimSet()
			self:DoBFSAnimation(rand and anims.attack or anims.attack2, 0.8)
		else
			self:DoBFSAnimation(rand and "Attack_Quick" or "Attack_Quick2", 0.8)
		end

		if SERVER then
			-- Higher pitch version of shove sound for swing
			-- (the engine keeps sounds of a predicted attack from the attacker)
			SuppressHostEvents(NULL)
			sound.Play("weapons/nmrih/items/shove_0" .. math.random(1,5) .. ".wav", self:GetPos(), 70, math.random(130, 150))
			self:FistHit(FIST_HIT, false, rand)
		end
	end

	if CLIENT and self.IsLocal and not self:IsLocal() then
		self:GetOwner():AddVCDSequenceToGestureSlot(GESTURE_SLOT_ATTACK_AND_RELOAD,self:GetOwner():LookupSequence((special_attack or rand) and "range_fists_r" or "range_fists_l"),0,true)
	end

	self:UpdateNextIdle()

	local primaryBase = 0.6
	local secondaryBase = 0.6
	local specialExtra = special_attack and 0.5 or 0
	if ply.PlayerClassName ~= "furry" then
		primaryBase = 0.5
		secondaryBase = 0.5
		specialExtra = special_attack and 0.4 or 0
	end

	-- the owner can be an NPC / dead / have no organism; reading stamina
	-- directly on it crashed the attack when the organism was gone
	local stamina = type(ply.organism) == "table" and ply.organism.stamina
		and tonumber(ply.organism.stamina[1]) or 180
	self:SetNextPrimaryFire(CurTime() + primaryBase * math.Clamp((180 - stamina) / 90,1,2) + specialExtra)
	self:SetNextSecondaryFire(CurTime() + secondaryBase + specialExtra)
	self:SetLastShootTime(CurTime())
end

-- the first set that is installed: Z-City's content, else the game's own
local punchSounds
local function PunchSound()
	if not punchSounds then
		punchSounds = {}
		for i = 1, 8 do
			local s = "weapons/melee/blunt_light" .. i .. ".wav"
			if file.Exists("sound/" .. s, "GAME") then punchSounds[#punchSounds + 1] = s end
		end
		if #punchSounds == 0 then
			for i = 1, 6 do punchSounds[i] = "physics/body/body_medium_impact_hard" .. i .. ".wav" end
		end
	end
	return punchSounds[math.random(#punchSounds)]
end

SWEP.HitstopMul = 1.5 -- sh_hitstop.lua

function SWEP:AttackFront(special_attack, rand, pow)
	if CLIENT then return end
	local owner = self:GetOwner()
	--self.PenetrationCopy = -(-self.Penetration) -- это как
	owner:LagCompensation(true)
	-- Increased right hook range for better reach
	local Ent, HitPos, HitNormal, physbone = WhomILookinAt(owner, .3, special_attack and 54 or 45)
	pow = pow or 0.6
	local AimVec = owner:GetAimVector()
	-- an uppercut drives up through the target, not away from you
	if special_attack then
		AimVec = Vector(AimVec.x, AimVec.y, math.max(AimVec.z, 0) + 0.9)
		AimVec:Normalize()
	end
	if IsValid(Ent) or (Ent and Ent.IsWorld and Ent:IsWorld()) then
		if string.find(Ent:GetClass(),"break") and Ent:GetBrushSurfaces()[1] and string.find(Ent:GetBrushSurfaces()[1]:GetMaterial():GetName(),"glass") then
			Ent:EmitSound("physics/glass/glass_sheet_impact_hard"..math.random(3)..".wav")
			if math.random(1,8) == 8 then
				hg.organism.AddWoundManual(owner, math.Rand(15,25), vector_origin, AngleRand(), owner:LookupBone("ValveBiped.Bip01_"..(rand and "R" or "L").."_Hand"), CurTime())
				Ent:Fire("Break")
			end

			owner:LagCompensation(false) // idiot

			return
		end

		local inv = owner:GetNetVar("Inventory",{})
		local havekastet = inv["Weapons"] and inv["Weapons"]["hg_brassknuckles"]
		local SelfForce, Mul = 150, 1 * (havekastet and 1.7 or 1)
		SuppressHostEvents(NULL)
		hg.HitSound("physics/flesh/flesh_impact_hard" .. math.random(1, 6) .. ".wav", HitPos, 75, math.random(95, 110) - (special_attack and 12 or 0), special_attack and 1 or 0.8)
		-- the smack itself, on top of the thud
		if owner.PlayerClassName ~= "furry" then
			local smack = PunchSound()
			if smack then hg.HitSound(smack, HitPos, 72, math.random(95, 108) - (special_attack and 10 or 0), special_attack and 1 or 0.75) end
		end
		if not self:IsEntSoft(Ent) and hg.Hitstop then
			hg.Hitstop(owner, Ent, special_attack and 0.12 or 0.08, HitPos)
		end
		if self:IsEntSoft(Ent) then
			SelfForce = 25
			if Ent:IsPlayer() and IsValid(Ent:GetActiveWeapon()) and Ent:GetActiveWeapon().GetBlocking and Ent:GetActiveWeapon():GetBlocking() and not RagdollOwner(Ent) then
				hg.HitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", HitPos, 65, math.random(90, 110))
			else
				hg.HitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", HitPos, 65, math.random(90, 110))
			end
		else
			hg.HitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", HitPos, 65, math.random(90, 110))
			-- 50/50 chance of bleeding when punching hard surfaces (walls)
			if not self:IsEntSoft(Ent) then
				if math.random(1, 2) == 1 then -- 50% chance
					-- Cause bleeding instead of just pain
					local bleedAmount = special_attack and math.Rand(12, 20) or math.Rand(5, 12)
					hg.organism.AddWoundManual(owner, bleedAmount, vector_origin, AngleRand(), owner:LookupBone("ValveBiped.Bip01_"..(rand and "R" or "L").."_Hand"), CurTime())
				else
					-- Regular pain damage
					local painAmount = special_attack and math.Rand(8, 15) or math.Rand(3, 8)
					hg.organism.AddWoundManual(owner, painAmount, vector_origin, AngleRand(), owner:LookupBone("ValveBiped.Bip01_"..(rand and "R" or "L").."_Hand"), CurTime())
				end
			end
		end

		-- Speed-based damage multiplier: faster movement = more damage
		local ownerVelocity = owner:GetVelocity():Length()
		local speedMultiplier = 1 + math.Clamp(ownerVelocity / 300, 0, 1.5) -- Max 2.5x damage at high speeds
		
		-- Increased damage: heavier punches pack more punch
		local DamageAmt = (math.random(6, 9) * (special_attack and Lerp(pow, 1.8, 4) or 1)) * (self.DamageMul or 1) * speedMultiplier
		if owner.PlayerClassName ~= "furry" then
			DamageAmt = DamageAmt * 0.9
		end
		local ent = Ent
		local vec = AimVec
		if string.find(ent:GetClass(),"prop_") and not ent:IsRagdoll() then
			ent:CallOnRemove("gibbreak",function()
				ent:PrecacheGibs()
				ent:GibBreakServer( vec * 100 )
			end)
			timer.Simple(1,function()
				if IsValid(ent) then ent:RemoveCallOnRemove("gibbreak") end
			end)
		end

		Mul = Mul * (owner.MeleeDamageMul or 1)

		-- punching into a raised guard: parry / strong / weak block (melee_combat)
		if hg.MeleeCombat and hg.MeleeCombat.BlockFromFront and Ent:IsPlayer() and not RagdollOwner(Ent) then
			Mul = Mul * hg.MeleeCombat.BlockFromFront(owner, self, Ent, HitPos)

			-- parried: the punch never landed
			if Mul <= 0 then
				owner:LagCompensation(false)
				return
			end
		end

		if owner.organism and owner.organism.superfighter then
			Mul = Mul * 5 * self.Penetration
			if Ent.organism then
				Ent.organism.immobilization = 10
			end
		end

		local Dam = DamageInfo()
		Dam:SetAttacker(owner)
		Dam:SetInflictor(self.Weapon)
		Dam:SetDamage(DamageAmt * Mul * 0.75)
		Dam:SetDamageForce(AimVec * Mul ^ 2)
		Dam:SetDamageType(DMG_CLUB)
		Dam:SetDamagePosition(HitPos)
		
		-- furry claws
		if owner.PlayerClassName == "furry" then
			Dam:SetDamageType(DMG_SLASH)
			Mul = Mul * 1.5
			-- furry slash sounds
			owner:EmitSound("furry/claw_miss"..math.random(1,4)..".wav", 65, math.random(95,105))
			if Ent:IsPlayer() and Ent.PlayerClassName == "furry" and (owner.nextLick or 0) < CurTime() then
				-- lick-heal fellow furry
				owner:EmitSound("furry/lick"..math.random(1,3)..".wav", 60)
				if owner.organism then
					owner.organism.avgpain = math.max(owner.organism.avgpain - 8, 0)
				end
				owner.nextLick = CurTime() + 4
			end
			-- override flesh-hit sound to use knife stab table
			if Ent:IsPlayer() or Ent:IsRagdoll() then
				local stabSounds = {
					"physics/body/body_medium_impact_hard1.wav",
					"physics/body/body_medium_impact_hard2.wav",
					"physics/body/body_medium_impact_hard3.wav",
					"physics/body/body_medium_impact_hard4.wav",
					"physics/body/body_medium_impact_hard5.wav",
					"physics/body/body_medium_impact_hard6.wav"
				}
				hg.HitSound(stabSounds[math.random(#stabSounds)], HitPos, 75, math.random(90,110), 1)
			end
		end
		
		Ent:TakeDamageInfo(Dam)

		-- melee impact feedback: blood, crunch sounds, stagger, knockdown
		if hg.MeleeImpactFeedback and IsValid(Ent) then
			hg.MeleeImpactFeedback(owner, Ent, HitPos, AimVec, Dam:GetDamage(), Dam:GetDamageType(), special_attack and 1.2 or 0.5)
		end

		-- furry claw decals
		if owner.PlayerClassName == "furry" and Ent:IsPlayer() then
			local decal = "FadingScorch"
			util.Decal(decal, HitPos + HitNormal * 5, HitPos - HitNormal * 5)
		end
		
		local Phys = Ent:IsPlayer() and Ent:GetPhysicsObject() or Ent:GetPhysicsObjectNum(physbone or 0)

		if Ent:IsPlayer() then
			if special_attack then
				-- the head snaps back
				Ent:ViewPunch(Angle(-14 - 20 * pow, math.Rand(-5, 5), math.Rand(-6, 6)))
				-- a full one takes them off their feet, if it caught them clean
				if pow > 0.85 and math.random() < 0.45 and Ent:Alive() and not IsValid(Ent.FakeRagdoll) and not RagdollOwner(Ent)
					and not (hg.NeckCutStanding and hg.NeckCutStanding(Ent)) then
					local push = AimVec * 190
					timer.Simple(0, function()
						if not IsValid(Ent) or not Ent:Alive() or IsValid(Ent.FakeRagdoll) then return end
						hg.Fake(Ent)
						local body = Ent.FakeRagdoll
						if not IsValid(body) then return end
						for i = 0, body:GetPhysicsObjectCount() - 1 do
							local phys = body:GetPhysicsObjectNum(i)
							if IsValid(phys) then phys:AddVelocity(push) end
						end
					end)
				end
			else
				Ent:ViewPunch(Angle(-5,0,0))
			end
		end

		if IsValid(Phys) then
			local superfighter = owner.organism and owner.organism.superfighter
			if Ent:IsPlayer() then Ent:SetVelocity(AimVec * SelfForce * 1.5 * (superfighter and 5 or 1)) end
			Phys:ApplyForceOffset(AimVec * 5000 * Mul, HitPos)
			owner:SetVelocity(AimVec * SelfForce * .8 * (superfighter and 2 or 1))
		end

		

		--add bleeding when punching glass -- plz dont
	end

	if SERVER then
		local staminaCost = 1
		local stamina = owner.organism and owner.organism.stamina
		if stamina then
			stamina.subadd = (stamina.subadd or 0) + staminaCost
		end
	end
	owner:LagCompensation(false)
end

function SWEP:ShoveAttack()
	local owner = self:GetOwner()
	if not IsValid(owner) then return end
	if CLIENT and not IsFirstTimePredicted() then return end
	
	self.shoveStart = CurTime()
	-- Play shove animation
	if owner.PlayerClassName == "furry" then
		-- Use furry-specific shove animation (right punch)
		local anims = self:GetFurryAnimSet()
		self:DoBFSAnimation(anims.attack, 0.9)
	else
		-- Use the v1 dedicated shove animation
		self:DoBFSAnimation("Shove", 0.9)
	end
	
	if CLIENT and self:IsLocal() then
		-- weight goes back, then into it
		ViewPunch(Angle(-1.2, 0, 0))
		timer.Simple(0.13, function()
			if IsValid(self) then ViewPunch(Angle(3.4, 0, 0)) end
		end)
	end

	self:SetIsShoving(true)
	timer.Simple(0.9, function()
		if IsValid(self) then
			self:SetIsShoving(false)
		end
	end)
	
	-- Set cooldown for shove attacks
	self:SetNextShove(CurTime() + 1.5)
	self:SetNextPrimaryFire(CurTime() + 0.8)
	self:SetNextSecondaryFire(CurTime() + 0.8)
	if CLIENT then return end
	
	if SERVER then
		-- Random nmrih shove sound
		sound.Play("weapons/nmrih/items/shove_0" .. math.random(1,5) .. ".wav", self:GetPos(), 70, math.random(80, 100))
	end
	
	-- the palms arrive a moment after the arms go back
	timer.Simple(0.17, function()
		if not IsValid(self) or not IsValid(owner) or not owner:Alive() or owner:GetActiveWeapon() ~= self then return end
		if IsValid(owner.FakeRagdoll) or (owner.organism and owner.organism.otrub) or not self:GetIsShoving() then return end
		if owner:OnGround() then
			local flat = owner:EyeAngles():Forward()
			flat.z = 0
			flat:Normalize()
			owner:SetVelocity(flat * 70)
		end
		self:ShoveHit(owner)
	end)
end

function SWEP:ShoveHit(owner)
	owner:LagCompensation(true)
	local Ent, HitPos, _, physbone = WhomILookinAt(owner, .6, 70) -- Increased cone (.4 to .6) and range (50 to 70)
	local AimVec = owner:GetAimVector()
	
	-- Calculate horizontal push vector to prevent vertical flinging
	local pushAng = owner:EyeAngles()
	pushAng.p = 0
	pushAng.r = 0
	local PushVec = pushAng:Forward()
	
	-- Calculate speed-based intensity multiplier (significantly reduced for balanced gameplay)
	local ownerVelocity = owner:GetVelocity():Length()
	local speedMultiplier = 1 + math.Clamp(ownerVelocity / 400, 0, 0.3) -- Up to 1.3x intensity when running fast
	
	if IsValid(Ent) or (Ent and Ent.IsWorld and Ent:IsWorld()) then
		-- Handle glass breaking with shoves
		if string.find(Ent:GetClass(),"break") and Ent:GetBrushSurfaces()[1] and string.find(Ent:GetBrushSurfaces()[1]:GetMaterial():GetName(),"glass") then
			Ent:EmitSound("physics/glass/glass_sheet_break" .. math.random(1,3) .. ".wav")
			Ent:Fire("Break")
			owner:LagCompensation(false)
			return
		end
		
		-- Speed-based force calculation (significantly reduced base force for balanced gameplay)
		local SelfForce = 140 * speedMultiplier -- Base force multiplied by speed
		local isPlayerTarget = Ent:IsPlayer()
		
		-- Check if pushing from behind for extra intensity
		local isBehindPush = false
		if isPlayerTarget then
			local targetForward = Ent:GetAngles():Forward()
			local pushDirection = (Ent:GetPos() - owner:GetPos()):GetNormalized()
			local dot = targetForward:Dot(pushDirection)
			isBehindPush = dot > 0.3 -- Behind if dot product > 0.3
		end
		
		if self:IsEntSoft(Ent) then
			hg.HitSound("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", HitPos, 70, math.random(85, 105))
		else
			hg.HitSound("physics/concrete/concrete_impact_hard" .. math.random(1,3) .. ".wav", HitPos, 70, math.random(90, 110))
		end
		
		-- Check if target is blocking and break their block
		if isPlayerTarget and IsValid(Ent:GetActiveWeapon()) and Ent:GetActiveWeapon().GetBlocking and Ent:GetActiveWeapon():GetBlocking() then
			-- Break the block
			if Ent:GetActiveWeapon().SetBlocking then
				Ent:GetActiveWeapon():SetBlocking(false)
			end
			if Ent:GetActiveWeapon().SetIsShoving then
				Ent:GetActiveWeapon():SetIsShoving(false)
			end
			-- Reset block counter when block is broken
			if Ent:GetActiveWeapon().SetBlockCounter then
				Ent:GetActiveWeapon():SetBlockCounter(0)
			end
			-- Extra force when breaking blocks
			SelfForce = SelfForce * 1
		end
		
		-- fractured: a push hurts things, never people. It takes them off their feet
		-- (into a stumble, hg_stumble.lua) and nothing else.
		local victim = isPlayerTarget and Ent or hg.RagdollOwner(Ent)
		if not (isPlayerTarget or Ent:IsRagdoll() or IsValid(victim)) then
			local Dam = DamageInfo()
			Dam:SetAttacker(owner)
			Dam:SetInflictor(self.Weapon)
			Dam:SetDamage(math.random(1, 3) * speedMultiplier)
			Dam:SetDamageForce(AimVec * SelfForce * 2)
			Dam:SetDamageType(DMG_CLUB)
			Dam:SetDamagePosition(HitPos)
			Ent:TakeDamageInfo(Dam)
		end

		local Phys = isPlayerTarget and Ent:GetPhysicsObject() or Ent:GetPhysicsObjectNum(physbone or 0)

		if isPlayerTarget then
			local attackerIsBart = owner.PlayerClassName == "bart" -- too small to knock anyone over
			local pushForce = SelfForce * (isBehindPush and 2.8 or 2.2)
			if hg.BrawlerMul then pushForce = pushForce * hg.BrawlerMul(owner, "push") end
			pushForce = math.Clamp(pushForce, 120, 650)
			if attackerIsBart then pushForce = math.min(pushForce, 220) end

			Ent:SetVelocity(PushVec * pushForce)

			local punch = isBehindPush and 16 or 10
			Ent:ViewPunch(Angle(isBehindPush and punch or -punch, math.Rand(-punch, punch) * 0.4, math.Rand(-4, 4)))

			if not attackerIsBart and Ent:Alive() and not IsValid(Ent.FakeRagdoll) and not Ent:IsBerserk() then
				if hg.NoteKnock then hg.NoteKnock(Ent, PushVec, isBehindPush and 60 or 40) end
				-- a moment later: the shove is seen before the legs go
				timer.Simple(0.06, function()
					if not IsValid(Ent) or not Ent:Alive() or IsValid(Ent.FakeRagdoll) then return end
					hg.LightStunPlayer(Ent, isBehindPush and 2.5 or 1.5)
				end)
			end
		end

		if not isPlayerTarget and IsValid(Phys) and Phys:IsMotionEnabled() then
			if self:IsEntSoft(Ent) then Phys:AddVelocity(PushVec * 90) end
			Phys:ApplyForceOffset(AimVec * 8000, HitPos) -- Much stronger than regular punches
		end
		owner:SetVelocity(AimVec * SelfForce * 0.3) -- Less recoil for attacker
	end
	
	-- Stamina cost for shoving
	if SERVER then
		local stamina = owner.organism and owner.organism.stamina
		if stamina then
			stamina.subadd = (stamina.subadd or 0) + 6 -- Higher stamina cost than regular punches
		end
	end
	
	owner:LagCompensation(false)
end

heldents = heldents or {}

function hg.RemoveCarryEnt2(ent)
	heldents[ent] = nil

	ent.rememberedang = nil
	ent.oldaddang = nil
	ent.addang = nil

	if IsValid(ent) then
		if ent:GetCustomCollisionCheck() then
			--ent:SetCustomCollisionCheck(false)
			--ent:CollisionRulesChanged()
		end
	end

	ent:RemoveCallOnRemove("removenasral")
end

-- Which part of a body the player is aiming at. A plain trace answers with
-- whatever it touches first (an arm lying across the chest, or for a standing
-- player the collision box, whose nearest bone is nearly always a hand or a
-- foot). Every part is a capsule here: the aim line's distance to its middle,
-- measured in that part's own radius, decides. Aim at the middle of the chest
-- and you get the chest even with an arm in front; aim along the arm and you
-- get the arm.
local GRAB_PARTS = {
	{ "Pelvis", "Spine2", 7.5, 0, 0.45 },
	{ "Spine2", "Neck1", 8, -0.3, 0.9 },
	{ "Head1", nil, 5.5 },
	{ "L_UpperArm", "L_Forearm", 3 }, { "R_UpperArm", "R_Forearm", 3 },
	{ "L_Forearm", "L_Hand", 2.6 }, { "R_Forearm", "R_Hand", 2.6 },
	{ "L_Hand", nil, 2.8 }, { "R_Hand", nil, 2.8 },
	{ "L_Thigh", "L_Calf", 4.5 }, { "R_Thigh", "R_Calf", 4.5 },
	{ "L_Calf", "L_Foot", 3.4 }, { "R_Calf", "R_Foot", 3.4 },
	{ "L_Foot", nil, 3.4 }, { "R_Foot", nil, 3.4 },
}

local function GrabBonePhys(rag, short)
	local b = rag:LookupBone("ValveBiped.Bip01_" .. short)
	if not b then return end
	local num = rag:TranslateBoneToPhysBone(b)
	if not num or num < 0 then return end
	local phys = rag:GetPhysicsObjectNum(num)
	if not IsValid(phys) then return end
	-- the bone this body part belongs to must be the one asked for: a model
	-- without that physics part answers with its parent's
	if rag:TranslatePhysBoneToBone(num) ~= b then return end
	return num, phys
end

-- returns physbone, world position (nil when nothing is near the aim line)
function hg.PickGrabPart(ply, rag, hitBone, hitPos, reach)
	if not IsValid(ply) or not IsValid(rag) or not rag:IsRagdoll() then return end
	local eye, dir = select(1, hg.eye(ply)), ply:GetAimVector()
	reach = reach or 90
	-- nothing behind a wall
	local maxDepth = hitPos and (eye:Distance(hitPos) + 14) or reach

	local best, bestScore, bestPos
	for _, part in ipairs(GRAB_PARTS) do
		local num, phys = GrabBonePhys(rag, part[1])
		if not num then continue end
		local a = phys:GetPos()
		local b
		if part[2] then
			local id = rag:LookupBone("ValveBiped.Bip01_" .. part[2])
			local m = id and rag:GetBoneMatrix(id)
			b = m and m:GetTranslation()
		end
		if not b or b:DistToSqr(a) > 60 * 60 then
			-- head, hands, feet: a short piece along the bone
			b = a + phys:GetAngles():Forward() * 4
		end
		if part[4] then
			local ab = b - a
			a, b = a + ab * part[4], a + ab * part[5]
		end

		for i = 0, 6 do
			local p = LerpVector(i / 6, a, b)
			local depth = (p - eye):Dot(dir)
			if depth > 0 and depth < maxDepth then
				local on = eye + dir * depth
				local score = on:Distance(p) / part[3]
				if num == hitBone then score = score - 0.12 end
				if not bestScore or score < bestScore then
					best, bestScore = num, score
					-- hold it by its surface, on the side facing you
					bestPos = p + (on - p) - dir * (part[3] * 0.6)
				end
			end
		end
	end

	if not best or bestScore > 1.5 then return end
	if best == hitBone and hitPos then bestPos = hitPos end
	return best, bestPos
end

-- Grabbing a standing player: they become a ragdoll a tick later, and the
-- trace that hit the player says nothing about that ragdoll's parts.
function hg.ResolveGrabBone(ply, rag, hitPos)
	if not IsValid(rag) then return 0, hitPos end
	local num, pos = hg.PickGrabPart(ply, rag)
	if num then return num, pos end

	-- aimed beside the body: hold it by the chest, never by a random limb
	num = GrabBonePhys(rag, "Spine2") or GrabBonePhys(rag, "Pelvis") or 0
	local phys = rag:GetPhysicsObjectNum(num)
	return num, IsValid(phys) and phys:LocalToWorld(phys:GetMassCenter()) or hitPos
end
function hg.SetCarryEnt2(ply, ent, bone, mass, carrypos, targetpos, targetang, dist)
	if not IsValid(ent) then
		local ent2 = ply:GetNetVar("carryent2")

		if IsValid(ent2) then
			hg.RemoveCarryEnt2(ent2)
		end
		
		ply:SetNetVar("carryent2",nil)
		ply:SetNetVar("carrybone2",nil)
		ply:SetNetVar("carrymass2",nil)
		ply:SetNetVar("carrypos2",nil)
	else
		local physnum = ent:TranslateBoneToPhysBone(bone)
		local phys = bone ~= -1 and ent:GetPhysicsObjectNum(physnum) or ent:GetPhysicsObject()
		
		ent:CallOnRemove("removenasral",function()
			ply:SetNetVar("carryent2",nil)
			ply:SetNetVar("carrybone2",nil)
			ply:SetNetVar("carrymass2",nil)
			ply:SetNetVar("carrypos2",nil)
		end)
		
		ent.rememberedang = nil
		ent.oldaddang = nil
		ent.addang = nil

		if SERVER and hg.StopGetupOnGrab then hg.StopGetupOnGrab(ent, physnum, ply) end
		ply:SetNetVar("carryent2", ent)
		ply:SetNetVar("carrybone2", physnum)
		ply:SetNetVar("carrymass2", mass)
		ply:SetNetVar("carrypos2", carrypos)
		
		if not ent:GetCustomCollisionCheck() then
			ent:SetCustomCollisionCheck(true)
			ent:CollisionRulesChanged()
		end

		local dist = dist or phys:GetPos():Distance(ply:EyePos())
		
		local targetpos, _ = WorldToLocal(targetpos or (ply:GetAimVector() * dist + ply:EyeAngles():Up() * 10 + ply:GetShootPos()), angle_zero, ply:EyePos(), ply:EyeAngles())

		local ang = ply:EyeAngles()
		ang[3] = 0
		local _, targetang = WorldToLocal(vector_origin, targetang or phys:GetAngles(), vector_origin, ang)

		heldents[ent:EntIndex()] = {ent, ply, dist, targetpos, bone ~= -1 and physnum or 0, carrypos, targetang}
	end
end

function SWEP:Reload()
	if not IsFirstTimePredicted() then return end
	self:SetFists(false)
	self:SetBlocking(false)
	self:SetIsShoving(false)
	self:SetBlockCounter(0)

	local ent = self:GetCarrying()
	
	if SERVER then
		local target,_ = WorldToLocal(self:GetOwner():GetAimVector() * (self.CarryDist or 50) + self:GetOwner():GetShootPos(),angle_zero,self:GetOwner():EyePos(),self:GetOwner():EyeAngles())

		if IsValid(ent) then
			local owner = self:GetOwner()
			local bon = self.CarryEnt:TranslatePhysBoneToBone(self.CarryBone)
			local bone = self.CarryEnt:GetBoneName(bon)
			local phys = self.CarryEnt:GetPhysicsObjectNum(self.CarryBone)

			if ((bone ~= "ValveBiped.Bip01_L_Hand") and (bone  ~= "ValveBiped.Bip01_R_Hand") and (bone ~= "ValveBiped.Bip01_Head1")) then
				if not heldents[ent:EntIndex()] then
					hg.SetCarryEnt2(owner, ent, bon, phys:GetMass(), self.CarryPos, owner:GetAimVector() * (self.CarryDist or 50) + owner:GetShootPos())
				else
					--hg.SetCarryEnt2(owner)
				end
			end

			--self:SetCarrying()
		end
	end
end

if SERVER then
	local angZero = Angle(0, 0, 0)
	hook.Add("Think", "held-entities", function()
		heldents = heldents or {}
		for i, tbl in pairs(heldents) do
			if not tbl or not IsValid(tbl[1]) then
				if IsValid(tbl[2]) then
					hg.SetCarryEnt2(tbl[2])
				end
				heldents[i] = nil
				continue
			end

			local ent, ply, dist, target, bone, pos, lang = tbl[1], tbl[2], tbl[3], tbl[4], tbl[5], tbl[6], tbl[7]
			local phys = ent:GetPhysicsObjectNum(bone)
			
			if not IsValid(phys) or not IsValid(ply) or not IsValid(ent) or not ply:Alive() or (ply:GetGroundEntity() == ent) or (ply:GetEntityInUse() == ent) or IsValid(ply.FakeRagdoll) or ply:KeyPressed(IN_RELOAD) then
				hg.SetCarryEnt2(ply)
				heldents[i] = nil
				continue
			end
			
			if ply:GetActiveWeapon().GetCarrying and ply:GetActiveWeapon():GetCarrying() == ent then continue end

			local useRotate = ply:KeyDown(IN_USE) and not ply:KeyDown(IN_WALK)

			if useRotate then
				if not ent.rememberedang or not ent.oldaddang then
					ent.oldaddang = ent.addang or Angle(0,0,0)
					ent.rememberedang = ply:EyeAngles()
				end

				local _,ang = WorldToLocal(vector_origin, ply:EyeAngles(), vector_origin, ent.rememberedang)
				ent.addang = ang + ent.oldaddang
				ent.addang[1] = math.Clamp(ent.addang[1],-80,80)
				ent.addang[2] = math.Clamp(ent.addang[2],-80,80)
				ent.addang[3] = math.Clamp(ent.addang[3],-80,80)
				ent.rememberedang[1] = math.Clamp(ent.rememberedang[1],ply:EyeAngles()[1] - 40,ply:EyeAngles()[1] + 40)
				ent.rememberedang[2] = math.Clamp(ent.rememberedang[2],ply:EyeAngles()[2] - 40,ply:EyeAngles()[2] + 40)
				ent.rememberedang[3] = math.Clamp(ent.rememberedang[3],ply:EyeAngles()[3] - 40,ply:EyeAngles()[3] + 40)
			else
				ent.oldaddang = ent.addang or Angle(0,0,0)
				ent.rememberedang = ply:EyeAngles()
			end

			local TargetPos = phys:GetPos()
			
			if ent:IsRagdoll() then
				TargetPos = LocalToWorld(pos, angle_zero, phys:GetPos(), phys:GetAngles())
			else
				TargetPos = ent:LocalToWorld(pos)
			end

			local target,_ = LocalToWorld(target,angle_zero,ply:EyePos(),(ent.rememberedang or ply:EyeAngles()) - (not useRotate and ent.addang or ent.oldaddang or angle_zero))
			local vec = target - TargetPos
			local len, mul = vec:Length(), phys:GetMass()
			
			vec:Normalize()
	
			if (ply.organism and ply.organism.superfighter) then
				mul = mul * 5
			end
			
			local avec = vec * len * 3 - phys:GetVelocity()
			
			local Force = avec * mul
			local ForceMagnitude = math.min(Force:Length(), 2000)
			
			phys:Wake()

			if len > 12000 then
				hg.SetCarryEnt2(ply)
				heldents[i] = nil
			end

			Force = Force:GetNormalized() * ForceMagnitude
			
			--ply:SetLocalVelocity(ply:GetVelocity() - (avec - velo / 2))

			local ang = (ent.rememberedang or ply:EyeAngles()) - (ent.oldaddang or angle_zero)
			ang[3] = 0
			local _,huy = WorldToLocal(vector_origin,phys:GetAngles(),vector_origin,ang)
			local _,needed_ang = WorldToLocal(vector_origin,lang,vector_origin,huy)
			
			local vec = Vector(0,0,0)
			vec[3] = needed_ang[2]
			vec[1] = needed_ang[3]
			vec[2] = needed_ang[1]
			
			if tbl[6] then
				phys:ApplyForceOffset(Force, TargetPos)
			else
				phys:ApplyForceCenter(Force)
			end

			phys:ApplyForceCenter(Vector(0, 0, mul))
			local m2 = 1 / phys:GetMass() * math.min(phys:GetMass(), 5)
			phys:AddAngleVelocity(-phys:GetAngleVelocity() * m2 + vec / 1 * (ent:IsRagdoll() and 1 or 1) * m2)
		end
	end)
	

end

if SERVER then
	hook.Add( "StartCommand", "tuda-suda-hahaha", function( ply, cmd )
		local whl = cmd:GetMouseWheel()
		if ( whl != 0 ) then
			if IsValid(ply:GetNetVar("carryent2")) then
				local ent = ply:GetNetVar("carryent2")
				local target = heldents[ent:EntIndex()][4]
				local targetLen = target:LengthSqr()
				
				if (targetLen > 40*40 and whl > 0) or (targetLen < 10 * 10 and whl < 0) then return end
				heldents[ent:EntIndex()][4] = target + target:Angle():Forward() * whl
			end
		end
	end )
end

function SWEP:DoBFSAnimation(anim,time)
	if CLIENT then
		local asked = anim
		local wm = self:GetWM()
		local map = {
			Draw = "fists_draw",
			Holster = "fists_holster",
			Idle = "fists_idle_01",
			fists_draw = "Idle",
			fists_holster = "Idle",
			fists_idle_01 = "Idle",
			fists_idle_02 = "Idle",
			fists_right = "Attack_Quick",
			fists_left = "Attack_Quick2",
			fists_uppercut = "Attack_Charge_End",
			Attack_Quick = "fists_right",
			Attack_Quick2 = "fists_left",
			Attack_Charge_Begin = "fists_right",
			Attack_Charge_End = "fists_uppercut",
			Shove = "fists_right", -- only used if the shove model is missing
		}

		local seq
		if IsValid(wm) then
			-- put the right model on before looking the sequence up (the shove lives on its own model)
			local owner = self:GetOwner()
			if self.GetAnimModelFor and not (IsValid(owner) and owner.PlayerClassName == "furry") then
				local want = self:GetAnimModelFor(anim)
				if wm:GetModel() ~= want then wm:SetModel(want) end
			end

			seq = wm:LookupSequence(anim)
			if not seq or seq < 0 then
				local alt = map[anim]
				seq = alt and wm:LookupSequence(alt)
				if seq and seq >= 0 then
					anim = alt
				else
					seq = wm:LookupSequence("fists_idle_01")
					if seq and seq >= 0 then
						anim = "fists_idle_01"
						time = 0
					else
						-- v1 tfa model uses `Idle` rather than `fists_idle_01`.
						seq = wm:LookupSequence("Idle")
						if seq and seq >= 0 then
							anim = "Idle"
							time = 0
						else
							seq = nil
						end
					end
				end
			end
			if seq and seq >= 0 then wm:SetSequence(seq) end
		else
			anim = map[anim] or anim
		end

		-- DrawWorldModel re-applies this every frame; SetModel can reset the
		-- sequence and the model must never sit on an invalid (-1) sequence.
		self.animseq = anim
		self.animdur = time or 1
		self.animtime = CurTime() + (time or 1)
		self.animserial = (self.animserial or 0) + 1
		if asked == "Attack_Quick" or asked == "Attack_Quick2" then
			self.jabAt, self.jabRight = CurTime(), asked == "Attack_Quick"
			-- jab, cross, hook, overhand: the odd ones are the left hand
			local n = CurTime() - (self.jabLast or -10) > 1.5 and 0 or (self.jabKind or 0) % 4
			n = n + 1
			if (n % 2 == 0) ~= self.jabRight then n = n % 4 + 1 end
			self.jabKind, self.jabLast = n, CurTime()
		end
		if asked == "Attack_Charge_End" then
			-- goes on from where the wind-up held it
			self.animtime = self.animtime - (time or 1) * 0.07
			self.upFrom, self.upAt = self.upW or 0, CurTime()
			self.upDone = self.GetUpperStart and self:GetUpperStart() or nil
		elseif asked == "Shove" then
			self.pushAt = CurTime()
		end
	end
	if SERVER then
		-- the owner can be gone by the time a delayed Deploy/PlayAnim fires;
		-- bailing here also leaves no dangling net.Start (which made the next
		-- net message warn "already started!")
		local owner = self:GetOwner()
		if not IsValid(owner) then return end
		net.Start("play_anim")
		net.WriteEntity(self)
		net.WriteString(anim)
		net.WriteFloat(time)
		net.SendPVS(owner:GetPos())
	end
end

-- PlayAnim method for compatibility with furry animations
function SWEP:PlayAnim(anim, time, cycling, callback, reverse, sendtoclient)
	-- Use DoBFSAnimation for actual animation playback
	self:DoBFSAnimation(anim, time or 1)
	
	-- Handle callback if provided
	if callback then
		timer.Simple(time or 1, function()
			if IsValid(self) then
				callback(self)
			end
		end)
	end
end

if CLIENT then
	net.Receive("play_anim",function()
		local self = net.ReadEntity()
		local anim = net.ReadString()
		if not IsValid(self) then return end
		if self.IsLocal and not self:IsLocal() then
			if not self.DoBFSAnimation then return end
		self:DoBFSAnimation(anim,net.ReadFloat())
		local owner = self:GetOwner()
		if anim == "Shove" and owner.AnimRestartGesture then
			owner:AnimRestartGesture(GESTURE_SLOT_ATTACK_AND_RELOAD, ACT_GMOD_GESTURE_MELEE_SHOVE_2HAND, true)
		elseif anim == "Attack_Quick2" or anim == "Attack_Quick" or anim == "Attack_Charge_Begin" or anim == "Attack_Charge_End" or anim == "Shove" or (owner.PlayerClassName == "furry" and (anim:find("attack"))) then
			local isRight = (anim == "Attack_Quick" or anim == "Attack_Charge_Begin" or anim == "Attack_Charge_End" or anim == "Shove" or (owner.PlayerClassName == "furry" and anim == "anims.attack"))
			owner:AddVCDSequenceToGestureSlot(GESTURE_SLOT_ATTACK_AND_RELOAD,owner:LookupSequence(isRight and "range_fists_r" or "range_fists_l"),0,true)
		end
		end
	end)
else
	util.AddNetworkString("play_anim")
end

function SWEP:UpdateNextIdle()
	self:SetNextIdle(CurTime() + 0.5)
end

function SWEP:IsEntSoft(ent)
	return ent:IsNPC() or ent:IsPlayer() or hg.RagdollOwner(ent) or ent:IsRagdoll()
end

hook.Add("ShouldCollide","CustomCollisions",function(ent1,ent2)
	if ent2:IsPlayer() and ent1:IsRagdoll() then
		if (IsValid(ent2:GetNetVar("carryent")) and ent2:GetNetVar("carryent") == ent1) or (IsValid(ent2:GetNetVar("carryent2")) and ent2:GetNetVar("carryent2") == ent1) then
			return false
		end
    end
end)

-- Progressive stamina system for blocking
function SWEP:HandleBlockStamina(attacker, damage)
	if not SERVER then return end
	local owner = self:GetOwner()
	if not IsValid(owner) or not owner.organism then return end
	
	local currentTime = CurTime()
	local lastBlockTime = self:GetLastBlockTime()
	local blockCounter = self:GetBlockCounter()
	
	-- Reset counter if more than 3 seconds since last block
	if currentTime - lastBlockTime > 3 then
		blockCounter = 0
	end
	
	-- Increment block counter
	blockCounter = blockCounter + 1
	self:SetBlockCounter(blockCounter)
	self:SetLastBlockTime(currentTime)
	
	-- Calculate progressive stamina cost
	local baseStaminaCost = self.ParryStaminaCost or 6
	local progressiveMultiplier = 1 + (blockCounter - 1) * 0.4  -- 40% increase per consecutive block
	local finalStaminaCost = baseStaminaCost * progressiveMultiplier
	
	-- Apply stamina cost
	local stamina = owner.organism and owner.organism.stamina
	if stamina then
		stamina.subadd = (stamina.subadd or 0) + finalStaminaCost
	end
	
	-- Optional: Add feedback for high block counts
	if blockCounter >= 3 and IsValid(owner) and owner:Alive()
		and not (owner.organism and (owner.organism.otrub or owner.organism.incapacitated)) then
		-- Heavy breathing effect or screen shake could be added here
		owner:EmitSound("player/pl_pain" .. math.random(5,7) .. ".wav", 50, math.random(90, 110))
	end
end

function SWEP:Animation()
	local owner = self:GetOwner()

	if IsValid(owner.FakeRagdoll) then return end

	if owner:GetNetVar("handcuffed",false) then
	end

	if SERVER then
		if not self:GetBlocking() and self:GetFists() then
		end
	end

	if CLIENT and LocalPlayer() != self:GetOwner() then return end
	if SERVER then return end
	if CLIENT and GetViewEntity() != LocalPlayer() then return end
end

function SWEP:Holster( wep )
	if not IsFirstTimePredicted() then return true end
	local owner = self:GetOwner()

	if SERVER and self.GetIsChoking and self:GetIsChoking() then
		self:StopChoke()
	end

	if owner:GetNetVar("handcuffed",false) then return false end
	return true
end

-- Advanced Directional Hitbox Blocking System Functions for Hands
function SWEP:CalculateBlockingHitbox(player)
    if not IsValid(player) then return nil end
    
    local eyePos = player:EyePos()
    local eyeAngles = player:EyeAngles()
    local forward = eyeAngles:Forward()
    local right = eyeAngles:Right()
    local up = eyeAngles:Up()
    
    -- Calculate hitbox center position with weapon-specific offset
    local hitboxCenter = eyePos + forward * self.BlockHitboxOffset.x + right * self.BlockHitboxOffset.y + up * self.BlockHitboxOffset.z
    
    -- Account for blocking stance - adjust position based on weapon blocking position
    if self:GetBlocking() and self.lerpedBlockPos then
        local blockProgress = math.Clamp(1 - (self.lerpedBlockPos:Length() / ((self.BlockHoldPos or Vector()) - self.HoldPos):Length()), 0, 1)
        local stanceOffset = forward * (5 * blockProgress) + up * (-3 * blockProgress)
        hitboxCenter = hitboxCenter + stanceOffset
    end
    
    return {
        center = hitboxCenter,
        forward = forward,
        right = right,
        up = up,
        angles = eyeAngles
    }
end

function SWEP:IsAttackWithinBlockingHitbox(attackerPos, targetPlayer, weapon)
    if not IsValid(targetPlayer) or not IsValid(weapon) then return false end
    
    local hitbox = weapon:CalculateBlockingHitbox(targetPlayer)
    if not hitbox then return false end
    
    local attackVector = attackerPos - hitbox.center
    local attackDistance = attackVector:Length()
    
    -- Check distance bounds
    if attackDistance < weapon.BlockMinDistance or attackDistance > weapon.BlockMaxDistance then
        return false, "distance_out_of_range", attackDistance
    end
    
    attackVector:Normalize()
    
    -- Calculate horizontal angle (yaw) from forward direction
    local attackDirection2D = Vector(attackVector.x, attackVector.y, 0):GetNormalized()
    local forward2D = Vector(hitbox.forward.x, hitbox.forward.y, 0):GetNormalized()
    local horizontalDot = forward2D:Dot(attackDirection2D)
    local horizontalAngle = math.deg(math.acos(math.Clamp(horizontalDot, -1, 1)))
    
    -- Check if attack is within horizontal blocking arc
    local maxHorizontalAngle = weapon.BlockArcAngle / 2
    if horizontalAngle > maxHorizontalAngle then
        return false, "outside_horizontal_arc", horizontalAngle
    end
    
    -- Calculate vertical angle from eye level
    local verticalAngle = math.deg(math.asin(math.Clamp(attackVector.z, -1, 1)))
    local absVerticalAngle = math.abs(verticalAngle)
    
    -- Check if attack is within vertical blocking range
    if absVerticalAngle > weapon.BlockVerticalRange then
        return false, "outside_vertical_range", absVerticalAngle
    end
    
    -- Simplified precision check using multiple sample points (more forgiving)
    local precisionSamples = weapon.BlockPrecisionSamples or 8
    local validSamples = 0
    
    for i = 1, precisionSamples do
        local angle = (i - 1) * (360 / precisionSamples)
        local sampleOffset = Vector(
            math.cos(math.rad(angle)) * weapon.BlockHitboxWidth * 0.3,
            math.sin(math.rad(angle)) * weapon.BlockHitboxHeight * 0.3,
            math.sin(math.rad(angle * 2)) * weapon.BlockHitboxHeight * 0.2
        )
        
        local samplePos = hitbox.center + hitbox.right * sampleOffset.x + hitbox.up * sampleOffset.y + hitbox.forward * sampleOffset.z
        local sampleVector = (attackerPos - samplePos):GetNormalized()
        local sampleDot = hitbox.forward:Dot(sampleVector)
        
        if sampleDot > -0.1 then -- Much more forgiving sample point validation (was 0.2)
            validSamples = validSamples + 1
        end
    end
    
    local precisionRatio = validSamples / precisionSamples
    
    -- Require only 20% of sample points to be valid for blocking (was 40% - much more forgiving)
    if precisionRatio < 0.2 then
        return false, "insufficient_precision_coverage", precisionRatio
    end
    
    -- Calculate blocking effectiveness based on angle and distance (more forgiving)
    local horizontalEffectiveness = math.max(0.3, 1 - (horizontalAngle / maxHorizontalAngle)) -- Minimum 30% effectiveness
    local verticalEffectiveness = math.max(0.3, 1 - (absVerticalAngle / weapon.BlockVerticalRange)) -- Minimum 30% effectiveness
    local distanceEffectiveness = math.max(0.4, 1 - math.abs(attackDistance - weapon.BlockMinDistance) / (weapon.BlockMaxDistance - weapon.BlockMinDistance))
    local precisionEffectiveness = math.max(0.3, precisionRatio)
    
    local overallEffectiveness = (horizontalEffectiveness + verticalEffectiveness + distanceEffectiveness + precisionEffectiveness) / 4
    
    return true, "success", {
        horizontalAngle = horizontalAngle,
        verticalAngle = absVerticalAngle,
        distance = attackDistance,
        effectiveness = overallEffectiveness,
        precisionRatio = precisionRatio
    }
end

function SWEP:GetBlockingDebugInfo(attackerPos, targetPlayer)
    if not IsValid(targetPlayer) then return "Invalid target player" end
    
    local hitbox = self:CalculateBlockingHitbox(targetPlayer)
    if not hitbox then return "Failed to calculate hitbox" end
    
    local success, reason, data = self:IsAttackWithinBlockingHitbox(attackerPos, targetPlayer, self)
    
    local debugInfo = string.format(
        "Hitbox Center: %s | Attack Distance: %.1f | Reason: %s",
        tostring(hitbox.center),
        (attackerPos - hitbox.center):Length(),
        reason
    )
    
    if type(data) == "table" then
        debugInfo = debugInfo .. string.format(
            " | H-Angle: %.1f° | V-Angle: %.1f° | Effectiveness: %.2f | Precision: %.2f",
            data.horizontalAngle or 0,
            data.verticalAngle or 0,
            data.effectiveness or 0,
            data.precisionRatio or 0
        )
    elseif type(data) == "number" then
        debugInfo = debugInfo .. string.format(" | Value: %.2f", data)
    end
    
    return debugInfo
end

-- Hook for progressive stamina loss during blocking
if SERVER then
    -- removed progressive block stamina hook: it double-charged stamina on hit
	-- Ragdoll impact damage system
	hook.Add("PhysicsCollide", "RagdollImpactDamage", function(data, phys)
		local ent = data.HitEntity
		
		-- Check if this is a thrown ragdoll
		if not IsValid(ent) or ent:GetClass() ~= "prop_ragdoll" or not ent.IsThrownRagdoll then return end
		
		-- Check if enough time has passed since throwing (prevent immediate damage)
		if not ent.ThrownTime or CurTime() - ent.ThrownTime < 0.2 then return end
		
		-- Get the ragdoll owner
		local ragdollOwner = RagdollOwner(ent)
		if not ragdollOwner or not ragdollOwner:IsValid() or not ragdollOwner:IsPlayer() then return end
		
		-- Check cooldown to prevent spam damage
		local ragdollID = ent:EntIndex()
		if RagdollImpactCooldowns[ragdollID] and CurTime() - RagdollImpactCooldowns[ragdollID] < 1.0 then return end
		
		-- Check what we hit
		local hitEnt = data.HitObject:GetEntity()
		local isValidTarget = false
		
		-- Check if we hit a prop or world geometry
		if IsValid(hitEnt) then
			local hitClass = hitEnt:GetClass()
			if hitClass == "prop_physics" or hitClass == "prop_physics_multiplayer" or hitClass == "worldspawn" then
				isValidTarget = true
			end
		else
			-- Hit world geometry
			isValidTarget = true
		end
		
		if not isValidTarget then return end
		
		-- Calculate damage based on impact speed
		local speed = data.OurOldVelocity:Length()
		if speed < 100 then return end -- Minimum speed threshold
		
		local damage = math.min(speed * 0.08, 45) -- Max 45 damage, scales with speed
		
		-- Apply damage to the ragdoll owner
		if ragdollOwner.organism then
			local dmginfo = DamageInfo()
			dmginfo:SetDamageType(DMG_CLUB)
			dmginfo:SetDamage(damage)
			dmginfo:SetInflictor(ent)
			dmginfo:SetAttacker(ent) -- The ragdoll itself is the attacker
			
			-- Apply damage to random body part (simulating impact trauma)
			local bodyParts = {"head", "chest", "stomach", "larm", "rarm", "lleg", "rleg"}
			local randomPart = bodyParts[math.random(#bodyParts)]
			
			if hg.organism.input_list[randomPart] then
				hg.organism.input_list[randomPart](ragdollOwner.organism, 1, damage, dmginfo)
			end
			
			-- Play impact sound based on damage
			local soundFiles = {
				"physics/body/body_medium_impact_hard1.wav",
				"physics/body/body_medium_impact_hard2.wav",
				"physics/body/body_medium_impact_hard3.wav",
				"physics/body/body_medium_impact_hard4.wav",
				"physics/body/body_medium_impact_hard5.wav",
				"physics/body/body_medium_impact_hard6.wav"
			}
			local randomSound = soundFiles[math.random(1, #soundFiles)]
			local volume = math.Clamp(damage / 45, 0.3, 1.0) -- Scale volume based on damage
			sound.Play(randomSound, ent:GetPos(), 75, math.random(90, 110), volume)
			
			-- Set cooldown
			RagdollImpactCooldowns[ragdollID] = CurTime()
			
			-- Clear the thrown flag to prevent further damage from this throw
			ent.IsThrownRagdoll = false
			
			-- Optional: Print damage for debugging (remove in production)
			-- print(string.format("Ragdoll impact: %s took %.1f damage from hitting at %.1f speed", ragdollOwner:Name(), damage, speed))
		end
	end)
end
