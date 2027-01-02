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

local K = hg.Kit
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
	-- summary on the right (the headline itself is the menus' FracK_Head)
	mk("FracRE_StatL", 24, 400)
	mk("FracRE_StatV", 44, 500)
	-- the enlarged card's details
	mk("FracRE_Z_Label", 19, 400)
	mk("FracRE_Z_Value", 30, 500)
	mk("FracRE_Hint", 18, 400)
	-- big card (your stats)
	mk("FracRE_L_Name", 46, 600)
	mk("FracRE_L_Nick", 24, 400, true)
	mk("FracRE_L_Text", 26, 400)
	mk("FracRE_L_Label", 20, 400)
	-- normal cards
	mk("FracRE_M_Name", 28, 600)
	mk("FracRE_M_Nick", 18, 400, true)
	mk("FracRE_M_Text", 19, 400)
	mk("FracRE_M_Label", 16, 400)
	-- tags and stamps are in the headline hand
	local function head(name, size)
		surface.CreateFont(name, { font = K.HEAD, size = math.max(10, math.floor(size * ScrH() / 1080)), weight = 400, antialias = true, extended = true })
	end
	head("FracRE_L_Tag", 27)
	head("FracRE_M_Tag", 18)
	head("FracRE_L_Big", 60)
	head("FracRE_M_Big", 36)
	head("FracRE_L_Num", 58)
	head("FracRE_M_Num", 35)
	head("FracRE_Fig", 62)
	head("FracRE_L_Stamp", 44)
	head("FracRE_M_Stamp", 25)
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
	mk("FracRE_L_CardNum", 44, 500)
	mk("FracRE_M_CardNum", 24, 500)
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
	RE.fullName = net.ReadString()
	RE.time = CurTime()
	if IsValid(hg.FracRoundEndPanel) and not hg.FracRoundEndPanel.Closing then
		if hg.FracRoundEndPanel.OnStats then hg.FracRoundEndPanel:OnStats() end
	elseif not RE.isHmcd and hg.OpenRoundEndScreen then
		-- Homicide opens it itself (with the traitors); every other mode opens here
		hg.OpenRoundEndScreen({}, {})
	end
end)

-- the order people died in
net.Receive("frac_roundend_log", function()
	RE.log = {}
	for i = 1, net.ReadUInt(6) do
		RE.log[i] = { t = net.ReadUInt(16), who = net.ReadString(), by = net.ReadString(), wep = net.ReadString(), own = net.ReadBool() }
	end
	RE.logTime = CurTime()
end)

local function Fresh() return RE.list and (CurTime() - (RE.time or 0)) < 60 end
local function StatsOf(ply) return Fresh() and RE.byPly and RE.byPly[ply] or nil end

-- Brawl and Gun Game rank everyone, so their round end shows a leaderboard
local function BoardMode()
	local m = string.lower(RE.modeName or "")
	if m == "brawl" then return "brawl" end
	if m == "gun game" or m == "gungame" then return "gungame" end
	if m == "neighborhood war" then return "nwar" end
end
local function Board()
	local B = RE.board
	if B and CurTime() - (B.time or 0) < 60 then return B end
end
-- lines: the mode's own words for the result (optional). A row may have a color
function hg.FracRoundEndBoard(mode, winner, rows, lines)
	RE.board = { mode = mode, winner = winner, rows = rows or {}, lines = lines, time = CurTime() }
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
local function MugWall(zMid)
	local W, H = PORTRAIT_W, PORTRAIT_H
	draw.NoTexture()
	surface.SetDrawColor(34, 34, 36, 255)
	surface.DrawRect(0, 0, W, H)
	K.Glow(W * 0.5, H * 0.36, W * 0.95, H * 0.95, 255, 255, 255, 62)
	draw.NoTexture()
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
	K.Inset(0, 0, W, H, W * 0.2, 150)
	K.Grad("d", 0, H * 0.68, W, H * 0.32, 0, 0, 0, 120)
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

-- broken glass across the screen: a few impacts, long nearly straight cracks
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

-- a dead player's card is ripped clean in two, across the picture. The line is
-- ragged and different every time; the lower piece hangs off crooked. The white
-- inside of the paper shows along both edges. Coordinates are 0..1 of the card.
local TEAR_N = 26
local function TearShape()
	local left, right = math.Rand(0.16, 0.44), math.Rand(0.16, 0.44)
	if math.abs(left - right) < 0.1 then right = left < 0.3 and left + 0.14 or left - 0.14 end
	local line, fibre = {}, {}
	local wob = 0
	for i = 0, TEAR_N do
		local f = i / TEAR_N
		wob = wob * 0.62 + math.Rand(-0.013, 0.013)
		if math.random() < 0.12 then wob = wob + math.Rand(-0.022, 0.022) end
		line[i] = Lerp(f, left, right) + wob + math.sin(f * math.pi) * 0.02
		-- how far the white core reaches out of the lower piece, and out of the upper
		fibre[i] = { math.Rand(0.004, 0.017), math.Rand(0.001, 0.008) }
	end
	local side = math.random() < 0.5 and 1 or -1
	return {
		line = line, fibre = fibre, side = side,
		drop = math.Rand(0.012, 0.022), -- how far it has slipped
		turn = math.Rand(2.2, 4.2) * side,
		shift = math.Rand(0.004, 0.016) * side,
	}
end

-- fills the part of the card above (upper) or below its tear, `out` past the line
local function TearFill(tr, w, h, upper, out)
	local far = upper and -0.12 or 1.12
	for i = 0, TEAR_N - 1 do
		local x1, x2 = i / TEAR_N * w, (i + 1) / TEAR_N * w
		if i == 0 then x1 = -w * 0.12 end
		if i == TEAR_N - 1 then x2 = w * 1.12 end
		local f1, f2 = tr.fibre[i][upper and 2 or 1] * out, tr.fibre[i + 1][upper and 2 or 1] * out
		local y1, y2 = tr.line[i] + (upper and f1 or -f1), tr.line[i + 1] + (upper and f2 or -f2)
		if upper then
			surface.DrawPoly({ { x = x1, y = far * h }, { x = x2, y = far * h }, { x = x2, y = y2 * h }, { x = x1, y = y1 * h } })
		else
			surface.DrawPoly({ { x = x1, y = y1 * h }, { x = x2, y = y2 * h }, { x = x2, y = far * h }, { x = x1, y = far * h } })
		end
	end
end

local function TearPiece(card, w, h, fn, upper)
	local tr = card.tear
	-- the core of the paper: a pale rim, only where there is card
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
	TearFill(tr, w, h, upper, 1)
	render.OverrideColorWriteEnable(false)
	render.SetStencilPassOperation(STENCIL_KEEP)
	render.SetStencilCompareFunction(STENCIL_EQUAL)
	local lo, hi = 1, 0
	for i = 0, TEAR_N do lo, hi = math.min(lo, tr.line[i]), math.max(hi, tr.line[i]) end
	local v = 250 * (1 - (card.dim or 0))
	surface.SetDrawColor(v, v * 0.985, v * 0.95, 255)
	surface.DrawRect(0, (lo - 0.03) * h, w, (hi - lo + 0.06) * h)
	-- then the face, up to the line itself
	render.ClearStencil()
	render.SetStencilPassOperation(STENCIL_REPLACE)
	render.SetStencilCompareFunction(STENCIL_ALWAYS)
	render.OverrideColorWriteEnable(true, false)
	TearFill(tr, w, h, upper, 0)
	render.OverrideColorWriteEnable(false)
	render.SetStencilPassOperation(STENCIL_KEEP)
	render.SetStencilCompareFunction(STENCIL_EQUAL)
	local ok, err = pcall(fn)
	-- the paper bends up a little where it gave way
	if ok then
		draw.NoTexture()
		for i = 0, TEAR_N - 1 do
			local s = upper and -1 or 1
			local x1, y1, x2, y2 = i / TEAR_N * w, tr.line[i] * h, (i + 1) / TEAR_N * w, tr.line[i + 1] * h
			K.Line(x1, y1 + s * h * 0.006, x2, y2 + s * h * 0.006, h * 0.012, 0, 0, 0, 46)
		end
	end
	render.SetStencilEnable(false)
	if not ok then error(err, 0) end
