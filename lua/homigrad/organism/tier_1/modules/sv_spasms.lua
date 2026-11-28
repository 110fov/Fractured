-- Seizures: myoclonic, tonic, clonic and tonic-clonic.
--
-- A seizure is ONE type, or the realistic two-type chain tonic -> clonic. There
-- is no three-phase seizure and no myoclonic prelude: a type never blends into
-- another except stiffening handing over to convulsing. Each event ends with a
-- limp postictal tail (recovery, not a seizure phase).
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
	head = { "ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Neck1" },
	spine = { "ValveBiped.Bip01_Spine", "ValveBiped.Bip01_Spine1", "ValveBiped.Bip01_Spine2" },
}

local TONIC_LINEAR_DAMP = 6
local TONIC_ANGULAR_DAMP = 18

-- Stylised: a full seizure runs 20-30 seconds regardless of type.
local SEIZURE_MIN, SEIZURE_MAX = 20, 30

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

local function SetTonic(rag, on)
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then
			if on then
				phys:SetDamping(TONIC_LINEAR_DAMP, TONIC_ANGULAR_DAMP)
			else
				phys:SetDamping(0, 0)
			end
		end
	end
end

-- Phase list for one seizure. Names: myoclonic, tonic, clonic, postictal.
local function Plan(kind)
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
		add("myoclonic", total)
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

local function StartSeizure(org, kind)
	if not org or org.seizure then return end
	if not TYPES[kind] then kind = "tonicclonic" end

	local phases = Plan(kind)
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
	}

	-- The victim cannot stand for the whole seizure, postictal tail included.
	local ply = IsValid(org.owner) and org.owner:IsPlayer() and org.owner
	if ply and hg.ForceDown then
		hg.ForceDown(ply, total + 0.5, "seizure")
	end
end

hg.StartSeizure = StartSeizure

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
			SetTonic(rag, false)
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
			SetTonic(rag, true)
			Jerk(rag, BONES.spine, 220)
		end

		-- Pure stiffening: no tremors, no jerks while the tonic phase runs.
		return
	elseif sz.tonicOn then
		sz.tonicOn = nil
		SetTonic(rag, false)
	end

	-- Postictal: limp and unresponsive. No jerks, just the forced ragdoll.
	if phase.name == "postictal" then return end
	if now < sz.nextJerk then return end

	if phase.name == "myoclonic" then
		Jerk(rag, (math.random(2) == 1) and BONES.arms or BONES.legs, 900)
		sz.nextJerk = now + math.Rand(0.8, 1.6)
		return
	end

	-- Clonic: frequency and amplitude decay towards the end of the phase.
	-- Kept deliberately gentle: 520 deg/s of angular kick threw whole limbs
	-- around like a rag doll being shaken. 170 still reads as convulsing.
	local span = math.max(sz.phaseEnd - sz.phaseStart, 0.1)
	local left = math.Clamp((sz.phaseEnd - now) / span, 0, 1)
	local strength = 170 * (0.35 + 0.65 * left)

	Jerk(rag, phase.focal or ((math.random(2) == 1) and BONES.arms or BONES.legs), strength)

	if not phase.focal and math.random() < 0.35 then
		Jerk(rag, BONES.head, strength * 0.6)
	end

	sz.nextJerk = now + math.Remap(left, 0, 1, 0.5, 0.18)
end

local function RollSeizure(org)
	local brain = org.brain or 0
	local kind

	if brain >= 0.9 then
		kind = "tonicclonic"
	else
		local r = math.random()
		if r < 0.35 then kind = "myoclonic"
		elseif r < 0.6 then kind = "clonic"
		elseif r < 0.78 then kind = "tonic"
		else kind = "tonicclonic" end
	end

	StartSeizure(org, kind)
end

hg.organism.module.spasms = {}
local module = hg.organism.module.spasms

module[1] = function(org)
	org.seizure = nil
	org.next_seizure = 0
end

module[2] = function(owner, org, timeValue)
	if org.alive == false then return end

	local rag = (owner.IsPlayer and owner:IsPlayer()) and owner.FakeRagdoll or owner
	if not IsValid(rag) or not rag:IsRagdoll() then return end

	if org.seizure then
		RunSeizure(org, rag, org.seizure)
		return
	end

	if (org.brain or 0) < 0.25 then return end
	if not (hg.HasHeadTrauma and hg.HasHeadTrauma(org)) then return end
	if CurTime() < (org.next_seizure or 0) then return end

	local brain = math.Clamp(org.brain or 0, 0, 1)
	org.next_seizure = CurTime() + math.Rand(6, 14) * (1.2 - brain)

	if math.random() < math.Clamp((brain - 0.2) * 1.5, 0, 1) then
		RollSeizure(org)
	end
end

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

	StartSeizure(target.organism, kind)
end)
