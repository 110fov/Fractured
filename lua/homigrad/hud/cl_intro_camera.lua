-- Hide and Seek only, the other modes just open on your own eyes. The end of its round intro:
-- the black lifts (hg.Kit.Reveal) and you see your own
-- face. The camera goes straight at it, faster and faster, into the eyes, and on the
-- other side of a short dark moment you are looking out of them.
--
-- hg.IntroCamera(seconds left) is called every frame of it by the intro. Moving,
-- attacking or jumping hurries it along; going down or dying ends it at once. It only
-- changes the picture: your controls work the whole time.
-- It has more cameras of its own (cl_hns_cinematic.lua). hg.ShotCamera is used by others too.

local cvOn = CreateClientConVar("hg_intro_camera", "1", true, false, "The camera that zooms into your face at the start of a round", 0, 1)

local INSIDE = 0.8 -- this much of the time is outside, the rest looks out of the eyes
local shot -- { start, len, ... }
local watcher
local cutAt -- it was ended early: a short dark blink over the cut

local function Smoother(x) x = math.Clamp(x, 0, 1) return x * x * x * (x * (x * 6 - 15) + 10) end

local function Stop()
	shot = nil
	if IsValid(watcher) then watcher:Remove() end
	watcher = nil
end

function hg.IntroCamera(left)
	local now = CurTime()
	if shot then return end
	if not cvOn:GetBool() or left < 0.8 then return end
	-- once per intro: the frames after an early end must not start it again
	if hg.IntroCameraUsed and now - hg.IntroCameraUsed < 6 and now >= hg.IntroCameraUsed then return end
	local lp = LocalPlayer()
	if not IsValid(lp) or not lp:Alive() or IsValid(lp.FakeRagdoll) or lp:InVehicle() then return end
	if IsValid(lp:GetObserverTarget()) or lp:GetObserverMode() ~= OBS_MODE_NONE then return end
	hg.IntroCameraUsed = now
	shot = { start = now, len = left, face = left * INSIDE, from = lp:GetPos() }
	cutAt = nil
end

-- the same outside view for something else: fn(ply, view, seconds in) places it, every
-- frame for len seconds
function hg.ShotCamera(len, fn)
	local lp = LocalPlayer()
	if not IsValid(lp) or not lp:Alive() or IsValid(lp.FakeRagdoll) then return end
	shot = { start = CurTime(), len = len, face = len, from = lp:GetPos(), custom = fn }
	cutAt = nil
end

local BOX = Vector(4, 4, 4)
local function Room(from, dir, dist)
	local tr = util.TraceHull({ start = from, endpos = from + dir * dist, mins = -BOX, maxs = BOX, mask = MASK_SOLID_BRUSHONLY })
	if tr.StartSolid then return 0 end
	return math.max(dist * tr.Fraction - 2, 0)
end

local FAR, CLOSE = 84, 5
local HURRY = bit.bor(IN_ATTACK, IN_ATTACK2, IN_JUMP)
local function Camera(ply, view)
	local s = shot
	if not s or ply ~= LocalPlayer() then return end
	local frame = FrameNumber()
	-- worked out more than once a frame: only the first moves it on
	local first = s.frame ~= frame
	local dt = 0
	if first then
		dt = math.Clamp(RealTime() - (s.real or RealTime()), 0, 0.1)
		s.frame, s.real = frame, RealTime()
		s.t = (s.t or 0) + dt * (s.hurry and 3 or 1)
		if not s.custom and not s.hurry and (ply:KeyDown(HURRY) or ply:GetPos():DistToSqr(s.from) > 24 * 24) then s.hurry = true end
	end
	if s.t >= s.len then s.outside = false return end
	if s.custom then
		s.custom(ply, view, s.t)
		view.znear = 1
		view.drawviewer = true
		s.outside = true
		if not IsValid(watcher) then
			watcher = ClientsideModel("models/props_junk/popcan01a.mdl", RENDERGROUP_OTHER)
			if IsValid(watcher) then watcher:SetNoDraw(true) end
		end
		if IsValid(watcher) then watcher:SetPos(view.origin) end
		return
	end

	-- looking out again: a little wide at first, as if still moving forward
	if s.t >= s.face then
		s.outside = false
		local k = 1 - (s.t - s.face) / (s.len - s.face)
		view.fov = (view.fov or 90) + 14 * k * k * k
		return
	end

	-- where the eyes are and which way the face points, without the breathing jitter
	local eye, yaw = view.origin, view.angles.y
	local att = ply:LookupAttachment("eyes")
	att = att and att > 0 and ply:GetAttachment(att)
	if att and att.Pos:DistToSqr(ply:EyePos()) < 40 * 40 then eye, yaw = att.Pos, att.Ang.y end
	if first then
		local k = 1 - math.exp(-dt * 12)
		s.eye = s.eye and LerpVector(k, s.eye, eye) or Vector(eye)
		s.yaw = s.yaw and LerpAngle(k, Angle(0, s.yaw, 0), Angle(0, yaw, 0)).y or yaw
	end
	if not s.near then
		s.near = math.max(Room(s.eye, Angle(0, s.yaw, 0):Forward(), FAR), 16)
	end

	local x = s.t / s.face
	local f = 0.12 * Smoother(x * 1.6) + 0.88 * x ^ 4.2 -- drifts closer, then dives in
	local dir = Angle(0, s.yaw + 13 * (1 - f) ^ 2, 0):Forward()
	view.origin = s.eye + dir * Lerp(f, s.near, CLOSE) - Vector(0, 0, 3 * (1 - f))
	local out = (s.eye - view.origin):Angle()
	out.r = 0
	view.angles = out
	view.fov = Lerp(f, 48, 40)
	view.znear = 1
	view.drawviewer = true
	s.outside = view.origin:DistToSqr(s.eye) > 1
	if s.outside then
		if not IsValid(watcher) then
			watcher = ClientsideModel("models/props_junk/popcan01a.mdl", RENDERGROUP_OTHER)
			if IsValid(watcher) then watcher:SetNoDraw(true) end
		end
		if IsValid(watcher) then watcher:SetPos(view.origin) end
	end
