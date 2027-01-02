-- Fractured: what heat and cold look like from the inside. All client-side,
-- nothing networked beyond what the game already sends.
--
--   NEAR FIRE  - barely there: a faint warm edge on the side the fire is on and
--                an ember now and then. Maps are full of furnaces.
--   ON FIRE    - a thick cloudy orange vignette closing in from every edge,
--                slowly churning and breathing, darker smoke at the top.
--   FREEZING   - an icy blue-white mist creeping in from the edges, colour
--                draining towards blue, your breath fogging in front of you
--                (not while holding it), the picture shivering when it's bad.
--
-- Everything is drawn with only smooth gradient textures and an additive
-- glow sprite, kept to the edges: nothing with a hard edge, no warping.
--
-- Toggle: hg_temperature_fx 0/1
-- Preview: temperature_fx_test heat|burn|cold <0-1> | off

local cvOn = CreateClientConVar("hg_temperature_fx", "1", true, false, "Screen effects for being near fire, on fire and freezing", 0, 1)

local function U(n) return n * ScrH() / 1080 end

local heatK, burnK, coldK = 0, 0, 0 -- shown amounts, eased
local heatTarget = 0
local heatDir = 0 -- -1 left .. 1 right: where the fire is on screen

---------------------------------------------------------------------------
-- what's around you (a cheap scan a few times a second)
---------------------------------------------------------------------------
local NEAR = 0.15 -- how much of the burning look a fire beside you gets at most
local SCAN_R = 300
local nextScan = 0

local function FireSize(ent)
	local cls = ent:GetClass()
	if cls == "vfire" then
		return ent.GetFireState and (ent:GetFireState() or 1) / 7 or 0.3
	elseif cls == "vfire_cluster" or cls == "vfire_ball" then
		return 0.5
	elseif cls == "env_fire" or cls == "entityflame" or cls == "_firesmoke" then
		return 0.45
	elseif ent:IsOnFire() then
		return 0.35
	end
end

local function Scan(lply, body)
	local eye = lply:EyePos()
	local right = lply:EyeAngles():Right()
	local total, side = 0, 0
	for _, ent in ipairs(ents.FindInSphere(eye, SCAN_R)) do
		if ent ~= lply and ent ~= body and IsValid(ent) and not ent:IsDormant() then
			local size = FireSize(ent)
			-- fires on your own body count as "on fire", not "near fire"
			if size and ent:GetParent() ~= body and ent:GetParent() ~= lply then
				local d = ent:WorldSpaceCenter():Distance(eye)
				local reach = SCAN_R * (0.45 + 0.55 * size)
				local w = (0.35 + 0.65 * size) * math.Clamp(1 - d / reach, 0, 1) ^ 1.5
				if w > 0 then
					total = total + w
					local dir = ent:WorldSpaceCenter() - eye
					dir:Normalize()
					side = side + dir:Dot(right) * w
				end
			end
		end
	end
	heatTarget = math.min(total * 1.3, 1)
	heatDir = total > 0 and math.Clamp(side / total, -1, 1) or 0
end

local function OnFire(lply, body)
	if lply:IsOnFire() or (IsValid(body) and body:IsOnFire()) then return true end
	-- vFire puts its flames on the body as children
	local fires = IsValid(body) and body.fires
	if fires then
		for f in pairs(fires) do
			if IsValid(f) then return true end
		end
	end
	-- the burn system stamps this every moment you are burning
	return CurTime() - lply:GetNW2Float("hg_burn_last", -100000) < 0.8
end

local function Noise(t, s)
	return (math.sin(t * 1.7 + s) + math.sin(t * 3.1 + s * 1.3) * 0.5 + math.sin(t * 7.3 + s * 0.7) * 0.25) / 1.75
end

