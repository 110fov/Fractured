-- Fedhoria-style stumble and wound grab for fake ragdolls.
--
-- STUMBLE: when a player drops into a fake ragdoll while moving, the legs,
-- pelvis and chest are driven by an invisible animated rig (models/barney.mdl)
-- playing walk_all / run_all / sprint_all. The sequence, its move_yaw and its
-- playback rate follow the body's own speed and direction, so the legs keep
-- stepping under the momentum. Each driven bone copies the rig bone's angle
-- *relative to its parent*, so the legs animate around a pelvis that is
-- already tipping over. A downward trace holds the pelvis and chest up off the
-- ground while it is still moving fast enough. Everything fades out over
-- hg_stumble_time seconds, and it ends as soon as anything but a calf or foot
-- hits the world.
--
-- WOUND GRAB: if the fall came right after a hit, each usable hand gets a
-- zero-length spring to the exact hit point on the wounded body part, so the
-- hand flies to the wound during the fall. The springs go away after
-- hg_woundgrab_time seconds, or as soon as the regular wound clutch
-- (sv_wound_clutch.lua) takes that hand over.
--
-- Ported from Fedhoria (stumble_legs.lua + active_ragdoll_controller.lua).
-- Neck cuts, euphoria postures/stiffening and spasms keep priority: the stumble
-- never starts (and stops) on a body one of them owns.

-- TEMPORARILY DISABLED: stumbling (this file and the knockdown stagger in
-- sh_knockdown_stagger.lua) is off until "hg_stumble_enable 1" is typed in the
-- server console. Not saved, no description, so it stays out of sight.
local cvEnable = GetConVar("hg_stumble_enable") or CreateConVar("hg_stumble_enable", "0", FCVAR_NONE, "", 0, 1)
local cvOn = CreateConVar("hg_stumble", "1", FCVAR_ARCHIVE, "Fedhoria-style leg stumble when a moving player is ragdolled: 0 off, 1 on", 0, 1)
local cvTime = CreateConVar("hg_stumble_time", "2", FCVAR_ARCHIVE, "How long the stumble lasts (seconds, fades out)", 0, 10)
local cvMinSpeed = CreateConVar("hg_stumble_minspeed", "60", FCVAR_ARCHIVE, "Minimum body speed for a stumble to start", 0, 1000)
local cvGrab = CreateConVar("hg_woundgrab", "1", FCVAR_ARCHIVE, "Hands spring onto the hit point when a hit drops a player: 0 off, 1 on", 0, 1)
local cvGrabChance = CreateConVar("hg_woundgrab_chance", "0.9", FCVAR_ARCHIVE, "Chance per hand to grab the wound", 0, 1)
local cvGrabTime = CreateConVar("hg_woundgrab_time", "5", FCVAR_ARCHIVE, "How long the wound grab springs last (seconds)", 0, 30)

local MODEL = "models/barney.mdl"
local HIT_WINDOW = 0.75 -- a fall this soon after a hit counts as caused by it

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

local ALLOWED_TOUCH = {
	"ValveBiped.Bip01_R_Calf",
	"ValveBiped.Bip01_R_Foot",
	"ValveBiped.Bip01_L_Calf",
	"ValveBiped.Bip01_L_Foot",
}

local math_atan2, math_pi, math_Clamp, math_max, math_min = math.atan2, math.pi, math.Clamp, math.max, math.min
local vector_origin = vector_origin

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

local function PhysOf(target, boneName)
	local bone = target:LookupBone(boneName)
	if not bone or bone < 0 then return nil end
	local idx = target:TranslateBoneToPhysBone(bone)
	if not idx or idx < 0 then return nil end
	local phys = target:GetPhysicsObjectNum(idx)
	if not IsValid(phys) then return nil end
	return idx, phys
end

-- something else already owns this body: never fight it
local function Owned(ply, rag)
	if not IsValid(rag) then return true end
	local org = IsValid(ply) and ply.organism
	if org and (org.hgNeckSlashActive or (org.hgNeckSlashAt and CurTime() - org.hgNeckSlashAt < 3)) then return true end
	if IsValid(ply) and ply.ZC_Neck then return true end
	local E = hg and hg.Euphoria
	if E and ((E.Active and E.Active[rag]) or (E.Stiffened and E.Stiffened[rag]) or (E.Frozen and E.Frozen[rag])) then return true end
	if IsValid(rag.AnimModule) then return true end
	return false
