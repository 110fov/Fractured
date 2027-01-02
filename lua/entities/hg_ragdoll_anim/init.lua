AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local PELVIS_BONE = "ValveBiped.Bip01_Pelvis"
local HEAD_BONE = "ValveBiped.Bip01_Head1"

local BLEND_MIN, BLEND_MAX = 0.4, 0.95 -- seconds from how the body lies into the clip, by how far off it is
local BLEND_CREEP = 0.25     -- the clip only creeps while the body gathers itself
local PULL_SLACK = 24        -- units a hand may hang back before it counts as pulling
local PULL_LEAN = 13         -- degrees the back gives way to a pull
local HEAD_HULL = Vector(4, 4, 4)
local CHEST_HULL = Vector(6, 6, 6)
local FINISH_HOLD = 0.08
local WOBBLE_ROT = 3.5
local WOBBLE_MOVE = 2.5
local DISRUPT_MAX = 25       -- same number as in fake/sv_getup.lua
local DISRUPT_DECAY = 10     -- forgotten per second
local FLOOR_SPEED = 90       -- how fast the body follows a step up or down
local AIM_IN, AIM_OUT = 0.3, 0.4 -- seconds: arms going to the gun and back
local HEAD_TURN = 70         -- degrees the head may leave the animation to aim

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

local function GetBonePosAng(ent, bone)
	if not IsValid(ent) or not bone or bone < 0 then return end

	local pos, ang = ent:GetBonePosition(bone)
	if not pos then return end

	-- GetBonePosition can silently fall back to the entity origin when the
	-- server bone cache is not ready. GetBoneMatrix is the reliable fallback.
	local entPos = ent:GetPos()
	if entPos and pos:IsEqualTol(entPos, 0.01) and ent.GetBoneMatrix then
		local mat = ent:GetBoneMatrix(bone)
		if mat then
			pos = mat:GetTranslation()
			ang = mat:GetAngles()
		end
	end

	return pos, ang
end

-- turn a toward b by w: one turn about one axis, the short way round. Scaling
-- pitch, yaw and roll each on its own is something else as soon as the turn is a
-- large one: the part then swings round through poses that lie on no way between
-- the two, which is what wrung bodies like a towel when they got up.
local delta = Matrix()
local function BlendAngle(w, a, b)
	if w <= 0 then return a end
	if w >= 1 then return b end
	local _, d = WorldToLocal(vector_zero, b, vector_zero, a)
	delta:Identity()
	delta:SetAngles(d)
	local xx, yy, zz = delta:GetField(1, 1), delta:GetField(2, 2), delta:GetField(3, 3)
	local turn = math.acos(math.Clamp((xx + yy + zz - 1) / 2, -1, 1))
	if turn < 0.0005 then return b end
	local axis = Vector(delta:GetField(3, 2) - delta:GetField(2, 3), delta:GetField(1, 3) - delta:GetField(3, 1),
		delta:GetField(2, 1) - delta:GetField(1, 2))
	if axis:LengthSqr() < 1e-5 then
		-- half a turn: that difference is nothing then, the axis is in the diagonal
		local xy, xz, yz = delta:GetField(1, 2), delta:GetField(1, 3), delta:GetField(2, 3)
		if xx >= yy and xx >= zz then axis = Vector(xx + 1, xy, xz)
		elseif yy >= zz then axis = Vector(xy, yy + 1, yz)
		else axis = Vector(xz, yz, zz + 1) end
	end
	axis:Normalize()
	local step = Angle(0, 0, 0)
	step:RotateAroundAxis(axis, math.deg(turn) * w)
	local _, r = LocalToWorld(vector_zero, step, vector_zero, a)
	return r
end
local function Smooth(x)
	x = math.Clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- What the body can't stand up through: the map, anything frozen or heavy, and
-- people. Light things get pushed out of the way.
local HEAVY = 45
local function ObstacleFilter(rag, ply)
	return function(ent)
		if ent == rag or ent == ply or ent:IsRagdoll() then return false end
		if ent:IsPlayer() then return ent:Alive() and not IsValid(ent.FakeRagdoll) end
		local phys = ent:GetPhysicsObject()
		if IsValid(phys) and phys:IsMotionEnabled() and phys:GetMass() < HEAVY then return false end
		return true
	end
end

local function BodyFilter(rag, ply)
	return function(ent)
		return ent ~= rag and ent ~= ply and not ent:IsPlayer() and not ent:IsRagdoll()
	end
end