---------------------------------------------------------------------------
-- soft drawing: smooth edge gradients and drifting smoke clouds
---------------------------------------------------------------------------
local gradL = hg.GradMat("vgui/gradient-l") -- solid at the left, fading right
local gradR = hg.GradMat("vgui/gradient-r")
local gradU = hg.GradMat("vgui/gradient-u") -- solid at the top, fading down
local gradD = hg.GradMat("vgui/gradient-d")

-- the soft round light used for glows, embers and mist. It's an additive
-- sprite (black = nothing), so it can never show a hard edge.
local glow = Material("sprites/light_glow02_add")
-- a smooth vignette: each edge fades in over `size`, weighted per side
local function Vignette(size, r, g, b, a, wl, wr, wt, wb)
	if a <= 0.5 then return end
	local sw, sh = ScrW(), ScrH()
	local sx, sy = size * sw, size * sh
	surface.SetMaterial(gradL) surface.SetDrawColor(r, g, b, a * (wl or 1)) surface.DrawTexturedRect(0, 0, sx, sh)
	surface.SetMaterial(gradR) surface.SetDrawColor(r, g, b, a * (wr or 1)) surface.DrawTexturedRect(sw - sx, 0, sx, sh)
	surface.SetMaterial(gradU) surface.SetDrawColor(r, g, b, a * (wt or 1)) surface.DrawTexturedRect(0, 0, sw, sy)
	surface.SetMaterial(gradD) surface.SetDrawColor(r, g, b, a * (wb or 1)) surface.DrawTexturedRect(0, sh - sy, sw, sy)
end

-- a vignette that churns: each edge is several gradient layers whose depth
-- swells and shrinks slowly on its own rhythm, so the edge rolls like smoke
-- instead of sitting still. Only smooth gradient textures are used.
local function SoftVignette(base, r, g, b, a, now, speed, wl, wr, wt, wb, seed)
	if a <= 0.5 then return end
	seed = seed or 0
	for layer = 1, 3 do
		local s = seed + layer * 7.3
		local function D(k) return base * (0.6 + layer * 0.25) * (1 + 0.22 * Noise(now * 0.35 * speed + k, s)) end
		local la = a * (0.55 - layer * 0.12)
		local sw, sh = ScrW(), ScrH()
		local l, rr, u, d = D(1) * sw, D(2) * sw, D(3) * sh, D(4) * sh
		surface.SetMaterial(gradL) surface.SetDrawColor(r, g, b, la * (wl or 1)) surface.DrawTexturedRect(0, 0, l, sh)
		surface.SetMaterial(gradR) surface.SetDrawColor(r, g, b, la * (wr or 1)) surface.DrawTexturedRect(sw - rr, 0, rr, sh)
		surface.SetMaterial(gradU) surface.SetDrawColor(r, g, b, la * (wt or 1)) surface.DrawTexturedRect(0, 0, sw, u)
		surface.SetMaterial(gradD) surface.SetDrawColor(r, g, b, la * (wb or 1)) surface.DrawTexturedRect(0, sh - d, sw, d)
	end
end
-- puffs of soft light round the screen edge (additive glow sprites); each
-- layer gets its own set so the fire and the frost don't share a pattern
local function MakePuffs(n, seed)
	local rng = seed
	local function R()
		rng = (rng * 1103515245 + 12345) % 2147483648
		return rng / 2147483648
	end
	local t = {}
	for i = 1, n do
		t[i] = {
			ang = (i - 1 + R() * 0.8) / n * math.pi * 2,
			size = 0.7 + R() * 0.7,
			drift = R() * 100,
			a = 0.55 + R() * 0.45,
		}
	end
	return t
end
local firePuffs = MakePuffs(22, 1337)
local frostPuffs = MakePuffs(22, 777)

