-- Putting a tourniquet on yourself or somebody else, by hand (hg_bandage_minigame 1, off by
-- default, the same setting as for bandages). The clock, the artery and the hands on the body are
-- sh_dress.lua: the hands go as fast as the band is led here.
--
-- Lead the band over the limb and under it, down in front and up behind, and keep it tight: let
-- go and it slides back. Then find the mark with the shears and snip the rest off. Every turn
-- there is less blood.

hg = hg or {}
hg.Dress = hg.Dress or {}
local D = hg.Dress
D.Tq = D.Tq or {}
local T = D.Tq

local IsValid = IsValid
local sin, cos, clamp, pi, max, min, abs, floor, exp = math.sin, math.cos, math.Clamp, math.pi, math.max, math.min, math.abs, math.floor, math.exp
local matA = Material("vgui/fractured/shears_a.png", "smooth mips")
local matB = Material("vgui/fractured/shears_b.png", "smooth mips")
local matRoll = Material("vgui/fractured/tourniquet_roll.png", "smooth mips")
local gradMat = hg.GradMat and hg.GradMat("vgui/gradient-d") or Material("vgui/gradient-d")
local BAND = { 158, 46, 38 }

local G
function T.IsOpen() return G ~= nil end
function T.Close()
	if not G then return end
	G = nil
	gui.EnableScreenClicker(false)
end
function T.Open(s)
	G = { s = s, at = RealTime(), p = 0, vel = 0, buf = 0, tight = 0, drops = {}, beat = 0, shake = 0, glow = 0, lead = 1, open = 0, ang = 0, pinch = 0, pain = 0 }
	gui.EnableScreenClicker(true)
end

local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

local function Geometry()
	local size = ScreenScale(64)
	return ScrW() / 2, ScrH() * 0.5, size, size * 0.62
end

-- how far the band is from the middle of the limb, up and down, at p turns: 0 on top, half a
-- turn later at the bottom, and back up behind it
local function Along(p) return -cos(p * 2 * pi) end

---------------------------------------------------------------------------
-- the hand
---------------------------------------------------------------------------
local function Wrap(dt, now, my, size)
	local s = G.s
	local need = s.turns
	local ready = CurTime() - s.at > D.PULL - 0.25
	local down = input.IsMouseDown(MOUSE_LEFT)
	local dy = my - (G.my or my)
	G.my = my
	G.drag = down and ready

	if G.drag then
		-- down in front, up behind
		local front = G.p % 1 < 0.5
		local d = (front and dy or -dy) / (size * 3.1)
		if d > 0 then G.buf = min(G.buf + d, 0.3) end
		G.tight = clamp(G.tight + dt * (d > 0 and 1.6 or -0.5), 0, 1)
	else
		G.buf = 0
		G.tight = max(G.tight - dt * 1.4, 0)
	end

	local cramp = G.cramp
	local top = (0.95 + 0.4 * G.tight) * (1 - 0.4 * G.pain) * (cramp and 0.4 or 1)
	local want = ready and min(G.buf * 10, top) or 0
	G.vel = Lerp(1 - exp(-dt * (want > G.vel and 14 or 9)), G.vel, want)
	local step = min(G.vel * dt, need - G.p)
	if step > 0 then
		G.p = G.p + step
		G.buf = max(G.buf - step, 0)
	end
	-- nobody holds it: it slides back, down to the last full turn
	if not G.drag and G.p > 0 and G.p < need then
		local floorAt = floor(G.p + 0.001)
		if G.p > floorAt then
			G.p = max(G.p - dt * 0.4, floorAt)
			G.loose = now
		end
	end

	s.p = max(s.p, min(G.p, need))
	if need - G.p < 0.004 then G.p, s.p = need, need end
	if (G.sent or 0) < s.p and (G.sendAt or 0) < now then
		G.sendAt, G.sent = now + 0.09, s.p
		D.UI.Send(s.p)
	end
	local b = floor(G.p * 2)
	if b ~= G.beat then
		if b > G.beat then D.UI.Snd("fractured/med/rubber" .. math.random(3) .. ".wav", 0.35, 92 + b * 4) end
		G.beat = b
	end
	if G.p >= need then
		-- the button is let go of first, or it would snip at once
		G.snip, G.wait = now, true
	end
