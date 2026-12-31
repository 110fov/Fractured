AddCSLuaFile()
-- Overdrive's black hole (gamemode/modes/overdrive/sv_overdrive.lua): thrown out of the hand, stops in the
-- air and drags everybody of the other colour in, with whatever lies about. Then it gives all of it back.
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Black hole"
ENT.Spawnable = false
ENT.RenderGroup = RENDERGROUP_TRANSLUCENT

local FLY, LONG, END = 0.32, 4.1, 0.55 -- seconds: on its way, pulling, falling in on itself
local FAR, NEAR = 560, 105
local clamp, sin, cos, pi, max, min = math.Clamp, math.sin, math.cos, math.pi, math.max, math.min

if SERVER then
	function ENT:Initialize()
		self:SetModel("models/props_junk/popcan01a.mdl")
		self:DrawShadow(false)
		self:SetMoveType(MOVETYPE_NONE)
		self:SetSolid(SOLID_NONE)
		self.From, self.Born = self:GetPos(), CurTime()
		self.To = self.To or self.From
		self:SetNWFloat("born", self.Born)
		self:SetNWInt("team", self.Team or 0)
		self.Seen = {}
	end
	function ENT:UpdateTransmitState() return TRANSMIT_ALWAYS end

	local function Clear(a, b) return not util.TraceLine({ start = a, endpos = b, mask = MASK_SOLID_BRUSHONLY }).Hit end
	local function Fine(o) return IsValid(o) and o:Alive() and not o.odEaten and (o.bdSafe or 0) <= CurTime() end

	function ENT:Think()
		local now = CurTime()
		local t = now - self.Born
		local A = hg.BeatdownMode and hg.BeatdownMode.API
		if not A or not A.InPlay() then self:Remove() return end
		if t < FLY then
			local k = t / FLY
			self:SetPos(LerpVector(1 - (1 - k) ^ 2, self.From, self.To))
			self:NextThink(now)
			return true
		end
		local at = self.To
		self:SetPos(at)
		if t < FLY + LONG then
			local dt = clamp(now - (self.Last or now), 0, 0.1)
			self.Last = now
			local grip = min((t - FLY) / 0.5, 1)
			for _, o in ipairs(A.Players()) do
				if o.bdTeam ~= self.Team and Fine(o) then
					local e = hg.GetCurrentCharacter(o)
					local mid = IsValid(e) and e:WorldSpaceCenter() or o:WorldSpaceCenter()
					local d = at - mid
					local l = d:Length()
					if l < FAR and l > 1 and Clear(at, mid) then
						local n = d / l
						local pull = grip * (1 - l / FAR) ^ 0.7
						if e == o then
							-- the feet do not hold
							local v = o:GetVelocity()
							local want = n * (260 + 330 * pull) + n:Cross(Vector(0, 0, 1)) * 130 * pull
							if o:OnGround() then want.z = max(want.z, 0) + 215 * pull if pull > 0.25 then o:SetGroundEntity(NULL) end end
							o:SetVelocity((want - v) * min(dt * 5.5 * pull, 1) + Vector(0, 0, 600 * dt * pull))
							if l < NEAR then
								hg.Fake(o, nil, true, true)
								self.Seen[o] = true
							end
						else
							self.Seen[o] = true
							for i = 0, e:GetPhysicsObjectCount() - 1 do
								local phys = e:GetPhysicsObjectNum(i)
								if IsValid(phys) then
									local q = at - phys:GetPos()
									local r = max(q:Length(), 1)
									q = q / r
									-- round and round it, closer every time
									local want = q * (r > 44 and 340 or 40) + q:Cross(Vector(0, 0, 1)) * (r > 24 and 380 or 120)
									phys:Wake()
									phys:AddVelocity((want - phys:GetVelocity()) * min(dt * 7 * grip, 1) + Vector(0, 0, 600 * dt))
								end
							end
							-- (nobody gets up in there)
							o.odDragged = now + 0.4
						end
						if l < 130 and (self.Bite or 0) < now then self.Bit = true end
					end
				end
			end
			-- and everything that is loose
			if (self.NextProp or 0) < now then
				self.NextProp = now + 0.1
				for _, e in ipairs(ents.FindInSphere(at, FAR * 0.8)) do
					if e:GetMoveType() == MOVETYPE_VPHYSICS and not e:IsPlayer() and not IsValid(e:GetParent()) and not (e:IsWeapon() and IsValid(e:GetOwner())) and e:GetClass() ~= "ent_hg_supplydrop" and not hg.RagdollOwner(e) then
						local phys = e:GetPhysicsObject()
						if IsValid(phys) and phys:IsMotionEnabled() and phys:GetMass() < 160 and Clear(at, e:WorldSpaceCenter()) then
							local d = at - e:WorldSpaceCenter()
							local l = max(d:Length(), 1)
							phys:Wake()
							phys:AddVelocity((d / l * 320 + (d / l):Cross(Vector(0, 0, 1)) * 230 - phys:GetVelocity()) * 0.4 + Vector(0, 0, 60))
						end
					end
				end
			end
			self:NextThink(now)
			return true
		end
		if t < FLY + LONG + END then self:NextThink(now) return true end
		if not self.Out then
			self.Out = true
			-- all of it at once
			local by = IsValid(self.By) and self.By or self
			for _, o in ipairs(A.Players()) do
				if o.bdTeam ~= self.Team and Fine(o) then
					local e = hg.GetCurrentCharacter(o)
					local mid = IsValid(e) and e:WorldSpaceCenter() or o:WorldSpaceCenter()
					local l = mid:Distance(at)
					if l < 270 and Clear(at, mid) then
						local dir = mid - at
						dir.z = max(dir.z, 0) + 30
						if dir:Length2D() < 12 then dir = dir + Vector(math.Rand(-1, 1), math.Rand(-1, 1), 0) * 40 end
						dir:Normalize()
						local info = DamageInfo()
						info:SetAttacker(by)
						info:SetInflictor(by)
						info:SetDamage(44 - 22 * l / 270)
						info:SetDamageType(DMG_CLUB)
						info:SetDamageForce(dir * 40)
						info:SetDamagePosition(mid)
						o:TakeDamageInfo(info)
						if o:Alive() then A.Thrown(o, dir, true, 1) end
					end
				end
			end
			for _, e in ipairs(ents.FindInSphere(at, 240)) do
				local phys = e:GetMoveType() == MOVETYPE_VPHYSICS and not e:IsPlayer() and not hg.RagdollOwner(e) and e:GetPhysicsObject()
				if IsValid(phys) and phys:IsMotionEnabled() then phys:AddVelocity((e:WorldSpaceCenter() - at):GetNormalized() * 420 + Vector(0, 0, 160)) end
			end
			util.ScreenShake(at, 12, 24, 0.9, 900)
			SafeRemoveEntityDelayed(self, 0.9)
		end
	end
	return
