-- Shootout client HUD: Overstimulated-style SWAT/stalemate countdown and the
-- Modern Warfare style typed round intro.

local MODE = MODE

surface.CreateFont("ZCity_Veteran", {
	font = "Bahnschrift",
	size = ScreenScale(12),
	weight = 500,
	extended = true,
	antialias = true,
})

surface.CreateFont("Shootout_Intro", {
	font = "Bahnschrift",
	size = ScreenScale(10),
	weight = 600,
	antialias = true,
})

surface.CreateFont("Shootout_IntroGlow", {
	font = "Bahnschrift",
	size = ScreenScale(10),
	weight = 600,
	blursize = 4,
	antialias = true,
})

surface.CreateFont("Shootout_ReportTitle", {
	font = "Bahnschrift",
	size = ScreenScale(30),
	weight = 600,
	antialias = true,
})

util.PrecacheSound("northhollyintro.mp3")
util.PrecacheSound("mw_intro/cod_write.mp3")
util.PrecacheSound("mw_intro/cod_dissapear.mp3")

local swatIntroAt = 0

-- Typed intro lines (Classic Modern Warfare style) -----------------------------

local INTRO_CPS = 20
local INTRO_HANG = 6
local INTRO_GLITCH = {"#", "%", "$", "@", "S", "&", "[", "]", "X", "0"}
local INTRO_TEXT = {
	{ text = "North Hollywood, Los Angeles, California, U.S.", delay = 0.0, hang = 1.0 },
	{ text = "Bank of America", delay = 1.0, hang = 0.0 },
	{ text = "February 28, 1997. 9:16 AM", delay = 2.0, hang = -1.0 },
}

local introLines
local introStart
local introRound

local function StartIntroText(roundStart)
	if not IsValid(LocalPlayer()) then return end

	roundStart = roundStart or (zb and zb.ROUND_START) or 0
	if introRound == roundStart then return end
	introRound = roundStart

	introLines = {}
	for i, data in ipairs(INTRO_TEXT) do
		introLines[i] = {
			text = data.text,
			delay = data.delay,
			hang = math.max(INTRO_HANG + data.hang, 1),
			writeIdx = 0,
			fadePlayed = false,
		}
	end
	introStart = CurTime()
end

net.Receive("shootout_round_start", function()
	timer.Simple(0.5, function() StartIntroText() end)
end)

net.Receive("shootout_swat_intro", function()
	swatIntroAt = CurTime()
end)

-- End-of-round report, same presentation as Overstimulated's incident report.
local reportData = nil
local reportStart = 0
local reportUntil = 0

net.Receive("shootout_round_report", function()
	reportData = net.ReadTable()
	reportStart = CurTime()
	reportUntil = CurTime() + 8
end)

