-- Rolling up a sleeve: the left one of whatever the player wears.
--
-- The sleeve is part of the body's model and cannot be moved by itself. While it is up, the
-- forearm and the hand of the body are made thin, and drawn again here:
--   the sleeve   the same triangles, cut off where it is rolled up to
--   the cuff     what is rolled up, laid over itself in a flat band, in the cloth of that sleeve
--   the arm      a forearm (muscles, wrist bone, veins) that grows out of the player's own wrist
--                and has the skin of their own hand. (Not the skin next to the sleeve: every sheet of
--                clothes has a black shadow painted there. A clean bit of the hand is looked for, and
--                laid over that shadow too)
--   the hand     a copy of the body with nothing but the hand to be seen, so that skin and gloves
--                look exactly as they always do
-- Models without a sleeve of their own (bare arms, gloves in one piece) are left alone.
--
-- hg.Sleeve.AfterIK(ply, k)               k: how far up (0..1), before the body is drawn
-- hg.Sleeve.Draw(ply, k, twist, pull)     degrees the hand has turned the cloth, how hard it drags

hg = hg or {}
hg.Sleeve = hg.Sleeve or {}
local SL = hg.Sleeve

local sin, cos, clamp, pi, min, max, sqrt, abs, floor, exp = math.sin, math.cos, math.Clamp, math.pi, math.min, math.max, math.sqrt, math.abs, math.floor, math.exp
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function L(k, a, b) return a + (b - a) * k end

local SEG = 32 -- round the arm
local TOP = 0.27 -- how far up it is rolled, as a part of the forearm from the elbow
local PRE = "ValveBiped.Bip01_L_"
local ARM = { [PRE .. "Forearm"] = 1, [PRE .. "Ulna"] = 1, [PRE .. "Wrist"] = 1, [PRE .. "Elbow"] = 1 }
local cache = {}

-- what the player has on: the number util.GetModelMeshes wants for it, and the one for the same
-- clothes with bare hands. Gloves are parts of the body's model that take the place of the hand
local HANDS = { hands = true, gloves = true, gloves2 = true }
local function Outfit(ply)
	local worn, bare, stride = 0, 0, 1
	for i = 0, (ply:GetNumBodyGroups() or 0) - 1 do
		local v = (ply:GetBodygroup(i) or 0) * stride
		worn = worn + v
		if v > 0 and not HANDS[string.lower(ply:GetBodygroupName(i) or "")] then bare = bare + v end
		stride = stride * max(ply:GetBodygroupCount(i) or 1, 1)
	end
	return worn, bare
end
local function Meshes(mdl, mask)
	if hg.ModelMeshes then return hg.ModelMeshes(mdl, mask) end
	return util.GetModelMeshes(mdl, 0, mask)
end

---------------------------------------------------------------------------
-- measuring. All of it in the forearm's own space: x from the elbow to the hand
---------------------------------------------------------------------------
-- from the middle of the arm straight out: the outermost skin in that direction.
-- gives back how far, and the triangle
local function Cast(part, x, cy, cz, a)
	local dy, dz = cos(a), sin(a)
	local best, at
	local v, ix = part.v, part.i
	for t = 1, #ix - 2, 3 do
		local A, B, C = v[ix[t]], v[ix[t + 1]], v[ix[t + 2]]
		if min(A.x, B.x, C.x) <= x and max(A.x, B.x, C.x) >= x then
			local e1x, e1y, e1z, e2x, e2y, e2z = B.x - A.x, B.y - A.y, B.z - A.z, C.x - A.x, C.y - A.y, C.z - A.z
			local px, py, pz = dy * e2z - dz * e2y, dz * e2x, -dy * e2x
			local det = e1x * px + e1y * py + e1z * pz
			if abs(det) > 1e-7 then
				local tx, ty, tz = x - A.x, cy - A.y, cz - A.z
				local p = (tx * px + ty * py + tz * pz) / det
				if p > -0.001 and p < 1.001 then
					local qx, qy, qz = ty * e1z - tz * e1y, tz * e1x - tx * e1z, tx * e1y - ty * e1x
					local q = (dy * qy + dz * qz) / det
					if q > -0.001 and p + q < 1.001 then
						local r = (e2x * qx + e2y * qy + e2z * qz) / det
						if r > 0.05 and (not best or r > best) then best, at = r, t end
					end
				end
			end
		end
	end
	return best, at
end

-- the picture on a little patch round x and a: u and v there, and how they go on along x and round a.
-- (every patch goes by one triangle, so a seam in the picture never lies across it)
local function Patch(part, x, cy, cz, a)
	local r, t = Cast(part, x, cy, cz, a)
	if not r then return end
	local P, U, V = {}, {}, {}
	for k = 0, 2 do
		local c = part.v[part.i[t + k]]
		local b = math.atan2(c.z - cz, c.y - cy) - a
		b = (b + pi) % (2 * pi) - pi
		P[k], U[k], V[k] = { c.x - x, b }, c.u, c.v
	end
	local ax, ay, bx, by = P[1][1] - P[0][1], P[1][2] - P[0][2], P[2][1] - P[0][1], P[2][2] - P[0][2]
	local det = ax * by - bx * ay
	if abs(det) < 0.002 then return end
	local function Flat(q)
		local d1, d2 = q[1] - q[0], q[2] - q[0]
		local gx, ga = (d1 * by - d2 * ay) / det, (d2 * ax - d1 * bx) / det
		return q[0] - gx * P[0][1] - ga * P[0][2], gx, ga
	end
	local u, ux, ua = Flat(U)
	local w, vx, va = Flat(V)
	return { u = u, ux = ux, ua = ua, v = w, vx = vx, va = va }, r
end

