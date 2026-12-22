-- ============================================================================
-- Admin points (server). Part of the owner's admin logs.
--
-- A hand-kept points record for staff: 50 points = demotion. NOTHING is ever
-- added, removed or punished automatically; every entry is one an owner typed in
-- and confirmed in the menu. The history is never edited: a mistake is corrected
-- by removing points, which leaves its own line.
--
-- Storage: SQLite (sv.db) table frac_adminpoints. Every message below is checked
-- against AL.IsOwner on the server and answers only the player who asked.
-- ============================================================================
if not SERVER then return end

hg = hg or {}
local AL = hg.AdminLog or {}
hg.AdminLog = AL

util.AddNetworkString("frac_apts_req")    -- c->s  1 = list of admins, 2 = one admin's history
util.AddNetworkString("frac_apts_act")    -- c->s  add / remove points, give a warning
util.AddNetworkString("frac_apts_list")   -- s->c  (owner only)
util.AddNetworkString("frac_apts_hist")   -- s->c  (owner only)
util.AddNetworkString("frac_apts_result") -- s->c  (owner only)

local T = "frac_adminpoints"
local DANTE = "76561199122973900"
local PAGE = 20
local MAX_POINTS = 500 -- per entry
local LIMIT = 50       -- demotion; shown in the messages, never acted on
local BUDGET = 48000   -- bytes per net message (hard limit is 64 KB)

local function Exec(query)
	local r = sql.Query(query)
	if r == false then
		ErrorNoHalt("[adminpoints] SQL error: " .. tostring(sql.LastError()) .. "\n  in: " .. string.sub(query, 1, 300) .. "\n")
	end
	return r
end

Exec("CREATE TABLE IF NOT EXISTS " .. T .. [[ (
	id INTEGER PRIMARY KEY AUTOINCREMENT,
	time INTEGER NOT NULL,
	sid TEXT NOT NULL,
	name TEXT NOT NULL DEFAULT '',
	kind TEXT NOT NULL,
	points INTEGER NOT NULL DEFAULT 0,
	reason TEXT NOT NULL DEFAULT '',
	note TEXT NOT NULL DEFAULT '',
	by_sid TEXT NOT NULL DEFAULT '',
	by_name TEXT NOT NULL DEFAULT ''
);]])
Exec("CREATE INDEX IF NOT EXISTS frac_adminpoints_sid ON " .. T .. " (sid);")

-- a normal Steam account's SteamID64; also what makes it safe in a query
local function ValidSid(s) return isstring(s) and #s == 17 and string.find(s, "^7656119%d+$") ~= nil end

local function Num(v) return math.floor(tonumber(v) or 0) end
local function U32(v) return math.Clamp(Num(v), 0, 4294967295) end

-- ----------------------------------------------------------------------------
-- who is staff
-- ----------------------------------------------------------------------------
local STAFF_BASE = {operator = true, admin = true, superadmin = true, owner = true}
local STAFF_ACCESS = {["ulx kick"] = true, ["ulx ban"] = true, ["ulx slay"] = true, ["ulx seeasay"] = true}

-- a ULX rank counts as staff if it is, or inherits from, one of the staff ranks,
-- or can kick / ban / slay / read admin chat (custom moderator ranks)
local function IsStaffGroup(group)
	local groups = ULib and ULib.ucl and ULib.ucl.groups
	for _ = 1, 16 do
		if not isstring(group) or group == "" then return false end
		if STAFF_BASE[group] then return true end
		local g = istable(groups) and groups[group]
		if not istable(g) then return false end
		if group ~= "user" and istable(g.allow) then
			for k, v in pairs(g.allow) do
				if STAFF_ACCESS[isstring(k) and k or v] then return true end
			end
		end
		group = g.inherit_from
	end
	return false
end

local function Online(sid)
	local p = player.GetBySteamID64(sid)
	if not IsValid(p) then return end
	return p
end

-- an owner who hid themself is not given away to the other owners here either
local function ShownOnline(sid, viewer)
	local p = Online(sid)
	if not p then return false end
	return p == viewer or not (hg.IsHidden and hg.IsHidden(p))
end

local function UclUser(sid)
	local users = ULib and ULib.ucl and ULib.ucl.users
	local u = istable(users) and users[util.SteamIDFrom64(sid)]
	return istable(u) and u or nil
end

-- name, rank
local function Describe(sid, storedName)
	local p = Online(sid)
	if p then return p:Nick(), p:GetUserGroup() end
	local u = UclUser(sid)
	local name = u and isstring(u.name) and u.name ~= "" and u.name or storedName
	if not name or name == "" then name = AL.StoredName and AL.StoredName(sid) or sid end
	return name, u and u.group or "not staff"
end

