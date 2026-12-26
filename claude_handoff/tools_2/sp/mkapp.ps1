$sp='C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad'; $g='C:\Users\Dante\OneDrive\Documents\GitHub'
$rf='C:\Users\Dante\OneDrive\Documents\GitHub\backup_before_remorse_2026-12-22\removed_features'
$src="$g\lua\homigrad\new_appearance\derma\cl_appearance_fractured.lua"
Test-Path "$rf\cl_appearance_fractured.old_menu.lua.txt"
$raw=[IO.File]::ReadAllText("$rf\cl_appearance_fractured.old_menu.lua.txt"); "crlf $($raw.Contains("`r`n"))"; $o=$raw.Replace("`r`n","`n") -split "`n"
function Get-Rows($a,$b){ ($o[($a-1)..($b-1)] -join "`n") + "`n" }
$head=@'
-- Fractured appearance editor. On the left everything you can change, next to it
-- every choice there is for it as a photograph of you wearing it; you stand in the
-- lamp light beside that, and the looks you saved are pinned up on the right.
-- Pointing at a photograph tries it on, clicking keeps it.
--
-- Built into an hg.FracScreen by hg.OpenAppearanceMenu (cl_frac_screens.lua).

hg.Appearance = hg.Appearance or {}
local AP = hg.Appearance
local K = hg.Kit

local function U(n) return math.floor(n * ScrH() / 1080) end
local Ease = K.Out
local PALE, SOFT = Color(232, 229, 221), Color(160, 156, 149)
local INK, RED = Color(26, 23, 21), Color(150, 30, 26)

K.Fonts("FracAppearance", function(mk)
	mk("FracAp_Name", 66, 500, nil, true)
	mk("FracAp_Tag", 18, 400, nil, true)
end)

