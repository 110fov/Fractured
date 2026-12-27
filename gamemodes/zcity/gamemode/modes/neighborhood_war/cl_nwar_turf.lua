local MODE = MODE
local K = hg.Kit
local U = K.U
local INK, PixelText = MODE.INK, MODE.PixelText
local GREY = Color(196, 193, 186)
local LETTER = { "A", "B", "C" }
local clamp, min, max, sin, cos, pi = math.Clamp, math.min, math.max, math.sin, math.cos, math.pi

local function Playing()
	local r = CurrentRound and CurrentRound()
	return r and r.name == "nwar"
end
local function Name(ply)
	if not IsValid(ply) then return "" end
	local name = ply.GetPlayerName and ply:GetPlayerName()
	return isstring(name) and name ~= "" and name or ply:Name()
end

---------------------------------------------------------------------------
-- the wall behind the menus: old grey brick at night, one lamp above it. Painted
-- into a texture once per screen size, so it costs one picture
---------------------------------------------------------------------------
local wall, wallKey
function MODE.Wall(w, h, a)
	local key = w .. "x" .. h
	if wallKey ~= key then
		wallKey = key
		local rt = GetRenderTarget("frac_nwar_wall_" .. key, w, h)
		local rnd = function(n) return util.SharedRandom("nwarwall", 0, 1, n) end
		render.PushRenderTarget(rt)
		cam.Start2D()
		render.Clear(14, 14, 15, 255, true, true)
		local bh = math.ceil(h / 26)
		local bw = math.floor(bh * 2.55)
		local gap = max(math.floor(bh * 0.09), 2)
		local n = 0
		for row = 0, 27 do
			for col = -1, math.ceil(w / bw) do
				n = n + 1
				local x, y = col * bw + (row % 2) * math.floor(bw / 2), row * bh
				local v = 50 + 17 * rnd(n) - (rnd(n + 5000) > 0.93 and 20 or 0)
				local cool = 1 + 3 * rnd(n + 9000)
				surface.SetDrawColor(v, v, v + cool, 255)
				surface.DrawRect(x + gap / 2, y + gap / 2, bw - gap, bh - gap)
				surface.SetDrawColor(255, 255, 255, 10 + 10 * rnd(n + 700))
				surface.DrawRect(x + gap / 2, y + gap / 2, bw - gap, max(1, gap / 2))
				surface.SetDrawColor(0, 0, 0, 90)
				surface.DrawRect(x + gap / 2, y + bh - gap, bw - gap, max(1, gap / 2))
				-- a chipped one now and then
				if rnd(n + 1300) > 0.9 then
					surface.SetDrawColor(18, 18, 19, 200)
					surface.DrawRect(x + (bw - gap) * rnd(n + 31), y + gap / 2, bw * 0.16, bh * (0.2 + 0.4 * rnd(n + 77)))
				end
			end
		end
		-- the years on it: water that ran down, soot from below, old paint somebody rolled over
		for i = 1, 26 do
			local x = w * rnd(i * 13)
			K.Grad("u", x, 0, U(10 + 60 * rnd(i * 7)), h * (0.25 + 0.6 * rnd(i * 3)), 0, 0, 0, 60 + 70 * rnd(i))
		end
		for i = 1, 7 do
			K.Stroke(w * (rnd(i * 91) - 0.15), h * rnd(i * 57), w * (0.2 + 0.25 * rnd(i * 5)), h * (0.05 + 0.08 * rnd(i * 23)), 1, 62, 62, 65, 46)
		end
		for i = 1, 12 do K.Glow(w * rnd(i * 41), h * rnd(i * 17), w * 0.14, h * 0.16, 0, 0, 0, 90) end
		K.Grad("d", 0, h * 0.55, w, h * 0.45, 0, 0, 0, 215)
		cam.End2D()
		render.PopRenderTarget()
		wall = CreateMaterial("frac_nwar_wall_" .. key, "UnlitGeneric", { ["$basetexture"] = rt:GetName(), ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$ignorez"] = 1 })
		wall:SetTexture("$basetexture", rt)
	end
	surface.SetDrawColor(0, 0, 0, 255 * min(a * 2, 1))
	surface.DrawRect(0, 0, w, h)
	surface.SetMaterial(wall)
	surface.SetDrawColor(255, 255, 255, 255 * a)
	surface.DrawTexturedRect(0, 0, w, h)
	-- the lamp: never quite steady
	local t = RealTime()
	local on = 0.94 + 0.06 * sin(t * 2.3) * sin(t * 5.1)
	if util.SharedRandom("nwarlamp", 0, 1, math.floor(t * 14)) > 0.985 then on = on * 0.6 end
	K.Glow(w / 2, h * -0.05, w * 0.55, h * 0.95, 255, 236, 200, 34 * on * a)
	K.Tunnel(w / 2, h * 0.45, w * 0.34, w * 0.42, 205 * a, w, h)
end

---------------------------------------------------------------------------
-- the corners
---------------------------------------------------------------------------
local function Corner(i)
	return GetGlobalVector("NWar_CPos" .. i, vector_origin), GetGlobalInt("NWar_CO" .. i, 3), GetGlobalInt("NWar_CT" .. i, 3),
		GetGlobalFloat("NWar_CK" .. i, 0), GetGlobalBool("NWar_CF" .. i, false)
end

-- a sprayed ring: rough on both sides, thinner here and there
local SEG = 60
local ring = {}
for i = 0, SEG do
	local a = i / SEG * pi * 2
	local j = function(n) return util.SharedRandom("nwarring", -1, 1, n + (i % SEG)) end
	ring[i] = { cos(a), sin(a), 5 * j(0), 5 * j(500), 0.72 + 0.28 * j(900) }
end
local quad = { { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 } }
local function Ring(r, wide, from, to, c, al)
	draw.NoTexture()
	for i = math.floor(from * SEG), math.ceil(to * SEG) - 1 do
		local p, q = ring[i], ring[i + 1]
		local r1, r2, r3, r4 = r + p[3], r - wide + p[4], r - wide + q[4], r + q[3]
		quad[1].x, quad[1].y = p[1] * r2, p[2] * r2
		quad[2].x, quad[2].y = p[1] * r1, p[2] * r1
		quad[3].x, quad[3].y = q[1] * r4, q[2] * r4
		quad[4].x, quad[4].y = q[1] * r3, q[2] * r3
		surface.SetDrawColor(c.r, c.g, c.b, al * p[5])
		surface.DrawPoly(quad)
	end
end

local FLAME = {}
for i = 1, 5 do FLAME[i] = Material("sprites/flamelet" .. i) end
local spot = {}
hook.Add("PostDrawTranslucentRenderables", "nwar_turf", function(depth, sky, sky3d)
	if depth or sky or sky3d or not Playing() then return end
	local eye = EyePos()
	for i = 1, GetGlobalInt("NWar_Corners", 0) do
		local pos, owner, by, k, fight = Corner(i)
		local d = eye:DistToSqr(pos)
		if d < 3000 * 3000 then
			local c = INK[owner] or GREY
			local fade = clamp((3000 - math.sqrt(d)) / 600, 0, 1)
			local size = (MODE.TurfSize or 170) / 0.5
			cam.Start3D2D(pos + Vector(0, 0, 1.2), Angle(0, i * 90, 0), 0.5)
			Ring(size, 20, 0, 1, c, (owner < 3 and 210 or 120) * fade)
			if k > 0 and INK[by] then
				local blink = fight and 0.45 + 0.55 * math.abs(sin(RealTime() * 6)) or 1
				Ring(size - 30, 26, 0, k, INK[by], 235 * fade * blink)
			end
			PixelText(LETTER[i], 0, -84, 24, c, 1, (owner < 3 and 150 or 90) * fade)
			cam.End3D2D()

			-- the fire in the barrel
			local bar = GetGlobalVector("NWar_CBar" .. i, vector_origin)
			if d < 1700 * 1700 and bar ~= vector_origin then
				local t = CurTime()
				for n = 1, 4 do
					local m = FLAME[(math.floor(t * 11 + n * 1.7) % 5) + 1]
					render.SetMaterial(m)
					local s = 20 + 5 * sin(t * (7 + n) + n)
					local o = Vector(sin(n * 2.1 + t * 2) * 5, cos(n * 1.7 + t * 1.6) * 5, 48 + 3 * n)
					render.DrawSprite(bar + o, s, s * 1.5, Color(255, 205, 150, 215))
				end
				if d < 1000 * 1000 then
					local l = DynamicLight(91000 + i)
					if l then
						l.pos = bar + Vector(0, 0, 62)
						l.r, l.g, l.b = 255, 140, 60
						l.brightness = 1.6 + 0.35 * sin(t * 13) * sin(t * 7.3)
						l.size, l.decay, l.dietime = 330, 900, t + 0.2
					end
				end
			end
		end
	end
end)

-- a small square with its letter: whose it is, and what is happening to it
local function Square(i, x, y, s)
	local _, owner, by, k, fight = Corner(i)
	local c = INK[owner]
	surface.SetDrawColor(8, 8, 9, 225)
	surface.DrawRect(x, y, s, s)
	if c then
		surface.SetDrawColor(c.r * 0.55, c.g * 0.55, c.b * 0.55, 235)
		surface.DrawRect(x + 2, y + 2, s - 4, s - 4)
	end
	if k > 0 and INK[by] then
		local b = INK[by]
		local fh = (s - 4) * k
		surface.SetDrawColor(b.r, b.g, b.b, fight and 120 + 110 * math.abs(sin(RealTime() * 6)) or 215)
		surface.DrawRect(x + 2, y + s - 2 - fh, s - 4, fh)
	end
	local p = max(2, math.floor(s / 13))
	PixelText(LETTER[i], x + s / 2 + p * 0.1, y + s / 2 - p * 3.5, p, c and color_white or GREY, 1)
end

function MODE.DrawCorners(cx, y)
	local n = GetGlobalInt("NWar_Corners", 0)
	local s, gap = U(38), U(14)
	local x = cx - (n * s + (n - 1) * gap) / 2
	for i = 1, n do Square(i, math.floor(x + (i - 1) * (s + gap)), y, s) end
	return n > 0 and s or 0
end

-- where they are, and the one you are standing on
local up = Vector(0, 0, 96)
function MODE.DrawTurf(ply, sw, sh)
	local eye, me = ply:EyePos(), ply:Team()
	for i = 1, GetGlobalInt("NWar_Corners", 0) do
		local pos, owner, by, k, fight = Corner(i)
		local d = eye:Distance(pos)
		local p = (pos + up):ToScreen()
		if p.visible and d > 260 then
			local a = 210
			-- (out of the way when it is right where they are aiming)
			local off = math.sqrt((p.x - sw / 2) ^ 2 + (p.y - sh / 2) ^ 2)
			a = a * clamp((off - U(40)) / U(90), 0.18, 1)
			local s = U(30)
			surface.SetAlphaMultiplier(a / 255)
			Square(i, math.floor(p.x - s / 2), math.floor(p.y - s / 2), s)
			K.Text(math.Round(d * 0.01905) .. " m", "NWar_Info", p.x, p.y + s * 0.95, GREY, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			surface.SetAlphaMultiplier(1)
		elseif d <= 260 then
			local flat = Vector(eye.x - pos.x, eye.y - pos.y, 0):Length()
			if flat < (MODE.TurfSize or 170) then
				local text, c = "HOLDING " .. LETTER[i], INK[me] or GREY
				if fight then text = "FIGHT FOR " .. LETTER[i]
				elseif owner ~= me then text = by == me and "TAKING " .. LETTER[i] or "CLEARING " .. LETTER[i] c = INK[by] or c
				elseif k > 0 then text = "TAKING IT BACK" end
				local w, y = U(330), sh * 0.7
				PixelText(text, sw / 2, y, max(2, U(4)), fight and color_white or c, 1)
				if owner ~= me or k > 0 then
					surface.SetDrawColor(0, 0, 0, 200)
					surface.DrawRect(sw / 2 - w / 2 - 2, y + U(40) - 2, w + 4, U(10) + 4)
					surface.SetDrawColor(c.r, c.g, c.b, 255)
					surface.DrawRect(sw / 2 - w / 2, y + U(40), w * k, U(10))
				end
			end
		end
	end
	local crate = GetGlobalVector("NWar_Crate" .. me, vector_origin)
	if crate ~= vector_origin then
		local d = eye:Distance(crate)
		local p = (crate + Vector(0, 0, 46)):ToScreen()
		if p.visible and d < 900 and d > 130 then PixelText("AMMO", p.x, p.y, 2, INK[me] or GREY, 1, 190 * clamp((900 - d) / 200, 0, 1)) end
	end
end

---------------------------------------------------------------------------
-- your own people: a mark and a name over those you can see
---------------------------------------------------------------------------
local seen, look = {}, { mask = MASK_OPAQUE }
function MODE.DrawMates(ply)
	local eye, team, now = ply:EyePos(), ply:Team(), RealTime()
	for _, p in player.Iterator() do
		if p == ply or p:Team() ~= team or not p:Alive() or p:IsDormant() then continue end
		local body = IsValid(p.FakeRagdoll) and p.FakeRagdoll or p
		local head = body:GetPos() + Vector(0, 0, body == p and (p:Crouching() and 58 or 80) or 30)
		local d = eye:Distance(head)
		if d > 1800 then continue end
		local s = seen[p]
		if not s then s = { at = 0, a = 0 } seen[p] = s end
		if now > s.at then
			s.at = now + 0.2 + math.random() * 0.1
			look.start, look.endpos, look.filter = eye, head, { ply, p, body }
			s.free = not util.TraceLine(look).Hit
		end
		s.a = K.To(s.a, s.free and 1 or 0, 8)
		if s.a < 0.03 then continue end
		local at = head:ToScreen()
		if not at.visible then continue end
		local c, a = INK[team] or GREY, 215 * s.a * clamp((1800 - d) / 400, 0, 1)
		local z = U(7)
		for n = 0, z do
			surface.SetDrawColor(c.r, c.g, c.b, a)
			surface.DrawRect(at.x - (z - n), at.y - z + n, (z - n) * 2 + 1, 1)
		end
		if d < 900 then K.Text(Name(p), "NWar_Info", at.x, at.y - U(20), ColorAlpha(c, a * clamp((900 - d) / 250, 0, 1)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
	end
end

---------------------------------------------------------------------------
-- what everybody is told, and what your own kills were worth
---------------------------------------------------------------------------
local calls, hits = {}, {}
net.Receive("nwar_call", function()
	local c = { text = net.ReadString(), t = net.ReadUInt(2), kind = net.ReadUInt(2), at = RealTime() }
	calls[#calls + 1] = c
	if #calls > 3 then table.remove(calls, 1) end
	surface.PlaySound(c.kind == 2 and "ambient/alarms/warningbell1.wav" or c.kind == 1 and "player/sprayer.wav" or "buttons/blip1.wav")
end)
net.Receive("nwar_you", function()
	local ply = net.ReadEntity()
	table.insert(hits, 1, { name = Name(ply), c = IsValid(ply) and INK[ply:Team()] or GREY, pts = net.ReadUInt(4), extra = net.ReadString(), at = RealTime() })
	if #hits > 3 then table.remove(hits) end
	surface.PlaySound("buttons/lightswitch2.wav")
end)

function MODE.DrawCalls(sw, y)
	local now = RealTime()
	for i = #calls, 1, -1 do if now - calls[i].at > 5 then table.remove(calls, i) end end
	for i, c in ipairs(calls) do
		local age = now - c.at
		local a = min(K.Out(age / 0.25), clamp((5 - age) / 0.6, 0, 1))
		local ink = INK[c.t] or Color(238, 234, 224)
		local w = K.TextW(c.text, "FracK_Large")
		K.Stroke(sw / 2 - w * 0.56 - U(30), y - U(4), w * 1.12 + U(60), U(54), K.Out(age / 0.4), 10, 10, 11, 215 * a)
		K.Text(K.Say("nwar_call" .. c.at, c.text, 0, 0.45), "FracK_Large", sw / 2, y + U(23), ColorAlpha(ink, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		y = y + U(60) * a
	end
end

function MODE.DrawHits(sw, sh)
	local now, y = RealTime(), sh * 0.585
	for i = #hits, 1, -1 do if now - hits[i].at > 2.6 then table.remove(hits, i) end end
	for _, e in ipairs(hits) do
		local age = now - e.at
		local a = min(K.Out(age / 0.15), clamp((2.6 - age) / 0.5, 0, 1))
		local pop = max(0, 1 - age / 0.22)
		local s = max(2, U(4)) + (pop > 0.4 and 1 or 0)
		PixelText("+" .. e.pts, sw / 2 - U(14), y - s * 3.5 + U(10), s, color_white, 2, 255 * a)
		K.Text(e.name, "FracK_Large", sw / 2 + U(6), y + U(10), ColorAlpha(e.c, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		y = y + U(42)
		if e.extra ~= "" then
			K.Text(e.extra, "NWar_Info", sw / 2, y - U(4), Color(214, 210, 200, 225 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			y = y + U(26)
		end
	end
end