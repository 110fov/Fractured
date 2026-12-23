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
-- the categories of the list (names in cl_achievement.lua)
local GROUP_HOMICIDE = "HOMICIDE"
local GROUP_FIGHT = "FIGHT"
local GROUP_BODY = "BODY"
local GROUP_ROUNDS = "ROUNDS"
local GROUP_ODD = "ODD"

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
<<<<<<< Updated upstream
Make("tourist", TOURIST, "Play " .. TOURIST .. " different gamemodes or Homicide types.", "Tourist", GROUP_GENERAL)
Make("regular", 100, "Play 100 rounds.", "Regular", GROUP_GENERAL)
Make("veteran", 1000, "Play 1000 rounds.", "Part of the Furniture", GROUP_GENERAL)
Make("survivor", 25, "Be alive at the end of 25 Homicide rounds as an innocent.", "Still Breathing", GROUP_GENERAL)
Make("wolf", 1, "Win a Homicide round as the traitor.", "Wolf in the Fold", GROUP_GENERAL)
Make("wolfpack", 10, "Win 10 Homicide rounds as the traitor.", "Apex", GROUP_GENERAL)
Make("speedrun", 1, "Die within 10 seconds of a round starting.", "Speedrun", GROUP_GENERAL)
Make("sideways", 1, "Hit a headshot while bhopping quickly.", "Too much for Zblock", GROUP_GENERAL)
=======
Make("tourist", TOURIST, "Play " .. TOURIST .. " different gamemodes or Homicide types.", "Tourist", GROUP_ROUNDS)
Make("regular", 100, "Play 100 rounds.", "Regular", GROUP_ROUNDS)
Make("veteran", 1000, "Play 1000 rounds.", "Part of the Furniture", GROUP_ROUNDS)
Make("survivor", 25, "Be alive at the end of 25 Homicide rounds as an innocent.", "Still Breathing", GROUP_HOMICIDE)
Make("wolf", 1, "Win a Homicide round as the traitor.", "Wolf in the Fold", GROUP_HOMICIDE)
Make("wolfpack", 10, "Win 10 Homicide rounds as the traitor.", "Apex", GROUP_HOMICIDE)
Make("speedrun", 1, "Die within 10 seconds of a round starting.", "Speedrun", GROUP_ROUNDS)
>>>>>>> Stashed changes

Make("regret", 1, "End your own life as the traitor.", "I regret nothing", GROUP_HOMICIDE)

Make("brainkill", 1, "Kill someone while you have severe brain damage.", "Nobody Home", GROUP_FIGHT)
Make("barehands", 1, "Kill someone with nothing but your hands.", "Personal", GROUP_FIGHT)
Make("homerun", 1, "Kill someone with a baseball bat.", "Home Run", GROUP_FIGHT)
Make("longshot", 1, "Kill someone from more than 60 metres away.", "Good Eyes", GROUP_FIGHT)
Make("spree", 1, "Kill three people within 20 seconds.", "Busy Evening", GROUP_FIGHT)
Make("afteryou", 1, "You and someone else kill each other, less than 10 seconds apart.", "After You", GROUP_FIGHT)

Make("losthead", 1, "Lose your head.", "Head Over Heels", GROUP_BODY)
Make("onearm", 1, "Kill someone with one of your arms missing.", "Single-Handed", GROUP_BODY)
Make("legless", 1, "Have both of your legs broken or gone at once, and be alive to notice.", "Not a Leg to Stand On", GROUP_BODY)
Make("dentist", 1, "Lose ten teeth in one life.", "Soup for a Month", GROUP_BODY)
Make("nottoday", 1, "Have your heart stop, and start again.", "Not Today", GROUP_BODY)
Make("welldone", 1, "Die covered in severe burns.", "Well Done", GROUP_BODY)
Make("empty", 1, "Be alive at the end of a round with two litres of your blood missing.", "Running on Empty", GROUP_BODY)

Make("sleeper", 1, "Be unconscious, but alive, when a round ends.", "Did I Miss Anything", GROUP_ROUNDS)
Make("hoisted", 1, "Blow yourself up.", "Too Short a Fuse", GROUP_ODD)

-- where the older ones belong
for key, group in pairs({
	killemall = GROUP_HOMICIDE, lobotomygaming = GROUP_HOMICIDE, hotpotato = GROUP_HOMICIDE,
	vgolovu = GROUP_FIGHT, brawler = GROUP_FIGHT,
	brain = GROUP_BODY, drugs = GROUP_BODY, illbeback = GROUP_BODY,
	bking = GROUP_ODD, deadlygambling = GROUP_ODD,
}) do
	local t = A.achievements_data.created_achevements[key]
	if t then t.group = group end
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

---------------------------------------------------------------------------
-- kills. HG_KillCredited (xp/sv_xp.lua) names the player who did most of the harm;
-- it does not run for people who died by their own hand.
---------------------------------------------------------------------------
local SEVERE_BRAIN = 0.15 -- the point where speech falls apart
local HANDS, BATS = "weapon_hands_sh", { "weapon_bat", "weapon_batmetal" }
local FAR = (60 * 39.37) ^ 2

local function NamedLike(name, class)
	local wep = weapons.GetStored(class)
	return wep ~= nil and name ~= nil and wep.PrintName == name
