-- Server performance: what superadmins see under Settings > Server performance
-- (initpost/menu-n-derma/derma/cl_menu_performance.lua), and the limits for bodies and
-- weapons left on the map.

-- convar, title, what it does, type, min, max, group
CreateConVar("hg_mouth_drips_sv", "1", { FCVAR_ARCHIVE, FCVAR_REPLICATED }, "Vomit, spit and blood hang from mouths", 0, 1)
hg.PerfServer = {
	{ "hg_mouth_drips_sv", "Strings hanging from the mouth", "Vomit and blood that runs down the chin and hangs from the lips, for everybody.", "bool", nil, nil, "Bodies and gore" },
	{ "hg_gib_max", "Most body pieces", "Loose pieces of heads and limbs on the map. The oldest shrink away first.", "int", 0, 200, "Bodies and gore" },
	{ "hg_gib_life", "Body pieces stay for (s)", "Seconds before a loose piece disappears. 0 keeps them until there are too many.", "int", 0, 300, "Bodies and gore" },
	{ "hg_gib_amount", "Body pieces per hit", "1 is normal, 0.5 half as many, 0 none at all.", "float", 0, 2, "Bodies and gore" },
	{ "hg_corpse_max", "Most corpses", "The oldest corpse goes first. 0 never removes any.", "int", 0, 60, "Bodies and gore" },
	{ "hg_corpse_time", "Corpses stay for (s)", "0 keeps them for the whole round.", "int", 0, 1800, "Bodies and gore" },
	{ "hg_beatdown_bodies", "Most corpses in Beatdown", "The oldest corpse goes first. 0 = no limit of its own.", "int", 0, 60, "Bodies and gore" },
	{ "hg_beatdown_body_time", "Corpses stay in Beatdown for (s)", "They go when nobody is looking, or after twice the time. 0 keeps them.", "int", 0, 300, "Bodies and gore" },
	{ "hg_weapon_blood_sv", "Blood on weapons", "Weapons get bloodier the more they are used, and stay that way.", "bool", nil, nil, "Bodies and gore" },
	{ "hg_drop_max", "Most weapons on the ground", "Dropped weapons on the map, the oldest go first. 0 never removes any.", "int", 0, 200, "Left on the map" },
	{ "hg_drop_time", "Dropped weapons stay for (s)", "0 keeps them for the whole round.", "int", 0, 1800, "Left on the map" },
	{ "glide_gib_lifetime", "Car wreck pieces stay for (s)", "Pieces of destroyed vehicles.", "int", 0, 60, "Left on the map" },
	{ "stumbling_enabled", "Stumbling", "People reel and trip after hits instead of dropping on the spot.", "bool", nil, nil, "Movement and physics" },
	{ "hg_edge_slip", "Slipping off edges", "Checks the ground under everybody's feet.", "bool", nil, nil, "Movement and physics" },
	{ "hg_wound_hold", "Holding wounds", "Hands of people on the floor go to their wounds.", "bool", nil, nil, "Movement and physics" },
	{ "hg_physics_rest", "Still things come to rest", "Bodies, weapons and props that hardly move any more stop being worked out until something touches them.", "bool", nil, nil, "Movement and physics" },
	{ "hg_crashguard", "Crash protection", "Stops broken physics, clears leftovers before there are too many, and ignores floods of messages.", "bool", nil, nil, "Movement and physics" },
	{ "hg_ragdollcombat", "Ragdoll combat", "Everybody is a physics body all the time. Very heavy.", "bool", nil, nil, "Movement and physics" },
	{ "vfire_enable_decals", "Burn marks from fire", "Scorch marks left by spreading fire.", "bool", nil, nil, "Fire" },
	{ "vfire_decal_probability", "How often fire leaves marks", "Lower is lighter.", "float", 0, 1, "Fire" },
}

local allowed = {}
for _, e in ipairs(hg.PerfServer) do allowed[e[1]] = e end

if CLIENT then
	hg.PerfServerValues = hg.PerfServerValues or {}
	net.Receive("hg_perf_server", function()
		for _ = 1, net.ReadUInt(6) do hg.PerfServerValues[net.ReadString()] = net.ReadString() end
	end)
	function hg.PerfServerAsk()
		if not LocalPlayer():IsSuperAdmin() then return end
		net.Start("hg_perf_server")
		net.WriteString("")
		net.WriteString("")
		net.SendToServer()
	end
	return
end

util.AddNetworkString("hg_perf_server")

local cvCorpses = CreateConVar("hg_corpse_max", "20", FCVAR_ARCHIVE, "Most corpses on the map, the oldest go first (0 = no limit)", 0, 60)
local cvCorpseTime = CreateConVar("hg_corpse_time", "0", FCVAR_ARCHIVE, "Seconds a corpse stays (0 = the whole round)", 0, 1800)
local cvDrops = CreateConVar("hg_drop_max", "60", FCVAR_ARCHIVE, "Most dropped weapons on the map, the oldest go first (0 = no limit)", 0, 200)
local cvDropTime = CreateConVar("hg_drop_time", "0", FCVAR_ARCHIVE, "Seconds a dropped weapon stays (0 = the whole round)", 0, 1800)

