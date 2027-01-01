-- Forced-down helper for seizure / posture / stiffening.
-- Keeps the victim in a ragdoll and blocks getup until the effect ends. The
-- organism's existing "Should Fake Up" hook already blocks while otrub; this
-- covers conscious victims too.

hg = hg or {}

function hg.IsForcedDown(ply)
	local org = IsValid(ply) and ply.organism
	return org ~= nil and (org.hgDownUntil or 0) > CurTime()
end

function hg.ForceDown(ply, duration, reason)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end

	local org = ply.organism
	if not org then return false end
	if hg.StaysUp and hg.StaysUp(ply) then return false end

	if duration and duration > 0 then
		org.hgDownUntil = math.max(org.hgDownUntil or 0, CurTime() + duration)
	end

	org.hgDownReason = reason

	if not IsValid(ply.FakeRagdoll) and hg.Fake then
		pcall(hg.Fake, ply)
	end

	return IsValid(ply.FakeRagdoll)
end

hook.Add("Should Fake Up", "hg_forced_down", function(ply)
	if not hg.IsForcedDown(ply) then return end
	return false
end)

hook.Add("Org Clear", "hg_forced_down_clear", function(org)
	org.hgDownUntil = nil
	org.hgDownReason = nil
end)
