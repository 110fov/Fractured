-- Fractured: a thing thrown from the hands (weapon_hands_sh, weapon_hg_coolhands)
-- knocks over the player it flies into; they stumble and fall (hg_stumble.lua).
-- How much it hurts, how far it pushes and how long it stuns comes from its weight and its size
-- (hg.ThrownPropDamage). Light things (a can, a cup) only bounce off and sting. Whoever lies on
-- the floor is hurt too. Thrown bodies have their own code.
--
-- hg_thrown_props 0/1

local cvEnabled = CreateConVar("hg_thrown_props", "1", FCVAR_ARCHIVE, "Thrown props hurt players and knock them over", 0, 1)

local LIFE = 3          -- seconds a throw stays dangerous
local MIN_SPEED = 130
local HEAVY_SPEED = 85  -- what weighs 40 kg and more does not have to be fast
local MIN_MASS = 0.4
local MIN_FORCE = 1400  -- mass * speed: 5 kg at 280, 20 kg at 70 (the speed floor still counts)
local MIN_TOUCH = 150   -- less than MIN_FORCE only hurts a little, it knocks nobody over
local KNOCK_MASS = 3

local thrown = {}

-- how much it hurts, by its weight, its size (radius in units) and its speed. A bat does 25, a
-- sledgehammer 74. The hands push everything about as hard, so light things fly fast and heavy
-- ones slowly: the weight counts more here than the speed.
-- The same weight in a small thing (a brick) hits one spot hard; in a big light one (a cardboard
-- box) it is spread out. Really big things hit two or three parts of the body at once.
-- returns all of it, and over how many parts
function hg.ThrownPropDamage(mass, radius, speed)
	radius = math.max(radius, 2)
	local base = 3 * mass ^ 0.6 * math.min(speed / 350, 2.2) ^ 0.5
	local dense = math.Clamp((mass / (radius / 10) ^ 2 / 6) ^ 0.25, 0.6, 1.4)
	local parts = radius > 30 and 3 or radius > 14 and 2 or 1
	return math.min(base * dense * (1 + 0.25 * (parts - 1)), 75), parts
end

local function Hurt(prop, thrower, body, vel, dmg, parts)
	local dir = vel:GetNormalized()
	local mid, low, high = body:WorldSpaceCenter(), body:WorldSpaceAABB()
	local plow, phigh = prop:WorldSpaceAABB()
	-- the part of the body it can reach
	local z0, z1 = math.max(low.z + 4, plow.z), math.min(high.z - 3, phigh.z)
	if z1 < z0 then z0 = math.Clamp((plow.z + phigh.z) / 2, low.z + 4, math.max(high.z - 3, low.z + 4)) z1 = z0 end
	local at = prop:WorldSpaceCenter()
	-- (what hits them must not stand between the blow and the body)
	local solid = prop:IsSolid()
	if solid then prop:SetNotSolid(true) end
	for i = 1, parts do
		if not IsValid(body) then break end
		local z = parts == 1 and math.Clamp(at.z, z0, z1) or Lerp((i - 1) / (parts - 1), z1, z0)
		local aim = body:IsRagdoll() and body:NearestPoint(at) or Vector(mid.x, mid.y, z)
		local tr = util.TraceLine({ start = aim - dir * 45, endpos = aim + dir * 25, mask = MASK_SHOT, filter = function(e) return e == body end, ignoreworld = true })
		local d = DamageInfo()
		d:SetAttacker(IsValid(thrower) and thrower or prop)
		d:SetInflictor(prop)
		d:SetDamage(dmg / parts)
		d:SetDamageType(DMG_CLUB)
		d:SetDamagePosition((tr.Hit and tr.HitPos or aim) - dir)
		d:SetDamageForce(dir * 150)
		-- blunt: it does not go in, however hard it hits
		PenetrationGlobal, MaxPenLenGlobal = math.Clamp(1.5 + dmg / parts / 14, 1.5, 5), 3
		body:TakeDamageInfo(d)
		PenetrationGlobal, MaxPenLenGlobal = nil, nil
	end
	if solid and IsValid(prop) then prop:SetNotSolid(false) end
end

