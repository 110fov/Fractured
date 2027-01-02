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
SWEP.Instructions = "LMB / Reload - raise / lower fists\n\nIn the raised state: LMB - strike, hold LMB - load a right hook, LMB + RMB - uppercut, RMB - block, E + LMB - push (hold it for a harder one)\nOn the floor: middle mouse button - push, hold CTRL - kick\n\nIn the lowered state: RMB - raise the object, R - check the pulse, hold the middle mouse button on the chest of somebody on the ground - CPR\n\nWhen holding the object: Reload - fix the object in air, LMB - throw it (people too), E - spin the object in the air."
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.HoldType = "normal"
SWEP.ViewModel = ""
-- v1 fists model, copied into this addon. It carries the full v1 animation
-- set: fists_draw/left/right/uppercut/holster/idle and the dedicated Shove
-- sequence used by the two-handed push. The arm IK reads this model's bones
-- every frame, so the visible animation and the TPIK target always agree.
SWEP.WorldModel = "models/weapons/tfa_nmrih/v_me_fists.mdl"
-- The fingers of a closed fist come from the stock arms model, whose fists_* sequences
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

	-- the first punch of a map used to wait for its sounds to come off the disk
	if not hg.fistSoundsReady then
		hg.fistSoundsReady = true
		for i = 1, 5 do util.PrecacheSound("weapons/nmrih/items/shove_0" .. i .. ".wav") end
		for i = 1, 6 do
			util.PrecacheSound("physics/flesh/flesh_impact_hard" .. i .. ".wav")
			util.PrecacheSound("physics/body/body_medium_impact_hard" .. i .. ".wav")
		end
		for i = 1, 8 do util.PrecacheSound("weapons/melee/blunt_light" .. i .. ".wav") end
	end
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

	-- which model plays a given animation (furry claws are handled separately).
	-- Asking the disk for a file is slow, so once per model is enough
	local there = {}
	local function Exists(mdl)
		if there[mdl] == nil then there[mdl] = file.Exists(mdl, "GAME") end
		return there[mdl]
	end
	local FURRY_MODEL = "models/weapons/salat/anims/furry_fists.mdl"
	function SWEP:GetAnimModelFor(anim)
		if anim == "Shove" and Exists(self.ShoveAnimModel) then
			return self.ShoveAnimModel
		end
		if Exists(self.FistsAnimModel) then
			return self.FistsAnimModel
		end
		return Exists(self.WorldModel) and self.WorldModel or "models/weapons/c_arms.mdl"
	end

	-- claws have their own model and animations; everyone else is posed by
	-- homigrad/cl_fist_pose.lua
	function SWEP:HasClaws()
		local owner = self:GetOwner()
		return IsValid(owner) and owner.PlayerClassName == "furry"
	end

	-- what is being drawn back: 0 right hook, 1 uppercut, 2 push
	function SWEP:WindKind()
		if self:IsLocal() and not game.SinglePlayer() then return self.hgFistKind or 0 end
		return self.GetFistKind and self:GetFistKind() or 0
	end

	-- 0..1: how far it is drawn back (the owner knows it first)
	function SWEP:PowerWind()
		local start = self.hgFistWound
		if not self:IsLocal() or game.SinglePlayer() then
			start = self.GetUpperStart and self:GetUpperStart() or 0
			if start == 0 or start == self.upDone then start = nil end
		end
		if not start then return 0 end
		return math.ease.OutCubic(math.Clamp((CurTime() - start) / 0.5, 0, 1))
	end

	function SWEP:DrawWorldModel()
		local owner = self:GetOwner()
		if not IsValid(owner) then return end
		if not self:HasClaws() then return end

		if not IsValid(self.worldModel) then
			self.worldModel = ClientsideModel(Exists(FURRY_MODEL) and FURRY_MODEL or self:GetAnimModelFor("Idle"))
			if not IsValid(self.worldModel) then return end
			self.worldModel:SetNoDraw(true)
			-- match the owner's skin tint (same pattern as the gloves system)
			self.worldModel.GetPlayerColor = function()
				return IsValid(owner) and owner:GetPlayerColor() or Vector(1, 1, 1)
			end
		end

		if not self:GetFists() then return end

		local WorldModel = self.worldModel

		-- Only call SetModel when the model really changes: SetModel resets the
		-- sequence, so doing it every frame left the claws in their bind pose
		local active = self.animtime and self.animtime > CurTime()
		local wantModel = Exists(FURRY_MODEL) and FURRY_MODEL or self:GetAnimModelFor(active and self.animseq or "Idle")
		if WorldModel:GetModel() ~= wantModel then
			WorldModel:SetModel(wantModel)
		end
		WorldModel:SetModelScale(1.2, 0)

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
		if active and dur > 0 then
			WorldModel:SetCycle(math.Clamp(1 - (self.animtime - clock) / dur, 0, 1))
		else
			WorldModel:SetCycle(1)
		end

		self.poseState = active and (self.animserial or 0) or "idle"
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
function SWEP:Camera(eyePos, eyeAng, view, vellen)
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

	-- a head that looks down comes forward too; without it you look into your own collar
	if not IsValid(owner.FakeRagdoll) and not owner:InVehicle() then
		local down = math.Clamp((math.NormalizeAngle(eyeAng.p) - 18) / 46, 0, 1)
		eyePos = eyePos + Angle(0, eyeAng.y, 0):Forward() * (8 * down * down * (3 - 2 * down))
	end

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

-- (claws only) where the hands go to block, eye space: x forward, y left, z up
local vecBlockingR = Vector(-2.5, 3, 2)
local vecBlockingL = Vector(-2.5, -3, 4)

-- how much higher claws are held when they are not swinging
local clawIdle = Vector(0, 0, 2)

if CLIENT then
	-- Claws are drawn from their own model. A change of its animation used to jump:
	-- it now fades from the pose that was on screen, kept relative to that model.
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

end

-- puts one hand of the claws model onto the player
function SWEP:ClawHand(ply, wm, bones, mid, shift)
	for _, bone in ipairs(bones) do
		local from, to = wm:LookupBone(bone), ply:LookupBone(bone)
		local wmat, pmat = from and wm:GetBoneMatrix(from), to and ply:GetBoneMatrix(to)
		if not wmat or not pmat then continue end
		local pos, ang = wmat:GetTranslation(), wmat:GetAngles()
		for i = 1, 3 do pos[i] = clamp(pos[i], mid[i] - 38, mid[i] + 38) end -- never stretch the arms
		pos, ang = self:PoseFade(bone, pos, ang)
		pmat:SetTranslation(pos + shift)
		pmat:SetAngles(ang)
		ply:SetBoneMatrix(to, pmat)
	end
end

