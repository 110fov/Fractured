-- Seizures: myoclonic, tonic, clonic and tonic-clonic.
--
-- A seizure is ONE type, or the realistic two-type chain tonic -> clonic.
-- Myoclonus is normally a single conscious jerk; when the brain damage came
-- from hypoxia or head injury it can build and hand over to tonic -> clonic.
-- Each event ends with a limp postictal tail (recovery, not a seizure phase).
--
-- Jerks are impulses on the fake ragdoll's physics objects, so posturing layers
-- underneath. The victim is forced into the ragdoll for the whole event.
--
-- hg_seizure_test 0/1
-- hg_seizure <myoclonic|tonic|clonic|tonicclonic> [player]

local CurTime = CurTime
local IsValid = IsValid

local CVAR_TEST = "hg_seizure_test"

local cvTest = ConVarExists(CVAR_TEST) and GetConVar(CVAR_TEST) or CreateConVar(CVAR_TEST, "0",
	FCVAR_ARCHIVE, "Allow the hg_seizure test command: 0 off, 1 on", 0, 1)

local TYPES = {
	myoclonic = true,
	tonic = true,
	clonic = true,
	tonicclonic = true,
}

local BONES = {
	arms = {
		"ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_R_UpperArm",
		"ValveBiped.Bip01_L_Forearm", "ValveBiped.Bip01_R_Forearm",
		"ValveBiped.Bip01_L_Hand", "ValveBiped.Bip01_R_Hand",
	},
	legs = {
		"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_R_Thigh",
		"ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_R_Calf",
		"ValveBiped.Bip01_L_Foot", "ValveBiped.Bip01_R_Foot",
	},
	larm = { "ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_L_Forearm", "ValveBiped.Bip01_L_Hand" },
	rarm = { "ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_R_Hand" },
	lleg = { "ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_L_Foot" },
	rleg = { "ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_R_Foot" },
	head = { "ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Neck1" },
	spine = { "ValveBiped.Bip01_Spine", "ValveBiped.Bip01_Spine1", "ValveBiped.Bip01_Spine2" },
}

-- Stylised: a full seizure runs 20-30 seconds regardless of type.
local SEIZURE_MIN, SEIZURE_MAX = 20, 30

-- Neck-cut priority: its own convulsion/pose cycles own the body, so brain
-- seizure jerks must neither start nor keep running on top of them.
local function NeckCutOwns(org)
	if not org then return false end
	if org.hgNeckSlashActive then return true end
	local at = org.hgNeckSlashAt
	return at ~= nil and (CurTime() - at) < 3
end

local function PhysFor(rag, name)
	local bone = rag:LookupBone(name)
	if not bone then return nil end

	local physBone = rag:TranslateBoneToPhysBone(bone)
	if not physBone or physBone < 0 then return nil end

	return rag:GetPhysicsObjectNum(physBone)
end

-- One jerk for a whole limb group. Randomising per bone made the upper arm,
-- forearm and hand twist independently, so the limb folded at every joint
-- instead of snapping as one piece.
local function Jerk(rag, list, strength)
	if not list or #list == 0 then return end

	local ang = VectorRand(-strength, strength)
	local force = VectorRand(-strength * 2.5, strength * 2.5) / #list

	for _, name in ipairs(list) do
		local phys = PhysFor(rag, name)
		if IsValid(phys) then
			phys:Wake()
			phys:AddAngleVelocity(ang)
			phys:ApplyForceCenter(force)
		end
	end
end

