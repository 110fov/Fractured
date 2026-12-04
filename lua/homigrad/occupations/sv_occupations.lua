-- Occupation persistence, unlocks and spawn loadouts.
hg.occs = hg.occs or {}
local O = hg.occs

sql.Query("CREATE TABLE IF NOT EXISTS hg_occupations (steamid TEXT PRIMARY KEY, data TEXT);")

util.AddNetworkString("hg_occ_sync")
util.AddNetworkString("hg_occ_unlock")
util.AddNetworkString("hg_occ_toggle")
util.AddNetworkString("hg_occ_tree")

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
		[2] = {"weapon_scalpel", "weapon_medkit_sh"},
		[3] = {"weapon_bigbandage_sh", "weapon_tourniquet", "weapon_adrenaline"},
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

function O.ApplyLoadout(ply)
	if not IsValid(ply) or not ply:Alive() or O.IsTraitor(ply) then return end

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
end

local function CanUnlock(ply, role, key)
	if O.IsTraitor(ply) then return false, "Traitors cannot use occupations." end
	if not O.Info[role] or not O.NodeByKey[key] then return false, "Invalid occupation node." end
	if O.Owned(ply, role, key) then return false, "Already unlocked." end

	local index
	for i, node in ipairs(O.Nodes) do
		if node.key == key then index = i break end
	end

	local previous = O.Nodes[index - 1]
	if previous and not O.Owned(ply, role, previous.key) then
		return false, "Unlock the previous node first."
	end

	local node = O.NodeByKey[key]
	local level, fracture = LevelOf(ply)
	if level < node.level then return false, "Requires level " .. node.level .. "." end
	if fracture < node.price then return false, "Requires " .. node.price .. " Fracture$." end

	return true
end

local function Unlock(ply, role, key)
	local ok, message = CanUnlock(ply, role, key)
	if not ok then
		if message then ply:Notify(message, true, "occ", 3) end
		return
	end

	local node = O.NodeByKey[key]
	local data = O.Data(ply)
	if node.price > 0 and XP and XP.GiveFracture then
		XP.GiveFracture(ply, -node.price)
	end

	data.owned[role .. "_" .. key] = true
	Save(ply)
	Sync(ply)
	ply:Notify((O.Info[role].name or role) .. ": " .. node.label .. " unlocked.", true, "occ", 3)
end

local function Toggle(ply, role, on)
	if O.IsTraitor(ply) then return end
	if not O.Info[role] or not O.Owned(ply, role, "base") then return end

	local data = O.Data(ply)
	data.abilities[role] = on and true or nil
	Save(ply)
	Sync(ply)
end

local function SelectTree(ply, role)
	if O.IsTraitor(ply) then return end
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

hook.Add("PlayerInitialSpawn", "hg_occ_load", function(ply)
	Load(ply)
	Sync(ply)
end)

hook.Add("PlayerSpawn", "hg_occ_loadout", function(ply)
	timer.Simple(0.2, function()
		if IsValid(ply) then O.ApplyLoadout(ply) end
	end)
end)

hook.Add("PlayerDisconnected", "hg_occ_save", Save)
hook.Add("ShutDown", "hg_occ_save", function()
	for _, ply in player.Iterator() do Save(ply) end
end)

-- Traitors keep their unlocks but the shared helpers return zero power for them.
hook.Add("PlayerSpawn", "hg_occ_traitor_clear", function(ply)
	if not IsValid(ply) or not O.IsTraitor(ply) then return end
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

hook.Add("PlayerPostThink", "hg_occ_huntsman_speed", function(ply)
	if not ply:Alive() then return end

	local mul = O.HuntsmanSpeedMul(ply)
	if mul <= 1 then return end

	local run = GetConVar("hg_movement_runspeed")
	local walk = GetConVar("hg_movement_walkspeed")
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
