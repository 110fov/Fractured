-- the pig of !fpsboost (sv_fpsboost.lua): only on your own screen, and only you hear it.
-- The light goes out, the pig with the banana is in your face, and then something with its head
-- comes at you out of the dark, screaming, until you are inside its mouth. Everything goes with
-- the sound (fractured/pig_squeal.mp3): LEVEL is how loud it is, ten times a second.
--
-- hg_fpsboost_look [seconds]   plays it here, or holds one moment of it

local PHOTO = Material("fractured/fpsboost_pig.png", "smooth")
local RATIO = 699 / 515
local HEAD = {} -- 1-4: the mouth opening, 5-6: half turned away
local SOUND = "sound/fractured/pig_squeal.mp3"
local LEN = 6.1
local LEVEL = { 13, 30, 31, 21, 22, 34, 39, 38, 36, 39, 43, 46, 40, 42, 45, 46, 47, 44, 45, 49, 44, 48, 45, 17, 33, 35, 47, 43, 45, 44, 50,
	43, 43, 48, 45, 44, 43, 44, 19, 42, 49, 52, 47, 50, 53, 51, 53, 57, 51, 55, 46, 60, 54, 56, 47, 50, 48, 30, 40, 40, 29, 0 }

local began, voice, hold

local function Smooth(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function Loud(t)
	local x = math.Clamp(t * 10, 0, #LEVEL - 1.001)
	local i = math.floor(x)
	return Lerp(x - i, LEVEL[i + 1], LEVEL[i + 2] or 0) / 55
end

-- the pictures one at a time while it is black, not all in the moment they are needed
local function Load()
	for i = 1, 6 do
		if not HEAD[i] then HEAD[i] = Material("fractured/pig/f" .. i .. ".png", "smooth") return i == 6 end
	end
	return true
end

local step = 0
local function R(i) return (math.sin(step * 12.9898 + i * 78.233) * 43758.5453) % 1 - 0.5 end

local function Pic(mat, x, y, w, h, turn, r, g, b, a, flip)
	surface.SetMaterial(mat)
	surface.SetDrawColor(r, g, b, a)
	if flip then
		-- (mirrored: a rotated rect cannot be, a poly can)
		local c, s = math.cos(math.rad(turn)), math.sin(math.rad(turn))
		local function P(px, py, u, v) return { x = x + px * c + py * s, y = y - px * s + py * c, u = u, v = v } end
		surface.DrawPoly({ P(-w / 2, -h / 2, 1, 0), P(w / 2, -h / 2, 0, 0), P(w / 2, h / 2, 0, 1), P(-w / 2, h / 2, 1, 1) })
	else surface.DrawTexturedRectRotated(x, y, w, h, turn) end
end

-- the head, size tall, its nose on x, y. lit: 0-1
local function Head(n, x, y, size, turn, lit, flip, w)
	local m = HEAD[n]
	if not m or m:IsError() then return end
	local v = 255 * lit
	-- it does not hold together: red to one side of it, blue to the other
	local gap = (0.006 + 0.02 * math.abs(R(6))) * size
	Pic(m, x - gap, y, size, size, turn, v, v * 0.1, v * 0.08, 150, flip)
	Pic(m, x + gap, y, size * 1.01, size * 1.01, turn, v * 0.05, v * 0.4, v * 0.6, 90, flip)
	Pic(m, x, y, size, size, turn, v, v * 0.94, v * 0.9, 255, flip)
	-- strips of it jump aside
	for i = 1, 3 do
		if R(i + 10) > 0.12 then
			local y0 = y + size * R(i + 20)
			render.SetScissorRect(0, y0, w, y0 + size * (0.015 + 0.05 * (R(i + 30) + 0.5)), true)
			Pic(m, x + R(i + 40) * size * 0.16, y, size, size, turn, v, v * 0.9, v * 0.86, 255, flip)
			render.SetScissorRect(0, 0, 0, 0, false)
		end
	end
end

local function Photo(t, w, h)
	if PHOTO:IsError() then return end
	local hit = math.min(t / 0.12, 1)
	local fill = math.min(h, w / RATIO)
	local size = fill * (0.1 + 0.95 * hit ^ 3 + math.max(t - 0.12, 0) * 0.12 + 0.4 * math.exp(-math.abs(t - 0.12) * 9))
	local x, y, turn = w / 2 + R(1) * h * 0.05, h / 2 + R(2) * h * 0.05, R(3) * 7
	local red = R(5) > 0.3
	Pic(PHOTO, x, y, size * RATIO, size, turn, 240, red and 60 or 215, red and 50 or 205, 255)
	Pic(PHOTO, x + R(6) * w * 0.05, y, size * 1.03 * RATIO, size * 1.03, turn, 255, 40, 30, 90)
	Pic(PHOTO, x - R(7) * w * 0.05, y, size * 0.985 * RATIO, size * 0.985, turn, 40, 150, 255, 60)
end

local GRAD = { Material("vgui/gradient-u"), Material("vgui/gradient-d"), Material("vgui/gradient-l"), Material("vgui/gradient-r") }
local function Dark(w, h, a)
	surface.SetDrawColor(0, 0, 0, a)
	surface.SetMaterial(GRAD[1]) surface.DrawTexturedRect(0, 0, w, h * 0.4)
	surface.SetMaterial(GRAD[2]) surface.DrawTexturedRect(0, h * 0.6, w, h * 0.4)
	surface.SetMaterial(GRAD[3]) surface.DrawTexturedRect(0, 0, w * 0.35, h)
	surface.SetMaterial(GRAD[4]) surface.DrawTexturedRect(w * 0.65, 0, w * 0.35, h)
end

local function Scene(t, w, h)
	surface.SetDrawColor(0, 0, 0, 255)
	surface.DrawRect(0, 0, w, h)
	-- the light goes out for a moment first
	if t < 0.09 then return end
	if t < 0.62 then
		Photo(t - 0.09, w, h)
		if t < 0.24 then
			surface.SetDrawColor(255, 255, 255, 190 * (1 - (t - 0.09) / 0.15))
			surface.DrawRect(0, 0, w, h)
		end
		return
	end
	local loud = Loud(t)
	-- the mouth goes with the voice and trembles
	local jaw = math.Clamp((loud - 0.45) * 2.2 + math.sin(t * 61) * 0.16 + R(8) * 0.25, 0, 1)
	local n = 1 + math.floor(jaw * 3.4)
	local shake = h * 0.022 * loud
	local x, y, turn = w / 2 + R(1) * shake * 2, h / 2 + R(2) * shake * 2, R(3) * 5 * loud + math.sin(t * 27) * 1.5
	-- a bulb about to die
	local lit = (0.62 + 0.38 * (R(4) + 0.5)) * math.Clamp(0.35 + loud * 0.75, 0, 1)
	if R(5) > 0.41 then lit = lit * 0.25 end

	if t < 2.28 then
		-- out of the dark in jerks, nearer every time, and then in your face
		local s = (t - 0.62) / 0.95
		local jerk = math.floor(s * 6) / 6
		local near = s < 1 and 0.24 + 0.5 * jerk ^ 2 or 1.08 + 0.3 * math.exp(-(s - 1) * 6) + (s - 1) * 0.12
		if s < 1 then
			if (s * 6) % 1 > 0.72 then return end
			lit = lit * (0.35 + 0.5 * jerk)
			x, y = x + (jerk * 12 % 2 < 1 and -1 or 1) * w * 0.05 * (1 - jerk), y + h * 0.05 * (1 - jerk)
		end
		Head(n, x, y - h * 0.07, h * near, turn, lit, false, w)
	elseif t < 2.42 then
		-- it breathes in: only what shines of it
		Head(1, w / 2, h / 2, h * 1.02, 0, 0.09, false, w)
	elseif t < 3.78 then
		-- from the side, from the other side, from below
		local s = (t - 2.42) / 0.34
		local i, k = math.floor(s), s % 1
		local flip = i % 2 == 1
		local go = 1 - math.exp(-k * 7)
		local from = i == 3 and 0 or flip and 1 or -1
		if i == 3 then Head(n, x, y + h * (0.8 * (1 - go) - 0.08), h * (0.8 + 0.4 * go), turn, lit, false, w)
		else Head(k < 0.25 and 5 or 6, x + from * w * (0.62 - 0.5 * go), y - h * 0.07, h * (0.75 + 0.5 * go), turn + from * 12 * (1 - go), lit, flip, w) end
	elseif t < 3.9 then return
	elseif t < 5.72 then
		-- all of them at once, one inside the other, and into the mouth
		local s = (t - 3.9) / 1.82
		local into = Smooth((s - 0.62) / 0.38)
		for i = into > 0.05 and 1 or 4, 1, -1 do
			local k = (i - 1) + (into > 0 and 0 or (t * 1.9) % 1)
			local size = h * (1.12 + k * 0.42) * (1 + 0.25 * s) * (1 + into ^ 2 * 7)
			-- (the mouth is a third of it below the middle)
			Head(into > 0 and 4 or i == 1 and n or 4, x, y - size * (0.07 + 0.27 * into), size, turn * (1 + i * 0.6) + (i - 1) * 7 * math.sin(t * 3), i == 1 and lit or lit * 0.95 / i, i % 2 == 0, w)
			if i > 1 then surface.SetDrawColor(70, 0, 0, 70) surface.DrawRect(0, 0, w, h) end
		end
		-- the first one again, too short to be sure of it
		if R(9) > 0.44 and into == 0 and not PHOTO:IsError() then Pic(PHOTO, w / 2, h / 2, h * RATIO, h, R(3) * 9, 255, 70, 60, 210) end
		if into > 0.55 then
			surface.SetDrawColor(0, 0, 0, 255 * Smooth((into - 0.55) / 0.4))
			surface.DrawRect(0, 0, w, h)
		end
	else
		-- inside. It swallows
		local k = (t - 5.72) / 0.38
		surface.SetDrawColor(70 * (1 - k), 0, 0, 255)
		surface.DrawRect(0, h * 0.5 - h * 0.5 * (1 - k) ^ 3, w, h * (1 - k) ^ 3)
		return
	end
	Dark(w, h, 235)
	-- a flash as each scream begins
	for _, at in ipairs({ 1.57, 2.42, 3.9 }) do
		local k = (t - at) / 0.11
		if k > 0 and k < 1 then surface.SetDrawColor(255, 236, 214, 150 * (1 - k) ^ 2) surface.DrawRect(0, 0, w, h) end
	end
	-- dirt on the picture
	surface.SetDrawColor(255, 240, 220, 16)
	for i = 1, 3 do surface.DrawRect(0, h * (R(i + 60) + 0.5), w, 1 + 2 * (R(i + 70) + 0.5)) end
end

hook.Add("DrawOverlay", "hg_fpsboost", function()
	if not began and not hold then return end
	local t = hold or RealTime() - began
	if t >= LEN then began = nil return end
	Load()
	step = math.floor(RealTime() * 30)
	-- (nothing of it may ever be left behind on the screen)
	local ok, err = pcall(Scene, t, ScrW(), ScrH())
	render.SetScissorRect(0, 0, 0, 0, false)
	if not ok then began, hold = nil, nil ErrorNoHalt(err .. "\n") end
end)

local function Start()
	began, hold = RealTime(), nil
	if IsValid(voice) then voice:Stop() end
	sound.PlayFile(SOUND, "noblock", function(channel)
		if not IsValid(channel) then return end
		voice = channel
		-- (if it came late: from where the picture is)
		local late = began and RealTime() - began or 0
		if late > 0.12 then channel:SetTime(late) end
	end)
end
net.Receive("hg_fpsboost", Start)

concommand.Add("hg_fpsboost_look", function(_, _, args)
	hold = tonumber(args[1] or "")
	if not hold and args[1] ~= "off" then Start() end
end)