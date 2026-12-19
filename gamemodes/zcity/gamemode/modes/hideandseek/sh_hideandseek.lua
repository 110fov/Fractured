local MODE = MODE

--[[ Hide and Seek.
	Hiders (team 1) spawn at round start with nothing but their hands and have
	hg_hns_hidetime seconds (60) to hide; the loot pool is heals, hammers,
	nails and duct tape. Then the seekers (team 0, a quarter of the players,
	at least 1) spawn with the melee weapon they picked in the waiting screen
	(Buck 120 / fire axe / hatchet) and a random armour mask. One of them is
	the lead seeker: + sledgehammer, FPV drone tablet (if that addon is
	installed) and police armour. Seekers can execute hiders (Manhunt
	executions) with ALT + E. The round ends when every hider or every seeker
	is dead; hiders win when time runs out. ]]

MODE.name = "hideandseek"
MODE.PrintName = "Hide and Seek"
MODE.LootSpawn = true
MODE.GuiltDisabled = true
MODE.ForBigMaps = false
MODE.Chance = 0.04
MODE.ROUND_TIME = 600
MODE.start_time = 8 -- intro length before the round starts

MODE.HNS_MELEE = {
	{ class = "weapon_buck200knife", name = "Buck 120" },
	{ class = "weapon_hg_fireaxe", name = "Fire Axe" },
	{ class = "weapon_hatchet", name = "Hatchet" },
}

MODE.HNS_ROLE_HIDER, MODE.HNS_ROLE_SEEKER, MODE.HNS_ROLE_LEAD = 0, 1, 2

-- true while a Hide and Seek round is running (both realms)
function MODE.HNSActive()
	local round = CurrentRound and CurrentRound()
	return round and round.name == "hideandseek" and (zb.ROUND_STATE == 1) or false
end
