if SERVER then return end

XP = XP or {}
XP.Unlocks = XP.Unlocks or {}
XP.UnlocksReady = false

local NET_UNLOCK_SYNC = "HG_XPUnlockSync"
local NET_PURCHASE = "HG_XPPurchase"
local NET_PURCHASE_RESULT = "HG_XPPurchaseResult"

function XP.IsUnlocked(id)
	local entry = XP.GetUnlockEntry(id)
	if entry and entry.free then return true end
	return XP.Unlocks[id] == true
end

function XP.GetUnlockPrice(id)
	local entry = XP.GetUnlockEntry(id)
	return entry and math.floor(tonumber(entry.price) or 0) or 0
end

function XP.RequestPurchase(id, early)
	if not isstring(id) or id == "" then return end

	net.Start(NET_PURCHASE)
		net.WriteString(id)
		net.WriteBool(early == true)
	net.SendToServer()
end

net.Receive(NET_UNLOCK_SYNC, function()
	local owned = net.ReadTable()
	XP.Unlocks = {}

	if istable(owned) then
		for id, value in pairs(owned) do
			if value then XP.Unlocks[id] = true end
		end
	end

	XP.UnlocksReady = true
	hook.Run("HG_XPUnlocksUpdated")
end)

net.Receive(NET_PURCHASE_RESULT, function()
	local ok = net.ReadBool()
	local id = net.ReadString()
	local message = net.ReadString()
	net.ReadUInt(32)

	if ok then
		XP.Unlocks[id] = true
		XP.UnlocksReady = true
	end

	if message ~= "" then
		chat.AddText(ok and Color(100, 255, 100) or Color(255, 120, 120), "[XP] ", color_white, message)
	end

	hook.Run("HG_XPUnlocksUpdated", id, ok)
end)
