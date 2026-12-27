local MODE = MODE

-- Lunatic Invasion, what you see and hear: a padded cell with writing on the wall
-- (in what they throw), the wait, the doors, and the wall slamming shut at the end.

local K = hg and hg.Kit
local U = K and K.U or function(n) return n end
local SANE, LUNATIC = 1, 2
local S = MODE.LunUI or { kit = {}, side = 0 }
MODE.LunUI = S

if K then K.Fonts("lunatics", function(mk)
	mk("Lun_Title", 190, 400, K.HEAD)
	mk("Lun_Big", 92, 400, K.HEAD)
	mk("Lun_Mid", 44, 400, K.HEAD)
	mk("Lun_Small", 30, 400)
	mk("Lun_Tiny", 21, 500)
end) end

local slapped = {}
net.Receive("lun_start", function()
	local side, kit = net.ReadUInt(2), {}
	for i = 1, net.ReadUInt(4) do kit[i] = net.ReadString() end
	S.side, S.kit, S.kitAt = side, kit, RealTime()
	if zb and zb.ROUND_STATE ~= 1 then
		S.intro, S.out, S.fin = 0, nil, nil
		slapped = {}
		if zb then zb.fade = 0 end
	end
end)
net.Receive("lun_out", function()
	S.out = RealTime()
	surface.PlaySound("ambient/alarms/klaxon1.wav")
	surface.PlaySound("doors/heavy_metal_stop1.wav")
	util.ScreenShake(EyePos(), 6, 30, 0.8, 400)
end)

---------------------------------------------------------------------------
-- the song of Indian War: loud for the intro, further and further away as the
-- round goes on, and only gone once it is over
---------------------------------------------------------------------------
local song, loading, token, retry, vol = nil, false, 0, 0, 0
local fadeFrom
local function StopSong()
	token = token + 1
	if IsValid(song) then song:Stop() end
	song, loading, vol = nil, false, 0
