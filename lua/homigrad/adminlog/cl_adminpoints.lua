-- ============================================================================
-- Admin points (client): a second page inside the admin logs menu, so the menu's
-- music carries on while you switch. Opened with the ADMIN POINTS button.
--
-- Left: every admin with their points. Right: the selected admin's totals and
-- history, and the forms to add / remove points or give a warning. Nothing is
-- added until you confirm it; the rule buttons only fill the form in.
-- The server checks the owner on every message (sv_adminpoints.lua).
-- ============================================================================
hg = hg or {}
local ALOG = hg.AdminLogClient or {}
hg.AdminLogClient = ALOG

local LIMIT = 50 -- demotion

local RULES = {
	{5, "Spawned themself a weapon to gain an advantage"},
	{3, "Reset organism"},
	{5, "Reset karma"},
	{10, "Spawned bullshit like dupes"},
	{10, "Ended the round just because they didn't like the mode"},
	{25, "False ban just because they don't like someone", "This one also means a 2 day ban. That isn't done for you."},
}

local GOOD, WARM, HOT, RED = Color(110, 200, 140), Color(245, 200, 80), Color(242, 140, 65), Color(235, 70, 70)
local WARN = Color(250, 198, 70)

local View -- the open points page

local function PointColor(n)
	if n >= LIMIT then return RED end
	if n >= 35 then return HOT end
	if n >= 15 then return WARM end
	return GOOD
end

-- ----------------------------------------------------------------------------
-- requests
-- ----------------------------------------------------------------------------
local function AskList(v)
	v.ListWait = RealTime()
	net.Start("frac_apts_req")
		net.WriteUInt(1, 2)
	net.SendToServer()
end

local function AskHistory(v, page)
	if not v.Sel then return end
	v.HistWait = RealTime()
	v.HistError = nil
	net.Start("frac_apts_req")
		net.WriteUInt(2, 2)
		net.WriteString(v.Sel)
		net.WriteUInt(math.Clamp(page or 1, 1, 65535), 16)
	net.SendToServer()
end

local function Bar(K, x, y, w, h, n)
	surface.SetDrawColor(255, 255, 255, 18)
	surface.DrawRect(x, y, w, h)
	local c = PointColor(n)
	surface.SetDrawColor(c.r, c.g, c.b, 220)
	surface.DrawRect(x, y, w * math.Clamp(n / LIMIT, 0, 1), h)
end

local function Scroller(K, parent)
	local s = vgui.Create("DScrollPanel", parent)
	local bar = s:GetVBar()
	bar:SetWide(K.U(6))
	bar:SetHideButtons(true)
	bar.Paint = function(_, w, h) surface.SetDrawColor(255, 255, 255, 14) surface.DrawRect(0, 0, w, h) end
	bar.btnGrip.Paint = function(g, w, h)
		g.hv = K.Ease(g.hv, (g:IsHovered() or g.Depressed) and 1 or 0)
		surface.SetDrawColor(235, 235, 235, 90 + 130 * g.hv)
		surface.DrawRect(0, 0, w, h)
	end
	return s
end

-- ----------------------------------------------------------------------------
-- left: the admins
-- ----------------------------------------------------------------------------
local Select

