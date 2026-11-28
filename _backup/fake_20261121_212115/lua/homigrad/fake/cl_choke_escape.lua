-- Choke escape system (client)
-- Draws a "press E to struggle" prompt for the player being choked.
-- Every E press shakes the prompt violently, and a soundtrack fades in for
-- the victim while choked, then fades out after release/escape.

local soundtrack = nil        -- CSound object
local soundtrackActive = false
local soundtrackVol = 0
local lastKick = 0
local escapeFlashUntil = 0

-- Victim soundtrack while choked. "Self Strangulation" by Techno Animal
-- (N.Sputnik) replaced the old fixedgoodnight track.
local SOUNDTRACK_PATH = "neckslash/victimmusic/selfstrangulation.mp3"
local FADE_IN_TIME = 1.5
local FADE_OUT_TIME = 2.0
local SHAKE_TIME = 0.35 -- how long the violent shake lasts after a kick

local colorText = Color(255, 90, 90, 255)
local colorEscaped = Color(120, 255, 120, 255)

surface.CreateFont("ChokeEscapePrompt", {
	font = "Tahoma",
	size = math.max(18, ScrW() * 0.016),
	weight = 700,
	antialias = true,
})
surface.CreateFont("ChokeEscapeEscaped", {
	font = "Tahoma",
	size = math.max(26, ScrW() * 0.024),
	weight = 900,
	antialias = true,
})

-- ---------------------------------------------------------------
-- Soundtrack
-- ---------------------------------------------------------------
local function EnsureSound()
	if soundtrack then return soundtrack end
	local ply = LocalPlayer()
	if not IsValid(ply) then return nil end
	soundtrack = CreateSound(ply, SOUNDTRACK_PATH)
	return soundtrack
end

local function UpdateSoundtrack()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end

	local dt = FrameTime()
	local choked = ply:GetNWBool("BeingChoked", false)

	if choked then
		local snd = EnsureSound()
		if not snd then return end

		if not soundtrackActive then
			snd:Play()
			snd:ChangeVolume(0, 0)
			soundtrackActive = true
			soundtrackVol = 0
		end

		-- fade in
		soundtrackVol = math.min(soundtrackVol + dt / FADE_IN_TIME, 1)
		snd:ChangeVolume(soundtrackVol * 0.85, 0)
	else
		if not soundtrackActive then return end

		-- fade out, then stop
		soundtrackVol = soundtrackVol - dt / FADE_OUT_TIME
		if soundtrackVol <= 0 then
			soundtrackVol = 0
			soundtrackActive = false
			-- Drop the channel: the next choke gets a fresh CSound so the
			-- track always starts from the beginning instead of resuming
			-- wherever the last choke left it.
			if soundtrack then soundtrack:Stop() end
			soundtrack = nil
		elseif soundtrack then
			soundtrack:ChangeVolume(soundtrackVol * 0.85, 0)
		end
	end
end

