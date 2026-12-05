
if SERVER then
    util.AddNetworkString("bloody_decal_1")
    util.AddNetworkString("hg_body_blood")

    return
end

-- Blood decals painted onto weapon / arm models.
--
-- The old implementation replaced a sub-material with a dynamic material that
-- used a render target as its $detail texture. Two things made the whole
-- model render flat white after a hit:
--   * GetRenderTargetEx was called with CREATERENDERTARGETFLAGS_HDR and
--     MATERIAL_RT_DEPTH_SHARED on an ARGB8888 target. On setups where that
--     combination fails, the returned target is white, and a white $detail
--     (blend mode 2) paints the entire model white.
--   * the material names and render-target names were reused / grown on every
--     hit, eventually colliding with a stale or failed material.
-- The rewrite uses a plain LDR target with no depth, stable names per
-- entity/material, validates every texture and skips the hands/sleeves that
-- are baked into the TFA melee models.

function ClearDecalToEnt(ent)
	if not IsValid(ent) then return end
	if ent.decalshuy then
		-- restore only the submaterials we painted, SetSubMaterial() with no
		-- index would also wipe skin/skin-group submaterials
		for id, old in pairs(ent.decalshuy) do
			ent:SetSubMaterial(id - 1, old or "")
		end

		ent.decalshuy = nil
	end
end

-- Materials that belong to the hands/arms baked into the weapon model. They
-- are meant to be invisible; painting blood on them only makes them visible.
local HIDDEN_SUBMATS = {
	["studio"] = true,
	["sleeves"] = true,
	["hands_color"] = true,
	["arms"] = true,
	["hands"] = true,
	-- flashlight attachments on the dropped w_ models (missing w_ textures)
	["w_item_maglite_d"] = true,
	["w_item_maglite_on_d"] = true,
}

local function IsHiddenHandMaterial(name)
	if not name then return false end
	local file = string.lower(name)
	file = string.match(file, "([^/\\]+)$") or file
	file = string.gsub(file, "%.vmt$", "")
	return HIDDEN_SUBMATS[file] == true
end

-- Real blood textures. `decals/decalsplash` is a WHITE water splash (it uses
-- decals/extinguish1) - using it painted the weapon white. `decals/blood1`
-- only exists as a .vtf with no .vmt. effects/blooddrop is stock HL2 blood.
local BLOOD_TEXTURES = {
	"effects/blooddrop",
	"effects/bloodstream",
	"zbattle/blood",
	"effects/blood_core",
}

local function GetValidBloodTexture()
	for _, name in ipairs(BLOOD_TEXTURES) do
		local m = Material(name)
		if m and not m:IsError() then return m end
	end
end

local matRepl = GetValidBloodTexture()

