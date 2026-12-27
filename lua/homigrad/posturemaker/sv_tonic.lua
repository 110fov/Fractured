-- Brain stiffening. Makes the two posture systems work on one body in turns
-- instead of against each other:
--
--   sv_brainfuckv2.lua (remorse)    picks and moves the body into decorticate /
--                                   decerebrate from 12% brain damage
--   sv_posture_force.lua (fractured) fencing and the light decorticate below that
--   this file                       holds, trembles, slackens and re-tightens
--                                   whichever pose the body was given
--
-- One cycle:  pose -> hold (joints locked, fine tremor) -> slack -> pose ...
-- Every wave is shorter than the last. When they run out the body lies limp
-- until it is hurt again, which brings one more wave. A corpse gets one hold.
--
-- Priority over a body: neck cut > seizure > death rigidity > posture > limp.
--
-- hg_posturing 0/1            this whole layer
-- hg_posture_test <stage>     see the bottom of the file
if not SERVER then return end

hg = hg or {}
hg.Tonic = hg.Tonic or {}
local T = hg.Tonic

local CurTime, IsValid, math_Rand, math_random = CurTime, IsValid, math.Rand, math.random
local FOREVER = 1e9

local cvOn = CreateConVar("hg_posturing", "1", FCVAR_ARCHIVE,
	"Fractured brain posturing and stiffening on living and dying bodies: 1 on, 0 off", 0, 1)

function T.Enabled() return cvOn:GetBool() end

-- hold / slack are seconds, tremor is degrees per second added to loose ends
local KINDS = {
	fencing = { pose = 1.0, hold = { 4, 9 }, slack = { 1, 1 }, waves = { 0, 0 }, tremor = 16 },
	decorticate = { pose = 1.8, hold = { 8, 16 }, slack = { 3, 7 }, waves = { 2, 4 }, tremor = 24, legs = true },
	decerebrate = { pose = 2.2, hold = { 10, 20 }, slack = { 4, 9 }, waves = { 3, 6 }, tremor = 34, legs = true },
}
T.VariantKind = { "fencing", "decorticate", "decerebrate" }

-- remorse eases its drive out over 8 seconds and lets go at 18
local V2_FADE, V2_RESTED = 8, 19

local function NeckCutOwns(org)
	if org.hgNeckSlashActive then return true end
	return org.hgNeckSlashAt ~= nil and CurTime() - org.hgNeckSlashAt < 3
end

local function Headless(rag, org)
	return rag.noHead or rag.headexploded or rag:GetNWBool("HG_NoHead") or (org and org.headamputated) or false
end

local function SetClench(rag, on)
	local v = on and 1 or 0
	if rag:GetNWInt("hgPostureClench", 0) ~= v then rag:SetNWInt("hgPostureClench", v) end
end

local function Unlock(rag, smooth)
	if hg.Posture then hg.Posture.Stop(rag, smooth and math.max(smooth, 0.3) or 1.2) end
	if hg.Euphoria and hg.Euphoria.Unstiffen then hg.Euphoria.Unstiffen(rag, smooth) end
end

local function StopDrive(rag, instant)
	if hg.Euphoria and hg.Euphoria.Stop then hg.Euphoria.Stop(rag, instant) end
end

-- ---------------------------------------------------------------------------
-- which joints may lock
-- ---------------------------------------------------------------------------
-- A lock pins where a bone starts, so an elbow stays bent only if the hand is
-- locked and a leg stays straight only if the foot is.
local LIMBS = {
	{ "larm", { "ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_L_Forearm", "ValveBiped.Bip01_L_Hand" } },
	{ "rarm", { "ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_R_Hand" } },
	{ "lleg", { "ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_L_Foot" }, true },
	{ "rleg", { "ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_R_Foot" }, true },
}
local TRUNK = {
	"ValveBiped.Bip01_Spine", "ValveBiped.Bip01_Spine1", "ValveBiped.Bip01_Spine2",
	"ValveBiped.Bip01_Spine4", "ValveBiped.Bip01_Neck1", "ValveBiped.Bip01_Head1",
}

-- nil when the cord is cut above the arms: nothing below it can stiffen
local function LockBones(org, legs)
	local lim = hg.organism
	if (org.spine3 or 0) >= (lim.fake_spine3 or 0.5) or (org.spine2 or 0) >= (lim.fake_spine2 or 1) then return end
	if (org.spine1 or 0) >= (lim.fake_spine1 or 1) then legs = false end

	local bones = {}
	for i = 1, #TRUNK do bones[TRUNK[i]] = true end
	for i = 1, #LIMBS do
		local limb = LIMBS[i]
		local key = limb[1]
		-- broken, dislocated and missing limbs stay loose
		if (legs or not limb[3]) and (org[key] or 0) < 1
			and not org[key .. "amputated"] and not org[key .. "dislocation"] then
			for j = 1, 3 do bones[limb[2][j]] = true end
		end
	end
	return bones
