local MODE = MODE

-- Overdrive, what is on the screen: two colours that run into each other, a rev counter that
-- climbs through the gears, what fate has put in your hands, and the end of it.
-- (Paint, people, the meter, the cameras for the dead: Beatdown's, through hg.BeatUI)

hg.Overdrive = hg.Overdrive or {}
local K, S, OD = hg.Kit, hg.BeatUI, hg.Overdrive
if not K or not S or not S.Parts then return end
local U = K.U
local clamp, sin, cos, pi, floor, max, min, rand = math.Clamp, math.sin, math.cos, math.pi, math.floor, math.max, math.min, math.Rand
local P = S.Parts
local BLUE, RED = 2, 3
local SONG = "fractured/music/overdrive.wav"
local MARK = Material("vgui/fractured/beatdown/od_mark.png", "smooth mips")
local INTRO, TAKE, OPEN = 10.4, 3.7, 9.3
local function T(s) return hg.LangTranslate and hg.LangTranslate(s) or s end
local function Snd(...) return hg.BeatdownMode.BeatSound(...) end
local function Own(path, pitch, vol) local lp = LocalPlayer() if IsValid(lp) then lp:EmitSound(path, 0, pitch or 100, vol or 0.7, CHAN_STATIC) end end
local function Once(key, fn) S.hits = S.hits or {} if not S.hits[key] then S.hits[key] = true fn() end end
local BONE = Color(250, 245, 232)

-- crossed blades instead of a fist, and the poster out of the way of the weapon
function OD.Changed(on)
	S.mark = on and MARK or nil
	S.posterY = on and 0.36 or nil
	-- (what you start with is told before this is: it stays)
	OD.boom, OD.photo = nil, nil
	-- (left over, it would keep Beatdown from saying anything)
	S.spat = nil
	if not on then OD.card = nil end
	if not on and hg.RoundMusic and hg.RoundMusic.Speed then hg.RoundMusic.Speed(1) end
end

---------------------------------------------------------------------------
-- the music: from the intro until it is decided, a little faster while it lasts
---------------------------------------------------------------------------
local fast
local function Music()
	local M = hg.RoundMusic
	if not M then return end
	if not M.Playing(SONG) then
		fast = nil
		M.Play(SONG, { vol = 0.43, fade = 1.2, on = function() return OD.On() and zb.ROUND_STATE ~= 3 end })
	end
	local k = OD.Hot() and 1.06 or 1
	if M.Speed and fast ~= k then fast = k M.Speed(k) end
end

---------------------------------------------------------------------------
-- two colours along a seam that leans forward. seam: how far right of the middle, off: how far apart
---------------------------------------------------------------------------
-- (what is drawn turned is cut off where it would leave the screen unturned: so the colour itself is
-- a plain shape, and only the torn edge is turned)
local LEAN = 0.2493 -- how far the seam goes to the side on its way down
local quad = { { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 } }
local function Edge(w, h, x, side, r, g, b, seed)
	local e = U(52)
	local k, x1 = LEAN * h / 2, x + side * e * 1.03
	local top, low = x1 + k, x1 - k
	draw.NoTexture()
	surface.SetDrawColor(r, g, b, 255)
	if side < 0 and max(top, low) > 0 then
		quad[1].x, quad[1].y, quad[2].x, quad[2].y, quad[3].x, quad[3].y, quad[4].x, quad[4].y = min(low, 0) - 9, 0, top, 0, low, h, min(low, 0) - 9, h
		surface.DrawPoly(quad)
	elseif side > 0 and min(top, low) < w then
		quad[1].x, quad[1].y, quad[2].x, quad[2].y, quad[3].x, quad[3].y, quad[4].x, quad[4].y = top, 0, max(top, w) + 9, 0, max(top, w) + 9, h, low, h
		surface.DrawPoly(quad)
	end
	local m = Matrix()
	m:Translate(Vector(x, h / 2, 0))
	m:Rotate(Angle(0, 104, 0))
	m:Translate(Vector(-w / 2, -h / 2, 0))
	cam.PushModelMatrix(m)
	K.Sheet(w / 2 - h * 0.62, side < 0 and h / 2 or h / 2 - e - 3, h * 1.24, e + 3, r, g, b, 255, seed, side > 0, e)
	cam.PopModelMatrix()
end
local function Halves(w, h, seam, offL, offR)
	local b, r = S.Paint(BLUE), S.Paint(RED)
	local x = w / 2 + seam
	Edge(w, h, x + offR - U(12), 1, 8, 7, 7, 23)
	Edge(w, h, x + offR, 1, r.r, r.g, r.b, 21)
	Edge(w, h, x - offL + U(14), -1, 8, 7, 7, 27)
	Edge(w, h, x - offL, -1, b.r, b.g, b.b, 25)
end
-- the rev counter. at: 0..1 of the whole dial; a: how much of it is there
local A0, A1 = math.rad(-128), math.rad(128)
local tri = { { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 } }
local function Dial(cx, cy, r, at, gear, big)
	local now = RealTime()
	local n = OD.MAX or 6
	K.Disc(cx + U(4), cy + U(6), r * 1.1, 0, 0, 0, 170)
	K.Disc(cx, cy, r * 1.08, 15, 13, 12, 250)
	local step = (A1 - A0) / n
	for i = 1, n do
		local a, b = A0 + (i - 1) * step + 0.03, A0 + i * step - 0.03
		local k = clamp(at * n - (i - 1), 0, 1)
		local last = i == n
		S.Piece(cx, cy, r * 0.76, r, a, b, i * 5, last and 96 or 62, last and 22 or 57, last and 16 or 52, 255)
		if k > 0 then S.Piece(cx, cy, r * 0.76, r, a, a + (b - a) * k, i * 5, last and 238 or 240, last and 46 or Lerp(i / n, 232, 150), last and 26 or Lerp(i / n, 212, 60), 255) end
	end
	local shake = at > 0.83 and sin(now * 61) * 0.025 or sin(now * 13) * 0.006
	local a = A0 + (A1 - A0) * at + shake
	local s, c = sin(a), -cos(a)
	draw.NoTexture()
	surface.SetDrawColor(236, 44, 26, 255)
	local wide = r * 0.075
	tri[1].x, tri[1].y = cx + s * r * 0.97, cy + c * r * 0.97
	tri[2].x, tri[2].y = cx - c * wide, cy + s * wide
	tri[3].x, tri[3].y = cx + c * wide, cy - s * wide
	surface.DrawPoly(tri)
	K.Disc(cx, cy, r * 0.5, 15, 13, 12, 255)
	local hot = gear >= n
	draw.SimpleText(hot and "OD" or gear, big or "BD_Big", cx + (hot and rand(-1, 1) * U(2) or 0), cy - U(3), hot and Color(255, 74, 40) or BONE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

-- weapons going by, faster than you can count them
local list
local function Reel()
	if list then return list end
	list = {}
	for i, tier in ipairs(OD.TIERS or {}) do for _, c in ipairs(tier) do local m = K.WeaponModel(c) if m and not list[c] then list[c] = true list[#list + 1] = { c, m, i } end end end
	return list
end
local function Name(class)
	local w = weapons.GetStored(class)
	return w and T(w.PrintName or class) or class
end

---------------------------------------------------------------------------
-- the start
---------------------------------------------------------------------------
local function DrawIntro(t, w, h)
	local mine = hg.BeatdownTeam(LocalPlayer())
	if mine ~= BLUE and mine ~= RED then mine = BLUE end
	local way = mine == BLUE and 1 or -1
	local take = K.InOut((t - TAKE) / 0.5)
	local frame = floor(t * 12)
	if t < OPEN then
		surface.SetDrawColor(9, 8, 8, 255)
		surface.DrawRect(0, 0, w, h)
	end
	if take < 1 then
		-- they come at each other, meet, and neither gives way
		local HIT = 0.62
		local come = clamp(t / HIT, 0, 1) ^ 2.4
		local off = (1 - come) * w * 0.8
		local push = t > HIT and sin((t - HIT) * 21) * U(34) * math.exp(-(t - HIT) * 4) + sin(t * 2.6) * U(12) or 0
		local seam = push + way * take * w * 0.95
		Halves(w, h, seam, off, off)
		local a = 1 - clamp(take * 2.4, 0, 1)
		for _, n in ipairs({ BLUE, RED }) do
			local s = n == BLUE and -1 or 1
			local c = S.Paint(n)
			local x0 = s * off + (n == mine and 0 or -way * 0 + s * take * w * 0.7)
			local people = P.Mates(n)
			local vw = w * 0.5
			if #people > 0 and take < 0.5 then
				local up = K.Back(clamp((t - 0.3) / 0.35, 0, 1)) * (n == mine and 1 - clamp(take * 2.5, 0, 1) or 1)
				local jolt = max(0, 1 - math.abs(t - HIT - 0.05) / 0.14) * U(38)
				S.Lineup(people, w * (n == BLUE and 0.25 or 0.75) - vw / 2 + x0 - s * jolt, h * 0.2, vw, h * 0.8, { tint = c, span = 84, z = 38, spread = 23, light = 1.5, rise = function(j) return clamp(up * 1.2 - j * 0.04, 0, 1) end })
			end
			local name = string.upper(T(MODE.BD_TEAMS[n].name))
			draw.SimpleText(name, "BD_Huge", w * (n == BLUE and 0.04 or 0.96) + x0, h * 0.12, S.InkOn(n, 255 * a), n == BLUE and TEXT_ALIGN_LEFT or TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
		if t > HIT then
			Once("crash", function()
				Snd("title", 78, 1)
				Own("physics/concrete/boulder_impact_hard" .. math.random(1, 4) .. ".wav", 88, 0.8)
				util.ScreenShake(EyePos(), 10, 30, 0.7, 500)
			end)
			local s = t - HIT
			if s < 0.1 then surface.SetDrawColor(250, 246, 236, 255 * (1 - s / 0.1)) surface.DrawRect(0, 0, w, h) end
			if s < 0.5 then S.Rays(w / 2, h / 2, h * (0.1 + s), w, 54, frame, 0.03, 250, 244, 232, 230 * (1 - s / 0.5)) end
		end
		-- everything you may be handed goes past underneath
		local r = t - 2.35
		if r > 0 and a > 0 then
			Once("reel", function() Own("ambient/machines/slicer1.wav", 140, 0.35) end)
			local all = Reel()
			local bh = U(170)
			local by = h - bh * K.Out(r / 0.2) * a
			K.Tilt(nil, w / 2, by + bh / 2, -1.5, 1)
			K.Sheet(-w * 0.1, by, w * 1.2, bh * 1.6, 13, 11, 10, 250, 41, false, U(24))
			K.TiltEnd()
			local cell = U(270)
			local roll = r * U(1500)
			for i = 0, math.ceil(w / cell) + 1 do
				local q = floor(roll / cell) + i
				local d = all[(q * 7) % max(#all, 1) + 1]
				if d then K.Model(d[2], i * cell - roll % cell - U(20), by + U(12), cell * 0.94, bh * 0.86, { yaw = 0, light = 1.5 }) end
			end
		end
		local tt = t - 1.45
		if tt > 0 then
			Once("title", function() Snd("title", 86, 1) util.ScreenShake(EyePos(), 8, 30, 0.6, 500) end)
			local go = take * w * 0.45
			if tt < 0.14 then
				surface.SetDrawColor(250, 246, 236, 255)
				surface.DrawRect(0, 0, w, h)
				S.Rays(w / 2, h / 2, h * 0.3, w, 60, frame, 0.03, 0, 0, 0, 255)
			end
			local c = Color(BONE.r, BONE.g, BONE.b, 255 * a)
			S.Slam("OVER", "BD_Title", w * 0.36 - go, h * 0.38, tt, c, { deep = U(16), shake = 22, tilt = -6 })
			if tt > 0.26 then
				Once("title2", function() Snd("title", 72, 1) end)
				S.Slam("DRIVE", "BD_Title", w * 0.62 + go, h * 0.61, tt - 0.26, c, { deep = U(16), shake = 30, tilt = -6 })
			end
		end
		K.Grain(0, 0, w, h, 14)
		return
	end

	local c = S.Paint(mine)
	local open = clamp((t - OPEN) / (INTRO - OPEN), 0, 1)
	if open > 0 then
		-- the same seam again, and the road is free
		local go = K.InOut(open) * w * 0.85
		Edge(w, h, w / 2 - U(40) + go, 1, c.r, c.g, c.b, 5)
		Edge(w, h, w / 2 + U(40) - go, -1, c.r * 0.92, c.g * 0.92, c.b * 0.92, 9)
		local ft = t - OPEN - 0.1
		if ft > 0 then
			Once("go", function() Snd("fight", 92, 0.9) end)
			S.Slam(T("GO"), "BD_Title", w / 2, h * 0.47, ft, Color(250, 245, 232, 255 * (1 - clamp((ft - 0.62) / 0.3, 0, 1))), { deep = U(16), shake = 18 })
		end
		return
	end
	local s = t - TAKE - 0.45
	surface.SetDrawColor(c.r, c.g, c.b, 255)
	surface.DrawRect(0, 0, w, h)
	-- the lines get longer and faster until it starts
	local rev = clamp((t - 7.4) / (OPEN - 7.4), 0, 1)
	S.Rays(w * 0.64, h * 0.52, h * Lerp(rev, 0.36, 0.2), w, 46, floor(t * Lerp(rev, 7, 16)), 0.034, c.r * 0.6, c.g * 0.6, c.b * 0.6, 255)
	K.Grad("d", 0, h * 0.55, w, h * 0.45, 0, 0, 0, 130)
	local ink = S.InkOn(mine, 255)
	local team, lp = P.Mates(mine), LocalPlayer()
	table.sort(team, function(a, b) if (a == lp) ~= (b == lp) then return a == lp end return a:EntIndex() < b:EntIndex() end)
	S.Lineup(team, w * 0.28, h * 0.06, w * 0.72, h * 0.94, { tint = c, span = 76, z = 41, light = 1.45, rise = function(i) return K.Back(clamp((s - 0.15 - i * 0.12) / 0.38, 0, 1)) end })
	if s > 0.05 then
		Once("mine", function() Snd("slam", 70, 0.9) end)
		local name = string.upper(T(MODE.BD_TEAMS[mine].name))
		draw.SimpleText(K.Say("od_you", T("You are"), 0, 0.35), "BD_Mid", w * 0.06, h * 0.15, ink, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		local bw = K.TextW(name, "BD_Title")
		S.Slam(name, "BD_Title", w * 0.06 + bw / 2, h * 0.29, s, BONE, { deep = U(12), shake = 16, tilt = -4 })
	end
	local lines = { "You do not choose your weapon. It changes with every gear and every kill.", "Five lives each. The last team standing wins.", "Every kill buys a power. Hold the middle mouse button to pick one.", "Past the fifth gear is the Overdrive: everything gets faster.", "Crates have the best weapons, and sometimes something alive.", "Hold E on your own to bring them round." }
	for i, l in ipairs(lines) do
		local k = clamp((s - 0.6 - i * 0.26) / 0.25, 0, 1)
		if k > 0 then
			local ly, lw = h * (0.386 + i * 0.056), K.TextW(T(l), "BD_Small")
			K.Stroke(w * 0.05, ly - U(24), lw + w * 0.065, U(50), k, 14, 12, 11, 225)
			S.Fist(w * 0.072, ly, U(36), c.r, c.g, c.b, 255 * k, 0)
			draw.SimpleText(T(l), "BD_Small", w * 0.092 + (1 - k) * U(30), ly - U(1), Color(248, 243, 230, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end
	-- somebody puts a foot down
	local g = K.Back(clamp((s - 1.2) / 0.4, 0, 1))
	if g > 0 then
		local blip = max(0, sin(s * 3.1)) ^ 6 * 0.24
		Dial(w * 0.915, h * 0.15, U(112) * g, clamp(0.06 + blip + rev ^ 1.6 * 0.92, 0, 1), rev > 0.86 and (OD.MAX or 6) or 1)
	end
	K.Grain(0, 0, w, h, 14)
end

---------------------------------------------------------------------------
-- on top: two bars that run dry towards the middle, and the rev counter between them
---------------------------------------------------------------------------
local shown = {}
local function DrawTeams(w, h)
	local now, mine = RealTime(), hg.BeatdownTeam(LocalPlayer())
	local cx, y, bh, long = w / 2, U(34), U(52), U(440)
	local r = U(70)
	local lead
	local info = {}
	for _, n in ipairs({ BLUE, RED }) do
		local people, lives, full = P.Mates(n), 0, 0
		for _, p in ipairs(people) do lives, full = lives + max(p:GetNWInt("bd_lives", 0), 0), full + MODE.BD_LIVES end
		info[n] = { people, lives, max(full, 1) }
	end
	if info[BLUE][2] ~= info[RED][2] then lead = info[BLUE][2] > info[RED][2] and BLUE or RED end
	for _, n in ipairs({ BLUE, RED }) do
		local s = n == BLUE and -1 or 1
		local people, lives, full = info[n][1], info[n][2], info[n][3]
		local o = shown[n]
		if not o or S.intro then o = { v = lives, k = 1, lag = 1, at = -9 } shown[n] = o end
		if o.v ~= lives then o.v, o.at = lives, now end
		local want = clamp(lives / full, 0, 1)
		o.k, o.lag = K.To(o.k, want, 16), now - o.at > 0.4 and K.To(o.lag, want, 6) or o.lag
		local hit = max(0, 1 - (now - o.at) / 0.4)
		local c, ink = S.Paint(n), S.InkOn(n, 255)
		local x0 = cx + s * r * 0.7
		local jx, jy = rand(-1, 1) * U(6) * hit, rand(-1, 1) * U(5) * hit
		local function Bar(k, cr, cg, cb, a, dy, tall, seed)
			local l = (long + r * 0.3) * k
			if l < 2 then return end
			K.Sheet((s < 0 and x0 - l or x0) + jx, y + dy + jy, l, tall, cr, cg, cb, a, seed, s < 0, U(8))
		end
		K.Tilt(nil, x0 + s * long / 2, y + bh / 2, s * 0.9, 1)
		Bar(1.02, 6, 5, 5, 170, U(7), bh, n * 7)
		Bar(1, 34, 31, 29, 245, 0, bh, n * 7)
		if o.lag > o.k + 0.004 then Bar(o.lag, 250, 245, 232, 235, 0, bh, n * 7) end
		Bar(o.k, c.r, c.g, c.b, 255, 0, bh, n * 7)
		Bar(o.k, c.r * 0.72, c.g * 0.72, c.b * 0.72, 255, bh * 0.66, bh * 0.34, n * 7 + 2)
		if hit > 0 then Bar(o.k, 255, 250, 240, 200 * hit, 0, bh, n * 7) end
		draw.SimpleText(T(MODE.BD_TEAMS[n].name), "BD_Sub", cx + s * (long + r * 0.86) + jx, y + bh * 0.42 + jy, BONE, s < 0 and TEXT_ALIGN_LEFT or TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		draw.SimpleText(lives, "BD_Mid", cx + s * (r + U(24)) + jx, y + bh * 0.44 + jy, ink, s < 0 and TEXT_ALIGN_RIGHT or TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		K.TiltEnd()
		if lead == n then
			local px, py = cx + s * (long + r * 0.62), y - U(5)
			K.Tilt(nil, px, py, s * 10, 1)
			P.Crown(px + U(1), py + U(3), U(13), 10, 9, 8, 220)
			P.Crown(px, py, U(13), 250, 232, 150, 255)
			K.TiltEnd()
		end
		-- everybody, from the outside in, and what they have left
		local fs = U(#people > 8 and 24 or 31)
		for j, p in ipairs(people) do
			if j > 14 then break end
			local fx, fy = cx + s * (long + r * 0.6 - (j - 0.5) * fs * 1.12), y + bh + U(23)
			local up, left = p:Alive(), p:GetNWInt("bd_lives", 0)
			local out = p:GetNWFloat("bd_outat", 0) > 0
			S.Fist(fx + U(1), fy + U(2), fs, 0, 0, 0, 190, 0)
			if up then
				local v = out and (sin(now * 14) > 0 and 0.35 or 1) or 1
				if OD.Iced(p) then S.Fist(fx, fy, fs, 190, 232, 255, 255, 0)
				else S.Fist(fx, fy, fs, Lerp(0.3, c.r, 255) * v, Lerp(0.3, c.g, 255) * v, Lerp(0.3, c.b, 255) * v, 255, 0) end
			elseif left > 0 then S.Fist(fx, fy, fs, 128, 124, 118, 150, 0)
			else
				S.Fist(fx, fy, fs, 60, 56, 54, 170, 0)
				K.Line(fx - fs * 0.45, fy + fs * 0.4, fx + fs * 0.45, fy - fs * 0.4, U(3), 190, 34, 26, 230)
			end
			for q = 1, left do
				local px = fx + (q - (left + 1) / 2) * U(6)
				surface.SetDrawColor(up and 250 or 150, up and 245 or 146, up and 232 or 138, 255)
				surface.DrawRect(px - U(2), fy + fs * 0.56, U(4), U(6))
			end
		end
		if n == mine then K.Stroke(s < 0 and cx - long - r * 0.6 or cx + r * 0.9, y - U(15), long * 0.96, U(9), 1, 250, 246, 234, 235) end
	end
	local gear, k = OD.Gear(), OD.Through()
	local hot = gear >= OD.MAX
	local at = (gear - 1 + (hot and 0.35 + 0.65 * k or k)) / OD.MAX
	S.revs = K.To(S.revs or at, at, 9)
	local kick = max(0, 1 - (now - (OD.shiftAt or -9)) / 0.4)
	K.Tilt(nil, cx, y + r * 0.82, 0, 1 + 0.22 * kick)
	Dial(cx, y + r * 0.82, r, S.revs, gear, hot and "BD_Mid" or "BD_Big")
	K.TiltEnd()
	local left = max((zb.ROUND_START or CurTime()) + (MODE.ROUND_TIME or 480) - CurTime(), 0)
	local late = left < (hg.BeatdownMode.BD_LATE or 60)
	local text = string.format("%d:%02d", floor(left / 60), floor(left % 60))
	local ty = y + r * 1.98
	K.Stroke(cx - U(62), ty - U(23), U(130), U(47), 1, late and 176 or 14, late and 20 or 12, late and 14 or 11, 245)
	draw.SimpleText(text, "BD_Sub", cx, ty, BONE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

---------------------------------------------------------------------------
-- what you have in your hands. 1 you come in  2 a shift  3 a kill  4 you had none  5 out of a crate
---------------------------------------------------------------------------
local WHY = { "You start with", "New gear", "One for the kill", "Lost and found", "Yours until you die" }
net.Receive("od_weapon", function()
	OD.card = { class = net.ReadString(), why = net.ReadUInt(3), at = RealTime(), seed = math.random(99) }
end)
local ROLL = 0.6
local function DrawCard(w, h)
	local o = OD.card
	if not o then return end
	-- (handed out behind the intro: it is dealt once you can see it)
	if not o.seen then o.seen, o.at = true, RealTime() end
	local t = RealTime() - o.at
	local all = Reel()
	local cw, ch = U(400), U(168)
	local x, y = w - cw - U(34), h - ch - U(30)
	local come = K.Out(t / 0.18)
	x = x + (1 - come) * U(460)
	local rolling = t < ROLL
	local n = hg.BeatdownTeam(LocalPlayer())
	local c = S.Paint(n)
	local pop = rolling and 0 or max(0, 1 - (t - ROLL) / 0.3)
	K.Tilt(nil, x + cw / 2, y + ch / 2, -1.6, 1 + 0.09 * pop)
	K.Paper(x, y, cw, ch, 226, 218, 200, 250, 12, 1.5) -- (light: most of them are dark steel)
	K.Stroke(x + U(6), y + ch - U(60), cw * 1.02, U(58), 1, c.r, c.g, c.b, 255)
	K.TiltEnd()
	local mx, my, mw, mh = x + U(14), y + U(10), cw - U(28), ch - U(66)
	if rolling then
		-- it goes past, slower and slower, and stops on yours
		local k = t / ROLL
		local pos = 9 * (1 - (1 - k) ^ 2.6)
		local i = floor(pos)
		local f = pos - i
		if o.tick ~= i then o.tick = i Own("physics/metal/weapon_impact_soft" .. math.random(1, 3) .. ".wav", 120 + i * 5, 0.3) end
		for q = 0, 1 do
			local d = i + q >= 9 and { o.class, K.WeaponModel(o.class) } or all[(o.seed + (i + q) * 11) % max(#all, 1) + 1]
			local dx = (q - f) * mw
			-- (what is drawn in 3D stays inside the card)
			local x0, x1 = max(mx + dx, mx), min(mx + dx + mw, mx + mw)
			if d and d[2] and x1 - x0 > mw * 0.35 then K.Model(d[2], x0, my, x1 - x0, mh, { yaw = 0, light = 2 }) end
		end
		return
	end
	if not o.landed then
		o.landed = true
		Own("physics/metal/metal_solid_impact_hard" .. math.random(4, 5) .. ".wav", 116, 0.55)
	end
	local m = K.WeaponModel(o.class)
	if m then K.Model(m, mx, my, mw, mh, { yaw = 8 * sin(RealTime() * 0.8), light = 2.2 }) end
	if pop > 0 then S.Rays(mx + mw / 2, my + mh / 2, mh * 0.6, mw * 0.8, 24, floor(t * 14), 0.05, 250, 244, 232, 200 * pop) end
	local ink = S.InkOn(n, 255)
	K.Tilt(nil, x + cw / 2, y + ch / 2, -1.6, 1)
	draw.SimpleText(K.Fit(K.Say("od_wep" .. o.seed, Name(o.class), 0, 0.3), "BD_Sub", cw - U(40)), "BD_Sub", x + U(24), y + ch - U(32), ink, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	K.TiltEnd()
	local keep = LocalPlayer():GetNWBool("od_keep")
	local a = keep and 1 or 1 - clamp((t - 3) / 0.4, 0, 1)
	if a > 0 and WHY[o.why] then
		local say = T(keep and WHY[5] or WHY[o.why])
		K.Stroke(x + U(10), y - U(24), K.TextW(say, "BD_Tiny") + U(44), U(34), 1, 238, 230, 212, 245 * a)
		draw.SimpleText(say, "BD_Tiny", x + U(28), y - U(8), Color(150, 22, 16, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
end

---------------------------------------------------------------------------
-- a shift
---------------------------------------------------------------------------
net.Receive("od_gear", function()
	local n = net.ReadUInt(3)
	OD.shiftAt = RealTime()
	-- (the first one is the start itself)
	if S.intro or zb.ROUND_STATE ~= 1 then return end
	if n >= OD.MAX then
		OD.boom = { at = RealTime() }
		return
	end
	S.said = S.said or {}
	table.insert(S.said, { text = T("GEAR") .. " " .. n, sub = n == 1 and T("Back to the start. New weapons for everybody") or T("New weapons for everybody"), c = Color(26, 23, 21) })
end)

local function DrawBoom(w, h)
	local o = OD.boom
	if not o then return end
	local t = RealTime() - o.at
	if t > 2.3 then OD.boom = nil return end
	if not o.heard then
		o.heard = true
		Snd("title", 84, 1)
		Own("physics/concrete/boulder_impact_hard3.wav", 76, 0.7)
		util.ScreenShake(EyePos(), 9, 30, 0.8, 500)
		S.Tint(Color(255, 90, 20), 0.5, 1.6)
	end
	local k, away = K.Out(t / 0.18), K.InOut((t - 1.75) / 0.5)
	local a = 255 * (1 - away)
	local cy = h * 0.4
	if t < 0.5 then S.Rays(w / 2, cy, h * 0.16, w, 60, floor(t * 14), 0.032, 255, 226, 190, 220 * (1 - t / 0.5)) end
	K.Tilt(nil, w / 2, cy, -5, 1)
	local tall = U(250) * (1 - away)
	-- (blue pulls one way, red the other, black where it is written)
	local b, r = S.Paint(BLUE), S.Paint(RED)
	K.Sheet(-w * 0.1 - (1 - k) * w * 1.2, cy - tall * 0.72, w * 1.2, tall * 0.6, b.r, b.g, b.b, 255, 51, false, U(26))
	K.Sheet(-w * 0.1 + (1 - k) * w * 1.2, cy + tall * 0.12, w * 1.2, tall * 0.6, r.r, r.g, r.b, 255, 53, true, U(26))
	K.Sheet(-w * 0.1, cy - tall * 0.46, w * 1.2, tall * 0.47, 13, 11, 10, 255, 55, false, U(20))
	K.Sheet(-w * 0.1, cy, w * 1.2, tall * 0.46, 13, 11, 10, 255, 57, true, U(20))
	K.TiltEnd()
	local word = "OVERDRIVE"
	local font = K.TextW(word, "BD_Title") < w * 0.9 and "BD_Title" or "BD_Huge"
	if away < 0.5 then S.Slam(word, font, w / 2, cy, t - 0.1, Color(255, 112, 40, 255 * (1 - away * 2)), { deep = U(10), tilt = -5, shake = 30 }) end
	K.Text(T("The best weapons, twice the pace, powers for one kill less"), "BD_Sub", w / 2, cy + U(212), Color(250, 245, 232, a * clamp((t - 0.4) / 0.2, 0, 1)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

---------------------------------------------------------------------------
-- caught by Freeze frame: a photograph of the moment, and frost once it falls off
---------------------------------------------------------------------------
local RT, RTM
local function DrawIce(w, h)
	local lp = LocalPlayer()
	local left = lp:GetNWFloat("od_ice", 0) - CurTime()
	if left <= 0 or not lp:Alive() then OD.photo = nil return end
	local o = OD.photo
	if not o then
		o = { at = RealTime(), deg = rand(-5, 5) }
		OD.photo = o
		RT = GetRenderTarget("od_photo_" .. w .. "x" .. h, w, h)
		RTM = RTM or CreateMaterial("od_photo1", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = "1", ["$vertexalpha"] = "1" })
		render.CopyRenderTargetToTexture(RT)
		RTM:SetTexture("$basetexture", RT)
		Own("npc/scanner/scanner_photo1.wav", 92, 1)
	end
	local t = RealTime() - o.at
	hg.PainVignette(170 * min(left / 0.4, 1), 170, 215, 245, 0.3)
	local fall = K.InOut((t - 0.95) / 0.45)
	if fall < 1 then
		local sc = Lerp(K.Out(t / 0.25), 1.08, 0.8)
		local pw, ph = w * sc, h * sc
		local cx, cy = w / 2, h / 2 + fall * h * 1.1
		if fall <= 0 then surface.SetDrawColor(8, 10, 14, 150 * min(t / 0.2, 1)) surface.DrawRect(0, 0, w, h) end
		K.Tilt(nil, cx, cy, o.deg * K.Out(t / 0.25) + fall * o.deg * 5, 1)
		K.Paper(cx - pw / 2 - U(26), cy - ph / 2 - U(26), pw + U(52), ph + U(108), 236, 230, 216, 255, 7, 1.5)
		surface.SetMaterial(RTM)
		surface.SetDrawColor(206, 224, 240, 255)
		surface.DrawTexturedRect(cx - pw / 2, cy - ph / 2, pw, ph)
		draw.SimpleText(T("Hold it right there"), "BD_Mid", cx, cy + ph / 2 + U(40), Color(30, 26, 24), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		K.TiltEnd()
		if t < 0.22 then surface.SetDrawColor(255, 255, 255, 255 * (1 - t / 0.22)) surface.DrawRect(0, 0, w, h) end
	end
	local say = T("Frozen") .. "  " .. string.format("%.1f", max(left, 0))
	K.Stroke(w / 2 - K.TextW(say, "BD_Sub") / 2 - U(30), h * 0.74 - U(28), K.TextW(say, "BD_Sub") + U(76), U(58), 1, 196, 230, 250, 240)
	draw.SimpleText(say, "BD_Sub", w / 2, h * 0.74, Color(16, 34, 48), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

-- it does not only take, it gives
local function DrawSpat(w, h)
	if not S.spat then return end
	local t = RealTime() - S.spat
	if t > 2.4 then S.spat = nil return end
	local a = 255 * (1 - clamp((t - 1.9) / 0.4, 0, 1))
	S.Slam(T("SPAT OUT"), "BD_Huge", w / 2, h * 0.36, t, Color(196, 236, 96, a), { deep = U(10), tilt = -4, shake = 22 })
	K.Text(T("Bladestorm, Slipstream and three kills to spend"), "BD_Sub", w / 2, h * 0.36 + U(108), Color(250, 245, 232, a * clamp((t - 0.25) / 0.2, 0, 1)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

-- speed at the edges of the picture
local function DrawSpeed(w, h)
	local lp = LocalPlayer()
	local slip = hg.BeatdownHas(lp, "slip") > 0
	local _, t, W = hg.BeatdownPower(lp)
	local dash = W and W.id == "slip" and t < OD.DASH1 + 0.1
	if not slip and not dash and not OD.Hot() then return end
	local v = clamp((lp:GetVelocity():Length2D() - 190) / 200, 0, 1) * (slip and 1 or 0.5)
	if dash then v = 1.8 end
	if v > 0.05 then S.Rays(w / 2, h / 2, h * (dash and 0.5 or 0.72), w, dash and 44 or 26, floor(RealTime() * 14), 0.013, 250, 244, 232, 74 * v) end
end

---------------------------------------------------------------------------
-- the end: the winners walk over the losers, and the whole screen goes with them
---------------------------------------------------------------------------
local function DrawEnd(f, w, h)
	local t = RealTime() - f.at
	local win, lost = f.order[1], f.order[2]
	if not win then return end
	local over = t - S.END
	if over > 0.32 and S.DrawStats then S.DrawStats(f, over - 0.32, w, h) return end
	local n = win.team
	local way = n == BLUE and 1 or -1
	local c = S.Paint(n)
	local frame = floor(t * 8)
	local SHOVE = 1.35
	local shove = K.InOut((t - SHOVE) / 0.42)
	local function People(d) local l = {} for _, p in ipairs(d and d.people or {}) do if IsValid(p.ent) then l[#l + 1] = p.ent end end return l end
	if shove < 1 then
		-- both once more, shoulder against shoulder. One of them gives
		local come = K.Out((t - 0.12) / 0.24)
		if come <= 0 then return end
		local tremble = t < SHOVE and sin(t * 38) * U(5) * clamp((t - 0.5) / 0.8, 0, 1) or 0
		local lean = -way * U(80) * K.InOut((t - 0.5) / 0.75) * (1 - shove)
		local seam = lean + tremble + way * shove * w * 1.02
		if come >= 1 then surface.SetDrawColor(9, 8, 8, 255) surface.DrawRect(0, 0, w, h) end
		Halves(w, h, seam, (1 - come) * w * 0.8, (1 - come) * w * 0.8)
		if come >= 1 then
			if not f.hits.crash then f.hits.crash = true Snd("title", 80, 1) util.ScreenShake(EyePos(), 8, 30, 0.6, 500) end
			local vw = w * 0.52
			local up = K.Out((t - 0.36) / 0.25)
			if lost and lost.team ~= n then
				S.Lineup(People(lost), w * (way > 0 and 0.75 or 0.25) - vw / 2 + seam * 0.9 * (shove > 0 and 1 or 0.4), h * 0.18, vw, h * 0.82, { tint = S.Paint(lost.team), span = 84, z = 38, spread = 23, light = 1.2, beaten = true, rise = function() return up end })
			end
			if shove < 0.55 then S.Lineup(People(win), w * (way > 0 and 0.25 or 0.75) - vw / 2 + seam * 0.5, h * 0.18, vw, h * 0.82, { tint = c, span = 84, z = 38, spread = 23, light = 1.5, rise = function() return up end }) end
		end
		if t > SHOVE and not f.hits.shove then f.hits.shove = true Snd("fight", 84, 0.9) end
		K.Grain(0, 0, w, h, 14)
		return
	end
	local s = t - SHOVE - 0.42
	surface.SetDrawColor(c.r, c.g, c.b, 255)
	surface.DrawRect(0, 0, w, h)
	local cx, cy = w * 0.31, h * 0.5
	S.Rays(cx, cy, h * 0.3, w, 54, frame, 0.034, c.r * 0.6, c.g * 0.6, c.b * 0.6, 255)
	S.Rays(cx, cy, h * 0.46, w, 26, frame + 400, 0.02, 12, 10, 9, 255)
	local name = string.upper(T(MODE.BD_TEAMS[n].name))
	S.Slam(name, "BD_Title", cx, h * 0.19, s - 0.1, BONE, { deep = U(16), shake = 26, tilt = -5 })
	if s > 0.1 and not f.hits.name then f.hits.name = true Snd("title", 80, 1) end
	K.Grad("d", 0, h * 0.6, w, h * 0.4, 0, 0, 0, 170)
	local list2 = People(win)
	S.Lineup(list2, 0, h * 0.1, w * 0.62, h * 0.9, { tint = c, span = 74, z = 40, light = 1.45, rise = function(i)
		local at = i == 1 and 0.35 + min(#list2, 6) * 0.1 or 0.2 + i * 0.1
		return K.Back(clamp((s - at) / 0.34, 0, 1))
	end })
	local top = win.people[1]
	local at = 0.75 + min(#list2, 6) * 0.1
	if top and s > at then
		local q = s - at
		local tw = max(K.TextW(top.name, "BD_Big"), U(200))
		K.Stroke(cx - tw / 2 - U(80), h * 0.85 - U(58), tw + U(210), U(124), K.Out(q / 0.2), 12, 11, 10, 240)
		S.Slam(top.name, "BD_Big", cx, h * 0.85, q - 0.05, BONE, { deep = U(5), tilt = -2 })
		K.Text(top.kills .. " " .. T(top.kills == 1 and "knockout" or "knockouts"), "BD_Sub", cx, h * 0.93, Color(250, 245, 232, 255 * clamp((q - 0.3) / 0.2, 0, 1)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	S.Board(f, s + 0.7, w * 0.655, h * 0.075, w * 0.315, h * 0.84)
	local mine = hg.BeatdownTeam(LocalPlayer())
	if mine > 0 and s > 2.6 then
		K.Text(T(mine == n and "Your team wins the Overdrive" or "Your team ran out of road"), "BD_Small", w * 0.655 + w * 0.315 / 2, h * 0.955, Color(250, 245, 232, 255 * clamp((s - 2.6) / 0.4, 0, 1)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	K.Grain(0, 0, w, h, 14)
	if over > 0 and S.StatsWipe then S.StatsWipe(over / 0.32, w, h, true) end
end

---------------------------------------------------------------------------
function MODE:HUDPaint()
	local w, h = ScrW(), ScrH()
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	if zb.ROUND_STATE == 3 then
		-- (the song at the end plays as it was recorded)
		if fast and fast ~= 1 then fast = nil hg.RoundMusic.Speed(1) end
		P.Tint()
		if S.fin then DrawEnd(S.fin, w, h) end
		return
	end
	Music()
	P.Tint()
	-- (counted by hand: the map being cleaned up stops the game for seconds)
	if S.intro then S.intro = S.intro + min(RealFrameTime(), 0.06) end
	local t = S.intro
	if zb.ROUND_STATE == 1 and not (t and t < OPEN) and hg.BeatdownTeam(lp) > 0 then
		if S.CutPaint then S.CutPaint(w, h) end
		if lp:Alive() then
			DrawSpeed(w, h)
			DrawIce(w, h)
			P.Drops(w, h)
			P.Fallen(w, h)
			P.Combo(w, h)
			P.Mine(w, h)
			DrawCard(w, h)
			P.Count(w, h)
		else P.Dead(w, h) end
		DrawTeams(w, h)
		P.Feed(w, h)
		P.Note(w, h)
		if lp:Alive() then
			P.Back(w, h)
			DrawSpat(w, h)
			S.DrawGain(w, h)
		end
		DrawBoom(w, h)
		S.DrawWheel(w, h)
	end
	if t then if t < INTRO then DrawIntro(t, w, h) else S.intro = nil end end
end

-- hotter, while it lasts
local warm = 0
local LOOK = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_brightness"] = 0, ["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1, ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }
function MODE:RenderScreenspaceEffects()
	warm = K.To(warm, OD.Hot() and not S.intro and 1 or 0, 3)
	if warm < 0.02 then return end
	local beat = max(0, sin(RealTime() * pi * 2 * 151 / 60 * 0.53)) ^ 4
	LOOK["$pp_colour_addr"] = 0.028 * warm + 0.014 * beat * warm
	LOOK["$pp_colour_addg"] = 0.008 * warm
	LOOK["$pp_colour_contrast"] = 1 + 0.07 * warm
	LOOK["$pp_colour_colour"] = 1 + 0.24 * warm
	DrawColorModify(LOOK)
end