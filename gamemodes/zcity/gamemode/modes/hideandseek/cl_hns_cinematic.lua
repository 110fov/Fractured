local MODE = MODE

-- The camera of the Hide and Seek intros (see sh_hns_cinematic.lua): a few shots with
-- hard cuts. A shot gives where the camera is and what it looks at, both measured from
-- the feet of whoever leads (forward, right, up). A wall in between pulls the camera
-- closer, and a side shot takes the side with more room.

local KIND_SEEKER = 1
local LOOK = {
	[0] = { z = 50, col = Color(150, 166, 188), sat = 0.62, bright = -0.015 }, -- hiders
	[1] = { z = 56, col = Color(176, 26, 22), sat = 0.42, bright = -0.03 },    -- seekers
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
	local K = MODE.HNS_CINE[kind]
	cine = {
		kind = kind, start = start, len = len, yaw = camYaw, lead = lead, focus = focus, role = role,
		flyAt = K.flyAt, cuts = K.cuts, L = LOOK[kind], rows = rows,
		pivot = focus, got = RealTime(),
	}
	MODE.HNSCineLocal = { untilT = start + len, yaw = yaw, walk = walk }
	if MODE.HNSCloseWait then MODE.HNSCloseWait() end
end)

-- ============================================================================
-- The camera
-- ============================================================================

local BOX = Vector(5, 5, 5)
local function Free(from, to) -- how much of the way is open, 0..1
	local tr = util.TraceHull({ start = from, endpos = to, mins = -BOX, maxs = BOX, mask = MASK_SOLID_BRUSHONLY })
	return tr.StartSolid and 0.1 or math.max(tr.Fraction, 0.1)
end

-- k runs 0..1 through the shot. Camera f, r, u; what it looks at f, r, u; fov
-- r is mirrored when the other side has more room
local SHOTS = {
	[1] = {
		-- boots, from the floor
		function(k) return 66, Lerp(k, 46, -8), 9, 0, Lerp(k, 10, -4), Lerp(k, 12, 20), 48 end,
		-- past them, hands and weapons
		function(k) return Lerp(k, -34, 38), Lerp(k, 78, 62), Lerp(k, 36, 46), Lerp(k, -8, 2), 4, Lerp(k, 36, 50), 46 end,
		-- up at all of them, coming closer
		function(k, c) return Lerp(k, 168 + c.rows * 16, 112 + c.rows * 8), Lerp(k, 16, 4), Lerp(k, 20, 27), 0, 0, 50, 54 end,
		-- the face
		function(k) return Lerp(k, 52, 40), Lerp(k, 7, 4), 60, 0, 0, 64, 34 end,
	},
	[0] = {
		-- along with their feet
		function(k) return Lerp(k, 10, 44), 74, Lerp(k, 12, 18), Lerp(k, 0, 6), 0, Lerp(k, 16, 30), 58 end,
		-- ahead of them, looking back
		function(k, c) return Lerp(k, 104, 138), Lerp(k, 30, 12), Lerp(k, 50, 58), 0, 0, 50, 56 end,
	},
}

local function ShotAt(c, t)
	local n = 1
	for i, at in ipairs(c.cuts) do if t >= at then n = i end end
	return n, math.Clamp((t - c.cuts[n]) / ((c.cuts[n + 1] or c.len) - c.cuts[n]), 0, 1)
end

local function Place(c, n, k, side)
	local fn = SHOTS[c.kind][n]
	if not fn then return end
	local f, r, u, tf, tr, tu, fov = fn(k, c)
	local ang = Angle(0, c.yaw, 0)
	local fwd, right = ang:Forward(), ang:Right()
	local pos = c.pivot + fwd * f + right * r * side
	pos.z = pos.z + u
	local at = c.pivot + fwd * tf + right * tr * side
	at.z = at.z + tu
	return pos, at, fov
end

