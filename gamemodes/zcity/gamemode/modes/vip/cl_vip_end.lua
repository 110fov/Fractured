local MODE = MODE

-- The VIP mode, the end. The VIP is dead: the last seconds once more, from the one who
-- did it, along with the bullet, and to the floor (homigrad/cl_killcam.lua). Then what
-- there is to know about it: every hit on the body, in order, point at one to see whose
-- it was. The VIP lives: their picture, and the three circles.

local K = hg and hg.Kit
if not K then return end
local U = K.U
local VIP, GUARD, KILLER = 1, 2, 3
local S = MODE.VipUI or { feed = {}, calls = {}, eyes = {} }
MODE.VipUI = S
local clamp, floor, max, min, sin, exp = math.Clamp, math.floor, math.max, math.min, math.sin, math.exp
local MID, LEFT, RIGHT = TEXT_ALIGN_CENTER, TEXT_ALIGN_LEFT, TEXT_ALIGN_RIGHT
local PARTS = { [HITGROUP_HEAD] = "Head", [HITGROUP_CHEST] = "Chest", [HITGROUP_STOMACH] = "Stomach", [HITGROUP_LEFTARM] = "Left arm", [HITGROUP_RIGHTARM] = "Right arm", [HITGROUP_LEFTLEG] = "Left leg", [HITGROUP_RIGHTLEG] = "Right leg" }
local SIL = { [HITGROUP_HEAD] = "head", [HITGROUP_CHEST] = "chest", [HITGROUP_STOMACH] = "stomach", [HITGROUP_LEFTARM] = "leftarm", [HITGROUP_RIGHTARM] = "rightarm", [HITGROUP_LEFTLEG] = "leftleg", [HITGROUP_RIGHTLEG] = "rightleg" }
local MATS = {}
for _, n in pairs(SIL) do MATS[n] = Material("frac_deathreport/sil_" .. n .. ".png") end
local SIL_L, SIL_T, SIL_W, SIL_H = 462.5, 60, 255, 672
local STATS = 12.5 -- seconds they stay
local ALIVE = 9

local function Metres(m) return m <= 1 and "point blank" or "from " .. m .. " m" end

net.Receive("vip_end", function()
	local f = { at = RealTime(), won = net.ReadUInt(2), why = net.ReadUInt(3) }
	f.vip, f.name = net.ReadEntity(), net.ReadString()
	f.by, f.byName = net.ReadEntity(), net.ReadString()
	f.death, f.hit = net.ReadFloat(), net.ReadFloat()
	f.took, f.done = net.ReadUInt(12), net.ReadUInt(3)
	f.hits, f.parts, f.from = {}, {}, {}
	for i = 1, net.ReadUInt(6) do
		local h = { group = net.ReadUInt(4), dmg = net.ReadUInt(12), n = net.ReadUInt(5), far = net.ReadUInt(8), x = net.ReadUInt(10), y = net.ReadUInt(10), kind = net.ReadString(), name = net.ReadString(), wep = net.ReadString(), t = net.ReadFloat(), pos = net.ReadVector(), dir = net.ReadNormal(), final = net.ReadBool() }
		h.wep = language.GetPhrase(h.wep)
		if not PARTS[h.group] then h.group = HITGROUP_CHEST end
		f.hits[i] = h
		f.parts[h.group] = (f.parts[h.group] or 0) + h.dmg
		if h.name ~= "" then f.from[h.name] = (f.from[h.name] or 0) + h.dmg end
		if h.final then f.last = h end
	end
	f.taken = net.ReadUInt(16)
	f.dealt, f.dealtAll = {}, 0
	for i = 1, net.ReadUInt(4) do
		f.dealt[i] = { net.ReadString(), net.ReadUInt(16), net.ReadBool() }
		f.dealtAll = f.dealtAll + f.dealt[i][2]
	end
	f.shots = {}
	for i = 1, net.ReadUInt(6) do f.shots[i] = { t = net.ReadFloat(), by = net.ReadEntity(), from = net.ReadVector(), to = net.ReadVector() } end

	S.fin, S.intro, S.offer, S.big, S.got = f, nil, nil, nil, nil
	S.finDone = nil
	S.wasState, S.wasDone = nil, nil
	S.Play(f)
	local lines = {}
	if f.why == 1 then
		lines[1] = "The VIP is dead"
		lines[2] = f.byName ~= "" and "Killed by " .. f.byName or "Nobody gets paid for that"
	else
		lines[1] = f.why == 5 and "The VIP left" or "The VIP is alive"
		if f.why == 2 then lines[2] = "All three circles done" elseif f.why == 3 then lines[2] = "No assassins left" end
	end
	hg.RoundEndLines = { time = CurTime(), lines = lines }
end)

