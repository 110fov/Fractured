--[[---------------------------------------------------------
	Room-contained smoke for the saltpeter smoke bomb.

	The old PCF (pcf_jack_smokebomb3) used particles without
	collision, so the cloud happily drifted through walls. This
	effect uses the regular smoke sprites with collision enabled
	and only spawns puffs that have a clear line of sight from the
	bomb, so the smoke stays inside the room/building it was
	thrown in.

	Puffs also slide along walls (and pool under ceilings) instead
	of tunnelling through them, and are culled if they somehow
	escape too far away.
---------------------------------------------------------]]

local SMOKE_SPRITES = {
	"particle/smokesprites_0001",
	"particle/smokesprites_0002",
	"particle/smokesprites_0003",
	"particle/smokesprites_0004",
	"particle/smokesprites_0005",
	"particle/smokesprites_0006",
	"particle/smokesprites_0007",
	"particle/smokesprites_0008",
	"particle/smokesprites_0009",
	"particle/smokesprites_0010",
	"particle/smokesprites_0011",
	"particle/smokesprites_0012",
	"particle/smokesprites_0013",
	"particle/smokesprites_0014",
	"particle/smokesprites_0015",
	"particle/smokesprites_0016",
	"particle/particle_smokegrenade1",
	"particle/particle_smokegrenade"
}

local function pickSprite()
	return SMOKE_SPRITES[math.random(#SMOKE_SPRITES)]
end

-- Find a smoke origin that is not behind a wall. We trace a small hull so a
-- puff can't be spawned half-buried in a wall either.
function EFFECT:FitInside(candidate, radius)
	local core = self.Core or self.Origin
	if not core then return candidate end

	local tr = util.TraceHull({
		start = core,
		endpos = candidate,
		mins = Vector(-radius, -radius, -radius),
		maxs = Vector(radius, radius, radius),
		mask = MASK_SOLID,
		filter = IsValid(self.Bomb) and self.Bomb or nil
	})

	if tr.Hit then
		return tr.HitPos + tr.HitNormal * (radius + 1)
	end

	return candidate
end

function EFFECT:AddPuff()
	if not self.Emitter then return end

	local core = self.Core or self.Origin
	if not core then return end

	local dir = VectorRand()
	dir.z = math.abs(dir.z) * 0.8

	-- Spawn close to the bomb most of the time, occasionally let a puff
	-- billow a bit further out (still validated against walls).
	local dist = math.Rand(12, 55)
	local pos = self:FitInside(core + dir * dist, 16)

	local particle = self.Emitter:Add(pickSprite(), pos)
	if not particle then return end

	local baseCore = core
	local maxRadius = self.MaxRadius
	local endSize = math.Rand(160, 240)

	particle:SetLifeTime(0)
	particle:SetDieTime(math.Rand(10, 16))

	particle:SetStartSize(math.Rand(18, 30))
	particle:SetEndSize(endSize)

	particle:SetStartAlpha(math.Rand(120, 170))
	particle:SetEndAlpha(0)

	local shade = math.random(185, 225)
	particle:SetColor(shade, shade, shade)
	particle:SetLighting(true)

	-- Gentle push outwards + slow lift, so the cloud rolls out and fills
	-- the room instead of shooting through the ceiling.
	particle:SetVelocity(dir * math.Rand(10, 38) + Vector(0, 0, math.Rand(8, 32)))
	particle:SetGravity(Vector(math.Rand(-2, 2), math.Rand(-2, 2), math.Rand(0, 3)))
	particle:SetAirResistance(math.Rand(12, 28))

	particle:SetRoll(math.Rand(0, math.pi * 2))
	particle:SetRollDelta(math.Rand(-0.4, 0.4))

	-- The important part: real collision with the world.
	particle:SetCollide(true)
	particle:SetBounce(0.05)

	particle:SetCollideCallback(function(part, hitpos, hitnormal)
		-- The engine can call this without valid hit data in some cases
		-- (e.g. when the particle is killed mid-trace). Ignore those.
		if not hitpos or not hitnormal then return end

		-- Use the position captured when this puff was created. This avoids
		-- relying on live effect state inside the engine collision callback.
		local curCore = baseCore
		if not curCore then return end

		-- Safety net: if a puff got dragged far away from the bomb, kill it.
		if (hitpos - curCore):Length() > maxRadius then
			part:SetDieTime(0.05)
			return
		end

		local vel = part:GetVelocity()
		local normal = hitnormal
		if normal:LengthSqr() < 0.0001 then return end

		-- Remove the component that is pushing into the wall, so the puff
		-- slides along it instead of clipping through it.
		vel = vel - normal * vel:Dot(normal)
		vel = vel * 0.6

		-- Floors/ceilings: keep the puff flat against the surface.
		if math.abs(normal.z) > 0.7 then
			vel.z = 0
		end

		part:SetVelocity(vel)
		-- Keep the sprite's center far enough inside the surface that the
		-- billboard doesn't poke back through the wall.
		local pushBack = math.min(endSize * 0.32, 65)
		part:SetPos(hitpos + normal * pushBack)
	end)
end

function EFFECT:Init(data)
	self.Origin = data:GetOrigin()
	self.Bomb = data:GetEntity()
	self.Core = self.Origin + Vector(0, 0, 8)

	local scale = data:GetScale()
	if scale <= 0 then scale = 1 end

	self.Duration = 22 * scale
	self.StartTime = CurTime()
	self.NextEmit = CurTime()
	self.MaxRadius = 900 * scale
	self.Finished = false

	self.Emitter = ParticleEmitter(self.Origin)

	-- Small immediate puff so smoke appears as soon as the bomb starts
	-- burning; the rest follows the bomb as it flies/rolls.
	for i = 1, 4 do
		self:AddPuff()
	end
end

function EFFECT:UpdatePosition()
	-- Follow the smoke bomb so the cloud stays attached to it while it
	-- rolls/slides after being thrown.
	if IsValid(self.Bomb) then
		self.Origin = self.Bomb:GetPos()
		self.Core = self.Origin + Vector(0, 0, 8)
	end
end

function EFFECT:Think()
	if self.Finished then return false end

	self:UpdatePosition()

	local now = CurTime()

	if now <= self.StartTime + self.Duration then
		if now >= self.NextEmit then
			self.NextEmit = now + math.Rand(0.055, 0.085)

			local amount = 1
			if math.Rand(0, 1) < 0.5 then amount = 2 end

			for i = 1, amount do
				self:AddPuff()
			end
		end

		return true
	end

	if self.Emitter then
		self.Emitter:Finish()
	end

	self.Finished = true
	return false
end

function EFFECT:Render()
end