-- Dead bodies, dropped weapons and pieces that lie still, but not still enough for the engine: they
-- rock a hair on a step or on each other for the whole round, and all of it is worked out on every
-- tick. After a few seconds of that they are put to rest. Anything that touches them wakes them up
local cvRest = CreateConVar("hg_physics_rest", "1", FCVAR_ARCHIVE, "Bodies and things that hardly move any more come to rest", 0, 1)
local Used
local still = setmetatable({}, { __mode = "k" })
local function Rest(ent, n)
	local awake = false
	for i = 0, n - 1 do
		local phys = ent:GetPhysicsObjectNum(i)
		if IsValid(phys) and not phys:IsAsleep() then
			awake = true
			if phys:GetVelocity():LengthSqr() > 100 or phys:GetAngleVelocity():LengthSqr() > 900 then still[ent] = nil return end
		end
	end
	if not awake then still[ent] = nil return end
	local at = ent:GetPos()
	local s = still[ent]
	-- (slowly slipping down a slope is not lying still)
	if not s or s.at:DistToSqr(at) > 1 then still[ent] = { at = at, n = 0 } return end
	s.n = s.n + 1
	if s.n < 3 then return end
	still[ent] = nil
	for i = 0, n - 1 do
		local phys = ent:GetPhysicsObjectNum(i)
		if IsValid(phys) and phys:IsMotionEnabled() then phys:Sleep() end
	end
end
timer.Create("hg_physics_rest", 1, 0, function()
	if not cvRest:GetBool() then return end
	for _, class in ipairs({ "prop_ragdoll", "prop_physics", "weapon_*", "ent_*" }) do
		local body = class == "prop_ragdoll"
		for _, ent in ipairs(ents.FindByClass(class)) do
			local n = ent:GetPhysicsObjectCount()
			if n > 0 and ent:GetMoveType() == MOVETYPE_VPHYSICS and not IsValid(ent:GetParent()) and not ent:IsPlayerHolding()
				and not (body and (Used(ent) or ent:WaterLevel() > 0 or hg.Motor and hg.Motor.Get(ent) and not hg.Motor.Get(ent).idle)) and not (not body and ent:WaterLevel() > 0) then
				Rest(ent, n)
			else
				still[ent] = nil
			end
		end
	end
end)

local function Send(ply)
	local list = {}
	for _, e in ipairs(hg.PerfServer) do
		local c = GetConVar(e[1])
		if c then list[#list + 1] = { e[1], c:GetString() } end
	end
	net.Start("hg_perf_server")
	net.WriteUInt(#list, 6)
	for _, v in ipairs(list) do
		net.WriteString(v[1])
		net.WriteString(v[2])
	end
	net.Send(ply)
end

net.Receive("hg_perf_server", function(_, ply)
	if not ply:IsSuperAdmin() then return end
	local name, value = net.ReadString(), tonumber(net.ReadString())
	local e = allowed[name]
	if e and value and GetConVar(name) then
		if e[4] == "bool" then value = value ~= 0 and 1 or 0 else value = math.Clamp(value, e[5], e[6]) end
		RunConsoleCommand(name, tostring(value))
		timer.Simple(0.1, function() if IsValid(ply) then Send(ply) end end)
	elseif (ply.hgPerfAsk or 0) < CurTime() then
		ply.hgPerfAsk = CurTime() + 0.5
		Send(ply)
	end
end)

local function Oldest(list, max, time)
	if time <= 0 and (max <= 0 or #list <= max) then return end
	table.sort(list, function(a, b) return a:GetCreationTime() < b:GetCreationTime() end)
	local over, now = max > 0 and #list - max or 0, CurTime()
	for i, ent in ipairs(list) do
		if i <= over or time > 0 and now - ent:GetCreationTime() > time then ent:Remove() end
	end
end

-- somebody's body right now, held, or in the middle of something
function Used(rag)
	local ply = rag.ply
	if not IsValid(ply) then ply = rag:GetNWEntity("ply") end
	if IsValid(ply) and ply:IsPlayer() then
		if ply:Alive() and (ply.FakeRagdoll == rag or ply.OldRagdoll == rag) then return true end
		-- the last body of someone dead is what they are looking at
		if not ply:Alive() and ply:GetNWEntity("RagdollDeath") == rag and CurTime() - rag:GetCreationTime() < 60 then return true end
	end
	return IsValid(rag.Strangler) or rag.StrangleLocked or rag.LootingDisabled or rag:IsPlayerHolding()
end
hg.BodyInUse = Used -- (sv_crash_guard.lua)

timer.Create("hg_perf_leftovers", 2, 0, function()
	local max, time = cvCorpses:GetInt(), cvCorpseTime:GetFloat()
	if max > 0 or time > 0 then
		local list = {}
		for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
			if (rag.organism or IsValid(rag.ply)) and not Used(rag) then list[#list + 1] = rag end
		end
		Oldest(list, max, time)
	end

	max, time = cvDrops:GetInt(), cvDropTime:GetFloat()
	if max > 0 or time > 0 then
		local list = {}
		for _, wep in ents.Iterator() do
			-- only what a player dropped: loot placed on the map stays
			if wep:IsWeapon() and wep.hgDropped and not IsValid(wep:GetOwner()) and not wep:IsPlayerHolding() then list[#list + 1] = wep end
		end
		Oldest(list, max, time)
	end
end)

hook.Add("PlayerDroppedWeapon", "hg_perf_leftovers", function(_, wep)
	if IsValid(wep) then wep.hgDropped = true end
end)