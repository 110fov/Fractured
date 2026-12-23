-- ============================================================================
-- F6 admin abuse panel (superadmin and up).
-- The controls are a Derma port of the SkeetUI WinForms kit (addons/skeet):
-- skeetForm (layered dark frame + 3 colour gradient line), skeetGroupBox,
-- skeetButton, skeetCheckbox and skeetSlider, with the same colours.
-- ============================================================================

surface.CreateFont("skeet_text", {font = "Tahoma", size = 12, weight = 700, antialias = false, extended = true})
surface.CreateFont("skeet_value", {font = "Verdana", size = 12, weight = 700, antialias = false, extended = true})

local skeet = {}
skeet.Gradient = {Color(55, 177, 218), Color(204, 91, 184), Color(204, 227, 53)}
skeet.Accent = Color(154, 197, 39) -- checkbox / slider colour
skeet.Text = Color(203, 203, 203)
skeet.TextOff = Color(150, 150, 150)

-- skeetForm.changeColorBrightness
function skeet.Brightness(col, f)
	local r, g, b = col.r, col.g, col.b
	if f < 0 then
		f = 1 + f
		r, g, b = r * f, g * f, b * f
	else
		r, g, b = (255 - r) * f + r, (255 - g) * f + g, (255 - b) * f + b
	end
	return Color(r, g, b, col.a)
end

local function Rect(x, y, w, h, col)
	surface.SetDrawColor(col)
	surface.DrawRect(x, y, w, h)
end

local function Outline(x, y, w, h, col)
	surface.SetDrawColor(col)
	surface.DrawOutlinedRect(x, y, w, h, 1)
end

-- text with the 1px black shadow every SkeetUI label uses
local function ShadowText(text, font, x, y, col, ax, ay)
	draw.SimpleText(text, font, x + 1, y + 1, color_black, ax, ay)
	draw.SimpleText(text, font, x, y, col, ax, ay)
end

-- horizontal 3-stop gradient line, drawn in 1px columns
local function GradientLine(x, y, w, darker)
	local c = skeet.Gradient
	for i = 0, w - 1 do
		local t = i / math.max(w - 1, 1)
		local a, b, f
		if t < 0.5 then a, b, f = c[1], c[2], t * 2 else a, b, f = c[2], c[3], (t - 0.5) * 2 end
		local col = Color(Lerp(f, a.r, b.r), Lerp(f, a.g, b.g), Lerp(f, a.b, b.b))
		if darker then col = skeet.Brightness(col, -0.5) end
		surface.SetDrawColor(col)
		surface.DrawRect(x + i, y, 1, 1)
	end
end

-- ----------------------------------------------------------------------------
-- skeetForm
-- ----------------------------------------------------------------------------
local FORM = {}

