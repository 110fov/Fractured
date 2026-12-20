-- Discoveries menu: the list of learned weapons on the left, a turnable 3D
-- model of the picked one on the right with its name above and notes below.

local function U(n) return math.floor(n * ScrH() / 1080) end

local function Fonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight)
		surface.CreateFont(name, { font = face, size = math.max(12, U(size)), weight = weight or 400, antialias = true, extended = true })
	end
	mk("FracDisc_Row", 24, 400)
	mk("FracDisc_Count", 20, 400)
	mk("FracDisc_Name", 52, 500)
	mk("FracDisc_Body", 22, 400)
	mk("FracDisc_Hint", 16, 400)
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

function hg.OpenDiscoveriesMenu(opts)
	opts = opts or {}
	if not hg.FracScreen then return end

	local scr = hg.FracScreen({
		title = "DISCOVERIES",
		subtitle = "EVERYTHING YOU HAVE LEARNED TO HOLD",
		track = "discoveries",
		fromPause = opts.fromPause,
	})
	local content = scr.Content
	local cw, ch = content:GetSize()

	local all = hg.DiscoveryAll and hg.DiscoveryAll() or {}
	local found = {}
	for _, class in ipairs(all) do
		if hg.IsDiscovered(class) then found[#found + 1] = class end
	end

	local listW = math.floor(cw * 0.34)
	local gap = U(50)

	-- left: count + list
	local left = vgui.Create("EditablePanel", content)
	left:SetPos(0, 0)
	left:SetSize(listW, ch)
	left.Paint = function(self, w, h)
		draw.SimpleText(#found .. "  /  " .. #all .. "   DISCOVERED", "FracDisc_Count", 0, 0, Color(150, 150, 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		local p = #all > 0 and #found / #all or 0
		surface.SetDrawColor(255, 255, 255, 25)
		surface.DrawRect(0, U(30), w, 2)
		self.barK = LerpFT(0.06, self.barK or 0, p)
		surface.SetDrawColor(235, 235, 235, 220)
		surface.DrawRect(0, U(30), w * self.barK, 2)
	end

	local scroll = vgui.Create("DScrollPanel", left)
	scroll:SetPos(0, U(52))
	scroll:SetSize(listW, ch - U(52))
	local bar = scroll:GetVBar()
	bar:SetWide(U(4))
	bar:SetHideButtons(true)
	bar.Paint = function(_, w, h) surface.SetDrawColor(255, 255, 255, 12) surface.DrawRect(0, 0, w, h) end
	bar.btnGrip.Paint = function(_, w, h) surface.SetDrawColor(220, 220, 220, 120) surface.DrawRect(0, 0, w, h) end

	-- right: preview
	local right = vgui.Create("EditablePanel", content)
	right:SetPos(listW + gap, 0)
	right:SetSize(cw - listW - gap, ch)

	local selected
	local nameSc = hg.FracScramble("")
	local descLines = {}
	local descStart = 0
	local nameH, descTop = U(80), 0

	local model = vgui.Create("DModelPanel", right)
	model:SetPos(0, nameH)
	model:SetSize(right:GetWide(), math.floor((ch - nameH) * 0.62))
	model:SetFOV(32)
	model:SetAmbientLight(Color(70, 70, 70))
	model:SetDirectionalLight(BOX_TOP, Color(255, 255, 255))
	model:SetDirectionalLight(BOX_FRONT, Color(150, 150, 150))
	model:SetDirectionalLight(BOX_RIGHT, Color(90, 90, 90))
	model.yaw, model.pitch, model.yawV = 30, 12, 18
	model.dist, model.center, model.zoom = 60, Vector(), 1
	descTop = nameH + model:GetTall() + U(20)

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
		-- soft light pooled under the gun
		local steps = 18
		for i = steps, 1, -1 do
			local f = i / steps
			surface.SetDrawColor(255, 255, 255, 5 * (1 - f) + 1)
			local rw, rh = w * 0.7 * f, h * 0.22 * f
			draw.NoTexture()
			surface.DrawRect(w / 2 - rw / 2, h * 0.78 - rh / 2, rw, rh)
		end
		if not selected then
			draw.SimpleText(#found == 0 and "INSPECT A WEAPON TO LEARN IT" or "PICK SOMETHING ON THE LEFT", "FracDisc_Count", w / 2, h / 2, Color(120, 120, 120), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			return
		end
		if IsValid(self.Entity) then basePaint(self, w, h) end
		if selected and not IsValid(self.Entity) then
			draw.SimpleText("NO MODEL", "FracDisc_Count", w / 2, h / 2, Color(90, 90, 90), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		draw.SimpleText("DRAG TO TURN  /  SCROLL TO ZOOM", "FracDisc_Hint", w, h - U(4), Color(90, 90, 90), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
	end

	right.Paint = function(self, w, h)
		local now = RealTime()
		if selected then
			draw.SimpleText(hg.FracScrambleText(nameSc), "FracDisc_Name", 0, U(6), Color(240, 240, 240), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			surface.SetDrawColor(220, 220, 220, 50)
			surface.DrawRect(0, nameH - U(6), w, 1)
			surface.SetDrawColor(220, 220, 220, 50)
			surface.DrawRect(0, descTop - U(10), w, 1)
			draw.SimpleText("NOTES", "FracDisc_Hint", 0, descTop, Color(110, 110, 110), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			-- notes type in line by line
			local lh = U(28)
			for i, line in ipairs(descLines) do
				local a = math.Clamp((now - descStart - i * 0.05) / 0.3, 0, 1)
				if a > 0 then
					draw.SimpleText(line, "FracDisc_Body", 0, descTop + U(26) + (i - 1) * lh + (1 - a) * U(6), Color(200, 200, 200, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				end
				if descTop + U(26) + i * lh > h then break end
			end
		end
	end

	local function Select(class)
		if selected == class then return end
		selected = class
		nameSc = hg.FracScramble(string.upper(hg.DiscoveryRealName(class)))
		hg.FracScrambleStart(nameSc, 0, 0.45)
		descLines = Wrap(hg.DiscoveryDescription(class), "FracDisc_Body", right:GetWide())
		descStart = RealTime() + 0.15

		local mdl, bodygroups, hideArms
		if hg.WeaponPreviewModel then mdl, bodygroups, hideArms = hg.WeaponPreviewModel(class) end
		mdl = mdl or WorldModelOf(class)
		if mdl then
			model:SetModel(mdl)
			local ent = model.Entity
			if IsValid(ent) then
				local mins, maxs = ent:GetRenderBounds()
				local center, size = (mins + maxs) * 0.5, (maxs - mins):Length()
				model.center = center
				model.dist = math.max(size, 8) * 1.75
				if hg.SetupWeaponPreview then hg.SetupWeaponPreview(model, mdl, bodygroups, hideArms) end
				model.yawV = 220 -- a quick spin in when it changes
				model.zoom = 1
			end
		else
			if IsValid(model.Entity) then model.Entity:Remove() end
			model.Entity = nil
		end
		surface.PlaySound("shitty/tap-resonant.wav")
	end

	-- the rows
	for i, class in ipairs(found) do
		local row = vgui.Create("DButton", scroll)
		row:Dock(TOP)
		row:DockMargin(0, 0, U(10), 0)
		row:SetTall(U(46))
		row:SetText("")
		local sc = hg.FracScramble(string.upper(hg.DiscoveryRealName(class)))
		hg.FracScrambleStart(sc, 0.3 + math.min(i, 20) * 0.03, 0.4)
		local learned = hg.DiscoveryJustLearned and hg.DiscoveryJustLearned[class]
		row.hov, row.sel = 0, 0
		row.Think = function(self)
			local hot = self:IsHovered()
			if hot and not self.wasHot then hg.FracScrambleStart(sc, 0, 0.25) end
			self.wasHot = hot
		end
		row.Paint = function(self, w, h)
			self.hov = LerpFT(0.2, self.hov, self:IsHovered() and 1 or 0)
			self.sel = LerpFT(0.2, self.sel, selected == class and 1 or 0)
			if self.sel > 0.01 then
				surface.SetDrawColor(236, 236, 236, 240 * self.sel)
				surface.DrawRect(0, 0, w * (0.4 + 0.6 * self.sel), h)
			end
			local x = U(14) + U(10) * math.max(self.hov, self.sel)
			local v = Lerp(self.sel, Lerp(self.hov, 170, 245), 15)
			draw.SimpleText(hg.FracScrambleText(sc), "FracDisc_Row", x, h / 2, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			if learned and RealTime() - learned < 600 then
				draw.SimpleText("NEW", "FracDisc_Hint", w - U(12), h / 2, Color(v, v, v, 200), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			end
			surface.SetDrawColor(255, 255, 255, 18 * (1 - self.sel))
			surface.DrawRect(0, h - 1, w, 1)
			return true
		end
		row.DoClick = function() Select(class) end
	end

	if found[1] then Select(found[1]) end
	return scr
end
