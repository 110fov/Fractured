-- ============================================================================
-- Admin abuse log (client). Owner-only window.
--
-- The window and its hidden "logs" button only appear once the server has told
-- this client it is the owner (frac_alog_owner). Every page is still checked
-- against the owner's SteamID64 on the server (sv_adminlog.lua), so nothing on
-- this side grants access to anything.
-- ============================================================================

local ALOG = hg and hg.AdminLogClient or {}
hg = hg or {}
hg.AdminLogClient = ALOG
ALOG.owner = ALOG.owner or false

net.Receive("frac_alog_owner", function()
	ALOG.owner = net.ReadBool() == true
end)

-- ----------------------------------------------------------------------------
-- look
-- ----------------------------------------------------------------------------
local function Fonts()
	surface.CreateFont("FracALog_Title", {font = "Roboto", size = 24, weight = 700, extended = true, antialias = true})
	surface.CreateFont("FracALog_Sub", {font = "Roboto", size = 14, weight = 400, extended = true, antialias = true})
	surface.CreateFont("FracALog_Text", {font = "Roboto", size = 15, weight = 500, extended = true, antialias = true})
	surface.CreateFont("FracALog_Bold", {font = "Roboto", size = 15, weight = 700, extended = true, antialias = true})
	surface.CreateFont("FracALog_Small", {font = "Roboto", size = 12, weight = 700, extended = true, antialias = true})
	surface.CreateFont("FracALog_Tab", {font = "Roboto", size = 16, weight = 600, extended = true, antialias = true})
	surface.CreateFont("FracALog_Hidden", {font = "Tahoma", size = 11, weight = 700, extended = true, antialias = false})
end
Fonts()

local C = {
	bg = Color(13, 14, 17, 250),
	panel = Color(20, 22, 27),
	row = Color(24, 26, 32),
	rowAlt = Color(28, 30, 37),
	hover = Color(36, 39, 48),
	open = Color(33, 36, 46),
	line = Color(44, 47, 57),
	text = Color(226, 229, 236),
	dim = Color(138, 144, 158),
	faint = Color(92, 97, 110),
	accent = Color(110, 165, 255),
	good = Color(90, 205, 130),
	bad = Color(235, 85, 85),
	field = Color(17, 18, 22),
}

local CAT = {
	ban = {Color(235, 80, 80), "BAN"},
	kick = {Color(240, 145, 70), "KICK"},
	punish = {Color(228, 96, 145), "PUNISH"},
	teleport = {Color(88, 168, 240), "TELEPORT"},
	cheat = {Color(168, 120, 250), "CHEAT"},
	esp = {Color(250, 198, 70), "ESP"},
	items = {Color(108, 200, 140), "ITEMS"},
	chat = {Color(115, 200, 212), "CHAT"},
	rank = {Color(255, 214, 90), "RANK"},
	stats = {Color(70, 222, 182), "STATS"},
	roles = {Color(200, 110, 222), "ROLE"},
	server = {Color(150, 160, 182), "SERVER"},
	rcon = {Color(255, 55, 55), "RCON"},
	player = {Color(130, 200, 110), "PLAYER"},
	security = {Color(255, 95, 40), "SECURITY"},
	other = {Color(150, 150, 150), "OTHER"},
	-- PM kinds
	psay = {Color(110, 165, 255), "PM"},
	asay = {Color(250, 198, 70), "ADMINS"},
	notify = {Color(115, 200, 212), "NOTIFY"},
}

local CATEGORY_CHOICES = {
	{"All types", "all"}, {"Bans", "ban"}, {"Kicks", "kick"}, {"Punishments", "punish"},
	{"Teleports", "teleport"}, {"Cheats (god, noclip...)", "cheat"}, {"ESP", "esp"},
	{"Items / spawning", "items"}, {"Chat / mutes", "chat"}, {"Ranks", "rank"},
	{"Stat edits", "stats"}, {"Roles", "roles"}, {"Server / rounds / map", "server"},
	{"RCON / Lua", "rcon"}, {"Player help", "player"}, {"Security", "security"}, {"Other", "other"},
}
local PM_CHOICES = {{"All messages", "all"}, {"Private (psay)", "psay"}, {"To admins (asay)", "asay"}, {"Admin notifications", "notify"}}
local TIME_CHOICES = {{"All time", 0}, {"Last 24 hours", 1}, {"Last 7 days", 7}, {"Last 30 days", 30}, {"Last 90 days", 90}}

local function Box(x, y, w, h, col) surface.SetDrawColor(col) surface.DrawRect(x, y, w, h) end

