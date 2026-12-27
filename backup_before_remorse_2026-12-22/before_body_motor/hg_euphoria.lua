-- Active-ragdoll posture layer, adapted from the Euphoria-style controller.
--
-- The ragdoll follows an animated bone rig (models/areanims/model_anim.mdl)
-- instead of being force-spammed every tick. A hidden anim entity owns the
-- motion controller; each controlled physics bone is pulled towards the
-- matching animated bone with angular velocity. While a drive owns a ragdoll,
-- normal fake control and getup are blocked so the animation wins.
--
-- hg_euphoria 0/1          master switch
-- hg_euphoria_stiffen 0/1  joint stiffener on hard head hits
--
-- The old tick-force postures in posturemaker/sv_posture_force.lua remain as
-- the fallback when this is off or the model is missing.

if not SERVER then return end

hg = hg or {}

local cv = ConVarExists("hg_euphoria") and GetConVar("hg_euphoria") or CreateConVar(
	"hg_euphoria", "1", FCVAR_ARCHIVE,
	"Active-ragdoll posture/stiffening layer: 0 off, 1 on", 0, 1)

local cvStiffen = ConVarExists("hg_euphoria_stiffen") and GetConVar("hg_euphoria_stiffen") or CreateConVar(
	"hg_euphoria_stiffen", "1", FCVAR_ARCHIVE,
	"Euphoria joint stiffener on hard head hits: 0 off, 1 on", 0, 1)

local MODEL = "models/areanims/model_anim.mdl"
local CTRL_ANGLE = Angle(-90, -90, 0)
local RAD2DEG = 180 / math.pi
local MAX_ANGULAR = 400
local MAX_ANGULAR_SQR = MAX_ANGULAR * MAX_ANGULAR

local vecZero = Vector(0, 0, 0)
local vecBuffer = Vector(0, 0, 0)

-- Neck-cut priority: a severed throat's procedural pose owns the ragdoll, so
-- head-hit and death stiffening must not freeze it into another posture.
local function NeckCutOwns(org)
	if not org then return false end
	if org.hgNeckSlashActive then return true end
	local at = org.hgNeckSlashAt
	return at ~= nil and (CurTime() - at) < 3
end

local BONES = {
	"ValveBiped.Bip01_Pelvis", "ValveBiped.Bip01_Spine", "ValveBiped.Bip01_Spine1",
	"ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Spine4", "ValveBiped.Bip01_Head1",
	"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_L_Foot",
	"ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_R_Foot",
	"ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_L_Forearm", "ValveBiped.Bip01_L_Hand",
	"ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_R_Hand",
}

-- ---------------------------------------------------------------------------
-- Controller entity
-- ---------------------------------------------------------------------------

local ENT = {}
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "HG Euphoria Controller"
ENT.Spawnable = false
ENT.AdminSpawnable = false
ENT.AutomaticFrameAdvance = true

function ENT:Initialize()
	if not IsValid(self.Target) then
		timer.Simple(0, function()
			if IsValid(self) then self:Remove() end
		end)
		return
	end

	self:SetNoDraw(true)
	self:DrawShadow(false)
	self:SetSolid(SOLID_NONE)
	self:SetMoveType(MOVETYPE_NONE)
	self:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)

	self:StartMotionController()
	self.Target:DeleteOnRemove(self)

	self._phys = {}
	self._name = {}
	self.reaction_strength = 2.5
	self.response_speed = 1
	self.Enabled = false

	self:SetBoneList(BONES)
end

function ENT:SetBoneList(list)
	local target = self.Target
	if not IsValid(target) or target:IsMarkedForDeletion() then return end

	if self._phys then
		for _, data in pairs(self._phys) do
			if IsValid(data.phys) then
				self:RemoveFromMotionController(data.phys)
			end
		end
	end

	self._phys = {}
	self._name = {}

	local allowed = {}
	for _, name in ipairs(list or {}) do allowed[name] = true end

	local count = target:GetPhysicsObjectCount()
	for i = 0, count - 1 do
		local bone = target:TranslatePhysBoneToBone(i)
		if bone and bone ~= -1 then
			local name = target:GetBoneName(bone)
			if name and allowed[name] then
				local animBone = self:LookupBone(name)
				local phys = target:GetPhysicsObjectNum(i)
				if animBone and IsValid(phys) then
					self:AddToMotionController(phys)
					phys:Wake()
					self._phys[i] = { phys = phys, bone = animBone }
					self._name[name] = animBone
				end
			end
		end
	end

	self.Enabled = next(self._phys) ~= nil

	if self.Enabled then
		self:UpdateRoot()
	end
