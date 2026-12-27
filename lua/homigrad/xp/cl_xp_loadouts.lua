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
-- fractured: what you just bought, slapped down over the menu as a scrap of
-- paper: the thing itself on the left, its name typed out, and a red stamp.
-- Drawn in DrawOverlay so it lies on top of whatever menu is open.
--   Test: unlock_test   or   unlock_test <item id>
-- ----------------------------------------------------------------------------
local K = hg.Kit
K.Fonts("FracUnlock", function(mk)
	mk("FracBuy_Stamp", 34, 400, K.HEAD)
	mk("FracBuy_Italic", 21, 400, nil, true)
end)

local LIFE = 2.9
local SND_UNLOCK = "homigrad/vgui/panorama/case_unlock_immediate_01.wav"
local SND_STAMP = "physics/cardboard/cardboard_box_impact_hard1.wav"
local shown -- { at, name, model, person, seed }
local waiting = {}

-- the name a player knows it by: the loadout's own, then the weapon's, then the
-- id with its underscores taken out
local function ItemName(id)
	local item = hg.LoadoutItem and hg.LoadoutItem(id)
	if item and isstring(item.name) and item.name ~= "" then return item.name end
	local entry = XP.GetUnlockEntry and XP.GetUnlockEntry(id)
	if entry and isstring(entry.name) and entry.name ~= "" then return entry.name end
	local swep = weapons.GetStored(id)
	if swep and isstring(swep.PrintName) and swep.PrintName ~= "" then return language.GetPhrase(swep.PrintName) end
	local plain = string.gsub(string.gsub(string.gsub(id, "^weapon_", ""), "^hero_", ""), "^traitor_", "")
	return string.NiceName(plain)
end

local function ItemModel(id)
	local item, group
	if hg.LoadoutItem then item, group = hg.LoadoutItem(id) end
	if group == "skillsets" then return nil, true end
	local mdl = K.WeaponModel(id)
	if (not isstring(mdl) or mdl == "") and hg.WeaponPreviewModel then mdl = hg.WeaponPreviewModel(id) end -- armour
	if (not isstring(mdl) or mdl == "") and item then mdl = item.model end
	return isstring(mdl) and mdl ~= "" and mdl or nil
end

local function Show(id)
	local model, person = ItemModel(id)
	shown = { at = RealTime(), name = ItemName(id), model = model, person = person, seed = math.random(1, 9), tilt = math.Rand(-1.6, 1.6) }
	shown.dec = K.Dec(shown.name, 0.16, 0.45)
	local ply = LocalPlayer()
	if IsValid(ply) then ply:EmitSound(SND_UNLOCK, 0, 100, 0.7, CHAN_STATIC) else surface.PlaySound(SND_UNLOCK) end
end

function XP.PurchaseFX(ok, id)
	if not ok then
		surface.PlaySound("buttons/button10.wav")
		return
	end
	-- several in a row: one after the other, and the queue never gets long
	if shown and RealTime() - shown.at < 0.9 then
		if #waiting < 4 then waiting[#waiting + 1] = id end
		return
	end
	Show(id)
end

concommand.Add("unlock_test", function(_, _, args) XP.PurchaseFX(true, args[1] or "weapon_beartrap") end)

hook.Add("DrawOverlay", "FracPurchaseFX", function()
	local s = shown
	if not s then return end
	local t = RealTime() - s.at
	if waiting[1] and t > 0.9 then Show(table.remove(waiting, 1)) return end
	if t >= LIFE then shown = nil return end

	local U = K.U
	local w, h = ScrW(), ScrH()
	local come = K.Out(t / 0.22)
	local go = K.InOut((t - (LIFE - 0.4)) / 0.4)
	local a = math.min(come, 1 - go)

	local font = K.TextW(s.name, "FracK_Head") < U(560) and "FracK_Head" or "FracK_Sub"
	local pic = (s.model or s.person) and U(210) or U(36)
	local pw = math.max(U(520), pic + K.TextW(s.name, font) + U(70))
	local ph = U(164)
	local x, y = w / 2 - pw / 2, h * 0.115 - (1 - come) * U(40) - go * U(60)

	-- the room behind it dims for a moment
	K.Glow(w / 2, y + ph / 2, pw * 0.85, ph * 1.7, 0, 0, 0, 190 * a)
	K.Tilt(nil, w / 2, y + ph / 2, s.tilt + (1 - come) * 5, 1 + (1 - come) * 0.22)
	K.Paper(x, y, pw, ph, 221, 216, 203, 255 * a, s.seed, 1.6)
	local tx = x + pic
	draw.SimpleText("Yours now", "FracBuy_Italic", tx, y + U(30), Color(92, 84, 76, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(K.DecText(s.dec), font, tx, y + U(84), Color(26, 23, 21, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	-- the stamp comes down once the name is readable
	local st = (t - 0.62) / 0.13
	if st > 0 then
		if not s.stamped then
			s.stamped = true
			local ply = LocalPlayer()
			if IsValid(ply) then ply:EmitSound(SND_STAMP, 0, 120, 0.45, CHAN_STATIC) end
		end
		local down = K.Out(st)
		local sw = K.TextW("Unlocked", "FracBuy_Stamp")
		local big = 1 + (1 - down) * 0.7
		local sx, sy = x + pw - sw / 2 - U(40), y + ph - U(26)
		K.Stroke(sx - sw / 2 - U(26), sy - U(23) * big, sw * 1.2 + U(56), U(46) * big, 1, 158, 26, 22, 245 * a * down)
		draw.SimpleText("Unlocked", "FracBuy_Stamp", sx, sy, Color(240, 234, 224, 255 * a * down), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	K.TiltEnd()

	-- the thing itself lies on the paper (3D is not turned by the tilt)
	if a > 0.3 then
		local ix, iy, iw, ih = x + U(14), y + U(16), pic - U(30), ph - U(32)
		if s.person then
			K.Person(ix, iy, iw, ih, { light = 1.1 * a, yaw = 24, span = 34, z = 58, look = true })
		elseif s.model then
			K.Model(s.model, ix, iy, iw, ih, { tilt = -7 + t * 2, light = 1.15, alpha = a })
		end
	end
	K.Glitch(x - U(30), y, pw + U(60), ph, 1 - math.Clamp(t / 0.3, 0, 1))
end)