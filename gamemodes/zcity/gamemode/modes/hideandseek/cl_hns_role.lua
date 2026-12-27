-- hns_role: pick what you are in the next Hide and Seek round (admins).
-- The server side is in sv_hideandseek.lua.
local frame
local ROWS = {
	{ "lead", "Lead seeker", "Sledgehammer, armour and a grenade" },
	{ "seeker", "Seeker", "Waits, then goes in with the others" },
	{ "hider", "Hider", "Gets the head start" },
	{ "any", "Random", "Like everyone else" },
}

local function Open(now)
	local K = hg.Kit
	if not K then return end
	if IsValid(frame) then frame:Remove() end
	local U, W, H = K.U, ScrW(), ScrH()
	local born = RealTime()
	local p = vgui.Create("DPanel")
	frame = p
	p:SetSize(W, H)
	p:MakePopup()
	p:SetKeyboardInputEnabled(true)
	local w, rowH = U(620), U(104)
	local x, y = math.floor(W / 2 - w / 2), math.floor(H / 2 - rowH * 2 + U(20))
	p.Paint = function()
		local a = K.Out((RealTime() - born) / 0.25)
		surface.SetDrawColor(0, 0, 0, 175 * a)
		surface.DrawRect(0, 0, W, H)
		K.Sheet(x - U(50), y - U(130), w + U(100), rowH * 4 + U(180), 12, 11, 11, 250 * a, 5)
		draw.SimpleText("Next Hide and Seek round", "FracK_Head", x, y - U(66), Color(236, 232, 224, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	p.OnMousePressed = function(s) s:Remove() end
	p.OnKeyCodePressed = function(s, key) if key == KEY_ESCAPE then s:Remove() gui.HideGameUI() end end
	for i, r in ipairs(ROWS) do
		local b = vgui.Create("DButton", p)
		b:SetText("")
		b:SetPos(x, y + (i - 1) * rowH)
		b:SetSize(w, rowH - U(8))
		b.hov, b.sel = 0, now == r[1] and 1 or 0
		b.OnCursorEntered = function() surface.PlaySound("ui/buttonrollover.wav") end
		b.DoClick = function()
			now = r[1]
			surface.PlaySound("ui/buttonclick.wav")
			RunConsoleCommand("hns_role", r[1])
			timer.Simple(0.35, function() if IsValid(p) then p:Remove() end end)
		end
		b.Paint = function(s, bw, bh)
			local a = K.Out((RealTime() - born - i * 0.04) / 0.3)
			s.hov = K.To(s.hov, s:IsHovered() and 1 or 0, 12)
			s.sel = K.To(s.sel, now == r[1] and 1 or 0, 10)
			local tw = K.TextW(r[2], "FracK_Head")
			K.Stroke(U(-6), U(6), tw + U(90), bh * 0.6, s.sel, 158, 26, 20, 255 * a)
			local v = Lerp(math.max(s.hov, s.sel), 150, 240)
			draw.SimpleText(r[2], "FracK_Head", U(18) + U(8) * s.hov, U(6) + bh * 0.3, Color(v, v, v * 0.98, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(r[3], "FracK_Small", U(20) + U(8) * s.hov, bh * 0.82, Color(150, 146, 140, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			return true
		end
	end
end

net.Receive("hns_role", function() Open(net.ReadString()) end)