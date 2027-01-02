-- Full-screen skill tree (bystander).
--
--   left   : the tree. You at the root, a branch for each trade: switch its ability
--            on, play it, and every step as the thing it gives you
--   right  : the picked step written out, what it needs, hold to unlock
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
	mk("FracSK_Trade", 52, 400, K.HEAD)
	mk("FracSK_Switch", 22, 500)
	mk("FracSK_Cap", 23, 400, K.HEAD)
end)

local PALE = Color(232, 229, 221)
local SOFT = Color(170, 166, 158)
local FAINT = Color(98, 95, 91)
local INK = Color(26, 23, 21)
local INKSOFT = Color(92, 84, 76)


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
-- the tree. What stands at each step is the thing it gives you; paint runs along
-- the branches as far as you have got
---------------------------------------------------------------------------

-- what stands for each step: a few words and the thing (first model that exists)
local STEP = {
	doctor = {
		base = { "Triage", "weapon_medkit_sh" },
		t1 = { "House call", "weapon_painkillers", "models/props_lab/jar01b.mdl" },
		t2 = { "Bonesetter", "weapon_scalpel", "weapon_hg_scalpel" },
		t3 = { "Vital signs", "weapon_bigbandage_sh", "weapon_tourniquet", "weapon_bandage_sh" },
	},
	cook = {
		base = { "Bitter almonds", "weapon_pan" },
		t1 = { "Taste tester", "weapon_ducksoup", "models/props_junk/garbage_milkcarton002a.mdl" },
		t2 = { "Kitchen raid", "weapon_kknife", "weapon_kitchenknife", "weapon_pocketknife" },
		t3 = { "Hard boiled", "models/props_interiors/pot02a.mdl" },
	},
	builder = {
		base = { "Handyman", "weapon_hammer" },
		t1 = { "Home brew", "weapon_hg_molotov_tpik", "models/props_junk/garbage_glassbottle003a.mdl" },
		t2 = { "Waste not", "weapon_ducttape", "models/props_junk/cardboard_box004a.mdl" },
		t3 = { "Wrecking crew", "models/props_junk/cinderblock01a.mdl" },
	},
	huntsman = {
		base = { "Tracker", "models/maxofs2d/lamp_flashlight.mdl" },
		t1 = { "Second wind", "models/props_junk/shoe001a.mdl" },
		t2 = { "Cold steel", "weapon_bayonet", "weapon_hg_bayonet", "weapon_sogknife" },
		t3 = { "Big game", "weapon_hg_beartrap", "models/props_junk/sawblade001a.mdl" },
	},
	engineer = {
		base = { "Scavenger", "weapon_hg_wrench" },
		t1 = { "Loose screws", "models/props_c17/tools_wrench01a.mdl" },
		t2 = { "Short fuse", "models/props_interiors/pot02a.mdl" },
		t3 = { "Blueprints", "models/props_lab/clipboard.mdl" },
	},
}
local function StepModel(role, key)
	local s = STEP[role] and STEP[role][key]
	if not s then return end
	if s.mdl ~= nil then return s.mdl or nil end
	s.mdl = false
	for i = 2, #s do
		local m = string.EndsWith(s[i], ".mdl") and s[i] or K.WeaponModel(s[i])
		if m and (util.IsValidModel(m) or file.Exists(m, "GAME")) then s.mdl = m break end
	end
	return s.mdl or nil
end
local function StepName(role, key)
	if key == "gate" then return "Pass" end
	return STEP[role] and STEP[role][key] and STEP[role][key][1] or key
end

