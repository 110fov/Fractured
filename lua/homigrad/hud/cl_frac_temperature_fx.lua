-- Fractured: what heat and cold look like from the inside. All client-side,
-- nothing networked beyond what the game already sends.
--
--   NEAR FIRE  - a warm glow creeping in from the sides it's on, the air
--                rippling, embers drifting up past you, colours warming.
--                Scales with how big the fires are and how close.
--   ON FIRE    - flames licking up from the bottom of the screen, smoke
--                closing in from the top, a hot pulsing red, heavy embers,
--                the image wobbling with the heat.
--   FREEZING   - frost growing in from the edges as crystal branches that
--                reach further the colder you get, colour draining to blue,
--                your breath fogging in front of you (not while holding it),
--                and the picture shivering in bursts when it's bad.
--
-- Toggle: hg_temperature_fx 0/1

local cvOn = CreateClientConVar("hg_temperature_fx", "1", true, false, "Screen effects for being near fire, on fire and freezing", 0, 1)

local function U(n) return n * ScrH() / 1080 end

local heatK, burnK, coldK = 0, 0, 0 -- shown amounts, eased
local heatTarget = 0
local heatDir = 0 -- -1 left .. 1 right: where the fire is on screen

---------------------------------------------------------------------------
-- what's around you (a cheap scan a few times a second)
---------------------------------------------------------------------------
local SCAN_R = 420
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

---------------------------------------------------------------------------
-- drawing helpers
---------------------------------------------------------------------------
-- a soft glow from one edge (banded, so it needs no gradient textures)
local function EdgeGlow(edge, size, r, g, b, a, bands)
	if a <= 0.5 or size <= 0 then return end
	local sw, sh = ScrW(), ScrH()
	bands = bands or 18
	local step = size / bands
	for i = 0, bands - 1 do
		local f = 1 - i / bands
		surface.SetDrawColor(r, g, b, a * f * f / bands * 2.2)
		local o = math.floor(i * step)
		if edge == "l" then surface.DrawRect(0, 0, o + step, sh)
		elseif edge == "r" then surface.DrawRect(sw - o - step, 0, o + step, sh)
		elseif edge == "t" then surface.DrawRect(0, 0, sw, o + step)
		else surface.DrawRect(0, sh - o - step, sw, o + step) end
	end
end

local circleCache = {}
local function Circle(x, y, r)
	local seg = 20
	local poly = circleCache
	for i = 1, seg do
		local a = (i / seg) * math.pi * 2
		poly[i] = poly[i] or {}
		poly[i].x, poly[i].y = x + math.cos(a) * r, y + math.sin(a) * r
	end
	for i = seg + 1, #poly do poly[i] = nil end
	surface.DrawPoly(poly)
end

local function Noise(t, s)
	return (math.sin(t * 1.7 + s) + math.sin(t * 3.1 + s * 1.3) * 0.5 + math.sin(t * 7.3 + s * 0.7) * 0.25) / 1.75
end

---------------------------------------------------------------------------
-- embers (2D particles)
---------------------------------------------------------------------------
local embers = {}
local emberAcc = 0

local function UpdateEmbers(dt, rate, hot)
	local sw, sh = ScrW(), ScrH()
	emberAcc = emberAcc + rate * dt
	while emberAcc >= 1 and #embers < 160 do
		emberAcc = emberAcc - 1
		-- they come from the side the fire is on (or from below when burning)
		local x
		if hot then
			x = math.Rand(0, sw)
		else
			local c = sw * (0.5 + heatDir * 0.45)
			x = math.Clamp(c + math.Rand(-0.4, 0.4) * sw, 0, sw)
		end
		embers[#embers + 1] = {
			x = x, y = sh + U(10),
			vx = math.Rand(-30, 30) * U(1) + heatDir * U(20), vy = -math.Rand(90, 260) * U(1),
			life = 0, dur = math.Rand(1.2, 2.8), size = math.Rand(1.2, 3.2) * U(1),
			seed = math.Rand(0, 100), bright = math.Rand(0.6, 1),
		}
	end
	if emberAcc > 1 then emberAcc = 1 end
	for i = #embers, 1, -1 do
		local e = embers[i]
		e.life = e.life + dt
		if e.life >= e.dur then
			table.remove(embers, i)
		else
			e.vx = e.vx + math.sin(e.life * 3 + e.seed) * U(60) * dt
			e.x, e.y = e.x + e.vx * dt, e.y + e.vy * dt
		end
	end
