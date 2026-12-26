XP = XP or {}

local Config = XP.Config
local IsValid = IsValid
local CurTime = CurTime

sql.Query([[CREATE TABLE IF NOT EXISTS hg_xp (
	steamid VARCHAR(32) NOT NULL PRIMARY KEY,
	name TEXT DEFAULT '',
	xp INTEGER NOT NULL DEFAULT 0,
	kills INTEGER NOT NULL DEFAULT 0,
	deaths INTEGER NOT NULL DEFAULT 0,
	beststreak INTEGER NOT NULL DEFAULT 0,
	fracture INTEGER NOT NULL DEFAULT 0,
	rewardedlevel INTEGER NOT NULL DEFAULT 0
);]])

local columns = sql.Query("PRAGMA table_info(hg_xp);")
if columns then
	local has = {}
	for _, col in ipairs(columns) do
		has[col.name] = true
	end

	if not has.fracture then
		sql.Query("ALTER TABLE hg_xp ADD COLUMN fracture INTEGER NOT NULL DEFAULT 0;")
	end

	if not has.name then
		sql.Query("ALTER TABLE hg_xp ADD COLUMN name TEXT DEFAULT '';")
	end

	if not has.rewardedlevel then
		sql.Query("ALTER TABLE hg_xp ADD COLUMN rewardedlevel INTEGER NOT NULL DEFAULT -1;")
	end

	-- player stats card: headshot kills, kills per weapon (JSON), discoveries
	if not has.headshots then
		sql.Query("ALTER TABLE hg_xp ADD COLUMN headshots INTEGER NOT NULL DEFAULT 0;")
	end
	if not has.weapons then
		sql.Query("ALTER TABLE hg_xp ADD COLUMN weapons TEXT DEFAULT '';")
	end
	if not has.discoveries then
		sql.Query("ALTER TABLE hg_xp ADD COLUMN discoveries INTEGER NOT NULL DEFAULT 0;")
	end
	-- rounds, wins per role, best round...: a JSON record (sv_xp_stats.lua)
	if not has.stats then
		sql.Query("ALTER TABLE hg_xp ADD COLUMN stats TEXT DEFAULT '';")
	end
end

sql.Query([[CREATE TABLE IF NOT EXISTS hg_xp_unlocks (
	steamid VARCHAR(32) NOT NULL,
	item VARCHAR(64) NOT NULL,
	PRIMARY KEY (steamid, item)
);]])

