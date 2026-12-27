-- ============================================================================
-- Admin abuse log (client). Owner-only menu.
--
-- The menu and its "LOGS" buttons only appear for the owner. Every page is still
-- checked against the owner on the server (sv_adminlog.lua), so nothing on this
-- side grants access to anything.
--
-- It is its own full-screen Fractured menu (hg.FracScreen, like Settings,
-- Credits, Discoveries): opened from the pause menu it closes it, and Return /
-- Esc goes back to it. Each log type keeps its own colour.
-- ============================================================================

local ALOG = hg and hg.AdminLogClient or {}
hg = hg or {}
hg.AdminLogClient = ALOG
ALOG.owner = ALOG.owner or false

net.Receive("frac_alog_owner", function()
	ALOG.owner = net.ReadBool() == true
end)

-- Only decides whether to SHOW the button / menu. The data itself is only ever
-- sent by the server after its own owner check, so this grants nothing.
-- same rules as the server: the owner account, ULX group "owner", the listen-server host
local OWNER_SID64 = "76561199122973900"
local function IsOwnerClient()
	if ALOG.owner then return true end
	local lp = LocalPlayer()
	if not IsValid(lp) then return false end
	return lp:SteamID64() == OWNER_SID64 or lp:IsListenServerHost() or lp:GetUserGroup() == "owner"
end
ALOG.IsOwner = IsOwnerClient

-- Dante's own account only (STEAM_0:0:581354086), not every owner: the music and "hide myself"
local function IsDante()
	local lp = LocalPlayer()
	return IsValid(lp) and lp:SteamID64() == OWNER_SID64
end

-- ----------------------------------------------------------------------------
-- look
-- ----------------------------------------------------------------------------
local function U(n) return math.floor(n * ScrH() / 1080) end

local fitCache = {}

local function Fonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight, f)
		surface.CreateFont(name, {font = f or face, size = math.max(11, U(size)), weight = weight or 400, antialias = true, extended = true})
	end
	mk("FracALog_Title", 64, 500)
	mk("FracALog_Sub", 18, 400)
	mk("FracALog_Text", 18, 400)
	mk("FracALog_Bold", 18, 700)
	mk("FracALog_Small", 14, 600)
	mk("FracALog_Tag", 13, 800, "Tahoma")
	mk("FracALog_Tab", 22, 500)
	mk("FracALog_Hidden", 11, 600)
	mk("FracALog_Big", 38, 500)
	fitCache = {}
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracALog_Fonts", Fonts)
-- the Fractured settings (font face) load after this file
hook.Add("InitPostEntity", "FracALog_Fonts", function() timer.Simple(1, Fonts) end)

local C = {
	menu = Color(10, 10, 11, 248),
	line = Color(255, 255, 255, 28),
	text = Color(238, 238, 238),
	dim = Color(175, 175, 175),
	faint = Color(120, 120, 120),
	bad = Color(220, 85, 80),
}

-- every log type keeps its own colour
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
	other = {Color(160, 160, 160), "OTHER"},
	abuse = {Color(255, 40, 70), "ABUSE?"},
	kills = {Color(205, 120, 120), "KILL"},
	staff = {Color(120, 175, 230), "STAFF"},
	name = {Color(175, 175, 200), "NAME"},
	-- PM kinds ("chat" shares the entry above)
	psay = {Color(110, 165, 255), "PM"},
	asay = {Color(250, 198, 70), "ADMINS"},
	notify = {Color(115, 200, 212), "NOTIFY"},
	team = {Color(140, 210, 140), "TEAM"},
}

local CATEGORY_CHOICES = {
	{"All types", "all"}, {"Possible abuse", "abuse"}, {"Bans", "ban"}, {"Kicks", "kick"}, {"Punishments", "punish"},
	{"Teleports / physgun", "teleport"}, {"Cheats (god, noclip...)", "cheat"}, {"ESP", "esp"},
	{"Items / spawning / tools", "items"}, {"Chat / mutes", "chat"}, {"Ranks", "rank"},
	{"Stat edits", "stats"}, {"Roles", "roles"}, {"Kills by staff", "kills"}, {"Staff join / leave", "staff"},
	{"Name changes", "name"}, {"Server / rounds / map", "server"},
	{"RCON / Lua", "rcon"}, {"Player help", "player"}, {"Security", "security"}, {"Other", "other"},
}
local PM_CHOICES = {
	{"All messages", "all"}, {"Private (psay)", "psay"}, {"To admins (asay)", "asay"}, {"Admin notifications", "notify"},
	{"Public chat", "chat"}, {"Team chat", "team"}, {"Said while dead", "dead"},
}
local TIME_CHOICES = {{"All time", 0}, {"Last 24 hours", 1}, {"Last 7 days", 7}, {"Last 30 days", 30}, {"Last 90 days", 90}}

