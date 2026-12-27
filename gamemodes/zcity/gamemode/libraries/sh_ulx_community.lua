-- Votes anybody can start from the ULX menu (or chat):
--   !voteend              end the running round
--   !votenext [mode]      pick the next round; without a mode everybody gets a list
--   !votesmite <player>   implode somebody (homigrad/gib/sv_implode.lua)
-- Only modes that can come up in the queue right now are on offer. The server
-- keeps that list and hands it to the clients, which show it in the menu.
if not ulx or not ULib then return end

local CATEGORY = "Community Votes"
local COOLDOWN = 150        -- the same player starts another vote
local GLOBAL_COOLDOWN = 45  -- anybody does
local SMITE_AGAIN = 300     -- the same player can be put to the vote again
local MAX_OPTIONS = 8

local modes = {}            -- filled in place: ULX keeps a reference to it

if SERVER then
	util.AddNetworkString("frac_votable_modes")
	local cvShare = CreateConVar("frac_vote_share", "0.6", FCVAR_ARCHIVE, "Share of the votes cast that has to be a yes", 0.5, 1)
	local cvTurnout = CreateConVar("frac_vote_turnout", "0.4", FCVAR_ARCHIVE, "Share of the players on the server that has to vote", 0, 1)

	local function Label(key)
		local ok, name = pcall(zb.GetRoundName, key)
		name = ok and name or key
		-- the kinds of Homicide all carry the same name
		if string.lower(name) ~= string.lower(key) and (key ~= "hmcd") and zb.modes[key] == nil then name = name .. " (" .. key .. ")" end
		return name
	end

	local function Refresh(ply)
		if not zb or not zb.GetAvailableModes then return end
		local ok, list = pcall(zb.GetAvailableModes)
		if not ok or not istable(list) then return end
		-- (all of them at once held the server up for 30 ms right after a round had started: a few
		-- ms of every tick)
		local found, i = {}, 0
		local function Next()
			local stop = SysTime() + 0.003
			while i < #list do
				if SysTime() > stop then timer.Simple(0, Next) return end
				i = i + 1
				local key = list[i]
				-- never drawn at random = not in the queue
				local good, chance = pcall(zb.GetChance, key)
				if zb.CanQueueMode(key) and good and (tonumber(chance) or 0) > 0 then found[#found + 1] = key end
			end
			table.Empty(modes)
			for k, key in ipairs(found) do modes[k] = key end
			table.sort(modes)
			net.Start("frac_votable_modes")
			net.WriteUInt(math.min(#modes, 127), 7)
			for k = 1, math.min(#modes, 127) do net.WriteString(modes[k]) end
			if IsValid(ply) then net.Send(ply) else net.Broadcast() end
		end
		timer.Simple(0, Next)
	end
	hook.Add("ZB_StartRound", "frac_votable_modes", function() timer.Simple(1, Refresh) end)
	hook.Add("InitPostEntity", "frac_votable_modes", function() timer.Simple(5, Refresh) end)
	hook.Add("PlayerInitialSpawn", "frac_votable_modes", function(ply) timer.Simple(6, function() if IsValid(ply) then Refresh(ply) end end) end)

	local nextVote = 0
	-- true when this player may start one now
	local function MayStart(ply)
		local why
		if ulx.voteInProgress then why = "There is already a vote going on."
		elseif IsValid(ply) and not ply:IsAdmin() then
			local wait = math.max(nextVote, ply.fracNextVote or 0) - CurTime()
			if wait > 0 then why = "The next vote can start in " .. math.ceil(wait) .. " seconds." end
		end
		if why then ULib.tsayError(ply, why, true) return false end
		return true
	end
	local function Started(ply)
		nextVote = CurTime() + GLOBAL_COOLDOWN
		if IsValid(ply) then ply.fracNextVote = CurTime() + COOLDOWN end
	end

	-- options 1 = yes, 2 = no
	local function Passed(t, what)
		local yes, no = t.results[1] or 0, t.results[2] or 0
		local cast, humans = yes + no, math.max(#player.GetHumans(), 1)
		local need = math.max(math.ceil(humans * cvTurnout:GetFloat()), 1)
		if cast < need then
			ULib.tsay(nil, "Vote failed: only " .. cast .. " of the " .. need .. " votes it needs (" .. what .. ").")
			return false
		end
		if yes / math.max(cast, 1) < cvShare:GetFloat() then
			ULib.tsay(nil, "Vote failed: " .. yes .. " for, " .. no .. " against (" .. what .. ").")
			return false
		end
		ULib.tsay(nil, "Vote passed: " .. yes .. " for, " .. no .. " against (" .. what .. ").")
		return true
	end

	local quiet = { ChatPrint = function() end }
	local function SetNext(key)
		if zb_SetNextModePick then zb_SetNextModePick(quiet, key, false) else NextRound(key) end
		ULib.tsay(nil, "Next round: " .. Label(key))
	end

	function ulx.voteend(ply)
		if zb.ROUND_STATE ~= 1 then ULib.tsayError(ply, "No round is running.", true) return end
		if not MayStart(ply) then return end
		local round = zb.ROUND_BEGIN
		local ok = ulx.doVote("End this round?", { "Yes", "No" }, function(t)
			if not Passed(t, "end the round") then return end
			if zb.ROUND_STATE ~= 1 or zb.ROUND_BEGIN ~= round then ULib.tsay(nil, "That round is over already.") return end
			zb:EndRound()
		end, 20)
		if ok == false then return end
		Started(ply)
		ulx.fancyLogAdmin(ply, "#A started a vote to end the round")
	end

	function ulx.votenext(ply, key)
		Refresh()
		key = string.lower(string.Trim(key or ""))
		if key ~= "" and not table.HasValue(modes, key) then
			ULib.tsayError(ply, "'" .. key .. "' is not in the queue right now.", true)
			return
		end
		if #modes == 0 then ULib.tsayError(ply, "No modes to choose from.", true) return end
		if not MayStart(ply) then return end

		if key ~= "" then
			if ulx.doVote("Play " .. Label(key) .. " next?", { "Yes", "No" }, function(t)
				if Passed(t, Label(key) .. " next") then SetNext(key) end
			end, 20) == false then return end
			Started(ply)
			ulx.fancyLogAdmin(ply, "#A started a vote for the next round: #s", Label(key))
			return
		end

		-- the ones that are up next anyway, then others by chance
		local pick, seen = {}, {}
		local function Add(k)
			if k and not seen[k] and #pick < MAX_OPTIONS and table.HasValue(modes, k) then
				seen[k] = true
				pick[#pick + 1] = k
			end
		end
		for i = 1, 4 do Add((zb.RoundList or {})[i]) end
		for _, k in RandomPairs(modes) do Add(k) end
		local names = {}
		for i, k in ipairs(pick) do names[i] = Label(k) end
		if ulx.doVote("What should the next round be?", names, function(t)
			local best, votes, cast = nil, 0, 0
			for i, n in pairs(t.results) do
				cast = cast + n
				if n > votes then best, votes = i, n end
			end
			if not best then ULib.tsay(nil, "Nobody voted. The queue stays as it is.") return end
			if cast < math.ceil(math.max(#player.GetHumans(), 1) * cvTurnout:GetFloat()) then
				ULib.tsay(nil, "Not enough votes. The queue stays as it is.")
				return
			end
			SetNext(pick[best])
		end, 25) == false then return end
		Started(ply)
		ulx.fancyLogAdmin(ply, "#A started a vote for the next round")
	end

	function ulx.votesmite(ply, target)
		if zb.ROUND_STATE ~= 1 then ULib.tsayError(ply, "No round is running.", true) return end
		if not IsValid(target) or not target:Alive() then ULib.tsayError(ply, "They are dead already.", true) return end
		if (target.fracSmiteAgain or 0) > CurTime() and not (IsValid(ply) and ply:IsAdmin()) then
			ULib.tsayError(ply, "There was a vote on them a moment ago.", true)
			return
		end
		if not MayStart(ply) then return end
		local nick, round = target:Nick(), zb.ROUND_BEGIN
		if ulx.doVote("Smite " .. nick .. "?", { "Yes", "No" }, function(t)
			if not Passed(t, "smite " .. nick) then return end
			if not IsValid(target) or not target:Alive() or zb.ROUND_BEGIN ~= round then
				ULib.tsay(nil, nick .. " got away.")
				return
			end
			hg.Implode(target)
		end, 20) == false then return end
		target.fracSmiteAgain = CurTime() + SMITE_AGAIN
		Started(ply)
		ulx.fancyLogAdmin(ply, "#A started a vote to smite #T", target)
	end

	function ulx.votepigeons(ply, target)
		if zb.ROUND_STATE ~= 1 then ULib.tsayError(ply, "No round is running.", true) return end
		if not IsValid(target) or not target:Alive() then ULib.tsayError(ply, "They are dead already.", true) return end
		if (target.fracSmiteAgain or 0) > CurTime() and not (IsValid(ply) and ply:IsAdmin()) then
			ULib.tsayError(ply, "There was a vote on them a moment ago.", true)
			return
		end
		if not MayStart(ply) then return end
		local nick, round = target:Nick(), zb.ROUND_BEGIN
		if ulx.doVote("Feed " .. nick .. " to the pigeons?", { "Yes", "No" }, function(t)
			if not Passed(t, "feed " .. nick .. " to the pigeons") then return end
			if not IsValid(target) or not target:Alive() or zb.ROUND_BEGIN ~= round then
				ULib.tsay(nil, nick .. " got away.")
				return
			end
			hg.Pigeons(target)
		end, 20) == false then return end
		target.fracSmiteAgain = CurTime() + SMITE_AGAIN
		Started(ply)
		ulx.fancyLogAdmin(ply, "#A started a vote to feed #T to the pigeons", target)
	end
else
	net.Receive("frac_votable_modes", function()
		table.Empty(modes)
		for i = 1, net.ReadUInt(7) do modes[i] = net.ReadString() end
	end)
end

local voteend = ulx.command(CATEGORY, "ulx voteend", ulx.voteend, "!voteend")
voteend:defaultAccess(ULib.ACCESS_ALL)
voteend:help("Vote to end the running round.")

local votenext = ulx.command(CATEGORY, "ulx votenext", ulx.votenext, "!votenext")
votenext:addParam{ type = ULib.cmds.StringArg, completes = modes, hint = "mode (empty: a list to vote on)", ULib.cmds.optional }
votenext:defaultAccess(ULib.ACCESS_ALL)
votenext:help("Vote for what the next round will be. Only modes in the queue.")

local votesmite = ulx.command(CATEGORY, "ulx votesmite", ulx.votesmite, "!votesmite")
votesmite:addParam{ type = ULib.cmds.PlayerArg }
votesmite:defaultAccess(ULib.ACCESS_ALL)
votesmite:help("Vote to smite a player. They implode.")

local votepigeons = ulx.command(CATEGORY, "ulx votepigeons", ulx.votepigeons, "!votepigeons")
votepigeons:addParam{ type = ULib.cmds.PlayerArg }
votepigeons:defaultAccess(ULib.ACCESS_ALL)
votepigeons:help("Vote to send the pigeons. They carry a player up and tear them apart.")