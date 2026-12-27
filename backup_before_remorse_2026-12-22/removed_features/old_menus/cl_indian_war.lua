local MODE = MODE

if language and language.Add then
	language.Add("weapon_bugbait", "Poop")
	language.Add("weapon_bugbait_desc", "A warm handful of poop. Throw it at people.")
	language.Add("weapon_hg_bugbait", "Poop")
	language.Add("weapon_hg_bugbait_desc", "A warm handful of poop. Throw it at people.")
	language.Add("HL2_Bugbait", "Poop")
	language.Add("HL2_Bugbait_desc", "A warm handful of poop. Throw it at people.")
end

-- Fonts: a fat poster face for the title, a hand-painted-sign silly face for
-- the shouting (Comic Sans ships with Windows; others fall back to defaults)
local function IWFonts()
	local s = ScrH() / 1080
	local function mk(name, font, size, weight, italic)
		surface.CreateFont(name, { font = font, size = math.max(12, math.floor(size * s)), weight = weight, italic = italic, antialias = true, extended = true })
	end
	mk("ZB_IndianWarIntroTitle", "Impact", 190, 400)
	mk("ZB_IndianWarIntroPhrase", "Comic Sans MS", 64, 700, true)
	mk("ZB_IndianWarKicker", "Comic Sans MS", 28, 700)
	mk("ZB_IndianWarHudTitle", "Impact", 46, 400)
	mk("ZB_IndianWarHudPhrase", "Comic Sans MS", 22, 700, true)
	mk("ZB_IndianWarKills", "Impact", 58, 400)
	mk("ZB_IndianWarKillsLabel", "Comic Sans MS", 20, 700)
end
IWFonts()
hook.Add("OnScreenSizeChanged", "IndianWar_Fonts", IWFonts)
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
	if not IsValid(station) then
		StartIndianMusic()
	else
		-- already going since the intermission: keep it loud through the intro
		stationStart = CurTime()
	end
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
	-- the intro now starts during the intermission (state 0), so the music
	-- plays from there too; only the round end stops it
	if zb and zb.ROUND_STATE and zb.ROUND_STATE ~= 1 and zb.ROUND_STATE ~= 0 then
		StopIndianMusic()
		return
	end

	if not IsValid(station) then
		if not stationLoading and CurTime() >= stationRetryAt
			and (not zb or zb.ROUND_STATE == 1 or zb.ROUND_STATE == 0) then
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
	-- The gas wall, seen from both sides: from inside it's drawn inside-out
	-- (negative radius, like deathmatch) so you can see where it is.
	local lply = LocalPlayer()
	if not IsValid(lply) then return end
	local pulse = 0.85 + 0.15 * math.sin(CurTime() * 1.3)
	render.SetColorMaterial()
	if EyePos():Distance(ZonePos) > radius then
		render.DrawSphere(ZonePos, radius, 64, 64, Color(105, 170, 60, 70 * pulse))
		render.DrawSphere(ZonePos, radius * 1.01, 64, 64, Color(140, 190, 70, 30 * pulse))
	else
		render.DrawSphere(ZonePos, -radius, 64, 64, Color(105, 170, 60, 60 * pulse))
		render.DrawSphere(ZonePos, -radius * 0.99, 64, 64, Color(140, 190, 70, 25 * pulse))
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

-- ---------------------------------------------------------------------------
-- look: saffron, white and green, marigolds, bunting. Loud on purpose.
-- ---------------------------------------------------------------------------
local SAFFRON = Color(255, 140, 30)
local LEAF = Color(28, 120, 56)
local PINK = Color(236, 64, 140)
local CREAM = Color(255, 246, 224)
local INK = Color(40, 18, 8)

