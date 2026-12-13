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

			chat.AddText("Traitor secret words are: \"" .. MODE.TraitorWord .. "\" and \"" .. MODE.TraitorWordSecond .. "\".")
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

MODE.TypeObjectives.soe = {
	traitor = {
		objective = "You're geared up with items, poisons, explosives and weapons hidden in your pockets. Murder everyone here.",
		name = "a Traitor",
		color1 = Color(190,0,0),
		color2 = Color(190,0,0)
	},

	gunner = {
		objective = "You are an innocent with a hunting weapon. Find and neutralize the traitor before it's too late.",
		name = "an Innocent",
		color1 = Color(0,120,190),
		color2 = Color(158,0,190)
	},

	innocent = {
		objective = "You are an innocent, rely only on yourself, but stick around with crowds to make traitor's job harder.",
		name = "an Innocent",
		color1 = Color(0,120,190)
	},
}

MODE.TypeObjectives.gunfreezone = {
	traitor = {
		objective = "You're geared up with items, poisons, explosives and weapons hidden in your pockets. Murder everyone here.",
		name = "a Murderer",
		color1 = Color(190,0,0),
		color2 = Color(190,0,0)
	},

	gunner = {
		objective = "You are a bystander of a murder scene, although it didn't happen to you, you better be cautious.",
		name = "a Bystander",
		color1 = Color(0,120,190)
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

local function RSFonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight, italic)
		surface.CreateFont(name, { font = face, size = math.max(12, math.floor(size * ScrH() / 1080)), weight = weight or 400, italic = italic, antialias = true, extended = true })
	end
	mk("FracRS_Kicker", 20, 400)
	mk("FracRS_Mode", 34, 400, true)
	mk("FracRS_YouAre", 24, 400, true)
	mk("FracRS_Role", 72, 500)
	mk("FracRS_Body", 26, 400)
	mk("FracRS_Small", 21, 400)
	mk("FracRS_Huge", 132, 700)
end
RSFonts()
hook.Add("OnScreenSizeChanged", "FracRoundStart_Fonts", RSFonts)

local function EaseOut(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end

-- soften the role colours so they sit with the black and white look
local function Soft(c, a)
	local g = (c.r + c.g + c.b) / 3
	return Color(Lerp(0.35, c.r, g) + 30, Lerp(0.35, c.g, g) + 30, Lerp(0.35, c.b, g) + 30, a)
end

-- text that fades up into place; `at` is when it starts (seconds after the round began)
local function Calm(text, font, x, y, col, at, t)
	local k = EaseOut((t - at) / 0.9)
	if k <= 0 then return end
	local c = Color(col.r, col.g, col.b, (col.a or 255) * k)
	draw.SimpleText(text, font, x + 1, y + 1 + (1 - k) * 10, Color(0, 0, 0, c.a * 0.6), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(text, font, x, y + (1 - k) * 10, c, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

local GLITCH_CHARS = { "#", "%", "/", "\\", "?", "&", "*", "Ø", "Ξ", "▓", "░", "█", "<", ">" }

-- chromatic aberration text: red / cyan copies pulled apart, sliced bands
-- shoved sideways, the odd character swapped out; `amt` 0..1 is how broken it is
local function Glitch(text, font, x, y, col, at, t, amt)
	local k = EaseOut((t - at) / 0.35)
	if k <= 0 then return end
	local a = (col.a or 255) * k
	local now = RealTime()
	-- big bursts every so often on top of the constant wobble
	local burst = (math.sin(now * 2.3 + at * 7) > 0.82) and 1 or 0
	local g = math.Clamp(amt * (0.35 + 0.65 * burst) + (1 - k) * 1.5, 0, 2)

	if g > 0.3 and math.random() < 0.25 * g then
		local chars = utf8 and string.ToTable(text) or {}
		local i = math.random(#chars)
		if chars[i] and chars[i] ~= " " then
			chars[i] = GLITCH_CHARS[math.random(#GLITCH_CHARS)]
			text = table.concat(chars)
		end
	end

	local u = ScrH() / 1080
	local split = (3 + 14 * g) * u
	local jx = (math.random() - 0.5) * 6 * g * u
	local jy = (math.random() - 0.5) * 3 * g * u

	draw.SimpleText(text, font, x - split + jx, y + jy, Color(255, 30, 50, a * 0.75), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(text, font, x + split + jx, y - jy, Color(30, 230, 255, a * 0.75), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	surface.SetFont(font)
	local tw, th = surface.GetTextSize(text)
	local top = y - th / 2
	local bands = math.floor(3 + g * 6)
	local bh = th / bands
	for b = 0, bands - 1 do
		local shove = (math.random() < 0.3 * g) and (math.random() - 0.5) * 60 * g * u or 0
		render.SetScissorRect(0, math.floor(top + b * bh), ScrW(), math.ceil(top + (b + 1) * bh), true)
		draw.SimpleText(text, font, x + shove + jx, y, Color(col.r, col.g, col.b, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	render.SetScissorRect(0, 0, 0, 0, false)

	-- a thin white tear across the text now and then
	if burst > 0 and math.random() < 0.5 then
		surface.SetDrawColor(255, 255, 255, a * 0.6)
		surface.DrawRect(x - tw * 0.6, top + math.random() * th, tw * 1.2, math.max(1, 2 * u))
	end
end

function MODE:HUDPaint()
	if not MODE.Type or not MODE.TypeObjectives[MODE.Type] then return end
	if lply:Team() == TEAM_SPECTATOR then return end
	if StartTime + 12 < CurTime() then return end

	fade = Lerp(FrameTime()*1, fade, math.Clamp(StartTime + 5 - CurTime(),-2,2))
	local fa = math.Clamp(fade, 0, 1)
	if fa <= 0 then return end
	local t = CurTime() - StartTime
	local fractured = MODE.Type == "fractured"
	local objs = MODE.TypeObjectives[MODE.Type]

	-- one function for both looks
	local Draw = fractured
		and function(text, font, x, y, col, at, amt) Glitch(text, font, x, y, col, at, t, amt or 0.6) end
		or function(text, font, x, y, col, at) Calm(text, font, x, y, col, at, t) end

	local white = Color(235, 235, 235, 255 * fa)
	local grey = Color(150, 150, 150, 255 * fa)

	local typeName = MODE.TypeNames[MODE.Type] or "Unknown"
	if fractured then
		-- the backdrop gets a little static so the text isn't alone in breaking
		for _ = 1, 6 do
			if math.random() < 0.4 then
				surface.SetDrawColor(255, 255, 255, math.random(4, 14) * fa)
				surface.DrawRect(0, math.random(0, sh), sw, math.random(1, 4))
			end
		end
		Draw("FRACTURED", "FracRS_Huge", sw * 0.5, sh * 0.16, Color(245, 245, 245, 255 * fa), 0.1, 1)
		Draw("HOMICIDE", "FracRS_Kicker", sw * 0.5, sh * 0.16 + ScreenScale(30), grey, 0.4, 0.5)
	else
		Draw("HOMICIDE", "FracRS_Kicker", sw * 0.5, sh * 0.1, grey, 0.1)
		if MODE.Type ~= "deception" then
			Draw(typeName, "FracRS_Mode", sw * 0.5, sh * 0.1 + ScreenScale(13), white, 0.35)
		end
	end

	local Rolename = ( lply.isTraitor and objs.traitor.name ) or ( lply.isGunner and objs.gunner.name ) or objs.innocent.name
	local roleCol = ( lply.isTraitor and objs.traitor.color1 ) or ( lply.isGunner and objs.gunner.color1 ) or objs.innocent.color1
	local ColorRole = fractured and Color(roleCol.r, roleCol.g, roleCol.b, 255 * fa) or Soft(roleCol, 255 * fa)

	Draw("you are", "FracRS_YouAre", sw * 0.5, sh * 0.5 - ScreenScale(24), grey, 0.8, 0.3)
	Draw(Rolename, "FracRS_Role", sw * 0.5, sh * 0.5, ColorRole, 1.0, 0.9)

	local cur_y = sh * 0.5 + ScreenScale(6)
	local at = 1.4
	local function Line(text, font, col, gap)
		cur_y = cur_y + ScreenScale(gap or 16)
		Draw(text, font, sw * 0.5, cur_y, col, at, 0.35)
		at = at + 0.15
	end

	if lply.SubRole and lply.SubRole ~= "" then
		Line((MODE.SubRoles[lply.SubRole] and MODE.SubRoles[lply.SubRole].Name) or lply.SubRole, "FracRS_Body", ColorRole, 20)
	end

	if not lply.MainTraitor and lply.isTraitor then
		Line("Assistant", "FracRS_Body", ColorRole)
	end

	if lply.isTraitor then
		if lply.MainTraitor then
			MODE.TraitorsLocal = MODE.TraitorsLocal or {}
			if #MODE.TraitorsLocal > 1 then
				Line("your accomplices", "FracRS_Small", grey, 20)
				for _, info in ipairs(MODE.TraitorsLocal) do
					Line(info[2], "FracRS_Body", Color(info[1].r, info[1].g, info[1].b, 255 * fa), 13)
				end
			end
		else
			Line("the secret words", "FracRS_Small", grey, 20)
			Line("\"" .. MODE.TraitorWord .. "\"", "FracRS_Body", white, 13)
			Line("\"" .. MODE.TraitorWordSecond .. "\"", "FracRS_Body", white, 13)
		end
	end

	local occupationName = hg.occs and hg.occs.DisplayName(lply)
	if occupationName then
		Line("Occupation: " .. occupationName, "FracRS_Small", grey, 20)
	end

	if handicap[lply:GetLocalVar("karma_sickness", 0)] then
		Line(handicap[lply:GetLocalVar("karma_sickness", 0)], "FracRS_Small", grey, 16)
	end

	local Objective = ( lply.isTraitor and objs.traitor.objective ) or ( lply.isGunner and objs.gunner.objective ) or objs.innocent.objective
	if lply.SubRole and lply.SubRole ~= "" and MODE.SubRoles[lply.SubRole] and MODE.SubRoles[lply.SubRole].Objective then
		Objective = MODE.SubRoles[lply.SubRole].Objective
	end
	if not lply.MainTraitor and lply.isTraitor then
		Objective = "You are equipped with nothing. Help other traitors win."
	end
	if not MODE.RoleEndedChosingState then
		Objective = "Round is starting..."
	end

	-- a short rule above the objective, drawn out from the middle
	local lk = EaseOut((t - 2.0) / 1.2)
	if lk > 0 then
		surface.SetDrawColor(255, 255, 255, 50 * fa)
		local lw = sw * 0.18 * lk
		surface.DrawRect(sw * 0.5 - lw, sh * 0.9 - ScreenScale(14), lw * 2, 1)
	end
	Draw(Objective, "FracRS_Body", sw * 0.5, sh * 0.9, Color(210, 210, 210, 255 * fa), 2.2, 0.25)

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
		traitor.isTraitor = true
	end

	for key = 1, net.ReadUInt(MODE.TraitorExpectedAmtBits) do
		local gunner = net.ReadEntity()
		gunners[key] = gunner
		gunner.isGunner = true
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
