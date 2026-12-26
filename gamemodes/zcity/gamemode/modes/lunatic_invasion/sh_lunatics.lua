local MODE = MODE

--[[ Lunatic Invasion. Not serious.
	A third of the players (team 1, the sane) get a minute and a half to barricade
	themselves in with hammer, nails and tape, a Walther P22 and one more magazine.
	Everybody else (team 0, the lunatics) watches them do it, then breaks out of the
	asylum with bombs, an explosive belt, poop, a knife and whatever armour they
	found. A lunatic comes back twice, and picks who they think they are each time
	(LUN_MINDS). The asylum has something to say now and then (LUN_EVENTS). A sane one
	who dies goes mad and joins them, once. The sane win if one of them is still alive
	when the time runs out, or when there are no lunatics left. ]]

MODE.name = "lunatics"
MODE.PrintName = "Lunatic Invasion"
MODE.LootSpawn = true
MODE.GuiltDisabled = true
MODE.ForBigMaps = false
MODE.Chance = 0
MODE.AdminOnly = true -- never comes up by itself (sv_roundsystem.lua); admins can put it on
MODE.LUN_PREP = 90
MODE.LUN_HOLD = 300
MODE.ROUND_TIME = MODE.LUN_PREP + MODE.LUN_HOLD
MODE.start_time = 7
MODE.LUN_LIVES = 3
MODE.LUN_BACK = 9 -- seconds until a dead lunatic is let out again

-- who a lunatic thinks they are. weps: always; knife, bombs: how many of those are rolled;
-- armor: 0 what they found, 1 everything there is, -1 none; again: given back a while after it is used up
MODE.LUN_MINDS = {
	{ id = "bomb", name = "Demolition expert", line = "Has no plan, but plenty of it", knife = true, bombs = 4, armor = 0, speed = 1.06 },
	{ id = "knight", name = "Knight of the realm", line = "All the armour, one sledgehammer", weps = { "weapon_hg_sledgehammer" }, bombs = 1, armor = 1, speed = 0.98 },
	{ id = "surgeon", name = "Head surgeon", line = "Never studied. Feels no pain", weps = { "weapon_hg_scissors", "weapon_adrenaline" }, bombs = 2, armor = -1, speed = 1.12, numb = 1 },
	{ id = "runner", name = "Olympic sprinter", line = "Does not know where the finish is", knife = true, bombs = 1, armor = -1, speed = 1.3, wind = true },
	{ id = "fire", name = "Fireman", line = "Got one half of the job wrong", weps = { "weapon_hg_fireaxe", "weapon_hg_molotov_tpik" }, bombs = 1, armor = 0, speed = 1.05, again = "weapon_hg_molotov_tpik" },
	{ id = "art", name = "Great artist", line = "Works in poop and pipe bombs", weps = { "weapon_bat", "weapon_hg_pipebomb_tpik" }, bombs = 1, armor = 0, speed = 1.1, again = "weapon_hg_pipebomb_tpik" },
}
-- what the asylum announces while the doors are open: how long it lasts, and what each side reads
MODE.LUN_EVENTS = {
	{ id = "dark", long = 16, name = "Lights out", sane = "Good night. Stay close to somebody", mad = "They cannot see you coming" },
	{ id = "meds", long = 7, name = "Medicine round", sane = "A crate is coming down near you", mad = "The sane are getting a crate" },
	{ id = "moon", long = 18, name = "Full moon", sane = "They are faster now. Hold the door", mad = "Run. You are faster than ever" },
	{ id = "visit", long = 8, name = "Visiting hours", sane = "They know exactly where you are", mad = "There they are. Go and say hello" },
}
MODE.LUN_FIRST = 32 -- seconds after the doors open until the first of them

function MODE.LunActive()
	local r = CurrentRound and CurrentRound()
	return r ~= nil and r.name == "lunatics"
end

-- they are in a hurry
hook.Add("HG_MovementCalc_2", "Lunatics_Speed", function(mul, ply)
	if ply:GetNWInt("lun_side", 0) ~= 2 or not MODE.LunActive() then return end
	local mind = MODE.LUN_MINDS[ply:GetNWInt("lun_mind", 0)]
	mul[1] = mul[1] * (mind and mind.speed or 1.08) * (GetGlobalFloat("lun_moon", 0) > CurTime() and 1.16 or 1)
end)