local MODE = MODE

MODE.base = "dm"
MODE.name = "indian_war"
MODE.PrintName = "Indian War"
MODE.GuiltDisabled = true
MODE.LootSpawn = false
MODE.randomSpawns = true
MODE.ForBigMaps = false
MODE.Chance = 0.01
MODE.ZoneTimeToShrink = 120

-- Match the homicide round intro: 6 seconds of blackout with the final
-- 1.5 seconds fading out.
MODE.FadeScreenTime = 1.5
MODE.DefaultRoundStartTime = 7.5

-- The zone's current radius. Indian War has its own MODE table, so the
-- deathmatch version wasn't there: the client fell back to a sphere 2048 units
-- too big (you were always "inside" it, so it never drew) and the server never
-- shrank the gas. Same formula as deathmatch, with this mode's shrink time.
function MODE.GetZoneRadius()
	if not zonedistance or not isnumber(zonedistance) then return 0xFFFFFFFF end
	local dist = zonedistance + 2048
	local shrink = MODE.ZoneTimeToShrink or 120
	return dist * math.max(((zb.ROUND_START or CurTime()) + shrink - CurTime()) / shrink, 0.025)
end

function MODE:AfterBaseInheritance()
	self.BaseClass = zb.modes[MODE.base]
end

-- The inherited deathmatch warm-up force-selects weapon_hands_sh and strips
-- IN_ATTACK for the first 20 seconds of the round. Indian War hands out its
-- melee at spawn and is a brawl, so that inherited lock has to be disabled:
-- it was the reason the promised melee never stayed in the player's hands.
function MODE:HG_MovementCalc_2(mul, ply, cmd, mv)
end
