local MODE = MODE
MODE.name = "hidden"
MODE.PrintName = "The Hidden"
MODE.Description = "One semi-invisible hunter versus the squad."
MODE.randomSpawns = true
MODE.OverrideSpawn = true
MODE.Chance = 0 -- excluded from the automatic mode queue

function MODE:CanLaunch()
	-- Excluded from the automatic mode queue (admin can still force it).
	return false
end

