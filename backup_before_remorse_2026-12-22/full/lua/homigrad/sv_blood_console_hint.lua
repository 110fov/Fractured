-- Used to print "] hg_old_blood 0" / "] hg_new_blood 1" to every player's console
-- on each spawn. Removed: it spammed the console, and cl_force_blood.lua already
-- sets those blood convars on the client.
hook.Remove("PlayerSpawn", "HG_BloodConsoleHint")
