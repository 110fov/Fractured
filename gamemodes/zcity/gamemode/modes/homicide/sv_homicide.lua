local MODE = MODE
resource.AddSingleFile("sound/fragile.mp3")
MODE.start_time = 1
MODE.end_time = 23.5 -- round end card screen: ~20s on screen after it opens (2s in)
 
MODE.ROUND_TIME = 600
 
MODE.randomSpawns = true

MODE.shouldfreeze = true

MODE.PoliceAllowed = false
MODE.OverrideSpawn = true

MODE.LootSpawn = true
MODE.LootOnTime = true

MODE.Chance = 0.2 -- this is mostly unused
MODE.LootDivTime = 500

function MODE:SetupChances()
	for name, tbl in pairs(MODE.Types) do
		zb.ModesChances[name] = zb.ModesChances[name] or tbl.Chance
	end
end

MODE.LootTable = {
	{40, {
		{15,"weapon_smallconsumable"},
		{12,"weapon_bigconsumable"},
		{8,"weapon_tourniquet"},
		{5,"weapon_hg_scissors"},
		{8,"weapon_bandage_sh"},
		{7,"weapon_ducttape"},
		{6,"weapon_painkillers"},
		{5,"weapon_bloodbag"},
		{4,"weapon_walkie_talkie"},
		{3,"hg_flashlight"},
		{3,"weapon_bigbandage_sh"},
		{2,"weapon_medkit_sh"},

		{1,"weapon_matches"},

		{1,"weapon_morphine"},
		{0.2,"weapon_mannitol"},
		{0.8,"weapon_naloxone"},
		{0.8,"weapon_fentanyl"}, {0.6,"weapon_heroin"}, {2,"weapon_tzp"}, {2,"weapon_hg_beer"}, {1,"weapon_hg_wine"}, {1,"weapon_hg_whiskey"}, {3,"weapon_hg_cigs"}, {0.8,"weapon_ketamine"}, {0.6,"weapon_thebaine"}, {0.6,"weapon_oxymorphone"}, {0.35,"weapon_hg_pepperspray"},
		{0.9,"weapon_betablock"},
		{0.8,"weapon_adrenaline"},
		{0.5,"weapon_needle"},
		{0.5,"weapon_thiamine"},
		{0.8,"weapon_zippo_tpik"},
		{2.5,"weapon_hg_bottlewater"},
		{2,"weapon_hg_milkbig"},

		{0.27, "ent_armor_helmet2"},
	}},
	{20,{
		{12,"weapon_hammer"},
		{8,"ent_ammo_nails"}, -- for the hammer (barricading)
		{6,"weapon_brick"},
		{10,"weapon_pocketknife"},
		{6,"weapon_hg_boxcutter"},
		{4,"weapon_hg_rollingpin"},
		{4,"weapon_screwdriver"},
		{4,"weapon_kitchenknife"},
		{4,"weapon_pan"},
		{3,"weapon_hg_wrench"},
		{3,"weapon_hg_bottle"},
		{2,"weapon_hg_mug"},
		{2,"weapon_hg_metalpot"},
		{2,"weapon_hg_cuestick"},
		{2,"weapon_golfclub"},
		{2,"weapon_chair_leg"},
		{1.5,"weapon_table_leg"},
		{0.4,"weapon_handcuffs"},
		{3,"weapon_hg_swissknife"},

		{4,"weapon_bat"},
		{4,"weapon_hg_treebranch"},
		{6,"hg_melee_belt"}, -- a little more common than the bat
		{4,"weapon_leadpipe"},
		{3,"weapon_hg_extinguisher"},

		{2,"weapon_hg_crowbar"},
		{1,"weapon_hatchet"},
		{0.9,"weapon_hg_axe"},
		{0.5,"weapon_hg_machete"},
		{0.4,"weapon_hg_sledgehammer"},

		{1.5,"hg_brassknuckles"},
		{0.6,"weapon_hg_cleaver"},
		{0.6,"weapon_hg_sickle"},
		{0.45,"weapon_hg_hookedwrench"},
		{0.45,"weapon_hg_fubar"},
		{0.45,"weapon_hg_kukri"},
		{0.4,"weapon_hg_spear"},
		{0.3,"weapon_hg_spear_pro"},
		{0.18,"weapon_hg_katana"},
		{0.18,"weapon_hg_mace"},
		{0.15,"weapon_hg_shovel"},
	}},
	{11,{
		{10,"*sight*"},
		{7,"*barrel*"},

		{7,"ent_armor_helmet7"},
		{5,"ent_armor_vest7"},
		{8, "ent_armor_helmet2"},
	}},
	{9,{
		{6,"*sight*"},
		{5,"*barrel*"},

		{15,"weapon_mp-80"},
		{8,"weapon_makarov"},
		{7,"weapon_ruger"},
		{4,"weapon_revolver2"},
		{4,"weapon_px4beretta"},
		{3.5,"weapon_m1911"},
		{3,"weapon_m9beretta"},
		{2,"weapon_fn45"},
	}},
	{6, {
		{9,"weapon_hk_usp"},
		{9,"weapon_glock17"},
		{9,"weapon_cz75"},
		{9,"weapon_px4beretta"},

		{6,"weapon_deagle"},
		{6,"weapon_colt9mm"},

		{5,"weapon_doublebarrel_short"},
		{5,"weapon_doublebarrel"},
		{4, "weapon_flintlock"},
	}},
	{4,{
		{5,"ent_armor_vest3"},
		{5,"ent_armor_helmet1"},
		{2,"ent_armor_vest4"},
		{2, "ent_armor_helmet5"},
	}},
	{2, {
		{4,"weapon_remington870"},

		{4,"weapon_hg_molotov_tpik"},
		{4,"weapon_hg_pipebomb_tpik"},

		{3,"weapon_mini14"},
		{3,"weapon_kar98"},
		{3,"weapon_ar_pistol"},
		{3,"weapon_draco"},
		{3,"weapon_mp5"},
		{3,"weapon_m16a2"},

		{2,"weapon_mp7"},
		{2,"weapon_ar15"},
		{2,"weapon_ac556"},

		{1,"weapon_vpo136"},
		{1,"weapon_musket"},
		{1,"weapon_vpo136"},
		{1,"weapon_sr25"},
	}},
}

MODE.LootTableStandard = {
	{65, {
		{15,"weapon_smallconsumable"},
		{12,"weapon_bigconsumable"},
		{8,"weapon_tourniquet"},
		{5,"weapon_hg_scissors"},
		{8,"weapon_bandage_sh"},
		{7,"weapon_ducttape"},
		{6,"weapon_painkillers"},
		{5,"weapon_bloodbag"},
		{4,"hg_flashlight"},
		{2,"weapon_tzp"}, {2,"weapon_hg_beer"}, {1,"weapon_hg_wine"}, {1,"weapon_hg_whiskey"}, {3,"weapon_hg_cigs"}, {0.8,"weapon_morphine"}, {0.6,"weapon_fentanyl"}, {0.5,"weapon_heroin"}, {0.7,"weapon_ketamine"}, {0.5,"weapon_thebaine"}, {0.5,"weapon_oxymorphone"}, {0.7,"weapon_adrenaline"}, {0.6,"weapon_naloxone"}, {0.35,"weapon_hg_pepperspray"},
		{1,"weapon_matches"},--for dumbasses
		{0.6,"weapon_zippo_tpik"},
		{3,"weapon_hg_bottlewater"},
		{2.5,"weapon_hg_milkbig"},
		{1.5,"weapon_bigbandage_sh"},
		{1,"weapon_medkit_sh"},
		{0.5,"weapon_needle"},
		{0.5,"weapon_thiamine"},
		{0.6,"weapon_betablock"},
	}},
	{35, {
		{1,"weapon_hammer"},
		{0.7,"ent_ammo_nails"}, -- for the hammer (barricading)
		{1,"weapon_brick"},
		{1,"weapon_pocketknife"},
		{0.6,"weapon_hg_boxcutter"},
		{0.4,"weapon_hg_rollingpin"},
		{0.45,"weapon_screwdriver"},
		{0.4,"weapon_kitchenknife"},
		{0.5,"weapon_pan"},
		{0.3,"weapon_hg_wrench"},
		{0.4,"weapon_hg_bottle"},
		{0.35,"weapon_hg_mug"},
		{0.35,"weapon_hg_metalpot"},
		{0.25,"weapon_hg_cuestick"},
		{0.2,"weapon_golfclub"},
		{0.3,"weapon_chair_leg"},
		{0.2,"weapon_table_leg"},
		{0.03,"weapon_handcuffs"},
		{0.3,"weapon_hg_swissknife"},
		{0.32,"weapon_bat"},
		{0.32,"weapon_hg_treebranch"},
		{0.48,"hg_melee_belt"}, -- a little more common than the bat
		{0.3,"weapon_leadpipe"},

		{0.15,"weapon_hg_extinguisher"},
		{0.14,"weapon_hg_crowbar"},

		{0.12,"weapon_hatchet"},
		{0.12,"hg_brassknuckles"},
		{0.10,"weapon_hg_axe"},
		{0.09,"weapon_hg_sledgehammer"},
		{0.07,"weapon_hg_machete"},
		{0.07,"weapon_hg_cleaver"},
		{0.07,"weapon_hg_sickle"},
		{0.05,"weapon_hg_hookedwrench"},
		{0.05,"weapon_hg_fubar"},
		{0.05,"weapon_hg_kukri"},
		{0.05,"weapon_hg_spear"},
		{0.04,"weapon_hg_spear_pro"},
		{0.025,"weapon_hg_katana"},
		{0.025,"weapon_hg_mace"},
		{0.02,"weapon_hg_shovel"},
	}},
}

-- the MPL50 comes with an addon of its own: only on servers that have it
do
	local big, standard = MODE.LootTable, MODE.LootTableStandard
	hook.Add("InitPostEntity", "hmcd_loot_mpl50", function()
		if not weapons.GetStored("weapon_mpl50") then return end
		for _, d in ipairs({ { big, 0.45 }, { standard, 0.05 } }) do
			for _, tier in ipairs(d[1]) do
				local melee, has = false, false
				for _, item in ipairs(tier[2]) do
					if item[2] == "weapon_hg_fubar" then melee = true end
					if item[2] == "weapon_mpl50" then has = true end
				end
				if melee and not has then table.insert(tier[2], { d[2], "weapon_mpl50" }) end
			end
		end
	end)
