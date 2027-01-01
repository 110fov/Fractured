local player_GetAll = player.GetAll
zb.modes = zb.modes or {}

-- Modes that must never enter the random/queued rotation. `pathowogen` is the
-- infection/zombie mode; `tension` was
-- requested removed from the queue. Keep the mode files intact so an admin can
-- still force them manually, but the queue skips them completely.
zb.BlockedModes = zb.BlockedModes or {}
zb.BlockedModes.pathowogen = true
zb.BlockedModes.strange = nil -- back in (2026-12-26)
zb.BlockedModes.zombie = true
zb.BlockedModes.tension = true
-- Fear: taken out of the queue for now (still forceable by an admin).
zb.BlockedModes.fear = true
zb.BlockedModes.standard2 = true -- fear's own round key (sv_fear.lua)
-- Active Shooter: was picked by the random rotation and soft-locked the game
-- (everyone stuck in spectator, the round could not be force-ended).
zb.BlockedModes.shooter = true
-- Crisis Response: soft-locked a round (2026-12-19 report). Out of the queue.
zb.BlockedModes.criresp = true
-- Neighborhood War: not used right now.
zb.BlockedModes.nwar = true
-- NPC Defense: taken out on request (2026-12-23). An admin can still force it.
zb.BlockedModes.defense = true
-- Unfinished, taken out on request (2026-12-31). Homicide's Suicide Lunatic (suicidelunatic) stays in.
zb.BlockedModes.dm_africa = true
zb.BlockedModes.dm_london = true
zb.BlockedModes.lunatics = true
zb.BlockedModes.undercover = true
zb.BlockedModes.shootout = true -- (2027-01-01)
if SERVER then print("[zcity] queue filters: pathowogen/tension/fear/shooter/criresp/nwar/defense/dm_africa/dm_london/lunatics/undercover/shootout blocked, indian_war rare") end

function zb.CanQueueMode(key)
	return isstring(key) and key ~= "" and not (zb.BlockedModes and zb.BlockedModes[key])
end

