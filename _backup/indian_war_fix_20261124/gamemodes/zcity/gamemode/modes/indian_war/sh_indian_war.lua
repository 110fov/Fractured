local MODE = MODE

MODE.base = "dm"
MODE.name = "indian_war"
MODE.PrintName = "Indian War"
MODE.GuiltDisabled = true
MODE.LootSpawn = false
MODE.randomSpawns = true
MODE.ForBigMaps = false
MODE.Chance = 0.04
MODE.ZoneTimeToShrink = 120

-- Match the homicide round intro: 6 seconds of blackout with the final
-- 1.5 seconds fading out.
MODE.FadeScreenTime = 1.5
MODE.DefaultRoundStartTime = 6

function MODE:AfterBaseInheritance()
	self.BaseClass = zb.modes[MODE.base]
end

-- The inherited deathmatch warm-up force-selects weapon_hands_sh and strips
-- IN_ATTACK for the first 20 seconds of the round. Indian War hands out its
-- melee at spawn and is a brawl, so that inherited lock has to be disabled:
-- it was the reason the promised melee never stayed in the player's hands.
function MODE:HG_MovementCalc_2(mul, ply, cmd, mv)
end