end

-- MODE.TraitorWords = {
	-- "пистолет",
	-- "трейтор",
	-- "ганмен",
	-- "калаш (винтовка)",
	-- "бомба",
	-- "цианид",
	-- "нож",
	-- "труба",
	-- "топор",
	-- "юсп (пистолет)",
	-- "арка (винтовка)",
	-- "каряк (винтовка)",
	-- "граната",
	-- "улица",
	-- "здание",
	-- "патроны",
	-- "бинт",
	-- "аптечка",
	-- "обезболивающее",
	-- "дробовик",
-- }

MODE.TraitorWordsAdjectives = {
	"pretty",
	"sad",
	"bad",
	"cool",
	"happy",
	"ugly",
	"funny",
	"red",
	"green",
	"blue",
	"yellow",
	"orange",
	"cyan",
	"pink",
	"mesmerizing",
	"",	--; да да
}

MODE.TraitorWords = {
	"crate",
	"death",
	"man",
	"revolver",
	"door",
	"pistol",
	"traitor",
	"gunman",
	"ak rifle",
	"bomb",
	"cyanide",
	"knife",
	"pipe",
	"axe",
	"usp pistol",
	"ar15 rifle",
	"kar98k rifle",
	"grenade",
	"outside",
	"building",
	"ammo",
	"bandage",
	"medkit",
	"painkillers",
	"shotgun",
	"melancholic",
	"poison",
	"murder",
}

MODE.TraitorActions = {
	"punch air or walls",
	"jump",
	"crouch",
	"ragdoll randomly",
	"spin around",
}

SetGlobalBool("RolesPlus_Enable", true)

util.AddNetworkString("HMCDPoliceRole")
util.AddNetworkString("HMCD(StartPlayersRoleSelection)")
util.AddNetworkString("HMCD(EndPlayersRoleSelection)")
util.AddNetworkString("HMCD(SetSubRole)")
util.AddNetworkString("hmcd_announce_traitor_lose")

--\\Loadout sync
--; userinfo convars are truncated by the engine (~256 bytes), so the client also sends the full loadout string over the net
util.AddNetworkString("HG_LoadoutSync")

local LoadoutSyncCache = {}

MODE.GetSyncedLoadout = function(ply, roleId)
	local plyCache = LoadoutSyncCache[ply]
	if not plyCache then return end
	return plyCache[roleId]
end

net.Receive("HG_LoadoutSync", function(_len, ply)
	if not IsValid(ply) then return end
	local roleId = net.ReadString()
	local data = net.ReadString()
	if roleId == "" or #data > 8192 then return end
	LoadoutSyncCache[ply] = LoadoutSyncCache[ply] or {}
	LoadoutSyncCache[ply][roleId] = data
end)

hook.Add("PlayerDisconnected", "HG_LoadoutSyncClear", function(ply)
	LoadoutSyncCache[ply] = nil
end)
--//

MODE.Type = MODE.Type or "standard"
MODE.Types = MODE.Types or {}
MODE.Types.standard = {
	Chance = 0.2,
	-- fractured: standard runs on every map size
	ChanceFunction = function() return zb.ModesChances["standard"] or zb.modes["hmcd"].Types.standard.Chance end,
	LootTable = MODE.LootTableStandard,
	Messages = {
		[3] = "Everyone died.",
		[1] = "The murderer has killed everyone.",
		[0] = "The murderer was",
	},
	Message = "The murderer was ",
	TraitorLoot = function(ply)
		ply:Give("weapon_buck200knife")
		ply:Give("weapon_hg_type59_tpik")
		ply:Give("weapon_adrenaline")
		ply:Give("weapon_hg_shuriken")
		ply:Give("weapon_hg_smokenade_tpik")
		ply:Give("weapon_traitor_ied")
		ply:Give("weapon_traitor_poison1")
		ply:Give("weapon_traitor_poison2")
		ply:Give("weapon_traitor_poison3")
		ply:Give("weapon_traitor_poison_consumable")
		ply:Give("weapon_traitor_suit")
		local wep = ply:Give("weapon_zoraki")
		timer.Simple(1,function() wep:ApplyAmmoChanges(2) end)

		ply.organism.stamina.range = 220

		local inv = ply:GetNetVar("Inventory")
		inv["Weapons"]["hg_flashlight"] = true
		ply:SetNetVar("Inventory",inv)
	end,
	GunManLoot = function(ply)
		if MODE.ApplyHeroLoadout then
			MODE.ApplyHeroLoadout(ply)
			return
		end
		ply:Give("weapon_px4beretta")
		ply.organism.recoilmul = 1
	end,
	PoliceTime = 220,
	SkillIssue = 4,
	PoliceAllowed = true,
	PoliceEquipment = function(ply)
		ply:SetPlayerClass("police")
		local glock = ply:Give("weapon_glock17")
		ply:GiveAmmo(glock:GetMaxClip1() * 3,glock:GetPrimaryAmmoType(),true)
		if math.random(0,1) then
			hg.AddAttachmentForce(ply,glock,"holo16")
		end

		if math.random(0,1) then
			hg.AddAttachmentForce(ply,glock,"laser3")
		end

		ply:Give("weapon_medkit_sh")
		ply:Give("weapon_walkie_talkie")
		ply:Give("weapon_naloxone")
		ply:Give("weapon_painkillers")
		ply:Give("weapon_handcuffs")
		ply:Give("weapon_handcuffs_key")
		ply:Give("weapon_hg_pepperspray")
		ply:Give("weapon_hg_tonfa")
		
		local gun = ply:Give("weapon_taser")
		ply:GiveAmmo(gun:GetMaxClip1() * 3,gun:GetPrimaryAmmoType(),true)

		hg.AddArmor(ply, {"vest2"})

		local hands = ply:Give("weapon_hands_sh")
		ply:SetActiveWeapon( hands )

		local inv = ply:GetNetVar("Inventory")
		inv["Weapons"]["hg_flashlight"] = true
		ply:SetNetVar("Inventory",inv)
		ply.organism.recoilmul = 0.8

		ply:SetNetVar("CurPluv", "pluvberet")

		zb.GiveRole(ply, "Police Officer", Color(15,15,255))
	end
}
-- Fragile uses standard homicide roles/loadouts, but unconscious victims die
-- from a snapped neck.
MODE.Types.fragile = table.Copy(MODE.Types.standard)
MODE.Types.fragile.Chance = 0.03
MODE.Types.fragile.ChanceFunction = function()
	return (zb.GetWorldSize() < ZBATTLE_BIGMAP)
		and (zb.ModesChances["fragile"] or MODE.Types.fragile.Chance) or 0
end

local function IsFragileHomicideActive()
	if MODE.Type ~= "fragile" or not zb then return false end
	local active = zb.CROUND_MAIN or zb.CROUND
	return active == "hmcd" or active == "fragile"
end

-- Fragile unconscious handling (otrub -> neck snap -> death) lives in
-- lua/homigrad/sh_fragile.lua ("HG_FragileOtrubWatch"). This hook here only
-- fired on the needotrub path and missed head-hit knockouts, which set otrub
-- directly, so it was replaced by the watcher there.

