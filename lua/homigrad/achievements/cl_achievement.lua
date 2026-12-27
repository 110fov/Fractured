-- Achievements: the menu (pause menu > Achievements) and the unlock toast.
-- The list on the left, the picked one written out on paper on the right.

hg.achievements = hg.achievements or {}
hg.achievements.achievements_data = hg.achievements.achievements_data or {}
hg.achievements.achievements_data.player_achievements = hg.achievements.achievements_data.player_achievements or {}
hg.achievements.achievements_data.created_achevements = hg.achievements.achievements_data.created_achevements or {}
hg.achievements.MenuPanel = hg.achievements.MenuPanel or nil

concommand.Add("hg_achievements", function() print("use esc menu") end)

local K = hg.Kit
local function U(n) return math.floor(n * ScrH() / 1080) end
local Ease = K.Out
local INK, INKSOFT = Color(26, 23, 21), Color(92, 84, 76)
-- the categories, in the order they are listed
local GROUPS = {
	{ "HOMICIDE", "Homicide" }, { "FIGHT", "Fighting" }, { "BODY", "Your body" },
	{ "ROUNDS", "Rounds" }, { "ODD", "Odd things" }, { "GAMEMODES", "Game modes" }, { "GENERAL", "Other" },
}
local GROUP_NAMES, GROUP_ORDER = {}, {}
for i, def in ipairs(GROUPS) do GROUP_NAMES[def[1]], GROUP_ORDER[def[1]] = def[2], i end
local folded = {} -- category -> true, remembered while you play
K.Fonts("FracAch", function(mk)
	mk("FracAch_Body", 23, 400)
	mk("FracAch_Italic", 21, 400, nil, true)
end)

-- the two keys we treat specially
local FEATURED = "vgolovu"
local NOTES = {
	vgolovu = "Once unlocked, every headshot pops a crit above their head with the gollavo sound. Turn it off, keep it to yourself, or mute it in Settings.",
}

local mats = {}
local function Mat(path)
	if not isstring(path) or path == "" then return end
	if mats[path] == nil then
		local m = Material(path, "smooth mips")
		mats[path] = (m and not m:IsError()) and m or false
	end
	return mats[path] or nil
end

function hg.achievements.GetLocalAchievements()
	return hg.achievements.achievements_data.player_achievements[tostring(LocalPlayer():SteamID())]
end

local function Progress(ach)
	local mine = hg.achievements.GetLocalAchievements() or {}
	local val = mine[ach.key] and mine[ach.key].value or ach.start_value or 0
	local need = math.max(ach.needed_value or 1, 1)
	return math.min(val, need), need, val >= need
end

