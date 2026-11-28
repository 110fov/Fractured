AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local PELVIS_BONE = "ValveBiped.Bip01_Pelvis"
local HEAD_BONE = "ValveBiped.Bip01_Head1"

local BLEND_TIME = 0.25
local FINISH_HOLD = 0.12
local WOBBLE_ROT = 3.5
local WOBBLE_MOVE = 2.5
local IMPACT_MIN = 400
local IMPACT_MUL = 1 / 15
local DISRUPT_MAX = 40

-- Animation-only model fallback: if SequenceDuration() cannot derive the
-- length from the model, use the source frame counts (30 fps).
local SEQUENCE_DURATIONS = {
	["wos_mma_standup_front01"] = 142 / 30,
	["wos_mma_standup_back01"] = 52 / 30,
	["wos_mma_kipup"] = 49 / 30,
}

local vector_zero = Vector(0, 0, 0)
local vector_up = Vector(0, 0, 1)
local angle_zero = Angle(0, 0, 0)

local function IsInWorld(pos)
	if not pos then return false end
	if util.IsInWorld then return util.IsInWorld(pos) end
	return pos.z > -16000
end

-- Nearest ancestor with a real physics object, plus its physical-bone index
-- and bone. Used to keep the fallback animator's parent/child lengths fixed.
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

local function GetBonePosAng(ent, bone)
	if not IsValid(ent) or not bone or bone < 0 then return end

	-- Animation-only models can have a valid skeleton but an empty server
	-- bone-position cache, making GetBonePosition return nil. The matrix from
	-- SetupBones is reliable on both the animation ghost and the ragdoll.
	local pos, ang
	if ent.GetBoneMatrix then
		local mat = ent:GetBoneMatrix(bone)
		if mat then
			pos, ang = mat:GetTranslation(), mat:GetAngles()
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

local function GetSequenceDuration(ent, seq)
	local ok, duration = pcall(ent.SequenceDuration, ent, seq)
	if ok and isnumber(duration) and duration > 0 then return duration end

	ok, duration = pcall(ent.SequenceDuration, ent)
	if ok and isnumber(duration) and duration > 0 then return duration end

	return 0
end

function ENT:Initialize()
	self:SetMoveType(MOVETYPE_NONE)
	self:SetSolid(SOLID_NONE)
	self:SetNotSolid(true)
	self:SetNoDraw(true)
	self:DrawShadow(false)
	self:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
end

