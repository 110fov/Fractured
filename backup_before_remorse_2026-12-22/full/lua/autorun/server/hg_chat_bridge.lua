-- Chatbox compatibility bridge.
--
-- Atlas Chat / other custom chatboxes intercept the client-side OnPlayerChat
-- path used by cl_chat.lua. Handling the roleplay commands on PlayerSay lets
-- them still reach the server, and chat.AddText is understood by both the
-- stock chatbox and custom chatboxes.

local RP_COMMANDS = {
	["/me"] = function(ply, msg)
		return Color(255, 255, 175), ply:Nick() .. " " .. msg
	end,
	["/it"] = function(ply, msg)
		return Color(140, 140, 200), msg .. " - " .. ply:Nick()
	end,
	["/try"] = function(ply, msg)
		return Color(120, 200, 255), ply:Nick() .. " tries to " .. msg
	end,
	["/qa"] = function(ply, msg)
		return Color(255, 160, 255), "? " .. msg .. " ? - " .. ply:Nick()
	end,
	["/fix"] = function(ply, msg)
		local limb = string.lower(string.Trim(msg or ""))
		local id = ({ leg = 1, arm = 2, jaw = 3 })[limb]
		if not id then
			return Color(255, 120, 120), "Usage: /fix leg|arm|jaw"
		end
		if hg.FixDislocation then hg.FixDislocation(ply, { tostring(id), "0" }) end
		return Color(200, 255, 200), ply:Nick() .. " attempts to fix their dislocated " .. limb
	end,
	["/helpfix"] = function(ply, msg)
		local args = string.Explode(" ", msg or "")
		local targetKey, limb = args[1], string.lower(args[2] or "")
		local id = ({ leg = 1, arm = 2, jaw = 3 })[limb]
		if not targetKey or not id then
			return Color(255, 120, 120), "Usage: /helpfix <player> <leg|arm|jaw>"
		end

		local target
		local lower = string.lower(targetKey)
		for _, p in ipairs(player.GetAll()) do
			if string.find(string.lower(p:Nick()), lower, 1, true) then target = p break end
		end
		if not IsValid(target) then
			return Color(255, 120, 120), "Player not found: " .. targetKey
		end
		if hg.FixDislocation then hg.FixDislocation(ply, { tostring(id), "0" }, target) end
		return Color(200, 255, 200), ply:Nick() .. " attempts to fix " .. target:Nick() .. "'s dislocated " .. limb
	end,
}

hook.Add("PlayerSay", "HG_RPChatBridge", function(ply, text)
	if not IsValid(ply) or not isstring(text) then return end

	local first, rest = string.match(text, "^(%S+)%s*(.*)$")
	if not first then return end

	local fn = RP_COMMANDS[string.lower(first)]
	if not fn then return end

	local clr, message = fn(ply, rest or "")
	chat.AddText(clr, message)
	return ""
end)
