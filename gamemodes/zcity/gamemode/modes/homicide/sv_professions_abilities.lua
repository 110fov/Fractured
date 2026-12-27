local MODE = MODE
local function occ() return hg.occs end

MODE.SendFootStepEvery = 3

local function IsCardboardBox(ent)
	if not IsValid(ent) then return false end

	local model = string.lower(ent:GetModel() or "")
	return string.find(model, "cardboard_box", 1, true) != nil or string.find(model, "cardboard_jox", 1, true) != nil
end

local function CanCraft(ply)
	return IsValid(ply) and (occ().Active(ply, "engineer") or occ().Tier(ply, "builder") >= 1)
end

util.AddNetworkString("HMCD_Professions_Abilities_AddFootstep")

hook.Add("HG_PlayerFootstep_Notify", "HMCD_Professions_Abilities", function(ply, pos, foot, snd, volume, filter)
	ply.ProfessionAbility_FootstepsAmt = (ply.ProfessionAbility_FootstepsAmt or 0) + 1

	if ply.ProfessionAbility_FootstepsAmt >= MODE.SendFootStepEvery then
		ply.ProfessionAbility_FootstepsAmt = 0

		local character_color = ply:GetNWVector("PlayerColor")
		if not IsColor(character_color) then
			character_color = Color(character_color[1] * 255, character_color[2] * 255, character_color[3] * 255)
		end

		local recipients = {}
		for _, recipient in player.Iterator() do
			if recipient ~= ply and occ().Active(recipient, "huntsman") then
				recipients[#recipients + 1] = recipient
			end
		end
		if #recipients == 0 then return end

		net.Start("HMCD_Professions_Abilities_AddFootstep")
			net.WriteVector(pos)
			net.WriteFloat(ply:EyeAngles().y)
			net.WriteBool(foot == 0)
			net.WriteColor(character_color, false)
			net.WriteString(ply:Nick())
		net.Send(recipients)
	end
end)

concommand.Add("hg_create_pipebomb", function(ply)
	if not IsValid(ply) or not ply:Alive() or not ply.organism or ply.organism.otrub or not CanCraft(ply) then return end

	local have_ammo
	local have_nails

	for id, amt in pairs(ply:GetAmmo()) do
		local name = game.GetAmmoName(id)

		if name == "Nails" and amt >= 3 then
			have_nails = true
			continue
		end

		local tbl = hg.ammotypeshuy[name]
		if tbl and tbl.BulletSettings and tbl.BulletSettings.Mass * amt > 50 then
			have_ammo = {name, amt}
		end
	end

	local have_pipe = ply:HasWeapon("weapon_leadpipe")
	if have_ammo and have_pipe and have_nails then
		local mass = hg.ammotypeshuy[have_ammo[1]].BulletSettings.Mass
		local left = math.Round((mass * have_ammo[2] - 50) / mass)
		-- made by hand (sh_craft_scenes.lua): all of it comes back if it is called off
		hg.Craft.Make(ply, "pipebomb", {
			take = { "weapon_leadpipe" },
			ammo = { Nails = 3, [have_ammo[1]] = have_ammo[2] - left },
			give = function(p) hg.Craft.Give(p, "weapon_hg_pipebomb_tpik") end,
		})
	end
end)

concommand.Add("hg_create_shitty_ied", function(ply)
	if not IsValid(ply) or not ply:Alive() or not ply.organism or ply.organism.otrub or not CanCraft(ply) then return end

	local tr = hg.eyeTrace(ply)
	if ply:GetAmmoCount("Nails") >= 9 and ply:HasWeapon("weapon_ducttape") and tr and IsCardboardBox(tr.Entity) then
		local box = tr.Entity
		local mdl, pos, ang, skin = box:GetModel(), box:GetPos(), box:GetAngles(), box:GetSkin()
		local ok = hg.Craft.Make(ply, "ied", {
			take = { "weapon_ducttape" },
			ammo = { Nails = 9 },
			give = function(p) hg.Craft.Give(p, "weapon_traitor_ied_shitty") end,
			-- the box is put back where it stood
			off = function()
				local new = ents.Create("prop_physics")
				if not IsValid(new) then return end
				new:SetModel(mdl)
				new:SetSkin(skin or 0)
				new:SetPos(pos)
				new:SetAngles(ang)
				new:Spawn()
			end,
		})
		if ok then box:Remove() end
	end
end)

concommand.Add("hg_create_molotov", function(ply)
	if not IsValid(ply) or not ply:Alive() or not ply.organism or ply.organism.otrub or not CanCraft(ply) then return end

	local have_barrel_nearby
	local have_bandage = ply:HasWeapon("weapon_bandage_sh") or ply:HasWeapon("weapon_bigbandage_sh")
	local have_bottle = ply:HasWeapon("weapon_hg_bottle")

	for _, ent in ipairs(ents.FindInSphere(ply:GetPos(), 64)) do
		if hg.gas_models[ent:GetModel()] and not ent:GetNWBool("EmptyBarrel", false) then
			have_barrel_nearby = true
			break
		end
	end

	if have_barrel_nearby and have_bandage and have_bottle then
		hg.Craft.Make(ply, "molotov", {
			take = { ply:HasWeapon("weapon_bandage_sh") and "weapon_bandage_sh" or "weapon_bigbandage_sh", "weapon_hg_bottle" },
			give = function(p) hg.Craft.Give(p, "weapon_hg_molotov_tpik") end,
		})
	end
end)
