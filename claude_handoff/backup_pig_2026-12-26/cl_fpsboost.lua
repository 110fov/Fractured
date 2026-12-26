-- the pig of !FPSboost (sv_fpsboost.lua): only on your own screen, and only you hear it
local PIG = Material("fractured/fpsboost_pig.png", "smooth")
local RATIO = 699 / 515
local LEN = 3.05

local began, voice

local function Pig(cx, cy, h, r, g, b, a, turn)
	surface.SetDrawColor(r, g, b, a)
	surface.DrawTexturedRectRotated(cx, cy, h * RATIO, h, turn)
end

hook.Add("DrawOverlay", "hg_fpsboost", function()
	if not began then return end
	local t = RealTime() - began
	if t >= LEN then began = nil return end
	local w, h = ScrW(), ScrH()
	surface.SetDrawColor(0, 0, 0, 255)
	surface.DrawRect(0, 0, w, h)
	-- the light goes out for a moment first
	if t < 0.09 or PIG:IsError() then return end
	t = t - 0.09
	local step = math.floor(RealTime() * 30)
	local function R(i) return (math.sin(step * 12.9898 + i * 78.233) * 43758.5453) % 1 - 0.5 end

	-- out of nowhere into your face, and from there it keeps coming
	local hit = math.min(t / 0.13, 1)
	-- (the whole pig stays in the picture, banana and all)
	local fill = math.min(h, w / RATIO)
	local size = fill * (0.1 + 0.92 * hit ^ 3 + math.max(t - 0.13, 0) * 0.045)
	size = size + fill * 0.4 * math.exp(-math.abs(t - 0.13) * 9)
	-- every cry throws it towards you again
	for _, at in ipairs({ 1.42, 2.0 }) do
		local s = t - at
		if s > 0 and s < 0.5 then size = size + fill * 0.34 * math.exp(-s * 7) end
	end
	local wild = h * (0.02 + 0.035 * math.exp(-t * 3))
	local cx, cy = w / 2 + R(1) * wild * 2, h / 2 + R(2) * wild * 2
	local turn = R(3) * 7 + math.sin(t * 31) * 2.5

	surface.SetMaterial(PIG)
	local v = 205 + 50 * (R(4) + 0.5)
	-- now and then only the red of it
	local red = R(5) > 0.33
	Pig(cx, cy, size, v, red and 50 or v * 0.9, red and 40 or v * 0.86, 255, turn)
	-- it does not hold together
	Pig(cx + R(6) * w * 0.05, cy, size * 1.03, 255, 40, 30, 90, turn)
	Pig(cx - R(7) * w * 0.05, cy, size * 0.985, 40, 150, 255, 60, turn)
	-- strips of it jump aside
	for i = 1, 4 do
		if R(i + 10) > 0.05 then
			local y0 = h * (R(i + 20) + 0.5)
			local y1 = y0 + h * (0.02 + 0.07 * (R(i + 30) + 0.5))
			render.SetScissorRect(0, y0, w, y1, true)
			Pig(cx + R(i + 40) * w * 0.2, cy, size, v, v * 0.92, v * 0.88, 255, turn)
			render.SetScissorRect(0, 0, 0, 0, false)
		end
	end
	if t < 0.2 then
		surface.SetDrawColor(255, 255, 255, 190 * (1 - t / 0.2))
		surface.DrawRect(0, 0, w, h)
	end
	-- the last moments: it cuts out
	if t > LEN - 0.6 and R(50) > (LEN - 0.09 - t) - 0.35 then
		surface.SetDrawColor(0, 0, 0, 255)
		surface.DrawRect(0, 0, w, h)
	end
end)

net.Receive("hg_fpsboost", function()
	began = RealTime()
	if voice then voice:Stop() end
	timer.Simple(0.09, function()
		local ply = LocalPlayer()
		if not IsValid(ply) then return end
		voice = CreateSound(ply, "fractured/pig_scream.wav")
		voice:SetSoundLevel(0)
		voice:PlayEx(1, 100)
	end)
end)