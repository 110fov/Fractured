local MODE = MODE
MODE.name = "hmcd"

--\\Local Functions
local function screen_scale_2(num)
	return ScreenScale(num) / (ScrW() / ScrH())
end
--//

MODE.TypeSounds = {
	["standard"] = {"snd_jack_hmcd_psycho.mp3","snd_jack_hmcd_shining.mp3"},
	["suicidelunatic"] = "zbattle/jihadmode.mp3",
	["wildwest"] = "snd_jack_hmcd_wildwest.mp3",
	["supermario"] = "snd_jack_hmcd_psycho.mp3",
	["deception"] = {"snd_jack_hmcd_psycho.mp3","snd_jack_hmcd_shining.mp3"},
	["disguised"] = "disguised.mp3",
	["confusion"] = "confusion.mp3",
	["meleecity"] = {"snd_jack_hmcd_psycho.mp3","snd_jack_hmcd_shining.mp3"},
	["fragile"] = "fragile.mp3",
	["fractured"] = "fractured.mp3",
}

-- Round types whose intro track streams through sound.PlayFile instead of
-- surface.PlaySound: surface.PlaySound silently fails on 48 kHz tracks, which
-- is why the disguised intro never played.
MODE.IntroStreamTypes = {
	["fragile"] = true,
	["fractured"] = true,
	["disguised"] = true,
	["confusion"] = true,
}

local fade = 0

--\\ Round-start intro: every new homicide mode's track plays the same way and
-- fades out starting 5 seconds in, fully silent at 12 seconds.
local introStation

local function StopRoundIntro()
	if MODE.StopTensionIntroAudio then MODE.StopTensionIntroAudio() end
	if IsValid(introStation) then
		introStation:Stop()
		introStation = nil
	end
end

local function PlayRoundIntro(fileName)
	StopRoundIntro()
	sound.PlayFile("sound/" .. fileName, "noblock noplay", function(station)
		if not IsValid(station) then return end
		introStation = station
		station:EnableLooping(false)
		station:SetVolume(1)
		station:Play()
	end)
end

hook.Add("Think", "HMCD_RoundIntroFade", function()
	local station = introStation
	if not IsValid(station) then return end
	local elapsed = station:GetTime() or 0
	if elapsed >= 12 then
		StopRoundIntro()
		return
	end
	-- Volume holds for the first 5 seconds, then ramps down over the next 7.
	if elapsed > 5 then
		station:SetVolume(math.Clamp(1 - (elapsed - 5) / 7, 0, 1))
	end
end)
--//

