local MODE = MODE

-- The camera of the Hide and Seek intros (see sh_hns_cinematic.lua). It always
-- looks at a pivot from a distance: far and steep at first, then close and
-- level in front of the group. To go into first person the pivot slides to
-- your own eyes while the camera swings round behind you and the distance runs
-- to zero, so its last frame is exactly the normal view: no cut anywhere.
-- That is the hiders' one. For the seekers it comes down in front of the lead
-- seeker, stays there facing them, and cuts to your own eyes through black:
-- nothing turns round.

local KIND_SEEKER = 1
local LOOK = {
	[0] = { high = 1300, near = 150, pitch0 = 74, pitch1 = 7, swing = 55, fov = 68, z = 50, bar = Color(60, 120, 220) }, -- hiders
	[1] = { high = 1700, near = 128, pitch0 = 80, pitch1 = 1, swing = 38, fov = 60, z = 56, bar = Color(200, 35, 35) },  -- seekers
}

local cine
local watcher -- stands in for the camera while your own body is drawn (see below)

local function U(n) return math.floor(n * ScrH() / 1080) end
local function Smooth(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function Smoother(x) x = math.Clamp(x, 0, 1) return x * x * x * (x * (x * 6 - 15) + 10) end

function MODE.HNSCineOn() return cine ~= nil end

local function Stop()
	cine = nil
	MODE.HNSCineLocal = nil
	if IsValid(watcher) then watcher:Remove() end
	watcher = nil
end

net.Receive("hns_cine", function()
	local kind = net.ReadUInt(1)
	local start, len, walk, yaw = net.ReadFloat(), net.ReadFloat(), net.ReadFloat(), net.ReadFloat()
	local lead, focus, rows = net.ReadEntity(), net.ReadVector(), net.ReadUInt(4)
	local camYaw, role = net.ReadFloat(), net.ReadUInt(2)
	local K, L = MODE.HNS_CINE[kind], LOOK[kind]
	cine = {
		kind = kind, start = start, len = len, yaw = camYaw, lead = lead, focus = focus, role = role,
		fall = K.fall, flyAt = K.flyAt, L = L,
		near = L.near + rows * 16, -- step back for a bigger group
		pivot = focus + Vector(0, 0, L.z),
		got = RealTime(),
	}
	MODE.HNSCineLocal = { untilT = start + len, yaw = yaw, walk = walk }
	if MODE.HNSCloseWait then MODE.HNSCloseWait() end
end)

-- ============================================================================
-- The camera
-- ============================================================================

local BOX = Vector(5, 5, 5)
local function Free(from, ang, dist)
	local tr = util.TraceHull({
		start = from, endpos = from - ang:Forward() * dist,
		mins = -BOX, maxs = BOX, mask = MASK_SOLID_BRUSHONLY,
	})
	if tr.StartSolid then return 4 end
	return math.max(dist * tr.Fraction - 2, 4)
end

-- before the first frame: how high can it start here? Open sky: straight up.
-- Under a roof: whichever slant leaves the most room.
local function Prepare(c)
	local L = c.L
	local best, bestPitch = 0, L.pitch0
	for _, p in ipairs({ L.pitch0, 66, 52, 38, 26 }) do
		local d = Free(c.pivot, Angle(p, c.yaw + 180 + L.swing, 0), L.high)
		if d > best * 1.15 then best, bestPitch = d, p end
		if d > L.high * 0.75 then break end
	end
	c.near = math.min(c.near, Free(c.pivot, Angle(L.pitch1, c.yaw + 180, 0), c.near))
	c.high = math.max(best, c.near * 1.02)
	c.pitch0 = bestPitch
end

-- distance and direction at time t, before it leaves for your head
local function Path(c, t)
	local s = 1 - (1 - math.Clamp(t / c.fall, 0, 1)) ^ 3
	-- the distance shrinks by ratio, so the fall looks even all the way down
	local dist = c.high * (c.near / c.high) ^ s
	local ang = Angle(Lerp(s ^ 1.5, c.pitch0, c.L.pitch1), c.yaw + 180 + c.L.swing * (1 - s), 0)
	return dist, ang
end

local function FlyK(c, t)
	if c.kind == KIND_SEEKER then return 0 end -- stays in front of the lead seeker
	return Smoother((t - c.flyAt) / (c.len - c.flyAt))
end

-- the full shot at time t: pivot, distance, angles, fov
local function Shot(c, t, view)
	local dist, ang = Path(c, t)
	local f = FlyK(c, t)
	-- a hand holding it, barely
	ang.p = ang.p + math.sin(t * 0.9) * 0.22 * (1 - f)
	ang.y = ang.y + math.sin(t * 0.7 + 1) * 0.3 * (1 - f)
	if f <= 0 then return c.pivot, dist, ang, c.L.fov end

	-- round the outside: past your own side of the group, a little over the heads
	local turn = (view.angles.y - ang.y) % 360
	if c.side > 0 then turn = turn - 360 end
	local out = Angle(
		Lerp(f, ang.p, view.angles.p) + math.sin(f * math.pi) * 16,
		ang.y + turn * f,
		view.angles.r * f)
	return LerpVector(f, c.pivot, view.origin), dist * (1 - f), out, Lerp(f, c.L.fov, view.fov or 90)
end

local function Camera(ply, view)
	local c = cine
	if not c or ply ~= LocalPlayer() or not ply:Alive() then return end
	local t = CurTime() - c.start
	if t >= c.len then c.outside = false return end
	local frame = FrameNumber()
	-- the view is worked out more than once a frame: only move things on once
	local dt = c.frame ~= frame and math.Clamp(RealTime() - (c.last or RealTime()), 0, 0.1) or 0
	if c.frame ~= frame then c.frame, c.last = frame, RealTime() end

	-- follow the leader (they walk in the hiders' one), without the tick steps
	local lead = c.lead
	if IsValid(lead) and not lead:IsDormant() and lead:Alive() then
		local want = lead:GetPos() + Vector(0, 0, c.L.z)
		if not c.ready or want:DistToSqr(c.pivot) > 300 * 300 then c.pivot = want end
		c.pivot = LerpVector(1 - math.exp(-14 * dt), c.pivot, want)
	end
	if not c.ready then
		c.ready = true
		c.shown = RealTime()
		-- which way round to come: the side of the group you stand on
		local right = Angle(0, c.yaw, 0):Right()
		c.side = (ply:GetPos() - c.focus):Dot(right) < -4 and -1 or 1
		Prepare(c)
		ply:EmitSound("ambient/wind/wind_hit2.wav", 75, c.kind == KIND_SEEKER and 95 or 115, 0.45)
	end

	local pivot, dist, ang, fov = Shot(c, t, view)
	-- walls: look a little ahead along the path and ease in before one is
	-- reached, instead of snapping when the camera touches it
	local room = Free(pivot, ang, dist)
	local ratio = math.min(room / math.max(dist, 1), 1)
	for _, ahead in ipairs({ 0.15, 0.35, 0.6 }) do
		local p2, d2, a2 = Shot(c, math.min(t + ahead, c.len), view)
		if d2 > 8 then ratio = math.min(ratio, Free(p2, a2, d2) / d2) end
	end
	c.ratio = c.ratio and Lerp(1 - math.exp(-6 * dt), c.ratio, ratio) or ratio

	-- your own head shows until the camera is about to enter it
	local eye = ply:EyePos()
	view.origin = pivot - ang:Forward() * math.min(dist * c.ratio, room)
	c.outside = view.origin:DistToSqr(eye) > 14 * 14
	if c.outside then
		if not IsValid(watcher) then
			watcher = ClientsideModel("models/props_junk/popcan01a.mdl", RENDERGROUP_OTHER)
			if IsValid(watcher) then watcher:SetNoDraw(true) end
		end
		if IsValid(watcher) then watcher:SetPos(view.origin) end
	end
	view.angles = ang
	view.fov = fov
	view.znear = 1
	view.drawviewer = true
end
hook.Add("PostHGCalcView", "HNS_Cine", Camera)
hook.Add("PostPostHGCalcView", "HNS_Cine", function(ply, view) Camera(ply, view) end)

hook.Add("Think", "HNS_Cine", function()
	local c = cine
	if not c then return end
	local lp = LocalPlayer()
	local t = CurTime() - c.start
	if not IsValid(lp) then return end
	if lp:Alive() then
		c.lived = c.lived or RealTime()
		-- this camera setup (third person...) never asks us: don't sit in black
		if not c.shown and RealTime() - c.lived > 0.8 then Stop() return end
	end
	-- over, died in it, never got to see it, or the round is gone
	if t >= c.len + 0.6 or (c.lived and not lp:Alive()) or (not c.shown and RealTime() - c.got > 3) or zb.ROUND_STATE == 3 then
		Stop()
		return
	end
	if t >= c.flyAt and c.shown and not c.flew then
		c.flew = true
		lp:EmitSound("ambient/wind/wind_hit1.wav", 75, 135, 0.35)
	end
	if t >= c.fall * 0.62 and c.shown and not c.landed and c.kind == KIND_SEEKER then
		c.landed = true
		lp:EmitSound("ambient/machines/thumper_hit.wav", 75, 80, 0.3)
	end
end)

-- ============================================================================
-- Your own body from outside: hats, masks and helmets are left off it in first
-- person (they would sit in the camera). While the camera is out there, the
-- world is drawn as if somebody else were looking. That somebody has to be a
-- real entity (an undrawn model): the head is shrunk away for any viewer that
-- isn't IsValid, and the map itself never is.
-- ============================================================================

local drawing = false
hg.HNSRealViewEntity = hg.HNSRealViewEntity or GetViewEntity
local realViewEntity = hg.HNSRealViewEntity
function GetViewEntity()
	if drawing and cine and cine.outside and IsValid(watcher) then return watcher end
	return realViewEntity()
end
hook.Add("PreRender", "HNS_Cine", function() drawing = false end)
hook.Add("PreDrawOpaqueRenderables", "HNS_Cine", function() drawing = cine ~= nil end)
hook.Add("PostDrawTranslucentRenderables", "HNS_Cine", function(_, sky) if not sky then drawing = false end end)

-- ============================================================================
-- Acting: the lead seeker holds still, chin a little low; the rest shift their
-- heads a little
-- ============================================================================

local function HeadAngle(c, ply, t)
	local id = ply:EntIndex()
	local env = Smooth(t / 1.2) * (1 - Smooth((t - c.flyAt) / math.max(c.len - c.flyAt - 0.2, 0.1)))
	if c.kind == KIND_SEEKER and ply == c.lead then
		return Angle(0, -3 * env, 0)
	end
	local nervous = c.kind == KIND_SEEKER and 1 or 1.7
	return Angle(0, (math.sin(t * 0.7 + id * 2.1) * 1.6 - 1) * env, math.sin(t * 0.85 * nervous + id * 1.7) * 6 * nervous * env)
end

hook.Add("Bones", "HNS_CineHeads", function(ply)
	local c = cine
	local t = c and CurTime() - c.start
	if c and t >= 0 and t < c.len and ply:GetNWFloat("hns_cine_until", 0) > CurTime() then
		ply.hnsHead = true
		hg.bone.Set(ply, "head", vector_origin, HeadAngle(c, ply, t), "hnscine")
	elseif ply.hnsHead then
		ply.hnsHead = nil
		hg.bone.Set(ply, "head", vector_origin, Angle(0, 0, 0), "hnscine")
	end
end)

-- ============================================================================
-- Over the picture: up out of black, film bars that open as it reaches you
-- ============================================================================

local ROLE = { [0] = "HIDER", [1] = "SEEKER", [2] = "LEAD SEEKER" }
local function RoleFont() surface.CreateFont("HNS_CineRole", { font = "Arial", size = math.max(U(84), 24), weight = 900, antialias = true, extended = true }) end
RoleFont()
hook.Add("OnScreenSizeChanged", "HNS_CineRole", RoleFont)

hook.Add("DrawOverlay", "HNS_Cine", function()
	local c = cine
	if not c then return end
	local w, h = ScrW(), ScrH()
	local t = CurTime() - c.start

	if t < c.len then
		local f = FlyK(c, t)
		local bh = h * 0.115 * (1 - f)
		if bh >= 1 then
			surface.SetDrawColor(0, 0, 0, 255)
			surface.DrawRect(0, 0, w, bh)
			surface.DrawRect(0, h - bh, w, bh + 1)
			local col = c.L.bar
			surface.SetDrawColor(col.r, col.g, col.b, 170 * (1 - f))
			surface.DrawRect(0, bh, w, 1)
			surface.DrawRect(0, h - bh - 1, w, 1)
		end
	end

	-- who you are this round
	local role = ROLE[c.role or 0]
	local a = Smooth((t - 0.7) / 0.6) * (1 - Smooth((t - c.len + 1.1) / 0.6))
	if role and c.shown and a > 0.01 then
		local col, y = c.L.bar, h * 0.75
		surface.SetFont("HNS_CineRole")
		local tw, th = surface.GetTextSize(role)
		local lw = tw * 0.5 * Smooth((t - 0.7) / 1.1)
		draw.SimpleText(role, "HNS_CineRole", w / 2 + U(3), y + U(3), Color(0, 0, 0, 200 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(role, "HNS_CineRole", w / 2, y, Color(240, 240, 240, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		surface.SetDrawColor(col.r, col.g, col.b, 230 * a)
		surface.DrawRect(w / 2 - lw, y + th * 0.5, lw * 2, math.max(U(3), 1))
	end

	-- black until there is a picture, then lifting
	local black = c.shown and 1 - Smooth((RealTime() - c.shown - 0.1) / 0.7) or 1
	-- and a blink as it goes in, over the frames inside the head
	local x = (t - (c.len - 0.09)) / 0.1
	black = math.max(black, 0.8 * math.exp(-x * x))
	if c.kind == KIND_SEEKER then -- the cut to your own eyes
		black = math.max(black, t < c.len and Smooth((t - c.len + 0.4) / 0.35) or 1 - Smooth((t - c.len - 0.05) / 0.5))
	end
	if black > 0.01 then
		surface.SetDrawColor(0, 0, 0, 255 * math.min(black, 1))
		surface.DrawRect(0, 0, w, h)
	end
end)
