-- Fractured: a thing thrown from the hands (weapon_hands_sh, weapon_hg_coolhands)
-- knocks over the player it flies into; they stumble and fall (hg_stumble.lua).
-- Light things (a can, a cup) only bounce off. Thrown bodies have their own code.
--
-- hg_thrown_props 0/1

local cvEnabled = CreateConVar("hg_thrown_props", "1", FCVAR_ARCHIVE, "Thrown props knock players over", 0, 1)

local LIFE = 3          -- seconds a throw stays dangerous
local MIN_SPEED = 130
local MIN_MASS = 3
local MIN_FORCE = 1400  -- mass * speed: 5 kg at 280, 20 kg at 70 (the speed floor still counts)

local thrown = {}

local function Hit(prop, thrower, ply, vel, mass)
	local dir = Vector(vel.x, vel.y, 0)
	if dir:LengthSqr() < 1 then dir = ply:GetPos() - prop:GetPos() dir.z = 0 end
	dir:Normalize()

	local force = mass * vel:Length()
	local power = math.Clamp(force / 80, 25, 90) -- how hard they are sent off

	local pos = prop:WorldSpaceCenter()
	sound.Play("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", pos, 75, math.random(90, 105))

	if IsValid(thrower) then ply:SetPhysicsAttacker(thrower, 5) end
	ply:SetVelocity(dir * math.Clamp(force / 25, 80, 260))
	ply:ViewPunch(Angle(math.Rand(-8, -4), math.Rand(-5, 5), math.Rand(-4, 4)))

	local org = ply.organism
	if org and org.painadd then org.painadd = org.painadd + math.Clamp(force / 900, 2, 12) end

	if hg.NoteKnock then hg.NoteKnock(ply, dir, power) end
	hg.LightStunPlayer(ply, math.Clamp(force / 3500, 1, 3))

	-- it loses its speed on the body
	local phys = prop:GetPhysicsObject()
	if IsValid(phys) then phys:SetVelocity(vel * 0.25) end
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
	if speed < MIN_SPEED or mass * speed < MIN_FORCE then return age > 0.15 end

	local size = math.Clamp(prop:BoundingRadius() * 0.5, 4, 16)
	local ignore = data.thrower
	local tr = util.TraceHull({
		start = from,
		endpos = pos + vel * engine.TickInterval() * 1.5,
		mins = Vector(-size, -size, -size),
		maxs = Vector(size, size, size),
		mask = MASK_SHOT_HULL,
		filter = function(ent)
			return ent:IsPlayer() and ent ~= ignore and ent:Alive() and not IsValid(ent.FakeRagdoll)
		end,
		ignoreworld = true,
	})

	local ply = tr.Entity
	if not IsValid(ply) or not ply:IsPlayer() then return false end
	-- not through a wall
	if util.TraceLine({start = pos, endpos = ply:WorldSpaceCenter(), mask = MASK_SOLID_BRUSHONLY}).Hit then return false end
	if ply:InVehicle() or ply:HasGodMode() or (ply.IsBerserk and ply:IsBerserk()) then return true end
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