end

function ENT:UpdateRoot()
	local target = self.Target
	if not IsValid(target) or target:IsMarkedForDeletion() then return end

	local bone = target:TranslatePhysBoneToBone(0)
	if not bone or bone == -1 then return end

	local pos, ang = target:GetBonePosition(bone)
	if pos then self:SetPos(pos) end
	if ang then
		local _, worldAng = LocalToWorld(vecZero, CTRL_ANGLE, vecZero, ang)
		self:SetAngles(worldAng)
	end
end

function ENT:PlaySequence(seq, rate, cycle)
	local id = seq and self:LookupSequence(seq) or -1
	if not id or id == -1 then return false end

	self:ResetSequence(id)
	self:SetPlaybackRate(rate or 1)
	self:SetCycle(cycle or 0)
	return true
end

function ENT:SetStrength(v)
	self.reaction_strength = math.max(v or 1, 0.05)
end

function ENT:SetResponseSpeed(v)
	self.response_speed = math.Clamp(v or 1, 0.1, 1.25)
end

function ENT:Think()
	self:UpdateRoot()
	self:NextThink(CurTime())
	return true
end

local function PhysIndex(target, phys)
	if phys.GetIndex then
		local ok, idx = pcall(phys.GetIndex, phys)
		if ok and idx and idx >= 0 then return idx end
	end

	for i = 0, target:GetPhysicsObjectCount() - 1 do
		if target:GetPhysicsObjectNum(i) == phys then return i end
	end

	return -1
end

local function SimulateBone(self, phys, dt)
	if not phys:IsMoveable() then return end

	local target = self.Target
	if not IsValid(target) or target:IsMarkedForDeletion() then return end
	if not self._phys then return end

	local idx = PhysIndex(target, phys)
	if idx < 0 then return end

	local data = self._phys[idx]
	if not data or not IsValid(data.phys) then
		self:RemoveFromMotionController(phys)
		return
	end

	local targetAng = self._targets and self._targets[idx]
	if not targetAng then
		local _, animAng = self:GetBonePosition(data.bone)
		targetAng = animAng
	end
	if not targetAng then return end

	local physAng = phys:GetAngles()
	local phyF, phyR = physAng:Forward(), physAng:Right()
	local animR, animU = targetAng:Right(), targetAng:Up()

	vecBuffer.x = math.asin(math.Clamp(phyR:Dot(animU), -0.998, 0.998)) * RAD2DEG
	vecBuffer.y = math.asin(math.Clamp(phyF:Dot(animU), -0.998, 0.998)) * RAD2DEG
	vecBuffer.z = math.asin(math.Clamp(phyF:Dot(animR), -0.998, 0.998)) * RAD2DEG

	vecBuffer:Mul((self.reaction_strength or 1) * (self.response_speed or 1))

	local current = phys:GetAngleVelocity()
	current:Mul(0.15)
	vecBuffer:Sub(current)

	if vecBuffer:LengthSqr() > MAX_ANGULAR_SQR then
		vecBuffer:Normalize()
		vecBuffer:Mul(MAX_ANGULAR)
	end

	vecBuffer:Mul(math.Clamp(dt * 66, 0.01, 2))

	if vecBuffer.x == vecBuffer.x and vecBuffer.y == vecBuffer.y and vecBuffer.z == vecBuffer.z then
		phys:AddAngleVelocity(vecBuffer)
	end
end

function ENT:PhysicsSimulate(phys, dt)
	if not self.Enabled or not IsValid(phys) then return SIM_NOTHING end
	if not IsValid(self) or self:IsMarkedForDeletion() then return SIM_NOTHING end

	pcall(SimulateBone, self, phys, dt)
	return SIM_NOTHING
