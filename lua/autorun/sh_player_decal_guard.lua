-- Central guard for surface-style bullet/impact decals. Several weapon bases
-- (including third-party bases) call util.Decal directly instead of going
-- through homigrad_base/sh_bullet.lua, so a single per-weapon fix cannot cover
-- them. If the decal trace resolves to a player/ragdoll, drop it; flesh hits
-- already produce blood effects/wounds.
if not util or not util.Decal then return end

local oldDecal = util.Decal
local oldDecalEx = util.DecalEx
-- unwrapped engine DecalEx, for the deliberate bullet wound decals on bodies
-- (homigrad_base/sh_bullet.lua). Kept across lua refreshes.
util.HG_EngineDecalEx = util.HG_EngineDecalEx or util.HG_RawDecalEx or oldDecalEx
-- decals/z_blood* is a world material. On a body the engine draws the one it names as
-- $modelmaterial, and that one comes with the content addon: for somebody who has not got it
-- a world material ended up on a model, which can crash the game. Bodies are given the model
-- material itself, and nothing at all where it is missing.
if util.HG_EngineDecalEx then
	local onBody = {}
	function util.HG_RawDecalEx(material, ent, ...)
		if IsValid(ent) and not ent:IsWorld() and material and material.GetName then
			local name = string.lower(material:GetName())
			local safe = onBody[name]
			if safe == nil then
				local n = string.match(name, "^decals/z_blood(%d+)$")
				safe = material
				if n then
					safe = Material("decals/model_z_blood" .. n)
					if not safe or safe:IsError() or not string.find(string.lower(safe:GetShader()), "vertexlit", 1, true) then safe = false end
				end
				onBody[name] = safe
			end
			if not safe then return end
			material = safe
		end
		return util.HG_EngineDecalEx(material, ent, ...)
	end
end

local badNames = {
	impact = true,
	bullet = true,
	shot = true,
	flesh = true,
	-- Blood decals on a player/ragdoll model can hit the model-decal path and
	-- crash the engine on some models. Keep blood on the world; the wound,
	-- particles and pool still render on the body.
	blood = true,
	arterial = true,
}

local function IsBody(ent)
	return IsValid(ent) and (ent:IsPlayer() or ent:IsRagdoll() or ent.organism)
end

local function IsLivingPlayer(ent)
	return IsValid(ent) and ent:IsPlayer() and ent:Alive()
end

-- The engine's "Impact" effect picks its hole from the surface it is told about, not
-- from what it hits: armour plates and bodies whose model has no flesh surface got
-- concrete/metal bullet holes on the skin and clothes. It cannot be asked to leave the
-- decal out, so for a body only its flesh sound is played. The wound, the blood and the
-- armour sparks come from their own code. Survives a lua refresh without stacking.
if util.Effect and not util.HG_ImpactGuarded then
	util.HG_ImpactGuarded = true

	local oldEffect = util.Effect
	local nextSound = setmetatable({}, { __mode = "k" })

	function util.Effect(name, data, ...)
		if name == "Impact" and data then
			local ent = data:GetEntity()

			if IsBody(ent) then
				-- one sound for all the pellets of a shot
				local now = CurTime()
				if (nextSound[ent] or 0) <= now then
					nextSound[ent] = now + 0.03
					sound.Play("Flesh.BulletImpact", data:GetOrigin())
				end

				return
			end
		end

		return oldEffect(name, data, ...)
	end
end

function util.Decal(name, startPos, endPos, filter)
	if isstring(name) then
		local lower = string.lower(name)
		local suspicious = false
		for token in pairs(badNames) do
			if string.find(lower, token, 1, true) then
				suspicious = true
				break
			end
		end

		if suspicious then
			local tr = util.TraceLine({
				start = startPos,
				endpos = endPos,
				filter = filter,
				mask = MASK_SHOT,
			})

			local blood = string.find(lower, "blood", 1, true) ~= nil
				or string.find(lower, "arterial", 1, true) ~= nil

			-- Do not stamp bullet/impact decals on top of a ZCBlood pool.
			if CLIENT and not blood and ZCBlood and ZCBlood.IsInPool
				and isvector(startPos) and isvector(endPos) then
				if ZCBlood.IsInPool((startPos + endPos) * 0.5) then return end
			end

			-- util.Decal is the lightmapped world path and must never land on a body.
			if IsBody(tr.Entity) then
				return
			elseif blood and IsValid(tr.Entity) and not tr.Entity:IsWorld() then
				-- Never put a lightmapped world-decal material on a prop/gib
				-- model. The engine's model-decal path can crash on these.
				return
			end

			-- The engine looks with another mask than this: the box around somebody who
			-- stands there stops it, and a spot meant for the floor became a stretched
			-- rectangle on their clothes. It has to look past them.
			for _ = 1, 3 do
				local box = util.TraceLine({ start = startPos, endpos = endPos, filter = filter, mask = MASK_SOLID })
				if not IsBody(box.Entity) then break end
				local list = { box.Entity }
				if istable(filter) then table.Add(list, filter) elseif IsValid(filter) then list[2] = filter end
				filter = list
			end
		end
	end

	return oldDecal(name, startPos, endPos, filter)
end

-- Some third-party impact effects bypass util.Decal and apply directly to the
-- hit entity. Never let one of those land on a player/ragdoll body.
if oldDecalEx then
	function util.DecalEx(material, ent, origin, normal, ...)
		-- Burn marks (lua/homigrad/burn) are meant to sit on bodies. They have a proper
		-- VertexLitGeneric $modelmaterial, so they are safe on the model-decal path.
		local burnName = material
		if material and material.GetName then burnName = material:GetName() end
		if isstring(burnName) and string.find(string.lower(burnName), "decals/hgburn/", 1, true) then
			return oldDecalEx(material, ent, origin, normal, ...)
		end

		if IsBody(ent) then return end

		if IsValid(ent) and not ent:IsWorld() then
			local matName = material
			if material and material.GetName then
				matName = material:GetName()
			end
			if isstring(matName) then
				local lower = string.lower(matName)
				if string.find(lower, "blood", 1, true) or string.find(lower, "arterial", 1, true) then
					return
				end
			end
		end

		return oldDecalEx(material, ent, origin, normal, ...)
	end
end
