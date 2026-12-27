-- Christmas theme (Settings > UI > Christmas theme).
--
--   * every menu (main menu, settings, appearance, scoreboard, XP,
--     discoveries, ...) is recoloured while it is open: the menus are drawn
--     in plain greys, so each grey is swapped by brightness - dark panels to
--     pine, grey buttons to green-grey, faint white lines to gold, the accent
--     grey (hover fills, bars, ticks) to holly red
--   * text in menus: titles holly red, white text warm snow, light grey gold,
--     dim grey pine green. Derma labels / buttons are tinted too.
--   * pictures (anything drawn with a material) keep their own colours
--   * lights along the top edge and snow while a menu is open; the snow
--     settles along the bottom and melts away again in game
--   * the in-game HUD only gets the red accent
--
-- Console: hg_theme_christmas 0/1, hg_theme_snow_amount 0-2 (density multiplier)
-- (labels already on screen pick the colours up the next time the menu opens)

local cvOn = CreateClientConVar("hg_theme_christmas", "0", true, false, "Christmas theme: festive colours across the menus, lights and snow", 0, 1)
local cvAmount = CreateClientConVar("hg_theme_snow_amount", "1", true, false, "Christmas theme: how much snow (0-2)", 0, 2)

hg = hg or {}
hg.Theme = hg.Theme or {}
local TH = hg.Theme

TH.ACCENT = Color(214, 72, 72) -- holly red; dark hover text stays readable on it
function TH.Christmas() return cvOn:GetBool() end

---------------------------------------------------------------------------
-- accent swap: the Fractured menus use (235/236, 235/236, 235/236) for every
-- accent shape. While the theme is on those draw in the accent colour.
---------------------------------------------------------------------------
hg.FracOrigSetDrawColor = hg.FracOrigSetDrawColor or surface.SetDrawColor
hg.FracOrigSetMaterial = hg.FracOrigSetMaterial or surface.SetMaterial
hg.FracOrigNoTexture = hg.FracOrigNoTexture or draw.NoTexture
local origSet, origMat, origNoTex = hg.FracOrigSetDrawColor, hg.FracOrigSetMaterial, hg.FracOrigNoTexture

local textured = false -- a material is bound: leave its colour alone
local AR, AG, AB = TH.ACCENT.r, TH.ACCENT.g, TH.ACCENT.b

local function IsAccent(r, g, b)
	return (r == 235 or r == 236) and g == r and b == r
end

-- a neutral grey (the menus use plain greys, some with a hint of blue)
local function Neutral(r, g, b)
	if not (r and g and b) then return false end
	return math.max(r, g, b) - math.min(r, g, b) <= 8
end

local function Clamp255(x) return x > 255 and 255 or x end

-- whole-UI palette while a menu is open (the in-game HUD keeps its look
-- apart from the accent):
--   fills    near-black panels -> deep pine, grey buttons -> green-grey
--   lines    faint white hairlines / hover fills / outlines -> gold
--   text     titles -> holly red, white -> warm snow, light grey -> gold,
--            dim grey -> pine green (each kept at its own brightness)
local menuOpen = false
hook.Add("Think", "HG_ThemeMenuOpen", function() menuOpen = vgui.CursorVisible() end)

-- the festive version of a draw colour, or nil to leave it
local function ShapeTint(r, g, b, a)
	if IsAccent(r, g, b) then return AR, AG, AB, a end
	if not (menuOpen and Neutral(r, g, b)) then return end
	if r <= 40 and a >= 60 then
		-- dark panel fill -> pine
		return r * 0.35, r * 0.9 + 16, r * 0.55 + 9, a
	elseif r <= 165 and a >= 150 then
		-- solid grey (buttons, sliders, bars) -> green-grey
		return r * 0.72, Clamp255(r * 1.02 + 6), r * 0.8, a
	elseif r >= 200 and a <= 160 then
		-- hairlines, hover fills, focus outlines -> gold
		return 255, 214, 140, a
	end
end

