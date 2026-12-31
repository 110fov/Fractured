AddCSLuaFile()
-- A crate on a parachute with something that heals in it (Beatdown). It drops out of the plane
-- (gamemode/modes/beatdown/cl_beatdown_drop.lua), the chute snaps open, it comes down swaying,
-- hops once, and the canopy folds over beside it and loses its air. A lamp blinks on it and red
-- smoke stands over it until somebody has kicked or punched it to pieces: it does not open by itself.
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Supply drop"
ENT.Spawnable = false

local FALL = 128       -- units a second under the chute
local FREE = 0.75      -- seconds without it
local OPEN = 0.5       -- when it opens
local HOP = 0.62       -- how long it takes to come to rest
local CRATE, CHUTE = "models/fractured/supply_crate.mdl", "models/fractured/supply_chute.mdl"
local clamp, sin, cos, pi, min, max = math.Clamp, math.sin, math.cos, math.pi, math.min, math.max

if SERVER then
	function ENT:Initialize()
		self:SetModel(CRATE)
		-- (Overdrive: bigger ones, with smoke in another colour)
		if self.Big then self:SetModelScale(self.Big, 0) self:SetNWFloat("big", self.Big) end
		if self.Hue then self:SetNWBool("hue", true) end
		self:PhysicsInit(SOLID_VPHYSICS)
		if self.Big then self:Activate() end
		self:SetMoveType(MOVETYPE_NONE)
		self:SetSolid(SOLID_VPHYSICS)
		self:SetCollisionGroup(COLLISION_GROUP_DEBRIS_TRIGGER)
		self:SetUseType(SIMPLE_USE)
		self.Ground = self.Ground or self:GetPos()
		self.From = self:GetPos()
		self.Yaw = self:GetAngles().y
		self.Born = CurTime()
		local all = max(self.From.z - self.Ground.z, 1)
		self.Drop = min(190, all * 0.3)
		self.Long = FREE + max((all - self.Drop) / FALL, 0.3)
		self:SetNWFloat("born", self.Born)
		self:SetNWFloat("long", self.Long)
		timer.Simple(OPEN, function() if IsValid(self) then self:EmitSound("fractured/drop/chute.wav", 90, 100, 1) end end)
	end

	function ENT:Think()
		-- something in there is not a weapon
		if self.Rest and self.Eats then
			if (self.Stir or 0) < CurTime() then
				if self.Stir then
					self:SetNWFloat("knock", CurTime())
					self:EmitSound("npc/barnacle/barnacle_digesting" .. math.random(1, 2) .. ".wav", 62, math.random(70, 82), 0.7)
					if math.random(2) == 1 then self:EmitSound("physics/wood/wood_box_impact_soft" .. math.random(1, 3) .. ".wav", 66, 82) end
				end
				self.Stir = CurTime() + math.Rand(2.4, 5)
			end
			self:NextThink(CurTime() + 0.2)
			return true
		end
		if self.Rest then return end
		local now = CurTime()
		if self.Down then
			-- hops once on one edge, then it lies still
			local k = clamp((now - self.Down) / HOP, 0, 1)
			local hop = k < 0.62 and sin(k / 0.62 * pi) * 7 or sin((k - 0.62) / 0.38 * pi) * 1.6
			local tilt = (1 - k) ^ 1.4 * sin(k * pi * 3) * 11
			self:SetPos(self.Ground + Vector(0, 0, 0.5 + hop + math.abs(tilt) * 0.16))
			self:SetAngles(Angle(tilt, self.LandYaw + k * 9, tilt * 0.6))
			if k >= 1 then
				self.Rest = true
				self:SetPos(self.Ground + Vector(0, 0, 0.5))
				self:SetAngles(Angle(0, self.LandYaw + 9, 0))
				self:SetCollisionGroup(COLLISION_GROUP_NONE)
			end
			self:NextThink(now)
			return true
		end
		local t = now - self.Born
		if t >= self.Long then return self:Land() end
		-- hangs under its chute and swings; before that it tumbles
		local z = t < FREE and self.Drop * (t / FREE) ^ 2 or self.Drop + (t - FREE) * FALL
		local calm = min((1 - t / self.Long) * 5, 1) * clamp((t - 0.3) / 1.2, 0, 1)
		local jerk = max(0, 1 - math.abs(t - FREE) / 0.5)
		local s1, s2 = sin(t * 1.35), cos(t * 1.05 + 1)
		self:SetPos(Vector(self.Ground.x + s1 * 17 * calm, self.Ground.y + s2 * 14 * calm, self.From.z - z))
		self:SetAngles(Angle(s2 * 10 * calm + jerk * 16 * sin(t * 9), self.Yaw + t * 16, s1 * 11 * calm + jerk * 12 * cos(t * 11)))
		self:NextThink(now)
		return true
	end

	function ENT:Land()
		self.Down, self.LandYaw = CurTime(), self:GetAngles().y
		self:SetNWFloat("down", self.Down)
		self:EmitSound("fractured/drop/land.wav", 88, math.random(94, 104))
		local fx = EffectData()
		fx:SetOrigin(self.Ground)
		util.Effect("hg_supply_land", fx, true, true)
		util.ScreenShake(self.Ground, 5, 20, 0.4, 420)
		-- (it does not lie there for ever)
		SafeRemoveEntityDelayed(self, 120)
		self:NextThink(CurTime())
		return true
	end

	function ENT:Open(by)
		if self.Opened or not self.Down then return end
		self.Opened = true
		local at = self:GetPos() + Vector(0, 0, 12)
		-- one in ten, in Overdrive (ent_od_maw.lua)
		if self.Eats and IsValid(by) and by:IsPlayer() and by:Alive() and not IsValid(by.FakeRagdoll) then
			local e = ents.Create("ent_od_maw")
			if IsValid(e) then
				e.Who = by
				e:SetPos(self.Ground)
				e:Spawn()
				self.Inside = {}
			end
		end
		self:EmitSound("physics/wood/wood_crate_break" .. math.random(1, 5) .. ".wav", 82, 96)
		local n = #(self.Inside or {})
		for i, class in ipairs(self.Inside or {}) do
			local e = ents.Create(class)
			if IsValid(e) then
				local out = Angle(0, i / n * 360 + math.Rand(-25, 25), 0):Forward()
				e:SetPos(at + out * 9 + Vector(0, 0, 6))
				e:SetAngles(AngleRand())
				e:Spawn()
				e.IsSpawned, e.init = true, true
				e:SetNWBool("bd_loot", true)
				local phys = e:GetPhysicsObject()
				if IsValid(phys) then phys:SetVelocity(out * 85 + Vector(0, 0, 190)) phys:AddAngleVelocity(VectorRand() * 200) end
				timer.Simple(150, function() if IsValid(e) and not IsValid(e:GetOwner()) then e:Remove() end end)
			end
		end
		local fx = EffectData()
		fx:SetOrigin(self:GetPos())
		fx:SetAngles(self:GetAngles())
		local from = IsValid(by) and (at - by:EyePos()) or VectorRand()
		from.z = 0
		fx:SetNormal(from:GetNormalized())
		util.Effect("hg_supply_open", fx, true, true)
		self:Remove()
	end

	-- the lid is nailed shut
	function ENT:Use(by)
		if not self.Down or (self.NextUse or 0) > CurTime() then return end
		self.NextUse = CurTime() + 0.6
		self:SetNWFloat("knock", CurTime() - 0.12)
		self:EmitSound("physics/wood/wood_box_impact_soft" .. math.random(1, 3) .. ".wav", 66, 88)
		if IsValid(by) and by:IsPlayer() and by.Notify then by:Notify("It's nailed shut. I have to kick it open.", 6, "bd_crate", 0) end
	end
	function ENT:OnTakeDamage(dmg)
		if not self.Down then return end
		-- (one swing hits more than once)
		if (self.LastHit or 0) > CurTime() - 0.12 then return end
		self.LastHit = CurTime()
		-- a kick does twice what a fist does; a charged one opens it
		local by = dmg:GetAttacker()
		local kick = IsValid(by) and by:IsPlayer() and (by:GetNWFloat("InLegKick", 0) > CurTime() - 0.3 or by.hgChargedHit)
		self.Hits = (self.Hits or 0) + (kick and 2 or 1)
		self:SetNWFloat("knock", CurTime())
		self:EmitSound("physics/wood/wood_crate_impact_hard" .. math.random(2, 3) .. ".wav", 74, 104)
		if self.Hits >= 4 or by == nil or IsValid(by) and by.bdFury or dmg:GetDamage() > 45 then self:Open(by) return end
		-- boards come off it on the way there
		local fx = EffectData()
		fx:SetOrigin(dmg:GetDamagePosition())
		fx:SetNormal(VectorRand())
		fx:SetFlags(1)
		util.Effect("hg_supply_open", fx, true, true)
	end
	return
