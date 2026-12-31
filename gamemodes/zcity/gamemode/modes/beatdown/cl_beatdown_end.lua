local MODE = MODE

-- Beatdown, the end: the winners stand on their own paint with their fists up, the one
-- who did the most of it in front, and beside them who came first and who came last.

local K = hg and hg.Kit
if not K then return end
-- (this file is read before sh_beatdown.lua, so the colours are looked up when needed)
local U, TEAMS = K.U, setmetatable({}, { __index = function(_, n) return MODE.BD_TEAMS and MODE.BD_TEAMS[n] end })
local S = MODE.BeatUI or { feed = {}, num = {} }
MODE.BeatUI = S
local clamp, floor, max, min, sin = math.Clamp, math.floor, math.max, math.min, math.sin

S.END = 13 -- seconds
local SONG = "fractured/music/beatdown_end.mp3"
local function Over() return MODE.BDActive() and zb.ROUND_STATE == 3 end
hg.RoundEndSongs = hg.RoundEndSongs or {}
hg.RoundEndSongs.beatdown = function() return Over() and hg.RoundMusic ~= nil and hg.RoundMusic.Playing(SONG) end
net.Receive("bd_end", function()
	if hg.RoundMusic then hg.RoundMusic.Play(SONG, { vol = 0.5, fade = 0.4, on = Over }) end
	local f = { at = RealTime(), order = {}, hits = {} }
	for i = 1, net.ReadUInt(3) do
		local t = { team = net.ReadUInt(3), lasted = net.ReadUInt(12), people = {}, kills = 0, deaths = 0, sum = {} }
		for j = 1, net.ReadUInt(6) do
			local p = { ent = net.ReadEntity(), name = net.ReadString(), kills = net.ReadUInt(8), deaths = net.ReadUInt(4) }
			t.people[j] = p
			for _, key in ipairs(MODE.BD_SUMS) do
				p[key] = net.ReadUInt(16)
				t.sum[key] = key == "best" and max(t.sum[key] or 0, p[key]) or (t.sum[key] or 0) + p[key]
			end
			t.kills, t.deaths = t.kills + p.kills, t.deaths + p.deaths
		end
		f.order[i] = t
	end
	f.took = net.ReadUInt(12)
	S.fin, S.intro, S.note, S.big, S.back = f, nil, nil, nil, nil
	local lines = {}
	if f.order[1] then lines[1] = "Won by " .. TEAMS[f.order[1].team].name end
	hg.RoundEndLines = { time = CurTime(), lines = lines }
	-- (no impact frames: the last one going down is a kill like any other)
	if hg.StopImpactFrames then hg.StopImpactFrames(0.7) end
	local won = f.order[1] and TEAMS[f.order[1].team]
	if won and S.Tint then S.Tint(won.col, 0.4, 1.6) end
end)

local function T(s) return hg.LangTranslate and hg.LangTranslate(s) or s end
local PLACE = { "1st", "2nd", "3rd", "4th" }

