local hide = {
	["CHudHealth"] = true,
	["CHudBattery"] = true,
	["CHudSecondaryAmmo"] = true,
	["CHudCrosshair"] = true,
	["CHudDamageIndicator"] = true,
	["CHudGeiger"] = true,
	["CHudSquadStatus"] = true,
	["CHudTrain"] = true,
	["CHudZoom"] = true,
	["CHudSuitPower"] = true,
	["CHUDQuickInfo"] = true,
	["CHudHistoryResource"] = true,
}

local gordon_hide = {
	["CHudHealth"] = true,
	["CHudBattery"] = true,
	["CHudSecondaryAmmo"] = true,
	["CHudCrosshair"] = true,
	["CHudSuitPower"] = true,
}

hook.Add("HUDShouldDraw", "homigrad", function(name)
	if not lply then return end
	if hide[name] or lply.PlayerClassName and lply.PlayerClassName == "Gordon" and gordon_hide[name] then
		return false
	end
end)
hook.Add("HUDDrawTargetID", "homigrad", function()
	return false
end)

hook.Add("DrawDeathNotice", "homigrad", function()
	return false
end)

-- the weapon pickup/drop history (cl_pickup_hud.lua, ported from meleecity v1)
-- replaces the old HidePickedStuff suppression

--local hg_coolvetica = ConVarExists("hg_coolvetica") and GetConVar("hg_coolvetica") or CreateClientConVar("hg_coolvetica", "0", true, false, "changes every text to coolvetica because its good", 0, 1)
local hg_font = ConVarExists("hg_font") and GetConVar("hg_font") or CreateClientConVar("hg_font", "Bahnschrift", true, false, "Change UI text font")
local font = function() -- hg_coolvetica:GetBool() and "Coolvetica" or "Bahnschrift"
    local usefont = "Bahnschrift"

    if hg_font:GetString() != "" then
        usefont = hg_font:GetString()
    end

    return usefont
end

--atlaschat.coolvetica
surface.CreateFont("HomigradFont", {
	font = font(),
	size = ScreenScale(10),
	weight = 1100,
	outline = false
})

surface.CreateFont("ScoreboardPlayer", {
	font = font(),
	size = ScreenScale(7),
	weight = 1100,
	outline = false
})

surface.CreateFont("HomigradFontBig", {
	font = font(),
	size = ScreenScale(12),
	weight = 1100,
	outline = false,
	shadow = true
})

surface.CreateFont("HomigradFontMedium", {
	font = font(),
	size = ScreenScale(8),
	weight = 1100,
	outline = false,
})

surface.CreateFont("HomigradFontLarge", {
	font = font(),
	size = ScreenScale(15),
	weight = 1100,
	outline = false
})

surface.CreateFont("HomigradFontGigantoNormous", {
	font = font(),
	size = ScreenScale(25),
	weight = 1100,
	outline = false,
	shadow = false
})

surface.CreateFont("HomigradFontSmall", {
	font = font(),
	size = 17,
	weight = 1100,
	outline = false
})

surface.CreateFont("HomigradFontVSmall", {
	font = font(),
	size = 12,
	weight = 400,
	outline = false
})

local w, h

hook.Add("HUDPaint", "homigrad-dev", function()
	if engine.ActiveGamemode() ~= "sandbox" then return end
	w, h = ScrW(), ScrH()
end)

--draw.SimpleText(lply:Health(),"HomigradFontBig",100,h - 50,white,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
function draw.CirclePart(x, y, radius, seg, parts, pos)
	local cir = {}
	table.insert(cir, {
		x = x,
		y = y,
		u = 0.5,
		v = 0.5
	})

	for i = 0, seg do
		local a = math.rad((i / seg) * -360 / parts - pos * 360 / parts) + math.pi
		table.insert(cir, {
			x = x + math.sin(a) * radius,
			y = y + math.cos(a) * radius,
			u = math.sin(a) / 2 + 0.5,
			v = math.cos(a) / 2 + 0.5
		})
		--draw.DrawText("asd","HomigradFontBig",x + math.sin(a) * radius,y + math.cos(a) * radius)
	end

	--local a = math.rad(0)
	--table.insert(cir, {x = x + math.sin(a) * radius, y = y + math.cos(a) * radius, u = math.sin(a) / 2 + 0.5, v = math.cos(a) / 2 + 0.5})
	render.PushFilterMin(TEXFILTER.ANISOTROPIC)
	surface.DrawPoly(cir)
	render.PopFilterMin()
end

if IsValid(MENUPANELHUYHUY) then
	MENUPANELHUYHUY:Remove()
	MENUPANELHUYHUY = nil
end

hg.radialOptions = hg.radialOptions or {}
local colBlack = Color(0, 0, 0, 152)
local colOption = Color(40, 0, 55, 152)
local colWhite = Color(255, 255, 255, 255)
local colWhiteTransparent = Color(176, 40, 40, 100)
local colTransparent = Color(0, 0, 0, 0)
local matHuy = Material("vgui/white")
local vecXY = Vector(0, 0)
local vecDown = Vector(0, 1)
local isMouseIntersecting = false
local isMouseOnRadial = false
local current_option = 1
local current_option_select = 1
local hook_Run = hook.Run

local incoentCol = Color(128,0,0)
local taitorCol = Color(155,0,0)

local menuPanel

---------------------------------------------------------------------------
-- Fractured radial look: every entry is a torn scrap of dark paper, dealt out from the
-- F in the middle and hanging on a thread. The one you point at is painted over with a
-- pale brush and comes forward, its neighbours make room; the one you pick is struck
-- through in red while the rest is swept back in.
-- Option format is unchanged: { func, text, multi, subOptions, iconMaterial, ... }
---------------------------------------------------------------------------
local function RSX(px) return math.Round(px * ScrW() / 1920) end
local function RSY(px) return math.Round(px * ScrH() / 1080) end

local function CreateRadialFonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight)
		surface.CreateFont(name, { font = face, size = math.max(10, RSY(size)), weight = weight, antialias = true, extended = true })
	end
	mk("FracRad_Label", 24, 500)
	mk("FracRad_LabelL", 32, 500)
	mk("FracRad_LabelS", 19, 500)
	mk("FracRad_Sub", 18, 400)
	mk("FracRad_Name", 40, 500)
	mk("FracRad_Role", 21, 400)
