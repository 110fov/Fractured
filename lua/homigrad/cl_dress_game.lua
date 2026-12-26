-- Turning the bandage yourself (hg_bandage_minigame 1, off by default). The clock, the
-- wounds and the hands on the body are sh_dress.lua: the hands go round as fast as the roll
-- is turned here.
--
-- Take the roll and lead it round, as often as the wound needs. It has some weight: it comes
-- up to speed, and rolls on a little when it is let go. In the middle there is only the
-- blood, and it gets smaller and paler with every turn.

hg = hg or {}
hg.Dress = hg.Dress or {}
local D = hg.Dress

local IsValid = IsValid
local sin, cos, clamp, pi, max, min, abs, floor = math.sin, math.cos, math.Clamp, math.pi, math.max, math.min, math.abs, math.floor
local matRoll = Material("vgui/bandageroll.png", "smooth mips")
local matDrop = Material("vgui/fractured/blood_drop.png", "smooth mips")
local gradMat = hg.GradMat and hg.GradMat("vgui/gradient-d") or Material("vgui/gradient-d")

local G -- the one that is open

local function Fonts()
	local face = (hg and hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight, italic)
		surface.CreateFont(name, { font = face, size = max(12, floor(size * ScrH() / 1080)), weight = weight or 400, italic = italic, antialias = true, extended = true })
	end
	mk("FracBand_Big", 46, 500)
	mk("FracBand_Mid", 26, 400, true)
	mk("FracBand_Label", 15, 600)
end
Fonts()
hook.Add("OnScreenSizeChanged", "FracBandage_Fonts", Fonts)