-- the hiders' last one: from above and behind, down into your own eyes
local function Into(c, k, view)
	local s = Smoother(k)
	local ang = view.angles
	local flat = Angle(0, ang.y, 0)
	local from = view.origin - flat:Forward() * 150 + Vector(0, 0, 74)
	from = LerpVector(Free(view.origin, from), view.origin, from)
	return LerpVector(s, from, view.origin), Angle(Lerp(s, 21, ang.p), ang.y, ang.r * s), Lerp(s, 62, view.fov or 90)
end

local HIT = { "ambient/machines/thumper_hit.wav", "ambient/wind/wind_hit2.wav" }
local function Cut(c, n, ply)
	c.n, c.ratio = n, nil
	c.side = 1
	-- the side with more room
	if SHOTS[c.kind][n] then
		local room = {}
		for _, side in ipairs({ 1, -1 }) do
			room[side] = 1
			for _, k in ipairs({ 0, 0.5, 1 }) do
				local pos, at = Place(c, n, k, side)
				room[side] = math.min(room[side], Free(at, pos))
			end
		end
		if room[-1] > room[1] + 0.05 then c.side = -1 end
	end
	if c.kind == KIND_SEEKER then
		ply:EmitSound(HIT[1], 75, n == 4 and 62 or 84 - n * 4, 0.28 + n * 0.05)
	else
		ply:EmitSound(HIT[2], 75, 105 + n * 8, 0.3)
	end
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

	-- follow the leader (they run in the hiders' one), without the tick steps
	local lead = c.lead
	if IsValid(lead) and not lead:IsDormant() and lead:Alive() then
		local want = lead:GetPos()
		if not c.ready or want:DistToSqr(c.pivot) > 300 * 300 then c.pivot = want end
		c.pivot = LerpVector(1 - math.exp(-14 * dt), c.pivot, want)
	end
	if not c.ready then
		c.ready = true
		c.shown = RealTime()
	end

	local n, k = ShotAt(c, t)
	if n ~= c.n then Cut(c, n, ply) end

	local eye = ply:EyePos()
	local pos, at, fov = Place(c, n, k, c.side)
	local ang
	if pos then
		-- walls: ease in before one is reached instead of snapping when it touches
		local ratio = Free(at, pos)
		local p2, a2 = Place(c, n, math.min(k + 0.25, 1), c.side)
		c.ratio = c.ratio and Lerp(1 - math.exp(-6 * dt), c.ratio, math.min(ratio, Free(a2, p2))) or ratio
		pos = LerpVector(math.min(c.ratio, ratio), at, pos)
		ang = (at - pos):Angle()
	else
		pos, ang, fov = Into(c, k, view)
	end
	-- a hand holding it: calm for the seekers, out of breath for the hiders
	local hand = (c.kind == KIND_SEEKER and 0.35 or 1.15) * (SHOTS[c.kind][n] and 1 or 1 - Smooth(k * 1.4))
	local fast = c.kind == KIND_SEEKER and 1 or 3.2
	ang.p = ang.p + (math.sin(t * 1.3 * fast) + math.sin(t * 2.9 * fast) * 0.4) * hand
	ang.y = ang.y + (math.sin(t * 0.9 * fast + 1) + math.sin(t * 2.3 * fast) * 0.4) * hand
	ang.r = ang.r + math.sin(t * 0.7 * fast + 2) * hand * 0.8

	view.origin = pos
	-- your own head shows until the camera is about to enter it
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
	-- a heart, faster for the ones who run
	if c.shown and t < c.len - 0.3 and t > (c.beat or 0) then
		c.beat = t + (c.kind == KIND_SEEKER and 1.05 or 0.62)
		lp:EmitSound("player/heartbeat1.wav", 75, c.kind == KIND_SEEKER and 86 or 112, 0.5)
	end
	if c.kind == KIND_SEEKER and c.shown and not c.shut and t >= c.len - 0.42 then
		c.shut = true
		lp:EmitSound("doors/heavy_metal_stop1.wav", 75, 78, 0.6)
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
-- Over the picture: film bars, less colour, the words, black at both ends
-- ============================================================================

-- how much of a film it still is: goes as the camera reaches your eyes
local function Film(c, t)
	if t >= c.len then return 0 end
	return c.kind == KIND_SEEKER and 1 or 1 - Smoother((t - c.flyAt) / (c.len - c.flyAt))
end

local MODIFY = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }
hook.Add("RenderScreenspaceEffects", "HNS_Cine", function()
	local c = cine
	if not c then return end
	local f = Film(c, CurTime() - c.start)
	if f <= 0 then return end
	MODIFY["$pp_colour_brightness"] = c.L.bright * f
	MODIFY["$pp_colour_contrast"] = 1 + 0.16 * f
	MODIFY["$pp_colour_colour"] = Lerp(f, 1, c.L.sat)
	DrawColorModify(MODIFY)
end)