-- Paints a blood splash into the target's sub-material `id`.
-- `entIndex` is the weapon's entity index for clientside models (they are -1).
-- `allowHidden` is used for player/ragdoll bodies: material names like
-- "sleeves" are hidden hands on weapon models, but real clothing on a body.
function AddDecalToEnt(ent, id, entIndex, tex, clear, x, y, rot, size, alpha, allowHidden)
	if not IsValid(ent) then return end

	local materials = ent:GetMaterials()
	if not materials or not materials[id] then return end

	local submaterial = ent:GetSubMaterial(id - 1)
	if submaterial == "" then submaterial = materials[id] end
	if not submaterial then return end

	-- never paint the hidden hands/arms/sleeves of weapon models
	if not allowHidden and (IsHiddenHandMaterial(submaterial) or IsHiddenHandMaterial(materials[id])) then return end

	local source = Material(submaterial)
	if not source or source:IsError() then return end

	local basetexture = source:GetTexture("$basetexture")
	if not basetexture then return end

	local blood = tex or matRepl
	if not blood or blood:IsError() then return end

	ent.decalshuy = ent.decalshuy or {}
	local firstTime = not ent.decalshuy[id]

	local splashSize = size or 512
	local key = "hg_blood_" .. tostring(entIndex or ent:EntIndex()) .. "_" .. tostring(id)

	-- stable material and render target names: the old code appended the
	-- previous dynamic material's name on every hit and eventually collided
	local mat = CreateMaterial(key, source:GetShader(), {})
	mat:SetTexture("$basetexture", basetexture)

	-- Keep the model's own lighting/vertex-colour behaviour. Player models
	-- also use phong/lightwarp keys; losing those changes the whole body shade
	-- even when the base texture is correct.
	local kvs = source:GetKeyValues() or {}
	local function HasKey(key) return kvs[key] ~= nil end
	local function Copy(key, kind)
		local forced = key == "$model" or key == "$vertexcolor"
			or key == "$vertexalpha" or key == "$bumpmap"
		if not forced and not HasKey(key) then return end
		local getter = source["Get" .. kind]
		local setter = mat["Set" .. kind]
		if not isfunction(getter) or not isfunction(setter) then return end
		local ok, value = pcall(getter, source, key)
		if ok and value ~= nil then pcall(setter, mat, key, value) end
	end

	for _, key in ipairs({
		"$model", "$vertexcolor", "$vertexalpha", "$halflambert",
		"$nocull", "$alphatest", "$translucent", "$phong", "$ignorez",
	}) do
		Copy(key, "Int")
	end
	for _, key in ipairs({ "$phongexponent", "$phongboost", "$alpha" }) do
		Copy(key, "Float")
	end
	for _, key in ipairs({ "$color", "$color2", "$phongtint" }) do
		Copy(key, "Vector")
	end
	for _, key in ipairs({ "$bumpmap", "$phongexponenttexture", "$lightwarptexture", "$envmap" }) do
		Copy(key, "Texture")
	end

	local rt = GetRenderTargetEx(
		"hg_blood_rt_" .. key,
		splashSize, splashSize,
		RT_SIZE_OFFSCREEN,
		MATERIAL_RT_DEPTH_NONE,
		0, 0,
		IMAGE_FORMAT_ARGB8888
	)

	-- a failed target is exactly what turned the model white; skip the decal
	if not rt or (rt.IsError and rt:IsError()) then return end

	render.PushRenderTarget(rt)

	if clear or firstTime then
		-- White, not transparent black: the detail pass multiplies, so a
		-- black background multiplied the whole model to black. White keeps
		-- the original texture and only the blood pixels darken it.
		render.Clear(255, 255, 255, 255, true)
	end

	local px = x or math.random(0, splashSize)
	local py = y or math.random(0, splashSize)
	local r = rot or math.Rand(-180, 180)
	local scale = math.Clamp(math.random(), 0.5, 1)

	cam.Start2D()
		surface.SetDrawColor(255, 255, 255, alpha or math.random(100, 255))
		surface.SetMaterial(blood)
		surface.DrawTexturedRectRotated(px, py, splashSize * scale, splashSize * scale, r)
	cam.End2D()

	render.PopRenderTarget()

	mat:SetTexture("$detail", rt)
	mat:SetFloat("$detailscale", 1)
	mat:SetFloat("$detailblendfactor", 1)
	mat:SetInt("$detailblendmode", 0) -- multiply; white background leaves the base texture untouched

	-- remember the real original only once; later hits would otherwise save
	-- our own dynamic material and restore it instead of the model material
	if not ent.decalshuy[id] then
		ent.decalshuy[id] = ent:GetSubMaterial(id - 1)
	end

	ent:SetSubMaterial(id - 1, "!" .. mat:GetName())
end

function AddDecalToEnt2(ent, entIndex, tex, clear, x, y, rot, size, alpha, allowHidden) -- adds to all submats
	if not IsValid(ent) then return end
	for id in ipairs(ent:GetMaterials() or {}) do
		AddDecalToEnt(ent, id, entIndex, tex, clear, x, y, rot, size, alpha, allowHidden)
	end
end

net.Receive("bloody_decal_1", function()
	-- Model-material weapon decals are disabled: they turned melee weapons
	-- into black silhouettes. Consume the old message without painting.
	net.ReadEntity()
end)

-- Body-material blood decals are DISABLED, and must stay that way. The
-- render-target detail material is painted from a net.Receive, outside the
-- render pipeline, and turned player/ragdoll sub-materials (including the
-- head) black on death; the corpse kept those black materials because the
-- clear hooks only covered the player entity. Body blood is instead shown by
-- the ZCBlood particle decals that land on the body surface and the floor
-- pools, which do not touch entity materials.
--
-- Painted sub-materials are still cleaned up below so any body painted by an
-- older build is restored on respawn/death, including the fake ragdoll the
-- painter actually used.
hook.Add("Player Spawn", "hg_body_blood_clear", function(ply)
	if not IsValid(ply) then return end
	ClearDecalToEnt(ply)
	for _, key in ipairs({ "FakeRagdoll", "OldRagdoll", "FakeRagdollOld" }) do
		local mdl = ply[key]
		if IsValid(mdl) then ClearDecalToEnt(mdl) end
	end
end)

hook.Add("PlayerDeath", "hg_body_blood_clear", function(ply)
	if not IsValid(ply) then return end
	ClearDecalToEnt(ply)
	for _, key in ipairs({ "FakeRagdoll", "OldRagdoll", "FakeRagdollOld" }) do
		local mdl = ply[key]
		if IsValid(mdl) then ClearDecalToEnt(mdl) end
	end
end)

-- Model-material weapon decals are disabled, but weapons painted earlier in
-- this session can still be black. Restore their original materials.
timer.Create("hg_clear_weapon_blood", 1, 0, function()
	for _, ply in ipairs(player.GetAll()) do
		for _, wep in ipairs(ply:GetWeapons()) do
			for _, key in ipairs({ "worldModel", "worldModel2", "NPCworldModel" }) do
				local mdl = wep[key]
				if IsValid(mdl) and mdl.decalshuy then
					ClearDecalToEnt(mdl)
				end
			end
		end
	end
end)
