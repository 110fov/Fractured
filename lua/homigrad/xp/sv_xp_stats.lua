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
local owed = {}          -- ply -> { xp, money } written down but not paid yet
local again = {}         -- killer -> victim -> how often this round
local helped = {}        -- ply -> who they have treated this round
local busy, seen = {}, {} -- ply -> seconds alive and doing something; where they were and looked
local Config = XP.Config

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

---------------------------------------------------------------------------
-- paying
---------------------------------------------------------------------------
-- In homicide nothing is paid before the round is over: XP for one kill and none for the
-- next would tell you who the traitor was. Everywhere else it comes at once.
local function Held() return RoundOn() and IsHomicide(CurrentRound and CurrentRound()) end

function XP.PayOwed(ply, silent)
	local o = owed[ply]
	owed[ply] = nil
	if not o or not IsValid(ply) then return end
	if o[1] > 0 then XP.GiveXP(ply, o[1], silent) end
	if o[2] > 0 then XP.GiveFracture(ply, o[2]) end
end

-- key: what for (the names are in cl_xp_rounds.lua)
function XP.Pay(ply, key, xp, money)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	xp, money = math.floor(tonumber(xp) or 0), math.floor(tonumber(money) or 0)
	XP.Note(ply, key, xp, money)
	if xp <= 0 and money <= 0 then return end
	local o = owed[ply]
	if o then o[1], o[2] = o[1] + xp, o[2] + money return end
	owed[ply] = { xp, money }
	-- (all that one thing pays arrives together)
	if not Held() then timer.Simple(0, function() if not Held() then XP.PayOwed(ply) end end) end
end

---------------------------------------------------------------------------
-- what a kill is worth
---------------------------------------------------------------------------
-- the same rules karma goes by (sv_guilt.lua, sv_karma_rules.lua): where a kill costs karma it
-- does not pay either
function XP.WrongKill(killer, victim)
	local mode = CurrentRound and CurrentRound()
	if not istable(mode) or mode.GuiltDisabled then return false end
	local one, other = killer.isTraitor == true, victim.isTraitor == true
	if IsHomicide(mode) then
		if one ~= other then return false end
		if one then return zb.KarmaMates ~= nil and zb.KarmaMates(killer, victim) end
	elseif killer:Team() ~= victim:Team() then
		return false
	end
	return not (zb.KarmaFair and zb.KarmaFair(killer, victim))
end

function XP.StoppedTraitor(killer, victim)
	return victim.isTraitor == true and not killer.isTraitor and IsHomicide(CurrentRound and CurrentRound())
end