function SWEP:SetHandPos(noset)
	local ply = self:GetOwner()
	
	if not IsValid(ply) then return end
	local claws = self:HasClaws()
	if claws and not IsValid(self.worldModel) then return end
	if not ply.shouldTransmit or ply.NotSeen then return end
	-- ragdolled: put on the body itself (homigrad/fake/cl_fakefists.lua)
	if IsValid(ply.FakeRagdoll) and self:GetFists() then self.rhandik, self.lhandik = false, false return end
	ply:SetupBones()
	if hg.WholeBody and not IsValid(ply.FakeRagdoll) then hg.WholeBody(ply, ply, self) end -- (cl_move_pose.lua)

	local ent = ply:GetNWEntity("carryent")
	local twohands = (ply:GetNetVar("carrymass",0) ~= 0 and ply:GetNetVar("carrymass",0) or ply:GetNetVar("carrymass2",0)) > 15
	self.rhandik = (self:GetFists()) or (IsValid(ent) and twohands)
	self.lhandik = (self:GetFists() and hg.CanUseLeftHand(ply)) or IsValid(ent)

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
		if not claws then
			hg.FistPose.Apply(self, ply)
		else
			local wm = self:GetWM()
			local spine = ply:LookupBone("ValveBiped.Bip01_Spine4")
			local spineMat = spine and ply:GetBoneMatrix(spine)
			if not spineMat then return end

			self.blockingR = LerpFT(0.1, self.blockingR or vector_origin, self:GetBlocking() and vecBlockingR or vector_origin)
			self.blockingL = LerpFT(0.1, self.blockingL or vector_origin, self:GetBlocking() and vecBlockingL or vector_origin)
			self.clawIdle = LerpFT(0.15, self.clawIdle or vector_origin, self:GetIsSwinging() and vector_origin or clawIdle)

			self:PoseBegin(wm)
			local sway = LocalToWorld(self:IsLocal() and self.lastAddPos or vector_origin, angle_zero, vector_origin, ang)
			if self.rhandik then
				local shift = self.blockingR + self.clawIdle
				shift:Rotate(ang)
				self:ClawHand(ply, wm, hg.TPIKBonesRH, spineMat:GetTranslation(), shift - sway * 0.2 - ang:Right() * 2)
			end
			if self.lhandik then
				local shift = self.blockingL + self.clawIdle
				shift:Rotate(ang)
				self:ClawHand(ply, wm, hg.TPIKBonesLH, spineMat:GetTranslation(), shift - sway * 0.7 + ang:Right() * 2)
			end
		end
	end

	-- the right fist goes at whoever the left hand holds
	if self:PoundReady() then
		local left = self.lhandik
		self.rhandik, self.lhandik = true, false
		hg.FistPose.Apply(self, ply)
		self.lhandik = left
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

-- What a fist runs into, the same for the server and for whoever watches it (cl_fist_pose.lua).
-- A straight goes where you look. A right hook comes round in a wide arc: everything in
-- front of you counts, the middle first, then further and further out, and the step
-- that goes with it makes it reach further than an arm. how: nil straight, "hook", "upper"
local REACH = { straight = 50, hook = 60, upper = 54 }
-- (as wide as a fist, a forearm and a bit of a turn: not wider, or somebody is hurt by nothing)
local SWEEP = { straight = { 0, 5, -5, 10, -10 }, hook = { 0, 8, -8, 16, -16, 24 }, upper = { 0, 7, -7, 13, -13 } } -- + = to the right
local HEIGHT = { straight = { 0, 7, -7 }, hook = { 0, 10, -10 }, upper = { 0, -10, 12 } } -- + = down
local LOOSE = { prop_physics = true, prop_physics_multiplayer = true, prop_ragdoll = true }
local function Living(ent) return IsValid(ent) and (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot() or ent:IsRagdoll()) end
function hg.FistTrace(ply, how)
	how = how or "straight"
	local reach = REACH[how]
	local mid = hg.eyeTrace(ply, reach)
	if not mid or not SWEEP[how] or Living(mid.Entity) then return mid end
	local loose = mid.Hit and IsValid(mid.Entity) and LOOSE[mid.Entity:GetClass()] and mid or nil
	for _, side in ipairs(SWEEP[how]) do
		for _, down in ipairs(HEIGHT[how]) do
			if side ~= 0 or down ~= 0 then
				local ang = ply:GetAimVector():Angle()
				local right, up = ang:Right(), ang:Up()
				ang:RotateAroundAxis(up, -side)
				ang:RotateAroundAxis(right, -down)
				-- (what is off to the side has to be nearer)
				local tr = hg.eyeTrace(ply, reach - math.abs(side) * 0.45, nil, ang:Forward())
				if tr and tr.Hit then
					if Living(tr.Entity) then return tr end
					if not loose and IsValid(tr.Entity) and LOOSE[tr.Entity:GetClass()] then loose = tr end
				end
			end
		end
	end
	if loose then return loose end
	-- a wall is only hit by an arm, not by the step
	if mid.Hit and mid.StartPos:Distance(mid.HitPos) > 54 then mid.Hit, mid.Entity = false, NULL end
	return mid
end

