-- What bunnyhopping looks like. Detection, speed and music: autorun/sh_hg_bhop.lua.
--   blur    the edges of the picture are drawn out away from the point you fly towards;
--           what you look at stays sharp. Made of the picture itself, needs no shaders
--   view    opens up with the speed, leans into the strafe, gives on every landing
--   wind    dust and grit in the air that streaks past, gusts that shove the view, the sound of it
--   eyes    they narrow (cl_eyes.lua) and water: the edge of the picture swims
--   dust    a puff off the ground under everybody who hops
-- The legs in the air: cl_walk_pose.lua

hg = hg or {}
local FX = hg.BhopFX or {}
hg.BhopFX = FX

local cvStreaks = CreateClientConVar("hg_bhop_streaks", "1", true, false, "Wind streaks while bunnyhopping", 0, 1)
local cvView = CreateClientConVar("hg_bhop_view", "1", true, false, "View leans and widens while bunnyhopping", 0, 1)
local rand, sin, cos, clamp, abs = math.Rand, math.sin, math.cos, math.Clamp, math.abs

FX.k, FX.dip, FX.dipV, FX.roll, FX.kick = 0, 0, 0, 0, 0

local function Near(x, want, rate, dt) return x + (want - x) * (1 - math.exp(-rate * dt)) end
local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

-- the rush of it in the ears, there only as long as it is fast
local rush
function FX.Wind(lp)
	if not IsValid(lp) then return end
	if FX.k > 0.05 then
		if not rush then
			rush = CreateSound(lp, "vehicles/fast_windloop1.wav")
			rush:PlayEx(0, 90)
		end
		rush:ChangeVolume(clamp(FX.k * 0.42 + FX.gust * 0.12 * FX.k, 0, 0.55), 0.1)
		rush:ChangePitch(84 + 34 * FX.k + 8 * FX.gust, 0.1)
	elseif rush then
		rush:FadeOut(0.3)
		rush = nil
	end
	local t = CurTime()
	FX.gust = sin(t * 2.3) * sin(t * 5.9 + 1) * 0.6 + sin(t * 1.1 + 2) * 0.4
end
FX.gust = FX.gust or 0

local seen = setmetatable({}, { __mode = "k" })
local dust = { Color(150, 144, 132), Color(120, 116, 108) }
local function Puff(ply, speed)
	local vel = ply:GetVelocity()
	local at = ply:GetPos()
	local tr = util.TraceLine({ start = at + Vector(0, 0, 10), endpos = at - Vector(0, 0, 40), filter = ply, mask = MASK_SOLID })
	if not tr.Hit or tr.HitSky then return end
	local em = ParticleEmitter(tr.HitPos)
	if not em then return end
	local away = Vector(-vel.x, -vel.y, 0) * 0.12
	for _ = 1, 7 do
		local p = em:Add(("particle/smokesprites_00%02d"):format(math.random(16)), tr.HitPos + VectorRand() * 3 + tr.HitNormal * 2)
		if p then
			local c = dust[math.random(2)]
			p:SetVelocity(away + Vector(rand(-45, 45), rand(-45, 45), rand(8, 30)))
			p:SetDieTime(rand(0.45, 0.9))
			p:SetStartAlpha(rand(24, 44) * clamp(speed / 320, 0.6, 1.3))
			p:SetEndAlpha(0)
			p:SetStartSize(rand(2, 4))
			p:SetEndSize(rand(11, 19))
			p:SetRoll(rand(0, 360))
			p:SetRollDelta(rand(-1.2, 1.2))
			p:SetAirResistance(140)
			p:SetColor(c.r, c.g, c.b)
			p:SetLighting(true)
		end
	end
	em:Finish()
end

