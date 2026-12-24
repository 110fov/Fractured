-- Things lying in the way of somebody who is stumbling: props, bodies, people who are
-- already down. The shin catches on it, the feet stay behind and the rest of them goes
-- over the top. Something too tall to go over throws them back instead.
--
-- hg.StumbleTrip.Find(st, time)   what they are about to walk into, or nil
-- hg.StumbleTrip.Fall(st, trip)   how the hips and the back move while they go over it
-- Used by autorun/server/hg_stumble.lua.

hg = hg or {}
hg.StumbleTrip = hg.StumbleTrip or {}
local T = hg.StumbleTrip

T.Low = 6     -- lower than this is stepped over
T.High = 30   -- higher than this can't be fallen over
T.Light = 8   -- kg: a loose thing lighter than this is only kicked away

local cvTrip = CreateConVar("hg_stumble_trip", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "People who stumble fall over props and bodies in their way", 0, 1)

local IsValid, max, min, clamp, sin, cos, rad, rand, pi = IsValid, math.max, math.min, math.Clamp, math.sin, math.cos, math.rad, math.Rand, math.pi
local function Smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- anybody or anything limp on the floor in front of the feet
local function BodyAhead(st, dir, reach)
	local best, gap, top, bone
	for _, ent in ipairs(ents.FindInSphere(Vector(st.X.x, st.X.y, st.floor + 8), reach + 14)) do
		if ent ~= st.rag and ent:IsRagdoll() and ent:IsSolid() and not IsValid(ent:GetParent()) then
			local owner = hg.RagdollOwner and hg.RagdollOwner(ent)
			local up = IsValid(owner) and owner:IsPlayer() and (hg.IsStumbling(owner) or ent.StrangleLocked)
			local hips = ent:GetPhysicsObject()
			if not up and IsValid(hips) and hips:GetPos().z < st.floor + 26 then
				for i = 0, ent:GetPhysicsObjectCount() - 1 do
					local phys = ent:GetPhysicsObjectNum(i)
					if IsValid(phys) then
						local at = phys:GetPos()
						local x, y = at.x - st.X.x, at.y - st.X.y
						local ahead = x * dir.x + y * dir.y
						local beside = math.abs(x * dir.y - y * dir.x)
						local high = at.z - st.floor
						if ahead > 3 and ahead < reach and beside < 9 and high > -4 and high < T.High and (not gap or ahead < gap) then
							best, gap, bone = ent, ahead, phys
							top = high + 4
						end
					end
				end
			end
		end
	end
	if best then return { ent = best, phys = bone, gap = gap, top = max(top, 8), deep = 14, dir = dir, body = true } end
end

local ahead = { mask = MASK_SOLID, mins = Vector(-4, -4, 0), maxs = Vector(4, 4, 10) }
local function PropAhead(st, dir, reach)
	local ground = hg.BodyDrive.Ground
	ahead.filter = ground
	ahead.start = Vector(st.X.x, st.X.y, st.floor + T.Low)
	ahead.endpos = ahead.start + dir * reach
	local tr = util.TraceHull(ahead)
	if not tr.Hit or tr.StartSolid or tr.HitNormal.z > 0.5 then return end
	local ent = tr.Entity
	-- of the map only its models count: kerbs, stairs and walls are not in this
	if tr.HitWorld or not IsValid(ent) then
		if tr.HitTexture ~= "**studio**" then return end
		ent = nil
	elseif string.sub(ent:GetModel() or "*", 1, 1) == "*" or string.find(ent:GetClass(), "door", 1, true) then
		return
	end

	local gap = tr.Fraction * reach + 4
	local over = ahead.start + dir * (gap + 3)
	local down = util.TraceLine({ start = Vector(over.x, over.y, st.floor + 80), endpos = Vector(over.x, over.y, st.floor), mask = MASK_SOLID, filter = ground })
	local top = down.StartSolid and 80 or down.HitPos.z - st.floor
	if top < T.Low then return end
	-- how far it goes on
	local far = ahead.start + dir * (gap + 60)
	local back = util.TraceLine({ start = far, endpos = over, mask = MASK_SOLID, filter = ground })
	local deep = back.StartSolid and 60 or back.Hit and back.Entity == tr.Entity and (back.HitPos - over):Length2D() + 3 or 8
	local phys = ent and ent:GetPhysicsObject()
	return { ent = ent, phys = IsValid(phys) and phys or nil, gap = gap, top = top, deep = deep, dir = dir, at = tr.HitPos, tall = top > T.High }
