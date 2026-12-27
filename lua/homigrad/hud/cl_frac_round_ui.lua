-- Fractured round HUD pieces shared by the deathmatch style modes:
--   hg.RoundTimer(id, label, endsAt, total, y)   the clock (rolling digits, a bar
--                                                that runs out, red at the end)
--   hg.StagePlate(id, data)                      gun game / brawl progress
-- Both are called every frame from a mode's HUDPaint. y = top edge in pixels.

hg = hg or {}

local function U(n) return math.floor(n * ScrH() / 1080) end

local function Fonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight)
		surface.CreateFont(name, { font = face, size = math.max(12, U(size)), weight = weight or 400, antialias = true, extended = true })
	end
	mk("FracRT_Clock", 44, 500)
	mk("FracRT_Title", 26, 500)
	mk("FracRT_Body", 19, 400)
	mk("FracRT_Tag", 14, 400)
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracRT_Fonts", Fonts)

local function T(s) return hg.LangTranslate and hg.LangTranslate(s) or s end
local function Upper(s)
	return hg.InspectUI and hg.InspectUI.Upper(s) or string.upper(s)
end
local function Out(x)
	x = math.Clamp(x, 0, 1)
	return 1 - (1 - x) ^ 3
end

local function Plate(x, y, w, h, a)
	surface.SetDrawColor(8, 8, 9, 200 * a)
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(255, 255, 255, 30 * a)
	surface.DrawOutlinedRect(x, y, w, h, 1)
end

---------------------------------------------------------------------------
-- the clock
---------------------------------------------------------------------------
local clocks = {}

