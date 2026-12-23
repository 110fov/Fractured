-- Full-screen skill tree (bystander).
--
--   left   : the board. A row for each trade: switch its ability on, play its
--            tree, and every step as the thing it gives you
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
-- the board: one row for each trade. Its name with the two things you can do
-- with it (switch the ability on, play its tree), then what every step gives
-- you, as the thing itself. Paint runs along the row as far as you have got.
---------------------------------------------------------------------------
local ROWS = { "doctor", "cook", "builder", "huntsman", "engineer" }

-- what stands for each step: a few words and the thing (first model that exists)
local STEP = {
	doctor = {
		base = { "Steady hands", "weapon_medkit_sh" },
		t1 = { "Painkillers", "weapon_painkillers", "models/props_lab/jar01b.mdl" },
		t2 = { "Read a pulse", "weapon_scalpel", "weapon_hg_scalpel" },
		t3 = { "Field kit", "weapon_bigbandage_sh", "weapon_tourniquet", "weapon_bandage_sh" },
	},
	cook = {
		base = { "Smell cyanide", "weapon_pan" },
		t1 = { "Spot poison", "weapon_ducksoup", "models/props_junk/garbage_milkcarton002a.mdl" },
		t2 = { "Kitchen knife", "weapon_kknife", "weapon_kitchenknife", "weapon_pocketknife" },
		t3 = { "Pot helmet", "models/props_interiors/pot02a.mdl" },
	},
	builder = {
		base = { "Nails and tape", "weapon_hammer" },
		t1 = { "Molotovs", "weapon_hg_molotov_tpik", "models/props_junk/garbage_glassbottle003a.mdl" },
		t2 = { "Save nails", "weapon_ducttape", "models/props_junk/cardboard_box004a.mdl" },
		t3 = { "Strong arm", "models/props_junk/cinderblock01a.mdl" },
	},
	huntsman = {
		base = { "See footprints", "models/maxofs2d/lamp_flashlight.mdl" },
		t1 = { "Long legs", "models/props_junk/shoe001a.mdl" },
		t2 = { "Bayonet", "weapon_bayonet", "weapon_hg_bayonet", "weapon_sogknife" },
		t3 = { "Bear trap", "weapon_hg_beartrap", "models/props_junk/sawblade001a.mdl" },
	},
	engineer = {
		base = { "Use scrap", "weapon_hg_wrench" },
		t1 = { "Screwdriver", "models/props_c17/tools_wrench01a.mdl" },
		t2 = { "Pot and luck", "models/props_interiors/pot02a.mdl" },
		t3 = { "Every recipe", "models/props_lab/clipboard.mdl" },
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

	local footH = U(30)
	local rowH = (h - footH) / #ROWS
	local headW, passW, gap = U(330), U(92), U(24)
	local cw = math.floor((w - headW - passW - gap * 3) / 4)
	local ch = math.floor(rowH * 0.76)
	local nodes, rows = {}, {}
	for r, role in ipairs(ROWS) do
		local cy = math.floor(rowH * (r - 1) + ch / 2 + U(4))
		rows[r] = { role = role, y = cy, nodes = {}, k = 0, on = 0, hov = 0 }
		local col = 0
		for _, node in ipairs(O.NodesFor(role)) do
			local n = { role = role, key = node.key, node = node, y = cy, row = rows[r], idx = #nodes + 1, k = 0 }
			if node.checkpoint then
				n.x, n.w, n.h = headW + passW / 2 - U(6), U(76), math.floor(ch * 0.56)
			else
				n.x, n.w, n.h = headW + passW + col * (cw + gap) + cw / 2, cw, ch
				col = col + 1
			end
			-- pinned up by hand: nothing hangs quite straight
			n.tilt = ((n.idx * 37) % 9 - 4) * 0.32
			nodes[#nodes + 1] = n
			rows[r].nodes[#rows[r].nodes + 1] = n
		end
	end

	-- the two switches under a trade's name
	for _, row in ipairs(rows) do
		local role = row.role
		local bx = 0
		local function Switch(width, isOn, words, click)
			local b = vgui.Create("DButton", canvas)
			b:SetPos(bx, row.y + U(8))
			b:SetSize(width, U(38))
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
				local k = K.Out(self.k)
				local text = words(on)
				local tw = K.TextW(text, "FracSK_Switch")
				K.Stroke(0, U(3), tw + U(58), bh - U(6), k, 218, 213, 202, 255)
				local v = Lerp(k, 132 + 90 * self.hov, 18)
				draw.SimpleText(text, "FracSK_Switch", U(16), bh / 2, Color(v, v * 0.985, v * 0.955), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				return true
			end
			b.Think = function(self) self:SetMouseInputEnabled(O.Owned(ply, role, "base")) end
			b.DoClick = function() surface.PlaySound("shitty/tap_release.wav") click() end
			bx = bx + width
		end
		Switch(U(164), function() return O.Toggled(ply, role) end, function(on)
			return on and ("Ability " .. math.Round(O.Power(ply, role) * 100) .. "%") or "Ability off"
		end, function() Send("hg_occ_toggle", role, not O.Toggled(ply, role)) end)
		Switch(U(150), function() return O.SelectedTree(ply) == role end, function(on) return on and "Playing it" or "Play it" end, function()
			-- playing a tree needs its ability on, so switch it on too
			if not O.Toggled(ply, role) then Send("hg_occ_toggle", role, true) end
			Send("hg_occ_tree", role)
		end)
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

	local openT = RealTime() + 0.1
	canvas.Paint = function(self, pw, ph)
		local now = RealTime()
		local age = now - openT
		local old = DisableClipping(true)
		local sx, sy = self:LocalToScreen(0, 0)

		for r, row in ipairs(rows) do
			local a = K.Out((age - r * 0.05) / 0.35)
			if a <= 0 then continue end
			local role = row.role
			local owned = O.Owned(ply, role, "base")
			local playing = O.SelectedTree(ply) == role
			row.on = K.To(row.on, playing and 1 or 0, 6)
			-- the lamp is on the one you play
			if row.on > 0.01 then K.Glow(headW * 0.42, row.y, U(330), rowH * 0.72, 255, 236, 200, 30 * row.on * a) end
			local v = owned and Lerp(row.on, 196, 240) or 92
			K.Text(O.Info[role].name, "FracSK_Trade", U(14), row.y + U(6), Color(v, v * 0.985, v * 0.95, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
			if not owned then
				draw.SimpleText(O.Info[role].desc, "FracK_Note", U(16), row.y + U(14), Color(98, 95, 91, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			end

			-- how far you have come: a dark line all the way, red paint over it
			local list = row.nodes
			local x0 = headW - U(10)
			local x1 = list[#list].x
			K.Line(x0, row.y, x1, row.y, U(2), 70, 66, 62, 200 * a)
			local far
			for _, n in ipairs(list) do if O.Owned(ply, role, n.key) then far = n.x end end
			row.k = K.To(row.k, far and (far - x0) / (x1 - x0) or 0, 5)
			if row.k > 0.01 then
				local full = (x1 - x0) * 1.06
				K.Stroke(x0, row.y - U(15), full, U(30), row.k * K.InOut((age - 0.2 - r * 0.06) / 0.7), 158, 28, 24, 255 * a)
			end
		end

		for _, n in ipairs(nodes) do
			local a = K.Out((age - 0.1 - n.idx * 0.022) / 0.3)
			if a > 0 then
				local st = State(ply, n.role, n.key)
				local owned, avail = st == "owned", st == "available"
				local sel = selected.role == n.role and selected.key == n.key
				n.k = K.To(n.k, hovered == n and 1 or sel and 0.7 or 0, 12)

				-- just unlocked while the menu is open: it lights up with a bang
				if n.wasOwned == false and owned then
					n.burst = now
					if hg.settingsUI and hg.settingsUI.PlayGlassShot then hg.settingsUI.PlayGlassShot() end
				end
				n.wasOwned = owned
				local hit = n.burst and math.max(0, 1 - (now - n.burst) / 0.7) or 0

				local pulse = 0.5 + 0.5 * math.sin(now * 3)
				local cr, cg, cb = 34, 32, 31
				if owned then cr, cg, cb = 224, 218, 204 elseif avail then cr, cg, cb = 104 + 22 * pulse, 98 + 21 * pulse, 88 + 19 * pulse end
				if n.node.checkpoint then
					if owned then cr, cg, cb = 118, 152, 204 elseif avail then cr, cg, cb = 60 + 14 * pulse, 78 + 18 * pulse, 108 + 24 * pulse else cr, cg, cb = 28, 35, 48 end
				end
				if sel or hit > 0 then K.Glow(n.x, n.y, n.w * 0.85, n.h * 1.15, 255, 240, 212, ((sel and 74 or 0) + 90 * hit) * a) end

				local grow = 1 + 0.045 * n.k + 0.2 * hit ^ 3 - 0.1 * (1 - a)
				K.Tilt(self, n.x, n.y, n.tilt * (1 - 0.8 * n.k), grow)
				local px, py = n.x - n.w / 2, n.y - n.h / 2
				K.Paper(px, py, n.w, n.h, cr, cg, cb, 255 * a, n.idx, 1 + n.k)
				local ink = (owned or avail) and INK or Color(128, 122, 114)
				local ic = Color(ink.r, ink.g, ink.b, 255 * a)
				if n.node.checkpoint then
					draw.SimpleText("Pass", "FracSK_Switch", n.x, n.y, ic, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				else
					-- a dark ground for the thing to stand out from
					if owned then K.Glow(n.x, py + n.h * 0.38, n.w * 0.42, n.h * 0.36, 60, 44, 26, 60 * a) end
					draw.SimpleText(K.Fit(StepName(n.role, n.key), "FracSK_Cap", n.w - U(20)), "FracSK_Cap", n.x, py + n.h - U(22), ic, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				end
				K.TiltEnd()

				if not n.node.checkpoint then
					local mdl = StepModel(n.role, n.key)
					if mdl then
						K.Model(mdl, sx + n.x - n.w * 0.4 * grow, sy + n.y - n.h * 0.46 * grow, n.w * 0.8 * grow, n.h * 0.68 * grow,
							{ light = (owned and 1.05 or avail and 0.62 or 0.14) * a, yaw = 14 + (hovered == n and math.sin(now * 1.6) * 24 or 0), tilt = n.tilt })
					end
				end

				-- what it costs, under it
				if not owned then
					local info = n.node.checkpoint and ("Level " .. n.node.level) or ("Level " .. n.node.level .. (n.node.price > 0 and (", " .. Money(n.node.price) .. "$") or ", free"))
					local c = avail and PALE or FAINT
					draw.SimpleText(info, "FracK_Note", n.x, n.y + n.h / 2 + U(5), Color(c.r, c.g, c.b, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
				end
			end
		end

		local n = O.CountToggled(ply)
		local text = (O.IsHero(ply) and "The hero has no occupation this round.")
			or (n == 1 and "One ability on, at full power.")
			or (n > 1 and (n .. " abilities on, sharing the power: " .. math.Round(100 / n) .. "% each.")) or "No abilities on."
		draw.SimpleText(text .. " The tree you play brings its loadout and steps.", "FracK_Small", U(16), ph - U(8), SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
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
	local detailW = U(430)
	local detailX = W - U(80) - detailW
	BuildBoard(frame, U(76), top, detailX - U(40) - U(76), bottom - top)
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
