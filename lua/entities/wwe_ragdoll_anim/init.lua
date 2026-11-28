AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")

local PELVIS_BONE = "ValveBiped.Bip01_Pelvis"

local SHADOW = {
	secondstoarrive = 0.06,
	maxangular = 500,
	maxangulardamp = 250,
	maxspeed = 220,
	maxspeeddamp = 80,
	teleportdistance = 0,
}

local RELEASE = {
	secondstoarrive = 0.01,
	maxangular = 0,
	maxangulardamp = 0,
	maxspeed = 0,
	maxspeeddamp = 0,
	teleportdistance = 0,
}

local FALL_DROP = 512
local FALL_GRACE = 1.0
local MAX_ANIM_SPEED = 1200
local MAX_ANIM_ANGULAR = 1800
-- The clip's last frame can arrive a fraction before the physical ragdoll has
-- caught up. Keep a short hold that lasts until the body is actually on the
-- final pose (or a hard ceiling), then hand off. The old 0.9-3.0s hold froze a
-- finished getup in place; no hold at all handed off while the body was still
-- a quarter of the clip behind, which looked like the getup stopped at 3/4 and
-- then teleported upright.
-- The clip owns its duration exactly; the handoff happens at its last frame.
-- Do not add a hold here, or the stand-up takes longer than the animation.
local FINAL_HOLD_MIN = 0.0
local FINAL_HOLD_MAX = 0.0
local FINAL_POSE_DIST = 4
local FINAL_POSE_ANY = 6

local function IsGetupSequence(seq)
	if not isstring(seq) then return false end
	return seq:find("wos_mma_standup", 1, true) ~= nil
		or seq:find("wos_mma_kipup", 1, true) ~= nil
		or seq:find("wos_mma_death_", 1, true) ~= nil
		or seq:find("wos_mma_hardlanding", 1, true) ~= nil
end

-- The duration safety margin is only for the stand-up clips; the fall and
-- hard-landing clips must keep their authored speed.
local function IsStandupSequence(seq)
	if not isstring(seq) then return false end
	return seq:find("wos_mma_standup", 1, true) ~= nil
		or seq:find("wos_mma_kipup", 1, true) ~= nil
end

-- Local copies of the getup source lengths (30 fps). WWE.SequenceDurations is
-- normally loaded from lua/autorun/server, but the entity can be created before
-- that table exists after a hot reload. These guarantee the full clip plays.
local KNOWN_SEQ_DURATIONS = {
	["wos_mma_standup_front01"] = 142 / 30,
	["wos_mma_standup_back01"] = 52 / 30,
	["wos_mma_kipup"] = 49 / 30,
	["wos_mma_death_forward01"] = 97 / 30,
	["wos_mma_death_back01"] = 95 / 30,
	["wos_mma_hardlanding"] = 48 / 30,
}

-- The engine's own sequence duration is the real animation length. Only fall
-- back to the local 30 fps table when the engine cannot report it.
-- Ease the first frames from the body's current limb directions into the
-- animation. Blending directions (not world positions) keeps every joint at a
-- constant length, so the start of a getup cannot stretch.
local START_BLEND = 0.22
-- Hard limit for a driven joint. The target math already keeps each limb at
-- its rest length; this catches solver lag/collision pinches before they can
-- become a visible rubber limb.
local MAX_STRETCH = 1.025

local vector_up = Vector(0, 0, 1)

local function BoneTransform(ent, bone)
	if not IsValid(ent) or not bone or bone < 0 then return end

	local pos, ang
	if ent.GetBoneMatrix then
		local matrix = ent:GetBoneMatrix(bone)
		if matrix then
			pos, ang = matrix:GetTranslation(), matrix:GetAngles()
		end
	end

	if not pos then
		pos, ang = ent:GetBonePosition(bone)
	end
	if not pos then return end

	local entPos = ent:GetPos()
	if entPos and pos:IsEqualTol(entPos, 0.01) and ent.GetBonePosition then
		local p2, a2 = ent:GetBonePosition(bone)
		if p2 then pos, ang = p2, a2 end
	end

	return pos, ang
