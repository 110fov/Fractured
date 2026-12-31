-- An open belly (drawn by gib/cl_guts.lua). It is a hole you look into: its outline lies on the
-- clothes of whoever has it, and everything behind that outline is drawn over the body there, with
-- the walls of the wound, a heap of intestines at the bottom, a torn lip and rags of skin round it.
--
-- hg.Belly.Fit(ent)                         the front of this body, read from its model once
-- hg.Belly.Draw(S, ent, pos, out, up, right, near)   the wound; true when the ropes have to be
--                                           drawn again with hg.Belly.Inside(true) .. (false)

hg = hg or {}
hg.Belly = hg.Belly or {}
local L = hg.Belly
local B = "ValveBiped.Bip01_"
local IN, RIM, ROPE = Material("models/fractured/belly_in"), Material("models/fractured/belly_rim"), Material("models/fractured/gut_rope")
local STAIN = Material("models/fractured/belly_stain")
local WHITE = CreateMaterial("hg_belly_mask", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$nocull"] = 1 })
local sin, cos, pi, max, min, abs, floor, sqrt = math.sin, math.cos, math.pi, math.max, math.min, math.abs, math.floor, math.sqrt

---------------------------------------------------------------------------
-- the front of the body: how far out the clothes are (y of the lowest spine bone), up it (x)
-- and across (z)
---------------------------------------------------------------------------
local CELL, NU, NS, LOWU, LOWS = 0.5, 60, 36, -9, -9
local fits, queue = {}, {}
local HOLDS = { Pelvis = true, Spine = true, Spine1 = true, Spine2 = true }

local function Mask(ent)
	local body, base = 0, 1
	for i = 0, ent:GetNumBodyGroups() - 1 do
		local n = max(ent:GetBodygroupCount(i), 1)
		body = body + (ent:GetBodygroup(i) % n) * base
		base = base * n
	end
	return body
end

local function Read(name, mask, bones, spine)
	local fit = { ok = false }
	local meshes, binds
	if hg.ModelMeshes then meshes, binds = hg.ModelMeshes(name, mask) else meshes, binds = util.GetModelMeshes(name, 0, mask) end
	local bind = binds and binds[spine] and binds[spine].matrix
	if not meshes or not bind then return fit end
	local grid, hold = {}, {}
	for _, me in ipairs(meshes) do
		local tri = me.triangles
		for i = 1, #tri - 2, 3 do
			local a, b, c
			for j = 0, 2 do
				local v = tri[i + j]
				local mine = 0
				for _, w in ipairs(v.weights or {}) do if bones[w.bone] then mine = mine + w.weight end end
				if mine < 0.5 then a = nil break end
				local l = bind * v.pos
				local p = { (l.x - LOWU) / CELL, (l.z - LOWS) / CELL, l.y, v.weights }
				if j == 0 then a = p elseif j == 1 then b = p else c = p end
			end
			if not a or a[3] < 0 and b[3] < 0 and c[3] < 0 then continue end
			local det = (b[1] - a[1]) * (c[2] - a[2]) - (c[1] - a[1]) * (b[2] - a[2])
			if abs(det) < 0.0001 then continue end
			for x = max(math.ceil(min(a[1], b[1], c[1])), 0), min(floor(max(a[1], b[1], c[1])), NU) do
				for y = max(math.ceil(min(a[2], b[2], c[2])), 0), min(floor(max(a[2], b[2], c[2])), NS) do
					local k1 = ((x - a[1]) * (c[2] - a[2]) - (c[1] - a[1]) * (y - a[2])) / det
					local k2 = ((b[1] - a[1]) * (y - a[2]) - (x - a[1]) * (b[2] - a[2])) / det
					if k1 >= -0.01 and k2 >= -0.01 and k1 + k2 <= 1.01 then
						local f = a[3] + (b[3] - a[3]) * k1 + (c[3] - a[3]) * k2
						local key = x * 64 + y
						if f > (grid[key] or 0) then
							grid[key] = f
							local k0 = 1 - k1 - k2
							hold[key] = (k0 >= k1 and k0 >= k2 and a or k1 >= k2 and b or c)[4]
						end
					end
				end
			end
		end
	end
	-- what is missing: from beside it
	for _ = 1, 4 do
		local add = {}
		for x = 0, NU do for y = 0, NS do
			local key = x * 64 + y
			if not grid[key] then
				local sum, n = 0, 0
				for _, q in ipairs({ key - 64, key + 64, key - 1, key + 1 }) do if grid[q] then sum, n = sum + grid[q], n + 1 end end
				if n >= 2 then
					add[key] = sum / n
					hold[key] = hold[key - 64] or hold[key + 64] or hold[key - 1] or hold[key + 1]
				end
			end
		end end
		for key, f in pairs(add) do grid[key] = f end
	end
	fit.grid, fit.ok, fit.hold = grid, next(grid) ~= nil, hold
	-- (from the space of the lowest spine bone, as the model was made, into that of every other one)
	fit.turn, fit.spine = {}, spine
	local back = bind:GetInverse()
	for _, ws in pairs(hold) do
		for _, w in ipairs(ws) do
			if fit.turn[w.bone] == nil then
				local m = binds[w.bone] and binds[w.bone].matrix
				fit.turn[w.bone] = m and back and m * back or false
			end
		end
	end
	return fit
end

function L.Fit(ent, later)
	local name = ent:GetModel()
	if not name then return end
	local mask = Mask(ent)
	local key = name .. "|" .. mask
	local fit = fits[key]
	if fit ~= nil then return fit end
	if later then queue[key] = ent return end
	local spine, bones = ent:LookupBone(B .. "Spine"), {}
	for n in pairs(HOLDS) do local b = ent:LookupBone(B .. n) if b then bones[b] = true end end
	fit = spine and Read(name, mask, bones, spine) or { ok = false }
	fits[key] = fit
	return fit
end

-- everybody who is here is read ahead of time, one now and then, so that nothing stops when it happens
timer.Create("hg_belly_fit", 2, 0, function()
	local key, ent = next(queue)
	if key then
		queue[key] = nil
		if IsValid(ent) then L.Fit(ent) end
		return
	end
	for _, p in player.Iterator() do if p:Alive() and not p:IsDormant() then L.Fit(p, true) end end
end)

local function Height(fit, x, y)
	local u, s = (y - LOWU) / CELL, (x - LOWS) / CELL
	if u < 0 or s < 0 or u >= NU or s >= NS then return end
	local i, j = floor(u), floor(s)
	u, s = u - i, s - j
	local g, k = fit.grid, i * 64 + j
	local a, b, c, d = g[k], g[k + 64], g[k + 1], g[k + 65]
	if not (a and b and c and d) then return end
	return (a * (1 - u) + b * u) * (1 - s) + (c * (1 - u) + d * u) * s
end

---------------------------------------------------------------------------
-- one wound: its points, worked out once per body in the belly's own directions
-- (x to the right, y up the body, z out of it)
---------------------------------------------------------------------------
local N = 24
local MID = 1 -- (the wound is this far above the bone)
-- z = a + b y + c x^2 through all of it; what sticks out of that (a scarf, a bag) counts little
local function Curve(fit)
	if fit.curve then return fit.curve end
	local P = {}
	for x = -5, 5 do for y = -4, 4 do
		local z = Height(fit, x, y + MID)
		if z then P[#P + 1] = { x * x, y, z, 1 } end
	end end
	if #P < 12 then return end
	local a, b, c = 0, 0, 0
	for _ = 1, 6 do
		local s0, sy, sq, syy, syq, sqq, z0, zy, zq = 0, 0, 0, 0, 0, 0, 0, 0, 0
		for _, p in ipairs(P) do
			local q, y, z, w = p[1], p[2], p[3], p[4]
			s0, sy, sq, syy, syq, sqq = s0 + w, sy + w * y, sq + w * q, syy + w * y * y, syq + w * y * q, sqq + w * q * q
			z0, zy, zq = z0 + w * z, zy + w * z * y, zq + w * z * q
		end
		local det = s0 * (syy * sqq - syq * syq) - sy * (sy * sqq - syq * sq) + sq * (sy * syq - syy * sq)
		if abs(det) < 0.001 then return end
		a = (z0 * (syy * sqq - syq * syq) - sy * (zy * sqq - syq * zq) + sq * (zy * syq - syy * zq)) / det
		b = (s0 * (zy * sqq - syq * zq) - z0 * (sy * sqq - syq * sq) + sq * (sy * zq - zy * sq)) / det
		c = (s0 * (syy * zq - zy * syq) - sy * (sy * zq - zy * sq) + z0 * (sy * syq - syy * sq)) / det
		for _, p in ipairs(P) do
			local r = (p[3] - a - b * p[2] - c * p[1]) / 0.35
			p[4] = 1 / (1 + r * r * (r > 0 and 3 or 1))
		end
	end
	fit.curve = { a, b, c }
	return fit.curve
end

-- a cut of a sword instead of a hole: from the ribs of one side down across the belly. side: which one
local TOP, LOW = 12.5, -4.4
local function CutAt(side, small, t) return Lerp(t, 3.1, -2.1) * side * small + 0.35 * sin(t * 9), Lerp(t, TOP, LOW) end
-- where on it, this far up the body
function L.CutX(side, small, y) return (CutAt(side, small, (TOP - y) / (TOP - LOW))) end

-- which bones carry the clothes there, in between the places that were read
local function Hold(fit, x, y)
	local u, s = math.Clamp((y + MID - LOWU) / CELL, 0, NU - 0.01), math.Clamp((x - LOWS) / CELL, 0, NS - 0.01)
	local i, j = floor(u), floor(s)
	u, s = u - i, s - j
	local out, sum = {}, 0
	for q = 0, 3 do
		local du, ds = q % 2, floor(q / 2)
		local k = (du == 1 and u or 1 - u) * (ds == 1 and s or 1 - s)
		local ws = k > 0 and fit.hold[(i + du) * 64 + j + ds]
		for _, w in ipairs(ws or {}) do
			if fit.turn[w.bone] and w.weight > 0.02 then out[w.bone], sum = (out[w.bone] or 0) + w.weight * k, sum + w.weight * k end
		end
	end
	if sum <= 0 then return { fit.spine, 1 } end
	local list = {}
	for b, w in pairs(out) do list[#list + 1] = b list[#list + 1] = w / sum end
	return list
end

local function Shape(S, ent)
	local fit = L.Fit(ent)
	if not fit or not fit.ok then return end
	local small = ThatPlyIsFemale and ThatPlyIsFemale(ent) and 0.86 or 1
	local seed = ent:EntIndex()
	local R = function(n) return util.SharedRandom("belly" .. seed, 0, 1, n) end
	local C = Curve(fit)
	if not C then return end
	local cut = S.cut
	local function F(x, y)
		local z = C[1] + C[2] * y + C[3] * x * x
		if cut then
			-- (over the ribs: the middle of what lies round it, a strap or a button does not count)
			local sum, n = 0, 0
			for i = -1, 1 do for j = -1, 1 do
				local h = Height(fit, x + i * 1.4, y + MID + j * 1.4)
				if h then sum, n = sum + h, n + 1 end
			end end
			if n > 0 then z = sum / n elseif y > 4 then z = C[1] + C[2] * 4 + C[3] * x * x end
		end
		return math.Clamp(Height(fit, x, y + MID) or z - 0.3, z - 0.5, z + 0.7)
	end
	local mid = F(0, 0)
	local W = { small = small, mid = mid, rim = {}, flaps = {}, F = F, C = C, fit = fit, cut = cut }
	local at = {}
	for i = 0, N - 1 do
		if cut then
			-- down one side of it and up the other. A blade leaves a clean edge
			local left = i > N / 2
			local t = left and (N - i) / (N / 2) or i / (N / 2)
			local cx, cy = CutAt(cut, small, t)
			local qx, qy = CutAt(cut, small, t + 0.02)
			local dx, dy = qx - cx, qy - cy
			local l = sqrt(dx * dx + dy * dy)
			dx, dy = dx / l, dy / l
			local s = left and -1 or 1
			local ax, ay = dy * s, -dx * s
			if i == 0 then ax, ay = -dx, -dy elseif i == N / 2 then ax, ay = dx, dy end
			-- widest over the belly, where everything pushes out of it
			local w = (i == 0 or i == N / 2) and 0.02 or (0.5 + 1.75 * sin(pi * min(t * 1.02, 1) ^ 1.55) ^ 0.8) * small * (1 + 0.1 * (R(i) - 0.5))
			local x, y = cx + ax * w, cy + ay * w
			at[i] = { x = x, y = y, z = F(x, y), a = math.atan2(ay, ax), cx = cx, cy = cy, t = t }
			local ox, oy, fx, fy = x + ax * 0.5, y + ay * 0.5, x + ax * (1.5 + 0.6 * R(i + 40)), y + ay * (1.5 + 0.6 * R(i + 40))
			W.rim[i] = { at[i], { x = ox, y = oy, z = F(ox, oy) }, { x = fx, y = fy, z = F(fx, fy) } }
		else
			local a = i / N * pi * 2
			-- wide rather than high, and torn, not cut
			local r = 1 + (i % 2 == 0 and 0.13 or -0.12) * (0.4 + R(i)) + 0.16 * sin(a * 3 + seed) * R(99)
			local x, y = cos(a) * 4.5 * small * r, sin(a) * 3.7 * small * r
			at[i] = { x = x, y = y, z = F(x, y) or mid - 0.8, a = a, cx = 0, cy = 0 }
			local ox, oy = x * (1.24 + 0.1 * R(i + 40)), y * (1.26 + 0.1 * R(i + 40))
			local fx, fy = x * 1.95, y * 1.9
			W.rim[i] = {
				at[i],
				{ x = ox, y = oy, z = (F(ox, oy) or at[i].z - 0.3) },
				{ x = fx, y = fy, z = (F(fx, fy) or (F(ox, oy) or at[i].z) - 0.9) },
			}
		end
	end
	W.at = at
	for i = 1, cut and 0 or 13 do
		local n = floor((i - 0.5) / 13 * N + R(i + 200)) % N
		local p, q = at[n], at[(n + 1) % N]
		local len = 0.8 + 1.5 * R(i + 300)
		local ox, oy = cos(p.a + 0.12), sin(p.a + 0.12)
		-- the ones on top fold back over the clothes, those below hang
		W.flaps[i] = { p, q, ox, oy, len, 0.3 + 0.5 * R(i + 400), -0.6 * len * max(-oy, 0) - 0.25 * len }
	end
	return W
end
---------------------------------------------------------------------------
-- the heap inside: one mesh for everybody
---------------------------------------------------------------------------
local heap
local function Heap()
	if heap then return heap end
	local path = {}
	-- back and forth across the bottom, once more on top of it
	for lay = 0, 1 do
		for row = 0, 3 - lay do
			for i = 0, 10 do
				local t = i / 10
				if (row + lay) % 2 == 1 then t = 1 - t end
				local y = (row - (3 - lay) / 2) * 1.75 + 0.3 * sin(i * 1.3 + row)
				local wide = sqrt(max(1 - (y / 4.4) ^ 2, 0.1)) * (4.1 - lay * 0.8)
				path[#path + 1] = Vector((t * 2 - 1) * wide, y, lay * 1.25 + 0.35 * sin(i * 1.9 + row * 2 + lay))
			end
		end
	end
	-- (rounded off where it turns)
	for _ = 1, 2 do
		local s = {}
		for i = 1, #path do s[i] = i > 1 and i < #path and (path[i - 1] + path[i] * 2 + path[i + 1]) / 4 or path[i] end
		path = s
	end
	local SIDES, tris = 7, {}
	local side, prev
	for i = 1, #path do
		local dir = (path[min(i + 1, #path)] - path[max(i - 1, 1)]):GetNormalized()
		side = side and side - dir * side:Dot(dir) or dir:Cross(Vector(0, 0, 1))
		side:Normalize()
		local other = dir:Cross(side)
		local ring = {}
		for s = 0, SIDES do
			local a = s / SIDES * pi * 2
			local nor = side * cos(a) + other * sin(a)
			ring[s] = { pos = path[i] + nor * (0.98 + 0.13 * sin(i * 1.7)), normal = nor, u = s / SIDES, v = i * 0.1, userdata = { dir.x, dir.y, dir.z, 1 } }
		end
		if prev then
			for s = 0, SIDES - 1 do
				for _, v in ipairs({ prev[s], ring[s], ring[s + 1], prev[s], ring[s + 1], prev[s + 1] }) do tris[#tris + 1] = v end
			end
		end
		prev = ring
	end
	heap = Mesh(ROPE)
	heap:BuildFromTriangles(tris)
	return heap
end

---------------------------------------------------------------------------
-- drawing
---------------------------------------------------------------------------
-- everything between (true) and (false) shows only inside the hole, in front of the body
function L.Inside(on)
	if on then
		render.SetStencilEnable(true)
		render.SetStencilWriteMask(0)
		render.SetStencilTestMask(255)
		render.SetStencilReferenceValue(1)
		render.SetStencilCompareFunction(STENCIL_EQUAL)
		render.SetStencilPassOperation(STENCIL_KEEP)
		render.SetStencilFailOperation(STENCIL_KEEP)
		render.SetStencilZFailOperation(STENCIL_KEEP)
		render.DepthRange(0, 0.01)
	else
		render.DepthRange(0, 1)
		render.SetStencilWriteMask(255)
		render.SetStencilEnable(false)
	end
end

-- The wound of one body: its points, each with the bones that carry the clothes there, and which of
-- them make the hole, its walls, the lip with the rags and the blood in the cloth. The meshes are
-- made out of that again whenever the body has bent (Bend).
local function Build(W)
	W.pts, W.list = {}, {}
	local tris, known
	local function V(x, y, z, nx, ny, nz, u, v, tx, ty)
		local key = known and x .. "|" .. y .. "|" .. z .. "|" .. u .. "|" .. v
		local p = key and known[key]
		if not p then
			local l = sqrt(nx * nx + ny * ny + nz * nz)
			p = { x = x, y = y, z = z, nx = nx / l, ny = ny / l, nz = nz / l, hold = Hold(W.fit, x, y), pos = Vector(x, y, z), normal = Vector(nx / l, ny / l, nz / l), u = u, v = v, userdata = { tx or 1, ty or 0, 0, 1 } }
			W.pts[#W.pts + 1] = p
			if key then known[key] = p end
		end
		tris[#tris + 1] = p
	end
	local function Begin(name, mat) tris, known = {}, {} W.list[#W.list + 1] = { name, mat, tris } end

	Begin("hole", WHITE)
	if W.cut then
		-- (across it from edge to edge, the ribs stand out further than the belly)
		for i = 0, N / 2 - 1 do
			local a, b, c, d = W.at[i], W.at[i + 1], W.at[N - i - 1], W.at[(N - i) % N]
			local m, n = max(a.z, d.z, W.F(a.cx, a.cy)) + 0.75, max(b.z, c.z, W.F(b.cx, b.cy)) + 0.75
			local function Side(p, q)
				V(p.x, p.y, p.z + 0.6, 0, 0, 1, 0, 0) V(a.cx, a.cy, m, 0, 0, 1, 0, 0) V(b.cx, b.cy, n, 0, 0, 1, 0, 0)
				V(p.x, p.y, p.z + 0.6, 0, 0, 1, 0, 0) V(b.cx, b.cy, n, 0, 0, 1, 0, 0) V(q.x, q.y, q.z + 0.6, 0, 0, 1, 0, 0)
			end
			Side(a, b) Side(d, c)
		end
	else
		for i = 0, N - 1 do
			local a, b = W.at[i], W.at[(i + 1) % N]
			V(0, 0, W.mid + 1.1, 0, 0, 1, 0, 0) -- (over the creases of the clothes)
			V(a.x, a.y, a.z + 0.6, 0, 0, 1, 0, 0)
			V(b.x, b.y, b.z + 0.6, 0, 0, 1, 0, 0)
		end
	end

	Begin("walls", IN)
	local DEEP, OUTER = { [0] = -0.4, 0.8, 2.2, 3.6, 4.6 }, { [0] = 1.04, 1.12, 1.08, 0.92, 0.6 }
	-- (between the ribs it is not as deep as in the belly)
	local function Deep(p) return p.t and Lerp(math.Clamp((p.cy - 3) / 6, 0, 1), 0.95, 0.42) or 1 end
	local function In(i, k)
		local p = W.at[i % N]
		local t, o = k / 4, OUTER[k]
		local ax, ay = cos(p.a), sin(p.a)
		V(p.cx + (p.x - p.cx) * o, p.cy + (p.y - p.cy) * o, (W.cut and p.z or Lerp(t, p.z, W.mid)) - DEEP[k] * Deep(p), -ax, -ay, 0.35 + t, i / N * (W.cut and 5 or 2), 0.02 + t * 0.9, -ay, ax)
	end
	for k = 0, 3 do
		for i = 0, N - 1 do
			In(i, k) In(i, k + 1) In(i + 1, k + 1)
			In(i, k) In(i + 1, k + 1) In(i + 1, k)
		end
	end
	for i = 0, N - 1 do
		local p, q = W.at[i], W.at[(i + 1) % N]
		if W.cut then
			local function Floor(o) V(o.cx, o.cy, W.F(o.cx, o.cy) - 4.7 * Deep(o), 0, 0, 1, 0.5, 0.97) end
			In(i, 4) Floor(p) In(i + 1, 4)
			In(i + 1, 4) Floor(p) Floor(q)
		else
			In(i, 4)
			V(0, 0, W.mid - 4.7, 0, 0, 1, 0.5, 0.97)
			In(i + 1, 4)
		end
	end

	-- the edge itself, folded in a little, then the lip, then the blood in the cloth
	Begin("lip", RIM)
	local LIFT, ACROSS = { 0.5, 0.6, 0.22 }, { 0.12, 0.3, 0.97 }
	local function Lip(i, k)
		local n = i % N
		local p = W.at[n]
		local ax, ay = cos(p.a), sin(p.a)
		local along = i / N * (W.cut and 5 or 2)
		if k == 0 then
			V(p.cx + (p.x - p.cx) * 0.95, p.cy + (p.y - p.cy) * 0.95, p.z - 0.5, -ax, -ay, 0.6, along, 0, -ay, ax)
		else
			local c = W.rim[n][k]
			local o = k == 2 and 0.5 or 0
			V(c.x, c.y, c.z + LIFT[k], ax * o, ay * o, 1, along, ACROSS[k], -ay, ax)
		end
	end
	for i = 0, N - 1 do
		for k = 0, 2 do
			Lip(i, k) Lip(i, k + 1) Lip(i + 1, k + 1)
			Lip(i, k) Lip(i + 1, k + 1) Lip(i + 1, k)
		end
	end
	for n, f in ipairs(W.flaps) do
		local p, q, ox, oy, len, lift, drop = f[1], f[2], f[3], f[4], f[5], f[6], f[7]
		local u = n * 0.19
		local a = { p.x, p.y, p.z + 0.3, u, 0.05 }
		local b = { q.x, q.y, q.z + 0.3, u + 0.05, 0.05 }
		local c = { p.x + ox * len * 0.55, p.y + oy * len * 0.55, p.z + 0.3 + lift, u + 0.005, 0.2 }
		local d = { q.x + ox * len * 0.5, q.y + oy * len * 0.5, q.z + 0.3 + lift, u + 0.045, 0.2 }
		local e = { (p.x + q.x) * 0.5 + ox * len, (p.y + q.y) * 0.5 + oy * len + drop, (p.z + q.z) * 0.5 + 0.3 + lift * 0.35, u + 0.025, 0.3 }
		for _, v in ipairs({ a, b, d, a, d, c, c, d, e }) do V(v[1], v[2], v[3], ox * 0.4, oy * 0.4, 1, v[4], v[5]) end
	end

	-- the clothes round it, soaked, with the blood running down them: laid on the body like a cloth
	if not STAIN:IsError() then
		Begin("stain", STAIN)
		local G, WIDE = 12, 17 * W.small
		local HIGH, UPTO = W.cut and 25 or WIDE, W.cut and 3 or -1
		local pts = {}
		for i = 0, G do
			pts[i] = {}
			for j = 0, G do
				local x, y = (i / G - 0.5) * WIDE, (0.5 - j / G) * HIGH + UPTO
				pts[i][j] = { x, y, W.F(x, y) + 0.26, -2 * W.C[3] * x, -W.C[2] }
			end
		end
		local function Dot(i, j)
			local p = pts[i][j]
			V(p[1], p[2], p[3], p[4], p[5], 1, i / G, j / G, 1, 0)
		end
		for i = 0, G - 1 do
			for j = 0, G - 1 do
				Dot(i, j) Dot(i, j + 1) Dot(i + 1, j + 1)
				Dot(i, j) Dot(i + 1, j + 1) Dot(i + 1, j)
			end
		end
	end
	-- which bones there are, and the points that tell whether the body has bent
	W.bones = {}
	for _, p in ipairs(W.pts) do for i = 1, #p.hold, 2 do W.bones[p.hold[i]] = true end end
	W.probe = {}
	for _, q in ipairs({ { 0, 0 }, { -6, 0 }, { 6, 0 }, { 0, -6 }, { 0, W.cut and 11 or 6 }, { -5, 5 }, { 5, 5 } }) do
		local z = W.F(q[1], q[2])
		W.probe[#W.probe + 1] = { x = q[1], y = q[2], z = z, hold = Hold(W.fit, q[1], q[2]), was = Vector(1e6, 0, 0) }
	end
	W.F = nil
end

-- the clothes bend over the hips, the spine and the ribs, and the wound is a part of them: every point
-- goes where the skin under it goes
local FROM = Matrix({ { 0, 1, 0, MID }, { 0, 0, 1, 0 }, { 1, 0, 0, 0 }, { 0, 0, 0, 1 } }) -- (x right, y up, z out: into the bone)
local rel = {}
local function Bent(p)
	local h, x, y, z = p.hold, p.x, p.y, p.z
	local X, Y, Z = 0, 0, 0
	for i = 1, #h, 2 do
		local r, w = rel[h[i]], h[i + 1]
		if r then
			X = X + (r[1] * x + r[2] * y + r[3] * z + r[4]) * w
			Y = Y + (r[5] * x + r[6] * y + r[7] * z + r[8]) * w
			Z = Z + (r[9] * x + r[10] * y + r[11] * z + r[12]) * w
		else X, Y, Z = X + x * w, Y + y * w, Z + z * w end
	end
	return X, Y, Z
end

local function Bend(W, ent, M, near)
	local frame, now = FrameNumber(), RealTime()
	if W.frame == frame or W.lip and now - (W.bentAt or 0) < (near and 0.025 or 0.1) then return end
	W.frame = frame
	local back = M:GetInverseTR()
	for b in pairs(W.bones) do
		local m, t = ent:GetBoneMatrix(b), W.fit.turn[b]
		local r = rel[b] or {}
		rel[b] = m and t and r or nil
		if m and t then
			local q = back * m * t * FROM
			r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9], r[10], r[11], r[12] = q:Unpack()
		end
	end
	local far, allow = 0, near and 0.03 or 0.25
	for _, p in ipairs(W.probe) do
		p.X, p.Y, p.Z = Bent(p)
		local dx, dy, dz = p.X - p.was.x, p.Y - p.was.y, p.Z - p.was.z
		far = max(far, dx * dx + dy * dy + dz * dz)
	end
	if far < allow then return end
	W.bentAt = now
	for _, p in ipairs(W.probe) do p.was:SetUnpacked(p.X, p.Y, p.Z) end
	-- (how far the middle of it has gone, for what hangs out of it)
	local c = W.probe[1]
	W.gone = Vector(c.X - c.x, c.Y - c.y, c.Z - c.z)
	for _, p in ipairs(W.pts) do
		p.pos:SetUnpacked(Bent(p))
		-- the way it faces: as the bone does that carries most of it
		local h, r, best = p.hold, nil, 0
		for i = 1, #h, 2 do if h[i + 1] > best then r, best = rel[h[i]], h[i + 1] end end
		if r then p.normal:SetUnpacked(r[1] * p.nx + r[2] * p.ny + r[3] * p.nz, r[5] * p.nx + r[6] * p.ny + r[7] * p.nz, r[9] * p.nx + r[10] * p.ny + r[11] * p.nz) end
	end
	for _, l in ipairs(W.list) do
		if W[l[1]] then W[l[1]]:Destroy() end
		local m = Mesh(l[2])
		m:BuildFromTriangles(l[3])
		W[l[1]] = m
	end
end

-- where the middle of the wound is now, as far as the body has bent it away from its bone
function L.Gone(S, out, up, right)
	local g = S.shape and S.shape.gone
	return g and right * g.x + up * g.y + out * g.z or nil
end

function L.Free(S)
	local W = S.shape
	S.shape = nil
	if not W or not W.list then return end
	for _, l in ipairs(W.list) do if W[l[1]] then W[l[1]]:Destroy() end end
end
local M, H = Matrix(), Matrix()
function L.Draw(S, ent, pos, out, up, right, near)
	if S.shape == nil then
		S.shape = Shape(S, ent) or false
		if S.shape then Build(S.shape) end
	end
	local W = S.shape
	if not W then return false end
	-- pos is out on the skin already: back to the bone's own line
	M:Identity()
	M:SetForward(right)
	M:SetRight(up * -1)
	M:SetUp(out)
	M:SetTranslation(pos - out * (S.deep or 6))
	Bend(W, ent, M, near)
	if not W.lip then return false end

	-- 0  the blood in the clothes. It runs down them for a quarter of a minute
	if W.stain then
		local age = CurTime() - (S.at or 0)
		local clip = age < 15
		local was
		if clip then
			local k = age / 15
			was = render.EnableClipping(true)
			render.PushCustomClipPlane(up, up:Dot(pos) - (1.5 + 8.5 * (1 - (1 - k) * (1 - k))))
		end
		-- (a hair in front of the cloth it lies on)
		render.DepthRange(0, 0.9999)
		render.SetMaterial(STAIN)
		cam.PushModelMatrix(M)
		W.stain:Draw()
		cam.PopModelMatrix()
		render.DepthRange(0, 1)
		if clip then
			render.PopCustomClipPlane()
			render.EnableClipping(was)
		end
	end

	-- 1  where the hole can be seen
	render.ClearStencil()
	render.SetStencilEnable(true)
	render.SetStencilWriteMask(255)
	render.SetStencilTestMask(255)
	render.SetStencilReferenceValue(1)
	render.SetStencilCompareFunction(STENCIL_ALWAYS)
	render.SetStencilPassOperation(STENCIL_REPLACE)
	render.SetStencilFailOperation(STENCIL_KEEP)
	render.SetStencilZFailOperation(STENCIL_KEEP)
	render.OverrideColorWriteEnable(true, false)
	render.SetMaterial(WHITE)
	cam.PushModelMatrix(M)
	W.hole:Draw()
	cam.PopModelMatrix()
	render.OverrideColorWriteEnable(false)

	-- 2  its walls and what lies in it
	L.Inside(true)
	render.SetMaterial(IN)
	cam.PushModelMatrix(M)
	W.walls:Draw()
	cam.PopModelMatrix()
	if near then
		H:Set(M)
		if W.gone then H:Translate(W.gone) end
		H:Translate(Vector(0, 0.2, W.mid - (W.cut and 2.9 or 3.5)))
		if W.cut then H:Scale(Vector(0.62 * W.small, 1.15, 1)) elseif W.small ~= 1 then H:Scale(Vector(W.small, W.small, 1)) end
		render.SetMaterial(ROPE)
		cam.PushModelMatrix(H)
		Heap():Draw()
		cam.PopModelMatrix()
	end
	L.Inside(false)

	-- 3  the lip and the rags
	render.SetMaterial(RIM)
	cam.PushModelMatrix(M)
	W.lip:Draw()
	cam.PopModelMatrix()
	return true
end
-- how far out of the bone the middle of the wound is
function L.Deep(ent)
	local fit = L.Fit(ent)
	local c = fit and fit.ok and Curve(fit)
	return c and c[1] or nil
end