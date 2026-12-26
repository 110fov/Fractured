-- Brawl and Gun Game: the kill feed, the notice when you kill or get killed, who has
-- reached the last weapon, and where everybody stands. (sv_round_kills.lua sends it)
--   hg.RoundKills.Draw(total, last)   every frame from the mode's HUDPaint
--   hg.RoundKills.Final(name, class)  somebody has the last weapon
--   hg.RoundKills.Clear()

hg = hg or {}
hg.RoundKills = hg.RoundKills or {}
local R = hg.RoundKills
local K = hg.Kit
local U = K.U

K.Fonts("roundkills", function(mk)
	mk("FracRK_Name", 44, 600)
	mk("FracRK_Feed", 20, 600)
	mk("FracRK_Tag", 18, 400)
end)

local function T(s) return hg.LangTranslate and hg.LangTranslate(s) or s end

local ROWS, KEEP = 6, 7
local feed = {}
local note, final

-- what a kill gives you runs in from the edges
hook.Add("HUDPaint", "hg_round_siphon", function()
	local t = R.sip and (RealTime() - R.sip) / 0.9
	if not t then return end
	if t >= 1 then R.sip = nil return end
	if hg.PainVignette then hg.PainVignette(88 * math.min(t / 0.12, 1) * (1 - t) ^ 1.4, 206, 188, 150, 0.2 + 0.14 * t) end
end)

function R.Clear()
	feed, note, final = {}, nil, nil
end

function R.WeaponName(class)
	if not class or class == "" then return "" end
	local phrase = language.GetPhrase(class)
	if phrase ~= class then return phrase end
	local s = weapons.GetStored(class)
	return s and s.PrintName and language.GetPhrase(s.PrintName) or class
end

-- its picture inside a box; false if it has none
local pics = {}
function R.Icon(class, x, y, w, h, a, side)
	local p = pics[class]
	if p == nil then
		p = false
		local s = class ~= "" and weapons.Get(class)
		local icon = s and s.WepSelectIcon2
		if isstring(icon) then icon = Material(icon) end
		if type(icon) == "IMaterial" and not icon:IsError() and icon:GetName() ~= "null" then p = { icon, s.WepSelectIcon2box } end
		pics[class] = p
	end
	if not p then return false end
	if a < 1 then return true end
	local iw, ih = math.min(w, h * 2), 0
	if p[2] then iw = math.min(w, h) ih = iw else ih = iw / 2 end
	surface.SetMaterial(p[1])
	surface.SetDrawColor(255, 255, 255, a)
	surface.DrawTexturedRect(x + (w - iw) * (side or 0.5), y + (h - ih) / 2, iw, ih)
	return true
end

local MULTI = { [2] = "Double kill", [3] = "Triple kill", [4] = "Four at once", [5] = "Five at once" }

net.Receive("hg_round_kill", function()
	local k = {
		killer = net.ReadEntity(), victim = net.ReadEntity(),
		kn = net.ReadString(), vn = net.ReadString(), class = net.ReadString(),
		bullet = net.ReadBool(), head = net.ReadBool(), revenge = net.ReadBool(),
		mine = net.ReadUInt(8), theirs = net.ReadUInt(8), row = net.ReadUInt(8),
		streak = net.ReadUInt(8), multi = net.ReadUInt(4),
		at = RealTime(), seed = math.Rand(0, 9),
	}
	table.insert(feed, 1, k)
	feed[ROWS + 1] = nil

	local me = LocalPlayer()
	if not IsValid(me) then return end
	if k.kn ~= "" and k.killer == me then
		local tag = k.multi >= 2 and (MULTI[k.multi] or k.multi .. " at once") or k.revenge and "Revenge" or k.head and "Headshot" or k.streak >= 3 and k.streak .. " in a row" or "Killed"
		local under
		if k.revenge then under = "They had killed you three times or more without an answer"
		elseif k.row == 3 then under = "Three times without an answer: you are their nemesis now"
		elseif k.row > 3 then under = k.row .. " times without an answer" end
		note = { at = RealTime(), tag = T(tag), name = k.vn, a = k.mine, b = k.theirs, under = under and T(under), class = k.class, good = true, hot = k.multi >= 2 or k.revenge or k.row >= 3 }
		-- (sv_round_kills.lua: a kill puts you back together)
		R.sip = RealTime()
		note.under = note.under or T("It patches you up")
		me:EmitSound("items/medshot4.wav", 0, 118, 0.28, CHAN_STATIC)
		local pitch = 92 + math.min(k.multi, 6) * 9
		me:EmitSound("physics/metal/metal_canister_impact_soft2.wav", 0, pitch, 0.55, CHAN_STATIC)
		if note.hot then me:EmitSound("physics/metal/sawblade_stick1.wav", 0, 88 + math.min(k.multi, 6) * 5, 0.35, CHAN_STATIC) end
	elseif k.victim == me then
		if k.kn == "" then note = { at = RealTime(), tag = "", name = T("You died"), class = "" }
		else
			local under
			if k.revenge then under = "They have paid you back"
			elseif k.row >= 3 then under = k.row .. " times without an answer: they are your nemesis" end
			note = { at = RealTime(), tag = T(k.head and "Shot in the head by" or k.bullet and "Shot by" or "Killed by"), name = k.kn, a = k.theirs, b = k.mine, under = under and T(under), class = k.class, long = true }
		end
	end
end)

