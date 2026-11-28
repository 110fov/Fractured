-- Force the old blood rendering style on every load.
--
-- hg_old_blood (old decals) and hg_new_blood (new particle blood) are client
-- convars created by the organism modules, which can load after this file.
-- Applying them on InitPostEntity and again shortly after makes sure the
-- player always ends up with old blood enabled and new blood disabled, even
-- if a saved/archive value says otherwise.

local function ForceOldBlood()
	RunConsoleCommand("hg_old_blood", "1")
	RunConsoleCommand("hg_new_blood", "0")
end

hook.Add("InitPostEntity", "HG_ForceOldBlood", ForceOldBlood)

timer.Simple(0.5, ForceOldBlood)
timer.Simple(2, ForceOldBlood)
timer.Simple(5, ForceOldBlood)