-- also for "once more"
function S.Play(f)
	local ok, len
	if f.why == 1 and hg.KillCam and IsValid(f.vip) then
		ok, len = hg.KillCam.Start({ victim = f.vip, killer = f.by, hit = f.hit, death = f.death, shots = f.shots, hits = f.hits })
	end
	f.cam = ok or false
	f.startAt = RealTime()
	-- the numbers come up once they are down
	local statsAt = 0.6
	if ok then
		statsAt = len - 0.4
		for _, s in ipairs(hg.KillCam.play.segs) do if s.name == "fall" then statsAt = s.at + min(1.1, s.len * 0.6) elseif s.name == "death" then statsAt = s.at + min(2.1, s.len * 0.7) end end
	end
	f.statsAt = f.startAt + statsAt
	f.tick = {}
	f.over = f.why == 1 and f.statsAt + STATS or f.startAt + ALIVE
	S.MouseOff()
	timer.Create("VIP_EndScreen", f.over - RealTime(), 1, function()
		if S.fin ~= f then return end
		S.finDone = true
		S.MouseOff()
		if hg.KillCam then hg.KillCam.Stop() end
		if MODE.VipActive() and hg.OpenRoundEndScreen then hg.OpenRoundEndScreen({}, {}) end
	end)
end

local waitBefore = S.waitBefore == nil and hg.RoundEndWait or S.waitBefore or nil
S.waitBefore = waitBefore or false
hg.RoundEndWait = function()
	if MODE.VipActive() then return S.fin ~= nil and not S.finDone and RealTime() < S.fin.over + 1 end
	return waitBefore and waitBefore()
end

---------------------------------------------------------------------------
-- while it plays
---------------------------------------------------------------------------
local function Film(w, h, k)
	local bar = h * 0.105 * k
	surface.SetDrawColor(0, 0, 0, 255)
	surface.DrawRect(0, 0, w, bar)
	surface.DrawRect(0, h - bar, w, bar + 1)
end

local function DrawCam(f, w, h)
	local name, t, len, e, all, later = hg.KillCam.Phase()
	if not name then return end
	local P = hg.KillCam.play
	Film(w, h, K.Out(e / 0.4))
	K.Tunnel(w / 2, h / 2, h * 0.62, h * 0.66, 200, w, h)
	-- a cut: a white flash when it hits, otherwise a dark blink
	local cut = RealTime() - (P.cutAt or -9)
	if name == "hit" and cut < 0.12 then surface.SetDrawColor(255, 244, 232, 210 * (1 - cut / 0.12)) surface.DrawRect(0, 0, w, h)
	elseif cut < 0.16 then surface.SetDrawColor(0, 0, 0, 255 * (1 - cut / 0.16)) surface.DrawRect(0, 0, w, h) end
	if name == "killer" or name == "before" then
		local a = clamp(min(t / 0.25, (len - t) / 0.3), 0, 1)
		K.Text("The last seconds of", "VIP_Small", U(64), h * 0.105 + U(44), Color(210, 204, 192, 230 * a), LEFT, MID)
		K.Text(K.Say("vip_cam", f.name, 0.1, 0.7), "VIP_Big", U(60), h * 0.105 + U(96), S.Col(S.CHALK, 255 * a), LEFT, MID)
		if name == "killer" and f.byName ~= "" then
			local tw = K.TextW(f.byName, "VIP_Mid")
			local y = h * 0.895 - U(52)
			K.Stroke(U(44), y - U(32), tw + U(76), U(64), K.Out((t - 0.35) / 0.3), S.RED.r, S.RED.g, S.RED.b, 235 * a)
			draw.SimpleText(f.byName, "VIP_Mid", U(70), y - U(1), S.Col(S.CHALK, 255 * a * clamp((t - 0.45) / 0.2, 0, 1)), LEFT, MID)
		end
	elseif name == "hit" and f.last then
		local a = clamp(min((t - 0.15) / 0.12, (len - t) / 0.3), 0, 1)
		if a > 0 then
			local part = PARTS[f.last.group] or ""
			local tw = K.TextW(part, "VIP_Big")
			local y = h * 0.8
			K.Tilt(nil, w / 2, y, -2, 1 + (1 - K.Out((t - 0.15) / 0.14)) * 0.6)
			K.Stroke(w / 2 - tw / 2 - U(56), y - U(52), tw + U(130), U(104), 1, S.RED.r, S.RED.g, S.RED.b, 240 * a)
			draw.SimpleText(part, "VIP_Big", w / 2, y - U(2), S.Col(S.CHALK, 255 * a), MID, MID)
			K.TiltEnd()
		end
	elseif name == "death" and later and later > 0 and t < 2 then
		local a = clamp(min(t / 0.12, (2 - t) / 0.4), 0, 1)
		K.Text(K.Say("vip_later", later .. (later == 1 and " second later" or " seconds later"), 0, 0.4), "VIP_Mid", w / 2, h * 0.8, S.Col(S.CHALK, 255 * a), MID, MID)
	end
	if hg.KillCam.play then
		local x, y = w - U(64), h * 0.0525
		if e % 1.1 < 0.7 then K.Disc(x, y, U(8), S.RED.r, S.RED.g, S.RED.b, 255) end
		draw.SimpleText("Replay", "VIP_Small", x - U(20), y, Color(200, 195, 184), RIGHT, MID)
	end