end

-- where the end of the band is held, and the mark on it
local function Tail(cx, cy, size, half)
	local now = RealTime()
	local sway = sin(now * 1.7) * 0.05 + G.pain * (sin(now * 8.3) * 0.045 + sin(now * 5.1) * 0.05)
	local ax, ay = cx + size * 0.02, cy - half * 0.82
	local bx, by = cx + size * (0.75 + sway * 1.4), cy - half - size * (1.35 + sway * 0.7)
	local k = 0.36
	return ax, ay, bx, by, Lerp(k, ax, bx), Lerp(k, ay, by)
end

local function Snip(dt, now, mx, my, cx, cy, size, half)
	local s = G.s
	local down = input.IsMouseDown(MOUSE_LEFT)
	local press = down and not G.down
	G.down = down
	if not down then G.wait = nil end
	G.open = Lerp(1 - exp(-dt * 14), G.open, (G.shut or 0) > now and 0 or 1)
	G.sx = Lerp(1 - exp(-dt * 16), G.sx or mx, mx)
	G.sy = Lerp(1 - exp(-dt * 16), G.sy or my, my)
	if G.cut then return end
	local _, _, _, _, tx, ty = Tail(cx, cy, size, half)
	G.near = clamp(1 - math.sqrt((G.sx - tx) ^ 2 + (G.sy - ty) ^ 2) / (size * 0.6), 0, 1)
	if not press or G.wait or (G.shut or 0) > now or now - G.snip < 0.4 then return end
	G.shut, G.open = now + 0.24, 0.1
	local off = math.sqrt((G.sx - tx) ^ 2 + (G.sy - ty) ^ 2)
	if off < size * 0.16 then
		G.cut = now
		D.UI.Snd("fractured/med/snip.wav", 0.9, 100)
		D.UI.Send(s.turns + 1)
		s.snipped = true
	else
		G.miss = now
		D.UI.Snd("fractured/med/snip.wav", 0.25, 128)
	end
end

