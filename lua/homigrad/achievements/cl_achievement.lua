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
local GROUP_NAMES = { GENERAL = "Anywhere", GAMEMODES = "In a game mode" }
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
	local GROUP_ORDER = { GENERAL = 1, GAMEMODES = 2 }
	table.sort(list, function(a, b)
		local ga, gb = GROUP_ORDER[a.group or "GENERAL"] or 3, GROUP_ORDER[b.group or "GENERAL"] or 3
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
		local list = Sorted()
		local lastGroup
		for i, ach in ipairs(list) do
			-- a heading when the group changes
			local group = ach.group or "GENERAL"
			if group ~= lastGroup then
				lastGroup = group
				local head = scroll:Add("DPanel")
				head:Dock(TOP)
				head:DockMargin(0, i == 1 and 0 or U(20), U(14), U(4))
				head:SetTall(U(40))
				head.Paint = function(self, w, h)
					draw.SimpleText(GROUP_NAMES[group] or group, "FracK_Num", U(18), h / 2, Color(190, 185, 176, 255 * Ease((RealTime() - openT - i * 0.02) / 0.35)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				end
			end
			local row = scroll:Add("DButton")
			row:Dock(TOP)
			row:DockMargin(0, 0, U(14), 0)
			row:SetTall(U(62))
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
-- unlock toast, bottom left
---------------------------------------------------------------------------
hg.achievements.NewAchievements = hg.achievements.NewAchievements or {}
local AchTable = hg.achievements.NewAchievements
net.Receive("hg_NewAchievement", function()
	local name, img = net.ReadString(), net.ReadString()
	table.insert(AchTable, 1, { start = RealTime(), name = name, img = img })
	surface.PlaySound("homigrad/vgui/achievement_earned.wav")
end)

local TOAST_LIFE = 7
hook.Add("HUDPaint", "hg_NewAchievement", function()
	for i = #AchTable, 1, -1 do
		local t = AchTable[i]
		local age = RealTime() - t.start
		if age > TOAST_LIFE then table.remove(AchTable, i) continue end
		local inA = Ease(age / 0.4)
		local outA = 1 - Ease((age - (TOAST_LIFE - 0.5)) / 0.5)
		local a = math.min(inA, outA)
		-- a scrap of paper slapped down in the corner
		local big = K.TextW(t.name, "FracK_Head") < U(460) and "FracK_Head" or "FracK_Sub"
		local tw = K.TextW(t.name, big)
		local h = U(112)
		local w = math.max(U(380), tw + h + U(60))
		local x = U(44) - (1 - inA) * U(90)
		local y = ScrH() - U(60) - h - (i - 1) * (h + U(16)) + (1 - outA) * U(30)
		K.Tilt(nil, x + w / 2, y + h / 2, -1.4 - (1 - inA) * 5, 1 + (1 - inA) * 0.12)
		K.Paper(x, y, w, h, 221, 216, 203, 255 * a, #t.name, 1.4)
		DrawIcon({ img = t.img }, x + U(22), y + U(22), h - U(44), true, a, true)
		draw.SimpleText("Achievement unlocked", "FracAch_Italic", x + h, y + U(18), Color(INKSOFT.r, INKSOFT.g, INKSOFT.b, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(t.name, big, x + h, y + U(70), Color(INK.r, INK.g, INK.b, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		K.TiltEnd()	end
end)
