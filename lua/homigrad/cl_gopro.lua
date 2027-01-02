-- The GoPro (hg_gopro, needs hg_allow_gopro on the server): a small wide camera on the front of
-- the helmet, like footage from now.
--
--   the mount    it follows the head, but the steps and the jerks of the neck are taken out the
--                way the stabiliser in such a camera does. What you aim at stays where you aim
--   shots        a short hard shiver, and the picture wobbles like jelly because the sensor is
--                read line by line. Explosions close by the same, but more
--   the lens     straight lines bend towards the edge, a little darker in the corners
--   the light    it has to get used to it: out of a dark room the street is white for a moment
--   the picture  hard and sharp, quiet colours, grain where it is dark
--
--
-- The body cam (police in Homicide: sv_bodycam.lua) is the same thing worn on the chest: a cheaper
-- one. Its lens is rounder and black in the corners, colours come apart towards the edge, the
-- picture breaks into blocks when it is swung round, it smears and crackles in the dark, and the
-- glass has been wiped with a sleeve. It comes up level with the sights when they aim.
--
-- hg_bodycam 0/1         off: police see through their own eyes, everybody decides that for themselves
-- hg_gopro_overlay 0/1  the small print in the corner    hg_gopro_lens 0/1  the bent edges

hg = hg or {}
hg.GoPro = hg.GoPro or {}
local G = hg.GoPro

local cvOver = CreateClientConVar("hg_gopro_overlay", "1", true, false, "GoPro: recording text in the corner", 0, 1)
local cvLens = CreateClientConVar("hg_gopro_lens", "1", true, false, "GoPro: curved wide lens", 0, 1)
local cvBody = CreateClientConVar("hg_bodycam", "1", true, false, "See through the body cam when you are police", 0, 1)
local cvOn, cvAllow, cvPos, cvX, cvY, cvZ
local sin, cos, clamp, min, max, exp, abs = math.sin, math.cos, math.Clamp, math.min, math.max, math.exp, math.abs
local IsValid, CurTime = IsValid, CurTime
local function Near(a, b, rate, dt) return a + (b - a) * (1 - exp(-rate * dt)) end

local st = { shock = 0, jelly = 0, expo = 1, lum = 0.4 }

-- is this one looking through a body cam
function G.Worn(ply) return cvBody:GetBool() and IsValid(ply) and ply:GetNWBool("hgBodyCam", false) and ply:Alive() end
-- a camera that is not in the eyes, whichever of them it is
function hg.LensOn()
	cvOn, cvAllow = cvOn or GetConVar("hg_gopro"), cvAllow or GetConVar("hg_allow_gopro")
	if G.Worn(LocalPlayer()) then return true end
	if hg.ExecutionCam and hg.ExecutionCam.on then return true end -- (cl_execution_cam.lua)
	return cvOn and cvOn:GetBool() or false
end

function G.Active() return st.drawn ~= nil and FrameNumber() - st.drawn <= 1 end
function G.Shock(much) st.shock = min(st.shock + much, 1.6) st.jelly = min(st.jelly + much, 1.6) end

local hull = { mins = Vector(-1.5, -1.5, -1.5), maxs = Vector(1.5, 1.5, 1.5), mask = MASK_SOLID }

