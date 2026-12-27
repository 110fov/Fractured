-- ============================================================================
-- F6 admin abuse panel. Superadmins see all of it, admins and operators only what
-- their rank may do (autorun/sh_zc_abuse_ranks.lua).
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

-- horizontal 3-stop gradient line, drawn in 4px steps
local function GradientLine(x, y, w, darker)
	local c = skeet.Gradient
	local k = darker and 0.5 or 1
	for i = 0, w - 1, 4 do
		local t = i / math.max(w - 1, 1)
		local a, b, f
		if t < 0.5 then a, b, f = c[1], c[2], t * 2 else a, b, f = c[2], c[3], (t - 0.5) * 2 end
		surface.SetDrawColor(Lerp(f, a.r, b.r) * k, Lerp(f, a.g, b.g) * k, Lerp(f, a.b, b.b) * k)
		surface.DrawRect(x + i, y, math.min(4, w - i), 1)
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

local function HasAccess(ply) return hg.F6Level(ply) >= 1 end
local function ICan(group, action) return hg.F6Can(LocalPlayer(), group, action) end

local function Send(group, action, target, arg)
	net.Start("zc_abuse_action")
		net.WriteString(group)
		net.WriteString(action)
		net.WriteEntity(IsValid(target) and target or NULL)
		net.WriteString(arg and tostring(arg) or "")
	net.SendToServer()

	-- refresh the "now / next" line once the server has handled a round change
	if group == "round" and ICan("round", "nextround") then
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

-- ----------------------------------------------------------------------------
-- The entries. Every one belongs to a category and a section; the page and the
-- search are both built from this list.
--   kind: nil = button, "check", "slider", "custom"
--   need: only works with a player selected
--   act:  what it asks the server for, {group, action}; who may not do that does not see it
--         (SelfDo, T, L, R and Slider say so themselves)
--   desc: shown in the line at the bottom while the mouse is over it
-- ----------------------------------------------------------------------------
local CATEGORIES = {
	{"me", "Me"}, {"powers", "Player powers"}, {"heal", "Healing"}, {"hurt", "Injuries"},
	{"punish", "Punish"}, {"tele", "Teleport"}, {"items", "Items"}, {"mod", "Moderation"},
	{"round", "Rounds"}, {"world", "Server"}, {"test", "Test commands"},
}
local CATEGORY_NAME = {}
for _, c in ipairs(CATEGORIES) do CATEGORY_NAME[c[1]] = c[2] end

local page = "me" -- remembered while you play
local limb = "rarm"
local giveTo = "me"
local LIMBS = {{"Left arm", "larm"}, {"Right arm", "rarm"}, {"Left leg", "lleg"}, {"Right leg", "rleg"},
	{"Left hand", "lhand"}, {"Right hand", "rhand"}, {"Left foot", "lfoot"}, {"Right foot", "rfoot"}}
local function Dose(what) return function() if IsValid(selected) then Send("target", "dose", selected, what) end end end

local function TellMe(text) chat.AddText(skeet.Accent, "[abuse] ", skeet.Text, text) end

local ACTS = {} -- function -> {group, action}
local function Act(group, action, fn) ACTS[fn] = {group, action} return fn end
local function SelfDo(action) return Act("self", action, function() Send("self", action) end) end
local function T(action) return Act("target", action, function() if IsValid(selected) then Send("target", action, selected) end end) end
local function L(action) return Act("target", action, function() if IsValid(selected) then Send("target", action, selected, limb) end end) end
local function R(action) return Act("round", action, function() Send("round", action) end) end
local function MyFlag(name) return function() local p = LocalPlayer() return IsValid(p) and p:GetNWBool(name, false) end end
local function Flag(name) return function() return IsValid(selected) and selected:GetNWBool(name, false) end end

local function Slider(cat, section, label, group, action, min, max, value, decimals, suffix, desc)
	return {cat, section, label, nil, desc, kind = "slider", act = {group, action}, need = group == "target", min = min, max = max, value = value,
		decimals = decimals, suffix = suffix, release = function(v)
			if group == "target" then
				if IsValid(selected) then Send("target", action, selected, v) end
			else
				Send(group, action, nil, v)
			end
		end}
end

local function JumpOf(p) return IsValid(p) and p:GetNWFloat("zc_jumpmul", 1) * (DEFAULT_JUMP_POWER or 200) or 200 end

