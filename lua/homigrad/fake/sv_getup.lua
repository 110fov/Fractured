local PELVIS_BONE = "ValveBiped.Bip01_Pelvis"
local HEAD_BONE = "ValveBiped.Bip01_Head1"
local ANIM_MODEL = "models/mixamomovementanims.mdl"
local SEQ_FRONT = "wos_mma_standup_front01"
local SEQ_BACK = "wos_mma_standup_back01"
local SEQ_KIPUP = "wos_mma_kipup"
local SEQ_FALL_FRONT = "wos_mma_death_forward01"
local SEQ_FALL_BACK = "wos_mma_death_back01"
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

-- Getup effort audio. One random clip starts with the animation and is cut
-- the instant the player stands up or the getup is cancelled.
local GETUP_SOUNDS = { "getup_1.mp3", "getup_2.wav", "getup_3.wav", "getup_4.wav" }
local cvGetupSoundVolume = CreateConVar("hg_getup_sound_volume", "0.15", FCVAR_ARCHIVE,
	"Getup effort audio volume", 0.05, 1)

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
	-- Archived servers can still hold the old 0.55 value; cap it here.
	local volume = math.min(cvGetupSoundVolume:GetFloat(), 0.25)
	ply:EmitSound(path, 55, math.random(97, 103), volume, CHAN_AUTO)
end

local function StopGetupScrape(rag)
	if not IsValid(rag) then return end
	rag.scrapeuntil = 0
	rag.scrapevol = 0
	if rag.SetNWBool then rag:SetNWBool("HG_PlayerScrape", false) end
	if rag.scrapeloop then
		pcall(rag.scrapeloop.Stop, rag.scrapeloop)
		rag.scrapeloop = nil
	end
end

local function ClearGetup(ply)
	StopGetupSound(ply)
	local rag = ply.FakeRagdoll
	if IsValid(rag) then rag.hgGetupNoScrape = nil end
	ply.InGetup = nil
	ply.GetupAnim = nil
	ply.GetupRaising = nil
	ply.Disrupt = nil
	ply:SetNWFloat("InGetup", 0)
end

function hg.CancelGetup(ply)
	StopGetupSound(ply)
	timer.Remove("GetupRaise" .. ply:EntIndex())
	if ply.GetupRaising then
		ply.GetupRaising = nil
		ply:ConCommand("-use")
	end
	local anm = ply.GetupAnim
	if IsValid(anm) then
		-- wwe_ragdoll_anim has no End method; removing it fires onCancel.
		if anm.End then
			anm:End(true)
		else
			anm:Remove()
		end
	end
	ClearGetup(ply)
end

-- Anything that hits, grabs or shoves a rising body puts it back on the floor
-- and keeps the player from instantly restarting the getup.
function hg.KnockdownGetup(ply, seconds)
	if not IsValid(ply) or not ply:IsPlayer() then return false end
	if not (IsValid(ply.GetupAnim) or ply.GetupRaising
		or (ply.GetNWFloat and ply:GetNWFloat("InGetup", 0) > CurTime())) then
		return false
	end

	ply.GetupKnockdownUntil = CurTime() + (seconds or 2.5)
	hg.CancelGetup(ply)

	-- The animator normally leaves the fake ragdoll in place. If it had already
	-- handed control back, fake the player so they are on the floor, not standing.
	if not IsValid(ply.FakeRagdoll) and hg.Fake then hg.Fake(ply) end

	return true
end

-- Final handoff after the clip reaches its last frame. Forced FakeUp avoids
-- the normal "cancel because an animation is playing" check.
local function ForceStand(ply)
	if not IsValid(ply) or not ply:Alive() then return end
	StopGetupSound(ply)

	local rag = ply.FakeRagdoll
	-- Finish with the normal fake-up handoff (not the instant one), so the last
	-- animated frame blends into standing instead of being cut off.
	local ok, err = pcall(hg.FakeUp, ply, true, false, true)
	if not ok then
		ErrorNoHalt("[GetupAnim] FakeUp failed: " .. tostring(err) .. "\n")
	end

	if IsValid(ply) and ply:Alive() and IsValid(ply.FakeRagdoll) and ply.FakeRagdoll == rag then
		timer.Simple(0.15, function()
			if not IsValid(ply) or not ply:Alive() or ply.FakeRagdoll ~= rag then return end
			local ok2, err2 = pcall(hg.FakeUp, ply, true, false, true)
			if not ok2 then
				ErrorNoHalt("[GetupAnim] FakeUp retry failed: " .. tostring(err2) .. "\n")
			end
		end)
	end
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

