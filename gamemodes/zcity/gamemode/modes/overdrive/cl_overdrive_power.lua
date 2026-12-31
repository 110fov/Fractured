local MODE = MODE

-- Overdrive, what its powers look like: the body while they happen, the camera, and everything
-- round it. (What they do: sv_overdrive.lua. The wheel is Beatdown's: cl_beatdown_power.lua)

-- (read before sh_overdrive.lua: the table is there already, what is in it comes later)
hg.Overdrive = hg.Overdrive or {}
local K, S, OD = hg.Kit, hg.BeatUI, hg.Overdrive
if not K or not S or not S.ACTS then return end
local clamp, sin, cos, pi, max, min, exp, rand = math.Clamp, math.sin, math.cos, math.pi, math.max, math.min, math.exp, math.Rand
local UP = Vector(0, 0, 1)
local GLOW = Material("sprites/light_glow02_add")
local RING = Material("vgui/fractured/beatdown/ring.png", "smooth mips")
local BOLT, CORE = Material("trails/electric"), Material("trails/laser")
local function Ease(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function Team(p) return S.Paint(hg.BeatdownTeam(p)) end

---------------------------------------------------------------------------
-- the bodies. Columns: time  drop fold twist roll head kneel wide shake tuck dangle (cl_beatdown_cam.lua)
---------------------------------------------------------------------------
local C = S.CURLS
S.SPOTS = S.SPOTS or {}
-- the arm straight out, the palm at them
S.SPOTS.aim = function(c, s, f, r) return c.sh + f * 23 + UP * 2 - r * (s * 3), c.H.PalmAngle(UP * 0.95 + f * 0.25, f), r * s - UP * 0.7, C.open end
-- both hands round something that is not there yet
S.SPOTS.gather = function(c, s, f, r)
	local n = CurTime()
	return c.chest + f * 13 + r * (s * (7 + 0.6 * sin(n * 17))) - UP * 2, c.H.PalmAngle(f * 0.75 + UP * 0.35, r * -s), r * s - UP * 0.8, C.claw
end
-- a picture frame made of fingers
S.SPOTS.frame = function(c, s, f, r) return c.head + f * 13 + r * (s * 6) + UP * (s * 1.5), c.H.PalmAngle(UP * s * 0.9 + r * (-s * 0.35), f), r * s - UP * 0.5, C.flat end
-- winding it all back, the hands one behind the other
S.SPOTS.wind = function(c, s, f, r)
	local a = -CurTime() * 15 + (s == 1 and 0 or pi)
	return c.chest + f * (14 + 5 * cos(a)) + UP * (6 * sin(a)) + r * (s * 5), c.H.PalmAngle(r * (-s * 0.8) + f * 0.4, UP * -cos(a) + f * sin(a)), r * s - UP * 0.4, C.fist
end
-- behind the back like a sprinter off the blocks
S.SPOTS.wing = function(c, s, f, r) return c.sh - f * 17 - UP * 9 + r * (s * 9), c.H.PalmAngle(f * -0.8 - UP * 0.5, r * -s), UP * 0.6 + r * (s * 0.7), C.flat end

local A = S.ACTS
A.slip = { keys = {
		{ 0.00,  0,   0,   0,  0,   0, 0, 0,   0 },
		{ 0.11, 13,  26, -12, -3, -16, 0, 0.5, 0.3 },
		{ 0.18, 10,  46,   6,  2, -38, 0, 0.7, 0.5 },
		{ 0.42, 10,  48,  10,  4, -40, 0, 0.7, 0.6 },
		{ 0.50,  9, -14, -18, -5,   6, 0, 1.0, 0.4 },
		{ 0.62,  0,   0,   0,  0,   0, 0, 0,   0 } },
	hands = { { 0, "sides", "sides" }, { 0.1, "front", "back" }, { 0.18, "wing", "wing" }, { 0.43, "wing", "wing" }, { 0.52, "low", "wide" }, { 0.62, "sides", "sides" } } }
A.rewind = { keys = {
		{ 0.00, 0,   0,   0,  0,   0, 0, 0,   0 },
		{ 0.12, 5,  18,  22,  5,  14, 0, 0.6, 0.3 },
		{ 0.30, 7,  -8, -16, -5,  -8, 0, 0.7, 0.8 },
		{ 0.50, 6,  -4,  20,  5,  -6, 0, 0.7, 0.8 },
		{ 0.70, 8,  -8, -12, -4, -10, 0, 0.8, 0.9 },
		{ 0.80, 9,  24,   0,  0,  18, 0, 0.9, 0.4 },
		{ 0.96, 0,   0,   0,  0,   0, 0, 0,   0 } },
	hands = { { 0, "sides", "sides" }, { 0.12, "wind", "wind" }, { 0.7, "wind", "wind" }, { 0.8, "low", "low" }, { 0.96, "sides", "sides" } } }
A.wire = { keys = {
		{ 0.00,  0,   0,   0,  0,   0, 0, 0,   0 },
		{ 0.30, 10,  12,  28,  6,  -4, 0, 0.8, 0.9 },
		{ 0.46,  8,  -6,  32,  7, -10, 0, 0.9, 1.4 },
		{ 0.54,  6,  22, -24, -5,  -8, 0, 1.0, 1.7 },
		{ 0.90,  6,  16, -20, -4,  -6, 0, 1.0, 1.3 },
		{ 1.20,  0,   0,   0,  0,   0, 0, 0,   0 } },
	hands = { { 0, "sides", "sides" }, { 0.28, "gather", "gather" }, { 0.44, "back", "gather" }, { 0.53, "aim", "low" }, { 0.92, "aim", "low" }, { 1.2, "sides", "sides" } } }
A.blades = { keys = {
		{ 0.00,  0,   0,   0,  0,   0, 0,   0,   0 },
		{ 0.30, 14,  34,  34,  5,  24, 0,   0.7, 0.4 },
		{ 0.46, 12,  26,  40,  6,  16, 0,   0.9, 0.7 },
		{ 0.62,  2, -20, -34, -6, -22, 0,   1.1, 0.8 },
		{ 0.80,  3, -14, -22, -4, -16, 0,   1.0, 0.3 },
		{ 1.02,  0,   0,   0,  0,   0, 0,   0,   0 } },
	hands = { { 0, "sides", "sides" }, { 0.3, "cross", "cross" }, { 0.46, "cross", "cross" }, { 0.6, "open", "open" }, { 0.8, "wide", "wide" }, { 1.02, "sides", "sides" } } }
A.hole = { keys = {
		{ 0.00,  0,   0,   0,  0,   0, 0, 0,   0 },
		{ 0.26,  9,  22,   0,  0,  18, 0, 0.8, 0.8 },
		{ 0.46, 14,  30,  22,  5,  12, 0, 1.0, 1.4 },
		{ 0.60,  6,  -8,  34,  8, -12, 0, 1.0, 1.2 },
		{ 0.70,  9,  34, -26, -6, -10, 0, 1.1, 0.6 },
		{ 1.00,  7,  22, -18, -4,  -8, 0, 1.0, 0.5 },
		{ 1.36,  0,   0,   0,  0,   0, 0, 0,   0 } },
	hands = { { 0, "sides", "sides" }, { 0.2, "gather", "gather" }, { 0.48, "gather", "gather" }, { 0.6, "over", "gather" }, { 0.69, "aim", "low" }, { 1.02, "aim", "low" }, { 1.36, "sides", "sides" } } }
A.freeze = { keys = {
		{ 0.00, 0,   0,   0,  0,   0, 0,   0,   0 },
		{ 0.24, 7,   9,  10,  9,   6, 0,   0.8, 0 },
		{ 0.46, 8,  12,  12, 11,   8, 0,   0.8, 0.1 },
		{ 0.54, 6, -16,  -6, -6, -14, 0,   0.9, 0.9 },
		{ 0.90, 4, -10,  -4, -5, -10, 0,   0.9, 0.1 },
		{ 1.20, 0,   0,   0,  0,   0, 0,   0,   0 } },
	hands = { { 0, "sides", "sides" }, { 0.22, "frame", "frame" }, { 0.48, "frame", "frame" }, { 0.56, "open", "open" }, { 0.92, "flex", "low" }, { 1.2, "sides", "sides" } } }

local F = S.FACES
F.slip = function(In) local k = In(0.08, 0.5) return { grimace = k }, 0.1 * k, 0.5 * k end
F.rewind = function(In) local k = In(0.1, 0.7) return { grimace = k }, 0.3 * k, 0.8 * k end
F.wire = function(In) local k = In(0.42, 1) return { scream = k * 0.7, grimace = k * 0.5 }, k * 0.6, 0.3 * k end
F.blades = function(In) local k = In(0.5, 0.85) return { scream = k }, k * 0.9, 0.2 * k end
F.hole = function(In) local k = In(0.5, 1.05) return { scream = k }, k * 0.9, 0.3 * k end
F.freeze = function(In) local k = In(0.2, 0.5) return { grimace = k * 0.4 }, 0, 0.35 * k end

-- time, how far round (deg), distance, height, looks at, zoom
local P = S.SHOTS
P.rewind = { { 0, 162, 70, 14, 8, 74 }, { 0.12, 158, 120, 26, 6, 80 }, { 0.72, 150, 136, 34, 4, 86 }, { 0.95, 172, 56, 14, 14, 74 } }
P.blades = { { 0, 30, 84, -8, 6, 66 }, { 0.45, 12, 70, -16, 10, 58 }, { 0.62, -10, 138, -14, 6, 74 }, { 1, -36, 132, 12, 2, 72 } }
P.freeze = { { 0, 22, 74, 8, 16, 60 }, { 0.46, 6, 42, 12, 18, 46 }, { 0.54, 0, 104, -6, 8, 80 }, { 1.2, -20, 118, 6, 4, 74 } }

---------------------------------------------------------------------------
-- pictures of a body left behind it
---------------------------------------------------------------------------
local ghosts, dolls = {}, {}
local WHITE = CreateMaterial("od_ghost1", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$model"] = "1", ["$additive"] = "1", ["$nofog"] = "1" })
local function Doll(path)
	local e = dolls[path]
	if IsValid(e) then return e end
	e = ClientsideModel(path, RENDERGROUP_OPAQUE)
	if not IsValid(e) then return end
	e:SetNoDraw(true)
	e:AddCallback("BuildBonePositions", function(ent, n)
		local list = ent.odBones
		if not list then return end
		for i = 0, n - 1 do if list[i] and ent:GetBoneMatrix(i) then ent:SetBoneMatrix(i, list[i]) end end
	end)
	dolls[path] = e
	return e
end
local function Ghost(p, len, c, k)
	if #ghosts > 26 then table.remove(ghosts, 1) end
	local e = hg.GetCurrentCharacter(p)
	if not IsValid(e) or not e:GetModel() then return end
	local list, any = {}, false
	for i = 0, e:GetBoneCount() - 1 do local m = e:GetBoneMatrix(i) if m then list[i], any = m, true end end
	if any then ghosts[#ghosts + 1] = { bones = list, path = e:GetModel(), at = e:GetPos(), t = CurTime(), len = len, c = c, k = k or 1, who = p } end
end
local function DrawGhosts(now, lp)
	if #ghosts == 0 then return end
	render.MaterialOverride(WHITE)
	for i = #ghosts, 1, -1 do
		local g = ghosts[i]
		local k = (now - g.t) / g.len
		if k >= 1 or k < 0 then table.remove(ghosts, i)
		-- (not from inside your own)
		elseif g.who ~= lp or lp:ShouldDrawLocalPlayer() or g.at:DistToSqr(lp:GetPos()) > 70 * 70 then
			local e = Doll(g.path)
			if e then
				e.odBones = g.bones
				e:SetPos(g.at)
				e:InvalidateBoneCache()
				e:SetupBones()
				local a = (1 - k) ^ 1.5 * 0.5 * g.k
				render.SetColorModulation(g.c.r / 255 * a, g.c.g / 255 * a, g.c.b / 255 * a)
				e:DrawModel()
			end
		end
	end
	render.SetColorModulation(1, 1, 1)
	render.MaterialOverride()
end

---------------------------------------------------------------------------
-- lightning
---------------------------------------------------------------------------
local bolts = {}
local function Bolt(a, b, len, c, wide, wait) bolts[#bolts + 1] = { a = a, b = b, t = CurTime() + (wait or 0), len = len, c = c, w = wide } end
local function Zig(a, b, wide, c, alpha, seed)
	local d = b - a
	local l = d:Length()
	if l < 2 then return end
	local n = clamp(math.floor(l / 22), 3, 22)
	local ang = d:Angle()
	local r, u = ang:Right(), ang:Up()
	local pts = {}
	for i = 0, n do
		local k = i / n
		local loose = sin(k * pi) * min(l * 0.09, 26)
		pts[i] = a + d * k + r * ((K.Hash(i, seed) - 0.5) * 2 * loose) + u * ((K.Hash(i, seed + 31) - 0.5) * 2 * loose)
	end
	for pass = 1, 2 do
		render.SetMaterial(pass == 1 and BOLT or CORE)
		render.StartBeam(n + 1)
		for i = 0, n do render.AddBeam(pts[i], pass == 1 and wide or wide * 0.36, i * 0.4 + seed * 0.1, pass == 1 and Color(c.r, c.g, c.b, 255 * alpha) or Color(255, 255, 255, 255 * alpha)) end
		render.EndBeam()
	end
	return pts
end

---------------------------------------------------------------------------
-- the blades
---------------------------------------------------------------------------
local BLADES = { "models/weapons/tfa_l4d2/w_kf2_katana.mdl", "models/weapons/tfa_nmrih/w_me_axe_fire.mdl", "models/weapons/tfa_nmrih/w_me_machete.mdl", "models/weapons/tfa_nmrih/w_me_cleaver.mdl", "models/models/danguyen/w_gms_sickle.mdl" }
local steel = {}
local function Steel(i)
	local e = steel[i]
	if IsValid(e) then return e end
	e = ClientsideModel(BLADES[i], RENDERGROUP_OPAQUE)
	if not IsValid(e) then return end
	e:SetNoDraw(true)
	-- whichever way it was modelled, it is its long side that counts
	local a, b = e:GetModelRenderBounds()
	local s = b - a
	e.odMid = (a + b) / 2
	e.odFix = s.x >= s.y and s.x >= s.z and Angle(0, 0, 0) or s.y >= s.z and Angle(0, -90, 0) or Angle(90, 0, 0)
	e.odLong = max(s.x, s.y, s.z)
	steel[i] = e
	return e
end
local function DrawBlade(i, pos, ang)
	local e = Steel(i)
	if not e then return end
	local m = Matrix()
	m:SetTranslation(pos)
	m:SetAngles(ang)
	m:Rotate(e.odFix)
	local sc = 44 / max(e.odLong, 1)
	m:Scale(Vector(sc, sc, sc))
	m:Translate(-e.odMid)
	e:SetPos(pos)
	e:SetAngles(angle_zero)
	-- (the light of where it is)
	local w = Matrix()
	w:Translate(-pos)
	e:EnableMatrix("RenderMultiply", w * m)
	e:SetupBones()
	e:DrawModel()
end
local flying = {}
local N = #BLADES
local function BladeAt(p, i, now, k)
	local a = now * 5.6 + i / N * pi * 2
	local c = p:WorldSpaceCenter()
	local r = 62 * k
	return c + Vector(cos(a) * r, sin(a) * r, 6 * sin(now * 3 + i * 2.1) + 3), a
end

---------------------------------------------------------------------------
-- all of it
---------------------------------------------------------------------------
local ICE = CreateMaterial("od_ice_skin1", "VertexLitGeneric", { ["$basetexture"] = "vgui/black", ["$envmap"] = "env_cubemap", ["$envmaptint"] = "[0.7 1.1 1.5]", ["$additive"] = "1", ["$model"] = "1", ["$nofog"] = "1" })
local paths = {}

hook.Add("PostDrawTranslucentRenderables", "Overdrive_Power", function(depth, sky)
	if sky or depth or not OD.On() then return end
	local now, eye, lp = CurTime(), EyePos(), LocalPlayer()
	DrawGhosts(now, lp)
	for i = #paths, 1, -1 do
		local o = paths[i]
		local k = (now - o.t) / 1.1
		if k >= 1 then table.remove(paths, i)
		else
			render.SetMaterial(CORE)
			render.StartBeam(#o.list)
			for n, v in ipairs(o.list) do render.AddBeam(v + UP * 34, 9 * (1 - k), n * 0.2 + now * 2, Color(o.c.r, o.c.g, o.c.b, 200 * (1 - k))) end
			render.EndBeam()
		end
	end
	for i = #bolts, 1, -1 do
		local o = bolts[i]
		local k = (now - o.t) / o.len
		if k >= 1 then table.remove(bolts, i)
		elseif k >= 0 then
			local a = isfunction(o.a) and o.a() or o.a
			local step = math.floor(now * 26)
			Zig(a, o.b, o.w * (1 - k * 0.6), o.c, 1 - k * k, step + i * 7)
			if step % 2 == 0 then Zig(a, o.b, o.w * 0.5, o.c, 0.7 * (1 - k), step + i * 13 + 5) end
			render.SetMaterial(GLOW)
			local g = o.w * rand(3.4, 5) * (1 - k)
			render.DrawSprite(o.b, g, g, Color(190, 225, 255, 255))
		end
	end
	for i = #flying, 1, -1 do
		local o = flying[i]
		local k = (now - o.t) / o.len
		if k >= 1 then
			table.remove(flying, i)
			sound.Play("physics/metal/metal_sheet_impact_bullet" .. math.random(1, 2) .. ".wav", o.b, 78, math.random(90, 120), 0.8)
		elseif k >= 0 then
			local at = LerpVector(k, o.a, o.b)
			local dir = (o.b - o.a):Angle()
			DrawBlade(o.i, at, Angle(dir.p + now * 1500, dir.y, 90))
			render.SetMaterial(CORE)
			render.DrawBeam(at, at - dir:Forward() * min(110, o.a:Distance(at)), 9, 0, 1, Color(o.c.r, o.c.g, o.c.b, 170))
		end
	end
	for _, p in player.Iterator() do
		if p:Alive() and not p:IsDormant() and p:GetPos():DistToSqr(eye) < 3000 * 3000 then
			local e = hg.GetCurrentCharacter(p)
			if IsValid(e) then
				local _, t, W = hg.BeatdownPower(p)
				local seen = p ~= lp or p:ShouldDrawLocalPlayer()
				-- held: frost on the skin
				local cold = p:GetNWFloat("od_ice", 0) - now
				if cold > 0 and (seen or e ~= p) then
					local a = min(cold / 0.3, 1) * (0.85 + 0.15 * sin(now * 31))
					render.MaterialOverride(ICE)
					render.SetColorModulation(a, a, a)
					e:DrawModel()
					render.SetColorModulation(1, 1, 1)
					render.MaterialOverride()
				end
				-- in the hands, before it is let go
				if W and (W.id == "wire" or W.id == "hole") and t > 0.12 and t < (W.id == "wire" and 0.52 or 0.64) then
					local a, b = S.HandAt(e, "R"), S.HandAt(e, "L")
					if a and b then
						local k = Ease((t - 0.12) / 0.3)
						local mid = (a + b) / 2
						if W.id == "wire" then
							local step = math.floor(now * 30)
							Zig(a, b, 7 * k, Color(120, 190, 255), 1, step)
							Zig(a, mid + VectorRand() * 14, 4 * k, Color(120, 190, 255), 0.8, step + 3)
							render.SetMaterial(GLOW)
							render.DrawSprite(mid, 40 * k * rand(0.7, 1.2), 40 * k * rand(0.7, 1.2), Color(150, 210, 255))
						else
							if t > 0.5 then mid = a end
							render.SetColorMaterial()
							render.DrawSphere(mid, 4.6 * k, 14, 12, Color(0, 0, 0, 255))
							render.SetMaterial(RING)
							local n = (eye - mid):GetNormalized()
							render.DrawQuadEasy(mid, n, 15 * k, 15 * k, Color(255, 170, 70, 255), now * 400 % 360)
							render.DrawQuadEasy(mid, (n + UP * 1.6):GetNormalized(), 24 * k, 24 * k, Color(255, 120, 40, 230), -now * 520 % 360)
						end
					end
				end
				-- weapons going round them
				local left = hg.BeatdownHas(p, "blades")
				if left > 0 then
					p.odBladeOn = p.odBladeOn or now
					local k = K.Back(clamp((now - p.odBladeOn) / 0.35, 0, 1))
					local c = Team(p)
					local own = p == lp and not p:ShouldDrawLocalPlayer()
					for i = 1, N do
						local at, a = BladeAt(p, i, now, k)
						DrawBlade(i, at, Angle(18 * sin(now * 2 + i), math.deg(a) + 62, now * 720 + i * 70))
						-- what the air does behind it
						render.SetMaterial(CORE)
						render.StartBeam(8)
						for j = 0, 7 do
							local q = BladeAt(p, i, now - j * 0.022, k)
							render.AddBeam(q, (own and 5 or 9) * (1 - j / 7), j / 7, Color(c.r, c.g, c.b, (own and 90 or 190) * (1 - j / 7)))
						end
						render.EndBeam()
					end
				else p.odBladeOn = nil end
			end
		end
	end
end)

-- pictures behind whoever is quick, sparks in the ice, the sound of the blades
local nextLook = 0
hook.Add("Think", "Overdrive_Trails", function()
	local now = CurTime()
	if now < nextLook then return end
	nextLook = now + 0.03
	if not OD.On() then
		if #ghosts > 0 then ghosts = {} end
		return
	end
	for _, p in player.Iterator() do
		if p:Alive() and not p:IsDormant() and p:GetPos():DistToSqr(EyePos()) < 2200 * 2200 then
			local _, t, W = hg.BeatdownPower(p)
			local c = Team(p)
			if W and W.id == "slip" and t > OD.DASH0 and t < OD.DASH1 + 0.05 and (p.odGhost or 0) < now then p.odGhost = now + 0.035 Ghost(p, 0.6, c)
			elseif W and W.id == "rewind" and t > 0.1 and t < 0.74 and (p.odGhost or 0) < now then p.odGhost = now + 0.05 Ghost(p, 0.9, Color(150, 210, 255))
			elseif hg.BeatdownHas(p, "slip") > 0 and p:GetVelocity():Length2DSqr() > 200 * 200 and (p.odGhost or 0) < now then p.odGhost = now + 0.1 Ghost(p, 0.32, c, 0.6) end
			if hg.BeatdownHas(p, "blades") > 0 and (p.odWhirl or 0) < now then
				p.odWhirl = now + 0.224
				p:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 68, math.random(116, 138), 0.42, CHAN_STATIC)
			end
			if p:GetNWFloat("od_ice", 0) > now and (p.odFrost or 0) < now then
				p.odFrost = now + 0.05
				local at = p:WorldSpaceCenter()
				local em = ParticleEmitter(at)
				if em then
					local q = em:Add("effects/spark", at + VectorRand() * 22)
					if q then
						q:SetVelocity(UP * rand(-26, -6) + VectorRand() * 5) q:SetDieTime(rand(0.4, 0.9)) q:SetStartAlpha(255) q:SetEndAlpha(0)
						q:SetStartSize(rand(0.6, 1.5)) q:SetEndSize(0) q:SetRoll(rand(0, 360)) q:SetRollDelta(rand(-6, 6)) q:SetColor(190, 232, 255)
					end
					em:Finish()
				end
			end
		end
	end
end)

local function Light(at, r, g, b, size, len)
	local d = DynamicLight(math.random(4000, 8000))
	if d then d.pos, d.r, d.g, d.b, d.brightness, d.size, d.decay, d.dietime = at, r, g, b, 4, size, size / len, CurTime() + len end
end
local FROST, SPARK = Color(205, 236, 255), Color(120, 190, 255)

---------------------------------------------------------------------------
-- what the server says about it. 1 dash  2 rewind  3 lightning  4 blades out  5 blades let go
-- 6 ice  7 spat out  8 the hole thrown
---------------------------------------------------------------------------
net.Receive("od_fx", function()
	local ply, what, at = net.ReadEntity(), net.ReadUInt(4), net.ReadVector()
	local list = {}
	for i = 1, net.ReadUInt(5) do list[i] = net.ReadVector() end
	if not IsValid(ply) then return end
	local lp = LocalPlayer()
	local own = ply == lp
	local c = Team(ply)
	if what == 1 then
		ply:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 76, 60, 1)
		S.Puff(at, 18, 260, Color(150, 138, 122), 34, 110)
		timer.Simple(OD.DASH1 - 0.1, function()
			if not IsValid(ply) or not ply:Alive() then return end
			ply:EmitSound("physics/cardboard/cardboard_box_impact_soft" .. math.random(1, 7) .. ".wav", 70, 84, 0.6)
			S.Puff(ply:GetPos(), 10, 160, Color(150, 138, 122), 26, 90)
		end)
		if own then hg.PlayImpactFrames(0.14, VectorRand()) end
	elseif what == 2 then
		ply:EmitSound("ambient/machines/spindown.wav", 78, 190, 0.7)
		ply:EmitSound("ambient/levels/citadel/portal_beam_shoot" .. math.random(1, 6) .. ".wav", 74, 84, 0.5)
		timer.Simple(0.66, function()
			if not IsValid(ply) or not ply:Alive() then return end
			ply:StopSound("ambient/machines/spindown.wav")
			ply:EmitSound("ambient/machines/thumper_hit.wav", 74, 140, 0.45)
			S.RingAt(ply:GetPos(), 130, 0.45, FROST)
			S.Puff(ply:GetPos(), 14, 200, FROST, 22, 90)
			if own then S.Tint(Color(150, 210, 255), 0.35, 0.6) end
		end)
		if #list > 1 then paths[#paths + 1] = { list = list, t = CurTime(), c = FROST } end
	elseif what == 3 then
		ply:EmitSound("ambient/energy/whiteflash.wav", 80, 128, 0.5)
		ply:EmitSound("ambient/energy/zap" .. table.Random({ 1, 2, 3, 5, 6, 7, 8, 9 }) .. ".wav", 88, 92, 1)
		local e = hg.GetCurrentCharacter(ply)
		local last = function() return IsValid(e) and S.HandAt(e, "R") or at + UP * 50 end
		if #list == 0 then
			local f = ply:GetAimVector()
			for _ = 1, 3 do Bolt(last, at + UP * 48 + f * rand(90, 150) + VectorRand() * 40, 0.3, SPARK, 9) end
			return
		end
		for i, v in ipairs(list) do
			local from = last
			Bolt(from, v, 0.5, SPARK, 20 - i, (i - 1) * 0.07)
			timer.Simple((i - 1) * 0.07, function()
				sound.Play("ambient/energy/zap" .. table.Random({ 1, 2, 3, 5, 6, 7, 8, 9 }) .. ".wav", v, 84, math.random(94, 112), 0.8)
				Light(v, 120, 190, 255, 340, 0.4)
				local fx = EffectData()
				fx:SetOrigin(v) fx:SetNormal(UP) fx:SetMagnitude(3) fx:SetScale(2) fx:SetRadius(5)
				util.Effect("Sparks", fx)
				if v:DistToSqr(lp:GetPos()) < 80 * 80 then S.Tint(SPARK, 0.6, 0.5) util.ScreenShake(EyePos(), 9, 60, 0.5, 200) end
			end)
			last = v
		end
		if own then hg.PlayImpactFrames(0.18, VectorRand()) end
	elseif what == 4 then
		ply:EmitSound("ambient/machines/slicer" .. math.random(1, 4) .. ".wav", 80, 96, 0.8)
		ply:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 74, 74, 1)
		S.RingAt(at, 150, 0.45, c)
		S.Puff(at, 16, 240, Color(150, 138, 122), 28, 100)
		if own then util.ScreenShake(EyePos(), 6, 30, 0.4, 200) end
	elseif what == 5 then
		ply:EmitSound("ambient/machines/catapult_throw.wav", 78, 150, 0.6)
		local now = CurTime()
		for i = 1, N do
			local from = BladeAt(ply, i, now, 1)
			local to = list[(i - 1) % max(#list, 1) + 1]
			if not to then
				-- nobody there: into the next wall
				local out = (from - at):GetNormalized()
				to = util.TraceLine({ start = from, endpos = from + out * 700 - UP * 60, mask = MASK_SOLID_BRUSHONLY }).HitPos
			end
			flying[#flying + 1] = { i = i, a = from, b = to, t = now, len = 0.06 + from:Distance(to) / 1700, c = c }
		end
	elseif what == 6 then
		sound.Play("npc/scanner/scanner_photo1.wav", at + UP * 50, 90, 88, 1)
		sound.Play("physics/glass/glass_sheet_break" .. math.random(1, 3) .. ".wav", at + UP * 50, 84, 68, 0.6)
		S.RingAt(at, 620, 0.7, FROST)
		S.RingAt(at, 380, 0.5, Color(255, 255, 255))
		S.Puff(at, 30, 640, FROST, 46, 110)
		Light(at + UP * 60, 225, 242, 255, 900, 0.5)
		for _, v in ipairs(list) do
			sound.Play("physics/glass/glass_impact_bullet" .. math.random(1, 4) .. ".wav", v, 78, 74, 0.8)
			S.Puff(v - UP * 20, 10, 90, FROST, 26, 120)
		end
		if own then S.Tint(Color(235, 246, 255), 0.6, 0.6) end
	elseif what == 7 then
		S.RingAt(at, 180, 0.5, c)
		if own then
			S.spat = RealTime()
			S.Tint(Color(160, 220, 90), 0.4, 1.4)
			-- (one thing at a time: what else there is to say waits)
			if S.said and S.said[1] then S.said[1].at = nil end
			if S.gain then S.gain.at = math.max(S.gain.at, RealTime() + 2.2) S.gain.heard = nil end
		end
	elseif what == 8 then
		ply:EmitSound("ambient/machines/catapult_throw.wav", 78, 78, 0.7)
		ply:EmitSound("ambient/levels/citadel/portal_beam_shoot" .. math.random(1, 6) .. ".wav", 80, 60, 0.8)
	end
end)