local function AdminRow(v, r, i)
	local K = ALOG.UI
	local U, C = K.U, K.C
	local row = v.List:Add("DButton")
	row:SetText("")
	row:Dock(TOP)
	row:DockMargin(0, 0, U(6), U(4))
	row:SetTall(U(62))
	row.Paint = function(s, w, h)
		local on = v.Sel == r.sid
		s.hv = K.Ease(s.hv, s:IsHovered() and 1 or 0)
		s.on = K.Ease(s.on, on and 1 or 0, 10)
		local lift = math.max(s.hv, s.on)
		local base = i % 2 == 0 and 20 or 15
		surface.SetDrawColor(base + 14 * lift, base + 14 * lift, base + 1 + 14 * lift, 235)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(255, 255, 255, 18 + 60 * lift)
		surface.DrawOutlinedRect(0, 0, w, h, 1)

		local col = PointColor(r.total)
		surface.SetDrawColor(col.r, col.g, col.b, 150 + 105 * lift)
		surface.DrawRect(0, U(5), U(3), h - U(10))

		local nameW = w - U(190)
		draw.SimpleText(K.Fit(r.name, "FracALog_Tab", nameW), "FracALog_Tab", U(16), U(20), C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		local sub = K.Upper(r.rank) .. (r.warns > 0 and ("   /   " .. r.warns .. (r.warns == 1 and " WARNING" or " WARNINGS")) or "")
		local sx = U(16)
		if r.online then
			local ow = draw.SimpleText("ONLINE", "FracALog_Small", sx, U(42), GOOD, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			sx = sx + ow + U(12)
		end
		draw.SimpleText(K.Fit(sub, "FracALog_Small", w - U(170) - sx), "FracALog_Small", sx, U(42), C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		draw.SimpleText(r.total .. " / " .. LIMIT, "FracALog_Tab", w - U(16), U(20), r.total > 0 and col or C.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		if r.total >= LIMIT then
			draw.SimpleText("DEMOTION", "FracALog_Small", w - U(16), U(42), RED, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		else
			Bar(K, w - U(136), U(40), U(120), U(4), r.total)
		end
	end
	row.DoClick = function() K.Click() Select(v, r.sid) end
end

local function RebuildList(v)
	local want = string.lower(string.Trim(v.Search or ""))
	local scroll = v.List:GetVBar():GetScroll()
	v.List:GetCanvas():Clear()
	v.Shown = 0
	for _, r in ipairs(v.Rows or {}) do
		if want == "" or string.find(string.lower(r.name .. " " .. r.sid .. " " .. r.rank), want, 1, true) then
			v.Shown = v.Shown + 1
			AdminRow(v, r, v.Shown)
		end
	end
	v.List:InvalidateLayout(true)
	v.List:GetVBar():SetScroll(scroll)
end

-- ----------------------------------------------------------------------------
-- right: history
-- ----------------------------------------------------------------------------
local function HistoryRow(v, list, r, i)
	local K = ALOG.UI
	local U, C = K.U, K.C
	local row = list:Add("DPanel")
	row:Dock(TOP)
	row:DockMargin(0, 0, U(6), U(4))
	local tag = r.kind == "warn" and "WARNING" or ((r.kind == "add" and "+" or "-") .. r.points)
	local col = r.kind == "warn" and WARN or (r.kind == "add" and RED or GOOD)

	row.PerformLayout = function(s, w)
		if s.LaidW == w then return end
		s.LaidW = w
		s.Lines = K.Wrap(r.reason, "FracALog_Text", w - U(300))
		s.Notes = r.note ~= "" and K.Wrap("Note: " .. r.note, "FracALog_Text", w - U(300)) or {}
		s:SetTall(math.max(U(58), U(20) + (#s.Lines + #s.Notes) * U(24)))
	end
	row.Paint = function(s, w, h)
		local base = i % 2 == 0 and 20 or 15
		surface.SetDrawColor(base, base, base + 1, 235)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(255, 255, 255, 18)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		surface.SetDrawColor(col.r, col.g, col.b, 200)
		surface.DrawRect(0, U(5), U(3), h - U(10))

		surface.SetDrawColor(col.r, col.g, col.b, 40)
		surface.DrawRect(U(14), U(14), U(92), U(30))
		surface.SetDrawColor(col.r, col.g, col.b, 170)
		surface.DrawOutlinedRect(U(14), U(14), U(92), U(30), 1)
		draw.SimpleText(tag, r.kind == "warn" and "FracALog_Tag" or "FracALog_Bold", U(60), U(29), C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

		local y = U(10)
		for _, l in ipairs(s.Lines or {}) do
			draw.SimpleText(l, "FracALog_Text", U(122), y, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			y = y + U(24)
		end
		for _, l in ipairs(s.Notes or {}) do
			draw.SimpleText(l, "FracALog_Text", U(122), y, C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			y = y + U(24)
		end
		draw.SimpleText(os.date("%d %b %Y  %H:%M", r.time), "FracALog_Small", w - U(14), U(18), C.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		draw.SimpleText(K.Fit("BY " .. K.Upper(r.by), "FracALog_Small", U(150)), "FracALog_Small", w - U(14), U(38), C.faint, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end
end

local ShowBody

local function BuildHistory(v, body)
	local K = ALOG.UI
	local U, C = K.U, K.C
	local list = Scroller(K, body)
	local pager = vgui.Create("DPanel", body)
	local prev = K.Btn(pager, "< PREV", function() AskHistory(v, v.Hist.page - 1) end)
	local nextB = K.Btn(pager, "NEXT >", function() AskHistory(v, v.Hist.page + 1) end)
	pager.Paint = function(_, w, h)
		local H = v.Hist
		if H then draw.SimpleText("PAGE " .. H.page .. " / " .. H.pages, "FracALog_Small", w / 2, h / 2, C.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
	end
	pager.Think = function()
		local H = v.Hist
		prev:SetEnabled(H ~= nil and H.page > 1)
		nextB:SetEnabled(H ~= nil and H.page < H.pages)
	end
	pager.PerformLayout = function(_, w, h)
		prev:SetPos(0, 0) prev:SetSize(U(96), h)
		nextB:SetPos(w - U(96), 0) nextB:SetSize(U(96), h)
	end
	list.PaintOver = function(_, w)
		local text
		if v.HistError then
			text = v.HistError
		elseif not v.Hist then
			text = "LOADING" .. string.rep(".", math.floor(RealTime() * 3) % 4)
		elseif #v.Hist.rows == 0 then
			text = "CLEAN RECORD"
		end
		if text then draw.SimpleText(text, "FracALog_Tab", w / 2, U(60), C.faint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
	end
	body.PerformLayout = function(_, w, h)
		list:SetPos(0, 0) list:SetSize(w, h - U(46))
		pager:SetPos(0, h - U(36)) pager:SetSize(U(360), U(36))
	end
	if v.Hist then
		for i, r in ipairs(v.Hist.rows) do HistoryRow(v, list, r, i) end
	end
end

-- ----------------------------------------------------------------------------
-- right: the add / remove / warn form
-- ----------------------------------------------------------------------------
local FORM = {
	add = {id = 1, title = "ADD POINTS", col = RED},
	remove = {id = 2, title = "REMOVE POINTS", col = GOOD},
	warn = {id = 3, title = "GIVE A WARNING", col = WARN},
}

local function BuildForm(v, body, mode)
	local K = ALOG.UI
	local U, C = K.U, K.C
	local F = FORM[mode]
	local sid = v.Sel
	local hint = ""

	local points = mode ~= "warn" and K.Entry(body, "points") or nil
	if points then points:SetNumeric(true) end
	local reason = K.Entry(body, "reason (required)")
	local note = K.Entry(body, "extra note (optional)")

	local presets = {}
	if mode == "add" then
		for _, rule in ipairs(RULES) do
			local b = vgui.Create("DButton", body)
			b:SetText("")
			b.Paint = function(s, w, h)
				local on = v.Rule == rule
				s.hv = K.Ease(s.hv, s:IsHovered() and 1 or 0)
				s.on = K.Ease(s.on, on and 1 or 0, 10)
				local lift = math.max(s.hv * 0.5, s.on)
				surface.SetDrawColor(20 + 22 * lift, 20 + 22 * lift, 21 + 22 * lift, 235)
				surface.DrawRect(0, 0, w, h)
				surface.SetDrawColor(255, 255, 255, 30 + 130 * lift)
				surface.DrawOutlinedRect(0, 0, w, h, 1)
				draw.SimpleText("+" .. rule[1], "FracALog_Tab", U(34), h / 2, RED, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				draw.SimpleText(K.Fit(rule[2], "FracALog_Text", w - U(78)), "FracALog_Text", U(68), h / 2, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
			b.DoClick = function()
				K.Click()
				v.Rule = rule
				hint = rule[3] or ""
				points:SetText(tostring(rule[1]))
				reason:SetText(rule[2])
			end
			presets[#presets + 1] = b
		end
	end

	local function Amount() return points and math.floor(tonumber(points:GetText()) or 0) or 0 end
	local function Valid()
		if v.Busy or string.Trim(reason:GetText()) == "" then return false end
		return mode == "warn" or (Amount() >= 1 and Amount() <= 500)
	end

	local confirm = K.Btn(body, F.title, function()
		if not Valid() then return end
		v.Busy = RealTime()
		v.FormError = nil
		net.Start("frac_apts_act")
			net.WriteString(sid)
			net.WriteUInt(F.id, 2)
			net.WriteUInt(math.Clamp(Amount(), 0, 1023), 10)
			net.WriteString(string.sub(reason:GetText(), 1, 200))
			net.WriteString(string.sub(note:GetText(), 1, 200))
		net.SendToServer()
	end, F.col)
	confirm.Think = function(s)
		s:SetEnabled(Valid())
		local n = Amount()
		if v.Busy then
			s.Label = "SAVING..."
		elseif mode == "warn" then
			s.Label = "GIVE WARNING"
		else
			s.Label = (mode == "add" and "ADD " or "REMOVE ") .. (n > 0 and (n .. " ") or "") .. (n == 1 and "POINT" or "POINTS")
		end
	end
	local cancel = K.Btn(body, "CANCEL", function() ShowBody(v, "history") end)

	body.Paint = function(_, w)
		draw.SimpleText(F.title, "FracALog_Tab", 0, U(14), F.col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if mode == "add" then
			draw.SimpleText("PICK A RULE TO FILL THIS IN, OR WRITE YOUR OWN", "FracALog_Small", w, U(14), C.faint, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
		local msg = v.FormError or hint
		if msg ~= "" then
			draw.SimpleText(K.Fit(msg, "FracALog_Text", w), "FracALog_Text", 0, body.MsgY or 0, v.FormError and C.bad or WARN, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end
	body.PerformLayout = function(_, w)
		local y = U(36)
		local cw = math.floor((w - U(10)) / 2)
		for i, b in ipairs(presets) do
			local right = i % 2 == 0
			b:SetPos(right and cw + U(10) or 0, y)
			b:SetSize(cw, U(42))
			if right or i == #presets then y = y + U(50) end
		end
		local x = 0
		if points then
			points:SetPos(0, y) points:SetSize(U(110), U(38))
			x = U(120)
		end
		reason:SetPos(x, y) reason:SetSize(w - x, U(38))
		y = y + U(48)
		note:SetPos(0, y) note:SetSize(w, U(38))
		y = y + U(58)
		body.MsgY = y
		y = y + U(20)
		confirm:SetPos(0, y) confirm:SetSize(U(230), U(42))
		cancel:SetPos(U(240), y) cancel:SetSize(U(130), U(42))
	end
end

-- swaps what's under the totals: "history", "add", "remove" or "warn"
function ShowBody(v, mode)
	v.Mode = mode
	v.Rule, v.Busy, v.FormError = nil, nil, nil
	if IsValid(v.Body) then v.Body:Remove() end
	local body = vgui.Create("EditablePanel", v.Right)
	v.Body = body
	if mode == "history" then BuildHistory(v, body) else BuildForm(v, body, mode) end
	v.Right:InvalidateLayout(true)
end

function Select(v, sid)
	if v.Sel == sid and v.Mode == "history" and v.Hist then return end
	v.Sel = sid
	v.Hist = nil
	v.Info = nil
	-- what the list already knows, until the history arrives
	for _, r in ipairs(v.Rows or {}) do
		if r.sid == sid then v.Info = r end
	end
	v.Right:SetVisible(true)
	ShowBody(v, "history")
	AskHistory(v, 1)
end

-- ----------------------------------------------------------------------------
-- the page
-- ----------------------------------------------------------------------------
function ALOG.OpenPoints(f)
	local K = ALOG.UI
	if not K or not IsValid(f) or not IsValid(f.Host) or IsValid(View) then return end
	local U, C = K.U, K.C
	local content = f.Host.Content

	local v = vgui.Create("EditablePanel", content)
	View = v
	v:SetPos(0, 0)
	v:SetSize(content:GetWide(), content:GetTall())
	v:SetAlpha(0)
	v:AlphaTo(255, 0.2, 0)
	f:SetVisible(false)

	local function Back()
		v:Remove()
		if IsValid(f) then
			f:SetVisible(true)
			f:SetAlpha(0)
			f:AlphaTo(255, 0.2, 0)
			if f.RefreshLogs then f.RefreshLogs() end
		end
	end

	local back = K.Btn(v, "< BACK TO LOGS", Back)
	local refresh = K.Btn(v, "REFRESH", function()
		AskList(v)
		if v.Sel then AskHistory(v, v.Hist and v.Hist.page or 1) end
	end)

	local search = K.Entry(v, "search admins")
	search.OnValueChange = function(_, s) v.Search = s RebuildList(v) end
	v.List = Scroller(K, v)
	v.List.PaintOver = function(_, w)
		if (v.Shown or 0) > 0 then return end
		local text = v.ListError or (v.Rows and (#v.Rows == 0 and "NO ADMINS FOUND" or "NO MATCH")) or "LOADING"
		draw.SimpleText(text, "FracALog_Tab", w / 2, U(60), C.faint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	-- someone the list doesn't have (an admin who isn't in ULX, an ex-admin)
	local byId = K.Entry(v, "someone else: paste their SteamID")
	local function OpenId()
		local s = string.Trim(byId:GetText())
		if string.find(string.upper(s), "^STEAM_%d:%d:%d+$") then s = util.SteamIDTo64(string.upper(s)) end
		if #s == 17 and string.find(s, "^7656119%d+$") then
			byId:SetText("")
			Select(v, s)
		else
			notification.AddLegacy("That isn't a valid SteamID.", NOTIFY_ERROR, 4)
		end
	end
	byId.OnEnter = OpenId
	local open = K.Btn(v, "OPEN", OpenId)

	-- right side: totals, actions, then history or a form
	local right = vgui.Create("EditablePanel", v)
	v.Right = right
	right:SetVisible(false)
	local add = K.Btn(right, "ADD POINTS", function() ShowBody(v, "add") end, RED)
	local rem = K.Btn(right, "REMOVE POINTS", function() ShowBody(v, "remove") end, GOOD)
	local warn = K.Btn(right, "GIVE WARNING", function() ShowBody(v, "warn") end, WARN)
	local hist = K.Btn(right, "HISTORY", function() ShowBody(v, "history") end)
	local copy = K.Btn(right, "COPY STEAMID", function() K.Copy(v.Sel, "SteamID64") end)

	right.Paint = function(_, w)
		local I = v.Info
		if not I then
			draw.SimpleText(v.Sel or "", "FracALog_Big", 0, 0, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			return
		end
		local nw = draw.SimpleText(K.Fit(I.name, "FracALog_Big", w - U(420)), "FracALog_Big", 0, 0, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		if I.total >= LIMIT then
			surface.SetDrawColor(RED.r, RED.g, RED.b, 50 + 30 * math.sin(RealTime() * 4))
			surface.DrawRect(nw + U(18), U(8), U(130), U(30))
			surface.SetDrawColor(RED.r, RED.g, RED.b, 220)
			surface.DrawOutlinedRect(nw + U(18), U(8), U(130), U(30), 1)
			draw.SimpleText("DEMOTION", "FracALog_Bold", nw + U(83), U(23), C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		draw.SimpleText(K.Upper(I.rank) .. "   /   " .. I.sid .. (I.online and "   /   ONLINE" or ""), "FracALog_Small", U(2), U(56), C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		local boxes = {
			{"POINTS NOW", I.total .. " / " .. LIMIT, PointColor(I.total)},
			{"ADDED IN TOTAL", I.added or "-", C.text},
			{"REMOVED IN TOTAL", I.removed or "-", C.text},
			{"WARNINGS IN TOTAL", I.warns, I.warns > 0 and WARN or C.text},
		}
		local bw = math.floor((w - U(10) * 3) / 4)
		for i, b in ipairs(boxes) do
			local x = (i - 1) * (bw + U(10))
			surface.SetDrawColor(18, 18, 19, 235)
			surface.DrawRect(x, U(76), bw, U(80))
			surface.SetDrawColor(255, 255, 255, 26)
			surface.DrawOutlinedRect(x, U(76), bw, U(80), 1)
			draw.SimpleText(b[2], "FracALog_Big", x + U(16), U(104), b[3], TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(b[1], "FracALog_Small", x + U(16), U(138), C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		Bar(K, 0, U(166), w, U(6), I.total)
	end
	right.PerformLayout = function(_, w, h)
		local y, bh = U(186), U(38)
		add:SetPos(0, y) add:SetSize(U(170), bh)
		rem:SetPos(U(180), y) rem:SetSize(U(170), bh)
		warn:SetPos(U(360), y) warn:SetSize(U(170), bh)
		copy:SetPos(w - U(150), y) copy:SetSize(U(150), bh)
		hist:SetPos(w - U(290), y) hist:SetSize(U(130), bh)
		if IsValid(v.Body) then
			v.Body:SetPos(0, U(240))
			v.Body:SetSize(w, math.max(h - U(240), U(100)))
		end
	end

	v.Paint = function(_, w, h)
		draw.SimpleText("ADMIN POINTS", "FracALog_Tab", U(196), U(16), C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		surface.SetFont("FracALog_Tab")
		draw.SimpleText(LIMIT .. " POINTS = DEMOTION", "FracALog_Small", U(196) + surface.GetTextSize("ADMIN POINTS") + U(20), U(17), C.faint, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		surface.SetDrawColor(255, 255, 255, 30)
		surface.DrawRect(0, U(44), w, 1)
		surface.DrawRect(U(580), U(60), 1, h - U(60))
		if not v.Sel then
			draw.SimpleText("PICK AN ADMIN TO SEE THEIR HISTORY", "FracALog_Tab", U(600) + (w - U(600)) / 2, h * 0.4, C.faint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
	v.PerformLayout = function(_, w, h)
		back:SetPos(0, 0) back:SetSize(U(176), U(32))
		refresh:SetPos(w - U(110), 0) refresh:SetSize(U(110), U(32))
		search:SetPos(0, U(60)) search:SetSize(U(560), U(38))
		v.List:SetPos(0, U(108)) v.List:SetSize(U(560), math.max(h - U(108) - U(50), U(100)))
		byId:SetPos(0, h - U(38)) byId:SetSize(U(460), U(38))
		open:SetPos(U(470), h - U(38)) open:SetSize(U(90), U(38))
		right:SetPos(U(600), U(60)) right:SetSize(w - U(600), h - U(60))
	end
	-- never wait forever for an answer
	v.Think = function()
		local now = RealTime()
		if v.ListWait and now - v.ListWait > 4 then v.ListWait = nil v.ListError = "NO ANSWER  -  PRESS REFRESH" end
		if v.HistWait and now - v.HistWait > 4 then
			v.HistWait = nil
			if not v.Hist then v.HistError = "NO ANSWER  -  PRESS REFRESH" end
		end
		if v.Busy and now - v.Busy > 4 then v.Busy = nil v.FormError = "No answer from the server. Check the history before trying again." end
	end

	AskList(v)
end

-- ----------------------------------------------------------------------------
-- answers (read in the order sv_adminpoints.lua writes them)
-- ----------------------------------------------------------------------------
net.Receive("frac_apts_list", function()
	local rows = {}
	for i = 1, net.ReadUInt(16) do
		rows[i] = {
			sid = net.ReadString(), name = net.ReadString(), rank = net.ReadString(), online = net.ReadBool(),
			total = net.ReadUInt(32), warns = net.ReadUInt(32),
		}
	end
	local v = View
	if not IsValid(v) then return end
	v.ListWait, v.ListError = nil, nil
	v.Rows = rows
	RebuildList(v)
end)

net.Receive("frac_apts_hist", function()
	local I = {
		sid = net.ReadString(), name = net.ReadString(), rank = net.ReadString(), online = net.ReadBool(),
		total = net.ReadUInt(32), added = net.ReadUInt(32), removed = net.ReadUInt(32), warns = net.ReadUInt(32),
	}
	local H = {page = net.ReadUInt(16), pages = net.ReadUInt(16), rows = {}}
	for i = 1, net.ReadUInt(8) do
		H.rows[i] = {
			id = net.ReadUInt(32), time = net.ReadUInt(32), kind = net.ReadString(), points = net.ReadUInt(32),
			reason = net.ReadString(), note = net.ReadString(), by = net.ReadString(),
		}
	end
	local v = View
	if not IsValid(v) or v.Sel ~= I.sid then return end -- closed, or another admin picked since
	v.HistWait, v.HistError = nil, nil
	v.Info, v.Hist = I, H
	if v.Mode == "history" then ShowBody(v, "history") end -- never wipes a form you're filling in
end)

net.Receive("frac_apts_result", function()
	local ok, msg = net.ReadBool(), net.ReadString()
	notification.AddLegacy(msg, ok and NOTIFY_GENERIC or NOTIFY_ERROR, 6)
	surface.PlaySound(ok and "buttons/button14.wav" or "buttons/button10.wav")
	local v = View
	if not IsValid(v) then return end
	v.Busy = nil
	if ok then
		if v.Mode ~= "history" then ShowBody(v, "history") end
	else
		v.FormError = msg
	end
end)