end

function ENT:OnRemove()
	if self._phys then
		for _, data in pairs(self._phys) do
			if IsValid(data.phys) then
				pcall(function() self:RemoveFromMotionController(data.phys) end)
			end
		end
	end

	self._phys = nil
	self._name = nil
end

function ENT:UpdateTransmitState()
	return TRANSMIT_NEVER
end

scripted_ents.Register(ENT, "hg_euphoria_controller")

-- ---------------------------------------------------------------------------
-- Manager
-- ---------------------------------------------------------------------------

local E = hg.Euphoria or {}
hg.Euphoria = E

E.Model = MODEL
E.Bones = BONES
E.Active = E.Active or setmetatable({}, { __mode = "k" })
E.Pending = E.Pending or setmetatable({}, { __mode = "k" })
E.Stiffened = E.Stiffened or setmetatable({}, { __mode = "k" })
E.Frozen = E.Frozen or setmetatable({}, { __mode = "k" })

local modelReady

function E.Enabled()
	if modelReady == nil then
		modelReady = file.Exists(MODEL, "GAME")
	end

	return cv:GetBool() and modelReady
end

function E.Get(rag)
	return E.Active[rag]
end

local function CreateDrive(rag)
	local ctrl = ents.Create("hg_euphoria_controller")
	if not IsValid(ctrl) then return nil end

	ctrl.Target = rag
	ctrl:SetModel(MODEL)
	ctrl:SetPos(rag:GetPos())
	ctrl:SetAngles(rag:GetAngles())
	ctrl:Spawn()
	ctrl:Activate()

	local drive = { ctrl = ctrl }
	E.Active[rag] = drive
	return drive
end

function E.Drive(rag, seq, opts)
	opts = opts or {}

	if not E.Enabled() or not IsValid(rag) or not rag:IsRagdoll() then return false end

	local drive = E.Active[rag]

	if not drive or not IsValid(drive.ctrl) then
		-- Spawning a motion controller from inside a physics callback is not
		-- allowed (postures can start from velocityDamage). Defer the spawn
		-- by one frame and let the caller use its fallback until then.
		if not E.Pending[rag] then
			E.Pending[rag] = true
			local pendingSeq, pendingOpts = seq, opts

			timer.Simple(0.05, function()
				E.Pending[rag] = nil
				if not IsValid(rag) or not rag:IsRagdoll() or E.Active[rag] then return end

				local created = CreateDrive(rag)
				if created then
					E.Drive(rag, pendingSeq, pendingOpts)
				end
			end)
		end

		return false
	end

	local bones = opts.bones or BONES
	if drive.bones ~= bones then
		drive.ctrl:SetBoneList(bones)
		drive.bones = bones
	end

	-- A freshly created fake ragdoll may not expose its physics objects on the
	-- first tick. Retry the bone binding until at least one bone is controlled.
	if not drive.ctrl.Enabled then
		drive.ctrl:SetBoneList(bones)
	end

	-- A new drive cancels a pending fade.
	drive.fadeEnd = nil
	drive.fadeFrom = nil

	if opts.targets then
		-- Custom pose targets: the old posture angle tables are fed straight
		-- into the same angular drive, so they hold without per-tick forces.
		if drive.targets ~= opts.targets then
			drive.ctrl._targets = opts.targets
			drive.targets = opts.targets
			drive.seq = nil
			drive.cycle = nil
		end
	else
		drive.ctrl._targets = nil
		drive.targets = nil

		local cycle = opts.cycle or 0
		if drive.seq ~= seq or drive.cycle ~= cycle then
			-- rate 0 freezes the sequence: postures must be a static target, not
			-- a looping animation the body keeps chasing. The cycle picks the frame.
			if not drive.ctrl:PlaySequence(seq, opts.rate or 1, cycle) then
				E.Stop(rag, true)
				return false
			end
			drive.seq = seq
			drive.cycle = cycle
		end
	end

	drive.strength = opts.strength or 2.5
	drive.ctrl:SetStrength(drive.strength)
	drive.ctrl:SetResponseSpeed(opts.speed or 1)

	-- If no bone could be bound yet, let the caller keep its old tick-force
	-- fallback for this frame instead of leaving the body undriven.
	return drive.ctrl.Enabled and true or false
