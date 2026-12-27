-- Full-screen skill tree (bystander): scraps of paper pinned up in the dark and
-- tied together with thread. What you own is lit, red thread runs between it.
--
--   left   : ability switches (any you own, power split between them) and the
--            single tree you play (its loadout and tier bonuses)
--   middle : the tree. Doctor / Cook / Builder hang off your picture;
--            Huntsman and Engineer sit behind blue passes above and below
--   right  : the picked scrap written out, what it needs, hold to unlock
hg.occs = hg.occs or {}
local O = hg.occs
local K = hg.Kit

local function U(n) return math.floor(n * ScrH() / 1080) end

-- the kit's faces, plus the handful of sizes only this menu needs
K.Fonts("FracSkills", function(mk)
	mk("FracSK_Role", 34, 400, K.HEAD)
	mk("FracSK_Node", 44, 400, K.HEAD)
	mk("FracSK_Note", 20, 400)
	mk("FracSK_NoteItalic", 20, 400, nil, true)
end)

local PALE = Color(232, 229, 221)
local SOFT = Color(170, 166, 158)
local FAINT = Color(98, 95, 91)
local INK = Color(26, 23, 21)
local INKSOFT = Color(92, 84, 76)

-- the thing that says what the role is about (the scrap with its name on)
local PROP = {
	doctor = "weapon_medkit_sh",
	huntsman = "weapon_winchester",
	cook = "weapon_pan",
	builder = "weapon_hammer",
	engineer = "weapon_hg_wrench",
}

local function Money(n)
	return string.Comma(math.floor(n or 0))
end

local function LevelAndMoney(ply)
	return ply:GetNWInt("hg_xp_level", 1), ply:GetNWInt("hg_xp_fracture", 0)
end

local function State(ply, role, key)
	local lv, money = LevelAndMoney(ply)
	return O.NodeState(ply, role, key, lv, money)
end

local function NodeTitle(role, node)
	local name = O.Info[role].name
	if node.key == "gate" then return name .. " pass" end
	if node.key == "base" then return name end
	return name .. " tier " .. node.key:sub(2)
end

local function NodeDesc(role, node)
	local info = O.Info[role]
	local d = info.details and info.details[node.key]
	if d then return d end
	if node.key == "gate" then
		return "A checkpoint. Opens the way to the " .. info.name .. ", one of the strongest roles."
	end
	if node.key == "base" then return info.tiers[1] end
	return info.tiers[tonumber(node.key:sub(2)) + 1]
end

local function Send(name, ...)
	local args = { ... }
	net.Start(name)
	for _, a in ipairs(args) do
		if isbool(a) then net.WriteBool(a) else net.WriteString(a) end
	end
	net.SendToServer()
end

---------------------------------------------------------------------------
local skillsFrame
local selected = { role = "cook", key = "base" }

local function CloseSkillsMenu(skipPause)
	if IsValid(skillsFrame) and skillsFrame.Return then skillsFrame:Return(skipPause) end
end