-- The colour is decided when something is drawn, not when it is set:
-- shapes (rects, lines, polys, rounded-box corners) take the festive
-- colour, pictures (a material bound with SetMaterial) keep the original.
-- Deciding at set time let one panel's picture leave the next panel's
-- shapes unthemed.
local oR, oG, oB, oA = 255, 255, 255, 255 -- as set
local tR, tG, tB, tA                       -- festive, nil = same
local active = "o"                          -- which one the engine has now

local function ThemedSet(r, g, b, a)
	if istable(r) then r, g, b, a = r.r, r.g, r.b, r.a end
	a = a or 255
	oR, oG, oB, oA = r, g, b, a
	-- only numbers are tinted (strings are passed through as the engine takes them)
	local nr, ng, nb, na = tonumber(r), tonumber(g), tonumber(b), tonumber(a)
	if nr and ng and nb and na then tR, tG, tB, tA = ShapeTint(nr, ng, nb, na) else tR = nil end
	if tR and not textured then
		active = "t"
		return origSet(tR, tG, tB, tA)
	end
	active = "o"
	return origSet(r, g, b, a)
end

-- the festive colour a shape drawn in (r, g, b, a) would get, for code that
-- draws the same thing with a texture (textures keep their own colour).
-- Returns the colour unchanged when the theme is off.
function hg.FracThemeTint(r, g, b, a)
	if surface.SetDrawColor ~= ThemedSet then return r, g, b, a end
	local nr, ng, nb, na = ShapeTint(r, g, b, a)
	if nr then return nr, ng, nb, na end
	return r, g, b, a
end

local function UseShape()
	if tR and active ~= "t" then active = "t" origSet(tR, tG, tB, tA) end
end
local function UsePicture()
	if textured then
		if tR and active ~= "o" then active = "o" origSet(oR, oG, oB, oA) end
	else
		UseShape()
	end
end

hg.FracOrigSurfaceDraw = hg.FracOrigSurfaceDraw or {
	DrawRect = surface.DrawRect, DrawOutlinedRect = surface.DrawOutlinedRect,
	DrawLine = surface.DrawLine, DrawPoly = surface.DrawPoly,
	DrawTexturedRect = surface.DrawTexturedRect, DrawTexturedRectUV = surface.DrawTexturedRectUV,
	DrawTexturedRectRotated = surface.DrawTexturedRectRotated,
}
local OD = hg.FracOrigSurfaceDraw
local ThemedDraw = {
	DrawRect = function(...) UseShape() return OD.DrawRect(...) end,
	DrawOutlinedRect = function(...) UseShape() return OD.DrawOutlinedRect(...) end,
	DrawLine = function(...) UseShape() return OD.DrawLine(...) end,
	DrawPoly = function(...) UsePicture() return OD.DrawPoly(...) end,
	DrawTexturedRect = function(...) UsePicture() return OD.DrawTexturedRect(...) end,
	DrawTexturedRectUV = function(...) UsePicture() return OD.DrawTexturedRectUV(...) end,
	DrawTexturedRectRotated = function(...) UsePicture() return OD.DrawTexturedRectRotated(...) end,
}

-- surface.SetTexture (texture ids) is what draw.RoundedBox uses for its
-- corners and draw.NoTexture for plain shapes: a shape, not a picture
hg.FracOrigSetTexture = hg.FracOrigSetTexture or surface.SetTexture
local origTex = hg.FracOrigSetTexture
local function ThemedTex(id)
	textured = false
	return origTex(id)
end

-- text: which colour depends on brightness, and big fonts (titles) go red.
-- The current font's height is measured once per font and cached.
hg.FracOrigSetTextColor = hg.FracOrigSetTextColor or surface.SetTextColor
hg.FracOrigSetFont = hg.FracOrigSetFont or surface.SetFont
local origText, origFont = hg.FracOrigSetTextColor, hg.FracOrigSetFont
local curFont
local TITLE_PX = 40 -- line height (1080p) from which white text counts as a title
local fontPx = {}
hook.Add("OnScreenSizeChanged", "HG_ThemeFontCache", function() fontPx = {} end)

local function CurFontBig()
	if not curFont then return false end
	local px = fontPx[curFont]
	if not px then
		local _, th = surface.GetTextSize("W")
		px = th or 0
		fontPx[curFont] = px
	end
	return px >= ScrH() * TITLE_PX / 1080