local function Hit(prop, thrower, body, vel, mass)
	local dir = Vector(vel.x, vel.y, 0)
	if dir:LengthSqr() < 1 then dir = body:GetPos() - prop:GetPos() dir.z = 0 end
	dir:Normalize()

	local speed = vel:Length()
	local radius = prop:BoundingRadius()
	local dmg, parts = hg.ThrownPropDamage(mass, radius, speed)
	local hard = math.Clamp(dmg / 40, 0, 1) -- 0: a can, 1: a fridge

	local pos = prop:WorldSpaceCenter()
	if dmg < 6 then
		sound.Play("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", pos, 65, math.random(100, 112), 0.7)
	else
		sound.Play("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", pos, 70 + 12 * hard, math.random(98, 106) - 18 * hard)
	end

	-- it loses its speed on the body, the heavy ones less of it
	local phys = prop:GetPhysicsObject()
	if IsValid(phys) then phys:SetVelocity(vel * (0.2 + 0.25 * hard)) end
	-- (the bump of the two bodies is not counted a second time: sv_input.lua, "PhysicsCollide")
	prop.lasttouched = prop.lasttouched or {}
	prop.lasttouched[body] = CurTime()

	local ply = body:IsPlayer() and body or nil
	if ply and IsValid(thrower) then ply:SetPhysicsAttacker(thrower, 5) end
	Hurt(prop, thrower, body, vel, dmg, parts)
	if not ply or not IsValid(ply) or not ply:Alive() then return end

	ply:ViewPunch(Angle(math.Rand(-8, -4), math.Rand(-5, 5), math.Rand(-4, 4)) * (0.3 + 1.1 * hard))
	if mass < KNOCK_MASS or mass * speed < MIN_FORCE then return end
	-- a big thing pushes, a small one only hurts
	local push = math.Clamp(hard * (0.7 + math.min(radius, 45) / 75), 0, 1)
	ply:SetVelocity(dir * Lerp(push, 80, 280))
	if IsValid(ply.FakeRagdoll) then return end
	if hg.NoteKnock then hg.NoteKnock(ply, dir, Lerp(push, 25, 90)) end
	hg.LightStunPlayer(ply, Lerp(hard, 0.8, 3))
end

-- called when the hands let go of something
function hg.NoteThrownProp(prop, thrower)
	if not cvEnabled:GetBool() or not IsValid(prop) or prop:IsRagdoll() or prop:IsPlayer() or prop:IsNPC() then return end
	local phys = prop:GetPhysicsObject()
	if not IsValid(phys) or not phys:IsMotionEnabled() or phys:GetMass() < MIN_MASS then return end

	thrown[prop] = {thrower = thrower, time = CurTime(), pos = prop:WorldSpaceCenter()}
end

local function Step(prop, data, now)
	local age = now - data.time
	if age > LIFE or prop:IsPlayerHolding() then return true end

	local phys = prop:GetPhysicsObject()
	if not IsValid(phys) then return true end

	local vel = phys:GetVelocity()
	local speed, mass = vel:Length(), phys:GetMass()
	local pos = prop:WorldSpaceCenter()
	local from = data.pos
	data.pos = pos

	-- the push of the throw only shows in the speed a tick later
	if speed < (mass >= 40 and HEAVY_SPEED or MIN_SPEED) or mass * speed < MIN_TOUCH then return age > 0.15 end

	local size = math.Clamp(prop:BoundingRadius() * 0.5, 4, 16)
	local ignore = data.thrower
	local tr = util.TraceHull({
		start = from,
		endpos = pos + vel * engine.TickInterval() * 1.5,
		mins = Vector(-size, -size, -size),
		maxs = Vector(size, size, size),
		mask = MASK_SHOT_HULL,
		filter = function(ent)
			if ent:IsPlayer() then return ent ~= ignore and ent:Alive() and not IsValid(ent.FakeRagdoll) end
			-- whoever lies on the floor already
			return ent:IsRagdoll() and ent.organism ~= nil and not (IsValid(ignore) and ignore.FakeRagdoll == ent)
		end,
		ignoreworld = true,
	})

	local ply = tr.Entity
	if not IsValid(ply) or not ply:IsPlayer() and not ply:IsRagdoll() then return false end
	-- not through a wall
	if util.TraceLine({start = pos, endpos = ply:WorldSpaceCenter(), mask = MASK_SOLID_BRUSHONLY}).Hit then return false end
	if ply:IsPlayer() and (ply:InVehicle() or ply:HasGodMode() or (ply.IsBerserk and ply:IsBerserk())) then return true end
	if hook.Run("HG_ThrownPropHit", prop, data.thrower, ply) == false then return true end

	Hit(prop, data.thrower, ply, vel, mass)
	return true
end

hook.Add("Think", "hg_thrown_props", function()
	if next(thrown) == nil then return end
	local now = CurTime()
	for prop, data in pairs(thrown) do
		if not IsValid(prop) or Step(prop, data, now) then thrown[prop] = nil end
	end
end)