-- body: the ragdoll when they are down. ang: where they look, with everything that moves the view
function GoProCam(ply, _, ang, zoom, _, _, body)
	cvAllow, cvPos = cvAllow or GetConVar("hg_allow_gopro"), cvPos or GetConVar("hg_allow_gopro_pos")
	local worn = G.Worn(ply)
	if not IsValid(ply) or not ply:Alive() or not worn and (not cvAllow or not cvAllow:GetBool()) then return end
	body = IsValid(body) and body or ply
	local id = body:LookupAttachment("eyes")
	local eye = id and id > 0 and body:GetAttachment(id)
	if not eye then return end

	local now = CurTime()
	local down = body ~= ply
	local dt = clamp(now - (st.at or 0), 0, 0.1)
	local again = not st.at or now - st.at > 0.4 or now < st.at
	st.at = now

	-- where the head is over the feet: that part is smoothed, the walking itself is not, so it never lags behind
	local base = body:GetPos()
	local off = eye.Pos - base
	if again or not st.off then
		st.off, st.ang, st.slow = off, Angle(ang), Angle(eye.Ang)
	elseif st.body ~= body and st.eye then
		st.off = st.eye - base -- (falling over or getting up: go on from where it was)
	end
	st.body = body
	local r = down and 20 or 13
	if st.off:DistToSqr(off) > 40 * 40 then st.off = off end
	st.off = Vector(Near(st.off.x, off.x, r, dt), Near(st.off.y, off.y, r, dt), Near(st.off.z, off.z, down and 20 or 10, dt))
	st.eye = base + st.off

	-- what is left of the head's own nodding
	st.slow = LerpAngle(1 - exp(-3.5 * dt), st.slow, eye.Ang)
	local nodP = clamp(math.AngleDifference(eye.Ang.p, st.slow.p), -14, 14) * (down and 0 or 0.16)
	local nodR = clamp(math.AngleDifference(eye.Ang.r, st.slow.r), -14, 14) * (down and 0 or 0.2)
	local want = Angle(ang.p + nodP, ang.y, down and ang.r or clamp(math.NormalizeAngle(ang.r), -25, 25) * 0.6 + nodR)
	local q = 1 - exp(-(down and 13 or 30) * dt)
	st.ang = LerpAngle(q, st.ang, want)

	st.shock = Near(st.shock, 0, 10, dt)
	st.jelly = Near(st.jelly, 0, 6, dt)
	local s, t = st.shock, RealTime()
	local out = Angle(st.ang.p + s * (1.5 * sin(t * 173) - 0.9), st.ang.y + s * 0.9 * sin(t * 211 + 1), st.ang.r + s * 2.1 * sin(t * 149 + 2))

	-- on the front of the helmet; closer to the eye behind the sights
	local wep = ply:GetActiveWeapon()
	st.aim = Near(st.aim or 0, not down and IsAimingNoScope and IsAimingNoScope(ply) and 1 or 0, 9, dt)
	local f, rt, up = out:Forward(), out:Right(), out:Up()
	local org = st.eye + up * Lerp(st.aim, 4.6, 3) + f * Lerp(st.aim, 3.4, 2.6) + rt * Lerp(st.aim, 1.6, 0.8)
	st.worn = worn
	if worn then
		-- on the strap, left of the middle: it hangs on the chest, so it turns with it and only
		-- half looks up and down with them
		local flat = Angle(clamp(out.p, -50, 60) * 0.4, out.y, 0)
		local cf, cr, cu = flat:Forward(), flat:Right(), flat:Up()
		local a = st.aim * st.aim * (3 - 2 * st.aim)
		local low = down and 3 or 6.4
		-- (it rises and falls with every breath, and swings a little on the cloth)
		local b = sin(CurTime() * 1.5)
		org = LerpVector(a, st.eye - cu * (low - 0.14 * b) + cf * (down and 4 or 5.6) - cr * 2.6, st.eye + up * 2.7 + f * 1.8 - rt * 0.9)
		local v = body:GetVelocity()
		local side = clamp(v:Dot(cr) / 160, -1, 1)
		st.swing = Near(st.swing or 0, side, 5, dt)
		out = Angle(out.p + 0.25 * b * (1 - a), out.y, out.r + (2.2 * st.swing - 0.6) * (1 - 0.6 * a))
	end
	if cvPos and not worn and cvPos:GetBool() then
		cvX, cvY, cvZ = cvX or GetConVar("hg_gopro_x"), cvY or GetConVar("hg_gopro_y"), cvZ or GetConVar("hg_gopro_z")
		org = org + f * cvX:GetFloat() + rt * cvY:GetFloat() + up * cvZ:GetFloat()
	end
	hull.start, hull.endpos, hull.filter = st.eye, org, { ply, body, wep, ply:GetVehicle() }
	org = util.TraceHull(hull).HitPos

	st.drawn = FrameNumber()
	-- how fast the picture is swung round: that is what breaks it up
	local turn = st.was and (abs(math.AngleDifference(out.y, st.was.y)) + abs(math.AngleDifference(out.p, st.was.p))) / max(dt, 0.004) or 0
	st.was = Angle(out)
	st.fast = Near(st.fast or 0, clamp((turn - 140) / 420, 0, 1), turn > 140 and 16 or 5, dt)
	return { origin = org, angles = out, fov = (worn and Lerp(st.aim, 112, 100) or 106) + (zoom or 0), drawviewer = true, znear = 0.7 }
