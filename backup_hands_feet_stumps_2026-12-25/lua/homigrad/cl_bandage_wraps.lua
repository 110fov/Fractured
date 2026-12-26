-- Bandages on the body, wound round the shape of the body that wears them.
--
-- Every player model has its own arms and chest, so nothing here has a fixed size: the
-- first time a model is bandaged its own mesh is read (util.GetModelMeshes), and every turn
-- of cloth is stretched over the cut through it, the way real cloth spans the hollows.
-- One turn of the hand is one turn of cloth here, so a dressing can also be shown half done
-- (sh_dress.lua) and the finished one is the same one.
--
-- bandaged_limbs (networked): zone name -> turns, or a bone name -> true (medkits, old saves).
-- Zones: sh_dress.lua. Called from hg.RenderBandages for players, ragdolls and corpses.
-- Settings: hg_bandage_wraps 0/1 (client).
-- Test: bandage_wrap_test <zone|all|clear> [turns] (client, draws on you only).

hg = hg or {}
hg.Wraps = hg.Wraps or {}
local W = hg.Wraps

local on = CreateClientConVar("hg_bandage_wraps", "1", true, false, "Draw bandages on bodies", 0, 1)

local pi, sin, cos, max, min, abs, floor = math.pi, math.sin, math.cos, math.max, math.min, math.abs, math.floor
local B = "ValveBiped.Bip01_"
local SEG = 32 -- pieces of one turn
local KEEP = 7

W.Mat = Material("models/fractured/gauze")
W.Rubber = Material("models/fractured/rubber_band")

---------------------------------------------------------------------------
-- where the turns lie. from / to: along the bone, as a part of its length (len: units
-- instead), wide: of the cloth, tilt: how far the turns cross each other
-- bones: whose skin counts
---------------------------------------------------------------------------
local ARM = { from = 0.34, to = 0.62, wide = 1.9, tilt = 9, r = 1.9 }
local function Of(t, o) local n = table.Copy(t) for k, v in pairs(o) do n[k] = v end return n end
local ZONES = {
	head = { bone = "Head1", bones = { "Head1" }, len = 1, eyes = true, from = 1.5, to = 2.1, wide = 1.9, tilt = 7, r = 3.6 },
	neck = { bone = "Neck1", bones = { "Neck1" }, child = "Head1", from = 0.3, to = 0.62, wide = 1.6, tilt = 5, r = 2.6 },
	chest = { bone = "Spine2", bones = { "Spine1", "Spine2", "Spine4", "L_Clavicle", "R_Clavicle", "Neck1" }, len = 1, from = 1.2, to = 4.6, wide = 2.7, tilt = 5, r = 6.5, over = true },
	belly = { bone = "Spine1", bones = { "Pelvis", "Spine", "Spine1", "Spine2" }, len = 1, from = -3.4, to = 0.8, wide = 2.8, tilt = 4, r = 6 },
}
for _, s in ipairs({ "L", "R" }) do
	local k = s == "L" and "l" or "r"
	ZONES[k .. "upper"] = Of(ARM, { bone = s .. "_UpperArm", bones = { s .. "_UpperArm", s .. "_Bicep", s .. "_Elbow", s .. "_Shoulder" }, child = s .. "_Forearm", from = 0.44, to = 0.72, r = 2.1 })
	ZONES[k .. "fore"] = Of(ARM, { bone = s .. "_Forearm", bones = { s .. "_Forearm", s .. "_Ulna", s .. "_Wrist", s .. "_Elbow" }, child = s .. "_Hand", from = 0.26, to = 0.56 })
	ZONES[k .. "wrist"] = Of(ARM, { bone = s .. "_Forearm", bones = { s .. "_Forearm", s .. "_Ulna", s .. "_Wrist" }, child = s .. "_Hand", from = 0.74, to = 0.92, wide = 1.5, tilt = 7, r = 1.3 })
	ZONES[k .. "hand"] = { bone = s .. "_Hand", bones = { s .. "_Hand", s .. "_Finger1", s .. "_Finger2", s .. "_Finger3", s .. "_Finger4" }, len = 1, from = 1.7, to = 3, wide = 1.4, tilt = 14, r = 1.5 }
	ZONES[k .. "thigh"] = Of(ARM, { bone = s .. "_Thigh", bones = { s .. "_Thigh" }, child = s .. "_Calf", from = 0.46, to = 0.66, wide = 2.6, tilt = 7, r = 3.2 })
	ZONES[k .. "calf"] = Of(ARM, { bone = s .. "_Calf", bones = { s .. "_Calf" }, child = s .. "_Foot", from = 0.28, to = 0.52, wide = 2.3, tilt = 7, r = 2.4 })
	ZONES[k .. "ankle"] = Of(ARM, { bone = s .. "_Calf", bones = { s .. "_Calf", s .. "_Foot" }, child = s .. "_Foot", from = 0.8, to = 0.94, wide = 1.7, tilt = 10, r = 2, foot = s .. "_Foot" })
	-- the rubber band of a tourniquet: every turn over the last, high above what bleeds
	local T = { wide = 1.2, tilt = 1.6, band = true }
	ZONES["tq_" .. k .. "upper"] = Of(ZONES[k .. "upper"], Of(T, { from = 0.27, to = 0.3 }))
	ZONES["tq_" .. k .. "fore"] = Of(ZONES[k .. "upper"], Of(T, { from = 0.67, to = 0.7 }))
	ZONES["tq_" .. k .. "thigh"] = Of(ZONES[k .. "thigh"], Of(T, { from = 0.3, to = 0.325, wide = 1.4 }))
	ZONES["tq_" .. k .. "calf"] = Of(ZONES[k .. "thigh"], Of(T, { from = 0.8, to = 0.825, wide = 1.4 }))
