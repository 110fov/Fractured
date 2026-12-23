-- cl_overstimulated.lua
-- Client visuals for Overstimulated, adapted from the reference cl_overstimulated.
-- cl_ files are loaded before sh_ files, so team ids are literal here.

local MODE = MODE

local TEAM_SWAT = 0
local TEAM_VICTIM = 1
local TEAM_THREAT = 2

local roles = {
	[0] = {
		objective = "Hold your line and neutralize the threat.",
		name = "SWAT",
		color1 = Color(68, 10, 255),
		color2 = Color(68, 10, 255)
	},
	[1] = {
		objective = "Loot fast and survive.",
		name = "a Victim",
		color1 = Color(255, 255, 255),
		color2 = Color(255, 255, 255)
	},
	[2] = {
		objective = "Wait for your entry and eliminate everyone.",
		name = "overstimulated",
		color1 = Color(228, 49, 49),
		color2 = Color(228, 49, 49)
	}
}

-- The reference uses ZCity_Veteran, which is not defined anywhere in this
-- addon. Provide it so the reference layout renders as intended.
surface.CreateFont("ZCity_Veteran", {
	font = "Bahnschrift",
	size = ScreenScale(12),
	weight = 500,
	extended = true,
	antialias = true,
})

-- Hatch.ttf lives in addons/content/resources/fonts; its family name is
-- "Hatch". Used for the threat intro and waiting screen.
surface.CreateFont("Overstimulated_Panic", {
	font = "Hatch",
	size = ScreenScale(13),
	weight = 400,
	antialias = true,
})

surface.CreateFont("Overstimulated_PanicTitle", {
	font = "Hatch",
	size = ScreenScale(30),
	weight = 400,
	antialias = true,
})

local function DrawScaledText(text, font, x, y, color, alignX, alignY, scale)
	if scale == 1 then
		draw.SimpleText(text, font, x, y, color, alignX, alignY)
		return
	end

	local matrix = Matrix()
	matrix:Translate(Vector(x, y, 0))
	matrix:Scale(Vector(scale, scale, 1))
	matrix:Translate(Vector(-x, -y, 0))

	cam.PushModelMatrix(matrix)
	draw.SimpleText(text, font, x, y, color, alignX, alignY)
	cam.PopModelMatrix()
end