function ENT:Setup(rag, ply, seq, opts)
	opts = opts or {}
	if not IsValid(rag) then return false end

	local seqId = self:LookupSequence(seq)
	if (not seqId or seqId < 0) and string.sub(seq, 1, 1) ~= "@" then
		seqId = self:LookupSequence("@" .. seq)
	end
	if not seqId or seqId < 0 then return false end

	local pelvisBone = self:LookupBone(PELVIS_BONE)
	local headBone = self:LookupBone(HEAD_BONE)
	if not pelvisBone or pelvisBone < 0 or not headBone or headBone < 0 then return false end

	self.Rag = rag
	if rag.SetSaveValue then pcall(rag.SetSaveValue, rag, "m_ragdoll.allowStretch", false) end
	self.Player = IsValid(ply) and ply or (IsValid(rag.ply) and rag.ply) or hg.RagdollOwner(rag)
	self.Seq = seq
	self.SeqId = seqId
	self.Opts = opts
	self.Disrupt = 0
	self.Rate = math.max(tonumber(opts.rate) or 1, 0.05)
	local engineDuration = GetSequenceDuration(self, seqId)
	local knownDuration = SEQUENCE_DURATIONS[seq]
	-- Prefer the engine's own animation clock (it may be the 40 fps 3/4
	-- length); only use the 30 fps source length as a sanity fallback.
	if knownDuration and (not engineDuration or engineDuration < knownDuration * 0.35) then
		engineDuration = knownDuration
	end
	self.SeqDuration = engineDuration or knownDuration or 1
	if not self.SeqDuration or self.SeqDuration <= 0.05 then
		self.SeqDuration = 1
	end
	self.Duration = math.max(self.SeqDuration / self.Rate, 0.1)
	self.StartTime = CurTime()
	self:SetNWFloat("GetupStart", self.StartTime)
	self:SetNWFloat("GetupDuration", self.Duration)
	self.FinishAt = nil
	self.Finishing = false
	self.Ended = false
	self.FirstFrame = true
	self.Wobble = tonumber(opts.wobble) or 0
	self.WobbleFunc = opts.wobbleFunc
	self.FailCycle = tonumber(opts.failCycle)
	self.CheckVoid = opts.checkVoid and true or false
	self.PelvisBone = pelvisBone
	self.HeadBone = headBone
	self.PhysMap = {}
	self.StartPose = {}

	self:ResetSequence(seqId)
	self:SetCycle(0)
	-- FrameAdvance must have a non-zero playback rate or the server can
	-- reuse the same cached bone pose every tick. We still drive the cycle
	-- manually; the tiny advance only invalidates the bone cache.
	if self.SetPlaybackRate then self:SetPlaybackRate(1) end
	self:SetNWFloat("GetupCycle", 0)
	self:SetPos(opts.pos or rag:GetPos())
	self:SetAngles(opts.angles or angle_zero)
	self:SetSolid(SOLID_NONE)
	self:SetNotSolid(true)
	self:SetNoDraw(true)
	self:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)

	local function AddPhysEntry(i, ghostBone)
		local phys = rag:GetPhysicsObjectNum(i)
		local bone = rag:TranslatePhysBoneToBone(i)
		if not IsValid(phys) or not bone or bone < 0 or not ghostBone or ghostBone < 0 then return end

		local parentPhys, parentPhysNum, parentBone = ParentPhysicsInfo(rag, bone)
		local parentGhost
		if parentBone then
			local parentName = rag:GetBoneName(parentBone)
			parentGhost = parentName and self:LookupBone(parentName) or nil
		end

		local startPos = phys:GetPos()
		local startAng = phys:GetAngles()
		local startDir
		if IsValid(parentPhys) then
			local d = startPos - parentPhys:GetPos()
			if d:LengthSqr() > 0.0001 then startDir = d:GetNormalized() end
		end

		local length
		if IsValid(parentPhys) then
			-- Prefer the true rest length of a direct joint, so an
			-- already-stretched lying pose cannot be baked into the getup.
			-- BoneLength(bone) is the distance from this bone to its parent.
			local direct = rag.GetBoneParent and rag:GetBoneParent(bone) == parentBone
			if direct then
				local rest
				local source = self.Player
				if IsValid(source) and source.BoneLength then
					local srcBone = source:LookupBone(rag:GetBoneName(bone))
					if srcBone and srcBone >= 0 then
						rest = source:BoneLength(srcBone)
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

		self.PhysMap[#self.PhysMap + 1] = {
			phys = i,
			ghost = ghostBone,
			parentPhys = parentPhysNum,
			parentGhost = parentGhost,
			length = length,
			depth = depth,
			startDir = startDir,
		}
		self.StartPose[i] = { pos = startPos, ang = startAng, dir = startDir }

		-- The animation is applied by teleporting the bones every tick.
		-- Keep them awake so collisions and damage still work.
		phys:Wake()
	end

	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		local bone = rag:TranslatePhysBoneToBone(i)

		if IsValid(phys) and bone and bone >= 0 then
			local ghostBone = self:LookupBone(rag:GetBoneName(bone))
			local boneCached = true
			if ghostBone and ghostBone >= 0 and self.BoneHasFlag then
				-- The ghost model has no hitboxes/bodyparts; only bones that are
				-- needed by attachments are present in the server bone cache.
				-- Fingers/toes are not, and reading them would return the entity
				-- origin and yank those ragdoll bones to world zero.
				boneCached = self:BoneHasFlag(ghostBone, BONE_USED_BY_ATTACHMENT)
				if not boneCached and BONE_USED_BY_HITBOX then
					boneCached = self:BoneHasFlag(ghostBone, BONE_USED_BY_HITBOX)
				end
			elseif ghostBone and ghostBone >= 0 then
				local boneName = rag:GetBoneName(bone) or ""
				if boneName:find("Finger", 1, true) or boneName:find("Toe", 1, true) or boneName == "sword_grip" then
					boneCached = false
				end
			end
			if ghostBone and ghostBone >= 0 and boneCached then
				AddPhysEntry(i, ghostBone)
			end
		end
	end

	-- Some animation-only models do not expose attachment/hitbox bone flags
	-- to the server, which used to leave PhysMap empty and made every getup
	-- fall straight through to the instant stand-up. Fall back to every
	-- matching major bone name.
	if #self.PhysMap == 0 then
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local phys = rag:GetPhysicsObjectNum(i)
			local bone = rag:TranslatePhysBoneToBone(i)
			local boneName = bone and bone >= 0 and rag:GetBoneName(bone)
			local ghostBone = boneName and self:LookupBone(boneName)

			if IsValid(phys) and ghostBone and ghostBone >= 0
				and not boneName:find("Finger", 1, true)
				and not boneName:find("Toe", 1, true)
				and boneName ~= "sword_grip" then
				AddPhysEntry(i, ghostBone)
			end
		end
	end

	if #self.PhysMap == 0 then return false end

	table.sort(self.PhysMap, function(a, b)
		if a.depth == b.depth then return a.phys < b.phys end
		return a.depth < b.depth
	end)

	self:NextThink(CurTime())
	return true