local function Board(f, t, x, y, w, h)
	local n = #f.order
	if n == 0 then return end
	-- how much room everybody gets
	local rows = 0
	for _, d in ipairs(f.order) do rows = rows + min(#d.people, 6) end
	local head, gap = U(66), U(20)
	local line = clamp((h - n * (head + gap)) / max(rows, 1), U(20), U(38))
	local cy = y
	local lp = LocalPlayer()
	for i, d in ipairs(f.order) do
		-- the last ones first
		local at = 1.9 + (n - i) * 0.45 + (i == 1 and 0.25 or 0)
		local s = t - at
		local people = min(#d.people, 6)
		local bh = head + people * line
		if s > 0 then
			if not f.hits[i] then f.hits[i] = true MODE.BeatSound(i == 1 and "win" or "place", i == 1 and 88 or 96 + i * 6, 0.9) end
			local k = K.Back(clamp(s / 0.3, 0, 1))
			local bx = x + (1 - k) * (w + U(200))
			local c = S.Paint(d.team)
			local first = i == 1
			K.Tilt(nil, bx + w / 2, cy + head / 2, first and -1.6 or (i % 2 == 0 and 0.7 or -0.7), 1)
			K.Paper(bx, cy + head * 0.45, w, bh - head * 0.45 + U(12), 20, 18, 17, 250, i * 4, 1.4)
			K.Stroke(bx - U(22), cy - U(6), w * 1.1, head * 1.18, 1, 0, 0, 0, 160)
			K.Stroke(bx - U(26), cy - U(12), w * 1.1, head * 1.18, 1, c.r, c.g, c.b, 255)
			local ink = S.InkOn(d.team, 255)
			draw.SimpleText(PLACE[i], "BD_Mid", bx + U(20), cy + head * 0.4, ink, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(hg.LangTranslate and hg.LangTranslate(TEAMS[d.team].name) or TEAMS[d.team].name, "BD_Mid", bx + U(128), cy + head * 0.4, ink, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			S.Fist(bx + w - U(92), cy + head * 0.42, U(40), ink.r, ink.g, ink.b, 255, -90)
			draw.SimpleText(d.kills, "BD_Mid", bx + w - U(24), cy + head * 0.4, ink, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			K.TiltEnd()
			for j = 1, people do
				local p = d.people[j]
				local pk = clamp((s - 0.2 - j * 0.06) / 0.2, 0, 1)
				local py = cy + head + (j - 0.5) * line
				local me = p.ent == lp
				local a = 255 * pk
				if me then K.Stroke(bx + U(8), py - line * 0.52, w * 0.98, line * 1.04, pk, 238, 230, 212, 235) end
				local v = me and 24 or first and 240 or 188
				local col = Color(v, v * 0.98, v * 0.94, a)
				local font = line > U(31) and "BD_Small" or "BD_Tiny"
				local wide = (MODE.BD_LIVES - 3) * line * 0.72
				draw.SimpleText(K.Fit(p.name, font, w - U(250) - wide), font, bx + U(26), py, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				draw.SimpleText(p.kills, font, bx + w - U(24), py, col, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
				-- lives spent, as marks
				for q = 1, MODE.BD_LIVES do
					local on = q > p.deaths
					S.Fist(bx + w - U(170) - wide + q * line * 0.72, py, line * 0.72, on and c.r or 70, on and c.g or 66, on and c.b or 62, a * (on and 1 or 0.7), 0)
				end
			end
		end
		cy = cy + bh + gap
	end
end

S.Board = Board

function S.DrawEnd(f, w, h)
	local t = RealTime() - f.at
	local win = f.order[1]
	if not win then return end
	-- then what everybody did (cl_beatdown_stats.lua)
	local over = t - S.END
	if over > 0.32 and S.DrawStats then S.DrawStats(f, over - 0.32, w, h) return end
	local c = S.Paint(win.team)
	local frame = floor(t * 8)
	-- thrown over the picture from below left
	local k = K.InOut((t - 0.3) / 0.35)
	if k <= 0 then return end
	if k < 1 then
		K.Tilt(nil, w / 2, h / 2, -12, 1.3)
		K.Sheet(-w * 0.3, h * 1.2 - k * h * 1.5, w * 1.6, h * 1.9, 10, 9, 9, 255, 3, false, U(60))
		K.Sheet(-w * 0.3, h * 1.3 - k * h * 1.5, w * 1.6, h * 1.9, c.r, c.g, c.b, 255, 7, false, U(60))
		K.TiltEnd()
		return
	end
	surface.SetDrawColor(c.r, c.g, c.b, 255)
	surface.DrawRect(0, 0, w, h)
	local cx, cy = w * 0.31, h * 0.5
	S.Rays(cx, cy, h * 0.3, w, 54, frame, 0.034, c.r * 0.6, c.g * 0.6, c.b * 0.6, 255)
	S.Rays(cx, cy, h * 0.46, w, 26, frame + 400, 0.02, 12, 10, 9, 255)
	-- the name of the colour behind them, from edge to edge
	local name = string.upper(hg.LangTranslate and hg.LangTranslate(TEAMS[win.team].name) or TEAMS[win.team].name)
	S.Slam(name, "BD_Title", cx, h * 0.19, t - 0.62, Color(250, 245, 232), { deep = U(16), shake = 26, tilt = -5 })
	if t > 0.62 and not f.hits.name then f.hits.name = true MODE.BeatSound("title", 80, 1) end
	K.Grad("d", 0, h * 0.6, w, h * 0.4, 0, 0, 0, 170)
	local list = {}
	for _, p in ipairs(win.people) do if IsValid(p.ent) then list[#list + 1] = p.ent end end
	-- the best of them steps in last
	S.Lineup(list, 0, h * 0.1, w * 0.62, h * 0.9, { tint = c, span = 74, z = 40, light = 1.45, rise = function(i)
		local at = i == 1 and 0.95 + min(#list, 6) * 0.1 or 0.8 + i * 0.1
		return K.Back(clamp((t - at) / 0.34, 0, 1))
	end })
	local top = win.people[1]
	local at = 1.3 + min(#list, 6) * 0.1
	if top and t > at then
		local s = t - at
		local tw = max(K.TextW(top.name, "BD_Big"), U(200))
		K.Stroke(cx - tw / 2 - U(80), h * 0.85 - U(58), tw + U(210), U(124), K.Out(s / 0.2), 12, 11, 10, 240)
		S.Slam(top.name, "BD_Big", cx, h * 0.85, s - 0.05, Color(250, 245, 232), { deep = U(5), tilt = -2 })
		local l = top.kills .. " " .. T(top.kills == 1 and "knockout" or "knockouts")
		K.Text(l, "BD_Sub", cx, h * 0.93, Color(250, 245, 232, 255 * clamp((s - 0.3) / 0.2, 0, 1)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	Board(f, t, w * 0.655, h * 0.075, w * 0.315, h * 0.84)
	local mine = hg.BeatdownTeam(LocalPlayer())
	if mine > 0 and t > 4.2 then
		local a = 255 * clamp((t - 4.2) / 0.4, 0, 1)
		K.Text(T(mine == win.team and "Your team is the last one standing" or "Your team did not make it"), "BD_Small", w * 0.655 + w * 0.315 / 2, h * 0.955, Color(250, 245, 232, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	K.Grain(0, 0, w, h, 14)
	if over > 0 and S.StatsWipe then S.StatsWipe(over / 0.32, w, h, true) end
end