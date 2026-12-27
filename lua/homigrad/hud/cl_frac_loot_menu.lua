-- Fractured loot screen. Your things on the left, the body / box on the right,
-- close together either side of the middle, with a close button between them.
--
--   * Things you haven't found yet sit in the right grid as "?" boxes, sized
--     like what's inside (a rifle is a long box, a pill bottle a small one).
--     Hold the mouse on one to dig it out; when it's found it shows itself.
--   * Drag a found thing across to take it, or drag one of yours across to
--     put it in. Right click moves it straight over.
--   * Your arms really do it: with your hands out you really grab the body
--     (by the torso) or the prop, with the normal hands grab, for as long as
--     the screen is open (sv_inventory.lua LootGrab). One hand holds it, the
--     other reaches in and carries things to your pocket on a smooth arc.
--     Others see your hand go in and out, and the body jolts as things leave.
--
-- Server side: sv_inventory.lua (ply_take_item, frac_loot_put,
-- frac_loot_close, hg.LootShake). The old list: hg_loot_classic 1.

local cvClassic = CreateClientConVar("hg_loot_classic", "0", true, false, "Use the old loot list instead of the loot screen", 0, 1)

local function U(n) return math.floor(n * ScrH() / 1080) end

local function Fonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight)
		surface.CreateFont(name, { font = face, size = math.max(10, U(size)), weight = weight or 400, antialias = true, extended = true })
	end
	mk("FracLoot_Sub", 17, 400)
	mk("FracLoot_Item", 14, 400)
	mk("FracLoot_Count", 14, 500)
	mk("FracLoot_Q", 34, 500)
	mk("FracLoot_Hint", 17, 400)
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracLoot_Fonts", Fonts)


local function T(s) return hg.LangTranslate and hg.LangTranslate(s) or s end

local SND_IN = "arc9_eft_shared/generic_mag_pouch_in%d.ogg"
local SND_OUT = "arc9_eft_shared/generic_mag_pouch_out%d.ogg"
local function Snd(fmt, vol, pitch)
	local lply = LocalPlayer()
	if IsValid(lply) then lply:EmitSound(string.format(fmt, math.random(7)), 60, pitch or math.random(94, 106), vol or 0.6, CHAN_AUTO) end
end

---------------------------------------------------------------------------
-- items
---------------------------------------------------------------------------
local TABS = { "Weapons", "Ammo", "Attachments", "Armor", "Equipment" }
local CAN_PUT = { Weapons = true, Ammo = true, Attachments = true }
local NO_SHOW = { weapon_hands_sh = true, weapon_zombclaws = true }

local matCache = {}
local function Mat(path)
	if type(path) == "IMaterial" then return not path:IsError() and path or nil end
	if not isstring(path) or path == "" then return end
	local m = matCache[path]
	if m == nil then
		m = Material(path)
		if m:IsError() then m = false end
		matCache[path] = m
	end
	return m or nil
end

local function ItemName(tab, key, thing)
	if tab == "Ammo" then return language.GetPhrase(game.GetAmmoName(tonumber(key) or -1) or tostring(key)) end
	if tab == "Armor" or tab == "Attachments" then return language.GetPhrase(tostring(thing)) end
	if tab == "Equipment" then
		local e = Entity(tonumber(thing) or -1)
		return IsValid(e) and language.GetPhrase(e.PrintName or "") or ""
	end
	if hg.DiscoveryDisplayName and weapons.GetStored(key) then return hg.DiscoveryDisplayName(key) end
	local stored = weapons.Get(key) or scripted_ents.Get(key)
	return language.GetPhrase(stored and stored.PrintName or key)
end

-- icon, isTextureId, square
local function ItemIcon(tab, key, thing)
	if tab == "Weapons" then
		local s = weapons.Get(key)
		if s then
			local icon = s.WepSelectIcon2 or s.WepSelectIcon
			if isnumber(icon) then return icon, true, false end
			if isstring(icon) then return Mat(icon), false, s.WepSelectIcon2box end
			if type(icon) == "IMaterial" then return icon, false, s.WepSelectIcon2box end
		end
		local e = scripted_ents.Get(key)
		if e and isstring(e.IconOverride) then return Mat(e.IconOverride), false, true end
		return
	end
	if tab == "Equipment" then
		local e = Entity(tonumber(thing) or -1)
		return IsValid(e) and Mat(e.IconOverride), false, true
	end
	if tab == "Attachments" then return Mat(hg.attachmentsIcons and hg.attachmentsIcons[thing]), false, true end
	if tab == "Armor" then return Mat(hg.armorIcons and hg.armorIcons[thing]), false, true end
	if tab == "Ammo" then return Mat("vgui/hud/bullets/low_caliber.png"), false, true end
end

-- grid cells (w, h) - the "?" box already tells you roughly what's in it
local sizeCache = {}
local function ItemSize(tab, key)
	if tab == "Armor" or tab == "Equipment" then return 2, 2 end
	if tab ~= "Weapons" then return 1, 1 end
	if sizeCache[key] then return sizeCache[key][1], sizeCache[key][2] end
	local w, h = 1, 1
	local s = weapons.Get(key)
	if key == "hg_sling" then
		w, h = 2, 1
	elseif s then
		local cat = string.lower(isstring(s.Category) and s.Category or "")
		local inv = s.weaponInvCategory
		if string.find(cat, "sniper") or string.find(cat, "machinegun") or string.find(cat, "launcher") or string.find(cat, "rpg") then
			w, h = 5, 2
		elseif inv == 1 or string.find(cat, "rifle") or string.find(cat, "shotgun") then
			w, h = 4, 2
		elseif string.find(cat, "smg") or string.find(cat, "submachine") or string.find(cat, "machine%-pistol") then
			w, h = 3, 2
		elseif inv == 2 or string.find(cat, "pistol") then
			w, h = 2, 1
		elseif string.find(cat, "melee") then
			w, h = (tonumber(s.weight) or 0) >= 1 and 3 or 2, 1
		end
	end
	sizeCache[key] = { w, h }
	return w, h
end

-- what "found" remembers an item by. Attachments are stored by list index,
-- which changes when they move, so those go by their name.
local function FoundKey(tab, key, thing)
	if tab == "Attachments" then return "att:" .. tostring(thing) end
	return key
end

-- right-click "quick take" is the assassin's trick (traitor skillset; the
-- gamemode spells the subrole "traitor_assasin"). Everyone else drags.
local function CanQuickTake()
	local lply = LocalPlayer()
	return IsValid(lply) and (lply.SubRole == "traitor_assasin" or lply.SubRole == "traitor_assassin")
end
hg.LootCanQuickTake = CanQuickTake

local function Cuffed(ent)
	return ent:IsPlayer() and (ent:GetNetVar("handcuffed", false) or false)
end

