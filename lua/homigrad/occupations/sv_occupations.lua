-- Occupation persistence, unlocks and spawn loadouts.
hg.occs = hg.occs or {}
local O = hg.occs

sql.Query("CREATE TABLE IF NOT EXISTS hg_occupations (steamid TEXT PRIMARY KEY, data TEXT);")

util.AddNetworkString("hg_occ_sync")
util.AddNetworkString("hg_occ_unlock")
util.AddNetworkString("hg_occ_toggle")
util.AddNetworkString("hg_occ_tree")
util.AddNetworkString("hg_occ_request")

local function KeyOf(ply)
	return ply:SteamID64() or ply:SteamID()
end

local function DefaultData()
	return {owned = {}, abilities = {}, tree = nil}
end

local function Load(ply)
	local data = DefaultData()
	local key = KeyOf(ply)
	local row = key and sql.QueryRow("SELECT data FROM hg_occupations WHERE steamid = " .. sql.SQLStr(key) .. ";")

	if row and row.data then
		local ok, decoded = pcall(util.JSONToTable, row.data)
		if ok and istable(decoded) then
			data.owned = istable(decoded.owned) and decoded.owned or {}
			data.abilities = istable(decoded.abilities) and decoded.abilities or {}
			data.tree = isstring(decoded.tree) and decoded.tree or nil
		end
	end

	ply.hgOccupation = data
end

local function Save(ply)
	local data = IsValid(ply) and ply.hgOccupation
	local key = IsValid(ply) and KeyOf(ply)
	if not data or not key then return end

	sql.Query("INSERT OR REPLACE INTO hg_occupations (steamid, data) VALUES (" .. sql.SQLStr(key) .. ", " .. sql.SQLStr(util.TableToJSON(data)) .. ");")
end

-- the data is loaded on join; if that was missed (late file load, refresh),
-- load it the first time it's needed
function O.Data(ply)
	if not IsValid(ply) then return nil end
	if not ply.hgOccupation and ply:IsPlayer() and not ply:IsBot() then Load(ply) end
	return ply.hgOccupation
end

local function Sync(ply)
	if not IsValid(ply) then return end
	net.Start("hg_occ_sync")
	net.WriteTable(O.Data(ply) or DefaultData())
	net.Send(ply)
end

local function LevelOf(ply)
	local data = XP and XP.GetData and XP.GetData(ply)
	if data and XP.LevelForXP then return XP.LevelForXP(data.xp or 0), data.fracture or 0 end
	return ply:GetNWInt("hg_xp_level", 1), ply:GetNWInt("hg_xp_fracture", 0)
end

-- Loadouts are only for the chosen tree, and only while it is active.
-- shortcut: doctor T3 prosthetics need a limb/attachment system, add them when it exists.
local LOADOUTS = {
	doctor = {
		[1] = {"weapon_painkillers", "weapon_bandage_sh"},
		[2] = {"weapon_scalpel", "weapon_medkit_sh"},
		[3] = {"weapon_bigbandage_sh", "weapon_tourniquet", "weapon_hg_scissors", "weapon_adrenaline"},
	},
	huntsman = {
		[2] = {"weapon_bayonet"},
		[3] = {"weapon_hg_beartrap"},
	},
	cook = {
		[2] = {"weapon_kitchenknife", "weapon_smallconsumable", "weapon_bigconsumable", "weapon_bandage_sh"},
	},
}

local AMMO_POOL = {"9x19 mm Parabellum", ".45 ACP", "5.56x45 mm", "7.62x39 mm", "12/70 gauge"}

-- Occupation loadouts only belong to homicide rounds. The loader runs in every
-- gamemode (sandbox included), so without this gate a stored occupation would
-- hand out its kit anywhere.
local function IsHomicideRound()
	if engine.ActiveGamemode() ~= "zcity" then return false end
	if not (zb and zb.modes and CurrentRound) then return false end

	local mode = CurrentRound()
	if not istable(mode) then
		local key = zb.CROUND_MAIN or zb.CROUND
		mode = key and zb.modes[key]
	end

	-- Base homicide is "hmcd"; submodes (fractured, framed, fear, tension,
	-- meleecity, ...) inherit it through MODE.base / BaseClass.
	local seen = {}
	for _ = 1, 8 do
		if not istable(mode) then break end
		if mode.name == "hmcd" then return true end
		if seen[mode] then break end
		seen[mode] = true

		mode = mode.base and zb.modes[mode.base] or mode.BaseClass
	end

	return false
end

-- Fake-up calls Spawn() to restore the entity, but that is not a new life and
-- must not rebuild or replace the player's loadout.
local function IsFakeExit(ply)
	if OverrideSpawn then return true end
	return IsValid(ply) and ply.hg_fake_exiting == true
end

