-- F6 player stats -> admin achievement editing (online + offline).
-- Lives in autorun/server so the network strings are always pooled even if
-- the achievement module is loaded through the homigrad loader.

util.AddNetworkString("HG_AchAdminRequest")
util.AddNetworkString("HG_AchAdminData")
util.AddNetworkString("HG_AchAdminSave")
util.AddNetworkString("HG_AchAdminResult")

local function achAdmin(ply)
	return IsValid(ply) and (ply:IsAdmin() or ply:IsSuperAdmin())
end

local function achFindOnline(steamid)
	for _, ply in player.Iterator() do
		if IsValid(ply) and not ply:IsBot() and ply:SteamID64() == steamid then return ply end
	end
end

local function achDbReady()
	return hg and hg.achievements and hg.achievements.SqlActive and mysql and mysql.Select and mysql.IsConnected and mysql:IsConnected()
end

local function achSendResult(ply, ok, msg)
	if not IsValid(ply) then return end
	net.Start("HG_AchAdminResult")
		net.WriteBool(ok and true or false)
		net.WriteString(msg or "")
	net.Send(ply)
end

local function achReadRow(steamid, cb)
	if not achDbReady() then cb({}, false) return end
	local query = mysql:Select("hg_achievements")
		query:Select("achievements")
		query:Where("steamid", steamid)
		query:Callback(function(result)
			local exists = istable(result) and #result > 0 and result[1] ~= nil
			local data = {}
			if exists and result[1].achievements then
				local parsed = util.JSONToTable(result[1].achievements)
				if istable(parsed) then data = parsed end
			end
			cb(data, exists)
		end)
	query:Execute()
end

local function achSendData(ply, steamid, values)
	if not IsValid(ply) then return end
	local created = (hg and hg.achievements and hg.achievements.achievements_data and hg.achievements.achievements_data.created_achevements) or {}
	local defs = {}
	for key, ach in pairs(created) do
		defs[#defs + 1] = {
			key = key,
			name = tostring(ach.name or key),
			description = tostring(ach.description or ""),
			needed_value = tonumber(ach.needed_value) or 1,
			start_value = tonumber(ach.start_value) or 0,
			group = tostring(ach.group or "GENERAL"),
		}
	end
	table.sort(defs, function(a, b)
		local ga = a.group == "GENERAL" and 0 or 1
		local gb = b.group == "GENERAL" and 0 or 1
		if ga ~= gb then return ga < gb end
		return a.name:lower() < b.name:lower()
	end)

	local vals = {}
	for key, entry in pairs(values or {}) do
		if isstring(key) then
			if istable(entry) then
				local n = tonumber(entry.value)
				if n then vals[key] = n end
			elseif isnumber(entry) then
				vals[key] = entry
			end
		end
	end

	net.Start("HG_AchAdminData")
		net.WriteString(steamid)
		net.WriteString(util.TableToJSON({ defs = defs, values = vals }))
	net.Send(ply)
end

local function achApply(data, changes, created)
	for key, want in pairs(changes) do
		local ach = created[key]
		if ach then
			if want then
				data[key] = istable(data[key]) and data[key] or {}
				data[key].value = tonumber(ach.needed_value) or 1
			else
				data[key] = nil
			end
		end
	end
	return data
end

net.Receive("HG_AchAdminRequest", function(_, ply)
	if not achAdmin(ply) then return end
	local steamid = net.ReadString()
	if not isstring(steamid) or #steamid > 20 or not steamid:match("^%d+$") then return end
	if not (hg and hg.achievements) then return end

	local target = achFindOnline(steamid)
	if IsValid(target) then
		achSendData(ply, steamid, hg.achievements.GetPlayerAchievements(target))
		return
	end

	achReadRow(steamid, function(data)
		if IsValid(ply) then achSendData(ply, steamid, data) end
	end)
end)

net.Receive("HG_AchAdminSave", function(_, ply)
	if not achAdmin(ply) then achSendResult(ply, false, "Access denied") return end

	local steamid = net.ReadString()
	local incoming = net.ReadTable()
	if not isstring(steamid) or #steamid > 20 or not steamid:match("^%d+$") or not istable(incoming) then
		achSendResult(ply, false, "Invalid player or achievement data")
		return
	end
	if not (hg and hg.achievements and hg.achievements.achievements_data) then
		achSendResult(ply, false, "Achievements are not loaded")
		return
	end

	local created = hg.achievements.achievements_data.created_achevements or {}
	local changes, count = {}, 0
	for key, want in pairs(incoming) do
		if isstring(key) and created[key] and type(want) == "boolean" then
			changes[key] = want
			count = count + 1
		end
	end
	if count == 0 then
		achSendResult(ply, false, "No valid achievement changes")
		return
	end

	local target = achFindOnline(steamid)
	if IsValid(target) then
		local data = hg.achievements.GetPlayerAchievements(target)
		achApply(data, changes, created)
		local persisted = false
		if hg.achievements.SqlActive and hg.achievements.SaveToSQL then
			pcall(hg.achievements.SaveToSQL, target)
			persisted = true
		end
		achSendResult(ply, true, "Updated " .. target:Nick() .. (persisted and "" or " (database inactive)"))
		return
	end

	if not achDbReady() then
		achSendResult(ply, false, "Achievements database is not connected")
		return
	end

	achReadRow(steamid, function(data, exists)
		if not IsValid(ply) then return end
		data = data or {}
		achApply(data, changes, created)
		if not exists and next(data) == nil then
			achSendResult(ply, true, "Achievements updated")
			return
		end
		local json = util.TableToJSON(data) or "{}"
		if exists then
			local query = mysql:Update("hg_achievements")
				query:Update("achievements", json)
				query:Where("steamid", steamid)
			query:Execute()
		else
			local name = steamid
			if sql and sql.QueryRow then
				local row = sql.QueryRow("SELECT name FROM hg_xp WHERE steamid = " .. sql.SQLStr(steamid) .. ";")
				if istable(row) and row.name and row.name ~= "" then name = tostring(row.name) end
			end
			local query = mysql:Insert("hg_achievements")
				query:Insert("steamid", steamid)
				query:Insert("steam_name", string.sub(name, 1, 32))
				query:Insert("achievements", json)
			query:Execute()
		end
		achSendResult(ply, true, "Saved achievements for offline player")
	end)
end)
