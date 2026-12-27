-- Ported EFT / DayZ armor balance and coverage.
--
-- Protection uses the ZCity scale:
--   1.5 = I, 4 = II, 8 = IIIA, 12 = III, 16 = III+, 22 = IV.
-- Coverage is category based because the armor models alone do not tell us
-- whether a carrier has side or groin protection; EFT wiki zones were used.
--
-- Torso categories: light (front/back), sides (front/back/sides),
-- groin (front/back/sides/groin), full (front/back/sides/groin/neck).
-- Head categories: open (no ear coverage), full (ears), ears, face.

local DATA = {
	torso = {},
	head = {},
	face = {},
	ears = {},
}

local function S(slot, ids, prot, cov)
	for _, id in ipairs(ids) do
		DATA[slot][id] = { prot = prot, cov = cov }
	end
end

-- DayZ
S("torso", {
	"eq_dayz_field_vest_black", "eq_dayz_field_vest_camo",
	"eq_dayz_field_vest_khaki", "eq_dayz_field_vest_olive",
	"eq_dayz_field_vest_winter",
}, 1.5, "soft")
S("torso", { "eq_dayz_stab_vest" }, 4, "soft")
S("torso", { "eq_dayz_tactical_vest_black", "eq_dayz_tactical_vest_olive" }, 4, "soft")

-- EFT torso
S("torso", { "eq_eft_6b43_vest" }, 22, "full")
S("torso", { "eq_eft_6b515", "eq_eft_6b516" }, 16, "groin")
S("torso", {
	"eq_eft_aacpc", "eq_eft_ars_arma_a18", "eq_eft_banshee",
	"eq_eft_cpc_ge", "eq_eft_crye_precision_avs",
	"eq_eft_eagle_industries_mmac", "eq_eft_m1", "eq_eft_m2",
	"eq_eft_osprey_mk4a_a", "eq_eft_rbav_af", "eq_eft_strandhogg",
	"eq_eft_tv110", "eq_eft_tv115",
}, 16, "sides")
S("torso", {
	"eq_eft_eai_mbss", "eq_eft_mbav_tagilla", "eq_eft_plateframe_ge",
	"eq_eft_tactec", "eq_eft_trooper_tfo",
}, 16, "light")
S("torso", { "eq_eft_bagariy" }, 22, "sides")
S("torso", { "eq_eft_iotv_gen4_vest" }, 22, "full")
S("torso", { "eq_eft_korund" }, 22, "sides")
S("torso", { "eq_eft_osprey_mk4a_p" }, 16, "groin")
S("torso", { "eq_eft_zhuk3_press" }, 12, "sides")
S("torso", { "eq_jack_sv_vest" }, 4, "soft")

-- DayZ head
S("head", { "eq_dayz_assault_helmet" }, 12, "full")
S("head", {
	"eq_dayz_motobiker_helmet_black", "eq_dayz_motobiker_helmet_blue",
	"eq_dayz_motobiker_helmet_green", "eq_dayz_motobiker_helmet_grey",
	"eq_dayz_motobiker_helmet_lime", "eq_dayz_motobiker_helmet_red",
	"eq_dayz_motobiker_helmet_white", "eq_dayz_motobiker_helmet_yellow",
}, 1.5, "open")

-- EFT head
S("head", {
	"eq_eft_6b47", "eq_eft_6b47_cover",
	"eq_eft_achhc_black", "eq_eft_achhc_olive",
	"eq_eft_msa_ach_tc_2001", "eq_eft_msa_ach_tc_2002",
	"eq_eft_tc_800", "eq_eft_untar_helmet",
}, 12, "full")
S("head", {
	"eq_eft_fast_mt_black", "eq_eft_fast_mt_tan",
	"eq_eft_galvion_caiman", "eq_eft_tac_kek_fast_mt",
}, 12, "open")
S("head", {
	"eq_eft_fast_mt_black_slaap", "eq_eft_fast_mt_tan_slaap",
	"eq_eft_galvion_caiman_applique",
}, 12, "full")
S("head", { "eq_eft_altyn" }, 22, "full")
S("head", { "eq_eft_bastion", "eq_eft_bastion_shield", "eq_eft_neosteel" }, 16, "full")

-- DayZ face
S("face", {
	"eq_dayz_combat_gas_mask", "eq_dayz_gas_mask",
	"eq_dayz_hockey_mask", "eq_dayz_nbc_gasmask",
}, 1.5, "face")

-- EFT face
S("face", { "eq_eft_altyn_face_shield" }, 22, "face")
S("face", { "eq_eft_neosteel_mandible", "eq_eft_shmaska_1sh_shield", "eq_eft_shmaska_1sh_shield_killa" }, 16, "face")
S("face", {
	"eq_eft_caiman_fa_visor", "eq_eft_cqcm",
	"eq_eft_fast_mandible", "eq_eft_fast_mt_shield", "eq_eft_fast_visor",
}, 12, "face")
S("face", { "eq_eft_caiman_mandible" }, 8, "face")
S("face", {
	"eq_eft_gp_5", "eq_eft_gp_7", "eq_eft_respirator_3m", "eq_eft_sotr", "mask4",
}, 1.5, "face")

-- EFT ears
S("ears", { "eq_eft_fast_side_armor_black", "eq_eft_fast_side_armor_tan" }, 12, "ears")

local function applyData()
	for slot, list in pairs(DATA) do
		local armors = hg.armor and hg.armor[slot]
		if armors then
			for id, d in pairs(list) do
				local a = armors[id]
				if a then
					a.protection = d.prot
					a.coverage = d.cov
				end
			end
		end
	end
