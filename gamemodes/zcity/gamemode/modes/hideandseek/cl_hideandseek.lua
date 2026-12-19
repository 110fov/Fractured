local MODE = MODE

-- (cl_ loads before sh_ in a mode folder: keep these literal, read MODE.HNS_MELEE only at runtime)
local ROLE_HIDER, ROLE_SEEKER, ROLE_LEAD = 0, 1, 2
local MUSIC = "sound/fractured/hideandseek.mp3"
local INTRO_LEN = 7.5

local meleeCvar = CreateClientConVar("hg_hns_melee", "1", true, false, "Hide and Seek: seeker melee choice (1 Buck 120, 2 Fire Axe, 3 Hatchet)", 1, 3)

local role = ROLE_HIDER
local introAt = -100
local releasedAt = -100
local hideTime = 60
local waitPanel

-- ============================================================================
-- Fonts / helpers
-- ============================================================================

local function TU(n) return math.floor(n * ScrH() / 1080) end
local function Fonts()
	local face = (hg and hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(n, s, w, it)
		surface.CreateFont(n, { font = face, size = math.max(10, TU(s)), weight = w or 400, italic = it, antialias = true, extended = true })
	end
	mk("HNS_Cap", 15, 600)
	mk("HNS_Small", 20, 400)
	mk("HNS_Med", 28, 500)
	mk("HNS_Big", 44, 600, true)
	mk("HNS_Title", 110, 700, true)
end
Fonts()
hook.Add("OnScreenSizeChanged", "HNS_Fonts", Fonts)

local function Active() return MODE.HNSActive() end
local function IsSeeker() return role ~= ROLE_HIDER end
local function ReleaseAt() return GetGlobalFloat("hns_release_at", 0) end
local function Released() local t = ReleaseAt() return t > 0 and CurTime() >= t end

local function SendMelee()
	net.Start("hns_melee")
		net.WriteUInt(math.Clamp(meleeCvar:GetInt(), 1, 3), 2)
	net.SendToServer()
end

-- ============================================================================
-- Music: hiders hear it through the intro (fades out 5-12 s); seekers keep it
-- looping until they spawn in
-- ============================================================================

local station
local fadeFrom, fadeLen

local function StopMusic()
	if IsValid(station) then station:Stop() end
	station, fadeFrom = nil, nil
end

local function FadeMusic(len)
	if IsValid(station) and not fadeFrom then fadeFrom, fadeLen = CurTime(), len end
end

local function PlayMusic(loop)
	StopMusic()
	sound.PlayFile(MUSIC, "noblock noplay", function(s)
		if not IsValid(s) then return end
		station = s
		s:EnableLooping(loop)
		s:SetVolume(0.8)
		s:Play()
	end)
end

hook.Add("Think", "HNS_Music", function()
	if not IsValid(station) then return end
	-- hiders: hold 5 s, fade to silence at 12 s
	if not IsSeeker() and not fadeFrom and CurTime() - introAt > 5 then FadeMusic(7) end
	-- seekers: fade once they are in (or the round is over)
	if IsSeeker() and not fadeFrom and (Released() or not Active() and CurTime() - introAt > 20) then FadeMusic(3) end
	if fadeFrom then
		local f = (CurTime() - fadeFrom) / fadeLen
		if f >= 1 then StopMusic() return end
		station:SetVolume(0.8 * (1 - f))
	end
end)

-- ============================================================================
-- Seeker waiting screen: countdown + melee choice
-- ============================================================================

local function CloseWait()
	if IsValid(waitPanel) then waitPanel:Remove() end
	waitPanel = nil
end

local KIT_LEAD = { "Sledgehammer", "FPV drone tablet", "Police vest + helmet" }

local function OpenWait()
	CloseWait()
	local p = vgui.Create("DPanel")
	p.hgNoTransition = true
	p:SetSize(ScrW(), ScrH())
	p:SetPos(0, 0)
	p:MakePopup()
	p:SetKeyboardInputEnabled(false) -- chat / binds still work
	waitPanel = p

	local cardW, cardH, gap = TU(250), TU(120), TU(24)
	local total = #MODE.HNS_MELEE * cardW + (#MODE.HNS_MELEE - 1) * gap
	local cy = ScrH() * 0.56

	for i, m in ipairs(MODE.HNS_MELEE) do
		local b = vgui.Create("DButton", p)
		b:SetText("")
		b:SetSize(cardW, cardH)
		b:SetPos(ScrW() / 2 - total / 2 + (i - 1) * (cardW + gap), cy)
		b.hover = 0
		b.Paint = function(s, w, h)
			local sel = meleeCvar:GetInt() == i
			s.hover = Lerp(FrameTime() * 12, s.hover, (s:IsHovered() or sel) and 1 or 0)
			surface.SetDrawColor(10, 10, 12, 220)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(255, 255, 255, 25 + 40 * s.hover)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
			if sel then
				surface.SetDrawColor(170, 25, 25, 255)
				surface.DrawRect(0, h - TU(4), w, TU(4))
			end
			draw.SimpleText(m.name, "HNS_Med", w / 2, h * 0.42, Color(235, 235 - 40 * s.hover, 235 - 40 * s.hover), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(sel and "SELECTED" or "CLICK TO SELECT", "HNS_Cap", w / 2, h * 0.74, sel and Color(200, 60, 60) or Color(120, 120, 120), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		b.DoClick = function()
			if meleeCvar:GetInt() == i then return end
			RunConsoleCommand("hg_hns_melee", tostring(i))
			timer.Simple(0, SendMelee) -- after the cvar updates
			surface.PlaySound("ui/buttonclick.wav")
		end
	end

	p.Paint = function(s, w, h)
		-- fade in over the end of the intro
		local a = math.Clamp((CurTime() - introAt - INTRO_LEN + 1) / 1, 0, 1)
		surface.SetDrawColor(0, 0, 0, 235 * a)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(150, 20, 20, 120 * a)
		surface.DrawRect(0, h * 0.2, w, 1)
		surface.DrawRect(0, h * 0.8, w, 1)

		local t = ReleaseAt()
		local left = t > 0 and math.max(t - CurTime(), 0) or nil
		draw.SimpleText(role == ROLE_LEAD and "LEAD SEEKER" or "SEEKER", "HNS_Cap", w / 2, h * 0.24, Color(170, 40, 40, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("They are hiding.", "HNS_Big", w / 2, h * 0.31, Color(240, 240, 240, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(left and ("You go in " .. string.FormattedTime(left, "%01i:%02i")) or "Get ready", "HNS_Title", w / 2, h * 0.42, Color(230, 230, 230, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("CHOOSE YOUR WEAPON", "HNS_Cap", w / 2, h * 0.53, Color(150, 150, 150, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

		local y = h * 0.56 + cardH + TU(30)
		if role == ROLE_LEAD then
			draw.SimpleText("You also carry: " .. table.concat(KIT_LEAD, "  /  "), "HNS_Small", w / 2, y, Color(200, 200, 200, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
			y = y + TU(30)
		end
		draw.SimpleText("Every seeker wears a random mask. ALT + E behind a hider to execute them.", "HNS_Small", w / 2, y, Color(140, 140, 140, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		for _, c in ipairs(s:GetChildren()) do c:SetAlpha(255 * a) end
	end

	p.Think = function()
		local lp = LocalPlayer()
		if not IsSeeker() or Released() or (zb.ROUND_STATE ~= 0 and not Active()) or (IsValid(lp) and lp:Alive() and Active()) then
			CloseWait()
		end
	end
end

-- ============================================================================
-- Net
-- ============================================================================

net.Receive("hns_start", function()
	role = net.ReadUInt(2)
	hideTime = net.ReadUInt(9) -- for the intro text (countdowns read the networked release time)
	introAt = CurTime()
	releasedAt = -100

	if IsSeeker() then
		PlayMusic(true)
		SendMelee()
		OpenWait()
	else
		PlayMusic(false)
		CloseWait()
	end
end)

net.Receive("hns_released", function()
	releasedAt = CurTime()
	CloseWait()
	if not IsSeeker() then surface.PlaySound("ambient/alarms/warningbell1.wav") end
end)

-- ============================================================================
-- Finale: the last minute of hideandseek.mp3 fades in for the final 60 s
-- before the hiders win on time, timed so the song ends with the round.
-- ============================================================================

local FINALE_LEN = 60
local FINALE_FADE = 6 -- seconds to fade in
local FINALE_VOL = 0.8
local finale, finaleStarted, finaleFadeOut

local function RoundEndAt()
	return (zb.ROUND_START or 0) + (zb.ROUND_TIME or 0)
end

local function StopFinale()
	if IsValid(finale) then finale:Stop() end
	finale, finaleFadeOut = nil, nil
end

hook.Add("Think", "HNS_Finale", function()
	if IsValid(finale) then
		if finaleFadeOut then
			local f = (CurTime() - finaleFadeOut) / 2.5
			if f >= 1 then StopFinale() return end
			finale:SetVolume(FINALE_VOL * (1 - f) * (finale.hnsIn or 1))
		else
			local k = math.Clamp((CurTime() - finale.hnsStart) / FINALE_FADE, 0, 1)
			finale.hnsIn = math.sin(k * math.pi / 2)
			finale:SetVolume(FINALE_VOL * finale.hnsIn)
		end
	end

	if not Active() then finaleStarted = nil return end
	if finaleStarted or not Released() then return end
	local left = RoundEndAt() - CurTime()
	if left > FINALE_LEN or left < 3 then return end

	finaleStarted = true
	StopMusic() -- never two copies of the song at once
	sound.PlayFile(MUSIC, "noblock noplay", function(s)
		if not IsValid(s) then return end
		if not Active() then s:Stop() return end
		local len = s:GetLength() or 0
		local remain = RoundEndAt() - CurTime()
		s:EnableLooping(false)
		s:SetVolume(0)
		-- start where the song has exactly `remain` seconds left
		if len > 0 then s:SetTime(math.max(len - remain, 0)) end
		s:Play()
		s.hnsStart = CurTime()
		finale = s
	end)
end)

-- ============================================================================
-- Round end: full-screen banner for the winning team (drawn over the
-- round-end screen for its first seconds)
-- ============================================================================

local BANNER_LEN = 5
local banner -- {at, winner, mine}

hg.HNSResult = hg.HNSResult or {}

net.Receive("hns_end", function()
	local winner = net.ReadUInt(2)
	CloseWait()
	FadeMusic(2)
	if IsValid(finale) and not finaleFadeOut then finaleFadeOut = CurTime() end

	local seeker = IsSeeker()
	local mine
	if winner == 0 then mine = seeker elseif winner == 1 then mine = not seeker end
	banner = { at = CurTime(), winner = winner, mine = mine }
	hg.HNSResult = { winner = winner, mine = mine, time = CurTime() }
	surface.PlaySound(winner == 1 and "ambient/alarms/warningbell1.wav" or "ambient/machines/thumper_hit.wav")

	if winner == 1 then
		chat.AddText(Color(0, 140, 200), "The hiders survived.")
	elseif winner == 0 then
		chat.AddText(Color(190, 30, 30), "The seekers found everyone.")
	else
		chat.AddText(Color(160, 160, 160), "Nobody made it.")
	end
end)

-- ============================================================================
-- Intro (everyone) and hider HUD
-- ============================================================================

local function Spaced(text, font, x, y, col, spacing)
	surface.SetFont(font)
	local total = 0
	local chars = {}
	for _, c in utf8.codes(text) do
		local ch = utf8.char(c)
		local cw = surface.GetTextSize(ch)
		chars[#chars + 1] = { ch, cw }
		total = total + cw + spacing
	end
	total = total - spacing
	local cx = x - total / 2
	for _, c in ipairs(chars) do
		draw.SimpleText(c[1], font, cx, y, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		cx = cx + c[2] + spacing
	end
end

hook.Add("HUDPaint", "HNS_Intro", function()
	local e = CurTime() - introAt
	if e < 0 or e > INTRO_LEN then return end
	local w, h = ScrW(), ScrH()

	-- black, opening letterbox
	local open = math.Clamp((e - 0.4) / 1.2, 0, 1)
	local fadeOut = math.Clamp((INTRO_LEN - e) / 1, 0, 1)
	if IsSeeker() then fadeOut = 1 end -- the waiting screen takes over
	surface.SetDrawColor(0, 0, 0, 255 * fadeOut)
	surface.DrawRect(0, 0, w, h)
	local bar = h * 0.5 * (1 - open * 0.62)
	surface.SetDrawColor(6, 6, 7, 255 * fadeOut)
	surface.DrawRect(0, 0, w, bar)
	surface.DrawRect(0, h - bar, w, bar)
	surface.SetDrawColor(150, 20, 20, 200 * open * fadeOut)
	surface.DrawRect(0, bar, w, 1)
	surface.DrawRect(0, h - bar - 1, w, 1)

	-- title tightens in
	local ta = math.Clamp((e - 0.8) / 1, 0, 1) * fadeOut
	local spacing = Lerp(math.ease.OutCubic(math.Clamp((e - 0.8) / 2.2, 0, 1)), TU(60), TU(10))
	Spaced("HIDE AND SEEK", "HNS_Title", w / 2, h * 0.42, Color(235, 235, 235, 255 * ta), spacing)

	local ra = math.Clamp((e - 2.2) / 0.8, 0, 1) * fadeOut
	local line, sub, col
	if role == ROLE_LEAD then
		line, sub, col = "You are the Lead Seeker", "Find them. Your drone and your hammer will help.", Color(200, 35, 35)
	elseif role == ROLE_SEEKER then
		line, sub, col = "You are a Seeker", "Wait for them to hide. Then find every one of them.", Color(190, 40, 40)
	else
		line, sub, col = "Hide", "The seekers come for you in " .. hideTime .. " seconds. Barricade, heal, survive.", Color(0, 150, 210)
	end
	draw.SimpleText(line, "HNS_Big", w / 2, h * 0.55, Color(col.r, col.g, col.b, 255 * ra), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	local sa = math.Clamp((e - 3) / 0.8, 0, 1) * fadeOut
	draw.SimpleText(sub, "HNS_Small", w / 2, h * 0.61, Color(180, 180, 180, 255 * sa), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

hook.Add("HUDPaint", "HNS_HiderHUD", function()
	if not Active() or IsSeeker() then return end
	local lp = LocalPlayer()
	if not IsValid(lp) or not lp:Alive() then return end
	local w = ScrW()

	local t = ReleaseAt()
	if t > 0 and CurTime() < t then
		local left = t - CurTime()
		draw.SimpleText("THE SEEKERS COME IN", "HNS_Cap", w / 2, TU(40), Color(160, 160, 160), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(string.FormattedTime(left, "%01i:%02i"), "HNS_Big", w / 2, TU(78), left < 10 and Color(220, 60, 60) or Color(235, 235, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	elseif CurTime() - releasedAt < 5 then
		local a = math.Clamp(5 - (CurTime() - releasedAt), 0, 1)
		draw.SimpleText("The seekers are here.", "HNS_Big", w / 2, TU(70), Color(220, 50, 50, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end)

-- ============================================================================
-- Seeker execution prompt (same placement as the traitor ability prompts)
-- ============================================================================

local function Shadow(text, x, y, col)
	draw.SimpleText(text, "HNS_Small", x + 1, y + 1, Color(0, 0, 0, 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	draw.SimpleText(text, "HNS_Small", x, y, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
end

local function CanExecuteWith(wep)
	if not IsValid(wep) or not MH then return false end
	local cls = wep:GetClass()
	return (MH.ByWeapon and MH.ByWeapon[cls]) or (MH.KillsFor and MH.KillsFor[cls])
end

hook.Add("HUDPaint", "HNS_ExecutePrompt", function()
	if not Active() or not IsSeeker() then return end
	local lp = LocalPlayer()
	if not IsValid(lp) or not lp:Alive() or lp:GetNWFloat("MH_Kill", 0) > CurTime() then return end

	local tr = lp:GetEyeTrace()
	local ent = tr.Entity
	if not IsValid(ent) then return end
	local victim = ent:IsPlayer() and ent or (hg.RagdollOwner and hg.RagdollOwner(ent))
	if not IsValid(victim) or not victim:IsPlayer() or victim == lp or not victim:Alive() then return end
	if victim:Team() ~= 1 then return end -- hiders only
	if victim:GetPos():DistToSqr(lp:GetPos()) > 200 * 200 then return end

	local pos = tr.HitPos:ToScreen()
	local text, col
	local behind = lp:GetPos() - victim:GetPos()
	behind.z = 0
	if not CanExecuteWith(lp:GetActiveWeapon()) then
		text, col = "Hold your melee weapon to execute", Color(150, 150, 150)
	elseif behind:GetNormalized():Dot(Angle(0, victim:EyeAngles().yaw, 0):Forward()) > -0.4 then
		text, col = "Get behind them to execute", Color(150, 150, 150)
	else
		text, col = "[ALT + E] Execute", Color(230, 60, 60)
	end
	Shadow(text, pos.x, pos.y + TU(20), col)
end)

-- (drawn last in the file: uses Spaced / TU from above)
hook.Add("DrawOverlay", "HNS_EndBanner", function()
	if not banner then return end
	local e = CurTime() - banner.at
	if e > BANNER_LEN then banner = nil return end
	local w, h = ScrW(), ScrH()
	local a = math.Clamp(e / 0.4, 0, 1) * math.Clamp((BANNER_LEN - e) / 0.8, 0, 1)

	local col, title, sub
	if banner.winner == 1 then
		col, title, sub = Color(0, 150, 210), "THE HIDERS SURVIVED", "The seekers ran out of time."
	elseif banner.winner == 0 then
		col, title, sub = Color(200, 35, 35), "THE SEEKERS WIN", "Every hider was found."
	else
		col, title, sub = Color(150, 150, 150), "NOBODY MADE IT", "There is no one left."
	end

	-- band across the middle with team-coloured edges
	local bh = h * 0.26 * math.ease.OutCubic(math.Clamp(e / 0.6, 0, 1))
	surface.SetDrawColor(0, 0, 0, 225 * a)
	surface.DrawRect(0, h / 2 - bh / 2, w, bh)
	surface.SetDrawColor(col.r, col.g, col.b, 230 * a)
	surface.DrawRect(0, h / 2 - bh / 2, w, 2)
	surface.DrawRect(0, h / 2 + bh / 2 - 2, w, 2)

	local spacing = Lerp(math.ease.OutCubic(math.Clamp((e - 0.2) / 1.6, 0, 1)), TU(40), TU(8))
	Spaced(title, "HNS_Title", w / 2, h * 0.47, Color(col.r, col.g, col.b, 255 * a), spacing)
	draw.SimpleText(sub, "HNS_Small", w / 2, h * 0.545, Color(200, 200, 200, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	if banner.mine ~= nil then
		local you = banner.mine and "YOUR TEAM WON" or "YOUR TEAM LOST"
		draw.SimpleText(you, "HNS_Cap", w / 2, h * 0.585, banner.mine and Color(230, 230, 230, 255 * a) or Color(140, 140, 140, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end)
