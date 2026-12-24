local MODE = MODE

-- (cl_ loads before sh_ in a mode folder: keep these literal, read MODE.* only at runtime)
local ROLE_HIDER, ROLE_SEEKER, ROLE_LEAD = 0, 1, 2
local INTRO_LEN = 7.5

local meleeCvar = CreateClientConVar("hg_hns_melee", "1", true, false, "Hide and Seek: seeker melee choice (1 Buck 120, 2 Fire Axe, 3 Hatchet, 4 Machete, 5 Crowbar, 6 Bat)", 1, 8)
local leadMeleeCvar = CreateClientConVar("hg_hns_lead_melee", "1", true, false, "Hide and Seek: lead seeker weapon choice (1 Hammer, 2 Drill, 3 Tri-Dagger, 4 Machete, 5 Katana, 6 Crowbar)", 1, 8)

local role = ROLE_HIDER
local introAt = -10000 -- never (the map clock starts near 0, so this must be far back)
local releasedAt = -100
local hideTime = 60
local roundOver = false
local pursuit = false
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
	mk("HNS_Cap", 19, 400)
	mk("HNS_Small", 22, 400)
	mk("HNS_ExecHint", 23, 400)
	local function head(n, s)
		surface.CreateFont(n, { font = hg.Kit and hg.Kit.HEAD or face, size = math.max(10, TU(s)), weight = 400, antialias = true, extended = true })
	end
	head("HNS_Med", 34)
	head("HNS_PopName", 34)
	head("HNS_Big", 46)
	head("HNS_Title", 118)
	head("HNS_Exec", 32)
end
Fonts()
hook.Add("OnScreenSizeChanged", "HNS_Fonts", Fonts)

