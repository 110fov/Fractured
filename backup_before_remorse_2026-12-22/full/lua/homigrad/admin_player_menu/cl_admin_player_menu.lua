-- Right-click admin options in the tab menu. Only ULX admins and superadmins
-- see them; the server re-checks the same groups before doing anything.
hg = hg or {}
hg.AdminPlayerMenu = hg.AdminPlayerMenu or {}
local APM = hg.AdminPlayerMenu

local hasAccess = false

local function isULXAdmin()
	if hasAccess then return true end

	local ply = LocalPlayer()
	if not IsValid(ply) then return false end

	local group = ply.GetUserGroup and ply:GetUserGroup() or ""
	if group == "admin" or group == "superadmin" then return true end

	return ply:IsAdmin() or ply:IsSuperAdmin()
end

net.Receive("HG_AdminPerm", function()
	hasAccess = net.ReadBool()
end)

function APM.CanUse()
	return isULXAdmin()
end

local function sendAdminAction(kind, target, arg1, arg2, when)
	net.Start("HG_AdminPlayerAction")
	net.WriteString(kind)
	net.WriteEntity(target)
	net.WriteString(arg1 or "")
	net.WriteString(arg2 or "")
	net.WriteUInt(when == "next" and 1 or 0, 1)
	net.SendToServer()
end

local function professionList()
	local round = CurrentRound and CurrentRound()
	local list = round and round.Professions
	if not list then
		local hmcd = zb and zb.modes and zb.modes["hmcd"]
		list = hmcd and hmcd.Professions
	end

	local sorted = {}
	for key, info in pairs(list or {}) do
		sorted[#sorted + 1] = {key = key, name = (info and info.Name) or key}
	end
	table.sort(sorted, function(a, b) return a.name < b.name end)

	return sorted
end

local function threatList()
	local mode = zb and zb.modes and zb.modes["overstimulated"]
	return (mode and mode.ThreatNames) or { "Messianic", "Paranoid", "Decrepit" }
end

function APM.Populate(menu, target)
	if not IsValid(target) or not target:IsPlayer() then return end

	local who = target:Nick()

	local traitor = menu:AddSubMenu("Set traitor")
	traitor:AddOption("Instantly", function() sendAdminAction("traitor", target, "", "", "now") end)
	traitor:AddOption("Next round", function() sendAdminAction("traitor", target, "", "", "next") end)

	local assistant = menu:AddSubMenu("Set traitor assistant")
	assistant:AddOption("Instantly", function() sendAdminAction("assistant", target, "", "", "now") end)
	assistant:AddOption("Next round", function() sendAdminAction("assistant", target, "", "", "next") end)

	local occupation = menu:AddSubMenu("Set occupation")
	local occupationNow = occupation:AddSubMenu("Instantly")
	local occupationNext = occupation:AddSubMenu("Next round")
	for _, prof in ipairs(professionList()) do
		occupationNow:AddOption(prof.name, function() sendAdminAction("occupation", target, prof.key, "", "now") end)
		occupationNext:AddOption(prof.name, function() sendAdminAction("occupation", target, prof.key, "", "next") end)
	end
	occupationNow:AddOption("None", function() sendAdminAction("occupation", target, "none", "", "now") end)
	occupationNext:AddOption("None", function() sendAdminAction("occupation", target, "none", "", "next") end)

	local threat = menu:AddSubMenu("Set threat")
	local threatNow = threat:AddSubMenu("Instantly")
	local threatNext = threat:AddSubMenu("Next round")
	for _, name in ipairs(threatList()) do
		threatNow:AddOption(name, function() sendAdminAction("threat", target, name, "", "now") end)
		threatNext:AddOption(name, function() sendAdminAction("threat", target, name, "", "next") end)
	end

	menu:AddSpacer()

	menu:AddOption("Set karma", function()
		Derma_StringRequest("Set karma", "New karma for " .. who .. ":", tostring(math.Round(target.Karma or 100)), function(text)
			if tonumber(text) then sendAdminAction("karma", target, text, "") end
		end)
	end)

	menu:AddOption("ZCity notify", function()
		Derma_StringRequest("ZCity notify", "Message for " .. who .. ":", "", function(text)
			if text and text ~= "" then sendAdminAction("notify", target, text, "") end
		end)
	end)

	menu:AddOption("Kick (ULX)", function()
		Derma_StringRequest("ULX kick", "Reason:", "", function(reason)
			sendAdminAction("kick", target, reason, "")
		end)
	end)

	menu:AddOption("Ban (ULX)", function()
		Derma_StringRequest("ULX ban", "Ban length in minutes (0 = permanent):", "0", function(minutes)
			if not tonumber(minutes) then return end
			Derma_StringRequest("ULX ban", "Reason:", "", function(reason)
				sendAdminAction("ban", target, minutes, reason)
			end)
		end)
	end)
end

net.Receive("HG_AdminRoleSync", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end

	ply.isTraitor = net.ReadBool()
	ply.MainTraitor = net.ReadBool()

	local profession = net.ReadString()
	ply.Profession = profession ~= "" and profession or nil
end)