local ENTRIES = {
	-- me
	{"me", "Toggles", "God mode", SelfDo("god"), "Nothing can hurt you: no damage, wounds, bleeding or pain.", kind = "check", state = MyFlag("zc_god")},
	{"me", "Toggles", "Noclip", SelfDo("noclip"), "Fly through everything.", kind = "check", state = function() return LocalPlayer():GetMoveType() == MOVETYPE_NOCLIP and not IsValid(LocalPlayer().FakeRagdoll) end},
	{"me", "Toggles", "Invisible", SelfDo("invisible"), "Nobody sees you or what you hold.", kind = "check", state = MyFlag("zc_invisible")},
	{"me", "Toggles", "Infinite ammo", SelfDo("infammo"), "The gun in your hands never runs empty.", kind = "check", state = MyFlag("zc_infammo")},
	{"me", "Toggles", "No fall damage", SelfDo("nofall"), "You land softly from any height.", kind = "check", state = MyFlag("zc_nofall")},
	Slider("me", "Movement and size", "Speed", "self", "speed", 0.25, 5, function() return LocalPlayer():GetLaggedMovementValue() end, 2, "x", "How fast you move."),
	Slider("me", "Movement and size", "Jump power", "self", "jump", 0, 1000, function() return JumpOf(LocalPlayer()) end, 0, "", "How high you jump. 200 is normal."),
	Slider("me", "Movement and size", "Gravity", "self", "gravity", 0.1, 2, function() local v = LocalPlayer():GetGravity() return v > 0 and v or 1 end, 2, "x", "Lower means floatier jumps."),
	Slider("me", "Movement and size", "Size", "self", "scale", 0.3, 3, function() return LocalPlayer():GetModelScale() end, 2, "x", "How big you are."),
	{"me", "Quick actions", "Heal myself", SelfDo("heal"), "Full health, every wound gone."},
	{"me", "Quick actions", "Respawn myself", SelfDo("respawn"), "Spawns you again."},
	{"me", "Quick actions", "Reset myself", SelfDo("reset"), "Speed, gravity, jump, size and all toggles back to normal."},
	{"me", "Quick actions", "Refill ammo", SelfDo("ammo"), "Full magazines and spare ammo for your weapons."},
	{"me", "Quick actions", "Strip myself", SelfDo("strip"), "Takes away all your weapons."},
	{"me", "Quick actions", "Teleport to aim", SelfDo("tpaim"), "Puts you where you are looking."},

	-- powers for the selected player
	{"powers", "Toggles", "God mode", T("god"), "No damage, wounds, bleeding or pain for them.", need = true, on = Flag("zc_god")},
	{"powers", "Toggles", "Invisible", T("invisible"), "Nobody sees them.", need = true, on = Flag("zc_invisible")},
	{"powers", "Toggles", "Infinite ammo", T("infammo"), "Their gun never runs empty.", need = true, on = Flag("zc_infammo")},
	{"powers", "Size", "Shrink", T("shrink"), "Half size. Press again for normal.", need = true},
	{"powers", "Size", "Grow", T("grow"), "Nearly double size. Press again for normal.", need = true},
	{"powers", "Size", "Reset player", T("reset"), "Speed, gravity, jump, size and toggles back to normal.", need = true},
	Slider("powers", "Movement", "Speed", "target", "speed", 0.25, 5, function() return IsValid(selected) and selected:GetLaggedMovementValue() or 1 end, 2, "x", "How fast they move."),
	Slider("powers", "Movement", "Jump power", "target", "jump", 0, 1000, function() return JumpOf(selected) end, 0, "", "How high they jump. 200 is normal."),
	Slider("powers", "Movement", "Gravity", "target", "gravity", 0.1, 2, function() return 1 end, 2, "x", "Lower means floatier jumps."),

	-- healing
	{"heal", "Selected player", "Heal", T("heal"), "Full health, every wound gone.", need = true, words = "health"},
	{"heal", "Selected player", "Fix body", T("fixbody"), "Mends bones, limbs and organs.", need = true},
	{"heal", "Selected player", "Wake up", T("wakeup"), "Ends unconsciousness, shock and pain and stands them up.", need = true},
	{"heal", "Selected player", "Extinguish", T("extinguish"), "Puts out the fire on them.", need = true},
	{"heal", "Selected player", "Clear burns", T("unburn"), "Puts them out and removes the burn marks.", need = true},
	{"heal", "Selected player", "Respawn", T("respawn"), "Spawns them again, dead or alive.", need = true, words = "revive"},
	{"heal", "Everyone", "Heal everyone", R("healall"), "Heals every living player."},
	{"heal", "Everyone", "Respawn dead", R("respawnall"), "Spawns every dead player who is not a spectator.", words = "revive"},

	-- injuries
	{"hurt", "Limb", "Limb", nil, "The limb the three buttons below work on.", kind = "custom", act = {"target", "breaklimb"}, build = "limbs", tall = 48, words = "arm leg hand foot"},
	{"hurt", "Limb", "Break limb", L("breaklimb"), "Breaks the chosen limb.", need = true, words = "bone fracture"},
	{"hurt", "Limb", "Dislocate", L("dislocate"), "Pops the chosen joint out.", need = true},
	{"hurt", "Limb", "Amputate", L("amputate"), "Takes the chosen limb off.", need = true, words = "cut"},
	{"hurt", "Limb", "Break all limbs", T("breakall"), "Both arms and both legs.", need = true},
	{"hurt", "Limb", "Amputate torso", function() if IsValid(selected) then Send("target", "amputate", selected, "torso") end end, "Splits them in half at the waist.", need = true, act = {"target", "amputate"}, words = "cut half rip"},
	{"hurt", "Limb", "Amputate all", function() if IsValid(selected) then Send("target", "amputate", selected, "all") end end, "Both arms and both legs come off.", need = true, act = {"target", "amputate"}},
	{"hurt", "Limb", "Break spine", T("spine"), "One part of the spine per press, three in total.", need = true},
	{"hurt", "Head", "Concuss", T("concuss"), "A hard knock to the head: flash, ringing, stumbling.", need = true},
	{"hurt", "Head", "Lobotomize", T("lobotomize"), "10% brain damage per press.", need = true, words = "brain damage"},
	{"hurt", "Head", "Knock out", T("knockout"), "Unconscious for about 12 seconds.", need = true, words = "unconscious sleep"},
	{"hurt", "Body", "Cause pain", T("pain"), "A wave of pain.", need = true},
	{"hurt", "Body", "Shock", T("shock"), "Puts them into shock.", need = true},
	{"hurt", "Body", "Drain blood", T("drainblood"), "Takes 1500 ml of blood per press.", need = true},
	{"hurt", "Body", "Vomit blood", T("bloodvomit"), "They throw up blood.", need = true},
	{"hurt", "Drink and drugs", "Make drunk", T("drunk"), "Swaying, slurring, stumbling.", need = true, words = "alcohol beer"},
	{"hurt", "Drink and drugs", "Blackout drunk", Dose("blackout"), "So much that they fall over and pass out.", need = true, act = {"target", "dose"}, words = "alcohol beer"},
	{"hurt", "Drink and drugs", "Overdose: heroin", Dose("heroin"), "Nods off, stops breathing.", need = true, act = {"target", "dose"}, words = "drug opioid"},
	{"hurt", "Drink and drugs", "Overdose: fentanyl", Dose("fentanyl"), "The same, much faster.", need = true, act = {"target", "dose"}, words = "drug opioid"},
	{"hurt", "Drink and drugs", "Overdose: oxymorphone", Dose("oxymorphone"), "Slow breath, then none.", need = true, act = {"target", "dose"}, words = "drug opioid"},
	{"hurt", "Drink and drugs", "Overdose: thebaine", Dose("thebaine"), "Cramps and convulsions.", need = true, act = {"target", "dose"}, words = "drug seizure"},
	{"hurt", "Drink and drugs", "Ketamine", Dose("ketamine"), "Numb, slow and far away.", need = true, act = {"target", "dose"}, words = "drug high"},
	{"hurt", "Drink and drugs", "Ketamine: k-hole", Dose("khole"), "They lie down and see themselves from above.", need = true, act = {"target", "dose"}, words = "drug high"},
	{"hurt", "Drink and drugs", "Sober up", Dose("sober"), "Takes all of it out of them.", need = true, act = {"target", "dose"}, words = "drug heal"},

	-- punish
	{"punish", "Playful", "Slap", T("slap"), "Knocks them a few steps away.", need = true},
	{"punish", "Playful", "Launch", T("launch"), "Throws them high into the air.", need = true},
	{"punish", "Playful", "Ragdoll", T("ragdoll"), "Drops them; press again to stand them up.", need = true},
	{"punish", "Playful", "Fake", T("fake"), "Drops them; they get up on their own.", need = true, words = "ragdoll fall"},
	{"punish", "Playful", "Blind", T("blind"), "Black screen for about 8 seconds.", need = true},
	{"punish", "Playful", "Black figure", T("figure"), "Only they see it: a figure that screams and runs at them.", need = true, words = "scare"},
	{"punish", "Hold", "Freeze", T("freeze"), "They can't move. Press again to let go.", need = true, on = function() return IsValid(selected) and selected:IsFrozen() end},
	{"punish", "Hold", "Strip weapons", T("strip"), "Leaves them with bare hands.", need = true},
	{"punish", "Hold", "Ignite", T("ignite"), "Sets them on fire for 6 seconds.", need = true, words = "burn fire"},
	{"punish", "Deadly", "Slay", T("slay"), "Kills them.", need = true, words = "kill"},
	{"punish", "Deadly", "Explode", T("explode"), "Blows them up. Hurts people nearby.", need = true, words = "kill bomb"},
	{"punish", "Deadly", "Rocket", T("rocket"), "Shoots them up, then blows them up.", need = true, words = "kill"},
	{"punish", "Deadly", "Implode", T("implode"), "Crushes them from the inside.", need = true, words = "kill"},
	{"punish", "Deadly", "Pigeons", T("pigeons"), "A flock carries them up and tears them apart.", need = true, words = "kill birds limbs"},

	-- teleport
	{"tele", "Me", "Teleport to aim", SelfDo("tpaim"), "Puts you where you are looking.", words = "tp"},
	{"tele", "Me", "Go to player", T("goto"), "Puts you behind the selected player.", need = true, words = "goto tp"},
	{"tele", "Selected player", "Bring", T("bring"), "Puts them in front of you.", need = true, words = "tp"},
	{"tele", "Selected player", "Send to aim", T("tpaim"), "Puts them where you are looking.", need = true, words = "tp"},
	{"tele", "Selected player", "Swap places", T("swap"), "You two change places.", need = true, words = "tp"},
	{"tele", "Everyone", "Bring everyone", R("bringall"), "Puts all living players around you.", words = "tp"},

	-- items
	{"items", "Give", "Give to", nil, "Who gets the item you press below.", kind = "custom", act = {"target", "give"}, build = "giveto", tall = 22, words = "weapon"},
	{"items", "Give", "Find an item", nil, "Type a name or class, then press the item to give it.", kind = "custom", act = {"target", "give"}, build = "items", tall = 322, words = "weapon give class"},
	{"items", "Ammo and weapons", "Refill their ammo", T("ammo"), "Full magazines and spare ammo.", need = true},
	{"items", "Ammo and weapons", "Refill my ammo", SelfDo("ammo"), "Full magazines and spare ammo."},
	{"items", "Ammo and weapons", "Strip weapons", T("strip"), "Leaves them with bare hands.", need = true},

	-- moderation
	{"mod", "Selected player", "Mute voice", T("mute"), "Nobody hears their microphone.", need = true, on = Flag("zc_muted")},
	{"mod", "Selected player", "Gag chat", T("gag"), "Their chat messages reach nobody.", need = true, on = Flag("zc_gagged")},
	{"mod", "Selected player", "Copy SteamID", function() if IsValid(selected) then SetClipboardText(selected:SteamID()) TellMe("copied " .. selected:SteamID()) end end, "Puts it on your clipboard.", need = true},
	{"mod", "Selected player", "Kick...", function() if IsValid(selected) and ZC_AbuseSub then ZC_AbuseSub.Kick(selected) end end, "Asks for a reason first.", need = true, act = {"target", "kick"}},
	{"mod", "Selected player", "Ban...", function() if IsValid(selected) and ZC_AbuseSub then ZC_AbuseSub.Ban(selected) end end, "Asks for a reason and a length first.", need = true, act = {"target", "ban"}},
	{"mod", "Everyone", "Unmute all", R("unmuteall"), "Ends every voice mute and chat gag."},
	{"mod", "Everyone", "Player stats...", function() if ZC_AbuseSub then ZC_AbuseSub.Stats() end end, "XP, level, money, karma and kills of every player.", words = "xp level karma", act = {"menu", "stats"}},

	-- rounds
	{"round", "Next round", "Next round", nil, "Pick a mode, then set it as next or start it now.", kind = "custom", act = {"round", "nextround"}, build = "modes", tall = 44, words = "mode gamemode play now set next"},
	{"round", "Next round", "Mode queue...", function() if ZC_AbuseSub then ZC_AbuseSub.Queue() end end, "Reorder, add and remove the coming modes.", words = "gamemode", act = {"menu", "queue"}},
	{"round", "Next round", "Reroll queue", R("rerollqueue"), "A new random list of modes.", words = "gamemode"},
	{"round", "This round", "End round", R("endround"), "Ends the running round now."},
	{"round", "This round", "Respawn dead", R("respawnall"), "Spawns every dead player who is not a spectator."},
	{"round", "This round", "Kill everyone", R("killall"), "Everyone except you."},

	-- server
	{"world", "Map", "Clean up map", R("cleanup"), "Puts the map back as it was at the start."},
	{"world", "Map", "Clear decals", R("decals"), "Removes blood and bullet marks for everyone.", words = "blood"},
	{"world", "Map", "Restart map", R("restartmap"), "Loads the map again. Everyone reconnects."},
	{"world", "Everyone", "Freeze all", R("freezeall"), "Everyone except you."},
	{"world", "Everyone", "Unfreeze all", R("unfreezeall"), "Lets everyone move again."},
	{"world", "Everyone", "Strip everyone", R("stripall"), "Everyone except you is left with bare hands."},
	Slider("world", "Time", "Time scale", "round", "timescale", 0.1, 2, function() return game.GetTimeScale() end, 2, "x", "Slow motion below 1, fast above."),
	{"world", "Announcement", "Announce", nil, "A banner on everyone's screen.", kind = "custom", act = {"round", "announce"}, build = "announce", tall = 22, words = "message banner"},
}