-- One-time copy from the old tables, so progress survives the rename.
do
	local old = sql.Query("PRAGMA table_info(hg_crimxp);")
	if old and #old > 0 then
		local has = {}
		for _, col in ipairs(old) do has[col.name] = true end

		local cols, values = {"steamid"}, {"steamid"}
		local fields = {
			{"name", "''"},
			{"xp", "0"},
			{"kills", "0"},
			{"deaths", "0"},
			{"beststreak", "0"},
			{"fracture", "0"},
			{"rewardedlevel", "-1"},
		}
		for _, field in ipairs(fields) do
			cols[#cols + 1] = field[1]
			values[#values + 1] = has[field[1]] and field[1] or field[2]
		end

		sql.Query("INSERT OR IGNORE INTO hg_xp (" .. table.concat(cols, ", ") .. ") SELECT " .. table.concat(values, ", ") .. " FROM hg_crimxp;")
	end

	local oldUnlocks = sql.Query("PRAGMA table_info(hg_crimxp_unlocks);")
	if oldUnlocks and #oldUnlocks > 0 then
		sql.Query("INSERT OR IGNORE INTO hg_xp_unlocks (steamid, item) SELECT steamid, item FROM hg_crimxp_unlocks;")
	end
end

XP.Owned = XP.Owned or {}

XP.Data = XP.Data or {}

local track = {}
XP.track = track

local function keyOf(ply)
	if ply:IsBot() then return "BOT_" .. ply:EntIndex() end
	return ply:SteamID64()
end

local function NameOf(ply)
	local name = ply.GetNWString and ply:GetNWString("PlayerName", "") or ""
	if name ~= "" then return name end

	return ply:Nick()
end

local function WeaponNameOf(wep)
	if not IsValid(wep) then return end

	return (wep.GetPrintName and wep:GetPrintName()) or string.NiceName(wep:GetClass())
end

local function blankData()
	return {xp = 0, kills = 0, deaths = 0, streak = 0, beststreak = 0, fracture = 0, rewardedlevel = 0, headshots = 0, weapons = {}, discoveries = 0}
end

local function LoadRow(ply)
	local key = keyOf(ply)

	if ply:IsBot() then return blankData() end

	local row = sql.QueryRow("SELECT xp, kills, deaths, beststreak, fracture, rewardedlevel, headshots, weapons, discoveries, stats FROM hg_xp WHERE steamid = " .. sql.SQLStr(key) .. ";")
	if row then
		local more = (isstring(row.stats) and row.stats ~= "" and row.stats ~= "NULL") and util.JSONToTable(row.stats) or nil
		local weapons = (isstring(row.weapons) and row.weapons ~= "" and row.weapons ~= "NULL") and util.JSONToTable(row.weapons) or nil
		return {
			headshots = math.max(tonumber(row.headshots) or 0, 0),
			weapons = istable(weapons) and weapons or {},
			more = istable(more) and more or nil,
			discoveries = math.max(tonumber(row.discoveries) or 0, 0),
			xp = math.max(tonumber(row.xp) or 0, 0),
			kills = math.max(tonumber(row.kills) or 0, 0),
			deaths = math.max(tonumber(row.deaths) or 0, 0),
			streak = 0,
			beststreak = math.max(tonumber(row.beststreak) or 0, 0),
			fracture = math.max(tonumber(row.fracture) or 0, 0),
			rewardedlevel = tonumber(row.rewardedlevel) or -1,
		}
	end

	sql.Query("INSERT OR IGNORE INTO hg_xp (steamid, name, xp, kills, deaths, beststreak, fracture, rewardedlevel) VALUES (" .. sql.SQLStr(key) .. ", " .. sql.SQLStr(NameOf(ply)) .. ", 0, 0, 0, 0, 0, 0);")
	return blankData()
end

local function SaveRow(ply)
	if ply:IsBot() then return end
	local key = keyOf(ply)
	local data = XP.Data[key]
	if not data then return end

	sql.Query("UPDATE hg_xp SET name = " .. sql.SQLStr(NameOf(ply)) .. ", xp = " .. data.xp .. ", kills = " .. data.kills .. ", deaths = " .. data.deaths .. ", beststreak = " .. data.beststreak .. ", fracture = " .. (data.fracture or 0) .. ", rewardedlevel = " .. (data.rewardedlevel or 0)
		.. ", headshots = " .. (data.headshots or 0) .. ", weapons = " .. sql.SQLStr(util.TableToJSON(data.weapons or {}) or "") .. ", discoveries = " .. (data.discoveries or 0)
		.. " WHERE steamid = " .. sql.SQLStr(key) .. ";")
end

local function LoadOwned(ply)
	local owned = {}
	if ply:IsBot() then return owned end

	local rows = sql.Query("SELECT item FROM hg_xp_unlocks WHERE steamid = " .. sql.SQLStr(keyOf(ply)) .. ";")
	if rows then
		for _, row in ipairs(rows) do
			owned[row.item] = true
		end
	end

	return owned
end

function XP.GetOwned(ply)
	local key = keyOf(ply)
	if not XP.Owned[key] then XP.Owned[key] = LoadOwned(ply) end
	return XP.Owned[key]
end

function XP.PlayerOwns(ply, id)
	local entry = XP.GetUnlockEntry(id)
	if not entry then return false end
	if entry.free then return true end

	local owned = XP.GetOwned(ply)
	return owned[id] == true
end

function XP.SyncUnlocks(ply)
	if not IsValid(ply) then return end

	net.Start(XP.Net.UnlockSync)
		net.WriteTable(XP.GetOwned(ply))
	net.Send(ply)
end

function XP.SanitizeForPlayer(ply, roleId, rawLoadout)
	return XP.SanitizeLoadout(roleId, rawLoadout, function(id)
		local entry = XP.GetUnlockEntry(id, roleId)
		if entry and entry.free then
			-- Free items can still carry a level gate.
			local requiredLevel = tonumber(entry.requiredLevel) or 1
			return requiredLevel <= 1 or (ply:GetXPLevel() >= requiredLevel)
		end
		return XP.PlayerOwns(ply, id)
	end)
end

-- Randomised loadout (the Randomise button in the traitor / hero loadout
-- editor). Rolled on the server from what the player owns / has the level for,
-- never over the role's points limit, respecting exclusions (one hero gun, one
-- helmet...). Traitor: half the time no skillset, otherwise a random owned one
-- (never Damned - that's "start with nothing"). Attachments only for a gun
-- that was rolled.
local function CanUseForRandom(ply, roleId, id)
	local entry = XP.GetUnlockEntry(id, roleId)
	if not entry then return false end
	if entry.free then
		local requiredLevel = tonumber(entry.requiredLevel) or 1
		return requiredLevel <= 1 or ply:GetXPLevel() >= requiredLevel
	end
	return XP.PlayerOwns(ply, id)
end

local function Shuffled(t)
	for i = #t, 2, -1 do
		local j = math.random(i)
		t[i], t[j] = t[j], t[i]
	end
	return t
end

function XP.RandomLoadout(ply, roleId)
	local config = XP.Loadouts[roleId]
	if not config or not IsValid(ply) then return end

	local out = {weapons = {}}
	local total = 0
	local maxP = tonumber(config.maxPoints) or 0

	if config.skillsets then
		out.skillset = "none"
		if math.random() < 0.5 then
			local pool = {}
			for id, entry in pairs(config.skillsets) do
				local cost = tonumber(entry.points) or 0
				if id ~= "none" and id ~= "damned" and cost <= maxP and CanUseForRandom(ply, roleId, id) then
					pool[#pool + 1] = id
				end
			end
			if #pool > 0 then
				out.skillset = pool[math.random(#pool)]
				total = tonumber(config.skillsets[out.skillset].points) or 0
			end
		end
	end

	local used = {}
	local function Conflicts(id)
		local ex = config.exclusions and config.exclusions[id]
		for _, sel in ipairs(out.weapons) do
			if ex and ex[sel] then return true end
			local sex = config.exclusions and config.exclusions[sel]
			if sex and sex[id] then return true end
		end
		return false
	end
	local function TryAdd(id, entry)
		if used[id] or not entry then return false end
		local cost = tonumber(entry.points) or 0
		if total + cost > maxP or Conflicts(id) or not CanUseForRandom(ply, roleId, id) then return false end
		used[id] = true
		out.weapons[#out.weapons + 1] = id
		total = total + cost
		return true
	end

	local ids = {}
	for id in pairs(config.items or {}) do ids[#ids + 1] = id end
	Shuffled(ids)

	-- the hero needs a gun: roll one first so armour can't eat all the points
	if roleId == "hero" then
		for _, id in ipairs(ids) do
			local isGun = config.exclusions and config.exclusions[id] and not string.StartWith(id, "ent_armor_")
			if isGun and TryAdd(id, config.items[id]) then break end
		end
	end

	for _, id in ipairs(ids) do TryAdd(id, config.items[id]) end

	local addonIds = {}
	for id, entry in pairs(config.addons or {}) do
		if entry.parent and used[entry.parent] then addonIds[#addonIds + 1] = id end
	end
	for _, id in ipairs(Shuffled(addonIds)) do
		if math.random() < 0.6 then TryAdd(id, config.addons[id]) end
	end

	-- the radio costs 0 points: only hand it out if it's owned (TryAdd checked)
	return out
end

concommand.Add("loadout_random_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() and not game.SinglePlayer() then return end
	local target = IsValid(ply) and ply or player.GetAll()[1]
	if not IsValid(target) then print("no player") return end
	local roleId = args[1] == "hero" and "hero" or "traitor"
	local l = XP.RandomLoadout(target, roleId)
	local line = roleId .. " (" .. XP.GetLoadoutPoints(roleId, l) .. "/" .. XP.Loadouts[roleId].maxPoints .. " pts): "
		.. (l.skillset and ("[" .. l.skillset .. "] ") or "") .. table.concat(l.weapons, ", ")
	if IsValid(ply) then ply:ChatPrint(line) else print(line) end
end)

function XP.GetData(ply)
	local key = keyOf(ply)
	if not XP.Data[key] then
		XP.Data[key] = LoadRow(ply)
	end
	return XP.Data[key]
end

function XP.Sync(ply)
	local data = XP.GetData(ply)
	local level, into, need = XP.LevelForXP(data.xp)

	ply:SetNWInt("hg_xp_level", level)
	ply:SetNWInt("hg_xp_total", data.xp)
	ply:SetNWInt("hg_xp_into", into)
	ply:SetNWInt("hg_xp_need", need)
	ply:SetNWInt("hg_xp_kills", data.kills)
	ply:SetNWInt("hg_xp_deaths", data.deaths)
	ply:SetNWInt("hg_xp_streak", data.streak)
	ply:SetNWInt("hg_xp_beststreak", data.beststreak)
	ply:SetNWInt("hg_xp_fracture", data.fracture or 0)
	ply:SetNWInt("hg_xp_headshots", data.headshots or 0)
	ply:SetNWInt("hg_xp_discoveries", data.discoveries or 0)

	-- most used weapon = the one with the most kills
	local top, topKills = "", 0
	for name, n in pairs(data.weapons or {}) do
		n = tonumber(n) or 0
		if n > topKills then top, topKills = name, n end
	end
	ply:SetNWString("hg_xp_topweapon", top)
	ply:SetNWInt("hg_xp_topweapon_kills", topKills)
end

-- Discoveries (stats card / discoveries menu):
--   XP.AddDiscovery(ply)      -- +1
--   XP.SetDiscoveries(ply, n) -- exact count
function XP.AddDiscovery(ply, amount)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local data = XP.GetData(ply)
	data.discoveries = math.max((data.discoveries or 0) + math.floor(amount or 1), 0)
	SaveRow(ply)
	XP.Sync(ply)
	return data.discoveries
end

function XP.SetDiscoveries(ply, n)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local data = XP.GetData(ply)
	if data.discoveries == n then return end
	data.discoveries = math.max(math.floor(n or 0), 0)
	SaveRow(ply)
	XP.Sync(ply)
end

-- Karma gained / lost over the last round: snapshot at round start, compare at
-- round end and again a few seconds later to catch end-of-round karma changes.
local function KarmaOf(ply)
	return tonumber(ply.Karma) or tonumber(ply:GetNetVar("Karma")) or 100
end

hook.Add("ZB_StartRound", "hg_xp_karma_round", function()
	for _, ply in player.Iterator() do
		ply.XPKarmaRoundStart = KarmaOf(ply)
	end
end)

local function StoreKarmaDelta()
	for _, ply in player.Iterator() do
		if ply.XPKarmaRoundStart then
			ply:SetNWFloat("hg_karma_round", KarmaOf(ply) - ply.XPKarmaRoundStart)
			ply:SetNWBool("hg_karma_round_set", true)
		end
	end
end

hook.Add("ZB_EndRound", "hg_xp_karma_round", function()
	StoreKarmaDelta()
	timer.Simple(4, StoreKarmaDelta)
end)

for _, name in pairs(XP.Net) do util.AddNetworkString(name) end

function XP.GiveFracture(ply, amount)
	if not IsValid(ply) or not ply:IsPlayer() then return end

	amount = math.floor(amount or 0)
	if amount == 0 then return end

	local data = XP.GetData(ply)
	data.fracture = math.max((data.fracture or 0) + amount, 0)
	SaveRow(ply)
	XP.Sync(ply)

	hook.Run("HG_XPFractureGained", ply, amount, data.fracture)

	return data.fracture
end

function XP.ClaimPendingLevelRewards(ply, silent)
	if not IsValid(ply) or not ply:IsPlayer() or ply:IsBot() then return 0 end

	local data = XP.GetData(ply)
	local level = XP.LevelForXP(data.xp)
	local rewarded = tonumber(data.rewardedlevel) or 0

	if rewarded < 0 then
		data.rewardedlevel = level
		SaveRow(ply)
		XP.Sync(ply)
		return 0
	end

	if level <= rewarded then return 0 end

	local total = 0
	for rewardLevel = math.max(rewarded + 1, 1), level do
		total = total + XP.GetLevelReward(rewardLevel)
	end

	data.rewardedlevel = level
	data.fracture = math.max((data.fracture or 0) + total, 0)
	SaveRow(ply)
	XP.Sync(ply)

	if total > 0 then
		hook.Run("HG_XPFractureGained", ply, total, data.fracture)
		if not silent then ply:ChatPrint("[XP] Level rewards claimed: +$" .. total) end
	end

	return total
end

function XP.GiveXP(ply, amount, silent, noRewards)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	if not amount or amount == 0 then return end

	local data = XP.GetData(ply)
	local oldLevel = XP.LevelForXP(data.xp)
	local rewarded = tonumber(data.rewardedlevel) or 0

	data.xp = math.max(data.xp + math.floor(amount), 0)

	local newLevel = XP.LevelForXP(data.xp)
	local levelUpFracture = 0

	if noRewards then
		data.rewardedlevel = math.max(rewarded, newLevel)
	else
		local fromLevel = rewarded
		if fromLevel < 0 then fromLevel = oldLevel end

		if newLevel > fromLevel then
			for rewardLevel = math.max(fromLevel + 1, 1), newLevel do
				levelUpFracture = levelUpFracture + XP.GetLevelReward(rewardLevel)
			end

			data.rewardedlevel = newLevel
			data.fracture = math.max((data.fracture or 0) + levelUpFracture, 0)
		end
	end

	SaveRow(ply)
	XP.Sync(ply)

	if levelUpFracture > 0 then
		if XP.Note then XP.Note(ply, "level", 0, levelUpFracture) end
		hook.Run("HG_XPFractureGained", ply, levelUpFracture, data.fracture)
	end

	if newLevel > oldLevel and not silent then
		local rankName, rankColor = XP.GetRank(newLevel)

		net.Start(XP.Net.LevelUp)
			net.WriteUInt(newLevel, 16)
			net.WriteString(rankName)
			net.WriteColor(rankColor)
			net.WriteUInt(math.max(levelUpFracture, 0), 32)
		net.Send(ply)
	end

	hook.Run("HG_XPGained", ply, amount, data.xp)
end

function XP.PurchaseUnlock(ply, id, early)
	if not IsValid(ply) or not ply:IsPlayer() then return false, "Invalid player." end
	if not isstring(id) or id == "" or #id > 64 then return false, "Invalid item." end

	local entry = XP.GetUnlockEntry(id)
	if not entry then return false, "Unknown item." end
	if entry.free then return false, "That item is already free." end
	if XP.PlayerOwns(ply, id) then return false, "That item is already unlocked." end

	local data = XP.GetData(ply)
	local requiredLevel = tonumber(entry.requiredLevel) or 1
	local level = XP.LevelForXP(data.xp)
	early = early == true and level < requiredLevel

	if level < requiredLevel and not early then return false, "Requires level " .. requiredLevel .. "." end

	local basePrice = math.floor(tonumber(entry.price) or 0)
	if basePrice <= 0 then return false, "Invalid unlock price." end

	local price = early and basePrice * 4 or basePrice
	if (data.fracture or 0) < price then return false, "Not enough Fracture$." end

	local key = keyOf(ply)
	local exists = sql.QueryRow("SELECT item FROM hg_xp_unlocks WHERE steamid = " .. sql.SQLStr(key) .. " AND item = " .. sql.SQLStr(id) .. ";")
	if exists then
		XP.GetOwned(ply)[id] = true
		return false, "That item is already unlocked."
	end

	sql.Query("INSERT OR IGNORE INTO hg_xp_unlocks (steamid, item) VALUES (" .. sql.SQLStr(key) .. ", " .. sql.SQLStr(id) .. ");")

	local saved = sql.QueryRow("SELECT item FROM hg_xp_unlocks WHERE steamid = " .. sql.SQLStr(key) .. " AND item = " .. sql.SQLStr(id) .. ";")
	if not saved then return false, "Could not save that unlock." end

	XP.GetOwned(ply)[id] = true
	XP.GiveFracture(ply, -price)

	return true, (early and "Unlocked early for $" or "Unlocked for $") .. price .. "."
end

net.Receive(XP.Net.Purchase, function(_, ply)
	if not IsValid(ply) then return end

	local id = net.ReadString()
	local early = net.ReadBool()
	local ok, message = XP.PurchaseUnlock(ply, id, early)
	local data = XP.GetData(ply)

	net.Start(XP.Net.PurchaseResult)
		net.WriteBool(ok)
		net.WriteString(id)
		net.WriteString(message or "")
		net.WriteUInt(math.Clamp(math.floor(data.fracture or 0), 0, 4294967295), 32)
	net.Send(ply)

	if ok then XP.SyncUnlocks(ply) end
end)

hook.Add("PlayerInitialSpawn", "hg_xp_load", function(ply)
	XP.GetData(ply)
	XP.ClaimPendingLevelRewards(ply)
	XP.Sync(ply)
	XP.GetOwned(ply)
	XP.SyncUnlocks(ply)

	if not ply:IsBot() then
		local data = XP.GetData(ply)
		local level = XP.LevelForXP(data.xp)
		local rankName = XP.GetRank(level)

		if data.xp <= 0 then
			ply:ChatPrint("[XP] XP profile created. Earn XP by killing players. Type !xp to view your stats.")
		else
			ply:ChatPrint("[XP] Welcome back, " .. rankName .. ". You are level " .. level .. " with " .. data.xp .. " XP.")
		end
	end
end)

hook.Add("PlayerDisconnected", "hg_xp_save", function(ply)
	track[ply] = nil

	local key = keyOf(ply)
	if XP.Data[key] then
		SaveRow(ply)
		if XP.SaveRecord then XP.SaveRecord(ply) end
		XP.Data[key] = nil
	end

	XP.Owned[key] = nil
end)

hook.Add("PlayerSpawn", "hg_xp_reset", function(ply)
	track[ply] = nil
end)

hook.Add("PlayerSilentDeath", "hg_xp_reset", function(ply)
	track[ply] = nil
end)

hook.Add("ShutDown", "hg_xp_shutdown", function()
	for _, ply in player.Iterator() do
		SaveRow(ply)
		if XP.SaveRecord then XP.SaveRecord(ply) end
	end
end)

local function ResolveAttacker(ent)
	if not IsValid(ent) then return end
	if ent:IsRagdoll() then ent = hg.RagdollOwner(ent) end
	if IsValid(ent) and ent:IsPlayer() then return ent end
end

local function WriteAppearance(ply)
	net.WriteString(ply:GetModel() or "")

	local skin = ply:GetSkin() or 0
	net.WriteUInt(math.Clamp(skin, 0, 255), 8)

	local bodygroups = {}
	local groups = ply:GetBodyGroups()
	for i = 1, #groups do
		local bg = groups[i]
		bodygroups[#bodygroups + 1] = {bg.id, ply:GetBodygroup(bg.id)}
	end
	net.WriteTable(bodygroups)

	local submats = {}
	local mats = ply:GetMaterials()
	for i = 1, #mats do
		local mat = ply:GetSubMaterial(i - 1)
		if mat and mat ~= "" then
			submats[#submats + 1] = {i - 1, mat}
		end
	end
	net.WriteTable(submats)
end

hook.Add("HomigradDamage", "hg_xp_track", function(victim, dmgInfo, hitgroup, ent, harm)
	if not IsValid(victim) then return end
	if victim:IsRagdoll() then victim = hg.RagdollOwner(victim) end
	if not IsValid(victim) or not victim:IsPlayer() then return end

	local attacker = ResolveAttacker(dmgInfo:GetAttacker())
	if not attacker then return end

	harm = harm or 0

	local t = track[victim]
	if not t then
		t = {}
		track[victim] = t
	end

	local rec = t[attacker]
	if not rec then
		rec = {harm = 0, head = 0, melee = false, dist = 0, time = 0}
		t[attacker] = rec
	end

	rec.harm = rec.harm + harm
	rec.time = CurTime()

	if hitgroup == HITGROUP_HEAD then rec.head = rec.head + harm end

	local inflictor = dmgInfo:GetInflictor()
	if dmgInfo:IsDamageType(DMG_CLUB) or (IsValid(inflictor) and (inflictor.ismelee or inflictor.ismelee2)) then
		rec.melee = true
	end

	local wep = IsValid(inflictor) and inflictor:IsWeapon() and inflictor
	if not IsValid(wep) then
		local aw = attacker:GetActiveWeapon()
		if IsValid(aw) then wep = aw end
	end

	local wepName = WeaponNameOf(wep)
	if wepName then rec.weaponName = wepName end

	if IsValid(attacker) and victim:GetShootPos() then
		rec.dist = attacker:GetShootPos():DistToSqr(victim:GetShootPos())
	end
end)

hook.Add("PlayerDeath", "hg_xp_kill", function(victim, inflictor, attacker)
	if not IsValid(victim) or not victim:IsPlayer() then return end

	local t = track[victim]
	track[victim] = nil

	local data = XP.GetData(victim)
	data.deaths = data.deaths + 1
	data.streak = 0
	SaveRow(victim)
	XP.Sync(victim)

	local killer, killerRec

	if t then
		for atk, rec in pairs(t) do
			if IsValid(atk) and atk ~= victim and rec.harm > (killerRec and killerRec.harm or 0) then
				killer, killerRec = atk, rec
			end
		end
	end

	if not IsValid(killer) then
		killer = ResolveAttacker(attacker)
		if killer == victim then killer = nil end
	end

	if not IsValid(killer) then
		net.Start(XP.Net.Death)
			net.WriteString("")
			net.WriteUInt(0, 16)
			net.WriteString("")
			net.WriteColor(Color(255, 255, 255))
			net.WriteString("")
			net.WriteUInt(0, 16)
		net.Send(victim)
		return
	end

	hook.Run("HG_KillCredited", killer, victim, killerRec) -- emotions (sv_emotion.lua)

	local kData = XP.GetData(killer)
	kData.kills = kData.kills + 1
	if killerRec and killerRec.head > killerRec.harm * 0.2 then
		kData.headshots = (kData.headshots or 0) + 1
	end
	do
		local wn = killerRec and killerRec.weaponName
		if not wn then
			local w = (IsValid(inflictor) and inflictor:IsWeapon() and inflictor) or killer:GetActiveWeapon()
			wn = WeaponNameOf(w)
		end
		if wn and wn ~= "" then
			kData.weapons = kData.weapons or {}
			kData.weapons[wn] = (tonumber(kData.weapons[wn]) or 0) + 1
		end
	end
	kData.streak = (kData.streak or 0) + 1
	if kData.streak > (kData.beststreak or 0) then kData.beststreak = kData.streak end

	local kLevel = XP.LevelForXP(kData.xp)
	local vLevel = XP.LevelForXP(data.xp)
	local victimName = NameOf(victim)
	local killerName = NameOf(killer)
	local vRankName, vRankColor = XP.GetRank(vLevel)

	local xp = Config.BaseKillXP
	local breakdown = {}

	local function addXP(label, amount)
		if amount <= 0 then return end
		xp = xp + amount
		breakdown[#breakdown + 1] = {label, amount}
	end

	local scale = 1 + math.Clamp((vLevel - kLevel) * Config.VictimLevelScale, -Config.VictimLevelScaleCap, Config.VictimLevelScaleCap)
	if scale ~= 1 then
		addXP("TARGET LEVEL", math.Round(Config.BaseKillXP * (scale - 1)))
	end

	if killerRec then
		if killerRec.head > killerRec.harm * 0.2 then addXP("HEADSHOT", Config.HeadshotBonus) end
		if killerRec.melee then addXP("MELEE KILL", Config.MeleeBonus) end
		if killerRec.dist > Config.LongshotDist * Config.LongshotDist then addXP("LONGSHOT", Config.LongshotBonus) end
	end

	local now = CurTime()

	if killer.XPLastKill and now - killer.XPLastKill <= Config.MultikillWindow then
		killer.XPChain = (killer.XPChain or 0) + 1
	else
		killer.XPChain = 1
	end

	killer.XPLastKill = now

	local chain = killer.XPChain

	if chain >= 2 then
		local bonusIdx = math.min(chain - 1, #Config.MultikillBonus)
		addXP("KILL BONUS", Config.MultikillBonus[bonusIdx])
	end

	if kData.streak > 0 and kData.streak % Config.StreakEvery == 0 then
		addXP(kData.streak .. " KILL STREAK", Config.StreakBonus)
	end

	if victim:IsBot() then
		xp = math.Round(xp * Config.BotKillXP)
	end

	local fracture = Config.FractureBaseKill

	if killerRec then
		if killerRec.head > killerRec.harm * 0.2 then fracture = fracture + Config.FractureHeadshot end
		if killerRec.melee then fracture = fracture + Config.FractureMelee end
		if killerRec.dist > Config.LongshotDist * Config.LongshotDist then fracture = fracture + Config.FractureLongshot end
	end

	if chain >= 2 then
		local fmIdx = math.min(chain - 1, #Config.FractureMultikillBonus)
		fracture = fracture + Config.FractureMultikillBonus[fmIdx]
	end

	if kData.streak > 0 and kData.streak % Config.StreakEvery == 0 then
		fracture = fracture + Config.FractureStreakBonus
	end

	if victim:IsBot() then
		fracture = math.Round(fracture * Config.FractureBotKill)
	end

	SaveRow(killer)
	XP.Sync(killer)

	-- the same sums once more, part by part, for the round's account (sv_xp_stats.lua)
	if XP.Note then
		local head = killerRec and killerRec.head > killerRec.harm * 0.2
		local far = killerRec and killerRec.dist > Config.LongshotDist * Config.LongshotDist
		local streak = kData.streak > 0 and kData.streak % Config.StreakEvery == 0
		local parts = {
			{ "kill", Config.BaseKillXP, Config.FractureBaseKill },
			{ "target", math.max(math.Round(Config.BaseKillXP * (scale - 1)), 0), 0 },
			{ "head", head and Config.HeadshotBonus or 0, head and Config.FractureHeadshot or 0 },
			{ "melee", killerRec and killerRec.melee and Config.MeleeBonus or 0, killerRec and killerRec.melee and Config.FractureMelee or 0 },
			{ "far", far and Config.LongshotBonus or 0, far and Config.FractureLongshot or 0 },
			{ "chain", chain >= 2 and Config.MultikillBonus[math.min(chain - 1, #Config.MultikillBonus)] or 0, chain >= 2 and Config.FractureMultikillBonus[math.min(chain - 1, #Config.FractureMultikillBonus)] or 0 },
			{ "streak", streak and Config.StreakBonus or 0, streak and Config.FractureStreakBonus or 0 },
		}
		local bot = victim:IsBot()
		local leftX, leftM = xp, fracture
		for i = #parts, 1, -1 do
			local p = parts[i]
			-- (bots pay half; whatever the rounding leaves goes on the kill itself)
			if bot then p[2], p[3] = math.floor(p[2] * Config.BotKillXP), math.floor(p[3] * Config.FractureBotKill) end
			if i == 1 then p[2], p[3] = leftX, leftM end
			leftX, leftM = leftX - p[2], leftM - p[3]
			if i == 1 or p[2] > 0 or p[3] > 0 then XP.Note(killer, p[1], p[2], p[3]) end
		end
	end

	XP.GiveXP(killer, xp)
	XP.GiveFracture(killer, fracture)

	if t and killerRec then
		for atk, rec in pairs(t) do
			if IsValid(atk) and atk ~= killer and atk ~= victim and rec.harm >= killerRec.harm * Config.AssistFraction then
				if XP.Note then XP.Note(atk, "assist", Config.AssistXP, Config.FractureAssist) end
				XP.GiveXP(atk, Config.AssistXP)
				XP.GiveFracture(atk, Config.FractureAssist)
				hook.Run("HG_AssistCredited", atk, victim)

				net.Start(XP.Net.Assist)
					net.WriteString(victimName)
					net.WriteUInt(Config.AssistXP, 16)
				net.Send(atk)
			end
		end
	end

	net.Start(XP.Net.Kill)
		net.WriteString(victimName)
		net.WriteUInt(vLevel, 16)
		net.WriteUInt(xp, 17)
		net.WriteTable(breakdown)
		net.WriteUInt(kData.streak, 16)
		net.WriteUInt(chain, 8)
		net.WriteUInt(kData.kills, 32)
		net.WriteString(vRankName)
		net.WriteColor(vRankColor)
		WriteAppearance(victim)
		net.WriteUInt(math.max(fracture, 0), 32)
	net.Send(killer)

	local rankName, rankColor = XP.GetRank(kLevel)

	local weaponName = (killerRec and killerRec.weaponName) or "Unknown"

	if weaponName == "Unknown" then
		local inf = IsValid(inflictor) and inflictor or nil
		if IsValid(inf) and inf:IsWeapon() then
			weaponName = WeaponNameOf(inf) or "Unknown"
		else
			local aw = (IsValid(attacker) and attacker.GetActiveWeapon and attacker:GetActiveWeapon()) or (IsValid(killer) and killer:GetActiveWeapon())
			if IsValid(aw) then
				weaponName = WeaponNameOf(aw) or "Unknown"
			elseif IsValid(inf) then
				weaponName = string.NiceName(inf:GetClass())
			end
		end
	end

	local distMeters = 0
	if IsValid(killer) and IsValid(victim) then
		distMeters = math.Round(killer:GetPos():Distance(victim:GetPos()) / 39.37)
	end

	net.Start(XP.Net.Death)
		net.WriteString(killerName)
		net.WriteUInt(kLevel, 16)
		net.WriteString(rankName)
		net.WriteColor(rankColor)
		net.WriteString(weaponName or "Unknown")
		net.WriteUInt(math.Clamp(distMeters, 0, 65535), 16)
	net.Send(victim)

	killer:AddFrags(1)
	victim:AddDeaths(1)

	hook.Run("HG_XPKill", killer, victim, xp)
end)

hook.Add("HG_PlayerSay", "hg_xp_chat", function(ply, txtTbl, txt)
	local cmd = string.Trim(string.lower(txt or ""))

	if cmd == "!xp" or cmd == "!stats" or cmd == "!level" or cmd == "!rank" then
		if istable(txtTbl) then txtTbl[1] = "" end
		ply:ConCommand("hg_xp")
	end
end)

local function FindPlayerByRef(ref)
	if not isstring(ref) or ref == "" then return end

	ref = string.lower(ref)
	local found

	for _, ply in player.Iterator() do
		local name = string.lower(NameOf(ply))
		local nick = string.lower(ply:Nick())

		if name == ref or nick == ref then
			return ply
		elseif not found and (string.find(name, ref, 1, true) or string.find(nick, ref, 1, true)) then
			found = ply
		end
	end

	return found
end

-- Owner's admin log (lua/homigrad/adminlog/sv_adminlog.lua): every stat edit is
-- recorded as old -> new so it can be reviewed and reverted. Never lets a
-- logging problem stop the edit itself.
local function AdminLogSnap(target)
	local AL = hg and hg.AdminLog
	if not (AL and AL.StatSnapshot) then return end
	local ok, snap = xpcall(AL.StatSnapshot, ErrorNoHaltWithStack, target)
	return ok and snap or nil
end

local function AdminLogStats(admin, target, before, after, source, label, note)
	local AL = hg and hg.AdminLog
	if not (before and after and AL and AL.StatEdit) then return end
	xpcall(AL.StatEdit, ErrorNoHaltWithStack, admin, target, before, after, source, label, note)
end

local function IsAdmin(ply)
	return not IsValid(ply) or ply:IsAdmin() or ply:IsSuperAdmin()
end

local function AdminTarget(ply, arg, silent)
	if not IsAdmin(ply) then return end

	local target = FindPlayerByRef(arg)
	if not IsValid(target) then
		if IsValid(ply) then ply:ChatPrint("[XP] Player not found.") end
		return
	end

	return target
end

concommand.Add("hg_xp_give", function(ply, cmd, args)
	local target = AdminTarget(ply, args[1])
	if not target then return end

	local amount = tonumber(args[2] or "")
	if not amount then
		if IsValid(ply) then ply:ChatPrint("[XP] Usage: hg_xp_give <player> <amount>") end
		return
	end

	local logBefore = AdminLogSnap(target)
	XP.GiveXP(target, math.floor(amount), true, true)
	AdminLogStats(ply, target, logBefore, AdminLogSnap(target), "console hg_xp_give", "gave " .. math.floor(amount) .. " XP")

	local msg = "[XP] Gave " .. amount .. " XP to " .. NameOf(target)
	if IsValid(ply) then ply:ChatPrint(msg) end
	print(msg)
end, nil, "Give XP to a player (admin)")

concommand.Add("hg_xp_setxp", function(ply, cmd, args)
	local target = AdminTarget(ply, args[1])
	if not target then return end

	local amount = tonumber(args[2] or "")
	if not amount or amount < 0 then
		if IsValid(ply) then ply:ChatPrint("[XP] Usage: hg_xp_setxp <player> <xp>") end
		return
	end

	local logBefore = AdminLogSnap(target)
	local data = XP.GetData(target)
	data.xp = math.floor(amount)
	local rewarded = tonumber(data.rewardedlevel) or 0
	data.rewardedlevel = math.max(rewarded, XP.LevelForXP(data.xp))
	SaveRow(target)
	XP.Sync(target)
	AdminLogStats(ply, target, logBefore, AdminLogSnap(target), "console hg_xp_setxp", "set XP")
	target:ChatPrint("[XP] Your XP was set to " .. data.xp .. " by an admin")

	local msg = "[XP] Set " .. NameOf(target) .. "'s XP to " .. data.xp
	if IsValid(ply) then ply:ChatPrint(msg) end
	print(msg)
end)

concommand.Add("hg_xp_reset", function(ply, cmd, args)
	local target = AdminTarget(ply, args[1])
	if not target then return end

	local logBefore = AdminLogSnap(target)
	local data = XP.GetData(target)
	data.xp = 0
	data.kills = 0
	data.deaths = 0
	data.streak = 0
	data.beststreak = 0
	data.fracture = 0
	data.rewardedlevel = 1
	data.headshots = 0
	data.weapons = {}
	data.discoveries = 0
	data.more = {}
	SaveRow(target)
	if XP.SaveRecord then XP.SaveRecord(target) end
	XP.Sync(target)
	AdminLogStats(ply, target, logBefore, AdminLogSnap(target), "console hg_xp_reset", "wiped XP profile")
	target:ChatPrint("[XP] Your XP profile was wiped by an admin")

	local msg = "[XP] Reset " .. NameOf(target) .. "'s record"
	if IsValid(ply) then ply:ChatPrint(msg) end
	print(msg)
end)

concommand.Add("hg_xp_stats", function(ply, cmd, args)
	local target = ply

	if args[1] and IsValid(ply) and ply:IsAdmin() then
		target = FindPlayerByRef(args[1]) or ply
	end

	if not IsValid(target) then return end

	local data = XP.GetData(target)
	local level, into, need = XP.LevelForXP(data.xp)
	local rankName = XP.GetRank(level)

	local lines = {
		"[XP] " .. NameOf(target) .. " - Level " .. level .. " " .. rankName,
		"[XP] XP: " .. data.xp .. " (" .. into .. "/" .. (need > 0 and need or "MAX") .. ")",
		"[XP] Kills: " .. data.kills .. " | Deaths: " .. data.deaths .. " | K/D: " .. string.format("%.2f", data.kills / math.max(data.deaths, 1)),
		"[XP] Streak: " .. data.streak .. " | Best streak: " .. data.beststreak,
		"[XP] Fracture$: " .. (data.fracture or 0),
	}

	for _, line in ipairs(lines) do
		if IsValid(ply) then ply:ChatPrint(line) else print(line) end
	end
end)

util.AddNetworkString("HG_XPAdminRequest")
util.AddNetworkString("HG_XPAdminSend")
util.AddNetworkString("HG_XPAdminKarma")
util.AddNetworkString("HG_XPAdminSave")
util.AddNetworkString("HG_XPAdminSaveResult")

local ADMIN_CHUNK = 15
local ADMIN_MAX_STAT = 2147483647

local function adminNumber(value, fallback, whole, minimum)
	if isstring(value) then value = value:gsub(",", ""):gsub("%s+", "") end

	local number = tonumber(value)
	if number == nil then number = tonumber(fallback) or 0 end
	if whole then number = math.floor(number) end
	if minimum then number = math.max(number, minimum) end

	return number
end

local function findOnlineBySteamID(steamid)
	for _, ply in player.Iterator() do
		if not ply:IsBot() and ply:SteamID64() == steamid then return ply end
	end
end

local function buildAdminRows()
	local rows = {}
	local seen = {}
	local stored = sql.Query("SELECT steamid, name, xp, kills, deaths, beststreak, fracture FROM hg_xp;") or {}
	local storedByID = {}

	for _, row in ipairs(stored) do
		storedByID[tostring(row.steamid)] = row
	end

	for _, ply in player.Iterator() do
		if not ply:IsBot() then
			local steamid = ply:SteamID64()
			local data = XP.GetData(ply)

			seen[steamid] = true
			rows[#rows + 1] = {
				steamid = steamid,
				name = NameOf(ply),
				active = true,
				xp = tonumber(data.xp) or 0,
				kills = tonumber(data.kills) or 0,
				deaths = tonumber(data.deaths) or 0,
				beststreak = tonumber(data.beststreak) or 0,
				fracture = tonumber(data.fracture) or 0,
				karma = math.Round(ply.Karma or 100),
			}
		end
	end

	for steamid, row in pairs(storedByID) do
		if not seen[steamid] and not steamid:find("^BOT_") then
			local name = tostring(row.name or "")

			rows[#rows + 1] = {
				steamid = steamid,
				name = name ~= "" and name or "Unknown",
				active = false,
				xp = tonumber(row.xp) or 0,
				kills = tonumber(row.kills) or 0,
				deaths = tonumber(row.deaths) or 0,
				beststreak = tonumber(row.beststreak) or 0,
				fracture = tonumber(row.fracture) or 0,
			}
		end
	end

	table.sort(rows, function(a, b)
		if a.active ~= b.active then return a.active end
		return a.name:lower() < b.name:lower()
	end)

	return rows
end

local function sendAdminRows(ply)
	if not IsAdmin(ply) then return end

	local rows = buildAdminRows()
	local total = #rows
	local chunks = math.max(1, math.ceil(total / ADMIN_CHUNK))

	for index = 1, chunks do
		local part = {}

		for i = (index - 1) * ADMIN_CHUNK + 1, math.min(index * ADMIN_CHUNK, total) do
			part[#part + 1] = rows[i]
		end

		net.Start("HG_XPAdminSend")
			net.WriteUInt(total, 16)
			net.WriteUInt(chunks, 16)
			net.WriteUInt(index, 16)
			net.WriteString(util.TableToJSON(part))
		net.Send(ply)
	end

	return rows
end

local KARMA_CHUNK = 300

-- Karma lives in the MySQL zb_guilt table (see libraries/guilt/sv_guilt.lua),
-- not in hg_xp, so offline karma is looked up separately and pushed to the
-- already open menu instead of delaying the row list.
local function sendOfflineKarma(ply, rows)
	if not IsValid(ply) then return end
	if not (mysql and mysql.Select and mysql.IsConnected and mysql:IsConnected()) then return end

	local offline = {}

	for _, row in ipairs(rows) do
		if not row.active and isstring(row.steamid) and row.steamid:find("^%d+$") then
			offline[#offline + 1] = row.steamid
		end
	end

	if #offline == 0 then return end

	for i = 1, #offline, KARMA_CHUNK do
		local ids = {}

		for j = i, math.min(i + KARMA_CHUNK - 1, #offline) do
			ids[#ids + 1] = offline[j]
		end

		local query = mysql:Select("zb_guilt")
			query:Select("steamid")
			query:Select("value")
			query:WhereIn("steamid", ids)
			query:Callback(function(result)
				if not istable(result) or not IsValid(ply) then return end

				local karma = {}

				for _, karmaRow in ipairs(result) do
					local id = tostring(karmaRow.steamid or "")
					local value = tonumber(karmaRow.value)

					if id ~= "" and value then karma[id] = value end
				end

				if next(karma) == nil then return end

				net.Start("HG_XPAdminKarma")
					net.WriteString(util.TableToJSON(karma))
				net.Send(ply)
			end)
		query:Execute()
	end
end

local function pushAdminRows(ply)
	local rows = sendAdminRows(ply)
	if rows then sendOfflineKarma(ply, rows) end
end

local function sendAdminResult(ply, ok, message)
	if not IsValid(ply) then return end

	net.Start("HG_XPAdminSaveResult")
		net.WriteBool(ok)
		net.WriteString(message or "")
	net.Send(ply)
end

net.Receive("HG_XPAdminRequest", function(_, ply)
	pushAdminRows(ply)
end)

net.Receive("HG_XPAdminSave", function(_, ply)
	if not IsAdmin(ply) then
		sendAdminResult(ply, false, "Access denied")
		return
	end

	local steamid = net.ReadString()
	local incoming = net.ReadTable()

	if not isstring(steamid) or steamid == "" or not istable(incoming) then
		sendAdminResult(ply, false, "Invalid database entry data")
		return
	end

	local target = findOnlineBySteamID(steamid)
	local current
	local logBefore = AdminLogSnap(IsValid(target) and target or steamid)

	if IsValid(target) then
		current = XP.GetData(target)
	else
		current = sql.QueryRow("SELECT xp, kills, deaths, beststreak, fracture, rewardedlevel FROM hg_xp WHERE steamid = " .. sql.SQLStr(steamid) .. ";") or blankData()
	end

	local currentXP = tonumber(current.xp) or 0
	local currentLevel = XP.LevelForXP(currentXP)
	local currentRewarded = tonumber(current.rewardedlevel) or 0
	local level = math.Clamp(adminNumber(incoming.level, currentLevel, true, 1), 1, XP.Config.MaxLevel)

	local xp
	if level ~= currentLevel then
		xp = XP.TotalXPForLevel(level)
	else
		xp = adminNumber(incoming.xp, currentXP, true, 0)
	end

	local kills = adminNumber(incoming.kills, current.kills, true, 0)
	local deaths = adminNumber(incoming.deaths, current.deaths, true, 0)
	local beststreak = adminNumber(incoming.beststreak, current.beststreak, true, 0)
	local fracture = adminNumber(incoming.fracture, current.fracture, true, 0)
	local name = tostring(incoming.name or ""):sub(1, 64)
	if name == "" then name = IsValid(target) and NameOf(target) or "Unknown" end

	-- karma is optional: only present when the admin actually typed a value
	local karma
	if incoming.karma ~= nil and tostring(incoming.karma) ~= "" then
		local currentKarma = IsValid(target) and tonumber(target.Karma) or 100
		karma = math.Clamp(adminNumber(incoming.karma, currentKarma or 100, false, 0), 0, (zb and zb.MaxKarma) or 120)
	end

	xp = math.min(xp, ADMIN_MAX_STAT)
	kills = math.min(kills, ADMIN_MAX_STAT)
	deaths = math.min(deaths, ADMIN_MAX_STAT)
	beststreak = math.min(beststreak, ADMIN_MAX_STAT)
	fracture = math.min(fracture, ADMIN_MAX_STAT)
	local rewardedlevel = math.max(currentRewarded, XP.LevelForXP(xp))

	if IsValid(target) then
		local data = XP.GetData(target)
		data.xp = xp
		data.kills = kills
		data.deaths = deaths
		data.beststreak = beststreak
		data.fracture = fracture
		data.rewardedlevel = rewardedlevel
		SaveRow(target)
		XP.Sync(target)

		if karma then
			target.Karma = karma
			target:SetNetVar("Karma", karma)

			-- writes the zb_guilt row (MySQL) and its cache
			if target.guilt_SetValue then
				pcall(target.guilt_SetValue, target, karma)
			end
		end

		target:ChatPrint("[XP] Your XP profile was updated by an admin.")
	else
		sql.Query("INSERT OR IGNORE INTO hg_xp (steamid, name, xp, kills, deaths, beststreak, fracture, rewardedlevel) VALUES (" .. sql.SQLStr(steamid) .. ", '', 0, 0, 0, 0, 0, 0);")
		sql.Query("UPDATE hg_xp SET name = " .. sql.SQLStr(name) .. ", xp = " .. xp .. ", kills = " .. kills .. ", deaths = " .. deaths .. ", beststreak = " .. beststreak .. ", fracture = " .. fracture .. ", rewardedlevel = " .. rewardedlevel .. " WHERE steamid = " .. sql.SQLStr(steamid) .. ";")

		if karma and mysql and mysql.RawQuery and mysql.IsConnected and mysql:IsConnected() then
			local id = mysql:Escape(steamid)
			local targetName = mysql:Escape(name)

			-- zb_guilt is where karma lives; upsert so offline players without a
			-- row yet can be edited too
			mysql:RawQuery("INSERT INTO `zb_guilt` (`steamid`, `steam_name`, `value`) VALUES ('" .. id .. "', '" .. targetName .. "', " .. karma .. ") ON DUPLICATE KEY UPDATE `value` = " .. karma .. ";")
		end
	end

	-- offline karma goes straight to MySQL and its old value isn't known here
	local karmaNote = (karma and not IsValid(target)) and ("karma set to " .. karma .. " (player offline, previous value unknown, not revertable)") or nil
	AdminLogStats(ply, IsValid(target) and target or steamid, logBefore, AdminLogSnap(IsValid(target) and target or steamid), "stats editor", "edited stats", karmaNote)

	sendAdminResult(ply, true, "Saved database entry for " .. name)

	timer.Simple(0.2, function()
		if IsValid(ply) then pushAdminRows(ply) end
	end)
end)

-- ---------------------------------------------------------------------------
-- Admin log support: read / write the admin-editable stats of a player by
-- entity or SteamID64, online or offline, so the owner's log menu can show a
-- stat edit as old -> new and put the old values back (Revert).
-- ---------------------------------------------------------------------------
local SNAP_FIELDS = {"xp", "kills", "deaths", "beststreak", "fracture", "rewardedlevel", "headshots", "discoveries"}

-- the per-weapon kill table as deterministic text (sorted [[name, kills], ...])
local function weaponsKey(weapons)
	local list = {}
	for name, n in pairs(istable(weapons) and weapons or {}) do
		list[#list + 1] = {tostring(name), math.max(math.floor(tonumber(n) or 0), 0)}
	end
	table.sort(list, function(a, b) return a[1] < b[1] end)
	return util.TableToJSON(list) or "[]"
end

local function weaponsFromKey(key)
	local out = {}
	local list = isstring(key) and util.JSONToTable(key)
	if istable(list) then
		for _, pair in ipairs(list) do
			if istable(pair) and isstring(pair[1]) then
				out[pair[1]] = math.max(math.floor(tonumber(pair[2]) or 0), 0)
			end
		end
	end
	return out
end

function XP.AdminSnapshot(who)
	local target = (IsEntity(who) and IsValid(who) and who:IsPlayer()) and who or nil
	local src

	if target then
		src = XP.GetData(target)
	else
		local steamid = tostring(who or "")
		target = findOnlineBySteamID(steamid)
		if IsValid(target) then
			src = XP.GetData(target)
		elseif steamid:find("^%d+$") then
			src = sql.QueryRow("SELECT xp, kills, deaths, beststreak, fracture, rewardedlevel, headshots, weapons, discoveries FROM hg_xp WHERE steamid = " .. sql.SQLStr(steamid) .. ";")
			if src then
				local weapons = (isstring(src.weapons) and src.weapons ~= "" and src.weapons ~= "NULL") and util.JSONToTable(src.weapons) or nil
				src.weapons = istable(weapons) and weapons or {}
			else
				src = blankData() -- no row yet: an edit creates one starting from zero
			end
		else
			return nil
		end
	end

	local snap = {}
	for _, field in ipairs(SNAP_FIELDS) do
		snap[field] = math.floor(tonumber(src[field]) or 0)
	end
	snap.weapons = weaponsKey(src.weapons)
	return snap
end

-- values: field -> number (plus optional "weapons" in the AdminSnapshot text form)
function XP.AdminRestore(steamid, values)
	if not isstring(steamid) or not steamid:find("^%d+$") or not istable(values) then
		return false, "invalid player"
	end

	local clean = {}
	for _, field in ipairs(SNAP_FIELDS) do
		if values[field] ~= nil then
			local minimum = field == "rewardedlevel" and -1 or 0
			clean[field] = math.Clamp(math.floor(tonumber(values[field]) or 0), minimum, ADMIN_MAX_STAT)
		end
	end
	local weapons = isstring(values.weapons) and weaponsFromKey(values.weapons) or nil
	if next(clean) == nil and not weapons then return true end

	local target = findOnlineBySteamID(steamid)
	if IsValid(target) then
		local data = XP.GetData(target)
		for field, value in pairs(clean) do data[field] = value end
		if weapons then data.weapons = weapons end
		SaveRow(target)
		XP.Sync(target)
		target:ChatPrint("[XP] Your XP profile was restored by an admin.")
		return true
	end

	sql.Query("INSERT OR IGNORE INTO hg_xp (steamid, name, xp, kills, deaths, beststreak, fracture, rewardedlevel) VALUES (" .. sql.SQLStr(steamid) .. ", '', 0, 0, 0, 0, 0, 0);")
	local sets = {}
	for field, value in pairs(clean) do sets[#sets + 1] = field .. " = " .. value end -- field is from SNAP_FIELDS, value an integer
	if weapons then sets[#sets + 1] = "weapons = " .. sql.SQLStr(util.TableToJSON(weapons) or "") end
	if sql.Query("UPDATE hg_xp SET " .. table.concat(sets, ", ") .. " WHERE steamid = " .. sql.SQLStr(steamid) .. ";") == false then
		return false, tostring(sql.LastError())
	end
	return true
end