local function BuildBoard(frame, x, y, w, h)
	local ply = LocalPlayer()
	local canvas = vgui.Create("EditablePanel", frame)
	canvas:SetPos(x, y)
	canvas:SetSize(w, h)

	-- a tree lying on its side: you at the root, a branch for each trade. The two behind
	-- a checkpoint really grow out of the trade they need
	local footH = U(44)
	local rowH = (h - footH) / #O.TreeOrder
	local R = math.min(U(34), math.floor(rowH * 0.215))
	local rootX, rootR = U(44), U(34)
	local colW = (w - rootX - rootR - R - U(18)) / 6
	local root = { x = rootX, y = 0, r = rootR }
	local nodes, rows, byKey = {}, {}, {}
	for i, role in ipairs(O.TreeOrder) do
		local list = O.NodesFor(role)
		local cy = math.floor(rowH * (i - 1) + U(40) + R)
		local row = { role = role, y = cy, nodes = {}, on = 0 }
		rows[i] = row
		local gated = list[1] and list[1].checkpoint
		for c, node in ipairs(list) do
			local n = { role = role, key = node.key, node = node, row = row, idx = #nodes + 1, k = 0, grow = nil, y = cy }
			n.x = math.floor(rootX + rootR + (c + (gated and 1 or 0) - 0.42) * colW)
			n.r = node.checkpoint and math.floor(R * 0.72) or R
			nodes[#nodes + 1] = n
			row.nodes[c] = n
			byKey[role .. "_" .. node.key] = n
		end
	end
	root.y = byKey.cook_base and byKey.cook_base.y or h / 2

	-- the branch into each step: from the one it needs, or from you. An S when it changes lane
	for _, n in ipairs(nodes) do
		local pr, pk = O.PrereqOf(n.role, n.key)
		n.from = pr and byKey[pr .. "_" .. pk] or root
		local x0, x1 = n.from.x + n.from.r, n.x - n.r
		local pts, steps = {}, n.from.y == n.y and 5 or 16
		for s = 0, steps do
			local t = s / steps
			local e = t * t * (3 - 2 * t)
			pts[s + 1] = { x0 + (x1 - x0) * t, n.from.y + (n.y - n.from.y) * e }
		end
		n.pts = pts
	end
	-- part of a branch, a..b of 0..1
	local function Branch(n, a, b, th, r, g, bl, al, wob)
		local pts = n.pts
		local steps = #pts - 1
		local px, py
		for s = 1, steps do
			local t = s / steps
			local t0 = (s - 1) / steps
			if t > a and t0 < b then
				local p, q = pts[s], pts[s + 1]
				local u0, u1 = math.max((a - t0) * steps, 0), math.min((b - t0) * steps, 1)
				px, py = p[1] + (q[1] - p[1]) * u0, p[2] + (q[2] - p[2]) * u0
				local ex, ey = p[1] + (q[1] - p[1]) * u1, p[2] + (q[2] - p[2]) * u1
				K.Line(px, py, ex, ey, wob and th * (0.82 + 0.36 * K.Hash(n.idx, s)) or th, r, g, bl, al)
				px, py = ex, ey
			end
		end
		return px, py
	end
	local function Round(cx, cy, r, cr, cg, cb, a)
		draw.RoundedBox(r, cx - r, cy - r, r * 2, r * 2, Color(cr, cg, cb, a))
	end

	-- the two switches beside a trade's name
	for _, row in ipairs(rows) do
		local role = row.role
		local bx = row.nodes[1].x - R + K.TextW(O.Info[role].name, "FracSK_Role") + U(14)
		local function Switch(isOn, words, widest, click)
			local b = vgui.Create("DButton", canvas)
			local width = K.TextW(widest, "FracK_Small") + U(38)
			b:SetPos(bx, row.y - R - U(39))
			b:SetSize(width, U(32))
			b:SetText("")
			b.k, b.hov = 0, 0
			b.Paint = function(self, bw, bh)
				if not O.Owned(ply, role, "base") then return true end
				local on = isOn()
				local hot = self:IsHovered()
				if hot and not self.was then surface.PlaySound("ui/buttonrollover.wav") end
				self.was = hot
				self.k = K.To(self.k, on and 1 or 0, 11)
				self.hov = K.To(self.hov, hot and 1 or 0, 14)
				local text = words(on)
				K.Stroke(0, U(2), K.TextW(text, "FracK_Small") * 1.1 + U(38), bh - U(4), K.Out(self.k), 218, 213, 202, 255)
				local v = Lerp(K.Out(self.k), 132 + 90 * self.hov, 18)
				draw.SimpleText(text, "FracK_Small", U(12), bh / 2, Color(v, v * 0.985, v * 0.955), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				return true
			end
			b.Think = function(self) self:SetMouseInputEnabled(O.Owned(ply, role, "base")) end
			b.DoClick = function() surface.PlaySound("shitty/tap_release.wav") click() end
			bx = bx + width
		end
		Switch(function() return O.Toggled(ply, role) end, function(on)
			return on and ("Ability " .. math.Round(O.Power(ply, role) * 100) .. "%") or "Ability off"
		end, "Ability 100%", function() Send("hg_occ_toggle", role, not O.Toggled(ply, role)) end)
		Switch(function() return O.SelectedTree(ply) == role end, function(on) return on and "Playing it" or "Play it" end, "Playing it", function()
			-- playing a tree needs its ability on, so switch it on too
			if not O.Toggled(ply, role) then Send("hg_occ_toggle", role, true) end
			Send("hg_occ_tree", role)
		end)
	end

	local hovered
	canvas.Think = function(self)
		local h2
		if self:IsHovered() then
			local mx, my = self:ScreenToLocal(gui.MousePos())
			for _, n in ipairs(nodes) do
				local dx, dy = mx - n.x, my - n.y
				-- the words under it count too
				if dx * dx + dy * dy <= (n.r + U(8)) ^ 2 or (math.abs(dx) < colW * 0.45 and dy > 0 and dy < n.r + U(52)) then h2 = n break end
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

	local openT = RealTime() + 0.1
	canvas.Paint = function(self, pw, ph)
		local now, dt = RealTime(), math.min(RealFrameTime(), 0.1)
		local age = now - openT
		local old = DisableClipping(true)
		local sx, sy = self:LocalToScreen(0, 0)
		local lv, money = LevelAndMoney(ply)

		-- the branches first, everything else stands on them
		for _, n in ipairs(nodes) do
			local come = K.InOut((age - (n.x / w) * 0.55) / 0.35)
			n.st = O.NodeState(ply, n.role, n.key, lv, money)
			local owned = n.st == "owned"
			-- learned while you watch: paint runs out to it first, then it lights up
			if n.grow == nil then n.grow = owned and 1 or 0 n.quiet = owned end
			n.grow = owned and math.min(1, n.grow + dt / 0.55) or 0
			if owned and n.grow >= 1 and not n.quiet then
				n.quiet = true
				n.burst = now
				if hg.settingsUI and hg.settingsUI.PlayGlassShot then hg.settingsUI.PlayGlassShot() end
			elseif not owned then n.quiet = false end
			if come > 0 then
				Branch(n, 0, come, U(3), 62, 59, 55, 255)
				if n.st == "available" then
					-- dashes walking towards what you can have
					local off = (now * 0.35) % 0.25
					for d = 0, 4 do
						local a, b = math.max(d * 0.25 + off - 0.25, 0), math.min(d * 0.25 + off - 0.13, 1)
						if b > a and b <= come then Branch(n, a, b, U(4), 214, 208, 195, 210) end
					end
				end
				if n.grow > 0 then
					local ex, ey = Branch(n, 0, math.min(come, K.InOut(n.grow)), U(8), 158, 28, 24, 255, true)
					if n.grow < 1 and ex then
						K.Glow(ex, ey, U(46), U(46), 255, 120, 96, 170)
						Round(ex, ey, U(6), 248, 226, 206, 255)
					end
				end
			end
		end

		-- you
		local ra = K.Out(age / 0.3)
		K.Glow(root.x, root.y, rootR * 2.4, rootR * 2.4, 255, 236, 200, 34 * ra)
		Round(root.x, root.y, rootR, 158, 28, 24, 255 * ra)
		draw.SimpleText(lv, "FracSK_Role", root.x, root.y, Color(244, 238, 226, 255 * ra), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("You", "FracSK_Cap", root.x, root.y + rootR + U(6), Color(214, 210, 201, 255 * ra), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)

		-- the trades
		for i, row in ipairs(rows) do
			local a = K.Out((age - 0.15 - i * 0.05) / 0.35)
			local owned = O.Owned(ply, row.role, "base")
			row.on = K.To(row.on, O.SelectedTree(ply) == row.role and 1 or 0, 6)
			-- the lamp is on the one you play
			local first, final = row.nodes[1], row.nodes[#row.nodes]
			if row.on > 0.01 then K.Glow((first.x + final.x) / 2, row.y, (final.x - first.x) * 0.75, rowH * 0.62, 255, 236, 200, 26 * row.on * a) end
			local v = owned and Lerp(row.on, 206, 244) or 118
			K.Text(O.Info[row.role].name, "FracSK_Role", first.x - R, row.y - R - U(22), Color(v, v * 0.985, v * 0.95, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			if not owned then
				draw.SimpleText(K.Fit(O.Info[row.role].desc, "FracK_Small", w - first.x - U(140)), "FracK_Small", first.x - R + K.TextW(O.Info[row.role].name, "FracSK_Role") + U(18), row.y - R - U(20), Color(112, 108, 103, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
		end

		for _, n in ipairs(nodes) do
			local a = K.Out((age - 0.1 - (n.x / w) * 0.55) / 0.3)
			if a > 0 then
				local owned = n.st == "owned" and n.grow >= 1
				local avail = n.st == "available"
				local pr, pk = O.PrereqOf(n.role, n.key)
				local near = n.st == "locked" and (not pr or O.Owned(ply, pr, pk)) -- only level or money missing
				local sel = selected.role == n.role and selected.key == n.key
				n.k = K.To(n.k, hovered == n and 1 or sel and 0.6 or 0, 12)
				local hit = n.burst and math.max(0, 1 - (now - n.burst) / 0.8) or 0
				local r = n.r * (1 + 0.09 * n.k + 0.3 * hit ^ 3 - 0.25 * (1 - a))
				local pulse = 0.5 + 0.5 * math.sin(now * 3)

				if sel then K.Glow(n.x, n.y, n.r * 2.2, n.r * 2.2, 255, 240, 212, 62 * a) end
				if hit > 0 then
					K.Glow(n.x, n.y, n.r * 3.4, n.r * 3.4, 255, 190, 160, 190 * hit)
					K.Glitch(n.x - n.r * 2, n.y - n.r * 1.4, n.r * 4, n.r * 2.8, hit)
				end
				Round(n.x + U(2), n.y + U(4), r + U(2), 0, 0, 0, 120 * a)
				-- the rim says it at a glance: red and lit, pale, or hardly there
				if owned then Round(n.x, n.y, r + U(4), 158, 28, 24, 255 * a)
				elseif avail then local v = 170 + 60 * pulse Round(n.x, n.y, r + U(3), v, v * 0.97, v * 0.9, 255 * a)
				else local v = near and 104 or 56 Round(n.x, n.y, r + U(2), v, v * 0.96, v * 0.92, 255 * a) end
				if owned then Round(n.x, n.y, r, 222, 215, 200, 255 * a)
				elseif avail then Round(n.x, n.y, r, 70, 66, 60, 255 * a)
				else Round(n.x, n.y, r, 24, 23, 22, 255 * a) end

				if n.node.checkpoint then
					-- a padlock, open once it is yours
					local v = owned and 40 or avail and 226 or near and 150 or 92
					local s = n.r * 0.42
					surface.SetDrawColor(v, v * 0.97, v * 0.92, 255 * a)
					surface.DrawRect(n.x - s, n.y - s * 0.1, s * 2, s * 1.3)
					local up = owned and s * 0.35 or 0
					K.Line(n.x - s * 0.6, n.y, n.x - s * 0.6, n.y - s * 0.8 - up, U(3), v, v * 0.97, v * 0.92, 255 * a)
					K.Line(n.x - s * 0.7, n.y - s * 0.85 - up, n.x + s * 0.7, n.y - s * 0.85 - up, U(3), v, v * 0.97, v * 0.92, 255 * a)
					if not owned then K.Line(n.x + s * 0.6, n.y, n.x + s * 0.6, n.y - s * 0.8, U(3), v, v * 0.97, v * 0.92, 255 * a) end
				else
					local mdl = StepModel(n.role, n.key)
					if mdl then
						local b = r * 0.8
						K.Model(mdl, sx + n.x - b, sy + n.y - b, b * 2, b * 2, { light = (owned and 1.05 or avail and 0.95 or near and 0.42 or 0.2) * a, yaw = 14 + (hovered == n and math.sin(now * 1.6) * 24 or 0), tilt = -8 })
					end
				end

				-- what it is, and the one thing you need to know about it
				local room = colW - U(8)
				local ty = n.y + n.r + (n.st == "owned" and U(8) or U(15))
				local v = owned and 226 or avail and 240 or near and 168 or 104
				draw.SimpleText(K.Fit(StepName(n.role, n.key), "FracSK_Cap", room), "FracSK_Cap", n.x, ty, Color(v, v * 0.985, v * 0.95, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
				local text, col = nil, Color(112, 108, 103, 255 * a)
				if n.st == "owned" then text = nil
				elseif lv < n.node.level then
					text = "Level " .. n.node.level
					if near then col = Color(206, 84, 74, 255 * a) end
				else
					text = n.node.price > 0 and Money(n.node.price) .. "$" or "Free"
					if avail then col = Color(222, 217, 206, 255 * a) elseif near then col = Color(206, 84, 74, 255 * a) end
				end
				if text then
					-- a tag over the lower edge, so the rows keep apart
					local tw = K.TextW(text, "FracK_Small") + U(18)
					local th = U(22)
					local tx, tty = math.floor(n.x - tw / 2), math.floor(n.y + n.r - U(8))
					if avail then
						draw.RoundedBox(U(4), tx, tty, tw, th, Color(226, 219, 205, 255 * a))
						col = Color(26, 23, 21, 255 * a)
					else
						draw.RoundedBox(U(4), tx, tty, tw, th, Color(20, 19, 18, 245 * a))
					end
					draw.SimpleText(text, "FracK_Small", n.x, tty + th / 2, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				end
			end
		end

		-- how to read it, and what is switched on
		local ly = ph - U(9)
		local lx = pw
		local function Key(text, r1, g1, b1, r2, g2, b2)
			lx = lx - K.TextW(text, "FracK_Small")
			draw.SimpleText(text, "FracK_Small", lx, ly, SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			lx = lx - U(18)
			Round(lx, ly + U(1), U(9), r1, g1, b1, 255)
			Round(lx, ly + U(1), U(6), r2, g2, b2, 255)
			lx = lx - U(30)
		end
		Key("Not yet", 72, 69, 65, 24, 23, 22)
		Key("Yours to learn", 226, 219, 205, 70, 66, 60)
		Key("Learned", 158, 28, 24, 222, 215, 200)
		local n = O.CountToggled(ply)
		local text = (O.IsHero(ply) and "The hero has no occupation this round.")
			or (n == 1 and "One ability on, at full power.")
			or (n > 1 and (n .. " abilities on, " .. math.Round(100 / n) .. "% each.")) or "No abilities on."
		draw.SimpleText(K.Fit(text .. " The tree you play brings its loadout.", "FracK_Small", lx - U(20)), "FracK_Small", U(10), ly, SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		DisableClipping(old)
	end
	return canvas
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
		for _, line in ipairs(K.Wrap(node.key == "gate" and NodeTitle(role, node) or StepName(role, node.key), "FracK_Head", pw - pad * 2)) do
			draw.SimpleText(line, "FracK_Head", pad, cy, INK, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			cy = cy + U(50)
		end
		if node.key ~= "gate" then
			draw.SimpleText(NodeTitle(role, node), "FracSK_NoteItalic", pad, cy, INKSOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			cy = cy + U(30)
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
-- "What the fuck is this?": the whole thing in plain words
local HELP = {
	{ "The short version", "Everybody here had a job before all this. Learn one and you are better at it in the round: a doctor heals better, a huntsman sees footprints, and so on." },
	{ "Paying for it", "Every box costs Fracture$ and asks for a level. You get both by playing: seeing rounds through, living, winning, and a little for kills and for treating people. Levelling up pays Fracture$ as well." },
	{ "Learning", "Click a box to read what it does, then hold the button on the right until it fills. Go from left to right: the job first, then tier 1, 2 and 3. Tiers add up, you keep the earlier ones." },
	{ "The passes", "Doctor, Cook and Builder are open to anyone. Huntsman needs the Doctor first and Engineer needs the Builder, and both ask for a pass before you can start on them." },
	{ "Ability on or off", "A job only works while its ability is on. You can switch on several, but they share your strength: one gives 100%, two give 50% each, all five only 20% each." },
	{ "Play it", "Pick the one job you really are. Only that one uses its tiers and gives you its starting kit, and the kit is only handed out in homicide rounds. Traitors keep theirs as cover." },
}
local function BuildHelp(frame, x, y, w, h)
	local p = vgui.Create("EditablePanel", frame)
	p:SetPos(x, y)
	p:SetSize(w, h)
	local rowH = h / #HELP
	local left = math.floor(w * 0.27)
	local textW = math.min(w - left, U(1080))
	local lines = {}
	for i, row in ipairs(HELP) do lines[i] = K.Wrap(row[2], "FracK_Text", textW) end
	surface.SetFont("FracK_Text")
	local _, lineH = surface.GetTextSize("Ag")
	lineH = lineH + U(3)
	p.Paint = function()
		for i, row in ipairs(HELP) do
			local ry = math.floor((i - 1) * rowH)
			surface.SetDrawColor(232, 229, 221, 26)
			surface.DrawRect(0, ry, w, 1)
			K.Text(K.Say("skills help " .. i, row[1], 0.05 + i * 0.05), "FracK_Sub", 0, ry + U(20), PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 0.4)
			for n, line in ipairs(lines[i]) do
				draw.SimpleText(line, "FracK_Text", left, ry + U(22) + (n - 1) * lineH, SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			end
		end
	end
	return p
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
	K.CoverWorld(frame)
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
		K.Text(K.Say("skills title", self.Help and "What is this?" or self.XP and "XP by the round" or self.Record and "Your record" or "Skill tree", 0.05), "FracK_Title", U(88), U(62), PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 0.6)
		draw.SimpleText(self.Help and "How the skill tree works" or self.XP and "What every round paid you, and what for" or self.Record and "What " .. self.PlayerName .. " has done so far" or "What " .. self.PlayerName .. " did before all this", "FracK_Text", U(90), U(146), SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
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
		if key == KEY_ESCAPE then
			if self.Help then self:ShowHelp(false) else CloseSkillsMenu() end
			return true
		end
	end
	frame.OnRemove = function() if skillsFrame == frame then skillsFrame = nil end end

	-- layout
	local top, bottom = U(214), H - U(124)
	local detailW = math.min(U(430), math.floor(W * 0.27))
	local detailX = W - U(80) - detailW
	local board = BuildBoard(frame, U(76), top, detailX - U(40) - U(76), bottom - top)
	BuildDetail(frame, detailX, top, detailW, bottom - top)

	-- your record opens in here: same screen, same music
	function frame:ShowRecord(on)
		if self.Closing or on == IsValid(self.Record) then return end
		K.Swap(function()
			if not IsValid(self) then return end
			if IsValid(self.Record) then self.Record:Remove() end
			if IsValid(self.XP) then self.XP:Remove() end
			self.Record, self.XP = nil, nil
			if on and hg.DrawPlayerRecord then
				local card = hg.DrawPlayerRecord(self)
				card:SetPos(U(90), U(206))
				card:SetSize(W - U(180), H - U(206) - U(124))
				self.Record = card
			end
			board:SetVisible(not on)
			self.Detail:SetVisible(not on)
			self.HelpButton:SetVisible(not on)
			self.XPButton:SetVisible(on)
		end, { down = not on })
	end

	-- XP by the round, from the button at the top of the record (xp/cl_xp_rounds.lua)
	function frame:ShowXP(on)
		if self.Closing or on == IsValid(self.XP) or not IsValid(self.Record) or not hg.DrawXPRounds then return end
		K.Swap(function()
			if not IsValid(self) or not IsValid(self.Record) then return end
			if IsValid(self.XP) then self.XP:Remove() end
			self.XP = nil
			if on then
				local page = hg.DrawXPRounds(self)
				page:SetPos(U(90), U(214))
				page:SetSize(W - U(180), H - U(214) - U(124))
				self.XP = page
			end
			self.Record:SetVisible(not on)
		end, { down = not on })
	end

	-- the explanation, over the same ground
	local help
	function frame:ShowHelp(on)
		if self.Closing or on == IsValid(self.Help) then return end
		K.Swap(function()
			if not IsValid(self) then return end
			if IsValid(self.Help) then self.Help:Remove() end
			self.Help = nil
			if on then
				if IsValid(self.Record) then self.Record:Remove() end
				self.Record = nil
				self.Help = BuildHelp(self, U(90), U(214), W - U(180), H - U(214) - U(124))
			end
			board:SetVisible(not on)
			self.Detail:SetVisible(not on)
			help:SetVisible(not on)
			self.StatsButton:SetVisible(not on)
		end, { down = not on })
	end

	local back = K.Button(frame, { text = "Return", font = "FracK_Sub", click = function()
		if frame.Help then frame:ShowHelp(false) elseif frame.XP then frame:ShowXP(false) elseif frame.Record then frame:ShowRecord(false) else CloseSkillsMenu() end
	end })
	back:SetPos(U(90) - U(18), H - U(92))
	help = K.Button(frame, { text = "What the fuck is this?", font = "FracK_Sub", align = 1, click = function() frame:ShowHelp(true) end })
	help:SetPos((W - help:GetWide()) / 2, U(78)) -- at the top, between the title and the money
	frame.HelpButton = help
	local xpb = K.Button(frame, { text = function() return frame.XP and "Record" or "XP" end, font = "FracK_Sub", align = 1, wide = U(220), click = function() frame:ShowXP(not frame.XP) end })
	xpb:SetPos((W - xpb:GetWide()) / 2, U(78))
	xpb:SetVisible(false)
	frame.XPButton = xpb
	local stats = K.Button(frame, { text = function() return frame.Record and "Skill tree" or "Your stats" end, font = "FracK_Sub", align = 2, click = function()
		frame:ShowRecord(not frame.Record)
	end })
	stats:SetPos(W - U(80) - stats:GetWide(), H - U(92))
	frame.StatsButton = stats
end
-- Esc in game while it's open goes back instead of opening the pause menu
hook.Add("OnShowZCityPause", "FracSkillsMenu", function()
	if IsValid(skillsFrame) then
		if skillsFrame.Help then skillsFrame:ShowHelp(false) elseif skillsFrame.XP then skillsFrame:ShowXP(false) elseif skillsFrame.Record then skillsFrame:ShowRecord(false) else CloseSkillsMenu() end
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
