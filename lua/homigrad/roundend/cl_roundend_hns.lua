-- Hide and Seek round end: the round played back. The mode's banner (red "The
-- seekers win", blue "The hiders survived") fills the screen, its title comes to
-- rest top left and this opens under it at that moment (cl_hideandseek.lua calls
-- hg.OpenHNSRoundEnd), so it reads as one move.
--
--   left  : the lead seeker, how many they found and executed, the other seekers
--   right : a line for every hider. A hand runs along the round's clock and paints
--           how long each of them stayed hidden; where the paint stops they were
--           found, and by whom
--   click anybody to look closer
--
-- Pictures, stats and sounds come from cl_roundend.lua (hg.FracRE).
hg = hg or {}

local K = hg.Kit
local function U(n) return math.floor(n * ScrH() / 1080) end
local function Clock(t) t = math.max(0, math.Round(t)) return ("%d:%02d"):format(math.floor(t / 60), t % 60) end

local function Fonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight, italic)
		surface.CreateFont(name, { font = face, size = math.max(10, U(size)), weight = weight or 400, italic = italic, antialias = true, extended = true })
	end
	local function head(name, size)
		surface.CreateFont(name, { font = K.HEAD, size = math.max(10, U(size)), weight = 400, antialias = true, extended = true })
	end
	mk("HNSRE_Sub", 27, 400)
	mk("HNSRE_Line", 22, 400)
	mk("HNSRE_Empty", 24, 400, true)
	mk("HNSRE_Axis", 20, 400)
	head("HNSRE_Row", 30)
	head("HNSRE_RowS", 21)
	head("HNSRE_LName", 54)
	head("HNSRE_LTag", 28)
	head("HNSRE_LNum", 84)
	head("HNSRE_ZName", 56)
	mk("HNSRE_ZLabel", 21, 400)
	mk("HNSRE_ZValue", 28, 500)
end
Fonts()
hook.Add("OnScreenSizeChanged", "HNSRoundEnd_Fonts", Fonts)

-- red seekers, blue hiders; the dead lose the colour, whichever side they were on
local SIDES = {
	seeker = { main = Color(196, 40, 36), paper = Color(128, 24, 21) },
	hider = { main = Color(62, 118, 214), paper = Color(33, 65, 122) },
}
local ASH = { main = Color(128, 126, 122), paper = Color(62, 60, 58) }
local PALE, SOFT = Color(240, 236, 228), Color(212, 206, 198)

local function Dead(card)
	if card.hnsOut then return false end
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

-- how it ended for them, in words
local function Fate(card, s, dead)
	if card.hnsOut then return "Got out" end
	if not dead then return card.hnsSeeker and "Still standing" or "Never found" end
	local f = card.hnsFate
	if f and f.exec and f.by ~= "" then return (f.how ~= "" and f.how or "Executed") .. ", by " .. f.by end
	if s and s.suicide then return "Took their own life" end
	local by = f and f.by ~= "" and f.by or (s and s.killedBy) or ""
	if by ~= "" then return (card.hnsSeeker and "Killed by " or "Found by ") .. by end
	return "Died"
end
local function Strip(card, w, h, top, side, edge)
	-- its shadow on the print first
	K.Grad("d", 0, top - h * 0.05, w, h * 0.09, 0, 0, 0, 150)
	K.Sheet(0, top, w, h - top, side.paper.r, side.paper.g, side.paper.b, 255, card.slot, false, edge)
	K.Grad("d", 0, top + edge, w, h - top - edge, 0, 0, 0, 95)
end