hook.Add("Think", "hg_bhop_fx", function()
	local dt = math.min(FrameTime(), 0.05)
	if dt <= 0 then return end
	local eye = EyePos()
	for _, ply in player.Iterator() do
		local seq = ply:GetNWInt("hgBhopSeq", 0)
		local old = seen[ply]
		seen[ply] = seq
		if old and seq ~= old then
			ply.hgHopAt = CurTime()
			if not ply:IsDormant() and ply:GetPos():DistToSqr(eye) < 1500 * 1500 then Puff(ply, ply:GetVelocity():Length2D()) end
			if ply == LocalPlayer() then FX.dipV, FX.kick = FX.dipV + 46, 1 end
		end
	end

	local lp = LocalPlayer()
	local want, lean = 0, 0
	if IsValid(lp) and lp:Alive() and not IsValid(lp.FakeRagdoll) and hg.BhopActive and hg.BhopActive(lp) then
		local vel = lp:GetVelocity()
		local speed = vel:Length2D()
		local run = math.max(lp:GetRunSpeed(), 200)
		want = Smooth((speed / run - 0.62) / 0.85)
		lean = clamp(vel:Dot(lp:EyeAngles():Right()) / run, -1, 1) * want
	end
	FX.k = Near(FX.k, want, want > FX.k and 5 or 3.2, dt)
	FX.roll = Near(FX.roll, lean, 5, dt)
	FX.kick = Near(FX.kick, 0, 6, dt)
	-- gives like a knee does and comes back up a little too far
	for _ = 1, 2 do
		FX.dipV = FX.dipV + (-FX.dip * 210 - FX.dipV * 17) * dt * 0.5
		FX.dip = clamp(FX.dip + FX.dipV * dt * 0.5, -3, 4)
	end
	if FX.k < 0.003 and want == 0 then FX.k = 0 end
	FX.Wind(lp)
end)

-- called from hg.KickView (cl_kick_pose.lua)
function hg.BhopView(ply, view, mul)
	if ply ~= LocalPlayer() or not cvView:GetBool() then return end
	if FX.k <= 0 and abs(FX.dip) < 0.01 then return end
	local ang = view.angles
	ang:RotateAroundAxis(ang:Right(), -FX.dip * 0.75 * mul)
	ang:RotateAroundAxis(ang:Forward(), FX.roll * 4.5 * mul)
	-- the air pushes at the head: slow shoves, and a tremble on top at real speed
	local t, k = CurTime(), FX.k * FX.k * mul
	ang.p = ang.p + (sin(t * 6.1) * 0.35 + sin(t * 31) * 0.1) * k
	ang.y = ang.y + (FX.gust * 0.7 + sin(t * 27 + 1) * 0.1) * k
	ang.r = ang.r + (sin(t * 4.7 + 2) * 0.7 + sin(t * 23) * 0.12) * k
	view.origin = view.origin - Vector(0, 0, math.max(FX.dip, -1) * 0.7 * mul)
	view.fov = (view.fov or 90) + (FX.k * 11 + FX.kick * FX.k * 4) * mul
end

---------------------------------------------------------------------------
-- blur
---------------------------------------------------------------------------
local RINGS, SEGS = { 0, 0.3, 0.55, 0.8, 1.1, 1.6 }, 28
local blurMat
local function Mat()
	if blurMat then return blurMat end
	blurMat = CreateMaterial("hg_bhop_drawn_out", "UnlitGeneric", {
		["$basetexture"] = "_rt_FullFrameFB", ["$vertexalpha"] = 1, ["$vertexcolor"] = 1, ["$translucent"] = 1, ["$ignorez"] = 1, ["$nolod"] = 1,
	})
	blurMat:SetTexture("$basetexture", render.GetScreenEffectTexture())
	return blurMat
end

local circle = {}
for i = 0, SEGS do local a = i / SEGS * math.pi * 2 circle[i] = { cos(a), sin(a) } end