---------------------------------------------------------------------------
-- left: what is switched on, and which tree you play
---------------------------------------------------------------------------
local function BuildLeft(frame, x, y, w, h)
	local ply = LocalPlayer()
	local left = vgui.Create("EditablePanel", frame)
	left:SetPos(x - U(18), y)
	left:SetSize(w + U(18), h)
	left.Paint = function() end
	local pad = U(18)
	local rowH = math.min(U(46), math.floor((h - U(250)) / (#O.TreeOrder * 2)))

	local function Head(text, sub, cy)
		local p = vgui.Create("EditablePanel", left)
		p:SetPos(pad, cy)
		p:SetSize(w, U(72))
		p:SetMouseInputEnabled(false)
		p.Paint = function()
			draw.SimpleText(text, "FracK_Sub", 0, 0, PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText(sub, "FracK_Small", U(1), U(38), SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
		return cy + U(74)
	end

	-- one row: the name, a brush stroke behind it when it is on, a word at the end
	local function Row(role, cy, isOn, word, click)
		local b = vgui.Create("DButton", left)
		b:SetPos(0, cy)
		b:SetSize(w + pad, rowH)
		b:SetText("")
		b.hov, b.on = 0, 0
		b.Paint = function(self, bw, bh)
			local owned = O.Owned(ply, role, "base")
			local on = owned and isOn()
			local hot = owned and self:IsHovered()
			if hot and not self.was then surface.PlaySound("ui/buttonrollover.wav") end
			self.was = hot
			self.hov = K.To(self.hov, hot and 1 or 0, 14)
			self.on = K.To(self.on, on and 1 or 0, 11)
			local k = K.Out(self.on)
			local tw = K.TextW(O.Info[role].name, "FracK_Large")
			K.Stroke(0, U(3), tw + U(90), bh - U(6), k, 218, 213, 202, 255)
			local v = owned and Lerp(k, 170 + 70 * self.hov, 18) or 84
			draw.SimpleText(O.Info[role].name, "FracK_Large", pad + U(5) * self.hov * (1 - k), bh / 2, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			local text, bright = word(owned, on)
			draw.SimpleText(text, "FracK_Small", bw - U(4), bh / 2, bright and PALE or (owned and SOFT or FAINT), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			return true
		end
		b.DoClick = function()
			if not O.Owned(ply, role, "base") then surface.PlaySound("buttons/button10.wav") return end
			surface.PlaySound("shitty/tap_release.wav")
			click()
		end
		return cy + rowH
	end

	local cy = Head("Abilities", "Any you own. They share their power.", 0)
	for _, role in ipairs(O.TreeOrder) do
		cy = Row(role, cy, function() return O.Toggled(ply, role) end, function(owned, on)
			if not owned then return "not learned" end
			if on then return math.Round(O.Power(ply, role) * 100) .. "%", true end
			return "off"
		end, function() Send("hg_occ_toggle", role, not O.Toggled(ply, role)) end)
	end

	cy = Head("Tree", "Play one for its loadout and tiers.", cy + U(26))
	for _, role in ipairs(O.TreeOrder) do
		cy = Row(role, cy, function() return O.SelectedTree(ply) == role end, function(owned, on)
			if not owned then return "not learned" end
			for t = 3, 1, -1 do if O.Owned(ply, role, "t" .. t) then return "tier " .. t, on end end
			return "no tiers yet", on
		end, function()
			-- playing a tree needs its ability on, so switch it on too
			if not O.Toggled(ply, role) then Send("hg_occ_toggle", role, true) end
			Send("hg_occ_tree", role)
		end)
	end

	local foot = vgui.Create("EditablePanel", left)
	foot:SetPos(pad, cy + U(12))
	foot:SetSize(w, U(52))
	foot:SetMouseInputEnabled(false)
	foot.Paint = function()
		local n = O.CountToggled(ply)
		local text = (O.IsHero(ply) and "The hero has no occupation this round.")
			or (n == 1 and "One ability on, at full power.")
			or (n > 1 and (n .. " abilities on, at " .. math.Round(100 / n) .. "% power each.")) or "No abilities on."
		draw.SimpleText(text, "FracK_Small", 0, 0, SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
end

---------------------------------------------------------------------------
-- middle: the scraps and the thread
---------------------------------------------------------------------------
local function BuildTree(frame, x, y, w, h)
	local ply = LocalPlayer()
	local canvas = vgui.Create("EditablePanel", frame)
	canvas:SetPos(x, y)
	canvas:SetSize(w, h)

	local cols = 6 -- your picture + 5
	local colW = w / cols
	local rowH = h / #O.TreeOrder
	local tierS = math.floor(math.min(colW * 0.62, rowH * 0.6))
	local baseW, baseH = math.floor(colW * 0.96), math.floor(rowH * 0.74)

	local function ColX(c) return colW * (c + 1) + colW / 2 end -- c = -1 is the picture
	local nodes, links = {}, {}
	for r, role in ipairs(O.TreeOrder) do
		local cy = rowH * (r - 1) + rowH * 0.46
		-- open roles start in column 0; gated roles put their pass there
		-- (under/over Doctor and Builder) so their name lands in column 1
		for i, node in ipairs(O.NodesFor(role)) do
			local nw, nh = tierS, tierS
			if node.key == "base" then nw, nh = baseW, baseH
			elseif node.checkpoint then nw, nh = math.floor(colW * 0.7), math.floor(rowH * 0.4) end
			local seed = #nodes + 1
			-- pinned up by hand: nothing hangs quite straight
			local n = { role = role, key = node.key, node = node, x = ColX(i - 1), y = cy, w = nw, h = nh, idx = seed, tilt = ((seed * 37) % 11 - 5) * 0.55, k = 0 }
			nodes[#nodes + 1] = n
			if i > 1 then links[#links + 1] = { nodes[#nodes - 1], n } end
		end
	end
	local function Find(role, key)
		for _, n in ipairs(nodes) do if n.role == role and n.key == key then return n end end
	end
	-- passes hang off Doctor / Builder; the open roles chain together
	links[#links + 1] = { Find("doctor", "base"), Find("huntsman", "gate"), spine = true }
	links[#links + 1] = { Find("doctor", "base"), Find("cook", "base"), spine = true }
	links[#links + 1] = { Find("cook", "base"), Find("builder", "base"), spine = true }
	links[#links + 1] = { Find("builder", "base"), Find("engineer", "gate"), spine = true }

	-- your picture, tied to Cook (the middle of the tree)
	local cookN = Find("cook", "base")
	local ps = math.floor(math.min(colW * 0.86, rowH * 0.86))
	local you = { x = ColX(-1), y = cookN.y, w = ps, h = ps * 1.16, tilt = -3 }

	-- where the thread is pinned: the top edge of a scrap, a little in
	local function Pin(n)
		return n.x, n.y - n.h / 2 + U(9)
	end

	-- a thread that sags, drawn as far as k (0..1)
	local function Thread(x1, y1, x2, y2, k, r, g, b, a, t)
		local len = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
		local sag = math.abs(x2 - x1) > U(20) and len * 0.09 or 0
		local side = sag == 0 and len * 0.05 or 0
		local segs = 14
		local px, py = x1, y1
		for i = 1, segs do
			local f = i / segs
			if f - 1 / segs >= k then break end
			f = math.min(f, k)
			local bend = 4 * f * (1 - f)
			local nx, ny = Lerp(f, x1, x2) + side * bend, Lerp(f, y1, y2) + sag * bend
			K.Line(px + U(2), py + U(4), nx + U(2), ny + U(4), t, 0, 0, 0, a * 0.4)
			K.Line(px, py, nx, ny, t, r, g, b, a)
			px, py = nx, ny
		end
	end

	local function DrawLinks(spine, age)
		for li, l in ipairs(links) do
			local p, q = l[1], l[2]
			if p and q and (l.spine or false) == spine then
				local lit = O.Owned(ply, p.role, p.key) and O.Owned(ply, q.role, q.key)
				local half = O.Owned(ply, p.role, p.key) or O.Owned(ply, q.role, q.key)
				local px, py = Pin(p)
				local qx, qy = Pin(q)
				local kk = K.InOut((age - 0.25 - li * 0.02) / 0.5)
				if lit then Thread(px, py, qx, qy, kk, 172, 30, 26, 255, U(2.6))
				elseif half then Thread(px, py, qx, qy, kk, 122, 74, 68, 235, U(2))
				else Thread(px, py, qx, qy, kk, 74, 70, 67, 220, U(1.6)) end
			end
		end
	end

	local hovered
	canvas.Think = function(self)
		local mx, my = self:ScreenToLocal(gui.MousePos())
		local h2
		if self:IsHovered() then
			for _, n in ipairs(nodes) do
				if math.abs(mx - n.x) <= n.w / 2 + 4 and math.abs(my - n.y) <= n.h / 2 + 4 then h2 = n break end
			end
		end
		if h2 ~= hovered and h2 then surface.PlaySound("ui/buttonrollover.wav") end
		hovered = h2
		self:SetCursor(hovered and "hand" or "arrow")
	end
	canvas.OnMousePressed = function(self, code)
		if code ~= MOUSE_LEFT or not hovered then return end
		selected.role, selected.key = hovered.role, hovered.key
		surface.PlaySound("shitty/tap_release.wav")
		if IsValid(frame.Detail) then frame.Detail:Restart() end
	end

	local openT = RealTime() + 0.15
	canvas.Paint = function(self, cw, ch)
		local now = RealTime()
		local age = now - openT
		local old = DisableClipping(true)
		local sx, sy = self:LocalToScreen(0, 0)

		-- your picture first, everything else hangs in front of it
		local pa = K.Out(age / 0.4)
		K.Tilt(self, you.x, you.y, you.tilt)
		K.Paper(you.x - you.w / 2, you.y - you.h / 2, you.w, you.h, 222, 217, 205, 255 * pa, 3)
		local inset = U(9)
		surface.SetDrawColor(20, 19, 18, 255 * pa)
		surface.DrawRect(you.x - you.w / 2 + inset, you.y - you.h / 2 + inset, you.w - inset * 2, you.h * 0.76)
		K.TiltEnd()
		K.Person(sx + you.x - you.w / 2 + inset, sy + you.y - you.h / 2 + inset, you.w - inset * 2, you.h * 0.76, { light = pa * 1.1, yaw = 14 + math.sin(now * 0.4) * 5, span = 21, z = 64 })
		K.Tilt(self, you.x, you.y, you.tilt)
		draw.SimpleText(K.Fit(frame.PlayerName, "FracSK_Note", you.w - inset * 2), "FracSK_Note", you.x, you.y + you.h / 2 - U(16), Color(INK.r, INK.g, INK.b, 255 * pa), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		K.TiltEnd()

		-- the thread from row to row runs behind the scraps
		DrawLinks(true, age)

		-- the scraps
		for _, n in ipairs(nodes) do
			local a = K.Out((age - n.idx * 0.018) / 0.3)
			if a > 0 then
				local st = State(ply, n.role, n.key)
				local owned, avail = st == "owned", st == "available"
				local sel = selected.role == n.role and selected.key == n.key
				n.k = K.To(n.k, (hovered == n or sel) and 1 or 0, 12)

				-- just unlocked while the menu is open: it lights up with a bang
				if n.wasOwned == false and owned then
					n.burst = now
					if hg.settingsUI and hg.settingsUI.PlayGlassShot then hg.settingsUI.PlayGlassShot() end
				end
				n.wasOwned = owned
				local hit = n.burst and math.max(0, 1 - (now - n.burst) / 0.7) or 0

				local r, g, b = 38, 36, 35
				if owned then r, g, b = 224, 219, 207
				elseif avail then
					local p = 0.5 + 0.5 * math.sin(now * 3)
					r, g, b = 108 + 26 * p, 105 + 25 * p, 98 + 23 * p
				end
				if n.node.checkpoint then
					if owned then r, g, b = 120, 158, 214 elseif avail then r, g, b = r * 0.55, g * 0.72, b * 1.15 else r, g, b = 30, 38, 54 end
				end
				if sel or owned then K.Glow(n.x, n.y, n.w * 0.95, n.h * 1.05, 255, 246, 226, ((sel and 34 or 0) + 70 * hit) * a) end

				local grow = 1 + 0.05 * n.k + 0.22 * hit ^ 3 + 0.12 * (1 - a)
				K.Tilt(self, n.x, n.y, n.tilt * (1 - 0.7 * n.k), grow)
				local x0, y0 = n.x - n.w / 2, n.y - n.h / 2
				K.Paper(x0, y0, n.w, n.h, r, g, b, 255 * a, n.idx, 1 + n.k)
				local ink = (owned or avail) and INK or Color(120, 116, 110)
				local ic = Color(ink.r, ink.g, ink.b, 255 * a)
				if n.key == "base" then
					draw.SimpleText(O.Info[n.role].name, K.TextW(O.Info[n.role].name, "FracSK_Role") < n.w * 0.92 and "FracSK_Role" or "FracK_Num", n.x, y0 + n.h * 0.78, ic, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				elseif n.node.checkpoint then
					draw.SimpleText("Pass", "FracSK_Role", n.x, n.y, ic, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				else
					draw.SimpleText(n.key:sub(2), "FracSK_Node", n.x, n.y, ic, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				end
				if owned then K.Tick(x0 + n.w - U(26), y0 + (n.key == "base" and U(26) or n.h - U(20)), U(22), 34, 128, 62, 255 * a) end
				K.TiltEnd()

				if n.key == "base" then
					local mdl = K.WeaponModel(PROP[n.role])
					if mdl then
						K.Model(mdl, sx + n.x - n.w * 0.4 * grow, sy + n.y - n.h * 0.42 * grow, n.w * 0.8 * grow, n.h * 0.5 * grow, { light = (owned and 1 or avail and 0.55 or 0.16) * a, yaw = 12 + 10 * n.k, tilt = n.tilt })
					end
				end

				-- what it costs, under the scrap
				if not owned then
					local info = "Level " .. n.node.level .. (n.node.price > 0 and (", " .. Money(n.node.price) .. "$") or ", free")
					local c = avail and PALE or FAINT
					draw.SimpleText(info, "FracK_Note", n.x, n.y + n.h / 2 + U(8), Color(c.r, c.g, c.b, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
				end
			end
		end

		-- the thread over them, and the pins it is tied to
		local x1, y1 = you.x, you.y - you.h / 2 + U(9)
		local bx, by = Pin(cookN)
		Thread(x1, y1, bx, by, K.InOut((age - 0.2) / 0.5), 150, 28, 24, 255, U(2.6))
		DrawLinks(false, age)
		local function Head(px, py, a)
			K.Glow(px + U(1), py + U(4), U(9), U(8), 0, 0, 0, 200 * a)
			K.Disc(px, py, U(5), 176, 34, 28, 255 * a)
			K.Disc(px - U(1.5), py - U(1.5), U(1.8), 240, 150, 140, 200 * a)
		end
		Head(x1, y1, pa)
		for _, n in ipairs(nodes) do
			local px, py = Pin(n)
			Head(px, py, K.Out((age - n.idx * 0.018) / 0.3))
		end
		DisableClipping(old)
	end
end

---------------------------------------------------------------------------
-- right: the picked scrap, written out
---------------------------------------------------------------------------
local HOLD = 0.9
local function BuildDetail(frame, x, y, w, h)
	local ply = LocalPlayer()
	local d = vgui.Create("EditablePanel", frame)
	d:SetPos(x, y)
	d:SetSize(w, h)
	frame.Detail = d
	local pad = U(30)
	local btnH = U(64)

	function d:Restart() self.startT = RealTime() end
	d:Restart()

	d.Paint = function(self, pw, ph)
		local role, node = selected.role, O.NodeOf(selected.role, selected.key)
		if not node then return end
		local t = RealTime() - self.startT
		local old = DisableClipping(true)
		K.Tilt(self, pw / 2, ph / 2, 0.6 * (1 - K.Out(t / 0.25)), 1 + 0.015 * (1 - K.Out(t / 0.25)))
		K.Paper(0, 0, pw, ph, 221, 216, 203, 255, 5, 1.6)

		local st, why = State(ply, role, selected.key)
		local cy = U(30)
		for _, line in ipairs(K.Wrap(NodeTitle(role, node), "FracK_Head", pw - pad * 2)) do
			draw.SimpleText(line, "FracK_Head", pad, cy, INK, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			cy = cy + U(50)
		end
		cy = cy + U(8)

		local limit = ph - btnH - pad - U(176) -- what it needs goes below here
		local n = 0
		local function Para(text, font, col, lineH)
			for _, line in ipairs(K.Wrap(text, font, pw - pad * 2)) do
				if cy + lineH > limit then return end
				n = n + 1
				draw.SimpleText(line, font, pad, cy, Color(col.r, col.g, col.b, 255 * math.Clamp((t - n * 0.025) / 0.2, 0, 1)), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				cy = cy + lineH
			end
		end
		-- what the role is (its own scrap only), then what this one does
		if node.key == "base" and O.Info[role].about then
			Para(O.Info[role].about, "FracSK_NoteItalic", INKSOFT, U(25))
			cy = cy + U(12)
		end
		Para(NodeDesc(role, node), "FracSK_Note", INK, U(25))
		-- tiers stack: what this one brings along
		if node.key:sub(1, 1) == "t" then
			for tier = 1, tonumber(node.key:sub(2)) - 1 do
				if tier == 1 then cy = cy + U(12) end
				Para("Also tier " .. tier .. ": " .. O.Info[role].tiers[tier + 1], "FracK_Small", INKSOFT, U(23))
			end
		end
		-- how it fits together
		local how = (node.key == "base" and O.HowAbilities) or (node.key:sub(1, 1) == "t" and O.HowTree) or nil
		if how then
			cy = cy + U(12)
			Para(how, "FracK_Small", INKSOFT, U(23))
		end

		-- what it needs, ticked off as you get there
		local ry = ph - btnH - pad - U(158)
		draw.SimpleText(st == "owned" and "You have this." or "It takes", "FracSK_NoteItalic", pad, ry, INKSOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		ry = ry + U(32)
		local lv, money = LevelAndMoney(ply)
		local function Need(text, ok, have)
			ok = ok or st == "owned"
			if ok then K.Tick(pad, ry + U(12), U(16), 34, 128, 62, 255) end
			draw.SimpleText(text, "FracK_Text", pad + U(28), ry, ok and INK or Color(150, 30, 26), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			if not ok and have then draw.SimpleText(have, "FracK_Small", pw - pad, ry + U(3), INKSOFT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP) end
			ry = ry + U(31)
		end
		Need("Level " .. node.level, lv >= node.level, "you are " .. lv)
		Need(node.price > 0 and (Money(node.price) .. " fracture$") or "No money", money >= node.price, "you have " .. Money(money))
		local pr, pk = O.PrereqOf(role, selected.key)
		if pr then
			local pn = O.NodeOf(pr, pk)
			Need(NodeTitle(pr, pn) .. " first", O.Owned(ply, pr, pk))
		elseif st == "locked" and why then
			draw.SimpleText(why, "FracK_Small", pad + U(28), ry, INKSOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
		K.TiltEnd()
		DisableClipping(old)
	end

	-- hold it down: red paint runs across, then it is yours
	local btn = vgui.Create("DButton", d)
	btn:SetSize(w - pad * 2 + U(16), btnH)
	btn:SetPos(pad - U(8), h - pad - btnH + U(6))
	btn:SetText("")
	btn.k, btn.hov = 0, 0
	local function Can() return State(ply, selected.role, selected.key) == "available" end
	btn.OnMousePressed = function(self, code)
		if code ~= MOUSE_LEFT then return end
		if not Can() then surface.PlaySound("buttons/button10.wav") return end
		self.holdStart = RealTime()
		self:MouseCapture(true)
		surface.PlaySound("shitty/tap-resonant.wav")
	end
	btn.OnMouseReleased = function(self)
		self.holdStart = nil
		self:MouseCapture(false)
	end
	btn.Think = function(self)
		if self.holdStart then
			local p = (RealTime() - self.holdStart) / HOLD
			self.k = math.Clamp(p, 0, 1)
			local mx, my = self:CursorPos()
			local inside = mx >= 0 and my >= 0 and mx <= self:GetWide() and my <= self:GetTall()
			if not inside or not Can() or not input.IsMouseDown(MOUSE_LEFT) then
				self.holdStart = nil
				self:MouseCapture(false)
			elseif p >= 1 then
				self.holdStart = nil
				self:MouseCapture(false)
				surface.PlaySound("shitty/tap_release.wav")
				Send("hg_occ_unlock", selected.role, selected.key)
			end
		else
			self.k = K.To(self.k, 0, 9)
		end
	end
	btn.Paint = function(self, bw, bh)
		local st = State(ply, selected.role, selected.key)
		local can, owned = st == "available", st == "owned"
		self.hov = K.To(self.hov, (self:IsHovered() and can) and 1 or 0, 12)
		if owned then
			K.Tick(U(10), bh / 2 - U(2), U(26), 34, 128, 62, 255)
			draw.SimpleText("Learned", "FracK_Sub", U(52), bh / 2, Color(34, 108, 56), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			return true
		end
		if not can then
			draw.SimpleText("Not yet", "FracK_Sub", U(8), bh / 2, Color(140, 132, 122), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			return true
		end
		K.Stroke(0, 0, bw, bh, 1, 24, 22, 21, 235 + 20 * self.hov)
		K.Stroke(0, 0, bw, bh, self.k, 172, 28, 24, 255)
		draw.SimpleText("Hold to learn", "FracK_Sub", bw * 0.44, bh / 2, PALE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		return true
	end
end

---------------------------------------------------------------------------
O.RefreshMenu = function() end -- everything draws from live data

function hg.OpenSkillsMenu(opts)
	opts = opts or {}
	if IsValid(skillsFrame) then skillsFrame:Remove() end
	local ply = LocalPlayer()
	if not IsValid(ply) then return end

	-- make sure the tree shows what the server actually has
	net.Start("hg_occ_request")
	net.SendToServer()

	local W, H = ScrW(), ScrH()
	local frame = vgui.Create("EditablePanel")
	skillsFrame = frame
	frame:SetSize(W, H)
	frame:SetPos(0, 0)
	frame:MakePopup() -- fades in by itself (cl_frac_menu_transitions)
	frame:SetKeyboardInputEnabled(true)
	frame.FromPause = opts.fromPause
	local name = ply.GetPlayerName and ply:GetPlayerName()
	frame.PlayerName = (name and name ~= "") and name or ply:Nick()

	local UI = hg.settingsUI
	if UI and UI.Music then UI.Music.Play("skills") end

	frame.Paint = function(self, fw, fh)
		K.Ground(fw, fh, 0.52, 0.3)
		K.Text("Skill tree", "FracK_Title", U(88), U(62), PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 0.6)
		draw.SimpleText("What " .. self.PlayerName .. " did before all this", "FracK_Text", U(90), U(146), SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		local lv, money = LevelAndMoney(ply)
		draw.SimpleText("Level " .. lv, "FracK_Head", fw - U(90), U(72), PALE, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		draw.SimpleText(Money(money) .. " fracture$ to spend", "FracK_Text", fw - U(90), U(128), SOFT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	end

	function frame:Return(skipPause)
		if self.Closing then return end
		self.Closing = true
		K.GoBack(self, self.FromPause and not skipPause)
	end
	frame.OnKeyCodePressed = function(self, key)
		if key == KEY_ESCAPE then CloseSkillsMenu() return true end
	end
	frame.OnRemove = function() if skillsFrame == frame then skillsFrame = nil end end

	-- layout
	local top, bottom = U(214), H - U(124)
	local leftW = U(340)
	local detailW = U(430)
	local detailX = W - U(80) - detailW
	BuildLeft(frame, U(90), top, leftW, bottom - top)
	local treeX = U(90) + leftW + U(46)
	BuildTree(frame, treeX, top, detailX - U(30) - treeX, bottom - top)
	BuildDetail(frame, detailX, top, detailW, bottom - top)

	local back = K.Button(frame, { text = "Return", font = "FracK_Sub", click = function() CloseSkillsMenu() end })
	back:SetPos(U(90) - U(18), H - U(92))
	local stats = K.Button(frame, { text = "Your stats", font = "FracK_Sub", align = 2, click = function()
		if frame.Closing then return end
		K.GoTo(frame, function() RunConsoleCommand("hg_xp") end)
	end })
	stats:SetPos(W - U(80) - stats:GetWide(), H - U(92))
end
-- Esc in game while it's open goes back instead of opening the pause menu
hook.Add("OnShowZCityPause", "FracSkillsMenu", function()
	if IsValid(skillsFrame) then
		CloseSkillsMenu()
		return false
	end
end)

-- Compatibility with older callers.
function hg.DrawOccupationMenu()
	hg.OpenSkillsMenu()
end

---------------------------------------------------------------------------
-- Doctor: pulse counter (T2) and damage detail (T3): cl_occ_pulse.lua

---------------------------------------------------------------------------
-- Huntsman footprints: drawn by ZCity's own footstep tracking
-- (gamemodes/zcity/gamemode/modes/homicide/cl_professions_abilities.lua).
---------------------------------------------------------------------------
