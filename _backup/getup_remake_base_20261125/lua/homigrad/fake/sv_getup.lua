local PELVIS_BONE = "ValveBiped.Bip01_Pelvis"
local HEAD_BONE = "ValveBiped.Bip01_Head1"
local ANIM_MODEL = "models/mixamomovementanims.mdl"

if SERVER then print("[meleecity] getup full-clip handoff v11 loaded") end

if SERVER and resource and resource.AddFile then
	resource.AddFile(ANIM_MODEL)
end
local SEQ_FRONT = "wos_mma_standup_front01"
local SEQ_BACK = "wos_mma_standup_back01"
local SEQ_KIPUP = "wos_mma_kipup"
local GETUP_LENGTHS = {
	[SEQ_FRONT] = 142 / 30,
	[SEQ_BACK] = 52 / 30,
	[SEQ_KIPUP] = 49 / 30,
}
local KIPUP_CHANCE = 0.07
local FRONT_GETUP_RATE = 1.0
local LYING_DOT = 0.35
local LYING_BONE_DOT = 0.3
local LYING_GROUND_DIST = 40
local MIN_BODY_AXIS = 16
local MIN_SHOULDER_AXIS = 1
local DISORIENT_MIN = 2
local DISORIENT_MAX = 6
local FAIL_CHANCE_MIN = 0.05
local FAIL_CHANCE_MAX = 0.75
local FAIL_PROGRESS_MIN = 0.5
local FAIL_PROGRESS_RANGE = 0.3
local IMMOB_MIN = 10
local IMMOB_MAX = 30
local MAX_SLOWDOWN = 0.45
local RAISE_TIME = 0.5
local ARM_SLOWDOWN = 0.55
local BRAIN_DAMAGE_DIS = 0.05
local DISRUPT_MAX = 40
local BLUNT_MUL = 1.5
local IMPACT_MIN = 400
local IMPACT_MUL = 1 / 15
local KICK_CANCEL_CHANCE = 0.8
local PUNCH_CANCEL_CHANCE = 0.2
local HEAVY_DAMAGE_MIN = 22
local HEAVY_WEAPON_WEIGHT = 2.5
local KNOCKDOWN_TIME = 1.0
local PAIN_MIN = 50
local PAIN_MAX = 100
local PAIN_SLOWDOWN = 0.15
local PAIN_WOBBLE = 0.5
local PAIN_CUR_WEIGHT = 0.6
local PAIN_AVG_WEIGHT = 0.4

local function DebugPrint(...)
	if GetConVar("developer"):GetInt() >= 2 then
		print("[GetupAnim]", ...)
	end
end

-- Getup audio. One random clip starts with the animation and is cut the
-- instant the player is stood up (or the getup is cancelled).
local GETUP_SOUNDS = { "getup_1.mp3", "getup_2.wav", "getup_3.wav", "getup_4.wav" }
local cvGetupSoundVolume = CreateConVar("hg_getup_sound_volume", "0.55", FCVAR_ARCHIVE,
	"Getup effort audio volume", 0.1, 1)

if SERVER and resource and resource.AddFile then
	for _, path in ipairs(GETUP_SOUNDS) do
		resource.AddFile("sound/" .. path)
	end
end
for _, path in ipairs(GETUP_SOUNDS) do
	util.PrecacheSound(path)
end

local function StopGetupSound(ply)
	if not IsValid(ply) then return end
	local path = ply.hgGetupSoundPath
	if path then
		ply:StopSound(path)
		ply.hgGetupSoundPath = nil
	end
end