end
CreateRadialFonts()
hook.Add("OnScreenSizeChanged", "FracRadial_Fonts", CreateRadialFonts)

local RADIAL_SIZE = 0.35 -- wheel radius as a fraction of screen height

local RadialEmblem = Material("fractured/radial_center.png", "smooth mips") -- 512x512, cracked F

local function REase(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end
local function REaseBack(x) -- slight overshoot
	x = math.Clamp(x, 0, 1)
	local c = 1.7
	return 1 + (c + 1) * (x - 1) ^ 3 + c * (x - 1) ^ 2
end

local function RRNG(seed)
	local s = seed % 2147483647
	if s <= 0 then s = s + 2147483646 end
	return function(a, b)
		s = (s * 16807) % 2147483647
		local r = (s - 1) / 2147483646
		return a and (a + (b - a) * r) or r
	end
end

-- polar -> screen in the same angle space the selection uses (0 deg = up, clockwise)
local function RPolar(cx, cy, deg, rad)
	local th = math.pi - math.rad(deg)
	return cx + math.sin(th) * rad, cy + math.cos(th) * rad
end

-- surface.DrawPoly wants clockwise points; flips the quad if needed
local quadBuf = { { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 } }
local function RQuad(x1, y1, x2, y2, x3, y3, x4, y4)
	local area = (x2 - x1) * (y3 - y1) - (x3 - x1) * (y2 - y1) + (x3 - x1) * (y4 - y1) - (x4 - x1) * (y3 - y1)
	if area < 0 then x2, y2, x4, y4 = x4, y4, x2, y2 end
	quadBuf[1].x, quadBuf[1].y = x1, y1
	quadBuf[2].x, quadBuf[2].y = x2, y2
	quadBuf[3].x, quadBuf[3].y = x3, y3
	quadBuf[4].x, quadBuf[4].y = x4, y4
	surface.DrawPoly(quadBuf)
end
local RadialBlur = Material("pp/blurscreen")
local RADIAL_BG_BLUR = 2.4 -- slight blur over the whole screen while the radial is open
local RADIAL_CLOSE = 0.26 -- seconds it takes to go away (the cursor is yours again at once)
local function RStatusText()
	if not hg.get_status_message then return "..." end
	local ok, txt = pcall(hg.get_status_message, lply)
	return ok and txt or "..."
end

local colBack = Color(0,0,0)
local surface, draw, hook, IsColor, IsValid, math, input = surface, draw, hook, IsColor, IsValid, math, input
local function CreateRadialMenu(options_arg, bAutoClose)
	local sizeX, sizeY = ScrW(), ScrH()
	hg.radialOptions = {}
	local paining = lply.organism and lply.organism.pain and (lply.organism.pain > 100 or lply.organism.brain > 0.2) or false
	
	if !options_arg then
		local functions = hook.GetTable()["radialOptions"]
		for i, func in SortedPairs(functions) do
			func()
		end
	end

	//hook_Run("radialOptions")
	local options1 = options_arg or hg.radialOptions

	hg.radialOptions = options1
	
	if IsValid(MENUPANELHUYHUY) then
		MENUPANELHUYHUY:Remove()
		MENUPANELHUYHUY = nil
	end

	local scrH, scrW = ScrH(), ScrW()

	MENUPANELHUYHUY = vgui.Create("DPanel")
	menuPanel = MENUPANELHUYHUY
	menuPanel:SetPos(scrW / 2 - sizeX / 2, scrH / 2 - sizeY / 2)
	menuPanel:SetSize(sizeX, sizeY)
	menuPanel:MakePopup()
	menuPanel:SetKeyBoardInputEnabled(false)
	menuPanel:SetAlpha(0)
	menuPanel:AlphaTo(255,0.2)
	menuPanel.bAutoClose = bAutoClose
	if !options_arg then input.SetCursorPos(sizeX / 2, sizeY / 2) end

	function menuPanel:Close()
		if self.closeT then return end
		self.closeT = RealTime() -- the way out is drawn in Paint
		self:SetMouseInputEnabled(false)
		timer.Simple(RADIAL_CLOSE, function()
			if not IsValid(self) then return end
			self:Remove()
			if menuPanel == self then menuPanel = nil end
		end)
	end

	local thinkwait = 0
	if !options_arg then
		menuPanel.Think = function(self)
			if self:GetAlpha() < 255 or self.closeT then return end
			if thinkwait > CurTime() then return end
			thinkwait = CurTime() + 0.25
			table.Empty(hg.radialOptions)
			local functions = hook.GetTable()["radialOptions"]
			
			for i, func in SortedPairs(functions) do
				//if i == "zmeyka_test" then continue end
				func()
			end
		end
	end
	
	local isSub = options_arg ~= nil
	menuPanel.openT = RealTime()
	menuPanel.cards = {}

	local function Typed(txt, k) -- first part of txt for a typing-in effect (utf8 safe)
		if k >= 1 then return txt end
		local len = utf8.len(txt) or #txt
		local n = math.floor(len * k)
		if n <= 0 then return "" end
		local stop = utf8.offset(txt, n + 1)
		return string.sub(txt, 1, (stop or (#txt + 1)) - 1)
	end

	-- hovered label decodes out of gibberish (like the settings menu), keeping spaces/newlines
	local GLYPHS = "!<>-_/[]{}=+*^?#$%&@ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
	function menuPanel:Decode(num, txt, line)
		if line ~= 1 or self.decodeNum ~= num or not self.decodeT then return txt end
		local now = RealTime()
		local prog = (now - self.decodeT) / 0.3
		if prog >= 1 then return txt end
		if self.decodeCache and now < (self.decodeNext or 0) and self.decodeSrc == txt then return self.decodeCache end
		self.decodeNext, self.decodeSrc = now + 0.045, txt
		local len = utf8.len(txt) or #txt
		local keep = math.floor(prog * len)
		local out, i = {}, 0
		for _, code in utf8.codes(txt) do
			i = i + 1
			local ch = utf8.char(code)
			if i <= keep or ch == " " or ch == "\n" then
				out[i] = ch
			else
				local g = math.random(#GLYPHS)
				out[i] = string.sub(GLYPHS, g, g)
			end
		end
		self.decodeCache = table.concat(out)
		return self.decodeCache
	end

	-- the lines of an entry: the first paragraph is its name, what follows ("RMB - Menu")
	-- is a smaller hint. rows = the list of an entry that has several things to pick
	local blocks = {}
	function menuPanel:Block(txt, rows, maxW, small, large)
		local key = rows and txt .. "\1" .. table.concat(rows, "\1") or txt
		local b = blocks[key]
		if b and b.maxW == maxW and b.large == large then return b end
		b = { maxW = maxW, large = large, w = 0, h = 0 }
		blocks[key] = b
		local function Put(text, font, hint, row)
			surface.SetFont(font)
			local tw, th = surface.GetTextSize(text)
			b[#b + 1] = { text = text, font = font, hint = hint, row = row, h = th + (row and RSY(4) or 0), i = #b + 1 }
			b.w, b.h = math.max(b.w, tw), b.h + b[#b].h
		end
		if rows then
			for i, row in ipairs(rows) do Put(tostring(row), "FracRad_LabelS", false, i) end
			return b
		end
		local para = 0
		for _, line in ipairs(string.Explode("\n", txt)) do
			line = string.Trim(line)
			if line ~= "" then
				para = para + 1
				local font = para == 1 and (large and "FracRad_LabelL" or small and "FracRad_LabelS" or "FracRad_Label") or large and "FracRad_LabelS" or "FracRad_Sub"
				surface.SetFont(font)
				-- a long word on a narrow scrap: the smaller letters
				if para == 1 and surface.GetTextSize(line) > maxW then font = large and "FracRad_Label" or "FracRad_LabelS" end
				for _, part in ipairs(hg.Kit.Wrap(line, font, maxW)) do Put(part, font, para > 1) end
			end
		end
		return b
	end

	menuPanel.Paint = function(self, w, h)
		local K = hg.Kit
		if not K then return end
		local now = RealTime()
		local age = now - self.openT
		local closing = self.closeT and math.Clamp((now - self.closeT) / RADIAL_CLOSE, 0, 1) or 0
		local open = REase(age / 0.3) * (1 - closing)
		local dt = math.min(RealFrameTime(), 0.033)
		local cx, cy = w / 2, h / 2

		local mx, my = input.GetCursorPos()
		local x, y = mx - cx, my - cy
		local dist = math.sqrt(x * x + y * y)
		local deg = (180 - math.deg(math.atan2(x, y))) % 360

		local options
		if paining then
			options = { { function() RunConsoleCommand("hg_phrase") end, "" } }
		else
			options = options1
		end
		local n = #options

		-- the game behind goes soft and dark
		surface.SetMaterial(RadialBlur)
		surface.SetDrawColor(255, 255, 255, 255)
		for pass = 1, 2 do
			RadialBlur:SetFloat("$blur", RADIAL_BG_BLUR * open * pass / 2)
			RadialBlur:Recompute()
			render.UpdateScreenEffectTexture()
			surface.DrawTexturedRect(0, 0, w, h)
		end
		surface.SetDrawColor(0, 0, 0, 130 * open)
		surface.DrawRect(0, 0, w, h)
		K.Glow(cx, cy, h * 0.62, h * 0.62, 0, 0, 0, 200 * open)
		if n == 0 then return end

		-- picking: by the direction of the cursor, as always
		local R = scrH * RADIAL_SIZE * (isSub and 0.9 or 1)
		local r0 = R * 0.56
		local part = 360 / n
		isMouseOnRadial = dist <= R * 1.9 and dist > r0 * 0.6
		local hovered
		if isMouseOnRadial and not self.closeT then
			hovered = math.floor(deg / part) % n
			current_option = hovered + 1
		end
		if not self.closeT then self.hoverOption = hovered and options[hovered + 1] or nil end
		if hovered ~= self.hovIdx then
			self.hovIdx = hovered
			if hovered then self.decodeT = now self.decodeNum = hovered end
		end
		local chosen = self.closeT and self.chosen or nil

		-- the whole thing gives a little towards the cursor
		local pull = math.min(dist / R, 1) * RSY(7) / math.max(dist, 1)
		self.offX = LerpFT(0.12, self.offX or 0, x * pull)
		self.offY = LerpFT(0.12, self.offY or 0, y * pull)
		cx, cy = cx + self.offX, cy + self.offY

		local large = n <= 8
		local ry = scrH * (large and 0.25 or 0.275) * (isSub and 0.94 or 1)
		local rx = ry * 1.34
		local boxW = math.Clamp(2 * math.pi * ry / n * 0.98, RSY(112), RSY(290))
		local step = math.min(0.03, 0.26 / n)
		local small = n > 13

		-- where every scrap is this frame
		local cards = self.cards
		for num = 0, n - 1 do
			local it = cards[num]
			if not it then
				local rnd = RRNG(num * 77 + n * 131 + 5)
				it = { s = 0, v = 0, shift = 0, tilt = rnd(-2.6, 2.6), seed = math.floor(rnd(1, 40)) }
				cards[num] = it
			end
			it.option = options[num + 1]
			-- a spring: comes up a touch past its place and settles
			local target = (hovered == num or chosen == num) and 1 or 0
			it.v = it.v + ((target - it.s) * 300 - it.v * 23) * dt
			it.s = it.s + it.v * dt
			-- the neighbours make room
			local want = 0
			if hovered and n > 3 and hovered ~= num then
				local d = (num - hovered + n) % n
				if d > n / 2 then d = d - n end
				if math.abs(d) == 1 then want = d * math.min(part * 0.07, 3) end
			end
			it.shift = LerpFT(0.16, it.shift, want)

			local ap = REaseBack((age - 0.05 - num * step) / 0.42)
			it.fade = math.Clamp((age - 0.04 - num * step) / 0.16, 0, 1)
			local mid = (num + 0.5) * part + it.shift
			local th = math.rad(mid)
			local ray = 1 / math.sqrt((math.sin(th) / rx) ^ 2 + (math.cos(th) / ry) ^ 2)
			local out = ray * (0.25 + 0.75 * ap) + RSY(13) * it.s
			if closing > 0 then
				if chosen == num then
					out = out + RSY(26) * REase(closing)
					it.fade = 1 - math.Clamp((closing - 0.55) / 0.45, 0, 1)
				else
					out = out * (1 - 0.3 * closing * closing) -- the others are swept back in
					it.fade = it.fade * (1 - math.Clamp(closing / 0.6, 0, 1))
				end
			end
			it.mid, it.ap = mid, ap
			it.x, it.y = RPolar(cx, cy, mid, out)
			it.ang = it.tilt * (1 - math.Clamp(it.s, 0, 1)) + (1 - ap) * (num % 2 == 0 and -26 or 26)
			it.scale = (0.82 + 0.18 * ap) * (1 + 0.09 * it.s)
		end

		-- a thread from the middle to every scrap
		local core = scrH * 0.085
		for num = 0, n - 1 do
			local it = cards[num]
			local k = REase((age - 0.02 - num * step) / 0.35) * it.fade
			if k > 0.01 then
				local x1, y1 = RPolar(cx, cy, it.mid, core)
				local x2, y2 = Lerp(k, x1, it.x), Lerp(k, y1, it.y)
				local s = math.Clamp(it.s, 0, 1)
				K.Line(x1, y1, x2, y2, Lerp(s, 1.4, 2.6), Lerp(s, 128, 190), Lerp(s, 122, 40), Lerp(s, 114, 34), Lerp(s, 70, 235) * k)
			end
		end

		local function Card(num)
			local it = cards[num]
			local a = it.fade
			if a <= 0.01 then return end
			local option, s = it.option, math.Clamp(it.s, 0, 1)
			local multi = option[3] and istable(option[4])
			local typed = math.Clamp((age - 0.16 - num * step) / 0.3, 0, 1)

			local txt = option[2] or ""
			if paining then
				local key = math.floor(now / 5)
				if self.statusKey ~= key then self.statusKey, self.statusText = key, RStatusText() end
				txt = self.statusText or ""
			end
			local block = self:Block(txt, multi and option[4] or nil, paining and RSY(420) or boxW - RSY(34), small, large)
			local icon = option[5]
			local iconH = icon and RSY(64) or 0
			local bw = math.max(block.w + RSY(large and 60 or 40), icon and RSY(96) or RSY(84))
			local pad = RSY(large and 18 or 13)
			local bh = block.h + iconH + pad * 2
			local bx, by = it.x - bw / 2, it.y - bh / 2

			K.Tilt(nil, it.x, it.y, it.ang, it.scale)
			K.Plate(bx, by, bw, bh, 246 * a, it.seed)
			if not multi and s > 0.01 then
				K.Stroke(bx - RSY(12), by + RSY(1), bw + RSY(34), bh - RSY(2), s, 224, 219, 208, 255 * a)
			end
			-- picked: a red stroke goes through it
			if chosen == num then
				K.Stroke(bx - RSY(12), by + RSY(1), bw + RSY(34), bh - RSY(2), REase(closing / 0.55), 172, 32, 27, 255 * a)
				s = Lerp(math.Clamp(closing * 3, 0, 1), s, 0)
			end
			local ty = by + pad
			s = math.min(s * 1.7, 1) -- the letters turn dark before the brush is through
			if icon then
				local v = Lerp(s, 214, 20)
				local size = RSY(60) * (1 + 0.08 * s)
				surface.SetMaterial(icon)
				surface.SetDrawColor(v, v * 0.98, v * 0.95, 255 * a)
				surface.DrawTexturedRect(it.x - size / 2, ty + RSY(30) - size / 2, size, size)
				ty = ty + iconH
			end
			local pick
			if multi then
				pick = math.Clamp(math.floor((dist - r0) / ((R - r0) / #option[4])) + 1, 1, #option[4])
				if num == hovered then current_option_select = pick end
			end
			for _, ln in ipairs(block) do
				local v = Lerp(s, ln.hint and 140 or 220, ln.hint and 84 or 20)
				local shown = Typed(ln.text, typed)
				if ln.row then
					-- a list: the row is picked by how far out the cursor is
					local on = num == hovered and pick == ln.row
					it.rows = it.rows or {}
					it.rows[ln.row] = LerpFT(0.25, it.rows[ln.row] or 0, on and 1 or 0)
					local rk = it.rows[ln.row]
					if rk > 0.02 then K.Stroke(bx - RSY(6), ty - RSY(1), bw + RSY(18), ln.h, rk, 224, 219, 208, 255 * a) end
					v = Lerp(rk, 186, 20)
				elseif num == hovered and not ln.hint then
					shown = self:Decode(num, shown, ln.i)
				end
				draw.SimpleText(shown, ln.font, it.x, ty, Color(v, v * 0.985, v * 0.955, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
				ty = ty + ln.h
			end
			K.TiltEnd()
		end
		local top = hovered or chosen
		for num = 0, n - 1 do
			if num ~= top then Card(num) end
		end
		if top and cards[top] and top < n then Card(top) end

		-- the F: pressed onto the middle, leans a little towards what you point at
		local stamp = math.Clamp((age - 0.02) / 0.2, 0, 1)
		if stamp > 0 and not RadialEmblem:IsError() then
			self.needleA = LerpFT(0.16, self.needleA or 0, hovered and 1 or 0)
			if hovered then
				-- a spring as well, it swings round with some weight
				self.needleDeg = self.needleDeg or deg
				self.needleV = (self.needleV or 0) + (math.AngleDifference(deg, self.needleDeg) * 210 - (self.needleV or 0) * 21) * dt
				self.needleDeg = self.needleDeg + self.needleV * dt
			end
			local nx, ny = 0, 0
			if self.needleDeg then nx, ny = RPolar(0, 0, self.needleDeg, 1) end
			local lean = RSY(5) * self.needleA
			local sz = scrH * 0.17 * (1.7 - 0.7 * REase(stamp)) * (1 - closing * 0.25)
			local ang = (1 - REase(stamp)) * 16 + nx * -3 * self.needleA
			local ea = 255 * REase(stamp) * open
			local ex, ey = cx + nx * lean, cy + ny * lean
			K.Glow(ex, ey, sz * 0.75, sz * 0.75, 0, 0, 0, 230 * open)
			render.PushFilterMag(TEXFILTER.ANISOTROPIC)
			render.PushFilterMin(TEXFILTER.ANISOTROPIC)
			surface.SetMaterial(RadialEmblem)
			surface.SetDrawColor(0, 0, 0, ea * 0.7)
			surface.DrawTexturedRectRotated(ex + RSY(3), ey + RSY(4), sz, sz, ang)
			surface.SetDrawColor(226, 222, 213, ea)
			surface.DrawTexturedRectRotated(ex, ey, sz, sz, ang)
			render.PopFilterMin()
			render.PopFilterMag()
			draw.NoTexture()
			-- a small mark going round it with the cursor
			if self.needleDeg and self.needleA > 0.01 then
				local tx, ty = RPolar(cx, cy, self.needleDeg, core * 1.02)
				local l, b = RSY(11), RSY(5)
				surface.SetDrawColor(190, 40, 34, 255 * self.needleA * open)
				RQuad(tx - nx * l * 0.5, ty - ny * l * 0.5, tx - ny * b, ty + nx * b, tx + nx * l, ty + ny * l, tx + ny * b, ty - nx * b)
			end
		end

		-- who you are and what you hold, under the wheel
		if not paining and IsValid(lply) then
			local k = REase((age - 0.12) / 0.4) * (1 - closing)
			local ty = h / 2 + scrH * 0.395 + (1 - k) * RSY(18)
			local name = lply.GetPlayerName and lply:GetPlayerName() or lply:Nick()
			local role = (lply.role and lply.role.name) or ""
			local wep = lply:GetActiveWeapon()
			local held = IsValid(wep) and wep:GetClass() ~= "weapon_hands_sh" and (wep.GetPrintName and wep:GetPrintName() or wep.PrintName) or nil
			local low = role
			if held and held ~= "" then low = (role ~= "" and role .. "   /   " or "") .. "holding " .. language.GetPhrase(held) end
			K.Text(name, "FracRad_Name", w / 2, ty, Color(232, 229, 221, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			K.Stroke(w / 2 - RSY(150), ty + RSY(24), RSY(300), RSY(12), REase((age - 0.2) / 0.5), 172, 32, 27, 220 * k)
			if low ~= "" then
				K.Text(low, "FracRad_Role", w / 2, ty + RSY(52), Color(186, 181, 172, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
		-- side panels that belong with the wheel (traitor info), drawn crisp over its blur
		hook.Run("FracRadialOverlay", open)
	end
end

local function PressRadialMenu(mouseClick)
	local options = hg.radialOptions
	--print(options[current_option][1])
	--[[if lply.organism and lply.organism.pain and lply.organism.pain > 100 then
		hook_Run("RadialMenuPressed")

		if IsValid(menuPanel) then
			menuPanel:Close()
		end

		return
	end--]]

	-- the menu is already closing from an earlier press (e.g. click, then key release): ignore
	if IsValid(menuPanel) and menuPanel.closeT then return end

	hook_Run("RadialMenuPressed")

	-- run the exact option that was under the cursor. The option list is rebuilt
	-- several times a second, so an index could point at a different option by now
	-- (e.g. "Drop Weapon" disappears once the weapon is gone).
	local needed_mouseclick
	if IsValid(menuPanel) and isMouseOnRadial then
		local opt = menuPanel.hoverOption or options[current_option]
		local func = opt and opt[1]
		if isfunction(func) then
			needed_mouseclick = func(mouseClick, current_option_select)
			if IsValid(lply) then -- the scrap being struck
				lply:EmitSound("physics/cardboard/cardboard_box_impact_soft" .. math.random(7) .. ".wav", 60, math.random(120, 135), 0.25, CHAN_STATIC)
			end
		end
	end

	if needed_mouseclick != -1 and IsValid(menuPanel) and mouseClick != (needed_mouseclick or 2) and not menuPanel.bAutoClose then
		menuPanel.chosen = isMouseOnRadial and menuPanel.hovIdx or nil
		menuPanel:Close()
	end
end

hg.CreateRadialMenu = CreateRadialMenu
-- the wheel is open (and not on its way out)
function hg.FracWheelOpen()
	return IsValid(MENUPANELHUYHUY) and not MENUPANELHUYHUY.closeT
end
hg.PressRadialMenu = PressRadialMenu

local firstTime = true
local firstTime2 = true
local firstTime3 = true
local firstTime4 = true
local firstTime5 = true
local firstTime6 = true

-- first time?..

hook.Add("HG_OnOtrub", "resetshit", function(ply)
	if ply == lply then
		hook_Run("RadialMenuPressed")

		if IsValid(menuPanel) then
			menuPanel:Close()
		end
	end
end)

hook.Add( "PlayerBindPress", "PlayerBindPressExample2huy", function( ply, bind, pressed )
	if string.find(bind, "+menu") then

		if (lply.organism and lply.organism.otrub) then
			return (bind == "+menu") or nil
		end

		if (bind == "+menu") then
			if pressed and (!IsValid(MENUPANELHUYHUY) or MENUPANELHUYHUY.closeT) then
				CreateRadialMenu()
			else
				PressRadialMenu(1)
			end
		else
			if lply:IsAdmin() then return end
		end

		return true
	end
end)

hook.Add("Think", "hg-radial-menu", function()
	if (lply.organism and lply.organism.otrub) then

		if IsValid(menuPanel) then
			hook_Run("RadialMenuPressed")
			menuPanel:Close()
		end

		return
	end
	
	if (engine.ActiveGamemode() ~= "sandbox" and input.IsKeyDown(KEY_Q)) or (engine.ActiveGamemode() == "sandbox" and input.IsKeyDown(KEY_C)) then
		if firstTime then
			firstTime = false
			--CreateRadialMenu()
		end

		firstTime4 = true
	else
		if firstTime4 then
			firstTime4 = false
			--PressRadialMenu()
		end

		firstTime = true
	end

	if input.IsMouseDown(MOUSE_LEFT) then
		if firstTime2 then
			firstTime2 = false
			--print("pressed")
		end

		firstTime3 = true
	else
		if firstTime3 then
			firstTime3 = false
			--print("released")
			PressRadialMenu(1)
		end

		firstTime2 = true
	end

	if input.IsMouseDown(MOUSE_RIGHT) then
		if firstTime5 then
			firstTime5 = false
			--print("pressed")
		end

		firstTime6 = true
	else
		if firstTime6 then
			firstTime6 = false
			--print("released")
			PressRadialMenu(2)
		end

		firstTime5 = true
	end
end)

local function dropWeapon()
	RunConsoleCommand("drop")
end

hook.Add("radialOptions", "77", function()
	local organism = lply.organism or {}
	if not organism.otrub and IsValid(lply:GetActiveWeapon()) and lply:GetActiveWeapon():GetClass() ~= "weapon_hands_sh" then
		local tbl = {dropWeapon, "Drop Weapon"}
		hg.radialOptions[#hg.radialOptions + 1] = tbl
	end
end)

local randomGestures = {
	"wave",
	"salute",
	"halt",
	"group",
	"forward",
	"disagree",
	--"agree",
	"becon",
	{"point", function() RunConsoleCommand("hg_hand_gesture", "point") end},
	{"fuck you", function() RunConsoleCommand("hg_hand_gesture", "fuckyou") end},
	{"thumb_up", function() RunConsoleCommand("hg_hand_gesture" , "thumb_up") end},
}

hook.Add("radialOptions", "7", function()
    local ply = LocalPlayer()
    local organism = ply.organism or {}

    if ply:Alive() and not organism.otrub and hg.GetCurrentCharacter(ply) == ply then
        if ply.GetPlayerClass and ply:GetPlayerClass() and ply:GetPlayerClass().CanUseGestures ~= nil and not ply:GetPlayerClass().CanUseGestures then return end
		local tbl = {function(mouseClick)
			if mouseClick == 1 then
				RunConsoleCommand("act", randomGestures[math.random(#randomGestures)])
				if (ply.NextFoley or 0) < CurTime() then
					ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 55)
					ply.NextFoley = CurTime() + 1
				end
			else
				local commands = {}
				-- the ones done with the hands themselves (sh_gestures.lua), a menu for each kind
				for _, kind in ipairs(hg.Gestures and hg.Gestures.MENU or {}) do
					commands[#commands + 1] = { function()
						local list = {}
						for _, name in ipairs(kind[2]) do
							list[#list + 1] = { function() RunConsoleCommand("hg_gesture", name) end, hg.Gestures.LIST[name].title }
						end
						CreateRadialMenu(list)
						return -1 -- (it stays open)
					end, kind[1] }
				end
				commands[#commands + 1] = { function()
				local commands = {}
				for i, str in ipairs(randomGestures) do
					commands[i] = {
						[1] = function()
							if istable(str) then
								str[2]()
							else
								RunConsoleCommand("act", str)
								if (ply.NextFoley or 0) < CurTime() then
									ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 55)
									ply.NextFoley = CurTime() + 1
								end
							end
						end,
						[2] = string.NiceName(istable(str) and str[1] or str)
					}
				end
				CreateRadialMenu(commands)
				return -1
				end, "Whole body" }
				CreateRadialMenu(commands)
			end
		end, "Do Gesture\nRMB - Menu"}
        hg.radialOptions[#hg.radialOptions + 1] = tbl
    end
end)

local font_size = 50
surface.CreateFont("HG_font", {
	font = "Arial",
	extended = false,
	size = font_size,
	weight = 500,
	outline = true
})

local CurTime = CurTime

local vector_one = Vector( 1, 1, 1 )

local function CopyRight( text, font, x, y, color, ang, scale )
	--render.PushFilterMag( TEXFILTER.ANISOTROPIC )
	--render.PushFilterMin( TEXFILTER.ANISOTROPIC )

	local m = Matrix()
	m:Translate( Vector( x, y, 0 ) )
	m:Rotate( Angle( 0, ang, 0 ) )
	m:Scale( vector_one * ( scale or 1 ) )

	surface.SetFont( font )
	local w, h = surface.GetTextSize( text )

	m:Translate( Vector( -(w / 2)-25, -h / 2, 0 ) )

	cam.PushModelMatrix( m, true )
		draw.RoundedBox(5,0,2,w+52,h+2,Color(0,0,0))
		draw.RoundedBox(5,0,2,w+50,h,Color(255,0,0))
		draw.DrawText( text, font, 25, 0, color )	
	cam.PopModelMatrix()

	--render.PopFilterMag()
	--render.PopFilterMin()
end

--hook.Add("HUDPaint","homigrad-copyright",function()
	--local i = 1
	--CopyRight("ЖДИ ДОКС ЖДИ СВАТ","HomigradFontBig",ScrW()/2 +(math.cos(CurTime()*1)*15*i),ScrH()/2+(math.sin(CurTime()*1)*55*i)+15,Color(255,255,255),math.cos(CurTime()*1)*1,2+math.sin(CurTime()*1)*0.5)
--end)

-- the name of whoever you look at: fades and rises in, a thin line opens under it
local nameUI = { a = 0, text = "", at = 0 }
hook.Add("HUDPaint","Identifier",function()
	if not IsValid(lply) or not lply:Alive() or not hg.Tip("names") or (lply.organism and lply.organism.otrub) or lply:GetNetVar("disappearance", nil) then
		nameUI.a, nameUI.ent = 0, nil
		return
	end

	local trace = (hg.HudTrace or hg.eyeTrace)(lply)
	local ent = trace and trace.Hit and trace.Entity
	if not IsValid(ent) or not (ent:IsRagdoll() or ent:IsPlayer()) or ent.PlayerClassName == "sc_infiltrator" or ent:GetNetVar("disappearance", nil) then
		ent = nil
	end

	local ft = FrameTime()
	if ent then
		local name = ent:GetPlayerName() or ""
		if name ~= nameUI.text then nameUI.text, nameUI.at = name, RealTime() end
		if nameUI.a <= 0 then nameUI.at = RealTime() end
		nameUI.ent = ent
		local scr = trace.HitPos:ToScreen()
		local k = nameUI.a <= 0 and 1 or 1 - math.exp(-ft * 16)
		nameUI.x, nameUI.y = Lerp(k, nameUI.x or scr.x, scr.x), Lerp(k, nameUI.y or scr.y, scr.y)
		-- further away, fainter
		nameUI.near = math.Clamp(math.max(math.min(1 - trace.Fraction, 1), 0.1) * 1.5, 0, 1)
		local c = ent:GetPlayerColor()
		-- dark colours are lifted so they can be read
		local lift = math.max(0.45 - math.max(c.x, c.y, c.z), 0)
		nameUI.r, nameUI.g, nameUI.b = math.min(c.x + lift, 1) * 255, math.min(c.y + lift, 1) * 255, math.min(c.z + lift, 1) * 255
	end
	nameUI.a = math.Approach(nameUI.a, ent and 1 or 0, ft * (ent and 7 or 4))
	if nameUI.a <= 0 or nameUI.text == "" or not nameUI.x then return end

	local a = 255 * nameUI.a * (nameUI.near or 1)
	local open = 1 - (1 - math.Clamp((RealTime() - nameUI.at) / 0.35, 0, 1)) ^ 3
	local x, y = math.floor(nameUI.x), math.floor(nameUI.y + ScrH() * (0.028 + 0.008 * (1 - open)))
	surface.SetFont("FracLook_Title")
	local tw, th = surface.GetTextSize(nameUI.text)
	for i = 1, 2 do
		draw.SimpleText(nameUI.text, "FracLook_Title", x + i, y + i, Color(0, 0, 0, a * 0.55), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	end
	draw.SimpleText(nameUI.text, "FracLook_Title", x, y, Color(nameUI.r, nameUI.g, nameUI.b, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	local lw = math.floor((tw + 12) * open)
	surface.SetDrawColor(0, 0, 0, a * 0.5)
	surface.DrawRect(x - math.floor(lw / 2) + 1, y + th + 4, lw, 1)
	surface.SetDrawColor(nameUI.r, nameUI.g, nameUI.b, a * 0.6)
	surface.DrawRect(x - math.floor(lw / 2), y + th + 3, lw, 1)
end)

--sound.PlayURL("https://cdn.discordapp.com/attachments/1254022273661145108/1257385761414582382/pon_pon_016eb317d_1.mp4?ex=66882bbe&is=6686da3e&hm=429f0e4427bdc9d80673d3bfa2eccf48221ae5572ec508fb7699274c2c7041ef&","",function() end)

function scare()
	-- hook.Add("RenderScreenspaceEffects","Scare",function()
		-- for i = 1, 5 do
		-- CopyRight("Плывиски","HomigradFontBig",ScrW()/2 +(math.cos(CurTime()*1)*15*i),ScrH()/2+(math.sin(CurTime()*1)*55*i)+15,Color(255,255,255),math.cos(CurTime()*1)*1,2+math.sin(CurTime()*1)*0.5)
		-- end
	-- end)
	-- for i = 1, 15 do
		-- sound.PlayURL("https://cdn.discordapp.com/attachments/1254022273661145108/1257385761414582382/pon_pon_016eb317d_1.mp4?ex=66882bbe&is=6686da3e&hm=429f0e4427bdc9d80673d3bfa2eccf48221ae5572ec508fb7699274c2c7041ef&","",function() end)
	-- end
end

local hint
local hg_hints = ConVarExists("hg_hints") and GetConVar("hg_hints") or CreateClientConVar("hg_hints", "1", true, false, "Toggle UI hints")

local HintBackgroundColor = Color( 0, 0, 0, 200 )

hook.Add("HUDPaint","EntHints",function()
	if not hg.Tip("items") then return end
	if lply.organism and lply.organism.otrub then return end
	if !lply:Alive() then return end
	
	local trace = (hg.HudTrace or hg.eyeTrace)(lply)

	if not trace then return end

	-- grounded weapons get their own info box (cl_frac_weapon_callout.lua)
	local own = hg.WeaponCalloutActive and hg.WeaponCalloutActive(trace.Entity)
	HintBackgroundColor.a = LerpFT(0.1, HintBackgroundColor.a, (not own and IsValid(trace.Entity) and trace.Entity.HudHintMarkup) and 200 or 0)

	hg.BasicHudHint(trace.Entity, trace, hint)
end)

-- fractured: a weapon you haven't discovered doesn't give its name away on the
-- floor: "Undiscovered" + how to learn it (inspect, or pick it up)
local undiscoveredHint = {}
local function UndiscoveredMarkup(ent)
	local class = ent:GetClass()
	local inspect = hg.IsInspectable and hg.IsInspectable(class)
	local key = class .. (inspect and "+i" or "")
	local m = undiscoveredHint[key]
	if m then return m end
	local how = inspect and "Inspect to learn more" or "Pick it up to learn more"
	m = markup.Parse("<font=ZCity_Tiny>Undiscovered</font>\n<font=ZCity_SuperTiny><colour=125,125,125>" .. how
		.. (isstring(ent.HowToUseInstructions) and ("\n" .. ent.HowToUseInstructions) or "") .. "</colour></font>", 450)
	undiscoveredHint[key] = m
	return m
end

function hg.BasicHudHint(ent, trace)
	local m = IsValid(ent) and ent.HudHintMarkup
	if m and hg.WeaponCalloutActive and hg.WeaponCalloutActive(ent) then m = nil end
	if m and ent:IsWeapon() and hg.IsDiscovered and not hg.IsDiscovered(ent:GetClass()) then
		m = UndiscoveredMarkup(ent)
	end
	hint = m or hint

	if not hint then return end

	local x, y = trace.HitPos:ToScreen().x, trace.HitPos:ToScreen().y
	y = y + 145 + -45

	-- Fractured hint: a dark torn scrap
	local f = HintBackgroundColor.a / 200
	hg.Kit.Plate(x - hint:GetWidth() / 2 - 20, y - 16, hint:GetWidth() + 40, hint:GetHeight() + 32, 255 * f, 4)
	hint:Draw(x, y, TEXT_ALIGN_CENTER, nil, 175 * (HintBackgroundColor.a / 200), TEXT_ALIGN_CENTER)

	if ent.AdditionalInfoFunc then
		local str = ent.AdditionalInfoFunc()

		local w, h = surface.GetTextSize(str)
		surface.SetFont("ZCity_Tiny")
		surface.SetTextColor(color_white)
		surface.SetTextPos(x - w * 0.5, y + hint:GetHeight() + h)
		surface.DrawText(str)
	end
end

local leg = Material("zbattle/medical/broken_bone.png", "")

local white = Color(255, 255, 255, 255)
local bkg = Color(43, 30, 30)
hook.Add("HUDPaint","afflictionlist",function()
	--[[if lply.organism and lply.organism.otrub then return end
	if !lply:Alive() then return end
	
	local org = lply.organism

	if org.lleg >= 0.99 then
		local w, h = 200, 200

		local ent = hg.GetCurrentCharacter(lply)
		local lkp = ent:LookupBone("ValveBiped.Bip01_R_Thigh")
		local matrix = ent:GetBoneMatrix(lkp)

		if matrix then
			local pos = matrix:GetTranslation() + matrix:GetForward() * ent:BoneLength(lkp + 1) * 0.5
			local scrpos = pos:ToScreen()

			surface.SetMaterial(leg)
			surface.SetDrawColor(white)
			--surface.DrawRect(sw / 2 - w / 2, sh / 2 - h / 2, w, h)
			surface.SetDrawColor(white)
			surface.DrawTexturedRect(scrpos.x - w / 2, scrpos.y - h / 2, w, h)
		end
	end--]]
end)

-- Now playable :steamhappy:
-- No. fuc kyouy
if game.SinglePlayer() then
	hook.Add("HUDPaint","Exit the singleplayer",function()
		draw.SimpleText("Z-City is not meant to be played in singleplayer, in map selection menu change SINGLEPLAYER (green button top right corner) to 2 players or any.", "HomigradFontMedium", ScrW() / 2,ScrH() / 2, nil, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("A lot of stuff won't work and we won't provide any fixes to singleplayer EVER", "HomigradFontMedium", ScrW() / 2,ScrH() * 7 / 12, nil,TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end)
end
