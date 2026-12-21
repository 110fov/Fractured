-- Hide and Seek round end. The mode's red "THE SEEKERS WIN" (or blue
-- "THE HIDERS SURVIVED") banner grows to fill the screen and its title rises
-- into this screen's heading; this opens under it at that moment
-- (cl_hideandseek.lua calls hg.OpenHNSRoundEnd), so it reads as one move.
--
--   top   : the result, your team, duration / how many were found
--   left  : the seekers - the lead seeker's card big, the others beside it
--   right : the hiders in rows - who survived on top, who was found below
--   click any card to turn it over and look closer (same as the main screen)
--
-- Cards, portraits and sounds come from cl_roundend.lua (hg.FracRE).
hg = hg or {}

local function U(n) return math.floor(n * ScrH() / 1080) end

local function Fonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight, italic)
		surface.CreateFont(name, { font = face, size = math.max(10, U(size)), weight = weight or 400, italic = italic, antialias = true, extended = true })
	end
	mk("HNSRE_Cap", 15, 600)
	mk("HNSRE_Sub", 26, 400, true)
	mk("HNSRE_Line", 20, 400)
	mk("HNSRE_Section", 17, 600)
	mk("HNSRE_Count", 30, 500, true)
	mk("HNSRE_Empty", 24, 400, true)
end
Fonts()
hook.Add("OnScreenSizeChanged", "HNSRoundEnd_Fonts", Fonts)

local grad = Material("gui/gradient_down")
local gradUp = Material("gui/gradient_up")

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

local function Scr(text, delay)
	local sc = hg.FracScramble and hg.FracScramble(text) or { text = text }
	if hg.FracScrambleStart then hg.FracScrambleStart(sc, delay or 0, 0.5) end
	return sc