local function PlayGetupSound(ply)
	if not SERVER or not IsValid(ply) then return end
	StopGetupSound(ply)
	local path = GETUP_SOUNDS[math.random(#GETUP_SOUNDS)]
	ply.hgGetupSoundPath = path
	ply:EmitSound(path, 70, math.random(97, 103), cvGetupSoundVolume:GetFloat(), CHAN_AUTO)
end

local function ClearGetup(ply)
	StopGetupSound(ply)
	ply.InGetup = nil
	ply.GetupAnim = nil
	ply.GetupRaising = nil
	ply.GetupFinishAt = nil
	ply.Disrupt = nil
	ply:SetNWFloat("InGetup", 0)
	ply:SetNWEntity("GetupAnim", NULL)
end

-- A body being actively held (hand weld, leg grab, physgun) must not start a
-- getup. This is what lets another player physically hold someone down. Do not
-- count the body's own wound-clutch / grip welds as an external hold.
local function IsHeldByPlayer(rag)
	if not IsValid(rag) then return false end
	if IsValid(rag.hgLegGrab) then return true end
	if rag.IsPlayerHolding and rag:IsPlayerHolding() then return true end

	if constraint and constraint.FindConstraints then
		local welds = constraint.FindConstraints(rag, "Weld")
		local owner = hg.RagdollOwner and hg.RagdollOwner(rag) or rag.ply
		for key, value in pairs(welds or {}) do
			local weld = IsValid(value) and value or (IsValid(key) and key) or nil
			if IsValid(weld) then
				local other = (weld.Ent1 == rag) and weld.Ent2 or weld.Ent1
				local otherOwner = IsValid(other) and other
					and ((other:IsPlayer() and other) or (hg.RagdollOwner and hg.RagdollOwner(other)))
				if IsValid(otherOwner) and otherOwner:IsPlayer() and otherOwner ~= owner then
					return true
				end
			end
		end
	end

	-- Some builds do not expose constraint.Ent1/Ent2 through FindConstraints.
	-- Check the fake-hand welds on every other player's body directly.
	for _, other in ipairs(player.GetAll()) do
		local otherRag = other.FakeRagdoll
		if IsValid(otherRag) and otherRag ~= rag then
			for _, key in ipairs({ "ConsLH", "ConsRH", "envConsLH_auto", "envConsRH_auto" }) do
				local cons = otherRag[key]
				if IsValid(cons) and (cons.Ent1 == rag or cons.Ent2 == rag) then
					return true
				end
			end
		end
	end
	return false
end

-- Last-resort unstick for a completed animation whose FakeUp handoff failed.
-- Reproduces only the safe part of hg.FakeUp's instant branch: show the player,
-- restore walking, drop the fake body. It does not respawn or reset health.
local function HardUnfake(ply)
	if not IsValid(ply) or not ply:Alive() then return end
	local rag = ply.FakeRagdoll
	if not IsValid(rag) or IsValid(rag.hgLegGrab) then return end

	if IsValid(ply.GetupAnim) and hg.CancelGetup then hg.CancelGetup(ply) end

	ply.FakeRagdollOld = rag
	ply.OldRagdoll = rag
	ply.FakeRagdoll = nil
	if ply.SetNWEntity then
		ply:SetNWEntity("FakeRagdollOld", rag)
		ply:SetNWEntity("FakeRagdoll", NULL)
	end
	if hg.ragdollFake then hg.ragdollFake[ply] = nil end

	ply:SetNoDraw(false)
	ply:DrawWorldModel(true)
	ply:DrawShadow(true)
	ply:SetRenderMode(RENDERMODE_NORMAL)
	ply:SetCollisionGroup(COLLISION_GROUP_PLAYER)
	ply:SetMoveType(MOVETYPE_WALK)

	if IsValid(rag) then
		rag:SetNWEntity("ply", NULL)
		rag:Remove()
	end

	if ply.SetNWFloat then ply:SetNWFloat("InGetup", 0) end
	ply.InGetup = nil
	ply.GetupAnim = nil
	ply.GetupRaising = nil
	ErrorNoHalt("[GetupAnim] hard unfake fallback used for " .. tostring(ply) .. "\n")
end

-- The handoff from the animation to the standing player has to be idempotent.
-- A failed FakeUp used to leave the body frozen in its final pose until the
-- watchdog ran (or forever, if the watchdog was blocked). Retry once, and log
-- the real Lua error instead of swallowing it.
local function ForceStand(ply)
	if not IsValid(ply) or not ply:Alive() then return end
	StopGetupSound(ply)
	local rag = ply.FakeRagdoll
	if not IsValid(rag) then return end

	local ok, err = pcall(hg.FakeUp, ply, true, true, true)
	if not ok then
		ErrorNoHalt("[GetupAnim] FakeUp failed: " .. tostring(err) .. "\n")
	end

	if IsValid(ply) and IsValid(ply.FakeRagdoll) then
		timer.Simple(0.15, function()
			if not IsValid(ply) or not ply:Alive() or ply.FakeRagdoll ~= rag then return end
			local ok2, err2 = pcall(hg.FakeUp, ply, true, true, true)
			if not ok2 then
				ErrorNoHalt("[GetupAnim] FakeUp retry failed: " .. tostring(err2) .. "\n")
			end
		end)
	end

	-- If the handoff is still stuck after the retry, force the body out of the
	-- fake state rather than leaving the player frozen in the final pose.
	timer.Simple(0.5, function()
		if not IsValid(ply) or not ply:Alive() or ply.FakeRagdoll ~= rag then return end
		local org = ply.organism
		if org and (org.otrub or (org.stun or 0) > CurTime()) then return end
		if IsValid(rag.hgLegGrab) then return end
		HardUnfake(ply)
	end)
end

-- A getup must own the whole skeleton. Hand welds (wound grabs, environment
-- grabs, a grabbed ledge or prop) keep pinning a hand to the world while the
-- animation pulls the body up, which stretches the arm and leaves the getup
-- looking broken. Release every grab constraint before the animator starts.
local function ReleaseGrabConstraints(rag)
	if not IsValid(rag) then return end

	if hg.ResetWoundClutch then pcall(hg.ResetWoundClutch, rag) end

	for _, key in ipairs({ "ConsLH", "ConsRH", "envConsLH_auto", "envConsRH_auto" }) do
		local cons = rag[key]
		if IsValid(cons) then pcall(function() cons:Remove() end) end
		rag[key] = nil
	end

	for _, key in ipairs({ "envAnchorLH", "envAnchorRH" }) do
		local anchor = rag[key]
		if IsValid(anchor) then pcall(function() anchor:Remove() end) end
		rag[key] = nil
	end

	-- Incoming grabs (another fake hand welded to this body, a wound grab)
	-- live on the attacker's ragdoll, not ours. Remove the welds connected to
	-- this ragdoll so the getup cannot drag the grabbed limb away from the
	-- attacker and stretch it.
	if constraint and constraint.FindConstraints then
		local welds = constraint.FindConstraints(rag, "Weld")
		for key, value in pairs(welds or {}) do
			-- Depending on the build this table can be an array of constraint
			-- entities or a map keyed by them.
			local weld = IsValid(value) and value or (IsValid(key) and key) or nil
			if IsValid(weld) then pcall(function() weld:Remove() end) end
		end
	end

	rag.envGrabEndTime = 0
	rag.LHHoldStart = nil
	rag.RHHoldStart = nil
end
hg.ReleaseGetupGrabConstraints = ReleaseGrabConstraints

function hg.CancelGetup(ply)
	timer.Remove("GetupRaise" .. ply:EntIndex())
	ply.GetupFinishAt = nil
	if ply.GetupRaising then
		ply.GetupRaising = nil
		ply:ConCommand("-use")
	end
	local anm = ply.GetupAnim
	if IsValid(anm) then
		-- One line per cancelled getup. If a getup stops before its final
		-- frame, this shows the clip, cycle and elapsed time at the cancel so
		-- the cause (damage, grab, knockdown, another mode) is identifiable.
		local cycle = -1
		if anm.GetCycle then
			local ok, value = pcall(anm.GetCycle, anm)
			if ok and tonumber(value) then cycle = value end
		end
		print(string.format("[GetupAnim] cancel %s cycle=%.2f elapsed=%.2f/%.2f",
			tostring(anm.Seq), cycle,
			tonumber(anm.Elapsed) or -1, tonumber(anm.Duration) or -1))
		if anm.End then
			anm:End(true)
		else
			anm:Remove()
		end
		ClearGetup(ply)
		return
	end
	ClearGetup(ply)
end

local function GetupTarget(ply)
	if IsValid(ply.GetupAnim) then return ply.GetupAnim end
	if ply.GetupRaising then return ply end
end

local function IsKick(attacker, dmginfo)
	if not IsValid(attacker) or not attacker:IsPlayer() then return false end
	if (attacker:GetNWFloat("InDropkick", 0)) > CurTime()
		or (attacker:GetNWFloat("InLegKick", 0)) > CurTime() then
		return true
	end

	-- Fake ragdoll kicks use the ragdoll as the damage inflictor instead of
	-- the standing leg-kick NetVar.
	if dmginfo then
		local inflictor = dmginfo:GetInflictor()
		if IsValid(inflictor) then
			if IsValid(attacker.FakeRagdoll) and inflictor == attacker.FakeRagdoll then
				return true
			end
			if inflictor:IsRagdoll() and hg.RagdollOwner and hg.RagdollOwner(inflictor) == attacker then
				return true
			end
		end
	end

	return false
end

local RARM_BONE = "ValveBiped.Bip01_R_UpperArm"
local LARM_BONE = "ValveBiped.Bip01_L_UpperArm"
local SPINE_BONE = "ValveBiped.Bip01_Spine2"
local WALL_LEAN_DIST = 16
local WALL_NORMAL_DOT = 0.5

local function GetDamageAttacker(dmginfo)
	local attacker = dmginfo:GetAttacker()
	if not IsValid(attacker) then return end
	if attacker:IsPlayer() then return attacker end
	if attacker:IsRagdoll() and hg.RagdollOwner then return hg.RagdollOwner(attacker) end
end

local function GetDamageWeapon(dmginfo, attacker)
	local inflictor = dmginfo:GetInflictor()
	if IsValid(inflictor) and inflictor:IsWeapon() then return inflictor end
	if IsValid(attacker) and attacker.GetActiveWeapon then
		local wep = attacker:GetActiveWeapon()
		if IsValid(wep) then return wep end
	end
end

local function IsHeavyHit(dmginfo, attacker, dmg)
	-- Shots and explosives always put a rising player back down.
	if dmginfo:IsDamageType(DMG_BULLET)
		or dmginfo:IsDamageType(DMG_BUCKSHOT)
		or dmginfo:IsDamageType(DMG_BLAST)
		or (DMG_VEHICLE and dmginfo:IsDamageType(DMG_VEHICLE)) then
		return true
	end

	if dmg >= HEAVY_DAMAGE_MIN then return true end

	local wep = GetDamageWeapon(dmginfo, attacker)
	if IsValid(wep) then
		local stored = weapons.GetStored(wep:GetClass())
		local weight = tonumber((stored and stored.weight) or wep.weight) or 0
		if weight >= HEAVY_WEAPON_WEIGHT then return true end
	end

	return false
end

local function Knockdown(ply, attacker, reason)
	if not IsValid(ply) then return end
	local rag = ply.FakeRagdoll
	if not IsValid(rag) then return end

	-- Push the body away from the attacker before releasing the animation, then
	-- keep everyone (humans and bots) from instantly retrying the getup.
	local dir = vector_up
	if IsValid(attacker) and attacker ~= ply then
		local away = rag:WorldSpaceCenter() - attacker:GetPos()
		away.z = 0
		if away:LengthSqr() > 1 then dir = away:GetNormalized() end
	end

	local phys = rag:GetPhysicsObject()
	if IsValid(phys) then
		phys:Wake()
		phys:EnableMotion(true)
	end

	if hg.CancelGetup then hg.CancelGetup(ply) end
	if not IsValid(ply) then return end

	-- Cancel first: the getup animator releases its shadow controls in Remove.
	-- Applying the bump afterwards is what actually lets the body fall instead
	-- of being caught by the animation's last hold.
	if IsValid(phys) then
		if reason == "leg grab" then
			-- Do not pop the body upward like a normal knockdown. A pulled
			-- leg should drop the pelvis; the leg itself is pulled by
			-- sv_leg_grab.
			local vel = phys:GetVelocity()
			phys:SetVelocity(Vector(vel.x, vel.y, math.min(vel.z, 0) - 60))
			phys:ApplyForceCenter(dir * math.Rand(40, 80) + Vector(0, 0, -90))
		else
			phys:ApplyForceCenter(dir * math.Rand(160, 240) + vector_up * math.Rand(30, 70))
		end
	end

	ply.GetupKnockdownUntil = CurTime() + KNOCKDOWN_TIME
	ply.fakecd = math.max(ply.fakecd or 0, CurTime() + KNOCKDOWN_TIME)
	if hg.LightStunPlayer then pcall(hg.LightStunPlayer, ply, 1.0) end

	DebugPrint("knocked down (" .. tostring(reason) .. ")")
end

-- Shared by the physical leg-grab interaction and other systems.
function hg.IsGettingUp(ply)
	if not IsValid(ply) then return false end
	if IsValid(ply.GetupAnim) or ply.GetupRaising then return true end
	return (ply.GetNWFloat and (ply:GetNWFloat("InGetup", 0) or 0) > CurTime()) or false
end

hg.KnockdownGetup = Knockdown

-- Resolve the player behind a body so a grab can cancel an in-progress getup.
local function GetBodyOwner(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	local owner = hg.RagdollOwner and hg.RagdollOwner(ent)
	if IsValid(owner) and owner:IsPlayer() then return owner end
	local ply = ent.ply
	if IsValid(ply) and ply:IsPlayer() then return ply end
end

-- Called whenever a hand weld, leg grab or other physical hold lands on a
-- body that is currently standing up. Being grabbed mid-getup must cancel it
-- exactly like being shot: the animation cannot fight the constraint.
function hg.CancelGetupOnGrab(target, grabber, reason)
	local rag
	if IsValid(target) then
		if target:IsPlayer() then
			rag = target.FakeRagdoll
		elseif target:IsRagdoll() then
			rag = target
		end
	end
	if not IsValid(rag) then return false end

	local owner = GetBodyOwner(rag)
	if not IsValid(owner) then return false end
	if not hg.IsGettingUp(owner) then return false end

	DebugPrint("grabbed mid-getup (" .. tostring(reason) .. "), cancelling")
	Knockdown(owner, grabber, reason or "grab")
	return true
end

-- Snapshot the welds that existed when the getup started so the watcher below
-- can tell a stale constraint from a fresh grab.
-- A new weld on the rising body is handled at the grab sites themselves
-- (sv_control's hand grab, sv_leg_grab, physgun/gravity-gun pickup). The old
-- periodic weld watcher here false-positive-cancelled getups that were still
-- playing, so it is intentionally gone.

local function GetLyingSeqBones(rag)
	local rArm = rag:LookupBone(RARM_BONE)
	local lArm = rag:LookupBone(LARM_BONE)
	local pelvis = rag:LookupBone(PELVIS_BONE)
	local head = rag:LookupBone(HEAD_BONE)
	if not (rArm and lArm and pelvis and head) then return end

	local rpos = rag:GetBonePosition(rArm)
	local lpos = rag:GetBonePosition(lArm)
	local ppos = rag:GetBonePosition(pelvis)
	local hpos = rag:GetBonePosition(head)
	if not (rpos and lpos and ppos and hpos) then return end

	local bodyAxis = hpos - ppos
	if bodyAxis:LengthSqr() < MIN_BODY_AXIS then return end
	bodyAxis:Normalize()

	local sideAxis = rpos - lpos
	if sideAxis:LengthSqr() < MIN_SHOULDER_AXIS then return end
	sideAxis:Normalize()

	local frontAxis = bodyAxis:Cross(sideAxis)

	local seq
	if frontAxis.z > LYING_BONE_DOT then
		seq = SEQ_BACK
	elseif frontAxis.z < -LYING_BONE_DOT then
		seq = SEQ_FRONT
	end
	if not seq then return end

	local spine = rag:LookupBone(SPINE_BONE)
	local spos = spine and rag:GetBonePosition(spine)
	if spos then
		local tr = util.TraceLine({
			start = spos,
			endpos = spos - frontAxis * WALL_LEAN_DIST,
			filter = {rag},
			mask = MASK_SOLID,
		})
		if tr.Hit and math.abs(tr.HitNormal.z) < WALL_NORMAL_DOT then
			DebugPrint("leaning against wall")
			return
		end
	end

	return seq
end

local function GetLyingSeq(rag)
	local att = rag:GetAttachment(rag:LookupAttachment("eyes"))
	local fwd = att and att.Ang:Forward()
	if fwd then
		if fwd.z > LYING_DOT then return SEQ_BACK end
		if fwd.z < -LYING_DOT then return SEQ_FRONT end
	end
	return GetLyingSeqBones(rag)
end

local function IsOnGround(rag, ply)
	local pelvis = rag:LookupBone(PELVIS_BONE)
	local pos = pelvis and rag:GetBonePosition(pelvis)
	if not pos then
		-- An animation-only / freshly created ragdoll can have a stale bone
		-- cache for one tick; do not refuse the getup solely because of it.
		return rag.IsOnGround and rag:IsOnGround() or false
	end

	-- Full-solid trace catches the world, props and other ragdolls. The old
	-- brush-only trace made a body resting on a corpse or a prop look airborne,
	-- so the getup was skipped and the player popped upright with no animation.
	local tr = util.TraceLine({
		start = pos,
		endpos = pos - Vector(0, 0, math.max(LYING_GROUND_DIST, 64)),
		filter = { rag, ply },
		mask = MASK_SOLID,
	})
	if tr.Hit then return true end

	-- A body can still be held just off the floor by its own limbs or a nearby
	-- ragdoll; accept the ragdoll's own grounded state as a fallback.
	return rag.IsOnGround and rag:IsOnGround() or false
end

local function GetBonePosAng(ent, bone)
	if not IsValid(ent) or not bone or bone < 0 then return end

	-- Animation-only models can have a valid skeleton but an empty server
	-- bone-position cache, making GetBonePosition return nil. Try the bone
	-- matrix first (after SetupBones) and fall back to the old path.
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

local function SampleBodyAxis(ent, pelvis, head)
	local ppos = GetBonePosAng(ent, pelvis)
	local hpos = GetBonePosAng(ent, head)
	if not ppos or not hpos then return end
	local axis = Vector(hpos.x - ppos.x, hpos.y - ppos.y, 0)
	if axis:LengthSqr() < MIN_BODY_AXIS then return end
	return axis
end

local function PrepareGetup(anm, rag, seq)
	anm:SetModel(ANIM_MODEL)
	local seqId = anm:LookupSequence(seq)
	if (not seqId or seqId < 0) and string.sub(seq, 1, 1) ~= "@" then
		seqId = anm:LookupSequence("@" .. seq)
	end
	if not seqId or seqId < 0 then DebugPrint("sequence missing: " .. seq) return end
	anm:ResetSequence(seqId)
	anm:SetCycle(0)
	-- Keep the sequence clock alive. A playback rate of 0 makes FrameAdvance
	-- a no-op on a dedicated server, leaving the bone cache stuck on the
	-- first frame (the getup then looked like it never started).
	if anm.SetPlaybackRate then pcall(anm.SetPlaybackRate, anm, 1) end
	if anm.FrameAdvance then pcall(anm.FrameAdvance, anm, 0.01) end
	if anm.SetupBones then pcall(anm.SetupBones, anm) end

	local gPelvis = anm:LookupBone(PELVIS_BONE)
	local gHead = anm:LookupBone(HEAD_BONE)
	local rPelvis = rag:LookupBone(PELVIS_BONE)
	local rHead = rag:LookupBone(HEAD_BONE)
	if not (gPelvis and gHead and rPelvis and rHead) then DebugPrint("bones missing") return end

	local gAxis = SampleBodyAxis(anm, gPelvis, gHead)
	local rAxis = SampleBodyAxis(rag, rPelvis, rHead)
	if not gAxis or not rAxis then DebugPrint("degenerate body axis") return end

	local yaw = math.NormalizeAngle(rAxis:Angle().yaw - gAxis:Angle().yaw)

	local gpelvis = GetBonePosAng(anm, gPelvis)
	local rmatrix = rag:GetBoneMatrix(rPelvis)
	if not gpelvis or not rmatrix then DebugPrint("pelvis sample failed") return end

	local pelvisOffset = gpelvis - anm:GetPos()
	pelvisOffset:Rotate(Angle(0, yaw, 0))

	return yaw, rmatrix:GetTranslation() - pelvisOffset
end

local function StartGetupDebug(ply, rag, anm)
	local key = "GetupDebug" .. ply:EntIndex()
	timer.Remove(key)
	timer.Create(key, 0.5, 0, function()
		if not IsValid(ply) or not IsValid(rag) or not IsValid(anm) then timer.Remove(key) return end
		if (ply:GetNWFloat("InGetup", 0)) <= CurTime() then timer.Remove(key) return end
		local gpos = anm.PelvisBone and anm:GetBonePosition(anm.PelvisBone)
		local rphys = rag:GetPhysicsObjectNum(0)
		local rpos = IsValid(rphys) and rphys:GetPos()
		print("[GetupAnim]", "cycle", math.Round(anm:GetCycle(), 2),
			"ghost", gpos and math.Round(gpos.x) .. " " .. math.Round(gpos.y) .. " " .. math.Round(gpos.z) or "nil",
			"rag", rpos and math.Round(rpos.x) .. " " .. math.Round(rpos.y) .. " " .. math.Round(rpos.z) or "nil")
	end)
end

local function CanKipup(org)
	if not org then return false end
	if (org.disorientation or 0) > DISORIENT_MIN then return false end
	if (org.lleg or 0) >= 1 or (org.rleg or 0) >= 1 or org.llegdislocation or org.rlegdislocation then return false end
	return true
end

-- Prefer the same physical ragdoll animator the WWE moves use. It drives
-- every ragdoll limb toward the ghost pose with ComputeShadowControl, so it
-- does not depend on the server bone-position cache that the old teleporting
-- getup animator needed.
-- The old getup always used the lying body's head-pelvis axis. That made the
-- character stand in whatever direction the body happened to be facing, not
-- where the player was aiming. Use the view yaw for players, and the aim yaw
-- for bots (whose eye angles are often stale).
local function GetGetupYaw(ply, fallback)
	if not IsValid(ply) then return fallback end

	if ply.IsBot and ply:IsBot() then
		local aim = ply.GetAimVector and ply:GetAimVector()
		if aim and aim:LengthSqr() > 0.001 then return aim:Angle().yaw end
	end

	local ang = ply.EyeAngles and ply:EyeAngles()
	if ang then return ang.yaw end

	local aim = ply.GetAimVector and ply:GetAimVector()
	if aim and aim:LengthSqr() > 0.001 then return aim:Angle().yaw end

	return fallback
end

local function StartWWEGetup(ply, rag, seq, rate, wobble, painWobble)
	local anm = ents.Create("wwe_ragdoll_anim")
	if not IsValid(anm) then return false end
	anm:Spawn()

	local pelvis = rag:LookupBone(PELVIS_BONE)
	local ppos = pelvis and GetBonePosAng(rag, pelvis) or rag:GetPos()
	local head = rag:LookupBone(HEAD_BONE)
	local hpos = head and GetBonePosAng(rag, head) or nil
	local yaw = rag:GetAngles().yaw
	if ppos and hpos then
		local axis = hpos - ppos
		if axis:LengthSqr() > 1 then yaw = axis:Angle().yaw end
	end
	yaw = GetGetupYaw(ply, yaw)

	-- Prefer the player model when DynaBase has merged the mixamo sequences
	-- into it. That is exactly the path the WWE moves use (player model +
	-- merged extension), with a real player bone cache and its sequence clock,
	-- instead of the standalone animation-only model.
	local animModel = ANIM_MODEL
	if IsValid(ply) and ply.LookupSequence and ply.GetModel then
		local playerSeq = ply:LookupSequence(seq)
		if playerSeq and playerSeq >= 0 then
			animModel = ply:GetModel()
		end
	end
	anm:SetModel(animModel)
	local seqId = anm:LookupSequence(seq)
	if (not seqId or seqId < 0) and string.sub(seq, 1, 1) ~= "@" then
		seqId = anm:LookupSequence("@" .. seq)
	end
	local seqDur = seqId and seqId >= 0 and anm:SequenceDuration(seqId) or nil
	local engineDur = seqDur
	-- Source frame counts (142 / 52 / 49 at 30 fps) are only a sanity floor.
	-- If the engine plays the animation on a 40 fps clock its real duration is
	-- 3/4 of those numbers; forcing the source length leaves the last frame
	-- held while the timer keeps running. Use the engine's own duration unless
	-- it is clearly bogus.
	local knownDur = GETUP_LENGTHS[string.gsub(seq, "^@", "")]
		or (WWE and WWE.SequenceDurations and WWE.SequenceDurations[string.gsub(seq, "^@", "")])
		or (WWE and WWE.SequenceDurations and WWE.SequenceDurations[seq])
	if knownDur and (not seqDur or seqDur < knownDur * 0.35) then
		seqDur = knownDur
	end
	if not seqDur or seqDur <= 0.05 then seqDur = knownDur end
	if not seqDur or seqDur <= 0.05 then seqDur = nil end

	-- The animation model's origin is at the feet while its pelvis bone sits
	-- roughly 35 units above it. Feeding ppos (the ragdoll pelvis) directly to
	-- Setup as the entity origin lifted the entire ghost by that offset and
	-- made the animator pull the legs/hips toward a floating pelvis (the
	-- visible rubber-band stretch). Sample the first animation frame and
	-- subtract the model-space pelvis offset, exactly like PrepareGetup does
	-- for the fallback animator.
	-- Fall back to the ragdoll's own origin (at the feet), not the pelvis. If
	-- the ghost bone cache is stale, starting the ghost at the pelvis lifts the
	-- whole animation ~35 units into the air and makes every target unreachable.
	local origin = rag:GetPos()
	if seqId and seqId >= 0 then
		anm:SetPos(Vector(0, 0, 0))
		anm:SetAngles(Angle(0, 0, 0))
		anm:ResetSequence(seqId)
		anm:SetCycle(0)
		if anm.SetPlaybackRate then pcall(anm.SetPlaybackRate, anm, 1) end
		if anm.FrameAdvance then pcall(anm.FrameAdvance, anm, 0.01) end
		if anm.SetupBones then pcall(anm.SetupBones, anm) end

		local gPelvis = anm:LookupBone(PELVIS_BONE)
		local gpos = gPelvis and GetBonePosAng(anm, gPelvis)
		if gpos and gpos:LengthSqr() > 0.01 then
			local offset = gpos - anm:GetPos()
			-- A stale/empty bone cache can return world zero. Never use an
			-- absurd offset as the animation origin; a zero offset means the
			-- bone was not sampled and the feet-origin fallback is correct.
			if offset:Length() > 1 and offset:Length() < 128 then
				offset:Rotate(Angle(0, yaw, 0))
				origin = ppos - offset
			end
		end
	end

	DebugPrint("wwe origin offset " .. math.Round((origin - ppos):Length(), 1)
		.. " yaw " .. math.Round(yaw, 1))

	-- Block the wound clutch/fake control for the same tick the animation is
	-- created, before the first Think has a chance to run.
	rag.AnimModule = anm

	local ok = anm:Setup(rag, animModel, seq, {
		pos = origin,
		angles = Angle(0, yaw, 0),
		rate = rate,
		lengthSource = ply,
		cycleEnd = 1,
		duration = seqDur and (seqDur / math.max(rate, 0.05)) or nil,
		onFinish = function(anim, body)
			local owner = IsValid(body) and (hg.RagdollOwner(body) or anim.Player) or nil
			if not IsValid(owner) and IsValid(anim.Player) then owner = anim.Player end
			if IsValid(owner) then
				if (owner.GetupKnockdownUntil or 0) > CurTime()
					or (IsValid(body) and IsValid(body.hgLegGrab)) then
					ClearGetup(owner)
					return
				end
				-- Do not let hg.FakeUp treat this as a mid-animation cancel.
				-- The ragdoll has already been snapped to the final pose.
				ClearGetup(owner)
				-- The animation already ends on the exact standing pose, so
				-- hand off instantly. Keeping the old ragdoll alive for the
				-- SmoothUnfake lerp made it morph limb-by-limb into the player
				-- and look stretched.
				if owner:Alive() then ForceStand(owner) end
				timer.Simple(0.3, function()
					if IsValid(owner) and not IsValid(owner.GetupAnim) then
						ClearGetup(owner)
					end
				end)
			end
		end,
		onCancel = function(anim)
			if IsValid(ply) then ClearGetup(ply) end
		end,
	})
	if not ok then
		if IsValid(anm) then anm:Remove() end
		return false
	end

	anm.Player = ply
	anm.Ragdoll = rag
	anm.PelvisBone = pelvis
	anm.HG_EngineSeqDuration = engineDur
	rag.AnimModule = anm
	ply.GetupAnim = anm
	ply:SetNWEntity("GetupAnim", anm)
	anm:SetNWFloat("GetupCycle", 0)
	PlayGetupSound(ply)

	local dur = math.max(anm.Duration or 0,
		(anm.SeqDuration or 0) / math.max(rate, 0.05),
		(GETUP_LENGTHS[string.gsub(seq, "^@", "")] or 0) / math.max(rate, 0.05),
		1)
	-- The animation owns the body for its real clip length plus a small
	-- handoff margin. The old +3.6s margin kept the player locked in fake
	-- long after the last frame and made the getup feel frozen.
	ply.InGetup = CurTime() + dur + 2.25
	ply:SetNWFloat("InGetup", ply.InGetup)
	-- Hard completion deadline for the fallback path: an animator that is
	-- removed by an error or a bad bone target must not leave the player
	-- faking forever.
	ply.GetupFinishAt = CurTime() + dur + 2.0

	print(string.format("[GetupAnim] start %s model=%s engineDur=%.2f animDur=%.2f lockDur=%.2f rate=%.2f",
		seq, animModel == (IsValid(ply) and ply:GetModel()) and "player" or "anim",
		tonumber(engineDur) or -1, tonumber(anm.Duration) or -1, dur, rate))
	return true
end

local function StartRaisePhase(ply, rag)
	DebugPrint("raising upper body for " .. RAISE_TIME .. "s")
	ply.GetupFinishAt = nil
	ply.GetupRaising = true
	ply:SetNWFloat("InGetup", CurTime() + RAISE_TIME + 1)
	ply:ConCommand("+use")
	timer.Create("GetupRaise" .. ply:EntIndex(), RAISE_TIME, 1, function()
		if IsValid(ply) then
			ply:ConCommand("-use")
			ply.GetupRaising = nil
			ClearGetup(ply)
		end
		if not IsValid(ply) or not IsValid(rag) or not ply:Alive() or ply.FakeRagdoll ~= rag then return end
		if not hg.PlayGetupAnim(ply, true) then
			pcall(hg.FakeUp, ply)
		end
	end)
	return true
end

function hg.PlayGetupAnim(ply, noRaise, forced)
	local rag = ply.FakeRagdoll
	if not IsValid(rag) then DebugPrint("no ragdoll") return false end

	if IsValid(rag.hgLegGrab) then DebugPrint("leg grabbed; cannot get up") return false end
	-- A body currently held by a physgun is being driven by the weapon; the
	-- getup animator would fight it and lock up. Existing hand welds are still
	-- released below, as before.
	if rag.IsPlayerHolding and rag:IsPlayerHolding() then DebugPrint("held by physgun; cannot get up") return false end
	if IsHeldByPlayer(rag) then DebugPrint("held by a player; cannot get up") return false end
	if not forced and (ply.GetupKnockdownUntil or 0) > CurTime() then
		DebugPrint("knocked down; cannot get up yet")
		print("[Getup] blocked: knocked down for another " .. string.format("%.2f", (ply.GetupKnockdownUntil or 0) - CurTime()) .. "s")
		return false
	end
	if (ply:GetNWFloat("InGetup", 0)) > CurTime() then
		-- A timer without an owner is a stale getup state (the animator was
		-- removed by a crash/cancel). Returning "already playing" forever made
		-- the player permanently stuck in fake.
		if IsValid(ply.GetupAnim) or ply.GetupRaising then
			DebugPrint("already playing")
			return true
		end
		if IsValid(rag.AnimModule) then
			DebugPrint("stale getup module; removing")
			local old = rag.AnimModule
			rag.AnimModule = nil
			if old.End then
				pcall(old.End, old, true)
			elseif old.Remove then
				pcall(old.Remove, old)
			end
		end
		if not IsValid(rag) or ply.FakeRagdoll ~= rag then return false end
		DebugPrint("stale getup timer; clearing")
		ClearGetup(ply)
	end
	if not forced and hook.Run("Should Fake Up", ply) ~= nil then
		DebugPrint("blocked by Should Fake Up")
		print("[Getup] blocked: Should Fake Up hook returned false")
		return false
	end
	if not IsOnGround(rag, ply) then
		DebugPrint("not on ground")
		print("[Getup] blocked: ragdoll is not on the ground/passable surface")
		return false
	end
	ply.Disrupt = nil

	-- A hand weld or wound grab still attached to the body would fight the
	-- animation and stretch whichever limb it holds. Incoming body grabs are
	-- rejected above; anything left here is the body's own world hold or prop.
	ReleaseGrabConstraints(rag)

	-- Only one animator may own the body. A cancelled getup can leave a
	-- still-valid module for a tick; starting a second one made both drive the
	-- skeleton and stretched the limbs between their targets.
	if IsValid(rag.AnimModule) then
		local old = rag.AnimModule
		rag.AnimModule = nil
		if old.End then
			pcall(old.End, old, true)
		elseif old.Remove then
			pcall(old.Remove, old)
		end
	end

	-- Removing the old module may have run a fail/stand handler.
	if not IsValid(rag) or not IsValid(ply) or ply.FakeRagdoll ~= rag then
		return false
	end

	local org = ply.organism
	if org and (org.brain or 0) > BRAIN_DAMAGE_DIS then
		org.disorientation = DISORIENT_MAX
		DebugPrint("brain damage -> max disorientation")
	end

	-- A popped carotid leaves the player alive but barely able to coordinate
	-- a getup. They fail outright on some attempts and crawl through a slowed
	-- animation on the ones they manage.
	if org and org.headArteryPopped then
		org.disorientation = math.max(org.disorientation or 0, DISORIENT_MAX)
		if math.random() < 0.62 then
			ply.GetupKnockdownUntil = math.max(ply.GetupKnockdownUntil or 0, CurTime() + math.Rand(2.0, 4.5))
			ply.fakecd = math.max(ply.fakecd or 0, CurTime() + 2.0)
			if ply.Notify then
				pcall(ply.Notify, ply, "I can't... my head...", 0, "artery_getup", 0)
			end
			DebugPrint("head artery: getup failed")
			return false
		end
	end

	local seq = GetLyingSeq(rag)
	if not seq then
		-- A body can end up perfectly on its side after a violent collision.
		-- The old code returned false here and ToggleFake stood the player up
		-- instantly, so the player never saw any getup. Default to the back
		-- animation rather than skipping the animation entirely.
		seq = SEQ_BACK
		DebugPrint("no clear lying pose; defaulting to " .. seq)
	end

	-- The fake fist IK would fight the getup animation's arm chain.
	if hg.SetFakeFists then hg.SetFakeFists(ply, false) end

	if seq == SEQ_BACK and CanKipup(org) and math.random() < KIPUP_CHANCE then
		seq = SEQ_KIPUP
		DebugPrint("kipup roll")
	end

	-- The old raise phase played +use for 0.5s before the actual clip. That
	-- command could be swallowed (or fight a held weapon/door) and left the
	-- player half-raised, so getups looked broken. The full WWE/mixamo clip
	-- already contains the raise; play it directly.

	local dis = org and org.disorientation or 0
	local wobble = math.Clamp((dis - DISORIENT_MIN) / (DISORIENT_MAX - DISORIENT_MIN), 0, 1)
	local immob = org and org.immobilization or 0
	local rate = 1 - MAX_SLOWDOWN * math.Clamp((immob - IMMOB_MIN) / (IMMOB_MAX - IMMOB_MIN), 0, 1)

	local painWobble = 0
	if org then
		local pain = org.pain or 0
		local avgpain = org.avgpain or 0
		local effPain = pain * PAIN_CUR_WEIGHT + avgpain * PAIN_AVG_WEIGHT
		local painShake = math.Clamp((effPain - PAIN_MIN) / (PAIN_MAX - PAIN_MIN), 0, 1)
		painWobble = painShake * PAIN_WOBBLE
		rate = rate * (1 - PAIN_SLOWDOWN * painShake)
	end

	local larmMissing = org and org.larmamputated
	local rarmMissing = org and org.rarmamputated

	if seq == SEQ_FRONT and larmMissing and rarmMissing then
		-- No arms to push up with. Play the full back getup instead of
		-- returning false and letting ToggleFake pop the player upright
		-- instantly.
		DebugPrint("no arms, switching front getup to back")
		seq = SEQ_BACK
	end

	if (larmMissing or rarmMissing) and (seq == SEQ_FRONT or (seq == SEQ_BACK and larmMissing and rarmMissing)) then
		rate = rate * (1 - ARM_SLOWDOWN)
	end
	if seq == SEQ_FRONT then
		rate = rate * FRONT_GETUP_RATE
	end
	-- Never let pain/immobilization stretch a getup into a near-freeze. The
	-- clip still slows down for a badly hurt player, but it always finishes in
	-- a readable amount of time (front worst case ~6.8s instead of ~19s).
	rate = math.Clamp(rate, 0.7, 1)
	if org and org.headArteryPopped then
		rate = math.min(rate, 0.55)
	end

	-- The getup always completes now. Pain and disorientation still slow the
	-- clip and add wobble, but a random mid-clip "fail" just left the player
	-- lying on the floor with a half-played animation.
	local failCycle = nil

	local pPhys = rag:GetPhysicsObjectNum(0)
	local ragvel = IsValid(pPhys) and pPhys:GetVelocity() or rag:GetVelocity()

	-- Primary path: the WWE physical animator, which demonstrably works on
	-- these player models. The old hg_ragdoll_anim teleport path remains as a
	-- fallback for installs where the WWE entity/class is unavailable.
	if StartWWEGetup(ply, rag, seq, rate, wobble, painWobble) then
		return true
	end

	-- A front/kipup descriptor can fail while the back clip is fine. Try the
	-- other direction before dropping to the old animator.
	if seq ~= SEQ_BACK and StartWWEGetup(ply, rag, SEQ_BACK, rate, wobble, painWobble) then
		print("[GetupAnim] primary clip failed; using " .. SEQ_BACK)
		return true
	end

	print("[GetupAnim] wwe setup failed for " .. tostring(seq) .. "; using fallback")
	local anm = ents.Create("hg_ragdoll_anim")
	if not IsValid(anm) then return false end
	anm:Spawn()
	anm:SetPos(vector_origin)
	anm:SetAngles(angle_zero)

	local yaw, origin = PrepareGetup(anm, rag, seq)
	if not yaw and seq ~= SEQ_BACK then
		seq = SEQ_BACK
		yaw, origin = PrepareGetup(anm, rag, seq)
	end
	if not yaw then
		DebugPrint("prep failed for " .. seq)
		anm:Remove()
		return false
	end

	rag.AnimModule = anm
	local setupOk = anm:Setup(rag, ply, seq, {
		pos = origin,
		angles = Angle(0, yaw, 0),
		velocity = ragvel,
		align = false,
		checkVoid = false,
		rate = rate,
	wobble = (wobble + painWobble) > 0 and (wobble + painWobble) or nil,
		wobbleFunc = (wobble + painWobble) > 0 and function()
			local org = ply.organism
			if not org then return 0 end
			local disWob = math.Clamp(((org.disorientation or 0) - DISORIENT_MIN) / (DISORIENT_MAX - DISORIENT_MIN), 0, 1)
			local effPain = (org.pain or 0) * PAIN_CUR_WEIGHT + (org.avgpain or 0) * PAIN_AVG_WEIGHT
			local painShake = math.Clamp((effPain - PAIN_MIN) / (PAIN_MAX - PAIN_MIN), 0, 1)
			return math.Clamp(disWob + painShake * PAIN_WOBBLE, 0, 1)
		end or nil,
		failCycle = failCycle,
		onFinish = function(anm, rag)
			local ply = hg.RagdollOwner(rag)
			if not IsValid(ply) and IsValid(anm.Player) then ply = anm.Player end
			if not IsValid(ply) then return end
			if (ply.GetupKnockdownUntil or 0) > CurTime()
				or (IsValid(rag) and IsValid(rag.hgLegGrab)) then
				ClearGetup(ply)
				return
			end
			DebugPrint("finished, faking up")
			ClearGetup(ply)
			if not ply:Alive() then return end
			ForceStand(ply)
		end,
		onFail = function(anm, rag)
			local ply = hg.RagdollOwner(rag)
			if not IsValid(ply) and IsValid(anm.Player) then ply = anm.Player end
			if not IsValid(ply) then return end
			DebugPrint("failed (void/stuck/disorientation)")
			ClearGetup(ply)
		end,
	})

	if setupOk == false then
		DebugPrint("animation setup failed for " .. seq)
		anm:Remove()
		return false
	end

	rag.AnimModule = anm
	ply.GetupAnim = anm
	-- Clients need the animation-only ghost so they can mirror its pose onto
	-- the ragdoll even when the server bone cache is one frame behind.
	ply:SetNWEntity("GetupAnim", anm)
	PlayGetupSound(ply)

	local dur = math.max(anm.Duration or 0,
		(anm.SeqDuration or 0) / math.max(rate, 0.05),
		(GETUP_LENGTHS[string.gsub(seq, "^@", "")] or 0) / math.max(rate, 0.05),
		1)
	ply.InGetup = CurTime() + dur + 2.25
	ply:SetNWFloat("InGetup", ply.InGetup)
	ply.GetupFinishAt = CurTime() + dur + 2.0

	local pain = org and (org.pain or 0) or 0
	local avgpain = org and (org.avgpain or 0) or 0

	DebugPrint("playing " .. seq .. " yaw " .. math.Round(yaw, 1) .. " dur " .. math.Round(dur, 2) .. " dis " .. math.Round(dis, 2) .. " wobble " .. math.Round(wobble + painWobble, 2) .. " immob " .. math.Round(immob, 1) .. " pain " .. math.Round(pain, 1) .. " avgpain " .. math.Round(avgpain, 1) .. " rate " .. math.Round(rate, 2))
	if GetConVar("developer"):GetInt() >= 2 then StartGetupDebug(ply, rag, anm) end

	rag:EmitSound("npc/footsteps/softshoe_generic6.wav", 55, math.random(90, 110), 0.35)

	return true
end

hook.Add("Should Fake Up", "HG-GetupAnim", function(ply)
	if (ply:GetNWFloat("InGetup", 0)) > CurTime() then return false end
	if IsValid(ply.FakeRagdoll) and IsValid(ply.FakeRagdoll.hgLegGrab) then return false end
	if IsValid(ply.FakeRagdoll) and IsHeldByPlayer(ply.FakeRagdoll) then return false end
	local org = ply.organism
	if org and org.larmamputated and org.rarmamputated then
		local rag = ply.FakeRagdoll
		if IsValid(rag) and GetLyingSeq(rag) == SEQ_FRONT then
			DebugPrint("no arms, blocked from getting up")
			return false
		end
	end
end)

hook.Add("PlayerDeath", "HG-GetupAnim", function(ply)
	if IsValid(ply.GetupAnim) then DebugPrint("died mid-anim") end
	ply.GetupFinishAt = nil
	hg.CancelGetup(ply)
end)

-- Being picked up by a physgun/gravity gun during the animation must cancel
-- the getup. Without this the held body and the animator both drive the same
-- physics objects, which pins the body in place until the watchdog fires.
local function OnPhysgunPickup(ply, ent)
	if not IsValid(ent) or not ent:IsRagdoll() then return end
	if hg.CancelGetupOnGrab then hg.CancelGetupOnGrab(ent, ply, "physgun") end
end
hook.Add("PhysgunPickup", "HG-GetupPhysgun", OnPhysgunPickup)
hook.Add("OnPhysgunPickup", "HG-GetupPhysgun", OnPhysgunPickup)
hook.Add("GravGunPickup", "HG-GetupPhysgun", OnPhysgunPickup)

hook.Add("PlayerSpawn", "HG-GetupAnim", function(ply)
	timer.Remove("GetupRaise" .. ply:EntIndex())
	ply.GetupFinishAt = nil
	if IsValid(ply.GetupAnim) then
		if ply.GetupAnim.End then
			ply.GetupAnim:End(true)
		else
			ply.GetupAnim:Remove()
		end
	end
	ClearGetup(ply)
	ply.GetupRaising = nil
	ply.GetupKnockdownUntil = nil
end)

hook.Add("HG_OnOtrub", "HG-GetupAnim", function(ply)
	if not GetupTarget(ply) then return end
	DebugPrint("went unconscious mid-anim, cancelling")
	hg.CancelGetup(ply)
end)

hook.Add("HG_SeizureStart", "HG-GetupAnim", function(ply)
	if not IsValid(ply) or not GetupTarget(ply) then return end
	DebugPrint("seizure started mid-anim, cancelling")
	hg.CancelGetup(ply)
end)

hook.Add("hg_head_amputated", "HG-GetupAnim", function(ent)
	if not IsValid(ent) then return end
	local ply = ent:IsPlayer() and ent or hg.RagdollOwner(ent)
	if IsValid(ply) then hg.CancelGetup(ply) end
end)

hook.Add("HomigradDamage", "HG-GetupAnim", function(victim, dmginfo)
	if not IsValid(victim) or not dmginfo then return end
	local ply = victim:IsPlayer() and victim or hg.RagdollOwner(victim)
	if not IsValid(ply) then return end

	local target = GetupTarget(ply)
	if not target then return end

	local dmg = dmginfo:GetDamage()
	if dmg <= 0 then return end

	local attacker = GetDamageAttacker(dmginfo)

	-- Rising players are vulnerable to being put back down:
	--   punch/light melee = 20%
	--   kick/dropkick     = 80%
	--   shot/heavy hit    = 100%
	if IsKick(attacker, dmginfo) then
		if math.random() < KICK_CANCEL_CHANCE then
			Knockdown(ply, attacker, "kick")
		end
		return
	end

	if IsHeavyHit(dmginfo, attacker, dmg) then
		Knockdown(ply, attacker, "heavy hit")
		return
	end

	if dmginfo:IsDamageType(DMG_CLUB) or dmginfo:IsDamageType(DMG_SLASH) then
		if math.random() < PUNCH_CANCEL_CHANCE then
			Knockdown(ply, attacker, "punch")
		end
		return
	end

	-- Non-melee, non-heavy damage still uses the old disruption accumulation.
	local mul = dmginfo:IsDamageType(DMG_CLUB) and BLUNT_MUL or 1
	target.Disrupt = (target.Disrupt or 0) + dmg * mul
	if target.Disrupt >= DISRUPT_MAX then
		DebugPrint("cancelled by damage (" .. math.Round(target.Disrupt, 1) .. ")")
		hg.CancelGetup(ply)
	end
end)

hook.Add("Ragdoll Collide", "HG-GetupAnim", function(rag, data)
	local ply = hg.RagdollOwner(rag)
	if not IsValid(ply) then return end

	local target = GetupTarget(ply)
	if not target then return end

	-- A getup naturally plants hands/feet on the floor. Counting a floor or
	-- world-brush impact as a "disrupting collision" cancelled the animation
	-- almost immediately during the push-up phase. Only solid props, bodies and
	-- characters should be able to knock a rising body back down here.
	local hit = data.HitEntity
	if not IsValid(hit) or hit:IsWorld() then return end
	-- The faked player's own entity hull follows the body. It is never an
	-- attacker and must not count as a collision that cancels the getup.
	if IsValid(ply) and hit == ply then return end
	if not hit:IsPlayer() and not hit:IsRagdoll()
		and (not hit.GetPhysicsObjectCount or hit:GetPhysicsObjectCount() <= 0) then
		return
	end

	local speed = data.OurOldVelocity and data.OurOldVelocity:Length() or 0
	if IsValid(data.HitEntity) and data.TheirOldVelocity then
		speed = math.max(speed, data.TheirOldVelocity:Length())
	end
	if speed < IMPACT_MIN then return end

	target.Disrupt = (target.Disrupt or 0) + (speed - IMPACT_MIN) * IMPACT_MUL
	if target.Disrupt >= DISRUPT_MAX then
		DebugPrint("cancelled by impact (" .. math.Round(speed) .. ")")
		hg.CancelGetup(ply)
	end
end)

-- Bots cannot press the fake/getup key. Once their fake body is stable and
-- able to control itself, feed them through the same animated getup path.
timer.Create("HG_BotGetupThink", 0.5, 0, function()
	if not hg.PlayGetupAnim then return end

	for _, ply in ipairs(player.GetAll()) do
		if not IsValid(ply) or not ply:IsBot() or not ply:Alive() then continue end
		if not IsValid(ply.FakeRagdoll) or IsValid(ply.GetupAnim) or ply.GetupRaising then continue end
		if (ply.GetupKnockdownUntil or 0) > CurTime() then continue end
		if (ply:GetNWFloat("InGetup", 0) or 0) > CurTime() then continue end
		if (ply.fakecd or 0) > CurTime() then continue end

		local org = ply.organism
		if not org or org.otrub then continue end
		if org.canmove == false then continue end
		if (org.stun or 0) > CurTime() or (org.lightstun or 0) > CurTime() then continue end
		if hook.Run("CanControlFake", ply, ply.FakeRagdoll) == false then continue end

		pcall(hg.PlayGetupAnim, ply, true)
	end
end)

-- If an animator stops advancing (a Lua error, a cancelled Think, an invalid
-- bone cache), the player is left faking forever with a stale InGetup timer.
-- Cancel the dead animation and, for a conscious player, finish the stand-up
-- directly instead of leaving them stuck.
timer.Create("HG_GetupWatchdog", 0.5, 0, function()
	for _, ply in ipairs(player.GetAll()) do
		if not IsValid(ply) or not ply:Alive() then continue end

		-- Clear a getup timer whose animator has already disappeared, even if
		-- the player has not pressed the getup key yet. Otherwise "Should Fake
		-- Up" keeps rejecting the normal FakeUp path.
		if (ply:GetNWFloat("InGetup", 0) or 0) > CurTime()
			and not IsValid(ply.GetupAnim) and not ply.GetupRaising then
			ClearGetup(ply)
		end

		-- Hard completion deadline. If the animator disappeared (Lua error,
		-- early Remove, void guard, a broken target) the player would otherwise
		-- be left lying in fake forever even though the getup had started.
		-- Real cancellations (damage, leg grab, physgun) clear GetupFinishAt
		-- through hg.CancelGetup, so this only fires for broken animations.
		if ply.GetupFinishAt and CurTime() >= ply.GetupFinishAt then
			local liveAnim = ply.GetupAnim
			if IsValid(liveAnim) and not liveAnim.Finished then
				-- The animation still owns the body. Never stand the player
				-- while the getup clip is playing; give it its full clip and
				-- final-pose hold instead of forcing an early stand.
				ply.GetupFinishAt = CurTime() + 0.5
			else
			local org = ply.organism
			local seized = org and ((org.stun or 0) > CurTime()
				or (org.indianWarSeizureUntil or 0) > CurTime()
				or org.start_shaking or org.otrub or org.incapacitated
				or org.alive == false)
			if seized then
				-- Let the seizure finish; poll again shortly.
				ply.GetupFinishAt = CurTime() + 1.5
			elseif IsValid(ply.FakeRagdoll)
				and (ply.GetupKnockdownUntil or 0) <= CurTime()
				and not IsValid(ply.FakeRagdoll.hgLegGrab)
				and not (ply.GetNWBool and ply:GetNWBool("BeingChoked", false))
				and not (IsValid(ply.FakeRagdoll.AnimModule)
					and ply.FakeRagdoll.AnimModule ~= ply.GetupAnim)
				and not ((ply.WWE_HoldDownUntil or 0) > CurTime())
				and not (ply:GetNWFloat("WWE_AnimUntil", 0) > CurTime()) then
				-- The animator overran its own clip+hold budget. Remove any
				-- stuck animator and hand the final pose to the standing player.
				if IsValid(ply.GetupAnim) and hg.CancelGetup then
					hg.CancelGetup(ply)
				end
				ply.GetupFinishAt = nil
				DebugPrint("getup deadline reached; forcing stand")
				ForceStand(ply)
				if IsValid(ply.FakeRagdoll) and ply:Alive() then
					ply.GetupFinishAt = CurTime() + 1.0
				end
			else
				ply.GetupFinishAt = nil
			end
			end
		end

		local anm = ply.GetupAnim
		if not IsValid(anm) then continue end

		-- Do not judge a live animation by GetCycle(): that value can stay
		-- constant on a healthy server-side animator, and cancelling it
		-- mid-playback made every getup stop before it finished. Use a
		-- generous deadline of the full animation duration plus two seconds.
		if not anm.HG_WatchDeadline then
			anm.HG_WatchDeadline = CurTime() + (tonumber(anm.Duration) or 6) + 4
		end
		if CurTime() > anm.HG_WatchDeadline then
			DebugPrint("getup exceeded its deadline; cancelling")
			if hg.CancelGetup then hg.CancelGetup(ply) end
			ClearGetup(ply)

			local org = ply.organism
			local canStand = not org or (not org.otrub and not org.fake
				and org.canmove ~= false
				and (org.stun or 0) <= CurTime()
				and (org.lightstun or 0) <= CurTime())
			if canStand and IsValid(ply.FakeRagdoll)
				and not IsValid(ply.FakeRagdoll.hgLegGrab) then
				pcall(hg.FakeUp, ply, true, true, true)
			end
			break
		end
	end
end)

if SERVER then
	-- One-shot load check. The #1 reason a getup does nothing is that the fake
	-- module (sv_tier_0.lua) failed to load, leaving hg.FakeUp nil. This states
	-- it plainly instead of failing silently.
	timer.Simple(1, function()
		local wweOk = scripted_ents.GetStored("wwe_ragdoll_anim") ~= nil
		local modelOk = file.Exists(ANIM_MODEL, "GAME")
		if not hg.FakeUp then
			print("[Getup] ERROR: hg.FakeUp is missing (sv_tier_0.lua failed to load). Check the Lua errors before testing getups.")
		elseif not wweOk then
			print("[Getup] ERROR: wwe_ragdoll_anim is not registered.")
		elseif not modelOk then
			print("[Getup] ERROR: " .. ANIM_MODEL .. " is not mounted on the server.")
		else
			print("[Getup] self-check OK: fake-up, wwe animator and mixamo model present.")
		end
	end)

	concommand.Add("hg_getuptest", function(ply, _, args)
		local function say(text)
			if IsValid(ply) then
				ply:PrintMessage(HUD_PRINTCONSOLE, "[GetupTest] " .. text)
			else
				print("[GetupTest] " .. text)
			end
		end

		say("hg.Fake = " .. tostring(hg.Fake ~= nil))
		say("hg.FakeUp = " .. tostring(hg.FakeUp ~= nil))
		say("hg.PlayGetupAnim = " .. tostring(hg.PlayGetupAnim ~= nil))
		say("hg.ragdollFake = " .. tostring(hg.ragdollFake ~= nil))
		say("wwe_ragdoll_anim = " .. tostring(scripted_ents.GetStored("wwe_ragdoll_anim") ~= nil))
		say("mixamo model = " .. tostring(file.Exists(ANIM_MODEL, "GAME")))

		local test = ents.Create("wwe_ragdoll_anim")
		if IsValid(test) then
			test:Spawn()
			test:SetModel(ANIM_MODEL)
			for _, seq in ipairs({ SEQ_FRONT, SEQ_BACK, SEQ_KIPUP }) do
				local id = test:LookupSequence(seq)
				if id and id >= 0 then
					say(seq .. " = " .. id .. " (" .. string.format("%.2f", test:SequenceDuration(id)) .. "s)")
				else
					say(seq .. " = MISSING")
				end
			end
			test:Remove()
		else
			say("failed to create wwe_ragdoll_anim")
		end

		local target = IsValid(ply) and ply or player.GetHumans()[1]
		if IsValid(target) then
			say("your FakeRagdoll = " .. tostring(IsValid(target.FakeRagdoll)))
			say("your InGetup = " .. tostring(target:GetNWFloat("InGetup", 0) > CurTime()))
			for _, seq in ipairs({ SEQ_FRONT, SEQ_BACK, SEQ_KIPUP }) do
				local id = target.LookupSequence and target:LookupSequence(seq)
				if id and id >= 0 then
					say("player model " .. seq .. " = " .. id .. " (" .. string.format("%.2f", target:SequenceDuration(id)) .. "s)")
				else
					say("player model " .. seq .. " = MISSING (DynaBase merge not active)")
				end
			end
		end

		if args and args[1] == "play" and IsValid(ply) then
			say("starting getup now: " .. tostring(hg.PlayGetupAnim(ply)) .. " (must be faked)")
		end
	end)
end
