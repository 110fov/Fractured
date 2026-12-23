-- Homicide round end screen (replaces the old player list).
--
--   left   : YOUR STATS card, big, with the MVP card tucked over its corner
--            (if you're the MVP you're on both, on purpose)
--   right  : how the round went - the traitor, who killed them, duration,
--            casualties, and your karma / damage
--   below  : everyone's cards in a stack; scroll (or click the side cards)
--            to flip through them
--   corner : CONTINUE IN 20..
hg = hg or {}

local function U(n) return math.floor(n * ScrH() / 1080) end
local function Ease(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end
local function EaseBack(x)
	x = math.Clamp(x, 0, 1)
	local c1 = 1.3
	return 1 + (c1 + 1) * (x - 1) ^ 3 + c1 * (x - 1) ^ 2
end

local SND = {
	shuffle = "fractured/cards/card_shuffle.wav",
	deal = "fractured/cards/card_deal_pcm.wav",
	flip = "fractured/cards/card_flip.wav",
	select = "fractured/cards/card_select_pcm.wav",
}

local function REFonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight, italic)
		surface.CreateFont(name, { font = face, size = math.max(10, math.floor(size * ScrH() / 1080)), weight = weight or 400, italic = italic, antialias = true, extended = true })
	end
	mk("FracRE_Line", 44, 600)
	-- summary on the right
	mk("FracRE_Head", 62, 500, true)
	mk("FracRE_Watermark", 200, 800, true) -- drawn scaled up; bigger sizes lose wide glyphs
	mk("FracRE_Corner", 15, 400)
	mk("FracRE_HeadS", 46, 500, true)
	mk("FracRE_StatL", 22, 400)
	mk("FracRE_StatV", 54, 500)
	-- the enlarged card's details
	mk("FracRE_Z_Label", 15, 600)
	mk("FracRE_Z_Value", 30, 500)
	mk("FracRE_Continue", 46, 600)
	mk("FracRE_Hint", 15, 400)
	-- big card (your stats)
	mk("FracRE_L_Name", 46, 600)
	mk("FracRE_L_Nick", 24, 400, true)
	mk("FracRE_L_Text", 26, 400)
	mk("FracRE_L_Tag", 22, 600)
	mk("FracRE_L_Label", 16, 600)
	mk("FracRE_L_Stamp", 34, 800)
	-- normal cards
	mk("FracRE_M_Name", 26, 600)
	mk("FracRE_M_Nick", 15, 400, true)
	mk("FracRE_M_Text", 16, 400)
	mk("FracRE_M_Tag", 14, 600)
	mk("FracRE_M_Label", 11, 600)
	mk("FracRE_M_Stamp", 19, 800)
	-- polaroids: the name written on the white strip
	mk("FracRE_L_Hand", 50, 400, true)
	mk("FracRE_M_Hand", 29, 400, true)
	-- marker on the polaroid strip (Segoe Script ships with Windows; falls back to the serif)
	local function script(name, size)
		surface.CreateFont(name, { font = system.IsWindows() and "Segoe Script" or face, size = math.max(10, math.floor(size * ScrH() / 1080)), weight = 600, italic = not system.IsWindows(), antialias = true, extended = true })
	end
	script("FracRE_L_Script", 46)
	script("FracRE_M_Script", 26)
	script("FracRE_L_ScriptS", 22)
	script("FracRE_M_ScriptS", 14)
	-- the card style's big numbers
	mk("FracRE_L_CardNum", 44, 700)
	mk("FracRE_M_CardNum", 24, 700)
end
REFonts()
hook.Add("OnScreenSizeChanged", "FracRoundEnd_Fonts", REFonts)

---------------------------------------------------------------------------
-- stats from sv_roundend.lua
---------------------------------------------------------------------------
local RE = hg.FracRoundEndData or {}
hg.FracRoundEndData = RE

net.Receive("frac_roundend", function()
	RE.modeName = net.ReadString()
	RE.isHmcd = net.ReadBool()
	RE.endTime = net.ReadFloat()
	RE.duration = net.ReadFloat()
	RE.casualties = net.ReadUInt(8)
	RE.mvp = nil
	local mvpIndex = net.ReadUInt(8)
	RE.byPly = {}
	RE.list = {}
	for i = 1, net.ReadUInt(8) do
		local s = {
			ply = net.ReadEntity(),
			kills = net.ReadUInt(8),
			shots = net.ReadUInt(16),
			hits = net.ReadUInt(16),
			favName = net.ReadString(),
			favClass = net.ReadString(),
			alive = net.ReadBool(),
			killedBy = net.ReadString(),
			suicide = net.ReadBool(),
			traitor = net.ReadBool(),
			gunner = net.ReadBool(),
			dealt = net.ReadUInt(16),
			taken = net.ReadUInt(16),
			karma = net.ReadFloat(),
		}
		RE.list[i] = s
		if IsValid(s.ply) then
			RE.byPly[s.ply] = s
			s.name = (s.ply.GetPlayerName and s.ply:GetPlayerName()) or ""
			if s.name == "" then s.name = s.ply:Nick() end
			s.nick = s.ply:Nick()
		end
		if i == mvpIndex then RE.mvp = s end
	end
	RE.time = CurTime()
	if IsValid(hg.FracRoundEndPanel) and not hg.FracRoundEndPanel.Closing then
		if hg.FracRoundEndPanel.OnStats then hg.FracRoundEndPanel:OnStats() end
	elseif not RE.isHmcd and hg.OpenRoundEndScreen then
		-- Homicide opens it itself (with the traitors); every other mode opens here
		hg.OpenRoundEndScreen({}, {})
	end
end)

local function Fresh() return RE.list and (CurTime() - (RE.time or 0)) < 60 end
local function StatsOf(ply) return Fresh() and RE.byPly and RE.byPly[ply] or nil end

-- Brawl and Gun Game rank everyone, so their round end shows a leaderboard
local function BoardMode()
	local m = string.lower(RE.modeName or "")
	if m == "brawl" then return "brawl" end
	if m == "gun game" or m == "gungame" then return "gungame" end
end
local function Board()
	local B = RE.board
	if B and CurTime() - (B.time or 0) < 60 then return B end
end
function hg.FracRoundEndBoard(mode, winner, rows)
	RE.board = { mode = mode, winner = winner, rows = rows or {}, time = CurTime() }
	local p = hg.FracRoundEndPanel
	if IsValid(p) and not p.Closing and p.OnBoard then p:OnBoard() end
end

local function NameOf(ply)
	if not IsValid(ply) then return "Unknown" end
	local n = ply.GetPlayerName and ply:GetPlayerName() or ""
	return n ~= "" and n or ply:Nick()
end

---------------------------------------------------------------------------
-- portraits: the character rendered once into a texture so it can be drawn
-- inside tilted / flipping / scaled cards
---------------------------------------------------------------------------
local PORTRAIT_W, PORTRAIT_H = 512, 512 -- square, same as the avatars
local portraitMats = {}

local function RenderPortrait(slot, ply)
	if not IsValid(ply) then return end
	local rtName = "frac_re_portrait3_" .. slot
	local rt = GetRenderTarget(rtName, PORTRAIT_W, PORTRAIT_H)
	if not portraitMats[slot] then
		portraitMats[slot] = CreateMaterial(rtName .. "_mat", "UnlitGeneric", { ["$basetexture"] = rt:GetName(), ["$vertexcolor"] = 1 })
	end

	local mdl = ply:GetModel()
	if not mdl or not util.IsValidModel(mdl) then mdl = "models/player/group01/male_01.mdl" end
	local ent = ClientsideModel(mdl, RENDERGROUP_OPAQUE)
	if not IsValid(ent) then return end
	ent:SetNoDraw(true)
	ent:SetPos(vector_origin)
	ent:SetAngles(angle_zero)
	ent:SetSkin(ply:GetSkin())
	for i = 0, ply:GetNumBodyGroups() - 1 do ent:SetBodygroup(i, ply:GetBodygroup(i)) end
	for i = 0, 31 do
		local m = ply:GetSubMaterial(i)
		if m and m ~= "" then ent:SetSubMaterial(i, m) end
	end
	local col = ply.GetPlayerColor and ply:GetPlayerColor() or Vector(1, 1, 1)
	ent.GetPlayerColor = function() return col end
	local seq = ent:LookupSequence("idle_all_01")
	if seq and seq >= 0 then ent:ResetSequence(seq) end
	ent:SetCycle(0)
	ent:SetupBones()

	-- head and shoulders, from slightly above like a snapshot
	local head = Vector(0, 0, 64)
	local bone = ent:LookupBone("ValveBiped.Bip01_Head1")
	if bone then
		local m = ent:GetBoneMatrix(bone)
		local p = m and m:GetTranslation()
		if p and p:LengthSqr() > 1 then head = p end
	end
	local look = head + Vector(0, 0, -6)
	local camPos = look + Vector(52, 14, 10)
	local camAng = (look - camPos):Angle()

	render.PushRenderTarget(rt)
		render.Clear(28, 28, 30, 255, true, true)
		cam.Start3D(camPos, camAng, 34, 0, 0, PORTRAIT_W, PORTRAIT_H)
			render.SuppressEngineLighting(true)
			render.SetLightingOrigin(head)
			render.ResetModelLighting(0.2, 0.2, 0.22)
			render.SetModelLighting(BOX_FRONT, 0.95, 0.95, 0.95)
			render.SetModelLighting(BOX_TOP, 1, 1, 1)
			render.SetModelLighting(BOX_LEFT, 0.3, 0.3, 0.32)
			ent:DrawModel()
			-- hats, glasses, masks from their appearance
			local acc = ply.GetNetVar and ply:GetNetVar("Accessories")
			if acc and hg.Accessories and DrawAccesories then
				if not istable(acc) then acc = { acc } end
				ent.PredictedAccessories = acc
				for _, key in ipairs(acc) do
					local data = hg.Accessories[key]
					if data then pcall(DrawAccesories, ent, ent, key, data, false, true) end
				end
			end
			render.SuppressEngineLighting(false)
		cam.End3D()
	render.PopRenderTarget()
	ent:Remove()
	return portraitMats[slot]
end

-- the enlarged card's picture: their whole Z-City look (model, clothes,
-- bodygroups, colour, accessories) from the waist up, square on, head and
-- eyes turned to the camera
local fullMats = {}
surface.CreateFont("FracRE_Chart", { font = "Georgia", size = 20, weight = 600, antialias = true })