end

---------------------------------------------------------------------------
local BENT = CreateMaterial("od_hole_bent1", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$translucent"] = "1", ["$vertexalpha"] = "1", ["$vertexcolor"] = "1", ["$nocull"] = "1" })
local RING, GLOW, CORE = Material("vgui/fractured/beatdown/ring.png", "smooth mips"), Material("sprites/light_glow02_add"), Material("trails/laser")
local LOOP = "ambient/levels/citadel/teleport_windup_loop1.wav"
local SEG = 34
local STEPS = { 0.3, 0.36, 0.43, 0.52, 0.64, 0.8, 1 }

function ENT:Initialize()
	self:SetRenderBounds(Vector(-600, -600, -300), Vector(600, 600, 300))
	self.Dust = {}
	for i = 1, 46 do self.Dust[i] = { a = math.Rand(0, pi * 2), p = math.Rand(0, 1), v = math.Rand(0.7, 1.5), h = math.Rand(-1, 1), w = math.Rand(1.4, 4) } end
end

-- how big it is: 0 before, 1 while it pulls, a breath in, nothing
local function Size(t)
	if t < FLY then return 0.16 end
	if t < FLY + LONG then return 0.16 + 0.84 * (1 - (1 - clamp((t - FLY) / 0.45, 0, 1)) ^ 3) end
	local k = clamp((t - FLY - LONG) / END, 0, 1)
	return (1 + 0.35 * sin(min(k * 2, 1) * pi)) * (1 - k ^ 3)
end

function ENT:Think()
	local born = self:GetNWFloat("born", 0)
	if born <= 0 then return end
	local t = CurTime() - born
	if not self.Loud and t > FLY * 0.8 and t < FLY + LONG then
		self.Loud = CreateSound(self, LOOP)
		self.Loud:SetSoundLevel(88)
		self.Loud:PlayEx(0.9, 60)
		self:EmitSound("ambient/machines/thumper_startup1.wav", 86, 70, 0.7)
	elseif self.Loud then
		self.Loud:ChangePitch(clamp(60 + 40 * (t - FLY) / LONG + (t > FLY + LONG and 80 or 0), 20, 200), 0.1)
		if t > FLY + LONG + END then self.Loud:Stop() self.Loud = nil end
	end
	if t > FLY + LONG + END and not self.Gone then
		self.Gone = CurTime()
		local at = self:GetPos()
		local S = hg.BeatUI
		sound.Play("ambient/levels/labs/electric_explosion" .. math.random(1, 5) .. ".wav", at, 98, 62, 1)
		sound.Play("ambient/explosions/explode_" .. math.random(7, 9) .. ".wav", at, 94, 84, 0.8)
		if S and S.RingAt then
			local n = (EyePos() - at):GetNormalized()
			S.RingAt(at, 420, 0.55, Color(255, 180, 90), n)
			S.RingAt(at, 300, 0.4, Color(255, 255, 255), n)
			S.RingAt(at - Vector(0, 0, 50), 480, 0.7, Color(255, 140, 60))
			S.Puff(at - Vector(0, 0, 40), 30, 620, Color(120, 104, 96), 60, 150)
			if at:DistToSqr(EyePos()) < 500 * 500 then S.Tint(Color(255, 150, 60), 0.35, 0.5) end
		end
		local d = DynamicLight(self:EntIndex() + 900)
		if d then d.pos, d.r, d.g, d.b, d.brightness, d.size, d.decay, d.dietime = at, 255, 170, 80, 5, 700, 1400, CurTime() + 0.6 end
	end
	-- shaking, the closer the worse
	if t > FLY and t < FLY + LONG + END and (self.Next or 0) < CurTime() then
		self.Next = CurTime() + 0.15
		local l = self:GetPos():Distance(EyePos())
		if l < FAR then util.ScreenShake(EyePos(), 2.6 * (1 - l / FAR), 14, 0.3, 100) end
	end
end

function ENT:OnRemove() if self.Loud then self.Loud:Stop() self.Loud = nil end end
function ENT:Draw() end

function ENT:DrawTranslucent()
	local born = self:GetNWFloat("born", 0)
	if born <= 0 or self.Gone then return end
	local now, eye, at = CurTime(), EyePos(), self:GetPos()
	local t = now - born
	local k = Size(t)
	if k <= 0.01 then return end
	local n = (eye - at):GetNormalized()
	local a = n:Angle()
	local r, u = a:Right(), a:Up()
	local rad = 27 * k * (1 + 0.03 * sin(now * 23))
	local wide = 128 * k
	-- the picture behind it is dragged round the edge
	local mid = at:ToScreen()
	if mid.visible and t > FLY * 0.5 and eye:DistToSqr(at) > wide * wide then
		render.UpdateScreenEffectTexture()
		render.SetMaterial(BENT)
		local w, h = ScrW(), ScrH()
		local pts = {}
		for j, q in ipairs(STEPS) do
			pts[j] = {}
			-- (nothing at the rim; close in you see what is on the other side)
			local bend = 1 - 0.62 * ((1 - q) / 0.7) ^ 1.6 * 1.7
			local twist = 1.1 * ((1 - q) / 0.7) ^ 2
			for i = 0, SEG do
				local an = i / SEG * pi * 2
				local s = (at + (r * cos(an) + u * sin(an)) * wide * q):ToScreen()
				local dx, dy = (s.x - mid.x) * bend, (s.y - mid.y) * bend
				local c1, s1 = cos(twist), sin(twist)
				pts[j][i] = { at + (r * cos(an) + u * sin(an)) * wide * q, clamp((mid.x + dx * c1 - dy * s1) / w, 0, 1), clamp((mid.y + dx * s1 + dy * c1) / h, 0, 1), q }
			end
		end
		mesh.Begin(MATERIAL_QUADS, (#STEPS - 1) * SEG)
		for j = 1, #STEPS - 1 do
			for i = 0, SEG - 1 do
				for _, p in ipairs({ pts[j][i], pts[j + 1][i], pts[j + 1][i + 1], pts[j][i + 1] }) do
					local dark = 255 * clamp((p[4] - 0.2) / 0.5, 0.25, 1)
					mesh.Position(p[1]) mesh.TexCoord(0, p[2], p[3]) mesh.Color(dark, dark, dark, p[4] >= 1 and 0 or 255) mesh.AdvanceVertex()
				end
			end
		end
		mesh.End()
	end
	-- the light that goes round it: a disc, tipped, and the far side of it bent up over the top
	local tip = (Vector(0, 0, 1) + Vector(0.34, 0.12, 0)):GetNormalized()
	local hot = clamp((t - FLY - LONG) / END, 0, 1)
	local function Ringed(at2, nn, s, c, rot, back)
		render.SetMaterial(RING)
		render.DrawQuadEasy(at2, nn, s, s, c, rot)
		if back then render.DrawQuadEasy(at2, -nn, s, s, c, -rot) end
	end
	render.SetColorMaterial()
	render.DrawSphere(at, rad, 26, 22, Color(0, 0, 0, 255))
	Ringed(at + n * rad * 0.2, n, rad * 2.32, Color(255, 214, 160, 255), now * 210 % 360)
	Ringed(at + n * rad * 0.1, n, rad * 2.6, Color(255, 140 + 80 * hot, 50 + 160 * hot, 200), -now * 160 % 360)
	for i = 1, 5 do
		local s = rad * (2.5 + i * 0.62)
		Ringed(at, tip, s * 1.0, Color(255, 205 - i * 24, 130 - i * 22, 250 - i * 34), (now * (620 - i * 70) + i * 60) % 360, true)
	end
	render.SetMaterial(GLOW)
	local g = rad * (6.5 + 1.2 * sin(now * 19)) * (1 + hot * 1.4)
	render.DrawSprite(at - n * rad, g, g, Color(255, 128, 44, 150))
	-- everything that is on its way in
	if t > FLY then
		local d1 = tip:Angle()
		local x, y = d1:Right(), d1:Up()
		render.SetMaterial(CORE)
		for _, d in ipairs(self.Dust) do
			local p = (d.p + (t - FLY) * d.v * 0.7) % 1
			local q = 1 - p
			local rr = rad * 0.9 + 230 * k * q * q
			local an = d.a + 9 * (1 - q) ^ 1.5
			local an2 = an - 0.34 * (1.15 - q)
			local v1 = at + (x * cos(an) + y * sin(an)) * rr + tip * (d.h * 74 * q * k)
			local v2 = at + (x * cos(an2) + y * sin(an2)) * (rr + 9) + tip * (d.h * 74 * q * k)
			local al = 235 * min(p * 5, 1)
			render.DrawBeam(v1, v2, d.w, 0, 1, Color(255, 190 - 80 * q, 110 - 70 * q, al))
		end
	end
	local d = DynamicLight(self:EntIndex())
	if d then d.pos, d.r, d.g, d.b, d.brightness, d.size, d.decay, d.dietime = at, 255, 138, 52, 2.4 * k, 420, 1000, now + 0.1 end
end