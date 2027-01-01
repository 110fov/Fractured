-- One isolated equipment photograph. Idle menus only draw its cached texture;
-- model fitting, bone setup and attachment creation happen when the loadout changes.
local SIZE, FOV = 1024, 28
local SLOTS = { "sight", "mount", "barrel", "grip", "underbarrel", "magwell" }
local ANCHORS = { sight = { .45, 1 }, mount = { .68, .85 }, barrel = { 1, .3 }, grip = { .52, -.95 }, underbarrel = { .74, -.6 }, magwell = { .4, -.85 } }
local rt, material

local function Texture()
	if not rt then
		rt = GetRenderTargetEx("frac_attachment_preview", SIZE, SIZE, RT_SIZE_LITERAL, MATERIAL_RT_DEPTH_SEPARATE, 12, 0, IMAGE_FORMAT_RGBA8888)
		material = CreateMaterial("frac_attachment_preview_m", "UnlitGeneric", {
			["$basetexture"] = rt:GetName(), ["$translucent"] = 1, ["$vertexalpha"] = 1, ["$vertexcolor"] = 1, ["$ignorez"] = 1,
		})
		material:SetTexture("$basetexture", rt)
	end
end

local function Remove(part)
	if part and IsValid(part.ent) then part.ent:Remove() end
end

local function Model(path, loaded)
	if not isstring(path) or path == "" or path == "models/error.mdl" then return end
	-- Models are created only on open/loadout changes. A fresh check here
	-- avoids a stale negative result from the list menus' validity cache.
	if not loaded and not (util.IsValidModel(path) or file.Exists(path, "GAME")) then return end
	local ent = ClientsideModel(path, RENDERGROUP_OPAQUE)
	if not IsValid(ent) then return end
	ent:SetNoDraw(true)
	ent:DrawShadow(false)
	ent:SetPos(vector_origin)
	ent:SetAngles(angle_zero)
	ent:SetPlaybackRate(0)
	return ent
end

local function WeaponModel(wep)
	local live = wep.GetWM and wep:GetWM()
	local path = IsValid(live) and live:GetModel()
	if isstring(path) and path ~= "" and path ~= "models/error.mdl" then
		return path, wep.FakeBodyGroups, path ~= wep.WorldModel, true
	end
	-- Use this instance's held model before consulting the class registry.
	-- A missing content model must not silently become the old CSS gun.
	if isstring(wep.WorldModelFake) and wep.WorldModelFake ~= "" then
		return wep.WorldModelFake, wep.FakeBodyGroups, true
	end
	return hg.WeaponHandModel(wep:GetClass())
end

local function ForgetMaterials(materials, map)
	if not istable(map) then return end
	for index, value in pairs(map) do
		if istable(value) then ForgetMaterials(materials, value)
		elseif isnumber(index) then materials[index] = nil end
	end
end

