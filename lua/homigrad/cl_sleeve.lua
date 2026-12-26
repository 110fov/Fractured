-- Rolling up a sleeve: the left one of whatever the player wears.
--
-- The sleeve is part of the body's model and cannot be moved by itself. While it is up,
-- the forearm and the palm of the model are made thin and drawn again here, from the same
-- model, on the same bones and with the materials the player has on: the sleeve bunched
-- up towards the elbow, the palm as it was, and between them the bare arm in the skin of
-- the player's own hand.
-- Gloves stay on: the arm is bare from the folds down to where they begin.
-- Models without a sleeve of their own (bare arms, gloves in one piece) are left alone.
--
-- hg.Sleeve.AfterIK(ply, k)      k: how far up (0..1), before the body is drawn
-- hg.Sleeve.Draw(ply, k)

hg = hg or {}
hg.Sleeve = hg.Sleeve or {}
local SL = hg.Sleeve

local sin, cos, clamp, pi, min, max, sqrt, abs = math.sin, math.cos, math.Clamp, math.pi, math.min, math.max, math.sqrt, math.abs
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

local SEG = 16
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

local Build
-- is there a sleeve to roll up at all
function SL.Has(ply) return Build(ply) and true or false end
function Build(ply)
	local mdl = ply:GetModel() or ""
	local worn, bare = Outfit(ply)
	local id = mdl .. "|" .. worn
	local d = cache[id]
	if d ~= nil then return d end
	cache[id] = false
	local fore, hand = ply:LookupBone(PRE .. "Forearm"), ply:LookupBone(PRE .. "Hand")
	if not fore or not hand then return false end
	-- (the arm and the skin are measured without the gloves: most of them have no hand inside)
	local meshes, bind = Meshes(mdl, bare)
	if not meshes or not bind or not bind[fore] then return false end
	local M = bind[fore].matrix
	local zero = M * vector_origin
	local len = ply:BoneLength(hand)
	if not len or len < 6 then return false end

	-- how much of a corner hangs on the forearm, on the hand
	local names = {}
	local function Weights(v)
		local a, h, f = 0, 0, 0
		for _, w in ipairs(v.weights or {}) do
			local n = names[w.bone]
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
						local p, nr = M * v.pos, M * v.normal - zero
						local e = { x = p.x, y = p.y, z = p.z, nx = nr.x, ny = nr.y, nz = nr.z, u = v.u, v = v.v, w = {} }
						local all = 0
						for _, w in ipairs(v.weights or {}) do if w.weight > 0.01 and bind[w.bone] then all = all + w.weight end end
						for _, w in ipairs(v.weights or {}) do
							if w.weight > 0.01 and bind[w.bone] then
								local j = boneAt[w.bone]
								if not j then j = #d.bones + 1 d.bones[j], boneAt[w.bone] = w.bone, j end
								local bm = bind[w.bone].matrix
								local q, qn = bm * v.pos, bm * v.normal - bm * vector_origin
								-- (they have to add up to one, or the corner flies off towards the map's middle)
								e.w[#e.w + 1] = { j, w.weight / all, q.x, q.y, q.z, qn.x, qn.y, qn.z }
							end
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
	d.sleeve = Take(best, function(a, h) return a + h > 0.01 end)
	d.palm = Take(skin, function(a, h) return a + h > 0.01 end)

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

	-- where the hand comes out of the sleeve: middle and thickness of the wrist, and a
	-- piece of plain skin next to it
	local y0, y1, z0, z1, start = 99, -99, 99, -99, 99
	for _, v in ipairs(d.palm.v) do start = min(start, v.x) end
	start = max(start, len - 2)
	for _, v in ipairs(d.palm.v) do if v.x < start + 1.2 then y0, y1, z0, z1 = min(y0, v.y), max(y1, v.y), min(z0, v.z), max(z1, v.z) end end
	local uvBest, uvArea
	for t = 1, #d.palm.i - 2, 3 do
		local a, b, c = d.palm.v[d.palm.i[t]], d.palm.v[d.palm.i[t + 1]], d.palm.v[d.palm.i[t + 2]]
		if a.x > start - 0.2 and a.x < start + 2.6 then
			local area = abs((b.u - a.u) * (c.v - a.v) - (c.u - a.u) * (b.v - a.v))
			if not uvArea or area > uvArea then uvArea, uvBest = area, { a.u, a.v, b.u, b.v, c.u, c.v } end
		end
	end
	if not uvBest or y1 <= y0 then return false end
	d.uv, d.start, d.hand = uvBest, start, boneAt[hand]
	if not d.hand then return false end
	d.toHand = bind[hand].matrix * M:GetInverse()
	d.wy, d.wz, d.wry, d.wrz = (y0 + y1) / 2, (z0 + z1) / 2, (y1 - y0) / 2, (z1 - z0) / 2

	-- what is on the hand: its own skin, or the gloves (with the skin that shows out of them)
	d.hands, d.till = { { d.palm, d.skin } }, start
	local on = worn ~= bare and Meshes(mdl, worn)
	if on then
		local list, first = {}, 99
		for _, m in ipairs(on) do
			if m.material ~= best.material then
				local nh = 0
				for t = 1, #m.triangles - 2, 3 do
					local _, h, f = Weights(m.triangles[t])
					if h + f > 0.5 then nh = nh + 1 end
				end
				if nh >= 8 then
					local part = Take(m, function(a, h) return a + h > 0.01 end)
					if #part.i > 0 then
						list[#list + 1] = { part, m.material }
						for _, v in ipairs(part.v) do first = min(first, v.x) end
					end
				end
			end
		end
		-- (the arm goes on until it is inside of them)
		if #list > 0 then d.hands, d.till = list, max(start, min(first, len + 2)) end
	end
	cache[id] = d
	return d
end

-- the material a player has in that place now, and copies of it that take our light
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
			local id = "hg_sleeve_" .. util.CRC(name)
			local a = CreateMaterial(id, "UnlitGeneric", { ["$basetexture"] = tex:GetName(), ["$vertexcolor"] = 1, ["$nocull"] = 1 })
			local b = CreateMaterial(id .. "t", "UnlitGeneric", { ["$basetexture"] = tex:GetName(), ["$vertexcolor"] = 1, ["$nocull"] = 1, ["$translucent"] = 1 })
			a:SetTexture("$basetexture", tex)
			b:SetTexture("$basetexture", tex)
			m = { a, b, (src:GetInt("$blendtintbybasealpha") or 0) == 1 }
		end
		mats[name] = m
	end
	return m
end

local function Ready(ply)
	local d = Build(ply)
	if not d then return end
	local cloth = MatOf(ply, d.cloth)
	if string.find(string.lower(cloth), "null", 1, true) then return end
	return d, cloth
end
function SL.Can(ply) return Ready(ply) and true or false end

local THIN = { Forearm = 0.35, Ulna = 0.35, Wrist = 0.35, Hand = 0.15 }
function SL.AfterIK(ply, k)
	local d = k > 0.01 and Ready(ply)
	if not d then ply.hgSleeve = nil return end
	local s = { n = FrameNumber() }
	local function Axes(b)
		local m = ply:GetBoneMatrix(b)
		if not m then return end
		local a = m:GetAngles()
		return { m:GetTranslation(), a:Forward(), -a:Right(), a:Up() }
	end
	for j, b in ipairs(d.bones) do
		s[j] = Axes(b)
		if not s[j] then ply.hgSleeve = nil return end
	end
	s.fore = Axes(ply:LookupBone(PRE .. "Forearm"))
	if not s.fore then ply.hgSleeve = nil return end
	ply.hgSleeve = s
end

-- only while the body itself is drawn: whatever reads these bones in between gets them whole
hook.Add("CoolPostDrawAppearance", "hg_sleeve", function(ent, ply)
	local s = ply.hgSleeve
	if not s or ent ~= ply or s.n ~= FrameNumber() then return end
	s.whole = {}
	for name, by in pairs(THIN) do
		local id = ply:LookupBone(PRE .. name)
		local m = id and ply:GetBoneMatrix(id)
		if m then
			s.whole[id] = Matrix(m)
			m:Scale(Vector(name == "Hand" and 0.6 or 1, by, by))
			ply:SetBoneMatrix(id, m)
		end
	end
end)
hook.Add("PostDrawAppearance", "hg_sleeve", function(ent, ply)
	local s = ply.hgSleeve
	if not s or not s.whole or ent ~= ply then return end
	for id, m in pairs(s.whole) do ply:SetBoneMatrix(id, m) end
	s.whole = nil
end)

local cube = {}
local AX = { Vector(1, 0, 0), Vector(-1, 0, 0), Vector(0, 1, 0), Vector(0, -1, 0), Vector(0, 0, 1), Vector(0, 0, -1) }
-- the light on a surface that looks along x y z
local function Light(x, y, z)
	local a, b, c = cube[x > 0 and 1 or 2], cube[y > 0 and 3 or 4], cube[z > 0 and 5 or 6]
	x, y, z = x * x, y * y, z * z
	local r, g, bl = a.x * x + b.x * y + c.x * z, a.y * x + b.y * y + c.y * z, a.z * x + b.z * y + c.z * z
	local top = max(r, g, bl)
	if top > 1 then r, g, bl = r / top, g / top, bl / top end
	return r * 255, g * 255, bl * 255
end

local function Emit(part, out, mat, r, g, b)
	render.SetMaterial(mat)
	mesh.Begin(MATERIAL_TRIANGLES, #part.i / 3)
	for _, i in ipairs(part.i) do
		local v, o = part.v[i], out[i]
		mesh.Position(o[1]) mesh.TexCoord(0, v.u, v.v) mesh.Color(o[2] * r, o[3] * g, o[4] * b, 255) mesh.AdvanceVertex()
	end
	mesh.End()
end

-- fold: may move a corner in the forearm's own space (gives back x y z and the normal), or only
-- push it a little aside where it is (nil, y, z)
local function Skin(part, s, fold)
	local out = {}
	local fo = s.fore
	for i, v in ipairs(part.v) do
		local px, py, pz, nx, ny, nz = 0, 0, 0, 0, 0, 0
		local x, y, z, a, b, c
		if fold then x, y, z, a, b, c = fold(v) end
		if x then
			local o, F, L, U = fo[1], fo[2], fo[3], fo[4]
			px, py, pz = o.x + F.x * x + L.x * y + U.x * z, o.y + F.y * x + L.y * y + U.y * z, o.z + F.z * x + L.z * y + U.z * z
			nx, ny, nz = F.x * a + L.x * b + U.x * c, F.y * a + L.y * b + U.y * c, F.z * a + L.z * b + U.z * c
		else
			for _, e in ipairs(v.w) do
				local m, w = s[e[1]], e[2]
				local o, F, L, U = m[1], m[2], m[3], m[4]
				local qx, qy, qz, ax, ay, az = e[3], e[4], e[5], e[6], e[7], e[8]
				px = px + w * (o.x + F.x * qx + L.x * qy + U.x * qz)
				py = py + w * (o.y + F.y * qx + L.y * qy + U.y * qz)
				pz = pz + w * (o.z + F.z * qx + L.z * qy + U.z * qz)
				nx, ny, nz = nx + w * (F.x * ax + L.x * ay + U.x * az), ny + w * (F.y * ax + L.y * ay + U.y * az), nz + w * (F.z * ax + L.z * ay + U.z * az)
			end
			if y then
				local L, U, F = fo[3], fo[4], fo[2]
				px, py, pz = px + L.x * y + U.x * z, py + L.y * y + U.y * z, pz + L.z * y + U.z * z
				if a then nx, ny, nz = nx + F.x * a, ny + F.y * a, nz + F.z * a end
			end
		end
		local l = sqrt(nx * nx + ny * ny + nz * nz)
		if l > 0 then nx, ny, nz = nx / l, ny / l, nz / l end
		local r, g, bl = Light(nx, ny, nz)
		out[i] = { Vector(px, py, pz), r, g, bl }
	end
	return out
end

-- twist: how far the hand has turned the cloth round the arm (degrees), pull: how hard it drags now
function SL.Draw(ply, k, twist, pull)
	local s = ply.hgSleeve
	if not s or FrameNumber() - s.n > 2 or k <= 0.01 then return end
	local d, cloth = Ready(ply)
	if not d then return end
	local mc, ms = Copy(cloth), Copy(MatOf(ply, d.skin))
	if not mc or not ms then return end
	local o, F, L, U = s.fore[1], s.fore[2], s.fore[3], s.fore[4]

	local here = o + F * 6
	local amb = render.GetAmbientLightColor()
	for i = 1, 6 do cube[i] = render.ComputeLighting(here + AX[i] * 1.5, AX[i]) + render.ComputeDynamicLighting(here, AX[i]) + amb * 0.25 end

	-- the sleeve goes up to a hand's width below the elbow
	local cut = Lerp(k, d.far, d.len * 0.42)
	local rest = d.far - cut
	local fat = min(rest / 4, 1)
	pull = pull or 0
	-- the more of it there is, the longer the bundle and the more folds in it
	local long = min(rest, 1.15 + 0.3 * rest)
	local folds = 1.6 + 0.42 * min(rest, 6)
	local tw = math.rad(twist or 0)
	-- it hangs a little: down, as the arm lies now
	local hy, hz = -L.z, -U.z
	local out = Skin(d.sleeve, s, function(v)
		local y, z = v.y - d.sy, v.z - d.sz
		local round = math.atan2(z, y)
		if v.x <= cut then
			-- ahead of the bundle the cloth is dragged along: creases that run slantwise round the arm
			local near = E(1 - (cut - v.x) / 3.4) * fat
			if near < 0.02 or v.x < d.len * 0.12 then return end
			local a = tw * near * near * 0.8
			local ph = (v.x - cut) * 2.6 + round * 2
			local by = 1 + near * (0.045 + 0.05 * pull) * sin(ph)
			local cs, sn = cos(a), sin(a)
			return nil, (y * cs - z * sn) * by - y, (y * sn + z * cs) * by - z, -near * (0.35 + 0.4 * pull) * cos(ph)
		end
		-- bunched up: no fold goes straight round, and no two are the same
		local q = (v.x - cut) / rest
		local ph = q * folds * pi + 0.42 * sin(round * 2 + 1.1) + 0.26 * sin(round * 3 + q * 4)
		local w = sin(ph)
		local deep = 0.2 + 0.07 * sin(round + 0.6 + q * 6)
		-- (the hand squeezes it flat while it pulls; the last edge lies close to the skin)
		local by = 1 + fat * ((deep * abs(w) + 0.09) * (1 - 0.3 * pull) - (0.3 + deep * 0.4) * E((q - 0.88) / 0.12))
		local a = tw * (0.8 + 0.2 * q)
		local cs, sn = cos(a), sin(a)
		local sag = fat * 0.3 * sin(min(q * 1.15, 1) * pi) * (1 - 0.6 * pull)
		local lean = 0.16 * fat * sin(round + 2.2)
		return cut + long * q + lean * sin(q * pi), d.sy + (y * cs - z * sn) * by + hy * sag, d.sz + (y * sn + z * cs) * by + hz * sag,
			v.nx + 1.25 * fat * cos(ph) * (w < 0 and 1 or -1), v.ny * cs - v.nz * sn, v.ny * sn + v.nz * cs
	end)
	Emit(d.sleeve, out, mc[1], 1, 1, 1)
	if mc[3] then
		local tint = ply:GetPlayerColor()
		Emit(d.sleeve, out, mc[2], tint.x, tint.y, tint.z)
	end
	for _, h in ipairs(d.hands) do
		local mh = Copy(MatOf(ply, h[2]))
		if mh then Emit(h[1], Skin(h[1], s), mh[1], 1, 1, 1) end
	end

	-- the bare arm, from under the folds into the hand
	-- (the last of it bends with the hand)
	local hm = s[d.hand]
	local from, to = cut - 0.6, d.till + 1.3
	if to - from < 0.5 then return end
	local uv = d.uv
	local RINGS = 11
	local prev
	render.SetMaterial(ms[1])
	mesh.Begin(MATERIAL_TRIANGLES, RINGS * SEG * 2)
	for i = 0, RINGS do
		local x = from + (to - from) * i / RINGS
		-- thin at the wrist, the muscle starts a hand further up
		local m = E((d.len - 1.2 - x) / (d.len * 0.62))
		local cy, cz = Lerp(m, d.wy, d.sy), Lerp(m, d.wz, d.sz)
		local ry, rz = Lerp(m, d.wry * 0.98, d.sr * 0.80), Lerp(m, d.wrz * 0.98, d.sr * 0.80)
		local shade = 0.62 + 0.38 * E((x - cut - 1.2) / 1.1) -- in the shadow of the cloth
		local ring = {}
		local bend = E((x - d.till + 1.4) / 1.8)
		for j = 0, SEG do
			local a = j / SEG * 2 * pi
			local cs, sn = cos(a), sin(a)
			local y, z = cy + ry * cs, cz + rz * sn
			local r, g, b = Light(L.x * cs + U.x * sn, L.y * cs + U.y * sn, L.z * cs + U.z * sn)
			-- somewhere in one piece of skin, so nothing of the rest of the sheet shows
			local p, q = 0.33 + 0.13 * sin(a * 2 + x), 0.33 + 0.13 * cos(a + x * 0.7)
			local w = 1 - p - q
			local at = Vector(o.x + F.x * x + L.x * y + U.x * z, o.y + F.y * x + L.y * y + U.y * z, o.z + F.z * x + L.z * y + U.z * z)
			if bend > 0 then
				local h = d.toHand * Vector(x, y, z)
				at = LerpVector(bend, at, hm[1] + hm[2] * h.x + hm[3] * h.y + hm[4] * h.z)
			end
			ring[j] = { at, uv[1] * w + uv[3] * p + uv[5] * q, uv[2] * w + uv[4] * p + uv[6] * q, r * shade, g * shade, b * shade }
		end
		if prev then
			for j = 1, SEG do
				local a, b, c, e = prev[j - 1], ring[j - 1], ring[j], prev[j]
				for _, v in ipairs({ a, b, c, a, c, e }) do
					mesh.Position(v[1]) mesh.TexCoord(0, v[2], v[3]) mesh.Color(v[4], v[5], v[6], 255) mesh.AdvanceVertex()
				end
			end
		end
		prev = ring
	end
	mesh.End()
end