local function GiveEngineerKit(ply, tier)
	if tier >= 1 then
		ply:Give("weapon_screwdriver")
		ply:GiveAmmo(30, "Nails", true)
		local ammo = AMMO_POOL[math.random(#AMMO_POOL)]
		if game.GetAmmoID(ammo) > 0 then ply:GiveAmmo(30, ammo, true) end
	end
	if tier >= 2 then
		if hg.AddArmor then hg.AddArmor(ply, "helmet4") end
		if math.random(100) <= 5 then ply:Give("weapon_traitor_ied_shitty") end
	end
end

local function SelectHands(ply)
	if not IsValid(ply) or not ply:Alive() then return end
	local hands = ply:GetWeapon("weapon_hands_sh")
	if IsValid(hands) and ply:GetActiveWeapon() ~= hands then
		ply:SetActiveWeapon(hands)
		ply:SelectWeapon("weapon_hands_sh")
	end
end

function O.ApplyLoadout(ply)
	if not IsValid(ply) or not ply:Alive() or O.NoOccupation(ply) then return end

	-- Homicide-only, and never during the fake body's internal Spawn() handoff.
	if not IsHomicideRound() or IsFakeExit(ply) then return end

	local tree = O.SelectedTree(ply)
	if not tree or O.Power(ply, tree) <= 0 then return end

	local tier = O.Tier(ply, tree)
	local list = LOADOUTS[tree]
	if list then
		for t = 1, tier do
			for _, class in ipairs(list[t] or {}) do
				if not ply:HasWeapon(class) then ply:Give(class) end
			end
		end
	end

	if tree == "cook" and tier >= 3 and hg.AddArmor then hg.AddArmor(ply, "helmet4") end
	if tree == "engineer" then GiveEngineerKit(ply, tier) end

	-- Give() auto-switches to the new item, so players spawned holding their
	-- kit (a kitchen knife, a screwdriver...). Spawn with empty hands instead;
	-- the kit stays in the inventory. Checked again next tick in case the
	-- engine's auto-switch lands after Give returns.
	SelectHands(ply)
	timer.Simple(0, function() SelectHands(ply) end)
end

local function CanUnlock(ply, role, key)
	if not O.Info[role] or not O.NodeOf(role, key) then return false, "Invalid occupation node." end
	if not O.Data(ply) then return false, "Your skill data hasn't loaded yet, try again in a moment." end
	if O.Owned(ply, role, key) then return false, "Already unlocked." end
	local level, fracture = LevelOf(ply)
	local state, why = O.NodeState(ply, role, key, level, fracture)
	if state ~= "available" then return false, why end
	return true
end

local function Unlock(ply, role, key)
	local ok, message = CanUnlock(ply, role, key)
	if not ok then
		if message then ply:Notify(message, true, "occ", 3) end
		return
	end

	local node = O.NodeOf(role, key)
	local data = O.Data(ply)
	data.owned = data.owned or {}
	if node.price > 0 then
		-- take the money straight from the XP store (the same place NodeState read it)
		local xd = XP and XP.GetData and XP.GetData(ply)
		if xd then
			if (xd.fracture or 0) < node.price then
				ply:Notify("Not enough Fracture$.", true, "occ", 3)
				Sync(ply)
				return
			end
			XP.GiveFracture(ply, -node.price)
		end
	end

	data.owned[role .. "_" .. key] = true
	-- buying a role's base switches its ability on, so it works straight away
	if key == "base" then
		data.abilities = data.abilities or {}
		data.abilities[role] = true
		if not data.tree then data.tree = role end
	end
	Save(ply)
	Sync(ply)
	local label = node.key == "base" and "unlocked" or (node.label .. " unlocked")
	ply:Notify((O.Info[role].name or role) .. ": " .. label .. ".", true, "occ", 3)
end
local function Toggle(ply, role, on)
	if not O.Data(ply) then return end
	if not O.Info[role] or not O.Owned(ply, role, "base") then return end

	local data = O.Data(ply)
	data.abilities[role] = on and true or nil
	Save(ply)
	Sync(ply)
end

local function SelectTree(ply, role)
	if not O.Data(ply) then return end
	if not O.Info[role] or not O.Owned(ply, role, "base") or not O.Toggled(ply, role) then
		ply:Notify("Unlock and equip that occupation first.", true, "occ", 3)
		return
	end

	O.Data(ply).tree = role
	Save(ply)
	Sync(ply)
end

net.Receive("hg_occ_unlock", function(_, ply) Unlock(ply, net.ReadString(), net.ReadString()) end)
net.Receive("hg_occ_toggle", function(_, ply) Toggle(ply, net.ReadString(), net.ReadBool()) end)
net.Receive("hg_occ_tree", function(_, ply) SelectTree(ply, net.ReadString()) end)
-- the menu asks for a fresh copy whenever it opens
net.Receive("hg_occ_request", function(_, ply)
	if (ply.hgOccReqAt or 0) > CurTime() then return end
	ply.hgOccReqAt = CurTime() + 0.5
	O.Data(ply)
	Sync(ply)
end)

hook.Add("PlayerInitialSpawn", "hg_occ_load", function(ply)
	Load(ply)
	Sync(ply)
	-- the first message can land before the client is ready to read it
	timer.Simple(5, function() if IsValid(ply) then Sync(ply) end end)
end)

hook.Add("PlayerSpawn", "hg_occ_loadout", function(ply)
	-- Fake-up also fires PlayerSpawn while OverrideSpawn is set. That is not a
	-- new life: the player already has their kit and must keep it.
	if not IsValid(ply) or IsFakeExit(ply) then return end

	-- On a new round everyone spawns in the same tick; handing every kit out
	-- in one later tick too spiked the server. Spread them 50ms apart.
	timer.Simple(0.2 + (ply:EntIndex() % 20) * 0.05, function()
		if not IsValid(ply) or IsFakeExit(ply) then return end
		O.ApplyLoadout(ply)
	end)
end)

-- Homicide: everyone spawns with their hands out, never a loadout item.
-- Every Give() auto-selects the new weapon two ticks later (sh_utility
-- "pickupHuy") unless wep.DontEquipInstantly is set. Kits arrive on timers
-- (this file 0.2s+, traitor attachments, mode extras), after the spawn's own
-- noSound guard has ended, so for a short window after a real spawn every
-- new weapon except the hands is flagged. The flag is set here, synchronously;
-- pickupHuy reads it a tick later, so hook order does not matter.
local SPAWN_HANDS_WINDOW = 3
hook.Add("PlayerSpawn", "hg_hmcd_spawnhands", function(ply)
	if not IsValid(ply) or IsFakeExit(ply) then return end
	ply.hgSpawnHandsUntil = CurTime() + SPAWN_HANDS_WINDOW
end)
hook.Add("WeaponEquip", "hg_hmcd_spawnhands", function(wep, ply)
	if not IsValid(ply) or not IsValid(wep) then return end
	if (ply.hgSpawnHandsUntil or 0) < CurTime() then return end
	if wep:GetClass() == "weapon_hands_sh" or not IsHomicideRound() then return end
	wep.DontEquipInstantly = true
end)

hook.Add("PlayerDisconnected", "hg_occ_save", Save)
hook.Add("ShutDown", "hg_occ_save", function()
	for _, ply in player.Iterator() do Save(ply) end
end)

-- The hero keeps their unlocks but the shared helpers return zero power for
-- them. (Traitors keep their occupation as cover; see O.NoOccupation.)
hook.Add("PlayerSpawn", "hg_occ_traitor_clear", function(ply)
	if not IsValid(ply) or not O.NoOccupation(ply) then return end
	ply.Profession = nil
end)

-- Huntsman: extra stamina recovery and a small speed bonus.
hook.Add("Org Think", "hg_occ_huntsman", function(owner, org, timeValue)
	if not owner:IsPlayer() or not org.stamina then return end
	local power = O.Power(owner, "huntsman")
	if power <= 0 then return end

	local mul = O.HuntsmanStaminaMul(owner)
	org.stamina[1] = math.min(org.stamina[1] + (mul - 1) * timeValue * 24, org.stamina.max)
end)

local cvRun, cvWalk
hook.Add("PlayerPostThink", "hg_occ_huntsman_speed", function(ply)
	if not ply:Alive() then return end

	local mul = O.HuntsmanSpeedMul(ply)
	if mul <= 1 then return end

	-- (looked up once, not twice per player per tick)
	cvRun = cvRun or GetConVar("hg_movement_runspeed")
	cvWalk = cvWalk or GetConVar("hg_movement_walkspeed")
	local run, walk = cvRun, cvWalk
	if not run or not walk then return end

	local base = run:GetInt()
	local current = ply:GetRunSpeed()
	-- Only touch an unmodified speed, so debuffs and berserk modifiers win.
	if current >= base * 0.99 and current <= base * 1.05 then
		ply:SetRunSpeed(base * mul)
		ply:SetWalkSpeed(walk:GetInt() * mul)
	end
end)

-- Cook T1: notice laced or poisoned items under the crosshair.
hook.Add("Think", "hg_occ_cook_inspect", function()
	local now = CurTime()
	if (hg.occNextCookCheck or 0) > now then return end
	hg.occNextCookCheck = now + 0.4

	for _, ply in player.Iterator() do
		if ply:Alive() and O.Tier(ply, "cook") >= 1 then
			local tr = ply:GetEyeTrace()
			local ent = tr and tr.Entity
			if IsValid(ent) and not ent:IsPlayer() and not ent:IsNPC() then
				local laced = ent.ConsumePoisoned_KCN or ent.Poison_KCN or ent.poison or ent.poison1 or ent.poison2 or ent.poison3 or ent.poison4
				if laced and ply.hgOccSeen ~= ent then
					ply.hgOccSeen = ent
					ply:Notify("That " .. string.lower(ent.PrintName or "item") .. " looks off...", true, "occ_cook", 3)
				end
			end
		end
	end
end)
