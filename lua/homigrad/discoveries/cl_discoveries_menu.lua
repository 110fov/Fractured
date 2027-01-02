-- Discoveries menu: the list of learned weapons on the left, a turnable 3D
-- model of the picked one on the right with its name above and notes below.

local K = hg.Kit
local function U(n) return math.floor(n * ScrH() / 1080) end

local function Fonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight, head)
		surface.CreateFont(name, { font = head and K.HEAD or face, size = math.max(12, U(size)), weight = weight or 400, antialias = true, extended = true })
	end
	mk("FracDisc_Row", 24, 400)
	mk("FracDisc_Count", 20, 400)
	mk("FracDisc_Name", 62, 400, true)
	mk("FracDisc_Body", 22, 400)
	mk("FracDisc_Hint", 18, 400)
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracDisc_Fonts", Fonts)

local function Wrap(text, font, maxW)
	surface.SetFont(font)
	local lines = {}
	for para in string.gmatch((text or "") .. "\n", "(.-)\n") do
		local line = ""
		for _, word in ipairs(string.Explode(" ", para)) do
			local test = line == "" and word or (line .. " " .. word)
			if surface.GetTextSize(test) > maxW and line ~= "" then
				lines[#lines + 1] = line
				line = word
			else
				line = test
			end
		end
		lines[#lines + 1] = line
	end
	return lines
end

local function WorldModelOf(class)
	local stored = weapons.GetStored(class)
	local mdl = stored and stored.WorldModel
	if not isstring(mdl) or mdl == "" then mdl = stored and stored.ViewModel end
	local valid = hg.WeaponPreviewValidModel or function(m) return util.IsValidModel(m) end
	if not isstring(mdl) or mdl == "" or not valid(mdl) then return nil end
	return mdl
end

-- "Weapons - Pistols" / "ZCity Other" -> "Pistols" / "Everything else"
local function GroupOf(class)
	local stored = weapons.GetStored(class)
	local cat = stored and isstring(stored.Category) and stored.Category or ""
	cat = string.gsub(cat, "^.*%s%-%s", "")
	cat = string.Trim((string.gsub(cat, "^[Zz][Cc]ity%s*", "")))
	local low = string.lower(cat)
	if cat == "" or low == "other" then return "Everything else" end
	return cat
end

function hg.OpenDiscoveriesMenu(opts)
	opts = opts or {}
	if not hg.FracScreen then return end

	local scr = hg.FracScreen({
		title = "Discoveries",
		subtitle = "Everything you have learned to hold, and everything you have not",
		track = "discoveries",
		lamp = { 0.55, 0.2 },
		fromPause = opts.fromPause,
	})
	local content = scr.Content
	local cw, ch = content:GetSize()
	local openT = RealTime()

	-- sorted into groups; in each the ones you know first
	local all = hg.DiscoveryAll and hg.DiscoveryAll() or {}
	local groups, byName, found, known = {}, {}, {}, {}
	for _, class in ipairs(all) do
		known[class] = hg.IsDiscovered(class) and true or false
		if known[class] then found[#found + 1] = class end
		local name = GroupOf(class)
		local gr = byName[name]
		if not gr then
			gr = { name = name, have = {}, miss = {} }
			byName[name] = gr
			groups[#groups + 1] = gr
		end
		local to = known[class] and gr.have or gr.miss
		to[#to + 1] = class
	end
	table.sort(groups, function(a, b)
		if (a.name == "Everything else") ~= (b.name == "Everything else") then return b.name == "Everything else" end
		return a.name < b.name
	end)

	local listW = math.floor(cw * 0.27)
	local noteW = math.floor(cw * 0.26)
	local midX, midW = listW + U(40), cw - listW - noteW - U(90)
	local noteX = cw - noteW
	local Select

	-------------------------------------------------------------------
	-- left: how many, a search line, the list
	-------------------------------------------------------------------
	local left = vgui.Create("EditablePanel", content)
	left:SetSize(listW, ch)
	left.Paint = function(self, w, h)
		draw.SimpleText(#found .. " of " .. #all .. " learned", "FracDisc_Count", 0, 0, Color(186, 181, 172), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		local p = #all > 0 and #found / #all or 0
		draw.SimpleText(math.floor(p * 100) .. " in 100", "FracDisc_Count", w - U(16), 0, Color(118, 115, 109), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		K.Stroke(0, U(26), w - U(10), U(16), 1, 236, 230, 218, 30)
		K.Stroke(0, U(26), w - U(10), U(16), p * K.InOut((RealTime() - openT - 0.2) / 0.9), 172, 32, 27, 255)
	end

	local rows = {}
	local find = vgui.Create("DTextEntry", left)
	find:SetPos(0, U(56))
	find:SetSize(listW - U(16), U(38))
	find:SetFont("FracDisc_Row")
	find:SetDrawLanguageID(false)
	find:SetUpdateOnType(true)
	find.Paint = function(self, w, h)
		surface.SetDrawColor(232, 229, 221, self:HasFocus() and 150 or 46)
		surface.DrawRect(0, h - 2, w, 2)
		if self:GetValue() == "" then
			draw.SimpleText("Search", "FracDisc_Row", U(4), h / 2, Color(112, 109, 104), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		self:DrawTextEntryText(Color(232, 229, 221), Color(150, 40, 36), Color(232, 229, 221))
	end

	local scroll = vgui.Create("DScrollPanel", left)
	scroll:SetPos(0, U(104))
	scroll:SetSize(listW, ch - U(104))
	K.Bar(scroll)

	find.OnValueChange = function(self, v)
		local q = string.lower(string.Trim(v or ""))
		for _, r in ipairs(rows) do
			-- what you have not learned cannot be looked up by name
			r:SetVisible(q == "" or (r.findName ~= nil and string.find(r.findName, q, 1, true) ~= nil))
		end
		scroll:GetCanvas():InvalidateLayout()
		scroll:GetVBar():SetScroll(0)
	end

	-------------------------------------------------------------------
	-- middle: the thing itself
	-------------------------------------------------------------------
	local selected, group
	local shotAt = 0
	local filmH = U(118)
	local model = vgui.Create("DModelPanel", content)
	model:SetPos(midX, U(76))
	model:SetSize(midW, ch - U(76) - filmH - U(46))
	model:SetFOV(32)
	model:SetAmbientLight(Color(70, 70, 70))
	model:SetDirectionalLight(BOX_TOP, Color(255, 255, 255))
	model:SetDirectionalLight(BOX_FRONT, Color(150, 150, 150))
	model:SetDirectionalLight(BOX_RIGHT, Color(90, 90, 90))
	model.yaw, model.pitch, model.yawV = 30, 12, 18
	model.dist, model.center, model.zoom = 60, Vector(), 1

	function model:LayoutEntity(ent)
		-- drag to turn; on release it keeps a little spin and settles to a slow idle turn
		if self.dragging then
			local mx, my = gui.MousePos()
			local dx, dy = mx - self.lastX, my - self.lastY
			self.lastX, self.lastY = mx, my
			self.yaw = self.yaw - dx * 0.45
			self.pitch = math.Clamp(self.pitch + dy * 0.3, -60, 60)
			self.yawV = -dx * 0.45 / math.max(FrameTime(), 0.001)
		else
			self.yawV = Lerp(FrameTime() * 2, self.yawV, 14)
			self.yaw = self.yaw + self.yawV * FrameTime()
		end
		self.zoomL = LerpFT(0.15, self.zoomL or self.zoom, self.zoom)
		local dir = Angle(self.pitch, self.yaw, 0):Forward()
		self:SetLookAt(self.center)
		self:SetCamPos(self.center + dir * self.dist * self.zoomL)
		ent:SetAngles(Angle(0, 0, 0))
	end
	model.fitMul = 1.75
	function model:PreDrawModel(ent)
		if hg.WeaponPreviewPreDraw then return hg.WeaponPreviewPreDraw(self, ent) end
		return true
	end
	function model:OnMousePressed(code)
		if code ~= MOUSE_LEFT then return end
		self.dragging = true
		self.lastX, self.lastY = gui.MousePos()
		self:MouseCapture(true)
	end
	-- scroll to zoom in and out
	function model:OnMouseWheeled(delta)
		self.zoom = math.Clamp(self.zoom - delta * 0.12, 0.4, 2.2)
		return true
	end
	function model:OnMouseReleased()
		self.dragging = false
		self:MouseCapture(false)
	end
	local basePaint = model.Paint
	function model:Paint(w, h)
		local t = RealTime() - shotAt
		local flick = 1 + 0.04 * math.sin(RealTime() * 6.1) * math.sin(RealTime() * 1.9)
		-- light from above and what it leaves on the table
		K.Glow(w / 2, h * 0.42, w * 0.5, h * 0.52, 150, 142, 128, 74 * flick)
		K.Glow(w / 2, h * 0.88, w * 0.4, h * 0.07, 216, 208, 192, 90 * flick)
		if not selected then
			draw.SimpleText("Inspect a weapon to learn it", "FracDisc_Count", w / 2, h / 2, Color(150, 146, 139), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			return
		end
		if IsValid(self.Entity) then
			basePaint(self, w, h)
		else
			draw.SimpleText("No picture of it", "FracDisc_Count", w / 2, h / 2, Color(118, 115, 109), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		K.Glitch(w * 0.1, 0, w * 0.8, h, 1 - math.Clamp(t / 0.28, 0, 1))
		draw.SimpleText("Drag to turn it, scroll to come closer", "FracDisc_Hint", w / 2, h - U(2), Color(108, 105, 100), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
	end

	-- its name over it, and the rest of its kind under it
	local head = vgui.Create("Panel", content)
	head:SetPos(midX, 0)
	head:SetSize(midW, U(80))
	head:SetMouseInputEnabled(false)
	head.Paint = function(self, w, h)
		if not selected then return end
		local text = known[selected] and hg.DiscoveryRealName(selected) or "Not learned"
		K.Text(K.Say("disc name", K.Fit(text, "FracDisc_Name", w), 0, 0.4), "FracDisc_Name", w / 2, h / 2, Color(236, 232, 224), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	local film = vgui.Create("EditablePanel", content)
	film:SetPos(midX, ch - filmH)
	film:SetSize(midW, filmH)
	local FRAMES = 5
	local first = 1
	local function Kind()
		local out = {}
		if group then
			for _, c in ipairs(group.have) do out[#out + 1] = c end
			for _, c in ipairs(group.miss) do out[#out + 1] = c end
		end
		return out
	end
	local kind = {}
	film.Paint = function(self, w, h)
		if group then
			draw.SimpleText(group.name .. ", " .. #group.have .. " of " .. (#group.have + #group.miss), "FracDisc_Hint", w / 2, -U(12), Color(150, 146, 139), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
		end
	end
	for i = 1, FRAMES do
		local b = vgui.Create("DButton", film)
		local bw = math.floor(midW / FRAMES)
		b:SetPos((i - 1) * bw, 0)
		b:SetSize(bw, filmH)
		b:SetText("")
		b.k = 0
		b.Paint = function(self, w, h)
			local class = kind[first + i - 1]
			if not class then return true end
			local on = class == selected
			self.k = K.To(self.k, (on or self:IsHovered()) and 1 or 0, 13)
			K.Glow(w / 2, h * 0.44, w * 0.5, h * 0.5, 200, 192, 176, 26 + 60 * self.k)
			local sx, sy = self:LocalToScreen(U(12), U(4))
			local mdl = K.WeaponModel(class)
			if mdl then K.Model(mdl, sx, sy, w - U(24), h - U(42), { light = known[class] and (0.55 + 0.6 * self.k) or 0, yaw = on and math.sin(RealTime() * 0.8) * 20 or 0 }) end
			local label = known[class] and hg.DiscoveryRealName(class) or "Not learned"
			K.Painted(K.Fit(label, "FracDisc_Hint", w - U(34)), "FracDisc_Hint", w / 2, h - U(18), 1, on and K.Out(self.k) or 0, 1, Lerp(self.k, 146, 232))
			return true
		end
		b.OnCursorEntered = function() if kind[first + i - 1] then surface.PlaySound("ui/buttonrollover.wav") end end
		b.DoClick = function() if kind[first + i - 1] then Select(kind[first + i - 1]) end end
		b.OnMouseWheeled = function(_, delta)
			first = math.Clamp(first - delta, 1, math.max(1, #kind - FRAMES + 1))
			return true
		end
	end

	-------------------------------------------------------------------
	-- right: what is known about it, on paper
	-------------------------------------------------------------------
	local INK, SOFTINK = Color(26, 23, 21), Color(92, 84, 76)
	local facts, notes = {}, {}
	local note = vgui.Create("Panel", content)
	note:SetPos(noteX, 0)
	note:SetSize(noteW, ch)
	note:SetMouseInputEnabled(false)
	note.Paint = function(self, w, h)
		if not selected then return end
		local t = RealTime() - shotAt
		local k = K.Out(t / 0.3)
		local pad, lh, fh = U(30), U(28), U(34)
		local room = math.floor((h - pad * 2 - U(60) - #facts * fh - U(20)) / lh)
		local shownLines = math.min(#notes, math.max(room, 1))
		local ph = math.max(pad * 2 + U(56) + #facts * fh + (#facts > 0 and U(20) or 0) + shownLines * lh, U(240))
		local old = DisableClipping(true)
		K.Tilt(self, w / 2, ph / 2, 1.1 + (1 - k) * 2.2, 1 + (1 - k) * 0.03)
		K.Paper(0, 0, w, ph, 221, 216, 203, 255 * K.Out((RealTime() - openT - 0.1) / 0.3), #selected, 1.5)
		local y = pad
		draw.SimpleText(K.Say("disc note", known[selected] and "Notes" or "No notes", 0.05), "FracK_Sub", pad, y, Color(150, 30, 26), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		y = y + U(56)
		for i, f in ipairs(facts) do
			local a = K.Out((t - 0.05 - i * 0.04) / 0.3)
			draw.SimpleText(f[1], "FracDisc_Body", pad, y, Color(SOFTINK.r, SOFTINK.g, SOFTINK.b, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText(f[2], "FracDisc_Body", w - pad, y, Color(INK.r, INK.g, INK.b, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
			surface.SetDrawColor(SOFTINK.r, SOFTINK.g, SOFTINK.b, 55 * a)
			surface.DrawRect(pad, y + fh - U(5), (w - pad * 2) * a, 1)
			y = y + fh
		end
		if #facts > 0 then y = y + U(16) end
		for i = 1, shownLines do
			local a = K.Out((t - 0.15 - i * 0.035) / 0.3)
			draw.SimpleText(notes[i], "FracDisc_Body", pad, y + (1 - a) * U(6), Color(INK.r, INK.g, INK.b, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			y = y + lh
		end
		K.TiltEnd()
		DisableClipping(old)
	end

	Select = function(class, quiet)
		if selected == class then return end
		selected, shotAt = class, RealTime()
		local mine = known[class]
		group = byName[GroupOf(class)]
		kind = Kind()
		local at = 1
		for i, c in ipairs(kind) do if c == class then at = i break end end
		first = math.Clamp(at - math.floor(FRAMES / 2), 1, math.max(1, #kind - FRAMES + 1))

		local inner = noteW - U(60)
		notes = Wrap(mine and hg.DiscoveryDescription(class) or hg.IsInspectable(class) and "You have never had a proper look at one of these.\n\nFind it, pick it up and inspect it. It is written down here for good after that." or "You have never held one of these.\n\nFind it and pick it up. It is written down here for good after that.", "FracDisc_Body", inner)
		facts = {}
		if mine and hg.WeaponFacts then
			local ok, res = pcall(hg.WeaponFacts, class)
			if ok and istable(res) then
				for i = 1, math.min(#res, 8) do
					local label = tostring(res[i][1])
					facts[i] = { label, K.Fit(tostring(res[i][2]), "FracDisc_Body", inner - K.TextW(label, "FracDisc_Body") - U(16)) }
				end
			end
		end

		local mdl, bodygroups, hideArms
		if hg.WeaponPreviewModel then mdl, bodygroups, hideArms = hg.WeaponPreviewModel(class) end
		mdl = mdl or WorldModelOf(class)
		if mdl then
			model:SetModel(mdl)
			-- a shape in the dark until you have learned it
			model:SetColor(mine and color_white or color_black)
			local ent = model.Entity
			if IsValid(ent) then
				local mins, maxs = ent:GetRenderBounds()
				model.center = (mins + maxs) * 0.5
				model.dist = math.max((maxs - mins):Length(), 8) * 1.75
				if hg.SetupWeaponPreview then hg.SetupWeaponPreview(model, mdl, bodygroups, hideArms) end
				model.yawV = 220 -- a quick spin in when it changes
				model.zoom = 1
			end
		else
			if IsValid(model.Entity) then model.Entity:Remove() end
			model.Entity = nil
		end
		if not quiet then surface.PlaySound("shitty/tap-resonant.wav") end
	end

	-------------------------------------------------------------------
	-- the rows
	-------------------------------------------------------------------
	local n = 0
	for gi, gr in ipairs(groups) do
		local headRow = vgui.Create("DPanel", scroll)
		headRow:Dock(TOP)
		headRow:DockMargin(0, gi == 1 and 0 or U(16), U(10), U(2))
		headRow:SetTall(U(40))
		headRow.Paint = function(self, w, h)
			draw.SimpleText(gr.name, "FracK_Num", U(2), h / 2, Color(214, 209, 199), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(#gr.have .. " of " .. (#gr.have + #gr.miss), "FracDisc_Hint", w - U(12), h / 2, Color(128, 124, 118), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
		rows[#rows + 1] = headRow
		for pass, set in ipairs({ gr.have, gr.miss }) do
			for _, class in ipairs(set) do
				n = n + 1
				local mine = pass == 1
				local row = vgui.Create("DButton", scroll)
				rows[#rows + 1] = row
				row:Dock(TOP)
				row:DockMargin(0, 0, U(10), 0)
				row:SetTall(U(38))
				row:SetText("")
				local real = hg.DiscoveryRealName(class)
				if mine then row.findName = string.lower(real) end
				local label = K.Fit(mine and real or hg.DiscoveryUnknownName(class), "FracDisc_Row", listW - U(100))
				local dec = K.Dec(label, 0.15 + math.min(n, 18) * 0.03, 0.35)
				local learned = hg.DiscoveryJustLearned and hg.DiscoveryJustLearned[class]
				row.hov, row.sel = 0, 0
				row.Paint = function(self, w, h)
					self.hov = K.To(self.hov, self:IsHovered() and 1 or 0, 14)
					self.sel = K.To(self.sel, selected == class and 1 or 0, 13)
					local x = U(14) + U(10) * math.max(self.hov, self.sel)
					-- the unknown ones never hold still while you look at them
					local text = not mine and self:IsHovered() and K.Fit(hg.DiscoveryUnknownName(class, true), "FracDisc_Row", listW - U(100)) or K.DecText(dec)
					K.Painted(text, "FracDisc_Row", x, h / 2, 0, K.Out(self.sel), 1, Lerp(self.hov, mine and 182 or 84, mine and 245 or 140))
					if learned and RealTime() - learned < 600 then
						draw.SimpleText("New", "FracDisc_Hint", w - U(12), h / 2, Color(214, 72, 62), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
					end
					return true
				end
				row.OnCursorEntered = function() surface.PlaySound("ui/buttonrollover.wav") end
				row.DoClick = function() Select(class) end
			end
		end
	end

	-- the last thing you learned, or the first you know
	local start, when = found[1], 0
	for class, at in pairs(hg.DiscoveryJustLearned or {}) do
		if known[class] and at > when then start, when = class, at end
	end
	start = start or all[1]
	if start then Select(start, true) end
	return scr
end