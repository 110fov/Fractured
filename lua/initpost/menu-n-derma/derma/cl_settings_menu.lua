-- Fractured: full-screen settings menu.
--
-- Options come from the existing registry in cl_menu_options.lua:
--     hg.settings:AddOpt("Gameplay", "hg_hints", "Show hints")
-- or the table form (supports a custom description, type, range, order):
--     hg.settings:Add({ category = "Gameplay", convar = "hg_x", title = "X", desc = "Does X",
--                       type = "bool" | "int" | "float" | "string", min = 0, max = 10, decimals = 2, order = 1 })
--
-- Extending:
--   * Category order:     hg.settingsUI.CategoryOrder (unknown categories are appended A-Z)
--   * Hide a category:    hg.settingsUI.CategoryVisible["Name"] = function() return bool end
--   * New control type:   hg.settingsUI.RegisterControl("mytype", function(row, opt) ... return pnl end)
--                         (row positions the returned panel on the right side)
--   * Open from code:     hg.OpenSettingsMenu({ category = "Blood" })   /  console: hg_settings
--   * Old panel instead:  hg_settings_legacy 1

hg = hg or {}
hg.settings = hg.settings or {}
hg.settings.tbl = hg.settings.tbl or {}

local UI = hg.settingsUI or {}
hg.settingsUI = UI

CreateClientConVar("hg_settings_legacy", "0", true, false, "Use the old settings panel inside the pause menu instead of the full-screen settings menu", 0, 1)

---------------------------------------------------------------------------
-- Config
---------------------------------------------------------------------------

UI.FontFace = "Georgia" -- serif system font; change here to restyle every text in the menu

UI.Subtitle = "Everything takes effect as you change it"

UI.CategoryOrder = {
	"Keybinds",
	"Performance",
	"Server performance",
	"Gameplay",
	"Tips",
	"Cards",
	"View",
	"Weapons",
	"Blood",
	"Sound",
	"UI",
	"Optimization",
	"Server-side settings",
	"Debug",
}

UI.CategoryVisible = UI.CategoryVisible or {}
UI.CategoryVisible["v golovu"] = function()
	return hg.HasVGolovu and hg.HasVGolovu() or false
end

UI.Controls = UI.Controls or {}

function UI.RegisterControl(typeName, builder)
	UI.Controls[typeName] = builder
end

local COL = {
	white   = Color(245, 245, 245),
	text    = Color(228, 228, 228),
	title   = Color(236, 236, 236),
	desc    = Color(200, 200, 200, 95),
	faint   = Color(220, 220, 220, 70),
	credits = Color(200, 200, 200, 55),
}

---------------------------------------------------------------------------
-- Scaling (layout is authored against 1920x1080; fonts come from hg.Kit)
---------------------------------------------------------------------------

local function SX(px) return math.Round(px * ScrW() / 1920) end
local function SY(px) return math.Round(px * ScrH() / 1080) end

---------------------------------------------------------------------------
-- Option collection
---------------------------------------------------------------------------

function UI.SetValue(opt, value)
	if isbool(value) then value = value and "1" or "0" end
	if opt.set then opt.set(value) return end -- a server setting (cl_menu_performance.lua)
	RunConsoleCommand(opt.convar, tostring(value))
end

local function DetectType(data, cvar)
	local typ = data.type or data[6]
	if typ then return typ end
	if data[5] then return "string" end
	if hg.GetConVarType then return hg.GetConVarType(cvar) end
	return "bool"
end

-- Returns a sorted list of option tables for a category (only convars that exist).
function UI.CollectOptions(categoryName)
	local list = {}
	local cat = hg.settings.tbl[categoryName]
	if not cat then return list end

	for convarName, data in pairs(cat) do
		local cvar = data.cvarObj or GetConVar(convarName)
		if not cvar then continue end

		local desc = data.desc or cvar:GetHelpText() or ""
		if desc == "" then desc = convarName end

		local decimals = data.decimals or (data[4] and 2 or 0)

		list[#list + 1] = {
			category = categoryName,
			convar   = convarName,
			cvar     = cvar,
			title    = data.title or data[3] or convarName,
			desc     = desc,
			type     = DetectType(data, cvar),
			decimals = decimals,
			min      = data.min,
			max      = data.max,
			order    = data.order or 0,
			choices  = data.choices,
			group    = data.group,
			set      = data.set,
			mute     = data.mute,
		}
	end

	table.sort(list, function(a, b)
		if a.order ~= b.order then return a.order < b.order end
		return string.lower(a.title) < string.lower(b.title)
	end)

	return list
end

-- a category that builds its own content: UI.Pages[name] = function(menu, scroll) end
UI.Pages = UI.Pages or {}

local function CategoryShown(name)
	local check = UI.CategoryVisible[name]
	if check and not check() then return false end
	if UI.Pages[name] then return true end
	return #UI.CollectOptions(name) > 0
end

