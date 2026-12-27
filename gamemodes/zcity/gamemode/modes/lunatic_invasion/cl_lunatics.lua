local MODE = MODE

-- Lunatic Invasion, what you see and hear: the wait, who you want to be, the doors, what the
-- asylum announces, and a padded wall slamming shut at the end with how it went written on it
-- (in what they throw). The start of the round: cl_lunatics_cell.lua.

local K = hg and hg.Kit
local U = K and K.U or function(n) return n end
local SANE, LUNATIC = 1, 2
local S = MODE.LunUI or { side = 0 }
MODE.LunUI = S
S.picks, S.pick = S.picks or {}, S.pick or 1

if K then K.Fonts("lunatics", function(mk)
	mk("Lun_Title", 190, 400, K.HEAD)
	mk("Lun_Big", 92, 400, K.HEAD)
	mk("Lun_Mid", 44, 400, K.HEAD)
	mk("Lun_Small", 30, 400)
	mk("Lun_Tiny", 21, 500)
	mk("Lun_Card", 34, 400, K.HEAD)
	mk("Lun_Note", 54, 400, K.HEAD)
	mk("Lun_NoteLine", 27, 600)
end) end

local slapped = {}
net.Receive("lun_start", function()
	local side, picks = net.ReadUInt(2), {}
	for i = 1, net.ReadUInt(2) do
		local k = { mind = net.ReadUInt(4), weps = {} }
		for j = 1, net.ReadUInt(4) do k.weps[j] = net.ReadString() end
		picks[i] = k
	end
	S.side, S.picks, S.pick, S.kitAt = side, picks, 1, RealTime()
	if zb and zb.ROUND_STATE ~= 1 then
		S.intro, S.out, S.fin, S.note = 0, nil, nil, nil
		slapped = {}
		if hg.CancelRoundEndScreen then hg.CancelRoundEndScreen() end
		if S.CellReset then S.CellReset() end
		if zb then zb.fade = 0 end
	end
end)
net.Receive("lun_out", function()
	S.out = RealTime()
	surface.PlaySound("ambient/alarms/klaxon1.wav")
	surface.PlaySound("doors/heavy_metal_stop1.wav")
	util.ScreenShake(EyePos(), 6, 30, 0.8, 400)
end)

-- what everybody gets to read: a sheet of paper slapped on the screen
local SHOWN = 6.2
local function Note(title, line, snd, pitch)
	S.note = { at = RealTime(), title = title, line = line, seed = math.random(1, 40), tilt = math.Rand(-2.2, 1.6) }
	surface.PlaySound("physics/cardboard/cardboard_box_impact_soft" .. math.random(1, 5) .. ".wav")
	if snd then EmitSound(snd, EyePos(), 0, CHAN_AUTO, 0.6, 0, 0, pitch or 100) end
end
local BELL = { dark = { "ambient/energy/powerdown2.wav", 90 }, meds = { "plats/elevbell1.wav", 92 }, moon = { "ambient/creatures/town_moan1.wav", 112 }, visit = { "buttons/bell1.wav", 70 } }
local function Called(p)
	local n = IsValid(p) and (p.GetPlayerName and p:GetPlayerName() or p:Nick()) or ""
	return n ~= "" and n or IsValid(p) and p:Nick() or "Somebody"
end
net.Receive("lun_say", function()
	local what, n, who = net.ReadUInt(3), net.ReadUInt(4), net.ReadEntity()
	local mad = S.side == LUNATIC
	if what == 1 then
		local ev = MODE.LUN_EVENTS[n]
		if ev then Note(ev.name, mad and ev.mad or ev.sane, unpack(BELL[ev.id] or {})) end
	elseif what == 2 then
		if who == LocalPlayer() then Note("You have gone mad", "One life on the other side. Make it count", "vo/ravenholm/madlaugh04.wav", 96)
		else Note(Called(who) .. " has gone mad", mad and "One more of you" or "And knows where you are hiding", "vo/ravenholm/madlaugh03.wav", 88) end
	elseif what == 3 then
		if who == LocalPlayer() then Note("You are the last one", "A full magazine, and nobody else to open the door", "buttons/bell1.wav", 60)
		else Note("One left", Called(who) .. " is the last sane person here", "buttons/bell1.wav", 60) end
	elseif what == 4 then Note("Delivery", mad and "The sane are getting nails" or "Nails and tape are coming down near you", "plats/elevbell1.wav", 100) end
end)