end

---------------------------------------------------------------------------
-- shots and blasts
---------------------------------------------------------------------------
hook.Add("PostEntityFireBullets", "hg_gopro", function(ent, bullet)
	if not G.Active() or not IsValid(ent) then return end
	local me = LocalPlayer()
	local by = ent:IsPlayer() and ent or ent.GetOwner and ent:GetOwner()
	local hard = clamp(((istable(bullet) and tonumber(bullet.Damage)) or 25) / 45, 0.35, 1.3)
	if by == me then G.Shock(0.42 * hard) return end
	local d = ent:GetPos():Distance(EyePos())
	if d < 260 then G.Shock(0.35 * hard * (1 - d / 260)) end
end)
-- (anything else that hits the view hard: explosions, blows, falls)
local lastPunch = 0
hook.Add("Think", "hg_gopro", function()
	if not G.Active() or not GetAllViewPunchAngles then return end
	local a = GetAllViewPunchAngles()
	local n = a and abs(a[1]) + abs(a[2]) + abs(a[3]) or 0
	if n - lastPunch > 5 then G.Shock(clamp((n - lastPunch) / 45, 0, 0.6)) end
	lastPunch = n
end)

---------------------------------------------------------------------------
-- the picture
---------------------------------------------------------------------------
local LENS = CreateMaterial("hg_gopro_lens", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$ignorez"] = 1, ["$vertexcolor"] = 1 })
local GX, GY = 24, 14
local px, py, pu, pv, pc, at = {}, {}, {}, {}, {}, Vector()
local function Lens(w, h, bend, jelly, edge, r, g, b)
	local n, asp, t = 0, w / h, RealTime()
	local corner = asp * asp + 1
	r, g, b = r or 1, g or 1, b or 1
	for j = 0, GY do
		local v = j / GY
		-- read out from the top to the bottom: a shiver runs down through the picture
		local wob = jelly * (0.0065 * sin(v * 17 - t * 95) + 0.003 * sin(v * 39 + t * 140))
		for i = 0, GX do
			local u = i / GX
			local dx, dy = u * 2 - 1, v * 2 - 1
			local r2 = (dx * dx * asp * asp + dy * dy) / corner
			local s = (1 + bend * r2) / (1 + edge)
			n = n + 1
			px[n], py[n] = u * w, v * h
			pu[n] = clamp(0.5 + dx * s * 0.5 + wob, 0.001, 0.999)
			pv[n] = clamp(0.5 + dy * s * 0.5 + wob * 0.4, 0.001, 0.999)
			pc[n] = 255 * (1 - (edge > 0 and 0.3 or 0) * r2 * r2)
		end
	end
	mesh.Begin(MATERIAL_QUADS, GX * GY)
	local row = GX + 1
	for j = 0, GY - 1 do
		for i = 1, GX do
			local a = j * row + i
			for q = 1, 4 do
				local k = q == 1 and a or q == 2 and a + 1 or q == 3 and a + 1 + row or a + row
				at:SetUnpacked(px[k], py[k], 0)
				mesh.Position(at)
				mesh.TexCoord(0, pu[k], pv[k])
				mesh.Color(pc[k] * r, pc[k] * g, pc[k] * b, 255)
				mesh.AdvanceVertex()
			end
		end
	end
	mesh.End()
end
-- the same three times over, one colour each, and red bent a little less than blue
local LENS_ADD = CreateMaterial("hg_gopro_lens_add", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$ignorez"] = 1, ["$vertexcolor"] = 1, ["$additive"] = 1 })
local function LensApart(w, h, bend, jelly, apart)
	render.SetMaterial(LENS)
	Lens(w, h, bend - apart, jelly, bend, 1, 0, 0)
	render.SetMaterial(LENS_ADD)
	Lens(w, h, bend, jelly, bend, 0, 1, 0)
	Lens(w, h, bend + apart, jelly, bend, 0, 0, 1)
end

-- the round black edge of a cheap wide lens: a ring of triangles, soft on the inside
local RIM = CreateMaterial("hg_bodycam_rim", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$ignorez"] = 1, ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$nocull"] = 1 })
local SEG = 48
local function Rim(w, h)
	-- (a rounded box rather than a circle: nothing in the middle of any edge is lost)
	render.SetMaterial(RIM)
	mesh.Begin(MATERIAL_TRIANGLES, SEG * 4)
	local function V(i, k, a)
		local t = i / SEG * math.pi * 2
		local c, s = cos(t), sin(t)
		local e = 1 / (abs(c) ^ 5 + abs(s) ^ 5) ^ 0.2
		at:SetUnpacked(w / 2 + c * e * k * w / 2, h / 2 + s * e * k * h / 2, 0)
		mesh.Position(at)
		mesh.Color(2, 3, 5, a)
		mesh.AdvanceVertex()
	end
	for i = 0, SEG - 1 do
		V(i, 0.86, 0) V(i, 1.02, 215) V(i + 1, 1.02, 215)
		V(i, 0.86, 0) V(i + 1, 1.02, 215) V(i + 1, 0.86, 0)
		V(i, 1.02, 215) V(i, 1.6, 255) V(i + 1, 1.6, 255)
		V(i, 1.02, 215) V(i + 1, 1.6, 255) V(i + 1, 1.02, 215)
	end
	mesh.End()
