-- Loads right after sh_vaulting.lua. If that file had an error, this still runs and says so in
-- garrysmod/data/zc_vault_log.txt (and the console), so a broken vault file can't fail silently.
timer.Simple(3, function()
	local ok = hg and hg.Vault and hg.Vault.Loaded
	local line = os.date("%H:%M:%S") .. " [" .. (SERVER and "server" or "client") .. "] check: " ..
		(ok and "vault code loaded fine" or "VAULT CODE FAILED TO LOAD (error in movement/sh_vaulting.lua, see console)") .. "\n"
	file.Append("zc_vault_log.txt", line)
	if not ok then
		ErrorNoHalt("[zc vault] movement/sh_vaulting.lua failed to load\n")
	end
end)