-- ---------------------------------------------------------------
-- HUD prompt
-- ---------------------------------------------------------------
local function DrawPrompt(ply, now)
	local sinceKick = now - lastKick
	local shake
	if sinceKick >= 0 and sinceKick < SHAKE_TIME then
		-- violent shake right after a kick, decaying
		shake = (1 - sinceKick / SHAKE_TIME) * 22
	else
		-- subtle tremble so the prompt feels alive
		shake = 1.5 + math.sin(now * 9) * 1.5
	end
	local x = ScrW() * 0.5 + math.Rand(-shake, shake)
	local y = ScrH() * 0.72 + math.Rand(-shake, shake)

	local text = "STRUGGLE! PRESS E TO ESCAPE THE CHOKE"
	surface.SetFont("ChokeEscapePrompt")
	local tw, th = surface.GetTextSize(text)

	local padX, padY = 14, 8
	local bw, bh = tw + padX * 2, th + padY * 2

	-- backing plate
	draw.RoundedBox(6, x - bw / 2, y - bh / 2, bw, bh, Color(0, 0, 0, 160))

	-- heartbeat pulse border
	local pulse = math.sin(now * 5) * 0.5 + 0.5
	surface.SetDrawColor(190, 40, 40, 120 + pulse * 100)
	surface.DrawOutlinedRect(x - bw / 2, y - bh / 2, bw, bh, 2)

	-- main text
	draw.SimpleText(text, "ChokeEscapePrompt", x, y, colorText, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	-- key hint pill under the prompt
	local keyText = "[E]"
	surface.SetFont("ChokeEscapePrompt")
	local kw, kh = surface.GetTextSize(keyText)
	local ky = y + bh / 2 + kh
	draw.RoundedBox(4, x - kw / 2 - 8, ky - kh / 2, kw + 16, kh + 4, Color(0, 0, 0, 140))
	draw.SimpleText(keyText, "ChokeEscapePrompt", x, ky + 2, Color(255, 255, 255, 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

hook.Add("HUDPaint", "ChokeEscapeHUD", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end

	local now = CurTime()

	-- detect a fresh kick from the server and react (shake + effort sound)
	-- (the physical impact sounds are emitted server-side on the ragdoll;
	-- this client layer is just the victim's own "effort" whoosh)
	local at = ply:GetNWFloat("ChokeKickAt", 0)
	if at > lastKick then
		lastKick = at
		ply:EmitSound("player/shove_0" .. math.random(1, 5) .. ".wav", 45, math.random(110, 125), 0.5)
	end

	-- remember escape moment for the flash
	local esc = ply:GetNWFloat("ChokeEscapedAt", 0)
	if esc > 0 and esc > escapeFlashUntil - 0.8 then
		escapeFlashUntil = esc + 0.8
	end

	if ply:GetNWBool("BeingChoked", false) then
		DrawPrompt(ply, now)
	end

	-- ESCAPED! flash (drawn outside the prompt so it survives release)
	if escapeFlashUntil > now then
		local a = math.Clamp((escapeFlashUntil - now) / 0.8, 0, 1)
		draw.SimpleText("ESCAPED!", "ChokeEscapeEscaped", ScrW() * 0.5, ScrH() * 0.6, ColorAlpha(colorEscaped, a * 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	UpdateSoundtrack()
end)

-- reset soundtrack state on respawn / cleanup
hook.Add("OnEntityCreated", "ChokeEscapeSoundtrackReset", function(ent)
	if ent == LocalPlayer() then
		soundtrackVol = 0
		soundtrackActive = false
		if soundtrack then
			soundtrack:Stop()
			soundtrack = nil
		end
	end
end)

-- Silenced while choked ---------------------------------------------------------
-- A strangled victim has no air to speak with: the voice bind is swallowed
-- outright, and trying to talk only brings up a thought about not being able
-- to make a sound. The server mutes the mic on its side too.

local chokeNoVoiceThoughts = {
	"I can't breathe... I can't speak...",
	"No sound comes out. My throat is sealed shut.",
	"Can't... make... a sound...",
	"Nothing but a thin wheeze. No words.",
	"I try to call for help. Only a choke comes out.",
	"Air— I need air— I can't even scream—",
	"My voice is gone. Just a strangled rasp.",
}

local chokeNoVoiceColor = Color(255, 90, 90)
local nextNoVoiceThink = 0

local function ChokeVoiceDenied(ply)
	if nextNoVoiceThink > CurTime() then return end
	nextNoVoiceThink = CurTime() + 2

	-- (msg, showTimer, clr) - client-side notification signature
	ply:Notify(table.Random(chokeNoVoiceThoughts), 2, chokeNoVoiceColor)
end

-- swallow the voice bind before the engine ever sees it
hook.Add("PlayerBindPress", "ChokeNoVoiceBind", function(ply, bind, pressed)
	if not pressed or not bind:lower():find("voicerecord") then return end
	if not IsValid(ply) or not ply:GetNWBool("BeingChoked", false) then return end

	ChokeVoiceDenied(ply)
	return true
end)
