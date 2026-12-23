-- The end of every round intro: the black lifts (hg.Kit.Reveal) and you see yourself
-- standing where you spawned, looking at the camera. It stays on you for a moment,
-- goes round your side and into your own eyes. The last frame is exactly the normal
-- view, so there is no cut.
--
-- hg.IntroCamera(seconds left) is called every frame of it by the intro. Moving,
-- attacking or going down takes you into your own eyes at once.
-- Hide and Seek has cameras of its own (cl_hns_cinematic.lua).

local cvOn = CreateClientConVar("hg_intro_camera", "1", true, false, "The camera that shows you at the start of a round", 0, 1)

local shot -- { start, len, ... }
local watcher

local function Smoother(x) x = math.Clamp(x, 0, 1) return x * x * x * (x * (x * 6 - 15) + 10) end

local function Stop()
	shot = nil
	if IsValid(watcher) then watcher:Remove() end
	watcher = nil
end

function hg.IntroCamera(left)
	local now = CurTime()
	if shot then shot.asked = now return end
	if not cvOn:GetBool() or left < 0.8 then return end
	-- once per intro: the frames after an early end must not start it again
	if hg.IntroCameraUsed and now - hg.IntroCameraUsed < 6 and now >= hg.IntroCameraUsed then return end
	local lp = LocalPlayer()
	if not IsValid(lp) or not lp:Alive() or IsValid(lp.FakeRagdoll) or lp:InVehicle() then return end
	hg.IntroCameraUsed = now
	shot = { start = now, len = left, asked = now, stay = left * 0.42, from = lp:GetPos() }
	lp:EmitSound("ambient/wind/wind_hit2.wav", 75, 120, 0.25)
end

local BOX = Vector(4, 4, 4)
local function Room(from, dir, dist)
	local tr = util.TraceHull({ start = from, endpos = from + dir * dist, mins = -BOX, maxs = BOX, mask = MASK_SOLID_BRUSHONLY })
	if tr.StartSolid then return 0 end
	return math.max(dist * tr.Fraction - 2, 0)
end

local FAR = 74
local function Camera(ply, view)
	local s = shot
	if not s or ply ~= LocalPlayer() then return end
	local now = CurTime()
	local frame = FrameNumber()
	-- worked out more than once a frame: only the first moves it on
	if s.frame ~= frame then
		local dt = math.Clamp(RealTime() - (s.real or RealTime()), 0, 0.1)
		s.frame, s.real = frame, RealTime()
		s.t = (s.t or 0) + dt * (s.hurry and 3.2 or 1)
		if not s.hurry and (ply:GetPos():DistToSqr(s.from) > 24 * 24 or ply:KeyDown(IN_ATTACK) or ply:KeyDown(IN_ATTACK2)) then
			s.hurry = true
			s.t = math.max(s.t, s.stay)
		end
	end
	local yaw = view.angles.y
	if not s.side then
		-- which side has the space to go round
		local eye, ang = view.origin, Angle(0, yaw, 0)
		s.side = Room(eye, ang:Right(), FAR) >= Room(eye, -ang:Right(), FAR) and 1 or -1
		s.near = math.max(Room(eye, ang:Forward(), FAR), 20)
	end
	if s.t >= s.len then s.outside = false return end

	local f = Smoother((s.t - s.stay) / (s.len - s.stay))
	-- in front of you and a little to the side, closing in slowly while it stays
	local dir = Angle(0, yaw + s.side * -(16 - 5 * math.min(s.t / s.stay, 1)) * (1 - f) + s.side * -180 * f, 0)
	local dist = s.near * (1 - 0.1 * math.min(s.t / s.stay, 1)) * (1 - f)
	local pivot = view.origin - Vector(0, 0, 9 * (1 - f))
	-- looking back at the pivot from there
	local look = (dir + Angle(0, 180, 0))
	look:Normalize()
	local out = Angle(Lerp(f, 3, view.angles.p) + math.sin(f * math.pi) * 9, look.y, view.angles.r * f)
	local room = Room(pivot, -out:Forward(), dist)
	s.room = s.room and math.min(Lerp(math.min(FrameTime() * 8, 1), s.room, room), room) or room
	view.origin = pivot - out:Forward() * math.min(dist, s.room)
	view.angles = out
	view.fov = Lerp(f, 54, view.fov or 90)
	view.znear = 1
	view.drawviewer = true
	s.outside = view.origin:DistToSqr(ply:EyePos()) > 15 * 15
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
	if not IsValid(lp) or not lp:Alive() or IsValid(lp.FakeRagdoll) or (s.t or 0) >= s.len + 0.05
		or CurTime() - s.start > s.len + 1 or not s.t and CurTime() - s.start > 0.6 then
		Stop()
		return
	end
	if not s.flew and (s.t or 0) > s.stay then
		s.flew = true
		lp:EmitSound("ambient/wind/wind_hit1.wav", 75, 140, 0.25)
	end
end)

-- a short dark blink while it passes through the back of your own head
hook.Add("HUDPaint", "frac_intro_cam", function()
	local s = shot
	if not s or not s.t then return end
	local x = ((s.t - s.stay) / (s.len - s.stay) - 0.72) / 0.11
	local k = 0.94 * math.exp(-x * x)
	if k < 0.01 then return end
	surface.SetDrawColor(0, 0, 0, 255 * k)
	surface.DrawRect(0, 0, ScrW(), ScrH())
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