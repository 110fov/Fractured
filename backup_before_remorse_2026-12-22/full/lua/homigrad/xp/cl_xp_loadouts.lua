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

	if XP.PurchaseFX then XP.PurchaseFX(ok, id) end

	hook.Run("HG_XPUnlocksUpdated", id, ok)
end)

-- ----------------------------------------------------------------------------
-- fractured: purchase feedback. A sound, and a short flash with the item's
-- name drawn over everything (DrawOverlay, so it shows above the menus).
-- ----------------------------------------------------------------------------
surface.CreateFont("FracBuy_Big", {font = "Georgia", size = math.max(20, math.floor(ScrH() * 0.045)), weight = 600, antialias = true, extended = true})
surface.CreateFont("FracBuy_Small", {font = "Georgia", size = math.max(12, math.floor(ScrH() * 0.018)), weight = 600, antialias = true, extended = true})

local buyFX -- {start, name}
local BUY_TIME = 1.6

local function ItemName(id)
	local entry = XP.GetUnlockEntry and XP.GetUnlockEntry(id)
	if entry and isstring(entry.name) and entry.name ~= "" then return entry.name end
	local swep = weapons.GetStored(id)
	if swep and isstring(swep.PrintName) and swep.PrintName ~= "" then return language.GetPhrase(swep.PrintName) end
	return id
end

function XP.PurchaseFX(ok, id)
	if not ok then
		surface.PlaySound("buttons/button10.wav")
		return
	end
	-- one quiet confirmation (the loadout menu already clicks when the hold
	-- finishes); EmitSound so the volume can be turned down
	local ply = LocalPlayer()
	if IsValid(ply) then
		ply:EmitSound("garrysmod/save_load1.wav", 0, 110, 0.3, CHAN_STATIC)
	end
	buyFX = { start = RealTime(), name = ItemName(id) }
end

hook.Add("DrawOverlay", "FracPurchaseFX", function()
	if not buyFX then return end
	local t = (RealTime() - buyFX.start) / BUY_TIME
	if t >= 1 then buyFX = nil return end

	local W, H = ScrW(), ScrH()
	local inA = math.Clamp(t / 0.12, 0, 1)
	local outA = 1 - math.Clamp((t - 0.6) / 0.4, 0, 1)
	local a = inA * outA

	-- brief, faint white flash (matches the black and white menus)
	local flash = (1 - math.Clamp(t / 0.3, 0, 1)) * 22
	if flash > 0 then
		surface.SetDrawColor(255, 255, 255, flash)
		surface.DrawRect(0, 0, W, H)
	end

	-- name, rising slightly, with a thin line under it
	local y = H * 0.4 - t * H * 0.02
	draw.SimpleText("UNLOCKED", "FracBuy_Small", W / 2 + 1, y + 1, Color(0, 0, 0, 200 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
	draw.SimpleText("UNLOCKED", "FracBuy_Small", W / 2, y, Color(170, 170, 170, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
	draw.SimpleText(buyFX.name, "FracBuy_Big", W / 2 + 2, y + 2, Color(0, 0, 0, 200 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	draw.SimpleText(buyFX.name, "FracBuy_Big", W / 2, y, Color(245, 245, 245, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	local lw = W * 0.18 * math.Clamp(t / 0.3, 0, 1)
	surface.SetDrawColor(235, 235, 235, 200 * a)
	surface.DrawRect(W / 2 - lw / 2, y + H * 0.055, lw, 1)
end)