end

-- r, g, b of a neutral text colour -> festive r, g, b
local function TextTint(r, big)
	if r >= 225 then
		if big then return 240, 92, 82 end -- titles: holly red
		return 255, 248, 236 -- body: warm snow
	elseif r >= 150 then
		return Clamp255(r * 1.1), r * 0.93, r * 0.6 -- light grey: gold
	elseif r >= 70 then
		return r * 0.78, Clamp255(r * 1.18), r * 0.86 -- dim grey: pine green
	end
end

local function ThemedFont(font)
	curFont = font
	return origFont(font)
end

local function ThemedText(r, g, b, a)
	if istable(r) then r, g, b, a = r.r, r.g, r.b, r.a end
	-- callers may pass strings (chat markup colours come straight from the
	-- tags); the engine accepts them, so only numbers are tinted
	local nr0, ng0, nb0 = tonumber(r), tonumber(g), tonumber(b)
	if menuOpen and nr0 and ng0 and nb0 and Neutral(nr0, ng0, nb0) then
		local nr, ng, nb = TextTint(nr0, nr0 >= 225 and CurFontBig())
		if nr then return origText(nr, ng, nb, tonumber(a) or a) end
	end
	return origText(r, g, b, a)
end

-- Derma labels and buttons draw their text in the engine, past the swap:
-- their text colour is tinted the same way when it is set.
local function LabelBig(pnl)
	local font = pnl.GetFont and pnl:GetFont()
	if not font then return false end
	local px = fontPx[font]
	if not px then
		origFont(font)
		local _, th = surface.GetTextSize("W")
		px = th or 0
		fontPx[font] = px
		if curFont then origFont(curFont) end -- may be mid-paint
	end
	return px >= ScrH() * TITLE_PX / 1080
end

local function WrapLabels()
	local ctl = vgui.GetControlTable and vgui.GetControlTable("DLabel")
	if not ctl or ctl.HGThemeWrapped or not ctl.UpdateFGColor then return end
	ctl.HGThemeWrapped = true
	local orig = ctl.UpdateFGColor
	ctl.UpdateFGColor = function(self, ...)
		if not cvOn:GetBool() then return orig(self, ...) end
		local col = (self.GetTextColor and self:GetTextColor()) or (self.GetTextStyleColor and self:GetTextStyleColor())
		if not istable(col) then return orig(self, ...) end
		local cr, cg, cb = tonumber(col.r), tonumber(col.g), tonumber(col.b)
		if not (cr and cg and cb) or not Neutral(cr, cg, cb) then return orig(self, ...) end
		local r, g, b = TextTint(cr, cr >= 225 and LabelBig(self))
		if not r then return orig(self, ...) end
		self:SetFGColor(r, g, b, tonumber(col.a) or 255)
	end
end
WrapLabels()
hook.Add("InitPostEntity", "HG_ThemeLabels", WrapLabels)

local function ThemedMat(m)
	textured = true
	return origMat(m)
end
local function ThemedNoTex(...)
	local r = origNoTex(...)
	textured = false
	return r
end

-- the theme's own drawing (snow, lights) sets exact colours: no tint
local function RawSet(r, g, b, a)
	tR = nil
	active = "o"
	return origSet(r, g, b, a)
end

local installed = false
local function Install(on)
	if on == installed then return end
	installed = on
	if on then
		surface.SetDrawColor = ThemedSet
		surface.SetMaterial = ThemedMat
		surface.SetTexture = ThemedTex
		draw.NoTexture = ThemedNoTex
		surface.SetTextColor = ThemedText
		surface.SetFont = ThemedFont
		for k, fn in pairs(ThemedDraw) do surface[k] = fn end
	else
		surface.SetDrawColor = origSet
		surface.SetMaterial = origMat
		surface.SetTexture = origTex
		draw.NoTexture = origNoTex
		surface.SetTextColor = origText
		surface.SetFont = origFont
		for k, fn in pairs(OD) do surface[k] = fn end
	end
	tR, active, textured = nil, "o", false