-- Whom a push takes: two open palms as wide as a body, not the one line of the aim. Everybody in
-- front of them counts from the shins to the head, whoever is nearest to the middle first; what is
-- off to the side has to be nearer, and nothing goes through a wall. Somebody on their feet (or
-- stumbling) always goes before a body on the floor.
-- skip: a list of who is not to be found. Returns who, where, which part, and if they lie there
local function NotABody(ent) return not (Living(ent) or ent:IsWeapon()) end
function hg.ShoveTarget(owner, reach, wide, skip)
	local eye = select(1, hg.eye(owner))
	if not isvector(eye) then return end
	local aim = owner:GetAimVector()
	local best, bestScore, bestPos, bestNum, bestLies

	local function Try(ent, pos, radius, num, lies)
		if best and bestLies ~= lies and lies then return end
		local to = pos - eye
		local depth = to:Dot(aim)
		if depth <= 0 then return end
		local dist = to:Length()
		local gap = math.max((to - aim * depth):Length() - radius, 0)
		if gap > wide or dist - radius + gap * 0.8 > reach then return end
		local score = gap + dist * 0.15
		if best and bestLies == lies and score >= bestScore then return end
		if util.TraceLine({ start = eye, endpos = pos, mask = MASK_SOLID, filter = NotABody }).Hit then return end
		best, bestScore, bestNum, bestLies = ent, score, num, lies
		bestPos = pos - to * (math.min(radius, dist * 0.5) / dist)
	end

	for _, ent in ipairs(ents.FindInSphere(eye, reach + 60)) do
		if ent == owner or ent == owner.FakeRagdoll or ent == owner.OldRagdoll or skip and table.HasValue(skip, ent) then continue end
		if ent:IsPlayer() and ent:Alive() and not IsValid(ent.FakeRagdoll) and not ent:InVehicle() and ent:GetMoveType() ~= MOVETYPE_NOCLIP and ent:GetObserverMode() == OBS_MODE_NONE
			or ent:IsNPC() then
			local pos, top = ent:GetPos(), math.max(ent:OBBMaxs().z - 8, 16)
			for i = 0, 4 do Try(ent, pos + vector_up * Lerp(i / 4, 14, top), 13, 0, false) end
		elseif SERVER and ent:IsRagdoll() and not ent.override then
			local ply = hg.RagdollOwner(ent)
			local up = ply and ply:Alive() and hg.IsStumbling and hg.IsStumbling(ply) or false
			local chest = up and hg.realPhysNum(ent, 1)
			for i = 0, ent:GetPhysicsObjectCount() - 1 do
				local phys = ent:GetPhysicsObjectNum(i)
				if IsValid(phys) then Try(ent, phys:GetPos(), 6, chest or i, not up) end
			end
		end
	end
	return best, bestPos, bestNum, bestLies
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
	self:NetworkVar("Float", 6, "UpperStart")  -- when a heavy blow began to be drawn back, 0 = not
	self:NetworkVar("Int", 1, "FistKind")  -- which one: 0 right hook, 1 uppercut, 2 push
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
	self:PowerStop()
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
	if IsValid(owner.FakeRagdoll) then return end
	if not IsFirstTimePredicted() then return end
	if self:GetFists() and self:GetOwner().PlayerClassName == "sc_infiltrator" then
		self:PrimaryAttack(true)
	end
	if self:GetFists() then return end
	if self:GetOwner():GetNetVar("handcuffed",false) then return end
	if SERVER then
		self:SetCarrying()
		local ply = self:GetOwner()
		-- somebody stumbling about on an overdose: by the arm, or off their feet (homigrad/sh_overdose.lua)
		if hg.Overdose and hg.Overdose.TryGrab(ply, self) then
			self:SetNextSecondaryFire(CurTime() + .4)
			return
		end
		local tr = util.QuickTrace(select(1, hg.eye(self:GetOwner())), self:GetOwner():GetAimVector() * self.ReachDistance, {self:GetOwner()})
		-- an open belly: by the guts (homigrad/gib/sv_gut_pull.lua)
		if hg.GrabGut and hg.GrabGut(ply, self) then return end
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

						-- (a dead body: how cold and how stiff it is, homigrad/fake/sv_rigor.lua)
						local dead = SERVER and hg.Rigor and hg.Rigor.Hours(self.CarryEnt)
						if dead then
							ply:ChatPrint(dead < 3 and "The body is still warm." or dead < 9 and "The body is slightly warm" or "The body has gone cold.")
							local feel = hg.Rigor.Feel(self.CarryEnt)
							if feel then ply:ChatPrint(feel) end
						elseif (org.last_heartbeat + 60) > CurTime() then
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
			-- the left button throws whatever is held. A brawler beats people with it (PoundAttack) and throws them with E and
			-- the left button
			local beats = self:Beats(ply)
			if ply:KeyDown(IN_ATTACK) and not beats and not (ply.organism and ply.organism.superfighter)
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
				
				do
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
					self:SetNextPrimaryFire(CurTime() + 0.6) -- (the same click does not put the fists up)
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

			end

			-- CPR is the middle mouse button (homigrad/sh_cpr.lua)
			if hg.CPR and hg.CPR(self, ply, phys, TargetPos) then return end

			if ply:KeyDown(IN_ATTACK) and not beats and (ply.organism and ply.organism.superfighter)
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

		-- somebody else may be pulling the other way (gib/sv_rip.lua)
		if SERVER and hg.BodyPull and hg.RipWatched[self.CarryEnt] then
			local power = (ply.organism and ply.organism.superfighter and 4 or 1) * (isFury13 and 2 or 1) * (hg.occs and hg.occs.BuilderThrowMul(ply) or 1)
			hg.BodyPull(self.CarryEnt, self.CarryBone, vec, math.min(len / 25, 1) * power, ply)
		end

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

-- a brawler takes people who are still on their feet: right behind them, both facing
-- the same way
local BACK_REACH = 58
local function BackInReach(owner)
	if not hg.IsBrawler or not hg.IsBrawler(owner) or not owner:OnGround() then return end
	local eye = owner:EyePos()
	local aim = owner:GetAimVector()
	local tr = util.TraceHull({ start = eye, endpos = eye + aim * BACK_REACH, filter = owner, mins = Vector(-7, -7, -7), maxs = Vector(7, 7, 7), mask = MASK_SHOT })
	local ply = tr.Entity
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:InVehicle() or ply.ZC_Neck then return end
	local to = ply:GetPos() - owner:GetPos()
	if math.abs(to.z) > 22 then return end
	to.z = 0
	to:Normalize()
	if Angle(0, ply:EyeAngles().y, 0):Forward():Dot(to) < 0.45 then return end
	return ply
end

function SWEP:ChokeStanding(owner, victim)
	victim.hgVoluntaryFakeAt = CurTime() -- held up, so no stumble
	hg.Fake(victim, nil, nil, true)
	timer.Simple(0, function()
		if not IsValid(self) or not IsValid(owner) or not IsValid(victim) then return end
		local rag = victim.FakeRagdoll
		if not IsValid(rag) or owner:GetActiveWeapon() ~= self then return end
		self:StartChoke(rag, nil, true)
		if not self:GetIsChoking() and hg.NoteKnock then hg.RagdollStumble(victim, rag, owner:GetForward(), 70, true) end
	end)
end

-- Alt+E held on the head: down on your haunches, then the arm goes round
local CHOKE_HOLD = 0.45
function SWEP:ChokeAim(owner, held)
	local rag = held and not IsValid(owner.FakeRagdoll) and HeadInReach(owner) or nil
	if held and not rag and not IsValid(owner.FakeRagdoll) then
		local ply = BackInReach(owner)
		if ply then
			if self.chokeAim ~= ply then
				self.chokeAim, self.chokeAimAt = ply, CurTime()
				owner:SetNWFloat("ChokeAim", CurTime())
			elseif CurTime() - self.chokeAimAt >= 0.25 then
				self.chokeAim, self._altUseSpent = nil, true
				owner:SetNWFloat("ChokeAim", 0)
				self:ChokeStanding(owner, ply)
			end
			return
		end
	end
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