local function BodyOf(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then
		local rag = IsValid(ent.FakeRagdoll) and ent.FakeRagdoll or ent:GetNWEntity("FakeRagdoll")
		if IsValid(rag) then return rag end
	end
	return ent
end

-- what is in an inventory right now: { [id] = {tab, key, thing, count} }
local function Collect(ent, mine)
	local out = {}
	if not IsValid(ent) then return out end
	local inv = ent:GetNetVar("Inventory") or {}

	if istable(inv.Weapons) then
		local active = ent:IsPlayer() and ent:GetActiveWeapon()
		for class, thing in pairs(inv.Weapons) do
			if NO_SHOW[class] then continue end
			-- what someone holds in their hand can't be pulled out of a pocket
			if not mine and IsValid(active) and active:GetClass() == class then continue end
			out["Weapons|" .. class] = { "Weapons", class, thing }
		end
	end

	local ammo = mine and ent:GetAmmo() or inv.Ammo
	if istable(ammo) then
		for id, count in pairs(ammo) do
			count = tonumber(count) or 0
			if count > 0 then out["Ammo|" .. id] = { "Ammo", tostring(id), count, count } end
		end
	end

	if istable(inv.Attachments) then
		for i, att in pairs(inv.Attachments) do
			out["Attachments|" .. i] = { "Attachments", tostring(i), att }
		end
	end

	if not mine then
		local armor = ent:GetNetVar("Armor")
		if istable(armor) then
			for placement, name in pairs(armor) do
				local data = hg.armor and hg.armor[placement] and hg.armor[placement][name]
				if not (data and data.nodrop) then out["Armor|" .. placement] = { "Armor", tostring(placement), name } end
			end
		end
		local equip = ent.GetEquipments and ent:GetEquipments()
		if istable(equip) then
			for i, idx in pairs(equip) do
				out["Equipment|" .. i] = { "Equipment", tostring(i), idx }
			end
		end
	end
	return out
end

-- first-fit packing, biggest first; c / r are cell coordinates
-- What you go through lies about in it: every box somewhere, not in rows. A box stays where it is
-- while others come and go. (rows it needs, or nil: no room, then they are packed)
local function Scatter(list, cols, rows)
	table.sort(list, function(a, b)
		local aa, ba = a.w * a.h, b.w * b.h
		if (a.sc ~= nil) ~= (b.sc ~= nil) then return a.sc ~= nil end
		if aa ~= ba then return aa > ba end
		return a.order < b.order
	end)
	local area = 0
	for _, it in ipairs(list) do area = area + it.w * it.h end
	rows = math.max(rows, math.ceil(area * 2.1 / cols))
	for n, it in ipairs(list) do
		local w = math.min(it.w, cols)
		local function Free(c, r)
			for i = 1, n - 1 do
				local o = list[i]
				if c < o.sc + o.cw and c + w > o.sc and r < o.sr + o.h and r + it.h > o.sr then return false end
			end
			return true
		end
		it.cw = w
		if not (it.sc and it.sr + it.h <= rows and Free(it.sc, it.sr)) then
			it.sc = nil
			for try = 1, 140 do
				-- (quarters of a box: they do not line up)
				local c, r = math.random(0, (cols - w) * 4) / 4, math.random(0, math.max(rows - it.h, 0) * 4) / 4
				if Free(c, r) then it.sc, it.sr = c, r break end
			end
			if not it.sc then
				for _, o in ipairs(list) do o.sc = nil end
				return
			end
		end
		it.c, it.r = it.sc, it.sr
	end
	return rows
end

local function Pack(list, cols, loose)
	if loose then
		local rows = Scatter(list, cols, 5)
		if rows then return rows end
	end
	table.sort(list, function(a, b)
		local aa, ba = a.w * a.h, b.w * b.h
		if aa ~= ba then return aa > ba end
		return a.order < b.order
	end)
	local occ, rows = {}, 0
	for _, it in ipairs(list) do
		local w = math.min(it.w, cols)
		local placed = false
		for r = 0, 400 do
			for c = 0, cols - w do
				local free = true
				for y = r, r + it.h - 1 do
					for x = c, c + w - 1 do
						if occ[y * 64 + x] then free = false break end
					end
					if not free then break end
				end
				if free then
					for y = r, r + it.h - 1 do
						for x = c, c + w - 1 do occ[y * 64 + x] = true end
					end
					it.c, it.r, it.cw = c, r, w
					placed = true
					break
				end
			end
			if placed then break end
		end
		rows = math.max(rows, it.r + it.h)
	end
	return rows
end

---------------------------------------------------------------------------
-- the screen
---------------------------------------------------------------------------
local menu
-- somebody dug up a bomb in what you are going through
net.Receive("frac_loot_bomb", function()
	local ent, ends = net.ReadEntity(), net.ReadFloat()
	if IsValid(menu) and not menu.closing and menu.bombEnt == ent then menu:BombFound(ends - CurTime()) end
end)
hg.LootLocal = nil -- what the local player's arms should do (read by hg.LootHands)

local COLS = 7

local function Close()
	if IsValid(menu) then menu:StartClose() end
end
hg.CloseLootMenu = Close

function hg.OpenLootMenu(ent)
	if IsValid(menu) then menu:Remove() end
	if not IsValid(ent) then return end
	local lply = LocalPlayer()

	ent.foundloot = ent.foundloot or {}
	local isPlayer = ent:IsPlayer()
	local isBody = isPlayer or ent:IsRagdoll()

	local P = vgui.Create("EditablePanel")
	menu = P
	P:SetSize(ScrW(), ScrH())
	P:SetPos(0, 0)
	P:MakePopup()
	P:SetKeyboardInputEnabled(false)
	P.ent = ent
	P.openK, P.closing, P.born = 0, false, RealTime()
	P.order = 0
	P.queue = {}
	P.nextSend = 0
	P.flyers = {}
	P.dying = {} -- items that left without us moving them: they fade out

	local function OutCubic(t) t = math.Clamp(t, 0, 1) return 1 - (1 - t) ^ 3 end
	local function OutBack(t) t = math.Clamp(t, 0, 1) local c = 1.70158 return 1 + (c + 1) * (t - 1) ^ 3 + c * (t - 1) ^ 2 end
	local function OutBounce(t)
		t = math.Clamp(t, 0, 1)
		if t < 1 / 2.75 then return 7.5625 * t * t end
		if t < 2 / 2.75 then t = t - 1.5 / 2.75 return 7.5625 * t * t + 0.75 end
		if t < 2.5 / 2.75 then t = t - 2.25 / 2.75 return 7.5625 * t * t + 0.9375 end
		t = t - 2.625 / 2.75 return 7.5625 * t * t + 0.984375
	end

	local name
	if isBody then
		name = ent.GetPlayerName and ent:GetPlayerName() or nil
		if not isstring(name) or name == "" then name = T("Someone") end
	end
	local sides = {
		mine = {
			key = "mine", items = {}, rows = 0, scroll = 0, scrollT = 0,
			title = hg.FracScramble((T("Your pockets"))),
			sub = "",
		},
		loot = {
			key = "loot", items = {}, rows = 0, scroll = 0, scrollT = 0,
			title = hg.FracScramble((isBody and name or T("Container"))),
			sub = "",
		},
	}
	P.sides = sides
	hg.FracScrambleStart(sides.mine.title, 0.05, 0.4)
	hg.FracScrambleStart(sides.loot.title, 0.12, 0.45)

	local mineL = { ent = ent, k = 0.35, rummage = 0 }
	hg.LootLocal = mineL
	Snd(SND_OUT, 0.5)

	---------------------------------------------------------------- sync
	local function HoldTime(it)
		local t = 0.5 + it.w * it.h * 0.07
		if isPlayer and hg.TraitorLoot and hg.TraitorLoot[it.key] then t = t + hg.TraitorLoot[it.key] * 0.12 end
		return t
	end

	local function Sync(side, ent2, mine)
		local now = Collect(ent2, mine)
		local changed = false
		local byId = side.byId or {}
		side.byId = byId

		for id, it in pairs(byId) do
			if not now[id] then
				byId[id] = nil
				changed = true
				-- gone without us moving it (someone else took it): fade it out
				if not it.pending and it.dx then
					P.dying[#P.dying + 1] = { it = it, side = side.key, t = RealTime() }
				end
			end
		end
		for id, d in pairs(now) do
			local it = byId[id]
			if not it then
				P.order = P.order + 1
				local w, h = ItemSize(d[1], d[2])
				local fk = FoundKey(d[1], d[2], d[3])
				it = {
					id = id, tab = d[1], key = d[2], fk = fk, w = w, h = h, order = P.order,
					born = RealTime(), hold = 0, side = side.key,
					revealed = mine or (ent.foundloot[fk] == true),
				}
				-- something you just moved over is already known
				if P.moved and P.moved[d[1] .. "|" .. fk] then
					it.revealed = true
					it.landAt = RealTime() -- drops into place with a bounce
					P.moved[d[1] .. "|" .. fk] = nil
					if not mine then ent.foundloot[fk] = true end
				end
				byId[id] = it
				changed = true
			end
			it.thing, it.count = d[3], d[4]
			if it.tab == "Ammo" and mine then it.count = lply:GetAmmoCount(tonumber(it.key) or -1) end
		end

		if changed then
			local list = {}
			for _, it in pairs(byId) do
				if not it.pending then list[#list + 1] = it end
			end
			side.rows = Pack(list, COLS, side.key == "loot")
			side.list = list
		end
	end

	local function Repack(side)
		local list = {}
		for _, it in pairs(side.byId or {}) do
			if not it.pending then list[#list + 1] = it end
		end
		side.rows = Pack(list, COLS, side.key == "loot")
		side.list = list
	end
	P.Repack = Repack

	local function SyncAll()
		Sync(sides.mine, lply, true)
		Sync(sides.loot, ent, false)
		local found, total = 0, 0
		for _, it in pairs(sides.loot.byId) do
			total = total + 1
			if it.revealed then found = found + 1 end
		end
		local mineN = table.Count(sides.mine.byId)
		sides.mine.sub = (mineN .. " " .. T(mineN == 1 and "item" or "items"))
		sides.loot.sub = (found .. " / " .. total .. "  " .. T("found"))
		sides.loot.found, sides.loot.total = found, total

		-- first fill: items come in one after another, sweeping from the
		-- top-left corner of each grid
		if not P.staged then
			P.staged = true
			for _, side in pairs(sides) do
				local delay = side.key == "loot" and 0.07 or 0
				for _, it in ipairs(side.list or {}) do
					it.born = P.born + 0.2 + delay + ((it.r or 0) + (it.c or 0)) * 0.035
				end
			end
		end
	end
	SyncAll()

	---------------------------------------------------------------- layout
	local function Geometry()
		local sw, sh = ScrW(), ScrH()
		local cell, gap = U(58), U(4)
		local step = cell + gap
		local pad = U(18)
		local gridW = COLS * step - gap
		local headH, footH = U(84), U(38)
		local rows = math.max(sides.mine.rows, sides.loot.rows, 5)
		local maxGridH = math.floor(sh * 0.56 / step) * step - gap
		local gridH = math.min(rows * step - gap, maxGridH)
		local pw, ph = gridW + pad * 2, headH + gridH + footH
		local y = math.floor((sh - ph) / 2 + U(30))
		local e = math.ease and math.ease.OutCubic(P.openK) or P.openK
		local slide = (1 - e) * U(90)
		-- a knock when something leaves / arrives / is found
		local now = RealTime()
		local function Knock(side)
			if not side.kick or now - side.kick >= 0.3 then return 0 end
			local k = (now - side.kick) / 0.3
			return math.floor(math.sin(k * math.pi * 5) * U(3) * (1 - k))
		end
		-- the two panels sit close together either side of the middle, with
		-- room between them for the close button and things flying across
		local mid = math.floor(U(170) / 2)
		local cx = math.floor(sw / 2)
		local G = {
			cell = cell, gap = gap, step = step, pad = pad, headH = headH, footH = footH,
			gridW = gridW, gridH = gridH, pw = pw, ph = ph, y = y,
			mineX = math.max(U(20), cx - mid - pw) - math.floor(slide) + Knock(sides.mine),
			lootX = math.min(sw - U(20) - pw, cx + mid) + math.floor(slide) + Knock(sides.loot),
		}
		-- the close button: centred between the panels, level with their titles
		G.closeS = U(34)
		G.closeX = cx - math.floor(G.closeS / 2)
		G.closeY = y + U(14) - math.floor((1 - e) * U(30))
		return G
	end

	local function OverClose(G, mx, my)
		local o = U(6)
		return mx >= G.closeX - o and mx <= G.closeX + G.closeS + o and my >= G.closeY - o and my <= G.closeY + G.closeS + o
	end

	local function GridOrigin(G, side)
		local x = side.key == "mine" and G.mineX or G.lootX
		return x + G.pad, G.y + G.headH
	end

	local function ItemRect(G, side, it)
		local gx, gy = GridOrigin(G, side)
		return gx + math.floor(it.c * G.step), gy + math.floor(it.r * G.step) - side.scroll, (it.cw or it.w) * G.step - G.gap, it.h * G.step - G.gap
	end

	local function SideAt(G, mx, my)
		if my >= G.y and my <= G.y + G.ph then
			if mx >= G.mineX and mx <= G.mineX + G.pw then return sides.mine end
			if mx >= G.lootX and mx <= G.lootX + G.pw then return sides.loot end
		end
	end

	local function ItemAt(G, side, mx, my)
		if not side or not side.list then return end
		local gx, gy = GridOrigin(G, side)
		if my < gy or my > gy + G.gridH then return end
		for _, it in ipairs(side.list) do
			local x, y, w, h = ItemRect(G, side, it)
			if mx >= x and mx <= x + w and my >= y and my <= y + h then return it end
		end
	end

	---------------------------------------------------------------- moving things
	local function CanMove(it)
		if it.side == "mine" then return CAN_PUT[it.tab] end
		if it.tab == "Armor" then
			local worn = lply:GetNetVar("Armor", {})
			if worn[it.key] then return false, "You already wear something there" end
		end
		return true
	end

	local function Move(it, fx, fy)
		local ok, why = CanMove(it)
		if not ok then
			it.deny = RealTime()
			if why then P.toast, P.toastAt = T(why), RealTime() end
			surface.PlaySound("buttons/button10.wav")
			return
		end
		it.pending = RealTime()
		P.moved = P.moved or {}
		P.moved[it.tab .. "|" .. it.fk] = true
		P.queue[#P.queue + 1] = it
		Repack(sides[it.side])
		sides[it.side].kick = RealTime()
		-- a ghost flies across into the other side
		P.flyers[#P.flyers + 1] = { it = it, x = fx, y = fy, t = RealTime(), to = it.side == "mine" and "loot" or "mine" }
		if hg.LootLocal then hg.LootLocal.spot = hg.LootSpot and hg.LootSpot(it.tab, it.key) end
		if hg.LootLocal then hg.LootLocal.kick = RealTime() hg.LootLocal.kickDir = it.side == "loot" and 1 or -1 end
	end

	local function SendNext()
		if #P.queue == 0 or P.nextSend > CurTime() then return end
		local it = table.remove(P.queue, 1)
		P.nextSend = CurTime() + 0.24
		if it.side == "loot" then
			net.Start("ply_take_item")
				net.WriteString(it.tab)
				net.WriteString(it.key)
				net.WriteEntity(ent)
			net.SendToServer()
			Snd(SND_IN, 0.7)
		else
			net.Start("frac_loot_put")
				net.WriteString(it.tab)
				net.WriteString(it.key)
				net.WriteEntity(ent)
			net.SendToServer()
			Snd(SND_OUT, 0.7)
		end
		it.sentAt = RealTime()
	end

	---------------------------------------------------------------- input
	function P:OnMousePressed(code)
		local G = Geometry()
		local mx, my = gui.MousePos()
		if code == MOUSE_LEFT and OverClose(G, mx, my) then
			self.closeHitAt = RealTime()
			surface.PlaySound("shitty/tap-resonant.wav")
			self:StartClose()
			return
		end
		local side = SideAt(G, mx, my)
		local it = ItemAt(G, side, mx, my)
		if not it then return end

		if code == MOUSE_RIGHT then
			if it.side == "loot" and not CanQuickTake() then
				it.deny = RealTime()
				self.toast, self.toastAt = T("Only assassins can quick take"), RealTime()
				surface.PlaySound("buttons/button10.wav")
				return
			end
			if it.revealed then
				local x, y = ItemRect(G, side, it)
				Move(it, x, y)
			end
			return
		end
		if code ~= MOUSE_LEFT then return end

		if not it.revealed then
			self.holding = it
			return
		end
		local x, y = ItemRect(G, side, it)
		self.press = { it = it, mx = mx, my = my, ox = mx - x, oy = my - y }
	end

	function P:OnMouseReleased(code)
		if code ~= MOUSE_LEFT then return end
		self.holding = nil
		local drag = self.drag
		self.press, self.drag = nil, nil
		if not drag then return end
		local G = Geometry()
		local mx, my = gui.MousePos()
		local over = SideAt(G, mx, my)
		local it = drag.it
		if over and over.key ~= it.side and IsValid(ent) then
			Move(it, drag.x, drag.y)
		else
			-- slides back to its slot from where it was let go
			it.dx, it.dy = drag.x, drag.y
			it.dropBack = RealTime()
			Snd(SND_IN, 0.35, 120)
		end
	end

	function P:OnMouseWheeled(delta)
		local G = Geometry()
		local mx, my = gui.MousePos()
		local side = SideAt(G, mx, my)
		if not side then return end
		local maxScroll = math.max(0, side.rows * G.step - G.gap - G.gridH)
		side.scrollT = math.Clamp(side.scrollT - delta * G.step, 0, maxScroll)
		return true
	end

	---------------------------------------------------------------- close
	function P:StartClose()
		if self.closing then return end
		self.closing = true
		self:SetMouseInputEnabled(false)
		net.Start("frac_loot_close")
		net.SendToServer()
		if hg.LootLocal == mineL then hg.LootLocal = nil end
		Snd(SND_IN, 0.4, 90)
	end

	function P:OnRemove()
		if menu == self then menu = nil end
		if not self.closing then
			net.Start("frac_loot_close")
			net.SendToServer()
		end
		if hg.LootLocal == mineL then hg.LootLocal = nil end
	end

	---------------------------------------------------------------- think
	local nextSync = 0
	function P:Think()
		local now = RealTime()
		self.openK = math.Approach(self.openK, self.closing and 0 or 1, FrameTime() * (self.closing and 6 or 4.5))
		if self.closing then
			if self.openK <= 0 then self:Remove() end
			return
		end

		-- let go when it's out of reach, you're down, or it got up
		local bad = not IsValid(ent) or not lply:Alive() or (lply.organism and lply.organism.otrub)
			or (ent:GetPos() - lply:GetPos()):LengthSqr() > 125 * 125
			or (isPlayer and BodyOf(ent) == ent and not Cuffed(ent))
		if bad or input.IsKeyDown(KEY_R) or gui.IsGameUIVisible() then self:StartClose() return end

		if CurTime() >= nextSync then
			nextSync = CurTime() + 0.12
			SyncAll()
			-- a move the server refused comes back
			for _, side in pairs(sides) do
				for _, it in pairs(side.byId) do
					if it.pending and now - it.pending > 1.4 and (not it.sentAt or now - it.sentAt > 1.0) then
						it.pending = nil
						it.deny = now
						for i = #P.queue, 1, -1 do if P.queue[i] == it then table.remove(P.queue, i) end end
						Repack(side)
					end
				end
			end
		end
		SendNext()

		local G = Geometry()
		local mx, my = gui.MousePos()
		local L = hg.LootLocal

		-- start dragging once the mouse has moved a little
		local press = self.press
		if press and not self.drag and input.IsMouseDown(MOUSE_LEFT) then
			if math.abs(mx - press.mx) + math.abs(my - press.my) > U(6) then
				self.drag = { it = press.it, ox = press.ox, oy = press.oy, x = mx - press.ox, y = my - press.oy, vx = 0, tilt = 0, born = now }
				Snd(SND_OUT, 0.45, 112)
			end
		end
		local drag = self.drag
		if drag then
			local tx, ty = mx - drag.ox, my - drag.oy
			local k = math.min(FrameTime() * 22, 1)
			local nx, ny = Lerp(k, drag.x, tx), Lerp(k, drag.y, ty)
			drag.vx = Lerp(math.min(FrameTime() * 10, 1), drag.vx, (nx - drag.x) / math.max(FrameTime(), 0.001))
			drag.x, drag.y = nx, ny
			drag.tilt = Lerp(math.min(FrameTime() * 12, 1), drag.tilt, math.Clamp(drag.vx * 0.012, -9, 9))
			-- where it has been lately, for the light trail behind it
			drag.hist = drag.hist or {}
			table.insert(drag.hist, 1, { nx, ny, now })
			for i = #drag.hist, 1, -1 do
				if now - drag.hist[i][3] > 0.16 or i > 24 then table.remove(drag.hist, i) end
			end
		end

		-- digging for a "?"
		local holding = self.holding
		if holding and input.IsMouseDown(MOUSE_LEFT) and ItemAt(G, SideAt(G, mx, my), mx, my) == holding and not holding.revealed then
			holding.hold = holding.hold + FrameTime() / HoldTime(holding)
			if now >= (self.nextRummage or 0) then
				self.nextRummage = now + math.Rand(0.16, 0.26)
				Snd(math.random(2) == 1 and SND_IN or SND_OUT, 0.35, math.random(85, 115))
			end
			if holding.hold >= 1 then
				holding.revealed, holding.revealAt = true, now
				ent.foundloot[holding.fk] = true
				if holding.tab == "Weapons" and holding.key == "weapon_traitor_ied" then
					net.Start("frac_loot_found")
					net.WriteEntity(ent)
					net.SendToServer()
				end
				surface.PlaySound("shitty/tap-resonant.wav")
				self.holding = nil

				-- the box turns over (DrawItem), a burst of sparks, the name
				-- decodes and the panel gives a small knock
				local sparks = {}
				for i = 1, 16 do
					local ang = math.Rand(0, math.pi * 2)
					local spd = U(math.Rand(70, 170))
					sparks[i] = { math.cos(ang) * spd, math.sin(ang) * spd - U(40), math.max(1, U(math.Rand(1.5, 3.5))) }
				end
				holding.sparks = sparks
				if hg.FracScramble then
					holding.nameSc = hg.FracScramble(T(ItemName(holding.tab, holding.key, holding.thing)))
					hg.FracScrambleStart(holding.nameSc, 0.15, 0.45)
				end
				sides.loot.kick = now
			end
		end
		for _, it in pairs(sides.loot.byId) do
			if it ~= self.holding and not it.revealed and it.hold > 0 then
				it.hold = math.max(0, it.hold - FrameTime() * 1.5)
			end
		end

		-- smooth scrolling
		for _, side in pairs(sides) do
			local maxScroll = math.max(0, side.rows * G.step - G.gap - G.gridH)
			side.scrollT = math.Clamp(side.scrollT, 0, maxScroll)
			side.scroll = Lerp(math.min(FrameTime() * 14, 1), side.scroll, side.scrollT)
		end

		-- the hands: 0 = in the body / box, 1 = at your own pocket. They only
		-- move while something is being searched, carried across or put away.
		if L then
			if drag or self.holding then L.busyUntil = now + 0.35 end
			if L.kick and now - L.kick < 0.75 then L.busyUntil = math.max(L.busyUntil or 0, L.kick + 0.75) end
			-- the others only need to know about the searching: takes and puts
			-- already reach them through the server
			local digging = self.holding ~= nil or drag ~= nil
			-- which pocket it is in (sh_loot_pull.lua)
			local what = self.holding or drag and drag.it
			if what and hg.LootSpot then L.spot = hg.LootSpot(what.tab, what.key) end
			if (digging ~= (L.told or false) or digging and L.spot ~= L.toldSpot) and now >= (L.tellAt or 0) then
				L.told, L.tellAt, L.toldSpot = digging, now + 0.2, L.spot
				net.Start("frac_loot_dig")
				net.WriteBool(digging)
				net.WriteUInt(L.spot or 0, 4)
				net.SendToServer()
			end
			local want = 0.35
			local rummage = 0
			if drag then
				local mineR, lootL = G.mineX + G.pw, G.lootX
				want = 1 - math.Clamp((drag.x + drag.ox - mineR) / math.max(lootL - mineR, 1), 0, 1)
			elseif self.holding then
				want, rummage = 0, 1
			end
			if L.kick and now - L.kick < 0.5 then
				local f = (now - L.kick) / 0.5
				want = L.kickDir == 1 and f or (1 - f)
			end
			L.k = Lerp(math.min(FrameTime() * 9, 1), L.k or want, want)
			L.rummage = Lerp(math.min(FrameTime() * 8, 1), L.rummage or 0, rummage)
		end
	end

	---------------------------------------------------------------- paint
	local vigL, vigR = hg.GradMat("vgui/gradient-l"), hg.GradMat("vgui/gradient-r")

	local function Perimeter(x, y, w, h, f, t)
		-- a line running clockwise around the box, f = 0..1
		local total = 2 * (w + h)
		local len = total * f
		local segs = { { x, y, w, 0 }, { x + w, y, 0, h }, { x + w, y + h, -w, 0 }, { x, y + h, 0, -h } }
		for _, s in ipairs(segs) do
			if len <= 0 then break end
			local sl = math.abs(s[3]) + math.abs(s[4])
			local d = math.min(len, sl) / sl
			local ex, ey = s[3] * d, s[4] * d
			local rx, ry = math.min(s[1], s[1] + ex), math.min(s[2], s[2] + ey)
			surface.DrawRect(rx - (ey ~= 0 and 1 or 0), ry - (ex ~= 0 and 1 or 0), math.max(math.abs(ex), t), math.max(math.abs(ey), t))
			len = len - sl
		end
	end

	local function DrawIcon(it, x, y, w, h, a)
		local icon, isTex, square = ItemIcon(it.tab, it.key, it.thing)
		if not icon then return false end
		local aw, ah = w - U(10), h - U(20)
		if aw < 4 or ah < 4 then return false end
		local iw, ih
		if square or it.tab ~= "Weapons" then
			iw = math.min(aw, ah) ih = iw
		else
			iw = math.min(aw, ah * 2) ih = iw / 2
		end
		local ix, iy = x + (w - iw) / 2, y + U(4) + (ah - ih) / 2
		if isTex then surface.SetTexture(icon) else surface.SetMaterial(icon) end
		surface.SetDrawColor(255, 255, 255, a)
		surface.DrawTexturedRect(ix, iy, iw, ih)
		return true
	end

	local function NameFit(text, w)
		surface.SetFont("FracLoot_Item")
		if surface.GetTextSize(text) <= w then return text end
		local n = utf8.len(text) or #text
		while n > 1 do
			n = n - 1
			local s = utf8.sub(text, 1, n) .. "..."
			if surface.GetTextSize(s) <= w then return s end
		end
		return "..."
	end

	-- the lamp finds what you point at
	local function Brackets(x, y, w, h, o, l, alpha)
		hg.Kit.Glow(x + w / 2, y + h / 2, w * 0.75 + o, h * 0.75 + o, 255, 242, 216, alpha * 0.34)
	end
	local function Hash(n) return (math.sin(n) * 43758.5453) % 1 end

	local function DrawItem(it, x, y, w, h, a, hovered, ghost)
		local now = RealTime()

		-- hover eases in and out instead of snapping
		if not ghost then
			it.hv = Lerp(math.min(FrameTime() * 14, 1), it.hv or 0, hovered and 1 or 0)
		end
		local hv = ghost and 0.6 or (it.hv or 0)

		-- popping in
		local pop = math.Clamp((now - it.born) / 0.26, 0, 1)
		if not ghost and pop < 1 then
			if pop <= 0 then return end
			local s = 0.7 + 0.3 * OutBack(pop)
			x, y = x + w * (1 - s) / 2, y + h * (1 - s) / 2
			w, h = w * s, h * s
			a = a * pop
		end
		-- just moved here: drops in from above with a bounce
		local land = it.landAt and (now - it.landAt) or 99
		if not ghost and land < 0.45 then
			y = y - U(18) * (1 - OutBounce(land / 0.45))
		end
		-- refused: a short "no" shake
		if it.deny and now - it.deny < 0.35 then
			x = x + math.sin((now - it.deny) * 70) * U(4) * (1 - (now - it.deny) / 0.35)
		end
		-- digging shakes the box
		if not it.revealed and it.hold > 0 then
			x = x + math.sin(now * 55) * U(1.6) * it.hold
			y = y + math.cos(now * 47) * U(1.2) * it.hold
		end
		-- hover: it lifts off the grid and throws a shadow
		if not ghost and hv > 0.01 then
			surface.SetDrawColor(0, 0, 0, 110 * hv * a / 255)
			surface.DrawRect(x + U(2), y + U(3), w, h)
			y = y - U(3) * hv
		end

		-- found: the box turns over into the item
		local flip = it.revealAt and (now - it.revealAt) or 99
		local showQ = not it.revealed
		if flip < 0.32 then
			local f = flip / 0.32
			local sx = math.max(math.abs(math.cos(f * math.pi)), 0.04)
			x = x + w * (1 - sx) / 2
			w = w * sx
			if f < 0.5 then showQ = true end
		end

		surface.SetDrawColor(34 + 22 * hv, 32 + 21 * hv, 30 + 19 * hv, (ghost and 245 or 235) * a / 255)
		surface.DrawRect(x, y, w, h)

		if showQ then
			local hold = it.revealed and 1 or it.hold
			-- digging fills the box from the bottom up
			if hold > 0 then
				surface.SetDrawColor(255, 255, 255, (14 + 10 * hold) * a / 255)
				surface.DrawRect(x, y + h * (1 - hold), w, h * hold)
			end
			-- faint crate slats
			if w > U(8) then
				surface.SetDrawColor(255, 255, 255, (10 + 8 * hv) * a / 255)
				for i = 1, math.max(1, math.floor((w + h) / U(14))) do
					local o = i * U(14)
					if o < w then surface.DrawRect(x + o, y + 1, 1, h - 2) end
				end
				-- a glint runs across now and then
				local g = (now * 0.45 + it.order * 0.37) % 3
				if g < 1 then
					local bw = U(10)
					local bx = x - bw + (w + bw) * g
					local l, r = math.max(bx, x), math.min(bx + bw, x + w)
					if r > l then
						surface.SetDrawColor(255, 255, 255, 20 * a / 255)
						surface.DrawRect(l, y + 1, r - l, h - 2)
					end
				end
			end
			if w > U(14) then
				local q = 150 + 60 * math.abs(math.sin(now * 2 + it.order)) + 45 * hold
				local bob = (not it.revealed and it.hold <= 0) and math.sin(now * 2.4 + it.order) * U(2) * (0.4 + hv) or 0
				draw.SimpleText("?", "FracLoot_Q", x + w / 2, y + h / 2 + bob, Color(q, q, q, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				if hv > 0.05 and it.hold <= 0 and not it.revealed then
					draw.SimpleText(T("Hold"), "FracLoot_Item", x + w / 2, y + h - U(4), Color(150, 150, 150, a * hv), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
				end
			end
			if not it.revealed and it.hold > 0 then
				surface.SetDrawColor(240, 240, 240, 230 * a / 255)
				Perimeter(x, y, w, h, it.hold, 2)
				-- dust kicked up while digging
				local tick = math.floor(now * 12)
				local sz = math.max(1, U(2))
				for i = 1, 6 do
					local s = i * 7.31 + tick * 1.7 + it.order
					surface.SetDrawColor(225, 225, 225, 150 * it.hold * Hash(s * 3.1) * a / 255)
					surface.DrawRect(x + w * Hash(s), y + h * Hash(s * 1.9), sz, sz)
				end
			end
			if not ghost and hv > 0.02 then Brackets(x, y, w, h, U(3) + U(5) * (1 - hv), U(7), 190 * hv * a / 255) end
			return
		end

		local hasIcon = DrawIcon(it, x, y, w, h, a)
		local nm
		if it.nameSc and flip < 1 then
			-- the name decodes after it's found
			nm = NameFit(hg.FracScrambleText(it.nameSc) or "", w - U(8))
		else
			nm = it.nameCache
			if not nm or it.nameW ~= w then
				nm = NameFit(T(ItemName(it.tab, it.key, it.thing)), w - U(8))
				it.nameCache, it.nameW = nm, w
			end
		end
		draw.SimpleText(nm, "FracLoot_Item", x + U(4), y + h - U(3), Color(205 + 40 * hv, 205 + 40 * hv, 205 + 40 * hv, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
		if not hasIcon and w > U(14) then
			draw.SimpleText(utf8.sub(nm, 1, 1), "FracLoot_Q", x + w / 2, y + (h - U(14)) / 2, Color(90, 90, 90, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		if it.tab == "Ammo" and it.count then
			-- the count ticks up / down instead of jumping
			it.shownCount = it.shownCount and Lerp(math.min(FrameTime() * 10, 1), it.shownCount, it.count) or it.count
			local c = math.Round(it.shownCount)
			if c ~= it.count and math.abs(it.shownCount - it.count) < 0.5 then c = it.count end
			draw.SimpleText("x" .. c, "FracLoot_Count", x + w - U(4), y + U(3), Color(230, 230, 230, a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		end

		if not ghost and hv > 0.02 then Brackets(x, y, w, h, U(3) + U(5) * (1 - hv), U(7), 200 * hv * a / 255) end

		-- just found: a flash that settles once it has turned over
		if flip >= 0.16 and flip < 0.6 then
			local f = 1 - (flip - 0.16) / 0.44
			surface.SetDrawColor(255, 255, 255, 130 * f * f * a / 255)
			surface.DrawRect(x, y, w, h)
		end
		-- sparks thrown out of it
		if it.sparks then
			if flip < 0.75 then
				local cx, cy = x + w / 2, y + h / 2
				local fade = 1 - flip / 0.75
				for _, s in ipairs(it.sparks) do
					local px = cx + s[1] * flip
					local py = cy + s[2] * flip + U(320) * flip * flip
					surface.SetDrawColor(255, 255, 255, 230 * fade * a / 255)
					surface.DrawRect(px, py, s[3], s[3])
				end
			else
				it.sparks = nil
			end
		end
		-- landed: a ring spreads out from it
		if not ghost and land < 0.5 then
			local k = land / 0.5
			local o = math.floor(U(16) * OutCubic(k))
			surface.SetDrawColor(255, 255, 255, 170 * (1 - k) * a / 255)
			hg.Kit.Glow(x + w / 2, y + h / 2, w * 0.7 + o, h * 0.7 + o, 255, 242, 216, 120 * (1 - k) * a / 255)
		end
	end

	local function DrawPanel(G, side, a)
		local x = side.key == "mine" and G.mineX or G.lootX
		local y, w, h = G.y, G.pw, G.ph
		local now = RealTime()
		local since = now - P.born - (side.key == "loot" and 0.07 or 0)

		-- the panel unfolds downwards out of its header on open
		local unf = OutCubic(since / 0.38)
		local vh = math.max(U(6), math.floor(h * unf))
		local headA = a * math.Clamp((since - 0.08) / 0.25, 0, 1)

		hg.Kit.Plate(x - U(10), y - U(10), w + U(20), vh + U(20), a, side.key == "mine" and 3 or 8)
		-- header
		local title = hg.FracScrambleText(side.title)
		draw.SimpleText(title, "FracK_Sub", x + G.pad, y + U(12), Color(240, 240, 240, headA), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(side.sub, "FracLoot_Sub", x + G.pad, y + U(52), Color(125, 125, 125, headA), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		local lineW = (w - G.pad * 2) * OutCubic((since - 0.12) / 0.45)
		local lineY = y + G.headH - U(10)
		if side.key == "loot" then
			-- how much of it you've found: a bar that fills as you search
			local frac = (side.total or 0) > 0 and side.found / side.total or 0
			side.foundK = Lerp(math.min(FrameTime() * 6, 1), side.foundK or 0, frac)
			surface.SetDrawColor(255, 255, 255, 22 * a / 255)
			surface.DrawRect(x + G.pad, lineY, lineW, 1)
			surface.SetDrawColor(235, 235, 235, 170 * a / 255)
			surface.DrawRect(x + G.pad, lineY - 1, lineW * side.foundK, 2)
			-- everything found: a light runs along it once
			if frac >= 1 and (side.total or 0) > 0 then
				side.allAt = side.allAt or now
				local k = (now - side.allAt) / 0.6
				if k < 1 then
					surface.SetDrawColor(255, 255, 255, 255 * (1 - k) * a / 255)
					surface.DrawRect(x + G.pad + lineW * k - U(20), lineY - 1, U(20), 2)
				end
			else
				side.allAt = nil
			end
		else
			surface.SetDrawColor(255, 255, 255, 22 * a / 255)
			surface.DrawRect(x + G.pad, lineY, lineW, 1)
		end

		-- the grid (clipped to what has unfolded so far)
		local gx, gy = GridOrigin(G, side)
		local clipB = math.min(gy + G.gridH + 2, y + vh)
		if clipB <= gy - 2 then return end
		render.SetScissorRect(gx - 2, gy - 2, gx + G.gridW + 2, clipB, true)
		local firstRow = math.floor(side.scroll / G.step)
		local lastRow = firstRow + math.ceil(G.gridH / G.step)
		for r = firstRow, lastRow do
			for c = 0, COLS - 1 do
				-- the empty cells ripple in from the corner
				local ck = math.Clamp((since - 0.1 - (r + c) * 0.025) / 0.2, 0, 1)
				if ck > 0 then
					surface.SetDrawColor(255, 255, 255, 7 * ck * a / 255)
					local inset = math.floor(G.cell * 0.2 * (1 - ck))
					surface.DrawRect(gx + c * G.step + inset, gy + r * G.step - side.scroll + inset, G.cell - inset * 2, G.cell - inset * 2)
				end
			end
		end

		local mx, my = gui.MousePos()
		local hoverIt = not P.drag and ItemAt(G, side, mx, my) or nil
		for _, it in ipairs(side.list or {}) do
			if P.drag and P.drag.it == it then
				-- the empty space it was lifted out of
				local tx, ty, tw, th = ItemRect(G, side, it)
				local da = (40 + 30 * math.sin(now * 5)) * a / 255
				surface.SetDrawColor(255, 255, 255, da)
				local dash, gap = U(5), U(4)
				for i = 0, tw - 1, dash + gap do
					local l = math.min(dash, tw - i)
					surface.DrawRect(tx + i, ty, l, 1)
					surface.DrawRect(tx + i, ty + th - 1, l, 1)
				end
				for j = 0, th - 1, dash + gap do
					local l = math.min(dash, th - j)
					surface.DrawRect(tx, ty + j, 1, l)
					surface.DrawRect(tx + tw - 1, ty + j, 1, l)
				end
				continue
			end
			local tx, ty, tw, th = ItemRect(G, side, it)
			-- slide into place when things shuffle around
			if not it.dx then it.dx, it.dy = tx, ty end
			local k = math.min(FrameTime() * 16, 1)
			it.dx, it.dy = Lerp(k, it.dx, tx), Lerp(k, it.dy, ty)
			if it.dy + th >= gy - G.step and it.dy <= gy + G.gridH + G.step then
				DrawItem(it, it.dx, it.dy, tw, th, a, it == hoverIt)
			end
		end

		-- things that left (taken by someone else): shrink and fade away
		for i = #P.dying, 1, -1 do
			local d = P.dying[i]
			local k = (now - d.t) / 0.28
			if k >= 1 then
				table.remove(P.dying, i)
			elseif d.side == side.key then
				local it = d.it
				local tw, th = (it.cw or it.w) * G.step - G.gap, it.h * G.step - G.gap
				local s = 1 - 0.35 * OutCubic(k)
				DrawItem(it, it.dx + tw * (1 - s) / 2, it.dy + th * (1 - s) / 2, tw * s, th * s, a * (1 - k), false, true)
			end
		end
		render.SetScissorRect(0, 0, 0, 0, false)
		if unf < 0.99 then return end

		-- scroll bar
		local total = side.rows * G.step - G.gap
		if total > G.gridH then
			local bh = math.max(U(30), G.gridH * G.gridH / total)
			local by = gy + (G.gridH - bh) * (side.scroll / (total - G.gridH))
			surface.SetDrawColor(220, 220, 220, 90 * a / 255)
			surface.DrawRect(x + w - G.pad / 2 - 1, by, 2, bh)
		end

		-- drop target
		local drag = P.drag
		if drag and drag.it.side ~= side.key then
			local over = SideAt(G, mx, my) == side
			local ok = CanMove(drag.it)
			local pulse = 0.5 + 0.5 * math.sin(now * 6)
			if ok then
				surface.SetDrawColor(235, 235, 235, (over and (120 + 80 * pulse) or 45) * a / 255)
			else
				surface.SetDrawColor(220, 90, 80, (over and 180 or 60) * a / 255)
			end
			-- a brush stroke at the foot: let go here
			hg.Kit.Stroke(x + U(6), y + h - G.footH, w - U(12), G.footH, 1, ok and 236 or 176, ok and 230 or 44, ok and 218 or 36, (over and 90 + 50 * pulse or 34) * a / 255)
			if over and ok then
				-- a soft light sweeps across where it will land
				local bw = U(70)
				local bx = x - bw + (w + bw) * ((now * 0.9) % 1)
				local l, r = math.max(bx, x + 1), math.min(bx + bw, x + w - 1)
				if r > l then
					surface.SetDrawColor(255, 255, 255, 12 * a / 255)
					surface.DrawRect(l, y + 1, r - l, h - 2)
				end
				Brackets(x, y, w, h, U(4) + math.floor(U(3) * pulse), U(14), 200 * a / 255)
			end
			local label = not ok and "Can't put that here" or (side.key == "mine" and "Release to take" or "Release to put in")
			draw.SimpleText((T(label)), "FracK_Num", x + w / 2, y + h - G.footH / 2, Color(235, 235, 235, (over and 255 or 120) * a / 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			return
		end

		-- footer: what's under the mouse, or how it works
		local foot
		if hoverIt and hoverIt.revealed then
			foot = T(ItemName(hoverIt.tab, hoverIt.key, hoverIt.thing)) .. (hoverIt.count and ("  x" .. hoverIt.count) or "")
		elseif side.key == "loot" then
			local quick = CanQuickTake()
			if side.hintQuick ~= quick then side.hintCache, side.hintQuick = nil, quick end
			foot = side.hintCache or (T("Hold ? to search") .. "  ·  " .. T("Drag to take") .. (quick and ("  ·  " .. T("RMB quick take")) or ""))
			side.hintCache = foot
		else
			foot = side.hintCache or (T("Drag to put in") .. "  ·  " .. T("RMB quick put") .. "  ·  " .. T("R to close"))
			side.hintCache = foot
		end
		-- a new footer line slides in from the side
		if foot ~= side.footLast then side.footLast, side.footAt = foot, now end
		local fk = OutCubic((now - (side.footAt or 0)) / 0.22)
		draw.SimpleText(foot, "FracLoot_Hint", x + G.pad + math.floor(U(10) * (1 - fk)), y + h - G.footH / 2, Color(140, 140, 140, a * fk), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	-- it was a bomb (the server is counting: sv_inventory.lua). Everything else goes
	-- dark, it comes up off its place to the middle of the screen, and its light blinks
	-- faster and faster until the picture burns out
	local function DrawBomb(self, G, sw, sh, now)
		local K = hg.Kit
		local since = now - self.bombAt
		local k = math.Clamp(since / self.bombLen, 0, 1)
		local left = self.bombLen - since
		local up = OutCubic(since / 0.45)
		surface.SetDrawColor(6, 3, 3, 215 * up)
		surface.DrawRect(0, 0, sw, sh)

		-- the blink runs away with itself; the last half second it stays on
		self.bombPhase = (self.bombPhase or 0) + FrameTime() * (2.4 + 11 * k * k)
		local blink = left < 0.5 and 1 or math.max(0, 1 - (self.bombPhase % 1) * 2.2)
		local shake = U(7) * k * k
		local cx = sw / 2 + math.Rand(-shake, shake)
		local cy = sh * 0.46 + math.Rand(-shake, shake)

		local it = self.bombItem
		local size = U(230) * (1 + 0.16 * k)
		if it and it.dx then
			local fx, fy = it.dx + (it.w * G.step) / 2, it.dy + (it.h * G.step) / 2
			cx, cy = Lerp(up, fx, cx), Lerp(up, fy, cy)
			size = Lerp(up, G.step, size)
		end
		if K then
			K.Glow(cx, cy, size * 2.6, size * 2, 210, 28, 18, (40 + 120 * blink) * up)
			K.Glow(cx, cy, size * 1.1, size * 0.9, 150, 140, 130, 60 * up)
		end
		local drawn = K and K.Model and K.Model("models/props_junk/cardboard_jox004a.mdl", cx - size, cy - size * 0.75, size * 2, size * 1.5, { yaw = 28 + since * 6, tilt = -4 + math.sin(since * 9) * 2 * k, light = 0.55 + 0.45 * blink })
		if not drawn and it then DrawIcon(it, cx - size, cy - size / 2, size * 2, size, 255) end
		if K then
			K.Disc(cx, cy, U(7), 90 + 165 * blink, 14 + 30 * blink, 10 + 20 * blink, 255 * up)
			K.Glow(cx, cy, U(90) * (0.6 + blink), U(90) * (0.6 + blink), 255, 60, 40, 220 * blink * up)
			local tw = K.TextW("Bomb", "FracK_Huge")
			local ty = cy + size * 0.98
			K.Stroke(cx - tw * 0.72, ty - U(74), tw * 1.5, U(140), OutCubic((since - 0.12) / 0.35), 168, 26, 20, 255)
			draw.SimpleText(K.Say("loot_bomb", T("Bomb"), 0.12, 0.3), "FracK_Huge", cx, ty, Color(244, 238, 228, 255 * math.Clamp((since - 0.12) / 0.15, 0, 1)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			K.Glitch(0, 0, sw, sh, k * k * 0.9)
			K.Tunnel(sw / 2, sh / 2, sw * (0.62 - 0.3 * k), sw * 0.3, 255 * up, sw, sh)
		end
		if left < 0.12 then
			surface.SetDrawColor(255, 244, 226, 255 * (1 - math.max(left, 0) / 0.12))
			surface.DrawRect(0, 0, sw, sh)
		end
		if since > self.bombLen + 0.25 then self:StartClose() end
	end

	function P:BombFound(len)
		if self.bombAt then return end
		self.bombAt, self.bombLen = RealTime(), math.max(len, 0.3)
		self.drag, self.press, self.holding = nil, nil, nil
		for _, it in pairs(sides.loot.byId) do
			if it.key == "weapon_traitor_ied" then self.bombItem = it end
		end
	end
	P.bombEnt = ent

	function P:Paint(sw, sh)
		local e = math.ease and math.ease.OutCubic(self.openK) or self.openK
		local a = 255 * e
		local G = Geometry()

		-- darken the sides so the panels read; the middle stays clear
		surface.SetMaterial(vigL)
		surface.SetDrawColor(0, 0, 0, 170 * e)
		surface.DrawTexturedRect(0, 0, G.mineX + G.pw, sh)
		surface.SetMaterial(vigR)
		surface.DrawTexturedRect(G.lootX, 0, sw - G.lootX, sh)

		DrawPanel(G, sides.mine, a)
		DrawPanel(G, sides.loot, a)

		local now = RealTime()

		-- the close button, between the panels: a box with an X that draws
		-- itself in on open, corner brackets on hover, "CLOSE" under it
		do
			local mx, my = gui.MousePos()
			local hot = not self.closing and OverClose(G, mx, my)
			self.closeHv = Lerp(math.min(FrameTime() * 14, 1), self.closeHv or 0, hot and 1 or 0)
			local hv = self.closeHv
			local s, x, y = G.closeS, G.closeX, G.closeY
			local since = now - self.born
			local box = OutCubic((since - 0.15) / 0.35)
			local cross = OutCubic((since - 0.3) / 0.3)
			hg.Kit.Glow(x + s / 2, y + s / 2, s * 0.8, s * 0.8, 0, 0, 0, 200 * e * box)
			-- the X: two strokes drawn out from the middle
			local c = math.floor(s / 2)
			local r = math.floor(s * 0.22 * cross + U(3) * hv * cross)
			local v = 190 + 65 * hv
			surface.SetDrawColor(v, v, v, 255 * e)
			local th = math.max(1, U(2))
			for i = -r, r do
				surface.DrawRect(x + c + i - math.floor(th / 2), y + c + i - math.floor(th / 2), th, th)
				surface.DrawRect(x + c + i - math.floor(th / 2), y + c - i - math.floor(th / 2), th, th)
			end
			if hv > 0.02 then Brackets(x, y, s, s, U(3) + U(4) * (1 - hv), U(7), 210 * hv * e) end
			draw.SimpleText((T("Close")), "FracLoot_Hint", x + c, y + s + U(8) + math.floor(U(4) * (1 - hv)), Color(150 + 80 * hv, 150 + 80 * hv, 150 + 80 * hv, (110 + 145 * hv) * e * box), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end

		-- ghosts flying into the other side after a drop
		local FLY = 0.42
		for i = #self.flyers, 1, -1 do
			local f = self.flyers[i]
			local t = (now - f.t) / FLY
			if t >= 1 then
				table.remove(self.flyers, i)
				sides[f.to].kick = now -- it lands: the other side takes the knock
			else
				local side = sides[f.to]
				local gx, gy = GridOrigin(G, side)
				local tx, ty = gx + G.gridW / 2, gy + math.min(math.max(side.rows, 1) * G.step, G.gridH) / 2
				local it = f.it
				local w, h = (it.cw or it.w) * G.step - G.gap, it.h * G.step - G.gap
				local function At(tt)
					tt = math.Clamp(tt, 0, 1)
					local ease = math.ease and math.ease.InOutCubic(tt) or tt
					local s = 1 - 0.4 * tt
					local px = Lerp(ease, f.x, tx - w / 2) + w * (1 - s) / 2
					local py = Lerp(ease, f.y, ty - h / 2) - math.sin(tt * math.pi) * U(48) + h * (1 - s) / 2
					return px, py, s
				end
				-- white light trails behind it: a bright streak from its centre
				-- and two thinner ones from its top and bottom edges, all
				-- thinning and fading towards the tail
				local TRAIL, STEPS = 0.22, 14
				local fade = 1 - OutCubic(math.max(t - 0.7, 0) / 0.3)
				for line = 1, 3 do
					local oy = line == 1 and 0.5 or (line == 2 and 0.15 or 0.85)
					local lw = line == 1 and math.max(1, U(3)) or math.max(1, U(1))
					local la = line == 1 and 200 or 110
					local lx, ly
					for k = 0, STEPS do
						local tt = t - TRAIL * k / STEPS
						if tt < 0 then break end
						local px, py, s = At(tt)
						local cx, cy = px + w * s / 2, py + h * s * oy
						if lx then
							local tail = 1 - k / STEPS
							surface.SetDrawColor(255, 255, 255, la * tail * tail * fade * a / 255)
							local thick = math.max(1, math.floor(lw * tail + 0.5))
							-- a line, thickened by stacking it
							for o = 0, thick - 1 do
								surface.DrawLine(lx, ly + o - math.floor(thick / 2), cx, cy + o - math.floor(thick / 2))
							end
						end
						lx, ly = cx, cy
					end
				end
				-- specks shed along the way
				for k = 1, 5 do
					local tt = t - k * 0.05
					if tt > 0 then
						local px, py, s = At(tt)
						local sz = math.max(1, U(2))
						local jx = (Hash(it.order * 3 + k) - 0.5) * U(18)
						local jy = (Hash(it.order * 7 + k) - 0.5) * U(18) + U(10) * k * 0.4
						surface.SetDrawColor(255, 255, 255, 180 * (1 - k / 6) * fade * a / 255)
						surface.DrawRect(px + w * s / 2 + jx, py + h * s / 2 + jy, sz, sz)
					end
				end
				local px, py, s = At(t)
				DrawItem(it, px, py, w * s, h * s, a * (1 - t * 0.6), false, true)
				-- a white rim on the flying copy
				surface.SetDrawColor(255, 255, 255, 160 * (1 - t) * a / 255)
				hg.Kit.Glow(px + w * s / 2, py + h * s / 2, w * s * 0.7, h * s * 0.7, 255, 242, 216, 110 * (1 - t) * a / 255)
			end
		end

		-- the thing in your hand
		local drag = self.drag
		if drag then
			local it = drag.it
			local w, h = (it.cw or it.w) * G.step - G.gap, it.h * G.step - G.gap
			local cx, cy = drag.x + w / 2, drag.y + h / 2
			-- a white trail behind it while it moves (only shows when moving fast)
			local hist = drag.hist
			if hist and #hist > 1 then
				for i = 2, #hist do
					local p0, p1 = hist[i - 1], hist[i]
					local age = (now - p1[3]) / 0.16
					local tail = math.max(0, 1 - age)
					surface.SetDrawColor(255, 255, 255, 150 * tail * tail * e)
					local thick = math.max(1, math.floor(U(3) * tail + 0.5))
					for o = 0, thick - 1 do
						local d = o - math.floor(thick / 2)
						surface.DrawLine(p0[1] + w / 2, p0[2] + h / 2 + d, p1[1] + w / 2, p1[2] + h / 2 + d)
					end
				end
			end
			local m = Matrix()
			m:Translate(Vector(cx, cy, 0))
			m:Rotate(Angle(0, drag.tilt, 0))
			-- picked up: it pops a little bigger, then settles
			local ps = 1.06 + 0.06 * (1 - OutBack((now - (drag.born or 0)) / 0.2))
			m:Scale(Vector(ps, ps, 1))
			m:Translate(Vector(-cx, -cy, 0))
			local oldClip = DisableClipping(true)
			cam.PushModelMatrix(m, true)
				surface.SetDrawColor(0, 0, 0, 120 * e)
				surface.DrawRect(drag.x + U(6), drag.y + U(8), w, h)
				DrawItem(it, drag.x, drag.y, w, h, a, true, true)
			cam.PopModelMatrix()
			DisableClipping(oldClip)
		end

		if self.bombAt then DrawBomb(self, G, sw, sh, now) end

		if self.toast and now - self.toastAt < 1.6 then
			local f = math.Clamp(1.6 - (now - self.toastAt), 0, 1)
			local rise = math.floor(U(12) * (1 - OutCubic((now - self.toastAt) / 0.25)))
			draw.SimpleText(self.toast, "FracK_Num", sw / 2, G.y + G.ph + U(24) + rise, Color(230, 200, 190, 255 * f * e), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	return P
end

---------------------------------------------------------------------------
-- the arms (called from hg.MainTPIKFunction in cl_tpik.lua, for every
-- player, before the arm IK runs)
---------------------------------------------------------------------------
local H = function() return hg.FracHands end

local function BoneMat(e, name)
	local b = e:LookupBone(name)
	return b and e:GetBoneMatrix(b)
end

-- one pocket / spot on a body: where the bone is, pushed out towards whoever searches
local function Spot(body, name, along, from, out)
	local m = BoneMat(body, name) or BoneMat(body, "ValveBiped.Bip01_Pelvis")
	local p = m and (m:GetTranslation() + m:GetAngles():Forward() * along) or body:WorldSpaceCenter()
	local d = from - p
	d:Normalize()
	d.z = math.max(d.z, 0.35) -- a body on the floor is searched from above
	d:Normalize()
	return p + d * out, d
end

-- what there is to search on a body: bone, how far along it, how far off it
local SPOTS = {
	{ "ValveBiped.Bip01_Pelvis", 0, 5 },
	{ "ValveBiped.Bip01_Spine1", 1, 5 },
	{ "ValveBiped.Bip01_Spine2", 3, 5.5 },
	{ "ValveBiped.Bip01_R_Thigh", 6, 4 },
	{ "ValveBiped.Bip01_L_Thigh", 6, 4 },
	{ "ValveBiped.Bip01_R_Calf", 4, 3.5 },
	{ "ValveBiped.Bip01_L_Calf", 4, 3.5 },
	{ "ValveBiped.Bip01_R_UpperArm", 5, 3.5 },
	{ "ValveBiped.Bip01_L_UpperArm", 5, 3.5 },
	{ "ValveBiped.Bip01_Head1", 3, 5 },
}

-- the clothes at the chest: out in front of the breastbone (or a handful of the back,
-- if that is what is up)
local function Lapel(body, from)
	local m = BoneMat(body, "ValveBiped.Bip01_Spine2")
	local l, r = BoneMat(body, "ValveBiped.Bip01_L_UpperArm"), BoneMat(body, "ValveBiped.Bip01_R_UpperArm")
	local neck = BoneMat(body, "ValveBiped.Bip01_Neck1")
	if not m or not l or not r or not neck then return end
	local at = m:GetTranslation()
	local along = (neck:GetTranslation() - at):GetNormalized()
	local across = (r:GetTranslation() - l:GetTranslation()):GetNormalized()
	local front = along:Cross(across)
	if front:Dot((from - at):GetNormalized() + Vector(0, 0, 0.6)) < 0 then front = -front end
	return at + along * 3 + front * 5.5, front
end
local STEP = 1.5 -- seconds spent on each spot

-- somebody at the floor gets knelt down to: standing arms can't reach that far
hook.Add("CreateMove", "frac_loot_kneel", function(cmd)
	local L = hg.LootLocal
	if not L or not IsValid(L.ent) then return end
	local lply = LocalPlayer()
	if not lply:Alive() or not lply:OnGround() or lply:InVehicle() or IsValid(lply:GetNWEntity("FakeRagdoll")) then return end
	local body = BodyOf(L.ent)
	if not IsValid(body) or body:IsPlayer() then return end
	if body:WorldSpaceCenter().z - lply:GetPos().z < 30 then
		cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_DUCK))
	end
end)

function hg.LootHands(ply, ent, wpn)
	local h = H()
	if not h or not IsValid(wpn) or ent ~= ply then return end -- not while in fake
	if ply:GetNWBool("ZC_NeckStagger", false) then return end

	local lootEnt = ply:GetNWEntity("FracLootEnt")
	local isLocal = ply == LocalPlayer()
	local L = isLocal and hg.LootLocal
	local on = IsValid(lootEnt) and (not isLocal or (L and L.ent == lootEnt)) or false
	-- just looking at what is there: the hands rest
	if on and L then
		on = (L.busyUntil or 0) > RealTime()
	elseif on then
		on = ply:GetNWBool("FracLootDig", false) or CurTime() - ply:GetNWFloat("FracLootPulse", -10) < 0.95
	end

	-- the left hand has them by the clothes for as long as the screen is open
	local grip = IsValid(lootEnt) and ply:GetNWBool("FracLootPull", false) and (not isLocal or L ~= nil)
	local dig = on
	on = on or grip

	-- the hands ease in when the search starts and ease back out of it
	local st = ply.fracLootSt
	if not st then
		if not on then return end
		st = { w = 0, at = CurTime(), born = CurTime() - math.random(0, 6) * STEP }
		ply.fracLootSt = st
	end
	local now = CurTime()
	local dt = math.Clamp(now - st.at, 0, 0.05)
	st.at = now
	st.w = math.Approach(st.w, on and 1 or 0, dt / (on and 0.35 or 0.45))
	st.wr = math.Approach(st.wr or 0, dig and 1 or 0, dt / (dig and 0.35 or 0.45))
	st.grip = math.Approach(st.grip or 0, grip and 1 or 0, dt / (grip and 0.4 or 0.6))
	if on then st.ent = lootEnt else lootEnt = st.ent end
	if not IsValid(lootEnt) or (st.w <= 0 and not on) then ply.fracLootSt = nil return end

	-- the gun is being put away: wait for it
	if wpn.ishgweapon == true then return end

	local body = BodyOf(lootEnt)
	local fr = h.Frame(ply)
	if not IsValid(body) or not fr then return end
	if body:WorldSpaceCenter():DistToSqr(fr.mid) > 130 * 130 then return end
	local fwd, right, up = fr.fwd, fr.right, fr.up

	-- how far out the right hand is: 0 = in the body / box, 1 = at your pocket
	local k, rummage, tugT
	if L then
		k, rummage = L.k or 0.35, L.rummage or 0
		tugT = L.kick and (RealTime() - L.kick) or 99
	else
		tugT = now - ply:GetNWFloat("FracLootPulse", -10)
		k, rummage = 0.35, ply:GetNWBool("FracLootDig", false) and 1 or 0.3
		if tugT < 0.9 then
			if ply:GetNWInt("FracLootPulseDir", 1) == 1 then
				k = tugT < 0.22 and Lerp(tugT / 0.22, 0.35, 0) or tugT < 0.6 and Lerp((tugT - 0.22) / 0.38, 0, 1) or Lerp((tugT - 0.6) / 0.3, 1, 0.35)
			else
				k = tugT < 0.3 and Lerp(tugT / 0.3, 0.35, 1) or tugT < 0.6 and Lerp((tugT - 0.3) / 0.3, 1, 0) or Lerp((tugT - 0.6) / 0.3, 0, 0.35)
			end
			rummage = tugT < 0.3 and 1 or 0.2
		end
	end
	-- 0.35 is "nothing being moved": the hand is on the body, searching
	local carry = math.Clamp((k - 0.35) / 0.65, 0, 1)
	local tug = tugT < 0.6 and math.sin(tugT / 0.6 * math.pi) ^ 2 or 0

	-- which spot, and how far into it: hop over, land, dig, next
	local clock = (now - st.born) / STEP
	local step, frac = math.floor(clock), clock % 1
	local hop = math.sin(math.Clamp(frac / 0.3, 0, 1) * math.pi)
	local dig = h.Ease((frac - 0.25) / 0.15) * (1 - h.Ease((frac - 0.9) / 0.1))
	local beat = now * (6.5 + rummage * 3)
	local isBody = body:IsRagdoll() or body:IsPlayer()

	local rAt, lAt, rIn, lIn
	if isBody then
		-- the parts of it that are nearest go first: what lies out of reach isn't searched, the hand
		-- would only be held out over nothing
		local near = st.near
		if not near or st.nearStep ~= step or st.nearBody ~= body then
			near = {}
			for _, s in ipairs(SPOTS) do
				local m = BoneMat(body, s[1])
				if m then near[#near + 1] = { s, (m:GetTranslation() + m:GetAngles():Forward() * s[2]):DistToSqr(fr.R) } end
			end
			table.sort(near, function(a, b) return a[2] < b[2] end)
			st.near, st.nearStep, st.nearBody = near, step, body
		end
		local pick = near[1 + step % math.Clamp(#near, 1, 4)]
		-- the hand goes where the thing is, if that is known
		local spot = SPOTS[L and L.spot or not L and ply:GetNWInt("FracLootSpot", 0) or 0]
		if spot and BoneMat(body, spot[1]) then
			st.pick = st.pick or {}
			st.pick[1] = spot
			pick = st.pick
		end
		if pick then rAt, rIn = Spot(body, pick[1][1], pick[1][2], fr.R, pick[1][3])
		else rAt, rIn = Spot(body, "ValveBiped.Bip01_Pelvis", 0, fr.R, 5) end

		-- the left hand has hold of the clothes, as long as there is something there for it
		local best, far
		for _, s in ipairs(SPOTS) do
			local m = BoneMat(body, s[1])
			if m and (not pick or s ~= pick[1]) then
				local d = (m:GetTranslation() + m:GetAngles():Forward() * s[2]):DistToSqr(fr.L)
				if not far or d < far then best, far = s, d end
			end
		end
		if best then
			lAt, lIn = Spot(body, best[1], best[2], fr.L, best[3])
			lAt = lAt + up * hop * 1.5
		end
		-- else it is braced on the knee
		local close = best and lAt:DistToSqr(fr.L) < 27 * 27
		st.brace = math.Approach(st.brace or (close and 0 or 1), close and 0 or 1, dt * 3)
		if st.brace > 0 or not lAt then
			local knee = BoneMat(ply, "ValveBiped.Bip01_L_Calf")
			local on = knee and knee:GetTranslation() + fwd * 1.5 + up * 3.5 or fr.mid + fwd * 9 - right * 8 - up * 20
			lAt = lAt and LerpVector(h.Ease(st.brace), lAt, on) or on
			lIn = lIn or Vector(0, 0, 1)
		end
		if st.grip > 0 then
			local hold, out = Lapel(body, fr.mid)
			if hold then
				lAt, lIn = LerpVector(h.Ease(st.grip), lAt, hold), out
			end
		end
	else
		-- a box: the left hand keeps the edge, the right works its way across inside
		local mins, maxs = body:OBBMins(), body:OBBMaxs()
		local top = body:LocalToWorld(Vector((mins.x + maxs.x) / 2, (mins.y + maxs.y) / 2, maxs.z))
		local toMe = fr.mid - top
		toMe.z = 0
		toMe:Normalize()
		local r = math.min((maxs - mins):Length2D() * 0.25, 13)
		rIn, lIn = Vector(0, 0, 1), Vector(0, 0, 1)
		rAt = top + toMe * (r * (0.15 + 0.35 * ((step * 0.37) % 1))) + right * (3 + 3.5 * math.sin(step * 2.1)) - up * (2.5 * dig)
		lAt = top + toMe * r - right * 6
	end

	-- digging: the hand pushes in and works back and forth, it doesn't just rest there
	rAt = rAt - rIn * (dig * (1 + rummage) * (0.9 + 0.9 * math.sin(beat)))
		+ right * (math.sin(beat * 0.63) * 0.8 * dig)
		+ up * (hop * 3.2 * (1 - carry))
	lAt = lAt + lIn * (tug * 2.5) + up * (tug * 0.8 + math.sin(now * 1.3) * 0.25) - lIn * (dig * rummage * 0.4)

	-- to your pocket and back in an arc: lifted out, across, tucked away
	if carry > 0 then
		local pelvis = BoneMat(ply, "ValveBiped.Bip01_Pelvis")
		local pocket = (pelvis and pelvis:GetTranslation() or fr.mid - up * 20) + right * 8.5 + fwd * 5 + up * 3
		rAt = LerpVector(h.Ease(carry), rAt, pocket) + (up * 5 + fwd * 2) * math.sin(carry * math.pi)
	end

	-- each hand keeps to its own side of the chest, so the arms can't cross
	local function OwnSide(p, s, gap)
		local lat = (p - fr.mid):Dot(right) * s
		if lat < gap then p = p + right * (s * (gap - lat)) end
		return p
	end
	rAt = OwnSide(rAt, 1, 3.5)
	lAt = OwnSide(lAt, -1, 3.5)

	-- critically damped: eases out and settles, whatever the frame rate. Kept
	-- relative to the chest, so walking or turning doesn't drag the hands behind.
	local function Spring(key, target, freq)
		local rel = target - fr.mid
		local loc = Vector(rel:Dot(fwd), rel:Dot(right), rel.z)
		local s = st[key]
		if not s then
			s = { p = loc, v = Vector() }
			st[key] = s
		end
		local w = freq * 2 * math.pi
		local x = s.p - loc
		local e = math.exp(-w * dt)
		local c = s.v + x * w
		s.p = loc + (x + c * dt) * e
		s.v = (s.v - c * (w * dt)) * e
		return fr.mid + fwd * s.p.x + right * s.p.y + up * s.p.z
	end

	local ease = h.Ease(st.w)
	local easeR = h.Ease(st.wr)
	local function Arm(side, at, freq, fingersDown, ease)
		local shoulder = fr[side]
		local palm = Spring(side, at, freq)
		local flat = palm - shoulder
		flat.z = 0
		if flat:LengthSqr() < 1 then flat = fwd end
		flat:Normalize()
		local ang = h.PalmAngle(flat - up * fingersDown, -up * 0.85 + flat * 0.15)
		local pos = h.Reach(fr, side, h.WristFor(palm, ang), 20.5)
		h.ElbowOut(ply, fr, side, 13, 9, -3)
		h.Place(ply, wpn, side, pos, ang, ease)
		return pos, ang
	end

	if hg.CanUseLeftHand(ply) then
		Arm("L", lAt, 2.2 + 2 * st.grip, 0.35, ease)
		local grip = 1 + tug * 0.35 + st.grip * 0.45
		h.Fingers(ply, "L", { -30 * grip, -40 * grip, -24 * grip, w = ease, amp = 0.05, rate = 3 })
	end
	if hg.CanUseRightHand(ply) then
		local wrist, wang = Arm("R", rAt, 2.9, 0.45 + dig * 0.35, easeR)
		-- the thing itself, for as long as the hand is out with it
		local pulse = ply:GetNWFloat("FracLootPulse", -10)
		local since = now - pulse
		local item = ply.fracLootItem
		if since >= 0 and since < 0.62 and (not item or item.pulse ~= pulse) then
			if item and IsValid(item.mdl) then item.mdl:Remove() end
			item = { pulse = pulse }
			ply.fracLootItem = item
			local path = ply:GetNWString("FracLootItem", "")
			local mdl = path ~= "" and util.IsValidModel(path) and ClientsideModel(path, RENDERGROUP_OPAQUE)
			if IsValid(mdl) then
				local lo, hi = mdl:GetModelBounds()
				local size = hi - lo
				-- nothing bigger than what a hand swings past a hip
				item.scale = math.min(1, 30 / math.max(size.x, size.y, size.z, 1))
				item.center = (lo + hi) * 0.5 * item.scale
				item.long = size.x >= size.y and size.x >= size.z and Angle(0, 0, 0) or size.y >= size.z and Angle(0, 90, 0) or Angle(90, 0, 0)
				mdl:SetNoDraw(true)
				mdl:SetModelScale(item.scale)
				item.mdl = mdl
				SafeRemoveEntityDelayed(mdl, 0.9)
			end
		end
		if item and IsValid(item.mdl) then
			local out = since < 0.62 and k > 0.4 and k < 0.97
			item.mdl:SetNoDraw(not out)
			if out then
				local _, a = LocalToWorld(vector_origin, item.long, vector_origin, wang)
				local at = wrist + wang:Forward() * 4.2 + wang:Right() * 2.2
				item.mdl:SetPos((LocalToWorld(-item.center, angle_zero, at, a)))
				item.mdl:SetAngles(a)
			end
		end
		-- feeling around in a pocket, or closed on what it took out
		local c = carry > 0.05 and 1.45 or 1
		h.Fingers(ply, "R", { -28 * c, -38 * c, -24 * c, w = easeR,
			amp = carry > 0.05 and 0 or 0.25 + 0.45 * dig, rate = 8.5, lag = 0.8 })
	end
end
