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

local function OrgOf(victim)
	local ply = victim

	if IsValid(ply) and not ply:IsPlayer() and hg.RagdollOwner then
		ply = hg.RagdollOwner(ply) or ply
	end

	if IsValid(ply) and ply.organism then return ply.organism end
	if IsValid(victim) and victim.organism then return victim.organism end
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
end)

hook.Add("Org Clear", "hg_brain_injury_clear", function(org)
	org.hgHeadTraumaUntil = nil
	org.hgHeadHitAt = nil
	org.hgHeadHitDmg = nil
	org.hgStiffenHandled = nil
end)

function hg.HasHeadTrauma(org)
	if not org then return false end

	if (org.hgHeadTraumaUntil or 0) > CurTime() then return true end

	return (org.skull or 0) > 0.01
end