end

-- draws `fn` (a whole card); a torn one as its two pieces
local function TornMask(card, w, h, fn)
	local tr = card.tear
	if not tr then fn() return end
	local m = Matrix()
	-- the lower piece swings from the end that held on longest
	local px, py = tr.side > 0 and 0 or w, tr.line[tr.side > 0 and 0 or TEAR_N] * h
	m:Translate(Vector(px + tr.shift * w, py + tr.drop * h, 0))
	m:Rotate(Angle(0, tr.turn, 0))
	m:Translate(Vector(-px, -py, 0))
	cam.PushModelMatrix(m, true)
	local ok, err = pcall(TearPiece, card, w, h, fn, false)
	cam.PopModelMatrix()
	if not ok then error(err, 0) end
	TearPiece(card, w, h, fn, true)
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
	if hg.Cards and hg.Cards.Back(card, w, h) then hg.Cards.Face(card, w, h) return end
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
		surface.DrawOutlinedRect(-tw / 2 - px, -th / 2 - py, tw + px * 2, th + py * 2, math.max(2, math.floor(th * 0.08)))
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

-- the paper of the classic cards: old stock, uneven, worn pale along its edges
-- and creased where it has been folded in a pocket
local function ClassicPaper(card, w, h)
	surface.SetDrawColor(228, 220, 201, 255)
	surface.DrawRect(0, 0, w, h)
	K.Grad("u", 0, 0, w, h * 0.5, 255, 252, 240, 120)
	K.Grad("d", 0, h * 0.4, w, h * 0.6, 84, 60, 28, 78)
	if hg.Cards then hg.Cards.Paint(card, w, h) end
	-- a stain, somewhere else on every card
	local sx, sy = (card.slot * 0.37) % 1, 0.62 + (card.slot * 0.23) % 0.3
	K.Glow(w * sx, h * sy, w * 0.34, w * 0.27, 96, 66, 30, 46)
	-- the grain of it, always the same one on the same card
	surface.SetMaterial(K.Mats.grain)
	local u = (card.slot * 0.171) % 1
	surface.SetDrawColor(66, 44, 20, 26)
	surface.DrawTexturedRectUV(0, 0, w, h, u, u, u + w / 128, u + h / 128)
	draw.NoTexture()
	for _, g in ipairs(card.grain or {}) do
		if g[4] then surface.SetDrawColor(70, 48, 20, g[3] * 2.4) else surface.SetDrawColor(255, 255, 250, g[3] * 3) end
		surface.DrawRect(g[1] * w, g[2] * h, 1 + (g[3] > 15 and 1 or 0), 1)
	end
	K.Inset(0, 0, w, h, w * 0.14, 62, 70, 46, 18)
	-- the fold
	local fy = h * 0.66
	K.Line(0, fy, w, fy + h * 0.004, 1.4, 70, 48, 22, 58)
	K.Line(0, fy + h * 0.004, w, fy + h * 0.008, 1.4, 255, 252, 242, 120)
	-- worn edges
	draw.NoTexture()
	surface.SetDrawColor(255, 252, 242, 120)
	surface.DrawOutlinedRect(0, 0, w, h, math.max(1, math.floor(w * 0.006)))
end
-- the picture on it; cracked and dark once they are dead
local function ClassicPrint(card, pic, s, px, py, pw, ph)
	surface.SetDrawColor(26, 26, 28, 255)
	surface.DrawRect(px, py, pw, ph)
	if pic then
		surface.SetMaterial(pic)
		surface.SetDrawColor(255, 255, 255, 255)
		local v0 = math.max(0, 1 - ph / pw) / 2
		surface.DrawTexturedRectUV(px, py, pw, ph, 0, v0 * 0.6, 1, 1 - v0 * 1.4)
	end
	if s and not s.alive and not BoardMode() then
		draw.NoTexture()
		surface.SetDrawColor(0, 0, 0, 100)
		surface.DrawRect(px, py, pw, ph)
		for _, ln in ipairs(card.tear and {} or card.cracks) do
			for i = 1, #ln - 1 do
				K.Line(px + ln[i][1] * pw, py + ln[i][2] * ph, px + ln[i + 1][1] * pw, py + ln[i + 1][2] * ph, 1, 235, 235, 235, 150)
			end
		end
	end
	K.Inset(px, py, pw, ph, pw * 0.09, 130)
	draw.NoTexture()
end

