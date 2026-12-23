-- Fractured appearance editor. The character stands in the middle; boxes on
-- both sides point at the part of the body they change. Name under the model,
-- presets in the top right, Apply bottom right.
--
-- Built into an hg.FracScreen by hg.OpenAppearanceMenu (cl_frac_screens.lua).

hg.Appearance = hg.Appearance or {}
local AP = hg.Appearance

local function U(n) return math.floor(n * ScrH() / 1080) end

local function Fonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight, italic)
		surface.CreateFont(name, { font = face, size = math.max(12, U(size)), weight = weight or 400, italic = italic, antialias = true, extended = true })
	end
	mk("FracAp_Label", 15, 400)
	mk("FracAp_Value", 24, 400)
	mk("FracAp_Name", 66, 500, true)
	mk("FracAp_Small", 18, 400)
	mk("FracAp_Btn", 22, 400)
	mk("FracAp_Head", 30, 500)
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracAppearance_Fonts", Fonts)

local function Ease(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end

-- visual helpers (polish pass): a faint top-down sheen on dark panels, and a
-- smooth elliptical light pool instead of stacked rectangles
local gradDown = Material("gui/gradient_down")
local function Sheen(w, h, a)
	surface.SetMaterial(gradDown)
	surface.SetDrawColor(255, 255, 255, a or 7)
	surface.DrawTexturedRect(0, 0, w, h * 0.6)
	draw.NoTexture()
end
local ellipseCache = {}
local function Ellipse(cx, cy, rx, ry)
	local key = math.floor(cx) .. ":" .. math.floor(cy) .. ":" .. math.floor(rx) .. ":" .. math.floor(ry)
	local poly = ellipseCache[key]
	if not poly then
		poly = {}
		for i = 0, 39 do
			local a = i / 40 * math.pi * 2
			poly[#poly + 1] = { x = cx + math.cos(a) * rx, y = cy + math.sin(a) * ry }
		end
		if table.Count(ellipseCache) > 64 then ellipseCache = {} end
		ellipseCache[key] = poly
	end
	surface.DrawPoly(poly)
end

local function Notify(text)
	if notification then notification.AddLegacy(text, NOTIFY_GENERIC, 3) end
end

local function ModelData(tbl)
	return AP.PlayerModels[1][tbl.AModel] or AP.PlayerModels[2][tbl.AModel]
end

local function SexIndex(tbl)
	local m = ModelData(tbl)
	return (m and m.sex) and 2 or 1
end

local function CanUse(key, data)
	if not data or not data.bPointShop then return true end
	if AP.GetAccessToAll and AP.GetAccessToAll(lply) then return true end
	return lply.PS_HasItem and lply:PS_HasItem(key)
end

local function AccName(key)
	if not key or key == "none" or key == "" then return "None" end
	local a = hg.Accessories and hg.Accessories[key]
	return string.NiceName((a and a.name) or key)
end

-- dress the preview model the same way the old editor did
local function ApplyLook(ent, tbl, viewer)
	local tMdl = ModelData(tbl)
	if not tMdl then return end
	if ent:GetModel() ~= tMdl.mdl then
		viewer:SetModel(tMdl.mdl)
		tbl.AFacemap = "Default"
		return
	end
	local c = tbl.AColor or Color(255, 255, 255)
	-- this runs every frame: only redo the materials/bodygroups when something
	-- in the look actually changed (re-dressing every frame was a big part of
	-- the menu lag, worst while hovering through a picker)
	local parts = { tMdl.mdl, c.r, c.g, c.b, tostring(tbl.AFacemap) }
	for k, v in pairs(tbl.AClothes or {}) do parts[#parts + 1] = tostring(k) .. "=" .. tostring(v) end
	for k, v in pairs(tbl.ABodygroups or {}) do parts[#parts + 1] = tostring(k) .. "=" .. tostring(v) end
	local key = table.concat(parts, "|")
	if ent.fracLookKey == key then return end
	ent.fracLookKey = key
	ent:SetNWVector("PlayerColor", Vector(c.r / 255, c.g / 255, c.b / 255))
	ent:SetSubMaterial()
	local sex = tMdl.sex and 2 or 1
	local mats = ent:GetMaterials()
	for k, v in SortedPairs(tMdl.submatSlots or {}) do
		local slot = 1
		for i = 1, #mats do
			if mats[i] == v then slot = i - 1 break end
		end
		ent:SetSubMaterial(slot, AP.Clothes[sex][tbl.AClothes[k]] or AP.Clothes[sex]["normal"])
		ent:SetNWString("Colthes" .. k, tbl.AClothes[k])
	end
	for i = 1, #mats do
		if AP.FacemapsSlots[mats[i]] and AP.FacemapsSlots[mats[i]][tbl.AFacemap] then
			ent:SetSubMaterial(i - 1, AP.FacemapsSlots[mats[i]][tbl.AFacemap])
		end
	end
	tbl.ABodygroups = tbl.ABodygroups or {}
	for k, v in SortedPairs(ent:GetBodyGroups()) do
		if AP.Bodygroups[v.name] then ent:SetBodygroup(k - 1, 0) end -- reset first, so "None" never keeps the last preview
		local want = tbl.ABodygroups[v.name]
		if not want then continue end
		local group = AP.Bodygroups[v.name] and AP.Bodygroups[v.name][sex] and AP.Bodygroups[v.name][sex][want]
		if not group then continue end
		for i = 0, #v.submodels do
			if group[1] == v.submodels[i] then ent:SetBodygroup(k - 1, i) end
		end
	end
end

-- where the camera goes when a part is being edited
local FOCUS = {
	All = { z = 37, dist = 155 },
	Head = { z = 66, dist = 52 },
	Face = { z = 64, dist = 40 },
	Torso = { z = 48, dist = 80 },
	Hands = { z = 38, dist = 80 },
	Legs = { z = 22, dist = 85 },
	Boots = { z = 6, dist = 55 },
}

---------------------------------------------------------------------------
function hg.BuildFracAppearance(scr)
	if IsValid(scr.Content) then scr.Content:Remove() end
	local W, H = scr:GetSize()
	local tbl = AP.LoadAppearanceFile(AP.SelectedAppearance:GetString()) or AP.GetRandomAppearance()
	tbl.AAttachments = tbl.AAttachments or {}
	tbl.AClothes = tbl.AClothes or {}
	tbl.ABodygroups = tbl.ABodygroups or {}
	local state = { focus = "All", yaw = 0, yawV = 0 }
	local openT = RealTime()

	-------------------------------------------------------------------
	-- the slots
	-------------------------------------------------------------------
	local function AccSlot(id, label, idx, places, bone, focus, off)
		return {
			id = id, label = label, side = 1, bone = bone, off = off, focus = focus, kind = "acc",
			get = function() return tbl.AAttachments[idx] end,
			set = function(v)
				-- no gaps: accessories are walked with ipairs, so a hole hides later slots
				for i = 1, idx - 1 do
					if tbl.AAttachments[i] == nil then tbl.AAttachments[i] = "none" end
				end
				tbl.AAttachments[idx] = v
			end,
			show = function() return AccName(tbl.AAttachments[idx]) end,
			options = function()
				local out = {}
				for k, v in SortedPairs(hg.Accessories or {}) do
					if places[v.placement] and CanUse(k, v) then out[#out + 1] = k end
				end
				return out
			end,
		}
	end
	local function ClothSlot(id, label, key, bone, focus)
		return {
			id = id, label = label, side = 2, bone = bone, focus = focus, kind = "list",
			get = function() return tbl.AClothes[key] end,
			set = function(v) tbl.AClothes[key] = v end,
			show = function() return string.NiceName(tbl.AClothes[key] or "normal") end,
			options = function()
				local out = {}
				for k in SortedPairs(AP.Clothes[SexIndex(tbl)] or {}) do out[#out + 1] = k end
				return out
			end,
			desc = function(k) return AP.ClothesDesc and AP.ClothesDesc[k] and AP.ClothesDesc[k].desc end,
		}
	end

	local slots = {
		AccSlot("hat", "HEADWEAR", 1, { head = true, ears = true }, "ValveBiped.Bip01_Head1", "Head", Vector(0, 0, 4.5)),
		AccSlot("face", "FACE ACCESSORY 1", 2, { face = true }, "ValveBiped.Bip01_Head1", "Face", Vector(4.5, 0, -1)),
		-- second face slot lives at index 4 so saved looks keep slots 1-3 as they were
		AccSlot("face2", "FACE ACCESSORY 2", 4, { face = true }, "ValveBiped.Bip01_Head1", "Face", Vector(4.5, 0, -3)),
		{
			id = "facemap", label = "FACE", side = 1, noLine = true, bone = "ValveBiped.Bip01_Head1", off = Vector(4, 0, -2), focus = "Face", kind = "list",
			get = function() return tbl.AFacemap end,
			set = function(v) tbl.AFacemap = v end,
			show = function() return string.NiceName(tbl.AFacemap or "Default") end,
			options = function()
				local m = ModelData(tbl)
				local out = {}
				local list = m and AP.FacemapsModels and AP.FacemapsSlots[AP.FacemapsModels[m.mdl]]
				for k in SortedPairs(list or {}) do out[#out + 1] = k end
				return out
			end,
		},
		AccSlot("body", "BODY ACCESSORY", 3, { torso = true, spine = true }, "ValveBiped.Bip01_Spine2", "Torso"),
		{
			id = "gloves", label = "GLOVES", side = 1, bone = "ValveBiped.Bip01_R_Hand", focus = "Hands", kind = "list",
			get = function() return tbl.ABodygroups.HANDS end,
			set = function(v) tbl.ABodygroups.HANDS = v end,
			show = function() return string.NiceName(tbl.ABodygroups.HANDS or "None") end,
			options = function()
				local out = {}
				local list = AP.Bodygroups.HANDS and AP.Bodygroups.HANDS[SexIndex(tbl)] or {}
				for k, v in SortedPairs(list) do
					if v[2] and not (lply.PS_HasItem and lply:PS_HasItem(v.ID)) and not AP.GetAccessToAll(lply) then continue end
					out[#out + 1] = k
				end
				return out
			end,
		},
		{
			id = "model", label = "MODEL", side = 2, noLine = true, bone = "ValveBiped.Bip01_Neck1", focus = "All", kind = "list",
			get = function() return tbl.AModel end,
			set = function(v) tbl.AModel = v end,
			show = function() return tbl.AModel or "" end,
			options = function()
				local out = {}
				for k in SortedPairs(AP.PlayerModels[1]) do out[#out + 1] = k end
				for k in SortedPairs(AP.PlayerModels[2]) do out[#out + 1] = k end
				return out
			end,
		},
		ClothSlot("jacket", "JACKET", "main", "ValveBiped.Bip01_Spine1", "Torso"),
		{
			id = "colour", label = "COLOUR", side = 2, noLine = true, bone = "ValveBiped.Bip01_L_UpperArm", focus = "Torso", kind = "colour",
			show = function() local c = tbl.AColor or color_white return c.r .. "  " .. c.g .. "  " .. c.b end,
		},
		ClothSlot("pants", "PANTS", "pants", "ValveBiped.Bip01_L_Calf", "Legs"),
		ClothSlot("boots", "BOOTS", "boots", "ValveBiped.Bip01_L_Foot", "Boots"),
	}

	-------------------------------------------------------------------
	-- the character
	-------------------------------------------------------------------
	local vw, vh = math.floor(H * 0.62), H - U(250)
	local viewer = vgui.Create("DModelPanel", scr)
	viewer:SetSize(vw, vh)
	viewer:SetPos(W / 2 - vw / 2, U(40))
	local tMdl = ModelData(tbl)
	viewer:SetModel(tMdl and util.IsValidModel(tostring(tMdl.mdl)) and tMdl.mdl or "models/player/group01/female_01.mdl")
	viewer:SetFOV(36)
	viewer:SetAmbientLight(Color(40, 40, 40))
	viewer:SetDirectionalLight(BOX_TOP, Color(255, 255, 255))
	viewer:SetDirectionalLight(BOX_FRONT, Color(170, 170, 170))
	viewer:SetDirectionalLight(BOX_RIGHT, Color(90, 90, 90))
	viewer:SetDirectionalLight(BOX_LEFT, Color(60, 60, 60))
	viewer:SetDirectionalLight(BOX_BACK, Color(120, 120, 120))
	viewer:SetDirectionalLight(BOX_BOTTOM, Color(0, 0, 0))
	viewer.noColor = function() end

	local cam = { z = FOCUS.All.z, dist = FOCUS.All.dist }
	function viewer:Think()
		local f = FOCUS[state.focus] or FOCUS.All
		cam.z = LerpFT(0.08, cam.z, f.z)
		state.zoom = LerpFT(0.15, state.zoom or 1, state.zoomT or 1)
		cam.dist = LerpFT(0.08, cam.dist, f.dist * state.zoom)
		local look = Vector(0, 0, cam.z)
		local pos = look + Vector(cam.dist, 0, cam.dist * 0.08)
		self:SetCamPos(pos)
		self:SetLookAng((look - pos):Angle())
		state.camPos, state.camAng = pos, (look - pos):Angle()
	end
	function viewer:LayoutEntity(ent)
		if self.dragging then
			local mx = gui.MousePos()
			local dx = mx - self.lastX
			self.lastX = mx
			state.yaw = state.yaw + dx * 0.5
			state.yawV = dx * 0.5 / math.max(FrameTime(), 0.001)
		else
			state.yawV = Lerp(FrameTime() * 4, state.yawV, 0)
			state.yaw = state.yaw + state.yawV * FrameTime()
			-- a slow drift back to facing the camera when left alone
			if math.abs(state.yawV) < 5 then state.yaw = Lerp(FrameTime() * 0.6, state.yaw, math.Round(state.yaw / 360) * 360) end
		end
		ent:SetAngles(Angle(0, state.yaw, 0))
		local poseName = state.pose or "idle_suitcase"
		local seq = ent:LookupSequence(poseName)
		if not seq or seq < 0 then seq = ent:LookupSequence("idle_suitcase") end
		if ent.fracPoseSeq ~= seq then
			ent.fracPoseSeq = seq
			ent:ResetSequence(seq)
			ent:SetCycle(0)
			ent.fracLastAnim = RealTime()
		end
		-- taunts and moving poses play and loop; still poses just hold
		local now = RealTime()
		local dt = math.min(now - (ent.fracLastAnim or now), 0.1)
		ent.fracLastAnim = now
		ent:FrameAdvance(dt)
		if ent:GetCycle() >= 0.99 then ent:SetCycle(0) end
		ApplyLook(ent, tbl, self)
		ent.GetPlayerColor = viewer.noColor

		-- head and eyes follow the camera; past the shoulder the head eases back
		-- to straight instead of snapping round
		if state.camPos then
			local headPos = Vector(0, 0, 64)
			local att = ent:LookupAttachment("eyes")
			local a = att and att > 0 and ent:GetAttachment(att)
			if a and a.Pos then headPos = a.Pos end
			local dir = (state.camPos - headPos):Angle()
			local yaw = math.NormalizeAngle(dir.y - state.yaw)
			local pitch = math.NormalizeAngle(dir.p)
			local tYaw, tPitch = math.Clamp(yaw, -60, 60), math.Clamp(pitch, -40, 40)
			if math.abs(yaw) > 110 then tYaw, tPitch = 0, 0 end
			state.headYaw = LerpFT(0.12, state.headYaw or 0, tYaw)
			state.headPitch = LerpFT(0.12, state.headPitch or 0, tPitch)
			ent:SetPoseParameter("head_yaw", state.headYaw)
			ent:SetPoseParameter("head_pitch", state.headPitch)
			-- the eyes do the rest, but only while the face is towards us
			if math.abs(yaw) < 100 then
				ent:SetEyeTarget(state.camPos)
			else
				ent:SetEyeTarget(headPos + ent:GetForward() * 100)
			end
		end
	end
	-- scroll to zoom (on top of whatever the picked slot focuses on)
	function viewer:OnMouseWheeled(delta)
		state.zoomT = math.Clamp((state.zoomT or 1) - delta * 0.1, 0.35, 1.5)
		return true
	end
	function viewer:OnMousePressed(code)
		if code ~= MOUSE_LEFT then return end
		self.dragging = true
		self.lastX = gui.MousePos()
		self:MouseCapture(true)
	end
	function viewer:OnMouseReleased()
		self.dragging = false
		self:MouseCapture(false)
	end

	-- project a world point into the viewer (same maths as the 3D camera)
	local function Project(pos, w, h)
		if not state.camPos then return end
		local d = pos - state.camPos
		local f, r, u = state.camAng:Forward(), state.camAng:Right(), state.camAng:Up()
		local z = d:Dot(f)
		if z <= 1 then return end
		-- cam.Start3D (what DModelPanel uses) takes the fov as the real
		-- horizontal fov of the panel: no 4:3 widescreen correction
		local tanH = math.tan(math.rad(viewer:GetFOV()) / 2)
		local k = (w / 2) / tanH
		return w / 2 + d:Dot(r) / z * k, h / 2 - d:Dot(u) / z * k
	end

	function viewer:PostDrawModel(ent)
		ent.PredictedAccessories = tbl.AAttachments
		for _, attach in ipairs(tbl.AAttachments) do
			if hg.Accessories and hg.Accessories[attach] and DrawAccesories then
				DrawAccesories(ent, ent, attach, hg.Accessories[attach], false, true)
			end
		end
		ent:SetupBones()
		local w, h = self:GetSize()
		for _, s in ipairs(slots) do
			local b = ent:LookupBone(s.bone)
			local m = b and ent:GetBoneMatrix(b)
			if m then
				local p = m:GetTranslation()
				if s.off then p = p + ent:GetForward() * s.off.x + ent:GetUp() * s.off.z end
				local x, y = Project(p, w, h)
				if x then
					s.px = s.px and Lerp(0.5, s.px, x) or x
					s.py = s.py and Lerp(0.5, s.py, y) or y
				end
			end
		end
	end

	-- a soft pool of light on the floor under the feet (layered ellipses fade
	-- out smoothly; the old stacked rectangles showed visible bands)
	local basePaint = viewer.Paint
	function viewer:Paint(w, h)
		draw.NoTexture()
		local cx, cy = w / 2, h * 0.93
		for i = 16, 1, -1 do
			local f = i / 16
			surface.SetDrawColor(255, 255, 255, 2 + 3 * (1 - f))
			Ellipse(cx, cy, w * 0.36 * f, h * 0.03 * f)
		end
		basePaint(self, w, h)
	end

	-------------------------------------------------------------------
	-- callout boxes
	-------------------------------------------------------------------
	local boxW, boxH = U(270), U(64)
	local colGap = U(70)
	local leftX = W / 2 - vw / 2 - colGap - boxW
	local rightX = W / 2 + vw / 2 + colGap
	local picker -- open picker panel
	local OpenPicker

	local sideCount = { 0, 0 }
	for _, s in ipairs(slots) do sideCount[s.side] = sideCount[s.side] + 1 end
	local sideIdx = { 0, 0 }
	local top, bottom = H * 0.27, H * 0.76

	for i, s in ipairs(slots) do
		sideIdx[s.side] = sideIdx[s.side] + 1
		local n = sideCount[s.side]
		local y = top + (bottom - top) * (sideIdx[s.side] - 1) / math.max(n - 1, 1) - boxH / 2
		local box = vgui.Create("DButton", scr)
		box:SetSize(boxW, boxH)
		box:SetPos(s.side == 1 and leftX or rightX, y)
		box:SetText("")
		s.box = box
		s.num = string.format("%02d", sideIdx[s.side])
		box.hov, box.act = 0, 0
		local lsc = hg.FracScramble(s.label)
		hg.FracScrambleStart(lsc, 0.2 + i * 0.05, 0.4)
		box.Think = function(self)
			local hot = self:IsHovered()
			if hot and not self.wasHot then hg.FracScrambleStart(lsc, 0, 0.25) surface.PlaySound("shitty/tap-resonant.wav") end
			self.wasHot = hot
			-- the side with an open picker steps out of the way
			local hide = IsValid(picker) and picker.side == s.side
			self.hide = LerpFT(0.2, self.hide or 0, hide and 1 or 0)
			self:SetAlpha(255 * (1 - self.hide) * Ease((RealTime() - openT - 0.1 - i * 0.04) / 0.4))
			self:SetMouseInputEnabled(self.hide < 0.5)
		end
		box.Paint = function(self, w, h)
			self.hov = LerpFT(0.2, self.hov, self:IsHovered() and 1 or 0)
			local open = IsValid(picker) and picker.slot == s
			surface.SetDrawColor(0, 0, 0, 140 + 40 * self.hov)
			surface.DrawRect(0, 0, w, h)
			Sheen(w, h, 6)
			if self.hov > 0.01 then
				surface.SetDrawColor(236, 236, 236, 230 * self.hov)
				surface.DrawRect(s.side == 1 and w - w * self.hov or 0, 0, w * self.hov, h)
			end
			surface.SetDrawColor(255, 255, 255, 18 + 22 * self.hov)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
			-- accent on the side facing the character: a short mark at rest,
			-- full height when hovered or open
			local bh = Lerp(math.max(self.hov, open and 1 or 0), h * 0.42, h)
			surface.SetDrawColor(235, 235, 235, 220)
			surface.DrawRect(s.side == 1 and w - 2 or 0, (h - bh) / 2, 2, bh)
			local v = Lerp(self.hov, 235, 15)
			local lv = Lerp(self.hov, 125, 70)
			local tx = s.side == 1 and w - U(16) or U(16)
			local al = s.side == 1 and TEXT_ALIGN_RIGHT or TEXT_ALIGN_LEFT
			draw.SimpleText(hg.FracScrambleText(lsc), "FracAp_Label", tx, U(10), Color(lv, lv, lv), al, TEXT_ALIGN_TOP)
			-- slot number in the far corner, barely there
			local nv = Lerp(self.hov, 70, 120)
			draw.SimpleText(s.kind == "colour" and "" or (s.num or ""), "FracAp_Label", s.side == 1 and U(10) or w - U(10), U(10), Color(nv, nv, nv, 140),
				s.side == 1 and TEXT_ALIGN_LEFT or TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
			local val = s.show()
			surface.SetFont("FracAp_Value")
			while #val > 3 and surface.GetTextSize(val) > w - U(32) do val = string.sub(val, 1, -5) .. "..." end
			draw.SimpleText(val, "FracAp_Value", tx, h - U(10), Color(v, v, v), al, TEXT_ALIGN_BOTTOM)
			if s.kind == "colour" then
				local c = tbl.AColor or color_white
				surface.SetDrawColor(c.r, c.g, c.b, 255)
				local sz = U(16)
				surface.DrawRect(s.side == 1 and U(14) or w - U(14) - sz, h / 2 - sz / 2, sz, sz)
			end
		end
		box.DoClick = function()
			if IsValid(picker) and picker.slot == s then picker:Close() return end
			OpenPicker(s)
		end
	end

	-- lines from each box to its point on the body, drawn over everything
	local lines = vgui.Create("Panel", scr)
	lines:SetSize(W, H)
	lines:SetMouseInputEnabled(false)
	lines.Paint = function(self, w, h)
		local vx, vy = viewer:GetPos()
		for i, s in ipairs(slots) do
			if s.noLine or not s.px or not IsValid(s.box) then continue end
			local a = s.box:GetAlpha()
			if a < 2 then continue end
			local bx, by = s.box:GetPos()
			local hot = s.box.hov or 0
			local x1 = s.side == 1 and bx + boxW or bx
			local y1 = by + boxH / 2
			local x3, y3 = vx + s.px, vy + s.py
			-- out from the box, then an angled run to the point
			local x2 = x1 + (s.side == 1 and 1 or -1) * colGap * 0.45
			local k = Ease((RealTime() - openT - 0.3 - i * 0.05) / 0.5)
			local la = a * (0.3 + 0.6 * hot)
			-- a small dot where the line leaves the box
			surface.SetDrawColor(255, 255, 255, a * (0.45 + 0.45 * hot))
			surface.DrawRect(x1 - 1, y1 - 1, 3, 3)
			surface.SetDrawColor(255, 255, 255, la)
			local ex2 = Lerp(math.min(k * 2, 1), x1, x2)
			surface.DrawLine(x1, y1, ex2, y1)
			if k > 0.5 then
				local kk = (k - 0.5) * 2
				surface.DrawLine(x2, y1, Lerp(kk, x2, x3), Lerp(kk, y1, y3))
			end
			if k >= 1 then
				surface.SetDrawColor(255, 255, 255, a * (0.6 + 0.4 * hot))
				surface.DrawRect(x3 - 2, y3 - 2, 4, 4)
				-- the ring breathes slowly while its box is hovered
				local breathe = hot * (0.5 + 0.5 * math.sin(RealTime() * 4 + i))
				surface.SetDrawColor(255, 255, 255, a * (0.18 + 0.3 * hot) * (1 - 0.4 * breathe))
				local r = U(6) + hot * U(2) + breathe * U(3)
				surface.DrawOutlinedRect(x3 - r, y3 - r, r * 2, r * 2, 1)
			end
		end
	end

	-------------------------------------------------------------------
	-- pickers (open over the column the box was in)
	-------------------------------------------------------------------
	OpenPicker = function(s)
		if IsValid(picker) then picker:Close(true) end
		local px = s.side == 1 and U(90) or (rightX)
		local pw = s.side == 1 and (leftX + boxW - U(90)) or (W - U(90) - rightX)
		local py, ph = U(230), H - U(230) - U(170)

		local p = vgui.Create("EditablePanel", scr)
		picker = p
		p.slot, p.side = s, s.side
		p:SetPos(px, py)
		p:SetSize(pw, ph)
		p:SetAlpha(0)
		p:AlphaTo(255, 0.15, 0)
		state.focus = s.focus or "All"
		local orig = s.get and s.get()
		local committed = false

		function p:Close(silent)
			if self.closing then return end
			self.closing = true
			if s.set and not committed then s.set(orig) end
			if picker == self then picker = nil state.focus = "All" end
			self:AlphaTo(0, 0.1, 0, function() if IsValid(self) then self:Remove() end end)
		end

		local hsc = hg.FracScramble(s.label)
		hg.FracScrambleStart(hsc, 0, 0.35)
		p.Paint = function(self, w, h)
			surface.SetDrawColor(0, 0, 0, 185)
			surface.DrawRect(0, 0, w, h)
			Sheen(w, h, 6)
			surface.SetDrawColor(255, 255, 255, 24)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
			if self.count then
				draw.SimpleText(self.count .. (self.count == 1 and " OPTION" or " OPTIONS"), "FracAp_Label",
					w - U(64), U(16) + U(15), Color(110, 110, 110), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			end
			local tk = U(18)
			surface.SetDrawColor(235, 235, 235, 200)
			surface.DrawRect(0, 0, tk, 2) surface.DrawRect(0, 0, 2, tk)
			surface.DrawRect(w - tk, h - 2, tk, 2) surface.DrawRect(w - 2, h - tk, 2, tk)
			draw.SimpleText(hg.FracScrambleText(hsc), "FracAp_Head", U(20), U(16), Color(240, 240, 240), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			surface.SetDrawColor(255, 255, 255, 40)
			surface.DrawRect(U(20), U(60), w - U(40), 1)
		end

		local x = vgui.Create("DButton", p)
		x:SetSize(U(40), U(40))
		x:SetPos(pw - U(52), U(12))
		x:SetText("")
		x.Paint = function(self, w, h)
			local v = self:IsHovered() and 255 or 140
			draw.SimpleText("×", "FracAp_Head", w / 2, h / 2, Color(v, v, v), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			return true
		end
		x.DoClick = function() surface.PlaySound("shitty/tap_release.wav") p:Close() end

		local function Commit(v)
			committed = true
			s.set(v)
			surface.PlaySound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav")
			p:Close()
		end

		local scroll = vgui.Create("DScrollPanel", p)
		scroll:SetPos(U(20), U(76))
		scroll:SetSize(pw - U(40), ph - U(96))
		local bar = scroll:GetVBar()
		bar:SetWide(U(4))
		bar:SetHideButtons(true)
		bar.Paint = function(_, w, h) surface.SetDrawColor(255, 255, 255, 12) surface.DrawRect(0, 0, w, h) end
		bar.btnGrip.Paint = function(_, w, h) surface.SetDrawColor(220, 220, 220, 120) surface.DrawRect(0, 0, w, h) end
		-- leaving the list puts the old choice back on the model
		scroll.Think = function(self)
			if s.set and not committed and not self:IsChildHovered() and not self:IsHovered() then
				if s.get() ~= orig then s.set(orig) end
			end
		end

		if s.kind == "colour" then
			local mixer = vgui.Create("DColorMixer", scroll)
			mixer:Dock(TOP)
			mixer:SetTall(ph - U(180))
			mixer:SetPalette(false)
			mixer:SetAlphaBar(false)
			mixer:SetWangs(true)
			mixer:SetColor(tbl.AColor or color_white)
			function mixer:ValueChanged(c) tbl.AColor = Color(c.r, c.g, c.b) end
			local done = vgui.Create("DButton", scroll)
			done:Dock(TOP)
			done:DockMargin(0, U(14), 0, 0)
			done:SetTall(U(48))
			done:SetText("")
			done.Paint = function(self, w, h)
				local hot = self:IsHovered()
				surface.SetDrawColor(hot and 240 or 0, hot and 240 or 0, hot and 240 or 0, hot and 240 or 150)
				surface.DrawRect(0, 0, w, h)
				surface.SetDrawColor(255, 255, 255, 60)
				surface.DrawOutlinedRect(0, 0, w, h, 1)
				draw.SimpleText("DONE", "FracAp_Btn", w / 2, h / 2, hot and Color(15, 15, 15) or Color(235, 235, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				return true
			end
			done.DoClick = function() committed = true surface.PlaySound("shitty/tap_release.wav") p:Close() end
			return
		end

		local opts = s.options()
		p.count = #opts + (s.kind == "acc" and 1 or 0) -- acc grids get a "none" tile
		if s.kind == "acc" then
			-- grid of turning model icons; hovering tries it on
			local grid = vgui.Create("DIconLayout", scroll)
			grid:Dock(TOP)
			grid:SetSpaceX(U(8))
			grid:SetSpaceY(U(8))
			local per = math.max(2, math.floor((pw - U(48)) / U(112)))
			local size = math.floor((pw - U(48) - U(8) * (per - 1)) / per)
			table.insert(opts, 1, "none")
			-- the 3D previews are built a couple per frame instead of all at once:
			-- loading every model in one frame is what froze the game
			-- Only tiles that are actually on screen get a preview, built one per
			-- frame (each new model is a disk load), and previews scrolled out of
			-- view stop rendering: a full 3D render per accessory every frame was
			-- what made these pickers lag.
			local pending = {}
			local function OnScreen(cell)
				local _, cy = cell:LocalToScreen(0, 0)
				local _, sy = scroll:LocalToScreen(0, 0)
				return cy + cell:GetTall() >= sy and cy <= sy + scroll:GetTall()
			end
			grid.Think = function()
				for i = 1, #pending do
					local job = pending[i]
					if not IsValid(job.cell) then
						table.remove(pending, i)
						break
					end
					if OnScreen(job.cell) then
						table.remove(pending, i)
						job.build()
						break
					end
				end
			end
			for _, key in ipairs(opts) do
				local data = hg.Accessories[key]
				local cell = grid:Add("DButton")
				cell:SetSize(size, size)
				cell:SetText("")
				cell:SetTooltip(AccName(key))
				cell.hov = 0
				local sel = function() return s.get() == key or (orig == key) end
				if data and data.model then
					pending[#pending + 1] = { cell = cell, build = function()
					local mp = vgui.Create("DModelPanel", cell)
					mp:SetAlpha(0)
					mp:AlphaTo(255, 0.2, 0)
					mp:Dock(FILL)
					mp:DockMargin(3, 3, 3, U(20))
					mp:SetModel(data.model)
					mp:SetFOV(15)
					mp:SetLookAt(data.vpos or Vector(0, 0, 0))
					mp:SetMouseInputEnabled(false)
					timer.Simple(0, function()
						if not IsValid(mp) or not IsValid(mp.Entity) then return end
						mp.Entity:SetSkin((isfunction(data.skin) and data.skin()) or (data.skin or 0))
						mp.Entity:SetBodyGroups(data.bodygroups or "0000000")
						if data.SubMat then mp.Entity:SetSubMaterial(0, data.SubMat) end
					end)
					function mp:LayoutEntity(ent) ent:SetAngles(Angle(0, RealTime() * 30 % 360, 0)) end
					function mp:PreDrawModel()
						if data.bSetColor then
							local c = data.vecColorOveride or Vector((tbl.AColor or color_white).r / 255, (tbl.AColor or color_white).g / 255, (tbl.AColor or color_white).b / 255)
							render.SetColorModulation(c[1], c[2], c[3])
						end
					end
					function mp:PostDrawModel() render.SetColorModulation(1, 1, 1) end
					local basePaint = mp.Paint
					function mp:Paint(w, h)
						if not OnScreen(cell) then return end
						return basePaint(self, w, h)
					end
					end }
				end
				cell.Paint = function(self, w, h)
					self.hov = LerpFT(0.2, self.hov, self:IsHovered() and 1 or 0)
					local isOrig = orig == key or (key == "none" and (orig == nil or orig == ""))
					surface.SetDrawColor(255, 255, 255, 10 + 25 * self.hov)
					surface.DrawRect(0, 0, w, h)
					surface.SetDrawColor(255, 255, 255, isOrig and 220 or (40 + 120 * self.hov))
					surface.DrawOutlinedRect(0, 0, w, h, isOrig and 2 or 1)
					local name = AccName(key)
					surface.SetFont("FracAp_Label")
					while #name > 3 and surface.GetTextSize(name) > w - 8 do name = string.sub(name, 1, -5) .. "..." end
					draw.SimpleText(name, "FracAp_Label", w / 2, key == "none" and h / 2 or h - U(4), Color(200, 200, 200), TEXT_ALIGN_CENTER, key == "none" and TEXT_ALIGN_CENTER or TEXT_ALIGN_BOTTOM)
					return true
				end
				cell.OnCursorEntered = function() if not committed then s.set(key) end end
				cell.DoClick = function() Commit(key) end
			end
		else
			for i, key in ipairs(opts) do
				local row = vgui.Create("DButton", scroll)
				row:Dock(TOP)
				row:DockMargin(0, 0, U(8), 0)
				row:SetTall(U(44))
				row:SetText("")
				local d = s.desc and s.desc(key)
				if d then row:SetTooltip(d) end
				local sc = hg.FracScramble(string.NiceName(key))
				hg.FracScrambleStart(sc, 0.05 + math.min(i, 15) * 0.02, 0.3)
				row.hov = 0
				row.Paint = function(self, w, h)
					self.hov = LerpFT(0.2, self.hov, self:IsHovered() and 1 or 0)
					local isOrig = orig == key
					if self.hov > 0.01 then
						surface.SetDrawColor(236, 236, 236, 235 * self.hov)
						surface.DrawRect(0, 0, w * (0.3 + 0.7 * self.hov), h)
					end
					local v = Lerp(self.hov, isOrig and 245 or 175, 15)
					draw.SimpleText(hg.FracScrambleText(sc), "FracAp_Value", U(14) + U(8) * self.hov, h / 2, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					if isOrig then
						draw.SimpleText("CURRENT", "FracAp_Label", w - U(12), h / 2, Color(v, v, v, 160), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
					end
					surface.SetDrawColor(255, 255, 255, 14)
					surface.DrawRect(0, h - 1, w, 1)
					return true
				end
				row.OnCursorEntered = function() if not committed then s.set(key) end end
				row.DoClick = function() Commit(key) end
			end
		end
	end

	-------------------------------------------------------------------
	-- the name, under the character
	-------------------------------------------------------------------
	local nameW = U(640)
	local nameY = H - U(205)
	local entry = vgui.Create("DTextEntry", scr)
	entry:SetSize(nameW, U(90))
	entry:SetPos(W / 2 - nameW / 2, nameY)
	entry:SetFont("FracAp_Name")
	entry:SetText(tbl.AName or "")
	entry:SetDrawLanguageID(false)
	entry:SetUpdateOnType(true)
	entry.focusK = 0
	local nameSc = hg.FracScramble(tbl.AName or "")
	hg.FracScrambleStart(nameSc, 0.3, 0.7)
	function entry:AllowInput(ch)
		return utf8.len(self:GetValue() or "") >= 32
	end
	function entry:OnValueChange(v)
		tbl.AName = v
		nameSc = { text = v }
		self.typedAt = RealTime()
	end
	entry.Paint = function(self, w, h)
		local focused = self:HasFocus()
		self.focusK = LerpFT(0.15, self.focusK, (focused or self:IsHovered()) and 1 or 0)
		local txt = hg.FracScrambleText(nameSc)
		local shown = (txt == nil or txt == "") and "Nameless" or txt
		local blank = (self:GetValue() or "") == ""
		-- soft glow behind the name
		for i = 1, 3 do
			draw.SimpleText(shown, "FracAp_Name", w / 2, h / 2 - U(6), Color(255, 255, 255, (blank and 0 or 10) * self.focusK), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		local v = blank and 90 or 240
		draw.SimpleText(shown, "FracAp_Name", w / 2 + 2, h / 2 - U(6) + 2, Color(0, 0, 0, 160), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(shown, "FracAp_Name", w / 2, h / 2 - U(6), Color(v, v, v), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		surface.SetFont("FracAp_Name")
		local tw = blank and 0 or surface.GetTextSize(shown)
		-- caret after the last letter
		if focused and math.floor(RealTime() * 2) % 2 == 0 then
			surface.SetDrawColor(240, 240, 240, 220)
			surface.DrawRect(w / 2 + tw / 2 + U(4), h / 2 - U(30), 2, U(48))
		end
		-- the line under it opens out from the middle
		local lw = Lerp(self.focusK, math.max(tw, U(160)) * 0.6, w)
		surface.SetDrawColor(255, 255, 255, 50 + 150 * self.focusK)
		surface.DrawRect(w / 2 - lw / 2, h - U(10), lw, 1)
		return true
	end

	local nameLabel = vgui.Create("Panel", scr)
	nameLabel:SetSize(nameW, U(24))
	nameLabel:SetPos(W / 2 - nameW / 2, nameY - U(14))
	nameLabel:SetMouseInputEnabled(false)
	local nlsc = hg.FracScramble("THE NAME THEY WILL KNOW")
	hg.FracScrambleStart(nlsc, 0.4, 0.6)
	nameLabel.Paint = function(self, w, h)
		local f = entry.focusK or 0
		local v = Lerp(f, 110, 180)
		draw.SimpleText(hg.FracScrambleText(nlsc), "FracAp_Label", w / 2, h / 2, Color(v, v, v), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	local hint = vgui.Create("Panel", scr)
	hint:SetSize(vw, U(20))
	hint:SetPos(W / 2 - vw / 2, nameY - U(40))
	hint:SetMouseInputEnabled(false)
	hint.Paint = function(self, w, h)
		draw.SimpleText("DRAG TO TURN   ·   SCROLL TO ZOOM", "FracAp_Label", w / 2, h / 2, Color(85, 85, 85), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	-------------------------------------------------------------------
	-- text buttons (Apply, presets)
	-------------------------------------------------------------------
	local function TextButton(parent, label, x, y, w, h, onClick, solid)
		local b = vgui.Create("DButton", parent)
		b:SetPos(x, y)
		b:SetSize(w, h)
		b:SetText("")
		b.hov = 0
		local sc = hg.FracScramble(label)
		hg.FracScrambleStart(sc, 0.4, 0.4)
		b.SetLabel = function(self, l) sc = hg.FracScramble(l) hg.FracScrambleStart(sc, 0, 0.3) end
		b.Paint = function(self, bw, bh)
			local hot = self:IsHovered()
			if hot and not self.wasHot then hg.FracScrambleStart(sc, 0, 0.25) end
			self.wasHot = hot
			self.hov = LerpFT(0.2, self.hov, hot and 1 or 0)
			local fill = solid and math.max(0.12, self.hov) or self.hov
			surface.SetDrawColor(0, 0, 0, 150)
			surface.DrawRect(0, 0, bw, bh)
			Sheen(bw, bh, 6)
			surface.SetDrawColor(236, 236, 236, 240 * fill)
			surface.DrawRect(0, 0, bw * (solid and 1 or self.hov), bh)
			surface.SetDrawColor(255, 255, 255, 50)
			surface.DrawOutlinedRect(0, 0, bw, bh, 1)
			local v = (solid and fill > 0.5 or self.hov > 0.5) and 15 or 235
			draw.SimpleText(hg.FracScrambleText(sc), "FracAp_Btn", bw / 2, bh / 2, Color(v, v, v), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			return true
		end
		b.DoClick = function(self) surface.PlaySound("shitty/tap_release.wav") onClick(self) end
		return b
	end

	local apply
	apply = TextButton(scr, "APPLY", W - U(90) - U(240), H - U(100), U(240), U(56), function()
		AP.CreateAppearanceFile(AP.SelectedAppearance:GetString(), tbl)
		net.Start("OnlyGet_Appearance")
			net.WriteTable(tbl)
		net.SendToServer()
		surface.PlaySound("pwb2/weapons/iron.wav")
		apply:SetLabel("APPLIED")
		timer.Simple(1.6, function() if IsValid(apply) then apply:SetLabel("APPLY") end end)
	end, true)

	-- presets, top right
	local dropdown
	local function CloseDrop() if IsValid(dropdown) then dropdown:Remove() end dropdown = nil end
	local bw2, bh2 = U(200), U(48)
	local prY = U(84)
	local prSave, prList, prPoses
	local POSES = {
		{ "Idle", "idle_suitcase" }, { "Relaxed", "idle_all_01" },
		{ "Stand", "pose_standing_01" }, { "Stand II", "pose_standing_02" },
		{ "Stand III", "pose_standing_03" }, { "Stand IV", "pose_standing_04" },
		{ "Crouch", "pose_ducking_01" }, { "Crouch II", "pose_ducking_02" },
		{ "Gman", "menu_gman" }, { "Combine", "menu_combine" },
		{ "Walk", "menu_walk" }, { "Salute", "taunt_salute" },
		{ "Cheer", "taunt_cheer" }, { "Laugh", "taunt_laugh" },
		{ "Muscle", "taunt_muscle" }, { "Dance", "taunt_dance" },
		{ "Robot", "taunt_robot" }, { "Persistence", "taunt_persistence" },
		{ "Zombie", "taunt_zombie" }, { "Bow", "gesture_bow" },
	}

	local function OpenDrop(kind)
		local was = IsValid(dropdown) and dropdown.kind
		CloseDrop()
		if was == kind then return end
		local dw = U(420)
		local d = vgui.Create("EditablePanel", scr)
		dropdown = d
		d.kind = kind
		d:SetPos(kind == "poses" and IsValid(prPoses) and math.min(prPoses:GetX(), W - U(90) - dw) or (W - U(90) - dw), prY + bh2 + U(8))
		d:SetWide(dw)
		d:SetAlpha(0)
		d:AlphaTo(255, 0.12, 0)
		d.Paint = function(self, w, h)
			surface.SetDrawColor(5, 5, 5, 245)
			surface.DrawRect(0, 0, w, h)
			Sheen(w, h, 5)
			surface.SetDrawColor(255, 255, 255, 40)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
			surface.SetDrawColor(235, 235, 235, 200)
			surface.DrawRect(0, 0, w, 2)
		end
		d.Think = function(self)
			-- click anywhere else to close
			if input.IsMouseDown(MOUSE_LEFT) and not self:IsChildHovered() and not self:IsHovered()
				and not prSave:IsHovered() and not prList:IsHovered() and not (IsValid(prPoses) and prPoses:IsHovered()) then
				CloseDrop()
			end
		end

		if kind == "save" then
			d:SetTall(U(130))
			local te = vgui.Create("DTextEntry", d)
			te:SetPos(U(16), U(16))
			te:SetSize(dw - U(32), U(46))
			te:SetFont("FracAp_Value")
			te:SetPlaceholderText("preset name")
			te:SetDrawLanguageID(false)
			te.Paint = function(self, w, h)
				surface.SetDrawColor(255, 255, 255, 10)
				surface.DrawRect(0, 0, w, h)
				surface.SetDrawColor(255, 255, 255, self:HasFocus() and 160 or 50)
				surface.DrawRect(0, h - 1, w, 1)
				self:DrawTextEntryText(Color(240, 240, 240), Color(120, 120, 120), Color(240, 240, 240))
				if self:GetValue() == "" then
					draw.SimpleText("preset name", "FracAp_Value", U(4), h / 2, Color(90, 90, 90), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				end
			end
			timer.Simple(0, function() if IsValid(te) then te:RequestFocus() end end)
			local function DoSave()
				local name = string.gsub(te:GetValue() or "", "[^%w%s_-]", "")
				if #name < 2 then surface.PlaySound("buttons/button10.wav") return end
				AP.SavePreset(name, tbl)
				surface.PlaySound("buttons/button14.wav")
				Notify("Preset '" .. name .. "' saved")
				CloseDrop()
			end
			te.OnEnter = DoSave
			TextButton(d, "SAVE", U(16), U(72), dw - U(32), U(44), DoSave, true)
			return
		end

		if kind == "poses" then
			local ent = IsValid(viewer) and viewer.Entity
			local avail = {}
			for _, p in ipairs(POSES) do
				local s = IsValid(ent) and ent:LookupSequence(p[2]) or -1
				if s and s >= 0 then avail[#avail + 1] = p end
			end
			local cols, rowH, gap = 2, U(42), U(6)
			local cw = (dw - U(16) - gap) / cols
			d:SetTall(math.ceil(#avail / cols) * (rowH + gap) + U(16) - gap)
			for i, p in ipairs(avail) do
				local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
				local row = vgui.Create("DButton", d)
				row:SetPos(U(8) + c * (cw + gap), U(8) + r * (rowH + gap))
				row:SetSize(cw, rowH)
				row:SetText("")
				row.hov = 0
				row.Paint = function(self, w, h)
					local on = (state.pose or "idle_suitcase") == p[2]
					self.hov = LerpFT(0.2, self.hov, (self:IsHovered() or on) and 1 or 0)
					surface.SetDrawColor(236, 236, 236, 235 * self.hov)
					surface.DrawRect(0, 0, w * self.hov, h)
					surface.SetDrawColor(255, 255, 255, 25)
					surface.DrawOutlinedRect(0, 0, w, h, 1)
					local v = Lerp(self.hov, 225, 15)
					draw.SimpleText(string.upper(p[1]), "FracAp_Small", U(12), h / 2, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					return true
				end
				row.OnCursorEntered = function() surface.PlaySound("shitty/tap-resonant.wav") end
				row.DoClick = function()
					state.pose = p[2]
					surface.PlaySound("shitty/tap_depress.wav")
				end
			end
			return
		end

		local list = AP.GetPresetList()
		local rowH = U(46)
		d:SetTall(math.max(1, #list) * rowH + U(16))
		if #list == 0 then
			local e = vgui.Create("Panel", d)
			e:Dock(FILL)
			e.Paint = function(self, w, h) draw.SimpleText("NO PRESETS YET", "FracAp_Small", w / 2, h / 2, Color(110, 110, 110), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
			return
		end
		for i, name in ipairs(list) do
			local row = vgui.Create("DButton", d)
			row:SetPos(U(8), U(8) + (i - 1) * rowH)
			row:SetSize(dw - U(16) - U(44), rowH)
			row:SetText("")
			row.hov = 0
			row.Paint = function(self, w, h)
				self.hov = LerpFT(0.2, self.hov, self:IsHovered() and 1 or 0)
				surface.SetDrawColor(236, 236, 236, 235 * self.hov)
				surface.DrawRect(0, 0, w * self.hov, h)
				local v = Lerp(self.hov, 225, 15)
				draw.SimpleText(name, "FracAp_Value", U(12), h / 2, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				return true
			end
			row.DoClick = function()
				local loaded = AP.LoadPreset(name)
				if not loaded then surface.PlaySound("buttons/button10.wav") return end
				for k in pairs(tbl) do tbl[k] = nil end
				for k, v in pairs(loaded) do tbl[k] = v end
				tbl.AAttachments = tbl.AAttachments or {}
				tbl.AClothes = tbl.AClothes or {}
				tbl.ABodygroups = tbl.ABodygroups or {}
				entry:SetText(tbl.AName or "")
				nameSc = hg.FracScramble(tbl.AName or "")
				hg.FracScrambleStart(nameSc, 0, 0.5)
				surface.PlaySound("buttons/button14.wav")
				Notify("Preset '" .. name .. "' loaded")
				CloseDrop()
			end
			local del = vgui.Create("DButton", d)
			del:SetPos(dw - U(8) - U(44), U(8) + (i - 1) * rowH)
			del:SetSize(U(44), rowH)
			del:SetText("")
			del.Paint = function(self, w, h)
				local v = self:IsHovered() and 255 or 110
				draw.SimpleText("×", "FracAp_Head", w / 2, h / 2, Color(v, v, v), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				return true
			end
			del.DoClick = function()
				AP.DeletePreset(name)
				surface.PlaySound("buttons/button15.wav")
				Notify("Preset '" .. name .. "' deleted")
				CloseDrop()
				OpenDrop("list")
			end
		end
	end

	prList = TextButton(scr, "PRESETS", W - U(90) - bw2, prY, bw2, bh2, function() OpenDrop("list") end)
	prSave = TextButton(scr, "SAVE PRESET", W - U(90) - bw2 * 2 - U(12), prY, bw2, bh2, function() OpenDrop("save") end)
	prPoses = TextButton(scr, "POSES", W - U(90) - bw2 * 3 - U(24), prY, bw2, bh2, function() OpenDrop("poses") end)

	scr.OnReturn = function()
		CloseDrop()
	end
end