end
T.LockBones = LockBones

-- ---------------------------------------------------------------------------
-- tremor
-- ---------------------------------------------------------------------------
local TREMOR_BONES = {
	"ValveBiped.Bip01_L_Hand", "ValveBiped.Bip01_R_Hand",
	"ValveBiped.Bip01_L_Forearm", "ValveBiped.Bip01_R_Forearm",
	"ValveBiped.Bip01_L_Foot", "ValveBiped.Bip01_R_Foot",
	"ValveBiped.Bip01_Head1",
}

local function Tremble(rag, amount)
	if hg.Motor and hg.Motor.Get(rag) then return end -- shivers by itself
	for i = 1, #TREMOR_BONES do
		local bone = rag:LookupBone(TREMOR_BONES[i])
		local index = bone and rag:TranslateBoneToPhysBone(bone) or -1
		local phys = index > 0 and rag:GetPhysicsObjectNum(index) or nil
		if IsValid(phys) and phys:IsMotionEnabled() then
			phys:Wake()
			phys:AddAngleVelocity(VectorRand(-amount, amount))
		end
	end
end

local shaking = setmetatable({}, { __mode = "k" })

-- fading tremble without a pose, for a body dying of a head wound
function T.StartTremor(rag, duration, amount)
	if not IsValid(rag) or not rag:IsRagdoll() then return end
	-- single jerks that die down, or the legs of a sleeping dog
	if hg.Motor then
		hg.Motor.Start(rag, math_random(5) <= 2 and "dog" or "twitch", { time = duration, fade = true, wait = true })
		return
	end
	shaking[rag] = { ends = CurTime() + duration, dur = duration, amount = amount }
end

local nextShake = 0
hook.Add("Think", "hg_tonic_tremor", function()
	if next(shaking) == nil then return end
	local now = CurTime()
	if nextShake > now then return end
	nextShake = now + 0.1

	for rag, s in pairs(shaking) do
		if not IsValid(rag) or now >= s.ends or Headless(rag, rag.organism) then
			shaking[rag] = nil
		else
			Tremble(rag, s.amount * (s.ends - now) / s.dur)
		end
	end
end)

-- ---------------------------------------------------------------------------
-- the cycle
-- ---------------------------------------------------------------------------
local function Finish(rag, t, smooth)
	t.phase, t.ends = "done", FOREVER
	Unlock(rag, smooth)
	StopDrive(rag)
	SetClench(rag, false)
	if t.v2 then
		rag.brainfuckv2PoseStart = CurTime() - V2_RESTED
		t.start = rag.brainfuckv2PoseStart
	end
end

-- drop everything this layer holds on the body
function T.End(rag, instant)
	if not IsValid(rag) or not rag.hgTonic then return end
	rag.hgTonic = nil
	Unlock(rag, instant and 0 or nil)
	StopDrive(rag, instant)
	SetClench(rag, false)
end