end

function E.Stop(rag, instant)
	local drive = IsValid(rag) and E.Active[rag] or nil
	if not drive then return end

	if instant or not IsValid(drive.ctrl) then
		if IsValid(drive.ctrl) then drive.ctrl:Remove() end
		E.Active[rag] = nil
		return
	end

	if not drive.fadeEnd then
		drive.fadeEnd = CurTime() + (drive.fadeTime or 0.6)
		drive.fadeFrom = drive.strength or 2.5
	end
end

function E.StopAll()
	for rag in pairs(E.Active) do
		E.Stop(rag, true)
	end
end

-- Turning the layer off mid-posture must release the bodies immediately,
-- otherwise the controller would keep fighting the fallback poses.
cvars.AddChangeCallback("hg_euphoria", function(_, _, new)
	if new ~= "0" then return end

	E.StopAll()

	for rag in pairs(E.Stiffened) do
		if IsValid(rag) and E.Unstiffen then E.Unstiffen(rag) end
	end
	for rag in pairs(E.Frozen) do
		if E.UnfreezeCorpse then E.UnfreezeCorpse(rag) end
	end
end, "hg_euphoria_toggle")

hook.Add("Tick", "hg_euphoria_fade", function()
	if next(E.Active) == nil then return end

	local now = CurTime()

	for rag, drive in pairs(E.Active) do
		if not IsValid(rag) or not IsValid(drive.ctrl) then
			if IsValid(drive.ctrl) then drive.ctrl:Remove() end
			E.Active[rag] = nil
		elseif drive.fadeEnd then
			local left = drive.fadeEnd - now
			if left <= 0 then
				drive.ctrl:Remove()
				E.Active[rag] = nil
			else
				local f = math.Clamp(left / (drive.fadeTime or 0.6), 0, 1)
				drive.ctrl:SetStrength((drive.fadeFrom or 2.5) * f)
			end
		end
	end
end)

-- The animation owns the body: no fake control and no getup while it runs.
-- A stumble's hunched upper body (hg_stumble.lua) is no posture: the player
-- keeps control of the arms.
local function Blocks(rag)
	local drive = E.Active[rag]
	return drive ~= nil and not (rag.hgStumblePose and drive.seq == rag.hgStumblePose)
end

hook.Add("CanControlFake", "hg_euphoria", function(ply, rag)
	if Blocks(rag) then return false end
end)

hook.Add("Should Fake Up", "hg_euphoria", function(ply)
	local rag = IsValid(ply) and ply.FakeRagdoll or nil
	if IsValid(rag) and Blocks(rag) then return false end
end)

-- A stiffened body should not be fought by the normal fake control loop.
hook.Add("CanControlFake", "hg_euphoria_stiffen", function(ply, rag)
	if E.Stiffened[rag] then return false end
end)

hook.Add("Should Fake Up", "hg_euphoria_stiffen", function(ply)
	local rag = IsValid(ply) and ply.FakeRagdoll or nil
	if IsValid(rag) and E.Stiffened[rag] then return false end
end)

hook.Add("EntityRemoved", "hg_euphoria", function(ent)
	if E.Active[ent] then E.Stop(ent, true) end
end)

hook.Add("PreCleanupMap", "hg_euphoria", function()
	E.StopAll()
end)

-- ---------------------------------------------------------------------------
-- Optional joint stiffener (the Euphoria-style part)
-- ---------------------------------------------------------------------------

