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

-- ---------------------------------------------------------------------------
-- Round-start profiler. For a few seconds after a round starts (or after
-- zc_profile_now) every guarded hook, every timer.Simple callback created in
-- that window and every net message is timed. The slowest ones and the worst
-- frames are written to garrysmod/data/zc_roundstart_profile_sv.txt / _cl.txt.
-- Outside that window it costs one boolean check per hook call.
-- ---------------------------------------------------------------------------
ZC_PROF = ZC_PROF or { on = false }
local P = ZC_PROF
local PROF_LOG = SERVER and "zc_roundstart_profile_sv.txt" or "zc_roundstart_profile_cl.txt"
local PROF_LEN = 7

function P.Add(key, dt)
	local acc = P.acc
	if not acc then return end
	acc[key] = (acc[key] or 0) + dt
	P.calls[key] = (P.calls[key] or 0) + 1
	if dt > (P.peak[key] or 0) then P.peak[key] = dt end
end

local rawSimple
function P.Start(reason)
	local now = SysTime()
	if P.on then P.untilT = now + PROF_LEN return end
	P.on, P.untilT, P.reason, P.t0 = true, now + PROF_LEN, reason, now
	P.acc, P.calls, P.peak, P.frames, P.lastFrame = {}, {}, {}, {}, now

	-- timers made during the window (ZCity sets up a lot of a round in them)
	rawSimple = rawSimple or timer.Simple
	timer.Simple = function(delay, fn, ...)
		if not P.on or not isfunction(fn) then return rawSimple(delay, fn, ...) end
		local info = debug.getinfo(fn, "S")
		local key = "timer / " .. ((info and info.short_src or "?"):match("[^/\\]+$") or "?") .. ":" .. tostring(info and info.linedefined or 0)
		return rawSimple(delay, function(...)
			local s = SysTime()
			local ok, err = pcall(fn, ...)
			P.Add(key, SysTime() - s)
			if not ok then error(err, 0) end
		end, ...)
	end

	-- net messages
	P.netOrig = {}
	for name, fn in pairs(net.Receivers) do
		if isfunction(fn) then
			P.netOrig[name] = fn
			local key = "net / " .. name
			net.Receivers[name] = function(...)
				local s = SysTime()
				local ok, err = pcall(fn, ...)
				P.Add(key, SysTime() - s)
				if not ok then error(err, 0) end
			end
		end
	end
end

local function Fmt(v) return string.format("%7.2f ms", v * 1000) end

function P.Finish()
	P.on = false
	if rawSimple then timer.Simple = rawSimple end
	for name, fn in pairs(P.netOrig or {}) do net.Receivers[name] = fn end
	P.netOrig = nil

	local rows = {}
	for k, v in pairs(P.acc or {}) do rows[#rows + 1] = { k = k, v = v } end
	table.sort(rows, function(a, b) return a.v > b.v end)
	local out = { string.format("\n==== %s  %s, %ds window (%s) ====",
		os.date("%Y-%m-%d %H:%M:%S"), SERVER and "SERVER" or "CLIENT", PROF_LEN, tostring(P.reason)) }
	out[#out + 1] = "-- slowest frames/ticks (time since the previous one):"
	table.sort(P.frames, function(a, b) return a.d > b.d end)
	for i = 1, math.min(8, #P.frames) do
		out[#out + 1] = string.format("  %s at +%.2fs", Fmt(P.frames[i].d), P.frames[i].at)
	end
	out[#out + 1] = "-- hooks / timers / net messages by total time (total, worst single call, calls):"
	for i = 1, math.min(30, #rows) do
		local r = rows[i]
		out[#out + 1] = string.format("  %s  %s  x%-5d %s", Fmt(r.v), Fmt(P.peak[r.k] or 0), P.calls[r.k] or 0, r.k)
	end
	local text = table.concat(out, "\n") .. "\n"
	if (file.Size(PROF_LOG, "DATA") or 0) > 300000 then file.Write(PROF_LOG, "") end
	file.Append(PROF_LOG, text)
	P.acc, P.calls, P.peak, P.frames = nil, nil, nil, nil
end

-- frame/tick spikes and the end of the window
hook.Add("Think", "zc_profiler", function()
	if not P.on then return end
	local now = SysTime()
	local d = now - (P.lastFrame or now)
	P.lastFrame = now
	if d > 0.025 then P.frames[#P.frames + 1] = { d = d, at = now - P.t0 } end
	if now > P.untilT then P.Finish() end
end)

if SERVER then
	hook.Add("ZB_PreRoundStart", "zc_profiler", function() P.Start("round start") end)
	hook.Add("ZB_StartRound", "zc_profiler", function() P.Start("round start") end)
end
hook.Add("PreCleanupMap", "zc_profiler", function() P.Start("map cleanup / new round") end)
hook.Add("PostCleanupMap", "zc_profiler", function() P.Start("map cleanup / new round") end)
if CLIENT then
	-- the client sees a new round as a new round start time
	local lastStart
	timer.Create("zc_profiler_watch", 0.2, 0, function()
		local s = zb and zb.ROUND_START
		if s and s ~= lastStart then
			if lastStart ~= nil then P.Start("round start") end
			lastStart = s
		end
	end)
end
concommand.Add(SERVER and "zc_profile_now_sv" or "zc_profile_now", function(ply)
	if SERVER and IsValid(ply) and not ply:IsAdmin() then return end
	P.Start("manual")
end)

-- No table per call: {xpcall(...)} + unpack allocated garbage on every hook
-- call (every Think hook, every tick), which the garbage collector then had
-- to clear in pauses.
local function Wrap(event, id, fn)
	local dropReturn = NO_RETURN[event]
	local key = event .. " / " .. tostring(id)
	local function pass(ok, ...)
		if not ok then
			Report(event, id, (...))
			return
		end
		if dropReturn then
			if (...) ~= nil then Report(event, id, "returned " .. tostring((...)) .. " (ignored so later hooks still run)") end
			return
		end
		return ...
	end
	local function timed(s, ...)
		P.Add(key, SysTime() - s)
		return pass(...)
	end
	local wrapper = function(...)
		if P.on then return timed(SysTime(), xpcall(fn, debug.traceback, ...)) end
		return pass(xpcall(fn, debug.traceback, ...))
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