local function Snd(list, vol, pitch)
	local lp = LocalPlayer()
	if IsValid(lp) then lp:EmitSound(istable(list) and list[math.random(#list)] or list, 60, pitch or 100, vol or 0.5, CHAN_AUTO) end
end

local function Send(p)
	net.Start("hg_dress_p")
	net.WriteFloat(p)
	net.SendToServer()
end

function D.OpenGame(s)
	if s.tq and D.Tq then return D.Tq.Open(s) end
	G = { s = s, at = RealTime(), ang = -90, p = 0, vel = 0, buf = 0, build = 0, strain = 0, shown = 1, seed = math.random(1, 900), rot = 0, sent = 0, glow = 0, lead = 1, drop = 1 }
	gui.EnableScreenClicker(true)
end

function D.CloseGame()
	if D.Tq then D.Tq.Close() end
	if not G then return end
	G = nil
	gui.EnableScreenClicker(false)
end
function D.GameOpen() return G ~= nil or D.Tq ~= nil and D.Tq.IsOpen() end

local function Geometry()
	local size = ScreenScale(64)
	return ScrW() / 2, ScrH() / 2, size, size * 1.05
end

hook.Add("Think", "hg_dress_game", function()
	if not G then return end
	local lp = LocalPlayer()
	local s = G.s
	if not IsValid(lp) or lp.hgDress ~= s or not lp:Alive() then D.CloseGame() return end
	if input.IsMouseDown(MOUSE_RIGHT) and RealTime() - G.at > 0.4 or gui.IsGameUIVisible() then
		Send(-1)
		D.CloseGame()
		return
	end
	local dt, now = min(FrameTime(), 0.05), RealTime()
	local cx, cy, size, track = Geometry()
	local need = s.turns * 360
	local mx, my = input.GetCursorPos()
	local ma = math.deg(math.atan2(my - cy, mx - cx))
	local far = math.sqrt((mx - cx) ^ 2 + (my - cy) ^ 2)
	local ready = CurTime() - s.at > D.PULL - 0.25
	local away = abs(math.AngleDifference(ma, G.ang))
	G.over = ready and abs(far - track) < size * 0.42 and away < 34

	-- pain comes in waves: a heartbeat says one is coming, then the hands cramp. Whoever keeps
	-- pulling through it loses the roll, whoever holds still for a moment keeps it
	local org = lp.organism
	local pain = clamp(((org and org.pain) or 0) / 100, 0, 1)
	G.pain = pain
	if pain > 0.15 and G.p > 20 and not s.over then
		G.next = G.next or now + math.Rand(1.2, 2.2)
		if now >= G.next then
			G.wave = now
			G.next = now + math.Rand(2.2, 3.6) * (1.35 - 0.6 * pain)
			Snd("player/heartbeat1.wav", 0.35 + 0.4 * pain, math.random(96, 104))
		end
	end
	local wave = G.wave and now - G.wave or 9
	local cramp = wave > 0.42 and wave < 0.92

	local down = input.IsMouseDown(MOUSE_LEFT)
	if down and not G.drag and G.over and (G.again or 0) < now then G.drag, G.last = true, ma end
	if not down then G.drag = false end

	if G.drag then
		local d = math.AngleDifference(ma, G.last)
		G.last = ma
		-- (a cursor in the middle of it has no direction)
		if far > size * 0.25 then G.buf = clamp(G.buf + d, 0, 130) end
		G.build = min(G.build + dt * (d > 0 and 0.75 or -0.4), 1)
	else
		G.build = max(G.build - dt * 1.1, 0)
		G.buf = G.buf * math.exp(-dt * (5 - 3 * G.build))
	end
	G.build = max(G.build, 0)

	-- it follows like something that weighs a little
	local top = (300 + 165 * G.build) * (1 - 0.42 * pain) * (cramp and 0.55 or 1)
	local want = ready and min(G.buf * 9, top) or 0
	G.vel = Lerp(1 - math.exp(-dt * (want > G.vel and 13 or 8)), G.vel, want)
	local step = min(G.vel * dt, need - G.p)
	if step > 0 then
		G.p, G.ang = G.p + step, G.ang + step
		G.buf = max(G.buf - step, 0)
		G.rot = (G.rot + step * 3.4) % 360
	end

	if cramp and G.drag then
		G.strain = min(G.strain + dt * clamp((G.vel - 60) / 110, 0, 1) * (2 + 2.4 * pain), 1)
	else
		G.strain = max(G.strain - dt * 2.5, 0)
	end
	if G.strain >= 1 then
		-- the last bit unravels
		G.strain, G.drag, G.buf, G.vel, G.build = 0, false, 0, 0, 0
		G.slip, G.again = now, now + 0.35 + 0.4 * pain
		Snd({ "fzk/me_cloth_sidestep1.wav", "fzk/me_cloth_sidestep2.wav", "fzk/me_cloth_sidestep3.wav" }, 0.5, math.random(90, 105))
	end

	s.p = min(G.p / 360, s.turns)
	if s.turns - s.p < 0.004 then s.p = s.turns end
	if G.sent ~= s.p and (G.sendAt or 0) < now then
		G.sendAt = now + 0.09
		G.sent = s.p
		Send(s.p)
	end
	if s.over and CurTime() - s.over > 0.35 then D.CloseGame() end
end)

---------------------------------------------------------------------------
-- drawing
---------------------------------------------------------------------------
local quad = { {}, {}, {}, {} }
local function Quad(x1, y1, x2, y2, x3, y3, x4, y4)
	quad[1].x, quad[1].y, quad[2].x, quad[2].y = x1, y1, x2, y2
	quad[3].x, quad[3].y, quad[4].x, quad[4].y = x3, y3, x4, y4
	surface.DrawPoly(quad)
end
local function Ring(cx, cy, r1, r2, a0, a1, step)
	if a1 <= a0 then return end
	local n = max(math.ceil((a1 - a0) / (step or 4)), 1)
	draw.NoTexture()
	for i = 0, n - 1 do
		local s, e = math.rad(a0 + (a1 - a0) * i / n), math.rad(a0 + (a1 - a0) * (i + 1) / n)
		local cs, ss, ce, se = cos(s), sin(s), cos(e), sin(e)
		Quad(cx + cs * r2, cy + ss * r2, cx + ce * r2, cy + se * r2, cx + ce * r1, cy + se * r1, cx + cs * r1, cy + ss * r1)
	end
end
local function Noise(a, b)
	local v = sin(a * 12.9898 + b * 78.233) * 43758.5453
	return v - floor(v)
end
local function Wave(seed, deg, waves)
	local r = math.rad(deg)
	return 0.5 + 0.25 * sin(r * waves + seed * 1.7) + 0.25 * sin(r * (waves + 2) + seed * 2.9)
end
local function Spaced(text, font, x, y, col, spacing)
	surface.SetFont(font)
	local w, chars = -spacing, {}
	for ch in string.gmatch(text, utf8 and utf8.charpattern or ".") do
		local cw = surface.GetTextSize(ch)
		chars[#chars + 1] = { ch, cw }
		w = w + cw + spacing
	end
	local px = x - w / 2
	for _, c in ipairs(chars) do
		draw.SimpleText(c[1], font, px + 1, y + 1, Color(0, 0, 0, col.a * 0.8))
		draw.SimpleText(c[1], font, px, y, col)
		px = px + c[2] + spacing
	end
end

-- the cloth: one long spiral, every turn over the edge of the last. Blood comes through the first
local function Layers(cx, cy, deg, r0, step, half, seed, sev)
	if deg <= 0 then return end
	draw.NoTexture()
	local n = math.ceil(deg / 6)
	local px1, py1, px2, py2
	for i = 0, n do
		local at = min(i * 6, deg)
		local l = at / 360
		local a = math.rad(at - 90)
		local mid = r0 + l * step + (Wave(seed + floor(l), at, 3) - 0.5) * step * 0.6
		local wide = half * (1.02 + 0.3 * (Wave(seed + 20 + floor(l), at, 5) - 0.5))
		local c, s = cos(a), sin(a)
		local x1, y1, x2, y2 = cx + c * (mid - wide), cy + s * (mid - wide), cx + c * (mid + wide), cy + s * (mid + wide)
		if px1 then
			local shade = 198 + min(l, 6) * 7 + 9 * (Noise(seed, i) - 0.5)
			local soak = sev * 0.6 * 0.62 ^ floor(l) * max(Wave(seed + 40, at, 2) - 0.45, 0) * 2
			surface.SetDrawColor(Lerp(soak, shade, 146), Lerp(soak, shade - 6, 30), Lerp(soak, shade - 19, 26), 250)
			Quad(px2, py2, x2, y2, x1, y1, px1, py1)
			surface.SetDrawColor(112, 99, 84, 165)
			surface.DrawLine(px2, py2, x2, y2)
			surface.DrawLine(px1, py1, x1, y1)
			surface.SetDrawColor(120, 110, 96, 55)
			surface.DrawLine(x1, y1, x2, y2)
		end
		px1, py1, px2, py2 = x1, y1, x2, y2
	end
end

-- (for cl_tourniquet_game.lua)
D.UI = { Quad = Quad, Ring = Ring, Spaced = Spaced, Noise = Noise, Snd = Snd, Send = Send }

function D.DrawGame()
	if D.Tq and D.Tq.IsOpen() then return D.Tq.Draw() end
	if not G then return end
	local s = G.s
	local W, H = ScrW(), ScrH()
	local cx, cy, size, track = Geometry()
	local now, dt = RealTime(), FrameTime()
	local intro = 1 - (1 - clamp((now - G.at) / 0.35, 0, 1)) ^ 3
	local turns = s.turns
	local frac = clamp(G.p / (turns * 360), 0, 1)
	local sev = clamp(s.load / 40, 0.12, 1)

	surface.SetDrawColor(0, 0, 0, 96 * intro)
	surface.DrawRect(0, 0, W, H)
	surface.SetMaterial(gradMat)
	surface.SetDrawColor(0, 0, 0, 170 * intro)
	surface.DrawTexturedRect(0, H * 0.55, W, H * 0.45)
	surface.DrawTexturedRectRotated(W / 2, H * 0.225, W, H * 0.45, 180)

	-- the blood: smaller and paler, nothing else happens to it
	G.drop = Lerp(1 - math.exp(-dt * 5), G.drop, 1 - frac)
	local k = G.drop
	local ds = size * (0.4 + 0.75 * k) * (0.85 + 0.15 * sev) * (0.7 + 0.3 * intro)
	local pale = 1 - k
	surface.SetMaterial(matDrop)
	surface.SetDrawColor(0, 0, 0, 120 * intro)
	surface.DrawTexturedRect(cx - ds / 2 + 2, cy - ds / 2 + 3, ds, ds)
	surface.SetDrawColor(Lerp(pale, 176, 240), Lerp(pale, 14, 218), Lerp(pale, 16, 212), 255 * intro)
	surface.DrawTexturedRect(cx - ds / 2, cy - ds / 2, ds, ds)

	-- the cloth round it
	local half, step = size * 0.045, size * 0.034
	local r0 = track - size * 0.12
	Layers(cx, cy, G.p, r0, step, half, G.seed, sev)
	local rim = r0 + turns * step + half + size * 0.06
	draw.NoTexture()
	for i = 0, 71, 2 do
		surface.SetDrawColor(255, 255, 255, 34 * intro)
		Ring(cx, cy, rim, rim + 2, i * 5, i * 5 + 3, 3)
	end

	-- the roll
	local rad = math.rad(G.ang)
	local wave = G.wave and now - G.wave or 9
	local cramp = wave < 0.92 and (wave < 0.42 and wave / 0.42 * 0.4 or 1) or 0
	local pain = G.pain or 0
	local shake = size * (0.02 * pain + 0.045 * cramp * (0.4 + pain))
	local at = r0 + (G.p / 360) * step + size * 0.1
	local rx, ry = cx + cos(rad) * at + sin(now * 37) * shake, cy + sin(rad) * at + cos(now * 29) * shake
	G.glow = Lerp(min(dt * 12, 1), G.glow, G.drag and 1 or G.over and 0.6 or 0)
	local rs = size * 0.46 * (1 + G.glow * 0.07) * (1 - 0.22 * frac)
	surface.SetMaterial(matRoll)
	surface.SetDrawColor(0, 0, 0, 120 * intro)
	surface.DrawTexturedRectRotated(rx + 3, ry + 4, rs, rs, G.rot)
	surface.SetDrawColor(255, 255, 255, 255 * intro)
	surface.DrawTexturedRectRotated(rx, ry, rs, rs, G.rot)
	if G.glow > 0.02 then
		surface.SetDrawColor(255, 255, 255, 170 * G.glow * intro)
		Ring(rx, ry, rs * 0.6, rs * 0.6 + max(1.5, size * 0.012), 0, 360, 6)
	end

	-- which way to go
	G.lead = Lerp(min(dt * 8, 1), G.lead, G.drag and 0.25 or 1)
	if G.p < turns * 360 then
		for i = 1, 4 do
			local a = rad + math.rad(12 + i * 9)
			local px, py = cx + cos(a) * at, cy + sin(a) * at
			local tx, ty, nx, ny = -sin(a), cos(a), cos(a), sin(a)
			local z = size * 0.055
			surface.SetDrawColor(255, 255, 255, (60 + 75 * (sin(now * 5 - i * 0.9) + 1)) * intro * G.lead)
			for o = 0, 1 do
				surface.DrawLine(px - tx * z + nx * z + o, py - ty * z + ny * z, px + tx * z * 0.4 + o, py + ty * z * 0.4)
				surface.DrawLine(px - tx * z - nx * z + o, py - ty * z - ny * z, px + tx * z * 0.4 + o, py + ty * z * 0.4)
			end
		end
	end

	-- pain closing in on the hands
	if wave < 0.92 then
		local near = clamp(wave / 0.42, 0, 1)
		local rr = rs * Lerp(near * near, 1.7, 0.72)
		surface.SetDrawColor(214, 64, 52, (wave < 0.42 and 60 + 130 * near or 220 * (1 - (wave - 0.42))) * intro)
		Ring(rx, ry, rr, rr + max(2, size * (0.014 + 0.05 * G.strain)), 0, 360, 8)
	end

	-- whose limb, over it
	local name = string.upper(D.Names[s.zone] or "")
	local own = D.BodyOf(s.target) == D.BodyOf(LocalPlayer())
	if hg.Kit and hg.Kit.Say then name = hg.Kit.Say("dressgame" .. G.at, name) or name end
	local ty = H * 0.1
	Spaced(own and "BANDAGING MY" or "BANDAGING THEIR", "FracBand_Label", cx, ty, Color(160, 160, 160, 255 * intro), 4)
	draw.SimpleText(name, "FracBand_Big", cx + 2, ty + ScreenScale(7) + 2, Color(0, 0, 0, 200 * intro), TEXT_ALIGN_CENTER)
	draw.SimpleText(name, "FracBand_Big", cx, ty + ScreenScale(7), Color(244, 242, 236, 255 * intro), TEXT_ALIGN_CENTER)

	-- the turns, under it
	local by = cy + rim + size * 0.22
	local len, gap = size * 0.2, size * 0.05
	local x = cx - (turns * (len + gap) - gap) / 2
	for i = 1, turns do
		local d = clamp(G.p / 360 - i + 1, 0, 1)
		surface.SetDrawColor(255, 255, 255, 36 * intro)
		surface.DrawRect(x, by, len, 3)
		surface.SetDrawColor(240, 236, 226, 255 * intro)
		surface.DrawRect(x, by, len * d, 3)
		x = x + len + gap
	end
	local note, col = "TURN " .. min(floor(G.p / 360) + 1, turns) .. " OF " .. turns, Color(170, 170, 170, 255 * intro)
	local slip = G.slip and clamp(1 - (now - G.slip) / 1.2, 0, 1) or 0
	if slip > 0 then note, col = "LOST MY GRIP", Color(210, 80, 70, 255 * slip)
	elseif wave > 0.05 and wave < 0.92 then note, col = "HOLD STILL", Color(224, 92, 78, 255 * intro) end
	Spaced(note, "FracBand_Label", cx, by + ScreenScale(5), col, 3)
end