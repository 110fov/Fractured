-- Hide and Seek round end. The mode's red "THE SEEKERS WIN" (or blue
-- "THE HIDERS SURVIVED") banner grows to fill the screen and its title rises
-- into this screen's heading; this opens under it at that moment
-- (cl_hideandseek.lua calls hg.OpenHNSRoundEnd), so it reads as one move.
--
--   top   : the result, your team, duration / how many were found
--   left  : the seekers - the lead seeker's card big, the others beside it
--   right : the hiders in rows - who survived on top (blue), the deceased below (grey)
--   click any card to turn it over and look closer (same as the main screen)
--
-- The cards are this mode's own (below); portraits, stats and sounds come from
-- cl_roundend.lua (hg.FracRE).
hg = hg or {}

local K = hg.Kit
local function U(n) return math.floor(n * ScrH() / 1080) end

local function Fonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight, italic)
		surface.CreateFont(name, { font = face, size = math.max(10, U(size)), weight = weight or 400, italic = italic, antialias = true, extended = true })
	end
	local function head(name, size)
		surface.CreateFont(name, { font = K.HEAD, size = math.max(10, U(size)), weight = 400, antialias = true, extended = true })
	end
	mk("HNSRE_Sub", 26, 400)
	mk("HNSRE_Line", 21, 400)
	mk("HNSRE_Empty", 24, 400, true)
	-- on the cards: small ones, the big one, and one turned over up close
	head("HNSRE_MName", 31)
	head("HNSRE_MTag", 18)
	mk("HNSRE_MSub", 18, 400)
	head("HNSRE_MNum", 62)
	head("HNSRE_LName", 60)
	head("HNSRE_LTag", 28)
	mk("HNSRE_LSub", 27, 400)
	head("HNSRE_LNum", 126)
	head("HNSRE_ZName", 56)
	mk("HNSRE_ZLabel", 21, 400)
	mk("HNSRE_ZValue", 28, 500)
end
Fonts()
hook.Add("OnScreenSizeChanged", "HNSRoundEnd_Fonts", Fonts)

-- the biggest scale at which n cards (cw x ch) fit in aw x ah
local function FitGrid(n, aw, ah, cw, ch, gap, maxS)
	local best, bestCols = 0, 1
	for cols = 1, math.max(n, 1) do
		local rows = math.ceil(n / cols)
		local s = math.min((aw - (cols - 1) * gap) / (cols * cw), (ah - (rows - 1) * gap) / (rows * ch), maxS)
		if s > best + 0.0001 then best, bestCols = s, cols end
	end
	return math.max(best, 0.05), bestCols
end

-- centres for n cards in rows; centred rows, or left-aligned ones
local function Grid(n, x, y, aw, ah, cw, ch, gap, maxS, left)
	local s, cols = FitGrid(n, aw, ah, cw, ch, gap, maxS)
	local sw, sh = cw * s, ch * s
	local slots = {}
	for i = 1, n do
		local r = math.floor((i - 1) / cols)
		local c = (i - 1) % cols
		local inRow = math.min(cols, n - r * cols)
		local rowW = inRow * sw + (inRow - 1) * gap
		local x0 = left and x or (x + (aw - rowW) / 2)
		slots[i] = { x0 + c * (sw + gap) + sw / 2, y + r * (sh + gap) + sh / 2 }
	end
	return slots, s
end

-- ============================================================================
-- The cards. Hide and Seek has its own (the main screen's looks are left
-- alone): a dark print of the character, and over its foot a torn strip of
-- paper in the colour of their side with the name on it. Red seekers, blue
-- hiders; the dead lose the colour, whichever side they were on.
-- ============================================================================

local SIDES = {
	seeker = { main = Color(196, 40, 36), paper = Color(128, 24, 21) },
	hider = { main = Color(62, 118, 214), paper = Color(33, 65, 122) },
}
local ASH = { main = Color(128, 126, 122), paper = Color(62, 60, 58) }
local PALE, SOFT = Color(240, 236, 228), Color(212, 206, 198)

local function Dead(card)
	local s = hg.FracRE.StatsOf(card.ply)
	if s and s.alive ~= nil then return not s.alive end
	return card.hnsAlive == false
end
local function SideOf(card)
	if Dead(card) then return ASH end
	return card.hnsSeeker and SIDES.seeker or SIDES.hider
end

