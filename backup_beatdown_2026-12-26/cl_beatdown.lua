local MODE = MODE

-- Beatdown, what is painted on the screen: four colours of wet paint, black ink and
-- a fist stamped on everything. (Cameras and the charge: cl_beatdown_cam.lua, the
-- end: cl_beatdown_end.lua)

local K = hg and hg.Kit
if not K then return end
-- (this file is read before sh_beatdown.lua, so the colours are looked up when needed)
local U, TEAMS = K.U, setmetatable({}, { __index = function(_, n) return MODE.BD_TEAMS and MODE.BD_TEAMS[n] end })
local clamp, sin, cos, pi, floor, max, min = math.Clamp, math.sin, math.cos, math.pi, math.floor, math.max, math.min

local S = MODE.BeatUI or { feed = {}, num = {} }
MODE.BeatUI = S

K.Fonts("beatdown", function(mk)
	mk("BD_Title", 330, 400, K.HEAD)
	mk("BD_Huge", 170, 400, K.HEAD)
	mk("BD_Big", 96, 400, K.HEAD)
	mk("BD_Mid", 52, 400, K.HEAD)
	mk("BD_Sub", 36, 400, K.HEAD)
	mk("BD_Small", 27, 600)
	mk("BD_Tiny", 20, 600)
end)

-- sounds of its own go into sound/beatdown/<name>.mp3 or .wav; until then these
local STOCK = {
	slam = "physics/metal/metal_solid_impact_hard1.wav", title = "physics/concrete/boulder_impact_hard2.wav", kill = "physics/body/body_medium_break2.wav",
	teamout = "ambient/alarms/klaxon1.wav", drop = "ambient/machines/wall_ambient1.wav", spawn = "physics/cardboard/cardboard_box_break1.wav",
	count = "physics/wood/wood_plank_impact_hard1.wav", fury = "ambient/explosions/explode_4.wav", charge = "ambient/machines/thumper_startup1.wav",
	fight = "physics/metal/metal_box_break1.wav", win = "physics/concrete/boulder_impact_hard1.wav", place = "physics/wood/wood_plank_impact_hard4.wav",
}
local found = {}
function MODE.BeatSound(name, pitch, vol)
	local p = found[name]
	if p == nil then
		for _, e in ipairs({ ".mp3", ".wav", ".ogg" }) do if file.Exists("sound/beatdown/" .. name .. e, "GAME") then p = "beatdown/" .. name .. e break end end
		p = p or STOCK[name] or false
		found[name] = p
	end
	local lp = LocalPlayer()
	if p and IsValid(lp) then lp:EmitSound(p, 0, pitch or 100, vol or 0.8, CHAN_STATIC) end
end
local Snd = MODE.BeatSound

local function Paint(n) local t = TEAMS[n] return t and t.col or Color(150, 146, 138) end
-- what can be read on that paint
local function InkOn(n, a) if n == 1 then return Color(20, 16, 10, a) end return Color(246, 240, 226, a) end
S.Paint, S.InkOn = Paint, InkOn
local function T(s) return hg.LangTranslate and hg.LangTranslate(s) or s end

local FIST = Material("vgui/fractured/beatdown/fist.png", "smooth mips")
local function Fist(x, y, s, r, g, b, a, rot)
	surface.SetMaterial(FIST)
	surface.SetDrawColor(r, g, b, a)
	surface.DrawTexturedRectRotated(x, y, s, s, rot or 0)
end
S.Fist = Fist

-- ink lines running to a point, a new drawing a dozen times a second
local tri = { { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 } }
local function Rays(cx, cy, inner, far, n, frame, wide, r, g, b, a)
	draw.NoTexture()
	surface.SetDrawColor(r, g, b, a)
	for i = 1, n do
		local h1, h2, h3 = K.Hash(i, frame), K.Hash(i + 53, frame), K.Hash(i + 97, frame)
		local an = (i + h1 * 0.9) / n * pi * 2
		local l, w = inner * (0.8 + h2 * 0.7), wide * (0.3 + h3)
		tri[1].x, tri[1].y = cx + cos(an) * l, cy + sin(an) * l
		tri[2].x, tri[2].y = cx + cos(an - w) * far, cy + sin(an - w) * far
		tri[3].x, tri[3].y = cx + cos(an + w) * far, cy + sin(an + w) * far
		surface.DrawPoly(tri)
	end
end
S.Rays = Rays