-- shorten text to fit a width, ending with "..."
local fitCache = {}
local function Fit(text, font, w)
	text = tostring(text or "")
	local key = font .. "\1" .. w .. "\1" .. text
	local hit = fitCache[key]
	if hit then return hit end
	surface.SetFont(font)
	local out = text
	if surface.GetTextSize(text) > w then
		-- first n characters (bytes if the text isn't valid UTF-8)
		local chars = utf8.len(text)
		local function Head(n)
			if not chars then return string.sub(text, 1, n) end
			local stop = utf8.offset(text, n + 1)
			return stop and string.sub(text, 1, stop - 1) or text
		end
		local lo, hi = 0, chars or #text
		while lo < hi do
			local mid = math.ceil((lo + hi) / 2)
			if surface.GetTextSize(Head(mid) .. "...") <= w then lo = mid else hi = mid - 1 end
		end
		out = Head(lo) .. "..."
	end
	if table.Count(fitCache) > 4000 then fitCache = {} end
	fitCache[key] = out
	return out
end

-- word wrap (hard-splits words longer than a line)
local function Wrap(text, font, w)
	surface.SetFont(font)
	local lines, line = {}, ""
	for word in string.gmatch(tostring(text or ""), "%S+") do
		local try = line == "" and word or (line .. " " .. word)
		if surface.GetTextSize(try) <= w then
			line = try
		else
			if line ~= "" then lines[#lines + 1] = line end
			line = word
			while surface.GetTextSize(line) > w and #line > 1 do
				local cut = Fit(line, font, w)
				cut = string.sub(cut, 1, #cut - 3)
				if cut == "" then break end
				lines[#lines + 1] = cut
				line = string.sub(line, #cut + 1)
			end
		end
	end
	if line ~= "" then lines[#lines + 1] = line end
	return lines
end

local function Ago(t)
	local d = os.time() - t
	if d < 60 then return d .. "s ago" end
	if d < 3600 then return math.floor(d / 60) .. "m ago" end
	if d < 86400 then return math.floor(d / 3600) .. "h ago" end
	return math.floor(d / 86400) .. "d ago"
end

local function Copy(text, what)
	if not text or text == "" then return end
	SetClipboardText(text)
	chat.AddText(C.accent, "[logs] ", C.text, "copied " .. what .. ": " .. text)
end

local function Btn(parent, label, onClick, col)
	local b = vgui.Create("DButton", parent)
	b:SetText("")
	b.Label = label
	b.Col = col or C.accent
	b.Paint = function(s, w, h)
		local on = s:IsEnabled()
		local hov = on and s:IsHovered()
		draw.RoundedBox(4, 0, 0, w, h, hov and ColorAlpha(s.Col, 60) or ColorAlpha(s.Col, 28))
		surface.SetDrawColor(ColorAlpha(s.Col, on and (hov and 200 or 110) or 40))
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		draw.SimpleText(s.Label, "FracALog_Small", w / 2, h / 2, on and C.text or C.faint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	b.DoClick = function(s)
		surface.PlaySound("ui/buttonclick.wav")
		if onClick then onClick(s) end
	end
	return b
end

local function Entry(parent, hint)
	local e = vgui.Create("DTextEntry", parent)
	e:SetFont("FracALog_Text")
	e:SetTextColor(C.text)
	e:SetCursorColor(C.text)
	e:SetHighlightColor(C.accent)
	e:SetPaintBackground(false)
	e:SetUpdateOnType(true)
	e.Hint = hint
	e.Paint = function(s, w, h)
		draw.RoundedBox(4, 0, 0, w, h, C.field)
		surface.SetDrawColor(s:HasFocus() and C.accent or C.line)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		if s:GetText() == "" and not s:HasFocus() then
			draw.SimpleText(s.Hint, "FracALog_Text", 8, h / 2, C.faint, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		s:DrawTextEntryText(C.text, C.accent, C.text)
	end
	return e
end

-- selected: data value to show as chosen (set before OnSelect exists, so no request fires)
local function Combo(parent, choices, onPick, selected)
	local c = vgui.Create("DComboBox", parent)
	c:SetFont("FracALog_Text")
	c:SetTextColor(C.text)
	c:SetSortItems(false)
	local pick = 1
	for i, ch in ipairs(choices) do
		if ch[2] == selected then pick = i end
	end
	for i, ch in ipairs(choices) do c:AddChoice(ch[1], ch[2], i == pick) end
	c.Paint = function(s, w, h)
		draw.RoundedBox(4, 0, 0, w, h, C.field)
		surface.SetDrawColor(s:IsHovered() and C.accent or C.line)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
	end
	c.OnSelect = function(s, i, text, data) onPick(data) end
	local open = c.OpenMenu
	c.OpenMenu = function(s, ...)
		open(s, ...)
		if not IsValid(s.Menu) then return end
		s.Menu.Paint = function(m, w, h) Box(0, 0, w, h, C.panel) surface.SetDrawColor(C.line) surface.DrawOutlinedRect(0, 0, w, h, 1) end
		for _, opt in ipairs(s.Menu:GetCanvas():GetChildren()) do
			if opt.SetFont then
				opt:SetFont("FracALog_Text")
				opt:SetTextColor(C.text)
				opt.Paint = function(o, w, h) if o:IsHovered() then Box(0, 0, w, h, C.hover) end end
			end
		end
	end
	return c
end

-- ----------------------------------------------------------------------------
-- columns
-- ----------------------------------------------------------------------------
local PAD, GAP, ROW_H = 12, 10, 36

local COLS = {
	[1] = {
		{id = "time", title = "TIME", w = 118},
		{id = "cat", title = "TYPE", w = 86},
		{id = "actor", title = "ADMIN", w = 150},
		{id = "action", title = "ACTION", flex = 1.1},
		{id = "target", title = "TARGET", w = 150},
		{id = "info", title = "REASON / DETAILS", flex = 1.3},
		{id = "btn", title = "", w = 76},
	},
	[2] = {
		{id = "time", title = "TIME", w = 118},
		{id = "cat", title = "TYPE", w = 78},
		{id = "actor", title = "FROM", w = 160},
		{id = "target", title = "TO", w = 160},
		{id = "info", title = "MESSAGE", flex = 1},
	},
}

local function ColLayout(cols, w)
	local fixed, flex = 0, 0
	for _, c in ipairs(cols) do
		if c.w then fixed = fixed + c.w else flex = flex + c.flex end
	end
	local rest = math.max(w - fixed - PAD * 2 - GAP * (#cols - 1), 120)
	local out, x = {}, PAD
	for i, c in ipairs(cols) do
		local cw = c.w or math.floor(rest * c.flex / flex)
		out[c.id] = {x = x, w = cw}
		out[i] = out[c.id]
		x = x + cw + GAP
	end
	return out
end

-- ----------------------------------------------------------------------------
-- window state + requests
-- ----------------------------------------------------------------------------
local Frame
local reqId = 0

local lastSend = 0

-- sends the current filters; requests closer than 0.25 s are merged into one
-- (the server ignores requests that come faster than that)
local function Request(f)
	if not IsValid(f) then return end
	f.Loading = true
	f.LoadStart = RealTime()

	local wait = lastSend + 0.25 - RealTime()
	if wait > 0 then
		timer.Create("frac_alog_send", wait + 0.01, 1, function() Request(f) end)
		return
	end
	lastSend = RealTime()
	f.Retries = (f.Retries or 0)

	reqId = (reqId + 1) % 65536
	f.WaitingFor = reqId

	local s = f.State
	local kind = f.Tab == "pm" and 2 or 1
	local filter = f.Tab == "stats" and "stats" or (f.Tab == "pm" and s.pmKind or s.category)

	net.Start("frac_alog_req")
		net.WriteUInt(kind, 2)
		net.WriteUInt(reqId, 16)
		net.WriteUInt(math.Clamp(s.page, 1, 65535), 16)
		net.WriteString(string.sub(s.search, 1, 64))
		net.WriteString(filter)
		net.WriteUInt(math.Clamp(s.days, 0, 1000), 10)
		net.WriteString(string.sub(s.who, 1, 48))
		net.WriteString(string.sub(kind == 1 and s.target or "", 1, 48))
	net.SendToServer()
end

local function Refresh(f, resetPage)
	if not IsValid(f) then return end
	if resetPage then f.State.page = 1 end
	f.NewEntries = false
	Request(f)
end

-- ----------------------------------------------------------------------------
-- rows
-- ----------------------------------------------------------------------------
local function DetailLines(r, kind)
	local t = {}
	if kind == 1 then
		if r.reason ~= "" then t[#t + 1] = "Reason: " .. r.reason end
		if r.details ~= "" then t[#t + 1] = "Details: " .. r.details end
		t[#t + 1] = "Admin: " .. r.actor_name .. "  (" .. r.actor_sid .. ")"
		if r.target_name ~= "" or r.target_sid ~= "" then
			t[#t + 1] = "Target: " .. r.target_name .. (r.target_sid ~= "" and ("  (" .. r.target_sid .. ")") or "")
		end
		t[#t + 1] = "Source: " .. r.source .. "   Map: " .. r.map .. "   Entry #" .. r.id .. "   " .. os.date("%Y-%m-%d %H:%M:%S", r.time) .. " (" .. Ago(r.time) .. ")"
		if r.reverted_time > 0 then
			t[#t + 1] = "Reverted by " .. r.reverted_by .. " on " .. os.date("%Y-%m-%d %H:%M:%S", r.reverted_time)
		end
	else
		t[#t + 1] = "Message: " .. r.message
		if r.note ~= "" then t[#t + 1] = "Note: " .. r.note end
		t[#t + 1] = "From: " .. r.from_name .. "  (" .. r.from_sid .. ")"
		t[#t + 1] = "To: " .. r.to_name .. (r.to_sid ~= "" and ("  (" .. r.to_sid .. ")") or "")
		t[#t + 1] = "Map: " .. r.map .. "   #" .. r.id .. "   " .. os.date("%Y-%m-%d %H:%M:%S", r.time) .. " (" .. Ago(r.time) .. ")"
	end
	return t
end

local function ConfirmRevert(r)
	Derma_Query(
		"Put back the values from before this edit?\n\n" .. r.target_name .. "\n" .. r.details .. "\n\n(old values are restored; changes since then to these same stats are overwritten)",
		"Revert stat edit #" .. r.id,
		"Revert", function()
			net.Start("frac_alog_revert")
				net.WriteUInt(r.id, 32)
			net.SendToServer()
		end,
		"Cancel"
	)
end

local function MakeRow(list, f, kind, r, index)
	local row = list:Add("DPanel")
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, 2)
	row:SetTall(ROW_H)
	row:SetCursor("hand")
	row.Data = r
	row.Open = false

	local cat = CAT[kind == 1 and r.category or r.kind] or CAT.other

	if kind == 1 and (r.revertable or r.reverted_time > 0) then
		local b = Btn(row, r.reverted_time > 0 and "REVERTED" or "REVERT", function() ConfirmRevert(r) end, r.reverted_time > 0 and C.faint or C.bad)
		b:SetEnabled(r.revertable)
		row.RevertBtn = b
	end

	local copyA = Btn(row, kind == 1 and "COPY ADMIN ID" or "COPY SENDER ID", function() Copy(kind == 1 and r.actor_sid or r.from_sid, "SteamID64") end)
	local copyT = Btn(row, kind == 1 and "COPY TARGET ID" or "COPY RECIPIENT ID", function() Copy(kind == 1 and r.target_sid or r.to_sid, "SteamID64") end)
	copyA:SetVisible(false)
	copyT:SetVisible(false)

	row.PerformLayout = function(s, w, h)
		s.Cols = ColLayout(COLS[kind], w)
		if IsValid(s.RevertBtn) then
			local c = s.Cols.btn
			s.RevertBtn:SetPos(c.x, 7)
			s.RevertBtn:SetSize(c.w, ROW_H - 14)
		end
		local by = h - 30
		copyA:SetPos(PAD, by) copyA:SetSize(130, 22)
		copyT:SetPos(PAD + 138, by) copyT:SetSize(130, 22)
		copyA:SetVisible(s.Open)
		copyT:SetVisible(s.Open and ((kind == 1 and r.target_sid ~= "") or (kind == 2 and r.to_sid ~= "" and r.to_sid ~= "ADMINS")))
	end

	row.SetOpen = function(s, open)
		s.Open = open
		if open then
			s.Lines = {}
			for _, l in ipairs(DetailLines(r, kind)) do
				for _, wl in ipairs(Wrap(l, "FracALog_Text", s:GetWide() - PAD * 2)) do s.Lines[#s.Lines + 1] = wl end
			end
			s:SetTall(ROW_H + 8 + #s.Lines * 19 + 36)
		else
			s:SetTall(ROW_H)
		end
		s:InvalidateLayout(true)
	end

	row.OnMousePressed = function(s, code)
		if code == MOUSE_LEFT then
			s:SetOpen(not s.Open)
		elseif code == MOUSE_RIGHT then
			local m = DermaMenu()
			m:AddOption("Copy admin / sender SteamID64", function() Copy(kind == 1 and r.actor_sid or r.from_sid, "SteamID64") end)
			m:AddOption("Copy target / recipient SteamID64", function() Copy(kind == 1 and r.target_sid or r.to_sid, "SteamID64") end)
			m:AddOption("Copy line", function()
				Copy(kind == 1 and (os.date("%Y-%m-%d %H:%M:%S", r.time) .. " | " .. r.actor_name .. " | " .. r.action .. " | " .. r.target_name .. " | " .. r.reason .. " | " .. r.details)
					or (os.date("%Y-%m-%d %H:%M:%S", r.time) .. " | " .. r.from_name .. " -> " .. r.to_name .. ": " .. r.message), "line")
			end)
			local filterBy = kind == 1 and r.actor_sid or r.from_sid
			if filterBy ~= "" and filterBy ~= "CONSOLE" and filterBy ~= "SERVER" then
				m:AddOption("Show only this " .. (kind == 1 and "admin" or "player"), function()
					f.State.who = filterBy
					if IsValid(f.WhoEntry) then f.WhoEntry:SetText(filterBy) end
					Refresh(f, true)
				end)
			end
			m:Open()
		end
	end

	row.Paint = function(s, w, h)
		local bg = s.Open and C.open or (s:IsHovered() or s:IsChildHovered()) and C.hover or (index % 2 == 0 and C.rowAlt or C.row)
		draw.RoundedBox(4, 0, 0, w, h, bg)
		Box(0, 4, 3, ROW_H - 8, cat[1]) -- type colour stripe

		local cols = s.Cols or ColLayout(COLS[kind], w)
		local cy = ROW_H / 2
		local function cell(id, text, font, col)
			local c = cols[id]
			if not c then return end
			draw.SimpleText(Fit(text, font, c.w), font, c.x, cy, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		cell("time", os.date("%d %b  %H:%M:%S", r.time), "FracALog_Text", C.dim)

		local cc = cols.cat
		surface.SetFont("FracALog_Small")
		local tw = math.min(surface.GetTextSize(cat[2]) + 14, cc.w)
		draw.RoundedBox(4, cc.x, cy - 10, tw, 20, ColorAlpha(cat[1], 40))
		draw.SimpleText(cat[2], "FracALog_Small", cc.x + tw / 2, cy, cat[1], TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

		if kind == 1 then
			cell("actor", r.actor_name, "FracALog_Bold", r.actor_sid == "CONSOLE" and C.dim or C.text)
			cell("action", r.action, "FracALog_Text", C.text)
			cell("target", r.target_name ~= "" and r.target_name or "-", "FracALog_Text", r.target_name ~= "" and C.text or C.faint)
			local info = r.reason ~= "" and r.reason or r.details
			if r.reason ~= "" and r.details ~= "" then info = r.reason .. "  -  " .. r.details end
			cell("info", info ~= "" and info or "-", "FracALog_Text", info ~= "" and (r.reason ~= "" and Color(240, 210, 150) or C.dim) or C.faint)
		else
			cell("actor", r.from_name, "FracALog_Bold", C.text)
			cell("target", r.to_name, "FracALog_Text", r.to_sid == "ADMINS" and CAT.asay[1] or C.text)
			cell("info", r.message .. (r.note ~= "" and ("  [" .. r.note .. "]") or ""), "FracALog_Text", r.note ~= "" and C.bad or C.text)
		end

		if s.Open and s.Lines then
			surface.SetDrawColor(C.line)
			surface.DrawLine(PAD, ROW_H, w - PAD, ROW_H)
			local y = ROW_H + 8
			for _, l in ipairs(s.Lines) do
				draw.SimpleText(l, "FracALog_Text", PAD, y, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				y = y + 19
			end
		end
	end

	return row
end

-- ----------------------------------------------------------------------------
-- the window
-- ----------------------------------------------------------------------------
local TABS = {
	{"actions", "Admin actions"},
	{"stats", "Stat edits"},
	{"pm", "Private messages"},
}

local function BuildFilters(f)
	local bar = f.FilterBar
	bar:Clear()
	local s = f.State
	local isPM = f.Tab == "pm"

	local function Debounced()
		timer.Create("frac_alog_search", 0.45, 1, function() Refresh(f, true) end)
	end

	local refresh = Btn(bar, "REFRESH", function() Refresh(f, false) end)
	refresh:Dock(RIGHT)
	refresh:SetWide(86)
	refresh:DockMargin(8, 0, 0, 0)

	local clear = Btn(bar, "CLEAR", function()
		s.search, s.who, s.target, s.category, s.pmKind, s.days = "", "", "", "all", "all", 0
		BuildFilters(f)
		Refresh(f, true)
	end, C.dim)
	clear:Dock(RIGHT)
	clear:SetWide(66)
	clear:DockMargin(8, 0, 0, 0)

	if not isPM then
		local target = Entry(bar, "target name / SteamID")
		target:Dock(RIGHT)
		target:SetWide(170)
		target:DockMargin(8, 0, 0, 0)
		target:SetText(s.target)
		target.OnValueChange = function(e, v) s.target = v Debounced() end
	end

	local who = Entry(bar, isPM and "player name / SteamID" or "admin name / SteamID")
	who:Dock(RIGHT)
	who:SetWide(170)
	who:DockMargin(8, 0, 0, 0)
	who:SetText(s.who)
	who.OnValueChange = function(e, v) s.who = v Debounced() end
	f.WhoEntry = who

	local time = Combo(bar, TIME_CHOICES, function(v) s.days = v Refresh(f, true) end, s.days)
	time:Dock(RIGHT)
	time:SetWide(130)
	time:DockMargin(8, 0, 0, 0)

	if isPM then
		local kind = Combo(bar, PM_CHOICES, function(v) s.pmKind = v Refresh(f, true) end, s.pmKind)
		kind:Dock(RIGHT)
		kind:SetWide(170)
		kind:DockMargin(8, 0, 0, 0)
	elseif f.Tab == "actions" then
		local cat = Combo(bar, CATEGORY_CHOICES, function(v) s.category = v Refresh(f, true) end, s.category)
		cat:Dock(RIGHT)
		cat:SetWide(180)
		cat:DockMargin(8, 0, 0, 0)
	end

	local search = Entry(bar, isPM and "search messages..." or "search actions, reasons, names, SteamIDs...")
	search:Dock(FILL)
	search:SetText(s.search)
	search.OnValueChange = function(e, v) s.search = v Debounced() end
end

local FrameBase = vgui.GetControlTable("DFrame")

local function OpenLogs()
	if not ALOG.owner then return end
	if IsValid(Frame) then Frame:Remove() return end

	local f = vgui.Create("DFrame")
	Frame = f
	f:SetTitle("")
	f:ShowCloseButton(false)
	f:SetSize(math.min(1240, ScrW() - 40), math.min(760, ScrH() - 40))
	f:Center()
	f:MakePopup()
	f:SetSizable(true)
	f:SetMinWidth(900)
	f:SetMinHeight(480)
	f:DockPadding(16, 146, 16, 46)
	f.Tab = "actions"
	f.Rows = {}
	f.Total, f.Page, f.Pages = 0, 1, 1
	f.State = {page = 1, search = "", category = "all", pmKind = "all", days = 0, who = "", target = ""}
	f.Opened = RealTime()

	f.Think = function(s)
		FrameBase.Think(s) -- dragging / resizing
		-- a reply that never came (packet dropped / throttled): ask again, a few times
		if s.Loading and s.LoadStart and RealTime() - s.LoadStart > 3 and (s.Retries or 0) < 3 then
			s.Retries = (s.Retries or 0) + 1
			Request(s)
		end
		-- Esc closes the window instead of opening the game menu
		if input.IsKeyDown(KEY_ESCAPE) then
			if gui.IsGameUIVisible() then gui.HideGameUI() end
			s:Remove()
		end
	end

	f.Paint = function(s, w, h)
		local k = math.Clamp((RealTime() - s.Opened) / 0.18, 0, 1)
		s:SetAlpha(255 * k)
		draw.RoundedBox(8, 0, 0, w, h, C.bg)
		surface.SetDrawColor(C.line)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		-- accent line across the top
		Box(8, 1, w - 16, 2, C.accent)

		draw.SimpleText("Admin Logs", "FracALog_Title", 18, 14, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		surface.SetFont("FracALog_Title")
		local tw = surface.GetTextSize("Admin Logs")
		draw.SimpleText("owner only  -  recorded server-side, kept across restarts", "FracALog_Sub", 18 + tw + 12, 22, C.faint, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

		-- column header, lined up with the rows (they share the list canvas width)
		local defs = COLS[s.Tab == "pm" and 2 or 1]
		local canvas = IsValid(s.Scroll) and s.Scroll:GetCanvas()
		local cols = ColLayout(defs, IsValid(canvas) and canvas:GetWide() > 0 and canvas:GetWide() or (w - 40))
		for _, c in ipairs(defs) do
			draw.SimpleText(c.title, "FracALog_Small", 16 + cols[c.id].x, 130, C.faint, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		surface.SetDrawColor(C.line)
		surface.DrawLine(16, 141, w - 16, 141)

		-- footer
		local from = s.Total == 0 and 0 or ((s.Page - 1) * 30 + 1)
		local to = math.min(s.Page * 30, s.Total)
		draw.SimpleText(string.format("%s-%s of %s", string.Comma(from), string.Comma(to), string.Comma(s.Total)), "FracALog_Text", 18, h - 23, C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if s.NewEntries then
			local pulse = 150 + math.sin(RealTime() * 5) * 100
			draw.SimpleText("new entries - refresh", "FracALog_Small", w - 18, h - 23, ColorAlpha(C.good, pulse), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end

	-- close
	local x = vgui.Create("DButton", f)
	x:SetText("")
	x:SetSize(30, 30)
	x.Paint = function(s, w, h)
		draw.RoundedBox(6, 0, 0, w, h, s:IsHovered() and ColorAlpha(C.bad, 70) or Color(255, 255, 255, 8))
		draw.SimpleText("x", "FracALog_Tab", w / 2, h / 2 - 1, s:IsHovered() and C.text or C.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	x.DoClick = function() f:Remove() end

	-- tabs
	local tabs = vgui.Create("DPanel", f)
	tabs.Paint = nil
	f.TabButtons = {}
	for i, def in ipairs(TABS) do
		local b = vgui.Create("DButton", tabs)
		b:SetText("")
		b:Dock(LEFT)
		b:DockMargin(0, 0, 18, 0)
		surface.SetFont("FracALog_Tab")
		b:SetWide(surface.GetTextSize(def[2]) + 6)
		b.Paint = function(s, w, h)
			local on = f.Tab == def[1]
			draw.SimpleText(def[2], "FracALog_Tab", 0, h / 2 - 2, on and C.text or (s:IsHovered() and C.dim or C.faint), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			if on then Box(0, h - 3, w - 6, 2, C.accent) end
		end
		b.DoClick = function()
			if f.Tab == def[1] then return end
			surface.PlaySound("ui/buttonclick.wav")
			f.Tab = def[1]
			f.State.page = 1
			f.Scroll:GetCanvas():Clear()
			BuildFilters(f)
			Refresh(f, true)
		end
	end

	-- filters
	f.FilterBar = vgui.Create("DPanel", f)
	f.FilterBar.Paint = nil

	-- list
	local scroll = vgui.Create("DScrollPanel", f)
	scroll:Dock(FILL)
	scroll:DockMargin(0, 6, 0, 0)
	f.Scroll = scroll
	local bar = scroll:GetVBar()
	bar:SetWide(8)
	bar:SetHideButtons(true)
	bar.Paint = function(s, w, h) draw.RoundedBox(4, 2, 0, w - 4, h, C.field) end
	bar.btnGrip.Paint = function(s, w, h) draw.RoundedBox(4, 2, 0, w - 4, h, s:IsHovered() and C.dim or C.line) end
	scroll.PaintOver = function(s, w, h)
		if f.Loading and #f.Rows == 0 then
			draw.SimpleText("Loading...", "FracALog_Tab", w / 2, 60, C.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		elseif not f.Loading and #f.Rows == 0 then
			draw.SimpleText("No entries match.", "FracALog_Tab", w / 2, 60, C.faint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	-- pagination
	local pager = vgui.Create("DPanel", f)
	pager.Paint = function(s, w, h)
		draw.SimpleText("Page " .. f.Page .. " / " .. f.Pages, "FracALog_Text", w / 2, h / 2, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	local function Go(p)
		p = math.Clamp(p, 1, f.Pages)
		if p == f.State.page and p == f.Page then return end
		f.State.page = p
		Request(f)
	end
	local first = Btn(pager, "<<", function() Go(1) end)
	local prev = Btn(pager, "< PREV", function() Go(f.Page - 1) end)
	local nextB = Btn(pager, "NEXT >", function() Go(f.Page + 1) end)
	local last = Btn(pager, ">>", function() Go(f.Pages) end)
	pager.PerformLayout = function(s, w, h)
		first:SetPos(0, 2) first:SetSize(36, h - 4)
		prev:SetPos(42, 2) prev:SetSize(70, h - 4)
		nextB:SetPos(w - 112, 2) nextB:SetSize(70, h - 4)
		last:SetPos(w - 36, 2) last:SetSize(36, h - 4)
	end
	pager.Think = function()
		first:SetEnabled(f.Page > 1) prev:SetEnabled(f.Page > 1)
		nextB:SetEnabled(f.Page < f.Pages) last:SetEnabled(f.Page < f.Pages)
	end

	-- title 0-40, tabs 44-74, filters 82-112, column header 116-140, list from 146
	f.PerformLayout = function(s, w, h)
		FrameBase.PerformLayout(s, w, h)
		x:SetPos(w - 42, 12)
		tabs:SetPos(18, 44) tabs:SetSize(w - 36, 30)
		f.FilterBar:SetPos(16, 82) f.FilterBar:SetSize(w - 32, 30)
		pager:SetSize(360, 30) pager:SetPos(math.floor(w / 2 - 180), h - 38)
	end

	BuildFilters(f)
	Refresh(f, true)
end
ALOG.Open = OpenLogs

-- ----------------------------------------------------------------------------
-- incoming data
-- ----------------------------------------------------------------------------
-- read field by field, in exactly the order sv_adminlog.lua writes them
local LOG_FIELDS = {
	{"id", "u32"}, {"time", "u32"}, {"category", "s"}, {"source", "s"},
	{"actor_sid", "s"}, {"actor_name", "s"}, {"target_sid", "s"}, {"target_name", "s"},
	{"action", "s"}, {"reason", "s"}, {"details", "s"}, {"map", "s"},
	{"revertable", "b"}, {"reverted_by", "s"}, {"reverted_time", "u32"},
}
local PM_FIELDS = {
	{"id", "u32"}, {"time", "u32"}, {"kind", "s"}, {"from_sid", "s"}, {"from_name", "s"},
	{"to_sid", "s"}, {"to_name", "s"}, {"message", "s"}, {"note", "s"}, {"map", "s"},
}

local function ReadRow(fields)
	local r = {}
	for _, fd in ipairs(fields) do
		local kind = fd[2]
		if kind == "u32" then
			r[fd[1]] = net.ReadUInt(32)
		elseif kind == "b" then
			r[fd[1]] = net.ReadBool()
		else
			r[fd[1]] = net.ReadString()
		end
	end
	return r
end
local function ReadLogRow() return ReadRow(LOG_FIELDS) end
local function ReadPMRow() return ReadRow(PM_FIELDS) end

net.Receive("frac_alog_page", function()
	local kind = net.ReadUInt(2)
	local id = net.ReadUInt(16)
	local total = net.ReadUInt(32)
	local page = net.ReadUInt(16)
	local pages = net.ReadUInt(16)
	local count = net.ReadUInt(8)

	local rows = {}
	for i = 1, count do
		rows[i] = kind == 2 and ReadPMRow() or ReadLogRow()
	end

	local f = Frame
	if not IsValid(f) or f.WaitingFor ~= id then return end -- closed, or an older request
	if (kind == 2) ~= (f.Tab == "pm") then return end

	f.Loading = false
	f.Retries = 0
	f.Total, f.Page, f.Pages = total, page, math.max(pages, 1)
	f.State.page = page
	f.Rows = rows

	local canvas = f.Scroll:GetCanvas()
	canvas:Clear()
	for i, r in ipairs(rows) do MakeRow(f.Scroll, f, kind, r, i) end
	f.Scroll:GetVBar():SetScroll(0)
end)

net.Receive("frac_alog_result", function()
	local ok = net.ReadBool()
	local msg = net.ReadString()
	chat.AddText(ok and C.good or C.bad, "[logs] ", C.text, msg)
	notification.AddLegacy(msg, ok and NOTIFY_GENERIC or NOTIFY_ERROR, 5)
	surface.PlaySound(ok and "buttons/button14.wav" or "buttons/button10.wav")
	if IsValid(Frame) then timer.Simple(0.3, function() Refresh(Frame, false) end) end
end)

-- new entries on the server: refresh page 1 automatically unless the owner is typing
net.Receive("frac_alog_ping", function()
	local f = Frame
	if not IsValid(f) then return end
	local focus = vgui.GetKeyboardFocus()
	local typing = IsValid(focus) and f:IsOurChild(focus)
	local anyOpen = false
	for _, child in ipairs(f.Scroll:GetCanvas():GetChildren()) do
		if child.Open then anyOpen = true break end
	end
	if f.State.page == 1 and not typing and not anyOpen then
		timer.Create("frac_alog_autorefresh", 0.5, 1, function() Refresh(f, false) end)
	else
		f.NewEntries = true
	end
end)

-- ----------------------------------------------------------------------------
-- the hidden button in the bottom-right corner of the F6 menu
-- ----------------------------------------------------------------------------
hook.Add("ZC_AdminMenuBuilt", "frac_adminlog_button", function(frame, which)
	if not ALOG.owner or not IsValid(frame) then return end

	local inset, bottom
	if which == "abuse" then
		local l, t, r, b = frame:GetDockPadding()
		frame:DockPadding(l, t, r, b + 16)
		inset, bottom = 14, 9
	else
		frame:SetTall(frame:GetTall() + 22)
		inset, bottom = 10, 6
	end

	local btn = vgui.Create("DButton", frame)
	btn:SetText("")
	btn:SetSize(40, 15)
	btn.Think = function(s)
		local p = s:GetParent()
		s:SetPos(p:GetWide() - s:GetWide() - inset, p:GetTall() - s:GetTall() - bottom)
	end
	btn.Paint = function(s, w, h)
		local hov = s:IsHovered()
		draw.SimpleText("logs", "FracALog_Hidden", w - 2, h / 2, hov and C.accent or Color(80, 80, 84), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		if hov then Box(2, h - 1, w - 4, 1, ColorAlpha(C.accent, 120)) end
	end
	btn.DoClick = function()
		surface.PlaySound("ui/buttonclick.wav")
		OpenLogs()
	end
end)

-- an owner without admin rights has no F6 menu: F6 opens the logs directly
hook.Add("PlayerButtonDown", "frac_adminlog_f6", function(ply, key)
	if key ~= KEY_F6 or not ALOG.owner or not IsFirstTimePredicted() then return end
	if ply ~= LocalPlayer() or ply:IsAdmin() then return end
	if ZC_AbuseHasAccess and ZC_AbuseHasAccess(ply) then return end
	if IsValid(vgui.GetKeyboardFocus()) or gui.IsGameUIVisible() then return end
	OpenLogs()
end)

concommand.Add("frac_logs", function()
	if ALOG.owner then
		OpenLogs()
	else
		-- ask the server whether this is the owner (it answers only the owner)
		net.Start("frac_alog_req")
			net.WriteUInt(0, 2)
		net.SendToServer()
		timer.Simple(1, function() if ALOG.owner then OpenLogs() end end)
	end
end)

hook.Add("InitPostEntity", "frac_adminlog_hello", function()
	timer.Simple(8, function()
		if ALOG.owner then return end
		net.Start("frac_alog_req")
			net.WriteUInt(0, 2)
		net.SendToServer()
	end)
end)