-- Server bone-position cache can be empty on a fresh animation-only entity.
-- The bone matrix from SetupBones is reliable; fall back to GetBonePosition.
local function GetBonePosAng(ent, bone)
	if not IsValid(ent) or not bone or bone < 0 then return end

	local pos, ang
	if ent.GetBoneMatrix then
		local mat = ent:GetBoneMatrix(bone)
		if mat then
			pos, ang = mat:GetTranslation(), mat:GetAngles()
		end
	end
	if not pos and ent.GetBonePosition then
		pos, ang = ent:GetBonePosition(bone)
	end
	return pos, ang
end

-- The lying body's head-pelvis axis can point sideways. Face the getup where
-- the player is actually looking (bots use their aim).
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

local function SampleBodyAxis(ent, pelvis, head)
	local ppos = GetBonePosAng(ent, pelvis)
	local hpos = GetBonePosAng(ent, head)
	if not ppos or not hpos then return end
	local axis = Vector(hpos.x - ppos.x, hpos.y - ppos.y, 0)
	if axis:LengthSqr() < MIN_BODY_AXIS then return end
	return axis
end

local function PrepareGetup(anm, rag, seq, model, forcedYaw)
	anm:SetModel(model or ANIM_MODEL)
	local seqId = anm:LookupSequence(seq)
	if (not seqId or seqId < 0) and string.sub(seq, 1, 1) ~= "@" then
		seqId = anm:LookupSequence("@" .. seq)
	end
	if not seqId or seqId < 0 then DebugPrint("sequence missing: " .. seq) return end
	anm:SetPos(Vector(0, 0, 0))
	anm:SetAngles(Angle(0, 0, 0))
	anm:ResetSequence(seqId)
	anm:SetCycle(0)
	-- A zero playback rate makes FrameAdvance a no-op on a dedicated server
	-- and leaves the bone cache on the first frame.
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

	local yaw = forcedYaw or math.NormalizeAngle(rAxis:Angle().yaw - gAxis:Angle().yaw)

	local gpelvis = GetBonePosAng(anm, gPelvis)
	local rmatrix = rag:GetBoneMatrix(rPelvis)
	if not gpelvis or not rmatrix then DebugPrint("pelvis sample failed") return end

	local pelvisOffset = gpelvis - anm:GetPos()
	pelvisOffset:Rotate(Angle(0, yaw, 0))
	-- A stale/empty bone cache can report world zero. Never use an absurd
	-- offset as the animation origin; fall back to the ragdoll's feet origin.
	if pelvisOffset:Length() <= 1 or pelvisOffset:Length() >= 128 then
		DebugPrint("bad pelvis offset " .. math.Round(pelvisOffset:Length(), 1))
		return yaw, rag:GetPos()
	end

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

-- Prefer the player model when DynaBase has merged the mixamo clips into it;
-- that is the same path the WWE moves use (real player bone cache/sequence
-- clock). Fall back to the standalone animation model.
local function PickAnimModel(ply, seq)
	if not IsValid(ply) or not ply.LookupSequence or not ply.GetModel then return ANIM_MODEL end

	local id = ply:LookupSequence(seq)
	if (not id or id < 0) and string.sub(seq, 1, 1) ~= "@" then
		id = ply:LookupSequence("@" .. seq)
	end
	if id and id >= 0 then return ply:GetModel() end
	return ANIM_MODEL
end

