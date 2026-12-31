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
ZC_HOOKGUARD_INFO = ZC_HOOKGUARD_INFO or setmetatable({}, {__mode = "k"}) -- wrapper fn -> "event / id"
local wrappers = ZC_HOOKGUARD_WRAPPERS
local guardInfo = ZC_HOOKGUARD_INFO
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

local cvRounds = CreateConVar("zc_profile_rounds", "0", FCVAR_ARCHIVE, "Write down what takes the time in the first seconds of every round (costs time itself)", 0, 1)
local rawSimple
-- by itself at the start of a round: only when somebody is looking for something
local function StartRound(reason)
	if cvRounds:GetBool() then P.Start(reason) end
end

function P.Start(reason)
	local now = SysTime()
	if P.on then P.untilT = now + PROF_LEN return end
	P.on, P.untilT, P.reason, P.t0, P.count = true, now + PROF_LEN, reason, now, 0
	P.acc, P.calls, P.peak, P.frames, P.lastFrame = {}, {}, {}, {}, now
	P.away, P.garbage, P.mem = 0, 0, collectgarbage("count")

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

-- ---------------------------------------------------------------------------
-- Lag test: the same window, plus the hooks that run per player (movement,
-- voice, health, drawing). They are only wrapped while the test runs, so they
-- cost nothing the rest of the time.
--   server: zc_lagtest_sv   (admin)      client: zc_lagtest
-- The result is printed in the console and added to the profile log.
-- ---------------------------------------------------------------------------
local DEEP = SERVER and {
	"Tick", "PlayerTick", "Player Think", "PlayerPostThink", "StartCommand", "SetupMove", "Move", "FinishMove",
	"VehicleMove", "HG_MovementCalc", "HG_MovementCalc_2", "Org Think", "Bones", "PlayerCanHearPlayersVoice",
	"SetupPlayerVisibility", "EntityEmitSound", "PlayerFootstep", "ShouldCollide", "CalcMainActivity",
	"UpdateAnimation", "EntityTakeDamage", "OnEntityCreated", "EntityRemoved",
} or {
	"Tick", "Player Think", "Player-Ragdoll think", "StartCommand", "SetupMove", "Move", "FinishMove", "Bones",
	"PreRender", "RenderScene", "PrePlayerDraw", "PostPlayerDraw", "PostDrawPlayerRagdoll", "PostDrawAppearance",
	"PreDrawOpaqueRenderables", "PostDrawOpaqueRenderables", "PreDrawTranslucentRenderables",
	"PostDrawTranslucentRenderables", "CalcMainActivity", "UpdateAnimation", "EntityEmitSound", "OnNetVarSet",
	"OnEntityCreated", "EntityRemoved",
}
-- drawing a player: timed as functions, they aren't hooks
local DEEP_FUNCS = SERVER and {} or {
	{ _G, "DrawPlayerRagdoll" }, { _G, "RenderArmors" }, { hg, "RenderWeapons" }, { hg, "GoreCalc" },
	{ hg, "MainTPIKFunction" }, { hg, "RenderBandages" }, { hg, "RenderTourniquets" },
}

local function TimedFn(key, fn)
	local function done(s, ...)
		P.Add(key, SysTime() - s)
		return ...
	end
	return function(...) return done(SysTime(), fn(...)) end
end