end
-- each frame starts clean as far as the swap is concerned
local function FrameReset() textured, tR, active = false, nil, "o" end
hook.Add("PreRender", "HG_ThemeTexReset", FrameReset)
hook.Add("PostRenderVGUI", "HG_ThemeTexReset", FrameReset)

Install(cvOn:GetBool())
cvars.AddChangeCallback("hg_theme_christmas", function(_, _, new) Install(new == "1") end, "HG_Theme")

---------------------------------------------------------------------------
-- snow
---------------------------------------------------------------------------
local flakeMat = Material("sprites/light_glow02_add")
local MAX_FLAKES = 360
local flakes = {}
local pile = {}       -- settled snow height per column (menus only)
local PILE_COLS = 120
local lastW, lastH = 0, 0

local function NewFlake(w, h, anywhere)
	local z = math.Rand(0.25, 1) ^ 1.4 -- mostly small and far, a few close
	return {
		x = math.Rand(-0.1, 1.1) * w,
		y = anywhere and math.Rand(0, h) or math.Rand(-0.15, -0.01) * h,
		z = z,
		size = (1.5 + z * 6) * h / 1080,
		speed = (22 + 70 * z) * h / 1080,
		sway = math.Rand(0, math.pi * 2),
		swayRate = math.Rand(0.4, 1.1),
		swayAmp = math.Rand(6, 22) * z * h / 1080,
		alpha = 70 + 150 * z,
	}
end

local function Reset(w, h)
	flakes = {}
	for i = 1, MAX_FLAKES do flakes[i] = NewFlake(w, h, true) end
	for i = 1, PILE_COLS do pile[i] = 0 end
	lastW, lastH = w, h
end

local function Wind(t)
	-- slow drift with the odd gust
	return math.sin(t * 0.13) * 18 + math.sin(t * 0.47 + 1.3) * 8 + math.max(0, math.sin(t * 0.07)) ^ 6 * 45
end

local function DrawPile(w, h, menu, dt)
	local colW = w / PILE_COLS
	local melt = menu and 0 or dt * 6 * h / 1080
	local any = false
	for i = 1, PILE_COLS do
		if melt > 0 then pile[i] = math.max(0, pile[i] - melt) end
		if pile[i] > 0.3 then any = true end
	end
	if not any then return end
	origNoTex()
	-- smooth the column heights so the drift reads as a soft bank, not bars
	for pass = 1, 2 do
		for i = 2, PILE_COLS - 1 do
			pile[i] = pile[i] * 0.9 + (pile[i - 1] + pile[i + 1]) * 0.05
		end
	end
	for i = 1, PILE_COLS do
		local ph = pile[i]
		if ph > 0.3 then
			local x = (i - 1) * colW
			RawSet(250, 252, 255, 225)
			surface.DrawRect(x, h - ph, colW + 1, ph)
			RawSet(255, 255, 255, 90)
			surface.DrawRect(x, h - ph - 1, colW + 1, 1)
		end
	end
end

local gradDown = hg.GradMat("gui/gradient_down")
-- (the white frost vignette round the screen edges was removed: it washed
-- the menus out. A faint warm glow sits under the lights instead.)
local function DrawWarmth(w, h, k)
	if k <= 0.01 then return end
	origMat(gradDown)
	RawSet(255, 150, 70, 14 * k)
	surface.DrawTexturedRect(0, 0, w, h * 0.07)
	textured = false
end