local function Active() return MODE.HNSActive() end
local function InCine() return MODE.HNSCineOn ~= nil and MODE.HNSCineOn() end -- a camera intro is playing
local function IsSeeker() return role ~= ROLE_HIDER end
local function ReleaseAt() return GetGlobalFloat("hns_release_at", 0) end
local function Released() local t = ReleaseAt() return t > 0 and CurTime() >= t end
local function Smooth(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function EaseOut(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end

local function MeleeList() return role == ROLE_LEAD and MODE.HNS_LEAD_MELEE or MODE.HNS_MELEE end
local function MeleeCvar() return role == ROLE_LEAD and leadMeleeCvar or meleeCvar end

local function SendMelee()
	net.Start("hns_melee")
		net.WriteUInt(math.Clamp(MeleeCvar():GetInt(), 1, #MeleeList()), 4)
		net.WriteBool(role == ROLE_LEAD)
	net.SendToServer()
end

-- ============================================================================
-- Music. One director picks what should be heard and every track fades
-- towards its target, so changes are always crossfades:
--   before the seekers are out : the intro song (hiders: full through the
--                                intro, then quieter; seekers: a little quieter)
--   a seeker hurt you (hiders) : "pursuit" from 1:50, until you get away
--   the final minute           : "ending", for everyone, timed to end with the round
--   otherwise                  : "ongoing", quiet but audible
-- ============================================================================

local VOL = {
	intro = 0.6,       -- hiders, during the intro (the song opens quietly)
	introQuiet = 0.16, -- hiders, after the intro until the seekers come out
	introSeeker = 0.45, -- seekers, while they wait
	ongoing = 0.13,
	pursuit = 0.45,
	ending = 0.45,
}

local TRACKS = {
	intro = { path = "sound/fractured/hideandseek.mp3", loop = true },
	ongoing = { path = "sound/fractured/hns_ongoing.mp3", loop = true, resume = true },
	pursuit = { path = "sound/fractured/hns_pursuit.mp3", loop = true, startAt = 110 },
}
for _, t in pairs(TRACKS) do t.vol, t.target, t.rate = 0, 0, 1 end

-- the ending track is timed against the round clock, so it is kept apart
local ending = {}

local function Want(name, vol, fade)
	local t = TRACKS[name]
	t.target = vol
	t.rate = math.max(vol, t.vol, 0.01) / math.max(fade, 0.05)
end

local function LoadTrack(t)
	if t.failedAt and RealTime() - t.failedAt < 5 then return end
	-- a load that never answers may not keep the track silent for good
	if t.loading and RealTime() - t.loading < 8 then return end
	local mine = RealTime()
	t.loading = mine
	sound.PlayFile(t.path, "noplay noblock", function(ch, errId, errName)
		if t.loading ~= mine then if IsValid(ch) then ch:Stop() end return end -- given up on
		t.loading = nil
		if not IsValid(ch) then
			t.failedAt = RealTime()
			t.err = tostring(errName or errId)
			print("[hideandseek] couldn't load " .. t.path .. ": " .. t.err)
			return
		end
		if t.target <= 0 then ch:Stop() return end
		ch:EnableLooping(t.loop)
		ch:SetVolume(0)
		t.vol = 0
		local pos = t.startAt or (t.resume and t.savedPos)
		local len = ch:GetLength() or 0
		if pos and len > pos + 1 then ch:SetTime(pos) end
		ch:Play()
		t.ch = ch
	end)
end

local function StopTrack(t)
	if IsValid(t.ch) then
		if t.resume then t.savedPos = t.ch:GetTime() end
		t.ch:Stop()
	end
	t.ch, t.vol = nil, 0
end

local function StopEnding()
	if IsValid(ending.ch) then ending.ch:Stop() end
	ending = {}
end

local function RoundEndAt()
	return (zb.ROUND_START or 0) + (zb.ROUND_TIME or 0)
end

local function EndingThink(dt)
	local left = RoundEndAt() - CurTime()
	if not ending.requested and not roundOver and Active() and Released() and left <= 62 and left > 3 then
		ending.requested = true
		local mine = ending
		sound.PlayFile("sound/fractured/hns_ending.ogg", "noplay noblock", function(ch)
			if not IsValid(ch) then return end
			if mine ~= ending or roundOver then ch:Stop() return end
			local len = ch:GetLength() or 0
			local remain = RoundEndAt() - CurTime()
			ch:EnableLooping(false)
			ch:SetVolume(0)
			-- finish with the round: start partway in, or wait until it fits
			if len >= remain then
				ch:SetTime(math.max(len - remain, 0))
				ending.startAt = CurTime()
			else
				ending.startAt = RoundEndAt() - len
			end
			ending.ch, ending.vol = ch, 0
		end)
	end
	local ch = ending.ch
	if not IsValid(ch) then return end
	if not ending.started and ending.startAt and CurTime() >= ending.startAt and not roundOver then
		ending.started = true
		ch:Play()
	end
	if ending.started then
		local target = roundOver and 0 or VOL.ending
		ending.vol = math.Approach(ending.vol or 0, target, dt * (roundOver and VOL.ending / 2.5 or VOL.ending / 2))
		ch:SetVolume(ending.vol)
		if roundOver and ending.vol <= 0 then StopEnding() end
	end
end

hook.Add("Think", "HNS_Music", function()
	local dt = math.min(FrameTime(), 0.1)
	EndingThink(dt)

	local now = CurTime()
	-- the hiding phase: only while Hide and Seek is the current mode
	local round = CurrentRound and CurrentRound()
	local pre = round and round.name == "hideandseek" and now - introAt < 400 and not Released() and not roundOver
	local endingOn = ending.started and not roundOver
	local lp = LocalPlayer()
	if pursuit and (not IsValid(lp) or not lp:Alive() or IsSeeker()) then pursuit = false end

	if roundOver or not (Active() or pre) then
		Want("intro", 0, 2) Want("ongoing", 0, 2) Want("pursuit", 0, 2)
	elseif endingOn then
		Want("intro", 0, 2) Want("ongoing", 0, 2.5) Want("pursuit", 0, 2.5)
	elseif pre then
		local v
		if IsSeeker() then v = VOL.introSeeker
		elseif now - introAt < INTRO_LEN then v = VOL.intro
		else v = VOL.introQuiet end
		Want("intro", v, (not IsSeeker() and now - introAt >= INTRO_LEN) and 4 or 1)
		Want("ongoing", 0, 2) Want("pursuit", 0, 2)
	elseif pursuit then
		Want("pursuit", VOL.pursuit, 1.5) Want("intro", 0, 2) Want("ongoing", 0, 2)
	else
		Want("ongoing", VOL.ongoing, 4) Want("intro", 0, 3) Want("pursuit", 0, 4)
	end

	for _, t in pairs(TRACKS) do
		if t.target > 0 and not IsValid(t.ch) then LoadTrack(t) end
		if IsValid(t.ch) then
			-- something outside stopped it (the round end's stopsound): start it again
			if t.target > 0 and (t.checkAt or 0) < RealTime() then
				t.checkAt = RealTime() + 0.5
				local st = t.ch:GetState()
				if st == GMOD_CHANNEL_STOPPED or st == GMOD_CHANNEL_PAUSED then t.ch:Play() end
			end
			t.vol = math.Approach(t.vol, t.target, t.rate * dt)
			t.ch:SetVolume(t.vol)
			if t.target <= 0 and t.vol <= 0 then StopTrack(t) end
		end
	end
end)

local function ResetMusic()
	pursuit = false
	StopEnding()
	for _, t in pairs(TRACKS) do
		if t.resume then t.savedPos = nil end
	end
end

-- ============================================================================
-- Seeker waiting screen: countdown + weapon choice. Fully opaque: the seekers
-- see nothing of the map (and can't spectate) until they are let in.
-- ============================================================================

local function CloseWait()
	if IsValid(waitPanel) then waitPanel:Remove() end
	waitPanel = nil
end
MODE.HNSCloseWait = CloseWait -- the camera intro takes over from it

local DESC = {
	weapon_buck200knife = "Quick and quiet",
	weapon_hg_fireaxe = "Slow, but it goes through doors",
	weapon_hatchet = "Light. You can throw it",
	weapon_hammer = "Fast and blunt",
	weapon_drill = "Slow and vicious",
	weapon_tridagger = "Fast, deep stabs",
	weapon_hg_machete = "Wide cuts",
	weapon_hg_crowbar = "Steady. It pries things open",
	weapon_bat = "Long reach, knocks them over",
	weapon_hg_katana = "Long and very sharp",
}

-- The wait before the seekers go in: the three weapons under a lamp. Point at
-- one and it lights up, click and it's yours. Nothing else to read.
local function OpenWait()
	CloseWait()
	local K = hg.Kit
	local U = K.U
	local p = vgui.Create("DPanel")
	p.hgNoTransition = true
	p:SetSize(ScrW(), ScrH())
	p:SetPos(0, 0)
	p:MakePopup()
	p:SetKeyboardInputEnabled(false) -- chat / binds still work
	waitPanel = p

	local W, H = ScrW(), ScrH()
	local list = MeleeList()
	local cvar = MeleeCvar()
	-- up to four in a row, two rows when there are more
	local rows = #list > 4 and 2 or 1
	local cols = math.ceil(#list / rows)
	local colW = math.floor(W * (rows == 1 and math.min(0.28, 0.92 / cols) or 0.27))
	local rowH = rows == 1 and H * 0.52 or H * 0.31
	local nameFont = rows == 1 and "FracK_Head" or "FracK_Sub"
	local picks = {}
	local lastTick

	for i, m in ipairs(list) do
		local c = { m = m, hov = 0, sel = cvar:GetInt() == i and 1 or 0, hit = -10 }
		local row = math.floor((i - 1) / cols)
		local inRow = math.min(cols, #list - row * cols)
		c.cx = W / 2 + ((i - 1) % cols + 1 - (inRow + 1) / 2) * colW
		c.cy = rows == 1 and H * 0.47 or H * 0.315 + row * rowH
		c.mdl = K.WeaponModel(m.class)
		picks[i] = c
		local b = vgui.Create("DButton", p)
		b:SetText("")
		b:SetSize(colW - U(20), rowH - U(6))
		b:SetPos(c.cx - colW / 2 + U(10), rows == 1 and H * 0.27 or c.cy - rowH * 0.46)
		b.Paint = function() return true end
		b.OnCursorEntered = function()
			if cvar:GetInt() ~= i and CurTime() - introAt >= INTRO_LEN then surface.PlaySound("ui/buttonrollover.wav") end
		end
		b.DoClick = function()
			if CurTime() - introAt < INTRO_LEN then return end -- they are not up yet
			c.hit = RealTime()
			surface.PlaySound("physics/metal/weapon_impact_soft" .. math.random(1, 3) .. ".wav")
			if cvar:GetInt() == i then return end
			c.sel = 0
			RunConsoleCommand(cvar:GetName(), tostring(i))
			timer.Simple(0, SendMelee) -- after the cvar updates
		end
		c.btn = b
	end

	local function DrawPick(c, i, a, now)
		local chosen = cvar:GetInt() == i
		c.hov = K.To(c.hov, (IsValid(c.btn) and c.btn:IsHovered()) and 1 or 0, 10)
		c.sel = K.To(c.sel, chosen and 1 or 0, 7)
		local hit = now - c.hit
		-- knocked when you click it: swings on its hook and settles
		local swing = hit < 1.6 and math.exp(-hit * 3) * math.sin(hit * 13) or 0
		local mw = colW * (0.84 + 0.05 * c.hov + 0.14 * c.sel)
		local midY = c.cy
		local mh = rows == 1 and H * 0.36 or rowH * 0.74
		if rows == 2 then mw = mw * 0.8 end
		local lit = 0.42 + 0.3 * c.hov * (1 - c.sel) + 0.58 * c.sel

		K.Glow(c.cx, midY, colW * 0.62, rowH * 0.58, 150, 34, 24, 120 * c.sel * a)
		local shown = K.Model(c.mdl, c.cx - mw / 2, midY - mh / 2, mw, mh, {
			light = lit * a,
			yaw = math.sin(now * 0.6 + i * 1.9) * 9 + swing * 16,
			tilt = -16 + math.sin(now * 0.45 + i) * 1.5 + swing * 9,
		})
		if not shown and hg.WeaponSelector and hg.WeaponSelector.DrawWeaponIcon then
			local wep = weapons.GetStored(c.m.class)
			if wep then hg.WeaponSelector.DrawWeaponIcon(wep, c.cx - mw * 0.35, midY - mh * 0.3, mw * 0.7, mh * 0.6, 255 * lit * a) end
		end

		-- the name, on a stroke of red once it's yours
		local ny = rows == 1 and H * 0.695 or midY + rowH * 0.34
		local nw, nh = K.TextW(c.m.name, nameFont), draw.GetFontHeight(nameFont)
		K.Stroke(c.cx - nw / 2 - U(34), ny - nh * 0.62, nw + U(80), nh * 1.24, K.Out(c.sel), 158, 26, 20, 255 * a)
		local v = Lerp(math.max(c.sel, c.hov), 120, 240)
		draw.SimpleText(c.m.name, nameFont, c.cx, ny, Color(v, v, v, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		local dv = Lerp(math.max(c.sel, c.hov), 95, 175)
		draw.SimpleText(DESC[c.m.class] or "", "FracK_Small", c.cx, ny + (rows == 1 and U(46) or nh * 0.5 + U(14)), Color(dv, dv, dv, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	p.Paint = function(s, w, h)
		local now = RealTime()
		-- one thing at a time on the same black: who you are, and when that has
		-- gone, the weapons
		local e = CurTime() - introAt
		local a = K.InOut((e - INTRO_LEN) / 0.9)
		surface.SetDrawColor(7, 6, 6, 255)
		surface.DrawRect(0, 0, w, h)
		if e < INTRO_LEN then
			MODE.HNSSeekerIntro(e)
			K.Grain(0, 0, w, h, 8)
			return
		end
		local t = ReleaseAt()
		local left = t > 0 and math.max(t - CurTime(), 0) or nil
		local urgent = left and left <= 10
		local beat = urgent and (left % 1) ^ 3 or 0

		K.Glow(w * 0.5, h * 0.3, w * 0.6, h * 0.7, 70, 30, 26, (110 + 60 * beat) * a)
		K.Grad("d", 0, h * 0.5, w, h * 0.5, 0, 0, 0, 230 * a)
		K.Grad("l", 0, 0, w * 0.2, h, 0, 0, 0, 190 * a)
		K.Grad("r", w * 0.8, 0, w * 0.2, h, 0, 0, 0, 190 * a)

		for i, c in ipairs(picks) do DrawPick(c, i, a, now) end

		-- how long is left, top left
		if urgent then
			local sec = math.ceil(left)
			if sec ~= lastTick and sec > 0 then lastTick = sec surface.PlaySound("buttons/blip1.wav") end
		end
		local mx = U(90)
		draw.SimpleText(left and "They are hiding. You go in" or "They are hiding.", "FracK_Large", mx, U(64), Color(170, 165, 160, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		if left then
			local g = urgent and 60 + 60 * (1 - beat) or 236
			draw.SimpleText(string.FormattedTime(left, "%01i:%02i"), "FracK_Huge", mx - U(4), U(92), Color(236, g, g * 0.97, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
		draw.SimpleText(role == ROLE_LEAD and "Lead seeker" or "Seeker", "FracK_Head", w - mx, U(62), Color(190, 40, 32, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		draw.SimpleText(role == ROLE_LEAD and "Pick a second weapon. The sledgehammer is already yours." or "Pick what you bring.", "FracK_Text", w - mx, U(116), Color(170, 165, 160, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

		-- what else they need to know, on a torn sheet along the bottom
		local sh = U(role == ROLE_LEAD and 176 or 150)
		K.Sheet(0, h - sh, w, sh, 0, 0, 0, 235 * a, 3)
		local lines = {}
		if role == ROLE_LEAD then lines[1] = "You also carry a sledgehammer, a grenade, a smoke grenade, a plate vest, a helmet and a mask." end
		lines[#lines + 1] = "Every seeker carries bandages, painkillers and a tourniquet."
		lines[#lines + 1] = "Alt + E behind a hider, or over one on the floor, executes them. All hiders are shown every " .. (MODE.HNS_PING_EVERY or 45) .. " seconds."
		for k, text in ipairs(lines) do
			draw.SimpleText(text, "FracK_Small", w / 2, h - sh + U(34) + k * U(28), Color(165, 160, 155, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		K.Grain(0, 0, w, h, 8 * a)
	end
	p.Think = function(self)
		local lp = LocalPlayer()
		if not IsSeeker() or roundOver or (zb.ROUND_STATE ~= 0 and not Active()) then CloseWait() return end
		-- let in: the camera intro closes this itself; the short wait is only so
		-- the map does not flash by if its message is a moment behind
		if Released() or (IsValid(lp) and lp:Alive() and Active()) then
			self.doneAt = self.doneAt or RealTime()
			if RealTime() - self.doneAt > 0.8 then CloseWait() end
		end
	end
end

-- ============================================================================
-- Popups (Fractured style): someone found / a seeker down / you were revealed
-- ============================================================================

local popups = {}
local POP_LEN = 5.5

local function Popup(cap, name, sub, col, snd)
	table.insert(popups, 1, { at = CurTime(), cap = cap, name = name, sub = sub, col = col, seed = math.random(1, 50) })
	while #popups > 4 do table.remove(popups) end
	if snd then surface.PlaySound(snd) end
end

hook.Add("DrawOverlay", "HNS_Popups", function()
	if #popups == 0 then return end
	if IsValid(hg.FracRoundEndPanel) then popups = {} return end
	local K = hg.Kit
	local w = ScrW()
	local ph, gap = TU(116), TU(6)
	local y = TU(172)
	for i = #popups, 1, -1 do
		if CurTime() - popups[i].at > POP_LEN then table.remove(popups, i) end
	end
	for _, p in ipairs(popups) do
		local e = CurTime() - p.at
		local inK = EaseOut(e / 0.35)
		local outK = math.Clamp((POP_LEN - e) / 0.5, 0, 1)
		local a = inK * outK
		-- a scrap of black paper as wide as what is written on it
		local pw = math.max(K.TextW(p.name, "HNS_PopName"), K.TextW(p.sub, "HNS_Small"), K.TextW(p.cap, "HNS_Small")) + TU(76)
		local x = w / 2 - pw / 2
		local yy = y - (1 - inK) * TU(18)
		K.Tilt(nil, w / 2, yy + ph / 2, (p.seed % 5 - 2) * 0.35)
			K.Paper(x, yy, pw, ph, 15, 14, 14, 245 * a, p.seed)
			draw.SimpleText(p.cap, "HNS_Small", w / 2, yy + TU(28), Color(math.min(p.col.r + 30, 255), p.col.g + 20, p.col.b + 20, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(p.name, "HNS_PopName", w / 2, yy + TU(58), Color(236, 232, 224, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(p.sub, "HNS_Small", w / 2, yy + TU(88), Color(160, 156, 149, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		K.TiltEnd()
		y = y + (ph + gap) * a
	end
end)
net.Receive("hns_popup", function()
	local kind = net.ReadUInt(2)
	local name = net.ReadString()
	local killer = net.ReadString()
	if kind == 1 then
		Popup("A hider was found", name, killer ~= "" and ("Killed by " .. killer) or "Dead.", Color(200, 35, 35), "buttons/combine_button_locked.wav")
	elseif kind == 2 then
		Popup("A seeker is down", name, killer ~= "" and ("Killed by " .. killer) or "Dead.", Color(60, 120, 220), "buttons/combine_button_locked.wav")
	end
end)

-- ============================================================================
-- Ping: every 45 s everyone sees every hider outlined in red for 5 s. A hider
-- who is on it is told so, and gets no marker on themselves.
-- ============================================================================

local ping -- {at, untilT, list = {{ply, pos}}}

net.Receive("hns_ping", function()
	local len = net.ReadFloat()
	local n = net.ReadUInt(8)
	local list, me = {}, false
	for i = 1, n do
		local p = { ply = net.ReadEntity(), pos = net.ReadVector() }
		if IsValid(p.ply) and p.ply == LocalPlayer() then me = true else list[#list + 1] = p end
	end
	ping = { at = CurTime(), untilT = CurTime() + len, list = list, total = n }
	if me then
		Popup("You were revealed", "They know where you are", "Move.", Color(200, 35, 35), "ambient/alarms/warningbell1.wav")
	end
	print("[hideandseek] ping received: " .. n .. " hider(s) for " .. len .. "s")
	surface.PlaySound("buttons/blip1.wav")
end)

local function PingAlive()
	return ping and CurTime() < ping.untilT and Active()
end

local function PingChar(ply)
	if not IsValid(ply) or not ply:Alive() then return end
	local c = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply) or ply
	if not IsValid(c) then c = ply end
	if c:IsDormant() then return end
	return c
end

hook.Add("PreDrawHalos", "HNS_PingHalo", function()
	if not PingAlive() then return end
	local list = {}
	for _, p in ipairs(ping.list) do
		local c = PingChar(p.ply)
		if c then list[#list + 1] = c end
	end
	if #list == 0 then return end
	local e = CurTime() - ping.at
	local k = math.Clamp(e / 0.3, 0, 1) * math.Clamp((ping.untilT - CurTime()) / 0.6, 0, 1)
	local pulse = 2 + math.abs(math.sin(e * 4)) * 3
	halo.Add(list, Color(235, 25, 25, 255 * k), pulse, pulse, 2, true, true)
end)

hook.Add("HUDPaint", "HNS_PingMarkers", function()
	if not PingAlive() then return end
	local lp = LocalPlayer()
	local e = CurTime() - ping.at
	local left = ping.untilT - CurTime()
	local k = math.Clamp(e / 0.3, 0, 1) * math.Clamp(left / 0.6, 0, 1)
	local w, h = ScrW(), ScrH()

	-- a red wash that flashes once and fades
	local flash = math.Clamp(1 - e / 0.8, 0, 1)
	if flash > 0 then
		surface.SetDrawColor(160, 10, 10, 50 * flash)
		surface.DrawRect(0, 0, w, h)
	end

	-- what is going on, and how long it lasts, painted out as it runs down
	local K = hg.Kit
	local head = IsSeeker() and "They are revealed" or "The hiders are revealed"
	local tw = K.TextW(head, "HNS_PopName")
	K.Glow(w / 2, TU(128), tw * 0.8, TU(70), 0, 0, 0, 170 * k)
	K.Text(head, "HNS_PopName", w / 2, TU(116), Color(226, 70, 62, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	K.Stroke(w / 2 - tw / 2, TU(136), tw, TU(9), math.Clamp(left / math.max(ping.untilT - ping.at, 0.1), 0, 1), 200, 44, 38, 235 * k)
	K.Text(ping.total .. (ping.total == 1 and " hider" or " hiders"), "HNS_Small", w / 2, TU(162), Color(214, 210, 202, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	-- a marker on each of them, through walls
	local eye = IsValid(lp) and lp:EyePos() or vector_origin
	for _, p in ipairs(ping.list) do
		if IsValid(p.ply) and not p.ply:Alive() then continue end
		local c = PingChar(p.ply)
		local pos = c and c:WorldSpaceCenter() or p.pos
		local sp = (pos + Vector(0, 0, 30)):ToScreen()
		if not sp.visible then continue end
		-- a red dot breathing under a ring of light
		local beat = math.abs(math.sin(e * 5))
		local r2 = TU(14)
		K.Glow(sp.x, sp.y, TU(26 + 8 * beat), TU(26 + 8 * beat), 235, 40, 34, (120 + 80 * beat) * k)
		K.Disc(sp.x, sp.y, TU(7 + 2 * beat), 20, 4, 4, 220 * k)
		K.Disc(sp.x, sp.y, TU(5 + 2 * beat), 240, 60, 52, 255 * k)
		local dist = math.Round(eye:Distance(pos) * 0.0254)
		draw.SimpleText(dist .. " m", "HNS_Cap", sp.x + 1, sp.y + r2 + TU(4) + 1, Color(0, 0, 0, 200 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		draw.SimpleText(dist .. " m", "HNS_Cap", sp.x, sp.y + r2 + TU(4), Color(240, 240, 240, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	end
end)

-- ============================================================================
-- Net
-- ============================================================================

local banner -- {at, winner, mine, reason, handed}

net.Receive("hns_start", function()
	role = net.ReadUInt(2)
	hideTime = net.ReadUInt(9) -- for the intro text (countdowns read the networked release time)
	introAt = CurTime()
	releasedAt = -100
	roundOver = false
	ping, banner = nil, nil
	popups = {}
	ResetMusic()
	-- the last round's end screen goes now, and its song with it: while that
	-- plays, every other song is faded to silence
	if hg.CancelRoundEndScreen then hg.CancelRoundEndScreen() end
	local menuMusic = hg.settingsUI and hg.settingsUI.Music
	if menuMusic and menuMusic.current == "roundend" then menuMusic.Stop() end

	if IsSeeker() then
		SendMelee()
		OpenWait()
	else
		CloseWait()
	end
end)

net.Receive("hns_released", function()
	releasedAt = CurTime()
	CloseWait()
	if not IsSeeker() then surface.PlaySound("ambient/alarms/warningbell1.wav") end
end)

net.Receive("hns_pursuit", function()
	pursuit = net.ReadBool()
end)

-- ============================================================================
-- Intro (everyone) and hider HUD
-- ============================================================================

-- once the camera intro has played, the title's black never comes back
local cineSeen = false
hook.Add("Think", "HNS_IntroCine", function()
	if InCine() then cineSeen = true elseif CurTime() - introAt < 1 then cineSeen = false end
end)

-- seconds into the title (nil when it isn't up), and how long it holds after it:
-- for hiders the picture stays black until the camera intro (it starts with the
-- round) takes over
local function IntroTime()
	local e = CurTime() - introAt
	local hold = not IsSeeker() and MODE.HNSCineCvar and MODE.HNSCineCvar:GetBool() and 4 or 0
	if e < 0 or e > INTRO_LEN + hold or InCine() or cineSeen then return nil, hold end
	return e, hold
end

-- no chat over the title or the camera intro. An open chat box stays usable, and
-- lines that came in meanwhile show up afterwards.
local chatHidden = false
hook.Add("Think", "HNS_IntroChat", function()
	local box = hg.chat
	if not IsValid(box) then chatHidden = false return end
	if (IntroTime() or InCine()) and not box:GetActive() then
		if box:IsVisible() then box:SetVisible(false) end
		chatHidden = true
	elseif chatHidden then
		-- the chat's own round-start hiding may still be running: it shows it then
		if not box:GetActive() and timer.Exists("ZChat_RoundStartShow") then return end
		chatHidden = false
		box:SetVisible(true)
		if box:GetActive() and IsValid(box.entry) then box.entry:RequestFocus() end
	end
end)

-- The hiders' own: you are already in the closet. Light falls through the slats
-- of the door. Somebody comes, stops, turns to face the door, and the light goes out.
local COME, STOP, TURN = 1.2, 3.5, 4.4
local shadow = {}
local function DropShadow()
	for _, k in ipairs({ "ent", "wep" }) do if IsValid(shadow[k]) then shadow[k]:Remove() end end
	shadow = {}
end
local function DrawShadow(e, w, h, dt)
	if not IsValid(shadow.ent) then
		if shadow.tried then return end
		shadow.tried = true
		local mdl = LocalPlayer():GetModel()
		for _, p in player.Iterator() do if p:GetNWBool("hns_lead") then mdl = p:GetModel() break end end
		local ent = ClientsideModel(mdl or "models/player/group01/male_07.mdl", RENDERGROUP_OTHER)
		if not IsValid(ent) then return end
		ent:SetNoDraw(true)
		ent:ResetSequence(ent:LookupSequence("walk_all"))
		ent:SetPoseParameter("move_x", 0.75)
		ent:SetPoseParameter("head_pitch", 8)
		local wep = ClientsideModel("models/weapons/w_crowbar.mdl", RENDERGROUP_OTHER)
		if IsValid(wep) then
			wep:SetNoDraw(true)
			wep:SetParent(ent)
			wep:AddEffects(EF_BONEMERGE)
		end
		shadow.ent, shadow.wep = ent, wep
	end
	local ent = shadow.ent
	local turn = Smooth((e - TURN) / 0.9)
	if e > STOP and not shadow.still then
		shadow.still = true
		ent:ResetSequence(ent:LookupSequence("idle_all_01"))
	end
	-- faces the door in the end, and comes a step closer
	ent:SetPos(Vector(26 * Smooth((e - TURN - 1) / 0.8), Lerp(math.Clamp((e - COME) / (STOP - COME), 0, 1), 120, 0), 0))
	ent:SetAngles(Angle(0, Lerp(turn, -90, 0), 0))
	-- the head goes first
	ent:SetPoseParameter("head_yaw", 62 * Smooth((e - STOP - 0.2) / 0.5) * (1 - turn))
	ent:FrameAdvance(dt)
	ent:InvalidateBoneCache()
	ent:SetupBones()
	cam.Start3D(Vector(112, 0, 50), Angle(0, 180, 0), 56, 0, 0, w, h, 2, 600)
		render.SuppressEngineLighting(true)
		render.ResetModelLighting(0, 0, 0)
		render.SetColorModulation(0, 0, 0)
		ent:DrawModel()
		if IsValid(shadow.wep) then shadow.wep:DrawModel() end
		render.SetColorModulation(1, 1, 1)
		render.SuppressEngineLighting(false)
	cam.End3D()
end

local function HiderIntro(e, hold)
	local K = hg.Kit
	local w, h = ScrW(), ScrH()
	local cine = hold > 0
	-- without the camera intro the black has to be gone at INTRO_LEN
	local out = cine and INTRO_LEN + 0.9 or INTRO_LEN - K.INTRO_OPEN
	if e >= out and not cine then
		if hg.IntroCamera then hg.IntroCamera(INTRO_LEN - e) end
		K.Reveal(K.IntroOpen(e, INTRO_LEN))
		return
	end
	surface.SetDrawColor(0, 0, 0, 255)
	surface.DrawRect(0, 0, w, h)
	if e > out then return end
	local a = math.Clamp((out - e) / 0.4, 0, 1)

	-- the light outside: flickers, then it is gone
	local off = out - 1.1
	local light = Smooth((e - 0.25) / 1.1) * a
	if e > off then light = 0 elseif e > off - 0.5 then light = light * (math.sin(e * 71) > -0.2 and 1 or 0.25) end
	if e > off and not shadow.off then
		shadow.off = true
		surface.PlaySound("buttons/lightswitch2.wav")
	end
	if light > 0 then
		-- the room outside
		surface.SetDrawColor(30 * light, 37 * light, 46 * light, 255)
		surface.DrawRect(0, 0, w, h)
		K.Glow(w * 0.5, h * 0.36, w * 0.52, h * 0.62, 176, 192, 210, 215 * light)
		if e > COME then
			DrawShadow(e, w, h, math.min(RealFrameTime(), 0.1))
			local step = math.floor((e - COME) / 0.56)
			if step ~= shadow.step and (e < STOP or e > TURN + 1 and e < TURN + 1.8) then
				shadow.step = step
				LocalPlayer():EmitSound("player/footsteps/wood" .. (step % 4 + 1) .. ".wav", 60, 88, 0.14 + 0.1 * math.min(step, 4))
			end
		end
		-- the door: slats, each with the light lying on its upper edge
		local step = math.floor(h / 17)
		local wood = math.floor(step * 0.56)
		for i = -1, 17 do
			local y = i * step
			surface.SetDrawColor(9, 8, 8, 255)
			surface.DrawRect(0, y, w, wood)
			K.Grad("d", 0, y + wood * 0.55, w, wood * 0.45, 58, 60, 62, 120 * light)
			surface.SetDrawColor(120, 130, 142, 60 * light)
			surface.DrawRect(0, y + wood - 1, w, 1)
		end
		-- its frame
		surface.SetDrawColor(5, 5, 5, 255)
		surface.DrawRect(0, 0, w * 0.13, h)
		surface.DrawRect(w * 0.87, 0, w * 0.13, h)
		K.Grad("l", w * 0.13, 0, w * 0.17, h, 5, 5, 5, 255)
		K.Grad("r", w * 0.7, 0, w * 0.17, h, 5, 5, 5, 255)
	end
	K.Grad("d", 0, h * 0.4, w, h * 0.27, 0, 0, 0, 255)
	surface.SetDrawColor(0, 0, 0, 255)
	surface.DrawRect(0, h * 0.67 - 1, w, h * 0.33 + 2)

	-- the words, under the door
	local mid = TEXT_ALIGN_CENTER
	local cap = K.Out((e - 0.3) / 0.6) * a
	K.Text("Hide and Seek", "FracK_Head", w / 2, h * 0.672, Color(150, 166, 188, 255 * cap), mid, mid, 0.6)
	if e > 0.9 then
		K.Text(K.Say("hns_hider_role", "You are a hider", 0, 0.9), "FracK_Title", w / 2, h * 0.745, Color(238, 235, 228, 255 * a * K.Out((e - 0.9) / 0.4)), mid, mid, 0.6)
	end
	local with, against = 0, 0
	for _, p in player.Iterator() do
		if p ~= LocalPlayer() and p:Alive() then
			if p:Team() == 0 then against = against + 1 elseif p:Team() == 1 then with = with + 1 end
		end
	end
	local gk = K.Out((e - 2) / 0.7) * a
	draw.SimpleText("The seekers come in " .. hideTime .. " seconds. Barricade, heal, stay quiet.", "FracK_Large", w / 2, h * 0.822, Color(206, 202, 194, 255 * gk), mid, mid)
	local nk = K.Out((e - 2.7) / 0.7) * a
	if against > 0 then
		local who = (with == 0 and "You hide alone" or (with == 1 and "One other hides" or with .. " others hide") .. " with you")
			.. (against == 1 and ", one seeker is looking" or ", " .. against .. " seekers are looking")
		draw.SimpleText(who, "FracK_Text", w / 2, h * 0.87, Color(140, 150, 166, 255 * nk), mid, mid)
	end
	K.Grain(0, 0, w, h, 4 * a)
end
hook.Add("Think", "HNS_IntroShadow", function()
	if IsValid(shadow.ent) and not IntroTime() then DropShadow() end
	if shadow.tried and not IntroTime() then shadow = {} end
end)

local function DrawIntro()
	local e, hold = IntroTime()
	if not e then return end
	if IsSeeker() then
		-- theirs is part of the waiting screen; this is only for when that is not up
		if not IsValid(waitPanel) then MODE.HNSSeekerIntro(e) end
		return
	end
	local ok, err = pcall(HiderIntro, e, hold)
	if not ok and not shadow.err then shadow.err = true ErrorNoHalt("[hideandseek] hider intro: " .. tostring(err) .. "\n") end
end

function MODE.HNSSeekerIntro(e)
	local name, goal, col
	if role == ROLE_LEAD then
		name, goal, col = "Lead Seeker", "Kill them all.", Color(176, 26, 22)
	else
		name, goal, col = "Seeker", "Find every one of them.", Color(176, 26, 22)
	end
	hg.Kit.Intro(e, {
		len = INTRO_LEN,
		title = "Hide and Seek",
		role = name,
		col = col,
		goal = goal,
		keep = true, -- they go on to pick a weapon
	})
end
-- after every HUDPaint hook, so its black covers the whole HUD (the spectator
-- names used to be drawn over it)
hook.Remove("HUDPaint", "HNS_Intro")
hook.Add("PostDrawHUD", "HNS_Intro", function()
	if not IntroTime() then return end
	cam.Start2D()
		render.SetScissorRect(0, 0, 0, 0, false)
		surface.SetAlphaMultiplier(1)
		draw.NoTexture()
		DrawIntro()
	cam.End2D()
end)

hook.Add("HUDPaint", "HNS_HiderHUD", function()
	if not Active() or IsSeeker() or InCine() then return end
	local lp = LocalPlayer()
	if not IsValid(lp) or not lp:Alive() then return end
	local w = ScrW()

	local t = ReleaseAt()
	if t > 0 and CurTime() < t then
		local left = t - CurTime()
		hg.Kit.Glow(w / 2, TU(62), TU(230), TU(80), 0, 0, 0, 170)
		hg.Kit.Text("The seekers come in", "HNS_Small", w / 2, TU(38), Color(190, 186, 178), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		hg.Kit.Text(string.FormattedTime(left, "%01i:%02i"), "HNS_Big", w / 2, TU(78), left < 10 and Color(220, 60, 60) or Color(235, 235, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	elseif CurTime() - releasedAt < 5 then
		local a = math.Clamp(5 - (CurTime() - releasedAt), 0, 1)
		hg.Kit.Text("They are here", "HNS_Big", w / 2, TU(150), Color(220, 50, 50, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end)

-- ============================================================================
-- Top timers (everyone, once the seekers are out): until the hiders win, and
-- until the next ping. Kills pull the ping closer; the cut flashes beside it.
-- ============================================================================

local lastNextPing, pingCut
hook.Add("HUDPaint", "HNS_Timers", function()
	if not Active() or not Released() or roundOver or InCine() then lastNextPing = nil return end
	local w = ScrW()
	local now = CurTime()
	local winLeft = math.max(RoundEndAt() - now, 0)
	local np = GetGlobalFloat("hns_next_ping", 0)
	local pingLeft = np > 0 and math.max(np - now, 0) or nil

	-- the next ping jumped closer: show how much
	if lastNextPing and np > 0 and np < lastNextPing - 1 and np > now then
		pingCut = { at = RealTime(), amt = math.Round(lastNextPing - np) }
	end
	lastNextPing = np

	-- two clocks side by side at the top, on nothing but a little shadow
	local K = hg.Kit
	local bw, bh, gap = TU(190), TU(62), TU(30)
	local y = TU(18)
	local x1 = w / 2 - bw - gap / 2
	local x2 = w / 2 + gap / 2
	K.Glow(w / 2, y + bh / 2, bw * 1.7, bh * 1.35, 0, 0, 0, 165)
	local function Clock(x, label, secs, col, pulse)
		local cx = x + bw / 2
		K.Text(label, "HNS_Cap", cx, y + TU(10), Color(184, 180, 172), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		K.Text(secs and string.FormattedTime(secs, "%01i:%02i") or "--:--", "HNS_Med", cx, y + TU(38), Color(col.r + (255 - col.r) * pulse, col.g, col.b), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	local endPulse = winLeft <= 60 and math.abs(math.sin(now * 2)) * 0.5 or 0
	Clock(x1, "Hiders win in", winLeft, winLeft <= 60 and Color(92, 148, 240) or Color(234, 230, 222), endPulse)
	local soon = pingLeft and pingLeft <= 5
	Clock(x2, "Next reveal", pingLeft, soon and Color(238, 66, 58) or Color(214, 92, 84), soon and math.abs(math.sin(now * 6)) * 0.6 or 0)

	-- the wait running down, as a painted line under it
	if pingLeft then
		local k = math.Clamp(pingLeft / (MODE.HNS_PING_EVERY or 45), 0, 1)
		K.Stroke(x2 + TU(20), y + bh - TU(6), bw - TU(40), TU(8), k, 200, 48, 42, 230)
	end
	if pingCut then
		local e = RealTime() - pingCut.at
		if e > 1.8 then pingCut = nil else
			local a = math.Clamp(e / 0.15, 0, 1) * math.Clamp((1.8 - e) / 0.6, 0, 1)
			draw.SimpleText("-" .. pingCut.amt .. "s", "HNS_Big", x2 + bw + TU(14), y + bh / 2 - EaseOut(e / 1.8) * TU(14), Color(235, 60, 60, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end
end)

-- ============================================================================
-- Seeker execution prompt (same placement as the traitor ability prompts).
-- The target comes from MODE.HNSExecTarget, which ignores the seeker's own
-- body: after an execution that body sat on the eye trace and the prompt
-- never came back.
-- ============================================================================

local function CanExecuteWith(wep)
	if not IsValid(wep) or not MH then return false end
	local cls = wep:GetClass()
	return (MH.ByWeapon and MH.ByWeapon[cls]) or (MH.KillsFor and MH.KillsFor[cls]) or (MH.NewFor and MH.NewFor[cls])
end

local EXEC_READY, EXEC_BEHIND, EXEC_WEAPON = 1, 2, 3
local EXEC_TEXT = { "Execute", "Get behind them", "Take out your melee weapon" }
local EXEC_KEYS = { "Alt", "E" }
local exec = { k = 0, ready = 0 } -- what is shown, easing towards what is true

-- who, and what is missing
local function ExecState(lp)
	if not Active() or not IsSeeker() or InCine() then return end
	if not IsValid(lp) or not lp:Alive() or lp:GetNWFloat("MH_Kill", 0) > CurTime() then return end
	-- the server picks the target (it knows who seeks); the local guess is only
	-- a fallback for the moment before the networked value arrives
	local victim = lp:GetNWEntity("hns_exec")
	if not IsValid(victim) or not victim:IsPlayer() or not victim:Alive() then
		victim = nil
		if Released() and MODE.HNSExecTarget then victim = MODE.HNSExecTarget(lp, 130) end
	end
	if not IsValid(victim) or victim == lp then return end
	if victim:GetNWFloat("MH_Kill", 0) > CurTime() then return end -- already in someone's hands
	-- on the floor: any weapon, any angle (sv_hns_slam.lua)
	local char = hg.GetCurrentCharacter and hg.GetCurrentCharacter(victim)
	if IsValid(char) and char:IsRagdoll() then return victim, EXEC_READY end
	if not CanExecuteWith(lp:GetActiveWeapon()) then return victim, EXEC_WEAPON end
	local behind = lp:GetPos() - victim:GetPos()
	behind.z = 0
	if behind:GetNormalized():Dot(Angle(0, victim:EyeAngles().yaw, 0):Forward()) > -0.4 then return victim, EXEC_BEHIND end
	return victim, EXEC_READY
end

-- how far round them you are: the open side of the ring is where you have to be,
-- the dot is you
local function Ring(cx, cy, r, a, victim, lp)
	local K = hg.Kit
	local to = lp:GetPos() - victim:GetPos()
	local off = math.rad(math.AngleDifference(to:Angle().y, victim:EyeAngles().y)) -- 0 = right in front of them
	for i = 0, 23 do
		local a1, a2 = i / 24 * math.pi * 2, (i + 1) / 24 * math.pi * 2
		local back = math.cos((a1 + a2) / 2) < -0.4
		K.Line(cx - math.sin(a1) * r, cy - math.cos(a1) * r, cx - math.sin(a2) * r, cy - math.cos(a2) * r, TU(back and 4 or 2),
			back and 214 or 120, back and 60 or 116, back and 52 or 110, (back and 255 or 120) * a)
	end
	K.Disc(cx - math.sin(off) * r, cy - math.cos(off) * r, TU(6), 240, 236, 228, 255 * a)
end

-- A scrap of dark paper hung beside them on a line: which execution it will be,
-- and the keys. Not ready yet, the same scrap says what is missing.
hook.Add("HUDPaint", "HNS_ExecutePrompt", function()
	local lp = LocalPlayer()
	local victim, state = ExecState(lp)
	local dt = math.min(FrameTime(), 0.1)
	exec.k = math.Approach(exec.k, victim and 1 or 0, dt / (victim and 0.2 or 0.16))
	if victim then
		local name = lp:GetNWString("hns_exec_name", "")
		exec.title = state == EXEC_READY and (name ~= "" and name or EXEC_TEXT[1]) or EXEC_TEXT[state]
		exec.state = state
		local char = hg.GetCurrentCharacter and hg.GetCurrentCharacter(victim) or victim
		if not IsValid(char) then char = victim end
		local b = char:LookupBone("ValveBiped.Bip01_Spine2")
		local pos = b and char:GetBonePosition(b) or char:WorldSpaceCenter()
		local sp = pos:ToScreen()
		-- glides with them; a new target is jumped to
		if exec.victim ~= victim or not exec.x then exec.x, exec.y, exec.w = sp.x, sp.y, nil end
		exec.victim = victim
		local f = 1 - math.exp(-18 * dt)
		exec.x, exec.y = Lerp(f, exec.x, sp.x), Lerp(f, exec.y, sp.y)
	end
	exec.ready = math.Approach(exec.ready, (victim and state == EXEC_READY) and 1 or 0, dt / 0.2)
	if exec.k <= 0 or not exec.title then exec.w = nil return end

	local K = hg.Kit
	local a, r = Smooth(exec.k), Smooth(exec.ready)
	local ready = exec.state == EXEC_READY
	local pad = TU(22)
	local font = ready and "HNS_Exec" or "HNS_ExecHint"
	local ring = exec.state == EXEC_BEHIND and TU(58) or 0
	local tw = K.TextW(exec.title, font)
	local want = math.max(tw, ready and TU(150) or 0) + pad * 2 + ring
	local f = 1 - math.exp(-16 * dt)
	exec.w = exec.w and Lerp(f, exec.w, want) or want
	local w, full = exec.w, Lerp(r, TU(66), TU(118))
	local h = full * a

	-- beside them, on whichever side there is room
	local side = exec.x > ScrW() * 0.62 and -1 or 1
	exec.side = exec.side and Lerp(1 - math.exp(-10 * dt), exec.side, side) or side
	local cx = math.Clamp(exec.x + exec.side * (TU(110) + w / 2), w / 2 + TU(20), ScrW() - w / 2 - TU(20))
	local cy = math.Clamp(exec.y - TU(46), TU(150), ScrH() - TU(170))
	local x, y = cx - w / 2, cy - h / 2

	-- the line to them, drawn out from their back
	local ex, ey = cx - exec.side * w / 2, cy
	K.Line(exec.x, exec.y, Lerp(a, exec.x, ex), Lerp(a, exec.y, ey), TU(2), Lerp(r, 170, 214), Lerp(r, 165, 54), Lerp(r, 158, 46), 200 * a)
	K.Disc(exec.x, exec.y, TU(4), Lerp(r, 200, 226), Lerp(r, 196, 62), Lerp(r, 188, 54), 235 * a)

	K.Plate(x, y, w, h, 244 * a, 5)
	if a < 0.55 then return end
	local ta = (a - 0.55) / 0.45
	if not ready then
		draw.SimpleText(K.Say("hns_exec_h", exec.title), font, x + pad + ring, cy, Color(216, 210, 201, 255 * ta), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if ring > 0 and IsValid(exec.victim) then Ring(x + pad + TU(20), cy, TU(18), ta, exec.victim, lp) end
		return
	end

	-- the name of it, underlined in red as it becomes possible
	draw.SimpleText(K.Say("hns_exec_t", exec.title), font, x + pad, y + h * 0.33, Color(240, 235, 227, 255 * ta), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	K.Stroke(x + pad - TU(4), y + h * 0.5, tw + TU(14), TU(8), K.Out(r), 196, 34, 28, 255 * ta)
	local kx, ky = x + pad, y + h * 0.61
	for i, key in ipairs(EXEC_KEYS) do
		kx = kx + K.Key(kx, ky, key, 255 * ta, true) + TU(6)
		if i == 1 then
			draw.SimpleText("+", "HNS_Cap", kx, ky + TU(13), Color(180, 175, 168, 255 * ta), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			kx = kx + TU(16)
		end
	end
end)
-- ============================================================================
-- Round end: the red "THE SEEKERS WIN" (or blue hiders) banner. It holds,
-- then the band grows to fill the screen and the title rises and shrinks
-- into the heading of the Hide and Seek round end (cl_roundend_hns.lua),
-- which opens under it at that exact moment: one continuous move.
-- ============================================================================

local BANNER_HOLD, BANNER_MORPH = 3.0, 1.2
local BANNER_HANDOFF = BANNER_HOLD + BANNER_MORPH
local TITLE_SCALE = 0.56
local function TitleY() return TU(88) end
local TITLE_LEFT = 110

hg.HNSResult = hg.HNSResult or {}

local function BannerText(winner, reason)
	if winner == 1 then
		return Color(40, 110, 220), "The hiders survived", reason == "wiped" and "Every seeker is dead." or "The seekers ran out of time."
	elseif winner == 0 then
		return Color(200, 35, 35), "The seekers win", "Every hider was found."
	end
	return Color(150, 150, 150), "Nobody made it", "There is no one left."
end

-- the title at (cx, cy), scaled; shared with the round-end screen so the two line up
function hg.HNSDrawTitle(cx, cy, scale, alpha, winner, sweep)
	local res = hg.HNSResult or {}
	local col, title = BannerText(winner or res.winner, res.reason)
	local m = Matrix()
	m:Translate(Vector(cx, cy, 0))
	m:Scale(Vector(scale, scale, 1))
	local clip = DisableClipping(true)
	render.PushFilterMin(TEXFILTER.ANISOTROPIC)
	render.PushFilterMag(TEXFILTER.ANISOTROPIC)
	cam.PushModelMatrix(m, true)
		-- the winners' colour is brushed on, the words lie on top
		local K = hg.Kit
		local tw = K.TextW(title, "HNS_Title")
		K.Stroke(-tw / 2 - TU(50), -TU(66), tw * 1.16 + TU(120), TU(132), sweep or 1, col.r * 0.78, col.g * 0.78, col.b * 0.78, 255 * alpha)
		K.Text(title, "HNS_Title", 0, 0, Color(244, 240, 232, 255 * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 0.5)
	cam.PopModelMatrix()
	render.PopFilterMag()
	render.PopFilterMin()
	DisableClipping(clip)
end
-- it comes to rest top left, over the round end's timeline
function hg.HNSTitleLayout(winner)
	local res = hg.HNSResult or {}
	local _, title = BannerText(winner or res.winner, res.reason)
	return TU(TITLE_LEFT) + hg.Kit.TextW(title, "HNS_Title") * TITLE_SCALE / 2, TitleY(), TITLE_SCALE
end
function hg.HNSBannerText(winner)
	local res = hg.HNSResult or {}
	return BannerText(winner or res.winner, res.reason)
end

-- the Hide and Seek screen could not open (or kept failing): fall back to the
-- normal round end, so a round always ends on a screen
function hg.HNSRoundEndFailed()
	print("[hideandseek] custom round end unavailable: showing the normal round end")
	hg.HNSSkipUntil = CurTime() + 40
	if banner then banner.handed = true banner.handAt = RealTime() - 2 end
	local p = hg.FracRoundEndPanel
	if IsValid(p) and p.isHNS then p:Remove() hg.FracRoundEndPanel = nil end
	if hg.OpenRoundEndScreen then hg.OpenRoundEndScreen({}, {}) end
end

-- is this round end Hide and Seek's?
function hg.HNSRoundEndWanted()
	if hg.HNSSkipUntil and CurTime() < hg.HNSSkipUntil then return false end
	local r = hg.HNSResult
	if r and r.time and CurTime() - r.time < 60 then return true end
	local RE = hg.FracRoundEndData
	if RE and RE.time and CurTime() - RE.time < 60 then
		local m = string.lower(RE.modeName or "")
		if m == "hide and seek" or m == "hideandseek" then return true end
	end
	return false
end

-- the banner is still to hand off (or its message is about to arrive)
function hg.HNSBannerPending()
	if banner and not banner.handed then return true end
	local r = hg.HNSResult
	local RE = hg.FracRoundEndData
	if RE and RE.time and CurTime() - RE.time < 2.5 and not (r and r.time and CurTime() - r.time < 60) then return true end
	return false
end

net.Receive("hns_end", function()
	local winner = net.ReadUInt(2)
	local lasted, wait = net.ReadUInt(12), net.ReadUInt(9)
	local roster = {}
	for i = 1, net.ReadUInt(8) do
		local r = { ply = net.ReadEntity(), seeker = net.ReadBool(), lead = net.ReadBool(), alive = net.ReadBool() }
		if r.seeker then
			r.found, r.execs = net.ReadUInt(8), net.ReadUInt(8)
		elseif net.ReadBool() then
			r.fate = { t = net.ReadUInt(12), by = net.ReadString(), exec = net.ReadBool(), how = net.ReadString() }
		end
		roster[i] = r
	end
	CloseWait()
	roundOver = true
	pursuit, ping = false, nil
	popups = {} -- nothing left hanging over the banner

	local reason
	if winner == 1 then
		local anySeeker = false
		for _, r in ipairs(roster) do if r.seeker and r.alive then anySeeker = true break end end
		reason = anySeeker and "time" or "wiped"
	end

	local seeker = IsSeeker()
	local mine
	if winner == 0 then mine = seeker elseif winner == 1 then mine = not seeker end
	banner = { at = CurTime(), winner = winner, mine = mine }
	hg.HNSResult = { winner = winner, mine = mine, time = CurTime(), roster = roster, reason = reason, role = role, lasted = lasted, wait = wait }
	surface.PlaySound(winner == 1 and "ambient/alarms/warningbell1.wav" or "ambient/machines/thumper_hit.wav")

	if winner == 1 then
		chat.AddText(Color(40, 110, 220), "The hiders have survived.")
	elseif winner == 0 then
		chat.AddText(Color(190, 30, 30), "The seekers have won.")
	else
		chat.AddText(Color(160, 160, 160), "Nobody made it.")
	end
end)

-- no banner (its message never came): open the round end anyway
hook.Add("Think", "HNS_RoundEndFallback", function()
	if banner or not hg.HNSRoundEndWanted or not hg.OpenHNSRoundEnd then return end
	local RE = hg.FracRoundEndData
	if not RE or not RE.time or CurTime() - RE.time < 2.6 or CurTime() - RE.time > 20 then return end
	-- it did open (and may be closed again already, by a skip vote): not again
	if IsValid(hg.FracRoundEndPanel) then hg.HNSFallbackDone = RE.time return end
	if zb.ROUND_STATE == 1 or introAt > RE.time then return end
	if hg.HNSRoundEndWanted() and hg.HNSFallbackDone ~= RE.time then
		hg.HNSFallbackDone = RE.time
		hg.OpenHNSRoundEnd()
		local p = hg.FracRoundEndPanel
		if not (IsValid(p) and p.isHNS) then hg.HNSRoundEndFailed() end
	end
end)

-- hand off: the round end opens under the banner's last frame
hook.Add("Think", "HNS_BannerHandoff", function()
	if not banner or banner.handed then return end
	if CurTime() - banner.at < BANNER_HANDOFF then return end
	banner.handed = true
	banner.handAt = RealTime()
	local ok, err = true, nil
	if hg.OpenHNSRoundEnd then ok, err = pcall(hg.OpenHNSRoundEnd) end
	if not ok then ErrorNoHalt("[hideandseek] round end failed: " .. tostring(err) .. "\n") end
	local p = hg.FracRoundEndPanel
	if not (IsValid(p) and p.isHNS) then hg.HNSRoundEndFailed() end
end)

hook.Add("DrawOverlay", "HNS_EndBanner", function()
	if not banner then return end
	local e = CurTime() - banner.at
	local w, h = ScrW(), ScrH()
	local canHand = hg.OpenHNSRoundEnd ~= nil

	if banner.handed then
		local p = hg.FracRoundEndPanel
		-- a frame of overlap, then the screen carries on by itself
		if (IsValid(p) and RealTime() - banner.handAt > 0.05) or RealTime() - banner.handAt > 1 then banner = nil return end
	end
	-- no round end to hand to: fade out as before
	local fade = 1
	if not canHand then
		fade = math.Clamp((BANNER_HANDOFF + 0.8 - e) / 0.8, 0, 1)
		if fade <= 0 then banner = nil return end
	end

	local col, title, sub = BannerText(banner.winner, (hg.HNSResult or {}).reason)
	local open = EaseOut(e / 0.6)
	local mk = canHand and Smooth((e - BANNER_HOLD) / BANNER_MORPH) or 0
	local a = math.Clamp(e / 0.4, 0, 1) * fade

	-- the band: grows to fill the screen while the title rises
	local bh = Lerp(mk, h * 0.26 * open, h + 4)
	local cy = Lerp(mk, h / 2, h / 2)
	surface.SetDrawColor(0, 0, 0, Lerp(mk, 225, 255) * a)
	surface.DrawRect(0, cy - bh / 2, w, bh)
	-- its torn edges, off the screen by the time it has grown
	local te = TU(30)
	hg.Kit.Sheet(0, cy - bh / 2 - te, w, te, 0, 0, 0, Lerp(mk, 225, 255) * a, 4, false, te)
	hg.Kit.Sheet(0, cy + bh / 2, w, te, 0, 0, 0, Lerp(mk, 225, 255) * a, 9, true, te)

	local rx, ry = hg.HNSTitleLayout(banner.winner)
	local tx, ty, ts = Lerp(mk, w / 2, rx), Lerp(mk, h * 0.47, ry), Lerp(mk, 1, TITLE_SCALE)
	hg.HNSDrawTitle(tx, ty, ts, a, banner.winner, hg.Kit.Out((e - 0.25) / 0.6))

	local sa = a * (1 - math.Clamp(mk * 2.5, 0, 1))
	draw.SimpleText(sub, "HNS_Small", w / 2, h * 0.56, Color(206, 202, 194, 255 * sa), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	if banner.mine ~= nil then
		local you = banner.mine and "Your team won" or "Your team lost"
		draw.SimpleText(you, "HNS_Small", w / 2, h * 0.588, banner.mine and Color(230, 230, 230, 255 * sa) or Color(140, 140, 140, 255 * sa), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end)

-- ============================================================================
-- Console tests (client)
-- ============================================================================

-- hns_banner_test [0|1]: play the round-end banner and the screen it turns into
concommand.Add("hns_banner_test", function(_, _, args)
	local winner = tonumber(args[1] or "0") == 1 and 1 or 0
	local roster = {}
	local first = true
	for _, p in player.Iterator() do
		if p:Team() ~= TEAM_SPECTATOR then
			local n = #roster
			local r = { ply = p, seeker = first, lead = first, alive = first or (winner == 1 and n % 2 == 0), found = 0, execs = 0 }
			roster[n + 1] = r
			if not r.alive then
				r.fate = { t = math.min(62 + n * 27, 290), by = roster[1].ply:Nick(), exec = n % 3 == 1, how = n % 3 == 1 and "Torn throat" or "" }
				roster[1].found, roster[1].execs = roster[1].found + 1, roster[1].execs + (r.fate.exec and 1 or 0)
			end
			first = false
		end
	end
	banner = { at = CurTime(), winner = winner, mine = true }
	hg.HNSResult = { winner = winner, mine = true, time = CurTime(), roster = roster, reason = "time", role = role, test = true, lasted = 300, wait = 60 }
end)

-- hns_music_status: what the music is doing right now
concommand.Add("hns_music_status", function()
	local M = hg.settingsUI and hg.settingsUI.Music
	local states = { [0] = "stopped", "playing", "paused", "stalled" }
	print(("[hideandseek] active %s, released %s, round over %s, %.1f s since the intro; menu song %s, other music at %d%%"):format(
		tostring(Active()), tostring(Released()), tostring(roundOver), CurTime() - introAt, tostring(M and M.current or "none"), (M and M.duck or 1) * 100))
	for name, t in pairs(TRACKS) do
		local on = IsValid(t.ch)
		print(("  %-8s %s, volume %.2f of %.2f%s%s"):format(name, on and (states[t.ch:GetState()] or "?") .. (" at %.0f s"):format(t.ch:GetTime() or 0) or "not loaded",
			t.vol, t.target, t.loading and ", loading" or "", t.err and ", last error " .. t.err or ""))
	end
end)

-- hns_music_test <intro|ongoing|pursuit|ending|stop>: hear a track (as the director would play it)
concommand.Add("hns_music_test", function(_, _, args)
	local which = args[1] or "stop"
	for name, t in pairs(TRACKS) do
		if name ~= which then StopTrack(t) end
	end
	if which == "ending" then
		StopEnding()
		sound.PlayFile("sound/fractured/hns_ending.ogg", "noplay noblock", function(ch)
			if IsValid(ch) then ch:SetVolume(VOL.ending) ch:Play() ending = { ch = ch, started = true, vol = VOL.ending } end
		end)
	elseif TRACKS[which] then
		local t = TRACKS[which]
		sound.PlayFile(t.path, "noplay noblock", function(ch)
			if not IsValid(ch) then print("[hideandseek] could not load " .. t.path) return end
			local pos = t.startAt
			if pos and (ch:GetLength() or 0) > pos + 1 then ch:SetTime(pos) end
			ch:SetVolume(VOL[which] or 0.3)
			ch:Play()
			timer.Simple(20, function() if IsValid(ch) then ch:Stop() end end)
			print(("[hideandseek] %s: %.1f s long, playing from %.1f s for 20 s"):format(which, ch:GetLength() or 0, ch:GetTime() or 0))
		end)
	else
		StopEnding()
	end
end)
