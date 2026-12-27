local MODE = MODE

-- The VIP mode, what you see: a file on the table at the start, chalk circles on the
-- floor, what goes on with the VIP, calls to your own side.
-- (this file is read before sh_vip.lua: what is in there is looked up when it is needed)

local K = hg and hg.Kit
if not K then return end
local U = K.U
local VIP, GUARD, KILLER = 1, 2, 3
local S = MODE.VipUI or { feed = {}, calls = {}, eyes = {} }
MODE.VipUI = S
local clamp, floor, max, min, sin, cos, exp = math.Clamp, math.floor, math.max, math.min, math.sin, math.cos, math.exp
local MID, LEFT, RIGHT = TEXT_ALIGN_CENTER, TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT
local UP = Vector(0, 0, 1)
S.BLUE, S.RED, S.CHALK, S.INK = Color(46, 128, 232), Color(188, 38, 30), Color(232, 228, 216), Color(26, 24, 22)

K.Fonts("vip", function(mk)
	mk("VIP_Title", 170, 400, K.HEAD)
	mk("VIP_Big", 86, 400, K.HEAD)
	mk("VIP_Mid", 46, 400, K.HEAD)
	mk("VIP_Sub", 32, 400)
	mk("VIP_Small", 25, 400)
	mk("VIP_Tiny", 20, 500)
	mk("VIP_Type", 25, 600, "Courier New")
	mk("VIP_TypeB", 40, 700, "Courier New")
	mk("VIP_Floor", 260, 400, K.HEAD)
end)

local function Snd(path, pitch, vol) LocalPlayer():EmitSound(path, 75, pitch or 100, vol or 0.6, CHAN_STATIC) end
S.Snd = Snd
local function Col(c, a) return Color(c.r, c.g, c.b, a or 255) end
S.Col = Col

-- a piece of a ring, from and to in degrees, 0 is up, clockwise
local function Arc(x, y, r, thick, from, to, cr, cg, cb, a)
	if to <= from then return end
	draw.NoTexture()
	surface.SetDrawColor(cr, cg, cb, a)
	local n = max(math.ceil((to - from) / 7), 1)
	local r0 = r - thick
	for i = 0, n - 1 do
		local a0, a1 = math.rad(from + (to - from) * i / n - 90), math.rad(from + (to - from) * (i + 1) / n - 90)
		local c0, s0, c1, s1 = cos(a0), sin(a0), cos(a1), sin(a1)
		surface.DrawPoly({ { x = x + c0 * r, y = y + s0 * r }, { x = x + c1 * r, y = y + s1 * r }, { x = x + c1 * r0, y = y + s1 * r0 }, { x = x + c0 * r0, y = y + s0 * r0 } })
	end
end
S.Arc = Arc

local function Clock(s) s = max(math.ceil(s), 0) return string.format("%d:%02d", floor(s / 60), s % 60) end
S.Clock = Clock
local function NameOf(class)
	local w = weapons.GetStored(class or "")
	return w and language.GetPhrase(w.PrintName or class) or class or ""
end

---------------------------------------------------------------------------
-- the start: the file
---------------------------------------------------------------------------
local ITEMS = {
	[VIP] = { { "weapon_medkit_sh", "Bandages, a tourniquet, something for the inside" }, { "weapon_bigbandage_sh", "Closes more than a small one" }, { "weapon_fentanyl", "Takes all pain. Too much takes the rest" } },
	[GUARD] = { { "weapon_medkit_sh", "Bandages, a tourniquet, something for the inside" }, { "weapon_bigbandage_sh", "Closes more than a small one" }, { "weapon_painkillers", "So that you can keep going" }, { "weapon_bloodbag", "For somebody who has lost too much" } },
	[KILLER] = { { "weapon_bandage_sh", "One. Better not get hit" }, { "weapon_painkillers", "So that you can keep going" } },
}
local GUNSAY = { "Silenced. Close is where it works", "One shot for every pull", "Silenced, and out in half the time" }
local ORDERS = {
	[VIP] = { "Somebody has paid for you to die.", "Stand in three circles, one by one,", "until each is full. Then you are out.", "You wear nothing that stops a bullet." },
	[GUARD] = { "Nobody gets to {name}.", "They have to stand in three circles.", "With you beside them it goes faster.", "If they die, you have failed." },
	[KILLER] = { "Make sure {name} does not leave.", "They will come to three circles. So will you.", "In a circle you stop it from filling.", "The rest are only in the way." },
}
local STAMP = { "PROTECTED", "ON DUTY", "TO BE KILLED" }
local INTRO = 12

net.Receive("vip_start", function()
	S.side = net.ReadUInt(2)
	S.vip, S.vipName, S.gun = net.ReadEntity(), net.ReadString(), net.ReadString()
	S.guards, S.killers = net.ReadUInt(6), net.ReadUInt(6)
	S.intro, S.fin, S.offer, S.seen, S.big = 0, nil, nil, nil, nil
	S.feed, S.calls, S.eyes, S.hot, S.shut = {}, {}, {}, {}, nil
	S.turn, S.spin = 24, 0
	if hg.KillCam then hg.KillCam.Clear() end
	if zb then zb.fade = 0 end
	S.mouse = true
	gui.EnableScreenClicker(true)
end)
local function MouseOff()
	if not S.mouse then return end
	S.mouse = nil
	gui.EnableScreenClicker(false)
end
S.MouseOff = MouseOff

-- a corner of paper with a shadow under it, turned by hand
local function Tape(x, y, w, h, deg, a)
	K.Tilt(nil, x, y, deg, 1)
	surface.SetDrawColor(206, 196, 160, 120 * a)
	surface.DrawRect(x - w / 2, y - h / 2, w, h)
	surface.SetDrawColor(255, 250, 226, 46 * a)
	surface.DrawRect(x - w / 2, y - h / 2, w, h * 0.3)
	K.TiltEnd()
end

