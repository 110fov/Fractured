-- Full-screen skill tree. Black and white, blue checkpoints only.
hg.occs = hg.occs or {}
local O = hg.occs

local C = {
	bg = Color(6, 6, 6, 252),
	panel = Color(0, 0, 0, 220),
	white = Color(245, 245, 245),
	grey = Color(155, 155, 155),
	dim = Color(55, 55, 55),
	dark = Color(22, 22, 22),
	blue = Color(40, 110, 255),
	blueDim = Color(30, 62, 140),
}

local skillsFrame, contentPanel, treePanel, detailPanel
local selectedRole, hoveredKey
local BuildContent

local function Outline(x, y, w, h, color, thickness)
	surface.SetDrawColor(color)
	surface.DrawOutlinedRect(x, y, w, h, thickness or 1)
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

local function StateOf(ply, role, node)
	if O.Owned(ply, role, node.key) then return "owned" end

	local index
	for i, n in ipairs(O.Nodes) do
		if n.key == node.key then index = i break end
	end

	local previous = O.Nodes[index - 1]
	if previous and not O.Owned(ply, role, previous.key) then return "locked" end

	local level, money = LevelAndMoney(ply)
	if level >= node.level and money >= node.price then return "available" end
	return "locked"
end

local function RoleState(ply, role)
	if not O.Owned(ply, role, "base") then return "LOCKED" end
	if not O.Toggled(ply, role) then return "UNLOCKED / OFF" end
	if O.Power(ply, role) <= 0 then return "INACTIVE" end
	if O.SelectedTree(ply) == role then return "SELECTED TREE" end
	return "ACTIVE"
end

local function NodeTitle(role, node)
	if node.key == "base" then return O.Info[role].name .. " BASE" end
	if node.key:sub(1, 2) == "t" then
		return O.Info[role].name .. " TIER " .. tonumber(node.key:sub(2))
	end
	return O.Info[role].name .. " CHECKPOINT"
end

local function NodeDescription(role, node)
	if node.key == "base" then return O.Info[role].tiers[1] end
	if node.key:sub(1, 2) == "t" then
		return O.Info[role].tiers[tonumber(node.key:sub(2)) + 1]
	end
	return "A checkpoint gate. Unlocks the next part of the tree."
end

local function FrameLayout(w, h)
	local margin = math.Clamp(math.floor(math.min(w, h) * 0.028), ScreenScale(12), ScreenScale(28))
	local headerH = ScreenScale(62)
	local footerH = ScreenScale(34)
	local contentW = w - margin * 2
	local contentH = h - margin * 2 - footerH
	local sideW = math.Clamp(math.floor(contentW * 0.24), ScreenScale(245), ScreenScale(380))
	local gap = ScreenScale(16)
	local treeW = contentW - sideW - gap
	local treeH = contentH - headerH
	return margin, headerH, footerH, contentW, contentH, sideW, gap, treeW, treeH
end