function SWEP:StartChoke(rag, test, stand)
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
	hg.Choke.Begin(owner, rag, "arm", stand)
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
		-- on the floor the buttons are kept from the game (fake/sv_fakefists.lua), so ask for the punch here
		if SERVER and owner.hgFistKeys and IsValid(owner.FakeRagdoll) and hg.FistKey(owner, IN_ATTACK) and self:GetNextPrimaryFire() <= CurTime() then
			self:PrimaryAttack()
		end
		self:UpperThink(owner)
		self:EarlyClick(owner)
	self:PowerThink(owner)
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
	local ducked = IsValid(owner.FakeRagdoll) and hg.FistKey(owner, IN_DUCK)

	-- fracLootHold: the loot screen is holding this (sv_inventory.lua LootGrab)
	local lootHold = self.fracLootHold ~= nil and self.fracLootHold == self.CarryEnt
	if IsValid(owner) and (owner:KeyDown(IN_ATTACK2) or lootHold or hg.CPRHold and hg.CPRHold(self, owner)) and not self:GetFists() then
		if IsValid(self.CarryEnt) or game.GetWorld() == self.CarryEnt then self:ApplyForce() end
	elseif self.CarryEnt then
		self:SetCarrying()
	end

	local MC = hg.MeleeCombat
	local blockPressTime = MC and MC.TrackBlockPress and MC.TrackBlockPress(self, hg.FistKey(owner, IN_ATTACK2))

	if (self.GetIsChoking and self:GetIsChoking()) then
		self:SetFists(false)
	elseif self:GetFists() and not ducked and (self.hgNoBlockTill or 0) < CurTime() and hg.FistKey(owner, IN_ATTACK2) and (self:GetNextSecondaryFire() < CurTime()) and owner.PlayerClassName ~= "sc_infiltrator" then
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

		if self:GetBlocking() or ducked then
			self:SetNextDown(Time + 1)
		end
	else
		HoldType = "normal"
	end

	if IsValid(self.CarryEnt) or self.CarryEnt then HoldType = "normal" end
	if SERVER then self:SetHoldType(HoldType) end
end

--\\ right hook or uppercut, whichever it turns out to be: hold LMB to draw it back, let go to throw
-- it. With E it is a push that is held the same way. A tap is a punch (or a plain push),
-- same as the charged swings of the melee weapons (melee_combat/sh_melee_charge.lua)
-- HIT and FIST_HIT are when the fist gets there on screen: homigrad/cl_fist_pose.lua
local HOOK = { DELAY = 0.14, WIND = 0.55, MIN = 0.12, HIT = 0.18, UPHIT = 0.21, LEN = 0.95 }

-- ragdolled without the fists up: nothing of all this works then
local function Floored(owner)
	return IsValid(owner.FakeRagdoll) and not hg.FakeFists(owner)
end

-- E turns a punch into a push. Not on the floor: there it is held all the time to look about,
-- and the push has the middle mouse button (FakePush)
local function UseKey(owner)
	return owner:KeyDown(IN_USE) and not IsValid(owner.FakeRagdoll)
end

local function CanHook(self, owner)
	if not owner:IsPlayer() or owner:IsBot() or owner.PlayerClassName == "furry" then return false end
	if Floored(owner) or self:GetIsChoking() or not hg.FistKey(owner, IN_ATTACK) then return false end
	if hg.MeleeCharge and hg.MeleeCharge.Enabled and not hg.MeleeCharge.Enabled:GetBool() then return false end
	local org = owner.organism
	if istable(org) and (org.rarmamputated or org.otrub or (org.rarm or 0) >= 1) then return false end
	return true
end

-- The blow lands when the fist is out there, not on the click: that is also what
-- the hit stop holds. Run from Think, so the lag compensation is the attacker's own.
-- jab, cross, lead hook, overhand: the same times as in homigrad/cl_fist_pose.lua
local FIST_HIT = { 0.12, 0.15, 0.17, 0.19 }

-- the four of a combination: jab, cross, hook, overhand
function SWEP:NextPunch()
	local n = CurTime() - (self.hgPunchAt or -10) > 1.5 and 1 or (self.hgPunchN or 0) % 4 + 1
	-- jab and hook are the left hand's, the other two the right one's: not with a broken arm
	local owner = self:GetOwner()
	if IsValid(owner) and hg.ArmLimp(owner, n % 2 == 0 and "R" or "L") then n = n % 4 + 1 end
	return n
end

function SWEP:FistHit(delay, special, rand, pow, kind)
	if CLIENT then return end
	self.hgFistHit = { CurTime() + delay, special, rand, pow, kind }
end

-- a heavy blow is thrown with a step: if somebody is a bit too far off, towards them
function SWEP:StepIn(owner)
	if not owner:OnGround() or owner:Crouching() or IsValid(owner.FakeRagdoll) then return end
	local flat = Angle(0, owner:EyeAngles().y, 0):Forward()
	local eye = owner:EyePos()
	local tr = util.TraceHull({ start = eye - flat * 4, endpos = eye + flat * 104 - vector_up * 10, mins = Vector(-13, -13, -14), maxs = Vector(13, 13, 8), filter = { owner, self }, mask = MASK_SHOT })
	if not Living(tr.Entity) then return end
	local far = (tr.HitPos - eye):Length2D() - 34
	if far <= 0 then return end
	local go = math.min(far * 9, 330) - math.max(owner:GetVelocity():Dot(flat), 0)
	if go > 0 then owner:SetVelocity(flat * go) end
end

-- for the body that goes with it (fake/sv_fakefists.lua)
function SWEP:FistThrown(owner, hit, kind, right)
	self.hgFistAct = { at = CurTime(), hit = hit, kind = kind, right = right, push = kind == "push" }
	hook.Run("HG_FistThrown", owner, self, self.hgFistAct)
end

function SWEP:FistHitThink(owner)
	local hit = self.hgFistHit
	if not hit or CurTime() < hit[1] then return end
	-- the arm is out for a moment: whoever is not there yet can still come into it
	if CurTime() - hit[1] < 0.09 and hit[5] ~= "pound" and owner:Alive() and owner:GetActiveWeapon() == self then
		local tr = hg.FistTrace(owner, hit[2] and (hit[5] == 1 and "upper" or "hook") or nil)
		if not tr or not Living(tr.Entity) then return end
	end
	self.hgFistHit = nil
	if CurTime() - hit[1] > 0.3 or not owner:Alive() or owner:GetActiveWeapon() ~= self then return end
	if Floored(owner) or (owner.organism and owner.organism.otrub) then return end
	self:AttackFront(hit[2], hit[3], hit[4], hit[5])
end

function SWEP:PowerStop(lock)
	self.hgFistHold, self.hgFistWound = nil, nil
	self.hgFistLock = lock or nil
	if SERVER and self.SetUpperStart and self:GetUpperStart() ~= 0 then self:SetUpperStart(0) end
end