local function Card(i, n, class, say, w, h, t, a)
	local at = t - 2.6 - i * 0.14
	if at <= 0 then return end
	local k = K.Back(clamp(at / 0.34, 0, 1))
	if not S.shut and not S.hot["c" .. i] then S.hot["c" .. i] = 0 Snd("physics/cardboard/cardboard_box_impact_soft" .. math.random(7) .. ".wav", 120, 0.35) end
	local cw, ch, gap = U(196), U(168), U(22)
	local all = n * cw + (n - 1) * gap
	local x = w / 2 - all / 2 + (i - 1) * (cw + gap)
	local y = h * 0.865 - ch / 2
	local mx, my = gui.MousePos()
	local on = S.mouse and mx > x and mx < x + cw and my > y - U(10) and my < y + ch
	S.hot["h" .. i] = K.To(S.hot["h" .. i] or 0, on and 1 or 0, 12)
	local hk = S.hot["h" .. i]
	if on and S.hotCard ~= i then S.hotCard = i Snd("physics/cardboard/cardboard_box_impact_soft3.wav", 150, 0.18) elseif not on and S.hotCard == i then S.hotCard = nil end
	y = y + (1 - k) * U(260) - hk * U(22)
	local cx, cy = x + cw / 2, y + ch / 2
	K.Tilt(nil, cx, cy, (K.Hash(i, 7) - 0.5) * 5 * (1 - hk) + (1 - k) * 14, 1 + hk * 0.06)
	K.Paper(x, y, cw, ch, 214, 206, 186, 255 * a, i * 3, 1 + hk * 1.6)
	local mdl = K.WeaponModel(class)
	if mdl then K.Model(mdl, x + U(12), y + U(16), cw - U(24), ch - U(64), { alpha = a, light = 1.5, yaw = hk * sin(RealTime() * 1.6) * 34, tilt = (1 - hk) * 3 }) end
	draw.SimpleText(K.Fit(NameOf(class), "VIP_Tiny", cw - U(16)), "VIP_Tiny", cx, y + ch - U(26), Col(S.INK, 255 * a), MID, MID)
	K.TiltEnd()
	if hk > 0.02 then
		local tw = K.TextW(say, "VIP_Small")
		local lx = clamp(cx, tw / 2 + U(40), w - tw / 2 - U(40))
		K.Stroke(lx - tw / 2 - U(26), y - U(54), tw + U(62), U(42), hk, 12, 11, 10, 235 * a)
		draw.SimpleText(K.Say("vip_card" .. i .. (on and "a" or "b"), say, 0, 0.3), "VIP_Small", lx, y - U(33), Col(S.CHALK, 255 * a * hk), MID, MID)
	end
end

