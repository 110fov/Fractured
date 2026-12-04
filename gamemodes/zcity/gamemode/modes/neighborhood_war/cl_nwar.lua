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

-- ============================================================================
-- Team picker (round start)
-- ============================================================================

local picker
local pickUntil = 0

local function Brighten(c, f)
	return Color(math.min(c.r * f, 255), math.min(c.g * f, 255), math.min(c.b * f, 255))
end

local function ClosePicker()
	if IsValid(picker) then picker:Remove() end
	picker = nil
end

local function OpenPicker()
	ClosePicker()

	local frame = vgui.Create("EditablePanel")
	picker = frame
	frame:SetSize(ScrW(), ScrH())
	frame:SetPos(0, 0)
	frame:MakePopup()
	frame:SetKeyboardInputEnabled(false) -- chat and binds keep working

	local sw, sh = ScrW(), ScrH()
	local px = math.max(2, math.floor(sh / 160)) -- pixel size of the title

	frame.Paint = function(self, w, h)
		-- transparent background: only the title and the countdown
		PixelText("NEIGHBORHOOD WAR", w / 2, h * 0.08, px, color_white, 1)
		local left = math.max(math.ceil(pickUntil - CurTime()), 0)
		PixelText("PICK A TEAM " .. left, w / 2, h * 0.08 + px * 11, math.max(2, px - 2), Color(200, 200, 200), 1)
	end

	frame.Think = function(self)
		local round = CurrentRound and CurrentRound()
		if pickUntil < CurTime() or not round or round.name ~= "nwar" or not LocalPlayer():Alive() then
			ClosePicker()
		end
	end

	-- layout from the reference: two on top, one centred below
	local bw, bh = math.floor(sw * 0.41), math.floor(sh * 0.19)
	local gap = math.floor(sw * 0.08)
	local top = math.floor(sh * 0.26)
	local spots = {
		[0] = {sw / 2 - gap / 2 - bw, top},
		[1] = {sw / 2 + gap / 2, top},
		[2] = {sw / 2 - bw / 2, top + bh + math.floor(sh * 0.1)},
	}

	for t = 0, 2 do
		local block = MODE.Blocks[t]
		local btn = frame:Add("DButton")
		btn:SetText("")
		btn:SetSize(bw, bh)
		btn:SetPos(math.floor(spots[t][1]), math.floor(spots[t][2]))

		btn.Paint = function(self, w, h)
			local hover = self:IsHovered()
			local mine = LocalPlayer():Team() == t
			local border = math.max(3, math.floor(h / 30))

			surface.SetDrawColor(block.border)
			surface.DrawRect(0, 0, w, h)
			local fill = hover and Brighten(block.fill, 1.15) or block.fill
			surface.SetDrawColor(fill)
			surface.DrawRect(border, border, w - border * 2, h - border * 2)

			if mine then
				surface.SetDrawColor(255, 255, 255, 220)
				surface.DrawOutlinedRect(border, border, w - border * 2, h - border * 2, math.max(2, border - 1))
			end

			local s = math.max(2, math.floor(h / 17))
			PixelText(block.key, w / 2, h / 2 - s * 3.5, s, block.text, 1)

			-- players on the block
			local count = #team.GetPlayers(t)
			PixelText(tostring(count), w - border * 3, h - border * 3 - 7 * math.max(2, s / 2), math.max(2, math.floor(s / 2)), block.text, 2)
			return true
		end

		btn.DoClick = function()
			surface.PlaySound("buttons/button15.wav")
			net.Start("nwar_pickteam")
				net.WriteUInt(t, 2)
			net.SendToServer()
		end
	end
end

net.Receive("nwar_start", function()
	pickUntil = net.ReadFloat()
	surface.PlaySound("csgo_round.wav")
	zb.RemoveFade()
	MODE.KillFeed = {}
	-- the round info can land a moment after this message
	timer.Simple(0.2, function()
		if LocalPlayer():Team() ~= TEAM_SPECTATOR then OpenPicker() end
	end)
end)

-- ============================================================================
-- Kill feed (top right)
-- ============================================================================

surface.CreateFont("NWar_FeedName", {font = "Arial", size = math.max(20, ScreenScale(10)), weight = 900, outline = true, extended = true})
surface.CreateFont("NWar_FeedWeapon", {font = "Arial", size = math.max(14, ScreenScale(6)), weight = 900, outline = true, extended = true})
surface.CreateFont("NWar_FeedSmall", {font = "Arial", size = math.max(13, ScreenScale(5.5)), weight = 800, outline = true, extended = true})

MODE.KillFeed = MODE.KillFeed or {}
local FEED_TIME = 7

local function TeamColor(ply)
	local block = IsValid(ply) and MODE.Blocks[ply:Team()]
	return block and block.color or Color(230, 230, 230)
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

local function DrawKillFeed(sw, sh)
	local feed = MODE.KillFeed
	local x = sw - ScreenScale(8)
	local y = ScreenScale(8)

	for i = #feed, 1, -1 do
		if feed[i].time + FEED_TIME < CurTime() then table.remove(feed, i) end
	end

	for _, e in ipairs(feed) do
		local a = math.Clamp((e.time + FEED_TIME - CurTime()) / 1, 0, 1) * 255
		local function C(c) return Color(c.r, c.g, c.b, a) end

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
			draw.SimpleText(line, "NWar_FeedWeapon", wx, wy + (li - 1) * wh, Color(255, 255, 255, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end

		if e.killer then
			draw.SimpleText(e.killer, "NWar_FeedName", wx - ww / 2 - pad, y, C(e.killerCol), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		end

		local rowH = vh
		if e.dist then
			draw.SimpleText(e.dist .. " m", "NWar_FeedSmall", x, y + vh - 2, Color(255, 255, 255, a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
			rowH = rowH + ScreenScale(6)
		end

		y = y + rowH + ScreenScale(4)
	end
end

-- ============================================================================
-- HUD
-- ============================================================================

function MODE:HUDPaint()
	local sw, sh = ScrW(), ScrH()
	local ply = LocalPlayer()

	DrawKillFeed(sw, sh)

	-- killstreak, bottom left
	if ply:Alive() and ply:Team() ~= TEAM_SPECTATOR then
		local s = math.max(3, math.floor(sh / 110))
		PixelText("x" .. ply:GetNWInt("NWarStreak", 0), ScreenScale(10), sh - ScreenScale(10) - 7 * s, s, color_white, 0)
	end

	-- round timer, bottom centre (picking time first, then the round clock)
	local pick = GetGlobalFloat("NWar_PickUntil", 0)
	local start = zb.ROUND_START or CurTime()
	local left
	if pick > CurTime() then
		left = pick - CurTime()
	else
		left = math.max(start + (zb.ROUND_TIME or 420) - CurTime(), 0)
	end
	draw.SimpleText(string.FormattedTime(left, "%02i:%02i"), "ZB_HomicideMedium", sw * 0.5, sh * 0.95, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end