local function WrapNamesForWidth(names, maxWidth, font)
	if not istable(names) or #names == 0 then
		return {"none"}
	end

	surface.SetFont(font)
	local lines = {}
	local current = ""

	for i = 1, #names do
		local piece = current == "" and names[i] or ", " .. names[i]
		local candidate = current .. piece
		local width = surface.GetTextSize(candidate)

		if current ~= "" and width > maxWidth then
			lines[#lines + 1] = current
			current = names[i]
		else
			current = candidate
		end
	end

	if current ~= "" then
		lines[#lines + 1] = current
	end

	return lines
end

-- Start the typed intro from the synced round clock as well, so it still
-- appears if the start message is missed or arrives late.
local lastRoundStart = -1
local function TrackRoundIntro()
	if not zb or zb.ROUND_STATE ~= 1 then return end

	local mode = CurrentRound and CurrentRound()
	if not mode or mode.name ~= "shootout" then return end

	local start = zb.ROUND_START or 0
	if start == lastRoundStart then return end
	lastRoundStart = start

	if start <= 0 or CurTime() - start > 15 then return end

	timer.Simple(0.5, function()
		if not zb or zb.ROUND_STATE ~= 1 then return end
		local now = CurrentRound and CurrentRound()
		if not now or now.name ~= "shootout" then return end
		StartIntroText(start)
	end)
end

local function DrawIntroText(now)
	if not introLines or not introStart then return end
	if not zb or zb.ROUND_STATE ~= 1 then
		introLines = nil
		introStart = nil
		return
	end

	local elapsed = now - introStart
	if elapsed < 0 then return end

	local x = ScreenScale(25)
	local y = ScrH() - ScreenScale(90)
	local lineHeight = ScreenScale(14)
	local allDone = true

	for i, line in ipairs(introLines) do
		local display

		if elapsed >= line.delay then
			local since = elapsed - line.delay
			local length = #line.text
			local expected = math.floor(since * INTRO_CPS)

			if expected < length then
				allDone = false
				local index = math.max(1, expected)
				if index > line.writeIdx then
					line.writeIdx = index
					surface.PlaySound("mw_intro/cod_write.mp3")
				end
				display = string.sub(line.text, 1, line.writeIdx) .. INTRO_GLITCH[math.random(#INTRO_GLITCH)]
			elseif elapsed < line.delay + line.hang then
				allDone = false
				display = line.text
			else
				local erased = math.floor((elapsed - line.delay - line.hang) * INTRO_CPS)
				local left = length - erased
				if left > 0 then
					allDone = false
					if not line.fadePlayed then
						line.fadePlayed = true
						surface.PlaySound("mw_intro/cod_dissapear.mp3")
					end
					display = string.sub(line.text, 1, left)
				end
			end
		else
			allDone = false
		end

		if display and display ~= "" then
			local ly = y + (i - 1) * lineHeight
			draw.SimpleText(display, "Shootout_IntroGlow", x, ly, Color(0, 120, 0, 180))
			draw.SimpleText(display, "Shootout_Intro", x, ly, Color(180, 220, 180, 255))
		end
	end

	if allDone then
		introLines = nil
		introStart = nil
	end
end

-- Countdown, presentation copied from Overstimulated --------------------------

local function DrawCountdown(now, sw, sh)
	-- SWAT arrival: red/blue, drifting.
	local swatTimerStarted = GetGlobalFloat("shootout_swat_timer_started", 0) > 0
	local swatArrivalAt = GetGlobalFloat("shootout_swat_arrival_at", 0)
	local swatRemain = math.max(swatArrivalAt - now, 0)

	if swatTimerStarted and swatRemain > 0 then
		local color = (math.floor(now) % 2 == 0) and Color(235, 45, 45, 255) or Color(70, 130, 255, 255)
		local orbitRadius = ScreenScale(7)
		local orbit = now * 0.9
		local x = sw * 0.02 + math.cos(orbit) * orbitRadius
		local y = sh * 0.94 + math.sin(orbit) * orbitRadius
		local text = "SWAT arrival in: " .. string.FormattedTime(swatRemain, "%02i:%02i")

		draw.SimpleText(text, "ZCity_Veteran", x, y, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	-- Stalemate fuse: white, same presentation.
	local stalemateTimerStarted = GetGlobalFloat("shootout_stalemate_timer_started", 0) > 0
	local stalemateAt = GetGlobalFloat("shootout_stalemate_at", 0)
	local stalemateRemain = math.max(stalemateAt - now, 0)

	if stalemateTimerStarted and stalemateRemain > 0 then
		local orbitRadius = ScreenScale(5)
		local orbit = now * 0.7
		local x = sw * 0.02 + math.cos(orbit) * orbitRadius
		local y = sh * 0.89 + math.sin(orbit) * orbitRadius
		local text = "TIME UNTIL STALEMATE: " .. string.FormattedTime(stalemateRemain, "%02i:%02i")

		draw.SimpleText(text, "ZCity_Veteran", x, y, Color(255, 255, 255, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
end

-- HUD -------------------------------------------------------------------------

local function DrawReport(now, sw, sh)
	if not reportData or reportUntil <= now then return end

	local fadeIn = math.Clamp((now - reportStart) / 0.8, 0, 1)
	local fadeOut = math.Clamp((reportUntil - now) / 1.5, 0, 1)
	local fade = math.min(fadeIn, fadeOut)

	surface.SetDrawColor(0, 0, 0, 180 * fade)
	surface.DrawRect(0, 0, sw, sh)

	draw.SimpleText(reportData.title or "Shootout", "Shootout_ReportTitle", sw * 0.5, sh * 0.25,
		Color(200, 50, 50, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(reportData.winner or "Outcome: unknown", "ZCity_Veteran", sw * 0.5, sh * 0.34,
		Color(255, 255, 255, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	local reportFont = "ZCity_Veteran"
	local maxLineWidth = sw * 0.92
	local deceasedLines = WrapNamesForWidth(reportData.deceased or {}, maxLineWidth, reportFont)
	local survivorsLines = WrapNamesForWidth(reportData.survivors or {}, maxLineWidth, reportFont)

	surface.SetFont(reportFont)
	local _, lineHeight = surface.GetTextSize("W")
	lineHeight = math.max(lineHeight, 18)

	local y = sh * 0.42
	draw.SimpleText("Deceased:", reportFont, sw * 0.5, y, Color(220, 220, 220, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	for i = 1, #deceasedLines do
		y = y + lineHeight
		draw.SimpleText(deceasedLines[i], reportFont, sw * 0.5, y, Color(220, 220, 220, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	y = y + lineHeight * 0.65
	draw.SimpleText("Survivors:", reportFont, sw * 0.5, y, Color(180, 180, 180, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	for i = 1, #survivorsLines do
		y = y + lineHeight
		draw.SimpleText(survivorsLines[i], reportFont, sw * 0.5, y, Color(180, 180, 180, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

local function DrawShootoutHUD()
	local mode = CurrentRound and CurrentRound()
	if mode and mode.name ~= "shootout" then return end

	local sw, sh = ScrW(), ScrH()
	local now = CurTime()

	-- Countdown and intro only while the round is live.
	if zb and zb.ROUND_STATE == 1 then
		DrawCountdown(now, sw, sh)
		DrawIntroText(now)

		if swatIntroAt > 0 and now < swatIntroAt + 6 then
			local fade = math.Clamp(swatIntroAt + 6 - now, 0, 1)
			draw.SimpleText("SWAT IS ON SCENE", "ZB_HomicideMediumLarge", sw * 0.5, sh * 0.42,
				Color(80, 140, 255, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	-- The incident report stays up through the end screen, like Overstimulated.
	DrawReport(now, sw, sh)
end

-- Drawn through the mode hook, exactly like Overstimulated's HUD.
function MODE:HUDPaint()
	DrawShootoutHUD()
end

-- Extra per-frame driver for the round intro tracking.
function MODE:Think()
	TrackRoundIntro()
end

hook.Add("InitPostEntity", "shootout_hud_ready", function()
	net.Start("shootout_hud_loaded")
	net.SendToServer()
end)

print("[shootout] client HUD loaded")
