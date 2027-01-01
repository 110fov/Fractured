-- ============================================================================
-- Admin abuse log (server). Owner-only.
--
-- Records every admin interaction the server can see, from authoritative
-- server-side hooks only:
--   * ULib / ULX: every ULX command (ULibPostTranslatedCommand), kicks, bans,
--     ban edits, unbans, rank / group changes, ulx psay + asay (PM history)
--   * the F6 abuse panel (sv_zc_abusepanel.lua), the tab-menu admin options
--     (admin_player_menu), the XP / stats editor and stat commands (xp/sv_xp.lua)
--   * zcity chat commands (COMMANDS / COMMAND_Input), admin console commands,
--     admin net messages and the admin context-menu properties, wrapped here
--   * native noclip and sandbox spawning by staff, map start / shutdown
--
-- Storage: SQLite (sv.db) tables frac_adminlog and frac_adminlog_pm, so logs
-- survive map changes and restarts, plus a plain text copy per day in
-- data/frac_adminlog/ as a backup.
--
-- Only the accounts below can read the logs. Every net message is checked against
-- them on the server; nobody else is ever sent any log data.
-- ============================================================================
if not SERVER then return end

hg = hg or {}
local AL = hg.AdminLog or {}
hg.AdminLog = AL

-- The owner's account: steamcommunity.com/id/DantesDante1
-- (resolved through the profile's ?xml=1 page, <steamID64>, on 2026-12-20).
local OWNER_SID64 = "76561199122973900"

-- Who may read the logs (all checked here, on the server):
--   * the hardcoded owner account above
--   * the accounts in LOG_ACCESS, whatever their rank is
--   * anyone in the ULX usergroup "owner" (exactly that name)
--   * the listen-server host (whoever hosts the game from their own client)
local OWNER_GROUP = "owner"
local LOG_ACCESS = {
	["76561198721105855"] = true, -- Chekone, lead admin (STEAM_0:1:380420063)
}

local function IsOwner(ply)
	if not IsValid(ply) or not ply:IsPlayer() or ply:IsBot() then return false end
	local sid = ply:SteamID64()
	if sid == OWNER_SID64 or LOG_ACCESS[sid or ""] then return true end
	if ply:IsListenServerHost() then return true end
	return ply:GetUserGroup() == OWNER_GROUP
end
AL.IsOwner = IsOwner

util.AddNetworkString("frac_alog_owner")  -- s->c  (owner only) you may open the logs
util.AddNetworkString("frac_alog_req")    -- c->s  page request
util.AddNetworkString("frac_alog_page")   -- s->c  (owner only) one page of rows
util.AddNetworkString("frac_alog_revert") -- c->s  revert a stat edit
util.AddNetworkString("frac_alog_result") -- s->c  (owner only) revert result
util.AddNetworkString("frac_alog_ping")   -- s->c  (owner only) new entries exist
util.AddNetworkString("frac_alog_err")    -- s->c  (owner only) a page couldn't be built: why

local T_LOG, T_PM = "frac_adminlog", "frac_adminlog_pm"
local PAGE_SIZE = 30

-- ----------------------------------------------------------------------------
-- text helpers
-- ----------------------------------------------------------------------------

-- cut to max bytes without leaving half a UTF-8 character at the end
local function Trunc(s, max)
	s = tostring(s or "")
	if #s <= max then return s end
	local cut = string.sub(s, 1, max)
	local i = #cut
	while i > 0 do
		local b = string.byte(cut, i)
		if b < 0x80 then break end
		if b >= 0xC0 then
			local need = b >= 0xF0 and 4 or b >= 0xE0 and 3 or 2
			if #cut - i + 1 < need then cut = string.sub(cut, 1, i - 1) end
			break
		end
		i = i - 1
	end
	return cut
end

-- no NUL / control characters in stored text (newlines become spaces)
local function Clean(s, max)
	s = tostring(s or "")
	s = string.gsub(s, "%z", "")
	s = string.gsub(s, "[%c]", " ")
	return Trunc(string.Trim(s), max or 1000)
end

local function Q(s) return sql.SQLStr(tostring(s or "")) end
AL.Clean, AL.Q = Clean, Q

local function LikeArg(s)
	s = string.gsub(s, "[\\%%_]", "\\%0")
	return Q("%" .. s .. "%")
end

-- ----------------------------------------------------------------------------
-- database
-- ----------------------------------------------------------------------------
local dbOK = true

local function Exec(query)
	local r = sql.Query(query)
	if r == false then
		ErrorNoHalt("[adminlog] SQL error: " .. tostring(sql.LastError()) .. "\n  in: " .. string.sub(query, 1, 300) .. "\n")
	end
	return r
end

local function InitDB()
	Exec("CREATE TABLE IF NOT EXISTS " .. T_LOG .. [[ (
		id INTEGER PRIMARY KEY AUTOINCREMENT,
		time INTEGER NOT NULL,
		map TEXT NOT NULL DEFAULT '',
		category TEXT NOT NULL DEFAULT 'other',
		source TEXT NOT NULL DEFAULT '',
		actor_sid TEXT NOT NULL DEFAULT '',
		actor_name TEXT NOT NULL DEFAULT '',
		target_sid TEXT NOT NULL DEFAULT '',
		target_name TEXT NOT NULL DEFAULT '',
		action TEXT NOT NULL DEFAULT '',
		reason TEXT NOT NULL DEFAULT '',
		details TEXT NOT NULL DEFAULT '',
		data TEXT NOT NULL DEFAULT '',
		reverted_by TEXT NOT NULL DEFAULT '',
		reverted_time INTEGER NOT NULL DEFAULT 0
	);]])
	Exec("CREATE INDEX IF NOT EXISTS frac_adminlog_time ON " .. T_LOG .. " (time);")
	Exec("CREATE INDEX IF NOT EXISTS frac_adminlog_cat ON " .. T_LOG .. " (category);")
	Exec("CREATE INDEX IF NOT EXISTS frac_adminlog_actor ON " .. T_LOG .. " (actor_sid);")
	Exec("CREATE INDEX IF NOT EXISTS frac_adminlog_target ON " .. T_LOG .. " (target_sid);")

	Exec("CREATE TABLE IF NOT EXISTS " .. T_PM .. [[ (
		id INTEGER PRIMARY KEY AUTOINCREMENT,
		time INTEGER NOT NULL,
		map TEXT NOT NULL DEFAULT '',
		kind TEXT NOT NULL DEFAULT 'psay',
		from_sid TEXT NOT NULL DEFAULT '',
		from_name TEXT NOT NULL DEFAULT '',
		to_sid TEXT NOT NULL DEFAULT '',
		to_name TEXT NOT NULL DEFAULT '',
		message TEXT NOT NULL DEFAULT '',
		note TEXT NOT NULL DEFAULT ''
	);]])
	Exec("CREATE INDEX IF NOT EXISTS frac_adminlog_pm_time ON " .. T_PM .. " (time);")
	Exec("CREATE INDEX IF NOT EXISTS frac_adminlog_pm_from ON " .. T_PM .. " (from_sid);")
	Exec("CREATE INDEX IF NOT EXISTS frac_adminlog_pm_to ON " .. T_PM .. " (to_sid);")

	dbOK = sql.TableExists(T_LOG) and sql.TableExists(T_PM)
	if not dbOK then
		for i = 1, 3 do
			MsgC(Color(255, 60, 60), "[adminlog] could not create the SQLite log tables - logging to data/frac_adminlog/ only\n")
		end
	end
end
InitDB()

-- text backup, one file per day: garrysmod/data/frac_adminlog/YYYY-MM-DD.txt
file.CreateDir("frac_adminlog")
local function Backup(line)
	file.Append("frac_adminlog/" .. os.date("%Y-%m-%d") .. ".txt", os.date("[%H:%M:%S] ") .. line .. "\n")
end

-- ----------------------------------------------------------------------------
-- who did it
-- ----------------------------------------------------------------------------

-- stack of "an admin is running this right now" contexts, so hooks fired from
-- inside an admin action (a kick, a rank change) know who caused them
local ctxStack = {}
local ulxCtx -- {ply, cmd, tick}: set by ULibCommandCalled, valid for that tick

local function PushCtx(ply, src) ctxStack[#ctxStack + 1] = {ply = ply, src = src} end
local function PopCtx() ctxStack[#ctxStack] = nil end

local function CurActor()
	local top = ctxStack[#ctxStack]
	if top and IsValid(top.ply) then return top.ply end
	if ulxCtx and ulxCtx.tick == engine.TickCount() and IsValid(ulxCtx.ply) then return ulxCtx.ply end
end
AL.CurActor = CurActor

-- (sid, name) for a player, the server console, or a {sid=, name=} table
local function Who(x)
	if istable(x) and not IsEntity(x) then
		return Clean(x.sid, 32), Clean(x.name, 64)
	end
	if IsValid(x) and x:IsPlayer() then
		if x:IsBot() then return "BOT", Clean(x:Nick(), 64) end
		return x:SteamID64() or "", Clean(x:Nick(), 64)
	end
	return "CONSOLE", "Console"
end

local function IsStaff(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return false end
	if ply:IsAdmin() or ply:IsSuperAdmin() then return true end
	if ply.ZCTools_GetAccess then
		local ok, res = pcall(ply.ZCTools_GetAccess, ply)
		if ok and res then return true end
	end
	return false
end
AL.IsStaff = IsStaff

-- ----------------------------------------------------------------------------
-- categories
-- ----------------------------------------------------------------------------
local CAT_EXACT = {
	-- rank
	adduser = "rank", adduserid = "rank", removeuser = "rank", removeuserid = "rank",
	addgroup = "rank", removegroup = "rank", renamegroup = "rank", groupallow = "rank",
	groupdeny = "rank", userallow = "rank", userallowid = "rank", userdeny = "rank",
	userdenyid = "rank", setgroupcantarget = "rank", resettodefaults = "rank",
	-- bans / kicks
	ban = "ban", banid = "ban", unban = "ban", voteban = "ban",
	kick = "kick", votekick = "kick",
	-- chat
	mute = "chat", unmute = "chat", gag = "chat", ungag = "chat", unmuteall = "chat",
	tsay = "chat", csay = "chat", announce = "chat", notify = "chat", psay = "chat", asay = "chat",
	-- teleport
	bring = "teleport", ["goto"] = "teleport", teleport = "teleport", tp = "teleport",
	send = "teleport", ["return"] = "teleport", tpaim = "teleport", swap = "teleport",
	bringall = "teleport", jail = "teleport", unjail = "teleport", jailtp = "teleport",
	sendtospawn = "teleport", spectate = "teleport",
	-- cheats
	god = "cheat", ungod = "cheat", noclip = "cheat", cloak = "cheat", uncloak = "cheat",
	invisible = "cheat", infammo = "cheat", nofall = "cheat", speed = "cheat", gravity = "cheat",
	jump = "cheat", scale = "cheat", shrink = "cheat", grow = "cheat", hp = "cheat", armor = "cheat",
	zc_god = "cheat", zc_cloak = "cheat", setscale = "cheat", setsize = "cheat", size = "cheat",
	modelscale = "cheat", setmodelscale = "cheat", setmodel = "cheat", model = "cheat",
	playermodel = "cheat", setplayermodel = "cheat", reset = "cheat", heal = "player",
	-- esp
	zb_adminmode = "esp", zb_admesp = "esp", zb_allesp = "esp",
	-- items
	give = "items", ent = "items", ammo = "items", strip = "items", stripall = "items",
	givegun = "items", fullstrip = "items",
	-- roles
	traitor = "roles", assistant = "roles", occupation = "roles", threat = "roles",
	ic_setcommander = "roles",
	-- server / round
	map = "server", endround = "server", nextround = "server", playnow = "server",
	respawnall = "server", healall = "server", cleanup = "server", decals = "server",
	freezeall = "punish", unfreezeall = "punish", killall = "punish", restartmap = "server",
	timescale = "server", rerollqueue = "server", setmode = "server", setforcemode = "server",
	forcertv = "server", bigmap = "server", vote = "server", stopvote = "server", veto = "server",
	votemap2 = "server", nextcsround = "server", clearmaps = "server", pointnew = "server",
	pointset = "server", pointremove = "server",
	-- rcon (highest risk)
	luarun = "rcon", rcon = "rcon", exec = "rcon", cexec = "rcon", playsound = "server",
	-- player
	respawn = "player", wakeup = "player", fixbody = "player", extinguish = "player",
	unburn = "player", unigniteall = "player",
}
local CAT_WORDS = {
	{"karma", "stats"}, {"xp", "stats"},
	{"kill", "punish"}, {"slay", "punish"}, {"explode", "punish"}, {"rocket", "punish"},
	{"maul", "punish"}, {"whip", "punish"}, {"slap", "punish"}, {"ignite", "punish"},
	{"punish", "punish"}, {"breakneck", "punish"}, {"sniper", "punish"}, {"spine", "punish"},
	{"break", "punish"}, {"amputate", "punish"}, {"dislocate", "punish"}, {"concuss", "punish"},
	{"lobotom", "punish"}, {"knock", "punish"}, {"pain", "punish"}, {"drain", "punish"},
	{"drunk", "punish"}, {"shock", "punish"}, {"blind", "punish"}, {"ragdoll", "punish"},
	{"fake", "punish"}, {"vomit", "punish"}, {"stamina", "punish"}, {"oxygen", "punish"},
	{"strange_", "punish"}, {"launch", "punish"}, {"freeze", "punish"}, {"gimp", "punish"},
	{"esp", "esp"}, {"event", "server"}, {"defense", "server"}, {"wave", "server"},
	{"round", "server"}, {"mode", "server"}, {"queue", "server"}, {"commander", "roles"},
	{"respawn", "player"}, {"spawn", "items"},
}

function AL.CategoryFor(key)
	key = string.lower(tostring(key or ""))
	key = string.gsub(key, "^ulx ", "")
	key = string.gsub(key, "^[!/]", "")
	if CAT_EXACT[key] then return CAT_EXACT[key] end
	for _, pair in ipairs(CAT_WORDS) do
		if string.find(key, pair[1], 1, true) then return pair[2] end
	end
	return "other"
end

-- ----------------------------------------------------------------------------
-- writing entries
-- ----------------------------------------------------------------------------
-- what Dante does while hidden (sv_undercover.lua) is still recorded, but only Dante
-- can see those entries: other owners would learn from them that Dante is online
local HIDDEN_TAG = "undercover"
local function Shadow(actor) return hg.IsHidden ~= nil and IsEntity(actor) and hg.IsHidden(actor) end

local pingPending = false
local ownerWatching = 0 -- CurTime until which the owner's menu is treated as open

local function PingOwner()
	if pingPending or CurTime() > ownerWatching then return end
	pingPending = true
	timer.Simple(1, function()
		pingPending = false
		for _, p in player.Iterator() do
			if IsOwner(p) then
				net.Start("frac_alog_ping")
				net.Send(p)
			end
		end
	end)
end

--[[ AL.Add{
	actor = Player | nil (console) | {sid=, name=},
	target = Player | {sid=, name=} | nil, (or target_sid / target_name)
	action = "what happened", category = "...", key = "action key for the category",
	source = "where it came from", reason = "...", details = "...", data = table,
} ]]
function AL.Add(e)
	if not istable(e) then return end

	local aSid, aName = Who(e.actor)
	local tSid, tName = "", ""
	if e.target ~= nil and (not IsEntity(e.target) or IsValid(e.target)) then
		tSid, tName = Who(e.target)
	end
	if e.target_sid then tSid = Clean(e.target_sid, 32) end
	if e.target_name then tName = Clean(e.target_name, 64) end

	local category = Clean(e.category or AL.CategoryFor(e.key or e.action), 16)
	local action = Clean(e.action, 300)
	local reason = Clean(e.reason, 300)
	local details = Clean(e.details, 1500)
	local source = Clean((Shadow(e.actor) and (HIDDEN_TAG .. " / ") or "") .. tostring(e.source or ""), 48)
	local data = istable(e.data) and (util.TableToJSON(e.data) or "") or ""
	local now = os.time()
	local map = game.GetMap()

	Backup(string.format("[%s] %s (%s) %s%s%s%s", category, aName, aSid, action,
		tName ~= "" and (" -> " .. tName .. (tSid ~= "" and (" (" .. tSid .. ")") or "")) or "",
		reason ~= "" and (" | reason: " .. reason) or "",
		details ~= "" and (" | " .. details) or ""))

	if not dbOK then return end

	Exec(string.format("INSERT INTO %s (time, map, category, source, actor_sid, actor_name, target_sid, target_name, action, reason, details, data) VALUES (%d, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s);",
		T_LOG, now, Q(map), Q(category), Q(source), Q(aSid), Q(aName), Q(tSid), Q(tName), Q(action), Q(reason), Q(details), Q(data)))

	PingOwner()
	local row = sql.QueryRow("SELECT last_insert_rowid() AS id;")
	return row and tonumber(row.id)
end

-- private / admin-chat messages for the PM history tab
function AL.AddPM(kind, from, to, message, note)
	local fSid, fName = Who(from)
	local tSid, tName = "", ""
	if to ~= nil then tSid, tName = Who(to) end
	if kind == "asay" then tSid, tName = "ADMINS", "(admins)" end
	message = Clean(message, 1000)
	note = Clean(note, 200)
	if Shadow(from) then note = HIDDEN_TAG .. (note ~= "" and (", " .. note) or "") end

	Backup(string.format("[pm:%s] %s (%s) -> %s: %s%s", kind, fName, fSid, tName, message, note ~= "" and (" [" .. note .. "]") or ""))
	if not dbOK then return end

	Exec(string.format("INSERT INTO %s (time, map, kind, from_sid, from_name, to_sid, to_name, message, note) VALUES (%d, %s, %s, %s, %s, %s, %s, %s, %s);",
		T_PM, os.time(), Q(game.GetMap()), Q(Clean(kind, 16)), Q(fSid), Q(fName), Q(tSid), Q(tName), Q(message), Q(note)))
	PingOwner()
end

-- ----------------------------------------------------------------------------
-- stat edits (logged old -> new, revertable)
-- ----------------------------------------------------------------------------
local STAT_LABEL = {
	xp = "XP", kills = "kills", deaths = "deaths", beststreak = "best streak",
	fracture = "Fracture$", rewardedlevel = "rewarded level", headshots = "headshots",
	discoveries = "discoveries", karma = "karma", weapons = "weapon kill counts",
}
local STAT_ORDER = {"xp", "fracture", "kills", "deaths", "beststreak", "headshots", "discoveries", "rewardedlevel", "karma", "weapons"}

local function TargetSid(target)
	if IsValid(target) and target:IsPlayer() then
		if target:IsBot() then return "" end
		return target:SteamID64() or ""
	end
	return isstring(target) and target or ""
end

local function OnlineBySid(sid)
	if not isstring(sid) or sid == "" then return end
	local p = player.GetBySteamID64(sid)
	if IsValid(p) then return p end
end

local function StoredName(sid)
	local p = OnlineBySid(sid)
	if p then return p:Nick() end
	if sql.TableExists("hg_xp") and isstring(sid) and sid:find("^%d+$") then
		local row = sql.QueryRow("SELECT name FROM hg_xp WHERE steamid = " .. Q(sid) .. ";")
		if row and isstring(row.name) and row.name ~= "" and row.name ~= "NULL" then return row.name end
	end
	return sid
end
AL.StoredName = StoredName

-- current editable stats of a player (online or offline) + karma when online
function AL.StatSnapshot(target)
	local snap = {}
	local ply = IsValid(target) and target:IsPlayer() and target or OnlineBySid(TargetSid(target))
	if XP and XP.AdminSnapshot then
		local s = XP.AdminSnapshot(IsValid(ply) and ply or TargetSid(target))
		if istable(s) then snap = table.Copy(s) end
	end
	if IsValid(ply) then
		snap.karma = math.Round(tonumber(ply.Karma) or 100, 2)
	end
	return snap
end

local function FmtStat(field, v)
	if v == nil then return "?" end
	if field == "weapons" then
		local list = isstring(v) and util.JSONToTable(v)
		if istable(list) then
			if #list == 0 then return "(none)" end
			return #list .. " weapons"
		end
		return "?"
	end
	return tostring(v)
end

-- before / after: tables from AL.StatSnapshot (or partial ones with the same keys)
function AL.StatEdit(actor, target, before, after, source, label, note)
	if not istable(before) or not istable(after) then return end

	local sid = TargetSid(target)
	local name = IsValid(target) and target:IsPlayer() and target:Nick() or StoredName(sid)

	local old, new, parts = {}, {}, {}
	for _, f in ipairs(STAT_ORDER) do
		local a, b = before[f], after[f]
		if a ~= nil and b ~= nil and tostring(a) ~= tostring(b) then
			old[f], new[f] = a, b
			parts[#parts + 1] = (STAT_LABEL[f] or f) .. ": " .. FmtStat(f, a) .. " -> " .. FmtStat(f, b)
		end
	end
	if note and note ~= "" then parts[#parts + 1] = note end
	if #parts == 0 then return end

	return AL.Add({
		actor = actor,
		target_sid = sid ~= "" and sid or (IsValid(target) and target:IsPlayer() and "BOT" or ""),
		target_name = name,
		action = label or "edited stats",
		category = "stats",
		source = source or "",
		details = table.concat(parts, ", "),
		data = (sid ~= "" and next(old)) and {sid = sid, old = old, new = new} or nil,
	})
end

-- karma lives on the player (and the MySQL zb_guilt table)
local function RestoreKarma(sid, value)
	value = math.Clamp(tonumber(value) or 100, -60, (zb and zb.MaxKarma) or 120)
	local p = OnlineBySid(sid)
	if p then
		p.Karma = value
		p:SetNetVar("Karma", value)
		if p.guilt_SetValue then pcall(p.guilt_SetValue, p, value) end
		return true
	end
	if mysql and mysql.RawQuery and mysql.IsConnected and mysql:IsConnected() then
		mysql:RawQuery("UPDATE `zb_guilt` SET `value` = " .. tonumber(value) .. " WHERE `steamid` = '" .. mysql:Escape(sid) .. "';")
		return true
	end
	return false, "karma not restored: player offline and the karma database is not connected"
end

-- put the given stat values back (field -> value)
local function ApplyStats(sid, values)
	local xpValues, problems = {}, {}
	for f, v in pairs(values) do
		if f ~= "karma" then xpValues[f] = v end
	end

	if next(xpValues) then
		if not (XP and XP.AdminRestore) then
			return false, "the XP system is not loaded"
		end
		local ok, err = XP.AdminRestore(sid, xpValues)
		if not ok then return false, err or "XP restore failed" end
	end

	if values.karma ~= nil then
		local ok, err = RestoreKarma(sid, values.karma)
		if not ok then problems[#problems + 1] = err end
	end

	return true, table.concat(problems, "; ")
end

-- ----------------------------------------------------------------------------
-- ULib / ULX
-- ----------------------------------------------------------------------------
local ULX_SKIP = {
	["ulx help"] = true, ["ulx menu"] = true, ["ulx motd"] = true, ["ulx who"] = true,
	["ulx version"] = true, ["ulx thetime"] = true, ["ulx usermanagementhelp"] = true,
	["ulx debuginfo"] = true, ["ulx votemap"] = true,
	-- logged by their own ULib hooks below (with old group / ban length / reason)
	["ulx kick"] = true, ["ulx ban"] = true, ["ulx banid"] = true, ["ulx unban"] = true,
	["ulx adduser"] = true, ["ulx adduserid"] = true, ["ulx removeuser"] = true, ["ulx removeuserid"] = true,
	-- go to the PM history
	["ulx psay"] = true, ["ulx asay"] = true,
}

local function ArgText(v)
	if IsEntity(v) then
		if IsValid(v) and v:IsPlayer() then return v:Nick() end
		return tostring(v)
	end
	if istable(v) then
		local names = {}
		for i, p in ipairs(v) do
			if i > 8 then names[#names + 1] = "+" .. (#v - 8) .. " more" break end
			names[#names + 1] = ArgText(p)
		end
		return table.concat(names, ", ")
	end
	if isbool(v) then return nil end
	if isnumber(v) then return tostring(math.Round(v, 3)) end
	return tostring(v)
end

local function LogULX(ply, cmd, args)
	cmd = string.lower(tostring(cmd or ""))
	if cmd == "" then return end

	if cmd == "ulx psay" then
		local to, msg = args[2], args[3]
		local note = (IsValid(ply) and ply:GetNWBool("ulx_muted", false)) and "not delivered: sender is ulx-muted" or ""
		AL.AddPM("psay", ply, to, msg, note)
		return
	elseif cmd == "ulx asay" then
		AL.AddPM("asay", ply, nil, args[2])
		return
	end

	if ULX_SKIP[cmd] then return end

	-- args[1] is the calling player; find the target(s) and the rest
	local target, rest = nil, {}
	for i = 2, #args do
		local v = args[i]
		local isPly = IsEntity(v) and IsValid(v) and v:IsPlayer()
		local isList = istable(v) and IsEntity(v[1])
		if target == nil and (isPly or isList) then
			target = v
		else
			local t = ArgText(v)
			if t and t ~= "" then rest[#rest + 1] = t end
		end
	end

	local e = {actor = ply, action = cmd, key = cmd, source = "ULX", details = table.concat(rest, " ")}
	if IsEntity(target) then
		e.target = target
	elseif istable(target) then
		if #target == 1 then
			e.target = target[1]
		else
			e.target_sid = ""
			e.target_name = ArgText(target)
		end
	end
	AL.Add(e)
end

hook.Add("ULibCommandCalled", "frac_adminlog", function(ply, cmd)
	ulxCtx = {ply = ply, cmd = cmd, tick = engine.TickCount()}
end)

hook.Add("ULibPostTranslatedCommand", "frac_adminlog", function(ply, cmd, args)
	ulxCtx = nil
	local ok, err = pcall(LogULX, ply, cmd, istable(args) and args or {})
	if not ok then ErrorNoHalt("[adminlog] ULX log failed: " .. tostring(err) .. "\n") end
end)

local recentBans = {} -- STEAM_x:y:z -> CurTime of the ban (ULib.addBan kicks first, then bans)

local function SidFromAdminString(s)
	-- ULib stores "Name(STEAM_0:1:2345)" or "(Console)"
	if not isstring(s) then return end
	local name, sid = string.match(s, "^(.*)%((STEAM_%d:%d:%d+)%)$")
	if sid then return {sid = util.SteamIDTo64(sid), name = name} end
end

hook.Add("ULibPlayerKicked", "frac_adminlog", function(steamid, reason, caller)
	local target = player.GetBySteamID(steamid)
	local tName = IsValid(target) and target:Nick() or tostring(steamid)
	local actor = IsValid(caller) and caller or CurActor()
	local sid64 = util.SteamIDTo64(tostring(steamid))

	timer.Simple(0, function()
		local banned = recentBans[steamid]
		if banned and CurTime() - banned < 3 then return end -- the kick a ban does: the ban entry covers it
		AL.Add({
			actor = actor, target_sid = sid64 ~= "0" and sid64 or tostring(steamid), target_name = tName,
			action = "kicked", category = "kick", source = "ULib", reason = reason,
		})
	end)
end)

hook.Add("ULibPlayerBanned", "frac_adminlog", function(steamid, t)
	recentBans[steamid] = CurTime()
	t = istable(t) and t or {}

	local edited = t.modified_time and math.abs(os.time() - (tonumber(t.modified_time) or 0)) <= 2 and t.modified_admin
	local actor = CurActor() or SidFromAdminString(edited and t.modified_admin or t.admin)

	local length = "permanent"
	local unban = tonumber(t.unban) or 0
	if unban > 0 then
		local secs = math.max(unban - os.time(), 0)
		length = (ULib and ULib.secondsToStringTime) and ULib.secondsToStringTime(secs) or (math.Round(secs / 60) .. " min")
	end

	local sid64 = util.SteamIDTo64(tostring(steamid))
	AL.Add({
		actor = actor, target_sid = sid64 ~= "0" and sid64 or tostring(steamid),
		target_name = t.name or tostring(steamid),
		action = edited and "edited ban" or "banned", category = "ban", source = "ULib",
		reason = t.reason or "(no reason)", details = "length: " .. length .. "  (" .. tostring(steamid) .. ")",
	})
end)

hook.Add("ULibPlayerUnBanned", "frac_adminlog", function(steamid, admin)
	local sid64 = util.SteamIDTo64(tostring(steamid))
	AL.Add({
		actor = IsValid(admin) and admin or CurActor(), target_sid = sid64 ~= "0" and sid64 or tostring(steamid),
		target_name = tostring(steamid), action = "unbanned", category = "ban", source = "ULib",
	})
end)

local function UclName(id)
	local p = isstring(id) and string.find(id, "^STEAM_") and player.GetBySteamID(id)
	if IsValid(p) then return p:Nick(), p:SteamID64() end
	local u = ULib and ULib.ucl and ULib.ucl.users and ULib.ucl.users[id]
	local sid64 = isstring(id) and string.find(id, "^STEAM_") and util.SteamIDTo64(id) or tostring(id or "")
	return (u and u.name and u.name ~= "") and u.name or tostring(id), sid64
end

hook.Add("ULibUserGroupChange", "frac_adminlog", function(id, allows, denies, newGroup, oldGroup)
	local name, sid = UclName(id)
	AL.Add({
		actor = CurActor(), target_sid = sid, target_name = name,
		action = "rank changed: " .. tostring(oldGroup or "user") .. " -> " .. tostring(newGroup or "?"),
		category = "rank", source = "ULib",
	})
end)

hook.Add("ULibUserRemoved", "frac_adminlog", function(id, info)
	local name, sid = UclName(id)
	AL.Add({
		actor = CurActor(), target_sid = sid, target_name = (istable(info) and info.name) or name,
		action = "removed from rank " .. tostring(istable(info) and info.group or "?"),
		category = "rank", source = "ULib",
	})
end)

hook.Add("ULibGroupCreated", "frac_adminlog", function(name)
	AL.Add({actor = CurActor(), action = "created group " .. tostring(name), category = "rank", source = "ULib"})
end)
hook.Add("ULibGroupRemoved", "frac_adminlog", function(name)
	AL.Add({actor = CurActor(), action = "removed group " .. tostring(name), category = "rank", source = "ULib"})
end)
hook.Add("ULibGroupRenamed", "frac_adminlog", function(old, new)
	AL.Add({actor = CurActor(), action = "renamed group " .. tostring(old) .. " -> " .. tostring(new), category = "rank", source = "ULib"})
end)
hook.Add("ULibGroupInheritanceChanged", "frac_adminlog", function(group, from, old)
	AL.Add({actor = CurActor(), action = "group " .. tostring(group) .. " now inherits from " .. tostring(from) .. " (was " .. tostring(old) .. ")", category = "rank", source = "ULib"})
end)

-- access changes made outside a ULX command (XGUI): ULX commands log themselves
local function AccessText(access)
	if istable(access) then
		local t = {}
		for k, v in pairs(access) do t[#t + 1] = isstring(k) and k or tostring(v) end
		return table.concat(t, ", ")
	end
	return tostring(access)
end
hook.Add("ULibUserAccessChange", "frac_adminlog", function(id, access, revoke, deny)
	if ulxCtx and ulxCtx.tick == engine.TickCount() then return end
	local name, sid = UclName(id)
	AL.Add({actor = CurActor(), target_sid = sid, target_name = name, category = "rank", source = "ULib",
		action = (revoke and "revoked" or deny and "denied" or "granted") .. " access: " .. AccessText(access)})
end)
hook.Add("ULibGroupAccessChanged", "frac_adminlog", function(group, access, revoke)
	if ulxCtx and ulxCtx.tick == engine.TickCount() then return end
	AL.Add({actor = CurActor(), category = "rank", source = "ULib",
		action = "group " .. tostring(group) .. ": " .. (revoke and "revoked " or "granted ") .. AccessText(access)})
end)

-- ----------------------------------------------------------------------------
-- capture of what a net receiver / property reads (without changing it)
-- ----------------------------------------------------------------------------
local wrapped = setmetatable({}, {__mode = "k"}) -- wrapper functions made by this load of the file

-- A Lua refresh reloads this file while the old wrappers are still installed.
-- ORIG (kept across reloads) maps every wrapper to the function it wrapped, so a
-- reload wraps the original again instead of stacking a new layer on top
-- (stacked layers logged the same action several times).
AL._origOf = AL._origOf or setmetatable({}, {__mode = "k"})
local ORIG = AL._origOf
local function Unwrap(fn)
	local n = 0
	while ORIG[fn] and n < 32 do fn = ORIG[fn] n = n + 1 end
	return fn
end

local READS = {"ReadString", "ReadEntity", "ReadPlayer", "ReadUInt", "ReadInt", "ReadBool", "ReadFloat",
	"ReadDouble", "ReadTable", "ReadVector", "ReadAngle", "ReadColor", "ReadUInt64"}

-- runs fn(...) and returns the top-level values it read with net.Read*
local function RunCaptured(fn, ...)
	local captured, depth, saved = {}, 0, {}

	for _, name in ipairs(READS) do
		local orig = net[name]
		if isfunction(orig) then
			saved[name] = orig
			net[name] = function(...)
				depth = depth + 1
				local r = {pcall(orig, ...)}
				depth = depth - 1
				if not r[1] then error(r[2], 2) end
				if depth == 0 and #captured < 16 then captured[#captured + 1] = r[2] end
				return unpack(r, 2, table.maxn(r))
			end
		end
	end

	local ok, err = xpcall(fn, debug.traceback, ...)
	for name, orig in pairs(saved) do net[name] = orig end
	if not ok then ErrorNoHalt(tostring(err) .. "\n") end

	return captured
end

local function CapText(v)
	if IsEntity(v) then
		if not IsValid(v) then return "nothing" end
		if v:IsPlayer() then return v:Nick() end
		local owner = hg and hg.RagdollOwner and hg.RagdollOwner(v)
		if IsValid(owner) and owner:IsPlayer() then return owner:Nick() .. "'s body" end
		return v:GetClass()
	end
	if istable(v) then return Trunc(util.TableToJSON(v) or "{table}", 200) end
	if isnumber(v) then return tostring(math.Round(v, 3)) end
	return tostring(v)
end

local function FirstPlayer(caps)
	for _, v in ipairs(caps) do
		if IsEntity(v) and IsValid(v) then
			if v:IsPlayer() then return v end
			local owner = hg and hg.RagdollOwner and hg.RagdollOwner(v)
			if IsValid(owner) and owner:IsPlayer() then return owner end
		end
	end
end

local function CapsDetails(caps, skipPlayer)
	local t = {}
	for _, v in ipairs(caps) do
		if not (skipPlayer and v == skipPlayer) then t[#t + 1] = CapText(v) end
	end
	return table.concat(t, " | ")
end

-- ----------------------------------------------------------------------------
-- admin net messages of the codebase
-- ----------------------------------------------------------------------------
local function Super(ply) return IsValid(ply) and ply:IsSuperAdmin() end

local NET_WATCH = {
	AdminSetGameMode = {label = "admin menu: set game mode", cat = "server"},
	AdminEndRound = {label = "admin menu: ended the round", cat = "server"},
	AdminSetGameQueue = {label = "admin menu: changed the mode queue", cat = "server"},
	ZB_UpdateRoundList = {label = "admin menu: changed the round list", cat = "server"},
	defense_admin_command = {label = "defense admin command", cat = "server"},
	defense_admin_wave_skip = {label = "defense: skipped a wave", cat = "server"},
	event_loot_add = {label = "event: added loot", cat = "items"},
	event_loot_remove = {label = "event: removed loot", cat = "items"},
	ZBASE_CreateSpawner = {label = "created an NPC spawner", cat = "items"},
	CONV_StripAndTools = {label = "gave themself physgun + toolgun", cat = "items", can = Super},
	CONV_GiveAmmo = {label = "gave themself max ammo", cat = "items", can = Super},
}

local function WrapNet(name, info)
	local key = string.lower(name)
	local fn = net.Receivers[key]
	if not isfunction(fn) or wrapped[fn] then return end
	fn = Unwrap(fn)

	local w = function(len, ply, ...)
		local can = info.can or IsStaff
		if not can(ply) then return fn(len, ply, ...) end

		PushCtx(ply, info.label)
		local caps = RunCaptured(fn, len, ply, ...)
		PopCtx()

		local target = FirstPlayer(caps)
		AL.Add({actor = ply, target = target, action = info.label, category = info.cat,
			source = "net " .. name, details = CapsDetails(caps, target)})
	end
	wrapped[w] = true
	ORIG[w] = fn
	net.Receivers[key] = w
end

-- ----------------------------------------------------------------------------
-- admin context-menu properties
-- ----------------------------------------------------------------------------
-- properties whose Filter is the admin check; everything else is logged only for staff
local ADMIN_PROPS = {
	notify = true, givegun = true, strip = true, fullstrip = true, reset_org = true,
	sniper_headshot = true, freeze = true, breakneck = true, ragdollize = true, vomit = true,
	lobotomize = true, breakaleg = true, breakanarm = true, breakspine = true,
	wastestamina = true, wasteoxygen = true, strange_drag = true, strange_drag_kill = true,
	strange_pin = true, strange_pin_kill = true, door_toggle = true, door_lock = true,
	door_unlock = true, respawn_ply_in_rag = true, respawn_lply_in_rag = true,
	respawn_ragply_in_rag = true, knock_unconscious = true,
}

-- Every C-menu (context menu) action arrives as the engine's "properties" net
-- message: first the property name, then whatever that property reads. Wrapping
-- this one receiver catches all of them, however and however often they are
-- registered (ZCity registers its admin properties from two folders).
local function WrapProperties()
	local fn = net.Receivers["properties"]
	if not isfunction(fn) or wrapped[fn] then return end
	fn = Unwrap(fn)

	local w = function(len, ply, ...)
		if not IsValid(ply) then return fn(len, ply, ...) end
		PushCtx(ply, "context menu")
		local caps = RunCaptured(fn, len, ply, ...)
		PopCtx()

		local name = isstring(caps[1]) and string.lower(caps[1]) or "?"
		local prop = properties and properties.List and properties.List[name]
		local ent = caps[2]

		local allowed = IsStaff(ply)
		if not allowed and ADMIN_PROPS[name] and prop and isfunction(prop.Filter) and IsEntity(ent) and IsValid(ent) then
			local ok, res = pcall(prop.Filter, prop, ent, ply)
			allowed = ok and res and true or false
		end
		if not allowed then return end

		local args = {}
		for i = 2, #caps do args[#args + 1] = caps[i] end
		local target = FirstPlayer(args)
		local label = tostring(prop and prop.MenuLabel or name)
		local onWhat = (IsEntity(ent) and IsValid(ent) and not (IsValid(target) and (ent == target or ent:IsRagdoll()))) and (" on " .. CapText(ent)) or ""
		AL.Add({actor = ply, target = target, action = "context menu: " .. label .. onWhat, key = name,
			source = "C menu (" .. name .. ")", details = CapsDetails(args, target)})

		if name == "notify" and IsValid(target) and isstring(caps[3]) then
			AL.AddPM("notify", ply, target, caps[3])
		end
	end
	wrapped[w] = true
	ORIG[w] = fn
	net.Receivers["properties"] = w
end

-- ----------------------------------------------------------------------------
-- zcity chat commands (!command)
-- ----------------------------------------------------------------------------
local CHAT_SKIP = {help = true, pluv = true, rtv = true, ["кем"] = true}

local function WrapChatCommands()
	if not isfunction(COMMAND_Input) or wrapped[COMMAND_Input] then return end
	local orig = Unwrap(COMMAND_Input)

	local w = function(ply, args, ...)
		local name = istable(args) and args[1]
		local cmd = isstring(name) and COMMANDS and COMMANDS[name]
		local passes = cmd and IsValid(ply) and not CHAT_SKIP[name] and IsStaff(ply)
		if passes and COMMAND_ACCES then passes = COMMAND_ACCES(ply, cmd) end
		if not passes then return orig(ply, args, ...) end

		local argText = table.concat(args, " ", 2)
		PushCtx(ply, "!" .. name)
		local r = {xpcall(orig, debug.traceback, ply, args, ...)}
		PopCtx()
		if not r[1] then ErrorNoHalt(tostring(r[2]) .. "\n") end

		AL.Add({actor = ply, action = "!" .. name, key = name, source = "chat command", details = argText})

		if name == "notify" then
			local who, msg = string.match(argText, "^(%S+)%s+(.+)$")
			if who then
				who = string.lower(who)
				for _, p in player.Iterator() do
					if string.find(string.lower(p:Nick()), who, 1, true) then
						AL.AddPM("notify", ply, p, msg)
						break
					end
				end
			end
		end

		if not r[1] then return true, false end
		return unpack(r, 2, table.maxn(r))
	end
	wrapped[w] = true
	ORIG[w] = orig
	COMMAND_Input = w
end

-- ----------------------------------------------------------------------------
-- admin console commands
-- ----------------------------------------------------------------------------
local function KarmaTargetOf(ply, args)
	if not IsValid(ply) then return end
	local list = player.GetListByName(#args > 1 and args[1] or ply:Name())
	return istable(list) and list[1] or nil
end

local CONCMDS = {
	hg_setkarma = {
		special = "karma",
	},
	zb_rerollchances = {label = "rerolled the mode chances", cat = "server"},
	zb_adminmode = {label = "toggled admin mode", cat = "esp"},
	zb_admesp = {label = "toggled admin ESP", cat = "esp"},
	zb_allesp = {label = "set see-everyone ESP", cat = "esp"},
	mcity_announce = {cat = "chat"},
	mcity_softrestart = {cat = "server"},
	tdm_setrounds = {cat = "server"},
	defense_waves_admin = {cat = "server"},
	hns_release_now = {cat = "server"},
	hg_cleanup_corpses = {cat = "server"},
	hg_timer = {cat = "server"},
	turboscanner = {label = "opened the turboscanner", cat = "security"},
	turboscanner_grab = {label = "grabbed a client file (turboscanner)", cat = "security"},
	_xgui = {silent = true}, -- XGUI: only sets "who" for the ULib rank / ban hooks
}
local CONCMD_PREFIX = {
	{"zb_event_", "server"}, {"strange_debug_", "punish"}, {"hg_lazarus_", "server"},
	{"mcity_allseer_", "server"}, {"ic_force_commander_", "roles"},
}

local function WrapConCommand(name, info)
	local cmds = concommand.GetTable()
	local fn = cmds[name]
	if not isfunction(fn) or wrapped[fn] then return end
	fn = Unwrap(fn)

	local w = function(ply, cmd, args, argStr, ...)
		args = istable(args) and args or {}
		if IsValid(ply) and not IsStaff(ply) then return fn(ply, cmd, args, argStr, ...) end

		local karmaTarget, before
		if info.special == "karma" then
			karmaTarget = KarmaTargetOf(ply, args)
			if IsValid(karmaTarget) then before = AL.StatSnapshot(karmaTarget) end
		end

		PushCtx(ply, name)
		local ok, err = xpcall(fn, debug.traceback, ply, cmd, args, argStr, ...)
		PopCtx()
		if not ok then ErrorNoHalt(tostring(err) .. "\n") end

		if info.silent then return end
		if info.special == "karma" then
			if IsValid(karmaTarget) and before then
				AL.StatEdit(ply, karmaTarget, before, AL.StatSnapshot(karmaTarget), "console hg_setkarma", "set karma")
			end
			return
		end

		AL.Add({actor = ply, action = info.label or name, key = name, category = info.cat,
			source = "console " .. name, details = Clean(argStr or table.concat(args, " "), 400)})
	end
	wrapped[w] = true
	ORIG[w] = fn
	cmds[name] = w
end

-- ----------------------------------------------------------------------------
-- apply all wrappers (idempotent; re-run so late or reloaded code is covered)
-- ----------------------------------------------------------------------------
local function EnsureWraps()
	for name, info in pairs(NET_WATCH) do WrapNet(name, info) end

	WrapProperties()

	WrapChatCommands()

	local cmds = concommand.GetTable()
	for name, info in pairs(CONCMDS) do WrapConCommand(name, info) end
	for name in pairs(cmds) do
		for _, pre in ipairs(CONCMD_PREFIX) do
			if string.sub(name, 1, #pre[1]) == pre[1] then
				WrapConCommand(name, {cat = pre[2]})
				break
			end
		end
	end
end
AL.EnsureWraps = EnsureWraps

hook.Add("Initialize", "frac_adminlog_wrap", function() timer.Simple(0, EnsureWraps) end)
hook.Add("InitPostEntity", "frac_adminlog_wrap", function()
	EnsureWraps()
	timer.Simple(5, EnsureWraps)
	timer.Simple(30, EnsureWraps)
end)
timer.Create("frac_adminlog_wrap", 60, 0, EnsureWraps)
timer.Simple(1, EnsureWraps) -- Lua refresh of this file

-- ----------------------------------------------------------------------------
-- native noclip, sandbox spawning by staff, map start / end
-- ----------------------------------------------------------------------------
-- PlayerNoClip can run more than once per key press: log only real state changes
hook.Add("PlayerNoClip", "frac_adminlog", function(ply, desired)
	if not IsStaff(ply) then return end
	if ply.fracALogNoclip == nil then ply.fracALogNoclip = ply:GetMoveType() == MOVETYPE_NOCLIP end
	timer.Simple(0, function()
		if not IsValid(ply) then return end
		local now = ply:GetMoveType() == MOVETYPE_NOCLIP
		if now ~= ply.fracALogNoclip then
			ply.fracALogNoclip = now
			AL.Add({actor = ply, target = ply, action = now and "noclip on" or "noclip off", category = "cheat", source = "noclip key"})
		end
	end)
end)

local function SpawnLog(kind)
	return function(ply, a, b)
		if not IsStaff(ply) then return end
		local ent = IsEntity(b) and b or a
		-- some spawn hooks fire more than once for the same entity
		if IsEntity(ent) and IsValid(ent) then
			if ent.fracALogged then return end
			ent.fracALogged = true
		end
		local what = IsEntity(ent) and IsValid(ent) and ent:GetClass() or tostring(a)
		local model = isstring(a) and a or (IsEntity(ent) and IsValid(ent) and ent:GetModel()) or ""
		AL.Add({actor = ply, action = "spawned " .. kind .. ": " .. what, category = "items",
			source = "sandbox", details = model ~= what and model or ""})
	end
end
hook.Add("PlayerSpawnedProp", "frac_adminlog", SpawnLog("prop"))
hook.Add("PlayerSpawnedSENT", "frac_adminlog", SpawnLog("entity"))
hook.Add("PlayerSpawnedNPC", "frac_adminlog", SpawnLog("NPC"))
hook.Add("PlayerSpawnedVehicle", "frac_adminlog", SpawnLog("vehicle"))
hook.Add("PlayerSpawnedSWEP", "frac_adminlog", SpawnLog("weapon"))
hook.Add("PlayerGiveSWEP", "frac_adminlog", function(ply, class)
	if not IsStaff(ply) then return end
	local had = ply:HasWeapon(class)
	timer.Simple(0, function()
		if IsValid(ply) and not had and ply:HasWeapon(class) then
			AL.Add({actor = ply, target = ply, action = "gave themself " .. tostring(class), category = "items", source = "spawn menu"})
		end
	end)
end)

-- staff sessions: when admins are on the server
hook.Add("PlayerInitialSpawn", "frac_adminlog_staff", function(ply)
	timer.Simple(10, function() -- ULX ranks load a moment after spawn
		if IsValid(ply) and IsStaff(ply) then
			ply.fracALogStaffJoin = os.time()
			AL.Add({actor = ply, action = "joined the server (rank " .. ply:GetUserGroup() .. ")", category = "staff", source = "connect"})
		end
	end)
end)
hook.Add("PlayerDisconnected", "frac_adminlog_staff", function(ply)
	if not IsStaff(ply) then return end
	local mins = ply.fracALogStaffJoin and math.Round((os.time() - ply.fracALogStaffJoin) / 60) or nil
	AL.Add({actor = ply, action = "left the server" .. (mins and (" after " .. mins .. " min") or ""), category = "staff", source = "disconnect"})
end)

-- kills by staff, flagged when they had an unfair edge at the time
local function Edges(ply)
	local t = {}
	if ply:HasGodMode() or (ply.organism and ply.organism.godmode) then t[#t + 1] = "god mode" end
	if ply:GetMoveType() == MOVETYPE_NOCLIP then t[#t + 1] = "noclip" end
	if ply:GetNoDraw() or ply.cloak or ply:GetNWBool("ulx_cloaked", false) then t[#t + 1] = "invisible" end
	if ply.zcInfAmmo then t[#t + 1] = "infinite ammo" end
	if (ply:GetLaggedMovementValue() or 1) > 1.05 then t[#t + 1] = "speed x" .. math.Round(ply:GetLaggedMovementValue(), 2) end
	return t
end
hook.Add("PlayerDeath", "frac_adminlog_kills", function(victim, inflictor, attacker)
	if not (IsValid(attacker) and attacker:IsPlayer() and attacker ~= victim and IsStaff(attacker)) then return end
	local edges = Edges(attacker)
	local wep = IsValid(inflictor) and inflictor ~= attacker and inflictor:GetClass() or (IsValid(attacker:GetActiveWeapon()) and attacker:GetActiveWeapon():GetClass()) or "?"
	AL.Add({
		actor = attacker, target = victim,
		action = #edges > 0 and ("killed while using " .. table.concat(edges, ", ")) or "killed",
		category = #edges > 0 and "abuse" or "kills", source = "death",
		details = "weapon: " .. wep,
	})
end)

-- staff picking players up with the physgun (once per pickup, not every tick)
hook.Add("OnPhysgunPickup", "frac_adminlog", function(ply, ent)
	if not (IsValid(ent) and IsStaff(ply)) then return end
	local target = ent:IsPlayer() and ent or (hg and hg.RagdollOwner and hg.RagdollOwner(ent))
	if not (IsValid(target) and target:IsPlayer()) then return end
	AL.Add({actor = ply, target = target, action = "picked up with the physgun" .. (ent:IsRagdoll() and " (their body)" or ""), category = "teleport", source = "physgun"})
end)

-- toolgun use by staff on players / with the remover (throttled per player)
hook.Add("CanTool", "frac_adminlog", function(ply, tr, tool)
	if not IsStaff(ply) then return end
	local ent = istable(tr) and tr.Entity
	local onPlayer = IsValid(ent) and (ent:IsPlayer() or (ent:IsRagdoll() and hg and hg.RagdollOwner and IsValid(hg.RagdollOwner(ent))))
	if not onPlayer and tool ~= "remover" then return end
	if ply.fracALogTool and CurTime() - ply.fracALogTool < 1 then return end
	ply.fracALogTool = CurTime()
	local target = IsValid(ent) and (ent:IsPlayer() and ent or (hg and hg.RagdollOwner and hg.RagdollOwner(ent))) or nil
	AL.Add({actor = ply, target = target, action = "toolgun: " .. tostring(tool) .. (IsValid(ent) and (" on " .. CapText(ent)) or ""), category = "items", source = "toolgun"})
end)

-- name changes (anyone): who is who
hook.Add("ULibPlayerNameChanged", "frac_adminlog", function(ply, old, new)
	if not IsValid(ply) then return end
	AL.Add({actor = ply, target = ply, action = "changed name: " .. tostring(old) .. " -> " .. tostring(new), category = "name", source = "name"})
end)

-- every chat line goes to the messages tab (dead / team chat is where metagaming shows)
-- logged from both PlayerSay and ZChat's HG_PlayerSay: whichever runs first wins,
-- so a PlayerSay hook that returns early can never hide a message from the log
local function LogChat(ply, text, teamChat)
	if not IsValid(ply) or not ply:IsPlayer() or not isstring(text) or string.Trim(text) == "" then return end
	local key = engine.TickCount() .. "\0" .. text
	if ply.fracALogChat == key then return end
	ply.fracALogChat = key
	local note = {}
	if not ply:Alive() then note[#note + 1] = "dead" end
	if ply:Team() == TEAM_SPECTATOR then note[#note + 1] = "spectator" end
	AL.AddPM(teamChat and "team" or "chat", ply, teamChat and {sid = "TEAM", name = "(team " .. team.GetName(ply:Team()) .. ")"} or {sid = "ALL", name = "(everyone)"}, text, table.concat(note, ", "))
end
hook.Add("PlayerSay", "frac_adminlog_chat", function(ply, text, teamChat) LogChat(ply, text, teamChat == true) end)
hook.Add("HG_PlayerSay", "frac_adminlog_chat", function(ply, txtTbl, text) LogChat(ply, text, false) end)

hook.Add("InitPostEntity", "frac_adminlog_map", function()
	AL.Add({actor = {sid = "SERVER", name = "Server"}, action = "map started: " .. game.GetMap(), category = "server", source = "server"})
end)
hook.Add("ShutDown", "frac_adminlog_map", function()
	AL.Add({actor = {sid = "SERVER", name = "Server"}, action = "server shutting down / changing map (was " .. game.GetMap() .. ")", category = "server", source = "server"})
end)

-- ----------------------------------------------------------------------------
-- owner networking
-- ----------------------------------------------------------------------------
local nextReq = {}       -- ply -> CurTime of the next allowed page request
local nextRevert = {}    -- ply -> CurTime of the next allowed revert
local intrusionNote = {} -- SteamID64 -> CurTime of the last "not owner" entry

local function NoteIntrusion(ply, what)
	if not IsValid(ply) then return end
	local sid = ply:SteamID64() or "?"
	if intrusionNote[sid] and CurTime() - intrusionNote[sid] < 60 then return end
	intrusionNote[sid] = CurTime()
	AL.Add({actor = ply, action = "tried to use the owner's admin logs (" .. what .. ")", category = "security", source = "adminlog"})
end

AL.NoteIntrusion = NoteIntrusion

local flagged = {} -- players told "you may open the logs"

local function SendOwnerFlag(ply)
	if not IsOwner(ply) then return end
	flagged[ply] = true
	net.Start("frac_alog_owner")
		net.WriteBool(true)
	net.Send(ply)
end

-- a rank change can give or take access: tell the player (the server keeps
-- checking every request anyway, so a removed owner is locked out either way)
hook.Add("ULibUserGroupChange", "frac_adminlog_owner", function()
	timer.Simple(0.5, function()
		for _, p in player.Iterator() do
			if IsOwner(p) then
				if not flagged[p] then SendOwnerFlag(p) end
			elseif flagged[p] then
				flagged[p] = nil
				net.Start("frac_alog_owner")
					net.WriteBool(false)
				net.Send(p)
			end
		end
	end)
end)
hook.Add("PlayerDisconnected", "frac_adminlog_owner", function(ply) flagged[ply] = nil end)

-- checked later, not now: the ULX rank may not be loaded yet at initial spawn
hook.Add("PlayerInitialSpawn", "frac_adminlog_owner", function(ply)
	timer.Simple(5, function() SendOwnerFlag(ply) end)
	timer.Simple(20, function() SendOwnerFlag(ply) end)
end)
-- Lua refresh: tell an owner who is already in
timer.Simple(2, function()
	for _, p in player.Iterator() do SendOwnerFlag(p) end
end)

local function ReadLimited(max)
	return Clean(net.ReadString(), max)
end

local CATEGORIES = {
	all = true, ban = true, kick = true, punish = true, teleport = true, cheat = true, esp = true,
	items = true, chat = true, rank = true, stats = true, roles = true, server = true, rcon = true,
	player = true, security = true, other = true, staff = true, abuse = true, kills = true, name = true,
}
local PM_KINDS = {all = true, psay = true, asay = true, notify = true, chat = true, team = true, dead = true}

-- Search box: every word must match one of the columns (in any order),
-- "-word" excludes, "#123" jumps to entry id 123. At most 8 words.
local function SearchWhere(search, cols)
	local parts, n = {}, 0
	for word in string.gmatch(search, "%S+") do
		n = n + 1
		if n > 8 then break end
		local neg = false
		if #word > 1 and string.sub(word, 1, 1) == "-" then neg, word = true, string.sub(word, 2) end
		local id = not neg and string.match(word, "^#(%d+)$")
		if id then
			parts[#parts + 1] = "id = " .. (tonumber(id) or 0)
		else
			local l = LikeArg(word)
			local ors = {}
			for _, c in ipairs(cols) do ors[#ors + 1] = "IFNULL(" .. c .. ", '') LIKE " .. l .. " ESCAPE '\\'" end
			parts[#parts + 1] = (neg and "NOT " or "") .. "(" .. table.concat(ors, " OR ") .. ")"
		end
	end
	return parts
end
local LOG_SEARCH_COLS = {"action", "reason", "details", "actor_name", "target_name", "actor_sid", "target_sid", "source", "map", "category", "reverted_by"}
local PM_SEARCH_COLS = {"message", "from_name", "to_name", "from_sid", "to_sid", "kind", "note", "map"}

-- a database value as a safe net string: SQL NULL -> "", no NUL bytes (a NUL
-- would end net.WriteString early and shift every field after it), UTF-8 safe cut
local function Str(v, max)
	if v == nil or v == "NULL" then return "" end
	return Trunc(string.gsub(tostring(v), "%z", ""), max)
end

AL.Str = Str

-- keep a page well under the 64 KB net message limit: drop rows from the end
local PAGE_BUDGET = 48000
local function FitBudget(out)
	local bytes = 32
	for i, v in ipairs(out) do
		local n = 16
		for _, x in ipairs(v) do if isstring(x) then n = n + #x + 1 end end
		bytes = bytes + n
		if bytes > PAGE_BUDGET then
			for j = #out, i, -1 do out[j] = nil end
			break
		end
	end
end

local function WriteRowsHeader(kind, reqId, total, page, pages, count)
	net.WriteUInt(kind, 2)
	net.WriteUInt(reqId, 16)
	net.WriteUInt(math.min(total, 4294967295), 32)
	net.WriteUInt(page, 16)
	net.WriteUInt(pages, 16)
	net.WriteUInt(count, 8)
end

-- "hide owners": the ids as an SQL list
local function OwnerList()
	local ids = {}
	for _, sid in ipairs(hg.OwnerAccounts and hg.OwnerAccounts() or {}) do ids[#ids + 1] = Q(sid) end
	return #ids > 0 and ("(" .. table.concat(ids, ", ") .. ")") or nil
end

local function SendLogPage(ply, reqId, page, search, category, days, actor, target, noOwners)
	local where = {}
	local owners = noOwners and OwnerList()
	if owners then where[#where + 1] = "actor_sid NOT IN " .. owners end
	if category ~= "all" then where[#where + 1] = "category = " .. Q(category) end
	if ply:SteamID64() ~= OWNER_SID64 then where[#where + 1] = "source NOT LIKE '" .. HIDDEN_TAG .. "%'" end
	if days > 0 then where[#where + 1] = "time >= " .. (os.time() - days * 86400) end
	for _, p in ipairs(SearchWhere(search, LOG_SEARCH_COLS)) do where[#where + 1] = p end
	if actor ~= "" then
		local l = LikeArg(actor)
		where[#where + 1] = "(actor_name LIKE " .. l .. " ESCAPE '\\' OR actor_sid LIKE " .. l .. " ESCAPE '\\')"
	end
	if target ~= "" then
		local l = LikeArg(target)
		where[#where + 1] = "(target_name LIKE " .. l .. " ESCAPE '\\' OR target_sid LIKE " .. l .. " ESCAPE '\\')"
	end
	local w = #where > 0 and (" WHERE " .. table.concat(where, " AND ")) or ""

	local cnt = dbOK and sql.QueryRow("SELECT COUNT(*) AS n FROM " .. T_LOG .. w .. ";")
	local total = cnt and tonumber(cnt.n) or 0
	local pages = math.max(1, math.ceil(total / PAGE_SIZE))
	page = math.Clamp(page, 1, pages)

	local rows = dbOK and sql.Query("SELECT id, time, map, category, source, actor_sid, actor_name, target_sid, target_name, action, reason, details, data, reverted_by, reverted_time FROM "
		.. T_LOG .. w .. " ORDER BY id DESC LIMIT " .. PAGE_SIZE .. " OFFSET " .. ((page - 1) * PAGE_SIZE) .. ";")
	if not istable(rows) then rows = {} end

	-- everything is prepared before net.Start, so nothing can fail half-way through a message
	local out = {}
	for _, r in ipairs(rows) do
		out[#out + 1] = {
			tonumber(r.id) or 0, tonumber(r.time) or 0,
			Str(r.category, 16), Str(r.source, 48), Str(r.actor_sid, 24), Str(r.actor_name, 48),
			Str(r.target_sid, 24), Str(r.target_name, 64), Str(r.action, 200), Str(r.reason, 200),
			Str(r.details, 600), Str(r.map, 48),
			r.category == "stats" and (tonumber(r.reverted_time) or 0) == 0 and isstring(r.data) and r.data ~= "" and r.data ~= "NULL",
			Str(r.reverted_by, 64), tonumber(r.reverted_time) or 0,
		}
	end
	FitBudget(out)

	net.Start("frac_alog_page")
		WriteRowsHeader(1, reqId, total, page, pages, #out)
		for _, v in ipairs(out) do
			net.WriteUInt(math.Clamp(v[1], 0, 4294967295), 32)
			net.WriteUInt(math.Clamp(v[2], 0, 4294967295), 32)
			for i = 3, 12 do net.WriteString(v[i]) end
			net.WriteBool(v[13] == true)
			net.WriteString(v[14])
			net.WriteUInt(math.Clamp(v[15], 0, 4294967295), 32)
		end
	net.Send(ply)
end

local function SendPMPage(ply, reqId, page, search, kind, days, who, noOwners)
	local where = {}
	local owners = noOwners and OwnerList()
	if owners then
		where[#where + 1] = "from_sid NOT IN " .. owners
		where[#where + 1] = "to_sid NOT IN " .. owners
	end
	if kind == "dead" then
		where[#where + 1] = "note LIKE '%dead%'"
	elseif kind ~= "all" then
		where[#where + 1] = "kind = " .. Q(kind)
	end
	if ply:SteamID64() ~= OWNER_SID64 then where[#where + 1] = "note NOT LIKE '" .. HIDDEN_TAG .. "%'" end
	if days > 0 then where[#where + 1] = "time >= " .. (os.time() - days * 86400) end
	for _, p in ipairs(SearchWhere(search, PM_SEARCH_COLS)) do where[#where + 1] = p end
	if who ~= "" then
		local l = LikeArg(who)
		where[#where + 1] = "(from_name LIKE " .. l .. " ESCAPE '\\' OR from_sid LIKE " .. l .. " ESCAPE '\\' OR to_name LIKE " .. l .. " ESCAPE '\\' OR to_sid LIKE " .. l .. " ESCAPE '\\')"
	end
	local w = #where > 0 and (" WHERE " .. table.concat(where, " AND ")) or ""

	local cnt = dbOK and sql.QueryRow("SELECT COUNT(*) AS n FROM " .. T_PM .. w .. ";")
	local total = cnt and tonumber(cnt.n) or 0
	local pages = math.max(1, math.ceil(total / PAGE_SIZE))
	page = math.Clamp(page, 1, pages)

	local rows = dbOK and sql.Query("SELECT id, time, map, kind, from_sid, from_name, to_sid, to_name, message, note FROM "
		.. T_PM .. w .. " ORDER BY id DESC LIMIT " .. PAGE_SIZE .. " OFFSET " .. ((page - 1) * PAGE_SIZE) .. ";")
	if not istable(rows) then rows = {} end

	local out = {}
	for _, r in ipairs(rows) do
		out[#out + 1] = {
			tonumber(r.id) or 0, tonumber(r.time) or 0,
			Str(r.kind, 16), Str(r.from_sid, 24), Str(r.from_name, 48), Str(r.to_sid, 24), Str(r.to_name, 48),
			Str(r.message, 700), Str(r.note, 120), Str(r.map, 48),
		}
	end
	FitBudget(out)

	net.Start("frac_alog_page")
		WriteRowsHeader(2, reqId, total, page, pages, #out)
		for _, v in ipairs(out) do
			net.WriteUInt(math.Clamp(v[1], 0, 4294967295), 32)
			net.WriteUInt(math.Clamp(v[2], 0, 4294967295), 32)
			for i = 3, 10 do net.WriteString(v[i]) end
		end
	net.Send(ply)
end

net.Receive("frac_alog_req", function(len, ply)
	if not IsValid(ply) then return end
	local kind = net.ReadUInt(2)

	if not IsOwner(ply) then
		-- kind 0 is the harmless "am I the owner?" hello any client may send
		if kind ~= 0 then NoteIntrusion(ply, "page request") end
		return
	end

	if kind == 0 then SendOwnerFlag(ply) return end
	if len > 4096 * 8 then return end
	if nextReq[ply] and CurTime() < nextReq[ply] then return end
	nextReq[ply] = CurTime() + 0.1 -- the client spaces its requests 0.25 s apart
	ownerWatching = CurTime() + 600

	local reqId = net.ReadUInt(16)
	local page = math.max(net.ReadUInt(16), 1)
	local search = ReadLimited(64)
	local filter = string.lower(ReadLimited(16))
	local days = math.Clamp(net.ReadUInt(10), 0, 1000)
	local who = ReadLimited(48)
	local target = ReadLimited(48)
	local noOwners = net.ReadBool()

	local ok, err
	if kind == 1 then
		if not CATEGORIES[filter] then filter = "all" end
		ok, err = xpcall(SendLogPage, debug.traceback, ply, reqId, page, search, filter, days, who, target, noOwners)
	elseif kind == 2 then
		if not PM_KINDS[filter] then filter = "all" end
		ok, err = xpcall(SendPMPage, debug.traceback, ply, reqId, page, search, filter, days, who, noOwners)
	end
	if ok == false then
		-- tell the owner instead of leaving the menu loading forever
		MsgC(Color(255, 90, 90), "[adminlog] couldn't build page " .. page .. ": " .. tostring(err) .. "\n")
		local first = string.match(tostring(err), "^[^\n]+") or "error"
		net.Start("frac_alog_err")
			net.WriteUInt(reqId, 16)
			net.WriteString(Trunc(first, 300))
		net.Send(ply)
	end
end)

local function RevertResult(ply, ok, msg)
	net.Start("frac_alog_result")
		net.WriteBool(ok)
		net.WriteString(Trunc(msg, 300))
	net.Send(ply)
end

net.Receive("frac_alog_revert", function(len, ply)
	if not IsOwner(ply) then NoteIntrusion(ply, "revert") return end
	if nextRevert[ply] and CurTime() < nextRevert[ply] then
		RevertResult(ply, false, "slow down - one revert at a time")
		return
	end
	nextRevert[ply] = CurTime() + 0.5

	local id = net.ReadUInt(32)
	if not dbOK then RevertResult(ply, false, "log database unavailable") return end

	local row = sql.QueryRow("SELECT id, category, data, target_name, reverted_time FROM " .. T_LOG .. " WHERE id = " .. math.floor(id) .. ";")
	if not row then RevertResult(ply, false, "entry #" .. id .. " not found") return end
	if row.category ~= "stats" then RevertResult(ply, false, "entry #" .. id .. " is not a stat edit") return end
	if (tonumber(row.reverted_time) or 0) ~= 0 then RevertResult(ply, false, "entry #" .. id .. " was already reverted") return end

	local data = isstring(row.data) and util.JSONToTable(row.data)
	local sid = istable(data) and data.sid
	if not (isstring(sid) and sid:find("^%d+$") and istable(data.old) and next(data.old)) then
		RevertResult(ply, false, "entry #" .. id .. " has no restorable values")
		return
	end

	local before = AL.StatSnapshot(sid)
	local ok, msg = ApplyStats(sid, data.old)
	if not ok then RevertResult(ply, false, "revert failed: " .. tostring(msg)) return end

	Exec("UPDATE " .. T_LOG .. " SET reverted_by = " .. Q(ply:Nick() .. " (" .. ply:SteamID64() .. ")") .. ", reverted_time = " .. os.time() .. " WHERE id = " .. math.floor(id) .. ";")

	local after = AL.StatSnapshot(sid)
	AL.StatEdit(ply, OnlineBySid(sid) or sid, before, after, "admin logs", "reverted stat edit #" .. id, msg ~= "" and msg or nil)

	RevertResult(ply, true, "reverted #" .. id .. " for " .. tostring(row.target_name) .. (msg ~= "" and (" (" .. msg .. ")") or ""))
end)

hook.Add("PlayerDisconnected", "frac_adminlog_net", function(ply) nextReq[ply] = nil nextRevert[ply] = nil end)

-- server console: quick check that logging works
concommand.Add("frac_adminlog_status", function(ply)
	if IsValid(ply) and not IsOwner(ply) then return end
	local n = dbOK and sql.QueryRow("SELECT COUNT(*) AS n FROM " .. T_LOG .. ";")
	local p = dbOK and sql.QueryRow("SELECT COUNT(*) AS n FROM " .. T_PM .. ";")
	local msg = string.format("[adminlog] db=%s  entries=%s  pms=%s  ulib=%s  owner=%s",
		tostring(dbOK), n and n.n or "?", p and p.n or "?", tostring(ULib ~= nil), OWNER_SID64)
	if IsValid(ply) then ply:ChatPrint(msg) else print(msg) end
end)