'@
$dress=@'
-- put a look on a model. False when the model itself has to be changed first
local function Dress(ent, tbl)
	local tMdl = ModelData(tbl)
	if not tMdl or ent:GetModel() ~= tMdl.mdl then return false end
	local c = tbl.AColor or color_white
	-- this runs every frame: only redo it when something in the look changed
	local parts = { tMdl.mdl, c.r, c.g, c.b, tostring(tbl.AFacemap) }
	for k, v in SortedPairs(tbl.AClothes or {}) do parts[#parts + 1] = tostring(k) .. "=" .. tostring(v) end
	for k, v in SortedPairs(tbl.ABodygroups or {}) do parts[#parts + 1] = tostring(k) .. "=" .. tostring(v) end
	local key = table.concat(parts, "|")
	if ent.fracLookKey == key then return true end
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
		local cloth = tbl.AClothes and tbl.AClothes[k]
		ent:SetSubMaterial(slot, AP.Clothes[sex][cloth] or AP.Clothes[sex]["normal"])
		ent:SetNWString("Colthes" .. k, cloth or "normal")
	end
	for i = 1, #mats do
		if AP.FacemapsSlots[mats[i]] and AP.FacemapsSlots[mats[i]][tbl.AFacemap] then
			ent:SetSubMaterial(i - 1, AP.FacemapsSlots[mats[i]][tbl.AFacemap])
		end
	end
	for k, v in SortedPairs(ent:GetBodyGroups()) do
		if AP.Bodygroups[v.name] then ent:SetBodygroup(k - 1, 0) end -- reset first, so "None" never keeps the last one
		local want = tbl.ABodygroups and tbl.ABodygroups[v.name]
		local group = want and AP.Bodygroups[v.name] and AP.Bodygroups[v.name][sex] and AP.Bodygroups[v.name][sex][want]
		if group then
			for i = 0, #v.submodels do
				if group[1] == v.submodels[i] then ent:SetBodygroup(k - 1, i) end
			end
		end
	end
	return true
end
local function OwnColor(ent) return ent:GetNWVector("PlayerColor", Vector(1, 1, 1)) end

local function WearAccessories(ent, list)
	ent.PredictedAccessories = list
	for _, name in ipairs(list or {}) do
		local data = hg.Accessories and hg.Accessories[name]
		if data and DrawAccesories then DrawAccesories(ent, ent, name, data, false, true) end
	end
end

---------------------------------------------------------------------------
-- the photographs. One picture is taken per frame, of a stand-in dressed for it, and
-- kept on one big sheet; after that a picture costs nothing. Only what is on screen
-- is ever photographed
---------------------------------------------------------------------------
local CELL, ACROSS = 256, 8
local Photos = { cells = {}, slots = {}, want = {} }
local Sheet, SheetMat
-- how the camera stands for each: height, how many units fit in the picture, turned
local SHOT = {
	look = { 57, 31, 14 }, model = { 63, 21, 14 }, facemap = { 65.5, 12, 8 }, hat = { 67, 17, 24 }, face = { 65.5, 13.5, 24 }, face2 = { 65.5, 13.5, 24 },
	body = { 50, 36, 28 }, back = { 50, 36, 152 }, gloves = { 38, 15, 0, "ValveBiped.Bip01_R_Hand" }, jacket = { 49, 31, 14 }, pants = { 22, 44, 14 }, boots = { 5, 19, 32 },
}

function Photos.Reset()
	Photos.cells, Photos.slots, Photos.want = {}, {}, {}
	if not Sheet then
		Sheet = GetRenderTargetEx("frac_appearance_sheet", CELL * ACROSS, CELL * ACROSS, RT_SIZE_LITERAL, MATERIAL_RT_DEPTH_SEPARATE, 12, 0, IMAGE_FORMAT_RGB888)
		SheetMat = CreateMaterial("frac_appearance_sheet_mat", "UnlitGeneric", { ["$basetexture"] = Sheet:GetName(), ["$translucent"] = 1, ["$vertexcolor"] = 1, ["$vertexalpha"] = 1 })
	end
end

-- draw picture `key` here; look() says how to dress for it. zoom: 0..1 closer
function Photos.Draw(key, shot, look, x, y, s, a, zoom)
	local c = Photos.cells[key]
	if not c or not c.at then
		surface.SetDrawColor(34, 32, 30, a)
		surface.DrawRect(x, y, s, s)
		if #Photos.want < 40 then Photos.want[#Photos.want + 1] = { key = key, shot = shot, look = look } end
		return
	end
	c.used = RealTime()
	local full = CELL * ACROSS
	local m = 1.5 + (zoom or 0) * 13
	local u, v = c.i % ACROSS * CELL, math.floor(c.i / ACROSS) * CELL
	-- it comes up out of the dark, as they do in the tray
	local k = Ease((RealTime() - c.at) / 0.45)
	surface.SetDrawColor(34, 32, 30, a)
	surface.DrawRect(x, y, s, s)
	surface.SetMaterial(SheetMat)
	surface.SetDrawColor(255, 255, 255, a * k)
	surface.DrawTexturedRectUV(x, y, s, s, (u + m) / full, (v + m) / full, (u + CELL - m) / full, (v + CELL - m) / full)
	draw.NoTexture()
end

local function FreeCell()
	for i = 0, ACROSS * ACROSS - 1 do if not Photos.slots[i] then return i end end
	local oldest, at
	for i, key in pairs(Photos.slots) do
		local c = Photos.cells[key]
		if not at or c.used < at then oldest, at = i, c.used end
	end
	Photos.cells[Photos.slots[oldest]] = nil
	return oldest
end

local function Take(job)
	local look = job.look()
	local data = look and ModelData(look)
	if not data then return end
	local ent = Photos.ent
	if not IsValid(ent) then
		ent = ClientsideModel(data.mdl, RENDERGROUP_OPAQUE)
		if not IsValid(ent) then return end
		ent:SetNoDraw(true)
		ent.GetPlayerColor = OwnColor
		Photos.ent = ent
	end
	if ent:GetModel() ~= data.mdl then ent:SetModel(data.mdl) ent.fracLookKey = nil end
	ent:SetPos(vector_origin)
	local shot = SHOT[job.shot] or SHOT.look
	ent:SetAngles(Angle(0, shot[3], 0))
	local seq = ent:LookupSequence("idle_suitcase")
	if seq and seq >= 0 then ent:ResetSequence(seq) end
	ent:SetCycle(0)
	Dress(ent, look)
	ent:InvalidateBoneCache()
	ent:SetupBones()

	local at = Vector(0, 0, shot[1])
	local b = shot[4] and ent:LookupBone(shot[4])
	local bm = b and ent:GetBoneMatrix(b)
	if bm then at = bm:GetTranslation() + bm:GetAngles():Forward() * 3 end
	local fov = 20
	local dist = shot[2] / 2 / math.tan(math.rad(fov / 2))
	local eye = at + Vector(dist, 0, dist * 0.05)
	ent:SetEyeTarget(eye)

	local i = FreeCell()
	local x, y = i % ACROSS * CELL, math.floor(i / ACROSS) * CELL
	render.PushRenderTarget(Sheet)
	cam.Start2D()
		surface.SetDrawColor(74, 71, 67, 255)
		surface.DrawRect(x, y, CELL, CELL)
		render.SetScissorRect(x, y, x + CELL, y + CELL, true)
		K.Glow(x + CELL * 0.5, y + CELL * 0.4, CELL * 0.75, CELL * 0.7, 190, 182, 168, 120)
		K.Grad("d", x, y + CELL * 0.6, CELL, CELL * 0.4, 0, 0, 0, 120)
		render.SetScissorRect(0, 0, 0, 0, false)
	cam.End2D()
	render.ClearDepth()
	cam.Start3D(eye, (at - eye):Angle(), fov, x, y, CELL, CELL, 2, dist + 200)
		render.SuppressEngineLighting(true)
		render.SetLightingOrigin(at)
		render.ResetModelLighting(0.2, 0.2, 0.2)
		render.SetModelLighting(BOX_FRONT, 0.75, 0.73, 0.7)
		render.SetModelLighting(BOX_TOP, 0.95, 0.93, 0.88)
		render.SetModelLighting(BOX_RIGHT, 0.62, 0.6, 0.56)
		render.SetModelLighting(BOX_LEFT, 0.2, 0.2, 0.22)
		render.SetModelLighting(BOX_BACK, 0.4, 0.4, 0.4)
		render.SetColorModulation(1, 1, 1)
		local ok, err = pcall(function()
			ent:DrawModel()
			WearAccessories(ent, look.AAttachments)
		end)
		render.SetColorModulation(1, 1, 1)
		render.SuppressEngineLighting(false)
	cam.End3D()
	render.PopRenderTarget()
	if not ok then ErrorNoHalt("[appearance photo] " .. tostring(err) .. "\n") end
	-- the stand-in does not keep a hundred hats
	for name, mdl in pairs(ent.modelAccess or {}) do
		if IsValid(mdl) then mdl:Remove() end
		ent.modelAccess[name] = nil
	end
	Photos.slots[i] = job.key
	Photos.cells[job.key] = { i = i, at = RealTime(), used = RealTime() }
end

-- one a frame, and none left behind when the menu is gone
local function DarkRoom(scr)
	hook.Add("PostRender", "FracAppearancePhotos", function()
		if not IsValid(scr) then
			hook.Remove("PostRender", "FracAppearancePhotos")
			if IsValid(Photos.ent) then Photos.ent:Remove() end
			Photos.ent, Photos.want = nil, {}
			return
		end
		local job = Photos.want[1]
		Photos.want = {}
		if job then Take(job) end
	end)
end

-- where the camera goes when a part is being changed
local FOCUS = {
	All = { z = 37, dist = 155 },
	Head = { z = 64, dist = 58 },
	Face = { z = 63.5, dist = 46 },
	Torso = { z = 47, dist = 92 },
	Hands = { z = 40, dist = 92 },
	Legs = { z = 23, dist = 98 },
	Boots = { z = 9, dist = 66 },
}

'@
$build1=@'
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
	Photos.Reset()
	DarkRoom(scr)

	-- where everything goes
	local listX, listW = U(90), U(236)
	local cols = W / ScrH() > 1.55 and 3 or 2
	local tile, gap = U(152), U(12)
	local drawX, drawW = listX + listW + U(18), cols * tile + (cols - 1) * gap + U(22)
	local topY, lowY = U(206), H - U(128)
	local lookW = U(138)
	local lookX = W - U(90) - lookW
	local midX = math.floor((drawX + drawW + lookX) / 2)

	-------------------------------------------------------------------
	-- the parts
	-------------------------------------------------------------------
	local function AccSlot(id, label, idx, places, focus)
		return {
			id = id, label = label, focus = focus, kind = "acc",
			get = function() return tbl.AAttachments[idx] or "none" end,
			set = function(v)
				-- no gaps: accessories are walked with ipairs, so a hole hides later ones
				for i = 1, idx - 1 do
					if tbl.AAttachments[i] == nil then tbl.AAttachments[i] = "none" end
				end
				tbl.AAttachments[idx] = v
			end,
			name = AccName,
			options = function()
				local out = { "none" }
				for k, v in SortedPairs(hg.Accessories or {}) do
					if places[v.placement] and CanUse(k, v) then out[#out + 1] = k end
				end
				return out
			end,
			shot = function(k)
				local a = hg.Accessories[k]
				return id == "body" and a and a.placement == "spine" and "back" or id
			end,
			wear = function(look, k) look.AAttachments = { k } end,
		}
	end
	local function ClothSlot(id, label, key, focus)
		return {
			id = id, label = label, focus = focus, kind = "list",
			get = function() return tbl.AClothes[key] or "normal" end,
			set = function(v) tbl.AClothes[key] = v end,
			options = function()
				local out = {}
				for k in SortedPairs(AP.Clothes[SexIndex(tbl)] or {}) do out[#out + 1] = k end
				return out
			end,
			desc = function(k) return AP.ClothesDesc and AP.ClothesDesc[k] and AP.ClothesDesc[k].desc end,
			wear = function(look, k) look.AClothes[key] = k look.AAttachments = {} end,
		}
	end

	local slots = {
		{
			id = "model", label = "Person", focus = "All", kind = "list",
			get = function() return tbl.AModel end,
			set = function(v) tbl.AModel = v end,
			options = function()
				local out = {}
				for k in SortedPairs(AP.PlayerModels[1]) do out[#out + 1] = k end
				for k in SortedPairs(AP.PlayerModels[2]) do out[#out + 1] = k end
				return out
			end,
			wear = function(look, k) look.AModel = k look.AFacemap = "Default" look.AAttachments = {} end,
		},
		{
			id = "facemap", label = "Face", focus = "Face", kind = "list",
			get = function() return tbl.AFacemap or "Default" end,
			set = function(v) tbl.AFacemap = v end,
			options = function()
				local m = ModelData(tbl)
				local out = {}
				local list = m and AP.FacemapsModels and AP.FacemapsSlots[AP.FacemapsModels[m.mdl]]
				for k in SortedPairs(list or {}) do out[#out + 1] = k end
				return out
			end,
			wear = function(look, k) look.AFacemap = k look.AAttachments = {} end,
		},
		AccSlot("hat", "Headwear", 1, { head = true, ears = true }, "Head"),
		AccSlot("face", "On the face", 2, { face = true }, "Face"),
		-- the second one lives at index 4 so saved looks keep 1-3 as they were
		AccSlot("face2", "And on top", 4, { face = true }, "Face"),
		AccSlot("body", "On the body", 3, { torso = true, spine = true }, "Torso"),
		ClothSlot("jacket", "Jacket", "main", "Torso"),
		{
			id = "colour", label = "Colour", focus = "Torso", kind = "colour",
		},
		{
			id = "gloves", label = "Gloves", focus = "Hands", kind = "list",
			get = function() return tbl.ABodygroups.HANDS or "None" end,
			set = function(v) tbl.ABodygroups.HANDS = v end,
			options = function()
				local out = {}
				local list = AP.Bodygroups.HANDS and AP.Bodygroups.HANDS[SexIndex(tbl)] or {}
				for k, v in SortedPairs(list) do
					if v[2] and not (lply.PS_HasItem and lply:PS_HasItem(v.ID)) and not AP.GetAccessToAll(lply) then continue end
					out[#out + 1] = k
				end
				return out
			end,
			wear = function(look, k) look.ABodygroups.HANDS = k look.AAttachments = {} end,
		},
		ClothSlot("pants", "Trousers", "pants", "Legs"),
		ClothSlot("boots", "Boots", "boots", "Boots"),
	}
	local function NameOf(s, v) return s.name and s.name(v) or string.NiceName(tostring(v)) end

	-- the look as it was last settled on: trying something on does not count, so the
	-- photographs are not all taken again for it
	local settled, settledKey
	local function Settle()
		settled = table.Copy(tbl)
		local c = tbl.AColor or color_white
		settledKey = table.concat({ tostring(tbl.AModel), tostring(tbl.AFacemap), tostring(tbl.AClothes.main), tostring(tbl.AClothes.pants), tostring(tbl.AClothes.boots), tostring(tbl.ABodygroups.HANDS), c.r, c.g, c.b }, "|")
	end
	Settle()
	local Refill -- the drawer again, for another person or another part

	-------------------------------------------------------------------
	-- the character
	-------------------------------------------------------------------
	local vw, vh = math.floor(H * 0.62), H - U(250)
	local viewer = vgui.Create("DModelPanel", scr)
	viewer:SetSize(vw, vh)
	viewer:SetPos(midX - vw / 2, U(40))
	local tMdl = ModelData(tbl)
	viewer:SetModel(tMdl and util.IsValidModel(tostring(tMdl.mdl)) and tMdl.mdl or "models/player/group01/female_01.mdl")
	viewer:SetFOV(36)
'@
$undo=(Get-Rows 230 265).Replace("		state.worn = nil`n","		state.worn = nil`n").Replace("		if IsValid(entry) then entry:SetText(tbl.AName or `"`") end`n","		if IsValid(entry) then entry:SetText(tbl.AName or `"`") end`n		Settle()`n		if Refill then Refill() end`n")
$view=(Get-Rows 268 364).Replace("		ApplyLook(ent, tbl, self)`n		ent.GetPlayerColor = viewer.noColor`n","		ent.GetPlayerColor = OwnColor`n		if not Dress(ent, tbl) then`n			local want = ModelData(tbl)`n			if want then self:SetModel(want.mdl) end`n		end`n").Replace("		if code ~= MOUSE_LEFT then return end`n","		if code == MOUSE_RIGHT then state.focus, state.zoomT = `"All`", 1 return end`n		if code ~= MOUSE_LEFT then return end`n").Replace("whatever the picked slot focuses on","whatever part is being changed")
$paint=@'

	function viewer:PostDrawModel(ent)
		WearAccessories(ent, tbl.AAttachments)
	end

'@ + (Get-Rows 390 420)
$rest=@'

	-------------------------------------------------------------------
	-- left: the parts, one under the other
	-------------------------------------------------------------------
	local current = slots[3]
	local rowH = math.min(math.floor((lowY - topY) / #slots), U(66))
	local function Choose(s)
		if s == current then
			-- once more: back to the whole of you, or closer again
			state.focus = state.focus == "All" and s.focus or "All"
			return
		end
		current = s
		state.focus, state.zoomT = s.focus, 1
		Settle()
		Refill()
	end
	for i, s in ipairs(slots) do
		local b = vgui.Create("DButton", scr)
		b:SetText("")
		b:SetPos(listX, topY + (i - 1) * rowH)
		b:SetSize(listW, rowH)
		b.k, b.on = 0, 0
		b.Paint = function(self, w, h)
			local come = Ease((RealTime() - openT - 0.08 - i * 0.03) / 0.4)
			local hot = self:IsHovered()
			if hot and not self.was then surface.PlaySound("ui/buttonrollover.wav") end
			self.was = hot
			self.k = K.To(self.k, hot and 1 or 0, 14)
			self.on = K.To(self.on, current == s and 1 or 0, 13)
			local k = K.Out(math.max(self.k * 0.999, self.on))
			surface.SetAlphaMultiplier(come)
			local x = U(6) * K.Out(self.on) - U(30) * (1 - come)
			local tw = K.TextW(s.label, "FracK_Num")
			K.Stroke(x - U(6), h * 0.36 - U(18), tw * 1.12 + U(54), U(36), k, 221, 216, 205, 255)
			local v = Lerp(k, 205, 18)
			draw.SimpleText(K.Say("ap l" .. s.id, s.label, 0.1 + i * 0.03), "FracK_Num", x + U(12), h * 0.36, Color(v, v, v * 0.98), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			if s.kind == "colour" then
				local c = tbl.AColor or color_white
				K.Disc(x + U(21), h * 0.78, U(8), c.r, c.g, c.b, 255)
				if s.locked then draw.SimpleText("kept", "FracK_Small", x + U(38), h * 0.78, Color(200, 92, 84), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
			else
				local text = K.Fit(NameOf(s, s.get()) .. (s.locked and ", kept" or ""), "FracK_Small", w - U(20))
				draw.SimpleText(text, "FracK_Small", x + U(12), h * 0.78, s.locked and Color(200, 92, 84) or SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
			surface.SetAlphaMultiplier(1)
			return true
		end
		b.DoClick = function() surface.PlaySound("shitty/tap_depress.wav") Choose(s) end
		-- right click: a random look leaves this one alone
		b.DoRightClick = function()
			s.locked = not s.locked or nil
			surface.PlaySound("shitty/tap_depress.wav")
		end
	end

	-------------------------------------------------------------------
	-- next to it: every choice, as photographs
	-------------------------------------------------------------------
	local drawer
	local frame = U(8)
	-- a print: what is on it, its name underneath
	local function Print(self, w, h, key, shot, look, name, on, seed)
		local hot = self:IsHovered()
		if hot and not self.was then surface.PlaySound("ui/buttonrollover.wav") end
		self.was = hot
		self.k = K.To(self.k or 0, hot and 1 or 0, 13)
		self.sel = K.To(self.sel or 0, on and 1 or 0, 13)
		local g = 168 + 46 * self.k + 30 * self.sel
		K.Paper(0, 0, w - U(3), h - U(3), math.min(g, 224), math.min(g, 224) * 0.975, math.min(g, 224) * 0.925, 255, seed, 0.5)
		local s = w - U(3) - frame * 2
		if key then Photos.Draw(key, shot, look, frame, frame + U(3), s, 255, self.k) end
		K.Inset(frame, frame + U(3), s, s, U(8), 80)
		local ty = (frame + U(3) + s + h - U(6)) / 2
		local text = K.Fit(name, "FracAp_Tag", w - U(18))
		if self.sel > 0.01 then K.Stroke(U(6), ty - U(13), w - U(10), U(26), K.Out(self.sel), 150, 30, 26, 255) end
		local v = self.sel
		draw.SimpleText(text, "FracAp_Tag", (w - U(3)) / 2, ty, Color(Lerp(v, INK.r, 240), Lerp(v, INK.g, 234), Lerp(v, INK.b, 224)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		return s
	end
	local function OnScreen(panel, within)
		local _, y = panel:LocalToScreen(0, 0)
		local _, sy = within:LocalToScreen(0, 0)
		return y + panel:GetTall() >= sy and y <= sy + within:GetTall()
	end
	local function Foley() surface.PlaySound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav") end

	Refill = function()
		local keep = IsValid(drawer) and drawer.slot == current and drawer.scroll:GetVBar():GetScroll() or 0
		if IsValid(drawer) then drawer:Remove() end
		local s = current
		local d = vgui.Create("EditablePanel", scr)
		drawer = d
		d.slot = s
		d:SetPos(drawX, topY)
		d:SetSize(drawW, lowY - topY)
		local born = RealTime()
		d.Think = function(self)
			local k = keep > 0 and 1 or Ease((RealTime() - math.max(born, openT + 0.2)) / 0.3)
			self:SetAlpha(255 * k)
			self:SetX(math.floor(drawX - U(24) * (1 - k)))
		end

		local scroll = vgui.Create("DScrollPanel", d)
		d.scroll = scroll
		scroll:SetSize(drawW, d:GetTall())
		K.Bar(scroll)

		if s.kind == "colour" then
			local before
			local mixer = vgui.Create("DColorMixer", d)
			mixer:SetPos(U(4), U(8))
			mixer:SetSize(drawW - U(30), U(280))
			mixer:SetPalette(false)
			mixer:SetAlphaBar(false)
			mixer:SetWangs(true)
			mixer:SetColor(tbl.AColor or color_white)
			local ready
			function mixer:ValueChanged(c)
				if not ready then return end
				-- one drag is one step back
				if not before then before = Snapshot() Remember(before) end
				self.quiet = RealTime()
				tbl.AColor = Color(c.r, c.g, c.b)
			end
			mixer.Think = function(self)
				if before and RealTime() - self.quiet > 0.4 and not input.IsMouseDown(MOUSE_LEFT) then before = nil Settle() end
			end
			timer.Simple(0, function() ready = true end)
			local per = 8
			local cell = math.floor((drawW - U(30)) / per)
			for i, c in ipairs(CLOTH) do
				local b = vgui.Create("DButton", d)
				b:SetText("")
				b:SetSize(cell, cell)
				b:SetPos(U(4) + (i - 1) % per * cell, U(312) + math.floor((i - 1) / per) * cell)
				b.k, b.on = 0, 0
				b.Paint = function(self, w, h)
					local cur = tbl.AColor or color_white
					local hot = self:IsHovered()
					if hot and not self.was then surface.PlaySound("ui/buttonrollover.wav") end
					self.was = hot
					self.k = K.To(self.k, hot and 1 or 0, 14)
					self.on = K.To(self.on, cur.r == c.r and cur.g == c.g and cur.b == c.b and 1 or 0, 14)
					local pop = K.Back((RealTime() - born - i * 0.015) / 0.35)
					if self.on > 0.02 then K.Disc(w / 2, h / 2, w * 0.45 * self.on, 232, 229, 221, 255) end
					K.Disc(w / 2, h / 2, w * (0.34 + 0.05 * self.k) * pop, c.r, c.g, c.b, 255)
					return true
				end
				b.DoClick = function()
					Remember()
					ready = false
					mixer:SetColor(Color(c.r, c.g, c.b))
					tbl.AColor = Color(c.r, c.g, c.b)
					Settle()
					Foley()
					timer.Simple(0, function() ready = true end)
				end
			end
			return
		end

		local opts = s.options()
		local listY = 0
		local tiles = {}
		local grid = vgui.Create("EditablePanel", scroll)
		local tall = tile + U(28)
		local function Lay(q)
			local n = 0
			for _, t in ipairs(tiles) do
				local show = q == "" or string.find(string.lower(t.named), q, 1, true) ~= nil
				t:SetVisible(show)
				if show then
					t:SetPos(n % cols * (tile + gap), U(4) + math.floor(n / cols) * (tall + gap))
					n = n + 1
				end
			end
			grid:SetSize(drawW, math.ceil(n / cols) * (tall + gap) + U(8))
			scroll:GetCanvas():InvalidateLayout()
		end
		-- a long list can be typed through
		if #opts > 12 then
			listY = U(56)
			local find = vgui.Create("DTextEntry", d)
			find:SetPos(0, 0)
			find:SetSize(drawW - U(22), U(40))
			find:SetFont("FracK_Text")
			find:SetDrawLanguageID(false)
			find:SetUpdateOnType(true)
			find.Paint = function(self, w, h)
				surface.SetDrawColor(232, 229, 221, self:HasFocus() and 150 or 46)
				surface.DrawRect(0, h - 2, w, 2)
				if self:GetValue() == "" then
					draw.SimpleText("Search " .. #opts, "FracK_Text", U(4), h / 2, Color(130, 126, 120), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				end
				self:DrawTextEntryText(PALE, Color(150, 40, 36), PALE)
			end
			find.OnValueChange = function(self, v)
				Lay(string.lower(string.Trim(v or "")))
				scroll:GetVBar():SetScroll(0)
			end
		end
		scroll:SetPos(0, listY)
		scroll:SetSize(drawW, d:GetTall() - listY)

		local orig = s.get()
		-- off the photographs: what was worn before is back on
		local trying
		scroll.Think = function(self)
			if trying and not (IsValid(trying) and trying:IsHovered()) then
				trying = nil
				s.set(orig)
			end
		end
		d.OnRemove = function() if trying then s.set(orig) end end
		for i, key in ipairs(opts) do
			local t = vgui.Create("DButton", grid)
			tiles[i] = t
			t:SetText("")
			t:SetSize(tile, tall)
			t.named = NameOf(s, key)
			local about = s.desc and s.desc(key)
			if about then t:SetTooltip(about) end
			local shot = s.shot and s.shot(key) or s.id
			local function Look()
				local look = table.Copy(settled)
				look.AClothes, look.ABodygroups = look.AClothes or {}, look.ABodygroups or {}
				s.wear(look, key)
				return look
			end
			t.Paint = function(self, w, h)
				if not OnScreen(self, scroll) then return true end
				Print(self, w, h, s.id .. "|" .. key .. "|" .. settledKey, shot, Look, self.named, orig == key, i)
				return true
			end
			t.OnCursorEntered = function(self)
				trying = self
				s.set(key)
			end
			t.DoClick = function()
				trying = nil
				s.set(orig)
				if key ~= orig then
					Remember()
					s.set(key)
					-- a face belongs to a person
					if s.id == "model" then tbl.AFacemap = "Default" end
					orig = key
					-- (its own pictures stay as they are: they show the same choices)
					local was = settledKey
					Settle()
					if s.kind == "list" then settledKey = was end
				end
				Foley()
			end
		end
		Lay("")
		if keep > 0 then timer.Simple(0, function() if IsValid(scroll) then scroll:GetVBar():SetScroll(keep) end end) end
	end
	Refill()

	-------------------------------------------------------------------
	-- the name, under the character
	-------------------------------------------------------------------
'@ + (Get-Rows 805 838).Replace('W / 2 - nameW / 2','midX - nameW / 2').Replace('U(640)','math.min(U(640), lookX - drawX - drawW)') + @'

	local hint = vgui.Create("Panel", scr)
	hint:SetSize(U(900), U(26))
	hint:SetPos(midX - U(450), H - U(92))
	hint:SetMouseInputEnabled(false)
	hint.Paint = function(self, w, h)
		draw.SimpleText("Drag to turn, scroll to zoom, right click to step back", "FracK_Small", w / 2, h / 2, Color(118, 115, 109), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	-------------------------------------------------------------------
	-- small sheets that drop down: poses, light, a name for a look
	-------------------------------------------------------------------
	local dropdown
	local prY, bh2 = U(66), U(48)
	local tops = {}
	local function CloseDrop() if IsValid(dropdown) then dropdown:Remove() end dropdown = nil end
	local function OpenDrop(kind, x, y, dw, dh, from)
		local was = IsValid(dropdown) and dropdown.kind
		CloseDrop()
		if was == kind then return end
		local d = vgui.Create("EditablePanel", scr)
		dropdown = d
		d.kind = kind
		d:SetPos(math.Clamp(x, U(20), W - U(72) - dw), y)
		d:SetSize(dw, dh)
		d:SetZPos(500)
		d:SetAlpha(0)
		d:AlphaTo(255, 0.12, 0)
		d.Paint = function(self, w, h)
			K.Sheet(0, 0, w, math.floor(h / 2), 6, 6, 6, 246, 3, false, U(12))
			K.Sheet(0, math.floor(h / 2), w, h - math.floor(h / 2), 6, 6, 6, 246, 8, true, U(12))
		end
		d.Think = function(self)
			-- click anywhere else to close
			if input.IsMouseDown(MOUSE_LEFT) and not self:IsChildHovered() and not self:IsHovered() and not (IsValid(from) and from:IsHovered()) then CloseDrop() end
		end
		return d
	end
	-- a sheet of words, one of them painted
	local function Words(kind, from, list, across, on, click)
		local rowT, dw = U(42), U(across == 1 and 220 or 400)
		local d = OpenDrop(kind, from:GetX(), prY + bh2 + U(8), dw, math.ceil(#list / across) * rowT + U(28), from)
		if not d then return end
		local cw = (dw - U(16)) / across
		for i, name in ipairs(list) do
			local row = vgui.Create("DButton", d)
			row:SetPos(U(8) + (i - 1) % across * cw, U(14) + math.floor((i - 1) / across) * rowT)
			row:SetSize(cw, rowT)
			row:SetText("")
			row.k = 0
			row.Paint = function(self, w, h)
				self.k = K.To(self.k, (self:IsHovered() or on(i)) and 1 or 0, 14)
				K.Painted(name, "FracK_Text", U(18), h / 2, 0, K.Out(self.k), 1, 200)
				return true
			end
			row.OnCursorEntered = function() surface.PlaySound("ui/buttonrollover.wav") end
			row.DoClick = function() surface.PlaySound("shitty/tap_depress.wav") click(i) end
		end
	end

	-------------------------------------------------------------------
	-- right: the looks you saved, pinned up
	-------------------------------------------------------------------
	local FillLooks
	local looks = vgui.Create("DScrollPanel", scr)
	looks:SetPos(lookX, topY + U(40))
	looks:SetSize(lookW + U(16), lowY - topY - U(40))
	K.Bar(looks)
	local head = vgui.Create("Panel", scr)
	head:SetPos(lookX, topY)
	head:SetSize(lookW, U(34))
	head:SetMouseInputEnabled(false)
	head.Paint = function(self, w, h)
		draw.SimpleText(K.Say("ap looks", "Your looks", 0.35), "FracK_Num", 0, h / 2, Color(206, 201, 191), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	local function AskName(from)
		local dw = U(400)
		local d = OpenDrop("save", lookX - dw - U(14), topY + U(40), dw, U(134), from)
		if not d then return end
		local te = vgui.Create("DTextEntry", d)
		te:SetPos(U(16), U(16))
		te:SetSize(dw - U(32), U(46))
		te:SetFont("FracK_Large")
		te:SetDrawLanguageID(false)
		te.Paint = function(self, w, h)
			surface.SetDrawColor(232, 229, 221, self:HasFocus() and 150 or 46)
			surface.DrawRect(0, h - 2, w, 2)
			self:DrawTextEntryText(PALE, Color(150, 40, 36), PALE)
			if self:GetValue() == "" then draw.SimpleText("Call it something", "FracK_Large", U(4), h / 2, Color(120, 116, 110), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
		end
		timer.Simple(0, function() if IsValid(te) then te:RequestFocus() end end)
		local function Save()
			local name = string.Trim((string.gsub(te:GetValue() or "", "[^%w%s_-]", "")))
			if #name < 2 then surface.PlaySound("buttons/button10.wav") return end
			AP.SavePreset(name, tbl)
			surface.PlaySound("buttons/button14.wav")
			CloseDrop()
			state.worn = name
			FillLooks()
		end
		te.OnEnter = Save
		local sv = K.Button(d, { text = "Save", font = "FracK_Sub", click = Save })
		sv:SetPos(U(4), U(74))
	end

	FillLooks = function()
		local at = looks:GetVBar():GetScroll()
		looks:Clear()
		local tall = lookW + U(28)
		local add = vgui.Create("DButton", looks)
		add:SetText("")
		add:SetPos(0, U(4))
		add:SetSize(lookW, U(64))
		add.k = 0
		add.Paint = function(self, w, h)
			local hot = self:IsHovered()
			if hot and not self.was then surface.PlaySound("ui/buttonrollover.wav") end
			self.was = hot
			self.k = K.To(self.k, hot and 1 or 0, 13)
			local k = K.Out(self.k)
			K.Stroke(U(2), U(8), w - U(6), h - U(18), 1, Lerp(k, 58, 221), Lerp(k, 56, 216), Lerp(k, 53, 205), 255)
			local v = Lerp(k, 214, 20)
			draw.SimpleText("Save this", "FracK_Text", w / 2 - U(4), h / 2 - U(1), Color(v, v, v * 0.98), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			return true
		end
		add.DoClick = function(self) surface.PlaySound("shitty/tap_depress.wav") AskName(self) end
		for i, name in ipairs(AP.GetPresetList() or {}) do
			local look = AP.LoadPreset(name)
			if look then
				if look.AColor and not IsColor(look.AColor) then look.AColor = Color(look.AColor.r or 255, look.AColor.g or 255, look.AColor.b or 255) end
				local key = "look|" .. name .. "|" .. util.CRC(util.TableToJSON(look) or "")
				local c = vgui.Create("DButton", looks)
				c:SetText("")
				c:SetPos(0, U(80) + (i - 1) * (tall + U(12)))
				c:SetSize(lookW, tall)
				c.Paint = function(self, w, h)
					if not OnScreen(self, looks) then return true end
					Print(self, w, h, key, "look", function() return look end, name, state.worn == name, i + 40)
					return true
				end
				c.DoClick = function()
					local loaded = AP.LoadPreset(name)
					if not loaded then surface.PlaySound("buttons/button10.wav") return end
					Remember()
					Wear(loaded)
					state.worn = name
					Foley()
				end
				-- a cross in the corner takes it down
				local del = vgui.Create("DButton", c)
				del:SetText("")
				del:SetSize(U(30), U(30))
				del:SetPos(lookW - U(36), U(10))
				del.Paint = function(self, w, h)
					self.k = K.To(self.k or 0, (self:IsHovered() or c:IsHovered()) and 1 or 0, 13)
					if self.k < 0.02 then return true end
					local a, r = 255 * self.k, U(6)
					K.Disc(w / 2, h / 2, U(12), 18, 16, 15, 215 * self.k)
					local hot = self:IsHovered()
					local cr, cg = hot and 220 or 214, hot and 70 or 208
					K.Line(w / 2 - r, h / 2 - r, w / 2 + r, h / 2 + r, U(2.6), cr, cg, cg * 0.95, a)
					K.Line(w / 2 - r, h / 2 + r, w / 2 + r, h / 2 - r, U(2.6), cr, cg, cg * 0.95, a)
					return true
				end
				-- twice, so one slip does not lose a look
				del.DoClick = function(self)
					if (self.sure or 0) < RealTime() then
						self.sure = RealTime() + 2.5
						surface.PlaySound("buttons/button10.wav")
						Notify("Press it again to take '" .. name .. "' down")
						return
					end
					AP.DeletePreset(name)
					surface.PlaySound("buttons/button15.wav")
					FillLooks()
				end
			end
		end
		timer.Simple(0, function() if IsValid(looks) then looks:GetVBar():SetScroll(at) end end)
	end
	FillLooks()

	-------------------------------------------------------------------
	-- the words along the edges
	-------------------------------------------------------------------
	local applied
	local apply = K.Button(scr, { text = function() return applied and RealTime() < applied and "Applied" or "Apply" end, font = "FracK_Head", align = 2, wide = U(260), col = Color(206, 44, 38), click = function()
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
					s.set(#opts > 1 and math.random() < 0.4 and opts[math.random(2, #opts)] or "none")
				elseif #opts > 0 then
					s.set(opts[math.random(#opts)])
				end
			end
			-- a face belongs to a person: start from theirs
			if s.id == "model" then
				for _, o in ipairs(slots) do if o.id == "facemap" and not o.locked then o.set("Default") end end
			end
		end
		Foley()
		Settle()
		Refill()
	end
	local function Undo()
		local last = table.remove(history)
		local look = last and util.JSONToTable(last)
		if look then Wear(look) Foley() end
	end
'@ + "`n" + (Get-Rows 1052 1063) + @'

	-- along the top, right to left
	local tx = W - U(72)
	local function Top(text, click, enabled)
		local b
		b = K.Button(scr, { text = text, font = "FracK_Sub", align = 2, tall = bh2, click = function() click(b) end, enabled = enabled })
		tx = tx - b:GetWide()
		b:SetPos(tx, prY)
		tx = tx - U(4)
		return b
	end
	Top("Light", function(b)
		local names = {}
		for i, l in ipairs(LIGHTS) do names[i] = l[1] end
		Words("light", b, names, 1, function(i) return state.light == i end, SetLight)
	end)
	Top("Poses", function(b)
		local ent = IsValid(viewer) and viewer.Entity
		local avail, names = {}, {}
		for _, p in ipairs(POSES) do
			local q = IsValid(ent) and ent:LookupSequence(p[2]) or -1
			if q and q >= 0 then avail[#avail + 1] = p names[#names + 1] = p[1] end
		end
		Words("poses", b, names, 2, function(i) return (state.pose or "idle_suitcase") == avail[i][2] end, function(i) state.pose = avail[i][2] end)
	end)
	Top("Undo", Undo, function() return #history > 0 end)
	Top("Random", Roll)

	scr.OnReturn = function() CloseDrop() end
end
'@
$out=$head+(Get-Rows 20 54)+$dress+$build1+$undo+"`n"+$view+$paint+$rest
$out=$out.Replace("`r`n","`n").Replace("	local tops = {}`n",""); if($raw.Contains("`r`n")){ $out=$out.Replace("`n","`r`n") }
[IO.File]::WriteAllText($src,$out); ($out -split "`n").Count