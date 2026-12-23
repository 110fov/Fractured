local MODE = MODE

-- (cl_ loads before sh_ in a mode folder: keep these literal, read MODE.* only at runtime)
local ROLE_HIDER, ROLE_SEEKER, ROLE_LEAD = 0, 1, 2
local INTRO_LEN = 7.5

local meleeCvar = CreateClientConVar("hg_hns_melee", "1", true, false, "Hide and Seek: seeker melee choice (1 Buck 120, 2 Fire Axe, 3 Hatchet)", 1, 3)
local leadMeleeCvar = CreateClientConVar("hg_hns_lead_melee", "1", true, false, "Hide and Seek: lead seeker weapon choice (1 Hammer, 2 Drill, 3 Tri-Dagger)", 1, 3)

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
	mk("HNS_Cap", 15, 600)
	mk("HNS_Small", 20, 400)
	mk("HNS_Med", 28, 500)
	mk("HNS_PopName", 30, 600, true)
	mk("HNS_Big", 44, 600, true)
	mk("HNS_Title", 110, 700, true)
	mk("HNS_Exec", 46, 700, true)
	mk("HNS_ExecHint", 25, 500, true)
	mk("HNS_Key", 19, 700)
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
		net.WriteUInt(math.Clamp(MeleeCvar():GetInt(), 1, 3), 2)
		net.WriteBool(role == ROLE_LEAD)
	net.SendToServer()
end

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

local function Scr(text, delay)
	local sc = hg.FracScramble and hg.FracScramble(text) or { text = text }
	if hg.FracScrambleStart then hg.FracScrambleStart(sc, delay or 0, 0.45) end
	return sc
end
local function ScrText(sc) return hg.FracScrambleText and hg.FracScrambleText(sc) or sc.text end
local KIT_LEAD = { "Sledgehammer in hand", "RGD-5 + smoke grenade", "Plate vest, helmet, ballistic mask" }
local KIT_ALL = { "Bandages", "Painkillers", "Tourniquet" }
local DESC = {
	weapon_buck200knife = "Quick, quiet blade",
	weapon_hg_fireaxe = "Heavy and brutal",
	weapon_hatchet = "Light chopping axe",
	weapon_hammer = "Fast blunt swings",
	weapon_drill = "Slow and vicious",
	weapon_tridagger = "Fast, deep stabs",
}
local grad = Material("gui/gradient_down")
local gradUp = Material("gui/gradient_up")
local gradSide = Material("gui/gradient")

