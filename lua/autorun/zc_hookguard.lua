-- ============================================================================
-- Hook guard (server + client)
--
-- When one hook errors, hook.Call stops right there: every hook after it AND
-- the gamemode's own function are skipped. One broken PlayerSpawn hook is
-- enough to skip ZCity's GM:PlayerSpawn, so players spawn at the map's default
-- spawn with no fists and no round setup. One broken OnPauseMenuShow hook makes
-- Esc open the stock GMod menu instead of ours.
--
-- This wraps every hook on the events below in its own protected call, so a
-- broken hook only loses itself. Each failure is printed once and written to
--   garrysmod/data/zc_hook_errors_sv.txt  (server)
--   garrysmod/data/zc_hook_errors_cl.txt  (client)
-- with the event, hook name and stack, so the real bug can be fixed.
-- (cl_zc_hudguard.lua already does this for the client's drawing hooks.)
-- ============================================================================

AddCSLuaFile()

local EVENTS
if SERVER then
	EVENTS = {
		"PlayerSpawn", "PlayerInitialSpawn", "PlayerLoadout", "PlayerSelectSpawn", "PlayerSetModel",
		"PlayerDeath", "DoPlayerDeath", "PostPlayerDeath", "PlayerDeathThink", "PlayerSilentDeath",
		"PlayerDisconnected", "PlayerSay", "PlayerCanPickupWeapon", "WeaponEquip",
		"Player Spawn", "Player Death", "Org Clear",
		"ZB_StartRound", "ZB_EndRound", "ZB_PreRoundStart", "ZB_RoundStart",
		"InitPostEntity", "PostCleanupMap", "Think",
	}
else
	EVENTS = {
		"OnPauseMenuShow", "OnShowZCityPause", "OnSpawnMenuOpen", "OnContextMenuOpen",
		"ScoreboardShow", "ScoreboardHide", "PlayerSpawn", "InitPostEntity", "PostCleanupMap",
	}
end

local LOG = SERVER and "zc_hook_errors_sv.txt" or "zc_hook_errors_cl.txt"
local TAG = SERVER and "[hookguard sv]" or "[hookguard cl]"
-- kept across Lua refreshes so a reload doesn't wrap the old wrappers a second time
ZC_HOOKGUARD_WRAPPERS = ZC_HOOKGUARD_WRAPPERS or setmetatable({}, {__mode = "k"})
local wrappers = ZC_HOOKGUARD_WRAPPERS
local reported = {}

local function Log(text)
	file.Append(LOG, os.date("%Y-%m-%d %H:%M:%S ") .. text .. "\n")
end

local function Report(event, id, err)
	local key = event .. "|" .. tostring(id) .. "|" .. tostring(err)
	if reported[key] then return end
	reported[key] = true

	local msg = string.format("%s %s hook '%s' failed (skipped it, the rest still run):\n%s\n", TAG, event, tostring(id), tostring(err))
	MsgC(Color(255, 90, 90), msg)
	Log(msg)
end

-- Events nobody may "answer": a value returned by one hook here would silently
-- skip every later hook and the gamemode (AdvancedBlood's InitPostEntity
-- returned true and stopped the database connect and map spawn points loading).
local NO_RETURN = { InitPostEntity = true, PostCleanupMap = true, Initialize = true, ZB_StartRound = true, ZB_EndRound = true }

local function Wrap(event, id, fn)
	local dropReturn = NO_RETURN[event]
	local wrapper = function(...)
		local res = {xpcall(fn, debug.traceback, ...)}
		if not res[1] then
			Report(event, id, res[2])
			return
		end
		if dropReturn then
			if res[2] ~= nil then Report(event, id, "returned " .. tostring(res[2]) .. " (ignored so later hooks still run)") end
			return
		end
		return unpack(res, 2, table.maxn(res))
	end
	wrappers[wrapper] = true
	return wrapper
end

local function Guard()
	local all = hook.GetTable()
	for _, event in ipairs(EVENTS) do
		local list = all[event]
		if list then
			for id, fn in pairs(list) do
				if isfunction(fn) and not wrappers[fn] then
					if isstring(id) or (not isnumber(id) and not isbool(id) and id.IsValid and id:IsValid()) then
						hook.Add(event, id, Wrap(event, id, fn))
					end
				end
			end
		end
	end
end

-- keep the previous session's log next to the new one (so a restart doesn't wipe it)
if not ZC_HOOKGUARD_STARTED then
	ZC_HOOKGUARD_STARTED = true
	if file.Exists(LOG, "DATA") then
		file.Write(string.gsub(LOG, "%.txt$", "_prev.txt"), file.Read(LOG, "DATA") or "")
	end
end

file.Write(LOG, os.date("%Y-%m-%d %H:%M:%S ") .. TAG .. " session started, gamemode folder: " .. tostring(engine.ActiveGamemode()) .. ", map: " .. tostring(game.GetMap()) .. "\n")

timer.Create("zc_hookguard", 1, 0, Guard)
-- Initialize runs after the gamemode and addons have loaded but before InitPostEntity,
-- so the map-load hooks are wrapped before they fire.
hook.Add("Initialize", "zc_hookguard_early", Guard)
hook.Add("InitPostEntity", "zc_hookguard_init", function()
	timer.Simple(0, Guard)
	timer.Simple(1, function()
		local gm = GAMEMODE or GM
		Log(TAG .. " running gamemode: " .. tostring(gm and gm.Name) .. " (" .. tostring(gm and gm.FolderName) .. ")")
	end)
end)
Guard()