hook.Add("Think", "hg_tourniquet_game", function()
	if not G then return end
	local lp, s = LocalPlayer(), G.s
	if not IsValid(lp) or lp.hgDress ~= s or not lp:Alive() then T.Close() return end
	if input.IsMouseDown(MOUSE_RIGHT) and RealTime() - G.at > 0.4 or gui.IsGameUIVisible() then
		D.UI.Send(-1)
		T.Close()
		return
	end
	local dt, now = min(FrameTime(), 0.05), RealTime()
	local cx, cy, size, half = Geometry()
	local mx, my = input.GetCursorPos()

	-- it hurts: the limb jerks, and for a moment nothing goes on
	local org = lp.organism
	G.pain = clamp(((org and org.pain) or 0) / 100, 0, 1)
	if G.pain > 0.15 and now - G.at > 1.5 and not G.cut then
		G.next = G.next or now + math.Rand(1.2, 2.4)
		if now >= G.next then
			G.jerk = now
			G.next = now + math.Rand(2, 3.6) * (1.35 - 0.6 * G.pain)
			D.UI.Snd("player/heartbeat1.wav", 0.3 + 0.4 * G.pain, math.random(96, 104))
		end
	end
	local j = G.jerk and now - G.jerk or 9
	G.cramp = j < 0.45
	G.shake = j < 0.6 and exp(-j * 7) * sin(j * 34) * (0.3 + 0.7 * G.pain) or 0

	if not G.snip then Wrap(dt, now, my, size) else Snip(dt, now, mx, my, cx, cy, size, half) end
	G.pinch = Lerp(1 - exp(-dt * 6), G.pinch, clamp(G.p / s.turns, 0, 1) * (0.75 + 0.25 * G.tight))

	-- the blood: a jet with every beat, weaker every turn
	local frac = clamp(G.p / s.turns, 0, 1)
	local rate = clamp((org and org.pulse or 90) / 60, 0.8, 2.6)
	if (G.pump or 0) < now then
		G.pump, G.pumped = now + 1 / rate, now
	end
	local since = now - (G.pumped or 0)
	local jet = (1 - frac) ^ 1.3 * (since < 0.26 and 1 or 0.12)
	G.debt = (G.debt or 0) + dt * 90 * jet
	while G.debt > 1 do
		G.debt = G.debt - 1
		if #G.drops < 90 then
			G.drops[#G.drops + 1] = { x = -size * 1.42 + math.Rand(-4, 4), y = -half * 0.25, vx = -size * math.Rand(0.6, 2.3) * (0.35 + 0.65 * jet), vy = -size * math.Rand(0.4, 1.9) * (0.3 + 0.7 * jet), r = size * math.Rand(0.012, 0.034) }
		end
	end
	for i = #G.drops, 1, -1 do
		local d = G.drops[i]
		d.vy = d.vy + size * 7.5 * dt
		d.x, d.y = d.x + d.vx * dt, d.y + d.vy * dt
		if d.y > size * 3 then table.remove(G.drops, i) end
	end
	if s.over and CurTime() - s.over > 0.55 then D.CloseGame() end
end)

---------------------------------------------------------------------------
-- the picture
---------------------------------------------------------------------------
-- half the limb's thickness there (x: from the band, in sizes)
local function Thick(x, half, pinch)
	local h = half * (1 + 0.1 * x)
	local p = exp(-(x / 0.2) ^ 2) * 0.2 - exp(-((abs(x) - 0.42) / 0.2) ^ 2) * 0.07
	return h * (1 - p * pinch)
end

local function Limb(cx, cy, size, half, a, pale)
	draw.NoTexture()
	local Quad = D.UI.Quad
	local cols, rows, wide = 84, 11, 2.7
	for i = 0, cols - 1 do
		local x0, x1 = -wide + 2 * wide * i / cols, -wide + 2 * wide * (i + 1) / cols
		local h0, h1 = Thick(x0, half, G.pinch), Thick(x1, half, G.pinch)
		local mid = (x0 + x1) / 2
		local fade = E((wide - abs(mid)) / 1.1)
		-- below the band it goes pale and blue, above it the blood is held up
		local dead = pale * 0.55 * E(0.5 - mid / 0.24)
		for r = 0, rows - 1 do
			local v0, v1 = -1 + 2 * r / rows, -1 + 2 * (r + 1) / rows
			local vm = (v0 + v1) / 2
			local lit = 0.3 + 0.7 * math.sqrt(max(1 - (vm + 0.28) ^ 2 * 0.72, 0))
			surface.SetDrawColor(Lerp(dead, 204, 158) * lit, Lerp(dead, 156, 146) * lit, Lerp(dead, 132, 152) * lit, 255 * a * fade)
			Quad(cx + x0 * size, cy + v0 * h0, cx + x1 * size, cy + v0 * h1, cx + x1 * size, cy + v1 * h1, cx + x0 * size, cy + v1 * h0)
		end
	end
end

-- one pass of the band over the front, from the top (0) down to k (1: all the way)
local function Pass(cx, cy, size, half, off, k, a, tone)
	if k <= 0 then return end
	draw.NoTexture()
	local Quad = D.UI.Quad
	local h = Thick(off / size, half, G.pinch) + size * 0.02
	local w = size * 0.135
	local n = 12
	local function X(v) return cx + off + v * size * 0.045 + (1 - v * v) * size * 0.03 end
	for i = 0, n - 1 do
		local u0, u1 = i / n, min((i + 1) / n, k)
		if u0 >= k then break end
		local v0, v1 = -1 + 2 * u0, -1 + 2 * u1
		local lit = (0.36 + 0.74 * math.sqrt(max(1 - ((v0 + v1) / 2 + 0.25) ^ 2 * 0.75, 0))) * tone
		local x0, x1, y0, y1 = X(v0), X(v1), cy + v0 * h, cy + v1 * h
		surface.SetDrawColor(BAND[1] * lit, BAND[2] * lit, BAND[3] * lit, 255 * a)
		Quad(x0 - w, y0, x0 + w, y0, x1 + w, y1, x1 - w, y1)
		surface.SetDrawColor(60, 12, 10, 190 * a)
		surface.DrawLine(x0 - w, y0, x1 - w, y1)
		surface.DrawLine(x0 + w, y0, x1 + w, y1)
		surface.SetDrawColor(255, 190, 178, 26 * lit * a)
		surface.DrawLine(x0 - w * 0.4, y0, x1 - w * 0.4, y1)
		surface.DrawLine(x0 + w * 0.35, y0, x1 + w * 0.35, y1)
	end
end

local function Ribbon(x0, y0, x1, y1, w0, w1, a, bend)
	draw.NoTexture()
	local dx, dy = x1 - x0, y1 - y0
	local l = max(math.sqrt(dx * dx + dy * dy), 0.01)
	local nx, ny = -dy / l, dx / l
	local px, py, pw
	local n = 8
	for i = 0, n do
		local k = i / n
		local b = sin(k * pi) * (bend or 0)
		local x, y, w = x0 + dx * k + nx * b, y0 + dy * k + ny * b, Lerp(k, w0, w1)
		if px then
			surface.SetDrawColor(BAND[1], BAND[2], BAND[3], 255 * a)
			D.UI.Quad(px - nx * pw, py - ny * pw, x - nx * w, y - ny * w, x + nx * w, y + ny * w, px + nx * pw, py + ny * pw)
			surface.SetDrawColor(60, 12, 10, 200 * a)
			surface.DrawLine(px - nx * pw, py - ny * pw, x - nx * w, y - ny * w)
			surface.DrawLine(px + nx * pw, py + ny * pw, x + nx * w, y + ny * w)
		end
		px, py, pw = x, y, w
	end
end

local function Shears(x, y, ang, open, size, a)
	local d = size * 1.7
	for o = 1, 0, -1 do
		surface.SetDrawColor(o == 1 and 0 or 255, o == 1 and 0 or 255, o == 1 and 0 or 255, (o == 1 and 110 or 255) * a)
		surface.SetMaterial(matB)
		surface.DrawTexturedRectRotated(x + o * 3, y + o * 4, d, d, ang - open)
		surface.SetMaterial(matA)
		surface.DrawTexturedRectRotated(x + o * 3, y + o * 4, d, d, ang + open)
	end
end

function T.Draw()
	if not G then return end
	local s, UI = G.s, D.UI
	local W, H = ScrW(), ScrH()
	local cx, cy0, size, half = Geometry()
	local now = RealTime()
	local a = 1 - (1 - clamp((now - G.at) / 0.35, 0, 1)) ^ 3
	local cy = cy0 + (G.shake + 0.02 * sin(now * 1.6)) * size * 0.28
	local n = s.turns
	local frac = clamp(G.p / n, 0, 1)

	surface.SetDrawColor(0, 0, 0, 96 * a)
	surface.DrawRect(0, 0, W, H)
	surface.SetMaterial(gradMat)
	surface.SetDrawColor(0, 0, 0, 170 * a)
	surface.DrawTexturedRect(0, H * 0.55, W, H * 0.45)
	surface.DrawTexturedRectRotated(W / 2, H * 0.225, W, H * 0.45, 180)

	-- behind the limb: the roll on its way up, and the band to it
	local ph = G.p % 1
	local back = not G.snip and G.p > 0 and ph >= 0.5
	local reach = half + size * 0.34
	local step = size * 0.045
	local lane = (floor(min(G.p, n - 0.001)) - (n - 1) / 2) * step
	local ry = cy + Along(G.p) * reach
	local rx = cx + lane + size * 0.03 + sin(now * 31) * size * 0.012 * G.pain
	local rs = size * 0.62 * (1 - 0.25 * frac)
	local function Roll(shade)
		surface.SetMaterial(matRoll)
		if shade == 1 then
			surface.SetDrawColor(0, 0, 0, 120 * a)
			surface.DrawTexturedRectRotated(rx + 3, ry + 4, rs, rs, G.p * -620)
		end
		surface.SetDrawColor(255 * shade, 255 * shade, 255 * shade, 255 * a)
		surface.DrawTexturedRectRotated(rx, ry, rs, rs, G.p * -620)
	end
	if back then
		Ribbon(rx, ry, cx + lane, cy + half * 0.9, size * 0.12, size * 0.135, a)
		Roll(0.62)
	end

	Limb(cx, cy, size, half, a, frac)

	-- the wound, and what comes out of it
	draw.NoTexture()
	local wx, wy = cx - size * 1.42, cy - half * 0.22
	surface.SetDrawColor(74, 8, 8, 255 * a)
	local pts = {}
	for i = 0, 15 do
		local t = i / 16 * 2 * pi
		local r = 0.8 + 0.3 * UI.Noise(i, 3)
		pts[#pts + 1] = { x = wx + cos(t) * size * 0.2 * r, y = wy + sin(t) * size * 0.075 * r }
	end
	surface.DrawPoly(pts)
	surface.SetDrawColor(150, 14, 14, 255 * a)
	for i, q in ipairs(pts) do q.x, q.y = wx + (q.x - wx) * 0.62, wy + (q.y - wy) * 0.55 end
	surface.DrawPoly(pts)
	for _, d in ipairs(G.drops) do
		surface.SetDrawColor(150 + 40 * UI.Noise(d.r, 1), 8, 10, 235 * a)
		local l = max(d.r, abs(d.vy) * 0.014)
		surface.DrawRect(cx + d.x - d.r, cy + d.y - l, d.r * 2, l * 2)
	end

	-- what is on, turn over turn
	local full = floor(G.p)
	for i = 1, min(full, n) do Pass(cx, cy, size, half, (i - 1 - (n - 1) / 2) * step, 1, a, 0.86 + 0.05 * i) end
	if full < n and G.p > 0 then Pass(cx, cy, size, half, lane, min(ph * 2, 1), a, 0.92 + 0.12 * G.tight) end

	if not G.snip then
		if not back then
			if G.p > 0 then
				local ey = cy + clamp(Along(G.p), -1, 1) * half
				Ribbon(cx + lane, ey, rx, ry, size * 0.135, size * 0.12, a)
			end
			Roll(1)
		end
		-- which way
		G.lead = Lerp(min(FrameTime() * 8, 1), G.lead, G.drag and G.vel > 0.1 and 0.2 or 1)
		local dir = ph < 0.5 and 1 or -1
		for i = 1, 3 do
			local x, y = cx + size * 0.95, cy + dir * (i - 2) * size * 0.2
			local z = size * 0.075
			surface.SetDrawColor(255, 255, 255, (60 + 80 * (sin(now * 6 - i * 0.9) + 1)) * a * G.lead)
			for o = 0, 1 do
				surface.DrawLine(x - z, y - dir * z * 0.6 + o, x, y + dir * z * 0.4 + o)
				surface.DrawLine(x + z, y - dir * z * 0.6 + o, x, y + dir * z * 0.4 + o)
			end
		end
	else
		local ax, ay, bx, by, tx, ty = Tail(cx, cy, size, half)
		local w = size * 0.13
		local c = G.cut and now - G.cut
		local dx, dy = bx - ax, by - ay
		local l = math.sqrt(dx * dx + dy * dy)
		dx, dy = dx / l, dy / l
		if not c then
			Ribbon(ax, ay, bx, by, w, w * 0.86, a)
			-- the mark: across the band
			local on = 0.55 + 0.45 * sin(now * 5)
			surface.SetDrawColor(255, 255, 255, (120 + 120 * max(on, G.near or 0)) * a)
			local nx, ny = -dy, dx
			for i = -3, 3 do
				if i % 2 ~= 0 then
					local k0, k1 = (i - 0.5) / 3 * w * 1.5, (i + 0.5) / 3 * w * 1.5
					surface.DrawLine(tx + nx * k0, ty + ny * k0, tx + nx * k1, ty + ny * k1)
					surface.DrawLine(tx + nx * k0, ty + ny * k0 + 1, tx + nx * k1, ty + ny * k1 + 1)
				end
			end
		else
			-- the end drops onto the limb and is tucked in, the rest is gone
			local k = E(c / 0.22)
			local ex, ey = Lerp(k, tx, ax + size * 0.32), Lerp(k, ty, ay + size * 0.1)
			Ribbon(ax, ay, ex, ey, w, w, a, size * 0.05 * k)
			local up = c * c * size * 26 + c * size * 3
			local curl = clamp(1 - c * 2.4, 0, 1)
			if curl > 0 then Ribbon(tx + dx * up, ty + dy * up, tx + dx * up + (bx - tx) * curl, ty + dy * up + (by - ty) * curl, w * 0.86, w * 0.86, a * curl, size * 0.3 * (1 - curl)) end
		end
		-- the shears: across the band, from the right
		local x, y = G.sx or tx, G.sy or ty
		local come = E((now - G.snip) / 0.35)
		local want = math.deg(math.atan2(-dx, -dy)) -- (straight across it)
		local d = size * 1.7 * 27 / 256
		local rad = math.rad(want)
		local fx, fy = cos(rad), -sin(rad)
		if fx > 0 then want, fx, fy = want + 180, -fx, -fy end
		local gone = c and E((c - 0.2) / 0.35) or 0
		Shears(x - fx * d * 1.9 + gone * size, y - fy * d * 1.9 + gone * size * 1.4 + (1 - come) * size, want, 15 * G.open, size, a * come * (1 - gone))
	end

	-- whose limb, over it
	local name = string.upper(D.Names[s.zone] or "")
	local own = D.BodyOf(s.target) == D.BodyOf(LocalPlayer())
	if hg.Kit and hg.Kit.Say then name = hg.Kit.Say("tqgame" .. G.at, name) or name end
	local ty = H * 0.1
	UI.Spaced(own and "TOURNIQUET ON MY" or "TOURNIQUET ON THEIR", "FracBand_Label", cx, ty, Color(160, 160, 160, 255 * a), 4)
	draw.SimpleText(name, "FracBand_Big", cx + 2, ty + ScreenScale(7) + 2, Color(0, 0, 0, 200 * a), TEXT_ALIGN_CENTER)
	draw.SimpleText(name, "FracBand_Big", cx, ty + ScreenScale(7), Color(244, 242, 236, 255 * a), TEXT_ALIGN_CENTER)

	-- the turns, under it
	local by = cy0 + half + size * 0.95
	local len, gap = size * 0.24, size * 0.05
	local x = cx - (n * (len + gap) - gap) / 2
	for i = 1, n do
		local k = clamp(G.p - i + 1, 0, 1)
		surface.SetDrawColor(255, 255, 255, 36 * a)
		surface.DrawRect(x, by, len, 3)
		surface.SetDrawColor(214, 96, 84, 255 * a)
		surface.DrawRect(x, by, len * k, 3)
		x = x + len + gap
	end
	local note, col = "TURN " .. min(floor(G.p) + 1, n) .. " OF " .. n, Color(170, 170, 170, 255 * a)
	if G.cut then note = "DONE"
	elseif G.snip then
		note = "SNIP IT AT THE MARK"
		if G.miss and now - G.miss < 0.9 then note, col = "MISSED THE MARK", Color(210, 80, 70, 255 * a) end
	elseif G.cramp then note, col = "HOLD ON TO IT", Color(224, 92, 78, 255 * a)
	elseif G.loose and now - G.loose < 0.25 then note, col = "IT'S COMING LOOSE", Color(224, 92, 78, 255 * a) end
	UI.Spaced(note, "FracBand_Label", cx, by + ScreenScale(5), col, 3)
end