-- glows round the edge of the screen, reaching in by `reach` (0..1);
-- weight(dx, dy) lets one side be heavier (dx/dy: -1..1 screen direction).
-- The sprite is additive: brightness comes from the colour, so it's scaled
-- by the strength as well as the alpha.
local function Glows(puffs, reach, scale, r, g, b, k, now, speed, weight)
	if k <= 0.005 then return end
	local sw, sh = ScrW(), ScrH()
	local cx, cy = sw / 2, sh / 2
	surface.SetMaterial(glow)
	for _, p in ipairs(puffs) do
		local ang = p.ang + math.sin(now * 0.07 * speed + p.drift) * 0.1
		local dx, dy = math.cos(ang), math.sin(ang)
		local breathe = 1 + 0.08 * math.sin(now * 0.6 * speed + p.drift)
		local edge = 1.02 - reach * 0.18 * breathe
		local x = cx + dx * sw * 0.5 * edge + math.sin(now * 0.25 * speed + p.drift) * U(30)
		local y = cy + dy * sh * 0.5 * edge + math.cos(now * 0.2 * speed + p.drift * 1.3) * U(22)
		local size = sh * scale * p.size * (0.8 + 0.2 * reach) * breathe
		local w = weight and weight(dx, dy) or 1
		local f = math.Clamp(k * p.a * w * (0.8 + 0.2 * math.sin(now * 1.3 * speed + p.drift * 2)), 0, 1)
		if f > 0.005 then
			surface.SetDrawColor(r * f, g * f, b * f, 255 * f)
			surface.DrawTexturedRect(x - size / 2, y - size / 2, size, size)
		end
	end
end
local function Additive(on)
	if on then
		render.OverrideBlend(true, BLEND_SRC_ALPHA, BLEND_ONE, BLENDFUNC_ADD)
	else
		render.OverrideBlend(false)
	end
end

---------------------------------------------------------------------------
-- embers (soft glowing specks floating up)
---------------------------------------------------------------------------
local embers = {}
local emberAcc = 0

local function UpdateEmbers(dt, rate, hot)
	local sw, sh = ScrW(), ScrH()
	emberAcc = emberAcc + rate * dt
	while emberAcc >= 1 and #embers < 90 do
		emberAcc = emberAcc - 1
		-- from the side the fire is on, or from anywhere below when burning
		local x
		if hot then
			x = math.Rand(0, sw)
		else
			local c = sw * (0.5 + heatDir * 0.45)
			x = math.Clamp(c + math.Rand(-0.4, 0.4) * sw, 0, sw)
		end
		embers[#embers + 1] = {
			x = x, y = sh + U(10),
			vx = math.Rand(-30, 30) * U(1) + heatDir * U(20), vy = -math.Rand(70, 200) * U(1),
			life = 0, dur = math.Rand(1.4, 3), size = math.Rand(5, 12) * U(1),
			seed = math.Rand(0, 100), bright = math.Rand(0.5, 1),
		}
	end
	if emberAcc > 1 then emberAcc = 1 end
	for i = #embers, 1, -1 do
		local e = embers[i]
		e.life = e.life + dt
		if e.life >= e.dur then
			table.remove(embers, i)
		else
			e.vx = e.vx + math.sin(e.life * 2.5 + e.seed) * U(50) * dt
			e.x, e.y = e.x + e.vx * dt, e.y + e.vy * dt
		end
	end
end

local function DrawEmbers(alpha)
	if #embers == 0 then return end
	surface.SetMaterial(glow)
	for _, e in ipairs(embers) do
		local k = e.life / e.dur
		local fl = 0.7 + 0.3 * math.sin(e.life * 14 + e.seed)
		local a = alpha * e.bright * fl * (1 - k) * math.min(e.life * 3, 1)
		local s = e.size * (1 - k * 0.4)
		surface.SetDrawColor(255, 150 - 50 * k, 50, a)
		surface.DrawTexturedRect(e.x - s, e.y - s, s * 2, s * 2)
	end
end

---------------------------------------------------------------------------
-- breath fog (soft puffs, not discs)
---------------------------------------------------------------------------
local puffs = {}
local nextBreath = 0

