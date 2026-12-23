-- Manhunt 2 executions: two new bodies (models/miaushow/manhunt), one sequence
-- for each of them. Data for homigrad's execution system (manhunt_kills.lua).
--   at, vat  where the killer and the victim stand when it starts, yaw = the way
--            the killer faces; turn = how far round the killer has come at the end
--   hits     { time, bone, how hard }, taken from the contacts of the animation
--   gib      when the head comes off
--   path     where the two of them go, seen from the killer: has to be free
MH = MH or {}
MH.Kills = MH.Kills or {}
MH.MODEL_K = "models/miaushow/manhunt/mh_bsmod_killer.mdl"
MH.MODEL_V = "models/miaushow/manhunt/mh_bsmod_victim.mdl"
MH.NewFor, MH.Grips, MH.Align = {}, {}, {}

-- the grips: { time, where in the right hand, which way round }
MH.Kills["mh_crowbar2"] = {
	m2 = true, fam = "crowbar", title = "Shoulder and spine", snd = "mh_crowbar1", len = 4,
	at = { 2, -112 }, vat = { 1, -40 }, yaw = 90, turn = 52,
	hits = { { 0.83, "Spine2", 1 }, { 1.73, "Spine1", 1 }, { 2.37, "Spine2", 1 }, { 3.03, "Spine2", 1.5 } },
	path = { { 72, 1 }, { 28, -5 }, { 57, -15 }, { 95, 0 }, { 77, -13 }, { 112, 2 }, { 103, 21 } },
}
MH.Grips["mh_crowbar2"] = {
	{ 0.0, Vector(1.24, 2.86, -2.40), Angle(7.0, 87.3, -94.7) },
}
MH.Kills["mh_crowbar3"] = {
	m2 = true, fam = "crowbar", title = "Levered open", snd = "mh_crowbar2", len = 4.5,
	at = { -9, -77 }, vat = { 0, -21 }, yaw = 90, turn = -20, gib = 3.173,
	hits = { { 0.83, "L_Clavicle", 1 }, { 1.97, "Spine2", 1 }, { 2.5, "Head1", 1.4 }, { 2.78, "Head1", 1 }, { 3.03, "Head1", 1.3 } },
	path = { { 56, -9 }, { 14, 1 }, { 37, -2 }, { 77, -9 }, { 101, -22 } },
}
MH.Grips["mh_crowbar3"] = {
	{ 0.0, Vector(1.23, 2.86, -2.40), Angle(-2.4, -132.6, -81.9) },
}
MH.Kills["mh_bat2"] = {
	m2 = true, fam = "bat", title = "Strangled with the bat", snd = "mh_bat1", len = 3,
	at = { 13, -59 }, vat = { 0, 0 }, yaw = 90, turn = 25,
	hits = {  },
	path = { { 59, 13 }, { 16, 10 }, { 68, 22 }, { 81, 30 } },
}
MH.Grips["mh_bat2"] = {
	{ 0.0, Vector(1.10, 2.78, 0.54), Angle(-0.3, 89.1, -102.1) },
}
MH.Kills["mh_bat3"] = {
	m2 = true, fam = "bat", title = "Swing for the fences", snd = "mh_bat2", len = 3.63,
	at = { -6, -49 }, vat = { 2, 0 }, yaw = 90, turn = 21,
	hits = { { 0.47, "Spine2", 1.5 }, { 2.03, "Head1", 1.5 } },
	path = { { 49, -8 }, { 5, 7 }, { 50, 18 } },
}
MH.Grips["mh_bat3"] = {
	{ 0.0, Vector(1.10, 2.78, 0.54), Angle(-0.3, 89.1, -102.1) },
}
MH.Kills["mh_bat4"] = {
	m2 = true, fam = "bat", title = "Clean off", snd = "mh_bat3", len = 3.47,
	at = { -3, -74 }, vat = { 6, -19 }, yaw = 90, turn = -6, gib = 2.307,
	hits = { { 2.27, "Head1", 1.5 } },
	path = { { 55, -9 }, { 28, 7 }, { 43, 18 }, { 76, -7 }, { 9, 5 } },
}
MH.Grips["mh_bat4"] = {
	{ 0.0, Vector(1.80, 2.02, -4.29), Angle(-0.3, 89.1, -102.1) },
}
MH.Kills["mh_cleaver2"] = {
	m2 = true, fam = "cleaver", title = "Arm and back", snd = "mh_cleaver1", len = 7.17,
	at = { 13, -58 }, vat = { -1, -21 }, yaw = 90, turn = 14,
	hits = { { 0.87, "Spine1", 1.3 }, { 1.67, "Spine2", 1.3 }, { 3.87, "R_UpperArm", 1.5 }, { 4.93, "R_UpperArm", 1.3 }, { 6.07, "Spine2", 0.8 } },
	path = { { 37, 14 }, { 10, 9 }, { 57, 13 }, { 28, 3 }, { 77, 13 } },
}
MH.Grips["mh_cleaver2"] = {
	{ 0.0, Vector(1.35, 2.68, -0.56), Angle(7.0, 87.3, -94.7) },
}
MH.Kills["mh_cleaver4"] = {
	m2 = true, fam = "cleaver", title = "Taken apart", snd = "mh_cleaver3", len = 6.67,
	at = { -18, -25 }, vat = { -7, 11 }, yaw = 90, turn = -39, gib = 5.340,
	hits = { { 0.97, "Spine", 1.3 }, { 1.57, "R_Thigh", 1.4 }, { 2.03, "Spine2", 1.3 }, { 2.33, "Spine", 1.3 }, { 3.37, "Spine2", 1.3 }, { 4.1, "Spine", 1 }, { 4.73, "Spine2", 1 }, { 5.3, "Spine2", 1 } },
	path = { { 36, -11 }, { 34, 6 }, { -5, -9 }, { 23, -24 } },
}
MH.Grips["mh_cleaver4"] = {
	{ 0.0, Vector(1.35, 2.68, -0.56), Angle(7.0, 87.3, -94.7) },
}
MH.Kills["mh_hammer2"] = {
	m2 = true, fam = "hammer", title = "Claw in the back", snd = "mh_hammer1", len = 3.5,
	at = { -4, -40 }, vat = { 5, -2 }, yaw = 90, turn = -2,
	hits = { { 0.93, "Spine2", 0.8 } },
	path = { { 38, -9 }, { 9, -7 }, { 66, -6 } },
}
MH.Grips["mh_hammer2"] = {
	{ 0.0, Vector(0.91, 2.14, -1.79), Angle(7.0, 87.3, -94.7) },
	{ 0.2, Vector(1.02, 2.37, -2.98), Angle(9.4, -18.4, -83.6) },
	{ 0.4, Vector(1.09, 2.52, -3.77), Angle(17.4, -90.2, -85.2) },
	{ 3.2, Vector(1.07, 2.48, -3.57), Angle(15.6, -71.9, -83.8) },
	{ 3.4, Vector(0.96, 2.26, -2.38), Angle(5.5, 34.5, -88.6) },
}
MH.Kills["mh_hammer3"] = {
	m2 = true, fam = "hammer", title = "Nailed", snd = "mh_hammer2", len = 6.3,
	at = { 1, -63 }, vat = { 2, -16 }, yaw = 90, turn = -3,
	hits = { { 0.63, "Spine1", 0.8 }, { 4.17, "Head1", 0.8 } },
	path = { { 47, -1 }, { -1, 10 }, { 8, 19 }, { 61, 3 }, { 23, 6 }, { 85, -2 } },
}
MH.Grips["mh_hammer3"] = {
	{ 0.0, Vector(0.91, 2.14, -1.79), Angle(7.0, 87.3, -94.7) },
	{ 0.2, Vector(1.02, 2.37, -2.98), Angle(9.4, -18.4, -83.6) },
	{ 0.4, Vector(1.09, 2.52, -3.77), Angle(17.4, -90.2, -85.2) },
	{ 3.2, Vector(1.07, 2.48, -3.57), Angle(15.6, -71.9, -83.8) },
	{ 3.4, Vector(0.96, 2.26, -2.38), Angle(5.5, 34.5, -88.6) },
	{ 3.6, Vector(0.91, 2.14, -1.79), Angle(7.0, 87.3, -94.7) },
}
MH.Kills["mh_hammer4"] = {
	m2 = true, fam = "hammer", title = "Shoulder and skull", snd = "mh_hammer3", len = 5.03,
	at = { -15, -20 }, vat = { -7, 20 }, yaw = 90, turn = -9,
	hits = { { 0.7, "R_UpperArm", 0.8 }, { 3.1, "Head1", 0.8 } },
	path = { { 40, -8 }, { -7, -9 }, { 23, -14 } },
}
MH.Grips["mh_hammer4"] = {
	{ 0.0, Vector(0.91, 2.14, -1.79), Angle(7.0, 87.3, -94.7) },
	{ 0.2, Vector(1.02, 2.37, -2.98), Angle(9.4, -18.4, -83.6) },
	{ 0.4, Vector(1.09, 2.52, -3.77), Angle(17.4, -90.2, -85.2) },
	{ 3.2, Vector(1.07, 2.48, -3.57), Angle(15.6, -71.9, -83.8) },
	{ 3.4, Vector(0.96, 2.26, -2.38), Angle(5.5, 34.5, -88.6) },
	{ 3.6, Vector(0.91, 2.14, -1.79), Angle(7.0, 87.3, -94.7) },
}
MH.Kills["mh_sledgehammer2"] = {
	m2 = true, fam = "sledgehammer", title = "One swing", snd = "mh_sledgehammer1", len = 3.13,
	at = { -9, -47 }, vat = { 0, 0 }, yaw = 90, turn = 12,
	hits = { { 0.8, "Head1", 1.7 } },
	path = { { 47, -9 }, { 8, -4 }, { 85, 5 } },
}
MH.Grips["mh_sledgehammer2"] = {
	{ 0.0, Vector(0.77, 2.30, 5.98), Angle(7.0, 87.3, -94.7) },
}
MH.Kills["mh_sledgehammer3"] = {
	m2 = true, fam = "sledgehammer", title = "Brought down", snd = "mh_sledgehammer2", len = 4.67,
	at = { 5, -70 }, vat = { -9, -9 }, yaw = 90, turn = 7,
	hits = { { 1.7, "R_Forearm", 1 } },
	path = { { 61, 14 }, { 14, 1 }, { 96, 15 }, { 23, 14 }, { 138, 35 }, { 152, 48 }, { 35, 33 } },
}
MH.Grips["mh_sledgehammer3"] = {
	{ 0.0, Vector(0.48, 1.34, 9.09), Angle(7.0, 87.3, -94.7) },
	{ 1.6, Vector(1.04, 2.72, 2.89), Angle(7.0, 87.3, -94.7) },
	{ 1.8, Vector(1.59, 4.11, -3.32), Angle(7.0, 87.3, -94.7) },
	{ 2.6, Vector(1.14, 2.86, 1.70), Angle(7.0, 87.3, -94.7) },
	{ 2.8, Vector(0.55, 1.47, 8.20), Angle(7.0, 87.3, -94.7) },
}
MH.Kills["mh_sledgehammer4"] = {
	m2 = true, fam = "sledgehammer", title = "Knee, then head", snd = "mh_sledgehammer3", len = 4.8,
	at = { -14, -104 }, vat = { -2, -72 }, yaw = 90, turn = -12, gib = 3.600,
	hits = { { 0.33, "Spine2", 1.5 }, { 2.13, "R_Thigh", 1.5 }, { 3.63, "L_Forearm", 0.8 } },
	path = { { 32, -12 }, { 16, 5 }, { 60, -13 }, { 87, -19 }, { 73, -1 }, { 104, -27 } },
}
MH.Grips["mh_sledgehammer4"] = {
	{ 0.0, Vector(0.77, 2.30, 5.98), Angle(7.0, 87.3, -94.7) },
	{ 0.4, Vector(1.22, 3.03, 0.70), Angle(7.0, 87.3, -94.7) },
	{ 4.0, Vector(0.95, 2.37, 3.82), Angle(7.0, 87.3, -94.7) },
	{ 4.2, Vector(0.74, 2.11, 6.20), Angle(7.0, 87.3, -94.7) },
	{ 4.8, Vector(1.35, 3.67, -0.56), Angle(7.0, 87.3, -94.7) },
}
MH.Kills["mh_fireaxe3"] = {
	m2 = true, fam = "fireaxe", title = "Felled", snd = "mh_fireaxe2", len = 4,
	at = { 32, -71 }, vat = { 7, -25 }, yaw = 90, turn = 18,
	hits = { { 0.63, "R_Forearm", 1 }, { 2.77, "Spine4", 1 }, { 4, "L_Calf", 1.3 } },
	path = { { 46, 25 }, { 22, 10 }, { 65, 24 }, { 87, 37 } },
}
MH.Grips["mh_fireaxe3"] = {
	{ 0.0, Vector(1.35, 2.68, -0.56), Angle(7.0, 87.3, -94.7) },
}
MH.Kills["mh_fireaxe4"] = {
	m2 = true, fam = "fireaxe", title = "Cut to pieces", snd = "mh_fireaxe3", len = 10.3,
	at = { 22, -115 }, vat = { 11, -46 }, yaw = 90, turn = -8,
	hits = { { 1.1, "Spine2", 1.3 }, { 2.87, "R_UpperArm", 1.3 }, { 3.17, "R_Forearm", 1.3 }, { 4.03, "R_Forearm", 1.3 }, { 6.53, "L_UpperArm", 1.3 }, { 6.8, "R_Thigh", 1.5 }, { 7.2, "R_Thigh", 1.3 }, { 7.77, "R_Calf", 1.3 }, { 8.5, "R_Calf", 1.5 } },
	path = { { 69, 11 }, { 12, 4 }, { 29, 18 }, { 44, 24 }, { 113, 21 }, { 64, 27 }, { 84, 19 } },
}
MH.Grips["mh_fireaxe4"] = {
	{ 0.0, Vector(1.33, 2.68, -0.57), Angle(7.0, 87.3, -94.7) },
	{ 7.4, Vector(2.05, 1.70, -9.80), Angle(7.0, 87.3, -94.7) },
	{ 9.4, Vector(1.33, 2.68, -0.57), Angle(7.0, 87.3, -94.7) },
}
MH.Kills["mh_katana2"] = {
	m2 = true, fam = "katana", title = "Through the skull", snd = "mh_katana1", len = 4.93,
	at = { 4, -83 }, vat = { 4, -45 }, yaw = 90, turn = 2,
	hits = { { 0.4, "Head1", 1.1 }, { 0.97, "Head1", 1 }, { 1.43, "Head1", 1.3 }, { 2.4, "Head1", 1.3 }, { 3.67, "Head1", 1.5 }, { 3.97, "Head1", 1.4 } },
	path = { { 38, 0 }, { 9, 2 }, { 58, 2 } },
}
MH.Grips["mh_katana2"] = {
	{ 0.0, Vector(1.35, 3.10, -0.59), Angle(7.0, 87.3, -94.7) },
}
MH.Kills["mh_katana3"] = {
	m2 = true, fam = "katana", title = "Run through", snd = "mh_katana2", len = 5.67,
	at = { -3, -64 }, vat = { 2, 1 }, yaw = 90, turn = -6, gib = 3.800,
	hits = { { 0.8, "Spine2", 1.8 }, { 1.17, "Spine2", 1.3 }, { 1.93, "Spine2", 1.3 }, { 2.43, "Spine2", 1.7 }, { 3.73, "Spine4", 1 } },
	path = { { 65, -5 }, { 17, 5 }, { 44, -2 }, { 84, -12 } },
}
MH.Grips["mh_katana3"] = {
	{ 0.0, Vector(1.35, 3.10, -0.59), Angle(7.0, 87.3, -94.7) },
}
MH.Kills["mh_katana4"] = {
	m2 = true, fam = "katana", title = "Four cuts", snd = "mh_katana3", len = 8.7,
	at = { 13, -77 }, vat = { 5, -33 }, yaw = 90, turn = -11, gib = 6.940,
	hits = { { 0.63, "R_Thigh", 1.8 }, { 2.9, "Spine4", 1.2 }, { 4.43, "Spine4", 1 }, { 4.77, "R_Forearm", 1 }, { 5.57, "R_Forearm", 1.5 }, { 6.9, "Head1", 1.5 } },
	path = { { 44, 8 }, { 11, 0 }, { 71, 8 }, { 24, 14 }, { 12, 22 } },
}
MH.Grips["mh_katana4"] = {
	{ 0.0, Vector(1.35, 3.10, -0.59), Angle(7.0, 87.3, -94.7) },
}
MH.Kills["mh_shard4"] = {
	m2 = true, fam = "shard", title = "Throat and temple", snd = "mh_shard3", len = 8.33,
	at = { -6, -45 }, vat = { -3, -5 }, yaw = 90, turn = -6,
	hits = { { 0.9, "L_Thigh", 0.8 }, { 2.03, "Spine1", 0.8 }, { 3, "Head1", 1.5 }, { 3.3, "Head1", 1.5 }, { 3.6, "Head1", 1.5 }, { 3.9, "Head1", 1.5 }, { 4.2, "Head1", 1.5 }, { 4.5, "Head1", 1.5 }, { 5.13, "R_UpperArm", 1.8 }, { 6.6, "Spine4", 1.5 } },
	path = { { 40, -3 }, { 10, -6 }, { 25, -14 }, { 63, -4 } },
}
MH.Grips["mh_shard4"] = {
	{ 0.0, Vector(1.91, 3.05, -2.56), Angle(-0.5, 87.9, -94.7) },
}
MH.Kills["mh_mace2"] = {
	m2 = true, fam = "mace", title = "Caved in", snd = "mh_mace1", len = 5.33,
	at = { 3, -57 }, vat = { 1, -23 }, yaw = 90, turn = 4,
	hits = { { 0.63, "Head1", 1.2 }, { 1.33, "Head1", 1 }, { 2.1, "Spine2", 1.3 }, { 2.7, "Spine2", 0.8 }, { 3.92, "Head1", 1.5 } },
	path = { { 34, 2 }, { 53, 2 }, { -15, -1 }, { 77, 3 } },
}
MH.Grips["mh_mace2"] = {
	{ 0.0, Vector(1.35, 3.10, -0.59), Angle(7.0, 87.3, -94.7) },
}