end

-- ---------------------------------------------------------------------------
-- Controller entity (Fedhoria's active_ragdoll_controller + stumble_legs)
-- ---------------------------------------------------------------------------

local ENT = {}
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "HG Stumble Controller"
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

function ENT:Initialize()
	local target = self.Target
	if not IsValid(target) then
		timer.Simple(0, function() if IsValid(self) then self:Remove() end end)
		return
	end

	self:SetNoDraw(true)
	self:DrawShadow(false)
	self:SetSolid(SOLID_NONE)
	self:SetMoveType(MOVETYPE_NONE)
	self:StartMotionController()
	target:DeleteOnRemove(self)

	self.bone_translate = {}
	self.bone_parent = {}
	self.controlled = {}

	for _, name in ipairs(BONES) do
		local bone = target:LookupBone(name)
		if bone and bone >= 0 then
			local pb = target:TranslateBoneToPhysBone(bone)
			local phys = pb and pb >= 0 and target:GetPhysicsObjectNum(pb)
			if IsValid(phys) then
				bone = target:TranslatePhysBoneToBone(pb)
				self:AddToMotionController(phys)
				phys:Wake()
				self.controlled[#self.controlled + 1] = phys
				self.bone_translate[bone] = self:LookupBone(name)

				local parent = target:GetBoneParent(bone)
				if parent and parent >= 0 then
					local ppb = target:TranslateBoneToPhysBone(parent)
					if ppb and ppb >= 0 then
						parent = target:TranslatePhysBoneToBone(ppb)
						self.bone_parent[bone] = parent
						local pname = target:GetBoneName(parent)
						if pname then self.bone_translate[parent] = self:LookupBone(pname) end
					end
				end
			end
		end
	end

	if #self.controlled == 0 then
		timer.Simple(0, function() if IsValid(self) then self:Remove() end end)
		return
	end

	self.seq_walk = self:LookupSequence("walk_all")
	self.seq_run = self:LookupSequence("run_all")
	self.seq_sprint = self:LookupSequence("sprint_all")
	self.seq_walk_speed = self:GetSequenceMoveDist(self.seq_walk) * self:SequenceDuration(self.seq_walk)
	self.seq_run_speed = self:GetSequenceMoveDist(self.seq_run) * self:SequenceDuration(self.seq_run)
	self.seq_sprint_speed = self:GetSequenceMoveDist(self.seq_sprint) * self:SequenceDuration(self.seq_sprint)
	self:ResetSequence(self:LookupSequence("idle01"))

	self.bone_lthigh = self:LookupBone("ValveBiped.Bip01_L_Thigh")
	self.bone_rthigh = self:LookupBone("ValveBiped.Bip01_R_Thigh")
	self.phys_pelvis = PhysOf(target, "ValveBiped.Bip01_Pelvis")
	self.phys_torso = PhysOf(target, "ValveBiped.Bip01_Spine2")

	self.allowed_touch = {}
	for _, name in ipairs(ALLOWED_TOUCH) do
		local idx = PhysOf(target, name)
		if idx then self.allowed_touch[idx] = true end
	end

	self.Created = CurTime()
	self.max_ang_vel_sqr = 400 * 400

	-- touching the world with anything but the lower legs ends the stumble
	self.PCCB = target:AddCallback("PhysicsCollide", function(ent, data)
		if not IsValid(self) or self.ending then return end
		if not (data.HitEntity and data.HitEntity:IsWorld()) then return end
		if CurTime() - self.Created < 0.1 then return end
		local idx = IsValid(data.PhysObject) and PhysIndex(ent, data.PhysObject) or -1
		if not self.allowed_touch[idx] then
			self.ending = true
			SafeRemoveEntityDelayed(self, 0)
		end
	end)
end

function ENT:OnRemove()
	local target = self.Target
	if IsValid(target) then
		if self.PCCB then target:RemoveCallback("PhysicsCollide", self.PCCB) end
		if target.hgStumble == self then target.hgStumble = nil end
	end
	for _, phys in ipairs(self.controlled or {}) do
		if IsValid(phys) then pcall(self.RemoveFromMotionController, self, phys) end
	end
end

local tilt_ang = Angle(0, 0, 0)
local pelvis_offset = Vector(0, 0, 35)
local torso_offset = Vector(0, 0, 50)
local trace = { output = {} }
local tr = trace.output

-- stumble_legs PhysicsSimulate: false = leave this bone alone this tick
function ENT:StumbleStep(phys, idx, dt)
	local target = self.Target
	local f = 1 - (CurTime() - self.Created) / math_max(cvTime:GetFloat(), 0.01)
	if f <= 0 or cvTime:GetFloat() <= 0 then
		self.ending = true
		SafeRemoveEntityDelayed(self, 0)
		return false
	end

	-- helps reduce excessive twitching
	if phys:GetStress() > 100 then return false end

	if idx == self.phys_torso then
		local phys_pelvis = target:GetPhysicsObjectNum(self.phys_pelvis or 0)
		if not IsValid(phys_pelvis) then return false end
		local vel = phys:GetVelocity()
		vel.z = 0
		vel:Normalize()
		local ang = phys_pelvis:GetAngles()
		ang.p = 0
		ang.r = 0
		local x = ang:Right():Dot(vel)
		local y = ang:Forward():Dot(vel)
		local yaw = 180 * math_atan2(y, x) / math_pi
		if yaw < 90 and yaw > -90 then return false end
	end

	if idx == (self.phys_pelvis or 0) then
		local phys_torso = target:GetPhysicsObjectNum(self.phys_torso or 1)
		if not IsValid(phys_torso) then return false end
		local pos = phys:GetPos()
		local ang = phys:GetAngles()
		local vel = phys_torso:GetVelocity()
		local right, up = ang:Right(), ang:Up()

		-- try keeping balance a little bit better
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
		local pbr = vel:Length2D() / moveDist

		vel.z = 0
		vel:Normalize()
		local fang = phys:GetAngles()
		fang.p = 0
		fang.r = 0
		local x = fang:Right():Dot(vel)
		local y = fang:Forward():Dot(vel)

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
				local div = math_max(moveDist * self:SequenceDuration(), 1)
				local k = math_max(0, 1 - (d / div)) * a

				local v = phys:GetVelocity()
				v.x, v.y = 0, 0
				v.z = v.z * k
				phys:ApplyForceCenter(-v * phys:GetMass() * f)

				v = phys_torso:GetVelocity()
				v.x, v.y = 0, 0
				v.z = v.z * k
				phys_torso:ApplyForceCenter(-v * phys_torso:GetMass() * f)
				return false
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
			-- in the air: nothing to stumble on
			self.ending = true
			SafeRemoveEntityDelayed(self, 0)
		end

		return false
	end

	return true, f
end

function ENT:PhysicsSimulate(phys, dt)
	if self.ending or not IsValid(phys) then return SIM_NOTHING end
	local target = self.Target
	if not IsValid(target) then return SIM_NOTHING end

	local ok, err = pcall(function()
		local idx = PhysIndex(target, phys)
		if idx < 0 then return end

		local drive, factor = self:StumbleStep(phys, idx, dt)
		if drive == false then return end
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
		if ang_vel:LengthSqr() > self.max_ang_vel_sqr then
			ang_vel:Normalize()
			ang_vel:Mul(400)
		end
		if ang_vel.x == ang_vel.x and ang_vel.y == ang_vel.y and ang_vel.z == ang_vel.z then
			phys:AddAngleVelocity(ang_vel)
		end
	end)
	if not ok then
		self.ending = true
		SafeRemoveEntityDelayed(self, 0)
		print("[hg_stumble] stopped: " .. tostring(err))
	end
	return SIM_NOTHING
end

scripted_ents.Register(ENT, "hg_stumble_controller")

-- ---------------------------------------------------------------------------
-- Wound grab (Fedhoria stumble_legs Init)
-- ---------------------------------------------------------------------------

local HAND = { L = "ValveBiped.Bip01_L_Hand", R = "ValveBiped.Bip01_R_Hand" }
-- a hand never grabs its own arm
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
	if org and org.otrub then return end -- out cold: no reaction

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

-- the regular clutch taking a hand over (or the body being claimed by
-- something else) ends that hand's spring
timer.Create("HG_WoundGrabHandoff", 0.1, 0, function()
	for _, ply in player.Iterator() do
		local rag = ply.FakeRagdoll
		if IsValid(rag) and rag.hgWoundGrab then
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
end)

-- ---------------------------------------------------------------------------
-- Starting
-- ---------------------------------------------------------------------------

local modelOk
local function StartStumble(ply, rag)
	if not cvEnable:GetBool() then return end
	if not cvOn:GetBool() or cvTime:GetFloat() <= 0 then return end
	if IsValid(rag.hgStumble) or rag.hgStumbleDone then return end
	if modelOk == nil then modelOk = util.IsValidModel(MODEL) end
	if not modelOk then return end

	local pidx, pelvis = PhysOf(rag, "ValveBiped.Bip01_Pelvis")
	if not pelvis then return end
	if pelvis:GetVelocity():Length2D() < cvMinSpeed:GetFloat() then return end

	local ctrl = ents.Create("hg_stumble_controller")
	if not IsValid(ctrl) then return end
	ctrl.Target = rag
	ctrl:SetModel(MODEL)
	ctrl:SetPos(rag:GetPos())
	ctrl:Spawn()
	ctrl:Activate()
	if IsValid(ctrl) then
		rag.hgStumble = ctrl
		rag.hgStumbleDone = true -- once per body
	end
end

local function OnFall(ply, rag)
	-- a motion controller cannot be spawned from inside a physics callback,
	-- and the fake body gets its velocity a moment after it is made
	timer.Simple(0, function()
		if not IsValid(ply) or not IsValid(rag) or not rag:IsRagdoll() then return end
		if Owned(ply, rag) then return end
		StartGrab(ply, rag)
		StartStumble(ply, rag)
	end)
end

hook.Add("Fake", "HG_Stumble", function(ply, rag)
	if IsValid(ply) and IsValid(rag) then OnFall(ply, rag) end
end)

-- dying straight into a body (no fake before) stumbles too
hook.Add("RagdollDeath", "HG_Stumble", function(ply, rag)
	if not IsValid(ply) or not IsValid(rag) or rag.hgStumbleDone then return end
	local born = rag.hgFakeStartTime or (rag.GetCreationTime and rag:GetCreationTime())
	if born and CurTime() - born > 0.3 then return end
	OnFall(ply, rag)
end)

-- remember where the hit landed
hook.Add("EntityTakeDamage", "HG_WoundGrabHit", function(ent, dmg)
	if not ent:IsPlayer() then return end
	if dmg:IsFallDamage() or dmg:IsDamageType(DMG_BURN + DMG_BLAST + DMG_DROWN + DMG_POISON + DMG_RADIATION + DMG_NERVEGAS + DMG_CRUSH) then return end
	local pos = dmg:GetDamagePosition()
	if not pos or pos == vector_origin then return end
	if pos:DistToSqr(ent:WorldSpaceCenter()) > 60 * 60 then return end
	ent.hgLastHitPos = pos
	ent.hgLastHitAt = CurTime()
end)

-- while the legs stumble the player does not steer the body or get up
hook.Add("CanControlFake", "HG_Stumble", function(ply, rag)
	if IsValid(rag) and IsValid(rag.hgStumble) then return false end
end)

hook.Add("Should Fake Up", "HG_Stumble", function(ply)
	local rag = IsValid(ply) and ply.FakeRagdoll
	if IsValid(rag) and IsValid(rag.hgStumble) then return false end
end)

-- something else claims the body mid-stumble: let go at once
timer.Create("HG_StumbleOwner", 0.1, 0, function()
	for _, ply in player.Iterator() do
		local rag = ply.FakeRagdoll
		if IsValid(rag) and IsValid(rag.hgStumble) and Owned(ply, rag) then
			rag.hgStumble.ending = true
			rag.hgStumble:Remove()
		end
	end
end)