local function Sorted()
	local list = {}
	for _, ach in pairs(hg.achievements.achievements_data.created_achevements or {}) do list[#list + 1] = ach end
	table.sort(list, function(a, b)
		local ga, gb = GROUP_ORDER[a.group or "GENERAL"] or 99, GROUP_ORDER[b.group or "GENERAL"] or 99
		if ga ~= gb then return ga < gb end
		if (a.key == FEATURED) ~= (b.key == FEATURED) then return a.key == FEATURED end
		local _, _, ua = Progress(a)
		local _, _, ub = Progress(b)
		if ua ~= ub then return ua end
		return (a.name or "") < (b.name or "")
	end)
	return list
end

local function Wrap(text, font, maxW)
	surface.SetFont(font)
	local out = {}
	for para in string.gmatch((text or ""):gsub("\\n", "\n") .. "\n", "(.-)\n") do
		local line = ""
		for word in string.gmatch(para, "%S+") do
			local try = line == "" and word or (line .. " " .. word)
			if surface.GetTextSize(try) > maxW and line ~= "" then
				out[#out + 1] = line
				line = word
			else
				line = try
			end
		end
		out[#out + 1] = line
	end
	return out
end

-- the picture, or a ring with a tick / nothing in it when there is none
local function DrawIcon(ach, x, y, s, unlocked, alpha, dark)
	local m = ach.img ~= "homigrad/vgui/models/star.png" and Mat(ach.img) or nil
	if m then
		local v = unlocked and 255 or 90
		surface.SetMaterial(m)
		surface.SetDrawColor(v, v, v, 255 * alpha)
		surface.DrawTexturedRect(x, y, s, s)
		return
	end
	local v = dark and 26 or (unlocked and 226 or 96)
	K.Disc(x + s / 2, y + s / 2, s * 0.42, v, v * 0.985, v * 0.95, 255 * alpha * (unlocked and 1 or 0.35))
	if unlocked then
		if dark then K.Tick(x + s * 0.3, y + s * 0.52, s * 0.4, 221, 216, 203, 255 * alpha)
		else K.Tick(x + s * 0.3, y + s * 0.52, s * 0.4, 24, 22, 21, 255 * alpha) end
	end
end
---------------------------------------------------------------------------
-- menu
---------------------------------------------------------------------------
function hg.DrawAchievmentsMenu(parent)
	hg.achievements.LoadAchievements()
	if IsValid(hg.achievements.MenuPanel) then hg.achievements.MenuPanel:Remove() end
	if not IsValid(parent) then return end

	local root = vgui.Create("EditablePanel", parent)
	root:SetSize(parent:GetWide(), parent:GetTall())
	hg.achievements.MenuPanel = root
	local openT = RealTime()
	local selected
	local function Select(ach)
		if selected == ach then return end
		selected = ach
		root.selT = RealTime()
	end

	local scroll = vgui.Create("DScrollPanel", root)
	K.Bar(scroll)

	local function Layout()
		local w, h = parent:GetWide(), parent:GetTall()
		root:SetSize(w, h)
		local listW = math.min(U(560), w * 0.43)
		scroll:SetPos(U(70), U(214))
		scroll:SetSize(listW, h - U(214) - U(60))
		root.listW = listW
	end

	function root:UpdateValues()
		scroll:Clear()
		root.rows = {}
		local list = Sorted()
		local lastGroup
		local have, all = {}, {} -- per category
		for _, ach in ipairs(list) do
			local group = ach.group or "GENERAL"
			local _, _, done = Progress(ach)
			all[group] = (all[group] or 0) + 1
			if done then have[group] = (have[group] or 0) + 1 end
		end
		for i, ach in ipairs(list) do
			-- a heading when the group changes
			local group = ach.group or "GENERAL"
			if group ~= lastGroup then
				lastGroup = group
				local head = scroll:Add("DButton") -- click it to fold the category away
				head:Dock(TOP)
				head:DockMargin(0, i == 1 and 0 or U(20), U(14), U(4))
				head:SetTall(U(40))
				head:SetText("")
				head.open = folded[group] and 0 or 1
				local delay = math.min(i, 16) * 0.02
				head.Paint = function(self, w, h)
					local a = 255 * Ease((RealTime() - openT - delay) / 0.35)
					self.open = K.To(self.open, folded[group] and 0 or 1, 14)
					self.h2 = K.To(self.h2 or 0, self:IsHovered() and 1 or 0, 14)
					local v = 176 + 50 * self.h2
					local tw = draw.SimpleText(GROUP_NAMES[group] or group, "FracK_Num", U(18), h / 2, Color(v, v * 0.98, v * 0.94, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					local count = (have[group] or 0) .. " of " .. all[group]
					local cw = draw.SimpleText(count, "FracK_Small", w - U(26), h / 2, Color(150, 145, 138, a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
					-- the rule between them, filled as far as you have got
					local x0, x1 = U(18) + tw + U(16), w - U(26) - cw - U(16)
					surface.SetDrawColor(120, 115, 108, a * 0.4)
					surface.DrawRect(x0, h / 2, x1 - x0, 1)
					surface.SetDrawColor(172, 32, 27, a)
					surface.DrawRect(x0, h / 2, (x1 - x0) * (have[group] or 0) / all[group] * K.InOut((RealTime() - openT - 0.2 - delay) / 0.7), math.max(U(2), 1))
					-- minus while open, plus while folded
					local s, cx, cy = U(12), w - U(8), h / 2
					surface.SetDrawColor(v, v, v, a)
					surface.DrawRect(cx - s / 2, cy, s, math.max(U(2), 1))
					local up = s * (1 - self.open)
					if up > 1 then surface.DrawRect(cx, cy - up / 2 + 1, math.max(U(2), 1), up) end
					return true
				end
				head.DoClick = function()
					folded[group] = not folded[group] or nil
					surface.PlaySound("shitty/tap_depress.wav")
					for _, r in ipairs(root.rows) do
						if IsValid(r) and r.group == group then r:SizeTo(-1, folded[group] and 0 or U(62), 0.22, 0, 0.4) end
					end
				end
			end
			local row = scroll:Add("DButton")
			row.group = group
			root.rows[#root.rows + 1] = row
			row:Dock(TOP)
			row:DockMargin(0, 0, U(14), 0)
			row:SetTall(folded[group] and 0 or U(62))
			row:SetText("")
			row.k = 0
			local come = math.min(i, 16) * 0.035 -- one after another
			local dec = K.Dec(ach.name or "?", 0.05 + come, 0.35)
			row.Paint = function(self, w, h)
				local a = Ease((RealTime() - openT - 0.05 - come) / 0.35)
				local in_x = (1 - a) * -U(60)
				local cur, need, done = Progress(ach)
				local sel = selected == ach
				local hot = self:IsHovered()
				self.k = K.To(self.k, sel and 1 or 0, 13)
				self.h2 = K.To(self.h2 or 0, hot and 1 or 0, 14)
				local k = K.Out(self.k)
				local s = U(40) + U(5) * math.max(self.h2, k)
				local tx = in_x + U(18) + U(40) + U(16)
				local room = w - U(74) - U(130)
				local name = K.Fit(K.DecText(dec), "FracK_Large", room)
				K.Stroke(in_x, U(4), U(74) + K.TextW(K.Fit(ach.name or "?", "FracK_Large", room), "FracK_Large") + U(70), h - U(8), k, 221, 216, 205, 255 * a)
				-- a tick you have earned catches the light as you pass it
				if done and self.h2 > 0.02 and k < 0.98 then K.Glow(in_x + U(38), h / 2, U(44), U(44), 226, 214, 190, 70 * self.h2 * (1 - k)) end
				DrawIcon(ach, in_x + U(38) - s / 2, h / 2 - s / 2, s, done, a, self.k > 0.5)
				local v = Lerp(k, (done and 222 or 128) + 26 * self.h2, 20)
				draw.SimpleText(name, "FracK_Large", tx + U(9) * self.h2 * (1 - k), h / 2, Color(v, v, v, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)				if not done and need > 1 then
					draw.SimpleText(string.Comma(cur) .. " of " .. string.Comma(need), "FracK_Small", w - U(4), h / 2, Color(150, 145, 138, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
				end
				return true
			end
			row.OnCursorEntered = function() surface.PlaySound("ui/buttonrollover.wav") end
			row.DoClick = function()
				Select(ach)
				surface.PlaySound("shitty/tap_depress.wav")
			end
		end
		if not selected or not hg.achievements.achievements_data.created_achevements[selected.key] then
			if list[1] then Select(list[1]) end
		else
			selected = hg.achievements.achievements_data.created_achevements[selected.key]
		end
	end

	function root:Think()
		Layout()
	end

	function root:Paint(w, h)
		local t = RealTime() - openT
		K.Text(K.Say("ach title", "Achievements", 0.05, 0.5), "FracK_Title", U(86), U(62), Color(232, 229, 221), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 0.6)
		local got, total = 0, 0
		for _, a in pairs(hg.achievements.achievements_data.created_achevements or {}) do
			total = total + 1
			local _, _, d = Progress(a)
			if d then got = got + 1 end
		end
		draw.SimpleText(K.Say("ach got", got == total and total > 0 and "All of them. Go outside." or (got .. " of " .. total .. " unlocked"), 0.2), "FracK_Text", U(88), U(146), Color(160, 156, 149), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		-- how much of the list is yours, painted in under the heading
		local lw = self.listW or U(560)
		K.Stroke(U(78), U(182), lw, U(18), K.InOut((t - 0.1) / 0.5), 236, 230, 218, 30)
		if total > 0 and got > 0 then K.Stroke(U(78), U(182), lw, U(18), got / total * K.InOut((t - 0.3) / 0.9), 172, 32, 27, 255) end
		-- the picked one, on paper
		if not selected then return end
		local x0 = U(70) + (self.listW or U(560)) + U(50)
		local pw = math.min(w - U(70) - x0, U(620))
		local pad = U(40)
		local st = RealTime() - (self.selT or 0)
		local a = math.Clamp((st - 0.02) / 0.18, 0, 1)
		local cur, need, done = Progress(selected)
		local inner = pw - pad * 2

		local names = K.Wrap(selected.name or "", "FracK_Head", inner - U(130))
		local desc = Wrap(selected.description, "FracAch_Body", inner)
		local note = NOTES[selected.key] and Wrap(NOTES[selected.key], "FracAch_Italic", inner)
		local top = math.max(U(110), #names * U(50) + U(34))
		local ph = pad + top + U(26) + #desc * U(31) + (note and #note * U(27) + U(18) or 0) + (need > 1 and U(76) or U(14)) + pad
		ph = math.min(ph, h - U(214) - U(60))
		local y0 = U(214)

		local old = DisableClipping(true)
		local settle = 1 - K.Back(st / 0.4)
		K.Tilt(self, x0 + pw / 2, y0 + ph / 2, 0.9 + settle * 2.6 + math.sin(t * 0.9) * 0.12, 1 + settle * 0.04)
		K.Paper(x0, y0, pw, ph, 221, 216, 203, 255 * K.Out(t / 0.3), (selected.key and #selected.key or 1), 1.5)
		local cx, y = x0 + pad, y0 + pad
		-- the picture is stamped on a moment after the paper lands
		local hit = K.Out((st - 0.12) / 0.22)
		local is = U(104) * (1.5 - 0.5 * hit)
		DrawIcon(selected, x0 + pw - pad - U(52) - is / 2, y + U(52) - is / 2, is, done, a * hit, true)
		for i, line in ipairs(names) do
			draw.SimpleText(K.Say("ach name" .. i, line, 0.03, 0.35), "FracK_Head", cx, y, Color(INK.r, INK.g, INK.b, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			y = y + U(50)
		end
		draw.SimpleText(done and "You have this one." or "Not yet.", "FracAch_Italic", cx, y, done and Color(34, 108, 56, 255 * a) or Color(150, 30, 26, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		y = y0 + pad + top + U(26)
		for i, line in ipairs(desc) do
			local la = K.Out((st - 0.06 - i * 0.045) / 0.3)
			draw.SimpleText(line, "FracAch_Body", cx, y + (1 - la) * U(8), Color(INK.r, INK.g, INK.b, 255 * la), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			y = y + U(31)
		end		if note then
			y = y + U(18)
			for _, line in ipairs(note) do
				draw.SimpleText(line, "FracAch_Italic", cx, y, Color(INKSOFT.r, INKSOFT.g, INKSOFT.b, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				y = y + U(27)
			end
		end
		if need > 1 then
			-- how far along, painted
			local by = y0 + ph - pad - U(40)
			K.Stroke(cx - U(10), by, inner + U(20), U(40), 1, 60, 54, 48, 60 * a)
			K.Stroke(cx - U(10), by, inner + U(20), U(40), cur / need * K.InOut(st / 0.7), done and 34 or 168, done and 108 or 30, done and 56 or 26, 255 * a)
			draw.SimpleText(string.Comma(cur) .. " of " .. string.Comma(need), "FracK_Small", x0 + pw - pad, by - U(26), Color(INKSOFT.r, INKSOFT.g, INKSOFT.b, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		end
		K.TiltEnd()
		DisableClipping(old)
	end
	Layout()
	root:UpdateValues()
	root:SetAlpha(0)
	root:AlphaTo(255, 0.15, 0)
	return root
end

---------------------------------------------------------------------------
-- data
---------------------------------------------------------------------------
local time_wait = 0
function hg.achievements.LoadAchievements()
	if time_wait > CurTime() then return end
	time_wait = CurTime() + 2
	net.Start("req_ach")
	net.SendToServer()
end

net.Receive("req_ach", function()
	hg.achievements.achievements_data.created_achevements = net.ReadTable()
	hg.achievements.achievements_data.player_achievements[tostring(LocalPlayer():SteamID())] = net.ReadTable()
	if IsValid(hg.achievements.MenuPanel) then hg.achievements.MenuPanel:UpdateValues() end
end)

---------------------------------------------------------------------------
-- unlock toast, bottom left. One at a time: a sheet of paper is thrown in and
-- settles, the mark is stamped on it, the name writes itself; at the end it is
-- picked up again and drops out of the picture. The next one waits for it.
---------------------------------------------------------------------------
local queue = {}
local cur
net.Receive("hg_NewAchievement", function()
	local name, img, desc = net.ReadString(), net.ReadString(), net.ReadString()
	queue[#queue + 1] = { name = name, img = img, desc = desc }
end)

local IN, STAMP, OUT = 0.6, 0.5, 0.5
local LIFE, LIFE_BUSY = 7, 4.5 -- shorter while others are waiting

local function Begin(t)
	t.start = RealTime()
	t.font = K.TextW(t.name, "FracK_Head") < U(520) and "FracK_Head" or "FracK_Sub"
	t.nameW = K.TextW(t.name, t.font)
	t.lines = {}
	for i, line in ipairs(Wrap(string.Replace(t.desc or "", "\n", " "), "FracAch_Italic", math.max(t.nameW, U(400)))) do
		if i <= 3 then t.lines[i] = line end
	end
	t.dec = K.Dec(t.name, 0.55, 0.45)
	t.textW = t.nameW
	for _, line in ipairs(t.lines) do t.textW = math.max(t.textW, (K.TextW(line, "FracAch_Italic"))) end
	surface.PlaySound("homigrad/vgui/achievement_earned.wav")
end

hook.Add("HUDPaint", "hg_NewAchievement", function()
	if not cur then
		if #queue == 0 then return end
		cur = table.remove(queue, 1)
		Begin(cur)
	end
	local t = cur
	local age = RealTime() - t.start
	-- leaving starts after its time; once started it is not moved
	if not t.leave and age > (#queue > 0 and LIFE_BUSY or LIFE) then t.leave = age end
	local gone = t.leave and (age - t.leave) / OUT or 0
	if gone >= 1 then cur = nil return end

	local mark = U(92)
	local pad = U(26)
	local w = pad + mark + U(24) + t.textW + U(44)
	local h = math.max(U(138), U(104) + #t.lines * U(27) + U(20))
	local slide = K.Back(age / IN) -- a little past the place, then back
	local fall = gone * gone * gone
	local hit = (age - STAMP) / 0.16 -- the stamp coming down
	local jolt = age > STAMP + 0.16 and math.exp(-(age - STAMP - 0.16) * 13) or 0
	local x = Lerp(slide, -w - U(60), U(46)) - gone * U(30)
	local y = ScrH() - U(64) - h - U(26) * (1 - slide) + (h + U(120)) * fall - U(10) * math.sin(math.min(gone * 2.2, 1) * math.pi) + U(4) * jolt
	local ang = -1.2 - (1 - slide) * 9 + math.sin(age * 1.1) * 0.25 + jolt * 0.9 - fall * 9
	local a = 1 - math.Clamp((gone - 0.75) / 0.25, 0, 1)

	K.Tilt(nil, x + w / 2, y + h / 2, ang, 1 + (1 - math.min(slide, 1)) * 0.1 - jolt * 0.012)
	K.Paper(x, y, w, h, 221, 216, 203, 255 * a, #t.name, 1.4)
	if hit > 0 then
		if not t.hit and hit >= 1 then
			t.hit = true
			LocalPlayer():EmitSound("physics/cardboard/cardboard_box_impact_soft2.wav", 75, 90, 0.35)
		end
		local e = math.Clamp(hit, 0, 1)
		local s = mark * (1.9 - 0.9 * e * e)
		DrawIcon({ img = t.img }, x + pad + mark / 2 - s / 2, y + h / 2 - s / 2, s, true, a * math.min(e * 1.6, 1), true)
	end
	local tx = x + pad + mark + U(24)
	local ca = Ease((age - 0.35) / 0.35) * a
	draw.SimpleText("Achievement unlocked", "FracAch_Italic", tx, y + U(18), Color(150, 30, 26, 255 * ca), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	if age > 0.5 then draw.SimpleText(K.DecText(t.dec), t.font, tx, y + U(72), Color(INK.r, INK.g, INK.b, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
	for i, line in ipairs(t.lines) do
		local la = Ease((age - 0.85 - i * 0.1) / 0.4) * a
		draw.SimpleText(line, "FracAch_Italic", tx, y + U(100) + (i - 1) * U(27) + (1 - la) * U(5), Color(INKSOFT.r, INKSOFT.g, INKSOFT.b, 255 * la), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
	K.TiltEnd()
end)