end

-- Find the nearest ancestor bone that has a real physics object in the
-- ragdoll. Animation-only ghosts do not have physics objects. Return the
-- physical object, its physical-bone index, and the bone it belongs to so the
-- ghost direction can be sampled from the matching ancestor.
local function ParentPhysicsInfo(rag, bone)
	local parent = rag.GetBoneParent and rag:GetBoneParent(bone) or -1
	for _ = 1, 16 do
		if not parent or parent < 0 then return end
		local physNum = rag:TranslateBoneToPhysBone(parent)
		if physNum and physNum >= 0 then
			local phys = rag:GetPhysicsObjectNum(physNum)
			if IsValid(phys) then return phys, physNum, parent end
		end
		parent = rag:GetBoneParent(parent)
	end
end

local function ParentPhysicsObject(rag, bone)
	local phys = ParentPhysicsInfo(rag, bone)
	return phys
end

local function ParentGhostBone(ent, ghostBone)
	local parent = ent.GetBoneParent and ent:GetBoneParent(ghostBone) or -1
	for _ = 1, 16 do
		if not parent or parent < 0 then return end
		local pos = BoneTransform(ent, parent)
		if pos then return parent end
		parent = ent:GetBoneParent(parent)
	end
end

-- Keep the ragdoll's physical length for each joint instead of matching the
-- animation-only model's absolute bone positions. The latter is what stretched
-- bots whose proportions differ from the ghost model.
local function RetargetPosition(ent, rag, phys, bone, ghostBone, ghostPos)
	local parentPhys = ParentPhysicsObject(rag, bone)
	if not parentPhys then return ghostPos end

	local ghostParent = ParentGhostBone(ent, ghostBone)
	local ghostParentPos = ghostParent and BoneTransform(ent, ghostParent)
	if not ghostParentPos then return ghostPos end

	local direction = ghostPos - ghostParentPos
	if direction:LengthSqr() < 0.0001 then return phys:GetPos() end

	local current = phys:GetPos()
	local parentPos = parentPhys:GetPos()
	local length = current:Distance(parentPos)
	if length < 1 then return ghostPos end

	return parentPos + direction:GetNormalized() * math.Clamp(length, 4, 128)
end

function ENT:Initialize()
	self:SetModel("models/error.mdl")
	self:SetNoDraw(true)
	self:DrawShadow(false)
	self:SetSolid(SOLID_NONE)
	self:SetNotSolid(true)
	self:SetMoveType(MOVETYPE_NONE)
	self:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
	self.Delta = CurTime()
	self.Elapsed = 0
	self.CycleEnd = 1
end

