-- sh_overstimulated.lua
-- Shared registration for "Overstimulated": a three-team round where a small
-- group of named threats hunts the victims and dead bystanders later come back
-- as SWAT.

local MODE = MODE

MODE.name = "overstimulated"
MODE.PrintName = "Overstimulated"
MODE.base = nil

-- Team ids used by the round. 0 / 1 / 2 already exist in shared.lua.
MODE.TEAM_SWAT = 0
MODE.TEAM_VICTIM = 1
MODE.TEAM_THREAT = 2

-- Threat 1 is always the first name, threat 2 the second, threat 3 the third.
MODE.ThreatNames = {
	[1] = "Messianic",
	[2] = "Paranoid",
	[3] = "Decrepit"
}

-- Admin / forced-mode only. Never enters the random rotation.
MODE.Chance = 0

MODE.start_time = 1
MODE.end_time = 7
MODE.ROUND_TIME = 900

MODE.randomSpawns = true
MODE.shouldfreeze = true
MODE.OverrideSpawn = true

MODE.PoliceAllowed = false

MODE.LootSpawn = true
MODE.LootOnTime = true
MODE.LootDivTime = 500

zb = zb or {}
zb.Points = zb.Points or {}

zb.Points.HMCD_OVERSTIM_SHOOTER = zb.Points.HMCD_OVERSTIM_SHOOTER or {}
zb.Points.HMCD_OVERSTIM_SHOOTER.Color = Color(200, 40, 40)
zb.Points.HMCD_OVERSTIM_SHOOTER.Name = "HMCD_OVERSTIM_SHOOTER"
