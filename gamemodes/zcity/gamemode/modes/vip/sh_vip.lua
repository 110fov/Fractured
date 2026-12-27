local MODE = MODE

--[[ VIP. Two teams.
	One player at random is the VIP: bright blue, a silenced shotgun, no armour. With
	them a few bodyguards in full police armour with semi automatic rifles.
	Against them the assassins, more of them, in masks and clothes without a colour:
	silenced pistols, quick hands, steady aim, long breath.
	The VIP has to stand in three circles, one after the other. Each one that fills up
	is worth something, and the VIP picks what. After the third they are safe and win.
	Dead VIP: the assassins win, and everybody sees how it happened (cl_vip_end.lua).
	What there is to know about the round is kept in global variables, so that somebody
	who joins late knows it too. ]]

MODE.name = "vip"
MODE.PrintName = "VIP"
MODE.LootSpawn = true
MODE.GuiltDisabled = true
MODE.ForBigMaps = false
MODE.Chance = 0.06
MODE.ROUND_TIME = 480
MODE.start_time = 9
MODE.end_time = 46

MODE.VIP_SPOTS = 3     -- circles to stand in
MODE.VIP_FILL = 24     -- seconds until one is full
MODE.VIP_NEXT = 5      -- seconds until the next one opens
MODE.VIP_FIRST = 10    -- ... and the first
MODE.VIP_RADIUS = 112
MODE.VIP_IDLE = 70     -- so long after a circle opened without anybody in it, they are told where the VIP is

MODE.VIP_VIP, MODE.VIP_GUARD, MODE.VIP_KILLER = 1, 2, 3
MODE.VIP_ROLES = { "The VIP", "Bodyguard", "Assassin" }

-- what a full circle is worth: name, what it does, how it looks in the hand
MODE.VIP_PERKS = {
	vest = { "Body armour", "A plate vest for you", "vest1" },
	eyes = { "Informant", "For 20 seconds your side sees every assassin", "eyes" },
	back = { "Reinforcements", "A fallen bodyguard comes back", "back" },
	heal = { "Field doctor", "Stops all bleeding on your side and gives blood back", "heal" },
	ammo = { "Ammunition", "Two more magazines for everybody on your side", "ammo" },
}
MODE.VIP_PERK_KEYS = { "vest", "eyes", "back", "heal", "ammo" }

-- what one can call out with the middle mouse button
MODE.VIP_CALLS = { "Go there", "Enemy there", "Hold this place", "I need help", "Move, now" }

function MODE.VipActive()
	local r = CurrentRound and CurrentRound()
	return r ~= nil and r.name == "vip"
end

hg = hg or {}
function hg.VipSide(ply) return IsValid(ply) and ply:GetNWInt("vip_side", 0) or 0 end
-- 1 the VIP and the bodyguards, 2 the assassins
function hg.VipTeam(ply) local s = hg.VipSide(ply) return s == 0 and 0 or s == 3 and 2 or 1 end