local function Portrait(card, pic, w, ph, dead, side)
	surface.SetDrawColor(13, 12, 12, 255)
	surface.DrawRect(0, 0, w, ph)
	if pic then
		surface.SetMaterial(pic)
		if dead then surface.SetDrawColor(118, 117, 116, 255) else surface.SetDrawColor(255, 255, 255, 255) end
		surface.DrawTexturedRect(0, 0, w, w)
	end
	if dead then
		-- the colour drains out of the picture, and the glass over it is cracked
		draw.NoTexture()
		surface.SetDrawColor(60, 59, 58, 125)
		surface.DrawRect(0, 0, w, ph)
		for _, ln in ipairs(card.cracks or {}) do
			for i = 1, #ln - 1 do
				K.Line(ln[i][1] * w, ln[i][2] * ph * 0.85, ln[i + 1][1] * w, ln[i + 1][2] * ph * 0.85, 1, 225, 223, 220, 110)
			end
		end
	else
		K.Grad("d", 0, ph * 0.25, w, ph * 0.75, side.main.r, side.main.g, side.main.b, 95)
	end
	K.Inset(0, 0, w, ph, w * 0.14, 150)
	K.Grad("d", 0, ph * 0.5, w, ph * 0.5, 8, 7, 7, 225)
end

local function Tag(text, font, x, y, c)
	surface.SetFont(font)
	local tw, th = surface.GetTextSize(text)
	K.Stroke(x - th * 0.5, y, tw * 1.16 + th * 1.5, th * 1.2, 1, c.r, c.g, c.b, 255)
	draw.SimpleText(text, font, x, y + th * 0.6, c.r > 200 and Color(18, 17, 16) or PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	return th * 1.35
end

local function Fate(s, dead)
	if not dead then return "Survived the round" end
	if s and s.suicide then return "Took their own life" end
	if s and s.killedBy and s.killedBy ~= "" then return "Killed by " .. s.killedBy end
	return "Killed"
end

local function Strip(card, w, h, top, side, edge)
	-- its shadow on the print first
	K.Grad("d", 0, top - h * 0.05, w, h * 0.09, 0, 0, 0, 150)
	K.Sheet(0, top, w, h - top, side.paper.r, side.paper.g, side.paper.b, 255, card.slot, false, edge)
	K.Grad("d", 0, top + edge, w, h - top - edge, 0, 0, 0, 95)
end

local function CardFront(card, w, h, now)
	local F = hg.FracRE
	local s = F.StatsOf(card.ply)
	local L = card.size == "L"
	local fn = L and { name = "HNSRE_LName", tag = "HNSRE_LTag", sub = "HNSRE_LSub", num = "HNSRE_LNum" }
		or { name = "HNSRE_MName", tag = "HNSRE_MTag", sub = "HNSRE_MSub", num = "HNSRE_MNum" }
	local dead, side = Dead(card), SideOf(card)
	local pad = math.floor(w * 0.075)

	surface.SetFont(fn.sub)
	local _, sh = surface.GetTextSize("A")
	surface.SetFont(fn.name)
	local _, nh = surface.GetTextSize("A")
	local edge = w * 0.075
	local top = h - (nh + sh + pad * 1.5 + edge)
	Portrait(card, card.portrait or card.avatar, w, top + edge, dead, side)
	if top + edge < h then
		surface.SetDrawColor(side.paper.r, side.paper.g, side.paper.b, 255)
		surface.DrawRect(0, top + edge, w, h - top - edge)
	end

	-- the number that matters: how many a seeker found
	local kills = s and s.kills or 0
	if card.hnsSeeker or kills > 0 then
		surface.SetFont(fn.num)
		local _, th = surface.GetTextSize("0")
		local ny = top - th * 0.62
		draw.SimpleText(tostring(kills), fn.num, w - pad + 3, ny + 3, Color(0, 0, 0, 170), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		local nw = draw.SimpleText(tostring(kills), fn.num, w - pad, ny, dead and Color(170, 168, 165) or PALE, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		draw.SimpleText(card.hnsSeeker and "found" or (kills == 1 and "kill" or "kills"), fn.sub, w - pad * 1.3 - nw, ny + th * 0.2, dead and ASH.main or SOFT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end
	Strip(card, w, h, top, side, edge)

	-- the lead seeker, and the best of the round
	local ty = pad
	if card.hnsLead then ty = ty + Tag("Lead seeker", fn.tag, pad, ty, side.main) end
	if card.mvp and kills > 0 then Tag("Most kills", fn.tag, pad, ty, PALE) end

	-- name over their fate
	local y = top + edge + pad * 0.35
	local name = F.Fit(s and s.name or F.NameOf(card.ply), fn.name, w - pad * 2)
	draw.SimpleText(name, fn.name, pad + 2, y + 2, Color(0, 0, 0, 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(name, fn.name, pad, y, dead and Color(186, 183, 178) or PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	local sub = dead and Fate(s, true) or (card.hnsSeeker and "Still standing" or "Never found")
	draw.SimpleText(F.Fit(sub, fn.sub, w - pad * 2), fn.sub, pad, y + nh, dead and Color(150, 147, 142) or SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

	local hk = math.Clamp(card.hov or 0, 0, 1)
	K.Sheen(w, h, ((card.hoverU or 0.5) * 1.4 - 0.2) * w, w * 0.32, 30 * hk)
	-- a flash of their colour as it lands face up
	if card.flipDoneAt then
		local k = (now - card.flipDoneAt) / 0.5
		if k >= 0 and k < 1 then
			draw.NoTexture()
			surface.SetDrawColor(side.main.r, side.main.g, side.main.b, 110 * (1 - k) ^ 2)
			surface.DrawRect(0, 0, w, h)
		end
	end
	draw.NoTexture()
end

-- the back: an eye, half shut
local function CardBack(card, w, h)
	local col = SideOf(card).main
	surface.SetDrawColor(11, 10, 10, 255)
	surface.DrawRect(0, 0, w, h)
	K.Glow(w / 2, h / 2, w * 0.7, w * 0.7, col.r, col.g, col.b, 60)
	K.Inset(0, 0, w, h, w * 0.2, 170)

	local cx, cy, ew, eh = w / 2, h / 2, w * 0.27, w * 0.13
	local t = math.max(1.5, w * 0.008)
	for k = 0, 23 do
		local a, b = k / 24, (k + 1) / 24
		local x1, x2 = cx - ew + ew * 2 * a, cx - ew + ew * 2 * b
		local y1, y2 = math.sin(a * math.pi) * eh, math.sin(b * math.pi) * eh
		K.Line(x1, cy - y1, x2, cy - y2, t, 230, 227, 220, 220)
		K.Line(x1, cy + y1, x2, cy + y2, t, 230, 227, 220, 220)
	end
	K.Disc(cx, cy, eh * 0.72, col.r, col.g, col.b, 255)
	K.Disc(cx, cy, eh * 0.32, 9, 9, 10, 255)
end

-- turned over and up close: the big picture and the round they had
local function CardDetail(card, w, h)
	local F = hg.FracRE
	local s = F.StatsOf(card.ply)
	local dead, side = Dead(card), SideOf(card)
	local pad = math.floor(w * 0.07)
	local edge = w * 0.06

	local pic
	if card.showSteam then pic = card.avatar or card.full or card.portrait
	else pic = card.full or card.portrait or card.avatar end
	local top = math.floor(math.min(w * 0.86, h * 0.55))
	Portrait(card, pic, w, top + edge, dead, side)
	surface.SetDrawColor(side.paper.r, side.paper.g, side.paper.b, 255)
	surface.DrawRect(0, top + edge, w, h - top - edge)
	Strip(card, w, h, top, side, edge)
	Tag(card.hnsLead and "Lead seeker" or (card.hnsSeeker and "Seeker" or "Hider"), "HNSRE_LTag", pad, pad, side.main)

	local y = top + edge + pad * 0.3
	local name = F.Fit(s and s.name or F.NameOf(card.ply), "HNSRE_ZName", w - pad * 2)
	draw.SimpleText(name, "HNSRE_ZName", pad + 2, y + 2, Color(0, 0, 0, 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(name, "HNSRE_ZName", pad, y, PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	surface.SetFont("HNSRE_ZName")
	local _, nh = surface.GetTextSize("A")
	y = y + nh
	local nick = s and s.nick or (IsValid(card.ply) and card.ply:Nick()) or ""
	draw.SimpleText(F.Fit("Steam: " .. nick, "HNSRE_ZLabel", w - pad * 2), "HNSRE_ZLabel", pad, y, SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	surface.SetFont("HNSRE_ZLabel")
	local _, lh = surface.GetTextSize("A")
	y = y + lh + pad * 0.7

	if s then
		surface.SetFont("HNSRE_ZValue")
		local _, vh = surface.GetTextSize("A")
		local colW = (w - pad * 2) / 2
		local rowH = math.min(lh + vh + pad * 0.4, (h - pad * 0.6 - y) / 3)
		local function Cell(x, cy, label, value, cw)
			draw.SimpleText(label, "HNSRE_ZLabel", x, cy, Color(196, 188, 180, 200), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText(F.Fit(value, "HNSRE_ZValue", cw), "HNSRE_ZValue", x, cy + lh * 0.95, PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
		local cells = {
			{ card.hnsSeeker and "Hiders found" or "Kills", tostring(s.kills or 0) },
			{ "Weapon", (s.favName and s.favName ~= "") and s.favName or "None" },
			{ "Damage dealt", tostring(s.dealt or 0) },
			{ "Damage taken", tostring(s.taken or 0) },
		}
		for i, c in ipairs(cells) do
			Cell(pad + ((i - 1) % 2) * colW, y + math.floor((i - 1) / 2) * rowH, c[1], c[2], colW - pad * 0.5)
		end
		Cell(pad, y + 2 * rowH, "Fate", Fate(s, dead), w - pad * 2)
	else
		draw.SimpleText("No record of this round", "HNSRE_ZValue", pad, y, SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
	K.Sheen(w, h, ((card.hoverU or 0.5) * 1.4 - 0.2) * w, w * 0.32, 26 * math.Clamp(card.hov or 0, 0, 1))
	draw.NoTexture()
end

-- a face at x, y (its centre): sx = squash while turning, lift = scale
local function DrawRaw(card, x, y, w, h, rot, sx, lift, face)
	local function Push(ox, oy)
		local m = Matrix()
		m:Translate(Vector(x + ox, y + oy, 0))
		m:Rotate(Angle(0, rot, 0))
		m:Scale(Vector(math.max(sx, 0.001) * lift, lift, 1))
		m:Translate(Vector(-w / 2, -h / 2, 0))
		cam.PushModelMatrix(m, true)
	end
	local hk = math.Clamp(card.hov or 0, 0, 1)
	Push(w * 0.02 * lift * (1 + hk), h * 0.02 * lift * (1 + hk * 1.4))
		K.Shadow(0, 0, w, h, w * (0.055 + 0.05 * hk), 200 - 50 * hk)
	cam.PopModelMatrix()
	draw.NoTexture()
	Push(0, 0)
		local ok, err = pcall(face, card, w, h)
	cam.PopModelMatrix()
	if not ok then error(err, 0) end
end
local function DrawCard(card, x, y, w, h, rot, scale, flip, now)
	local sx = math.abs(math.cos(flip * math.pi))
	card.dX, card.dY, card.dW, card.dH, card.dRot = x, y, w * scale, h * scale, rot
	DrawRaw(card, x, y, w, h, rot, sx, scale * (1 + math.sin(flip * math.pi) * 0.06),
		flip >= 0.5 and function(c, cw, ch) CardFront(c, cw, ch, now) end or CardBack)
end

local function OpenHNS()
	local F = hg.FracRE
	if not F then print("[HNSRoundEnd] not opened: the card toolkit (hg.FracRE) is missing") return end
	if zb and IsValid(zb.RTVMenuPanel) then print("[HNSRoundEnd] not opened: the map vote is up") return end
	local old = hg.FracRoundEndPanel
	if IsValid(old) and old.isHNS and not old.Closing then return old end
	if hg.CancelRoundEndScreen then hg.CancelRoundEndScreen() end -- any other round end on its way: gone

	local RE = F.RE
	local res = hg.HNSResult or {}
	local W, H = ScrW(), ScrH()

	local pnl = vgui.Create("EditablePanel")
	hg.FracRoundEndPanel = pnl
	hmcdEndMenu = pnl -- other code still looks for the old name
	pnl.isHNS = true
	pnl.noAutoClose = res.test == true
	pnl:SetSize(W, H)
	pnl:SetPos(0, 0)
	pnl:MakePopup()
	pnl:SetKeyboardInputEnabled(false)
	pnl.OpenTime = RealTime()
	pnl.fromBanner = res.time ~= nil and CurTime() - res.time < 8
	pnl.Close = function(self) F.CloseScreen(self) end
	pnl.OnRemove = function() F.ForgetAvatars() end

	-- the round-end song takes over (the mode's own music has faded by now)
	local UI = hg.settingsUI
	if not (IsConCommandBlocked and IsConCommandBlocked("stopsound")) then RunConsoleCommand("stopsound") end
	if UI and UI.Music then UI.Music.Play("roundend") end
	timer.Simple(0.05, function() surface.PlaySound(F.SND.shuffle) end)

	-- sizes: native card sizes (the cards' fonts are made for these), drawn scaled
	local bigW, bigH = U(500), U(760)
	local cardW, cardH = U(250), U(370)
	-- the sides' ground reaches from TOP - 52 to BOTTOM + 16: under the header
	-- lines (they end at 216) and above the bottom row (it starts at 980)
	local TOP, BOTTOM = U(284), U(956)
	-- the skip vote (cl_roundend_skip.lua) goes in the bottom row, left of CONTINUE
	pnl.FracSkipRect = { x = W - U(36) - U(470) - U(20) - U(240), y = H - U(80), w = U(240), h = U(40) }
	local LX0, LX1 = U(60), U(800)
	local RX0, RX1 = U(880), U(1860)

	-- who was who
	local function Roster()
		if res.roster and #res.roster > 0 then return res.roster end
		local out = {}
		for _, s in ipairs(RE.list or {}) do
			if IsValid(s.ply) then out[#out + 1] = { ply = s.ply, seeker = s.ply:Team() == 0, lead = false, alive = s.alive } end
		end
		return out
	end

	local winner = res.winner
	local lead, seekers, alive, dead, all = nil, {}, {}, {}, {}

	-- the stats know nothing of hide and seek: name the roles on them
	local function Tag()
		for _, r in ipairs(Roster()) do
			local s = IsValid(r.ply) and F.StatsOf(r.ply)
			if s then
				s.roleName = r.lead and "Lead Seeker" or (r.seeker and "Seeker" or "Hider")
				s.roleRed = r.seeker
				if r.alive ~= nil then s.alive = r.alive end
			end
		end
	end

	local function Build()
		Tag()
		if #all > 0 then return end
		local roster = Roster()
		if #roster == 0 then return end
		for _, r in ipairs(roster) do
			if not IsValid(r.ply) then continue end
			local s = F.StatsOf(r.ply)
			local mvp = RE.mvp ~= nil and s == RE.mvp
			if r.seeker then
				if r.lead and not lead then
					lead = F.NewCard(r.ply, nil, "L", mvp)
					lead.hnsSeeker, lead.hnsLead, lead.hnsAlive = true, true, r.alive
				else
					local c = F.NewCard(r.ply, nil, "M", mvp)
					c.hnsSeeker, c.hnsAlive = true, r.alive
					seekers[#seekers + 1] = c
				end
			else
				local c = F.NewCard(r.ply, nil, "M", mvp)
				c.hnsAlive = r.alive
				if r.alive then alive[#alive + 1] = c else dead[#dead + 1] = c end
			end
		end
		-- standing seekers first, then the fallen ones
		local up, down = {}, {}
		for _, c in ipairs(seekers) do table.insert(c.hnsAlive == false and down or up, c) end
		seekers = table.Add(up, down)
		-- the lead seeker left: the first seeker takes the big card
		if not lead and #seekers > 0 then
			lead = table.remove(seekers, 1)
			lead.size = "L"
		end
		if winner == nil then winner = #alive > 0 and 1 or 0 end

		local t0 = RealTime() + (pnl.fromBanner and 0.35 or 0.6)
		local function Deal(c, at)
			c.dealAt, c.flipAt = at, at + 0.45
			c.rot = math.Rand(-2.2, 2.2)
			all[#all + 1] = c
		end
		if lead then Deal(lead, t0) end
		for i, c in ipairs(seekers) do Deal(c, t0 + 0.25 + (i - 1) * 0.1) end
		for i, c in ipairs(alive) do Deal(c, t0 + 0.45 + (i - 1) * 0.07) end
		for i, c in ipairs(dead) do Deal(c, t0 + 0.55 + (#alive + i - 1) * 0.07) end
	end
	Build()
	pnl.OnStats = function() Build() end

	-- header lines, decoding in turn
	local head = {}
	local function RefreshHead()
		local sub = ""
		if hg.HNSBannerText then
			local _, _, s = hg.HNSBannerText(winner)
			sub = s or ""
		end
		local you = res.mine == nil and "" or (res.mine and "Your team won" or "Your team lost")
		local parts = {}
		if RE.duration and F.Fresh() then parts[#parts + 1] = "The round lasted " .. F.Duration(RE.duration) end
		local total = #alive + #dead
		if total > 0 then parts[#parts + 1] = #dead .. " of " .. total .. " found" end
		if RE.mvp and RE.mvp.kills and RE.mvp.kills > 0 and F.Fresh() then
			parts[#parts + 1] = (RE.mvp.name or "") .. " found the most, " .. RE.mvp.kills
		end
		local stats = table.concat(parts, "      ")
		local want = { sub or "", you, stats }
		for i, text in ipairs(want) do
			if not head[i] or head[i].text ~= text then
				head[i] = { text = text }
			end
		end
	end

	local hovered
	local zoom = { card = nil, k = 0, target = 0 }

	pnl.Think = function(self)
		local now = RealTime()
		if not self.Closing and self:GetAlpha() < 255 then self:SetAlpha(255) end
		if zoom.card then
			zoom.k = math.Approach(zoom.k, zoom.target, FrameTime() / 0.55)
			if zoom.target == 0 and zoom.k <= 0 then zoom.card = nil end
		end
		RefreshHead()

		-- deal / flip sounds (only the first few, so it isn't a wall of noise)
		for i, c in ipairs(all) do
			local loud = i <= 5
			if not c.dealSnd and now >= c.dealAt then c.dealSnd = true if loud then surface.PlaySound(F.SND.deal) end end
			if not c.flipSnd and now >= c.flipAt + 0.15 then c.flipSnd = true if loud then surface.PlaySound(F.SND.flip) end end
			if not c.flipDoneAt and now >= c.flipAt + 0.32 then c.flipDoneAt = now end
		end

		-- hover: the topmost card under the cursor
		local mx, my = self:CursorPos()
		if zoom.card then
			hovered = nil
			self:SetCursor("hand")
		else
			local h2
			for i = #all, 1, -1 do
				local c = all[i]
				if c.flipDoneAt and c.hx and math.abs(mx - c.hx) <= c.hw / 2 and math.abs(my - c.hy) <= c.hh / 2 then h2 = c break end
			end
			if h2 ~= hovered and h2 then surface.PlaySound(F.SND.select) end
			hovered = h2
			self:SetCursor(hovered and "hand" or "arrow")
		end

		if self.noAutoClose then return end
		local left = (RE.endTime or 0) - CurTime()
		if (RE.endTime and F.Fresh() and left < 1.2) or (zb and zb.ROUND_STATE == 1 and now - self.OpenTime > 3) then
			F.CloseScreen(self)
		end
	end

	pnl.OnMousePressed = function(self, code)
		if code ~= MOUSE_LEFT then return end
		if zoom.card and zoom.btn and zoom.target == 1 then
			local mx, my = self:CursorPos()
			local b = zoom.btn
			if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
				local c = zoom.card
				c.showSteam = not c.showSteam
				surface.PlaySound(F.SND.select)
				return
			end
		end
		if zoom.card then
			if zoom.target == 1 then
				zoom.target = 0
				surface.PlaySound(F.SND.flip)
			end
			return
		end
		if not hovered or not hovered.dX then return end
		zoom.card, zoom.k, zoom.target = hovered, 0, 1
		hovered.showSteam = false
		F.QueueFull(hovered)
		surface.PlaySound(F.SND.flip)
	end

	-- where every card sits this frame: {card, x, y, w, h, scale}
	local function Layout()
		local out = {}
		local lab = {}
		-- seekers, left
		local areaH = BOTTOM - TOP
		if lead then
			if #seekers == 0 then
				local s = math.min((areaH - U(16)) / bigH, (LX1 - LX0) / bigW, 0.92)
				out[#out + 1] = { lead, (LX0 + LX1) / 2, TOP + areaH / 2, bigW, bigH, s }
			else
				local lw = U(430)
				local s = math.min((areaH - U(16)) / bigH, lw / bigW, 0.86)
				out[#out + 1] = { lead, LX0 + lw / 2, TOP + areaH / 2, bigW, bigH, s }
				local gx = LX0 + lw + U(24)
				local slots, gs = Grid(#seekers, gx, TOP, LX1 - gx, areaH, cardW, cardH, U(14), 0.8, false)
				-- centre the block of small cards on the lead card's middle
				local rows = math.ceil(#seekers / select(2, FitGrid(#seekers, LX1 - gx, areaH, cardW, cardH, U(14), 0.8)))
				local blockH = rows * cardH * gs + (rows - 1) * U(14)
				local dy = (areaH - blockH) / 2
				for i, c in ipairs(seekers) do out[#out + 1] = { c, slots[i][1], slots[i][2] + dy, cardW, cardH, gs } end
			end
		end
		-- hiders, right: survivors on top, the found below
		local LH = U(40)
		local secs = {}
		if #alive > 0 then secs[#secs + 1] = { list = alive, label = winner == 1 and "Survived" or "Still hidden", col = Color(60, 120, 220) } end
		secs[#secs + 1] = { list = dead, label = "Found", col = Color(150, 147, 142), dead = true }
		-- the first heading lines up with the seekers' one, its cards start at TOP
		local free = areaH + LH - #secs * LH - (#secs - 1) * U(18)
		local y = TOP - LH
		for si, sec in ipairs(secs) do
			local share = 1
			if #secs == 2 then
				local f = math.Clamp(#alive / math.max(#alive + #dead, 1), 0.3, 0.62)
				share = si == 1 and f or (1 - f)
			end
			local ah = free * share
			lab[#lab + 1] = { y = y, label = sec.label, n = #sec.list, col = sec.col, h = LH + ah, dead = sec.dead }
			local gy = y + LH
			if #sec.list > 0 then
				local slots, gs = Grid(#sec.list, RX0, gy, RX1 - RX0, ah, cardW, cardH, U(14), 0.74, true)
				for i, c in ipairs(sec.list) do out[#out + 1] = { c, slots[i][1], slots[i][2], cardW, cardH, gs } end
			else
				lab[#lab].empty = { y = gy + math.min(ah, U(120)) / 2 }
			end
			y = gy + ah + U(18)
		end
		return out, lab
	end

	pnl.Paint = function(self, w, h)
		local now = RealTime()
		local age = now - self.OpenTime
		local a = F.Ease((age - (self.fromBanner and 0.15 or 0)) / 0.6)
		local res2 = hg.HNSResult or res

		-- black (where the banner left off), then the room comes up out of it
		surface.SetDrawColor(0, 0, 0, 255)
		surface.DrawRect(0, 0, w, h)
		surface.SetAlphaMultiplier(a)
		-- each side has its own light: red over the seekers, blue over the hiders
		K.Ground(w, h, 0.5, 0.05)
		K.Glow(w * 0.2, h * 0.5, w * 0.36, h * 0.62, 150, 26, 22, 62)
		K.Glow(w * 0.75, h * 0.42, w * 0.42, h * 0.6, 40, 82, 160, 52)
		surface.SetAlphaMultiplier(1)

		-- the title: exactly where the banner put it
		if hg.HNSDrawTitle and hg.HNSTitleLayout then
			local tx, ty, ts = hg.HNSTitleLayout()
			hg.HNSDrawTitle(tx, ty, ts, self.fromBanner and 1 or F.Ease(age / 0.5), winner)
		end
		-- the lines under it
		local hy = { U(154), U(184), U(212) }
		local fonts = { "HNSRE_Sub", "HNSRE_Line", "HNSRE_Line" }
		local cols = { Color(215, 215, 215), res2.mine and Color(235, 235, 235) or Color(140, 140, 140), Color(160, 160, 160) }
		for i, e in ipairs(head) do
			if e.text ~= "" then
				local k = F.Ease((age - 0.2 - i * 0.18) / 0.4)
				draw.SimpleText(e.text, fonts[i], w / 2, hy[i] + (1 - k) * U(8), Color(cols[i].r, cols[i].g, cols[i].b, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end

		local slots, labels = Layout()

		-- section headings
		local lk = F.Ease((age - 0.5) / 0.5)
		local function Heading(x0, x1, y, label, n, c, empty)
			local lw = K.Text(label, "FracK_Sub", x0, y + U(14), Color(236, 232, 224, 255 * lk), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			if n then K.Text(tostring(n), "FracK_Sub", x0 + lw + U(14), y + U(14), Color(c.r, c.g, c.b, 255 * lk), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
			if empty then
				draw.SimpleText(winner == 1 and "Nobody was found." or "Nobody.", "HNSRE_Empty", x0, empty.y, Color(140, 140, 140, 255 * lk), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
		end
		Heading(LX0, LX1, TOP - U(44), lead and (#seekers > 0 and "The seekers" or "The seeker") or "The seekers", #seekers + (lead and 1 or 0), Color(200, 35, 35))
		for _, l in ipairs(labels) do Heading(RX0, RX1, l.y - U(4), l.label, l.n, l.col, l.empty) end
		if #all == 0 then
			local dots = string.rep(".", math.floor(now * 3) % 4)
			draw.SimpleText("Counting" .. dots, "HNSRE_Empty", w / 2, h * 0.6, Color(140, 140, 140, 220 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		-- portraits are rendered outside any card matrix, a couple per frame
		for _, c in ipairs(all) do
			if now >= c.dealAt - 0.3 then
				F.QueueAvatar(c)
				F.QueuePortrait(c)
			end
		end

		render.PushFilterMag(TEXFILTER.ANISOTROPIC)
		render.PushFilterMin(TEXFILTER.ANISOTROPIC)
		local oldClip = DisableClipping(true)
		local ok, err = pcall(function()
			local mx = self:CursorPos()
			local function Card(e)
				local c, x, y, cw, ch, s = e[1], e[2], e[3], e[4], e[5], e[6]
				local dk = (now - c.dealAt) / 0.5
				c.hx, c.hy, c.hw, c.hh = x, y, cw * s, ch * s
				if dk <= 0 or c == zoom.card then return end
				local ease = F.EaseBack(dk)
				F.HoverSpring(c, hovered == c and 1 or 0)
				local hk = math.Clamp(c.hov, 0, 1.2)
				local cx = x
				local cy = Lerp(ease, h + ch * s, y) - c.hov * U(14)
				c.hoverU = math.Clamp((mx - cx) / (cw * s) + 0.5, 0, 1)
				local flip = math.Clamp((now - c.flipAt) / 0.32, 0, 1)
				local rot = (c.rot or 0) * (1 - math.min(hk, 1)) + (c.hoverU - 0.5) * 3 * hk
				DrawCard(c, cx, cy, cw, ch, rot, s * (1 + c.hov * 0.05), flip, now)
			end
			-- the hovered card last, so it lifts over its neighbours
			for _, e in ipairs(slots) do if e[1] ~= hovered then Card(e) end end
			for _, e in ipairs(slots) do if e[1] == hovered then Card(e) end end

			-- the enlarged card
			local zc = zoom.card
			if zc and zc.dX then
				local k = zoom.k
				local e = k < 0.5 and 4 * k * k * k or 1 - (-2 * k + 2) ^ 3 / 2
				surface.SetDrawColor(0, 0, 0, 215 * e)
				surface.DrawRect(0, 0, w, h)
				local aspect = zc.dW / math.max(zc.dH, 1)
				local th2 = h * 0.84
				local tw2 = th2 * aspect
				local cx = Lerp(e, zc.dX, w / 2)
				local cy = Lerp(e, zc.dY, h / 2)
				local cw = Lerp(e, zc.dW, tw2)
				local ch = Lerp(e, zc.dH, th2)
				local hmx, hmy = self:CursorPos()
				local overIt = e > 0.95 and math.abs(hmx - w / 2) <= tw2 / 2 and math.abs(hmy - h / 2) <= th2 / 2
				F.HoverSpring(zc, overIt and 1 or 0)
				local hk = math.Clamp(zc.hov or 0, 0, 1.2) * e
				zc.hoverU = math.Clamp((hmx - cx) / cw + 0.5, 0, 1)
				local rot = Lerp(e, zc.dRot or 0, 0) + (zc.hoverU - 0.5) * 2.4 * hk
				local sx = math.abs(math.cos(e * math.pi))
				local lift = (1 + math.sin(e * math.pi) * 0.08) * (1 + hk * 0.015)
				cy = cy - hk * U(6)
				local face = e < 0.5 and function(c, fw, fh) CardFront(c, fw, fh, now) end or CardDetail
				DrawRaw(zc, cx, cy, cw, ch, rot, sx, lift, face)
				if e > 0.95 then
					local ha = math.Clamp((e - 0.95) * 20, 0, 1)
					local label = zc.showSteam and "Appearance" or "Steam picture"
					surface.SetFont("FracK_Num")
					local lw, lh = surface.GetTextSize(label)
					local bw, bh = lw + U(70), lh + U(24)
					local bx, by = math.floor(w / 2 + tw2 / 2 + U(30)), math.floor(h / 2 - bh / 2)
					if bx + bw > w - U(20) then bx, by = math.floor(w / 2 - bw / 2), math.floor(h / 2 + th2 / 2 - bh) end
					zoom.btn = { x = bx, y = by, w = bw, h = bh }
					local mx2, my2 = self:CursorPos()
					local hot = mx2 >= bx and mx2 <= bx + bw and my2 >= by and my2 <= by + bh
					zoom.btnHov = K.To(zoom.btnHov or 0, hot and 1 or 0, 14)
					K.Painted(label, "FracK_Num", bx + U(20), by + bh / 2, 0, K.Out(zoom.btnHov), ha)
					if not zc.showSteam and not zc.full then
						draw.SimpleText("Developing...", "FracRE_Hint", bx + U(20), by + bh + U(4), Color(140, 140, 140, 200 * ha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
					end
					draw.SimpleText("Click anywhere else to put it back", "FracRE_Hint", w / 2, h - U(30), Color(140, 140, 140, 255 * ha), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
				else
					zoom.btn = nil
				end
			end
		end)
		if not ok then
			render.SetStencilEnable(false)
			render.OverrideColorWriteEnable(false)
			surface.SetAlphaMultiplier(1)
			if (self.lastDrawErr or 0) + 5 < RealTime() then
				self.lastDrawErr = RealTime()
				ErrorNoHalt("[HNSRoundEnd] draw error: " .. tostring(err) .. "\n")
			end
		end
		DisableClipping(oldClip)
		render.PopFilterMag()
		render.PopFilterMin()

		if not zoom.card and #all > 0 then
			draw.SimpleText("Click a card to look closer", "FracRE_Hint", (LX0 + LX1) / 2, h - U(46), Color(130, 130, 130, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
		end

		-- continue
		local left = self:ContinueLeft()
		local text = left > 0 and ("Continue in " .. math.ceil(left)) or "Continue"
		local dk = math.max(0, 1 - (RealTime() - (self.denyAt or 0)) / 0.35)
		local jx = math.sin(RealTime() * 70) * U(9) * dk
		self.contK = K.To(self.contK or 0, left <= 0 and IsValid(self.cont) and self.cont:IsHovered() and 1 or 0, 14)
		K.Painted(text, "FracK_Head", w - U(64) + jx, h - U(66), 2, K.Out(self.contK), a, left > 0 and 150 or 236)
	end

	function pnl:ContinueLeft()
		return RE.endTime and F.Fresh() and math.max(0, RE.endTime - CurTime() - 1.2) or 20
	end
	local cont = vgui.Create("DButton", pnl)
	cont:SetSize(U(470), U(70))
	cont:SetPos(W - U(36) - U(470), H - U(36) - U(64))
	cont:SetText("")
	cont.Paint = function() return true end
	pnl.cont = cont
	cont.DoClick = function()
		if pnl:ContinueLeft() > 0 and not pnl.noAutoClose then
			pnl.denyAt = RealTime()
			return
		end
		surface.PlaySound(F.SND.select)
		F.CloseScreen(pnl)
	end

	-- a draw or logic error must never leave a blank screen that can't be
	-- closed: report it once, and give up on this screen if it keeps failing
	local function Guard(name, fn)
		return function(self, ...)
			local ok, err = pcall(fn, self, ...)
			if ok then return err end
			surface.SetAlphaMultiplier(1)
			self.hnsErrs = (self.hnsErrs or 0) + 1
			if self.hnsErrs == 1 then ErrorNoHalt("[HNSRoundEnd] " .. name .. " error: " .. tostring(err) .. "\n") end
			if self.hnsErrs > 30 and not self.hnsGaveUp then
				self.hnsGaveUp = true
				if hg.HNSRoundEndFailed then timer.Simple(0, hg.HNSRoundEndFailed) end
			end
		end
	end
	pnl.Paint = Guard("draw", pnl.Paint)
	pnl.Think = Guard("think", pnl.Think)

	return pnl
end

-- any error while building the screen: say so, take away the half-built
-- panel (an empty popup would swallow the mouse) and let the caller fall back
-- to the normal round end
function hg.OpenHNSRoundEnd()
	local ok, pnl = xpcall(OpenHNS, debug.traceback)
	if ok then return pnl end
	ErrorNoHalt("[HNSRoundEnd] failed to open: " .. tostring(pnl) .. "\n")
	local p = hg.FracRoundEndPanel
	if IsValid(p) and p.isHNS then p:Remove() end
	hg.FracRoundEndPanel = nil
	return nil
end
