-- Falling to your death. While you are in the air and the ground below is going to kill
-- you, the adrenaline takes over: the view stretches, the edges close in and beat red
-- with your heart, air streaks past, the colour drains, and right before the ground
-- everything goes sharp and bright. (Wind and rattling: cl_utility.lua.)
--
-- A fall that can be survived, water below, vehicles and noclip do nothing.
-- hg_fall_effects 0..1 how strong (0 = off)

local cv = CreateClientConVar("hg_fall_effects", "1", true, false, "Screen effects while falling to your death (0 = off)", 0, 1)

local DEADLY = 1000 -- units/s at the ground (the server kills from 1080 on, fake/sv_input.lua)

local max, min, exp, sin, cos, rand, pi = math.max, math.min, math.exp, math.sin, math.cos, math.Rand, math.pi
local IsValid, RealTime = IsValid, RealTime
local surface = surface
local clamp = math.Clamp
local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

local F = { k = 0, left = 9, deadly = false, nextLook = 0, nextBeat = 0, beat = 0, lines = {} }

local tr = {}
local look = { output = tr, mask = bit.bor(MASK_SOLID_BRUSHONLY, CONTENTS_WATER) }

-- where this fall ends: is it deadly, and how many seconds are left
local function Look(body, vel)
	local g = max(GetConVar("sv_gravity"):GetFloat(), 1)
	local pos, dt = body:WorldSpaceCenter(), 0.3
	local v, t = Vector(vel), 0
	look.filter = body
	for _ = 1, 12 do
		local to = pos + v * dt
		to.z = to.z - 0.5 * g * dt * dt
		look.start, look.endpos = pos, to
		util.TraceLine(look)
		if tr.Hit then
			t = t + dt * tr.Fraction
			if bit.band(tr.Contents or 0, CONTENTS_WATER) ~= 0 then return false, t end
			return -(v.z - g * dt * tr.Fraction) >= DEADLY, t
		end
		pos, t = to, t + dt
		v.z = v.z - g * dt
	end
	return true, t -- nothing below for a very long way
end

local function Update()
	local now = RealTime()
	local dt = clamp(now - (F.last or now), 0, 0.1)
	F.last = now
	local lp = LocalPlayer()
	local org = IsValid(lp) and lp.organism
	local body = org and lp:Alive() and not org.otrub and not lp:InVehicle() and hg.GetCurrentCharacter and hg.GetCurrentCharacter(lp)
	local falling = false
	if IsValid(body) then
		local vel = body:GetVelocity()
		local free
		if body:IsRagdoll() then free = not body:IsConstrained()
		else free = not lp:OnGround() and lp:GetMoveType() == MOVETYPE_WALK end
		if free and vel.z < -380 and lp:WaterLevel() < 2 then
			falling = true
			if now >= F.nextLook then
				F.nextLook = now + 0.07
				F.deadly, F.left = Look(body, vel)
			else
				F.left = max(F.left - dt, 0)
			end
		end
	end
	if not falling then F.deadly, F.nextLook = false, 0 end

	local want = 0
	if F.deadly then want = 0.55 + 0.45 * Smooth(1 - F.left / 1.6) end
	-- comes over you quickly, and is gone at once when you land
	F.k = F.k + (want - F.k) * (1 - exp(-dt * (F.deadly and 3.2 or 9)))
	if F.k < 0.004 and not F.deadly then F.k = 0 end
	-- the very last moment
	F.last_k = F.deadly and Smooth(1 - F.left / 0.4) or max((F.last_k or 0) - dt * 6, 0)

	F.beat = F.beat * exp(-dt * 6)
	if F.deadly and now >= F.nextBeat then
		F.nextBeat = now + Lerp(Smooth(1 - F.left / 2.5), 0.52, 0.26)
		F.beat = 1
		lp:EmitSound("heartbeat/heartbeat_single.wav", 75, 100 + 18 * F.k, 0.5 + 0.5 * F.k, CHAN_STATIC)
	end
	return dt
end