end

local function DrawEmbers(alpha)
	for _, e in ipairs(embers) do
		local k = e.life / e.dur
		local fl = 0.65 + 0.35 * math.sin(e.life * 18 + e.seed)
		local a = alpha * e.bright * fl * (1 - k) * math.min(e.life * 4, 1)
		local s = e.size * (1 - k * 0.5)
		surface.SetDrawColor(255, 120, 30, a * 0.25)
		surface.DrawRect(e.x - s * 1.5, e.y - s * 1.5, s * 3, s * 3)
		surface.SetDrawColor(255, 200 - 90 * k, 90 - 60 * k, a)
		surface.DrawRect(e.x - s / 2, e.y - s / 2, s, s)
	end
end

---------------------------------------------------------------------------
-- frost: crystal branches grown once per screen size
---------------------------------------------------------------------------
local frost, frostW, frostH

local function GrowFrost()
	local sw, sh = ScrW(), ScrH()
	frost, frostW, frostH = {}, sw, sh
	local rng = 1337
	local function R()
		rng = (rng * 1103515245 + 12345) % 2147483648
		return rng / 2147483648
	end
	local diag = math.sqrt(sw * sw + sh * sh)

	local function Branch(x, y, ang, len, reach, depth)
		local steps = math.floor(3 + R() * 4)
		for _ = 1, steps do
			local seg = len * (0.6 + R() * 0.6)
			ang = ang + (R() - 0.5) * 0.5
			local nx, ny = x + math.cos(ang) * seg, y + math.sin(ang) * seg
			local nreach = reach + seg / diag
			frost[#frost + 1] = { x, y, nx, ny, reach, nreach, depth }
			-- side shoots, like frost ferns
			if depth < 3 and R() < 0.55 then
				local s = R() < 0.5 and 1 or -1
				Branch(nx, ny, ang + s * (0.6 + R() * 0.5), len * 0.55, nreach, depth + 1)
			end
			x, y, reach = nx, ny, nreach
		end
	end

	-- seeds along the edges, thicker towards the corners
	local seeds = 70
	for i = 1, seeds do
		local t = R()
		local cornerBias = (R() < 0.6)
		local edge = math.floor(R() * 4)
		local x, y, ang
		if cornerBias then t = (t < 0.5) and (t * t * 2) or (1 - (1 - t) * (1 - t) * 2) end
		if edge == 0 then x, y, ang = t * sw, 0, math.pi / 2
		elseif edge == 1 then x, y, ang = t * sw, sh, -math.pi / 2
		elseif edge == 2 then x, y, ang = 0, t * sh, 0
		else x, y, ang = sw, t * sh, math.pi end
		-- corners reach further in
		local corner = math.abs(t - 0.5) * 2
		Branch(x, y, ang + (R() - 0.5) * 0.9, U(26) + U(30) * corner * R(), 0, 0)
	end
end

local function DrawFrost(cold, now)
	if not frost or frostW ~= ScrW() or frostH ~= ScrH() then GrowFrost() end
	-- how far in the frost has grown (fraction of the screen diagonal)
	local front = 0.03 + 0.2 * cold
	for _, s in ipairs(frost) do
		local r0, r1 = s[5], s[6]
		if r0 < front then
			local x2, y2 = s[3], s[4]
			if r1 > front then
				local f = (front - r0) / math.max(r1 - r0, 1e-4)
				x2, y2 = Lerp(f, s[1], s[3]), Lerp(f, s[2], s[4])
			end
			local edgeFade = math.Clamp((front - r0) / 0.04, 0, 1)
			local a = (150 - s[7] * 30) * edgeFade * math.min(cold * 2.5, 1)
			surface.SetDrawColor(225, 240, 255, a)
			surface.DrawLine(s[1], s[2], x2, y2)
			if s[7] == 0 then
				surface.SetDrawColor(200, 225, 255, a * 0.45)
				surface.DrawLine(s[1] + 1, s[2], x2 + 1, y2)
			end
		end
	end
	-- glints on the ice
	local tick = math.floor(now * 3)
	for i = 1, math.floor(6 + cold * 10) do
		local s = frost[((tick * 37 + i * 131) % #frost) + 1]
		if s and s[5] < front then
			local tw = math.abs(math.sin(now * 4 + i))
			surface.SetDrawColor(255, 255, 255, 200 * tw * cold)
			local gx, gy = s[1], s[2]
			surface.DrawRect(gx - 1, gy - U(4), 2, U(8))
			surface.DrawRect(gx - U(4), gy - 1, U(8), 2)
		end
	end
end

---------------------------------------------------------------------------
-- breath fog
---------------------------------------------------------------------------
local puffs = {}
local nextBreath = 0

local function UpdateBreath(dt, cold, holding, now)
	if cold > 0.12 and not holding and now >= nextBreath then
		nextBreath = now + math.Rand(2.6, 3.6) * (1 - cold * 0.35)
		puffs[#puffs + 1] = { t = 0, dur = math.Rand(1.4, 2), x = math.Rand(-0.06, 0.06), k = cold }
	end
	for i = #puffs, 1, -1 do
		local p = puffs[i]
		p.t = p.t + dt
		if p.t >= p.dur then table.remove(puffs, i) end
	end
end

local function DrawBreath()
	local sw, sh = ScrW(), ScrH()
	draw.NoTexture()
	for _, p in ipairs(puffs) do
		local k = p.t / p.dur
		-- it blows out, rises and spreads, then thins away
		local grow = 1 - (1 - math.min(k * 2, 1)) ^ 2
		local cx = sw * (0.5 + p.x) + math.sin(k * 3) * U(20)
		local cy = sh * (1.02 - 0.22 * grow)
		local r = U(90) + U(260) * grow
		local a = 22 * p.k * math.min(k * 6, 1) * (1 - k)
		for j = 0, 3 do
			surface.SetDrawColor(235, 240, 248, a)
			Circle(cx + math.sin(j * 2.1 + k * 2) * r * 0.25, cy + math.cos(j * 1.7) * r * 0.12, r * (0.55 + j * 0.18))
		end
	end
end

---------------------------------------------------------------------------
-- flames for when you're burning
---------------------------------------------------------------------------
local function DrawFlames(burn, now)
	local sw, sh = ScrW(), ScrH()
	local n = 26
	local colW = sw / n
	for i = 0, n do
		local s = i * 1.913
		local h = sh * (0.12 + 0.2 * burn) * (0.55 + 0.45 * (Noise(now * 2.2, s) + 1) / 2)
		-- the sides of the screen burn higher, the middle stays clearer
		local edge = math.abs(i / n - 0.5) * 2
		h = h * (0.55 + 0.6 * edge)
		local x = i * colW + Noise(now * 1.3, s * 2) * colW * 0.5 - colW * 0.4
		local bands = 12
		for b = 0, bands - 1 do
			local f = b / bands -- 0 at the bottom, 1 at the tip
			local bh = h / bands
			local w = colW * 1.8 * (1 - f * 0.75)
			local sway = math.sin(now * 6 + s + f * 3) * colW * 0.25 * f
			local r, g, bl = 255, 230 - 170 * f, 120 - 110 * f
			surface.SetDrawColor(r, g, bl, (90 - 80 * f) * burn)
			surface.DrawRect(x + (colW * 1.8 - w) / 2 + sway, sh - (b + 1) * bh, w, bh + 1)
		end
	end
end

---------------------------------------------------------------------------
-- main
---------------------------------------------------------------------------
local lastT = RealTime()
local shiverAt, shiverUntil = 0, 0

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
	burnK = math.Approach(burnK, wantBurn, dt * (wantBurn > burnK and 3 or 0.7))
	coldK = math.Approach(coldK, wantCold, dt * 0.25)
	local heat = math.max(heatK, burnK * 0.8)

	if heat < 0.01 and burnK < 0.01 and coldK < 0.01 and #embers == 0 and #puffs == 0 then return end

	-- colour: warmer and punchier near fire, washed-out blue when freezing
	if heat > 0.01 or coldK > 0.01 then
		local flick = 0.85 + 0.15 * Noise(now * 3, 7)
		DrawColorModify({
			["$pp_colour_addr"] = 0.03 * heat * flick + 0.05 * burnK * flick,
			["$pp_colour_addg"] = 0.008 * heat * flick,
			["$pp_colour_addb"] = 0.03 * coldK,
			["$pp_colour_brightness"] = 0.02 * burnK * flick - 0.02 * coldK,
			["$pp_colour_contrast"] = 1 + 0.08 * heat + 0.05 * coldK,
			["$pp_colour_colour"] = math.max(0.2, 1 + 0.15 * heat - 0.55 * coldK),
			["$pp_colour_mulr"] = 0,
			["$pp_colour_mulg"] = 0,
			["$pp_colour_mulb"] = 0.2 * coldK,
		})
	end

	-- the air ripples in the heat
	if heat > 0.05 then
		DrawMaterialOverlay("effects/water_warp01", 0.012 * heat + 0.02 * burnK)
	end

	-- shivering: the picture jolts in bursts when it's bad
	if coldK > 0.35 and alive then
		if now >= shiverAt then
			shiverAt = now + math.Rand(1.5, 4) * (1.4 - coldK)
			shiverUntil = now + math.Rand(0.4, 0.9)
		end
		local amt = (now < shiverUntil and 1 or 0.15) * (coldK - 0.3) * U(4)
		if amt > 0.2 then
			render.UpdateScreenEffectTexture()
			local dx, dy = math.sin(now * 61) * amt, math.cos(now * 53) * amt * 0.6
			local over = amt * 2
			render.DrawTextureToScreenRect(render.GetScreenEffectTexture(), dx - over, dy - over, ScrW() + over * 2, ScrH() + over * 2)
		end
	end

	cam.Start2D()
		local sw, sh = ScrW(), ScrH()

		-- near fire: warmth from the side it's on, flickering
		if heatK > 0.01 then
			local flick = 0.8 + 0.2 * Noise(now * 4, 3)
			local a = 150 * heatK * flick
			EdgeGlow("l", sw * 0.32 * heatK, 255, 110, 30, a * math.Clamp(1 - heatDir, 0.25, 1.6))
			EdgeGlow("r", sw * 0.32 * heatK, 255, 110, 30, a * math.Clamp(1 + heatDir, 0.25, 1.6))
			EdgeGlow("b", sh * 0.35 * heatK, 255, 140, 40, a * 0.8)
		end

		-- on fire
		if burnK > 0.01 then
			local pulse = 0.75 + 0.25 * math.sin(now * 7) * math.sin(now * 3.3)
			-- smoke closing in from the top
			EdgeGlow("t", sh * 0.45 * burnK, 25, 20, 18, 230 * burnK, 22)
			-- hot red at the edges
			EdgeGlow("l", sw * 0.25, 255, 60, 10, 170 * burnK * pulse)
			EdgeGlow("r", sw * 0.25, 255, 60, 10, 170 * burnK * pulse)
			DrawFlames(burnK, now)
			-- the whole view flushes hot now and then
			surface.SetDrawColor(255, 90, 20, 18 * burnK * pulse)
			surface.DrawRect(0, 0, sw, sh)
		end

		-- embers
		UpdateEmbers(dt, heatK * 18 + burnK * 70, burnK > 0.3)
		DrawEmbers(255 * math.min(heat * 1.5 + 0.2, 1))

		-- freezing
		if coldK > 0.01 then
			EdgeGlow("l", sw * 0.18 * coldK + U(30), 170, 205, 245, 140 * coldK)
			EdgeGlow("r", sw * 0.18 * coldK + U(30), 170, 205, 245, 140 * coldK)
			EdgeGlow("t", sh * 0.2 * coldK + U(20), 190, 215, 250, 120 * coldK)
			EdgeGlow("b", sh * 0.2 * coldK + U(20), 190, 215, 250, 120 * coldK)
			DrawFrost(coldK, now)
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