-- one of them up close: the big picture and the round they had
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
		local rowH = math.min(lh + vh + pad * 0.4, (h - pad * 0.6 - y) / 4)
		local function Cell(x, cy, label, value, cw)
			draw.SimpleText(label, "HNSRE_ZLabel", x, cy, Color(196, 188, 180, 200), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText(F.Fit(value, "HNSRE_ZValue", cw), "HNSRE_ZValue", x, cy + lh * 0.95, PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
		local hid = card.hnsFate and card.hnsFate.t or (not dead and card.hnsLasted)
		local cells = {
			card.hnsSeeker and { "Hiders found", tostring(card.hnsFound or s.kills or 0) } or { "Hidden for", hid and Clock(hid) or "Unknown" },
			card.hnsSeeker and { "Executions", tostring(card.hnsExecs or 0) } or { "Kills", tostring(s.kills or 0) },
			{ "Damage dealt", tostring(s.dealt or 0) },
			{ "Damage taken", tostring(s.taken or 0) },
			{ "Weapon", (s.favName and s.favName ~= "") and s.favName or "None" },
		}
		for i, c in ipairs(cells) do
			Cell(pad + ((i - 1) % 2) * colW, y + math.floor((i - 1) / 2) * rowH, c[1], c[2], colW - pad * 0.5)
		end
		Cell(pad, y + 3 * rowH, "Fate", Fate(card, s, dead), w - pad * 2)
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
-- the head out of a square portrait, in any box
local function Face(card, x, y, w, h, dead)
	surface.SetDrawColor(13, 12, 12, 255)
	surface.DrawRect(x, y, w, h)
	local pic = card.portrait or card.avatar
	if pic then
		surface.SetMaterial(pic)
		if dead then surface.SetDrawColor(105, 104, 103, 255) else surface.SetDrawColor(255, 255, 255, 255) end
		local v = math.min(h / w, 1)
		surface.DrawTexturedRectUV(x, y, w, h, 0, (1 - v) * 0.22, 1, (1 - v) * 0.22 + v)
	end
	draw.NoTexture()
	K.Inset(x, y, w, h, h * 0.18, 130)
end

-- struck out by hand, two strokes; k 0..1
local function Cross(x, y, r, k, c, a)
	local k1, k2 = math.Clamp(k * 2, 0, 1), math.Clamp(k * 2 - 1, 0, 1)
	if k1 > 0 then K.Line(x - r, y - r * 0.9, x - r + r * 2.1 * k1, y - r * 0.9 + r * 1.9 * k1, U(6), c.r, c.g, c.b, a) end
	if k2 > 0 then K.Line(x + r, y - r, x + r - r * 1.9 * k2, y - r + r * 2.1 * k2, U(6), c.r, c.g, c.b, a) end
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

	-- the skip vote (cl_roundend_skip.lua) goes in the bottom row, left of CONTINUE
	pnl.FracSkipRect = { x = W - U(36) - U(470) - U(20) - U(240), y = H - U(80), w = U(240), h = U(40) }

	-- left column, then for the lines: faces, names, the clock from TX0 to TX1
	local LX, LW = U(110), U(420)
	local FX, NX = U(640), U(742)
	local TX0, TX1 = U(980), W - U(110)
	local TOP, BOTTOM = U(262), U(940)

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
	local lead, seekers, hiders, all = nil, {}, {}, {}
	local nAlive, nDead = 0, 0
	local lasted = math.max(res.lasted or 0, 0)
	if lasted < 1 then lasted = math.max(RE.duration or 0, 1) end
	local wait = math.Clamp(res.wait or 0, 0, lasted)

	-- the hand: starts once the screen stands, runs through the whole round
	local RUN0, RUN
	local function Hand(now)
		if not RUN0 then return 0 end
		return math.Clamp((now - RUN0) / RUN, 0, 1) * lasted
	end

	-- the stats know nothing of hide and seek: name the roles on them
	local function TagStats()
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
		TagStats()
		if #all > 0 then return end
		for _, r in ipairs(Roster()) do
			if not IsValid(r.ply) then continue end
			local s = F.StatsOf(r.ply)
			local isLead = r.lead and not lead
			local c = F.NewCard(r.ply, nil, isLead and "L" or "M", RE.mvp ~= nil and s == RE.mvp)
			c.hnsSeeker, c.hnsLead, c.hnsAlive = r.seeker, isLead, r.alive
			c.hnsOut = r.out
			c.hnsFound, c.hnsExecs, c.hnsFate, c.hnsLasted = r.found, r.execs, r.fate, lasted
			all[#all + 1] = c
			if isLead then lead = c
			elseif r.seeker then seekers[#seekers + 1] = c
			else
				hiders[#hiders + 1] = c
				local dead = r.alive == false
				if dead then nDead = nDead + 1 else nAlive = nAlive + 1 end
				c.stop = dead and math.Clamp(r.fate and r.fate.t or lasted, 1, lasted) or lasted
			end
		end
		if #all == 0 then return end
		-- the lead seeker left: the first seeker takes their place
		if not lead and #seekers > 0 then lead = table.remove(seekers, 1) end
		table.sort(seekers, function(a, b) return (a.hnsFound or 0) > (b.hnsFound or 0) end)
		-- the longest hidden on top, so the crosses climb
		table.sort(hiders, function(a, b)
			local la, lb = a.hnsAlive ~= false, b.hnsAlive ~= false
			if la ~= lb then return la end
			if a.stop ~= b.stop then return a.stop > b.stop end
			return a.ply:EntIndex() < b.ply:EntIndex()
		end)
		if winner == nil then winner = nAlive > 0 and 1 or 0 end
		RUN0 = RealTime() + (pnl.fromBanner and 0.9 or 1.2)
		RUN = math.Clamp(2.6 + nDead * 0.3, 3, 5.5)
	end
	Build()
	pnl.OnStats = function() Build() end

	local head = { "", "" }
	local function RefreshHead()
		local s
		if hg.HNSBannerText then _, _, s = hg.HNSBannerText(winner) end
		local parts = { s or "" }
		if #hiders > 0 then parts[#parts + 1] = nDead .. " of " .. #hiders .. " found in " .. Clock(lasted) .. "." end
		if res.mine ~= nil then parts[#parts + 1] = res.mine and "Your team won." or "Your team lost." end
		head[1] = table.concat(parts, "  ")
		local first = hiders[1]
		if first and first.hnsAlive == false then
			local st = F.StatsOf(first.ply)
			head[2] = (st and st.name or F.NameOf(first.ply)) .. " stayed hidden the longest."
		elseif #hiders > 0 then
			head[2] = nAlive == #hiders and (first.hnsOut and "Everybody got out." or "Nobody was found.") or (nAlive == 1 and "One of them was never found." or nAlive .. " of them were never found.")
		end
	end

	local hovered
	local zoom = { card = nil, k = 0, target = 0 }
	local scroll, scrollTo, rowsH = 0, 0, 0

	pnl.Think = function(self)
		local now = RealTime()
		if not self.Closing and self:GetAlpha() < 255 then self:SetAlpha(255) end
		if zoom.card then
			zoom.k = math.Approach(zoom.k, zoom.target, FrameTime() / 0.38)
			if zoom.target == 0 and zoom.k <= 0 then zoom.card = nil end
		end
		if (self.nextHead or 0) < now then self.nextHead = now + 0.5 RefreshHead() end

		-- the hand reaches somebody
		local at = Hand(now)
		for _, c in ipairs(hiders) do
			if not c.hitAt and RUN0 and now > RUN0 and at >= c.stop then
				c.hitAt = now
				if c.hnsAlive == false and (self.marks or 0) < 10 then
					self.marks = (self.marks or 0) + 1
					surface.PlaySound(F.SND.flip)
				end
			end
		end

		local mx, my = self:CursorPos()
		if zoom.card then
			hovered = nil
			self:SetCursor("hand")
		else
			local h2
			for _, c in ipairs(all) do
				if c.hx and mx >= c.hx and mx <= c.hx + c.hw and my >= c.hy and my <= c.hy + c.hh then h2 = c break end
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

	pnl.OnMouseWheeled = function(_, d)
		scrollTo = math.Clamp(scrollTo - d * U(90), 0, math.max(0, rowsH - (BOTTOM - TOP)))
	end

	pnl.OnMousePressed = function(self, code)
		if code ~= MOUSE_LEFT then return end
		if zoom.card then
			if zoom.target ~= 1 then return end
			local b = zoom.btn
			local mx, my = self:CursorPos()
			if b and mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
				zoom.card.showSteam = not zoom.card.showSteam
				surface.PlaySound(F.SND.select)
				return
			end
			zoom.target = 0
			surface.PlaySound(F.SND.flip)
			return
		end
		if not hovered then return end
		zoom.card, zoom.k, zoom.target = hovered, 0, 1
		hovered.showSteam = false
		F.QueueFull(hovered)
		surface.PlaySound(F.SND.flip)
	end

	local function Name(c)
		local s = F.StatsOf(c.ply)
		return s and s.name or F.NameOf(c.ply)
	end
	local function Spot(c, x, y, w, h) c.hx, c.hy, c.hw, c.hh = x, y, w, h end
	-- how many a seeker had found by now
	local function FoundBy(c, now)
		local n = c.hnsFound or 0
		if n == 0 or Hand(now) >= lasted then return n end
		local passed = 0
		for _, o in ipairs(hiders) do if o.hnsAlive == false and o.hitAt then passed = passed + 1 end end
		return math.min(n, math.floor(n * passed / math.max(nDead, 1) + 0.5))
	end

	-- the lead seeker, no frame: the picture comes out of the dark
	local function DrawLead(c, now, age)
		local a = F.Ease((age - 0.25) / 0.9)
		if a <= 0 then return end
		local dead = Dead(c)
		local x, y, s = LX - U(20), U(226), LW + U(20)
		Spot(c, LX, y, LW, U(560))
		local pic = c.full or c.portrait or c.avatar
		if pic then
			surface.SetMaterial(pic)
			local v = (dead and 120 or 255) * (0.88 + 0.12 * math.Clamp(c.hov or 0, 0, 1))
			surface.SetDrawColor(v, v, v, 255 * a)
			surface.DrawTexturedRect(x, y - (1 - a) * U(14), s, s)
			draw.NoTexture()
		end
		-- its edges go into the room
		K.Grad("l", x, y - U(16), s * 0.3, s + U(20), 8, 7, 7, 255)
		K.Grad("r", x + s * 0.7, y - U(16), s * 0.3 + 1, s + U(20), 8, 7, 7, 255)
		K.Grad("u", x, y - U(16), s, s * 0.25, 8, 7, 7, 255)
		K.Grad("d", x, y + s * 0.5, s, s * 0.5 + U(4), 8, 7, 7, 255)

		local ny = y + s - U(52)
		local col = dead and ASH.main or SIDES.seeker.main
		K.Text(c.hnsLead and "Lead seeker" or "Seeker", "HNSRE_LTag", LX, ny, Color(col.r + 30, col.g + 24, col.b + 24, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 0.6)
		K.Text(F.Fit(Name(c), "HNSRE_LName", LW), "HNSRE_LName", LX, ny + U(42), Color(240, 236, 228, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 0.6)
		local by = ny + U(112)
		local n = tostring(FoundBy(c, now))
		if n ~= c.lastN then c.lastN, c.bump = n, now end
		local b = 1 - math.Clamp((now - (c.bump or 0)) / 0.35, 0, 1)
		K.Text(n, "HNSRE_LNum", LX, by - U(6) * b, Color(240, 236 - 130 * b, 228 - 140 * b, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 0.5)
		draw.SimpleText("found", "HNSRE_Sub", LX + K.TextW(n, "HNSRE_LNum") + U(12), by + U(16), Color(180, 174, 166, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		local ex = c.hnsExecs or 0
		local ek = RUN0 and F.Ease((now - RUN0 - RUN) / 0.6) or 0
		if ex > 0 and ek > 0 then
			local x2 = LX + U(210)
			K.Text(tostring(ex), "HNSRE_LNum", x2, by, Color(214, 62, 54, 255 * a * ek), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 0.5)
			draw.SimpleText("executed", "HNSRE_Sub", x2 + K.TextW(tostring(ex), "HNSRE_LNum") + U(12), by + U(16), Color(180, 174, 166, 255 * a * ek), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end

	-- the other seekers under them
	local function DrawSeekers(now, age)
		local y0 = lead and U(806) or TOP
		local n = #seekers
		if n == 0 then return end
		local rh = math.min(U(56), (U(1040) - y0) / n)
		for i, c in ipairs(seekers) do
			local k = F.Ease((age - 0.5 - i * 0.08) / 0.5)
			local y = y0 + (i - 1) * rh
			Spot(c, LX, y, LW, rh)
			if k > 0 then
				local dead = Dead(c)
				local fh = rh - U(8)
				surface.SetAlphaMultiplier(k)
				Face(c, LX, y, fh * 1.25, fh, dead)
				local tx = LX + fh * 1.25 + U(14)
				local font = rh > U(40) and "HNSRE_Row" or "HNSRE_RowS"
				local v = 1 + 0.12 * math.Clamp(c.hov or 0, 0, 1)
				local col = dead and Color(130 * v, 128 * v, 124 * v) or Color(212 * v, 206 * v, 198 * v)
				draw.SimpleText(F.Fit(Name(c), font, LX + LW - U(70) - tx), font, tx, y + fh / 2, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				draw.SimpleText(tostring(FoundBy(c, now)), font, LX + LW, y + fh / 2, dead and col or Color(214, 72, 62), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
				surface.SetAlphaMultiplier(1)
			end
		end
	end

	local function TimeX(t) return TX0 + (TX1 - TX0) * t / lasted end

	-- the clock along the top, and the moment the seekers were let in
	local function DrawClock(now, age, bottom)
		local a = F.Ease((age - 0.4) / 0.6)
		if a <= 0 then return end
		local at = Hand(now)
		local step = lasted <= 100 and 15 or (lasted <= 210 and 30 or (lasted <= 600 and 60 or 120))
		local y = TOP - U(22)
		for t = 0, lasted, step do
			local x = TimeX(t)
			local gone = t <= at
			surface.SetDrawColor(210, 204, 196, (gone and 34 or 16) * a)
			surface.DrawRect(x, TOP, 1, bottom - TOP)
			if lasted - t > step * 0.35 then
				draw.SimpleText(Clock(t), "HNSRE_Axis", x, y, Color(186, 180, 172, (gone and 230 or 100) * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
		draw.SimpleText(Clock(lasted), "HNSRE_Axis", TX1, y, Color(186, 180, 172, 200 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		if wait > 1 then
			local x = TimeX(wait)
			local k = F.Ease((at - wait) / math.max(lasted * 0.05, 1))
			surface.SetDrawColor(200, 44, 38, 150 * a * (0.25 + 0.75 * k))
			surface.DrawRect(x, TOP - U(6), U(2), bottom - TOP + U(6))
			if k > 0 then
				local text = "Seekers let in"
				draw.SimpleText(text, "HNSRE_Line", math.max(x, TX0 + K.TextW(text, "HNSRE_Line") / 2), y - U(24), Color(214, 72, 62, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
	end

	local function DrawRow(c, y, rh, now, at)
		local dead = c.hnsAlive == false
		local found = dead and c.hitAt
		local hk = math.Clamp(c.hov or 0, 0, 1)
		local fh = rh - U(rh > U(60) and 12 or 6)
		local cy = y + fh / 2
		local big = rh >= U(54)
		if hk > 0 then
			K.Grad("l", FX - U(12), y - U(4), TX1 - FX, fh + U(8), 200, 196, 188, 22 * hk)
		end
		Face(c, FX, y, math.min(fh * 1.2, U(86)), fh, found)
		local font = big and "HNSRE_Row" or "HNSRE_RowS"
		draw.SimpleText(F.Fit(Name(c), font, TX0 - NX - U(24)), font, NX, cy, found and Color(142, 139, 134) or Color(236, 232, 224), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		-- how long they stayed hidden
		local x1 = TimeX(c.stop)
		local th = fh * (big and 0.5 or 0.6)
		local k = math.Clamp(at / c.stop, 0, 1)
		local drain = found and F.Ease((now - c.hitAt) / 0.6) or 0
		local r, g, b = Lerp(drain, 62, 60), Lerp(drain, 112, 74), Lerp(drain, 190, 98)
		if k > 0 then K.Stroke(TX0 - U(6), cy - th / 2, x1 - TX0 + U(10), th, k, r, g, b, 255) end
		if not c.hitAt then return end
		local mk = math.Clamp((now - c.hitAt) / 0.28, 0, 1)
		local s = F.StatsOf(c.ply)
		local fate = Fate(c, s, dead)
		local text = K.Say("hnsre" .. c.ply:EntIndex(), fate, 0.05, 0.5)
		local font2 = big and "HNSRE_Sub" or "HNSRE_Line"
		if dead then
			Cross(x1, cy, math.min(fh * 0.24, U(15)), mk, SIDES.seeker.main, 255)
			local when = Clock(c.stop)
			local ink = Color(222, 214, 204, 255 * mk)
			-- beside the cross, or on the paint when there is no room left
			if x1 + U(40) + K.TextW(when .. fate, font2) < W - U(40) then
				K.Text(when, font2, x1 + U(28), cy, Color(214, 84, 74, 255 * mk), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 0.5)
				K.Text(text, font2, x1 + U(40) + K.TextW(when, font2), cy, ink, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 0.5)
			else
				K.Text(when .. "   " .. text, font2, x1 - U(30), cy, ink, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER, 0.7)
			end
		else
			K.Text(text, font2, x1 - U(24), cy, Color(240, 236, 228, 255 * mk), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER, 0.6)
		end
	end

	pnl.Paint = function(self, w, h)
		local now = RealTime()
		local age = now - self.OpenTime
		local a = F.Ease((age - (self.fromBanner and 0.15 or 0)) / 0.6)
		local at = Hand(now)

		-- black (where the banner left off), then the room comes up out of it
		surface.SetDrawColor(8, 7, 7, 255)
		surface.DrawRect(0, 0, w, h)
		K.Glow(w * 0.62, h * 0.52, w * 0.5, h * 0.55, 38, 52, 74, 46 * a)
		if hg.DrawRoundEndMode then hg.DrawRoundEndMode(self, U(640), U(120), w - U(750), h - U(260), a * 0.7) end

		-- pictures are rendered outside any matrix, a couple per frame
		for _, c in ipairs(all) do
			F.QueueAvatar(c)
			F.QueuePortrait(c)
			F.HoverSpring(c, hovered == c and 1 or 0)
		end
		if lead and not lead.askedFull and age > 0.6 then lead.askedFull = true F.QueueFull(lead) end

		local oldClip = DisableClipping(true)
		local ok, err = pcall(function()
			if lead then DrawLead(lead, now, age) end
			DrawSeekers(now, age)

			if #hiders > 0 then
				local area = BOTTOM - TOP
				local rh = math.Clamp(area / #hiders, U(38), U(112))
				rowsH = rh * #hiders
				scroll = K.To(scroll, scrollTo, 14)
				local over = rowsH > area + 1
				local bottom = TOP + math.min(rowsH, area)
				DrawClock(now, age, bottom)
				if over then render.SetScissorRect(0, TOP, w, BOTTOM, true) end
				for i, c in ipairs(hiders) do
					local y = TOP + (i - 1) * rh - scroll + U(4)
					local shown = y > TOP - rh and y < BOTTOM
					if shown and not (over and (y < TOP - U(4) or y + rh > BOTTOM + U(8))) then Spot(c, FX - U(12), y, w - U(60) - FX, rh) else c.hx = nil end
					local k = F.Ease((age - 0.3 - math.min(i, 12) * 0.05) / 0.45)
					if shown and k > 0 then
						surface.SetAlphaMultiplier(k)
						DrawRow(c, y, rh, now, at)
						surface.SetAlphaMultiplier(1)
					end
				end
				if over then render.SetScissorRect(0, 0, 0, 0, false) end
				-- the hand
				local ha = RUN0 and math.Clamp((now - RUN0) / 0.3, 0, 1) * (1 - math.Clamp((now - RUN0 - RUN) / 0.6, 0, 1)) or 0
				if ha > 0 then
					local x = TimeX(at)
					K.Grad("r", x - U(60), TOP - U(8), U(60), bottom - TOP + U(8), 230, 224, 214, 14 * ha)
					surface.SetDrawColor(240, 234, 224, 230 * ha)
					surface.DrawRect(x - 1, TOP - U(8), U(2), bottom - TOP + U(8))
				end
			else
				draw.SimpleText(#all == 0 and "Counting" .. string.rep(".", math.floor(now * 3) % 4) or "Nobody was hiding.", "HNSRE_Empty", FX, TOP + U(30), Color(140, 140, 140, 220 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end

			-- the title: exactly where the banner put it
			if hg.HNSDrawTitle and hg.HNSTitleLayout then
				local tx, ty, ts = hg.HNSTitleLayout(winner)
				hg.HNSDrawTitle(tx, ty, ts, self.fromBanner and 1 or F.Ease(age / 0.5), winner)
			end
			local k1 = F.Ease((age - 0.3) / 0.4)
			draw.SimpleText(head[1], "HNSRE_Sub", LX, U(154), Color(206, 200, 192, 255 * k1), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			if RUN0 and now > RUN0 + RUN + 0.3 and head[2] ~= "" then
				draw.SimpleText(K.Say("hnsre_last", head[2], 0, 0.7), "HNSRE_Sub", FX, U(976), Color(206, 200, 192, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end

			-- somebody up close: their sheet comes out of the line
			local zc = zoom.card
			zoom.btn = nil
			if zc then
				local e = K.InOut(zoom.k)
				surface.SetDrawColor(0, 0, 0, 220 * e)
				surface.DrawRect(0, 0, w, h)
				local th2 = math.floor(h * 0.84)
				local tw2 = math.floor(th2 * 0.676)
				local fx = zc.hx and zc.hx + U(50) or w / 2
				local fy = zc.hy and zc.hy + zc.hh / 2 or h / 2
				if e > 0.02 then
					render.PushFilterMag(TEXFILTER.ANISOTROPIC)
					render.PushFilterMin(TEXFILTER.ANISOTROPIC)
					local ok2, err2 = pcall(DrawRaw, zc, Lerp(e, fx, w / 2), Lerp(e, fy, h / 2), tw2, th2, (1 - e) * -5, 1, Lerp(e, 0.06, 1), CardDetail)
					render.PopFilterMag()
					render.PopFilterMin()
					if not ok2 then error(err2, 0) end
				end
				if e > 0.95 then
					local label = zc.showSteam and "Appearance" or "Steam picture"
					surface.SetFont("FracK_Num")
					local lw, lh = surface.GetTextSize(label)
					local bw, bh = lw + U(70), lh + U(24)
					local bx, by = math.floor(w / 2 + tw2 / 2 + U(30)), math.floor(h / 2 - bh / 2)
					zoom.btn = { x = bx, y = by, w = bw, h = bh }
					local mx, my = self:CursorPos()
					local hot = mx >= bx and mx <= bx + bw and my >= by and my <= by + bh
					zoom.btnHov = K.To(zoom.btnHov or 0, hot and 1 or 0, 14)
					K.Painted(label, "FracK_Num", bx + U(20), by + bh / 2, 0, K.Out(zoom.btnHov), 1)
					if not zc.showSteam and not zc.full then
						draw.SimpleText("Developing...", "FracRE_Hint", bx + U(20), by + bh + U(4), Color(140, 140, 140, 200), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
					end
					draw.SimpleText("Click anywhere else to put it back", "FracRE_Hint", w / 2, h - U(30), Color(140, 140, 140, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
				end
			end
		end)
		DisableClipping(oldClip)
		if not ok then
			render.SetScissorRect(0, 0, 0, 0, false)
			surface.SetAlphaMultiplier(1)
			error(err, 0)
		end

		if not zoom.card and #all > 0 then
			draw.SimpleText("Click anybody to look closer", "FracRE_Hint", FX, h - U(56), Color(130, 130, 130, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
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
