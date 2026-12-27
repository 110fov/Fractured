local MODE = MODE
local K = hg.Kit
local U = K.U

local base = zb.modes and zb.modes.hmcd
if base then
	if base.TypeNames then base.TypeNames.rivals = "Rivals" end
	if base.TypeSounds then base.TypeSounds.rivals = { "snd_jack_hmcd_psycho.mp3", "snd_jack_hmcd_shining.mp3" } end
	base.TypeObjectives = base.TypeObjectives or {}
	base.TypeObjectives.rivals = {
		traitor = {
			objective = "Kill more people than they do. You don't know who it is, and they don't know it is you.",
			name = "a Murderer", color1 = Color(190, 0, 0), color2 = Color(190, 0, 0),
		},
		gunner = {
			objective = "Two murderers this time, and they are not working together. You will have to be an extra lookout this round.",
			name = "the Hero", color1 = Color(0, 120, 190), color2 = Color(158, 0, 190),
		},
		innocent = {
			objective = "Two murderers are here, and they are counting. Don't be a number for either of them.",
			name = "a Bystander", color1 = Color(0, 120, 190),
		},
	}
end

local RED, PALE, GREY, DIM = Color(190, 34, 28), Color(228, 224, 214), Color(166, 160, 150), Color(120, 115, 108)

K.Fonts("rivals", function(mk)
	mk("Riv_Score", 78, 400, K.HEAD)
	mk("Riv_Big", 104, 400, K.HEAD)
	mk("Riv_Head", 36, 400, K.HEAD)
	mk("Riv_Name", 22, 400)
	mk("Riv_Text", 20, 400)
	mk("Riv_Small", 17, 400)
end)

hg.RivalsState = hg.RivalsState or {}
local S = hg.RivalsState

local function Active()
	local round = CurrentRound and CurrentRound()
	return round and round.name == "rivals" or false
end
local function Alpha(c, a) return Color(c.r, c.g, c.b, a) end