function UI.GetCategories()
	for name in pairs(UI.Pages) do hg.settings.tbl[name] = hg.settings.tbl[name] or {} end
	local out, seen = {}, {}
	for _, name in ipairs(UI.CategoryOrder) do
		if not seen[name] and hg.settings.tbl[name] and CategoryShown(name) then
			out[#out + 1] = name
			seen[name] = true
		end
	end

	local rest = {}
	for name in pairs(hg.settings.tbl) do
		if not seen[name] and CategoryShown(name) then
			rest[#rest + 1] = name
		end
	end
	table.sort(rest)
	for _, name in ipairs(rest) do out[#out + 1] = name end

	return out
end

local function OptionMatches(opt, q)
	return string.find(string.lower(opt.title), q, 1, true)
		or string.find(string.lower(opt.desc), q, 1, true)
		or string.find(string.lower(opt.convar), q, 1, true)
		or string.find(string.lower(opt.category), q, 1, true)
end

---------------------------------------------------------------------------
-- Drawing helpers
---------------------------------------------------------------------------

-- Small deterministic RNG so decoration looks the same every time and the
-- global math.random state is left alone.
local function MakeRNG(seed)
	local state = seed % 2147483647
	if state <= 0 then state = state + 2147483646 end
	return function(a, b)
		state = (state * 16807) % 2147483647
		local r = (state - 1) / 2147483646
		if a then return a + (b - a) * r end
		return r
	end
end

local function CirclePoly(cx, cy, r, segs)
	local poly = {}
	for i = 0, segs - 1 do
		local a = (i / segs) * math.pi * 2
		poly[#poly + 1] = { x = cx + math.cos(a) * r, y = cy + math.sin(a) * r }
	end
	return poly
end

---------------------------------------------------------------------------
-- Scratch lines
--
-- The thin scratchy strokes from the reference. Each stroke is split into
-- short pieces whose points sit on springs: the cursor pushes them away and
-- drags them along, so the lines bend and crack around it, then wobble back.
-- Clicking empty background sends a shockwave through them.
---------------------------------------------------------------------------

UI.LineCount = 190 -- number of background lines (the first 75 are the original layout)

local function BuildStrokes(w, h, rnd)
	local scale = w / 1920
	local wrnd = MakeRNG(4242) -- separate RNG so the line layout stays the same
	local strokes = { verts = {}, lines = {} }
	local piece = math.max(10, 32 * scale) -- spring point spacing along a line

	local xrnd = MakeRNG(9001) -- extra lines use their own RNG so the original 75 and the ink dots don't move
	for i = 1, UI.LineCount do
		local rnd = i <= 75 and rnd or xrnd
		local extra = i > 75
		local x = rnd(-0.1, 1.1) * w
		local y = rnd() < (extra and 0.8 or 0.7) and rnd(0.4, 1.05) * h or rnd(-0.05, 0.5) * h
		local ang = rnd(0, math.pi * 2)
		local segs = math.floor(rnd(2, 6))
		local len = (extra and rnd(200, 800) or rnd(120, 650)) * scale

		local corners = { { x, y } }
		for s = 1, segs do
			ang = ang + rnd(-0.35, 0.35)
			x = x + math.cos(ang) * len / segs
			y = y + math.sin(ang) * len / segs
			corners[#corners + 1] = { x, y }
		end

		-- subdivide so the line can bend smoothly where the cursor touches it
		local pts = {}
		local function P(px, py)
			local v = { rx = px, ry = py, x = px, y = py, ox = 0, oy = 0, vx = 0, vy = 0, k = wrnd(0.7, 1.3) }
			strokes.verts[#strokes.verts + 1] = v
			pts[#pts + 1] = v
		end
		P(corners[1][1], corners[1][2])
		for c = 2, #corners do
			local ax, ay = corners[c - 1][1], corners[c - 1][2]
			local bx, by = corners[c][1], corners[c][2]
			local n = math.max(1, math.ceil(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) / piece))
			for s = 1, n do
				P(ax + (bx - ax) * s / n, ay + (by - ay) * s / n)
			end
		end

		strokes.lines[#strokes.lines + 1] = {
			pts = pts,
			a = math.floor(rnd(16, 46)),
			ph = rnd(0, math.pi * 2),   -- sway phase
			sp = rnd(0.15, 0.45),       -- sway speed
			amp = rnd(2, 7) * scale,    -- sway distance
			delay = rnd(0, 0.7),        -- draw-in delay on open
		}
	end

	return strokes
end

local function BuildDecor(w, h)
	local rnd = MakeRNG(1337)
	local scale = w / 1920
	local decor = { dots = {}, rule = {}, shocks = {} }

	decor.strokes = BuildStrokes(w, h, rnd)

	-- ink splatter clusters
	local clusters = {
		{ 0.47, 0.09, 26, 70 }, { 0.87, 0.07, 18, 55 }, { 0.42, 0.16, 10, 40 },
		{ 0.75, 0.02, 8, 35 },  { 0.97, 0.29, 6, 30 },
	}
	for _, c in ipairs(clusters) do
		local cx, cy, count, spread = c[1] * w, c[2] * h, c[3], c[4] * scale
		for i = 1, count do
			local d = rnd() * rnd() * spread
			local a = rnd(0, math.pi * 2)
			local r = math.max(1, rnd(0.8, 5.5) * scale * (1 - d / (spread + 1)) + 0.5)
			local dx, dy = cx + math.cos(a) * d, cy + math.sin(a) * d
			local segs = r > 3 and 12 or 8
			decor.dots[#decor.dots + 1] = {
				x = dx, y = dy, r = r, segs = segs,
				poly = CirclePoly(dx, dy, r, segs),
				a = math.floor(rnd(170, 240)),
				delay = 0.15 + d / (spread + 1) * 0.35 + rnd(0, 0.15), -- splats outwards from the centre
			}
		end
	end
	for i = 1, 45 do
		local r = math.max(1, rnd(0.8, 2.6) * scale)
		local dx, dy = rnd(0.25, 1) * w, rnd(0, 0.45) * h
		decor.dots[#decor.dots + 1] = {
			x = dx, y = dy, r = r, segs = 8,
			poly = CirclePoly(dx, dy, r, 8),
			a = math.floor(rnd(120, 220)),
			delay = rnd(0.2, 0.9),
		}
	end

	-- slow drifting dust specks
	decor.specks = {}
	for i = 1, 55 do
		decor.specks[i] = {
			x = rnd() * w, y = rnd() * h,
			size = math.max(1, math.Round(rnd(1, 3) * scale)),
			sp = rnd(6, 24) * scale,
			sway = rnd(4, 16) * scale,
			ph = rnd(0, math.pi * 2),
			a = math.floor(rnd(20, 65)),
		}
	end

	-- hand-drawn horizontal rule under the header
	local x0, x1, ry = SX(90), w - SX(90), SY(160)
	local step = math.max(8, SX(36))
	local x = x0
	while x < x1 do
		decor.rule[#decor.rule + 1] = math.Round(x)
		decor.rule[#decor.rule + 1] = math.Round(ry + rnd(-1.3, 1.3) + math.sin(x / (w * 0.08)) * 0.8)
		x = x + step
	end
	decor.rule[#decor.rule + 1] = math.Round(x1)
	decor.rule[#decor.rule + 1] = ry

	return decor
end

-- Draws the first `prog` (0..1) of a polyline, offset by ox/oy.
local function DrawPolyline(p, thick, prog, ox, oy)
	prog, ox, oy = prog or 1, ox or 0, oy or 0
	local nseg = #p / 2 - 1
	local total = prog * nseg
	for s = 0, nseg - 1 do
		if total <= s then break end
		local frac = math.min(1, total - s)
		local j = s * 2 + 1
		local x1, y1 = p[j] + ox, p[j + 1] + oy
		local x2 = x1 + (p[j + 2] - p[j]) * frac
		local y2 = y1 + (p[j + 3] - p[j + 1]) * frac
		surface.DrawLine(x1, y1, x2, y2)
		if thick then surface.DrawLine(x1, y1 + 1, x2, y2 + 1) end
	end
end

local function EaseOut(x)
	x = math.Clamp(x, 0, 1)
	return 1 - (1 - x) ^ 3
end

-- Draws text with extra spacing between letters; returns the end x.
local function DrawSpaced(text, font, x, y, spacing, col)
	surface.SetFont(font)
	surface.SetTextColor(col.r, col.g, col.b, col.a)
	local _, th = surface.GetTextSize("W")
	local cx = x
	for _, code in utf8.codes(text) do
		local ch = utf8.char(code)
		surface.SetTextPos(math.Round(cx), math.Round(y - th / 2))
		surface.DrawText(ch)
		cx = cx + surface.GetTextSize(ch) + spacing
	end
	return cx - spacing, th
end

UI.GlassVolume = 0.2 -- background click sound volume (0..1)

-- Glass being shot: a bullet impact layered with a breaking pane (stock HL2 sounds).
function UI.PlayGlassShot()
	local impact = "physics/glass/glass_impact_bullet" .. math.random(1, 4) .. ".wav"
	local shatter = "physics/glass/glass_sheet_break" .. math.random(1, 3) .. ".wav"
	local ply = LocalPlayer()
	if IsValid(ply) then
		ply:EmitSound(impact, 75, math.random(92, 108), UI.GlassVolume, CHAN_STATIC)
		ply:EmitSound(shatter, 75, math.random(95, 112), UI.GlassVolume * 0.5, CHAN_STATIC)
	else
		surface.PlaySound(impact)
	end
end

local function DrawWave(x0, x1, y, col, phase)
	phase = phase or 0
	surface.SetDrawColor(col)
	local amp = math.max(1, SY(2))
	local step = math.max(2, SX(3))
	local k = (math.pi * 2) / math.max(6, SX(14))
	local px, py = x0, math.Round(y + math.sin(x0 * k + phase) * amp)
	for x = x0 + step, x1, step do
		local ny = math.Round(y + math.sin(x * k + phase) * amp)
		surface.DrawLine(px, py, x, ny)
		surface.DrawLine(px, py + 1, x, ny + 1)
		px, py = x, ny
	end
end

local function Approach(cur, target, speed)
	return Lerp(math.min(RealFrameTime() * speed, 1), cur or 0, target)
end

local function Shade(k, from, to, a)
	local c = Lerp(k, from, to)
	return Color(c, c, c, a or 255)
end

-- shared with the other Fractured menus (main menu etc.)
UI.Draw = {
	SX = SX, SY = SY,
	DrawSpaced = DrawSpaced,
	DrawWave = DrawWave,
	DrawPolyline = DrawPolyline,
	EaseOut = EaseOut,
	Approach = Approach,
	Shade = Shade,
	Colors = COL,
}

---------------------------------------------------------------------------
-- Controls
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- Text decode effect: text starts as gibberish and types out into the real text
---------------------------------------------------------------------------

local GLYPHS = "!<>-_/[]{}=+*^?#$%&@ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"

local function SplitChars(text)
	local ok, chars = pcall(function()
		local c = {}
		for _, code in utf8.codes(text) do c[#c + 1] = utf8.char(code) end
		return c
	end)
	return ok and chars or nil
end

function UI.NewScramble(text)
	if hg.L then text = hg.L(text) end -- Fractured: Russian option (autorun/client/hg_lang_ru.lua)
	return { text = text, chars = SplitChars(text), start = 0, dur = 0.5, cache = text, nextShuffle = 0 }
end

-- start decoding after `delay` seconds, taking about `dur` seconds
function UI.StartScramble(sc, delay, dur)
	sc.start = RealTime() + (delay or 0)
	sc.dur = dur or math.Clamp(0.25 + #sc.text * 0.012, 0.3, 0.9)
	sc.nextShuffle = 0
end

function UI.ScrambleText(sc)
	local t = RealTime()
	local prog = (t - sc.start) / sc.dur
	if prog >= 1 or not sc.chars then return sc.text end
	if t < sc.nextShuffle then return sc.cache end
	sc.nextShuffle = t + 0.045 -- gibberish reshuffles at a typing pace

	local chars = sc.chars
	local shown = math.max(0, math.floor(prog * #chars))
	local out = {}
	for i = 1, #chars do
		local ch = chars[i]
		if i <= shown or ch == " " then
			out[i] = ch
		else
			local g = math.random(1, #GLYPHS)
			out[i] = string.sub(GLYPHS, g, g)
		end
	end
	sc.cache = table.concat(out)
	return sc.cache
end

-- how everything here is lit: K is the shared look (autorun/aa_frac_uikit.lua)
local K = hg.Kit
local PALE, SOFT, FAINT = Color(232, 229, 221), Color(160, 156, 149), Color(112, 109, 104)
local function Tr(text) return hg.L and hg.L(text) or text end -- Russian option (hg_lang_ru.lua)

-- on / off: the word, painted over when it is on
UI.RegisterControl("bool", function(row, opt)
	local t = vgui.Create("DButton", row)
	t:SetText("")
	t:SetSize(SY(110), SY(44))
	t.k = opt.cvar:GetBool() and 1 or 0

	function t:Paint(w, h)
		local on = opt.cvar:GetBool()
		self.k = K.To(self.k, on and 1 or 0, 13)
		local k = K.Out(self.k)
		K.Stroke(0, SY(3), w, h - SY(6), k, 221, 216, 205, 255)
		local v = on and Lerp(k, 150, 20) or Lerp(row.hov or 0, 116, 190)
		draw.SimpleText(Tr(on and "On" or "Off"), "FracK_Num", w * 0.42, h / 2, Color(v, v, v), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		return true
	end

	function t:DoClick()
		UI.SetValue(opt, not opt.cvar:GetBool())
		surface.PlaySound("buttons/lightswitch2.wav")
	end

	return t
end)
local function BuildSlider(row, opt)
	local p = vgui.Create("DPanel", row)
	p:SetSize(SY(400), SY(44))
	p:SetCursor("hand")

	local min = opt.min or opt.cvar:GetMin() or 0
	local max = opt.max or opt.cvar:GetMax() or 100
	if max <= min then max = min + 1 end
	local dec = opt.decimals or 0

	local function Current()
		return dec > 0 and opt.cvar:GetFloat() or opt.cvar:GetInt()
	end

	local function Format(v)
		if dec > 0 then return string.format("%." .. dec .. "f", v) end
		return tostring(math.Round(v))
	end

	local valW = SY(74)
	local function Track(w) return valW + SY(20), w - SY(16) end

	p.value = Current()

	function p:Paint(w, h)
		if not self.dragging then self.value = Current() end
		local x0, x1 = Track(w)
		local frac = math.Clamp((self.value - min) / (max - min), 0, 1)

		local hot = self.dragging or self:IsHovered()
		self.k = K.To(self.k or 0, hot and 1 or 0, 14)
		draw.SimpleText(Format(self.value), "FracK_Text", valW, h / 2, PALE, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

		-- a painted line that ends in the handle
		local kx = x0 + (x1 - x0) * frac
		K.Line(x0, h / 2, x1, h / 2, SY(2), 232, 229, 221, 44)
		if frac > 0.01 then K.Stroke(x0 - SY(6), h / 2 - SY(9), kx - x0 + SY(12), SY(18), 1, 221, 216, 205, 235) end
		K.Disc(kx, h / 2, SY(9 + 2 * self.k), 9, 9, 9, 255)
		K.Disc(kx, h / 2, SY(7 + 2 * self.k), 232, 229, 221, 255)
	end
	local function FromMouse(self)
		local mx = self:CursorPos()
		local x0, x1 = Track(self:GetWide())
		local frac = math.Clamp((mx - x0) / (x1 - x0), 0, 1)
		local v = math.Round(min + (max - min) * frac, dec)
		if v ~= self.value then
			self.value = v
			self.dirty = true
		end
	end

	function p:OnMousePressed(code)
		if code ~= MOUSE_LEFT then return end
		self.dragging = true
		self:MouseCapture(true)
		FromMouse(self)
	end

	function p:OnMouseReleased(code)
		if not self.dragging then return end
		self.dragging = false
		self:MouseCapture(false)
		FromMouse(self)
		self.dirty = false
		UI.SetValue(opt, self.value)
	end

	function p:Think()
		if not self.dragging then return end
		FromMouse(self)
		if self.dirty and RealTime() > (self.nextSend or 0) then
			self.dirty = false
			self.nextSend = RealTime() + 0.05
			UI.SetValue(opt, self.value)
		end
	end

	return p
end

UI.RegisterControl("int", BuildSlider)
UI.RegisterControl("float", function(row, opt)
	if (opt.decimals or 0) == 0 then opt.decimals = 2 end
	return BuildSlider(row, opt)
end)

-- a slider with a mute next to it: opt.mute = the convar that silences it
UI.RegisterControl("volume", function(row, opt)
	if (opt.decimals or 0) == 0 then opt.decimals = 2 end
	local p = vgui.Create("DPanel", row)
	p:SetPaintBackground(false)
	p:SetSize(SY(520), SY(44))
	local slider = BuildSlider(p, opt)
	slider:SetPos(0, 0)

	local m = vgui.Create("DButton", p)
	m:SetText("")
	m:SetSize(SY(104), SY(44))
	m:SetPos(SY(416), 0)
	local cv = GetConVar(opt.mute)
	m.k = cv:GetBool() and 1 or 0
	function m:Paint(w, h)
		local on = cv:GetBool()
		self.k = K.To(self.k, on and 1 or 0, 13)
		self.h = K.To(self.h or 0, self:IsHovered() and 1 or 0, 14)
		K.Stroke(0, SY(5), w, h - SY(10), K.Out(self.k), 196, 60, 48, 255)
		local v = on and 245 or Lerp(self.h, 116, 210)
		draw.SimpleText(Tr(on and "Muted" or "Mute"), "FracK_Num", w * 0.5, h / 2, Color(v, v, v), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		slider:SetAlpha(255 - 170 * self.k)
		return true
	end
	function m:DoClick()
		RunConsoleCommand(opt.mute, cv:GetBool() and "0" or "1")
		surface.PlaySound("buttons/lightswitch2.wav")
	end
	return p
end)

-- pick one of a few named values: opt.choices = { {value, "Label"}, ... }
UI.RegisterControl("choice", function(row, opt)
	local choices = opt.choices or {}
	local p = vgui.Create("DPanel", row)
	p.Paint = nil

	local x = 0
	for i, c in ipairs(choices) do
		local b = vgui.Create("DButton", p)
		b:SetText("")
		b.k = 0
		local label = Tr(c[2])
		local w = K.TextW(label, "FracK_Text") + SY(40)
		b:SetPos(x, 0)
		b:SetSize(w, SY(44))
		x = x + w

		function b:Paint(pw, ph)
			local on = opt.cvar:GetString() == tostring(c[1])
			self.k = K.To(self.k, on and 1 or 0, 13)
			local k = K.Out(self.k)
			K.Stroke(0, SY(4), pw + SY(10), ph - SY(8), k, 221, 216, 205, 255)
			local v = Lerp(k, self:IsHovered() and 232 or 146, 20)
			draw.SimpleText(label, "FracK_Text", pw / 2, ph / 2, Color(v, v, v), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			return true
		end

		function b:DoClick()
			if opt.cvar:GetString() == tostring(c[1]) then return end
			UI.SetValue(opt, c[1])
			surface.PlaySound("buttons/lightswitch2.wav")
		end
	end
	p:SetSize(math.max(x, 1), SY(44))

	return p
end)
UI.RegisterControl("string", function(row, opt)
	local e = vgui.Create("DTextEntry", row)
	e:SetSize(SY(320), SY(42))
	e:SetFont("FracK_Text")
	e:SetText(opt.cvar:GetString())

	local function Commit(self)
		local v = self:GetValue()
		if v ~= opt.cvar:GetString() then
			UI.SetValue(opt, v)
		end
	end

	e.OnEnter = Commit

	local baseLoseFocus = e.OnLoseFocus
	function e:OnLoseFocus()
		Commit(self)
		if baseLoseFocus then baseLoseFocus(self) end
	end

	function e:Think()
		if not self:HasFocus() and self:GetValue() ~= opt.cvar:GetString() then
			self:SetText(opt.cvar:GetString())
		end
	end

	function e:Paint(w, h)
		surface.SetDrawColor(232, 229, 221, self:HasFocus() and 160 or 50)
		surface.DrawRect(0, h - 2, w, 2)
		self:DrawTextEntryText(PALE, Color(150, 40, 36), PALE)
	end

	return e
end)

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

function UI.BuildRow(parent, opt)
	local row = vgui.Create("DPanel", parent)
	row:Dock(TOP)
	row:SetTall(SY(76))
	row:SetMouseInputEnabled(true)
	row.opt = opt

	local builder = UI.Controls[opt.type] or UI.Controls.string
	local ok, ctrl = pcall(builder, row, opt)
	if ok and IsValid(ctrl) then
		row.control = ctrl
	elseif not ok then
		ErrorNoHalt("[Settings] control '" .. tostring(opt.type) .. "' for " .. opt.convar .. " failed: " .. tostring(ctrl) .. "\n")
	end

	if opt.type == "bool" then row:SetCursor("hand") end

	row.hov = 0
	local title, desc = Tr(opt.title), Tr(opt.desc)
	local dec, decOf

	function row:Think()
		self.hov = Approach(self.hov, (self:IsHovered() or self:IsChildHovered()) and 1 or 0, 14)
	end

	function row:Paint(w, h)
		local k = self.hov
		if k > 0.01 then K.Grad("l", 0, 0, w * 0.8, h, 255, 250, 240, 20 * k) end
		local tx = SY(18) + SY(6) * k
		local room = (self.ctrlX or w) - tx - SY(30)
		local tv = Lerp(k, 214, 244)
		local shown = K.Fit(title, "FracK_Text", room)
		if decOf ~= shown then dec, decOf = K.Dec(shown, row.wait or 0), shown end
		draw.SimpleText(K.DecText(dec), "FracK_Text", tx, h * 0.33, Color(tv, tv, tv * 0.98), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		local dv = Lerp(k, 122, 172)
		draw.SimpleText(K.Fit(desc, "FracK_Small", room), "FracK_Small", tx, h * 0.69, Color(dv, dv * 0.98, dv * 0.94), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	function row:PerformLayout(w, h)
		if IsValid(self.control) then
			self.ctrlX = w - self.control:GetWide() - SX(24)
			self.ctrlY = math.floor((h - self.control:GetTall()) / 2)
			self.control:SetPos(self.ctrlX, self.ctrlY)
		end
	end

	function row:OnMousePressed(code)
		if code ~= MOUSE_LEFT then return end
		if opt.type == "bool" and IsValid(self.control) then
			self.control:DoClick()
		end
	end

	return row
end

---------------------------------------------------------------------------
-- Menu panel
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- Ink dust: the splatter dots wander like dust and shy away from the cursor,
-- and a few extra specks drift down from the top now and then.
---------------------------------------------------------------------------

UI.FallingDust = 10 -- most falling dust specks on screen at once

local function MakeUnit(segs)
	local unit = {}
	for i = 0, segs - 1 do
		local a = (i / segs) * math.pi * 2
		unit[i + 1] = { math.cos(a), math.sin(a) }
	end
	return unit
end

-- draws a dot with its reusable poly table (no garbage per frame)
local function DrawDot(dot, x, y, r, a)
	local poly, unit = dot.poly, dot.unit
	for k = 1, #unit do
		poly[k].x = x + unit[k][1] * r
		poly[k].y = y + unit[k][2] * r
	end
	surface.SetDrawColor(6, 6, 6, a)
	surface.DrawPoly(poly)
end

local function InitDust(decor)
	local r = MakeRNG(777)
	for _, dot in ipairs(decor.dots) do
		dot.unit = MakeUnit(dot.segs)
		dot.ax, dot.ay = SX(r(4, 14)), SY(r(3, 10))
		dot.f1, dot.f2 = r(0.08, 0.3), r(0.15, 0.5)
		dot.p1, dot.p2 = r(0, math.pi * 2), r(0, math.pi * 2)
		dot.px, dot.py = 0, 0
	end
	decor.falling = {}
	decor.nextFall = RealTime() + 1
end


local PANEL = {}

function PANEL:Init()
	local w, h = ScrW(), ScrH()
	self:SetPos(0, 0)
	self:SetSize(w, h)
	self.Search = "" -- (fades in by itself: cl_frac_menu_transitions)
	self.Categories = UI.GetCategories()
	self.Category = table.HasValue(self.Categories, "Gameplay") and "Gameplay" or self.Categories[1]

	self.marginL = SY(90)
	local menu = self

	local ret = K.Button(self, { text = "Return", font = "FracK_Sub", click = function() menu:Return() end })
	ret:SetPos(self.marginL - SY(18), h - SY(92))

	-- Search box
	local search = vgui.Create("DTextEntry", self)
	search:SetPos(self.marginL, SY(206))
	search:SetSize(SY(330), SY(42))
	search:SetFont("FracK_Text")
	search:SetUpdateOnType(true)
	search:SetDrawLanguageID(false)
	function search:Paint(pw, ph)
		surface.SetDrawColor(232, 229, 221, self:HasFocus() and 160 or 50)
		surface.DrawRect(0, ph - 2, pw, 2)
		if self:GetText() == "" then
			draw.SimpleText(Tr("Search settings"), "FracK_Text", SY(4), ph / 2, FAINT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		self:DrawTextEntryText(PALE, Color(150, 40, 36), PALE)
	end
	search.OnChange = function(s)
		self:SetSearch(s:GetValue())
	end
	self.SearchEntry = search

	-- Category list
	local top, bottom = SY(272), h - SY(120)
	local catList = vgui.Create("DPanel", self)
	catList:SetPos(self.marginL - SY(18), top)
	catList:SetSize(SY(370), bottom - top)
	catList.Paint = function() end
	local tall = math.min(SY(56), math.floor((bottom - top) / math.max(#self.Categories, 1)))
	for i, name in ipairs(self.Categories) do
		local label = name == "v golovu" and "To the head" or name
		local btn = K.Button(catList, { text = label, font = "FracK_Sub", tall = tall, wide = SY(370), delay = 0.08 + i * 0.03,
			on = function() return menu.Category == name and menu.Search == "" end,
			click = function() menu:SetCategory(name) end })
		btn:SetPos(0, (i - 1) * tall)
	end

	-- Content (scrolling rows)
	local cx, cy = SY(530), SY(196)
	local scroll = vgui.Create("DScrollPanel", self)
	scroll:SetPos(cx, cy)
	scroll:SetSize(math.min(w - cx - SY(90), SY(1330)), h - cy - SY(70))
	K.Bar(scroll)
	self.Scroll = scroll

	self:Rebuild()
end
function PANEL:AddHeader(text, first)
	local hdr = vgui.Create("DPanel", self.Scroll)
	hdr:Dock(TOP)
	hdr:DockMargin(0, first and 0 or SY(26), 0, SY(10))
	hdr:SetTall(SY(56))
	local dec = K.Dec(Tr(text), 0.02)
	function hdr:Paint(w, h)
		draw.SimpleText(K.DecText(dec), "FracK_Head", SY(16), h / 2, PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
end

-- a smaller heading between rows
function PANEL:AddGroup(text)
	local hdr = vgui.Create("DPanel", self.Scroll)
	hdr:Dock(TOP)
	hdr:DockMargin(0, SY(14), 0, SY(4))
	hdr:SetTall(SY(40))
	local dec = K.Dec(Tr(text), 0.04)
	function hdr:Paint(w, h)
		draw.SimpleText(K.DecText(dec), "FracK_Sub", SY(18), h / 2, Color(190, 72, 62), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
end

function PANEL:AddEmpty(text)
	local lbl = vgui.Create("DPanel", self.Scroll)
	lbl:Dock(TOP)
	lbl:SetTall(SY(60))
	function lbl:Paint(w, h)
		draw.SimpleText(text, "FracK_Text", SY(18), h / 2, FAINT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
end
function PANEL:Rebuild()
	local scroll = self.Scroll
	if not IsValid(scroll) then return end
	scroll:Clear()

	local q = string.Trim(string.lower(self.Search or ""))
	local any = false

	if q == "" then
		if self.Category then
			self:AddHeader(self.Category, true)
			if UI.Pages[self.Category] then
				UI.Pages[self.Category](self, scroll)
				any = true
			end
			local group
			for _, opt in ipairs(UI.CollectOptions(self.Category)) do
				if opt.group and opt.group ~= group then
					group = opt.group
					self:AddGroup(group)
				end
				UI.BuildRow(scroll, opt)
				any = true
			end
		end
		if not any then self:AddEmpty("Nothing here yet.") end
	else
		local first = true
		for _, cat in ipairs(self.Categories) do
			local matched = {}
			for _, opt in ipairs(UI.CollectOptions(cat)) do
				if OptionMatches(opt, q) then matched[#matched + 1] = opt end
			end
			if #matched > 0 then
				self:AddHeader(cat, first)
				first = false
				for _, opt in ipairs(matched) do UI.BuildRow(scroll, opt) end
				any = true
			end
		end
		if not any then self:AddEmpty("No settings match \"" .. self.Search .. "\".") end
	end

	-- staggered fade/slide in
	local i = 0
	for _, child in ipairs(scroll:GetCanvas():GetChildren()) do
		if not child:IsMarkedForDeletion() then -- Clear() removes at end of frame
			i = i + 1
			local delay = math.min(i, 14) * 0.025
			child.wait = delay
			child:SetAlpha(0)
			child:AlphaTo(255, 0.2, delay)
		end
	end

	scroll:GetVBar():SetScroll(0)
end

function PANEL:SetCategory(name)
	self.Category = name
	if self.Search ~= "" then
		self.Search = ""
		if IsValid(self.SearchEntry) then self.SearchEntry:SetText("") end
	end
	self:Rebuild()
end

function PANEL:SetSearch(text)
	text = text or ""
	if text == self.Search then return end
	self.Search = text
	self:Rebuild()
end

-- Shared Fractured background (gradient, lines, ink dust, shockwaves).
-- Other menus get it through UI.ApplyBackground(panel).
function PANEL:DrawBackground(w, h)
	K.Ground(w, h, 0.62, 0.06)

	local t = RealTime()
	local age = t - (self.OpenTime or t)
	local d = self.Decor

	self:DrawSpecks(w, h, t)

	-- scratch lines (react to the cursor) and click shockwaves
	self:DrawStrokes(w, h, t, age)

	self:DrawInk(t, age)
end

-- dust specks drifting upwards
function PANEL:DrawSpecks(w, h, t)
	for _, s in ipairs(self.Decor.specks) do
		local y = (s.y - t * s.sp) % (h + 20) - 10
		local x = s.x + math.sin(t * 0.3 + s.ph) * s.sway
		surface.SetDrawColor(225, 225, 225, s.a * (0.6 + 0.4 * math.sin(t * 0.7 + s.ph)))
		surface.DrawRect(x, y, s.size, s.size)
	end
end

-- ink dust: pop in outwards from each cluster, then wander; plus falling specks
function PANEL:DrawInk(t, age)
	local d = self.Decor
	draw.NoTexture()
	for _, dot in ipairs(d.dots) do
		local pop = (age - dot.delay) / 0.18
		if pop > 0 then
			local r, a = dot.r, dot.a
			if pop < 1 then
				r = r * (pop < 0.7 and pop / 0.7 * 1.25 or 1.25 - (pop - 0.7) / 0.3 * 0.25) -- slight overshoot
				a = a * math.min(1, pop * 2)
			end
			DrawDot(dot, (dot.cx or dot.x) + dot.px, (dot.cy or dot.y) + dot.py, r, a)
		end
	end
	for _, p in ipairs(d.falling) do
		local a = p.a * math.min(1, (t - p.born) / 1.2) * math.Clamp((p.endY - p.y) / (p.endY * 0.25), 0, 1)
		if a > 1 and p.cx then
			DrawDot(p, p.cx + p.px, p.cy + p.py, p.r, a)
		end
	end
end

function PANEL:Paint(w, h)
	K.Ground(w, h, 0.62, 0.06)
	K.Text(K.Say("settings title", Tr("Settings"), 0.1), "FracK_Title", SY(88), SY(62), PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 0.6)
	draw.SimpleText(K.Say("settings sub", Tr(UI.Subtitle), 0.25), "FracK_Text", SY(90), SY(146), SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
end
-- Spring physics for the crack vertices: the cursor pushes them away and drags
-- them along when it moves; they wobble back to rest.
function PANEL:Think()
	local g = self.Decor and self.Decor.strokes
	if not g then return end
	self:UpdateShocks(g.verts)

	local dt = math.Clamp(RealFrameTime(), 0.001, 1 / 30)
	local mx, my = gui.MousePos()
	local lmx, lmy = self.mx or mx, self.my or my
	self.mx, self.my = mx, my
	local mvx = math.Clamp((mx - lmx) / dt, -4000, 4000)
	local mvy = math.Clamp((my - lmy) / dt, -4000, 4000)
	self:UpdateDust(dt, mx, my)

	local R = SX(240)
	local R2 = R * R
	local push = SX(3600)
	local drag = 6
	local stiff, damp = 55, 8
	local lim = SX(90)
	local lim2 = lim * lim

	for _, v in ipairs(g.verts) do
		local ax = -v.ox * stiff - v.vx * damp
		local ay = -v.oy * stiff - v.vy * damp

		local dx, dy = v.x - mx, v.y - my
		local d2 = dx * dx + dy * dy
		if d2 < R2 then
			local d = math.sqrt(d2) + 0.001
			local f = 1 - d / R
			f = f * f * v.k
			ax = ax + (dx / d * push + mvx * drag) * f
			ay = ay + (dy / d * push + mvy * drag) * f
		end

		v.vx = v.vx + ax * dt
		v.vy = v.vy + ay * dt
		v.ox = v.ox + v.vx * dt
		v.oy = v.oy + v.vy * dt

		local o2 = v.ox * v.ox + v.oy * v.oy
		if o2 > lim2 then
			local s = lim / math.sqrt(o2)
			v.ox, v.oy = v.ox * s, v.oy * s
		end

		v.x = v.rx + v.ox
		v.y = v.ry + v.oy
	end
end

-- Clicking the background no longer cracks the glass; the crack now plays
-- when the player clicks Return in a menu (UI.ReturnCrack, further down).
function PANEL:OnMousePressed(code)
end

function PANEL:UpdateDust(dt, mx, my)
	local d = self.Decor
	local t = RealTime()
	local R = SX(160)
	local R2 = R * R
	local pushMax = SX(28)
	local ease = math.min(1, dt * 6)

	local function Push(p, x, y)
		local tx, ty = 0, 0
		local dx, dy = x - mx, y - my
		local d2 = dx * dx + dy * dy
		if d2 < R2 then
			local dist = math.sqrt(d2) + 0.001
			local f = (1 - dist / R) ^ 2 * pushMax
			tx, ty = dx / dist * f, dy / dist * f
		end
		p.px = p.px + (tx - p.px) * ease
		p.py = p.py + (ty - p.py) * ease
	end

	-- wandering splatter dots
	for _, dot in ipairs(d.dots) do
		dot.cx = dot.x + math.sin(t * dot.f1 + dot.p1) * dot.ax + math.sin(t * dot.f2 * 1.7 + dot.p2) * dot.ax * 0.4
		dot.cy = dot.y + math.cos(t * dot.f2 + dot.p2) * dot.ay + math.sin(t * dot.f1 * 1.3 + dot.p1) * dot.ay * 0.4
		Push(dot, dot.cx, dot.cy)
	end

	-- occasionally drop a new speck from the top
	local fall = d.falling
	if #fall < UI.FallingDust and t > d.nextFall then
		d.nextFall = t + math.Rand(0.8, 2.6)
		local w, h = self:GetWide(), self:GetTall()
		local r = math.max(1, math.Rand(0.8, 3.2) * w / 1920)
		local segs = r > 2.5 and 12 or 8
		fall[#fall + 1] = {
			x = math.Rand(0.15, 1) * w, y = -SY(10),
			r = r, segs = segs, poly = CirclePoly(0, 0, 1, segs), unit = MakeUnit(segs),
			vy = SY(math.Rand(10, 32)),
			sway = SX(math.Rand(6, 22)), f = math.Rand(0.2, 0.6), ph = math.Rand(0, math.pi * 2),
			born = t, endY = h * math.Rand(0.4, 0.8), a = math.Rand(140, 220),
			px = 0, py = 0,
		}
	end

	for i = #fall, 1, -1 do
		local p = fall[i]
		p.y = p.y + p.vy * dt
		p.cx = p.x + math.sin(t * p.f + p.ph) * p.sway
		p.cy = p.y
		Push(p, p.cx, p.cy)
		if p.y > p.endY then table.remove(fall, i) end
	end
end

-- Shockwave tuning
UI.Shock = {
	duration = 0.9,  -- seconds
	radius   = 420,  -- px at 1920 wide
	push     = 140,  -- how hard the passing ring nudges the lines (keep small)
	crackHold = 0.06, -- seconds the impact cracks stay whole before breaking apart
	crackLife = 1.3,  -- seconds the broken pieces fly for
}

local function MakeShock(x, y)
	-- a few short jagged cracks out of the impact point
	local cracks = {}
	for i = 1, math.random(6, 9) do
		local ang = math.Rand(0, math.pi * 2)
		local len = SX(math.Rand(30, 85))
		local pts = { 0, 0 }
		local px, py = 0, 0
		for s = 1, 3 do
			ang = ang + math.Rand(-0.4, 0.4)
			px, py = px + math.cos(ang) * len / 3, py + math.sin(ang) * len / 3
			pts[#pts + 1] = px
			pts[#pts + 1] = py
		end
		cracks[i] = pts
	end

	-- slightly uneven ring outline
	local jit = {}
	for k = 1, 72 do jit[k] = math.Rand(-1, 1) end

	-- every crack piece (split in two) plus a little glass grit becomes a fragment
	-- that flies outward, spins and shrinks once the cracks break apart
	local frags = {}
	local function Frag(ax, ay, bx, by)
		local mx, my = (ax + bx) / 2, (ay + by) / 2
		local dist = math.sqrt(mx * mx + my * my) + 0.001
		local speed = SX(math.Rand(35, 120))
		frags[#frags + 1] = {
			mx = mx, my = my, hx = (bx - ax) / 2, hy = (by - ay) / 2,
			vx = mx / dist * speed + SX(math.Rand(-25, 25)),
			vy = my / dist * speed + SY(math.Rand(-25, 25)),
			spin = math.Rand(-5, 5),
			delay = math.Rand(0, 0.03) + dist / SX(4000), -- outer pieces go a split second later
		}
	end
	for _, pts in ipairs(cracks) do
		for j = 1, #pts - 3, 2 do
			local ax, ay, bx, by = pts[j], pts[j + 1], pts[j + 2], pts[j + 3]
			local cx, cy = (ax + bx) / 2 + math.Rand(-2, 2), (ay + by) / 2 + math.Rand(-2, 2)
			Frag(ax, ay, cx, cy)
			Frag(cx, cy, bx, by)
		end
	end
	for g = 1, math.random(8, 14) do -- grit: zero-length fragments drawn as specks
		local a, r = math.Rand(0, math.pi * 2), SX(math.Rand(2, 40))
		local px, py = math.cos(a) * r, math.sin(a) * r
		Frag(px, py, px, py)
	end

	return { x = x, y = y, t = RealTime(), r = 0, cracks = cracks, frags = frags, jit = jit }
end

function PANEL:Shatter(x, y)
	local d = self.Decor
	if not d then return end
	d.shocks[#d.shocks + 1] = MakeShock(x, y)
	UI.PlayGlassShot()
end

-- The ring nudges line points gently as it passes over them.
function PANEL:UpdateShocks(verts)
	local now = RealTime()
	local cfg = UI.Shock
	local R = SX(cfg.radius)
	for _, s in ipairs(self.Decor.shocks) do
		local e = math.min(1, (now - s.t) / cfg.duration)
		local r = EaseOut(e) * R
		local r0 = s.r
		if r > r0 then
			local imp = SX(cfg.push) * (1 - e)
			local r02, r2 = r0 * r0, r * r
			for _, v in ipairs(verts) do
				local dx, dy = v.rx - s.x, v.ry - s.y
				local d2 = dx * dx + dy * dy
				if d2 >= r02 and d2 < r2 then
					local dist = math.sqrt(d2) + 0.001
					v.vx = v.vx + dx / dist * imp * v.k
					v.vy = v.vy + dy / dist * imp * v.k
				end
			end
			s.r = r
		end
	end
end

-- flash, impact cracks breaking into flying pieces, soft uneven rings
function UI.DrawShocks(shocks, t)
	local cfg = UI.Shock
	for i = #shocks, 1, -1 do
		local s = shocks[i]
		local life = t - s.t
		local e = life / cfg.duration
		if life >= math.max(cfg.duration, cfg.crackHold + cfg.crackLife + 0.3) then
			table.remove(shocks, i)
		else
			-- impact cracks: grow out, hold, then break into pieces that scatter
			if life < cfg.crackHold then
				surface.SetDrawColor(235, 240, 245, 190)
				local grow = EaseOut(life / 0.05)
				for _, pts in ipairs(s.cracks) do
					DrawPolyline(pts, false, grow, s.x, s.y)
				end
			else
				local g = SY(70) -- pieces sink a little as they fly
				for _, fr in ipairs(s.frags) do
					local ft = life - cfg.crackHold - fr.delay
					if ft < 0 then ft = 0 end
					local k = ft / cfg.crackLife
					if k < 1 then
						local px = s.x + fr.mx + fr.vx * ft
						local py = s.y + fr.my + fr.vy * ft + 0.5 * g * ft * ft
						local shrink = 1 - k
						local alpha = 200 * math.min(1, (1 - k) * 2.5) -- stays solid, only goes at the very end
						surface.SetDrawColor(235, 240, 245, alpha)
						if fr.hx == 0 and fr.hy == 0 then
							local sz = math.max(1, math.Round(SX(2) * shrink + 0.5))
							surface.DrawRect(px - sz / 2, py - sz / 2, sz, sz)
						else
							local ang = fr.spin * ft
							local c, sn = math.cos(ang), math.sin(ang)
							local hx = (fr.hx * c - fr.hy * sn) * shrink
							local hy = (fr.hx * sn + fr.hy * c) * shrink
							surface.DrawLine(px - hx, py - hy, px + hx, py + hy)
						end
					end
				end
			end
		end

		if life < cfg.duration then
			local r = EaseOut(e) * SX(cfg.radius)
			local fade = (1 - e) ^ 2

			if e < 0.18 then
				local fe = e / 0.18
				draw.NoTexture()
				surface.SetDrawColor(255, 255, 255, (1 - fe) * 150)
				surface.DrawPoly(CirclePoly(s.x, s.y, SX(3) + fe * SX(12), 16))
			end

			local n = #s.jit
			local function Ring(rad, alpha)
				if alpha < 1 or rad < 2 then return end
				surface.SetDrawColor(225, 232, 240, alpha)
				local px, py
				for k = 0, n do
					local rr = rad * (1 + s.jit[k % n + 1] * 0.02)
					local ang = k / n * math.pi * 2
					local nx, ny = s.x + math.cos(ang) * rr, s.y + math.sin(ang) * rr
					if px then surface.DrawLine(px, py, nx, ny) end
					px, py = nx, ny
				end
			end
			Ring(r, 95 * fade)
			Ring(r * 0.88, 35 * fade)
			Ring(r * 0.74, 14 * fade)
		end
	end
end

function PANEL:DrawStrokes(w, h, t, age)
	local d = self.Decor
	local mx, my = self.mx or -10000, self.my or -10000
	local glowR = SX(260)
	local glowR2 = glowR * glowR

	-- current shock rings, so lines can catch the light as one passes
	local shocks, shockBand = {}, SX(28)
	for _, s in ipairs(d.shocks) do
		local e = (t - s.t) / UI.Shock.duration
		if e < 1 then
			shocks[#shocks + 1] = { x = s.x, y = s.y, r = EaseOut(e) * SX(UI.Shock.radius), str = 110 * (1 - e) }
		end
	end

	-- lines draw themselves in on open, sway and flicker, and brighten near the cursor
	for _, ln in ipairs(d.strokes.lines) do
		local prog = EaseOut((age - ln.delay) / 0.9)
		if prog > 0 then
			local ox = math.sin(t * ln.sp + ln.ph) * ln.amp
			local oy = math.cos(t * ln.sp * 0.8 + ln.ph) * ln.amp * 0.6
			local base = ln.a * (0.7 + 0.3 * math.sin(t * ln.sp * 2.5 + ln.ph))
			local pts = ln.pts
			local total = prog * (#pts - 1)

			for s = 1, #pts - 1 do
				if total <= s - 1 then break end
				local a, b = pts[s], pts[s + 1]
				local frac = math.min(1, total - (s - 1))
				local x1, y1 = a.x + ox, a.y + oy
				local x2, y2 = x1 + (b.x - a.x) * frac, y1 + (b.y - a.y) * frac

				local alpha = base
				local dx, dy = x1 - mx, y1 - my
				local d2 = dx * dx + dy * dy
				if d2 < glowR2 then
					local f = 1 - math.sqrt(d2) / glowR
					alpha = math.min(255, base + f * f * 120)
				end

				surface.SetDrawColor(205, 205, 205, alpha)
				surface.DrawLine(x1, y1, x2, y2)
			end
		end
	end

	UI.DrawShocks(d.shocks, t)
end

-- the little crack at the cursor on Return is gone (hg.Kit.Swap is the way out
-- of every menu now); take the hooks of an older copy down on a lua refresh
hg.FracReturnCrack = nil
hook.Remove("VGUIMousePressed", "FracReturnCrack_Click")
hook.Remove("DrawOverlay", "FracReturnCrack")

function PANEL:Return()
	if self.Closing then return end
	self.Closing = true
	hg.Kit.GoBack(self, self.FromPause)
end
-- Background mixin: gives any full-screen panel the settings menu background,
-- cursor-reactive lines, ink dust and click shockwaves.
--   UI.ApplyBackground(panel)   -- in the panel's Init
--   panel:DrawBackground(w, h)  -- first thing in its Paint
-- (it takes over the panel's Think and OnMousePressed)
UI.BackgroundMethods = { "DrawBackground", "DrawStrokes", "DrawSpecks", "DrawInk", "Think", "UpdateDust", "UpdateShocks", "Shatter", "OnMousePressed" }
-- a copy: the settings menu itself no longer has any of it moving behind it
UI.BackgroundPanel = {}
for _, name in ipairs(UI.BackgroundMethods) do UI.BackgroundPanel[name] = PANEL[name] end
PANEL.Think, PANEL.OnMousePressed = nil, nil

function UI.InitBackground(pnl)
	pnl.Decor = BuildDecor(ScrW(), ScrH())
	InitDust(pnl.Decor)
	pnl.OpenTime = RealTime()
end

function UI.ApplyBackground(pnl)
	for _, name in ipairs(UI.BackgroundMethods) do
		pnl[name] = UI.BackgroundPanel[name]
	end
	UI.InitBackground(pnl)
end

-- removed some other way (not via Return): still fade the music out
function PANEL:OnRemove()
	if (UI.Menu == self or not IsValid(UI.Menu)) and not IsValid(MainMenu) then UI.Music.Stop() end
end

vgui.Register("ZSettingsMenu", PANEL, "EditablePanel")

---------------------------------------------------------------------------
-- Menu music (files ship in "fractured content/sound/fractured/music/")
--
--   UI.Music.Play("main")   crossfade to a track (unknown names keep the current one)
--   UI.Music.Stop()         fade everything out
--
-- Add a track for a menu by adding it to UI.Music.Tracks and passing its name
-- as `Track` on the menu option (cl_menu_panel.lua). Tracks loop, pause when
-- faded out, and resume where they left off if replayed within a minute.
-- Volume follows the game's music slider (snd_musicvolume).
---------------------------------------------------------------------------

-- the previous single-track version, if autorefresh left one playing
if IsValid(UI.MusicChannel) then UI.MusicChannel:Stop() UI.MusicChannel = nil end

UI.Music = UI.Music or { chans = {} }
local Music = UI.Music
Music.fading = Music.fading or {} -- old channels still fading out after their track was restarted

Music.Volume = 0.6 -- 0..1, multiplied by the game's music volume
-- Transitions: each track's fade is a 0..1 progress shaped by an equal-power
-- curve, so a crossfade never dips in loudness. The track being left winds
-- down like a tape stopping (pitch and speed sag as it fades); the one coming
-- in spins up to speed from slightly slow.
Music.FadeIn = 0.8  -- progress per second (higher = faster): ~1.25s
Music.FadeOut = 1.1 -- ~0.9s, the length of the tape stop
Music.FadeInFor = { -- per-track fade-in speed, overrides FadeIn
	main = 0.2,      -- main menu: slow fade in (~5s)
}
Music.SpinUp = 2.2      -- how fast an incoming track reaches full speed
Music.SpinFrom = 0.86   -- playback rate it starts at
Music.StopTo = 0.42     -- playback rate the outgoing track sags to

local function FadeCurve(p) return math.sin(math.Clamp(p, 0, 1) * math.pi / 2) end
local function SetRate(ch, r)
	if ch.SetPlaybackRate then ch:SetPlaybackRate(r) end
end
Music.Tracks = {
	main     = "sound/fractured/music/main_menu.mp3",
	settings = "sound/fractured/music/settings_menu.mp3",
	loadout  = "sound/fractured/music/loadout_menu.mp3",
	skills      = "sound/fractured/music/skill_tree.mp3",
	discoveries = "sound/fractured/music/discoveries_menu.mp3",
	credits     = "sound/fractured/music/credits_menu.mp3",
	appearance  = "sound/fractured/music/appearance_menu.mp3",
	discord     = "sound/fractured/music/discord_menu.mp3",
	roundend    = "sound/fractured/music/round_end.mp3",
}

-- Where each song turns back, found by comparing every part of it with every other: at
-- "from" it plays the same bar as at "to", so the jump lands on the same beat and chord and
-- the intro and the fade-out at the end are only heard once / never. over: seconds the two
-- copies are heard together. same: it is the same recording there (added up plainly instead
-- of by loudness, or it would swell). No entry: the whole song, end over start.
Music.Loops = {
	main        = { to = 8.127, from = 114.736, over = 4 },
	settings    = { to = 30.465, from = 106.752, over = 1.2 },
	loadout     = { to = 34.273, from = 77.846, over = 4 },
	skills      = { to = 31.951, from = 101.284, over = 0.8, same = true },
	discoveries = { to = 29.257, from = 139.602, over = 0.8, same = true },
	credits     = { to = 4.133, from = 89.514, over = 1.2 },
	appearance  = { to = 42.957, from = 89.222, over = 1.2 },
	discord     = { to = 49.319, from = 95.771, over = 0.5, same = true },
	roundend    = { to = 24.056, from = 65.738, over = 0.8, same = true },
}

local function MusicTarget()
	local mv = GetConVar("snd_musicvolume")
	return Music.Volume * (mv and mv:GetFloat() or 1)
end

local function LoadTrack(name)
	local c = { vol = 0, loading = true }
	Music.chans[name] = c
	local path = Music.Tracks[name]
	sound.PlayFile(path, "noplay", function(chan, errId, errName)
		c.loading = false
		if not IsValid(chan) then
			print("[Fractured] couldn't load music " .. path .. ": " .. tostring(errName or errId))
			return
		end
		if Music.chans[name] ~= c then chan:Stop() return end -- replaced while loading
		Music.ours[chan] = true
		c.chan = chan
		-- fractured: no engine looping (it cut hard from the last note to the
		-- first); the Think loop crossfades into a fresh copy instead
		chan:EnableLooping(false)
		chan:SetVolume(0)
		if Music.current == name then chan:Play() end
	end)
end

-- Seamless loop: shortly before the end a second copy of the track is loaded,
-- then started from the top and crossfaded in (equal power) while the old copy
-- fades out, so the song rolls over instead of jumping back.
Music.LoopXFade = 2.5 -- seconds of overlap
Music.LoopLead = 8    -- start loading the next copy this long before the end
Music.loopFading = Music.loopFading or {}

local function PrepareLoop(name, c)
	if c.next or c.nextLoading then return end
	c.nextLoading = true
	sound.PlayFile(Music.Tracks[name], "noplay", function(chan)
		c.nextLoading = false
		if not IsValid(chan) then return end
		if Music.chans[name] ~= c then chan:Stop() return end
		Music.ours[chan] = true
		chan:EnableLooping(false)
		chan:SetVolume(0)
		c.next = chan
	end)
end

local function RollLoop(c, over, same)
	local old = c.chan
	Music.loopFading[#Music.loopFading + 1] = { chan = old, p = 0, over = over, same = same }
	c.chan, c.next, c.synced = c.next, nil, nil
	c.loopIn, c.over, c.same = 0, over, same
end

-- The next copy already runs, unheard, a moment before it is needed: a stream starts a
-- little late, and here that would be a stumble in the beat. It is run a touch faster until
-- the two are in step.
local function SyncLoop(c, ch, L, t)
	local begin = L.from - L.over / 2
	local n = c.next
	if not c.synced then
		if t < begin - 2.5 then return end
		n:SetVolume(0)
		n:SetTime(t - L.from + L.to)
		n:Play()
		c.synced = true
	else
		c.late = (t - L.from + L.to) - n:GetTime()
		SetRate(n, 1 + math.Clamp(c.late * 3, -0.25, 0.25))
	end
	if t >= begin then
		SetRate(n, 1)
		RollLoop(c, L.over, L.same)
	end
end

-- Switches to a track; it always starts from the beginning (unless it's already
-- the one playing). Unknown names keep the current music.
function Music.Play(name)
	if name and not Music.Tracks[name] then return end
	if name and Music.current == name then return end
	Music.current = name
	if not name then return end

	local c = Music.chans[name]
	-- menu tracks never restart: coming back to a menu picks its song up where
	-- it was (fading back in if it was still fading out). The round-end song is
	-- not a menu and still starts from the top every round.
	if name ~= "roundend" and c and IsValid(c.chan) and not c.restart then
		if c.chan:GetState() ~= GMOD_CHANNEL_PLAYING then c.chan:Play() end
		return
	end
	if c and IsValid(c.chan) then
		if c.chan:GetState() == GMOD_CHANNEL_PLAYING and (c.vol or 0) > 0 then
			-- still fading out from last time: let that finish on its own, start a fresh copy
			Music.fading[#Music.fading + 1] = c
			LoadTrack(name)
		else
			c.restart = nil
			c.chan:SetTime(0)
			c.vol = 0
			c.chan:SetVolume(0)
			c.chan:Play()
		end
		return
	end
	if c and c.loading then return end
	LoadTrack(name)
end

function Music.Stop()
	Music.Play(nil)
end

-- The menus were left for real (back to the game): every song starts from the
-- top next time. Moving between menus doesn't call this, so songs carry on.
function Music.ResetAll()
	for _, c in pairs(Music.chans) do c.restart = true end
	Music.Stop()
end

---------------------------------------------------------------------------
-- Menu music overrides in-game music: while a menu track is playing, every
-- other non-3D sound stream (round music, dynamic music, mode themes...) is
-- faded to silence and comes back when the menu music stops. World (3D)
-- sounds like radios are left alone.
---------------------------------------------------------------------------
Music.ours = Music.ours or setmetatable({}, { __mode = "k" })    -- our menu channels
Music.others = Music.others or setmetatable({}, { __mode = "k" })  -- other streams -> volume they asked for
Music.duck = Music.duck or 1 -- 1 = others at full volume, 0 = silenced
Music.DuckSpeed = 1.6        -- per second

local AudioMeta = FindMetaTable("IGModAudioChannel")
if AudioMeta and not AudioMeta.FracRawSetVolume then
	AudioMeta.FracRawSetVolume = AudioMeta.SetVolume
	AudioMeta.SetVolume = function(self, vol)
		local M = hg and hg.settingsUI and hg.settingsUI.Music
		if M and not M.ours[self] and M.others[self] ~= nil then
			M.others[self] = vol
			vol = vol * M.duck
		end
		return AudioMeta.FracRawSetVolume(self, vol)
	end
end

local function TrackStream(chan)
	if not IsValid(chan) or Music.ours[chan] then return end
	local ok, is3d = pcall(chan.Is3D, chan)
	if ok and is3d then return end
	Music.others[chan] = chan:GetVolume()
	if Music.duck < 1 then AudioMeta.FracRawSetVolume(chan, Music.others[chan] * Music.duck) end
end

-- catch every stream other code opens from now on
if not sound.FracRawPlayFile then
	sound.FracRawPlayFile, sound.FracRawPlayURL = sound.PlayFile, sound.PlayURL
	sound.PlayFile = function(path, flags, cb, ...)
		return sound.FracRawPlayFile(path, flags, function(chan, ...)
			TrackStream(chan)
			if cb then return cb(chan, ...) end
		end, ...)
	end
	sound.PlayURL = function(url, flags, cb, ...)
		return sound.FracRawPlayURL(url, flags, function(chan, ...)
			TrackStream(chan)
			if cb then return cb(chan, ...) end
		end, ...)
	end
end

---------------------------------------------------------------------------
-- Game sounds (footsteps, gunfire, doors...) aren't streams, so they're
-- lowered as they're played instead, by the same amount as the music duck.
-- (GMod blocks Lua from changing volume_sfx, so that can't be used.)
---------------------------------------------------------------------------
hook.Add("EntityEmitSound", "FracSettings_MenuDuck", function(data)
	local duck = Music.duck or 1
	if duck >= 1 then return end
	data.Volume = (data.Volume or 1) * duck
	if data.Volume <= 0.02 then return false end
	return true
end)

-- an earlier version lowered volume_sfx and saved it here; clear that out
cookie.Delete("frac_menu_sfxvol")
hook.Add("Think", "FracSettings_Music", function()
	local dt = RealFrameTime()

	-- duck the in-game music (and, through the hook above, game sounds) while a menu track plays
	local duckTarget = Music.current and 0 or 1
	if Music.duck ~= duckTarget then
		Music.duck = math.Approach(Music.duck, duckTarget, dt * Music.DuckSpeed)
		for chan, want in pairs(Music.others) do
			if IsValid(chan) then AudioMeta.FracRawSetVolume(chan, (want or 1) * Music.duck)
			else Music.others[chan] = nil end
		end
	end

	for name, c in pairs(Music.chans) do
		local ch = c.chan
		if IsValid(ch) then
			local on = Music.current == name
			-- loop: some streams stop at the end even with looping on, so start
			-- them again from the top
			if on then
				local len = ch:GetLength() or 0
				local st = ch:GetState()
				local left = len > 0 and (len - ch:GetTime()) or math.huge
				-- only tracks long enough to overlap get the crossfade
				local canX = len > Music.LoopXFade * 3
				local L = Music.Loops[name]
				local t = ch:GetTime()
				if L and (len < L.from + 1 or t > L.from + 1) then L = nil end -- another file, or missed it
				if L and t >= L.from - Music.LoopLead then PrepareLoop(name, c) end
				if canX and left <= Music.LoopLead then PrepareLoop(name, c) end
				if L and IsValid(c.next) and st == GMOD_CHANNEL_PLAYING then
					SyncLoop(c, ch, L, t)
					ch = c.chan
				elseif not L and canX and left <= Music.LoopXFade and IsValid(c.next) and st == GMOD_CHANNEL_PLAYING then
					c.next:SetTime(0)
					c.next:SetVolume(0)
					c.next:Play()
					RollLoop(c, Music.LoopXFade)
					ch = c.chan
				elseif st == GMOD_CHANNEL_STOPPED or left <= 0.05 then
					-- fallback (next copy not ready / short track): plain restart
					ch:SetTime(0)
					ch:Play()
				end
			end
			-- c.vol is the fade progress (0..1); loudness follows the curve
			local speed = on and (Music.FadeInFor[name] or Music.FadeIn) or Music.FadeOut
			c.vol = math.Approach(math.min(c.vol or 0, 1), on and 1 or 0, dt * speed)
			-- a copy that just rolled over fades in over the loop crossfade
			if c.loopIn and c.loopIn < 1 then
				c.loopIn = math.min(c.loopIn + dt / (c.over or Music.LoopXFade), 1)
			end
			ch:SetVolume(MusicTarget() * FadeCurve(c.vol) * (c.same and (c.loopIn or 1) or FadeCurve(c.loopIn or 1)))
			if on then
				-- spin up from slightly slow (round-end music just plays)
				c.spin = math.Approach(c.spin or (name == "roundend" and 1 or 0), 1, dt * Music.SpinUp)
				SetRate(ch, 1 - (1 - Music.SpinFrom) * (1 - c.spin) ^ 2)
			else
				-- tape stop: speed sags as it fades
				if c.synced then
					c.synced = nil
					if IsValid(c.next) then c.next:Pause() end
				end
				c.spin = 0
				SetRate(ch, Music.StopTo + (1 - Music.StopTo) * c.vol ^ 0.6)
			end
			if not on and c.vol <= 0 and ch:GetState() == GMOD_CHANNEL_PLAYING then
				ch:Pause()
				SetRate(ch, 1)
			end
		end
	end
	for i = #Music.fading, 1, -1 do
		local c = Music.fading[i]
		if IsValid(c.chan) then
			c.vol = math.Approach(math.min(c.vol or 0, 1), 0, dt * Music.FadeOut)
			c.chan:SetVolume(MusicTarget() * FadeCurve(c.vol))
			SetRate(c.chan, Music.StopTo + (1 - Music.StopTo) * c.vol ^ 0.6)
			if c.vol <= 0 then
				c.chan:Stop()
				if IsValid(c.next) then c.next:Stop() c.next = nil end -- unused loop copy
				table.remove(Music.fading, i)
			end
		else
			table.remove(Music.fading, i)
		end
	end
	-- old copies from a loop rollover: equal-power fade out, no pitch change
	for i = #Music.loopFading, 1, -1 do
		local f = Music.loopFading[i]
		if IsValid(f.chan) then
			f.p = math.min(f.p + dt / (f.over or Music.LoopXFade), 1)
			f.base = f.base or f.chan:GetVolume()
			f.chan:SetVolume(f.base * (f.same and 1 - f.p or math.cos(f.p * math.pi / 2))) -- ours: never ducked
			if f.p >= 1 then f.chan:Stop() table.remove(Music.loopFading, i) end
		else
			table.remove(Music.loopFading, i)
		end
	end
end)
---------------------------------------------------------------------------
-- Opening
---------------------------------------------------------------------------

function hg.OpenSettingsMenu(opts)
	opts = opts or {}
	if IsValid(UI.Menu) then UI.Menu:Remove() end

	local menu = vgui.Create("ZSettingsMenu")
	menu.FromPause = opts.fromPause and true or false
	if opts.category then menu:SetCategory(opts.category) end
	menu:MakePopup()
	UI.Menu = menu
	UI.Music.Play("settings")
	return menu
end

concommand.Add("hg_settings", function()
	hg.OpenSettingsMenu()
end)

-- Escape while the menu is open goes back instead of opening the pause menu on top.
hook.Add("OnShowZCityPause", "FracSettingsMenu", function()
	if IsValid(UI.Menu) then
		UI.Menu:Return()
		return false
	end
end)
