-- Fractured tab menu (scoreboard). Lives in autorun so it works in every
-- gamemode, sandbox included. In zcity it uses the gamemode's own per-player
-- volume and player menus (cl_init.lua hands them over as hg.SB_*); elsewhere
-- it falls back to simple versions of both.
if SERVER then AddCSLuaFile() return end

hg = hg or {}

-- What is being played. The modes that are a secret say what the ordinary one says.
local SECRET = { standard = true, soe = true, strange = true, deception = true, disguised = true }
local function SBModeName(round)
	if not round then return "" end
	local kind, plain = round.name or "", round.PrintName or round.name or ""
	if SECRET[kind] or kind == "slasher" and hg.SlasherSecret and hg.SlasherSecret() then return "Homicide Regular" end
	if kind == "fear" then return "Homicide Fear" end
	if kind ~= "hmcd" then return plain end
	kind = round.Type or "standard"
	if SECRET[kind] or kind == "hmcd" then return "Homicide Regular" end
	return "Homicide " .. (round.TypeNames and round.TypeNames[kind] or string.NiceName(kind))
end

local function SBIsZCity() return engine.ActiveGamemode() == "zcity" end

-- frame-rate independent lerp (homigrad's LerpFT, if it isn't loaded here)
local LerpFT = LerpFT or function(k, a, b) return Lerp(1 - (1 - k) ^ (FrameTime() * 60), a, b) end

local SBVolumes = {}
local function SBVol(ply)
	local info = hg.playerInfo and hg.playerInfo[ply:SteamID()]
	if info and info[2] then return info[2] end
	return SBVolumes[ply:SteamID()] or 1
end

local function SBSoundMenu(btn, ply)
	if hg.SB_OpenSound then return hg.SB_OpenSound(btn, ply) end
	local menu = DermaMenu()
	local mute = menu:AddOption("Mute", function() ply:SetMuted(not ply:IsMuted()) end)
	mute:SetIsCheckable(true)
	mute:SetChecked(ply:IsMuted())
	local slider = vgui.Create("DSlider", menu)
	slider:SetLockY(0.5)
	slider:SetTrapInside(true)
	slider:SetSlideX(SBVol(ply))
	slider.OnValueChanged = function(_, x)
		if not IsValid(ply) then return end
		SBVolumes[ply:SteamID()] = x
		if not hg.muteall then ply:SetVoiceVolumeScale(x) end
	end
	function slider:Paint(w, h)
		surface.SetDrawColor(0, 0, 0, 255) surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(235, 235, 235, 255) surface.DrawRect(0, 0, w * self:GetSlideX(), h)
		draw.SimpleText(math.Round(100 * self:GetSlideX()) .. "%", "FracSB_Sub", w / 2, h / 2, Color(120, 120, 120), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	function slider.Knob.Paint() end
	menu:AddPanel(slider)
	menu:Open()
end

local function SBPlayerMenu(ply)
	if hg.SB_OpenPlayerMenu then return hg.SB_OpenPlayerMenu(ply) end
	local menu = DermaMenu()
	if not ply:IsBot() then
		menu:AddOption("Steam profile", function() gui.OpenURL("https://steamcommunity.com/profiles/" .. ply:SteamID64()) end)
	end
	menu:AddOption("Copy SteamID", function() SetClipboardText(ply:SteamID()) end)
	if hg.AdminPlayerMenu and hg.AdminPlayerMenu.CanUse and hg.AdminPlayerMenu.CanUse() then
		menu:AddSpacer()
		hg.AdminPlayerMenu.Populate(menu, ply)
	end
	menu:Open()
end
-- Tab menu (Fractured style): two columns, players and spectators, with
-- avatars, a speaking light, ping bars and the old controls along the bottom.
local SB = {}
local function SBU(n) return math.floor(n * ScrH() / 1080) end
local function SBFonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight, italic)
		surface.CreateFont(name, { font = face, size = math.max(12, math.floor(size * ScrH() / 1080)), weight = weight or 400, italic = italic, antialias = true, extended = true })
	end
	mk("FracSB_Title", 54, 500, true)
	mk("FracSB_Kicker", 14, 700)
	mk("FracSB_Head", 15, 700)
	mk("FracSB_Name", 25, 500)
	mk("FracSB_Sub", 15, 400, true)
	mk("FracSB_Stat", 22, 400)
	mk("FracSB_Btn", 15, 700)