end
hook.Add("Think", "Lunatics_Song", function()
	local on = MODE.LunActive()
	if not on and not IsValid(song) and not loading then return end
	if not on then StopSong() return end
	local over = zb.ROUND_STATE == 3
	if over then
		-- fades to a stop
		if IsValid(song) then
			fadeFrom = fadeFrom or math.max(vol, 0.05)
			vol = math.max(vol - FrameTime() * fadeFrom / 7, 0)
			song:SetVolume(vol)
			if vol <= 0 then StopSong() end
		end
		return
	end
	fadeFrom = nil
	if not IsValid(song) then
		if loading or RealTime() < retry then return end
		loading = true
		token = token + 1
		local mine = token
		sound.PlayFile("sound/indianwar/indian_war.mp3", "noblock", function(ch)
			if mine ~= token then if IsValid(ch) then ch:Stop() end return end
			loading = false
			if not IsValid(ch) then retry = RealTime() + 2 return end
			song = ch
			ch:EnableLooping(true)
			ch:SetVolume(0)
			ch:Play()
		end)
		return
	end
	if song:GetState() == GMOD_CHANNEL_STOPPED then song:SetTime(0) song:Play() end
	local want = 1
	if zb.ROUND_STATE == 1 then
		local t = CurTime() - (zb.ROUND_START or CurTime())
		if t > 5 then want = Lerp(math.Clamp((t - 5) / 14, 0, 1), 1, 0.5) end
		if t > 19 then want = Lerp(math.Clamp((t - 19) / 240, 0, 1), 0.5, 0.07) end
	end
	vol = math.Approach(vol, want, FrameTime() * 0.8)
	song:SetVolume(vol)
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
local INTRO = 11

local function DrawIntro(t, w, h)
	local lift = math.Clamp((t - INTRO + 1.1) / 1.1, 0, 1)
	-- the wall falls open in the middle like a door
	local go = K.InOut(lift) * w * 0.54
	local a = 255
	DrawWall(-go, 0, w / 2, h, 0, 0.5, a)
	DrawWall(w / 2 + go, 0, w / 2 + 1, h, 0.5, 1, a)
	if lift > 0 then
		K.Grad("r", w / 2 - go - U(70), 0, U(70), h, 0, 0, 0, 170)
		K.Grad("l", w / 2 + go, 0, U(70), h, 0, 0, 0, 170)
	end
	local fade = 255 * (1 - math.Clamp(lift * 3, 0, 1))
	if fade <= 0 then return end
	Scrawl("LUNATIC", "Lun_Title", w * 0.5, h * 0.27, t - 0.5, 0.09, POOP[1], POOP[2], POOP[3], fade, "a")
	Scrawl("INVASION", "Lun_Title", w * 0.51, h * 0.45, t - 1.25, 0.09, POOP[1], POOP[2], POOP[3], fade, "b")
	Tally(w * 0.06, h * 0.1, U(70), 23, t - 0.3, fade * 0.7)
	Tally(w * 0.8, h * 0.8, U(60), 12, t - 0.8, fade * 0.7)

	local mad = S.side == LUNATIC
	if t > 2.4 then
		local k = K.Out((t - 2.4) / 0.5)
		local role = mad and "You are a lunatic" or "You are sane. For now."
		local tw = K.TextW(role, "Lun_Mid")
		K.Stroke(w / 2 - tw / 2 - U(50), h * 0.665 - U(38), tw + U(110), U(78), k, 24, 20, 16, 240 * fade / 255)
		local c = mad and Color(238, 170, 80, fade * k) or Color(206, 222, 232, fade * k)
		draw.SimpleText(K.Say("lun_role", role, 0.05, 0.6), "Lun_Mid", w / 2, h * 0.665, c, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	if t > 3.4 then
		local k = math.Clamp((t - 3.4) / 0.5, 0, 1)
		local l1 = mad and "In a minute and a half the doors open." or "In a minute and a half the asylum doors open."
		local l2 = mad and "You have bombs. You have a knife. You have poop. Use all of it." or "Nail everything shut. Tape the rest. Then stay alive."
		draw.SimpleText(l1, "Lun_Small", w / 2, h * 0.755, Color(52, 38, 24, fade * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(l2, "Lun_Small", w / 2, h * 0.79, Color(52, 38, 24, fade * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	K.Grain(0, 0, w, h, 16)
end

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

-- what they will carry when they come (back) out
local function DrawKit(w, h, a)
	local n = #S.kit
	if n == 0 then return end
	local box, gap = U(150), U(14)
	local all = n * box + (n - 1) * gap
	local x, y = w / 2 - all / 2, h * 0.875 - U(134) -- (who you watch is written right below)
	local t = RealTime() - (S.kitAt or 0)
	for i, class in ipairs(S.kit) do
		local k = K.Out((t - 0.15 - i * 0.09) / 0.35)
		if k > 0 then
			local bx, by = x + (i - 1) * (box + gap), y + (1 - k) * U(40)
			K.Plate(bx, by, box, U(112), 225 * a * k, i)
			local mdl = K.WeaponModel(class)
			if mdl then K.Model(mdl, bx + U(12), by + U(10), box - U(24), U(68), { alpha = a * k, light = 2.2, mat = class == "weapon_hg_bugbait" and "zcity/poop_lump" or nil, tilt = math.sin(RealTime() * 0.7 + i) * 4 }) end
			draw.SimpleText(K.Fit(NameOf(class), "Lun_Tiny", box - U(12)), "Lun_Tiny", bx + box / 2, by + U(94), Color(222, 214, 198, 255 * a * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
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
			Label("You will have", "Lun_Small", cx, h * 0.875 - U(160), Color(230, 224, 210))
			DrawKit(w, h, 1)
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
			Label("Back out in " .. math.ceil(back - now) .. ", " .. (lives == 1 and "for the last time, with" or "with"), "Lun_Mid", cx, h * 0.875 - U(170), Color(238, 170, 80))
			DrawKit(w, h, 1)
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
hg.RoundEndWait = function()
	local f = S.fin
	return f ~= nil and not S.finDone and RealTime() - f.at < END and MODE.LunActive()
end

hg.RoundEndRole = function(ply)
	if not MODE.LunActive() then return end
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
	if zb.ROUND_STATE == 1 and not (t and t < INTRO - 1.1) then DrawRound(w, h) end
	if t and t < INTRO then DrawIntro(t, w, h) end
	if t and t >= INTRO then S.intro = nil end
end

-- (no black over the intro: it covers the screen itself)
function MODE:RenderScreenspaceEffects() end