-- LMB and RMB together (in either order, out of the block too): the uppercut
function SWEP:UpperThink(owner)
	if CLIENT and (owner ~= LocalPlayer() or not IsFirstTimePredicted()) then return end
	local both = hg.FistKey(owner, IN_ATTACK) and hg.FistKey(owner, IN_ATTACK2)
	if not both then self.hgUpLatch = nil return end
	if self.hgUpLatch or not self:GetFists() or self:GetIsShoving() or UseKey(owner) or owner:InVehicle()
		or owner.PlayerClassName == "sc_infiltrator" or not CanHook(self, owner) then return end
	-- a raised guard keeps pushing the next punch back, so that one does not count
	if not self:GetBlocking() and CurTime() < self:GetNextPrimaryFire() then return end
	if CurTime() < (self.attacked or 0) or CurTime() < (self.hgUpReady or 0) then return end
	self.hgUpLatch = true
	self:PowerStop(true)
	self.hgFistKind, self.hgUpperPow, self.hgFistGo, self.hgUpNow = 1, 0.75, true, true
	self.hgNoBlockTill = CurTime() + 0.5
	self:SetBlocking(false)
	self:PrimaryAttack(true)
	self.hgFistGo, self.hgUpNow = nil, nil
	self.hgUpReady = self:GetNextPrimaryFire()
end

-- A click a moment before the last punch is over still counts: the next one is thrown as
-- soon as it may be. No faster than before, but none is lost
local EARLY = 0.35
function SWEP:EarlyClick(owner)
	if CLIENT and (owner ~= LocalPlayer() or not IsFirstTimePredicted()) then return end
	local down = hg.FistKey(owner, IN_ATTACK)
	local pressed = down and not self.hgClickDown
	self.hgClickDown = down
	if not pressed and not self.hgClickEarly then return end

	if not self:GetFists() or self:GetBlocking() or self:GetIsShoving() or self:GetIsChoking() or hg.FistKey(owner, IN_ATTACK2)
		or UseKey(owner) or owner:KeyDown(IN_RELOAD) or Floored(owner) or owner:InVehicle() then
		self.hgClickEarly = nil
		return
	end
	local wait = self:GetNextPrimaryFire() - CurTime()
	if pressed and wait > 0 and wait <= EARLY then self.hgClickEarly = CurTime() end
	if not self.hgClickEarly or wait > 0 then return end
	local fresh = CurTime() - self.hgClickEarly <= EARLY + 0.1
	self.hgClickEarly = nil
	-- (still held: the game itself goes on from there, it may become a hook)
	if fresh and not down and not self.hgFistHold then self:PrimaryAttack() end
end

function SWEP:PowerThink(owner)
	if not self.hgFistHold and not self.hgFistLock then return end
	if CLIENT and (owner ~= LocalPlayer() or not IsFirstTimePredicted()) then return end

	local down = hg.FistKey(owner, IN_ATTACK)
	if not down then self.hgFistLock = nil end
	local hold = self.hgFistHold
	if not hold then return end

	if not self:GetFists() or self:GetBlocking() or self:GetIsShoving() or hg.FistKey(owner, IN_ATTACK2) or owner:KeyDown(IN_RELOAD)
		or (UseKey(owner) and self.hgFistKind ~= 2) or Floored(owner) or owner:InVehicle() then
		self:PowerStop(down)
		return
	end

	local wound = CurTime() - hold - HOOK.DELAY
	if down then
		if wound >= 0 and not self.hgFistWound then
			self.hgFistWound = CurTime()
			local kind = self.hgFistKind
			if SERVER and self.SetUpperStart then
				if self.SetFistKind then self:SetFistKind(kind or 0) end
				self:SetUpperStart(CurTime())
			end
			if CLIENT and kind == 2 then ViewPunch(Angle(-0.9, 0, 0)) end -- (the view of the others: cl_fist_pose.lua)
		end
		return
	end

	self:PowerStop()
	if self.hgFistKind == 2 then
		self:ShoveAttack(math.Clamp(wound / HOOK.WIND, 0, 1))
		return
	end
	self.hgFistGo = true
	if wound >= HOOK.MIN then
		self.hgUpperPow = math.Clamp(wound / HOOK.WIND, 0.25, 1)
		self:PrimaryAttack(true)
	else
		self:PrimaryAttack()
	end
	self.hgFistGo = nil
end
--//

-- Somebody held in the left hand (RMB): LMB beats them with the right one, for as long as
-- it is held down. The left hand never lets go
function SWEP:PoundTarget(owner)
	local ent = owner:GetNetVar("carryent")
	if SERVER then ent = self.CarryEnt end
	if not IsValid(ent) or not ent:IsRagdoll() or not owner:KeyDown(IN_ATTACK2) and not owner:IsBot() then return end
	return ent
end

-- (only a brawler traitor beats them. Everybody else throws them with that button)
function SWEP:Beats(owner)
	local ent = self.CarryEnt
	return IsValid(ent) and ent:IsRagdoll() and hg.KickCharge and hg.KickCharge.Brawler(owner) and not owner:KeyDown(IN_USE) and not IsValid(owner.FakeRagdoll) and owner.PlayerClassName ~= "furry"
		and not owner:GetNetVar("handcuffed", false) and hg.CanUseRightHand(owner) and hg.CanUseLeftHand(owner) and true or false
end

-- the right hand is (still) up for it
function SWEP:PoundReady()
	if not self.poundAt or CurTime() - self.poundAt > 1.5 or self:GetFists() then return false end
	local owner = self:GetOwner()
	return IsValid(owner) and IsValid(owner:GetNetVar("carryent"))
end

function SWEP:PoundAttack(owner)
	local ent = self:PoundTarget(owner)
	if not ent or IsValid(owner.FakeRagdoll) or owner.PlayerClassName == "furry" then return false end
	if owner:KeyDown(IN_USE) then return true end -- (that throws them)
	-- (only a brawler traitor beats whoever they hold: sh_kick_charge.lua)
	if hg.KickCharge and not hg.KickCharge.Brawler(owner) then return true end
	if owner:GetNetVar("handcuffed", false) or not hg.CanUseRightHand(owner) or not hg.CanUseLeftHand(owner) then return false end
	if not IsFirstTimePredicted() then return true end
	local org = owner.organism
	local tired = type(org) == "table" and org.stamina and tonumber(org.stamina[1]) or 180
	local wait = 0.38 * math.Clamp((180 - tired) / 90, 1, 1.7)
	self:SetNextPrimaryFire(CurTime() + wait)
	self.attacked = CurTime() + wait - 0.03
	self:DoBFSAnimation("Pound", 0.4)
	if SERVER then
		SuppressHostEvents(NULL)
		sound.Play("weapons/nmrih/items/shove_0" .. math.random(1, 5) .. ".wav", self:GetPos(), 68, math.random(125, 145))
		self.poundAt = CurTime()
		self:FistHit(0.13, false, true, nil, "pound")
		hook.Run("HG_FistThrown", owner, self, { at = CurTime(), hit = 0.13, kind = "pound", right = true })
	end
	return true
