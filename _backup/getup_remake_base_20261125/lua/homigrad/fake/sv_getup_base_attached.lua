local PELVIS_BONE = "ValveBiped.Bip01_Pelvis"
local HEAD_BONE = "ValveBiped.Bip01_Head1"
local ANIM_MODEL = "models/mixamomovementanims.mdl"
local SEQ_FRONT = "wos_mma_standup_front01"
local SEQ_BACK = "wos_mma_standup_back01"
local SEQ_KIPUP = "wos_mma_kipup"
local KIPUP_CHANCE = 0.07
local FRONT_GETUP_RATE = 1.25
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
local BLAST_INSTANT = 30
local IMPACT_MIN = 400
local IMPACT_MUL = 1 / 15
local KICK_CANCEL_CHANCE = 0.4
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

local function ClearGetup(ply)
	ply.InGetup = nil
	ply.GetupAnim = nil
	ply:SetNWFloat("InGetup", 0)
end

function hg.CancelGetup(ply)
	timer.Remove("GetupRaise" .. ply:EntIndex())
	if ply.GetupRaising then
		ply.GetupRaising = nil
		ply:ConCommand("-use")
	end
	local anm = ply.GetupAnim
	if IsValid(anm) then
		anm:End(true)
		return
	end
	ClearGetup(ply)
end

local function GetupTarget(ply)
	if IsValid(ply.GetupAnim) then return ply.GetupAnim end
	if ply.GetupRaising then return ply end
end

local function IsKick(attacker)
	if not IsValid(attacker) or not attacker:IsPlayer() then return false end
	return (attacker:GetNWFloat("InDropkick", 0)) > CurTime() or (attacker:GetNWFloat("InLegKick", 0)) > CurTime()
end

local RARM_BONE = "ValveBiped.Bip01_R_UpperArm"
local LARM_BONE = "ValveBiped.Bip01_L_UpperArm"
local SPINE_BONE = "ValveBiped.Bip01_Spine2"
local WALL_LEAN_DIST = 16
local WALL_NORMAL_DOT = 0.5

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
	if not pos then return false end
	local tr = util.TraceLine({
		start = pos,
		endpos = pos - Vector(0, 0, LYING_GROUND_DIST),
		filter = {rag, ply},
		mask = MASK_SOLID,
	})
	return tr.Hit
end

local function SampleBodyAxis(ent, pelvis, head)
	local ppos = ent:GetBonePosition(pelvis)
	local hpos = ent:GetBonePosition(head)
	if not ppos or not hpos then return end
	local axis = Vector(hpos.x - ppos.x, hpos.y - ppos.y, 0)
	if axis:LengthSqr() < MIN_BODY_AXIS then return end
	return axis
end

local function PrepareGetup(anm, rag, seq)
	anm:SetModel(ANIM_MODEL)
	local seqId = anm:LookupSequence(seq)
	if not seqId or seqId < 0 then DebugPrint("sequence missing: " .. seq) return end
	anm:ResetSequence(seqId)
	anm:SetCycle(0)

	local gPelvis = anm:LookupBone(PELVIS_BONE)
	local gHead = anm:LookupBone(HEAD_BONE)
	local rPelvis = rag:LookupBone(PELVIS_BONE)
	local rHead = rag:LookupBone(HEAD_BONE)
	if not (gPelvis and gHead and rPelvis and rHead) then DebugPrint("bones missing") return end

	local gAxis = SampleBodyAxis(anm, gPelvis, gHead)
	local rAxis = SampleBodyAxis(rag, rPelvis, rHead)
	if not gAxis or not rAxis then DebugPrint("degenerate body axis") return end

	local yaw = math.NormalizeAngle(rAxis:Angle().yaw - gAxis:Angle().yaw)

	local gpelvis = anm:GetBonePosition(gPelvis)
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
	if org.lleg >= 1 or org.rleg >= 1 or org.llegdislocation or org.rlegdislocation then return false end
	return true
end

local function StartRaisePhase(ply, rag)
	DebugPrint("raising upper body for " .. RAISE_TIME .. "s")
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
			hg.FakeUp(ply)
		end
	end)
	return true
end

