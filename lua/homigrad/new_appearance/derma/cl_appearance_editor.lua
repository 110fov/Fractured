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
-- the light they stand in: { name, top, front, right, left, back, ambient }
local LIGHTS = {
	{ "Lamp", Color(255, 250, 240), Color(150, 148, 144), Color(110, 106, 100), Color(50, 50, 54), Color(120, 120, 120), Color(38, 38, 38) },
	{ "Daylight", Color(255, 255, 255), Color(235, 235, 235), Color(190, 192, 196), Color(180, 184, 190), Color(150, 150, 150), Color(95, 98, 104) },
	{ "Night", Color(58, 70, 98), Color(34, 42, 62), Color(82, 98, 140), Color(16, 20, 30), Color(90, 104, 140), Color(14, 16, 24) },
	{ "Fire", Color(130, 66, 28), Color(160, 78, 30), Color(255, 140, 52), Color(52, 22, 10), Color(190, 90, 36), Color(26, 14, 9) },
}
-- cloth colours that look worn in rather than neon
local CLOTH = { Color(28, 28, 30), Color(84, 84, 86), Color(176, 172, 164), Color(236, 232, 222), Color(110, 26, 24), Color(158, 74, 34), Color(176, 140, 62), Color(78, 88, 48),
	Color(40, 74, 54), Color(48, 92, 102), Color(38, 56, 98), Color(74, 50, 92), Color(132, 70, 92), Color(92, 66, 46), Color(142, 116, 86), Color(60, 68, 78) }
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

