local MODE = MODE
MODE.name = "nwar"

-- ============================================================================
-- Pixel font: 5x7 blocky glyphs drawn as rectangles with a black outline,
-- used for the team picker, the title and the killstreak counter.
-- ============================================================================

local GLYPHS = {
	A = {".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"},
	B = {"####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."},
	C = {".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."},
	D = {"####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."},
	E = {"#####", "#....", "#....", "####.", "#....", "#....", "#####"},
	F = {"#####", "#....", "#....", "####.", "#....", "#....", "#...."},
	G = {".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".###."},
	H = {"#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"},
	I = {".###.", "..#..", "..#..", "..#..", "..#..", "..#..", ".###."},
	J = {"..###", "...#.", "...#.", "...#.", "...#.", "#..#.", ".##.."},
	K = {"#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"},
	L = {"#....", "#....", "#....", "#....", "#....", "#....", "#####"},
	M = {"#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"},
	N = {"#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#"},
	O = {".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."},
	P = {"####.", "#...#", "#...#", "####.", "#....", "#....", "#...."},
	Q = {".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#"},
	R = {"####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"},
	S = {".####", "#....", "#....", ".###.", "....#", "....#", "####."},
	T = {"#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."},
	U = {"#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."},
	V = {"#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#.."},
	W = {"#...#", "#...#", "#...#", "#.#.#", "#.#.#", "##.##", "#...#"},
	X = {"#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#"},
	Y = {"#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.."},
	Z = {"#####", "....#", "...#.", "..#..", ".#...", "#....", "#####"},
	["0"] = {".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."},
	["1"] = {"..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."},
	["2"] = {".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"},
	["3"] = {"####.", "....#", "....#", ".###.", "....#", "....#", "####."},
	["4"] = {"#...#", "#...#", "#...#", "#####", "....#", "....#", "....#"},
	["5"] = {"#####", "#....", "####.", "....#", "....#", "#...#", ".###."},
	["6"] = {".###.", "#....", "#....", "####.", "#...#", "#...#", ".###."},
	["7"] = {"#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#..."},
	["8"] = {".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."},
	["9"] = {".###.", "#...#", "#...#", ".####", "....#", "....#", ".###."},
	[":"] = {".....", "..#..", "..#..", ".....", "..#..", "..#..", "....."},
	["-"] = {".....", ".....", ".....", ".###.", ".....", ".....", "....."},
	["+"] = {".....", "..#..", "..#..", "#####", "..#..", "..#..", "....."},
	["/"] = {"....#", "....#", "...#.", "..#..", ".#...", "#....", "#...."},
}
GLYPHS["x"] = {".....", ".....", "#...#", ".#.#.", "..#..", ".#.#.", "#...#"}

-- glyph -> list of {col, row} pixels, built once
local PIXELS = {}
for ch, rows in pairs(GLYPHS) do
	local list = {}
	for r, line in ipairs(rows) do
		for c = 1, 5 do
			if line:sub(c, c) == "#" then list[#list + 1] = {c - 1, r - 1} end
		end
	end
	PIXELS[ch] = list
end

local function PixelWidth(text, s)
	local n = utf8.len(text) or #text
	return n * 6 * s - s
end

-- draws text with s-sized pixels; align: 0 left, 1 centre, 2 right
local function PixelText(text, x, y, s, col, align, alpha)
	alpha = alpha or 255
	text = tostring(text)
	local w = PixelWidth(text, s)
	if align == 1 then x = x - w / 2 elseif align == 2 then x = x - w end
	x, y = math.floor(x), math.floor(y)
	local o = math.max(1, math.floor(s / 3)) -- outline thickness

	for pass = 1, 2 do
		if pass == 1 then
			surface.SetDrawColor(0, 0, 0, alpha)
		else
			surface.SetDrawColor(col.r, col.g, col.b, alpha)
		end
		local cx = x
		for i = 1, #text do
			local ch = text:sub(i, i)
			local px = PIXELS[ch] or PIXELS[ch:upper()]
			if px then
				for _, p in ipairs(px) do
					if pass == 1 then
						surface.DrawRect(cx + p[1] * s - o, y + p[2] * s - o, s + o * 2, s + o * 2)
					else
						surface.DrawRect(cx + p[1] * s, y + p[2] * s, s, s)
					end
				end
			end
			cx = cx + 6 * s
		end
	end
	return w
end
MODE.PixelText = PixelText

local K = hg.Kit
local U = K.U
-- filled in by sh_nwar.lua, which loads after this file
local Blocks, Slots
function MODE.ClientReady() Blocks, Slots = MODE.Blocks, MODE.LoadoutSlots end
if MODE.LoadoutSlots then MODE.ClientReady() end

-- the blocks' colours for small text on something dark
local INK = {[0] = Color(255, 70, 62), [1] = Color(112, 128, 255), [2] = Color(255, 246, 96)}
MODE.INK = INK -- (cl_nwar_turf.lua draws with it too)

K.Fonts("nwar", function(mk)
	mk("NWar_Row", 27, 400)
	mk("NWar_Name", 34, 400, K.HEAD)
	mk("NWar_Info", 22, 400)
end)

local function Playing()
	local round = CurrentRound and CurrentRound()
	return round and round.name == "nwar"
end
local function PickLeft() return GetGlobalFloat("NWar_PickUntil", 0) - CurTime() end
local function MyBlock() return Blocks[LocalPlayer():Team()] end

-- ============================================================================
-- What you carry: kept in a console variable, the server checks it
-- ============================================================================

local cvLoad = CreateClientConVar("hg_nwar_loadout", "", true, false, "Neighborhood War: weapons you come in with (primary,secondary,melee,other)")
local loadout

local function ReadLoadout()
	loadout = {}
	local saved = string.Explode(",", cvLoad:GetString())
	for slot, s in ipairs(Slots) do
		loadout[slot] = 1
		for i, e in ipairs(s.list) do
			if e[1] == saved[slot] and MODE.LoadoutClass(slot, i) then loadout[slot] = i end
		end
	end
end

local function SendLoadout()
	timer.Remove("NWar_SendLoadout")
	if not loadout then ReadLoadout() end
	net.Start("nwar_loadout")
	for slot = 1, #Slots do net.WriteUInt(loadout[slot], 5) end
	net.SendToServer()
end

local function Carry(slot, i)
	if loadout[slot] == i then return end
	loadout[slot] = i
	local names = {}
	for s = 1, #Slots do names[s] = Slots[s].list[loadout[s]][1] end
	cvLoad:SetString(table.concat(names, ","))
	timer.Create("NWar_SendLoadout", 0.6, 1, function() if Playing() then SendLoadout() end end)
end

-- ============================================================================
-- The menu: first the block, then what to carry. Opens by itself before the round
-- and for late joiners; M opens it later
-- ============================================================================

local menu

local function CloseMenu()
	if IsValid(menu) then menu:Remove() end
	menu = nil
end

local function SendTeam(t)
	net.Start("nwar_pickteam")
		net.WriteUInt(t, 2)
	net.SendToServer()
end

local function Done()
	if timer.Exists("NWar_SendLoadout") then SendLoadout() end
	net.Start("nwar_ready")
	net.SendToServer()
	if IsValid(menu) then menu.ready = true end
	if PickLeft() <= 0 then CloseMenu() end
end

-- the block you are going to be on
local function NextTeam()
	local n = LocalPlayer():GetNWInt("NWarNext", -1)
	return n >= 0 and n or LocalPlayer():Team()
end

local names = {[0] = {}, [1] = {}, [2] = {}}
local function RefreshNames()
	for t = 0, 2 do names[t] = {} end
	for _, p in player.Iterator() do
		local l = names[p:Team()]
		if l then l[#l + 1] = p:Nick() end
	end
end

local function TeamPage(frame)
	local sw, sh = frame:GetSize()
	-- two on top, one centred below
	local bw, bh = math.floor(sw * 0.37), math.floor(sh * 0.22)
	local gap = math.floor(sw * 0.05)
	local top = math.floor(sh * 0.25)
	local spots = {
		[0] = {sw / 2 - gap / 2 - bw, top},
		[1] = {sw / 2 + gap / 2, top},
		[2] = {sw / 2 - bw / 2, top + bh + math.floor(sh * 0.06)},
	}

	for t = 0, 2 do
		local block = Blocks[t]
		local btn = frame:Add("DButton")
		btn:SetText("")
		btn:SetSize(bw + U(24), bh + U(24))
		btn:SetPos(math.floor(spots[t][1]) - U(12), math.floor(spots[t][2]) - U(12))
		btn.hov, btn.hit = 0, -10
		btn.Paint = function(self, w, h)
			local a = K.Out((RealTime() - frame.at - 0.1 - t * 0.08) / 0.45)
			if a <= 0 then return true end
			local hot = self:IsHovered()
			if hot and not self.was then surface.PlaySound("ui/buttonrollover.wav") end
			self.was = hot
			self.hov = K.To(self.hov, hot and 1 or 0, 12)

			local grow = U(8) * self.hov - U(6) * math.max(0, 1 - (RealTime() - self.hit) / 0.2)
			local x, y = U(12) - grow, U(12) - grow + (1 - a) * U(10)
			local pw, ph = w - (U(12) - grow) * 2, h - (U(12) - grow) * 2
			local f, l = block.fill, 0.72 + 0.4 * self.hov
			K.Paper(x, y, pw, ph, math.min(f.r * l, 255), math.min(f.g * l, 255), math.min(f.b * l, 255), 255 * a, t * 2 + 1, 1)

			local s = math.max(2, math.floor(h / 21))
			PixelText(block.key, w / 2, h * 0.42 - s * 3.5, s, block.text, 1, 255 * a)

			-- who is there
			local list = names[t]
			local small = math.max(2, math.floor(s / 2))
			PixelText(#list, w - U(38), U(34), small, block.text, 2, 255 * a)
			local line = #list > 0 and table.concat(list, ", ") or "Nobody yet"
			draw.SimpleText(K.Fit(line, "NWar_Info", pw - U(80)), "NWar_Info", w / 2, h * 0.76, ColorAlpha(color_white, 200 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

			if NextTeam() == t then
				K.Tick(U(40), U(50), U(24), 255, 255, 255, 235 * a)
			end
			return true
		end
		btn.DoClick = function(self)
			self.hit = RealTime()
			surface.PlaySound("ui/buttonclick.wav")
			if NextTeam() ~= t or LocalPlayer():GetNWInt("NWarNext", -1) >= 0 then SendTeam(t) end
			if frame.first then timer.Simple(0.22, function() if IsValid(frame) then frame:Page("loadout") end end) end
		end
	end

	local y = math.floor(sh * 0.86)
	local spec = K.Button(frame, {text = "Spectate", click = function() SendTeam(3) CloseMenu() end})
	spec:SetPos(sw / 2 - gap / 2 - bw, y)
	local go = K.Button(frame, {text = "Loadout", align = 2, click = function() frame:Page("loadout") end})
	go:SetPos(sw / 2 + gap / 2 + bw - go:GetWide(), y)
	if not frame.first then
		local back = K.Button(frame, {text = "Close", align = 1, click = CloseMenu})
		back:SetPos(sw / 2 - back:GetWide() / 2, y)
	end
end

local function LoadoutPage(frame)
	local sw, sh = frame:GetSize()
	local n = #Slots
	local cw = math.floor(sw * 0.205)
	local gap = math.floor(sw * 0.02)
	local x0 = math.floor((sw - cw * n - gap * (n - 1)) / 2)
	local boxY, boxH = U(170), U(180)
	local rowY, rowH = U(432), U(42)

	for slot, s in ipairs(Slots) do
		local x = x0 + (slot - 1) * (cw + gap)
		local col = frame:Add("Panel")
		col:SetPos(x, boxY)
		col:SetSize(cw, rowY - boxY)
		col.changed = -10
		col.Paint = function(self, w, h)
			local a = K.Out((RealTime() - frame.at - 0.08 * slot) / 0.4)
			local i = (IsValid(self.point) and self.point:IsHovered() and self.point.i) or loadout[slot]
			if self.shown ~= i then self.shown, self.changed = i, RealTime() end
			local e = s.list[i]
			local block = Blocks[NextTeam()]
			local c = block and INK[NextTeam()] or color_white
			local since = RealTime() - self.changed

			K.Plate(0, 0, w, boxH, 235 * a, slot + 2)
			PixelText(s.key, U(18), U(20), math.max(2, U(3)), c, 0, 255 * a)
			local sx, sy = self:LocalToScreen(U(18), U(44))
			local mw = w - U(36)
			K.Model(K.WeaponModel(e[1]), sx, sy, mw, boxH - U(56), {alpha = a * K.Out(since / 0.2), light = 3.2, yaw = 14 * (1 - K.Out(since / 0.5))})
			K.Glitch(U(8), U(44), w - U(16), boxH - U(56), math.max(0, 1 - since / 0.25) * 0.6)
			draw.SimpleText(K.Fit(K.Say("nwar_slot" .. slot, e[2]), "NWar_Name", w), "NWar_Name", U(4), boxH + U(38), Color(235, 231, 222, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		local row = 0
		for i, e in ipairs(s.list) do
			if MODE.LoadoutClass(slot, i) then
				local b = frame:Add("DButton")
				b:SetText("")
				b:SetPos(x, rowY + row * rowH)
				b:SetSize(cw, rowH)
				b.i, b.k = i, 0
				local order = row
				b.Paint = function(self, w, h)
					local a = K.Out((RealTime() - frame.at - 0.08 * slot - 0.025 * order) / 0.35)
					local hot, on = self:IsHovered(), loadout[slot] == i
					if hot and not self.was then surface.PlaySound("ui/buttonrollover.wav") col.point = self end
					self.was = hot
					self.k = K.To(self.k, on and 1 or hot and 0.35 or 0, 14)
					local tx = U(16) + U(8) * self.k - (1 - a) * U(20)
					if on or self.k > 0.36 then
						K.Stroke(0, U(2), w, h - U(4), K.Out((self.k - 0.3) / 0.7), 222, 217, 206, 255 * a)
					elseif hot then
						K.Grad("l", 0, 0, w, h, 255, 250, 240, 26 * a)
					end
					local v = Lerp(math.Clamp((self.k - 0.35) / 0.5, 0, 1), hot and 235 or 178, 18)
					draw.SimpleText(e[2], "NWar_Row", tx, h / 2, Color(v, v, v * 0.97, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					return true
				end
				b.DoClick = function()
					surface.PlaySound("ui/buttonclick.wav")
					Carry(slot, i)
				end
				row = row + 1
			end
		end
	end

	local y = U(984)
	local team = K.Button(frame, {text = "Change team", click = function() frame:Page("team") end})
	team:SetPos(x0, y)
	local go = K.Button(frame, {
		text = function()
			if not frame.first then return "Done" end
			return frame.ready and PickLeft() > 0 and "Waiting for the others" or "Ready"
		end,
		wide = U(420), align = 2, on = function() return frame.ready end, click = Done,
	})
	go:SetPos(sw - x0 - go:GetWide(), y)
end

local function OpenMenu(page, first)
	CloseMenu()
	if not Playing() or zb.ROUND_STATE == 3 then return end
	if not loadout then ReadLoadout() end
	RefreshNames()

	local frame = vgui.Create("EditablePanel")
	menu = frame
	frame:SetSize(ScrW(), ScrH())
	frame:SetPos(0, 0)
	frame:MakePopup()
	frame:SetKeyboardInputEnabled(false) -- chat and binds keep working
	frame.first, frame.born, frame.dark = first, RealTime(), 0

	function frame:Page(name)
		for _, c in ipairs(self:GetChildren()) do c:Remove() end
		self.page, self.at = name, RealTime()
		if name == "team" then TeamPage(self) else LoadoutPage(self) end
	end

	frame.Paint = function(self, w, h)
		local a = K.Out((RealTime() - self.born) / 0.4)
		-- a wall, nothing of the map shows through. Darker behind the weapons
		self.dark = K.To(self.dark, self.page == "team" and 0 or 120, 7)
		MODE.Wall(w, h, a)
		surface.SetDrawColor(5, 5, 6, self.dark * a)
		surface.DrawRect(0, 0, w, h)
		K.Grain(0, 0, w, h, 5 * a)

		local px = math.max(2, math.floor(h / 160)) -- pixel size of the title
		local small = math.max(2, px - 2)
		local left = math.max(math.ceil(PickLeft()), 0)
		if self.page == "team" then
			PixelText(K.Say("nwar_title", "NEIGHBORHOOD WAR"), w / 2, h * 0.08, px, color_white, 1, 255 * a)
			local text = "CHANGE TEAM"
			if left > 0 then text = "PICK A TEAM " .. left elseif self.first then text = "PICK A TEAM" end
			PixelText(text, w / 2, h * 0.08 + px * 11, small, Color(200, 200, 200), 1, 255 * a)
		else
			PixelText(K.Say("nwar_title", "LOADOUT"), w / 2, U(58), px, color_white, 1, 255 * a)
			if left > 0 then PixelText("STARTS IN " .. left, w / 2, U(58) + px * 10, small, Color(200, 200, 200), 1, 255 * a) end
		end
	end

	local nextNames = 0
	frame.Think = function(self)
		if nextNames < RealTime() then nextNames = RealTime() + 0.5 RefreshNames() end
		local gone = not Playing() or zb.ROUND_STATE == 3
		-- the round is on: whoever is standing there has to see
		if self.first and PickLeft() <= 0 and LocalPlayer():Alive() then gone = true end
		if gone or gui.IsGameUIVisible() and not self.first then CloseMenu() end
	end

	frame:Page(page)
end

local function ToggleMenu()
	if IsValid(menu) then
		if not menu.first then CloseMenu() end
		return
	end
	OpenMenu(LocalPlayer():Team() == TEAM_SPECTATOR and "team" or "loadout", PickLeft() > 0)
end
concommand.Add("hg_nwar_menu", ToggleMenu, nil, "Neighborhood War: team and loadout menu (also M)")

hook.Add("PlayerButtonDown", "NWar_Menu", function(ply, key)
	if key ~= KEY_M or ply ~= LocalPlayer() or not IsFirstTimePredicted() or not Playing() then return end
	ToggleMenu()
end)

net.Receive("nwar_start", function()
	net.ReadFloat()
	surface.PlaySound("csgo_round.wav")
	zb.RemoveFade()
	zb.fade = 0
	MODE.KillFeed = {}
	MODE.GoAt = nil
	-- the round info can land a moment after this message
	timer.Simple(0.2, function()
		if not Playing() then return end
		SendLoadout()
		if LocalPlayer():Team() ~= TEAM_SPECTATOR then OpenMenu("team", true) end
	end)
end)

-- joined late: the server holds the spawn for a while so that there is time to choose
local offered = false
local function OfferMenu(ply)
	local want = ply:GetNWBool("NWarJoin", false)
	if want and not offered then
		SendLoadout()
		OpenMenu("team", true)
	end
	offered = want
end

-- ============================================================================
-- Kill feed (top right)
-- ============================================================================
surface.CreateFont("NWar_FeedName", {font = "Arial", size = math.max(20, ScreenScale(10)), weight = 900, outline = true, extended = true})
surface.CreateFont("NWar_FeedWeapon", {font = "Arial", size = math.max(14, ScreenScale(6)), weight = 900, outline = true, extended = true})
surface.CreateFont("NWar_FeedSmall", {font = "Arial", size = math.max(13, ScreenScale(5.5)), weight = 800, outline = true, extended = true})

MODE.KillFeed = MODE.KillFeed or {}
local FEED_TIME = 7

local function TeamColor(ply)
	return IsValid(ply) and INK[ply:Team()] or Color(230, 230, 230)
end

-- split a weapon name into at most two short lines
local function WrapWeapon(name)
	name = string.upper(name or "")
	if #name <= 12 then return {name} end
	local cut = name:sub(1, 12):match(".*() ")
	if cut and cut > 3 then
		return {string.Trim(name:sub(1, cut)), string.Trim(name:sub(cut + 1))}
	end
	return {name:sub(1, 12), name:sub(13)}
end

-- the in-game (appearance) name, like the rest of zcity shows
local function NameOf(ply)
	if not IsValid(ply) then return nil end
	local name = ply.GetPlayerName and ply:GetPlayerName()
	if not isstring(name) or name == "" then name = ply:Name() end
	return name
end

net.Receive("nwar_kill", function()
	local killer = net.ReadEntity()
	local victim = net.ReadEntity()
	local weapon = net.ReadString()
	local dist = net.ReadUInt(16)

	table.insert(MODE.KillFeed, 1, {
		killer = NameOf(killer),
		killerCol = TeamColor(killer),
		victim = NameOf(victim) or "?",
		victimCol = TeamColor(victim),
		weapon = IsValid(killer) and WrapWeapon(weapon) or {"DIED"},
		dist = IsValid(killer) and dist or nil,
		time = CurTime(),
	})
	while #MODE.KillFeed > 6 do table.remove(MODE.KillFeed) end
end)

local shade = Color(255, 255, 255)
local function DrawKillFeed(sw, sh)
	local feed = MODE.KillFeed
	local x = sw - ScreenScale(8)
	local y = ScreenScale(8)

	for i = #feed, 1, -1 do
		if feed[i].time + FEED_TIME < CurTime() then table.remove(feed, i) end
	end

	for _, e in ipairs(feed) do
		local a = math.Clamp((e.time + FEED_TIME - CurTime()) / 1, 0, 1) * 255
		local function C(c)
			shade.r, shade.g, shade.b, shade.a = c.r, c.g, c.b, a
			return shade
		end

		surface.SetFont("NWar_FeedName")
		local vw, vh = surface.GetTextSize(e.victim)
		draw.SimpleText(e.victim, "NWar_FeedName", x, y, C(e.victimCol), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

		-- weapon name in the middle, one or two lines
		surface.SetFont("NWar_FeedWeapon")
		local ww, wh = 0, 0
		for _, line in ipairs(e.weapon) do
			local lw, lh = surface.GetTextSize(line)
			ww, wh = math.max(ww, lw), lh
		end
		local pad = ScreenScale(5)
		local wx = x - vw - pad - ww / 2
		local wy = y + vh / 2 - (#e.weapon * wh) / 2
		for li, line in ipairs(e.weapon) do
			draw.SimpleText(line, "NWar_FeedWeapon", wx, wy + (li - 1) * wh, C(color_white), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end

		if e.killer then
			draw.SimpleText(e.killer, "NWar_FeedName", wx - ww / 2 - pad, y, C(e.killerCol), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		end

		local rowH = vh
		if e.dist then
			draw.SimpleText(e.dist .. " m", "NWar_FeedSmall", x, y + vh - 2, C(color_white), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
			rowH = rowH + ScreenScale(6)
		end

		y = y + rowH + ScreenScale(4)
	end
end

-- ============================================================================
-- HUD
-- ============================================================================

local note
net.Receive("nwar_note", function()
	note = {text = net.ReadString(), t = net.ReadUInt(2), at = RealTime()}
end)

function MODE:RoundStart()
	self.GoAt = RealTime()
	if LocalPlayer():Team() ~= TEAM_SPECTATOR then surface.PlaySound("buttons/button17.wav") end
end

-- three blocks side by side, each filling up towards the goal; yours is painted
local shown, bump = {[0] = 0, [1] = 0, [2] = 0}, {[0] = -10, [1] = -10, [2] = -10}
local lastScore = {[0] = 0, [1] = 0, [2] = 0}
local grey = Color(205, 202, 194)
local function DrawScore(sw, left, goal)
	local cw, h = U(170), U(60)
	local x, y = math.floor(sw / 2 - cw * 1.5), U(14)
	local mine = LocalPlayer():Team()
	K.Plate(x - U(14), y, cw * 3 + U(28), h, 225, 5)
	for t = 0, 2 do
		local c = Blocks[t].color
		local score = GetGlobalInt("NWar_Score" .. t, 0)
		if score ~= lastScore[t] then
			if score > lastScore[t] then bump[t] = RealTime() end
			lastScore[t] = score
		end
		shown[t] = K.To(shown[t], goal > 0 and math.min(score / goal, 1) or 0, 6)
		local cx = x + cw * t
		local hit = math.max(0, 1 - (RealTime() - bump[t]) / 0.5)

		if t == mine then K.Stroke(cx + U(4), y + U(8), cw - U(4), h - U(24), 1, c.r, c.g, c.b, 95) end
		draw.SimpleText(Blocks[t].name, "NWar_Info", cx + U(16), y + U(26), t == mine and color_white or grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		PixelText(score, cx + cw - U(16), y + U(15) - U(4) * hit, math.max(2, U(3)) + (hit > 0.5 and 1 or 0), INK[t], 2)

		surface.SetDrawColor(255, 255, 255, 22)
		surface.DrawRect(cx + U(14), y + h - U(16), cw - U(28), U(4))
		surface.SetDrawColor(c.r, c.g, c.b, 255)
		surface.DrawRect(cx + U(14), y + h - U(16), (cw - U(28)) * shown[t], U(4))
	end

	local s = math.max(2, U(3))
	PixelText(string.FormattedTime(left, "%02i:%02i"), sw / 2, y + h + U(10), s, left < 30 and Color(255, 90, 70) or color_white, 1)
	local over, double = GetGlobalBool("NWar_Over", false), GetGlobalBool("NWar_Double", false)
	local text = over and "The next block to lead wins" or double and "Kills count double" or goal > 0 and "First to " .. goal or ""
	K.Text(text, "NWar_Info", sw / 2, y + h + U(46), double and Color(255, 120, 96) or grey, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	local s = MODE.DrawCorners(math.floor(sw / 2), y + h + U(66))
	return y + h + U(78) + s
end

-- where the three blocks are
local up = Vector(0, 0, 90)
local function DrawPlaces(ply)
	local eye = ply:EyePos()
	for t = 0, 2 do
		local pos = GetGlobalVector("NWar_Base" .. t, vector_origin)
		local d = eye:Distance(pos)
		if d > 500 and pos ~= vector_origin then
			local p = (pos + up):ToScreen()
			if p.visible then
				local a = math.Clamp((d - 500) / 500, 0, 1) * 150
				PixelText(Blocks[t].key, p.x, p.y, 2, INK[t], 1, a)
			end
		end
	end
end

local function DrawGo(self, sw, sh, goal)
	local age = self.GoAt and RealTime() - self.GoAt or 99
	local block = MyBlock()
	if age > 3.4 or not block then return end
	local a = math.min(K.Out(age / 0.25), math.Clamp((3.4 - age) / 0.6, 0, 1))
	local c = block.color
	local s = math.max(3, U(9))
	local text = block.key .. " BLOCK"
	local w = PixelWidth(text, s)
	K.Stroke(sw / 2 - w * 0.62, sh * 0.27 - U(20), w * 1.32, s * 7 + U(40), K.Out(age / 0.45), c.r * 0.3, c.g * 0.3, c.b * 0.3, 235 * a)
	PixelText(K.Say("nwar_go", text, 0.1), sw / 2, sh * 0.27, s, INK[LocalPlayer():Team()], 1, 255 * a)
	K.Text(goal > 0 and "First block to " .. goal .. " points. A kill is one, and a corner you hold keeps paying." or "", "FracK_Large", sw / 2, sh * 0.27 + s * 7 + U(46), Color(232, 229, 221, 255 * a * K.Out((age - 0.3) / 0.4)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

-- a key and what it does, centred
local function KeyLine(key, text, x, y, a)
	local tw = K.TextW(text, "NWar_Info")
	local x0 = x - (U(44) + tw) / 2
	K.Key(x0, y - U(13), key, 255 * a, true)
	K.Text(text, "NWar_Info", x0 + U(48), y, Color(220, 217, 209, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

local function DrawDead(ply, sw, sh)
	local at = ply:GetNWFloat("NWarRespawn", 0)
	local left = at - CurTime()
	if at <= 0 or left < -3 then return end
	local block = Blocks[NextTeam()]
	if not block then return end
	local y = sh * 0.62
	PixelText("BACK IN " .. math.max(math.ceil(left), 0), sw / 2, y, math.max(3, U(6)), INK[NextTeam()], 1)
	local killer = ply:GetNWEntity("NWarKiller")
	if IsValid(killer) and killer:IsPlayer() then
		K.Text("Killed by " .. NameOf(killer), "FracK_Large", sw / 2, y - U(34), TeamColor(killer), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	KeyLine("M", "team and loadout", sw / 2, y + U(76), 1)
end

function MODE:HUDPaint()
	Blocks, Slots = Blocks or self.Blocks, Slots or self.LoadoutSlots
	if not Blocks then return end
	local sw, sh = ScrW(), ScrH()
	local ply = LocalPlayer()
	OfferMenu(ply)
	if IsValid(menu) or zb.ROUND_STATE == 3 then return end

	DrawKillFeed(sw, sh)

	local pick = PickLeft()
	local goal = GetGlobalInt("NWar_Goal", 0)
	local left = pick > 0 and pick or math.max((zb.ROUND_START or CurTime()) + (zb.ROUND_TIME or 420) - CurTime(), 0)
	local below = DrawScore(sw, left, goal)
	if pick <= 0 then self.DrawCalls(sw, below) end

	if ply:Team() == TEAM_SPECTATOR then
		KeyLine("M", "join a team", sw / 2, sh * 0.8, 1)
	elseif ply:Alive() then
		DrawPlaces(ply)
		self.DrawMates(ply)
		self.DrawTurf(ply, sw, sh)
		self.DrawHits(sw, sh)
		DrawGo(self, sw, sh, goal)

		-- killstreak, bottom left
		local s = math.max(3, math.floor(sh / 110))
		PixelText("x" .. ply:GetNWInt("NWarStreak", 0), ScreenScale(10), sh - ScreenScale(10) - 7 * s, s, color_white, 0)

		local safe = ply:GetNWFloat("NWarProtect", 0) - CurTime()
		if safe > 0 then PixelText("PROTECTED " .. math.ceil(safe), sw / 2, sh * 0.86, math.max(2, U(3)), color_white, 1) end
	else
		DrawDead(ply, sw, sh)
	end

	if note then
		local age = RealTime() - note.at
		if age > 3.5 then note = nil return end
		local a = math.Clamp((3.5 - age) / 0.5, 0, 1)
		local c = INK[note.t] or color_white
		K.Text(K.Say("nwar_note", note.text), "FracK_Large", sw / 2, sh * 0.78, ColorAlpha(c, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

-- ============================================================================
-- Round end: the card screen (lua/homigrad/roundend) with everyone ranked
-- ============================================================================

net.Receive("nwar_end", function()
	CloseMenu()
	local winner = net.ReadUInt(2)
	local score = {}
	for t = 0, 2 do score[t] = net.ReadUInt(12) end
	local rows, best = {}, nil
	for i = 1, net.ReadUInt(7) do
		local ply, t = net.ReadEntity(), net.ReadUInt(2)
		local r = {ply = ply, name = IsValid(ply) and ply:Nick() or "", kills = net.ReadUInt(10), stage = net.ReadUInt(10), color = Blocks[t] and Blocks[t].color}
		rows[i] = r
		if not best and r.kills > 0 then best = ply end
	end

	local lines = {
		Blocks[winner] and Blocks[winner].name .. " block wins the war" or "Nobody won the war",
		string.format("%s %d,  %s %d,  %s %d", Blocks[0].name, score[0], Blocks[1].name, score[1], Blocks[2].name, score[2]),
	}
	local mine = MyBlock()
	if mine and Blocks[winner] then lines[3] = LocalPlayer():Team() == winner and "Your block won" or "Your block lost" end
	if hg.FracRoundEndBoard then hg.FracRoundEndBoard("nwar", best or NULL, rows, lines) end
end)