-- Called on every organism think of a postured body. Returns the phase; the
-- caller moves the body only while it is "pose".
function T.Step(rag, org, kind, corpse, v2)
	-- gun, blunt and stab wounds end in different poses
	if hg.Posture and hg.Posture.KindFor then kind = hg.Posture.KindFor(rag, org, kind) end
	local def = KINDS[kind]
	if not def then return "done" end
	if hg.Posture and hg.Posture.RagGone(rag) then
		if rag.hgTonic then T.End(rag) end
		return "done"
	end
	-- the muscles do it (fake/sv_posture_motor.lua); nil = the cord is cut
	local function Pose()
		local bones = LockBones(org, def.legs)
		if bones and hg.Posture then hg.Posture.Play(rag, kind, rag.hgPostureSub or 1, 1.4, { legs = bones["ValveBiped.Bip01_L_Thigh"] or bones["ValveBiped.Bip01_R_Thigh"] or false }) end
	end
	-- falling from a headshot, tased, seizing: the pose comes after that
	if hg.Motor and hg.Motor.Busy(rag, 4) then return "busy" end

	local now = CurTime()
	local t = rag.hgTonic

	-- remorse started the pose over (new wound, deeper damage): let it move
	local restarted = t and v2 and t.phase ~= "pose" and rag.brainfuckv2PoseStart ~= t.start
	if not t or t.kind ~= kind or t.v2 ~= v2 or restarted then
		if t then Unlock(rag, 0) end
		t = {
			kind = kind, v2 = v2, wave = 0,
			waves = math_random(def.waves[1], def.waves[2]),
			phase = "pose", ends = now + def.pose,
		}
		rag.hgTonic = t
		-- hit with something heavy: one side is always much worse
		rag.hgPostureSub = org.hgTrauma == "blunt" and kind == "decorticate" and math_random(3) > 1 and 3 or math_random(3)
	end

	if v2 then SetClench(rag, t.phase == "pose" or t.phase == "hold") end

	-- a crushing blow leaves the body limp for a moment (hg_brain_injury.lua)
	if (rag.hgStiffenSuppressedUntil or 0) > now and t.phase ~= "done" then
		if t.phase ~= "slack" then Unlock(rag, 0) end
		StopDrive(rag)
		t.phase, t.ends = "slack", rag.hgStiffenSuppressedUntil
		if v2 then
			rag.brainfuckv2PoseStart = now - V2_RESTED
			t.start = rag.brainfuckv2PoseStart
		end
		return "slack"
	end

	if t.phase == "hold" then
		-- locked: the drives must let go, two forces on one joint make it jump
		if rag.hgEuphoriaStiff then StopDrive(rag) end
		if now < t.ends then
			Pose()
			return "hold"
		end
		if corpse or t.wave >= t.waves then
			Finish(rag, t, 2.6)
			return "done"
		end
		Unlock(rag, 1.8)
		StopDrive(rag)
		t.phase, t.ends = "slack", now + math_Rand(def.slack[1], def.slack[2])
		if v2 then
			rag.brainfuckv2PoseStart = now - V2_RESTED
			t.start = rag.brainfuckv2PoseStart
		end
		return "slack"
	end

	if t.phase == "done" then return "done" end

	if t.phase == "slack" and corpse then
		Finish(rag, t, 1.8)
		return "done"
	end

	if now < t.ends then
		if t.phase == "pose" then Pose() end
		return t.phase
	end

	if t.phase == "slack" then
		Unlock(rag, 0)
		t.wave = t.wave + 1
		t.phase, t.ends = "pose", now + def.pose * 0.8
		-- skips remorse's opening jerk and pulls a little softer than the first time
		if v2 then rag.brainfuckv2PoseStart = now - 2 end
		return "pose"
	end

	-- pose reached: lock it
	local seconds = math_Rand(def.hold[1], def.hold[2]) * 0.82 ^ t.wave
	t.phase, t.ends = "hold", now + seconds
	t.start = rag.brainfuckv2PoseStart
	Pose()
	return "hold"
end

local function BodyOf(owner)
	if owner:IsPlayer() then return owner:Alive() and owner.FakeRagdoll or nil end
	return owner:IsRagdoll() and owner or nil
end

-- the remorse postures; sv_posture_force.lua steps its own
hook.Add("Org Think", "hg_tonic", function(owner, org)
	if not org or not IsValid(owner) then return end
	local rag = BodyOf(owner)
	if not IsValid(rag) or (rag.organism and rag.organism ~= org) then return end

	-- death rigidity holds the body with its own lock (hg_euphoria.lua)
	if rag.hgDecerebrateRigidity then rag.hgTonic = nil return end

	local posture = org.brainfuckv2Posture
	local corpse = not owner:IsPlayer() and not org.fakePlayer
	if posture and T.Enabled() and KINDS[posture]
		and (not corpse or not hg.PostureDead or hg.PostureDead()) and (corpse or org.otrub) and not (org.seizureActive and not corpse)
		and not NeckCutOwns(org) and not Headless(rag, org)
		and (not corpse or not hg.CorpseStiffeningEnabled or hg.CorpseStiffeningEnabled())
		and hg.HasHeadTrauma and hg.HasHeadTrauma(org) then
		T.Step(rag, org, posture, corpse, true)
	elseif rag.hgTonic and rag.hgTonic.v2 then
		T.End(rag, NeckCutOwns(org) or org.seizureActive)
	end
end)

-- hurting a limp, postured body makes it tense up again
hook.Add("HomigradDamage", "hg_tonic_stimulus", function(victim, dmgInfo)
	if not IsValid(victim) or dmgInfo:GetDamage() < 6 then return end
	local ply = victim
	if not ply:IsPlayer() then ply = hg.RagdollOwner(victim) end
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end

	local rag = ply.FakeRagdoll
	local t = IsValid(rag) and rag.hgTonic
	-- (held already: it tightens, sv_posture_motor.lua)
	if t and t.phase ~= "slack" and t.phase ~= "done" and CurTime() - (rag.hgPostureHurt or 0) > 4 then rag.hgPostureHurt = CurTime() end
	if not t or t.kind == "fencing" or (t.phase ~= "slack" and t.phase ~= "done") then return end

	local now = CurTime()
	if (t.nextStimulus or 0) > now then return end
	t.nextStimulus = now + 8
	t.waves = math.max(t.waves, t.wave + 1)
	t.phase, t.ends = "slack", now + math_Rand(0.15, 0.5)
end)