function ENT:Setup(rag, model, seq, opts)
	opts = opts or {}
	if not IsValid(rag) then self:Remove() return false end

	self.Ragdoll = rag
	self.CycleEnd = math.Clamp(tonumber(opts.cycleEnd) or 1, 0.01, 1)
	self.FinishFunc = opts.onFinish
	self.Rate = math.max(tonumber(opts.rate) or 1, 0.05)
	-- The standing player keeps the model's true (unstretched) joint lengths.
	-- Prefer it over the ragdoll's current, possibly already-stretched pose.
	self.LengthSource = IsValid(opts.lengthSource) and opts.lengthSource
		or (IsValid(rag.ply) and rag.ply)
		or nil
	-- The faked player's entity follows the ragdoll's head while down. Its
	-- standing collision hull then sits in the middle of the rising body, and
	-- a trace toward the ghost pose hits it. That froze the pelvis around the
	-- final third of the clip on every getup. The owner is never an obstacle
	-- for its own animation.
	local traceOwner = IsValid(opts.lengthSource) and opts.lengthSource
		or (IsValid(rag.ply) and rag.ply)
		or (hg.RagdollOwner and hg.RagdollOwner(rag))
		or nil
	self.TraceFilter = { self, rag }
	if IsValid(traceOwner) then
		self.TraceFilter[#self.TraceFilter + 1] = traceOwner
	end
	-- Keep the ragdoll constraints from allowing visual limb stretching while
	-- the physical shadow targets race ahead of the animation.
	if rag.SetSaveValue then pcall(rag.SetSaveValue, rag, "m_ragdoll.allowStretch", false) end

	self.Model = model or rag:GetModel()
	if self.Model and self.Model ~= "" then self:SetModel(self.Model) end

	local seqId = self:LookupSequence(seq)
	if (not seqId or seqId < 0) and string.sub(seq, 1, 1) ~= "@" then
		local atSeqId = self:LookupSequence("@" .. seq)
		if atSeqId and atSeqId >= 0 then
			seqId = atSeqId
			seq = "@" .. seq
		end
	end
	if not seqId or seqId < 0 then
		self:Remove()
		return false
	end

	self:SetPos(opts.pos or rag:GetPos())
	self:SetAngles(opts.angles or rag:GetAngles())
	self:SetSolid(SOLID_NONE)
	self:SetNotSolid(true)
	self:SetNoDraw(true)
	self:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)

	self.GroundZ = self:GetPos().z

	self:ResetSequence(seqId)
	self:SetCycle(0)
	-- A zero playback rate can leave the server bone cache on the first
	-- frame; we still drive the cycle manually, but keep the clock alive so
	-- FrameAdvance invalidates the pose.
	if self.SetPlaybackRate then self:SetPlaybackRate(1) end

	self.SeqId = seqId
	self.Seq = seq
	local engineDuration = self:SequenceDuration(seqId)
	local seqKey = string.gsub(seq, "^@", "")
	local knownDuration = KNOWN_SEQ_DURATIONS[seqKey]
		or (WWE and WWE.SequenceDurations and WWE.SequenceDurations[seqKey])
		or (WWE and WWE.SequenceDurations and WWE.SequenceDurations[seq])

	-- The clip's real length comes from the model that is actually animated.
	-- If the engine reports a short clock (the merged player model can), keep
	-- the authored 30 fps length instead; the fallback table also covers a
	-- broken/zero report. The 0.5 s tail is added to Duration below.
	if IsStandupSequence(seq) and knownDuration then
		engineDuration = math.max(engineDuration or 0, knownDuration)
	elseif knownDuration and (not engineDuration or engineDuration <= 0.05) then
		engineDuration = knownDuration
	end
	self.SeqDuration = math.max(engineDuration or knownDuration or 1, 0.05)

	if IsGetupSequence(seq) then
		-- Drive the exact clip length; the normal (non-instant) fake-up
		-- handoff continues from the last frame instead of snapping.
		self.Duration = self.SeqDuration / self.Rate
	else
		self.Duration = math.max(tonumber(opts.duration) or (self.SeqDuration / self.Rate), 0.05)
	end
	-- One concise line per getup: the engine's own report next to the length we
	-- actually drive. If the engine reports a short/fast clip, this shows it
	-- without turning on developer mode.
	if IsGetupSequence(self.Seq) then
		local ok, engineDur = pcall(self.SequenceDuration, self, seqId)
		print(string.format("[GetupAnim] clip %s engineDur=%.2f usedDur=%.2f rate=%.2f",
			tostring(seqKey), ok and tonumber(engineDur) or -1, self.Duration, self.Rate))
	end
	self.CancelFunc = opts.onCancel
	self.Finished = false
	self:SetNWFloat("GetupCycle", 0)
	self:SetNWFloat("GetupStart", CurTime())
	self:SetNWFloat("GetupDuration", self.Duration)

	self.StartTime = CurTime()
	self.Delta = CurTime()
	self.Elapsed = 0
	self.Finishing = false
	self.NextStretchFix = 0

	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then
			phys:EnableMotion(true)
			phys:Wake()
		end
	end

	-- Build one coherent kinematic chain. Each child target is generated from
	-- the *actual* current parent position plus the body's rest joint length;
	-- the animation only supplies the limb direction. Using the parent's
	-- future shadow target added the parent's lag to every child and was the
	-- source of the stretched legs while the pelvis was still on the floor.
	self.PhysEntries = {}
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if not IsValid(phys) then continue end

		local bone = rag:TranslatePhysBoneToBone(i)
		local boneName = bone and bone >= 0 and rag:GetBoneName(bone)
		local ghostBone = boneName and self:LookupBone(boneName)
		if not ghostBone or ghostBone < 0 then continue end

		local parentPhys, parentPhysNum, parentBone = ParentPhysicsInfo(rag, bone)
		local parentGhost
		if parentBone then
			local parentName = rag:GetBoneName(parentBone)
			parentGhost = parentName and self:LookupBone(parentName) or nil
		end

		local startPos   = phys:GetPos()
		local startAng   = phys:GetAngles()
		local startDir
		if IsValid(parentPhys) then
			local d = startPos - parentPhys:GetPos()
			if d:LengthSqr() > 0.0001 then startDir = d:GetNormalized() end
		end

		local length
		if IsValid(parentPhys) then
			-- BoneLength(bone) is the rest distance from this bone to its
			-- parent. When the parent physics bone is the bone's direct
			-- skeleton parent, that is exactly the joint length we need.
			-- Measuring the *current* distance instead would permanently
			-- bake in any stretch the body already had.
			local direct = rag.GetBoneParent and rag:GetBoneParent(bone) == parentBone
			if direct then
				local rest
				if boneName and self.LengthSource and self.LengthSource.BoneLength then
					local srcBone = self.LengthSource:LookupBone(boneName)
					if srcBone and srcBone >= 0 then
						rest = self.LengthSource:BoneLength(srcBone)
					end
				end
				if (not rest or rest < 1) and rag.BoneLength then
					rest = rag:BoneLength(bone)
				end
				if rest and rest > 1 then length = rest end
			end

			if not length then
				length = startPos:Distance(parentPhys:GetPos())
			end
			if length < 1 then
				length = nil
			else
				length = math.Clamp(length, 2, 96)
			end
		end

		local depth = 0
		local walk = bone
		for _ = 1, 32 do
			walk = rag:GetBoneParent(walk)
			if not walk or walk < 0 then break end
			depth = depth + 1
		end

		self.PhysEntries[#self.PhysEntries + 1] = {
			phys = i,
			ghost = ghostBone,
			parentPhys = parentPhysNum,
			parentGhost = parentGhost,
			length = length,
			depth = depth,
			startPos = startPos,
			startAng = startAng,
			startDir = startDir,
		}
	end
	table.sort(self.PhysEntries, function(a, b)
		if a.depth == b.depth then return a.phys < b.phys end
		return a.depth < b.depth
	end)

	if #self.PhysEntries == 0 then
		self:Remove()
		return false
	end

	-- Track the pelvis height so the finish log can show whether the physical
	-- body actually reached the standing pose or froze part-way up.
	local pelvisBone = rag:LookupBone(PELVIS_BONE)
	local pelvisPhysNum = pelvisBone and rag:TranslateBoneToPhysBone(pelvisBone)
	self.PelvisPhys = pelvisPhysNum and pelvisPhysNum >= 0
		and rag:GetPhysicsObjectNum(pelvisPhysNum)
		or rag:GetPhysicsObjectNum(0)
	self.MaxRagZ = nil

	if self.FrameAdvance then pcall(self.FrameAdvance, self, 0.01) end
	self:NextThink(CurTime())
	return true
