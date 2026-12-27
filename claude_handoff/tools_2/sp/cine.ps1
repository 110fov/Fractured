. "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\edit.ps1"
$d='gamemodes\zcity\gamemode\modes\hideandseek'
Open-F "$d\cl_hns_cinematic.lua"
$a=$T.IndexOf('-- The camera of the Hide'); $b=$T.IndexOf('local cine'); $T=$T.Remove($a,$b-$a).Insert($a,'-- The camera of the Hide and Seek intros (see sh_hns_cinematic.lua): a few shots with
-- hard cuts. A shot gives where the camera is and what it looks at, both measured from
-- the feet of whoever leads (forward, right, up). A wall in between pulls the camera
-- closer, and a side shot takes the side with more room.

local KIND_SEEKER = 1
local LOOK = {
	[0] = { z = 50, col = Color(150, 166, 188), sat = 0.62, bright = -0.015 }, -- hiders
	[1] = { z = 56, col = Color(176, 26, 22), sat = 0.42, bright = -0.03 },    -- seekers
}

')
$a=$T.IndexOf('	local K, L = MODE.HNS_CINE[kind], LOOK[kind]'); $b=$T.IndexOf('	MODE.HNSCineLocal = { untilT'); $T=$T.Remove($a,$b-$a).Insert($a,'	local K = MODE.HNS_CINE[kind]
	cine = {
		kind = kind, start = start, len = len, yaw = camYaw, lead = lead, focus = focus, role = role,
		flyAt = K.flyAt, cuts = K.cuts, L = LOOK[kind], rows = rows,
		pivot = focus, got = RealTime(),
	}
')
$a=$T.IndexOf('local BOX = Vector(5, 5, 5)'); $b=$T.IndexOf('hook.Add("PostHGCalcView", "HNS_Cine", Camera)'); $T=$T.Remove($a,$b-$a).Insert($a,@'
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

'@.Replace("`r","").Replace("`n",$(if($T.Contains("`r`n")){"`r`n"}else{"`n"})))
$a=$T.IndexOf('	if t >= c.flyAt and c.shown and not c.flew'); $b=$T.IndexOf('end)',$a); $T=$T.Remove($a,$b-$a).Insert($a,'	-- a heart, faster for the ones who run
	if c.shown and t < c.len - 0.3 and t > (c.beat or 0) then
		c.beat = t + (c.kind == KIND_SEEKER and 1.05 or 0.62)
		lp:EmitSound("player/heartbeat1.wav", 75, c.kind == KIND_SEEKER and 86 or 112, 0.5)
	end
	if c.kind == KIND_SEEKER and c.shown and not c.shut and t >= c.len - 0.42 then
		c.shut = true
		lp:EmitSound("doors/heavy_metal_stop1.wav", 75, 78, 0.6)
	end
')
$a=$T.IndexOf('-- Over the picture: up out'); $T=$T.Substring(0,$a)+@'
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
		{ 4.1, 7.1, "here we come", "FracK_Huge", 0.72, true },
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
		local bh = h * 0.12 * f
		surface.SetDrawColor(0, 0, 0, 255)
		surface.DrawRect(0, 0, w, bh)
		surface.DrawRect(0, h - bh, w, bh + 1)
		K.Grain(0, 0, w, h, 7 * f)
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
'@.Replace("`r","").Replace("`n",$(if($T.Contains("`r`n")){"`r`n"}else{"`n"}))
Save-F

