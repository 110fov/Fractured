local MODE = MODE

local roleText, roleColor, roleUntil = nil, color_white, 0

-- ============================================================================
-- Tension intro track.
-- Skip the first 30 seconds of the file, fade in with the black intro screen,
-- duck to a quiet bed when the screen fades, hold until the traitors are
-- chosen, then fade out completely.
-- ============================================================================
local TENSION_TRACK = "sound/tension.mp3"
local TRACK_OFFSET = 30
local INTRO_VOLUME = 0.75
local QUIET_VOLUME = 0.10
local FADE_IN = 2.0

local introStation
local introStartedAt = 0
local introVolume = 0
local nextRestartAt = 0

function MODE.StopTensionIntroAudio()
	if introStation then
		introStation:Stop()
	end
	introStation = nil
	introStartedAt = 0
	introVolume = 0
end

function MODE.StartTensionIntroAudio()
	MODE.StopTensionIntroAudio()
	MODE.TensionRolesChosen = false
	introStartedAt = CurTime()
	nextRestartAt = CurTime() + 2

	sound.PlayFile(TENSION_TRACK, "noblock noplay", function(station)
		if not station then return end
		introStation = station
		station:EnableLooping(false)
		station:SetVolume(0)
		pcall(station.SetTime, station, TRACK_OFFSET)
		station:Play()
		pcall(station.SetTime, station, TRACK_OFFSET)
	end)
end

hook.Add("Think", "HG_TensionIntroAudio", function()
	local station = introStation
	if not station then return end

	local round = CurrentRound and CurrentRound()
	local isTension = MODE.Type == "tension" or (round and round.name == "tension")
	if not isTension then
		-- Round state can lag the intro net message by a frame.
		if CurTime() - introStartedAt > 1 then
			MODE.StopTensionIntroAudio()
		end
		return
	end

	local now = CurTime()
	local lply = LocalPlayer()
	local chosenAt = IsValid(lply) and lply:GetNWFloat("HG_TensionEnd", 0) or 0
	if chosenAt <= 0 and not MODE.TensionRolesChosen then
		-- NW may arrive a frame after the intro starts. After the role splash
		-- arrives, chosenAt being 0 means "roles are out", not "not yet".
		chosenAt = introStartedAt + (MODE.TensionDelay or 180)
	end

	local introEnd = MODE.DynamicFadeScreenEndTime or (introStartedAt + 6)
	local target

	if now < introEnd then
		target = INTRO_VOLUME * math.Clamp((now - introStartedAt) / FADE_IN, 0, 1)
	elseif chosenAt > now then
		-- Screen is gone, traitors not picked yet: fade down but keep a quiet
		-- bed instead of silence.
		target = QUIET_VOLUME
	else
		target = 0
	end

	introVolume = Lerp(FrameTime() * 3, introVolume or 0, target)
	pcall(station.SetVolume, station, introVolume)

	if target <= 0 and introVolume < 0.01 then
		MODE.StopTensionIntroAudio()
		return
	end

	-- The file can be shorter than the 3-minute countdown; restart it from the
	-- 30-second mark while the quiet bed is still wanted.
	if chosenAt > now and now > nextRestartAt
		and station.IsPlaying and not station:IsPlaying() then
		station:Play()
		pcall(station.SetTime, station, TRACK_OFFSET)
		nextRestartAt = now + 2
	end
end)

net.Receive("HG_TensionRole", function()
	local traitor = net.ReadBool()
	local seconds = net.ReadFloat()
	MODE.TensionRolesChosen = true
	roleText = traitor and "YOU ARE THE TRAITOR" or "YOU ARE A BYSTANDER"
	roleColor = traitor and Color(235, 40, 40) or Color(230, 230, 230)
	roleUntil = CurTime() + math.max(seconds or 7, 1)
	chat.AddText(roleColor, roleText)
end)

hook.Add("HUDPaint", "HG_TensionHUD", function()
	if not CurrentRound or not CurrentRound() or CurrentRound().name ~= "tension" then return end
	local ply = LocalPlayer()
	if not IsValid(ply) then return end

	local endTime = ply:GetNWFloat("HG_TensionEnd", 0)
	local w, h = ScrW(), ScrH()

	if endTime > CurTime() then
		local blink = math.sin(CurTime() * 3) >= 0 and Color(255, 0, 0) or Color(0, 0, 0)
		local text = (MODE.TensionTimerText or "The traitors are chosen in: ")
			.. string.FormattedTime(math.max(endTime - CurTime(), 0), "%02i:%02i")

		-- Top-centre countdown.
		local timerY = h * 0.06
		draw.SimpleText(text, "ZB_HomicideMedium", w / 2, timerY, Color(0, 0, 0), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(text, "ZB_HomicideMedium", (w / 2) - 2, timerY - 2, blink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

		-- Same font/colours, directly below the timer.
		local subText = "Karma loss is doubled until the timer ends, behave."
		local subY = timerY + ScreenScale(26)
		draw.SimpleText(subText, "ZB_HomicideMedium", w / 2, subY, Color(0, 0, 0), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(subText, "ZB_HomicideMedium", (w / 2) - 2, subY - 2, Color(255, 0, 0), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	if roleText and CurTime() < roleUntil then
		local a = math.Clamp((roleUntil - CurTime()) / 1.2, 0, 1)
		local col = Color(roleColor.r, roleColor.g, roleColor.b, 255 * a)
		surface.SetFont("ZB_HomicideMediumLarge")
		local tw = select(1, surface.GetTextSize(roleText))
		local boxW = math.min(tw + ScreenScale(40), w * 0.9)
		surface.SetDrawColor(10, 10, 10, 190 * a)
		surface.DrawRect(w / 2 - boxW / 2, h * 0.40, boxW, ScreenScale(34))
		draw.SimpleTextOutlined(roleText, "ZB_HomicideMediumLarge", w / 2, h * 0.40 + ScreenScale(17), col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 2, Color(0, 0, 0, 220 * a))
	end
end)

print("[tension] HUD timer v2 loaded")
