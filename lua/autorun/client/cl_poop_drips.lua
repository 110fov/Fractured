-- Poop hit overlay.
--
-- A wet brown splatter is thrown onto the "camera", hangs there for a moment
-- and then runs down the screen in drips before fading away.
--
-- This is drawn entirely with soft-shaded polys so it needs no textures at all
-- (the old bird-poop decal images are gone). It is painted in HUDPaintBackground
-- so the crosshair and the rest of the HUD stay readable on top of it.
--
-- It only ever starts from HG_PoopSplat, which the server sends exclusively to
-- the player a poop actually landed on. Ground splashes, nearby players and the
-- thrower never receive it.

local splat = {
	start = 0,
	finish = 0,
	duration = 5,
	blobs = {},
	drips = {},
	drops = {},
}

local POLY_N = 14
local polyBuf = {}
for i = 1, POLY_N do polyBuf[i] = { x = 0, y = 0 } end

-- One shared buffer for drawing a circle; SoftDisc stamps many of these to
-- build a smooth radial falloff instead of a hard-edged blob.
local function FillCircle(cx, cy, radius)
	for i = 1, POLY_N do
		local a = (i - 1) / POLY_N * math.pi * 2
		local v = polyBuf[i]
		v.x = cx + math.cos(a) * radius
		v.y = cy + math.sin(a) * radius
	end
	draw.NoTexture()
	surface.DrawPoly(polyBuf)
end

-- Layered discs: an outer glow ring plus a dense core. Stacking several low
-- alpha discs gives the soft, liquid edge that a single DrawPoly cannot.
local RING_STEPS = { 1.00, 0.74, 0.48 }

local function SoftDisc(cx, cy, radius, r, g, b, alpha, rings)
	rings = rings or #RING_STEPS
	if radius < 0.7 or alpha <= 0.004 then return end
	for i = 1, rings do
		local scale = RING_STEPS[i]
		surface.SetDrawColor(r, g, b, alpha)
		FillCircle(cx, cy, radius * scale)
	end
end

local function Hash(n)
	return math.abs(math.sin(n * 12.9898) * 43758.5453) % 1
end

local function EaseOut(t)
	t = math.Clamp(t, 0, 1)
	return 1 - (1 - t) ^ 3
end

local function AddBlob(x, y, radius, tone)
	-- Ragged silhouette: a handful of offset lobes, each a little smaller than
	-- the parent blob.
	local lobes = {}
	local count = math.random(3, 4)
	for i = 1, count do
		local ang = (i - 1) / count * math.pi * 2 + math.Rand(-0.45, 0.45)
		local dist = radius * math.Rand(0.10, 0.42)
		lobes[i] = {
			ox = math.cos(ang) * dist,
			oy = math.sin(ang) * dist,
			rr = radius * math.Rand(0.50, 0.92),
		}
	end

	splat.blobs[#splat.blobs + 1] = {
		x = x,
		y = y,
		r = radius,
		tone = tone or 1,
		lobes = lobes,
		phase = math.Rand(0, math.pi * 2),
	}
end

local function BuildSplat(impactX, impactY)
	splat.blobs = {}
	splat.drips = {}
	splat.drops = {}

	local w, h = ScrW(), ScrH()
	local edge = math.min(w, h)
	local mainR = edge * math.Rand(0.062, 0.085)

	-- Central mass.
	AddBlob(impactX, impactY, mainR, 1)

	-- Medium splats thrown outward from the impact.
	for i = 1, math.random(3, 5) do
		local ang = math.Rand(0, math.pi * 2)
		local dist = mainR * math.Rand(0.85, 2.1)
		local bx = impactX + math.cos(ang) * dist
		local by = impactY + math.sin(ang) * dist * 0.8
		-- Do not let satellites crawl too far down over the crosshair.
		by = math.min(by, h * 0.52)
		AddBlob(bx, by, mainR * math.Rand(0.24, 0.52), math.Rand(0.8, 1.05))
	end

	-- Fine spatter around the edge.
	for i = 1, math.random(5, 8) do
		local ang = math.Rand(0, math.pi * 2)
		local dist = mainR * math.Rand(1.6, 3.9)
		local bx = impactX + math.cos(ang) * dist
		local by = math.Clamp(impactY + math.sin(ang) * dist * 0.7, h * 0.02, h * 0.58)
		AddBlob(bx, by, mainR * math.Rand(0.07, 0.17), math.Rand(0.7, 1.0))
	end

	-- Runs that sag down from the underside of the mass.
	for i = 1, math.random(3, 5) do
		local bx = impactX + math.Rand(-1.0, 1.0) * mainR
		local by = impactY + mainR * math.Rand(0.25, 0.8)
		splat.drips[#splat.drips + 1] = {
			x = bx,
			y = by,
			w = mainR * math.Rand(0.055, 0.13),
			len = h * math.Rand(0.10, 0.30),
			speed = math.Rand(0.45, 0.95),
			delay = math.Rand(0, 0.35),
			sway = math.Rand(0.3, 1.4),
			phase = math.Rand(0, math.pi * 2),
		}
	end

	-- Airborne droplets, flung out and pulled down by gravity.
	for i = 1, math.random(7, 11) do
		local ang = math.Rand(0, math.pi * 2)
		local spd = edge * math.Rand(0.22, 0.7)
		splat.drops[#splat.drops + 1] = {
			x = impactX,
			y = impactY,
			vx = math.cos(ang) * spd,
			vy = math.sin(ang) * spd * 0.55 - edge * 0.06,
			r = mainR * math.Rand(0.035, 0.09),
			delay = math.Rand(0, 0.08),
			life = math.Rand(0.5, 0.9),
		}
	end