end

function T.Find(st, time)
	if time < (st.nextTrip or 0) or time - st.startTime < 0.12 or st.teeter or not cvTrip:GetBool() then return end
	st.nextTrip = time + 0.04
	local v = st.V:Length()
	if v < 22 then return end
	local dir = st.V / v
	local reach = 12 + v * 0.06

	local trip = BodyAhead(st, dir, reach) or PropAhead(st, dir, reach)
	if not trip then return end
	trip.speed = v
	-- going carefully they see it and lift the foot over, if it is low enough
	if (st.haste or 0) < -0.35 and not trip.tall and trip.top < 16 and math.random() < 0.6 then
		st.nextTrip = time + 0.6
		return
	end
	-- leaning on a wardrobe is no fall, running into one is
	if trip.tall and v < 85 then return end

	local phys = trip.phys
	local loose = phys and phys:IsMotionEnabled()
	if loose and not trip.body then
		local mass = phys:GetMass()
		if trip.at then phys:ApplyForceOffset(dir * (min(mass, 60) * v * 0.5), trip.at) end
		if mass < T.Light and trip.top < 16 then
			st.nextTrip = time + 0.25
			trip.ent:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 55, math.random(105, 118), 0.4)
			return
		end
	elseif loose then
		phys:AddVelocity(dir * (v * 0.3))
	end
	return trip
end

-- the same as StumbleMoves.Falls: for u = 0..1 the hips above the floor, degrees
-- tipped over, how far the hips travelled
function T.Fall(st, trip)
	local f = trip.dir:Dot(st.front)
	local over = trip.gap + min(trip.deep, 34) * 0.5 + 9
	local clear = trip.top + 7
	-- held over it until they are past, and only then down behind it
	local function Hips(u, h, z0) return max(h, min(clear, z0) * (1 - Smooth((u - 0.7) / 0.3)), 7) end
	local quick = clamp((trip.speed - 60) / 120, 0, 1)

	if f < -0.35 then
		-- the calves catch: sits down over it, the back goes on and the legs come up
		return "tripback", function(u, z0)
			local deg = -14 * sin(pi * clamp(u / 0.4, 0, 1)) + 88 * Smooth((u - 0.2) / 0.8)
			return Hips(u, Lerp(Smooth(u / 0.62), z0, 7), z0), deg, over * Smooth((u - 0.04) / 0.8)
		end, rand(0.95, 1.2) - 0.25 * quick
	end
	-- the shin catches: a moment on the toes with the arms out, then over it
	return f > 0.35 and "trip" or "tripside", function(u, z0)
		local deg = 9 * sin(pi * clamp(u / 0.5, 0, 1)) + 84 * u ^ 1.75
		return Hips(u, z0 * cos(rad(min(deg, 90))), z0), deg, over * Smooth((u - 0.06) / 0.78)
	end, rand(0.92, 1.18) - 0.28 * quick
end

-- how high a foot is on its way over. first: the one that did not catch
function T.Lift(trip, name, u, first)
	local back = name == "tripback"
	local high = trip.top + (back and 13 or 4)
	local from = (back and 0.3 or 0.34) + (first and 0 or 0.12)
	return high * Smooth((u - from) / 0.3) * (1 - Smooth((u - 0.84) / 0.16))
end