local function DrawIntro(t, w, h)
	local open = K.IntroOpen(t, INTRO)
	local a = 1 - clamp((t - (INTRO - K.INTRO_OPEN - 0.4)) / 0.4, 0, 1)
	if open > 0 then
		MouseOff()
		if hg.IntroCamera then hg.IntroCamera(INTRO - t) end
		K.Reveal(open)
		return
	end
	surface.SetDrawColor(9, 9, 10, 255)
	surface.DrawRect(0, 0, w, h)
	-- a lamp over the table, and it swings a little
	local lx = w * 0.5 + sin(t * 1.1) * U(26) * exp(-t * 0.16)
	K.Glow(lx, h * 0.42, w * 0.56, h * 0.7, 92, 78, 56, 120)
	K.Glow(lx, h * 0.36, w * 0.3, h * 0.42, 128, 108, 78, 90)
	local side = S.side or 0
	if side == 0 then return end
	local mx, my = gui.MousePos()
	local px, py = S.mouse and (mx / w - 0.5) or 0, S.mouse and (my / h - 0.5) or 0
	S.px, S.py = K.To(S.px or 0, px, 5), K.To(S.py or 0, py, 5)

	-- thrown onto the table
	local k = K.Out(clamp((t - 0.25) / 0.5, 0, 1))
	if t > 0.3 and not S.hot.slap then S.hot.slap = 0 Snd("physics/cardboard/cardboard_box_impact_hard3.wav", 78, 0.8) end
	local fw, fh = U(1180), U(590)
	local fx, fy = w / 2 - fw / 2 - S.px * U(26), h * 0.385 - fh / 2 - S.py * U(18) + (1 - k) * h * 0.9
	K.Tilt(nil, w / 2, h * 0.4, -1.3 + (1 - k) * 9 + S.px * 1.2, 1)
	-- the folder, and the sheet in it
	K.Shadow(fx, fy, fw, fh, U(46), 210 * a)
	surface.SetDrawColor(150, 118, 74, 255 * a)
	surface.DrawRect(fx - U(16), fy - U(12), fw + U(32), fh + U(24))
	surface.DrawRect(fx + U(60), fy - U(46), U(250), U(44))
	K.Grad("d", fx - U(16), fy + fh * 0.4, fw + U(32), fh * 0.6 + U(12), 50, 32, 14, 120 * a)
	draw.SimpleText("VIP", "VIP_Mid", fx + U(184), fy - U(27), Color(64, 42, 22, 255 * a), MID, MID)
	K.Paper(fx, fy, fw, fh, 224, 218, 202, 255 * a, 5, 0.6)
	surface.SetDrawColor(150, 60, 52, 90 * a)
	surface.DrawRect(fx + U(470), fy + U(26), U(2), fh - U(52))
	for i = 1, 11 do surface.SetDrawColor(110, 130, 160, 46 * a) surface.DrawRect(fx + U(490), fy + U(108) + i * U(38), fw - U(530), 1) end

	-- the photograph: turn it with the mouse
	local pw, ph = U(352), U(452)
	local x, y = fx + U(58), fy + U(62)
	K.Tilt(nil, x + pw / 2, y + ph / 2, 2.4 + S.px * 3, 1)
	K.Shadow(x, y, pw, ph, U(16), 120 * a)
	surface.SetDrawColor(236, 233, 226, 255 * a)
	surface.DrawRect(x, y, pw, ph)
	local bx, by, bw, bh = x + U(16), y + U(16), pw - U(32), ph - U(84)
	surface.SetDrawColor(58, 64, 70, 255 * a)
	surface.DrawRect(bx, by, bw, bh)
	K.Glow(bx + bw * 0.5, by + bh * 0.4, bw * 0.55, bh * 0.55, 132, 142, 150, 200 * a)
	local over = S.mouse and mx > x and mx < x + pw and my > y and my < y + ph
	if over and input.IsMouseDown(MOUSE_LEFT) then
		if S.grab then S.spin = (mx - S.grab) * 0.6 S.turn = S.turn + S.spin end
		S.grab = mx
	else
		S.grab = nil
		S.spin = S.spin * exp(-RealFrameTime() * 3)
		S.turn = S.turn + S.spin
		if math.abs(S.spin) < 0.05 then S.turn = K.To(S.turn, 24 + sin(t * 0.5) * 8 + math.Round((S.turn - 24) / 360) * 360, 1.2) end
	end
	local who = side == GUARD and S.vip or S.vip
	if IsValid(who) and a > 0.5 then
		K.Person(bx, by, bw, bh, { ply = who, yaw = S.turn, span = 34, z = 58, light = 1.35, tint = Color(210, 220, 235) })
	end
	K.Inset(bx, by, bw, bh, U(22), 150 * a)
	K.Grain(bx, by, bw, bh, 20)
	draw.SimpleText(K.Fit(S.vipName or "", "VIP_Type", pw - U(30)), "VIP_Type", x + pw / 2, y + ph - U(36), Col(S.INK, 235 * a), MID, MID)
	K.TiltEnd()
	Tape(x + pw * 0.5, y - U(2), U(120), U(34), -3, a)
	-- a pen goes round the face
	if side == KILLER then
		local c = clamp((t - 2.1) / 0.5, 0, 1)
		if c > 0 then
			if not S.hot.pen then S.hot.pen = 0 Snd("physics/cardboard/cardboard_box_scrape_smooth_loop1.wav", 190, 0) end
			local ccx, ccy = x + pw * 0.5, y + ph * 0.36
			local lastx, lasty
			for i = 0, floor(44 * c) do
				local an = i / 40 * math.pi * 2 - 1.9
				local rr = U(104) + sin(i * 0.7) * U(5) + i * U(0.4)
				local qx, qy = ccx + cos(an) * rr, ccy + sin(an) * rr * 1.16
				if lastx then K.Line(lastx, lasty, qx, qy, U(6), S.RED.r, S.RED.g, S.RED.b, 225 * a) end
				lastx, lasty = qx, qy
			end
		end
	end

	-- the writing
	local tx, ty = fx + U(508), fy + U(84)
	local role = MODE.VIP_ROLES[side]
	local rc = side == KILLER and S.RED or side == VIP and Color(22, 82, 176) or Color(38, 56, 92)
	if t > 0.9 then
		draw.SimpleText(side == VIP and "You are" or "You are", "VIP_Type", tx, ty - U(24), Col(S.INK, 210 * a), LEFT, MID)
		draw.SimpleText(K.Say("vip_role", side == GUARD and "a bodyguard" or side == KILLER and "an assassin" or "the VIP", 0.1, 0.7), "VIP_Big", tx - U(4), ty + U(34), Col(rc, 255 * a), LEFT, MID)
	end
	local lines = ORDERS[side]
	for i, l in ipairs(lines) do
		l = l:Replace("{name}", S.vipName ~= "" and S.vipName or "the VIP")
		-- typed out, letter by letter
		local n = floor((t - 1.5 - (i - 1) * 0.62) / 0.6 * #l)
		if n > 0 then
			draw.SimpleText(K.Fit(l:sub(1, n) .. (n < #l and "_" or ""), "VIP_Type", fw - U(540)), "VIP_Type", tx, ty + U(100) + i * U(38), Col(S.INK, 235 * a), LEFT, MID)
			if n < #l and t > (S.tick or 0) then S.tick = t + 0.05 Snd("buttons/lightswitch2.wav", math.random(190, 220), 0.07) end
			if n >= #l and not S.hot["l" .. i] then S.hot["l" .. i] = 0 S.tick = 0 end
		end
	end
	S.tick = (S.tick or 0) > t + 1 and 0 or S.tick
	if t > 4.2 then
		local ca = a * clamp((t - 4.2) / 0.4, 0, 1)
		local g, q = S.guards or 0, S.killers or 0
		local l1 = g == 0 and "No bodyguards" or g == 1 and "One bodyguard" or g .. " bodyguards"
		local l2 = q == 1 and "One assassin" or q .. " assassins"
		draw.SimpleText(l1, "VIP_TypeB", tx, ty + U(338), Color(38, 56, 92, 240 * ca), LEFT, MID)
		draw.SimpleText(l2, "VIP_TypeB", tx, ty + U(388), Col(S.RED, 240 * ca), LEFT, MID)
	end
	-- the stamp
	local st = t - 3.5
	if st > 0 then
		if not S.hot.stamp then S.hot.stamp = 0 Snd("physics/wood/wood_box_impact_hard3.wav", 82, 0.9) end
		local sk = 1 + (1 - clamp(st / 0.09, 0, 1)) * 1.1
		local sx, sy = fx + fw - U(190), fy + fh - U(92)
		K.Tilt(nil, sx, sy, -11, sk)
		local tw = K.TextW(STAMP[side], "VIP_Mid")
		surface.SetDrawColor(rc.r, rc.g, rc.b, 200 * a)
		for i = 0, U(5) do surface.DrawOutlinedRect(sx - tw / 2 - U(20) + i, sy - U(34) + i, tw + U(40) - i * 2, U(68) - i * 2, 1) end
		draw.SimpleText(STAMP[side], "VIP_Mid", sx, sy - U(2), Col(rc, 215 * a), MID, MID)
		K.TiltEnd()
	end
	K.TiltEnd()

	-- what you carry
	local cards = { { S.gun, GUNSAY[side] } }
	for _, c in ipairs(ITEMS[side]) do cards[#cards + 1] = c end
	for i, c in ipairs(cards) do Card(i, #cards, c[1], c[2], w, h, t, a) end
	if t > 4.4 and side == GUARD then
		K.Text("Riot vest and helmet are on you already", "VIP_Tiny", w / 2, h * 0.968, Color(176, 170, 158, 220 * a * clamp((t - 4.4) / 0.4, 0, 1)), MID, MID)
	elseif t > 4.4 then
		K.Text("Middle mouse button: call something out to your side. Hold it for more", "VIP_Tiny", w / 2, h * 0.968, Color(176, 170, 158, 220 * a * clamp((t - 4.4) / 0.4, 0, 1)), MID, MID)
	end
	K.Grain(0, 0, w, h, 12)
end

---------------------------------------------------------------------------
-- the circle on the floor
---------------------------------------------------------------------------
local paint = CreateMaterial("frac_vip_paint2", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$nocull"] = 1 })
local SEG = 96
local ring
local function Ring(spot)
	if ring and ring.at == spot then return ring end
	ring = { at = Vector(spot), z = {}, since = RealTime() }
	for i = 0, SEG do
		local an = i / SEG * math.pi * 2
		local d = Vector(sin(an), cos(an), 0)
		local z = {}
		for j, r in ipairs({ MODE.VIP_RADIUS, MODE.VIP_RADIUS - 24 }) do
			local p = spot + d * r
			local tr = util.TraceLine({ start = p + UP * 40, endpos = p - UP * 60, mask = MASK_SOLID_BRUSHONLY })
			z[j] = not tr.StartSolid and tr.Hit and tr.HitPos.z + 0.6 or spot.z + 0.6
		end
		ring.z[i] = { d, z[1], z[2] }
	end
	return ring
end

-- a band of paint between two radii, one step after the other. Chalk is never even
local function Band(rg, r1, r2, from, to, r, g, b, a, seed, rough)
	local n0, n1 = floor(from * SEG), math.ceil(to * SEG)
	if n1 <= n0 then return end
	mesh.Begin(MATERIAL_QUADS, n1 - n0)
	for i = n0, n1 - 1 do
		local p, q = rg.z[i % SEG], rg.z[(i + 1) % SEG]
		local w0, w1 = (K.Hash(i, seed) - 0.5) * rough, (K.Hash(i + 1, seed) - 0.5) * rough
		local al = a * (0.72 + 0.28 * K.Hash(i, seed + 5))
		local function V(e, rad, wob)
			local o = rg.at + e[1] * (rad + wob)
			mesh.Position(Vector(o.x, o.y, Lerp(clamp((MODE.VIP_RADIUS - rad) / 24, 0, 1), e[2], e[3])))
			mesh.Color(r, g, b, al)
			mesh.AdvanceVertex()
		end
		V(p, r1, w0) V(q, r1, w1) V(q, r2, w1) V(p, r2, w0)
	end
	mesh.End()
end

hook.Add("PostDrawTranslucentRenderables", "VIP_Circle", function(depth, sky)
	if depth or sky or not MODE.VipActive() or zb.ROUND_STATE ~= 1 or (S.intro and S.intro < INTRO - 1) then return end
	local state = GetGlobalInt("vip_state", 0)
	local fill = GetGlobalFloat("vip_fill", 0)
	S.fill = S.fill and math.Approach(S.fill, fill, RealFrameTime() * max(math.abs(S.fill - fill) * 5, 0.02)) or fill
	if state ~= 2 then return end
	local spot = GetGlobalVector("vip_spot")
	if EyePos():DistToSqr(spot) > 6000 * 6000 then return end
	local rg = Ring(spot)
	local age = RealTime() - rg.since
	local lit = render.GetLightColor(spot + UP * 20)
	local l = clamp((lit.x + lit.y + lit.z) / 3 * 1.6 + 0.3, 0.38, 1)
	local R = MODE.VIP_RADIUS
	local inn = GetGlobalInt("vip_in", 0)
	render.SetMaterial(paint)
	-- drawn on by somebody walking round it
	local on = K.InOut(clamp(age / 1.1, 0, 1))
	Band(rg, R, R - 3.4, 0, on, 226 * l, 222 * l, 210 * l, 215, 3, 1.1)
	Band(rg, R - 20.5, R - 22, 0, on, 226 * l, 222 * l, 210 * l, 150, 9, 0.8)
	if S.fill > 0.004 then
		local c = S.BLUE
		local r, g, b = c.r, c.g, c.b
		if inn == 2 then
			local p = 0.5 + 0.5 * sin(RealTime() * 9)
			r, g, b = Lerp(p, r, 200), Lerp(p, g, 44), Lerp(p, b, 34)
		end
		local ll = max(l, 0.6)
		Band(rg, R - 5.4, R - 18.5, 0, S.fill, r * ll, g * ll, b * ll, 235, 14, 1.6)
	end
	-- the number, and what is left, on the floor
	local done = GetGlobalInt("vip_done", 0)
	local ang = Angle(0, EyeAngles().y - 90, 0)
	local tr = rg.mid or util.TraceLine({ start = spot + UP * 30, endpos = spot - UP * 40, mask = MASK_SOLID_BRUSHONLY })
	rg.mid = tr
	cam.Start3D2D(tr.HitPos + UP * 0.8, ang, 0.24)
		local v = l
		draw.SimpleText(done + 1, "VIP_Floor", 0, 0, Color(226 * v, 222 * v, 210 * v, 170 * on), MID, MID)
	cam.End3D2D()
end)

---------------------------------------------------------------------------
-- calls
---------------------------------------------------------------------------
local function Look()
	local lp = LocalPlayer()
	local tr = util.TraceLine({ start = EyePos(), endpos = EyePos() + EyeAngles():Forward() * 9000, filter = { lp, hg.GetCurrentCharacter and hg.GetCurrentCharacter(lp) or lp }, mask = MASK_SHOT })
	return tr.HitPos + tr.HitNormal * 3, tr.Entity
end
local function Call(i, pos, on)
	net.Start("vip_call")
	net.WriteUInt(i, 3)
	net.WriteVector(pos)
	net.WriteEntity(IsValid(on) and on or NULL)
	net.SendToServer()
end
net.Receive("vip_call", function()
	local what, ply, pos, on = net.ReadUInt(3), net.ReadEntity(), net.ReadVector(), net.ReadEntity()
	if not IsValid(ply) then return end
	-- help is where they are, not where they look
	for i = #S.calls, 1, -1 do if S.calls[i].ply == ply then table.remove(S.calls, i) end end
	S.calls[#S.calls + 1] = { what = what, ply = ply, pos = pos, on = on, at = RealTime(), name = ply.GetPlayerName and ply:GetPlayerName() ~= "" and ply:GetPlayerName() or ply:Nick() }
	Snd("buttons/blip1.wav", what == 2 and 78 or 112, 0.35)
end)

local held
hook.Add("Think", "VIP_Calls", function()
	if not MODE.VipActive() then held = nil return end
	local lp = LocalPlayer()
	local can = zb.ROUND_STATE == 1 and IsValid(lp) and lp:Alive() and (S.side or 0) > 0 and not S.intro and not (lp.organism and lp.organism.otrub)
	local down = can and input.IsMouseDown(MOUSE_MIDDLE) and not gui.IsGameUIVisible() and not vgui.GetKeyboardFocus()
	if down and not held then
		local pos, on = Look()
		held = { at = RealTime(), pos = pos, on = on }
	elseif down and held and not held.wheel and RealTime() - held.at > 0.22 and hg.CreateRadialMenu then
		held.wheel = true
		local h, list = held, {}
		for i, text in ipairs(MODE.VIP_CALLS) do list[i] = { function() Call(i, h.pos, h.on) end, text } end
		hg.CreateRadialMenu(list)
	elseif not down and held then
		if held.wheel then
			if hg.PressRadialMenu then hg.PressRadialMenu(1) end
		else
			local on = held.on
			local foe = false
			for _, p in player.Iterator() do
				if p:Alive() and hg.VipTeam(p) ~= hg.VipTeam(lp) and hg.VipTeam(p) > 0 and (p == on or hg.GetCurrentCharacter(p) == on) then foe = true break end
			end
			Call(foe and 2 or 1, held.pos, on)
		end
		held = nil
	end
end)

---------------------------------------------------------------------------
-- what comes in
---------------------------------------------------------------------------
local function Big(text, sub, col, len) S.big = { text = text, sub = sub, col = col or S.CHALK, at = RealTime(), len = len or 3.6 } end
S.Big = Big

net.Receive("vip_perk", function()
	local list = {}
	for i = 1, net.ReadUInt(2) do list[i] = net.ReadString() end
	S.offer = { list = list, till = net.ReadFloat(), at = RealTime() }
end)
net.Receive("vip_got", function()
	local k = net.ReadString()
	local p = MODE.VIP_PERKS[k]
	if not p then return end
	S.got = { name = p[1], say = k == "vest" and S.side ~= VIP and "The VIP wears a plate vest now" or p[2], at = RealTime() }
	S.offer = nil
	Snd(k == "vest" and "npc/combine_soldier/gear4.wav" or k == "ammo" and "items/ammo_pickup.wav" or "items/smallmedkit1.wav", 92, 0.6)
end)
net.Receive("vip_eyes", function()
	S.eyes = {}
	for i = 1, net.ReadUInt(6) do S.eyes[i] = { net.ReadUInt(8), net.ReadVector() } end
	S.eyesAt = RealTime()
end)
net.Receive("vip_seen", function()
	S.seen = { pos = net.ReadVector(), circle = net.ReadBool(), at = RealTime() }
	Snd("npc/turret_floor/ping.wav", 72, 0.5)
end)
net.Receive("vip_down", function()
	local side, name, left = net.ReadUInt(2), net.ReadString(), net.ReadUInt(6)
	table.insert(S.feed, 1, { side = side, name = name, left = left, at = RealTime() })
	S.feed[6] = nil
	Snd("physics/body/body_medium_impact_soft3.wav", 74, 0.5)
end)
net.Receive("vip_hit", function()
	local t, by = net.ReadFloat(), net.ReadEntity()
	S.hitAt = RealTime()
	if hg.KillCam then hg.KillCam.Mark(t) end
	if S.side == GUARD and RealTime() > (S.hitSaid or 0) then
		S.hitSaid = RealTime() + 6
		Snd("npc/turret_floor/ping.wav", 60, 0.6)
	end
end)

-- 1 2 3 pick what a circle was worth
hook.Add("PlayerBindPress", "VIP_Pick", function(_, bind, down)
	local o = S.offer
	if not o or not down or not MODE.VipActive() then return end
	local n = tonumber(bind:match("^slot(%d)$"))
	if not n or not o.list[n] then return end
	if not o.pick then
		o.pick, o.pickAt = n, RealTime()
		net.Start("vip_perk")
		net.WriteUInt(n, 2)
		net.SendToServer()
		Snd("physics/cardboard/cardboard_box_impact_hard2.wav", 120, 0.6)
	end
	return true
end)

-- who the kill cam has to keep an eye on
if hg.KillCam then
	hg.KillCam.Watch = function()
		if not MODE.VipActive() or zb.ROUND_STATE ~= 1 and zb.ROUND_STATE ~= 3 then return end
		local vip = GetGlobalEntity("vip_vip")
		if not IsValid(vip) then return end
		local list = { vip }
		for _, p in player.Iterator() do if p ~= vip and hg.VipSide(p) > 0 then list[#list + 1] = p end end
		return list
	end
end

---------------------------------------------------------------------------
-- in the round
---------------------------------------------------------------------------
-- where a place in the world is on the screen; outside of it: at the edge, and which way
local function Spot(pos, w, h)
	local m = U(74)
	local s = pos:ToScreen()
	local x, y = s.x, s.y
	local fwd = (pos - EyePos()):Dot(EyeAngles():Forward()) > 0
	if fwd and x > m and x < w - m and y > m and y < h - m then return x, y, false end
	local dx, dy = x - w / 2, y - h / 2
	if not fwd then dx, dy = -dx, math.abs(dy) end
	if dx == 0 and dy == 0 then dy = 1 end
	local k = min((w / 2 - m) / max(math.abs(dx), 1), (h / 2 - m) / max(math.abs(dy), 1))
	return w / 2 + dx * k, h / 2 + dy * k, true, math.deg(math.atan2(dy, dx))
end
local function Metres(pos) return max(math.Round(EyePos():Distance(pos) / 52.5), 0) end
local function Arrow(x, y, deg, r, c, a)
	local d = math.rad(deg)
	local fx, fy = cos(d), sin(d)
	draw.NoTexture()
	surface.SetDrawColor(c.r, c.g, c.b, a)
	surface.DrawPoly({ { x = x + fx * (r + U(12)), y = y + fy * (r + U(12)) }, { x = x + fx * r - fy * U(9), y = y + fy * r + fx * U(9) }, { x = x + fx * r + fy * U(9), y = y + fy * r - fx * U(9) } })
end

local function Marker(pos, w, h, c, label, text, a, fill)
	local x, y, edge, deg = Spot(pos, w, h)
	-- not in the way of what you aim at
	local near = math.sqrt((x - w / 2) ^ 2 + (y - h / 2) ^ 2)
	a = a * clamp(near / U(170), 0.28, 1)
	local r = U(24)
	K.Glow(x, y, r * 2, r * 2, 0, 0, 0, 170 * a)
	K.Disc(x, y, r, 20, 19, 18, 215 * a)
	Arc(x, y, r, U(4), 0, 360, c.r * 0.5, c.g * 0.5, c.b * 0.5, 220 * a)
	if fill then Arc(x, y, r, U(5), 0, 360 * fill, c.r, c.g, c.b, 255 * a) else Arc(x, y, r, U(4), 0, 360, c.r, c.g, c.b, 230 * a) end
	draw.SimpleText(label, "VIP_Sub", x, y - U(1), Col(S.CHALK, 255 * a), MID, MID)
	if edge then Arrow(x, y, deg, r + U(4), c, 255 * a) end
	if text then K.Text(text, "VIP_Tiny", x, y + r + U(15), Col(S.CHALK, 235 * a), MID, MID) end
	return x, y
end

local lastLeft
local function Top(w, h, now)
	local state, done = GetGlobalInt("vip_state", 0), GetGlobalInt("vip_done", 0)
	local cx, y = w / 2, U(50)
	local ends = (zb.ROUND_START or now) + (MODE.ROUND_TIME or 480)
	local guards, killers = 0, 0
	for _, p in player.Iterator() do
		if p:Alive() then
			local s = hg.VipSide(p)
			if s == GUARD then guards = guards + 1 elseif s == KILLER then killers = killers + 1 end
		end
	end
	K.Stroke(cx - U(390), U(6), U(810), U(92), 1, 14, 13, 12, 235)
	K.Stroke(cx - U(330), U(14), U(690), U(76), 1, 14, 13, 12, 235)
	-- the three of them
	local open = GetGlobalFloat("vip_open", 0) - now
	local n = MODE.VIP_SPOTS or 3
	for i = 1, n do
		local x = cx + (i - (n + 1) / 2) * U(62)
		local r = U(21)
		if i <= done then
			K.Disc(x, y, r, S.BLUE.r, S.BLUE.g, S.BLUE.b, 255)
			K.Tick(x - U(11), y - U(11), U(22), 236, 240, 246, 255, 1)
		else
			local cur = i == done + 1
			local v = cur and 1 or 0.62
			local beat = cur and state == 2 and GetGlobalInt("vip_in", 0) == 2 and (0.5 + 0.5 * sin(now * 9)) or 0
			Arc(x, y, r, U(3), 0, 360, 214 * v, 210 * v, 200 * v, 255)
			if cur and state == 2 then Arc(x, y, r, U(8), 0, 360 * (S.fill or 0), Lerp(beat, S.BLUE.r, 200), Lerp(beat, S.BLUE.g, 44), Lerp(beat, S.BLUE.b, 34), 255) end
			if cur and state == 1 and open > 0 then
				Arc(x, y, r, U(5), 0, 360 * clamp(open / (done == 0 and MODE.VIP_FIRST or MODE.VIP_NEXT), 0, 1), S.CHALK.r, S.CHALK.g, S.CHALK.b, 255)
				draw.SimpleText(math.ceil(open), "VIP_Small", x, y - U(1), S.CHALK, MID, MID)
				if open < 5 and math.ceil(open) ~= lastLeft then lastLeft = math.ceil(open) Snd("buttons/lightswitch2.wav", 126, 0.4) end
			else
				draw.SimpleText(i, "VIP_Small", x, y - U(1), Color(224 * v, 220 * v, 210 * v), MID, MID)
			end
		end
	end
	draw.SimpleText(guards .. (guards == 1 and " bodyguard" or " bodyguards"), "VIP_Small", cx - U(116), y - U(11), Color(150, 180, 226), RIGHT, MID)
	draw.SimpleText(killers .. (killers == 1 and " assassin" or " assassins"), "VIP_Small", cx + U(116), y - U(11), Color(226, 132, 120), LEFT, MID)
	draw.SimpleText(Clock(ends - now), "VIP_Tiny", cx + U(116), y + U(15), Color(188, 184, 174), LEFT, MID)
	draw.SimpleText(MODE.VIP_ROLES[S.side or 0] or "", "VIP_Tiny", cx - U(116), y + U(15), Color(188, 184, 174), RIGHT, MID)

	-- in it: how much longer
	local inn = GetGlobalInt("vip_in", 0)
	local near = state == 2 and (inn == 1 or inn == 2)
	S.barK = K.To(S.barK or 0, near and 1 or 0, 8)
	if S.barK > 0.02 then
		local a = S.barK
		local bw, bh = U(520), U(26)
		local x, by = cx - bw / 2, U(118) - (1 - a) * U(20)
		local jolt = inn == 2 and math.Rand(-1, 1) * U(2) or 0
		K.Stroke(x - U(24) + jolt, by - U(12), bw + U(56), bh + U(24), 1, 14, 13, 12, 215 * a)
		surface.SetDrawColor(52, 50, 47, 255 * a)
		surface.DrawRect(x + jolt, by, bw, bh)
		local c = inn == 2 and S.RED or S.BLUE
		K.Stroke(x - U(6) + jolt, by - U(4), bw + U(12), bh + U(8), S.fill or 0, c.r, c.g, c.b, 255 * a)
		local left = (1 - (S.fill or 0)) * MODE.VIP_FILL
		local text = inn == 2 and (S.side == KILLER and "You are holding it up" or "An assassin is in the circle") or (S.side == VIP and "Stay in it" or "The VIP is in the circle") .. "   " .. math.ceil(left)
		draw.SimpleText(text, "VIP_Small", cx + jolt, by + bh / 2 - U(1), Col(S.CHALK, 255 * a), MID, MID)
		if inn == 1 then
			local step = floor((S.fill or 0) * 24)
			if step ~= S.step then S.step = step if hg.VipTeam(LocalPlayer()) == 1 then Snd("buttons/lightswitch2.wav", 88 + step * 4, 0.3) end end
		end
	end
end

-- the VIP's heart, for the ones who have to keep it going
local beats = {}
local function Heart(w, h, now)
	if hg.VipTeam(LocalPlayer()) ~= 1 or S.side == VIP then return end
	local vip = GetGlobalEntity("vip_vip")
	if not IsValid(vip) then return end
	local state, pulse = GetGlobalInt("vip_cond", 0), GetGlobalFloat("vip_pulse", 75)
	local x, y, bw, bh = U(34), h - U(178), U(290), U(96)
	K.Plate(x, y, bw, bh, 225, 8)
	local c = state >= 3 and S.RED or state >= 1 and Color(222, 150, 60) or Color(120, 178, 236)
	local say = ({ [0] = "Unharmed", "Hurt", "Bleeding", "Unconscious", "Dying" })[state] or ""
	draw.SimpleText("VIP", "VIP_Mid", x + U(16), y + U(27), Col(S.CHALK), LEFT, MID)
	draw.SimpleText(say, "VIP_Small", x + bw - U(16), y + U(26), c, RIGHT, MID)
	-- the trace, written from the left again and again
	S.phase = (S.phase or 0) + RealFrameTime() * max(pulse, 1) / 60
	local n, len = 74, 3.2
	local head = (now / len) % 1
	local i0 = floor(head * n)
	if beats.i ~= i0 then
		local from = beats.i or i0
		local p = S.phase % 1
		local v = pulse < 8 and 0 or p < 0.05 and -0.18 or p < 0.1 and 1 or p < 0.15 and -0.42 or p > 0.3 and p < 0.42 and 0.2 or 0
		local j = from
		repeat j = (j + 1) % n beats[j] = v * math.Rand(0.9, 1.1) until j == i0
		beats.i = i0
	end
	local lx, ly
	for i = 0, n - 1 do
		local px = x + U(16) + (bw - U(32)) * i / (n - 1)
		local py = y + U(70) - (beats[i] or 0) * U(20)
		local back = (i0 - i) % n / n
		if lx and i ~= i0 + 1 then K.Line(lx, ly, px, py, U(2.4), c.r, c.g, c.b, 255 * (1 - back) ^ 1.4) end
		lx, ly = px, py
	end
	local since = RealTime() - (S.hitAt or -9)
	if since < 0.7 then K.Stroke(x - U(10), y + U(4), bw + U(24), bh - U(8), 1, 188, 30, 24, 150 * (1 - since / 0.7)) end
end

local function Offer(w, h, now)
	local o = S.offer
	if not o or S.side ~= VIP then return end
	local left = o.till - now
	local n = #o.list
	local out = o.pick and clamp((RealTime() - o.pickAt - 0.35) / 0.25, 0, 1) or clamp(-left / 0.3, 0, 1)
	if out >= 1 then S.offer = nil return end
	local t = RealTime() - o.at
	local cw, ch, gap = U(330), U(132), U(24)
	local x0, y = w / 2 - (n * cw + (n - 1) * gap) / 2, h * 0.7
	K.Text(K.Say("vip_offer", "What do you need?", 0, 0.4), "VIP_Mid", w / 2, y - U(46), Col(S.CHALK, 255 * (1 - out)), MID, MID)
	for i, key in ipairs(o.list) do
		local p = MODE.VIP_PERKS[key]
		local k = K.Back(clamp((t - 0.05 - i * 0.07) / 0.26, 0, 1))
		local mine = o.pick == i
		local x = x0 + (i - 1) * (cw + gap)
		local yy = y + (1 - k) * U(180) + (not mine and out * U(80) or -out * U(30))
		local a = k * (1 - out) * (o.pick and not mine and 0.35 or 1)
		if p and a > 0.01 then
			K.Tilt(nil, x + cw / 2, yy + ch / 2, (K.Hash(i, 11) - 0.5) * 3, mine and 1.05 or 1)
			K.Paper(x, yy, cw, ch, 222, 215, 198, 255 * a, i * 5, 1.4)
			if mine then K.Stroke(x - U(10), yy + U(6), cw + U(26), ch - U(10), K.Out((RealTime() - o.pickAt) / 0.16), S.BLUE.r, S.BLUE.g, S.BLUE.b, 220 * a) end
			local ink = mine and S.CHALK or S.INK
			draw.SimpleText(i, "VIP_Big", x + U(36), yy + ch / 2 - U(2), Col(mine and S.CHALK or Color(22, 82, 176), 255 * a), MID, MID)
			draw.SimpleText(p[1], "VIP_Sub", x + U(72), yy + U(38), Col(ink, 255 * a), LEFT, MID)
			for j, l in ipairs(K.Wrap(p[2], "VIP_Tiny", cw - U(92))) do draw.SimpleText(l, "VIP_Tiny", x + U(72), yy + U(48) + j * U(22), Col(ink, 220 * a), LEFT, MID) end
			K.TiltEnd()
		end
	end
	if not o.pick then
		local bw = U(420)
		K.Stroke(w / 2 - bw / 2, y + ch + U(18), bw * clamp(left / MODE.VIP_NEXT, 0, 1), U(12), 1, S.CHALK.r, S.CHALK.g, S.CHALK.b, 220)
	end
end

local function DrawRound(w, h)
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	local now = CurTime()
	local state, done = GetGlobalInt("vip_state", 0), GetGlobalInt("vip_done", 0)
	local team = hg.VipTeam(lp)
	if state == 0 then return end
	-- a new one, and one that is done
	if state ~= S.wasState or done ~= S.wasDone then
		if state == 2 and S.wasState then
			Big(done == 0 and "THE FIRST CIRCLE" or done == 1 and "THE SECOND CIRCLE" or "THE LAST CIRCLE", S.side == VIP and "Get into it and stay there" or team == 1 and "Bring the VIP there" or "That is where the VIP has to go", S.CHALK)
			Snd("ambient/alarms/warningbell1.wav", 118, 0.28)
		elseif done > (S.wasDone or 0) and state == 1 then
			Big(done == 1 and "ONE DOWN" or "TWO DOWN", team == 1 and "The next one opens in five seconds" or "They are getting away with it", team == 1 and Color(150, 194, 246) or Color(230, 132, 118), 3)
			Snd("buttons/bell1.wav", 84, 0.4)
		end
		S.wasState, S.wasDone = state, done
	end
	local alive = lp:Alive()
	-- markers
	if state == 2 then
		local spot = GetGlobalVector("vip_spot")
		local d = Metres(spot)
		if not alive or d > 3 then Marker(spot + UP * 62, w, h, team == 2 and Color(214, 82, 66) or S.BLUE, done + 1, d .. " m", 1, S.fill or 0) end
	end
	local vip = GetGlobalEntity("vip_vip")
	if team == 1 and S.side == GUARD and alive and IsValid(vip) and vip:Alive() then
		local e = hg.GetCurrentCharacter(vip)
		local pos = IsValid(e) and e:WorldSpaceCenter() + UP * 48 or vip:EyePos() + UP * 16
		local x, y, edge, deg = Spot(pos, w, h)
		local d = Metres(pos)
		local a = 235 * clamp(math.sqrt((x - w / 2) ^ 2 + (y - h / 2) ^ 2) / U(150), 0.3, 1)
		draw.NoTexture()
		surface.SetDrawColor(14, 13, 12, a)
		surface.DrawPoly({ { x = x - U(15), y = y - U(12) }, { x = x + U(15), y = y - U(12) }, { x = x, y = y + U(10) } })
		surface.SetDrawColor(S.BLUE.r, S.BLUE.g, S.BLUE.b, a)
		surface.DrawPoly({ { x = x - U(11), y = y - U(10) }, { x = x + U(11), y = y - U(10) }, { x = x, y = y + U(6) } })
		if edge then Arrow(x, y, deg, U(18), S.BLUE, a) end
		if d > 6 or edge then K.Text("VIP  " .. d .. " m", "VIP_Tiny", x, y + U(24), Col(S.CHALK, a), MID, MID) end
	end
	if S.eyesAt and RealTime() - S.eyesAt < 0.8 then
		for _, e in ipairs(S.eyes) do
			local p = Entity(e[1])
			local b = IsValid(p) and not p:IsDormant() and hg.GetCurrentCharacter(p)
			S.eyeAt = S.eyeAt or {}
			local want = IsValid(b) and b:WorldSpaceCenter() or e[2] + UP * 36
			S.eyeAt[e[1]] = S.eyeAt[e[1]] and LerpVector(1 - exp(-RealFrameTime() * 12), S.eyeAt[e[1]], want) or want
			local x, y, edge, deg = Spot(S.eyeAt[e[1]], w, h)
			if edge then Arrow(x, y, deg, U(8), S.RED, 235)
			else
				local d = max(EyePos():Distance(S.eyeAt[e[1]]), 60)
				local s = clamp(U(26000) / d, U(12), U(150))
				-- pencilled around them
				for q = 0, 3 do Arc(x, y, s, max(U(2.5), s * 0.05), q * 90 + 14 + RealTime() * 20, q * 90 + 70 + RealTime() * 20, S.RED.r, S.RED.g, S.RED.b, 235) end
			end
		end
	end
	if S.seen and RealTime() - S.seen.at < 7 and team == 2 then
		local t = RealTime() - S.seen.at
		local a = clamp((7 - t) / 1.2, 0, 1)
		local x, y = Marker(S.seen.pos + UP * 50, w, h, S.RED, "!", S.seen.circle and "The VIP is here now" or "The VIP was seen here", a)
		local r = (t * 0.8 % 1)
		Arc(x, y, U(26) + r * U(44), U(3), 0, 360, S.RED.r, S.RED.g, S.RED.b, 200 * (1 - r) * a)
	end
	for i = #S.calls, 1, -1 do
		local c = S.calls[i]
		local t = RealTime() - c.at
		if t > 6 or not IsValid(c.ply) then table.remove(S.calls, i) else
			local pos = c.pos
			if c.what == 4 then pos = c.ply:EyePos() + UP * 14 elseif c.what == 2 and IsValid(c.on) and t < 1.2 and not c.on:IsWorld() then pos = c.on:WorldSpaceCenter() c.pos = pos end
			local a = clamp((6 - t) / 0.6, 0, 1)
			local col = c.what == 2 and S.RED or c.what == 4 and Color(226, 150, 52) or S.BLUE
			local x, y = Marker(pos, w, h, col, ({ "+", "!", "=", "?", ">" })[c.what], nil, a)
			local words = MODE.VIP_CALLS[c.what] .. "  -  " .. c.name
			K.Text(K.Say("vip_call" .. c.name .. math.floor(c.at * 10), words, 0, 0.25), "VIP_Tiny", x, y + U(40), Col(S.CHALK, 255 * a), MID, MID)
			local r = clamp(t / 0.5, 0, 1)
			if r < 1 then Arc(x, y, U(24) + r * U(50), U(4), 0, 360, col.r, col.g, col.b, 230 * (1 - r)) end
		end
	end

	Top(w, h, now)
	if alive then Heart(w, h, now) Offer(w, h, now) end

	-- who is out of it
	for i, f in ipairs(S.feed) do
		local t = RealTime() - f.at
		if t < 8 then
			local k, a = K.Out(t / 0.25), clamp((8 - t) / 0.8, 0, 1)
			local text = (f.side == GUARD and "Bodyguard down: " or "Assassin down: ") .. f.name
			local tw = K.TextW(text, "VIP_Small")
			local x, y = w - U(40) - tw - (1 - k) * -U(300), U(150) + (i - 1) * U(48)
			K.Stroke(x - U(22), y - U(20), tw + U(50), U(42), 1, 14, 13, 12, 215 * a)
			draw.SimpleText(text, "VIP_Small", x, y, f.side == GUARD and Color(150, 180, 226, 255 * a) or Color(226, 132, 120, 255 * a), LEFT, MID)
		end
	end
	if S.got then
		local t = RealTime() - S.got.at
		if t > 4 then S.got = nil else
			local a = clamp(min(t / 0.15, (4 - t) / 0.5), 0, 1)
			local tw = max(K.TextW(S.got.name, "VIP_Mid"), K.TextW(S.got.say, "VIP_Small"))
			K.Stroke(w / 2 - tw / 2 - U(40), h * 0.79 - U(48), tw + U(96), U(104), K.Out(t / 0.22), 14, 13, 12, 225 * a)
			draw.SimpleText(K.Say("vip_got", S.got.name, 0, 0.4), "VIP_Mid", w / 2, h * 0.79 - U(16), Color(150, 194, 246, 255 * a), MID, MID)
			draw.SimpleText(S.got.say, "VIP_Small", w / 2, h * 0.79 + U(24), Col(S.CHALK, 255 * a), MID, MID)
		end
	end
	local b = S.big
	if b then
		local t = RealTime() - b.at
		if t > b.len then S.big = nil else
			local a = clamp(min(t / 0.08, (b.len - t) / 0.4), 0, 1)
			local tw = K.TextW(b.text, "VIP_Big")
			local slam = 1 + (1 - K.Out(t / 0.16)) * 0.5
			local y = h * 0.245
			K.Stroke(w / 2 - tw / 2 - U(70), y - U(54), tw + U(160), U(104), K.Out(t / 0.2), 14, 13, 12, 245 * a)
			K.Tilt(nil, w / 2, y, -1, slam)
			draw.SimpleText(b.text, "VIP_Big", w / 2, y, Col(b.col, 255 * a), MID, MID)
			K.TiltEnd()
			if b.sub then K.Text(b.sub, "VIP_Sub", w / 2, y + U(76), Col(S.CHALK, 255 * a * clamp((t - 0.2) / 0.2, 0, 1)), MID, MID) end
		end
	end
end

hook.Add("Think", "VIP_Mouse", function()
	-- never leave the pointer on the screen
	if S.mouse and not MODE.VipActive() then MouseOff() end
	if S.fin and not MODE.VipActive() then S.fin = nil if hg.KillCam then hg.KillCam.Stop() end end
	-- the VIP sees the kill cam like everybody else, not their own black screen
	MODE.NoDeathScreen = S.side == VIP or S.fin ~= nil
end)

function MODE:HUDPaint()
	local w, h = ScrW(), ScrH()
	if S.fin and zb.ROUND_STATE == 3 then
		if S.DrawEnd and not IsValid(hg.FracRoundEndPanel) then S.DrawEnd(S.fin, w, h) end
		return
	end
	-- counted by hand: the map being cleaned up stops the game for seconds
	if S.intro then S.intro = S.intro + min(RealFrameTime(), 0.06) end
	local t = S.intro
	if zb.ROUND_STATE == 1 and not (t and t < INTRO - 1.1) then DrawRound(w, h) end
	if t and t < INTRO then DrawIntro(t, w, h) end
	if t and t >= INTRO then S.intro = nil MouseOff() end
end
function MODE:RenderScreenspaceEffects() end

local labelBefore, roleBefore = hg.HideSpectLabel, hg.RoundEndRole
if S.wrapped then labelBefore, roleBefore = S.wrapped[1], S.wrapped[2] end
S.wrapped = { labelBefore, roleBefore }
hg.HideSpectLabel = function()
	if MODE.VipActive() then return S.intro ~= nil and S.intro < INTRO - 0.8 or S.fin ~= nil end
	return labelBefore and labelBefore()
end
hg.RoundEndRole = function(ply)
	if MODE.VipActive() then return (MODE.VIP_ROLES or {})[hg.VipSide(ply)] end
	return roleBefore and roleBefore(ply)
end