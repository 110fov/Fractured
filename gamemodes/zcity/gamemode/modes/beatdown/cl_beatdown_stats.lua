local MODE = MODE

-- Beatdown, after the winners (cl_beatdown_end.lua): what every team did, added up next to each
-- other, then whoever did the most of something. The winners go on celebrating beside it: they
-- dance, do the robot, flex, wave. This mode has no cards at the end.

local K = hg and hg.Kit
if not K then return end
local U = K.U
local S = MODE.BeatUI or { feed = {}, num = {} }
MODE.BeatUI = S
local clamp, floor, max, min, sin = math.Clamp, math.floor, math.max, math.min, math.sin
local function T(s) return hg.LangTranslate and hg.LangTranslate(s) or s end
local WHITE = Color(250, 245, 232)
local PAGE = 11.5 -- seconds the teams are up, then the people

-- how they celebrate, one after the other. (The plain names, "taunt_dance", are only a layer that
-- fades in and out over nothing: at both ends of them people stood there with their arms out.
-- These are the whole movement; from one to the next S.Lineup turns one pose into the other.)
local ACTS = { "taunt_dance_base", "taunt_robot_base", "taunt_muscle_base", "gesture_wave_original", "taunt_cheer_base", "gesture_salute_original", "taunt_laugh_base", "gesture_bow_original", "taunt_persistence_base" }
local function Act(i, e)
	if not e.bdActs then
		e.bdActs = {}
		for n = 0, #ACTS - 1 do
			-- everybody starts with another one
			local seq = e:LookupSequence(ACTS[(i * 4 - 4 + n) % #ACTS + 1])
			if seq and seq > 0 then e.bdActs[#e.bdActs + 1] = seq end
		end
		e.bdActN = 1
	end
	if #e.bdActs == 0 then return end
	local seq = e.bdActs[e.bdActN]
	-- (the next one takes over while this one is still coming to rest)
	if e.bdAct == seq and e:GetCycle() >= 1 - 0.3 / max(e:SequenceDuration(seq), 1) then
		e.bdActN = e.bdActN % #e.bdActs + 1
		seq = e.bdActs[e.bdActN]
	end
	return seq
end

-- torn sheets across the picture. closing: they come, else they go
function S.StatsWipe(k, w, h, closing)
	k = K.InOut(k)
	local from = closing and (1 - k) * w * 1.5 or -k * w * 1.6
	K.Tilt(nil, w / 2, h / 2, -9, 1.25)
	K.Sheet(from - w * 0.2, -h * 0.3, w * 1.4, h * 1.7, 10, 9, 9, 255, 4, false, U(60))
	K.TiltEnd()
end

local function Time(n) return string.format("%d:%02d", floor(n / 60), n % 60) end
local ROWS = {
	{ "Knockouts", function(d) return d.kills end },
	{ "Hits landed", function(d) return d.sum.hits end },
	{ "Hits to the head", function(d) return d.sum.heads end },
	{ "Damage dealt", function(d) return d.sum.dealt end },
	{ "Damage taken", function(d) return d.sum.took end, low = true },
	{ "Longest combo", function(d) return d.sum.best end },
	{ "Powers used", function(d) return d.sum.used end },
	{ "Brought round", function(d) return d.sum.raised end },
	{ "Lives lost", function(d) return d.deaths end, low = true },
	{ "Lasted", function(d) return d.lasted end, say = Time },
}

local function Teams(f, t, x, y, w, h)
	local n = #f.order
	local head = U(78)
	local line = (h - head) / #ROWS
	local label = w * 0.29
	local col = (w - label) / n
	for i, d in ipairs(f.order) do
		local s = t - 0.25 - i * 0.12
		if s > 0 then
			local c, ink = S.Paint(d.team), S.InkOn(d.team, 255)
			local k = K.Back(s / 0.28)
			local cx = x + label + (i - 0.5) * col
			if not f.hits["col" .. i] then f.hits["col" .. i] = true MODE.BeatSound("place", 90 + i * 7, 0.7) end
			-- the one that won keeps its paint all the way down
			if i == 1 then
				surface.SetDrawColor(c.r, c.g, c.b, 46 * min(k, 1))
				surface.DrawRect(cx - col / 2 + U(6), y + head * 0.5, col - U(12), h - head * 0.5)
			end
			K.Tilt(nil, cx, y + head * 0.4, i % 2 == 0 and 1.4 or -1.4, k)
			K.Stroke(cx - col * 0.47, y, col * 1.02, head * 0.86, 1, c.r, c.g, c.b, 255)
			local name = T(MODE.BD_TEAMS[d.team].name)
			draw.SimpleText(name, K.TextW(name, "BD_Mid") > col - U(30) and "BD_Sub" or "BD_Mid", cx, y + head * 0.42, ink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			K.TiltEnd()
		end
	end
	for r, R in ipairs(ROWS) do
		local s = t - 0.7 - r * 0.16
		if s > 0 then
			if not f.hits["row" .. r] then f.hits["row" .. r] = true MODE.BeatSound("slam", 150 + r * 5, 0.22) end
			local cy = y + head + (r - 0.5) * line
			local k = K.Out(s / 0.25)
			if r % 2 == 1 then K.Stroke(x - U(10), cy - line * 0.46, w + U(30), line * 0.92, k, 34, 31, 29, 255) end
			draw.SimpleText(T(R[1]), "BD_Small", x + U(12) - (1 - k) * U(60), cy, Color(206, 198, 184, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			local best
			for _, d in ipairs(f.order) do local v = R[2](d) or 0 if not best or (R.low and v < best or not R.low and v > best) then best = v end end
			for i, d in ipairs(f.order) do
				local v = R[2](d) or 0
				-- counted up to it
				local now = floor(v * K.Out(s / 0.7) + 0.5)
				local cx = x + label + (i - 0.5) * col
				local top = v == best and n > 1 and (v > 0 or R.low)
				local text = R.say and R.say(now) or string.Comma(now)
				if top and s > 0.7 then
					local c = S.Paint(d.team)
					local tw = K.TextW(text, "BD_Mid")
					K.Stroke(cx - tw / 2 - U(16), cy + line * 0.28, tw + U(40), U(9), (s - 0.7) / 0.2, c.r, c.g, c.b, 255)
				end
				draw.SimpleText(text, top and "BD_Mid" or "BD_Sub", cx, cy, Color(250, 245, 232, (top and 255 or 190) * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
	end
end

local BESTS = {
	{ "Most knockouts", "kills", "knockouts" },
	{ "Hardest hitter", "dealt", "damage dealt" },
	{ "Longest combo", "best", "hits in a row" },
	{ "Head hunter", "heads", "hits to the head" },
	{ "Punching bag", "took", "damage taken" },
	{ "Show-off", "used", "powers used" },
	{ "Guardian", "raised", "brought round" },
}
local function People(f, t, x, y, w, h)
	if not f.best then
		f.best = {}
		for _, B in ipairs(BESTS) do
			local who, of
			for _, d in ipairs(f.order) do for _, p in ipairs(d.people) do if (p[B[2]] or 0) > (who and who[B[2]] or 0) then who, of = p, d.team end end end
			if who then f.best[#f.best + 1] = { B, who, of } end
		end
	end
	local line = h / max(#f.best, 5)
	for i, b in ipairs(f.best) do
		local s = t - 0.2 - i * 0.28
		if s > 0 then
			if not f.hits["best" .. i] then f.hits["best" .. i] = true MODE.BeatSound("place", 84 + i * 5, 0.8) end
			local B, p, team = b[1], b[2], b[3]
			local c, ink = S.Paint(team), S.InkOn(team, 255)
			local k = K.Back(s / 0.3)
			local cy = y + (i - 0.5) * line
			local bx = x + (1 - k) * w * 1.2
			draw.SimpleText(T(B[1]), "BD_Small", bx + U(8), cy - line * 0.3, Color(206, 198, 184), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			K.Tilt(nil, bx + w / 2, cy, i % 2 == 0 and 0.6 or -0.6, 1)
			K.Stroke(bx - U(12), cy - line * 0.13, w * 0.72, line * 0.56, 1, c.r, c.g, c.b, 255)
			draw.SimpleText(K.Fit(p.name, "BD_Mid", w * 0.6), "BD_Mid", bx + U(22), cy + line * 0.14, ink, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			K.TiltEnd()
			draw.SimpleText(string.Comma(floor(p[B[2]] * K.Out(s / 0.6) + 0.5)), "BD_Big", bx + w * 0.86, cy - line * 0.08, WHITE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(T(B[3]), "BD_Tiny", bx + w * 0.86, cy + line * 0.4, Color(206, 198, 184), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
end

function S.DrawStats(f, t, w, h)
	local win = f.order[1]
	local c = S.Paint(win.team)
	surface.SetDrawColor(c.r, c.g, c.b, 255)
	surface.DrawRect(0, 0, w, h)
	local left = w * 0.42
	local cx = left * 0.5
	S.Rays(cx, h * 0.52, h * 0.34, w, 40, floor(t * 6), 0.026, c.r * 0.66, c.g * 0.66, c.b * 0.66, 255)
	K.Grad("d", 0, h * 0.62, left, h * 0.38, 0, 0, 0, 150)
	local list = {}
	for _, p in ipairs(win.people) do if IsValid(p.ent) then list[#list + 1] = p.ent end end
	S.Lineup(list, 0, h * 0.13, left, h * 0.87, { tint = c, span = #list > 3 and 96 or 86, z = 40, spread = 26, light = 1.45, act = Act })
	S.Slam(T("WINNERS"), "BD_Huge", cx, h * 0.095, t - 0.3, WHITE, { deep = U(10), shake = 18, tilt = -4 })

	-- a black sheet with a torn side on the right
	K.Tilt(nil, w * 0.7, h / 2, 1.2, 1)
	surface.SetDrawColor(0, 0, 0, 120)
	surface.DrawRect(left - U(14), -h * 0.1, U(20), h * 1.2)
	surface.SetDrawColor(17, 15, 14, 255)
	surface.DrawRect(left, -h * 0.1, w * 0.7, h * 1.2)
	K.TiltEnd()
	local x, bw = left + U(70), w - left - U(130)
	local page = t < PAGE and 1 or 2
	local pt = page == 1 and t or t - PAGE
	S.Slam(T(page == 1 and "TEAM STATS" or "STANDOUTS"), "BD_Huge", x + bw / 2, h * 0.095, pt - 0.15, WHITE, { deep = U(8), shake = 14, tilt = -2 })
	if page == 1 then Teams(f, pt - 0.2, x, h * 0.18, bw, h * 0.7) else People(f, pt - 0.1, x, h * 0.18, bw, h * 0.7) end
	-- yours
	local lp, mine = LocalPlayer()
	for _, d in ipairs(f.order) do for _, p in ipairs(d.people) do if p.ent == lp then mine = p end end end
	if mine and t > 2.8 then
		local say = T("You") .. ":  " .. mine.kills .. " " .. T("knockouts") .. "   " .. mine.hits .. " " .. T("hits") .. "   " .. string.Comma(mine.dealt) .. " " .. T("damage dealt") .. "   " .. T("best combo") .. " " .. mine.best
		K.Text(K.Fit(say, "BD_Small", bw), "BD_Small", x + bw / 2, h * 0.935, Color(250, 245, 232, 255 * clamp((t - 2.8) / 0.4, 0, 1)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	K.Grain(0, 0, w, h, 12)
	if t < 0.35 then S.StatsWipe(t / 0.35, w, h, false) end
end