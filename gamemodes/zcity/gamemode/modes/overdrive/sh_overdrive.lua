local MODE = MODE

--[[ Overdrive. Red against Blue on Beatdown's engine (lives, being brought round, the cameras for the
	dead, kills that buy powers), but everybody has a weapon, nobody chooses it, and it never stays:
	- a gauge climbs through five gears. Every shift puts something new in everybody's hands, better each time
	- every kill changes yours as well, and so does losing it
	- past the fifth gear is the Overdrive: the best there is, everybody faster, back sooner, every power one
	  kill cheaper, the music faster. Then it starts over; the last stretch of a round is all Overdrive
	- six powers of its own (OD_POWERS), picked on the same wheel
	- crates are bigger, with better weapons (kept until you die), heals, sometimes armour. One in ten has
	  something else in it (lua/entities/ent_od_maw.lua)

	hg.OverdriveRules puts OD_RULES over Beatdown's own numbers for as long as a round of this runs. ]]

MODE.name = "overdrive"
MODE.base = "beatdown"
MODE.PrintName = "Overdrive"
MODE.Description = "Red against Blue. Random melee weapons that change with every gear and every kill, and powers bought with kills."
MODE.LootSpawn = false
MODE.GuiltDisabled = true
MODE.ForBigMaps = false
MODE.Chance = 0.05
MODE.ROUND_TIME = 480
MODE.start_time = 10
MODE.end_time = 38
MODE.NoDeathScreen = true
MODE.NoSpectChoice = true

hg = hg or {}
local OD = hg.Overdrive or {}
hg.Overdrive = OD

OD.GEARS = 5
OD.LONG = 35       -- seconds a gear lasts
OD.HOT = 40        -- and the Overdrive after the fifth (the last one goes on until the end)
OD.MAX = OD.GEARS + 1
OD.EAT = 10        -- one crate in so many has something in it
OD.BIG = 1.25      -- the size of the crates
OD.ICE = 3         -- seconds Freeze frame holds somebody
OD.BACK = 5        -- seconds Rewind goes back

-- what can come up, by gear
OD.TIERS = {
	{ "weapon_hammer", "weapon_hg_rollingpin", "weapon_hg_wrench", "weapon_hg_scissors", "weapon_kitchenknife", "weapon_chair_leg", "weapon_table_leg", "weapon_hg_tonfa", "weapon_screwdriver", "weapon_hg_mug", "weapon_hg_razor", "weapon_gymnasticstick" },
	{ "weapon_leadpipe", "weapon_bat", "weapon_golfclub", "weapon_hg_cleaver", "weapon_hg_sickle", "weapon_hg_kukri", "weapon_hg_taiga", "weapon_hg_shovel", "weapon_hg_skateboard", "weapon_hg_metalpot", "weapon_hg_cuestick", "weapon_hatchet" },
	{ "weapon_batmetal", "weapon_pan", "weapon_hg_hookedwrench", "weapon_hg_crowbar", "weapon_hg_machete", "weapon_hatchethmcd", "weapon_tomahawk", "weapon_hg_extinguisher", "weapon_hg_spear_pro" },
	{ "weapon_hg_axe", "weapon_hg_katana", "weapon_hg_mace", "weapon_hg_pickaxe", "weapon_hg_fireaxe", "weapon_hg_fubar", "weapon_hg_pitchfork", "weapon_hg_machete" },
	{ "weapon_hg_katana", "weapon_hg_fireaxe", "weapon_hg_crovel", "weapon_hg_spear", "weapon_hg_mace", "weapon_hg_zweihander", "weapon_hg_sledgehammer" },
	{ "weapon_hg_zweihander", "weapon_hg_sledgehammer", "weapon_hg_katana", "weapon_hg_crovel", "weapon_hg_spear_knife", "weapon_hg_crowbar_gordon", "weapon_hg_dragonslayer" },
}

-- cost, len, secs as in BD_POWERS. safe: nothing gets at them while they are busy with it
OD.POWERS = {
	{ id = "slip",   name = "Slipstream",   full = 1, cost = 1, len = 0.6,  secs = 6, safe = true, say = "Dash straight through people, then outrun everybody" },
	{ id = "rewind", name = "Rewind",       full = 2, cost = 2, len = 0.95, safe = true, say = "Back to where you were five seconds ago, without a scratch" },
	{ id = "wire",   name = "Live wire",    full = 2, cost = 2, len = 1.2,  say = "Lightning jumps from one of them to the next" },
	{ id = "blades", name = "Bladestorm",   full = 2, cost = 2, len = 1,    secs = 10, say = "Loose blades circle you and cut whoever comes close" },
	{ id = "hole",   name = "Black hole",   full = 3, cost = 3, len = 1.35, say = "Drags everybody in, then throws them out again" },
	{ id = "freeze", name = "Freeze frame", full = 3, cost = 3, len = 1.2,  say = "Every enemy near you stops dead for three seconds" },
}

-- over Beatdown's own (sh_beatdown.lua). The server adds a few things to do as well
OD.RULES = OD.RULES or {}
for k, v in pairs({
	BD_LIVES = 5, BD_BACK = 7, BD_FIST = 1.15, BD_TOUGH = 0.55, BD_LATE = 60, ROUND_TIME = 480,
	BD_POWERS = OD.POWERS, BD_ARMED = true, BD_DEAL = { 2, 3 },
}) do OD.RULES[k] = v MODE[k] = v end -- (its own table as well: what is not said here comes from Beatdown's)

local NONE = {}
function hg.OverdriveRules(on)
	local B = hg.BeatdownMode
	if not B or (OD.was ~= nil) == on then return end
	if on then
		OD.was = {}
		for k, v in pairs(OD.RULES) do OD.was[k] = B[k] == nil and NONE or B[k] B[k] = v end
	else
		for k in pairs(OD.RULES) do
			local v = OD.was[k]
			if v == NONE then v = nil end
			B[k] = v
		end
		OD.was = nil
	end
	if OD.Changed then OD.Changed(on) end
end

function OD.On() return zb ~= nil and zb.CROUND == "overdrive" end
function OD.Gear() return math.Clamp(GetGlobalInt("od_gear", 1), 1, OD.MAX) end
function OD.Hot() return OD.On() and zb.ROUND_STATE == 1 and OD.Gear() >= OD.MAX end
-- how far through this gear it is, 0..1, and how many seconds are left of it (nil: it goes on)
function OD.Through()
	local n = GetGlobalFloat("od_next", 0)
	if n <= 0 then return 1 end
	local left = math.max(n - CurTime(), 0)
	return 1 - math.Clamp(left / (OD.Gear() >= OD.MAX and OD.HOT or OD.LONG), 0, 1), left
end

local costs
hook.Add("Think", "Overdrive_Rules", function()
	if not zb then return end
	hg.OverdriveRules(OD.On())
	-- everything is one kill cheaper while it lasts
	local hot = OD.Hot()
	if hot ~= costs then
		costs = hot
		for _, P in ipairs(OD.POWERS) do P.cost = hot and math.max(P.full - 1, 1) or P.full end
	end
end)

function OD.Iced(ply) return ply:GetNWFloat("od_ice", 0) > CurTime() end

-- the dash
OD.DASH0, OD.DASH1 = 0.12, 0.44
hook.Add("Move", "Overdrive_Dash", function(ply, mv)
	if ply:GetNWInt("bd_power", 0) <= 0 or not OD.On() then return end
	local _, t, P = hg.BeatdownPower(ply)
	if not t or P.id ~= "slip" then return end
	local f = Angle(0, ply:EyeAngles().y, 0):Forward()
	if t >= OD.DASH0 and t < OD.DASH1 then
		mv:SetVelocity(f * 1150 + Vector(0, 0, math.min(mv:GetVelocity().z, 0)))
	elseif t >= OD.DASH1 and t < OD.DASH1 + 0.06 then
		mv:SetVelocity(f * 330 + Vector(0, 0, math.min(mv:GetVelocity().z, 0)))
	end
end)

hook.Add("HG_MovementCalc_2", "Overdrive_Speed", function(mul, ply)
	if not IsValid(ply) or not OD.On() or ply:GetNWInt("bd_team", 0) == 0 then return end
	mul[1] = mul[1] * (1 + 0.03 * (OD.Gear() - 1) + (OD.Hot() and 0.07 or 0))
	if hg.BeatdownHas(ply, "slip") > 0 then mul[1] = mul[1] * 1.35 end
end)

-- held by Freeze frame: not a finger
hook.Add("StartCommand", "Overdrive_Ice", function(ply, cmd)
	if ply:GetNWFloat("od_ice", 0) <= CurTime() or not ply:Alive() then return end
	cmd:ClearMovement()
	cmd:ClearButtons()
end)