local function UpdateBreath(dt, cold, holding, now)
	if cold > 0.12 and not holding and now >= nextBreath then
		nextBreath = now + math.Rand(2.6, 3.6) * (1 - cold * 0.35)
		puffs[#puffs + 1] = { t = 0, dur = math.Rand(1.6, 2.2), x = math.Rand(-0.06, 0.06), k = cold, rot = math.Rand(0, 360) }
	end
	for i = #puffs, 1, -1 do
		local p = puffs[i]
		p.t = p.t + dt
		if p.t >= p.dur then table.remove(puffs, i) end
	end
end

local function DrawBreath()
	local sw, sh = ScrW(), ScrH()
	for _, p in ipairs(puffs) do
		local k = p.t / p.dur
		-- it blows out, rises and spreads, then thins away
		local grow = 1 - (1 - math.min(k * 2, 1)) ^ 2
		local cx = sw * (0.5 + p.x) + math.sin(k * 3) * U(20)
		local cy = sh * (1.05 - 0.22 * grow)
		local r = U(260) + U(520) * grow
		local f = 0.22 * p.k * math.min(k * 5, 1) * (1 - k)
		surface.SetMaterial(glow)
		surface.SetDrawColor(235 * f, 242 * f, 250 * f, 255 * f)
		surface.DrawTexturedRect(cx - r / 2, cy - r * 0.3, r, r * 0.6)
	end
end

---------------------------------------------------------------------------
-- main
---------------------------------------------------------------------------
local lastT = RealTime()

hook.Add("RenderScreenspaceEffects", "FracTemperatureFX", function()
	local now = RealTime()
	local dt = math.Clamp(now - lastT, 0, 0.1)
	lastT = now
	if not cvOn:GetBool() then heatK, burnK, coldK = 0, 0, 0 return end

	local lply = LocalPlayer()
	local alive = IsValid(lply) and lply:Alive()
	local body = alive and (hg.GetCurrentCharacter and hg.GetCurrentCharacter(lply) or lply) or nil
	local org = alive and lply.organism or nil

	-- what it should be
	local wantBurn, wantCold = 0, 0
	if alive then
		if now >= nextScan then
			nextScan = now + 0.2
			Scan(lply, body)
		end
		wantBurn = OnFire(lply, body) and 1 or 0
		local temp = org and org.temperature or 36.7
		wantCold = math.Clamp((36.2 - temp) / 6.2, 0, 1)
	else
		heatTarget = 0
	end

	-- eased: fire flares up fast and dies down slowly, cold creeps both ways
	heatK = math.Approach(heatK, heatTarget, dt * (heatTarget > heatK and 1.6 or 0.6))
	burnK = math.Approach(burnK, wantBurn, dt * (wantBurn > burnK and 2.5 or 0.7))
	coldK = math.Approach(coldK, wantCold, dt * 0.25)
	local heat = math.max(heatK * 0.25, burnK * 0.8)

	if heat < 0.01 and burnK < 0.01 and coldK < 0.01 and #embers == 0 and #puffs == 0 then return end

	-- colour: a touch warmer near fire, washed-out blue when freezing
	if heat > 0.01 or coldK > 0.01 then
		DrawColorModify({
			["$pp_colour_addr"] = 0.02 * heat,
			["$pp_colour_addg"] = 0.006 * heat,
			["$pp_colour_addb"] = 0.025 * coldK,
			["$pp_colour_brightness"] = -0.015 * coldK,
			["$pp_colour_contrast"] = 1 + 0.03 * heat + 0.04 * coldK,
			["$pp_colour_colour"] = math.max(0.3, 1 + 0.08 * heat - 0.5 * coldK),
			["$pp_colour_mulr"] = 0,
			["$pp_colour_mulg"] = 0,
			["$pp_colour_mulb"] = 0.15 * coldK,
		})
	end

	-- shivering: the picture shakes with the body, only in the worst of a shudder (organism/sh_shiver.lua)
	local shudder = lply.hgShiver and lply.hgShiver.k or 0
	if coldK > 0.5 and alive and shudder > 0.5 then
		local amt = (shudder - 0.5) * 2 * (coldK - 0.3) * U(2)
		if amt > 0.2 then
			render.UpdateScreenEffectTexture()
			local dx, dy = math.sin(now * 61) * amt, math.cos(now * 53) * amt * 0.6
			local over = amt * 2
			render.DrawTextureToScreenRect(render.GetScreenEffectTexture(), dx - over, dy - over, ScrW() + over * 2, ScrH() + over * 2)
		end
	end

	cam.Start2D()
		-- fire: one warm cloud layer. Near a fire it gathers on that side;
		-- on fire it surrounds you, thicker, breathing faster
		local fire = math.max(heatK * NEAR, burnK)
		if fire > 0.01 then
			local flick = 0.85 + 0.15 * Noise(now * 2, 3)
			local around = burnK
			local function side(dx, dy)
				-- on fire: everywhere (a bit heavier low down); near fire: the fire's side
				local near = math.Clamp(0.35 + dx * heatDir * 0.9 + math.max(dy, 0) * 0.4, 0, 1.4)
				return Lerp(around, near, 0.8 + math.max(dy, 0) * 0.35)
			end
			local speed = 1 + burnK * 1.5

			-- on fire: a dark smoky shade rolling along the top edge first, so
			-- the orange sits under it
			if burnK > 0.01 then
				SoftVignette(0.2 + 0.1 * burnK, 30, 18, 12, 170 * burnK, now, 0.7, 0, 0, 1, 0, 11)
			end

			-- deep orange haze at the edges: churning gradient layers
			SoftVignette(Lerp(burnK, 0.13, 0.38), 225, 85, 15, 220 * fire * flick, now, speed,
				side(-1, 0), side(1, 0), side(0, -1) * 0.7, side(0, 1), 3)

			-- warm light breathing round the edges (soft additive glows)
			Glows(firePuffs, fire, 0.7, 255, 120, 30, 0.55 * fire * flick, now, speed, side)
		end

		-- embers drifting up
		UpdateEmbers(dt, heatK * 1.5 + burnK * 30, burnK > 0.3)
		Additive(true)
		DrawEmbers(255 * math.min(heat * 1.5 + 0.2, 1) * Lerp(burnK, 0.6, 1))
		Additive(false)

		-- freezing: icy mist, a cold blue edge, pale frost clouds over it
		if coldK > 0.01 then
			SoftVignette(0.18 + 0.2 * coldK, 70, 120, 190, 200 * coldK, now, 0.6, 1, 1, 1, 1, 21)
			Glows(frostPuffs, coldK, 0.65, 170, 205, 245, 0.35 * coldK, now, 0.5)
		end
		local holding = org and org.holdingbreath or false
		UpdateBreath(dt, alive and coldK or 0, holding, now)
		if #puffs > 0 then DrawBreath() end
	cam.End2D()
end)

-- temperature_fx_test heat|burn|cold <0-1> | off : preview the effects
local test
concommand.Add("temperature_fx_test", function(_, _, args)
	local kind, v = args[1], tonumber(args[2] or "1") or 1
	if not kind or kind == "off" then test = nil print("[temperature fx] test off") return end
	test = { kind = kind, v = math.Clamp(v, 0, 1) }
	print("[temperature fx] showing " .. kind .. " at " .. test.v .. " (temperature_fx_test off to stop)")
end)
hook.Add("Think", "FracTemperatureFX_Test", function()
	if not test then return end
	if test.kind == "heat" then heatTarget = test.v heatDir = math.sin(RealTime() * 0.5) nextScan = RealTime() + 1
	elseif test.kind == "burn" then burnK = test.v
	elseif test.kind == "cold" then coldK = test.v end
end)