-- air rushing past: thin pale streaks from the middle outwards
local function Streaks(k, w, h, dt)
	local cx, cy = w / 2, h / 2
	local far = math.sqrt(cx * cx + cy * cy)
	local L = F.lines
	draw.NoTexture()
	for i = 1, 46 do
		local s = L[i]
		if not s or s.p > 1.25 then
			s = s or {}
			s.a, s.p, s.v, s.w = rand(0, pi * 2), s.p and rand(0.3, 0.5) or rand(0.3, 1.2), rand(1.1, 2.6), rand(1, 3.4)
			L[i] = s
		end
		s.p = s.p + s.v * dt * (0.8 + k) * s.p * 1.6
		local r0, r1 = s.p * far, (s.p + 0.07 + 0.16 * k * s.p) * far
		local c, n = cos(s.a), sin(s.a)
		local wide = s.w * h / 1080 * s.p
		-- a wedge: a point on the inside, wider towards the edge
		surface.SetDrawColor(222, 228, 236, 105 * k * Smooth((s.p - 0.32) / 0.35))
		surface.DrawPoly({
			{ x = cx + c * r0, y = cy + n * r0 },
			{ x = cx + c * r1 + n * wide, y = cy + n * r1 - c * wide },
			{ x = cx + c * r1 - n * wide, y = cy + n * r1 + c * wide },
		})
	end
end

local MODIFY = {
	["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0,
	["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0,
	["$pp_colour_brightness"] = 0, ["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1,
}

hook.Add("RenderScreenspaceEffects", "hg_death_fall", function()
	local strength = cv:GetFloat()
	if strength <= 0 then F.k, F.last_k = 0, 0 return end
	local dt = Update()
	local k, fin = F.k * strength, (F.last_k or 0) * strength
	if k <= 0.004 then return end
	local beat = F.beat * k

	MODIFY["$pp_colour_colour"] = 1 - 0.6 * k - 0.25 * fin
	MODIFY["$pp_colour_contrast"] = 1 + 0.22 * k + 0.12 * beat + 0.45 * fin
	MODIFY["$pp_colour_brightness"] = -0.03 * k + 0.09 * fin
	MODIFY["$pp_colour_addr"] = 0.035 * beat
	DrawColorModify(MODIFY)
	local potato = GetConVar("hg_potatopc")
	if not (potato and potato:GetBool()) then
		DrawSharpen(0.9 * k + 1.2 * fin, 0.7)
		DrawMotionBlur(Lerp(k, 1, 0.32), 0.75 * k * (1 - fin), 0)
	end

	local K = hg.Kit
	local w, h = ScrW(), ScrH()
	cam.Start2D()
		Streaks(k, w, h, dt)
		if K then
			-- the edges close in, and jump a little with every beat
			local across = math.sqrt(w * w + h * h) / 2
			local open = 1.02 - 0.34 * k - 0.06 * beat - 0.14 * fin
			K.Tunnel(w / 2, h / 2, across * open * 0.62, across * 0.62, 235 * k, w, h)
			local red = 26 * k + 120 * beat
			K.Grad("l", 0, 0, w * 0.2, h, 120, 8, 6, red)
			K.Grad("r", w * 0.8, 0, w * 0.2, h, 120, 8, 6, red)
			K.Grad("d", 0, h * 0.78, w, h * 0.22, 120, 8, 6, red * 0.8)
			K.Grad("u", 0, 0, w, h * 0.22, 120, 8, 6, red * 0.8)
		end
		if fin > 0 then
			surface.SetDrawColor(255, 250, 244, 70 * fin * fin)
			surface.DrawRect(0, 0, w, h)
		end
		draw.NoTexture()
	cam.End2D()
end)

-- the view stretches, trembles, and snaps in on the ground at the end
hook.Add("PostHGCalcView", "hg_death_fall", function(ply, view)
	if F.k <= 0.004 or ply ~= LocalPlayer() or not view or not view.angles then return end
	local k, fin = F.k * cv:GetFloat(), (F.last_k or 0) * cv:GetFloat()
	local t = RealTime()
	view.fov = clamp((view.fov or 90) + 22 * k - 30 * fin - 2.5 * F.beat * k, 40, 135)
	view.angles = Angle(
		view.angles.p + (sin(t * 31) + sin(t * 47.3)) * 0.22 * k,
		view.angles.y + (sin(t * 27.1 + 1) + sin(t * 41.7)) * 0.2 * k,
		view.angles.r + sin(t * 2.3) * 2.2 * k + sin(t * 37) * 0.25 * k)
end)