end

local function BuildTargetForEntry(ent, rag, e, blend)
	local ghostPos, ghostAng = BoneTransform(ent, e.ghost)
	if not ghostPos then return end

	local target
	local ghostParentPos = e.parentGhost and BoneTransform(ent, e.parentGhost)
	local parentPhys = e.parentPhys and IsValid(rag) and rag:GetPhysicsObjectNum(e.parentPhys)
	local length = e.length

	if IsValid(parentPhys) and length then
		local parentPos = parentPhys:GetPos()
		local dir
		if ghostParentPos then
			dir = ghostPos - ghostParentPos
		else
			dir = ghostPos - parentPos
		end
		if dir:LengthSqr() < 0.0001 then dir = e.startDir end
		if dir and dir:LengthSqr() > 0.0001 then
			dir = dir:GetNormalized()

			-- Blend the *direction* from the pose the body was in to the
			-- animation pose. The joint length never changes during this
			-- blend, so the first frames cannot pull a limb apart.
			if blend < 1 and e.startDir then
				local mixed = e.startDir * (1 - blend) + dir * blend
				if mixed:LengthSqr() > 0.0001 then
					dir = mixed:GetNormalized()
				end
			end

			target = parentPos + dir * length
		end
	end

	if not target then
		-- Root/pelvis (no physics parent): blend the absolute position once,
		-- then follow the ghost exactly.
		target = ghostPos
		if blend < 1 and e.startPos then
			target = LerpVector(blend, e.startPos, ghostPos)
		end
	end

	local ang = ghostAng
	if blend < 1 and e.startAng then
		ang = LerpAngle(blend, e.startAng, ghostAng)
	end

	return target, ang
