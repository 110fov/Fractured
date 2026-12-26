-- How far a "Homicide Fractured" round has come apart: 0 = as good as new, 1 = nothing holds.
-- It begins 40 seconds in and only ever goes up. Everything that gets worse over the round
-- asks here: the cracks and errors on the screen (homigrad/cl_frac_decay.lua), the people who
-- are not there (homigrad/cl_frac_ghosts.lua), sh_weirdevents.lua and sh_frac_chaos.lua.
--
-- hg_frac_decay_time   seconds until it is complete
-- hg_frac_decay 0-1    puts it there now, in any mode (admin); hg_frac_decay without a number: off
hg = hg or {}

local cvTime = CreateConVar("hg_frac_decay_time", "270", { FCVAR_ARCHIVE, FCVAR_REPLICATED }, "Seconds until a Fractured round has come apart completely", 30, 1800)
local START = 40

function hg.FracDecay()
	local set = GetGlobalFloat("FracDecaySet", -1)
	if set >= 0 then return math.min(set, 1) end
	local begin = GetGlobalFloat("FracBegin", 0)
	if begin <= 0 then return 0 end
	return math.Clamp((CurTime() - begin - START) / math.max(cvTime:GetFloat(), 1), 0, 1)
end

if CLIENT then return end

local function Begin()
	if not CurrentRound or not zb or zb.ROUND_STATE ~= 1 then return 0 end
	local ok, mode, kind = pcall(CurrentRound)
	if not ok or not (kind == "fractured" or istable(mode) and mode.name == "fractured") then return 0 end
	return tonumber(zb.ROUND_BEGIN) or CurTime()
end
timer.Create("FracDecay", 1, 0, function()
	local b = Begin()
	if GetGlobalFloat("FracBegin", 0) ~= b then SetGlobalFloat("FracBegin", b) end
end)

concommand.Add("hg_frac_decay", function(ply, _, args)
	if IsValid(ply) and not (ply:IsAdmin() or game.SinglePlayer()) then return end
	SetGlobalFloat("FracDecaySet", tonumber(args[1]) and math.Clamp(tonumber(args[1]), 0, 1) or -1)
end)