function zb.FilterQueuedModes(list)
	local out = {}
	for _, key in ipairs(list or {}) do
		if zb.CanQueueMode(key) then
			out[#out + 1] = key
		end
	end
	return out
end

-- Mode variants are reachable through several paths: the base homicide's
-- Types table (standard, fragile, disguised, ...), the separate variant mode
-- registrations, and SubModes. Deduplicate by the stable round key so the F6
-- menu, random pool, and round queue never contain the same mode twice.
local function DedupeModeKeys(list)
	local seen = {}
	local out = {}

	for _, key in ipairs(list or {}) do
		if isstring(key) and key ~= "" and not seen[key] then
			seen[key] = true
			out[#out + 1] = key
		end
	end

	return out
end

-- CurrentRound() returns nil for a stale queue key. A single bad key used to
-- make RoundStart/EndRoundThink error forever, leaving players unspawned. Fall
-- back to the always-present homicide mode instead.
local function GetRoundSafe()
	if not CurrentRound then return end

	local mode = CurrentRound()
	if not mode then
		zb.CROUND = "hmcd"
		mode = CurrentRound()
	end

	return mode
end

-- Runs one step of the round cycle protected. A rare error in any single step
-- (XP, achievements, team balance, a mode's own EndRound/ShouldRoundEnd/CanLaunch,
-- equipment...) used to abort the rest of that step: players were left dead
-- between rounds, the round never started, or the next mode was never picked.
-- Failures are printed once and written to garrysmod/data/zc_round_errors.txt.
local roundErrSeen = {}
function zb.SafeCall(label, fn, ...)
	if not isfunction(fn) then return false end
	local res = { xpcall(fn, debug.traceback, ...) }
	if not res[1] then
		local err = tostring(res[2])
		local key = label .. "|" .. err
		if not roundErrSeen[key] then
			roundErrSeen[key] = true
			local msg = "[zcity round] " .. label .. " failed (" .. tostring(zb.CROUND) .. "): " .. err .. "\n"
			ErrorNoHalt(msg)
			file.Append("zc_round_errors.txt", os.date("%Y-%m-%d %H:%M:%S ") .. msg .. "\n")
		end
		return false
	end
	return true, unpack(res, 2, table.maxn(res))
end
local SafeCall = zb.SafeCall

util.AddNetworkString("FadeScreen")

function zb.AddFade()
	net.Start("FadeScreen")
	net.Broadcast()
end

local forcemodeconvar = CreateConVar("zb_forcemode", "random", nil, "Set force mode (set to 'random' to disable)")
forcemodeconvar:SetString("random")
function zb:GetMode(round)
	if zb.modes[round] then return round end

	for name, mode in pairs(zb.modes) do
		if mode.Types and mode.Types[round] then
			return name
		end
	end
end

-- CurrentRound() is asked a hundred times a tick, and every time went through all entities
local campaign, campaignAt = false, -1
local function OnCampaignMap()
	local now = engine.TickCount()
	if now ~= campaignAt then
		campaignAt = now
		campaign = IsValid(ents.FindByClass("trigger_changelevel")[1])
	end
	return campaign
end

function CurrentRound()
	if OnCampaignMap() then
		zb.nextround = "coop"
		zb.CROUND = zb.CROUND or "coop"
		return zb.modes["coop"]
	end

	zb.CROUND = zb.CROUND or "hmcd"
	if not zb.CROUND_MAIN or (zb.LASTCROUND != zb.CROUND) then
		zb.CROUND_MAIN = zb:GetMode(zb.CROUND)
		zb.LASTCROUND = zb.CROUND
	end

	local round = zb.CROUND_MAIN
	
	return zb.modes[round], zb.CROUND
end

function NextRound(round)
	if IsValid(ents.FindByClass( "trigger_changelevel" )[1]) then
		zb.nextround = "coop"
	else
		zb.nextround = round
	end
end

function zb:PreRound()
	if ((((zb.Roundscount or 0) > 15) and !GetConVar("zb_dev"):GetBool()) or ( (player.GetCount() > 1) and zb.ROUND_STATE == 0 and zb.CheckRTVVotes() )) and !(zb.RoundsLeft and zb.CROUND == "cstrike") then
		zb.StartRTV(20)
		zb.ROUND_STATE = 0
		return
	end

	if zb.ROUND_STATE == 0 and #player_GetAll() > 1 then
		zb.END_TIME = nil

		local mode = CurrentRound()
		if not mode then
			-- A stale/invalid queue key must never stop every future round.
			zb.CROUND = "hmcd"
			mode = CurrentRound()
		end

		if mode then
			zb.START_TIME = zb.START_TIME or CurTime() + (mode.start_time or 5)
			if zb.START_TIME < CurTime() then zb:RoundStart() end
		end
	end
end

function zb:RoundThink()
	if zb.ROUND_STATE == 1 then
		local mode = CurrentRound()
		if mode and mode.RoundThink then SafeCall("RoundThink", mode.RoundThink, mode, mode) end
	end
end

hook.Add("CanListenOthers","RoundStartChat",function(output, input, isChat, teamonly, text)
	if zb.ROUND_STATE == 0 or zb.ROUND_STATE == 3 then return true, false end
end)

function zb:EndRound()
	zb.ROUND_STATE = 3
	zb.Roundscount = (zb.Roundscount or 0) + 1

	local mode, round = GetRoundSafe()
	if not mode then return end

	net.Start("RoundInfo")
		net.WriteString(mode.name or "hmcd")
		net.WriteInt(zb.ROUND_STATE, 4)
	net.Broadcast()

	--PrintMessage(HUD_PRINTTALK, "Раунд закончен.")
	if mode.EndRound then SafeCall("mode EndRound", mode.EndRound, mode) end
	SafeCall("ZB_EndRound hooks", hook.Run, "ZB_EndRound")
	zb.AddFade()

	if hg.achievements and hg.achievements.SavePlayerAchievements then
		SafeCall("save achievements", hg.achievements.SavePlayerAchievements)
	end
end

function zb:CheckWinner(tbl)
	local playerTable = table.Copy(tbl)
	for i, players in pairs(playerTable) do
		if table.Count(players) == 0 then
			playerTable[i] = nil
			continue
		end

		playerTable[i] = i
	end

	local winner = (table.Count(playerTable) == 1 and table.Random(playerTable)) or (table.Count(playerTable) == 0 and 3) or false
	local shouldendround = winner and true or nil
	return shouldendround, winner
end

zb.ROUND_TIME = zb.ROUND_TIME or 300

function zb:ShouldRoundEnd()
	local time = zb.ROUND_TIME
	local mode = GetRoundSafe()
	if not mode then return true end

	local srOk, shouldroundend = SafeCall("mode ShouldRoundEnd", mode.ShouldRoundEnd, mode)
	if not srOk then shouldroundend = nil end -- broken check: fall back to the round timer
	if shouldroundend ~= false then
		local boringround = ((zb.ROUND_START or CurTime()) + time) < CurTime()

		if boringround and mode.BoringRoundFunction then
			PrintMessage(HUD_PRINTTALK, "Stopping round because it was TOO boring.")

			SafeCall("BoringRoundFunction", mode.BoringRoundFunction, mode)
		end

		return (shouldroundend and true) or (boringround)
	else
		return false
	end
end

function zb:EndRoundThink()
	if zb.ROUND_STATE == 1 and zb:ShouldRoundEnd() then zb:EndRound() end
	if zb.ROUND_STATE == 3 then
		local mode = GetRoundSafe()

		if not zb.END_TIME then
			-- every mode ends on the round-end card screen (lua/homigrad/roundend), which
			-- needs ~20s on screen; modes asking for less used to cut it off
			zb.END_TIME = (CurTime() + math.max((mode and mode.end_time) or 5, zb.MIN_END_TIME or 23.5))
			if zb.nextround == "coop" and GetGlobalVar("coop_first_round_timer", 0) == 0 then

				zb.END_TIME = (CurTime() + (GetConVar("zb_dev"):GetBool() and 5 or 60))
				SetGlobalVar("coop_first_round_timer", zb.END_TIME)
			end
		end
		
		zb.SHOULD_FADE = zb.SHOULD_FADE != nil and zb.SHOULD_FADE or true

		if zb.SHOULD_FADE and (zb.END_TIME < CurTime() + 1.5) then
			zb.SHOULD_FADE = false

			for _, ply in player.Iterator() do
				ply:ScreenFade(SCREENFADE.OUT, Color(0, 0, 0), 1, 7)
			end
		end

		if zb.END_TIME < CurTime() then
			zb.ROUND_STATE = 0

			zb.SHOULD_FADE = true

			SafeCall("ZB_PreRoundStart hooks", hook.Run, "ZB_PreRoundStart")
			SafeCall("TTTPrepareRound hooks", hook.Run, "TTTPrepareRound") -- stormfox2 random_round_weather

			local nextModeKey = zb.nextround or "hmcd"
			if not zb:GetMode(nextModeKey) then nextModeKey = "hmcd" end
			zb.CROUND = nextModeKey

			mode = GetRoundSafe()
			if not mode then return end

			if mode.shouldfreeze then SafeCall("Freeze", zb.Freeze, zb) end

			--PrintMessage(HUD_PRINTTALK, "Gamemode: " .. mode.PrintName or "None")

			net.Start("RoundInfo")
				net.WriteString(mode.name or "hmcd")
				net.WriteInt(zb.ROUND_STATE, 4)
			net.Broadcast()

			SafeCall("UpdateRoundTime", hg.UpdateRoundTime, mode.ROUND_TIME, CurTime(), CurTime() + (mode.start_time or 5))

			SafeCall("KillPlayers", self.KillPlayers, self)
			SafeCall("AutoBalance", self.AutoBalance, self)

			if hg.PluvTown and hg.PluvTown.Active then
				for _, ply in player.Iterator() do
					ply:SetNetVar("CurPluv", "pluv")
				end
			end

			mode.saved = {}

			local interOk, interErr = pcall(mode.Intermission, mode)
			if not interOk then
				ErrorNoHalt("[zcity] Intermission failed for " .. tostring(zb.CROUND) .. ": " .. tostring(interErr) .. "\n")
			end
			if mode.GiveEquipment then SafeCall("GiveEquipment", mode.GiveEquipment, mode) end
		end
	end
end

hook.Add("PlayerInitialSpawn", "zb_SendRoundInfo", function(ply)
	if zb.CROUND then
		local mode,round = GetRoundSafe()
		if mode then
			net.Start("RoundInfo")
				net.WriteString(mode.name or "hmcd")
				net.WriteInt(zb.ROUND_STATE, 4)
			net.Send(ply)
		end
	end

	--\\ Round timing for joiners: updtime is only broadcast at round
	--\\ transitions, so a mid-round joiner keeps their own load-time
	--\\ ROUND_START/ROUND_BEGIN until the next round otherwise.
	hg.UpdateRoundTime()

	if ply.SyncVars then ply:SyncVars() end
end)

util.AddNetworkString("RoundInfo")
function zb:Think(time)
	if (zb.thinkTime or CurTime()) > time then return end
	zb.thinkTime = time + 1
	SafeCall("PreRound", zb.PreRound, zb)
	SafeCall("RoundThink", zb.RoundThink, zb)
	SafeCall("EndRoundThink", zb.EndRoundThink, zb)
	zb.RoundWatchdog(time)
end

-- Last line of defence against a stuck cycle.
function zb.RoundWatchdog(time)
	-- sitting on the end screen far longer than it lasts: push the next round on
	if zb.ROUND_STATE == 3 and zb.END_TIME and time > zb.END_TIME + 30 then
		ErrorNoHalt("[zcity round] watchdog: stuck after round end, forcing the next round\n")
		zb.END_TIME = time - 1
	end
	-- a live round running way past its time limit: end it
	if zb.ROUND_STATE == 1 and zb.ROUND_START and time > zb.ROUND_START + (zb.ROUND_TIME or 300) + 180 then
		ErrorNoHalt("[zcity round] watchdog: round ran far past its time limit, ending it\n")
		SafeCall("watchdog EndRound", zb.EndRound, zb)
	end
end

hook.Add("Think", "zb-think", function() zb:Think(CurTime()) end)

function zb:KillPlayers()
	local mode = CurrentRound()
	if not mode then
		zb.CROUND = "hmcd"
		mode = CurrentRound()
	end
	if not mode then return end

	for i, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR then continue end

		if ply.GiveExp then SafeCall("GiveExp", ply.GiveExp, ply, math.random(4,15)) end

		local okKeep, keep = true, false
		if ply:Alive() and mode.DontKillPlayer then okKeep, keep = SafeCall("DontKillPlayer", mode.DontKillPlayer, mode, ply) end
		if okKeep and keep then
			SafeCall("keep player alive", function()
				hg.organism.Clear(ply.organism)
				hg.FakeUp(ply,true,true)
			end)

			continue
		end
		
		if ply:FlashlightIsOn() then ply:Flashlight(false) end

		ply:KillSilent()
		SafeCall("Spawn", ply.Spawn, ply)
		SafeCall("SetPlayerClass", ply.SetPlayerClass, ply)
	end
end

zb.forcemode = zb.forcemode or "random"

local forcemode = zb.forcemode

function zb.GetModes()
	local newtbl = {}
	for name,tbl in pairs(zb.modes) do
		table.insert(newtbl,name)
	end
	return newtbl
end

ZBATTLE_BIGMAP = 5700

hook.Add("InitPostEntity", "loadbigmap", function()
	local filik = file.Read("zbattle/mapsizes.json", "DATA")

	if filik then
		local tbl = util.JSONToTable(filik)

		if istable(tbl) and isnumber(tbl[game.GetMap()]) then
			ZBATTLE_BIGMAP = tbl[game.GetMap()]
		end
	end
end)

COMMANDS.bigmap = {
	function(ply, args)
		if not ply:IsAdmin() then ply:ChatPrint("You don't have access") return end
		local size = tonumber(args[1])
		if not size then ply:ChatPrint("Usage: bigmap <distance>") return end
		local saved = file.Read("zbattle/mapsizes.json", "DATA")
		local tbl = {}
		if saved then
			tbl = util.JSONToTable(saved)
			if not istable(tbl) then ply:ChatPrint("Could not read mapsizes.json. Settings unchanged.") return end
		end
		ZBATTLE_BIGMAP = size
		ply:ChatPrint("Distance for big map: " .. ZBATTLE_BIGMAP)
		zb.RerollChances()

		file.CreateDir("zbattle")

		tbl[game.GetMap()] = ZBATTLE_BIGMAP

		file.Write("zbattle/mapsizes.json", util.TableToJSON(tbl))

		ply:ChatPrint("Saved into a file")
	end,
	0
}


zb.BigMaps = {
	["mu_smallotown_v2_snow"] = true,
	["mu_smallotown_v2_13"] = true,
	["mu_smallotown_v2_13_night"] = true,
}

function zb.GetAvailableModes()
	if zb.tdm_checkpoints then SafeCall("tdm_checkpoints", zb.tdm_checkpoints) end

	local newtbl = {}

	for i, name in pairs(zb.GetModes()) do
		if zb.BlockedModes and zb.BlockedModes[name] then continue end

		local tbl = zb.modes[name]
		if not tbl or tbl.AdminOnly then continue end
		local canOk, canLaunch = false, false
		if tbl.CanLaunch then canOk, canLaunch = SafeCall("CanLaunch " .. tostring(name), tbl.CanLaunch, tbl) end
		if (canOk and canLaunch) and
		(
			( not tbl.ForBigMaps ) or
			( zb.GetWorldSize() > ZBATTLE_BIGMAP )
		) then
			if tbl.SubModes then
				local subOk, subModes = SafeCall("SubModes " .. tostring(name), tbl.SubModes, tbl)
				for i, name2 in pairs((subOk and istable(subModes)) and subModes or {}) do
					if not (zb.BlockedModes and zb.BlockedModes[name2]) then
						table.insert(newtbl, name2)
					end
				end
			else
				table.insert(newtbl, name)
			end
		end
	end

	return DedupeModeKeys(newtbl)
end

zb.ModesPlaytime = zb.ModesPlaytime or {}

function zb.GetModesPlaytime()
	local tbl = zb.GetAvailableModes()
	local newtbl = {}
	local count = 0

	for i, name in ipairs(tbl) do
		local amt = zb.ModesPlaytime[name] or 0
		newtbl[name] = amt
		count = count + amt
	end

	return newtbl, count
end

function zb.GetModePlaytime(name)
	return zb.ModesPlaytime[name] or 0
end

function zb.SetModePlaytime(name, set)
	zb.ModesPlaytime[name] = set
end

function zb.AddModePlaytime(name, add)
	zb.ModesPlaytime[name] = (zb.ModesPlaytime[name] or 0) + add
end

function zb.AddCurrentModePlayed()
	if not CurrentRound() then return end
	local mode = CurrentRound()
	local name = mode.name

	if mode.SubModes then
		name = mode.Type or "hmcd"
	end

	zb.AddModePlaytime(name, 1)
end

function zb.GetChance(name, addtbl)
	if zb.BlockedModes and zb.BlockedModes[name] then return 0 end
	-- Indian War stays in the rotation but is deliberately rare.
	if name == "indian_war" then return 0.01 end

	local mode = zb:GetMode(name)
	local tbl = mode and zb.modes[mode]
	if tbl and tbl.AdminOnly then return 0 end
	if not tbl then return 0 end -- unknown key (e.g. a removed mode): never pick it

	local newtbl = tbl.Types and tbl.Types[name] or tbl

	local chance
	if newtbl.ChanceFunction then
		local ok, c = SafeCall("ChanceFunction " .. tostring(name), newtbl.ChanceFunction, newtbl, addtbl or {})
		if ok and isnumber(c) then chance = c end
	end
	chance = chance or (zb.ModesChances and zb.ModesChances[name]) or newtbl.Chance or 0.1

	-- Homicide and its submodes come up far more often than everything else.
	if zb.IsHomicideFamily(name, mode, tbl) then chance = chance * zb.HomicideWeight end
	return chance
end

-- how much more likely a Homicide-family mode is than its own chance says
zb.HomicideWeight = 5
zb.HomicideSubmodes = {
	confusion = true, disguised = true, framed = true, meleecity = true,
	tension = true, fractured = true, fear = true,
}
function zb.IsHomicideFamily(name, mode, tbl)
	if mode == "hmcd" or name == "hmcd" then return true end -- Homicide and all its types
	return zb.HomicideSubmodes[name] or zb.HomicideSubmodes[mode] or false
end

function zb.GetModesChances()
	local tbl = zb.GetAvailableModes()
	local newtbl = {}

	for i, name in pairs(tbl) do
		newtbl[name] = zb.GetChance(name)
	end

	return newtbl
end

function zb.WeightedChanceMode(modes_chances)
	local weight = 0

	local newchancestbl = {}
	for name, chance in pairs(modes_chances) do
		local newchance = zb.GetChance(name, {rounds = zb.RoundList}) or chance
		newchancestbl[name] = newchance
		weight = weight + newchance * 100
	end

	if weight <= 0 then return "hmcd" end
	local random = math.random() * weight

	local count = 0
	for name, chance in RandomPairs(modes_chances) do
		count = count + (newchancestbl[name] or chance) * 100

		if count >= random then
			return name
		end
	end

	return "hmcd"
end

function zb.GetWorldSize()
	/*
	local world = game.GetWorld()
	local worldMin = world:GetInternalVariable("m_WorldMins")
	local worldMax = world:GetInternalVariable("m_WorldMaxs")
	local size = worldMin:Distance(worldMax)

	return size + (zb.BigMaps[ game.GetMap() ] and 5000 or 0)
	*/

	local dist = 0
	local pts = zb.GetMapPoints( "RandomSpawns" )

	for _, pnt in pairs(pts) do
		for _, pnt2 in pairs(pts) do
			dist = math.max(dist, pnt.pos:DistToSqr(pnt2.pos))
		end
	end

	return math.sqrt(dist)
end

function zb.GetRoundName(name)
	local mode = zb:GetMode(name)
	if not mode or not zb.modes[mode] then return end
	return zb.modes[mode].PrintName
end

zb.RoundList = zb.RoundList or {}
zb.QueuedModes = zb.FilterQueuedModes(zb.QueuedModes or {})

function zb.CheckChances()
	if not zb.nextround and #zb.RoundList == 0 then
		zb.RerollChances()
	end

	local nextrnd = zb.nextround or zb.RoundList[1]
	print("Next round is: "..(zb.GetRoundName(nextrnd) or "Unknown").." ("..tostring(nextrnd)..")")

	if #zb.QueuedModes > 0 then
		print("Queued game modes:")
		for i=1, #zb.QueuedModes do
			print("  "..i..": "..(zb.GetRoundName(zb.QueuedModes[i]) or "Unknown").." ("..zb.QueuedModes[i]..")")
		end
	else
		for i=1,#zb.RoundList do
			print("Round "..(i+1).." will be "..(zb.GetRoundName(zb.RoundList[i]) or "Unknown").." ("..zb.RoundList[i]..")")
		end
	end
end

function zb.RerollChances()
	zb.RoundList = {}

	local chances = zb.GetModesChances()

	for i = 1, 20 do
		local round = zb.WeightedChanceMode(chances)

		zb.RoundList[i] = round
	end

	zb.RoundList = DedupeModeKeys(zb.RoundList)
	zb.nextround = table.remove(zb.RoundList, 1)
end

function zb.GetModesInfo()
	local modesInfo = {}
	local seen = {}

	local function AddModeInfo(info)
		local key = info.key
		if not isstring(key) or key == "" or seen[key] then return end
		seen[key] = true
		table.insert(modesInfo, info)
	end

	-- Variant modes (homicide disguised / confusion / fractured / meleecity /
	-- fear, cstrike, ...) inherit from a base mode through MODE.base. Show the
	-- parent's name so the queue reads "Homicide / disguised" instead of
	-- "Homicide Disguised/disguised".
	local function GetBaseName(mode, key)
		local base = mode.base and zb.modes[mode.base]
		if base and mode.base == "hmcd" then
			return base.PrintName or base.name or mode.base
		end
		return mode.PrintName or mode.name or key
	end

	-- Add standalone modes first so, if a key also appears in a base Types
	-- table, the real mode's registration wins.
	for name, mode in pairs(zb.modes) do
		if not zb.BlockedModes[name] and not mode.Types then
			AddModeInfo({
				key = name,
				name = mode.PrintName or mode.name or name,
				description = mode.Description or "",
				forBigMaps = mode.ForBigMaps or false,
				canlaunch = ((mode.CanLaunch and mode:CanLaunch()) and 1 or 0)
			})
		end
	end

	for name, mode in pairs(zb.modes) do
		if not zb.BlockedModes[name] and mode.Types then
			local baseName = GetBaseName(mode, name)
			for name2, mode2 in pairs(mode.Types) do
				if not zb.BlockedModes[name2] then
					AddModeInfo({
						key = name2,
						name = baseName .. " / " .. name2,
						description = mode.Description or "",
						forBigMaps = mode.ForBigMaps or false,
						canlaunch = ((mode.CanLaunch and mode:CanLaunch()) and 1 or 0)
					})
				end
			end
		end
	end

	return modesInfo
end


function zb.SetRoundList(newList)
	local newLista = DedupeModeKeys(table.Copy(newList or {}))
	if zb.BlockedModes then
		for i = #newLista, 1, -1 do
			if zb.BlockedModes[newLista[i]] then table.remove(newLista, i) end
		end
	end
	if #newLista > 0 then
		zb.nextround = table.remove(newLista, 1)
		zb.RoundList = newLista
	else
		zb.RerollChances() -- already sets nextround
	end
end


util.AddNetworkString("ZB_SendModesInfo")
util.AddNetworkString("ZB_SendRoundList")
util.AddNetworkString("ZB_RequestRoundList")
util.AddNetworkString("ZB_UpdateRoundList")
util.AddNetworkString("ZB_NotifyRoundListChange")


function zb.SendModesInfoToClient(ply)
	net.Start("ZB_SendModesInfo")
		net.WriteTable(zb.GetModesInfo())
	net.Send(ply)
end


function zb.SendRoundListToClient(ply)
	net.Start("ZB_SendRoundList")
		net.WriteTable(DedupeModeKeys(zb.RoundList))
		net.WriteString(zb.nextround or "")
		net.WriteString(forcemodeconvar:GetString() or "random")
	net.Send(ply)
end

function zb.SyncForceModeToAdmins()
	for _, admin in ipairs(zb.GetAllAdmins()) do
		zb.SendRoundListToClient(admin)
	end
end


hook.Add("PlayerInitialSpawn", "ZB_SendModesOnSpawn", function(ply)
	if ply:IsAdmin() then
		timer.Simple(1, function()
			if IsValid(ply) then
				zb.SendModesInfoToClient(ply)
				zb.SendRoundListToClient(ply)
			end
		end)
	end
end)


net.Receive("ZB_RequestRoundList", function(len, ply)
	if IsValid(ply) and ply:IsAdmin() then
		zb.SendModesInfoToClient(ply)
		zb.SendRoundListToClient(ply)
	end
end)

net.Receive("ZB_UpdateRoundList", function(len, ply)
	if not IsValid(ply) or not ply:IsAdmin() then return end

	local newList = net.ReadTable()
	local forceUpdate = net.ReadBool()

	zb.SetRoundList(newList)

	net.Start("ZB_NotifyRoundListChange")
		net.WriteString(ply:Nick())
	net.Send(zb.GetAllAdmins())

	for _, admin in ipairs(zb.GetAllAdmins()) do
		zb.SendRoundListToClient(admin)
	end
end)

function zb:RoundStart()
	local mode = GetRoundSafe()
	if not mode then return end

	if mode.shouldfreeze then zb:Unfreeze() end

	-- Fake getup sets this global while it re-spawns a player. If that path
	-- errors (or a client joins during it), leaving it set skips almost every
	-- later PlayerSpawn hook. A new round is a safe point to clear it.
	OverrideSpawn = nil

	zb.ROUND_STATE = 1
	zb.START_TIME = nil

	VFIRE_DISABLED = (mode.name == "coop")

	zb.ROUND_BEGIN = CurTime()
	hg.UpdateRoundTime()

	net.Start("RoundInfo")
		net.WriteString(mode.name or "hmcd")
		net.WriteInt(zb.ROUND_STATE, 4)
	net.Broadcast()

	if forcemodeconvar:GetString() != "" then
		forcemode = forcemodeconvar:GetString()
	end

	zb.AddCurrentModePlayed()

	-- A mode's RoundStart can fail before its first spawn (or a mode may rely
	-- on an earlier Intermission that failed). Never let a round sit with
	-- every non-spectator dead: schedule a fallback before calling the mode
	-- so even a mode error cannot leave the server without spawns.
	local startToken = zb.ROUND_BEGIN
	timer.Simple(0.5, function()
		if zb.ROUND_STATE ~= 1 or zb.ROUND_BEGIN ~= startToken then return end

		local anyAlive = false
		for _, ply in player.Iterator() do
			if ply:Team() ~= TEAM_SPECTATOR and ply:Alive() then
				anyAlive = true
				break
			end
		end
		if anyAlive then return end

		for _, ply in player.Iterator() do
			if ply:Team() == TEAM_SPECTATOR then continue end
			ply.initialspawn = nil
			pcall(ply.Spawn, ply)
			if ply.GetRandomSpawn then pcall(ply.GetRandomSpawn, ply) end
		end
	end)

	local ok, err = pcall(mode.RoundStart, mode)
	if not ok then
		ErrorNoHalt("[zcity] RoundStart failed for " .. tostring(zb.CROUND) .. ": " .. tostring(err) .. "\n")
	end

	local nextMode

	zb.RoundList = zb.RoundList or {}
	if #zb.RoundList == 0 then
		if SafeCall("RerollChances", zb.RerollChances) then nextMode = zb.nextround end
	else
		nextMode = table.remove(zb.RoundList, 1)
	end
	if nextMode and not zb:GetMode(nextMode) then nextMode = "hmcd" end

	local chosenMode = (forcemode ~= "random" and forcemode) or (nextMode or "hmcd")
	if not zb:GetMode(chosenMode) then chosenMode = "hmcd" end

	print("Next game mode is " .. tostring(nextMode))

	NextRound(chosenMode)

	if mode.RoundStartPost then
		SafeCall("RoundStartPost", mode.RoundStartPost, mode)
	end

	SafeCall("ZB_StartRound hooks", hook.Run, "ZB_StartRound")

	//zb.GetAllPoints(true)

	for _, admin in ipairs(zb.GetAllAdmins()) do
		zb.SendRoundListToClient(admin)
	end
end

concommand.Add("zb_checkchances",function(ply) if ply:IsAdmin() then zb.CheckChances() end end)
concommand.Add("zb_rerollchances",function(ply) if ply:IsAdmin() then zb.RerollChances() zb.CheckChances() end end)

function zb.NotifyQueueEmptied()
	net.Start("QueueEmptiedNotification")
	net.Send(zb.GetAllAdmins())
end

hook.Add("PlayerInitialSpawn", "SendGameModesToClient", function(ply)
	if ply:IsAdmin() then
		local modesToSend = {}
		for key, mode in pairs(zb.modes) do
			table.insert(modesToSend, {key = key, name = mode.PrintName or mode.name})
		end

		net.Start("SendAvailableModes")
			net.WriteTable(modesToSend)
		net.Send(ply)
	end
end)

net.Receive("AdminSetGameMode", function(len, ply)
	if not ply:IsAdmin() then return end

	local command = net.ReadString()
	local modeKey = net.ReadString()
	local addToQueue = net.ReadBool() or false

	if command == "setmode" then
		NextRound(modeKey)
		ply:ChatPrint("Game mode set to: " .. modeKey)

		if addToQueue then
			if zb.CanQueueMode(modeKey) and not table.HasValue(zb.QueuedModes, modeKey) then
				table.insert(zb.QueuedModes, modeKey)
				zb.NotifyQueueModified(ply, "added " .. modeKey .. " to")
			end

			zb.SyncQueueToAdmins()
		end
	elseif command == "setforcemode" then
		forcemodeconvar:SetString(modeKey)
		forcemode = modeKey

		if modeKey == "random" then
			ply:ChatPrint("Force mode disabled")
			net.Start("ZB_NotifyRoundListChange")
				net.WriteString(ply:Nick())
			net.Send(zb.GetAllAdmins())
		else
			NextRound(forcemode)
			ply:ChatPrint("Force mode set to: " .. modeKey)
		end

		zb.SyncForceModeToAdmins()

		if addToQueue then
			if zb.CanQueueMode(modeKey) and not table.HasValue(zb.QueuedModes, modeKey) then
				table.insert(zb.QueuedModes, modeKey)
				zb.NotifyQueueModified(ply, "added " .. modeKey .. " to")
			end

			zb.SyncQueueToAdmins()
		end
	end
end)

net.Receive("AdminEndRound", function(len, ply)
	if not ply:IsAdmin() then return end

	ply:ChatPrint("Round ended!")
	zb:EndRound()
end)

function zb.SyncQueueToAdmins()
	timer.Simple(0.1, function()
		net.Start("SendGameQueue")
		net.WriteTable(zb.QueuedModes)
		net.Send(zb.GetAllAdmins())
	end)
end

net.Receive("AdminSetGameQueue", function(len, ply)
	if not ply:IsAdmin() then return end

	local modeQueue = zb.FilterQueuedModes(DedupeModeKeys(net.ReadTable()))
	zb.QueuedModes = modeQueue

	if #modeQueue == 0 then
		ply:ChatPrint("Game mode queue has been cleared")
		zb.NotifyQueueModified(ply, "cleared")


		timer.Simple(0.2, function()
			net.Start("QueueEmptiedNotification")
			net.Send(zb.GetAllAdmins())
		end)
	else
		ply:ChatPrint("Game mode queue set with " .. #modeQueue .. " modes")
		zb.NotifyQueueModified(ply, "updated")
	end

	zb.SyncQueueToAdmins()
end)

function zb.NotifyQueueModified(ply, action)
	local admins = zb.GetAllAdmins()

	local recipients = {}
	for _, admin in ipairs(admins) do
		if admin ~= ply then
			table.insert(recipients, admin)
		end
	end


	if #recipients > 0 then
		net.Start("QueueModifiedNotification")
		net.WriteString(IsValid(ply) and ply:Nick() or "Server")
		net.WriteString(action)
		net.Send(recipients)
	end
end

function zb:Unfreeze()
	for i, ply in player.Iterator() do
		if ply:Alive() then ply:Freeze(false) end
	end
end


function zb:Freeze()
	for i, ply in player.Iterator() do
		if ply:Alive() then ply:Freeze(true) end
	end
end

function zb.GetAllAdmins()
	local admins = {}
	for _, ply in player.Iterator() do
		if ply:IsAdmin() then
			table.insert(admins, ply)
		end
	end
	return admins
end

COMMANDS.setmode = {
	function(ply, args)
		if not ply:IsAdmin() then ply:ChatPrint("You don't have access") return end
		if not args[1] or (not zb:GetMode(args[1]) and args[1]~="random") then return end
		ply:ChatPrint(args[1])
		NextRound(args[1])
	end,
	0
}

COMMANDS.setforcemode = {
	function(ply, args)
		if not ply:IsAdmin() then ply:ChatPrint("You don't have access") return end
		if not args[1] or (not zb:GetMode(args[1]) and args[1]~="random") then return end
		ply:ChatPrint(args[1])
		forcemode = args[1]
		if args[1] ~= "random" then
			NextRound(args[1])
		end
	end, 0
}

COMMANDS.endround = {
	function(ply, args)
		if not ply:IsAdmin() then
			ply:ChatPrint("You don't have access")
			return
		end
	 	zb:EndRound()
	end, 0
}

if SERVER then
	util.AddNetworkString("SendAvailableModes")
	util.AddNetworkString("AdminSetGameMode")
	util.AddNetworkString("AdminEndRound")
	util.AddNetworkString("AdminSetGameQueue")
	util.AddNetworkString("RequestGameQueue")
	util.AddNetworkString("SendGameQueue")
	util.AddNetworkString("QueueEmptiedNotification")
	util.AddNetworkString("QueueModifiedNotification")

	hook.Add("PlayerInitialSpawn", "SendGameModesToClient", function(ply)
		if ply:IsAdmin() then
			local modesToSend = {}
			for key, mode in pairs(zb.modes) do
				table.insert(modesToSend, {key = key, name = mode.PrintName or mode.name})
			end

			net.Start("SendAvailableModes")
				net.WriteTable(modesToSend)
			net.Send(ply)
		end
	end)

	net.Receive("AdminSetGameMode", function(len, ply)
		if not ply:IsAdmin() then return end

		local command = net.ReadString()
		local modeKey = net.ReadString()
		local addToQueue = net.ReadBool() or false

		if !(ply:IsSuperAdmin() or ply:IsAdmin()) and not zb.modes[modeKey]:CanLaunch() then
			ply:ChatPrint("This mode can't launch (No points or Is blocked): " .. modeKey)
			return
		end

		if command == "setmode" then
			NextRound(modeKey)
			ply:ChatPrint("Game mode set to: " .. modeKey)

			if addToQueue then
				if zb.CanQueueMode(modeKey) and not table.HasValue(zb.QueuedModes, modeKey) then
					table.insert(zb.QueuedModes, modeKey)
					zb.NotifyQueueModified(ply, "added " .. modeKey .. " to")
				end

				zb.SyncQueueToAdmins()
			end
		elseif command == "setforcemode" then
			forcemodeconvar:SetString(modeKey)
			forcemode = modeKey

			if modeKey == "random" then
				ply:ChatPrint("Force mode disabled")
			else
				NextRound(forcemode)
				ply:ChatPrint("Force mode set to: " .. modeKey)
			end

			zb.SyncForceModeToAdmins()

			if addToQueue then
				if zb.CanQueueMode(modeKey) and not table.HasValue(zb.QueuedModes, modeKey) then
					table.insert(zb.QueuedModes, modeKey)
					zb.NotifyQueueModified(ply, "added " .. modeKey .. " to")
				end

				zb.SyncQueueToAdmins()
			end
		end
	end)

	function zb.SyncQueueToAdmins()
		timer.Simple(0.1, function()
			net.Start("SendGameQueue")
			net.WriteTable(zb.QueuedModes)
			net.Send(zb.GetAllAdmins())
		end)
	end

	net.Receive("AdminSetGameQueue", function(len, ply)
		if not ply:IsAdmin() then return end

		local modeQueue = zb.FilterQueuedModes(DedupeModeKeys(net.ReadTable()))
		zb.QueuedModes = modeQueue

		if #modeQueue == 0 then
			ply:ChatPrint("Game mode queue has been cleared")
			zb.NotifyQueueModified(ply, "cleared")


			timer.Simple(0.2, function()
				net.Start("QueueEmptiedNotification")
				net.Send(zb.GetAllAdmins())
			end)
		else
			ply:ChatPrint("Game mode queue set with " .. #modeQueue .. " modes")
			zb.NotifyQueueModified(ply, "updated")
		end

		zb.SyncQueueToAdmins()
	end)

end