local function Unstiffen(rag, smooth)
	if not rag then return end

	E.Stiffened[rag] = nil
	if not IsValid(rag) then return end

	-- Cancel a release that is already in progress.
	rag.hgStiffReleaseToken = nil

	local stiff = rag.hgEuphoriaStiff
	rag.hgEuphoriaStiff = nil

	local constraints = (stiff and stiff.constraints) or rag.hgStiffReleasing
	rag.hgStiffReleasing = nil
	if not constraints or #constraints == 0 then return end

	smooth = smooth or 1.8
	if smooth <= 0 then
		for _, c in ipairs(constraints) do
			if IsValid(c) then c:Remove() end
		end
		return
	end

	local token = {}
	rag.hgStiffReleaseToken = token
	rag.hgStiffReleasing = constraints

	local step = smooth / #constraints
	for i, c in ipairs(constraints) do
		timer.Simple(step * (i - 1), function()
			if not IsValid(rag) or rag.hgStiffReleaseToken ~= token then return end
			if IsValid(c) then c:Remove() end
			if i == #constraints then
				rag.hgStiffReleaseToken = nil
				rag.hgStiffReleasing = nil
			end
		end)
	end
end

E.Unstiffen = Unstiffen

-- Legacy full-motion freeze helper. Decerebrate rigidity uses E.Stiffen
-- instead, so a corpse can still be pushed or dragged.
function E.FreezeCorpse(rag)
	if not IsValid(rag) or not rag:IsRagdoll() then return end

	Unstiffen(rag)

	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then
			phys:SetVelocity(vector_origin)
			phys:SetAngleVelocity(vector_origin)
			phys:EnableMotion(false)
		end
	end

	E.Frozen[rag] = true
end

function E.UnfreezeCorpse(rag)
	E.Frozen[rag] = nil
	if not IsValid(rag) then return end

	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then phys:EnableMotion(true) end
	end
end



cvars.AddChangeCallback("hg_euphoria_stiffen", function(_, _, new)
	if new == "0" then
		for rag in pairs(E.Stiffened) do
			if IsValid(rag) then Unstiffen(rag) end
		end
		for rag in pairs(E.Frozen) do
			E.UnfreezeCorpse(rag)
		end
	end
end, "hg_euphoria_stiffen_toggle")