-- Primary getup animator: the physical WWE animator used by the working moves.
-- It uses ComputeShadowControl, so the ragdoll follows the clip smoothly
-- instead of being teleported bone-by-bone (which bounced and caused pain).
local function StartWWEGetup(ply, rag, seq, rate)
	local anm = ents.Create("wwe_ragdoll_anim")
	if not IsValid(anm) then return false end
	anm:Spawn()

	local animModel = PickAnimModel(ply, seq)
	local yaw, origin = PrepareGetup(anm, rag, seq, animModel, GetGetupYaw(ply))
	if not yaw and seq ~= SEQ_BACK then
		seq = SEQ_BACK
		animModel = PickAnimModel(ply, seq)
		yaw, origin = PrepareGetup(anm, rag, seq, animModel, GetGetupYaw(ply))
	end
	if not yaw then
		DebugPrint("wwe prep failed for " .. seq)
		anm:Remove()
		return false
	end

	-- Block fake control for the same tick the animator is created.
	rag.AnimModule = anm
	rag.hgGetupNoScrape = true
	StopGetupScrape(rag)

	local ok = anm:Setup(rag, animModel, seq, {
		pos = origin,
		angles = Angle(0, yaw, 0),
		rate = rate,
		lengthSource = ply,
		cycleEnd = 1,
		onFinish = function(anim, body)
			local owner = IsValid(body) and hg.RagdollOwner(body) or nil
			if not IsValid(owner) and IsValid(anim.Player) then owner = anim.Player end
			if not IsValid(owner) then return end
			ClearGetup(owner)
			if owner:Alive() then ForceStand(owner) end
		end,
		onCancel = function()
			if IsValid(ply) then ClearGetup(ply) end
		end,
	})
	if not ok then
		if IsValid(anm) then anm:Remove() end
		rag.AnimModule = nil
		rag.hgGetupNoScrape = nil
		return false
	end

	anm.Player = ply
	anm.Ragdoll = rag
	rag.AnimModule = anm
	ply.GetupAnim = anm
	anm:SetNWFloat("GetupCycle", 0)

	local dur = math.max(anm.Duration or 0, (anm.SeqDuration or 0) / math.max(rate, 0.05), 1)
	ply.InGetup = CurTime() + dur
	ply:SetNWFloat("InGetup", ply.InGetup)
	PlayGetupSound(ply)

	print(string.format("[GetupAnim] start %s model=%s dur=%.2f rate=%.2f",
		seq, animModel == ply:GetModel() and "player" or "anim", dur, rate))
	return true
end

-- Knockdown fall animation. Uses the model's death-forward/back clips to
-- drive the freshly faked ragdoll from standing to the ground before normal
-- ragdoll physics and the getup lock take over.
function hg.PlayFallAnim(ply, direction)
	-- Disabled: the animated knockdown lowered the body instead of letting
	-- physics drop it. Wound holding and getup animations are untouched.
	do return 0 end

	if not IsValid(ply) or not IsValid(ply.FakeRagdoll) then return 0 end
	local rag = ply.FakeRagdoll
	if IsValid(rag.AnimModule) then return 0 end

	local seq = direction == "back" and SEQ_FALL_BACK or SEQ_FALL_FRONT
	local anm = ents.Create("wwe_ragdoll_anim")
	if not IsValid(anm) then return 0 end
	anm:Spawn()
	anm.Player = ply

	local animModel = PickAnimModel(ply, seq)
	local yaw, origin = PrepareGetup(anm, rag, seq, animModel, GetGetupYaw(ply))
	if not yaw then
		seq = seq == SEQ_FALL_FRONT and SEQ_FALL_BACK or SEQ_FALL_FRONT
		animModel = PickAnimModel(ply, seq)
		yaw, origin = PrepareGetup(anm, rag, seq, animModel, GetGetupYaw(ply))
	end
	if not yaw then
		anm:Remove()
		return 0
	end

	rag.AnimModule = anm
	rag.hgGetupNoScrape = true
	StopGetupScrape(rag)

	local ok = anm:Setup(rag, animModel, seq, {
		pos = origin,
		angles = Angle(0, yaw, 0),
		rate = 1,
		lengthSource = ply,
		cycleEnd = 1,
		onFinish = function(anim, body)
			local owner = IsValid(body) and hg.RagdollOwner(body) or nil
			if not IsValid(owner) then owner = ply end
			if IsValid(owner) then owner.HG_FallAnimUntil = nil end
			if IsValid(owner) and owner.SetNWFloat then owner:SetNWFloat("HG_FallAnimUntil", 0) end
			if IsValid(body) then body.hgGetupNoScrape = nil end
		end,
		onCancel = function(anim, body)
			if IsValid(ply) then ply.HG_FallAnimUntil = nil end
			if IsValid(ply) and ply.SetNWFloat then ply:SetNWFloat("HG_FallAnimUntil", 0) end
			if IsValid(body) then body.hgGetupNoScrape = nil end
		end,
	})
	if not ok then
		if IsValid(anm) then anm:Remove() end
		rag.AnimModule = nil
		rag.hgGetupNoScrape = nil
		return 0
	end

	anm.Ragdoll = rag
	local dur = math.max(tonumber(anm.Duration) or 0, 1)
	ply.HG_FallAnimUntil = CurTime() + dur
	if ply.SetNWFloat then ply:SetNWFloat("HG_FallAnimUntil", ply.HG_FallAnimUntil) end

	-- Safety net: a broken fall animator must never leave the player unable to
	-- get up forever.
	timer.Simple(dur + 1, function()
		if not IsValid(ply) then return end
		if (ply.HG_FallAnimUntil or 0) <= CurTime() then return end
		ply.HG_FallAnimUntil = nil
		if ply.SetNWFloat then ply:SetNWFloat("HG_FallAnimUntil", 0) end
		local live = ply.FakeRagdoll
		if IsValid(live) and IsValid(live.AnimModule)
			and tostring(live.AnimModule.Seq or ""):find("wos_mma_death_", 1, true) then
			live.AnimModule:Remove()
			live.AnimModule = nil
		end
		if IsValid(live) then live.hgGetupNoScrape = nil end
	end)

	print(string.format("[FallAnim] start %s model=%s dur=%.2f",
		seq, animModel == ply:GetModel() and "player" or "anim", dur))
	return dur