-- a table of numbers over x, smooth in between
local function Curve(t, x)
	if x <= t[1][1] then return t[1][2] end
	for i = 2, #t do
		if x <= t[i][1] then return L(E((x - t[i - 1][1]) / (t[i][1] - t[i - 1][1])), t[i - 1][2], t[i][2]) end
	end
	return t[#t][2]
end
-- half as wide and half as thick as this, by how far from the wrist (0) to the elbow (1).
-- times the wrist
local WIDE = { { 0.03, 1.08 }, { 0.14, 1.05 }, { 0.3, 1.24 }, { 0.46, 1.5 }, { 0.62, 1.64 }, { 0.8, 1.6 }, { 1, 1.45 } }
local THICK = { { 0.03, 0.82 }, { 0.14, 0.85 }, { 0.3, 1.03 }, { 0.46, 1.25 }, { 0.62, 1.4 }, { 0.8, 1.42 }, { 1, 1.34 } }
local function Bell(x, w) x = x / w return exp(-x * x) end
local function Turn(a, b) return (a - b + pi) % (2 * pi) - pi end
local rad = math.rad

-- a: round the arm, 0 the thumb's side, 90 degrees the inside. gives back the radius
local function Anatomy(f, a, wr, fit)
	local w, t = Curve(WIDE, f) * wr, Curve(THICK, f) * wr
	w, t = L(Bell(f - 0.7, 0.45), w, w * fit), L(Bell(f - 0.7, 0.45), t, t * fit)
	local c, s = cos(a) / w, sin(a) / t
	local r = 1 / sqrt(c * c + s * s)
	local belly = Bell(f - 0.64, 0.24)
	-- the long muscle on the thumb's side, the two on the inside with a hollow between them, the outside
	r = r * (1 + 0.085 * Bell(Turn(a, rad(28)), 0.5) * Bell(f - 0.7, 0.26) + 0.075 * Bell(Turn(a, rad(132)), 0.55) * belly
		- 0.05 * Bell(Turn(a, rad(80)), 0.24) * belly + 0.05 * Bell(Turn(a, rad(-95)), 0.6) * Bell(f - 0.6, 0.3))
	-- two sinews at the wrist, and the knob of bone on the outer edge
	r = r * (1 + 0.05 * (Bell(Turn(a, rad(80)), 0.13) + Bell(Turn(a, rad(104)), 0.12)) * Bell(f - 0.17, 0.13) + 0.13 * Bell(Turn(a, rad(-142)), 0.42) * Bell(f - 0.085, 0.055))
	return r
end

-- a qamis is worn over the shirt, a model of its own (new_appearance/cl_cloth.lua): then it is that sleeve
-- which is rolled up. What somebody has on is noted down whenever it is drawn
local over = setmetatable({}, { __mode = "k" })
local function Over(ply)
	local o = over[ply]
	return o and CurTime() - o.at < 0.5 and IsValid(o.model) and o or nil
end

local Build
-- is there a sleeve to roll up at all
function SL.Has(ply) return Build(ply) and true or false end
function Build(ply)
	local mdl = ply:GetModel() or ""
	local worn, bare = Outfit(ply)
	local o = Over(ply)
	local id = mdl .. "|" .. worn .. (o and "|" .. o.path or "")
	local d = cache[id]
	if d ~= nil then return d end
	cache[id] = false
	local fore, hand = ply:LookupBone(PRE .. "Forearm"), ply:LookupBone(PRE .. "Hand")
	if not fore or not hand then return false end
	-- (the arm and the skin are measured without the gloves: most of them have no hand inside)
	local meshes, bind = Meshes(mdl, bare)
	if not meshes or not bind or not bind[fore] or not bind[hand] then return false end
	local M = bind[fore].matrix
	local Mi = M:GetInverse()
	if not Mi then return false end
	local zero = M * vector_origin
	local len = ply:BoneLength(hand)
	if not len or len < 6 then return false end

	-- how much of a corner hangs on the forearm, on the hand
	local names = {}
	local G -- (of another model: which bone of the body each of its bones is, and how those were bound)
	local function Weights(v)
		local a, h, f = 0, 0, 0
		for _, w in ipairs(v.weights or {}) do
			local n = G and (G.names[w.bone] or "") or names[w.bone]
			if not n then n = ply:GetBoneName(w.bone) or "" names[w.bone] = n end
			if ARM[n] then a = a + w.weight elseif n == PRE .. "Hand" then h = h + w.weight elseif string.find(n, "_L_Finger", 1, true) then f = f + w.weight end
		end
		return a, h, f
	end

	local best, bestN, skin, skinN
	for _, m in ipairs(meshes) do
		local na, nh = 0, 0
		for t = 1, #m.triangles - 2, 3 do
			local a, h, f = Weights(m.triangles[t])
			if a > 0.4 then na = na + 1 end
			if h + f > 0.5 then nh = nh + 1 end
		end
		if na > (bestN or 0) then best, bestN = m, na end
		if nh > (skinN or 0) then skin, skinN = m, nh end
	end
	-- no sleeve, or the arm and the hand are one piece
	if not best or not skin or bestN < 40 or skinN < 20 or best == skin then return false end

	d = { len = len, cloth = best.material, skin = skin.material, bones = {} }
	local boneAt = {}
	-- corners once each, with their place on every bone they hang on
	local function Take(m, want)
		local part = { v = {}, i = {} }
		local bind, M = G and G.bind or bind, G and G.M or M
		local seen = {}
		for t = 1, #m.triangles - 2, 3 do
			local ok = false
			for k = 0, 2 do if want(Weights(m.triangles[t + k])) then ok = true break end end
			if ok then
				for k = 0, 2 do
					local v = m.triangles[t + k]
					local key = string.format("%.3f %.3f %.3f %.4f %.4f", v.pos.x, v.pos.y, v.pos.z, v.u, v.v)
					local at = seen[key]
					if not at then
						local p = M * v.pos
						local e = { x = p.x, y = p.y, z = p.z, u = v.u, v = v.v, w = {} }
						do
							local all = 0
							for _, w in ipairs(v.weights or {}) do if w.weight > 0.01 and bind[w.bone] then all = all + w.weight end end
							for _, w in ipairs(v.weights or {}) do
								if w.weight > 0.01 and bind[w.bone] then
									local id = G and G.ids[w.bone] or w.bone
									local j = boneAt[id]
									if not j then j = #d.bones + 1 d.bones[j], boneAt[id] = id, j end
									local bm = bind[w.bone].matrix
									local q, qn = bm * v.pos, bm * v.normal - bm * vector_origin
									-- (they have to add up to one, or the corner flies off towards the map's middle)
									e.w[#e.w + 1] = { j, w.weight / all, q.x, q.y, q.z, qn.x, qn.y, qn.z }
								end
							end
							local _, h, f = Weights(v)
							e.h = h + f
						end
						at = #part.v + 1
						part.v[at], seen[key] = e, at
					end
					part.i[#part.i + 1] = at
				end
			end
		end
		return part
	end
	if o then
		local list, gb = util.GetModelMeshes(o.path)
		local g = { names = {}, ids = {}, bind = {} }
		for i = 0, (o.model:GetBoneCount() or 0) - 1 do
			local n = o.model:GetBoneName(i) or ""
			g.names[i], g.ids[i] = n, ply:LookupBone(n)
			-- (only what the body has as well can be followed)
			if g.ids[i] and gb then g.bind[i] = gb[i] end
			if n == PRE .. "Forearm" and gb and gb[i] then g.M = gb[i].matrix end
		end
		if list and g.M then
			G = g
			local top, topN = nil, 0
			for _, m in ipairs(list) do
				local n = 0
				for t = 1, #m.triangles - 2, 3 do if Weights(m.triangles[t]) > 0.4 then n = n + 1 end end
				if n > topN then top, topN = m, n end
			end
			if top and topN >= 40 then d.sleeve, d.garment = Take(top, function(a, h) return a + h > 0.01 end), top.material end
			G = nil
		end
	end
	d.sleeve = d.sleeve or Take(best, function(a, h) return a + h > 0.01 end)
	local palm = Take(skin, function(a, h) return a + h > 0.01 end)

	-- the sleeve: how far it goes, its middle and how wide it is
	local far, sy, sz, n = 0, 0, 0, 0
	for _, v in ipairs(d.sleeve.v) do
		far = max(far, v.x)
		if v.x > len * 0.25 and v.x < len * 0.7 then sy, sz, n = sy + v.y, sz + v.z, n + 1 end
	end
	if n == 0 or far < len * 0.7 then return false end
	d.far, d.sy, d.sz = far, sy / n, sz / n
	local r = 0
	for _, v in ipairs(d.sleeve.v) do if v.x > len * 0.25 and v.x < len * 0.7 then r = r + sqrt((v.y - d.sy) ^ 2 + (v.z - d.sz) ^ 2) end end
	d.sr = r / n

	-- where the hand comes out of the sleeve, and the outline of the wrist there
	local y0, y1, z0, z1, start = 99, -99, 99, -99, 99
	for _, v in ipairs(palm.v) do start = min(start, v.x) end
	start = max(start, len - 2)
	for _, v in ipairs(palm.v) do if v.x < start + 1.2 then y0, y1, z0, z1 = min(y0, v.y), max(y1, v.y), min(z0, v.z), max(z1, v.z) end end
	if y1 <= y0 then return false end
	local wy, wz = (y0 + y1) / 2, (z0 + z1) / 2
	local xw = start + 0.45
	local rim, sum, hits, hw, hn = {}, 0, 0, 0, 0
	for j = 0, SEG - 1 do
		local q = Cast(palm, xw, wy, wz, j / SEG * 2 * pi) or Cast(palm, xw + 0.3, wy, wz, j / SEG * 2 * pi)
		if q then rim[j], sum, hits = q, sum + q, hits + 1 end
	end
	if hits < SEG * 0.6 then return false end
	local wr = sum / hits
	for j = 0, SEG - 1 do rim[j] = clamp(rim[j] or wr, wr * 0.55, wr * 1.5) end
	for _, v in ipairs(palm.v) do if abs(v.x - xw) < 0.5 then hw, hn = hw + v.h, hn + 1 end end
	d.hw = hn > 0 and hw / hn or 0.5
	d.xw = xw

	-- which way the thumb and the inside of the arm lie
	local toHand = bind[hand].matrix * Mi
	local back = toHand:GetInverse()
	if not back then return false end
	local o = back * vector_origin
	local thumb, inside = back * Vector(0, 0, 1) - o, back * Vector(0, -1, 0) - o
	local ta = math.atan2(thumb.z, thumb.y)
	local way = (cos(ta) * inside.z - sin(ta) * inside.y) > 0 and 1 or -1
	d.ta, d.way = ta, way

	-- what moves the arm: these four, one after the other along it
	d.rel = {}
	for i, name in ipairs({ "Forearm", "Ulna", "Wrist", "Hand" }) do
		local b = ply:LookupBone(PRE .. name)
		if not b or not bind[b] then b = i == 4 and hand or fore end
		d.rel[i] = { b, bind[b].matrix * Mi }
	end

	-- the arm: rings of points, close together at the wrist. Its skin is that of the first bit of the
	-- hand, mirrored up the arm again and again: so it goes over into the hand without an edge
	local fit = clamp(d.sr * 0.86 / (1.62 * wr), 0.72, 1.06)
	local rings, x0 = {}, len * (TOP - 0.1)
	local NR = 22
	local function Radius(x, a)
		return Anatomy(clamp((len - x) / len, 0, 1), a, wr, fit)
	end
	d.Mid = function(x)
		local m = E((xw - 0.6 - x) / (len * 0.55))
		return L(m, wy, d.sy), L(m, wz, d.sz)
	end
	for i = 1, NR do
		local q = (i - 1) / (NR - 1)
		q = 1 - (1 - q) ^ 1.35
		local x = L(q, x0, xw + 0.45)
		local cy, cz = d.Mid(x)
		local ring = { x = x, p = {} }
		local near = E((x - xw + 2.6) / 2.4)
		for j = 0, SEG - 1 do
			local a = j / SEG * 2 * pi
			local an = Turn(a, ta) * way
			local rr = L(near, Radius(x, an), rim[j] * (x > xw + 0.1 and 0.95 or 0.99))
			local f = (len - x) / len
			-- the veins on the inside, faint; the skin is never one even colour
			local vein = Bell(Turn(an, rad(66 + 15 * sin(x * 0.75))), 0.13) + 0.7 * Bell(Turn(an, rad(112 - 13 * sin(x * 0.6 + 1))), 0.11)
			vein = vein * E(f / 0.12) * (1 - near * 0.6)
			local spot = 0.02 * sin(x * 2.3 + a * 2) + 0.018 * sin(x * 1.1 - a * 3 + 1)
			local crease = 0.09 * Bell(x - xw + 0.55, 0.12) * max(sin(an), 0)
			ring.p[j] = { cy + rr * cos(a), cz + rr * sin(a), 0, 0, 0, clamp(1 - 0.13 * vein - spot - crease, 0, 1), clamp(1 - 0.055 * vein - spot * 1.3 - crease * 1.15, 0, 1), clamp(1 - 0.01 * vein - spot * 1.3 - crease * 1.15, 0, 1), rr }
		end
		rings[i] = ring
	end
	for i = 1, NR do
		local A, B = rings[max(i - 1, 1)], rings[min(i + 1, NR)]
		for j = 0, SEG - 1 do
			local p, q = rings[i].p[(j + 1) % SEG], rings[i].p[(j - 1) % SEG]
			local a, b = A.p[j], B.p[j]
			-- round the arm, and along it
			local ry, rz = p[1] - q[1], p[2] - q[2]
			local lx, ly, lz = B.x - A.x, b[1] - a[1], b[2] - a[2]
			local nx, ny, nz = ry * lz - rz * ly, rz * lx, -ry * lx
			local l = sqrt(nx * nx + ny * ny + nz * nz)
			local e = rings[i].p[j]
			if l > 0 then e[3], e[4], e[5] = nx / l, ny / l, nz / l end
		end
	end
	-- the skin goes twice round the arm, and is as long as it is wide
	local around = wr * 1.2 * pi
	-- clean places on the hand to take it from: the back of it and the palm, past the painted shadow.
	-- each one the picture's four corners: middle, and half a side along the arm and round it
	d.spots = {}
	for _, x in ipairs({ 1.9, 2.3, 2.7 }) do
		for _, a in ipairs({ -110, -90, -70, 70, 90, 110 }) do
			local c = Patch(palm, xw + x, wy, wz, ta + way * rad(a))
			if c and abs(c.ux) + abs(c.vx) < 0.12 and abs(c.ua) + abs(c.va) < 0.2 then
				local h, w = 0.5, 0.75 / wr
				d.spots[#d.spots + 1] = { c.u, c.v, c.ux * h, c.vx * h, c.ua * w, c.va * w }
			end
		end
	end
	if #d.spots == 0 then return false end
	-- the start of the hand once more, with that skin over the shadow, thinner and thinner
	if worn == bare then
		local s = { v = palm.v, i = {}, t = {} }
		for t = 1, #palm.i - 2, 3 do
			local a = {}
			for k = 0, 2 do a[k] = palm.v[palm.i[t + k]] end
			if min(a[0].x, a[1].x, a[2].x) < xw + 2.9 then
				local u0
				for k = 0, 2 do
					local v = a[k]
					local u = math.atan2(v.z - wz, v.y - wy) / pi
					if u0 then u = u0 + (u - u0 + 1) % 2 - 1 else u0 = u end
					s.i[#s.i + 1] = palm.i[t + k]
					s.t[#s.t + 1] = { u, v.x / around, 1 - E((v.x - xw - 1.2) / 1.7) }
				end
			end
		end
		d.start = s
	end
	for i, ring in ipairs(rings) do ring.v = ring.x / around end
	d.arm = rings
	d.info = { wr = wr, fit = fit }

	-- the cloth: how wide the sleeve is everywhere, and the picture on it
	d.cx0, d.cstep, d.wide, d.look = len * (TOP - 0.17), 0.42, {}, {}
	local rows = max(floor((far - d.cx0) / d.cstep), 2)
	d.rows = rows
	local lastR, lastC
	for i = 0, rows do
		local x = min(d.cx0 + i * d.cstep, far - 0.12)
		local w, c = {}, {}
		for j = 0, SEG - 1 do
			local q = Cast(d.sleeve, x, d.sy, d.sz, j / SEG * 2 * pi)
			w[j] = clamp(q or lastR and lastR[j] or d.sr, d.sr * 0.6, d.sr * 1.6)
			c[j] = Patch(d.sleeve, x, d.sy, d.sz, (j + 0.5) / SEG * 2 * pi) or lastC and lastC[j] or c[j - 1]
		end
		-- (a jacket is made of few and big pieces: the band over it should not have their corners)
		for _ = 1, 3 do
			local o = {}
			for j = 0, SEG - 1 do o[j] = (w[(j - 1) % SEG] + 2 * w[j] + w[(j + 1) % SEG]) / 4 end
			w = o
		end
		for j = 0, SEG - 1 do c[j] = c[j] or c[(j + 1) % SEG] or c[(j - 1) % SEG] or { u = 0, v = 0, ux = 0, ua = 0, vx = 0, va = 0 } end
		c.x = x
		d.wide[i], d.look[i], lastR, lastC = w, c, w, c
	end

	-- what is on the hand: its own skin, or the gloves (with the skin that shows out of them)
	d.shown = { [skin.material] = true }
	local on = worn ~= bare and Meshes(mdl, worn)
	if on then
		local glove, gloveN, fingers = nil, 19, 0
		for _, m in ipairs(on) do
			if m.material ~= best.material then
				local nh = 0
				for t = 1, #m.triangles - 2, 3 do
					local a, h, f = Weights(m.triangles[t])
					if h + f > 0.5 then nh = nh + 1 end
					if f > 0.5 and m.material == skin.material then fingers = fingers + 1 end
				end
				if nh >= 8 then d.shown[m.material] = true end
				if m.material ~= skin.material and nh > gloveN then glove, gloveN = m, nh end
			end
		end
		-- where the glove ends. It was made to go into a sleeve, so that end is ragged: it gets a hem
		-- that goes round the arm over it
		local part = glove and Take(glove, function(a, h) return a + h > 0.01 end)
		local lo, xg = 99, nil
		for _, v in ipairs(part and part.v or {}) do lo = min(lo, v.x) end
		for i = 0, 24 do
			local x, hit = lo + 0.03 + i * 0.12, 0
			if not part or x > len + 1.4 then break end
			for j = 0, SEG - 1, 2 do if Cast(part, x, wy, wz, j / SEG * 2 * pi) then hit = hit + 1 end end
			if hit >= SEG * 0.42 then xg = x break end
		end
		if xg then
			local function Round(x, more)
				local r, all, n = {}, 0, 0
				for j = 0, SEG - 1 do
					local q = Cast(part, x, wy, wz, j / SEG * 2 * pi)
					if q then r[j], all, n = q, all + q, n + 1 end
				end
				if n == 0 then return end
				for j = 0, SEG - 1 do r[j] = clamp(r[j] or all / n, all / n * 0.7, all / n * 1.35) end
				for _ = 1, more do
					local o = {}
					for j = 0, SEG - 1 do o[j] = (r[(j - 1) % SEG] + 2 * r[j] + r[(j + 1) % SEG]) / 4 end
					r = o
				end
				return r
			end
			local r1, r2 = Round(xg + 0.12, 2), Round(xg + 0.6, 1)
			local w, n = 0, 0
			for _, v in ipairs(part.v) do if abs(v.x - xg) < 0.6 then w, n = w + v.h, n + 1 end end
			if r1 and r2 then
				-- (the arm goes into it, not through it)
				for _, ring in ipairs(rings) do
					for j = 0, SEG - 1 do
						local p, most = ring.p[j], r1[j] * 0.93
						if ring.x > xg - 0.25 and p[9] > most then
							local q = most / p[9]
							p[1], p[2], p[9] = wy + (p[1] - wy) * q, wz + (p[2] - wz) * q, most
						end
					end
				end
				local look = {}
				for j = 0, SEG - 1 do look[j] = Patch(part, xg + 0.4, wy, wz, (j + 0.5) / SEG * 2 * pi) or look[j - 1] end
				for j = SEG - 1, 0, -1 do look[j] = look[j] or look[j + 1] end
				if look[0] then
					d.glove = { mat = glove.material, x = xg, from = max(lo - 0.04, xg - 1.1), r1 = r1, r2 = r2, h = n > 0 and w / n or d.hw, look = look, y = wy, z = wz }
					-- (a strip of skin under it that nobody should see: only gloves without fingers show some)
					if fingers < 12 then d.shown[skin.material] = nil end
				end
			end
		end
	end
	cache[id] = d
	return d
end

-- how wide the sleeve is
function SL.Width(ply) local d = Build(ply) return d and d.sr or 2.2 end
-- how far the skin of the bare forearm is from the line of its bones, on the inside. back: units from the wrist
function SL.Inside(ply, back)
	local d = Build(ply)
	if not d then return end
	local x = d.len - back
	local ring = d.arm[1]
	for _, r in ipairs(d.arm) do if abs(r.x - x) < abs(ring.x - x) then ring = r end end
	local a = d.ta + d.way * pi / 2
	local p = ring.p[floor((a / (2 * pi) % 1) * SEG + 0.5) % SEG]
	return p[1] * cos(a) + p[2] * sin(a)
end

---------------------------------------------------------------------------
-- the materials: the ones the player has on now, lit like a model
---------------------------------------------------------------------------
local mats = {}
local function MatOf(ply, name)
	for i, m in ipairs(ply:GetMaterials()) do
		if m == name then
			local sub = ply:GetSubMaterial(i - 1)
			if sub and sub ~= "" then return sub end
			break
		end
	end
	return name
end
local function Copy(name)
	local m = mats[name]
	if m == nil then
		m = false
		local src = Material(name)
		local tex = src and not src:IsError() and src:GetTexture("$basetexture")
		if tex then
			local tint = (src:GetInt("$blendtintbybasealpha") or 0) == 1
			local a = CreateMaterial("hg_sleeve2_" .. util.CRC(name), "VertexLitGeneric", { ["$basetexture"] = tex:GetName(), ["$model"] = 1, ["$vertexcolor"] = 1, ["$nocull"] = 1, ["$halflambert"] = 1,
				["$blendtintbybasealpha"] = tint and 1 or 0, ["$color2"] = "[1 1 1]" })
			a:SetTexture("$basetexture", tex)
			m = { a, tint }
		end
		mats[name] = m
	end
	return m
end

-- the skin by itself: the cleanest of those places, side by side with its mirror image, so that it
-- can be laid as often as needed without an edge
local skins = {}
local function Quad(s, x, y, w, turnU, turnV)
	local a, b = turnU and -1 or 1, turnV and -1 or 1
	local function C(px, py, u, v)
		u, v = u * a, v * b
		return { x = px, y = py, u = s[1] + s[5] * u + s[3] * v, v = s[2] + s[6] * u + s[4] * v }
	end
	surface.DrawPoly({ C(x, y, -1, -1), C(x + w, y, 1, -1), C(x + w, y + w, 1, 1), C(x, y + w, -1, 1) })
end
local function Skin(name, d)
	-- (light and dark hands are on the same sheet, one right above the other: only v tells them apart)
	local at = d.spots[1]
	local id = name .. "|" .. #d.spots .. string.format("|%.4f|%.4f", at[1], at[2])
	local k = skins[id]
	if k == false then return end
	if not k then
		local src = Material(name)
		local tex = src and not src:IsError() and src:GetTexture("$basetexture")
		if not tex then skins[id] = false return end
		local crc = util.CRC(id)
		k = { rt = GetRenderTargetEx("hg_arm_skin_" .. crc, 128, 128, RT_SIZE_NO_CHANGE, MATERIAL_RT_DEPTH_NONE, 0, 0, IMAGE_FORMAT_RGB888) }
		k.from = CreateMaterial("hg_arm_from_" .. crc, "UnlitGeneric", { ["$basetexture"] = tex:GetName(), ["$nocull"] = 1 })
		k.from:SetTexture("$basetexture", tex)
		k.mat = CreateMaterial("hg_arm_mat_" .. crc, "VertexLitGeneric", { ["$basetexture"] = k.rt:GetName(), ["$model"] = 1, ["$vertexcolor"] = 1, ["$nocull"] = 1, ["$halflambert"] = 1 })
		k.over = CreateMaterial("hg_arm_over_" .. crc, "VertexLitGeneric", { ["$basetexture"] = k.rt:GetName(), ["$model"] = 1, ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$decal"] = 1, ["$halflambert"] = 1 })
		k.mat:SetTexture("$basetexture", k.rt)
		k.over:SetTexture("$basetexture", k.rt)
		skins[id] = k
	end
	-- (again every now and then: changing the window empties it)
	if not k.at or RealTime() - k.at > 5 and (k.seen or 0) < FrameNumber() - 30 then
		k.at = RealTime()
		render.PushRenderTarget(k.rt)
		render.OverrideAlphaWriteEnable(true, false)
		cam.Start2D()
		surface.SetDrawColor(255, 255, 255, 255)
		surface.SetMaterial(k.from)
		if not k.best then
			-- as bright and as even as possible
			render.Clear(0, 0, 0, 255)
			for i, s in ipairs(d.spots) do Quad(s, (i - 1) % 6 * 20, floor((i - 1) / 6) * 20, 20) end
			render.CapturePixels()
			local top
			for i in ipairs(d.spots) do
				local x, y, sum, sq, n = (i - 1) % 6 * 20, floor((i - 1) / 6) * 20, 0, 0, 0
				local mr, mg, mb = 0, 0, 0
				for px = 2, 17, 3 do
					for py = 2, 17, 3 do
						local r, g, b = render.ReadPixel(x + px, y + py)
						local q = (r or 0) * 0.5 + (g or 0) * 0.35 + (b or 0) * 0.15
						sum, sq, n = sum + q, sq + q * q, n + 1
						mr, mg, mb = mr + (r or 0), mg + (g or 0), mb + (b or 0)
					end
				end
				local mid = sum / n
				local score = mid - 2 * sqrt(max(sq / n - mid * mid, 0))
				if not top or score > top then top, k.best, k.mean = score, i, { mr / n, mg / n, mb / n } end
			end
		end
		local s = d.spots[k.best] or d.spots[1]
		for x = 0, 1 do for y = 0, 1 do Quad(s, x * 64, y * 64, 64, x == 1, y == 1) end end
		-- (the blotches of one small place, seen all over an arm, look like dirt)
		if k.mean then
			surface.SetDrawColor(k.mean[1], k.mean[2], k.mean[3], 140)
			surface.DrawRect(0, 0, 128, 128)
		end
		cam.End2D()
		render.OverrideAlphaWriteEnable(false)
		render.PopRenderTarget()
	end
	k.seen = FrameNumber()
	return k
end

local function Ready(ply)
	local d = Build(ply)
	if not d then return end
	if d.garment then return d, d.garment end
	local cloth = MatOf(ply, d.cloth)
	if string.find(string.lower(cloth), "null", 1, true) then return end
	return d, cloth
end
function SL.Can(ply) return Ready(ply) and true or false end

---------------------------------------------------------------------------
-- the bones, as they are in this picture
---------------------------------------------------------------------------
local keep = {}
local function Keep(ply)
	local mdl = ply:GetModel() or ""
	local k = keep[mdl]
	if not k then
		k = { n = ply:GetBoneCount() or 0 }
		for i = 0, k.n - 1 do
			local name = ply:GetBoneName(i) or ""
			if ARM[name] or name == PRE .. "Hand" or string.find(name, "Bip01_L_Finger", 1, true) then k[#k + 1] = i end
		end
		keep[mdl] = k
	end
	return k
end

local THIN = { Forearm = 0.3, Ulna = 0.3, Wrist = 0.3, Hand = 0.12 }
function SL.AfterIK(ply, k)
	local d = k > 0.004 and Ready(ply)
	if not d then ply.hgSleeve = nil return end
	local s = { n = FrameNumber(), T = {}, all = {} }
	for j, b in ipairs(d.bones) do
		local m = ply:GetBoneMatrix(b)
		if not m then ply.hgSleeve = nil return end
		local a = m:GetAngles()
		s[j] = { m:GetTranslation(), a:Forward(), -a:Right(), a:Up() }
	end
	for i, r in ipairs(d.rel) do
		local m = ply:GetBoneMatrix(r[1])
		if not m then ply.hgSleeve = nil return end
		m = m * r[2]
		local o = m * vector_origin
		local F, Lf, U = m * Vector(1, 0, 0), m * Vector(0, 1, 0), m * Vector(0, 0, 1)
		s.T[i] = { o.x, o.y, o.z, F.x - o.x, F.y - o.y, F.z - o.z, Lf.x - o.x, Lf.y - o.y, Lf.z - o.z, U.x - o.x, U.y - o.y, U.z - o.z }
	end
	for _, b in ipairs(Keep(ply)) do
		local m = ply:GetBoneMatrix(b)
		if m then s.all[b] = Matrix(m) end
	end
	ply.hgSleeve = s
end

-- only while the body itself is drawn: whatever reads these bones in between gets them whole
hook.Add("CoolPostDrawAppearance", "hg_sleeve", function(ent, ply)
	local s = ply.hgSleeve
	if not s or ent ~= ply or s.n ~= FrameNumber() then return end
	s.whole = {}
	-- (and short: long pieces of cloth between it and the upper arm stuck out of a bent elbow)
	local el = ply:GetBoneMatrix(ply:LookupBone(PRE .. "Forearm") or -1)
	el = el and el:GetTranslation()
	for name, by in pairs(THIN) do
		local id = ply:LookupBone(PRE .. name)
		local m = id and ply:GetBoneMatrix(id)
		if m then
			s.whole[id] = Matrix(m)
			if el then m:SetTranslation(el + (m:GetTranslation() - el) * 0.2) end
			m:Scale(Vector(name == "Hand" and 0.12 or 0.2, by, by))
			ply:SetBoneMatrix(id, m)
		end
	end
	-- (the fingers too: they are on the copy)
	local hand = ply:LookupBone(PRE .. "Hand") or -1
	local gone = s.whole[hand] and ply:GetBoneMatrix(hand)
	if not gone then return end
	for _, id in ipairs(Keep(ply)) do
		if not s.whole[id] then
			local m = ply:GetBoneMatrix(id)
			if m then
				s.whole[id] = Matrix(m)
				m:SetTranslation(gone:GetTranslation())
				m:Scale(Vector(0.02, 0.02, 0.02))
				ply:SetBoneMatrix(id, m)
			end
		end
	end
end)
hook.Add("PostDrawAppearance", "hg_sleeve", function(ent, ply)
	local s = ply.hgSleeve
	if not s or not s.whole or ent ~= ply then return end
	for id, m in pairs(s.whole) do ply:SetBoneMatrix(id, m) end
	s.whole = nil
end)

-- the garment over it goes thin in the same way, only while it is drawn
local GONE = { "Forearm", "Ulna", "Wrist", "Hand" }
local function Colour(C, ent, ply, list, part)
	local function Pick(t) return istable(t) and istable(t.colors) and t.colors[part] or nil end
	local own = ent.hgClothColors
	local n = C.Own and C.Own(ent, ply, list, part) or Pick(list) or istable(own) and own[part] or Pick(ent.PredictedAccessories) or Pick(ent:GetNetVar("Accessories"))
		or C.Default and C.Default[part] or 0xFFFFFF
	return Vector(bit.band(bit.rshift(n, 16), 255) / 255, bit.band(bit.rshift(n, 8), 255) / 255, bit.band(n, 255) / 255)
end
local mine
local function Wrap()
	local C = hg.Cloth
	if not C or not C.Draw or mine and C.Draw == mine then return end
	local old = C.Draw == C.hgSleeveDraw and C.hgSleeveOld or C.Draw
	C.hgSleeveOld = old
	C.hgSleeveDraw = function(model, dye, ent, ply, list)
		local path = IsValid(model) and string.lower(model:GetModel() or "") or ""
		if ent ~= ply or not IsValid(ply) or not string.find(path, "qamis", 1, true) then return old(model, dye, ent, ply, list) end
		local o = over[ply] or {}
		over[ply] = o
		o.at, o.path, o.model, o.color = CurTime(), path, model, Colour(C, ent, ply, list, dye[1])
		local s = ply.hgSleeve
		local thin = s and FrameNumber() - s.n <= 1
		if thin then
			-- (its bones are laid out anew whenever it is drawn: this comes right after that)
			if not model.hgSleeveBones then
				model.hgSleeveBones = true
				model:AddCallback("BuildBonePositions", function(self)
					if not self.hgSleeveThin then return end
					for _, name in ipairs(GONE) do
						local id = self:LookupBone(PRE .. name)
						local m = id and self:GetBoneMatrix(id)
						if m then
							m:Scale(Vector(name == "Hand" and 0.3 or 1, 0.16, 0.16))
							self:SetBoneMatrix(id, m)
						end
					end
				end)
			end
			model.hgSleeveThin = true
			model:InvalidateBoneCache()
			model:SetupBones()
		end
		old(model, dye, ent, ply, list)
		if thin then
			model.hgSleeveThin = nil
			model:InvalidateBoneCache()
			model:SetupBones()
		end
	end
	mine = C.hgSleeveDraw
	C.Draw = mine
end
Wrap()
hook.Add("InitPostEntity", "hg_sleeve", Wrap)
timer.Create("hg_sleeve_wrap", 5, 0, Wrap)

---------------------------------------------------------------------------
-- the hand: the same body once more, everything else of it is a point inside the wrist
---------------------------------------------------------------------------
local NONE = "engine/occlusionproxy"
local copies = setmetatable({}, { __mode = "k" })
timer.Create("hg_sleeve_hands", 2, 0, function()
	for ply, c in pairs(copies) do
		if not IsValid(ply) or not IsValid(c) or CurTime() - (c.hgUsed or 0) > 2 then SafeRemoveEntity(c) copies[ply] = nil end
	end
end)
local function Hand(ply, d, s)
	local mdl = ply:GetModel()
	local c = copies[ply]
	if IsValid(c) and c:GetModel() ~= mdl then c:Remove() c = nil end
	if not IsValid(c) then
		c = ClientsideModel(mdl, RENDERGROUP_OTHER)
		if not IsValid(c) then return end
		c:SetNoDraw(true)
		c:SetLOD(0)
		c:AddCallback("BuildBonePositions", function(self)
			local all, point = self.hgBones, self.hgPoint
			if not all then return end
			-- (writing one the model has left out is an error)
			for i = 0, (self:GetBoneCount() or 0) - 1 do
				if self:GetBoneMatrix(i) then self:SetBoneMatrix(i, all[i] or point) end
			end
		end)
		c.GetPlayerColor = function() return IsValid(ply) and ply:GetPlayerColor() or Vector(1, 1, 1) end
		copies[ply] = c
	end
	c.hgUsed = CurTime()
	for i = 0, (ply:GetNumBodyGroups() or 0) - 1 do
		local v = ply:GetBodygroup(i)
		if c:GetBodygroup(i) ~= v then c:SetBodygroup(i, v) end
	end
	if c:GetSkin() ~= ply:GetSkin() then c:SetSkin(ply:GetSkin() or 0) end
	for i, m in ipairs(ply:GetMaterials()) do
		local want = d.shown[m] and (ply:GetSubMaterial(i - 1) or "") or NONE
		if (c:GetSubMaterial(i - 1) or "") ~= want then c:SetSubMaterial(i - 1, want) end
	end
	c:SetPos(ply:GetPos())
	c:SetAngles(Angle(0, ply:EyeAngles().y, 0))
	local wrist = s.all[ply:LookupBone(PRE .. "Hand")]
	if not wrist then return end
	local point = Matrix(wrist)
	point:Scale(Vector(0.001, 0.001, 0.001))
	c.hgBones, c.hgPoint = s.all, point
	c:InvalidateBoneCache()
	c:SetupBones()
	c:DrawModel()
end

---------------------------------------------------------------------------
-- drawing it
---------------------------------------------------------------------------
local frame = {}
-- the arm's own space at x, in the world: it turns with the forearm, and towards the hand with that
local function At(d, s, x, hw)
	local f = x / d.len
	local A, B, k
	if f < 0.5 then A, B, k = s.T[1], s.T[2], clamp(f * 2, 0, 1) else A, B, k = s.T[2], s.T[3], clamp(f * 2 - 1, 0, 1) end
	local h = hw or E((x - d.xw + 1.1) / 1.1) * d.hw
	local H = s.T[4]
	for i = 1, 12 do
		local v = A[i] + (B[i] - A[i]) * k
		frame[i] = v + (H[i] - v) * h
	end
	return frame
end
local function Put(T, x, y, z)
	return Vector(T[1] + T[4] * x + T[7] * y + T[10] * z, T[2] + T[5] * x + T[8] * y + T[11] * z, T[3] + T[6] * x + T[9] * y + T[12] * z)
end
local function Way(T, x, y, z)
	local v = Vector(T[4] * x + T[7] * y + T[10] * z, T[5] * x + T[8] * y + T[11] * z, T[6] * x + T[9] * y + T[12] * z)
	v:Normalize()
	return v
end
local function V(p, n, u, v, r, g, b, al)
	mesh.Position(p) mesh.Normal(n) mesh.TexCoord(0, u, v) mesh.Color(r, g, b, al or 255) mesh.UserData(1, 0, 0, 1) mesh.AdvanceVertex()
end

-- how wide the sleeve is at x, and the picture there
local function Wide(d, x, j)
	local q = clamp((x - d.cx0) / d.cstep, 0, d.rows)
	local i = min(floor(q), d.rows - 1)
	return L(q - i, d.wide[i][j], d.wide[i + 1][j])
end
local function Look(d, x) return d.look[clamp(floor((x - d.cx0) / d.cstep + 0.5), 0, d.rows)] end

-- the rolled band from the sleeve to its edge: along it (part of its width), how far off the arm
-- (part of its thickness), how much light gets there. Below zero: under it, towards the skin
local BAND = {
	{ -0.05, 0.00, 0.80 }, { 0.00, 0.50, 0.90 }, { 0.05, 0.84, 1.00 }, { 0.13, 1.00, 1.00 }, { 0.27, 1.03, 1.00 }, { 0.42, 1.00, 1.00 }, { 0.54, 0.96, 0.98 },
	{ 0.60, 0.80, 0.80 }, { 0.62, 0.62, 0.62 }, { 0.66, 0.66, 0.92 }, { 0.78, 0.68, 1.00 }, { 0.90, 0.60, 0.98 }, { 0.97, 0.36, 0.90 }, { 1.00, 0.06, 0.72 }, { 0.97, -0.30, 0.45 }, { 0.80, -1.00, 0.22 },
}

-- the hem of a glove from the inside out: how far along it (0 its end, 1 where it lies on the glove), how
-- much wider than the glove, the light
local HEM = { { 0.10, -0.14, 0.4 }, { 0.00, -0.04, 0.6 }, { 0.00, 0.05, 0.9 }, { 0.12, 0.10, 1 }, { 0.28, 0.095, 1 }, { 0.36, 0.05, 0.78 }, { 0.44, 0.065, 1 }, { 0.75, 0.05, 1 }, { 1, -0.02, 1 } }
local function Hem(ply, d, s)
	local g = d.glove
	local m = Copy(MatOf(ply, g.mat))
	if not m then return end
	if m[2] then
		local tint = ply:GetPlayerColor()
		m[1]:SetVector("$color2", Vector(clamp(tint.x, 0.01, 1.25), clamp(tint.y, 0.01, 1.25), clamp(tint.z, 0.01, 1.25)))
	end
	local rows, to = {}, g.x + 0.6
	for i, b in ipairs(HEM) do
		local x = L(b[1], g.from, to)
		local T = At(d, s, x, L(E(b[1]), min(d.hw * 0.7, g.h), g.h))
		local up, dn = HEM[min(i + 1, #HEM)], HEM[max(i - 1, 1)]
		local slope = (up[2] - dn[2]) / max(abs((up[1] - dn[1]) * (to - g.from)), 0.03)
		local row = {}
		for j = 0, SEG - 1 do
			local a = j / SEG * 2 * pi
			local r = L(E((x - g.x - 0.1) / 0.5), g.r1[j], g.r2[j]) + b[2]
			local c, n = cos(a), sin(a)
			row[j] = { Put(T, x, g.y + r * c, g.z + r * n), Way(T, clamp(-slope, -2.5, 2.5) * (i < 3 and -1 or 1), c, n) }
		end
		-- (the glove goes on over it, turned back)
		rows[i] = { row, b[3] * 255, abs(x - g.x - 0.4) * 0.6 }
	end
	render.SetMaterial(m[1])
	local h = pi / SEG
	mesh.Begin(MATERIAL_TRIANGLES, (#HEM - 1) * SEG * 2)
	for i = 1, #HEM - 1 do
		local A, B = rows[i], rows[i + 1]
		for j = 0, SEG - 1 do
			local n, q = (j + 1) % SEG, g.look[j]
			local a, b, c, e = A[1][j], B[1][j], B[1][n], A[1][n]
			local u1, v1, u2, v2 = q.u + q.ux * A[3], q.v + q.vx * A[3], q.u + q.ux * B[3], q.v + q.vx * B[3]
			local du, dv, l1, l2 = q.ua * h, q.va * h, A[2], B[2]
			V(a[1], a[2], u1 - du, v1 - dv, l1, l1, l1) V(b[1], b[2], u2 - du, v2 - dv, l2, l2, l2) V(c[1], c[2], u2 + du, v2 + dv, l2, l2, l2)
			V(a[1], a[2], u1 - du, v1 - dv, l1, l1, l1) V(c[1], c[2], u2 + du, v2 + dv, l2, l2, l2) V(e[1], e[2], u1 + du, v1 + dv, l1, l1, l1)
		end
	end
	mesh.End()
end

-- the edge the sleeve really has where it is cut off (a bent elbow squeezes it): its middle, and how
-- far out it goes all round
local function Edge(T, x, pts)
	if #pts < 10 then return end
	local ox, oy, oz = T[1] + T[4] * x, T[2] + T[5] * x, T[3] + T[6] * x
	local ly, lz = T[7] ^ 2 + T[8] ^ 2 + T[9] ^ 2, T[10] ^ 2 + T[11] ^ 2 + T[12] ^ 2
	if ly < 0.01 or lz < 0.01 then return end
	local Y, Z = {}, {}
	local y0, y1, z0, z1 = 99, -99, 99, -99
	for i, p in ipairs(pts) do
		local dx, dy, dz = p.x - ox, p.y - oy, p.z - oz
		local y, z = (dx * T[7] + dy * T[8] + dz * T[9]) / ly, (dx * T[10] + dy * T[11] + dz * T[12]) / lz
		Y[i], Z[i], y0, y1, z0, z1 = y, z, min(y0, y), max(y1, y), min(z0, z), max(z1, z)
	end
	local cy, cz, r = (y0 + y1) / 2, (z0 + z1) / 2, {}
	for i = 1, #pts do
		local y, z = Y[i] - cy, Z[i] - cz
		local j = floor(math.atan2(z, y) / (2 * pi) * SEG + 0.5) % SEG
		r[j] = max(r[j] or 0, sqrt(y * y + z * z))
	end
	local o = {}
	for j = 0, SEG - 1 do
		local a, b = 0, 0
		while not r[(j - a) % SEG] do a = a + 1 end
		while not r[(j + b) % SEG] do b = b + 1 end
		o[j] = a + b == 0 and r[j] or L(a / (a + b), r[(j - a) % SEG], r[(j + b) % SEG])
	end
	for _ = 1, 2 do
		local q = {}
		for j = 0, SEG - 1 do q[j] = (o[(j - 1) % SEG] + 2 * o[j] + o[(j + 1) % SEG]) / 4 end
		o = q
	end
	return o, cy, cz
end
-- one of these all round, at any angle
local function Round(t, a)
	local q = (a / (2 * pi) % 1) * SEG
	local i = floor(q)
	return L(q - i, t[i % SEG], t[(i + 1) % SEG])
end

-- the corners of a part, where they are in this picture
local function Posed(s, part)
	local out = {}
	for i, v in ipairs(part.v) do
		local px, py, pz, nx, ny, nz = 0, 0, 0, 0, 0, 0
		for _, e in ipairs(v.w) do
			local m, w = s[e[1]], e[2]
			local o, F, Lf, U = m[1], m[2], m[3], m[4]
			local qx, qy, qz, ax, ay, az = e[3], e[4], e[5], e[6], e[7], e[8]
			px, py, pz = px + w * (o.x + F.x * qx + Lf.x * qy + U.x * qz), py + w * (o.y + F.y * qx + Lf.y * qy + U.y * qz), pz + w * (o.z + F.z * qx + Lf.z * qy + U.z * qz)
			nx, ny, nz = nx + w * (F.x * ax + Lf.x * ay + U.x * az), ny + w * (F.y * ax + Lf.y * ay + U.y * az), nz + w * (F.z * ax + Lf.z * ay + U.z * az)
		end
		local l = sqrt(nx * nx + ny * ny + nz * nz)
		if l > 0 then nx, ny, nz = nx / l, ny / l, nz / l end
		out[i] = { Vector(px, py, pz), Vector(nx, ny, nz), v.u, v.v, v.x }
	end
	return out
end

function SL.Draw(ply, k, twist, pull)
	local s = ply.hgSleeve
	if not s or FrameNumber() - s.n > 2 or k <= 0.004 then return end
	local d, cloth = Ready(ply)
	if not d then return end
	local mc, ms = Copy(cloth), Skin(MatOf(ply, d.skin), d)
	if not mc or not ms then return end
	twist, pull = rad(twist or 0), pull or 0

	Hand(ply, d, s)

	local cut = L(k, d.far - 0.1, d.len * TOP)
	local rest = d.far - cut
	local grown = E(rest / 1.5)
	local wide = min(rest * 0.92 + 0.05, 0.85 + 0.13 * rest)
	local thick = (0.12 + 0.03 * rest) * grown * (1 + 0.18 * pull)

	-- the light on it
	local here = Put(At(d, s, d.len * 0.6), d.len * 0.6, d.sy, d.sz)
	s.lit = s.lit or {}
	if hg.Wraps and hg.Wraps.Light then hg.Wraps.Light(here, 1, 1.6, s.lit) end

	-- the bare arm, from under the band into the hand
	render.SetMaterial(ms.mat)
	local arm, first = d.arm, 1
	-- (it comes out from under the band: before that a bent elbow would push it through the squeezed sleeve)
	local begin = grown < 0.02 and cut - 0.2 or cut + wide * 0.74
	while first < #arm - 1 and arm[first + 1].x < begin do first = first + 1 end
	local prev
	mesh.Begin(MATERIAL_TRIANGLES, (#arm - first) * SEG * 2)
	for i = first, #arm do
		local ring = arm[i]
		local rx, q, after = ring.x, 0, arm[i + 1]
		if i == first and after and rx < begin then q = clamp((begin - rx) / (after.x - rx), 0, 1) rx = L(q, rx, after.x) end
		local T = At(d, s, rx)
		-- (in the shadow of the cloth)
		local shade = 0.42 + 0.58 * E((rx - cut - wide * 0.86) / 0.9)
		if k < 0.98 then shade = L(E(k / 0.2), 1, shade) end
		shade = shade * 255
		local row = {}
		-- (what is still inside of the sleeve must not come through it)
		local thin, my, mz = rx < cut + 0.1 and 0.78 or 1, d.Mid(rx)
		for j = 0, SEG - 1 do
			local p = ring.p[j]
			local p1, p2 = p[1], p[2]
			if q > 0 then local o = after.p[j] p1, p2 = L(q, p1, o[1]), L(q, p2, o[2]) end
			row[j] = { Put(T, rx, my + (p1 - my) * thin, mz + (p2 - mz) * thin), Way(T, p[3], p[4], p[5]), p[6] * shade, p[7] * shade, p[8] * shade }
		end
		if prev then
			local v1, v2 = arm[i - 1].v, ring.v
			for j = 0, SEG - 1 do
				local n = (j + 1) % SEG
				local a, b, c, e = prev[j], row[j], row[n], prev[n]
				local u1, u2 = j / SEG * 2, (j + 1) / SEG * 2
				V(a[1], a[2], u1, v1, a[3], a[4], a[5]) V(b[1], b[2], u1, v2, b[3], b[4], b[5]) V(c[1], c[2], u2, v2, c[3], c[4], c[5])
				V(a[1], a[2], u1, v1, a[3], a[4], a[5]) V(c[1], c[2], u2, v2, c[3], c[4], c[5]) V(e[1], e[2], u2, v1, e[3], e[4], e[5])
			end
		end
		prev = row
	end
	mesh.End()

	if d.start then
		local o = Posed(s, d.start)
		render.SetMaterial(ms.over)
		mesh.Begin(MATERIAL_TRIANGLES, #d.start.i / 3)
		for i, at in ipairs(d.start.i) do
			local c, t = o[at], d.start.t[i]
			V(c[1] + c[2] * 0.012, c[2], t[1], t[2], 255, 255, 255, 255 * t[3])
		end
		mesh.End()
	end

	if d.glove then Hem(ply, d, s) end

	-- the sleeve up to there
	local worn = d.garment and Over(ply)
	if worn then mc[1]:SetVector("$color2", worn.color)
	elseif mc[2] then
		local tint = ply:GetPlayerColor()
		mc[1]:SetVector("$color2", Vector(clamp(tint.x, 0.01, 1.25), clamp(tint.y, 0.01, 1.25), clamp(tint.z, 0.01, 1.25)))
	end
	local part = d.sleeve
	local out = Posed(s, part)
	local list, edge = {}, {}
	local function Cut(a, b)
		local q = (cut - a[5]) / (b[5] - a[5])
		local p = LerpVector(q, a[1], b[1])
		edge[#edge + 1] = p
		return { p, LerpVector(q, a[2], b[2]), L(q, a[3], b[3]), L(q, a[4], b[4]), cut }
	end
	for t = 1, #part.i - 2, 3 do
		local a, b, c = out[part.i[t]], out[part.i[t + 1]], out[part.i[t + 2]]
		local ia, ib, ic = a[5] <= cut, b[5] <= cut, c[5] <= cut
		if ia and ib and ic then list[#list + 1], list[#list + 2], list[#list + 3] = a, b, c
		elseif ia or ib or ic then
			-- (turned so that the first one is alone on its side)
			if ib ~= ia and ib ~= ic then a, b, c, ia = b, c, a, ib elseif ic ~= ia and ic ~= ib then a, b, c, ia = c, a, b, ic end
			local p, q = Cut(a, b), Cut(a, c)
			local n = #list
			if ia then list[n + 1], list[n + 2], list[n + 3] = a, p, q
			else list[n + 1], list[n + 2], list[n + 3], list[n + 4], list[n + 5], list[n + 6] = p, b, c, p, c, q end
		end
	end
	render.SetMaterial(mc[1])
	if #list >= 3 then
		mesh.Begin(MATERIAL_TRIANGLES, #list / 3)
		for _, c in ipairs(list) do
			local g = 255 * (1 - 0.16 * grown * E(1 - (cut - c[5]) / 1.2))
			V(c[1], c[2], c[3], c[4], g, g, g)
		end
		mesh.End()
	end

	-- and what is rolled up
	if grown < 0.02 then d = nil return hg.Wraps and hg.Wraps.LightOff and hg.Wraps.LightOff() end
	local N = #BAND
	local X, Y, Z, C, S = {}, {}, {}, {}, {}
	for i, b in ipairs(BAND) do
		X[i], Y[i], Z[i], S[i] = {}, {}, {}, 0
		if i > 1 then S[i] = S[i - 1] + abs(b[1] - BAND[i - 1][1]) * wide + abs(max(b[2], -0.3) - max(BAND[i - 1][2], -0.3)) * thick end
	end
	local rim, ry, rz = Edge(At(d, s, cut), cut, edge)
	local under = arm[first]
	for i = first, #arm do if arm[i].x < cut + wide * 0.75 then under = arm[i] end end
	local bare = {}
	for j = 0, SEG - 1 do bare[j] = under.p[j][9] end
	local uy, uz = d.Mid(under.x)
	for j = 0, SEG - 1 do
		local a = j / SEG * 2 * pi
		-- (cloth: nowhere quite as wide or as thick as next to it)
		local w = wide * (1 + 0.05 * sin(a + 0.7) + 0.025 * sin(a * 3 + 2))
		local th = thick * (1 + 0.10 * sin(a * 2 + 0.4) + 0.06 * sin(a * 5 + 1.3))
		local full = Wide(d, cut, j)
		local a2 = a + twist * 0.5
		local cs, sn = cos(a2), sin(a2)
		local own, skin = rim and Round(rim, a2) or full, Round(bare, a2)
		for i, b in ipairs(BAND) do
			local x = cut + b[1] * w
			-- from the edge there is to a round band about the arm
			local q = rim and E(b[1] / 0.75) or 1
			local base = max(L(q, own, min(full, max(own, skin + 0.25))), skin * q + 0.08)
			local my, mz = L(q, ry or uy, uy), L(q, rz or uz, uz)
			local r
			if b[2] >= 0 then
				-- shallow creases that run slantwise over the band
				r = base + th * b[2] * (1 + 0.07 * sin(a * 4 + b[1] * 3.2) + 0.04 * sin(a * 9 - b[1] * 5))
			else r = L(-b[2], base, skin * 0.96) end
			X[i][j], Y[i][j], Z[i][j] = x, my + r * cs, mz + r * sn
		end
	end
	local rows = {}
	for i = 1, N do
		local T = At(d, s, cut + BAND[i][1] * wide)
		local g = BAND[i][3] * 255
		local row = {}
		local up, dn = min(i + 1, N), max(i - 1, 1)
		for j = 0, SEG - 1 do
			local p, q = (j + 1) % SEG, (j - 1) % SEG
			local rx, ry, rz = X[i][p] - X[i][q], Y[i][p] - Y[i][q], Z[i][p] - Z[i][q]
			local lx, ly, lz = X[up][j] - X[dn][j], Y[up][j] - Y[dn][j], Z[up][j] - Z[dn][j]
			row[j] = { Put(T, X[i][j], Y[i][j], Z[i][j]), Way(T, ry * lz - rz * ly, rz * lx - rx * lz, rx * ly - ry * lx), g }
		end
		rows[i] = row
	end
	local h = pi / SEG
	mesh.Begin(MATERIAL_TRIANGLES, (N - 1) * SEG * 2)
	for i = 1, N - 1 do
		-- the picture runs on over the band
		local x1, x2 = min(cut + S[i], d.far - 0.1), min(cut + S[i + 1], d.far - 0.1)
		local cells = Look(d, (x1 + x2) / 2)
		x1, x2 = x1 - cells.x, x2 - cells.x
		for j = 0, SEG - 1 do
			local n = (j + 1) % SEG
			local a, b, c, e, q = rows[i][j], rows[i + 1][j], rows[i + 1][n], rows[i][n], cells[j]
			local u1, v1, u2, v2 = q.u + q.ux * x1, q.v + q.vx * x1, q.u + q.ux * x2, q.v + q.vx * x2
			local du, dv = q.ua * h, q.va * h
			V(a[1], a[2], u1 - du, v1 - dv, a[3], a[3], a[3]) V(b[1], b[2], u2 - du, v2 - dv, b[3], b[3], b[3]) V(c[1], c[2], u2 + du, v2 + dv, c[3], c[3], c[3])
			V(a[1], a[2], u1 - du, v1 - dv, a[3], a[3], a[3]) V(c[1], c[2], u2 + du, v2 + dv, c[3], c[3], c[3]) V(e[1], e[2], u1 + du, v1 + dv, e[3], e[3], e[3])
		end
	end
	mesh.End()
	if hg.Wraps and hg.Wraps.LightOff then hg.Wraps.LightOff() end
end