end

applyData()

-- Hitbox helpers -------------------------------------------------------------

local function addBox(id, bone, uid, pos, ang, size, prot)
	if not (hg.organism and hg.organism.HitBox and hg.organism.CreateHitBox) then return end
	local hb = hg.organism:HitBox(bone, id, 1, pos, ang, size, Color(0, 255, 0), true, prot)
	hg.organism:CreateHitBox(uid, hb)
end

local function torsoBoxes(id, cov, prot)
	-- Every torso piece covers the chest and upper back; soft armor and plates
	-- also cover the abdomen.
	addBox(id, "ValveBiped.Bip01_Spine2", "Front", Vector(3, 7, 0), Angle(0, 0, 0), Vector(7, 2, 6), prot)
	addBox(id, "ValveBiped.Bip01_Spine2", "Back", Vector(3, -2.5, 0), Angle(0, 0, 0), Vector(7, 1, 6), prot)
	addBox(id, "ValveBiped.Bip01_Spine1", "FrontLower", Vector(0, 3, 0), Angle(0, 0, 0), Vector(6, 2, 5), prot)
	addBox(id, "ValveBiped.Bip01_Spine1", "BackLower", Vector(0, -2, 0), Angle(0, 0, 0), Vector(6, 2, 5), prot)

	if cov ~= "light" then
		addBox(id, "ValveBiped.Bip01_Spine2", "LeftSide", Vector(-3.5, 2.5, 6.5), Angle(0, 0, 90), Vector(3, 1, 4.5), prot)
		addBox(id, "ValveBiped.Bip01_Spine2", "RightSide", Vector(-3.5, 2.5, -6.5), Angle(0, 0, 90), Vector(3, 1, 4.5), prot)
	end

	if cov == "groin" or cov == "full" then
		addBox(id, "ValveBiped.Bip01_Pelvis", "Groin", Vector(0, 2, 0), Angle(0, 0, 0), Vector(5, 3, 4), prot)
	end

	if cov == "full" then
		addBox(id, "ValveBiped.Bip01_Neck1", "Neck", Vector(0, 0, 0), Angle(0, 0, 0), Vector(4, 4, 4), prot)
	end
end

local function headBoxes(id, cov, prot, addEars)
	addBox(id, "ValveBiped.Bip01_Head1", "Top", Vector(7.8, -1.5, 0), Angle(0, 0, 0), Vector(1, 3.5, 3.5), prot)
	addBox(id, "ValveBiped.Bip01_Head1", "Front", Vector(6.5, -6, 0), Angle(0, 0, 0), Vector(2, 1, 3.5), prot)
	addBox(id, "ValveBiped.Bip01_Head1", "Back", Vector(4.5, 3, 0), Angle(0, 0, 0), Vector(4, 1, 3.5), prot)
	addBox(id, "ValveBiped.Bip01_Head1", "Left", Vector(5.8, -3.5, 3.5), Angle(0, 15, 0), Vector(1.8, 2, 1), prot)
	addBox(id, "ValveBiped.Bip01_Head1", "Right", Vector(5.8, -3.5, -3.5), Angle(0, 15, 0), Vector(1.8, 2, 1), prot)

	if addEars then
		addBox(id, "ValveBiped.Bip01_Head1", "EarL", Vector(4, -1, 4.5), Angle(0, 0, 0), Vector(3, 2, 1.5), prot)
		addBox(id, "ValveBiped.Bip01_Head1", "EarR", Vector(4, -1, -4.5), Angle(0, 0, 0), Vector(3, 2, 1.5), prot)
	end
end

local function faceBoxes(id, prot)
	addBox(id, "ValveBiped.Bip01_Head1", "Face", Vector(3.5, -4, 0), Angle(0, 0, 0), Vector(5, 3, 4.5), prot)
end

local function earBoxes(id, prot)
	addBox(id, "ValveBiped.Bip01_Head1", "EarL", Vector(4, -1, 4.5), Angle(0, 0, 0), Vector(3, 2, 1.5), prot)
	addBox(id, "ValveBiped.Bip01_Head1", "EarR", Vector(4, -1, -4.5), Angle(0, 0, 0), Vector(3, 2, 1.5), prot)
end

local function buildHitboxes()
	applyData()

	for slot, list in pairs(DATA) do
		local armors = hg.armor and hg.armor[slot]
		if armors then
			for id, d in pairs(list) do
				if armors[id] then
					if slot == "torso" then
						torsoBoxes(id, d.cov, d.prot)
					elseif slot == "head" then
						headBoxes(id, d.cov, d.prot, d.cov == "full")
					elseif slot == "face" then
						faceBoxes(id, d.prot)
					elseif slot == "ears" then
						earBoxes(id, d.prot)
					end
				end
			end
		end
	end
end

hook.Add("InitPostEntity", "eq_armor_hitboxes", buildHitboxes)

if SERVER then
	hook.Add("InitPostEntity", "eq_armor_inputs", function()
		if not hg.ArmorProtec then return end

		for slot, list in pairs(DATA) do
			local armors = hg.armor and hg.armor[slot]
			if armors then
				for id, d in pairs(list) do
					if armors[id] then
						local placement = slot
						local scale = (slot == "torso") and 0.7 or 0.85
						local scaleprot = (slot == "torso") and 0.45 or 0.8
						local punch = (slot == "head" or slot == "face")

						hg.organism.input_list[id] = function(org, bone, dmg, dmgInfo, ...)
							return hg.ArmorProtec(org, bone, dmg, dmgInfo, placement, id, scale, scaleprot, punch, ...)
						end
					end
				end
			end
		end
	end)
end
