-- Server side of the posture maker. Superadmins only; the command is a server
-- concommand (not a client menu entry) and silently ignores everyone below.
if not SERVER then return end

util.AddNetworkString("hg_posturemaker_open")
util.AddNetworkString("hg_posturemaker_export")

-- The folder ships with the addon (posturemaker/README.md), so the write paths
-- can put the logs right next to the code.
local ADDON_DIR = "addons/meleecity fractured/posturemaker"

local function writeToAddon(name, text)
	for _, path in ipairs({ "MOD_WRITE", "GAME_WRITE" }) do
		local handle = file.Open(ADDON_DIR .. "/" .. name, "w", path)
		if handle then
			handle:Write(text)
			handle:Close()
			return ADDON_DIR .. "/" .. name
		end
	end
end

local function saveExport(name, text)
	local saved = writeToAddon(name, text)
	if saved then return saved end

	-- Guaranteed writable location if the addon folder is read-only.
	if file.Write("posturemaker/" .. name, text) then
		return "data/posturemaker/" .. name
	end
end

concommand.Add("hg_posturemaker", function(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	if not ply:IsSuperAdmin() then return end

	net.Start("hg_posturemaker_open")
	net.Send(ply)
end)

net.Receive("hg_posturemaker_export", function(_, ply)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	if not ply:IsSuperAdmin() then return end

	local body = net.ReadString()
	if not isstring(body) or #body < 1 or #body > 60000 then return end

	print("[PostureMaker] export request from " .. ply:Nick() .. " (" .. #body .. " bytes)")

	local stamp = os.date("%Y%m%d_%H%M%S")
	local name = string.format("posture_%s_%s.txt", stamp, ply:SteamID64())
	local text = table.concat({
		"-- Posture maker export (reference data)",
		"-- Author: " .. ply:Nick() .. " (" .. ply:SteamID64() .. ")",
		"-- Date: " .. os.date("%Y-%m-%d %H:%M:%S"),
		"-- Map: " .. game.GetMap(),
		"",
		body,
	}, "\n")

	local saved = saveExport(name, text)
	if not saved then
		print("[PostureMaker] export failed for " .. ply:Nick() .. " (no writable path).")
		ply:ChatPrint("[PostureMaker] export failed; check the server console.")
		return
	end

	print("[PostureMaker] " .. ply:Nick() .. " exported " .. saved)
	ply:ChatPrint("[PostureMaker] exported to " .. saved)
end)
