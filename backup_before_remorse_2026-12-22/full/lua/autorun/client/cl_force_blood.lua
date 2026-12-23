-- Force the new blood system on every load.
--
-- hg_old_blood (old decals) and hg_new_blood (new particle blood) are client
-- convars created by the organism modules, which can load after this file.
-- Create them here if needed so setting them never prints "Unknown command",
-- then apply them on InitPostEntity and again shortly after. The player always
-- ends up with new blood enabled and old blood disabled, even if a
-- saved/archive value says otherwise.

local hg_new_blood = ConVarExists("hg_new_blood") and GetConVar("hg_new_blood")
	or CreateClientConVar("hg_new_blood", 1, false, false, "new blood decals", 0, 1)
local hg_old_blood = ConVarExists("hg_old_blood") and GetConVar("hg_old_blood")
	or CreateClientConVar("hg_old_blood", 0, true, false, "old blood decals", 0, 1)

local function ForceNewBlood()
	hg_new_blood:SetBool(true)
	hg_old_blood:SetBool(false)
end

hook.Add("InitPostEntity", "HG_ForceNewBlood", ForceNewBlood)

timer.Simple(0.5, ForceNewBlood)
timer.Simple(2, ForceNewBlood)
timer.Simple(5, ForceNewBlood)
