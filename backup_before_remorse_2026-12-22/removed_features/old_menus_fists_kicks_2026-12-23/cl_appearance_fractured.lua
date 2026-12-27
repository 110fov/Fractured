-- Fractured appearance editor. The character stands in the middle under one
-- lamp; what can be changed is written on both sides. Pointing at a part ties a
-- thread to it. Name under the figure; random look, undo, light, poses and
-- presets along the top, Apply bottom right.
--
-- Built into an hg.FracScreen by hg.OpenAppearanceMenu (cl_frac_screens.lua).

hg.Appearance = hg.Appearance or {}
local AP = hg.Appearance
local K = hg.Kit

local function U(n) return math.floor(n * ScrH() / 1080) end
local Ease = K.Out
local PALE, SOFT = Color(232, 229, 221), Color(160, 156, 149)

K.Fonts("FracAppearance", function(mk)
	mk("FracAp_Name", 66, 500, nil, true)
end)

-- the light they stand in: { name, top, front, right, left, back, ambient }
local LIGHTS = {
	{ "Lamp", Color(255, 250, 240), Color(150, 148, 144), Color(110, 106, 100), Color(50, 50, 54), Color(120, 120, 120), Color(38, 38, 38) },
	{ "Daylight", Color(255, 255, 255), Color(235, 235, 235), Color(190, 192, 196), Color(180, 184, 190), Color(150, 150, 150), Color(95, 98, 104) },
	{ "Night", Color(58, 70, 98), Color(34, 42, 62), Color(82, 98, 140), Color(16, 20, 30), Color(90, 104, 140), Color(14, 16, 24) },
	{ "Fire", Color(130, 66, 28), Color(160, 78, 30), Color(255, 140, 52), Color(52, 22, 10), Color(190, 90, 36), Color(26, 14, 9) },
}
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
		AccSlot("hat", "Headwear", 1, { head = true, ears = true }, "ValveBiped.Bip01_Head1", "Head", Vector(0, 0, 4.5)),
		AccSlot("face", "On the face", 2, { face = true }, "ValveBiped.Bip01_Head1", "Face", Vector(4.5, 0, -1)),
		-- second face slot lives at index 4 so saved looks keep slots 1-3 as they were
		AccSlot("face2", "On the face, second", 4, { face = true }, "ValveBiped.Bip01_Head1", "Face", Vector(4.5, 0, -3)),
		{
			id = "facemap", label = "Face", side = 1, noLine = true, bone = "ValveBiped.Bip01_Head1", off = Vector(4, 0, -2), focus = "Face", kind = "list",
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
		AccSlot("body", "On the body", 3, { torso = true, spine = true }, "ValveBiped.Bip01_Spine2", "Torso"),
		{
			id = "gloves", label = "Gloves", side = 1, bone = "ValveBiped.Bip01_R_Hand", focus = "Hands", kind = "list",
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
			id = "model", label = "Person", side = 2, noLine = true, bone = "ValveBiped.Bip01_Neck1", focus = "All", kind = "list",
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
		ClothSlot("jacket", "Jacket", "main", "ValveBiped.Bip01_Spine1", "Torso"),
		{
			id = "colour", label = "Colour", side = 2, noLine = true, bone = "ValveBiped.Bip01_L_UpperArm", focus = "Torso", kind = "colour",
			show = function() local c = tbl.AColor or color_white return c.r .. "  " .. c.g .. "  " .. c.b end,
		},
		ClothSlot("pants", "Trousers", "pants", "ValveBiped.Bip01_L_Calf", "Legs"),
		ClothSlot("boots", "Boots", "boots", "ValveBiped.Bip01_L_Foot", "Boots"),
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
	state.light = math.Clamp(cookie.GetNumber("frac_appearance_light", 1), 1, #LIGHTS)
	local function SetLight(i)
		state.light = (i - 1) % #LIGHTS + 1
		cookie.Set("frac_appearance_light", state.light)
		local l = LIGHTS[state.light]
		viewer:SetDirectionalLight(BOX_TOP, l[2])
		viewer:SetDirectionalLight(BOX_FRONT, l[3])
		viewer:SetDirectionalLight(BOX_RIGHT, l[4])
		viewer:SetDirectionalLight(BOX_LEFT, l[5])
		viewer:SetDirectionalLight(BOX_BACK, l[6])
		viewer:SetDirectionalLight(BOX_BOTTOM, Color(0, 0, 0))
		viewer:SetAmbientLight(l[7])
	end
	SetLight(state.light)

	-- undo: the look before each change, newest last
	local history = {}
	local function Snapshot() return util.TableToJSON(tbl) end
	local function Remember(snap)
		snap = snap or Snapshot()
		if history[#history] ~= snap then history[#history + 1] = snap end
		if #history > 40 then table.remove(history, 1) end
	end
	local entry -- the name field, made further down
	local function Wear(look, keepName)
		local name = tbl.AName
		for k in pairs(tbl) do tbl[k] = nil end
		for k, v in pairs(look) do tbl[k] = v end
		tbl.AAttachments = tbl.AAttachments or {}
		tbl.AClothes = tbl.AClothes or {}
		tbl.ABodygroups = tbl.ABodygroups or {}
		if tbl.AColor and not IsColor(tbl.AColor) then tbl.AColor = Color(tbl.AColor.r or 255, tbl.AColor.g or 255, tbl.AColor.b or 255) end
		if keepName then tbl.AName = name end
		if IsValid(entry) then entry:SetText(tbl.AName or "") end
	end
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

	-- the lamp above them and the pool it leaves on the floor
	local basePaint = viewer.Paint
	function viewer:Paint(w, h)
		local l = LIGHTS[state.light]
		local old = DisableClipping(true)
		K.Glow(w / 2, h * 0.38, w * 0.75, h * 0.62, l[2].r, l[2].g, l[2].b, 34)
		K.Glow(w / 2, h * 0.93, w * 0.42, h * 0.05, l[2].r, l[2].g, l[2].b, 70)
		K.Glow(w / 2, h * 0.93, w * 0.14, h * 0.014, 0, 0, 0, 220)
		DisableClipping(old)
		basePaint(self, w, h)
	end

	-------------------------------------------------------------------	-- callout boxes
	-------------------------------------------------------------------
	local boxW, boxH = U(330), U(74)
	local colGap = U(40)
	local leftX = math.max(U(60), W / 2 - vw / 2 - colGap - boxW)
	local rightX = math.min(W - U(60) - boxW, W / 2 + vw / 2 + colGap)
	local picker -- open picker panel
	local OpenPicker

	local sideCount = { 0, 0 }
	for _, s in ipairs(slots) do sideCount[s.side] = sideCount[s.side] + 1 end
	local sideIdx = { 0, 0 }
	local top, bottom = H * 0.29, H * 0.78

	for i, s in ipairs(slots) do
		sideIdx[s.side] = sideIdx[s.side] + 1
		local n = sideCount[s.side]
		local y = top + (bottom - top) * (sideIdx[s.side] - 1) / math.max(n - 1, 1) - boxH / 2
		local box = vgui.Create("DButton", scr)
		box:SetSize(boxW, boxH)
		box:SetPos(s.side == 1 and leftX or rightX, y)
		box:SetText("")
		s.box = box
		box.k, box.seed = 0, i
		box.Think = function(self)
			-- the side with an open picker steps out of the way
			local hide = IsValid(picker) and picker.side == s.side
			self.hide = K.To(self.hide or 0, hide and 1 or 0, 12)
			self:SetAlpha(255 * (1 - self.hide) * Ease((RealTime() - openT - 0.1 - i * 0.03) / 0.4))
			self:SetMouseInputEnabled(self.hide < 0.5)
		end
		box.Paint = function(self, w, h)
			local hot = self:IsHovered()
			if hot and not self.was then surface.PlaySound("ui/buttonrollover.wav") end
			self.was = hot
			self.k = K.To(self.k, hot and 1 or 0, 14)
			local k = K.Out(self.k)
			local left = s.side == 1
			local val = K.Fit(s.show(), "FracK_Large", w - U(70))
			local tw = K.TextW(val, "FracK_Large")
			local vy = h - U(24)
			local tx = left and w - U(20) or U(20)
			local al = left and TEXT_ALIGN_RIGHT or TEXT_ALIGN_LEFT
			-- the brush always runs from the outside in
			K.Stroke(left and w - tw - U(46) or 0, vy - U(20), tw + U(64), U(40), k, 221, 216, 205, 255)
			draw.SimpleText(s.label .. (s.locked and " (kept)" or ""), "FracK_Small", tx, U(4), s.locked and Color(200, 92, 84) or SOFT, al, TEXT_ALIGN_TOP)
			local v = Lerp(k, 226, 20)
			draw.SimpleText(val, "FracK_Large", tx, vy, Color(v, v, v * 0.98), al, TEXT_ALIGN_CENTER)
			if s.kind == "colour" then
				local c = tbl.AColor or color_white
				K.Disc(left and w - tw - U(44) or tx + tw + U(30), vy, U(13), c.r, c.g, c.b, 255)
			end
			return true
		end
		-- right click: random leaves this one alone
		box.DoRightClick = function()
			s.locked = not s.locked or nil
			surface.PlaySound("shitty/tap_depress.wav")
		end		box.DoClick = function()
			if IsValid(picker) and picker.slot == s then picker:Close() return end
			OpenPicker(s)
		end
	end

	-- a thread from the part you point at to where it sits on the body
	local lines = vgui.Create("Panel", scr)
	lines:SetSize(W, H)
	lines:SetMouseInputEnabled(false)
	lines.Paint = function(self, w, h)
		local vx, vy = viewer:GetPos()
		for _, s in ipairs(slots) do
			if s.noLine or not s.px or not IsValid(s.box) or s.box.k < 0.02 then continue end
			local a = s.box:GetAlpha() * math.min(s.box.k * 2, 1)
			local bx, by = s.box:GetPos()
			local x1 = s.side == 1 and bx + boxW - U(4) or bx + U(4)
			local y1 = by + boxH - U(24)
			local x2, y2 = vx + s.px, vy + s.py
			local px, py = x1, y1
			local reach = K.Out(s.box.k)
			for i = 1, 16 do
				local f = i / 16 * reach
				local nx, ny = Lerp(f, x1, x2), Lerp(f, y1, y2) + U(26) * 4 * f * (1 - f)
				K.Line(px + 1, py + 3, nx + 1, ny + 3, U(2.4), 0, 0, 0, a * 0.5)
				K.Line(px, py, nx, ny, U(2.4), 176, 32, 28, a)
				px, py = nx, ny
			end
			K.Disc(px, py, U(5), 176, 34, 28, a)
			K.Disc(px - U(1.5), py - U(1.5), U(1.8), 240, 150, 140, a * 0.8)
		end
	end
	-------------------------------------------------------------------
	-- pickers (open over the column the box was in)
	-------------------------------------------------------------------
	OpenPicker = function(s)
		if IsValid(picker) then picker:Close(true) end
		local before = Snapshot()
		local pw = U(470)
		local px = s.side == 1 and U(72) or W - U(72) - pw
		local py, ph = U(206), H - U(206) - U(130)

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

		p.Paint = function(self, w, h)
			K.Sheet(0, 0, w, math.floor(h / 2), 6, 6, 6, 225, 4, false, U(16))
			K.Sheet(0, math.floor(h / 2), w, h - math.floor(h / 2), 6, 6, 6, 225, 7, true, U(16))
			draw.SimpleText(s.label, "FracK_Head", U(28), U(26), PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
		local x = K.Button(p, { text = "Close", font = "FracK_Num", click = function() p:Close() end })
		x:SetPos(pw - x:GetWide() - U(12), U(30))
		local function Commit(v)
			committed = true
			s.set(orig)
			if v ~= orig then Remember(before) end
			s.set(v)
			surface.PlaySound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav")
			p:Close()
		end

		local scroll = vgui.Create("DScrollPanel", p)
		local listY = U(92)
		scroll:SetPos(U(20), listY)
		scroll:SetSize(pw - U(34), ph - listY - U(28))
		K.Bar(scroll)
		-- leaving the list puts the old choice back on the model
		scroll.Think = function(self)
			if s.set and not committed and not self:IsChildHovered() and not self:IsHovered() then
				if s.get() ~= orig then s.set(orig) end
			end
		end

		if s.kind == "colour" then
			local mixer = vgui.Create("DColorMixer", scroll)
			mixer:Dock(TOP)
			mixer:SetTall(math.min(U(300), ph - U(330)))
			mixer:SetPalette(false)
			mixer:SetAlphaBar(false)
			mixer:SetWangs(true)
			mixer:SetColor(tbl.AColor or color_white)
			function mixer:ValueChanged(c) tbl.AColor = Color(c.r, c.g, c.b) end
			-- cloth colours that look worn in rather than neon
			local SW = { Color(28, 28, 30), Color(84, 84, 86), Color(176, 172, 164), Color(236, 232, 222), Color(110, 26, 24), Color(158, 74, 34), Color(176, 140, 62), Color(78, 88, 48),
				Color(40, 74, 54), Color(48, 92, 102), Color(38, 56, 98), Color(74, 50, 92), Color(132, 70, 92), Color(92, 66, 46), Color(142, 116, 86), Color(60, 68, 78) }
			local sw = vgui.Create("EditablePanel", scroll)
			sw:Dock(TOP)
			sw:DockMargin(0, U(18), 0, 0)
			local per, cell = 8, math.floor((pw - U(60)) / 8)
			sw:SetTall(math.ceil(#SW / per) * cell)
			for i, c in ipairs(SW) do
				local b = vgui.Create("DButton", sw)
				b:SetText("")
				b:SetSize(cell, cell)
				b:SetPos((i - 1) % per * cell, math.floor((i - 1) / per) * cell)
				b.k = 0
				b.Paint = function(self, w, h)
					local cur = tbl.AColor or color_white
					local on = cur.r == c.r and cur.g == c.g and cur.b == c.b
					self.k = K.To(self.k, self:IsHovered() and 1 or 0, 14)
					if on then K.Disc(w / 2, h / 2, w * 0.45, 232, 229, 221, 255) end
					K.Disc(w / 2, h / 2, w * (0.34 + 0.05 * self.k), c.r, c.g, c.b, 255)
					return true
				end
				b.DoClick = function() surface.PlaySound("shitty/tap_depress.wav") mixer:SetColor(Color(c.r, c.g, c.b)) tbl.AColor = Color(c.r, c.g, c.b) end
			end
			local done = K.Button(p, { text = "Done", font = "FracK_Sub", click = function()
				if Snapshot() ~= before then Remember(before) end
				committed = true
				p:Close()
			end })
			done:SetPos(U(10), ph - done:GetTall() - U(26))
			return
		end

		-- type to narrow the list down
		local find = vgui.Create("DTextEntry", p)
		find:SetPos(U(28), U(84))
		find:SetSize(pw - U(56), U(40))
		find:SetFont("FracK_Text")
		find:SetDrawLanguageID(false)
		find:SetUpdateOnType(true)
		find.Paint = function(self, w, h)
			surface.SetDrawColor(232, 229, 221, self:HasFocus() and 150 or 46)
			surface.DrawRect(0, h - 2, w, 2)
			if self:GetValue() == "" then
				draw.SimpleText("Search " .. (self.count or 0), "FracK_Text", U(4), h / 2, Color(112, 109, 104), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
			self:DrawTextEntryText(PALE, Color(150, 40, 36), PALE)
		end
		listY = U(140)
		scroll:SetPos(U(20), listY)
		scroll:SetSize(pw - U(34), ph - listY - U(28))
		local function Matches(text, q) return q == "" or string.find(string.lower(text), q, 1, true) ~= nil end
		local opts = s.options()
		find.count = #opts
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
				cell.findName = AccName(key)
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
					self.hov = K.To(self.hov, self:IsHovered() and 1 or 0, 14)
					local isOrig = orig == key or (key == "none" and (orig == nil or orig == ""))
					K.Glow(w / 2, h * 0.42, w * 0.5, h * 0.44, 255, 250, 240, 20 + 40 * self.hov)
					local font = "FracK_Note"
					local name = K.Fit(AccName(key), key == "none" and "FracK_Text" or font, w - U(10))
					if key == "none" then
						K.Stroke(U(4), h / 2 - U(17), w - U(8), U(34), isOrig and 1 or K.Out(self.hov), 221, 216, 205, 255)
						local v = (isOrig or self.hov > 0.5) and 20 or 190
						draw.SimpleText(name, "FracK_Text", w / 2, h / 2, Color(v, v, v), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
						return true
					end
					K.Stroke(U(2), h - U(26), w - U(4), U(24), isOrig and 1 or K.Out(self.hov), 221, 216, 205, 255)
					local v = (isOrig or self.hov > 0.5) and 20 or 170
					draw.SimpleText(name, font, w / 2, h - U(14), Color(v, v, v), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
					return true
				end				cell.OnCursorEntered = function() if not committed then s.set(key) end end
				cell.DoClick = function() Commit(key) end
			end
			find.OnValueChange = function(self, v)
				local q = string.lower(string.Trim(v or ""))
				for _, c in ipairs(grid:GetChildren()) do c:SetVisible(Matches(c.findName or "", q)) end
				grid:InvalidateLayout()
				scroll:GetVBar():SetScroll(0)
			end
		else
			local rows = {}
			find.OnValueChange = function(self, v)
				local q = string.lower(string.Trim(v or ""))
				for _, r in ipairs(rows) do r:SetVisible(Matches(r.findName, q)) end
				scroll:GetCanvas():InvalidateLayout()
				scroll:GetVBar():SetScroll(0)
			end
			for i, key in ipairs(opts) do
				local row = vgui.Create("DButton", scroll)
				row.findName = string.NiceName(key)
				rows[#rows + 1] = row
				row:Dock(TOP)
				row:DockMargin(0, 0, U(8), 0)
				row:SetTall(U(44))
				row:SetText("")
				local d = s.desc and s.desc(key)
				if d then row:SetTooltip(d) end
				row.k = 0
				row.Paint = function(self, w, h)
					local isOrig = orig == key
					self.k = K.To(self.k, (self:IsHovered() or isOrig) and 1 or 0, 14)
					local k = K.Out(self.k)
					local name = K.Fit(self.findName, "FracK_Large", w - U(110))
					K.Stroke(0, U(3), K.TextW(name, "FracK_Large") + U(60), h - U(6), k, 221, 216, 205, isOrig and not self:IsHovered() and 170 or 255)
					local v = Lerp(k, 186, 20)
					draw.SimpleText(name, "FracK_Large", U(16), h / 2, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					if isOrig then draw.SimpleText("wearing", "FracK_Small", w - U(8), h / 2, SOFT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER) end
					return true
				end				row.OnCursorEntered = function() if not committed then s.set(key) end end
				row.DoClick = function() Commit(key) end
			end
		end
	end

	-------------------------------------------------------------------
	-- the name, under the character
	-------------------------------------------------------------------
	local nameW = U(640)
	local nameY = H - U(205)
	entry = vgui.Create("DTextEntry", scr)
	entry:SetSize(nameW, U(90))
	entry:SetPos(W / 2 - nameW / 2, nameY)
	entry:SetFont("FracAp_Name")
	entry:SetText(tbl.AName or "")
	entry:SetDrawLanguageID(false)
	entry:SetUpdateOnType(true)
	entry.focusK = 0
	function entry:AllowInput(ch)
		return utf8.len(self:GetValue() or "") >= 32
	end
	function entry:OnValueChange(v)
		tbl.AName = v
	end
	entry.Paint = function(self, w, h)
		local focused = self:HasFocus()
		self.focusK = K.To(self.focusK, (focused or self:IsHovered()) and 1 or 0, 10)
		local value = self:GetValue() or ""
		local blank = value == ""
		local shown = blank and "Nameless" or value
		local v = blank and 96 or 238
		K.Text(shown, "FracAp_Name", w / 2, h / 2 - U(4), Color(v, v, v * 0.98), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		local tw = K.TextW(shown, "FracAp_Name")
		-- caret after the last letter
		if focused and math.floor(RealTime() * 2) % 2 == 0 then
			surface.SetDrawColor(238, 236, 230, 230)
			surface.DrawRect(w / 2 + (blank and 0 or tw / 2) + U(5), h / 2 - U(28), 2, U(48))
		end
		-- a brush line under it while you are on it
		K.Stroke(w / 2 - tw / 2 - U(20), h - U(16), tw + U(70), U(12), K.Out(self.focusK), 172, 30, 26, 255)
		return true
	end

	local hint = vgui.Create("Panel", scr)
	hint:SetSize(U(900), U(26))
	hint:SetPos(W / 2 - U(450), H - U(66))
	hint:SetMouseInputEnabled(false)
	hint.Paint = function(self, w, h)
		draw.SimpleText("Drag to turn, scroll to zoom. Right click a part to keep it when you roll a random look.", "FracK_Small", w / 2, h / 2, Color(118, 115, 109), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	-------------------------------------------------------------------
	-- text buttons (Apply, presets)
	-------------------------------------------------------------------
	local apply, applied
	apply = K.Button(scr, { text = function() return applied and RealTime() < applied and "Applied" or "Apply" end, font = "FracK_Head", align = 2, wide = U(260), col = Color(206, 44, 38), click = function()
		AP.CreateAppearanceFile(AP.SelectedAppearance:GetString(), tbl)
		net.Start("OnlyGet_Appearance")
			net.WriteTable(tbl)
		net.SendToServer()
		surface.PlaySound("pwb2/weapons/iron.wav")
		applied = RealTime() + 1.6
	end })
	apply:SetPos(W - U(72) - apply:GetWide(), H - U(104))

	-- a random look: everything that isn't being kept
	local function Roll()
		if IsValid(picker) then picker:Close() end
		Remember()
		for _, s in ipairs(slots) do
			if s.locked then continue end
			if s.kind == "colour" then
				local c = HSVToColor(math.random(0, 359), math.Rand(0.1, 0.6), math.Rand(0.15, 0.85))
				tbl.AColor = Color(c.r, c.g, c.b)
			else
				local opts = s.options()
				if s.kind == "acc" then
					-- more often than not nothing: people rarely wear one of everything
					s.set(#opts > 0 and math.random() < 0.4 and opts[math.random(#opts)] or "none")
				elseif #opts > 0 then
					s.set(opts[math.random(#opts)])
				end
			end
			-- a face belongs to a person: start from theirs
			if s.id == "model" then
				for _, o in ipairs(slots) do if o.id == "facemap" and not o.locked then o.set("Default") end end
			end
		end
	end
	local function Undo()
		if IsValid(picker) then picker:Close() end
		local last = table.remove(history)
		local look = last and util.JSONToTable(last)
		if look then Wear(look) surface.PlaySound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav") end
	end
	-- presets, top right
	local dropdown
	local function CloseDrop() if IsValid(dropdown) then dropdown:Remove() end dropdown = nil end
	local prY, bh2 = U(66), U(48)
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
		local under = kind == "poses" and prPoses or kind == "save" and prSave or prList
		d:SetPos(math.min(under:GetX(), W - U(72) - dw), prY + bh2 + U(8))
		d:SetWide(dw)
		d:SetAlpha(0)
		d:AlphaTo(255, 0.12, 0)
		d.Paint = function(self, w, h)
			K.Sheet(0, 0, w, math.floor(h / 2), 6, 6, 6, 246, 3, false, U(12))
			K.Sheet(0, math.floor(h / 2), w, h - math.floor(h / 2), 6, 6, 6, 246, 8, true, U(12))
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
			te:SetFont("FracK_Large")
			te:SetPlaceholderText("preset name")
			te:SetDrawLanguageID(false)
			te.Paint = function(self, w, h)
				surface.SetDrawColor(232, 229, 221, self:HasFocus() and 150 or 46)
				surface.DrawRect(0, h - 2, w, 2)
				self:DrawTextEntryText(PALE, Color(150, 40, 36), PALE)
				if self:GetValue() == "" then
					draw.SimpleText("Call it something", "FracK_Large", U(4), h / 2, Color(100, 97, 92), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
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
			local sv = K.Button(d, { text = "Save", font = "FracK_Sub", click = DoSave })
			sv:SetPos(U(4), U(70))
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
				row.k = 0
				row.Paint = function(self, w, h)
					local on = (state.pose or "idle_suitcase") == p[2]
					self.k = K.To(self.k, (self:IsHovered() or on) and 1 or 0, 14)
					K.Stroke(0, U(2), K.TextW(p[1], "FracK_Text") + U(54), h - U(4), K.Out(self.k), 221, 216, 205, 255)
					local v = Lerp(K.Out(self.k), 200, 20)
					draw.SimpleText(p[1], "FracK_Text", U(14), h / 2, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					return true
				end
				row.OnCursorEntered = function() surface.PlaySound("ui/buttonrollover.wav") end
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
			e.Paint = function(self, w, h) draw.SimpleText("None saved yet", "FracK_Text", w / 2, h / 2, Color(130, 126, 120), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
			return
		end
		for i, name in ipairs(list) do
			local row = vgui.Create("DButton", d)
			row:SetPos(U(8), U(8) + (i - 1) * rowH)
			row:SetSize(dw - U(16) - U(44), rowH)
			row:SetText("")
			row.k = 0
			row.Paint = function(self, w, h)
				self.k = K.To(self.k, self:IsHovered() and 1 or 0, 14)
				local shown = K.Fit(name, "FracK_Large", w - U(40))
				K.Stroke(0, U(3), K.TextW(shown, "FracK_Large") + U(60), h - U(6), K.Out(self.k), 221, 216, 205, 255)
				local v = Lerp(K.Out(self.k), 206, 20)
				draw.SimpleText(shown, "FracK_Large", U(14), h / 2, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				return true
			end
			row.DoClick = function()
				local loaded = AP.LoadPreset(name)
				if not loaded then surface.PlaySound("buttons/button10.wav") return end
				Remember()
				Wear(loaded)
				surface.PlaySound("buttons/button14.wav")
				Notify("Preset '" .. name .. "' loaded")
				CloseDrop()
			end
			local del = vgui.Create("DButton", d)
			del:SetPos(dw - U(8) - U(44), U(8) + (i - 1) * rowH)
			del:SetSize(U(44), rowH)
			del:SetText("")
			del.Paint = function(self, w, h)
				local v = self:IsHovered() and 1 or 0
				local s = U(8)
				K.Line(w / 2 - s, h / 2 - s, w / 2 + s, h / 2 + s, U(2.6), 130 + 70 * v, 126 - 90 * v, 120 - 86 * v, 255)
				K.Line(w / 2 - s, h / 2 + s, w / 2 + s, h / 2 - s, U(2.6), 130 + 70 * v, 126 - 90 * v, 120 - 86 * v, 255)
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

	-- along the top, right to left
	local tx = W - U(72)
	local function Top(text, click, enabled)
		local b = K.Button(scr, { text = text, font = "FracK_Sub", align = 2, tall = bh2, click = click, enabled = enabled })
		tx = tx - b:GetWide()
		b:SetPos(tx, prY)
		tx = tx - U(4)
		return b
	end
	prList = Top("Presets", function() OpenDrop("list") end)
	prSave = Top("Save", function() OpenDrop("save") end)
	prPoses = Top("Poses", function() OpenDrop("poses") end)
	Top("Light", function()
		SetLight(state.light + 1)
		state.lightAt = RealTime()
	end)
	Top("Undo", Undo, function() return #history > 0 end)
	Top("Random", Roll)

	-- which light it is, for a moment after switching
	local ln = vgui.Create("Panel", scr)
	ln:SetSize(U(400), U(30))
	ln:SetPos(W / 2 - U(200), U(136))
	ln:SetMouseInputEnabled(false)
	ln.Paint = function(self, w, h)
		local a = math.Clamp((1.8 - (RealTime() - (state.lightAt or -9))) / 0.4, 0, 1)
		if a > 0 then draw.SimpleText(LIGHTS[state.light][1], "FracK_Text", w / 2, h / 2, Color(200, 196, 188, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
	end
	scr.OnReturn = function()
		CloseDrop()
	end
end