local fx, fy = 0.5, 0.5
local function Layer(w, h, scale, alpha, clear, swim)
	local inv = 1 / scale
	local now = RealTime()
	mesh.Begin(MATERIAL_TRIANGLES, (#RINGS - 1) * SEGS * 2)
	local ok, err = pcall(function()
		local function V(r, c)
			local x, y = fx + c[1] * r * 0.5, fy + c[2] * r * 0.5
			mesh.Position(Vector(x * w, y * h, 0))
			local a = Smooth((r - clear) / 0.75)
			local wx, wy = 0, 0
			if swim then
				wx = sin(now * 7 + y * 19) * swim * a
				wy = (sin(now * 5.3 + x * 23) + sin(now * 9.1 + x * 11)) * swim * a
			end
			mesh.TexCoord(0, fx + (x - fx) * inv + wx, fy + (y - fy) * inv + wy)
			local shade = 255 - 26 * a
			mesh.Color(shade, shade, shade, alpha * a)
			mesh.AdvanceVertex()
		end
		for n = 1, #RINGS - 1 do
			local r1, r2 = RINGS[n], RINGS[n + 1]
			for i = 0, SEGS - 1 do
				local a, b = circle[i], circle[i + 1]
				V(r1, a) V(r2, a) V(r2, b)
				V(r1, a) V(r2, b) V(r1, b)
			end
		end
	end)
	mesh.End()
	if not ok then error(err, 0) end
end

function FX.Blur(k)
	local w, h = ScrW(), ScrH()
	-- away from where you are going, as far as that is on the screen
	local lp = LocalPlayer()
	local vel = lp:GetVelocity()
	local tx, ty = 0.5, 0.5
	if vel:LengthSqr() > 2500 then
		local dir = vel:GetNormalized()
		dir.z = dir.z * 0.35
		if dir:Dot(EyeVector()) > 0.35 then
			local s = (EyePos() + dir * 500):ToScreen()
			tx, ty = clamp(s.x / w, 0.25, 0.75), clamp(s.y / h, 0.35, 0.65)
		end
	end
	local dt = FrameTime()
	fx, fy = Near(fx, tx, 6, dt), Near(fy, ty, 6, dt)
	local mat = Mat()
	cam.Start2D()
	render.OverrideDepthEnable(true, false)
	-- each layer doubles the number of pictures lying over one another: 16 after four
	for i = 0, 3 do
		render.UpdateScreenEffectTexture()
		mat:SetTexture("$basetexture", render.GetScreenEffectTexture())
		render.SetMaterial(mat)
		Layer(w, h, 1 + 0.0088 * k * 2 ^ i, 128, 0.42 - 0.2 * k, i == 3 and k > 0.3 and (k - 0.3) * 0.011 or nil)
	end
	render.OverrideDepthEnable(false, false)
	cam.End2D()
end

local cvBlur
hook.Add("RenderScreenspaceEffects", "hg_bhop_blur", function()
	if FX.k < 0.02 then return end
	cvBlur = cvBlur or GetConVar("hg_bhop_blur")
	if cvBlur and not cvBlur:GetBool() then return end
	FX.Blur(FX.k)
end)

---------------------------------------------------------------------------
-- wind
---------------------------------------------------------------------------
local streaks, nextStreak = {}, 0
-- (not trails/laser or a soft glow: this thin, and pointing at the eye, those do not show)
local beam = Material("trails/smoke")
hook.Add("PostDrawTranslucentRenderables", "hg_bhop_wind", function(depth, sky)
	if depth or sky or (FX.k < 0.08 and #streaks == 0) or not cvStreaks:GetBool() then return end
	local lp = LocalPlayer()
	local now, vel, eye = CurTime(), lp:GetVelocity(), EyePos()
	local speed = vel:Length()
	if FX.k > 0.08 and speed > 100 and now >= nextStreak and #streaks < 30 then
		nextStreak = now + 0.03 / FX.k
		local dir = vel / speed
		local side = dir:Cross(VectorRand()):GetNormalized()
		-- most of it is air; now and then a bit of grit comes with it
		local grit = math.random() < 0.3
		streaks[#streaks + 1] = { at = eye + dir * rand(120, 230) + side * rand(grit and 9 or 14, grit and 38 or 60), born = now, dies = now + rand(0.5, 0.8), a = rand(0.4, 1), w = grit and rand(0.5, 1.1) or rand(0.25, 0.7), grit = grit }
	elseif nextStreak > now + 1 then
		nextStreak = now
	end
	if #streaks == 0 then return end
	render.SetMaterial(beam)
	local tail = vel * (0.03 + 0.07 * FX.k)
	for i = #streaks, 1, -1 do
		local s = streaks[i]
		if now >= s.dies or now < s.born then
			table.remove(streaks, i)
		else
			local x = (now - s.born) / (s.dies - s.born)
			local a = 150 * s.a * sin(x * math.pi) * clamp(FX.k * 1.5, 0, 1)
			local light = render.GetLightColor(s.at)
			local l = clamp((light.x + light.y + light.z) * 0.6, 0.15, 1)
			if s.grit then
				s.at = s.at - Vector(0, 0, 14 * FrameTime())
				render.DrawBeam(s.at - tail * 0.16, s.at, s.w, 0.3, 0.7, Color(96 * l, 84 * l, 66 * l, math.min(a * 2, 255)))
			else
				render.DrawBeam(s.at - tail, s.at, s.w, 0, 1, Color(225 * l, 232 * l, 240 * l, a))
			end
		end
	end
end)