end

---------------------------------------------------------------------------
-- the numbers
---------------------------------------------------------------------------
local function Row(x, y, w, label, val, a, col)
	draw.SimpleText(label, "VIP_Small", x, y, S.Col(S.INK, 210 * a), LEFT, MID)
	draw.SimpleText(val, "VIP_Sub", x + w, y, col and S.Col(col, 255 * a) or S.Col(S.INK, 255 * a), RIGHT, MID)
	surface.SetDrawColor(40, 36, 30, 60 * a)
	surface.DrawRect(x, y + U(19), w, 1)
end
local function Count(v, t) return math.Round(v * K.Out(clamp(t / 0.8, 0, 1))) end

local function DrawStats(f, t, w, h)
	local out = clamp((f.over - 0.45 - RealTime()) / 0.4, 0, 1)
	if not f.mouse and t > 0.4 then f.mouse = true S.mouse = true gui.EnableScreenClicker(true) end
	local mx, my = gui.MousePos()
	K.Grad("l", 0, 0, w * 0.5, h, 0, 0, 0, 190 * K.Out(t / 0.5) * out)
	K.Grad("r", w * 0.5, 0, w * 0.5, h, 0, 0, 0, 190 * K.Out(t / 0.5) * out)
	if f.hits[1] and not f.tick.slap then f.tick.slap = true S.Snd("physics/cardboard/cardboard_box_impact_hard3.wav", 84, 0.7) end

	-- left: where
	local k = K.Out(t / 0.42)
	local lw, lh = U(500), h * 0.76
	local lx, ly = U(56) - (1 - k) * (lw + U(120)) - (1 - out) * U(700), h * 0.12
	local hover
	K.Tilt(nil, lx + lw / 2, ly + lh / 2, -1.1, 1)
	K.Paper(lx, ly, lw, lh, 224, 218, 203, 255, 3, 1.6)
	draw.SimpleText("Where it hit", "VIP_Mid", lx + U(34), ly + U(48), S.INK, LEFT, MID)
	local hits = #f.hits
	local all = 0
	for _, x in ipairs(f.hits) do all = all + x.n end
	draw.SimpleText(all == 1 and "one hit" or all .. " hits", "VIP_Small", lx + lw - U(34), ly + U(52), S.Col(S.INK, 200), RIGHT, MID)
	local sc = (lh - U(150)) / SIL_H
	local ox, oy = lx + lw / 2 - SIL_W * sc / 2, ly + U(94)
	for g, n in pairs(SIL) do
		surface.SetMaterial(MATS[n])
		surface.SetDrawColor(58, 54, 50, 255)
		surface.DrawTexturedRect(ox, oy, SIL_W * sc, SIL_H * sc)
		local d = f.parts[g]
		if d then
			local seen = 0
			for i, x in ipairs(f.hits) do if x.group == g and t > 0.55 + i * min(0.13, 1.6 / hits) then seen = seen + x.dmg end end
			if seen > 0 then
				surface.SetDrawColor(178, 24, 18, clamp(70 + seen * 1.8, 70, 245))
				surface.DrawTexturedRect(ox, oy, SIL_W * sc, SIL_H * sc)
			end
		end
	end
	-- (where the mouse is on a sheet that lies a little askew: near enough)
	local placed = {}
	for i, x in ipairs(f.hits) do
		local at = 0.55 + i * min(0.13, 1.6 / hits)
		local p = clamp((t - at) / 0.12, 0, 1)
		if p > 0 then
			if not f.tick[i] then f.tick[i] = true if hits < 16 or i % 3 == 0 then S.Snd("physics/flesh/flesh_impact_bullet" .. math.random(5) .. ".wav", 120, 0.3) end end
			local dx, dy = ox + (x.x - SIL_L) * sc, oy + (x.y - SIL_T) * sc
			-- the same spot twice: beside it
			for _, o in ipairs(placed) do if math.abs(o[1] - dx) < U(13) and math.abs(o[2] - dy) < U(13) then dx = dx + U(14) end end
			placed[#placed + 1] = { dx, dy }
			local near = (mx - dx) ^ 2 + (my - dy) ^ 2
			if S.mouse and near < U(19) ^ 2 and (not hover or near < hover[2]) then hover = { i, near, dx, dy } end
			local r = U(x.final and 14 or 10) * (1 + (1 - p) * 1.6)
			K.Disc(dx, dy, r + U(2), 236, 230, 216, 255 * p)
			K.Disc(dx, dy, r, x.final and 196 or 34, x.final and 28 or 30, x.final and 20 or 27, 255 * p)
			draw.SimpleText(i, "VIP_Tiny", dx, dy - U(1), S.Col(S.CHALK, 255 * p), MID, MID)
		end
	end
	draw.SimpleText(hits > 0 and "Point at a hit" or "Nothing hit them", "VIP_Tiny", lx + lw / 2, ly + lh - U(28), S.Col(S.INK, 170), MID, MID)
	K.TiltEnd()

	-- right: who, and how much
	local rk = K.Out((t - 0.18) / 0.42)
	local rw, rh = U(560), h * 0.76
	local rx, ry = w - U(56) - rw + (1 - rk) * (rw + U(120)) + (1 - out) * U(700), h * 0.12
	K.Tilt(nil, rx + rw / 2, ry + rh / 2, 0.9, 1)
	K.Paper(rx, ry, rw, rh, 224, 218, 203, 255, 9, 1.6)
	local x, iw = rx + U(38), rw - U(76)
	local last = f.last
	draw.SimpleText(f.byName ~= "" and "Killed by" or "Cause of death", "VIP_Small", x, ry + U(42), S.Col(S.INK, 210), LEFT, MID)
	local kn = f.byName ~= "" and f.byName or last and last.kind or "Unknown"
	local sk = t - 0.75
	if sk > 0 then
		if not f.tick.name then f.tick.name = true S.Snd("physics/wood/wood_box_impact_hard3.wav", 78, 0.8) end
		kn = K.Fit(kn, "VIP_Big", iw)
		local tw = K.TextW(kn, "VIP_Big")
		K.Stroke(x - U(18), ry + U(58), tw + U(48), U(88), K.Out(sk / 0.18), S.RED.r, S.RED.g, S.RED.b, 255)
		draw.SimpleText(kn, "VIP_Big", x, ry + U(100), S.CHALK, LEFT, MID)
	end
	local y = ry + U(172)
	if last then
		local how = last.kind .. ", " .. string.lower(PARTS[last.group] or "")
		if last.wep ~= "" then how = last.wep .. ", " .. string.lower(PARTS[last.group] or "") .. ", " .. Metres(last.far) end
		draw.SimpleText(K.Fit(how, "VIP_Small", iw), "VIP_Small", x, y, S.Col(S.INK, 230), LEFT, MID)
		if f.death - last.t > 4 then draw.SimpleText("Lived on for " .. math.Round(f.death - last.t) .. " seconds after it", "VIP_Small", x, y + U(28), S.Col(S.INK, 190), LEFT, MID) y = y + U(28) end
	end
	y = y + U(50)
	Row(x, y, iw, "Damage taken", Count(f.taken, t - 0.6), 1, S.RED)
	Row(x, y + U(44), iw, "Damage dealt", Count(f.dealtAll, t - 0.7), 1, Color(22, 82, 176))
	Row(x, y + U(88), iw, "Circles done", f.done .. " of " .. (MODE.VIP_SPOTS or 3), 1)
	Row(x, y + U(132), iw, "Lasted", S.Clock(f.took), 1)
	y = y + U(178)
	-- who had a part in it, and how large
	local list = {}
	for n, d in pairs(f.from) do list[#list + 1] = { n, d } end
	table.sort(list, function(a, b) return a[2] > b[2] end)
	local room = ry + rh - U(38)
	if #list > 0 then
		draw.SimpleText("Hit by", "VIP_Sub", x, y, S.INK, LEFT, MID)
		y = y + U(34)
		for i, e in ipairs(list) do
			if y > room - (#f.dealt > 0 and U(130) or 0) then break end
			local g = K.Out((t - 1 - i * 0.12) / 0.5)
			local mine = e[1] == f.byName
			K.Stroke(x - U(8), y - U(15), (iw + U(16)) * e[2] / max(list[1][2], 1), U(31), g, mine and 196 or 120, mine and 40 or 112, mine and 30 or 100, mine and 205 or 110)
			draw.SimpleText(K.Fit(e[1], "VIP_Small", iw - U(90)), "VIP_Small", x, y, S.Col(S.INK, 245 * g), LEFT, MID)
			draw.SimpleText(e[2], "VIP_Small", x + iw, y, S.Col(S.INK, 245 * g), RIGHT, MID)
			y = y + U(35)
		end
		y = y + U(12)
	end
	if #f.dealt > 0 and y < room - U(50) then
		draw.SimpleText("Hit back", "VIP_Sub", x, y, S.INK, LEFT, MID)
		y = y + U(34)
		for i, e in ipairs(f.dealt) do
			if y > room then break end
			local g = clamp((t - 1.3 - i * 0.1) / 0.3, 0, 1)
			draw.SimpleText(K.Fit(e[1], "VIP_Small", iw - U(150)), "VIP_Small", x, y, S.Col(S.INK, 235 * g), LEFT, MID)
			draw.SimpleText(e[2] .. (e[3] and ", dead" or ""), "VIP_Small", x + iw, y, S.Col(S.INK, 235 * g), RIGHT, MID)
			y = y + U(32)
		end
	end
	K.TiltEnd()

	-- the one you point at
	if hover then
		local e = f.hits[hover[1]]
		if f.hov ~= hover[1] then f.hov = hover[1] S.Snd("physics/cardboard/cardboard_box_impact_soft2.wav", 150, 0.25) end
		local l1 = hover[1] .. ".  " .. PARTS[e.group] .. ",  " .. e.dmg .. " damage" .. (e.n > 1 and " (" .. e.n .. " pellets)" or "")
		local l2 = e.name ~= "" and e.name .. (e.wep ~= "" and ", " .. e.wep or "") .. ", " .. Metres(e.far) or e.kind
		local l3 = e.final and "This is the one that killed them" or nil
		local bw = max(K.TextW(l1, "VIP_Small"), K.TextW(l2, "VIP_Small"), l3 and K.TextW(l3, "VIP_Small") or 0) + U(56)
		local bh = U(l3 and 122 or 92)
		local bx, by = hover[3] + U(34), hover[4] - bh / 2
		K.Plate(bx, by, bw, bh, 250, hover[1])
		draw.SimpleText(l1, "VIP_Small", bx + U(26), by + U(31), S.CHALK, LEFT, MID)
		draw.SimpleText(l2, "VIP_Small", bx + U(26), by + U(61), Color(190, 184, 172), LEFT, MID)
		if l3 then draw.SimpleText(l3, "VIP_Small", bx + U(26), by + U(91), Color(226, 104, 88), LEFT, MID) end
	else
		f.hov = nil
	end
	if f.cam and not f.again and t > 1.6 then
		local a = 255 * clamp((t - 1.6) / 0.3, 0, 1) * out
		local kw = K.Key(w / 2 - U(78), h * 0.93, "R", a) or U(40)
		K.Text("See it once more", "VIP_Small", w / 2 - U(78) + kw + U(16), h * 0.93 + U(2), S.Col(S.CHALK, a), LEFT, MID)
		if input.IsKeyDown(KEY_R) and not vgui.GetKeyboardFocus() then
			f.again = true -- once: the next round is waiting
			S.Play(f)
		end
	end
end

---------------------------------------------------------------------------
-- the VIP lives
---------------------------------------------------------------------------
local WHY = { [2] = "Three circles, and gone", [3] = "Nobody is left who could do it", [4] = "On their own, but alive", [6] = "The time is over, and they are still breathing" }
local function DrawAlive(f, t, w, h)
	local k = K.InOut(t / 0.45)
	K.Sheet(-U(20), h * (1 - k) * 1.1, w + U(40), h * 1.2, 20, 74, 158, 255, 4, false, U(60))
	if k < 1 then return end
	local cx, cy = w * 0.34, h * 0.5
	K.Glow(cx, cy, h * 0.75, h * 0.75, 96, 166, 255, 150)
	K.Grad("d", 0, h * 0.5, w, h * 0.5, 4, 16, 44, 210)
	-- those who saw to it, behind
	local list = {}
	for _, p in player.Iterator() do if hg.VipSide(p) == GUARD then list[#list + 1] = p end end
	local pk = K.Back(clamp((t - 0.35) / 0.4, 0, 1))
	if IsValid(f.vip) then
		K.Person(cx - h * 0.42, h * 0.08 + (1 - pk) * h * 0.4, h * 0.84, h * 0.92, { ply = f.vip, yaw = 14 + sin(t * 0.6) * 7, span = 60, z = 44, light = 1.5 * clamp((t - 0.35) / 0.25, 0, 1), tint = Color(140, 190, 255), look = true })
	end
	K.Grad("d", 0, h * 0.7, w, h * 0.3, 4, 16, 44, 255)
	local x = w * 0.57
	local st = t - 0.6
	if st > 0 then
		if not f.tick.t then f.tick.t = true S.Snd("physics/wood/wood_box_impact_hard3.wav", 76, 0.9) end
		K.Tilt(nil, x + U(250), h * 0.32, -2, 1 + (1 - K.Out(st / 0.14)) * 0.7)
		draw.SimpleText("STILL", "VIP_Title", x + U(5), h * 0.24 + U(6), Color(4, 14, 36, 190), LEFT, MID)
		draw.SimpleText("STILL", "VIP_Title", x, h * 0.24, S.CHALK, LEFT, MID)
		draw.SimpleText("ALIVE", "VIP_Title", x + U(5), h * 0.39 + U(6), Color(4, 14, 36, 190), LEFT, MID)
		draw.SimpleText("ALIVE", "VIP_Title", x, h * 0.39, S.CHALK, LEFT, MID)
		K.TiltEnd()
	end
	local a = clamp((t - 1.1) / 0.3, 0, 1)
	draw.SimpleText(K.Say("vip_alive", f.name, 0, 0.6), "VIP_Big", x, h * 0.535, Color(170, 208, 255, 255 * a), LEFT, MID)
	draw.SimpleText(WHY[f.why] or "", "VIP_Sub", x, h * 0.6, S.Col(S.CHALK, 235 * a), LEFT, MID)
	for i = 1, MODE.VIP_SPOTS or 3 do
		local p = K.Back(clamp((t - 1.4 - i * 0.16) / 0.25, 0, 1))
		local px, py, r = x + U(44) + (i - 1) * U(104), h * 0.7, U(38) * p
		if p > 0 then
			S.Arc(px, py, r, U(5), 0, 360, S.CHALK.r, S.CHALK.g, S.CHALK.b, 255)
			if i <= f.done then K.Tick(px - U(20), py - U(20), U(40), S.CHALK.r, S.CHALK.g, S.CHALK.b, 255, clamp((t - 1.6 - i * 0.16) / 0.2, 0, 1)) end
		end
	end
	local b = clamp((t - 2.2) / 0.3, 0, 1)
	local l = "Took " .. f.taken .. " damage, dealt " .. f.dealtAll
	draw.SimpleText(l, "VIP_Small", x, h * 0.785, S.Col(S.CHALK, 225 * b), LEFT, MID)
	local alive = 0
	for _, p in ipairs(list) do if p:Alive() then alive = alive + 1 end end
	if #list > 0 then draw.SimpleText(alive .. " of " .. #list .. (#list == 1 and " bodyguard" or " bodyguards") .. " still standing", "VIP_Small", x, h * 0.82, S.Col(S.CHALK, 225 * b), LEFT, MID) end
	local mine = hg.VipTeam(LocalPlayer())
	if mine > 0 then draw.SimpleText(mine == 1 and "You won" or "You lost", "VIP_Mid", x, h * 0.88, S.Col(S.CHALK, 255 * b), LEFT, MID) end
	K.Grain(0, 0, w, h, 14)
end

function S.DrawEnd(f, w, h)
	if S.finDone then return end
	local now = RealTime()
	if f.why ~= 1 then
		if f.why ~= 5 then DrawAlive(f, now - f.startAt, w, h) end
		return
	end
	K.Grain(0, 0, w, h, 12)
	if f.cam and hg.KillCam.play then DrawCam(f, w, h)
	elseif not f.cam then surface.SetDrawColor(8, 8, 9, 235) surface.DrawRect(0, 0, w, h) end
	if now > f.statsAt then DrawStats(f, now - f.statsAt, w, h) end
end