function XP.AgainShare(killer, victim)
	if not RoundOn() then return 1 end
	local a = again[killer] or {}
	again[killer] = a
	a[victim] = (a[victim] or 0) + 1
	return Config.AgainShare[math.min(a[victim], #Config.AgainShare)]
end

---------------------------------------------------------------------------
-- other things than killing
---------------------------------------------------------------------------
-- somebody was bandaged, tied off or got their heart back. Once a round for every patient
function XP.Helped(ply, ent, sure)
	if not IsValid(ply) or not ply:IsPlayer() or not IsValid(ent) or not RoundOn() then return end
	local org = ent.organism
	local who = ent:IsPlayer() and ent or hg.RagdollOwner(ent) or org and org.owner
	if not IsValid(who) or not who:IsPlayer() or who == ply or not who:Alive() then return end
	if not sure and not (org and ((org.bleed or 0) > 0.05 or (org.avgpain or 0) > 10 or org.otrub or org.heartstop)) then return end
	-- (not for patching up whoever you cut open yourself)
	local hurt = XP.track and XP.track[who] and XP.track[who][ply]
	if hurt and hurt.harm > 0.5 then return end
	local h = helped[ply] or { n = 0 }
	helped[ply] = h
	if h[who] or h.n >= Config.HelpMax then return end
	h[who], h.n = true, h.n + 1
	XP.Pay(ply, "help", Config.HelpXP, Config.HelpMoney)
end

hook.Add("HG_WeaponDiscovered", "hg_xp_record", function(ply)
	XP.Pay(ply, "discover", Config.DiscoverXP, Config.DiscoverMoney)
end)
hook.Add("HG_AchievementDone", "hg_xp_record", function(ply, key)
	local m = More(ply)
	if not m then return end
	m.ach = istable(m.ach) and m.ach or {}
	if m.ach[key] then return end
	m.ach[key] = true
	XP.Pay(ply, "achieve", Config.AchievementXP, Config.AchievementMoney)
end)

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
	local on, t = RoundOn(), CurTime()
	last = now
	for _, ply in player.Iterator() do
		local m = More(ply)
		if m then
			Add(m, "time", spent)
			if ply:Alive() then
				Note(ply)
				-- standing in a corner does not count as playing
				if on and roles[ply] then
					local s = seen[ply]
					local pos, eye = ply:GetPos(), ply:EyeAngles()
					if not s then
						seen[ply] = { pos, eye, t }
					elseif s[1]:DistToSqr(pos) > 400 or math.abs(math.AngleDifference(s[2].y, eye.y)) > 3 or math.abs(s[2].p - eye.p) > 3 then
						s[1], s[2], s[3] = pos, eye, t
					end
					if t - seen[ply][3] < 45 then busy[ply] = (busy[ply] or 0) + spent end
				end
			end
		end
	end
	sinceSave = sinceSave + spent
	if sinceSave > 300 then sinceSave = 0 SaveAll() end
end)

hook.Add("ZB_StartRound", "hg_xp_record", function()
	for ply in pairs(owed) do XP.PayOwed(ply) end
	roles, kills, died, winners, side, book = {}, {}, {}, {}, nil, {}
	again, helped, busy, seen = {}, {}, {}, {}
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
-- a win: more for the traitor, and something extra for the first one of the day
local function PayWin(ply, m, role)
	local t = role == "traitor"
	XP.Pay(ply, t and "twin" or "win", t and Config.TraitorWinXP or Config.WinXP, t and Config.TraitorWinMoney or Config.WinMoney)
	local day = os.date("%Y-%m-%d")
	if m.winDay == day then return end
	m.winDay = day
	XP.Pay(ply, "first", Config.FirstWinXP, Config.FirstWinMoney)
end
-- did they really play this one, and was there anybody to play it with?
local enough = false
local function Took(ply) return enough and (busy[ply] or 0) >= Config.RoundActive end

-- modes that never say who won: the side that is left, or the last one standing
local TOGETHER = { coop = true, defense = true }
local function GuessWinners()
	if next(winners) or side ~= nil then return end
	local mode = CurrentRound and CurrentRound()
	if not istable(mode) then return end
	local alive, sides, all = {}, {}, 0
	for _, ply in player.Iterator() do
		local team = ply:Team()
		if team ~= TEAM_SPECTATOR and (roles[ply] or ply:IsBot()) then
			all = all + 1
			local s = sides[team] or { all = {}, alive = 0 }
			sides[team] = s
			s.all[#s.all + 1] = ply
			if ply:Alive() then s.alive = s.alive + 1 alive[#alive + 1] = ply end
		end
	end
	if #alive == 0 or all < 2 then return end
	local function Won(list) for _, ply in ipairs(list) do winners[ply] = true end end
	if IsHomicide(mode) then
		-- there was no traitor at all (deception): whoever is still alive
		for _, role in pairs(roles) do if role == "traitor" then return end end
		return Won(alive)
	end
	if TOGETHER[mode.name] then return Won(alive) end
	local left, teams
	for _, s in pairs(sides) do
		teams = (teams or 0) + 1
		if s.alive > 0 then
			if left then return end
			left = s
		end
	end
	if teams > 1 then Won(left.all) elseif #alive == 1 then Won(alive) end
end
-- for modes that know which team it was
function XP.TeamWon(team)
	for _, ply in player.Iterator() do if ply:Team() == team then XP.OnRoundPay(ply) end end
end

function XP.OnRoundPay(ply)
	if endedAt == 0 or CurTime() - endedAt > 4 then winners[ply] = true return end
	-- paid after the end (deathmatch pays the last one standing, and also whoever hurt most)
	local m = roles[ply] and ply:Alive() and not winners[ply] and More(ply)
	if not m then return end
	winners[ply] = true
	Add(m.wins, roles[ply])
	if Took(ply) then PayWin(ply, m, roles[ply]) end
	if book[ply] then book[ply].won = true end
	if istable(m.last) then m.last.won = true end
	Save(ply)
end
hook.Add("InitPostEntity", "hg_xp_record", WrapPay)
WrapPay()

hook.Add("ZB_EndRound", "hg_xp_record", function()
	endedAt = CurTime()
	local mode = ModeName()
	local people = 0
	for ply in pairs(roles) do if IsValid(ply) then people = people + 1 end end
	enough = people >= Config.RoundPlayers
	GuessWinners()
	for _, ply in player.Iterator() do
		local role = roles[ply]
		local m = role and More(ply)
		if m then
			local n = kills[ply] or 0
			Add(m, "rounds")
			Add(m.played, role)
			local lived = not died[ply] and ply:Alive()
			if lived then Add(m, "survived") end
			if side == 0 and (role == "innocent" or role == "hero" or role == "police") or side == 1 and role == "traitor" then winners[ply] = true end
			if winners[ply] then Add(m.wins, role) end
			m.last = { kills = n, mode = mode, role = role, won = winners[ply] or nil, died = died[ply] or nil }
			-- the account of this round goes on top of the pile. Anything still paid after
			-- the end goes onto the same page
			local e = Page(ply)
			if Took(ply) then
				XP.Pay(ply, "played", Config.PlayedXP, Config.PlayedMoney)
				local minutes = math.min((busy[ply] or 0) / 60, Config.AliveMax)
				XP.Pay(ply, "alive", math.Round(minutes * Config.AliveXP), math.Round(minutes * Config.AliveMoney))
				if lived then XP.Pay(ply, "lived", Config.SurvivedXP, Config.SurvivedMoney) end
				if winners[ply] then PayWin(ply, m, role) end
				-- rounds in a row. A change of map is no break, going away for a while is
				local s = istable(m.stay) and m.stay or { 0, 0 }
				s[1] = os.time() - s[2] < 1200 and s[1] + 1 or 1
				s[2] = os.time()
				m.stay = s
				if s[1] % Config.StayEvery == 0 then XP.Pay(ply, "stay", Config.StayXP, Config.StayMoney) end
			end
			XP.PayOwed(ply)
			e.v = 2 -- (paid by these rules: the rounds from before paid far more, cl_xp_menu.lua)
			e.mode, e.role, e.won, e.kills, e.at = mode, role, winners[ply] or nil, n, os.time()
			m.paid = istable(m.paid) and m.paid or {}
			table.insert(m.paid, 1, e)
			for i = #m.paid, KEEP + 1, -1 do m.paid[i] = nil end
			-- (deathmatch names its winners two seconds later)
			timer.Simple(2.6, function()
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
	-- (whoever had nothing to do with this round but is still owed something)
	for ply in pairs(owed) do XP.PayOwed(ply) end
	kills, died = {}, {}
	timer.Simple(5, function() roles, winners, side, endedAt = {}, {}, nil, 0 end)
end)

hook.Add("PlayerDisconnected", "hg_xp_record", function(ply)
	roles[ply], kills[ply], died[ply], winners[ply], book[ply] = nil, nil, nil, nil, nil
	again[ply], helped[ply], busy[ply], seen[ply] = nil, nil, nil, nil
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