end

-- squares: the picture once more, very small, blown up without any smoothing
local small, SMALL
local function Blocks(w, h, a)
	if not small then
		small = GetRenderTargetEx("hg_bodycam_small", 128, 128, RT_SIZE_NO_CHANGE, MATERIAL_RT_DEPTH_NONE, 1, 0, IMAGE_FORMAT_RGB888)
		SMALL = CreateMaterial("hg_bodycam_small", "UnlitGeneric", { ["$basetexture"] = "hg_bodycam_small", ["$ignorez"] = 1, ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1 })
		SMALL:SetTexture("$basetexture", small)
	end
	render.PushRenderTarget(small)
	cam.Start2D()
	surface.SetMaterial(LENS)
	surface.SetDrawColor(255, 255, 255, 255)
	surface.DrawTexturedRect(0, 0, 128, 128)
	cam.End2D()
	render.PopRenderTarget()
	cam.Start2D()
	render.PushFilterMag(TEXFILTER.POINT)
	render.PushFilterMin(TEXFILTER.POINT)
	surface.SetMaterial(SMALL)
	-- not everywhere: a bad encoder gives up in strips
	local rows, t = 16, math.floor(RealTime() * 15)
	for i = 0, rows - 1 do
		local k = util.SharedRandom("bodycam", 0, 1, t * 31 + i)
		if k < 0.35 + 0.5 * a then
			local x = util.SharedRandom("bodycamx", -0.15, 0.6, t * 17 + i)
			local len = 0.35 + 0.6 * k
			local x0, x1 = max(math.floor(x * 16) / 16, 0), min(math.ceil((x + len) * 16) / 16, 1)
			surface.SetDrawColor(255, 255, 255, 235 * a * (0.55 + 0.45 * k))
			surface.DrawTexturedRectUV(x0 * w, i / rows * h, (x1 - x0) * w, h / rows, x0, i / rows, x1, (i + 1) / rows)
		end
	end
	render.PopFilterMag()
	render.PopFilterMin()
	cam.End2D()
