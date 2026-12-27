-- The gas mask, water, radio and TZP voices are made by a file that belongs to the game of whoever
-- hosts (gmsv_eightbit). The game does not take it from an addon and an addon may not put it there,
-- so somebody who hosts without it is told, once a session, which file goes where.
-- (sv_util.lua loads the file itself. Players who only join need nothing.)

local FILE = "gmsv_eightbit_" .. (system.IsLinux() and (jit.arch == "x64" and "linux64" or "linux") or (jit.arch == "x64" and "win64" or "win32")) .. ".dll"

function hg.VoiceModuleState()
	if not util.IsBinaryModuleInstalled("eightbit") then return "missing" end
	if not eightbit then return "broken" end
	if eightbit.Working == false then return "unknown" end
	if not eightbit.SetHears then return "old" end
	return "ok"
end

local RED, SAND, WHITE = "Color(255,104,84)", "Color(222,196,140)", "Color(236,232,224)"
local function Tell(ply)
	local st = hg.VoiceModuleState()
	if st == "ok" then return end
	local lines
	if st == "unknown" then
		lines = { { RED, "The funny voices are off: Garry's Mod had an update the voice file does not know yet." }, { WHITE, "Get the newest Fractured, and copy its voice file again." } }
	else
		lines = {
			{ RED, st == "missing" and "You are hosting without the voice file: gas mask, water, radio and TZP voices do nothing." or st == "old" and "Your voice file is an old one: gas mask, water, radio and TZP voices do nothing." or "The voice file could not be loaded: gas mask, water, radio and TZP voices do nothing." },
			{ WHITE, "1. Open the Fractured folder, then lua, then bin." },
			{ WHITE, "2. Copy  " .. FILE },
			{ WHITE, "3. Put it in  GarrysMod/garrysmod/lua/bin  (make the folder bin if it is not there)." },
			{ WHITE, "4. Close the game and start it again. Only you need it, not the people who join." },
		}
	end
	-- (one at a time: 254 letters is all that fits)
	for i, l in ipairs(lines) do ply:SendLua("chat.AddText(" .. (i == 1 and SAND .. ",\"[Fractured] \"," or "") .. l[1] .. "," .. string.format("%q", l[2]) .. ")") end
end
hg.VoiceModuleTell = Tell

local told = {}
hook.Add("PlayerInitialSpawn", "hg_voice_module_hint", function(ply)
	timer.Simple(14, function()
		if not IsValid(ply) or told[ply:SteamID()] or not (ply:IsListenServerHost() or ply:IsSuperAdmin()) then return end
		told[ply:SteamID()] = true
		Tell(ply)
	end)
end)