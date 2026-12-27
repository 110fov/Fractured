-- A pair of shears, made here point by point: ground blades, a screw, moulded grips.
-- Two halves that turn about the screw. x: along the blades, y: the way they open, z: through them.
--
-- hg.Shears.Draw(pos, forward, up, open, scale, half, light)
--   pos: the screw, up: what they turn about, open: degrees between the blades
--   half: 1 the one with the screw, 2 the other one, nil both
--   light: nil for the light of the place, or a colour (0..1) to be lit by

hg = hg or {}
hg.Shears = hg.Shears or {}
local S = hg.Shears

local sin, cos, pi, max, min, sqrt, abs, clamp = math.sin, math.cos, math.pi, math.max, math.min, math.sqrt, math.abs, math.Clamp
local STEEL, GRIP, INLAY, DARK, EDGE = 1, 2, 3, 4, 5
local COL = { [STEEL] = { 168, 174, 181 }, [GRIP] = { 34, 35, 38 }, [INLAY] = { 206, 84, 30 }, [DARK] = { 26, 27, 30 }, [EDGE] = { 206, 211, 216 } }
local SHINE = { [STEEL] = 1, [GRIP] = 0.22, [INLAY] = 0.16, [DARK] = 0.1, [EDGE] = 1.15 }

S.REACH = 3.35 -- from the screw to the tip
S.HOLD = 3.0 -- from the screw back to where the hand has it

local mat = CreateMaterial("hg_shears_flat", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = 1, ["$nocull"] = 1 })

