local MODE = MODE

--[[ Beatdown. Four teams, fists, three lives each, last team standing.
	Teams are dealt at random. Every kill without dying is something to spend: hold the middle mouse button, pick
	a power, and it happens when you want it to (BD_POWERS). Three of them buy Fury 13 for
	fifteen seconds. Supply drops bring something against the pain, once they are broken open.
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
MODE.end_time = 38 -- the winners (13), then what everybody did (cl_beatdown_stats.lua)
MODE.NoDeathScreen = true  -- its own (cl_death_shatter.lua, cl_death_report.lua)
MODE.NoSpectChoice = true  -- you watch what you are shown (init.lua)

MODE.BD_SUMS = { "hits", "heads", "dealt", "took", "best", "used", "raised" } -- counted for the end
MODE.BD_LIVES = 3
MODE.BD_BACK = 15      -- seconds until you are back
MODE.BD_OUT = 5        -- seconds unconscious until it is over
MODE.BD_STREAK = 5     -- kills without dying that can be kept to spend
MODE.BD_CHARGE = 3.95  -- (as long as Fury 13 takes to come on)
MODE.BD_FURY = 15
MODE.BD_FURY_LIFE = 5  -- Fury 13: this many times the health ...
MODE.BD_FURY_POWER = 5 -- ... and this many times the power
MODE.BD_FIST = 1.8     -- how much harder fists hit in here
MODE.BD_TOUGH = 0.8    -- how much of every blow counts towards being knocked out
MODE.BD_LAST = 1.25    -- the last one of a team, on the last life: harder still
MODE.BD_COMBO = 1.7    -- seconds between two blows that still belong together
MODE.BD_HELP = 1.7     -- seconds it takes to bring somebody of your own round (E)
MODE.BD_RAISE = 0.95   -- and to pull them onto their feet after that
-- when a hand comes down on them. Way 1: shaken by the shoulders, 2: slapped, 3: their chest pumped
MODE.BD_BEATS = { { 0.35, 0.6, 0.85, 1.1, 1.35, 1.6 }, { 0.48, 0.9, 1.32 }, { 0.42, 0.72, 1.02, 1.32, 1.6 } }
MODE.BD_EXTRA = 60     -- what the bubble gives on top: a beating of its own, taken first
MODE.BD_LATE = 60      -- the last seconds: supply drops come one after the other
MODE.BD_PLANE = 3.4    -- seconds from the plane being heard to the crate leaving it
-- what kills buy. cost: how many of them. len: how long you are busy with it. secs: how long it lasts after that
MODE.BD_POWERS = {
	{ id = "rush",   name = "Rush",      cost = 1, len = 0.95, secs = 12, say = "Faster than anybody, never out of breath" },
	{ id = "rally",  name = "War cry",   cost = 2, len = 1.45, secs = 12, say = "Your team is brought round, healed and hits harder" },
	{ id = "slam",   name = "Earthshaker", cost = 2, len = 2.6, say = "Jump, and everybody where you land is thrown away" },
	{ id = "iron",   name = "Iron skin", cost = 2, len = 1.25, secs = 12, say = "Blows hardly do anything, nothing knocks you over" },
	{ id = "bubble", name = "Bubble",    cost = 2, len = 5.2,  say = "Lifts you up, heals all of you and leaves you more than you had" },
	{ id = "fury",   name = "Fury 13",   cost = 3, len = 3.95, secs = 15, say = "Five times the health, five times the power" },
}
MODE.BD_TEAMS = {
	{ name = "Yellow", col = Color(238, 184, 28) },
	{ name = "Blue", col = Color(38, 104, 226) },
	{ name = "Red", col = Color(212, 32, 26) },
	{ name = "Green", col = Color(46, 164, 66) },
}

function MODE.BDActive()
	local r = CurrentRound and CurrentRound()
	-- (Overdrive runs on the same engine, with rules of its own: modes/overdrive/sh_overdrive.lua)
	return r ~= nil and (r.name == "beatdown" or r.name == "overdrive")
end
hg = hg or {}
hg.BeatdownMode = MODE
function hg.BeatdownTeam(ply) return IsValid(ply) and ply:GetNWInt("bd_team", 0) or 0 end
-- how far into the charge somebody is (seconds), or nil
function hg.BeatdownCharge(ply)
	local at = ply:GetNWFloat("bd_charge", 0)
	if at <= 0 then return end
	local t = CurTime() - at
	if t < 0 or t > MODE.BD_CHARGE + 1.5 then return end
	return t
end

-- which power somebody is busy with, and for how long already: number, seconds, the power
function hg.BeatdownPower(ply)
	local n = ply:GetNWInt("bd_power", 0)
	local P = n > 0 and MODE.BD_POWERS[n]
	if not P then return end
	local t = CurTime() - ply:GetNWFloat("bd_powerat", 0)
	if t < 0 or t > P.len + 0.3 then return end
	return n, t, P
end
-- one that goes on: "rush", "iron", "rally". Seconds left, or 0
function hg.BeatdownHas(ply, id) return math.max(ply:GetNWFloat("bd_" .. id, 0) - CurTime(), 0) end

local HOLD = bit.bor(IN_ATTACK, IN_ATTACK2, IN_JUMP, IN_DUCK, IN_RELOAD, IN_USE, IN_SPEED)
hook.Add("StartCommand", "Beatdown_Power", function(ply, cmd)
	-- pulling somebody up takes both feet on the floor
	local up = ply:GetNWFloat("bd_raise", 0)
	if up > 0 and CurTime() - up < MODE.BD_RAISE + 0.1 then cmd:RemoveKey(HOLD) cmd:ClearMovement() return end
	if ply:GetNWInt("bd_power", 0) <= 0 or not ply:Alive() then return end
	local _, t, P = hg.BeatdownPower(ply)
	if not t or t > P.len then return end
	cmd:RemoveKey(HOLD)
	cmd:ClearMovement()
end)

-- the two that leave the ground: up in the bubble, and up and down again with both fists
local LIFT, HANG = 1.2, 4.55
MODE.BD_LIFT, MODE.BD_HANG = LIFT, HANG
hook.Add("Move", "Beatdown_Power", function(ply, mv)
	if ply:GetNWInt("bd_power", 0) <= 0 then return end
	local _, t, P = hg.BeatdownPower(ply)
	if not t then return end
	if P.id == "bubble" then
		if t < LIFT or t > HANG then return end
		-- (gravity is still pulling: that much more upwards)
		local g = GetConVar("sv_gravity"):GetFloat() * FrameTime()
		local z = ply:GetNWFloat("bd_powerz", mv:GetOrigin().z) + 58 + math.sin(CurTime() * 1.9) * 3.5
		local v = math.Clamp((z - mv:GetOrigin().z) * 2.6, -60, 95)
		if ply:IsOnGround() then ply:SetGroundEntity(NULL) v = 210 end
		mv:SetVelocity(Vector(0, 0, v + g))
	elseif P.id == "slam" and ply:GetNWFloat("bd_landed", 0) <= 0 then
		if t < 0.46 then mv:SetVelocity(Vector(0, 0, mv:GetVelocity().z)) return end
		local f = Angle(0, ply:EyeAngles().y, 0):Forward()
		if t < 0.56 then
			if ply:IsOnGround() then ply:SetGroundEntity(NULL) end
			mv:SetVelocity(f * 235 + Vector(0, 0, 365))
		elseif t > 1.02 then mv:SetVelocity(f * 150 + Vector(0, 0, -960)) end
	end
end)

hook.Add("HG_MovementCalc_2", "Beatdown_Power", function(mul, ply)
	if not IsValid(ply) or ply:GetNWInt("bd_team", 0) == 0 then return end
	if hg.BeatdownHas(ply, "rush") > 0 then mul[1] = mul[1] * 1.45 end
	if hg.BeatdownHas(ply, "rally") > 0 then mul[1] = mul[1] * 1.1 end
end)

-- nothing but standing there while it builds up
hook.Add("StartCommand", "Beatdown_Charge", function(ply, cmd)
	if ply:GetNWFloat("bd_charge", 0) <= 0 then return end
	local t = hg.BeatdownCharge(ply)
	if not t or t > MODE.BD_CHARGE + 0.55 or not ply:Alive() then return end
	cmd:ClearMovement()
	cmd:RemoveKey(bit.bor(IN_ATTACK, IN_ATTACK2, IN_JUMP, IN_DUCK, IN_RELOAD, IN_USE, IN_SPEED))
end)