end
ZONES.tq_neck = Of(ZONES.neck, { from = 0.4, to = 0.46, wide = 1.1, tilt = 1.5, band = true })
W.Zones = ZONES

---------------------------------------------------------------------------
-- the body of a model: the skin of every bone we need, in the space of the model
---------------------------------------------------------------------------
local models = {} -- mdl -> { zones = { name = { rings } }, eyes = x }
local needed = {}
for _, z in pairs(ZONES) do
	needed[B .. z.bone] = true
	for _, b in ipairs(z.bones) do needed[B .. b] = true end
end

local function ReadModel(ent, mdl)
	local meshes, bind = util.GetModelMeshes(mdl)
	if not meshes or not bind then return end
	local m = { tris = {}, rest = {}, inv = {} }
	local names = {}
	for name in pairs(needed) do
		local id = ent:LookupBone(name)
		local b = id and bind[id]
		if b and b.matrix then
			names[id] = name
			m.rest[name] = b.matrix
		end
	end
	-- every triangle of the skin, with the bone each of its corners belongs to
	local near = {}
	for _, part in ipairs(meshes) do
		local list = part.triangles or {}
		for i = 1, #list - 2, 3 do
			local t, any = {}, false
			for c = 0, 2 do
				local v = list[i + c]
				local best, much
				for _, w in ipairs(v.weights or {}) do
					if not much or w.weight > much then best, much = w.bone, w.weight end
				end
				local name = best and names[best] or false
				t[c + 1], t[c + 4] = v.pos, name
				if name then any = true near[name] = near[name] or v.pos end
			end
			if any then m.tris[#m.tris + 1] = t end
		end
	end
	-- the matrices come either way round (body to bone, or back): the skin of a bone is near it
	local a, b, n = 0, 0, 0
	for name, p in pairs(near) do
		local mat = m.rest[name]
		local other = mat:GetInverse()
		if other then
			a, b, n = a + (mat * p):Length(), b + (other * p):Length(), n + 1
		end
	end
	if n == 0 then return end
	for name, mat in pairs(m.rest) do
		local other = mat:GetInverse()
		if a < b then m.inv[name], m.rest[name] = mat, other else m.inv[name] = other end
	end
	-- how high the eyes are in the head
	local cs = ClientsideModel(mdl)
	if IsValid(cs) then
		cs:SetNoDraw(true)
		cs:ResetSequence(0)
		cs:SetupBones()
		local h = cs:LookupBone(B .. "Head1")
		local hm = h and cs:GetBoneMatrix(h)
		local att = cs:GetAttachment(cs:LookupAttachment("eyes"))
		if hm and att then m.eyes = WorldToLocal(att.Pos, att.Ang, hm:GetTranslation(), hm:GetAngles()) end
		cs:Remove()
	end
	m.eyes = m.eyes or Vector(3.6, -3, 0)
	return m
end

---------------------------------------------------------------------------
-- a cut through the skin, and the cloth over it
---------------------------------------------------------------------------
-- hull of points { x, y }, against the clock
local function Hull(pts)
	table.sort(pts, function(a, b) return a[1] < b[1] or a[1] == b[1] and a[2] < b[2] end)
	local h = {}
	local function Turn(o, a, b) return (a[1] - o[1]) * (b[2] - o[2]) - (a[2] - o[2]) * (b[1] - o[1]) end
	for i = 1, #pts do
		while #h >= 2 and Turn(h[#h - 1], h[#h], pts[i]) <= 0 do h[#h] = nil end
		h[#h + 1] = pts[i]
	end
	local low = #h + 1
	for i = #pts - 1, 1, -1 do
		while #h >= low and Turn(h[#h - 1], h[#h], pts[i]) <= 0 do h[#h] = nil end
		h[#h + 1] = pts[i]
	end
	h[#h] = nil
	return h
end

-- how far it is from the middle to the skin, all round, in the plane at `off` along n
local function Cut(skin, c, n, u, v, off, fallback)
	-- where the plane goes through the triangles
	local pts = {}
	for i = 1, #skin, 3 do
		local a, b, d = skin[i] - c, skin[i + 1] - c, skin[i + 2] - c
		local ha, hb, hd = a:Dot(n) - off, b:Dot(n) - off, d:Dot(n) - off
		if (ha > 0) ~= (hb > 0) then local p = LerpVector(ha / (ha - hb), a, b) pts[#pts + 1] = { p:Dot(u), p:Dot(v) } end
		if (hb > 0) ~= (hd > 0) then local p = LerpVector(hb / (hb - hd), b, d) pts[#pts + 1] = { p:Dot(u), p:Dot(v) } end
		if (hd > 0) ~= (ha > 0) then local p = LerpVector(hd / (hd - ha), d, a) pts[#pts + 1] = { p:Dot(u), p:Dot(v) } end
	end
	local out = {}
	if #pts < 5 then for j = 0, SEG do out[j] = fallback end return out, 0, 0 end
	local h = Hull(pts)
	local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
	for _, p in ipairs(h) do x0, x1, y0, y1 = min(x0, p[1]), max(x1, p[1]), min(y0, p[2]), max(y1, p[2]) end
	for j = 0, SEG do
		local a = j / SEG * 2 * pi
		local dx, dy = cos(a), sin(a)
		local r = 60
		for i = 1, #h do
			local p, q = h[i], h[i % #h + 1]
			-- the outward side of this edge
			local ex, ey = q[2] - p[2], p[1] - q[1]
			local l = math.sqrt(ex * ex + ey * ey)
			if l > 0.001 then
				local along = (ex * dx + ey * dy) / l
				if along > 0.0001 then r = min(r, max((ex * p[1] + ey * p[2]) / l, 0) / along) end
			end
		end
		out[j] = r < 60 and max(r, 0.4) or fallback
	end
	return out, (x0 + x1) / 2, (y0 + y1) / 2
end

local function Rnd(a, b)
	local v = sin(a * 12.9898 + b * 78.233) * 43758.5453
	return v - floor(v)
end

-- one turn: rows of points (along the bone: back, middle, front), in the space of the bone
local function Turn(skin, c, n, wide, layer, fallback, seed, band)
	local u = n:Cross(abs(n.y) < 0.9 and Vector(0, 1, 0) or Vector(0, 0, 1))
	u = n:Cross(u) -- (any side of it, but always the same one)
	u:Normalize()
	local v = n:Cross(u)
	-- the middle of the limb there
	local _, mx, my = Cut(skin, c, n, u, v, 0, fallback)
	c = c + u * mx + v * my
	local half = wide / 2
	local lift = band and 0.02 + layer * 0.095 or 0.14 + layer * 0.075
	local ring = { c = c, n = n, u = u, v = v, rows = {} }
	local mid
	for _, r in ipairs({ 2, 1, 3 }) do
		local off = (r - 2) * half
		local rad = Cut(skin, c, n, u, v, off * 0.92, fallback)
		local row = {}
		for j = 0, SEG do
			-- pulled evenly: a little of its neighbours
			local rr = max(rad[j], (rad[(j - 1) % SEG] + rad[(j + 1) % SEG]) / 2)
			-- (the edges of a strip can not go far from its middle)
			if mid then rr = math.Clamp(rr, mid[j] * 0.78, mid[j] * 1.22 + 0.25) end
			if band then rr = rr * 0.93 end -- (it cuts in)
			local a = j / SEG * 2 * pi
			local d = u * cos(a) + v * sin(a)
			local wave = r ~= 2 and (Rnd(seed + r, j % SEG) - 0.5) * (band and 0.03 or 0.1) or 0
			if r == 2 then row.r = row.r or {} row.r[j] = rr end
			row[j] = c + d * (rr + lift - (r == 2 and 0 or band and 0.02 or 0.045)) + n * (off + wave)
		end
		ring.rows[r] = row
		if r == 2 then mid = row.r end
	end
	ring.r = 0
	for j = 0, SEG - 1 do ring.r = ring.r + ring.rows[2][j]:Distance(c) / SEG end
	return ring
end

local function Zone(m, name)
	local z = ZONES[name]
	local inv = m.inv[B .. z.bone]
	if not inv then return end
	-- the skin, seen from the bone it is drawn on
	local skin, mine = {}, {}
	for _, b in ipairs(z.bones) do mine[B .. b] = true end
	for _, t in ipairs(m.tris) do
		if (mine[t[4]] and 1 or 0) + (mine[t[5]] and 1 or 0) + (mine[t[6]] and 1 or 0) >= 2 then
			local k = #skin
			skin[k + 1], skin[k + 2], skin[k + 3] = inv * t[1], inv * t[2], inv * t[3]
		end
	end
	if #skin < 12 then return end
	local len = z.len
	local axis = Vector(1, 0, 0)
	if not len then
		local child = m.rest[B .. z.child]
		if not child then return end
		local to = inv * child:GetTranslation()
		len = to:Length()
		axis = to:GetNormalized()
	end
	local from, to = z.from * len, z.to * len
	if z.eyes then from, to = m.eyes.x + z.from, m.eyes.x + z.to end
	local side = axis:Cross(Vector(0, 0, 1))
	side:Normalize()
	local other = axis:Cross(side)

	local rings = {}
	for i = 1, KEEP do
		local k = (i - 1) * 0.37 % 1
		k = abs(k * 2 - 1)
		local at = axis * (from + (to - from) * k)
		local t = math.rad(z.tilt * (i % 2 == 0 and 1 or -1) * (0.7 + 0.5 * Rnd(i, 3)))
		local n = axis * cos(t) + (i % 3 == 0 and side or other) * sin(t)
		local wide = z.wide * (0.94 + 0.12 * Rnd(i, 8))
		if z.eyes then
			-- round the forehead, lower at the back; now and then under the jaw and over the top
			local face = Vector(0, m.eyes.y, m.eyes.z)
			face:Normalize()
			if i == 4 or i == 6 then
				at = axis * (m.eyes.x - 0.2) - face * 0.6
				n = (face + axis * (i == 4 and 0.1 or -0.12)):GetNormalized()
			else
				at = axis * (from + (to - from) * k)
				n = (axis + face * (0.2 + 0.07 * (i % 2)) + axis:Cross(face) * (0.09 * (i % 2 == 0 and 1 or -1))):GetNormalized()
			end
		elseif z.over and (i == 3 or i == 6) then
			-- over one shoulder and under the other arm
			local s = i == 3 and 1 or -1
			at = axis * 4.4
			n = (axis * 0.78 + Vector(0, 0, 1) * (0.62 * s)):GetNormalized()
		elseif z.foot and i % 2 == 0 then
			-- under the foot: the heel holds it
			local f = m.rest[B .. z.foot]
			at = inv * f:GetTranslation()
			n = (axis * 0.72 + (inv * (f * Vector(3, 0, 0)) - at):GetNormalized() * 0.7):GetNormalized()
			at = at + n * 0.6
		end
		rings[i] = Turn(skin, at, n, wide, i, z.r, i * 7 + #name, z.band)
	end
	rings.axis, rings.name = axis, name
	return rings
end

function W.Rings(ent, name)
	local mdl = ent:GetModel()
	if not mdl then return end
	local m = models[mdl]
	if m == nil then
		m = ReadModel(ent, mdl) or false
		if m then
			m.solid = {}
			-- measured when something is put there for the first time
			m.zones = setmetatable({}, { __index = function(t, zone)
				local rings = ZONES[zone] and Zone(m, zone) or false
				rawset(t, zone, rings)
				return rings
			end })
		end
		models[mdl] = m
	end
	return m and m.zones[name] or nil, m
end

---------------------------------------------------------------------------
-- triangles. phase: where round the limb the first turn starts (0..1), upto: turns laid,
-- soak: how much blood comes through (0..1), spot: where (0..1)
---------------------------------------------------------------------------
local function Shade(ring, i, j, r, total, soak, spot)
	-- creased, darker at the edges, dirt here and there
	local k = 236 - 16 * (r == 2 and 0 or 1) - 12 * Rnd(i * 3 + r, j) + i * 1.6
	local red, green, blue = k, k - 5, k - 15
	if soak > 0.02 then
		local d = abs((j / SEG - spot + 0.5) % 1 - 0.5) * SEG -- steps from the wound
		local s = soak * math.exp(-(d / (2.2 + 3.4 * soak)) ^ 2) * (0.6 + 0.4 * Rnd(i, j + r * 9)) * (r == 2 and 1 or 0.62) * 0.8 ^ (total - i)
		s = min(s, 0.92)
		-- dried at the rim, wet in the middle
		red, green, blue = Lerp(s, red, 118), Lerp(s, green, 22), Lerp(s, blue, 18)
	end
	return red, green, blue
end

local NRM, TAN = Vector(), Vector()
local function Emit(rings, from, upto, phase, soak, spot, fn, base)
	local total = math.ceil(upto)
	for i = from, total do
		local ring = rings[(i - 1) % KEEP + 1]
		local steps = SEG
		if i > upto then steps = floor((upto - i + 1) * SEG + 0.5) end
		local first = floor(phase * SEG + 0.5)
		local rows = ring.rows
		local along = ring.r * 2 * pi / 6.2 -- cloth keeps its scale on a thin arm and a wide chest
		local out = (base or 0) * 0.075
		local function P(r, s)
			local j = (first + s) % SEG
			local p = rows[r][j]
			local d = p - ring.c
			d = d - ring.n * d:Dot(ring.n)
			d:Normalize()
			local cr, cg, cb = Shade(ring, i, j, r, total, soak, spot)
			-- the end is not cut off square
			local e = 0
			if i == total and s == steps and steps < SEG then e = 0.12 * (r - 2) end
			fn(p + d * out, (d + ring.n * ((r - 2) * 0.35)):GetNormalized(), (s + e) / SEG * along + i * 0.37, (r - 1) / 2, cr, cg, cb, ring.n:Cross(d))
		end
		for s = 0, steps - 1 do
			for r = 1, 2 do
				P(r, s) P(r + 1, s) P(r + 1, s + 1)
				P(r, s) P(r + 1, s + 1) P(r, s + 1)
			end
		end
	end
end

-- the finished ones: built once for everybody with that body
local function Solid(m, name, turns, seed)
	local rings = m.zones[name]
	if not rings then return end
	local band = ZONES[name].band
	seed = seed % (band and 8 or 4)
	local key = name .. turns .. "/" .. seed
	local s = m.solid[key]
	if s == nil then
		local tris = {}
		Emit(rings, 1, turns, band and seed / 8 or 0, band and 0 or math.Clamp((turns - 1.6) / 5, 0, 0.9), Rnd(seed, #name * 3), function(p, n, u, v, r, g, b, t)
			tris[#tris + 1] = { pos = p, normal = n, u = u, v = v, color = Color(r, g, b), userdata = { t.x, t.y, t.z, 1 } }
		end)
		s = Mesh(band and W.Rubber or W.Mat)
		s:BuildFromTriangles(tris)
		m.solid[key] = s
	end
	return s
end

---------------------------------------------------------------------------
-- drawing
---------------------------------------------------------------------------
local SIDES = { { BOX_FRONT, Vector(1, 0, 0) }, { BOX_BACK, Vector(-1, 0, 0) }, { BOX_RIGHT, Vector(0, 1, 0) }, { BOX_LEFT, Vector(0, -1, 0) }, { BOX_TOP, Vector(0, 0, 1) }, { BOX_BOTTOM, Vector(0, 0, -1) } }
function W.Light(pos, k)
	render.SuppressEngineLighting(true)
	local amb = render.GetAmbientLightColor() * 0.25
	for _, s in ipairs(SIDES) do
		local l = render.ComputeLighting(pos + s[2] * 2, s[2])
		render.SetModelLighting(s[1], min(l.x * (k or 1) + amb.x, 1.6), min(l.y * (k or 1) + amb.y, 1.6), min(l.z * (k or 1) + amb.z, 1.6))
	end
end
function W.LightOff() render.SuppressEngineLighting(false) end

local function Bone(ent, name)
	local b = ent:LookupBone(B .. name)
	if not b then return end
	if ent:GetManipulateBoneScale(b).x < 0.5 then return end
	local m = ent:GetBoneMatrix(b)
	if not m or m:GetScale().x < 0.3 then return end
	return m
end
W.Bone = Bone

local function Lost(ent, bone)
	local org = ent.organism
	local limbs = hg.amputatedlimbs2
	if not org or not limbs then return false end
	local id = ent:LookupBone(B .. bone)
	for _ = 1, 3 do
		if not id or id < 0 then return false end
		local limb = limbs[ent:GetBoneName(id)]
		if limb and org[limb .. "amputated"] then return true end
		id = ent:GetBoneParent(id)
	end
	return false
end

-- not on your own head while you look out of it
local function Inside(ent, pos, near)
	local lp = LocalPlayer()
	if ent ~= lp and (not hg.RagdollOwner or hg.RagdollOwner(ent) ~= lp) then return false end
	near = near or 14
	return EyePos():DistToSqr(pos) < near * near
end

-- the middle of a zone as it is drawn: pos, axis, radius, matrix, rings
function W.Where(ent, name)
	local z = ZONES[name]
	local m = z and Bone(ent, z.bone)
	local rings = m and W.Rings(ent, name)
	if not rings then return end
	local r = rings[1]
	return m * r.c, (m * (r.c + rings.axis) - m * r.c):GetNormalized(), r.r, m, rings
end

-- a point on the cloth's edge: where the strip leaves it. turns laid, phase
function W.EndAt(m, rings, turns, phase)
	local i = max(math.ceil(turns), 1)
	local ring = rings[(i - 1) % KEEP + 1]
	local at = ((phase + turns) % 1) * SEG
	local j = floor(at) % SEG
	return m * LerpVector(at - floor(at), ring.rows[2][j], ring.rows[2][j + 1]), ring
end

-- which way round (0..1) a point in the world is
function W.PhaseOf(m, rings, pos)
	local ring = rings[1]
	local inv = m:GetInverse()
	if not inv then return 0 end
	local d = inv * pos - ring.c
	return (math.atan2(d:Dot(ring.v), d:Dot(ring.u)) / (2 * pi)) % 1
end

local function Vertex(p, n, u, v, r, g, b, t)
	mesh.Position(p)
	mesh.Normal(n)
	mesh.TexCoord(0, u, v)
	mesh.Color(r, g, b, 255)
	mesh.UserData(t.x, t.y, t.z, 1)
	mesh.AdvanceVertex()
end

-- where a band ends it is tucked under itself: the end that was cut stands off
local knot
function W.Knot(m, rings, turns, phase)
	if not IsValid(knot) then
		knot = ClientsideModel("models/fractured/tourniquet_knot.mdl", RENDERGROUP_OTHER)
		if not IsValid(knot) then return end
		knot:SetNoDraw(true)
	end
	local at, ring = W.EndAt(m, rings, turns, phase)
	local c = m * ring.c
	local n = (m * (ring.c + ring.n) - c):GetNormalized()
	local d = at - c
	d = (d - n * d:Dot(n)):GetNormalized()
	knot:SetModelScale(math.Clamp(ring.r / 2.6, 0.7, 1.15))
	knot:SetPos(at)
	knot:SetRenderOrigin(at - d * 0.12)
	knot:SetRenderAngles(d:AngleEx(-n))
	knot:SetupBones()
	knot:DrawModel()
end

-- one that is being put on
function W.Part(ent, name, turns, phase, soak, base)
	local at, _, _, m, rings = W.Where(ent, name)
	if not m or turns <= 0.03 or Lost(ent, ZONES[name].bone) then return end
	-- (an arm held up to the face would fill the view with rubber)
	if ZONES[name].band and Inside(ent, at, 11) then return end
	local steps = 0
	for i = 1, math.ceil(turns) do steps = steps + (i > turns and floor((turns - i + 1) * SEG + 0.5) or SEG) end
	if steps < 1 then return end
	W.Light(m * rings[1].c)
	render.SetMaterial(ZONES[name].band and W.Rubber or W.Mat)
	cam.PushModelMatrix(m)
	mesh.Begin(MATERIAL_TRIANGLES, steps * 4)
	Emit(rings, 1, turns, phase, soak, (phase + 0.06) % 1, Vertex, base)
	mesh.End()
	cam.PopModelMatrix()
	W.LightOff()
end

function W.Draw(ent, ply)
	if not on:GetBool() then return true end
	local limbs = ent.bandaged_limbs
	if W.test and (ent == LocalPlayer() or hg.RagdollOwner and hg.RagdollOwner(ent) == LocalPlayer()) then limbs = W.test end
	if not limbs or next(limbs) == nil then return true end
	local Dress = hg.Dress
	if not Dress then return false end
	local _, model = W.Rings(ent, "chest")
	if not model then return false end -- (a model that can't be read: the old bodygroups)
	if EyePos():DistToSqr(ent:GetPos()) > 2600 * 2600 then return true end
	local id = IsValid(ply) and ply:EntIndex() or ent:EntIndex()
	-- two wounds on one limb are one dressing
	local seen = {}
	for key, much in pairs(limbs) do
		local zone = ZONES[key] and key or Dress.ZoneOfBone(key)
		if zone then seen[zone] = max(seen[zone] or 0, isnumber(much) and much or 3) end
	end
	for zone, turns in pairs(seen) do
		local z = ZONES[zone]
		local m = Bone(ent, z.bone)
		if m and not Lost(ent, z.bone) and not ((zone == "head" or zone == "neck") and Inside(ent, m:GetTranslation())) then
			local s = Solid(model, zone, math.Clamp(floor(turns), 2, KEEP), id)
			if s then
				W.Light(m * model.zones[zone][1].c)
				render.SetMaterial(W.Mat)
				cam.PushModelMatrix(m)
				s:Draw()
				cam.PopModelMatrix()
				W.LightOff()
			end
		end
	end
	return true
end

-- the tourniquets on one body (hg.RenderTourniquets calls this). list: { where, angle, bone,
-- which artery }. true: nothing else to draw
W.TqTurns = 4
function W.Bands(ent, ply)
	local Dress = hg.Dress
	if not Dress or not Dress.TqZone or not on:GetBool() then return false end
	Dress.DrawBand(ent)
	local list = ent.tourniquets
	if (not list or next(list) == nil) and IsValid(ply) and (ent == ply or ply:GetNWEntity("FakeRagdoll") == ent) then list = ply.tourniquets end
	if W.testTq and (ent == LocalPlayer() or hg.RagdollOwner and hg.RagdollOwner(ent) == LocalPlayer()) then list = W.testTq end
	if not list or next(list) == nil then return true end
	local _, model = W.Rings(ent, "chest")
	if not model then return false end
	if EyePos():DistToSqr(ent:GetPos()) > 2600 * 2600 then return true end
	for _, t in ipairs(list) do
		local bone = isnumber(t[3]) and ent:GetBoneName(t[3]) or t[3]
		local zone = Dress.TqZone(bone, t[4])
		local z = zone and ZONES[zone]
		local m = z and Bone(ent, z.bone)
		if m and not Lost(ent, z.bone) and not (zone == "tq_neck" and Inside(ent, m:GetTranslation())) and not (model.zones[zone] and Inside(ent, m * model.zones[zone][1].c, 11)) then
			-- the way round it was put on, for whoever saw that
			local ph = IsValid(ply) and ply.hgTqPhase and ply.hgTqPhase[zone] or (#zone * 3 + (IsValid(ply) and ply:EntIndex() or 0)) % 8
			local s = Solid(model, zone, W.TqTurns, ph)
			if s then
				W.Light(m * model.zones[zone][1].c)
				render.SetMaterial(W.Rubber)
				cam.PushModelMatrix(m)
				s:Draw()
				cam.PopModelMatrix()
				W.LightOff()
				W.Knot(m, model.zones[zone], W.TqTurns, ph / 8)
			end
		end
	end
	return true
end

concommand.Add("tourniquet_wrap_test", function(_, _, args)
	if args[1] == "clear" then W.testTq = nil return end
	W.testTq = {}
	for _, b in ipairs({ "Neck1", "L_UpperArm", "L_Forearm", "R_UpperArm", "R_Forearm", "L_Thigh", "L_Calf", "R_Thigh", "R_Calf" }) do
		if not args[1] or string.lower(b):find(string.lower(args[1]), 1, true) then W.testTq[#W.testTq + 1] = { vector_origin, angle_zero, B .. b, "" } end
	end
end)

-- everything on one body (hg.RenderBandages calls this). true: nothing else to draw
function W.Render(ent, ply)
	if not hg.Dress then return false end
	hg.Dress.DrawOn(ent)
	if not W.Draw(ent, ply) then return false end
	if IsValid(ent.bandagesModel) then ent.bandagesModel:Remove() ent.bandagesModel = nil end
	return true
end

-- the bone the old bandage model has a piece for
local OLD = {}
for name, z in pairs(ZONES) do OLD[name] = B .. z.bone end
function W.OldBone(key) return OLD[key] or key end

-- a flat strip of the same cloth between two points. side: the way its width goes
function W.Strip(a, b, side, wide, slack, light, mat)
	local mid = (a + b) / 2
	W.Light(mid, light)
	render.SetMaterial(mat or W.Mat)
	local len = a:Distance(b)
	if len < 0.2 then W.LightOff() return end
	local dir = (b - a) / len
	side = side - dir * side:Dot(dir)
	if side:LengthSqr() < 0.001 then side = dir:Angle():Right() end
	side:Normalize()
	local n = side:Cross(dir)
	local steps = 6
	mesh.Begin(MATERIAL_TRIANGLES, steps * 4)
	local function P(i, s, back)
		local k = i / steps
		local p = a + dir * (len * k) - Vector(0, 0, (slack or 0) * sin(k * pi)) + side * (s * wide / 2 * (1 - 0.12 * sin(k * pi)))
		Vertex(p, back and -n or n, k * len / 6.2, (s + 1) / 2, 232, 227, 216, dir)
	end
	for i = 0, steps - 1 do
		P(i, -1) P(i, 1) P(i + 1, 1)
		P(i, -1) P(i + 1, 1) P(i + 1, -1)
		P(i, -1, true) P(i + 1, 1, true) P(i, 1, true)
		P(i, -1, true) P(i + 1, -1, true) P(i + 1, 1, true)
	end
	mesh.End()
	W.LightOff()
end

concommand.Add("bandage_wrap_test", function(_, _, args)
	local a = string.lower(args[1] or "all")
	if a == "clear" then W.test = nil return end
	if a ~= "all" and not ZONES[a] then print("bandage_wrap_test <all|clear|" .. table.concat(table.GetKeys(ZONES), "|") .. "> [turns]") return end
	local turns = tonumber(args[2]) or 4
	W.test = W.test or {}
	for name in pairs(ZONES) do if a == "all" or a == name then W.test[name] = turns end end
end)