end

local function ScreenImpact(thrower)
	local w, h = ScrW(), ScrH()
	local x = w * math.Rand(0.30, 0.70)
	local y = h * math.Rand(0.16, 0.26)

	-- If the thrower is visible, land the splat on their side of the screen so
	-- the hit feels directional instead of always dead centre.
	if IsValid(thrower) and thrower.EyePos then
		local scr = thrower:EyePos():ToScreen()
		local sx, sy = scr.x, scr.y
		if sx and sy and sx > 0 and sx < w and sy > 0 and sy < h then
			x = math.Clamp(sx, w * 0.22, w * 0.78)
		end
	end

	return x, y
end

net.Receive("HG_PoopSplat", function()
	local duration = net.ReadFloat()
	local thrower = net.ReadEntity()

	local x, y = ScreenImpact(thrower)
	BuildSplat(x, y)

	splat.start = CurTime()
	splat.duration = math.Clamp(duration or 5, 1, 12)
	splat.finish = splat.start + splat.duration
end)

local function ResetSplat()
	splat.start = 0
	splat.finish = 0
	splat.blobs = {}
	splat.drips = {}
	splat.drops = {}
end

hook.Add("PlayerSpawn", "HGPoopOverlayReset", function(ply)
	if ply == LocalPlayer() then ResetSplat() end
end)

hook.Add("PlayerDeath", "HGPoopOverlayReset", function(ply)
	if ply == LocalPlayer() then ResetSplat() end
end)

-- A tapered vertical run: several slices so the width follows the drip and the
-- edges stay soft. Offsets let each drip wobble slightly as it grows.
local function DrawRun(x, y, len, topWidth, bottomWidth, sway, phase, elapsed, strength)
	local segs = 7
	local prevX, prevY = x, y
	for i = 1, segs do
		local t = i / segs
		local yy = y + len * t
		local wob = math.sin(elapsed * 1.4 + phase + t * 2.2) * sway * t
		local xx = x + wob
		local wdt = topWidth + (bottomWidth - topWidth) * t

		local dx0, dy0 = prevX, prevY
		local dx1, dy1 = xx, yy

		-- Soft outer edge.
		surface.SetDrawColor(66, 42, 20, 40 * strength)
		surface.DrawRect(dx0 - wdt * 0.95, dy0, wdt * 1.9, (dy1 - dy0) + 1)
		-- Body.
		surface.SetDrawColor(78, 50, 24, 130 * strength)
		surface.DrawRect(dx0 - wdt * 0.55, dy0, wdt * 1.1, (dy1 - dy0) + 1)
		-- Dark wet core.
		surface.SetDrawColor(52, 32, 14, 150 * strength)
		surface.DrawRect(dx0 - wdt * 0.26, dy0, wdt * 0.52, (dy1 - dy0) + 1)
		-- Glossy highlight down one side.
		surface.SetDrawColor(140, 103, 62, 40 * strength)
		surface.DrawRect(dx0 - wdt * 0.30, dy0, wdt * 0.18, (dy1 - dy0) + 1)

		prevX, prevY = xx, yy
	end
end

