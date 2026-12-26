local MODE = MODE

--[[ Neighborhood War: three blocks of the neighborhood (red, blue, yellow) fight it out. Every enemy
	killed is a point, and so is every corner a block holds for a while; the first block to the goal, or
	the one ahead when the time is up, wins. The dead
	come back at their own block. Before the round everyone picks a block and what to carry (primary,
	secondary, melee, other); both can be changed later with M.
	Blocks live at their map points (NWAR_RED / NWAR_BLUE / NWAR_YELLOW, placed with the point editor
	tool). A map without them gets three places far apart, found by itself (sv_nwar.lua). ]]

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

-- the corners to fight over; a map without these gets one between every two blocks
zb.Points.NWAR_CORNER = zb.Points.NWAR_CORNER or {}
zb.Points.NWAR_CORNER.Color = Color(200, 200, 200)
zb.Points.NWAR_CORNER.Name = "NWAR_CORNER"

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
MODE.RespawnDelay = 5 -- seconds dead
MODE.ProtectTime = 3 -- seconds nothing can hurt you after coming back (attacking ends it)

-- what can be carried: one of each. Weapons the server does not have are left out
MODE.LoadoutSlots = {
	{key = "PRIMARY", list = {
		{"weapon_spas12", "SPAS-12"}, {"weapon_ppsh", "PPSh-41"}, {"weapon_uzi", "Uzi"}, {"weapon_mp5", "MP5"},
		{"weapon_mp7", "MP7"}, {"weapon_ak74", "AK-74"}, {"weapon_akm", "AKM"}, {"weapon_m4a1", "M4A1"},
		{"weapon_remington870", "Remington 870"}, {"weapon_doublebarrel", "Double barrel"},
		{"weapon_kar98", "Karabiner 98k"}, {"weapon_svd", "SVD"},
	}},
	{key = "SECONDARY", list = {
		{"weapon_glock17", "Glock 17"}, {"weapon_m9beretta", "Beretta M9"}, {"weapon_hk_usp", "USP"},
		{"weapon_cz75", "CZ 75"}, {"weapon_m1911", "M1911"}, {"weapon_deagle", "Desert Eagle"},
		{"weapon_revolver357", "King Cobra"}, {"weapon_mac11", "MAC-11"},
	}},
	{key = "MELEE", list = {
		{"weapon_melee", "Combat knife"}, {"weapon_hg_katana", "Katana"}, {"weapon_bat", "Bat"},
		{"weapon_hg_machete", "Machete"}, {"weapon_hg_crowbar", "Crowbar"}, {"weapon_hatchet", "Hatchet"},
		{"weapon_hg_sledgehammer", "Sledgehammer"}, {"weapon_hg_shovel", "Shovel"}, {"weapon_golfclub", "Golf club"},
		{"weapon_hg_fireaxe", "Fire axe"},
	}},
	{key = "OTHER", list = {
		{"weapon_medkit_sh", "Medkit"}, {"weapon_hg_f1_tpik", "F1 grenade"}, {"weapon_hg_molotov_tpik", "Molotov"},
		{"weapon_hg_pipebomb_tpik", "Pipe bomb"}, {"weapon_hg_flashbang_tpik", "Flashbang"},
		{"weapon_hg_smokenade_tpik", "Smoke bomb"}, {"weapon_hg_throwingknife", "Throwing knife"},
		{"weapon_adrenaline", "Epinephrine"},
	}},
}

if CLIENT and MODE.ClientReady then MODE.ClientReady() end

local Slots = MODE.LoadoutSlots
-- the entry's class, or nil when there is no such entry or weapon
function MODE.LoadoutClass(slot, i)
	local s = Slots[slot]
	local e = s and s.list[i]
	return e and weapons.GetStored(e[1]) and e[1] or nil
end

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
