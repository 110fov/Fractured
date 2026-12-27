local MODE = MODE

--[[ Lunatic Invasion. Not serious.
	A third of the players (team 1, the sane) get a minute and a half to barricade
	themselves in with hammer, nails and tape, a Walther P22 and one more magazine.
	Everybody else (team 0, the lunatics) watches them do it, then breaks out of the
	asylum with bombs, an explosive belt, poop, a knife and whatever armour they
	found. A lunatic comes back twice. The sane win if one of them is still alive
	when the time runs out, or when there are no lunatics left. ]]

MODE.name = "lunatics"
MODE.PrintName = "Lunatic Invasion"
MODE.LootSpawn = true
MODE.GuiltDisabled = true
MODE.ForBigMaps = false
MODE.Chance = 0.03
MODE.LUN_PREP = 90
MODE.LUN_HOLD = 300
MODE.ROUND_TIME = MODE.LUN_PREP + MODE.LUN_HOLD
MODE.start_time = 7
MODE.LUN_LIVES = 3
MODE.LUN_BACK = 9 -- seconds until a dead lunatic is let out again

function MODE.LunActive()
	local r = CurrentRound and CurrentRound()
	return r ~= nil and r.name == "lunatics"
end

-- they are in a hurry
hook.Add("HG_MovementCalc_2", "Lunatics_Speed", function(mul, ply)
	if ply:GetNWInt("lun_side", 0) == 2 and MODE.LunActive() then mul[1] = mul[1] * 1.08 end
end)