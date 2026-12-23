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
-- Fractured radial look: black / white, jagged cracked slices around the
-- cracked F emblem (materials/fractured/radial_center.png). Everything animates:
-- slices fly in staggered, cracks draw themselves, the emblem spins in, the
-- hovered slice pops out white with a shake, the outer ring turns slowly.
-- Option format is unchanged: { func, text, multi, subOptions, iconMaterial, ... }
---------------------------------------------------------------------------

local function RSX(px) return math.Round(px * ScrW() / 1920) end
local function RSY(px) return math.Round(px * ScrH() / 1080) end

local function CreateRadialFonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight)
		surface.CreateFont(name, { font = face, size = math.max(10, RSY(size)), weight = weight, antialias = true, extended = true })
	end
	mk("FracRad_Label", 20, 500)
	mk("FracRad_Sub", 18, 500)
	mk("FracRad_Centre", 17, 400)
	mk("FracRad_Name", 40, 500)
	mk("FracRad_Role", 20, 400)
end
CreateRadialFonts()
hook.Add("OnScreenSizeChanged", "FracRadial_Fonts", CreateRadialFonts)

local RADIAL_SIZE = 0.35 -- wheel radius as a fraction of screen height
local RADIAL_SPIN = 22  -- idle spin speed (degrees per second)
local RADIAL_LEAN = 0.35 -- how far the wheel turns towards the cursor when picking (0..1)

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
-- same, with screen-space UVs so a screen texture (the blur) is cut to this shape
local function RQuadUV(x1, y1, x2, y2, x3, y3, x4, y4)
	local area = (x2 - x1) * (y3 - y1) - (x3 - x1) * (y2 - y1) + (x3 - x1) * (y4 - y1) - (x4 - x1) * (y3 - y1)
	if area < 0 then x2, y2, x4, y4 = x4, y4, x2, y2 end
	local sw, sh = ScrW(), ScrH()
	quadBuf[1].x, quadBuf[1].y, quadBuf[1].u, quadBuf[1].v = x1, y1, x1 / sw, y1 / sh
	quadBuf[2].x, quadBuf[2].y, quadBuf[2].u, quadBuf[2].v = x2, y2, x2 / sw, y2 / sh
	quadBuf[3].x, quadBuf[3].y, quadBuf[3].u, quadBuf[3].v = x3, y3, x3 / sw, y3 / sh
	quadBuf[4].x, quadBuf[4].y, quadBuf[4].u, quadBuf[4].v = x4, y4, x4 / sw, y4 / sh
	surface.DrawPoly(quadBuf)
end
local RadialBlur = Material("pp/blurscreen")
local RADIAL_BLUR = 5 -- frosted glass strength behind the wheel
local RADIAL_BG_BLUR = 1.6 -- slight blur over the whole screen while the radial is open

local triBuf = { { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 } }
local function RTri(x1, y1, x2, y2, x3, y3)
	if (x2 - x1) * (y3 - y1) - (x3 - x1) * (y2 - y1) < 0 then x2, y2, x3, y3 = x3, y3, x2, y2 end
	triBuf[1].x, triBuf[1].y = x1, y1
	triBuf[2].x, triBuf[2].y = x2, y2
	triBuf[3].x, triBuf[3].y = x3, y3
	surface.DrawPoly(triBuf)
end

