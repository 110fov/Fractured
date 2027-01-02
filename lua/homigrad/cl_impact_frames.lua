-- Impact frames: a hard hit to your own head turns the picture into a few drawn frames, ink on
-- paper and paper on ink in turns, with lines running to where it hit. Only for the one who was
-- hit. (The idea and the sounds are from the "Epic Impact Frames" addon, 3720428246.)
--
--   k      how hard, 0..1: a jab is two short frames, a sledgehammer seven
--   dir    which way the blow went (the lines come together where it came from)
--
-- hg.PlayImpactFrames(k, dir, silent)      from the server: hg.ImpactFrames(ply, k, dir)
-- hg_impactframes 0/1    impactframes_test [0-1]
-- hg_impactframes_reduced 0/1 (Settings, UI): for people who are sensitive to light. One calm picture
-- instead: nothing flips between black and white, nothing red, no shaking. It only ever gets darker.

hg = hg or {}

local cvOn = CreateClientConVar("hg_impactframes", "1", true, false, "Impact frames when your head is hit", 0, 1)
local cvSoft = CreateClientConVar("hg_impactframes_reduced", "0", true, false, "Impact frames without flashing, for people who are sensitive to light", 0, 1)
function hg.ReducedFlashes() return cvSoft:GetBool() end -- (the flare of a head hit as well: cl_utility.lua)
local cvVol = CreateClientConVar("hg_impactframes_volume", "0.8", true, false, "Volume of the impact frames' sound", 0, 1)
local rand, random, clamp, min, max, sin, cos, pi, floor = math.Rand, math.random, math.Clamp, math.min, math.max, math.sin, math.cos, math.pi, math.floor

local now -- { at, k, n, step, x, y, seed }
local quiet = 0 -- none before this (RealTime)
local calm = 0 -- how far the reduced picture has come in, 0..1
-- cut off what is on the screen, and nothing more for so long
function hg.StopImpactFrames(hold) now, quiet = nil, math.max(quiet, RealTime() + (hold or 0)) end
local WHITE = Material("vgui/white")

function hg.PlayImpactFrames(k, dir, silent)
	if not cvOn:GetBool() or RealTime() < quiet then return end
	k = clamp(k or 0.6, 0, 1)
	local t = RealTime()
	-- a weaker one does not cut off a stronger one
	if now and t - now.at < now.n * now.step and now.k > k + 0.1 then return end
	local x, y = 0.5, 0.45
	if isvector(dir) and dir:LengthSqr() > 0.01 then
		local a = EyeAngles()
		x = 0.5 - clamp(dir:Dot(a:Right()), -1, 1) * 0.36
		y = 0.46 + clamp(dir:Dot(a:Up()), -1, 1) * 0.34
	end
	now = { at = t, k = k, n = 2 + floor(k * 5 + 0.4), step = Lerp(k, 0.036, 0.056), x = x, y = y, side = isvector(dir) and dir:Dot(EyeAngles():Right()) or rand(-1, 1) }
	if not silent then
		local ply = LocalPlayer()
		if IsValid(ply) then ply:EmitSound("fractured/impact/impact" .. random(5) .. ".wav", 75, random(94, 106) + 10 * (1 - k), cvVol:GetFloat() * Lerp(k, 0.3, 1), CHAN_STATIC) end
	end
end

net.Receive("hg_impactframes", function()
	local k, dir = net.ReadFloat(), net.ReadNormal()
	hg.PlayImpactFrames(k, dir)
end)

local MOD = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 0, ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }

-- wedges from the rim towards the middle, sharp at the inner end
local tri = { { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 } }
local function Lines(w, h, cx, cy, frame, k, c, alpha)
	surface.SetMaterial(WHITE)
	surface.SetDrawColor(c, c, c, alpha or 255)
	local far = math.sqrt(w * w + h * h)
	local count = floor(Lerp(k, 26, 74))
	for i = 1, count do
		local s = frame * 57 + i
		local a = (i + util.SharedRandom("ifa", -0.45, 0.45, s)) / count * pi * 2
		local inner = h * util.SharedRandom("ifi", Lerp(k, 0.42, 0.26), 0.8, s)
		local wide = util.SharedRandom("ifw", 0.003, 0.02, s) * (0.5 + k)
		-- (clockwise)
		tri[1].x, tri[1].y = cx + cos(a) * inner, cy + sin(a) * inner
		tri[2].x, tri[2].y = cx + cos(a - wide) * far, cy + sin(a - wide) * far
		tri[3].x, tri[3].y = cx + cos(a + wide) * far, cy + sin(a + wide) * far
		surface.DrawPoly(tri)
	end
