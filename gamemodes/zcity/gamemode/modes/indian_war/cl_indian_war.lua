local MODE = MODE

if language and language.Add then
	language.Add("weapon_bugbait", "Poop")
	language.Add("weapon_bugbait_desc", "A warm handful of poop. Throw it at people.")
	language.Add("weapon_hg_bugbait", "Poop")
	language.Add("weapon_hg_bugbait_desc", "A warm handful of poop. Throw it at people.")
	language.Add("HL2_Bugbait", "Poop")
	language.Add("HL2_Bugbait_desc", "A warm handful of poop. Throw it at people.")
end

surface.CreateFont("ZB_IndianWarIntroTitle", {
	font = "Bahnschrift",
	size = ScreenScale(60),
	weight = 500,
	antialias = true
})

surface.CreateFont("ZB_IndianWarIntroPhrase", {
	font = "Bahnschrift",
	size = ScreenScale(30),
	weight = 500,
	antialias = true
})

surface.CreateFont("ZB_IndianWarKills", {
	font = "Bahnschrift",
	size = ScreenScale(23),
	weight = 500,
	antialias = true
})

-- Rename both possible bugbait classes on the client too, so the weapon
-- selector and pickup prompt show "Poop" instead of the HL2 name.
local function RenamePoop()
	for _, class in ipairs({ "weapon_bugbait", "weapon_hg_bugbait" }) do
		local wep = weapons.GetStored(class)
		if wep then
			wep.PrintName = "Poop"
			wep.Instructions = "A warm handful of poop. Throw it at people."
			wep.Category = "Weapons - Other"
			wep.AutoSwitchTo = false
			wep.AutoSwitchFrom = false
			wep.Weight = 0
		end
	end
end
RenamePoop()
timer.Simple(0, RenamePoop)

local zoneFogMaterials = {}
for i = 1, 3 do
	zoneFogMaterials[i] = CreateMaterial("hg_indian_zone_fog_" .. i, "UnlitGeneric", {
		["$basetexture"] = "effects/fake_fog0" .. i,
		["$translucent"] = 1,
		["$vertexcolor"] = 1,
		["$vertexalpha"] = 1,
		["$nocull"] = 1,
	})
end

-- Soft edge vignette used by the gas overlay. The stock gradient textures
-- fade to transparent across their width, so they read as haze instead of the
-- hard rectangular fog bands the old edge layers produced.
local zoneVignette = {
	l = Material("vgui/gradient-l"),
	r = Material("vgui/gradient-r"),
	u = Material("vgui/gradient-u"),
	d = Material("vgui/gradient-d"),
}

local zoneFogAmount = 0
local zoneFogCreep = 0

local function ZoneHash(n)
	return math.abs(math.sin(n * 12.9898) * 43758.5453) % 1
end

local function DrawZoneFogLayer(material, x, y, w, h, rotation, color)
	if not material then return end
	surface.SetMaterial(material)
	surface.SetDrawColor(color)
	surface.DrawTexturedRectRotated(x, y, w, h, rotation)
end

