--made by mrrp :3

local maxLength = GetConVar("zchat_maxmessagelength")

local NoDrop = CreateClientConVar("zchat_dropcharacters", 1, true, false, "Play the character dropping animation when erasing text", 0, 1)
local ShowTextBoxInactive = CreateClientConVar("zchat_showtextboxinactive", 1, true, false, "Showing your text in textbox while chat is turned off", 0, 1)

local function CallbackBind(self, callback)
	return function(_, ...)
		return callback(self, ...)
	end
end

local function PaintMarkupOverride(text, font, x, y, color, alignX, alignY, alpha)
	alpha = alpha or 255

	surface.SetFont(font)
	local function Piece(piece, at)
		-- background for easier reading
		surface.SetTextPos(at + 1, y + 1)
		surface.SetTextColor(0, 0, 0, alpha)
		surface.DrawText(piece)

		surface.SetTextPos(at, y)
		surface.SetTextColor(color.r, color.g, color.b, alpha)
		surface.DrawText(piece)
	end
	if hg.Emoji and hg.Emoji.Has(text) then hg.Emoji.Text(text, x, y, alpha, Piece) else Piece(text, x) end
end

local PANEL = {}

function PANEL:Init()
	self.text = ""
	self.alpha = 0
	self.fadeDelay = 15
	self.fadeDuration = 5
	self.yAnimDuration = 1

	self.yAnim = 5
end

function PANEL:SetMarkup(text)
	self.text = text

	self.markup = hg.markup.Parse(self.text, self:GetWide())
	self.markup.onDrawText = PaintMarkupOverride

	self:SetTall(self.markup:GetHeight() + (self.gifTall or 0))

	timer.Simple(self.fadeDelay, function()
		if (!IsValid(self)) then
			return
		end

		self:CreateAnimation(self.fadeDuration, {
			index = 3,
			target = {alpha = 0}
		})
	end)

	self:CreateAnimation(self.yAnimDuration, {
		index = 4,
		target = {yAnim = 0},
		easing = "outQuint"
	})

	self:CreateAnimation(0.5, {
		index = 3,
		target = {alpha = 255},
	})
end

function PANEL:PerformLayout(width, height)
	if not self.markup or self.markupWide ~= width then
		self.markupWide = width
		self.markup = hg.markup.Parse(self.text, width)
		self.markup.onDrawText = PaintMarkupOverride
	end

	self:SetTall(self.markup:GetHeight() + (self.gifTall or 0))
end

-- a GIF somebody linked (cl_gifs.lua): it opens up under the text once it is there
function PANEL:Think()
	if not self.gif then return end
	local tall = hg.ChatGifs.Tall(self.gif)
	if tall == self.gifTall then return end
	local bar = IsValid(hg.chat) and hg.chat.history:GetVBar()
	local atEnd = bar and (!hg.chat:GetActive() or bar.Scroll >= bar.CanvasSize - 2)
	self.gifTall = tall
	self:SetTall(self.markup:GetHeight() + tall)
	if atEnd then hg.chat.toEnd = RealTime() + 0.1 end
end

function PANEL:OnMousePressed(key)
	if key == MOUSE_LEFT and self.gif and select(2, self:CursorPos()) > self.markup:GetHeight() then hg.ChatGifs.Click(self.gif) end
end

function PANEL:OnRemove()
	if self.gif then hg.ChatGifs.Remove(self.gif) end
end

function PANEL:Paint(width, height)
	local newAlpha

	if (hg.chat:GetActive()) then
		newAlpha = math.max(hg.chat.alpha, self.alpha)
	else
		newAlpha = self.alpha - (255 - hg.chat.realAlpha)
	end

	DisableClipping(true)
		local chatboxX, chatboxY = hg.chat:GetPos()
		local wide, tall = hg.chat:GetSize()

		render.SetScissorRect(chatboxX, chatboxY, chatboxX + wide, chatboxY + tall, true)
			self.markup:draw(0, self.yAnim, nil, nil, newAlpha)
			if self.gif then hg.ChatGifs.Draw(self.gif, 0, self.markup:GetHeight() + self.yAnim, newAlpha) end
		render.SetScissorRect(0, 0, 0, 0, false)
	DisableClipping(false)
end

vgui.Register("zChatMessage", PANEL, "Panel")

PANEL = {}

DEFINE_BASECLASS("DTextEntry")

function PANEL:Init()
	self:SetFont("zChatFont")
	self:SetUpdateOnType(true)
	self:SetHistoryEnabled(true)

	self.History = hg.chat.messageHistory
	self.droppedCharacters = {}

	self.prevText = ""

	self:SetTextColor(color_white)

	self:SetPaintBackground(false)

	self.m_bLoseFocusOnClickAway = false
