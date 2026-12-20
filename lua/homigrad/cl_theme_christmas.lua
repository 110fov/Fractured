-- Christmas theme (Settings > UI > Christmas theme).
--
--   * snow falls over the whole screen (menus and HUD), in three depths,
--     drifting with a slow, gusting wind; it settles along the bottom of the
--     screen while a menu is open and melts away again in game
--   * frost creeps into the screen corners while a menu is open
--   * the Fractured accent colour (the light grey used for every hover fill,
--     accent bar, tick and caret) turns holly red. Only that exact colour on
--     untextured shapes changes: text, icons and pictures are left alone.
--
-- Console: hg_theme_christmas 0/1, hg_theme_snow_amount 0-2 (density multiplier)
-- (the "snow while playing" setting was removed: snow is for the menus only)

local cvOn = CreateClientConVar("hg_theme_christmas", "0", true, false, "Christmas theme: snow, frost and red accents across the UI", 0, 1)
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

-- whole-UI palette while a menu is open (the in-game HUD keeps its look
-- apart from the accent): near-black panels turn deep pine, faint white
-- hairlines / hover fills turn warm gold, grey labels turn frosty.
local menuOpen = false
hook.Add("Think", "HG_ThemeMenuOpen", function() menuOpen = vgui.CursorVisible() end)

local function ThemedSet(r, g, b, a)
	if istable(r) then r, g, b, a = r.r, r.g, r.b, r.a end
	if not textured and r and g == r and b == r then
		if IsAccent(r, g, b) then
			return origSet(AR, AG, AB, a or 255)
		end
		if menuOpen then
			a = a or 255
			if r <= 32 and r > 0 and a >= 60 then
				-- dark panel fill -> pine
				return origSet(r * 0.45, r + 12, r * 0.6 + 6, a)
			elseif r == 0 and a >= 100 and a <= 235 then
				return origSet(0, 12, 6, a)
			elseif r == 255 and a <= 160 then
				-- hairlines, hover fills, focus outlines -> gold
				return origSet(255, 214, 140, a)
			end
		end
	end
	return origSet(r, g, b, a)
end

hg.FracOrigSetTextColor = hg.FracOrigSetTextColor or surface.SetTextColor
local origText = hg.FracOrigSetTextColor
local function ThemedText(r, g, b, a)
	if istable(r) then r, g, b, a = r.r, r.g, r.b, r.a end
	if menuOpen and r and g == r and b == r and r >= 100 and r <= 185 then
		-- secondary grey text -> frost blue (same brightness, readable)
		return origText(r * 0.86, r * 0.97, math.min(r * 1.18, 255), a)
	end
	return origText(r, g, b, a)
end
local function ThemedMat(m)
	textured = true
	return origMat(m)
end
local function ThemedNoTex(...)
	textured = false
	return origNoTex(...)
end

local function Install(on)
	if on then
		surface.SetDrawColor = ThemedSet
		surface.SetMaterial = ThemedMat
		draw.NoTexture = ThemedNoTex
		surface.SetTextColor = ThemedText
	else
		surface.SetDrawColor = origSet
		surface.SetMaterial = origMat
		draw.NoTexture = origNoTex
		surface.SetTextColor = origText
	end
end
-- a new frame starts untextured as far as the swap is concerned
hook.Add("PreRender", "HG_ThemeTexReset", function() textured = false end)
hook.Add("PostRenderVGUI", "HG_ThemeTexReset", function() textured = false end)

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
			origSet(250, 252, 255, 225)
			surface.DrawRect(x, h - ph, colW + 1, ph)
			origSet(255, 255, 255, 90)
			surface.DrawRect(x, h - ph - 1, colW + 1, 1)
		end
	end
end

local cornerMat = Material("gui/gradient")
local gradDown = Material("gui/gradient_down")
local gradUp = Material("gui/gradient_up")
local function DrawFrost(w, h, k)
	if k <= 0.01 then return end
	local a = 34 * k
	local s = h * 0.22
	origMat(gradDown)
	origSet(225, 238, 255, a)
	surface.DrawTexturedRect(0, 0, w, s * 0.6)
	origMat(gradUp)
	surface.DrawTexturedRect(0, h - s * 0.6, w, s * 0.6)
	origMat(cornerMat)
	surface.DrawTexturedRect(0, 0, s, h)
	surface.DrawTexturedRectUV(w - s, 0, s, h, 1, 0, 0, 1)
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
			origSet(20, 28, 22, 220 * k)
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
			origSet(30, 30, 30, 230 * k)
			surface.DrawRect(x - r * 0.5, y - r * 1.5, r, r * 0.7)
			origMat(glowMat)
			origSet(col.r, col.g, col.b, 120 * k * lit)
			surface.DrawTexturedRect(x - r * 4, y - r * 4, r * 8, r * 8)
			origNoTex()
			origSet(Lerp(lit, col.r * 0.5, math.min(col.r + 40, 255)), Lerp(lit, col.g * 0.5, math.min(col.g + 40, 255)), Lerp(lit, col.b * 0.5, math.min(col.b + 40, 255)), 255 * k)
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
	DrawFrost(w, h, frostK)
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
				origSet(255, 255, 255, f.alpha)
				surface.DrawTexturedRect(sx - sz / 2, f.y - sz / 2, sz, sz)
			end
		end
		textured = false
	end

	DrawPile(w, h, menu, dt)
end)

---------------------------------------------------------------------------
-- settings entry
---------------------------------------------------------------------------
local registered = false
local function Register()
	if registered then return true end
	if not (hg.settings and hg.settings.Add) then return false end
	registered = true
	hg.settings:Add({ category = "UI", convar = "hg_theme_christmas", title = "Christmas theme",
		desc = "Festive menus: pine panels, gold lines, red accents, frosted labels, lights along the top, snow and frost.", type = "bool", order = 1 })
	hg.settings:Add({ category = "UI", convar = "hg_theme_snow_amount", title = "Snow amount",
		desc = "Christmas theme: how heavy the snowfall is.", type = "float", min = 0, max = 2, decimals = 1, order = 3 })
	return true
end
if not Register() then
	hook.Add("InitPostEntity", "HG_ThemeSettings", Register)
	timer.Simple(2, Register)
end