-- Green Indian War zone overlay. It should only be visible while the player is
-- actually inside the zone; the old code also forced it on whenever the player
-- was poisoned outside the zone, which made it look permanent.
local function DrawIndianZoneFog()
	local lply = LocalPlayer()
	local function fadeOut()
		zoneFogAmount = math.Approach(zoneFogAmount, 0, FrameTime() * 2.2)
		zoneFogCreep = math.Approach(zoneFogCreep, 0, FrameTime() * 2.2)
	end

	if not IsValid(lply) or not lply:Alive() then fadeOut() return end

	local nozone = GetConVar("deathmatch_nozone")
	if (nozone and nozone:GetBool()) or not ZonePos or not zonedistance then
		fadeOut()
		return
	end

	local radius
	if MODE.GetZoneRadius then
		local ok, value = pcall(MODE.GetZoneRadius, MODE)
		if ok then radius = value end
	end
	if not radius or radius ~= radius or radius <= 0 or radius > 10000000 then
		radius = (zonedistance or 0) + 2048
	end
	radius = math.max(radius, 1)

	local dist = lply:GetPos():Distance(ZonePos)
	local inside = dist <= radius
	local vomiting = 0
	if lply.GetNetVar then
		vomiting = tonumber(lply:GetNetVar("vomiting", 0)) or 0
	elseif lply.GetNWFloat then
		vomiting = lply:GetNWFloat("vomiting", 0) or 0
	end
	local poisoned = vomiting > CurTime()

	-- Only haze the band near the zone wall, not the entire interior. A huge
	-- starting zone used to put green fog over the whole map; now the centre
	-- stays clear and the gas reads as a boundary you approach.
	local target = 0
	if inside then
		local edgeDist = radius - dist
		local band = math.max(radius * 0.30, 260)
		local proximity = 1 - math.Clamp(edgeDist / band, 0, 1)
		target = 0.52 * proximity
		if poisoned then target = math.max(target, 0.52) end
	end

	zoneFogAmount = math.Approach(zoneFogAmount, target,
		FrameTime() * (target > zoneFogAmount and 1.6 or 1.2))
	zoneFogCreep = math.Approach(zoneFogCreep, target > 0 and 1 or 0, FrameTime() * 0.9)
	if zoneFogAmount < 0.01 then return end

	local now = CurTime()
	local strength = zoneFogAmount * (0.92 + 0.08 * math.sin(now * 0.85))
	local w, h = ScrW(), ScrH()
	local edge = math.min(w, h)
	local creep = zoneFogCreep

	-- Keep the full-screen tint very light; the vignette does the work.
	surface.SetDrawColor(24, 66, 32, 20 * strength)
	surface.DrawRect(0, 0, w, h)

	-- Soft green haze creeping in from the edges.
	local ew = math.max(w * (0.16 + 0.10 * strength), 1)
	local eh = math.max(h * (0.14 + 0.08 * strength), 1)
	local vignetteAlpha = 60 * strength
	surface.SetDrawColor(52, 120, 48, vignetteAlpha)
	surface.SetMaterial(zoneVignette.l)
	surface.DrawTexturedRect(0, 0, ew, h)
	surface.SetMaterial(zoneVignette.r)
	surface.DrawTexturedRect(w - ew, 0, ew, h)
	surface.SetMaterial(zoneVignette.u)
	surface.DrawTexturedRect(0, 0, w, eh)
	surface.SetMaterial(zoneVignette.d)
	surface.DrawTexturedRect(0, h - eh, w, eh)

	-- A handful of large, slow clouds instead of a border of hard fog bands.
	for i = 1, 12 do
		local material = zoneFogMaterials[(i - 1) % 3 + 1]
		local size = edge * (0.26 + 0.22 * ZoneHash(i * 7.7)) * (0.9 + 0.1 * creep)
		local x = ZoneHash(i * 1.91) * w + math.sin(now * 0.08 + i * 1.7) * edge * 0.04
		local y = ZoneHash(i * 7.3) * h + math.cos(now * 0.07 + i * 1.3) * edge * 0.035
		local rotation = ZoneHash(i * 9.3) * 360 + now * ((i % 2 == 0) and 0.12 or -0.09)
		local alpha = (6 + 10 * ZoneHash(i * 5.9)) * strength
		DrawZoneFogLayer(material, x, y, size, size, rotation, Color(58, 128, 54, alpha))
	end

	-- Sparse drifting spores, not a dense dust sheet.
	for i = 1, 28 do
		local x = (ZoneHash(i * 2.71) * w + now * (1.5 + ZoneHash(i * 6.3) * 2.5)) % w
		local y = (ZoneHash(i * 8.13) * h - now * (2.5 + ZoneHash(i * 9.7) * 3.5)) % h
		if y < 0 then y = y + h end
		local alpha = (3 + 7 * ZoneHash(i * 4.9)) * strength
		surface.SetDrawColor(110, 175, 88, alpha)
		surface.DrawRect(x, y, 1, 1)
	end