end
local function ScrText(sc) return hg.FracScrambleText and hg.FracScrambleText(sc) or sc.text end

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
	local TOP, BOTTOM = U(262), U(990)
	local LX0, LX1 = U(60), U(800)
	local RX0, RX1 = U(880), U(1860)
	local SPLIT = U(840)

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
					lead = F.NewCard(r.ply, "Lead Seeker", "L", mvp)
				else
					seekers[#seekers + 1] = F.NewCard(r.ply, nil, "M", mvp)
				end
			else
				local c = F.NewCard(r.ply, nil, "M", mvp)
				if r.alive then alive[#alive + 1] = c else dead[#dead + 1] = c end
			end
		end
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
		local you = res.mine == nil and "" or (res.mine and "YOUR TEAM WON" or "YOUR TEAM LOST")
		local parts = {}
		if RE.duration and F.Fresh() then parts[#parts + 1] = "ROUND  " .. F.Duration(RE.duration) end
		local total = #alive + #dead
		if total > 0 then parts[#parts + 1] = "FOUND  " .. #dead .. " / " .. total end
		if RE.mvp and RE.mvp.kills and RE.mvp.kills > 0 and F.Fresh() then
			parts[#parts + 1] = "MOST FOUND  " .. string.upper(RE.mvp.name or "") .. " (" .. RE.mvp.kills .. ")"
		end
		local stats = table.concat(parts, "     /     ")
		local want = { sub or "", you, stats }
		for i, text in ipairs(want) do
			if not head[i] or head[i].text ~= text then
				head[i] = { text = text, sc = Scr(text, (pnl.fromBanner and 0.1 or 0.4) + i * 0.18) }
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
				c.showLook = not c.showLook
				if c.showLook then F.QueueFull(c) end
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
		hovered.showLook = false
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
				local s = math.min(areaH / bigH, (LX1 - LX0) / bigW, 0.92)
				out[#out + 1] = { lead, (LX0 + LX1) / 2, TOP + areaH / 2, bigW, bigH, s }
			else
				local lw = U(430)
				local s = math.min(areaH / bigH, lw / bigW, 0.86)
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
		if #alive > 0 then secs[#secs + 1] = { list = alive, label = winner == 1 and "SURVIVED" or "STILL HIDDEN", col = Color(60, 120, 220) } end
		secs[#secs + 1] = { list = dead, label = "FOUND", col = Color(200, 35, 35) }
		local free = areaH - #secs * LH - (#secs - 1) * U(18)
		local y = TOP
		for si, sec in ipairs(secs) do
			local share = 1
			if #secs == 2 then
				local f = math.Clamp(#alive / math.max(#alive + #dead, 1), 0.3, 0.62)
				share = si == 1 and f or (1 - f)
			end
			local ah = free * share
			lab[#lab + 1] = { y = y, label = sec.label, n = #sec.list, col = sec.col }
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
		local col = hg.HNSBannerText and hg.HNSBannerText(winner) or Color(200, 35, 35)

		-- black (where the banner left off), then the room comes up out of it
		surface.SetDrawColor(0, 0, 0, 255)
		surface.DrawRect(0, 0, w, h)
		surface.SetAlphaMultiplier(a)
		surface.SetDrawColor(7, 7, 9, 255)
		surface.DrawRect(0, 0, w, h)
		surface.SetMaterial(grad)
		surface.SetDrawColor(col.r, col.g, col.b, 34)
		surface.DrawTexturedRect(0, 0, w, h * 0.5)
		surface.SetMaterial(gradUp)
		surface.SetDrawColor(0, 0, 0, 220)
		surface.DrawTexturedRect(0, h * 0.62, w, h * 0.38)
		draw.NoTexture()

		-- the mode's name, huge and faint, drifting
		surface.SetFont("FracRE_Watermark")
		local word = "HIDE AND SEEK     "
		local tw, th = surface.GetTextSize(word)
		local sc = 1.5
		local off = (now * U(30) / sc) % math.max(tw, 1)
		local m = Matrix()
		m:Translate(Vector(0, h * 0.62 - th * sc / 2, 0))
		m:Scale(Vector(sc, sc, 1))
		local oc = DisableClipping(true)
		cam.PushModelMatrix(m, true)
			local x = -off
			while x < w / sc do
				draw.SimpleText(word, "FracRE_Watermark", x, 0, Color(255, 255, 255, 7), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				x = x + tw
			end
		cam.PopModelMatrix()
		DisableClipping(oc)

		-- frame with corner ticks, and the split between the sides
		local fm, tick = U(22), U(26)
		surface.SetDrawColor(255, 255, 255, 22)
		surface.DrawOutlinedRect(fm, fm, w - fm * 2, h - fm * 2, 1)
		surface.SetDrawColor(255, 255, 255, 120)
		for _, c in ipairs({ { fm, fm, 1, 1 }, { w - fm, fm, -1, 1 }, { fm, h - fm, 1, -1 }, { w - fm, h - fm, -1, -1 } }) do
			surface.DrawRect(c[3] > 0 and c[1] or c[1] - tick, c[4] > 0 and c[2] or c[2] - 1, tick, 1)
			surface.DrawRect(c[3] > 0 and c[1] or c[1] - 1, c[4] > 0 and c[2] or c[2] - tick, 1, tick)
		end
		local sk = F.Ease((age - 0.4) / 0.8)
		surface.SetDrawColor(255, 255, 255, 30)
		surface.DrawRect(SPLIT, TOP - U(40), 1, (BOTTOM - TOP + U(40)) * sk)
		draw.SimpleText("ROUND OVER", "FracRE_Corner", fm + U(10), h - fm - U(8), Color(150, 150, 150, 160), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
		surface.SetAlphaMultiplier(1)

		-- the title: exactly where the banner put it
		if hg.HNSDrawTitle and hg.HNSTitleLayout then
			local tx, ty, ts = hg.HNSTitleLayout()
			hg.HNSDrawTitle(tx, ty, ts, self.fromBanner and 1 or F.Ease(age / 0.5), winner)
		end
		-- the lines under it
		local hy = { U(150), U(184), U(214) }
		local fonts = { "HNSRE_Sub", "HNSRE_Cap", "HNSRE_Line" }
		local cols = { Color(215, 215, 215), res2.mine and Color(235, 235, 235) or Color(140, 140, 140), Color(160, 160, 160) }
		for i, e in ipairs(head) do
			if e.text ~= "" then
				local k = F.Ease((age - 0.2 - i * 0.18) / 0.4)
				draw.SimpleText(ScrText(e.sc), fonts[i], w / 2, hy[i] + (1 - k) * U(8), Color(cols[i].r, cols[i].g, cols[i].b, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end

		local slots, labels = Layout()

		-- section headings
		local lk = F.Ease((age - 0.5) / 0.5)
		local function Heading(x0, x1, y, label, n, c, empty)
			draw.NoTexture()
			surface.SetDrawColor(c.r, c.g, c.b, 255 * lk)
			surface.DrawRect(x0, y + U(9), U(3), U(16))
			draw.SimpleText(label, "HNSRE_Section", x0 + U(14), y + U(17), Color(230, 230, 230, 255 * lk), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			surface.SetFont("HNSRE_Section")
			local lw = surface.GetTextSize(label)
			if n then draw.SimpleText(tostring(n), "HNSRE_Count", x0 + U(26) + lw, y + U(17), Color(c.r, c.g, c.b, 255 * lk), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
			surface.SetDrawColor(255, 255, 255, 30 * lk)
			surface.DrawRect(x0, y + U(34), (x1 - x0) * lk, 1)
			if empty then
				draw.SimpleText(winner == 1 and "Nobody was found." or "Nobody.", "HNSRE_Empty", x0 + U(14), empty.y, Color(140, 140, 140, 255 * lk), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
		end
		Heading(LX0, LX1, TOP - U(44), lead and (#seekers > 0 and "THE SEEKERS" or "THE SEEKER") or "THE SEEKERS", #seekers + (lead and 1 or 0), Color(200, 35, 35))
		for _, l in ipairs(labels) do Heading(RX0, RX1, l.y - U(4), l.label, l.n, l.col, l.empty) end
		if #all == 0 then
			local dots = string.rep(".", math.floor(now * 3) % 4)
			draw.SimpleText("tallying" .. dots, "HNSRE_Empty", w / 2, h * 0.6, Color(140, 140, 140, 220 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		-- portraits are rendered outside any card matrix, a couple per frame
		for _, c in ipairs(all) do
			if now >= c.dealAt - 0.3 then
				F.QueueAvatar(c)
				if not IsValid(c.ply) or c.ply:IsBot() or not c.avatar then F.QueuePortrait(c) end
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
				F.DrawCard(c, cx, cy, cw, ch, rot, s * (1 + c.hov * 0.05), flip, now)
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
				local face = e < 0.5 and function(c, fw, fh) F.DrawFrontStyled(c, fw, fh, now) end or F.DrawPhoto
				F.DrawCardRaw(zc, cx, cy, cw, ch, rot, sx, lift, face)
				if e > 0.95 then
					local ha = math.Clamp((e - 0.95) * 20, 0, 1)
					local label = zc.showLook and ((IsValid(zc.ply) and not zc.ply:IsBot()) and "SHOW STEAM PROFILE" or "SHOW PORTRAIT") or "SHOW APPEARANCE"
					surface.SetFont("FracRE_Hint")
					local lw, lh = surface.GetTextSize(label)
					local bw, bh = lw + U(40), lh + U(22)
					local bx, by = math.floor(w / 2 + tw2 / 2 + U(30)), math.floor(h / 2 - bh / 2)
					if bx + bw > w - U(20) then bx, by = math.floor(w / 2 - bw / 2), math.floor(h / 2 + th2 / 2 - bh) end
					zoom.btn = { x = bx, y = by, w = bw, h = bh }
					local mx2, my2 = self:CursorPos()
					local hot = mx2 >= bx and mx2 <= bx + bw and my2 >= by and my2 <= by + bh
					zoom.btnHov = Lerp(math.min(1, FrameTime() * 12), zoom.btnHov or 0, hot and 1 or 0)
					local hv = zoom.btnHov
					surface.SetDrawColor(240, 240, 240, (20 + 215 * hv) * ha)
					surface.DrawRect(bx, by, bw, bh)
					surface.SetDrawColor(240, 240, 240, 200 * ha)
					surface.DrawOutlinedRect(bx, by, bw, bh, 1)
					local tv = Lerp(hv, 235, 15)
					draw.SimpleText(label, "FracRE_Hint", bx + bw / 2, by + bh / 2, Color(tv, tv, tv, 255 * ha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
					if zc.showLook and not zc.full then
						draw.SimpleText("developing...", "FracRE_Hint", bx + bw / 2, by + bh + U(8), Color(140, 140, 140, 200 * ha), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
					end
					draw.SimpleText("CLICK ANYWHERE ELSE TO PUT IT BACK", "FracRE_Hint", w / 2, h - U(30), Color(140, 140, 140, 255 * ha), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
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
			draw.SimpleText("CLICK A CARD TO LOOK CLOSER", "FracRE_Hint", w / 2, h - U(40), Color(130, 130, 130, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
		end

		-- continue
		local left = self:ContinueLeft()
		local text = left > 0 and ("CONTINUE IN " .. math.ceil(left) .. "..") or "CONTINUE"
		local dk = math.max(0, 1 - (RealTime() - (self.denyAt or 0)) / 0.35)
		local jx = math.sin(RealTime() * 70) * U(9) * dk
		local v = left > 0 and 240 or 255
		draw.SimpleText(text, "FracRE_Continue", w - U(36) + jx, h - U(36), Color(v, v, v, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
	end

	function pnl:ContinueLeft()
		return RE.endTime and F.Fresh() and math.max(0, RE.endTime - CurTime() - 1.2) or 20
	end
	local cont = vgui.Create("DButton", pnl)
	cont:SetSize(U(470), U(70))
	cont:SetPos(W - U(36) - U(470), H - U(36) - U(64))
	cont:SetText("")
	cont.Paint = function(self, bw, bh)
		if self:IsHovered() and pnl:ContinueLeft() <= 0 then
			surface.SetDrawColor(240, 240, 240, 160)
			surface.DrawRect(U(20), bh - 3, bw - U(20), 1)
		end
		return true
	end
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
