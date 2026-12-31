local MODE = MODE

-- Beatdown, what kills buy (BD_POWERS in sh_beatdown.lua): hold the key, push the mouse at one,
-- let go. And what each of them looks like from outside: the ball and the bubble, the
-- earthshaker's ring, iron, the war cry, the rush. (The body: cl_beatdown_cam.lua)
--
-- hg_beatdown_power_key <key>     which key it is (mouse3: the middle mouse button)

local K = hg and hg.Kit
if not K then return end
local S = MODE.BeatUI or { feed = {}, num = {} }
MODE.BeatUI = S
local U = K.U
local clamp, sin, cos, pi, max, min, exp, rand = math.Clamp, math.sin, math.cos, math.pi, math.max, math.min, math.exp, math.Rand
local UP = Vector(0, 0, 1)
local DIR = "vgui/fractured/beatdown/"
local cvKey = CreateClientConVar("hg_beatdown_power_key", "mouse3", true, false, "Beatdown: hold it to pick a power")
local function T(s) return hg.LangTranslate and hg.LangTranslate(s) or s end
local function Ease(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

local icons = {}
local function Icon(id)
	icons[id] = icons[id] or Material(DIR .. "p_" .. id .. ".png", "smooth mips")
	return icons[id]
end
S.PowerIcon = function(id, x, y, s, r, g, b, a, rot)
	surface.SetMaterial(Icon(id))
	surface.SetDrawColor(r, g, b, a)
	surface.DrawTexturedRectRotated(x, y, s, s, rot or 0)
end
S.PowerKey = function()
	local key = string.upper(cvKey:GetString())
	return key == "MOUSE3" and T("MIDDLE MOUSE") or key
end
-- the same in a sentence
S.PowerKeyName = function() return string.lower(cvKey:GetString()) == "mouse3" and T("Middle mouse button") or string.upper(cvKey:GetString()) end

---------------------------------------------------------------------------
-- the wheel
---------------------------------------------------------------------------
local W = S.wheel or { k = 0, x = 0, y = 0, grow = {} }
S.wheel = W

local function Can(lp)
	return IsValid(lp) and lp:Alive() and MODE.BDActive() and zb.ROUND_STATE == 1 and not S.intro and hg.BeatdownTeam(lp) > 0
		and not IsValid(lp.FakeRagdoll) and not hg.BeatdownPower(lp) and not (hg.BeatdownCharge(lp) and hg.BeatdownCharge(lp) < MODE.BD_CHARGE)
end
local function Down()
	local code = input.GetKeyCode(cvKey:GetString())
	if not code or code <= 0 or not input.IsButtonDown(code) then return false end
	local lp = LocalPlayer()
	return not (gui.IsGameUIVisible() or gui.IsConsoleVisible() or lp:IsTyping() or IsValid(vgui.GetKeyboardFocus()))
end
local function Picked()
	local n = #MODE.BD_POWERS
	local l = math.sqrt(W.x * W.x + W.y * W.y)
	if l < 26 then return end
	-- the first one is at the top, then clockwise
	local a = math.deg(math.atan2(W.x, -W.y)) % 360
	return math.floor((a + 180 / n) % 360 / (360 / n)) + 1
end

hook.Add("Think", "Beatdown_Wheel", function()
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	local down = Can(lp) and Down()
	-- (somebody stumbles right in front of you: then the button is for the body slam)
	local slam = string.lower(cvKey:GetString()) == "mouse3" and hg.BodySlam and hg.BodySlam.Owns and hg.BodySlam.Owns(lp)
	if down and not W.open and not W.held and not slam then
		W.open, W.held, W.x, W.y, W.pick = true, true, 0, 0, nil
		MODE.BeatSound("slam", 150, 0.25)
	elseif not down and W.open then
		W.open = false
		local P = W.pick and MODE.BD_POWERS[W.pick]
		if P and Can(lp) then
			if lp:GetNWInt("bd_streak", 0) >= P.cost and lp:OnGround() then
				net.Start("bd_power")
				net.WriteUInt(W.pick, 3)
				net.SendToServer()
				W.used, W.usedAt = W.pick, RealTime()
				MODE.BeatSound("slam", 82, 0.7)
			else
				W.noAt = RealTime()
				MODE.BeatSound("slam", 190, 0.35)
			end
		end
	end
	if not Down() then W.held = false end
	if W.open then
		local p = Picked()
		if p and p ~= W.pick then W.pick = p surface.PlaySound("physics/wood/wood_plank_impact_soft1.wav") end
	end
	-- something was picked: seen from outside for the two that leave the ground
	local n, t, P = hg.BeatdownPower(lp)
	if n and W.shot ~= lp:GetNWFloat("bd_powerat", 0) then
		W.shot = lp:GetNWFloat("bd_powerat", 0)
		if S.PowerShot then S.PowerShot(P, lp) end
	end
end)
hook.Add("HG.InputMouseApply", "Beatdown_Wheel", function(tbl)
	if not W.open then return end
	W.x, W.y = W.x + (tbl.x or 0), W.y + (tbl.y or 0)
	local l = math.sqrt(W.x * W.x + W.y * W.y)
	if l > 130 then W.x, W.y = W.x * 130 / l, W.y * 130 / l end
	tbl.x, tbl.y = 0, 0
end)
hook.Add("StartCommand", "Beatdown_Wheel", function(ply, cmd)
	if W.open and ply == LocalPlayer() then cmd:RemoveKey(bit.bor(IN_ATTACK, IN_ATTACK2)) end
end)

-- a piece of a ring, its edge cut by hand
local q = { { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 } }
local function Piece(cx, cy, r0, r1, a0, a1, seed, r, g, b, a)
	draw.NoTexture()
	surface.SetDrawColor(r, g, b, a)
	local N = 9
	local px, py, qx, qy
	for i = 0, N do
		local an = a0 + (a1 - a0) * i / N
		local out = r1 + (K.Hash(i, seed) - 0.5) * U(13)
		local inn = r0 + (K.Hash(i, seed + 7) - 0.5) * U(8)
		local s, c = sin(an), -cos(an)
		local x0, y0, x1, y1 = cx + s * inn, cy + c * inn, cx + s * out, cy + c * out
		if i > 0 then
			q[1].x, q[1].y, q[2].x, q[2].y, q[3].x, q[3].y, q[4].x, q[4].y = px, py, qx, qy, x1, y1, x0, y0
			surface.DrawPoly(q)
		end
		px, py, qx, qy = x0, y0, x1, y1
	end
end

S.Piece = Piece

function S.DrawWheel(w, h)
	W.k = K.To(W.k, W.open and 1 or 0, W.open and 16 or 20)
	if W.k < 0.02 then return end
	local lp = LocalPlayer()
	local k, list = W.k, MODE.BD_POWERS
	local n, have = #list, lp:GetNWInt("bd_streak", 0)
	local c = S.Paint(hg.BeatdownTeam(lp))
	local cx, cy = w / 2, h / 2
	local r0, r1 = U(118), U(300)
	surface.SetDrawColor(6, 5, 5, 130 * k)
	surface.DrawRect(0, 0, w, h)
	K.Tilt(nil, cx, cy, (1 - k) * -14, 0.8 + 0.2 * k)
	for i, P in ipairs(list) do
		local mid = (i - 1) / n * pi * 2
		local half = pi / n - 0.028
		local on, enough = W.pick == i, have >= P.cost
		W.grow[i] = K.To(W.grow[i] or 0, on and 1 or 0, 18)
		local g = W.grow[i]
		local push = U(16) * g
		local x, y = cx + sin(mid) * push, cy - cos(mid) * push
		Piece(x + U(5), y + U(7), r0, r1 + U(12) * g, mid - half, mid + half, i * 11, 0, 0, 0, 170 * k)
		if on and enough then Piece(x, y, r0, r1 + U(12) * g, mid - half, mid + half, i * 11, c.r, c.g, c.b, 255 * k)
		elseif enough then Piece(x, y, r0, r1, mid - half, mid + half, i * 11, 236, 227, 206, 250 * k)
		else Piece(x, y, r0, r1 + U(6) * g, mid - half, mid + half, i * 11, 44, 40, 38, 235 * k) end
		local ix, iy = x + sin(mid) * U(212 + 6 * g), y - cos(mid) * U(212 + 6 * g)
		local ink = on and enough and S.InkOn(hg.BeatdownTeam(lp), 255) or enough and Color(24, 19, 15) or Color(120, 112, 104)
		S.PowerIcon(P.id, ix, iy - U(14), U(92 + 14 * g), ink.r, ink.g, ink.b, 255 * k, (on and sin(RealTime() * 9) * 3 or 0))
		-- what it costs, in fists
		for f = 1, P.cost do
			local fx = ix + (f - (P.cost + 1) / 2) * U(27)
			if f <= have then S.Fist(fx, iy + U(52), U(28), enough and ink.r or 206, enough and ink.g or 34, enough and ink.b or 24, 255 * k, -6)
			else S.Fist(fx, iy + U(52), U(28), 92, 86, 80, 255 * k, -6) end
		end
	end
	K.TiltEnd()
	-- in the middle: how many you have; which way you are pushing
	K.Disc(cx + U(4), cy + U(5), U(104), 0, 0, 0, 170 * k)
	K.Disc(cx, cy, U(104), 18, 15, 14, 250 * k)
	draw.SimpleText(have, "BD_Huge", cx, cy - U(8), Color(250, 245, 232, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(have == 1 and T("kill to spend") or T("kills to spend"), "BD_Tiny", cx, cy + U(62), Color(190, 182, 168, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	local l = math.sqrt(W.x * W.x + W.y * W.y)
	if l > 4 then
		local dx, dy = W.x / l, W.y / l
		local at = U(88)
		K.Disc(cx + dx * at, cy + dy * at, U(9), c.r, c.g, c.b, 255 * k * min(l / 26, 1))
	end
	local P = W.pick and list[W.pick]
	if P then
		local y = cy + U(388)
		local no = have < P.cost
		local tw = K.TextW(T(P.name), "BD_Big")
		local jolt = max(0, 1 - (RealTime() - (W.noAt or -9)) / 0.3) * U(10)
		local x = cx + rand(-jolt, jolt)
		K.Stroke(x - tw / 2 - U(56), y - U(52), tw + U(150), U(104), k, no and 44 or c.r, no and 40 or c.g, no and 38 or c.b, 250 * k)
		local ink = no and Color(200, 190, 176, 255 * k) or S.InkOn(hg.BeatdownTeam(lp), 255 * k)
		draw.SimpleText(T(P.name), "BD_Big", x, y, ink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		local say = no and (P.cost - have == 1 and T("One more kill for this") or P.cost - have .. " " .. T("more kills for this")) or T(P.say)
		K.Text(say, "BD_Small", cx, y + U(76), Color(246, 240, 226, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

-- a kill has bought something: a strip at the bottom of the picture, out of the way of the fight.
-- (How it is used stands over the meter, S.PowerKey)
local GAIN = 2.8
local had
hook.Add("Think", "Beatdown_Gain", function()
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	local n = MODE.BDActive() and zb.ROUND_STATE == 1 and lp:Alive() and lp:GetNWInt("bd_streak", 0) or 0
	if had and n > had then
		local new = {}
		for _, P in ipairs(MODE.BD_POWERS) do if P.cost <= n and P.cost > had then new[#new + 1] = P end end
		local fresh = #new > 0
		if not fresh then for _, P in ipairs(MODE.BD_POWERS) do if P.cost <= n then new[#new + 1] = P end end end
		S.gain = { at = RealTime() + (S.spat and 2.2 or 0.5), list = new, fresh = fresh, n = n, seed = math.random(99) }
	elseif n < (had or 0) then S.gain = nil end
	had = n
end)

function S.DrawGain(w, h)
	local g = S.gain
	if not g then return end
	local t = RealTime() - g.at
	if t < 0 then return end
	if t > GAIN or W.open then S.gain = nil return end
	if not g.heard then g.heard = true MODE.BeatSound("slam", 128, 0.4) end
	local team = hg.BeatdownTeam(LocalPlayer())
	local c, ink = S.Paint(team), S.InkOn(team, 255)
	local come, go = K.Back(t / 0.24), K.InOut((t - GAIN + 0.3) / 0.3)
	local n = #g.list
	local names = {}
	for i, P in ipairs(g.list) do names[i] = T(P.name) end
	local say = g.fresh and n <= 2 and table.concat(names, ", ") or g.n .. " " .. (g.n == 1 and T("kill to spend") or T("kills to spend"))
	say = K.Fit(say, "BD_Sub", U(420))
	local tall, icon, gap = U(58), U(46), U(50)
	local wide = U(24) + n * gap + U(10) + K.TextW(say, "BD_Sub") + U(30)
	local x, y = w / 2 - wide / 2, h - U(40) - tall + (1 - come + go) * U(150)
	K.Tilt(nil, w / 2, y + tall / 2, -1, 1)
	K.Stroke(x - U(8) + U(4), y + U(5), wide * 1.1, tall, 1, 8, 7, 6, 190)
	K.Stroke(x - U(8), y, wide * 1.1, tall, 1, c.r, c.g, c.b, 255)
	for i, P in ipairs(g.list) do
		local k = K.Back((t - 0.12 - i * 0.05) / 0.2)
		if t > 0.12 + i * 0.05 then S.PowerIcon(P.id, x + U(24) + (i - 0.5) * gap, y + tall / 2, icon * k, ink.r, ink.g, ink.b, 255, sin(RealTime() * 7 + i) * 3) end
	end
	draw.SimpleText(K.Say("bd_gain" .. g.seed, say, 0.1, 0.35), "BD_Sub", x + U(34) + n * gap, y + tall / 2, ink, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	local head = T("Power up")
	K.Stroke(x + U(6), y - U(20), K.TextW(head, "BD_Tiny") + U(40), U(30), 1, 238, 230, 212, 250)
	draw.SimpleText(head, "BD_Tiny", x + U(22), y - U(6), Color(150, 22, 16), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	K.TiltEnd()
end

-- what is still going on, over the meter. Returns how high it got
function S.DrawLasting(x, y)
	local lp = LocalPlayer()
	for _, P in ipairs(MODE.BD_POWERS) do
		local left = P.secs and P.id ~= "fury" and hg.BeatdownHas(lp, P.id) or 0
		if left > 0 then
			local k = clamp(left / P.secs, 0, 1)
			local late = left < 3 and 0.5 + 0.5 * sin(RealTime() * 14) or 1
			K.Stroke(x - U(10), y - U(46), U(236), U(46), 1, 14, 12, 11, 225)
			K.Stroke(x + U(40), y - U(17), U(170), U(11), 1, 60, 54, 50, 255)
			K.Stroke(x + U(40), y - U(17), U(170), U(11), k, 238, 230, 212, 255 * late)
			S.PowerIcon(P.id, x + U(16), y - U(23), U(38), 246, 240, 226, 255 * late)
			draw.SimpleText(T(P.name), "BD_Tiny", x + U(42), y - U(29), Color(246, 240, 226), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			y = y - U(52)
		end
	end
	return y
end

-- speed at the edges of the picture while you run faster than you can
function S.DrawRush(w, h)
	local lp = LocalPlayer()
	if hg.BeatdownHas(lp, "rush") <= 0 then return end
	local v = clamp((lp:GetVelocity():Length2D() - 190) / 200, 0, 1)
	if v > 0.05 then S.Rays(w / 2, h / 2, h * 0.72, w, 26, math.floor(RealTime() * 14), 0.012, 250, 244, 232, 74 * v) end
end

---------------------------------------------------------------------------
-- the two seen from outside
---------------------------------------------------------------------------
local BOX = Vector(5, 5, 5)
local function Free(from, to)
	local tr = util.TraceHull({ start = from, endpos = to, mins = -BOX, maxs = BOX, mask = MASK_SOLID_BRUSHONLY })
	return tr.StartSolid and from or tr.HitPos
end
local function Path(list, t)
	for i = 1, #list - 1 do
		if t < list[i + 1][1] then
			local a, b, v = list[i], list[i + 1], {}
			local k = Ease((t - a[1]) / (b[1] - a[1]))
			for j = 2, #a do v[j] = Lerp(k, a[j], b[j]) end
			return v
		end
	end
	return list[#list]
end
-- time, how far round (deg), distance, height, looks at (over the middle of the body), zoom
local SHOTS = {
	bubble = { { 0, 24, 84, -6, 8, 62 }, { 0.5, 14, 92, -18, 22, 60 }, { 0.95, -8, 118, -24, 24, 62 }, { 1.7, -60, 150, -14, 2, 60 }, { 3.9, -205, 138, 20, 0, 56 }, { 4.55, -238, 120, 4, 2, 62 }, { 4.7, -240, 150, 4, 0, 72 }, { 5.3, -200, 110, 16, 6, 74 } },
	slam = { { 0, 158, 96, 14, 6, 70 }, { 0.5, 152, 112, -10, 14, 72 }, { 0.95, 140, 150, 2, 4, 74 }, { 1.3, 132, 150, 34, -10, 78 }, { 2.3, 158, 120, 30, 0, 74 } },
}
S.SHOTS = SHOTS
function S.PowerShot(P)
	local list = SHOTS[P.id]
	if not list or not hg.ShotCamera then return end
	local way = math.random(2) == 1 and 1 or -1
	local at, yaw
	hg.ShotCamera(P.id == "slam" and 2.05 or P.len, function(p, view, t)
		local v = Path(list, t)
		local mid = p:WorldSpaceCenter()
		at = at and LerpVector(1 - exp(-min(RealFrameTime(), 0.1) * 11), at, mid) or mid
		yaw = yaw or p:EyeAngles().y
		local dir = Angle(0, yaw + v[2] * way, 0):Forward()
		local pos = Free(at, at + dir * v[3] + UP * v[4])
		local shake = 0
		if P.id == "slam" then
			local down = p:GetNWFloat("bd_landed", 0)
			if down > 0 then shake = 5 * max(0, 1 - (CurTime() - down) / 0.45) end
		else shake = 1.6 * max(0, 1 - math.abs(t - 4.62) / 0.16) end
		view.origin = pos + VectorRand() * shake
		view.angles = (at + UP * v[5] - pos):Angle()
		view.angles.r = sin(t * 1.1) * 2 * way
		view.fov = v[6]
	end)
end

---------------------------------------------------------------------------
-- the bubble. The picture behind it bent at the rim, a film of colours that never
-- stands still, and the light of a window on it
---------------------------------------------------------------------------
local BENT = CreateMaterial("bd_bubble_bent2", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$translucent"] = "1", ["$vertexalpha"] = "1", ["$vertexcolor"] = "1", ["$nocull"] = "1" })
local RIM, SHINE, RING = Material(DIR .. "bubble_rim.png", "smooth mips"), Material(DIR .. "bubble_shine.png", "smooth"), Material(DIR .. "ring.png", "smooth mips")
local GLOW = Material("sprites/light_glow02_add")
local SEG, RINGS = 30, { 0, 0.5, 0.72, 0.84, 0.92, 0.97, 1 }

local lastCopy
local function Lens(at, eye, rad, seed, alpha)
	if rad > 8 and lastCopy ~= FrameNumber() then lastCopy = FrameNumber() render.UpdateScreenEffectTexture() end
	local n = (eye - at):GetNormalized()
	local a = n:Angle()
	local r, u = a:Right(), a:Up()
	local now = CurTime()
	-- it wobbles like something that has no bones
	local function Edge(an) return 1 + 0.022 * sin(an * 2 + now * 3.1 + seed) + 0.016 * sin(an * 3 - now * 4.3 + seed * 2) end
	if rad > 8 then
		local w, h = ScrW(), ScrH()
		local mid = at:ToScreen()
		if mid.visible then
			render.SetMaterial(BENT)
			local pts = {}
			for j, q0 in ipairs(RINGS) do
				pts[j] = {}
				-- (strong at the rim, nothing in the middle)
				local bend = 1 - 0.34 * q0 ^ 7 - 0.02
				for i = 0, SEG do
					local an = i / SEG * pi * 2
					local d = rad * q0 * Edge(an)
					local pos = at + r * (cos(an) * d) + u * (sin(an) * d)
					local s = pos:ToScreen()
					pts[j][i] = { pos, clamp((mid.x + (s.x - mid.x) * bend) / w, 0, 1), clamp((mid.y + (s.y - mid.y) * bend) / h, 0, 1), q0 }
				end
			end
			mesh.Begin(MATERIAL_QUADS, (#RINGS - 1) * SEG)
			for j = 1, #RINGS - 1 do
				for i = 0, SEG - 1 do
					for _, p in ipairs({ pts[j][i], pts[j + 1][i], pts[j + 1][i + 1], pts[j][i + 1] }) do
						mesh.Position(p[1]) mesh.TexCoord(0, p[2], p[3]) mesh.Color(255, 255, 255, 255 * alpha * (p[4] >= 1 and 0.4 or 1)) mesh.AdvanceVertex()
					end
				end
			end
			mesh.End()
		end
	end
	local sx, sy = rad * 2 * Edge(0), rad * 2 * Edge(pi / 2)
	render.SetMaterial(RIM)
	render.DrawQuadEasy(at + n, n, sx, sy, Color(255, 255, 255, 235 * alpha), 180 + 14 * sin(now * 0.7 + seed))
	render.DrawQuadEasy(at + n * 1.2, n, sx * 0.985, sy * 0.985, Color(255, 235, 250, 120 * alpha), now * 23 % 360)
	render.SetMaterial(SHINE)
	render.DrawQuadEasy(at + n * 1.5, n, sx * (1 + 0.01 * sin(now * 5)), sy, Color(255, 255, 255, 220 * alpha), 180 + 3 * sin(now * 1.1))
end

local function HandAt(e, side)
	local b = e:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	local m = b and e:GetBoneMatrix(b)
	return m and m:GetTranslation() + m:GetForward() * 4
end

S.Lens, S.HandAt = Lens, HandAt
-- where the ball is and how big: out of the hand, up, and then down over them
local LEAVES, OVER, POPS = 0.48, 0.96, 4.55
local function Ball(p, e, t)
	if t < LEAVES or t > POPS then return end
	local body = p:WorldSpaceCenter() + UP * 2
	local grow = clamp((t - LEAVES) / 0.4, 0, 1)
	local hand = HandAt(e, "R") or body + UP * 48
	local ball = hand + UP * (6 + 13 * K.Out(grow))
	if t < OVER then return ball, 3 + 9 * K.Back(grow) end
	local k = clamp((t - OVER) / 0.34, 0, 1)
	-- (past its size, and back)
	local big = 50 * K.Back(k) + 2.4 * sin((t - OVER) * 11) * exp(-(t - OVER) * 2.2)
	-- it swells with what goes into them at the end
	local last = clamp((t - 4.2) / 0.35, 0, 1)
	return LerpVector(Ease(k), ball, body), Lerp(Ease(k * 1.6), 12, big) + 5 * last * last + last * rand(-0.6, 0.6)
end

local rings = {}
local function RingAt(at, size, len, c, n) rings[#rings + 1] = { at = Vector(at), size = size, len = len, c = c, n = n or UP, t = CurTime(), rot = rand(0, 360) } end

local IRON = CreateMaterial("bd_iron_skin2", "VertexLitGeneric", { ["$basetexture"] = "vgui/black", ["$envmap"] = "env_cubemap", ["$envmaptint"] = "[0.75 0.78 0.85]", ["$additive"] = "1", ["$model"] = "1", ["$nofog"] = "1" })

hook.Add("PostDrawTranslucentRenderables", "Beatdown_Power", function(depth, sky)
	if sky or depth or not MODE.BDActive() then return end
	local now, eye, lp = CurTime(), EyePos(), LocalPlayer()
	for i = #rings, 1, -1 do
		local o = rings[i]
		local k = (now - o.t) / o.len
		if k >= 1 then table.remove(rings, i)
		else
			local s = o.size * 2 * K.Out(k)
			render.SetMaterial(RING)
			render.DrawQuadEasy(o.at + o.n * 1.5, o.n, s, s, Color(o.c.r, o.c.g, o.c.b, 255 * (1 - k) ^ 1.4), o.rot)
			if o.n == UP then render.DrawQuadEasy(o.at + o.n * 1.5, -o.n, s, s, Color(o.c.r, o.c.g, o.c.b, 255 * (1 - k) ^ 1.4), o.rot) end
		end
	end
	for _, p in player.Iterator() do
		if p:Alive() and p:GetPos():DistToSqr(eye) < 3000 * 3000 then
			local _, t, P = hg.BeatdownPower(p)
			local e = hg.GetCurrentCharacter(p)
			if IsValid(e) then
				-- iron: the light of the room on the skin
				local iron = hg.BeatdownHas(p, "iron")
				if iron > 0 and not p:IsDormant() and (p ~= lp or p:ShouldDrawLocalPlayer()) then
					local a = min(iron / 0.8, 1) * (0.62 + 0.2 * sin(now * 4))
					render.MaterialOverride(IRON)
					render.SetBlend(a)
					render.SetColorModulation(a, a, a)
					e:DrawModel()
					render.SetColorModulation(1, 1, 1)
					render.SetBlend(1)
					render.MaterialOverride()
				end
				if P and P.id == "bubble" then
					local at, rad = Ball(p, e, t)
					if at then
						local shown = clamp((t - LEAVES) / 0.08, 0, 1)
						if t < OVER + 0.2 then
							render.SetMaterial(GLOW)
							local g = 70 * shown * (1 - clamp((t - OVER) / 0.2, 0, 1))
							render.DrawSprite(at, g, g, Color(190, 225, 255, 150))
						end
						Lens(at, eye, rad, p:EntIndex() * 1.7, shown)
						p.bdBubble = { at, rad }
						-- little ones get loose from it
						if (p.bdDrip or 0) < now and t > 1.2 then
							p.bdDrip = now + rand(0.05, 0.16)
							local em = ParticleEmitter(at)
							if em then
								local d = VectorRand():GetNormalized()
								local b = em:Add("effects/bubble", at + d * rad * 0.98)
								if b then
									b:SetVelocity(d * 9 + UP * rand(8, 26)) b:SetDieTime(rand(0.7, 1.6))
									b:SetStartAlpha(210) b:SetEndAlpha(0)
									local s = rand(0.6, 2) b:SetStartSize(s * 0.4) b:SetEndSize(s)
									b:SetAirResistance(30)
								end
								em:Finish()
							end
						end
					end
				elseif P and P.id == "slam" and p:GetNWFloat("bd_landed", 0) <= 0 and t > 0.85 then
					-- the air tears off the fists
					local h = HandAt(e, "R")
					if h then
						render.SetMaterial(GLOW)
						local c = S.Paint(hg.BeatdownTeam(p))
						local g = 34 + 26 * clamp((t - 0.85) / 0.4, 0, 1)
						render.DrawSprite(h, g, g, Color(c.r, c.g, c.b, 190))
					end
				end
			end
		end
	end
end)

---------------------------------------------------------------------------
-- what the server says about it. 1 rush  2 war cry  3 landed  4 iron  5 burst  6 the ball
---------------------------------------------------------------------------
local function Puff(at, n, fast, c, size, a)
	local em = ParticleEmitter(at)
	if not em then return end
	for i = 1, n do
		local an = i / n * pi * 2
		local out = Vector(cos(an), sin(an), 0)
		local p = em:Add(("particle/smokesprites_00%02d"):format(math.random(16)), at + out * 8 + UP * 3)
		if p then
			p:SetVelocity(out * fast * rand(0.8, 1.15) + UP * rand(4, 40))
			p:SetDieTime(rand(0.5, 1)) p:SetStartAlpha(a) p:SetEndAlpha(0)
			p:SetStartSize(size * 0.3) p:SetEndSize(size * rand(0.8, 1.3))
			p:SetRoll(rand(0, 360)) p:SetRollDelta(rand(-2, 2)) p:SetAirResistance(260)
			p:SetColor(c.r, c.g, c.b)
		end
	end
	em:Finish()
end
local DUST = Color(150, 138, 122)

S.Puff, S.RingAt, S.Free = Puff, RingAt, Free
net.Receive("bd_power", function()
	local ply, what, at = net.ReadEntity(), net.ReadUInt(3), net.ReadVector()
	if not IsValid(ply) then return end
	local own = ply == LocalPlayer()
	local c = S.Paint(hg.BeatdownTeam(ply))
	if what == 1 then
		ply:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 72, 62, 1)
		ply:EmitSound("physics/body/body_medium_impact_hard5.wav", 66, 150, 0.6)
		Puff(at, 14, 190, DUST, 26, 90)
		if own then hg.PlayImpactFrames(0.14, VectorRand()) end
	elseif what == 2 then
		RingAt(at, 420, 0.75, c)
		Puff(at, 26, 420, c, 40, 130)
		if hg.BeatdownTeam(ply) == hg.BeatdownTeam(LocalPlayer()) then S.Tint(c, 0.4, 1.2) end
	elseif what == 3 then
		sound.Play("physics/concrete/boulder_impact_hard" .. math.random(1, 4) .. ".wav", at, 95, 74, 1)
		sound.Play("ambient/explosions/explode_" .. math.random(7, 9) .. ".wav", at, 90, 118, 0.7)
		RingAt(at, 330, 0.5, Color(236, 226, 206))
		RingAt(at, 230, 0.7, c)
		Puff(at, 34, 520, DUST, 62, 170)
		local fx = EffectData()
		fx:SetOrigin(at)
		util.Effect("hg_supply_land", fx)
		local f = Angle(0, ply:EyeAngles().y, 0)
		for i = -1, 1 do local d = at + f:Forward() * (18 + 4 * math.abs(i)) + f:Right() * i * 13 util.Decal("Impact.Concrete", d + UP * 10, d - UP * 14, ply) end
		util.Decal("Scorch", at + f:Forward() * 16 + UP * 10, at + f:Forward() * 16 - UP * 14, ply)
	elseif what == 4 then
		ply:EmitSound("physics/metal/metal_solid_impact_hard" .. math.random(4, 5) .. ".wav", 80, 84, 1)
		local e = hg.GetCurrentCharacter(ply)
		local h = IsValid(e) and (HandAt(e, "R") or e:WorldSpaceCenter()) or at
		local fx = EffectData()
		fx:SetOrigin(h) fx:SetNormal(UP) fx:SetMagnitude(3) fx:SetScale(1) fx:SetRadius(4)
		util.Effect("Sparks", fx)
		if own then util.ScreenShake(EyePos(), 5, 30, 0.25, 200) end
	elseif what == 5 then
		ply:EmitSound("garrysmod/balloon_pop_cute.wav", 80, 74, 1)
		ply:EmitSound("ambient/water/water_splash" .. math.random(1, 3) .. ".wav", 72, 132, 0.7)
		local rad = ply.bdBubble and ply.bdBubble[2] or 50
		RingAt(at, rad * 1.7, 0.24, Color(225, 240, 255), (EyePos() - at):GetNormalized())
		-- the skin of it tears into drops where it was
		local em = ParticleEmitter(at)
		if em then
			for i = 1, 90 do
				local d = VectorRand():GetNormalized()
				local p = em:Add(i % 3 == 0 and "effects/bubble" or "effects/splash2", at + d * rad)
				if p then
					p:SetVelocity(d * rand(40, 170) + UP * rand(-10, 50)) p:SetDieTime(rand(0.25, 0.8))
					p:SetStartAlpha(220) p:SetEndAlpha(0)
					local s = rand(0.7, 2.6) p:SetStartSize(s) p:SetEndSize(s * 0.4)
					p:SetGravity(Vector(0, 0, -380)) p:SetAirResistance(90)
					p:SetColor(math.random(190, 255), math.random(205, 255), 255)
				end
			end
			em:Finish()
		end
		if own then S.Tint(Color(150, 210, 255), 0.4, 0.8) end
	elseif what == 6 then
		ply:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 66, 118, 0.6)
		timer.Simple(0.46, function()
			if not IsValid(ply) or not ply:Alive() then return end
			ply:EmitSound("ambient/water/water_splash" .. math.random(1, 3) .. ".wav", 68, 84, 0.45)
			ply:EmitSound("physics/surfaces/underwater_impact_bullet" .. math.random(1, 3) .. ".wav", 72, 62, 0.8)
		end)
	end
end)

-- the rush kicks up what lies on the floor
local nextDust = 0
hook.Add("Think", "Beatdown_Rush", function()
	if RealTime() < nextDust then return end
	nextDust = RealTime() + 0.06
	if not MODE.BDActive() then return end
	for _, p in player.Iterator() do
		if p:Alive() and hg.BeatdownHas(p, "rush") > 0 and p:OnGround() and p:GetVelocity():Length2DSqr() > 170 * 170 and p:GetPos():DistToSqr(EyePos()) < 1800 * 1800 then
			local em = ParticleEmitter(p:GetPos())
			if em then
				local q0 = em:Add(("particle/smokesprites_00%02d"):format(math.random(16)), p:GetPos() + UP * 3 + VectorRand() * 5)
				if q0 then
					q0:SetVelocity(p:GetVelocity() * -0.16 + UP * rand(6, 22)) q0:SetDieTime(rand(0.35, 0.7))
					q0:SetStartAlpha(110) q0:SetEndAlpha(0) q0:SetStartSize(4) q0:SetEndSize(rand(14, 26))
					q0:SetRoll(rand(0, 360)) q0:SetColor(DUST.r, DUST.g, DUST.b)
				end
				em:Finish()
			end
		end
	end
end)

---------------------------------------------------------------------------
-- a song for whoever is only watching
---------------------------------------------------------------------------
-- (Overdrive runs on the same engine and has it too.) The dead, and whoever came too late to be on
-- a team. Played the way the round's own music is: that one works for everybody
local SONG = "sound/fractured/music/bd_spectate.mp3"
local function Watching(lp)
	if not IsValid(lp) or not MODE.BDActive() or zb.ROUND_STATE ~= 1 then return false end
	if S.intro and S.intro < 9 then return false end
	if hg.BeatdownTeam(lp) <= 0 then return true end
	return not lp:Alive() and (not S.died or RealTime() - S.died.at > 2.6)
end
local function StopSong() if S.song and IsValid(S.song.ch) then S.song.ch:Stop() end S.song = nil end
hook.Add("Think", "Beatdown_SpectSong", function()
	local on, now = Watching(LocalPlayer()), RealTime()
	local s = S.song
	if on then
		if hg.RoundMusic then hg.RoundMusic.Duck(0, 0.4) end
		if not s and (S.songNext or 0) < now then
			S.songNext = now + 5
			s = { k = 0, at = now }
			S.song = s
			sound.PlayFile(SONG, "noplay", function(ch, code, err)
				if not IsValid(ch) then
					print("[beatdown] " .. SONG .. ": " .. tostring(err or code))
					if S.song == s then S.song = nil end
					S.songNext = RealTime() + 30
					return
				end
				if S.song ~= s then ch:Stop() return end
				s.ch = ch
				ch:SetVolume(0)
				ch:EnableLooping(true)
				ch:Play()
			end)
		end
	end
	if not s then return end
	if not IsValid(s.ch) then
		-- (gone, or never came: once more)
		if s.ch or not on or now - s.at > 15 then S.song = nil end
		return
	end
	s.k = math.Approach(s.k, on and 1 or 0, RealFrameTime() / (on and 1.4 or 0.9))
	if s.k <= 0 and not on then StopSong() return end
	local slider = GetConVar("snd_musicvolume")
	s.ch:SetVolume(clamp(0.5 * s.k * (slider and slider:GetFloat() or 1), 0, 1))
	if on and s.ch:GetState() == GMOD_CHANNEL_STOPPED then s.ch:Play() end
end)