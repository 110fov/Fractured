-- Shootout: three-team North Hollywood bank robbery.
-- Two robbers hold the bank, LAPD responds, dead cops come back as SWAT after
-- two minutes. See sv_shootout.lua for the round logic.

local MODE = MODE

MODE.name = "shootout"
MODE.PrintName = "Shootout"

-- Team ids match the existing shared teams: 0 blue, 1 police, 2 criminal.
MODE.TEAM_SWAT = 0
MODE.TEAM_COP = 1
MODE.TEAM_ROBBER = 2

-- Only enters the natural rotation on a full-ish server. Admins can still
-- force it from the round menu.
MODE.Chance = 0
MODE.ChanceFunction = function()
	return #player.GetAll() > 6 and 0.08 or 0
end

MODE.start_time = 1
MODE.end_time = 7
MODE.ROUND_TIME = 900

MODE.shouldfreeze = false
MODE.buymenu = false
MODE.randomSpawns = true
MODE.OverrideSpawn = true
MODE.LootSpawn = false

MODE.SWATDelay = 120
MODE.StalemateDelay = 120

function MODE:CanLaunch()
	return true
end

-- The robbers' improvised IIIA wrap: a normal kevlar vest on the torso, with
-- invisible hitbox-only coverage on the groin, thighs, shins and forearms.
-- No helmet and no foot protection, unlike the real North Hollywood robbers.
local ROBBER_ARMOR = "eq_nh_robber_suit"

local function addBox(bone, uid, pos, ang, size)
	if not (hg.organism and hg.organism.HitBox and hg.organism.CreateHitBox) then return end

	local hb = hg.organism:HitBox(bone, ROBBER_ARMOR, 1, pos, ang, size, Color(0, 255, 0), true, 8)
	hg.organism:CreateHitBox(uid, hb)
end

hook.Add("InitPostEntity", "shootout_robber_suit", function()
	if not hg.armor or not hg.armor.torso then return end

	hg.armor.torso[ROBBER_ARMOR] = {
		"torso",
		"models/jworld_equipment/kevlar.mdl",
		Vector(-9, 3.2, 0),
		Angle(0, 90, 90),
		protection = 8,
		bone = "ValveBiped.Bip01_Spine2",
		model = "models/lightvest/lightvest.mdl",
		material = {"models/lightvest/accs_diff_000_b_uni",
		"models/lightvest/accs_diff_000_c_uni", "models/lightvest/accs_diff_000_c_uni",
		"models/lightvest/accs_diff_000_d_uni", "sal/acc/armor01_4", "sal/acc/armor01_5"},
		femPos = Vector(2.5, 0, 1),
		scale = 0.88,
		femscale = 0.8,
		effect = "Impact",
		surfaceprop = 77,
		mass = 6,
		ScrappersSlot = "Armor",
		nobonemerge = true,
		nodrop = true,
	}

	if hg.armorNames then
		hg.armorNames[ROBBER_ARMOR] = "Improvised Ballistic Suit"
	end

	-- Chest, back, sides and lower torso.
	addBox("ValveBiped.Bip01_Spine2", "Front", Vector(3, 7, 0), Angle(0, 0, 0), Vector(7, 2, 6))
	addBox("ValveBiped.Bip01_Spine2", "Back", Vector(3, -2.5, 0), Angle(0, 0, 0), Vector(7, 1, 6))
	addBox("ValveBiped.Bip01_Spine1", "FrontLower", Vector(0, 3, 0), Angle(0, 0, 0), Vector(6, 2, 5))
	addBox("ValveBiped.Bip01_Spine1", "BackLower", Vector(0, -2, 0), Angle(0, 0, 0), Vector(6, 2, 5))
	addBox("ValveBiped.Bip01_Spine2", "LeftSide", Vector(-3.5, 2.5, 6.5), Angle(0, 0, 90), Vector(3, 1, 4.5))
	addBox("ValveBiped.Bip01_Spine2", "RightSide", Vector(-3.5, 2.5, -6.5), Angle(0, 0, 90), Vector(3, 1, 4.5))

	addBox("ValveBiped.Bip01_Pelvis", "Groin", Vector(0, 2, 0), Angle(0, 0, 0), Vector(5, 3, 4))

	for _, side in ipairs({"L", "R"}) do
		addBox("ValveBiped.Bip01_" .. side .. "_Thigh", "Thigh" .. side, Vector(9, 0, 0), Angle(0, 0, 0), Vector(9, 6, 6))
		addBox("ValveBiped.Bip01_" .. side .. "_Calf", "Calf" .. side, Vector(8, 0, 0), Angle(0, 0, 0), Vector(8, 5, 5))
		addBox("ValveBiped.Bip01_" .. side .. "_Forearm", "Forearm" .. side, Vector(6, 0, 0), Angle(0, 0, 0), Vector(6, 4, 4))
	end

	if SERVER and hg.ArmorProtec then
		hg.organism.input_list[ROBBER_ARMOR] = function(org, bone, dmg, dmgInfo, ...)
			return hg.ArmorProtec(org, bone, dmg, dmgInfo, "torso", ROBBER_ARMOR, 0.7, 0.45, false, ...)
		end
	end
end)