hook.Add("HUDPaintBackground", "HG_PoopSplat", function()
	local now = CurTime()
	if now >= splat.finish or splat.start <= 0 then return end

	local w, h = ScrW(), ScrH()
	local edge = math.min(w, h)
	local elapsed = now - splat.start
	local remain = splat.finish - now

	local appear = math.Clamp(elapsed / 0.11, 0, 1)
	local fade = math.Clamp(remain / 1.5, 0, 1)
	local strength = EaseOut(appear) * EaseOut(fade)
	if strength <= 0.004 then return end

	-- Splat "lands": starts a touch oversized and settles.
	local settle = 1.0 + 0.22 * (1 - EaseOut(math.Clamp(elapsed / 0.18, 0, 1)))
	local pulse = 1 + 0.008 * math.sin(now * 2.3)

	-- Very soft vignette so the edges of the view feel smeared, without
	-- tinting the whole screen brown (that looked like a broken filter).
	local bands = 8
	local maxInset = edge * 0.16 * strength
	local thick = maxInset / bands
	for i = 1, bands do
		local t = (i - 1) / bands
		local inset = maxInset * t
		local alpha = 44 * (1 - t) ^ 2.2 * strength
		if alpha > 0.5 then
			surface.SetDrawColor(40, 25, 11, alpha)
			surface.DrawRect(0, inset, w, thick + 1)
			surface.DrawRect(0, h - inset - thick - 1, w, thick + 1)
			surface.DrawRect(inset, 0, thick + 1, h)
			surface.DrawRect(w - inset - thick - 1, 0, thick + 1, h)
		end
	end

	-- Drips first, so the blobs sit on top of where each run starts.
	for _, drip in ipairs(splat.drips) do
		local t = math.Clamp((elapsed - drip.delay) * drip.speed, 0, 1)
		if t > 0 then
			local len = drip.len * EaseOut(t)
			if len > 2 then
				DrawRun(drip.x, drip.y, len, drip.w, drip.w * 0.72,
					drip.sway, drip.phase, elapsed, strength)

				-- Rounded bulb at the head of the run.
				local wob = math.sin(elapsed * 1.4 + drip.phase + 2.2) * drip.sway
				local bx = drip.x + wob
				local by = drip.y + len
				SoftDisc(bx, by, drip.w * 1.15, 52, 32, 14, 150 * strength, 2)
				SoftDisc(bx - drip.w * 0.25, by - drip.w * 0.3,
					drip.w * 0.42, 132, 96, 56, 55 * strength, 1)
			end
		end
	end

	-- Splattered masses: dark rim, brown body, wet highlight.
	for _, blob in ipairs(splat.blobs) do
		local s = settle * pulse * (1 + 0.012 * math.sin(now * 1.9 + blob.phase))
		local tone = blob.tone or 1

		for _, lobe in ipairs(blob.lobes) do
			SoftDisc(
				blob.x + lobe.ox * s,
				blob.y + lobe.oy * s,
				lobe.rr * s * 1.12,
				50, 31, 14,
				78 * strength * tone
			)
		end

		for _, lobe in ipairs(blob.lobes) do
			SoftDisc(
				blob.x + lobe.ox * s,
				blob.y + lobe.oy * s,
				lobe.rr * s * 0.86,
				82, 53, 26,
				52 * strength * tone,
				2
			)
		end

		-- Specular glint, up and slightly left of the mass.
		local hl = blob.lobes[1]
		SoftDisc(
			blob.x + hl.ox * s - blob.r * 0.20 * s,
			blob.y + hl.oy * s - blob.r * 0.26 * s,
			hl.rr * s * 0.34,
			150, 112, 66,
			42 * strength,
			2
		)
	end

	-- Airborne droplets.
	for _, drop in ipairs(splat.drops) do
		local t = elapsed - drop.delay
		if t > 0 and t < drop.life then
			local x = drop.x + drop.vx * t
			local y = drop.y + drop.vy * t + 0.5 * edge * 1.35 * t * t
			local life = math.Clamp(1 - t / drop.life, 0, 1)
			SoftDisc(x, y, drop.r * (0.65 + 0.35 * life), 70, 46, 22,
				190 * strength * life, 2)
		end
	end

	-- A handful of static spatter specks for texture.
	local base = splat.blobs[1]
	if base then
		for i = 1, 20 do
			local ang = Hash(i * 3.17) * math.pi * 2
			local dist = base.r * (1.7 + 3.6 * Hash(i * 7.31))
			local x = base.x + math.cos(ang) * dist
			local y = base.y + math.sin(ang) * dist * 0.72
			if x > 2 and x < w - 2 and y > 2 and y < h - 2 then
				local size = 1.1 + 2.1 * Hash(i * 5.43)
				SoftDisc(x, y, size, 74, 49, 24, 140 * strength, 1)
			end
		end
	end
end)

print("[poop] direct-hit splatter overlay v7 loaded (soft, textureless, HUDPaintBackground)")
