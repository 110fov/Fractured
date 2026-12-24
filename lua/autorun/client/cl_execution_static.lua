-- The picture breaks up during an execution, like a worn video tape: bands of static,
-- mirrored in the middle, that tear, slide and jump. A little of it is always there, it
-- surges now and then, and it takes over the screen with every hit.
--
-- mh_static 0..1 how strong (0 = off), mh_static_sound 0/1

local cv = CreateClientConVar("mh_static", "1", true, false, "Video static during executions (0 = off)", 0, 1)
local cvSound = CreateClientConVar("mh_static_sound", "1", true, false, "The noise of the static during executions", 0, 1)

local PATH = "frac_ui/static.jpg"
local DATA = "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"
file.CreateDir("frac_ui")
local raw = util.Base64Decode(DATA)
DATA = nil
if raw and (not file.Exists(PATH, "DATA") or file.Size(PATH, "DATA") ~= #raw) then file.Write(PATH, raw) end
raw = nil
local MAT = Material("../data/" .. PATH, "noclamp smooth")

local rand, random, max, min, floor, exp = math.Rand, math.random, math.max, math.min, math.floor, math.exp
local IsValid, CurTime, RealTime = IsValid, CurTime, RealTime
local surface = surface

local S = { on = false, burst = 0, fall = 4, calm = 0.2, calmTo = 0.2, nextSurge = 0, nextShake = 0, nextCut = 0, bands = {}, roll = 0 }

local function Burst(power, time)
	if power >= S.burst then S.burst, S.fall = power, 1 / max(time, 0.05) end
end

-- whoever's eyes you are looking through
local function Watched()
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	if not lp:Alive() and lp:GetObserverMode() == OBS_MODE_IN_EYE and IsValid(lp:GetObserverTarget()) then return lp:GetObserverTarget() end
	return lp
end

-- the weapon meeting the body (server/manhunt_kills.lua)
net.Receive("mh_static_hit", function()
	local killer, victim, me = net.ReadEntity(), net.ReadEntity(), Watched()
	if S.on and IsValid(me) and (me == killer or me == victim) then Burst(rand(0.85, 1), rand(0.35, 0.55)) end
end)

-- a new set of bands from the top to the bottom, heights as parts of the screen
local function Cut()
	local list, y = {}, 0
	while y < 1.15 do
		local coarse = random(3) == 1
		local tall = coarse and rand(0.06, 0.14) or rand(0.05, 0.3)
		list[#list + 1] = {
			y = y, h = tall,
			sx = coarse and rand(4.6, 7) or rand(2.1, 2.9), -- how far the blobs are stretched
			sy = coarse and rand(3, 4.2) or rand(1.8, 2.4),
			lean = coarse and random(2) == 1 and rand(-0.5, 0.5) or 0,
			shade = random(150, 255), u = 0, v = 0,
		}
		y = y + tall
	end
	S.bands = list
end

local function Shake()
	for _, b in ipairs(S.bands) do
		b.u, b.v = rand(0, 1), rand(0, 1)
		b.slip = random(6) == 1 and rand(-0.05, 0.05) or 0
	end
end

local quad = { {}, {}, {}, {} }
local function Half(x0, x1, y0, y1, u0, u1, v0, v1, lean)
	local a, b, c, d = quad[1], quad[2], quad[3], quad[4]
	a.x, a.y, a.u, a.v = x0, y0, u0 + lean, v0
	b.x, b.y, b.u, b.v = x1, y0, u1 + lean, v0
	c.x, c.y, c.u, c.v = x1, y1, u1 - lean, v1
	d.x, d.y, d.u, d.v = x0, y1, u0 - lean, v1
	surface.DrawPoly(quad)
end

local function Draw(k)
	local w, h = ScrW(), ScrH()
	local px = 256 * h / 1080
	surface.SetMaterial(MAT)
	for _, b in ipairs(S.bands) do
		local top = (b.y + S.roll) % 1.15 - 0.15
		local y0, y1 = floor(top * h), floor((top + b.h) * h) + 1
		if y1 > 0 and y0 < h then
			-- weak static leaves gaps: some bands are nearly gone
			local a = min(k * (0.55 + b.shade / 255 * 0.75), 1) * 255
			local s = 175 + b.shade * 0.3
			surface.SetDrawColor(s, s, s, a)
			local mid = w * (0.5 + (b.slip or 0))
			local v0, v1 = b.v, b.v + (y1 - y0) / (px * b.sy)
			-- the same picture to both sides of the middle
			Half(0, mid, y0, y1, b.u + mid / (px * b.sx), b.u, v0, v1, b.lean)
			Half(mid, w, y0, y1, b.u, b.u + (w - mid) / (px * b.sx), v0, v1, b.lean)
			-- a torn edge
			surface.SetDrawColor(20, 20, 22, a * 0.45)
			surface.DrawRect(0, y0, w, 1)
			surface.SetMaterial(MAT)
		end
	end
	-- the bright line that runs through the picture
	local y = (RealTime() * 0.55 % 1.2 - 0.1) * h
	surface.SetDrawColor(235, 235, 240, 70 * min(k * 1.6, 1))
	surface.DrawRect(0, y, w, h * 0.012)
end

---------------------------------------------------------------------------
-- the noise: made here, no file needed
---------------------------------------------------------------------------
local noise
local function Sound(k)
	if not cvSound:GetBool() then k = 0 end
	if k <= 0.01 then
		if noise then noise:Stop() noise = nil end
		return
	end
	if not noise then
		if not S.made then
			S.made = true
			local last = 0
			sound.Generate("frac_execution_static", 22050, 1.5, function()
				last = last * 0.45 + rand(-1, 1) * 0.55
				return last * 0.6
			end, 0)
		end
		noise = CreateSound(LocalPlayer(), "frac_execution_static")
		if not noise then return end
		noise:PlayEx(0.01, 100)
	end
	noise:ChangeVolume(min(k * 0.4, 0.4), 0.03)
end

local MODIFY = {
	["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0,
	["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0,
	["$pp_colour_brightness"] = 0, ["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1,
}

hook.Add("RenderScreenspaceEffects", "mh_static", function()
	local strength = cv:GetFloat()
	local ply = strength > 0 and Watched()
	local now = CurTime()
	local on = IsValid(ply) and ply:GetNWFloat("MH_Kill", 0) > now or false
	if not on and not S.on and S.burst <= 0 then return end

	if on ~= S.on then
		S.on = on
		Burst(1, on and 0.7 or 0.5) -- it breaks up as it starts, and once more as it ends
		S.calm, S.nextSurge = 0.2, now + rand(0.8, 1.4)
		Cut()
		Shake()
	end
	local dt = min(RealFrameTime(), 0.1)
	S.burst = max(S.burst - S.fall * dt, 0)
	if on and now > S.nextSurge then
		S.nextSurge = now + rand(0.6, 1.9)
		Burst(rand(0.4, 0.75), rand(0.15, 0.45))
		S.calmTo = rand(0.1, 0.28)
	end
	S.calm = S.calm + ((on and S.calmTo or 0) - S.calm) * (1 - exp(-dt * 4))

	local real = RealTime()
	if real > S.nextCut then
		S.nextCut = real + rand(0.12, 0.45)
		Cut()
		S.nextShake = 0
	end
	if real > S.nextShake then
		S.nextShake = real + 1 / 24
		Shake()
	end
	S.roll = (S.roll + dt * (0.12 + S.burst * 0.8)) % 1.15

	local k = min(max(S.calm, S.burst), 1) * min(strength, 1)
	Sound(k)
	if k <= 0.01 then return end

	local tape = min(k * 1.5, 1)
	MODIFY["$pp_colour_colour"] = 1 - 0.55 * tape
	MODIFY["$pp_colour_contrast"] = 1 + 0.18 * tape
	DrawColorModify(MODIFY)
	cam.Start2D()
		Draw(k)
		draw.NoTexture()
	cam.End2D()
end)

-- switched off, or no picture is drawn any more: the noise goes too
timer.Create("mh_static_quiet", 0.25, 0, function()
	if not noise then return end
	local ply = Watched()
	if cv:GetFloat() <= 0 or not IsValid(ply) or (ply:GetNWFloat("MH_Kill", 0) <= CurTime() and S.burst <= 0) then
		noise:Stop()
		noise = nil
		S.on, S.burst = false, 0
	end
end)