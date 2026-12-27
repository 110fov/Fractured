-- ============================================================================
-- "Hide myself" (server): Dante can look as if they left the server.
--
-- Turning it on prints the normal "left the game" line to everyone else, takes
-- them out of the other players' lists (cl_undercover.lua) and holds them in
-- spectator. Their chat and voice reach nobody, ULX echoes only reach themself,
-- and ULX can't find them. It stays on across map changes and reconnects (no join
-- or leave line either) until it's turned off, which prints the join line.
--
-- What a Lua addon can NOT hide: the engine's own "status" console command and
-- the player list / count in the Steam server browser.
-- ============================================================================
if not SERVER then return end

hg = hg or {}
local UC = hg.Undercover or {}
hg.Undercover = UC

local DANTE = "76561199122973900" -- the only account that may hide (STEAM_0:0:581354086)

util.AddNetworkString("frac_uc_set")  -- c->s  0 = send me the state, 1 = hide me, 2 = show me
util.AddNetworkString("frac_uc_sync") -- s->c  who is hidden, + an optional leave / join line

-- SteamID64 -> name; kept in sv.db so a map change doesn't reveal them
local hidden = {}
if cookie.GetString("frac_undercover", "0") == "1" then
	hidden[DANTE] = cookie.GetString("frac_undercover_name", "")
end
local function Save()
	cookie.Set("frac_undercover", hidden[DANTE] and "1" or "0")
	cookie.Set("frac_undercover_name", hidden[DANTE] or "")
end

local function IsHidden(ply)
	if next(hidden) == nil then return false end
	if not IsValid(ply) or not ply:IsPlayer() then return false end
	local sid = ply:SteamID64()
	return sid ~= nil and hidden[sid] ~= nil
end
hg.IsHidden = IsHidden

-- ----------------------------------------------------------------------------
-- telling the clients
-- ----------------------------------------------------------------------------
local EV_NONE, EV_LEFT, EV_JOINED = 0, 1, 2

local function Sync(target, event, name)
	net.Start("frac_uc_sync")
		net.WriteUInt(event or EV_NONE, 2)
		net.WriteString(name or "")
		net.WriteUInt(table.Count(hidden), 4)
		for sid, n in pairs(hidden) do
			net.WriteString(sid)
			net.WriteString(n)
		end
	if target then net.Send(target) else net.Broadcast() end
end

-- ----------------------------------------------------------------------------
-- keeping them in spectator
-- ----------------------------------------------------------------------------
local function Hold(ply)
	if ply:Alive() then
		ply.zc_joinkill = true -- no body: same flag the gamemode uses for joining players
		ply:KillSilent()
		ply.zc_joinkill = nil
		ply:Spectate(OBS_MODE_ROAMING)
		ply.viewmode = 3
	end
	if ply:Team() ~= TEAM_SPECTATOR then ply:SetTeam(TEAM_SPECTATOR) end
	ply.afkTime, ply.afkTime2 = 0, 0 -- never moved or kicked (with a chat line) for being AFK
end

timer.Create("frac_undercover_hold", 0.5, 0, function()
	if next(hidden) == nil then return end
	for _, ply in player.Iterator() do
		if IsHidden(ply) and not ply.initialspawn then
			Hold(ply)
			local sid = ply:SteamID64()
			if hidden[sid] ~= ply:Nick() then -- renamed: the clients match the leave line by name
				hidden[sid] = ply:Nick()
				Save()
				Sync()
			end
		end
	end
end)

hook.Add("PlayerSpawn", "frac_undercover", function(ply)
	if not IsHidden(ply) then return end
	timer.Simple(0, function() if IsHidden(ply) then Hold(ply) end end)
end)

-- outside zcity the base gamemode respawns a dead player on click
-- (zcity: PLAYER:CanSpawn in gamemode/init.lua)
if engine.ActiveGamemode() ~= "zcity" then
	hook.Add("PlayerDeathThink", "frac_undercover", function(ply)
		if IsHidden(ply) then return false end
	end)
end

-- ----------------------------------------------------------------------------
-- on / off
-- ----------------------------------------------------------------------------
local function Set(ply, on)
	local sid = ply:SteamID64()
	if (hidden[sid] ~= nil) == on then Sync(ply) return end
	local name = ply:Nick()
	local others = RecipientFilter()
	others:AddAllPlayers()
	others:RemovePlayer(ply)

	-- both entries are written while hidden, so only Dante sees them (sv_adminlog.lua)
	local AL = hg.AdminLog
	if on then
		hidden[sid] = name
		Save()
		Sync(others, EV_LEFT, name)
		Sync(ply)
		if ply:Alive() then ply:Kill() end -- a player who really leaves alive drops a body too
		Hold(ply)
		if AL and AL.Add then AL.Add({actor = ply, action = "hid themself", category = "staff", source = "logs menu"}) end
	else
		if AL and AL.Add then AL.Add({actor = ply, action = "stopped hiding", category = "staff", source = "logs menu"}) end
		hidden[sid] = nil
		Save()
		ply:SetTeam(TEAM_UNASSIGNED) -- what a player who just joined has; the next round picks them up
		Sync(others, EV_JOINED, name)
		Sync(ply)
	end