end

function ENT:GetWobbleAmount()
	local amount = self.Wobble or 0

	if self.WobbleFunc then
		local ok, value = pcall(self.WobbleFunc)
		if ok and tonumber(value) then amount = value end
	end

	return math.Clamp(amount, 0, 1)
end

function ENT:RestoreRagdoll()
	local rag = self.Rag
	if not IsValid(rag) then return end

	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then
			phys:Wake()
			phys:EnableMotion(true)
		end
	end

	if rag.AnimModule == self then rag.AnimModule = nil end
end

function ENT:End(cancelled)
	if self.Ended then return end
	self.Ended = true

	local rag = self.Rag
	local opts = self.Opts or {}

	self:RestoreRagdoll()

	if IsValid(rag) and rag.SetupBones then pcall(rag.SetupBones, rag) end

	if cancelled and IsValid(rag) then
		local pelvis = rag:GetPhysicsObjectNum(0)
		if IsValid(pelvis) then
			pelvis:ApplyForceCenter(Vector(math.Rand(-120, 120), math.Rand(-120, 120), math.Rand(20, 90)))
		end
	end

	self:Remove()

	if cancelled then
		if opts.onFail then opts.onFail(self, rag) end
	else
		if opts.onFinish then opts.onFinish(self, rag) end
	end
end

function ENT:Fail(reason)
	if self.Ended then return end
	self:End(true)
end

function ENT:OnRemove()
	if self.Ended then return end
	self.Ended = true

	local rag = self.Rag
	self:RestoreRagdoll()

	local opts = self.Opts
	if opts and opts.onFail then opts.onFail(self, rag) end
end

