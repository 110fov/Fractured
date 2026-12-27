-- Settings, Cards: what your round-end card looks like (autorun/sh_frac_cards.lua). The card on the left
-- wears whatever you point at; a click buys it, or puts it on or takes it off when it is yours.
hg = hg or {}
hg.settingsUI = hg.settingsUI or {}
hg.settingsUI.Pages = hg.settingsUI.Pages or {}

local function U(n) return hg.Kit.U(n) end
local function Money(n) return "$" .. string.Comma(math.floor(n)) end
local function Mine() return LocalPlayer().GetFracture and LocalPlayer():GetFracture() or LocalPlayer():GetNWInt("hg_xp_fracture", 0) end
local function Owned(id) return hg.XP and hg.XP.IsUnlocked and hg.XP.IsUnlocked(id) end
local function Level() return hg.XP and hg.XP.LevelForXP and hg.XP.LevelForXP(LocalPlayer():GetNWInt("hg_xp", 0)) or 1 end

local SAMPLE = { name = "", nick = "", alive = true, kills = 3, shots = 24, hits = 15, dealt = 412, taken = 60, killedBy = "", favName = "Kabar", karma = 4 }

local function Wear(slot, id)
	net.Start("hg_card_wear") net.WriteString(slot) net.WriteString(id or "") net.SendToServer()
	surface.PlaySound("fractured/cards/card_flip.wav")
end

local bought -- put it on as soon as it is paid
hook.Add("HG_XPUnlocksUpdated", "hg_cards", function(id, ok)
	local e = hg.Cards and hg.Cards.Entry[id or ""]
	if ok and e and bought == id then bought = nil Wear(e.slot, id) end
end)