local function Half(sy, sz, blunt)
	local v, tri = {}, {}
	local function P(x, y, z, nx, ny, nz, k)
		local l = sqrt(nx * nx + ny * ny + nz * nz)
		if l < 0.0001 then l = 1 end
		v[#v + 1] = { x, y * sy, z * sz, nx / l, ny * sy / l, nz * sz / l, k }
		return #v
	end
	local function Quad(a, b, c, d) local n = #tri tri[n + 1], tri[n + 2], tri[n + 3], tri[n + 4], tri[n + 5], tri[n + 6] = a, b, c, a, c, d end

	-- the blade: hollow ground, thin at the edge, a back that goes down to the tip
	local N = 16
	local L = S.REACH
	local last
	for i = 0, N do
		local q = i / N
		local x = -0.35 + (L + 0.35) * q
		local back = 0.47 - 0.07 * sin(q * pi) - 0.3 * q ^ 2.6
		if blunt and q > 0.9 then back = back + 0.05 end
		local edge = -0.05 + 0.03 * q
		local bev = edge + (back - edge) * 0.42
		local th = 0.105 - 0.035 * q
		-- (one of them is notched, so that nothing slides out of it)
		local tooth = blunt and i % 2 == 0 and 0.03 or 0
		local r = {
			P(x, edge + tooth, 0.012, 0, -0.5, 1, EDGE), P(x, bev, th, 0, -0.42, 1, EDGE), -- the grind
			P(x, bev, th, 0, 0.05, 1, STEEL), P(x, back - 0.03, th, 0.02, 0.12, 1, STEEL), -- the flat
			P(x, back - 0.03, th, 0, 0.8, 0.6, STEEL), P(x, back, th * 0.45, 0, 1, 0.1, STEEL), -- the back
			P(x, back, th * 0.45, 0, 1, -0.2, STEEL), P(x, back - 0.02, 0, 0, 0.6, -0.8, STEEL),
			P(x, back - 0.02, 0, 0, 0, -1, STEEL), P(x, edge + tooth, 0, 0, 0, -1, STEEL), -- the inside
		}
		if last then for j = 1, 9, 2 do Quad(last[j], r[j], r[j + 1], last[j + 1]) end end
		last = r
	end
	-- the tip: a round foot on the one that goes under
	local function Ball(cx, cy, cz, rx, ry, rz, k, a, b)
		local prev
		for i = 0, a do
			local t = i / a * pi
			local row = {}
			for j = 0, b do
				local u = j / b * 2 * pi
				local nx, ny, nz = cos(t), sin(t) * cos(u), sin(t) * sin(u)
				row[j] = P(cx + nx * rx, cy + ny * ry, cz + nz * rz, nx / rx, ny / ry, nz / rz, k)
			end
			if prev then for j = 1, b do Quad(prev[j - 1], row[j - 1], row[j], prev[j]) end end
			prev = row
		end
	end
	if blunt then Ball(L + 0.02, 0.09, 0.03, 0.17, 0.11, 0.075, STEEL, 5, 8)
	else Ball(L, 0.055, 0.035, 0.07, 0.075, 0.04, STEEL, 4, 6) end

	-- round the screw
	local function Disc(cx, cy, z0, z1, r, k, n)
		local mid = P(cx, cy, z1, 0, 0, 1, k)
		local a0, b0, c0
		for i = 0, n do
			local a = i / n * 2 * pi
			local c, s = cos(a), sin(a)
			local a1, b1, c1 = P(cx + c * r * 0.86, cy + s * r * 0.86, z1, c * 0.12, s * 0.12, 1, k), P(cx + c * r, cy + s * r, z1 - 0.02, c, s, 0.4, k), P(cx + c * r, cy + s * r, z0, c, s, 0, k)
			if a0 then
				local n2 = #tri
				tri[n2 + 1], tri[n2 + 2], tri[n2 + 3] = mid, a0, a1
				Quad(a0, b0, b1, a1) Quad(b0, c0, c1, b1)
			end
			a0, b0, c0 = a1, b1, c1
		end
	end
	Disc(0, 0.02, 0, 0.108, 0.42, STEEL, 16)
	if not blunt then
		Disc(0, 0, 0.1, 0.17, 0.19, EDGE, 14)
		local a, b = P(-0.12, -0.12, 0.173, 0, 0, 1, DARK), P(-0.085, -0.15, 0.173, 0, 0, 1, DARK)
		Quad(a, b, P(0.12, 0.12, 0.173, 0, 0, 1, DARK), P(0.085, 0.15, 0.173, 0, 0, 1, DARK))
	end

	-- a tube along a line of points, wide and flat as they say
	local function Tube(pts, n, inner)
		local prev
		for i, p in ipairs(pts) do
			local a, b = pts[i - 1] or pts[#pts > 3 and pts.ring and #pts - 1 or i], pts[i + 1] or pts[pts.ring and 2 or i]
			local dx, dy = b[1] - a[1], b[2] - a[2]
			local l = max(sqrt(dx * dx + dy * dy), 0.001)
			local nx, ny = -dy / l, dx / l
			local row = {}
			for j = 0, n do
				local u = j / n * 2 * pi
				local c, s = cos(u), sin(u)
				local k = p[6]
				-- the side the fingers lie on is another rubber
				if inner and c * inner > 0.45 then k = INLAY end
				row[j] = P(p[1] + nx * c * p[4], p[2] + ny * c * p[4], p[3] + s * p[5], nx * c / p[4], ny * c / p[4], s / p[5], k)
			end
			if prev then for j = 1, n do Quad(prev[j - 1], row[j - 1], row[j], prev[j]) end end
			prev = row
		end
	end
	-- the shank: steel out of the screw, then it goes into the grip, over to the other side
	local cx, cy = -3.05, blunt and -0.98 or -0.86
	local rx, ry = blunt and 1.12 or 0.86, blunt and 0.72 or 0.62
	local z = 0.055
	local shank = {}
	for i = 0, 9 do
		local q = i / 9
		local x = Lerp(q, -0.15, cx + rx * 0.93)
		local y = Lerp(q * q * (3 - 2 * q), 0.1, cy + ry * 0.2)
		local rubber = q > 0.42
		local w = rubber and 0.2 + 0.05 * q or Lerp(q / 0.42, 0.3, 0.17)
		shank[#shank + 1] = { x, y, z * (rubber and 0.6 or 1), w, rubber and 0.17 or 0.055, rubber and GRIP or STEEL }
	end
	Tube(shank, 8)
	local ring = { ring = true }
	for i = 0, 22 do
		local a = i / 22 * 2 * pi
		ring[#ring + 1] = { cx + cos(a) * rx, cy + sin(a) * ry, z * 0.6, 0.155 + 0.03 * cos(a - 2.4), 0.175, GRIP }
	end
	Tube(ring, 10, 1)
	return { v = v, i = tri }
end

local halves
function S.Parts() halves = halves or { Half(1, 1, false), Half(-1, -1, true) } return halves end
local cube = {}
local AX = { Vector(1, 0, 0), Vector(-1, 0, 0), Vector(0, 1, 0), Vector(0, -1, 0), Vector(0, 0, 1), Vector(0, 0, -1) }

local function Emit(h, pos, F, L, U, scale, eye, R)
	local px, py, pz = pos.x, pos.y, pos.z
	local fx, fy, fz, lx, ly, lz, ux, uy, uz = F.x, F.y, F.z, L.x, L.y, L.z, U.x, U.y, U.z
	local ex, ey, ez = eye.x, eye.y, eye.z
	-- the light comes mostly from up here
	local kx, ky, kz = R.key.x, R.key.y, R.key.z
	local out = R.out
	for n, v in ipairs(h.v) do
		local a, b, c = v[1] * scale, v[2] * scale, v[3] * scale
		local x, y, z = px + fx * a + lx * b + ux * c, py + fy * a + ly * b + uy * c, pz + fz * a + lz * b + uz * c
		local p, q, r = v[4], v[5], v[6]
		local nx, ny, nz = fx * p + lx * q + ux * r, fy * p + ly * q + uy * r, fz * p + lz * q + uz * r
		local A, B, C = cube[nx > 0 and 1 or 2], cube[ny > 0 and 3 or 4], cube[nz > 0 and 5 or 6]
		local n1, n2, n3 = nx * nx, ny * ny, nz * nz
		local lr, lg, lb = A.x * n1 + B.x * n2 + C.x * n3, A.y * n1 + B.y * n2 + C.y * n3, A.z * n1 + B.z * n2 + C.z * n3
		local top = max(lr, lg, lb)
		if top > 1 then lr, lg, lb = lr / top, lg / top, lb / top end
		-- what it mirrors: bright above, a dark line at eye level, the floor below
		local dx, dy, dz = x - ex, y - ey, z - ez
		local dl = max(sqrt(dx * dx + dy * dy + dz * dz), 0.001)
		dx, dy, dz = dx / dl, dy / dl, dz / dl
		local dn = dx * nx + dy * ny + dz * nz
		local mx, my, mz = dx - 2 * dn * nx, dy - 2 * dn * ny, dz - 2 * dn * nz
		local up = mx * R.up.x + my * R.up.y + mz * R.up.z
		local env = up > 0 and 0.42 + 0.5 * up or 0.42 - 0.22 * min(-up * 3, 1) + 0.12 * -up
		local hit = max(mx * kx + my * ky + mz * kz, 0) ^ 22
		local col, sh = COL[v[7]], SHINE[v[7]]
		local m = (1 - sh * 0.62) + sh * 0.62 * 1.75 * env
		local g = 150 * hit * sh * R.sum
		local o = out[n]
		if not o then o = { Vector() } out[n] = o end
		o[1]:SetUnpacked(x, y, z)
		o[2], o[3], o[4] = min(col[1] * lr * m + g, 255), min(col[2] * lg * m + g, 255), min(col[3] * lb * m + g, 255)
	end
	mesh.Begin(MATERIAL_TRIANGLES, #h.i / 3)
	for _, n in ipairs(h.i) do
		local o = out[n]
		mesh.Position(o[1]) mesh.TexCoord(0, 0.5, 0.5) mesh.Color(o[2], o[3], o[4], 255) mesh.AdvanceVertex()
	end
	mesh.End()
end

local R = { key = Vector(-0.35, 0.3, 0.88):GetNormalized(), up = Vector(0, 0, 1), out = {} }
function S.Draw(pos, forward, up, open, scale, half, light, eye, sky)
	S.Parts()
	scale = scale or 1
	if light then
		for i = 1, 6 do cube[i] = light end
	else
		local amb = render.GetAmbientLightColor()
		for i = 1, 6 do cube[i] = render.ComputeLighting(pos + AX[i] * 1.5, AX[i]) + render.ComputeDynamicLighting(pos, AX[i]) + amb * 0.3 end
	end
	local s = 0
	for i = 1, 6 do s = s + (cube[i].x + cube[i].y + cube[i].z) / 18 end
	R.sum = clamp(s * 1.3, 0.05, 1)
	R.up = sky or AX[5]
	R.key = (R.up * 0.86 + forward * -0.2 + up * 0.35):GetNormalized()
	render.SetMaterial(mat)
	for i = 1, 2 do
		if not half or half == i then
			local ang = forward:AngleEx(up)
			ang:RotateAroundAxis(ang:Up(), (i == 1 and 1 or -1) * open / 2)
			Emit(halves[i], pos, ang:Forward(), -ang:Right(), ang:Up(), scale, eye or EyePos(), R)
		end
	end
end