function P.DeepStart()
	if P.undo then return end
	P.undo = {}
	-- ULib keeps its own table (with priorities); swap the function in place there
	local ulib = hook.GetULibTable and hook.GetULibTable()
	for _, event in ipairs(DEEP) do
		if ulib then
			for _, list in pairs(ulib[event] or {}) do
				for id, entry in pairs(istable(list) and list or {}) do
					if istable(entry) and isfunction(entry.fn) and not wrappers[entry.fn] then
						local orig = entry.fn
						local timed = TimedFn(event .. " / " .. tostring(id), orig)
						entry.fn = timed
						P.undo[#P.undo + 1] = function() if entry.fn == timed then entry.fn = orig end end
					end
				end
			end
		else
			local list = {}
			for id, fn in pairs(hook.GetTable()[event] or {}) do list[id] = fn end
			for id, fn in pairs(list) do
				if isstring(id) and isfunction(fn) and not wrappers[fn] then
					local timed = TimedFn(event .. " / " .. id, fn)
					hook.Add(event, id, timed)
					P.undo[#P.undo + 1] = function()
						local now = hook.GetTable()[event]
						if now and now[id] == timed then hook.Add(event, id, fn) end
					end
				end
			end
		end
	end
	local funcs = {}
	for i, d in ipairs(DEEP_FUNCS) do funcs[i] = d end
	if CLIENT then
		-- (these come from files that load later than this one)
		for _, name in ipairs({ "DrawAppearance", "RenderAccessoriesCool" }) do funcs[#funcs + 1] = { _G, name } end
		for _, name in ipairs({ "WalkBody", "MoveBody", "MoveArms", "RunPostTPIK", "ApplyKickPose", "FallPose", "RenderProsthetics" }) do funcs[#funcs + 1] = { hg, name } end
		if hg and hg.ShadowTwin then
			funcs[#funcs + 1] = { hg.ShadowTwin, "Begin" }
			funcs[#funcs + 1] = { hg.ShadowTwin, "End" }
		end
	end
	for _, d in ipairs(funcs) do
		local tbl, name = d[1], d[2]
		local orig = tbl and tbl[name]
		if isfunction(orig) then
			local timed = TimedFn("function / " .. name, orig)
			tbl[name] = timed
			P.undo[#P.undo + 1] = function() if tbl[name] == timed then tbl[name] = orig end end
		end
	end
end

function P.DeepStop()
	for _, undo in ipairs(P.undo or {}) do undo() end
	P.undo = nil
end

local function Fmt(v) return string.format("%7.2f ms", v * 1000) end

function P.Finish()
	P.on = false
	local deep = P.undo ~= nil
	P.DeepStop()

	if rawSimple then timer.Simple = rawSimple end
	for name, fn in pairs(P.netOrig or {}) do net.Receivers[name] = fn end
	P.netOrig = nil

	local rows = {}
	for k, v in pairs(P.acc or {}) do rows[#rows + 1] = { k = k, v = v } end
	table.sort(rows, function(a, b) return a.v > b.v end)
	local out = { string.format("\n==== %s  %s, %ds window (%s) ====",
		os.date("%Y-%m-%d %H:%M:%S"), SERVER and "SERVER" or "CLIENT", PROF_LEN, tostring(P.reason)) }
	local span = math.max(SysTime() - P.t0, 0.001)
	out[#out + 1] = string.format("-- %d players, %d entities, %.1f %s a second (average %.2f ms)%s",
		player.GetCount(), ents.GetCount(), (P.count or 0) / span, SERVER and "ticks" or "frames",
		span / math.max(P.count or 1, 1) * 1000, SERVER and string.format(", a tick is allowed %.2f ms", engine.TickInterval() * 1000) or "")
	out[#out + 1] = string.format("-- %.1f MB of Lua garbage a second, %.0f MB in use", (P.garbage or 0) / 1024 / span, collectgarbage("count") / 1024)
	if CLIENT then
		-- (in the background the game slows itself down to 20 frames: that is no lag)
		out[#out + 1] = string.format("-- %d of %d frames with the game in the background; bodies on screen %d, ragdolls %d, flashlights %d",
			P.away or 0, P.count or 0, hg and hg.seenents and #hg.seenents or 0, #ents.FindByClass("prop_ragdoll"),
			hg and hg.Perf and hg.Perf.lights and table.Count(hg.Perf.lights) or 0)
		if P.draws and (P.count or 0) > 0 then
			out[#out + 1] = string.format("-- drawing took %.2f ms of a frame (world, people, effects and HUD), the rest %.2f ms",
				P.draws / P.count * 1000, (span - P.draws) / P.count * 1000)
		end
	end
	out[#out + 1] = "-- slowest frames/ticks (time since the previous one):"
	table.sort(P.frames, function(a, b) return a.d > b.d end)
	for i = 1, math.min(8, #P.frames) do
		out[#out + 1] = string.format("  %s at +%.2fs", Fmt(P.frames[i].d), P.frames[i].at)
	end
	out[#out + 1] = "-- hooks / timers / net messages by total time (total, worst single call, calls):"
	for i = 1, math.min(deep and 60 or 30, #rows) do
		local r = rows[i]
		out[#out + 1] = string.format("  %s  %s  x%-5d %s", Fmt(r.v), Fmt(P.peak[r.k] or 0), P.calls[r.k] or 0, r.k)
	end
	local text = table.concat(out, "\n") .. "\n"
	if (file.Size(PROF_LOG, "DATA") or 0) > 300000 then file.Write(PROF_LOG, "") end
	file.Append(PROF_LOG, text)
	if deep and not P.quiet then
		-- line by line: a console message has a length limit
		local to = P.tester
		for _, line in ipairs(out) do
			if SERVER and IsValid(to) then to:PrintMessage(HUD_PRINTCONSOLE, line) else print(line) end
		end
	end
	P.tester, P.quiet, P.draws = nil, nil, nil
	P.acc, P.calls, P.peak, P.frames = nil, nil, nil, nil
end

-- frame/tick spikes and the end of the window
hook.Add("Think", "zc_profiler", function()
	if not P.on then return end
	local now = SysTime()
	local d = now - (P.lastFrame or now)
	P.lastFrame = now
	P.count = (P.count or 0) + 1
	local mem = collectgarbage("count")
	if mem > (P.mem or mem) then P.garbage = (P.garbage or 0) + mem - P.mem end
	P.mem = mem
	if CLIENT and not system.HasFocus() then P.away = (P.away or 0) + 1 end
	if d > 0.025 then P.frames[#P.frames + 1] = { d = d, at = now - P.t0 } end
	if now > P.untilT then P.Finish() end
end)

if SERVER then
	hook.Add("ZB_PreRoundStart", "zc_profiler", function() StartRound("round start") end)
	hook.Add("ZB_StartRound", "zc_profiler", function() StartRound("round start") end)
end
hook.Add("PreCleanupMap", "zc_profiler", function() StartRound("map cleanup / new round") end)
hook.Add("PostCleanupMap", "zc_profiler", function() StartRound("map cleanup / new round") end)
if CLIENT then
	-- the client sees a new round as a new round start time
	local lastStart
	timer.Create("zc_profiler_watch", 0.2, 0, function()
		local s = zb and zb.ROUND_START
		if s and s ~= lastStart then
			if lastStart ~= nil then StartRound("round start") end
			lastStart = s
		end
	end)
end
concommand.Add(SERVER and "zc_profile_now_sv" or "zc_profile_now", function(ply)
	if SERVER and IsValid(ply) and not ply:IsAdmin() then return end
	P.Start("manual")
end)

concommand.Add(SERVER and "zc_lagtest_sv" or "zc_lagtest", function(ply)
	if SERVER and IsValid(ply) and not ply:IsAdmin() then return end
	local msg = "Lag test running for " .. PROF_LEN .. " seconds, keep playing..."
	if SERVER and IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, msg) else print(msg) end
	P.tester = ply
	P.Start("lag test")
	P.DeepStart()
end)

if CLIENT then
	-- how much of a frame is drawing
	local from
	hook.Add("PreRender", "zc_profiler", function() from = P.on and SysTime() or nil end)
	hook.Add("PostRender", "zc_profiler", function()
		if from and P.on then P.draws = (P.draws or 0) + SysTime() - from end
		from = nil
	end)

	-- When it lags for a while the lag test runs by itself, so there is something to go by
	-- afterwards. Only for superadmins, a few times a map, and never in the background.
	local cvWatch = CreateClientConVar("zc_lag_watch", "1", true, false, "Superadmins: write down what takes the time when the game lags", 0, 1)
	local slow, again, times, lastN, lastT = 0, 0, 0, 0, SysTime()
	timer.Create("zc_lag_watch", 1, 0, function()
		local n, now = FrameNumber(), SysTime()
		local fps = (n - lastN) / math.max(now - lastT, 0.001)
		lastN, lastT = n, now
		local lp = LocalPlayer()
		if P.on or times >= 5 or now < again or not cvWatch:GetBool() or not IsValid(lp) or not lp:IsSuperAdmin()
			or not lp:Alive() or not system.HasFocus() or gui.IsGameUIVisible() then slow = 0 return end
		slow = fps < 40 and slow + 1 or 0
		if slow < 5 then return end
		slow, again, times = 0, now + 180, times + 1
		P.Start("it lagged by itself")
		P.quiet = true
		P.DeepStart()
	end)
end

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
	guardInfo[wrapper] = key
	return wrapper
end

-- See cl_zc_hudguard.lua: don't wrap an outer wrapper around one of our own
-- wrappers again, or it ends up as a new layer every time its author re-adds
-- it on a timer.
local function WrapsGuarded(fn, key, depth)
	if not isfunction(fn) or not (debug and debug.getupvalue) then return false end
	depth = depth or 0
	if depth > 3 then return false end
	local i = 1
	while true do
		local name, val = debug.getupvalue(fn, i)
		if not name then break end
		if isfunction(val) then
			if wrappers[val] and guardInfo[val] == key then return true end
			if depth < 3 and not wrappers[val] and WrapsGuarded(val, key, depth + 1) then return true end
		end
		i = i + 1
	end
	return false
end

local function Guard()

	local all = hook.GetTable()
	for _, event in ipairs(EVENTS) do
		local list = all[event]
		if list then
			for id, fn in pairs(list) do
				if isfunction(fn) and not wrappers[fn] then
					if isstring(id) or (not isnumber(id) and not isbool(id) and id.IsValid and id:IsValid()) then
						local key = event .. " / " .. tostring(id)
						if not WrapsGuarded(fn, key) then
							hook.Add(event, id, Wrap(event, id, fn))
						end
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