hg.settingsUI.Pages["Cards"] = function(menu, scroll)
	local C, K, RE = hg.Cards, hg.Kit, hg.FracRE
	if not C or not RE then return end
	local W = math.max(scroll:GetWide(), U(900))
	local cardW, cardH = U(252), U(372)
	local left = U(330)
	local point, pointAt -- what the mouse is on

	local page = vgui.Create("DPanel", scroll)
	page:Dock(TOP)
	page.Paint = function() end

	local function LookNow()
		local look = table.Copy(C.Of(LocalPlayer()))
		if point then look[point.slot] = point.id or nil end
		return look
	end

	-- the card itself
	local show = vgui.Create("DPanel", page)
	show:SetSize(left, cardH + U(150))
	local card = RE.NewCard(LocalPlayer(), nil, "M", false)
	card.look, card.tear = LookNow(), false
	RE.QueueAvatar(card)
	RE.QueuePortrait(card)
	local flipAt, front = RealTime() + 0.35, false
	show.Think = function(self)
		local bar = scroll.GetVBar and scroll:GetVBar()
		self:SetPos(0, math.Clamp(bar and bar:GetScroll() or 0, 0, math.max(page:GetTall() - self:GetTall(), 0)))
		local want = point and point.slot or nil
		-- the back is shown for backs, and a turn is shown by turning
		local len = C.FlipLen(card)
		local t = RealTime() - flipAt
		if point and point.slot == "flip" and t > len + 0.9 then front, flipAt = not front, RealTime()
		elseif t > len and want == "back" and front then front, flipAt = false, RealTime()
		elseif t > len and want ~= "back" and want ~= "flip" and not front then front, flipAt = true, RealTime() end
	end
	show.Paint = function(self, w, h)
		card.look = LookNow()
		card.hoverU = 0.5 + 0.5 * math.sin(RealTime() * 0.8)
		card.hov = 0.35
		local f = math.Clamp((RealTime() - flipAt) / C.FlipLen(card), 0, 1)
		-- a round to print on it
		local R = RE.RE
		local list, by, time, name = R.list, R.byPly, R.time, R.modeName
		SAMPLE.name, SAMPLE.nick = LocalPlayer():GetPlayerName() or LocalPlayer():Nick(), LocalPlayer():Nick()
		R.list, R.byPly, R.time, R.modeName = {}, { [LocalPlayer()] = SAMPLE }, CurTime(), "Homicide"
		local sx, sy = self:LocalToScreen(0, 0)
		local ok, err = pcall(RE.DrawCard, card, w / 2 - U(8), cardH / 2 + U(22), cardW, cardH, math.sin(RealTime() * 0.6) * 0.8, 1, front and f or 1 + f, RealTime())
		R.list, R.byPly, R.time, R.modeName = list, by, time, name
		if not ok then ErrorNoHalt("[cards] " .. tostring(err) .. "\n") end
		local y = cardH + U(56)
		draw.SimpleText(Money(Mine()), "FracK_Sub", w / 2 - U(8), y, Color(232, 228, 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		draw.SimpleText("is what you have", "FracK_Small", w / 2 - U(8), y + U(34), Color(150, 146, 138), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	end

	-- the things
	local tileW, tileH, gap = U(150), U(196), U(12)
	local cols = math.max(2, math.floor((W - left - U(40)) / (tileW + gap)))
	local y = 0
	for _, slot in ipairs(C.Slots) do
		local head = vgui.Create("DPanel", page)
		head:SetPos(left, y) head:SetSize(W - left, U(44))
		head.Paint = function(_, w, h) draw.SimpleText(C.SlotName[slot], "FracK_Sub", 0, h / 2, Color(190, 72, 62), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
		y = y + U(48)
		local list = { { slot = slot, name = "Plain" } }
		for _, e in ipairs(C.List) do if e.slot == slot then list[#list + 1] = e end end
		for i, e in ipairs(list) do
			local b = vgui.Create("DButton", page)
			b:SetText("")
			b:SetSize(tileW, tileH)
			b:SetPos(left + ((i - 1) % cols) * (tileW + gap), y + math.floor((i - 1) / cols) * (tileH + gap))
			b.k = 0
			local mini = { ply = LocalPlayer(), look = { [slot] = e.id }, slot = i * 5, hov = 0, hoverU = 0.5 }
			b.OnCursorEntered = function() point, pointAt = e, RealTime() surface.PlaySound("ui/buttonrollover.wav") end
			b.OnCursorExited = function() if point == e then point = nil end end
			b.DoClick = function()
				local worn = C.Of(LocalPlayer())[slot]
				if not e.id then if worn then Wear(slot, "") end return end
				if Owned(e.id) then Wear(slot, worn ~= e.id and e.id or "") return end
				if Mine() < e.price or Level() < e.requiredLevel then surface.PlaySound("buttons/button10.wav") b.no = RealTime() return end
				-- twice, so that nobody spends by accident
				if (b.sure or 0) < RealTime() then b.sure = RealTime() + 3 surface.PlaySound("buttons/lightswitch2.wav") return end
				b.sure, bought = nil, e.id
				hg.XP.RequestPurchase(e.id)
			end
			b.Paint = function(self, w, h)
				local hot = self:IsHovered()
				self.k = K.To(self.k, hot and 1 or 0, 12)
				local worn = C.Of(LocalPlayer())[slot] == e.id
				local own = not e.id or Owned(e.id)
				surface.SetDrawColor(255, 255, 255, 7 + 12 * self.k)
				surface.DrawRect(0, 0, w, h)
				if worn then surface.SetDrawColor(176, 40, 34, 255) surface.DrawRect(0, h - U(3), w, U(3)) end
				-- a small card wearing only this
				local cw, ch = U(76), U(108)
				local f = 1
				mini.hov = self.k
				local own_ = nil
				if slot == "flip" then
					local len = C.FlipLen(mini)
					f = hot and math.Clamp(((RealTime() - (pointAt or 0)) % (len + 0.7)) / len, 0, 1) or 1
					own_ = C.Flip(mini, f)
				end
				local sx = own_ and own_.sx or slot == "flip" and f < 1 and math.abs(math.cos(f * math.pi)) or 1
				local isFront = slot ~= "back" and (slot ~= "flip" or (own_ and own_.front or not own_ and f >= 0.5))
				local lx, ly = self:LocalToScreen(0, 0)
				local m = Matrix()
				m:Translate(Vector(lx + w / 2, ly + U(16) + ch / 2 + (own_ and own_.dy * ch or 0), 0))
				m:Rotate(Angle(0, own_ and own_.rot or 0, 0))
				m:Scale(Vector(math.max(sx, 0.01) * (own_ and own_.lift or 1), math.max(own_ and own_.sy or 1, 0.01) * (own_ and own_.lift or 1), 1))
				m:Translate(Vector(-cw / 2 - lx, -ch / 2 - ly, 0))
				cam.PushModelMatrix(m)
					if isFront then
						surface.SetDrawColor(240, 237, 228) surface.DrawRect(0, 0, cw, ch)
						C.Paint(mini, cw, ch)
						surface.SetDrawColor(26, 25, 24) surface.DrawRect(cw * 0.1, cw * 0.1, cw * 0.8, cw * 0.8)
						surface.SetDrawColor(60, 57, 52, 170) surface.DrawRect(cw * 0.2, ch * 0.78, cw * 0.6, 2) surface.DrawRect(cw * 0.3, ch * 0.86, cw * 0.4, 1)
					elseif not C.Back(mini, cw, ch) then
						surface.SetDrawColor(12, 12, 12) surface.DrawRect(0, 0, cw, ch)
						surface.SetDrawColor(220, 220, 220, 170) surface.DrawOutlinedRect(4, 4, cw - 8, ch - 8, 1)
					end
					C.Face(mini, cw, ch)
				cam.PopModelMatrix()
				draw.NoTexture()
				local shake = self.no and RealTime() - self.no < 0.3 and math.sin(RealTime() * 60) * U(3) or 0
				draw.SimpleText(e.name, "FracK_Small", w / 2, h - U(48), Color(226, 222, 214), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				local text, col = "Yours", Color(150, 146, 138)
				if worn then text, col = "Wearing it", Color(214, 92, 82)
				elseif not own then
					local low = Level() < e.requiredLevel
					text = (self.sure or 0) > RealTime() and "Click again to buy" or low and "Level " .. e.requiredLevel or Money(e.price)
					col = (low or Mine() < e.price) and Color(120, 116, 110) or Color(226, 190, 110)
				end
				draw.SimpleText(text, "FracK_Small", w / 2 + shake, h - U(24), col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				return true
			end
		end
		y = y + math.ceil(#list / cols) * (tileH + gap) + U(18)
	end
	page:SetTall(math.max(y, show:GetTall()))
end

concommand.Add("hg_cards", function() if hg.OpenSettingsMenu then hg.OpenSettingsMenu({ category = "Cards" }) end end)