end

-- Re-attach every driven joint after the shadow controls. The target math
-- keeps each child exactly one rest length from its parent, but constraints
-- can still lag for a frame when a limb is blocked or the body is moving
-- fast. Correcting the actual positions here is the final guarantee that the
-- rendered skeleton cannot stretch.
local function ClampJointLengths(rag, entries)
	for _, e in ipairs(entries or {}) do
		if not e.parentPhys or not e.length then continue end

		local parent = rag:GetPhysicsObjectNum(e.parentPhys)
		local child = rag:GetPhysicsObjectNum(e.phys)
		if not IsValid(parent) or not IsValid(child) then continue end

		local diff = child:GetPos() - parent:GetPos()
		local dist = diff:Length()
		if dist > e.length * MAX_STRETCH and dist > 0.01 then
			local dir = diff / dist
			child:SetPos(parent:GetPos() + dir * e.length)

			-- Remove only the outward velocity component; keep whatever
			-- tangential motion the animation/physics produced.
			local vel = child:GetVelocity()
			local outward = vel:Dot(dir)
			if outward > 0 then
				child:SetVelocity(vel - dir * outward)
			end
			child:Wake()
		end
	end
end

function ENT:DriveRagdoll(rag, dt)
	local now = CurTime()
	local blend = math.Clamp((now - (self.StartTime or now)) / START_BLEND, 0, 1)
	blend = blend * blend * (3 - 2 * blend)

	for _, e in ipairs(self.PhysEntries or {}) do
		local phys = rag:GetPhysicsObjectNum(e.phys)
		if not IsValid(phys) then continue end

		local targetPos, ang = BuildTargetForEntry(self, rag, e, blend)
		if not targetPos or not ang then continue end

		-- Getup targets deliberately pass right along the floor (hands, knees,
		-- feet, and the pelvis as it rises). Trace-blocking those targets froze
		-- the legs while they were straightening, which held the whole body at
		-- roughly three quarters of the clip, then popped it upright on the
		-- handoff. A getup must follow its clip; the physical solver still
		-- resolves real collisions. Other WWE animations keep the wall guard.
		if not IsGetupSequence(self.Seq) then
			local tr = util.TraceLine({
				start = phys:GetPos(),
				endpos = targetPos,
				filter = self.TraceFilter or { self, rag },
				mask = MASK_SOLID,
			})
			if tr.Hit then targetPos = phys:GetPos() end
		end

		SHADOW.pos = targetPos
		SHADOW.angle = ang
		SHADOW.deltatime = dt

		phys:Wake()
		phys:ComputeShadowControl(SHADOW)

		-- Safety net: a bad target or constraint snap during the animation must
		-- never turn the body into a projectile.
		local vel = phys:GetVelocity()
		if vel:LengthSqr() > MAX_ANIM_SPEED * MAX_ANIM_SPEED then
			phys:SetVelocity(vel:GetNormalized() * MAX_ANIM_SPEED)
		end
		local angVel = phys:GetAngleVelocity()
		if angVel:LengthSqr() > MAX_ANIM_ANGULAR * MAX_ANIM_ANGULAR then
			phys:SetAngleVelocity(angVel:GetNormalized() * MAX_ANIM_ANGULAR)
		end
	end

	if IsValid(self.PelvisPhys) then
		local z = self.PelvisPhys:GetPos().z
		if z > (self.MaxRagZ or -1e9) then self.MaxRagZ = z end
	end

	-- The target chain already uses the actual parent position and the rest
	-- joint length, so no extra position correction is needed. Forcing SetPos
	-- here every tick made the solver fight the animation (jitter, impact-sound
	-- spam and an unstable body). The client still has a render-only guard.
