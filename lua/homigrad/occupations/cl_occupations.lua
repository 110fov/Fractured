-- Full-screen skill tree (bystander). Black and white, blue checkpoints only.
--
--   left   : ability toggles (any you own, power split between them) and the
--            single tree you play (its loadout and tier bonuses)
--   middle : the tree. Doctor / Cook / Builder hang off your character;
--            Huntsman and Engineer sit behind checkpoints above and below
--   right  : the picked box, its requirements and a hold-to-unlock button;
--            the arrow on the far right goes to your player stats
hg.occs = hg.occs or {}
local O = hg.occs

local C = {
	white = Color(245, 245, 245),
	grey = Color(155, 155, 155),
	dim = Color(60, 60, 60),
	dark = Color(22, 22, 22),
	blue = Color(40, 110, 255),
	blueDim = Color(30, 62, 140),
	green = Color(70, 200, 110),
	greenDark = Color(14, 46, 26),
}

-- small hand-drawn tick, cx/cy = left point, s = size
local function Tick(cx, cy, s, col)
	surface.SetDrawColor(col)
	for k = 0, 1 do
		surface.DrawLine(cx, cy + k, cx + s * 0.38, cy + s * 0.4 + k)
		surface.DrawLine(cx + s * 0.38, cy + s * 0.4 + k, cx + s, cy - s * 0.45 + k)
	end
end

local function U(n) return math.floor(n * ScrH() / 1080) end

local function SKFonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight, italic)
		surface.CreateFont(name, { font = face, size = math.max(12, math.floor(size * ScrH() / 1080)), weight = weight or 400, italic = italic, antialias = true, extended = true })
	end
	mk("FracSK_Title", 64, 500)
	mk("FracSK_Medium", 34, 500)
	mk("FracSK_Small", 24, 400)
	mk("FracSK_Tiny", 18, 400)
	mk("FracSK_TinyItalic", 18, 400, true)
	mk("FracSK_Label", 15, 400)
	mk("FracSK_LabelBold", 15, 800)
	mk("FracSK_Node", 30, 700)
	mk("FracSK_Role", 22, 600)
end
SKFonts()
hook.Add("OnScreenSizeChanged", "FracSkills_Fonts", SKFonts)

