-- Achievements: the menu (pause menu > Achievements) and the unlock toast.
-- Fractured style: black and white, serif, the gibberish decode on names.

hg.achievements = hg.achievements or {}
hg.achievements.achievements_data = hg.achievements.achievements_data or {}
hg.achievements.achievements_data.player_achievements = hg.achievements.achievements_data.player_achievements or {}
hg.achievements.achievements_data.created_achevements = hg.achievements.achievements_data.created_achevements or {}
hg.achievements.MenuPanel = hg.achievements.MenuPanel or nil

concommand.Add("hg_achievements", function() print("use esc menu") end)

local function U(n) return math.floor(n * ScrH() / 1080) end
local function Ease(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end

local function Fonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight, italic)
		surface.CreateFont(name, { font = face, size = math.max(11, math.floor(size * ScrH() / 1080)), weight = weight or 400, italic = italic, antialias = true, extended = true })
	end
	mk("FracAch_Title", 64, 500)
	mk("FracAch_Count", 26, 500)
	mk("FracAch_Row", 24, 500)
	mk("FracAch_RowSmall", 15, 400)
	mk("FracAch_Name", 44, 500)
	mk("FracAch_Desc", 21, 400)
	mk("FracAch_Label", 15, 400)
	mk("FracAch_Note", 18, 400, true)
	mk("FracAch_Toast", 22, 500)
	mk("FracAch_ToastLabel", 13, 400)
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracAch_Fonts", Fonts)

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

-- a little cracked-glass mark for achievements with no picture
local function Mark(cx, cy, r, col)
	surface.SetDrawColor(col)
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2 + 0.3
		local a2 = a + 0.25
		surface.DrawLine(cx, cy, cx + math.cos(a) * r, cy + math.sin(a) * r)
		surface.DrawLine(cx + math.cos(a) * r * 0.5, cy + math.sin(a) * r * 0.5, cx + math.cos(a2) * r * 0.55, cy + math.sin(a2) * r * 0.55)
	end
end