local function Poly(cx, cy, r, n, rot)
	local p = {}
	for i = 0, n - 1 do
		local a = rot + i / n * math.pi * 2
		p[#p + 1] = { x = cx + math.cos(a) * r, y = cy + math.sin(a) * r }
	end
	return p
end

-- a marigold: rings of petals around a dark centre
local function Marigold(cx, cy, r, rot, alpha)
	draw.NoTexture()
	for ring = 3, 1, -1 do
		local rr = r * ring / 3
		local col = ring == 3 and Color(230, 110, 10, alpha) or (ring == 2 and Color(255, 150, 25, alpha) or Color(255, 190, 40, alpha))
		surface.SetDrawColor(col)
		for k = 0, 9 do
			local a = rot * (ring % 2 == 0 and -1 or 1) + k / 10 * math.pi * 2 + ring
			surface.DrawPoly(Poly(cx + math.cos(a) * rr * 0.55, cy + math.sin(a) * rr * 0.55, rr * 0.42, 8, a))
		end
	end
	surface.SetDrawColor(120, 50, 10, alpha)
	surface.DrawPoly(Poly(cx, cy, r * 0.18, 12, 0))
end

-- a string of little flags across the top, swaying
local function Bunting(y, w, sway, alpha)
	local cols = { SAFFRON, CREAM, LEAF, PINK }
	local step = math.max(48, math.floor(w / 26))
	surface.SetDrawColor(60, 30, 10, alpha)
	for x = 0, w, 4 do
		surface.DrawRect(x, y + math.sin(x / w * math.pi) * 18 + math.sin(x * 0.01 + sway) * 2, 4, 2)
	end
	draw.NoTexture()
	local n = 0
	for x = step / 2, w, step do
		n = n + 1
		local yy = y + math.sin(x / w * math.pi) * 18 + math.sin(x * 0.01 + sway) * 2
		local c = cols[n % #cols + 1]
		local wob = math.sin(sway * 2 + n) * 5
		surface.SetDrawColor(c.r, c.g, c.b, alpha)
		surface.DrawPoly({ { x = x - step * 0.36, y = yy }, { x = x + step * 0.36, y = yy }, { x = x + wob, y = yy + step * 0.62 } })
	end
end

-- text with a fat drop shadow and a dark outline, wobbling
local function Loud(text, font, x, y, col, outline, shadow, rot)
	local m = Matrix()
	m:Translate(Vector(x, y, 0))
	m:Rotate(Angle(0, rot or 0, 0))
	surface.DisableClipping(true) cam.PushModelMatrix(m, true)
		draw.SimpleTextOutlined(text, font, shadow, shadow, Color(0, 0, 0, col.a * 0.55), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, outline, Color(0, 0, 0, col.a * 0.55))
		draw.SimpleTextOutlined(text, font, 0, 0, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, outline, Color(INK.r, INK.g, INK.b, col.a))
	cam.PopModelMatrix() surface.DisableClipping(false)
end

-- the intro field: saffron sky to green ground, sun rays turning
local function IntroField(w, h, a, now)
	surface.SetDrawColor(255, 150, 40, 255 * a)
	surface.DrawRect(0, 0, w, h)
	local bands = 48
	for i = 0, bands - 1 do
		local k = i / (bands - 1)
		local r = Lerp(k, 255, 22)
		local g = Lerp(k, 150, 110)
		local b = Lerp(k, 40, 50)
		surface.SetDrawColor(r, g, b, 255 * a)
		surface.DrawRect(0, math.floor(h * i / bands), w, math.ceil(h / bands) + 1)
	end
	draw.NoTexture()
	local cx, cy = w / 2, h * 0.42
	local R = math.max(w, h)
	for i = 0, 15 do
		local a0 = now * 0.15 + i / 16 * math.pi * 2
		surface.SetDrawColor(255, 240, 200, 22 * a)
		surface.DrawPoly({ { x = cx, y = cy }, { x = cx + math.cos(a0) * R, y = cy + math.sin(a0) * R }, { x = cx + math.cos(a0 + 0.13) * R, y = cy + math.sin(a0 + 0.13) * R } })
	end
end

-- the intro card: sunrise field, bunting, marigolds, the title slammed in
local function DrawIntro(w, h, age, a, now, bounce)
	IntroField(w, h, a, now)
	Bunting(h * 0.04, w, now * 1.6, 255 * a)
	local slam = math.Clamp(age / 0.35, 0, 1)
	local sc = 1 + (1 - slam) ^ 2 * 2.5
	Marigold(w * 0.16, h * 0.42, h * 0.1, now * 0.8, 255 * a)
	Marigold(w * 0.84, h * 0.42, h * 0.1, -now * 0.8, 255 * a)
	Marigold(w * 0.1, h * 0.8, h * 0.06, now * 1.2, 230 * a)
	Marigold(w * 0.9, h * 0.8, h * 0.06, -now * 1.2, 230 * a)

	local m = Matrix()
	m:Translate(Vector(w / 2, h * 0.42 - bounce, 0))
	m:Scale(Vector(sc, sc, 1))
	surface.DisableClipping(true) cam.PushModelMatrix(m, true)
		Loud("INDIAN WAR", "ZB_IndianWarIntroTitle", 0, 0, Color(255, 236, 120, 255 * a * slam), 4, 9, math.sin(now * 3) * 2.5)
	cam.PopModelMatrix() surface.DisableClipping(false)
	if age > 0.5 then
		local pa = math.Clamp((age - 0.5) / 0.3, 0, 1) * a
		Loud("keel dem all bradarrr!!", "ZB_IndianWarIntroPhrase", w / 2, h * 0.58, Color(255, 255, 255, 255 * pa), 3, 5, -3 + math.sin(now * 5) * 2)
	end
	if age > 1.1 then
		local ka = math.Clamp((age - 1.1) / 0.3, 0, 1) * a
		Loud("throw poop. win war. simple.", "ZB_IndianWarKicker", w / 2, h * 0.68, Color(INK.r, INK.g, INK.b, 230 * ka), 0, 0, 0)
	end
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
		-- The intro starts here already, so the intermission isn't an empty
		-- field; the real round start just carries it on.
		if zb.ROUND_STATE == 0 then
			local now = CurTime()
			self._iwPreStart = self._iwPreStart or now
			DrawIntro(w, h, now - self._iwPreStart, 1, now, math.abs(math.sin(now * 4.3)) * 4)
		else
			self._iwPreStart = nil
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
		local function HoldIntro() if self._iwPreStart then local n = CurTime() DrawIntro(w, h, n - self._iwPreStart, 1, n, 0) end end
		if zb and (zb.fade or 0) > 0.01 then
			self._introWaitUntil = nil
			HoldIntro()
			return
		end

		if introStart <= 0 then
			-- RoundInfo state 1 can arrive a frame before the intro event.
			self._introWaitUntil = self._introWaitUntil or (CurTime() + 1.5)
			if CurTime() < self._introWaitUntil then HoldIntro() return end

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
	if not introActive then self._iwPreStart = nil end

	local now = CurTime()
	if not introActive then DrawIndianZoneFog() end

	local energy = IndianMusicEnergy()
	local bounce = math.abs(math.sin(now * 4.3)) * (4 + energy * 8)

	if introActive then
		-- carry on from the intermission's intro instead of slamming it twice
		local from = introStart
		if self._iwPreStart and introStart - self._iwPreStart < 20 then from = math.min(introStart, self._iwPreStart) end
		DrawIntro(w, h, now - from, introAlpha, now, bounce)
		return
	end

	-- in the round: a little painted sign up top with your tally hanging off it
	local cx, sy = w / 2, h * 0.02
	surface.SetFont("ZB_IndianWarHudTitle")
	local tw, th = surface.GetTextSize("INDIAN WAR")
	local pw, ph = tw + h * 0.09, th + h * 0.018
	local px = cx - pw / 2
	draw.RoundedBox(10, px + 4, sy + 5, pw, ph, Color(0, 0, 0, 110))
	draw.RoundedBox(10, px, sy, pw, ph, SAFFRON)
	draw.RoundedBox(8, px + 4, sy + 4, pw - 8, ph - 8, Color(255, 176, 60))
	surface.SetDrawColor(LEAF)
	surface.DrawRect(px + 10, sy + ph - 10, pw - 20, 4)
	Marigold(px, sy + ph / 2, ph * 0.42, now * 0.9, 255)
	Marigold(px + pw, sy + ph / 2, ph * 0.42, -now * 0.9, 255)
	Loud("INDIAN WAR", "ZB_IndianWarHudTitle", cx, sy + ph / 2 - 2, Color(255, 250, 230), 2, 3, math.sin(now * 2.2) * 1.2)

	-- the tally: a pink tag on two strings, it jumps when you get one
	local lply = LocalPlayer()
	local kills = IsValid(lply) and lply:GetNWInt("IndianWarKills", 0) or 0
	if kills ~= (self._iwLastKills or 0) then self._iwLastKills, self._iwKillAt = kills, now end
	local pop = self._iwKillAt and math.max(0, 1 - (now - self._iwKillAt) / 0.5) or 0
	local tagY = sy + ph + h * 0.035 + math.sin(now * 2) * 2
	local tagW, tagH = h * 0.16, h * 0.085
	surface.SetDrawColor(60, 30, 10, 255)
	surface.DrawLine(cx - tagW * 0.3, sy + ph - 2, cx - tagW * 0.3, tagY)
	surface.DrawLine(cx + tagW * 0.3, sy + ph - 2, cx + tagW * 0.3, tagY)
	local m = Matrix()
	m:Translate(Vector(cx, tagY + tagH / 2, 0))
	m:Rotate(Angle(0, math.sin(now * 1.7) * 3, 0))
	m:Scale(Vector(1 + pop * 0.35, 1 + pop * 0.35, 1))
	surface.DisableClipping(true) cam.PushModelMatrix(m, true)
		draw.RoundedBox(8, -tagW / 2 + 3, -tagH / 2 + 4, tagW, tagH, Color(0, 0, 0, 110))
		draw.RoundedBox(8, -tagW / 2, -tagH / 2, tagW, tagH, PINK)
		draw.SimpleText("JEETS KILLED", "ZB_IndianWarKillsLabel", 0, -tagH * 0.27, CREAM, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		Loud(tostring(kills), "ZB_IndianWarKills", 0, tagH * 0.14, Color(255, 240, 120), 2, 3, 0)
	cam.PopModelMatrix() surface.DisableClipping(false)
	if pop > 0 then
		Loud("+1 !!", "ZB_IndianWarHudPhrase", cx + tagW * 0.75, tagY - pop * h * 0.03, Color(255, 255, 255, 255 * pop), 2, 2, 12)
	end
end
print("[indian_war] client v5 zone fog loaded")