-- a word painted over a corner of the picture
local function PaintedTag(text, font, x, y, red)
	surface.SetFont(font)
	local tw, th = surface.GetTextSize(text)
	local c = red and { 132, 20, 18 } or { 20, 19, 18 }
	K.Stroke(x, y, tw * 1.16 + th * 1.5, th * 1.25, 1, c[1], c[2], c[3], 245)
	draw.SimpleText(text, font, x + th * 0.6, y + th * 0.625, PAPER, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	draw.NoTexture()
end

local function RoleName(s)
	-- a mode with sides of its own says which one somebody was on
	if s and not s.roleName and hg.RoundEndRole and IsValid(s.ply) then s.roleName = hg.RoundEndRole(s.ply) end
	return s and (s.roleName or (s.traitor and "Traitor" or (s.gunner and "Hero" or "Bystander"))) or ""
end
local function StampText(s) return s.alive and "Survived" or (s.suicide and "Suicide" or "Deceased") end
local STAMP_ALIVE, STAMP_DEAD = Color(40, 105, 60, 190), Color(150, 28, 28, 205)

-- the light on the card while the cursor is over it, and one pass of it over
-- the MVP card after it turns
local function CardLight(card, w, h, now, a)
	local hk = math.Clamp(card.hov or 0, 0, 1)
	if hk > 0.02 then K.Sheen(w, h, ((card.hoverU or 0.5) * 1.4 - 0.2) * w, w * 0.3, a * hk) end
	if card.mvp and card.flipDoneAt and now then
		local k = (now - card.flipDoneAt - 0.1) / 0.7
		if k > 0 and k < 1 then K.Sheen(w, h, (w * 1.6 + h * 0.5) * k - w * 0.3 - h * 0.25, w * 0.16, a * 2.4 * math.sin(k * math.pi)) end
	end
	draw.NoTexture()
end

local function DrawFront(card, w, h, now)
	local ply = card.ply
	local s = StatsOf(ply)
	local L = card.size == "L"
	local F = L and { big = "FracRE_L_Big", nick = "FracRE_L_Nick", text = "FracRE_L_Text", tag = "FracRE_L_Tag", label = "FracRE_L_Label", num = "FracRE_L_Num", stamp = "FracRE_L_Stamp" }
		or { big = "FracRE_M_Big", nick = "FracRE_M_Nick", text = "FracRE_M_Text", tag = "FracRE_M_Tag", label = "FracRE_M_Label", num = "FracRE_M_Num", stamp = "FracRE_M_Stamp" }
	local pad = math.floor(w * 0.07)
	local iw = w - pad * 2
	ClassicPaper(card, w, h)

	-- the picture: a print stuck on, not quite straight
	local pw = math.floor(w * 0.88)
	local ph = math.min(math.floor(pw * 0.9), math.floor(h * 0.57))
	local px, py = math.floor((w - pw) / 2), math.floor(w * 0.07)
	local m = Matrix()
	m:Translate(Vector(w / 2, py + ph / 2, 0))
	m:Rotate(Angle(0, ((card.slot % 5) - 2) * 0.55, 0))
	m:Translate(Vector(-w / 2, -(py + ph / 2), 0))
	cam.PushModelMatrix(m, true)
		local e = math.max(3, math.floor(w * 0.016))
		K.Shadow(px - e, py - e, pw + e * 2, ph + e * 2, w * 0.03, 120)
		draw.NoTexture()
		surface.SetDrawColor(246, 243, 233, 255)
		surface.DrawRect(px - e, py - e, pw + e * 2, ph + e * 2)
		ClassicPrint(card, card.avatar or card.portrait, s, px, py, pw, ph)
	cam.PopModelMatrix()

	local tag, red = card.tag, false
	if not tag then
		if s and s.traitor then tag, red = "Traitor", true elseif card.mvp then tag = "MVP" end
	end
	if tag then PaintedTag(tag, F.tag, px - e * 2, py + pad * 0.45, red) end

	-- the name, painted; who they were under it
	surface.SetFont(F.big)
	local _, bh = surface.GetTextSize("A")
	local ty = py + ph + pad * 0.55
	draw.SimpleText(Fit(s and s.name or NameOf(ply), F.big, iw), F.big, pad, ty, INK, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	ty = ty + bh * 0.98
	surface.SetFont(F.nick)
	local _, kh = surface.GetTextSize("A")
	local role = s and not BoardMode() and RoleName(s) or ""
	local rw = 0
	if role ~= "" then
		local c = (s.traitor or s.roleRed) and Color(146, 26, 22) or s.gunner and Color(34, 72, 128) or INK_SOFT
		draw.SimpleText(role, F.nick, pad, ty, c, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		surface.SetFont(F.nick)
		rw = surface.GetTextSize(role)
	end
	local nick = s and s.nick or (IsValid(ply) and ply:Nick()) or ""
	draw.SimpleText(Fit(nick, F.nick, iw - rw - pad), F.nick, w - pad, ty, INK_SOFT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	ty = ty + kh

	if s then
		-- three figures across
		local foot = h - pad * 0.75 - kh
		surface.SetFont(F.num)
		local _, vh = surface.GetTextSize("0")
		surface.SetFont(F.label)
		local _, lh = surface.GetTextSize("A")
		local cells = {
			{ tostring(s.kills), s.kills == 1 and "kill" or "kills" },
			{ s.shots > 0 and string.format("%.0f%%", s.hits / s.shots * 100) or "-", "accuracy" },
			{ tostring(math.Round(s.dealt or 0)), "damage" },
		}
		local cy = ty + math.max(0, (foot - ty - vh - lh * 0.8) / 2)
		for i, c in ipairs(cells) do
			local x = i == 1 and pad or i == 2 and w / 2 or w - pad
			local al = i == 1 and TEXT_ALIGN_LEFT or i == 2 and TEXT_ALIGN_CENTER or TEXT_ALIGN_RIGHT
			draw.SimpleText(Fit(c[1], F.num, iw * 0.36), F.num, x, cy, INK, al, TEXT_ALIGN_TOP)
			draw.SimpleText(c[2], F.label, x, cy + vh * 0.9, INK_SOFT, al, TEXT_ALIGN_TOP)
		end

		-- how it ended for them, or what they carried
		local line
		if not s.alive and not BoardMode() then line = FateText(s) elseif s.favName ~= "" then line = "Carried " .. s.favName end
		if line then draw.SimpleText(Fit(line, F.nick, iw), F.nick, pad, h - pad * 0.75, INK, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM) end

		if not BoardMode() then
			local txt = StampText(s)
			surface.SetFont(F.stamp)
			local sw2, sh2 = surface.GetTextSize(txt)
			Stamp(txt, F.stamp, w - pad - sw2 * 0.56, py + ph - sh2 * 0.75, -8 + (card.slot % 5) - 2, s.alive and STAMP_ALIVE or STAMP_DEAD)
		end
	end

	Tape(w / 2 + ((card.slot % 3) - 1) * w * 0.06, w * 0.01, w * 0.36, h * 0.052, ((card.slot % 5) - 2) * 1.6)
	CardLight(card, w, h, now, 34)
end
-- polaroid: bright white card, a touch warmer towards the bottom, faint grain
local function PolaroidPaper(card, w, h)
	surface.SetDrawColor(POL_WHITE)
	surface.DrawRect(0, 0, w, h)
	K.Grad("d", 0, h * 0.45, w, h * 0.55, 70, 58, 36, 30)
	if hg.Cards then hg.Cards.Paint(card, w, h) end
	draw.NoTexture()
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
		for _, ln in ipairs(card.tear and {} or card.cracks) do
			for i = 1, #ln - 1 do
				K.Line(px + ln[i][1] * pw, py + ln[i][2] * ph, px + ln[i + 1][1] * pw, py + ln[i + 1][2] * ph, 1, 235, 235, 235, 150)
			end
		end
	end
	-- the film's own dark edge
	K.Inset(px, py, pw, ph, pw * 0.14, 105)
	draw.NoTexture()
	surface.SetDrawColor(0, 0, 0, 70)
	surface.DrawOutlinedRect(px - 1, py - 1, pw + 2, ph + 2, 1)
end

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
	K.Grad("d", 0, h * 0.5, w, h * 0.5, 80, 66, 40, 26)
	draw.NoTexture()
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
			K.Line(-nw / 2, nh * 0.44, nw / 2, nh * 0.42, 2, 150, 26, 26, 215)
			K.Line(-nw * 0.44, nh * 0.44 + 6, nw * 0.45, nh * 0.42 + 5, 1.5, 150, 26, 26, 200)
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
		local t = math.max(2, cs * 0.12)
		K.Line(cx - cs / 2, cy - cs / 2, cx + cs / 2, cy + cs / 2, t, 158, 26, 24, 230)
		K.Line(cx + cs * 0.54, cy - cs * 0.46, cx - cs / 2, cy + cs * 0.52, t, 158, 26, 24, 230)
	end

	CardLight(card, w, h, now, 30)
end

-- the "card" style: a proper playing card. Black face, rounded corners, a big
-- picture that sinks into the black, the name over it, three numbers below.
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

	CardRounded(0, 0, w, h, r, Color(236, 234, 228))
	local e = math.max(3, math.floor(w * 0.035))
	local dk = hg.Cards and hg.Cards.Dark(card) or Color(13, 13, 14)
	CardRounded(e, e, w - e * 2, h - e * 2, r * 0.7, dk)
	local pad = e + math.floor(w * 0.05)
	local iw = w - pad * 2

	-- the picture, cover-cropped, running out into the black below it
	local px, py, pw = e, e, w - e * 2
	local ph = math.floor(math.min(pw, h * 0.6))
	local pic = card.avatar or card.portrait
	if pic then
		surface.SetMaterial(pic)
		surface.SetDrawColor(255, 255, 255, 255)
		local v0 = (1 - math.min(1, ph / pw)) / 2
		surface.DrawTexturedRectUV(px, py, pw, ph, 0, v0, 1, 1 - v0)
	end
	if s and not s.alive and not BoardMode() then
		draw.NoTexture()
		surface.SetDrawColor(0, 0, 0, 120)
		surface.DrawRect(px, py, pw, ph)
		for _, ln in ipairs(card.tear and {} or card.cracks) do
			for i = 1, #ln - 1 do
				K.Line(px + ln[i][1] * pw, py + ln[i][2] * ph, px + ln[i + 1][1] * pw, py + ln[i + 1][2] * ph, 1, 230, 230, 230, 130)
			end
		end
	end
	K.Inset(px, py, pw, ph, pw * 0.12, 110)
	if traitor then K.Grad("d", px, py + ph * 0.3, pw, ph * 0.7, 130, 16, 14, 130) end
	K.Grad("d", px, py + ph * 0.45, pw, ph * 0.55 + 1, dk.r, dk.g, dk.b, 255)
	draw.NoTexture()

	if card.tag or card.mvp then PaintedTag(card.tag or "MVP", F.tag, pad, pad, false) end

	-- name over the foot of the picture, role and fate under it
	surface.SetFont(F.name)
	local _, nh = surface.GetTextSize("A")
	local ty = py + ph - nh * 0.7
	K.Text(Fit(s and s.name or NameOf(ply), F.name, iw), F.name, w / 2, ty, Color(244, 242, 236), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	ty = ty + nh
	local line = RoleName(s)
	if s and not BoardMode() then line = line .. ", " .. string.lower(StampText(s)) end
	draw.SimpleText(Fit(line, F.nick, iw), F.nick, w / 2, ty, traitor and Color(214, 84, 76) or Color(176, 172, 165), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	surface.SetFont(F.nick)
	local _, kh = surface.GetTextSize("A")
	ty = ty + kh + pad * 0.5

	local fy = h - pad * 0.9
	surface.SetFont(F.label)
	local _, lh = surface.GetTextSize("A")
	if s then
		local cells = {
			{ "Kills", tostring(s.kills) },
			{ "Accuracy", s.shots > 0 and string.format("%.0f%%", s.hits / s.shots * 100) or "-" },
			{ "Damage", tostring(math.Round(s.dealt or 0)) },
		}
		surface.SetFont(F.num)
		local _, vh = surface.GetTextSize("0")
		if ty + vh + lh < fy - lh * 1.3 then
			for i, c in ipairs(cells) do
				local cx = pad + iw * (i - 0.5) / 3
				draw.SimpleText(Fit(c[2], F.num, iw / 3 - 4), F.num, cx, ty, Color(244, 242, 236), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
				draw.SimpleText(c[1], F.label, cx, ty + vh * 0.96, Color(140, 137, 131), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
			end
			ty = ty + vh + lh + pad * 0.35
		end
		-- the weapon, or who did it
		local flavour
		if not s.alive and s.killedBy ~= "" and not BoardMode() then flavour = "Killed by " .. s.killedBy
		elseif s.favName ~= "" then flavour = "Carried " .. s.favName end
		if flavour and ty + kh < fy - lh then
			draw.SimpleText(Fit(flavour, F.nick, iw), F.nick, w / 2, ty, Color(160, 157, 150), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end
	end

	-- steam name left, round length right
	local nick = s and s.nick or (IsValid(ply) and ply:Nick()) or ""
	draw.SimpleText(Fit(nick, F.label, iw * 0.7), F.label, pad, fy, Color(120, 118, 113), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
	if RE.duration then
		local sec = math.max(0, math.floor(RE.duration))
		draw.SimpleText(string.format("%d:%02d", math.floor(sec / 60), sec % 60), F.label, w - pad, fy, Color(120, 118, 113), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
	end
	CardLight(card, w, h, now, 26)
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
		if hg.Cards then hg.Cards.Face(card, w, h) end
		return
	end
	local pol = Polaroid()

	if pol then PolaroidPaper(card, w, h) else ClassicPaper(card, w, h) end

	-- the photo, held in by corners (a polaroid: an even white border round it)
	local pw = math.min(w - pad * 2, math.floor(h * 0.5))
	local px, py = math.floor((w - pw) / 2), pad
	if pol then py = math.min(px, math.floor(pad * 1.4)) end
	local pic
	if card.showLook then pic = card.full or card.portrait or card.avatar
	else pic = card.avatar or card.portrait end
	if pol then
		PolaroidPhoto(card, pic, s, px, py, pw, pw)
	else
		ClassicPrint(card, pic, s, px, py, pw, pw)
		PhotoCorners(px, py, pw, math.floor(pw * 0.075))
	end

	-- role tag on the photo
	local role = s and (s.roleName or (s.traitor and "Traitor" or (s.gunner and "Hero" or nil)))
	if card.mvp or (RE.mvp and s == RE.mvp) then role = role and (role .. ", MVP") or "MVP" end
	if role then PaintedTag(role, "FracRE_L_Tag", px + pw * 0.08, py + pw * 0.05, s and (s.traitor or s.roleRed)) end

	-- name, and the Steam name in italics
	local ty = py + pw + pad * 0.6
	local nameFont = pol and "FracRE_L_Hand" or "FracRE_L_Name"
	local name = Fit(s and s.name or NameOf(ply), nameFont, w - pad * 4)
	draw.SimpleText(name, nameFont, w / 2, ty, pol and Color(30, 32, 48) or INK, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	surface.SetFont(nameFont)
	local _, nh = surface.GetTextSize(name)
	local nick = s and s.nick or (IsValid(ply) and ply:Nick()) or ""
	draw.SimpleText(Fit("Steam: " .. nick, "FracRE_L_Nick", w - pad * 2), "FracRE_L_Nick", w / 2, ty + nh, INK_SOFT, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	surface.SetFont("FracRE_L_Nick")
	local _, kh = surface.GetTextSize("A")
	ty = ty + nh + kh + pad * 0.8

	if not s then
		draw.SimpleText("No record of this round", "FracRE_L_Text", w / 2, ty + pad, INK_SOFT, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	else
		-- details in two columns: small label over the value
		local cells = {
			{ "Kills", tostring(s.kills) },
			{ "Accuracy", s.shots > 0 and string.format("%.0f%%  (%d/%d)", s.hits / s.shots * 100, s.hits, s.shots) or "no shots" },
			{ "Damage dealt", tostring(s.dealt or 0) },
			{ "Damage taken", tostring(s.taken or 0) },
			{ "Favourite weapon", s.favName ~= "" and s.favName or "None" },
			{ "Fate", FateText(s) },
		}
		if BoardMode() then table.remove(cells) end -- everyone respawns: no fate
		if RE.isHmcd ~= false then
			local k = math.Round(s.karma or 0)
			cells[#cells + 1] = { "Karma", (k > 0 and "+" or "") .. k }
		end
		surface.SetFont("FracRE_Z_Label")
		local _, lh = surface.GetTextSize("A")
		surface.SetFont("FracRE_Z_Value")
		local _, vh = surface.GetTextSize("A")
		local colW = (w - pad * 2) / 2
		local rowH = lh + vh + pad * 0.45
		for i, c in ipairs(cells) do
			local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
			local cx = pad + col * colW + (col == 1 and pad * 0.5 or 0)
			local cy = ty + row * rowH
			if cy + lh + vh > h - pad * 1.6 then break end
			draw.SimpleText(c[1], "FracRE_Z_Label", cx, cy, INK_SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText(Fit(c[2], "FracRE_Z_Value", colW - pad * 0.9), "FracRE_Z_Value", cx, cy + lh, INK, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end

		-- the fate stamped across the photo's corner
		if not BoardMode() then
			local txt = StampText(s)
			surface.SetFont("FracRE_L_Stamp")
			local sw2, sh2 = surface.GetTextSize(txt)
			Stamp(txt, "FracRE_L_Stamp", px + pw - sw2 * 0.5, py + pw - sh2 * 0.6, -8 + (card.slot % 5) - 2, s.alive and STAMP_ALIVE or STAMP_DEAD)
		end

		-- written along the bottom, like the back of a print
		draw.SimpleText(RoleName(s), "FracRE_L_Nick", pad, h - pad * 0.6, INK_SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
		if RE.duration then
			local sec = math.max(0, math.floor(RE.duration))
			draw.SimpleText(string.format("%d:%02d", math.floor(sec / 60), sec % 60), "FracRE_L_Nick", w - pad, h - pad * 0.6, INK_SOFT, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
		end
	end

	-- tape holding it up
	if not pol then Tape(w / 2 + ((card.slot % 3) - 1) * w * 0.05, 0, w * 0.3, h * 0.04, ((card.slot % 5) - 2) * 1.4) end

	CardLight(card, w, h, nil, 32)
	if hg.Cards then hg.Cards.Face(card, w, h) end
end

-- a card at x, y (its centre); sx = horizontal squash for the flip, face(card, w, h)
local function DrawCardRaw(card, x, y, w, h, rot, sx, lift, face, shadow)
	-- dead players' cards are torn (decided once their stats are in)
	if card.tear == nil then
		local s = StatsOf(card.ply)
		if s then card.tear = (not s.alive and not BoardMode()) and TearShape() or false end
	end
	if shadow ~= false then
		-- soft shadow, further out and softer the higher the card is lifted
		local hk = math.max(card.hov or 0, 0)
		local m0 = Matrix()
		m0:Translate(Vector(x + w * 0.02 * lift * (1 + hk * 1.4), y + h * 0.022 * lift * (1 + hk * 1.6), 0))
		m0:Rotate(Angle(0, rot, 0))
		m0:Scale(Vector(math.max(sx, 0.001) * lift, math.max(card.sy or 1, 0.001) * lift, 1))
		m0:Translate(Vector(-w / 2, -h / 2, 0))
		cam.PushModelMatrix(m0, true)
			K.Shadow(0, 0, w, h, w * (0.055 + 0.05 * math.min(hk, 1)), 190 - 50 * math.min(hk, 1))
		cam.PopModelMatrix()
		draw.NoTexture()
	end
	local m = Matrix()
	m:Translate(Vector(x, y, 0))
	m:Rotate(Angle(0, rot, 0))
	m:Scale(Vector(math.max(sx, 0.001) * lift, math.max(card.sy or 1, 0.001) * lift, 1))
	m:Translate(Vector(-w / 2, -h / 2, 0))
	cam.PushModelMatrix(m, true)
		local dim = card.dim
		local ok, err = pcall(TornMask, card, w, h, function()
			face(card, w, h)
			if dim and dim > 0.005 then
				surface.SetDrawColor(0, 0, 0, 255 * dim)
				surface.DrawRect(0, 0, w, h)
			end
		end)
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
	if hg.Cards then hg.Cards.Face(c, w, h) end
end

-- draws a card at x, y with rotation / scale; flip 0..1 (0.5 = edge-on)
local function DrawCard(card, x, y, w, h, rot, scale, flip, now, shadow)
	local sx = math.abs(math.cos(flip * math.pi)) * (card.turn or 1)
	local lift = scale * (1 + math.sin(flip * math.pi) * 0.06)
	card.dX, card.dY, card.dW, card.dH, card.dRot = x, y, w * scale, h * scale, rot
	local front, own = flip >= 0.5, hg.Cards and hg.Cards.Flip(card, flip)
	card.sy = own and own.sy or nil
	if own then sx, front, rot, lift, y = own.sx * (card.turn or 1), own.front, rot + own.rot, scale * own.lift, y + own.dy * h end
	DrawCardRaw(card, x, y, w, h, rot, sx, lift, front and function(c, cw, ch) DrawFrontStyled(c, cw, ch, now) end or DrawBack, shadow)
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
	if RE.modeName and RE.modeName ~= "" then lines[#lines + 1] = RE.modeName .. " is over" end
	local alive = {}
	for _, s in ipairs(RE.list or {}) do
		if s.alive and IsValid(s.ply) then alive[#alive + 1] = s.name or NameOf(s.ply) end
	end
	if #alive == 0 then
		lines[#lines + 1] = "Nobody made it out"
	elseif #alive == 1 then
		lines[#lines + 1] = alive[1] .. " was the last one standing"
	elseif #alive <= 3 then
		lines[#lines + 1] = table.concat(alive, ", ", 1, #alive - 1) .. " and " .. alive[#alive] .. " survived"
	else
		lines[#lines + 1] = #alive .. " survived"
	end
	if RE.mvp and RE.mvp.kills > 0 then
		lines[#lines + 1] = "Most kills: " .. (RE.mvp.name or "") .. " (" .. RE.mvp.kills .. ")"
	end
	return lines
end

local function Ordinal(n)
	local s = (n % 100 >= 11 and n % 100 <= 13) and "th" or ({ "st", "nd", "rd" })[n % 10] or "th"
	return n .. s
end
local function SummaryLines(traitors)
	local bm = BoardMode()
	if bm then
		local B = Board()
		local game = bm == "brawl" and "the brawl" or "gun game"
		local lines = {}
		local win = B and B.winner
		if bm == "nwar" then
			lines = B and B.lines and table.Copy(B.lines) or { "The war is over" }
		elseif IsValid(win) then
			local ws = StatsOf(win)
			lines[1] = (ws and ws.name or NameOf(win)) .. " won " .. game
		else
			lines[1] = (bm == "brawl" and "The brawl" or "Gun game") .. " is over"
		end
		lines[#lines + 1] = "Round duration = " .. Duration(RE.duration)
		if B then
			for i, r in ipairs(B.rows) do
				if r.ply == LocalPlayer() then
					lines[#lines + 1] = "Your place = " .. Ordinal(i) .. " of " .. #B.rows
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
			lines[1] = "The hiders survived until the end"
		elseif hns.winner == 0 then
			lines[1] = "The seekers found every hider"
		else
			lines[1] = "Nobody made it out"
		end
		if hns.mine ~= nil then lines[#lines + 1] = hns.mine and "Your team won" or "Your team lost" end
		if Fresh() then
			local alive = {}
			for _, s in ipairs(RE.list or {}) do
				if s.alive and IsValid(s.ply) and s.ply:Team() == 1 then alive[#alive + 1] = s.name or NameOf(s.ply) end
			end
			if #alive > 0 and #alive <= 3 then
				lines[#lines + 1] = "Still hidden: " .. table.concat(alive, ", ")
			elseif #alive > 3 then
				lines[#lines + 1] = #alive .. " hiders still hidden"
			end
			if RE.mvp and RE.mvp.kills > 0 then
				lines[#lines + 1] = "Most found: " .. (RE.mvp.name or "") .. " (" .. RE.mvp.kills .. ")"
			end
			lines[#lines + 1] = "Round duration = " .. Duration(RE.duration)
		end
		return lines
	end
	-- any other mode can say how it went: hg.RoundEndLines = { time = CurTime(), lines = { ... } }
	local own = hg.RoundEndLines
	if own and CurTime() - own.time < 60 then
		local lines = table.Copy(own.lines)
		if Fresh() then lines[#lines + 1] = "Round duration = " .. Duration(RE.duration) end
		return lines
	end
	if Fresh() and RE.isHmcd == false then
		local lines = GenericLines()
		lines[#lines + 1] = "Round duration = " .. Duration(RE.duration)
		lines[#lines + 1] = "Casualties = " .. (RE.casualties or 0)
		local me = StatsOf(LocalPlayer())
		if me then
			lines[#lines + 1] = "Damage dealt = " .. me.dealt
			lines[#lines + 1] = "Damage received = " .. me.taken
		end
		return lines
	end
	local lines = {}
	local names, anyAlive, killers, suicide = {}, false, {}, false
	for _, t in ipairs(traitors) do
		if IsValid(t) then
			names[#names + 1] = NameOf(t)
			local s = StatsOf(t)
			local alive = s and s.alive or (not s and t:Alive())
			if alive then anyAlive = true end
			if s and not s.alive then
				if s.suicide then suicide = true
				elseif s.killedBy ~= "" then killers[#killers + 1] = s.killedBy end
			end
		end
	end
	local who = #names > 1 and ("The traitors, " .. table.concat(names, " and ") .. ",") or (#names == 1 and ("The traitor, " .. names[1] .. ",") or nil)
	if not who then
		lines[#lines + 1] = "There was no traitor"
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
			lines[#lines + 1] = who .. (#names > 1 and " have been killed" or " has been killed")
			if #killers > 0 then
				lines[#lines + 1] = table.concat(killers, " and ") .. " killed the traitor" .. (#names > 1 and "s" or "")
			elseif suicide then
				lines[#lines + 1] = "The traitor took their own life"
			end
		elseif not innocentsAlive then
			lines[#lines + 1] = who .. " killed everyone"
		else
			lines[#lines + 1] = who .. (#names > 1 and " got away" or " got away")
		end
	end
	-- a traitor who killed the other one (libraries/guilt/cl_karma_rules.lua)
	local fu = hg.FracFumbles
	if fu and CurTime() - fu.time < 60 then for i = 1, math.min(#fu.lines, 2) do lines[#lines + 1] = fu.lines[i] end end
	if Fresh() then
		lines[#lines + 1] = "Round duration = " .. Duration(RE.duration)
		lines[#lines + 1] = "Casualties = " .. (RE.casualties or 0)
		local me = StatsOf(LocalPlayer())
		if me then
			local k = math.Round(me.karma or 0)
			lines[#lines + 1] = (k < 0 and "Karma lost = " or "Karma gained = ") .. math.abs(k)
			lines[#lines + 1] = "Damage dealt = " .. me.dealt
			lines[#lines + 1] = "Damage received = " .. me.taken
		end
	end
	return lines
end

-- "The traitor, Someone, | has been killed": the last few words get a line of
-- their own, because that is the one that is painted
local function Headline(text, font, maxW, tailW)
	surface.SetFont(font)
	if surface.GetTextSize(text) <= tailW then return { text } end
	local words = string.Explode(" ", text)
	local tail, n = words[#words], #words - 1
	while n > 1 and surface.GetTextSize(words[n] .. " " .. tail) <= tailW and not string.EndsWith(words[n], ",") do
		tail = words[n] .. " " .. tail
		n = n - 1
	end
	local lines = K.Wrap(table.concat(words, " ", 1, n), font, maxW)
	lines[#lines + 1] = tail
	return lines
end

local DrawStory
-- things worth a mention, worked out from everybody's numbers
local function Mentions()
	if RE.mentions and RE.mentionsFor == RE.time and RE.mentionsLog == RE.logTime then return RE.mentions end
	local out = {}
	RE.mentions, RE.mentionsFor, RE.mentionsLog = out, RE.time, RE.logTime
	local list = RE.list or {}
	local function Best(score)
		local b, bv
		for _, s in ipairs(list) do
			local v = score(s)
			if v and v > 0 and (not bv or v > bv) then b, bv = s, v end
		end
		return b, bv
	end
	local function Add(what, s, value) if s then out[#out + 1] = { what, isstring(s) and s or s.name or "", value } end end
	local log = RE.log or {}
	for _, e in ipairs(log) do if e.by ~= "" then Add("Drew first blood", e.by, Duration(e.t)) break end end
	local s, v = Best(function(p) return p.shots >= 4 and p.hits / p.shots end)
	if s then Add("Best shot", s, string.format("%.0f%%", math.min(v, 1) * 100)) end
	s, v = Best(function(p) return p.taken end)
	if s then Add("Took the worst of it", s, tostring(v)) end
	s, v = Best(function(p) return p.shots - p.hits >= 8 and p.shots - p.hits end)
	if s then Add("Shot at nothing", s, v .. " missed") end
	if #list >= 3 then
		s = Best(function(p) return p.alive and p.dealt == 0 and p.taken + 1 end)
		if s then Add("Never raised a hand", s, "") end
	end
	s, v = Best(function(p) return p.dealt end)
	if s then Add("Did the most harm", s, tostring(v)) end
	if #log > 1 then Add("Last to go", log[#log].who, Duration(log[#log].t)) end
	return out
end

-- under the figures: who died, in order, and the mentions beside it
function DrawStory(cx, half, y, bottom, age, a)
	if not Fresh() then return end
	local log = RE.log or {}
	local notes = Mentions()
	local headH, rowH = U(40), U(33)
	local rows = math.floor((bottom - y - headH) / rowH)
	if rows < 1 or (#log == 0 and #notes == 0) then return end
	local gap = U(34)
	local colW = half - gap
	local both = #log > 0 and #notes > 0
	local function Col(title, x, list, delay, line)
		local hk = Ease((age - delay) / 0.4) * a
		if hk <= 0 then return end
		draw.SimpleText(title, "FracK_Sub", x, y, Color(232, 227, 216, 255 * hk), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		-- more than fits: it turns the page by itself
		local pages = math.ceil(#list / rows)
		local t = math.max(0, age - delay - 1) / 4.5
		local page = pages > 1 and math.floor(t) % pages or 0
		local turn = pages > 1 and math.min((t % 1) * 9, (1 - t % 1) * 9, 1) or 1
		if pages > 1 then draw.SimpleText((page + 1) .. " of " .. pages, "FracK_Note", x + colW, y + U(12), Color(130, 126, 119, 255 * hk), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP) end
		for i = 1, rows do
			local e = list[page * rows + i]
			if not e then break end
			local k = Ease((age - delay - 0.15 - i * 0.09) / 0.4) * a * turn
			if k > 0 then line(e, x, y + headH + (i - 1) * rowH, k) end
		end
	end
	local me = NameOf(LocalPlayer())
	local x1 = both and cx - half or cx - colW / 2
	if #log > 0 then
		Col("How it went", x1, log, 1.5, function(e, x, ry, k)
			draw.SimpleText(Duration(e.t), "FracK_Small", x, ry + U(3), Color(142, 137, 129, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			local text = e.own and (e.who .. " took their own life") or e.by ~= "" and (e.by .. " killed " .. e.who) or (e.who .. " died")
			local tx, ww = x + U(58), 0
			if e.wep ~= "" and not e.own then
				ww = draw.SimpleText(K.Fit(e.wep, "FracK_Note", U(130)), "FracK_Note", x + colW, ry + U(5), Color(130, 126, 119, 255 * k), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP) + U(12)
			end
			local mine = e.who == me or e.by == me
			local v = mine and 246 or 206
			draw.SimpleText(K.Fit(text, "FracK_Text", colW - U(58) - ww), "FracK_Text", tx, ry, Color(v, v * 0.985, v * 0.95, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end)
	end
	if #notes > 0 then
		Col("Worth a mention", both and cx + gap or x1, notes, 1.9, function(e, x, ry, k)
			local lw = draw.SimpleText(e[1], "FracK_Small", x, ry + U(3), Color(150, 145, 137, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			local vw = 0
			if e[3] ~= "" then vw = draw.SimpleText(e[3], "FracK_Small", x + colW, ry + U(3), Color(150, 145, 137, 255 * k), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP) + U(14) end
			draw.SimpleText(K.Fit(e[2], "FracK_Text", colW - lw - vw - U(14)), "FracK_Text", x + colW - vw, ry, Color(238, 234, 225, 255 * k), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		end)
	end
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

---------------------------------------------------------------------------
-- the mode that was just played, in huge letters on the wall behind it all: a block of lines
-- pulled to the same width, like a poster, one line after the other wiped in and decoding.
-- x, y, w, h: the room for it. a: how strong (0..1)
---------------------------------------------------------------------------
K.Fonts("FracRE_Mode", function(mk) mk("FracRE_Mode", math.min(170, 250 * 1080 / math.max(ScrH(), 1)), 400, K.HEAD) end)

-- one word a line, little words stay with their neighbour: "HIDE AND / SEEK"
local function PosterLines(name)
	local out = {}
	for word in string.gmatch(string.upper(name), "%S+") do
		local n = #out
		if n > 0 and out[n] ~= "HOMICIDE" and (#word <= 3 or #out[n] <= 3) then out[n] = out[n] .. " " .. word else out[n + 1] = word end
	end
	return out
end

function hg.DrawRoundEndMode(panel, x, y, w, h, a)
	local name = Fresh() and RE.fullName or ""
	if name == "" or a <= 0 then return end
	local P = panel.ModePoster
	if not P or P.name ~= name or P.w ~= w or P.h ~= h then
		P = { name = name, w = w, h = h, at = P and P.name == name and P.at or RealTime(), lines = {} }
		panel.ModePoster = P
		surface.SetFont("FracRE_Mode")
		local total = 0
		for i, text in ipairs(PosterLines(name)) do
			local tw, th = surface.GetTextSize(text)
			local s = math.min(w / math.max(tw, 1), h * 0.52 / th)
			P.lines[i] = { text = text, tw = tw, th = th, s = s }
			total = total + th * s * 0.86
		end
		local fit = math.min(1, h / math.max(total, 1))
		local ly = y + (h - total * fit) / 2
		for _, l in ipairs(P.lines) do
			l.s = l.s * fit
			l.y = ly + l.th * l.s * 0.43
			ly = ly + l.th * l.s * 0.86
		end
	end
	local t = RealTime() - P.at - 0.35
	local drift = math.sin(RealTime() * 0.11) * U(7)
	for i, l in ipairs(P.lines) do
		local k = K.InOut((t - (i - 1) * 0.22) / 0.9)
		if k > 0 then
			local cx = x + w / 2 + (i % 2 == 1 and drift or -drift)
			local lw = l.tw * l.s
			render.SetScissorRect(0, 0, math.ceil(cx - lw / 2 + lw * k), ScrH(), true)
			K.Tilt(panel, cx, l.y, 0, l.s)
			draw.SimpleText(K.Say("re_mode" .. i, l.text, 0.3 + (i - 1) * 0.22, 0.9), "FracRE_Mode", cx - l.tw / 2, l.y, Color(232, 227, 217, 30 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			K.TiltEnd()
			render.SetScissorRect(0, 0, 0, 0, false)
		end
	end
	draw.NoTexture()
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
	-- a mode with a banner of its own asks for a moment and opens this when it is done
	if hg.RoundEndWait and hg.RoundEndWait() then return end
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
	-- (a mode may have a song of its own for its end)
	local own = false
	for _, on in pairs(hg.RoundEndSongs or {}) do own = own or on() end
	if UI and UI.Music and not own then UI.Music.Play("roundend") end
	timer.Simple(0.05, function() surface.PlaySound(SND.shuffle) end) -- after the stopsound

	-- sizes
	local bigW, bigH = U(560), U(850)
	local mvpW, mvpH = U(330), U(490)
	local stackW, stackH = U(280), U(415)
	local bigX, bigY = U(335), U(520)
	-- the right side sits in the middle of what is left, whatever the screen's shape
	local rightX = math.floor((U(815) + W - U(60)) / 2)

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
			mvpCard = NewCard(mvp, BoardMode() and BoardMode() ~= "nwar" and "Winner" or "MVP", "M", true)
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
				local c = NewCard(r.ply, i == 1 and (B.mode == "nwar" and "MVP" or "Winner") or nil, "M", i == 1)
				c.row, c.rank = r, i
				-- the shared count takes each victim once; there the dead come back
				local s = B.mode == "nwar" and StatsOf(r.ply)
				if s then s.kills = r.kills end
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
	local CAR_STEP, CAR_R = 0.6, U(370)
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
			if not c.flipDoneAt and now >= c.flipAt + (hg.Cards and hg.Cards.FlipLen(c) or 0.32) then c.flipDoneAt = now end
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
		-- the blurred world shows only while the screen fades in over it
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
		-- the lamp hangs over your card
		K.Ground(w, h, 0.2, 0.34)
		draw.NoTexture()
		-- what was played, on the wall; the cracks run over it
		hg.DrawRoundEndMode(self, U(670), U(60), w - U(670) - U(50), h - U(180), a)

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
				K.Line(c.x1 + 1, c.y1 + 1, c.x2 + 1, c.y2 + 1, 1, 0, 0, 0, c.a * 0.8 * k)
				K.Line(c.x1, c.y1, c.x2, c.y2, 1, 235, 235, 235, c.a * k)
			end
		end

		local xmas = hg.Theme and hg.Theme.Christmas and hg.Theme.Christmas() and hg.Theme.DrawHolly
		if xmas then
			-- Christmas theme: baubles along the top, holly in two corners, a greeting
			local m = U(22)
			hg.Theme.DrawBaubleLine(m + U(34), m, w - (m + U(34)) * 2, a)
			hg.Theme.DrawHolly(m + U(4), m + U(4), U(30), a)
			hg.Theme.DrawHolly(w - m - U(4), h - m - U(4), U(30), a)
			draw.SimpleText("Merry Christmas", "FracRE_Hint", m + U(10), h - m - U(8), Color(150, 150, 150, 160), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
		end
		surface.SetAlphaMultiplier(1)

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
		local maxW = 2 * math.min(w - U(50) - rightX, rightX - U(800))
		local colHalf = math.min(U(500), rightX - U(825))
		local ly = U(44)
		local heads, figures = 0, {}
		for i, entry in ipairs(lineSc) do
			local k = Ease((age - 0.4 - i * 0.16) / 0.45)
			if entry.head then
				heads = heads + 1
				local text = entry.head.text
				if heads == 1 then
					-- how it ended, in as many lines as it needs, the last one painted
					local font = "FracK_Title"
					local wrapped = Headline(text, font, maxW, U(720))
					if #wrapped > 2 then font = "FracK_Head" wrapped = Headline(text, font, maxW, U(430)) end
					surface.SetFont(font)
					local _, fh = surface.GetTextSize("A")
					for n, line in ipairs(wrapped) do
						local lw = K.TextW(line, font)
						local last = n == #wrapped
						if last then
							K.Stroke(rightX - lw / 2 - U(30), ly + fh * 0.02, lw * 1.24 + U(74), fh, K.Out((age - 0.75) / 0.6), 222, 217, 206, 255 * a)
						end
						local painted = last and math.Clamp((age - 0.8) / 0.3, 0, 1) or 0
						local v = Lerp(painted, 240, 18)
						draw.SimpleText(line, font, rightX, ly, Color(v, v, v, 255 * k * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
						ly = ly + fh * 1.06
					end
					ly = ly + U(8)
				else
					K.Text(Fit(text, "FracK_Large", maxW), "FracK_Large", rightX, ly + (1 - k) * U(8), Color(204, 200, 192, 255 * k * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
					ly = ly + U(38)
				end
			else
				figures[#figures + 1] = { entry, k }
			end
		end
		-- the figures in a row, big, what they are underneath
		if #figures > 0 then
			ly = ly + U(10)
			local fh = draw.GetFontHeight("FracRE_Fig")
			local cell = colHalf * 2 / math.max(#figures, 3)
			local x0 = rightX - cell * (#figures - 1) / 2
			for i, f in ipairs(figures) do
				local entry, k = f[1], f[2]
				if k > 0 then
					local x, y = x0 + (i - 1) * cell, ly + (1 - k) * U(12)
					K.Text(entry.value.text, "FracRE_Fig", x, y, Color(240, 236, 227, 255 * k * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
					draw.SimpleText(entry.label.text, "FracK_Small", x, y + fh * 0.94, Color(166, 161, 153, 255 * k * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
				end
			end
			ly = ly + fh + U(30)
		end
		if not BoardMode() then DrawStory(rightX, colHalf, ly + U(18), U(790) - stackH / 2 - U(14), age, a) end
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
			draw.SimpleText("Kills", "FracRE_Hint", right, top - U(6), Color(130, 130, 130, 255 * hk), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
			if showStage then
				draw.SimpleText(BoardMode() == "gungame" and "Level" or BoardMode() == "nwar" and "Deaths" or "Stage", "FracRE_Hint", stageX, top - U(6), Color(130, 130, 130, 255 * hk), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
			end
			top = top + U(4)
			if #boardCards == 0 then
				local dots = string.rep(".", math.floor(now * 3) % 4)
				draw.SimpleText("Counting" .. dots, "FracRE_StatL", rightX, top + U(30), Color(140, 140, 140, 220 * hk), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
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
						if c.ply == me then K.Grad("l", left - U(12), y, colHalf * 2 + U(24), rh, 255, 250, 240, 34 * ra) end
						if hv > 0.01 then K.Grad("l", left - U(12), y, colHalf * 2 + U(24), rh, 255, 250, 240, 30 * math.min(hv, 1) * ra) end
						-- place; the winner's is painted
						local rs = U(36)
						local rx = x0
						local num = tostring(c.rank)
						local nv = c.rank == 1 and 18 or c.rank <= 3 and 236 or 140
						if c.rank == 1 then K.Stroke(rx - U(8), cy - U(18), U(66), U(36), K.Out((now - c.dealAt) / 0.5), 222, 217, 206, 255 * ra) end
						draw.SimpleText(num, "FracK_Num", rx + rs / 2, cy, Color(nv, nv, nv, 255 * ra), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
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
						if c.row.color then
							surface.SetDrawColor(c.row.color.r, c.row.color.g, c.row.color.b, 255 * ra)
							surface.DrawRect(ax + as, ay, U(5), as)
						end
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
						-- where it grows from when opened, and where it can be clicked
						c.dH = as * 1.5
						c.dW = c.dH * stackW / stackH
						c.dX, c.dY, c.dRot = ax + as / 2, cy, 0
						c.rowRect = { left - U(12), y, colHalf * 2 + U(24), rh }
					end
				end
				if boardMax > 0 then
					draw.SimpleText(string.format("Scroll for everyone (%d to %d of %d)", boardOff + 1, math.min(#boardCards, boardOff + maxRows), #boardCards), "FracRE_Hint", rightX, U(1018), Color(130, 130, 130, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
				else
					draw.SimpleText("Click a name to see their card", "FracRE_Hint", rightX, U(1018), Color(130, 130, 130, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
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
					local flip = math.Clamp((now - c.flipAt) / (hg.Cards and hg.Cards.FlipLen(c) or 0.32), 0, 1)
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
				K.Disc(dx0 + (i - 1) * dw, U(1012), on and U(4) or U(2.4), 232, 229, 221, (on and 240 or 80) * a)
			end
			draw.SimpleText("Scroll to look through everyone, click a card to turn it over", "FracRE_Hint", rightX, U(1026), Color(130, 130, 130, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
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
			local flip = math.Clamp((now - c.flipAt) / (hg.Cards and hg.Cards.FlipLen(c) or 0.32), 0, 1)
			-- straightens up and leans a little towards the cursor while lifted
			local lean = (c.hoverU - 0.5) * 3 * hk
			DrawCard(c, x, y, cw, ch, Lerp(Ease(dk), rot - 18, rot) * (1 - hk * 0.85) + lean, 1 + c.hov * 0.045, flip, now)
		end
		if yours then
			Featured(yours, bigX, bigY, bigW, bigH, -3, -bigW)
			Featured(mvpCard, bigX + U(300), bigY + U(275), mvpW, mvpH, 2, -mvpW)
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
				local label = zc.showLook and ((IsValid(zc.ply) and not zc.ply:IsBot()) and "Steam picture" or "Portrait") or "Appearance"
				surface.SetFont("FracK_Num")
				local lw, lh = surface.GetTextSize(label)
				local bw, bh = lw + U(70), lh + U(24)
				local bx, by = math.floor(w / 2 + tw / 2 + U(30)), math.floor(h / 2 - bh / 2)
				if bx + bw > w - U(20) then bx, by = math.floor(w / 2 - bw / 2), math.floor(h / 2 + th / 2 - bh) end
				zoom.btn = { x = bx, y = by, w = bw, h = bh }
				local mx, my = self:CursorPos()
				local hot = mx >= bx and mx <= bx + bw and my >= by and my <= by + bh
				zoom.btnHov = K.To(zoom.btnHov or 0, hot and 1 or 0, 14)
				K.Painted(label, "FracK_Num", bx + U(20), by + bh / 2, 0, K.Out(zoom.btnHov), ha)
				if zc.showLook and not zc.full then
					draw.SimpleText("Developing...", "FracRE_Hint", bx + U(20), by + bh + U(4), Color(140, 140, 140, 200 * ha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				end
				draw.SimpleText("Click anywhere else to put it back", "FracRE_Hint", w / 2, h - U(30), Color(140, 140, 140, 255 * ha), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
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
		local text = left > 0 and ("Continue in " .. math.ceil(left)) or "Continue"
		-- a clicked-too-early shake
		local dk = math.max(0, 1 - (RealTime() - (self.denyAt or 0)) / 0.35)
		local jx = math.sin(RealTime() * 70) * U(9) * dk
		self.contK = K.To(self.contK or 0, left <= 0 and IsValid(self.cont) and self.cont:IsHovered() and 1 or 0, 14)
		K.Painted(text, "FracK_Head", w - U(64) + jx, h - U(66), 2, K.Out(self.contK), a, left > 0 and 150 or 236)
	end
	-- CONTINUE only works once the countdown has run out
	function pnl:ContinueLeft()
		return RE.endTime and math.max(0, RE.endTime - CurTime() - 1.2) or 20
	end
	local cont = vgui.Create("DButton", pnl)
	cont:SetSize(U(470), U(70))
	cont:SetPos(W - U(36) - U(470), H - U(36) - U(64))
	cont:SetText("")
	cont.Paint = function() return true end
	pnl.cont = cont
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
		RE.list, RE.byPly, RE.mvp, RE.endTime, RE.log = nil, nil, nil, nil, nil
	end
	local pnl = hg.FracRoundEndPanel
	-- the results are in, but whatever should have opened the cards did not
	if not IsValid(pnl) and zb and zb.ROUND_STATE == 3 and RE.list and CurTime() - (RE.time or 0) > 7
		and (RE.endTime or 0) - CurTime() > 3 and RealTime() - (RE.openedAt or -100) > 45 and not RTVUp()
		and not (hg.RoundEndWait and hg.RoundEndWait()) then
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