function hg.RoundTimer(id, label, endsAt, total, y)
	local now, rt = CurTime(), RealTime()
	local left = math.max(0, endsAt - now)
	local c = clocks[id]
	if not c or rt - c.seen > 1 then
		c = { born = rt, seen = rt, chars = {} }
		clocks[id] = c
	end
	c.seen = rt

	local open = Out((rt - c.born) / 0.45)
	local sec = math.ceil(left)
	local text = string.format("%02d:%02d", math.floor(sec / 60), sec % 60)
	local last = left <= 10
	local soon = left <= 30
	-- the last seconds beat
	local beat = last and left > 0 and (left % 1) ^ 3 or 0

	surface.SetFont("FracRT_Clock")
	local cellW = 0
	for d = 0, 9 do cellW = math.max(cellW, (surface.GetTextSize(tostring(d)))) end
	local _, cellH = surface.GetTextSize("0")
	local colonW = surface.GetTextSize(":") + U(4)
	local inner = cellW * 4 + colonW
	local w, h = inner + U(44), cellH + U(30)
	local cx = math.floor(ScrW() / 2)
	y = math.floor((y or U(14)) - (1 - open) * U(30))
	local x = cx - math.floor(w / 2)

	Plate(x, y, w, h, open)
	if beat > 0 then
		surface.SetDrawColor(170, 30, 30, 60 * beat * open)
		surface.DrawRect(x, y, w, h)
	end

	draw.SimpleText(Upper(T(label)), "FracRT_Tag", cx, y + U(6), Color(140, 140, 140, 255 * open), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)

	-- digits roll upwards when they change
	local g = soon and 1 - math.Clamp((30 - left) / 20, 0, 1) * 0.72 or 1
	local col = Color(235, 235 * g, 235 * g, 255 * open)
	local dx, dy = cx - math.floor(inner / 2), y + U(20)
	render.SetScissorRect(x, dy, x + w, dy + cellH, true)
	for i = 1, #text do
		local ch = string.sub(text, i, i)
		local s = c.chars[i]
		if not s then
			s = { cur = ch, at = 0 }
			c.chars[i] = s
		elseif s.cur ~= ch then
			s.old, s.cur, s.at = s.cur, ch, rt
		end
		local cw = ch == ":" and colonW or cellW
		local k = Out((rt - s.at) / 0.28)
		local mid = dx + math.floor(cw / 2)
		if k < 1 and s.old then
			draw.SimpleText(s.old, "FracRT_Clock", mid, dy - cellH * k, Color(col.r, col.g, col.b, col.a * (1 - k)), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end
		draw.SimpleText(ch, "FracRT_Clock", mid, dy + cellH * (1 - k), Color(col.r, col.g, col.b, col.a * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		dx = dx + cw
	end
	render.SetScissorRect(0, 0, 0, 0, false)

	-- what's left of the round: shrinks towards the middle
	local f = total and total > 0 and math.Clamp(left / total, 0, 1) or 0
	local bw = math.floor((w - U(20)) * f * open)
	local by = y + h - U(6)
	surface.SetDrawColor(255, 255, 255, 26 * open)
	surface.DrawRect(x + U(10), by, w - U(20), math.max(1, U(2)))
	surface.SetDrawColor(col.r, col.g, col.b, 210 * open)
	surface.DrawRect(cx - math.floor(bw / 2), by, bw, math.max(1, U(2)))
	return y + h
end

---------------------------------------------------------------------------
-- progress through the weapons
-- d: title, stage, total, weapon, next (string), kills, need (optional), y
---------------------------------------------------------------------------
local stages = {}

function hg.StagePlate(id, d)
	local rt = RealTime()
	local s = stages[id]
	if not s or rt - s.seen > 1 then
		s = { born = rt, seen = rt, stage = d.stage, at = 0 }
		stages[id] = s
	end
	s.seen = rt
	if s.stage ~= d.stage then
		s.up = (d.stage or 0) > (s.stage or 0)
		s.stage, s.at = d.stage, rt
	end
	local open = Out((rt - s.born) / 0.5)
	local flash = 1 - math.Clamp((rt - s.at) / 0.9, 0, 1)

	-- a torn strip with the weapon on it; a new one is painted over the old
	local K = hg.Kit
	local weapon = T(d.weapon or "")
	surface.SetFont("FracK_Large")
	local tw, th = surface.GetTextSize(weapon)
	local iw = d.class and hg.RoundKills and hg.RoundKills.Icon(d.class, 0, 0, 1, 1, 0) and U(124) or 0
	local w = math.max(U(400), tw + iw + U(84))
	local h = U(112)
	local cx = math.floor(ScrW() / 2)
	local x = cx - math.floor(w / 2)
	local y = math.floor(d.y + U(6) - (1 - open) * U(20))
	local a = 255 * open
	K.Plate(x, y, w, h, a * 0.93, 2)
	if flash > 0 then
		if s.up then K.Glow(cx, y + h * 0.42, w * 0.55, h * 0.7, 236, 230, 216, 60 * flash * open)
		else K.Glow(cx, y + h * 0.42, w * 0.55, h * 0.7, 170, 24, 18, 90 * flash * open) end
	end

	draw.SimpleText(T(d.title) .. "  " .. d.stage, "FracK_Small", x + U(16), y + U(12), Color(206, 202, 194, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(T("of") .. "  " .. d.total, "FracK_Small", x + w - U(16), y + U(12), Color(140, 137, 131, a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	-- the new weapon comes in on a stroke that dries away again
	local age = rt - s.at
	local k = Out(age / 0.35)
	local ty = y + U(50)
	local wet = s.at > 0 and Out(age / 0.3) * (1 - math.Clamp((age - 0.9) / 0.5, 0, 1)) or 0
	local tx = cx - (tw + iw) / 2 + iw
	if wet > 0 then K.Stroke(tx - iw - U(24), ty - th * 0.62, (tw + iw) * 1.12 + U(60), th * 1.24, Out(age / 0.3), 222, 217, 206, 235 * wet * open) end
	if iw > 0 then hg.RoundKills.Icon(d.class, tx - iw, ty - U(29) + U(14) * (1 - k), iw - U(14), U(58), a * k * (1 - wet * 0.35)) end
	local v = Lerp(math.Clamp(wet * 1.6, 0, 1), 238, 18)
	draw.SimpleText(K.Say("stage_" .. id, weapon, 0, 0.3), "FracK_Large", tx, ty, Color(v, v * 0.98, v * 0.94, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	draw.SimpleText(T(d.next or ""), "FracK_Note", x + U(16), y + U(78), Color(165, 161, 154, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(T("Kills") .. "  " .. tostring(d.kills or 0), "FracK_Note", x + w - U(16), y + U(78), Color(206, 202, 194, a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

	-- one mark per weapon: done, current, still to come
	local n = math.max(d.total, 1)
	local gap = n > 40 and 0 or U(3)
	local seg = (w - U(32) - gap * (n - 1)) / n
	for i = 1, n do
		local on = i < d.stage and 170 or i == d.stage and (190 + 65 * math.abs(math.sin(rt * 3))) or 34
		local last = i == n and i > d.stage
		surface.SetDrawColor(last and 190 or 236, last and 44 or 231, last and 34 or 220, (last and 120 or on) * open)
		surface.DrawRect(x + U(16) + (i - 1) * (seg + gap), y + h - U(14), math.max(1, seg), U(4))
	end
	return y + h
end

-- "get ready" with the seconds, in the middle of the screen
function hg.ReadyCount(text, endsAt)
	local left = endsAt - CurTime()
	if left <= 0 then return end
	local a = math.Clamp(left / 0.3, 0, 1)
	local cx, cy = ScrW() / 2, ScrH() * 0.4
	local pop = (left % 1) ^ 4
	draw.SimpleText(Upper(T(text)), "FracRT_Body", cx, cy, Color(170, 170, 170, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
	draw.SimpleText(math.ceil(left), "FracRT_Clock", cx, cy + U(4) - U(6) * pop, Color(240, 240, 240, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	local w = U(150) * math.Clamp(left % 1, 0, 1)
	surface.SetDrawColor(255, 255, 255, 120 * a)
	surface.DrawRect(cx - w / 2, cy + U(56), w, math.max(1, U(1)))
end