function FORM:Init()
	self:SetTitle("")
	self:ShowCloseButton(false)
	self:DockPadding(16, 30, 16, 14)
	self.Title = "skeet"
	self.IsSkeetForm = true
	-- "x" close button, top right
	local x = vgui.Create("DButton", self)
	x:SetText("")
	x:SetSize(18, 16)
	x.Paint = function(b, w, h)
		local hover = b:IsHovered()
		Rect(0, 0, w, h, hover and Color(60, 30, 30) or Color(30, 30, 30))
		Outline(0, 0, w, h, Color(0, 0, 0))
		ShadowText("x", "skeet_text", w / 2, h / 2 - 1, hover and Color(235, 120, 120) or skeet.Text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	x.DoClick = function() self:Remove() end
	self.CloseX = x
end

function FORM:PerformLayout(w, h)
	if IsValid(self.CloseX) then self.CloseX:SetPos(w - 26, 11) end
end

-- drag the window by any empty spot, not only the top strip
function FORM:OnMousePressed(code)
	if code ~= MOUSE_LEFT then return end
	self.Dragging = { gui.MouseX() - self.x, gui.MouseY() - self.y }
	self:MouseCapture(true)
end

-- Popup that leaves the keyboard to the game (you can keep moving with a
-- window open). A text box takes the keyboard while it has focus (SkeetEntry).
function FORM:FracPopup()
	self:MakePopup()
	self:SetKeyboardInputEnabled(false)
end

function FORM:Paint(w, h)
	Rect(0, 0, w, h, Color(17, 17, 17, 250))
	GradientLine(7, 7, w - 14, false)
	GradientLine(7, 8, w - 14, true)

	Outline(0, 0, w, h, Color(0, 0, 0))
	Outline(1, 1, w - 2, h - 2, Color(56, 56, 56))
	Outline(2, 2, w - 4, h - 4, Color(43, 43, 43))
	Outline(3, 3, w - 6, h - 6, Color(40, 40, 40))
	Outline(4, 4, w - 8, h - 8, Color(40, 40, 40))
	Outline(5, 5, w - 10, h - 10, Color(43, 43, 43))
	Outline(6, 6, w - 12, h - 12, Color(52, 52, 52))

	ShadowText(self.Title, "skeet_text", w - 34, 12, skeet.TextOff, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
end

vgui.Register("SkeetForm", FORM, "DFrame")

-- ----------------------------------------------------------------------------
-- skeetGroupBox
-- ----------------------------------------------------------------------------
local GROUP = {}

function GROUP:Init()
	self.Title = "skeetGroupBox"
	self:DockPadding(10, 16, 10, 8)
end

function GROUP:Paint(w, h)
	Outline(0, 6, w, h - 6, Color(0, 0, 0))
	Outline(1, 7, w - 2, h - 8, Color(48, 48, 48))

	if self.Title and self.Title ~= "" then
		surface.SetFont("skeet_text")
		local tw = surface.GetTextSize(self.Title)
		Rect(10, 6, tw + 8, 2, Color(17, 17, 17)) -- gap in the border for the title
		ShadowText(self.Title, "skeet_text", 14, 0, skeet.Text, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
end

-- clicking an empty spot of a group box drags its window
function GROUP:OnMousePressed(code)
	local p = self:GetParent()
	while IsValid(p) and not p.IsSkeetForm do p = p:GetParent() end
	if IsValid(p) then p:OnMousePressed(code) end
end

vgui.Register("SkeetGroupBox", GROUP, "DPanel")

-- ----------------------------------------------------------------------------
-- skeetButton
-- ----------------------------------------------------------------------------
local BUTTON = {}

function BUTTON:Init()
	self:SetText("")
	self.Label = "skeetButton"
	self.ButtonEnabled = true
	self:SetTall(22)
end

function BUTTON:Paint(w, h)
	Outline(0, 0, w, h, Color(0, 0, 0))
	local hover = self.ButtonEnabled and self:IsHovered()
	Outline(1, 1, w - 2, h - 2, hover and Color(65, 65, 65) or Color(50, 50, 50))

	local top, bottom = Color(35, 35, 35), Color(25, 25, 25)
	if self.ButtonEnabled and self:IsDown() then top, bottom = bottom, top end
	local ih = h - 4
	for i = 0, ih - 1 do
		local f = i / math.max(ih - 1, 1)
		surface.SetDrawColor(Lerp(f, top.r, bottom.r), Lerp(f, top.g, bottom.g), Lerp(f, top.b, bottom.b))
		surface.DrawRect(2, 2 + i, w - 4, 1)
	end

	local col = self.ButtonEnabled and (self.Highlight and skeet.Accent or skeet.Text) or skeet.TextOff
	ShadowText(self.Label, "skeet_text", w / 2, h / 2, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	return true
end

function BUTTON:DoClick()
	if not self.ButtonEnabled then return end
	surface.PlaySound("ui/buttonclick.wav")
	if self.OnPress then self:OnPress() end
end

vgui.Register("SkeetButton", BUTTON, "DButton")

-- ----------------------------------------------------------------------------
-- skeetCheckbox
-- ----------------------------------------------------------------------------
local CHECK = {}

function CHECK:Init()
	self:SetText("")
	self.Label = "skeetCheckbox"
	self.Checked = false
	self:SetTall(16)
end

function CHECK:Paint(w, h)
	local col = self.Checked and skeet.Accent or Color(75, 75, 75)
	if self:IsHovered() and not self.Checked then col = Color(90, 90, 90) end

	local f = -0.02
	for i = 1, 7 do
		surface.SetDrawColor(col)
		surface.DrawRect(1, i + 4, 6, 1)
		col = skeet.Brightness(col, f)
		f = f - 0.02
	end
	Outline(0, 4, 8, 8, Color(0, 0, 0))

	ShadowText(self.Label, "skeet_text", 14, h / 2 + 1, Color(190, 190, 190), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	return true
end

function CHECK:DoClick()
	self.Checked = not self.Checked
	if self.OnToggle then self:OnToggle(self.Checked) end
end

vgui.Register("SkeetCheckbox", CHECK, "DButton")

-- ----------------------------------------------------------------------------
-- skeetSlider
-- ----------------------------------------------------------------------------
local SLIDER = {}

function SLIDER:Init()
	self.Title = "skeetSlider"
	self.Min, self.Max, self.Value = 1, 2, 1.5
	self.Decimals = 2
	self.Suffix = ""
	self:SetTall(34)
	self:SetCursor("hand")
end

function SLIDER:BarBounds()
	return 15, 16, self:GetWide() - 30, 8
end

function SLIDER:SetFromMouse()
	local bx, _, bw = self:BarBounds()
	local mx = self:ScreenToLocal(gui.MouseX(), 0)
	local frac = math.Clamp((mx - bx) / bw, 0, 1)
	local value = math.Round(self.Min + (self.Max - self.Min) * frac, self.Decimals)
	if value ~= self.Value then
		self.Value = value
		if self.OnValueChanged then self:OnValueChanged(value) end
	end
end

function SLIDER:OnMousePressed(code)
	if code ~= MOUSE_LEFT then return end
	self.Dragging = true
	self:MouseCapture(true)
	self:SetFromMouse()
end

function SLIDER:OnMouseReleased(code)
	if code ~= MOUSE_LEFT then return end
	self.Dragging = false
	self:MouseCapture(false)
	if self.OnRelease then self:OnRelease(self.Value) end
end

function SLIDER:Think()
	if self.Dragging then self:SetFromMouse() end
end

function SLIDER:Paint(w, h)
	local bx, by, bw, bh = self:BarBounds()
	ShadowText(self.Title, "skeet_text", bx + 1, 1, Color(190, 190, 190), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

	-- background bar: lightens towards the bottom; filled part: darkens
	local back = Color(52, 52, 52)
	local frac = (self.Value - self.Min) / math.max(self.Max - self.Min, 0.0001)
	local fillW = math.floor((bw - 2) * frac)
	for i = 0, bh - 3 do
		local f = 0.02 * i
		surface.SetDrawColor(skeet.Brightness(back, f))
		surface.DrawRect(bx + 1, by + 1 + i, bw - 2, 1)
		surface.SetDrawColor(skeet.Brightness(skeet.Accent, -f * 2))
		surface.DrawRect(bx + 1, by + 1 + i, fillW, 1)
	end
	Outline(bx, by, bw, bh, Color(0, 0, 0))

	local text = string.format("%." .. self.Decimals .. "f", self.Value) .. self.Suffix
	ShadowText(text, "skeet_value", bx + 1 + fillW, by + bh + 4, color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

vgui.Register("SkeetSlider", SLIDER, "DPanel")

-- ----------------------------------------------------------------------------
-- text box / dropdown in the same frame style (SkeetUI has none, styled to match)
-- ----------------------------------------------------------------------------
local ENTRY = {}

function ENTRY:Init()
	self:SetFont("skeet_text")
	self:SetTall(20)
	self:SetTextColor(skeet.Text)
	self:SetCursorColor(skeet.Text)
	self:SetHighlightColor(skeet.Accent)
	self:SetPaintBackground(false)
end

local function OwnerForm(pnl)
	local p = pnl:GetParent()
	while IsValid(p) do
		if p.IsSkeetForm then return p end
		p = p:GetParent()
	end
end

-- typing needs the keyboard; the rest of the time it stays with the game
function ENTRY:OnGetFocus()
	local f = OwnerForm(self)
	if IsValid(f) then f:SetKeyboardInputEnabled(true) end
end

function ENTRY:OnLoseFocus()
	local f = OwnerForm(self)
	if IsValid(f) then f:SetKeyboardInputEnabled(false) end
end

function ENTRY:Paint(w, h)
	Rect(1, 1, w - 2, h - 2, Color(25, 25, 25))
	Outline(0, 0, w, h, Color(0, 0, 0))
	Outline(1, 1, w - 2, h - 2, self:HasFocus() and Color(65, 65, 65) or Color(50, 50, 50))
	if self:GetText() == "" and self.Hint then
		draw.SimpleText(self.Hint, "skeet_text", 6, h / 2, Color(100, 100, 100), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	self:DrawTextEntryText(self:GetTextColor(), self:GetHighlightColor(), self:GetCursorColor())
end

vgui.Register("SkeetEntry", ENTRY, "DTextEntry")

local COMBO = {}

function COMBO:Init()
	self:SetFont("skeet_text")
	self:SetTextColor(skeet.Text)
	self:SetTall(20)
end

function COMBO:Paint(w, h)
	Rect(1, 1, w - 2, h - 2, Color(28, 28, 28))
	Outline(0, 0, w, h, Color(0, 0, 0))
	Outline(1, 1, w - 2, h - 2, self:IsHovered() and Color(65, 65, 65) or Color(50, 50, 50))
end

function COMBO:OpenMenu(...)
	self.BaseClass.OpenMenu(self, ...)
	if not IsValid(self.Menu) then return end
	self.Menu.Paint = function(m, w, h)
		Rect(0, 0, w, h, Color(25, 25, 25))
		Outline(0, 0, w, h, Color(0, 0, 0))
	end
	for _, opt in ipairs(self.Menu:GetCanvas():GetChildren()) do
		if opt.SetFont then
			opt:SetFont("skeet_text")
			opt:SetTextColor(skeet.Text)
			opt.Paint = function(o, w, h)
				if o:IsHovered() then Rect(0, 0, w, h, Color(40, 40, 40)) end
			end
		end
	end
end

vgui.Register("SkeetCombo", COMBO, "DComboBox")

-- ============================================================================
-- the panel
-- ============================================================================

local function HasAccess(ply)
	if not IsValid(ply) then return false end
	if ply:IsSuperAdmin() then return true end
	local group = ply:GetUserGroup()
	if group == "owner" or group == "founder" or group == "developer" then return true end
	if CAMI and CAMI.UsergroupInherits then
		local ok, inherits = pcall(CAMI.UsergroupInherits, group, "superadmin")
		if ok and inherits then return true end
	end
	return false
end

local function Send(group, action, target, arg)
	net.Start("zc_abuse_action")
		net.WriteString(group)
		net.WriteString(action)
		net.WriteEntity(IsValid(target) and target or NULL)
		net.WriteString(arg and tostring(arg) or "")
	net.SendToServer()

	-- refresh the "now / next" line once the server has handled a round change
	if group == "round" then
		timer.Simple(0.3, function()
			net.Start("zc_abuse_modes")
			net.SendToServer()
		end)
	end
end

ZC_AbuseSend = Send -- used by the sub-windows in cl_zc_abuse_sub.lua

local Panel
local selected -- chosen player

local function Button(parent, label, onPress)
	local b = parent:Add("SkeetButton")
	b.Label = label
	b.OnPress = onPress
	return b
end

-- lays out buttons in a grid inside a group box
local function ButtonGrid(parent, cols, defs)
	local grid = parent:Add("DPanel")
	grid:Dock(TOP)
	grid:DockMargin(0, 4, 0, 0)
	grid.Paint = nil
	local rows = math.ceil(#defs / cols)
	grid:SetTall(rows * 26)

	local buttons = {}
	for i, def in ipairs(defs) do
		buttons[i] = Button(grid, def[1], def[2])
	end

	grid.PerformLayout = function(g, w, h)
		local bw = (w - (cols - 1) * 4) / cols
		for i, b in ipairs(buttons) do
			local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
			b:SetPos(math.floor(c * (bw + 4)), r * 26)
			b:SetSize(math.floor(bw), 22)
		end
	end
	return grid, buttons
end

local function BuildPlayerList(list)
	list:Clear()
	local players = player.GetAll()
	table.sort(players, function(a, b) return a:Nick():lower() < b:Nick():lower() end)

	local cv = GetConVar("frac_admin_hide_owners")
	local noOwners = cv ~= nil and cv:GetBool() and hg.IsOwnerAccount ~= nil

	for _, ply in ipairs(players) do
		if noOwners and hg.IsOwnerAccount(ply) then
			if selected == ply then selected = nil end
			continue
		end
		local row = list:Add("SkeetButton")
		row:Dock(TOP)
		row:DockMargin(0, 0, 0, 3)
		row.Think = function(r)
			if not IsValid(ply) then r:Remove() return end
			r.Label = ply:Nick() .. (ply:Alive() and "" or "  [dead]")
			r.Highlight = selected == ply
		end
		row.OnPress = function() selected = ply end
	end
end

local function OpenPanel()
	if IsValid(Panel) then Panel:Remove() return end

	local frame = vgui.Create("SkeetForm")
	Panel = frame
	frame.Title = "abuse"
	frame:SetSize(780, math.min(936, ScrH() - 40))
	frame:Center()
	frame:FracPopup()
	frame.OnKeyCodePressed = function(f, key)
		if key == KEY_ESCAPE then f:Remove() end
	end

	local columns = frame:Add("DPanel")
	columns:Dock(FILL)
	columns.Paint = nil

	-- left: self
	local left = columns:Add("SkeetGroupBox")
	left.Title = "Self"
	left:Dock(LEFT)
	left:SetWide(200)
	left:DockMargin(0, 0, 8, 0)

	local me = LocalPlayer()
	local checks = {
		{"God mode", "god", function() return me:HasGodMode() end},
		{"Noclip", "noclip", function() return me:GetMoveType() == MOVETYPE_NOCLIP end},
		{"Invisible", "invisible", function() return me:GetNoDraw() end},
		{"Infinite ammo", "infammo", function() return me:GetNWBool("zc_infammo", false) end},
		{"No fall damage", "nofall", function() return me:GetNWBool("zc_nofall", false) end},
	}
	for _, def in ipairs(checks) do
		local cb = left:Add("SkeetCheckbox")
		cb.Label = def[1]
		cb:Dock(TOP)
		cb:DockMargin(0, 4, 0, 2)
		cb.Checked = def[3]()
		cb.OnToggle = function() Send("self", def[2]) end
	end

	local function SelfSlider(title, action, min, max, value, decimals, suffix, top)
		local s = left:Add("SkeetSlider")
		s.Title = title
		s.Min, s.Max, s.Value, s.Decimals, s.Suffix = min, max, value, decimals, suffix
		s:Dock(TOP)
		s:DockMargin(-10, top or 2, -10, 2)
		s.OnRelease = function(_, v) Send("self", action, nil, v) end
		return s
	end
	SelfSlider("Speed", "speed", 0.25, 5, 1, 2, "x", 10)
	SelfSlider("Gravity", "gravity", 0.1, 2, 1, 2, "x")
	SelfSlider("Jump power", "jump", 0, 1000, me:GetJumpPower(), 0, "")
	SelfSlider("Size", "scale", 0.3, 3, me:GetModelScale(), 2, "x")

	ButtonGrid(left, 1, {
		{"Heal myself", function() Send("self", "heal") end},
		{"Respawn myself", function() Send("self", "respawn") end},
		{"Teleport to aim", function() Send("self", "tpaim") end},
		{"Refill ammo", function() Send("self", "ammo") end},
		{"Strip myself", function() Send("self", "strip") end},
		{"Reset myself", function() Send("self", "reset") end},
	})

	local giveSelf = left:Add("SkeetEntry")
	giveSelf:Dock(TOP)
	giveSelf:DockMargin(0, 8, 0, 0)
	giveSelf.Hint = "weapon class"
	ButtonGrid(left, 1, {
		{"Give to myself", function() Send("self", "give", nil, giveSelf:GetText()) end},
	})

	-- middle: players
	local mid = columns:Add("SkeetGroupBox")
	mid.Title = "Players"
	mid:Dock(LEFT)
	mid:SetWide(200)
	mid:DockMargin(0, 0, 8, 0)

	local scroll = mid:Add("DScrollPanel")
	scroll:Dock(FILL)
	scroll:DockMargin(0, 4, 0, 0)
	local bar = scroll:GetVBar()
	bar:SetWide(6)
	bar:SetHideButtons(true)
	bar.Paint = function(b, w, h) Rect(0, 0, w, h, Color(25, 25, 25)) end
	bar.btnGrip.Paint = function(b, w, h) Rect(0, 0, w, h, Color(60, 60, 60)) Outline(0, 0, w, h, color_black) end
	BuildPlayerList(scroll)

	local refresh = Button(mid, "Refresh list", function() BuildPlayerList(scroll) end)
	refresh:Dock(BOTTOM)
	refresh:DockMargin(0, 4, 0, 0)

	local cvOwners = GetConVar("frac_admin_hide_owners")
	if cvOwners then
		local hideOwners = mid:Add("SkeetCheckbox")
		hideOwners.Label = "Hide owner / co-owner"
		hideOwners:Dock(BOTTOM)
		hideOwners:DockMargin(0, 6, 0, 2)
		hideOwners.Checked = cvOwners:GetBool()
		hideOwners.OnToggle = function(_, on)
			cvOwners:SetBool(on)
			BuildPlayerList(scroll)
		end
	end

	-- right: actions on the selected player, then round controls
	local right = columns:Add("DPanel")
	right:Dock(FILL)
	right.Paint = nil

	local act = right:Add("SkeetGroupBox")
	act.Title = "Selected player"
	act:Dock(TOP)
	act:SetTall(384)

	local nameLine = act:Add("DLabel")
	nameLine:Dock(TOP)
	nameLine:SetFont("skeet_text")
	nameLine:SetTall(16)
	nameLine.Think = function(l)
		l:SetText(IsValid(selected) and ("> " .. selected:Nick()) or "> nobody selected")
		l:SetTextColor(IsValid(selected) and skeet.Accent or skeet.TextOff)
	end

	local function T(action) return function() if IsValid(selected) then Send("target", action, selected) end end end
	local _, targetButtons = ButtonGrid(act, 3, {
		{"Heal", T("heal")}, {"Slay", T("slay")}, {"Respawn", T("respawn")},
		{"Ragdoll", T("ragdoll")}, {"Freeze", T("freeze")}, {"Slap", T("slap")},
		{"Bring", T("bring")}, {"Goto", T("goto")}, {"Send to aim", T("tpaim")},
		{"Swap places", T("swap")}, {"Ignite", T("ignite")}, {"Launch", T("launch")},
		{"Explode", T("explode")}, {"Rocket", T("rocket")}, {"Blind", T("blind")},
		{"Strip weapons", T("strip")}, {"Refill ammo", T("ammo")}, {"God", T("god")},
		{"Invisible", T("invisible")}, {"Shrink", T("shrink")}, {"Grow", T("grow")},
		{"Mute voice", T("mute")}, {"Gag chat", T("gag")}, {"Fake", T("fake")},
		{"Vomit blood", T("bloodvomit")}, {"Extinguish", T("extinguish")}, {"Clear burns", T("unburn")},
		{"Kick...", function() if IsValid(selected) and ZC_AbuseSub then ZC_AbuseSub.Kick(selected) end end},
		{"Ban...", function() if IsValid(selected) and ZC_AbuseSub then ZC_AbuseSub.Ban(selected) end end},
		{"Copy SteamID", function() if IsValid(selected) then SetClipboardText(selected:SteamID()) chat.AddText(skeet.Accent, "[abuse] ", skeet.Text, "copied " .. selected:SteamID()) end end},
		{"Black figure", T("figure")}, {"Implode", T("implode")},
	})
	for _, b in ipairs(targetButtons) do
		local think = b.Think
		b.Think = function(s)
			s.ButtonEnabled = IsValid(selected)
			if think then think(s) end
		end
	end

	local giveRow = act:Add("DPanel")
	giveRow:Dock(TOP)
	giveRow:DockMargin(0, 4, 0, 0)
	giveRow:SetTall(22)
	giveRow.Paint = nil
	local giveEntry = giveRow:Add("SkeetEntry")
	giveEntry:Dock(FILL)
	giveEntry:DockMargin(0, 1, 4, 1)
	giveEntry.Hint = "weapon class"
	local giveBtn = Button(giveRow, "Give", function()
		if IsValid(selected) then Send("target", "give", selected, giveEntry:GetText()) end
	end)
	giveBtn:Dock(RIGHT)
	giveBtn:SetWide(70)

	-- body: limb picker + organism actions on the selected player
	local body = right:Add("SkeetGroupBox")
	body.Title = "Body"
	body:Dock(TOP)
	body:SetTall(204)
	body:DockMargin(0, 8, 0, 0)

	local limb = "rarm"
	local limbDefs = {{"L arm", "larm"}, {"R arm", "rarm"}, {"L leg", "lleg"}, {"R leg", "rleg"}}
	local limbGrid = {}
	for i, def in ipairs(limbDefs) do
		limbGrid[i] = {def[1], function() limb = def[2] end}
	end
	local _, limbButtons = ButtonGrid(body, 4, limbGrid)
	for i, b in ipairs(limbButtons) do
		b.Think = function(s) s.Highlight = limb == limbDefs[i][2] end
	end

	local function L(action) return function() if IsValid(selected) then Send("target", action, selected, limb) end end end
	local _, bodyButtons = ButtonGrid(body, 3, {
		{"Break limb", L("breaklimb")}, {"Dislocate", L("dislocate")}, {"Amputate", L("amputate")},
		{"Amputate all", function() if IsValid(selected) then Send("target", "amputate", selected, "all") end end},
		{"Break spine", T("spine")}, {"Concuss", T("concuss")},
		{"Lobotomize", T("lobotomize")}, {"Knock out", T("knockout")}, {"Fix body", T("fixbody")},
		{"Break all limbs", T("breakall")}, {"Cause pain", T("pain")}, {"Drain blood", T("drainblood")},
		{"Make drunk", T("drunk")}, {"Shock", T("shock")}, {"Wake up", T("wakeup")},
	})
	for _, b in ipairs(bodyButtons) do
		b.Think = function(s) s.ButtonEnabled = IsValid(selected) end
	end

	local round = right:Add("SkeetGroupBox")
	round.Title = "Round"
	round:Dock(FILL)
	round:DockMargin(0, 8, 0, 0)

	ButtonGrid(round, 3, {
		{"End round", function() Send("round", "endround") end},
		{"Respawn dead", function() Send("round", "respawnall") end},
		{"Heal everyone", function() Send("round", "healall") end},
		{"Clean up map", function() Send("round", "cleanup") end},
		{"Clear decals", function() Send("round", "decals") end},
		{"Bring everyone", function() Send("round", "bringall") end},
		{"Freeze all", function() Send("round", "freezeall") end},
		{"Unfreeze all", function() Send("round", "unfreezeall") end},
		{"Strip everyone", function() Send("round", "stripall") end},
		{"Kill everyone", function() Send("round", "killall") end},
		{"Unmute all", function() Send("round", "unmuteall") end},
		{"Restart map", function() Send("round", "restartmap") end},
		{"Player stats...", function() if ZC_AbuseSub then ZC_AbuseSub.Stats() end end},
		{"Mode queue...", function() if ZC_AbuseSub then ZC_AbuseSub.Queue() end end},
		{"Reroll queue", function() Send("round", "rerollqueue") end},
		{"Commands...", function() if ZC_AbuseSub and ZC_AbuseSub.Commands then ZC_AbuseSub.Commands() end end},
	})

	local nextRow = round:Add("DPanel")
	nextRow:Dock(TOP)
	nextRow:DockMargin(0, 6, 0, 0)
	nextRow:SetTall(22)
	nextRow.Paint = nil
	local combo = nextRow:Add("SkeetCombo")
	combo:Dock(FILL)
	combo:DockMargin(0, 1, 4, 1)
	combo:SetValue("next round...")
	frame.ModeCombo = combo
	local function Picked()
		local text, data = combo:GetSelected()
		return data or text
	end
	local nowBtn = Button(nextRow, "Play now", function()
		local key = Picked()
		if key then Send("round", "playnow", nil, key) end
	end)
	nowBtn:Dock(RIGHT)
	nowBtn:SetWide(64)
	local setBtn = Button(nextRow, "Set next", function()
		local key = Picked()
		if key then Send("round", "nextround", nil, key) end
	end)
	setBtn:Dock(RIGHT)
	setBtn:DockMargin(0, 0, 4, 0)
	setBtn:SetWide(64)

	-- what the server says is running and coming next (refreshed after every pick)
	local status = round:Add("DLabel")
	status:Dock(TOP)
	status:DockMargin(0, 6, 0, 0)
	status:SetFont("skeet_text")
	status:SetTall(16)
	status:SetTextColor(skeet.TextOff)
	status:SetText("now: ...   next: ...")
	frame.ModeStatus = status

	local ts = round:Add("SkeetSlider")
	ts.Title = "Time scale"
	ts.Min, ts.Max, ts.Value, ts.Decimals, ts.Suffix = 0.1, 2, game.GetTimeScale(), 2, "x"
	ts:Dock(TOP)
	ts:DockMargin(-10, 4, -10, 2)
	ts.OnRelease = function(_, v) Send("round", "timescale", nil, v) end

	local annRow = round:Add("DPanel")
	annRow:Dock(TOP)
	annRow:DockMargin(0, 4, 0, 0)
	annRow:SetTall(22)
	annRow.Paint = nil
	local annEntry = annRow:Add("SkeetEntry")
	annEntry:Dock(FILL)
	annEntry:DockMargin(0, 1, 4, 1)
	annEntry.Hint = "announcement"
	local annBtn = Button(annRow, "Announce", function()
		local text = string.Trim(annEntry:GetText())
		if text ~= "" then Send("round", "announce", nil, text) annEntry:SetText("") end
	end)
	annBtn:Dock(RIGHT)
	annBtn:SetWide(70)

	-- extras such as the owner's hidden "logs" button (lua/homigrad/adminlog/cl_adminlog.lua)
	hook.Run("ZC_AdminMenuBuilt", frame, "abuse")

	net.Start("zc_abuse_modes")
	net.SendToServer()
end

net.Receive("zc_abuse_modes", function()
	local current = net.ReadString()
	local nextMode = net.ReadString()
	local count = net.ReadUInt(8)
	if not IsValid(Panel) then return end

	if IsValid(Panel.ModeStatus) then
		Panel.ModeStatus:SetText("now: " .. (current ~= "" and current or "?") .. "   next: " .. (nextMode ~= "" and nextMode or "random"))
	end

	local combo = Panel.ModeCombo
	if not IsValid(combo) or combo.Filled then return end -- keep the user's selection on refreshes
	combo.Filled = true
	combo:Clear()
	combo:SetValue("next round...")
	for i = 1, count do
		local name = net.ReadString()
		combo:AddChoice(name, name)
	end
end)

-- F6, replacing zcity's admin menu for superadmins (cl_modeselect_menu.lua checks this)
ZC_AbuseHasAccess = HasAccess
ZC_OpenAbusePanel = OpenPanel
ZC_AbuseMainPanel = function() return Panel end -- sub-windows open beside it

-- edge-detected so it also works in singleplayer, ignored while typing or in the menu
local OPEN_KEY = KEY_F6
local wasDown = false
hook.Add("Think", "zc_abuse_panel_key", function()
	local down = input.IsKeyDown(OPEN_KEY)
	if down and not wasDown then
		local focus = vgui.GetKeyboardFocus()
		-- typing in chat or another menu: ignore; inside this panel F6 still closes it
		local typing = IsValid(focus) and not (IsValid(Panel) and (focus == Panel or Panel:IsOurChild(focus)))
		if not gui.IsGameUIVisible() and not typing and HasAccess(LocalPlayer()) then
			OpenPanel() -- toggles
		end
	end
	wasDown = down
end)

concommand.Add("zc_abuse", function(ply)
	if HasAccess(ply) then OpenPanel() end
end)

---------------------------------------------------------------------------
-- Announcements: a banner that drops in at the top of the screen with the
-- sender's Steam picture and name, the message decoding in, then lifts away.
---------------------------------------------------------------------------
do
	local function AU(n) return math.floor(n * ScrH() / 1080) end
	local function AnnFonts()
		local face = (hg and hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
		surface.CreateFont("FracAnn_Cap", { font = face, size = math.max(10, AU(14)), weight = 600, antialias = true, extended = true })
		surface.CreateFont("FracAnn_Name", { font = face, size = math.max(12, AU(22)), weight = 600, antialias = true, extended = true })
		surface.CreateFont("FracAnn_Text", { font = face, size = math.max(14, AU(30)), weight = 400, antialias = true, extended = true })
	end
	AnnFonts()
	hook.Add("OnScreenSizeChanged", "FracAnnounce_Fonts", AnnFonts)

	local queue, cur, avatar = {}, nil, nil

	net.Receive("frac_announce", function()
		local ply = net.ReadEntity()
		local id64 = net.ReadString()
		local name = net.ReadString()
		local text = net.ReadString()
		queue[#queue + 1] = { ply = ply, id64 = id64, name = name, text = text }
	end)

	local function Wrap(text, font, maxW)
		surface.SetFont(font)
		local lines, line = {}, ""
		for word in string.gmatch(text, "%S+") do
			local try = line == "" and word or (line .. " " .. word)
			if surface.GetTextSize(try) > maxW and line ~= "" then
				lines[#lines + 1] = line
				line = word
			else
				line = try
			end
		end
		if line ~= "" then lines[#lines + 1] = line end
		return lines
	end
	local function Ease(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end

	local function Begin(a)
		a.start = RealTime()
		a.dur = math.Clamp(4.5 + #a.text * 0.05, 5, 14)
		local maxW = AU(760)
		a.lines = Wrap(a.text, "FracAnn_Text", maxW)
		a.sc = {}
		for i, l in ipairs(a.lines) do
			if hg and hg.FracScramble then
				a.sc[i] = hg.FracScramble(l)
				if hg.FracScrambleStart then hg.FracScrambleStart(a.sc[i], 0.35 + i * 0.12, 0.6) end
			end
		end
		surface.SetFont("FracAnn_Text")
		local tw = 0
		for _, l in ipairs(a.lines) do tw = math.max(tw, (surface.GetTextSize(l))) end
		surface.SetFont("FracAnn_Name")
		tw = math.max(tw, (surface.GetTextSize(a.name)) + AU(140))
		a.textW = tw
		if not IsValid(avatar) then
			avatar = vgui.Create("AvatarImage")
			avatar:SetPaintedManually(true)
			avatar:SetMouseInputEnabled(false)
		end
		avatar:SetSize(AU(72), AU(72))
		if IsValid(a.ply) and a.ply:IsPlayer() then avatar:SetPlayer(a.ply, 128)
		elseif a.id64 ~= "" then avatar:SetSteamID(a.id64, 128) end
		surface.PlaySound("buttons/button17.wav")
	end

	hook.Add("DrawOverlay", "FracAnnounce_Draw", function()
		local now = RealTime()
		if not cur and #queue > 0 then
			cur = table.remove(queue, 1)
			Begin(cur)
		end
		if not cur then return end
		local t = now - cur.start
		if t > cur.dur + 0.55 then cur = nil return end
		local k = Ease(t / 0.45) * (1 - Ease((t - cur.dur) / 0.5))

		local sw = ScrW()
		local pad, as = AU(18), AU(72)
		surface.SetFont("FracAnn_Cap")
		local _, capH = surface.GetTextSize("A")
		surface.SetFont("FracAnn_Name")
		local _, nameH = surface.GetTextSize("A")
		surface.SetFont("FracAnn_Text")
		local _, lh = surface.GetTextSize("A")
		local textH = capH + nameH + AU(10) + #cur.lines * lh
		local bw = math.Clamp(cur.textW + as + pad * 3, AU(520), AU(980))
		local bh = math.max(as, textH) + pad * 2
		local x = math.floor(sw / 2 - bw / 2)
		local y = math.floor(AU(22) - (1 - k) * (bh + AU(40)))

		-- shadow, panel, rules growing out from the middle
		for i = 3, 1, -1 do
			surface.SetDrawColor(0, 0, 0, 40 * k)
			surface.DrawRect(x - i * 2, y + i * 3, bw + i * 4, bh)
		end
		surface.SetDrawColor(8, 8, 9, 235 * k)
		surface.DrawRect(x, y, bw, bh)
		local rw = bw * Ease(t / 0.7)
		surface.SetDrawColor(240, 240, 240, 200 * k)
		surface.DrawRect(math.floor(sw / 2 - rw / 2), y, math.floor(rw), 1)
		surface.SetDrawColor(240, 240, 240, 60 * k)
		surface.DrawRect(math.floor(sw / 2 - rw / 2), y + bh - 1, math.floor(rw), 1)
		-- time left, burning down along the bottom
		local left = math.Clamp(1 - t / cur.dur, 0, 1)
		surface.SetDrawColor(240, 240, 240, 140 * k)
		surface.DrawRect(x, y + bh - 2, math.floor(bw * left), 1)

		-- the sender's picture
		local ax, ay = x + pad, y + math.floor((bh - as) / 2)
		if IsValid(avatar) then
			avatar:SetPos(ax, ay)
			avatar:SetAlpha(255 * k)
			avatar:PaintManual()
		end
		surface.SetDrawColor(240, 240, 240, 120 * k)
		surface.DrawOutlinedRect(ax - 1, ay - 1, as + 2, as + 2, 1)

		-- who, then what they said
		local tx = ax + as + pad
		local ty = y + math.floor((bh - textH) / 2)
		draw.SimpleText("ANNOUNCEMENT", "FracAnn_Cap", tx, ty, Color(140, 140, 140, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		surface.SetFont("FracAnn_Cap")
		local cw = surface.GetTextSize("ANNOUNCEMENT")
		surface.SetDrawColor(140, 140, 140, 120 * k)
		surface.DrawRect(tx + cw + AU(10), ty + math.floor(capH / 2), math.max(0, (x + bw - pad) - (tx + cw + AU(10))), 1)
		ty = ty + capH
		draw.SimpleText(cur.name, "FracAnn_Name", tx, ty, Color(235, 235, 235, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		ty = ty + nameH + AU(10)
		for i, l in ipairs(cur.lines) do
			local s = cur.sc[i] and hg.FracScrambleText and hg.FracScrambleText(cur.sc[i]) or l
			draw.SimpleText(s, "FracAnn_Text", tx + 1, ty + 2, Color(0, 0, 0, 200 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText(s, "FracAnn_Text", tx, ty, Color(250, 250, 250, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			ty = ty + lh
		end
	end)
end