-- ----------------------------------------------------------------------------
-- totals
-- ----------------------------------------------------------------------------
local SUMS = "SUM(CASE WHEN kind = 'add' THEN points ELSE 0 END) AS a, SUM(CASE WHEN kind = 'remove' THEN points ELSE 0 END) AS r, SUM(CASE WHEN kind = 'warn' THEN 1 ELSE 0 END) AS w, COUNT(*) AS n"

local function Totals(sid)
	local row = sql.QueryRow("SELECT " .. SUMS .. " FROM " .. T .. " WHERE sid = " .. AL.Q(sid) .. ";")
	if not istable(row) then return {added = 0, removed = 0, warns = 0, count = 0, total = 0} end
	local a, r = Num(row.a), Num(row.r)
	return {added = a, removed = r, warns = Num(row.w), count = Num(row.n), total = math.max(a - r, 0)}
end

-- ----------------------------------------------------------------------------
-- sending
-- ----------------------------------------------------------------------------
local function SendList(ply)
	local list = {}

	-- everyone who has a history, even if they're no longer staff
	local rows = sql.Query("SELECT sid, name, MAX(time) AS t, " .. SUMS .. " FROM " .. T .. " GROUP BY sid;")
	if istable(rows) then
		for _, r in ipairs(rows) do
			if ValidSid(r.sid) then
				list[r.sid] = {stored = AL.Str(r.name, 64), total = math.max(Num(r.a) - Num(r.r), 0), warns = Num(r.w)}
			end
		end
	end

	-- everyone with a staff rank in ULX, online or not
	local users = ULib and ULib.ucl and ULib.ucl.users
	if istable(users) then
		for id, u in pairs(users) do
			if isstring(id) and string.find(id, "^STEAM_%d:%d:%d+$") and istable(u) and IsStaffGroup(u.group) then
				local sid = util.SteamIDTo64(id)
				if ValidSid(sid) then list[sid] = list[sid] or {} end
			end
		end
	end

	-- staff on the server right now
	for _, p in player.Iterator() do
		if not p:IsBot() and AL.IsStaff(p) and ShownOnline(p:SteamID64(), ply) then
			local sid = p:SteamID64()
			if ValidSid(sid) then list[sid] = list[sid] or {} end
		end
	end
	list[DANTE] = nil

	local out = {}
	for sid, v in pairs(list) do
		local name, rank = Describe(sid, v.stored)
		out[#out + 1] = {
			sid = sid, name = AL.Str(name, 48), rank = AL.Str(rank, 32), online = ShownOnline(sid, ply),
			total = v.total or 0, warns = v.warns or 0,
		}
	end
	table.sort(out, function(a, b)
		if a.total ~= b.total then return a.total > b.total end
		if a.online ~= b.online then return a.online end
		if a.name ~= b.name then return string.lower(a.name) < string.lower(b.name) end
		return a.sid < b.sid
	end)

	local bytes, count = 16, 0
	for _, v in ipairs(out) do
		bytes = bytes + #v.sid + #v.name + #v.rank + 12
		if bytes > BUDGET then break end
		count = count + 1
	end

	net.Start("frac_apts_list")
		net.WriteUInt(count, 16)
		for i = 1, count do
			local v = out[i]
			net.WriteString(v.sid)
			net.WriteString(v.name)
			net.WriteString(v.rank)
			net.WriteBool(v.online)
			net.WriteUInt(U32(v.total), 32)
			net.WriteUInt(U32(v.warns), 32)
		end
	net.Send(ply)
end