-- a string of lights sagging along the top edge; bulbs blink in a slow
-- chase, each with a soft glow
local BULB_COLS = { Color(220, 50, 50), Color(60, 180, 90), Color(240, 190, 70), Color(90, 150, 230) }
local glowMat = Material("sprites/light_glow02_add")
local function DrawGarland(w, h, k, now)
	if k <= 0.01 then return end
	local spans = 7
	local spanW = w / spans
	local sag = h * 0.028
	local top = -h * 0.004
	local bulbsPer = 6
	origNoTex()
	-- the wire
	local prevX, prevY
	for i = 0, spans * 16 do
		local x = i / (spans * 16) * w
		local u = (x % spanW) / spanW
		local y = top + math.sin(u * math.pi) * sag
		if prevX then
			RawSet(20, 28, 22, 220 * k)
			surface.DrawLine(prevX, prevY, x, y)
			surface.DrawLine(prevX, prevY + 1, x, y + 1)
		end
		prevX, prevY = x, y
	end
	-- the bulbs
	local r = math.max(3, math.floor(h * 0.0055))
	local n = 0
	for s = 0, spans - 1 do
		for b = 1, bulbsPer do
			n = n + 1
			local u = b / (bulbsPer + 1)
			local x = s * spanW + u * spanW
			local y = top + math.sin(u * math.pi) * sag + r * 1.6
			local col = BULB_COLS[n % #BULB_COLS + 1]
			local lit = 0.45 + 0.55 * math.max(0, math.sin(now * 2.2 - n * 0.9))
			RawSet(30, 30, 30, 230 * k)
			surface.DrawRect(x - r * 0.5, y - r * 1.5, r, r * 0.7)
			origMat(glowMat)
			RawSet(col.r, col.g, col.b, 120 * k * lit)
			surface.DrawTexturedRect(x - r * 4, y - r * 4, r * 8, r * 8)
			origNoTex()
			RawSet(Lerp(lit, col.r * 0.5, math.min(col.r + 40, 255)), Lerp(lit, col.g * 0.5, math.min(col.g + 40, 255)), Lerp(lit, col.b * 0.5, math.min(col.b + 40, 255)), 255 * k)
			surface.DrawRect(x - r * 0.6, y - r * 0.8, r * 1.2, r * 1.8)
		end
	end
	textured = false
end

local frostK = 0
local lastT = RealTime()
hook.Add("DrawOverlay", "HG_ThemeSnow", function()
	if not cvOn:GetBool() then return end
	local w, h = ScrW(), ScrH()
	if w ~= lastW or h ~= lastH then Reset(w, h) end
	local now = RealTime()
	local dt = math.Clamp(now - lastT, 0, 0.1)
	lastT = now

	local menu = vgui.CursorVisible()
	local amount = cvAmount:GetFloat()
	if not menu then amount = 0 end -- menus only
	local count = math.floor(MAX_FLAKES * math.Clamp(amount, 0, 2) * 0.5)

	frostK = Lerp(math.min(dt * 3, 1), frostK, menu and 1 or 0)
	DrawWarmth(w, h, frostK)
	DrawGarland(w, h, frostK, now)

	if count > 0 then
		local wind = Wind(now) * h / 1080
		origMat(flakeMat)
		local colW = w / PILE_COLS
		for i = 1, count do
			local f = flakes[i]
			f.sway = f.sway + f.swayRate * dt
			f.y = f.y + f.speed * dt
			f.x = f.x + (wind * f.z + math.cos(f.sway) * f.swayAmp * 0.6) * dt
			local floor = h
			if menu and f.z > 0.6 then
				local col = math.Clamp(math.floor(f.x / colW) + 1, 1, PILE_COLS)
				floor = h - pile[col]
				if f.y >= floor then
					pile[col] = math.min(pile[col] + f.size * 0.18, h * 0.018)
				end
			end
			if f.y >= floor or f.x < -0.15 * w or f.x > 1.15 * w then
				flakes[i] = NewFlake(w, h, false)
			else
				local sx = f.x + math.sin(f.sway) * f.swayAmp
				local sz = f.size * 2.2 -- the glow sprite has a soft edge
				RawSet(255, 255, 255, f.alpha)
				surface.DrawTexturedRect(sx - sz / 2, f.y - sz / 2, sz, sz)
			end
		end
		textured = false
	end

	DrawPile(w, h, menu, dt)
end)

---------------------------------------------------------------------------
-- decorations other screens can draw while the theme is on (scoreboard,
-- round end). Exact colours: they bypass the swap.
---------------------------------------------------------------------------
TH.RED = Color(214, 52, 52)
TH.GREEN = Color(46, 140, 72)
TH.GOLD = Color(240, 196, 96)

-- a thin gold line strung with small red / green / gold baubles
function TH.DrawBaubleLine(x, y, w, a)
	a = a or 1
	if a <= 0.01 or w <= 4 then return end
	origNoTex()
	RawSet(TH.GOLD.r, TH.GOLD.g, TH.GOLD.b, 90 * a)
	surface.DrawRect(x, y, w, 1)
	local step = math.max(18, math.floor(ScrH() * 0.026))
	local r = math.max(2, math.floor(ScrH() * 0.0024))
	local cols = { TH.RED, TH.GREEN, TH.GOLD }
	local n = 0
	for bx = x + step / 2, x + w - r, step do
		n = n + 1
		local c = cols[n % 3 + 1]
		RawSet(c.r, c.g, c.b, 230 * a)
		draw.RoundedBox(r, bx - r, y - r + 1, r * 2, r * 2, Color(c.r, c.g, c.b, 230 * a))
	end
	tR, active = nil, "o"
end

-- a sprig of holly: two leaves and three berries, centred on x, y
local function Leaf(cx, cy, len, wid, ang)
	local ca, sa = math.cos(ang), math.sin(ang)
	local function P(u, v) return { x = cx + u * ca - v * sa, y = cy + u * sa + v * ca } end
	-- a pointed leaf with two notches along each edge
	return {
		P(0, 0), P(len * 0.25, -wid * 0.9), P(len * 0.42, -wid * 0.55), P(len * 0.6, -wid),
		P(len * 0.78, -wid * 0.5), P(len, 0), P(len * 0.78, wid * 0.5), P(len * 0.6, wid),
		P(len * 0.42, wid * 0.55), P(len * 0.25, wid * 0.9),
	}
end
-- surface.DrawPoly needs clockwise, convex-ish shapes: draw each leaf as a fan
-- of triangles from its base so the notches stay correct
local function FillFan(pts)
	for i = 2, #pts - 1 do
		surface.DrawPoly({ pts[1], pts[i], pts[i + 1] })
		surface.DrawPoly({ pts[1], pts[i + 1], pts[i] })
	end
end
function TH.DrawHolly(x, y, size, a)
	a = a or 1
	if a <= 0.01 then return end
	origNoTex()
	RawSet(30, 110, 52, 240 * a)
	FillFan(Leaf(x, y, size, size * 0.32, math.rad(200)))
	FillFan(Leaf(x, y, size, size * 0.32, math.rad(-20)))
	RawSet(20, 80, 38, 240 * a)
	surface.DrawLine(x - size * 0.85, y + size * 0.3, x, y)
	surface.DrawLine(x, y, x + size * 0.85, y + size * 0.3)
	local br = math.max(2, size * 0.16)
	for i, o in ipairs({ { -br * 0.9, br * 0.2 }, { br * 0.9, br * 0.2 }, { 0, -br * 0.9 } }) do
		draw.RoundedBox(br, x + o[1] - br, y + o[2] - br, br * 2, br * 2, Color(200 + i * 10, 30, 30, 255 * a))
	end
	-- a glint on the top berry
	RawSet(255, 255, 255, 140 * a)
	surface.DrawRect(x - br * 0.35, y - br * 1.45, math.max(1, br * 0.5), math.max(1, br * 0.5))
	tR, active = nil, "o"
end

---------------------------------------------------------------------------
-- settings entry
---------------------------------------------------------------------------
local registered = false
local function Register()
	if registered then return true end
	if not (hg.settings and hg.settings.Add) then return false end
	registered = true
	hg.settings:Add({ category = "UI", convar = "hg_theme_christmas", title = "Christmas theme",
		desc = "Festive menus: pine panels, gold lines, red accents, red / gold / green text, lights along the top and snow.", type = "bool", order = 1 })
	hg.settings:Add({ category = "UI", convar = "hg_theme_snow_amount", title = "Snow amount",
		desc = "Christmas theme: how heavy the snowfall is.", type = "float", min = 0, max = 2, decimals = 1, order = 3 })
	return true
end
if not Register() then
	hook.Add("InitPostEntity", "HG_ThemeSettings", function() Register() end)
	timer.Simple(2, Register)
end
