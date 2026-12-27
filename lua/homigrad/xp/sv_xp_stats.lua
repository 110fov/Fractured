XP = XP or {}

-- The longer record behind "Your stats" in the skill tree: rounds, wins per role,
-- best and last round, time played... Kept as JSON in hg_xp.stats, held in memory
-- (XP.GetData(ply).more) and written at the end of a round, on leaving, and every
-- few minutes. A player only gets it sent when they open the page.

util.AddNetworkString("hg_xp_record")
util.AddNetworkString("hg_xp_round")

local TICK = 5
local roles = {}         -- ply -> what they are this round
local kills, died = {}, {} -- ply -> this round
local winners, side = {}, nil
local endedAt = 0
local book = {}          -- ply -> what this round has paid them and for what (XP.Note)
local KEEP = 12          -- rounds that are remembered

local function More(ply)
	if not IsValid(ply) or not ply:IsPlayer() or ply:IsBot() then return end
	local data = XP.GetData(ply)
	if not istable(data.more) then data.more = {} end
	local m = data.more
	m.since = m.since or os.time() -- nothing in here was counted before this
	m.wins = istable(m.wins) and m.wins or {}
	m.played = istable(m.played) and m.played or {}
	return m
end

local function Add(m, key, n) m[key] = (tonumber(m[key]) or 0) + (n or 1) end

local function RoundOn() return zb ~= nil and zb.ROUND_STATE == 1 end
local function ModeName()
	if not CurrentRound then return "" end
	local mode = CurrentRound()
	return istable(mode) and tostring(mode.PrintName or mode.name or "") or ""
end
local function IsHomicide(mode)
	for _ = 1, 8 do
		if not istable(mode) then return false end
		if mode.name == "hmcd" then return true end
		local up = mode.base and zb.modes[mode.base] or mode.BaseClass
		if up == mode then return false end
		mode = up
	end
	return false
end

local function RoleOf(ply)
	if ply.isTraitor then return "traitor" end
	if ply.isGunner then return "hero" end
	if ply.isPolice then return "police" end
	if ply.hnsSeeker then return "seeker" end
	local mode = CurrentRound and CurrentRound()
	if istable(mode) and mode.name == "hideandseek" then return "hider" end
	return IsHomicide(mode) and "innocent" or "fighter"
end

local function Note(ply)
	if RoundOn() and not ply:IsBot() and ply:Team() ~= TEAM_SPECTATOR then roles[ply] = RoleOf(ply) end
end

-- Every bit of XP and fracture$ earned in a round is written down with the reason:
-- { key, times, xp, money }. Called just before it is paid (sv_xp.lua)
local function Page(ply)
	local e = book[ply]
	if not e then
		e = { xp = 0, money = 0, from = tonumber(XP.GetData(ply).xp) or 0, rows = {} }
		book[ply] = e
	end
	return e