-- the floor under a point (nil: nothing there)
function hg.GetupFloor(pos, rag, ply)
	local tr = util.TraceHull({
		start = pos + Vector(0, 0, 24),
		endpos = pos - Vector(0, 0, 90),
		mins = Vector(-4, -4, 0), maxs = Vector(4, 4, 2),
		filter = BodyFilter(rag, ply),
		mask = MASK_PLAYERSOLID,
	})
	if tr.StartSolid then
		-- the pelvis is under a table or half in a wall: a thin line instead
		tr = util.TraceLine({ start = pos + Vector(0, 0, 2), endpos = pos - Vector(0, 0, 90),
			filter = BodyFilter(rag, ply), mask = MASK_PLAYERSOLID })
	end
	if tr.Hit and not tr.StartSolid and tr.HitNormal.z > 0.45 then return tr.HitPos.z end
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

	-- a move worked out part by part (homigrad/fake/sv_getup_pose.lua) instead of a clip
	local play = opts.play
	local seqId = play and 0 or self:LookupSequence(seq)
	if (not seqId or seqId < 0) and string.sub(seq, 1, 1) ~= "@" then
		seqId = self:LookupSequence("@" .. seq)
	end
	if not seqId or seqId < 0 then return false end

	local pelvisBone = play and 0 or self:LookupBone(PELVIS_BONE)
	local headBone = play and 0 or self:LookupBone(HEAD_BONE)
	if not pelvisBone or pelvisBone < 0 or not headBone or headBone < 0 then return false end

	self.Rag = rag
	self.Player = IsValid(ply) and ply or (IsValid(rag.ply) and rag.ply) or hg.RagdollOwner(rag)
	self.Seq = seq
	self.SeqId = seqId
	self.Opts = opts
	self.Disrupt = 0
	self.Rate = math.max(tonumber(opts.rate) or 1, 0.05)
	self.Play = play
	self.SeqDuration = play and play.def.len or SEQUENCE_DURATIONS[seq] or GetSequenceDuration(self, seqId)
	if not self.SeqDuration or self.SeqDuration <= 0.05 then
		self.SeqDuration = 1
	end
	self.Duration = math.max(self.SeqDuration / self.Rate, 0.1)
	self.StartTime = CurTime()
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

	if not play then self:ResetSequence(seqId) end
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

	if play then
		for _, part in pairs(play.body.parts) do
			self.PhysMap[#self.PhysMap + 1] = { phys = part.id }
			self.StartPose[part.id] = { pos = part.phys:GetPos(), ang = part.phys:GetAngles() }
			part.phys:Wake()
		end
	end
	for i = 0, play and -1 or rag:GetPhysicsObjectCount() - 1 do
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
				self.PhysMap[#self.PhysMap + 1] = { phys = i, ghost = ghostBone }
				self.StartPose[i] = { pos = phys:GetPos(), ang = phys:GetAngles() }

				-- The animation is applied by teleporting the bones every tick.
				-- Keep them awake so collisions and damage still work.
				phys:Wake()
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
				self.PhysMap[#self.PhysMap + 1] = { phys = i, ghost = ghostBone }
				self.StartPose[i] = { pos = phys:GetPos(), ang = phys:GetAngles() }
				phys:Wake()
			end
		end
	end

	if #self.PhysMap == 0 then return false end

	-- Which physics bone hangs off which, and where on it: the blend into the
	-- clip turns the joints and puts every part back on its parent, so no limb
	-- gets shorter or longer on the way (moving the parts straight did that).
	local mapped = {}
	for _, entry in ipairs(self.PhysMap) do mapped[entry.phys] = true end
	self.Chain, self.ParentOf = {}, {}
	for _, entry in ipairs(self.PhysMap) do
		local walk, parent = rag:GetBoneParent(rag:TranslatePhysBoneToBone(entry.phys)), nil
		while walk and walk >= 0 do
			local num = rag:TranslateBoneToPhysBone(walk)
			if num and num >= 0 and num ~= entry.phys and mapped[num] and rag:TranslatePhysBoneToBone(num) == walk then parent = num break end
			walk = rag:GetBoneParent(walk)
		end
		if parent then
			self.ParentOf[entry.phys] = parent
			local a, b = self.StartPose[entry.phys], self.StartPose[parent]
			a.off, a.rel = WorldToLocal(a.pos, a.ang, b.pos, b.ang)
			local name = rag:GetBoneName(rag:TranslatePhysBoneToBone(entry.phys)) or ""
			a.limb = (name:find("Forearm", 1, true) or name:find("Hand", 1, true) or name:find("Calf", 1, true) or name:find("Foot", 1, true)) ~= nil
		end
	end
	local function Depth(num)
		local d, at = 0, num
		while self.ParentOf[at] and d < 32 do d, at = d + 1, self.ParentOf[at] end
		return d
	end
	for _, entry in ipairs(self.PhysMap) do self.Chain[#self.Chain + 1] = { entry.phys, Depth(entry.phys) } end
	table.sort(self.Chain, function(a, b) return a[2] < b[2] end)

	-- the further the body lies from the clip's first frame, the longer it
	-- takes to gather itself
	pcall(self.SetupBones, self)
	local off, count = 0, 0
	local first = play and self:PlayPose(0, 0)
	for _, entry in ipairs(self.PhysMap) do
		local ang
		if play then ang = first[entry.phys] and first[entry.phys].ang else ang = select(2, GetBonePosAng(self, entry.ghost)) end
		local start = self.StartPose[entry.phys]
		if ang and start then
			off = off + math.deg(math.acos(math.Clamp(ang:Forward():Dot(start.ang:Forward()), -1, 1)))
			count = count + 1
		end
	end
	-- shorter or longer legs than the clip's: the hips ride that much lower or higher
	self.LegScale = 1
	local own, clip = 0, 0
	for _, entry in ipairs(play and {} or self.PhysMap) do
		local name = rag:GetBoneName(rag:TranslatePhysBoneToBone(entry.phys)) or ""
		local start = self.StartPose[entry.phys]
		if start.off and (name:find("Calf", 1, true) or name:find("Foot", 1, true)) then
			local parent = self.ParentOf[entry.phys]
			for _, other in ipairs(self.PhysMap) do
				if other.phys == parent then
					local a, b = GetBonePosAng(self, entry.ghost), GetBonePosAng(self, other.ghost)
					if a and b then own, clip = own + start.off:Length(), clip + a:Distance(b) end
				end
			end
		end
	end
	if own > 20 and clip > 20 then self.LegScale = math.Clamp(own / clip, 0.85, 1.15) end

	-- (somebody in a hurry does not gather themselves for long)
	local hurry = math.Clamp(opts.hurry or 0, 0, 1)
	self.BlendTime = Lerp(math.Clamp(off / math.max(count, 1) / 75, 0, 1), BLEND_MIN, BLEND_MAX) * (1 - 0.45 * hurry)
	self.Creep = BLEND_CREEP + 0.25 * hurry
	-- the ramp from a creep to full speed costs this much
	self.TotalTime = self.Duration + self.BlendTime * (1 - self.Creep) * 0.5
	self.Clock = 0
	self.Pull = 0
	self.Lean = Vector(0, 0, 0)

	-- the arms, for aiming a gun on the way up
	self.Arms = {}
	for side, names in pairs({ R = { 2, 6, 7 }, L = { 3, 4, 5 } }) do
		local arm = {}
		for i, num in ipairs(names) do
			local real = hg.realPhysNum and hg.realPhysNum(rag, num)
			if real and real > 0 and IsValid(rag:GetPhysicsObjectNum(real)) then arm[i] = real end
		end
		if arm[1] and arm[2] and arm[3] then
			local a = rag:GetPhysicsObjectNum(arm[1]):GetPos()
			local b = rag:GetPhysicsObjectNum(arm[2]):GetPos()
			local c = rag:GetPhysicsObjectNum(arm[3]):GetPos()
			arm.len1, arm.len2 = math.Clamp(a:Distance(b), 8, 16), math.Clamp(b:Distance(c), 8, 16)
			self.Arms[side] = arm
		end
	end
	self.HeadPhys = hg.realPhysNum and hg.realPhysNum(rag, 10)
	self.AimW = 0

	self.LastThink = CurTime()
	self.Shift = Vector(0, 0, 0)
	self.FloorZ = self:GetPos().z

	self:NextThink(CurTime())
	return true
end

-- the pose of a move t seconds into it: [phys] = { pos, ang }, where the hips and the head are
function ENT:PlayPose(t, shake)
	local play = self.Play
	local pos, ang = hg.GetupMoves.Pose(play, t, self:GetPos() + (self.Shift or vector_zero), self:GetAngles().y, shake, true)
	local pose = {}
	for key, part in pairs(play.body.parts) do
		if ang[key] then pose[part.id] = { pos = pos[key], ang = ang[key] } end
	end
	return pose, pos.pelvis, pos.head
end

-- Holding E with a gun out: the arms leave the animation and aim, the legs and
-- the back go on getting up. Fully placed (no forces), so it cannot shake.
-- broken limbs are not part of the animation: from the elbow or the knee on they hang off
-- the body, swing and are dragged along
local BROKEN = { larm = { "L_Forearm", "L_Hand" }, rarm = { "R_Forearm", "R_Hand" }, lleg = { "L_Calf", "L_Foot" }, rleg = { "R_Calf", "R_Foot" } }
function ENT:LimpArms(rag)
	local out = {}
	if rag.hg_floppy_bones and hg.IsFloppyPhys then
		for _, arm in pairs(self.Arms or {}) do
			for i = 1, 3 do
				if i > 1 and hg.IsFloppyPhys(rag, arm[i], true) then out[arm[i]] = true end
			end
		end
	end
	local org = IsValid(self.Player) and self.Player.organism or rag.organism
	for limb, names in pairs(org and BROKEN or {}) do
		if (org[limb] or 0) >= 1 and not org[limb .. "amputated"] then
			for _, name in ipairs(names) do
				local b = rag:LookupBone("ValveBiped.Bip01_" .. name)
				local num = b and rag:TranslateBoneToPhysBone(b)
				if num and num > 0 and rag:TranslatePhysBoneToBone(num) == b then out[num] = true end
			end
		end
	end
	return out
end

function ENT:WantsAim(ply)
	if not ply:KeyDown(IN_USE) or ply.GetupRaising then return false end
	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) or not ishgweapon or not ishgweapon(wep) then return false end
	local org = ply.organism
	if org and (org.otrub or org.canmove == false or org.rarmamputated or (org.rarm or 0) >= 1) then return false end
	return true
end

function ENT:AimPose(ply, pose)
	local w = Smooth(self.AimW)
	if w <= 0 then return end
	local eye = ply:EyeAngles()
	eye.r = 0
	local org = ply.organism

	local head = self.HeadPhys and pose[self.HeadPhys]
	if head then
		local want = Angle(eye)
		want:RotateAroundAxis(want:Forward(), 90)
		want:RotateAroundAxis(want:Up(), 90)
		local turn = math.deg(math.acos(math.Clamp(want:Right():Dot(head.ang:Right()), -1, 1)))
		head.ang = BlendAngle(w * math.min(1, HEAD_TURN / math.max(turn, 1)), head.ang, want)
	end

	for side, arm in pairs(self.Arms) do
		local up = pose[arm[1]]
		if up and not (org and org[(side == "R" and "r" or "l") .. "armamputated"]) then
			local a = Angle(eye)
			local hand
			if side == "R" then
				a:RotateAroundAxis(eye:Up(), -10)
				a:RotateAroundAxis(eye:Right(), 10)
				a:RotateAroundAxis(eye:Forward(), -90)
				hand = Angle(a)
				hand:RotateAroundAxis(hand:Forward(), 135)
				hand:RotateAroundAxis(hand:Up(), 1)
				hand:RotateAroundAxis(hand:Forward(), 120)
			else
				a:RotateAroundAxis(eye:Right(), -20)
				a:RotateAroundAxis(eye:Up(), 20)
				a:RotateAroundAxis(eye:Forward(), -45)
				hand = Angle(a)
				hand:RotateAroundAxis(hand:Forward(), 135)
				hand:RotateAroundAxis(hand:Up(), 20)
			end

			-- bone by bone from the shoulder: the lengths always hold
			local fore = pose[arm[2]] or { pos = up.pos + up.ang:Forward() * arm.len1, ang = up.ang }
			local wrist = pose[arm[3]] or { pos = fore.pos + fore.ang:Forward() * arm.len2, ang = fore.ang }
			up.ang = BlendAngle(w, up.ang, a)
			fore.ang = BlendAngle(w, fore.ang, a)
			wrist.ang = BlendAngle(w, wrist.ang, hand)
			local elbow = up.pos + up.ang:Forward() * arm.len1
			fore.pos = LerpVector(math.min(w * 4, 1), fore.pos, elbow)
			wrist.pos = LerpVector(math.min(w * 4, 1), wrist.pos, elbow + fore.ang:Forward() * arm.len2)
			pose[arm[2]], pose[arm[3]] = fore, wrist
		end
	end
end

-- turned so that it points along `to`, the short way, without twisting
local function PointAlong(ang, to)
	local from = ang:Forward()
	local axis = from:Cross(to)
	local out = Angle(ang)
	if axis:LengthSqr() < 1e-6 then return out end
	local by = math.deg(math.acos(math.Clamp(from:Dot(to), -1, 1)))
	axis:Normalize()
	out:RotateAroundAxis(axis, by)
	return out
end

-- Something in reach of an arm: the hand comes to lie on it, as it does against a
-- wall while stumbling, instead of going through. The arm finds its own way; it
-- never brings the body down, that is for the head and the chest (RunsInto).
local ARM_HULL = Vector(1.6, 1.6, 1.6)
local HAND_LEN = 5
local ARM_IN, ARM_OUT = 9, 5
function ENT:ArmContact(rag, ply, pose, dt)
	if not self.ArmFilter then self.ArmFilter = ObstacleFilter(rag, ply) end
	local low = (self.FloorZ or 0) + 4
	for _, arm in pairs(self.Arms) do
		local up, fore, hand = pose[arm[1]], pose[arm[2]], pose[arm[3]]
		if not (up and fore and hand) then continue end
		local shoulder, elbow, wrist = up.pos, fore.pos, hand.pos
		local tip = wrist + hand.ang:Forward() * HAND_LEN

		local hit
		if self.AimW < 0.1 then
			for i = 1, 2 do
				local from, to = i == 1 and shoulder or elbow, i == 1 and elbow or tip
				local tr = util.TraceHull({ start = from, endpos = to, mins = -ARM_HULL, maxs = ARM_HULL, filter = self.ArmFilter, mask = MASK_PLAYERSOLID })
				if tr.StartSolid then break end
				-- the floor is what the hands push off from
				if tr.Hit and not (tr.HitNormal.z > 0.6 and tr.HitPos.z < low) then hit = tr break end
			end
		end

		if hit then
			local n = hit.HitNormal
			local L = arm.len1 + arm.len2
			local h = math.max((shoulder - hit.HitPos):Dot(n) - 1.8, 0)
			-- along the surface, towards where the hand was going
			local foot = shoulder - n * h
			local along = wrist - foot
			along = along - n * along:Dot(n)
			if along:LengthSqr() < 4 then along = vector_up - n * n.z end
			along:Normalize()
			local reach = math.Clamp(shoulder:Distance(wrist), L * 0.55, L * 0.96)
			local goal = foot + along * math.sqrt(math.max(reach * reach - h * h, 0))
			arm.goal = arm.goal and LerpVector(math.min(dt * 12, 1), arm.goal, goal - shoulder) or goal - shoulder
			arm.normal = arm.normal and LerpVector(math.min(dt * 12, 1), arm.normal, n) or Vector(n)
		end
		arm.w = math.Approach(arm.w or 0, hit and 1 or 0, dt * (hit and ARM_IN or ARM_OUT))
		if arm.w <= 0 or not arm.goal then arm.goal, arm.normal = nil, nil continue end

		local w = Smooth(arm.w)
		local n = arm.normal:GetNormalized()
		local to = LerpVector(w, wrist, shoulder + arm.goal)
		local line = to - shoulder
		local d = math.Clamp(line:Length(), math.abs(arm.len1 - arm.len2) + 2, arm.len1 + arm.len2 - 0.3)
		line:Normalize()
		-- the elbow bends where it did, but away from the surface
		local a = (arm.len1 ^ 2 - arm.len2 ^ 2 + d * d) / (2 * d)
		local out = (elbow - shoulder) + n * (14 * w)
		out = out - line * out:Dot(line)
		if out:LengthSqr() < 0.01 then out = n - line * n:Dot(line) end
		out:Normalize()
		local bend = shoulder + line * a + out * math.sqrt(math.max(arm.len1 ^ 2 - a * a, 0))
		wrist = shoulder + line * d

		up.ang = PointAlong(up.ang, (bend - shoulder):GetNormalized())
		fore.pos, fore.ang = bend, PointAlong(fore.ang, (wrist - bend):GetNormalized())
		hand.pos = wrist
		-- the fingers lie along it
		local flat = hand.ang:Forward()
		flat = flat - n * math.min(flat:Dot(n), 0)
		if flat:LengthSqr() > 0.05 then hand.ang = BlendAngle(w, hand.ang, PointAlong(hand.ang, flat:GetNormalized())) end
		self.Touching = hit and CurTime() or self.Touching
	end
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

	if IsValid(self.Player) then self.Player:SetNWBool("GetupAim", false) end

	if cancelled and IsValid(rag) then
		-- the body goes on the way it was moving, plus whatever knocked it over:
		-- the upper body gets more of that than the feet, so it topples
		local carry = self.BodyVel or vector_zero
		local push = self.CancelPush or vector_zero
		local base = self.FloorZ or rag:GetPos().z
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local phys = rag:GetPhysicsObjectNum(i)
			if IsValid(phys) then
				local high = math.Clamp((phys:GetPos().z - base) / 50, 0.15, 1.1)
				phys:SetVelocity(carry * 0.8 + push * high)
			end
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

-- From the way the body lay into the clip. The hips turn in the world and every
-- other part turns against the one it hangs on, so a joint only ever passes
-- through poses between the two it can really take. Limbs keep this body's own
-- length the whole way up: the clip's skeleton is not the player model's.
function ENT:BlendIn(pose, blend)
	for _, link in ipairs(self.Chain) do
		local num = link[1]
		local p, start = pose[num], self.StartPose[num]
		if p and start then
			local goalPos, goalAng = p.pos, p.ang
			local parent = self.ParentOf[num]
			local pp = parent and pose[parent]
			-- the arms and the head come after the back and the legs
			local late = 0.12 * math.min(link[2], 3)
			local k = blend >= 1 and 1 or Smooth(blend * (1 + late) - late * (1 - blend))
			if pp and pp.goalPos and start.off then
				local goalOff, goalRel = WorldToLocal(goalPos, goalAng, pp.goalPos, pp.goalAng)
				if start.limb then
					-- the clip's direction, this body's length
					goalOff = start.off
				end
				p.pos, p.ang = LocalToWorld(LerpVector(k, start.off, goalOff), BlendAngle(k, start.rel, goalRel), pp.pos, pp.ang)
			else
				p.pos = LerpVector(k, start.pos, goalPos)
				p.ang = BlendAngle(k, start.ang, goalAng)
			end
			p.goalPos, p.goalAng = goalPos, goalAng
		end
	end
end
-- Returns a push when the hands on this body have it over.
function ENT:FeelPull(rag, ply, dt)
	local want, most = Vector(0, 0, 0), 0
	if hg.EachHold then
		hg.EachHold(rag, ply, function(_, num, to, at)
			if hg.IsLegPhys(rag, num) then return end
			local d = to - at
			local len = d:Length()
			if len > PULL_SLACK then
				want = want + d / len * (len - PULL_SLACK)
				most = most + len - PULL_SLACK
			end
		end)
	end
	want.z = 0
	local strength = math.Clamp(want:Length() / 40, 0, 1.6)
	local dir = strength > 0.01 and want:GetNormalized() or want
	self.Lean = LerpVector(math.min(dt * 7, 1), self.Lean, dir * math.min(strength, 1))
	-- someone hurt is easier to pull over
	local org = ply.organism
	local weak = 1 + math.Clamp(((org and org.pain or 0) + (org and org.avgpain or 0)) / 120, 0, 0.8)
	self.Pull = math.max(self.Pull + ((most / 40) * 1.6 * weak - 0.45) * dt, 0)
	if self.Pull >= 1 then return dir * (90 + 70 * strength) end
end

-- The head into a roof, the chest into a door, a person or a crate: down again.
-- (not called "Blocked": the engine has a function of that name on every entity, and
-- it answered instead of this one, without any of the arguments)
function ENT:RunsInto(rag, ply, pose, blend, cycle)
	if blend < 0.85 or self.Finishing or cycle > 0.97 then self.HeadAt, self.ChestAt = nil, nil return end
	local head = self.HeadPhys and pose[self.HeadPhys]
	self.ChestPhys = self.ChestPhys or (hg.realPhysNum and hg.realPhysNum(rag, 1)) or 0
	local chest = pose[self.ChestPhys]

	local function Sweep(from, to, hull)
		if not from or from:DistToSqr(to) < 0.01 then return end
		-- a little further than this tick goes, so it stops before it is inside
		local dir = to - from
		dir:Normalize()
		local tr = util.TraceHull({ start = from, endpos = to + dir * 1.5, mins = -hull, maxs = hull,
			filter = ObstacleFilter(rag, ply), mask = MASK_PLAYERSOLID })
		-- moving away from or along something is not running into it
		if tr.Hit and not tr.StartSolid and dir:Dot(tr.HitNormal) < -0.35 then return tr, dir end
	end

	local tr, dir, overhead
	if head then
		tr, dir = Sweep(self.HeadAt, head.pos + vector_up * 3, HEAD_HULL)
		overhead = tr and tr.HitNormal.z < -0.5
		self.HeadAt = head.pos + vector_up * 3
	end
	if not tr and chest then tr, dir = Sweep(self.ChestAt, chest.pos, CHEST_HULL) end
	self.ChestAt = chest and Vector(chest.pos)

	-- the floor is what it is getting up from
	if tr and tr.HitNormal.z > 0.5 then tr = nil end
	-- the wall handling above slides the body along the map; only a solid run
	-- into it counts
	if tr and tr.Entity:IsWorld() and not overhead and math.abs(tr.HitNormal.z) < 0.5 then
		local into = -tr.HitNormal * 2
		self.Shift.x, self.Shift.y = self.Shift.x - into.x, self.Shift.y - into.y
		self.WallTicks = (self.WallTicks or 0) + 1
		if self.WallTicks < 12 then tr = nil end
	elseif not tr then
		self.WallTicks = math.max((self.WallTicks or 0) - 1, 0)
	end
	if not tr then return end

	local away = Vector(tr.HitNormal)
	if overhead then
		away = -self:GetForward() * 0.6 + self:GetRight() * math.Rand(-0.5, 0.5)
		if hg.HitSound then hg.HitSound("physics/body/body_medium_impact_hard" .. math.random(6) .. ".wav", tr.HitPos, 65, math.random(95, 110), 0.8) end
		local org = ply.organism
		if org then
			org.painadd = (org.painadd or 0) + 4
			org.disorientation = (org.disorientation or 0) + 0.6
		end
		ply:ViewPunch(Angle(6, math.Rand(-3, 3), 0))
		-- the next try stays low (sv_getup.lua)
		ply.hgHeadBumped = CurTime()
		if ply.Notify then ply:Notify("Ow, my head!", 8, "getup_roof", 0) end
	else
		if hg.HitSound then hg.HitSound("physics/body/body_medium_impact_soft" .. math.random(7) .. ".wav", tr.HitPos, 60, math.random(95, 105), 0.8) end
		if tr.Entity:IsPlayer() then tr.Entity:SetVelocity(dir * 60) end
	end
	away.z = 0
	return true, away * (overhead and 70 or 110)
end

function ENT:Think()
	if self.Ended then return false end

	local rag = self.Rag
	local ply = self.Player
	if not IsValid(rag) or not IsValid(ply) or not ply:Alive() or ply.FakeRagdoll ~= rag then
		self:End(true)
		return false
	end

	if (self.Disrupt or 0) >= DISRUPT_MAX then
		self:Fail("disrupted")
		return false
	end

	local now = CurTime()
	local dt = math.Clamp(now - (self.LastThink or now), 0, 0.1)
	self.LastThink = now
	self.Disrupt = math.max((self.Disrupt or 0) - DISRUPT_DECAY * dt, 0)

	local cycle
	if self.Finishing then
		cycle = 1
	else
		-- the key over and over: faster, and the body gathers itself sooner (fake/sv_getup.lua)
		local hurry = hg.GetupHurrySpeed and hg.GetupHurrySpeed(ply) or 1
		self.Hurry = Lerp(math.min(dt * 10, 1), self.Hurry or 1, hurry)
		self.StartTime = self.StartTime - dt * (self.Hurry - 1)
		self.Clock = self.Clock + dt * self.Hurry * Lerp(Smooth((now - self.StartTime) / self.BlendTime), self.Creep or BLEND_CREEP, 1)
		cycle = math.Clamp(self.Clock / self.Duration, 0, 1)

		if self.FailCycle and cycle >= self.FailCycle then
			-- a foot slips: over sideways or onto the back, not straight down
			local side = self:GetRight() * (math.random(2) == 1 and 1 or -1)
			self.CancelPush = side * math.Rand(60, 110) + self:GetForward() * math.Rand(-70, 40)
			self.Slipped = true
			self:Fail("failed mid-animation")
			return false
		end
	end

	local play = self.Play
	if not play then self:SetCycle(math.min(cycle, 0.999)) end
	self:SetNWFloat("GetupCycle", math.min(cycle, 0.999))
	local pelvisPos, headPos
	if play then
		pelvisPos, headPos = self.LastHips or play.body.parts.pelvis.phys:GetPos() - self.Shift, self.LastHead or play.body.parts.head.phys:GetPos()
	else
		if self.FrameAdvance then pcall(self.FrameAdvance, self, 0.001) end
		if self.InvalidateBoneCache then pcall(self.InvalidateBoneCache, self) end
		if self.SetupBones then pcall(self.SetupBones, self) end
		pelvisPos = GetBonePosAng(self, self.PelvisBone)
		headPos = GetBonePosAng(self, self.HeadBone)
	end
	if not pelvisPos or not headPos or (not play and pelvisPos:DistToSqr(headPos) < 16) then
		self:End(true)
		return false
	end

	-- Where this body may be, kept as one shift of the whole pose: it follows
	-- the floor (steps, slopes) and stays out of walls. Being inside the ground
	-- for a moment used to count as "out of the map" and threw you back down.
	local root = self:GetPos()
	local floor = hg.GetupFloor(pelvisPos + self.Shift, rag, ply)
	if floor then
		self.FloorZ = floor
		local want = math.Clamp(floor - root.z, -40, 40)
		self.Shift.z = math.Approach(self.Shift.z, want, FLOOR_SPEED * dt)
	end
	local from = self.SafeAt or (rag:GetPhysicsObjectNum(0):GetPos() + vector_up * 6)
	local to = pelvisPos + self.Shift + vector_up * 10
	local wall = util.TraceHull({
		start = from, endpos = to,
		mins = Vector(-7, -7, -3), maxs = Vector(7, 7, 12),
		filter = BodyFilter(rag, ply), mask = MASK_PLAYERSOLID_BRUSHONLY,
	})
	if wall.Hit and not wall.StartSolid and math.abs(wall.HitNormal.z) < 0.7 then
		local back = wall.HitPos - to
		self.Shift.x, self.Shift.y = self.Shift.x + back.x, self.Shift.y + back.y
		self.SafeAt = Vector(wall.HitPos)
	elseif not wall.Hit then
		self.SafeAt = to
	elseif wall.StartSolid then
		self.SafeAt = nil
	end

	if self.CheckVoid then
		if IsInWorld(pelvisPos + self.Shift + vector_up * 12) or floor then
			self.VoidSince = nil
		else
			self.VoidSince = self.VoidSince or now
			if now - self.VoidSince > 0.6 then
				self:Fail("void")
				return false
			end
		end
	end

	local bodyAt = pelvisPos + self.Shift
	if self.LastBody and dt > 0 then
		self.BodyVel = LerpVector(0.3, self.BodyVel or vector_zero, (bodyAt - self.LastBody) / dt)
	end
	self.LastBody = bodyAt

	local aiming = self:WantsAim(ply)
	self.AimW = math.Approach(self.AimW, aiming and 1 or 0, dt / (aiming and AIM_IN or AIM_OUT))
	-- the clients put the hands on the gun once the arms are most of the way
	local onGun = self.AimW > 0.4
	if onGun ~= ply:GetNWBool("GetupAim", false) then ply:SetNWBool("GetupAim", onGun) end
	local wobble = self:GetWobbleAmount()
	local wobbleAng = angle_zero
	local wobbleOffset = vector_zero

	local pose = {}
	if play then
		-- (what shakes them is in the pose: the hands and feet that are down stay down)
		local hips
		pose, hips, self.LastHead = self:PlayPose(cycle * self.SeqDuration, wobble)
		pelvisPos = hips - self.Shift
		self.LastHips = pelvisPos
	elseif wobble > 0 then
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

	-- hands on the arms, the head or the back: the body gives way to the pull,
	-- and goes over when it is strong enough for long enough
	local pulled = self:FeelPull(rag, ply, dt)
	if pulled then
		self.CancelPush = pulled
		self:Fail("pulled over")
		return false
	end
	local lean = self.Lean
	local leanAxis, leanBy = nil, lean:Length()
	if leanBy > 0.02 then leanAxis = vector_up:Cross(lean / leanBy) end

	local blend = Smooth((now - self.StartTime) / self.BlendTime)

	local hips = Vector(0, 0, (pelvisPos.z - root.z) * (self.LegScale - 1))
	for _, entry in ipairs(self.PhysMap) do
		local ghostPos, ghostAng
		if play then
			-- only the pull is still to come
			local p = pose[entry.phys]
			local high = p and leanAxis and p.pos.z - pelvisPos.z - self.Shift.z or 0
			if high > 0 then
				local hips = pelvisPos + self.Shift
				local turn = Angle(0, 0, 0)
				local by = leanBy * PULL_LEAN * math.min(high / 20, 1)
				turn:RotateAroundAxis(leanAxis, by)
				local relative = p.pos - hips
				relative:Rotate(turn)
				p.pos, p.ang = hips + relative, Angle(p.ang)
				p.ang:RotateAroundAxis(leanAxis, by)
			end
		else
			ghostPos, ghostAng = GetBonePosAng(self, entry.ghost)
		end
		if ghostPos and ghostAng then
			local relative = ghostPos - pelvisPos
			relative:Rotate(wobbleAng)
			local ang = ghostAng
			if wobble > 0 then ang = select(2, LocalToWorld(vector_zero, ghostAng, vector_zero, wobbleAng)) end
			-- everything above the hips leans with the pull, the legs hold out
			if leanAxis and relative.z > 0 then
				local turn = Angle(0, 0, 0)
				local by = leanBy * PULL_LEAN * math.min(relative.z / 20, 1)
				turn:RotateAroundAxis(leanAxis, by)
				relative:Rotate(turn)
				ang = Angle(ang)
				ang:RotateAroundAxis(leanAxis, by)
			end

			pose[entry.phys] = { pos = pelvisPos + relative + wobbleOffset + self.Shift + hips, ang = ang }
		end
	end
	self:BlendIn(pose, blend)

	self:AimPose(ply, pose)
	self:ArmContact(rag, ply, pose, dt)

	local blocked, push = self:RunsInto(rag, ply, pose, blend, cycle)
	if blocked then
		self.CancelPush = push
		self.Slipped = true
		self:Fail("something is in the way")
		return false
	end

	-- Every part is told how fast it is going, not that it stands still: whatever
	-- is not placed (a broken forearm) hangs on something that moves then, and the
	-- joints have nothing to argue about in between.
	local limp = self:LimpArms(rag)
	for num, p in pairs(pose) do
		local phys = not limp[num] and rag:GetPhysicsObjectNum(num)
		if IsValid(phys) then
			phys:Wake()
			phys:SetPos(p.pos)
			phys:SetAngles(p.ang)
			local last = self.LastPose and self.LastPose[num]
			phys:SetVelocity(last and dt > 0.001 and (p.pos - last) / dt * 0.5 or vector_zero)
			phys:SetAngleVelocity(vector_zero)
		end
	end
	self.FirstFrame = false
	self.LastPose = {}
	for num, p in pairs(pose) do self.LastPose[num] = p.pos end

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