-- "You are" in dark red followed by the threat name in bright red, kept on
-- one centred line regardless of the font metrics.
local function DrawColoredRoleLine(prefix, roleName, font, x, y, darkRed, brightRed)
	surface.SetFont(font)

	local prefixText = prefix .. " "
	local prefixWidth = surface.GetTextSize(prefixText)
	local roleWidth = surface.GetTextSize(roleName)
	local startX = x - (prefixWidth + roleWidth) * 0.5

	draw.SimpleText(prefixText, font, startX, y, darkRed, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	draw.SimpleText(roleName, font, startX + prefixWidth, y, brightRed, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

-- Dark red quote with only "sick" and "wicked" picked out in bright red.
local function DrawHighlightedQuote(text, font, x, y, darkRed, brightRed)
	surface.SetFont(font)

	local words = {}
	local totalWidth = 0

	for word in text:gmatch("%S+") do
		local bare = word:lower():gsub("%p", "")
		local chunk = word .. " "
		local width = surface.GetTextSize(chunk)

		words[#words + 1] = {
			text = chunk,
			width = width,
			highlight = bare == "sick" or bare == "wicked"
		}
		totalWidth = totalWidth + width
	end

	local cursor = x - totalWidth * 0.5

	for _, word in ipairs(words) do
		draw.SimpleText(word.text, font, cursor, y, word.highlight and brightRed or darkRed, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		cursor = cursor + word.width
	end
end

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

local function PlayCountdownTick()
	-- The reference plays press4.mp3 here, but that sound is not shipped with
	-- this addon, so the countdowns stay silent.
end

local threatCountdownStarted = false
local threatCountdownStartTime = 0
local threatLastSecond = -1
local threatPulseScale = 1
local TODAY_INTRO_END = 8.5
local TODAY_INTRO_GRACE = 2

local roundSoundRoundID = nil
local todayIsTheDayPlayed = false

local function syncTodayIsTheDayRound()
	local roundID = zb.ROUND_START

	if roundSoundRoundID == roundID then return end

	roundSoundRoundID = roundID
	todayIsTheDayPlayed = false

	-- surface.StopSound does not exist in this build. The round-id guard above
	-- is what prevents a replay, so there is nothing to stop here.
end

local function checkTodayIsTheDay(team, now)
	syncTodayIsTheDayRound()

	if team ~= TEAM_THREAT then return end
	if todayIsTheDayPlayed then return end

	local introEnd = roundSoundRoundID + TODAY_INTRO_END
	if now < introEnd then return end

	todayIsTheDayPlayed = true

	-- An admin can turn someone into a threat halfway through the round. That
	-- must never replay the intro sting (for example next to the detonation
	-- countdown), so the sound is locked to the opening intro window only.
	if now > introEnd + TODAY_INTRO_GRACE then return end

	surface.PlaySound("todayistheday.wav")
end

local swatLastSecond = -1

local swatIntroAt = 0

local reportData = nil
local reportStart = 0
local reportUntil = 0

-- Threat-only audio cues. Tracks that need a volume envelope stream through
-- PlayFile; maxDuration caps playback (0 means play to the end of the file).
local function CreateFadedStream(path, fadeIn, fadeOut, maxDuration)
	local station
	local generation = 0
	local startTime = 0
	local controller = {}

	function controller:Stop()
		generation = generation + 1

		if IsValid(station) then
			station:Stop()
			station = nil
		end
	end

	function controller:Play()
		self:Stop()
		local gen = generation

		sound.PlayFile(path, "noblock noplay", function(channel, errID, errStr)
			if gen ~= generation then
				if IsValid(channel) then channel:Stop() end
				return
			end
			if not IsValid(channel) then return end

			station = channel
			channel:EnableLooping(false)
			channel:SetVolume(0)
			channel:Play()
			startTime = CurTime()
		end)
	end

	function controller:Think()
		if not IsValid(station) then return end

		local elapsed = CurTime() - startTime
		local len = station:GetLength() or 0
		local limit = len

		if maxDuration > 0 then
			limit = len > 0 and math.Min(maxDuration, len) or maxDuration
		end

		local vol = math.Clamp(elapsed / fadeIn, 0, 1)

		if limit > 0 then
			vol = math.Min(vol, math.Clamp((limit - elapsed) / fadeOut, 0, 1))
		end

		station:SetVolume(vol)

		if limit > 0 and elapsed >= limit then
			self:Stop()
		end
	end

	return controller
end

local roundStartSound = CreateFadedStream("sound/overstimulated/overstimroundstart.mp3", 2, 2, 0)
local threatLostSound = CreateFadedStream("sound/overstimulated/overstimthreatlost.mp3", 1, 2, 0)
-- The victory sting is cut short on purpose: ten seconds total, fading out
-- over the last two so it never gets cut off abruptly.
local threatWonSound = CreateFadedStream("sound/overstimulated/overstimthreatwon.mp3", 1, 2, 10)

local fadedSounds = {roundStartSound, threatLostSound, threatWonSound}

hook.Add("Think", "OverstimulatedFadedSounds", function()
	for _, sound in ipairs(fadedSounds) do
		sound:Think()
	end
end)

net.Receive("overstimulated_sound", function()
	local soundType = net.ReadUInt(2)

	if soundType == 1 then
		roundStartSound:Play()
	elseif soundType == 2 then
		threatLostSound:Play()
	elseif soundType == 3 then
		threatWonSound:Play()
	end
end)

-- Messianic hallucination flashes. Each entry is queued with its own start and
-- end time so the images can overlap their randomized 70-700ms gaps.
local hallucinationFlashes = {}

-- Paranoid's forced suicide-resist minigame. The server owns the press count;
-- the client only draws the overlay and sends one net message per E press.
local paranoidMinigame = false
local paranoidMinigameStart = 0
local paranoidMinigameEnd = 0
local paranoidMinigameDuration = 5
local paranoidEHeld = false
local paranoidPulse = 0
local decrepitPunchAt = 0

-- Preload the materials so a 1-3 frame flash is never lost to first-use texture
-- loading inside HUDPaint.
local hallucinationMaterials = {}
for _, path in ipairs({
	"effects/crazed", "effects/crazed2", "effects/crazed4",
	"effects/crazed5", "effects/crazed6", "effects/crazed7",
	"effects/crazed8", "effects/crazed9", "effects/crazed10",
	"effects/crazed11",
}) do
	hallucinationMaterials[path] = Material(path)
end

local function QueueHallucinationFlashes(paths)
	local at = CurTime() + math.Rand(0.07, 0.7)

	for i = 1, #paths do
		hallucinationFlashes[#hallucinationFlashes + 1] = {
			path = paths[i],
			startAt = at,
			endAt = at + math.Rand(0.02, 0.05)
		}

		at = at + math.Rand(0.07, 0.7)
	end
end

local function DrawHallucinationFlashes(now)
	for i = #hallucinationFlashes, 1, -1 do
		local flash = hallucinationFlashes[i]

		if now >= flash.endAt then
			table.remove(hallucinationFlashes, i)
		elseif now >= flash.startAt then
			if not flash.mat then
				flash.mat = hallucinationMaterials[flash.path] or Material(flash.path)
			end

			surface.SetDrawColor(255, 255, 255, 255)
			surface.SetMaterial(flash.mat)
			surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
		end
	end
end

net.Receive("overstimulated_hallucination", function()
	local soundPath = net.ReadString()

	-- todayistheday is the role intro only. Even if a future data file adds it
	-- to the hallucination pool, clients must never play it as a random sound.
	if soundPath ~= "" and not string.find(soundPath:lower(), "todayistheday", 1, true) then
		surface.PlaySound(soundPath)
	end

	local count = net.ReadUInt(3)
	local paths = {}

	for i = 1, count do
		paths[i] = net.ReadString()
	end

	if #paths > 0 then
		QueueHallucinationFlashes(paths)
	end
end)

net.Receive("overstimulated_paranoid_minigame", function()
	local active = net.ReadBool()

	if active then
		paranoidMinigameDuration = net.ReadFloat()
		paranoidMinigameStart = CurTime()
		paranoidMinigameEnd = paranoidMinigameStart + paranoidMinigameDuration
		paranoidEHeld = false
		paranoidMinigame = true
	else
		paranoidMinigame = false
		paranoidEHeld = false
	end
end)

hook.Add("KeyPress", "OverstimulatedParanoidEPress", function(ply, key)
	if not paranoidMinigame or ply ~= LocalPlayer() or key ~= IN_USE then return end

	paranoidEHeld = true
	paranoidPulse = 1
	net.Start("overstimulated_paranoid_press")
	net.SendToServer()
end)

hook.Add("KeyRelease", "OverstimulatedParanoidERelease", function(ply, key)
	if ply ~= LocalPlayer() or key ~= IN_USE then return end

	paranoidEHeld = false
end)

net.Receive("overstimulated_round_start", function()
	for _, sound in ipairs(fadedSounds) do
		sound:Stop()
	end

	hallucinationFlashes = {}
	paranoidMinigame = false
	paranoidEHeld = false
	decrepitPunchAt = 0
	threatCountdownStarted = false
	threatLastSecond = -1
	threatPulseScale = 1
	syncTodayIsTheDayRound()

	swatLastSecond = -1

	swatIntroAt = 0

	if zb.RemoveFade then
		zb.RemoveFade()
	end
end)

net.Receive("overstimulated_swat_intro", function()
	swatIntroAt = CurTime()
end)

net.Receive("overstimulated_round_report", function()
	for _, sound in ipairs(fadedSounds) do
		sound:Stop()
	end

	reportData = net.ReadTable()
	reportStart = CurTime()
	reportUntil = CurTime() + 8
end)

function MODE:RenderScreenspaceEffects()
	if zb.RemoveFade then
		zb.RemoveFade()
	end

	if zb.ROUND_START + 7.5 < CurTime() then return end

	local fade = math.Clamp(zb.ROUND_START + 7.5 - CurTime(), 0, 1)
	surface.SetDrawColor(0, 0, 0, 255 * fade)
	surface.DrawRect(-1, -1, ScrW() + 1, ScrH() + 1)
end

local function DrawParanoidPulse(dt)
	if paranoidPulse <= 0 then return end

	paranoidPulse = math.Approach(paranoidPulse, 0, dt * 3)

	local sw, sh = ScrW(), ScrH()
	surface.SetDrawColor(150, 15, 15, 105 * paranoidPulse)
	surface.DrawRect(0, 0, sw, sh)
	surface.SetDrawColor(255, 70, 70, 150 * paranoidPulse)
	surface.DrawOutlinedRect(0, 0, sw, sh, 8)
end

local function DrawParanoidMinigame(now)
	if not paranoidMinigame then return end
	if now >= paranoidMinigameEnd then
		paranoidMinigame = false
		paranoidEHeld = false
		return
	end

	local sw, sh = ScrW(), ScrH()
	local textColor = paranoidEHeld and Color(255, 45, 45, 255) or Color(255, 255, 255, 255)

	draw.SimpleText("[E] TO RESIST THE URGES", "Overstimulated_PanicTitle",
		sw * 0.5, sh * 0.58, textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

function MODE:Think()
	local ply = LocalPlayer()

	if not IsValid(ply) or not ply:Alive() or ply:Team() ~= TEAM_THREAT then return end
	if ply:GetNWString("OverstimulatedRole", "") ~= "Decrepit" then return end
	if CurTime() < decrepitPunchAt then return end

	decrepitPunchAt = CurTime() + math.Rand(0.05, 0.2)

	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) or not ishgweapon(wep) then return end
	if ViewPunch2 then ViewPunch2(AngleRand(-0.1, 0.1) * 0.7) end
end

function MODE:HUDPaint()
	local sw = ScrW()
	local sh = ScrH()
	local ply = LocalPlayer()
	local now = CurTime()

	if not IsValid(ply) then return end

	DrawParanoidPulse(FrameTime())

	local team = ply:Team()

	local threatSpawnAt = GetGlobalFloat("overstimulated_threat_spawn_at", 0)
	local swatTimerStarted = GetGlobalFloat("overstimulated_swat_timer_started", 0) > 0
	local swatArrivalAt = GetGlobalFloat("overstimulated_swat_arrival_at", 0)

	-- Each client decides independently, once per round, when its own threat
	-- intro ends. No server-to-client sound messages are involved.
	checkTodayIsTheDay(team, now)

	-- Threats wait in the dark while the rest of the round plays out. Victims
	-- never get this screen, so they cannot see the threat spawn timer.
	if team == TEAM_THREAT and threatSpawnAt > 0 then
		local waiting = now < threatSpawnAt
		local fadeout = math.Clamp((threatSpawnAt + 1.5 - now) / 1.5, 0, 1)
		local revealEnd = zb.ROUND_START + 8.5

		if (waiting or fadeout > 0) and now >= revealEnd then
			local alpha = waiting and 1 or fadeout
			surface.SetDrawColor(0, 0, 0, 255 * alpha)
			surface.DrawRect(0, 0, sw, sh)

			local darkRed = Color(120, 15, 15, 255 * alpha)
			local brightRed = Color(255, 45, 45, 255 * alpha)
			local roleName = ply:GetNWString("OverstimulatedRole", "overstimulated")

			DrawColoredRoleLine("You are", roleName, "Overstimulated_PanicTitle", sw * 0.5, sh * 0.45, darkRed, brightRed)
			DrawHighlightedQuote("I must cleanse this town from the sick and wicked.", "Overstimulated_Panic", sw * 0.5, sh * 0.9, darkRed, brightRed)
		end
	end

	-- The reference's big red spawn countdown is shown only to threats, so
	-- victims never learn when the threats are coming. Drawn after the waiting
	-- screen so it stays visible on top of it.
	local threatRemain = math.max(threatSpawnAt - now, 0)
	local introEndsAt = zb.ROUND_START + 8.5
	local showThreatCountdown = team == TEAM_THREAT and threatSpawnAt > 0 and threatRemain > 0 and now >= introEndsAt

	if showThreatCountdown and not threatCountdownStarted then
		threatCountdownStarted = true
		threatCountdownStartTime = now
		threatLastSecond = -1
		threatPulseScale = 1.15
	end

	if not showThreatCountdown then
		threatCountdownStarted = false
		threatLastSecond = -1
		threatPulseScale = Lerp(FrameTime() * 10, threatPulseScale, 1)
	end

	if showThreatCountdown then
		local sec = math.ceil(threatRemain)
		if sec ~= threatLastSecond then
			threatLastSecond = sec
			threatPulseScale = 1.18
			PlayCountdownTick()
		end

		threatPulseScale = Lerp(FrameTime() * 9, threatPulseScale, 1)

		local intro = math.Clamp((now - threatCountdownStartTime) / 0.45, 0, 1)
		local alpha = math.floor(255 * intro)
		local shakeAmp = (1 - intro) * 6
		local shakeX = math.Rand(-shakeAmp, shakeAmp)
		local shakeY = math.Rand(-shakeAmp, shakeAmp)
		local x = sw * 0.5 + shakeX
		local y = sh * 0.2 + shakeY
		local color = Color(220, 45, 45, alpha)
		local shadow = Color(0, 0, 0, alpha)
		local text = tostring(sec) .. "s"

		DrawScaledText(text, "ZC_MM_Title", x + 2, y + 2, shadow, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, threatPulseScale)
		DrawScaledText(text, "ZC_MM_Title", x, y, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, threatPulseScale)
	end

	-- SWAT arrival countdown: starts as soon as the server timer begins and
	-- sits in the bottom-left corner, flashing red and blue each second while
	-- drifting in a slow, small circle.
	local swatRemain = math.max(swatArrivalAt - now, 0)
	local showSwatCountdown = swatTimerStarted and swatRemain > 0

	if not showSwatCountdown then
		swatLastSecond = -1
	else
		local sec = math.ceil(swatRemain)
		if sec ~= swatLastSecond then
			swatLastSecond = sec
			PlayCountdownTick()
		end

		-- Alternate red and blue once per second.
		local color = (math.floor(now) % 2 == 0) and Color(235, 45, 45, 255) or Color(70, 130, 255, 255)

		-- Slow circular drift around the bottom-left anchor point.
		local orbitRadius = ScreenScale(7)
		local orbit = now * 0.9
		local x = sw * 0.02 + math.cos(orbit) * orbitRadius
		local y = sh * 0.94 + math.sin(orbit) * orbitRadius
		local text = "SWAT arrival in: " .. string.FormattedTime(swatRemain, "%02i:%02i")

		draw.SimpleText(text, "ZCity_Veteran", x, y, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	-- Detonation fuse starts when SWAT arrives. Same presentation as the SWAT
	-- timer but white, and visible to everyone.
	local detonationAt = GetGlobalFloat("overstimulated_detonation_at", 0)
	local showDetonation = GetGlobalFloat("overstimulated_detonation_timer_started", 0) > 0 and detonationAt > now

	if showDetonation then
		local remain = detonationAt - now
		local orbit = now * 0.7
		local orbitRadius = ScreenScale(5)
		local x = sw * 0.02 + math.cos(orbit) * orbitRadius
		local y = sh * 0.89 + math.sin(orbit) * orbitRadius
		local text = "TIME UNTIL DETONATION: " .. string.FormattedTime(remain, "%02i:%02i")

		draw.SimpleText(text, "ZCity_Veteran", x, y, Color(255, 255, 255, 255), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	-- Round intro. Victims keep the homicide bystander intro; threats get the
	-- Overstimulated intro set in the bundled Hatch font.
	if zb.ROUND_START + 8.5 > now then
		local fade = math.Clamp(zb.ROUND_START + 8 - now, 0, 1)

		if team == TEAM_THREAT then
			local roleName = ply:GetNWString("OverstimulatedRole", roles[TEAM_THREAT].name)
			local darkRed = Color(120, 15, 15, 255 * fade)
			local brightRed = Color(255, 45, 45, 255 * fade)

			draw.SimpleText("Overstimulated", "Overstimulated_PanicTitle", sw * 0.5, sh * 0.1, darkRed, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			DrawColoredRoleLine("You are", roleName, "Overstimulated_Panic", sw * 0.5, sh * 0.5, darkRed, brightRed)
			draw.SimpleText(roles[TEAM_THREAT].objective, "Overstimulated_Panic", sw * 0.5, sh * 0.9, darkRed, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		elseif team == TEAM_VICTIM and ply:Alive() then
			draw.SimpleText("Overstimulated", "ZB_HomicideMediumLarge", sw * 0.5, sh * 0.1, Color(0, 162, 255, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText("You are a Bystander", "ZB_HomicideMediumLarge", sw * 0.5, sh * 0.5, Color(0, 120, 190, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText("You are a bystander of a murder scene, although it didn't happen to you, you better be cautious.", "ZB_HomicideMedium", sw * 0.5, sh * 0.9, Color(0, 120, 190, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	-- Brief intro for players who come back as SWAT.
	if swatIntroAt > 0 and now < swatIntroAt + 8 then
		local fade = math.Clamp(swatIntroAt + 8 - now, 0, 1)
		local data = roles[TEAM_SWAT]

		draw.SimpleText("You are " .. data.name, "ZC_MM_Title", sw * 0.5, sh * 0.45, Color(data.color1.r, data.color1.g, data.color1.b, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(data.objective, "ZCity_Veteran", sw * 0.5, sh * 0.9, Color(255, 255, 255, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	-- End-of-round incident report.
	if reportData and reportUntil > now then
		local fadeIn = math.Clamp((now - reportStart) / 0.8, 0, 1)
		local fadeOut = math.Clamp((reportUntil - now) / 1.5, 0, 1)
		local fade = math.min(fadeIn, fadeOut)

		surface.SetDrawColor(0, 0, 0, 180 * fade)
		surface.DrawRect(0, 0, sw, sh)

		draw.SimpleText(reportData.title or "Incident Report", "ZC_MM_Title", sw * 0.5, sh * 0.25, Color(200, 50, 50, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(reportData.winner or "Outcome: unknown", "ZCity_Veteran", sw * 0.5, sh * 0.34, Color(255, 255, 255, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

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

		draw.SimpleText("Silence lingers where the shots once spoke.", reportFont, sw * 0.5, math.min(y + lineHeight * 1.25, sh * 0.9), Color(190, 190, 190, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	-- Messianic-only crazed images flash on top of every other HUD element.
	DrawHallucinationFlashes(now)

	-- Paranoid's forced minigame sits above the darkened screen edges.
	DrawParanoidMinigame(now)
end
