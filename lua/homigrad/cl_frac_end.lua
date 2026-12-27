-- The end of a Fractured round does not hold together either: the song of the round end skips,
-- sags and hangs, the cards tear, and errors pile up on top of them. The song of the police is
-- broken the same way in that mode (sh_police_song.lua asks hg.BreakSong for it).
--
-- hg_frac_glitches 0 turns the pictures off (cl_frac_decay.lua); hg_frac_end_test shows it now
if SERVER then return end
hg = hg or {}

local rand, random, sin, min, max, clamp = math.Rand, math.random, math.sin, math.min, math.max, math.Clamp

---------------------------------------------------------------------------
-- a song that breaks
---------------------------------------------------------------------------
local songs = {}
-- get: gives the channel (it may be swapped for another one). until: false when it is over.
-- k: how badly, 0-1
function hg.BreakSong(key, get, still, k)
	songs[key] = { get = get, still = still, k = k or 0.7, next = RealTime() + rand(1.2, 3), mode = nil }
end
local STATIC = { "ambient/energy/spark1.wav", "ambient/energy/spark4.wav", "ambient/energy/zap2.wav", "ambient/energy/zap8.wav", "ambient/levels/prison/radio_random3.wav", "ambient/levels/prison/radio_random9.wav" }

local function Rate(ch, r) if ch.SetPlaybackRate then ch:SetPlaybackRate(r) end end
local function Break(s, ch, now)
	local pick, k = random(), s.k
	s.at, s.from = now, ch:GetTime()
	if pick < 0.42 then -- the same scrap over and over
		s.mode, s.len, s.left = "skip", rand(0.05, 0.19), random(4, 7 + math.floor(9 * k))
		s.hop = now + s.len
	elseif pick < 0.62 then -- the tape gives way
		s.mode, s.over, s.to = "sag", now + rand(0.7, 1.9), rand(0.34, 0.7)
	elseif pick < 0.74 then -- too fast
		s.mode, s.over, s.to = "race", now + rand(0.25, 0.7), rand(1.4, 2.1)
	elseif pick < 0.9 then -- holes
		s.mode, s.over = "holes", now + rand(0.4, 1.3)
	else -- somewhere else in the song altogether
		s.mode = nil
		local L = ch:GetLength()
		if L > 20 then ch:SetTime(clamp(s.from + rand(-9, 9), 0.5, L - 9)) end
	end
	if random() < 0.55 then surface.PlaySound(STATIC[random(#STATIC)]) end
	if hg.FracEndShow and hg.FracEndShow() then hg.FracEndGlitch(rand(0.35, 1), rand(0.1, 0.35)) end
end
local function Mend(s, ch, now)
	Rate(ch, 1)
	s.mode, s.next = nil, now + rand(0.7, 5.5 - 3.4 * s.k)
end

hook.Add("Think", "FracBreakSong", function()
	if not next(songs) then return end
	local now = RealTime()
	for key, s in pairs(songs) do
		local ch = s.get()
		if not s.still() then
			if IsValid(ch) then Rate(ch, 1) end
			songs[key] = nil
		elseif IsValid(ch) and ch:GetState() == GMOD_CHANNEL_PLAYING then
			if not s.mode then
				if now > s.next then Break(s, ch, now) if not s.mode then s.next = now + rand(0.8, 4) end end
			elseif s.mode == "skip" then
				if now >= s.hop then
					s.left, s.hop = s.left - 1, now + s.len
					if s.left <= 0 then Mend(s, ch, now) else ch:SetTime(s.from) end
				end
			elseif s.mode == "sag" or s.mode == "race" then
				local t = (now - s.at) / (s.over - s.at)
				if t >= 1 then Mend(s, ch, now) else Rate(ch, Lerp(min(t * 1.6, 1), 1, s.to) + 0.05 * sin(now * 31)) end
			elseif s.mode == "holes" then
				if now > s.over then Mend(s, ch, now) else Rate(ch, sin(now * 43 + s.at) > 0.1 and 1 or 0.02) end
			end
		end
	end
end)

---------------------------------------------------------------------------
-- the screen
---------------------------------------------------------------------------
local was, test = false, 0
timer.Create("FracEndWas", 0.5, 0, function()
	if zb and zb.ROUND_STATE == 1 then
		local ok, mode, kind = pcall(CurrentRound)
		was = ok and (kind == "fractured" or istable(mode) and mode.name == "fractured") or false
	end
end)
local function On() return was or test > RealTime() end
hg.FracEndIs = On
function hg.FracEndShow()
	local p = hg.FracRoundEndPanel
	return On() and IsValid(p) and not p.Closing
end

local ERRORS = {
	"[round_end] cards.lua:%d: attempt to index local 'winner' (a nil value)",
	"[round_end] cards.lua:%d: bad argument #1 to 'Survived' (person expected, got no value)",
	"[round_end] memory.lua:%d: attempt to compare two nil values",
	"[you] body.lua:%d: attempt to call method 'GetUp' (a nil value)",
	"[you] eyes.lua:%d: stack overflow",
	"[them] faces.lua:%d: file not found",
	"[police] report.lua:%d: number of bodies does not match number of people",
	"[music] song.lua:%d: unexpected end of song",
	"[map] street.lua:%d: this street was never loaded",
	"[round] end.lua:%d: 'end' expected near <eof>",
	"WARNING: the round has ended %d times already",
	"Couldn't include file 'morning.lua' (file not found) x%d",
}
local G, texts, boxes = nil, {}, {}
local nextText, nextG, opened, broke = 0, 0, nil, nil
function hg.FracEndGlitch(k, len) G = { at = RealTime(), k = k, len = len, seed = random(9999), hold = random() < 0.4 } end

local function Hash(a, b) return (sin(a * 12.9898 + b * 78.233) * 43758.5453) % 1 end
local held, mat
local function Hold()
	local w, h = ScrW(), ScrH()
	if not held or held:Width() ~= w or held:Height() ~= h then
		held = GetRenderTarget("frac_end_" .. w .. "x" .. h, w, h)
		mat = CreateMaterial("FracEnd_" .. w .. "x" .. h, "UnlitGeneric", { ["$basetexture"] = held:GetName(), ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$ignorez"] = 1 })
	end
	render.CopyRenderTargetToTexture(held)
end

local RED, YELLOW = Color(255, 92, 84), Color(255, 222, 102)
local function Draw(w, h, now)
	local age = now - opened
	if now > nextG and age > 1 then
		nextG = now + rand(0.7, 3.4)
		hg.FracEndGlitch(rand(0.15, 0.8), rand(0.06, 0.3))
	end
	if now > nextText and age > 2 then
		nextText = now + rand(0.7, 2.8)
		local t = ERRORS[random(#ERRORS)]:format(random(2, 999))
		if random() < 0.22 and #boxes < 3 then
			boxes[#boxes + 1] = { t = t, x = rand(0.05, 0.6), y = rand(0.1, 0.7), at = now, len = rand(1.8, 4) }
		else
			texts[#texts + 1] = { t = t, x = rand(0.02, 0.62), y = rand(0.05, 0.86), at = now, len = rand(1.2, 3), n = random() < 0.4 and random(3, 9) or 1, warn = t:sub(1, 1) ~= "[" }
		end
	end
	if G then
		local t = now - G.at
		if t > G.len then G = nil
		else
			if not G.got then Hold() G.got = true end
			local step = math.floor(now * 24) + G.seed
			surface.SetMaterial(mat)
			if G.hold and G.k > 0.55 then surface.SetDrawColor(255, 255, 255) surface.DrawTexturedRect(0, 0, w, h) end
			for i = 1, math.floor(2 + 12 * G.k) do
				local y, bh = Hash(step, i) * h, (0.005 + 0.1 * Hash(step, i + 40) ^ 2) * h
				local by = (Hash(step, i + 80) - 0.5) * 0.26 * G.k * w
				local c = Hash(step, i + 120)
				surface.SetDrawColor(c < 0.22 and 90 or 255, c > 0.22 and c < 0.4 and 100 or 255, c > 0.4 and c < 0.58 and 90 or 255, 255)
				surface.DrawTexturedRectUV(by, y, w, bh, 0, y / h, 1, (y + bh) / h)
			end
			for i = 1, math.floor(8 * G.k * G.k) do
				local s = (0.02 + 0.08 * Hash(step, i + 200)) * h
				local x, y, u, v = Hash(step, i + 240) * w, Hash(step, i + 280) * h, Hash(step, i + 320) * 0.9, Hash(step, i + 360) * 0.9
				surface.SetDrawColor(255, 255, 255)
				surface.DrawTexturedRectUV(x, y, s * 2.4, s, u, v, u + s * 2.4 / w, v + s / h)
			end
		end
	end
	for i = #boxes, 1, -1 do
		local b = boxes[i]
		local t = now - b.at
		if t > b.len then table.remove(boxes, i)
		else
			surface.SetFont("DermaDefault")
			local tw = surface.GetTextSize(b.t)
			local bw, bh = tw + 74, 96
			-- (dragged along, it leaves itself behind)
			for k = min(7, math.floor(t * 9)), 0, -1 do
				local x, y = b.x * w + k * 9, b.y * h + k * 9
				surface.SetDrawColor(212, 208, 200) surface.DrawRect(x, y, bw, bh)
				surface.SetDrawColor(64, 64, 64) surface.DrawOutlinedRect(x, y, bw, bh)
				surface.SetDrawColor(10, 36, 106) surface.DrawRect(x + 3, y + 3, bw - 6, 18)
				draw.SimpleText("fractured", "DermaDefaultBold", x + 8, y + 5, color_white)
			end
			local x, y = b.x * w, b.y * h
			draw.SimpleText("x", "DermaLarge", x + 22, y + 26, Color(196, 20, 20))
			draw.SimpleText(b.t, "DermaDefault", x + 54, y + 36, color_black)
			surface.SetDrawColor(232, 228, 220) surface.DrawRect(x + bw / 2 - 34, y + 64, 68, 22)
			surface.SetDrawColor(64, 64, 64) surface.DrawOutlinedRect(x + bw / 2 - 34, y + 64, 68, 22)
			draw.SimpleText("OK", "DermaDefault", x + bw / 2, y + 75, color_black, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
	for i = #texts, 1, -1 do
		local e = texts[i]
		local t = now - e.at
		if t > e.len then table.remove(texts, i)
		elseif Hash(math.floor(now * 16), i) > 0.06 then
			for k = 1, min(e.n, 1 + math.floor(t * 26)) do
				local jx = Hash(math.floor(now * 12), i + k) < 0.05 and rand(-14, 14) or 0
				local x, y = e.x * w + jx, e.y * h + (k - 1) * 14
				draw.SimpleText(e.t, "BudgetLabel", x + 1, y + 1, Color(0, 0, 0, 220))
				draw.SimpleText(e.t, "BudgetLabel", x, y, e.warn and YELLOW or RED)
			end
		end
	end
end

hook.Add("PostRenderVGUI", "FracEndGlitch", function()
	if not hg.FracEndShow() then
		if opened then opened, broke, texts, boxes, G = nil, nil, {}, {}, nil end
		return
	end
	local now = RealTime()
	if not opened then
		opened, nextText, nextG = now, now + 2.2, now + 1.2
		local M = hg.settingsUI and hg.settingsUI.Music
		if M then
			hg.BreakSong("roundend", function() local c = M.chans and M.chans.roundend return c and c.chan end, function() return hg.FracEndShow() end, 0.85)
		end
	end
	local cv = GetConVar("hg_frac_glitches")
	if cv and not cv:GetBool() then return end
	cam.Start2D()
	local ok, err = pcall(Draw, ScrW(), ScrH(), now)
	cam.End2D()
	if not ok and not broke then broke = true ErrorNoHalt("[frac end] " .. tostring(err) .. "\n") end
end)

concommand.Add("hg_frac_end_test", function()
	test = RealTime() + 30
	if hg.OpenRoundEndScreen and not IsValid(hg.FracRoundEndPanel) then hg.OpenRoundEndScreen({}, {}) end
end)