function ENT:Think()
	if self.Ended then return false end

	local rag = self.Rag
	local ply = self.Player
	if not IsValid(rag) or not IsValid(ply) or not ply:Alive() or ply.FakeRagdoll ~= rag then
		self:End(true)
		return false
	end

	if rag.SetSaveValue and CurTime() >= (self.NextStretchFix or 0) then
		self.NextStretchFix = CurTime() + 1
		pcall(rag.SetSaveValue, rag, "m_ragdoll.allowStretch", false)
	end

	-- A hit has flagged this player as knocked down. Stop the animation
	-- immediately instead of letting it finish and stand them back up.
	if (ply.GetupKnockdownUntil or 0) > CurTime() then
		self:End(true)
		return false
	end

	if (self.Disrupt or 0) >= DISRUPT_MAX then
		self:Fail("disrupted")
		return false
	end

	local now = CurTime()
	local cycle

	if self.Finishing then
		cycle = 1
	else
		cycle = math.Clamp((now - self.StartTime) / self.Duration, 0, 1)

		if self.FailCycle and cycle >= self.FailCycle then
			self:Fail("failed mid-animation")
			return false
		end
	end

	self:SetCycle(math.min(cycle, 0.999))
	self:SetNWFloat("GetupCycle", math.min(cycle, 0.999))
	if self.FrameAdvance then pcall(self.FrameAdvance, self, 0.001) end
	if self.InvalidateBoneCache then pcall(self.InvalidateBoneCache, self) end
	if self.SetupBones then pcall(self.SetupBones, self) end

	local pelvisPos = GetBonePosAng(self, self.PelvisBone)
	local headPos = GetBonePosAng(self, self.HeadBone)
	if not pelvisPos or not headPos or pelvisPos:DistToSqr(headPos) < 16 then
		self:End(true)
		return false
	end

	if self.CheckVoid and (not IsInWorld(pelvisPos) or not IsInWorld(headPos)) then
		self:Fail("void")
		return false
	end

	local wobble = self:GetWobbleAmount()
	local wobbleAng = angle_zero
	local wobbleOffset = vector_zero

	if wobble > 0 then
		local t = now * 3.2
		wobbleAng = Angle(
			math.sin(t * 1.7 + 0.6) * wobble * WOBBLE_ROT,
			math.sin(t * 1.1 + 1.4) * wobble * WOBBLE_ROT * 0.45,
			math.cos(t * 1.3 + 0.2) * wobble * WOBBLE_ROT
		)
		wobbleOffset = self:GetRight() * (math.sin(t * 1.9) * wobble * WOBBLE_MOVE)
			+ self:GetForward() * (math.cos(t * 1.4) * wobble * WOBBLE_MOVE)
			+ vector_up * (math.sin(t * 2.3) * wobble * 1.2)
	end

	local blend = math.Clamp((now - self.StartTime) / BLEND_TIME, 0, 1)
	blend = blend * blend * (3 - 2 * blend)

	for _, entry in ipairs(self.PhysMap) do
		local phys = rag:GetPhysicsObjectNum(entry.phys)
		local ghostPos, ghostAng = GetBonePosAng(self, entry.ghost)

		if IsValid(phys) and ghostPos and ghostAng then
			local startPose = self.StartPose[entry.phys]
			local target
			local ghostParentPos = entry.parentGhost and GetBonePosAng(self, entry.parentGhost)
			local parentPhys = entry.parentPhys and rag:GetPhysicsObjectNum(entry.parentPhys)
			local length = entry.length

			if IsValid(parentPhys) and length then
				-- Keep the child attached to the parent's *actual* position.
				-- The parent was teleported earlier in this loop, so the joint
				-- distance is exact even while the animation starts.
				local parentPos = parentPhys:GetPos()
				local dir = ghostPos - (ghostParentPos or parentPos)
				if dir:LengthSqr() < 0.0001 and startPose then dir = startPose.dir end
				if dir and dir:LengthSqr() > 0.0001 then
					dir = dir:GetNormalized()
					if blend < 1 and startPose and startPose.dir then
						local mixed = startPose.dir * (1 - blend) + dir * blend
						if mixed:LengthSqr() > 0.0001 then
							dir = mixed:GetNormalized()
						end
					end
					target = parentPos + dir * length
				end
			end

			if not target then
				target = ghostPos
				if startPose and blend < 1 then
					target = LerpVector(blend, startPose.pos, ghostPos)
				end
			end

			target = target + wobbleOffset
			local ang = ghostAng + wobbleAng
			if startPose and blend < 1 then
				ang = LerpAngle(blend, startPose.ang, ang)
			end

			phys:Wake()
			phys:SetPos(target)
			phys:SetAngles(ang)
			phys:SetVelocity(vector_zero)
			phys:SetAngleVelocity(vector_zero)
		end
	end

	self.FirstFrame = false

	if not self.Finishing and cycle >= 1 then
		self.Finishing = true
		self.FinishAt = now + FINISH_HOLD
	end

	if self.Finishing and now >= (self.FinishAt or 0) then
		self:End(false)
		return false
	end

	self:NextThink(CurTime())
	return true
end

print("[getup] hg animator v2 loaded")