end

function SWEP:PrimaryAttack(forcespecial)
	local owner = self:GetOwner()
	if owner:InVehicle() then return end
	if self:GetIsChoking() then return end -- the arms are busy
	-- While faked and holding Ctrl the fists stay up but cannot punch: the
	-- mouse buttons drive the ragdoll leg kicks instead (same as melee weapons).
	if IsValid(owner.FakeRagdoll) and (not self:GetFists() or hg.FistKey(owner, IN_DUCK)) then return end
	if (self.attacked or 0) > CurTime() then return end
	if not self:GetFists() and self:PoundAttack(owner) then return end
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
	if hg.FistKey(owner, IN_ATTACK2) and not self.hgUpNow and self:GetOwner().PlayerClassName ~= "sc_infiltrator" then return end
	if self:GetOwner():GetNetVar("handcuffed",false) then return end
	local olddown = self:GetNextDown()
	self:SetNextDown(CurTime() + 7)
	if not self:GetFists() then
		-- the cigarette is flicked away first, then they come up (sh_smoke.lua)
		if hg.Smoke and hg.Smoke.Of(owner) and not IsValid(owner.FakeRagdoll) then
			self:SetNextDown(olddown)
			self:SetNextPrimaryFire(CurTime() + 1)
			if SERVER then hg.Smoke.FistsAfter(owner, self) end
			return
		end
		self:SetFists(true)
		self:DoBFSAnimation("Draw",1)
		self:SetNextPrimaryFire(CurTime() + .35)
		return
	end
	
	if self:GetBlocking() then return end
	if hg.ArmLimp(owner, "L") and hg.ArmLimp(owner, "R") then return end
	-- Commented out to allow punching while running
	--if self:GetOwner():KeyDown(IN_SPEED) then return end
	
	-- Check for shove input: E key held while fists are raised. Alt+E is the
	-- choke, so it must not also shove.
	if UseKey(owner) and self:GetFists()
		and not self:GetOwner():KeyDown(IN_WALK) then
		if (self:GetNextShove() or 0) <= CurTime() then
			if self.hgFistHold or self.hgFistLock then return end
			-- held: the push is loaded until the button comes up (PowerThink)
			if CanHook(self, owner) then
				if SERVER or IsFirstTimePredicted() then self.hgFistHold, self.hgFistKind = CurTime(), 2 end
				return
			end
			self:ShoveAttack()
			return
		else
			return -- Still on cooldown
		end
	end
	
	-- held: maybe the right hook. PowerThink decides when the button comes up.
	if not forcespecial and not self.hgFistGo and CanHook(self, owner) then
		if not self.hgFistLock and not self.hgFistHold and (SERVER or IsFirstTimePredicted()) then
			self.hgFistHold = CurTime()
			self.hgFistKind = 0 -- always the right hook; the uppercut is LMB and RMB together
		end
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
	if special_attack then
		rand = true
		if forcespecial ~= true then self.hgFistKind = math.random(0, 1) end
	end
	local upper = special_attack and self.hgFistKind == 1
	if SERVER and special_attack and self.SetFistKind then self:SetFistKind(upper and 1 or 0) end
	self.hgPunchN, self.hgPunchAt = special_attack and 0 or self:NextPunch(), CurTime()

	-- Set swinging state for custom idle positioning
	self:SetIsSwinging(true)
	timer.Simple(0.7, function()
		if IsValid(self) then self:SetIsSwinging(false) end
	end)

	-- (how the view goes with it: homigrad/cl_fist_pose.lua)

	local furry = ply.PlayerClassName == "furry"
	if special_attack then
		self:DoBFSAnimation(furry and self:GetFurryAnimSet().attack or "Attack_Charge_End", HOOK.LEN)
		if SERVER then
			SuppressHostEvents(NULL)
			sound.Play("weapons/nmrih/items/shove_0" .. math.random(1,5) .. ".wav", self:GetPos(), 68, math.random(112, 126))
			self:StepIn(ply)
			-- lands as the fist comes round
			self:FistHit(upper and HOOK.UPHIT or HOOK.HIT, true, true, pow, upper and 1 or 0)
			self:FistThrown(ply, upper and HOOK.UPHIT or HOOK.HIT, upper and "upper" or "hook", true)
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
			self:FistHit(FIST_HIT[self.hgPunchN] or 0.11, false, rand)
			self:FistThrown(ply, FIST_HIT[self.hgPunchN] or 0.11, self.hgPunchN == 3 and "hook" or "straight", rand)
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

-- sh_hitstop.lua: how long the fist sticks to what it hit. Longer than this looks
-- like the game stuttering when you throw one punch after another
SWEP.HitstopMul = 0.55