-- which of our weapons can do which
MH.NewFor["weapon_hg_crowbar"] = { "mh_crowbar2", "mh_crowbar3" }
MH.NewFor["weapon_hg_crowbar_gordon"] = { "mh_crowbar2", "mh_crowbar3" }
MH.NewFor["weapon_bat"] = { "mh_bat2", "mh_bat3", "mh_bat4" }
MH.NewFor["weapon_batmetal"] = { "mh_bat2", "mh_bat3", "mh_bat4" }
MH.NewFor["weapon_hg_machete"] = { "mh_cleaver2", "mh_cleaver4" }
MH.NewFor["weapon_hg_cleaver"] = { "mh_cleaver2", "mh_cleaver4" }
MH.NewFor["weapon_hg_kukri"] = { "mh_cleaver2", "mh_cleaver4" }
MH.NewFor["weapon_hg_taiga"] = { "mh_cleaver2", "mh_cleaver4" }
MH.NewFor["weapon_hammer"] = { "mh_hammer2", "mh_hammer3", "mh_hammer4" }
MH.NewFor["weapon_hg_sledgehammer"] = { "mh_sledgehammer2", "mh_sledgehammer3", "mh_sledgehammer4" }
MH.NewFor["weapon_hg_fireaxe"] = { "mh_fireaxe3", "mh_fireaxe4" }
MH.NewFor["weapon_hg_axe"] = { "mh_fireaxe3", "mh_fireaxe4" }
MH.NewFor["weapon_hg_katana"] = { "mh_katana2", "mh_katana3", "mh_katana4" }
MH.NewFor["weapon_hg_mace"] = { "mh_mace2" }
MH.NewFor["weapon_hg_glassshard"] = { "mh_shard4" }
MH.NewFor["weapon_hg_glassshard_taped"] = { "mh_shard4" }
MH.NewFor["weapon_buck200knife"] = { "mh_shard4" }
MH.NewFor["weapon_sogknife"] = { "mh_shard4" }
MH.NewFor["weapon_melee"] = { "mh_shard4" }
MH.NewFor["weapon_pocketknife"] = { "mh_shard4" }
MH.NewFor["weapon_kabar"] = { "mh_shard4" }
MH.NewFor["weapon_bayonet"] = { "mh_shard4" }
MH.NewFor["weapon_kitchenknife"] = { "mh_shard4" }