local function Ring(cx, cy, r, seg)
	local pts = {}
	for k = 0, seg - 1 do
		local an = k / seg * math.pi * 2
		pts[#pts + 1] = { x = cx + math.cos(an) * r, y = cy + math.sin(an) * r }
	end
	return pts
end

local function OpenWait()
	CloseWait()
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
	local cardW, cardH, gap = TU(260), TU(150), TU(26)
	local total = #list * cardW + (#list - 1) * gap
	local cardY = math.floor(H * 0.555)

	-- dust drifting up through the light
	local dust = {}
	for i = 1, 70 do
		dust[i] = { x = math.Rand(0, W), y = math.Rand(0, H), v = math.Rand(6, 22), s = math.random(1, 2), a = math.Rand(10, 45), ph = math.Rand(0, 6) }
	end

	local cards, sparks, rings = {}, {}, {}
	local flashAt, lastTick = -10, nil

	for i, m in ipairs(list) do
		local c = { m = m, hov = 0, sel = cvar:GetInt() == i and 1 or 0, press = -10, x = W / 2 - total / 2 + (i - 1) * (cardW + gap), y = cardY }
		c.status = Scr(c.sel > 0 and "SELECTED" or "CLICK TO SELECT", 0)
		cards[i] = c
		local b = vgui.Create("DButton", p)
		b:SetText("")
		b:SetSize(cardW, cardH)
		b:SetPos(c.x, c.y)
		b.Paint = function() return true end
		b.OnCursorEntered = function()
			if cvar:GetInt() ~= i then surface.PlaySound("ui/buttonrollover.wav") end
		end
		b.DoClick = function(s)
			local mx, my = s:CursorPos()
			local now = RealTime()
			c.press, c.px, c.py = now, c.x + mx, c.y + my
			flashAt = now
			-- sparks out of the click, a ring off the card
			for k = 1, 18 do
				local an = math.Rand(0, math.pi * 2)
				local sp = math.Rand(TU(120), TU(420))
				sparks[#sparks + 1] = { x = c.px, y = c.py, vx = math.cos(an) * sp, vy = math.sin(an) * sp - TU(120), life = math.Rand(0.35, 0.8), t = now, red = math.random() < 0.7 }
			end
			rings[#rings + 1] = { c = c, t = now }
			surface.PlaySound("physics/metal/weapon_impact_soft" .. math.random(1, 3) .. ".wav")
			if cvar:GetInt() == i then
				c.status = Scr("SELECTED", 0)
				return
			end
			surface.PlaySound("buttons/lightswitch2.wav")
			for j, o in ipairs(cards) do
				if j ~= i and o.wasSel then o.status = Scr("CLICK TO SELECT", 0.05) end
			end
			c.status = Scr("SELECTED", 0.05)
			RunConsoleCommand(cvar:GetName(), tostring(i))
			timer.Simple(0, SendMelee) -- after the cvar updates
		end
		c.btn = b
	end

	local function DrawCard(c, i, a, now, dt)
		local selected = cvar:GetInt() == i
		c.wasSel = selected
		c.hov = Lerp(math.min(1, dt * 12), c.hov, (IsValid(c.btn) and c.btn:IsHovered()) and 1 or 0)
		c.sel = Lerp(math.min(1, dt * 9), c.sel, selected and 1 or 0)
		local pe = now - c.press
		-- the press: dips in, springs back past rest, settles
		local punch = pe < 0.45 and (-0.06 * math.exp(-pe * 9) * math.cos(pe * 22)) or 0
		local scale = 1 + 0.025 * c.hov + punch
		local cx, cy = c.x + cardW / 2, c.y + cardH / 2 - TU(6) * c.hov
		local m = Matrix()
		m:Translate(Vector(cx, cy, 0))
		m:Scale(Vector(scale, scale, 1))
		m:Translate(Vector(-cardW / 2, -cardH / 2, 0))
		cam.PushModelMatrix(m, true)
			local w, h = cardW, cardH
			-- shadow, body
			surface.SetDrawColor(0, 0, 0, 150 * a)
			surface.DrawRect(TU(4), TU(6), w, h)
			surface.SetDrawColor(12 + 6 * c.hov, 12 + 4 * c.hov, 14 + 4 * c.hov, 255 * a)
			surface.DrawRect(0, 0, w, h)
			-- red light rising from the bottom when chosen
			surface.SetMaterial(gradUp)
			surface.SetDrawColor(150, 18, 18, 90 * c.sel * a)
			surface.DrawTexturedRect(0, h * 0.35, w, h * 0.65)
			draw.NoTexture()
			-- outline, brighter on hover; corner ticks when chosen
			surface.SetDrawColor(255, 255, 255, (22 + 50 * c.hov + 30 * c.sel) * a)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
			local tk = TU(12)
			surface.SetDrawColor(230, 50, 50, 255 * c.sel * a)
			surface.DrawRect(-TU(3), -TU(3), tk, 2) surface.DrawRect(-TU(3), -TU(3), 2, tk)
			surface.DrawRect(w + TU(3) - tk, -TU(3), tk, 2) surface.DrawRect(w + TU(1), -TU(3), 2, tk)
			surface.DrawRect(-TU(3), h + TU(1), tk, 2) surface.DrawRect(-TU(3), h + TU(3) - tk, 2, tk)
			surface.DrawRect(w + TU(3) - tk, h + TU(1), tk, 2) surface.DrawRect(w + TU(1), h + TU(3) - tk, 2, tk)
			-- the bar grows out from the middle
			local bw = w * c.sel
			surface.SetDrawColor(190, 25, 25, 255 * a)
			surface.DrawRect(w / 2 - bw / 2, h - TU(4), bw, TU(4))
			-- text
			draw.SimpleText(string.format("%02d", i), "HNS_Cap", TU(12), TU(10), Color(200, 50, 50, (120 + 135 * c.sel) * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			local v = 225 + 30 * math.max(c.hov, c.sel)
			draw.SimpleText(c.m.name, "HNS_Med", w / 2, h * 0.36, Color(v, v - 25 * c.hov * (1 - c.sel), v - 25 * c.hov * (1 - c.sel), 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(DESC[c.m.class] or "", "HNS_Small", w / 2, h * 0.57, Color(130, 130, 130, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(ScrText(c.status), "HNS_Cap", w / 2, h * 0.8, selected and Color(225, 60, 60, 255 * a) or Color(115 + 60 * c.hov, 115 + 60 * c.hov, 115 + 60 * c.hov, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			-- click: a white flash and a ripple from where it was hit
			if pe < 0.6 then
				local f = 1 - pe / 0.6
				surface.SetDrawColor(255, 255, 255, 70 * f * f * a)
				surface.DrawRect(0, 0, w, h)
				local lx, ly = (c.px or cx) - c.x, (c.py or cy) - c.y
				local r = EaseOut(pe / 0.6) * w
				render.SetScissorRect(c.x, c.y - TU(10), c.x + w, c.y + h, true)
				surface.SetDrawColor(255, 90, 90, 90 * f * a)
				surface.DrawPoly(Ring(lx, ly, r, 40))
				render.SetScissorRect(0, 0, 0, 0, false)
			end
		cam.PopModelMatrix()
	end

	p.Paint = function(s, w, h)
		local now = RealTime()
		local dt = math.min(FrameTime(), 0.1)
		-- comes up over the end of the intro (the intro itself is black for
		-- seekers), then stays solid
		local a = math.Clamp((CurTime() - introAt - INTRO_LEN + 1) / 1, 0, 1)
		local t = ReleaseAt()
		local left = t > 0 and math.max(t - CurTime(), 0) or nil
		local urgent = left and left <= 10
		local fl = math.Clamp(1 - (now - flashAt) / 0.35, 0, 1)

		surface.SetDrawColor(5, 5, 7, 255 * a)
		surface.DrawRect(0, 0, w, h)
		-- a dim red light from the top, black towards the bottom and the sides
		surface.SetMaterial(grad)
		surface.SetDrawColor(80, 8, 8, (48 + 25 * fl + (urgent and 20 * math.abs(math.sin(now * 3)) or 0)) * a)
		surface.DrawTexturedRect(0, 0, w, h * 0.6)
		surface.SetMaterial(gradUp)
		surface.SetDrawColor(0, 0, 0, 220 * a)
		surface.DrawTexturedRect(0, h * 0.55, w, h * 0.45)
		surface.SetMaterial(gradSide)
		surface.SetDrawColor(0, 0, 0, 170 * a)
		surface.DrawTexturedRect(0, 0, w * 0.25, h)
		surface.DrawTexturedRectUV(w * 0.75, 0, w * 0.25, h, 1, 0, 0, 1)
		draw.NoTexture()

		-- dust
		for _, d in ipairs(dust) do
			d.y = d.y - d.v * dt
			if d.y < -4 then d.y, d.x = h + 4, math.Rand(0, w) end
			local tw = 0.6 + 0.4 * math.sin(now * 1.3 + d.ph)
			surface.SetDrawColor(255, 200, 200, d.a * tw * a)
			surface.DrawRect(d.x + math.sin(now * 0.5 + d.ph) * TU(6), d.y, d.s, d.s)
		end

		-- hairlines with a heartbeat, and a light running along them
		local rate = urgent and 4 or 1.6
		local beat = 0.55 + 0.45 * math.abs(math.sin(now * rate))
		local y1, y2 = math.floor(h * 0.2), math.floor(h * 0.8)
		surface.SetDrawColor(150, 20, 20, (110 * beat + 120 * fl) * a)
		surface.DrawRect(0, y1, w, 1)
		surface.DrawRect(0, y2, w, 1)
		local run = (now * 0.35) % 1
		surface.SetMaterial(gradSide)
		surface.SetDrawColor(255, 70, 70, 200 * a)
		surface.DrawTexturedRectUV(run * w * 1.3 - w * 0.15, y1, w * 0.15, 1, 1, 0, 0, 1)
		surface.DrawTexturedRectUV(w - run * w * 1.3, y2, w * 0.15, 1, 0, 0, 1, 1)
		draw.NoTexture()

		-- frame with corner ticks
		local fm, tick = TU(22), TU(26)
		surface.SetDrawColor(255, 255, 255, 16 * a)
		surface.DrawOutlinedRect(fm, fm, w - fm * 2, h - fm * 2, 1)
		surface.SetDrawColor(255, 255, 255, 110 * a)
		for _, c in ipairs({ { fm, fm, 1, 1 }, { w - fm, fm, -1, 1 }, { fm, h - fm, 1, -1 }, { w - fm, h - fm, -1, -1 } }) do
			surface.DrawRect(c[3] > 0 and c[1] or c[1] - tick, c[4] > 0 and c[2] or c[2] - 1, tick, 1)
			surface.DrawRect(c[3] > 0 and c[1] or c[1] - 1, c[4] > 0 and c[2] or c[2] - tick, 1, tick)
		end

		-- heading and the countdown (red and ticking in the last ten seconds)
		draw.SimpleText(role == ROLE_LEAD and "LEAD SEEKER" or "SEEKER", "HNS_Cap", w / 2, h * 0.245, Color(190, 45, 45, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("They are hiding.", "HNS_Big", w / 2, h * 0.31, Color(240, 240, 240, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		if urgent then
			local sec = math.ceil(left)
			if sec ~= lastTick and sec > 0 then lastTick = sec surface.PlaySound("buttons/blip1.wav") end
		end
		local frac = left and (left % 1) or 0
		local pop = urgent and (1 + 0.06 * frac ^ 3) or 1
		local tcol = urgent and Color(235, 60, 60, 255 * a) or Color(232, 232, 232, 255 * a)
		local m = Matrix()
		m:Translate(Vector(w / 2, h * 0.42, 0))
		m:Scale(Vector(pop, pop, 1))
		-- back to screen coordinates: the panel cuts off anything drawn at negative ones
		m:Translate(Vector(-w / 2, -h * 0.42, 0))
		cam.PushModelMatrix(m, true)
			local txt = left and ("You go in " .. string.FormattedTime(left, "%01i:%02i")) or "Get ready"
			draw.SimpleText(txt, "HNS_Title", w / 2 + TU(3), h * 0.42 + TU(4), Color(0, 0, 0, 160 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(txt, "HNS_Title", w / 2, h * 0.42, tcol, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		cam.PopModelMatrix()
		-- how much of the wait is left
		if left then
			local lw = TU(420)
			local k = math.Clamp(left / math.max(hideTime, 1), 0, 1)
			surface.SetDrawColor(255, 255, 255, 25 * a)
			surface.DrawRect(w / 2 - lw / 2, h * 0.49, lw, 1)
			surface.SetDrawColor(urgent and 235 or 200, urgent and 60 or 200, urgent and 60 or 200, 200 * a)
			surface.DrawRect(w / 2 - lw * k / 2, h * 0.49 - 1, lw * k, 2)
		end

		draw.SimpleText(role == ROLE_LEAD and "CHOOSE YOUR SECOND WEAPON" or "CHOOSE YOUR WEAPON", "HNS_Cap", w / 2, h * 0.53, Color(150, 150, 150, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

		-- the cards, the hovered one on top
		local oc = DisableClipping(true)
		for i, c in ipairs(cards) do if not (IsValid(c.btn) and c.btn:IsHovered()) then DrawCard(c, i, a, now, dt) end end
		for i, c in ipairs(cards) do if IsValid(c.btn) and c.btn:IsHovered() then DrawCard(c, i, a, now, dt) end end

		-- a ring thrown off the clicked card
		for k = #rings, 1, -1 do
			local r = rings[k]
			local e = (now - r.t) / 0.55
			if e >= 1 then table.remove(rings, k) else
				local g = EaseOut(e) * TU(26)
				surface.SetDrawColor(230, 50, 50, 200 * (1 - e) * a)
				surface.DrawOutlinedRect(r.c.x - g, r.c.y - g, cardW + g * 2, cardH + g * 2, 1)
			end
		end
		-- sparks
		for k = #sparks, 1, -1 do
			local sp = sparks[k]
			local e = (now - sp.t) / sp.life
			if e >= 1 then table.remove(sparks, k) else
				sp.vy = sp.vy + TU(900) * dt
				sp.x, sp.y = sp.x + sp.vx * dt, sp.y + sp.vy * dt
				local al = 255 * (1 - e) * a
				if sp.red then surface.SetDrawColor(240, 60, 40, al) else surface.SetDrawColor(255, 235, 220, al) end
				surface.DrawRect(sp.x, sp.y, TU(3) * (1 - e) + 1, TU(3) * (1 - e) + 1)
			end
		end
		DisableClipping(oc)

		-- what else they carry, as small tags
		local y = cardY + cardH + TU(34)
		local function Tags(label, items, yy, col)
			surface.SetFont("HNS_Small")
			local padX, th = TU(12), TU(30)
			local widths, sum = {}, 0
			for k, it in ipairs(items) do widths[k] = surface.GetTextSize(it) + padX * 2 sum = sum + widths[k] end
			surface.SetFont("HNS_Cap")
			local lw = surface.GetTextSize(label) + TU(16)
			local tg = TU(8)
			local x = w / 2 - (lw + sum + tg * (#items - 1)) / 2
			draw.SimpleText(label, "HNS_Cap", x, yy + th / 2, Color(150, 150, 150, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			x = x + lw
			for k, it in ipairs(items) do
				surface.SetDrawColor(14, 14, 16, 230 * a)
				surface.DrawRect(x, yy, widths[k], th)
				surface.SetDrawColor(col.r, col.g, col.b, 70 * a)
				surface.DrawOutlinedRect(x, yy, widths[k], th, 1)
				draw.SimpleText(it, "HNS_Small", x + widths[k] / 2, yy + th / 2, Color(215, 215, 215, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				x = x + widths[k] + tg
			end
		end
		if role == ROLE_LEAD then
			Tags("YOU ALSO CARRY", KIT_LEAD, y, Color(220, 60, 60))
			y = y + TU(40)
		end
		Tags("EVERY SEEKER", KIT_ALL, y, Color(255, 255, 255))
		y = y + TU(46)
		draw.SimpleText("ALT + E behind a hider, or over one on the floor, to execute them.   Every hider is revealed every " .. (MODE.HNS_PING_EVERY or 45) .. " seconds.", "HNS_Small", w / 2, y, Color(130, 130, 130, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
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

local function Scr(text, delay)
	local sc = hg.FracScramble and hg.FracScramble(text) or { text = text }
	if hg.FracScrambleStart then hg.FracScrambleStart(sc, delay or 0, 0.45) end
	return sc
end
local function ScrText(sc) return hg.FracScrambleText and hg.FracScrambleText(sc) or sc.text end

local function Popup(cap, name, sub, col, snd)
	table.insert(popups, 1, { at = CurTime(), cap = Scr(cap, 0.05), name = Scr(name, 0.15), sub = Scr(sub, 0.3), col = col })
	while #popups > 4 do table.remove(popups) end
	if snd then surface.PlaySound(snd) end
end

hook.Add("DrawOverlay", "HNS_Popups", function()
	if #popups == 0 then return end
	if IsValid(hg.FracRoundEndPanel) then popups = {} return end
	local w = ScrW()
	local pw, ph, gap = TU(460), TU(92), TU(10)
	local y = TU(180)
	for i = #popups, 1, -1 do
		if CurTime() - popups[i].at > POP_LEN then table.remove(popups, i) end
	end
	for i, p in ipairs(popups) do
		local e = CurTime() - p.at
		local inK = EaseOut(e / 0.35)
		local outK = math.Clamp((POP_LEN - e) / 0.5, 0, 1)
		local a = inK * outK
		local x = w / 2 - pw / 2
		local yy = y - (1 - inK) * TU(14)
		surface.SetDrawColor(8, 8, 10, 235 * a)
		surface.DrawRect(x, yy, pw, ph)
		surface.SetDrawColor(255, 255, 255, 40 * a)
		surface.DrawOutlinedRect(x, yy, pw, ph, 1)
		surface.SetDrawColor(p.col.r, p.col.g, p.col.b, 255 * a)
		surface.DrawRect(x, yy, TU(3), ph)
		-- a thin timer line along the bottom
		surface.SetDrawColor(p.col.r, p.col.g, p.col.b, 120 * a)
		surface.DrawRect(x + TU(3), yy + ph - 1, (pw - TU(3)) * math.Clamp(1 - e / POP_LEN, 0, 1), 1)
		local tx = x + TU(22)
		draw.SimpleText(ScrText(p.cap), "HNS_Cap", tx, yy + TU(12), Color(p.col.r, p.col.g, p.col.b, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(ScrText(p.name), "HNS_PopName", tx, yy + TU(30), Color(240, 240, 240, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(ScrText(p.sub), "HNS_Small", tx, yy + TU(64), Color(160, 160, 160, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		y = y + (ph + gap) * a
	end
end)

net.Receive("hns_popup", function()
	local kind = net.ReadUInt(2)
	local name = net.ReadString()
	local killer = net.ReadString()
	if kind == 1 then
		Popup("A HIDER WAS FOUND", name, killer ~= "" and ("Killed by " .. killer) or "Dead.", Color(200, 35, 35), "buttons/combine_button_locked.wav")
	elseif kind == 2 then
		Popup("A SEEKER IS DOWN", name, killer ~= "" and ("Killed by " .. killer) or "Dead.", Color(60, 120, 220), "buttons/combine_button_locked.wav")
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
		Popup("YOU WERE REVEALED", "They know where you are..", "Move.", Color(200, 35, 35), "ambient/alarms/warningbell1.wav")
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

	-- header
	local bw = TU(360)
	surface.SetDrawColor(8, 8, 10, 220 * k)
	surface.DrawRect(w / 2 - bw / 2, TU(104), bw, TU(56))
	surface.SetDrawColor(200, 30, 30, 220 * k)
	surface.DrawOutlinedRect(w / 2 - bw / 2, TU(104), bw, TU(56), 1)
	surface.DrawRect(w / 2 - bw / 2, TU(104) + TU(56) - TU(3), bw * math.Clamp(left / (ping.untilT - ping.at), 0, 1), TU(3))
	draw.SimpleText(IsSeeker() and "THEY ARE REVEALED" or "THE HIDERS ARE REVEALED", "HNS_Cap", w / 2, TU(118), Color(220, 60, 60, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(ping.total .. (ping.total == 1 and " hider" or " hiders"), "HNS_Small", w / 2, TU(140), Color(220, 220, 220, 255 * k), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	-- a marker on each of them, through walls
	local eye = IsValid(lp) and lp:EyePos() or vector_origin
	for _, p in ipairs(ping.list) do
		if IsValid(p.ply) and not p.ply:Alive() then continue end
		local c = PingChar(p.ply)
		local pos = c and c:WorldSpaceCenter() or p.pos
		local sp = (pos + Vector(0, 0, 30)):ToScreen()
		if not sp.visible then continue end
		local r = TU(9) + math.abs(math.sin(e * 5)) * TU(3)
		draw.NoTexture()
		surface.SetDrawColor(230, 30, 30, 230 * k)
		surface.DrawPoly({ { x = sp.x, y = sp.y - r }, { x = sp.x + r, y = sp.y }, { x = sp.x, y = sp.y + r }, { x = sp.x - r, y = sp.y } })
		surface.SetDrawColor(255, 255, 255, 180 * k)
		local r2 = r + TU(5)
		surface.DrawLine(sp.x, sp.y - r2, sp.x + r2, sp.y)
		surface.DrawLine(sp.x + r2, sp.y, sp.x, sp.y + r2)
		surface.DrawLine(sp.x, sp.y + r2, sp.x - r2, sp.y)
		surface.DrawLine(sp.x - r2, sp.y, sp.x, sp.y - r2)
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

local function DrawIntro()
	local e, hold = IntroTime()
	if not e then return end
	local w, h = ScrW(), ScrH()

	-- black, opening letterbox
	local open = math.Clamp((e - 0.4) / 1.2, 0, 1)
	local fadeOut = math.Clamp((INTRO_LEN + hold - e) / 1, 0, 1)
	if IsSeeker() then fadeOut = 1 end -- the waiting screen takes over
	local textOut = IsSeeker() and 1 or math.Clamp((INTRO_LEN - e) / 1, 0, 1)
	surface.SetDrawColor(0, 0, 0, 255 * fadeOut)
	surface.DrawRect(0, 0, w, h)
	local bar = h * 0.5 * (1 - open * 0.62 * (hold > 0 and textOut or 1))
	surface.SetDrawColor(6, 6, 7, 255 * fadeOut)
	surface.DrawRect(0, 0, w, bar)
	surface.DrawRect(0, h - bar, w, bar)
	surface.SetDrawColor(150, 20, 20, 200 * open * math.min(fadeOut, textOut))
	surface.DrawRect(0, bar, w, 1)
	surface.DrawRect(0, h - bar - 1, w, 1)

	-- title tightens in
	local ta = math.Clamp((e - 0.8) / 1, 0, 1) * textOut
	local spacing = Lerp(math.ease.OutCubic(math.Clamp((e - 0.8) / 2.2, 0, 1)), TU(60), TU(10))
	Spaced("HIDE AND SEEK", "HNS_Title", w / 2, h * 0.42, Color(235, 235, 235, 255 * ta), spacing)

	local ra = math.Clamp((e - 2.2) / 0.8, 0, 1) * textOut
	local line, sub, col
	if role == ROLE_LEAD then
		line, sub, col = "You are the Lead Seeker", "Kill them all.", Color(200, 35, 35)
	elseif role == ROLE_SEEKER then
		line, sub, col = "You are a Seeker", "Find every one of them.", Color(190, 40, 40)
	else
		line, sub, col = "Hide", "The seekers arrive in " .. hideTime .. " seconds. Barricade, heal, survive.", Color(40, 110, 220)
	end
	draw.SimpleText(line, "HNS_Big", w / 2, h * 0.55, Color(col.r, col.g, col.b, 255 * ra), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	local sa = math.Clamp((e - 3) / 0.8, 0, 1) * textOut
	draw.SimpleText(sub, "HNS_Small", w / 2, h * 0.61, Color(180, 180, 180, 255 * sa), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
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
		draw.SimpleText("THE SEEKERS COME IN", "HNS_Cap", w / 2, TU(40), Color(160, 160, 160), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(string.FormattedTime(left, "%01i:%02i"), "HNS_Big", w / 2, TU(78), left < 10 and Color(220, 60, 60) or Color(235, 235, 235), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	elseif CurTime() - releasedAt < 5 then
		local a = math.Clamp(5 - (CurTime() - releasedAt), 0, 1)
		draw.SimpleText("They are here..", "HNS_Big", w / 2, TU(150), Color(220, 50, 50, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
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

	local bw, bh, gap = TU(230), TU(62), TU(12)
	local y = TU(26)
	local function Block(x, label, secs, col, pulse)
		surface.SetDrawColor(8, 8, 10, 215)
		surface.DrawRect(x, y, bw, bh)
		surface.SetDrawColor(255, 255, 255, 35 + 60 * pulse)
		surface.DrawOutlinedRect(x, y, bw, bh, 1)
		surface.SetDrawColor(col.r, col.g, col.b, 255)
		surface.DrawRect(x, y, TU(3), bh)
		draw.SimpleText(label, "HNS_Cap", x + TU(16), y + TU(10), Color(150, 150, 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(secs and string.FormattedTime(secs, "%01i:%02i") or "--:--", "HNS_Med", x + TU(16), y + bh - TU(8), Color(col.r + (255 - col.r) * pulse, col.g, col.b), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
	end

	local x1 = w / 2 - bw - gap / 2
	local x2 = w / 2 + gap / 2
	local endPulse = winLeft <= 60 and math.abs(math.sin(now * 2)) * 0.5 or 0
	Block(x1, "HIDERS WIN IN", winLeft, winLeft <= 60 and Color(60, 130, 235) or Color(225, 225, 225), endPulse)
	local soon = pingLeft and pingLeft <= 5
	Block(x2, "NEXT PING", pingLeft, soon and Color(235, 50, 50) or Color(200, 60, 60), soon and math.abs(math.sin(now * 6)) * 0.6 or 0)

	-- a thin bar under the ping block: the wait running down
	if pingLeft then
		local k = math.Clamp(pingLeft / (MODE.HNS_PING_EVERY or 45), 0, 1)
		surface.SetDrawColor(200, 40, 40, 220)
		surface.DrawRect(x2 + TU(3), y + bh - 2, (bw - TU(3)) * k, 2)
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
	return (MH.ByWeapon and MH.ByWeapon[cls]) or (MH.KillsFor and MH.KillsFor[cls])
end

local EXEC_READY, EXEC_BEHIND, EXEC_WEAPON = 1, 2, 3
local EXEC_TEXT = { "Execute", "Get behind them", "Take out your melee weapon" }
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

-- text with a soft dark edge, readable over anything
local function Lit(text, font, x, y, col, ax, ay)
	local o = math.max(1, TU(2))
	draw.SimpleText(text, font, x + o, y + o, Color(0, 0, 0, col.a * 0.75), ax, ay)
	draw.SimpleText(text, font, x, y, col, ax, ay)
end

-- a key: a dark cap with a lighter lip, pushed down on the beat when ready
local function KeyCap(label, x, y, h, a, push)
	surface.SetFont("HNS_Key")
	local w = math.max(h, surface.GetTextSize(label) + TU(20))
	local lip = TU(4)
	local dy = lip * 0.75 * push
	surface.SetDrawColor(90, 14, 14, 255 * a)
	surface.DrawRect(x, y + lip, w, h)
	surface.SetDrawColor(16, 14, 15, 255 * a)
	surface.DrawRect(x, y + dy, w, h)
	surface.SetDrawColor(235, 60, 60, (150 + 105 * push) * a)
	surface.DrawOutlinedRect(x, y + dy, w, h, 1)
	surface.SetDrawColor(255, 255, 255, 26 * a)
	surface.DrawRect(x + 1, y + dy + 1, w - 2, 1)
	draw.SimpleText(label, "HNS_Key", x + w / 2, y + dy + h / 2, Color(245, 240, 240, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	return w
end

hook.Add("HUDPaint", "HNS_ExecutePrompt", function()
	local lp = LocalPlayer()
	local victim, state = ExecState(lp)
	local dt = math.min(FrameTime(), 0.1)
	exec.k = math.Approach(exec.k, victim and 1 or 0, dt / (victim and 0.16 or 0.22))
	if victim then
		if exec.state ~= state or exec.k <= 0.02 then
			exec.state = state
			exec.sc = Scr(EXEC_TEXT[state], 0)
			exec.at = RealTime()
		end
		local char = hg.GetCurrentCharacter and hg.GetCurrentCharacter(victim) or victim
		if not IsValid(char) then char = victim end
		local sp = char:WorldSpaceCenter():ToScreen()
		-- glides with them; a new target is jumped to
		if exec.victim ~= victim or not exec.x then exec.x, exec.y = sp.x, sp.y end
		exec.victim = victim
		local f = 1 - math.exp(-18 * dt)
		exec.x, exec.y = Lerp(f, exec.x, sp.x), Lerp(f, exec.y, sp.y)
	end
	exec.ready = math.Approach(exec.ready, (victim and state == EXEC_READY) and 1 or 0, dt / 0.18)
	if exec.k <= 0 or not exec.sc then return end

	local a = Smooth(exec.k)
	local r = Smooth(exec.ready)
	local now = RealTime()
	local text = ScrText(exec.sc)
	local cx = math.Clamp(exec.x, TU(260), ScrW() - TU(260))
	local cy = math.Clamp(exec.y + TU(64), TU(120), ScrH() - TU(140)) + (1 - a) * TU(12)

	if exec.state ~= EXEC_READY then
		-- not yet: one quiet line between two short rules
		surface.SetFont("HNS_ExecHint")
		local tw = surface.GetTextSize(text)
		Lit(text, "HNS_ExecHint", cx, cy, Color(205, 200, 200, 235 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		surface.SetDrawColor(200, 45, 45, 200 * a)
		local rl = TU(26) * a
		surface.DrawRect(cx - tw / 2 - TU(14) - rl, cy, rl, 1)
		surface.DrawRect(cx + tw / 2 + TU(14), cy, rl, 1)
		return
	end

	-- ready: a band of shadow that fades out to both sides, red hairlines, the
	-- word and its keys
	local beat = 0.5 + 0.5 * math.sin((now - (exec.at or now)) * 5)
	local bw, bh = TU(430) * (0.6 + 0.4 * r), TU(112)
	local x0, y0 = cx - bw / 2, cy - bh / 2
	surface.SetMaterial(gradSide)
	surface.SetDrawColor(0, 0, 0, 215 * a)
	surface.DrawTexturedRectUV(x0, y0, bw / 2, bh, 1, 0, 0, 1)
	surface.DrawTexturedRect(cx, y0, bw / 2, bh)
	surface.SetDrawColor(150, 12, 12, (40 + 35 * beat) * r * a)
	surface.DrawTexturedRectUV(x0, y0, bw / 2, bh, 1, 0, 0, 1)
	surface.DrawTexturedRect(cx, y0, bw / 2, bh)
	surface.SetDrawColor(235, 50, 50, 255 * a)
	for _, ly in ipairs({ y0, y0 + bh - 1 }) do
		surface.DrawTexturedRectUV(x0, ly, bw / 2, 1, 1, 0, 0, 1)
		surface.DrawTexturedRect(cx, ly, bw / 2, 1)
	end
	draw.NoTexture()

	Lit(text, "HNS_Exec", cx, y0 + TU(35), Color(250, 235 - 45 * beat, 235 - 45 * beat, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	-- [ALT] + [E], centred
	surface.SetFont("HNS_Key")
	local kh = TU(30)
	local w1 = math.max(kh, surface.GetTextSize("ALT") + TU(20))
	local w2 = math.max(kh, surface.GetTextSize("E") + TU(20))
	local plus = TU(28)
	local kx, ky = cx - (w1 + plus + w2) / 2, y0 + TU(67)
	local push = math.Clamp((beat - 0.7) / 0.3, 0, 1)
	KeyCap("ALT", kx, ky, kh, a, lp:KeyDown(IN_WALK) and 1 or push)
	draw.SimpleText("+", "HNS_Key", kx + w1 + plus / 2, ky + kh / 2, Color(200, 190, 190, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	KeyCap("E", kx + w1 + plus, ky, kh, a, push)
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
local function TitleY() return TU(96) end

hg.HNSResult = hg.HNSResult or {}

local function BannerText(winner, reason)
	if winner == 1 then
		return Color(40, 110, 220), "THE HIDERS SURVIVED", reason == "wiped" and "Every seeker is dead." or "The seekers ran out of time."
	elseif winner == 0 then
		return Color(200, 35, 35), "THE SEEKERS WIN", "Every hider was found."
	end
	return Color(150, 150, 150), "NOBODY MADE IT", "There is no one left."
end

-- the title at (cx, cy), scaled; shared with the round-end screen so the two line up
function hg.HNSDrawTitle(cx, cy, scale, alpha, winner, spacing)
	local res = hg.HNSResult or {}
	local col, title = BannerText(winner or res.winner, res.reason)
	local m = Matrix()
	m:Translate(Vector(cx, cy, 0))
	m:Scale(Vector(scale, scale, 1))
	local clip = DisableClipping(true)
	render.PushFilterMin(TEXFILTER.ANISOTROPIC)
	render.PushFilterMag(TEXFILTER.ANISOTROPIC)
	cam.PushModelMatrix(m, true)
		Spaced(title, "HNS_Title", 0, 0, Color(col.r, col.g, col.b, 255 * alpha), spacing or TU(8))
	cam.PopModelMatrix()
	render.PopFilterMag()
	render.PopFilterMin()
	DisableClipping(clip)
end
function hg.HNSTitleLayout() return ScrW() / 2, TitleY(), TITLE_SCALE end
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
	local roster = {}
	for i = 1, net.ReadUInt(8) do
		roster[i] = { ply = net.ReadEntity(), seeker = net.ReadBool(), lead = net.ReadBool(), alive = net.ReadBool() }
	end
	CloseWait()
	roundOver = true
	pursuit, ping = false, nil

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
	hg.HNSResult = { winner = winner, mine = mine, time = CurTime(), roster = roster, reason = reason, role = role }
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
	surface.SetDrawColor(col.r, col.g, col.b, 230 * a * (1 - mk))
	surface.DrawRect(0, cy - bh / 2, w, 2)
	surface.DrawRect(0, cy + bh / 2 - 2, w, 2)

	local tx, ty, ts = w / 2, Lerp(mk, h * 0.47, TitleY()), Lerp(mk, 1, TITLE_SCALE)
	local spacing = Lerp(math.ease.OutCubic(math.Clamp((e - 0.2) / 1.6, 0, 1)), TU(40), TU(8))
	hg.HNSDrawTitle(tx, ty, ts, a, banner.winner, spacing)

	local sa = a * (1 - math.Clamp(mk * 2.5, 0, 1))
	draw.SimpleText(sub, "HNS_Small", w / 2, h * 0.545, Color(200, 200, 200, 255 * sa), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	if banner.mine ~= nil then
		local you = banner.mine and "YOUR TEAM WON" or "YOUR TEAM LOST"
		draw.SimpleText(you, "HNS_Cap", w / 2, h * 0.585, banner.mine and Color(230, 230, 230, 255 * sa) or Color(140, 140, 140, 255 * sa), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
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
			roster[#roster + 1] = { ply = p, seeker = first, lead = first, alive = winner == 0 and first or not first }
			first = false
		end
	end
	banner = { at = CurTime(), winner = winner, mine = true }
	hg.HNSResult = { winner = winner, mine = true, time = CurTime(), roster = roster, reason = "time", role = role, test = true }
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
