-- Server side of the tab-menu admin options.
-- Only ULX "admin" and "superadmin" groups may use these actions.
if not SERVER then return end

util.AddNetworkString("HG_AdminPlayerAction")
util.AddNetworkString("HG_AdminRoleSync")
util.AddNetworkString("HG_AdminPerm")

hg = hg or {}
hg.AdminPending = hg.AdminPending or {}
hg.AdminPendingThreats = hg.AdminPendingThreats or {}

-- the owner's admin log (lua/homigrad/adminlog/sv_adminlog.lua)
local function ALog(ply, target, action, key, reason)
	local AL = hg and hg.AdminLog
	if not (AL and AL.Add) then return end
	xpcall(AL.Add, ErrorNoHaltWithStack, {
		actor = ply, target = target, action = action, key = key, reason = reason,
		source = "tab admin menu",
	})
end

local function IsULXAdmin(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return false end

	local group = ply.GetUserGroup and ply:GetUserGroup() or ""
	return group == "admin" or group == "superadmin"
end

-- The client decides whether to show the menu, but the server owns the real
-- permission. Tell the player directly instead of trusting a client group read.
local function sendAdminPerm(ply)
	if not IsValid(ply) then return end

	net.Start("HG_AdminPerm")
	net.WriteBool(IsULXAdmin(ply))
	net.Send(ply)
end

hook.Add("PlayerInitialSpawn", "hg_admin_player_menu_perm", function(ply)
	timer.Simple(1, function()
		if IsValid(ply) then sendAdminPerm(ply) end
	end)
end)
hook.Add("PlayerSpawn", "hg_admin_player_menu_perm", sendAdminPerm)

local function CanPunish(caller, target)
	if target == caller then return false, "You cannot do that to yourself." end

	local group = target.GetUserGroup and target:GetUserGroup() or ""
	if (group == "admin" or group == "superadmin")
	and caller:GetUserGroup() ~= "superadmin" then
		return false, "Only a superadmin can punish another admin."
	end

	return true
end

local function syncRole(ply)
	if not IsValid(ply) then return end

	net.Start("HG_AdminRoleSync")
	net.WriteBool(ply.isTraitor == true)
	net.WriteBool(ply.MainTraitor == true)
	net.WriteString(ply.Profession or "")
	net.Send(ply)
end

-- Same list the round start sends to the main traitor.
local function sendAssistantList(main)
	if not IsValid(main) or not main.isTraitor or not main.MainTraitor then return end

	local list = {}
	for _, other in player.Iterator() do
		if other.isTraitor then
			local appearance = other.CurAppearance
			if appearance then
				local color = appearance.AColor or color_white
				if not IsColor(color) then color = Color(color.r, color.g, color.b) end
				list[#list + 1] = {color, appearance.AName or other:Nick(), other:SteamID() or ""}
			end
		end
	end

	net.Start("HMCD_UpdateTraitorAssistants")
	net.WriteUInt(#list, 8)
	for _, info in ipairs(list) do
		net.WriteColor(info[1])
		net.WriteString(info[2])
		net.WriteString(info[3])
	end
	net.Send(main)
end

local function SetTraitor(target, main, instant)
	if not IsValid(target) or not target:IsPlayer() then return end

	target.isTraitor = true
	target.isGunner = false
	target.isPolice = false

	if main then
		for _, other in player.Iterator() do
			if other ~= target then
				local wasMain = other.MainTraitor
				other.MainTraitor = false
				if instant and wasMain and other.isTraitor then syncRole(other) end
			end
		end
	end
	target.MainTraitor = main and true or false

	if not instant then return end

	local round = CurrentRound and CurrentRound()
	if IsValid(target) and target:Alive() and round and round.Types and round.Types[round.Type] then
		local typ = round.Types[round.Type]
		if typ.TraitorLoot then typ.TraitorLoot(target) end
	end

	if round and round.Roles and round.Roles[round.Type] then
		local role = round.Roles[round.Type][target.isTraitor and "traitor" or "innocent"]
		if role and zb.GiveRole then zb.GiveRole(target, role.name, role.color) end
	end

	syncRole(target)
	target:ChatPrint(main and "An admin set you as the Traitor." or "An admin set you as a traitor assistant.")

	for _, other in player.Iterator() do
		if other ~= target and other.isTraitor and other.MainTraitor then sendAssistantList(other) end
	end
	if target.MainTraitor then sendAssistantList(target) end
end

local function SetProfession(target, key, instant)
	if not IsValid(target) or not target:IsPlayer() then return end

	-- Switching away from a special occupation removes its identity effects.
	if target.hgEggName and key ~= "niko" and hg.ClearEggIdentity then
		hg.ClearEggIdentity(target)
	end
	if target.hgCupcake and key ~= "cupcake" and hg.ClearCupcakeIdentity then
		hg.ClearCupcakeIdentity(target)
	end

	if key == "none" then
		target.Profession = nil
	else
		target.Profession = key

		if instant then
			if key == "cupcake" and hg.ApplyCupcakeIdentity then
				hg.ApplyCupcakeIdentity(target)
			elseif key == "niko" and hg.ApplyEggIdentity then
				hg.ApplyEggIdentity(target)
			end
		end
	end

	if instant then
		syncRole(target)
		target:ChatPrint("An admin set your occupation to " .. (key == "none" and "none" or key) .. ".")
	end
end

local function GetThreatMode()
	local round = CurrentRound and CurrentRound()
	if round and round.AdminSetThreat and round.ThreatNames then return round end
	return zb and zb.modes and zb.modes["overstimulated"]
end

local function SetThreat(target, role, instant)
	local mode = GetThreatMode()
	if not mode or not mode.AdminSetThreat then return false, "Overstimulated mode is not available." end

	if instant then
		if CurrentRound and CurrentRound() ~= mode then
			return false, "This is not an Overstimulated round; queue it for next round instead."
		end

		if not mode:AdminSetThreat(target, role, true) then
			return false, "Could not set that threat."
		end

		return true
	end

	hg.AdminPendingThreats[target:SteamID64()] = role
	return true
end

local function SetKarma(target, value)
	value = tonumber(value)
	if not value then return false end

	value = math.Clamp(math.Round(value), -60, zb.MaxKarma or 120)
	target.Karma = value
	target:SetNetVar("Karma", value)
	return true
end

local function ULXCmd(name)
	local cmds = ULib and ULib.cmds and ULib.cmds.translatedCmds
	return cmds and cmds[name]
end

local function KickTarget(caller, target, reason)
	reason = reason ~= "" and reason or "Kicked by an admin"

	local cmd = ULXCmd("ulx kick")
	if cmd and isfunction(cmd.fn) then
		local ok, err = pcall(cmd.fn, caller, target, reason)
		if not ok then caller:ChatPrint("[Admin menu] Kick failed: " .. tostring(err)) end
	elseif ULib and ULib.kick then
		ULib.kick(target, reason, caller)
	else
		target:Kick(reason)
	end
end

local function BanTarget(caller, target, minutes, reason)
	minutes = math.max(math.floor(tonumber(minutes) or 0), 0)
	reason = reason ~= "" and reason or "Banned by an admin"

	-- Bots cannot be really banned. Run the normal punishment show, then kick.
	if IsValid(target) and target:IsBot() then
		if hg.FunBan and isfunction(hg.FunBan.Punish) then
			hg.FunBan.Punish(target, reason, 0)
		else
			target:Kick(reason)
		end
		return
	end

	local cmd = ULXCmd("ulx ban")
	if cmd and isfunction(cmd.fn) then
		local ok, err = pcall(cmd.fn, caller, target, minutes, reason)
		if not ok then caller:ChatPrint("[Admin menu] Ban failed: " .. tostring(err)) end
	elseif ULib and ULib.addBan then
		ULib.addBan(target:SteamID(), minutes, reason, target:Nick(), caller)
	else
		target:Ban(minutes)
	end
end

-- Called from homicide's SpawnPlayers before the spawn loop.
function hg.ApplyAdminPendingSpawns()
	for _, ply in player.Iterator() do
		if not IsValid(ply) or ply:Team() == TEAM_SPECTATOR then continue end

		local id = ply:SteamID64()
		local data = hg.AdminPending[id]
		if not data then continue end

		hg.AdminPending[id] = nil

		if data.traitor then
			SetTraitor(ply, true, false)
		elseif data.assistant then
			SetTraitor(ply, false, false)
		end

		if data.profession then
			SetProfession(ply, data.profession, false)
		end
	end
end

-- Called from overstimulated's Intermission right after AssignTeams().
function hg.ApplyAdminPendingThreats(mode)
	if not mode or not mode.AdminSetThreat then return end

	for _, ply in player.Iterator() do
		if not IsValid(ply) or ply:Team() == TEAM_SPECTATOR then continue end

		local id = ply:SteamID64()
		local role = hg.AdminPendingThreats[id]
		if not role then continue end

		hg.AdminPendingThreats[id] = nil
		mode:AdminSetThreat(ply, role, false)
	end
end

net.Receive("HG_AdminPlayerAction", function(_, ply)
	if not IsULXAdmin(ply) then return end

	local action = net.ReadString()
	local target = net.ReadEntity()
	local arg1 = net.ReadString()
	local arg2 = net.ReadString()
	local when = net.ReadUInt(1)

	if not IsValid(target) or not target:IsPlayer() then return end

	local instant = when == 0

	if action == "traitor" or action == "assistant" then
		if instant then
			local round = CurrentRound and CurrentRound()
			if not round or not round.Types then
				ply:ChatPrint("Traitor roles only work in Homicide rounds.")
				return
			end

			if not target:Alive() then
				ply:ChatPrint("They must be alive for an instant change.")
				return
			end

			SetTraitor(target, action == "traitor", true)
			ALog(ply, target, "made them " .. (action == "traitor" and "the traitor" or "a traitor assistant") .. " (now)", action)
		else
			local data = hg.AdminPending[target:SteamID64()] or {}
			data.traitor = action == "traitor" or nil
			data.assistant = action == "assistant" or nil
			hg.AdminPending[target:SteamID64()] = data
			ply:ChatPrint("Queued for next round: " .. (action == "traitor" and "traitor." or "traitor assistant."))
			ALog(ply, target, "queued them as " .. (action == "traitor" and "the traitor" or "a traitor assistant") .. " next round", action)
		end
	elseif action == "occupation" then
		local round = CurrentRound and CurrentRound()
		local profs = round and round.Professions
		if not profs then
			local hmcd = zb and zb.modes and zb.modes["hmcd"]
			profs = hmcd and hmcd.Professions
		end

		if arg1 ~= "none" and (not profs or not profs[arg1]) then return end

		if instant then
			SetProfession(target, arg1, true)
			ALog(ply, target, "set occupation to " .. arg1 .. " (now)", "occupation")
		else
			local data = hg.AdminPending[target:SteamID64()] or {}
			data.profession = arg1 ~= "none" and arg1 or nil
			hg.AdminPending[target:SteamID64()] = data
			ply:ChatPrint("Queued for next round.")
			ALog(ply, target, "queued occupation " .. arg1 .. " next round", "occupation")
		end
	elseif action == "threat" then
		local mode = GetThreatMode()
		if not mode then
			ply:ChatPrint("Overstimulated mode is not available.")
			return
		end

		local valid = false
		for _, name in ipairs(mode.ThreatNames or {}) do
			if name == arg1 then valid = true break end
		end
		if not valid then return end

		local ok, err = SetThreat(target, arg1, instant)
		if not ok then
			ply:ChatPrint(err or "Could not set that threat.")
		else
			if not instant then ply:ChatPrint("Queued for next Overstimulated round.") end
			ALog(ply, target, (instant and "set threat role " or "queued threat role ") .. arg1 .. (instant and " (now)" or " next round"), "threat")
		end
	elseif action == "karma" then
		local ok, err = CanPunish(ply, target)
		if not ok then ply:ChatPrint(err) return end
		local AL = hg and hg.AdminLog
		local before = AL and AL.StatSnapshot and AL.StatSnapshot(target)
		if not SetKarma(target, arg1) then
			ply:ChatPrint("Invalid karma value.")
		elseif before and AL.StatEdit then
			xpcall(AL.StatEdit, ErrorNoHaltWithStack, ply, target, before, AL.StatSnapshot(target), "tab admin menu", "set karma")
		end
	elseif action == "notify" then
		if arg1 == "" then return end
		target:Notify(arg1, 0, "hg_admin_notify", 10)
		ALog(ply, target, "sent a notification", "notify", arg1)
		local AL = hg and hg.AdminLog
		if AL and AL.AddPM then xpcall(AL.AddPM, ErrorNoHaltWithStack, "notify", ply, target, arg1) end
	elseif action == "kick" then
		local ok, err = CanPunish(ply, target)
		if not ok then ply:ChatPrint(err) return end
		-- with ULib, its kick hook records this (with the reason)
		if not ULib then ALog(ply, target, "kicked", "kick", arg1) end
		KickTarget(ply, target, arg1)
	elseif action == "ban" then
		local ok, err = CanPunish(ply, target)
		if not ok then ply:ChatPrint(err) return end
		-- with ULib, its ban hook records this; bots are only kicked (fun ban)
		if not ULib or target:IsBot() then ALog(ply, target, "banned for " .. arg1 .. " min", "ban", arg2) end
		BanTarget(ply, target, arg1, arg2)
	end
end)