local function ApplyStiffen(rag, seconds, bones, soft)
	if (rag.hgStiffenSuppressedUntil or 0) > CurTime() then return end
	local owner = rag.ply
	-- a corpse has its own organism, its player may already have a fresh one
	local living = IsValid(owner) and owner:Alive() and owner.FakeRagdoll == rag
	local org = living and owner.organism or rag.organism
	if NeckCutOwns(org) then return end
	if org and living and org.seizureActive then return end
	-- the organism is moving this body; sv_tonic.lua asks for the lock once the
	-- pose is reached, and an old pose that has eased out is free to lock
	if org and org.brainfuckv2Posture and not rag.hgDecerebrateRigidity
		and not (rag.hgTonic and rag.hgTonic.phase == "hold")
		and (not rag.brainfuckv2PoseStart or CurTime() - rag.brainfuckv2PoseStart < 8) then return end
	if rag.noHead or (rag.GetNWBool and rag:GetNWBool("HG_NoHead")) then return end
	Unstiffen(rag, 0)


	local count = rag:GetPhysicsObjectCount()
	if count <= 1 then return end

	local rootBone = rag:TranslatePhysBoneToBone(0)
	if not rootBone or rootBone == -1 then return end

	-- anchors come from the physics objects themselves: GetBonePosition on a
	-- ragdoll made this same tick can still hold the spawn pose, and a lock
	-- built from it starts out violently stretched
	local rootPhys = rag:GetPhysicsObjectNum(0)
	if not IsValid(rootPhys) then return end

	local constraints = {}

	for i = 1, count - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then
			local bone = rag:TranslatePhysBoneToBone(i)
			local name = bone and bone ~= -1 and rag:GetBoneName(bone) or nil
			local bonePos = phys:GetPos()

			-- Full-body stiffening keeps feet locked so the legs stay stable, but
			-- leaves hands and toes free so the body is not a perfect statue.
			-- The soft stage also frees the elbows a little.
			local distal = name and (string.find(name, "Hand", 1, true)
				or string.find(name, "Toe", 1, true))
			local softDistal = soft and name and string.find(name, "Forearm", 1, true)
			local skipDistal = (distal or softDistal) and not bones

			if bonePos and not skipDistal and (not bones or (name and bones[name])) then
				-- Anchor each bone at its current offset from the pelvis so the
				-- pose is preserved instead of collapsing onto the root. Mass and
				-- damping are left alone so the body keeps its normal weight.
				local localPos = rootPhys:WorldToLocal(bonePos)
				local ok, c = pcall(constraint.AdvBallsocket, rag, rag, 0, i,
					localPos, nil, 0, 0,
					-180, -180, -180, 180, 180, 180,
					0, 0, 0, 0, 1)

				if ok and IsValid(c) then constraints[#constraints + 1] = c end
			end
		end
	end

	local token = {}
	rag.hgEuphoriaStiff = {
		constraints = constraints,
		token = token,
	}
	E.Stiffened[rag] = true

	if seconds and seconds > 0 then
		timer.Simple(seconds, function()
			if IsValid(rag) and rag.hgEuphoriaStiff and rag.hgEuphoriaStiff.token == token then
				Unstiffen(rag)
			end
		end)
	end
end

function E.Stiffen(rag, seconds, delay, bones, soft)
	if not cv:GetBool() or not cvStiffen:GetBool() then return end
	if not IsValid(rag) or not rag:IsRagdoll() then return end

	-- Seizure ticks can run inside a physics callback; constraint creation is
	-- deferred like the controller spawn. A small delay also lets a tonic
	-- jerk settle before the joints lock.
	timer.Simple(delay or 0, function()
		if not cv:GetBool() or not cvStiffen:GetBool() then return end
		if IsValid(rag) and rag:IsRagdoll() then
			ApplyStiffen(rag, seconds, bones, soft)
		end
	end)
end

-- Standalone head-hit stiffener.
local stiffSeen = setmetatable({}, { __mode = "k" })

hook.Add("Think", "hg_euphoria_stiffen_hit", function()
	if not cv:GetBool() or not cvStiffen:GetBool() then return end

	for _, ply in ipairs(player.GetAll()) do
		local org = ply.organism
		if org and org.hgHeadHitAt and org.hgHeadHitAt ~= stiffSeen[org] then
			stiffSeen[org] = org.hgHeadHitAt
			if NeckCutOwns(org) then continue end

			-- ply:Alive() stops the killing head hit from stiffening the fresh
			-- corpse; that made every headshot death look like a death stiffen.
			-- 50 is a hard head hit; ordinary headshots do not stiffen.
			if (org.hgHeadHitDmg or 0) >= 50 and org.otrub ~= true
				and org.alive ~= false and ply:Alive() and ply:Health() > 0 then
				if hg.ForceDown then hg.ForceDown(ply, 3, "stiffening") end

				local rag = ply.FakeRagdoll
				if IsValid(rag) and rag:IsRagdoll() then
					E.Stiffen(rag, math.Rand(1.5, 3))
				end
			end
		end
	end
end)

-- Decerebrate rigidity: rare instant rigidity at death. This is separate from
-- decerebrate posturing. The corpse locks in the pose it died in and never
-- relaxes. No sequence exists for it, so the joint lock is the whole effect.
local cvDecerebrateRigidity = ConVarExists("hg_euphoria_decerebrate_rigidity") and GetConVar("hg_euphoria_decerebrate_rigidity") or CreateConVar(
	"hg_euphoria_decerebrate_rigidity", "1", FCVAR_ARCHIVE,
	"Rare decerebrate rigidity on death: 0 off, 1 on", 0, 1)

local cvDecerebrateRigidityChance = ConVarExists("hg_euphoria_decerebrate_rigidity_chance") and GetConVar("hg_euphoria_decerebrate_rigidity_chance") or CreateConVar(
	"hg_euphoria_decerebrate_rigidity_chance", "0.03", FCVAR_ARCHIVE,
	"Decerebrate rigidity chance on death (0-1)", 0, 1)

-- fractured: master switch for every kind of corpse stiffening (decerebrate
-- rigidity, rigor mortis, and the brain-death stiffen in hg_stiffening_test).
-- corpse_stiffening 0 turns them all off and relaxes corpses already stiff.
-- Living bodies (head-hit / seizure stiffening) are not affected.
local cvCorpseStiff = ConVarExists("corpse_stiffening") and GetConVar("corpse_stiffening") or CreateConVar(
	"corpse_stiffening", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY },
	"Corpse stiffening (rigor mortis, death rigidity): 1 on, 0 off", 0, 1)