end

local station
local stationStart = 0
local stationLoading = false
local stationRetryAt = 0
local stationToken = 0
local indianIntroStart = 0

local function StopIndianMusic()
	stationToken = stationToken + 1
	if IsValid(station) then
		station:Stop()
	end
	station = nil
	stationLoading = false
end

local INDIAN_MUSIC_PATH = "sound/indianwar/indian_war.mp3"

local function StartIndianMusic(keepStart)
	if stationLoading then return end
	if not keepStart then
		stationStart = CurTime()
	end

	if IsValid(station) then
		station:Stop()
	end
	station = nil
	stationLoading = true
	stationToken = stationToken + 1
	local token = stationToken

	local ok = pcall(sound.PlayFile, INDIAN_MUSIC_PATH, "noblock", function(ch, err)
		if token ~= stationToken then
			-- A stop/newer start happened while this file was loading.
			if IsValid(ch) then ch:Stop() end
			return
		end

		stationLoading = false
		if not ch or err then
			-- The file may still be downloading from the workshop/addon. Retry
			-- shortly instead of leaving the round silent.
			stationRetryAt = CurTime() + 2
			return
		end

		station = ch
		stationRetryAt = 0
		ch:SetVolume(1)
		ch:EnableLooping(true)
		ch:Play()
		ch:EnableLooping(true)
	end)

	if not ok and token == stationToken then
		stationLoading = false
		stationRetryAt = CurTime() + 2
	end
end

net.Receive("HG_IndianWarStart", function()
	indianIntroStart = CurTime()
	MODE._introWaitUntil = nil
	zoneFogAmount = 0
	zoneFogCreep = 0
	-- The round transition fades the screen to black. The green intro is
	-- meant to replace that fade, so clear it as soon as the intro begins.
	if zb then zb.fade = 0 end
	if not IsValid(station) then StartIndianMusic() end
end)

-- If this client missed the dm_start broadcast (joined late, loaded slowly or
-- got the round message before the mode receiver was ready), ask the server
-- for the zone instead of sitting inside an invisible boundary forever.
local nextZoneRequest = 0
hook.Add("Think", "HG_IndianWarZoneRequest", function()
	if not CurrentRound or not CurrentRound() or CurrentRound().name ~= "indian_war" then return end
	if ZonePos and zonedistance then return end
	if CurTime() < nextZoneRequest then return end
	nextZoneRequest = CurTime() + 2
	net.Start("HG_IndianWarRequestZone")
	net.SendToServer()
end)


hook.Add("Think", "HG_IndianWarMusic", function()
	if not CurrentRound or not CurrentRound() or CurrentRound().name ~= "indian_war" then
		StopIndianMusic()
		return
	end
	if zb and zb.ROUND_STATE and zb.ROUND_STATE ~= 1 then
		StopIndianMusic()
		return
	end

	if not IsValid(station) then
		if not stationLoading and CurTime() >= stationRetryAt
			and (not zb or zb.ROUND_STATE == 1) then
			StartIndianMusic()
		end
		return
	end

	-- Explicitly restart at the end. EnableLooping() is honoured by some
	-- channels and ignored by others (especially when the file finished
	-- before the looping flag was applied), so do not rely on it alone.
	local state = station.GetState and station:GetState() or GMOD_CHANNEL_PLAYING
	local length = station.GetLength and (station:GetLength() or 0) or 0
	local time = station.GetTime and (station:GetTime() or 0) or 0
	if state ~= GMOD_CHANNEL_PLAYING or (length > 0 and time >= length - 0.08) then
		StartIndianMusic(true)
		return
	end

	local elapsed = CurTime() - stationStart
	local volume
	if elapsed < 7 then
		volume = 1
	else
		volume = math.max(0.12, 1 - (elapsed - 7) * 0.35)
	end
	station:SetVolume(volume)
end)

