AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")

-- Invisible animator: plays a WWE sequence (okd_anim.mdl, merged into the
-- player model by DynaBase) and pulls every ragdoll physics bone towards the
-- matching animated bone with shadow control, as in the original z_wwe
-- package. Physics still resolves collisions, so bodies do not clip through
-- walls or each other.

local SHADOW = {
	secondstoarrive = 0.01,
	maxangular = 400,
	maxangulardamp = 200,
	maxspeed = 100,
	maxspeeddamp = 45,
	teleportdistance = 0,
}

-- Height drop (units) below the start point that counts as "over a void".
local FALL_DROP = 24
local FALL_GRACE = 0.15

local function VoidFilter(ent)
	if not IsValid(ent) then return false end
	return not ent:IsPlayer() and ent:GetClass() ~= "prop_ragdoll"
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
	self.CycleEnd = 1
end

-- Returns true on success. On failure the caller removes the entity.
function ENT:Setup(rag, model, seq, opts)
	opts = opts or {}
	if not IsValid(rag) or not isstring(seq) then return false end

	if model then self:SetModel(model) end

	local seqId = self:LookupSequence(seq)
	if not seqId or seqId < 0 then return false end

	local seqDur = 0
	if WWE and WWE.GetSequence then
		local _, d = WWE.GetSequence(self, seq)
		seqDur = d or 0
	end
	if seqDur <= 0 then seqDur = self:SequenceDuration(seqId) or 0 end
	if seqDur <= 0.05 then return false end

	self.Ragdoll = rag
	self.Seq = seq
	self.SeqDuration = seqDur
	self.Rate = math.max(tonumber(opts.rate) or 1, 0.05)
	self.CycleEnd = math.Clamp(tonumber(opts.cycleEnd) or 1, 0.01, 1)
	self.FinishFunc = opts.onFinish
	-- optional: startAt = begin this many seconds into the sequence,
	-- blend = ease the body from where it lies into the pose over this long
	self.StartTime = CurTime() - math.max(tonumber(opts.startAt) or 0, 0) / self.Rate
	self.BlendStart = CurTime()
	self.Blend = math.max(tonumber(opts.blend) or 0, 0)
	self.Delta = CurTime()

	self:SetPos(opts.pos or rag:GetPos())
	self:SetAngles(opts.angles or rag:GetAngles())
	self.GroundZ = self:GetPos().z

	self:ResetSequence(seqId)
	self:SetCycle(math.Clamp((CurTime() - self.StartTime) * self.Rate / seqDur, 0, 0.999))
	self:SetPlaybackRate(1)

	-- Map each physics object to the animator's bone once, instead of doing
	-- two name lookups per bone every tick.
	self.PhysMap = {}
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		local ragBone = rag:TranslatePhysBoneToBone(i)
		local name = ragBone and ragBone >= 0 and rag:GetBoneName(ragBone)
		local bone = name and self:LookupBone(name)
		if IsValid(phys) and bone and bone >= 0 then
			phys:EnableMotion(true)
			phys:Wake()
			self.PhysMap[#self.PhysMap + 1] = { phys = i, bone = bone, from = phys:GetPos() }
		end
	end

	if #self.PhysMap == 0 then return false end

	self:NextThink(CurTime())
	return true
end

function ENT:RefreshBones()
	if self.InvalidateBoneCache then self:InvalidateBoneCache() end
	if self.SetupBones then self:SetupBones() end
end

function ENT:DriveRagdoll(rag, dt)
	local ease = 1
	if (self.Blend or 0) > 0 then
		ease = math.Clamp((CurTime() - self.BlendStart) / self.Blend, 0, 1)
		ease = ease * ease * (3 - 2 * ease)
	end
	for _, entry in ipairs(self.PhysMap) do
		local phys = rag:GetPhysicsObjectNum(entry.phys)
		if not IsValid(phys) then continue end

		local pos, ang = self:GetBonePosition(entry.bone)
		if not pos then continue end
		if ease < 1 and entry.from then pos = LerpVector(ease, entry.from, pos) end

		-- Do not drag a limb through world geometry.
		local tr = util.TraceLine({
			start = phys:GetPos(),
			endpos = pos,
			filter = { self, rag },
			mask = MASK_SOLID_BRUSHONLY,
		})
		if tr.Hit then continue end

		phys:Wake()
		phys:ComputeShadowControl({
			secondstoarrive = SHADOW.secondstoarrive,
			pos = pos,
			angle = ang,
			maxangular = SHADOW.maxangular,
			maxangulardamp = SHADOW.maxangulardamp,
			maxspeed = SHADOW.maxspeed,
			maxspeeddamp = SHADOW.maxspeeddamp,
			teleportdistance = SHADOW.teleportdistance,
			deltatime = dt,
		})
	end
end

function ENT:OverVoid()
	local bone = self:LookupBone("ValveBiped.Bip01_Pelvis") or 0
	local bp = self:GetBonePosition(bone)
	if not bp then return false end

	local tr = util.TraceLine({
		start = Vector(bp.x, bp.y, self.GroundZ + 24),
		endpos = Vector(bp.x, bp.y, self.GroundZ - FALL_DROP),
		mask = MASK_SOLID,
		filter = VoidFilter,
	})
	return not tr.Hit
end

function ENT:Think()
	local rag = self.Ragdoll
	if not IsValid(rag) or not self.PhysMap then self:Remove() return end

	local now = CurTime()
	local cycle = math.Clamp((now - self.StartTime) * self.Rate / self.SeqDuration, 0, 1)
	self:SetCycle(math.min(cycle, 0.999))
	self:RefreshBones()

	if self:OverVoid() then
		self.VoidSince = self.VoidSince or now
		if now - self.VoidSince > FALL_GRACE then self:Remove() return end
	else
		self.VoidSince = nil
	end

	local dt = math.max(now - self.Delta, engine.TickInterval())
	self:DriveRagdoll(rag, dt)
	self.Delta = now

	if cycle >= self.CycleEnd then
		local finish = self.FinishFunc
		self.FinishFunc = nil
		if isfunction(finish) then finish(self, rag) end
		self:Remove()
		return
	end

	self:NextThink(now)
	return true
end

function ENT:OnRemove()
	local rag = self.Ragdoll
	if IsValid(rag) and rag.AnimModule == self then rag.AnimModule = nil end
end
