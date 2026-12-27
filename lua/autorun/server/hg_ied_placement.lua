-- Spawns the visible IED box for the normal IED and the Better IED.
-- Shitty IED passes canAttach = false: only for the floor.
-- wep: whose bomb it is, for the model and the place the hands put it (homigrad/sh_ied.lua)
hg = hg or {}

local BOX_MODEL = "models/props_junk/cardboard_jox004a.mdl"
local BOX_SCALE = 0.4

-- Static geometry: the world or a brush entity with no physics object to move.
local function IsStaticHit(tr)
	if not tr or not tr.Hit then return false end
	if tr.HitWorld then return true end
	local ent = tr.Entity
	return not IsValid(ent) or not IsValid(ent:GetPhysicsObject())
end

local function Wire(bomb)
	local w = ents.Create("prop_dynamic")
	if not IsValid(w) then return end
	w:SetModel(hg.IED.WIRE)
	w:SetPos(bomb:GetPos())
	w:SetAngles(bomb:GetAngles())
	w:SetParent(bomb)
	w:Spawn()
	w:SetSolid(SOLID_NONE)
	bomb:DeleteOnRemove(w)
end

function hg.SpawnIEDBomb(owner, tr, canAttach, wep)
	local K = IsValid(wep) and hg.IED and hg.IED.Kind(wep)
	local job = K and wep.iedGo
	local bomb = ents.Create("prop_physics")
	bomb:SetModel(K and K.model or BOX_MODEL)
	if not K or K.scale ~= 1 then bomb:SetModelScale(K and K.scale or BOX_SCALE) end
	if job then
		-- right where the hands have put it
		bomb:SetPos(job.pos)
		bomb:SetAngles(job.ang)
		bomb:Spawn()
		bomb:Activate()
		bomb:SetPos(job.pos)
		bomb:SetAngles(job.ang)
		local phys = bomb:GetPhysicsObject()
		if IsValid(phys) then
			phys:SetMass(20)
			if job.attach then phys:EnableMotion(false) else phys:SetVelocity(vector_origin) end
		end
		if K.wrap then Wire(bomb) end
		bomb.IEDAttached = job.attach
		return bomb
	end
	if K then canAttach = canAttach and K.scale ~= 1 end -- (the way it is stood up below is the box's)

	local normal = (tr and tr.HitNormal) or vector_up
	local attach = canAttach and IsStaticHit(tr) and math.abs(normal.z) < 0.7 and normal:LengthSqr() > 0.5

	local attachPos, attachAng
	if attach then
		-- Stand the box flat against the wall, turned a little so it doesn't look stamped on.
		local mins = bomb:GetModelBounds()
		attachAng = normal:Angle()
		attachAng:RotateAroundAxis(normal, math.Rand(-18, 18))
		attachPos = tr.HitPos + normal * (-mins.x * BOX_SCALE + 0.25)
		bomb:SetAngles(attachAng)
		bomb:SetPos(attachPos)
	else
		bomb:SetPos((tr and tr.HitPos or vector_origin) + normal * 4)
	end

	bomb:Spawn()
	bomb:Activate()

	local phys = bomb:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetMass(20)
		if attach then
			-- re-apply after the physics object exists, then pin it in place
			bomb:SetPos(attachPos)
			bomb:SetAngles(attachAng)
			phys:EnableMotion(false)
		end
	end

	if K and K.wrap then Wire(bomb) end
	bomb.IEDAttached = attach
	return bomb
end