end
SBFonts()
hook.Add("OnScreenSizeChanged", "FracSB_Fonts", SBFonts)

local SBBlur = Material("pp/blurscreen")

-- badges shown next to these players' names
local SB_TAGS = {
	["STEAM_0:0:581354086"] = "OWNER",
	["STEAM_0:0:664588334"] = "CO-OWNER",
	["STEAM_0:0:146114588"] = "DEVELOPER",
	["STEAM_0:0:580791802"] = "DEVELOPER",
	["STEAM_0:1:27238774"] = "DEVELOPER",
	["STEAM_0:0:944598535"] = "DEVELOPER", -- Natita
}

-- same list keyed by 64-bit id, so it matches however the id is reported
local SB_TAGS64 = {}
for sid, tag in pairs(SB_TAGS) do
	local ok, id64 = pcall(util.SteamIDTo64, sid)
	if ok and id64 and id64 ~= "0" then SB_TAGS64[id64] = tag end
end
local function SBTag(ply)
	local sid = ply:SteamID() or ""
	local tag = SB_TAGS[sid] or SB_TAGS[(string.gsub(sid, "^STEAM_1:", "STEAM_0:"))]
	if tag then return tag end
	local id64 = ply:SteamID64()
	return id64 and SB_TAGS64[id64] or nil
end

