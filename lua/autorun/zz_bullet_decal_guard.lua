-- Late-loaded guard for bullets fired through the engine (including weapons and
-- NPCs that never touch util.Decal). Returning effects = false from the bullet
-- callback keeps the hit/damage but suppresses the engine's impact decals,
-- which otherwise paint black bullet holes onto player and ragdoll bodies.

if not SERVER then return end

util.AddNetworkString("HG_BloodPoolPos")

-- Client-side ZCBlood pools are particles, so the engine cannot tell a bullet
-- it is shooting into blood. Clients report pool positions; world bullet
-- decals inside those pools are suppressed instead of leaving black holes in
-- the blood.
local bloodPools = {}

net.Receive("HG_BloodPoolPos", function(len, ply)
	if len < 16 then return end
	local pos = net.ReadVector()
	local size = net.ReadFloat()
	if not isvector(pos) or not isnumber(size) then return end
	size = math.Clamp(size, 1, 64)
	if #bloodPools >= 500 then table.remove(bloodPools, 1) end
	bloodPools[#bloodPools + 1] = {
		pos = pos,
		radius = size + 16,
		expire = CurTime() + 320,
	}
end)

local function NearBloodPool(pos)
	if not isvector(pos) then return false end

	local now = CurTime()
	for i = #bloodPools, 1, -1 do
		local pool = bloodPools[i]
		if pool.expire <= now then
			table.remove(bloodPools, i)
		elseif pos:DistToSqr(pool.pos) <= pool.radius * pool.radius then
			return true
		end
	end

	return false
end

hook.Add("PostCleanupMap", "HG_ClearBloodPoolDecalGuard", function()
	bloodPools = {}
end)

hook.Add("ShutDown", "HG_ClearBloodPoolDecalGuard", function()
	bloodPools = {}
end)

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
			if NearBloodPool((startPos + endPos) * 0.5) then return end
		end
		return oldDecal(name, startPos, endPos, filter)
	end
end

if util.DecalEx then
	local oldDecalEx = util.DecalEx
	function util.DecalEx(material, ent, origin, normal, ...)
		if IsBody(ent) then return end

		if isvector(origin) and NearBloodPool(origin) then
			local matName = material
			if material and material.GetName then matName = material:GetName() end
			local isBlood = isstring(matName) and string.find(string.lower(matName), "blood", 1, true) ~= nil
			if not isBlood then return end
		end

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
			-- after the hit.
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

		-- A bullet that lands in a ZCBlood pool should splash blood, not leave
		-- a black impact decal sitting on top of the pool.
		if tr and isvector(tr.HitPos) and NearBloodPool(tr.HitPos) then
			if istable(ret) then
				ret.effects = false
				return ret
			end
			return { effects = false, damage = true }
		end

		return ret
	end
end)
