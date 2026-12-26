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
local CELL, NU, NS, LOWU, LOWS = 0.5, 40, 36, -9, -9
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
	local grid = {}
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
				local p = { (l.x - LOWU) / CELL, (l.z - LOWS) / CELL, l.y }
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
						if f > (grid[key] or 0) then grid[key] = f end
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
				if n >= 2 then add[key] = sum / n end
			end
		end end
		for key, f in pairs(add) do grid[key] = f end
	end
	fit.grid, fit.ok = grid, next(grid) ~= nil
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

local function Shape(S, ent)
	local fit = L.Fit(ent)
	if not fit or not fit.ok then return end
	local small = ThatPlyIsFemale and ThatPlyIsFemale(ent) and 0.86 or 1
	local seed = ent:EntIndex()
	local R = function(n) return util.SharedRandom("belly" .. seed, 0, 1, n) end
	local C = Curve(fit)
	if not C then return end
	local function F(x, y)
		local z = C[1] + C[2] * y + C[3] * x * x
		return math.Clamp(Height(fit, x, y + MID) or z - 0.3, z - 0.5, z + 0.7)
	end
	local mid = F(0, 0)
	local W = { small = small, mid = mid, rim = {}, flaps = {}, F = F, C = C }
	local at = {}
	for i = 0, N - 1 do
		local a = i / N * pi * 2
		-- wide rather than high, and torn, not cut
		local r = 1 + (i % 2 == 0 and 0.13 or -0.12) * (0.4 + R(i)) + 0.16 * sin(a * 3 + seed) * R(99)
		local x, y = cos(a) * 4.5 * small * r, sin(a) * 3.7 * small * r
		at[i] = { x = x, y = y, z = F(x, y) or mid - 0.8, a = a }
		local ox, oy = x * (1.24 + 0.1 * R(i + 40)), y * (1.26 + 0.1 * R(i + 40))
		local fx, fy = x * 1.95, y * 1.9
		W.rim[i] = {
			at[i],
			{ x = ox, y = oy, z = (F(ox, oy) or at[i].z - 0.3) },
			{ x = fx, y = fy, z = (F(fx, fy) or (F(ox, oy) or at[i].z) - 0.9) },
		}
	end
	W.at = at
	for i = 1, 13 do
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

-- the wound of one body as three meshes, made once: where the hole is, its walls, its lip with the rags
local function Build(W)
	local tris
	local function V(x, y, z, nx, ny, nz, u, v, tx, ty)
		local l = sqrt(nx * nx + ny * ny + nz * nz)
		tris[#tris + 1] = { pos = Vector(x, y, z), normal = Vector(nx / l, ny / l, nz / l), u = u, v = v, userdata = { tx or 1, ty or 0, 0, 1 } }
	end
	local function Done(mat)
		local m = Mesh(mat)
		m:BuildFromTriangles(tris)
		return m
	end

	tris = {}
	for i = 0, N - 1 do
		local a, b = W.at[i], W.at[(i + 1) % N]
		V(0, 0, W.mid + 1.1, 0, 0, 1, 0, 0) -- (over the creases of the clothes)
		V(a.x, a.y, a.z + 0.6, 0, 0, 1, 0, 0)
		V(b.x, b.y, b.z + 0.6, 0, 0, 1, 0, 0)
	end
	W.hole = Done(WHITE)

	tris = {}
	local DEEP, OUTER = { [0] = -0.4, 0.8, 2.2, 3.6, 4.6 }, { [0] = 1.04, 1.12, 1.08, 0.92, 0.6 }
	local function In(i, k)
		local p = W.at[i % N]
		local t, o = k / 4, OUTER[k]
		local ax, ay = cos(p.a), sin(p.a)
		V(p.x * o, p.y * o, Lerp(t, p.z, W.mid) - DEEP[k], -ax, -ay, 0.35 + t, i / N * 2, 0.02 + t * 0.9, -ay, ax)
	end
	for k = 0, 3 do
		for i = 0, N - 1 do
			In(i, k) In(i, k + 1) In(i + 1, k + 1)
			In(i, k) In(i + 1, k + 1) In(i + 1, k)
		end
	end
	for i = 0, N - 1 do
		In(i, 4)
		V(0, 0, W.mid - 4.7, 0, 0, 1, 0.5, 0.97)
		In(i + 1, 4)
	end
	W.walls = Done(IN)

	-- the edge itself, folded in a little, then the lip, then the blood in the cloth
	tris = {}
	local LIFT, ACROSS = { 0.5, 0.6, 0.22 }, { 0.12, 0.3, 0.97 }
	local function Lip(i, k)
		local n = i % N
		local p = W.at[n]
		local ax, ay = cos(p.a), sin(p.a)
		if k == 0 then
			V(p.x * 0.95, p.y * 0.95, p.z - 0.5, -ax, -ay, 0.6, i / N * 2, 0, -ay, ax)
		else
			local c = W.rim[n][k]
			local o = k == 2 and 0.5 or 0
			V(c.x, c.y, c.z + LIFT[k], ax * o, ay * o, 1, i / N * 2, ACROSS[k], -ay, ax)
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
	W.lip = Done(RIM)

	-- the clothes round it, soaked, with the blood running down them: laid on the body like a cloth
	if STAIN:IsError() then return end
	tris = {}
	local G, WIDE = 16, 17 * W.small
	local pts = {}
	for i = 0, G do
		pts[i] = {}
		for j = 0, G do
			local x, y = (i / G - 0.5) * WIDE, (0.5 - j / G) * WIDE - 1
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
	W.stain = Done(STAIN)
	W.F = nil
end

function L.Free(S)
	local W = S.shape
	S.shape = nil
	if not W or not W.hole then return end
	W.hole:Destroy() W.walls:Destroy() W.lip:Destroy()
	if W.stain then W.stain:Destroy() end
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
		H:Translate(Vector(0, 0.2, W.mid - 3.5))
		if W.small ~= 1 then H:Scale(Vector(W.small, W.small, 1)) end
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