-- Phase list for one seizure. Names: myoclonic, tonic, clonic, postictal.
local function Plan(kind, opts)
	opts = opts or {}
	local total = math.Rand(SEIZURE_MIN, SEIZURE_MAX)
	local phases = {}

	local function add(name, dur, focal)
		if dur and dur > 0.5 then
			phases[#phases + 1] = { name = name, dur = dur, focal = focal }
		end
	end

	local function clonicPhase(dur)
		-- Sometimes the jerking stays in one limb, which reads as a focal fit.
		local focal
		if math.random() < 0.3 then
			focal = ({ BONES.larm, BONES.rarm, BONES.legs })[math.random(3)]
		end
		add("clonic", dur, focal)
	end

	if kind == "myoclonic" then
		if opts.developing then
			-- Hypoxic or injured brain: the jerks build, then hand over to a
			-- full tonic-clonic event. Still one seizure, just a longer one.
			local pre = math.Rand(4, 7)
			local tonic = math.Rand(3, 5)
			local post = math.Rand(4, 6)
			add("myoclonic", pre)
			add("tonic", tonic)
			clonicPhase(math.max(total - pre - tonic - post, 6))
			add("postictal", post)
		else
			-- Ordinary myoclonus: one jerk, short by design. It must not read
			-- as convulsing.
			add("myoclonic", math.Rand(0.9, 1.4))
		end
	elseif kind == "tonic" then
		add("tonic", total - 5)
		add("postictal", 5)
	elseif kind == "clonic" then
		clonicPhase(total - 5)
		add("postictal", 5)
	else -- tonicclonic: the only two-type chain, stiffening then convulsing
		local tonic = math.Rand(3, 6)
		local post = math.Rand(4, 6)
		add("tonic", tonic)
		clonicPhase(total - tonic - post)
		add("postictal", post)
	end

	if #phases == 0 then clonicPhase(total) end

	return phases
end

-- Myoclonus is an awake event. These helpers also decide whether a myoclonic
-- jerk is allowed to grow into a tonic-clonic seizure: only when the brain
-- damage came from hypoxia or from head injury.
local function IsConscious(org)
	if not org then return false end
	if org.otrub or org.incapacitated then return false end
	if (org.consciousness or 1) < 0.5 then return false end

	if org.isPly then
		local owner = org.owner
		if not IsValid(owner) or not owner:IsPlayer() or not owner:Alive() then return false end
	end

	return true
end

local function HasHypoxicBrainDamage(org)
	if (org.brain or 0) <= 0.1 then return false end

	return org.brainDamageActive == true
		or org.lowO2StartTime ~= nil
		or org.heartstop == true
		or (org.blood or 5000) < 2500
end

local function HasInjuryBrainDamage(org)
	if (org.brain or 0) <= 0.1 then return false end
	return hg.HasHeadTrauma and hg.HasHeadTrauma(org) or false
end

local function StartSeizure(org, kind, opts)
	opts = opts or {}
	if not org or org.seizure or org.headamputated then return end
	if NeckCutOwns(org) then return end
	if not TYPES[kind] then kind = "tonicclonic" end

	-- Myoclonus is a conscious event. If the victim is already out, do not
	-- pretend they are aware: use a clonic event instead.
	if kind == "myoclonic" and not IsConscious(org) then
		kind = "clonic"
		opts.developing = nil
	end

	local developing = kind == "myoclonic" and opts.developing and true or false
	local phases = Plan(kind, { developing = developing })
	local total = 0
	for _, phase in ipairs(phases) do total = total + phase.dur end

	local now = CurTime()
	org.seizure = {
		kind = kind,
		phases = phases,
		index = 1,
		start = now,
		phaseStart = now,
		phaseEnd = now + phases[1].dur,
		nextJerk = now,
		duration = total,
		developing = developing or nil,
		conscious = IsConscious(org) or nil,
		-- Individual convulsion speed, rolled once per seizure.
		clonicSpeed = math.Rand(0.85, 1.35),
	}

	-- The victim cannot stand for the whole seizure, postictal tail included.
	-- A short conscious myoclonic only needs a brief down window; a developing
	-- one becomes tonic-clonic, so hold it for the whole event.
	local ply = IsValid(org.owner) and org.owner:IsPlayer() and org.owner
	if ply and hg.ForceDown then
		if kind == "myoclonic" and not developing then
			-- A standing victim can still be jerked if faking is unavailable.
			if not hg.ForceDown(ply, total + 0.6, "myoclonic") then
				ply:ViewPunch(Angle(math.Rand(-5, 5), math.Rand(-5, 5), math.Rand(-8, 8)))
			end
		else
			hg.ForceDown(ply, total + 0.5, "seizure")
		end
	end
end

hg.StartSeizure = StartSeizure

-- A heavier hit can override an ongoing seizure. Stops the state machine and
-- releases any tonic stiffening; the body is then left limp/ragdolled.
function hg.StopSeizure(org)
	if not org then return end
	org.seizure = nil
	org.next_seizure = CurTime() + 8

	local owner = org.owner
	local rag = IsValid(owner) and (owner.FakeRagdoll or (owner:IsRagdoll() and owner)) or nil
	if IsValid(rag) then
		if hg.Euphoria and hg.Euphoria.Unstiffen then hg.Euphoria.Unstiffen(rag) end
		rag.hgStiffenSuppressedUntil = CurTime() + 1.5
	end
end

local function RunSeizure(org, rag, sz)
	local now = CurTime()

	-- Keep re-asserting the block: the victim must not stand mid-seizure.
	local ply = IsValid(org.owner) and org.owner:IsPlayer() and org.owner
	if ply and hg.ForceDown then
		hg.ForceDown(ply, 0.5, "seizure")
	end

	local phase = sz.phases[sz.index]
	if not phase then
		org.seizure = nil
		return
	end

	if now >= sz.phaseEnd then
		if sz.tonicOn then
			sz.tonicOn = nil

			if hg.Euphoria and hg.Euphoria.Unstiffen then
				hg.Euphoria.Unstiffen(rag)
			end
		end

		sz.index = sz.index + 1
		phase = sz.phases[sz.index]

		if not phase then
			org.seizure = nil
			return
		end

		sz.phaseStart = now
		sz.phaseEnd = now + phase.dur
		sz.nextJerk = now
	end

	if phase.name == "tonic" then
		if not sz.tonicOn then
			sz.tonicOn = true

			-- Euphoria joint lock gives the tonic phase real rigidity. The
			-- timeout is a fallback; the phase change removes it early so a
			-- tonic-clonic seizure can still convulse in the clonic phase.
			if hg.Euphoria and hg.Euphoria.Stiffen then
				-- Let the initial tonic jerk settle before the joints lock.
				hg.Euphoria.Stiffen(rag, phase.dur + 0.2, 0.2)
			end

			Jerk(rag, BONES.spine, 220)
		end

		-- Pure stiffening: no tremors, no jerks while the tonic phase runs.
		return
	elseif sz.tonicOn then
		sz.tonicOn = nil

		if hg.Euphoria and hg.Euphoria.Unstiffen then
			hg.Euphoria.Unstiffen(rag)
		end
	end

	-- Postictal: limp and unresponsive. No jerks, just the forced ragdoll.
	if phase.name == "postictal" then return end
	if now < sz.nextJerk then return end

	if phase.name == "myoclonic" then
		if sz.developing then
			-- Hypoxic / injured brain: the jerks get closer and stronger until
			-- the tonic phase takes over.
			local span = math.max(sz.phaseEnd - sz.phaseStart, 0.1)
			local t = 1 - math.Clamp((sz.phaseEnd - now) / span, 0, 1)
			local strength = 140 + 160 * t
			local limb = ({ BONES.larm, BONES.rarm, BONES.lleg, BONES.rleg })[math.random(4)]

			Jerk(rag, limb, strength)
			sz.nextJerk = now + math.Remap(t, 0, 1, 1.1, 0.45)
			return
		end

		-- Ordinary myoclonus: exactly one jerk, then rest. It must not read as
		-- convulsing (that is clonic).
		if not sz.myoclonicDone then
			sz.myoclonicDone = true
			local limb = ({ BONES.larm, BONES.rarm, BONES.lleg, BONES.rleg })[math.random(4)]
			Jerk(rag, limb, 200)
		end
		return
	end

	-- Clonic: the amplitude decays towards the end, but the rolled speed is
	-- kept. Once per clonic phase there is a 50% chance to step up to a higher
	-- speed partway through, which is then kept.
	if phase.name == "clonic" then
		if not sz.clonicBoostAt then
			sz.clonicBoostAt = now + math.Rand(2.5, 5)
		elseif not sz.clonicBoostRolled and now >= sz.clonicBoostAt then
			sz.clonicBoostRolled = true
			if math.random() < 0.5 then
				local oldSpeed = sz.clonicSpeed or 1
				sz.clonicSpeed = math.min(math.Rand(oldSpeed + 0.25, oldSpeed + 0.55), 2.0)
			end
		end
	end

	local span = math.max(sz.phaseEnd - sz.phaseStart, 0.1)
	local left = math.Clamp((sz.phaseEnd - now) / span, 0, 1)
	local strength = 260 * (0.35 + 0.65 * left)
	local speed = sz.clonicSpeed or 1

	Jerk(rag, phase.focal or ((math.random(2) == 1) and BONES.arms or BONES.legs), strength)

	if not phase.focal and math.random() < 0.35 then
		Jerk(rag, BONES.head, strength * 0.6)
	end

	sz.nextJerk = now + 0.34 / speed
end

local function RollSeizure(org)
	local brain = org.brain or 0
	local conscious = IsConscious(org)
	local developing = conscious and (HasHypoxicBrainDamage(org) or HasInjuryBrainDamage(org))
	local posturing = org.hgPostureVariant ~= nil
	local kind

	if brain >= 0.9 then
		kind = "tonicclonic"
	elseif posturing then
		-- Posturing victims still seize; the posed body reads best with a
		-- convulsive clonic event most of the time.
		local r = math.random()
		if r < 0.7 then kind = "clonic"
		elseif r < 0.9 then kind = "tonicclonic"
		else kind = "tonic" end
	elseif conscious and not developing then
		-- Awake and no hypoxic/injury brain damage: usually a single jerk.
		kind = math.random() < 0.75 and "myoclonic" or "clonic"
	else
		local r = math.random()
		if r < 0.35 then kind = "myoclonic"
		elseif r < 0.6 then kind = "clonic"
		elseif r < 0.78 then kind = "tonic"
		else kind = "tonicclonic" end
	end

	-- Myoclonus requires awareness. An unconscious victim gets a clonic event
	-- instead of a fake conscious jerk.
	if kind == "myoclonic" and not conscious then
		kind = "clonic"
		developing = false
	end

	StartSeizure(org, kind, { developing = developing })
end

hg.organism.module.spasms = {}
local module = hg.organism.module.spasms

module[1] = function(org)
	org.seizure = nil
	org.next_seizure = 0
end

module[2] = function(owner, org, timeValue)
	if org.alive == false or org.headamputated then return end

	-- A neck cut keeps its own clonic/panic cycles. Stop any brain seizure that
	-- was already running and leave the next roll blocked while it owns the body.
	if NeckCutOwns(org) then
		if org.seizure then
			hg.StopSeizure(org)
		else
			org.next_seizure = math.max(org.next_seizure or 0, CurTime() + 3)
		end
		return
	end

	local rag = (owner.IsPlayer and owner:IsPlayer()) and owner.FakeRagdoll or owner
	local hasRag = IsValid(rag) and rag:IsRagdoll()

	if org.seizure then
		if not hasRag then
			-- The body vanished mid-event; do not leave the state stuck.
			org.seizure = nil
			return
		end
		RunSeizure(org, rag, org.seizure)
		return
	end

	-- Myoclonus can follow head trauma even before brain damage is high.
	local headTrauma = hg.HasHeadTrauma and hg.HasHeadTrauma(org)
	local hypoxic = HasHypoxicBrainDamage(org)
	local brain = org.brain or 0

	if brain < 0.1 and not headTrauma then return end
	if CurTime() < (org.next_seizure or 0) then return end

	org.next_seizure = CurTime() + math.Rand(6, 14) * (1.2 - math.Clamp(brain, 0, 1))

	if brain < 0.25 then
		-- Low brain damage: awake victims get a brief myoclonic jerk. A body
		-- already locked in a posture can still throw a clonic fit.
		if org.hgPostureVariant then
			if math.random() < 0.3 then
				StartSeizure(org, "clonic", { developing = false })
			end
		elseif IsConscious(org) and math.random() < 0.25 then
			local developing = HasHypoxicBrainDamage(org) or HasInjuryBrainDamage(org)
			StartSeizure(org, "myoclonic", { developing = developing })
		end
		return
	end

	if not (headTrauma or hypoxic) then return end

	if math.random() < math.Clamp((brain - 0.2) * 1.5, 0, 1) then
		RollSeizure(org)
	end
end

-- A heavy head hit can immediately provoke a convulsive seizure. This is
-- separate from the slow brain-damage roll and is biased to clonic.
hook.Add("HomigradDamage", "hg_seizure_head_trauma", function(victim, dmgInfo, hitgroup)
	if hitgroup ~= HITGROUP_HEAD or not dmgInfo then return end

	local ply = victim
	if IsValid(ply) and not ply:IsPlayer() and hg.RagdollOwner then
		ply = hg.RagdollOwner(ply) or ply
	end

	local org = IsValid(ply) and ply.organism or (IsValid(victim) and victim.organism)
	if not org or org.seizure or org.headamputated or org.alive == false then return end

	local owner = org.owner
	if IsValid(owner) and owner:IsPlayer() and not owner:Alive() then return end

	local dmg = dmgInfo:GetDamage()
	if dmg < 15 then return end
	-- The overwhelming hit deliberately breaks everything instead.
	if dmg >= (hg.FULL_BRAIN_BREAK_DAMAGE or 65) then return end

	local brain = org.brain or 0
	local chance = math.Clamp(0.08 + dmg / 120 + brain * 0.35, 0.08, 0.7)
	if math.random() >= chance then return end

	local kind = math.random() < 0.65 and "clonic" or "tonicclonic"
	StartSeizure(org, kind, { developing = false })
	if org.seizure then
		org.next_seizure = CurTime() + math.Rand(10, 18)
	end
end)

concommand.Add("hg_seizure", function(ply, _, args)
	if not cvTest:GetBool() then
		print("[hg_seizure] set hg_seizure_test 1 first")
		return
	end

	if IsValid(ply) and not (ply:IsAdmin() or ply:IsSuperAdmin()) then return end

	local kind = string.lower(tostring(args[1] or ""))
	if not TYPES[kind] then
		print("[hg_seizure] usage: hg_seizure <myoclonic|tonic|clonic|tonicclonic> [player]")
		return
	end

	local target
	local name = string.lower(tostring(args[2] or ""))

	if name ~= "" then
		for _, candidate in ipairs(player.GetAll()) do
			if string.find(string.lower(candidate:Nick()), name, 1, true) then
				target = candidate
				break
			end
		end
	elseif IsValid(ply) then
		target = ply
	else
		target = player.GetAll()[1]
	end

	if not IsValid(target) or not target.organism then
		print("[hg_seizure] no valid target")
		return
	end

	local org = target.organism
	local developing = kind == "myoclonic" and IsConscious(org)
		and (HasHypoxicBrainDamage(org) or HasInjuryBrainDamage(org))

	StartSeizure(org, kind, { developing = developing })
end)