function SWEP:AttackFront(special_attack, rand, pow, kind)
	if CLIENT then return end
	local owner = self:GetOwner()
	--self.PenetrationCopy = -(-self.Penetration) -- это как
	owner:LagCompensation(true)
	local Ent, HitPos, HitNormal, physbone
	local met = hg.FistTrace(owner, special_attack and (kind == 1 and "upper" or "hook") or nil)
	if met and met.Hit and not met.HitSky then Ent, HitPos, HitNormal, physbone = met.Entity, met.HitPos, met.HitNormal, met.PhysicsBone end
	local pounding = kind == "pound"
	if pounding then
		-- it goes where they are held, or into the face if that is anywhere near
		local held = self.CarryEnt
		kind = nil
		if not IsValid(held) or not held:IsRagdoll() then owner:LagCompensation(false) return end
		if Ent ~= held then
			local eye, aim = select(1, hg.eye(owner)), owner:GetAimVector()
			local num = hg.realPhysNum and hg.realPhysNum(held, 10)
			local head = num and held:GetPhysicsObjectNum(num)
			local to = IsValid(head) and head:GetPos() - eye
			if not to or to:LengthSqr() > 56 * 56 or to:GetNormalized():Dot(aim) < 0.75 then
				num = self.CarryBone or 0
				head = held:GetPhysicsObjectNum(num)
				if not IsValid(head) then owner:LagCompensation(false) return end
			end
			Ent, physbone = held, num
			HitPos, HitNormal = head:GetPos() - aim * 3, -aim
		end
	end
	pow = pow or 0.6
	local AimVec = owner:GetAimVector()

	-- What it costs, hit or miss. One punch after the other costs more every time, a charged one by
	-- how far it was charged, and tired arms hit softer. Beatdown and Overdrive live off their
	-- fists and keep the old numbers, and claws are no fists
	local old = owner.PlayerClassName == "furry" or hg.InBeatdown and hg.InBeatdown() or false
	local brass = hg.Brass.Has(owner)
	local stamina = type(owner.organism) == "table" and owner.organism.stamina
	local fresh = 1
	if stamina then
		local cost = 1
		if not old and not pounding then
			local now = CurTime()
			local heat = math.max((owner.hgPunchHeat or 0) - (now - (owner.hgPunchHeatAt or 0)) * 0.8, 0)
			cost = special_attack and 14 + 14 * pow or 3 + 1.5 * heat
			owner.hgPunchHeat, owner.hgPunchHeatAt = math.min(heat + 1, 7), now
			fresh = 0.6 + 0.4 * math.Clamp((stamina[1] or 180) / math.max(stamina.max or 180, 1), 0, 1)
		end
		stamina.subadd = (stamina.subadd or 0) + cost
	end
	-- a right hook takes them sideways, to your left, not away from you
	local push = AimVec
	if special_attack then
		-- and an uppercut lifts them
		AimVec = kind == 1 and AimVec * 0.45 + vector_up * 0.9
			or AimVec * 0.6 - owner:EyeAngles():Right() * 0.85 + vector_up * 0.25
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

		local SelfForce, Mul = 150, brass and 1.7 or 1
		SuppressHostEvents(NULL)
		hg.HitSound("physics/flesh/flesh_impact_hard" .. math.random(1, 6) .. ".wav", HitPos, 75, math.random(95, 110) - (special_attack and 12 or 0), special_attack and 1 or 0.8)
		-- the smack itself, on top of the thud
		if owner.PlayerClassName ~= "furry" then
			local smack = PunchSound()
			if smack then hg.HitSound(smack, HitPos, 72, math.random(95, 108) - (special_attack and 10 or 0), special_attack and 1 or 0.75) end
		end
		if brass then hg.HitSound("physics/metal/metal_solid_impact_soft" .. math.random(3) .. ".wav", HitPos, 66, math.random(108, 122), special_attack and 0.5 or 0.35) end
		if not self:IsEntSoft(Ent) and hg.Hitstop then
			hg.Hitstop(owner, Ent, special_attack and 0.06 or 0.035, HitPos)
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
			-- (not with metal over the knuckles)
			if not brass then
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
		local speedMultiplier = 1 + math.Clamp(ownerVelocity / 300, 0, old and 1.5 or 0.5) -- a run up helps, but not that much
		
		-- Increased damage: heavier punches pack more punch
		local DamageAmt = (math.random(6, 9) * (special_attack and Lerp(pow, old and 1.8 or 1.7, old and 4 or 3.3) or 1)) * (self.DamageMul or 1) * speedMultiplier
		if not old then DamageAmt = DamageAmt * 0.85 * fresh end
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
		-- (someone on the floor or stumbling with the fists up can do that too)
		local guard = Ent:IsPlayer() and not RagdollOwner(Ent) and Ent or not Ent:IsPlayer() and RagdollOwner(Ent) or nil
		local blocked = false
		if hg.MeleeCombat and hg.MeleeCombat.BlockFromFront and IsValid(guard) and guard:IsPlayer() and guard:Alive() and (guard == Ent or hg.FakeFists(guard)) then
			local through = hg.MeleeCombat.BlockFromFront(owner, self, guard, HitPos)
			Mul = Mul * through
			blocked = through < 1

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
		Dam:SetDamage(DamageAmt * Mul * 0.64)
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
		
		-- (a charged one that no guard has stopped: modes/beatdown/sv_beatdown.lua)
		owner.hgChargedHit = special_attack and not blocked and pow or nil
		-- (1 a bare fist, 2 with brass knuckles: what it does to a jaw and a skull, modules_input/sv_bone.lua)
		hg.PunchNow = not old and (brass and 2 or 1) or nil
		Ent:TakeDamageInfo(Dam)
		hg.PunchNow = nil
		owner.hgChargedHit = nil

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
				-- the head is knocked round
				Ent:ViewPunch(kind == 1 and Angle(-16 - 16 * pow, math.Rand(-4, 4), math.Rand(-5, 5)) or Angle(-3 - 3 * pow, -12 - 16 * pow, -8 - 8 * pow))
				-- a full one takes them off their feet, if it caught them clean
				if pow > 0.85 and math.random() < ((old or brass) and 0.45 or 0.22) and Ent:Alive() and not IsValid(Ent.FakeRagdoll) and not RagdollOwner(Ent)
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
			if not IsValid(owner.FakeRagdoll) then owner:SetVelocity(push * SelfForce * .8 * (superfighter and 2 or 1)) end
		end

		

		--add bleeding when punching glass -- plz dont
	end

	owner:LagCompensation(false)
end

-- pow: 0 a tap, 1 held until it was fully loaded
function SWEP:ShoveAttack(pow)
	pow = pow or 0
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
			if IsValid(self) then ViewPunch(Angle(3.4 + 3 * pow, 0, 0)) end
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
		sound.Play("weapons/nmrih/items/shove_0" .. math.random(1,5) .. ".wav", self:GetPos(), 70, math.random(80, 100) - 12 * pow)
		self:FistThrown(owner, 0.17, "push")
	end
	
	-- the palms arrive a moment after the arms go back
	timer.Simple(0.17, function()
		if not IsValid(self) or not self:CanShoveNow(owner) then return end
		if owner:OnGround() then
			local flat = owner:EyeAngles():Forward()
			flat.z = 0
			flat:Normalize()
			owner:SetVelocity(flat * (70 + 90 * pow))
		end
		if self:ShoveHit(owner, pow) then return end
		-- nobody yet: the arms stay out for a moment, and whoever comes into them is pushed too
		for i = 1, 2 do
			timer.Simple(i * 0.06, function()
				if not IsValid(self) or self.shoveLanded or not self:CanShoveNow(owner) then return end
				self:ShoveHit(owner, pow, i == 2)
			end)
		end
	end)
end

function SWEP:CanShoveNow(owner)
	if not IsValid(owner) or not owner:Alive() or owner:GetActiveWeapon() ~= self then return false end
	return not Floored(owner) and not (owner.organism and owner.organism.otrub) and self:GetIsShoving()
end

-- the push of somebody on the floor: the middle mouse button (fake/sh_fakefists.lua)
function SWEP:FakePush(owner)
	if not self:GetFists() or self:GetBlocking() or self:GetIsShoving() or self:GetIsChoking() or owner:InVehicle() then return end
	-- (with CTRL it is the feet that work)
	if hg.FistKey(owner, IN_DUCK) or owner:GetNetVar("handcuffed", false) then return end
	if hg.ArmLimp(owner, "L") and hg.ArmLimp(owner, "R") then return end
	if (self:GetNextShove() or 0) > CurTime() or (self.attacked or 0) > CurTime() then return end
	self:PowerStop(hg.FistKey(owner, IN_ATTACK))
	self.hgClickEarly = nil
	self:ShoveAttack()