end

local nextSet, nextAsk = {}, {}
net.Receive("frac_uc_set", function(len, ply)
	local op = net.ReadUInt(2)
	if op == 0 then
		-- every client asks once when it has loaded
		if nextAsk[ply] and CurTime() < nextAsk[ply] then return end
		nextAsk[ply] = CurTime() + 2
		Sync(ply)
		return
	end
	if ply:SteamID64() ~= DANTE then
		local AL = hg.AdminLog
		if AL and AL.NoteIntrusion then AL.NoteIntrusion(ply, "hide myself") end
		return
	end
	if nextSet[ply] and CurTime() < nextSet[ply] then return end
	nextSet[ply] = CurTime() + 2
	Set(ply, op == 1)
end)
hook.Add("PlayerInitialSpawn", "frac_undercover", function(ply) if next(hidden) ~= nil then Sync(ply) end end)
hook.Add("PlayerDisconnected", "frac_undercover", function(ply) nextSet[ply] = nil nextAsk[ply] = nil end)

-- ----------------------------------------------------------------------------
-- ULX / ULib and the gamemode's name lookups
-- ----------------------------------------------------------------------------
-- runs fn(...) while the server's player lists are filtered by keep(ply)
local LISTS = {"GetAll", "GetHumans", "Iterator"}
function UC.Filtered(keep, fn, ...)
	local saved = {}
	for _, k in ipairs(LISTS) do saved[k] = player[k] end
	local function Get(orig)
		local out = {}
		for _, p in ipairs(orig()) do if keep(p) then out[#out + 1] = p end end
		return out
	end
	player.GetAll = function() return Get(saved.GetAll) end
	player.GetHumans = function() return Get(saved.GetHumans) end
	player.Iterator = function() return ipairs(Get(saved.GetAll)) end

	local r = {pcall(fn, ...)}
	for _, k in ipairs(LISTS) do player[k] = saved[k] end
	if not r[1] then error(r[2], 0) end
	return unpack(r, 2, table.maxn(r))
end

function UC.Any() return next(hidden) ~= nil end

UC.wrappers = UC.wrappers or setmetatable({}, {__mode = "k"}) -- survives a Lua refresh, so nothing is wrapped twice
local function Wrap(tbl, key, make)
	local fn = istable(tbl) and tbl[key]
	if not isfunction(fn) or UC.wrappers[fn] then return end
	local w = make(fn)
	UC.wrappers[w] = true
	tbl[key] = w
end

-- caller: which argument is the player running it (they can still find themself)
local function HideFrom(caller)
	return function(fn)
		return function(...)
			if not UC.Any() then return fn(...) end
			local me = caller and select(caller, ...) or nil
			return UC.Filtered(function(p) return p == me or not hg.IsHidden(p) end, fn, ...)
		end
	end
end

local function WrapAll()
	Wrap(player, "GetListByName", HideFrom())
	if ULib then
		Wrap(ULib, "getUser", HideFrom(3))
		Wrap(ULib, "getUsers", HideFrom(3))
		local who = ULib.cmds and ULib.cmds.translatedCmds and ULib.cmds.translatedCmds["ulx who"]
		Wrap(who, "fn", HideFrom(1))
	end
	-- "Dante kicked X" echoes: while hidden only they see their own
	Wrap(istable(ulx) and ulx or nil, "fancyLogAdmin", function(fn)
		return function(caller, ...)
			if not (UC.Any() and IsEntity(caller) and hg.IsHidden(caller)) then return fn(caller, ...) end
			return UC.Filtered(function(p) return p == caller end, fn, caller, ...)
		end
	end)
end
timer.Simple(1, WrapAll)
hook.Add("InitPostEntity", "frac_undercover", function() WrapAll() timer.Simple(10, WrapAll) end)

-- "@text" to the admins or a private message would give them away
local TALK = {["ulx asay"] = true, ["ulx psay"] = true}
hook.Add("ULibCommandCalled", "frac_undercover", function(ply, cmd)
	if TALK[string.lower(tostring(cmd))] and IsHidden(ply) then
		ply:ChatPrint("You're hidden, so that message wasn't sent.")
		return false
	end
end)