local function DrawIcon(ach, x, y, s, unlocked, alpha)
	surface.SetDrawColor(0, 0, 0, 200 * alpha)
	surface.DrawRect(x, y, s, s)
	local m = ach.img ~= "homigrad/vgui/models/star.png" and Mat(ach.img) or nil
	local v = unlocked and 255 or 70
	if m then
		surface.SetMaterial(m)
		surface.SetDrawColor(v, v, v, 255 * alpha)
		surface.DrawTexturedRect(x + s * 0.12, y + s * 0.12, s * 0.76, s * 0.76)
		draw.NoTexture()
	else
		Mark(x + s / 2, y + s / 2, s * 0.32, Color(v, v, v, 255 * alpha))
	end
	surface.SetDrawColor(255, 255, 255, (unlocked and 200 or 40) * alpha)
	surface.DrawOutlinedRect(x, y, s, s, 1)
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
	local titleSc = hg.FracScramble and hg.FracScramble("ACHIEVEMENTS")
	if titleSc then hg.FracScrambleStart(titleSc, 0, 0.6) end
	local nameSc

	local function Select(ach)
		if selected == ach then return end
		selected = ach
		root.selT = RealTime()
		if hg.FracScramble then
			nameSc = hg.FracScramble(string.upper(ach.name or ""))
			hg.FracScrambleStart(nameSc, 0, 0.45)
		end
	end

	local scroll = vgui.Create("DScrollPanel", root)
	local sbar = scroll:GetVBar()
	sbar:SetWide(U(3))
	sbar:SetHideButtons(true)
	function sbar:Paint(w, h) surface.SetDrawColor(255, 255, 255, 12) surface.DrawRect(0, 0, w, h) end
	function sbar.btnGrip:Paint(w, h) surface.SetDrawColor(255, 255, 255, 120) surface.DrawRect(0, 0, w, h) end

	local function Layout()
		local w, h = parent:GetWide(), parent:GetTall()
		root:SetSize(w, h)
		local listW = math.min(U(620), w * 0.42)
		scroll:SetPos(U(90), U(230))
		scroll:SetSize(listW, h - U(230) - U(90))
		root.listW = listW
	end

	function root:UpdateValues()
		scroll:Clear()
		local list = Sorted()
		local lastGroup
		for i, ach in ipairs(list) do
			-- section header when the group changes
			local group = ach.group or "GENERAL"
			if group ~= lastGroup then
				lastGroup = group
				local got, total = 0, 0
				for _, o in ipairs(list) do
					if (o.group or "GENERAL") == group then
						total = total + 1
						local _, _, d = Progress(o)
						if d then got = got + 1 end
					end
				end
				local head = scroll:Add("DPanel")
				head:Dock(TOP)
				head:DockMargin(0, i == 1 and 0 or U(18), U(10), U(8))
				head:SetTall(U(26))
				head.Paint = function(self, w, h)
					local a = Ease((RealTime() - openT - 0.05 - i * 0.035) / 0.35)
					draw.SimpleText(group, "FracAch_Label", 0, h / 2, Color(170, 170, 170, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					draw.SimpleText(got .. " / " .. total, "FracAch_Label", w, h / 2, Color(120, 120, 120, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
					surface.SetFont("FracAch_Label")
					local tw = surface.GetTextSize(group)
					surface.SetDrawColor(255, 255, 255, 30 * a)
					surface.DrawRect(tw + U(12), h / 2, w - tw - U(70), 1)
				end
			end
			local row = scroll:Add("DButton")
			row:Dock(TOP)
			row:DockMargin(0, 0, U(10), U(8))
			row:SetTall(U(74))
			row:SetText("")
			row.hov = 0
			row.Paint = function(self, w, h)
				local a = Ease((RealTime() - openT - 0.1 - i * 0.035) / 0.35)
				local cur, need, done = Progress(ach)
				local sel = selected == ach
				self.hov = LerpFT(0.2, self.hov, (self:IsHovered() or sel) and 1 or 0)
				surface.SetDrawColor(0, 0, 0, (130 + 60 * self.hov) * a)
				surface.DrawRect(0, 0, w, h)
				if self.hov > 0.01 then
					surface.SetDrawColor(236, 236, 236, 230 * self.hov * a)
					surface.DrawRect(0, 0, w * self.hov, h)
				end
				surface.SetDrawColor(255, 255, 255, (done and 70 or 25) * a)
				surface.DrawOutlinedRect(0, 0, w, h, 1)
				-- bar on the left: solid when unlocked
				surface.SetDrawColor(235, 235, 235, (done and 230 or 50) * a)
				surface.DrawRect(0, 0, 2, h)

				local inv = self.hov
				local s = h - U(20)
				DrawIcon(ach, U(12), U(10), s, done, a)
				local tx = U(12) + s + U(16)
				local nv = Lerp(inv, done and 240 or 150, 15)
				draw.SimpleText(ach.name or "?", "FracAch_Row", tx, U(14), Color(nv, nv, nv, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

				local status
				if done then status = "UNLOCKED"
				elseif need > 1 then status = string.Comma(cur) .. " / " .. string.Comma(need)
				else status = "LOCKED" end
				local sv = Lerp(inv, done and 200 or 100, 60)
				draw.SimpleText(status, "FracAch_RowSmall", w - U(16), U(16), Color(sv, sv, sv, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

				-- thin progress line
				local bx, by, bw = tx, h - U(20), w - tx - U(16)
				local lv = Lerp(inv, 255, 0)
				surface.SetDrawColor(lv, lv, lv, 30 * a)
				surface.DrawRect(bx, by, bw, 1)
				surface.SetDrawColor(lv, lv, lv, 200 * a)
				surface.DrawRect(bx, by, bw * (cur / need) * Ease((RealTime() - openT - 0.3 - i * 0.03) / 0.8), 1)
				if ach.key == FEATURED then
					draw.SimpleText("*", "FracAch_Row", w - U(16), h - U(16), Color(nv, nv, nv, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
				end
			end
			row.OnCursorEntered = function() surface.PlaySound("shitty/tap-resonant.wav") end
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
		-- header
		local title = titleSc and hg.FracScrambleText(titleSc) or "ACHIEVEMENTS"
		draw.SimpleText(title, "FracAch_Title", U(90), U(100), Color(245, 245, 245, 255 * Ease(t / 0.3)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		local list = Sorted()
		local got = 0
		for _, a in ipairs(list) do local _, _, d = Progress(a) if d then got = got + 1 end end
		draw.SimpleText(got .. " / " .. #list .. " UNLOCKED", "FracAch_Count", w - U(90), U(110), Color(220, 220, 220), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		local lw = (w - U(180)) * Ease(t / 0.6)
		surface.SetDrawColor(255, 255, 255, 40)
		surface.DrawRect(U(90), U(170), lw, 1)
		surface.SetDrawColor(255, 255, 255, 200)
		surface.DrawRect(U(90), U(170), lw * (#list > 0 and got / #list or 0), 1)

		-- detail on the right
		if not selected then return end
		local x0 = U(90) + (self.listW or U(600)) + U(70)
		local x1 = w - U(90)
		local pw = x1 - x0
		local y = U(230)
		local st = RealTime() - (self.selT or 0)
		local a = Ease(st / 0.3)
		local cur, need, done = Progress(selected)

		surface.SetDrawColor(0, 0, 0, 120)
		surface.DrawRect(x0, y, pw, h - y - U(90))
		surface.SetDrawColor(255, 255, 255, 30)
		surface.DrawOutlinedRect(x0, y, pw, h - y - U(90), 1)
		local pad = U(36)
		local cx = x0 + pad
		y = y + pad

		local is = U(150)
		DrawIcon(selected, cx, y + (1 - a) * U(8), is, done, a)
		local tx = cx + is + U(28)
		draw.SimpleText(done and "UNLOCKED" or "LOCKED", "FracAch_Label", tx, y + U(8), Color(done and 230 or 120, done and 230 or 120, done and 230 or 120, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		local nm = nameSc and hg.FracScrambleText(nameSc) or string.upper(selected.name or "")
		local nameLines = Wrap(nm, "FracAch_Name", x1 - pad - tx)
		local ny = y + U(30)
		for _, line in ipairs(nameLines) do
			draw.SimpleText(line, "FracAch_Name", tx, ny, Color(245, 245, 245, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			ny = ny + U(46)
		end

		-- progress
		local py = y + is - U(26)
		local bw = x1 - pad - tx
		surface.SetDrawColor(255, 255, 255, 35)
		surface.DrawRect(tx, py, bw, U(3))
		surface.SetDrawColor(240, 240, 240, 230)
		surface.DrawRect(tx, py, bw * (cur / need) * Ease(st / 0.7), U(3))
		local ptxt = need > 1 and (string.Comma(cur) .. " / " .. string.Comma(need) .. "   " .. math.floor(cur / need * 100) .. "%") or (done and "DONE" or "NOT YET")
		draw.SimpleText(ptxt, "FracAch_Label", tx + bw, py + U(10), Color(170, 170, 170, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

		y = y + is + U(40)
		surface.SetDrawColor(255, 255, 255, 40)
		surface.DrawRect(cx, y, pw - pad * 2, 1)
		y = y + U(26)

		draw.SimpleText("HOW TO GET IT", "FracAch_Label", cx, y, Color(140, 140, 140, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		y = y + U(26)
		for i, line in ipairs(Wrap(selected.description, "FracAch_Desc", pw - pad * 2)) do
			local la = Ease((st - i * 0.05) / 0.3)
			draw.SimpleText(line, "FracAch_Desc", cx, y + (1 - la) * U(5), Color(215, 215, 215, 255 * la), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			y = y + U(28)
		end

		local note = NOTES[selected.key]
		if note then
			y = y + U(18)
			draw.SimpleText(done and "REWARD" or "UNLOCKS", "FracAch_Label", cx, y, Color(140, 140, 140, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			y = y + U(26)
			for _, line in ipairs(Wrap(note, "FracAch_Note", pw - pad * 2)) do
				draw.SimpleText(line, "FracAch_Note", cx, y, Color(165, 165, 165, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				y = y + U(25)
			end
		end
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
	table.insert(AchTable, 1, { start = RealTime(), name = name, img = img, sc = hg.FracScramble and hg.FracScramble(string.upper(name)) })
	if AchTable[1].sc then hg.FracScrambleStart(AchTable[1].sc, 0.25, 0.6) end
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
		local name = t.sc and hg.FracScrambleText(t.sc) or string.upper(t.name)
		surface.SetFont("FracAch_Toast")
		local tw = surface.GetTextSize(name)
		local h = U(78)
		local w = math.max(U(320), tw + h + U(40))
		local x = U(30) - (1 - inA) * U(40)
		local y = ScrH() - U(40) - h - (i - 1) * (h + U(10))
		surface.SetDrawColor(0, 0, 0, 220 * a)
		surface.DrawRect(x, y, w, h)
		surface.SetDrawColor(255, 255, 255, 60 * a)
		surface.DrawOutlinedRect(x, y, w, h, 1)
		surface.SetDrawColor(235, 235, 235, 230 * a)
		surface.DrawRect(x, y, 2, h)
		DrawIcon({ img = t.img }, x + U(12), y + U(12), h - U(24), true, a)
		local tx = x + h + U(6)
		draw.SimpleText("ACHIEVEMENT UNLOCKED", "FracAch_ToastLabel", tx, y + U(18), Color(160, 160, 160, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(name, "FracAch_Toast", tx, y + U(38), Color(245, 245, 245, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		-- a line that runs out under the name while it's up
		local k = math.Clamp(age / TOAST_LIFE, 0, 1)
		surface.SetDrawColor(255, 255, 255, 90 * a)
		surface.DrawRect(x, y + h - 1, w * (1 - k), 1)
	end
end)