end

---------------------------------------------------------------------------
local GLOW = Material("sprites/light_glow02_add")
local SMOKE = "particle/smokesprites_00%02d"
local LAMP, CAN = Vector(-9.4, 8.8, 25), Vector(9.6, -8.8, 24.2)
local function Big(e) return e:GetNWFloat("big", 1) end

function ENT:Initialize() self.Next = 0 end

-- red smoke: a thread of it on the way down, a column once it is there
function ENT:Think()
	local now = CurTime()
	if now < (self.Next or 0) then return end
	local down = self:GetNWFloat("down", 0)
	local lying = down > 0 and now - down or 0
	self.Next = now + (down > 0 and Lerp(clamp((lying - 30) / 20, 0, 1), 0.055, 0.2) or 0.09)
	if self:GetPos():DistToSqr(EyePos()) > 5000 * 5000 or now - self:GetNWFloat("born", now) < 1.1 then return end
	local em = self.Em
	if not em then em = ParticleEmitter(self:GetPos()) self.Em = em end
	if not em then return end
	em:SetPos(self:GetPos())
	local p = em:Add(SMOKE:format(math.random(1, 16)), self:LocalToWorld(CAN * Big(self)) + VectorRand() * 1.5)
	if not p then return end
	local big = down > 0
	p:SetVelocity(Vector(math.Rand(-9, 9), math.Rand(-9, 9), big and math.Rand(62, 96) or math.Rand(6, 20)))
	p:SetGravity(Vector(15, 7, 5))
	p:SetAirResistance(18)
	p:SetDieTime(big and math.Rand(3, 4.4) or math.Rand(1.6, 2.4))
	p:SetStartAlpha(big and 150 or 110) p:SetEndAlpha(0)
	p:SetStartSize(math.Rand(2.5, 4)) p:SetEndSize(big and math.Rand(38, 62) or math.Rand(16, 26))
	p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-0.6, 0.6))
	local v = math.Rand(0.75, 1.05)
	if self:GetNWBool("hue") then p:SetColor(min(250 * v, 255), 138 * v, 22 * v) else p:SetColor(196 * v, 30 * v, 24 * v) end
	p:SetLighting(false)