-- our weapons' models laid over the ones the animations were made with
MH.Align["weapon_hg_crowbar"] = { "models/weapons/tfa_nmrih/w_me_crowbar.mdl", Vector(-1.13, 4.62, -1.09), Angle(-58.7, 178.1, 96.3) }
MH.Align["weapon_hg_crowbar_gordon"] = { "models/weapons/tfa_nmrih/w_me_crowbar.mdl", Vector(-1.13, 4.62, -1.09), Angle(-58.7, 178.1, 96.3) }
MH.Align["weapon_bat"] = { "models/weapons/tfa_nmrih/w_me_bat_wood.mdl", Vector(-0.02, 2.97, -0.22), Angle(-30.4, -0.7, -88.7) }
MH.Align["weapon_batmetal"] = { "models/weapons/tfa_nmrih/w_me_bat_metal.mdl", Vector(-0.00, 13.60, -0.08), Angle(17.5, 179.6, -90.9) }
MH.Align["weapon_hg_machete"] = { "models/weapons/tfa_nmrih/w_me_machete.mdl", Vector(1.05, 9.00, 0.01), Angle(83.6, 170.5, -91.9) }
MH.Align["weapon_hg_cleaver"] = { "models/weapons/tfa_nmrih/w_me_cleaver.mdl", Vector(2.80, -2.62, -1.39), Angle(-83.9, -8.8, -90.1) }
MH.Align["weapon_hg_kukri"] = { "models/weapons/tfa_ins2/w_gurkha.mdl", Vector(0.93, 1.97, 0.02), Angle(84.5, 169.3, -171.9) }
MH.Align["weapon_hg_taiga"] = { "models/bf4_sweps/w_knife_machete.mdl", Vector(-2.40, 1.36, 0.09), Angle(-85.2, -5.5, -116.2) }
MH.Align["weapon_hammer"] = { "models/weapons/zcity/w_hammer.mdl", Vector(-2.96, -7.02, 1.64), Angle(-1.3, -0.3, 1.6) }
MH.Align["weapon_hg_sledgehammer"] = { "models/weapons/tfa_nmrih/w_me_sledge.mdl", Vector(2.84, 7.80, 0.01), Angle(89.7, 50.7, -21.0) }
MH.Align["weapon_hg_fireaxe"] = { "models/weapons/tfa_nmrih/w_me_axe_fire.mdl", Vector(0.32, 3.81, 0.07), Angle(88.8, -6.4, -89.0) }
MH.Align["weapon_hg_axe"] = { "models/props/cs_militia/axe.mdl", Vector(0.24, 4.24, -0.04), Angle(-2.2, -6.5, -180.0) }
MH.Align["weapon_hg_katana"] = { "models/weapons/tfa_l4d2/w_kf2_katana.mdl", Vector(0.30, 13.83, 0.08), Angle(0.4, -89.5, 98.9) }
MH.Align["weapon_hg_mace"] = { "models/wm/mace/w.mdl", Vector(-0.01, 12.06, 0.57), Angle(-54.9, -166.6, -179.5) }
MH.Align["weapon_hg_glassshard"] = { "models/z_city/wep_glass_shard.mdl", Vector(0.59, 5.71, 0.26), Angle(0.9, 175.8, -179.9) }
MH.Align["weapon_hg_glassshard_taped"] = { "models/z_city/wep_ducttaped_glass_shard.mdl", Vector(0.45, 5.68, 0.27), Angle(1.0, 174.7, -180.0) }
MH.Align["weapon_buck200knife"] = { "models/zcity/weapons/custom_knife/buck.mdl", Vector(-0.50, -2.46, 0.26), Angle(-0.1, -94.1, 91.2) }
MH.Align["weapon_sogknife"] = { "models/zcity/weapons/w_sog_knife.mdl", Vector(-0.27, -0.65, 0.27), Angle(-89.5, 55.8, -148.6) }
MH.Align["weapon_melee"] = { "models/weapons/combatknife/tactical_knife_iw7_wm.mdl", Vector(-0.95, -1.62, 0.26), Angle(0.1, 82.8, -90.8) }
MH.Align["weapon_pocketknife"] = { "models/weapons/w_knife_swch.mdl", Vector(-0.32, -1.48, 0.27), Angle(1.8, -9.4, -91.4) }
MH.Align["weapon_kabar"] = { "models/weapons/tfa_ins2/w_marinebayonet.mdl", Vector(0.05, 0.94, 0.10), Angle(-88.3, 176.9, -179.0) }
MH.Align["weapon_bayonet"] = { "models/weapons/tfa_ins2/w_marinebayonet.mdl", Vector(0.05, 0.94, 0.10), Angle(-88.3, 176.9, -179.0) }
MH.Align["weapon_kitchenknife"] = { "models/weapons/mw22/att_p33_me_tac_knife03_v0.mdl", Vector(-0.44, 0.87, 0.27), Angle(0.8, 177.0, -90.3) }