end

-- on their feet, but only just: drunk, or a blow has just sent them reeling
local function Unsteady(ply)
	return CurTime() - (ply.hgStumbledAt or -9) < 0.9 or ply:GetNWFloat("hgOD", 0) > 0.3
end

-- last: the arms are as far as they go. Before that a push at nothing (or at a bare wall) is not
-- over yet: it returns false, and is tried again
function SWEP:ShoveHit(owner, pow, last)
	pow = pow or 0
	owner:LagCompensation(true)
	local Ent, HitPos, _, physbone = WhomILookinAt(owner, .01, 70) -- what the aim is right on
	local AimVec = owner:GetAimVector()
	if not (IsValid(Ent) and (Ent:IsPlayer() or Ent:IsNPC())) then
		local who, pos, num, lies = hg.ShoveTarget(owner, 70, 12)
		-- (a body on the floor does not take the push from a thing that is aimed at)
		if who and not (lies and IsValid(Ent)) then Ent, HitPos, physbone = who, pos, num end
	end
	self.shoveLanded = IsValid(Ent)
	if not self.shoveLanded and not last then
		owner:LagCompensation(false)
		return false
	end
	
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
			return true
		end
		
		-- Speed-based force calculation (significantly reduced base force for balanced gameplay)
		local SelfForce = 140 * speedMultiplier * (1 + 0.75 * pow) -- Base force multiplied by speed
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
			pushForce = math.Clamp(pushForce, 120, 650 + 150 * pow)
			if attackerIsBart then pushForce = math.min(pushForce, 220) end

			Ent:SetVelocity(PushVec * pushForce)

			local punch = isBehindPush and 16 or 10
			Ent:ViewPunch(Angle(isBehindPush and punch or -punch, math.Rand(-punch, punch) * 0.4, math.Rand(-4, 4)))

			if not attackerIsBart and Ent:Alive() and not IsValid(Ent.FakeRagdoll) and not Ent:IsBerserk() then
				if hg.NoteKnock then hg.NoteKnock(Ent, PushVec, (isBehindPush and 60 or 40) * (1 + 0.6 * pow), nil, nil, Unsteady(Ent) and 1 or nil) end
				-- a moment later: the shove is seen before the legs go
				timer.Simple(0.06, function()
					if not IsValid(Ent) or not Ent:Alive() or IsValid(Ent.FakeRagdoll) then return end
					hg.LightStunPlayer(Ent, (isBehindPush and 2.5 or 1.5) + 0.8 * pow)
				end)
			end
		end

		-- already stumbling: that was the last of their balance
		if not isPlayerTarget and IsValid(victim) and hg.ShoveStumbler and owner.PlayerClassName ~= "bart" then
			hg.ShoveStumbler(victim, PushVec, 45 * (1 + 0.6 * pow), owner)
		end

		if not isPlayerTarget and IsValid(Phys) and Phys:IsMotionEnabled() then
			if self:IsEntSoft(Ent) then Phys:AddVelocity(PushVec * (90 + 70 * pow)) end
			Phys:ApplyForceOffset(AimVec * 8000 * (1 + 0.75 * pow), HitPos) -- Much stronger than regular punches
		end
		if not IsValid(owner.FakeRagdoll) then owner:SetVelocity(AimVec * SelfForce * 0.3) end -- Less recoil for attacker
	end
	
	-- Stamina cost for shoving
	if SERVER then
		local stamina = owner.organism and owner.organism.stamina
		if stamina then
			stamina.subadd = (stamina.subadd or 0) + 6 + 5 * pow -- Higher stamina cost than regular punches
		end
	end
	
	owner:LagCompensation(false)
	return true
end

heldents = heldents or {}

function hg.RemoveCarryEnt2(ent)
	if heldents then heldents[ent:EntIndex()] = nil end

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
	if not IsValid(ply) then return end
	local previous = ply:GetNetVar("carryent2")
	if IsValid(previous) and previous ~= ent then hg.RemoveCarryEnt2(previous) end
	if not IsValid(ent) then
		ply:SetNetVar("carryent2",nil)
		ply:SetNetVar("carrybone2",nil)
		ply:SetNetVar("carrymass2",nil)
		ply:SetNetVar("carrypos2",nil)
	else
		local physnum = ent:TranslateBoneToPhysBone(bone)
		local phys = bone ~= -1 and ent:GetPhysicsObjectNum(physnum) or ent:GetPhysicsObject()
		
		if not IsValid(phys) then
			hg.SetCarryEnt2(ply)
			return
		end
		heldents = heldents or {}
		local index = ent:EntIndex()
		ent:CallOnRemove("removenasral",function()
			if heldents[index] and heldents[index][1] == ent then heldents[index] = nil end
			if not IsValid(ply) or ply:GetNetVar("carryent2") ~= ent then return end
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
	-- on the floor R raises them as well: fake/sv_fakefists.lua
	if IsValid(self:GetOwner().FakeRagdoll) then return end
	-- nothing in the hands but a cigarette: away with it (sh_smoke.lua)
	if not self:GetFists() and not IsValid(self:GetCarrying()) and hg.Smoke and hg.Smoke.Of(self:GetOwner()) then
		if SERVER then hg.Smoke.Flick(self:GetOwner()) end
		return
	end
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
			if not IsValid(tbl[1]) or not IsValid(tbl[2]) or tbl[2]:GetNetVar("carryent2") ~= tbl[1] then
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

			if hg.BodyPull and hg.RipWatched[ent] then
				hg.BodyPull(ent, bone, vec, math.min(len / 25, 1) * (ply.organism and ply.organism.superfighter and 4 or 1), ply)
			end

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
				local held = heldents and heldents[ent:EntIndex()]
				if not held or held[2] ~= ply then return end
				local target = held[4]
				local targetLen = target:LengthSqr()
				
				if (targetLen > 40*40 and whl > 0) or (targetLen < 10 * 10 and whl < 0) then return end
				held[4] = target + target:Angle():Forward() * whl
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
		if asked == "Pound" then
			self.poundAt = CurTime()
			self.poundKind = (self.poundKind or 0) % 3 + 1
		end
		if asked == "Attack_Charge_End" then
			self.upAt = CurTime()
			-- the next one is a jab again, as it is on the server
			self.jabKind, self.jabLast = 0, CurTime()
			self.upKind = self:WindKind() == 1 and 1 or 0
			self.upDone = self.GetUpperStart and self:GetUpperStart() or nil
		elseif asked == "Shove" then
			self.pushAt = CurTime()
			self.upDone = self.GetUpperStart and self:GetUpperStart() or nil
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
