-- Bandages on the body, wound round the shape of the body that wears them.
--
-- Every player model has its own arms and chest, so nothing here has a fixed size: the
-- first time a model is bandaged its own mesh is read (util.GetModelMeshes), and every turn
-- of cloth is stretched over the cut through it, the way real cloth spans the hollows.
-- One turn of the hand is one turn of cloth here, so a dressing can also be shown half done
-- (sh_dress.lua) and the finished one is the same one.
--
-- bandaged_limbs (networked): place -> turns (and in sixteenths the side that bleeds), or a bone
-- name -> true (old saves). A place is a zone, a spot on it and a way to wind: "lfore@6".
-- Zones, spots and ways: sh_dress.lua. Called from hg.RenderBandages for players, ragdolls and corpses.
-- Settings: hg_bandage_wraps 0/1 (client).
-- Test: bandage_wrap_test <zone|all|mummy|clear> [turns] (client, draws on you only).

hg = hg or {}
hg.Wraps = hg.Wraps or {}
local W = hg.Wraps

local on = CreateClientConVar("hg_bandage_wraps", "1", true, false, "Draw bandages on bodies", 0, 1)

local pi, sin, cos, max, min, abs, floor = math.pi, math.sin, math.cos, math.max, math.min, math.abs, math.floor
local B = "ValveBiped.Bip01_"
local SEG = 36 -- pieces of one turn
local WIDE = 5 -- points across the cloth
local KEEP = 7
local function Ease(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end

W.Mat = Material("models/fractured/gauze")
W.Rubber = Material("models/fractured/rubber_band")
W.Tape = Material("models/fractured/cloth_tape")
W.Blood = { Material("models/fractured/gauze_blood"), Material("models/fractured/gauze_blood2") }

---------------------------------------------------------------------------
-- where the turns lie. from / to: along the bone, as a part of its length (len: units
-- instead), wide: of the cloth, tilt: how far the turns cross each other
-- bones: whose skin counts
---------------------------------------------------------------------------
local ARM = { from = 0.34, to = 0.62, wide = 2.1, tilt = 9, r = 1.9 }
local function Of(t, o) local n = table.Copy(t) for k, v in pairs(o) do n[k] = v end return n end
local ZONES = {
	head = { bone = "Head1", bones = { "Head1" }, len = 1, eyes = true, from = 1.5, to = 2.1, wide = 1.9, tilt = 7, r = 3.6 },
	neck = { bone = "Neck1", bones = { "Neck1" }, child = "Head1", from = 0.3, to = 0.62, wide = 1.6, tilt = 5, r = 2.6 },
	chest = { bone = "Spine2", bones = { "Spine1", "Spine2", "Spine4", "L_Clavicle", "R_Clavicle", "Neck1" }, len = 1, from = 1.2, to = 4.6, wide = 2.7, tilt = 5, r = 6.5, over = true },
	belly = { bone = "Spine1", bones = { "Pelvis", "Spine", "Spine1", "Spine2" }, len = 1, from = -3.4, to = 0.8, wide = 2.8, tilt = 4, r = 6 },
}
for _, s in ipairs({ "L", "R" }) do
	local k = s == "L" and "l" or "r"
	ZONES[k .. "upper"] = Of(ARM, { bone = s .. "_UpperArm", bones = { s .. "_UpperArm", s .. "_Bicep", s .. "_Elbow", s .. "_Shoulder" }, child = s .. "_Forearm", from = 0.44, to = 0.72, r = 2.1, round = 0.7 })
	ZONES[k .. "fore"] = Of(ARM, { bone = s .. "_Forearm", bones = { s .. "_Forearm", s .. "_Ulna", s .. "_Wrist", s .. "_Elbow" }, child = s .. "_Hand", from = 0.26, to = 0.56 })
	ZONES[k .. "wrist"] = Of(ARM, { bone = s .. "_Forearm", bones = { s .. "_Forearm", s .. "_Ulna", s .. "_Wrist" }, child = s .. "_Hand", from = 0.74, to = 0.92, wide = 1.7, tilt = 7, r = 1.3 })
	ZONES[k .. "hand"] = { bone = s .. "_Hand", bones = { s .. "_Hand", s .. "_Finger1", s .. "_Finger2", s .. "_Finger3", s .. "_Finger4" }, len = 1, from = 1.7, to = 3, wide = 1.6, tilt = 14, r = 1.5 }
	ZONES[k .. "thigh"] = Of(ARM, { bone = s .. "_Thigh", bones = { s .. "_Thigh" }, child = s .. "_Calf", from = 0.46, to = 0.66, wide = 2.9, tilt = 7, r = 3.2 })
	ZONES[k .. "calf"] = Of(ARM, { bone = s .. "_Calf", bones = { s .. "_Calf" }, child = s .. "_Foot", from = 0.28, to = 0.52, wide = 2.6, tilt = 7, r = 2.4 })
	ZONES[k .. "ankle"] = Of(ARM, { bone = s .. "_Calf", bones = { s .. "_Calf", s .. "_Foot" }, child = s .. "_Foot", from = 0.8, to = 0.94, wide = 1.7, tilt = 10, r = 2, foot = s .. "_Foot" })
	-- the rubber band of a tourniquet: every turn over the last, high above what bleeds
	local T = { wide = 1.2, tilt = 1.6, band = true }
	ZONES["tq_" .. k .. "upper"] = Of(ZONES[k .. "upper"], Of(T, { from = 0.27, to = 0.3 }))
	ZONES["tq_" .. k .. "fore"] = Of(ZONES[k .. "upper"], Of(T, { from = 0.67, to = 0.7 }))
	ZONES["tq_" .. k .. "thigh"] = Of(ZONES[k .. "thigh"], Of(T, { from = 0.3, to = 0.325, wide = 1.4 }))
	ZONES["tq_" .. k .. "calf"] = Of(ZONES[k .. "thigh"], Of(T, { from = 0.8, to = 0.825, wide = 1.4 }))
	-- only the hand or the foot: a bit above the end that is left
	ZONES["tq_" .. k .. "wrist"] = Of(ZONES[k .. "fore"], Of(T, { from = 0.66, to = 0.69, r = 1.5 }))
	ZONES["tq_" .. k .. "ankle"] = Of(ZONES[k .. "calf"], Of(T, { from = 0.68, to = 0.7, r = 2.1 }))
end
ZONES.tq_neck = Of(ZONES.neck, { from = 0.4, to = 0.46, wide = 1.1, tilt = 1.5, band = true })
W.Zones = ZONES
local PLAIN = table.GetKeys(ZONES)

-- the spots of the parts that are not a limb. what: who goes where in Zone()
local SPOT = {
	head = { [0] = {}, { what = "eye", s = -1 }, { what = "eye", s = 1 }, { what = "jaw" }, { from = 2.5, to = 3.3, wide = 1.7, what = "crown" } },
	chest = { [0] = { from = 0, to = 2.8, over = false }, { from = 2.4, to = 5.2 }, { what = "shoulder", s = 1, over = false }, { what = "shoulder", s = -1, over = false } },
	belly = { [0] = { bone = "Pelvis", bones = { "Pelvis", "Spine" }, child = "Spine", from = -1.2, to = 1.8, wide = 2.6, r = 6.5 },
		{ from = -5.4, to = -2.8 }, { from = -2.8, to = 0.2 }, { from = 0.4, to = 3 } },
}
for _, s in ipairs({ "L", "R" }) do
	SPOT[s:lower() .. "ankle"] = { [0] = {}, { bone = s .. "_Foot", bones = { s .. "_Foot", s .. "_Toe0" }, child = s .. "_Toe0", from = 0.3, to = 0.72, wide = 1.7, tilt = 8, r = 1.9, foot = false } }
end
-- the ways: as it comes, crossed over and over, a spiral that runs up the limb, a tight thick pad
local WAY = { [0] = { 1, 1, 1 }, { 1.05, 2, 0.92 }, { 1.6, 0.9, 1 }, { 0.5, 0.5, 1.1 } }

-- made when somebody asks for it
setmetatable(ZONES, { __index = function(_, key)
	local D = hg.Dress
	if not D or not D.Split or not isstring(key) then return end
	local name, spot, way = D.Split(key)
	local base = spot and rawget(ZONES, name)
	if not base then return end
	local z = Of(base, SPOT[name] and SPOT[name][spot] or {})
	local S = D.Spots[name]
	local mid, half = (z.from + z.to) / 2, (z.to - z.from) / 2
	if S and S.from then mid = S.from + (S.to - S.from) * spot / max(S.n - 1, 1) end
	local W = WAY[way] or WAY[0]
	-- (a pad for a wide chest is not half as high)
	half = half * W[1]
	z.from, z.to, z.tilt, z.wide = mid - half, mid + half, z.tilt * W[2], z.wide * W[3]
	z.way, z.spot, z.seed, z.base = way, spot, spot * 13 + way * 31, name
	-- two that lie over each other never lie in the same place
	z.lift = spot % 4 * 0.0875 + (name == "belly" and 0.04 or 0)
	rawset(ZONES, key, z)
	return z
end })

---------------------------------------------------------------------------
-- the body of a model: the skin of every bone we need, in the space of the model
---------------------------------------------------------------------------
local models = {} -- mdl -> { zones = { name = { rings } }, eyes = x }
local needed = {}
for _, z in pairs(ZONES) do
	needed[B .. z.bone] = true
	for _, b in ipairs(z.bones) do needed[B .. b] = true end
end
for _, b in ipairs({ "Pelvis", "Spine", "L_Foot", "R_Foot", "L_Toe0", "R_Toe0" }) do needed[B .. b] = true end

-- measuring a body takes 50 to 150 ms in one piece: it is done in small slices between the
-- frames (see "the measuring" below)
local sliceEnd
local function Breathe() if sliceEnd and SysTime() > sliceEnd then coroutine.yield() end end

local function ReadModel(ent, mdl)
	local meshes, bind
	if hg.ModelMeshes then meshes, bind = hg.ModelMeshes(mdl) else meshes, bind = util.GetModelMeshes(mdl) end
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
			if i % 96 == 1 then Breathe() end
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

-- the skin laid out for one turn: how far along n every corner is, and where across
local function Lay(skin, c, n, u, v)
	local h, x, y = {}, {}, {}
	local cx, cy, cz = c.x, c.y, c.z
	local nx, ny, nz, ux, uy, uz, vx, vy, vz = n.x, n.y, n.z, u.x, u.y, u.z, v.x, v.y, v.z
	for i = 1, #skin do
		local p = skin[i]
		local px, py, pz = p.x - cx, p.y - cy, p.z - cz
		h[i] = px * nx + py * ny + pz * nz
		x[i] = px * ux + py * uy + pz * uz
		y[i] = px * vx + py * vy + pz * vz
	end
	return h, x, y
end

-- how far it is from the middle to the skin, all round, in the plane at `off` along n.
-- slab: whatever sticks out that close to the plane counts too (cloth never goes under skin)
local function Cut(h, x, y, off, slab, fallback)
	-- where the plane goes through the triangles
	local pts = {}
	for i = 1, #h, 3 do
		local a, b, d = i, i + 1, i + 2
		local ha, hb, hd = h[a] - off, h[b] - off, h[d] - off
		if (ha > 0) ~= (hb > 0) then local k = ha / (ha - hb) pts[#pts + 1] = { x[a] + (x[b] - x[a]) * k, y[a] + (y[b] - y[a]) * k } end
		if (hb > 0) ~= (hd > 0) then local k = hb / (hb - hd) pts[#pts + 1] = { x[b] + (x[d] - x[b]) * k, y[b] + (y[d] - y[b]) * k } end
		if (hd > 0) ~= (ha > 0) then local k = hd / (hd - ha) pts[#pts + 1] = { x[d] + (x[a] - x[d]) * k, y[d] + (y[a] - y[d]) * k } end
		if slab then
			if abs(ha) < slab then pts[#pts + 1] = { x[a], y[a] } end
			if abs(hb) < slab then pts[#pts + 1] = { x[b], y[b] } end
			if abs(hd) < slab then pts[#pts + 1] = { x[d], y[d] } end
		end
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
-- round: a sleeve that twists round the arm needs room all the way round (0..1)
local function Turn(skin, c, n, wide, layer, fallback, seed, band, round, more)
	local u = n:Cross(abs(n.y) < 0.9 and Vector(0, 1, 0) or Vector(0, 0, 1))
	u = n:Cross(u) -- (any side of it, but always the same one)
	u:Normalize()
	local v = n:Cross(u)
	-- the middle of the limb there
	local h, x, y = Lay(skin, c, n, u, v)
	local _, mx, my = Cut(h, x, y, 0, nil, fallback)
	for i = 1, #h do x[i], y[i] = x[i] - mx, y[i] - my end
	c = c + u * mx + v * my
	local half = wide / 2
	local lift = (band and 0.02 + layer * 0.095 or 0.12 + layer * 0.07) + (more or 0)
	local ring = { c = c, n = n, u = u, v = v, rows = {} }
	local rows = band and 3 or WIDE
	local mi = (rows + 1) / 2
	local slab = not band and half / (rows - 1) * 1.1 + 0.05 or nil
	local mid
	local function Row(r)
		Breathe()
		local k = (r - mi) / (mi - 1)
		local off = k * half
		local edge = abs(k) == 1
		local rad = Cut(h, x, y, off * (band and 0.92 or 0.97), slab, fallback)
		local row, raw = {}, {}
		local top = 0
		for j = 0, SEG - 1 do top = max(top, rad[j]) end
		for j = 0, SEG do
			-- pulled evenly: a little of its neighbours
			local rr = max(rad[j], (rad[(j - 1) % SEG] + rad[(j + 1) % SEG]) / 2)
			-- (the edges of a strip can not go far from its middle)
			if round then rr = Lerp(round, rr, top) + 0.12 end
			if mid then rr = math.Clamp(rr, mid[j] * 0.8, mid[j] * 1.24 + 0.25) end
			raw[j] = rr
			if band then rr = rr * 0.93 end -- (it cuts in)
			local a = j / SEG * 2 * pi
			local d = u * cos(a) + v * sin(a)
			local wave = edge and (Rnd(seed + r, j % SEG) - 0.5) * (band and 0.03 or 0.07) or 0
			-- creased a little where it was pulled round
			local crease = not band and 0.035 * (Rnd(seed + 11 + floor(r / 2), floor((j % SEG) / 2)) - 0.5) or 0
			row[j] = c + d * (rr + lift + crease - (edge and (band and 0.02 or 0.035) or 0)) + n * (off + wave)
		end
		ring.rows[r] = row
		return raw
	end
	mid = Row(mi)
	for r = 1, rows do if r ~= mi then Row(r) end end
	ring.mid = ring.rows[mi]
	ring.r = 0
	for j = 0, SEG - 1 do ring.r = ring.r + ring.mid[j]:Distance(c) / SEG end
	return ring
end

local function Zone(m, name)
	local z = ZONES[name]
	local inv = m.inv[B .. z.bone]
	if not inv then return end
	-- the skin, seen from the bone it is drawn on
	local skin, mine = {}, {}
	for _, b in ipairs(z.bones) do mine[B .. b] = true end
	for i, t in ipairs(m.tris) do
		if i % 200 == 0 then Breathe() end
		if (mine[t[4]] and 1 or 0) + (mine[t[5]] and 1 or 0) + (mine[t[6]] and 1 or 0) >= 2 then
			local k = #skin
			skin[k + 1], skin[k + 2], skin[k + 3] = inv * t[1], inv * t[2], inv * t[3]
		end
	end
	if #skin < 12 then return end
	local len = z.len
	local axis = Vector(1, 0, 0)
	if not len or z.child then
		local child = m.rest[B .. z.child]
		if not child then return end
		local to = inv * child:GetTranslation()
		len = len or to:Length()
		axis = to:GetNormalized()
	end
	local from, to = z.from * len, z.to * len
	if z.eyes then from, to = m.eyes.x + z.from, m.eyes.x + z.to end
	local side = axis:Cross(abs(axis.z) < 0.9 and Vector(0, 0, 1) or Vector(0, 1, 0))
	side:Normalize()
	local other = axis:Cross(side)

	local rings = {}
	for i = 1, KEEP do
		-- up the limb, each turn over a part of the last, and back down again
		local k = (i - 1) * (z.way == 2 and 0.34 or 0.4) % 2
		if k > 1 then k = 2 - k end
		local at = axis * (from + (to - from) * k)
		local t = math.rad(z.tilt * ((i % 2 == 0 or z.way == 2) and 1 or -1) * (0.7 + 0.5 * Rnd(i + (z.seed or 0), 3)))
		local n = axis * cos(t) + (i % 3 == 0 and side or other) * sin(t)
		local wide = z.wide * (0.94 + 0.12 * Rnd(i, 8))
		if z.eyes then
			-- round the forehead, lower at the back; now and then under the jaw and over the top
			local face = Vector(0, m.eyes.y, m.eyes.z)
			face:Normalize()
			if z.what == "eye" and i % 2 == 1 then
				-- down over one eye and up over the other temple
				at = axis * (m.eyes.x + 0.15 * (i - 3) / 2) + Vector(0, m.eyes.y, 1.3 * z.s)
				n = (axis + face * 0.16 - Vector(0, 0, 1) * (z.s * (0.5 + 0.05 * (i % 4)))):GetNormalized()
			elseif z.what == "jaw" and i % 3 ~= 2 then
				at = axis * (m.eyes.x - 0.2) - face * (0.35 + 0.25 * (i % 2))
				n = (face + axis * (i % 2 == 0 and 0.16 or -0.14) + Vector(0, 0, 1) * (0.06 * (i % 4 - 1.5))):GetNormalized()
			elseif z.what == "crown" then
				at = axis * (from + (to - from) * k)
				n = (axis + face * 0.3 + Vector(0, 0, 1) * ((i % 2 == 0 and 0.24 or -0.2) * (z.way == 3 and 0.4 or 1))):GetNormalized()
			elseif not z.what and (i == 4 or i == 6) then
				at = axis * (m.eyes.x - 0.2) - face * 0.6
				n = (face + axis * (i == 4 and 0.1 or -0.12)):GetNormalized()
			else
				at = axis * (from + (to - from) * k)
				n = (axis + face * (0.2 + 0.07 * (i % 2)) + axis:Cross(face) * (0.09 * (i % 2 == 0 and 1 or -1))):GetNormalized()
			end
		elseif z.what == "shoulder" and i % 3 ~= 2 then
			-- over the one that is hurt, and under the other arm
			at = axis * (4.4 + 0.5 * ((i % 3 == 0 and 1 or -1) * (z.way == 3 and 0.5 or 1)))
			n = (axis * 0.78 + Vector(0, 0, 1) * ((0.6 + 0.05 * (i % 2)) * z.s) + Vector(0, 1, 0) * (z.way == 1 and (i % 2 == 0 and 0.12 or -0.12) or 0)):GetNormalized()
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
		rings[i] = Turn(skin, at, n, wide, i, z.r, i * 7 + #name + (z.seed or 0), z.band, not z.band and z.round, z.lift)
	end
	rings.axis, rings.name, rings.band = axis, name, z.band
	rings.at = (from + to) / 2
	return rings
end

-- the measuring: one thing after another, a few ms of every frame
local jobs, asked, job = {}, {}, nil
local function Ask(key, fn, failed, now)
	if asked[key] then return end
	asked[key] = true
	table.insert(jobs, now and 1 or #jobs + 1, { key = key, fn = fn, failed = failed })
end
hook.Add("Think", "hg_wraps_measure", function()
	if not job and #jobs == 0 then return end
	local stop = SysTime() + 0.0025
	while SysTime() < stop do
		if not job then
			job = table.remove(jobs, 1)
			if not job then return end
			job.co = coroutine.create(job.fn)
		end
		sliceEnd = stop
		local ok, err = coroutine.resume(job.co)
		sliceEnd = nil
		if not ok then
			ErrorNoHalt("[wraps] " .. tostring(err) .. "\n")
			job.failed()
		end
		if not ok or coroutine.status(job.co) == "dead" then asked[job.key], job = nil, nil end
	end
end)

-- the turns on a part of a body, and the body itself. Without a name: only the body.
-- the third: true while it is still being measured
function W.Rings(ent, name)
	local mdl = ent:GetModel()
	if not mdl then return end
	local m = models[mdl]
	if m == nil then
		Ask(mdl, function()
			if not IsValid(ent) or ent:GetModel() ~= mdl then return end -- (asked again by whoever needs it)
			local new = ReadModel(ent, mdl) or false
			if new then new.solid, new.zones, new.part = {}, {}, {} end
			models[mdl] = new
		end, function() models[mdl] = false end)
		return nil, nil, true
	end
	if not m or not name then return nil, m end
	local rings = m.zones[name]
	if rings == nil then
		-- (measured when something is put there for the first time)
		Ask(mdl .. "|" .. name, function() m.zones[name] = ZONES[name] and Zone(m, name) or false end, function() m.zones[name] = false end)
		return nil, m, true
	end
	return rings or nil, m
end

-- somebody holds a bandage: the bodies around are looked at before it starts
timer.Create("hg_wraps_warm", 0.6, 0, function()
	local lp = LocalPlayer()
	if not on:GetBool() or not IsValid(lp) or not lp:Alive() then return end
	local wep = lp:GetActiveWeapon()
	local class = IsValid(wep) and wep:GetClass() or ""
	if not wep.IsTourniquet and not string.find(class, "bandage", 1, true) and not string.find(class, "medkit", 1, true) then return end
	local at = lp:GetPos()
	for _, p in ipairs(player.GetAll()) do
		local body = IsValid(p.FakeRagdoll) and p.FakeRagdoll or p
		if p:Alive() and not body:IsDormant() and body:GetPos():DistToSqr(at) < 300 * 300 then W.Rings(body) end
	end
end)

---------------------------------------------------------------------------
-- triangles. phase: where round the limb the first turn starts (0..1), upto: turns laid
---------------------------------------------------------------------------
-- a point of turn i, s steps after its start: where, and the way out from the limb
local function Point(rings, i, total, first, r, s, out)
	local ring = rings[(i - 1) % KEEP + 1]
	local j = (first + s) % SEG
	local p = ring.rows[r][j]
	local d = p - ring.c
	d = d - ring.n * d:Dot(ring.n)
	d:Normalize()
	-- one strip, not hoops: the end of a turn runs over into the next
	if i < total and s > SEG * 0.62 and not rings.band then
		local nx = rings[i % KEEP + 1]
		if nx.n:Dot(ring.n) > 0.86 then p = LerpVector(Ease((s / SEG - 0.62) / 0.38), p, nx.rows[r][j]) end
	end
	return p + d * out, d, ring
end

-- a corner, the way a Mesh takes it (never changed afterwards: several triangles share one)
local function Corner(p, n, u, v, t) return { pos = p, normal = n, u = u, v = v, userdata = { t.x, t.y, t.z, 1 } } end

-- how long the cloth of one turn is: it keeps its scale on a thin arm and a wide chest
local function Along(ring) return ring.r * 2 * pi / 6.2 end

-- the corners across the cloth, s steps into turn i. start: how much cloth came before it
local function Column(rings, i, total, first, s, out, start)
	local ring = rings[(i - 1) % KEEP + 1]
	local N = #ring.rows
	local u = start + s / SEG * Along(ring)
	local col = {}
	for r = 1, N do
		local p, d = Point(rings, i, total, first, r, s, out)
		local k = (r - 1) / (N - 1)
		col[r] = Corner(p, (d + ring.n * ((k * 2 - 1) * 0.3)):GetNormalized(), u, k, ring.n:Cross(d))
	end
	return col
end
local function Between(a, b, fn)
	for r = 1, #a - 1 do
		fn(a[r]) fn(a[r + 1]) fn(b[r + 1])
		fn(a[r]) fn(b[r + 1]) fn(b[r])
	end
end

local function Emit(rings, from, upto, phase, fn, base)
	local first = floor(phase * SEG + 0.5)
	local out = (base or 0) * 0.07
	local run = 0
	for i = from, upto do
		local last
		for s = 0, SEG do
			Breathe()
			local col = Column(rings, i, upto, first, s, out, run)
			if last then Between(last, col, fn) end
			last = col
		end
		run = run + Along(rings[(i - 1) % KEEP + 1])
	end
end

-- what came through: one picture over all the turns, so that it goes on from one to the next.
-- spot: where round the limb (0..1), size: units from its middle to its rim
local function Stain(rings, from, to, upto, phase, spot, size, fn, base)
	local total = math.ceil(upto)
	local first = floor(phase * SEG + 0.5)
	local out = (base or 0) * 0.07 + 0.012
	for i = max(from, 1), min(to, total) do
		local ring = rings[(i - 1) % KEEP + 1]
		local N = #ring.rows
		local per = ring.r * 2 * pi / SEG
		local reach = min(math.ceil(size / per) + 1, SEG / 2 - 1)
		local steps = i > upto and floor((upto - i + 1) * SEG + 0.5) or SEG
		local j0 = floor(spot * SEG + 0.5)
		for q = -reach, reach - 1 do
			Breathe()
			local s = (j0 + q - first) % SEG
			if s + 1 <= steps then
				for r = 1, N - 1 do
					local t, seen = {}, false
					for c = 0, 3 do
						local rr, ss = r + (c == 1 and 1 or c == 2 and 1 or 0), c >= 2 and 1 or 0
						local p, d = Point(rings, i, total, first, rr, s + ss, out)
						local u, v = (q + ss) * per / (2 * size) + 0.5, (p:Dot(rings.axis) - rings.at) / (2 * size) + 0.5
						if u > 0 and u < 1 and v > 0 and v < 1 then seen = true end
						t[c] = Corner(p, d, u, v, ring.n:Cross(d))
					end
					if seen then
						fn(t[0]) fn(t[1]) fn(t[2]) fn(t[0]) fn(t[2]) fn(t[3])
					end
				end
			end
		end
	end
end

-- two strips of tape over the end of it
local function Tape(rings, total, phase, fn, base, much)
	local ring = rings[(total - 1) % KEEP + 1]
	local N = #ring.rows
	local first = floor(phase * SEG + 0.5)
	local per = ring.r * 2 * pi / SEG
	local out = (base or 0) * 0.07 + 0.03
	local function At(jf, k)
		local j, rf = floor(jf), math.Clamp(k * (N - 1) + 1, 1, N - 0.001)
		local r = floor(rf)
		local a = LerpVector(jf - j, ring.rows[r][j % SEG], ring.rows[r][(j + 1) % SEG])
		local b = LerpVector(jf - j, ring.rows[r + 1][j % SEG], ring.rows[r + 1][(j + 1) % SEG])
		local p = LerpVector(rf - r, a, b)
		local d = p - ring.c
		d = d - ring.n * d:Dot(ring.n)
		d:Normalize()
		return p + d * out, d
	end
	for q = 1, 2 do
		if much >= q * 0.5 then
			local mid, long, lean = q == 1 and 0.3 or 0.7, 0.95 + 0.1 * q, q == 1 and 0.05 or -0.04
			for s = 0, 5 do
				local t = {}
				for c = 0, 3 do
					local x, y = (s + (c >= 2 and 1 or 0)) / 6, (c == 1 or c == 2) and 1 or 0
					local p, d = At(first + (x * 2 - 1) * long / per, mid + (y - 0.5) * 0.24 + lean * (x * 2 - 1))
					t[c] = Corner(p, d, x, y, ring.n:Cross(d))
				end
				fn(t[0]) fn(t[1]) fn(t[2]) fn(t[0]) fn(t[2]) fn(t[3])
			end
		end
	end
end
-- how big the stain is, and how much of it the last turns let through
local function Soaked(rings, soak) return math.Clamp(rings[1].r * 0.95, 0.95, 3) * (0.62 + 0.55 * soak), math.Clamp(0.5 + 0.5 * soak, 0, 0.95) end

local function Build(mat, fill)
	local tris, n = {}, 0
	fill(function(c) n = n + 1 tris[n] = c end)
	if n < 3 then return end
	local out = Mesh(mat)
	out:BuildFromTriangles(tris)
	return out
end

-- the finished ones: built once for everybody with that body, a bit in every frame. ph: which way
-- round it ends, in eighths. returns the cloth, and with a bandage what goes over it: { mesh,
-- material, how much }. nothing in it while it is being made
local function Solid(m, name, turns, ph, sp)
	local rings = m.zones[name]
	if not rings then return end
	local band = ZONES[name].band
	-- (a tourniquet has no stain: no sp)
	ph, sp = floor(ph or 0) % 8, floor(sp or 0) % 8
	local key = name .. turns .. "/" .. ph .. "/" .. sp
	local s = m.solid[key]
	if s then s.used = RealTime() return s end
	s = { false, {}, used = RealTime() }
	m.solid[key] = s
	Ask(tostring(m) .. key, function()
		local cloth = Build(band and W.Rubber or W.Mat, function(fn) Emit(rings, 1, turns, ph / 8, fn) end)
		if not band then
			local soak = math.Clamp((turns - 1) / 5, 0.2, 1)
			local size, top = Soaked(rings, soak)
			local mat, spot = W.Blood[1 + sp % 2], sp / 8
			local function Over(mat, much, fill)
				Breathe()
				local out = Build(mat, fill)
				if out then s[2][#s[2] + 1] = { out, mat, much } end
			end
			Over(mat, 1, function(fn) Stain(rings, 1, turns - 1, turns, ph / 8, spot, size, fn) end)
			Over(mat, top, function(fn) Stain(rings, turns, turns, turns, ph / 8, spot, size, fn) end)
			Over(W.Tape, nil, function(fn) Tape(rings, turns, ph / 8, fn, 0, 1) end)
		end
		s[1] = cloth
	end, function() end, true)
	return s
end

-- a wound's side (sh_dress.lua, 1 to 8) as the eighth of the turn it is on
function W.SideOf(rings, side)
	local ring, a = rings[1], (side - 1) / 4 * pi
	local d = Vector(0, cos(a), sin(a))
	-- the pelvis: its y points up, z to the front and x to the left
	if abs(ring.u:Cross(ring.v).y) > 0.7 then d = Vector(sin(a), 0, cos(a)) end
	return floor((math.atan2(d:Dot(ring.v), d:Dot(ring.u)) / (2 * pi) % 1) * 8 + 0.5) % 8
end

-- turns: as many as the finished one will have; phase, spot: 0..1
function W.Ahead(ent, name, turns, phase, spot)
	local rings, m = W.Rings(ent, name)
	if rings then Solid(m, name, math.Clamp(floor(turns), 2, KEEP), phase * 8, spot and spot * 8) end
end

---------------------------------------------------------------------------
-- drawing
---------------------------------------------------------------------------
local SIDES = { { BOX_FRONT, Vector(1, 0, 0) }, { BOX_BACK, Vector(-1, 0, 0) }, { BOX_RIGHT, Vector(0, 1, 0) }, { BOX_LEFT, Vector(0, -1, 0) }, { BOX_TOP, Vector(0, 0, 1) }, { BOX_BOTTOM, Vector(0, 0, -1) } }
-- keep: a table of the caller's, the light is only looked at every now and then
function W.Light(pos, k, cap, keep)
	cap, k = cap or 1.6, k or 1
	render.SuppressEngineLighting(true)
	local now = RealTime()
	local l = keep or {}
	if not l.till or l.till < now or l.pos:DistToSqr(pos) > 25 then
		l.till, l.pos = now + 0.07, pos
		local amb = render.GetAmbientLightColor() * 0.25
		for i, s in ipairs(SIDES) do
			local c = render.ComputeLighting(pos + s[2] * 2, s[2])
			l[i] = { min(c.x * k + amb.x, cap), min(c.y * k + amb.y, cap), min(c.z * k + amb.z, cap) }
		end
	end
	for i, s in ipairs(SIDES) do local c = l[i] render.SetModelLighting(s[1], c[1], c[2], c[3]) end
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
		if hg.BoneLost(org, ent:GetBoneName(id)) then return true end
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
	if not m then return end
	local rings = W.Rings(ent, name)
	if not rings then
		-- (not measured yet: about there. No matrix, so that nobody draws on it)
		local child = z.child and ent:LookupBone(B .. z.child)
		local len = z.len or child and ent:BoneLength(child) or 10
		local at = m:GetTranslation()
		local axis = m:GetForward()
		return at + axis * ((z.from + z.to) / 2 * len), axis, z.r
	end
	local r = rings[1]
	return m * r.c, (m * (r.c + rings.axis) - m * r.c):GetNormalized(), r.r, m, rings
end

-- a point on the cloth's edge: where the strip leaves it. turns laid, phase
function W.EndAt(m, rings, turns, phase)
	local i = max(math.ceil(turns), 1)
	local ring = rings[(i - 1) % KEEP + 1]
	local at = ((phase + turns) % 1) * SEG
	local j = floor(at) % SEG
	return m * LerpVector(at - floor(at), ring.mid[j], ring.mid[j + 1]), ring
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

-- one that is being put on. The turns that lie are kept as they are, only the last steps of the
-- one that is being laid are new in a frame. tape: 0..1, the strips over its end
local PIECE = 6 -- steps
local function Put(c)
	local t = c.userdata
	mesh.Position(c.pos)
	mesh.Normal(c.normal)
	mesh.TexCoord(0, c.u, c.v)
	mesh.Color(255, 255, 255, 255)
	mesh.UserData(t[1], t[2], t[3], 1)
	mesh.AdvanceVertex()
end
local trash = {}
local function Throw(o) if o then trash[#trash + 1] = o end end

local function Laying(m, rings, name, first, base, spot, soak)
	local key = name .. "/" .. first .. "/" .. base .. "/" .. floor(spot * 8 + 0.5) .. "/" .. floor(soak * 20 + 0.5)
	local c = m.part[key]
	if not c then
		c = { done = {}, live = {}, start = {}, stain = {}, tape = {}, light = {} }
		local run = 0
		for i = 1, 8 do c.start[i] = run run = run + Along(rings[(i - 1) % KEEP + 1]) end
		m.part[key] = c
	end
	c.used = RealTime()
	return c
end
timer.Create("hg_wraps_parts", 10, 0, function()
	for i = 1, #trash do if trash[i]:IsValid() then trash[i]:Destroy() end end
	trash = {}
	for _, m in pairs(models) do
		-- nobody has worn it for a while
		for key, s in pairs(m and m.solid or {}) do
			if s[1] and RealTime() - s.used > 90 then
				m.solid[key], s.dead = nil, true
				Throw(s[1])
				for _, o in ipairs(s[2]) do Throw(o[1]) end
				s[1], s[2] = false, {}
			end
		end
		for key, c in pairs(m and m.part or {}) do
			if RealTime() - c.used > 30 then
				m.part[key] = nil
				for _, o in pairs(c.done) do Throw(o) end
				for _, l in pairs(c.live) do for _, o in pairs(l.pieces) do Throw(o) end end
				for _, o in pairs(c.stain) do Throw(o[1]) end
				for _, o in pairs(c.tape) do Throw(o) end
			end
		end
	end
end)

function W.Part(ent, name, turns, phase, soak, base, tape, spot)
	local at, _, _, m, rings = W.Where(ent, name)
	if not m or turns <= 0.03 or Lost(ent, ZONES[name].bone) then return end
	-- (an arm held up to the face would fill the view with rubber)
	local band = ZONES[name].band
	if (band or name == "head") and Inside(ent, at, 11) then return end
	local far = EyePos():DistToSqr(at)
	if far > 2600 * 2600 then return end
	local _, model = W.Rings(ent)
	local first = floor(phase * SEG + 0.5)
	base, spot, turns = base or 0, spot or phase, min(turns, 8)
	local c = Laying(model, rings, name, first, base, spot, soak or 0)
	local total = math.ceil(turns)
	local steps = turns < total and floor((turns - total + 1) * SEG + 0.5) or SEG
	local out = base * 0.07
	local mat = band and W.Rubber or W.Mat

	W.Light(m * rings[1].c, not band and 0.8 or nil, not band and 1.12 or nil, c.light)
	render.SetMaterial(mat)
	cam.PushModelMatrix(m)
	for i = 1, total - 1 do
		local o = c.done[i]
		if o == nil then
			o = Build(mat, function(fn)
				local last
				for s = 0, SEG do
					local col = Column(rings, i, i + 1, first, s, out, c.start[i])
					if last then Between(last, col, fn) end
					last = col
				end
			end)
			c.done[i] = o
		end
		o:Draw()
	end
	if steps > 0 then
		local l = c.live[total]
		if not l then l = { cols = {}, pieces = {} } c.live[total] = l end
		for s = #l.cols, steps do l.cols[s + 1] = Column(rings, total, total, first, s, out, c.start[total]) end
		local whole = floor((steps - 1) / PIECE)
		for q = 1, whole do
			if not l.pieces[q] then
				l.pieces[q] = Build(mat, function(fn) for s = (q - 1) * PIECE + 1, q * PIECE do Between(l.cols[s], l.cols[s + 1], fn) end end)
			end
			l.pieces[q]:Draw()
		end
		local tip = l.cols[steps + 1]
		if steps < SEG then
			-- the end is not cut off square
			local cut, along = {}, Along(rings[(total - 1) % KEEP + 1])
			for r, o in ipairs(tip) do cut[r] = { pos = o.pos, normal = o.normal, u = o.u + 0.24 * (o.v - 0.5) / SEG * along, v = o.v, userdata = o.userdata } end
			tip = cut
		end
		mesh.Begin(MATERIAL_TRIANGLES, (steps - whole * PIECE) * (#tip - 1) * 2)
		for s = whole * PIECE + 1, steps do Between(l.cols[s], s == steps and tip or l.cols[s + 1], Put) end
		mesh.End()
	end
	if far < 1400 * 1400 then
		if not band and (soak or 0) > 0.03 then
			local size, top = Soaked(rings, soak)
			local mat = W.Blood[1 + floor(spot * 8 + 0.5) % 2]
			-- (built again only when another step of the cloth lies over it)
			local function Through(i, alpha)
				local upto = i == total and steps or SEG
				local id = i == total and total .. "/" .. steps or i .. "/"
				local o = c.stain[i]
				if not o or o[2] ~= id then
					local per = rings[(i - 1) % KEEP + 1].r * 2 * pi / SEG
					local reach = min(math.ceil(size / per) + 1, SEG / 2 - 1)
					local j0, n = floor(spot * SEG + 0.5), 0
					for q = -reach, reach - 1 do if (j0 + q - first) % SEG + 1 <= upto then n = n + 1 end end
					local lies = n .. (i == total and "a" or "b")
					if o and o[3] == lies then o[2] = id
					else
						if o then Throw(o[1]) end
						o = { n > 0 and Build(mat, function(fn) Stain(rings, i, i, i == total and turns or i + 1, phase, spot, size, fn, base) end) or nil, id, lies }
						c.stain[i] = o
					end
				end
				if not o[1] then return end
				mat:SetFloat("$alpha", alpha)
				render.SetMaterial(mat)
				o[1]:Draw()
			end
			-- (under a new turn it is gone for a moment, and comes back through it)
			if total > 1 then Through(total - 1, 0.55) end
			Through(total, (total == 1 and 0.9 or top * 0.72) * math.Clamp((turns - total + 1) * 1.6, 0, 1))
			mat:SetFloat("$alpha", 1)
		end
		if (tape or 0) >= 0.5 then
			local id = total * 2 + (tape >= 1 and 1 or 0)
			local o = c.tape[id]
			if not o then
				o = Build(W.Tape, function(fn) Tape(rings, total, phase, fn, base, tape) end)
				c.tape[id] = o
			end
			if o then render.SetMaterial(W.Tape) o:Draw() end
		end
	end
	cam.PopModelMatrix()
	W.LightOff()
end

-- What one body wears, sorted by the bone it hangs on: worked out once, when something is put on.
-- Everything on a bone is drawn together, with one light and one matrix
local function Wears(ent, ply, limbs, mdl)
	local Dress = hg.Dress
	local old = ent.hgWrapList
	local before = {}
	for _, g in ipairs(old and old.mdl == mdl and old or {}) do for _, it in ipairs(g) do before[it.zone] = it.s or it.last end end
	local seen, sides = {}, {}
	for key, much in pairs(limbs) do
		local zone = isstring(key) and (ZONES[key] and key or Dress.ZoneOfBone(key))
		if zone then
			local turns = isnumber(much) and floor(much) or 3
			if turns >= (seen[zone] or 0) then seen[zone], sides[zone] = turns, isnumber(much) and floor((much - turns) * 16 + 0.5) or 0 end
		end
	end
	local id = IsValid(ply) and ply:EntIndex() or ent:EntIndex()
	local who = IsValid(ply) and ply or ent
	who.hgWrapAt = who.hgWrapAt or {}
	local list, by = { limbs = limbs, mdl = mdl }, {}
	for zone, turns in SortedPairs(seen) do
		local z = ZONES[zone]
		local g = by[z.bone]
		if not g then
			local bone = ent:LookupBone(B .. z.bone)
			g = { bone = bone, name = z.bone, light = {}, head = z.bone == "Head1" or z.bone == "Neck1", look = 0 }
			by[z.bone] = g
			if bone then list[#list + 1] = g end
		end
		turns = math.Clamp(turns, 2, KEEP)
		-- the way round it was put on, for whoever saw that; and it goes on coming through
		local ph = who.hgWrapPhase and who.hgWrapPhase[zone] or id * 3 + #zone + (z.seed or 0)
		local since = who.hgWrapAt[zone]
		if not since or since[1] ~= turns then since = { turns, CurTime() } who.hgWrapAt[zone] = since end
		g[#g + 1] = { zone = zone, turns = turns, ph = ph, side = sides[zone], sp = who.hgWrapSpot and who.hgWrapSpot[zone], since = since[2], last = before[zone] }
	end
	ent.hgWrapList = list
	return list
end

-- the finished cloth for one of them, nil while there is none
local function Ready(ent, model, it)
	local s = it.s
	if s and s[1] then s.used = RealTime() return s end
	if not s or s.dead then
		local rings, _, wait = W.Rings(ent, it.zone)
		if not rings then
			-- (this body has nothing to measure there: where it always was)
			local base = not wait and ZONES[it.zone].base
			if base then it.zone = base elseif not wait then it.gone = true end
			return
		end
		it.sp = it.sp or (it.side or 0) > 0 and W.SideOf(rings, it.side) or it.ph + 1
		it.mid = rings[1].c
		it.s = Solid(model, it.zone, it.turns, it.ph, it.sp)
	end
	-- (what was there stays until the new one is done)
	local last = it.last
	if last and last[1] then last.used = RealTime() return last end
end

local now, eye = {}, nil
function W.Draw(ent, ply)
	if not on:GetBool() then return true end
	local limbs = ent.bandaged_limbs
	if W.test and (ent == LocalPlayer() or hg.RagdollOwner and hg.RagdollOwner(ent) == LocalPlayer()) then limbs = W.test end
	if not limbs or next(limbs) == nil then return true end
	if not hg.Dress then return false end
	local _, model, wait = W.Rings(ent)
	if not model then return wait or false end -- (a model that can't be read: the old bodygroups)
	eye = EyePos()
	local far = eye:DistToSqr(ent:GetPos())
	if far > 2600 * 2600 then return true end
	local list = ent.hgWrapList
	local mdl = ent:GetModel()
	if not list or list.limbs ~= limbs or list.mdl ~= mdl then list = Wears(ent, ply, limbs, mdl) end
	local time = CurTime()
	for a = 1, #list do
		local g = list[a]
		local m = ent:GetManipulateBoneScale(g.bone).x >= 0.5 and ent:GetBoneMatrix(g.bone)
		if m and m:GetScale().x < 0.3 then m = nil end
		if m and g.look < time then g.look, g.lost = time + 0.2, Lost(ent, g.name) end
		if m and not g.lost and not (g.head and Inside(ent, m:GetTranslation())) then
			local n = 0
			for b = 1, #g do
				local it = g[b]
				local s = not it.gone and Ready(ent, model, it)
				if s then
					n = n + 1
					now[n], g.mid = it, g.mid or it.mid
					it.now = s
				end
			end
			if n > 0 then
				W.Light(g.mid and m * g.mid or m:GetTranslation(), 0.8, 1.12, g.light)
				cam.PushModelMatrix(m)
				render.SetMaterial(W.Mat)
				for b = 1, n do now[b].now[1]:Draw() end
				if far < 1400 * 1400 then
					-- one material after the other. The tape is too small to be seen from further off
					for k = 1, far < 500 * 500 and 3 or 2 do
						local mat, set = k == 3 and W.Tape or W.Blood[k], false
						local much = 1
						for b = 1, n do
							local over = now[b].now[2]
							for c = 1, #over do
								local o = over[c]
								if o[2] == mat then
									if o[3] then
										local v = o[3] * (0.72 + 0.28 * math.Clamp((time - now[b].since) / 40, 0, 1))
										if abs(v - much) > 0.004 then much, set = v, false mat:SetFloat("$alpha", v) end
									end
									if not set then set = true render.SetMaterial(mat) end
									o[1]:Draw()
								end
							end
						end
						if much ~= 1 then mat:SetFloat("$alpha", 1) end
					end
				end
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
	local _, model, wait = W.Rings(ent)
	if not model then return wait or false end
	if EyePos():DistToSqr(ent:GetPos()) > 2600 * 2600 then return true end
	for _, t in ipairs(list) do
		local bone = isnumber(t[3]) and ent:GetBoneName(t[3]) or t[3]
		local zone = Dress.TqZone(bone, t[4])
		local z = zone and ZONES[zone]
		local m = z and Bone(ent, z.bone)
		if m and not Lost(ent, z.bone) and not (zone == "tq_neck" and Inside(ent, m:GetTranslation())) and not (model.zones[zone] and Inside(ent, m * model.zones[zone][1].c, 11)) then
			-- the way round it was put on, for whoever saw that
			local ph = IsValid(ply) and ply.hgTqPhase and ply.hgTqPhase[zone] or (#zone * 3 + (IsValid(ply) and ply:EntIndex() or 0)) % 8
			local s = W.Rings(ent, zone) and Solid(model, zone, W.TqTurns, ph)
			if s and s[1] then
				ent.hgTqLight = ent.hgTqLight or {}
				ent.hgTqLight[zone] = ent.hgTqLight[zone] or {}
				W.Light(m * model.zones[zone][1].c, nil, nil, ent.hgTqLight[zone])
				render.SetMaterial(W.Rubber)
				cam.PushModelMatrix(m)
				s[1]:Draw()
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
function W.OldBone(key)
	local z = not OLD[key] and ZONES[key]
	return OLD[key] or z and B .. z.bone or key
end

-- a strip of the same cloth between two points. side: the way its width goes, from: how wide it
-- is at the first of them (gathered, where teeth or fingers hold it)
function W.Strip(a, b, side, wide, slack, light, mat, from)
	local mid = (a + b) / 2
	mat = mat or W.Mat
	local cloth = mat ~= W.Rubber
	W.Light(mid, (light or 1) * (cloth and 0.8 or 1), cloth and 1.12 or nil)
	render.SetMaterial(mat)
	local len = a:Distance(b)
	if len < 0.2 then W.LightOff() return end
	local dir = (b - a) / len
	side = side - dir * side:Dot(dir)
	if side:LengthSqr() < 0.001 then side = dir:Angle():Right() end
	side:Normalize()
	local n = side:Cross(dir)
	local steps = 9
	slack = slack or 0
	local now = CurTime()
	from = from or wide
	-- cloth hangs, ripples and turns a little; rubber does not
	local live = cloth and mat ~= W.Tape and min(len / 9, 1) or 0
	mesh.Begin(MATERIAL_TRIANGLES, steps * (cloth and 2 or 4))
	local function P(i, s, back)
		local k = i / steps
		local bow = sin(k * pi)
		local w = Lerp(Ease(k * 1.7), from, wide) * (1 - 0.1 * bow)
		local roll = live * bow * 0.3 * sin(now * 2.1 + k * 3)
		local across = side * cos(roll) + n * sin(roll)
		local p = a + dir * (len * k) - Vector(0, 0, slack * bow) + n * (live * bow * 0.16 * sin(k * 11 + now * 5)) + across * (s * w / 2)
		local nn = (n * cos(roll) - side * sin(roll) + dir * (live * 0.35 * cos(k * 11 + now * 5))):GetNormalized()
		Vertex(p, back and -nn or nn, mat == W.Tape and k or k * len / 6.2, (s + 1) / 2, 255, 255, 255, dir)
	end
	for i = 0, steps - 1 do
		P(i, -1) P(i, 1) P(i + 1, 1)
		P(i, -1) P(i + 1, 1) P(i + 1, -1)
		if not cloth then
			P(i, -1, true) P(i + 1, 1, true) P(i, 1, true)
			P(i, -1, true) P(i + 1, -1, true) P(i + 1, 1, true)
		end
	end
	mesh.End()
	W.LightOff()
end

concommand.Add("bandage_wrap_test", function(_, _, args)
	local a = string.lower(args[1] or "all")
	if a == "clear" then W.test = nil return end
	local Dress = hg.Dress
	if a ~= "all" and a ~= "mummy" and not ZONES[a] then print("bandage_wrap_test <all|mummy|clear|" .. table.concat(PLAIN, "|") .. "> [turns]") return end
	local turns = tonumber(args[2]) or 4
	local new = table.Copy(W.test or {})
	if a == "mummy" then
		-- every spot there is, so far apart as they can be put on
		new = {}
		for zone, S in pairs(Dress.Spots) do
			for spot = 0, S.n - 1, (S.near or 0) + 1 do new[Dress.Place(zone, spot, math.random(0, Dress.WAYS - 1))] = Dress.Pack(turns, math.random(8)) end
		end
	else
		for _, name in ipairs(a == "all" and PLAIN or { a }) do new[name] = turns end
	end
	W.test = new
end)