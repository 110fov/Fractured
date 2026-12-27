local MODE = MODE

MODE.name = "dm_london"
MODE.PrintName = "Deathmatch London"
MODE.LootSpawn = false
MODE.GuiltDisabled = true
MODE.randomSpawns = true

MODE.ForBigMaps = false
MODE.Chance = 0.04

local radius = nil
local mapsize = 7500
-- MODE.MapSize = mapsize

util.AddNetworkString("dm_london_start")
util.AddNetworkString("dm_london_end")

function MODE:CanLaunch()
    return true//(zb.GetWorldSize() >= ZBATTLE_BIGMAP)
end

function MODE:Intermission()
	game.CleanUpMap()

	local poses = {}
	for k, ply in ipairs(player.GetAll()) do
		if ply:Team() == TEAM_SPECTATOR then
			continue
		end
		
		ApplyAppearance(ply)
		ply:SetupTeam(0)
		table.insert(poses, ply:GetPos())
	end

	local centerpoint = Vector(0, 0, 0)
	for i, pos in ipairs(poses) do
		centerpoint:Add(pos)
	end
	centerpoint:Div(#poses)

	local dist = 0
	for i, pos in ipairs(poses) do
		local dist2 = pos:Distance(centerpoint)
		if dist < dist2 then
			dist = dist2
		end
	end

	zonepoint = centerpoint
	zonedistance = dist
	
	net.Start("dm_london_start")
		net.WriteVector(zonepoint)
		net.WriteFloat(zonedistance)
	net.Broadcast()
end

function MODE:CheckAlivePlayers()
	local AlivePlyTbl = {
	}
	for _, ply in ipairs(player.GetAll()) do
		if not ply:Alive() then continue end
		if ply.organism and (ply.organism.incapacitated or ply.organism.dying) then continue end
		AlivePlyTbl[#AlivePlyTbl + 1] = ply
	end
	return AlivePlyTbl
end

function MODE:ShouldRoundEnd()
	-- nobody can swing during the 20s countdown, so nothing can be decided yet
	if (zb.ROUND_START or 0) + 20 > CurTime() then return false end
	local alive = zb:CheckAlive(true)
	if #alive <= 1 and (zb.ROUND_START or 0) + 40 > CurTime() then
		-- ended right after the countdown: say why in the server console
		local who = {}
		for _, ply in player.Iterator() do
			who[#who + 1] = ply:Nick() .. (ply:Alive() and ((ply.organism and ply.organism.incapacitated) and " (incapacitated)" or " (alive)") or " (dead)")
		end
		print("[dm_london] round over early, still fighting: " .. #alive .. "  |  " .. table.concat(who, ", "))
	end
	return #alive <= 1
end

-- Для понимания Все идет относительно позиции таблицы...
-- допустим есть tblweps["weapon_glock17"] он имеет первое заначение в таблице соотвествено нужно делать все относительно 1 позции других таблиц, аттачи на ставь, я сам просто скажешь какие.
local tblweps = {
    "weapon_glock17",
    "weapon_cz75",
    "weapon_deagle",
    "weapon_ar15",
    "weapon_sr25",
    "weapon_ptrd",
    "weapon_mp7",
	"weapon_p90", -- Голограф RMR, Глушитель 
	"weapon_doublebarrel_short",
	"weapon_akm", --Прицелы EOTech, ОКП-7 и другие прицелы типо RMR. Глушитель
	"weapon_remington870",
	"weapon_m4a1",-- Прицелы EOTech и другие колиматоры без оптики, Глушитель, Рукоядка, Такт.Блок.
	"weapon_mac11",
	"weapon_mp5", --Глушитель и прицел если ставиться 
	"weapon_m590a1",
	"weapon_draco",
	"weapon_uzi", 
	"weapon_tmp", --Глушитель, Прицел
	"weapon_xm1014",
	"weapon_saiga12",
	"weapon_svd", --Колиматоры
	"weapon_spas12",
	"weapon_hk416",-- Все атачменты как у гвардии
	"weapon_akmwreked",
	"weapon_hk_usp",-- Глушитель
	"weapon_glock18c",-- Большой магазин в 100% Глушитель и Прицелы  
	"weapon_skorpion",
	"weapon_tec9",
	"weapon_sg552",-- Прицелы
	"weapon_vector",-- Прицелы глушитель если ставиться
	"weapon_revolver2",
	"weapon_revolver357",
	"weapon_pkm",
	"weapon_ak74",-- Прицелы
	"weapon_ak74u" -- Прицелы
}

local tblatts = {
    {{"supressor4"},{"holo16","laser3"},{"holo15","laser1"},""},
    {{"supressor4"},{"supressor4"},""},
    "",
    {{"holo1","grip1","supressor2"},{"holo5","grip3","supressor2"},{"laser4","grip2"},{"laser4","supressor2"}},
    {{"holo1","laser2"},{"optic2"},{"holo8","supressor7"},{"holo5","supressor7"}},
    "",
    {{"holo1","supressor2"},{"holo5","supressor2"},{"laser4","supressor2"}},
	{{"holo15","supressor4"},{"laser1","supressor4"},{"holo14","supressor4"}},
	"",
	{{"holo6","supressor1"},{"holo4","laser1"},{"supressor1"}},
	"",
	{{"holo1","grip1","supressor2"},{"holo5","grip3","supressor2"},{"laser4","grip2"},{"laser4","supressor2"}},
	"",
	{{"supressor4"}},
	"",
	"",
	"",
	{{"optic8"},{"holo3"},{"holo4"}},
	"",
	"",
	{{"holo13"},{"holo6"},{"holo2"}},
	{{"supressor5"}},
	{{"holo1","grip1","supressor2"},{"holo5","grip3","supressor2"},{"laser4","grip2"},{"laser4","supressor2"}},
	"",
	{{"supressor3"}},
	{{"mag1","holo16"}},
	"",
	"",
	{{"optic8"},{"holo3"},{"holo4"}},
	{{"supressor4","holo3"},{"holo4"},{"holo7"}},
	"",
	"",
	"",
	"",
	"",
	""
}

local tblarmors = { 
    {"vest3","helmet1"},
    {"vest3","helmet1"},
    {"vest3","helmet1"},
    {"vest4","helmet1"},
    {"vest1","helmet1","nightvision1"},
    {},
    {"vest3","helmet1"},
	{"vest3","helmet1"},
	{"vest3","helmet1","mask1"},
	{"vest1","helmet1","nightvision1"},
	{"vest3","helmet1"},
	{"vest1","helmet1"},
	{"vest3","helmet1"},
	{"vest3","helmet1"},
	{"vest4","helmet1","mask1"},
	{"vest1","helmet1"},
	{"vest3","helmet1"},
	{"vest3","helmet1"},
	{"vest3","helmet1","mask1"},
	{"vest3","helmet1","mask1"},
	{"vest1","helmet1"},
	{"vest3","helmet1","mask1"},
	{"vest1","helmet1"},
	{"vest1","helmet1"},
	{"vest3","helmet1"},
	{"vest3","helmet1"},
	{"vest3","helmet1"},
	{"vest3","helmet1"},
	{"vest4","helmet1"},
	{"vest3","helmet1"},
	{"vest3","helmet1"},
	{"vest3","helmet1"},
	{"vest1","helmet1"},
	{"vest1","helmet1"},
	{"vest1","helmet1"},
	{"vest1","helmet1"},
}
local ammorandom = { -- здесб количество магазинов в запасе оружия.
    3,
    3,
    3,
    3,
    3,
    12,
    3,
	3,
	6,
	3,
	3,
	3,
	3,
	3,
	3,
	3,
	3,
	3,
	3,
	4,
	3,
	3,
	3,
	3,
	3,
	4,
	4,
	3,
	3,
	4,
	3,
	3,
	0,
	3,
	3,
	3,
}

local function MakeDissolver( ent, position, dissolveType )

    local Dissolver = ents.Create( "env_entity_dissolver" )
    timer.Simple(5, function()
        if IsValid(Dissolver) then
            Dissolver:Remove() -- backup edict save on error
        end
    end)

    Dissolver.Target = "dissolve"..ent:EntIndex()
    Dissolver:SetKeyValue( "dissolvetype", dissolveType )
    Dissolver:SetKeyValue( "magnitude", 0 )
    Dissolver:SetPos( position )
    Dissolver:SetPhysicsAttacker( ent )
    Dissolver:Spawn()

    ent:SetName( Dissolver.Target )
	--ent:TakeDamage(5000,ent,ent)

	ent:Fire("Open")
    Dissolver:Fire( "Dissolve", Dissolver.Target, 0 )
    Dissolver:Fire( "Kill", "", 0.1 )

    return Dissolver
end

-- Resolve inherited SWEP fields so the pool matches the spawnmenu's exact
-- "Weapons - Melee" category, including classes that inherit the category.
local function getWeaponField(class, listedWeapon, field)
	if listedWeapon[field] ~= nil then return listedWeapon[field] end
	local seen = {}
	for _ = 1, 12 do
		local stored = weapons.GetStored(class)
		if not stored then break end
		if stored[field] ~= nil then return stored[field] end
		local base = stored.Base
		if not isstring(base) or base == "" or seen[base] then break end
		seen[base] = true
		class = base
	end
end

-- Build the pool from every spawnmenu melee-section weapon that isn't admin-only.
-- Everyone receives the same randomly picked weapon for the round.
local function buildMeleePool()
	local pool = {}
	local seen = {}
	for _, wep in pairs(weapons.GetList()) do
		local class = wep.ClassName
		if not class then continue end
		if seen[class] then continue end
		local category = getWeaponField(class, wep, "Category")
		if category ~= "Weapons - Melee" then continue end
		if getWeaponField(class, wep, "AdminOnly") then continue end
		if getWeaponField(class, wep, "Spawnable") == false then continue end
		seen[class] = true
		pool[#pool + 1] = class
	end
	table.sort(pool)
	return pool
end

local function pickMeleeWeapon()
	local pool = buildMeleePool()
	if #pool == 0 then return nil end
	return pool[math.random(#pool)]
end

-- Deathmatch London: every fighter gets their OWN random blade and no armour.
-- Hand-picked (the weapons' DMG_SLASH tag also covers crowbars, pots and
-- skateboards); anything not installed on the server is skipped.
local LONDON_BLADES = {
	"weapon_pocketknife", "weapon_kitchenknife", "weapon_buck200knife", "weapon_sogknife",
	"weapon_melee", "weapon_bayonet", "weapon_tridagger", "weapon_scalpel", "weapon_hg_razor",
	"weapon_hg_cleaver", "weapon_hg_machete", "weapon_hg_kukri", "weapon_hg_taiga",
	"weapon_hg_boxcutter", "weapon_hg_sickle",
	"weapon_hg_katana", "weapon_hg_zweihander", "weapon_hg_glassshard_taped",
}

local function LondonBladePool()
	local pool = {}
	for _, class in ipairs(LONDON_BLADES) do
		if weapons.GetStored(class) then pool[#pool + 1] = class end
	end
	return pool
end

function MODE:RoundStart()
	local blades = LondonBladePool()

	for _, ply in player.Iterator() do
		if not ply:Alive() then continue end
		ply:SetSuppressPickupNotices(true)
		ply.noSound = true
		ply:Give("weapon_hands_sh")

		local inv = ply:GetNetVar("Inventory")
		inv["Weapons"]["hg_sling"] = true
		ply:SetNetVar("Inventory", inv)

		local bladeClass = #blades > 0 and blades[math.random(#blades)] or nil
		local blade = bladeClass and ply:Give(bladeClass) or nil
		if IsValid(blade) then ply:SelectWeapon(bladeClass) end

		-- no armour in London
		ply:Give("weapon_walkie_talkie")
		ply:Give("weapon_bandage_sh")
		ply:Give("weapon_tourniquet")

		if ply.organism then
			ply.organism.recoilmul = 0.5
		end

		local p = ply
		timer.Simple(0.1, function()
			if IsValid(p) then p.noSound = false end
		end)

		ply:SetSuppressPickupNotices(false)
		zb.GiveRole(ply, "Fighter", Color(190, 15, 15))
		ply:SetNetVar("CurPluv", "pluvboss")
	end
end

hook.Add("Player Think","bober_dm_london",function(ply)
	local rnd = CurrentRound()
	if not rnd or rnd.name != "dm_london" then return end
	if zb.ROUND_STATE ~= 1 then return end
	if (zb.ROUND_START or CurTime()) + 20 > CurTime() then return end
	
	local pos = zonepoint
	local radius = MODE.GetZoneRadius()
	local radiussqr = radius * radius
	
	if ply:Alive() and (pos:DistToSqr(ply:GetPos()) > radiussqr) then
		if IsValid(ply.FakeRagdoll) then
			MakeDissolver(ply.FakeRagdoll,ply.FakeRagdoll:GetPos(),0)
		else
			hg.LightStunPlayer(ply)
		end
	end
end)

function MODE:GiveWeapons()
end

function MODE:GiveEquipment()
end

function MODE:RoundThink()
end

function MODE:PlayerDeath(_,ply)
	if zb.ROUND_STATE == 1 then
		ply:GiveSkill(-0.1)
	end
end

function MODE:CanSpawn()
end

function MODE:EndRound()
	local playersharm = {}
	for ply, tbl in pairs(zb.HarmDone) do
		for attacker, harm in pairs(tbl) do
			playersharm[attacker] = (playersharm[attacker] or 0) + harm
		end
	end

	local most_violent_player
	local curharm = 0
	for ply, harm in pairs(playersharm) do
		if harm > curharm then
			most_violent_player = ply
			curharm = harm
		end
	end

	timer.Simple(2,function()
		net.Start("dm_london_end")
		local ent = zb:CheckAlive(true)[1]
		
		if IsValid(ent) then
			ent:GiveExp(math.random(150,200))
			ent:GiveSkill(math.Rand(0.2,0.3))
		end

		if IsValid(most_violent_player) then
			most_violent_player:GiveExp(math.random(150,200))
			most_violent_player:GiveSkill(math.Rand(0.2,0.3))
		end

		net.WriteEntity(IsValid(ent) and ent:Alive() and ent or NULL)
		net.WriteEntity(IsValid(most_violent_player) and most_violent_player or NULL)
		net.Broadcast()
	end)
end