end

hook.Add("HG_KillCredited", "hg_ach_more_kill", function(killer, victim, rec)
	if not IsValid(killer) or not killer:IsPlayer() or not IsValid(victim) then return end
	local now = CurTime()
	victim.achKiller, victim.achKilledAt = killer, now

	local org = killer.organism
	if org and killer:Alive() then
		if (tonumber(org.brain) or 0) >= SEVERE_BRAIN then Add(killer, "brainkill") end
		if org.larmamputated or org.rarmamputated then Add(killer, "onearm") end
	end

	if rec then
		local wep = killer:GetActiveWeapon()
		local held = IsValid(wep) and wep:GetClass() or ""
		if rec.melee and (NamedLike(rec.weaponName, HANDS) or not rec.weaponName and held == HANDS) then Add(killer, "barehands") end
		for _, class in ipairs(BATS) do
			if rec.melee and NamedLike(rec.weaponName, class) then Add(killer, "homerun") end
		end
		if (rec.dist or 0) > FAR then Add(killer, "longshot") end
	end

	-- three within the time
	local times = killer.achKillTimes or {}
	killer.achKillTimes = times
	times[#times + 1] = now
	while times[1] and now - times[1] > 20 do table.remove(times, 1) end
	if #times >= 3 then Add(killer, "spree") end

	-- the one who dies now had killed their killer a moment ago
	if killer.achKiller == victim and now - (killer.achKilledAt or -100) < 10 then
		Add(killer, "afteryou")
		Add(victim, "afteryou")
	end
end)

---------------------------------------------------------------------------
-- by your own hand
---------------------------------------------------------------------------
hook.Add("HomigradDamage", "hg_ach_more_self", function(ply, dmg)
	if not IsValid(ply) then return end
	if ply:IsRagdoll() then ply = hg.RagdollOwner(ply) end
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local by = dmg:GetAttacker()
	if IsValid(by) and by:IsRagdoll() then by = hg.RagdollOwner(by) end
	if by ~= ply then return end
	ply.achSelfHarm = CurTime()
	if dmg:IsDamageType(DMG_BLAST) then ply.achSelfBlast = CurTime() end
end)
hook.Add("CanPlayerSuicide", "hg_ach_more_self", function(ply) ply.achSelfHarm = CurTime() end)

hook.Add("PlayerDeath", "hg_ach_more_self", function(ply)
	local now = CurTime()
	local traitor, running = ply.isTraitor, zb and zb.ROUND_STATE == 1
	local burnt = (ply.achBurnStage or 0) >= 2
	local own = ply.suiciding or now - (ply.achSelfHarm or -100) < 60
	local blast = now - (ply.achSelfBlast or -100) < 8
	if burnt then Add(ply, "welldone") end
	ply.achSelfHarm, ply.achSelfBlast = nil, nil
	-- the kill is credited in the same frame, before or after this hook
	timer.Simple(0, function()
		if not IsValid(ply) or ply.achKilledAt == now then return end
		if blast then Add(ply, "hoisted") end
		if own and traitor and running then Add(ply, "regret") end
	end)
end)

---------------------------------------------------------------------------
-- the state of your body
---------------------------------------------------------------------------
hook.Add("hg_head_amputated", "hg_ach_more_head", function(rag, org)
	local ply = IsValid(rag) and (hg.RagdollOwner(rag) or rag.ply) or nil
	if not (IsValid(ply) and ply:IsPlayer()) then ply = org and org.owner end
	if IsValid(ply) and ply:IsPlayer() then Add(ply, "losthead") end
end)

hook.Add("HG_BurnStageChanged", "hg_ach_more_burn", function(ent, stage)
	if IsValid(ent) and ent:IsPlayer() then ent.achBurnStage = stage end
end)

hook.Add("PlayerSpawn", "hg_ach_more_body", function(ply)
	ply.achHeartStopped, ply.achBurnStage = nil, nil
end)

local function LegGone(org, leg) return org[leg .. "amputated"] or (tonumber(org[leg]) or 0) >= 1 end

timer.Create("hg_ach_more_body", 1, 0, function()
	for _, ply in player.Iterator() do
		local org = ply.organism
		if not org or not ply:Alive() then continue end
		if ply.suiciding then ply.achSelfHarm = CurTime() end
		if LegGone(org, "lleg") and LegGone(org, "rleg") then Add(ply, "legless") end
		if (tonumber(org.teeth_broken) or 0) >= 10 then Add(ply, "dentist") end
		if org.heartstop then
			ply.achHeartStopped = (ply.achHeartStopped or 0) + 1
		elseif ply.achHeartStopped then
			-- a real stop (not a one-frame flicker) that beats again
			if ply.achHeartStopped >= 2 and (tonumber(org.pulse) or 0) > 10 then Add(ply, "nottoday") end
			ply.achHeartStopped = nil
		end
	end
end)

hook.Add("ZB_EndRound", "hg_ach_more_state", function()
	for _, ply in player.Iterator() do
		local org = ply.organism
		if not org or not Playing(ply) then continue end
		if org.otrub then Add(ply, "sleeper") end
		if (tonumber(org.blood) or 5000) <= 3000 then Add(ply, "empty") end
	end
end)