local MODE = MODE

--[[ Hide and Seek.
	Hiders (team 1, blue plaid or striped clothes) start together with nothing
	but their hands and have hg_hns_hidetime seconds (60) to hide; the loot pool is
	heals, hammers, nails and duct tape. Then the seekers (team 0, red formal
	clothes, endless stamina, harder to bring down, a quarter of the players, at least 1) spawn with the melee weapon they
	picked in the waiting screen, a random armour mask and some medicine. One
	of them is the lead seeker: sledgehammer in hand, the picked weapon (hammer, drill,
	tri-dagger, machete, katana or crowbar) in the inventory, RGD-5 + smoke grenade, plate vest, police helmet and a
	ballistic mask. Seekers can execute hiders (Manhunt executions) with
	ALT + E. Every 45 s the hiders' positions are pinged to everyone. No
	team damage. The round ends when every hider or every seeker is dead;
	hiders win when time runs out. ]]

MODE.name = "hideandseek"
MODE.PrintName = "Hide and Seek"
MODE.LootSpawn = true
MODE.GuiltDisabled = true
MODE.ForBigMaps = false
MODE.Chance = 0.04
MODE.ROUND_TIME = 600
MODE.HNS_DROP_AT = 300     -- seconds into the round: the first supply drop for the hiders...
MODE.HNS_DROP_EVERY = 75   -- ... and how long until the next one
MODE.HNS_ESCAPE = 80       -- the time is over: so long to get to one of the areas and out
MODE.HNS_OUT_R = 125       -- how big they are
MODE.HNS_OUT_HOLD = 6      -- seconds to stand in one
MODE.HNS_FINALE = 11.5     -- every hider left got out: the police and the seekers
MODE.start_time = 5 -- the hiders' intro; the seekers' own runs on in their waiting screen

MODE.HNS_MELEE = {
	{ class = "weapon_buck200knife", name = "Buck 120" },
	{ class = "weapon_hg_fireaxe", name = "Fire Axe" },
	{ class = "weapon_hatchet", name = "Hatchet" },
	{ class = "weapon_hg_machete", name = "Machete" },
	{ class = "weapon_hg_crowbar", name = "Crowbar" },
	{ class = "weapon_bat", name = "Bat" },
}

-- the lead seeker picks one of these (the sledgehammer is always in hand)
MODE.HNS_LEAD_MELEE = {
	{ class = "weapon_hammer", name = "Hammer" },
	{ class = "weapon_drill", name = "Drill" },
	{ class = "weapon_tridagger", name = "Tri-Dagger" },
	{ class = "weapon_hg_machete", name = "Machete" },
	{ class = "weapon_hg_katana", name = "Katana" },
	{ class = "weapon_hg_crowbar", name = "Crowbar" },
}

-- seekers take more to bring down than anybody else (their stamina is endless anyway)
MODE.HNS_SEEKER = {
	taken = 0.6,   -- how much of a hit gets through to them
	pain = 0.6,    -- how much they feel of new pain, shock and dizziness
	blood = 0.6,   -- how fast they bleed out
	out = 0.5,     -- how long they stay knocked out
}
-- the lead seeker is tougher still, and hits harder than the others
MODE.HNS_LEAD = {
	speed = 1.05,  -- how fast they move
	dealt = 1.25,  -- melee and kicks
	taken = 0.45,
	pain = 0.4,
	blood = 0.45,
	out = 0.4,
}
-- how much of their own damage hiders do to a seeker, whatever they use
MODE.HNS_HIDER_DEALT = 0.65
hook.Add("HG_MovementCalc_2", "HNS_LeadSpeed", function(mul, ply)
	if ply:GetNWBool("hns_lead", false) and MODE.HNSActive() then mul[1] = mul[1] * MODE.HNS_LEAD.speed end
end)

MODE.HNS_ROLE_HIDER, MODE.HNS_ROLE_SEEKER, MODE.HNS_ROLE_LEAD = 0, 1, 2
MODE.HNS_PING_EVERY = 45
MODE.HNS_PING_LEN = 5

MODE.HNS_COL_HIDER = Color(35, 75, 190)
MODE.HNS_COL_SEEKER = Color(185, 25, 25)

-- spawns placed with the point editor tool (or !pointnew <name>). Without any
-- on the map, that side uses the usual random spawns.
zb = zb or {}
zb.Points = zb.Points or {}

zb.Points.HNS_HIDERS = zb.Points.HNS_HIDERS or {}
zb.Points.HNS_HIDERS.Color = MODE.HNS_COL_HIDER
zb.Points.HNS_HIDERS.Name = "HNS_HIDERS"

zb.Points.HNS_SEEKERS = zb.Points.HNS_SEEKERS or {}
zb.Points.HNS_SEEKERS.Color = MODE.HNS_COL_SEEKER
zb.Points.HNS_SEEKERS.Name = "HNS_SEEKERS"

-- the lead seeker alone; without one they stand in front of the other seekers
zb.Points.HNS_LEAD_SEEKER = zb.Points.HNS_LEAD_SEEKER or {}
zb.Points.HNS_LEAD_SEEKER.Color = Color(255, 140, 0)
zb.Points.HNS_LEAD_SEEKER.Name = "HNS_LEAD_SEEKER"

-- true while a Hide and Seek round is running (both realms)
function MODE.HNSActive()
	local round = CurrentRound and CurrentRound()
	return round and round.name == "hideandseek" and (zb.ROUND_STATE == 1) or false
end

local function OwnerOf(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	return hg and hg.RagdollOwner and hg.RagdollOwner(ent) or nil
end
MODE.HNSOwnerOf = OwnerOf

local function IsHider(ply)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
	if SERVER then return ply:Team() == 1 and not ply.hnsSeeker end
	return ply:Team() == 1
end

-- the hider a seeker is looking at, for executions. The eye trace skips
-- everything that belongs to the seeker (after an execution their own fake
-- body can still sit on the trace and hid every later target), and a short
-- cone search catches a hider the trace slips past.
function MODE.HNSExecTarget(ply, range)
	if not IsValid(ply) then return end
	range = range or 120
	local start = ply:EyePos()
	local dir = ply:GetAimVector()
	local tr = util.TraceLine({
		start = start,
		endpos = start + dir * range,
		mask = MASK_SHOT,
		filter = function(e)
			if e == ply then return false end
			if OwnerOf(e) == ply then return false end
			return true
		end,
	})
	local victim = OwnerOf(tr.Entity)
	if victim ~= ply and IsHider(victim) then return victim, tr.HitPos end

	local best, bestDot
	for _, p in player.Iterator() do
		if p ~= ply and IsHider(p) then
			local char = hg and hg.GetCurrentCharacter and hg.GetCurrentCharacter(p) or p
			if not IsValid(char) then char = p end
			local pos = char:WorldSpaceCenter()
			local to = pos - start
			local d = to:Length()
			if d <= range then
				local dot = dir:Dot(to:GetNormalized())
				if dot > 0.86 and (not bestDot or dot > bestDot) then best, bestDot = p, dot end
			end
		end
	end
	if best then
		local char = hg and hg.GetCurrentCharacter and hg.GetCurrentCharacter(best) or best
		return best, (IsValid(char) and char or best):WorldSpaceCenter()
	end
end
