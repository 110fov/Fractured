Go 'lua\homigrad\cl_bandage_wraps.lua' {
Sub-F 'local SEG = 32 -- pieces of one turn
local KEEP = 7' 'local SEG = 36 -- pieces of one turn
local WIDE = 5 -- points across the cloth
local KEEP = 7
local function Ease(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end'
Sub-F 'W.Rubber = Material("models/fractured/rubber_band")' 'W.Rubber = Material("models/fractured/rubber_band")
W.Tape = Material("models/fractured/cloth_tape")
W.Blood = { Material("models/fractured/gauze_blood"), Material("models/fractured/gauze_blood2") }'
Sub-F 'local ARM = { from = 0.34, to = 0.62, wide = 1.9, tilt = 9, r = 1.9 }' 'local ARM = { from = 0.34, to = 0.62, wide = 2.1, tilt = 9, r = 1.9 }'
Sub-F 'from = 0.74, to = 0.92, wide = 1.5, tilt = 7, r = 1.3 })' 'from = 0.74, to = 0.92, wide = 1.7, tilt = 7, r = 1.3 })'
Sub-F 'from = 1.7, to = 3, wide = 1.4, tilt = 14, r = 1.5 }' 'from = 1.7, to = 3, wide = 1.6, tilt = 14, r = 1.5 }'
Sub-F 'from = 0.46, to = 0.66, wide = 2.6, tilt = 7, r = 3.2 })' 'from = 0.46, to = 0.66, wide = 2.9, tilt = 7, r = 3.2 })'
Sub-F 'from = 0.28, to = 0.52, wide = 2.3, tilt = 7, r = 2.4 })' 'from = 0.28, to = 0.52, wide = 2.6, tilt = 7, r = 2.4 })'
Cut-F '-- how far it is from the middle to the skin, all round, in the plane at `off` along n
local function Cut(skin, c, n, u, v, off, fallback)' '		if (hd > 0) ~= (ha > 0) then local p = LerpVector(hd / (hd - ha), d, a) pts[#pts + 1] = { p:Dot(u), p:Dot(v) } end
	end' '-- the skin laid out for one turn: how far along n every corner is, and where across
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
	end'
Cut-F '	-- the middle of the limb there
	local _, mx, my = Cut(skin, c, n, u, v, 0, fallback)' '	for j = 0, SEG - 1 do ring.r = ring.r + ring.rows[2][j]:Distance(c) / SEG end
	return ring
end' '	-- the middle of the limb there
	local h, x, y = Lay(skin, c, n, u, v)
	local _, mx, my = Cut(h, x, y, 0, nil, fallback)
	for i = 1, #h do x[i], y[i] = x[i] - mx, y[i] - my end
	c = c + u * mx + v * my
	local half = wide / 2
	local lift = band and 0.02 + layer * 0.095 or 0.12 + layer * 0.07
	local ring = { c = c, n = n, u = u, v = v, rows = {} }
	local rows = band and 3 or WIDE
	local mi = (rows + 1) / 2
	local slab = not band and half / (rows - 1) * 1.1 + 0.05 or nil
	local mid
	local function Row(r)
		local k = (r - mi) / (mi - 1)
		local off = k * half
		local edge = abs(k) == 1
		local rad = Cut(h, x, y, off * (band and 0.92 or 0.97), slab, fallback)
		local row, raw = {}, {}
		for j = 0, SEG do
			-- pulled evenly: a little of its neighbours
			local rr = max(rad[j], (rad[(j - 1) % SEG] + rad[(j + 1) % SEG]) / 2)
			-- (the edges of a strip can not go far from its middle)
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
end'
Sub-F '		local k = (i - 1) * 0.37 % 1
		k = abs(k * 2 - 1)' '		-- up the limb, each turn over a part of the last, and back down again
		local k = (i - 1) * 0.4 % 2
		if k > 1 then k = 2 - k end'
Sub-F '	rings.axis, rings.name = axis, name
	return rings' '	rings.axis, rings.name, rings.band = axis, name, z.band
	rings.at = (from + to) / 2
	return rings'
Cut-F '---------------------------------------------------------------------------
-- triangles. phase: where round the limb the first turn starts (0..1), upto: turns laid,' '				P(r, s) P(r + 1, s + 1) P(r, s + 1)
			end
		end
	end
end' '---------------------------------------------------------------------------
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

local function Emit(rings, from, upto, phase, fn, base)
	local total = math.ceil(upto)
	local first = floor(phase * SEG + 0.5)
	local out = (base or 0) * 0.07
	local run = 0
	for i = from, total do
		local ring = rings[(i - 1) % KEEP + 1]
		local steps = SEG
		if i > upto then steps = floor((upto - i + 1) * SEG + 0.5) end
		local N = #ring.rows
		local along = ring.r * 2 * pi / 6.2 -- cloth keeps its scale on a thin arm and a wide chest
		local start = run
		local function P(r, s)
			local p, d = Point(rings, i, total, first, r, s, out)
			local k = (r - 1) / (N - 1)
			-- the end is not cut off square
			local e = 0
			if i == total and s == steps and steps < SEG then e = 0.24 * (k - 0.5) end
			fn(p, (d + ring.n * ((k * 2 - 1) * 0.3)):GetNormalized(), start + (s + e) / SEG * along, k, 255, 255, 255, ring.n:Cross(d))
		end
		for s = 0, steps - 1 do
			for r = 1, N - 1 do
				P(r, s) P(r + 1, s) P(r + 1, s + 1)
				P(r, s) P(r + 1, s + 1) P(r, s + 1)
			end
		end
		run = run + along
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
			local s = (j0 + q - first) % SEG
			if s + 1 <= steps then
				for r = 1, N - 1 do
					local t, seen = {}, false
					for c = 0, 3 do
						local rr, ss = r + (c == 1 and 1 or c == 2 and 1 or 0), c >= 2 and 1 or 0
						local p, d = Point(rings, i, total, first, rr, s + ss, out)
						local u, v = (q + ss) * per / (2 * size) + 0.5, (p:Dot(rings.axis) - rings.at) / (2 * size) + 0.5
						if u > 0 and u < 1 and v > 0 and v < 1 then seen = true end
						t[c] = { p, d, u, v, ring.n:Cross(d) }
					end
					if seen then
						for _, c in ipairs({ 0, 1, 2, 0, 2, 3 }) do local o = t[c] fn(o[1], o[2], o[3], o[4], 255, 255, 255, o[5]) end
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
					t[c] = { p, d, x, y }
				end
				for _, c in ipairs({ 0, 1, 2, 0, 2, 3 }) do local o = t[c] fn(o[1], o[2], o[3], o[4], 255, 255, 255, ring.n:Cross(o[2])) end
			end
		end
	end
end
-- how big the stain is, and how much of it the last turns let through
local function Soaked(rings, soak) return math.Clamp(rings[1].r * 0.95, 0.95, 3) * (0.62 + 0.55 * soak), math.Clamp(0.3 + 0.55 * soak, 0, 0.9) end'
}