-- somebody nobody knows: only a shape, never quite still. bad = how broken (0..1)
local SHAPES = { "models/player/group01/male_07.mdl", "models/player/group01/female_02.mdl", "models/player/group01/male_02.mdl", "models/player/group01/female_04.mdl" }
local function Shade(x, y, w, h, o, bad, seed)
	local t = RealTime()
	local slot = math.floor(t / 0.62)
	-- every now and then it slips a lot, and is somebody else afterwards
	local since = t / 0.62 - slot
	if K.Hash(slot, seed or 1) > 0.55 and since < 0.4 then bad = math.max(bad, 0.62 * (1 - since / 0.4)) end
	local who = 1 + math.floor(K.Hash(math.floor((slot + 1) / 3), (seed or 1) + 5) * #SHAPES)
	o.dark, o.model = true, SHAPES[math.min(who, #SHAPES)]
	K.PersonIn((1 - math.max(bad, 0.02)) * 0.95, x, y, w, h, o)
end

---------------------------------------------------------------------------
-- the start
---------------------------------------------------------------------------
-- you on the left, and on the right somebody you have never seen
local function MurdererIntro(t, len, goal, lines)
	local w, h = ScrW(), ScrH()
	local open = K.IntroOpen(t, len)
	if open >= 1 then return end
	local a = 1 - math.Clamp((t - (len - K.INTRO_OPEN - 0.3)) / 0.35, 0, 1)
	local old = DisableClipping(true)
	if open > 0 then
		
		K.Reveal(open)
	else
		surface.SetDrawColor(0, 0, 0, 255)
		surface.DrawRect(0, 0, w, h)
	end
	if a > 0 then
		local k = K.InOut((t - 0.25) / 1.1) * a
		if k > 0 then
			K.Glow(w * 0.2, h * 0.46, w * 0.26, h * 0.72, 196, 176, 150, 40 * k)
			K.Person(0, 0, w * 0.42, h, { light = k, yaw = 58 - t, head = 14, span = 60, z = 46, tint = RED })
		end
		local r = K.InOut((t - 1.0) / 0.5) * a
		if r > 0 then
			local pulse = 0.85 + 0.15 * math.sin(RealTime() * 3.1)
			K.Glow(w * 0.8, h * 0.44, w * 0.27, h * 0.74, 176, 22, 16, 120 * r * pulse)
			K.Glow(w * 0.8, h * 0.3, w * 0.12, h * 0.32, 214, 60, 44, 70 * r * pulse)
			Shade(w * 0.58, 0, w * 0.42, h, { light = r, yaw = -58 + t, head = -14, span = 60, z = 46, blend = r }, t < 1.8 and 0.7 or 0.17, 3)
		end
		K.Grad("d", 0, h * 0.6, w, h * 0.4, 0, 0, 0, 255 * a)

		local ta, tb = K.TextW("Homicide", "FracK_Title"), K.TextW("Rivals", "FracK_Large")
		local ttx = w / 2 - (ta + U(26) + tb) / 2
		K.PaintIn("Homicide", "FracK_Title", ttx, h * 0.13, Alpha(PALE, 255 * a), K.Out((t - 0.15) / 0.5), 1)
		K.PaintIn("Rivals", "FracK_Large", ttx + ta + U(26), h * 0.13 + U(6), Alpha(RED, 255 * a), K.Out((t - 0.4) / 0.5), 2)

		local y = h * 0.665
		local font = "FracK_Huge"
		local role = "Murderer"
		local rw, rh = K.TextW(role, font), draw.GetFontHeight(font)
		local x = w * 0.075
		draw.SimpleText("You are", "FracK_Large", x + U(4), y - rh * 0.72, Alpha(GREY, 255 * a * K.Out((t - 0.6) / 0.5)), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
		local bk = K.InOut((t - 0.75) / 0.5)
		if bk > 0 then
			K.Stroke(x - U(46), y - rh * 0.6, rw * 1.3 + U(120), rh * 1.2, bk, 168, 26, 20, 255 * a)
			render.SetScissorRect(0, 0, x - U(46) + (rw * 1.3 + U(120)) * bk, h, true)
			draw.SimpleText(role, font, x, y, Color(240, 236, 228, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			render.SetScissorRect(0, 0, 0, 0, false)
		end
		if t > 1.35 then
			local so = "So are they"
			draw.SimpleText(K.Say("riv_so", so, 0, 0.6), "FracK_Title", w * 0.925, y + U(10), Alpha(PALE, 255 * a * K.Out((t - 1.35) / 0.4)), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
		local gk = K.Out((t - 1.7) / 0.6)
		local gy = y + rh * 0.66
		local rows = K.Wrap(goal, "FracK_Large", w * 0.62)
		for i, row in ipairs(rows) do
			draw.SimpleText(row, "FracK_Large", x + U(2), gy + (i - 1) * U(38), Color(214, 210, 202, 255 * a * gk), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
		gy = gy + #rows * U(38) + U(6)
		for i, ln in ipairs(lines) do
			draw.SimpleText(ln, "FracK_Text", x + U(2), gy + (i - 1) * U(30), Alpha(GREY, 255 * a * gk), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
		K.Grain(0, 0, w, h, 9 * a)
	end
	DisableClipping(old)
end

-- the two of them, behind whoever it is they are after
local function TwoShades(k, w, h)
	K.Glow(w * 0.6, h * 0.4, w * 0.12, h * 0.42, 170, 24, 18, 110 * k)
	K.Glow(w * 0.93, h * 0.4, w * 0.12, h * 0.42, 170, 24, 18, 110 * k)
	Shade(w * 0.45, h * 0.06, w * 0.3, h * 0.94, { light = k, yaw = 34, head = 20, span = 70, z = 44, blend = k }, 0.14, 3)
	Shade(w * 0.78, h * 0.06, w * 0.3, h * 0.94, { light = k, yaw = -34, head = -20, span = 70, z = 44, blend = k }, 0.14, 8)
end

function MODE:HUDPaint()
	local lply = LocalPlayer()
	if not base or base.Type ~= "rivals" or lply:Team() == TEAM_SPECTATOR then return end
	local stop = base.DynamicFadeScreenEndTime
	if not stop then return end
	if S.introStop ~= stop then
		-- a new round: the last one's ending is over
		if S.fin then hg.RivalsReset() end
		S.introStop, S.introAt = stop, CurTime()
	end
	local len = stop - S.introAt + (base.RoleEndedChosingState and 1.4 or 0.4)
	local t = CurTime() - S.introAt
	if t < 0 or t >= len then return end
	base.IntroShown = CurTime()
	local objs = base.TypeObjectives.rivals
	local mine = lply.isTraitor and objs.traitor or lply.isGunner and objs.gunner or objs.innocent
	local goal = base.RoleEndedChosingState and mine.objective or "Round is starting..."

	local lines = {}
	local sub = lply.SubRole and lply.SubRole ~= "" and base.SubRoles and base.SubRoles[lply.SubRole]
	if sub and sub.Name then lines[#lines + 1] = sub.Name end
	local job = hg.occs and hg.occs.DisplayName and hg.occs.DisplayName(lply)
	if job then lines[#lines + 1] = "Occupation: " .. job end

	if lply.isTraitor then MurdererIntro(t, len, goal, lines) return end

	local hero = lply.isGunner
	local rows = {}
	for _, ln in ipairs(lines) do rows[#rows + 1] = { text = ln, col = GREY, small = true } end
	if hero then table.insert(rows, 1, { text = "Extra lookout", col = PALE }) end
	K.Intro(t, {
		len = len, title = "Homicide", kind = "Rivals", role = hero and "Hero" or "Bystander",
		col = mine.color1, lines = rows, goal = goal, behind = TwoShades,
	})
	if hero and base.RoleEndedChosingState then
		local a = K.Out((t - 1.5) / 0.6) * (1 - math.Clamp((t - (len - K.INTRO_OPEN - 0.3)) / 0.35, 0, 1))
		if a > 0 then
			local w, h = ScrW(), ScrH()
			local mw, mh = w * 0.17, h * 0.17
			local x, y = w * 0.36, h * 0.545
			K.Glow(x + mw / 2, y + mh / 2, mw * 0.7, mh * 0.8, 200, 190, 170, 40 * a)
			K.Model(K.WeaponModel("weapon_px4beretta"), x, y, mw, mh, { yaw = -14 + t * 2.4, light = a, alpha = a })
			draw.SimpleText("A Beretta, on top of what you brought", "FracK_Small", x + mw / 2, y + mh + U(4), Alpha(GREY, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end
	end
end

---------------------------------------------------------------------------
-- what comes in
---------------------------------------------------------------------------
function hg.RivalsReset()
	local keepStop, keepAt = S.introStop, S.introAt
	table.Empty(S)
	S.introStop, S.introAt = keepStop, keepAt
	timer.Remove("Rivals_EndScreen")
end
hook.Add("ZB_PreRoundStart", "Rivals_Clear", hg.RivalsReset)

net.Receive("rival_start", function()
	hg.RivalsReset()
	S.names, S.clues, S.me, S.them = {}, {}, 0, 0
	for i = 1, net.ReadUInt(7) do S.names[i] = { ply = net.ReadEntity(), name = net.ReadString() } end
	S.nextAt = net.ReadFloat()
	S.began = RealTime()
	S.on = true
	-- open the whole round, unless it gets closed
	hg.FracTraitorPinned = true
end)

net.Receive("rival_score", function()
	if not S.on then return end
	local me, them, who, pts = net.ReadUInt(8), net.ReadUInt(8), net.ReadString(), net.ReadUInt(3)
	local victim = net.ReadEntity()
	-- (the other one would have been announced: whoever you killed was not it)
	if pts == 1 then for _, n in ipairs(S.names) do if n.ply == victim and not n.out then n.out = RealTime() + 0.5 end end end
	if me ~= S.me then S.meAt = RealTime() end
	if them ~= S.them then S.themAt = RealTime() end
	S.me, S.them = me, them
	if pts > 0 then
		S.note = { big = "+" .. pts, text = pts > 1 and who .. ". That was the other one." or who, at = RealTime(), good = true }
		surface.PlaySound("buttons/blip1.wav")
	else
		S.note = { big = tostring(them), text = them == 1 and "They got their first one" or "They got another one", at = RealTime() }
		surface.PlaySound("ambient/levels/citadel/weapon_disintegrate4.wav")
	end
end)

net.Receive("rival_clue", function()
	if not S.on then return end
	local c = { text = net.ReadString(), at = RealTime() }
	for i = 1, net.ReadUInt(7) do
		local p = net.ReadEntity()
		for _, n in ipairs(S.names) do if n.ply == p and not n.out then n.out = RealTime() + 0.6 + i * 0.12 end end
	end
	c.careless = net.ReadBool()
	S.nextAt = net.ReadFloat()
	-- where they are is only worth something for a moment: the new one takes the old one's place
	c.where = string.sub(c.text, 1, 9) == "Right now"
	if c.where then for i = #S.clues, 1, -1 do if S.clues[i].where then table.remove(S.clues, i) end end end
	table.insert(S.clues, 1, c)
	S.clueAt = RealTime()
	surface.PlaySound("physics/cardboard/cardboard_box_impact_soft" .. math.random(1, 4) .. ".wav")
end)

net.Receive("rival_down", function()
	if not S.on then return end
	local p, name, score, mine = net.ReadEntity(), net.ReadString(), net.ReadUInt(8), net.ReadBool()
	S.them = score
	S.down = { name = name, mine = mine, at = RealTime() }
	for _, n in ipairs(S.names) do if (IsValid(p) and n.ply ~= p or not IsValid(p) and n.name ~= name) and not n.out then n.out = RealTime() end end
end)

net.Receive("rival_show", function()
	if not S.on then return end
	S.show = { ply = net.ReadEntity(), name = net.ReadString(), stop = net.ReadFloat(), at = RealTime() }
	for _, n in ipairs(S.names) do if n.ply ~= S.show.ply and not n.out then n.out = RealTime() end end
	surface.PlaySound("ambient/alarms/warningbell1.wav")
end)

net.Receive("rival_pos", function()
	local v = net.ReadVector()
	if S.show then S.show.pos = v end
end)

---------------------------------------------------------------------------
-- F4: what you know about them
---------------------------------------------------------------------------
local function Applies()
	local ply = LocalPlayer()
	return S.on and not S.fin and Active() and IsValid(ply) and ply:Alive() and ply.isTraitor and true or false
end
hg.FracTraitorPanelOwners = hg.FracTraitorPanelOwners or {}
hg.FracTraitorPanelOwners.rivals = Applies

local slide = 1
hook.Add("Think", "Rivals_Slide", function()
	if not Applies() then slide = 1 return end
	local want = (hg.FracTraitorPanelShown and hg.FracTraitorPanelShown()) and 0 or 1
	slide = Lerp(math.min(1, RealFrameTime() * 11), slide, want)
end)

local function DrawPage()
	if not Applies() or slide > 0.985 then return end
	local now = RealTime()
	local W, pad = U(348), U(22)
	local inner = W - pad * 2

	-- measure first: the paper is as long as what is written on it
	local rows = {}
	local used = 0
	for i, c in ipairs(S.clues) do
		if c.where and not c.old and now - c.at > 10 then
			c.old, c.rows = true, nil
			c.text = string.gsub(c.text, "^Right now they are", "A moment ago they were")
		end
		c.rows = c.rows or K.Wrap(c.text, "Riv_Text", inner - U(18))
		local ch = #c.rows * U(23) + U(9)
		if i > 6 or used + ch > U(236) then break end
		used = used + ch
		rows[i] = c
	end
	local names = {}
	for _, n in ipairs(S.names) do names[#names + 1] = n end
	local two = #names > 8
	local perCol = math.min(two and math.ceil(#names / 2) or #names, 12)
	local listH = perCol * U(24)
	local H = pad + U(40) + U(92) + U(30) + math.max(used, U(30)) + U(16) + U(28) + listH + U(38) + pad * 0.5

	local x = math.floor(U(26) - slide * (W + U(60)))
	local y = math.floor(ScrH() * 0.47 - H / 2)
	K.Paper(x, y, W, H, 21, 19, 18, 244, 5, 1.1)

	local tx, right, cy = x + pad, x + W - pad, y + pad
	draw.SimpleText("The other one", "Riv_Head", tx - U(1), cy - U(6), PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	local kw = K.Key(right - U(38), cy, "F4", 220)
	cy = cy + U(40)

	-- the score
	local mid = x + W / 2
	local function Num(v, at, cx, col, who)
		local p = at and math.Clamp((now - at) / 0.9, 0, 1) or 1
		local lit = 1 - p
		if lit > 0 then K.Glow(cx, cy + U(40), U(90), U(60), col.r, col.g, col.b, 130 * lit) end
		draw.SimpleText(v, "Riv_Score", cx, cy + U(38) - U(6) * lit, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(who, "Riv_Small", cx, cy + U(74), GREY, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	Num(S.me, S.meAt, tx + inner * 0.25, PALE, "You")
	Num(S.them, S.themAt, tx + inner * 0.75, RED, "Them")
	K.Line(mid + U(5), cy + U(16), mid - U(5), cy + U(62), U(2), 120, 112, 102, 150)
	cy = cy + U(92)

	-- clues, newest first
	draw.SimpleText("What you know", "Riv_Small", tx, cy, DIM, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	if S.down then
		draw.SimpleText("dead", "Riv_Small", right, cy, RED, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	elseif S.nextAt and not S.show then
		local left = math.max(0, math.ceil(S.nextAt - CurTime()))
		draw.SimpleText("next in " .. left .. " s", "Riv_Small", right, cy, DIM, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	end
	cy = cy + U(27)
	local top = cy
	if #rows == 0 then
		draw.SimpleText("Nothing yet.", "Riv_Text", tx, cy, GREY, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
	for i, c in ipairs(rows) do
		local fresh = 1 - math.Clamp((now - c.at - 2.5) / 3, 0, 1)
		local v = i == 1 and 1 or math.max(0.86 - i * 0.07, 0.5)
		local col = Color(Lerp(fresh, 206 * v, 240), Lerp(fresh, 201 * v, 226), Lerp(fresh, 190 * v, 206))
		K.Line(tx + U(1), cy + U(12), tx + U(9), cy + U(11), U(2), RED.r, RED.g, RED.b, 120 + 135 * fresh)
		for j, row in ipairs(c.rows) do
			local text = now - c.at < 2 and K.Say("riv_c" .. math.floor(c.at * 10) .. j, row, (j - 1) * 0.25, 0.5) or row
			draw.SimpleText(text, "Riv_Text", tx + U(18), cy, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			cy = cy + U(23)
		end
		cy = cy + U(9)
	end
	cy = top + math.max(used, U(30)) + U(12)

	-- who it can still be
	local still = 0
	for _, n in ipairs(names) do if not n.out then still = still + 1 end end
	draw.SimpleText("Who it could be", "Riv_Small", tx, cy, DIM, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(still .. " of " .. #names, "Riv_Small", right, cy, DIM, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	cy = cy + U(28)
	local colW = two and inner / 2 or inner
	for i, n in ipairs(names) do
		if i > perCol * 2 then break end
		local col = math.floor((i - 1) / perCol)
		local nx, ny = tx + col * colW, cy + ((i - 1) % perCol) * U(24)
		n.fit = n.fit or K.Fit(n.name, "Riv_Name", colW - U(10))
		local k = n.out and math.Clamp((now - n.out) / 0.3, 0, 1) or 0
		draw.SimpleText(n.fit, "Riv_Name", nx, ny, k > 0 and Color(112, 107, 100) or PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		if k > 0 then
			local tw = K.TextW(n.fit, "Riv_Name") + U(6)
			K.Line(nx - U(3), ny + U(14), nx - U(3) + tw * k, ny + U(14) - U(3) * (K.Hash(i, 4) - 0.3) * k, U(2.4), 168, 34, 26, 225)
		end
	end
	cy = cy + listH + U(8)
	draw.SimpleText("Killing them counts double.", "Riv_Small", tx, cy, DIM, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
end

-- a short word in the middle of things
local function DrawNotes(w, h)
	local now = RealTime()
	local n = S.note
	if n and now - n.at < 2.8 then
		local t = now - n.at
		local a = math.min(K.Out(t / 0.25), 1 - math.Clamp((t - 2.2) / 0.6, 0, 1))
		local y = h * 0.76
		local bw, tw = K.TextW(n.big, "Riv_Score"), K.TextW(n.text, "FracK_Large")
		local x = w / 2 - (bw + tw + U(22)) / 2
		K.Stroke(x - U(34), y - U(38), bw + tw + U(150), U(76), K.InOut(t / 0.35), n.good and 20 or 120, n.good and 18 or 18, n.good and 17 or 14, 225 * a)
		draw.SimpleText(n.big, "Riv_Score", x, y, Alpha(PALE, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(n.text, "FracK_Large", x + bw + U(22), y + U(4), Alpha(PALE, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	-- the page is closed: say that something was added
	if S.clueAt and slide > 0.5 and now - S.clueAt < 5 then
		local t = now - S.clueAt
		local a = math.min(K.Out(t / 0.3), 1 - math.Clamp((t - 4.3) / 0.7, 0, 1))
		local c = S.clues[1]
		local x, y = U(40), h * 0.47
		local tw = K.TextW(c.text, "Riv_Text")
		K.Paper(x - U(14), y - U(22), tw + U(80), U(44), 21, 19, 18, 235 * a, 8, 1)
		K.Key(x, y - U(13), "F4", 230 * a)
		draw.SimpleText(c.text, "Riv_Text", x + U(48), y, Alpha(PALE, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	local d = S.down
	if d and now - d.at < 6 and not S.show then
		local t = now - d.at
		local a = math.min(K.Out(t / 0.4), 1 - math.Clamp((t - 5.2) / 0.8, 0, 1))
		local need = S.them - S.me
		local top = d.mine and "It was " .. d.name .. ", and now they are dead" or "It was " .. d.name .. ". Somebody else got them"
		local under = need > 0 and "They got to " .. S.them .. ". You need " .. (need + 1) .. " more to win." or need == 0 and "You are even. One more and it is yours." or "Nobody can catch up with you now. Finish it."
		K.PaintIn(top, "FracK_Head", w / 2 - K.TextW(top, "FracK_Head") / 2, h * 0.2, Alpha(PALE, 255 * a), K.InOut(t / 0.7), 4)
		K.Text(under, "FracK_Large", w / 2, h * 0.2 + U(48), Alpha(GREY, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

local function DrawShowdown(w, h)
	local s = S.show
	if not s then return end
	local t = RealTime() - s.at
	local left = math.max(0, s.stop - CurTime())
	if t < 5 then
		local a = math.min(K.Out(t / 0.3), 1 - math.Clamp((t - 4.4) / 0.6, 0, 1))
		K.Grad("u", 0, 0, w, h * 0.42, 0, 0, 0, 210 * a)
		local a1 = S.me .. " each"
		K.Text(a1, "FracK_Large", w / 2, h * 0.09, Alpha(GREY, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		local text = "It is " .. s.name
		local tw = K.TextW(text, "FracK_Title")
		K.Stroke(w / 2 - tw * 0.6, h * 0.17 - U(50), tw * 1.25, U(100), K.InOut((t - 0.3) / 0.4), 168, 26, 20, 255 * a)
		if t > 0.4 then draw.SimpleText(K.Say("riv_show", text, 0, 0.6), "FracK_Title", w / 2 - tw / 2, h * 0.17, Color(240, 236, 228, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
		K.Text("They know it is you, too. Finish it.", "FracK_Large", w / 2, h * 0.255, Alpha(PALE, 255 * a * K.Out((t - 1) / 0.5)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	else
		K.Text(string.FormattedTime(left, "%01i:%02i"), "FracK_Head", w / 2, U(56), left < 10 and RED or PALE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	-- where they are, through the walls
	if s.pos and LocalPlayer():Alive() then
		s.at3 = s.at3 and LerpVector(math.min(1, RealFrameTime() * 6), s.at3, s.pos) or s.pos
		local sc = s.at3:ToScreen()
		local m = U(60)
		local px, py = sc.x, sc.y
		if not sc.visible then
			local dir = (s.at3 - EyePos()):GetNormalized()
			px = dir:Dot(EyeAngles():Right()) > 0 and w - m or m
			py = h / 2
		end
		px, py = math.Clamp(px, m, w - m), math.Clamp(py, m, h - m)
		local dist = math.Round(EyePos():Distance(s.at3) * 0.01905)
		local r = U(11)
		K.Line(px - r, py - r, px + r, py + r, U(3), 200, 40, 32, 220)
		K.Line(px - r, py + r, px + r, py - r, U(3), 200, 40, 32, 220)
		K.Text(dist .. " m", "Riv_Small", px, py + U(24), PALE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

---------------------------------------------------------------------------
-- the end: who it was
---------------------------------------------------------------------------
local END = 8.5
net.Receive("rival_end", function()
	local f = { at = RealTime(), who = {} }
	for i = 1, net.ReadUInt(3) do
		local r = { ply = net.ReadEntity(), name = net.ReadString(), score = net.ReadUInt(8), alive = net.ReadBool(), kills = {} }
		for j = 1, net.ReadUInt(5) do r.kills[j] = { net.ReadString(), net.ReadUInt(3) } end
		f.who[i] = r
	end
	f.best = net.ReadEntity()
	f.why = net.ReadUInt(3)
	-- you are always the one on the left
	if f.who[2] and f.who[2].ply == LocalPlayer() then f.who[1], f.who[2] = f.who[2], f.who[1] end
	S.fin, S.finDone = f, nil

	local lines = {}
	local win
	for _, r in ipairs(f.who) do if IsValid(f.best) and r.ply == f.best then win = r end end
	lines[1] = win and win.name .. " won, with " .. win.score or f.why == 1 and "Both murderers were stopped" or "Neither of them won"
	for _, r in ipairs(f.who) do lines[#lines + 1] = r.name .. " = " .. r.score end
	hg.RoundEndLines = { time = CurTime(), lines = lines }

	timer.Simple(0.6, function()
		f.guns = {}
		for _, p in player.Iterator() do if p.isGunner then f.guns[#f.guns + 1] = p end end
	end)
	timer.Create("Rivals_EndScreen", END, 1, function()
		if S.fin ~= f then return end
		S.finDone = true
		if not hg.OpenRoundEndScreen or not Active() then return end
		local t = {}
		for _, r in ipairs(f.who) do if IsValid(r.ply) then t[#t + 1] = r.ply end end
		hg.OpenRoundEndScreen(t, f.guns or {})
	end)
	surface.PlaySound("ambient/levels/citadel/strange_talk" .. math.random(1, 9) .. ".wav")
	timer.Simple(1.7, function() if S.fin == f then surface.PlaySound("physics/metal/metal_solid_impact_hard1.wav") end end)
end)

if hg.RivalsWaitBefore == nil then hg.RivalsWaitBefore = hg.RoundEndWait or false end
hg.RoundEndWait = function()
	if Active() and S.fin and not S.finDone and RealTime() - S.fin.at < END + 1 then return true end
	return hg.RivalsWaitBefore and hg.RivalsWaitBefore()
end

local function DrawEnd(w, h)
	local f = S.fin
	if not f or S.finDone then return end
	local t = RealTime() - f.at
	local a = math.min(K.Out(t / 0.4), 1 - math.Clamp((t - END + 0.5) / 0.5, 0, 1))
	if a <= 0 then return end
	surface.SetDrawColor(6, 5, 5, 255 * (t > 1 and 1 or a))
	surface.DrawRect(0, 0, w, h)
	local n = #f.who
	local reveal = 1.7
	for i, r in ipairs(f.who) do
		local left = i == 1
		local cx = n == 1 and w / 2 or (left and w * 0.25 or w * 0.75)
		local bw = w * 0.4
		local win = IsValid(f.best) and r.ply == f.best
		local side = left and 1 or -1
		local lit = K.Out((t - reveal) / 0.6)
		local light = win and 1.25 or IsValid(f.best) and 0.7 or 1
		K.Glow(cx, h * 0.4, w * 0.22, h * 0.62, 170, 26 + 80 * lit, 18 + 70 * lit, (110 - 60 * lit) * a)
		if t < reveal then
			Shade(cx - bw / 2, 0, bw, h, { light = a, yaw = 40 * side, head = 16 * side, span = 64, z = 44, blend = a }, 0.2 + 0.4 * (t / reveal) ^ 2, i * 4)
		elseif IsValid(r.ply) then
			K.PersonIn(t - reveal, cx - bw / 2, 0, bw, h, { ply = r.ply, light = a * light, yaw = 40 * side - (t - reveal) * side * 1.5, head = 16 * side, span = 64, z = 44, tint = RED })
		end
	end
	K.Grad("d", 0, h * 0.5, w, h * 0.5, 0, 0, 0, 255 * a)
	K.Grad("u", 0, 0, w, h * 0.22, 0, 0, 0, 200 * a)
	for i, r in ipairs(f.who) do
		local cx = n == 1 and w / 2 or (i == 1 and w * 0.25 or w * 0.75)
		local win = IsValid(f.best) and r.ply == f.best
		local k = K.Out((t - reveal) / 0.5)
		if k > 0 then
			local y = h * 0.6
			local name = K.Fit(r.name, "FracK_Title", w * 0.42)
			local tw = K.TextW(name, "FracK_Title")
			if win then K.Stroke(cx - tw * 0.62, y - U(50), tw * 1.3, U(100), K.InOut((t - reveal - 1) / 0.45), 168, 26, 20, 255 * a) end
			draw.SimpleText(K.Say("riv_e" .. i, name, 0, 0.7), "FracK_Title", cx - tw / 2, y, Alpha(PALE, 255 * a * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			-- counted up, one at a time
			local shown, sum = 0, 0
			for j, kill in ipairs(r.kills) do
				if t > reveal + 1 + j * math.min(0.28, 2.6 / #r.kills) then shown, sum = j, sum + kill[2] end
			end
			if shown == #r.kills then sum = r.score end
			draw.SimpleText(sum, "Riv_Big", cx, y + U(98), Alpha(win and PALE or GREY, 255 * a * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			local list = {}
			for j = 1, shown do list[j] = r.kills[j][1] .. (r.kills[j][2] > 1 and " (2)" or "") end
			local text = #r.kills == 0 and "Nobody" or table.concat(list, ", ")
			for j, row in ipairs(K.Wrap(text, "Riv_Name", w * 0.36)) do
				if j > 4 then break end
				draw.SimpleText(row, "Riv_Name", cx, y + U(160) + (j - 1) * U(27), Alpha(GREY, 255 * a * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
			end
		end
	end
	local best
	for _, r in ipairs(f.who) do if IsValid(f.best) and r.ply == f.best then best = r end end
	local me = LocalPlayer()
	local head = t < reveal and "It was these two" or best and (best.ply == me and "You won" or best.name .. " won") or f.why == 1 and "Both of them were stopped" or "Neither of them won"
	if n == 1 and t < reveal then head = "It was this one" end
	local under = t > reveal + 1.6 and (best and (best.alive and "and walked away from it" or "without living to see it") or f.why == 1 and "The others can breathe again" or f.why == 3 and "The same number, and nobody finished it" or "The time ran out") or nil
	K.Text(K.Say("riv_head", head, 0, 0.5), "FracK_Title", w / 2 - K.TextW(head, "FracK_Title") / 2, h * 0.1, Alpha(PALE, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	if under then K.Text(under, "FracK_Large", w / 2, h * 0.1 + U(58), Alpha(GREY, 255 * a * K.Out((t - reveal - 1.6) / 0.5)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
	K.Grain(0, 0, w, h, 2.5 * a)
end

hook.Add("HUDPaint", "Rivals_Page", function()
	if not S.on or not Active() then return end
	local w, h = ScrW(), ScrH()
	if S.fin then return end
	if base and base.IntroShown and CurTime() - base.IntroShown < 0.1 then return end
	if not Applies() then return end
	if not (hg.FracWheelOpen and hg.FracWheelOpen()) then DrawPage() end
	DrawNotes(w, h)
	DrawShowdown(w, h)
end)
hook.Add("FracRadialOverlay", "Rivals_Page", DrawPage)
-- (over everything the round leaves on the screen)
hook.Add("PostRenderVGUI", "Rivals_End", function()
	if S.fin and Active() then
		cam.Start2D()
		-- (dark until the cards are there, not the world for a second in between)
		if S.finDone and not IsValid(hg.FracRoundEndPanel) and RealTime() - S.fin.at < END + 2.6 then
			surface.SetDrawColor(6, 5, 5, 255)
			surface.DrawRect(0, 0, ScrW(), ScrH())
		end
		local ok, err = pcall(DrawEnd, ScrW(), ScrH())
		cam.End2D()
		if not ok then S.finDone = true ErrorNoHalt("[rivals] " .. tostring(err) .. "\n") end
	end
end)