-- a word thrown at the screen: big, then it is there, and shakes
local function Slam(text, font, x, y, t, col, o)
	if t <= 0 then return end
	o = o or {}
	local k = K.Out(t / 0.16)
	local shake = max(0, 1 - t / 0.35) * U(o.shake or 10)
	local sx, sy = math.Rand(-shake, shake), math.Rand(-shake, shake)
	K.Tilt(nil, x + sx, y + sy, o.tilt or -4, 1 + (1 - k) * 1.6)
	local a = (col.a or 255) * min(t / 0.05, 1)
	local d = o.deep or U(9)
	if o.ink ~= false then
		for i = 3, 1, -1 do draw.SimpleText(text, font, x + sx + d * i / 3, y + sy + d * 0.9 * i / 3, Color(12, 10, 9, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
	end
	draw.SimpleText(text, font, x + sx, y + sy, Color(col.r, col.g, col.b, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	K.TiltEnd()
end
S.Slam = Slam

-- text on a stroke of a team's paint. ax 0 left, 1 middle, 2 right. Returns its width
local function Tag(text, font, x, y, n, ax, a, k)
	local tw, th = K.TextW(text, font), draw.GetFontHeight(font)
	local w = tw + U(34)
	local bx = ax == 1 and x - w / 2 or ax == 2 and x - w or x
	local c = Paint(n)
	K.Stroke(bx - U(5) + U(3), y - th * 0.6 + U(4), w * 1.12, th * 1.2, k or 1, 8, 7, 6, a * 0.75)
	K.Stroke(bx - U(5), y - th * 0.6, w * 1.12, th * 1.2, k or 1, c.r, c.g, c.b, a)
	draw.SimpleText(text, font, bx + w / 2, y, InkOn(n, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	return w
end
S.Tag = Tag

---------------------------------------------------------------------------
-- people, as they look right now, with their fists up (the intro, the end)
---------------------------------------------------------------------------
local cast = {}
local function Fighter(ply)
	local mdl = ply:GetModel()
	if not mdl or mdl == "" or not util.IsValidModel(mdl) then return end
	local e = cast[ply]
	if IsValid(e) and e.bdModel ~= mdl then e:Remove() e = nil end
	if not IsValid(e) then
		e = ClientsideModel(mdl, RENDERGROUP_OTHER)
		if not IsValid(e) then return end
		e:SetNoDraw(true)
		e.bdModel = mdl
		cast[ply] = e
		local seq = e:LookupSequence("idle_fist")
		if not seq or seq < 0 then seq = e:LookupSequence("idle_all_01") end
		e:ResetSequence(seq)
		e:SetCycle(math.Rand(0, 1))
		e.bdRate = math.Rand(0.85, 1.15)
	end
	if RealTime() - (e.bdLook or 0) > 0.5 then
		e.bdLook = RealTime()
		e:SetSkin(ply:GetSkin() or 0)
		for i = 0, ply:GetNumBodyGroups() - 1 do e:SetBodygroup(i, ply:GetBodygroup(i)) end
		for i = 0, 31 do e:SetSubMaterial(i, ply:GetSubMaterial(i) or "") end
		local c = Paint(hg.BeatdownTeam(ply))
		local v = Vector(c.r / 255, c.g / 255, c.b / 255)
		-- (what cl_fake.lua has every entity read its colour from)
		e:SetNWVector("PlayerColor", v)
	end
	e.bdUsed = RealTime()
	return e
end
timer.Create("Beatdown_Cast", 4, 0, function()
	for p, e in pairs(cast) do if not IsValid(e) or RealTime() - (e.bdUsed or 0) > 4 then if IsValid(e) then e:Remove() end cast[p] = nil end end
end)

-- both fists up in front of the chin, the left one further out
local CLOSED = { -78, -98, -62, w = 1, tuck = 1 }
local function Guard(e, seed)
	local L, H = hg.LimpKit, hg.FracHands
	local head = e:LookupBone("ValveBiped.Bip01_Head1")
	local m = head and e:GetBoneMatrix(head)
	if not L or not H or not m then return end
	local at, f, r, up = m:GetTranslation(), e:GetForward(), e:GetRight(), Vector(0, 0, 1)
	local t = RealTime() * 2.1 + seed
	for _, side in ipairs({ "R", "L" }) do
		local s = side == "R" and 1 or -1
		local bob = sin(t + (s == 1 and 0 or 1.3)) * 0.6
		local hand = at + f * (s == 1 and 8 or 12) + r * (s * 4.4) - up * ((s == 1 and 7.6 or 6.2) - bob)
		L.PutArm(e, side, hand, H.PalmAngle(up * 0.7 + f * 0.7 - r * (s * 0.25), r * -s - f * 0.3 - up * 0.2), up * -1 + r * (s * 0.45), 1)
		H.Curl(e, side, CLOSED)
	end
end

local function DrawFighter(ply, e)
	e:DrawModel()
	local acc = ply.GetNetVar and ply:GetNetVar("Accessories")
	if not acc or not hg.Accessories or not DrawAccesories then return end
	if not istable(acc) then acc = { acc } end
	e.PredictedAccessories = acc
	for _, key in ipairs(acc) do if hg.Accessories[key] then DrawAccesories(e, e, key, hg.Accessories[key], false, true) end end
end

-- list: players, the first one stands in front. rise(i): 0..1 how far that one is up
-- o: span (height that fits), z, spread, tint (Color), light
function S.Lineup(list, x, y, w, h, o)
	if w < 2 or h < 2 or #list == 0 then return end
	local fov = 30
	local span, z = o.span or 86, o.z or 40
	local dist = span / 2 * (w / h) / math.tan(math.rad(fov / 2))
	local tint, light = o.tint or color_white, o.light or 1
	local order = {}
	for i = 1, min(#list, 9) do
		-- 1 in the middle, 2 right of it, 3 left, 4 right ... each pair further back
		local row = floor(i / 2)
		local s = i == 1 and 0 or i % 2 == 0 and 1 or -1
		order[#order + 1] = { list[i], s * (o.spread or 27) * row ^ 0.86, -20 * row - (i == 1 and 0 or 4), i, s }
	end
	cam.Start3D(Vector(dist, 0, z), Angle(0, 180, 0), fov, x, y, w, h, 4, dist + 500)
	render.SuppressEngineLighting(true)
	render.SetLightingOrigin(Vector(0, 0, z))
	render.ResetModelLighting(0.06 * light, 0.06 * light, 0.07 * light)
	render.SetModelLighting(BOX_TOP, 0.9 * light, 0.88 * light, 0.84 * light)
	render.SetModelLighting(BOX_FRONT, 0.42 * light, 0.41 * light, 0.4 * light)
	render.SetModelLighting(BOX_RIGHT, 1.15 * light, 1.1 * light, 1.02 * light)
	render.SetModelLighting(BOX_LEFT, 0.75 * light * tint.r / 255, 0.75 * light * tint.g / 255, 0.75 * light * tint.b / 255)
	for q = #order, 1, -1 do
		local d = order[q]
		local ply = d[1]
		local e = IsValid(ply) and Fighter(ply)
		if IsValid(e) then
			local up = o.rise and o.rise(d[4]) or 1
			if up > 0 then
				local i = d[4]
				e:SetPos(Vector(d[3], d[2], -(1 - up) * 95))
				e:SetAngles(Angle(0, -d[5] * 16 + (i == 1 and -14 or 0), 0))
				e:FrameAdvance(min(RealFrameTime(), 0.1) * e.bdRate)
				-- the chin down, looking at you from under the brows
				e:SetPoseParameter("head_pitch", 12)
				e:SetPoseParameter("head_yaw", d[5] * 12 + (i == 1 and 14 or 0))
				e:SetEyeTarget(Vector(dist, 0, z + 14))
				e:InvalidateBoneCache()
				e:SetupBones()
				pcall(Guard, e, i * 1.7)
				local dim = i == 1 and 1 or 0.86
				render.SetColorModulation(dim, dim, dim)
				local ok, err = pcall(DrawFighter, ply, e)
				if not ok and not S.warned then S.warned = true ErrorNoHalt("[beatdown] " .. tostring(err) .. "\n") end
			end
		end
	end
	render.SetColorModulation(1, 1, 1)
	render.SuppressEngineLighting(false)
	cam.End3D()
end

local function Mates(n)
	local t = {}
	for _, p in player.Iterator() do if hg.BeatdownTeam(p) == n then t[#t + 1] = p end end
	return t
end

---------------------------------------------------------------------------
-- the start: four colours slam in, the name goes over them, yours takes the screen
---------------------------------------------------------------------------
local INTRO, TAKE, OPEN = 10.4, 3.7, 9.3
net.Receive("bd_start", function()
	S.intro, S.hits, S.feed, S.note, S.fin, S.big = 0, {}, {}, nil, nil, nil
	S.num, S.drops, S.died = {}, {}, nil
	if zb then zb.fade = 0 end
	-- the end of the round before may still be open
	if IsValid(hg.FracRoundEndPanel) then hg.FracRoundEndPanel:Remove() end
end)
local function Once(key, fn) if not S.hits[key] then S.hits[key] = true fn() end end

-- a band of paint across the screen. pos 0..3, k how far it is in
local function Band(n, cy, h, w, k, side, a)
	local c = Paint(n)
	local x = (1 - k) * (side or 1) * w * 1.3
	K.Sheet(-U(90) + x + U(8), cy - h / 2 + U(14), w + U(180), h, 0, 0, 0, a * 0.5, n * 3, false, U(34))
	K.Sheet(-U(90) + x, cy - h / 2, w + U(180), h / 2 + 1, c.r, c.g, c.b, a, n * 3, false, U(34))
	K.Sheet(-U(90) + x, cy, w + U(180), h / 2, c.r * 0.9, c.g * 0.9, c.b * 0.9, a, n * 3 + 1, true, U(34))
	return x
end

local function DrawIntro(t, w, h)
	local mine = hg.BeatdownTeam(LocalPlayer())
	local take = K.InOut((t - TAKE) / 0.55)
	local open = clamp((t - OPEN) / (INTRO - OPEN), 0, 1)
	local frame = floor(t * 12)
	if open <= 0 then
		surface.SetDrawColor(9, 8, 8, 255)
		surface.DrawRect(0, 0, w, h)
	end
	if take < 1 then
		K.Tilt(nil, w / 2, h / 2, -5, 1.06)
		local bh = h / 4
		for i = 1, 4 do
			local at = 0.25 + (i - 1) * 0.3
			local k = K.Out((t - at) / 0.17)
			if k > 0 then
				Once("band" .. i, function() Snd("slam", 78 + i * 7, 0.7) end)
				local cy = bh * (i - 0.5)
				local mid = i == mine and Lerp(take, cy, h / 2) or cy + (i < mine and -1 or 1) * take * h
				local x = Band(i, mid, (bh + U(26)) * (i == mine and Lerp(take, 1, 5.2) or 1), w, k, i % 2 == 0 and 1 or -1, 255)
				local a = 255 * (1 - take)
				local ink = InkOn(i, a)
				for f = 0, 6 do Fist(w * (0.06 + f * 0.15) + x + (i % 2) * U(60), mid, bh * 0.92, ink.r, ink.g, ink.b, a * 0.13, i % 2 == 0 and 8 or -8) end
				draw.SimpleText(T(TEAMS[i].name), "BD_Big", (i % 2 == 0 and w * 0.9 or w * 0.1) + x, mid, ink, i % 2 == 0 and TEXT_ALIGN_RIGHT or TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
		end
		K.TiltEnd()
		-- the name
		local tt = t - 1.75
		if tt > 0 then
			Once("title", function() Snd("title", 86, 1) util.ScreenShake(EyePos(), 8, 30, 0.6, 500) end)
			local a = 255 * (1 - clamp(take * 2.4, 0, 1))
			local go = take * w * 0.4
			if tt < 0.16 then
				surface.SetDrawColor(250, 246, 236, 255)
				surface.DrawRect(0, 0, w, h)
				Rays(w / 2, h / 2, h * 0.3, w, 60, frame, 0.03, 0, 0, 0, 255)
			end
			Slam("BEAT", "BD_Title", w * 0.36 - go, h * 0.4, tt, Color(250, 245, 232, a), { deep = U(16), shake = 22, tilt = -6 })
			if tt > 0.24 then
				Once("title2", function() Snd("title", 74, 1) end)
				Slam("DOWN", "BD_Title", w * 0.63 + go, h * 0.63, tt - 0.24, Color(250, 245, 232, a), { deep = U(16), shake = 26, tilt = -6 })
			end
		end
		K.Grain(0, 0, w, h, 14)
		return
	end

	-- yours
	local c = Paint(mine)
	local go = K.InOut(open) * h * 0.72
	if open > 0 then
		-- torn in two across the middle, and you are in it
		K.Tilt(nil, w / 2, h / 2, -5, 1)
		K.Sheet(-w * 0.2, -h * 0.5 - go, w * 1.4, h, c.r, c.g, c.b, 255, 5, true, U(46))
		K.Sheet(-w * 0.2, h * 0.5 + go, w * 1.4, h, c.r * 0.92, c.g * 0.92, c.b * 0.92, 255, 9, false, U(46))
		K.TiltEnd()
		local ft = t - OPEN - 0.12
		if ft > 0 then
			Once("fight", function() Snd("fight", 92, 0.9) end)
			Slam("FIGHT", "BD_Title", w / 2, h * 0.47, ft, Color(250, 245, 232, 255 * (1 - clamp((ft - 0.62) / 0.3, 0, 1))), { deep = U(16), shake = 18 })
		end
		return
	end
	local s = t - TAKE - 0.5
	surface.SetDrawColor(c.r, c.g, c.b, 255)
	surface.DrawRect(0, 0, w, h)
	Rays(w * 0.64, h * 0.52, h * 0.34, w, 46, floor(t * 7), 0.034, c.r * 0.62, c.g * 0.62, c.b * 0.62, 255)
	K.Grad("d", 0, h * 0.55, w, h * 0.45, 0, 0, 0, 130)
	local ink = InkOn(mine, 255)
	local team = Mates(mine)
	table.sort(team, function(a, b) if (a == LocalPlayer()) ~= (b == LocalPlayer()) then return a == LocalPlayer() end return a:EntIndex() < b:EntIndex() end)
	S.Lineup(team, w * 0.28, h * 0.06, w * 0.72, h * 0.94, { tint = c, span = 76, z = 41, light = 1.45, rise = function(i) return K.Back(clamp((s - 0.15 - i * 0.12) / 0.38, 0, 1)) end })
	if s > 0.05 then
		Once("mine", function() Snd("slam", 70, 0.9) end)
		local name = string.upper(T(TEAMS[mine] and TEAMS[mine].name or ""))
		draw.SimpleText(K.Say("bd_you", T("You are"), 0, 0.35), "BD_Mid", w * 0.06, h * 0.2, ink, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		surface.SetFont("BD_Title")
		local tw = surface.GetTextSize(name)
		local big = tw > w * 0.46 and "BD_Huge" or "BD_Title"
		local bw = K.TextW(name, big)
		Slam(name, big, w * 0.06 + bw / 2, h * 0.34, s, Color(250, 245, 232), { deep = U(12), shake = 16, tilt = -4 })
	end
	local lines = { "Fists. Nothing else.", "Three lives each.", "Three kills in a row and you are furious.", "Unconscious for five seconds is dead.", "The last team standing wins." }
	for i, l in ipairs(lines) do
		local k = clamp((s - 0.7 - i * 0.26) / 0.25, 0, 1)
		if k > 0 then
			Fist(w * 0.07, h * (0.425 + i * 0.045), U(34), ink.r, ink.g, ink.b, 255 * k, -10)
			draw.SimpleText(T(l), "BD_Small", w * 0.09 + (1 - k) * U(30), h * (0.425 + i * 0.045), Color(ink.r, ink.g, ink.b, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end
	K.Grain(0, 0, w, h, 14)
end

---------------------------------------------------------------------------
-- on top: the four, how many lives they have between them, and the clock
---------------------------------------------------------------------------
local function DrawTeams(w, h)
	local mine = hg.BeatdownTeam(LocalPlayer())
	local bw, bh, gap = U(196), U(58), U(14)
	local mid = U(150)
	local y = U(24)
	local now = RealTime()
	for i = 1, 4 do
		local people, lives, n = Mates(i), 0, 0
		for _, p in ipairs(people) do
			lives = lives + max(p:GetNWInt("bd_lives", 0), 0)
			if p:Alive() or p:GetNWInt("bd_lives", 0) > 0 then n = n + 1 end
		end
		if #people > 0 then
			local x = i <= 2 and w / 2 - mid / 2 - (3 - i) * (bw + gap) or w / 2 + mid / 2 + gap + (i - 3) * (bw + gap)
			local s = S.num[i] or { v = lives, at = -9 }
			S.num[i] = s
			if s.v ~= lives then s.v, s.at = lives, now end
			local hit = max(0, 1 - (now - s.at) / 0.45)
			local gone = n == 0
			local c = gone and Color(74, 70, 66) or Paint(i)
			local ink = gone and Color(150, 144, 134) or InkOn(i, 255)
			local jx, jy = math.Rand(-1, 1) * U(5) * hit, math.Rand(-1, 1) * U(5) * hit
			K.Tilt(nil, x + bw / 2, y + bh / 2, -2.5, 1 + 0.12 * hit)
			K.Stroke(x - U(12) + U(4) + jx, y - U(7) + U(6) + jy, bw * 1.16, bh * 1.28, 1, 6, 5, 5, 200)
			K.Stroke(x - U(12) + jx, y - U(7) + jy, bw * 1.16, bh * 1.28, 1, c.r, c.g, c.b, 255)
			if hit > 0 then K.Stroke(x - U(12) + jx, y - U(7) + jy, bw * 1.16, bh * 1.28, 1, 255, 250, 240, 200 * hit) end
			draw.SimpleText(T(TEAMS[i].name), "BD_Sub", x + U(18) + jx, y + bh * 0.47 + jy, ink, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(lives, "BD_Mid", x + bw - U(14) + jx, y + bh * 0.46 + jy, ink, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			K.TiltEnd()
			-- one fist for everybody: up, on the way back, done
			local fs = U(#people > 6 and 20 or 27)
			for j, p in ipairs(people) do
				if j > 9 then break end
				local fx = x + U(16) + (j - 0.5) * fs * 1.02
				local up, left = p:Alive(), p:GetNWInt("bd_lives", 0) > 0
				local out = p:GetNWFloat("bd_outat", 0) > 0
				Fist(fx + U(1), y + bh + U(17), fs, 0, 0, 0, 170, 0)
				if up then
					local v = out and (sin(now * 14) > 0 and 0.35 or 1) or 1
					Fist(fx, y + bh + U(15), fs, Lerp(0.25, c.r, 255) * v, Lerp(0.25, c.g, 255) * v, Lerp(0.25, c.b, 255) * v, 255, 0)
				elseif left then Fist(fx, y + bh + U(15), fs, 120, 116, 110, 150, 0)
				else
					Fist(fx, y + bh + U(15), fs, 60, 56, 54, 170, 0)
					K.Line(fx - fs * 0.45, y + bh + U(15) + fs * 0.4, fx + fs * 0.45, y + bh + U(15) - fs * 0.4, U(3), 190, 34, 26, 230)
				end
			end
			if i == mine then
				K.Stroke(x + U(6), y - U(12), bw * 0.96, U(9), 1, 250, 246, 234, 235)
			end
			if gone then
				s.gone = s.gone or now
				local k = K.Out((now - s.gone) / 0.25)
				K.Line(x, y + bh * 1.05, x + bw * k, y + bh * (1.05 - 1.1 * k), U(8), 196, 28, 20, 240)
				local k2 = K.Out((now - s.gone - 0.16) / 0.25)
				if k2 > 0 then K.Line(x, y - U(4), x + bw * k2, y + bh * 1.05 * k2, U(8), 196, 28, 20, 240) end
			end
		end
	end
	local left = max((zb.ROUND_START or CurTime()) + (MODE.ROUND_TIME or 720) - CurTime(), 0)
	local text = string.format("%d:%02d", floor(left / 60), floor(left % 60))
	local late = left < 30
	K.Stroke(w / 2 - mid * 0.54, y - U(9), mid * 1.12, bh * 1.32, 1, 12, 11, 10, 235)
	draw.SimpleText(text, "BD_Mid", w / 2, y + bh * 0.46, late and Color(236, 60, 46) or Color(244, 238, 224), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

---------------------------------------------------------------------------
-- who has died to whom
---------------------------------------------------------------------------
net.Receive("bd_kill", function()
	local k = { a = net.ReadEntity(), an = net.ReadString(), at = net.ReadUInt(3), v = net.ReadEntity(), vn = net.ReadString(), vt = net.ReadUInt(3), lives = net.ReadUInt(3), counted = net.ReadBool(), row = net.ReadUInt(6), born = RealTime(), seed = math.random(99) }
	table.insert(S.feed, 1, k)
	S.feed[7] = nil
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	if k.v == lp then
		S.died = { by = k.a, name = k.an, team = k.at, counted = k.counted, at = RealTime(), pos = lp:GetPos(), lives = k.lives }
		Snd("kill", 72, 1)
	elseif k.an ~= "" and k.a == lp then
		S.note = { name = k.vn, team = k.vt, row = k.row, counted = k.counted, out = k.lives == 0, at = RealTime() }
		Snd("kill", 104, 0.9)
		hg.PlayImpactFrames(0.75, VectorRand(), true)
	end
end)
net.Receive("bd_out", function()
	S.big = { team = net.ReadUInt(3), at = RealTime() }
	Snd("teamout", 84, 0.35)
	timer.Simple(0.12, function() Snd("slam", 62, 1) end)
end)

local function DrawFeed(w, h)
	local y = U(150)
	local now = RealTime()
	for i, k in ipairs(S.feed) do
		local t = now - k.born
		local a = 255 * (1 - clamp((t - 6.5) / 0.7, 0, 1))
		if a > 0 then
			local come = K.Back(clamp(t / 0.28, 0, 1))
			local fs = U(38)
			local w1 = k.an ~= "" and K.TextW(k.an, "BD_Small") + U(34) or 0
			local w2 = K.TextW(k.vn, "BD_Small") + U(34)
			local tag = k.lives == 0 and T("out for good") or k.counted and T("counted out") or nil
			local w3 = tag and K.TextW(tag, "BD_Tiny") + U(16) or 0
			local x = w - U(36) - w3 - w2 - fs - w1 + (1 - come) * U(420)
			k.y = K.To(k.y or y, y, 14)
			K.Tilt(nil, x + (w1 + w2) / 2, k.y, (k.seed % 5 - 2) * 0.5, 1)
			if w1 > 0 then Tag(k.an, "BD_Small", x, k.y, k.at, 0, a) end
			local punch = max(0, 1 - t / 0.4)
			Fist(x + w1 + fs / 2 + U(2), k.y + U(2), fs * (1 + punch * 0.8), 0, 0, 0, a * 0.7, -90)
			Fist(x + w1 + fs / 2, k.y, fs * (1 + punch * 0.8), 248, 242, 228, a, -90)
			Tag(k.vn, "BD_Small", x + w1 + fs, k.y, k.vt, 0, a)
			-- the loser's name gets struck through
			local cut = K.Out((t - 0.25) / 0.2)
			if cut > 0 then K.Line(x + w1 + fs + U(6), k.y + U(3), x + w1 + fs + U(6) + (w2 - U(12)) * cut, k.y - U(3), U(4), 12, 10, 9, a * 0.9) end
			if tag then K.Text(tag, "BD_Tiny", x + w1 + fs + w2 + U(10), k.y, Color(238, 74, 56, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
			K.TiltEnd()
			y = y + U(50)
		end
	end
end

local ROWS = { [2] = "Two in a row", [3] = "Three in a row", [4] = "Four in a row", [5] = "Five in a row" }
local function DrawNote(w, h)
	local n = S.note
	if n then
		local t = RealTime() - n.at
		if t > 2.6 then S.note = nil return end
		local a = 255 * (1 - clamp((t - 2.1) / 0.5, 0, 1))
		local cy = h * 0.7
		local c = Paint(n.team)
		local tw = K.TextW(n.name, "BD_Big")
		K.Stroke(w / 2 - tw / 2 - U(70), cy - U(58), tw + U(180), U(118), K.Out(t / 0.18), c.r, c.g, c.b, a)
		Slam(n.name, "BD_Big", w / 2, cy, t, Color(250, 245, 232, a), { deep = U(6), tilt = -2 })
		local l = n.out and T("is out for good") or n.counted and T("was counted out") or T("is knocked out")
		K.Text(l, "BD_Small", w / 2, cy + U(74), Color(244, 238, 224, a * clamp((t - 0.15) / 0.15, 0, 1)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		if n.row >= 2 then K.Text(T(ROWS[n.row] or n.row .. " in a row"), "BD_Sub", w / 2, cy - U(82), Color(244, 238, 224, a * clamp((t - 0.25) / 0.15, 0, 1)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
	end
	local b = S.big
	if b then
		local t = RealTime() - b.at
		if t > 3 then S.big = nil return end
		local k, away = K.Out(t / 0.2), K.InOut((t - 2.5) / 0.5)
		local cy = h * 0.32
		K.Tilt(nil, w / 2, cy, -3, 1)
		Band(b.team, cy, U(190) * (1 - away), w, k, 1, 255)
		K.TiltEnd()
		if away < 0.5 then Slam(string.upper(T(TEAMS[b.team].name)) .. " " .. T("IS OUT"), "BD_Huge", w / 2, cy, t - 0.1, Color(250, 245, 232, 255 * (1 - away * 2)), { deep = U(10), tilt = -3, shake = 16 }) end
	end
end

---------------------------------------------------------------------------
-- you: lives, and how close you are to losing your temper
---------------------------------------------------------------------------
local function DrawMine(w, h)
	local lp = LocalPlayer()
	local n, lives, streak = hg.BeatdownTeam(lp), lp:GetNWInt("bd_lives", 0), lp:GetNWInt("bd_streak", 0)
	local c = Paint(n)
	local x, y, s = U(74), h - U(92), U(76)
	if S.lives ~= lives then S.lifeAt, S.lives = RealTime(), lives end
	for i = 1, MODE.BD_LIVES do
		local on = i <= lives
		local fx = x + (i - 1) * s * 0.94
		Fist(fx + U(3), y + U(4), s, 0, 0, 0, 190, -6)
		if on then Fist(fx, y, s, c.r, c.g, c.b, 255, -6)
		else
			Fist(fx, y, s, 58, 54, 51, 200, -6)
			local k = i == lives + 1 and K.Out((RealTime() - (S.lifeAt or 0)) / 0.3) or 1
			K.Line(fx - s * 0.42, y + s * 0.36, fx - s * 0.42 + s * 0.84 * k, y + s * 0.36 - s * 0.72 * k, U(6), 196, 28, 20, 240)
		end
	end
	local fury, charge = lp:GetNWFloat("bd_fury", 0) - CurTime(), hg.BeatdownCharge(lp)
	local bx, by, bw, bh = x - s * 0.44, y - U(74), U(222), U(17)
	if charge and charge <= MODE.BD_CHARGE then return end
	if fury > 0 then
		local k = fury / MODE.BD_FURY
		local j = U(2)
		K.Stroke(bx - U(4), by - U(4), bw * 1.1, bh * 1.9, 1, 10, 8, 8, 220)
		K.Stroke(bx, by, bw * 1.06, bh * 1.4, k, 220, 24, 14, 255)
		local say = T("Fury") .. "  " .. math.ceil(fury)
		K.Stroke(bx - U(10), by - U(52), K.TextW(say, "BD_Mid") + U(44), U(52), 1, 12, 9, 8, 235)
		draw.SimpleText(say, "BD_Mid", bx + U(8) + math.Rand(-j, j), by - U(27) + math.Rand(-j, j), Color(250, 245, 232), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		return
	end
	S.streak = K.To(S.streak or 0, streak, 9)
	for i = 1, MODE.BD_STREAK do
		local px = bx + (i - 1) * (bw / 3 + U(4))
		K.Stroke(px, by, bw / 3, bh * 1.4, 1, 16, 14, 13, 210)
		local k = clamp(S.streak - i + 1, 0, 1)
		if k > 0 then K.Stroke(px, by, bw / 3, bh * 1.4, k, 220, 24, 14, 255) end
	end
	local say = streak == 0 and T("Three in a row for the fury") or (MODE.BD_STREAK - streak) .. " " .. T("more for the fury")
	K.Stroke(bx - U(10), by - U(42), K.TextW(say, "BD_Small") + U(34), U(36), 1, 14, 12, 11, 215)
	draw.SimpleText(say, "BD_Small", bx + U(4), by - U(24), Color(244, 238, 224), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

---------------------------------------------------------------------------
-- unconscious: somebody counts
---------------------------------------------------------------------------
local lastCount
local function DrawCount(w, h)
	local at = LocalPlayer():GetNWFloat("bd_outat", 0)
	if at <= 0 then lastCount = nil return end
	local left = at - CurTime()
	if left < -0.5 then return end
	local n = clamp(math.ceil(left), 1, 5)
	local t = clamp(n - left, 0, 1)
	if lastCount ~= n then
		lastCount = n
		Snd("count", 60 + n * 5, 1)
	end
	local late = 1 - left / MODE.BD_OUT
	local col = Color(250, Lerp(late, 245, 60), Lerp(late, 232, 40))
	if t < 0.07 then Rays(w / 2, h * 0.5, h * 0.24, w, 44, n, 0.03, 250, 244, 232, 150) end
	K.Text(n == 1 and T("You will die in 1 second") or T("You will die in") .. " " .. n .. " " .. T("seconds"), "BD_Mid", w / 2, h * 0.27, Color(244, 238, 224), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	Slam(tostring(n), "BD_Title", w / 2, h * 0.5, t + 0.01, Color(col.r, col.g, col.b, 255 * (1 - clamp((t - 0.7) / 0.3, 0, 1) * 0.6)), { deep = U(14), shake = 14, tilt = n % 2 == 0 and 4 or -4 })
	-- the ones already counted
	for i = 1, 5 do
		local fx = w / 2 + (i - 3) * U(64)
		if i <= 5 - n + 1 then Fist(fx, h * 0.72, U(54), 214, 34, 24, 255, -8) else Fist(fx, h * 0.72, U(54), 90, 86, 82, 160, -8) end
	end
end

-- everybody else sees the count over the body
hook.Add("PostDrawTranslucentRenderables", "Beatdown_Count", function(depth, sky)
	if sky or depth or not MODE.BDActive() then return end
	local eye = EyePos()
	for _, p in player.Iterator() do
		local at = p:GetNWFloat("bd_outat", 0)
		if at > 0 and p:Alive() and p ~= LocalPlayer() then
			local e = hg.GetCurrentCharacter(p)
			local pos = IsValid(e) and e:WorldSpaceCenter()
			if pos and pos:DistToSqr(eye) < 1500 * 1500 then
				local left = clamp(at - CurTime(), 0, 5)
				local n = max(math.ceil(left), 1)
				local t = n - left
				local ang = Angle(0, (eye - pos):Angle().y + 90, 90)
				cam.Start3D2D(pos + Vector(0, 0, 34), ang, 0.075 * (1 + 0.5 * max(0, 1 - t / 0.2)))
				local c = Paint(hg.BeatdownTeam(p))
				K.Stroke(-190, -120, 400, 250, 1, 10, 9, 8, 215)
				draw.SimpleText(n, "BD_Huge", 5, 7, Color(0, 0, 0, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				draw.SimpleText(n, "BD_Huge", 0, 0, Color(Lerp(0.3, c.r, 255), Lerp(0.3, c.g, 255), Lerp(0.3, c.b, 255), 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				cam.End3D2D()
			end
		end
	end
end)

---------------------------------------------------------------------------
-- supply drops: said once, and marked until somebody has it
---------------------------------------------------------------------------
net.Receive("bd_drop", function()
	local e, pos = net.ReadEntity(), net.ReadVector()
	S.drops = S.drops or {}
	S.drops[#S.drops + 1] = { ent = e, pos = pos, at = RealTime(), i = net.BytesLeft() }
	Snd("drop", 130, 0.5)
end)
local function DrawDrops(w, h)
	local list = S.drops
	if not list then return end
	for i = #list, 1, -1 do
		local d = list[i]
		local t = RealTime() - d.at
		if t > 2 and not IsValid(d.ent) then d.gone = d.gone or RealTime() end
		if d.gone and RealTime() - d.gone > 0.4 or t > 150 then table.remove(list, i)
		else
			local at = IsValid(d.ent) and d.ent:GetPos() or d.pos
			local s = (at + Vector(0, 0, 40)):ToScreen()
			local a = d.gone and 1 - (RealTime() - d.gone) / 0.4 or min(t / 0.3, 1)
			local far = EyePos():Distance(at)
			a = a * clamp((far - 70) / 120, 0, 1)
			local x, y = s.x, s.y
			if not s.visible then x = x < w / 2 and w or 0 end
			x, y = clamp(x, U(70), w - U(70)), clamp(y, U(170), h - U(190))
			if a > 0 then
				local b = 1 + 0.08 * sin(RealTime() * 5)
				K.Stroke(x - U(34) * b, y - U(29) * b, U(76) * b, U(58) * b, 1, 238, 230, 212, 245 * a)
				surface.SetDrawColor(186, 26, 20, 255 * a)
				surface.DrawRect(x - U(5), y - U(17), U(10), U(34))
				surface.DrawRect(x - U(17), y - U(5), U(34), U(10))
				K.Text(math.Round(far * 0.01905) .. " m", "BD_Tiny", x, y + U(41), Color(244, 238, 224, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
			if t < 3.4 and i == #list then
				local k = K.Out(t / 0.25)
				local al = 255 * (1 - clamp((t - 2.9) / 0.5, 0, 1))
				local text = T("Supply drop coming down")
				local tw = K.TextW(text, "BD_Sub")
				K.Stroke(w / 2 - tw / 2 - U(40), U(148), tw + U(100), U(56), k, 238, 230, 212, al)
				draw.SimpleText(text, "BD_Sub", w / 2, U(175), Color(150, 22, 16, al * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
	end
end

---------------------------------------------------------------------------
-- dead for the moment
---------------------------------------------------------------------------
net.Receive("bd_spawn", function()
	S.back = { lives = net.ReadUInt(3), at = RealTime() }
	S.died = nil
	Snd("spawn", 84, 0.9)
end)
local function DrawDead(w, h)
	local lp = LocalPlayer()
	local d = S.died
	local t = d and RealTime() - d.at or 99
	local bar = U(104) * K.InOut(t / 0.5)
	K.Sheet(0, 0, w, bar, 8, 7, 7, 255, 2, true, U(20))
	K.Sheet(0, h - bar, w, bar, 8, 7, 7, 255, 6, false, U(20))
	if t < 3 then
		if t < 0.1 then Rays(w / 2, h / 2, h * 0.2, w, 50, 3, 0.035, 0, 0, 0, 255) end
		local a = 255 * (1 - clamp((t - 2.5) / 0.4, 0, 1))
		if d.name ~= "" then
			local c = Paint(d.team)
			K.Text(d.counted and T("Counted out. It was") or T("Beaten by"), "BD_Mid", w / 2, h * 0.31, Color(244, 238, 224, a * clamp((t - 0.3) / 0.2, 0, 1)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			local tw = K.TextW(d.name, "BD_Huge")
			local font = tw > w * 0.7 and "BD_Big" or "BD_Huge"
			tw = K.TextW(d.name, font)
			K.Stroke(w / 2 - tw / 2 - U(100), h * 0.44 - U(96), tw + U(260), U(196), K.Out((t - 0.35) / 0.2), c.r, c.g, c.b, a)
			Slam(d.name, font, w / 2, h * 0.44, t - 0.45, Color(250, 245, 232, a), { deep = U(9), tilt = -3 })
		else
			Slam(d.counted and T("COUNTED OUT") or T("DOWN"), "BD_Huge", w / 2, h * 0.42, t - 0.2, Color(250, 245, 232, a), { deep = U(9), tilt = -3 })
		end
	end
	local back, lives = lp:GetNWFloat("bd_back", 0), lp:GetNWInt("bd_lives", 0)
	local cy = h - U(48)
	if back > CurTime() then
		local left = math.ceil(back - CurTime())
		local k = 1 - (back - CurTime()) % 1
		local tx = U(60) + draw.SimpleText(T("Back in"), "BD_Mid", U(60), cy, Color(244, 238, 224), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		K.Tilt(nil, tx + U(50), cy, 0, 1 + 0.35 * max(0, 1 - k / 0.2))
		draw.SimpleText(left, "BD_Big", tx + U(50), cy - U(3), Paint(hg.BeatdownTeam(lp)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		K.TiltEnd()
		draw.SimpleText(lives == 1 and T("for the last time") or lives .. " " .. T("lives left"), "BD_Small", tx + U(110), cy, Color(190, 184, 172), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	elseif lives <= 0 then
		draw.SimpleText(T("No lives left. Now it is up to them."), "BD_Sub", U(60), cy, Color(244, 238, 224), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	local who = S.watch
	if IsValid(who) and t > 3 then
		Tag(who:Nick(), "BD_Sub", w - U(60), cy, hg.BeatdownTeam(who), 2, 255)
	end
end

local function DrawBack(w, h)
	local b = S.back
	if not b then return end
	local t = RealTime() - b.at
	if t > 2.2 then S.back = nil return end
	local c = Paint(hg.BeatdownTeam(LocalPlayer()))
	local go = K.InOut(t / 0.55)
	if go < 1 then
		K.Tilt(nil, w / 2, h / 2, -5, 1)
		K.Sheet(-w * 0.2, -h * 0.5 - go * h * 0.75, w * 1.4, h, c.r, c.g, c.b, 255, 5, true, U(46))
		K.Sheet(-w * 0.2, h * 0.5 + go * h * 0.75, w * 1.4, h, c.r * 0.92, c.g * 0.92, c.b * 0.92, 255, 9, false, U(46))
		K.TiltEnd()
	end
	Slam(b.lives == 1 and T("LAST LIFE") or T("GET UP"), "BD_Huge", w / 2, h * 0.4, t - 0.15, Color(250, 245, 232, 255 * (1 - clamp((t - 1.5) / 0.6, 0, 1))), { deep = U(10), tilt = -4 })
end

---------------------------------------------------------------------------
local waitBefore, labelBefore, roleBefore = S.waitBefore, S.labelBefore, S.roleBefore
-- (these three are asked by everybody: whoever was there first is asked as well)
timer.Simple(0, function()
	if S.asked then return end
	S.asked = true
	waitBefore, labelBefore, roleBefore = hg.RoundEndWait, hg.HideSpectLabel, hg.RoundEndRole
	S.waitBefore, S.labelBefore, S.roleBefore = waitBefore, labelBefore, roleBefore
	-- the end has a screen of its own; the shared one (experience, cards) comes after it
	hg.RoundEndWait = function() if MODE.BDActive() then return not (S.fin and RealTime() - S.fin.at >= S.END) end return waitBefore and waitBefore() end
	hg.HideSpectLabel = function() if MODE.BDActive() then return true end return labelBefore and labelBefore() end
	hg.RoundEndRole = function(ply)
		if MODE.BDActive() then local t = TEAMS[hg.BeatdownTeam(ply)] return t and t.name end
		return roleBefore and roleBefore(ply)
	end
end)

function MODE:HUDPaint()
	local w, h = ScrW(), ScrH()
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	if zb.ROUND_STATE == 3 then
		if S.fin and S.DrawEnd then S.DrawEnd(S.fin, w, h) end
		return
	end
	-- (counted by hand: the map being cleaned up stops the game for seconds)
	if S.intro then S.intro = S.intro + min(RealFrameTime(), 0.06) end
	local t = S.intro
	if zb.ROUND_STATE == 1 and not (t and t < OPEN) and hg.BeatdownTeam(lp) > 0 then
		if S.CutPaint then S.CutPaint(w, h) end
		if lp:Alive() then
			DrawDrops(w, h)
			DrawMine(w, h)
			DrawCount(w, h)
		else DrawDead(w, h) end
		DrawTeams(w, h)
		DrawFeed(w, h)
		DrawNote(w, h)
		if lp:Alive() then DrawBack(w, h) end
	end
	if t then
		if t < INTRO then DrawIntro(t, w, h) else S.intro = nil end
	end
end

function MODE:RenderScreenspaceEffects() end