local function LaneLayout(w, h)
	local roleW = math.Clamp(math.floor(w * 0.22), ScreenScale(140), ScreenScale(230))
	local pad = ScreenScale(8)
	local nodeStart = roleW + ScreenScale(6) + pad
	local nodeEnd = w - pad
	local roughStep = (nodeEnd - nodeStart) / (#O.Nodes - 1)
	local size = math.Clamp(math.floor(math.min(h * 0.38, roughStep * 0.40)), ScreenScale(22), ScreenScale(44))
	local firstX = nodeStart + size * 0.5
	local lastX = nodeEnd - size * 0.5
	local step = (lastX - firstX) / (#O.Nodes - 1)
	local nodeY = h * 0.38
	return roleW, firstX, step, size, nodeY
end

local function CurrentNode(ply)
	local role = selectedRole
	local node = hoveredKey and O.NodeByKey[hoveredKey] or nil
	if not node then node = O.NextNode(ply, role) or O.Nodes[#O.Nodes] end
	return role, node
end

local function DrawLane(panel, role, w, h)
	local ply = LocalPlayer()
	local roleW, firstX, step, size, nodeY = LaneLayout(w, h)

	if selectedRole == role then
		surface.SetDrawColor(255, 255, 255, 8)
		surface.DrawRect(0, 0, w, h)
		Outline(0, 0, w, h, C.white)
	end

	surface.SetDrawColor(C.dark)
	surface.DrawRect(0, h - 1, w, 1)
	surface.DrawRect(roleW, ScreenScale(8), 1, h - ScreenScale(16))

	local lastX = firstX + step * (#O.Nodes - 1)

	local progress = 0
	for i, node in ipairs(O.Nodes) do
		local state = StateOf(ply, role, node)
		if state == "owned" or state == "available" then progress = i end
	end

	surface.SetDrawColor(C.dim)
	surface.DrawRect(firstX, nodeY, lastX - firstX, 1)
	if progress > 1 then
		surface.SetDrawColor(C.white)
		surface.DrawRect(firstX, nodeY, step * (progress - 1), 1)
	end

	for i, node in ipairs(O.Nodes) do
		local cx = firstX + step * (i - 1)
		local state = StateOf(ply, role, node)
		local owned = state == "owned"
		local available = state == "available"
		local color = owned and C.white or (available and C.white or C.grey)
		local cost = owned and "OWNED" or (node.price > 0 and (Money(node.price) .. " F$") or "FREE")
		local costColor = owned and C.grey or (available and C.white or C.dim)

		draw.SimpleText("LV " .. node.level, "ZCity_Tiny", cx, nodeY + size * 0.5 + ScreenScale(5), color, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		draw.SimpleText(cost, "ZCity_Tiny", cx, nodeY + size * 0.5 + ScreenScale(17), costColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	end
end

local function DrawRoleHeader(panel, role, w, h)
	local ply = LocalPlayer()
	local info = O.Info[role]
	local selected = selectedRole == role
	local active = O.Power(ply, role) > 0
	local owned = O.Owned(ply, role, "base")

	if selected then
		surface.SetDrawColor(C.white)
		surface.DrawRect(0, 0, ScreenScale(2), h)
	end

	draw.SimpleText(info.name, "ZCity_Medium", ScreenScale(12), ScreenScale(12), owned and C.white or C.grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(RoleState(ply, role), "ZCity_Tiny", ScreenScale(12), ScreenScale(40), active and C.white or C.grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

	if active then
		draw.SimpleText(math.Round(O.Power(ply, role) * 100) .. "%", "ZCity_Tiny", ScreenScale(12), ScreenScale(54), C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end

	draw.SimpleText(selected and "SELECTED" or "CLICK TO SELECT", "ZCity_Tiny", ScreenScale(12), h - ScreenScale(20), selected and C.white or C.grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
end

local function DrawDetail(panel, role, w, h)
	local ply = LocalPlayer()
	local info = O.Info[role]
	local detailRole, node = CurrentNode(ply)
	local state = StateOf(ply, detailRole, node)
	local owned = state == "owned"
	local available = state == "available"
	local pad = ScreenScale(14)

	surface.SetDrawColor(C.panel)
	surface.DrawRect(0, 0, w, h)
	Outline(0, 0, w, h, C.dark)

	draw.SimpleText(info.name, "ZCity_Medium", pad, pad, C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(RoleState(ply, role), "ZCity_Tiny", pad, pad + ScreenScale(28), O.Power(ply, role) > 0 and C.white or C.grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText("ACTIVE " .. math.Round(O.Power(ply, role) * 100) .. "%", "ZCity_Tiny", w - pad, pad + 3, C.grey, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

	surface.SetDrawColor(C.dark)
	surface.DrawRect(pad, pad + ScreenScale(48), w - pad * 2, 1)

	draw.SimpleText("SELECTED NODE", "ZCity_Tiny", pad, pad + ScreenScale(60), C.grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(NodeTitle(detailRole, node), "ZCity_Small", pad, pad + ScreenScale(78), C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

	local descLines = Wrap(NodeDescription(detailRole, node), "ZCity_Tiny", w - pad * 2)
	for i = 1, math.min(#descLines, 2) do
		draw.SimpleText(descLines[i], "ZCity_Tiny", pad, pad + ScreenScale(98) + (i - 1) * ScreenScale(12), C.grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end

	local reqY = pad + ScreenScale(126)
	draw.SimpleText("REQUIREMENTS", "ZCity_Tiny", pad, reqY, C.grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText("LEVEL " .. node.level, "ZCity_Tiny", pad, reqY + ScreenScale(18), C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(Money(node.price) .. " FRACTURE$", "ZCity_Tiny", pad, reqY + ScreenScale(32), C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

	local status = owned and "UNLOCKED" or (available and "AVAILABLE" or "LOCKED")
	local statusColor = owned and C.white or (available and C.white or C.grey)
	draw.SimpleText(status, "ZCity_Tiny", w - pad, reqY + ScreenScale(18), statusColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

	surface.SetDrawColor(C.dark)
	local tierY = reqY + ScreenScale(52)
	surface.DrawRect(pad, tierY, w - pad * 2, 1)
	draw.SimpleText("TIER BONUSES", "ZCity_Tiny", pad, tierY + ScreenScale(10), C.grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

	-- Keep the node requirements readable even when the panel is short.
	if tierY + ScreenScale(96) < h - ScreenScale(78) then
		local y = tierY + ScreenScale(28)
		local tierW = w - pad * 2 - ScreenScale(28)
		for i = 1, 3 do
			local tierOwned = O.Owned(ply, detailRole, "t" .. i)
			local lines = Wrap(info.tiers[i + 1], "ZCity_Tiny", tierW)
			local lineColor = tierOwned and C.white or C.grey

			draw.SimpleText("T" .. i, "ZCity_Tiny", pad, y, lineColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			for li = 1, #lines do
				draw.SimpleText(lines[li], "ZCity_Tiny", pad + ScreenScale(28), y + (li - 1) * ScreenScale(12), lineColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			end
			y = y + math.max(1, #lines) * ScreenScale(12) + ScreenScale(4)
		end
	end
end

local function MakeButton(parent, x, y, w, h, paint, click)
	local button = vgui.Create("DButton", parent)
	button:SetPos(x, y)
	button:SetSize(w, h)
	button:SetText("")
	button.Paint = paint
	button.DoClick = click
	return button
end

local function BuildDetailButtons(panel, role, w, h)
	local ply = LocalPlayer()
	local pad = ScreenScale(12)
	local btnH = ScreenScale(26)
	local gap = ScreenScale(7)
	local row2Y = h - pad - btnH
	local row1Y = row2Y - gap - btnH

	-- Unlock the hovered / next node.
	MakeButton(panel, pad, row1Y, w - pad * 2, btnH, function(self, bw, bh)
		local _, node = CurrentNode(ply)
		local state = StateOf(ply, role, node)
		local enabled = state == "available"
		local owned = state == "owned"
		local hot = enabled and self:IsHovered()
		surface.SetDrawColor(hot and C.white or C.bg)
		surface.DrawRect(0, 0, bw, bh)
		Outline(0, 0, bw, bh, enabled and C.white or C.dim)
		local text = owned and "NODE UNLOCKED" or (enabled and "UNLOCK NODE" or "NODE LOCKED")
		draw.SimpleText(text, "ZCity_Tiny", bw / 2, bh / 2, enabled and (hot and C.bg or C.white) or C.grey, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end, function()
		local _, node = CurrentNode(ply)
		if StateOf(ply, role, node) ~= "available" then return end
		net.Start("hg_occ_unlock")
		net.WriteString(role)
		net.WriteString(node.key)
		net.SendToServer()
	end)

	-- Equip / unequip the role ability.
	MakeButton(panel, pad, row2Y, (w - pad * 2 - ScreenScale(8)) / 2, btnH, function(self, bw, bh)
		local armed = O.Owned(ply, role, "base")
		local toggled = O.Toggled(ply, role)
		local hot = armed and self:IsHovered()
		surface.SetDrawColor(hot and C.white or C.bg)
		surface.DrawRect(0, 0, bw, bh)
		Outline(0, 0, bw, bh, armed and C.white or C.dim)
		draw.SimpleText(toggled and "UNEQUIP" or "EQUIP", "ZCity_Tiny", bw / 2, bh / 2, armed and (hot and C.bg or C.white) or C.grey, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end, function()
		if not O.Owned(ply, role, "base") then return end
		net.Start("hg_occ_toggle")
		net.WriteString(role)
		net.WriteBool(not O.Toggled(ply, role))
		net.SendToServer()
	end)

	-- Select this tree.
	MakeButton(panel, pad + (w - pad * 2 - ScreenScale(8)) / 2 + ScreenScale(8), row2Y, (w - pad * 2 - ScreenScale(8)) / 2, btnH, function(self, bw, bh)
		local armed = O.Owned(ply, role, "base")
		local toggled = O.Toggled(ply, role)
		local isTree = O.Data(ply) and O.Data(ply).tree == role
		local can = armed and toggled and not isTree
		local hot = can and self:IsHovered()
		surface.SetDrawColor(hot and C.white or C.bg)
		surface.DrawRect(0, 0, bw, bh)
		Outline(0, 0, bw, bh, (can or isTree) and C.white or C.dim)
		draw.SimpleText(isTree and "TREE SELECTED" or "SELECT TREE", "ZCity_Tiny", bw / 2, bh / 2, can and (hot and C.bg or C.white) or (isTree and C.white or C.grey), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end, function()
		local armed = O.Owned(ply, role, "base")
		local isTree = O.Data(ply) and O.Data(ply).tree == role
		if not armed or not O.Toggled(ply, role) or isTree then return end
		net.Start("hg_occ_tree")
		net.WriteString(role)
		net.SendToServer()
	end)
end

BuildContent = function()
	if not IsValid(skillsFrame) then return end
	if IsValid(contentPanel) then contentPanel:Remove() end

	selectedRole = selectedRole or O.Roles[1]
	local ply = LocalPlayer()
	local w, h = skillsFrame:GetSize()
	local margin, headerH, footerH, contentW, contentH, sideW, gap, treeW, treeH = FrameLayout(w, h)

	contentPanel = vgui.Create("DPanel", skillsFrame)
	contentPanel:SetPos(margin, margin)
	contentPanel:SetSize(contentW, contentH)
	contentPanel.Paint = function(self, cw, ch)
		local level, money = LevelAndMoney(ply)
		local count = O.CountToggled(ply)

		draw.SimpleText("SKILLS", "ZCity_Medium", 0, 0, C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText("UNLOCK, EQUIP AND SELECT ROLE TREES", "ZCity_Tiny", 0, ScreenScale(26), C.grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText("LEVEL " .. level .. "   /   " .. Money(money) .. " FRACTURE$", "ZCity_Small", cw, 0, C.white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		draw.SimpleText(count > 0 and ("ACTIVE " .. count .. "   /   " .. math.Round(100 / count) .. "% EACH") or "NO ACTIVE ABILITIES", "ZCity_Tiny", cw, ScreenScale(20), C.grey, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

		surface.SetDrawColor(C.dark)
		surface.DrawRect(0, headerH - ScreenScale(8), cw, 1)
	end

	treePanel = vgui.Create("DPanel", contentPanel)
	treePanel:SetPos(0, headerH)
	treePanel:SetSize(treeW, treeH)
	treePanel.Paint = function() end

	local laneGap = ScreenScale(6)
	local laneH = (treeH - laneGap * (#O.Roles - 1)) / #O.Roles

	for i, role in ipairs(O.Roles) do
		local laneRole = role
		local lane = vgui.Create("DPanel", treePanel)
		lane:SetPos(0, (i - 1) * (laneH + laneGap))
		lane:SetSize(treeW, laneH)
		lane.Paint = function(self, lw, lh)
			DrawLane(self, laneRole, lw, lh)
		end

		local roleW = select(1, LaneLayout(treeW, laneH))
		local header = vgui.Create("DButton", lane)
		header:SetPos(0, 0)
		header:SetSize(roleW, laneH)
		header:SetText("")
		header.Paint = function(self, bw, bh)
			DrawRoleHeader(self, laneRole, bw, bh)
		end
		header.DoClick = function()
			selectedRole = laneRole
			hoveredKey = nil
			BuildContent()
		end

		local _, firstX, step, size, nodeY = LaneLayout(treeW, laneH)
		for j, node in ipairs(O.Nodes) do
			local nodeRole, nodeData = laneRole, node
			local cx = firstX + (j - 1) * step
			local glyph = node.label
			local check = node.checkpoint

			local btn = vgui.Create("DButton", lane)
			btn:SetPos(cx - size / 2, nodeY - size / 2)
			btn:SetSize(size, size)
			btn:SetText("")
			btn.Paint = function(self, bw, bh)
				local state = StateOf(ply, nodeRole, nodeData)
				local owned = state == "owned"
				local available = state == "available"
				local hover = self:IsHovered()

				if check then
					surface.SetDrawColor(owned and C.blue or C.bg)
					surface.DrawRect(0, 0, bw, bh)
					local border = available and C.white or (hover and C.blue or (owned and C.blue or C.blueDim))
					Outline(0, 0, bw, bh, border, (available or hover) and 2 or 1)
				else
					surface.SetDrawColor(owned and C.white or C.bg)
					surface.DrawRect(0, 0, bw, bh)
					Outline(0, 0, bw, bh, (available or hover) and C.white or C.dim, (available or hover) and 2 or 1)
				end

				local textColor = owned and (check and C.white or C.bg) or (check and (available and C.white or C.blueDim) or (available and C.white or C.grey))
				draw.SimpleText(glyph, "ZCity_Tiny", bw / 2, bh / 2 - 1, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

				if state == "locked" and bw >= ScreenScale(34) then
					local lx, ly = bw - ScreenScale(10), ScreenScale(4)
					surface.SetDrawColor(C.grey)
					surface.DrawRect(lx, ly + ScreenScale(4), ScreenScale(6), ScreenScale(4))
					surface.DrawOutlinedRect(lx + 1, ly, ScreenScale(4), ScreenScale(5), 1)
				end
			end
			btn.OnCursorEntered = function()
				if selectedRole == nodeRole then hoveredKey = nodeData.key end
			end
			btn.DoClick = function()
				if selectedRole ~= nodeRole then
					selectedRole = nodeRole
					hoveredKey = nodeData.key
					BuildContent()
					return
				end

				hoveredKey = nodeData.key
				if StateOf(ply, nodeRole, nodeData) == "available" then
					net.Start("hg_occ_unlock")
					net.WriteString(nodeRole)
					net.WriteString(nodeData.key)
					net.SendToServer()
				end
			end
		end
	end

	detailPanel = vgui.Create("DPanel", contentPanel)
	detailPanel:SetPos(treeW + gap, headerH)
	detailPanel:SetSize(sideW, treeH)
	detailPanel.Paint = function(self, dw, dh)
		DrawDetail(self, selectedRole, dw, dh)
	end
	BuildDetailButtons(detailPanel, selectedRole, sideW, treeH)
end

O.RefreshMenu = function()
	if IsValid(skillsFrame) then BuildContent() end
end

local function CloseSkillsMenu()
	if IsValid(skillsFrame) then skillsFrame:Close() end
end

function hg.OpenSkillsMenu()
	if IsValid(skillsFrame) then skillsFrame:Remove() end

	local w, h = ScrW(), ScrH()
	skillsFrame = vgui.Create("DFrame")
	skillsFrame:SetSize(w, h)
	skillsFrame:Center()
	skillsFrame:SetTitle("")
	skillsFrame:ShowCloseButton(false)
	skillsFrame:SetDraggable(false)
	skillsFrame:SetSizable(false)
	skillsFrame:MakePopup()
	skillsFrame:SetKeyboardInputEnabled(true)

	skillsFrame.Paint = function(self, fw, fh)
		local margin, headerH, footerH, contentW, contentH = FrameLayout(fw, fh)

		surface.SetDrawColor(C.bg)
		surface.DrawRect(0, 0, fw, fh)

		surface.SetDrawColor(255, 255, 255, 6)
		for i = 1, 12 do
			surface.DrawRect((fw / 12) * i, 0, 1, fh)
		end
		for i = 1, 8 do
			surface.DrawRect(0, (fh / 8) * i, fw, 1)
		end

		Outline(ScreenScale(7), ScreenScale(7), fw - ScreenScale(14), fh - ScreenScale(14), C.dark)
		draw.SimpleText("PRESS ESC TO CLOSE", "ZCity_Tiny", fw - margin, margin + contentH + ScreenScale(10), C.grey, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	end

	skillsFrame.OnKeyCodePressed = function(self, key)
		if key == KEY_ESCAPE then
			CloseSkillsMenu()
			return true
		end
	end

	skillsFrame.OnRemove = function()
		skillsFrame = nil
		contentPanel = nil
		treePanel = nil
		detailPanel = nil
	end

	BuildContent()

	local margin, headerH, footerH, contentW, contentH = FrameLayout(w, h)
	local close = vgui.Create("DButton", skillsFrame)
	close:SetPos(margin, margin + contentH + ScreenScale(3))
	close:SetSize(ScreenScale(118), ScreenScale(25))
	close:SetText("")
	close.Paint = function(self, bw, bh)
		local hot = self:IsHovered()
		surface.SetDrawColor(hot and C.white or C.bg)
		surface.DrawRect(0, 0, bw, bh)
		Outline(0, 0, bw, bh, hot and C.white or C.grey)
		draw.SimpleText("<  CLOSE", "ZCity_Tiny", bw / 2, bh / 2, hot and C.bg or C.white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	close.DoClick = CloseSkillsMenu
end

-- Compatibility with older callers.
function hg.DrawOccupationMenu()
	hg.OpenSkillsMenu()
end

-- Doctor: pulse counter and damage detail.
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

	draw.SimpleText("PULSE " .. pulse, "ZCity_Small", x, y, C.white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	if tier >= 3 then
		local wounds = 0
		for _, wound in ipairs(org.wounds or {}) do wounds = wounds + 1 end
		local info = "BLEED " .. math.Round(org.bleed or 0) .. "   WOUNDS " .. wounds .. "   PAIN " .. math.Round(org.pain or 0)
		draw.SimpleText(info, "ZCity_Tiny", x, y + ScreenScale(14), C.grey, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end)
