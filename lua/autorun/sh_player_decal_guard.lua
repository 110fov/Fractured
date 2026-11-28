-- Central guard for surface-style bullet/impact decals. Several weapon bases
-- (including third-party bases) call util.Decal directly instead of going
-- through homigrad_base/sh_bullet.lua, so a single per-weapon fix cannot cover
-- them. If the decal trace resolves to a player/ragdoll, drop it; flesh hits
-- already produce blood effects/wounds.
if not util or not util.Decal then return end

local oldDecal = util.Decal
local oldDecalEx = util.DecalEx
local badNames = {
	impact = true,
	bullet = true,
	shot = true,
	flesh = true,
}

local function IsBody(ent)
	return IsValid(ent) and (ent:IsPlayer() or ent:IsRagdoll() or ent.organism)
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
			if IsBody(tr.Entity) then
				return
			end
		end
	end

	return oldDecal(name, startPos, endPos, filter)
end

-- Some third-party impact effects bypass util.Decal and apply directly to the
-- hit entity. Never let one of those land on a player/ragdoll body.
if oldDecalEx then
	function util.DecalEx(material, ent, origin, normal, ...)
		if IsBody(ent) then return end
		return oldDecalEx(material, ent, origin, normal, ...)
	end
end