-- the wall behind an appearance shot: a booking-room height chart, lit round
-- the head and falling off into the dark at the edges
local function Circle(cx, cy, r, seg)
	local p = {}
	for k = 0, seg - 1 do
		local a = k / seg * math.pi * 2
		p[#p + 1] = { x = cx + math.cos(a) * r, y = cy + math.sin(a) * r }
	end
	surface.DrawPoly(p)
end
local function MugWall(zMid)
	local W, H = PORTRAIT_W, PORTRAIT_H
	draw.NoTexture()
	surface.SetDrawColor(34, 34, 36, 255)
	surface.DrawRect(0, 0, W, H)
	for r = 16, 1, -1 do
		surface.SetDrawColor(255, 255, 255, 4)
		Circle(W * 0.5, H * 0.36, W * 0.05 * r, 48)
	end
	-- the wall is behind the subject, so its inches run a little finer
	local span = 52
	local function Y(z) return H * (0.5 - (z - zMid) / span) end
	surface.SetFont("FracRE_Chart")
	for z = math.floor((zMid - span) / 2) * 2, zMid + span, 2 do
		local y = math.floor(Y(z))
		if y >= -4 and y <= H + 4 then
			local foot = z % 12 == 0
			local half = z % 6 == 0
			surface.SetDrawColor(220, 220, 220, foot and 70 or (half and 42 or 20))
			surface.DrawRect(0, y, W, foot and 2 or 1)
			if half then
				local label = string.format("%d'%d\"", math.floor(z / 12), z % 12)
				local tw, th = surface.GetTextSize(label)
				surface.SetTextColor(225, 225, 225, foot and 120 or 70)
				surface.SetTextPos(10, y - th - 1)
				surface.DrawText(label)
				surface.SetTextPos(W - tw - 10, y - th - 1)
				surface.DrawText(label)
			end
		end
	end
end
local function MugVignette()
	local W, H = PORTRAIT_W, PORTRAIT_H
	for i = 0, 23 do
		surface.SetDrawColor(0, 0, 0, 13 * (1 - i / 24))
		surface.DrawOutlinedRect(i * 3, i * 3, W - i * 6, H - i * 6, 3)
	end
	for i = 0, 15 do
		surface.SetDrawColor(0, 0, 0, i * 5)
		surface.DrawRect(0, H * 0.7 + i * H * 0.02, W, math.ceil(H * 0.02))
	end
end

local function RenderFull(slot, ply)
	if not IsValid(ply) then return end
	local rtName = "frac_re_full_" .. slot
	local rt = GetRenderTarget(rtName, PORTRAIT_W, PORTRAIT_H)
	if not fullMats[slot] then
		fullMats[slot] = CreateMaterial(rtName .. "_mat", "UnlitGeneric", { ["$basetexture"] = rt:GetName(), ["$vertexcolor"] = 1 })
	end

	local mdl = ply:GetModel()
	if not mdl or not util.IsValidModel(mdl) then mdl = "models/player/group01/male_01.mdl" end
	local ent = ClientsideModel(mdl, RENDERGROUP_OPAQUE)
	if not IsValid(ent) then return end
	ent:SetNoDraw(true)
	ent:SetPos(vector_origin)
	-- body turned three-quarters away, like the portraits on the small cards
	local BODY_YAW = -30
	ent:SetAngles(Angle(0, BODY_YAW, 0))
	ent:SetSkin(ply:GetSkin())
	for i = 0, ply:GetNumBodyGroups() - 1 do ent:SetBodygroup(i, ply:GetBodygroup(i)) end
	for i = 0, 31 do
		local m = ply:GetSubMaterial(i)
		if m and m ~= "" then ent:SetSubMaterial(i, m) end
	end
	local col = ply.GetPlayerColor and ply:GetPlayerColor() or Vector(1, 1, 1)
	ent.GetPlayerColor = function() return col end
	local seq = ent:LookupSequence("idle_all_01")
	if seq and seq >= 0 then ent:ResetSequence(seq) end
	ent:SetCycle(0)
	-- the camera sits a little to the model's left of straight ahead; the head
	-- (and a little of the shoulders) turn round to face it
	local CAM_OFF = Vector(46, 7, 2)
	local toCam = math.deg(math.atan2(CAM_OFF.y, CAM_OFF.x)) - BODY_YAW -- ~38 degrees
	local function Pose(name, v)
		local id = ent:LookupPoseParameter(name)
		if id < 0 then return end
		local lo, hi = ent:GetPoseParameterRange(id)
		if lo and hi then v = math.Clamp(v, lo, hi) end
		ent:SetPoseParameter(name, v)
	end
	Pose("aim_pitch", 0)
	Pose("head_roll", 0)
	Pose("aim_yaw", toCam * 0.3)
	Pose("head_yaw", toCam * 0.75)
	Pose("head_pitch", -3)
	ent:InvalidateBoneCache()
	ent:SetupBones()

	local head = Vector(0, 0, 64)
	local bone = ent:LookupBone("ValveBiped.Bip01_Head1")
	if bone then
		local m = ent:GetBoneMatrix(bone)
		local p = m and m:GetTranslation()
		if p and p:LengthSqr() > 1 then head = p end
	end
	-- head and shoulders, close like a mugshot
	local look = head + Vector(0, 0, -5)
	local camPos = look + CAM_OFF
	local camAng = (look - camPos):Angle()
	ent:SetEyeTarget(camPos + Vector(0, 0, 8))

	render.PushRenderTarget(rt)
		render.Clear(34, 34, 36, 255, true, true)
		cam.Start2D()
			MugWall(look.z)
		cam.End2D()
		render.ClearDepth()
		cam.Start3D(camPos, camAng, 38, 0, 0, PORTRAIT_W, PORTRAIT_H)
			render.SuppressEngineLighting(true)
			render.SetLightingOrigin(head)
			render.ResetModelLighting(0.18, 0.18, 0.2)
			render.SetModelLighting(BOX_FRONT, 1.05, 1.05, 1.05)
			render.SetModelLighting(BOX_TOP, 0.95, 0.95, 0.95)
			render.SetModelLighting(BOX_LEFT, 0.4, 0.4, 0.43)
			render.SetModelLighting(BOX_RIGHT, 0.22, 0.22, 0.24)
			render.SetModelLighting(BOX_BACK, 0.9, 0.9, 0.95) -- rim light off the wall
			ent:DrawModel()
			local acc = ply.GetNetVar and ply:GetNetVar("Accessories")
			if acc and hg.Accessories and DrawAccesories then
				if not istable(acc) then acc = { acc } end
				ent.PredictedAccessories = acc
				for _, key in ipairs(acc) do
					local data = hg.Accessories[key]
					if data then pcall(DrawAccesories, ent, ent, key, data, false, true) end
				end
			end
			render.SuppressEngineLighting(false)
		cam.End3D()
		cam.Start2D()
			MugVignette()
		cam.End2D()
	render.PopRenderTarget()
	ent:Remove()
	return fullMats[slot]
end
local fullQueue = {}
local function QueueFull(card)
	if card.fullQueued then return end
	card.fullQueued = true
	fullQueue[#fullQueue + 1] = card
end

-- render-target work inside a vgui Paint corrupts the frame (that's what drew
-- the world over the screen and left the photos full of junk), so portraits
-- are queued and rendered before the frame instead
local portraitQueue = {}
local function QueuePortrait(card)
	if card.portraitQueued then return end
	card.portraitQueued = true
	portraitQueue[#portraitQueue + 1] = card
end
-- Steam avatars: an AvatarImage panel painted into a texture so it can sit
-- inside the tilted / flipping cards. Steam fills it in asynchronously, so it
-- is re-painted a few times over the first seconds.
local avatarMats = {}
local avatarCards = {}
local function QueueAvatar(card)
	if card.avatarQueued or not IsValid(card.ply) or card.ply:IsBot() then return end
	card.avatarQueued = true
	card.avUntil = RealTime() + 8
	card.avNext = 0
	avatarCards[#avatarCards + 1] = card
end
local function RenderAvatar(card)
	local ply = card.ply
	if not IsValid(ply) then return end
	local rtName = "frac_re_avatar_" .. card.slot
	local rt = GetRenderTarget(rtName, 256, 256)
	if not avatarMats[card.slot] then
		avatarMats[card.slot] = CreateMaterial(rtName .. "_mat", "UnlitGeneric", { ["$basetexture"] = rt:GetName(), ["$vertexcolor"] = 1 })
	end
	local av = card.avPanel
	if not IsValid(av) or av.fracPly ~= ply then
		if IsValid(av) then av:Remove() end
		av = vgui.Create("AvatarImage")
		av:SetSize(256, 256)
		av:SetPos(0, 0)
		av:SetPlayer(ply, 184)
		av:SetPaintedManually(true)
		av.fracPly = ply
		card.avPanel = av
	end
	render.PushRenderTarget(rt)
		render.Clear(20, 20, 22, 255, true, true)
		cam.Start2D()
			av:PaintManual()
		cam.End2D()
	render.PopRenderTarget()
	card.avatar = avatarMats[card.slot]
end
local function ForgetAvatars()
	for _, c in ipairs(avatarCards) do
		if IsValid(c.avPanel) then c.avPanel:Remove() end
	end
	avatarCards = {}
end

hook.Add("PreRender", "FracRoundEnd_Portraits", function()
	local now = RealTime()
	for _, c in ipairs(avatarCards) do
		if now < c.avUntil and now >= c.avNext then
			c.avNext = now + 0.5
			pcall(RenderAvatar, c)
		end
	end
	local fc = table.remove(fullQueue, 1)
	if fc then
		local ok, mat = pcall(RenderFull, fc.slot, fc.ply)
		if ok and mat then fc.full = mat end
	end
	if #portraitQueue == 0 then return end
	for _ = 1, 2 do
		local c = table.remove(portraitQueue, 1)
		if not c then break end
		local ok, mat = pcall(RenderPortrait, c.slot, c.ply)
		if ok then c.portrait = mat end
	end
end)

---------------------------------------------------------------------------
-- a card, drawn centred on 0, 0 (call inside a pushed matrix)
---------------------------------------------------------------------------
local REBlurMat = Material("pp/blurscreen")
-- a soft round light: stacked faint ellipses, each one step brighter in the
-- middle (gui/center_gradient has hard square edges that showed as bands)
local function SoftLight(cx, cy, rx, ry, peak)
	draw.NoTexture()
	local layers = math.max(1, math.floor(peak))
	surface.SetDrawColor(255, 255, 255, 1)
	for k = layers, 1, -1 do
		local f = (k / layers) ^ 0.75
		local p = {}
		for s = 0, 63 do
			local an = s / 64 * math.pi * 2
			p[#p + 1] = { x = cx + math.cos(an) * rx * f, y = cy + math.sin(an) * ry * f }
		end
		surface.DrawPoly(p)
	end
end
local REGradL = Material("vgui/gradient-l")

-- the round end's background: lit grey at the left edge, easing to black.
-- Each screen column gets its own shade; the fraction between two shades is
-- spread over neighbouring columns (and two rows of the pattern) so the eye
-- sees a smooth ramp instead of 8-bit steps.
local GLOW_BASE, GLOW_PEAK, GLOW_END = 6, 62, 0.62 -- black level, extra light at the edge, where it's gone (of the width)
local DITHER = { 0, 0.5, 0.25, 0.75 } -- ordered dither over every 4 columns
local glowCols, glowW
local function DrawLeftGlow(w, h)
	if glowW ~= w then
		glowW, glowCols = w, {}
		local last = math.ceil(w * GLOW_END)
		for x = 0, last do
			local k = 1 - x / last
			k = k * k * (3 - 2 * k) -- smoothstep: no hard start, no hard end
			k = k ^ 1.35
			local v = GLOW_BASE + GLOW_PEAK * k
			local b = math.floor(v)
			glowCols[x] = (v - b) > DITHER[x % 4 + 1] and b + 1 or b
		end
	end
	surface.SetDrawColor(GLOW_BASE, GLOW_BASE, GLOW_BASE, 255)
	surface.DrawRect(0, 0, w, h)
	-- runs of equal shade become one rect
	local x, n = 0, #glowCols
	while x <= n do
		local c = glowCols[x]
		local x2 = x
		while x2 + 1 <= n and glowCols[x2 + 1] == c do x2 = x2 + 1 end
		if c > GLOW_BASE then
			surface.SetDrawColor(c, c, c, 255)
			surface.DrawRect(x, 0, x2 - x + 1, h)
		end
		x = x2 + 1
	end
end-- broken glass across the screen: a few impacts, long nearly straight cracks
-- running out from each (glass breaks in straight lines), one or two broken
-- rings of short straight segments close to the impact, a few straight side
-- cracks, and faint shards catching the light. Every line keeps its distance
-- from the impact so the break can spread outwards when the screen opens.
local function ScreenCracks(w, h)
	local out = { lines = {}, shards = {} }
	local function Add(x1, y1, x2, y2, d, a, imp)
		out.lines[#out.lines + 1] = { x1 = x1, y1 = y1, x2 = x2, y2 = y2, d = d, a = a, delay = imp.delay, speed = imp.speed }
	end
	local impacts = {
		{ x = w * 0.06, y = h * 0.12, n = 9, len = w * 0.55, delay = 0.05 },
		{ x = w * 0.95, y = h * 0.9, n = 8, len = w * 0.45, delay = 0.3 },
	}
	for _, imp in ipairs(impacts) do
		imp.speed = imp.len * 2.6
		local rays = {}
		local base = math.Rand(0, math.pi * 2)
		for i = 1, imp.n do
			local ang = base + (i / imp.n) * math.pi * 2 + math.Rand(-0.18, 0.18)
			local reach = imp.len * math.Rand(0.45, 1.1)
			local x, y, d = imp.x, imp.y, 0
			local pts = { { x, y, 0 } }
			local segs = math.random(3, 4)
			for s = 1, segs do
				-- barely bends: a slight kink at each joint
				ang = ang + math.Rand(-0.07, 0.07)
				local l = reach / segs * math.Rand(0.8, 1.2)
				local nx, ny = x + math.cos(ang) * l, y + math.sin(ang) * l
				Add(x, y, nx, ny, d, math.Rand(55, 95) * (1 - (d / (imp.len * 1.4))), imp)
				d = d + l
				-- a straight side crack splitting off at a shallow angle
				if s > 1 and math.random() < 0.3 then
					local ba = ang + (math.random() < 0.5 and 1 or -1) * math.Rand(0.25, 0.5)
					local bl = l * math.Rand(0.5, 1.1)
					Add(nx, ny, nx + math.cos(ba) * bl, ny + math.sin(ba) * bl, d, math.Rand(30, 55), imp)
				end
				x, y = nx, ny
				pts[#pts + 1] = { x, y, d }
			end
			rays[i] = { ang = ang, pts = pts }
		end
		-- broken rings close to the impact: straight chords, and not between every ray
		for _, frac in ipairs({ math.Rand(0.07, 0.11), math.Rand(0.17, 0.24) }) do
			local r = imp.len * frac
			local prev
			for i = 1, #rays + 1 do
				local ray = rays[(i - 1) % #rays + 1]
				local rr = r * math.Rand(0.85, 1.15)
				local p = { imp.x + math.cos(ray.ang) * rr, imp.y + math.sin(ray.ang) * rr }
				if prev and math.random() < 0.7 then
					Add(prev[1], prev[2], p[1], p[2], rr, math.Rand(40, 75), imp)
				end
				prev = p
			end
		end
		-- shards near the impact catching the light
		for i = 1, #rays do
			if math.random() < 0.45 then
				local a1, a2 = rays[i].ang, rays[i % #rays + 1].ang
				if a2 < a1 then a2 = a2 + math.pi * 2 end
				local r1 = imp.len * math.Rand(0.08, 0.2)
				out.shards[#out.shards + 1] = {
					poly = {
						{ x = imp.x, y = imp.y },
						{ x = imp.x + math.cos(a1) * r1, y = imp.y + math.sin(a1) * r1 },
						{ x = imp.x + math.cos(a2) * r1, y = imp.y + math.sin(a2) * r1 },
					},
					a = math.Rand(4, 11), d = r1, delay = imp.delay, speed = imp.speed,
				}
			end
		end
		-- the crushed spot itself
		for _ = 1, 10 do
			local a1 = math.Rand(0, math.pi * 2)
			local r1, r2 = math.Rand(2, 10), math.Rand(14, 30)
			local a2 = a1 + math.Rand(-0.35, 0.35)
			Add(imp.x + math.cos(a1) * r1, imp.y + math.sin(a1) * r1, imp.x + math.cos(a2) * r2, imp.y + math.sin(a2) * r2, 0, math.Rand(70, 120), imp)
		end
	end
	return out
end
local PAPER = Color(238, 235, 226)
-- 0 = polaroid photos (default), 1 = the classic paper cards
local cvCardStyle = CreateClientConVar("hg_roundend_cardstyle", "0", true, false, "Round-end card look: 0 = polaroid, 1 = classic, 2 = card", 0, 2)
local function Polaroid() return cvCardStyle:GetInt() == 0 end
local function CardStyle() return cvCardStyle:GetInt() == 2 end
local POL_WHITE = Color(247, 246, 241)
local INK = Color(22, 21, 20)
local INK_SOFT = Color(100, 96, 90)

local function Fit(text, font, maxW)
	surface.SetFont(font)
	if surface.GetTextSize(text) <= maxW then return text end
	while #text > 1 and surface.GetTextSize(text .. "...") > maxW do text = string.sub(text, 1, -2) end
	return text .. "..."
end

local function CrackLines(count, cx, cy, lo, hi)
	local lines = {}
	for i = 1, count do
		local ang = math.Rand(0, math.pi * 2)
		local x, y = cx, cy
		local ln = { { x, y } }
		for _ = 1, math.random(3, 5) do
			ang = ang + math.Rand(-0.5, 0.5)
			local len = math.Rand(0.08, 0.18)
			x, y = math.Clamp(x + math.cos(ang) * len, lo, hi), math.Clamp(y + math.sin(ang) * len * 0.8, lo, hi)
			ln[#ln + 1] = { x, y }
		end
		lines[i] = ln
	end
	return lines
end

-- paper grain: a scatter of tiny flecks, fixed per card
local function MakeGrain()
	local g = {}
	for i = 1, 70 do
		g[i] = { math.Rand(0.02, 0.98), math.Rand(0.02, 0.98), math.Rand(6, 20), math.random() < 0.5 }
	end
	return g
end

-- a dead player's card is ripped: a few chunks torn out of the left and right
-- edges, only in the upper part (around the photo) so the writing below stays
-- readable, plus a short split down from the top edge. Positions, sizes and
-- the ragged outline are random per card. Coordinates are 0..1 of the card.
local function TearShape()
	local paths, tris = {}, {}
	local count = math.random(2, 3)
	local used = {}
	for n = 1, count do
		local left = math.random() < 0.5
		if n == 2 and used[left] then left = not left end -- spread them over both sides
		used[left] = true
		local ex = left and 0 or 1
		local dir = left and 1 or -1
		local vc = math.Rand(0.06, 0.42)
		local half = math.Rand(0.035, 0.09)
		local depth = math.Rand(0.05, 0.13)
		local v0, v1 = math.max(0.01, vc - half), math.min(0.48, vc + half)
		-- ragged bite: in from the edge, along, and back out
		local path = {}
		local steps = 16
		for i = 0, steps do
			local f = i / steps
			local bulge = math.sin(f * math.pi) ^ 0.7
			local jitter = (i == 0 or i == steps) and 0 or math.Rand(-0.012, 0.012) + (math.random() < 0.25 and math.Rand(-0.02, 0.02) or 0)
			local u = ex + dir * math.max(0, depth * bulge + jitter)
			local v = v0 + (v1 - v0) * f + ((i == 0 or i == steps) and 0 or math.Rand(-0.006, 0.006))
			path[#path + 1] = { u, v }
		end
		paths[#paths + 1] = path
		-- fan from the middle of the bite's opening on the edge (each triangle convex)
		local origin = { ex, (v0 + v1) / 2 }
		for i = 1, #path - 1 do
			local p1, p2, p3 = origin, path[i], path[i + 1]
			local cross = (p2[1] - p1[1]) * (p3[2] - p1[2]) - (p2[2] - p1[2]) * (p3[1] - p1[1])
			if cross < 0 then p2, p3 = p3, p2 end
			tris[#tris + 1] = { p1, p2, p3 }
		end
	end
	-- short split down from the top edge, near one side
	local sx = math.random() < 0.5 and math.Rand(0.12, 0.3) or math.Rand(0.7, 0.88)
	local slit = { { sx, 0 } }
	local x, y = sx, 0
	local reach = math.Rand(0.06, 0.13)
	for i = 1, 8 do
		x = x + math.Rand(-0.012, 0.012)
		y = y + reach / 8
		slit[#slit + 1] = { x, y }
	end
	return { paths = paths, tris = tris, slit = slit }
end
-- draw `fn` with the torn-away part of the card cut out (stencil), then `after`
local function TornMask(card, w, h, fn, after)
	local tr = card.tear
	if not tr then fn() if after then after() end return end
	render.ClearStencil()
	render.SetStencilEnable(true)
	render.SetStencilWriteMask(255)
	render.SetStencilTestMask(255)
	render.SetStencilFailOperation(STENCIL_KEEP)
	render.SetStencilZFailOperation(STENCIL_KEEP)
	render.SetStencilPassOperation(STENCIL_REPLACE)
	render.SetStencilCompareFunction(STENCIL_ALWAYS)
	render.SetStencilReferenceValue(1)
	render.OverrideColorWriteEnable(true, false)
	draw.NoTexture()
	surface.SetDrawColor(255, 255, 255, 255)
	for _, tri in ipairs(tr.tris) do
		surface.DrawPoly({ { x = tri[1][1] * w, y = tri[1][2] * h }, { x = tri[2][1] * w, y = tri[2][2] * h }, { x = tri[3][1] * w, y = tri[3][2] * h } })
	end
	render.OverrideColorWriteEnable(false)
	render.SetStencilPassOperation(STENCIL_KEEP)
	render.SetStencilCompareFunction(STENCIL_NOTEQUAL)
	local ok, err = pcall(fn)
	render.SetStencilEnable(false)
	if not ok then error(err, 0) end
	if after then after() end
end

-- the ripped edges: a pale fibrous rim along the tear, a dark split for the rip
local function DrawTearEdges(card, w, h)
	local tr = card.tear
	if not tr then return end
	local cx, cy = 0.5 * w, 0.5 * h
	for _, p in ipairs(tr.paths or { tr.path }) do
	for i = 1, #p - 1 do
		local x1, y1, x2, y2 = p[i][1] * w, p[i][2] * h, p[i + 1][1] * w, p[i + 1][2] * h
		-- push a little towards the card's middle for the rim and its shade
		local ix, iy = cx - x1, cy - y1
		local il = math.max(math.sqrt(ix * ix + iy * iy), 1)
		ix, iy = ix / il, iy / il
		surface.SetDrawColor(0, 0, 0, 30)
		surface.DrawLine(x1 + ix * 4, y1 + iy * 4, x2 + ix * 4, y2 + iy * 4)
		surface.SetDrawColor(252, 250, 244, 255)
		surface.DrawLine(x1 + ix, y1 + iy, x2 + ix, y2 + iy)
		surface.DrawLine(x1 + ix * 2, y1 + iy * 2, x2 + ix * 2, y2 + iy * 2)
	end
	end
	local s = tr.slit
	for i = 1, #s - 1 do
		local x1, y1, x2, y2 = s[i][1] * w, s[i][2] * h, s[i + 1][1] * w, s[i + 1][2] * h
		local spread = (1 - i / #s) * 3 + 1
		surface.SetDrawColor(14, 13, 12, 230)
		surface.DrawLine(x1, y1, x2, y2)
		surface.DrawLine(x1 + 1, y1, x2 + 1, y2)
		surface.SetDrawColor(252, 250, 244, 255)
		surface.DrawLine(x1 - spread, y1, x2 - spread * 0.8, y2)
		surface.DrawLine(x1 + spread + 1, y1, x2 + spread * 0.8 + 1, y2)
	end
end

local slotCounter = 0
local function NewCard(ply, tag, size, mvp)
	slotCounter = slotCounter % 48 + 1 -- render targets are reused, not piled up
	return {
		ply = ply, tag = tag, size = size, mvp = mvp, slot = slotCounter,
		cracks = CrackLines(6, math.Rand(0.3, 0.7), math.Rand(0.3, 0.6), 0.02, 0.98),
		backCracks = CrackLines(5, math.Rand(-0.2, 0.2), math.Rand(-0.25, 0.25), -0.46, 0.46),
		hov = 0,
		grain = MakeGrain(),
	}
end

local function FateText(s)
	if not s then return "" end
	if s.alive then return "Survived" end
	if s.suicide then return "Took their own life" end
	if s.killedBy ~= "" then return "Killed by " .. s.killedBy end
	return "Killed"
end

local function DrawBack(card, w, h)
	local x0, y0 = 0, 0
	surface.SetDrawColor(8, 8, 8, 255)
	surface.DrawRect(x0, y0, w, h)
	local i1, i2 = math.max(4, w * 0.03), math.max(7, w * 0.05)
	surface.SetDrawColor(230, 230, 230, 190)
	surface.DrawOutlinedRect(x0 + i1, y0 + i1, w - i1 * 2, h - i1 * 2, 1)
	surface.SetDrawColor(230, 230, 230, 60)
	surface.DrawOutlinedRect(x0 + i2, y0 + i2, w - i2 * 2, h - i2 * 2, 1)
	surface.SetDrawColor(220, 220, 220, 70)
	for _, ln in ipairs(card.backCracks) do
		for i = 1, #ln - 1 do
			surface.DrawLine(w / 2 + ln[i][1] * w, h / 2 + ln[i][2] * h, w / 2 + ln[i + 1][1] * w, h / 2 + ln[i + 1][2] * h)
		end
	end
	draw.NoTexture()
	local r = w * 0.06
	surface.SetDrawColor(235, 235, 235, 255)
	surface.DrawPoly({ { x = w / 2, y = h / 2 - r }, { x = w / 2 + r, y = h / 2 }, { x = w / 2, y = h / 2 + r }, { x = w / 2 - r, y = h / 2 } })
end

-- label .......... value, like a form filled in by hand
local function Leader(label, value, lf, vf, x, y, wd)
	surface.SetFont(lf)
	local lw, lh = surface.GetTextSize(label)
	surface.SetFont(vf)
	local vw, vh = surface.GetTextSize(value)
	if vw > wd - lw - 12 then value = Fit(value, vf, wd - lw - 12) surface.SetFont(vf) vw = surface.GetTextSize(value) end
	-- small label sits on the value's line
	local ly = y + (vh - lh) * 0.72
	draw.SimpleText(label, lf, x, ly, INK_SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(value, vf, x + wd, y, INK, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	local dotY = math.floor(ly + lh * 0.8)
	local step = math.max(3, math.floor(vh * 0.22))
	surface.SetDrawColor(INK_SOFT.r, INK_SOFT.g, INK_SOFT.b, 110)
	for dx = x + lw + 6, x + wd - vw - 6, step do
		surface.DrawRect(dx, dotY, 1, 1)
	end
	return vh
end
-- a rubber stamp at an angle (drawn inside the card's matrix)
local function Stamp(text, font, cx, cy, rot, col)
	local m = Matrix()
	m:Translate(Vector(cx, cy, 0))
	m:Rotate(Angle(0, rot, 0))
	cam.PushModelMatrix(m, true)
		surface.SetFont(font)
		local tw, th = surface.GetTextSize(text)
		local px, py = th * 0.35, th * 0.12
		surface.SetDrawColor(col.r, col.g, col.b, col.a)
		surface.DrawOutlinedRect(-tw / 2 - px, -th / 2 - py, tw + px * 2, th + py * 2, 2)
		surface.SetDrawColor(col.r, col.g, col.b, col.a * 0.6)
		surface.DrawOutlinedRect(-tw / 2 - px + 4, -th / 2 - py + 4, tw + px * 2 - 8, th + py * 2 - 8, 1)
		draw.SimpleText(text, font, 0, 0, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	cam.PopModelMatrix()
end

-- a strip of tape holding the print down
local function Tape(cx, cy, tw, th, rot)
	local m = Matrix()
	m:Translate(Vector(cx, cy, 0))
	m:Rotate(Angle(0, rot, 0))
	-- Christmas theme: a strip of red ribbon with a gold edge instead of tape
	local xmas = hg.Theme and hg.Theme.Christmas and hg.Theme.Christmas()
	local tr, tg, tb, ta = 236, 231, 208, 165
	if xmas then tr, tg, tb, ta = 190, 32, 36, 235 end
	cam.PushModelMatrix(m, true)
		surface.SetDrawColor(tr, tg, tb, ta)
		surface.DrawRect(-tw / 2, -th / 2, tw, th)
		surface.SetDrawColor(255, 255, 255, 40)
		surface.DrawRect(-tw / 2, -th / 2, tw, math.max(1, th * 0.25))
		if xmas then
			surface.SetDrawColor(240, 196, 96, 220)
			surface.DrawRect(-tw / 2, -th / 2, tw, 1)
			surface.DrawRect(-tw / 2, th / 2 - 1, tw, 1)
		end
		-- torn ends
		surface.SetDrawColor(tr, tg, tb, ta)
		for i = 0, 4 do
			local yy = -th / 2 + i * th / 5
			surface.DrawRect(-tw / 2 - (i % 2) * 3, yy, 3, th / 5)
			surface.DrawRect(tw / 2 - 3 + (i % 2) * 3, yy, 3, th / 5)
		end
	cam.PopModelMatrix()
end

local function DrawFront(card, w, h, now)
	local ply = card.ply
	local s = StatsOf(ply)
	local L = card.size == "L"
	local F = L and { name = "FracRE_L_Name", nick = "FracRE_L_Nick", text = "FracRE_L_Text", tag = "FracRE_L_Tag", label = "FracRE_L_Label", stamp = "FracRE_L_Stamp" }
		or { name = "FracRE_M_Name", nick = "FracRE_M_Nick", text = "FracRE_M_Text", tag = "FracRE_M_Tag", label = "FracRE_M_Label", stamp = "FracRE_M_Stamp" }
	local pad = math.floor(w * 0.065)

	-- paper: warm, a touch darker towards the bottom, a hairline inset
	surface.SetDrawColor(PAPER)
	surface.DrawRect(0, 0, w, h)
	for i = 0, 9 do
		surface.SetDrawColor(60, 45, 20, i * 1.6)
		surface.DrawRect(0, h * 0.5 + i * h * 0.05, w, math.ceil(h * 0.05))
	end
	surface.SetDrawColor(0, 0, 0, 40)
	surface.DrawOutlinedRect(0, 0, w, h, 1)
	surface.SetDrawColor(0, 0, 0, 18)
	surface.DrawOutlinedRect(pad * 0.35, pad * 0.35, w - pad * 0.7, h - pad * 0.7, 1)
	for _, g in ipairs(card.grain or {}) do
		if g[4] then surface.SetDrawColor(80, 60, 30, g[3]) else surface.SetDrawColor(255, 255, 255, g[3] * 2) end
		surface.DrawRect(g[1] * w, g[2] * h, 1, 1)
	end
	-- worn corners
	surface.SetDrawColor(120, 100, 70, 22)
	for _, c in ipairs({ { 0, 0 }, { w - 3, 0 }, { 0, h - 3 }, { w - 3, h - 3 } }) do surface.DrawRect(c[1], c[2], 3, 3) end

	-- photo
	local px, py = pad, pad
	local pw = w - pad * 2
	local ph = math.floor(pw * PORTRAIT_H / PORTRAIT_W)
	surface.SetDrawColor(26, 26, 28, 255)
	surface.DrawRect(px, py, pw, ph)
	local pic = card.avatar or card.portrait
	if pic then
		surface.SetMaterial(pic)
		surface.SetDrawColor(255, 255, 255, 255)
		surface.DrawTexturedRect(px, py, pw, ph)
		draw.NoTexture()
	end
	-- inner shadow so the photo sits in the paper
	for i = 0, 5 do
		surface.SetDrawColor(0, 0, 0, 70 * (1 - i / 6))
		surface.DrawOutlinedRect(px + i, py + i, pw - i * 2, ph - i * 2, 1)
	end
	if s and not s.alive and not BoardMode() then
		surface.SetDrawColor(0, 0, 0, 100)
		surface.DrawRect(px, py, pw, ph)
		surface.SetDrawColor(235, 235, 235, 140)
		for _, ln in ipairs(card.cracks) do
			for i = 1, #ln - 1 do
				surface.DrawLine(px + ln[i][1] * pw, py + ln[i][2] * ph, px + ln[i + 1][1] * pw, py + ln[i + 1][2] * ph)
			end
		end
	end

	-- tag in the photo's corner
	local tag = card.tag
	local traitorTag = false
	if not tag then
		if s and s.traitor then tag, traitorTag = "Traitor", true elseif card.mvp then tag = "MVP" end
	end
	if tag then
		surface.SetFont(F.tag)
		local tw, th = surface.GetTextSize(tag)
		local tp = math.floor(pad * 0.45)
		if traitorTag then surface.SetDrawColor(120, 18, 18, 255) else surface.SetDrawColor(INK) end
		surface.DrawRect(px + tp, py + tp, tw + tp * 2.4, th + tp)
		draw.SimpleText(tag, F.tag, px + tp + (tw + tp * 2.4) / 2, py + tp + (th + tp) / 2, PAPER, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	-- name, nick, a rule
	local ty = py + ph + pad * 0.75
	draw.SimpleText(Fit(s and s.name or NameOf(ply), F.name, pw), F.name, px, ty, INK, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	surface.SetFont(F.name)
	local _, nh = surface.GetTextSize("A")
	ty = ty + nh * 0.95
	local nick = s and s.nick or (IsValid(ply) and ply:Nick()) or ""
	draw.SimpleText(Fit("Steam: " .. nick, F.nick, pw), F.nick, px + 1, ty, INK_SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	surface.SetFont(F.nick)
	local _, kh = surface.GetTextSize("A")
	ty = ty + kh + pad * 0.35
	surface.SetDrawColor(0, 0, 0, 45)
	surface.DrawRect(px, ty, pw, 1)
	ty = ty + pad * 0.3

	-- stats
	if s then
		local rows = {
			{ "KILLS", tostring(s.kills) },
			{ "ACCURACY", s.shots > 0 and string.format("%.0f%%", s.hits / s.shots * 100) or "-" },
		}
		if s.favName ~= "" then rows[#rows + 1] = { "WEAPON", s.favName } end
		if not s.alive and s.killedBy ~= "" and not BoardMode() then rows[#rows + 1] = { "KILLED BY", s.killedBy } end
		for _, r in ipairs(rows) do
			surface.SetFont(F.text)
			local _, vh = surface.GetTextSize("A")
			if ty + vh > h - pad * 0.5 then break end
			Leader(r[1], r[2], F.label, F.text, px, ty, pw)
			ty = ty + vh * 1.2
		end

		-- the fate, stamped
		local alive = s.alive
		local txt = alive and "SURVIVED" or (s.suicide and "SUICIDE" or "DECEASED")
		local col = alive and Color(40, 105, 60, 190) or Color(150, 28, 28, 200)
		surface.SetFont(F.stamp)
		local sw2, sh2 = surface.GetTextSize(txt)
		if not BoardMode() then Stamp(txt, F.stamp, w - pad - sw2 * 0.55, py + ph - sh2 * 0.9, -9 + (card.slot % 5) - 2, col) end
	end

	-- caption along the bottom, like writing on the back of a print
	if s and ty < h - pad * 1.7 then
		local role = s.roleName or (s.traitor and "Traitor" or (s.gunner and "Hero" or "Bystander"))
		draw.SimpleText(role, F.nick, px, h - pad * 0.7, INK_SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
		if RE.duration then
			local sec = math.max(0, math.floor(RE.duration))
			draw.SimpleText(string.format("%d:%02d", math.floor(sec / 60), sec % 60), F.nick, px + pw, h - pad * 0.7, INK_SOFT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
		end
	end

	-- tape at the top
	Tape(w / 2 + ((card.slot % 3) - 1) * w * 0.06, 0, w * 0.34, h * 0.05, ((card.slot % 5) - 2) * 1.6)

	-- a slanted line from (x1, h) up to (x2, 0), cut to the card's edges
	local function SheenLine(x1, x2)
		local lo, hi = math.min(x1, x2), math.max(x1, x2)
		if hi < 0 or lo > w then return end
		local t0, t1 = 0, 1
		local dx = x2 - x1
		if dx ~= 0 then
			local ta, tb = (0 - x1) / dx, (w - x1) / dx
			t0 = math.max(t0, math.min(ta, tb))
			t1 = math.min(t1, math.max(ta, tb))
			if t0 >= t1 then return end
		end
		surface.DrawLine(x1 + dx * t0, h * (1 - t0), x1 + dx * t1, h * (1 - t1))
	end

	-- hovering: a soft light slides across the print with the cursor
	local hk = math.Clamp(card.hov or 0, 0, 1)
	if hk > 0.02 then
		local u = card.hoverU or 0.5
		local cx2 = (u * 1.4 - 0.2) * w
		local band = math.floor(w * 0.22)
		for i = -band, band do
			local f = 1 - math.abs(i) / band
			surface.SetDrawColor(255, 255, 255, 26 * f * f * hk)
			SheenLine(cx2 + i - h * 0.25, cx2 + i + h * 0.25)
		end
	end

	-- one sheen across the MVP card after it turns
	if card.mvp and card.flipDoneAt then
		local k = (now - card.flipDoneAt - 0.1) / 0.7
		if k > 0 and k < 1 then
			local sx = (w + h) * k - h
			local band = math.floor(w * 0.1)
			for i = 0, band do
				surface.SetDrawColor(255, 255, 255, 70 * (1 - math.abs(i - band / 2) / (band / 2)))
				SheenLine(sx + i, sx + i + h * 0.5)
			end
		end
	end
end
-- a slanted line from (x1, h) up to (x2, 0), cut to a w-wide card
local function SheenAt(w, h, x1, x2)
	local lo, hi = math.min(x1, x2), math.max(x1, x2)
	if hi < 0 or lo > w then return end
	local t0, t1 = 0, 1
	local dx = x2 - x1
	if dx ~= 0 then
		local ta, tb = (0 - x1) / dx, (w - x1) / dx
		t0 = math.max(t0, math.min(ta, tb))
		t1 = math.min(t1, math.max(ta, tb))
		if t0 >= t1 then return end
	end
	surface.DrawLine(x1 + dx * t0, h * (1 - t0), x1 + dx * t1, h * (1 - t1))
end

-- polaroid: bright white card, a touch warmer towards the bottom, faint grain
local function PolaroidPaper(card, w, h)
	surface.SetDrawColor(POL_WHITE)
	surface.DrawRect(0, 0, w, h)
	for i = 0, 7 do
		surface.SetDrawColor(70, 58, 36, i * 1.1)
		surface.DrawRect(0, h * 0.6 + i * h * 0.05, w, math.ceil(h * 0.05))
	end
	for _, g in ipairs(card.grain or {}) do
		if g[4] then surface.SetDrawColor(90, 75, 50, g[3] * 0.6) else surface.SetDrawColor(255, 255, 255, g[3] * 2) end
		surface.DrawRect(g[1] * w, g[2] * h, 1, 1)
	end
	surface.SetDrawColor(0, 0, 0, 34)
	surface.DrawOutlinedRect(0, 0, w, h, 1)
end

-- polaroid: the print itself, a little warm and faded, set into the card
local function PolaroidPhoto(card, pic, s, px, py, pw, ph)
	surface.SetDrawColor(18, 17, 16, 255)
	surface.DrawRect(px, py, pw, ph)
	if pic then
		surface.SetMaterial(pic)
		surface.SetDrawColor(255, 255, 255, 255)
		surface.DrawTexturedRect(px, py, pw, ph)
		draw.NoTexture()
	end
	-- instant film: warm cast, lifted blacks
	surface.SetDrawColor(255, 205, 150, 16)
	surface.DrawRect(px, py, pw, ph)
	surface.SetDrawColor(235, 230, 220, 10)
	surface.DrawRect(px, py, pw, ph)
	if s and not s.alive and not BoardMode() then
		surface.SetDrawColor(0, 0, 0, 95)
		surface.DrawRect(px, py, pw, ph)
		surface.SetDrawColor(235, 235, 235, 140)
		for _, ln in ipairs(card.cracks) do
			for i = 1, #ln - 1 do
				surface.DrawLine(px + ln[i][1] * pw, py + ln[i][2] * ph, px + ln[i + 1][1] * pw, py + ln[i + 1][2] * ph)
			end
		end
	end
	-- the film's own dark edge
	for i = 0, 4 do
		surface.SetDrawColor(0, 0, 0, 55 * (1 - i / 5))
		surface.DrawOutlinedRect(px + i, py + i, pw - i * 2, ph - i * 2, 1)
	end
	surface.SetDrawColor(0, 0, 0, 70)
	surface.DrawOutlinedRect(px - 1, py - 1, pw + 2, ph + 2, 1)
end

-- the polaroid card in the stack / your card
-- the polaroid card in the stack / your card: a real instant print.
-- Square photo, an even white border on three sides, a deep strip below
-- with the name written on it in marker. No tape, no forms, no boxes.
local function DrawFrontPolaroid(card, w, h, now)
	local ply = card.ply
	local s = StatsOf(ply)
	local L = card.size == "L"
	local hand = L and "FracRE_L_Script" or "FracRE_M_Script"
	local small = L and "FracRE_L_ScriptS" or "FracRE_M_ScriptS"

	-- the white frame: slightly creamy, a faint emboss along the edges
	surface.SetDrawColor(244, 242, 235, 255)
	surface.DrawRect(0, 0, w, h)
	for i = 0, 7 do
		surface.SetDrawColor(80, 66, 40, i * 0.9)
		surface.DrawRect(0, h * 0.62 + i * h * 0.048, w, math.ceil(h * 0.048))
	end
	for _, g in ipairs(card.grain or {}) do
		surface.SetDrawColor(110, 95, 70, g[3] * 0.35)
		surface.DrawRect(g[1] * w, g[2] * h, 1, 1)
	end
	surface.SetDrawColor(255, 255, 255, 120)
	surface.DrawRect(1, 1, w - 2, 1)
	surface.DrawRect(1, 1, 1, h - 2)
	surface.SetDrawColor(0, 0, 0, 40)
	surface.DrawOutlinedRect(0, 0, w, h, 1)
	surface.SetDrawColor(0, 0, 0, 14)
	surface.DrawRect(w - 2, 1, 1, h - 2)
	surface.DrawRect(1, h - 2, w - 2, 1)

	-- the print: square, set in by a thin border all round, the strip below
	local b = math.floor(w * 0.06)
	local pw = w - b * 2
	local ph = math.min(pw, math.floor(h * 0.7))
	local px, py = b, b
	PolaroidPhoto(card, card.avatar or card.portrait, s, px, py, pw, ph)
	-- vignette and a faint static gloss across the film
	for i = 0, 9 do
		surface.SetDrawColor(0, 0, 0, 7)
		surface.DrawOutlinedRect(px + i * 2, py + i * 2, pw - i * 4, ph - i * 4, 2)
	end
	surface.SetDrawColor(255, 255, 255, 10)
	for i = 0, math.floor(pw * 0.25) do
		local x1 = px + pw * 0.35 + i
		surface.DrawLine(x1, py, x1 - ph * 0.45, py + ph)
	end

	-- the strip
	local top = py + ph
	local stripH = h - top
	local name = Fit(s and s.name or NameOf(ply), hand, pw * 0.96)
	local ink = Color(28, 30, 52, 235)
	surface.SetFont(hand)
	local nw, nh = surface.GetTextSize(name)
	local ny = top + stripH * 0.42
	-- written a touch crooked, per card
	local m = Matrix()
	m:Translate(Vector(w / 2, ny, 0))
	m:Rotate(Angle(0, ((card.slot % 5) - 2) * 0.9, 0))
	cam.PushModelMatrix(m, true)
		draw.SimpleText(name, hand, 0, 0, ink, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		-- a traitor's name is underlined twice in red
		if s and s.traitor then
			surface.SetDrawColor(150, 26, 26, 210)
			surface.DrawRect(-nw / 2, nh * 0.42, nw, 2)
			surface.DrawRect(-nw / 2 + nw * 0.06, nh * 0.42 + 5, nw * 0.86, 1)
		end
	cam.PopModelMatrix()

	-- a short line underneath, in the same pen, smaller
	if s then
		local bits = {}
		bits[#bits + 1] = s.kills .. (s.kills == 1 and " kill" or " kills")
		if not BoardMode() then bits[#bits + 1] = s.alive and "made it" or (s.suicide and "by their own hand" or "didn't make it") end
		if s.traitor then bits[#bits + 1] = "traitor" elseif card.mvp then bits[#bits + 1] = "mvp" end
		draw.SimpleText(Fit(table.concat(bits, " - "), small, pw), small, w / 2, ny + nh * 0.62, Color(ink.r, ink.g, ink.b, 190), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	end
	-- the date-stamp in the corner: the round's length
	if RE.duration then
		local sec = math.max(0, math.floor(RE.duration))
		draw.SimpleText(string.format("%d:%02d", math.floor(sec / 60), sec % 60), "FracRE_M_Label", w - b, h - b * 0.6, Color(120, 112, 100, 160), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
	end

	-- dead: a marker cross in the photo's corner, not a stamp
	if s and not s.alive and not BoardMode() then
		local cs = pw * 0.12
		local cx, cy = px + pw - cs * 1.2, py + cs * 1.2
		surface.SetDrawColor(150, 26, 26, 220)
		for k = -1, 1 do
			surface.DrawLine(cx - cs / 2 + k, cy - cs / 2, cx + cs / 2 + k, cy + cs / 2)
			surface.DrawLine(cx + cs / 2 + k, cy - cs / 2, cx - cs / 2 + k, cy + cs / 2)
		end
	end

	-- hover gloss
	local hk = math.Clamp(card.hov or 0, 0, 1)
	if hk > 0.02 then
		local cx2 = ((card.hoverU or 0.5) * 1.4 - 0.2) * w
		local band = math.floor(w * 0.22)
		for i = -band, band do
			local f = 1 - math.abs(i) / band
			surface.SetDrawColor(255, 255, 255, 22 * f * f * hk)
			SheenAt(w, h, cx2 + i - h * 0.25, cx2 + i + h * 0.25)
		end
	end
	if card.mvp and card.flipDoneAt then
		local k = (now - card.flipDoneAt - 0.1) / 0.7
		if k > 0 and k < 1 then
			local sx = (w + h) * k - h
			local band = math.floor(w * 0.1)
			for i = 0, band do
				surface.SetDrawColor(255, 255, 255, 70 * (1 - math.abs(i - band / 2) / (band / 2)))
				SheenAt(w, h, sx + i, sx + i + h * 0.5)
			end
		end
	end
end

-- the "card" style: a proper playing card. Black face, rounded corners, a
-- framed picture window, the name on a banner, big numbers in boxes.
local function CardRounded(x, y, w, h, r, col)
	draw.RoundedBox(math.floor(r), math.floor(x), math.floor(y), math.ceil(w), math.ceil(h), col)
end
local function DrawFrontCard(card, w, h, now)
	local ply = card.ply
	local s = StatsOf(ply)
	local L = card.size == "L"
	local F = L and { name = "FracRE_L_Name", nick = "FracRE_L_Nick", tag = "FracRE_L_Tag", label = "FracRE_L_Label", num = "FracRE_L_CardNum" }
		or { name = "FracRE_M_Name", nick = "FracRE_M_Nick", tag = "FracRE_M_Tag", label = "FracRE_M_Label", num = "FracRE_M_CardNum" }
	local r = math.max(4, w * 0.055)
	local traitor = s and (s.traitor or s.roleRed)
	local accent = traitor and Color(150, 28, 28) or Color(235, 235, 235)

	-- body: white edge, black face, a fine inner rule
	CardRounded(0, 0, w, h, r, Color(236, 234, 228))
	local e = math.max(3, math.floor(w * 0.035))
	CardRounded(e, e, w - e * 2, h - e * 2, r * 0.7, Color(14, 14, 15))
	local i1 = e + math.max(3, math.floor(w * 0.02))
	surface.SetDrawColor(accent.r, accent.g, accent.b, 70)
	surface.DrawOutlinedRect(i1, i1, w - i1 * 2, h - i1 * 2, 1)
	-- faint diagonal pattern on the face
	surface.SetDrawColor(255, 255, 255, 5)
	for x = -h, w, math.max(6, math.floor(w * 0.03)) do
		SheenAt(w, h, x, x + h * 0.6)
	end

	local pad = i1 + math.floor(w * 0.04)
	local iw = w - pad * 2

	-- header: name, the role's initial in a diamond at the right
	surface.SetFont(F.name)
	local _, nh = surface.GetTextSize("A")
	local hy = pad
	local dia = nh * 0.38
	local dx, dy = w - pad - dia, hy + nh / 2
	draw.NoTexture()
	surface.SetDrawColor(accent.r, accent.g, accent.b, 255)
	surface.DrawPoly({ { x = dx, y = dy - dia }, { x = dx + dia, y = dy }, { x = dx, y = dy + dia }, { x = dx - dia, y = dy } })
	local role = s and (s.roleName or (s.traitor and "Traitor" or (s.gunner and "Hero" or "Bystander"))) or ""
	draw.SimpleText(string.sub(role, 1, 1), F.label, dx, dy, traitor and Color(240, 240, 240) or Color(14, 14, 15), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(Fit(s and s.name or NameOf(ply), F.name, iw - dia * 3), F.name, pad, hy, Color(242, 242, 242), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

	-- the picture window
	local wy = hy + nh * 1.1
	local wh = math.floor(math.min(iw, h * 0.5))
	surface.SetDrawColor(30, 30, 32, 255)
	surface.DrawRect(pad, wy, iw, wh)
	local pic = card.avatar or card.portrait
	if pic then
		surface.SetMaterial(pic)
		surface.SetDrawColor(255, 255, 255, 255)
		-- cover-crop the square picture into the window
		local u0 = (1 - math.min(1, iw / wh)) / 2
		local v0 = (1 - math.min(1, wh / iw)) / 2
		surface.DrawTexturedRectUV(pad, wy, iw, wh, u0, v0, 1 - u0, 1 - v0)
		draw.NoTexture()
	end
	if s and not s.alive and not BoardMode() then
		surface.SetDrawColor(0, 0, 0, 120)
		surface.DrawRect(pad, wy, iw, wh)
		surface.SetDrawColor(230, 230, 230, 130)
		for _, ln in ipairs(card.cracks) do
			for i = 1, #ln - 1 do
				surface.DrawLine(pad + ln[i][1] * iw, wy + ln[i][2] * wh, pad + ln[i + 1][1] * iw, wy + ln[i + 1][2] * wh)
			end
		end
	end
	for i = 0, 3 do
		surface.SetDrawColor(0, 0, 0, 90 * (1 - i / 4))
		surface.DrawOutlinedRect(pad + i, wy + i, iw - i * 2, wh - i * 2, 1)
	end
	surface.SetDrawColor(accent.r, accent.g, accent.b, 200)
	surface.DrawOutlinedRect(pad - 2, wy - 2, iw + 4, wh + 4, 1)
	if card.mvp then
		surface.SetFont(F.tag)
		local tw, th = surface.GetTextSize("MVP")
		local tp = math.floor(pad * 0.25)
		surface.SetDrawColor(240, 240, 240, 255)
		surface.DrawRect(pad + tp, wy + tp, tw + tp * 2, th + tp * 0.6)
		draw.SimpleText("MVP", F.tag, pad + tp * 2, wy + tp * 1.3, Color(14, 14, 15), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end

	-- the type line: role and fate, between rules
	local ty = wy + wh + pad * 0.45
	surface.SetFont(F.label)
	local _, lh = surface.GetTextSize("A")
	local typeLine = string.upper(role)
	if s and not BoardMode() then typeLine = typeLine .. "   /   " .. (s.alive and "SURVIVED" or (s.suicide and "SUICIDE" or "DECEASED")) end
	draw.SimpleText(Fit(typeLine, F.label, iw), F.label, w / 2, ty, Color(200, 200, 200), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	surface.SetDrawColor(255, 255, 255, 40)
	surface.DrawRect(pad, ty + lh + pad * 0.3, iw, 1)
	ty = ty + lh + pad * 0.7

	-- three numbers in boxes
	if s then
		local cells = {
			{ "KILLS", tostring(s.kills) },
			{ "ACC", s.shots > 0 and string.format("%.0f%%", s.hits / s.shots * 100) or "-" },
			{ "DMG", tostring(math.Round(s.dealt or 0)) },
		}
		surface.SetFont(F.num)
		local _, vh = surface.GetTextSize("0")
		local gap = math.floor(pad * 0.35)
		local cw = (iw - gap * 2) / 3
		local ch = vh + lh + pad * 0.5
		if ty + ch < h - pad - lh * 1.4 then
			for i, c in ipairs(cells) do
				local cx = pad + (i - 1) * (cw + gap)
				surface.SetDrawColor(255, 255, 255, 14)
				surface.DrawRect(cx, ty, cw, ch)
				surface.SetDrawColor(255, 255, 255, 45)
				surface.DrawOutlinedRect(cx, ty, cw, ch, 1)
				draw.SimpleText(Fit(c[2], F.num, cw - 4), F.num, cx + cw / 2, ty + pad * 0.15, Color(245, 245, 245), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
				draw.SimpleText(c[1], F.label, cx + cw / 2, ty + ch - pad * 0.15, Color(150, 150, 150), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
			end
			ty = ty + ch + pad * 0.4
		end
		-- flavour text: the weapon, or who did it
		local flavour
		if not s.alive and s.killedBy ~= "" and not BoardMode() then flavour = "Killed by " .. s.killedBy
		elseif s.favName ~= "" then flavour = "Carried " .. s.favName end
		if flavour and ty + lh < h - pad - lh * 1.4 then
			draw.SimpleText(Fit(flavour, F.nick, iw), F.nick, w / 2, ty, Color(170, 170, 170), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end
	end

	-- footer: steam name left, round length right
	local fy = h - pad * 0.85
	local nick = s and s.nick or (IsValid(ply) and ply:Nick()) or ""
	draw.SimpleText(Fit(nick, F.label, iw * 0.7), F.label, pad, fy, Color(120, 120, 120), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
	if RE.duration then
		local sec = math.max(0, math.floor(RE.duration))
		draw.SimpleText(string.format("%d:%02d", math.floor(sec / 60), sec % 60), F.label, w - pad, fy, Color(120, 120, 120), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
	end

	-- foil: the light follows the cursor, the MVP card gets one pass
	local hk = math.Clamp(card.hov or 0, 0, 1)
	if hk > 0.02 then
		local cx2 = ((card.hoverU or 0.5) * 1.4 - 0.2) * w
		local band = math.floor(w * 0.22)
		for i = -band, band do
			local f = 1 - math.abs(i) / band
			surface.SetDrawColor(255, 255, 255, 18 * f * f * hk)
			SheenAt(w, h, cx2 + i - h * 0.25, cx2 + i + h * 0.25)
		end
	end
	if card.mvp and card.flipDoneAt then
		local k = (now - card.flipDoneAt - 0.1) / 0.7
		if k > 0 and k < 1 then
			local sx = (w + h) * k - h
			local band = math.floor(w * 0.1)
			for i = 0, band do
				surface.SetDrawColor(255, 255, 255, 60 * (1 - math.abs(i - band / 2) / (band / 2)))
				SheenAt(w, h, sx + i, sx + i + h * 0.5)
			end
		end
	end
end

-- black paper corners holding a photo into an album page
local function PhotoCorners(x, y, s, sz)
	draw.NoTexture()
	local o = sz * 0.22
	for _, k in ipairs({ { x, y, 1, 1 }, { x + s, y, -1, 1 }, { x, y + s, 1, -1 }, { x + s, y + s, -1, -1 } }) do
		local cx, cy, dx, dy = k[1], k[2], k[3], k[4]
		local p = {
			{ x = cx - dx * o, y = cy - dy * o },
			{ x = cx + dx * sz, y = cy - dy * o },
			{ x = cx - dx * o, y = cy + dy * sz },
		}
		if dx * dy < 0 then p[2], p[3] = p[3], p[2] end
		surface.SetDrawColor(0, 0, 0, 60)
		surface.DrawPoly({ { x = p[1].x + 2, y = p[1].y + 2 }, { x = p[2].x + 2, y = p[2].y + 2 }, { x = p[3].x + 2, y = p[3].y + 2 } })
		surface.SetDrawColor(22, 22, 22, 250)
		surface.DrawPoly(p)
	end
end

-- the side you see when a card is clicked: a big picture and everything we know
local function DrawPhoto(card, w, h)
	local ply = card.ply
	local s = StatsOf(ply)
	local pad = math.floor(w * 0.055)
	if CardStyle() then
		local sz = card.size
		card.size = "L"
		DrawFrontCard(card, w, h, RealTime())
		card.size = sz
		return
	end
	local pol = Polaroid()

	-- paper, a touch darker towards the bottom, grain, a hairline inset
	if pol then PolaroidPaper(card, w, h) else
	surface.SetDrawColor(PAPER)
	surface.DrawRect(0, 0, w, h)
	for i = 0, 9 do
		surface.SetDrawColor(60, 45, 20, i * 1.4)
		surface.DrawRect(0, h * 0.5 + i * h * 0.05, w, math.ceil(h * 0.05))
	end
	for _, g in ipairs(card.grain or {}) do
		if g[4] then surface.SetDrawColor(80, 60, 30, g[3]) else surface.SetDrawColor(255, 255, 255, g[3] * 2) end
		surface.DrawRect(g[1] * w, g[2] * h, 1, 1)
	end
	surface.SetDrawColor(0, 0, 0, 35)
	surface.DrawOutlinedRect(0, 0, w, h, 1)
	surface.SetDrawColor(0, 0, 0, 16)
	surface.DrawOutlinedRect(pad * 0.35, pad * 0.35, w - pad * 0.7, h - pad * 0.7, 1)
	end

	-- the photo, held in by corners (a polaroid: an even white border round it)
	local pw = math.min(w - pad * 2, math.floor(h * 0.5))
	local px, py = math.floor((w - pw) / 2), pad
	if pol then py = math.min(px, math.floor(pad * 1.4)) end
	local pic
	if card.showLook then pic = card.full or card.portrait or card.avatar
	else pic = card.avatar or card.portrait end
	if pol then PolaroidPhoto(card, pic, s, px, py, pw, pw) else
	surface.SetDrawColor(20, 20, 22, 255)
	surface.DrawRect(px, py, pw, pw)
	if pic then
		surface.SetMaterial(pic)
		surface.SetDrawColor(255, 255, 255, 255)
		surface.DrawTexturedRect(px, py, pw, pw)
		draw.NoTexture()
	end
	if s and not s.alive and not BoardMode() then
		surface.SetDrawColor(0, 0, 0, 90)
		surface.DrawRect(px, py, pw, pw)
		surface.SetDrawColor(235, 235, 235, 150)
		for _, ln in ipairs(card.cracks) do
			for i = 1, #ln - 1 do
				surface.DrawLine(px + ln[i][1] * pw, py + ln[i][2] * pw, px + ln[i + 1][1] * pw, py + ln[i + 1][2] * pw)
			end
		end
	end
	for i = 0, 6 do
		surface.SetDrawColor(0, 0, 0, 80 * (1 - i / 7))
		surface.DrawOutlinedRect(px + i, py + i, pw - i * 2, pw - i * 2, 1)
	end
	PhotoCorners(px, py, pw, math.floor(pw * 0.075))
	end

	-- role tag on the photo
	local role = s and (s.roleName and string.upper(s.roleName) or (s.traitor and "TRAITOR" or (s.gunner and "HERO" or nil)))
	if (card.mvp or (RE.mvp and s == RE.mvp)) then role = role and (role .. "  /  MVP") or "MVP" end
	if role then
		surface.SetFont("FracRE_L_Tag")
		local tw, th = surface.GetTextSize(role)
		local tp = math.floor(pad * 0.4)
		local tx, ty0 = px + pw * 0.09, py + pw * 0.06
		if s and s.traitor then surface.SetDrawColor(120, 18, 18, 255) else surface.SetDrawColor(INK) end
		surface.DrawRect(tx, ty0, tw + tp * 2.4, th + tp)
		draw.SimpleText(role, "FracRE_L_Tag", tx + (tw + tp * 2.4) / 2, ty0 + (th + tp) / 2, PAPER, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	-- name, with short rules either side, and the Steam name in italics
	local ty = py + pw + pad * 0.6
	local nameFont = pol and "FracRE_L_Hand" or "FracRE_L_Name"
	local name = Fit(s and s.name or NameOf(ply), nameFont, w - pad * 4)
	draw.SimpleText(name, nameFont, w / 2, ty, pol and Color(30, 32, 48) or INK, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	surface.SetFont(nameFont)
	local nw, nh = surface.GetTextSize(name)
	local ry = math.floor(ty + nh * 0.55)
	local rl = math.min(pad * 1.6, (w - nw) / 2 - pad * 1.2)
	if rl > 4 and not pol then
		surface.SetDrawColor(0, 0, 0, 70)
		surface.DrawRect(w / 2 - nw / 2 - pad * 0.5 - rl, ry, rl, 1)
		surface.DrawRect(w / 2 + nw / 2 + pad * 0.5, ry, rl, 1)
	end
	local nick = s and s.nick or (IsValid(ply) and ply:Nick()) or ""
	draw.SimpleText(Fit("Steam: " .. nick, "FracRE_L_Nick", w - pad * 2), "FracRE_L_Nick", w / 2, ty + nh, INK_SOFT, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	surface.SetFont("FracRE_L_Nick")
	local _, kh = surface.GetTextSize("A")
	ty = ty + nh + kh + pad * 0.5
	-- a dotted rule
	surface.SetDrawColor(0, 0, 0, 60)
	for x = pad, w - pad, 6 do surface.DrawRect(x, ty, 2, 1) end
	ty = ty + pad * 0.5

	if not s then
		draw.SimpleText("No record of this round", "FracRE_L_Text", w / 2, ty + pad, INK_SOFT, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	else
		-- details, two columns split by a hairline: small label over the value
		local cells = {
			{ "KILLS", tostring(s.kills) },
			{ "ACCURACY", s.shots > 0 and string.format("%.0f%%  (%d/%d)", s.hits / s.shots * 100, s.hits, s.shots) or "no shots" },
			{ "DAMAGE DEALT", tostring(s.dealt or 0) },
			{ "DAMAGE TAKEN", tostring(s.taken or 0) },
			{ "FAVOURITE WEAPON", s.favName ~= "" and s.favName or "none" },
			{ "FATE", FateText(s) },
		}
		if BoardMode() then table.remove(cells) end -- everyone respawns: no fate
		if RE.isHmcd ~= false then
			local k = math.Round(s.karma or 0)
			cells[#cells + 1] = { "KARMA", (k > 0 and "+" or "") .. k }
		end
		surface.SetFont("FracRE_Z_Label")
		local _, lh = surface.GetTextSize("A")
		surface.SetFont("FracRE_Z_Value")
		local _, vh = surface.GetTextSize("A")
		local colW = (w - pad * 2) / 2
		local rowH = lh + vh + pad * 0.45
		local rows = 0
		for i, c in ipairs(cells) do
			local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
			local cx = pad + col * colW + (col == 1 and pad * 0.5 or 0)
			local cy = ty + row * rowH
			if cy + lh + vh > h - pad * 1.6 then break end
			rows = row + 1
			draw.SimpleText(c[1], "FracRE_Z_Label", cx, cy, INK_SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText(Fit(c[2], "FracRE_Z_Value", colW - pad * 0.9), "FracRE_Z_Value", cx, cy + lh, INK, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
		surface.SetDrawColor(0, 0, 0, 30)
		surface.DrawRect(math.floor(w / 2), ty, 1, rows * rowH - pad * 0.4)

		-- the fate stamped across the photo's corner
		local txt = s.alive and "SURVIVED" or (s.suicide and "SUICIDE" or "DECEASED")
		local col = s.alive and Color(40, 105, 60, 190) or Color(150, 28, 28, 200)
		surface.SetFont("FracRE_L_Stamp")
		local sw2, sh2 = surface.GetTextSize(txt)
		if not BoardMode() then Stamp(txt, "FracRE_L_Stamp", px + pw - sw2 * 0.5, py + pw - sh2 * 0.6, -8 + (card.slot % 5) - 2, col) end

		-- written along the bottom, like the back of a print
		local roleTxt = s.roleName or (s.traitor and "Traitor" or (s.gunner and "Hero" or "Bystander"))
		draw.SimpleText(roleTxt, "FracRE_L_Nick", pad, h - pad * 0.6, INK_SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
		if RE.duration then
			local sec = math.max(0, math.floor(RE.duration))
			draw.SimpleText(string.format("%d:%02d", math.floor(sec / 60), sec % 60), "FracRE_L_Nick", w - pad, h - pad * 0.6, INK_SOFT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
		end
	end

	-- tape holding it up
	if not pol then Tape(w / 2 + ((card.slot % 3) - 1) * w * 0.05, 0, w * 0.3, h * 0.04, ((card.slot % 5) - 2) * 1.4) end

	-- hovering: a soft light slides across with the cursor
	local hk = math.Clamp(card.hov or 0, 0, 1)
	if hk > 0.02 then
		local cx2 = ((card.hoverU or 0.5) * 1.4 - 0.2) * w
		local band = math.floor(w * 0.2)
		for i = -band, band, 2 do
			local f = 1 - math.abs(i) / band
			surface.SetDrawColor(255, 255, 255, 30 * f * f * hk)
			SheenAt(w, h, cx2 + i - h * 0.2, cx2 + i + h * 0.2)
			SheenAt(w, h, cx2 + i + 1 - h * 0.2, cx2 + i + 1 + h * 0.2)
		end
	end
end-- a card at x, y (its centre); sx = horizontal squash for the flip, face(card, w, h)
local function DrawCardRaw(card, x, y, w, h, rot, sx, lift, face, shadow)
	-- dead players' cards are torn (decided once their stats are in)
	if card.tear == nil then
		local s = StatsOf(card.ply)
		if s then card.tear = (not s.alive and not BoardMode()) and TearShape() or false end
	end
	if shadow ~= false then
		-- soft shadow: a few offset layers, further out the higher the card is lifted
		local sl = 1 + (card.hov or 0) * 1.6
		for i = 3, 1, -1 do
			local m0 = Matrix()
			m0:Translate(Vector(x + w * 0.012 * i * lift * sl, y + h * 0.016 * i * lift * sl, 0))
			m0:Rotate(Angle(0, rot, 0))
			m0:Scale(Vector(math.max(sx, 0.001) * lift, lift, 1))
			m0:Translate(Vector(-w / 2, -h / 2, 0))
			cam.PushModelMatrix(m0, true)
				TornMask(card, w, h, function()
					surface.SetDrawColor(0, 0, 0, 55 / math.sqrt(sl))
					surface.DrawRect(0, 0, w, h)
				end)
			cam.PopModelMatrix()
		end
	end
	local m = Matrix()
	m:Translate(Vector(x, y, 0))
	m:Rotate(Angle(0, rot, 0))
	m:Scale(Vector(math.max(sx, 0.001) * lift, lift, 1))
	m:Translate(Vector(-w / 2, -h / 2, 0))
	cam.PushModelMatrix(m, true)
		local dim = card.dim
		local ok, err = pcall(TornMask, card, w, h, function()
			face(card, w, h)
			if dim and dim > 0.005 then
				surface.SetDrawColor(0, 0, 0, 255 * dim)
				surface.DrawRect(0, 0, w, h)
			end
		end, function() DrawTearEdges(card, w, h) end)
	cam.PopModelMatrix()
	if not ok then error(err, 0) end
end

-- hover: a springy lift that overshoots a touch and settles
local function HoverSpring(c, target)
	local dt = math.min(FrameTime(), 0.05)
	c.hovV = (c.hovV or 0) + ((target - c.hov) * 170 - (c.hovV or 0) * 14) * dt
	c.hov = c.hov + c.hovV * dt
end

-- the front in whichever look the player picked
local function DrawFrontStyled(c, w, h, now)
	if Polaroid() then DrawFrontPolaroid(c, w, h, now) elseif CardStyle() then DrawFrontCard(c, w, h, now) else DrawFront(c, w, h, now) end
end

-- draws a card at x, y with rotation / scale; flip 0..1 (0.5 = edge-on)
local function DrawCard(card, x, y, w, h, rot, scale, flip, now, shadow)
	local sx = math.abs(math.cos(flip * math.pi)) * (card.turn or 1)
	local lift = scale * (1 + math.sin(flip * math.pi) * 0.06)
	card.dX, card.dY, card.dW, card.dH, card.dRot = x, y, w * scale, h * scale, rot
	DrawCardRaw(card, x, y, w, h, rot, sx, lift, flip >= 0.5 and function(c, cw, ch) DrawFrontStyled(c, cw, ch, now) end or DrawBack, shadow)
end

---------------------------------------------------------------------------
-- summary lines
---------------------------------------------------------------------------
local function Duration(sec)
	sec = math.max(0, math.floor(sec or 0))
	return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

-- modes without traitors: who made it, who did the most damage
local function GenericLines()
	local lines = {}
	if RE.modeName and RE.modeName ~= "" then lines[#lines + 1] = string.upper(RE.modeName) .. " IS OVER" end
	local alive = {}
	for _, s in ipairs(RE.list or {}) do
		if s.alive and IsValid(s.ply) then alive[#alive + 1] = string.upper(s.name or NameOf(s.ply)) end
	end
	if #alive == 0 then
		lines[#lines + 1] = "NOBODY MADE IT OUT"
	elseif #alive == 1 then
		lines[#lines + 1] = alive[1] .. " WAS THE LAST ONE STANDING"
	elseif #alive <= 3 then
		lines[#lines + 1] = table.concat(alive, ", ", 1, #alive - 1) .. " AND " .. alive[#alive] .. " SURVIVED"
	else
		lines[#lines + 1] = #alive .. " SURVIVED"
	end
	if RE.mvp and RE.mvp.kills > 0 then
		lines[#lines + 1] = "MOST KILLS: " .. string.upper(RE.mvp.name or "") .. " (" .. RE.mvp.kills .. ")"
	end
	return lines
end

local function Ordinal(n)
	local s = (n % 100 >= 11 and n % 100 <= 13) and "TH" or ({ "ST", "ND", "RD" })[n % 10] or "TH"
	return n .. s
end
local function SummaryLines(traitors)
	local bm = BoardMode()
	if bm then
		local B = Board()
		local game = bm == "brawl" and "THE BRAWL" or "GUN GAME"
		local lines = {}
		local win = B and B.winner
		if IsValid(win) then
			local ws = StatsOf(win)
			lines[1] = string.upper(ws and ws.name or NameOf(win)) .. " WON " .. game
		else
			lines[1] = game .. " IS OVER"
		end
		lines[#lines + 1] = "ROUND DURATION = " .. Duration(RE.duration)
		if B then
			for i, r in ipairs(B.rows) do
				if r.ply == LocalPlayer() then
					lines[#lines + 1] = "YOUR PLACE = " .. Ordinal(i) .. " OF " .. #B.rows
					break
				end
			end
		end
		return lines
	end
	-- fractured: Hide and Seek has its own result (cl_hideandseek sets it)
	local hns = hg.HNSResult
	if hns and hns.time and CurTime() - hns.time < 60 then
		local lines = {}
		if hns.winner == 1 then
			lines[1] = "THE HIDERS SURVIVED UNTIL THE END"
		elseif hns.winner == 0 then
			lines[1] = "THE SEEKERS FOUND EVERY HIDER"
		else
			lines[1] = "NOBODY MADE IT OUT"
		end
		if hns.mine ~= nil then lines[#lines + 1] = hns.mine and "YOUR TEAM WON" or "YOUR TEAM LOST" end
		if Fresh() then
			local alive = {}
			for _, s in ipairs(RE.list or {}) do
				if s.alive and IsValid(s.ply) and s.ply:Team() == 1 then alive[#alive + 1] = string.upper(s.name or NameOf(s.ply)) end
			end
			if #alive > 0 and #alive <= 3 then
				lines[#lines + 1] = "STILL HIDDEN: " .. table.concat(alive, ", ")
			elseif #alive > 3 then
				lines[#lines + 1] = #alive .. " HIDERS STILL HIDDEN"
			end
			if RE.mvp and RE.mvp.kills > 0 then
				lines[#lines + 1] = "MOST FOUND: " .. string.upper(RE.mvp.name or "") .. " (" .. RE.mvp.kills .. ")"
			end
			lines[#lines + 1] = "ROUND DURATION = " .. Duration(RE.duration)
		end
		return lines
	end
	if Fresh() and RE.isHmcd == false then
		local lines = GenericLines()
		lines[#lines + 1] = "ROUND DURATION = " .. Duration(RE.duration)
		lines[#lines + 1] = "CASUALTIES = " .. (RE.casualties or 0)
		local me = StatsOf(LocalPlayer())
		if me then
			lines[#lines + 1] = "DAMAGE DEALT = " .. me.dealt
			lines[#lines + 1] = "DAMAGE RECEIVED = " .. me.taken
		end
		return lines
	end
	local lines = {}
	local names, anyAlive, killers, suicide = {}, false, {}, false
	for _, t in ipairs(traitors) do
		if IsValid(t) then
			names[#names + 1] = string.upper(NameOf(t))
			local s = StatsOf(t)
			local alive = s and s.alive or (not s and t:Alive())
			if alive then anyAlive = true end
			if s and not s.alive then
				if s.suicide then suicide = true
				elseif s.killedBy ~= "" then killers[#killers + 1] = string.upper(s.killedBy) end
			end
		end
	end
	local who = #names > 1 and ("THE TRAITORS, " .. table.concat(names, " AND ") .. ",") or (#names == 1 and ("THE TRAITOR, " .. names[1] .. ",") or nil)
	if not who then
		lines[#lines + 1] = "THERE WAS NO TRAITOR"
	else
		local innocentsAlive = false
		local isT = {}
		for _, t in ipairs(traitors) do isT[t] = true end
		for _, ply in player.Iterator() do
			if ply:Team() ~= TEAM_SPECTATOR and not isT[ply] then
				local s = StatsOf(ply)
				if (s and s.alive) or (not s and ply:Alive()) then innocentsAlive = true end
			end
		end
		if not anyAlive then
			lines[#lines + 1] = who .. (#names > 1 and " HAVE BEEN KILLED" or " HAS BEEN KILLED")
			if #killers > 0 then
				lines[#lines + 1] = table.concat(killers, " AND ") .. " KILLED THE TRAITOR" .. (#names > 1 and "S" or "")
			elseif suicide then
				lines[#lines + 1] = "THE TRAITOR TOOK THEIR OWN LIFE"
			end
		elseif not innocentsAlive then
			lines[#lines + 1] = who .. " KILLED EVERYONE"
		else
			lines[#lines + 1] = who .. (#names > 1 and " GOT AWAY" or " GOT AWAY")
		end
	end
	if Fresh() then
		lines[#lines + 1] = "ROUND DURATION = " .. Duration(RE.duration)
		lines[#lines + 1] = "CASUALTIES = " .. (RE.casualties or 0)
		local me = StatsOf(LocalPlayer())
		if me then
			local k = math.Round(me.karma or 0)
			lines[#lines + 1] = (k < 0 and "KARMA LOST = " or "KARMA GAINED = ") .. math.abs(k)
			lines[#lines + 1] = "DAMAGE DEALT = " .. me.dealt
			lines[#lines + 1] = "DAMAGE RECEIVED = " .. me.taken
		end
	end
	return lines
end

---------------------------------------------------------------------------
-- the screen
---------------------------------------------------------------------------
local function CloseScreen(pnl, instant)
	if not IsValid(pnl) or pnl.Closing then return end
	pnl.Closing = true
	pnl:SetMouseInputEnabled(false)
	pnl:SetKeyboardInputEnabled(false)
	local UI = hg.settingsUI
	if UI and UI.Music and UI.Music.current == "roundend" then UI.Music.Stop() end
	if instant then pnl:Remove() return end
	pnl:AlphaTo(0, 0.4, 0, function() if IsValid(pnl) then pnl:Remove() end end)
end

-- the round doesn't cut straight to the screen: a beat to see the last death,
-- the world fades to black, then the screen fades up out of the black
local OpenRoundEndNow
local RE_HOLD, RE_FADE, RE_REVEAL = 1.1, 0.8, 0.7
local reTransition
hook.Add("HUDPaint", "FracRoundEndTransition", function()
	local tr = reTransition
	if not tr then return end
	local now = RealTime()
	local k
	if now < tr.fadeAt then k = 0
	elseif now < tr.openAt then k = (now - tr.fadeAt) / RE_FADE
	else k = 1 end
	k = k * k * (3 - 2 * k)
	surface.SetDrawColor(0, 0, 0, 255 * k)
	surface.DrawRect(0, 0, ScrW(), ScrH())
	if now >= tr.openAt and not tr.opened then
		tr.opened = true
		OpenRoundEndNow(tr.traitors, tr.gunners)
	end
	-- the screen is fully up: the black can go
	if tr.opened and now >= tr.openAt + RE_REVEAL + 0.1 then reTransition = nil end
end)

-- the map vote wins over this screen: while it's up the round end stays shut
local function RTVUp()
	return zb and IsValid(zb.RTVMenuPanel)
end

function hg.CancelRoundEndScreen()
	reTransition = nil
	if IsValid(hg.FracRoundEndPanel) then CloseScreen(hg.FracRoundEndPanel, true) end
end

function hg.OpenRoundEndScreen(traitors, gunners)
	if RTVUp() then return end
	-- fractured: Hide and Seek's red "THE SEEKERS WIN" banner turns into its
	-- own round end (cl_roundend_hns.lua); the banner opens it when it hands off
	if hg.HNSRoundEndWanted and hg.HNSRoundEndWanted() and hg.HNSBannerPending and hg.HNSBannerPending() then return end
	if reTransition and not reTransition.opened then
		reTransition.traitors, reTransition.gunners = traitors, gunners
		return
	end
	local now = RealTime()
	reTransition = { traitors = traitors, gunners = gunners, fadeAt = now + RE_HOLD, openAt = now + RE_HOLD + RE_FADE }
end

OpenRoundEndNow = function(traitors, gunners)
	RE.openedAt = RealTime()
	if RTVUp() then reTransition = nil return end
	if hg.HNSRoundEndWanted and hg.HNSRoundEndWanted() and hg.OpenHNSRoundEnd then return hg.OpenHNSRoundEnd() end
	traitors = traitors or {}
	if IsValid(hg.FracRoundEndPanel) then hg.FracRoundEndPanel:Remove() end

	local W, H = ScrW(), ScrH()
	local pnl = vgui.Create("EditablePanel")
	hg.FracRoundEndPanel = pnl
	hmcdEndMenu = pnl -- other code still looks for the old name
	pnl:SetSize(W, H)
	pnl:SetPos(0, 0)
	pnl:MakePopup()
	pnl:SetKeyboardInputEnabled(false)
	pnl.OpenTime = RealTime()
	pnl.Close = function(self) CloseScreen(self) end
	pnl.OnRemove = function() ForgetAvatars() end

	local UI = hg.settingsUI
	if UI and UI.ApplyBackground then
		UI.ApplyBackground(pnl)
		pnl.OnMousePressed = nil
	end
	-- the round-end song takes over: whatever the world was playing (ambience,
	-- loops, fire, breathing...) is cut once. New game sounds are faded out by
	-- the menu music duck while it plays; the cards' own sounds are UI sounds and
	-- aren't touched. (If this also stops the song, the music loop restarts it.)
	if not (IsConCommandBlocked and IsConCommandBlocked("stopsound")) then
		RunConsoleCommand("stopsound")
	end
	if UI and UI.Music then UI.Music.Play("roundend") end
	timer.Simple(0.05, function() surface.PlaySound(SND.shuffle) end) -- after the stopsound

	-- sizes
	local bigW, bigH = U(500), U(760)
	local mvpW, mvpH = U(290), U(430)
	local stackW, stackH = U(250), U(370)
	local bigX, bigY = U(330), U(555)
	local rightX = U(1250)

	-- the two featured cards (rebuilt when stats arrive)
	local yours, mvpCard
	local stack = {}
	local stackIndex, stackPos = 1, 1
	local t0 = RealTime()

	local function BuildCards()
		local me = LocalPlayer()
		local hasMe = IsValid(me) and me:Team() ~= TEAM_SPECTATOR
		local mvp = Fresh() and RE.mvp and IsValid(RE.mvp.ply) and RE.mvp.ply or nil
		local B = BoardMode() and Board()
		if B and IsValid(B.winner) then mvp = B.winner end
		if hasMe and not yours then
			yours = NewCard(me, "Your Stats", "L", false)
			yours.dealAt, yours.flipAt = t0 + 0.6, t0 + 1.1
		end
		if yours then yours.mvp = (mvp == me) end
		if mvp and (not mvpCard or mvpCard.ply ~= mvp) then
			mvpCard = NewCard(mvp, BoardMode() and "Winner" or "MVP", "M", true)
			mvpCard.dealAt = math.max(RealTime(), t0 + 1.0)
			mvpCard.flipAt = mvpCard.dealAt + 0.55
		end
		-- the stack: everyone who played, the traitors first
		if #stack == 0 and Fresh() and not BoardMode() then
			local list = {}
			for _, s in ipairs(RE.list) do
				if IsValid(s.ply) and not (yours and s.ply == yours.ply) and not (mvpCard and s.ply == mvpCard.ply) then
					list[#list + 1] = s
				end
			end
			table.sort(list, function(a, b)
				if a.traitor ~= b.traitor then return a.traitor end
				return a.kills > b.kills
			end)
			for i, s in ipairs(list) do
				local c = NewCard(s.ply, nil, "M", RE.mvp == s)
				c.dealAt = math.max(RealTime(), t0 + 1.4) + (i - 1) * 0.12
				c.flipAt = c.dealAt + 0.45
				stack[#stack + 1] = c
			end
			stackIndex, stackPos = 1, 1
		end
	end
	BuildCards()
	pnl.OnStats = function() BuildCards() end

	-- the leaderboard's rows, each holding a card that opens when clicked
	local boardCards, boardOff, boardMax = {}, 0, 0
	local function BuildBoard()
		local B = BoardMode() and Board()
		if not B or #boardCards > 0 then return end
		local at = math.max(RealTime(), t0 + 1.2)
		for i, r in ipairs(B.rows) do
			if IsValid(r.ply) then
				local c = NewCard(r.ply, i == 1 and "Winner" or nil, "M", i == 1)
				c.row, c.rank = r, i
				c.dealAt = at + (#boardCards) * 0.07
				c.flipAt, c.flipDoneAt = c.dealAt, c.dealAt
				boardCards[#boardCards + 1] = c
			end
		end
	end
	BuildBoard()
	pnl.OnBoard = function()
		mvpCard = nil
		BuildCards()
		boardCards = {} -- real results replace a kills-only stand-in
		BuildBoard()
	end

	-- summary lines, each decoding in turn
	local lineSc, lineText = {}, {}
	local function RefreshLines()
		local lines = SummaryLines(traitors)
		local function Sc(text, delay)
			local sc = hg.FracScramble and hg.FracScramble(text) or { text = text }
			if hg.FracScrambleStart then hg.FracScrambleStart(sc, delay, 0.5) end
			return sc
		end
		for i, text in ipairs(lines) do
			if lineText[i] ~= text then
				lineText[i] = text
				local delay = math.max(0, t0 + 0.4 + i * 0.22 - RealTime())
				local p = string.find(text, " = ", 1, true)
				if p then
					lineSc[i] = { label = Sc(string.sub(text, 1, p - 1), delay), value = Sc(string.sub(text, p + 3), delay + 0.1) }
				else
					lineSc[i] = { head = Sc(text, delay) }
				end
			end
		end
		for i = #lines + 1, #lineText do lineText[i], lineSc[i] = nil, nil end
	end
	RefreshLines()

	local hovered
	local zoom = { card = nil, k = 0, target = 0 }
	-- the stack is a ring that turns as you scroll: the focused card in front,
	-- the others round the sides and behind, smaller and darker further back
	local CAR_STEP, CAR_R = 0.6, U(380)
	local function Wrap(off)
		local n = #stack
		if n >= 3 then off = ((off + n / 2) % n) - n / 2 end
		return off
	end
	local function CurIndex()
		local n = #stack
		if n == 0 then return 1 end
		return ((stackIndex - 1) % n) + 1
	end
	local function StackSlot(i)
		local off = Wrap(i - stackPos)
		local ang = math.Clamp(off * CAR_STEP, -math.pi, math.pi)
		local depth = math.cos(ang) -- 1 in front, -1 right behind
		local sc = 0.6 + 0.4 * depth
		local x = rightX + math.sin(ang) * CAR_R
		local y = U(790) - (1 - depth) * U(36)
		local turn = 0.3 + 0.7 * math.abs(depth) -- side cards seen edge-on-ish
		return x, y, sc, off, turn, depth
	end
	pnl.Think = function(self)
		if self.Decor and UI and UI.BackgroundPanel and UI.BackgroundPanel.Think then UI.BackgroundPanel.Think(self) end
		local now = RealTime()
		if not self.Closing and self:GetAlpha() < 255 then self:SetAlpha(255) end
		-- click-to-enlarge: flip over and grow, then back
		if zoom.card then
			zoom.k = math.Approach(zoom.k, zoom.target, FrameTime() / 0.55)
			if zoom.target == 0 and zoom.k <= 0 then zoom.card = nil end
		end
		RefreshLines()
		-- the mode's own results never came: rank everyone by kills from our stats
		if BoardMode() and #boardCards == 0 and not Board() and now - t0 > 4 and Fresh() and RE.list then
			local rows = {}
			for _, s in ipairs(RE.list) do
				if IsValid(s.ply) then rows[#rows + 1] = { ply = s.ply, name = s.nick, kills = s.kills or 0, stage = 0 } end
			end
			table.sort(rows, function(p, q) return p.kills > q.kills end)
			hg.FracRoundEndBoard(BoardMode(), rows[1] and rows[1].ply or NULL, rows)
		end
		-- the ring eases round to the chosen card over about half a second
		stackPos = stackPos + (stackIndex - stackPos) * (1 - math.exp(-math.min(FrameTime(), 0.1) * 5))
		if math.abs(stackIndex - stackPos) < 0.001 then stackPos = stackIndex end

		-- deal / flip sounds (only the first few of the stack, so it isn't a wall of noise)
		local function Sounds(c, loud)
			if not c then return end
			if not c.dealSnd and now >= c.dealAt then c.dealSnd = true if loud then surface.PlaySound(SND.deal) end end
			if not c.flipSnd and now >= c.flipAt + 0.15 then c.flipSnd = true if loud then surface.PlaySound(SND.flip) end end
			if not c.flipDoneAt and now >= c.flipAt + 0.32 then c.flipDoneAt = now end
		end
		Sounds(yours, true)
		Sounds(mvpCard, true)
		for i, c in ipairs(stack) do Sounds(c, i <= 4) end

		-- hover: featured cards, then the stack's focused / side cards
		local mx, my = self:CursorPos()
		local function Over(x, y, w, h) return math.abs(mx - x) <= w / 2 and math.abs(my - y) <= h / 2 end
		if zoom.card then
			hovered = nil
			self:SetCursor("hand")
		else
			local h2
			if mvpCard and mvpCard.x and mvpCard.flipDoneAt and Over(mvpCard.x, mvpCard.y, mvpW, mvpH) then h2 = mvpCard
			elseif yours and yours.x and yours.flipDoneAt and Over(yours.x, yours.y, bigW, bigH) then h2 = yours
			else
				for _, c in ipairs(boardCards) do
					local r = c.rowRect
					if r and mx >= r[1] and mx <= r[1] + r[3] and my >= r[2] and my <= r[2] + r[4] then h2 = c break end
				end
			end
			if not h2 then
				local best, bestD
				for i, c in ipairs(stack) do
					local x, y, sc, off, turn, depth = StackSlot(i)
					if c.flipDoneAt and math.abs(off * CAR_STEP) < 2.3 and Over(x, y, stackW * sc * turn, stackH * sc) and (not bestD or depth > bestD) then best, bestD = c, depth end
				end
				h2 = best
			end
			if h2 ~= hovered and h2 then surface.PlaySound(SND.select) end
			hovered = h2
			self:SetCursor(hovered and "hand" or "arrow")
		end

		local left = (RE.endTime or 0) - CurTime()
		if (RE.endTime and Fresh() and left < 1.2) or (zb and zb.ROUND_STATE == 1 and now - self.OpenTime > 3) then
			CloseScreen(self)
		end
	end

	local function Focus(i) -- with three or more the ring wraps round
		if #stack < 3 then i = math.Clamp(i, 1, math.max(#stack, 1)) end
		if i ~= stackIndex then
			stackIndex = i
			surface.PlaySound(SND.select)
		end
	end

	pnl.OnMouseWheeled = function(self, delta)
		if zoom.card then return true end
		local now = RealTime()
		if now < (self.nextWheel or 0) then return true end
		self.nextWheel = now + 0.38
		if #boardCards > 0 then
			boardOff = math.Clamp(boardOff - (delta > 0 and 1 or -1), 0, boardMax)
			surface.PlaySound(SND.select)
			return true
		end
		Focus(stackIndex - (delta > 0 and 1 or -1))
		return true
	end

	pnl.OnMousePressed = function(self, code)
		if code ~= MOUSE_LEFT then return end
		-- an enlarged card: the appearance button switches the picture, any
		-- other click puts it back
		if zoom.card and zoom.btn and zoom.target == 1 then
			local mx, my = self:CursorPos()
			local b = zoom.btn
			if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
				local c = zoom.card
				c.showLook = not c.showLook
				if c.showLook then QueueFull(c) end
				surface.PlaySound(SND.select)
				return
			end
		end
		if zoom.card then
			if zoom.target == 1 then
				zoom.target = 0
				surface.PlaySound(SND.flip)
			end
			return
		end
		if not hovered then return end
		-- side card in the stack: bring it to the front
		for i, c in ipairs(stack) do
			if c == hovered and i ~= CurIndex() then Focus(stackIndex + math.Round(Wrap(i - stackIndex))) return end
		end
		-- otherwise flip it over and bring it up close
		if hovered.dX then
			zoom.card, zoom.k, zoom.target = hovered, 0, 1
			hovered.showLook = false -- opens on their Steam picture
			surface.PlaySound(SND.flip)
		end
	end

	pnl.Paint = function(self, w, h)
		local now = RealTime()
		local age = now - self.OpenTime
		local a = Ease(age / RE_REVEAL)
		-- darken the world: lighter at the top, black at the bottom
		-- the backdrop: the menus' grey-to-black with drifting specks and scratch
		-- lines, the round's name huge and faint behind the cards, a light over
		-- your card, and a thin frame. The blurred world shows only while it fades in.
		if a < 1 then
			local blur = REBlurMat
			if blur and not blur:IsError() then
				surface.SetMaterial(blur)
				surface.SetDrawColor(255, 255, 255, 255)
				for i = 1, 3 do
					blur:SetFloat("$blur", i * 2.5)
					blur:Recompute()
					render.UpdateScreenEffectTexture()
					surface.DrawTexturedRect(0, 0, w, h)
				end
			end
		end
		surface.SetAlphaMultiplier(a)
		draw.NoTexture()
		-- grey light on the left that eases out to black before the middle.
		-- Worked out per pixel column with a fine ordered dither, so the steps
		-- between shades never line up into visible bands.
		DrawLeftGlow(w, h)
		if self.DrawSpecks and self.Decor then self:DrawSpecks(w, h, now) end

		-- the screen is cracked: spreads out from where it was hit as it opens
		if not self.ScreenCracks or not self.ScreenCracks.lines then self.ScreenCracks = ScreenCracks(w, h) end
		for _, s in ipairs(self.ScreenCracks.shards) do
			local reveal = (age - s.delay) * s.speed
			if reveal > s.d then
				surface.SetDrawColor(255, 255, 255, s.a * math.Clamp((reveal - s.d) / s.speed / 0.4, 0, 1))
				surface.DrawPoly(s.poly)
			end
		end
		for _, c in ipairs(self.ScreenCracks.lines) do
			local reveal = (age - c.delay) * c.speed
			if reveal > c.d then
				local k = math.Clamp((reveal - c.d) / (c.speed * 0.25), 0, 1)
				surface.SetDrawColor(0, 0, 0, c.a * 0.8 * k)
				surface.DrawLine(c.x1 + 1, c.y1 + 1, c.x2 + 1, c.y2 + 1)
				surface.SetDrawColor(235, 235, 235, c.a * k)
				surface.DrawLine(c.x1, c.y1, c.x2, c.y2)
			end
		end

		-- the round's name, very faint, drifting slowly
		local word = string.upper((RE.modeName and RE.modeName ~= "") and RE.modeName or "Fractured")
		-- Homicide names its kind on a second, smaller line (Fragile, Tension...)
		local sub
		if word == "HOMICIDE" then
			local hm = zb and zb.modes and zb.modes.hmcd
			local ty = hm and hm.Type
			if ty and ty ~= "" and ty ~= "standard" then
				sub = string.upper((hm.TypeNames and hm.TypeNames[ty]) or ty)
			end
		end
		-- both lines scroll slowly right to left and repeat, like the lit sign
		-- on the front of a bus. The font is 200px drawn scaled up (at 330px
		-- the engine drops wide letters); text clips before the matrix applies,
		-- so clipping is off while it draws.
		local function Marquee(text, cy, scale, speed, alpha)
			surface.SetFont("FracRE_Watermark")
			local tw, th = surface.GetTextSize(text)
			local gap = surface.GetTextSize("     ")
			local period = tw + gap
			local viewW = w / scale
			local off = (now * speed / scale) % period
			local m = Matrix()
			m:Translate(Vector(0, cy - th * scale / 2, 0))
			m:Scale(Vector(scale, scale, 1))
			local oldClip = DisableClipping(true)
			cam.PushModelMatrix(m, true)
				local x = -off
				while x < viewW do
					draw.SimpleText(text, "FracRE_Watermark", x, 0, Color(255, 255, 255, alpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
					x = x + period
				end
			cam.PopModelMatrix()
			DisableClipping(oldClip)
		end
		if sub then
			Marquee(word, h * 0.55, 1.65, U(38), 9)
			Marquee(sub, h * 0.55 + U(250), 0.75, U(60), 10)
		else
			Marquee(word, h * 0.6, 1.65, U(38), 9)
		end

		-- thin frame with corner ticks
		local m, tick = U(22), U(26)
		surface.SetDrawColor(255, 255, 255, 22)
		surface.DrawOutlinedRect(m, m, w - m * 2, h - m * 2, 1)
		surface.SetDrawColor(255, 255, 255, 120)
		for _, c in ipairs({ { m, m, 1, 1 }, { w - m, m, -1, 1 }, { m, h - m, 1, -1 }, { w - m, h - m, -1, -1 } }) do
			surface.DrawRect(c[3] > 0 and c[1] or c[1] - tick, c[4] > 0 and c[2] or c[2] - 1, tick, 1)
			surface.DrawRect(c[3] > 0 and c[1] or c[1] - 1, c[4] > 0 and c[2] or c[2] - tick, 1, tick)
		end
		local xmas = hg.Theme and hg.Theme.Christmas and hg.Theme.Christmas() and hg.Theme.DrawHolly
		if xmas then
			-- Christmas theme: baubles strung along the top of the frame,
			-- holly on two corners, and a greeting in the corner
			hg.Theme.DrawBaubleLine(m + tick + U(8), m, w - (m + tick + U(8)) * 2, a)
			hg.Theme.DrawHolly(m + U(4), m + U(4), U(30), a)
			hg.Theme.DrawHolly(w - m - U(4), h - m - U(4), U(30), a)
		end
		draw.SimpleText(xmas and "ROUND OVER  -  MERRY CHRISTMAS" or "ROUND OVER", "FracRE_Corner", m + U(10), h - m - U(8), Color(150, 150, 150, 160), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
		surface.SetAlphaMultiplier(1)		if self.DrawInk then self:DrawInk(now, age) end

		-- portraits are rendered here, outside any card matrix, a couple per frame
		local function Portrait(c)
			if c and now >= c.dealAt - 0.3 then
				QueueAvatar(c)
				if not IsValid(c.ply) or c.ply:IsBot() or not c.avatar then QueuePortrait(c) end
			end
		end
		Portrait(yours)
		Portrait(mvpCard)
		for _, c in ipairs(stack) do Portrait(c) end
		for _, c in ipairs(boardCards) do Portrait(c) end

		render.PushFilterMag(TEXFILTER.ANISOTROPIC)
		render.PushFilterMin(TEXFILTER.ANISOTROPIC)
		local oldClip = DisableClipping(true)
		-- everything between the filter push and pop runs protected, so an error
		-- can never leave the filters (or a stencil / matrix) pushed
		local drawOk, drawErr = pcall(function()

		-- summary, right side
		local function ScText(sc) return hg.FracScrambleText and hg.FracScrambleText(sc) or sc.text end
		local maxW = 2 * (w - U(50) - rightX)
		local colHalf = math.min(U(380), maxW / 2)
		local ly = U(56)
		local firstStat = true
		for i, entry in ipairs(lineSc) do
			local k = Ease((age - 0.4 - i * 0.22) / 0.4)
			local yo = (1 - k) * U(10)
			if entry.head then
				local text = ScText(entry.head)
				local font = "FracRE_Head"
				surface.SetFont(font)
				if surface.GetTextSize(lineText[i] or text) > maxW then font = "FracRE_HeadS" end
				surface.SetFont(font)
				local _, fh = surface.GetTextSize("A")
				if k > 0 then
					draw.SimpleText(Fit(text, font, maxW), font, rightX + 2, ly + yo + 2, Color(0, 0, 0, 160 * k * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
					draw.SimpleText(Fit(text, font, maxW), font, rightX, ly + yo, Color(245, 245, 245, 255 * k * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
				end
				ly = ly + fh + U(6)
			else
				if firstStat then
					firstStat = false
					ly = ly + U(18)
					local rk = Ease((age - 0.6) / 0.8)
					surface.SetDrawColor(255, 255, 255, 70 * rk * a)
					surface.DrawRect(rightX - colHalf * rk, ly, colHalf * 2 * rk, 1)
					ly = ly + U(8)
				end
				local rowH = U(60)
				if k > 0 then
					draw.SimpleText(ScText(entry.label), "FracRE_StatL", rightX - colHalf, ly + rowH / 2 + yo, Color(150, 150, 150, 255 * k * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					draw.SimpleText(ScText(entry.value), "FracRE_StatV", rightX + colHalf, ly + rowH / 2 + yo, Color(245, 245, 245, 255 * k * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
					surface.SetDrawColor(255, 255, 255, 22 * k * a)
					surface.DrawRect(rightX - colHalf, ly + rowH, colHalf * 2, 1)
				end
				ly = ly + rowH
			end
		end

		-- the leaderboard (Brawl / Gun Game)
		if BoardMode() then
			local B = Board()
			local left, right = rightX - colHalf, rightX + colHalf
			local top = ly + U(30)
			local rowH = U(58)
			local hk = Ease((age - 1.0) / 0.5) * a
			local showStage = false
			if B then for _, r in ipairs(B.rows) do if (r.stage or 0) > 0 then showStage = true break end end end
			local stageX = right - U(130)
			draw.SimpleText("RANK", "FracRE_Hint", left, top - U(6), Color(130, 130, 130, 255 * hk), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
			draw.SimpleText("KILLS", "FracRE_Hint", right, top - U(6), Color(130, 130, 130, 255 * hk), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
			if showStage then
				draw.SimpleText(BoardMode() == "gungame" and "LEVEL" or "STAGE", "FracRE_Hint", stageX, top - U(6), Color(130, 130, 130, 255 * hk), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
			end
			surface.SetDrawColor(255, 255, 255, 60 * hk)
			surface.DrawRect(left, top, colHalf * 2, 1)
			top = top + U(8)
			if #boardCards == 0 then
				local dots = string.rep(".", math.floor(now * 3) % 4)
				draw.SimpleText("tallying" .. dots, "FracRE_StatL", rightX, top + U(30), Color(140, 140, 140, 220 * hk), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
			else
				local bottom = U(1000)
				local maxRows = math.max(1, math.floor((bottom - top) / rowH))
				boardMax = math.max(0, #boardCards - maxRows)
				boardOff = math.Clamp(boardOff, 0, boardMax)
				local me = LocalPlayer()
				for _, c in ipairs(boardCards) do c.rowRect = nil end
				for vi = 1, maxRows do
					local c = boardCards[boardOff + vi]
					if not c then break end
					local k = Ease((now - c.dealAt) / 0.4)
					if k > 0 then
						local y = top + (vi - 1) * rowH + (1 - k) * U(14)
						local rh = rowH - U(8)
						local cy = y + rh / 2
						if c ~= zoom.card then HoverSpring(c, hovered == c and 1 or 0) end
						local hv = math.Clamp(c.hov, 0, 1.2)
						local x0 = left + hv * U(8)
						local ra = k * a
						if c.ply == me then
							surface.SetDrawColor(255, 255, 255, 16 * ra)
							surface.DrawRect(left - U(12), y, colHalf * 2 + U(24), rh)
							surface.SetDrawColor(255, 255, 255, 200 * ra)
							surface.DrawRect(left - U(12), y, 2, rh)
						end
						if hv > 0.01 then
							surface.SetDrawColor(255, 255, 255, 24 * math.min(hv, 1) * ra)
							surface.DrawRect(left - U(12), y, colHalf * 2 + U(24), rh)
						end
						-- place
						local rs = U(36)
						local rx, ry = x0, cy - rs / 2
						local num = tostring(c.rank)
						if c.rank == 1 then
							surface.SetDrawColor(240, 240, 240, 255 * ra)
							surface.DrawRect(rx, ry, rs, rs)
							draw.SimpleText(num, "FracRE_StatL", rx + rs / 2, cy, Color(12, 12, 12, 255 * ra), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
						elseif c.rank <= 3 then
							surface.SetDrawColor(240, 240, 240, 170 * ra)
							surface.DrawOutlinedRect(rx, ry, rs, rs, 1)
							draw.SimpleText(num, "FracRE_StatL", rx + rs / 2, cy, Color(240, 240, 240, 255 * ra), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
						else
							draw.SimpleText(num, "FracRE_StatL", rx + rs / 2, cy, Color(140, 140, 140, 255 * ra), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
						end
						-- picture
						local as = rh - U(6)
						local ax, ay = rx + rs + U(16), cy - as / 2
						surface.SetDrawColor(30, 30, 32, 255 * ra)
						surface.DrawRect(ax, ay, as, as)
						local pic = c.avatar or c.portrait
						if pic then
							surface.SetMaterial(pic)
							surface.SetDrawColor(255, 255, 255, 255 * ra)
							surface.DrawTexturedRect(ax, ay, as, as)
							draw.NoTexture()
						end
						surface.SetDrawColor(255, 255, 255, 40 * ra)
						surface.DrawOutlinedRect(ax, ay, as, as, 1)
						-- names
						local s = StatsOf(c.ply)
						local nx = ax + as + U(14)
						local nameW = (showStage and stageX - U(70) or right - U(80)) - nx
						local nm = s and s.name or NameOf(c.ply)
						local v = c.rank == 1 and 250 or 225
						draw.SimpleText(Fit(nm, "FracRE_StatL", nameW), "FracRE_StatL", nx, cy + U(1), Color(v, v, v, 255 * ra), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
						local nick = s and s.nick or (IsValid(c.ply) and c.ply:Nick()) or c.row.name or ""
						draw.SimpleText(Fit("Steam: " .. nick, "FracRE_Hint", nameW), "FracRE_Hint", nx, cy + U(3), Color(130, 130, 130, 255 * ra), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
						-- numbers
						draw.SimpleText(tostring(c.row.kills or 0), "FracRE_Z_Value", right, cy, Color(245, 245, 245, 255 * ra), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
						if showStage then
							draw.SimpleText(tostring(c.row.stage or 0), "FracRE_Z_Value", stageX, cy, Color(190, 190, 190, 255 * ra), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
						end
						surface.SetDrawColor(255, 255, 255, 16 * ra)
						surface.DrawRect(left, y + rh + U(3), colHalf * 2, 1)
						-- where it grows from when opened, and where it can be clicked
						c.dH = as * 1.5
						c.dW = c.dH * stackW / stackH
						c.dX, c.dY, c.dRot = ax + as / 2, cy, 0
						c.rowRect = { left - U(12), y, colHalf * 2 + U(24), rh }
					end
				end
				if boardMax > 0 then
					draw.SimpleText(string.format("SCROLL FOR EVERYONE   %d-%d OF %d", boardOff + 1, math.min(#boardCards, boardOff + maxRows), #boardCards), "FracRE_Hint", rightX, U(1018), Color(130, 130, 130, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
				else
					draw.SimpleText("CLICK A NAME TO SEE THEIR CARD", "FracRE_Hint", rightX, U(1018), Color(130, 130, 130, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
				end
			end
		end

		-- the ring of everyone, back to front
		if #stack > 0 then
			local order, slots = {}, {}
			for i in ipairs(stack) do
				order[#order + 1] = i
				slots[i] = { StackSlot(i) }
			end
			table.sort(order, function(p, q) return slots[p][6] < slots[q][6] end)
			for _, i in ipairs(order) do
				local c = stack[i]
				local dk = (now - c.dealAt) / 0.45
				local x, y, sc, off, turn, depth = unpack(slots[i])
				local ang = math.abs(off * CAR_STEP)
				if dk > 0 and ang < 2.3 and c ~= zoom.card then
					local e = EaseBack(dk)
					HoverSpring(c, hovered == c and 1 or 0)
					local hk = math.Clamp(c.hov, 0, 1)
					local dx = Lerp(e, w + stackW, x)
					local dy = y - c.hov * U(18)
					local pmx = self:CursorPos()
					c.hoverU = math.Clamp((pmx - dx) / (stackW * sc * turn) + 0.5, 0, 1)
					local fade = math.Clamp((2.3 - ang) / 0.5, 0, 1)
					local flip = math.Clamp((now - c.flipAt) / 0.32, 0, 1)
					c.turn = Lerp(hk, turn, 1)
					c.dim = (1 - depth) * 0.3 * (1 - hk)
					surface.SetAlphaMultiplier(fade * a)
					DrawCard(c, dx, dy, stackW, stackH, -math.sin(off * CAR_STEP) * 3 * (1 - hk) + math.sin(now * 3) * 0.6 * hk, sc * (1 + c.hov * 0.06), flip, now)
					surface.SetAlphaMultiplier(1)
					c.turn, c.dim = nil, nil
				end
			end
			-- dots under the stack
			local n = #stack
			local dw = U(10)
			local dx0 = rightX - (n - 1) * dw / 2
			for i = 1, n do
				local on = i == CurIndex()
				surface.SetDrawColor(235, 235, 235, (on and 230 or 60) * a)
				surface.DrawRect(dx0 + (i - 1) * dw - (on and 2 or 1), U(1000) - (on and 2 or 1), on and 4 or 2, on and 4 or 2)
			end
			draw.SimpleText("SCROLL TO LOOK THROUGH EVERYONE", "FracRE_Hint", rightX, U(1018), Color(130, 130, 130, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end

		-- your card and the MVP over its corner
		local function Featured(c, tx, ty, cw, ch, rot, fromX)
			if not c then return end
			local dk = (now - c.dealAt) / 0.55
			if dk <= 0 then return end
			if c == zoom.card then return end
			local e = EaseBack(dk)
			HoverSpring(c, hovered == c and 1 or 0)
			local hk = math.Clamp(c.hov, 0, 1.2)
			local x = Lerp(e, fromX, tx)
			local y = ty - c.hov * U(22) + math.sin(now * 1.1 + c.slot) * U(3) * Ease(dk - 1)
			c.x, c.y = x, y
			local pmx = self:CursorPos()
			c.hoverU = math.Clamp((pmx - x) / cw + 0.5, 0, 1)
			local flip = math.Clamp((now - c.flipAt) / 0.32, 0, 1)
			-- straightens up and leans a little towards the cursor while lifted
			local lean = (c.hoverU - 0.5) * 3 * hk
			DrawCard(c, x, y, cw, ch, Lerp(Ease(dk), rot - 18, rot) * (1 - hk * 0.85) + lean, 1 + c.hov * 0.045, flip, now)
		end
		if yours then
			Featured(yours, bigX, bigY, bigW, bigH, -3.5, -bigW)
			Featured(mvpCard, bigX + U(330), bigY + U(230), mvpW, mvpH, -1.5, -mvpW)
		else
			-- spectating: the MVP takes the big spot
			if mvpCard then mvpCard.size = "L" end
			Featured(mvpCard, bigX, bigY, bigW, bigH, -3.5, -bigW)
		end

		-- the enlarged card
		local zc = zoom.card
		if zc and zc.dX then
			local k = zoom.k
			local e = k < 0.5 and 4 * k * k * k or 1 - (-2 * k + 2) ^ 3 / 2 -- ease in-out
			surface.SetDrawColor(0, 0, 0, 215 * e)
			surface.DrawRect(0, 0, w, h)
			local aspect = zc.dW / math.max(zc.dH, 1)
			local th = h * 0.84
			local tw = th * aspect
			local cx = Lerp(e, zc.dX, w / 2)
			local cy = Lerp(e, zc.dY, h / 2)
			local cw = Lerp(e, zc.dW, tw)
			local ch = Lerp(e, zc.dH, th)
			-- hovering the enlarged card lifts it and leans it to the cursor,
			-- with the light sliding across like the small ones
			local hmx, hmy = self:CursorPos()
			local overIt = e > 0.95 and math.abs(hmx - w / 2) <= tw / 2 and math.abs(hmy - h / 2) <= th / 2
			HoverSpring(zc, overIt and 1 or 0)
			local hk = math.Clamp(zc.hov or 0, 0, 1.2) * e
			zc.hoverU = math.Clamp((hmx - cx) / cw + 0.5, 0, 1)
			local rot = Lerp(e, zc.dRot or 0, 0) + (zc.hoverU - 0.5) * 2.4 * hk
			local sx = math.abs(math.cos(e * math.pi))
			local lift = (1 + math.sin(e * math.pi) * 0.08) * (1 + hk * 0.015)
			cy = cy - hk * U(6)
			local face = e < 0.5 and function(c, fw, fh) DrawFrontStyled(c, fw, fh, now) end or DrawPhoto
			DrawCardRaw(zc, cx, cy, cw, ch, rot, sx, lift, face)
			if e > 0.95 then
				local ha = math.Clamp((e - 0.95) * 20, 0, 1)
				-- the switch, beside the card
				local label = zc.showLook and ((IsValid(zc.ply) and not zc.ply:IsBot()) and "SHOW STEAM PROFILE" or "SHOW PORTRAIT") or "SHOW APPEARANCE"
				surface.SetFont("FracRE_Hint")
				local lw, lh = surface.GetTextSize(label)
				local bw, bh = lw + U(40), lh + U(22)
				local bx, by = math.floor(w / 2 + tw / 2 + U(30)), math.floor(h / 2 - bh / 2)
				if bx + bw > w - U(20) then bx, by = math.floor(w / 2 - bw / 2), math.floor(h / 2 + th / 2 - bh) end
				zoom.btn = { x = bx, y = by, w = bw, h = bh }
				local mx, my = self:CursorPos()
				local hot = mx >= bx and mx <= bx + bw and my >= by and my <= by + bh
				zoom.btnHov = Lerp(math.min(1, FrameTime() * 12), zoom.btnHov or 0, hot and 1 or 0)
				local hv = zoom.btnHov
				surface.SetDrawColor(240, 240, 240, (20 + 215 * hv) * ha)
				surface.DrawRect(bx, by, bw, bh)
				surface.SetDrawColor(240, 240, 240, 200 * ha)
				surface.DrawOutlinedRect(bx, by, bw, bh, 1)
				local tv = Lerp(hv, 235, 15)
				draw.SimpleText(label, "FracRE_Hint", bx + bw / 2, by + bh / 2, Color(tv, tv, tv, 255 * ha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				if zc.showLook and not zc.full then
					draw.SimpleText("developing...", "FracRE_Hint", bx + bw / 2, by + bh + U(8), Color(140, 140, 140, 200 * ha), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
				end
				draw.SimpleText("CLICK ANYWHERE ELSE TO PUT IT BACK", "FracRE_Hint", w / 2, h - U(30), Color(140, 140, 140, 255 * ha), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
			else
				zoom.btn = nil
			end
		end

		end)
		if not drawOk then
			render.SetStencilEnable(false)
			render.OverrideColorWriteEnable(false)
			surface.SetAlphaMultiplier(1)
			if (self.lastDrawErr or 0) + 5 < RealTime() then
				self.lastDrawErr = RealTime()
				ErrorNoHalt("[FracRoundEnd] draw error: " .. tostring(drawErr) .. "\n")
			end
		end
		DisableClipping(oldClip)
		render.PopFilterMag()
		render.PopFilterMin()

		-- continue
		local left = self.ContinueLeft and self:ContinueLeft() or 0
		local text = left > 0 and ("CONTINUE IN " .. math.ceil(left) .. "..") or "CONTINUE"
		-- a clicked-too-early shake
		local dk = math.max(0, 1 - (RealTime() - (self.denyAt or 0)) / 0.35)
		local jx = math.sin(RealTime() * 70) * U(9) * dk
		local v = left > 0 and 240 or 255
		draw.SimpleText(text, "FracRE_Continue", w - U(36) + jx, h - U(36), Color(v, v, v, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
	end

	-- CONTINUE only works once the countdown has run out
	function pnl:ContinueLeft()
		return RE.endTime and math.max(0, RE.endTime - CurTime() - 1.2) or 20
	end
	local cont = vgui.Create("DButton", pnl)
	cont:SetSize(U(470), U(70))
	cont:SetPos(W - U(36) - U(470), H - U(36) - U(64))
	cont:SetText("")
	cont.Paint = function(self, bw, bh)
		if self:IsHovered() and pnl:ContinueLeft() <= 0 then
			surface.SetDrawColor(240, 240, 240, 160)
			surface.DrawRect(U(20), bh - 3, bw - U(20), 1)
		end
		return true
	end
	cont.DoClick = function()
		if pnl:ContinueLeft() > 0 then
			pnl.denyAt = RealTime() -- not yet: the text shakes instead
			return
		end
		surface.PlaySound(SND.select)
		CloseScreen(pnl)
	end

	return pnl
end

-- the card toolkit, for mode-specific round ends (cl_roundend_hns.lua)
hg.FracRE = {
	RE = RE, SND = SND, U = U, Ease = Ease, EaseBack = EaseBack, Fit = Fit, NameOf = NameOf,
	Fresh = Fresh, StatsOf = StatsOf, NewCard = NewCard, DrawCard = DrawCard, DrawCardRaw = DrawCardRaw,
	DrawFrontStyled = DrawFrontStyled, DrawPhoto = DrawPhoto, HoverSpring = HoverSpring,
	QueueAvatar = QueueAvatar, QueuePortrait = QueuePortrait, QueueFull = QueueFull,
	ForgetAvatars = ForgetAvatars, CloseScreen = CloseScreen, Duration = Duration, ScreenCracks = ScreenCracks,
}

-- a new round always clears it, and forgets last round's stats
hook.Add("Think", "FracRoundEnd_Cleanup", function()
	if zb and zb.ROUND_STATE == 1 and RE.list then
		RE.list, RE.byPly, RE.mvp, RE.endTime = nil, nil, nil, nil
	end
	local pnl = hg.FracRoundEndPanel
	-- the results are in, but whatever should have opened the cards did not
	if not IsValid(pnl) and zb and zb.ROUND_STATE == 3 and RE.list and CurTime() - (RE.time or 0) > 7
		and (RE.endTime or 0) - CurTime() > 3 and RealTime() - (RE.openedAt or -100) > 45 and not RTVUp() then
		print("[round end] the cards had not opened by themselves, opening them now")
		reTransition = nil
		OpenRoundEndNow({}, {})
		return
	end
	if not IsValid(pnl) or pnl.Closing or pnl.noAutoClose then return end
	if zb and zb.ROUND_STATE == 1 and RealTime() - (pnl.OpenTime or 0) > 3 then CloseScreen(pnl) end
end)

-- the old z-city end menu ("Players:" list with a Close button) never shows:
-- every mode ends on the card screen. Whatever path opens it, it goes.
hook.Add("Think", "FracRoundEnd_NoOldMenu", function()
	local old = hmcdEndMenu
	if old ~= nil and old ~= hg.FracRoundEndPanel and ispanel(old) and IsValid(old) then
		old:Remove()
		hmcdEndMenu = IsValid(hg.FracRoundEndPanel) and hg.FracRoundEndPanel or nil
	end
end)