---------------------------------------------------------------------------
-- the feed, top right
---------------------------------------------------------------------------
local function Feed()
	local now, me = RealTime(), LocalPlayer()
	local h, gap = U(38), U(5)
	local right = ScrW() - U(22)
	for i = #feed, 1, -1 do
		local k = feed[i]
		local age = now - k.at
		if age > KEEP then table.remove(feed, i) continue end
		k.i = K.To(k.i or i, i, 14)
		local open = K.Out(age / 0.32)
		local a = 255 * open * math.Clamp((KEEP - age) / 0.7, 0, 1)
		surface.SetFont("FracRK_Feed")
		local mineK, mineV = k.killer == me and k.kn ~= "", k.victim == me
		local vw = surface.GetTextSize(k.vn)
		local kw = k.kn ~= "" and surface.GetTextSize(k.kn) or 0
		local pad = U(16)
		local iw = k.kn ~= "" and U(74) or 0
		local word
		if k.kn ~= "" and not R.Icon(k.class, 0, 0, 1, 1, 0) then
			word = k.class ~= "" and R.WeaponName(k.class) or T("killed")
			iw = surface.GetTextSize(word) + U(8)
		elseif k.kn == "" then
			word = T("died")
			iw = surface.GetTextSize(word) + U(4)
		end
		local hw = k.head and U(26) or 0
		local w = pad * 2 + kw + vw + iw + hw + U(20)
		local x = right - w + (1 - open) * (w * 0.6 + U(40))
		local y = U(20) + (k.i - 1) * (h + gap)
		K.Plate(x, y, w, h, a * 0.94, k.seed)
		if mineK or mineV then
			-- a rag of light down the side of the ones you are in
			surface.SetDrawColor(mineK and 222 or 150, mineK and 217 or 34, mineK and 206 or 28, a)
			surface.DrawRect(x + w - U(3), y + U(6), U(3), h - U(12))
		end
		local cy = y + h / 2
		local at = x + pad
		local function Name(text, tw, lit)
			if lit then
				K.Stroke(at - U(9), cy - U(15), tw * 1.12 + U(24), U(30), K.Out((age - 0.12) / 0.3), 222, 217, 206, a)
				draw.SimpleText(text, "FracRK_Feed", at, cy, Color(20, 19, 18, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			else
				draw.SimpleText(text, "FracRK_Feed", at, cy, Color(206, 202, 194, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
		end
		if k.kn == "" then
			Name(k.vn, vw, mineV)
			at = at + vw + U(14)
			draw.SimpleText(word, "FracRK_Feed", at, cy, Color(140, 136, 130, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			continue
		end
		Name(k.kn, kw, mineK)
		at = at + kw + U(10)
		if word then draw.SimpleText(word, "FracRK_Feed", at + iw / 2, cy, Color(140, 136, 130, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		else
			-- the weapon comes down on them
			local hit = K.Back((age - 0.05) / 0.25)
			R.Icon(k.class, at, y + U(3) - U(9) * (1 - hit), iw, h - U(6), a * math.Clamp(hit, 0, 1))
		end
		at = at + iw
		if k.head then
			-- a head with a hole in it
			local r = U(9)
			K.Disc(at + U(13), cy, r, 206, 202, 194, a)
			K.Disc(at + U(15), cy - U(2), math.max(2, U(3)), 130, 18, 14, a)
			K.Line(at + U(16), cy - U(3), at + U(25), cy - U(9), math.max(1, U(2)), 150, 24, 18, a)
			at = at + hw
		end
		at = at + U(10)
		Name(k.vn, vw, mineV)
		-- crossed out
		local cut = K.InOut((age - 0.22) / 0.28)
		if cut > 0 then K.Line(at - U(5), cy + U(3), at - U(5) + (vw + U(10)) * cut, cy + U(3) - U(5) * cut, math.max(2, U(2.4)), 158, 26, 20, a) end
	end
end

---------------------------------------------------------------------------
-- the notice in the middle
---------------------------------------------------------------------------
local function Note()
	if not note then return end
	local age, live = RealTime() - note.at, note.long and 4.4 or 2.8
	if age > live then note = nil return end
	local a = math.Clamp(age / 0.08, 0, 1) * math.Clamp((live - age) / 0.45, 0, 1)
	local cx = ScrW() / 2
	local y = ScrH() * 0.655 - U(14) * (1 - K.Out((live - age) / 0.45))
	local good = note.good
	-- the hit goes through it
	local kick = good and (1 - K.Out(age / 0.22)) or 0
	surface.SetFont("FracRK_Name")
	local tw, th = surface.GetTextSize(note.name)
	local sweep = K.Out(age / 0.26)
	local wide = tw * 1.16 + U(110)
	K.Tilt(nil, cx, y, note.hot and -1.6 or -0.8, 1 + kick * 0.22)
	if good then K.Stroke(cx - wide / 2, y - th * 0.6, wide, th * 1.24, sweep, 222, 217, 206, 255 * a)
	else K.Stroke(cx - wide / 2, y - th * 0.6, wide, th * 1.24, sweep, 112, 16, 13, 235 * a) end
	local shown = K.Say(note, note.name, 0.02, 0.24)
	local v = good and 18 or 236
	draw.SimpleText(shown, "FracRK_Name", cx, y, Color(v, v * 0.97, v * 0.93, 255 * a * sweep), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	if good then
		local cut = K.InOut((age - 0.2) / 0.25)
		if cut > 0 then K.Line(cx - tw / 2 - U(12), y + U(6), cx - tw / 2 - U(12) + (tw + U(24)) * cut, y + U(6) - U(9) * cut, U(4), 158, 26, 20, 255 * a) end
	end
	K.TiltEnd()
	local top = y - th * 0.6
	if note.tag ~= "" then
		K.Text(note.tag, note.hot and "FracK_Sub" or "FracK_Num", cx, top - U(4), Color(232, 228, 219, 255 * a * K.Out((age - 0.08) / 0.2)), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
	end
	local low = y + th * 0.6 + U(6)
	local k2 = K.Out((age - 0.2) / 0.3)
	if note.a then
		-- between the two of you, on a dark stroke (light on a light wall can not be read)
		local gap = U(22)
		surface.SetFont("FracK_Text")
		local lw, lh = surface.GetTextSize(T("You") .. "  " .. note.a)
		local rw = surface.GetTextSize(note.b .. "  " .. T("them"))
		K.Stroke(cx - gap - lw - U(26), low - U(3), lw + rw + gap * 2 + U(52), lh + U(6), k2, 16, 15, 14, 205 * a)
		K.Text(T("You") .. "  " .. note.a, "FracK_Text", cx - gap, low, Color(226, 222, 214, 255 * a * k2), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		K.Text(note.b .. "  " .. T("them"), "FracK_Text", cx + gap, low, Color(196, 192, 184, 255 * a * k2), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		surface.SetDrawColor(222, 217, 206, 150 * a * k2)
		surface.DrawRect(cx - U(8) * k2, low + U(13), U(16) * k2, math.max(1, U(2)))
		low = low + U(36)
	end
	if not good and note.class ~= "" then
		K.Text(R.WeaponName(note.class), "FracRK_Tag", cx, low, Color(176, 171, 163, 255 * a * k2), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		low = low + U(24)
	end
	if note.under then K.Text(note.under, "FracRK_Tag", cx, low, Color(214, 118, 104, 255 * a * K.Out((age - 0.35) / 0.3)), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP) end
end

---------------------------------------------------------------------------
-- somebody has the last weapon
---------------------------------------------------------------------------
function R.Final(name, class)
	if name == "" then return end
	final = { at = RealTime(), name = name, class = class or "" }
end

local function Final(y)
	if not final then return end
	local age = RealTime() - final.at
	if age > 5 then final = nil return end
	local a = K.Out(age / 0.3) * math.Clamp((5 - age) / 0.5, 0, 1)
	local cx = ScrW() / 2
	local h = U(58)
	local text = final.name .. "  " .. T("has the last weapon")
	surface.SetFont("FracK_Large")
	local tw = surface.GetTextSize(text)
	local w = (tw + U(190)) * K.Out(age / 0.4)
	y = y + U(10)
	K.Plate(cx - w / 2, y, w, h, 250 * a, 4)
	render.SetScissorRect(cx - w / 2, 0, cx + w / 2, ScrH(), true)
	K.Glow(cx, y + h / 2, tw * 0.6, h, 150, 30, 22, 46 * a * (0.7 + 0.3 * math.sin(RealTime() * 6)))
	R.Icon(final.class, cx - tw / 2 - U(74), y + U(6), U(100), h - U(12), 255 * a)
	draw.SimpleText(K.Say(final, text, 0.15), "FracK_Large", cx + U(32), y + h / 2, Color(232, 227, 217, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	render.SetScissorRect(0, 0, 0, 0, false)
end

---------------------------------------------------------------------------
-- where everybody stands, top left: the first four, and you
---------------------------------------------------------------------------
local list, looked = {}, 0
local place = {}
local function Standing(total)
	local now, me = RealTime(), LocalPlayer()
	if now - looked > 0.4 then
		looked = now
		list = {}
		for _, p in player.Iterator() do
			local s = p:GetNWInt("hgRoundStage")
			if s > 0 and p:Team() ~= TEAM_SPECTATOR then list[#list + 1] = { p = p, s = s, k = p:GetNWInt("hgRoundKills"), n = p:Nick() } end
		end
		table.sort(list, function(a, b)
			if a.s ~= b.s then return a.s > b.s end
			if a.k ~= b.k then return a.k > b.k end
			return a.p:EntIndex() < b.p:EntIndex()
		end)
	end
	if #list < 2 then return end
	local x, y0, w, h = U(22), U(20), U(262), U(28)
	local shown = 0
	for i, e in ipairs(list) do
		if not IsValid(e.p) then continue end
		local you = e.p == me
		if i > 4 and not you then continue end
		shown = shown + 1
		local at = place[e.p]
		if not at or now - at.seen > 1 then at = { y = shown, born = now + shown * 0.06 } place[e.p] = at end
		at.seen = now
		at.y = K.To(at.y, shown, 9)
		local open = K.Out((now - at.born) / 0.35)
		if open <= 0 then continue end
		local y = y0 + (at.y - 1) * (h + U(4))
		local ox = x - (1 - open) * U(60)
		K.Grad("l", ox, y, w, h, 10, 9, 9, 205 * open)
		if you then K.Stroke(ox - U(8), y - U(1), w * 0.86, h + U(2), open, 222, 217, 206, 235) end
		local v = you and 20 or 206
		local col = Color(v, v * 0.98, v * 0.94, 255 * open)
		draw.SimpleText(i, "FracRK_Feed", ox + U(10), y + h / 2, Color(v, v * 0.98, v * 0.94, 150 * open), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		-- a long name ends under the number
		render.SetScissorRect(ox + U(32), y, ox + w - U(58), y + h, true)
		draw.SimpleText(e.n, "FracRK_Feed", ox + U(34), y + h / 2, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		render.SetScissorRect(0, 0, 0, 0, false)
		draw.SimpleText(e.s, "FracRK_Feed", ox + w - U(30), y + h / 2, Color(214, 210, 201, 255 * open), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		draw.SimpleText("/" .. total, "FracK_Note", ox + w - U(28), y + h / 2 + U(1), Color(140, 137, 131, 255 * open), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		surface.SetDrawColor(e.s >= total and 170 or 214, e.s >= total and 34 or 210, e.s >= total and 26 or 201, 190 * open)
		surface.DrawRect(ox, y + h - math.max(1, U(2)), w * math.Clamp(e.s / math.max(total, 1), 0, 1) * open, math.max(1, U(2)))
	end
end

function R.Draw(total, y)
	Standing(total)
	Feed()
	Final(y)
	Note()
end