end
hook.Add("PostHGCalcView", "frac_intro_cam", Camera)
hook.Add("PostPostHGCalcView", "frac_intro_cam", function(ply, view) Camera(ply, view) end)

hook.Add("Think", "frac_intro_cam", function()
	local s = shot
	if not s then return end
	local lp = LocalPlayer()
	local gone = not IsValid(lp) or not lp:Alive() or IsValid(lp.FakeRagdoll) or lp:InVehicle() or lp:GetObserverMode() ~= OBS_MODE_NONE
	if gone or (s.t or 0) >= s.len + 0.05
		or CurTime() - s.start > s.len + 1 or not s.t and CurTime() - s.start > 0.6 then
		if gone and s.outside then cutAt = RealTime() end
		Stop()
		return
	end
	if not s.custom and not s.flew and (s.t or 0) > s.face * 0.62 then
		s.flew = true
		lp:EmitSound("ambient/wind/wind_hit1.wav", 75, 130, 0.25)
	end
end)

-- the dark closes in from the sides as the face fills the picture, and opens again
-- from the middle on what you see yourself
hook.Add("HUDPaint", "frac_intro_cam", function()
	local s = shot
	if cutAt then
		local k = 1 - (RealTime() - cutAt) / 0.3
		if k <= 0 or k > 1 then cutAt = nil return end
		surface.SetDrawColor(0, 0, 0, 255 * k)
		surface.DrawRect(0, 0, ScrW(), ScrH())
		return
	end
	if not s or not s.t or s.t >= s.len or s.custom then return end
	local shut
	if s.t < s.face then
		shut = Smoother((s.t - s.face * 0.76) / (s.face * 0.23))
	else
		shut = 1 - Smoother((s.t - s.face - 0.04) / (s.len - s.face - 0.04))
	end
	if shut <= 0.01 then return end
	local w, h = ScrW(), ScrH()
	if shut > 0.985 or not (hg.Kit and hg.Kit.Tunnel) then
		surface.SetDrawColor(0, 0, 0, 255 * shut)
		surface.DrawRect(0, 0, w, h)
		return
	end
	local across = math.sqrt(w * w + h * h) / 2
	hg.Kit.Tunnel(w / 2, h / 2, across * (1 - shut) ^ 1.4, across * (0.75 - 0.3 * shut), 255 * math.min(shut * 2.2, 1), w, h)
	if shut > 0.7 then
		surface.SetDrawColor(0, 0, 0, 255 * (shut - 0.7) / 0.3)
		surface.DrawRect(0, 0, w, h)
	end
end)
-- Your own head and hat are left off your body in first person. While the camera is
-- out there the world is drawn as if somebody else were looking (as in
-- cl_hns_cinematic.lua, where the reasons are)
local drawing = false
hg.IntroRealViewEntity = hg.IntroRealViewEntity or GetViewEntity
local realViewEntity = hg.IntroRealViewEntity
function GetViewEntity()
	if drawing and shot and shot.outside and IsValid(watcher) then return watcher end
	return realViewEntity()
end
hook.Add("PreRender", "frac_intro_cam", function() drawing = false end)
hook.Add("PreDrawOpaqueRenderables", "frac_intro_cam", function() drawing = shot ~= nil end)
hook.Add("PostDrawTranslucentRenderables", "frac_intro_cam", function(_, sky) if not sky then drawing = false end end)