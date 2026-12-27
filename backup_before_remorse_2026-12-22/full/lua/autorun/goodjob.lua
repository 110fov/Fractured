-- goodjob.lua
-- Placeholder for the future cheater-punishment pipeline.
-- TurkishAirlinesTURBOSCANNER calls hg.GoodJob.Punish before its normal ban.
-- Return true once a custom punishment has handled the player; return false
-- to let the scanner fall back to its own ban.
if not SERVER then return end

hg = hg or {}
hg.GoodJob = hg.GoodJob or {}

function hg.GoodJob.Punish(ply, reason)
	-- Intentionally inert for now.
	return false
end