end

-- Put the ragdoll exactly on the final standing pose before the command is
-- handed back to hg.FakeUp. The targets are built parent-first with fixed
-- lengths; snapping in the same order avoids a last-frame skeleton stretch.
-- Broken limbs are driven by physics, not by this animator. Keep them out of
-- the final pose error and out of SnapToGhost so they keep dangling.
local function IsLoosePhys(rag, phys)
	local list = rag.BL_looseObjs
	if not list then return false end
	for i = 1, #list do
		if list[i] == phys then return true end
	end
	return false
end

function ENT:SnapToGhost(rag)
	for _, e in ipairs(self.PhysEntries or {}) do
		local phys = rag:GetPhysicsObjectNum(e.phys)
		if not IsValid(phys) then continue end
		-- Do not snap a broken/loose limb back onto the standing pose; it is
		-- supposed to keep dangling after the getup.
		if IsLoosePhys(rag, phys) then continue end

		-- Entries are sorted parent-first and each parent is moved before its
		-- children, so this uses the final parent position for the joint.
		local targetPos, ang = BuildTargetForEntry(self, rag, e, 1)
		if not targetPos or not ang then continue end

		phys:Wake()
		phys:EnableMotion(true)
		phys:SetPos(targetPos)
		phys:SetAngles(ang)
		phys:SetVelocity(vector_origin)
		phys:SetAngleVelocity(vector_origin)
	end

	-- Refresh the ragdoll's bone cache so hg.FakeUp samples the final pelvis
	-- position, not the pre-snap lying pose.
	if rag.SetupBones then pcall(rag.SetupBones, rag) end
	if rag.InvalidateBoneCache then pcall(rag.InvalidateBoneCache, rag) end
end

function ENT:OverVoid()
	local bone = self:LookupBone("ValveBiped.Bip01_Pelvis")
	if not bone or bone < 0 then return false end

	local bp = BoneTransform(self, bone)
	if not bp then return false end

	-- Trace around the actual pelvis as well as the entity origin. The model
	-- origin can sit below the floor when the first animation frame has the
	-- pelvis high above it; using only GroundZ made the void check remove a
	-- perfectly valid getup.
	local top = math.max(self.GroundZ or bp.z, bp.z) + 24
	local bottom = math.min(self.GroundZ or bp.z, bp.z) - FALL_DROP

	local rag = self.Ragdoll
	local tr = util.TraceLine({
		start = Vector(bp.x, bp.y, top),
		endpos = Vector(bp.x, bp.y, bottom),
		mask = MASK_SOLID,
		filter = function(ent)
			if not IsValid(ent) then return false end
			-- Ignore only the animated body and players. Other ragdolls/props
			-- are valid ground; excluding every ragdoll made a getup over a
			-- corpse look "over void" and cancelled the animation mid-play.
			if ent == self or ent == rag or ent:IsPlayer() then return false end
			return true
		end,
	})

	return not tr.Hit