end
function XP.Note(ply, key, xp, money)
	if not More(ply) or not zb or zb.ROUND_STATE ~= 1 and zb.ROUND_STATE ~= 3 then return end
	local e = Page(ply)
	xp, money = math.floor(tonumber(xp) or 0), math.floor(tonumber(money) or 0)
	e.xp, e.money = e.xp + xp, e.money + money
	for _, row in ipairs(e.rows) do
		if row[1] == key then
			row[2], row[3], row[4] = row[2] + 1, row[3] + xp, row[4] + money
			return
		end
	end
	e.rows[#e.rows + 1] = { key, 1, xp, money }
end
-- a round still going on is nobody's business until you are out of it
local function MaySee(ply) return not RoundOn() or not ply:Alive() or ply:Team() == TEAM_SPECTATOR end

local function Save(ply)
	if not IsValid(ply) or ply:IsBot() then return end
	local data = XP.Data[ply:SteamID64()]
	if not data or not istable(data.more) then return end
	sql.Query("UPDATE hg_xp SET stats = " .. sql.SQLStr(util.TableToJSON(data.more)) .. " WHERE steamid = " .. sql.SQLStr(ply:SteamID64()) .. ";")
end
XP.SaveRecord = Save

local function SaveAll()
	sql.Begin()
	for _, ply in player.Iterator() do Save(ply) end
	sql.Commit()
end

local last, sinceSave = SysTime(), 0
timer.Create("hg_xp_record", TICK, 0, function()
	local now = SysTime()
	local spent = math.min(now - last, TICK * 3)
	last = now
	for _, ply in player.Iterator() do
		local m = More(ply)
		if m then
			Add(m, "time", spent)
			if ply:Alive() then Note(ply) end
		end
	end
	sinceSave = sinceSave + spent
	if sinceSave > 300 then sinceSave = 0 SaveAll() end
end)

hook.Add("ZB_StartRound", "hg_xp_record", function()
	roles, kills, died, winners, side, book = {}, {}, {}, {}, nil, {}
end)

-- sv_xp decides who a kill belongs to
hook.Add("HG_KillCredited", "hg_xp_record", function(killer, victim, rec)
	local m = More(killer)
	if not m then return end
	Note(killer)
	if RoundOn() then kills[killer] = (kills[killer] or 0) + 1 end
	if rec and rec.melee then Add(m, "melee") end
	if IsValid(victim) then
		m.far = math.max(tonumber(m.far) or 0, math.Round(killer:GetPos():Distance(victim:GetPos()) / 39.37))
	end
end)
hook.Add("HG_AssistCredited", "hg_xp_record", function(ply)
	local m = More(ply)
	if m then Add(m, "assists") end
end)
hook.Add("PlayerDeath", "hg_xp_record", function(ply, _, attacker)
	local m = More(ply)
	if not m then return end
	Note(ply)
	if RoundOn() then died[ply] = true end
	if attacker == ply then Add(m, "suicides") end
end)

-- who won: homicide says which side, the other modes pay their winners
hook.Add("ZB_TraitorWinOrNot", "hg_xp_record", function(_, winner) side = winner end)
local function WrapPay()
	local meta = FindMetaTable("Player")
	if not meta.GiveExp or XP.PayWrapped then return end
	XP.PayWrapped = true
	local old = meta.GiveExp
	function meta:GiveExp(n, ...)
		if XP.OnRoundPay and zb and zb.ROUND_STATE == 3 and (tonumber(n) or 0) > 0 then XP.OnRoundPay(self) end
		return old(self, n, ...)
	end
end
function XP.OnRoundPay(ply)
	if endedAt == 0 or CurTime() - endedAt > 4 then winners[ply] = true return end
	-- paid after the end (deathmatch pays the last one standing, and also whoever hurt most)
	local m = roles[ply] and ply:Alive() and not winners[ply] and More(ply)
	if not m then return end
	winners[ply] = true
	Add(m.wins, roles[ply])
	Save(ply)
end
hook.Add("InitPostEntity", "hg_xp_record", WrapPay)
WrapPay()

hook.Add("ZB_EndRound", "hg_xp_record", function()
	endedAt = CurTime()
	local mode = ModeName()
	for _, ply in player.Iterator() do
		local role = roles[ply]
		local m = role and More(ply)
		if m then
			local n = kills[ply] or 0
			Add(m, "rounds")
			Add(m.played, role)
			if not died[ply] and ply:Alive() then Add(m, "survived") end
			if side == 0 and (role == "innocent" or role == "hero" or role == "police") or side == 1 and role == "traitor" then winners[ply] = true end
			if winners[ply] then Add(m.wins, role) end
			m.last = { kills = n, mode = mode, role = role, won = winners[ply] or nil, died = died[ply] or nil }
			-- the account of this round goes on top of the pile. Anything still paid after
			-- the end goes onto the same page
			local e = Page(ply)
			e.mode, e.role, e.won, e.kills, e.at = mode, role, winners[ply] or nil, n, os.time()
			m.paid = istable(m.paid) and m.paid or {}
			table.insert(m.paid, 1, e)
			for i = #m.paid, KEEP + 1, -1 do m.paid[i] = nil end
			timer.Simple(0.5, function()
				if not IsValid(ply) then return end
				net.Start("hg_xp_round")
					net.WriteTable(e)
				net.Send(ply)
			end)
			if n > 0 and n > (istable(m.best) and tonumber(m.best.kills) or 0) then
				m.best = { kills = n, mode = mode, role = role, at = os.time() }
			end
		end
	end
	SaveAll()
	kills, died = {}, {}
	timer.Simple(5, function() roles, winners, side, endedAt = {}, {}, nil, 0 end)
end)

hook.Add("PlayerDisconnected", "hg_xp_record", function(ply)
	roles[ply], kills[ply], died[ply], winners[ply], book[ply] = nil, nil, nil, nil, nil
end)

net.Receive("hg_xp_record", function(_, ply)
	if (ply.hgRecordAt or 0) > CurTime() then return end
	ply.hgRecordAt = CurTime() + 1
	local m = More(ply)
	if not m then return end
	local top = {}
	for name, n in pairs(XP.GetData(ply).weapons or {}) do top[#top + 1] = { tostring(name), tonumber(n) or 0 } end
	table.sort(top, function(a, b) return a[2] > b[2] end)
	for i = #top, 6, -1 do top[i] = nil end
	net.Start("hg_xp_record")
		net.WriteTable({
			since = m.since, time = m.time, rounds = m.rounds, survived = m.survived, melee = m.melee, assists = m.assists,
			suicides = m.suicides, far = m.far, wins = m.wins, played = m.played, last = m.last, best = m.best,
			now = RoundOn() and roles[ply] and MaySee(ply) and (kills[ply] or 0) or nil, top = top,
			paid = m.paid, live = RoundOn() and roles[ply] and MaySee(ply) and Page(ply) or nil, hidden = RoundOn() and not MaySee(ply) or nil,
		})
	net.Send(ply)
end)