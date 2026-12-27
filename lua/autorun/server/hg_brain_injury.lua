-- Brain-caused effects gate.
--
-- Postures, stiffening and seizures may only come from head trauma: skull
-- damage or a recent hit to HITGROUP_HEAD. They must NOT come from blood loss or
-- oxygen starvation, even though both raise org.brain through hypoxia.

hg = hg or {}

-- How long a head hit counts as the cause. Skull damage persists much longer
-- (it regenerates over ~10 minutes), so this mainly covers hits that did not
-- crack the skull.
local TRAUMA_WINDOW = 120

-- Tier 1: enough new trauma to break the posture, but not the seizure/stiffening.
-- More advanced postures need more force to break.
local POSTURE_BREAK_BASE = 28
local POSTURE_BREAK_STEP = 8

-- Tier 2: enough trauma to break everything, including seizure and stiffening.
local FULL_BRAIN_BREAK_DAMAGE = 65

hg.FULL_BRAIN_BREAK_DAMAGE = FULL_BRAIN_BREAK_DAMAGE

local function OrgOf(victim)
	local ply = victim

	if IsValid(ply) and not ply:IsPlayer() and hg.RagdollOwner then
		ply = hg.RagdollOwner(ply) or ply
	end

	if IsValid(ply) and ply.organism then return ply.organism end
	if IsValid(victim) and victim.organism then return victim.organism end
end

local function RagOf(org, victim)
	local owner = org and org.owner
	if IsValid(owner) and IsValid(owner.FakeRagdoll) then return owner.FakeRagdoll end
	if IsValid(victim) and victim:IsRagdoll() then return victim end
	if IsValid(owner) and owner:IsRagdoll() then return owner end
end

local function HasActiveBrainEffect(org, rag)
	if org.seizureActive or org.hgPostureVariant or org.hgPostureRag then return true end
	if org.hgDecerebrateRigidity then return true end
	if rag and rag.hgDecerebrateRigidity then return true end
	if rag and rag.hgEuphoriaStiff then return true end
	if rag and hg.Euphoria and hg.Euphoria.Stiffened and hg.Euphoria.Stiffened[rag] then return true end
	return false
end

local function ClearBrainEffects(org, rag)
	if hg.StopSeizure then hg.StopSeizure(org) else org.seizure = 0 end
	if hg.ClearPosture then hg.ClearPosture(org) end

	org.hgDecerebrateRigidity = nil

	if IsValid(rag) then
		rag.hgDecerebrateRigidity = nil
		if hg.Euphoria and hg.Euphoria.Unstiffen then hg.Euphoria.Unstiffen(rag) end
		rag.hgStiffenSuppressedUntil = CurTime() + 3
	end

	-- The hit itself must not immediately re-stiffen the limp body.
	org.hgHeadHitAt = nil
	org.hgHeadHitDmg = nil
end

local function HeavyTraumaReset(org, victim)
	local rag = RagOf(org, victim)
	if not HasActiveBrainEffect(org, rag) then return end

	ClearBrainEffects(org, rag)

	local owner = org.owner
	if IsValid(owner) and owner:IsPlayer() then
		-- Drop any long seizure/posture down timer; the limp body only needs a
		-- short knockdown before it can be recovered.
		org.hgDownUntil = nil
		org.hgDownReason = nil
		if hg.ForceDown then hg.ForceDown(owner, 3, "heavy trauma") end
	end
end

hook.Add("HomigradDamage", "hg_brain_injury", function(victim, dmgInfo, hitgroup)
	if hitgroup ~= HITGROUP_HEAD then return end

	local org = OrgOf(victim)
	if not org then return end

	org.hgHeadTraumaUntil = CurTime() + TRAUMA_WINDOW

	-- Standalone stiffening reaction: a hard head hit stiffens the body even
	-- without brain damage or unconsciousness.
	org.hgHeadHitAt = CurTime()
	org.hgHeadHitDmg = dmgInfo and dmgInfo.GetDamage and dmgInfo:GetDamage() or 0

	local dmg = org.hgHeadHitDmg or 0

	if dmg >= FULL_BRAIN_BREAK_DAMAGE then
		-- Overwhelming hit: break posture, seizure and stiffening.
		HeavyTraumaReset(org, victim)
	elseif org.hgPostureVariant and dmg >= POSTURE_BREAK_BASE + math.max(org.hgPostureVariant - 1, 0) * POSTURE_BREAK_STEP then
		-- Heavy but not overwhelming: stop the posture, keep stiffening and
		-- any seizure running.
		if hg.ClearPosture then hg.ClearPosture(org, true) end
	end
end)

-- A severed head cannot posture, seize or stiffen. Cancel every brain-driven
-- effect immediately and leave the body limp.
hook.Add("hg_head_amputated", "hg_brain_injury_head_amputated", function(ent)
	local org = OrgOf(ent)
	if not org then return end

	local rag = RagOf(org, ent)
	org.hgHeadAmpCleared = true
	ClearBrainEffects(org, rag)

	org.hgDownUntil = nil
	org.hgDownReason = nil
end)

-- Covers decapitations that do not run the hg_head_amputated hook.
hook.Add("Org Think", "hg_brain_injury_head_amp_check", function(owner, org)
	if not org or not org.headamputated or org.hgHeadAmpCleared then return end
	org.hgHeadAmpCleared = true

	ClearBrainEffects(org, RagOf(org, owner))
	org.hgDownUntil = nil
	org.hgDownReason = nil
end)

hook.Add("Org Clear", "hg_brain_injury_clear", function(org)
	org.hgHeadTraumaUntil = nil
	org.hgHeadHitAt = nil
	org.hgHeadHitDmg = nil
	org.hgStiffenHandled = nil
	org.hgHeadAmpCleared = nil
end)

function hg.HasHeadTrauma(org)
	if not org then return false end

	if (org.hgHeadTraumaUntil or 0) > CurTime() then return true end

	return (org.skull or 0) > 0.01
end