net.Receive("HMCD_RoundStart",function()
	for i, ply in player.Iterator() do
		ply.isTraitor = false
		ply.isGunner = false
	end

	--\\
	lply.isTraitor = net.ReadBool()
	lply.isGunner = net.ReadBool()
	MODE.Type = net.ReadString()
	local screen_time_is_default = net.ReadBool()
	lply.SubRole = net.ReadString()
	lply.MainTraitor = net.ReadBool()
	MODE.TraitorWord = net.ReadString()
	MODE.TraitorWordSecond = net.ReadString()
	MODE.TraitorExpectedAmt = net.ReadUInt(MODE.TraitorExpectedAmtBits)
	StartTime = CurTime()
	MODE.TraitorsLocal = {}
	-- last round's team goes; one that just arrived for this round stays
	-- (HMCD_TraitorTeam can land before this staggered message)
	if CurTime() - (MODE.TraitorTeamAt or -100) > 10 or not lply.isTraitor then MODE.TraitorTeam = nil end

	if MODE.Type == "confusion" then
		-- Confusion: everyone - the real traitor(s) included - is told the
		-- exact same thing at round start. Identities are revealed only at
		-- the end of the round.
		if screen_time_is_default then
			chat.AddText("You are the traitor. Or so you were told...")
			chat.AddText("You are alone on your mission.")
		end
	elseif(lply.isTraitor and screen_time_is_default)then
		if(MODE.TraitorExpectedAmt == 1)then
			chat.AddText("You are alone on your mission.")
		else
			if(MODE.TraitorExpectedAmt == 2)then
				chat.AddText("You have 1 accomplice")
			else
				chat.AddText("There are(is) " .. MODE.TraitorExpectedAmt - 1 .. " traitor(s) besides you")
			end
			-- fractured: no secret words; every traitor sees the team (F4 panel)
		end

		if(lply.MainTraitor)then
			if(MODE.TraitorExpectedAmt > 1)then
				chat.AddText("Traitor names (only you, as a main traitor can see them):")
			end

			for key = 1, MODE.TraitorExpectedAmt do
				local traitor_info = {net.ReadColor(false), net.ReadString()}

				if(MODE.TraitorExpectedAmt > 1)then
					MODE.TraitorsLocal[#MODE.TraitorsLocal + 1] = traitor_info

					chat.AddText(traitor_info[1], "\t" .. traitor_info[2])
				end
			end
		end
	end

	lply.Profession = net.ReadString()
	--//

	if(MODE.RoleChooseRoundTypes[MODE.Type] and !screen_time_is_default)then
		MODE.DynamicFadeScreenEndTime = CurTime() + MODE.RoleChooseRoundStartTime
	else
		MODE.DynamicFadeScreenEndTime = CurTime() + MODE.DefaultRoundStartTime
	end

	MODE.RoleEndedChosingState = screen_time_is_default

	StopRoundIntro()
	if screen_time_is_default then
		local isTensionRound = MODE.Type == "tension"
			or (CurrentRound and CurrentRound() and CurrentRound().name == "tension")
		if isTensionRound and MODE.StartTensionIntroAudio then
			-- Tension has its own long intro cue: skip the first 30 seconds,
			-- fade in, duck after the intro screen, then fade out when the
			-- traitors are selected.
			MODE.StartTensionIntroAudio()
		else
			local introSound = MODE.TypeSounds[MODE.Type]

			if istable(introSound) then
				introSound = table.Random(introSound)
			end

			if introSound and MODE.IntroStreamTypes[MODE.Type] then
				-- Streamed intro with the 5-to-12-second fade (fragile / fractured /
				-- disguised / confusion). sound.PlayFile also handles 48 kHz tracks,
				-- which surface.PlaySound cannot play.
				PlayRoundIntro(introSound)
			elseif introSound then
				surface.PlaySound(introSound)
			end
		end
	end

	fade = 0
end)

MODE.TypeNames = {
	["standard"] = "Standard",
	["fragile"] = "Fragile",
	["suicidelunatic"] = "Suicide Lunatic",
	["wildwest"] = "Wild west",
	["supermario"] = "Super Mario",
	["deception"] = "Deception",
	["disguised"] = "Disguised",
	["confusion"] = "Confusion",
	["meleecity"] = "Melee City",
	["tension"] = "Tension",
	["fractured"] = "Fractured"
}

--local hg_coolvetica = ConVarExists("hg_coolvetica") and GetConVar("hg_coolvetica") or CreateClientConVar("hg_coolvetica", "0", true, false, "changes every text to coolvetica because its good", 0, 1)
local hg_font = ConVarExists("hg_font") and GetConVar("hg_font") or CreateClientConVar("hg_font", "Bahnschrift", true, false, "Change UI text font")
local font = function() -- hg_coolvetica:GetBool() and "Coolvetica" or "Bahnschrift"
    local usefont = "Bahnschrift"

    if hg_font:GetString() != "" then
        usefont = hg_font:GetString()
    end

    return usefont
end

surface.CreateFont("ZB_HomicideSmall", {
	font = font(),
	size = ScreenScale(15),
	weight = 400,
	antialias = true
})

surface.CreateFont("ZB_HomicideMedium", {
	font = font(),
	size = ScreenScale(15),
	weight = 400,
	antialias = true
})

surface.CreateFont("ZB_HomicideMediumLarge", {
	font = font(),
	size = ScreenScale(25),
	weight = 400,
	antialias = true
})

surface.CreateFont("ZB_HomicideLarge", {
	font = font(),
	size = ScreenScale(30),
	weight = 400,
	antialias = true
})

surface.CreateFont("ZB_HomicideHumongous", {
	font = font(),
	size = 255,
	weight = 400,
	antialias = true
})

MODE.TypeObjectives = {}
MODE.TypeObjectives.standard = {
	traitor = {
		objective = "You're geared up with items, poisons, explosives and weapons hidden in your pockets. Murder everyone here.",
		name = "a Murderer",
		color1 = Color(190,0,0),
		color2 = Color(190,0,0)
	},

	gunner = {
		objective = "You are the hero. You carry a concealed firearm - find the murderer and stop them.",
		name = "the Hero",
		color1 = Color(0,120,190),
		color2 = Color(158,0,190)
	},

	innocent = {
		objective = "You are a bystander of a murder scene, although it didn't happen to you, you better be cautious.",
		name = "a Bystander",
		color1 = Color(0,120,190)
	},
}

MODE.TypeObjectives.fragile = table.Copy(MODE.TypeObjectives.standard)
MODE.TypeObjectives.fragile.traitor.objective = "You are fragile, so is everyone else. Kill them all."
MODE.TypeObjectives.fragile.gunner.objective = "You have a fragile body but a strong heart. Protect everyone."
MODE.TypeObjectives.fragile.innocent.objective = "You are fragile. Even a simple trip can be fatal."

MODE.TypeObjectives.disguised = table.Copy(MODE.TypeObjectives.standard)
MODE.TypeObjectives.disguised.traitor.objective = "Everyone looks like someone else this round. Pick a face, any face, and murder them all."
MODE.TypeObjectives.disguised.gunner.objective = "Everyone is wearing a stranger's face. Trust nobody, but protect the ones you're sure of."
MODE.TypeObjectives.disguised.innocent.objective = "Nobody is who they appear to be. Watch how people move, not how they look."

MODE.TypeObjectives.confusion = {
	traitor = {
		objective = "You were told you are the traitor. Everyone else was told the same. Only one of you is telling the truth.",
		name = "a Suspected Traitor",
		color1 = Color(190,90,0),
		color2 = Color(190,90,0)
	},

	gunner = {
		objective = "You were told you are the traitor. Everyone else was told the same. Only one of you is telling the truth.",
		name = "a Suspected Traitor",
		color1 = Color(190,90,0),
		color2 = Color(190,90,0)
	},

	innocent = {
		objective = "You were told you are the traitor. Everyone else was told the same. Only one of you is telling the truth.",
		name = "a Suspected Traitor",
		color1 = Color(190,90,0)
	},
}

MODE.TypeObjectives.meleecity = table.Copy(MODE.TypeObjectives.standard)
MODE.TypeObjectives.meleecity.traitor.objective = "No guns, no poisons, just steel in your hand. Butcher everyone here."
MODE.TypeObjectives.meleecity.gunner.objective = "You are a bystander in a city of blades. Keep your distance and stay alive."
MODE.TypeObjectives.meleecity.gunner.name = "a Bystander" -- no hero in melee city
MODE.TypeObjectives.meleecity.innocent.objective = "You are a bystander of a murder scene in a city where fists and blades rule."

-- Tension has no traitor at spawn; roles are rolled after the countdown. The
-- intro screen still needs an entry here or HUDPaint returns before drawing it.
MODE.TypeObjectives.tension = table.Copy(MODE.TypeObjectives.standard)
MODE.TypeObjectives.tension.traitor.objective = "The wait is over. Everyone trusted you, and that was their mistake. Kill them all."
MODE.TypeObjectives.tension.traitor.name = "a Murderer"
MODE.TypeObjectives.tension.gunner.objective = "The traitor is among you now. Stay sharp and watch who moves first."
MODE.TypeObjectives.tension.gunner.name = "a Bystander"
MODE.TypeObjectives.tension.innocent.objective = "Nobody knew who the traitor was until now. Survive the panic."
MODE.TypeObjectives.tension.innocent.name = "a Bystander"

MODE.TypeObjectives.fractured = table.Copy(MODE.TypeObjectives.standard)
MODE.TypeObjectives.fractured.traitor.objective = "Reality is cracked open and everything spills out. Murder everyone while the world falls apart."
MODE.TypeObjectives.fractured.gunner.objective = "The world is falling apart around you. Protect whoever is still sane."
MODE.TypeObjectives.fractured.innocent.objective = "The world is broken and wrong things happen. Survive it."

MODE.TypeObjectives.wildwest = {
	traitor = {
		objective = "This town ain't that big for all of us.",
		name = "The Killer",
		color1 = Color(190,0,0),
		color2 = Color(190,0,0)
	},

	gunner = {
		objective = "You're the sheriff of this town. You gotta find and kill the lawless bastard.",
		name = "The Sheriff",
		color1 = Color(0,120,190),
		color2 = Color(158,0,190)
	},

	innocent = {
		objective = "We gotta get justice served over here, there's a lawless prick murdering men.",
		name = "a Fellow Cowboy",
		color1 = Color(0,120,190),
		color2 = Color(158,0,190)
	},
}

MODE.TypeObjectives.deception = {
	traitor = {
		objective = "You are an innocent, rely only on yourself, but stick around with crowds to make traitor's job harder.",
		name = "an Innocent",
		color1 = Color(0,120,190)
	},

	gunner = {
		objective = "You are an innocent, rely only on yourself, but stick around with crowds to make traitor's job harder.",
		name = "an Innocent",
		color1 = Color(0,120,190)
	},

	innocent = {
		objective = "You are an innocent, rely only on yourself, but stick around with crowds to make traitor's job harder.",
		name = "an Innocent",
		color1 = Color(0,120,190)
	},
}

MODE.TypeObjectives.suicidelunatic = {
	traitor = {
		objective = "THEY KILLED MY FUCKING GOAT... MY WIFE!",
		name = "Muhammed Insaf Rafiq",
		color1 = Color(190,0,0),
		color2 = Color(190,0,0)
	},

	gunner = {
		objective = "Poopjeet has gone crazy.. He needs to die",
		name = "an Innocent",
		color1 = Color(0,120,190)
	},

	innocent = {
		objective = "We can hear a guy screaming about his... goat?",
		name = "an Innocent",
		color1 = Color(0,120,190)
	},
}


MODE.TypeObjectives.supermario = {
	traitor = {
		objective = "You're the evil Mario! Jump around and take down everyone.",
		name = "Traitor Mario",
		color1 = Color(190,0,0),
		color2 = Color(190,0,0)
	},

	gunner = {
		objective = "You're the hero Mario! Use your jumping ability to stop the traitor.",
		name = "Hero Mario",
		color1 = Color(158,0,190),
		color2 = Color(158,0,190)
	},

	innocent = {
		objective = "You're a bystander Mario, survive and avoid the traitor's traps!",
		name = "Innocent Mario",
		color1 = Color(0,120,190)
	},
}

function MODE:RenderScreenspaceEffects()
	-- MODE.DynamicFadeScreenEndTime = MODE.DynamicFadeScreenEndTime or 0
	fade_end_time = MODE.DynamicFadeScreenEndTime or 0
	local time_diff = fade_end_time - CurTime()
	-- the intro (MODE:HUDPaint) brings its own black and tears it open at the end
	if MODE.IntroShown and CurTime() - MODE.IntroShown < 0.25 then zb.RemoveFade() return end

	if(time_diff > 0)then
		zb.RemoveFade()

		local fade = math.min(time_diff / MODE.FadeScreenTime, 1)

		surface.SetDrawColor(0, 0, 0, 255 * fade)
		surface.DrawRect(-1, -1, ScrW() + 1, ScrH() + 1 )
	end
end

local handicap = {
	[1] = "You are handicapped: your right leg is broken.",
	[2] = "You are handicapped: you are suffering from severe obesity.",
	[3] = "You are handicapped: you are suffering from hemophilia.",
	[4] = "You are handicapped: you are physically incapacitated."
}

local function EaseOut(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end

-- ---------------------------------------------------------------------------
-- Fractured intro: the normal intro, clean and readable, that keeps breaking.
-- Glitches are short events, not constant noise: time is cut into slots of
-- GLITCH_SLOT seconds and a hash decides whether an element is corrupted in
-- that slot, so each broken frame holds for a moment like a real bad signal,
-- then snaps back. A few big hits break the whole screen at once.
-- ---------------------------------------------------------------------------
local GLITCH_CHARS = { "#", "%", "/", "\\", "?", "&", "*", "<", ">", "_", "=", "0", "1", "|" }
local GLITCH_SLOT = 0.085

-- whole-screen hits: { start, length } in seconds after the round began
local MAJOR_HITS = { { 1.15, 0.16 }, { 2.9, 0.28 }, { 4.7, 0.12 }, { 5.55, 0.4 } }

-- "wrong" text an element flickers to now and then (role names are filled in
-- each frame from the round's own roles)
local GLITCH_ALT = {
	["Homicide"] = { "Suicide", "H0micide", "Homic1de" },
	["Fractured"] = { "Fr4ctured", "Fractur", "Fixed", "F R A C T U R E D" },

}

-- stable pseudo-random 0..1 for (a, b)
local function H(a, b)
	local v = math.sin(a * 12.9898 + b * 78.233) * 43758.5453
	return v - math.floor(v)
end

local function Chars(text)
	local out = {}
	for _, c in utf8.codes(text) do out[#out + 1] = utf8.char(c) end
	return out
end

-- swap a couple of characters for junk
local function Corrupt(text, slot, seed)
	local chars = Chars(text)
	local n = #chars
	if n == 0 then return text end
	for i = 1, 1 + math.floor(H(slot, seed + 5) * 2) do
		local idx = 1 + math.floor(H(slot + i, seed + 6) * n)
		if chars[idx] and chars[idx] ~= " " then
			chars[idx] = GLITCH_CHARS[1 + math.floor(H(slot + i, seed + 7) * #GLITCH_CHARS)]
		end
	end
	return table.concat(chars)
end

-- the text resolves from junk, left to right, as it appears
local function Decode(text, k, slot, seed)
	if k >= 1 then return text end
	local chars = Chars(text)
	local n = #chars
	for i = 1, n do
		if chars[i] ~= " " and k < i / n then
			chars[i] = GLITCH_CHARS[1 + math.floor(H(slot + i, seed) * #GLITCH_CHARS)]
		end
	end
	return table.concat(chars)
end

local function MajorHit(t)
	for _, m in ipairs(MAJOR_HITS) do
		if t >= m[1] and t < m[1] + m[2] then return true, t - m[1] end
	end
	return false
end

-- one element of the intro. rate 0..1: how often it breaks on its own
local function Glitch(text, font, x, y, col, at, t, rate)
	local k = EaseOut((t - at) / 0.9)
	if k <= 0 then return end
	local a = (col.a or 255) * k
	local u = ScrH() / 1080
	local seed = at * 13.7 + math.floor(y) * 0.031
	local slot = math.floor(t / GLITCH_SLOT)
	local yy = y + (1 - k) * 10 * u

	-- how broken this element is in this slot
	local major = MajorHit(t)
	local g = 0
	if major then
		g = 0.6 + 0.4 * H(slot, seed + 1)
	else
		local r = H(slot, seed)
		local p = 0.015 + 0.09 * (rate or 0.5)
		if r < p then g = 0.35 + 0.65 * (r / p) end
	end

	text = Decode(text, math.Clamp((t - at) / 0.45, 0, 1), slot, seed)

	if g <= 0 then
		-- clean frame: just the text with a soft shadow
		draw.SimpleText(text, font, x + 1, yy + 1, Color(0, 0, 0, a * 0.6), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(text, font, x, yy, Color(col.r, col.g, col.b, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		return
	end

	local r1, r2, r3 = H(slot, seed + 2), H(slot, seed + 3), H(slot, seed + 4)
	-- sometimes it says the wrong thing for a frame
	local alts = GLITCH_ALT[text]
	if alts and r1 < 0.3 then
		text = alts[1 + math.floor(r2 * #alts)]
	elseif r3 < 0.55 then
		text = Corrupt(text, slot, seed)
	end

	local jx = (r2 - 0.5) * 22 * g * u
	local jy = (r3 - 0.5) * 6 * g * u
	local split = (3 + 10 * g) * u
	local sw = ScrW()

	surface.SetFont(font)
	local tw, th = surface.GetTextSize(text)
	local top = yy - th / 2

	-- negative frame: the line flips to black text on a white slab
	local negative = H(slot, seed + 15) < 0.22 * g
	local fr, fg, fb = col.r, col.g, col.b
	if negative then
		local px, py = 10 * u, 3 * u
		surface.SetDrawColor(240, 240, 240, a)
		surface.DrawRect(x + jx - tw / 2 - px, top - py, tw + px * 2, th + py * 2)
		fr, fg, fb = 8, 8, 8
	else
		-- afterimages: faint white copies trailing behind, like a bad tape
		local dir = r2 < 0.5 and -1 or 1
		for i = 1, 3 do
			draw.SimpleText(text, font, x + jx + dir * split * i, yy + jy * 0.3, Color(235, 235, 235, a * (0.32 / i)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	-- the real text, cut into strips shoved sideways
	local bands = 3 + math.floor(r1 * 4)
	local bh = th / bands
	local smear = math.floor(H(slot, seed + 16) * bands)
	for b = 0, bands - 1 do
		local hb = H(slot * 3 + b, seed + 8)
		local shove = hb < 0.45 and (H(slot + b, seed + 9) - 0.5) * 70 * g * u or 0
		local y0, y1 = math.floor(top + b * bh), math.ceil(top + (b + 1) * bh)
		render.SetScissorRect(0, y0, sw, y1, true)
		draw.SimpleText(text, font, x + shove + jx, yy, Color(fr, fg, fb, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		-- one strip gets dragged downward, smeared like a stuck scanline
		if b == smear and not negative and g > 0.5 then
			for s = 1, 4 do
				local off = math.floor(s * bh * 0.55)
				render.SetScissorRect(0, y0 + off, sw, y1 + off, true)
				draw.SimpleText(text, font, x + shove + jx, yy + off, Color(fr, fg, fb, a * (0.5 / s)), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
	end
	render.SetScissorRect(0, 0, 0, 0, false)

	-- interlace: thin dark lines through the broken text
	surface.SetDrawColor(0, 0, 0, a * 0.55)
	local step = math.max(2, math.floor(3 * u))
	for ly = top, top + th, step * 2 do
		surface.DrawRect(x + jx - tw / 2 - 8 * u, ly, tw + 16 * u, 1)
	end

	-- dead blocks over the text
	local blocks = math.floor(g * 3 + r2 * 1.5)
	for i = 1, blocks do
		local bx = x - tw / 2 + H(slot + i, seed + 10) * tw
		local by = top + H(slot + i, seed + 11) * th
		local bw = (0.05 + H(slot + i, seed + 12) * 0.25) * tw
		local bhh = math.max(1, (1 + H(slot + i, seed + 13) * 5) * u)
		local white = H(slot + i, seed + 14) < 0.5
		surface.SetDrawColor(white and 255 or 0, white and 255 or 0, white and 255 or 0, a * (white and 0.55 or 0.9))
		surface.DrawRect(bx, by, bw, bhh)
	end
end

-- screen-wide damage during a big hit: a flash, tearing bars, a rolled band
local function GlitchScreen(t, fa)
	local hit, into = MajorHit(t)
	if not hit then return end
	local sw, sh = ScrW(), ScrH()
	local u = sh / 1080
	local slot = math.floor(t / GLITCH_SLOT)
	if into < 0.05 then
		surface.SetDrawColor(255, 255, 255, 22 * fa)
		surface.DrawRect(0, 0, sw, sh)
	end
	for i = 1, 4 + math.floor(H(slot, 50) * 5) do
		local y = H(slot + i, 51) * sh
		local h = (1 + H(slot + i, 52) * 9) * u
		local dark = H(slot + i, 53) < 0.6
		surface.SetDrawColor(dark and 0 or 255, dark and 0 or 255, dark and 0 or 255, (dark and 200 or 30) * fa)
		surface.DrawRect(0, y, sw, h)
	end
	-- a bright band rolling down through the picture, with a dark one behind it
	local ry = (into * 2.5 % 1) * sh
	surface.SetDrawColor(255, 255, 255, 45 * fa)
	surface.DrawRect(0, ry, sw, 2 * u)
	surface.SetDrawColor(0, 0, 0, 160 * fa)
	surface.DrawRect(0, ry + 3 * u, sw, 6 * u)
	-- dead pixel blocks scattered over the screen
	for i = 1, 10 + math.floor(H(slot, 54) * 14) do
		local bx, by = H(slot + i, 55) * sw, H(slot + i, 56) * sh
		local bs = (4 + H(slot + i, 57) * 22) * u
		local white = H(slot + i, 58) < 0.35
		surface.SetDrawColor(white and 235 or 0, white and 235 or 0, white and 235 or 0, (white and 90 or 220) * fa)
		surface.DrawRect(bx, by, bs * (1 + H(slot + i, 59) * 4), bs * 0.35)
	end
end

function MODE:HUDPaint()
	if not MODE.Type or not MODE.TypeObjectives[MODE.Type] then return end
	if lply:Team() == TEAM_SPECTATOR then return end
	if not StartTime then return end
	-- picking a role keeps the screen black longer
	local len = (MODE.DynamicFadeScreenEndTime or 0) - StartTime + 0.4
	local t = CurTime() - StartTime
	if t < 0 or t >= len then return end
	MODE.IntroShown = CurTime()
	local fractured = MODE.Type == "fractured"
	local objs = MODE.TypeObjectives[MODE.Type]
	local fa = 1 - math.Clamp((t - (len - hg.Kit.INTRO_OPEN - 0.3)) / 0.35, 0, 1)

	local mine = (lply.isTraitor and objs.traitor) or (lply.isGunner and objs.gunner) or objs.innocent
	-- "a Bystander" -> "Bystander": the line above already says "You are"
	local role = string.gsub(string.gsub(mine.name, "^[Aa]n? ", ""), "^[Tt]he ", "")
	local grey = Color(170, 166, 160)

	local lines = {}
	local function Line(text, col, small) lines[#lines + 1] = { text = text, col = col, small = small } end

	local sub = lply.SubRole and lply.SubRole ~= "" and MODE.SubRoles[lply.SubRole] or nil
	if lply.SubRole and lply.SubRole ~= "" then Line((sub and sub.Name) or lply.SubRole, Color(225, 222, 214)) end
	if not lply.MainTraitor and lply.isTraitor then Line("Assistant", Color(225, 222, 214)) end

	if lply.isTraitor then
		if lply.MainTraitor then
			MODE.TraitorsLocal = MODE.TraitorsLocal or {}
			if #MODE.TraitorsLocal > 1 then
				Line("With you:", grey, true)
				for _, info in ipairs(MODE.TraitorsLocal) do Line(info[2], info[1]) end
			end
		else
			-- assistants: who the main traitor is (no secret words in fractured)
			for _, info in ipairs(MODE.TraitorTeam or {}) do
				if info[4] then
					Line("Your main traitor:", grey, true)
					Line(info[2], info[1])
					break
				end
			end
		end
	end

	local occupationName = hg.occs and hg.occs.DisplayName(lply)
	if occupationName then Line("Occupation: " .. occupationName, grey, true) end
	local sick = handicap[lply:GetLocalVar("karma_sickness", 0)]
	if sick then Line(sick, grey, true) end

	local Objective = mine.objective
	if sub and sub.Objective then Objective = sub.Objective end
	if not lply.MainTraitor and lply.isTraitor then
		Objective = "You are equipped with nothing. Help other traitors win."
	end
	if not MODE.RoleEndedChosingState then
		Objective = "Round is starting..."
	end

	-- Fractured is the same screen, except that the words keep breaking; during
	-- a big hit they jump sideways too
	local words
	if fractured then
		local gx, gy = 0, 0
		if MajorHit(t) then
			local slot = math.floor(t / GLITCH_SLOT)
			gx = (H(slot, 70) - 0.5) * 40 * (ScrH() / 1080)
			gy = (H(slot, 71) - 0.5) * 10 * (ScrH() / 1080)
		end
		-- for a frame you might be someone else
		GLITCH_ALT[role] = GLITCH_ALT[role] or { objs.traitor.name, objs.gunner.name, objs.innocent.name, "nobody" }
		local AT, RATE = { 0.1, 0.35, 1.0 }, { 0.3, 1, 0.9 }
		words = function(text, font, x, y, col, k, id)
			surface.SetFont(font)
			Glitch(text, font, x + surface.GetTextSize(text) / 2 + gx, y + gy, col, AT[id] or 1, t, RATE[id] or 0.5)
		end
	end

	hg.Kit.Intro(t, {
		len = len,
		title = "Homicide",
		kind = MODE.Type ~= "deception" and MODE.TypeNames[MODE.Type] or nil,
		role = role,
		col = mine.color1,
		lines = lines,
		goal = Objective,
		text = words,
	})

	if fractured then GlitchScreen(t, fa) end
	if hg.PluvTown.Active then
		surface.SetMaterial(hg.PluvTown.PluvMadness)
		surface.SetDrawColor(255, 255, 255, math.random(175, 255) * fa / 2)
		surface.DrawTexturedRect(sw * 0.25, sh * 0.44 - ScreenScale(15), sw / 2, ScreenScale(30))
		draw.SimpleText("SOMEWHERE IN PLUVTOWN", "ZB_ScrappersLarge", sw / 2, sh * 0.44 - ScreenScale(2), Color(0, 0, 0, 255 * fa), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

local CreateEndMenu

net.Receive("hmcd_roundend", function()
	local traitors, gunners = {}, {}

	-- In confusion every player was marked isTraitor at round start (the
	-- "you are the traitor" illusion), so clear the stale flags before the
	-- real traitors are marked - otherwise the end menu would blame everyone.
	for i, ply in player.Iterator() do
		ply.isTraitor = false
		ply.isGunner = false
	end

	for key = 1, net.ReadUInt(MODE.TraitorExpectedAmtBits) do
		local traitor = net.ReadEntity()
		traitors[key] = traitor
		if IsValid(traitor) then traitor.isTraitor = true end -- (they may have left)
	end

	for key = 1, net.ReadUInt(MODE.TraitorExpectedAmtBits) do
		local gunner = net.ReadEntity()
		gunners[key] = gunner
		if IsValid(gunner) then gunner.isGunner = true end
	end

	timer.Simple(2.5, function()


		lply.isPolice = false
		lply.isTraitor = false
		lply.isGunner = false
		lply.MainTraitor = false
		lply.SubRole = nil
		lply.Profession = nil
	end)

	traitor = traitors[1] or Entity(0)

	-- the card screen (lua/homigrad/roundend/cl_roundend.lua); old list as a fallback
	if hg.OpenRoundEndScreen then
		hg.OpenRoundEndScreen(traitors, gunners)
	else
		CreateEndMenu(traitor)
	end
end)

net.Receive("hmcd_announce_traitor_lose", function()
	local traitor = net.ReadEntity()
	local traitor_alive = net.ReadBool()

	if(IsValid(traitor))then
		chat.AddText(color_white, (traitor_alive and "" or "Traitor "), traitor:GetPlayerColor():ToColor(), traitor:GetPlayerName() .. ", " .. traitor:Nick(), color_white, " was " .. (traitor_alive and "a Traitor." or "killed."))
	end
end)

local colGray = Color(85,85,85)
local colRed = Color(130,10,10)
local colRedUp = Color(160,30,30)

local colBlue = Color(10,10,160)
local colBlueUp = Color(40,40,160)
local col = Color(255,255,255,255)

local colSpect1 = Color(75,75,75,255)
local colSpect2 = Color(255,255,255)

local colorBG = Color(55,55,55,255)
local colorBGBlacky = Color(40,40,40,255)

local blurMat = Material("pp/blurscreen")
local Dynamic = 0

BlurBackground = BlurBackground or hg.DrawBlur

if IsValid(hmcdEndMenu) then
	hmcdEndMenu:Remove()
	hmcdEndMenu = nil
end

CreateEndMenu = function(traitor)
	if IsValid(hmcdEndMenu) then
		hmcdEndMenu:Remove()
		hmcdEndMenu = nil
	end

	Dynamic = 0
	hmcdEndMenu = vgui.Create("ZFrame")

	if !IsValid(hmcdEndMenu) then return end

	local players = {}

	local traitorName = IsValid(traitor) and traitor:GetPlayerName() or "unknown"
	local traitorNick = IsValid(traitor) and traitor:Nick() or "unknown"

	for i, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR then continue end
		if !IsValid(ply) then return end
		
		players[#players + 1] = {
			nick = ply:Nick(),
			name = ply:GetPlayerName(),
			isTraitor = ply.isTraitor,
			isGunner = ply.isGunner,
			incapacitated = ply.organism and ply.organism.otrub,
			alive = ply:Alive(),
			col = ply:GetPlayerColor():ToColor(),
			frags = ply:Frags(),
			karma = ply.Karma,
			steamid = ply:IsBot() and "BOT" or ply:SteamID64(),
		}
	end

	surface.PlaySound("ambient/alarms/warningbell1.wav")

	local sizeX,sizeY = ScrW() / 2.5, ScrH() / 1.2
	local posX,posY = ScrW() / 1.3 - sizeX / 2, ScrH() / 2 - sizeY / 2

	hmcdEndMenu:SetPos(posX, posY)
	hmcdEndMenu:SetSize(sizeX, sizeY)
	hmcdEndMenu:MakePopup()
	hmcdEndMenu:SetKeyboardInputEnabled(false)
	hmcdEndMenu:ShowCloseButton(false)

	local closebutton = vgui.Create("DButton", hmcdEndMenu)
	closebutton:SetPos(5, 5)
	closebutton:SetSize(ScrW() / 20, ScrH() / 30)
	closebutton:SetText("")

	closebutton.DoClick = function()
		if IsValid(hmcdEndMenu) then
			hmcdEndMenu:Close()
			hmcdEndMenu = nil
		end
	end

	closebutton.Paint = function(self,w,h)
		surface.SetDrawColor(122, 122, 122, 255)
		surface.DrawOutlinedRect(0, 0, w, h, 2.5)
		surface.SetFont("ZB_InterfaceMedium")
		surface.SetTextColor(col.r, col.g, col.b, col.a)
		local lengthX, lengthY = surface.GetTextSize("Close")
		surface.SetTextPos(lengthX - lengthX / 1.1, 4)
		surface.DrawText("Close")
	end

	hmcdEndMenu.PaintOver = function(self,w,h)
		surface.SetFont( "ZB_InterfaceMediumLarge" )
		surface.SetTextColor(col.r,col.g,col.b,col.a)
		local lengthX, lengthY = surface.GetTextSize(traitorName .. " was a traitor ("..traitorNick..")")
		surface.SetTextPos(w / 2 - lengthX / 2, 20)
		surface.DrawText(traitorName .. " was a traitor ("..traitorNick..")")
	end

	-- PLAYERS
	local DScrollPanel = vgui.Create("DScrollPanel", hmcdEndMenu)
	DScrollPanel:SetPos(10, 80)
	DScrollPanel:SetSize(sizeX - 20, sizeY - 90)

	for i, info in ipairs(players) do
		local but = vgui.Create("DButton",DScrollPanel)

		but:SetSize(100,50)
		but:Dock(TOP)
		but:DockMargin( 8, 6, 8, -1 )
		but:SetText("")

		but.Paint = function(self,w,h)
			local col1 = (info.isTraitor and colRed) or (info.alive and colBlue) or colGray
			local col2 = info.isTraitor and (info.alive and colRedUp or colSpect1) or ((info.alive and !info.incapacitated) and colBlueUp) or colSpect1
			local name = info.nick
			surface.SetDrawColor(col1.r, col1.g, col1.b, col1.a)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(col2.r, col2.g, col2.b, col2.a)
			surface.DrawRect(0, h / 2, w, h / 2)

			local col = info.col
			surface.SetFont("ZB_InterfaceMediumLarge")
			local lengthX, lengthY = surface.GetTextSize(name)

			surface.SetTextColor(0, 0, 0, 255)
			surface.SetTextPos(w / 2 + 1, h / 2 - lengthY / 2 + 1)
			surface.DrawText(name)

			surface.SetTextColor(col.r, col.g, col.b, col.a)
			surface.SetTextPos(w / 2, h / 2 - lengthY / 2)
			surface.DrawText(name)


			local col = colSpect2
			surface.SetFont("ZB_InterfaceMediumLarge")
			surface.SetTextColor(col.r,col.g,col.b,col.a)
			local lengthX, lengthY = surface.GetTextSize(info.name)
			surface.SetTextPos(15, h / 2 - lengthY / 2)
			surface.DrawText(info.name .. ((!info.alive and " - died") or (info.incapacitated and " - incapacitated") or ""))

			surface.SetFont("ZB_InterfaceMediumLarge")
			surface.SetTextColor(col.r, col.g, col.b, col.a)
			local lengthX, lengthY = surface.GetTextSize(info.frags)
			surface.SetTextPos(w - lengthX -15,h/2 - lengthY/2)
			surface.DrawText(info.frags)

			local karmaText = math.Round(info.karma or 0) .. " karma"
			local karmaX, karmaY = surface.GetTextSize(karmaText)
			surface.SetTextPos(w - lengthX - 25 - karmaX, h / 2 - karmaY / 2)
			surface.DrawText(karmaText)
		end

		function but:DoClick()
			if info.steamid == "BOT" then chat.AddText(Color(255, 0, 0), "That's a bot.") return end
			gui.OpenURL("https://steamcommunity.com/profiles/"..info.steamid)
		end

		DScrollPanel:AddItem(but)
	end

	return true
end

function MODE:RoundStart()
	-- if IsValid(hmcdEndMenu) then
	-- 	hmcdEndMenu:Remove()
	-- 	hmcdEndMenu = nil
	-- end
end

--\\
net.Receive("HMCD(StartPlayersRoleSelection)", function()
	local role = net.ReadString()

	hg.SelectPlayerRole(role)
end)

function hg.SelectPlayerRole(role, mode)
	role = role or "Traitor"
	mode = mode or "standard"

	if(IsValid(VGUI_HMCD_RolePanelList))then
		VGUI_HMCD_RolePanelList:Remove()
	end

	if(MODE.RoleChooseRoundTypes[mode])then
		//VGUI_HMCD_RolePanelList = vgui.Create("ZB_TraitorSelectionMenu")
		//VGUI_HMCD_RolePanelList:Center()
		VGUI_HMCD_RolePanelList = vgui.Create("HMCD_RolePanelList")
		VGUI_HMCD_RolePanelList.RolesIDsList = MODE.RoleChooseRoundTypes[mode][role]	--; WARNING TCP Reroute
		VGUI_HMCD_RolePanelList.Mode = mode
		-- VGUI_HMCD_RolePanelList:SetSize(ScreenScale(600), ScreenScale(300))
		VGUI_HMCD_RolePanelList:SetSize(screen_scale_2(700), screen_scale_2(300))
		VGUI_HMCD_RolePanelList:Center()
		VGUI_HMCD_RolePanelList:InvalidateParent(false)
		VGUI_HMCD_RolePanelList:Construct()
		VGUI_HMCD_RolePanelList:MakePopup()
	end
end

net.Receive("HMCD(EndPlayersRoleSelection)", function()
	if(IsValid(VGUI_HMCD_RolePanelList))then
		VGUI_HMCD_RolePanelList:Remove()
	end
end)

net.Receive("HMCD(SetSubRole)", function(len, ply)
	lply.SubRole = net.ReadString()
end)
--//

--CreateEndMenu()