-- the test commands join the list (cl_zc_abuse_sub.lua keeps them)
local allEntries, entriesFor
local function AllEntries()
	-- (a rank can change while you play)
	local level = hg.F6Level(LocalPlayer())
	if allEntries and entriesFor == level then return allEntries end
	allEntries, entriesFor = {}, level
	for _, e in ipairs(ENTRIES) do
		local act = e.act or ACTS[e[4]]
		if not act or ICan(act[1], act[2]) then allEntries[#allEntries + 1] = e end
	end
	for _, group in ipairs(ICan("menu", "test") and ZC_AbuseSub and ZC_AbuseSub.CommandGroups or {}) do
		for _, cmd in ipairs(group[2]) do
			allEntries[#allEntries + 1] = {"test", group[1], cmd, function()
				RunConsoleCommand(cmd)
				TellMe("ran " .. cmd)
			end, "Runs it. Right click copies it, so you can add arguments in the console.", copy = cmd}
		end
	end
	for _, e in ipairs(allEntries) do
		e.find = string.lower(table.concat({CATEGORY_NAME[e[1]], e[2], e[3], e[5] or "", e.words or ""}, " "))
	end
	return allEntries
end

local function SlimScroll(parent)
	local scroll = parent:Add("DScrollPanel")
	local bar = scroll:GetVBar()
	bar:SetWide(6)
	bar:SetHideButtons(true)
	bar.Paint = function(b, w, h) Rect(0, 0, w, h, Color(25, 25, 25)) end
	bar.btnGrip.Paint = function(b, w, h) Rect(0, 0, w, h, Color(60, 60, 60)) Outline(0, 0, w, h, color_black) end
	return scroll
end

local function PlainRow(parent)
	local r = parent:Add("DPanel")
	r.Paint = nil
	return r
end

local itemList -- every weapon that has a name, sorted
local function Items()
	if itemList then return itemList end
	itemList = {}
	for _, w in ipairs(weapons.GetList()) do
		local class, name = w.ClassName, w.PrintName
		if isstring(class) and not string.find(class, "_base", 1, true) and (w.Spawnable or w.AdminSpawnable or w.AdminOnly) then
			name = isstring(name) and name ~= "" and language.GetPhrase(name) or class
			itemList[#itemList + 1] = {class = class, name = name, find = string.lower(name .. " " .. class)}
		end
	end
	table.sort(itemList, function(a, b) return a.name:lower() < b.name:lower() end)
	return itemList
end

local function GiveItem(class)
	if giveTo == "player" then
		if IsValid(selected) then Send("target", "give", selected, class) else TellMe("select a player first") end
	else
		Send("self", "give", nil, class)
	end
end

-- rows that are more than one button
local CUSTOM = {}

function CUSTOM.limbs(row)
	for i, def in ipairs(LIMBS) do
		local b = Button(row, def[1], function() limb = def[2] end)
		b.Think = function(s) s.Highlight = limb == def[2] end
	end
	row.PerformLayout = function(r, w, h)
		local kids = r:GetChildren()
		local bw = (w - 12) / 4
		for i, b in ipairs(kids) do b:SetPos(math.floor((i - 1) % 4 * (bw + 4)), math.floor((i - 1) / 4) * 26) b:SetSize(math.floor(bw), 22) end
	end
end

function CUSTOM.giveto(row)
	local a = Button(row, "Give to me", function() giveTo = "me" end)
	local b = Button(row, "Give to selected player", function() giveTo = "player" end)
	a.Think = function(s) s.Highlight = giveTo == "me" end
	b.Think = function(s) s.Highlight = giveTo == "player" end
	row.PerformLayout = function(r, w)
		local bw = math.floor((w - 4) / 2)
		a:SetPos(0, 0) a:SetSize(bw, 22)
		b:SetPos(bw + 4, 0) b:SetSize(bw, 22)
	end
end

function CUSTOM.items(row)
	local entry = row:Add("SkeetEntry")
	entry:Dock(TOP)
	entry.Hint = "item name or class"
	local list = SlimScroll(row)
	list:Dock(FILL)
	list:DockMargin(0, 5, 0, 0)
	local function Fill()
		list:Clear()
		local needle = string.lower(string.Trim(entry:GetText()))
		local shown = 0
		for _, it in ipairs(Items()) do
			if needle == "" or string.find(it.find, needle, 1, true) then
				shown = shown + 1
				if shown > 150 then break end
				local b = Button(list, it.name .. "   " .. it.class, function() GiveItem(it.class) end)
				b:Dock(TOP)
				b:DockMargin(0, 0, 4, 3)
			end
		end
		-- a class that is no listed weapon can still be typed in full
		if shown == 0 and needle ~= "" then
			local b = Button(list, "give class: " .. needle, function() GiveItem(needle) end)
			b:Dock(TOP)
			b:DockMargin(0, 0, 4, 3)
		end
	end
	entry:SetUpdateOnType(true)
	entry.OnValueChange = Fill
	Fill()
end

function CUSTOM.modes(row, frame)
	local top = PlainRow(row)
	top:Dock(TOP)
	top:SetTall(22)
	local combo = top:Add("SkeetCombo")
	combo:Dock(FILL)
	combo:DockMargin(0, 1, 4, 1)
	combo:SetValue("next round...")
	frame.ModeCombo = combo
	local function Picked()
		local text, data = combo:GetSelected()
		return data or text
	end
	local nowBtn = Button(top, "Play now", function()
		local key = Picked()
		if key then Send("round", "playnow", nil, key) end
	end)
	nowBtn:Dock(RIGHT)
	nowBtn:SetWide(90)
	local setBtn = Button(top, "Set next", function()
		local key = Picked()
		if key then Send("round", "nextround", nil, key) end
	end)
	setBtn:Dock(RIGHT)
	setBtn:DockMargin(0, 0, 4, 0)
	setBtn:SetWide(90)

	-- what the server says is running and coming next (refreshed after every pick)
	local status = row:Add("DLabel")
	status:Dock(TOP)
	status:DockMargin(0, 5, 0, 0)
	status:SetFont("skeet_text")
	status:SetTall(16)
	status:SetTextColor(skeet.TextOff)
	status:SetText("now: ...   next: ...")
	frame.ModeStatus = status

	net.Start("zc_abuse_modes")
	net.SendToServer()
end

function CUSTOM.announce(row)
	local entry = row:Add("SkeetEntry")
	entry:Dock(FILL)
	entry:DockMargin(0, 1, 4, 1)
	entry.Hint = "announcement"
	local function Say()
		local text = string.Trim(entry:GetText())
		if text ~= "" then Send("round", "announce", nil, text) entry:SetText("") end
	end
	entry.OnEnter = Say
	local b = Button(row, "Announce", Say)
	b:Dock(RIGHT)
	b:SetWide(110)
end

local TALL = {check = 18, slider = 36}
local SPAN = {check = 2, slider = 3, custom = 6} -- of 6 columns

local function BuildEntry(box, e, frame)
	local kind = e.kind
	local p
	if kind == "check" then
		p = box:Add("SkeetCheckbox")
		p.Label = e[3]
		p.Checked = e.state() and true or false
		local hold = 0
		p.OnToggle = function() e[4]() hold = RealTime() + 0.6 end
		p.Think = function(s) if RealTime() > hold then s.Checked = e.state() and true or false end end
	elseif kind == "slider" then
		p = box:Add("SkeetSlider")
		p.Title = e[3]
		p.Min, p.Max, p.Decimals, p.Suffix = e.min, e.max, e.decimals, e.suffix
		p.Value = math.Clamp(e.value() or 1, e.min, e.max)
		p.OnRelease = function(_, v) e.release(v) end
	elseif kind == "custom" then
		p = PlainRow(box)
		CUSTOM[e.build](p, frame)
	else
		p = Button(box, e[3], e[4])
		p.Think = function(s)
			s.ButtonEnabled = not e.need or IsValid(selected)
			s.Highlight = e.on ~= nil and e.on() or false
		end
		if e.copy then
			p.DoRightClick = function()
				SetClipboardText(e.copy)
				TellMe("copied " .. e.copy)
			end
		end
	end
	p.EntrySpan = SPAN[kind] or 2
	p.EntryTall = e.tall or TALL[kind] or 22
	p.EntryDesc = e[5]
	p.EntryNeed = e.need
	return p
end

-- the items of a section flow left to right over six columns
local function LayoutSection(box, w)
	local inner = w - 24
	local col, y, rowTall = 0, 18, 0
	for _, p in ipairs(box.Entries) do
		if col + p.EntrySpan > 6 then col, y, rowTall = 0, y + rowTall + 5, 0 end
		local unit = (inner + 4) / 6
		p:SetPos(math.floor(12 + col * unit), y)
		p:SetSize(math.floor(p.EntrySpan * unit - 4), p.EntryTall)
		col = col + p.EntrySpan
		rowTall = math.max(rowTall, p.EntryTall)
	end
	local tall = y + rowTall + 10
	if box:GetTall() ~= tall then box:SetTall(tall) end
end

local function BuildPage(frame, needle)
	local scroll = frame.Content
	scroll:Clear()
	scroll:GetVBar():SetScroll(0)
	frame.ModeCombo, frame.ModeStatus = nil, nil

	local words = {}
	for w in string.gmatch(needle, "%S+") do words[#words + 1] = w end
	local searching = #words > 0
	local counts, sections, order, total = {}, {}, {}, 0
	-- the page you had open last may be one your rank does not have
	local there
	for _, e in ipairs(AllEntries()) do if e[1] == page then there = true break end end
	if not there and AllEntries()[1] then page = AllEntries()[1][1] end
	for _, e in ipairs(AllEntries()) do
		local hit = true
		for _, w in ipairs(words) do
			if not string.find(e.find, w, 1, true) then hit = false break end
		end
		if hit then counts[e[1]] = (counts[e[1]] or 0) + 1 end
		if hit and (searching or e[1] == page) then
			local key = searching and (CATEGORY_NAME[e[1]] .. " / " .. e[2]) or e[2]
			local box = sections[key]
			if not box then
				box = scroll:Add("SkeetGroupBox")
				box.Title = key
				box.Entries = {}
				box:Dock(TOP)
				box:DockMargin(0, 0, 6, 8)
				box.PerformLayout = function(b, w) LayoutSection(b, w) end
				sections[key] = box
				order[#order + 1] = box
			end
			box.Entries[#box.Entries + 1] = BuildEntry(box, e, frame)
			total = total + 1
		end
	end
	frame.Counts = counts
	frame.Searching = searching
	frame.Found = total

	-- items can be found from the main search as well
	if searching and #needle >= 3 and ICan("target", "give") then
		local box, n
		for _, it in ipairs(Items()) do
			if string.find(it.find, needle, 1, true) then
				if not box then
					box = scroll:Add("SkeetGroupBox")
					box.Title = "Items / give"
					box.Entries = {}
					box:Dock(TOP)
					box:DockMargin(0, 0, 6, 8)
					box.PerformLayout = function(b, w) LayoutSection(b, w) end
					order[#order + 1] = box
					n = 0
				end
				n = n + 1
				if n > 30 then break end
				box.Entries[n] = BuildEntry(box, {"items", "Give", it.name, function() GiveItem(it.class) end, "Gives " .. it.class .. " to " .. (giveTo == "player" and "the selected player." or "you."), }, frame)
				frame.Found = frame.Found + 1
			end
		end
	end

	-- the sections come in one after the other
	for i, box in ipairs(order) do
		box:SetAlpha(0)
		box:AlphaTo(255, 0.14, math.min((i - 1) * 0.03, 0.2))
	end
	scroll:InvalidateLayout()
end

local function OpenPanel()
	if IsValid(Panel) then Panel:Remove() return end

	local frame = vgui.Create("SkeetForm")
	Panel = frame
	local level = hg.F6Level(LocalPlayer())
	frame.Title = level >= 3 and "abuse" or level == 2 and "admin" or "operator"
	frame:SetSize(math.min(960, ScrW() - 20), math.min(680, ScrH() - 40))
	frame:Center()
	frame:FracPopup()
	frame.OnKeyCodePressed = function(f, key)
		if key == KEY_ESCAPE then f:Remove() end
	end
	frame.Counts = {}

	-- search over everything
	local search = frame:Add("SkeetEntry")
	search:Dock(TOP)
	search:DockMargin(0, 0, 0, 8)
	search:SetTall(24)
	search.Hint = level >= 3 and "search everything: jump, heal, ammo, a weapon, a test command..." or "search: bring, freeze, mute, kick..."
	search:SetUpdateOnType(true)

	-- what the entry under the mouse does
	local info = frame:Add("DLabel")
	info:Dock(BOTTOM)
	info:DockMargin(2, 6, 0, 0)
	info:SetFont("skeet_text")
	info:SetTall(16)
	info:SetText("")
	info.Think = function(l)
		local text, col = nil, skeet.Text
		local h = vgui.GetHoveredPanel()
		for _ = 1, 4 do
			if not IsValid(h) or text then break end
			if h.EntryDesc then
				text = h.EntryDesc
				if h.EntryNeed and not IsValid(selected) then text, col = "Select a player on the left first.   " .. text, skeet.TextOff end
			end
			h = h:GetParent()
		end
		if not text then
			text = frame.Searching and (frame.Found .. " found") or ("selected: " .. (IsValid(selected) and selected:Nick() or "nobody"))
			col = skeet.TextOff
		end
		if l:GetText() ~= text then l:SetText(text) end
		l:SetTextColor(col)
	end

	-- players
	local left = frame:Add("SkeetGroupBox")
	left.Title = "Players"
	left:Dock(LEFT)
	left:SetWide(190)
	left:DockMargin(0, 0, 8, 0)
	local players = SlimScroll(left)
	players:Dock(FILL)
	players:DockMargin(0, 4, 0, 0)
	BuildPlayerList(players)

	local refresh = Button(left, "Refresh list", function() BuildPlayerList(players) end)
	refresh:Dock(BOTTOM)
	refresh:DockMargin(0, 4, 0, 0)

	local cvOwners = GetConVar("frac_admin_hide_owners")
	if cvOwners then
		local hideOwners = left:Add("SkeetCheckbox")
		hideOwners.Label = "Hide owner / co-owner"
		hideOwners:Dock(BOTTOM)
		hideOwners:DockMargin(0, 6, 0, 2)
		hideOwners.Checked = cvOwners:GetBool()
		hideOwners.OnToggle = function(_, on)
			cvOwners:SetBool(on)
			BuildPlayerList(players)
		end
	end

	-- categories
	local rail = frame:Add("SkeetGroupBox")
	rail.Title = "Categories"
	rail:Dock(LEFT)
	rail:SetWide(160)
	rail:DockMargin(0, 0, 8, 0)
	local has, first = {}, true
	for _, e in ipairs(AllEntries()) do has[e[1]] = true end
	for _, c in ipairs(CATEGORIES) do
		if not has[c[1]] then continue end
		local b = Button(rail, c[2], function()
			page = c[1]
			search:SetText("")
			BuildPage(frame, "")
		end)
		b:Dock(TOP)
		b:DockMargin(0, first and 4 or 0, 0, 4)
		first = false
		b:SetTall(26)
		b.Think = function(s)
			s.Highlight = not frame.Searching and page == c[1]
			s.Label = frame.Searching and (c[2] .. "  (" .. (frame.Counts[c[1]] or 0) .. ")") or c[2]
		end
		-- a bar slides in on the chosen one
		b.PaintOver = function(s, w, h)
			s.Mark = Lerp(math.min(FrameTime() * 14, 1), s.Mark or 0, s.Highlight and 1 or 0)
			if s.Mark > 0.02 then
				local mh = math.floor((h - 4) * s.Mark)
				Rect(2, math.floor((h - mh) / 2), 2, mh, skeet.Accent)
			end
		end
	end

	frame.Content = SlimScroll(frame)
	frame.Content:Dock(FILL)

	search.OnValueChange = function(_, text) BuildPage(frame, string.lower(string.Trim(text or ""))) end
	frame.Search = search
	BuildPage(frame, "")

	-- extras such as the owner's hidden "logs" button (lua/homigrad/adminlog/cl_adminlog.lua)
	hook.Run("ZC_AdminMenuBuilt", frame, "abuse")
end

-- jump power and soft landings, predicted (the server runs the same in sv_zc_abusepanel.lua)
hook.Add("Move", "zc_abuse_move", function(t, mv)
	local mul = t:GetNWFloat("zc_jumpmul", 1)
	if mul ~= 1 then t:SetJumpPower(t:GetJumpPower() * mul) end
	if t:GetNWBool("zc_nofall", false) and t:GetMoveType() == MOVETYPE_WALK then
		local v = mv:GetVelocity()
		if v.z < -260 then
			local from = mv:GetOrigin()
			local tr = util.TraceLine({ start = from, endpos = from + Vector(0, 0, v.z * FrameTime() * 3 - 8), filter = t, mask = MASK_PLAYERSOLID })
			if tr.Hit then v.z = -220 mv:SetVelocity(v) end
		end
	end
end)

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

-- F6, replacing zcity's admin menu for everybody who has this one (cl_modeselect_menu.lua checks this)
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