end
local GLASS = Material("fractured/bodycam/glass")


local grain
local function Grain()
	if grain then return grain end
	local rt = GetRenderTargetEx("hg_gopro_grain", 128, 128, RT_SIZE_NO_CHANGE, MATERIAL_RT_DEPTH_NONE, 0, 0, IMAGE_FORMAT_RGBA8888)
	render.PushRenderTarget(rt)
	cam.Start2D()
	render.Clear(0, 0, 0, 255)
	for x = 0, 127 do
		for y = 0, 127 do
			local c = math.random(0, 255)
			c = c * c / 255
			surface.SetDrawColor(c * 0.9, c * 0.85, c, 255)
			surface.DrawRect(x, y, 1, 1)
		end
	end
	cam.End2D()
	render.PopRenderTarget()
	grain = CreateMaterial("hg_gopro_grain", "UnlitGeneric", { ["$basetexture"] = "hg_gopro_grain", ["$additive"] = 1, ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$ignorez"] = 1 })
	grain:SetTexture("$basetexture", rt)
	return grain
end

-- how bright it is where the camera points
local look = { mask = MASK_OPAQUE }
local RAYS = { { 0, 0, 2 }, { 0, 22, 1 }, { 0, -22, 1 }, { -16, 0, 1 }, { 14, 0, 1 } }
local function Meter()
	local eye, a, sum, n = EyePos(), EyeAngles(), 0, 0
	for _, r in ipairs(RAYS) do
		look.start, look.endpos, look.filter = eye, eye + (a + Angle(r[1], r[2], 0)):Forward() * 6000, LocalPlayer()
		local tr = util.TraceLine(look)
		local l = 1.15
		if not tr.HitSky then
			local c = render.ComputeLighting(tr.HitPos + tr.HitNormal, tr.HitNormal) + render.ComputeDynamicLighting(tr.HitPos + tr.HitNormal, tr.HitNormal)
			l = min(max(c.x, c.y, c.z), 1.6)
		end
		sum, n = sum + l * r[3], n + r[3]
	end
	return sum / n
end

local MOD = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 0.84, ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }

hook.Add("RenderScreenspaceEffects", "hg_gopro", function()
	if not G.Active() then return end
	local now, dt = RealTime(), min(FrameTime(), 0.1)
	if now > (st.meter or 0) then st.meter, st.lum = now + 0.12, Meter() end
	-- dark is opened up, bright closed down; opening takes longer
	local want = clamp((0.5 / (st.lum + 0.12)) ^ 0.42, 0.78, 1.55)
	st.expo = Near(st.expo, want, want < st.expo and 2.4 or 1.1, dt)
	local e = st.expo
	local worn = st.worn
	local dark = clamp((e - 1.02) / 0.4, 0, 1)
	MOD["$pp_colour_colour"] = worn and 0.74 - 0.22 * dark or 0.84
	MOD["$pp_colour_contrast"] = 1.06 * e
	MOD["$pp_colour_brightness"] = -0.018 + 0.012 * (e - 1)
	MOD["$pp_colour_addg"] = 0.004
	MOD["$pp_colour_addb"] = 0.008
	if worn then -- (cold, a bit green, and black never quite black)
		MOD["$pp_colour_contrast"] = 1.13 * e
		MOD["$pp_colour_brightness"] = -0.03 + 0.03 * dark
		MOD["$pp_colour_addr"], MOD["$pp_colour_addg"], MOD["$pp_colour_addb"] = -0.006, 0.006, 0.014
		-- long exposures: it smears, more the darker it is
		if dark > 0.05 then DrawMotionBlur(0.75 - 0.35 * dark, 0.3 + 0.4 * dark, 0) end
	else
		MOD["$pp_colour_addr"] = 0
	end
	DrawColorModify(MOD)
	DrawBloom(0.78, 0.55 * e, 5, 5, 1, 1, 1, 1, 1)
	DrawSharpen(worn and 1.1 or 0.55, worn and 1 or 0.9)

	local bend = cvLens:GetBool() and (worn and 0.3 or 0.13) or 0
	local w, h = ScrW(), ScrH()
	if bend > 0 or st.jelly > 0.02 then
		render.UpdateScreenEffectTexture()
		cam.Start2D()
		if worn and bend > 0 then LensApart(w, h, bend, st.jelly, 0.012)
		else render.SetMaterial(LENS) Lens(w, h, bend, st.jelly, bend) end
		cam.End2D()
	end
	local broke = worn and max(st.fast or 0, st.shock * 0.6) or 0
	if broke > 0.12 then
		render.UpdateScreenEffectTexture()
		Blocks(w, h, min((broke - 0.12) * 0.75, 0.6))
	end
	local a = 5 + 30 * clamp((e - 1) / 0.5, 0, 1)
	local g = Grain()
	cam.Start2D()
	surface.SetMaterial(g)
	surface.SetDrawColor(255, 255, 255, a)
	local u, v = math.random(), math.random()
	surface.DrawTexturedRectUV(0, 0, w, h, u, v, u + w / 256, v + h / 256)
	if worn then
		-- coarse colour noise on top in the dark, and what is on the glass against the light
		if dark > 0.05 then
			surface.SetDrawColor(150, 190, 255, 34 * dark)
			surface.DrawTexturedRectUV(0, 0, w, h, v, u, v + w / 620, u + h / 620)
		end
		if not GLASS:IsError() then
			surface.SetMaterial(GLASS)
			surface.SetDrawColor(255, 255, 255, 70 * clamp(st.lum - 0.35, 0, 1))
			surface.DrawTexturedRect(0, 0, w, h)
		end
		if bend > 0 then Rim(w, h) end
	end
	cam.End2D()
end)

---------------------------------------------------------------------------
-- the small print
---------------------------------------------------------------------------
local since
local function Fonts()
	surface.CreateFont("HG_GoPro", { font = "Bahnschrift", size = max(ScreenScale(6.2), 13), weight = 500, extended = true })
	surface.CreateFont("HG_GoProS", { font = "Bahnschrift", size = max(ScreenScale(4.8), 11), weight = 400, extended = true })
end
Fonts()
hook.Add("OnScreenSizeChanged", "hg_gopro", Fonts)
local function CamFonts()
	surface.CreateFont("HG_BodyCam", { font = "Consolas", size = max(ScreenScale(6.6), 14), weight = 700, extended = true })
	surface.CreateFont("HG_BodyCamS", { font = "Consolas", size = max(ScreenScale(5.4), 12), weight = 600, extended = true })
end
CamFonts()
hook.Add("OnScreenSizeChanged", "hg_bodycam", CamFonts)

-- the stamp every frame of it carries as evidence
local function Stamp(me, t)
	local w, h = ScrW(), ScrH()
	local x, y = w * 0.945, h * 0.06
	-- it comes on: black, then too bright, then it is there
	if t < 0.9 then
		surface.SetDrawColor(0, 0, 0, 255 * clamp(1 - (t - 0.25) / 0.2, 0, 1))
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(236, 244, 255, 190 * clamp((t - 0.25) / 0.12, 0, 1) * clamp(1 - (t - 0.37) / 0.5, 0, 1))
		surface.DrawRect(0, 0, w, h)
	end
	local function Line(s, font, up, a)
		draw.SimpleText(s, font, x + 1, up + 1, Color(0, 0, 0, a * 0.7), TEXT_ALIGN_RIGHT)
		return draw.SimpleText(s, font, x, up, Color(238, 242, 240, a), TEXT_ALIGN_RIGHT)
	end
	local id = math.floor(util.SharedRandom(me:SteamID() .. "cam", 100000, 999999, 7))
	local tw, th = Line(os.date("!%Y-%m-%d T%H:%M:%SZ"), "HG_BodyCam", y, 235)
	local _, h2 = Line("BODY CAM 3  X60A" .. id, "HG_BodyCamS", y + th, 205)
	Line("UNIT " .. (id % 90 + 10) .. "  " .. me:GetName(), "HG_BodyCamS", y + th + h2, 205)
	-- recording, and what is left in the battery
	local s = math.Round(th * 0.5)
	local left = x - tw - s * 2.2
	if t % 1.6 < 1 then draw.RoundedBox(s / 2, left, y + (th - s) / 2, s, s, Color(226, 34, 28, 240)) end
	local bw, bh = math.Round(th * 1.3), math.Round(th * 0.58)
	local bx, by = x - bw, y + th + h2 * 2 + math.Round(th * 0.35)
	local full = clamp(0.93 - t / 5400, 0.08, 1)
	surface.SetDrawColor(0, 0, 0, 120) surface.DrawRect(bx - 1, by - 1, bw + 2, bh + 2)
	surface.SetDrawColor(238, 242, 240, 215) surface.DrawOutlinedRect(bx, by, bw, bh, 1)
	surface.DrawRect(bx - 3, by + bh * 0.3, 2, bh * 0.4)
	local fw = math.Round((bw - 4) * full)
	surface.DrawRect(bx + bw - 2 - fw, by + 2, fw, bh - 4)
	draw.SimpleText(math.Round(full * 100) .. "%", "HG_BodyCamS", bx - 8, by + bh / 2, Color(238, 242, 240, 205), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
end

local function Text(s, font, x, y, a)
	draw.SimpleText(s, font, x + 1, y + 1, Color(0, 0, 0, a * 0.55), TEXT_ALIGN_RIGHT)
	return draw.SimpleText(s, font, x, y, Color(245, 246, 244, a), TEXT_ALIGN_RIGHT)
end

hook.Add("HUDPaint", "hg_gopro", function()
	if not G.Active() then since = nil return end
	if not since then
		since = RealTime()
		if st.worn then st.beep = since + 120 surface.PlaySound("fractured/bodycam/on.wav") end
	end
	local me = LocalPlayer()
	if st.worn then
		if RealTime() > (st.beep or math.huge) then st.beep = RealTime() + 120 surface.PlaySound("fractured/bodycam/beep.wav") end
		if cvOver:GetBool() then Stamp(me, RealTime() - since) end
		return
	end
	if not cvOver:GetBool() then return end
	local x, y = ScrW() * 0.985, ScrH() * 0.022
	local t = RealTime() - since
	local clock = string.format("%02d:%02d:%02d", math.floor(t / 3600), math.floor(t / 60) % 60, math.floor(t) % 60)
	local w, h = Text(clock, "HG_GoPro", x, y, 225)
	if t % 1.4 < 0.9 then
		local s = math.Round(h * 0.42)
		draw.RoundedBox(s / 2, x - w - s * 2, y + (h - s) / 2, s, s, Color(222, 38, 32, 235))
	end
	local _, h2 = Text(os.date("%d.%m.%Y  %H:%M"), "HG_GoProS", x, y + h, 175)
	Text("CAM " .. math.Round(util.SharedRandom(me:SteamID(), 1000, 9999, 1)) .. "  " .. me:GetName(), "HG_GoProS", x, y + h + h2, 175)
end)