function hg.PlayGetupAnim(ply, noRaise, forced)
	local rag = ply.FakeRagdoll
	if not IsValid(rag) then DebugPrint("no ragdoll") return false end
	if (ply:GetNWFloat("InGetup", 0)) > CurTime() then DebugPrint("already playing") return true end
	if not forced and hook.Run("Should Fake Up", ply) ~= nil then DebugPrint("blocked by Should Fake Up") return false end
	if not IsOnGround(rag, ply) then DebugPrint("not on ground") return false end

	local org = ply.organism
	if org and (org.brain or 0) > BRAIN_DAMAGE_DIS then
		org.disorientation = DISORIENT_MAX
		DebugPrint("brain damage -> max disorientation")
	end

	local seq = GetLyingSeq(rag)
	if not seq then DebugPrint("no lying pose") return false end

	if seq == SEQ_BACK and CanKipup(org) and math.random() < KIPUP_CHANCE then
		seq = SEQ_KIPUP
		DebugPrint("kipup roll")
	end

	if seq == SEQ_BACK and not noRaise and not ply:KeyDown(IN_USE) then
		return StartRaisePhase(ply, rag)
	end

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
		DebugPrint("no arms, front getup impossible")
		return false
	end

	if (larmMissing or rarmMissing) and (seq == SEQ_FRONT or (seq == SEQ_BACK and larmMissing and rarmMissing)) then
		rate = rate * (1 - ARM_SLOWDOWN)
	end
	if seq == SEQ_FRONT then
		rate = rate * FRONT_GETUP_RATE
	end

	local failCycle
	if dis >= DISORIENT_MIN then
		local chance = Lerp(wobble, FAIL_CHANCE_MIN, FAIL_CHANCE_MAX)
		if org.force_fake_up then chance = 0 end

		if math.random() < chance then
			failCycle = FAIL_PROGRESS_MIN + math.random() * FAIL_PROGRESS_RANGE
			DebugPrint("destined to fail at cycle " .. math.Round(failCycle, 2))
		end
	end

	local pPhys = rag:GetPhysicsObjectNum(0)
	local ragvel = IsValid(pPhys) and pPhys:GetVelocity() or rag:GetVelocity()

	local anm = ents.Create("hg_ragdoll_anim")
	if not IsValid(anm) then return false end
	anm:Spawn()

	local yaw, origin = PrepareGetup(anm, rag, seq)
	if not yaw then
		DebugPrint("prep failed for " .. seq)
		anm:Remove()
		return false
	end

	anm:Setup(rag, nil, seq, {
		pos = origin,
		angles = Angle(0, yaw, 0),
		velocity = ragvel,
		align = false,
		checkVoid = true,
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
			if not IsValid(ply) then return end
			DebugPrint("finished, faking up")
			ClearGetup(ply)
			if not ply:Alive() then return end
			hg.FakeUp(ply)
		end,
		onFail = function(anm, rag)
			local ply = hg.RagdollOwner(rag)
			if not IsValid(ply) then return end
			DebugPrint("failed (void/stuck/disorientation)")
			ClearGetup(ply)
		end,
	})

	rag.AnimModule = anm
	ply.GetupAnim = anm

	local dur = anm:SequenceDuration() / rate
	ply.InGetup = CurTime() + dur
	ply:SetNWFloat("InGetup", ply.InGetup)

	local pain = org and (org.pain or 0) or 0
	local avgpain = org and (org.avgpain or 0) or 0

	DebugPrint("playing " .. seq .. " yaw " .. math.Round(yaw, 1) .. " dur " .. math.Round(dur, 2) .. " dis " .. math.Round(dis, 2) .. " wobble " .. math.Round(wobble + painWobble, 2) .. " immob " .. math.Round(immob, 1) .. " pain " .. math.Round(pain, 1) .. " avgpain " .. math.Round(avgpain, 1) .. " rate " .. math.Round(rate, 2))
	if GetConVar("developer"):GetInt() >= 2 then StartGetupDebug(ply, rag, anm) end

	rag:EmitSound("mirrorsedge/cloth/bf_short_med" .. math.random(1, 6) .. ".wav", 75, math.random(90, 110), 1)

	return true
end

hook.Add("Should Fake Up", "HG-GetupAnim", function(ply)
	if (ply:GetNWFloat("InGetup", 0)) > CurTime() then return false end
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
	hg.CancelGetup(ply)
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

hook.Add("HomigradDamage", "HG-GetupAnim", function(victim, dmginfo)
	if not IsValid(victim) then return end
	local ply = victim:IsPlayer() and victim or hg.RagdollOwner(victim)
	if not IsValid(ply) then return end

	local target = GetupTarget(ply)
	if not target then return end

	local dmg = dmginfo:GetDamage()
	if dmg <= 0 then return end

	if IsKick(dmginfo:GetAttacker()) and math.random() < KICK_CANCEL_CHANCE then
		DebugPrint("cancelled by kick/dropkick")
		hg.CancelGetup(ply)
		return
	end

	if dmginfo:IsDamageType(DMG_BLAST) and dmg >= BLAST_INSTANT then
		DebugPrint("cancelled by heavy blast")
		hg.CancelGetup(ply)
		return
	end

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

	local speed = data.OurOldVelocity:Length()
	if speed < IMPACT_MIN then return end

	target.Disrupt = (target.Disrupt or 0) + (speed - IMPACT_MIN) * IMPACT_MUL
	if target.Disrupt >= DISRUPT_MAX then
		DebugPrint("cancelled by impact (" .. math.Round(speed) .. ")")
		hg.CancelGetup(ply)
	end
end)