local function Ease(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end

local function Diamond(x, y, r, col, outline, thick)
	if col then
		surface.SetDrawColor(col)
		draw.NoTexture()
		surface.DrawPoly({ { x = x, y = y - r }, { x = x + r, y = y }, { x = x, y = y + r }, { x = x - r, y = y } })
	end
	if outline then
		surface.SetDrawColor(outline)
		for k = 0, (thick or 1) - 1 do
			local rr = r - k
			surface.DrawLine(x, y - rr, x + rr, y)
			surface.DrawLine(x + rr, y, x, y + rr)
			surface.DrawLine(x, y + rr, x - rr, y)
			surface.DrawLine(x - rr, y, x, y - rr)
		end
	end
end

local function Money(n)
	if string.Comma then return string.Comma(math.floor(n or 0)) end
	return tostring(math.floor(n or 0))
end

local function LevelAndMoney(ply)
	return ply:GetNWInt("hg_xp_level", 1), ply:GetNWInt("hg_xp_fracture", 0)
end

local function Wrap(text, font, maxW)
	surface.SetFont(font)
	local lines, line = {}, ""
	for _, word in ipairs(string.Explode(" ", text or "")) do
		local test = line == "" and word or (line .. " " .. word)
		if surface.GetTextSize(test) > maxW and line ~= "" then
			lines[#lines + 1] = line
			line = word
		else
			line = test
		end
	end
	if line ~= "" then lines[#lines + 1] = line end
	return lines
end

local function State(ply, role, key)
	local lv, money = LevelAndMoney(ply)
	return O.NodeState(ply, role, key, lv, money)
end

local function NodeTitle(role, node)
	local name = O.Info[role].name
	if node.key == "gate" then return name .. " Checkpoint" end
	if node.key == "base" then return name end
	return name .. " Tier " .. node.key:sub(2)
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

-- small header used by the left column
local function Header(parent, text, sub, y, w)
	local sc = hg.FracScramble and hg.FracScramble(text) or { text = text }
	if hg.FracScrambleStart then hg.FracScrambleStart(sc, 0.3, 0.5) end
	local p = vgui.Create("Panel", parent)
	p:SetPos(0, y)
	p:SetSize(w, U(58))
	p:SetMouseInputEnabled(false)
	p.Paint = function(self, pw, ph)
		draw.SimpleText(hg.FracScrambleText and hg.FracScrambleText(sc) or text, "FracSK_Medium", 0, 0, C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(sub, "FracSK_Label", 1, U(38), C.grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
	return y + U(64)
end

local function BuildLeft(frame, x, y, w, h)
	local ply = LocalPlayer()
	local left = vgui.Create("Panel", frame)
	left:SetPos(x, y)
	left:SetSize(w, h)
	local rowH = U(42)

	local cy = Header(left, "ABILITIES", "Turn on any you own. Their power is shared.", 0, w)
	for _, role in ipairs(O.TreeOrder) do
		local r = role
		local b = vgui.Create("DButton", left)
		b:SetPos(0, cy)
		b:SetSize(w, rowH)
		b:SetText("")
		b.hov, b.on = 0, 0
		b.Paint = function(self, bw, bh)
			local owned = O.Owned(ply, r, "base")
			local on = O.Toggled(ply, r)
			self.hov = LerpFT(0.2, self.hov, (self:IsHovered() and owned) and 1 or 0)
			self.on = LerpFT(0.25, self.on, on and 1 or 0)
			surface.SetDrawColor(255, 255, 255, 8 + 14 * self.hov)
			surface.DrawRect(0, 0, bw, bh - 2)
			local v = owned and Lerp(self.on, 170, 245) or 80
			draw.SimpleText(O.Info[r].name, "FracSK_Small", U(12), bh / 2 - 1, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			-- switch
			local sw, sh = U(46), U(20)
			local sx, sy = bw - U(12) - sw, bh / 2 - sh / 2
			if owned then
				surface.SetDrawColor(255, 255, 255, 40 + 180 * self.on)
				surface.DrawOutlinedRect(sx, sy, sw, sh, 1)
				surface.SetDrawColor(236, 236, 236, 230 * self.on)
				surface.DrawRect(sx + 2, sy + 2, (sw - 4) * self.on, sh - 4)
				local kx = Lerp(self.on, sx + 3, sx + sw - 3 - (sh - 6))
				surface.SetDrawColor(on and 15 or 200, on and 15 or 200, on and 15 or 200, 255)
				surface.DrawRect(kx, sy + 3, sh - 6, sh - 6)
				if on then
					draw.SimpleText(math.Round(O.Power(ply, r) * 100) .. "%", "FracSK_Label", sx - U(10), bh / 2, C.grey, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
				end
			else
				draw.SimpleText("LOCKED", "FracSK_Label", bw - U(12), bh / 2, Color(90, 90, 90), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			end
			return true
		end
		b.DoClick = function()
			if not O.Owned(ply, r, "base") then surface.PlaySound("buttons/button10.wav") return end
			surface.PlaySound("shitty/tap_release.wav")
			Send("hg_occ_toggle", r, not O.Toggled(ply, r))
		end
		cy = cy + rowH + 2
	end

	cy = cy + U(26)
	cy = Header(left, "TREE", "Play one. You get its loadout and tier bonuses.", cy, w)
	for _, role in ipairs(O.TreeOrder) do
		local r = role
		local b = vgui.Create("DButton", left)
		b:SetPos(0, cy)
		b:SetSize(w, rowH)
		b:SetText("")
		b.hov, b.sel = 0, 0
		b.Paint = function(self, bw, bh)
			local owned = O.Owned(ply, r, "base")
			local isTree = O.SelectedTree(ply) == r
			self.hov = LerpFT(0.2, self.hov, (self:IsHovered() and owned) and 1 or 0)
			self.sel = LerpFT(0.25, self.sel, isTree and 1 or 0)
			surface.SetDrawColor(255, 255, 255, 8 + 14 * self.hov)
			surface.DrawRect(0, 0, bw, bh - 2)
			if self.sel > 0.01 then
				surface.SetDrawColor(236, 236, 236, 235 * self.sel)
				surface.DrawRect(0, 0, bw * self.sel, bh - 2)
			end
			local v = owned and Lerp(self.sel, Lerp(self.hov, 170, 235), 15) or 80
			local cx = U(22)
			Diamond(cx, bh / 2, U(7), isTree and Color(15, 15, 15) or nil, Color(v, v, v, 200), 1)
			draw.SimpleText(O.Info[r].name, "FracSK_Small", U(40), bh / 2 - 1, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			local tier = 0
			for t = 3, 1, -1 do if O.Owned(ply, r, "t" .. t) then tier = t break end end
			if owned then
				draw.SimpleText(tier > 0 and ("T" .. tier) or "BASE", "FracSK_Label", bw - U(12), bh / 2, Color(v, v, v, 170), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			else
				draw.SimpleText("LOCKED", "FracSK_Label", bw - U(12), bh / 2, Color(90, 90, 90), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			end
			return true
		end
		b.DoClick = function()
			if not O.Owned(ply, r, "base") then surface.PlaySound("buttons/button10.wav") return end
			surface.PlaySound("shitty/tap_release.wav")
			-- playing a tree needs its ability on, so switch it on too
			if not O.Toggled(ply, r) then Send("hg_occ_toggle", r, true) end
			Send("hg_occ_tree", r)
		end
		cy = cy + rowH + 2
	end

	local foot = vgui.Create("Panel", left)
	foot:SetPos(0, cy + U(16))
	foot:SetSize(w, U(40))
	foot:SetMouseInputEnabled(false)
	foot.Paint = function(self, fw, fh)
		local n = O.CountToggled(ply)
		local text = O.IsTraitor(ply) and "TRAITORS HAVE NO OCCUPATION"
			or (O.IsHero(ply) and "THE HERO HAS NO OCCUPATION THIS ROUND")
			or (n > 0 and (n .. " ACTIVE   /   " .. math.Round(100 / n) .. "% POWER EACH") or "NO ABILITIES ON")
		draw.SimpleText(text, "FracSK_Label", 0, 0, C.grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
end

---------------------------------------------------------------------------
-- the tree canvas
---------------------------------------------------------------------------
local function BuildTree(frame, x, y, w, h)
	local ply = LocalPlayer()
	local canvas = vgui.Create("Panel", frame)
	canvas:SetPos(x, y)
	canvas:SetSize(w, h)

	local cols = 6 -- portrait + 5
	local colW = w / cols
	local rowH = h / #O.TreeOrder
	local tierS = math.floor(math.min(colW, rowH) * 0.5)
	local baseW, baseH = math.floor(colW * 0.82), tierS
	local gateR = math.floor(tierS * 0.42)

	local function ColX(c) return colW * (c + 1) + colW / 2 end -- c = -1 is the portrait
	local nodes, links = {}, {}
	local rowOf = {}
	for r, role in ipairs(O.TreeOrder) do
		rowOf[role] = r
		local cy = rowH * (r - 1) + rowH / 2
		local list = O.NodesFor(role)
		-- open roles start in column 0; gated roles put their checkpoint there
		-- (under/over Doctor and Builder) so their base lands in column 1
		for i, node in ipairs(list) do
			local c = i - 1
			local nw, nh
			if node.checkpoint then nw, nh = gateR * 2, gateR * 2
			elseif node.key == "base" then nw, nh = baseW, baseH
			else nw, nh = tierS, tierS end
			local n = { role = role, key = node.key, node = node, x = ColX(c), y = cy, w = nw, h = nh, idx = #nodes + 1 }
			nodes[#nodes + 1] = n
			if i > 1 then links[#links + 1] = { nodes[#nodes - 1], n } end
		end
	end
	local function Find(role, key)
		for _, n in ipairs(nodes) do if n.role == role and n.key == key then return n end end
	end
	-- the spine: checkpoints hang off Doctor / Builder; the open roles chain together
	links[#links + 1] = { Find("doctor", "base"), Find("huntsman", "gate"), spine = true }
	links[#links + 1] = { Find("doctor", "base"), Find("cook", "base"), spine = true }
	links[#links + 1] = { Find("cook", "base"), Find("builder", "base"), spine = true }
	links[#links + 1] = { Find("builder", "base"), Find("engineer", "gate"), spine = true }

	-- portrait of your character's face next to Cook (the middle of the tree)
	local cookN = Find("cook", "base")
	local ps = math.floor(math.min(colW, rowH) * 0.78)
	local portrait = vgui.Create("DModelPanel", canvas)
	portrait:SetSize(ps, ps)
	portrait:SetPos(ColX(-1) - ps / 2, cookN.y - ps / 2)
	portrait:SetFOV(26)
	portrait:SetMouseInputEnabled(false)
	portrait:SetAmbientLight(Color(50, 50, 50))
	portrait:SetDirectionalLight(BOX_FRONT, Color(200, 200, 200))
	portrait:SetDirectionalLight(BOX_TOP, Color(255, 255, 255))
	local mdl = IsValid(ply) and ply:GetModel() or "models/player/group01/male_01.mdl"
	portrait:SetModel(util.IsValidModel(mdl) and mdl or "models/player/group01/male_01.mdl")
	if IsValid(portrait.Entity) then
		local ent = portrait.Entity
		for i = 0, ply:GetNumBodyGroups() - 1 do ent:SetBodygroup(i, ply:GetBodygroup(i)) end
		for i = 0, 31 do local m = ply:GetSubMaterial(i) if m and m ~= "" then ent:SetSubMaterial(i, m) end end
		ent:SetSkin(ply:GetSkin())
		local col = ply:GetPlayerColor()
		ent.GetPlayerColor = function() return col end
	end
	function portrait:LayoutEntity(ent)
		ent:SetSequence(ent:LookupSequence("idle_all_01"))
		ent:SetAngles(Angle(0, math.sin(RealTime() * 0.4) * 8, 0))
		local b = ent:LookupBone("ValveBiped.Bip01_Head1")
		local pos = b and ent:GetBonePosition(b) or Vector(0, 0, 64)
		if pos == ent:GetPos() then pos = Vector(0, 0, 64) end
		self:SetLookAt(pos + Vector(0, 0, 1))
		self:SetCamPos(pos + Vector(28, 0, 2))
	end
	-- hats, glasses, masks etc. from the player's appearance
	function portrait:PostDrawModel(ent)
		local acc = IsValid(ply) and ply.GetNetVar and ply:GetNetVar("Accessories")
		if not acc or not hg.Accessories or not DrawAccesories then return end
		if not istable(acc) then acc = { acc } end
		ent.PredictedAccessories = acc
		for _, key in ipairs(acc) do
			local data = hg.Accessories[key]
			if data then DrawAccesories(ent, ent, key, data, false, true) end
		end
	end
	local basePaint = portrait.Paint
	function portrait:Paint(pw, ph)
		surface.SetDrawColor(0, 0, 0, 170)
		surface.DrawRect(0, 0, pw, ph)
		basePaint(self, pw, ph)
		surface.SetDrawColor(255, 255, 255, 60)
		surface.DrawOutlinedRect(0, 0, pw, ph, 1)
		local tk = U(10)
		surface.SetDrawColor(235, 235, 235, 220)
		surface.DrawRect(0, 0, tk, 2) surface.DrawRect(0, 0, 2, tk)
		surface.DrawRect(pw - tk, ph - 2, tk, 2) surface.DrawRect(pw - 2, ph - tk, 2, tk)
	end

	local function Edge(a, b)
		-- point on a's border facing b (boxes and diamonds)
		local dx, dy = b.x - a.x, b.y - a.y
		if math.abs(dx) > math.abs(dy) then
			return a.x + (dx > 0 and a.w / 2 or -a.w / 2), a.y
		end
		return a.x, a.y + (dy > 0 and a.h / 2 or -a.h / 2)
	end

	local hovered
	canvas.Think = function(self)
		local mx, my = self:ScreenToLocal(gui.MousePos())
		local h2
		for _, n in ipairs(nodes) do
			if math.abs(mx - n.x) <= n.w / 2 + 4 and math.abs(my - n.y) <= n.h / 2 + 4 then h2 = n break end
		end
		if h2 ~= hovered and h2 then surface.PlaySound("shitty/tap-resonant.wav") end
		hovered = h2
		self:SetCursor(hovered and "hand" or "arrow")
	end
	canvas.OnMousePressed = function(self, code)
		if code ~= MOUSE_LEFT or not hovered then return end
		selected.role, selected.key = hovered.role, hovered.key
		surface.PlaySound("shitty/tap_release.wav")
		if IsValid(frame.Detail) then frame.Detail:Restart() end
	end

	local openT = RealTime()
	canvas.Paint = function(self, cw, ch)
		local now = RealTime()
		-- portrait to Cook
		local px = ColX(-1) + ps / 2
		local ex = cookN.x - cookN.w / 2
		surface.SetDrawColor(255, 255, 255, 120)
		surface.DrawRect(px, cookN.y, (ex - px) * Ease((now - openT - 0.1) / 0.4), 1)

		for li, l in ipairs(links) do
			local a, b = l[1], l[2]
			if not a or not b then continue end
			local x1, y1 = Edge(a, b)
			local x2, y2 = Edge(b, a)
			local k = Ease((now - openT - 0.15 - li * 0.02) / 0.4)
			x2, y2 = Lerp(k, x1, x2), Lerp(k, y1, y2)
			local lit = O.Owned(ply, a.role, a.key) and O.Owned(ply, b.role, b.key)
			local half = O.Owned(ply, a.role, a.key) or O.Owned(ply, b.role, b.key)
			surface.SetDrawColor(255, 255, 255, lit and 210 or (half and 90 or 35))
			surface.DrawLine(x1, y1, x2, y2)
			if lit then
				-- a small light running along owned links
				local p = (now * 0.5 + li * 0.17) % 1
				local lx, ly = Lerp(p, x1, x2), Lerp(p, y1, y2)
				surface.SetDrawColor(255, 255, 255, 200)
				surface.DrawRect(lx - 2, ly - 2, 4, 4)
			end
		end

		for _, n in ipairs(nodes) do
			local a = Ease((now - openT - 0.2 - n.idx * 0.02) / 0.35)
			if a <= 0 then continue end
			local st = State(ply, n.role, n.key)
			local owned, avail = st == "owned", st == "available"
			local hot = hovered == n
			local sel = selected.role == n.role and selected.key == n.key

			-- just unlocked while the menu is open: flash, ring and a crack sound
			if n.wasOwned == false and owned then
				n.burst = now
				if hg.settingsUI and hg.settingsUI.PlayGlassShot then hg.settingsUI.PlayGlassShot() end
			end
			n.wasOwned = owned
			local burst = n.burst and (now - n.burst) or 99

			local pulse = avail and (0.55 + 0.45 * math.sin(now * 4)) or 1
			-- owned boxes glow softly so they read as "yours" at a glance
			if owned then
				local gr = U(10)
				for i = gr, 1, -1 do
					local ga = 14 * (1 - i / gr) ^ 1.5
					if n.node.checkpoint then
						Diamond(n.x, n.y, n.w / 2 + i, Color(80, 140, 255, ga))
					else
						surface.SetDrawColor(C.green.r, C.green.g, C.green.b, ga)
						surface.DrawRect(n.x - n.w / 2 - i, n.y - n.h / 2 - i, n.w + i * 2, n.h + i * 2)
					end
				end
			end
			if n.node.checkpoint then
				local fill = owned and C.blue or Color(4, 4, 4, 240)
				local line = owned and Color(235, 240, 255) or ((avail or hot) and Color(255, 255, 255, 255 * pulse) or C.blueDim)
				Diamond(n.x, n.y, n.w / 2 * (0.9 + 0.1 * a), fill, line, (owned or avail or hot or sel) and 2 or 1)
			else
				local x0, y0 = n.x - n.w / 2, n.y - n.h / 2
				if owned then
					surface.SetDrawColor(C.greenDark.r, C.greenDark.g, C.greenDark.b, 245)
				else
					surface.SetDrawColor(4, 4, 4, 220)
				end
				surface.DrawRect(x0, y0, n.w, n.h)
				if owned then
					surface.SetDrawColor(C.green.r, C.green.g, C.green.b, hot and 255 or 210)
				else
					local ov = (avail or hot) and 255 or 70
					surface.SetDrawColor(ov, ov, ov, (avail and 255 * pulse) or 255)
				end
				surface.DrawOutlinedRect(x0, y0, n.w, n.h, (owned or avail or hot) and 2 or 1)
				local tv = owned and 240 or (avail and 245 or 110)
				if n.key == "base" then
					draw.SimpleText(string.upper(O.Info[n.role].name), "FracSK_Role", n.x, n.y, Color(tv, tv, tv, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				else
					draw.SimpleText(n.node.label, "FracSK_Node", n.x, n.y, Color(tv, tv, tv, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				end
				-- tick in the corner of owned boxes
				if owned then
					local cs = U(9)
					local cx, cy = x0 + n.w - cs - U(5), y0 + U(5) + cs * 0.4
					Tick(cx, cy, cs, C.green)
				end
			end

			-- unlock burst
			if burst < 0.8 then
				local k = burst / 0.8
				local grow = Ease(k) * U(40)
				local al = 255 * (1 - k)
				if n.node.checkpoint then
					Diamond(n.x, n.y, n.w / 2 + grow, nil, Color(255, 255, 255, al), 2)
				else
					surface.SetDrawColor(255, 255, 255, al)
					surface.DrawOutlinedRect(n.x - n.w / 2 - grow, n.y - n.h / 2 - grow, n.w + grow * 2, n.h + grow * 2, 2)
				end
				if burst < 0.15 then
					surface.SetDrawColor(255, 255, 255, 200 * (1 - burst / 0.15))
					surface.DrawRect(n.x - n.w / 2, n.y - n.h / 2, n.w, n.h)
				end
			end

			-- price / level under the box
			local info = owned and "UNLOCKED" or ("LV " .. n.node.level .. "  " .. (n.node.price > 0 and (Money(n.node.price) .. " F$") or "FREE"))
			local infoCol = owned and C.green or (avail and C.white or Color(90, 90, 90))
			draw.SimpleText(info, owned and "FracSK_LabelBold" or "FracSK_Label", n.x, n.y + n.h / 2 + U(6), infoCol, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
			if sel then
				local pad, tk = U(8), U(10)
				local x0, y0, x1, y1 = n.x - n.w / 2 - pad, n.y - n.h / 2 - pad, n.x + n.w / 2 + pad, n.y + n.h / 2 + pad
				surface.SetDrawColor(255, 255, 255, 230)
				surface.DrawRect(x0, y0, tk, 2) surface.DrawRect(x0, y0, 2, tk)
				surface.DrawRect(x1 - tk, y0, tk, 2) surface.DrawRect(x1 - 2, y0, 2, tk)
				surface.DrawRect(x0, y1 - 2, tk, 2) surface.DrawRect(x0, y1 - tk, 2, tk)
				surface.DrawRect(x1 - tk, y1 - 2, tk, 2) surface.DrawRect(x1 - 2, y1 - tk, 2, tk)
			end
		end
	end
end
---------------------------------------------------------------------------
-- the picked box
---------------------------------------------------------------------------
local HOLD = 0.9
local function BuildDetail(frame, x, y, w, h)
	local ply = LocalPlayer()
	local d = vgui.Create("Panel", frame)
	d:SetPos(x, y)
	d:SetSize(w, h)
	frame.Detail = d
	local pad = U(22)
	local titleSc = { text = "" }

	function d:Restart()
		local node = O.NodeOf(selected.role, selected.key)
		if not node then return end
		titleSc = hg.FracScramble and hg.FracScramble(string.upper(NodeTitle(selected.role, node))) or { text = NodeTitle(selected.role, node) }
		if hg.FracScrambleStart then hg.FracScrambleStart(titleSc, 0, 0.4) end
		self.startT = RealTime()
	end
	d:Restart()

	d.Paint = function(self, pw, ph)
		local role, node = selected.role, O.NodeOf(selected.role, selected.key)
		if not node then return end
		surface.SetDrawColor(0, 0, 0, 170)
		surface.DrawRect(0, 0, pw, ph)
		surface.SetDrawColor(255, 255, 255, 30)
		surface.DrawOutlinedRect(0, 0, pw, ph, 1)
		local tk = U(16)
		surface.SetDrawColor(235, 235, 235, 200)
		surface.DrawRect(0, 0, tk, 2) surface.DrawRect(0, 0, 2, tk)
		surface.DrawRect(pw - tk, ph - 2, tk, 2) surface.DrawRect(pw - 2, ph - tk, 2, tk)

		local st, why = State(ply, role, selected.key)
		local cy = pad
		draw.SimpleText(string.upper(O.Info[role].name) .. (node.checkpoint and "  /  CHECKPOINT" or ""), "FracSK_Label", pad, cy, C.grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		cy = cy + U(22)
		local title = hg.FracScrambleText and hg.FracScrambleText(titleSc) or titleSc.text
		for _, line in ipairs(Wrap(title, "FracSK_Medium", pw - pad * 2)) do
			draw.SimpleText(line, "FracSK_Medium", pad, cy, C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			cy = cy + U(38)
		end
		cy = cy + U(6)
		surface.SetDrawColor(255, 255, 255, 40)
		surface.DrawRect(pad, cy, pw - pad * 2, 1)
		cy = cy + U(16)

		local t = RealTime() - (self.startT or 0)
		local limit = ph - U(236) -- keep clear of the requirements
		local n = 0
		local function Para(text, font, col, lineH)
			for _, line in ipairs(Wrap(text, font, pw - pad * 2)) do
				if cy + lineH > limit then return end
				n = n + 1
				local a = math.Clamp((t - n * 0.04) / 0.3, 0, 1)
				draw.SimpleText(line, font, pad, cy + (1 - a) * U(5), Color(col.r, col.g, col.b, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				cy = cy + lineH
			end
		end
		-- what the role is (base box only), then what this box does
		if node.key == "base" and O.Info[role].about then
			Para(O.Info[role].about, "FracSK_TinyItalic", Color(150, 150, 150), U(23))
			cy = cy + U(12)
		end
		Para(NodeDesc(role, node), "FracSK_Tiny", Color(215, 215, 215), U(24))
		-- how it fits together
		local how = (node.key == "base" and O.HowAbilities) or (node.key:sub(1, 1) == "t" and O.HowTree) or nil
		if how then
			cy = cy + U(12)
			Para(how, "FracSK_Label", Color(120, 120, 120), U(19))
		end

		-- tier bonuses stack: show what this box includes
		if node.key:sub(1, 1) == "t" and tonumber(node.key:sub(2)) > 1 and cy + U(50) < limit then
			cy = cy + U(10)
			draw.SimpleText("INCLUDES", "FracSK_Label", pad, cy, C.grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			cy = cy + U(20)
			local upto = tonumber(node.key:sub(2))
			for tier = 1, upto - 1 do
				for _, line in ipairs(Wrap("T" .. tier .. "  " .. O.Info[role].tiers[tier + 1], "FracSK_Label", pw - pad * 2)) do
					if cy + U(19) > limit then break end
					draw.SimpleText(line, "FracSK_Label", pad, cy, Color(150, 150, 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
					cy = cy + U(19)
				end
			end
		end

		-- requirements
		local ry = ph - U(220)
		draw.SimpleText("REQUIREMENTS", "FracSK_Label", pad, ry, C.grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		local lv, money = LevelAndMoney(ply)
		local okLv, okMoney = lv >= node.level, money >= node.price
		draw.SimpleText("LEVEL " .. node.level, "FracSK_Small", pad, ry + U(22), (okLv or st == "owned") and C.white or Color(110, 110, 110), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(node.price > 0 and (Money(node.price) .. " FRACTURE$") or "FREE", "FracSK_Small", pad, ry + U(50), (okMoney or st == "owned") and C.white or Color(110, 110, 110), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		local pr, pk = O.PrereqOf(role, selected.key)
		if pr then
			local pn = O.NodeOf(pr, pk)
			local needText = pr == role and ("AFTER " .. pn.label) or ("AFTER " .. string.upper(O.Info[pr].name) .. " BASE")
			draw.SimpleText(needText, "FracSK_Small", pad, ry + U(78), O.Owned(ply, pr, pk) and C.white or Color(110, 110, 110), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
		if st == "locked" and why then
			draw.SimpleText(why, "FracSK_Label", pw - pad, ry, Color(130, 130, 130), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		end
	end

	-- hold-to-unlock
	local btn = vgui.Create("DButton", d)
	btn:SetSize(w - pad * 2, U(56))
	btn:SetPos(pad, h - pad - U(56))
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
				self.flash = RealTime()
				surface.PlaySound("shitty/tap_release.wav")
				Send("hg_occ_unlock", selected.role, selected.key)
			end
		else
			self.k = LerpFT(0.3, self.k, 0)
		end
	end
	btn.Paint = function(self, bw, bh)
		local st = State(ply, selected.role, selected.key)
		local can = st == "available"
		self.hov = LerpFT(0.2, self.hov, (self:IsHovered() and can) and 1 or 0)
		surface.SetDrawColor(0, 0, 0, 150)
		surface.DrawRect(0, 0, bw, bh)
		surface.SetDrawColor(255, 255, 255, can and (60 + 120 * self.hov) or 30)
		surface.DrawOutlinedRect(0, 0, bw, bh, 1)
		if self.k > 0.005 then
			surface.SetDrawColor(240, 240, 240, 240)
			surface.DrawRect(0, 0, bw * self.k, bh)
		end
		local owned = st == "owned"
		local text = owned and "UNLOCKED" or (can and "HOLD TO UNLOCK" or "LOCKED")
		if owned then
			surface.SetDrawColor(C.greenDark.r, C.greenDark.g, C.greenDark.b, 240)
			surface.DrawRect(0, 0, bw, bh)
			surface.SetDrawColor(C.green.r, C.green.g, C.green.b, 220)
			surface.DrawOutlinedRect(0, 0, bw, bh, 1)
			surface.SetFont("FracSK_Small")
			local tw = surface.GetTextSize(text)
			local s = U(16)
			local gap = U(12)
			local x = bw / 2 - (tw + s + gap) / 2
			Tick(x, bh / 2 + U(1), s, C.green)
			draw.SimpleText(text, "FracSK_Small", x + s + gap, bh / 2, C.green, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		else
			local v = can and 240 or 110
			draw.SimpleText(text, "FracSK_Small", bw / 2, bh / 2, Color(v, v, v), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		if self.k > 0.005 then
			render.SetScissorRect(self:LocalToScreen(0, 0), select(2, self:LocalToScreen(0, 0)), select(1, self:LocalToScreen(bw * self.k, 0)), select(2, self:LocalToScreen(0, bh)), true)
			draw.SimpleText(text, "FracSK_Small", bw / 2, bh / 2, Color(15, 15, 15), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			render.SetScissorRect(0, 0, 0, 0, false)
		end
		if self.flash then
			local f = 1 - (RealTime() - self.flash) / 0.4
			if f > 0 then surface.SetDrawColor(255, 255, 255, 220 * f) surface.DrawRect(0, 0, bw, bh) else self.flash = nil end
		end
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
	frame:MakePopup()
	frame:SetKeyboardInputEnabled(true)
	frame.FromPause = opts.fromPause
	frame.OpenTime = RealTime()
	frame:SetAlpha(0)
	frame:AlphaTo(255, 0.15, 0)

	local UI = hg.settingsUI
	if UI and UI.ApplyBackground then
		UI.ApplyBackground(frame)
		frame.OnMousePressed = nil
	end
	local name = (ply.GetPlayerName and ply:GetPlayerName()) or ply:Nick()
	if not name or name == "" then name = ply:Nick() end
	local titleSc = hg.FracScramble and hg.FracScramble("BYSTANDER SKILL TREE") or { text = "BYSTANDER SKILL TREE" }
	local subSc = hg.FracScramble and hg.FracScramble(string.upper(name)) or { text = string.upper(name) }
	if hg.FracScrambleStart then
		hg.FracScrambleStart(titleSc, 0.05, 0.6)
		hg.FracScrambleStart(subSc, 0.25, 0.6)
	end
	if UI and UI.Music then UI.Music.Play("skills") end

	frame.Paint = function(self, fw, fh)
		surface.SetDrawColor(4, 4, 4, 255)
		surface.DrawRect(0, 0, fw, fh)
		local bands = 60
		for b = 0, bands - 1 do
			surface.SetDrawColor(34, 34, 34, 255 * (1 - b / bands) ^ 2.2)
			surface.DrawRect(0, fh - (b + 1) * fh / bands * 0.6, fw, math.ceil(fh / bands * 0.6))
		end
		local now = RealTime()
		if self.DrawSpecks then self:DrawSpecks(fw, fh, now) end
		if self.DrawInk then self:DrawInk(now, now - (self.OpenTime or now)) end

		local a = math.Clamp((now - self.OpenTime) / 0.4, 0, 1)
		local mx = U(90)
		draw.SimpleText(hg.FracScrambleText and hg.FracScrambleText(titleSc) or titleSc.text, "FracSK_Title", mx, U(70), Color(240, 240, 240, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(hg.FracScrambleText and hg.FracScrambleText(subSc) or subSc.text, "FracSK_Tiny", mx + 2, U(146), Color(140, 140, 140, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		local lv, money = LevelAndMoney(ply)
		draw.SimpleText("LEVEL " .. lv .. "    " .. Money(money) .. " FRACTURE$", "FracSK_Small", fw - mx, U(132), Color(220, 220, 220, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		local lw = (fw - mx * 2) * Ease((now - self.OpenTime - 0.1) / 0.7)
		surface.SetDrawColor(220, 220, 220, 55)
		surface.DrawRect(mx, U(182), lw, 1)
		draw.SimpleText("ESC TO GO BACK", "FracSK_Label", fw - mx, fh - U(70), C.grey, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end

	function frame:Return(skipPause)
		if self.Closing then return end
		self.Closing = true
		if not skipPause and hg.FracReturnCrack then hg.FracReturnCrack() end
		self:SetMouseInputEnabled(false)
		self:SetKeyboardInputEnabled(false)
		self:AlphaTo(0, 0.12, 0, function() if IsValid(self) then self:Remove() end end)
		if self.FromPause and not skipPause and vgui.GetControlTable("ZMainMenu") then
			MainMenu = vgui.Create("ZMainMenu")
			MainMenu:MakePopup()
		elseif UI and UI.Music then
			(UI.Music.ResetAll or UI.Music.Stop)()
		end
	end
	frame.OnKeyCodePressed = function(self, key)
		if key == KEY_ESCAPE then CloseSkillsMenu() return true end
	end
	frame.OnRemove = function() if skillsFrame == frame then skillsFrame = nil end end

	-- layout
	local top, bottom = U(215), H - U(130)
	local leftW = U(330)
	local arrowW = U(70)
	local detailW = U(400)
	local detailX = W - U(30) - arrowW - U(20) - detailW
	BuildLeft(frame, U(90), top, leftW, bottom - top)
	local treeX = U(90) + leftW + U(40)
	BuildTree(frame, treeX, top, detailX - U(30) - treeX, bottom - top)
	BuildDetail(frame, detailX, top, detailW, bottom - top)

	-- arrow on the right: to your player stats
	local arrow = vgui.Create("DButton", frame)
	arrow:SetSize(arrowW, U(300))
	arrow:SetPos(W - U(30) - arrowW, H / 2 - U(150))
	arrow:SetText("")
	arrow.hov = 0
	arrow.Paint = function(self, aw, ah)
		self.hov = LerpFT(0.2, self.hov, self:IsHovered() and 1 or 0)
		local v = Lerp(self.hov, 60, 225)
		local push = self.hov * U(6)
		draw.NoTexture()
		surface.SetDrawColor(v, v, v, 255)
		local sw = aw * 0.45
		surface.DrawRect(push, ah * 0.3, sw, ah * 0.4)
		surface.DrawPoly({ { x = push + sw, y = 0 }, { x = aw - 2 + push * 0, y = ah / 2 }, { x = push + sw, y = ah } })
		draw.SimpleText("STATS", "FracSK_Label", aw / 2, ah + U(4), Color(v, v, v), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		return true
	end
	arrow.DoClick = function()
		surface.PlaySound("shitty/tap_release.wav")
		CloseSkillsMenu(true)
		timer.Simple(0.15, function() RunConsoleCommand("hg_xp") end)
	end

	-- Return, bottom left
	local back = vgui.Create("DButton", frame)
	back:SetPos(U(90), H - U(95))
	back:SetSize(U(220), U(50))
	back:SetText("")
	back.hov = 0
	back.Paint = function(self, bw, bh)
		self.hov = LerpFT(0.2, self.hov, self:IsHovered() and 1 or 0)
		local v = Lerp(self.hov, 150, 245)
		draw.SimpleText("<  RETURN", "FracSK_Small", 0, bh / 2, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		surface.SetFont("FracSK_Small")
		local tw = surface.GetTextSize("<  RETURN")
		surface.SetDrawColor(v, v, v, 200 * self.hov)
		surface.DrawRect(0, bh / 2 + U(14), tw * self.hov, 1)
		return true
	end
	back.DoClick = function() surface.PlaySound("shitty/tap_release.wav") CloseSkillsMenu() end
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
-- Doctor: pulse counter (T2) and damage detail (T3)
---------------------------------------------------------------------------
hook.Add("HUDPaint", "hg_occ_doctor_readout", function()
	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() then return end
	local tier = O.Tier(ply, "doctor")
	if tier < 2 then return end

	local tr = ply:GetEyeTrace()
	local ent = tr and tr.Entity
	if not IsValid(ent) or not ent:IsPlayer() or ent == ply then return end
	local org = ent.organism
	if not org then return end
	if ply:GetPos():DistToSqr(ent:GetPos()) > (180 * 180) then return end

	local x = ScrW() * 0.5
	local y = ScrH() * 0.36
	local pulse = math.Round(org.heartbeat or org.pulse or 0)

	draw.SimpleText("PULSE " .. pulse, "FracSK_Small", x, y, C.white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	if tier >= 3 then
		local wounds = 0
		for _ in ipairs(org.wounds or {}) do wounds = wounds + 1 end
		local info = "BLEED " .. math.Round(org.bleed or 0) .. "   WOUNDS " .. wounds .. "   PAIN " .. math.Round(org.pain or 0)
		draw.SimpleText(info, "FracSK_Tiny", x, y + ScreenScale(14), C.grey, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end)

---------------------------------------------------------------------------
-- Huntsman: other people's footsteps show on the ground. Full power shows them
-- in the walker's colour; shared power makes them dimmer, shorter-lived and
-- grey. At tier 3 (Huntsman tree) the newest print carries the walker's name.
---------------------------------------------------------------------------
local prints = {}
local MAX_PRINTS = 160

-- the footstep hook in sh_footsteps returns true, so listen to its notify hook
hook.Add("HG_PlayerFootstep_Notify", "hg_occ_huntsman_prints", function(walker, pos, foot)
	if not IsValid(walker) or not walker:IsPlayer() then return end
	local me = LocalPlayer()
	if walker == me or not IsValid(me) or not me:Alive() then return end
	local power = O.Power(me, "huntsman")
	if power <= 0 then return end
	if walker:GetPos():DistToSqr(me:GetPos()) > 2500 * 2500 then return end
	local tr = util.TraceLine({ start = pos + Vector(0, 0, 8), endpos = pos - Vector(0, 0, 24), mask = MASK_SOLID_BRUSHONLY })
	if not tr.Hit then return end
	local ang = walker:GetAngles()
	local side = (foot == 0 and -1 or 1) * 4
	local col = walker.GetPlayerColor and walker:GetPlayerColor() or Vector(1, 1, 1)
	prints[#prints + 1] = {
		pos = tr.HitPos + tr.HitNormal * 0.4 + ang:Right() * side,
		normal = tr.HitNormal,
		yaw = ang.y,
		born = CurTime(),
		life = 6 + 14 * power,
		col = col,
		walker = walker,
	}
	if #prints > MAX_PRINTS then table.remove(prints, 1) end
end)

local printMat = Material("sprites/light_ignorez")
hook.Add("PostDrawTranslucentRenderables", "hg_occ_huntsman_prints", function(depth, sky)
	if sky or #prints == 0 then return end
	local me = LocalPlayer()
	local power = IsValid(me) and O.Power(me, "huntsman") or 0
	if power <= 0 then prints = {} return end
	local named = O.Tier(me, "huntsman") >= 3
	local now = CurTime()
	local newest = {}
	for i = #prints, 1, -1 do
		local p = prints[i]
		local age = now - p.born
		if age > p.life then
			table.remove(prints, i)
		else
			local fade = 1 - age / p.life
			-- colour drains away as the power is shared out
			local c = p.col
			local g = (c.x + c.y + c.z) / 3
			local sat = power
			local r = Lerp(sat, g, c.x) * 255
			local gg = Lerp(sat, g, c.y) * 255
			local b = Lerp(sat, g, c.z) * 255
			local a = (60 + 160 * power) * fade
			local ang = p.normal:Angle()
			ang:RotateAroundAxis(ang:Up(), 90)
			ang:RotateAroundAxis(p.normal, -p.yaw + 90)
			cam.Start3D2D(p.pos, ang, 0.1)
				surface.SetDrawColor(r, gg, b, a)
				draw.NoTexture()
				surface.DrawRect(-25, -45, 50, 70)
				surface.DrawRect(-20, 30, 40, 22)
			cam.End3D2D()
			if named and IsValid(p.walker) and not newest[p.walker] then newest[p.walker] = p end
		end
	end
	if named then
		for walker, p in pairs(newest) do
			local ang = (p.pos - EyePos()):Angle()
			ang = Angle(0, ang.y - 90, 90)
			cam.Start3D2D(p.pos + Vector(0, 0, 14), ang, 0.1)
				local nm = walker.GetPlayerName and walker:GetPlayerName() or walker:Nick()
				local fade = 1 - (now - p.born) / p.life
				draw.SimpleText(nm, "FracSK_Medium", 0, 0, Color(240, 240, 240, 220 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			cam.End3D2D()
		end
	end
end)
