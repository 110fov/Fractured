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
-- hg_gopro_overlay 0/1  the small print in the corner    hg_gopro_lens 0/1  the bent edges

hg = hg or {}
hg.GoPro = hg.GoPro or {}
local G = hg.GoPro

local cvOver = CreateClientConVar("hg_gopro_overlay", "1", true, false, "GoPro: recording text in the corner", 0, 1)
local cvLens = CreateClientConVar("hg_gopro_lens", "1", true, false, "GoPro: curved wide lens", 0, 1)
local cvOn, cvAllow, cvPos, cvX, cvY, cvZ
local sin, cos, clamp, min, max, exp, abs = math.sin, math.cos, math.Clamp, math.min, math.max, math.exp, math.abs
local IsValid, CurTime = IsValid, CurTime
local function Near(a, b, rate, dt) return a + (b - a) * (1 - exp(-rate * dt)) end

local st = { shock = 0, jelly = 0, expo = 1, lum = 0.4 }

function G.Active() return st.drawn ~= nil and FrameNumber() - st.drawn <= 1 end
function G.Shock(much) st.shock = min(st.shock + much, 1.6) st.jelly = min(st.jelly + much, 1.6) end

local hull = { mins = Vector(-1.5, -1.5, -1.5), maxs = Vector(1.5, 1.5, 1.5), mask = MASK_SOLID }

-- body: the ragdoll when they are down. ang: where they look, with everything that moves the view
function GoProCam(ply, _, ang, zoom, _, _, body)
	cvAllow, cvPos = cvAllow or GetConVar("hg_allow_gopro"), cvPos or GetConVar("hg_allow_gopro_pos")
	if not IsValid(ply) or not ply:Alive() or not cvAllow or not cvAllow:GetBool() then return end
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
	if cvPos and cvPos:GetBool() then
		cvX, cvY, cvZ = cvX or GetConVar("hg_gopro_x"), cvY or GetConVar("hg_gopro_y"), cvZ or GetConVar("hg_gopro_z")
		org = org + f * cvX:GetFloat() + rt * cvY:GetFloat() + up * cvZ:GetFloat()
	end
	hull.start, hull.endpos, hull.filter = st.eye, org, { ply, body, wep, ply:GetVehicle() }
	org = util.TraceHull(hull).HitPos

	st.drawn = FrameNumber()
	return { origin = org, angles = out, fov = 106 + (zoom or 0), drawviewer = true, znear = 0.7 }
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
local function Lens(w, h, bend, jelly)
	local n, asp, t = 0, w / h, RealTime()
	local corner = asp * asp + 1
	for j = 0, GY do
		local v = j / GY
		-- read out from the top to the bottom: a shiver runs down through the picture
		local wob = jelly * (0.0065 * sin(v * 17 - t * 95) + 0.003 * sin(v * 39 + t * 140))
		for i = 0, GX do
			local u = i / GX
			local dx, dy = u * 2 - 1, v * 2 - 1
			local r2 = (dx * dx * asp * asp + dy * dy) / corner
			local s = (1 + bend * r2) / (1 + bend)
			n = n + 1
			px[n], py[n] = u * w, v * h
			pu[n] = clamp(0.5 + dx * s * 0.5 + wob, 0.001, 0.999)
			pv[n] = clamp(0.5 + dy * s * 0.5 + wob * 0.4, 0.001, 0.999)
			pc[n] = 255 * (1 - (bend > 0 and 0.3 or 0) * r2 * r2)
		end
	end
	render.SetMaterial(LENS)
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
				mesh.Color(pc[k], pc[k], pc[k], 255)
				mesh.AdvanceVertex()
			end
		end
	end
	mesh.End()
end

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
	MOD["$pp_colour_contrast"] = 1.06 * e
	MOD["$pp_colour_brightness"] = -0.018 + 0.012 * (e - 1)
	MOD["$pp_colour_addg"] = 0.004
	MOD["$pp_colour_addb"] = 0.008
	DrawColorModify(MOD)
	DrawBloom(0.78, 0.55 * e, 5, 5, 1, 1, 1, 1, 1)
	DrawSharpen(0.55, 0.9)

	local bend = cvLens:GetBool() and 0.13 or 0
	local w, h = ScrW(), ScrH()
	if bend > 0 or st.jelly > 0.02 then
		render.UpdateScreenEffectTexture()
		cam.Start2D()
		Lens(w, h, bend, st.jelly)
		cam.End2D()
	end
	local a = 5 + 30 * clamp((e - 1) / 0.5, 0, 1)
	local g = Grain()
	cam.Start2D()
	surface.SetMaterial(g)
	surface.SetDrawColor(255, 255, 255, a)
	local u, v = math.random(), math.random()
	surface.DrawTexturedRectUV(0, 0, w, h, u, v, u + w / 256, v + h / 256)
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

local function Text(s, font, x, y, a)
	draw.SimpleText(s, font, x + 1, y + 1, Color(0, 0, 0, a * 0.55), TEXT_ALIGN_RIGHT)
	return draw.SimpleText(s, font, x, y, Color(245, 246, 244, a), TEXT_ALIGN_RIGHT)
end

hook.Add("HUDPaint", "hg_gopro", function()
	if not G.Active() then since = nil return end
	since = since or RealTime()
	if not cvOver:GetBool() then return end
	local me = LocalPlayer()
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