hook.Add("PlayerSpawn", "HG_IndianWarSpawn", function(ply)
	if not CurrentRound or not CurrentRound() or CurrentRound().name ~= "indian_war" then return end
	if ply == LocalPlayer() then
		zoneFogAmount = 0
		zoneFogCreep = 0
	end
	if IsValid(ply.FakeRagdoll) then
		-- fresh round spawn
	end
end)

hook.Add("RoundInfoCalled", "HG_IndianWarRound", function(rnd)
	-- RoundInfoCalled fires before zb.CROUND is updated. Use the argument so
	-- switching away from Indian War stops the track immediately; starting is
	-- handled by HG_IndianWarStart and the late-join Think path.
	if rnd ~= "indian_war" then
		StopIndianMusic()
		indianIntroStart = 0
		MODE._introWaitUntil = nil
		return
	end

	-- Starting a fresh Indian War round: clear the old intro timestamp so the
	-- normal header cannot paint over the black intermission before the green
	-- intro starts. A mid-round RoundInfo (late join) keeps the current state.
	if zb and zb.ROUND_STATE ~= 1 then
		indianIntroStart = 0
		MODE._introWaitUntil = nil
	end
end)

function MODE:PostDrawTranslucentRenderables(bDepth, bSkybox, isDraw3DSkybox)
	if bSkybox or isDraw3DSkybox then return end
	local nozone = GetConVar("deathmatch_nozone")
	if nozone and nozone:GetBool() then return end
	if not ZonePos or not zonedistance then return end

	local ok, radius = pcall(MODE.GetZoneRadius, MODE)
	if not ok or not radius or radius ~= radius or radius <= 0 or radius > 10000000 then
		-- Never fall back to a zero radius: a one-player zone has
		-- zonedistance 0 and would otherwise be completely invisible.
		radius = (zonedistance or 0) + 2048
	end
	if not radius or radius <= 0 then return end

	-- Only draw the boundary from outside. When the camera is inside the zone,
	-- any sphere shell can end up tinting the whole viewport; the HUD haze
	-- already handles the inside cue. Two close shells soften the edge.
	local lply = LocalPlayer()
	if IsValid(lply) and lply:GetPos():Distance(ZonePos) > radius then
		render.SetColorMaterial()
		render.DrawSphere(ZonePos, radius, 64, 64, Color(120, 166, 82, 26))
		render.DrawSphere(ZonePos, radius * 1.01, 64, 64, Color(120, 166, 82, 12))
	end
end

local function IndianMusicEnergy()
	if not IsValid(station) then return 0.25 end
	local level = 0
	if station.GetLevel then
		local ok, l, r = pcall(station.GetLevel, station)
		if ok then
			level = math.Clamp((tonumber(l) or 0) + (tonumber(r) or 0), 0, 1)
		end
	end
	local t = station:GetTime() or 0
	local beat = 0.5 + 0.5 * math.cos((t * 2.15) * math.pi * 2)
	return math.max(level, beat)
end

-- The inherited deathmatch screenspace effect paints a full black rect over
-- the round intro. Indian War handles its fade in HUDPaint so the round text
-- stays above the green intro field.
function MODE:RenderScreenspaceEffects()
end