end

function ENT:Draw()
	local now = CurTime()
	-- a blow makes it jump
	local kn = 1 - (now - self:GetNWFloat("knock", -9)) / 0.28
	if kn > 0 then
		local m = Matrix()
		m:Rotate(Angle(sin(now * 60) * 5 * kn, sin(now * 47) * 4 * kn, cos(now * 52) * 5 * kn))
		self:EnableMatrix("RenderMultiply", m)
		self.Shook = true
	elseif self.Shook then self.Shook = nil self:DisableMatrix("RenderMultiply") end
	self:DrawModel()

	-- the lamp
	local on = max(0, 1 - (now % 1.1) / 0.32)
	if on > 0 then
		local at = self:LocalToWorld(LAMP * Big(self))
		render.SetMaterial(GLOW)
		render.DrawSprite(at, 26 * on, 26 * on, Color(255, 60, 40, 255 * on))
		render.DrawSprite(at, 60 * on, 60 * on, Color(255, 40, 24, 90 * on))
		if at:DistToSqr(EyePos()) < 1200 * 1200 then
			local d = DynamicLight(self:EntIndex())
			if d then d.pos, d.r, d.g, d.b, d.brightness, d.size, d.decay, d.dietime = at + Vector(0, 0, 6), 255, 36, 20, 1.6 * on, 170, 900, now + 0.12 end
		end
	end

	local born, down = self:GetNWFloat("born", 0), self:GetNWFloat("down", 0)
	local c = self.Chute
	if down > 0 and now - down > 14 then
		if IsValid(c) then c:Remove() self.Chute = nil end
		return
	end
	if now - born < OPEN * 0.6 then return end
	if not IsValid(c) then
		c = ClientsideModel(CHUTE, RENDERGROUP_OPAQUE)
		if not IsValid(c) then return end
		c:SetNoDraw(true)
		self.Chute = c
	end
	-- a streamer first, then it fills with a snap and goes on breathing
	local o = clamp((now - born - OPEN * 0.6) / 0.62, 0, 1)
	local fill = o < 0.45 and 0.08 + 0.12 * (o / 0.45) or 0.2 + 0.8 * (1 - (1 - (o - 0.45) / 0.55) ^ 3)
	local over = o >= 1 and max(0, 1 - (now - born - OPEN * 0.6 - 0.62) / 0.9) * sin((now - born) * 13) * 0.09 or 0
	local wide = fill * (1 + over + 0.025 * sin(now * 5.3))
	local tall = Lerp(fill, 1.32, 1) * (1 - over * 0.6 + 0.018 * sin(now * 4.1))
	local tip, flat, a, off = 0, 1, 1, Vector(0, 0, 0)
	if down > 0 then
		-- over to one side, and then the air goes out of it
		local t = now - down
		local f = clamp(t / 1.7, 0, 1)
		f = f * f * (3 - 2 * f)
		local g = clamp((t - 1.2) / 2.4, 0, 1)
		g = 1 - (1 - g) ^ 2
		tip = 83 * f + 5 * g
		flat = Lerp(g, 1, 0.13) * (1 + 0.09 * sin(now * 7) * (1 - g) + 0.05 * g * sin(now * 1.7))
		tall = tall * Lerp(f, 1, 0.9)
		wide = wide * (1 + 0.14 * g)
		off = Vector(0, 0, -22 * f)
		a = 1 - clamp((t - 11.5) / 2.5, 0, 1)
	end
	local ang = self:GetAngles()
	c:SetPos(self:LocalToWorld(Vector(0, 0, 26.4 * Big(self))) + off)
	c:SetAngles(Angle(ang.p * 0.3 + tip, ang.y, ang.r * 0.3))
	local m = Matrix()
	m:Scale(Vector(wide * flat, wide, tall) * Big(self))
	c:EnableMatrix("RenderMultiply", m)
	c:SetupBones()
	if a < 1 then render.SetBlend(a) end
	c:DrawModel()
	render.SetBlend(1)
end

function ENT:OnRemove()
	if IsValid(self.Chute) then self.Chute:Remove() end
	if self.Em then self.Em:Finish() self.Em = nil end
end