function hg.CorpseStiffeningEnabled()
	return cvCorpseStiff:GetBool()
end

local function IsCorpse(rag)
	local owner = rag.ply
	return not (IsValid(owner) and owner:IsPlayer() and owner:Alive() and owner.FakeRagdoll == rag)
end

cvars.AddChangeCallback("corpse_stiffening", function(_, _, new)
	if tonumber(new) == 1 then print("[hg_euphoria] corpse stiffening on") return end
	local n = 0
	for rag in pairs(E.Stiffened) do
		if IsValid(rag) and IsCorpse(rag) then Unstiffen(rag) n = n + 1 end
	end
	for rag in pairs(E.Frozen) do
		if IsValid(rag) and IsCorpse(rag) then E.UnfreezeCorpse(rag) n = n + 1 end
	end
	print("[hg_euphoria] corpse stiffening off (" .. n .. " corpses relaxed)")
end, "hg_corpse_stiffening")

hook.Add("RagdollDeath", "hg_euphoria_decerebrate_rigidity", function(ply, rag)
	if not cv:GetBool() or not cvDecerebrateRigidity:GetBool() or not cvStiffen:GetBool() then return end
	if not cvCorpseStiff:GetBool() then return end
	if math.random() >= cvDecerebrateRigidityChance:GetFloat() then return end

	timer.Simple(0.2, function()
		local body = IsValid(rag) and rag
			or (IsValid(ply) and (ply.FakeRagdoll or ply:GetRagdollEntity()))
			or nil

		if IsValid(body) and body:IsRagdoll() then
			local org = (IsValid(ply) and ply.organism) or body.organism
			-- The neck cut's pose wins over a death-rigidity roll.
			if NeckCutOwns(org) then return end

			print("[hg_euphoria] decerebrate rigidity: " .. tostring(ply))

			-- Decerebrate rigidity owns the corpse: no posture on top of it.
			body.hgDecerebrateRigidity = true
			if org then
				org.hgDecerebrateRigidity = true
				if hg.ClearPosture then hg.ClearPosture(org) end
			end

			-- Same normal joint lock as the old headshot stiffener: rigid, but
			-- the corpse can still be pushed or dragged. It starts fully locked,
			-- loosens slightly after 2s, then relaxes at 13s.
			E.Stiffen(body, 13)
			timer.Simple(2, function()
				if not IsValid(body) then return end
				if hg.Euphoria and hg.Euphoria.Stiffened and hg.Euphoria.Stiffened[body] then
					E.Stiffen(body, 11, 0, nil, true)
				end
			end)
		end
	end)
end)

-- Normal rigor mortis: after the body has been dead for a few minutes it
-- stiffens on its own. This is the only delayed death stiffener; ordinary
-- deaths are left limp.
local cvRigor = ConVarExists("hg_euphoria_rigor") and GetConVar("hg_euphoria_rigor") or CreateConVar(
	"hg_euphoria_rigor", "1", FCVAR_ARCHIVE,
	"Rigor mortis after being dead: 0 off, 1 on", 0, 1)

local cvRigorDelay = ConVarExists("hg_euphoria_rigor_delay") and GetConVar("hg_euphoria_rigor_delay") or CreateConVar(
	"hg_euphoria_rigor_delay", "180", FCVAR_ARCHIVE,
	"Seconds dead before rigor mortis stiffens the corpse", 0, 1800)

hook.Add("RagdollDeath", "hg_euphoria_rigor", function(ply, rag)
	if not cv:GetBool() or not cvStiffen:GetBool() or not cvRigor:GetBool() then return end

	timer.Simple(cvRigorDelay:GetFloat(), function()
		if not cvCorpseStiff:GetBool() then return end
		local body = IsValid(rag) and rag
			or (IsValid(ply) and (ply.FakeRagdoll or ply:GetRagdollEntity()))
			or nil

		if IsValid(body) and body:IsRagdoll() and not E.Stiffened[body] then
			E.Stiffen(body, nil)
		end
	end)
end)
