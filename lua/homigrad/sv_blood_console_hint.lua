-- Prints the recommended blood settings to the player's console on spawn.
-- hg_old_blood and hg_new_blood are client convars, so this is only a hint;
-- the player still runs the commands themselves.

local BLOOD_HINT = {
	"] hg_old_blood 1",
	"] hg_new_blood 0",
}

hook.Add("PlayerSpawn", "HG_BloodConsoleHint", function(ply)
	for _, line in ipairs(BLOOD_HINT) do
		ply:PrintMessage(HUD_PRINTCONSOLE, line)
	end
end)