-- Geometry for `n` slices, in polar units (deg, fraction of ring width).
-- Slices share their boundary columns, so the ring is one joined disc; the
-- edge noise runs around the whole circle so neighbours meet exactly.
local RadialGeoCache = {}
local function RadialGeometry(n)
	if RadialGeoCache[n] then return RadialGeoCache[n] end
	local geo = { slices = {}, rim = {} }
	local part = 360 / n
	local steps = math.max(4, math.ceil(part / 3))
	local total = n * steps

	-- one ring of edge noise shared by every slice (gently uneven, not spiky)
	local rnd = RRNG(n * 131 + 7)
	local ring = {}
	for k = 0, total - 1 do
		ring[k] = {
			ji = rnd(-0.012, 0.012),
			jo = rnd(-0.016, 0.016),
			ph = rnd(0, math.pi * 2),
		}
	end

	for num = 0, n - 1 do
		local a0, a1 = num * part, (num + 1) * part
		local cols = {}
		for j = 0, steps do
			local e = ring[(num * steps + j) % total]
			local a = Lerp(j / steps, a0, a1)
			cols[j + 1] = { ai = a, ao = a, ji = e.ji, jo = e.jo, ph = e.ph }
		end
		-- cracks across the slice: random walks from one edge inward
		local srnd = RRNG(n * 131 + num * 17 + 11)
		local cracks = {}
		for c = 1, math.floor(srnd(2, 4)) do
			local fromOuter = srnd() < 0.6
			local a = srnd(a0 + 2, a1 - 2)
			local f = fromOuter and 1 or 0
			local pts = { { a, f } }
			local dir = fromOuter and -1 or 1
			for s = 1, math.floor(srnd(2, 5)) do
				a = math.Clamp(a + srnd(-part * 0.08, part * 0.08), a0 + 1, a1 - 1)
				f = math.Clamp(f + dir * srnd(0.08, 0.2), 0, 1)
				pts[#pts + 1] = { a, f }
			end
			cracks[c] = pts
		end
		geo.slices[num + 1] = { a0 = a0, a1 = a1, mid = (a0 + a1) / 2, cols = cols, cracks = cracks }
	end

	-- emblem disc rim: nearly round, slightly rough
	local rrnd = RRNG(n * 7 + 3)
	for k = 0, 71 do geo.rim[k + 1] = { k / 72 * 360, rrnd(0.975, 1.025) } end

	-- scratch lines across the gap between the emblem and the ring, like the
	-- settings menu's background lines: one along every seam plus a few loose ones
	local lrnd = RRNG(n * 53 + 19)
	geo.links = {}
	local function Link(a)
		local pts = { { a, 0 } }
		local segs = math.floor(lrnd(2, 4))
		for s = 1, segs do
			a = a + lrnd(-3, 3)
			pts[#pts + 1] = { a, s / segs }
		end
		geo.links[#geo.links + 1] = {
			pts = pts,
			a = math.floor(lrnd(30, 70)),
			ph = lrnd(0, math.pi * 2),
			sp = lrnd(0.6, 1.4),
			delay = lrnd(0.1, 0.5),
		}
	end
	for num = 0, n - 1 do Link(num * part + lrnd(-1, 1)) end
	for k = 1, math.max(6, n * 2) do Link(lrnd(0, 360)) end

	RadialGeoCache[n] = geo
	return geo
end
local function RCrackLine(cx, cy, pts, r0, rw, prog, aoff)
	local total = prog * (#pts - 1)
	for s = 1, #pts - 1 do
		if total <= s - 1 then break end
		local frac = math.min(1, total - (s - 1))
		local p, q = pts[s], pts[s + 1]
		local x1, y1 = RPolar(cx, cy, p[1] + aoff, r0 + p[2] * rw)
		local x2, y2 = RPolar(cx, cy, q[1] + aoff, r0 + q[2] * rw)
		surface.DrawLine(x1, y1, x1 + (x2 - x1) * frac, y1 + (y2 - y1) * frac)
	end
end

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
		if not IsValid(menuPanel) then return end
		menuPanel.closeT = menuPanel.closeT or RealTime() -- shrink-out animation in Paint
		menuPanel:AlphaTo(0,0.15,0,function()
			if IsValid(menuPanel) then
				menuPanel:Remove()
				menuPanel = nil
			end
		end)
	end

	local thinkwait = 0
	if !options_arg then
		menuPanel.Think = function()
			if menuPanel:GetAlpha() < 255 then return end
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
	menuPanel.sel = {}
	menuPanel.shake = {}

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
	function menuPanel:Decode(num, txt)
		if self.decodeNum ~= num or not self.decodeT then return txt end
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

	menuPanel.Paint = function(self, w, h)
		local now = RealTime()
		local age = now - self.openT
		local closing = self.closeT and math.Clamp((now - self.closeT) / 0.14, 0, 1) or 0
		local open = REase(age / 0.3) * (1 - closing)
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

		if RADIAL_BG_BLUR > 0 then
			surface.SetMaterial(RadialBlur)
			surface.SetDrawColor(255, 255, 255, 255)
			for pass = 1, 2 do
				RadialBlur:SetFloat("$blur", RADIAL_BG_BLUR * open * pass / 2)
				RadialBlur:Recompute()
				render.UpdateScreenEffectTexture()
				surface.DrawTexturedRect(0, 0, w, h)
			end
			draw.NoTexture()
		end
		surface.SetDrawColor(0, 0, 0, 120 * open)
		surface.DrawRect(0, 0, w, h)
		if n == 0 then return end

		local geo = RadialGeometry(n)
		local grow = 0.7 + 0.3 * REaseBack(age / 0.45)
		local R = scrH * (isSub and RADIAL_SIZE * 0.9 or RADIAL_SIZE) * grow * (1 - closing * 0.12)
		local r0 = R * 0.56 -- options sit on a ring; the middle stays open around the emblem
		local rw = R - r0
		local part = 360 / n

		-- the wheel turns: it spins slowly while the cursor rests on the emblem, and
		-- leans towards the cursor while an option is picked
		self.rot = self.rot or 0
		local dt = math.min(RealFrameTime(), 0.05)

		isMouseOnRadial = dist <= R * 1.15 and dist > r0 * 0.6
		local hovered
		if isMouseOnRadial then
			hovered = math.floor(((deg - self.rot) % 360) / part) % n
			current_option = hovered + 1
		end
		self.hoverOption = hovered and options[hovered + 1] or nil

		-- one continuous angle driven by a damped spring: no per-option target, so
		-- moving onto a new option never snaps or restarts the turn. While picking,
		-- the wheel follows the cursor's accumulated (unwrapped) movement; when idle
		-- its speed eases back into the slow spin, keeping its momentum.
		self.rotV = self.rotV or RADIAL_SPIN
		local accel
		if hovered then
			if not self.leanBase then
				self.leanBase, self.leanAcc, self.leanLast = self.rot, 0, deg
			end
			self.leanAcc = self.leanAcc + math.AngleDifference(deg, self.leanLast)
			self.leanLast = deg
			local target = self.leanBase + self.leanAcc * RADIAL_LEAN
			local err = math.AngleDifference(target, self.rot)
			accel = err * 70 - self.rotV * 16 -- critically damped, settles without wobble
		else
			self.leanBase = nil
			accel = (RADIAL_SPIN - self.rotV) * 1.8
		end
		self.rotV = self.rotV + accel * dt
		self.rot = (self.rot + self.rotV * dt) % 360
		local wheel = self.rot
		if hovered ~= self.hovIdx then
			self.hovIdx = hovered
			if hovered then self.glitchT = now self.decodeT = now self.decodeNum = hovered end
		end

		-- every piece's corner points for this frame (pieces stay together; only the
		-- opening fly-in moves them apart)
		local pieces = {}
		for num = 0, n - 1 do
			local sl = geo.slices[num + 1]
			local isHov = hovered == num
			local s = LerpFT(0.2, self.sel[num] or 0, isHov and 1 or 0)
			self.sel[num] = s
			local delay = num * 0.035
			local ap = REaseBack((age - 0.04 - delay) / 0.42)
			local fade = math.Clamp((age - delay) / 0.18, 0, 1) * open
			local rot = (1 - ap) * -14 + wheel
			local ox, oy = RPolar(0, 0, sl.mid + rot, (1 - ap) * R * 0.22)
			local scx, scy = cx + ox, cy + oy
			local I, O = {}, {}
			for j, c in ipairs(sl.cols) do
				local breathe = math.sin(now * 1.4 + c.ph) * 0.004 * R
				local ri = r0 * (1 + c.ji) + breathe
				local ro = r0 + rw * (1 + c.jo) - breathe
				local ix, iy = RPolar(scx, scy, c.ai + rot, ri)
				local px, py = RPolar(scx, scy, c.ao + rot, ro)
				I[j] = { ix, iy, ri, c.ai + rot }
				O[j] = { px, py, ro, c.ao + rot }
			end
			pieces[num] = { sl = sl, s = s, fade = fade, rot = rot, scx = scx, scy = scy, I = I, O = O, delay = delay }
		end

		-- point at fraction f between the inner and outer edge of column j
		local function Mid(pc, j, f)
			local I, O = pc.I[j], pc.O[j]
			return RPolar(pc.scx, pc.scy, Lerp(f, I[4], O[4]), Lerp(f, I[3], O[3]))
		end
		local function Band(pc, f0, f1)
			for j = 1, #pc.I - 1 do
				local x1, y1 = Mid(pc, j, f0)
				local x2, y2 = Mid(pc, j, f1)
				local x3, y3 = Mid(pc, j + 1, f1)
				local x4, y4 = Mid(pc, j + 1, f0)
				RQuad(x1, y1, x2, y2, x3, y3, x4, y4)
			end
		end

		-- soft shadow around the wheel
		for k = 1, 5 do
			local f0, f1 = 1 + (k - 1) * 0.012, 1 + k * 0.012
			surface.SetDrawColor(0, 0, 0, 70 * (1 - (k - 1) / 5) * open)
			for num = 0, n - 1 do
				local pc = pieces[num]
				if pc.fade > 0.01 then
					for j = 1, #pc.O - 1 do
						local a, b = pc.O[j], pc.O[j + 1]
						local x1, y1 = RPolar(pc.scx, pc.scy, a[4], a[3] * f0)
						local x2, y2 = RPolar(pc.scx, pc.scy, a[4], a[3] * f1)
						local x3, y3 = RPolar(pc.scx, pc.scy, b[4], b[3] * f1)
						local x4, y4 = RPolar(pc.scx, pc.scy, b[4], b[3] * f0)
						RQuad(x1, y1, x2, y2, x3, y3, x4, y4)
					end
				end
			end
		end

		-- frosted glass: the blurred game, cut to the pieces
		if RADIAL_BLUR > 0 then
			surface.SetMaterial(RadialBlur)
			surface.SetDrawColor(255, 255, 255, 255 * open)
			for pass = 1, 3 do
				RadialBlur:SetFloat("$blur", RADIAL_BLUR * pass / 3)
				RadialBlur:Recompute()
				render.UpdateScreenEffectTexture()
				for num = 0, n - 1 do
					local pc = pieces[num]
					if pc.fade > 0.01 then
						for j = 1, #pc.I - 1 do
							local I, O = pc.I, pc.O
							RQuadUV(I[j][1], I[j][2], O[j][1], O[j][2], O[j + 1][1], O[j + 1][2], I[j + 1][1], I[j + 1][2])
						end
					end
				end
			end
		end
		draw.NoTexture()

		for num = 0, n - 1 do
			local pc = pieces[num]
			local option = options[num + 1]
			local s, fade, rot, scx, scy, I, O = pc.s, pc.fade, pc.rot, pc.scx, pc.scy, pc.I, pc.O
			if fade > 0.01 then
				-- smoked glass tint: darker towards the middle
				local tint = { 205, 185, 165, 150 }
				for b = 1, 4 do
					surface.SetDrawColor(4, 4, 4, tint[b] * fade)
					Band(pc, (b - 1) / 4, b / 4)
				end

				local multi = option[3] and istable(option[4])
				local count = multi and #option[4] or 0
				local selPart
				if multi then
					selPart = math.Clamp(math.floor((dist - r0) / (rw / count)) + 1, 1, count)
					if num == hovered then current_option_select = selPart end
				end

				-- hover: the piece fills white (like the settings rows), brightest at the
				-- outer edge, with a faint sheen sweeping outwards
				if s > 0.01 then
					if multi then
						surface.SetDrawColor(238, 238, 238, 235 * s * fade)
						Band(pc, (selPart - 1) / count, selPart / count)
					else
						local shade = { 212, 224, 234, 242 }
						for b = 1, 4 do
							surface.SetDrawColor(shade[b], shade[b], shade[b], 240 * s * fade)
							Band(pc, (b - 1) / 4, b / 4)
						end
						local sp = (now * 0.5) % 1.5 - 0.25
						local f0, f1 = math.Clamp(sp, 0, 1), math.Clamp(sp + 0.1, 0, 1)
						if f1 > f0 then
							surface.SetDrawColor(255, 255, 255, 110 * s * fade)
							Band(pc, f0, f1)
						end
					end
				end

				-- hairline fractures: a light line with a dark twin, like real cracked glass
				local cp = REase((age - 0.22 - pc.delay) / 0.5)
				local hs = multi and 0 or s
				surface.SetDrawColor(0, 0, 0, Lerp(hs, 120, 170) * fade)
				for _, pts in ipairs(pc.sl.cracks) do RCrackLine(scx + 1, scy + 1, pts, r0, rw, cp, rot) end
				surface.SetDrawColor(235, 235, 235, Lerp(hs, 34, 0) * fade)
				for _, pts in ipairs(pc.sl.cracks) do RCrackLine(scx, scy, pts, r0, rw, cp, rot) end

				-- edges: dark seam between pieces with a faint highlight beside it
				local first, last = 1, #I
				surface.SetDrawColor(0, 0, 0, 200 * fade)
				surface.DrawLine(I[first][1], I[first][2], O[first][1], O[first][2])
				surface.SetDrawColor(255, 255, 255, 22 * fade)
				local hx, hy = RPolar(0, 0, I[first][4] + 90, 1)
				surface.DrawLine(I[first][1] + hx, I[first][2] + hy, O[first][1] + hx, O[first][2] + hy)
				-- outer rim catches the light, brighter on the hovered piece
				surface.SetDrawColor(235, 235, 235, Lerp(s, 45, 170) * fade)
				for j = 1, #O - 1 do surface.DrawLine(O[j][1], O[j][2], O[j + 1][1], O[j + 1][2]) end
				surface.SetDrawColor(0, 0, 0, 160 * fade)
				for j = 1, #I - 1 do surface.DrawLine(I[j][1], I[j][2], I[j + 1][1], I[j + 1][2]) end

				-- label / icon
				local typed = math.Clamp((age - 0.18 - pc.delay) / 0.35, 0, 1)
				local mid = pc.sl.mid + rot
				if multi then
					for i, opt in ipairs(option[4]) do
						local txt = paining and "" or string.upper(tostring(opt))
						local lx, ly = RPolar(scx, scy, mid, r0 + rw * ((i - 0.5) / count))
						local on = num == hovered and selPart == i
						local tc = on and 18 or 165
						surface.SetFont("FracRad_Sub")
						local _, th = surface.GetTextSize(txt ~= "" and txt or " ")
						if not on then draw.DrawText(Typed(txt, typed), "FracRad_Sub", lx + 1, ly - th / 2 + 1, Color(0, 0, 0, 220 * fade), TEXT_ALIGN_CENTER) end
						draw.DrawText(Typed(txt, typed), "FracRad_Sub", lx, ly - th / 2, Color(tc, tc, tc, 255 * fade), TEXT_ALIGN_CENTER)
					end
				elseif option[5] then
					local lx, ly = RPolar(scx, scy, mid, r0 + rw * 0.58)
					local ic = Lerp(s, 170, 15)
					local sz = RSY(78)
					surface.SetMaterial(option[5])
					surface.SetDrawColor(ic, ic, ic, 255 * fade)
					surface.DrawTexturedRect(lx - sz / 2, ly - sz / 2, sz, sz)
					draw.NoTexture()
				else
					local txt = string.upper(option[2] or "")
					if paining then
						local key = math.floor(now / 5)
						if self.statusKey ~= key then self.statusKey, self.statusText = key, RStatusText() end
						txt = self.statusText or ""
					end
					local lx, ly = RPolar(scx, scy, mid, r0 + rw * 0.5)
					local tc = Lerp(s, 170, 15)
					surface.SetFont("FracRad_Label")
					local _, th = surface.GetTextSize(txt ~= "" and txt or " ")
					local shown = Typed(txt, typed)
					if num == hovered then shown = self:Decode(num, shown) end
					if s < 0.5 then draw.DrawText(shown, "FracRad_Label", lx + 1, ly - th / 2 + 1, Color(0, 0, 0, 220 * fade * (1 - s * 2)), TEXT_ALIGN_CENTER) end
					draw.DrawText(shown, "FracRad_Label", lx, ly - th / 2, Color(tc, tc, tc, 255 * fade), TEXT_ALIGN_CENTER)
				end
				draw.NoTexture()
			end
		end

		-- scratch lines joining the emblem to the ring: draw in on open, sway and
		-- flicker, and catch the light near the cursor (like the settings menu)
		do
			local rIn, rOut = R * 0.12, r0 + R * 0.01 -- start behind the F
			local glowR = R * 0.5
			for _, ln in ipairs(geo.links) do
				local prog = REase((age - ln.delay) / 0.6)
				if prog > 0 then
					local alpha = ln.a * (0.7 + 0.3 * math.sin(now * ln.sp * 2.5 + ln.ph)) * open
					local sway = math.sin(now * ln.sp + ln.ph) * 1.2
					local pts = ln.pts
					local total = prog * (#pts - 1)
					for s = 1, #pts - 1 do
						if total <= s - 1 then break end
						local frac = math.min(1, total - (s - 1))
						local p, q = pts[s], pts[s + 1]
						local x1, y1 = RPolar(cx, cy, p[1] + wheel + sway, Lerp(p[2], rIn, rOut))
						local x2, y2 = RPolar(cx, cy, q[1] + wheel + sway, Lerp(q[2], rIn, rOut))
						x2, y2 = x1 + (x2 - x1) * frac, y1 + (y2 - y1) * frac
						local a = alpha
						local d = math.sqrt((x1 - mx) ^ 2 + (y1 - my) ^ 2)
						if d < glowR then a = math.min(255, a + (1 - d / glowR) ^ 2 * 120 * open) end
						surface.SetDrawColor(205, 205, 205, a)
						surface.DrawLine(x1, y1, x2, y2)
					end
				end
			end
		end

		-- needle: a thin line from the emblem to the ring, pointing at the cursor
		self.needleA = LerpFT(0.15, self.needleA or 0, hovered and 1 or 0)
		if self.needleA > 0.01 then
			self.needleDeg = self.needleDeg and (self.needleDeg + math.AngleDifference(deg, self.needleDeg) * math.min(1, dt * 18)) or deg
			local nd = self.needleDeg
			local a = self.needleA * open
			local x1, y1 = RPolar(cx, cy, nd, R * 0.4)
			local x2, y2 = RPolar(cx, cy, nd, r0 - R * 0.02)
			surface.SetDrawColor(235, 235, 235, 120 * a)
			surface.DrawLine(x1, y1, x2, y2)
			-- small diamond tip on the ring
			local tx, ty = RPolar(cx, cy, nd, r0 - R * 0.035)
			local ax, ay = RPolar(0, 0, nd, R * 0.022)
			local bx, by = RPolar(0, 0, nd + 90, R * 0.012)
			surface.SetDrawColor(240, 240, 240, 230 * a)
			RQuad(tx - ax, ty - ay, tx + bx, ty + by, tx + ax, ty + ay, tx - bx, ty - by)
		end

		-- the F sits straight on the glass, no disc: the cracks run out from behind it
		-- like it's the point of impact
		local ep = REaseBack((age - 0.08) / 0.4)
		if ep > 0 then
			local rc = R * 0.36 * ep * (1 - closing * 0.3)
			-- the emblem: spins in, bobs gently, flickers when the selection changes
			if not RadialEmblem:IsError() then
				local sz = rc * 1.45
				local ang = (1 - math.Clamp(ep, 0, 1)) * -120 + math.sin(now * 1.3) * 2
				local bob = math.sin(now * 2.1) * rc * 0.02
				local gl = self.glitchT and math.max(0, 1 - (now - self.glitchT) / 0.2) or 0
				render.PushFilterMag(TEXFILTER.ANISOTROPIC)
				render.PushFilterMin(TEXFILTER.ANISOTROPIC)
				surface.SetMaterial(RadialEmblem)
				-- soft dark halo cut from the F's own shape (keeps it readable, no circle)
				local halo = RSX(5)
				for k = 0, 7 do
					local hx, hy = math.cos(k / 8 * math.pi * 2) * halo, math.sin(k / 8 * math.pi * 2) * halo
					surface.SetDrawColor(0, 0, 0, 45 * open)
					surface.DrawTexturedRectRotated(cx + hx, cy + bob + hy, sz, sz, ang)
				end
				surface.SetDrawColor(0, 0, 0, 150 * open) -- drop shadow
				surface.DrawTexturedRectRotated(cx + 2, cy + bob + 3, sz, sz, ang)
				if gl > 0 then
					local off = RSX(4) * gl
					surface.SetDrawColor(255, 255, 255, 60 * gl * open)
					surface.DrawTexturedRectRotated(cx - off, cy + bob, sz, sz, ang)
					surface.DrawTexturedRectRotated(cx + off, cy + bob, sz, sz, ang)
				end
				surface.SetDrawColor(225, 225, 225, 255 * open)
				surface.DrawTexturedRectRotated(cx, cy + bob, sz, sz, ang)
				render.PopFilterMin()
				render.PopFilterMag()
				draw.NoTexture()
			end
		end
		-- name / role, centred under the wheel
		if not paining and IsValid(lply) then
			local ty = cy + R * 1.04 + RSY(30) + (1 - open) * RSY(20)
			local name = lply.GetPlayerName and lply:GetPlayerName() or lply:Nick()
			local role = (lply.role and lply.role.name) or ""
			draw.SimpleText(name, "FracRad_Name", cx + 2, ty + 2, Color(0, 0, 0, 200 * open), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(name, "FracRad_Name", cx, ty, Color(240, 240, 240, 255 * open), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			local lw = math.Round(RSX(240) * REase((age - 0.1) / 0.5))
			surface.SetDrawColor(225, 225, 225, 150 * open)
			surface.DrawRect(cx - lw / 2, ty + RSY(30), lw, 1)
			if role ~= "" then
				draw.SimpleText(string.upper(role), "FracRad_Role", cx + 2, ty + RSY(56) + 2, Color(0, 0, 0, 200 * open), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				draw.SimpleText(string.upper(role), "FracRad_Role", cx, ty + RSY(56), Color(175, 175, 175, 255 * open), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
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
			if IsValid(lply) then -- quiet glass crack on click
				lply:EmitSound("physics/glass/glass_impact_bullet" .. math.random(4) .. ".wav", 60, math.random(125, 145), 0.12, CHAN_STATIC)
			end
		end
	end

	if needed_mouseclick != -1 and IsValid(menuPanel) and mouseClick != (needed_mouseclick or 2) and not menuPanel.bAutoClose then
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
			if pressed and !IsValid(MENUPANELHUYHUY) then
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
	if not IsValid(lply) or not lply:Alive() or (lply.organism and lply.organism.otrub) or lply:GetNetVar("disappearance", nil) then
		nameUI.a, nameUI.ent = 0, nil
		return
	end

	local trace = hg.eyeTrace(lply)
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
	if not hg_hints:GetBool() then return end 
	if lply.organism and lply.organism.otrub then return end
	if !lply:Alive() then return end
	
	local trace = hg.eyeTrace(lply)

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

	-- Fractured hint plate: dark glass, hairline, small light accent on the left
	local f = HintBackgroundColor.a / 200
	local bx, by = x - hint:GetWidth() / 2 - 8, y - 5
	local bw, bh = hint:GetWidth() + 16, hint:GetHeight() + 10
	surface.SetDrawColor(8, 8, 9, 215 * f)
	surface.DrawRect(bx, by, bw, bh)
	surface.SetDrawColor(255, 255, 255, 30 * f)
	surface.DrawOutlinedRect(bx, by, bw, bh, 1)
	surface.SetDrawColor(235, 235, 235, 190 * f)
	surface.DrawRect(bx, by + 3, 2, bh - 6)
	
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