end

function hg.PlayGetupAnim(ply, noRaise, forced)
	if not forced and (ply.GetupKnockdownUntil or 0) > CurTime() then
		DebugPrint("knocked down, getup blocked")
		return false
	end

	local rag = ply.FakeRagdoll
	if not IsValid(rag) then DebugPrint("no ragdoll") return false end
	if IsValid(rag.AnimModule) and not IsValid(ply.GetupAnim) then
		-- A fall/death or WWE animation owns the body. Starting a getup now
		-- would overwrite its AnimModule and fight it.
		DebugPrint("another animation owns body")
		return false
	end
	if (ply:GetNWFloat("InGetup", 0)) > CurTime() then
		-- A timer with no animator is stale (animator removed by an error or
		-- an external cancel). Do not block every future getup forever.
		if IsValid(ply.GetupAnim) or ply.GetupRaising then
			DebugPrint("already playing")
			return true
		end
		DebugPrint("stale getup timer; clearing")
		ClearGetup(ply)
	end
	if not forced and hook.Run("Should Fake Up", ply) ~= nil then DebugPrint("blocked by Should Fake Up") return false end
	if not IsOnGround(rag, ply) then DebugPrint("not on ground") return false end

	local org = ply.organism
	if org and (org.brain or 0) > BRAIN_DAMAGE_DIS then
		org.disorientation = DISORIENT_MAX
		DebugPrint("brain damage -> max disorientation")
	end

	local seq = GetLyingSeq(rag)
	if not seq then
		-- Bodies can settle on their side. Default to the back clip instead of
		-- returning false and letting the caller pop the player upright.
		seq = SEQ_BACK
		DebugPrint("no clear lying pose; defaulting to " .. seq)
	end

	-- Fake-fist IK would fight the getup arm chain.
	if hg.SetFakeFists then hg.SetFakeFists(ply, false) end

	if seq == SEQ_BACK and CanKipup(org) and math.random() < KIPUP_CHANCE then
		seq = SEQ_KIPUP
		DebugPrint("kipup roll")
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
		-- No arms to push up with; the back clip still works.
		DebugPrint("no arms, switching front getup to back")
		seq = SEQ_BACK
	end

	if (larmMissing or rarmMissing) and (seq == SEQ_FRONT or (seq == SEQ_BACK and larmMissing and rarmMissing)) then
		rate = rate * (1 - ARM_SLOWDOWN)
	end
	if seq == SEQ_FRONT then
		rate = rate * FRONT_GETUP_RATE
	end
	-- Never let pain/immobilization turn the clip into a near-freeze.
	rate = math.Clamp(rate, 0.7, 1)

	-- Primary: the WWE physical animator used by the working moves.
	if StartWWEGetup(ply, rag, seq, rate) then return true end

	-- A bad front/kipup descriptor can still leave the back clip usable.
	if seq ~= SEQ_BACK and StartWWEGetup(ply, rag, SEQ_BACK, rate) then
		print("[GetupAnim] primary clip failed; using " .. SEQ_BACK)
		return true
	end

	print("[GetupAnim] wwe setup failed for " .. tostring(seq) .. "; using fallback")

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

	local yaw, origin = PrepareGetup(anm, rag, seq, nil, GetGetupYaw(ply))
	if not yaw then
		DebugPrint("prep failed for " .. seq)
		anm:Remove()
		return false
	end

	local setupOk = anm:Setup(rag, nil, seq, {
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
			if not IsValid(ply) then return end
			DebugPrint("finished, faking up")
			ClearGetup(ply)
			if not ply:Alive() then return end
			ForceStand(ply)
		end,
		onFail = function(anm, rag)
			local ply = hg.RagdollOwner(rag)
			if not IsValid(ply) then return end
			DebugPrint("failed (void/stuck/disorientation)")
			ClearGetup(ply)
		end,
	})

	if setupOk == false then
		DebugPrint("animation setup failed for " .. seq)
		anm:Remove()
		rag.hgGetupNoScrape = nil
		return false
	end

	rag.AnimModule = anm
	ply.GetupAnim = anm
	rag.hgGetupNoScrape = true
	StopGetupScrape(rag)

	local dur = anm.Duration or anm.SeqDuration or (anm:SequenceDuration() / math.max(rate, 0.05))
	ply.InGetup = CurTime() + dur
	ply:SetNWFloat("InGetup", ply.InGetup)

	local pain = org and (org.pain or 0) or 0
	local avgpain = org and (org.avgpain or 0) or 0

	DebugPrint("playing " .. seq .. " yaw " .. math.Round(yaw, 1) .. " dur " .. math.Round(dur, 2) .. " dis " .. math.Round(dis, 2) .. " wobble " .. math.Round(wobble + painWobble, 2) .. " immob " .. math.Round(immob, 1) .. " pain " .. math.Round(pain, 1) .. " avgpain " .. math.Round(avgpain, 1) .. " rate " .. math.Round(rate, 2))
	if GetConVar("developer"):GetInt() >= 2 then StartGetupDebug(ply, rag, anm) end

	rag:EmitSound("mirrorsedge/cloth/bf_short_med" .. math.random(1, 6) .. ".wav", 50, math.random(90, 110), 0.15)
	PlayGetupSound(ply)

	return true