end

function ENT:MaxPoseError(rag)
	local worst = 0
	for _, e in ipairs(self.PhysEntries or {}) do
		local phys = rag:GetPhysicsObjectNum(e.phys)
		local ghost = BoneTransform(self, e.ghost)
		-- Broken limbs are intentionally left to physics; they must not keep
		-- the final-pose hold running for the full timeout.
		if IsValid(phys) and ghost and not IsLoosePhys(rag, phys) then
			local dist = phys:GetPos():Distance(ghost)
			if dist > worst then worst = dist end
		end
	end
	return worst
end

function ENT:Think()
	local rag = self.Ragdoll
	if not IsValid(rag) then
		self:Remove()
		return false
	end

	-- Stop immediately if the player was knocked down during the getup.
	local owner = IsValid(self.Player) and self.Player
		or (hg.RagdollOwner and hg.RagdollOwner(rag))
	if IsValid(owner) and (owner.GetupKnockdownUntil or 0) > CurTime() then
		print(string.format("[GetupAnim] interrupted %s cycle=%.2f elapsed=%.2f/%.2f (knockdown)",
			tostring(self.Seq), self:GetCycle(), self.Elapsed or -1, self.Duration or -1))
		self:Remove()
		return false
	end

	-- Other systems can re-enable ragdoll stretch while the body is stunned.
	-- Keep the constraints rigid for the whole animation.
	if rag.SetSaveValue and CurTime() >= (self.NextStretchFix or 0) then
		self.NextStretchFix = CurTime() + 1
		pcall(rag.SetSaveValue, rag, "m_ragdoll.allowStretch", false)
	end

	-- No void/early-removal guard here. A false positive from the void trace
	-- used to remove the animator mid-clip, which is exactly the "getup never
	-- completes" bug. The sv_getup deadline is the safety net for a genuinely
	-- lost body.

	local now = CurTime()
	local dt = math.max(now - (self.Delta or now), 0)
	self.Delta = now
	self.Elapsed = (self.Elapsed or 0) + dt

	local cycle = math.Clamp(self.Elapsed / math.max(self.Duration or 1, 0.05), 0, 1)
	local getupHold = IsStandupSequence(self.Seq)
	local atEnd = cycle >= self.CycleEnd

	-- At the end of the clip, evaluate the exact final frame. The old code
	-- clamped every frame to 0.999, so SnapToGhost sampled a pose just short
	-- of the animation's real end and the handoff looked premature.
	if atEnd then cycle = 1 end
	-- Keep the last evaluated frame just shy of 1.0: some engine builds wrap
	-- the cycle back to 0 when FrameAdvance crosses the end, which would make
	-- the hold replay the first frame instead of the final pose.
	self:SetCycle(atEnd and 0.999 or math.min(cycle, 0.999))
	self:SetNWFloat("GetupCycle", atEnd and 1 or math.min(cycle, 0.999))

	if self.FrameAdvance then pcall(self.FrameAdvance, self, atEnd and 0.001 or 0.01) end
	if self.SetupBones then pcall(self.SetupBones, self) end

	-- A Lua error in the physics drive used to stop Think forever, leaving the
	-- body frozen in whatever pose it reached. Finish the handoff instead of
	-- silently freezing, and log the actual error for diagnosis.
	local driveOk, driveErr = pcall(self.DriveRagdoll, self, rag, dt)
	if not driveOk then
		ErrorNoHalt("[wwe_ragdoll_anim] DriveRagdoll failed: " .. tostring(driveErr) .. "\n")
		pcall(self.SnapToGhost, self, rag)
		self.Finished = true
		if isfunction(self.FinishFunc) then pcall(self.FinishFunc, self, rag) end
		self:Remove()
		return false
	end

	if atEnd then
		-- Always hold the last getup pose for a minimum time. The previous
		-- code only held when the pelvis was more than 48 units away, which
		-- let almost every getup hand off while the torso/limbs were still
		-- catching up. Other WWE animations keep their original end timing.
		local holdMin = getupHold and FINAL_HOLD_MIN or 0
		local holdMax = getupHold and FINAL_HOLD_MAX or 0

		if not self.HoldStarted then
			self.HoldStarted = now
			self.HoldUntil = now + holdMin
		end

		local pelvisBone = self:LookupBone(PELVIS_BONE)
		local physNum = pelvisBone and rag:TranslateBoneToPhysBone(pelvisBone) or 0
		if not physNum or physNum < 0 then physNum = 0 end
		local phys = rag:GetPhysicsObjectNum(physNum)
		local ghostPos = pelvisBone and BoneTransform(self, pelvisBone)
		local poseError = self:MaxPoseError(rag)
		if getupHold and IsValid(phys) and ghostPos then
			local pelvisDist = phys:GetPos():Distance(ghostPos)
			if pelvisDist > FINAL_POSE_DIST or poseError > FINAL_POSE_ANY then
				self.HoldUntil = math.max(self.HoldUntil,
					math.min(now + 0.2, self.HoldStarted + holdMax))
			end
		end

		if not self.HG_EndLogged then
			self.HG_EndLogged = true
			print(string.format("[GetupAnim] end %s cycle=%.3f ghostZ=%.1f ragZ=%.1f maxRagZ=%.1f err=%.1f elapsed=%.2f/%.2f",
				tostring(self.Seq), self:GetCycle(),
				ghostPos and ghostPos.z or -1,
				IsValid(phys) and phys:GetPos().z or -1,
				self.MaxRagZ or -1, poseError,
				self.Elapsed or 0, self.Duration or 0))
		end

		if self.HoldUntil and now < self.HoldUntil then
			self:NextThink(CurTime())
			return true
		end

		print(string.format("[GetupAnim] complete %s err=%.1f hold=%.2f/%.2f",
			tostring(self.Seq), poseError or -1,
			(now - (self.HoldStarted or now)), holdMax))

		-- Make sure the final sampled pose is exactly the last frame before
		-- snapping the physical body onto it.
		self:SetCycle(0.999)
		if self.FrameAdvance then pcall(self.FrameAdvance, self, 0.001) end
		if self.SetupBones then pcall(self.SetupBones, self) end

		-- A bad ghost sample must not abort the handoff. Finish anyway; the
		-- sv_getup deadline/onFinish will stand the player up.
		pcall(self.SnapToGhost, self, rag)
		self.Finished = true
		if isfunction(self.FinishFunc) then
			pcall(self.FinishFunc, self, rag)
		end
		self:Remove()
		return false
	end

	self:NextThink(CurTime())
	return true
end

function ENT:OnRemove()
	local rag = self.Ragdoll
	if IsValid(rag) then
		if rag.AnimModule == self then rag.AnimModule = nil end
		if not self.Finished then
			print(string.format("[GetupAnim] cancel %s cycle=%.2f elapsed=%.2f/%.2f",
				tostring(self.Seq), self:GetCycle() or -1,
				tonumber(self.Elapsed) or -1, tonumber(self.Duration) or -1))
			if isfunction(self.CancelFunc) then
				self.CancelFunc(self, rag)
			end
		end

		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local phys = rag:GetPhysicsObjectNum(i)
			if IsValid(phys) then
				RELEASE.pos = phys:GetPos()
				RELEASE.angle = phys:GetAngles()
				phys:ComputeShadowControl(RELEASE)
				phys:Wake()
			end
		end
	end

	self.Ragdoll = nil
end

print("[getup] wwe animator v10 loaded")
