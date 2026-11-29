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

-- Green Indian War gas/fog overlay. It creeps in from all sides while the
-- player is inside the green zone and also ramps up while they are poisoned.
local function DrawIndianZoneFog()
	local lply = LocalPlayer()
	if not IsValid(lply) or not lply:Alive() then
		zoneFogAmount = math.Approach(zoneFogAmount, 0, FrameTime() * 1.5)
		zoneFogCreep = math.Approach(zoneFogCreep, 0, FrameTime() * 1.5)
		return
	end

	local nozone = GetConVar("deathmatch_nozone")
	if (nozone and nozone:GetBool()) or not ZonePos or not zonedistance then
		zoneFogAmount = math.Approach(zoneFogAmount, 0, FrameTime() * 1.5)
		zoneFogCreep = math.Approach(zoneFogCreep, 0, FrameTime() * 1.5)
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

	local target = 0
	if inside then
		local depth = 1 - math.Clamp(dist / radius, 0, 1)
		target = 0.42 + 0.58 * math.Clamp(depth * 3, 0, 1)
	end
	if poisoned then target = math.max(target, 0.9) end

	zoneFogAmount = math.Approach(zoneFogAmount, target,
		FrameTime() * (target > zoneFogAmount and 1.0 or 0.7))
	zoneFogCreep = math.Approach(zoneFogCreep, target > 0 and 1 or 0, FrameTime() * 0.45)
	if zoneFogAmount < 0.01 then return end

	local now = CurTime()
	local strength = zoneFogAmount * (0.94 + 0.06 * math.sin(now * 1.35))
	local w, h = ScrW(), ScrH()
	local edge = math.min(w, h)
	local creep = zoneFogCreep

	-- Green wash over the whole screen.
	surface.SetDrawColor(34, 86, 39, 65 * strength)
	surface.DrawRect(0, 0, w, h)

	-- Soft fog bands pressed against every edge.
	local bandColor = Color(58, 128, 56, 100 * strength)
	DrawZoneFogLayer(zoneFogMaterials[1], w * 0.5, -h * 0.04 + h * 0.08 * creep,
		w * 1.4, h * 0.6, 0, bandColor)
	DrawZoneFogLayer(zoneFogMaterials[2], w * 0.5, h * 1.04 - h * 0.08 * creep,
		w * 1.4, h * 0.6, 180, bandColor)
	DrawZoneFogLayer(zoneFogMaterials[3], -w * 0.04 + w * 0.08 * creep,
		h * 0.5, w * 0.6, h * 1.4, 90, bandColor)
	DrawZoneFogLayer(zoneFogMaterials[1], w * 1.04 - w * 0.08 * creep,
		h * 0.5, w * 0.6, h * 1.4, 270, bandColor)

	-- Large gas puffs creeping inward from all four sides.
	for i = 1, 26 do
		local material = zoneFogMaterials[(i - 1) % 3 + 1]
		local side = (i - 1) % 4
		local along = ZoneHash(i * 4.17)
		local size = edge * (0.34 + 0.28 * ZoneHash(i * 7.7)) * (0.85 + 0.15 * creep)
		local depth = edge * (0.02 + 0.10 * ZoneHash(i * 3.3)) * (0.28 + 0.9 * creep)
		local drift = math.sin(now * 0.28 + i * 1.9) * edge * 0.025
		local x, y

		if side == 0 then
			x = along * w + drift
			y = -size * 0.20 + depth
		elseif side == 1 then
			x = along * w - drift
			y = h + size * 0.20 - depth
		elseif side == 2 then
			x = -size * 0.20 + depth
			y = along * h + drift
		else
			x = w + size * 0.20 - depth
			y = along * h - drift
		end

		local rotation = ZoneHash(i * 9.3) * 360 + now * ((i % 2 == 0) and 0.8 or -0.6)
		local alpha = (18 + 20 * ZoneHash(i * 5.9)) * strength
		DrawZoneFogLayer(material, x, y, size, size, rotation, Color(52, 118, 50, alpha))
	end

	-- Softer green patches inside the screen so it reads as gas, not a border.
	for i = 1, 12 do
		local material = zoneFogMaterials[(i % 3) + 1]
		local size = edge * (0.10 + 0.12 * ZoneHash(i * 6.1))
		local x = ZoneHash(i * 1.91) * w + math.sin(now * 0.17 + i) * edge * 0.03
		local y = ZoneHash(i * 7.3) * h + math.cos(now * 0.14 + i * 1.4) * edge * 0.03
		local rotation = ZoneHash(i * 10.7) * 360 + now * 0.4
		local alpha = (5 + 9 * ZoneHash(i * 2.7)) * strength
		DrawZoneFogLayer(material, x, y, size, size, rotation, Color(60, 132, 55, alpha))
	end

	-- Green dust/spores drifting upward through the fog.
	for i = 1, 90 do
		local x = (ZoneHash(i * 2.71) * w + now * (2 + ZoneHash(i * 6.3) * 5)) % w
		local y = (ZoneHash(i * 8.13) * h - now * (4 + ZoneHash(i * 9.7) * 7)) % h
		if y < 0 then y = y + h end
		local alpha = (6 + 14 * ZoneHash(i * 4.9)) * strength
		local size = 1 + ((i % 3 == 0) and 1 or 0)
		surface.SetDrawColor(118, 190, 94, alpha)
		surface.DrawRect(x, y, size, size)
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

	-- Smooth translucent poison-gas volume. The old code used the deathmatch
	-- zone material (which looked blue) plus a wireframe sphere (which read as
	-- a grid of squares); neither belongs in Indian War. Draw both faces so
	-- the boundary is visible from outside and resembles gas from inside.
	-- Alphas are deliberately stronger than the old 14/26: at those values
	-- the zone was effectively invisible on a bright map.
	render.SetColorMaterial()
	render.DrawSphere(ZonePos, radius, 64, 64, Color(132, 168, 76, 42))
	render.DrawSphere(ZonePos, -radius, 64, 64, Color(132, 168, 76, 76))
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