-- Wild West: the player's own model, face and name in a sand-coloured suit and a stetson
local function CowboyLook(app)
	app.AClothes = { main = "formal", pants = "formal", boots = "formal" }
	app.AColor = Color(255, 176, 137)
	local worn = { "stetson" }
	for _, uid in ipairs(istable(app.AAttachments) and app.AAttachments or {}) do
		local acc = hg.Accessories and hg.Accessories[uid]
		if acc and uid ~= "none" and uid ~= "stetson" and acc.placement ~= "head" then worn[#worn + 1] = uid end
	end
	app.AAttachments = worn
	return app
end

-- Asked by the appearance system (new_appearance/sv_init.lua) whenever somebody
-- is dressed during a homicide round. Every other type keeps the player's own look.
function MODE:PlayerAppearance(ply, app)
	if self.Type == "wildwest" then return CowboyLook(app) end
end

MODE.Types.wildwest = {
	Chance = 0.05,
	ChanceFunction = function() return (zb.GetWorldSize() < ZBATTLE_BIGMAP) and (zb.ModesChances["wildwest"] or zb.modes["hmcd"].Types.wildwest.Chance) or 0 end,
	LootTable = MODE.LootTableStandard,
	Messages = {
		[3] = "The dead silence fills the empty city...",
		[1] = "The town has fallen into the hands of crime.",
		[0] = "The law was settled once again. The bastard is",
	},
	Message = "The criminal was ",
	TraitorLoot = function(ply)
		ply:Give("weapon_sogknife")
		ply:Give("weapon_hg_type59_tpik")
		ply:Give("weapon_adrenaline")
		local revolver = ply:Give(math.random(2) == 2 and "weapon_winchester" or "weapon_revolver2")
		if IsValid(revolver) then
			ply:GiveAmmo(revolver:GetMaxClip1() * 1,revolver:GetPrimaryAmmoType(),true)
		end
		ply:Give("weapon_traitor_ied")
		ply:Give("weapon_hg_molotov_tpik")
		ply:Give("weapon_hg_smokenade_tpik")

		ply.organism.recoilmul = 1.0
		ply.organism.stamina.range = 220

		ply:SetNetVar("CurPluv", "pluvfancy")

		local inv = ply:GetNetVar("Inventory") or {}
		inv["Weapons"] = inv["Weapons"] or {}
		inv["Weapons"]["hg_sling"] = true
		ply:SetNetVar("Inventory",inv)
	end,
    /*local tMdl = APmodule.PlayerModels[1][tbl.AModel] or APmodule.PlayerModels[2][tbl.AModel] or tbl.AModel
    ply:SetModel(istable(tMdl) and tMdl.mdl or tMdl)

    local clr = tbl.AColor
    if ply.SetPlayerColor then
        ply:SetPlayerColor(Vector(clr.r / 255,clr.g / 255,clr.b / 255))
    end
    ply:SetNWVector( "PlayerColor", Vector(clr.r / 255,clr.g / 255,clr.b / 255) )

    ply:SetSubMaterial()

    local mats = ply:GetMaterials()
    if istable(tMdl) then
        for k, v in pairs(tMdl.submatSlots) do
            local slot = 1
            for i = 1, #mats do
                if mats[i] == v then slot = i-1 break end
            end
            ply:SetSubMaterial(slot, hg.Appearance.Clothes[tMdl.sex and 2 or 1][tbl.AClothes[k]] )*/

	GunManLoot = function(ply)
		for k,v in player.Iterator() do
			if v.isTraitor then continue end
			if v.isGunner then
				v:Give("weapon_winchester")
				v:Give("weapon_revolver357")
				v:Give("weapon_handcuffs")
				v:Give("weapon_handcuffs_key")
				v:Give("weapon_hg_pepperspray")
			else
				local guns = {
					"weapon_winchester",
					"weapon_revolver2",
					"weapon_doublebarrel",
					"weapon_doublebarrel_short"
				}

				local weapon = v:Give(guns[math.random(#guns)], true)
				weapon:SetClip1(weapon:GetMaxClip1())
			end

			v:SetNetVar("CurPluv", "pluvfancy")

			local inv = v:GetNetVar("Inventory")
			inv["Weapons"] = inv["Weapons"] or {}
			inv["Weapons"]["hg_sling"] = true
			v:SetNetVar("Inventory",inv)
		end
	end,
	PoliceTime = 220,
	PoliceAllowed = false,
	SkillIssue = 3,
	PoliceEquipment = function(ply)
		ply:SetPlayerClass("police")
		local glock = ply:Give("weapon_glock17")
		ply:GiveAmmo(glock:GetMaxClip1() * 3,glock:GetPrimaryAmmoType(),true)
		if math.random(0,1) then
			hg.AddAttachmentForce(ply,glock,"holo16")
		end

		if math.random(0,1) then
			hg.AddAttachmentForce(ply,glock,"laser3")
		end

		ply:Give("weapon_medkit_sh")
		ply:Give("weapon_walkie_talkie")
		ply:Give("weapon_naloxone")
		ply:Give("weapon_painkillers")
		ply:Give("weapon_handcuffs")
		ply:Give("weapon_handcuffs_key")
		ply:Give("weapon_hg_pepperspray")
		ply:Give("weapon_hg_tonfa")

		local gun = ply:Give("weapon_taser")
		ply:GiveAmmo(gun:GetMaxClip1() * 3,gun:GetPrimaryAmmoType(),true)

		hg.AddArmor(ply, {"vest2"})

		local hands = ply:Give("weapon_hands_sh")
		ply:SetActiveWeapon( hands )

		local inv = ply:GetNetVar("Inventory")
		inv["Weapons"]["hg_flashlight"] = true
		ply:SetNetVar("Inventory",inv)

		ply:SetNetVar("CurPluv", "pluvberet")

		zb.GiveRole(ply, "Police Officer", Color(15,15,255))
	end
}

MODE.Types.deception = {
	Chance = 0.02,
	ChanceFunction = function() return zb.ModesChances["deception"] or 0.02 end,
	LootTable = MODE.LootTableStandard,
	Messages = {
		[3] = "Everyone died.",
		[1] = "The murderer has killed everyone.",
		[0] = "The murderer was",
	},
	Message = "There was no traitor among us.",
	TraitorLoot = function(ply)
		-- No traitor equipment in deception mode
	end,
	GunManLoot = function(ply)
		-- No special gunman equipment in deception mode
	end,
	PoliceTime = 220,
	PoliceAllowed = true,
	SkillIssue = 4,
	PoliceEquipment = function(ply)
		ply:SetPlayerClass("police")
		local glock = ply:Give("weapon_glock17")
		ply:GiveAmmo(glock:GetMaxClip1() * 3,glock:GetPrimaryAmmoType(),true)
		if math.random(0,1) then
			hg.AddAttachmentForce(ply,glock,"holo16")
		end

		if math.random(0,1) then
			hg.AddAttachmentForce(ply,glock,"laser3")
		end

		ply:Give("weapon_medkit_sh")
		ply:Give("weapon_walkie_talkie")
		ply:Give("weapon_naloxone")
		ply:Give("weapon_painkillers")
		ply:Give("weapon_handcuffs")
		ply:Give("weapon_handcuffs_key")
		ply:Give("weapon_hg_pepperspray")
		ply:Give("weapon_hg_tonfa")

		local gun = ply:Give("weapon_taser")
		ply:GiveAmmo(gun:GetMaxClip1() * 3,gun:GetPrimaryAmmoType(),true)

		hg.AddArmor(ply, {"vest2"})

		local hands = ply:Give("weapon_hands_sh")
		ply:SetActiveWeapon( hands )

		local inv = ply:GetNetVar("Inventory")
		inv["Weapons"]["hg_flashlight"] = true
		ply:SetNetVar("Inventory",inv)
		ply.organism.recoilmul = 0.8

		ply:SetNetVar("CurPluv", "pluvberet")

		zb.GiveRole(ply, "Police Officer", Color(15,15,255))
	end
}

MODE.Types.suicidelunatic = {
	Chance = 0.03,
	ChanceFunction = function() return (zb.GetWorldSize() < ZBATTLE_BIGMAP) and (zb.ModesChances["suicidelunatic"] or 0.03) or 0 end,
	LootTable = MODE.LootTableStandard,
	Messages = {
		[3] = "The lunatic has accomplished his task.",
		[1] = "The lunatic has eliminated everyone.",
		[0] = "The lunatic was",
	},
	Message = "The lunatic was ",
	TraitorLoot = function(ply)
		ply:Give("weapon_bombvest")
		ply:Give("weapon_sogknife")
		ply:Give("weapon_hammer")
		ply:Give("weapon_ducttape")
		ply:Give("weapon_hg_type59_tpik")
		ply:Give("weapon_hg_pipebomb_tpik")
		ply:Give("weapon_hg_molotov_tpik")
		ply:Give("weapon_hg_throwingknife")
		ply:Give("weapon_adrenaline")

		ply.organism.stamina.range = 250
		ply.organism.recoilmul = 0.9

		local inv = ply:GetNetVar("Inventory") or {}
		inv["Weapons"] = inv["Weapons"] or {}
		inv["Weapons"]["hg_flashlight"] = true
		ply:SetNetVar("Inventory",inv)
	end,
	GunManLoot = function(ply)
		ply:Give("weapon_px4beretta")
		ply.organism.recoilmul = 1
	end,
	PoliceTime = 180,
	PoliceAllowed = true,
	SkillIssue = 5,
	PoliceEquipment = function(ply)
		ply:SetPlayerClass("police")
		local glock = ply:Give("weapon_glock17")
		ply:GiveAmmo(glock:GetMaxClip1() * 3,glock:GetPrimaryAmmoType(),true)
		if math.random(0,1) then
			hg.AddAttachmentForce(ply,glock,"holo16")
		end

		if math.random(0,1) then
			hg.AddAttachmentForce(ply,glock,"laser3")
		end

		ply:Give("weapon_medkit_sh")
		ply:Give("weapon_walkie_talkie")
		ply:Give("weapon_naloxone")
		ply:Give("weapon_painkillers")
		ply:Give("weapon_handcuffs")
		ply:Give("weapon_handcuffs_key")
		ply:Give("weapon_hg_pepperspray")
		ply:Give("weapon_hg_tonfa")

		local gun = ply:Give("weapon_taser")
		ply:GiveAmmo(gun:GetMaxClip1() * 3,gun:GetPrimaryAmmoType(),true)

		hg.AddArmor(ply, {"vest3"})

		local hands = ply:Give("weapon_hands_sh")
		ply:SetActiveWeapon( hands )

		local inv = ply:GetNetVar("Inventory")
		inv["Weapons"]["hg_flashlight"] = true
		ply:SetNetVar("Inventory",inv)
		ply.organism.recoilmul = 0.8

		ply:SetNetVar("CurPluv", "pluvberet")

		zb.GiveRole(ply, "Police Officer", Color(15,15,255))
	end
}

local modes = {
	"standard",
	"fragile",
	"wildwest",
	"deception",
	"suicidelunatic",
}

-- Deception has no actual traitor, so don't punish players for killing "innocents"
function MODE.GuiltCheck(Attacker, Victim, add, harm, amt)
	if MODE.Type == "deception" then
		return 0, false
	end

	if MODE.Type == "confusion" then
		-- Confusion: karma loss is halved
		return 0.5, false
	end

	return 1, false
end

util.AddNetworkString("HMCD_RoundStart")

-- fractured: a round type whose traitors are not a team and must not learn who the
-- others are (Rivals): nothing about one of them is ever sent to another
function MODE.TraitorsApart()
	local info = MODE.Types and MODE.Types[MODE.Type]
	return info and info.TraitorsApart or false
end

function MODE:GetPlySpawn(ply)
end

function MODE:SubModes()
	return modes
end

-- A variant round can end up on the base homicide table (or a table whose
-- Types copy was replaced), so look through the owning mode and then every
-- registered mode before falling back to generic round-end text.
local function GetModeTypeInfo(mode)
	if not mode then return end

	local typeInfo = istable(mode.Types) and mode.Types[mode.Type]
	if istable(typeInfo) then return typeInfo end

	if mode.BaseClass and istable(mode.BaseClass.Types) then
		typeInfo = mode.BaseClass.Types[mode.Type]
		if istable(typeInfo) then return typeInfo end
	end

	for _, other in pairs((zb and zb.modes) or {}) do
		if istable(other) and istable(other.Types) then
			typeInfo = other.Types[mode.Type]
			if istable(typeInfo) then return typeInfo end
		end
	end
end

local missingTypeWarned = {}
local function WarnMissingType(phase, mode)
	local key = phase .. ":" .. tostring(mode and mode.Type)
	if missingTypeWarned[key] then return end
	missingTypeWarned[key] = true
	ErrorNoHalt("[homicide] " .. phase .. ": missing type data for " .. tostring(mode and mode.Type) .. "\n")
end

-- How many traitors there are, the main one included (the others are assistants):
-- up to 10 players 1, from 11 on 2, from 16 on 3. Round types with their own number: TraitorCount
function hg.TraitorsFor(players)
	local count = players > 15 and 3 or players > 10 and 2 or 1
	return math.Clamp(count, 0, math.max(players - 1, 0))
end

function MODE:Intermission()
	game.CleanUpMap()

	local _, CROUND = CurrentRound()

	if not CROUND or CROUND == "hmcd" then
		CROUND = table.Random(self:SubModes())
	end

	self.Type = CROUND

	-- Keep the shared MODE table's Type in sync with the running round. Type
	-- gates in this file read the base MODE table, and for inherited mode
	-- variations (fear, disguised, confusion, ...) self is a different table,
	-- so without this sync those gates and the round-start net message would
	-- still report the last base type ("standard").
	MODE.Type = CROUND
	local player_count = 0

	for k, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR then continue end
		ply:KillSilent()

		ply.isPolice = false
		ply.isTraitor = false
		ply.isGunner = false
		ply.MainTraitor = false
		ply.SubRole = nil
		ply.Profession = nil

		ply:SetupTeam(0)

		ply.organism.recoilmul = DefaultSkillIssue
		player_count = player_count + 1
	end

	MODE.TraitorFrequency = nil
	MODE.TraitorWord = MODE.TraitorWords[math.random(1, #MODE.TraitorWords)]
	MODE.TraitorWordSecond = MODE.TraitorWords[math.random(1, #MODE.TraitorWords)]

	local traitors_needed = hg.TraitorsFor(player_count)

	-- Homicide Tension deliberately starts with a completely innocent lobby;
	-- the traitor(s) are rolled by the mode one minute into the round.
	if self.DelayedTraitorSelection or self.Type == "tension" then
		traitors_needed = 0
	end

	if(MODE.ShouldStartRoleRound())then
		traitors_needed = math.ceil(player_count / 9)
		
		if(player_count > 8 and math.random(1, 8) == 1)then
			traitors_needed = traitors_needed + 1
		end
	end

	if self.Type == "deception" then
		-- Deception assigns no real traitor: everyone is told they are
		-- the traitor and the "traitor" is pure paranoia.
		traitors_needed = 0
	end
	-- fractured: a round type can set its own traitor count (Undercover Cop: 1, or 2 from 8 players)
	do
		local ti = self.Types and self.Types[self.Type]
		if ti and ti.TraitorCount and player_count > 1 then
			traitors_needed = math.Clamp(tonumber(ti.TraitorCount(player_count)) or 1, 0, player_count - 1)
		end
	end
	-- Confusion DOES assign real traitors: everyone gets the identical
	-- round-start text, and only the round-end reveal says who actually
	-- was the traitor.

	MODE.TraitorExpectedAmt = traitors_needed
	local main_traitor = nil
	local traitors = {}

	-- local players = {}
	-- for i, ply in player.Iterator() do
	-- 	if ply.isTraitor or ply:Team() == TEAM_SPECTATOR then continue end

	-- 	players[#players + 1] = {ply, ply.Karma}
	-- end
	
	-- -- potom
	
	for i, ply in RandomPairs(player.GetAll()) do
		if ply.isTraitor or ply:Team() == TEAM_SPECTATOR then continue end
		if math.random(100) > (ply.Karma or 100) then continue end

		if traitors_needed > 0 then
			ply.isTraitor = true
			traitors_needed = traitors_needed - 1
			traitors[#traitors + 1] = ply

			-- (only the first one: the others are assistants)
			if not main_traitor then
				main_traitor = ply
				ply.MainTraitor = true
			end
		end
	end

	//MODE.NextRoundMainTraitors = MODE.NextRoundMainTraitors or {}
	for i, ply in RandomPairs(player.GetAll()) do
		if ply.isTraitor or ply:Team() == TEAM_SPECTATOR then continue end
		//if not MODE.NextRoundMainTraitors[ply:SteamID()] then continue end

		if traitors_needed > 0 then
			ply.isTraitor = true
			traitors_needed = traitors_needed - 1
			traitors[#traitors + 1] = ply
			
			if not main_traitor then
				main_traitor = ply
				ply.MainTraitor = true
			end
		end
	end

	if traitors_needed > 0 then
		for i, ply in RandomPairs(player.GetAll()) do
			if ply.isTraitor or ply:Team() == TEAM_SPECTATOR then continue end

			if traitors_needed > 0 then
				ply.isTraitor = true
				traitors_needed = traitors_needed - 1
				traitors[#traitors + 1] = ply

				if not main_traitor then
					main_traitor = ply
					ply.MainTraitor = true
				end
			end
		end
	end

	local typeInfo = GetModeTypeInfo(self)
	if not typeInfo then
		WarnMissingType("Intermission", self)
	end
	local policeTime = tonumber(typeInfo and typeInfo.PoliceTime) or 999999
	self.saved.PoliceTime = CurTime() + math.min(policeTime * (#player.GetAll() / 4), policeTime * 2.2)
	self.PoliceSpawned = false
	self.PoliceAllowed = typeInfo and typeInfo.PoliceAllowed or false

	-- RoundStart() uses this to tell whether the mode was actually prepared.
	-- The old check was `self.Type == nil`, but MODE.Type is initialized to
	-- "standard" when the file loads, so the first round after a map load
	-- skipped Intermission and had no traitor at all.
	MODE.roundPrepared = true

	for k, ply in player.Iterator() do
		if(MODE.ShouldStartRoleRound())then
			net.Start("HMCD_RoundStart")	--; TODO Structure description
				net.WriteBool(ply.isTraitor)	--; Is Traitor
				net.WriteBool(ply.isGunner)	--; Is Gunner
				net.WriteString(self.Type)	--; Round Type
				net.WriteBool(false)	--; Round Started
				net.WriteString("")	--; SubRole
				net.WriteBool(ply.MainTraitor == true)	--; MainTraitor

				if(ply.isTraitor)then
					net.WriteString(MODE.TraitorWord)
					net.WriteString(MODE.TraitorWordSecond)
					net.WriteUInt(MODE.TraitorExpectedAmt, MODE.TraitorExpectedAmtBits)
				else
					net.WriteString("")
					net.WriteString("")
					net.WriteUInt(0, MODE.TraitorExpectedAmtBits)
				end
				
				net.WriteString("")	--; Profession
			net.Send(ply)

			local role = self.Roles[self.Type][(ply.isTraitor and "traitor") or (ply.isGunner and "gunner") or "innocent"]

			zb.GiveRole(ply, role.name, role.color)
		end
	end

	--local pts = zb.GetMapPoints( "RandomSpawns" )
	
	local ent = ents.Create("prop_ragdoll")
	local appearance = hg.Appearance.GetRandomAppearance()
	
	local tMdl = hg.Appearance.PlayerModels[1][appearance.AModel] or hg.Appearance.PlayerModels[2][appearance.AModel] or appearance.AModel
	local mdl = istable(tMdl) and tMdl.mdl or tMdl
	
	ent:SetModel(mdl)
	
	for i, ply in RandomPairs(player.GetAll()) do
		ent:SetPos(ply:EyePos() + vector_up * 72)
	end

	--[[local forced = false
	local cntr = 32
	for i, point in RandomPairs(pts) do
		cntr = cntr - 1
		if cntr < 0 then forced = true end

		local pos = point.pos
		local tr = {}
		tr.start = pos
		tr.endpos = pos
		tr.mins = Vector(-16, -16, 0)
		tr.maxs = Vector(16, 16, 16)
		tr.collisiongroup = COLLISION_GROUP_WORLD

		local trace = util.TraceHull(tr)
		if !trace.Hit or forced then
			ent:SetPos(pos)
			
			break
		end
	end--]]

	ent:SetAngles(AngleRand(-180, 180))
	ent:Spawn()
	ent:SetCollisionGroup(COLLISION_GROUP_WEAPON)
	hg.organism.Add(ent)
	hg.organism.Clear(ent.organism)
	ent.organism.fakePlayer = true
	hg.Appearance.ForceApplyAppearance(ent, appearance)
	ent.organism.alive = false
	ent.organism.o2[1] = 0
	ent.organism.pulse = 0

	for physNum = 0, ent:GetPhysicsObjectCount() - 1 do
		local phys = ent:GetPhysicsObjectNum(physNum)
		local bone = ent:TranslatePhysBoneToBone(physNum)
		if bone < 0 then continue end
		
		phys:SetMass(hg.IdealMassPlayer[ent:GetBoneName(bone)] or 4)
		phys:SetPos(ent:GetPos() + VectorRand(-32, 32))
	end

	if self.Type == "wildwest" then
		hg.Appearance.ForceApplyAppearance(ent, CowboyLook(ent.CurAppearance))

		for i = 1, 5 do
			hg.organism.AddWoundManual(ent, 50, vector_origin, angle_zero,"ValveBiped.Bip01_Head1", CurTime() + 2)
		end
	end
end

--[[concommand.Add("hmcd_call_police", function(ply, cmd, args)
    if IsValid(ply) and not ply:IsAdmin() then
        ply:ChatPrint("loh.")
        return
    end

    if not MODE or not MODE.saved then
        print("fake")
        return
    end

    MODE.saved.PoliceTime = CurTime() - 1
    print("true")
end)--]]

function MODE:CheckAlivePlayers()
	local AlivePlyTbl = {
		[0] = {},
		[1] = {}
	}
	
	for _, ply in player.Iterator() do
		if(not ply:Alive())then
			continue
		end

		if(ply:Team() == TEAM_SPECTATOR)then
			continue
		end
		
		if((not ply.isTraitor)and ply.organism and ply.organism.incapacitated)then
			continue
		end
		
		if ply.isTraitor and not ply:GetNetVar("handcuffed",false) then
			--print(ply)
			AlivePlyTbl[1][#AlivePlyTbl[1] + 1] = ply
		elseif(not ply.isPolice)then
			AlivePlyTbl[0][#AlivePlyTbl[0] + 1] = ply
		end
	end
	
	return AlivePlyTbl
end
	
local deadPoliceCount = 0
local swatDeployed = false

function MODE:GetActivePlayers()
	local valid = {}

	for _, ply in player.Iterator() do
		if ply:Alive() then continue end                        
		if ply:Team() == TEAM_SPECTATOR then continue end       
		if ply.afkTime2 and ply.afkTime2 > 60 then continue end 

		valid[#valid + 1] = ply
	end

	return valid
end


MODE.deadPoliceCount = MODE.deadPoliceCount or 0
MODE.swatDeployed = MODE.swatDeployed or false
MODE.spawnedPoliceCount = MODE.spawnedPoliceCount or 0
MODE.roundStartType = MODE.roundStartType or nil

function MODE:RoundThink()
	if not self.PoliceAllowed then return end

	if not self.PoliceSpawned and self.saved.PoliceTime < CurTime() then
		if not self.Types[self.Type] or not self.Types[self.Type].PoliceAllowed then return end
		
		local available = self:GetActivePlayers()
		local max = math.min(#available, 4)
	
		if max > 0 then
			local spawned = self:SpawnForce("police", max)
			self.spawnedPoliceCount = spawned
	
			if spawned > 0 then
				self.PoliceSpawned = true
				PrintMessage(HUD_PRINTTALK, "Police have arrived.")
				EmitSound("snd_jack_hmcd_policesiren.wav", vector_origin, 0, CHAN_AUTO, 1, 125, 0, 100)
				if hg.PoliceSong then hg.PoliceSong() end
			end
		end
	end
	

	if not self.swatDeployed and self.deadPoliceCount >= (self.spawnedPoliceCount or 4) and self.spawnedPoliceCount > 0 then
		if not self.Types[self.Type] or not self.Types[self.Type].PoliceAllowed then return end
		
		self.swatDeployed = true
		local currentType = self.Type 
		
		timer.Create("HMCDSpawnSWAT", 60, 1, function()
			if zb.ROUND_STATE ~= 1 or not MODE or MODE.Type ~= currentType then return end 
			
			if not MODE.Types[MODE.Type] or not MODE.Types[MODE.Type].PoliceAllowed then return end
			
			local available = MODE:GetActivePlayers()
			local count = math.min(#available, 5)
	
			if count > 0 then
				PrintMessage(HUD_PRINTTALK, "SWAT team incoming!")
				EmitSound("snd_jack_hmcd_heli2.mp3", vector_origin, 0, CHAN_AUTO, 1, 125, 0, 100)
				MODE:SpawnForce("swat", count)
			end
		end)
	end
end

function MODE:SpawnForce(teamtype, count)
    local spawned = 0
    local basepos = nil

    for i, ply in RandomPairs(player.GetAll()) do
        if ply:Alive() or ply.isTraitor or ply:Team() == TEAM_SPECTATOR or ply.afkTime2 > 60 then continue end
        if spawned >= count then break end

        ply.isPolice = true
        ply.isTraitor = false
        ply.isGunner = false
        ply:Spawn()

        if not basepos then
            basepos = zb:GetRandomSpawn()            
			ply:SetPos(basepos)
		else
			hg.tpPlayer(basepos, ply, i)
		end

        if teamtype == "police" then
            self.Types[self.Type].PoliceEquipment(ply)
        elseif teamtype == "swat" then
            self:EquipSWAT(ply, spawned + 1)
        end

        spawned = spawned + 1
    end

    return spawned
end

local function tbl_Random(tbl) -- when you can't even say
	return tbl[math.random(#tbl)] -- my name
end
function MODE:EquipSWAT(ply, index)
    ply:SetPlayerClass("swat")
    
    local classes = {
        [1] = function() return tbl_Random({"weapon_m4a1", "weapon_hk416"}) end, --;; Team Leader
        [2] = function() ply:Give("weapon_ram") return tbl_Random({"weapon_remington870", "weapon_m590a1"}) end, --;; Breacher
        [3] = function() return "weapon_mp5" end, --;; Pointman
        [4] = function() return "weapon_sr25" end, --;; Marksman
        [5] = function()
            ply:Give("weapon_medkit_sh")
            ply:Give("weapon_painkillers")
            ply:Give("weapon_adrenaline")
            ply:Give("weapon_needle")
            ply:Give("weapon_bigbandage_sh")
            ply:Give("weapon_bandage_sh")
            ply:Give("weapon_mannitol")
            return "weapon_m4a1"
        end
    }

    local mainWep = classes[index] and classes[index]() or "weapon_m4a1"
    local pistol = ply:Give("weapon_glock17")
	ply:GiveAmmo(pistol:GetMaxClip1() * 3, pistol:GetPrimaryAmmoType(), true)
    local gun = ply:Give(mainWep)
    ply:GiveAmmo(gun:GetMaxClip1() * 3, gun:GetPrimaryAmmoType(), true)

    ply:Give("weapon_melee")
    ply:Give("weapon_handcuffs")
    ply:Give("weapon_handcuffs_key")
    ply:Give("weapon_hg_pepperspray")
    ply:Give("weapon_hg_flashbang_tpik")

	local gun = ply:Give("weapon_taser")
	ply:GiveAmmo(gun:GetMaxClip1() * 3, gun:GetPrimaryAmmoType(),true)

	hg.AddArmor(ply, {"helmet6", "vest8", tbl_Random({"mask1", "mask2", "nightvision1"})})

    local inv = ply:GetNetVar("Inventory") or {}
    inv["Weapons"] = inv["Weapons"] or {}
	inv["Weapons"]["hg_sling"] = true
    inv["Weapons"]["hg_flashlight"] = true
    ply:SetNetVar("Inventory", inv)
	ply:SetNetVar("flashlight", false)

    ply.organism.recoilmul = 0.6

    ply:SetNetVar("CurPluv", "pluvberet")
    local hands = ply:Give("weapon_hands_sh")
    ply:SetActiveWeapon(hands)

    zb.GiveRole(ply, "SWAT Operative", Color(30, 30, 100))
end

--\\
MODE.ChoosingPlayersList = MODE.ChoosingPlayersList or {}

local gaymaps = {
	["zs_shelter"] = true,
	["gm_sirenmine_v2"] = true,
}

function MODE.StartPlayersRoleSelection()
	MODE.RoleChooseRound = true
	MODE.StartRoundTime = MODE.StartRoundTime + MODE.RoleChooseRoundStartTime

	for _, ply in player.Iterator() do
		if(ply.isTraitor and ply.MainTraitor)then	--; REDO
			net.Start("HMCD(StartPlayersRoleSelection)")
				net.WriteString("Traitor")
			net.Send(ply)

			MODE.ChoosingPlayersList[ply] = true
		end
	end
end

net.Receive("HMCD(StartPlayersRoleSelection)", function(len, ply)
	if(MODE.ChoosingPlayersList[ply])then
		MODE.ChoosingPlayersList[ply] = nil

		if(table.IsEmpty(MODE.ChoosingPlayersList))then
			MODE.StartRoundTime = 0
		end
	end
end)
// ...


util.AddNetworkString("HMCD_TraitorDeathState")
util.AddNetworkString("HMCD_RequestTraitorStatuses")


function MODE:SendTraitorDeathState(traitor, is_alive)
    if MODE.TraitorsApart() then return end
    if not traitor.CurAppearance then return end
    local name = traitor.CurAppearance.AName
    

    local recipients = {}
    for _, ply in player.Iterator() do
        if ply.isTraitor and ply.MainTraitor then
            table.insert(recipients, ply)
        end
    end
    
    net.Start("HMCD_TraitorDeathState")
    net.WriteString(name)
    net.WriteBool(is_alive)
    net.Send(recipients)
end


hook.Add("PlayerDeath", "HMCD_TraitorDeathTracking", function(ply, _)
    if ply.isTraitor then
        MODE:SendTraitorDeathState(ply, false)
    end
end)


hook.Add("PlayerSpawn", "HMCD_TraitorSpawnTracking", function(ply)
    if ply.isTraitor then
        MODE:SendTraitorDeathState(ply, true)
    end
end)

hook.Add("PlayerCanPickupWeapon", "HMCD_TraitorRadioPickup", function( ply, weapon )
    if ply.isTraitor and weapon:GetClass() == "weapon_walkie_talkie" then
        if ply:HasWeapon("weapon_walkie_talkie") then
            weapon:Remove()
			ply:SetActiveWeapon("weapon_walkie_talkie")
			ply:ChatPrint("You hide the additional walkie talkie.")
        end
    end
end)

net.Receive("HMCD_RequestTraitorStatuses", function(len, ply)
    if not ply.isTraitor or not ply.MainTraitor or MODE.TraitorsApart() then return end
    

    for _, other_ply in player.Iterator() do
        if other_ply.isTraitor and other_ply.CurAppearance then
            local is_alive = other_ply:Alive() and (not other_ply.organism or not other_ply.organism.incapacitated)
            
            net.Start("HMCD_TraitorDeathState")
            net.WriteString(other_ply.CurAppearance.AName)
            net.WriteBool(is_alive)
            net.Send(ply)
        end
    end
end)
// ...

function MODE.ShouldStartRoleRound()
	do return false end
	return MODE.RoleChooseRoundTypes[MODE.Type] and GetGlobalBool("RolesPlus_Enable", false)
end
--//

function MODE:ShouldRoundEnd()
	if(MODE.StartRoundTime and MODE.RoleChooseRound)then
		if(MODE.StartRoundTime > CurTime())then
			return false
		else
			MODE.StartRoundTime = nil

			net.Start("HMCD(EndPlayersRoleSelection)")
			net.Broadcast()
			MODE.SpawnPlayers(true)
		end
	else
		-- Never judge a round while its spawns are still settling. Without
		-- this, a delayed/failed spawn makes CheckWinner see one (or zero)
		-- teams and end the round immediately, over and over.
		local spawnTime = tonumber(MODE.StartRoundTime)
		local grace = 5
		if self.DelayedTraitorSelection then
			grace = 65
			-- Tension has no traitor until its countdown ends, so the normal
			-- winner check would see a single team and end the round early
			-- (65s in) long before the 3-minute role roll.
			local tensionMode = zb.modes and zb.modes.tension
			local tensionEnd = tonumber(self.TensionEnd) or tonumber(tensionMode and tensionMode.TensionEnd) or 0
			if spawnTime and tensionEnd > CurTime() then
				grace = math.max(grace, tensionEnd - spawnTime + 5)
			end
		end
		if spawnTime and CurTime() < spawnTime + grace then
			return false
		end

		-- Deception: there is no traitor team, so normal winner logic would end the
		-- round instantly. Only end it once too few players remain to continue.
		if self.roundStartType == "deception" then
			local roundStartTime = MODE.StartRoundTime or CurTime()
			local gracePeriod = 10

			if CurTime() - roundStartTime < gracePeriod then
				return false
			end

			local alivePlayers = self:CheckAlivePlayers()
			local totalAlive = #alivePlayers[0] + #alivePlayers[1]

			if totalAlive < 2 then
				MODE.ChoosingPlayersList = {}
				return true
			end

			-- nil, not false: zb:ShouldRoundEnd() only applies the round-time
			-- ("too boring") limit when this does not return false. Returning
			-- false made deception rounds run forever while 2+ players lived.
			return nil
		elseif self.roundStartType == "confusion" then
			-- Confusion DOES assign real traitors (see SpawnPlayers), so it
			-- must fall through to the normal CheckWinner path below. Keep only
			-- a short start grace so the check cannot fire mid-spawn. Before
			-- this, confusion shared the deception branch and could only end
			-- when all but one player were dead.
			local roundStartTime = MODE.StartRoundTime or CurTime()

			if CurTime() - roundStartTime < 10 then
				return false
			end
		elseif self.roundStartType == "suicidelunatic" then
			local roundStartTime = MODE.StartRoundTime or CurTime()
			local gracePeriod = 15

			if CurTime() - roundStartTime < gracePeriod then
				return false
			end

			local alivePlayers = self:CheckAlivePlayers()
			local aliveTraitors = #alivePlayers[1]
			local aliveInnocents = #alivePlayers[0]

			if aliveTraitors == 0 then
				MODE.ChoosingPlayersList = {}
				return true
			end

			if aliveInnocents == 0 then
				MODE.ChoosingPlayersList = {}
				return true
			end

			return false
		end

		local endround, winner = zb:CheckWinner(self:CheckAlivePlayers())

		if(endround)then
			MODE.ChoosingPlayersList = {}
		end

		return endround
	end
end

function MODE:RoundStart()
	-- The first round after a map load reaches RoundStart without
	-- Intermission() having run (it normally runs when the previous round
	-- ends). Without Intermission no traitors are assigned, so CheckWinner
	-- sees only one team and ends the round instantly. Run it once here.
	-- MODE.Type is initialized to "standard" at load, which is why the old
	-- `self.Type == nil` test never ran on the first round.
	if not MODE.roundPrepared then
		MODE.saved = MODE.saved or {}
		self.saved = self.saved or MODE.saved
		local ok, err = pcall(self.Intermission, self)
		if not ok then
			ErrorNoHalt("[zcity] Intermission failed at first RoundStart: " .. tostring(err) .. "\n")
		end
		if self.GiveEquipment then self:GiveEquipment() end
	end

	local roles_choose = MODE.ShouldStartRoleRound()
	MODE.StartRoundTime = CurTime()
	MODE.RoleChooseRound = false
	

	self.roundStartType = self.Type
	

	self.deadPoliceCount = 0
	self.swatDeployed = false
	self.spawnedPoliceCount = 0
	

	timer.Remove("HMCDSpawnSWAT")
	
	if(roles_choose)then
		MODE.StartPlayersRoleSelection()
		PrintMessage(HUD_PRINTTALK, "Traitor is choosing roles for " .. MODE.RoleChooseRoundStartTime ..  " seconds")
	else
		MODE.ChoosingPlayersList = {}

		MODE.SpawnPlayers(true)
	end

	-- One RoundStart per prepared round; if a future round begins without
	-- EndRoundThink having run Intermission, prepare it then.
	MODE.roundPrepared = nil
end

function MODE:GiveEquipment()
end

function MODE:CanSpawn()
end

util.AddNetworkString("hmcd_roundend")

function MODE:EndRound()
	timer.Remove("HMCDSpawnSWAT")
	timer.Remove("SpawnAdditionalPolice")
	

	self.deadPoliceCount = 0
	self.swatDeployed = false
	self.spawnedPoliceCount = 0
	self.roundStartType = nil

	local traitors, gunners = {}, {}
	local players_alive = 0
	local endround, winner = zb:CheckWinner(self:CheckAlivePlayers())

	-- for _, ply in player.Iterator() do	--; Extreme optimization
		-- ply.SubRole = nil
	-- end

	for i, ply in player.Iterator() do
		if ply.isTraitor and ply:Team() ~= TEAM_SPECTATOR then
			traitors[#traitors + 1] = ply
		end
		
		if ply.isGunner and ply:Team() ~= TEAM_SPECTATOR then
			gunners[#gunners + 1] = ply
		end
		
		if(ply:Alive() and ply.organism and !ply.organism.incapacitated)then
			players_alive = players_alive + 1
		end

		ply.isPolice = false
		ply.isTraitor = false
		ply.isGunner = false
		ply.MainTraitor = false
		ply.SubRole = nil
		ply.Profession = nil
	end
	
	if(not winner)then
		net.Start("hmcd_roundend")
			net.WriteUInt(#traitors, MODE.TraitorExpectedAmtBits)
			
			for _, traitor in ipairs(traitors) do
				net.WriteEntity(traitor)
			end
			
			net.WriteUInt(#gunners, MODE.TraitorExpectedAmtBits)
			
			for _, gunner in ipairs(gunners) do
				net.WriteEntity(gunner)
			end
		net.Broadcast()
		
		return
	end

	if self.Type then
		local typeInfo = GetModeTypeInfo(self)
		if not typeInfo then
			WarnMissingType("EndRound", self)
		end

		if(MODE.RoleChooseRound)then
			if(winner ~= 1)then
				PrintMessage(HUD_PRINTTALK, "All traitors were stopped.")
				
				for _, traitor in ipairs(traitors) do
					net.Start("hmcd_announce_traitor_lose")
						net.WriteEntity(traitor)
						net.WriteBool(traitor:Alive())
					net.Broadcast()
					
					hook.Run("ZB_TraitorWinOrNot", traitor, winner)
				end

				for _, traitor in ipairs(traitors) do
					traitor:GiveSkill( -math.Rand(0.05,0.15) )
				end
			else
				for _, traitor in ipairs(traitors) do
					traitor:GiveExp( math.random(25,40) )
					traitor:GiveSkill( math.Rand(0.1,0.3) )
					traitor:SetPData("zb_hmcd_t_wins",traitor:GetPData("zb_hmcd_t_wins",0) + 1)
				end
				PrintMessage(HUD_PRINTTALK, "Every innocent was murdered.")
			end
			
			timer.Simple(2, function()
				if(players_alive == 0)then
					PrintMessage(HUD_PRINTTALK, "No one survived.")
				else
					if(players_alive == 1)then
						PrintMessage(HUD_PRINTTALK, "Only 1 survivor left in the city.")
					else
						PrintMessage(HUD_PRINTTALK, players_alive .. " survivors left in the city.")
					end
				end
			end)
		else
			if traitor and IsValid(traitor) then
				--local CheckAlive = #self:CheckAlivePlayers()[1]
				local messages = typeInfo and typeInfo.Messages
				local message = messages and messages[winner] or (winner == 0 and "The killer was" or "The round is over.")
				PrintMessage(HUD_PRINTTALK, message..(winner == 0 and (traitor:Alive() and " neutralized." or " killed.") or ""))
				
				timer.Simple(2, function()
					if IsValid(traitor) then
						PrintMessage(HUD_PRINTTALK, (typeInfo and typeInfo.Message or "The killer was ")..traitor:Name())
					end
				end)

				if winner == 1 then
					traitor:GiveExp( math.Rand(30,50) )
					traitor:GiveSkill( math.Rand(0.15,0.3) )
					traitor:SetPData("zb_hmcd_t_wins",traitor:GetPData("zb_hmcd_t_wins",0) + 1)
				else
					traitor:GiveSkill( -math.Rand(0.05,0.1) )
				end
				
				hook.Run("ZB_TraitorWinOrNot", traitor, winner)
			else
				if self.Type == "confusion" then
					-- Confusion: the round-end reveal - who actually was the traitor.
					if #traitors > 0 then
						for _, hidden_traitor in ipairs(traitors) do
							PrintMessage(HUD_PRINTTALK, hidden_traitor:Name() .. " was the real traitor.")
						end
					else
						PrintMessage(HUD_PRINTTALK, "There was no traitor among us.")
					end
				elseif self.Type == "deception" then
					PrintMessage(HUD_PRINTTALK, "There was no traitor among us.")
				else
					local messages = typeInfo and typeInfo.Messages
					local message = messages and messages[winner] or (winner == 0 and "The killer was" or "The round is over.")
					PrintMessage(HUD_PRINTTALK, message..(winner == 0 and (" killed.") or ""))
				end
				for _, traitor in ipairs(traitors) do
					net.Start("hmcd_announce_traitor_lose")
						net.WriteEntity(traitor)
						net.WriteBool(traitor:Alive())
					net.Broadcast()

					hook.Run("ZB_TraitorWinOrNot", traitor, winner)
				end
			end
		end
	end

	timer.Simple(2,function()
		net.Start("hmcd_roundend")
			net.WriteUInt(#traitors, MODE.TraitorExpectedAmtBits)
			
			for _, traitor in ipairs(traitors) do
				net.WriteEntity(traitor)
			end
			
			net.WriteUInt(#gunners, MODE.TraitorExpectedAmtBits)
			
			for _, gunner in ipairs(gunners) do
				net.WriteEntity(gunner)
			end
		net.Broadcast()
	end)
end

-- hook.Add("Player_Death", "HMCD_PlayerDeath", function(_, ply)
hook.Add("Player_Death", "HMCD_PlayerDeath", function(ply, _)
	local most_harm,biggest_attacker = 0,nil
	local last_attacker = nil

	if ply.isPolice then
		MODE.deadPoliceCount = (MODE.deadPoliceCount or 0) + 1
	end

	timer.Simple(.1,function()
		for attacker,attacker_harm in pairs(zb.HarmDone[ply] or {}) do
			if not IsValid(attacker) then continue end
			if most_harm < attacker_harm then
				most_harm = attacker_harm
				biggest_attacker = attacker:Name()
				last_attacker = attacker
			end
		end
		

		if ply.isTraitor then
			--local Appearance = ply.CurAppearance
			--
			--if(!Appearance)then
			--	-- Appearance = GetRandomAppearance(ply)
			--	PrintMessage(HUD_PRINTTALK, "Some traitor died.")
			--else
			--	local character_name = Appearance.AName or "error"
			--	
			--	PrintMessage(HUD_PRINTTALK, "Traitor " .. character_name .. " died.")
			--end
		
			if biggest_attacker then
				if biggest_attacker == ply:Name() then
					--timer.Simple(1,function()
					--	if not IsValid(ply) then return end
					--	local msg = (ThatPlyIsFemale(ply) and "Sh" or "H").."e suicided."
					--	PrintMessage(3,msg)
					--end)
				else
					last_attacker:GiveExp( math.random(10,15) )
					last_attacker:GiveSkill( math.Rand(0.025,0.075) )
					last_attacker:SetPData("zb_hmcd_ino_t_kills", last_attacker:GetPData("zb_hmcd_ino_t_kills",0) + 1)
					--timer.Simple(1,function()
					--	if not IsValid(ply) then return end
					--	local msg = (ThatPlyIsFemale(ply) and "Sh" or "H").."e was killed by "..biggest_attacker.."."
					--	PrintMessage(3,msg)
					--end)
				end
			else
				--timer.Simple(1,function()
				--	if not IsValid(ply) then return end
				--	local msg = (ThatPlyIsFemale(ply) and "Sh" or "H").."e died in mysterious circumstances."
				--	PrintMessage(3,msg)
				--end)
			end
		else
			if not biggest_attacker or not IsValid(ply) then return end
			
			if biggest_attacker == ply:Name() then
				ply:ChatPrint("You suicided.")
			elseif not biggest_attacker then
				ply:ChatPrint("You have died.")
			else
				ply:ChatPrint("You were killed by "..biggest_attacker..".")
			end
		end
	end)
end)

function MODE:CanLaunch()
	return true
end

util.AddNetworkString("hmcd_roundend")

MODE.NextRoundMainTraitors = MODE.NextRoundMainTraitors or {}

hook.Add("RoundStateChange", "ResetNextRoundMainTraitors", function(old, new)
    if new == 2 then 
        MODE.NextRoundMainTraitors = {}
    end
end)

util.AddNetworkString("HMCD_UpdateTraitorAssistants")

-- If the round somehow starts without an assigned traitor (the first-round
-- preparation used to be skipped, and an all-failed random roll could do the
-- same), the normal CheckWinner sees only the innocent team and immediately
-- ends the round. Tension and deception intentionally have no traitor at
-- spawn, so they are left alone.
local function EnsureTraitorForRound()
	if MODE.DelayedTraitorSelection or MODE.Type == "tension" or MODE.Type == "deception" then
		return
	end
	if not MODE.Type or not MODE.Types or not MODE.Types[MODE.Type] then return end

	local candidates = {}
	for _, ply in ipairs(player.GetAll()) do
		if ply:Team() == TEAM_SPECTATOR then continue end
		if ply.isTraitor then return end
		if not ply.isGunner then candidates[#candidates + 1] = ply end
	end
	if #candidates == 0 then return end

	local ply = candidates[math.random(#candidates)]
	ply.isTraitor = true
	ply.MainTraitor = true

	MODE.TraitorExpectedAmt = math.max(tonumber(MODE.TraitorExpectedAmt) or 0, 1)
	MODE.TraitorWord = MODE.TraitorWord
		or (MODE.TraitorWords and MODE.TraitorWords[math.random(#MODE.TraitorWords)])
		or "traitor"
	MODE.TraitorWordSecond = MODE.TraitorWordSecond
		or (MODE.TraitorWords and MODE.TraitorWords[math.random(#MODE.TraitorWords)])
		or MODE.TraitorWord
end

function MODE.SpawnPlayers(spawn_with_subroles)
    local gunner_found = false

    -- Confusion, meleecity and tension have no hero/gunman
    if MODE.Type ~= "confusion" and MODE.Type ~= "meleecity" and MODE.Type ~= "tension" then
        for i, ply in RandomPairs(player.GetAll()) do
            if ply.isTraitor or ply.isGunner or ply:Team() == TEAM_SPECTATOR then continue end
            if math.random(100) > (ply.Karma or 100) then continue end

            ply.isGunner = true
            gunner_found = true
            break
        end

        if(not gunner_found)then
            for i,ply in RandomPairs(player.GetAll()) do
                if ply.isTraitor or ply.isGunner or ply:Team() == TEAM_SPECTATOR then continue end

                ply.isGunner = true
                break
            end
        end
    end

    EnsureTraitorForRound()

    local player_count = 0
    for i, ply in player.Iterator() do
        if(ply:Team() != TEAM_SPECTATOR)then
            player_count = player_count + 1
        end
    end

    -- Occupations are chosen and unlocked from the ESC menu now; no random assignment.
    local roundTypeRoles = MODE.RoleChooseRoundTypes and MODE.RoleChooseRoundTypes[MODE.Type]

    -- Admin tab menu: apply "next round" traitor / assistant / occupation.
    if hg.ApplyAdminPendingSpawns then hg.ApplyAdminPendingSpawns() end

    local all_players = player.GetAll()
    for idx, current_ply in player.Iterator() do
        if(current_ply:Team() != TEAM_SPECTATOR)then
            current_ply.SubRole = nil
            current_ply.Profession = nil -- occupations are handled by hg.occs

            -- Appearance is cosmetic. A broken model/appearance entry must not
            -- abort the whole spawn loop and leave every player unspawned.
            if ApplyAppearance then
                local appOk, appErr = pcall(ApplyAppearance, current_ply, nil, nil, nil, true)
                if not appOk then
                    ErrorNoHalt("[zcity] ApplyAppearance failed for " .. tostring(current_ply) .. ": " .. tostring(appErr) .. "\n")
                end
            end

            -- (round types that dress players themselves - Wild West, Disguised,
            -- See No Evil - do it in MODE:PlayerAppearance, inside ApplyAppearance)

            local spawnOk, spawnErr = pcall(current_ply.Spawn, current_ply)
            if not spawnOk then
                ErrorNoHalt("[zcity] Player Spawn failed for " .. tostring(current_ply) .. ": " .. tostring(spawnErr) .. "\n")
            end
            if current_ply.GetRandomSpawn then current_ply:GetRandomSpawn() end

            if(!current_ply:Alive())then
                continue
            end

            current_ply:SetSuppressPickupNotices(true)
            current_ply.noSound = true

            if(MODE.Type == "supermario")then
                MODE.Types.supermario.CustomJump(current_ply)
            end

            local sub_role = nil
            if(spawn_with_subroles and roundTypeRoles)then
                if(current_ply.isTraitor)then
                    -- fractured: no role picking, traitors always spawn with their Loadout
                    local sub_role_id = "traitor_custom"
					sub_role = sub_role_id
                end

                if(current_ply.isGunner)then
                    if MODE.ApplyHeroLoadout then
                        MODE.ApplyHeroLoadout(current_ply)
                    else
                        MODE.Types[MODE.Type].GunManLoot(current_ply)
                    end
                end

                if(sub_role)then
                    if(current_ply.isGunner)then

                    elseif(current_ply.isTraitor)then
                        local role_info = MODE.SubRoles[sub_role]
                        if(!role_info or !MODE.RoleChooseRoundTypes[MODE.Type].Traitor[sub_role])then
                            sub_role = MODE.RoleChooseRoundTypes[MODE.Type].TraitorDefaultRole or "traitor_custom"
                            role_info = MODE.SubRoles[sub_role]
                        end

                        if(current_ply.MainTraitor)then
                            local spawn_func = role_info.SpawnFunction
                            current_ply.SubRole = sub_role
                            spawn_func(current_ply)
                        end
                    end
                end
            else
                local typeTbl = MODE.Types and MODE.Types[MODE.Type]
                -- fractured: the traitor spawns with their own Loadout on every round
                -- type, not just standard. Types where nobody is really a traitor
                -- (deception / confusion / tension) still hand out nothing, and in
                -- melee city the traitor spawns with nothing like everyone else.
                -- Undercover Cop, Wild West, Suicide Lunatic: no loadouts, the traitor gets
                -- the round's own kit (TraitorLoot)
                local noTraitorTypes = { deception = true, confusion = true, tension = true, meleecity = true, undercover = true, hitman = true, wildwest = true, suicidelunatic = true }
                local gaveLoadout = false
                if current_ply.isTraitor and current_ply.MainTraitor and not noTraitorTypes[MODE.Type] then
                    local info = MODE.SubRoles and MODE.SubRoles["traitor_custom"]
                    current_ply.SubRole = "traitor_custom"
                    if info and info.SpawnFunction then
                        info.SpawnFunction(current_ply)
                        gaveLoadout = true
                    elseif MODE.ApplyTraitorLoadout then
                        MODE.ApplyTraitorLoadout(current_ply)
                        gaveLoadout = true
                    end
                end
                if typeTbl then
                    if(current_ply.isTraitor and typeTbl.TraitorLoot and not gaveLoadout)then
                        typeTbl.TraitorLoot(current_ply)
                    end

                    if(current_ply.isGunner and typeTbl.GunManLoot)then
                        typeTbl.GunManLoot(current_ply)
                    end

                    -- fractured: items every player gets this round type (Undercover Cop: pocket knife)
                    if typeTbl.EveryoneLoot then
                        typeTbl.EveryoneLoot(current_ply)
                    end
                end
            end
            
            if(gaymaps[game.GetMap()])then
                local inv = current_ply:GetNetVar("Inventory") or {}
                inv["Weapons"] = inv["Weapons"] or {}
                inv["Weapons"]["hg_flashlight"] = true
                current_ply:SetNetVar("Inventory", inv)
            end

            local hands = current_ply:Give("weapon_hands_sh")
            current_ply:SetActiveWeapon(hands)
            current_ply:SetNetVar("flashlight", false)

            -- Homicide recoil by role (lower = less recoil). Applied after the
            -- loadouts (some set recoilmul on short timers), once per spawn.
            -- Every homicide variant (fear, disguised, ...) spawns through here.
            do
                local recoilPly = current_ply
                timer.Simple(0.75, function()
                    if not IsValid(recoilPly) or not recoilPly:Alive() or not recoilPly.organism then return end
                    local mul
                    if recoilPly.isTraitor or recoilPly.isGunner then
                        mul = 0.85 -- traitors and heroes: a little more gun control
                    elseif not recoilPly.isPolice then
                        mul = 1.1 -- bystanders: a little less
                    end
                    if mul then
                        recoilPly.organism.recoilmul = (recoilPly.organism.recoilmul or 1) * mul
                    end
                end)
            end

            if MODE.Type == "deception" then
                -- Everyone is effectively innocent; stop karma penalties applying
                current_ply.LostInnocence = true
            end

            local this_player = current_ply
            
            timer.Simple(0.1, function() 
                if IsValid(this_player) then
                    this_player.noSound = false
                    this_player:SetSuppressPickupNotices(false)
                end
            end)

            timer.Simple(0.2 * idx, function()
                if not IsValid(this_player) then return end

                local traitor_amt = 0
                local traitor_assistants = {}
                
                if (this_player.isTraitor) then
                    for _, other_ply in player.Iterator() do
                        if (other_ply.isTraitor and (other_ply == this_player or not MODE.TraitorsApart())) then
                            traitor_amt = traitor_amt + 1
                            

                            if this_player.MainTraitor and other_ply.CurAppearance then
                                local Appearance = other_ply.CurAppearance
                                local color = Appearance.AColor or color_white
                                local name = Appearance.AName or "error"
                                local steamID = other_ply:SteamID() or ""
                                
                                if not IsColor(color) then
                                    color = Color(color.r, color.g, color.b)
                                end
                                
                                table.insert(traitor_assistants, {color, name, steamID})
                            end
                        end
                    end
                end
                

                net.Start("HMCD_RoundStart")
                    net.WriteBool(this_player.isTraitor or MODE.Type == "confusion")
                    net.WriteBool(this_player.isGunner)
                    net.WriteString(MODE.Type)
                    net.WriteBool(true)
                    net.WriteString(this_player.SubRole or "")
                    net.WriteBool(this_player.MainTraitor == true)
                    
                    if (this_player.isTraitor or MODE.Type == "confusion") then
                        net.WriteString(MODE.TraitorWord)
                        net.WriteString(MODE.TraitorWordSecond)
                        net.WriteUInt(MODE.Type == "confusion" and 1 or traitor_amt, MODE.TraitorExpectedAmtBits)
                    else
                        net.WriteString("")
                        net.WriteString("")
                        net.WriteUInt(0, MODE.TraitorExpectedAmtBits)
                    end
                    
                    if (this_player.MainTraitor) then

                        for _, traitor_info in ipairs(traitor_assistants) do
                            net.WriteColor(traitor_info[1], false)
                            net.WriteString(traitor_info[2])
                        end

                        timer.Simple(0.5, function()
                            if IsValid(this_player) and this_player.isTraitor and this_player.MainTraitor and MODE.Type ~= "confusion" then
                                -- Confusion: no assistant reveal at round start.
                                net.Start("HMCD_UpdateTraitorAssistants")
                                    net.WriteUInt(#traitor_assistants, 8)
                                    
                                    for _, info in ipairs(traitor_assistants) do
                                        net.WriteColor(info[1])
                                        net.WriteString(info[2])
                                        net.WriteString(info[3])
                                    end
                                net.Send(this_player)
                            end
                        end)
                    end
                    
                    net.WriteString(this_player.Profession or "")
                net.Send(this_player)
                
                local roleSet = MODE.Roles and MODE.Roles[MODE.Type]
                local role = roleSet and roleSet[(this_player.isTraitor and "traitor") or (this_player.isGunner and "gunner") or "innocent"]
                if role then
                    zb.GiveRole(this_player, role.name, role.color)
                end
            end)
        end
    end
end

hook.Add("PlayerSpawn", "HMCD_UpdateTraitorsList", function(ply)
	-- Confusion: the traitor stays hidden, so no assistant list is sent.
	if not ply.isTraitor or MODE.Type == "confusion" or MODE.TraitorsApart() then return end
	
	timer.Simple(0.5, function()
		for _, main_traitor in player.Iterator() do
			if IsValid(main_traitor) and main_traitor.isTraitor and main_traitor.MainTraitor then
				local traitor_assistants = {}
				
				for _, other_ply in player.Iterator() do
					if other_ply.isTraitor then
						local Appearance = other_ply.CurAppearance
						if Appearance then
							local color = Appearance.AColor or color_white
							local name = Appearance.AName or "error"
							local steamID = other_ply:SteamID() or ""
							
							if not IsColor(color) then
								color = Color(color.r, color.g, color.b)
							end
							
							table.insert(traitor_assistants, {color, name, steamID})
						end
					end
				end
				
				net.Start("HMCD_UpdateTraitorAssistants")
				net.WriteUInt(#traitor_assistants, 8)
				
				for _, info in ipairs(traitor_assistants) do
					net.WriteColor(info[1])
					net.WriteString(info[2])
					net.WriteString(info[3])
				end
				
				net.Send(main_traitor)
			end
		end
	end)
end)

hook.Add("PlayerDeath", "HMCD_UpdateTraitorsList", function(ply)
	-- Confusion: the traitor stays hidden, so no assistant list is sent.
	if not ply.isTraitor or MODE.Type == "confusion" or MODE.TraitorsApart() then return end
	
	timer.Simple(0.1, function()
		if IsValid(ply) and ply.CurAppearance then
			MODE:SendTraitorDeathState(ply, false)
		end
		
		timer.Simple(0.4, function()
			for _, main_traitor in player.Iterator() do
				if IsValid(main_traitor) and main_traitor.isTraitor and main_traitor.MainTraitor then
					local traitor_assistants = {}
					
					for _, other_ply in player.Iterator() do
						if other_ply.isTraitor then
							local Appearance = other_ply.CurAppearance
							if Appearance then
								local color = Appearance.AColor or color_white
								local name = Appearance.AName or "error"
								local steamID = other_ply:SteamID() or ""
								
								if not IsColor(color) then
									color = Color(color.r, color.g, color.b)
								end
								
								table.insert(traitor_assistants, {color, name, steamID})
							end
						end
					end
					
					net.Start("HMCD_UpdateTraitorAssistants")
					net.WriteUInt(#traitor_assistants, 8)
					
					for _, info in ipairs(traitor_assistants) do
						net.WriteColor(info[1])
						net.WriteString(info[2])
						net.WriteString(info[3])
					end
					
					net.Send(main_traitor)
				end
			end
		end)
	end)
end)

-- fractured: every traitor (main and assistants) knows the whole team.
-- HMCD_TraitorTeam: count, then per traitor color, name, steamid, main flag.
-- Sent to each traitor shortly after spawning and again after a traitor dies
-- (debounced, so a round start sends once, not once per player).
-- Confusion keeps its traitor hidden, so nothing is sent there.
util.AddNetworkString("HMCD_TraitorTeam")

local function HomicideRoundActive()
	local r = CurrentRound and CurrentRound()
	if not istable(r) then return false end
	return zb.IsHomicideFamily and zb.IsHomicideFamily(r.name, r.base) or false
end

function MODE.SendTraitorTeam()
	if MODE.Type == "confusion" or MODE.TraitorsApart() or not HomicideRoundActive() then return end
	local list, recipients = {}, {}
	for _, ply in player.Iterator() do
		if ply.isTraitor then
			recipients[#recipients + 1] = ply
			local app = ply.CurAppearance
			if app then
				local col = app.AColor or color_white
				if not IsColor(col) then col = Color(col.r or 255, col.g or 255, col.b or 255) end
				list[#list + 1] = { col, app.AName or ply:Nick(), ply:SteamID() or "", ply.MainTraitor == true }
			end
		end
	end
	if #recipients == 0 then return end
	net.Start("HMCD_TraitorTeam")
		net.WriteUInt(math.min(#list, 255), 8)
		for i = 1, math.min(#list, 255) do
			local t = list[i]
			net.WriteColor(t[1], false)
			net.WriteString(t[2])
			net.WriteString(t[3])
			net.WriteBool(t[4])
		end
	net.Send(recipients)
end

function MODE.SendTraitorTeamSoon(delay)
	timer.Create("HMCD_TraitorTeam", delay or 1, 1, MODE.SendTraitorTeam)
end

-- a round's spawns happen in one loop: this fires once, just after the last
-- (the client keeps a fresh team through its staggered HMCD_RoundStart)
hook.Add("PlayerSpawn", "HMCD_TraitorTeam", function()
	if OverrideSpawn or not HomicideRoundActive() then return end
	MODE.SendTraitorTeamSoon(0.6)
end)
hook.Add("PlayerDeath", "HMCD_TraitorTeam", function(ply)
	if ply.isTraitor then MODE.SendTraitorTeamSoon(0.6) end
end)

concommand.Add("hmcd_traitorteam_resend", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end
	MODE.SendTraitorTeam()
end)