-- Retain the skin and body configuration of this particular gun, including
-- random variants. Never borrow the live entity or run its animation callbacks.
local function Appearance(wep, path, groups)
	local live = wep.GetWM and wep:GetWM()
	if not IsValid(live) or live:GetModel() ~= path then return groups, 0, {} end
	local digits, out, mats = "0123456789abcdefghijklmnopqrstuvwxyz", {}, {}
	for i = 0, live:GetNumBodyGroups() - 1 do
		local n = live:GetBodygroup(i)
		out[#out + 1] = string.sub(digits, n + 1, n + 1)
	end
	for i = 0, #live:GetMaterials() - 1 do mats[i] = live:GetSubMaterial(i) end
	-- These overrides belong to the fitted parts, not the gun's skin. Start
	-- them clean so removing a part also restores the original gun material.
	for _, av in pairs(wep.availableAttachments or {}) do
		ForgetMaterials(mats, av.removehuy)
		for _, att in pairs(av) do
			if istable(att) then ForgetMaterials(mats, att[2]) end
		end
	end
	for _, att in pairs(wep:GetNetVar("attachments", {}) or {}) do
		if istable(att) then ForgetMaterials(mats, att[2]) end
	end
	return table.concat(out), live:GetSkin(), mats
end

local function AttachmentPose(pos, ang, slot, att, data, available)
	local av, off = available[slot], Vector()
	if isvector(att[2]) then off:Add(att[2]) end
	local mount = av and av.mount
	if istable(mount) then mount = mount[data.mountType] end
	if isvector(mount) then off:Add(mount) end
	if isvector(data.offset) then off:Add(data.offset) end
	local turn = av and av.mountAngle
	if istable(turn) then turn = turn[data.mountType] end
	return LocalToWorld(off, data[3] + (isangle(turn) and turn or angle_zero), pos, ang)
end

function hg.CreateAttachmentPreview(parent, wep, anchors)
	local panel = vgui.Create("DPanel", parent)
	panel:Dock(FILL)
	panel:SetCursor("sizeall")
	panel.weapon, panel.parts, panel.anchors = wep, {}, anchors or {}
	panel.yaw, panel.pitch, panel.dirty = 12, -8, true
	local path, groups, hideArms, loaded
	if IsValid(wep) then path, groups, hideArms, loaded = WeaponModel(wep) end
	panel.Entity = path and Model(path, loaded)
	if IsValid(panel.Entity) then
		groups, panel.skin, panel.submaterials = Appearance(wep, path, groups)
		panel.Entity:SetSkin(panel.skin)
		panel.Entity:SetModelScale(path == wep.WorldModelFake and (wep.FakeScale or 1) or 1, 0)
		hg.SetupWeaponPreview(panel, path, groups, hideArms, wep.AnimList and wep.AnimList.idle)
	end

	function panel:Refresh()
		if not IsValid(self.weapon) or not IsValid(self.Entity) then return end
		local fitted = self.weapon:GetNetVar("attachments", {}) or {}
		local available = self.weapon.availableAttachments or {}
		local state, key = {}, {}
		for _, slot in ipairs(SLOTS) do
			local att = fitted[slot]
			state[slot] = istable(att) and att[1] and att or available[slot] and available[slot].empty
		end
		-- Some sights bring their own receiver mount.
		local sight = istable(state.sight) and hg.attachments.sight[state.sight[1]]
		local underbarrel = istable(state.underbarrel) and hg.attachments.underbarrel[state.underbarrel[1]]
		local info = sight or underbarrel
		if info and available.mount then state.mount = available.mount[info.mountType] or state.mount end
		for _, slot in ipairs(SLOTS) do
			local att = state[slot]
			key[#key + 1] = slot .. ":" .. tostring(istable(att) and att[1])
		end
		key = table.concat(key, "|")
		if self.key == key then return end
		self.key, self.fitted, self.changed, self.dirty = key, state, true, true
	end

	function panel:Part(key, path, pos, ang, scale, submaterials, seen, bonemerge)
		seen[key] = true
		local part = self.parts[key]
		if part and part.path ~= path then Remove(part) self.parts[key] = nil part = nil end
		if not part then
			local ent = Model(path)
			if not ent then return end
			part = { ent = ent, path = path }
			self.parts[key] = part
		end
		local ent = part.ent
		if bonemerge then
			ent:SetParent(self.Entity)
			ent:AddEffects(EF_BONEMERGE)
			pos, ang, scale = vector_origin, angle_zero, 1
		elseif part.bonemerge then
			ent:RemoveEffects(EF_BONEMERGE)
			ent:SetParent(nil)
		end
		part.bonemerge = bonemerge
		ent:SetModelScale(scale or 1, 0)
		ent:SetPos(pos)
		ent:SetAngles(ang)
		for i = 0, #ent:GetMaterials() - 1 do ent:SetSubMaterial(i, "") end
		for index, mat in pairs(submaterials or {}) do ent:SetSubMaterial(index, mat or "null") end
		ent:SetupBones()
		return part
	end

	function panel:Fit()
		local ent = self.Entity
		if self.geometry then return true end
		-- The shared fit cache measures in model space, so keep the entity at
		-- the origin and orbit the camera instead of moving the gun.
		if hg.WeaponPreviewPreDraw(self, ent) == false then return false end
		local fit = self.previewFit
		if not fit then return false end
		local mins, maxs = fit.mins, fit.maxs
		local size = maxs - mins
		local axis = size.x >= size.y and Vector(1, 0, 0) or Vector(0, 1, 0)
		ent:SetupBones()
		local muzzle = self.weapon.GetMuzzleAtt and self.weapon:GetMuzzleAtt(ent, true)
		if not muzzle then
			local id = ent:LookupAttachment("muzzle")
			muzzle = id > 0 and ent:GetAttachment(id)
		end
		self.muzzlePos = muzzle and Vector(muzzle.Pos) or fit.center + axis * math.max(size.x, size.y) * .5
		self.muzzleAng = muzzle and Angle(muzzle.Ang) or axis:Angle()
		if (self.muzzlePos - fit.center):Dot(axis) < 0 then axis = -axis end
		self.geometry = { center = fit.center, size = size, axis = axis,
			half = math.max(size.x, size.y) * .5, halfZ = size.z * .5, yaw = axis:Cross(vector_up):Angle().y }
		self.changed = true
		return true
	end

	function panel:UpdateParts()
		local ent, weapon = self.Entity, self.weapon
		local seen, available = {}, weapon.availableAttachments or {}
		for i = 0, #ent:GetMaterials() - 1 do ent:SetSubMaterial(i, self.submaterials[i] or "") end
		local geo = self.geometry
		local mins, maxs = Vector(self.previewFit.mins), Vector(self.previewFit.maxs)
		self.localAnchors = {}
		for slot, an in pairs(ANCHORS) do
			self.localAnchors[slot] = geo.center + geo.axis * ((an[1] - .5) * 2 * geo.half) + Vector(0, 0, an[2] * geo.halfZ)
		end
		for _, slot in ipairs(SLOTS) do
			local att = self.fitted[slot]
			local data = istable(att) and hg.attachments[slot] and hg.attachments[slot][att[1]]
			if not data then continue end
			local av = available[slot]
			local hide = att[1] ~= "empty" and av and ((istable(av[att[1]]) and av[att[1]][2]) or (istable(av.removehuy) and av.removehuy[data.mountType] or av.removehuy))
			if not istable(hide) or table.IsEmpty(hide) then hide = istable(att[2]) and att[2] end
			for i, mat in pairs(hide or {}) do
				if isnumber(i) and not istable(mat) then ent:SetSubMaterial(i, mat or "null") end
			end
			if att[1] == "empty" then continue end
			local pos, ang = AttachmentPose(self.muzzlePos, self.muzzleAng, slot, att, data, available)
			self.localAnchors[slot] = pos
			local part = self:Part(slot, data[2], pos, ang, data.fScale or data.modelscale, data[4], seen, data.bBonemerge)
			if part and data.mount then
				local p, a = LocalToWorld(data.mountVec or vector_origin, data.mountAng or angle_zero, pos, ang)
				self:Part(slot .. "_mount", data.mount, p, a, 1, nil, seen)
			end
			if part and data.holomodel and data.addholovec then
				local p, a = LocalToWorld(data.addholovec, data.addholoang or angle_zero, pos, ang)
				self:Part(slot .. "_holo", data.holomodel, p, a, 1.2, nil, seen)
			end
		end
		for key, part in pairs(self.parts) do
			if not seen[key] then Remove(part) self.parts[key] = nil
			else
				local lo, hi = part.ent:GetRenderBounds()
				for i = 0, 7 do
					local p = part.ent:LocalToWorld(Vector(i % 2 == 0 and lo.x or hi.x, math.floor(i / 2) % 2 == 0 and lo.y or hi.y, i < 4 and lo.z or hi.z))
					mins.x, mins.y, mins.z = math.min(mins.x, p.x), math.min(mins.y, p.y), math.min(mins.z, p.z)
					maxs.x, maxs.y, maxs.z = math.max(maxs.x, p.x), math.max(maxs.y, p.y), math.max(maxs.z, p.z)
				end
			end
		end
		self.center, self.extent = (mins + maxs) * .5, maxs - mins
		self.changed = nil
	end

	function panel:Photograph()
		if not IsValid(self.Entity) or not IsValid(self.weapon) then self.dirty = nil return end
		if not self:Fit() then return end
		if self.changed then self:UpdateParts() end
		Texture()
		local w, h = self:GetSize()
		if w <= 0 or h <= 0 then return end
		local scale = SIZE / math.max(w, h)
		local rw, rh = math.max(1, math.floor(w * scale)), math.max(1, math.floor(h * scale))
		local extent, at = self.extent, self.center
		local distance = math.max(extent:Length() * .64, extent.z * w / h) / math.tan(math.rad(FOV / 2))
		local eye = at + Angle(self.pitch, self.geometry.yaw + self.yaw, 0):Forward() * distance
		local turn = (at - eye):Angle()
		render.PushRenderTarget(rt)
		render.OverrideAlphaWriteEnable(true, true)
		render.Clear(0, 0, 0, 0, true, true)
		cam.Start({ type = "3D", origin = eye, angles = turn, fov = FOV,
			x = 0, y = 0, w = rw, h = rh, aspect = rw / rh,
			znear = 1, zfar = distance + extent:Length() * 2 + 100 })
			render.SuppressEngineLighting(true)
			render.SetLightingOrigin(at)
			render.ResetModelLighting(.24, .24, .24)
			render.SetModelLighting(BOX_TOP, 1, .97, .92)
			render.SetModelLighting(BOX_FRONT, .65, .65, .65)
			render.SetModelLighting(BOX_RIGHT, .45, .45, .45)
			render.SetColorModulation(1, 1, 1)
			render.SetBlend(1)
			local ok, err = pcall(function()
				self.Entity:DrawModel()
				for _, part in pairs(self.parts) do part.ent:DrawModel() end
			end)
			render.SetColorModulation(1, 1, 1)
			render.SetBlend(1)
			render.SuppressEngineLighting(false)
		cam.End()
		render.OverrideAlphaWriteEnable(false)
		render.PopRenderTarget()
		self.dirty = nil
		if not ok then ErrorNoHalt("[attachment preview] " .. tostring(err) .. "\n") return end
		self.ready, self.rw, self.rh = true, rw, rh
		-- Project once with exactly the camera/aspect used for the photograph.
		local lens = w / 2 / math.tan(math.rad(FOV / 2))
		for slot, pos in pairs(self.localAnchors) do
			local d = pos - eye
			local deep = math.max(d:Dot(turn:Forward()), 1)
			local a = self.anchors[slot] or {}
			a.x, a.y = math.Clamp(w / 2 + d:Dot(turn:Right()) / deep * lens, 0, w), math.Clamp(h / 2 - d:Dot(turn:Up()) / deep * lens, 0, h)
			self.anchors[slot] = a
		end
		if self.OnPreviewReady then self:OnPreviewReady() end
	end

	function panel:Paint(w, h)
		if not self.ready then return end
		surface.SetMaterial(material)
		surface.SetDrawColor(255, 255, 255, 255)
		surface.DrawTexturedRectUV(0, 0, w, h, 0, 0, self.rw / SIZE, self.rh / SIZE)
	end
	function panel:OnSizeChanged() self.dirty = true end
	function panel:OnMousePressed(code)
		if code ~= MOUSE_LEFT then return end
		self.dragging, self.mx, self.my = true, gui.MousePos()
		self:MouseCapture(true)
	end
	function panel:OnMouseReleased()
		self.dragging = nil
		self:MouseCapture(false)
	end
	function panel:Think()
		if not self.dragging then return end
		local x, y = gui.MousePos()
		if x == self.mx and y == self.my then return end
		self.yaw, self.pitch = self.yaw - (x - self.mx) * .45, math.Clamp(self.pitch + (y - self.my) * .3, -65, 65)
		self.mx, self.my, self.dirty = x, y, true
	end
	function panel:OnRemove()
		hook.Remove("PostRender", "hg_attachment_preview")
		self:MouseCapture(false)
		if IsValid(self.Entity) then self.Entity:Remove() end
		for _, part in pairs(self.parts) do Remove(part) end
	end
	panel:Refresh()
	hook.Add("PostRender", "hg_attachment_preview", function()
		if not IsValid(panel) then hook.Remove("PostRender", "hg_attachment_preview") return end
		if panel.dirty and panel:IsVisible() and RealTime() >= (panel.nextPhoto or 0) then
			panel.nextPhoto = RealTime() + 1 / 30
			panel:Photograph()
		end
	end)
	return panel
end
