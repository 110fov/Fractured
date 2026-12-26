local MODE = MODE

--[[ Beatdown. Four teams, fists, three lives each, last team standing.
	Teams are dealt at random. Three kills in a row without dying: you charge up and
	have Fury 13 for fifteen seconds. Supply drops bring something against the pain.
	Unconscious for five seconds is dead. Fifteen seconds until you are back, and what
	you see until then is up to the camera (cl_beatdown_cam.lua). ]]

MODE.name = "beatdown"
MODE.PrintName = "Beatdown"
MODE.LootSpawn = false
MODE.GuiltDisabled = true
MODE.ForBigMaps = false
MODE.Chance = 0.05
MODE.ROUND_TIME = 720
MODE.start_time = 10
MODE.end_time = 25
MODE.NoDeathScreen = true  -- its own (cl_death_shatter.lua, cl_death_report.lua)
MODE.NoSpectChoice = true  -- you watch what you are shown (init.lua)

MODE.BD_LIVES = 3
MODE.BD_BACK = 15      -- seconds until you are back
MODE.BD_OUT = 5        -- seconds unconscious until it is over
MODE.BD_STREAK = 3     -- kills in a row for the fury
MODE.BD_CHARGE = 3.95  -- (as long as Fury 13 takes to come on)
MODE.BD_FURY = 15
MODE.BD_FURY_LIFE = 5  -- Fury 13: this many times the health ...
MODE.BD_FURY_POWER = 5 -- ... and this many times the power
MODE.BD_FIST = 1.8     -- how much harder fists hit in here
MODE.BD_TOUGH = 0.8    -- how much of every blow counts towards being knocked out
MODE.BD_LAST = 1.25    -- the last one of a team, on the last life: harder still
MODE.BD_COMBO = 1.7    -- seconds between two blows that still belong together
MODE.BD_HELP = 1.6     -- seconds it takes to bring somebody of your own round (E)
MODE.BD_LATE = 60      -- the last seconds: supply drops come one after the other
MODE.BD_PLANE = 3.4    -- seconds from the plane being heard to the crate leaving it
MODE.BD_TEAMS = {
	{ name = "Yellow", col = Color(238, 184, 28) },
	{ name = "Blue", col = Color(38, 104, 226) },
	{ name = "Red", col = Color(212, 32, 26) },
	{ name = "Green", col = Color(46, 164, 66) },
}

function MODE.BDActive()
	local r = CurrentRound and CurrentRound()
	return r ~= nil and r.name == "beatdown"
end
hg = hg or {}
function hg.BeatdownTeam(ply) return IsValid(ply) and ply:GetNWInt("bd_team", 0) or 0 end
-- how far into the charge somebody is (seconds), or nil
function hg.BeatdownCharge(ply)
	local at = ply:GetNWFloat("bd_charge", 0)
	if at <= 0 then return end
	local t = CurTime() - at
	if t < 0 or t > MODE.BD_CHARGE + 1.5 then return end
	return t
end

-- nothing but standing there while it builds up
hook.Add("StartCommand", "Beatdown_Charge", function(ply, cmd)
	if ply:GetNWFloat("bd_charge", 0) <= 0 then return end
	local t = hg.BeatdownCharge(ply)
	if not t or t > MODE.BD_CHARGE + 0.55 or not ply:Alive() then return end
	cmd:ClearMovement()
	cmd:RemoveKey(bit.bor(IN_ATTACK, IN_ATTACK2, IN_JUMP, IN_DUCK, IN_RELOAD, IN_USE, IN_SPEED))
end)