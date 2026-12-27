-- Spawns the visible IED box for the normal IED and the Better IED.
-- Shitty IED passes canAttach = false and keeps the old loose box.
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

function hg.SpawnIEDBomb(owner, tr, canAttach)
	local bomb = ents.Create("prop_physics")
	bomb:SetModel(BOX_MODEL)
	bomb:SetModelScale(BOX_SCALE)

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

	bomb.IEDAttached = attach
	return bomb
end