local function WearAccessories(ent, list, colors)
	ent.PredictedAccessories = list
	ent.hgClothColors = colors or {}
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
	robe = { 34, 78, 28 }, body = { 50, 36, 28 }, back = { 50, 36, 152 }, gloves = { 38, 17, 60, "ValveBiped.Bip01_R_Hand" }, jacket = { 49, 31, 14 }, pants = { 22, 44, 14 }, boots = { 5, 19, 32 },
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
	hg.Cloth.Ready(look.AAttachments, look.AColors)
	if hg.Face and hg.Face.Figure then hg.Face.Figure(ent, look.AAttachments or {}) end
	ent:InvalidateBoneCache()
	ent:SetupBones()

	-- stood in the middle of the picture, wherever the pose puts them
	local at = Vector(0, 0, shot[1])
	local mid = ent:LookupBone(shot[1] > 55 and "ValveBiped.Bip01_Head1" or shot[1] > 40 and "ValveBiped.Bip01_Spine2" or "ValveBiped.Bip01_Pelvis")
	local mm = mid and ent:GetBoneMatrix(mid)
	if mm then at.x, at.y = mm:GetTranslation().x, mm:GetTranslation().y end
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
			WearAccessories(ent, look.AAttachments, look.AColors)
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
			id = id, label = label, focus = focus, kind = "acc", idx = idx,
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
				return a and a.shot or id == "body" and a and a.placement == "spine" and "back" or id
			end,
			wear = function(look, k) look.AAttachments = { k } end,
		}
	end
	local function ClothSlot(id, label, key, focus)
		return {
			id = id, label = label, focus = focus, kind = "list", key = key,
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

	-- the colour drawer is about the clothes, or about one of the things worn with them: a hat,
	-- a mask, a scarf, the cloth or the pattern of a keffiyeh (sh_cloth.lua).
	-- A part is { what, its name, its colour, what it is on }; without a colour it is as it was made
	local Dye = {}
	function Dye.Parts()
		local out, on = {}, {}
		for _, key in ipairs(tbl.AAttachments) do
			for _, part in ipairs(hg.Cloth.PartsOf(key)) do
				if not on[part] then
					on[part] = true
					local label = AccName(key)
					for _, p in ipairs(hg.Cloth.Parts) do if p[1] == part then label = p[2] end end
					out[#out + 1] = { part, label, tbl.AColors and tbl.AColors[part] or hg.Cloth.Default[part], key }
				end
			end
		end
		return out
	end
	function Dye.Of(part)
		if not part then return tbl.AColor or color_white end
		return hg.Cloth.Color(tbl.AColors and tbl.AColors[part] or hg.Cloth.Default[part] or 0xFFFFFF)
	end
	function Dye.Get() return Dye.Of(state.dye) end
	function Dye.Set(c)
		if not state.dye then tbl.AColor = Color(c.r, c.g, c.b) return end
		tbl.AColors = tbl.AColors or {}
		tbl.AColors[state.dye] = hg.Cloth.Number(c)
	end
	function Dye.Clear() if tbl.AColors and state.dye then tbl.AColors[state.dye] = nil end end
	function Dye.Own() return state.dye and tbl.AColors and tbl.AColors[state.dye] ~= nil end
	-- where to look while it is coloured
	function Dye.Focus(key)
		local a = hg.Accessories[key]
		local place = a and a.placement
		return a and a.shot == "robe" and "All" or (place == "torso" or place == "spine") and "Torso" or "Face"
	end
	-- one colour; one that was never chosen is an empty ring
	function Dye.Dot(x, y, r, n)
		if n then
			local c = hg.Cloth.Color(n)
			K.Disc(x, y, r, c.r, c.g, c.b, 255)
		else
			K.Disc(x, y, r, 150, 146, 139, 255)
			K.Disc(x, y, r * 0.68, 30, 28, 27, 255)
		end
	end
	function Dye.Key()
		local out = {}
		for part, n in SortedPairs(tbl.AColors or {}) do out[#out + 1] = part .. "=" .. tostring(n) end
		return table.concat(out, ",")
	end

	-- the look as it was last settled on: trying something on does not count, so the
	-- photographs are not all taken again for it
	local settled, settledKey
	local function Settle()
		settled = table.Copy(tbl)
		local c = tbl.AColor or color_white
		settledKey = table.concat({ tostring(tbl.AModel), tostring(tbl.AFacemap), tostring(tbl.AClothes.main), tostring(tbl.AClothes.pants), tostring(tbl.AClothes.boots), tostring(tbl.ABodygroups.HANDS), c.r, c.g, c.b, Dye.Key() }, "|")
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
	viewer:SetFOV(36)	state.light = math.Clamp(cookie.GetNumber("frac_appearance_light", 1), 1, #LIGHTS)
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
		state.worn = nil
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
		Settle()
		if Refill then Refill() end
	end

	-- from one pose into the next: the old one is kept, every bone to the one it hangs on, and
	-- turned into the new one bit by bit (the winners of Beatdown do the same, cl_beatdown.lua)
	local TURN = 0.45
	local function Hangs(e, i, all)
		local p = e:GetBoneParent(i)
		return p and p >= 0 and all[p] or nil
	end
	local function Root(e)
		local m = Matrix()
		m:SetTranslation(e:GetPos())
		m:SetAngles(e:GetAngles())
		return m
	end
	local function KeepPose(e)
		local all, old, root = {}, {}, Root(e)
		for i = 0, e:GetBoneCount() - 1 do all[i] = e:GetBoneMatrix(i) end
		for i, m in pairs(all) do
			local up = Matrix(Hangs(e, i, all) or root)
			if up:Invert() then old[i] = up * m end
		end
		return next(old) and old or nil
	end
	-- (while the bones are built, not after: what they wear has them built once more for itself)
	local function TurnPose(e)
		local old, k = e.fracOld, e.fracTurn
		if not old or not k then return end
		local was, now, root = {}, {}, Root(e)
		for i = 0, e:GetBoneCount() - 1 do was[i] = e:GetBoneMatrix(i) end
		for i = 0, e:GetBoneCount() - 1 do
			local m, o = was[i], old[i]
			local inv = m and Matrix(Hangs(e, i, was) or root)
			if m and o and inv:Invert() then
				local l = inv * m
				local f, u = LerpVector(k, o:GetForward(), l:GetForward()), LerpVector(k, o:GetUp(), l:GetUp())
				local r = Matrix()
				r:SetTranslation(LerpVector(k, o:GetTranslation(), l:GetTranslation()))
				r:SetAngles(f:AngleEx(u))
				r:SetScale(l:GetScale())
				m = (Hangs(e, i, now) or root) * r
			end
			now[i] = m
		end
		for i, m in pairs(now) do e:SetBoneMatrix(i, m) end
	end

	local shown -- what the figure wears right now (further down)
	local cam = { z = FOCUS.All.z, dist = FOCUS.All.dist }
	function viewer:Think()
		-- a new round clears the map, and the figure with it: stand there again
		local gone = not IsValid(self.Entity) and ModelData(shown)
		if gone then self:SetModel(gone.mdl) end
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
		-- before the figure is turned: the pose is kept as it stood in the last picture
		local seq = ent:LookupSequence(state.pose or "idle_suitcase")
		if not seq or seq < 0 then seq = ent:LookupSequence("idle_suitcase") end
		-- a movement that does not run round by itself starts again while it is coming to rest
		local len = ent:SequenceDuration(seq)
		local again = ent.fracPoseSeq == seq and ent.fracOnce and len > 1 and ent:GetCycle() >= 1 - 0.3 / len
		if ent.fracPoseSeq ~= seq or again then
			if ent.fracPoseSeq then
				ent.fracOld, ent.fracOldAt = KeepPose(ent), RealTime()
			else
				ent:AddCallback("BuildBonePositions", TurnPose)
			end
			local info = ent:GetSequenceInfo(seq)
			ent.fracOnce = info and bit.band(info.flags, 1) == 0 -- STUDIO_LOOPING
			ent.fracPoseSeq = seq
			ent:ResetSequence(seq)
			ent:SetCycle(0)
			ent.fracLastAnim = RealTime()
		end
		if ent.fracOld then
			local k = (RealTime() - ent.fracOldAt) / TURN
			if k < 1 then ent.fracTurn = K.InOut(k) else ent.fracOld = nil end
		end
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
		-- taunts and moving poses play and loop; still poses just hold
		local now = RealTime()
		local dt = math.min(now - (ent.fracLastAnim or now), 0.1)
		ent.fracLastAnim = now
		ent:FrameAdvance(dt)
		if ent:GetCycle() >= 0.99 and not (ent.fracOnce and len > 1) then ent:SetCycle(0) end
		ent.GetPlayerColor = OwnColor
		self.StepFx()
		if not Dress(ent, shown) then
			local want = ModelData(shown)
			if want then self:SetModel(want.mdl) end
		end
		if hg.Face and hg.Face.Figure then hg.Face.Figure(ent, shown.AAttachments or {}) end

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
	-- scroll to zoom (on top of whatever part is being changed)
	function viewer:OnMouseWheeled(delta)
		state.zoomT = math.Clamp((state.zoomT or 1) - delta * 0.1, 0.35, 1.5)
		return true
	end
	function viewer:OnMousePressed(code)
		if code == MOUSE_RIGHT then state.focus, state.zoomT = "All", 1 return end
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

	-------------------------------------------------------------------
	-- putting things on and taking them off: `shown` is what the figure really wears.
	-- When a part of the look changes, that part of the picture loses its signal, the
	-- old thing breaks up in it and the new one comes back out of it
	-------------------------------------------------------------------
	local FX_LEN, FX_SWAP = 0.72, 0.26
	shown = table.Copy(tbl)
	local fx = {}
	local function Read(look, s)
		if s.idx then return look.AAttachments and look.AAttachments[s.idx] or "none" end
		if s.key then return look.AClothes and look.AClothes[s.key] or "normal" end
		if s.id == "gloves" then return look.ABodygroups and look.ABodygroups.HANDS or "None" end
		if s.id == "facemap" then return look.AFacemap or "Default" end
		return look.AModel
	end
	local function Write(look, s, v)
		if s.idx then
			for i = 1, s.idx - 1 do if look.AAttachments[i] == nil then look.AAttachments[i] = "none" end end
			look.AAttachments[s.idx] = v
		elseif s.key then look.AClothes[s.key] = v
		elseif s.id == "gloves" then look.ABodygroups.HANDS = v
		elseif s.id == "facemap" then look.AFacemap = v
		else look.AModel = v end
	end
	local function StepFx()
		local now = RealTime()
		shown.AColor, shown.AColors = tbl.AColor, tbl.AColors
		local n = 0
		for _, s in ipairs(slots) do
			if s.kind ~= "colour" then
				local want, f = Read(tbl, s), fx[s.id]
				if want ~= (f and f.to or Read(shown, s)) then
					if f and not f.done then
						f.to = want -- it had not changed over yet
					else
						f = { from = Read(shown, s), to = want, at = now + n * 0.045, seed = math.random(1, 60) }
						fx[s.id] = f
						s.twang = f.at + FX_SWAP
						n = n + 1
					end
				end
				if f then
					if not f.done and now >= f.at + FX_SWAP then
						f.done = true
						Write(shown, s, f.to)
					end
					if now > f.at + FX_LEN then fx[s.id] = nil end
				end
			end
		end
	end
	-- how badly it is broken, 0..1
	local function FxBad(f)
		local t = RealTime() - f.at
		if t <= 0 then return 0 end
		if t < FX_SWAP then return K.Out(t / FX_SWAP) end
		return 1 - K.InOut((t - FX_SWAP) / (FX_LEN - FX_SWAP))
	end

	-- where each part sits: bones, how far it reaches (units), and the way out of the bone
	local PLACE = {
		model = { { "ValveBiped.Bip01_Spine" }, 21, 40, Vector(0, 0, -3) },
		facemap = { { "ValveBiped.Bip01_Head1" }, 7, 7, Vector(0, 0, 2.5) },
		hat = { { "ValveBiped.Bip01_Head1" }, 9, 7, Vector(0, 0, 6) },
		face = { { "ValveBiped.Bip01_Head1" }, 7, 5, Vector(0, 0, 3) },
		face2 = { { "ValveBiped.Bip01_Head1" }, 7, 5, Vector(0, 0, 1.5) },
		body = { { "ValveBiped.Bip01_Spine2" }, 13, 14, Vector(0, 0, 1) },
		jacket = { { "ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_R_UpperArm" }, 17, 19, Vector(0, 0, -2) },
		gloves = { { "ValveBiped.Bip01_L_Hand", "ValveBiped.Bip01_R_Hand" }, 6, 7, Vector(0, 0, -2) },
		pants = { { "ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_R_Calf" }, 13, 19, Vector(0, 0, 6) },
		boots = { { "ValveBiped.Bip01_L_Foot", "ValveBiped.Bip01_R_Foot" }, 10, 6, Vector(0, 0, 0) },
	}
	-- a bone in the figure's picture, and how many pixels a unit is there
	local function BoneAt(name, up, w, h)
		local ent = viewer.Entity
		local b = IsValid(ent) and ent:LookupBone(name)
		local m = b and ent:GetBoneMatrix(b)
		if not m or not state.camPos then return end
		local pos = m:GetTranslation() + up
		local x, y = Project(pos, w, h)
		if not x then return end
		local z = (pos - state.camPos):Dot(state.camAng:Forward())
		return x, y, (w / 2) / math.tan(math.rad(viewer:GetFOV()) / 2) / z
	end

	-- the picture behind it slips in strips, two of them drag their colours along
	local slipMat = CreateMaterial("frac_ap_slip", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$ignorez"] = 1, ["$vertexcolor"] = 1 })
	local slipAdd = CreateMaterial("frac_ap_slip_add", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$ignorez"] = 1, ["$vertexcolor"] = 1, ["$additive"] = 1 })
	local function Slip(x, y, w, h, bad, seed)
		x, y, w, h = math.floor(x), math.floor(y), math.floor(w), math.floor(h)
		if w < 4 or h < 4 or bad <= 0.02 then return end
		local sx, sy = viewer:LocalToScreen(x, y)
		local SW, SH = ScrW(), ScrH()
		local step = math.floor(RealTime() * 22) + seed * 7
		local n = math.Clamp(math.floor(h / U(13)), 5, 22)
		local top = 0
		for i = 1, n do
			local bottom = i == n and h or math.floor(h * (i + (K.Hash(step, i + 11) - 0.5) * 0.7) / n)
			local sh = bottom - top
			if sh > 0 and K.Hash(step, i) < bad * 0.85 then
				local off = math.floor((K.Hash(step, i + 31) - 0.5) * w * 0.75 * bad)
				local u0, v0, u1, v1 = sx / SW, (sy + top) / SH, (sx + w) / SW, (sy + bottom) / SH
				surface.SetMaterial(slipMat)
				local v = 255 * (1 - 0.35 * K.Hash(step, i + 91))
				surface.SetDrawColor(v, v, v, 255)
				surface.DrawTexturedRectUV(x + off, y + top, w, sh, u0, v0, u1, v1)
				if i % 3 == step % 3 then
					surface.SetMaterial(slipAdd)
					if i % 2 == 0 then surface.SetDrawColor(170 * bad, 34 * bad, 26 * bad, 255) else surface.SetDrawColor(30 * bad, 90 * bad, 150 * bad, 255) end
					surface.DrawTexturedRectUV(x + off + U(14) * (i % 2 == 0 and 1 or -1), y + top, w, sh, u0, v0, u1, v1)
				end
			end
			top = bottom
		end
		draw.NoTexture()
		K.Glitch(x, y, w, h, bad * 0.8)
	end
	local function DrawFx(w, h)
		if not next(fx) then return end
		local copied
		for _, s in ipairs(slots) do
			local f, p = fx[s.id], PLACE[s.id]
			local bad = f and p and FxBad(f) or 0
			if bad > 0.02 then
				if not copied then copied = true render.UpdateScreenEffectTexture() end
				local two = s.id == "gloves"
				local mx, my, mk, c = 0, 0, 0, 0
				for _, bone in ipairs(p[1]) do
					local x, y, k = BoneAt(bone, p[4], w, h)
					if x then
						if two then Slip(x - p[2] * k, y - p[3] * k, p[2] * 2 * k, p[3] * 2 * k, bad, f.seed) end
						mx, my, mk, c = mx + x, my + y, mk + k, c + 1
					end
				end
				if c > 0 and not two then
					mx, my, mk = mx / c, my / c, mk / c
					Slip(mx - p[2] * mk, my - p[3] * mk, p[2] * 2 * mk, p[3] * 2 * mk, bad, f.seed)
				end
			end
		end
	end

	-- a hat that is on its way in or out: only the strips that have found their place
	local function WearFx(ent, s, f)
		local t = RealTime() - f.at
		local name = f.done and f.to or f.from
		local data = name ~= "none" and hg.Accessories and hg.Accessories[name]
		if not data or not DrawAccesories then return end
		local there = f.done and math.Clamp((t - FX_SWAP) / (FX_LEN - FX_SWAP) * 1.25, 0, 1) or 1 - math.Clamp(t / FX_SWAP, 0, 1)
		if there <= 0 then return end
		local p, w, h = PLACE[s.id], viewer:GetSize()
		local _, y, k = BoneAt(p[1][1], p[4], w, h)
		if there >= 1 or not y then DrawAccesories(ent, ent, name, data, false, true) return end
		local _, sy = viewer:LocalToScreen(0, 0)
		local y0, tall, n = sy + y - p[3] * k * 1.4, p[3] * k * 2.8, 7
		local step = math.floor(RealTime() * 18) + f.seed
		for i = 0, n - 1 do
			if K.Hash(step, i + 5) < there then
				render.SetScissorRect(0, math.floor(y0 + tall * i / n), ScrW(), math.floor(y0 + tall * (i + 1) / n), true)
				DrawAccesories(ent, ent, name, data, false, true)
			end
		end
		local x0 = viewer:LocalToScreen(0, 0)
		render.SetScissorRect(x0, sy, x0 + w, sy + h, true)
	end
	local worn = {}
	function viewer:PostDrawModel(ent)
		local list = shown.AAttachments
		for i = 1, #worn do worn[i] = nil end
		for i, name in ipairs(list) do worn[i] = name end
		for _, s in ipairs(slots) do if s.idx and fx[s.id] and worn[s.idx] then worn[s.idx] = "none" end end
		WearAccessories(ent, worn, shown.AColors)
		ent.PredictedAccessories = list
		for _, s in ipairs(slots) do if s.idx and fx[s.id] then WearFx(ent, s, fx[s.id]) end end
	end
	viewer.StepFx = StepFx
	-- the lamp above them and the pool it leaves on the floor
	local basePaint = viewer.Paint
	function viewer:Paint(w, h)
		local l = LIGHTS[state.light]
		local old = DisableClipping(true)
		K.Glow(w / 2, h * 0.38, w * 0.75, h * 0.62, l[2].r, l[2].g, l[2].b, 34)
		-- the wall behind them: how tall they are, in feet, as in a line-up. It is
		-- in the same space as the model, so it comes along when you zoom in
		local rise = Ease((RealTime() - openT - 0.2) / 0.7)
		for i = 0, 8 do
			local z = 36 + i * 6
			local _, y = Project(Vector(-26, 0, z), w, h)
			if y and y > U(96) and y < h * 0.96 then
				local foot = z % 12 == 0
				local half = w * (foot and 0.74 or 0.62) * rise
				local th = math.max(1, U(foot and 2 or 1))
				local a = (foot and 44 or 20) * rise
				K.Grad("l", w / 2, y, half, th, 236, 230, 216, a)
				K.Grad("r", w / 2 - half, y, half, th, 236, 230, 216, a)
				if foot then
					local text = (z / 12) .. " ft"
					draw.SimpleText(text, "FracK_Sub", w / 2 - w * 0.47, y - U(4), Color(236, 230, 216, 74 * rise), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
					draw.SimpleText(text, "FracK_Sub", w / 2 + w * 0.47, y - U(4), Color(236, 230, 216, 74 * rise), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
				end
			end
		end
		K.Glow(w / 2, h * 0.93, w * 0.42, h * 0.05, l[2].r, l[2].g, l[2].b, 70)
		K.Glow(w / 2, h * 0.93, w * 0.14, h * 0.014, 0, 0, 0, 220)
		DisableClipping(old)
		basePaint(self, w, h)
		DrawFx(w, h)
		-- close up the legs go into the dark instead of being cut off
		local near = math.Clamp((150 - cam.dist) / 30, 0, 1)
		if near > 0 then
			K.Grad("d", 0, h - U(150), w, U(150), 20, 20, 20, 255 * near)
			K.Grad("d", 0, h - U(60), w, U(60), 20, 20, 20, 255 * near)
		end
	end

	-------------------------------------------------------------------
	-- left: the parts, one under the other
	-------------------------------------------------------------------
	local current = slots[3]
	local rowH = math.min(math.floor((lowY - topY) / #slots), U(66))

	-------------------------------------------------------------------
	-- red string, as on a pin board: from each part in the list to where it sits on you.
	-- It hangs behind the photographs and follows you as you turn
	-------------------------------------------------------------------
	local strings = vgui.Create("Panel", scr)
	strings:SetSize(W, H)
	strings:SetPos(0, 0)
	strings:SetMouseInputEnabled(false)
	-- the end nearest to the list, so it never runs across the body
	local function Tied(s)
		local p = PLACE[s.id]
		local w, h = viewer:GetSize()
		local bx, by, bk
		for _, bone in ipairs(p[1]) do
			local x, y, k = BoneAt(bone, p[4], w, h)
			if x and (not bx or x < bx) then bx, by, bk = x, y, k end
		end
		if not bx then return end
		local side = s.id == "hat" and 3.5 or s.id == "body" and 5 or s.id == "pants" and 2.5 or s.id == "jacket" and 1 or (s.id == "face" or s.id == "face2" or s.id == "facemap") and 3 or 0
		local see = math.Clamp((h * 0.95 - by) / U(40), 0, 1) * math.Clamp((by + U(20)) / U(40), 0, 1) * math.Clamp(bx / U(40), 0, 1)
		return viewer:GetX() + bx - side * bk, viewer:GetY() + by, see
	end
	strings.Paint = function(self, w, h)
		local now, dt = RealTime(), math.min(RealFrameTime(), 0.1)
		for i, s in ipairs(slots) do
			if s.kind ~= "colour" and s.id ~= "model" then
				local value = Read(tbl, s)
				local bare = value == "none" or value == "None"
				local want = not bare and now > openT + 0.45 + i * 0.07
				local st = s.str
				if not st then st = { k = 0, a = 0, lit = 0 } s.str = st end
				st.k = math.Approach(st.k, want and 1 or 0, dt * (want and 1.7 or 2.8))
				if st.k > 0 then
					local tx, ty, see = Tied(s)
					if tx then
						st.x, st.y = K.To(st.x or tx, tx, 18), K.To(st.y or ty, ty, 18)
						st.a = K.To(st.a, see, 9)
						st.lit = K.To(st.lit, (current == s or (s.hovK or 0) > 0.4) and 1 or 0, 10)
					end
					if st.x and st.a > 0.01 then
						local e = K.InOut(st.k)
						if st.k >= 1 then st.land = st.land or now else st.land = nil end
						local x0, y0 = listX + listW + U(7), topY + (i - 1) * rowH + rowH * 0.42
						local dx, dy = st.x - x0, st.y - y0
						local len = math.sqrt(dx * dx + dy * dy)
						-- plucked when what it holds changes
						local since = now - math.max(s.twang or 0, st.land or 0)
						local pluck = since > 0 and since < 1.2 and math.sin(since * 38) * math.exp(-since * 5) * U(13) or 0
						local sag = len * 0.035 * (1 + (1 - e) * 2) + pluck
						local a = st.a * (0.5 + 0.5 * st.lit)
						local th = Lerp(st.lit, U(1.7), U(2.7))
						local px, py = x0, y0
						local n = 18
						for j = 1, n do
							local t = j / n * e
							local x, y = x0 + dx * t, y0 + dy * t + sag * 4 * t * (1 - t)
							K.Line(px + U(2), py + U(4), x + U(2), y + U(4), th * 1.3, 0, 0, 0, 105 * a)
							K.Line(px, py, x, y, th, Lerp(st.lit, 142, 190), Lerp(st.lit, 26, 34), Lerp(st.lit, 23, 29), 255 * a)
							px, py = x, y
						end
						K.Disc(x0 + U(1), y0 + U(2), U(5), 0, 0, 0, 120 * a)
						K.Disc(x0, y0, U(4.5), 168, 30, 26, 255 * a)
						K.Disc(x0 - U(1), y0 - U(1), U(1.5), 240, 170, 160, 200 * a)
						if st.land then
							local r = U(5) * (1 + 1.2 * (1 - K.Out((now - st.land) / 0.25)))
							K.Disc(st.x + U(1), st.y + U(3), r, 0, 0, 0, 130 * a)
							K.Disc(st.x, st.y, r, 184, 34, 29, 255 * a)
							K.Disc(st.x - r * 0.28, st.y - r * 0.3, r * 0.34, 246, 186, 176, 210 * a)
						end
					end
				end
			end
		end
		draw.NoTexture()
	end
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
			s.hovK = self.k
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
				-- (and those of what is worn over them)
				local parts = Dye.Parts()
				for j, p in ipairs(parts) do
					Dye.Dot(x + U(21) + j * U(20), h * 0.78, U(8), p[3])
				end
				if s.locked then draw.SimpleText("kept", "FracK_Small", x + U(38) + #parts * U(20), h * 0.78, Color(200, 92, 84), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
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
			-- which colour: only asked when something is worn with the clothes
			local parts, high = Dye.Parts(), 0
			local there
			for _, p in ipairs(parts) do if p[1] == state.dye then there = true end end
			if not there then state.dye = nil end
			if #parts > 0 then
				local across = math.min(#parts + 1, cols)
				local bw = math.floor((drawW - U(30)) / across)
				high = U(8) + math.ceil((#parts + 1) / across) * U(42)
				for i = 0, #parts do
					local part, label = i > 0 and parts[i][1] or nil, i > 0 and parts[i][2] or "Clothes"
					local b = vgui.Create("DButton", d)
					b:SetText("")
					b:SetPos(U(4) + i % across * bw, U(4) + math.floor(i / across) * U(42))
					b:SetSize(bw, U(38))
					b.k, b.on = 0, 0
					b.Paint = function(self, w, h)
						local hot = self:IsHovered()
						if hot and not self.was then surface.PlaySound("ui/buttonrollover.wav") end
						self.was = hot
						self.k = K.To(self.k, hot and 1 or 0, 14)
						self.on = K.To(self.on, state.dye == part and 1 or 0, 13)
						local k = K.Out(math.max(self.k * 0.999, self.on))
						K.Stroke(0, U(4), w - U(6), h - U(8), k, 221, 216, 205, 255)
						Dye.Dot(U(16), h / 2, U(6), not part and hg.Cloth.Number(Dye.Of()) or tbl.AColors and tbl.AColors[part] or hg.Cloth.Default[part])
						local v = Lerp(k, 205, 18)
						draw.SimpleText(K.Say("ap dye" .. (part or ""), K.Fit(label, "FracK_Small", w - U(38)), 0.05 + i * 0.05), "FracK_Small", U(28), h / 2, Color(v, v, v * 0.98), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
						return true
					end
					b.DoClick = function()
						surface.PlaySound("shitty/tap_depress.wav")
						state.dye = part
						state.focus = part and Dye.Focus(parts[i][4]) or "Torso"
						Settle()
						Refill()
					end
				end
			end
			local mixer = vgui.Create("DColorMixer", d)
			mixer:SetPos(U(4), U(8) + high)
			mixer:SetSize(drawW - U(30), U(280))
			mixer:SetPalette(false)
			mixer:SetAlphaBar(false)
			mixer:SetWangs(true)
			mixer:SetColor(Dye.Get())
			for _, id in ipairs({ "txtR", "txtG", "txtB" }) do
				if IsValid(mixer[id]) then mixer[id]:SetTextColor(PALE) mixer[id]:SetFont("FracK_Small") end
			end
			local ready
			function mixer:ValueChanged(c)
				if not ready then return end
				-- one drag is one step back
				if not before then before = Snapshot() Remember(before) end
				self.quiet = RealTime()
				Dye.Set(c)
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
				b:SetPos(U(4) + (i - 1) % per * cell, U(312) + high + math.floor((i - 1) / per) * cell)
				b.k, b.on = 0, 0
				b.Paint = function(self, w, h)
					local cur = Dye.Get()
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
					Dye.Set(c)
					Settle()
					Foley()
					timer.Simple(0, function() ready = true end)
				end
			end
			-- no colour at all: the way it was made
			if state.dye then
				local b = vgui.Create("DButton", d)
				b:SetText("")
				b:SetPos(U(4), U(320) + high + math.ceil(#CLOTH / per) * cell)
				b:SetSize(drawW - U(30), U(38))
				b.k, b.on = 0, 0
				b.Paint = function(self, w, h)
					local hot = self:IsHovered()
					if hot and not self.was then surface.PlaySound("ui/buttonrollover.wav") end
					self.was = hot
					self.k = K.To(self.k, hot and 1 or 0, 14)
					self.on = K.To(self.on, Dye.Own() and 0 or 1, 13)
					local k = K.Out(math.max(self.k * 0.999, self.on))
					K.Stroke(0, U(4), U(150), h - U(8), k, 221, 216, 205, 255)
					Dye.Dot(U(16), h / 2, U(6), hg.Cloth.Default[state.dye])
					local v = Lerp(k, 205, 18)
					draw.SimpleText(K.Say("ap made", "As it was made", 0.2), "FracK_Small", U(28), h / 2, Color(v, v, v * 0.98), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					return true
				end
				b.DoClick = function()
					if not Dye.Own() then return end
					Remember()
					ready = false
					Dye.Clear()
					mixer:SetColor(Dye.Get())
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
	local nameW = math.min(U(640), lookX - drawX - drawW)
	local nameY = H - U(205)
	entry = vgui.Create("DTextEntry", scr)
	entry:SetSize(nameW, U(90))
	entry:SetPos(midX - nameW / 2, nameY)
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
				-- a pattern has to show on its cloth: one light, one dark
				local light, dark = { 3, 4, 15 }, { 1, 5, 7, 8, 9, 11, 12, 14 }
				local a, b = CLOTH[light[math.random(#light)]], CLOTH[dark[math.random(#dark)]]
				if math.random() < 0.3 then a, b = b, a end
				tbl.AColors = { keffiyeh = hg.Cloth.Number(a), pattern = hg.Cloth.Number(b), qamis = hg.Cloth.Number(CLOTH[math.random(#CLOTH)]) }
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
	local POSES = {
		{ "Idle", "idle_suitcase" }, { "Relaxed", "idle_all_01" },
		{ "Stand", "pose_standing_01" }, { "Stand II", "pose_standing_02" },
		{ "Stand III", "pose_standing_03" }, { "Stand IV", "pose_standing_04" },
		{ "Crouch", "pose_ducking_01" }, { "Crouch II", "pose_ducking_02" },
		{ "Gman", "menu_gman" }, { "Combine", "menu_combine" },
		{ "Walk", "menu_walk" },
		-- (the plain names, "taunt_dance", are only a layer that fades in and out over nothing: at both
		-- ends of them the figure stood there with its arms out. These are the whole movement)
		{ "Salute", "gesture_salute_original" },
		{ "Cheer", "taunt_cheer_base" }, { "Laugh", "taunt_laugh_base" },
		{ "Muscle", "taunt_muscle_base" }, { "Dance", "taunt_dance_base" },
		{ "Robot", "taunt_robot_base" }, { "Persistence", "taunt_persistence_base" },
		{ "Zombie", "taunt_zombie_original" }, { "Bow", "gesture_bow_original" },
	}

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