function MODE:HUDPaint()
	local w, h = ScrW(), ScrH()

	-- Never paint the mode header over the intermission/black screen. The
	-- round-state check keeps "INDIAN WAR" from lingering after the round.
	if zb and zb.ROUND_STATE and zb.ROUND_STATE ~= 1 then
		self._introWaitUntil = nil
		-- The round system fades to black during intermission. If Indian War
		-- is the next round, replace that black screen with the same green
		-- field the intro uses, so there is no dead black pre-intro frame.
		if zb.ROUND_STATE == 0 then
			surface.SetDrawColor(22, 78, 40, 255)
			surface.DrawRect(0, 0, w, h)
		end
		return
	end
	local introDuration = MODE.DefaultRoundStartTime or 6
	local fadeDuration = MODE.FadeScreenTime or 1.5

	-- Use the actual Indian War RoundStart network event. Do not fall back to
	-- zb.ROUND_BEGIN: during the intermission it is still five seconds in the
	-- future, which made the black screen start early and last far too long.
	local introStart = indianIntroStart or 0
	local introRemaining = introStart > 0 and (introStart + introDuration - CurTime()) or 0

	if introRemaining <= 0 then
		-- Never draw the normal in-round header over the round-transition
		-- black fade. Wait for HG_IndianWarStart to replace it with green.
		if zb and (zb.fade or 0) > 0.01 then
			self._introWaitUntil = nil
			return
		end

		if introStart <= 0 then
			-- RoundInfo state 1 can arrive a frame before the intro event.
			self._introWaitUntil = self._introWaitUntil or (CurTime() + 1.5)
			if CurTime() < self._introWaitUntil then return end

			-- Late join or missed event: keep the persistent kill HUD, but
			-- never replay the intro for someone who joined mid-round.
			introStart = CurTime() - introDuration
			indianIntroStart = introStart
		end
	end
	self._introWaitUntil = nil
	introRemaining = introStart > 0 and (introStart + introDuration - CurTime()) or 0
	local introActive = introRemaining > 0
	local introAlpha = math.Clamp(introRemaining / fadeDuration, 0, 1)

	if introActive then
		-- Green Indian War intro field. The old green gas puffs and black
		-- blackout are gone; the text sits directly on this field.
		surface.SetDrawColor(22, 78, 40, 255 * introAlpha)
		surface.DrawRect(0, 0, w, h)
	else
		DrawIndianZoneFog()
	end

	local energy = IndianMusicEnergy()
	local vibration = 1.3 + energy * 3.2
	local ox = math.sin(CurTime() * 37) * vibration
	local oy = math.cos(CurTime() * 31) * vibration * 0.65

	local titleFont = introActive and "ZB_IndianWarIntroTitle" or "ZB_HomicideMediumLarge"
	local phraseFont = introActive and "ZB_IndianWarIntroPhrase" or "ZB_HomicideMedium"
	local titleY = introActive and (h * 0.40) or (h * 0.075)
	local phraseY = introActive and (h * 0.52) or (h * 0.125)
	local killY = h * 0.17

	local titleColor = Color(
		math.Clamp(230 + energy * 25, 0, 255),
		math.Clamp(175 + energy * 40, 0, 255),
		math.Clamp(65 + energy * 30, 0, 255),
		255
	)
	local phraseColor = Color(
		math.Clamp(235 + energy * 20, 0, 255),
		math.Clamp(210 + energy * 25, 0, 255),
		math.Clamp(120 + energy * 25, 0, 255),
		255
	)

	draw.SimpleTextOutlined("INDIAN WAR", titleFont,
		w / 2 + ox, titleY + oy, titleColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER,
		2 + energy * 2.5, Color(20, 45, 24, 220))
	draw.SimpleTextOutlined("keel dem all bradarrr!!", phraseFont,
		w / 2 - ox * 0.6, phraseY + oy * 0.8, phraseColor,
		TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1 + energy * 1.5,
		Color(20, 45, 24, 220))

	if not introActive then
		local lply = LocalPlayer()
		local kills = IsValid(lply) and lply:GetNWInt("IndianWarKills", 0) or 0
		draw.SimpleTextOutlined("Jeets killed " .. tostring(kills), "ZB_IndianWarKills",
			w / 2, killY + oy * 0.5, phraseColor,
			TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1 + energy,
			Color(20, 45, 24, 220))
	end
end

print("[indian_war] client v5 zone fog loaded")