-- a killing head wound leaves most bodies trembling for a few seconds
hook.Add("RagdollDeath", "hg_tonic_death", function(ply, rag)
	if not T.Enabled() or not IsValid(ply) or not IsValid(rag) or not rag:IsRagdoll() then return end
	if hg.PostureDead and not hg.PostureDead() then
		shaking[rag] = nil
		return
	end
	if hg.CorpseStiffeningEnabled and not hg.CorpseStiffeningEnabled() then return end

	-- the living pose drive must not stay behind on the corpse
	if rag.hgTonic and not rag.hgTonic.v2 then StopDrive(rag) end

	local org = ply.organism
	if not org or NeckCutOwns(org) or Headless(rag, org) then return end
	if not (hg.HasHeadTrauma and hg.HasHeadTrauma(org)) then return end
	if (org.spine3 or 0) >= (hg.organism.fake_spine3 or 0.5) then return end
	if math_random() < 0.95 then T.StartTremor(rag, math_Rand(6, 14), 30) end
end)

cvars.AddChangeCallback("hg_posturing", function(_, _, new)
	if tonumber(new) == 1 then return end
	for rag in pairs(shaking) do shaking[rag] = nil end
	for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do T.End(rag) end
end, "hg_tonic_toggle")

-- ---------------------------------------------------------------------------
-- hg_posture_test <stage> [player]      superadmin or server console
--   fencing | decorticate | decerebrate   knocks out and poses (no injury)
--   remorse     gives 30% brain damage, so remorse poses and this layer holds
--   severe      the same with 48%
--   stiffen     locks the body as it lies for 6 seconds
--   tremor      trembling only
--   clear       lets go of the body
--   status      prints what owns the body
-- ---------------------------------------------------------------------------
local STAGES = { fencing = 1, decorticate = 2, decerebrate = 3 }

concommand.Add("hg_posture_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsSuperAdmin() then return end
	local function Say(msg)
		if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, "[posture] " .. msg) else print("[posture] " .. msg) end
	end

	local stage = string.lower(args[1] or "")
	local target = ply
	if args[2] and args[2] ~= "" then
		target = nil
		local name = string.lower(args[2])
		for _, v in ipairs(player.GetAll()) do
			if string.find(string.lower(v:Nick()), name, 1, true) then target = v break end
		end
	end
	if not IsValid(target) or not target:Alive() or not target.organism then Say("no living player found") return end

	local org, rag = target.organism, target.FakeRagdoll
	if stage == "status" then
		local t = IsValid(rag) and rag.hgTonic
		Say(string.format("%s: brain %.2f, unconscious %s, head trauma %s, remorse %s (rolled %s), fractured %s, phase %s wave %s/%s, locked %s",
			target:Nick(), org.brain or 0, tostring(org.otrub), tostring(hg.HasHeadTrauma(org)),
			tostring(org.brainfuckv2Posture), tostring(org.brainfuckv2Allowed),
			tostring(T.VariantKind[org.hgPostureVariant or 0]), t and t.phase or "none", t and t.wave or 0, t and t.waves or 0,
			tostring(IsValid(rag) and rag.hgEuphoriaStiff ~= nil)))
		return
	elseif stage == "clear" then
		if hg.ClearPosture then hg.ClearPosture(org) end
		if IsValid(rag) then
			local t = rag.hgTonic
			if t and t.v2 then Finish(rag, t, 0) else T.End(rag, true) end
			shaking[rag] = nil
		end
		org.unconUntil = nil
		Say("cleared " .. target:Nick())
		return
	end

	if not STAGES[stage] and stage ~= "remorse" and stage ~= "severe" and stage ~= "stiffen" and stage ~= "tremor" then
		Say("stages: fencing decorticate decerebrate remorse severe stiffen tremor clear status")
		return
	end
	if not T.Enabled() then Say("hg_posturing is 0") return end

	if stage == "stiffen" or stage == "tremor" then
		hg.ForceDown(target, 7, "posture test")
		timer.Simple(1, function()
			local body = IsValid(target) and target.FakeRagdoll
			if not IsValid(body) then return end
			if stage == "tremor" then T.StartTremor(body, 6, 34) return end
			local bones = LockBones(org, true)
			if bones and hg.Euphoria and hg.Euphoria.Stiffen then hg.Euphoria.Stiffen(body, 6, 0, bones) end
		end)
	else
		org.unconUntil = math.max(org.unconUntil or 0, CurTime() + 60)
		org.hgHeadTraumaUntil = CurTime() + 120
		if STAGES[stage] then
			org.hgPostureWant = STAGES[stage]
			org.hgWasOtrub = false
		else
			org.brain = math.max(org.brain or 0, stage == "severe" and 0.48 or 0.3)
			org.brainfuckv2Allowed = true
		end
		hg.ForceDown(target, 1, "posture test")
	end
	Say(stage .. " on " .. target:Nick())
end)