local function SendHistory(ply, sid, page)
	local t = Totals(sid)
	local pages = math.Clamp(math.ceil(t.count / PAGE), 1, 65535)
	page = math.Clamp(page, 1, pages)

	local rows = sql.Query("SELECT id, time, name, kind, points, reason, note, by_name FROM " .. T .. " WHERE sid = " .. AL.Q(sid)
		.. " ORDER BY id DESC LIMIT " .. PAGE .. " OFFSET " .. ((page - 1) * PAGE) .. ";")
	if not istable(rows) then rows = {} end

	local name, rank = Describe(sid, rows[1] and AL.Str(rows[1].name, 64))
	name, rank = AL.Str(name, 48), AL.Str(rank, 32)
	local out = {}
	for _, r in ipairs(rows) do
		out[#out + 1] = {U32(r.id), U32(r.time), AL.Str(r.kind, 8), U32(r.points), AL.Str(r.reason, 300), AL.Str(r.note, 300), AL.Str(r.by_name, 48)}
	end

	net.Start("frac_apts_hist")
		net.WriteString(sid)
		net.WriteString(name)
		net.WriteString(rank)
		net.WriteBool(ShownOnline(sid, ply))
		net.WriteUInt(U32(t.total), 32)
		net.WriteUInt(U32(t.added), 32)
		net.WriteUInt(U32(t.removed), 32)
		net.WriteUInt(U32(t.warns), 32)
		net.WriteUInt(page, 16)
		net.WriteUInt(pages, 16)
		net.WriteUInt(#out, 8)
		for _, v in ipairs(out) do
			net.WriteUInt(v[1], 32)
			net.WriteUInt(v[2], 32)
			net.WriteString(v[3])
			net.WriteUInt(v[4], 32)
			net.WriteString(v[5])
			net.WriteString(v[6])
			net.WriteString(v[7])
		end
	net.Send(ply)
end

local function Result(ply, ok, msg)
	net.Start("frac_apts_result")
		net.WriteBool(ok)
		net.WriteString(AL.Str(msg, 300))
	net.Send(ply)
end

-- ----------------------------------------------------------------------------
-- receiving (owner only)
-- ----------------------------------------------------------------------------
-- at most 12 requests per second: plenty for clicking through the list
local window = {}
local function TooFast(ply)
	local w = window[ply]
	if not w or CurTime() - w.t > 1 then w = {t = CurTime(), n = 0} window[ply] = w end
	w.n = w.n + 1
	return w.n > 12
end
local nextAct = {}
hook.Add("PlayerDisconnected", "frac_adminpoints", function(ply) window[ply] = nil nextAct[ply] = nil end)

net.Receive("frac_apts_req", function(len, ply)
	if not AL.IsOwner(ply) then AL.NoteIntrusion(ply, "admin points") return end
	if len > 512 * 8 or TooFast(ply) then return end

	local op = net.ReadUInt(2)
	if op == 1 then
		SendList(ply)
	elseif op == 2 then
		local sid = net.ReadString()
		local page = net.ReadUInt(16)
		if ValidSid(sid) then SendHistory(ply, sid, page) end
	end
end)

local KINDS = {[1] = "add", [2] = "remove", [3] = "warn"}

net.Receive("frac_apts_act", function(len, ply)
	if not AL.IsOwner(ply) then AL.NoteIntrusion(ply, "changing admin points") return end
	if len > 4096 * 8 then return end
	if nextAct[ply] and CurTime() < nextAct[ply] then Result(ply, false, "Slow down, one change at a time.") return end
	nextAct[ply] = CurTime() + 0.5

	local sid = net.ReadString()
	local kind = KINDS[net.ReadUInt(2)]
	local points = net.ReadUInt(10)
	local reason = AL.Clean(net.ReadString(), 200)
	local note = AL.Clean(net.ReadString(), 200)

	if not kind then return end
	if not ValidSid(sid) then Result(ply, false, "That isn't a valid SteamID.") return end
	if ply:SteamID64() == sid and sid ~= DANTE then Result(ply, false, "You can't change your own points.") return end
	if reason == "" then Result(ply, false, "Write a reason first.") return end

	local before = Totals(sid)
	if kind == "warn" then
		points = 0
	else
		if points < 1 or points > MAX_POINTS then Result(ply, false, "Points must be between 1 and " .. MAX_POINTS .. ".") return end
		if kind == "remove" then
			if before.total <= 0 then Result(ply, false, "They have no points to remove.") return end
			points = math.min(points, before.total)
		end
	end

	local name = AL.Clean((Describe(sid)), 64)
	local ok = Exec(string.format("INSERT INTO %s (time, sid, name, kind, points, reason, note, by_sid, by_name) VALUES (%d, %s, %s, %s, %d, %s, %s, %s, %s);",
		T, os.time(), AL.Q(sid), AL.Q(name), AL.Q(kind), points, AL.Q(reason), AL.Q(note), AL.Q(ply:SteamID64()), AL.Q(AL.Clean(ply:Nick(), 64))))
	if ok == false then Result(ply, false, "Couldn't save it: database error (see the server console).") return end

	local now = Totals(sid)
	local pts = points .. (points == 1 and " point" or " points")
	local msg
	if kind == "warn" then
		msg = "Warned " .. name .. " (" .. now.warns .. " in total)."
	elseif kind == "add" then
		msg = "Added " .. pts .. " to " .. name .. ", now " .. now.total .. " / " .. LIMIT .. "."
		if now.total >= LIMIT then msg = msg .. " That's a demotion." end
	else
		msg = "Removed " .. pts .. " from " .. name .. ", now " .. now.total .. " / " .. LIMIT .. "."
	end

	AL.Add({
		actor = ply, target_sid = sid, target_name = name, category = "staff", source = "admin points",
		action = kind == "warn" and "gave a warning" or ((kind == "add" and "added " or "removed ") .. pts),
		reason = reason, details = "now " .. now.total .. " / " .. LIMIT .. " points, " .. now.warns .. " warnings" .. (note ~= "" and ("  -  " .. note) or ""),
	})

	Result(ply, true, msg)
	SendHistory(ply, sid, 1)
	SendList(ply)
end)
