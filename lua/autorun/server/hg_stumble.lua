-- Fractured <-> Fedhoria integration.
--
-- The natural stumble is the "zcity_fedhoria_players" glue, ported byte for
-- byte (do not edit those files; this file only works around them):
--   lua/autorun/server/zcity_fedhoria_controller.lua  (active_ragdoll_controller)
--   lua/autorun/server/zcity_fedhoria_players.lua     (starts stumble_legs on Fake)
--   lua/fedhoria/modules.lua + modules/*.lua          (stumble_legs, falling_legs,
--                                                      falling_torso, example)
-- Everything the glue does - alive players only, stumble_legs -> falling_legs
-- + falling_torso, stop on death, hold E to pause - stays exactly as it is.
--
-- What this file adds around it:
--   * on/off: hg_stumble_enable and hg_stumble skip the glue's start through
--     its own ZCityFedhoriaDead flag (set before its timer runs)
--   * a body claimed by a Fractured system (neck cut, euphoria posture /
--     stiffening, getup / WWE animation) never gets Fedhoria: it is stopped
--     and the falling phase is skipped, the same way the glue does on death
--   * no player input while stumble_legs runs (hg_stumble_block_input). E
--     still works, because the glue pauses Fedhoria while E is held; while E
--     is held normal fake control works too
--   * forced stumbles for the neck cut and the faulty-wiring shock
--     (hg.StartRagdollStumble), a separate controller that replaces Fedhoria
--     on that body
--   * wound grab: hands spring onto the hit point when a hit drops a player

local cvEnable = GetConVar("hg_stumble_enable") or CreateConVar("hg_stumble_enable", "1", FCVAR_ARCHIVE,
	"Ragdoll stumbling and the knockdown stagger: 0 off, 1 on", 0, 1)
local cvOn = CreateConVar("hg_stumble", "1", FCVAR_ARCHIVE, "Fedhoria stumble when a player is ragdolled: 0 off, 1 on", 0, 1)
local cvBlockInput = CreateConVar("hg_stumble_block_input", "1", FCVAR_ARCHIVE, "Ignore the player's keys (except E) while the legs stumble: 0 off, 1 on", 0, 1)
local cvGrab = CreateConVar("hg_woundgrab", "1", FCVAR_ARCHIVE, "Hands spring onto the hit point when a hit drops a player: 0 off, 1 on", 0, 1)
local cvGrabChance = CreateConVar("hg_woundgrab_chance", "0.9", FCVAR_ARCHIVE, "Chance per hand to grab the wound", 0, 1)
local cvGrabTime = CreateConVar("hg_woundgrab_time", "5", FCVAR_ARCHIVE, "How long the wound grab springs last (seconds)", 0, 30)
local cvDebug = CreateConVar("hg_stumble_debug", "0", FCVAR_ARCHIVE, "Print stumble starts, stops and reasons", 0, 1)

local function SDebug(msg)
	if cvDebug:GetBool() then print("[hg_stumble] " .. msg) end
end

local HIT_WINDOW = 0.75
local TOUCH_GRACE = 0.1
local FORCED_MODEL = "models/barney.mdl"

local math_atan2, math_pi, math_Clamp, math_max, math_min = math.atan2, math.pi, math.Clamp, math.max, math.min
local vector_origin = vector_origin

local function PhysOf(target, boneName)
	local bone = target:LookupBone(boneName)
	if not bone or bone < 0 then return nil end
	local idx = target:TranslateBoneToPhysBone(bone)
	if not idx or idx < 0 then return nil end
	local phys = target:GetPhysicsObjectNum(idx)
	if not IsValid(phys) then return nil end
	return idx, phys
end

-- a Fractured system owns this body: Fedhoria must not fight it
local function Owned(ply, rag)
	if not IsValid(rag) then return true end
	local org = IsValid(ply) and ply.organism
	if org and (org.hgNeckSlashActive or (org.hgNeckSlashAt and CurTime() - org.hgNeckSlashAt < 3)) then return true end
	if IsValid(ply) and ply.ZC_Neck then return true end
	local E = hg and hg.Euphoria
	if E and ((E.Active and E.Active[rag]) or (E.Stiffened and E.Stiffened[rag]) or (E.Frozen and E.Frozen[rag])) then return true end
	if IsValid(rag.AnimModule) then return true end
	if IsValid(ply) and (IsValid(ply.GetupAnim) or ply.GetupRaising) then return true end
	return false
end

-- ---------------------------------------------------------------------------
-- Fedhoria tracking. fedhoria.StartModule is wrapped (same arguments, same
-- return) only to remember which controller runs which module on a body.
-- ---------------------------------------------------------------------------

local function InstallWrap()
	if not (fedhoria and fedhoria.StartModule) or fedhoria.hgWrapped then return fedhoria and fedhoria.hgWrapped end
	local orig = fedhoria.StartModule
	fedhoria.hgWrapped = true
	fedhoria.StartModule = function(ent, name, ...)
		local contr = orig(ent, name, ...)
		if IsValid(contr) and IsValid(ent) then
			ent.hgFed = ent.hgFed or {}
			ent.hgFed[name] = contr
			SDebug("fedhoria " .. tostring(name) .. " started on " .. tostring(ent))
		end
		return contr
	end
	return true
end
-- the glue loads after this file (alphabetical); hook in once it exists
if not InstallWrap() then
	timer.Simple(0, InstallWrap)
	hook.Add("InitPostEntity", "HG_StumbleFedWrap", InstallWrap)
end

local function FedController(rag, name)
	local t = IsValid(rag) and rag.hgFed
	local c = t and t[name]
	return IsValid(c) and c or nil
end

local function FedActive(rag)
	local t = IsValid(rag) and rag.hgFed
	if not t then return false end
	for _, c in pairs(t) do
		if IsValid(c) then return true end
	end
	return false
end

-- stop every Fedhoria controller on the body, and keep stumble_legs from
-- starting the falling ones (the glue's own death flag)
local function StopFedhoria(rag, why)
	if not IsValid(rag) then return end
	rag.ZCityFedhoriaDead = true
	local t = rag.hgFed
	if t then
		for _, c in pairs(t) do
			if IsValid(c) then c:Remove() end
		end
		rag.hgFed = nil
	end
	-- controllers started before the wrap was installed
	if rag.ZCityFedhoriaStarted then
		for _, c in ipairs(ents.FindByClass("active_ragdoll_controller")) do
			if IsValid(c) and c.GetTarget and c:GetTarget() == rag then c:Remove() end
		end
	end
	if why then SDebug("fedhoria stopped: " .. why) end
end

-- ---------------------------------------------------------------------------
-- Forced stumble controller (neck cut, shock). Same leg rig and maths as
-- Fedhoria's stumble_legs, plus a horizontal push along a direction.
-- ---------------------------------------------------------------------------

local BONES = {
	"ValveBiped.Bip01_Pelvis",
	"ValveBiped.Bip01_Spine2",
	"ValveBiped.Bip01_R_Thigh",
	"ValveBiped.Bip01_R_Calf",
	"ValveBiped.Bip01_R_Foot",
	"ValveBiped.Bip01_L_Thigh",
	"ValveBiped.Bip01_L_Calf",
	"ValveBiped.Bip01_L_Foot",
}
local TOUCH = {
	"ValveBiped.Bip01_R_Calf",
	"ValveBiped.Bip01_R_Foot",
	"ValveBiped.Bip01_L_Calf",
	"ValveBiped.Bip01_L_Foot",
}

local ENT = {}
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "HG Forced Stumble"
ENT.Spawnable = false
ENT.AutomaticFrameAdvance = true

function ENT:UpdateTransmitState() return TRANSMIT_NEVER end

local function PhysAlignAngles(phys, ang)
	local ang1 = phys:GetAngles()
	local forward1, right1 = ang1:Forward(), ang1:Right()
	local right2, up2 = ang:Right(), ang:Up()
	local d = 180 / math_pi
	return Vector(
		math.asin(math_Clamp(right1:Dot(up2), -1, 1)) * d,
		math.asin(math_Clamp(forward1:Dot(up2), -1, 1)) * d,
		math.asin(math_Clamp(forward1:Dot(right2), -1, 1)) * d)
end

function ENT:Finish()
	if self.ending then return end
	self.ending = true
	SafeRemoveEntityDelayed(self, 0)
end

function ENT:Initialize()
	local target = self.Target
	if not IsValid(target) then self:Finish() return end

	self:SetNoDraw(true)
	self:DrawShadow(false)
	self:SetSolid(SOLID_NONE)
	self:SetMoveType(MOVETYPE_NONE)
	self:StartMotionController()
	target:DeleteOnRemove(self)

	self.bone_translate, self.bone_parent, self.ctrlList = {}, {}, {}
	for _, name in ipairs(BONES) do
		local bone = target:LookupBone(name)
		if bone and bone >= 0 then
			local pb = target:TranslateBoneToPhysBone(bone)
			local phys = pb and pb >= 0 and target:GetPhysicsObjectNum(pb)
			if IsValid(phys) then
				bone = target:TranslatePhysBoneToBone(pb)
				self:AddToMotionController(phys)
				phys:Wake()
				self.ctrlList[#self.ctrlList + 1] = { phys, pb }
				self.bone_translate[bone] = self:LookupBone(name)
				local parent = target:GetBoneParent(bone)
				if parent and parent >= 0 then
					local ppb = target:TranslateBoneToPhysBone(parent)
					if ppb and ppb >= 0 then
						parent = target:TranslatePhysBoneToBone(ppb)
						if parent ~= bone then
							self.bone_parent[bone] = parent
							local pname = target:GetBoneName(parent)
							if pname then self.bone_translate[parent] = self:LookupBone(pname) end
						end
					end
				end
			end
		end
	end
	if #self.ctrlList == 0 then self:Finish() return end

	self.phys_pelvis = PhysOf(target, "ValveBiped.Bip01_Pelvis") or 0
	self.phys_torso = PhysOf(target, "ValveBiped.Bip01_Spine2")

	self.seq_walk = self:LookupSequence("walk_all")
	self.seq_run = self:LookupSequence("run_all")
	self.seq_sprint = self:LookupSequence("sprint_all")
	local function GroundSpeed(seq, fallback)
		if not seq or seq < 0 then return fallback end
		if self.GetSequenceGroundSpeed then
			local gs = self:GetSequenceGroundSpeed(seq)
			if gs and gs > 1 then return gs end
		end
		local dur, dist = self:SequenceDuration(seq), self:GetSequenceMoveDist(seq)
		if not dur or dur <= 0 or not dist or dist <= 0 then return fallback end
		return dist / dur
	end
	self.seq_walk_speed = GroundSpeed(self.seq_walk, 75)
	self.seq_run_speed = math_max(GroundSpeed(self.seq_run, 190), self.seq_walk_speed + 1)
	self.seq_sprint_speed = math_max(GroundSpeed(self.seq_sprint, 290), self.seq_run_speed + 1)
	self:ResetSequence(self:LookupSequence("idle01"))
	self.bone_lthigh = self:LookupBone("ValveBiped.Bip01_L_Thigh")
	self.bone_rthigh = self:LookupBone("ValveBiped.Bip01_R_Thigh")

	self.touchPhys = {}
	for _, name in ipairs(TOUCH) do
		local _, p = PhysOf(target, name)
		if p then self.touchPhys[#self.touchPhys + 1] = p end
	end

	self.Created = CurTime()
	self.PCCB = target:AddCallback("PhysicsCollide", function(ent, data)
		if not IsValid(self) or self.ending then return end
		if not (data.HitEntity and data.HitEntity:IsWorld()) then return end
		if CurTime() - self.Created < TOUCH_GRACE then return end
		local hit = data.PhysObject
		for i = 1, #self.touchPhys do
			if self.touchPhys[i] == hit then return end
		end
		SDebug(string.format("forced stumble ended after %.2fs: body touched the world", CurTime() - self.Created))
		self:Finish()
	end)
end

function ENT:OnRemove()
	self.ending = true
	local target = self.Target
	if IsValid(target) then
		if self.PCCB then target:RemoveCallback("PhysicsCollide", self.PCCB) end
		if target.hgStumble == self then target.hgStumble = nil end
	end
	for _, e in ipairs(self.ctrlList or {}) do
		if IsValid(e[1]) then pcall(self.RemoveFromMotionController, self, e[1]) end
	end
	if self.OnEnd then
		local cb = self.OnEnd
		self.OnEnd = nil
		local ok, err = pcall(cb, target)
		if not ok then print("[hg_stumble] OnEnd error: " .. tostring(err)) end
	end
end

-- horizontal push along the stumble direction (optionally steered); only
-- ever topped up to the wanted speed, so it can never launch the body
function ENT:ForcedPush(target, dt, f)
	local dir = self.PushDir
	if self.Steer then
		local ok, s = pcall(self.Steer, self)
		if ok and isvector(s) and s:LengthSqr() > 0.01 then
			s.z = 0
			s:Normalize()
			dir = LerpVector(math_min(1, dt * 2.2), dir, s)
			dir.z = 0
			if dir:LengthSqr() < 0.0001 then dir = s end
			dir:Normalize()
			self.PushDir = dir
		end
	end
	local want = self.PushSpeed * (0.35 + 0.65 * f)
	if f > 0.12 then want = math_max(want, self.seq_walk_speed * 1.1) end
	for _, idx in ipairs({ self.phys_pelvis, self.phys_torso }) do
		local p = idx and target:GetPhysicsObjectNum(idx)
		if IsValid(p) then
			local v = p:GetVelocity()
			local along = v.x * dir.x + v.y * dir.y
			if along < want then
				local add = math_min(want - along, 900 * dt)
				p:AddVelocity(Vector(dir.x * add, dir.y * add, 0))
			end
			local side = Vector(v.x - dir.x * along, v.y - dir.y * along, 0)
			p:AddVelocity(-side * math_min(1, dt * 3))
			if v.z > 40 then p:AddVelocity(Vector(0, 0, -(v.z - 40))) end
		end
	end
end

local tilt_ang = Angle(0, 0, 0)
local pelvis_offset = Vector(0, 0, 35)
local torso_offset = Vector(0, 0, 50)
local trace = { output = {} }
local tr = trace.output

-- stumble_legs PhysicsSimulate: false = leave the bone alone this tick
function ENT:Step(target, phys, idx, dt)
	local f = 1 - (CurTime() - self.Created) / self.Duration
	if f <= 0 then self:Finish() return false end
	if idx == self.phys_pelvis then self:ForcedPush(target, dt, f) end
	if phys:GetStress() > 100 then return false end

	if idx == self.phys_torso then
		local phys_pelvis = target:GetPhysicsObjectNum(self.phys_pelvis)
		if not IsValid(phys_pelvis) then return false end
		local vel = phys:GetVelocity()
		vel.z = 0
		vel:Normalize()
		local ang = phys_pelvis:GetAngles()
		ang.p, ang.r = 0, 0
		local yaw = 180 * math_atan2(ang:Forward():Dot(vel), ang:Right():Dot(vel)) / math_pi
		if yaw < 90 and yaw > -90 then return false end
	end

	if idx == self.phys_pelvis then
		local phys_torso = target:GetPhysicsObjectNum(self.phys_torso or 1)
		if not IsValid(phys_torso) then return false end
		local pos, ang = phys:GetPos(), phys:GetAngles()
		local vel = phys_torso:GetVelocity()
		local right, up = ang:Right(), ang:Up()

		tilt_ang.y = math_Clamp(90 + 180 * math_atan2(right.z, up.z) / math_pi, -50, 20) * f
		tilt_ang.p = -ang.p * f
		if self.bone_lthigh then self:ManipulateBoneAngles(self.bone_lthigh, tilt_ang) end
		if self.bone_rthigh then self:ManipulateBoneAngles(self.bone_rthigh, tilt_ang) end

		local speed = vel:Length2D()
		if speed > self.seq_sprint_speed then
			self:ResetSequence(self.seq_sprint)
		elseif speed > self.seq_run_speed then
			self:ResetSequence(self.seq_run)
		elseif speed > self.seq_walk_speed then
			self:ResetSequence(self.seq_walk)
		else
			return false
		end

		self.last_pos = self.last_pos or pos
		local delta = (pos - self.last_pos) / math_max(dt, 0.001)
		self.last_pos = pos

		local moveDist = math_max(self:GetSequenceMoveDist(self:GetSequence()), 1)
		local pbr = speed / moveDist
		vel.z = 0
		vel:Normalize()
		local fang = phys:GetAngles()
		fang.p, fang.r = 0, 0
		local x, y = fang:Right():Dot(vel), fang:Forward():Dot(vel)
		self.pbr = math_min(3, Lerp(dt, self.pbr or pbr, pbr))

		local yaw = 180 * math_atan2(y, x) / math_pi
		local m = 1
		if yaw > 90 then
			m = -1.5
			yaw = -90 + yaw - 90
			self:ResetSequence(self.seq_sprint)
		elseif yaw < -90 then
			m = -1.5
			yaw = 90 - (yaw + 90)
			self:ResetSequence(self.seq_sprint)
		end
		self.move_yaw = Lerp(dt, self.move_yaw or yaw, yaw)
		self:SetPoseParameter("move_yaw", self.move_yaw)
		self:SetPlaybackRate(m * self.pbr * self:SequenceDuration())

		trace.filter = target
		trace.start = pos
		trace.endpos = pos - torso_offset
		util.TraceLine(trace)
		if tr.Hit then
			moveDist = math_max(self:GetSequenceMoveDist(self:GetSequence()), 1)
			if x < 0 then
				local a = math_max(0, -phys:GetAngles():Right().z) ^ 2
				local d = (phys_torso:GetPos() - tr.HitPos):Length2D()
				local k = math_max(0, 1 - (d / math_max(moveDist * self:SequenceDuration(), 1))) * a
				local v = phys:GetVelocity()
				v.x, v.y, v.z = 0, 0, v.z * k
				phys:ApplyForceCenter(-v * phys:GetMass() * f)
				v = phys_torso:GetVelocity()
				v.x, v.y, v.z = 0, 0, v.z * k
				phys_torso:ApplyForceCenter(-v * phys_torso:GetMass() * f)
			else
				local ff = f * math_Clamp(delta:Length2D() / moveDist, 0, 1)
				local offsetZ = tr.HitPos.z + torso_offset.z * ff - phys_torso:GetPos().z
				if offsetZ > 0 then
					local force = math_min((offsetZ ^ 2 - phys_torso:GetVelocity().z) * 0.5, 40)
					phys_torso:ApplyForceCenter(Vector(0, 0, force) * phys_torso:GetMass() * ff)
				end
				offsetZ = tr.HitPos.z + pelvis_offset.z * ff - phys:GetPos().z
				if offsetZ > 0 then
					local force = math_min((offsetZ ^ 2 - phys:GetVelocity().z) * 0.5, 40)
					phys:ApplyForceCenter(Vector(0, 0, force) * phys:GetMass() * ff)
				end
			end
		else
			self:Finish()
		end
		return false
	end

	return true, f
end

function ENT:Drive(target, phys, dt)
	local idx = -1
	for i = 1, #self.ctrlList do
		if self.ctrlList[i][1] == phys then idx = self.ctrlList[i][2] break end
	end
	if idx < 0 then return end

	local drive, factor = self:Step(target, phys, idx, dt)
	if drive == false or self.ending then return end
	factor = factor or 1

	self:FrameAdvance()

	local bone = target:TranslatePhysBoneToBone(idx)
	local bone_parent = self.bone_parent[bone]
	local self_bone = self.bone_translate[bone]
	local self_bone_parent = bone_parent and self.bone_translate[bone_parent]
	if not (self_bone and self_bone_parent) then return end

	local _, bone_ang = self:GetBonePosition(self_bone)
	local _, bone_ang_parent = self:GetBonePosition(self_bone_parent)
	local ppos, pang = target:GetBonePosition(bone_parent)
	if not (bone_ang and bone_ang_parent and ppos and pang) then return end

	local _, lang = WorldToLocal(vector_origin, bone_ang, vector_origin, bone_ang_parent)
	local _, target_ang = LocalToWorld(vector_origin, lang, ppos, pang)
	local ang_vel = PhysAlignAngles(phys, target_ang)
	ang_vel:Mul(20 * factor)
	ang_vel:Sub(phys:GetAngleVelocity())
	if ang_vel:LengthSqr() > 160000 then
		ang_vel:Normalize()
		ang_vel:Mul(400)
	end
	if ang_vel.x == ang_vel.x and ang_vel.y == ang_vel.y and ang_vel.z == ang_vel.z then
		phys:AddAngleVelocity(ang_vel)
	end
end

function ENT:PhysicsSimulate(phys, dt)
	if self.ending or not IsValid(phys) then return SIM_NOTHING end
	local target = self.Target
	if not IsValid(target) then return SIM_NOTHING end
	local ok, err = pcall(self.Drive, self, target, phys, dt)
	if not ok then
		self:Finish()
		print("[hg_stumble] stopped: " .. tostring(err))
	end
	return SIM_NOTHING
end

scripted_ents.Register(ENT, "hg_stumble_controller")

-- Forced stumble for systems that own the body themselves (the neck cut, the
-- faulty-wiring shock). Replaces Fedhoria on that body (no falling phase).
--   opts.time   seconds of stumbling before the legs fade out (default 2)
--   opts.dir    horizontal direction to stumble in (default: body facing)
--   opts.speed  wanted stumble speed, clamped 60..170 (default: walk pace)
--   opts.steer  function(ctrl) -> Vector or nil, re-aims the stumble
--   opts.onEnd  function(rag), called once when the stumble ends for any reason
-- Returns the controller, or nil if it could not start.
local modelOk
hg = hg or {}
function hg.StartRagdollStumble(rag, opts)
	if not IsValid(rag) or not rag:IsRagdoll() then return end
	opts = opts or {}
	if modelOk == nil then modelOk = util.IsValidModel(FORCED_MODEL) end
	if not modelOk then return end
	if IsValid(rag.hgStumble) then
		rag.hgStumble.OnEnd = nil
		rag.hgStumble.ending = true
		rag.hgStumble:Remove()
	end
	StopFedhoria(rag, "forced stumble takes over")
	local _, pelvis = PhysOf(rag, "ValveBiped.Bip01_Pelvis")
	if not pelvis then return end

	local dir = isvector(opts.dir) and Vector(opts.dir.x, opts.dir.y, 0) or nil
	if not dir or dir:LengthSqr() < 0.01 then
		local f = pelvis:GetAngles():Right() * -1 -- ValveBiped pelvis: -right is forward-ish
		dir = Vector(f.x, f.y, 0)
		if dir:LengthSqr() < 0.01 then dir = Vector(1, 0, 0) end
	end
	dir:Normalize()

	local ctrl = ents.Create("hg_stumble_controller")
	if not IsValid(ctrl) then return end
	ctrl.Target = rag
	ctrl.Duration = math_Clamp(tonumber(opts.time) or 2, 0.2, 10)
	ctrl.PushDir = dir
	ctrl.PushSpeed = math_Clamp(tonumber(opts.speed) or 95, 60, 170)
	ctrl.Steer = isfunction(opts.steer) and opts.steer or nil
	ctrl.OnEnd = isfunction(opts.onEnd) and opts.onEnd or nil
	ctrl:SetModel(FORCED_MODEL)
	ctrl:SetPos(rag:GetPos())
	ctrl:Spawn()
	ctrl:Activate()
	if not IsValid(ctrl) or ctrl.ending then return end
	-- the legs only step above the rig's walk speed: stay a bit over it
	ctrl.PushSpeed = math_Clamp(math_max(ctrl.PushSpeed, ctrl.seq_walk_speed * 1.25), 60, 190)
	rag.hgStumble = ctrl
	for _, idx in ipairs({ ctrl.phys_pelvis, ctrl.phys_torso }) do
		local p = idx and rag:GetPhysicsObjectNum(idx)
		if IsValid(p) then
			p:Wake()
			local v = p:GetVelocity()
			p:SetVelocity(Vector(dir.x * ctrl.PushSpeed, dir.y * ctrl.PushSpeed, math_min(v.z, 0)))
		end
	end
	return ctrl
end

-- stops the forced stumble (and Fedhoria) on this body
function hg.StopRagdollStumble(rag, keepCallback)
	if not IsValid(rag) then return end
	StopFedhoria(rag)
	local c = rag.hgStumble
	if not IsValid(c) then return end
	c.ending = true
	if not keepCallback then c.OnEnd = nil end
	c:Remove()
end

function hg.IsRagdollStumbling(rag)
	return IsValid(rag) and (IsValid(rag.hgStumble) or FedController(rag, "stumble_legs") ~= nil) or false
end
hg.RagdollFedhoriaActive = FedActive

-- ---------------------------------------------------------------------------
-- Wound grab (Fedhoria stumble_legs Init grab, triggered by Fractured)
-- ---------------------------------------------------------------------------

local HAND = { L = "ValveBiped.Bip01_L_Hand", R = "ValveBiped.Bip01_R_Hand" }
local OWN_ARM = {
	L = { ["ValveBiped.Bip01_L_Hand"] = true, ["ValveBiped.Bip01_L_Forearm"] = true, ["ValveBiped.Bip01_L_UpperArm"] = true },
	R = { ["ValveBiped.Bip01_R_Hand"] = true, ["ValveBiped.Bip01_R_Forearm"] = true, ["ValveBiped.Bip01_R_UpperArm"] = true },
}
local hand_offset = Vector(2, 0, 0)

local function ClosestPhys(rag, pos)
	local best, bestD
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then
			local d = phys:GetPos():DistToSqr(pos)
			if not bestD or d < bestD then best, bestD = i, d end
		end
	end
	return best
end

local function StopGrab(rag, side)
	local g = rag.hgWoundGrab
	if not g then return end
	for s, spring in pairs(g) do
		if not side or s == side then
			if IsValid(spring) then spring:Remove() end
			g[s] = nil
		end
	end
	if next(g) == nil then rag.hgWoundGrab = nil end
end

local function StartGrab(ply, rag)
	if not cvGrab:GetBool() then return end
	local at, pos = ply.hgLastHitAt, ply.hgLastHitPos
	if not at or not pos or CurTime() - at > HIT_WINDOW then return end
	local org = ply.organism
	if org and org.otrub then return end

	local idx = ClosestPhys(rag, pos)
	if not idx then return end
	local wound = rag:GetPhysicsObjectNum(idx)
	if not IsValid(wound) then return end
	local woundBone = rag:GetBoneName(rag:TranslatePhysBoneToBone(idx)) or ""

	StopGrab(rag)
	rag.hgWoundGrab = {}
	for side, handName in pairs(HAND) do
		local usable = not org or not (side == "L" and (org.larmamputated or (org.larm or 0) >= 1))
			and not (side == "R" and (org.rarmamputated or (org.rarm or 0) >= 1))
		local hidx, hand = PhysOf(rag, handName)
		if usable and hand and hidx ~= idx and not OWN_ARM[side][woundBone] and math.random() < cvGrabChance:GetFloat() then
			local spring = ents.Create("phys_spring")
			if IsValid(spring) then
				spring:SetPos(hand:LocalToWorld(hand_offset))
				spring:SetKeyValue("springaxis", tostring(pos))
				spring:SetKeyValue("constant", 300)
				spring:SetKeyValue("damping", 0.1)
				spring:SetKeyValue("relativedamping", 0.1)
				spring:SetPhysConstraintObjects(hand, wound)
				spring:Spawn()
				spring:Activate()
				spring:Fire("SetSpringLength", 0, 0)
				rag:DeleteOnRemove(spring)
				SafeRemoveEntityDelayed(spring, cvGrabTime:GetFloat())
				rag.hgWoundGrab[side] = spring
			end
		end
	end
	if next(rag.hgWoundGrab) == nil then rag.hgWoundGrab = nil end
end

-- ---------------------------------------------------------------------------
-- Hooks
-- ---------------------------------------------------------------------------

-- Runs in the same Fake call as the glue's hook, before the glue's timer:
-- setting its own ZCityFedhoriaDead flag here makes it skip the start.
hook.Add("Fake", "HG_Stumble", function(ply, rag)
	if not IsValid(ply) or not ply:IsPlayer() or not IsValid(rag) then return end
	InstallWrap()
	if not cvEnable:GetBool() or not cvOn:GetBool() then
		rag.ZCityFedhoriaDead = true
		SDebug("fedhoria skipped: hg_stumble_enable / hg_stumble is 0")
	elseif Owned(ply, rag) then
		rag.ZCityFedhoriaDead = true
		SDebug("fedhoria skipped: body owned by neck cut / euphoria / animation")
	end
	timer.Simple(0, function()
		if IsValid(ply) and ply:Alive() and IsValid(rag) and ply.FakeRagdoll == rag and not Owned(ply, rag) then
			StartGrab(ply, rag)
		end
	end)
end)

-- the glue stops Fedhoria on death; also drop the forced stumble's legs
-- (keeping its callback: the neck cut cleans its own state up through it)
hook.Add("PlayerDeath", "HG_Stumble", function(ply)
	local rag = IsValid(ply) and ply.FakeRagdoll
	if not IsValid(rag) then rag = IsValid(ply) and ply:GetNWEntity("RagdollDeath") end
	if IsValid(rag) and IsValid(rag.hgStumble) then hg.StopRagdollStumble(rag, true) end
end)

hook.Add("EntityTakeDamage", "HG_WoundGrabHit", function(ent, dmg)
	if not ent:IsPlayer() then return end
	if dmg:IsFallDamage() or dmg:IsDamageType(DMG_BURN + DMG_BLAST + DMG_DROWN + DMG_POISON + DMG_RADIATION + DMG_NERVEGAS + DMG_CRUSH) then return end
	local pos = dmg:GetDamagePosition()
	if not pos or pos == vector_origin then return end
	if pos:DistToSqr(ent:WorldSpaceCenter()) > 60 * 60 then return end
	ent.hgLastHitPos = pos
	ent.hgLastHitAt = CurTime()
end)

-- fake control is off while the legs stumble; holding E (the glue's pause)
-- hands control back for as long as it is held
hook.Add("CanControlFake", "HG_Stumble", function(ply, rag)
	if not IsValid(rag) then return end
	if IsValid(rag.hgStumble) then return false end
	if FedController(rag, "stumble_legs") and not ply:KeyDown(IN_USE) then return false end
end)

hook.Add("Should Fake Up", "HG_Stumble", function(ply)
	local rag = IsValid(ply) and ply.FakeRagdoll
	if IsValid(rag) and IsValid(rag.hgStumble) then return false end
end)

-- No player input while the legs stumble. Fedhoria's stumble keeps E (its
-- pause key). A steered forced stumble (the neck cut) keeps the movement
-- keys, which its steer function reads.
local MOVE_KEYS = bit.bor(IN_FORWARD, IN_BACK, IN_MOVELEFT, IN_MOVERIGHT)
hook.Add("StartCommand", "HG_StumbleBlockInput", function(ply, cmd)
	local rag = ply.FakeRagdoll
	if not rag or not IsValid(rag) or not cvBlockInput:GetBool() then return end
	local forced = rag.hgStumble
	if forced and IsValid(forced) then
		cmd:SetButtons(forced.Steer and bit.band(cmd:GetButtons(), MOVE_KEYS) or 0)
		if not forced.Steer then cmd:ClearMovement() end
		cmd:SetImpulse(0)
	elseif FedController(rag, "stumble_legs") then
		cmd:SetButtons(bit.band(cmd:GetButtons(), IN_USE))
		cmd:ClearMovement()
		cmd:SetImpulse(0)
	end
end)

timer.Create("HG_StumbleOwner", 0.1, 0, function()
	for _, ply in player.Iterator() do
		local rag = ply.FakeRagdoll
		if IsValid(rag) then
			-- a Fractured system claims the body: Fedhoria lets go at once
			if not rag.ZCityFedhoriaDead and rag.ZCityFedhoriaStarted and Owned(ply, rag) then
				StopFedhoria(rag, "body claimed by neck cut / euphoria / animation")
			end
			-- wound grab: the regular clutch taking a hand over (or the body
			-- being claimed) ends that hand's spring
			if rag.hgWoundGrab then
				local hands = rag.hgWC and rag.hgWC.hands
				for side in pairs(rag.hgWoundGrab) do
					if not IsValid(rag.hgWoundGrab[side]) then
						rag.hgWoundGrab[side] = nil
					elseif hands and hands[side] then
						StopGrab(rag, side)
					end
				end
				if rag.hgWoundGrab and Owned(ply, rag) then StopGrab(rag) end
				if rag.hgWoundGrab and next(rag.hgWoundGrab) == nil then rag.hgWoundGrab = nil end
			end
		end
	end
end)
timer.Remove("HG_WoundGrabHandoff") -- merged into HG_StumbleOwner (lua refresh)

-- hg_stumble_test [forced] (admin/singleplayer)
--   no argument: run forward and ragdoll -> the glue's Fedhoria stumble
--   forced: ragdoll yourself and force a 2 s forced stumble forward
concommand.Add("hg_stumble_test", function(ply, _, args)
	if not IsValid(ply) or not ply:Alive() or not (game.SinglePlayer() or ply:IsAdmin()) then return end
	if args[1] == "forced" then
		if not IsValid(ply.FakeRagdoll) then hg.Fake(ply) end
		timer.Simple(0.1, function()
			if not IsValid(ply) or not IsValid(ply.FakeRagdoll) then return end
			local ctrl = hg.StartRagdollStumble(ply.FakeRagdoll, { time = 2, dir = ply:GetAimVector(), speed = 120 })
			ply:ChatPrint("[hg_stumble_test] forced: " .. (IsValid(ctrl) and "stumbling" or "could not start (models/barney.mdl or bones missing)"))
		end)
		return
	end
	local f = ply:GetAimVector()
	f.z = 0
	f:Normalize()
	ply:SetVelocity(f * 260)
	timer.Simple(0.15, function()
		if IsValid(ply) and ply:Alive() and not IsValid(ply.FakeRagdoll) then hg.Fake(ply) end
	end)
	ply:ChatPrint("[hg_stumble_test] fedhoria (" .. (fedhoria and "loaded" or "NOT loaded") .. "); hg_stumble_debug 1 prints starts/stops")
end)
