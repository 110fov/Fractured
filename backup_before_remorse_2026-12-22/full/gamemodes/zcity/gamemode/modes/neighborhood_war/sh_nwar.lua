local MODE = MODE

--[[ Neighborhood War: three blocks of the neighborhood (red, blue, yellow) fight it out, last block
	standing wins. Every player's clothes are forced to their block's colour. At the start of the round
	everyone gets a team picker; each block spawns at its own map point (NWAR_RED / NWAR_BLUE /
	NWAR_YELLOW, placed with the point editor tool), or at one random spot when the map has none. ]]

MODE.name = "nwar"
MODE.PrintName = "Neighborhood War"

zb = zb or {}
zb.Points = zb.Points or {}

zb.Points.NWAR_RED = zb.Points.NWAR_RED or {}
zb.Points.NWAR_RED.Color = Color(220, 30, 30)
zb.Points.NWAR_RED.Name = "NWAR_RED"

zb.Points.NWAR_BLUE = zb.Points.NWAR_BLUE or {}
zb.Points.NWAR_BLUE.Color = Color(60, 0, 255)
zb.Points.NWAR_BLUE.Name = "NWAR_BLUE"

zb.Points.NWAR_YELLOW = zb.Points.NWAR_YELLOW or {}
zb.Points.NWAR_YELLOW.Color = Color(255, 255, 70)
zb.Points.NWAR_YELLOW.Name = "NWAR_YELLOW"

-- team id -> block (teams 0, 1 and 2 are already set up in shared.lua)
--   color  = the clothes / name colour
--   fill / border / text = the team picker button
MODE.Blocks = {
	[0] = {name = "Red", key = "RED", point = "NWAR_RED",
		color = Color(255, 30, 30), fill = Color(165, 0, 0), border = Color(110, 0, 0), text = Color(255, 0, 0)},
	[1] = {name = "Blue", key = "BLUE", point = "NWAR_BLUE",
		color = Color(70, 40, 255), fill = Color(38, 0, 112), border = Color(15, 40, 110), text = Color(60, 0, 255)},
	[2] = {name = "Yellow", key = "YELLOW", point = "NWAR_YELLOW", oldpoint = "NWAR_GREEN",
		color = Color(255, 255, 70), fill = Color(165, 165, 22), border = Color(110, 110, 0), text = Color(255, 255, 70)},
}

-- seconds from the start of the intermission that players can pick a team (they can't move meanwhile)
MODE.PickTime = 20

function MODE:HG_MovementCalc_2(mul, ply, cmd, mv)
	if GetGlobalFloat("NWar_PickUntil", 0) > CurTime() and cmd then
		cmd:RemoveKey(IN_ATTACK)
		cmd:RemoveKey(IN_FORWARD)
		cmd:RemoveKey(IN_BACK)
		cmd:RemoveKey(IN_MOVELEFT)
		cmd:RemoveKey(IN_MOVERIGHT)

		if mv then
			mv:RemoveKey(IN_ATTACK)
			mv:RemoveKey(IN_FORWARD)
			mv:RemoveKey(IN_BACK)
			mv:RemoveKey(IN_MOVELEFT)
			mv:RemoveKey(IN_MOVERIGHT)
		end

		mul[1] = 0
	end
end