-- 1, 2, 3 while you wait: who you think you are
hook.Add("PlayerBindPress", "Lunatics_Pick", function(ply, bind, down)
	if not down or #S.picks == 0 or ply:Alive() or not MODE.LunActive() or zb.ROUND_STATE ~= 1 then return end
	local n = tonumber(string.match(bind, "^slot(%d)$") or "")
	if not n or not S.picks[n] then return end
	if n ~= S.pick then
		S.pick, S.pickAt = n, RealTime()
		surface.PlaySound("physics/cardboard/cardboard_box_impact_soft" .. math.random(1, 5) .. ".wav")
		net.Start("lun_pick")
		net.WriteUInt(n, 2)
		net.SendToServer()
	end
	return true
end)

-- the dark, the moon, and seeing the sane through the walls
local mod = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }
local dark, moon = 0, 0
hook.Add("RenderScreenspaceEffects", "Lunatics_Events", function()
	local on = MODE.LunActive() and zb.ROUND_STATE == 1
	local now, ft = CurTime(), FrameTime()
	local d, m = GetGlobalFloat("lun_dark", 0) - now, GetGlobalFloat("lun_moon", 0) - now
	dark = math.Approach(dark, on and d > 0 and 1 or 0, ft * 2.2)
	moon = math.Approach(moon, on and m > 0 and 1 or 0, ft * 1.2)
	if dark <= 0 and moon <= 0 then return end
	-- the lamps fail and come back the same way: badly
	local k = dark
	if k > 0 and k < 1 and K.Hash(math.floor(RealTime() * 24), 5) > 0.5 then k = k * 0.3 end
	k = k * (S.side == LUNATIC and 0.45 or 1)
	mod["$pp_colour_brightness"] = -0.055 * k - 0.012 * moon
	mod["$pp_colour_contrast"] = (1 - 0.62 * k) * (1 - 0.08 * moon)
	mod["$pp_colour_colour"] = (1 - 0.55 * k) * (1 - 0.35 * moon)
	mod["$pp_colour_addb"] = 0.022 * moon
	mod["$pp_colour_addg"] = 0.006 * moon
	DrawColorModify(mod)
end)
hook.Add("PreDrawHalos", "Lunatics_Visit", function()
	if S.side ~= LUNATIC or not MODE.LunActive() then return end
	local left = GetGlobalFloat("lun_visit", 0) - CurTime()
	if left <= 0 or not LocalPlayer():Alive() then return end
	local list = {}
	for _, p in player.Iterator() do
		if p:GetNWInt("lun_side", 0) == SANE and p:Alive() then list[#list + 1] = hg.GetCurrentCharacter and hg.GetCurrentCharacter(p) or p end
	end
	local v = math.min(left, 1) * (0.75 + 0.25 * math.sin(CurTime() * 6))
	if #list > 0 then halo.Add(list, Color(255 * v, 150 * v, 40 * v), 2, 2, 1, true, true) end
end)

---------------------------------------------------------------------------
-- its song: loud for the intro, further and further away as the round goes on, and
-- only gone once it is over
---------------------------------------------------------------------------
local SONG = "fractured/music/lunatics.mp3"
local LOUD = 0.62
local vol, retry = LOUD, 0
hook.Add("Think", "Lunatics_Song", function()
	local M = hg.RoundMusic
	if not M then return end
	if not MODE.LunActive() then return end -- (it stops by itself then: "on" below)
	if zb.ROUND_STATE == 3 then
		if M.Playing(SONG) then M.Stop(7) end
		return
	end
	if not M.Playing(SONG) then
		if RealTime() < retry then return end
		retry, vol = RealTime() + 3, LOUD
		M.Play(SONG, { vol = LOUD, fade = 0.5, on = MODE.LunActive })
		return
	end
	local want = LOUD
	if zb.ROUND_STATE == 1 then
		local t = CurTime() - (zb.ROUND_START or CurTime())
		if t > 5 then want = Lerp(math.Clamp((t - 5) / 14, 0, 1), LOUD, LOUD * 0.5) end
		if t > 19 then want = Lerp(math.Clamp((t - 19) / 240, 0, 1), LOUD * 0.5, LOUD * 0.1) end
	end
	vol = math.Approach(vol, want, FrameTime() * 0.8)
	M.Volume(vol)
end)

---------------------------------------------------------------------------
-- the wall
---------------------------------------------------------------------------
-- cushions with a button at every corner, lit from above. Drawn into a texture
-- once per size, so it costs one picture
local wall, wallMat, wallKey
local function Wall()
	local w, h = ScrW(), ScrH()
	local key = w .. "x" .. h
	if wallKey == key then return wallMat end
	wallKey = key
	wall = GetRenderTarget("frac_lunatic_wall_" .. key, w, h)
	render.PushRenderTarget(wall)
	cam.Start2D()
	-- (the depth too: these pictures would lose against the world that was drawn before)
	render.Clear(196, 187, 164, 255, true, true)
	local step = math.ceil(h / 5)
	for y = -1, 6 do
		for x = -1, math.ceil(w / step) + 1 do
			local cx, cy = (x + (y % 2) * 0.5) * step, (y + 0.5) * step
			local r = K.Hash(x + 40, y + 3)
			K.Glow(cx, cy + step * 0.1, step * 0.62, step * 0.6, 92, 80, 60, 120)
			K.Glow(cx, cy - step * 0.05, step * 0.56, step * 0.54, 226 + r * 8, 218 + r * 8, 196 + r * 8, 235)
			K.Glow(cx - step * 0.05, cy - step * 0.16, step * 0.3, step * 0.2, 250, 246, 232, 150)
			-- old stains
			if r > 0.82 then K.Glow(cx + step * 0.1, cy + step * 0.1, step * 0.3, step * 0.24, 150, 122, 70, 60) end
		end
	end
	for y = -1, 6 do
		for x = -1, math.ceil(w / step) + 1 do
			local cx, cy = (x + (y % 2) * 0.5) * step, (y + 0.5) * step
			for _, s in ipairs({ -1, 1 }) do
				local bx, by = cx + s * step * 0.5, cy
				K.Line(bx, by, bx - s * step * 0.5, by - step * 0.5, U(3), 104, 92, 70, 90)
				K.Line(bx, by, bx - s * step * 0.5, by + step * 0.5, U(3), 104, 92, 70, 90)
			end
			K.Disc(cx + step * 0.5, cy + U(2), U(9), 70, 60, 44, 200)
			K.Disc(cx + step * 0.5, cy, U(7), 204, 194, 168, 255)
		end
	end
	K.Grad("d", 0, h * 0.45, w, h * 0.55, 30, 22, 12, 150)
	K.Grad("u", 0, 0, w, h * 0.3, 30, 22, 12, 90)
	cam.End2D()
	render.PopRenderTarget()
	wallMat = wallMat or CreateMaterial("frac_lunatic_wall", "UnlitGeneric", { ["$basetexture"] = wall:GetName(), ["$ignorez"] = 1, ["$vertexalpha"] = 1, ["$vertexcolor"] = 1, ["$translucent"] = 1 })
	wallMat:SetTexture("$basetexture", wall)
	return wallMat
end

-- a piece of the wall at x, y (u0..u1 of it)
local function DrawWall(x, y, w, h, u0, u1, a)
	surface.SetMaterial(Wall())
	surface.SetDrawColor(255, 255, 255, a)
	surface.DrawTexturedRectUV(x, y, w, h, u0, 0, u1, 1)
end

-- writing done with a finger: every letter lands with a slap, a smear under it,
-- and what is too thick runs down
local letters = {}
local function Letters(text, font)
	local id = text .. font
	if letters[id] then return letters[id] end
	surface.SetFont(font)
	local list, x = {}, 0
	for i = 1, #text do
		local c = text:sub(i, i)
		local cw = surface.GetTextSize(c)
		list[i] = { c = c, x = x + cw / 2, w = cw, turn = (K.Hash(i, #text) - 0.5) * 13, up = (K.Hash(i + 9, #text) - 0.5) * 0.16, run = K.Hash(i + 31, #text) }
		x = x + cw * 0.97
	end
	list.wide = x
	letters[id] = list
	return list
end
hook.Add("OnScreenSizeChanged", "Lunatics_Letters", function() letters = {} end)

local function Scrawl(text, font, cx, cy, t, gap, r, g, b, a, sound)
	local list = Letters(text, font)
	local tall = draw.GetFontHeight(font)
	for i, l in ipairs(list) do
		local lt = t - (i - 1) * gap
		if lt > 0 and l.c ~= " " then
			local k = K.Out(lt / 0.13)
			local x, y = cx - list.wide / 2 + l.x, cy + l.up * tall
			local al = a * math.min(lt / 0.05, 1)
			-- the smear, then the letter pressed into it
			K.Tilt(nil, x, y, l.turn * 1.8, 1)
			K.Stroke(x - l.w * 0.75, y - tall * 0.3, l.w * 1.5, tall * 0.62, k, r * 0.62, g * 0.62, b * 0.62, al * 0.34)
			K.TiltEnd()
			K.Tilt(nil, x, y, l.turn, 1 + (1 - k) * 0.9)
			draw.SimpleText(l.c, font, x + U(3), y + U(4), Color(r * 0.35, g * 0.35, b * 0.35, al * 0.55), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(l.c, font, x, y, Color(r, g, b, al), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			K.TiltEnd()
			if l.run > 0.55 and tall > U(80) then
				local len = math.min(lt * 0.35, 1) * tall * (l.run - 0.4) * 1.1
				local dx = x + (l.run - 0.75) * l.w
				K.Line(dx, y + tall * 0.2, dx, y + tall * 0.2 + len, U(5), r * 0.8, g * 0.8, b * 0.8, al)
				K.Disc(dx, y + tall * 0.2 + len, U(5), r * 0.8, g * 0.8, b * 0.8, al)
			end
			if sound and not slapped[sound .. i] then
				slapped[sound .. i] = true
				surface.PlaySound("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav")
			end
		end
	end
end

-- days counted on the wall
local function Tally(x, y, s, n, t, a)
	for i = 1, n do
		local k = math.Clamp((t - i * 0.06) / 0.1, 0, 1)
		if k > 0 then
			local g, p = math.floor((i - 1) / 5), (i - 1) % 5
			local gx = x + g * s * 1.25
			if p < 4 then
				local lx = gx + p * s * 0.2 + (K.Hash(i, 5) - 0.5) * s * 0.06
				K.Line(lx, y, lx + (K.Hash(i, 8) - 0.5) * s * 0.1, y + s * 0.8 * k, U(4), 70, 52, 34, a)
			else
				K.Line(gx - s * 0.12, y + s * 0.62, gx - s * 0.12 + s * 0.9 * k, y + s * 0.62 - s * 0.42 * k, U(4), 70, 52, 34, a)
			end
		end
	end
end

local POOP = { 92, 56, 24 }
local INTRO = MODE.LunUI.CELL_LONG or 11 -- the start of the round is in cl_lunatics_cell.lua

---------------------------------------------------------------------------
-- in the round
---------------------------------------------------------------------------
-- a line of text on its own dab of paint: readable over a white wall too
local function Label(text, font, x, y, col)
	local tw, th = K.TextW(text, font), draw.GetFontHeight(font)
	K.Stroke(x - tw / 2 - U(22), y - th * 0.56, tw + U(50), th * 1.16, 1, 22, 18, 14, 190)
	draw.SimpleText(text, font, x, y, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

local function Clock(s)
	s = math.max(math.ceil(s), 0)
	return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local function NameOf(class)
	local w = weapons.GetStored(class)
	return w and language.GetPhrase(w.PrintName or class) or class
end

-- who you can be when you come (back) out: three cards, one of them lifted
local up = {}
local function DrawPicks(w, h, a)
	local n = #S.picks
	if n == 0 then return end
	local cw, ch, gap = U(450), U(236), U(20)
	local x, y = w / 2 - (n * cw + (n - 1) * gap) / 2, h * 0.875 - ch - U(14) -- (who you watch is written right below)
	local t = RealTime() - (S.kitAt or 0)
	for i, kit in ipairs(S.picks) do
		local k = K.Out((t - 0.12 - i * 0.1) / 0.4)
		local mind = MODE.LUN_MINDS[kit.mind]
		if k > 0 and mind then
			local mine = i == S.pick
			up[i] = math.Approach(up[i] or 0, mine and 1 or 0, RealFrameTime() * 7)
			local v = K.Out(up[i])
			local bx, by = x + (i - 1) * (cw + gap), y + (1 - k) * U(60) - v * U(16)
			local al = a * k * (0.62 + 0.38 * v)
			K.Tilt(nil, bx + cw / 2, by + ch / 2, (K.Hash(kit.mind, i) - 0.5) * 2.4 * (1 - v * 0.6), 1)
			-- a page out of a patient file
			K.Paper(bx, by, cw, ch, Lerp(v, 150, 226), Lerp(v, 144, 217), Lerp(v, 128, 192), 255 * al, kit.mind + i * 5, U(5) + v * U(8))
			draw.SimpleText(tostring(i), "Lun_Note", bx + U(20), by + U(38), Color(150, 40, 24, 255 * al), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(K.Fit(mind.name, "Lun_Card", cw - U(84)), "Lun_Card", bx + U(62), by + U(30), Color(34, 28, 22, 255 * al), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(K.Fit(mind.line, "Lun_Tiny", cw - U(84)), "Lun_Tiny", bx + U(62), by + U(60), Color(70, 58, 44, 255 * al), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			surface.SetDrawColor(60, 48, 34, 120 * al)
			surface.DrawRect(bx + U(18), by + U(82), cw - U(36), U(2))
			-- what is in the pockets
			local m, rows = math.min(#kit.weps, 6), {}
			local box = (cw - U(24)) / math.max(m, 1)
			for j = 1, m do
				local class = kit.weps[j]
				local mdl = K.WeaponModel(class)
				local mx = bx + U(12) + (j - 1) * box
				if mdl then K.Model(mdl, mx + U(3), by + U(90), box - U(6), U(80), { alpha = al, light = 2.4, mat = class == "weapon_hg_bugbait" and "zcity/poop_lump" or nil, tilt = mine and math.sin(RealTime() * 1.4 + j) * 6 or 0 }) end
				rows[j <= math.ceil(m / 2) and 1 or 2] = (rows[j <= math.ceil(m / 2) and 1 or 2] and rows[j <= math.ceil(m / 2) and 1 or 2] .. ", " or "") .. NameOf(class)
			end
			for j, row in ipairs(rows) do draw.SimpleText(K.Fit(row, "Lun_Tiny", cw - U(40)), "Lun_Tiny", bx + cw / 2, by + U(164 + j * 24), Color(60, 50, 38, 235 * al), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
			K.TiltEnd()
		end
	end
	return y
end

local function DrawNote(w, h)
	local s = S.note
	if not s then return end
	local t = RealTime() - s.at
	if t > SHOWN then S.note = nil return end
	local k, out = math.Clamp(t / 0.16, 0, 1), K.InOut((t - SHOWN + 0.45) / 0.45)
	local wide = math.max(K.TextW(s.title, "Lun_Note"), K.TextW(s.line, "Lun_NoteLine")) + U(110)
	local tall = U(122)
	local x, y = w / 2, U(204) - out * U(380)
	K.Tilt(nil, x, y, s.tilt - out * 9, 1 + (1 - k) ^ 2 * 0.7)
	K.Paper(x - wide / 2, y - tall / 2, wide, tall, 226, 217, 192, 255 * k, s.seed, U(10))
	draw.SimpleText(s.title, "Lun_Note", x, y - U(18), Color(136, 32, 20, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(s.line, "Lun_NoteLine", x, y + U(30), Color(38, 32, 26, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	-- two strips of tape hold it
	for _, d in ipairs({ -1, 1 }) do
		surface.SetDrawColor(196, 184, 140, 170 * k)
		draw.NoTexture()
		surface.DrawTexturedRectRotated(x + d * (wide / 2 - U(26)), y - tall / 2 + U(4), U(78), U(24), d * -24)
	end
	K.TiltEnd()
end

local lastBeat
local function DrawRound(w, h)
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	local now, outAt = CurTime(), GetGlobalFloat("lun_out_at", 0)
	local side, alive = lp:GetNWInt("lun_side", 0), lp:Alive()
	if outAt <= 0 or side == 0 then return end
	local left = outAt - now
	local cx, y = w / 2, U(58)

	if left > 0 then
		-- the wait: a clock that gets nervous
		local late = math.Clamp(1 - left / 12, 0, 1)
		local beat = math.exp(-((left % 1 < 1 and (1 - left % 1) or 0) * 6)) * late
		local shake = late * U(3)
		local x = cx + math.Rand(-shake, shake)
		local text = Clock(left)
		local tw = K.TextW(text, "Lun_Big")
		K.Stroke(cx - tw / 2 - U(44), y - U(46), tw + U(96), U(94), 1, 22, 18, 14, 215)
		K.Tilt(nil, x, y, math.sin(now * 5) * 2 * late, 1 + beat * 0.14)
		draw.SimpleText(text, "Lun_Big", x, y, Color(236, Lerp(late, 228, 90), Lerp(late, 214, 60)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		K.TiltEnd()
		Label(side == SANE and "until they get out. Barricade yourself in" or "until the doors open", "Lun_Small", cx, y + U(68), Color(230, 224, 210))
		if late > 0 and math.ceil(left) ~= lastBeat then
			lastBeat = math.ceil(left)
			surface.PlaySound("physics/wood/wood_plank_impact_hard" .. math.random(5) .. ".wav")
		end
		if side == LUNATIC and not alive then
			local py = DrawPicks(w, h, 1)
			if py then Label("Press 1, 2 or 3: who do you think you are?", "Lun_Small", cx, py - U(46), Color(230, 224, 210)) end
		end
		return
	end

	-- out: how long it still goes on, and how many are left of each
	local ends = (zb.ROUND_START or now) + (MODE.ROUND_TIME or 390)
	local sane, mad = 0, 0
	for _, p in player.Iterator() do
		local s = p:GetNWInt("lun_side", 0)
		if s == SANE and p:Alive() then sane = sane + 1 end
		if s == LUNATIC then mad = mad + math.max(p:GetNWInt("lun_lives", 0), 0) end
	end
	local text = Clock(ends - now)
	local tw = K.TextW(text, "Lun_Mid")
	K.Stroke(cx - U(250), U(18), U(510), U(56), 1, 22, 18, 14, 200)
	draw.SimpleText(text, "Lun_Mid", cx, U(46), Color(236, 228, 214), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(sane .. " sane", "Lun_Small", cx - tw / 2 - U(28), U(47), Color(190, 212, 226), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	draw.SimpleText(mad .. " lunatics", "Lun_Small", cx + tw / 2 + U(28), U(47), Color(238, 170, 80), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	-- the moment it happens
	local ot = S.out and RealTime() - S.out or 99
	if ot < 3.4 then
		local a = 255 * (1 - math.Clamp((ot - 2.7) / 0.7, 0, 1))
		if ot < 0.12 then surface.SetDrawColor(255, 244, 214, 190 * (1 - ot / 0.12)) surface.DrawRect(0, 0, w, h) end
		Scrawl(side == SANE and "THEY ARE OUT" or "GET THEM", "Lun_Title", cx, h * 0.36, ot, 0.05, side == SANE and 190 or 238, side == SANE and 40 or 150, side == SANE and 24 or 40, a, "out")
	end

	if side == LUNATIC and not alive then
		local lives, back = lp:GetNWInt("lun_lives", 0), lp:GetNWFloat("lun_back", 0)
		if lives > 0 and back > now then
			Label("Back out in " .. math.ceil(back - now) .. ", " .. (lives == 1 and "for the last time, as" or "as"), "Lun_Mid", cx, h * 0.875 - U(290), Color(238, 170, 80))
			DrawPicks(w, h, 1)
		elseif lives <= 0 then
			Label("They sedated you. That was it.", "Lun_Mid", cx, h * 0.875 - U(50), Color(200, 190, 172))
		end
	end
end

---------------------------------------------------------------------------
-- the end: the cell slams shut, and it says on the wall how it went
---------------------------------------------------------------------------
local END = 6.2
net.Receive("lun_end", function()
	local f = { won = net.ReadUInt(2), sane = net.ReadUInt(7), spent = net.ReadUInt(10), blown = net.ReadUInt(10), held = net.ReadUInt(12), left = {}, at = RealTime() }
	for i = 1, net.ReadUInt(7) do
		local p = net.ReadEntity()
		if IsValid(p) then
			local n = p.GetPlayerName and p:GetPlayerName() or ""
			f.left[#f.left + 1] = n ~= "" and n or p:Nick()
		end
	end
	S.fin, S.intro = f, nil
	for k in pairs(slapped) do if k:sub(1, 1) == "e" then slapped[k] = nil end end
	local lines = { f.won == SANE and "The sane kept them out" or "The lunatics got everybody" }
	if #f.left > 0 then lines[2] = "Still in one piece: " .. (#f.left <= 3 and table.concat(f.left, ", ") or #f.left .. " of " .. f.sane) end
	lines[#lines + 1] = "Lunatics used up = " .. f.spent
	if f.blown > 0 then lines[#lines + 1] = "Blew themselves up = " .. f.blown end
	hg.RoundEndLines = { time = CurTime(), lines = lines }
	timer.Create("Lunatics_EndScreen", END, 1, function()
		S.finDone = true
		if hg.OpenRoundEndScreen then hg.OpenRoundEndScreen({}, {}) end
	end)
	S.finDone = nil
	surface.PlaySound("doors/heavy_metal_stop1.wav")
	timer.Simple(0.42, function()
		surface.PlaySound("physics/metal/metal_solid_impact_hard1.wav")
		if f.won == LUNATIC then surface.PlaySound("vo/ravenholm/madlaugh0" .. math.random(4) .. ".wav") end
	end)
end)
-- the shared end screen waits for the wall (roundend/cl_roundend.lua)
-- (other modes have an end of their own as well: whoever was there first is still asked)
if S.waitBefore == nil then S.waitBefore, S.roleBefore = hg.RoundEndWait or false, hg.RoundEndRole or false end
hg.RoundEndWait = function()
	if not MODE.LunActive() then return S.waitBefore and S.waitBefore() end
	local f = S.fin
	return f ~= nil and not S.finDone and RealTime() - f.at < END
end

hg.RoundEndRole = function(ply)
	if not MODE.LunActive() then return S.roleBefore and S.roleBefore(ply) end
	return ({ "Sane", "Lunatic" })[ply:GetNWInt("lun_side", 0)]
end

local function DrawEnd(f, w, h)
	local t = RealTime() - f.at
	-- shut, with a bounce
	local shut = math.Clamp(t / 0.42, 0, 1) ^ 3
	local bounce = t > 0.42 and math.exp(-(t - 0.42) * 9) * math.abs(math.sin((t - 0.42) * 15)) * 0.035 or 0
	local go = (1 - shut + bounce) * w * 0.52
	DrawWall(-go, 0, w / 2, h, 0, 0.5, 255)
	DrawWall(w / 2 + go, 0, w / 2 + 1, h, 0.5, 1, 255)
	if go > 1 then
		K.Grad("r", w / 2 - go - U(70), 0, U(70), h, 0, 0, 0, 170)
		K.Grad("l", w / 2 + go, 0, U(70), h, 0, 0, 0, 170)
	else
		K.Line(w / 2, 0, w / 2, h, U(3), 60, 50, 36, 190)
	end
	local s = t - 0.7
	if s <= 0 then return end
	if f.won == SANE then
		Scrawl("STILL SANE", "Lun_Title", w / 2, h * 0.33, s, 0.07, 44, 74, 92, 255, "e1")
	else
		Scrawl("ALL MAD NOW", "Lun_Title", w / 2, h * 0.33, s, 0.07, POOP[1], POOP[2], POOP[3], 255, "e1")
	end
	local mine = LocalPlayer():GetNWInt("lun_side", 0)
	local lines = {
		f.won == SANE and (#f.left == 1 and f.left[1] .. " is the only one left, but that counts" or #f.left .. " of " .. f.sane .. " made it to the end") or "Nobody held out longer than " .. Clock(f.held),
		f.spent .. (f.spent == 1 and " lunatic" or " lunatics") .. " used up, " .. f.blown .. " of them by their own doing",
	}
	if mine > 0 then lines[3] = mine == f.won and "You won" or "You lost" end
	for i, l in ipairs(lines) do
		local k = math.Clamp((s - 0.9 - i * 0.35) / 0.3, 0, 1)
		if k > 0 then
			local font = i == 3 and "Lun_Mid" or "Lun_Small"
			draw.SimpleText(K.Say("lun_end" .. i, l, 0, 0.5), font, w / 2, h * 0.5 + (i - 1) * U(44) + (i == 3 and U(24) or 0), Color(52, 38, 24, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
	-- one stroke for every lunatic who went out there
	Tally(w / 2 - math.ceil(math.min(f.spent, 60) / 5) * U(64) * 0.62, h * 0.78, U(64), math.min(f.spent, 60), s - 1.6, 220)
	K.Grain(0, 0, w, h, 16)
end

hg.HideSpectLabel = function()
	return MODE.LunActive() and (S.intro ~= nil and S.intro < INTRO - 0.8 or S.fin ~= nil and zb.ROUND_STATE == 3)
end

function MODE:HUDPaint()
	if not K then return end
	local w, h = ScrW(), ScrH()
	if S.fin and zb.ROUND_STATE == 3 then
		if RealTime() - S.fin.at < END + 2.5 and not IsValid(hg.FracRoundEndPanel) then DrawEnd(S.fin, w, h) end
		return
	end
	-- counted by hand: the map being cleaned up stops the game for seconds, and the
	-- intro would be over before anybody saw it
	if S.intro then S.intro = S.intro + math.min(RealFrameTime(), 0.06) end
	local t = S.intro
	if zb.ROUND_STATE == 1 and not (t and t < INTRO - 1.1) then DrawRound(w, h) DrawNote(w, h) end
	if t and t < INTRO and S.DrawCell then S.DrawCell(t, w, h) end
	if t and t >= INTRO then S.intro = nil if S.DropCast then S.DropCast() end end
end

-- (no black over the intro: it covers the screen itself)
function MODE:RenderScreenspaceEffects() end