end

hook.Add("Should Fake Up", "HG-GetupAnim", function(ply)
	if (ply.HG_FallAnimUntil or 0) > CurTime() then return false end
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

	-- A getup naturally plants hands/feet on the floor and brushes its own
	-- faked player hull. Counting those as disrupting impacts cancelled the
	-- clip almost immediately. Only real props, bodies and players can knock a
	-- rising body back down here.
	local hit = data.HitEntity
	if not IsValid(hit) or hit:IsWorld() then return end
	if hit == ply or hit == rag then return end
	if hit == ply.FakeRagdoll or hit == ply.OldRagdoll or hit == ply.FakeRagdollOld then return end
	if hit:IsRagdoll() and hg.RagdollOwner(hit) == ply then return end
	-- Only another standing player can physically interrupt a rising body.
	-- Floor, props, doors and other loose ragdolls are animation contact, not
	-- an attack; the damage hook already handles real hits.
	if not hit:IsPlayer() then return end

	local speed = data.OurOldVelocity and data.OurOldVelocity:Length() or 0
	if data.TheirOldVelocity then
		speed = math.max(speed, data.TheirOldVelocity:Length())
	end
	if speed < IMPACT_MIN then return end

	target.Disrupt = (target.Disrupt or 0) + (speed - IMPACT_MIN) * IMPACT_MUL
	if target.Disrupt >= DISRUPT_MAX then
		print(string.format("[GetupAnim] cancelled by impact %.0f (%.1f/%.0f)",
			speed, target.Disrupt, DISRUPT_MAX))
		hg.CancelGetup(ply)
	end
end)

print("[getup] sv_getup remake base loaded")

concommand.Add("hg_getuptest", function(ply)
	if not IsValid(ply) then return end
	print("[GetupAnim]", "rag", tostring(ply.FakeRagdoll), "anim", tostring(ply.GetupAnim),
		"remaining", math.Round((ply:GetNWFloat("InGetup", 0) or 0) - CurTime(), 2))
	if IsValid(ply.FakeRagdoll) and not IsValid(ply.GetupAnim) then
		hg.PlayGetupAnim(ply, true, true)
	end
end)
