-- XP by the round. Two things show it:
--   hg.DrawXPRounds(parent)  the page behind the XP button of "Your record" in the skill
--                            tree: the last rounds one by one, what each part of them paid,
--                            and what pays how much
--   the strip at the bottom of every round end: a new level or not, what was earned, why
-- The account itself is kept on the server (xp/sv_xp_stats.lua, XP.Note)

local K = hg.Kit
local U = K.U
local PALE, SOFT, FAINT = Color(232, 229, 221), Color(160, 156, 149), Color(118, 115, 109)
local INK, INKSOFT, RED = Color(26, 23, 21), Color(92, 84, 76), Color(150, 30, 26)

K.Fonts("FracXPRounds", function(mk)
	mk("FracXP_Level", 96, 400, K.HEAD)
	mk("FracXP_Sum", 58, 400, K.HEAD)
	mk("FracXP_Value", 28, 400, K.HEAD)
	mk("FracXP_Note", 20, 400, nil, true)
end)

local ROLE = { innocent = "Innocent", traitor = "Traitor", hero = "Hero", police = "Police", seeker = "Seeker", hider = "Hider" }

local function Money(n) return (n < 0 and "-$" or "$") .. string.Comma(math.abs(math.Round(n))) end
local function A(c, k) return Color(c.r, c.g, c.b, 255 * k) end

-- what a line of the account is called: in a table, and in a sentence
local NAME = {
	kill = { "Kills", "kill", "kills" },
	target = { "They were a higher level", "higher level than you", "higher level than you" },
	head = { "Headshots", "headshot", "headshots" },
	melee = { "Up close", "up close", "up close" },
	far = { "Long shots", "long shot", "long shots" },
	chain = { "One after another", "in quick succession", "in quick succession" },
	streak = { "Killing streak", "streak", "streaks" },
	assist = { "Helped with", "assist", "assists" },
	level = { "New level", "new level", "new levels" },
}
local ORDER = { kill = 1, head = 2, melee = 3, far = 4, chain = 5, streak = 6, target = 7, assist = 8, level = 9 }