end

function PANEL:AllowInput(newCharacter)
	local text = self:GetText()
	local maxLen = math.max(maxLength:GetInt(), text:find("https?://") and 500 or 0) -- (links to a GIF are long)

	-- we can't check for the proper length using utf-8 since AllowInput is called for single bytes instead of full characters
	if (string.len(text .. newCharacter) > maxLen) then
		surface.PlaySound("common/talk.wav")
		return true
	end
end

function PANEL:Think()
	local text = self:GetText()
	local maxLen = math.max(maxLength:GetInt(), text:find("https?://") and 500 or 0)

	if (text:utf8len() > maxLen) then
		local newText = text:utf8sub(0, maxLen)

		self:SetText(newText)
		self:SetCaretPos(newText:utf8len())
	end
end

local gradient_l = hg.GradMat("vgui/gradient-l")

function PANEL:Paint(w, h)
	surface.SetDrawColor(43, 31, 31, 100)
	surface.DrawRect(0, 0, w, h)

	-- surface.SetDrawColor(137, 137, 137, 150)
	-- surface.SetMaterial(gradient_l)
	-- surface.DrawTexturedRect(0, 0, w * 0.9, h)

	for k, v in ipairs(self.droppedCharacters) do
		local text = v.text

		v.velocityY = v.velocityY + (5 * FrameTime())
		v.y = v.y + v.velocityY

		v.x = v.x + v.velocityX

		v.alpha = v.alpha - FrameTime() * 750

		DisableClipping(true)
			surface.SetTextColor(150, 150, 150, v.alpha)
			surface.SetTextPos(v.x, v.y)
			surface.SetFont("zChatFont")
			surface.DrawText(text)
		DisableClipping(false)

		if v.alpha <= 0 then
			table.remove(self.droppedCharacters, k)
		end
	end

	if ShowTextBoxInactive:GetBool() and !hg.chat:GetActive() and self.prevText != "" then
		DisableClipping(true)
		surface.SetAlphaMultiplier(1)
			surface.SetTextColor(150, 150, 150, 55)
			surface.SetTextPos(0, 0)
			surface.SetFont("zChatFont")
			surface.DrawText(self.prevText)
		surface.SetAlphaMultiplier(0)
		DisableClipping(false)
	end

	BaseClass.Paint(self, w, h)
end

function PANEL:OnValueChange(text)
	local prevText = self.prevText

	if NoDrop:GetBool() then
		local len1, len2 = string.utf8len(prevText), string.utf8len(text)

		if len1 > len2 then
			local droppedText = string.utf8sub(prevText, self:GetCaretPos() + 1, self:GetCaretPos() + (len1 - len2))

			local droppedChars = string.Explode(utf8.charpattern, droppedText)
			for k, v in ipairs(droppedChars) do
				local data = {}
				data.text = v

				surface.SetFont("zChatFont")
				-- local tw1 = surface.GetTextSize(text)
				local tw2 = surface.GetTextSize(v)

				data.x = tw2 * (self:GetCaretPos())

				-- local panelWide = self:GetWide()

				-- if data.x > panelWide then
				-- 	data.x = data.x - (data.x - panelWide)
				-- end

				data.y = 8

				data.velocityX = math.Rand(-0.1, 0.1)
				data.velocityY = -1

				data.alpha = 255

				table.insert(self.droppedCharacters, data)
			end
		end
	end

	self.prevText = text
end

vgui.Register("zChatboxEntry", PANEL, "DTextEntry")

PANEL = {}

AccessorFunc(PANEL, "bActive", "Active", FORCE_BOOL)
AccessorFunc(PANEL, "realAlpha", "RealAlpha", FORCE_BOOL)