end
-- the point itself: a star with crooked spikes
local function Star(cx, cy, size, frame, c)
	surface.SetMaterial(WHITE)
	surface.SetDrawColor(c, c, c, 255)
	local n = 11
	for i = 1, n do
		local s = frame * 31 + i
		local a = (i + util.SharedRandom("ifs", -0.3, 0.3, s)) / n * pi * 2
		local l = size * util.SharedRandom("ifl", 0.45, 1.35, s)
		local b = size * 0.13
		tri[1].x, tri[1].y = cx + cos(a) * l, cy + sin(a) * l
		tri[2].x, tri[2].y = cx + cos(a + pi / 2) * b, cy + sin(a + pi / 2) * b
		tri[3].x, tri[3].y = cx + cos(a - pi / 2) * b, cy + sin(a - pi / 2) * b
		surface.DrawPoly(tri)
	end
end

-- Fades in, stays still, fades out. Blows that follow each other keep it there, it does not pulse
local function Reduced(t)
	local k = now.k
	local on = t < 0.25 + 0.35 * k
	calm = math.Approach(calm, on and 1 or 0, RealFrameTime() * (on and 7 or 2.5))
	if not on and calm <= 0 then now = nil return end
	MOD["$pp_colour_colour"] = 1 - 0.6 * k * calm
	MOD["$pp_colour_contrast"] = 1 - 0.08 * k * calm
	MOD["$pp_colour_brightness"] = 0
	MOD["$pp_colour_addr"] = 0
	DrawColorModify(MOD)
	cam.Start2D()
	local w, h = ScrW(), ScrH()
	Lines(w, h, w * now.x, h * now.y, 1, k, 0, 80 * calm)
	cam.End2D()
end

hook.Add("RenderScreenspaceEffects", "zz_hg_impactframes", function()
	if not now then calm = 0 return end
	local t = RealTime() - now.at
	if cvSoft:GetBool() then Reduced(t) return end
	local frame = floor(t / now.step)
	local k = now.k
	local w, h = ScrW(), ScrH()
	if frame >= now.n then
		-- the colours come back
		local u = (t - now.n * now.step) / (0.16 + 0.4 * k)
		if u >= 1 then now = nil return end
		MOD["$pp_colour_colour"] = Lerp(u, 1 - 0.85 * k, 1)
		MOD["$pp_colour_contrast"] = Lerp(u * u, 1 + 0.6 * k, 1)
		MOD["$pp_colour_brightness"] = 0
		MOD["$pp_colour_addr"] = 0
		DrawColorModify(MOD)
		return
	end
	local dark = frame % 2 == 0
	-- the third one of a really hard one is red
	local red = k > 0.6 and frame == 2
	MOD["$pp_colour_colour"] = 0
	MOD["$pp_colour_addr"] = 0
	-- (black on white first, the dark ones are turned round at the end)
	if red then
		MOD["$pp_colour_brightness"], MOD["$pp_colour_contrast"] = -0.45, 4.5
	else
		MOD["$pp_colour_brightness"], MOD["$pp_colour_contrast"] = -0.08, dark and 6 or 9
	end
	DrawColorModify(MOD)
	DrawSobel(red and 0.4 or 0.5)
	cam.Start2D()
	local cx = w * now.x + rand(-1, 1) * w * 0.012 * k
	local cy = h * now.y + rand(-1, 1) * h * 0.012 * k
	Lines(w, h, cx, cy, frame, k, 0)
	if k > 0.45 and frame < 3 then Star(cx, cy, h * Lerp(k, 0.1, 0.24) * (1 + 0.25 * frame), frame, 0) end
	if dark and not red then
		render.OverrideBlend(true, BLEND_ONE_MINUS_DST_COLOR, BLEND_ZERO, BLENDFUNC_ADD)
		surface.SetDrawColor(255, 255, 255, 255)
		surface.DrawRect(0, 0, w, h)
		render.OverrideBlend(false)
	end
	if red then
		render.OverrideBlend(true, BLEND_DST_COLOR, BLEND_ZERO, BLENDFUNC_ADD)
		surface.SetDrawColor(214, 14, 18, 255)
		surface.DrawRect(0, 0, w, h)
		render.OverrideBlend(false)
	end
	cam.End2D()
end)

hook.Add("PostHGCalcView", "hg_impactframes", function(ply, view)
	if not now or ply ~= LocalPlayer() or not view or not view.angles then return end
	local t = RealTime() - now.at
	local len = now.n * now.step + 0.25
	if t >= len then return end
	local s = now.k * (1 - t / len) ^ 2
	local a = view.angles
	if cvSoft:GetBool() then
		view.angles = Angle(a.p, a.y + now.side * -2 * s, a.r + now.side * 2 * s)
		return
	end
	-- (held still within a frame, that is what makes it look drawn)
	local f = floor(t / now.step) + 1
	local j = function(n) return util.SharedRandom("ifj" .. n, -1, 1, f) end
	view.angles = Angle(clamp(a.p + 4.5 * s * j(1), -89, 89), a.y + 5 * s * j(2) + now.side * -5 * s, a.r + 7 * s * j(3) + now.side * 6 * s)
	if view.fov then view.fov = view.fov + (f % 2 == 1 and -12 or 6) * s end
end)

concommand.Add("impactframes_test", function(_, _, args) hg.PlayImpactFrames(tonumber(args[1]) or 0.8, VectorRand()) end)