-- { from, to, words, font, height on the screen, on a brush stroke }
local WORDS = {
	[1] = {
		{ 0.5, 3.6, "Ready or not", "FracK_Title", 0.75 },
		{ 4.1, 6.3, "here we come", "FracK_Huge", 0.72, true },
	},
	[0] = {
		{ 0.4, 1.6, "Run", "FracK_Huge", 0.73 },
		{ 2.0, 4.4, "Do not let them find you", "FracK_Title", 0.75 },
	},
}

hook.Add("DrawOverlay", "HNS_Cine", function()
	local c = cine
	if not c then return end
	local K = hg.Kit
	local w, h = ScrW(), ScrH()
	local t = CurTime() - c.start
	local f = Film(c, t)

	if f > 0 then
		K.Grad("d", 0, h * 0.5, w, h * 0.4, 0, 0, 0, 170 * f)
		K.Grain(0, 0, w, h, 7 * f)
		local bh = h * 0.12 * f
		surface.SetDrawColor(0, 0, 0, 255)
		surface.DrawRect(0, 0, w, bh)
		surface.DrawRect(0, h - bh, w, bh + 1)
	end

	if c.shown then
		for _, o in ipairs(WORDS[c.kind]) do
			local a = Smooth((t - o[1]) / 0.25) * (1 - Smooth((t - o[2] + 0.35) / 0.35))
			if a > 0.01 then
				-- it creeps closer all the while
				local grow = 1 + 0.035 * (t - o[1])
				local x, y = w / 2, h * o[5]
				local m = Matrix()
				m:Translate(Vector(x, y, 0))
				m:Scale(Vector(grow, grow, 1))
				m:Translate(Vector(-x, -y, 0))
				cam.PushModelMatrix(m, true)
				if o[6] then
					local tw, th = K.TextW(o[3], o[4]), draw.GetFontHeight(o[4])
					local col = c.L.col
					K.Stroke(x - tw * 0.62, y - th * 0.52, tw * 1.36, th * 1.06, K.Out((t - o[1]) / 0.4), col.r, col.g, col.b, 235 * a)
				end
				K.Text(o[3], o[4], x, y, Color(238, 235, 228, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 0.6)
				cam.PopModelMatrix()
			end
		end
	end

	-- black until there is a picture, then lifting
	local black = c.shown and 1 - Smooth((RealTime() - c.shown - 0.1) / 0.5) or 1
	if c.kind == KIND_SEEKER then -- the cut to your own eyes
		black = math.max(black, t < c.len and Smooth((t - c.len + 0.42) / 0.06) or 1 - Smooth((t - c.len - 0.05) / 0.5))
	else -- a blink over the frames inside the head
		local x = (t - (c.len - 0.09)) / 0.1
		black = math.max(black, 0.8 * math.exp(-x * x))
	end
	if black > 0.01 then
		surface.SetDrawColor(0, 0, 0, 255 * math.min(black, 1))
		surface.DrawRect(0, 0, w, h)
	end
end)