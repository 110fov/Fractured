-- Late-loaded guard for bullets fired through the engine (including weapons and
-- NPCs that never touch util.Decal). Returning effects = false from the bullet
-- callback keeps the hit/damage but suppresses the engine's impact decals,
-- which otherwise paint black bullet holes onto player and ragdoll bodies.

if not SERVER then return end

local function IsBody(ent)
	return IsValid(ent) and (ent:IsPlayer() or ent:IsRagdoll() or ent.organism)
end

-- Re-wrap the decal helpers here as well. This file loads after most weapon
-- code, so a third-party wrapper that replaced util.Decal after the older
-- autorun guard cannot bypass the body check.
if util.Decal then
	local oldDecal = util.Decal
	function util.Decal(name, startPos, endPos, filter)
		if isstring(name) and not string.find(string.lower(name), "blood", 1, true)
			and isvector(startPos) and isvector(endPos) then
			local tr = util.TraceLine({
				start = startPos,
				endpos = endPos,
				filter = filter,
				mask = MASK_SHOT,
			})
			if IsBody(tr.Entity) then return end
		end
		return oldDecal(name, startPos, endPos, filter)
	end
end

if util.DecalEx then
	local oldDecalEx = util.DecalEx
	function util.DecalEx(material, ent, origin, normal, ...)
		if IsBody(ent) then return end
		return oldDecalEx(material, ent, origin, normal, ...)
	end
end

hook.Add("EntityFireBullets", "HG_BulletImpactDecalGuard", function(ent, data)
	if not data then return end

	local oldCallback = data.Callback
	data.Callback = function(attacker, tr, dmgInfo)
		local ret = oldCallback and oldCallback(attacker, tr, dmgInfo) or nil

		local hit = tr and tr.Entity
		if IsBody(hit) then
			-- Belt-and-braces: some engine/impact paths still stamp a decal
			-- before the callback result is applied. Strip body decals shortly
			-- after the hit; blood for these bodies is particle/world based.
			timer.Simple(0.1, function()
				if IsValid(hit) and hit.RemoveAllDecals then
					pcall(hit.RemoveAllDecals, hit)
				end
			end)

			if istable(ret) then
				ret.effects = false
				return ret
			end
			return { effects = false, damage = true }
		end

		return ret
	end
end)