local function SBSpaced(text, font, x, y, col, align, sp)
	surface.SetFont(font)
	local total, chars = 0, {}
	for ch in string.gmatch(text, utf8.charpattern) do
		local cw = surface.GetTextSize(ch)
		chars[#chars + 1] = { ch, cw }
		total = total + cw + sp
	end
	total = total - sp
	local px = (align == TEXT_ALIGN_CENTER and x - total / 2) or (align == TEXT_ALIGN_RIGHT and x - total) or x
	surface.SetTextColor(col.r, col.g, col.b, col.a)
	for _, c in ipairs(chars) do
		surface.SetTextPos(px, y)
		surface.DrawText(c[1])
		px = px + c[2] + sp
	end
	return total
end

local function SBShown(ply, spectators)
	if (ply:Team() == TEAM_SPECTATOR) ~= spectators then return false end
	local round = CurrentRound and CurrentRound()
	if round and round.name == "fear" and not ply:Alive() then return false end
	local lp = LocalPlayer()
	if lp.GetNetVar and lp:GetNetVar("disappearance", nil) and ply ~= lp then return false end
	return true
end

local function SBPingBars(x, y, ping, a)
	local good = ping < 80 and 3 or (ping < 160 and 2 or 1)
	local bw, gap = SBU(4), SBU(3)
	for i = 1, 3 do
		local bh = SBU(5) + i * SBU(4)
		local on = i <= good
		surface.SetDrawColor(235, 235, 235, (on and 220 or 40) * a)
		surface.DrawRect(x + (i - 1) * (bw + gap), y - bh, bw, bh)
	end
end

local function SBRow(parent, ply, idx)
	-- straight into the scroll panel's canvas (vgui.Create on the scroll panel
	-- itself leaves the canvas at its default 24px, clipping every row)
	local row = parent.Add and parent:Add("DButton") or vgui.Create("DButton", parent)
	row:SetTall(SBU(58))
	row:Dock(TOP)
	row:DockMargin(0, 0, SBU(6), SBU(4))
	row:SetText("")
	row.hov, row.born, row.talk = 0, RealTime() + idx * 0.03, 0

	local av = vgui.Create("AvatarImage", row)
	av:SetSize(SBU(40), SBU(40))
	av:SetPos(SBU(14), SBU(9))
	av:SetPlayer(ply, 64)
	av:SetMouseInputEnabled(false)
	av:SetPaintedManually(true)

	local snd = vgui.Create("DButton", row)
	snd:SetSize(SBU(34), SBU(34))
	snd:SetText("")
	snd.SetImage = function() end -- the volume menu calls this
	snd.Paint = function(self, w, h)
		if not IsValid(ply) then return true end
		local muted = ply:IsMuted() or (ply:GetVoiceVolumeScale() or 1) <= 0
		local v = self:IsHovered() and 255 or 150
		local cx, cy = w / 2 - SBU(3), h / 2
		surface.SetDrawColor(v, v, v, 230)
		surface.DrawRect(cx - SBU(7), cy - SBU(3), SBU(4), SBU(7))
		draw.NoTexture()
		surface.DrawPoly({ { x = cx - SBU(3), y = cy - SBU(3) }, { x = cx + SBU(3), y = cy - SBU(8) }, { x = cx + SBU(3), y = cy + SBU(8) }, { x = cx - SBU(3), y = cy + SBU(4) } })
		if muted then
			surface.SetDrawColor(210, 70, 60, 255)
			for k = 0, 1 do surface.DrawLine(cx + SBU(6), cy - SBU(5) + k, cx + SBU(13), cy + SBU(5) + k) surface.DrawLine(cx + SBU(13), cy - SBU(5) + k, cx + SBU(6), cy + SBU(5) + k) end
		else
			for k = 1, 2 do
				local r = SBU(4) + k * SBU(4)
				for s = -3, 2 do
					local a1, a2 = math.rad(s * 15), math.rad((s + 1) * 15)
					surface.DrawLine(cx + SBU(4) + math.cos(a1) * r, cy + math.sin(a1) * r, cx + SBU(4) + math.cos(a2) * r, cy + math.sin(a2) * r)
				end
			end
		end
		return true
	end
	snd.DoClick = function(self) if IsValid(ply) then SBSoundMenu(self, ply) end end
	ply.soundButton = snd

	local function PlaceSound(w, h)
		local x, y = w - SBU(150), math.floor(h / 2 - SBU(17))
		local sx, sy = snd:GetPos()
		if sx ~= x or sy ~= y then snd:SetPos(x, y) end
	end
	row.PerformLayout = function(self, w, h) PlaceSound(w, h) end

	row.Paint = function(self, w, h)
		if not IsValid(ply) then return true end
		PlaceSound(w, h) -- in case the first layout ran before the row had its width
		local a = math.Clamp((RealTime() - self.born) / 0.25, 0, 1)
		self.hov = LerpFT(0.2, self.hov, self:IsHovered() and 1 or 0)
		self.talk = LerpFT(0.25, self.talk, ply:IsSpeaking() and 1 or 0)
		local me = ply == LocalPlayer()
		local ox = (1 - a) * SBU(20)

		surface.SetDrawColor(255, 255, 255, (me and 16 or 7) + 14 * self.hov)
		surface.DrawRect(ox, 0, w, h)
		if me then
			surface.SetDrawColor(240, 240, 240, 200 * a)
			surface.DrawRect(ox, 0, SBU(3), h)
		end
		surface.SetDrawColor(255, 255, 255, 14 * a)
		surface.DrawRect(ox, h - 1, w, 1)

		-- avatar, with a ring that lights up while they talk
		local ax, ay, as = SBU(14) + ox, SBU(9), SBU(40)
		if self.talk > 0.01 then
			local pulse = 0.6 + 0.4 * math.sin(RealTime() * 9)
			surface.SetDrawColor(255, 255, 255, 230 * self.talk * pulse)
			surface.DrawOutlinedRect(ax - SBU(3), ay - SBU(3), as + SBU(6), as + SBU(6), 2)
		end
		av:SetPos(ax, ay)
		av:SetAlpha(255 * a)
		av:PaintManual()
		surface.SetDrawColor(0, 0, 0, 120 * a)
		surface.DrawOutlinedRect(ax, ay, as, as, 1)

		local v = Lerp(self.hov, 220, 255)
		local name = ply:Name() or "?"
		surface.SetFont("FracSB_Name")
		local maxW = w - SBU(250) - (SBTag(ply) and SBU(130) or 0) - (SBIsZCity() and 0 or SBU(110))
		while #name > 3 and surface.GetTextSize(name) > maxW do name = string.sub(name, 1, -5) .. "..." end
		local nameW = draw.SimpleText(name, "FracSB_Name", ax + as + SBU(16), h / 2 - SBU(2), Color(v, v, v, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
		local tag = SBTag(ply)
		if tag then
			surface.SetFont("FracSB_Kicker")
			local tw, th = surface.GetTextSize(tag)
			local spacing = SBU(2) * (utf8.len(tag) - 1)
			local bx, bw, bh = ax + as + SBU(16) + nameW + SBU(12), tw + spacing + SBU(14), th + SBU(6)
			local by = h / 2 - SBU(4) - bh
			local owner = tag == "OWNER"
			surface.SetDrawColor(owner and 236 or 0, owner and 236 or 0, owner and 236 or 0, (owner and 235 or 120) * a)
			surface.DrawRect(bx, by, bw, bh)
			surface.SetDrawColor(255, 255, 255, (owner and 255 or 150) * a)
			surface.DrawOutlinedRect(bx, by, bw, bh, 1)
			local c = owner and 15 or 235
			SBSpaced(tag, "FracSB_Kicker", bx + bw / 2, by + SBU(3), Color(c, c, c, 255 * a), TEXT_ALIGN_CENTER, SBU(2))
		end
		local sub = ply:IsBot() and "bot" or (self.talk > 0.5 and "speaking" or (me and (hg.FracSelfHidden and "you  -  hidden from everyone else" or "you") or (ply:IsAdmin() and "staff" or "")))
		draw.SimpleText(sub, "FracSB_Sub", ax + as + SBU(16), h / 2 + SBU(1), Color(150, 150, 150, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

		if not SBIsZCity() then
			draw.SimpleText(ply:Frags() .. "  /  " .. ply:Deaths(), "FracSB_Stat", w - SBU(170), h / 2, Color(200, 200, 200, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
		local ping = ply:Ping() or 0
		SBPingBars(w - SBU(58), h / 2 + SBU(10), ping, a)
		draw.SimpleText(ping, "FracSB_Stat", w - SBU(70), h / 2, Color(200, 200, 200, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		return true
	end
	row.DoClick = function()
		if not IsValid(ply) then return end
		if ply:IsBot() then return end
		gui.OpenURL("https://steamcommunity.com/profiles/" .. ply:SteamID64())
	end
	row.DoRightClick = function() if IsValid(ply) then SBPlayerMenu(ply) end end
	return row
end

local function SBToggle(parent, label, get, click)
	local b = vgui.Create("DButton", parent)
	b:SetText("")
	surface.SetFont("FracSB_Btn")
	local tw = surface.GetTextSize(label)
	b:SetSize(tw + #label * 2 + SBU(60), SBU(38))
	b.hov = 0
	b.Paint = function(self, w, h)
		self.hov = LerpFT(0.2, self.hov, self:IsHovered() and 1 or 0)
		local on = get and get()
		surface.SetDrawColor(255, 255, 255, 10 + 20 * self.hov)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(255, 255, 255, 50 + 120 * self.hov)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
		if get then
			local s = SBU(10)
			surface.SetDrawColor(235, 235, 235, 220)
			surface.DrawOutlinedRect(SBU(14), h / 2 - s / 2, s, s, 1)
			if on then surface.DrawRect(SBU(16), h / 2 - s / 2 + SBU(2), s - SBU(4), s - SBU(4)) end
		end
		SBSpaced(label, "FracSB_Btn", get and SBU(34) or w / 2, h / 2 - SBU(8), Color(230, 230, 230), get and TEXT_ALIGN_LEFT or TEXT_ALIGN_CENTER, 2)
		return true
	end
	b.DoClick = function() surface.PlaySound("shitty/tap_release.wav") click() end
	return b
end

local function SBMuteAll()
	hg.muteall = not hg.muteall
	for _, ply in player.Iterator() do
		if hg.muteall then
			ply:SetVoiceVolumeScale(0)
		else
			ply:SetVoiceVolumeScale((not hg.mutespect or ply:Alive()) and SBVol(ply) or 0)
		end
	end
end

local function SBMuteSpect()
	hg.mutespect = not hg.mutespect
	for _, ply in player.Iterator() do
		if ply:Alive() then continue end
		if hg.mutespect then
			ply:SetVoiceVolumeScale(0)
		else
			ply:SetVoiceVolumeScale(not hg.muteall and SBVol(ply) or 0)
		end
	end
end

local function FracScoreboardShow()
	if IsValid(scoreBoardMenu) then
		scoreBoardMenu:Remove()
		scoreBoardMenu = nil
	end
	Dynamic = 0
	local W, H = ScrW(), ScrH()
	local pnl = vgui.Create("EditablePanel")
	scoreBoardMenu = pnl
	pnl:SetSize(W, H)
	pnl:SetPos(0, 0)
	pnl:MakePopup()
	pnl:SetKeyboardInputEnabled(false)
	pnl.open = RealTime()
	pnl.k = 0
	pnl.closing = false

	function pnl:Close()
		self.closing = true
		self:SetMouseInputEnabled(false)
	end

	local colW = math.min(SBU(720), W * 0.42)
	local gap = SBU(40)
	local left = W / 2 - colW - gap / 2
	local top = SBU(210)
	local listH = H - top - SBU(150)

	local serverName = GetHostName() or "Fractured"
	local titleSc = hg.FracScramble and hg.FracScramble(string.upper(serverName)) or { text = string.upper(serverName) }
	if hg.FracScrambleStart then hg.FracScrambleStart(titleSc, 0.02, 0.5) end

	local function Column(x, spectators)
		local sc = vgui.Create("DScrollPanel", pnl)
		sc:SetPos(x, top)
		sc:SetSize(colW, listH)
		local bar = sc:GetVBar()
		bar:SetWide(SBU(3))
		bar:SetHideButtons(true)
		bar.Paint = function(_, w, h) surface.SetDrawColor(255, 255, 255, 10) surface.DrawRect(0, 0, w, h) end
		bar.btnGrip.Paint = function(_, w, h) surface.SetDrawColor(220, 220, 220, 120) surface.DrawRect(0, 0, w, h) end
		-- not "Rebuild": that name is DScrollPanel's own canvas-sizing method
		sc.RebuildRows = function(self)
			self:Clear()
			local n = 0
			for _, ply in player.Iterator() do
				if not SBShown(ply, spectators) then continue end
				n = n + 1
				SBRow(self, ply, n)
			end
			self.count = n
			self:InvalidateLayout()

		end
		sc:RebuildRows()
		return sc
	end
	local plyCol = Column(left, false)
	local specCol = Column(left + colW + gap, true)

	-- keep the lists current while it's open
	local function Signature()
		local s = {}
		for _, ply in player.Iterator() do s[#s + 1] = ply:UserID() .. (ply:Team() == TEAM_SPECTATOR and "s" or "p") end
		return table.concat(s, ",")
	end
	pnl.sig = Signature()
	pnl.Think = function(self)
		if self.closing then
			self.k = math.max(self.k - FrameTime() * 6, 0)
			if self.k <= 0 then self:Remove() end
			return
		end
		self.k = math.min(self.k + FrameTime() * 5, 1)
		if (self.nextSig or 0) < RealTime() then
			self.nextSig = RealTime() + 0.5
			local s = Signature()
			if s ~= self.sig then
				self.sig = s
				plyCol:RebuildRows()
				specCol:RebuildRows()
			end
		end
		self:SetAlpha(255 * self.k)
	end

	pnl.Paint = function(self, w, h)
		local a = self.k
		-- blur + darken
		surface.SetMaterial(SBBlur)
		surface.SetDrawColor(255, 255, 255, 255)
		for i = 1, 3 do
			SBBlur:SetFloat("$blur", i * 2 * a)
			SBBlur:Recompute()
			render.UpdateScreenEffectTexture()
			surface.DrawTexturedRect(0, 0, w, h)
		end
		surface.SetDrawColor(6, 6, 6, 200)
		surface.DrawRect(0, 0, w, h)

		-- header
		local hy = SBU(64)
		SBSpaced("FRACTURED", "FracSB_Kicker", w / 2, hy, Color(140, 140, 140), TEXT_ALIGN_CENTER, 6)
		local title = hg.FracScrambleText and hg.FracScrambleText(titleSc) or serverName
		draw.SimpleText(title, "FracSB_Title", w / 2 + 2, hy + SBU(22) + 2, Color(0, 0, 0, 200), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		draw.SimpleText(title, "FracSB_Title", w / 2, hy + SBU(22), Color(240, 240, 240), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		local xmas = hg.Theme and hg.Theme.Christmas and hg.Theme.Christmas() and hg.Theme.DrawHolly
		if xmas then
			-- holly either side of the title, baubles strung under the header
			surface.SetFont("FracSB_Title")
			local tw, th = surface.GetTextSize(title)
			local hs = SBU(26)
			hg.Theme.DrawHolly(w / 2 - tw / 2 - hs * 1.2, hy + SBU(22) + th / 2, hs, a)
			hg.Theme.DrawHolly(w / 2 + tw / 2 + hs * 1.2, hy + SBU(22) + th / 2, hs, a)
			hg.Theme.DrawBaubleLine(w / 2 - SBU(260), hy + SBU(122), SBU(520), a)
		end

		-- facts under the title
		local round = SBIsZCity() and CurrentRound and CurrentRound()
		local modeName = SBModeName(round)
		local facts = {}
		if modeName ~= "" then facts[#facts + 1] = string.upper(modeName)
		elseif not SBIsZCity() then facts[#facts + 1] = string.upper((GAMEMODE and GAMEMODE.Name) or engine.ActiveGamemode()) end
		facts[#facts + 1] = player.GetCount() .. " / " .. game.MaxPlayers() .. " PLAYERS"
		local tick = engine.ServerFrameTime() > 0 and math.Round(1 / engine.ServerFrameTime()) or 0
		facts[#facts + 1] = tick .. " TICK"
		if SBIsZCity() and zb and zb.ROUND_START and (zb.ROUND_STATE or 1) == 1 then
			local sec = math.max(0, math.floor(CurTime() - zb.ROUND_START))
			facts[#facts + 1] = string.format("%d:%02d IN", math.floor(sec / 60), sec % 60)
		end
		SBSpaced(table.concat(facts, "   /   "), "FracSB_Kicker", w / 2, hy + SBU(90), Color(170, 170, 170), TEXT_ALIGN_CENTER, 3)

		-- column heads
		local function Head(x, label, n)
			SBSpaced(label, "FracSB_Head", x, top - SBU(34), Color(220, 220, 220), TEXT_ALIGN_LEFT, 4)
			draw.SimpleText(n, "FracSB_Head", x + colW, top - SBU(34), Color(130, 130, 130), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
			if xmas then
				hg.Theme.DrawBaubleLine(x, top - SBU(12), colW, a)
			else
				surface.SetDrawColor(255, 255, 255, 50)
				surface.DrawRect(x, top - SBU(12), colW, 1)
			end
		end
		Head(left, "PLAYING", plyCol.count or 0)
		Head(left + colW + gap, "SPECTATING", specCol.count or 0)
		if (specCol.count or 0) == 0 then
			draw.SimpleText("Nobody is watching.", "FracSB_Sub", left + colW + gap, top + SBU(10), Color(110, 110, 110), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end

		-- footer
		surface.SetDrawColor(255, 255, 255, 30)
		surface.DrawRect(left, h - SBU(118), colW * 2 + gap, 1)
		draw.SimpleText("Right-click a player for more   /   click to open their profile", "FracSB_Sub", left, h - SBU(70), Color(110, 110, 110), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText("ZC " .. tostring(hg.Version or ""), "FracSB_Sub", w - SBU(20), h - SBU(16), Color(255, 255, 255, 25), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
	end

	-- bottom controls
	local by = H - SBU(90)
	local right = left + colW * 2 + gap
	local buttons = {}
	if SBIsZCity() then
		local spect = LocalPlayer():Team() == TEAM_SPECTATOR
		buttons[#buttons + 1] = SBToggle(pnl, spect and "JOIN THE GAME" or "SPECTATE", nil, function()
			net.Start("ZB_SpecMode")
				net.WriteBool(not spect)
			net.SendToServer()
			pnl:Remove()
			scoreBoardMenu = nil
		end)
		buttons[#buttons + 1] = SBToggle(pnl, "MUTE SPECTATORS", function() return hg.mutespect end, SBMuteSpect)
	end
	buttons[#buttons + 1] = SBToggle(pnl, "MUTE ALL", function() return hg.muteall end, SBMuteAll)
	local x = right
	for _, b in ipairs(buttons) do
		x = x - b:GetWide()
		b:SetPos(x, by)
		x = x - SBU(10)
	end

	return true
end

local function FracScoreboardHide()
	if IsValid(scoreBoardMenu) then
		if scoreBoardMenu.Close then scoreBoardMenu:Close() else scoreBoardMenu:Remove() end
		scoreBoardMenu = nil
	end
end

hg.FracScoreboardShow = FracScoreboardShow
hg.FracScoreboardHide = FracScoreboardHide

-- hooks run before the gamemode's own scoreboard; returning true replaces it
hook.Add("ScoreboardShow", "FracScoreboard", function()
	FracScoreboardShow()
	return true
end)
hook.Add("ScoreboardHide", "FracScoreboard", function()
	FracScoreboardHide()
	return true
end)