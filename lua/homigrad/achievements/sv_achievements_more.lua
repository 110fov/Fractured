-- More achievements:
--   * one for playing each gamemode (and each Homicide type) for the first time
--   * a few general ones: rounds played, gamemodes tried, surviving, traitor wins,
--     dying in the first seconds
-- Everything goes through the normal hg_achievements table, so it's permanent.

hg = hg or {}
hg.achievements = hg.achievements or {}
local A = hg.achievements
if not A.CreateAchievementType then return end

-- key = zb.CROUND / MODE.name, or "hmcd_<type>" for Homicide types
local FIRST_PLAY = {
	-- Homicide and its types
	hmcd_standard = { "Homicide", "Play a standard Homicide round." },
	hmcd_fragile = { "Fragile", "Play a Fragile round. One bad fall is all it takes." },
	hmcd_wildwest = { "High Noon", "Play a Wild West round." },
	hmcd_deception = { "Nobody Did It", "Play a Deception round." },
	hmcd_suicidelunatic = { "Last Words", "Play a Suicide Lunatic round." },
	confusion = { "Who Am I", "Play a Homicide Confusion round." },
	disguised = { "Two Faces", "Play a Homicide Disguised round." },
	framed = { "Framed", "Play a Homicide Framed round." },
	meleecity = { "Bring a Bat", "Play a Homicide Melee City round." },
	tension = { "Tension", "Play a Homicide Tension round." },
	fractured = { "Fractured", "Play a Homicide Fractured round." },
	fear = { "Fear", "Play a Fear round." },
	-- everything else
	brawl = { "Fists Up", "Play a Brawl round." },
	dm = { "Free For All", "Play a Deathmatch round." },
	dm_melee = { "Up Close", "Play a Deathmatch Melee round." },
	tdm = { "Pick a Side", "Play a Team Deathmatch round." },
	cstrike = { "Counter-Terrorist", "Play a Counter-Strike round." },
	gungame = { "Gun Game", "Play a Gun Game round." },
	gwars = { "Turf", "Play a Gang Wars round." },
	gwars_melee = { "Turf, Quietly", "Play a Gang Wars Melee round." },
	nwar = { "Neighbourhood Watch", "Play a Neighborhood War round." },
	hidden = { "Something in the Dark", "Play a round of The Hidden." },
	slasher = { "Don't Split Up", "Play a Slasher round." },
	shooter = { "Active Shooter", "Play an Active Shooter round." },
	riot = { "Riot", "Play a Riot round." },
	coldwar = { "Flashpoint", "Play an Operation Flashpoint round." },
	criresp = { "First Responder", "Play a Crisis Response round." },
	hl2dm = { "Crowbar Optional", "Play a Half-Life 2 Deathmatch round." },
	indian_war = { "Frontier", "Play an Indian War round." },
	midnight_horrors = { "Midnight", "Play a Midnight Horrors round." },
	overstimulated = { "Overstimulated", "Play an Overstimulated round." },
	pathowogen = { "Pathowogen", "Play a Pathowogen round." },
	superfighters = { "Superfighter", "Play a Superfighters 3D round." },
	smo = { "Special Operation", "Play a Special Military Operation round." },
	strange = { "Strange", "Play a Strange round." },
	bart_vs_homer = { "Why You Little", "Play a Bart vs Homer round." },
	event = { "Special Event", "Play an Event round." },
}

local GROUP_MODES = "GAMEMODES"
local GROUP_GENERAL = "GENERAL"

local function Make(key, need, desc, name, group)
	A.CreateAchievementType(key, need, 0, desc, name, nil, need > 1)
	local t = A.achievements_data.created_achevements[key]
	if t then t.group = group end
end

for mode, info in pairs(FIRST_PLAY) do
	Make("play_" .. mode, 1, info[2], info[1], GROUP_MODES)
end

-- winning Indian War (a free-for-all, so the winner is whoever is left alive)
Make("win_indian_war", 1, "Muhammed Insaf Rafiq would be proud", "Insaf Rafiq", GROUP_MODES)

local TOURIST = 10
Make("tourist", TOURIST, "Play " .. TOURIST .. " different gamemodes or Homicide types.", "Tourist", GROUP_GENERAL)
Make("regular", 100, "Play 100 rounds.", "Regular", GROUP_GENERAL)
Make("veteran", 1000, "Play 1000 rounds.", "Part of the Furniture", GROUP_GENERAL)
Make("survivor", 25, "Be alive at the end of 25 Homicide rounds as an innocent.", "Still Breathing", GROUP_GENERAL)
Make("wolf", 1, "Win a Homicide round as the traitor.", "Wolf in the Fold", GROUP_GENERAL)
Make("wolfpack", 10, "Win 10 Homicide rounds as the traitor.", "Apex", GROUP_GENERAL)
Make("speedrun", 1, "Die within 10 seconds of a round starting.", "Speedrun", GROUP_GENERAL)
Make("sideways", 1, "Hit a headshot while bhopping quickly.", "Too much for Zblock", GROUP_GENERAL)