function PANEL:Init()
	hg.chat = self

	self.entries = {}
	self.messageHistory = {}

	self.alpha = 255
	self.realAlpha = 255

	self:SetSize(ScrW() * 0.3, ScrH() * 0.2)
	self:SetPos(ScrW() * 0.02, ScrH() * 0.67) --six seven!!!!!!!!!!

	local entryPanel = self:Add("Panel")
	entryPanel:SetZPos(1)
	entryPanel:Dock(BOTTOM)
	entryPanel:DockMargin(4, 0, 4, 4)

	self.entry = entryPanel:Add("zChatboxEntry")
	self.entry:Dock(FILL)
	-- self.entry.OnValueChange = ix.util.Bind(self, self.OnTextChanged)
	-- self.entry.OnKeyCodeTyped = ix.util.Bind(self, self.OnKeyCodeTyped)
	self.entry.OnEnter = CallbackBind(self, self.OnMessageSent)

	-- the face at the end of the line opens the emoji (cl_emoji.lua)
	local face = entryPanel:Add("DButton")
	self.face = face
	face:SetText("")
	face:Dock(RIGHT)
	face:SetWide(entryPanel:GetTall() + 4)
	face:SetTooltip("Emoji")
	face.k, face.nr, face.turn = 0, 0, -10
	face.Paint = function(btn, w, h)
		local K, E = hg.Kit, hg.Emoji
		if not K or not E or not self.bActive then return end
		local open = IsValid(E.panel) and E.panel.want == 1
		local hot = btn:IsHovered() or open
		-- another face every time it is pointed at
		if btn:IsHovered() and not btn.was then
			btn.nr, btn.turn = math.random(0, 60), RealTime()
			surface.PlaySound("ui/buttonrollover.wav")
		end
		btn.was = btn:IsHovered()
		btn.k = K.To(btn.k, hot and 1 or 0, 14)
		local pop = 1 - math.Clamp((RealTime() - btn.turn) / 0.16, 0, 1)
		local size = h * (0.74 + 0.2 * btn.k) * (1 - 0.35 * pop)
		if E.Ready() then E.Draw(btn.nr, w / 2 - size / 2, h / 2 - size / 2, size, 150 + 105 * btn.k)
		else draw.SimpleText(":)", "zChatFont", w / 2, h / 2, Color(200, 196, 188), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
	end
	face.DoClick = function()
		if not hg.Emoji then return end
		surface.PlaySound("ui/buttonclick.wav")
		local x, y = face:LocalToScreen(0, 0)
		hg.Emoji.Open(nil, math.max(x + face:GetWide() - hg.Kit.U(448), 8), y - hg.Kit.U(8), function(e)
			local entry = self.entry
			local text, at = entry:GetText(), entry:GetCaretPos()
			local before, after = text:utf8sub(1, at), text:utf8sub(at + 1)
			if at == 0 then before, after = "", text end
			local put = ":" .. e.name .. ":"
			if (text .. put):utf8len() > maxLength:GetInt() then surface.PlaySound("common/talk.wav") return end
			entry:SetText(before .. put .. after)
			entry.prevText = before .. put .. after
			entry:SetCaretPos(at + #put)
			if not input.IsShiftDown() then entry:RequestFocus() end
		end)
		if IsValid(hg.Emoji.panel) then hg.Emoji.panel:MakePopup() hg.Emoji.panel:SetKeyboardInputEnabled(true) end
	end

	self.history = self:Add("DScrollPanel")
	self.history:Dock(FILL)
	self.history:DockMargin(4, 2, 4, 4)

	self:SetActive(false)
end

local gradient_d = hg.GradMat("vgui/gradient-d")
local gray = Color(255, 255, 255, 100)
local black = Color(0, 0, 0, 200)

function PANEL:Paint(w, h)
	-- Fractured: faint light wash (was a pulsing red gradient), dark glass, hairline
	surface.SetDrawColor(255, 255, 255, 10)
	surface.SetMaterial(gradient_d)
	surface.DrawTexturedRect(0, h * 0.5, w, h * 0.5)

	surface.SetDrawColor(8, 8, 9, 200)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(255, 255, 255, 26)
	surface.DrawOutlinedRect(0, 0, w, h, 1)

	surface.SetAlphaMultiplier(1)
		self.history:PaintManual()
		local bar = self.history:GetVBar()
		bar:SetAlpha(self:GetAlpha())
	surface.SetAlphaMultiplier(self:GetAlpha() / 255)

	DisableClipping(true)
		draw.SimpleText("Hold left ALT and press ENTER to whisper", "zChatFontSmall", 5, h * 1.01 + 1, black)
		draw.SimpleText("Hold left ALT and press ENTER to whisper", "zChatFontSmall", 4, h * 1.01, gray)

		if LocalPlayer().organism and LocalPlayer().organism.otrub  then
			draw.SimpleText("Your messages are currently not visible to anyone.", "zChatFontSmall", ScrW() * 0.3 + 1, h * 1.01 + 1, black, TEXT_ALIGN_RIGHT)
			draw.SimpleText("Your messages are currently not visible to anyone.", "zChatFontSmall", ScrW() * 0.3, h * 1.01, gray, TEXT_ALIGN_RIGHT)
		end
	DisableClipping(false)

	if self.bActive then
		self:SetAlpha(self.alpha - (255 - self.realAlpha))
	end
end

function PANEL:Think()
	-- a GIF has just made the list longer: stay at the end of it
	if self.toEnd then
		local bar = self.history:GetVBar()
		bar:SetScroll(bar.CanvasSize)
		if RealTime() > self.toEnd then self.toEnd = nil end
	end
end

function PANEL:SetActive(bActive, bRemovePrev)
	if hg.Emoji and !bActive then hg.Emoji.Close() end
	if (bActive) then
		self:SetAlpha(255)
		self.hgNoTransition = true -- chat runs its own alpha (cl_frac_menu_transitions)
		self:MakePopup()
		self.entry:RequestFocus()

		input.SetCursorPos(self:LocalToScreen(10, self:GetTall() + 10))

		hook.Run("StartChat")
	else
		self:SetAlpha(0)
		self:SetMouseInputEnabled(false)
		self:SetKeyboardInputEnabled(false)
		-- fractured: let go of keyboard focus. The hidden text box kept it,
		-- and kept eating Backspace (and arrows) typed into the ~ console.
		if IsValid(self.entry) then self.entry:KillFocus() end
		self:KillFocus()

		if bRemovePrev then
			self.entry:SetText("")
			self.entry.prevText = ""
		end

		gui.EnableScreenClicker(false)

		hook.Run("FinishChat")
	end

	self.bActive = bActive

	local bar = self.history:GetVBar()
	bar:SetScroll(bar.CanvasSize)
end

function PANEL:AnimateAlpha(newAlpha)
	self:CreateAnimation(1, {
		index = 1,
		target = {alpha = newAlpha},
	})
end

function PANEL:AnimateRealAlpha(newAlpha)
	self:CreateAnimation(1, {
		index = 2,
		target = {realAlpha = newAlpha},
	})
end

function PANEL:SetRealAlpha(alpha)
	self.realAlpha = alpha
end

function PANEL:OnMessageSent()
	local text = self.entry:GetText()

	if (text:find("%S")) then
		local lastEntry = hg.chat.messageHistory[#hg.chat.messageHistory]

		-- only add line to textentry history if it isn't the same message
		if (lastEntry != text) then
			if (#hg.chat.messageHistory >= 20) then
				table.remove(hg.chat.messageHistory, 1)
			end

			hg.chat.messageHistory[#hg.chat.messageHistory + 1] = text
		end

		net.Start("zChatMessage")
			net.WriteString(text)
		net.SendToServer()
	end

	self:SetActive(false, true)
end

function PANEL:AddLine(elements)
	local buffer = {
		"<font=zChatFont>"
	}

	buffer = hook.Run("ModifyMessageBuffer", buffer, CHAT_SPEAKER) or buffer

	-- GIF links and emoji, only in what people write
	local gif
	if IsValid(CHAT_SPEAKER) then
		for i, v in ipairs(elements) do
			if isstring(v) then
				if hg.Emoji then v = hg.Emoji.In(v, true) end
				if hg.ChatGifs and !gif then v, gif = hg.ChatGifs.Take(v) end
				elements[i] = v
			end
		end
	end

	for _, v in ipairs(elements) do
		if (type(v) == "IMaterial") then
			local texture = v:GetName()

			if (texture) then
				buffer[#buffer + 1] = string.format("<img=%s,%dx%d> ", texture, v:Width(), v:Height())
			end
		elseif (istable(v) and v.r and v.g and v.b) then
			buffer[#buffer + 1] = string.format("<color=%d,%d,%d>", v.r, v.g, v.b)
		elseif (type(v) == "Player") then
			local color = team.GetColor(v:Team())

			buffer[#buffer + 1] = string.format("<color=%d,%d,%d>%s", color.r, color.g, color.b,
				v:GetName():gsub("<", "&lt;"):gsub(">", "&gt;"))
		else
			buffer[#buffer + 1] = tostring(v):gsub("<", "&lt;"):gsub(">", "&gt;")
		end
	end

	local panel = self.history:Add("zChatMessage")
	panel:Dock(TOP)
	panel:InvalidateParent(true)
	panel.gif = gif
	panel:SetMarkup(table.concat(buffer))

	if (#self.entries >= 100) then
		local oldPanel = table.remove(self.entries, 1)

		if (IsValid(oldPanel)) then
			oldPanel:Remove()
		end
	end

	local bar = self.history:GetVBar()
	local bScroll = !self:GetActive() or bar.Scroll == bar.CanvasSize -- only scroll when we're not at the bottom/inactive

	if bScroll then
		bar:SetScroll(bar.CanvasSize)
	end

	self.entries[#self.entries + 1] = panel
	return panel
end

function PANEL:AddMessage(...)
	self:AddLine({...})

	chat.PlaySound()
end

vgui.Register("zChatbox", PANEL, "EditablePanel")