-- string.upper only knows ASCII; this also does Cyrillic
local function Upper(s)
	s = string.upper(s or "")
	if not string.find(s, "[\208\209]") then return s end
	local out = {}
	for _, c in utf8.codes(s) do
		if c >= 0x430 and c <= 0x44F then c = c - 0x20 elseif c == 0x451 then c = 0x401 end
		out[#out + 1] = utf8.char(c)
	end
	return table.concat(out)
end

local function Ease(cur, want, speed) return Lerp(math.min(FrameTime() * (speed or 14), 1), cur or 0, want) end
local function OutCubic(t) t = math.Clamp(t, 0, 1) return 1 - (1 - t) ^ 3 end
local function Mix(a, b, t, alpha)
	return Color(Lerp(t, a.r, b.r), Lerp(t, a.g, b.g), Lerp(t, a.b, b.b), alpha or 255)
end

-- corner brackets around a box; o > 0 sits outside it, o < 0 inside
local function Brackets(x, y, w, h, o, l, alpha)
	surface.SetDrawColor(255, 255, 255, alpha)
	surface.DrawRect(x - o, y - o, l, 1) surface.DrawRect(x - o, y - o, 1, l)
	surface.DrawRect(x + w + o - l, y - o, l, 1) surface.DrawRect(x + w + o - 1, y - o, 1, l)
	surface.DrawRect(x - o, y + h + o - 1, l, 1) surface.DrawRect(x - o, y + h + o - l, 1, l)
	surface.DrawRect(x + w + o - l, y + h + o - 1, l, 1) surface.DrawRect(x + w + o - 1, y + h + o - l, 1, l)
end

-- shorten text to fit a width, ending with "..."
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
	chat.AddText(C.dim, "[logs] ", C.text, "copied " .. what .. ": " .. text)
end

local function Click() surface.PlaySound("ui/buttonclick.wav") end

-- col: nil = monochrome, a colour = a coloured action (revert)
local function Btn(parent, label, onClick, col)
	local b = vgui.Create("DButton", parent)
	b:SetText("")
	b.Label = label
	b.Col = col
	b.Paint = function(s, w, h)
		local on = s:IsEnabled()
		s.hv = Ease(s.hv, (on and s:IsHovered()) and 1 or 0)
		local base = s.Col or C.text
		surface.SetDrawColor(base.r, base.g, base.b, on and (10 + 32 * s.hv) or 5)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(base.r, base.g, base.b, on and (60 + 110 * s.hv) or 22)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		if s.hv > 0.02 then Brackets(0, 0, w, h, -math.floor(U(3) * (1 - s.hv)), U(6), 220 * s.hv) end
		local tc = not on and C.faint or (s.Col and Mix(s.Col, C.text, s.hv) or Mix(C.dim, C.text, s.hv))
		draw.SimpleText(Upper(s.Label), "FracALog_Small", w / 2, h / 2, tc, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	b.DoClick = function(s)
		Click()
		if onClick then onClick(s) end
	end
	return b
end

local function FieldPaint(s, w, h, hot)
	s.hv = Ease(s.hv, hot and 1 or 0)
	surface.SetDrawColor(0, 0, 0, 120)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(255, 255, 255, 40 + 80 * s.hv)
	surface.DrawOutlinedRect(0, 0, w, h, 1)
	if s.hv > 0.02 then
		surface.SetDrawColor(235, 235, 235, 200 * s.hv)
		surface.DrawRect(0, 3, 2, h - 6)
	end
end

local function Entry(parent, hint)
	local e = vgui.Create("DTextEntry", parent)
	e:SetFont("FracALog_Text")
	e:SetTextColor(C.text)
	e:SetCursorColor(C.text)
	e:SetHighlightColor(Color(255, 255, 255, 60))
	e:SetPaintBackground(false)
	e:SetUpdateOnType(true)
	e.Hint = hint
	e.Paint = function(s, w, h)
		FieldPaint(s, w, h, s:HasFocus() or s:IsHovered())
		if s:GetText() == "" and not s:HasFocus() then
			draw.SimpleText(s.Hint, "FracALog_Text", 5, h / 2, C.faint, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		s:DrawTextEntryText(C.text, Color(255, 255, 255, 60), C.text)
	end
	return e
end

local function StyleMenu(m)
	if not IsValid(m) then return end
	m.Paint = function(p, w, h)
		surface.SetDrawColor(C.menu)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(C.line)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
	end
	for _, opt in ipairs(m:GetCanvas():GetChildren()) do
		if opt.SetFont then
			opt:SetFont("FracALog_Text")
			opt:SetTextColor(C.text)
			opt:SetTextInset(U(12), 0)
			opt:SetTall(math.max(opt:GetTall(), U(28)))
			opt.Paint = function(o, w, h)
				o.hv = Ease(o.hv, o:IsHovered() and 1 or 0)
				surface.SetDrawColor(255, 255, 255, 16 * o.hv)
				surface.DrawRect(0, 0, w, h)
				surface.SetDrawColor(235, 235, 235, 200 * o.hv)
				surface.DrawRect(0, 2, 2, h - 4)
			end
		end
	end
end

-- selected: data value to show as chosen (set before OnSelect exists, so no request fires)
local function Combo(parent, choices, onPick, selected)
	local c = vgui.Create("DComboBox", parent)
	c:SetFont("FracALog_Text")
	c:SetTextColor(C.text)
	c:SetSortItems(false)
	c:SetTextInset(U(10), 0)
	local pick = 1
	for i, ch in ipairs(choices) do
		if ch[2] == selected then pick = i end
	end
	for i, ch in ipairs(choices) do c:AddChoice(ch[1], ch[2], i == pick) end
	c.Paint = function(s, w, h) FieldPaint(s, w, h, s:IsHovered() or s:IsChildHovered() or IsValid(s.Menu)) end
	if IsValid(c.DropButton) then
		c.DropButton.Paint = function(s, w, h)
			local cx, cy, r = w / 2, h / 2, math.max(2, U(4))
			surface.SetDrawColor(210, 210, 210, 220)
			surface.DrawLine(cx - r, cy - 1, cx, cy + r - 1)
			surface.DrawLine(cx, cy + r - 1, cx + r, cy - 1)
		end
	end
	c.OnSelect = function(s, i, text, data) onPick(data) end
	local open = c.OpenMenu
	c.OpenMenu = function(s, ...)
		open(s, ...)
		StyleMenu(s.Menu)
	end
	return c
end

-- shared with the admin points page (cl_adminpoints.lua)
ALOG.UI = {
	U = U, C = C, Upper = Upper, Ease = Ease, Mix = Mix, Brackets = Brackets, Fit = Fit, Wrap = Wrap,
	Copy = Copy, Click = Click, Btn = Btn, Entry = Entry,
}

-- ----------------------------------------------------------------------------
-- columns (widths at 1080p; scaled with U)
-- ----------------------------------------------------------------------------
local PAD, GAP, ROW_H, LINE_H = 16, 14, 44, 24

local COLS = {
	[1] = {
		{id = "time", title = "TIME", w = 150},
		{id = "cat", title = "TYPE", w = 104},
		{id = "actor", title = "ADMIN", w = 180},
		{id = "action", title = "ACTION", flex = 1.15},
		{id = "target", title = "TARGET", w = 180},
		{id = "info", title = "REASON / DETAILS", flex = 1.25},
		{id = "btn", title = "", w = 104},
	},
	[2] = {
		{id = "time", title = "TIME", w = 150},
		{id = "cat", title = "TYPE", w = 96},
		{id = "actor", title = "FROM", w = 190},
		{id = "target", title = "TO", w = 190},
		{id = "info", title = "MESSAGE", flex = 1},
	},
}

local function ColLayout(cols, w)
	local pad, gap = U(PAD), U(GAP)
	local fixed, flex = 0, 0
	for _, c in ipairs(cols) do
		if c.w then fixed = fixed + U(c.w) else flex = flex + c.flex end
	end
	local rest = math.max(w - fixed - pad * 2 - gap * (#cols - 1), U(120))
	local out, x = {}, pad
	for i, c in ipairs(cols) do
		local cw = c.w and U(c.w) or math.floor(rest * c.flex / flex)
		out[c.id] = {x = x, w = cw}
		out[i] = out[c.id]
		x = x + cw + gap
	end
	return out
end

-- ----------------------------------------------------------------------------
-- menu state + requests
-- ----------------------------------------------------------------------------
local Frame -- the logs panel inside the full-screen menu
local reqId = 0

local lastSend = 0

-- sends the current filters; requests closer than 0.25 s are merged into one
-- (the server ignores requests that come faster than that)
local function Request(f)
	if not IsValid(f) then return end
	f.Loading = true
	f.LoadError = nil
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
		local hideOwners = GetConVar("frac_admin_hide_owners")
		net.WriteBool(hideOwners ~= nil and hideOwners:GetBool())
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
	local rowH = U(ROW_H)
	local row = list:Add("DPanel")
	row:Dock(TOP)
	row:DockMargin(0, 0, U(6), U(4))
	row:SetTall(rowH)
	row:SetCursor("hand")
	row.Data = r
	row.Open = false
	-- rows ripple in one after another
	row.Born = RealTime() + (index - 1) * 0.02
	row:SetAlpha(0)

	local cat = CAT[kind == 1 and r.category or r.kind] or CAT.other

	if kind == 1 and (r.revertable or r.reverted_time > 0) then
		local b = Btn(row, r.reverted_time > 0 and "REVERTED" or "REVERT", function() ConfirmRevert(r) end, r.reverted_time == 0 and C.bad or nil)
		b:SetEnabled(r.revertable)
		row.RevertBtn = b
	end

	local copyA = Btn(row, kind == 1 and "COPY ADMIN ID" or "COPY SENDER ID", function() Copy(kind == 1 and r.actor_sid or r.from_sid, "SteamID64") end)
	local copyT = Btn(row, kind == 1 and "COPY TARGET ID" or "COPY RECIPIENT ID", function() Copy(kind == 1 and r.target_sid or r.to_sid, "SteamID64") end)
	copyA:SetVisible(false)
	copyT:SetVisible(false)

	row.Think = function(s)
		if (s.k or 0) >= 1 then return end
		s.k = OutCubic((RealTime() - s.Born) / 0.24)
		s:SetAlpha(255 * s.k)
	end

	row.PerformLayout = function(s, w, h)
		s.Cols = ColLayout(COLS[kind], w)
		if IsValid(s.RevertBtn) then
			local c = s.Cols.btn
			s.RevertBtn:SetPos(c.x, U(8))
			s.RevertBtn:SetSize(c.w, rowH - U(16))
		end
		local by = h - U(38)
		local bw = U(170)
		copyA:SetPos(U(PAD), by) copyA:SetSize(bw, U(28))
		copyT:SetPos(U(PAD) + bw + U(10), by) copyT:SetSize(bw, U(28))
		copyA:SetVisible(s.Open)
		copyT:SetVisible(s.Open and ((kind == 1 and r.target_sid ~= "") or (kind == 2 and r.to_sid ~= "" and r.to_sid ~= "ADMINS")))
	end

	row.SetOpen = function(s, open)
		s.Open = open
		if open then
			s.Lines = {}
			for _, l in ipairs(DetailLines(r, kind)) do
				for _, wl in ipairs(Wrap(l, "FracALog_Text", s:GetWide() - U(PAD) * 2 - U(120))) do s.Lines[#s.Lines + 1] = wl end
			end
			s:SetTall(rowH + U(14) + #s.Lines * U(LINE_H) + U(52))
		else
			s:SetTall(rowH)
		end
		s:InvalidateLayout(true)
	end

	row.OnMousePressed = function(s, code)
		if code == MOUSE_LEFT then
			Click()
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
			StyleMenu(m)
			m:Open()
		end
	end

	row.Paint = function(s, w, h)
		local hot = s:IsHovered() or s:IsChildHovered()
		s.hv = Ease(s.hv, hot and 1 or 0)
		s.ov = Ease(s.ov, s.Open and 1 or 0, 10)
		local col = cat[1]

		-- solid body so the text reads cleanly, a touch of the type's colour on hover
		local base = index % 2 == 0 and 20 or 15
		surface.SetDrawColor(base, base, base + 1, 235)
		surface.DrawRect(0, 0, w, h)
		local lift = math.max(s.hv, s.ov)
		surface.SetDrawColor(col.r, col.g, col.b, 14 * lift)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(255, 255, 255, 18 + 40 * lift)
		surface.DrawOutlinedRect(0, 0, w, h, 1)

		-- side bar in the type's colour, brighter on hover / open
		surface.SetDrawColor(col.r, col.g, col.b, 150 + 105 * lift)
		surface.DrawRect(0, U(5), U(3), h - U(10))
		if s.hv > 0.02 then Brackets(0, 0, w, rowH, -math.floor(U(3) * (1 - s.hv)), U(8), 170 * s.hv) end

		local cols = s.Cols or ColLayout(COLS[kind], w)
		local cy = rowH / 2
		local function cell(id, text, font, c)
			local cc = cols[id]
			if not cc then return end
			draw.SimpleText(Fit(text, font, cc.w), font, cc.x, cy, c, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		cell("time", os.date("%d %b  %H:%M:%S", r.time), "FracALog_Text", C.dim)

		-- type tag in its colour
		local tc = cols.cat
		surface.SetFont("FracALog_Tag")
		local tw = math.min(surface.GetTextSize(cat[2]) + U(18), tc.w)
		local th = U(24)
		surface.SetDrawColor(col.r, col.g, col.b, 40)
		surface.DrawRect(tc.x, cy - th / 2, tw, th)
		surface.SetDrawColor(col.r, col.g, col.b, 170)
		surface.DrawOutlinedRect(tc.x, cy - th / 2, tw, th, 1)
		draw.SimpleText(cat[2], "FracALog_Tag", tc.x + tw / 2, cy, Mix(col, C.text, 0.25), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

		if kind == 1 then
			cell("actor", r.actor_name, "FracALog_Bold", r.actor_sid == "CONSOLE" and C.dim or C.text)
			cell("action", r.action, "FracALog_Text", C.text)
			cell("target", r.target_name ~= "" and r.target_name or "-", "FracALog_Text", r.target_name ~= "" and C.text or C.faint)
			local info = r.reason ~= "" and r.reason or r.details
			if r.reason ~= "" and r.details ~= "" then info = r.reason .. "  -  " .. r.details end
			cell("info", info ~= "" and info or "-", "FracALog_Text", info ~= "" and (r.reason ~= "" and Color(240, 214, 160) or C.dim) or C.faint)
		else
			cell("actor", r.from_name, "FracALog_Bold", C.text)
			cell("target", r.to_name, "FracALog_Text", r.to_sid == "ADMINS" and CAT.asay[1] or C.dim)
			-- a flag (muted / dead / spectator) is what matters here: red
			cell("info", r.message .. (r.note ~= "" and ("  [" .. Upper(r.note) .. "]") or ""), "FracALog_Text", r.note ~= "" and C.bad or C.text)
		end

		if s.Open and s.Lines then
			-- separator sweeps across as the row opens
			surface.SetDrawColor(255, 255, 255, 30)
			surface.DrawRect(U(PAD), rowH, (w - U(PAD) * 2) * s.ov, 1)
			local y = rowH + U(12)
			local a = 255 * s.ov
			local valueX = U(PAD) + U(110)
			for _, l in ipairs(s.Lines) do
				local label, rest = string.match(l, "^(%a[%a ]-):%s*(.*)$")
				if label and #label < 12 then
					draw.SimpleText(Upper(label), "FracALog_Small", U(PAD), y + U(2), Color(C.faint.r, C.faint.g, C.faint.b, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
					draw.SimpleText(rest, "FracALog_Text", valueX, y, Color(C.text.r, C.text.g, C.text.b, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				else
					draw.SimpleText(l, "FracALog_Text", valueX, y, Color(C.dim.r, C.dim.g, C.dim.b, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				end
				y = y + U(LINE_H)
			end
		end
	end

	return row
end

-- ----------------------------------------------------------------------------
-- the menu
-- ----------------------------------------------------------------------------
local TABS = {
	{"actions", "Admin actions"},
	{"stats", "Stat edits"},
	{"pm", "Messages"},
}

local function BuildFilters(f)
	local bar = f.FilterBar
	bar:Clear()
	local s = f.State
	local isPM = f.Tab == "pm"
	local m = U(10)

	local function Debounced()
		timer.Create("frac_alog_search", 0.45, 1, function() Refresh(f, true) end)
	end

	local refresh = Btn(bar, "REFRESH", function() Refresh(f, false) end)
	refresh:Dock(RIGHT)
	refresh:SetWide(U(110))
	refresh:DockMargin(m, 0, 0, 0)

	local clear = Btn(bar, "CLEAR", function()
		s.search, s.who, s.target, s.category, s.pmKind, s.days = "", "", "", "all", "all", 0
		BuildFilters(f)
		Refresh(f, true)
	end)
	clear:Dock(RIGHT)
	clear:SetWide(U(86))
	clear:DockMargin(m, 0, 0, 0)

	if not isPM then
		local target = Entry(bar, "target name / SteamID")
		target:Dock(RIGHT)
		target:SetWide(U(210))
		target:DockMargin(m, 0, 0, 0)
		target:SetText(s.target)
		target.OnValueChange = function(e, v) s.target = v Debounced() end
	end

	local who = Entry(bar, isPM and "player name / SteamID" or "admin name / SteamID")
	who:Dock(RIGHT)
	who:SetWide(U(210))
	who:DockMargin(m, 0, 0, 0)
	who:SetText(s.who)
	who.OnValueChange = function(e, v) s.who = v Debounced() end
	f.WhoEntry = who

	local time = Combo(bar, TIME_CHOICES, function(v) s.days = v Refresh(f, true) end, s.days)
	time:Dock(RIGHT)
	time:SetWide(U(160))
	time:DockMargin(m, 0, 0, 0)

	if isPM then
		local kind = Combo(bar, PM_CHOICES, function(v) s.pmKind = v Refresh(f, true) end, s.pmKind)
		kind:Dock(RIGHT)
		kind:SetWide(U(210))
		kind:DockMargin(m, 0, 0, 0)
	elseif f.Tab == "actions" then
		local cat = Combo(bar, CATEGORY_CHOICES, function(v) s.category = v Refresh(f, true) end, s.category)
		cat:Dock(RIGHT)
		cat:SetWide(U(230))
		cat:DockMargin(m, 0, 0, 0)
	end

	local search = Entry(bar, isPM and "search: words in any order,  -word to exclude" or "search: words in any order,  -word to exclude,  #id")
	search:Dock(FILL)
	search:SetText(s.search)
	search:SetTooltip("Every word must match somewhere (name, SteamID, action, reason, details, type, map).\n-word hides entries with that word.  #123 shows entry 123.  Enter searches at once.")
	search.OnValueChange = function(e, v) s.search = v Debounced() end
	search.OnEnter = function(e)
		s.search = e:GetValue()
		timer.Remove("frac_alog_search")
		Refresh(f, true)
	end
	f.SearchEntry = search
end

-- vertical layout of the logs panel at 1080p (scaled)
local L = {tabsH = 38, filters = 54, filtersH = 38, head = 112, headRule = 126, list = 132, bottom = 58}

-- a plain full-screen host, only used if the Fractured menu code (hg.FracScreen) is missing
local function FallbackHost()
	local host = vgui.Create("EditablePanel")
	host:SetPos(0, 0)
	host:SetSize(ScrW(), ScrH())
	host.Paint = function(s, w, h)
		surface.SetDrawColor(6, 6, 7, 252)
		surface.DrawRect(0, 0, w, h)
		draw.SimpleText("ADMIN LOGS", "FracALog_Title", U(90), U(70), C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		surface.SetDrawColor(220, 220, 220, 55)
		surface.DrawRect(U(90), U(182), w - U(180), 1)
	end
	host.Think = function(s)
		if input.IsKeyDown(KEY_ESCAPE) then
			if gui.IsGameUIVisible() then gui.HideGameUI() end
			s:Remove()
		end
	end
	host.Return = function(s) s:Remove() end
	local content = vgui.Create("EditablePanel", host)
	content:SetPos(U(90), U(210))
	content:SetSize(ScrW() - U(180), ScrH() - U(210) - U(120))
	host.Content = content
	local back = Btn(host, "< RETURN", function() host:Return() end)
	back:SetPos(U(90), ScrH() - U(90))
	back:SetSize(U(160), U(40))
	host:MakePopup()
	return host
end

-- ----------------------------------------------------------------------------
-- Dante's music: a playlist for this menu, muted until you click it (remembered)
-- files: fractured sound content/sound/fractured/music/DANTE MENU/
-- ----------------------------------------------------------------------------
local MUSIC_TRACK = "adminlogs"
local MUSIC_DIR = "sound/fractured/music/DANTE MENU/"
local SONGS = {
	"ugly_people.mp3",
	"interlude.mp3",
	"untitled.mp3",
	"lappel.mp3",
	"this_love_is_ethereal.mp3",
	"drowned_in_your_silence.mp3",
	"the_carelessness_of_love.mp3",
	"liliana.mp3",
	"for_you_ill_pull_the_trigger.mp3",
}
-- new name, default off: muted by default, and an older "on" setting doesn't carry over
local cvMusic = CreateClientConVar("frac_dantemusic", "0", true, false, "Play Dante's music in the admin logs menu", 0, 1)

-- shuffled order; a new shuffle every time it wraps around
local order, pending = {}, 1
local function Shuffle()
	order = {}
	for i = 1, #SONGS do order[i] = i end
	for i = #order, 2, -1 do
		local j = math.random(i)
		order[i], order[j] = order[j], order[i]
	end
end
Shuffle()
local function SongPath(i) return MUSIC_DIR .. SONGS[order[i]] end

local function MenuMusic()
	local UI = hg.settingsUI
	local M = UI and UI.Music
	if not (M and M.Tracks and M.Play) then return end
	if not M.Tracks[MUSIC_TRACK] then M.Tracks[MUSIC_TRACK] = SongPath(pending) end
	return M
end

-- The menu music player loops a track by loading a fresh copy of its file shortly
-- before the end and crossfading into it. Pointing the track at the NEXT song as
-- soon as one starts makes that crossfade roll into the next song instead.
local seenChan
hook.Add("Think", "frac_dantemusic_playlist", function()
	local UI = hg.settingsUI
	local M = UI and UI.Music
	local c = M and M.chans and M.chans[MUSIC_TRACK]
	local ch = c and c.chan
	if not IsValid(ch) or ch == seenChan then return end
	seenChan = ch -- a song just started (the first one, or the crossfade rolled over)
	pending = pending + 1
	if pending > #SONGS then
		local last = order[#order]
		Shuffle()
		-- don't play the same song twice in a row across a reshuffle
		if order[1] == last and #order > 1 then order[1], order[2] = order[2], order[1] end
		pending = 1
	end
	M.Tracks[MUSIC_TRACK] = SongPath(pending)
end)

local function SetMusic(on)
	if not IsDante() then return end
	RunConsoleCommand("frac_dantemusic", on and "1" or "0")
	local M = MenuMusic()
	if not M then return end
	if on then M.Play(MUSIC_TRACK) elseif M.current == MUSIC_TRACK then M.Stop() end
end

-- skip: the song playing now tape-stops out (the player's own fade-out list) while
-- the next one loads in; the playlist hook above moves the queue on when it starts
local nextSkip = 0
local function SkipSong()
	if not IsDante() or not cvMusic:GetBool() or RealTime() < nextSkip then return end
	local M = MenuMusic()
	local c = M and M.chans and M.chans[MUSIC_TRACK]
	if not (c and IsValid(c.chan)) then return end -- still loading the next one
	nextSkip = RealTime() + 0.8
	M.fading = M.fading or {}
	M.fading[#M.fading + 1] = c
	M.chans[MUSIC_TRACK] = nil
	M.current = nil
	M.Play(MUSIC_TRACK)
end
ALOG.SkipSong = SkipSong

-- The button is invisible: hold the mouse over its corner for REVEAL_AFTER seconds
-- and it fades in; it fades out again a moment after the mouse leaves.
local REVEAL_AFTER, HIDE_AFTER = 2, 1.2

local function MusicButton(host)
	local btn = vgui.Create("DButton", host)
	btn:SetText("")
	btn:SetSize(U(300), U(50))
	btn:SetZPos(100)
	btn:SetAlpha(0)
	btn:SetMouseInputEnabled(false)
	btn.Think = function(s)
		local x, y = host:GetWide() - U(90) - s:GetWide(), U(74)
		s:SetPos(x, y)

		-- the skip button's strip below counts as part of the area
		local mx, my = host:ScreenToLocal(gui.MousePos())
		local over = mx >= x and mx <= x + s:GetWide() and my >= y and my <= y + s:GetTall() + U(36)
		local now = RealTime()
		if over then
			s.since = s.since or now
			s.left = nil
			if now - s.since >= REVEAL_AFTER then s.shown = true end
		else
			s.since = nil
			s.left = s.left or now
			if now - s.left >= HIDE_AFTER then s.shown = false end
		end
		s.show = Ease(s.show, s.shown and 1 or 0, 7)
		s:SetAlpha(255 * s.show)
		s:SetMouseInputEnabled(s.shown == true and s.show > 0.3) -- can't be clicked by accident while hidden
	end
	btn.Paint = function(s, w, h)
		local on = cvMusic:GetBool()
		s.hv = Ease(s.hv, s:IsHovered() and 1 or 0)
		s.on = Ease(s.on, on and 1 or 0, 8)
		local v = Lerp(s.hv, 170, 245)
		local col = Color(v, v, v)

		-- little equaliser: bars dance while it plays, lie flat when muted
		local bx, bars, bw = 0, 4, math.max(2, U(3))
		local base = h / 2 + U(9)
		for i = 1, bars do
			local amp = (0.35 + 0.65 * math.abs(math.sin(RealTime() * (3 + i * 1.3) + i * 1.7))) * s.on
			local bh = math.max(2, math.floor(U(18) * amp))
			surface.SetDrawColor(v, v, v, 220)
			surface.DrawRect(bx + (i - 1) * (bw + U(3)), base - bh, bw, bh)
		end
		local tx = bars * (bw + U(3)) + U(10)
		draw.SimpleText("DANTE'S MUSIC", "FracALog_Tab", tx, h / 2 - U(8), col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(on and "CLICK TO MUTE" or "MUTED  -  CLICK TO PLAY", "FracALog_Small", tx, h / 2 + U(13), Color(C.faint.r, C.faint.g, C.faint.b), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if not on then
			-- strike through the bars
			surface.SetDrawColor(C.bad.r, C.bad.g, C.bad.b, 220)
			surface.DrawRect(0, base - U(2), bars * (bw + U(3)) - U(3), 2)
		end
		if s.hv > 0.02 then Brackets(0, 0, w, h, -math.floor(U(3) * (1 - s.hv)), U(8), 170 * s.hv) end
	end
	btn.DoClick = function()
		Click()
		SetMusic(not cvMusic:GetBool())
	end

	-- SKIP, under the label; only there while the music plays
	local skip = Btn(host, "SKIP SONG  >>", SkipSong)
	skip:SetSize(U(150), U(28))
	skip:SetZPos(100)
	skip:SetAlpha(0)
	skip:SetMouseInputEnabled(false)
	skip.Think = function(s)
		local bw = math.max(2, U(3))
		local tx = 4 * (bw + U(3)) + U(10) -- where the button's text starts
		local x, y = btn:GetPos()
		s:SetPos(x + tx, y + btn:GetTall() + U(4))
		s.vis = Ease(s.vis, (btn.shown and cvMusic:GetBool()) and 1 or 0, 10)
		s:SetAlpha(255 * s.vis)
		s:SetMouseInputEnabled(s.vis > 0.5)
	end
	return btn
end

local function CloseLogs()
	if not IsValid(Frame) then return end
	local host = Frame.Host
	if IsValid(host) then
		if host.Return then host:Return() else host:Remove() end
	else
		Frame:Remove()
	end
end

-- opts.fromPause: opened from the pause menu (Return goes back to it)
local function OpenLogs(opts)
	if not IsOwnerClient() then return end
	if IsValid(Frame) then CloseLogs() return end
	opts = istable(opts) and opts or {}

	local host
	if hg.FracScreen then
		local hasMusic = MenuMusic() ~= nil
		host = hg.FracScreen({
			title = "ADMIN LOGS",
			subtitle = "OWNER ONLY   /   RECORDED ON THE SERVER, KEPT ACROSS RESTARTS   /   CLICK A ROW FOR DETAILS, RIGHT-CLICK FOR MORE",
			fromPause = opts.fromPause,
			track = (hasMusic and IsDante() and cvMusic:GetBool()) and MUSIC_TRACK or nil,
		})
	end
	if not IsValid(host) or not IsValid(host.Content) then
		if IsValid(host) then host:Remove() end
		host = FallbackHost()
	end
	if IsDante() and MenuMusic() then MusicButton(host) end

	local f = vgui.Create("EditablePanel", host.Content)
	f:Dock(FILL)
	Frame = f
	f.Host = host
	f.RefreshLogs = function() Refresh(f, false) end -- coming back from the points page
	f.Tab = "actions"
	f.Rows = {}
	f.Total, f.Page, f.Pages = 0, 1, 1
	f.State = {page = 1, search = "", category = "all", pmKind = "all", days = 0, who = "", target = ""}
	f.Opened = RealTime()
	f:SetAlpha(0)
	f:AlphaTo(255, 0.25, 0.12)

	f.Think = function(s)
		-- a reply that never came (packet dropped / throttled): ask again, a few times
		if s.Loading and s.LoadStart and RealTime() - s.LoadStart > 3 then
			if (s.Retries or 0) < 3 then
				s.Retries = (s.Retries or 0) + 1
				Request(s)
			else
				-- give up instead of loading forever
				s.Loading = false
				s.Retries = 0
				s.LoadError = "no answer from the server"
			end
		end
	end

	f.Paint = function(s, w, h)
		local now = RealTime()
		local since = now - s.Opened

		-- rule under the tabs sweeps across
		surface.SetDrawColor(255, 255, 255, 30)
		surface.DrawRect(0, U(L.tabsH) + U(2), w * OutCubic((since - 0.1) / 0.5), 1)

		-- column header, lined up with the rows (they share the list canvas width)
		local defs = COLS[s.Tab == "pm" and 2 or 1]
		local canvas = IsValid(s.Scroll) and s.Scroll:GetCanvas()
		local cols = ColLayout(defs, IsValid(canvas) and canvas:GetWide() > 0 and (canvas:GetWide() - U(6)) or w)
		for _, c in ipairs(defs) do
			draw.SimpleText(c.title, "FracALog_Small", cols[c.id].x, U(L.head), C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		surface.SetDrawColor(255, 255, 255, 30)
		surface.DrawRect(0, U(L.headRule), w, 1)

		-- footer: count on the left, key hints on the right; "new entries" slides in over them
		local fy = h - U(22)
		local from = s.Total == 0 and 0 or ((s.Page - 1) * 30 + 1)
		local to = math.min(s.Page * 30, s.Total)
		draw.SimpleText(string.format("%s-%s OF %s", string.Comma(from), string.Comma(to), string.Comma(s.Total)), "FracALog_Small", 0, fy, C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		s.newK = Ease(s.newK, s.NewEntries and 1 or 0, 9)
		local slide = U(40)
		local hintA = 255 * (1 - s.newK)
		if hintA > 1 then
			draw.SimpleText("CLICK  DETAILS      RIGHT-CLICK  OPTIONS      ESC  RETURN", "FracALog_Small", w + slide * s.newK, fy, Color(C.faint.r, C.faint.g, C.faint.b, hintA), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
		if s.newK > 0.01 then
			local pulse = 0.65 + 0.35 * math.sin(now * 5)
			draw.SimpleText("NEW ENTRIES  -  REFRESH", "FracALog_Small", w + slide * (1 - s.newK), fy, Color(240, 240, 240, 255 * s.newK * pulse), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end

	-- tabs: uppercase, a 2px underline slides to the selected one
	local tabs = vgui.Create("DPanel", f)
	tabs.Paint = nil
	f.TabButtons = {}
	for i, def in ipairs(TABS) do
		local b = vgui.Create("DButton", tabs)
		b:SetText("")
		b:Dock(LEFT)
		b:DockMargin(0, 0, U(34), 0)
		local label = Upper(def[2])
		surface.SetFont("FracALog_Tab")
		b:SetWide(surface.GetTextSize(label) + U(8))
		f.TabButtons[def[1]] = b
		b.Paint = function(s, w, h)
			local on = f.Tab == def[1]
			s.hv = Ease(s.hv, (s:IsHovered() and not on) and 1 or 0)
			s.on = Ease(s.on, on and 1 or 0, 10)
			local c = Mix(Mix(C.faint, C.dim, s.hv), C.text, s.on)
			draw.SimpleText(label, "FracALog_Tab", U(4), h / 2 - U(2), c, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			if s.hv > 0.02 then Brackets(0, 0, w, h, -math.floor(U(2) * (1 - s.hv)), U(6), 170 * s.hv) end
		end
		b.DoClick = function()
			if f.Tab == def[1] then return end
			Click()
			f.Tab = def[1]
			f.State.page = 1
			f.Scroll:GetCanvas():Clear()
			f.Rows = {}
			BuildFilters(f)
			Refresh(f, true)
		end
	end
	-- right end of the tab row: the points page, and hiding (Dante only)
	local points = Btn(tabs, "VIEW ADMIN POINTS", function() if ALOG.OpenPoints then ALOG.OpenPoints(f) end end)
	points:Dock(RIGHT)
	points:SetWide(U(210))
	points:DockMargin(U(10), 0, U(4), U(6))
	-- leaves out what the owner and co-owner did (also used by the abuse panel's player list)
	local owners = Btn(tabs, "HIDE OWNERS", function()
		local cv = GetConVar("frac_admin_hide_owners")
		if not cv then return end
		cv:SetBool(not cv:GetBool())
		Refresh(f, true)
	end)
	owners:Dock(RIGHT)
	owners:SetWide(U(170))
	owners:DockMargin(U(10), 0, 0, U(6))
	owners.Think = function(s)
		local cv = GetConVar("frac_admin_hide_owners")
		local on = cv ~= nil and cv:GetBool()
		s.Label = on and "OWNERS HIDDEN" or "HIDE OWNERS"
		s.Col = on and C.bad or nil
	end
	if IsDante() then
		local function SetHidden(on)
			net.Start("frac_uc_set")
				net.WriteUInt(on and 1 or 2, 2)
			net.SendToServer()
		end
		local hide = Btn(tabs, "HIDE MYSELF", function()
			if hg.FracSelfHidden then SetHidden(false) return end
			Derma_Query(
				"Chat will say you left the game, and you'll disappear from the tab menu.\nYou stay in spectator until you turn this off, even after a map change.\nIf you're alive right now, you die.",
				"Hide yourself?",
				"Hide me", function() SetHidden(true) end,
				"Cancel"
			)
		end)
		hide:Dock(RIGHT)
		hide:SetWide(U(170))
		hide:DockMargin(U(10), 0, 0, U(6))
		hide.Think = function(s)
			s.Label = hg.FracSelfHidden and "SHOW MYSELF" or "HIDE MYSELF"
			s.Col = hg.FracSelfHidden and C.bad or nil
		end
	end

	tabs.PaintOver = function(s, w, h)
		local b = f.TabButtons[f.Tab]
		if not IsValid(b) then return end
		local bx = b:GetPos()
		s.ux = s.ux and Ease(s.ux, bx, 12) or bx
		s.uw = s.uw and Ease(s.uw, b:GetWide(), 12) or b:GetWide()
		surface.SetDrawColor(240, 240, 240, 230)
		surface.DrawRect(s.ux, h - 2, s.uw, 2)
	end

	-- filters
	f.FilterBar = vgui.Create("DPanel", f)
	f.FilterBar.Paint = nil

	-- list
	local scroll = vgui.Create("DScrollPanel", f)
	f.Scroll = scroll
	local vbar = scroll:GetVBar()
	vbar:SetWide(U(6))
	vbar:SetHideButtons(true)
	vbar.Paint = function(s, w, h)
		surface.SetDrawColor(255, 255, 255, 14)
		surface.DrawRect(0, 0, w, h)
	end
	vbar.btnGrip.Paint = function(s, w, h)
		s.hv = Ease(s.hv, (s:IsHovered() or s.Depressed) and 1 or 0)
		surface.SetDrawColor(235, 235, 235, 90 + 130 * s.hv)
		surface.DrawRect(0, 0, w, h)
	end
	scroll.PaintOver = function(s, w, h)
		if f.LoadError then
			-- a banner over the list: what went wrong, and that REFRESH tries again
			local bh = U(44)
			surface.SetDrawColor(30, 10, 10, 240)
			surface.DrawRect(0, 0, w, bh)
			surface.SetDrawColor(C.bad.r, C.bad.g, C.bad.b, 220)
			surface.DrawRect(0, U(5), U(3), bh - U(10))
			surface.DrawOutlinedRect(0, 0, w, bh, 1)
			draw.SimpleText(Fit("COULDN'T LOAD THIS PAGE  -  " .. f.LoadError .. "  -  PRESS REFRESH TO TRY AGAIN", "FracALog_Text", w - U(32)), "FracALog_Text", U(16), bh / 2, C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			return
		end
		if f.Loading and #f.Rows == 0 then
			local dots = string.rep(".", math.floor(RealTime() * 3) % 4)
			draw.SimpleText("LOADING" .. dots, "FracALog_Tab", w / 2, U(70), C.dim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		elseif not f.Loading and #f.Rows == 0 then
			draw.SimpleText("NO ENTRIES MATCH", "FracALog_Tab", w / 2, U(70), C.faint, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		-- thin loading sweep along the top while a page is on its way
		if f.Loading then
			local t = (RealTime() * 0.9) % 1
			surface.SetDrawColor(235, 235, 235, 150)
			surface.DrawRect(w * t - U(80), 0, U(80), 1)
		end
	end

	-- pagination
	local pager = vgui.Create("DPanel", f)
	pager.Paint = function(s, w, h)
		draw.SimpleText("PAGE " .. f.Page .. " / " .. f.Pages, "FracALog_Small", w / 2, h / 2, C.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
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
		local sw, bw = U(46), U(96)
		first:SetPos(0, 0) first:SetSize(sw, h)
		prev:SetPos(sw + U(8), 0) prev:SetSize(bw, h)
		nextB:SetPos(w - sw - U(8) - bw, 0) nextB:SetSize(bw, h)
		last:SetPos(w - sw, 0) last:SetSize(sw, h)
	end
	pager.Think = function()
		first:SetEnabled(f.Page > 1) prev:SetEnabled(f.Page > 1)
		nextB:SetEnabled(f.Page < f.Pages) last:SetEnabled(f.Page < f.Pages)
	end

	f.PerformLayout = function(s, w, h)
		tabs:SetPos(-U(4), 0) tabs:SetSize(w, U(L.tabsH))
		f.FilterBar:SetPos(0, U(L.filters)) f.FilterBar:SetSize(w, U(L.filtersH))
		scroll:SetPos(0, U(L.list)) scroll:SetSize(w, math.max(U(100), h - U(L.list) - U(L.bottom)))
		local pw = U(460)
		pager:SetSize(pw, U(36)) pager:SetPos(math.floor(w / 2 - pw / 2), h - U(40))
	end

	BuildFilters(f)
	Refresh(f, true)
end
ALOG.Open = OpenLogs
ALOG.Close = CloseLogs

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
	-- one bad row is skipped (and reported in the console), never the whole page
	for i, r in ipairs(rows) do
		local ok, err = pcall(MakeRow, f.Scroll, f, kind, r, i)
		if not ok then print("[logs] couldn't show entry #" .. tostring(r.id) .. ": " .. tostring(err)) end
	end
	f.Scroll:GetVBar():SetScroll(0)
end)

-- the server couldn't build the page: show why instead of loading forever
net.Receive("frac_alog_err", function()
	local id = net.ReadUInt(16)
	local msg = net.ReadString()
	local f = Frame
	print("[logs] the server couldn't load the page: " .. msg)
	if not IsValid(f) or f.WaitingFor ~= id then return end
	f.Loading = false
	f.Retries = 0
	f.LoadError = msg
end)

net.Receive("frac_alog_result", function()
	local ok = net.ReadBool()
	local msg = net.ReadString()
	chat.AddText(ok and C.dim or C.bad, "[logs] ", C.text, msg)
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
-- the LOGS button in the bottom-right corner of the F6 menus and the Esc menu
-- ----------------------------------------------------------------------------
-- onClick: what happens before the logs open (close the menu it sits in)
local function CornerButton(parent, inset, bottom, w, h, font, onClick)
	local btn = vgui.Create("DButton", parent)
	btn:SetText("")
	btn:SetSize(w, h)
	btn:SetZPos(32767)
	btn.Think = function(s)
		local p = s:GetParent()
		s:SetPos(p:GetWide() - s:GetWide() - inset, p:GetTall() - s:GetTall() - bottom)
	end
	btn.Paint = function(s, bw, bh)
		s.hv = Ease(s.hv, s:IsHovered() and 1 or 0)
		surface.SetDrawColor(8, 8, 9, 200)
		surface.DrawRect(0, 0, bw, bh)
		surface.SetDrawColor(255, 255, 255, 28 + 100 * s.hv)
		surface.DrawOutlinedRect(0, 0, bw, bh, 1)
		surface.SetDrawColor(235, 235, 235, 120 + 70 * s.hv)
		surface.DrawRect(0, 2, 2, bh - 4)
		if s.hv > 0.02 then Brackets(0, 0, bw, bh, -math.floor(2 * (1 - s.hv)), math.max(3, math.floor(bh / 3)), 220 * s.hv) end
		draw.SimpleText("LOGS", font, bw / 2 + 1, bh / 2, Mix(C.dim, C.text, s.hv), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	btn.DoClick = function()
		Click()
		if onClick then onClick() else OpenLogs() end
	end
	return btn
end

-- F6 menus (abuse panel for superadmins, zcity admin menu for admins): the F6
-- menu closes and the logs open full-screen in its place
hook.Add("ZC_AdminMenuBuilt", "frac_adminlog_button", function(frame, which)
	if not IsOwnerClient() or not IsValid(frame) then return end

	local function Open()
		if IsValid(frame) then
			if frame.Close then frame:Close() else frame:Remove() end
		end
		OpenLogs()
	end
	if which == "abuse" then
		local l, t, r, b = frame:GetDockPadding()
		frame:DockPadding(l, t, r, b + 18)
		CornerButton(frame, 14, 9, 46, 16, "FracALog_Hidden", Open)
	else
		frame:SetTall(frame:GetTall() + 26)
		CornerButton(frame, 10, 6, 52, 18, "FracALog_Hidden", Open)
	end
end)

-- Esc main menu (initpost/menu-n-derma/derma/cl_menu_panel.lua keeps it in the global
-- MainMenu): like Settings, the pause menu closes and comes back on Return
hook.Add("Think", "frac_adminlog_mainmenu", function()
	local mm = MainMenu
	if not IsValid(mm) or IsValid(mm.FracLogsBtn) or not IsOwnerClient() then return end
	mm.FracLogsBtn = CornerButton(mm, U(18), U(14), U(60), U(22), "FracALog_Small", function()
		if IsValid(mm) and mm.Close then mm:Close() end
		OpenLogs({fromPause = true})
	end)
end)

concommand.Add("frac_logs_debug", function()
	local lp = LocalPlayer()
	print("[logs] server owner flag: " .. tostring(ALOG.owner) .. "   your SteamID64: " .. tostring(IsValid(lp) and lp:SteamID64()) .. "   owner: " .. OWNER_SID64)
end)

-- an owner without admin rights has no F6 menu: F6 opens the logs directly
hook.Add("PlayerButtonDown", "frac_adminlog_f6", function(ply, key)
	if key ~= KEY_F6 or not IsOwnerClient() or not IsFirstTimePredicted() then return end
	if ply ~= LocalPlayer() or ply:IsAdmin() then return end
	if ZC_AbuseHasAccess and ZC_AbuseHasAccess(ply) then return end
	if IsValid(vgui.GetKeyboardFocus()) or gui.IsGameUIVisible() then return end
	OpenLogs()
end)

concommand.Add("frac_logs", function()
	if IsOwnerClient() then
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