local function RowsOf(e)
	local out = {}
	for _, r in ipairs(e and e.rows or {}) do
		out[#out + 1] = { key = tostring(r[1]), n = tonumber(r[2]) or 1, xp = tonumber(r[3]) or 0, money = tonumber(r[4]) or 0 }
	end
	table.sort(out, function(a, b) return (ORDER[a.key] or 50) < (ORDER[b.key] or 50) end)
	return out
end

-- from which level to which
local function Levels(e)
	local from = tonumber(e.from) or 0
	return XP.LevelForXP(from), XP.LevelForXP(from + (tonumber(e.xp) or 0))
end

---------------------------------------------------------------------------
-- what pays how much, straight from the numbers the server pays by (sh_xp.lua)
---------------------------------------------------------------------------
local function Prices()
	local C = XP.Config
	local function X(n) return "+" .. n .. " xp" end
	return {
		{ "A kill", C.BaseKillXP .. " xp", Money(C.FractureBaseKill) },
		{ "with a headshot", X(C.HeadshotBonus), "+" .. Money(C.FractureHeadshot) },
		{ "with a melee weapon or your hands", X(C.MeleeBonus), "+" .. Money(C.FractureMelee) },
		{ "from further than " .. math.Round(C.LongshotDist / 39.37) .. " m", X(C.LongshotBonus), "+" .. Money(C.FractureLongshot) },
		{ "2nd within " .. C.MultikillWindow .. " seconds", X(C.MultikillBonus[1]), "+" .. Money(C.FractureMultikillBonus[1]) },
		{ "3rd", X(C.MultikillBonus[2]), "+" .. Money(C.FractureMultikillBonus[2]) },
		{ "4th", X(C.MultikillBonus[3]), "+" .. Money(C.FractureMultikillBonus[3]) },
		{ "5th and every one after", X(C.MultikillBonus[4]), "+" .. Money(C.FractureMultikillBonus[4]) },
		{ "every " .. C.StreakEvery .. "th without dying", X(C.StreakBonus), "+" .. Money(C.FractureStreakBonus) },
		{ "for each level they are above you", X(math.Round(C.BaseKillXP * C.VictimLevelScale)), "" },
		{ "Helping with a kill", C.AssistXP .. " xp", Money(C.FractureAssist) },
		{ "Reaching a new level", "", Money(C.LevelReward) .. " x level" },
	}
end

---------------------------------------------------------------------------
-- the page
---------------------------------------------------------------------------
local PAGE = {}
function PAGE:Init()
	self.at, self.pickAt = RealTime(), RealTime()
	self.pick = 1
	self.hover = {}
	self:SetCursor("arrow")
	if hg.AskXPRecord then hg.AskXPRecord() end
end

-- this round (if you may see it) and then the last ones
function PAGE:List()
	local r, at = nil, 0
	if hg.XPRecord then r, at = hg.XPRecord() end
	if not r then return end
	if self.listAt ~= at then
		self.listAt = at
		local out = {}
		if istable(r.live) then out[1] = { e = r.live, now = true } end
		for _, e in ipairs(istable(r.paid) and r.paid or {}) do out[#out + 1] = { e = e } end
		self.list, self.hidden = out, r.hidden
		self.pick = math.Clamp(self.pick, 1, math.max(#out, 1))
	end
	return self.list
end

local ROW = 62
function PAGE:Think()
	-- a round that is still going on keeps paying while you watch
	if RealTime() > (self.askAt or self.at + 4) then
		self.askAt = RealTime() + 4
		if self.list and self.list[1] and self.list[1].now and hg.AskXPRecord then hg.AskXPRecord() end
	end
	local over
	local mx, my = self:ScreenToLocal(gui.MouseX(), gui.MouseY())
	if self:IsHovered() and self.list and mx < (self.leftW or 0) then
		local i = math.floor((my - (self.listY or 0)) / U(ROW)) + 1
		if self.list[i] and my >= (self.listY or 0) and i <= (self.fits or 0) then over = i end
	end
	if over ~= self.over then
		self.over = over
		self:SetCursor(over and "hand" or "arrow")
	end
end

function PAGE:OnMousePressed()
	if self.over and self.over ~= self.pick then
		self.pick, self.pickAt = self.over, RealTime()
		surface.PlaySound("fractured/cards/card_select_pcm.wav")
	end
end

local function When(e, now)
	if now then return "This round" end
	local d = os.time() - (tonumber(e.at) or 0)
	if d < 90 then return "Just now" end
	if d < 3600 then return math.Round(d / 60) .. " minutes ago" end
	if d < 86400 then local n = math.Round(d / 3600) return n .. (n == 1 and " hour ago" or " hours ago") end
	return os.date("%d %B", tonumber(e.at) or 0)
end

function PAGE:Paint(w, h)
	if not IsValid(LocalPlayer()) then return end
	local t = RealTime() - self.at
	local list = self:List()
	local old = DisableClipping(true)
	local gap = U(56)
	local c1, c2 = math.floor(w * 0.25), math.floor(w * 0.39)
	local x2 = c1 + gap
	local x3 = x2 + c2 + gap
	local c3 = w - x3
	self.leftW = c1

	-- the rounds
	local a = K.Out(t / 0.4)
	draw.SimpleText("Rounds", "FracK_Text", 0, U(6), Color(150, 146, 139, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	local y = U(44)
	if self.hidden then
		for _, line in ipairs(K.Wrap("This round can be looked at once you are dead or watching.", "FracXP_Note", c1)) do
			draw.SimpleText(line, "FracXP_Note", 0, y, A(FAINT, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			y = y + U(25)
		end
		y = y + U(12)
	end
	self.listY = y
	if not list then
		draw.SimpleText(K.Say("xp wait", t > 4 and "The server does not answer" or "Looking it up", 0.1), "FracK_Text", 0, y, SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	elseif #list == 0 then
		for i, line in ipairs(K.Wrap("Nothing written down yet. Finish a round and it shows up here.", "FracXP_Note", c1)) do
			draw.SimpleText(line, "FracXP_Note", 0, y + (i - 1) * U(25), A(FAINT, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
	else
		self.fits = math.floor((h - y) / U(ROW))
		for i = 1, math.min(#list, self.fits) do
			local it = list[i]
			local e = it.e
			local k = K.Out((t - 0.08 - i * 0.04) / 0.4)
			local on = self.pick == i
			self.hover[i] = K.To(self.hover[i] or 0, (on or self.over == i) and 1 or 0, 14)
			local hv = self.hover[i]
			local ry = y + (i - 1) * U(ROW)
			if on then K.Stroke(-U(14), ry + U(4), c1 + U(24), U(ROW) - U(8), K.Out((RealTime() - self.pickAt) / 0.35), 172, 32, 27, 215 * k) end
			local v = Lerp(hv, 176, 242)
			local shift = U(8) * hv
			draw.SimpleText(When(e, it.now), "FracK_Text", shift, ry + U(10), Color(v, v * 0.985, v * 0.95, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			local sub = tostring(e.mode or "")
			if ROLE[e.role] then sub = sub ~= "" and sub .. ", " .. string.lower(ROLE[e.role]) or ROLE[e.role] end
			if it.now then sub = "Still going" end
			local sv = Lerp(hv, 120, on and 226 or 160)
			draw.SimpleText(K.Fit(sub, "FracXP_Note", c1 - U(130)), "FracXP_Note", shift, ry + U(34), Color(sv, sv * 0.985, sv * 0.95, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText("+" .. string.Comma(tonumber(e.xp) or 0), "FracXP_Value", c1 - U(6), ry + U(ROW) / 2, Color(v, v * 0.985, v * 0.95, 255 * k), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end

	-- the one that is picked: its account, on paper
	local it = list and list[self.pick]
	local pt = RealTime() - math.max(self.pickAt, self.at)
	local pk = K.Out((pt - 0.05) / 0.4)
	K.Tilt(self, x2 + c2 / 2, h / 2, 0.5 + (1 - pk) * 1.6, 1 + (1 - pk) * 0.02)
	K.Paper(x2, (1 - pk) * U(30), c2, h, 221, 216, 203, 255 * a, 5, 1.5)
	local pad = U(40)
	local px, pr = x2 + pad, x2 + c2 - pad
	if it then
		local e = it.e
		local rows = RowsOf(e)
		local xp, money = tonumber(e.xp) or 0, tonumber(e.money) or 0
		local count = K.Out((pt - 0.1) / 0.6)
		local title = it.now and "This round so far" or self.pick == (list[1].now and 2 or 1) and "Last round" or When(e)
		draw.SimpleText(K.Say("xp title", title, 0.05), "FracK_Text", px, U(30), INKSOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText("+" .. string.Comma(math.Round(xp * count)) .. " xp", "FracXP_Sum", px, U(58), INK, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText("+" .. Money(money * count), "FracXP_Sum", pr, U(58), RED, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		-- the level before and after
		local l1, l2 = Levels(e)
		local _, into, need = XP.LevelForXP((tonumber(e.from) or 0) + xp)
		local ltxt = l2 > l1 and ("Level " .. l1 .. " became level " .. l2) or ("Stayed level " .. l2)
		draw.SimpleText(ltxt, "FracK_Text", px, U(130), l2 > l1 and RED or INK, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		if need > 0 then draw.SimpleText(string.Comma(need - into) .. " xp short of level " .. (l2 + 1), "FracXP_Note", pr, U(134), INKSOFT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP) end
		K.Stroke(px - U(8), U(162), pr - px + U(16), U(20), 1, 92, 84, 76, 60)
		K.Stroke(px - U(8), U(162), pr - px + U(16), U(20), math.max(need > 0 and into / need or 1, 0.02) * K.InOut((pt - 0.25) / 0.7), 172, 32, 27, 255)
		-- why
		local ty = U(212)
		local cx, cm = pr - U(150), pr
		draw.SimpleText("What for", "FracXP_Note", px, ty, INKSOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText("xp", "FracXP_Note", cx, ty, INKSOFT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		draw.SimpleText("fracture$", "FracXP_Note", cm, ty, INKSOFT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		ty = ty + U(32)
		if #rows == 0 then
			for i, line in ipairs(K.Wrap("Nothing. Only kills and helping with them pay, and there were none of those.", "FracK_Text", pr - px)) do
				draw.SimpleText(line, "FracK_Text", px, ty + U(12) + (i - 1) * U(30), INK, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			end
		end
		local rh = math.min(U(46), math.floor((h - ty - U(40)) / math.max(#rows, 1)))
		for i, r in ipairs(rows) do
			local k = K.Out((pt - 0.2 - i * 0.06) / 0.4)
			local ry = ty + (i - 0.5) * rh
			local n = NAME[r.key] and NAME[r.key][1] or r.key
			surface.SetDrawColor(INKSOFT.r, INKSOFT.g, INKSOFT.b, 60 * k)
			surface.DrawRect(px, ry - rh / 2, (pr - px) * k, 1)
			draw.SimpleText(n, "FracK_Text", px, ry, A(INK, k), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			if r.n > 1 then draw.SimpleText("x " .. r.n, "FracXP_Note", px + K.TextW(n, "FracK_Text") + U(12), ry + U(1), A(RED, k), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
			draw.SimpleText(r.xp > 0 and "+" .. string.Comma(math.Round(r.xp * k)) or "-", "FracXP_Value", cx, ry, A(INK, k), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			draw.SimpleText(r.money > 0 and "+" .. Money(r.money * k) or "-", "FracXP_Value", cm, ry, A(INK, k), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end
	K.TiltEnd()

	-- what pays how much
	draw.SimpleText("What pays how much", "FracK_Text", x3, U(6), Color(150, 146, 139, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	self.prices = self.prices or Prices()
	local note = K.Wrap("The extras come on top of the kill and add up. Bots pay half. You have helped if a quarter of the damage was yours.", "FracXP_Note", c3)
	local noteH = #note * U(25) + U(12)
	local ph = math.min(U(54), math.floor((h - U(44) - noteH) / #self.prices))
	for i, p in ipairs(self.prices) do
		local k = K.Out((t - 0.2 - i * 0.035) / 0.4)
		if k > 0 then
			local ry = U(44) + (i - 0.5) * ph
			local own = i == 1 or i >= #self.prices - 1
			local col = own and PALE or SOFT
			surface.SetDrawColor(232, 229, 221, 24 * k)
			surface.DrawRect(x3, ry + ph / 2, c3 * k, 1)
			local mw = U(104)
			local name = K.Fit(p[1], own and "FracK_Text" or "FracXP_Note", c3 - mw - U(96) - (own and 0 or U(18)))
			if i == #self.prices then name = K.Fit(p[1], "FracK_Text", c3 - U(170)) end
			draw.SimpleText(name, own and "FracK_Text" or "FracXP_Note", x3 + (own and 0 or U(18)), ry, A(col, k), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(p[2], "FracXP_Note", x3 + c3 - mw, ry, A(PALE, k), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			draw.SimpleText(p[3], "FracXP_Note", x3 + c3, ry, Color(214, 92, 82, 255 * k), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end
	for i, line in ipairs(note) do
		draw.SimpleText(line, "FracXP_Note", x3, h - (#note - i) * U(25), Color(130, 126, 119, 255 * K.Out((t - 0.6) / 0.5)), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
	end
	DisableClipping(old)
end
vgui.Register("FracXPRounds", PAGE, "DPanel")

function hg.DrawXPRounds(parent)
	local p = vgui.Create("FracXPRounds", parent)
	p:SetPaintBackground(false)
	return p
end

---------------------------------------------------------------------------
-- the end of a round: along the bottom of the card screen
---------------------------------------------------------------------------
local paid, paidAt
net.Receive("hg_xp_round", function()
	paid, paidAt = net.ReadTable(), RealTime()
end)

local function Why(e)
	local out = {}
	for _, r in ipairs(RowsOf(e)) do
		local n = NAME[r.key]
		local what
		if r.key == "kill" or r.key == "head" or r.key == "far" or r.key == "assist" or r.key == "level" or r.key == "streak" then
			what = r.n .. " " .. (r.n == 1 and n[2] or n[3])
		else
			what = n and n[2] or r.key
		end
		local pay = {}
		if r.xp > 0 then pay[#pay + 1] = string.Comma(r.xp) .. " xp" end
		if r.money > 0 then pay[#pay + 1] = Money(r.money) end
		out[#out + 1] = what .. " " .. table.concat(pay, " and ")
	end
	if #out == 0 then return "Only kills and helping with them pay." end
	return table.concat(out, ",  ")
end

local function Strip(pnl)
	local s = vgui.Create("DPanel", pnl)
	pnl.FracXPStrip = s
	s:SetMouseInputEnabled(false)
	local x = U(60)
	local right = pnl.FracSkipRect and pnl.FracSkipRect.x - U(20) or math.min(U(1090), ScrW() * 0.57)
	s:SetPos(x, ScrH() - U(116))
	s:SetSize(math.max(right - x, U(420)), U(108))
	s.e, s.at = paid, RealTime()
	local e = paid
	local from, xp, money = tonumber(e.from) or 0, tonumber(e.xp) or 0, tonumber(e.money) or 0
	local l1, l2 = Levels(e)
	local why = Why(e)
	local shown = l1
	s.Paint = function(self, w, h)
		local t = RealTime() - self.at
		local a = K.Out(t / 0.5) * (pnl.Closing and math.max(1 - (RealTime() - (self.gone or RealTime())) / 0.3, 0) or 1)
		if pnl.Closing then self.gone = self.gone or RealTime() end
		if a <= 0 then return end
		-- it runs from what you had to what you have, through every level on the way
		local run = K.InOut((t - 0.7) / math.Clamp(1.1 + (l2 - l1) * 0.5, 1.1, 3.5))
		local level, into, need = XP.LevelForXP(from + xp * run)
		if level > shown then
			shown, self.pop = level, RealTime()
			surface.PlaySound("fractured/cards/card_flip.wav")
		end
		local pop = self.pop and math.max(1 - (RealTime() - self.pop) / 0.5, 0) or 0
		draw.SimpleText("Level", "FracXP_Note", 0, U(2), Color(150, 146, 139, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		local num = tostring(level)
		local nw = math.max(K.TextW(num, "FracXP_Level"), U(54))
		if pop > 0 then K.Glow(nw / 2, U(62), nw + U(40), U(90), 200, 60, 48, 130 * pop * a) end
		K.Text(num, "FracXP_Level", 0, U(64), Color(238, 234 - 130 * pop, 226 - 140 * pop, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 0.6)
		local bx = nw + U(24)
		local bw = w - bx
		-- a new level or not
		if l2 > l1 then
			local text = l2 - l1 == 1 and "New level" or (l2 - l1) .. " new levels"
			K.Painted(K.Say("xp end level", text, 0.8), "FracXP_Value", bx + (K.TextW(text, "FracXP_Value") + U(30)) / 2, U(14), 1, K.InOut((t - 0.7) / 0.4), a)
		else
			draw.SimpleText(K.Say("xp end level", need > 0 and "No new level, " .. string.Comma(math.Round(need - into)) .. " xp to go" or "There is no level above this", 0.2), "FracK_Text", bx, U(14), Color(206, 202, 194, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		local mw = draw.SimpleText("+" .. Money(money * run), "FracXP_Value", w, U(14), Color(214, 92, 82, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		draw.SimpleText("+" .. string.Comma(math.Round(xp * run)) .. " xp", "FracXP_Value", w - mw - U(26), U(14), Color(238, 234, 226, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		-- the road to the next one: what was there before in pale, what this round added in red
		local frac = need > 0 and into / need or 1
		K.Stroke(bx - U(6), U(30), bw + U(6), U(20), K.Out((t - 0.1) / 0.5), 236, 230, 218, 34 * a)
		K.Stroke(bx - U(6), U(30), bw + U(6), U(20), math.max(frac, 0.02), 172, 32, 27, 255 * a)
		if level == l1 then
			local _, i0, n0 = XP.LevelForXP(from)
			if n0 > 0 and i0 > 0 then K.Stroke(bx - U(6), U(30), bw + U(6), U(20), i0 / n0, 214, 208, 196, 255 * a) end
		end
		for i, line in ipairs(K.Wrap(why, "FracXP_Note", bw)) do
			if i > 2 then break end
			draw.SimpleText(K.Say("xp end why " .. i, line, 0.5 + i * 0.15), "FracXP_Note", bx, U(58) + (i - 1) * U(24), Color(176, 172, 164, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
	end
end

hook.Add("Think", "FracXPRounds_Attach", function()
	if not paid then return end
	if RealTime() - paidAt > 60 then paid = nil return end
	local pnl = hg.FracRoundEndPanel
	if IsValid(pnl) and not pnl.Closing and not IsValid(pnl.FracXPStrip) then
		Strip(pnl)
		paid = nil
	end
end)