-- the older ones and v golovu go under general too
for _, key in ipairs({ "brain", "drugs", "illbeback", "killemall", "deadlygambling", "lobotomygaming", "hotpotato", "bking", "brawler", "vgolovu" }) do
	local t = A.achievements_data.created_achevements[key]
	if t then t.group = t.group or GROUP_GENERAL end
end

---------------------------------------------------------------------------
local function Value(ply, key)
	local a = A.GetPlayerAchievement(ply, key)
	return a and a.value or 0
end

local function Add(ply, key, n)
	local info = A.GetAchievementInfo(key)
	if not info then return end
	local v = Value(ply, key)
	if v >= info.needed_value then return end
	A.SetPlayerAchievement(ply, key, math.min(v + (n or 1), info.needed_value))
end

local function CountModesPlayed(ply)
	local n = 0
	for mode in pairs(FIRST_PLAY) do
		if Value(ply, "play_" .. mode) >= 1 then n = n + 1 end
	end
	return n
end

-- which first-play key this round counts as
local function CurrentKey()
	if not CurrentRound then return end
	local mode, round = CurrentRound()
	if not mode then return end
	local name = mode.name or round
	if name == "hmcd" then
		local typ = mode.Type or "standard"
		if FIRST_PLAY["hmcd_" .. typ] then return "hmcd_" .. typ end
		if FIRST_PLAY[typ] then return typ end -- confusion / disguised / meleecity run as types
		-- a type with no achievement of its own (e.g. Super Mario) counts for nothing
		return typ == "standard" and "hmcd_standard" or nil
	end
	return FIRST_PLAY[name] and name or nil
end

local function IsHomicide()
	if not CurrentRound then return false end
	local mode = CurrentRound()
	return mode and (mode.name == "hmcd" or mode.Roles ~= nil) or false
end

local function Playing(ply)
	return IsValid(ply) and ply:Alive() and ply:Team() ~= TEAM_SPECTATOR
end

local roundStart = 0
-- who took part in the current round and which mode it was; the gamemode
-- achievements (and round counts) are only handed out once the round ends
local roundPlayers, roundKey = {}, nil

hook.Add("ZB_StartRound", "hg_ach_more_start", function()
	roundStart = CurTime()
	roundPlayers, roundKey = {}, nil
	-- give the mode a moment to pick its type and spawn everyone
	timer.Simple(2, function()
		roundKey = CurrentKey()
		for _, ply in player.Iterator() do
			if Playing(ply) then roundPlayers[ply] = true end
		end
	end)
end)

hook.Add("ZB_EndRound", "hg_ach_more_played", function()
	local key = roundKey
	for ply in pairs(roundPlayers) do
		if not IsValid(ply) then continue end
		Add(ply, "regular")
		Add(ply, "veteran")
		if key then
			Add(ply, "play_" .. key)
			local info = A.GetAchievementInfo("tourist")
			if info then
				A.SetPlayerAchievement(ply, "tourist", math.min(CountModesPlayed(ply), info.needed_value))
			end
		end
	end
	roundPlayers, roundKey = {}, nil
end)

hook.Add("ZB_EndRound", "hg_ach_more_indianwar", function()
	if not CurrentRound then return end
	local mode = CurrentRound()
	if not mode or mode.name ~= "indian_war" then return end
	local alive = zb and zb.CheckAlive and zb:CheckAlive(true) or {}
	for _, ply in ipairs(alive) do
		if IsValid(ply) and ply:IsPlayer() then Add(ply, "win_indian_war") end
	end
end)

hook.Add("ZB_EndRound", "hg_ach_more_end", function()
	if not IsHomicide() then return end
	for _, ply in player.Iterator() do
		if Playing(ply) and not ply.isTraitor then Add(ply, "survivor") end
	end
end)

hook.Add("ZB_TraitorWinOrNot", "hg_ach_more_wolf", function(ply, winner)
	if winner ~= 1 or not IsValid(ply) then return end
	Add(ply, "wolf")
	Add(ply, "wolfpack")
end)

hook.Add("PlayerDeath", "hg_ach_more_speedrun", function(ply)
	if zb and zb.ROUND_STATE == 1 and roundStart > 0 and CurTime() - roundStart < 10 then
		Add(ply, "speedrun")
	end
end)
