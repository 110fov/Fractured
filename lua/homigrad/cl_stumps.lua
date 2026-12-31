-- What is left of an arm or a leg, wherever it came off: elbow, wrist, knee or ankle.
-- The bones that are gone are folded away inside the limb. The wound that closes the end is made
-- for that one body: its real outline (sleeve, cuff or trouser leg included) is measured where the
-- limb now ends, and the wound (models/fractured/limb_stump_*.mdl, lua/homigrad/sh_limb_cut.lua
-- says which) is bent onto that outline, so there is no edge to see between the two. The blood
-- that has soaked in lies on the limb's own surface. All of it is in the space of the bone above
-- the cut and drawn in the pass that has the last word on the bones (hg.GoreCalc): it cannot come
-- off or lag behind, whatever the body does.
--
-- hg_stump_fit 1: prints what was measured

local cvPrint = CreateClientConVar("hg_stump_fit", "0", false, false, "Print how the stumps were measured")

local NOTHING = Vector(0.001, 0.001, 0.001)
local MODEL_R = 2 -- how thick the models are made
local PATH = "models/fractured/limb_stump_%d_%d.mdl"
local BINS = 32
local KEEP = 48 -- finished wounds kept in memory
local GUESS = { arm = 2.1, leg = 3.1, armcut = 1.3, legcut = 2.2 }
-- the big parts, still drawn from far away
local MAIN = { limb_cut1 = true, limb_cut2 = true, stump_scalp = true, limb_soak = true }

local fits, built, order, sources, mats = {}, {}, {}, {}, {}
hg.StumpFits = fits
local floor, atan2, cos, sin, max, min, pi2 = math.floor, math.atan2, math.cos, math.sin, math.max, math.min, math.pi * 2

local function Mat(name)
	if not mats[name] then mats[name] = Material("models/fractured/" .. name) end
	return mats[name]
end

-- the triangles of a wound, as they are in its model
local function Source(bones, kind)
	local path = PATH:format(bones, kind)
	if sources[path] == nil then
		local list = file.Exists(path, "GAME") and util.GetModelMeshes(path, 0, 0)
		-- the compiler turned them a quarter: out of the wound is +X again
		for _, sub in ipairs(list or {}) do
			for i, v in ipairs(sub.triangles or {}) do
				-- (corners are shared between triangles: a new one each time)
				local u = v.userdata
				sub.triangles[i] = {
					pos = Vector(-v.pos.y, v.pos.x, v.pos.z), normal = Vector(-v.normal.y, v.normal.x, v.normal.z),
					u = v.u, v = v.v, userdata = u and { -u[2], u[1], u[3], u[4] },
				}
			end
		end
		sources[path] = list or false
	end
	return sources[path]
end

-- all bones that hang on this one
local function Below(ent, bone)
	local out = { [bone] = true }
	for i = bone + 1, ent:GetBoneCount() - 1 do
		if out[ent:GetBoneParent(i) or -1] then out[i] = true end
	end
	return out
end

-- how far out it is in a direction
local function Radius(rim, a)
	local f = (a / pi2 % 1) * BINS
	local i = floor(f)
	local k = f - i
	return rim[i % BINS] * (1 - k) + rim[(i + 1) % BINS] * k
end

-- Check the time inside large meshes too. Only the background job can yield.
local sliceEnd
local function Breathe() if sliceEnd and SysTime() > sliceEnd then coroutine.yield() end end

-- the outline of the folded limb at one height. nil when there is no closed ring there
local function Outline(tris, h, X, Y)
	local n = 0
	local x1, x2, y1, y2 = 1e9, -1e9, 1e9, -1e9
	for i = 1, #tris, 3 do
		if i % 768 == 1 then Breathe() end
		local a, b, c = tris[i], tris[i + 1], tris[i + 2]
		local da, db, dc = a.h - h, b.h - h, c.h - h
		if not (da > 0 and db > 0 and dc > 0) and not (da <= 0 and db <= 0 and dc <= 0) then
			local px, py, qx, qy
			for e = 1, 3 do
				local p, q, dp, dq = a, b, da, db
				if e == 2 then p, q, dp, dq = b, c, db, dc elseif e == 3 then p, q, dp, dq = c, a, dc, da end
				if (dp > 0) ~= (dq > 0) then
					local t = dp / (dp - dq)
					local x, y = p.x + (q.x - p.x) * t, p.y + (q.y - p.y) * t
					if px then qx, qy = x, y else px, py = x, y end
				end
			end
			if qx then
				for s = 0, 4 do
					local x, y = px + (qx - px) * s / 4, py + (qy - py) * s / 4
					n = n + 1
					X[n], Y[n] = x, y
					x1, x2, y1, y2 = min(x1, x), max(x2, x), min(y1, y), max(y2, y)
				end
			end
		end
	end
	if n < 20 then return end
	local cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
	local rim, got = {}, 0
	for i = 1, n do
		if i % 512 == 0 then Breathe() end
		local x, y = X[i] - cx, Y[i] - cy
		local b = floor((atan2(y, x) / pi2 % 1) * BINS + 0.5) % BINS
		local r = math.sqrt(x * x + y * y)
		if not rim[b] then got = got + 1 end
		rim[b] = max(rim[b] or 0, r)
	end
	if got < BINS * 0.55 then return end
	-- fill the gaps, then take the corners off
	local full, sum = {}, 0
	for b = 0, BINS - 1 do
		if rim[b] then full[b] = rim[b] else
			local l, r = 1, 1
			while not rim[(b - l) % BINS] do l = l + 1 end
			while not rim[(b + r) % BINS] do r = r + 1 end
			full[b] = (rim[(b - l) % BINS] * r + rim[(b + r) % BINS] * l) / (l + r)
		end
	end
	local soft = {}
	for b = 0, BINS - 1 do
		soft[b] = (full[(b - 1) % BINS] + full[b] * 2 + full[(b + 1) % BINS]) / 4
		sum = sum + soft[b]
	end
	return soft, cx, cy, sum / BINS
end

-- The triangles of a body. Reading them takes 10 to 80 ms in one piece, so whoever wants them soon
-- after gets the same ones (the stumps, gib/cl_belly_wound.lua); they are thrown away when nobody
-- has asked for a while. Not to be changed by whoever gets them.
local bodies = {}
function hg.ModelMeshes(mdl, mask)
	local key = mdl .. "|" .. (mask or 0)
	local b = bodies[key]
	if not b then
		local ok, meshes, binds = pcall(util.GetModelMeshes, mdl, 0, mask or 0)
		b = { ok and meshes or false, ok and binds or false }
		bodies[key] = b
	end
	b.at = CurTime()
	return b[1], b[2]
end
timer.Create("hg_model_meshes", 5, 0, function()
	for k, b in pairs(bodies) do if CurTime() - b.at > 15 then bodies[k] = nil end end
end)

-- the way the limb runs, where it ends now and its outline there, in the space of the bone above.
-- free: the other half of the cut, the end of the piece that came off, in the space of its own bone
-- (out of the wound is towards the body then)
local function Measure(ent, parent, bone, guess, free)
	local fit = { axis = Vector(1, 0, 0), side = Vector(0, 1, 0), up = Vector(0, 0, 1), len = ent:BoneLength(bone) or 11, r = guess, cx = 0, cy = 0, rim = {} }
	for b = 0, BINS - 1 do fit.rim[b] = guess end
	fit.stop = free and 0 or fit.len - 0.4
	fit.fold = fit.stop - guess
	if free then fit.axis, fit.up = Vector(-1, 0, 0), Vector(0, 0, -1) end
	local model = ent:GetModel()
	local meshes, binds = hg.ModelMeshes(model)
	if not meshes or not binds then return fit end
	Breathe()
	if not IsValid(ent) or ent:GetModel() ~= model then return end
	local base = binds[0] and 0 or 1
	local bp, bc = binds[parent + base], binds[bone + base]
	if not (istable(bp) and istable(bc) and bp.matrix and bc.matrix) then return fit end
	-- the model gives its bind matrices already turned round (space -> bone)
	if free then bp, bc = bc, bp end
	local inv, out = bp.matrix, bc.matrix:GetInverse()
	if not inv or not out then return fit end
	local joint = (inv * out):GetTranslation()
	-- (of a piece that came off the rest is folded into the cut already: its length says nothing any more)
	local real = not free and ent:BoneLength(bone) or 0
	if joint:Length() < 1 or real > 1 and math.abs(joint:Length() - real) > real * 0.3 then return fit end
	fit.len = joint:Length()
	fit.axis = joint / fit.len
	-- where along it the cut is, and how far in it may be folded
	local edge, least = free and 0 or fit.len, free and -6 or fit.len * 0.2
	local side = math.abs(fit.axis.y) > 0.95 and Vector(0, 0, 1) or Vector(0, 1, 0)
	side = side - fit.axis * side:Dot(fit.axis)
	side:Normalize()
	fit.side, fit.up = side, fit.axis:Cross(side)

	-- the limb with everything that is gone folded into it
	local gone, mine = Below(ent, bone), Below(ent, parent)
	local tris, set = {}, {}
	for _, mesh in ipairs(meshes) do
		local list = mesh.triangles or {}
		for i = 1, #list - 2, 3 do
			if i % 96 == 1 then Breathe() end
			local use = true
			for k = 0, 2 do
				local v = list[i + k]
				local lost, own = 0, 0
				for _, w in ipairs(v.weights or {}) do
					if gone[w.bone] then lost = lost + w.weight end
					if mine[w.bone] then own = own + w.weight end
				end
				if free then lost = 1 - lost end
				if own < 0.5 and not free then use = false break end
				local p = inv * v.pos
				set[k + 1] = { h0 = p:Dot(fit.axis), x0 = p:Dot(side), y0 = p:Dot(fit.up), lost = lost, n = v.normal }
			end
			if use and (set[1].lost < 0.99 or set[2].lost < 0.99 or set[3].lost < 0.99) then
				local h = max(set[1].h0, set[2].h0, set[3].h0)
				if h > edge - 12 then
					tris[#tris + 1] = set[1]
					tris[#tris + 1] = set[2]
					tris[#tris + 1] = set[3]
				end
			end
		end
	end
	local X, Y = {}, {}
	local function Fold(at, cx, cy)
		for i = 1, #tris do
			if i % 768 == 0 then Breathe() end
			local v = tris[i]
			v.h, v.x, v.y = v.h0 + (at - v.h0) * v.lost, v.x0 + (cx - v.x0) * v.lost, v.y0 + (cy - v.y0) * v.lost
		end
	end
	-- How deep it is folded decides how clean the end is: a few depths are tried, the one that
	-- leaves the least standing out past the wound, nearest to the joint, is taken.
	local best
	for _, deep in ipairs({ 1.2, 2, 3.2, 5 }) do
		local at, cx, cy = max(edge - guess * deep, least), 0, 0
		local try
		for pass = 1, 2 do
			Fold(at, cx, cy)
			local found
			for h = edge + 2, edge - 5, -0.25 do
				Breathe()
				local rim, x, y, r = Outline(tris, h, X, Y)
				if rim and r > 0.5 and r < 8 then
					local _, _, _, inside = Outline(tris, h - 1.2, X, Y)
					if inside and r >= inside * 0.62 then
						found = { rim = rim, cx = x, cy = y, r = r, stop = h, inside = inside, fold = at, fx = cx, fy = cy }
						break
					end
				end
			end
			if not found then break end
			try = found
			if pass == 1 then
				at = max(found.stop - found.r * deep, least)
				local _, x, y = Outline(tris, at, X, Y)
				cx, cy = x or found.cx, y or found.cy
			end
		end
		if try then
			local past = 0
			for i = 1, #tris do
				if i % 1024 == 0 then Breathe() end
				past = max(past, tris[i].h - try.stop)
			end
			try.past = past
			try.cost = past * 1.5 + math.abs(edge - 1 - try.stop) * 0.3 + (1 - min(try.r / try.inside, 1)) * 3
			if not best or try.cost < best.cost then best = try best.deep = deep end
		end
	end
	if not best then return fit end
	for k, v in pairs(best) do fit[k] = v end
	Fold(fit.fold, fit.fx, fit.fy)
	fit.n = #tris / 3
	fit.stop = fit.stop + min(fit.past, fit.r * 0.32)
	fit.tris, fit.inv = tris, inv
	return fit
end

local function Finish(list, name)
	if #list < 3 then return end
	local mesh = Mesh(Mat(name))
	mesh:BuildFromTriangles(list)
	return { Mesh = mesh, Material = Mat(name), name = name }
end

-- the blood that soaked into the last bit of the limb: its own surface, a hair further out
local function Soak(fit)
	if not fit.tris then return end
	local out = {}
	local long = fit.r * 2.1
	local from = fit.stop - long
	local rot = Matrix(fit.inv)
	rot:SetTranslation(vector_origin)
	local function Put(v, a0)
		local a = atan2(v.y - fit.cy, v.x - fit.cx) / pi2 % 1
		if a0 then if a - a0 > 0.5 then a = a - 1 elseif a0 - a > 0.5 then a = a + 1 end end
		local n = v.n
		out[#out + 1] = {
			pos = fit.axis * v.h + fit.side * v.x + fit.up * v.y + n * 0.06,
			normal = n, u = a * 2, v = math.Clamp((v.h - from) / long, 0.01, 0.985), userdata = { 0, 0, 1, 1 },
		}
		return a
	end
	for i = 1, #fit.tris, 3 do
		if i % 48 == 1 then Breathe() end
		local poly = { fit.tris[i], fit.tris[i + 1], fit.tris[i + 2] }
		if max(poly[1].h, poly[2].h, poly[3].h) > from then
			for k = 1, 3 do
				local v = poly[k]
				if not v.turned then v.n = rot * v.n v.n:Normalize() v.turned = true end
			end
			-- cut off what lies further up
			local cut = {}
			for k = 1, 3 do
				local a, b = poly[k], poly[k % 3 + 1]
				if a.h >= from then cut[#cut + 1] = a end
				if (a.h >= from) ~= (b.h >= from) then
					local t = (from - a.h) / (b.h - a.h)
					cut[#cut + 1] = { h = from, x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t, n = (a.n * (1 - t) + b.n * t):GetNormalized() }
				end
			end
			for k = 2, #cut - 1 do
				local a = Put(cut[1])
				Put(cut[k], a)
				Put(cut[k + 1], a)
			end
		end
	end
	fit.soaked = #out
	return Finish(out, "limb_soak")
end

local function Bend(fit, source, roll)
	local parts = {}
	local cr, sr = cos(roll), sin(roll)
	local axis, side, up = fit.axis, fit.side, fit.up
	local s = fit.r / MODEL_R
	for _, sub in ipairs(source) do
		local name = string.match(string.lower(sub.material or ""), "([^/\\]+)$") or ""
		if name ~= "limb_soak" then
			local out = {}
			for i, v in ipairs(sub.triangles or {}) do
				if i % 60 == 1 then Breathe() end
				local p, n = v.pos, v.normal
				local y, z = p.y * cr - p.z * sr, p.y * sr + p.z * cr
				local ny, nz = n.y * cr - n.z * sr, n.y * sr + n.z * cr
				local r = math.sqrt(y * y + z * z)
				local k = Radius(fit.rim, atan2(z, y)) / MODEL_R
				-- what sticks out keeps the shape of a round one
				if r < MODEL_R * 0.55 then k = s + (k - s) * r / (MODEL_R * 0.55) end
				local ud = v.userdata
				local tan
				if ud then
					local ty, tz = ud[2] * cr - ud[3] * sr, ud[2] * sr + ud[3] * cr
					local t = axis * ud[1] + side * ty + up * tz
					tan = { t.x, t.y, t.z, ud[4] }
				end
				out[i] = {
					pos = axis * (fit.stop + p.x * s) + side * (fit.cx + y * k) + up * (fit.cy + z * k),
					normal = (axis * n.x + side * ny + up * nz):GetNormalized(), u = v.u, v = v.v, userdata = tan or { 0, 0, 1, 1 },
				}
			end
			parts[#parts + 1] = Finish(out, name)
		end
	end
	return parts
end

local function Wound(fit, key, bones, kind, roll)
	local w = built[key]
	if w ~= nil then return w end
	local source = Source(bones, kind)
	if not source then built[key] = false return false end
	w = Bend(fit, source, roll * math.pi / 6)
	if fit.soak == nil then fit.soak = Soak(fit) or false fit.tris = nil end
	built[key] = w
	order[#order + 1] = key
	if #order > KEEP then
		local old = table.remove(order, 1)
		for _, part in ipairs(built[old] or {}) do part.Mesh:Destroy() end
		built[old] = nil
	end
	return w
end

-- something to draw them with, one for every stump: the light is worked out for each.
-- (nothing can be created while a frame is being drawn: asked for here, made in the next Think)
local holders, asked = {}, {}
local function Holder(ent, limb)
	local set = holders[ent]
	if not set then set = {} holders[ent] = set end
	if IsValid(set[limb]) then return set[limb] end
	asked[#asked + 1] = { ent, limb }
end
hook.Add("Think", "hg_stump_holders", function()
	if not asked[1] then return end
	for _, a in ipairs(asked) do
		local set = holders[a[1]]
		if set and IsValid(a[1]) and not IsValid(set[a[2]]) then
			local h = ents.CreateClientside("ent_hg_stump")
			if IsValid(h) then h:Spawn() set[a[2]] = h end
		end
	end
	asked = {}
end)
timer.Create("hg_stump_holders", 3, 0, function()
	for ent, set in pairs(holders) do
		if not IsValid(ent) then
			for _, h in pairs(set) do if IsValid(h) then h:Remove() end end
			holders[ent] = nil
		end
	end
end)

local wet = {}
local function DrawWet()
	if not wet[1] then return end
	local list = wet
	wet = {}
	for i = 1, #list do
		local w = list[i]
		local holder = w[3]
		if IsValid(holder) then
			-- drawing the wound once more sets the light for this spot
			holder.part = w[4]
			holder:DrawModel()
			holder.part = nil
			render.SetMaterial(w[1].Material)
			cam.PushModelMatrix(w[2])
			w[1].Mesh:Draw()
			cam.PopModelMatrix()
		end
	end
end
hook.Add("PostDrawOpaqueRenderables", "hg_stump_soak", function(_, sky) if not sky then DrawWet() end end)
hook.Add("PostDrawTranslucentRenderables", "hg_stump_soak", function(_, sky) if not sky then DrawWet() end end)
hook.Add("PreRender", "hg_stump_soak", function() if wet[1] then wet = {} end end)

-- ahead of time: every model that somebody here wears is measured while nothing is happening, a
-- millisecond a frame. Whoever loses an arm before their turn has come is next, a few at a time,
-- and has the plain end for those frames
local ENDS = { { "L_Forearm", "arm" }, { "R_Forearm", "arm" }, { "L_Calf", "leg" }, { "R_Calf", "leg" }, { "L_Hand", "armcut" }, { "R_Hand", "armcut" }, { "L_Foot", "legcut" }, { "R_Foot", "legcut" } }
local ahead, working, measuring = {}, nil, nil
local hurry, waiting = 0, {}
local function Gone(ent, bone, fit)
	fit.gone = {}
	for id in pairs(Below(ent, bone)) do fit.gone[#fit.gone + 1] = id end
end
-- How far out the skin of the head is in every direction, seen from the middle of the head (in the
-- space of the head bone): the hit box is larger than the face, and a splinter of glass has to sit
-- in the skin and not in front of it. Measured with the rest, never at the moment of the hit.
local HEAD_MID = Vector(3.2, -1.2, 0)
local HEAD_BINS = 24
local heads = {}
local function HeadBin(d)
	local around = (math.atan2(d.y, d.z) / (2 * math.pi) + 0.5) * HEAD_BINS
	local up = math.acos(math.Clamp(d.x, -1, 1)) / math.pi * HEAD_BINS * 0.5
	return floor(around) % HEAD_BINS, math.min(floor(up), HEAD_BINS / 2 - 1)
end
local function MeasureHead(mdl, head)
	heads[mdl] = false
	local meshes, binds = hg.ModelMeshes(mdl)
	if not meshes or not binds then return end
	local b = binds[head + (binds[0] and 0 or 1)]
	local inv = istable(b) and b.matrix
	if not inv then return end
	Breathe()
	local far, pts = {}, {}
	local function Point(p)
		local d = p - HEAD_MID
		local r = d:Length()
		if r < 1 or r > 14 then return end
		local a, u = HeadBin(d / r)
		local k = u * HEAD_BINS + a
		if r > (far[k] or 0) then far[k] = r end
	end
	for _, mesh in ipairs(meshes) do
		local list = mesh.triangles or {}
		for i = 1, #list - 2, 3 do
			if i % 96 == 1 then Breathe() end
			local use = true
			for n = 0, 2 do
				local own = 0
				for _, w in ipairs(list[i + n].weights or {}) do if w.bone == head then own = own + w.weight end end
				if own < 0.5 then use = false break end
				pts[n + 1] = inv * list[i + n].pos
			end
			if use then
				Point((pts[1] + pts[2]) * 0.5) Point((pts[2] + pts[3]) * 0.5) Point((pts[1] + pts[3]) * 0.5)
				Point((pts[1] + pts[2] + pts[3]) / 3)
			end
		end
	end
	if next(far) then heads[mdl] = far end
end
-- a place at the head (space of the head bone) moved onto the skin; nil: not measured (yet)
function hg.OnHeadSkin(mdl, p)
	local far = heads[mdl]
	if not far then return end
	local d = p - HEAD_MID
	local r = d:Length()
	if r < 1 then return end
	d = d / r
	local a, u = HeadBin(d)
	local skin = far[u * HEAD_BINS + a]
	if not skin then
		for s = 1, 3 do
			skin = far[u * HEAD_BINS + (a + s) % HEAD_BINS] or far[u * HEAD_BINS + (a - s) % HEAD_BINS]
			if skin then break end
		end
	end
	return skin and HEAD_MID + d * skin or nil
end

timer.Create("hg_stump_ahead", 1, 0, function()
	if working or ahead[1] then return end
	for _, ply in player.Iterator() do
		local mdl = ply:GetModel()
		if mdl and ply:Alive() and not ply:IsDormant() and not (fits[mdl] and fits[mdl].asked) then
			fits[mdl] = fits[mdl] or {}
			fits[mdl].asked = true
			for _, e in ipairs(ENDS) do ahead[#ahead + 1] = { ply, mdl, "ValveBiped.Bip01_" .. e[1], GUESS[e[2]] } end
			local head = ply:LookupBone("ValveBiped.Bip01_Head1")
			if head and heads[mdl] == nil then ahead[#ahead + 1] = { fn = function() MeasureHead(mdl, head) end } end
			return
		end
	end
end)
hook.Add("Think", "hg_stump_ahead", function()
	if not working then
		local job = table.remove(ahead, 1)
		if not job then return end
		if job.fn then working = coroutine.create(job.fn) return end
		local ent, mdl = job[1], job[2]
		if not IsValid(ent) or ent:GetModel() ~= mdl then
			if fits[mdl] then fits[mdl].asked = nil end -- (whoever wears it next)
			return
		end
		local bone = ent:LookupBone(job[3])
		local parent = bone and ent:GetBoneParent(bone)
		local slot = job[5] and "free" .. bone or bone
		if not parent or parent < 0 or fits[mdl][slot] then return end
		measuring = mdl .. slot
		working = coroutine.create(function()
			local gone = {}
			Gone(ent, bone, gone)
			local fit = Measure(ent, parent, bone, job[4], job[5])
			if not fit then
				fits[mdl].asked, waiting[mdl .. slot] = nil, nil
				return
			end
			fit.gone = gone.gone
			fit.soak = Soak(fit) or false
			fit.tris = nil
			if not fits[mdl][slot] then fits[mdl][slot] = fit end
			waiting[mdl .. slot] = nil
		end)
	end
	sliceEnd = SysTime() + (hurry > CurTime() and 0.006 or 0.001)
	local ok, err = coroutine.resume(working)
	sliceEnd = nil
	if not ok then ErrorNoHalt("[stumps] " .. tostring(err) .. "\n") end
	if not ok or coroutine.status(working) == "dead" then working, measuring = nil, nil end
end)
-- the same for the wound that is bent onto it
local function AskWound(fit, key, bones, kind, roll)
	if waiting[key] and waiting[key] > CurTime() then return end
	waiting[key], hurry = CurTime() + 2, CurTime() + 0.5
	table.insert(ahead, 1, { fn = function() Wound(fit, key, bones, kind, roll) waiting[key] = nil end })
end
-- the wounds themselves are read once, right at the start
for bones = 1, 2 do for kind = 1, 3 do ahead[#ahead + 1] = { fn = function() Source(bones, kind) end } end end
-- true: it is being measured, nothing to draw yet
local function Next(ent, mdl, bone, guess, free)
	local key = mdl .. (free and "free" or "") .. bone
	-- An overdue background job still owns this fit. Don't repeat the
	-- entire measurement synchronously in the draw hook while it runs.
	if measuring == key then return true end
	-- (it went wrong or takes too long: at once then)
	if waiting[key] then return waiting[key] > CurTime() end
	waiting[key] = CurTime() + 1.2
	hurry = CurTime() + 0.5
	table.insert(ahead, 1, { ent, mdl, ent:GetBoneName(bone), guess, free })
	return true
end

-- how the end of this bone is closed; nil while it is being measured
local function FitOf(ent, mdl, parent, bone, guess, free)
	local list = fits[mdl]
	if not list then list = {} fits[mdl] = list end
	local slot = free and "free" .. bone or bone
	local fit = list[slot]
	if fit then return fit end
	local t0 = SysTime()
	if Next(ent, mdl, bone, guess, free) then return end
	fit = Measure(ent, parent, bone, guess, free)
	if not fit then return end
	Gone(ent, bone, fit)
	list[slot] = fit
	if cvPrint:GetBool() then
		print(string.format("[stump] %s %s%s: joint %.1f, ends %.1f, thick %.2f, off %.2f %.2f, past %.2f, deep %.1f, %d triangles, %.1f ms", mdl, ent:GetBoneName(bone), free and " (came off)" or "", fit.len, fit.stop, fit.r, fit.cx, fit.cy, fit.past or 0, fit.deep or 0, fit.n or 0, (SysTime() - t0) * 1000))
	end
	return fit
end

-- pos, ang: the bone the fit was measured in. soakAt: the same as a matrix
local function DrawWound(ent, name, mdl, fit, slot, bones, kind, roll, pos, ang, soakAt, size)
	local key = mdl .. "|" .. slot .. "|" .. bones .. kind .. "|" .. roll
	local wound = built[key]
	if wound == nil then AskWound(fit, key, bones, kind, roll) end
	local holder = wound and Holder(ent, name)
	if not IsValid(holder) then return end
	local far = EyePos():DistToSqr(pos) > 900 * 900
	local small
	if size and size ~= 1 then small = Matrix() small:Scale(Vector(size, size, size)) end
	holder:SetPos(pos)
	holder:SetRenderOrigin(pos)
	holder:SetRenderAngles(ang)
	for i = 1, #wound do
		local part = wound[i]
		if not far or MAIN[part.name] then
			holder.part = small and { Mesh = part.Mesh, Material = part.Material, Matrix = small } or part
			holder:DrawModel()
		end
	end
	if fit.soak then
		-- (see-through, and the body itself is not drawn yet: it goes on top afterwards)
		wet[#wet + 1] = { fit.soak, soakAt, holder, wound[1] }
	end
	holder.part = nil
end

-- For a piece that came off (gib/cl_limbs.lua). free: the end it was cut off at, in the space of that
-- bone; otherwise the end where this bone is missing, in the space of the one above.
-- Gives the place where everything that is gone has to be folded to, nil while it is not known
function hg.LimbFit(ent, bone, guess, free)
	local parent = ent:GetBoneParent(bone)
	if not parent or parent < 0 then return end
	local fit = FitOf(ent, ent:GetModel() or "", parent, bone, guess, free)
	if not fit then return end
	if not fit.foldAt then fit.foldAt = fit.axis * fit.fold + fit.side * (fit.fx or fit.cx) + fit.up * (fit.fy or fit.cy) end
	return fit, fit.foldAt
end
function hg.DrawLimbWound(ent, mdl, fit, bone, free, bones, kind, roll, pos, ang, size)
	if not Source(bones, kind) then return end
	local at = Matrix()
	at:SetTranslation(pos)
	at:SetAngles(ang)
	if size ~= 1 then at:Scale(Vector(size, size, size)) end
	DrawWound(ent, free and "free" or "tip", mdl, fit, free and "free" .. bone or bone, bones, kind, roll, pos, ang, at, size)
end

-- Everything from this bone on drawn together into the joint. Used while a stump is still being
-- measured, and for bodies that cannot be: a hand left where it was, with nothing between it and the
-- elbow, pulled the sleeve out to a long thin string
function hg.FoldAway(ent, bone)
	local m = ent:GetBoneMatrix(bone)
	if not m then return end
	local at = m:GetTranslation()
	local parent = ent:GetBoneParent(bone)
	local pm = parent and parent >= 0 and ent:GetBoneMatrix(parent)
	-- (never further off than the bone is long, wherever its own body has gone)
	if pm then
		local from, long = pm:GetTranslation(), ent:BoneLength(bone) or 11
		if long > 1 then at = from + (pm:GetForward()) * (long * 0.9) end
	end
	local mdl = ent:GetModel() or ""
	fits[mdl] = fits[mdl] or {}
	local below = fits[mdl].below or {}
	fits[mdl].below = below
	if not below[bone] then
		below[bone] = {}
		for id in pairs(Below(ent, bone)) do below[bone][#below[bone] + 1] = id end
	end
	for _, id in ipairs(below[bone]) do
		local bm = ent:GetBoneMatrix(id)
		if bm then
			bm:SetTranslation(at)
			bm:SetScale(NOTHING)
			ent:SetBoneMatrix(id, bm)
		end
	end
end

-- called for every body with something missing, with the bones of this frame ready
function hg.DrawStump(ent, ply, limb, bone, code)
	local cut, high = code >= 200 and code < 400, code >= 400
	local bones, kind = cut and 2 or 1, math.Clamp(code % 10, 1, 3)
	if not Source(bones, kind) then return false end
	local mdl = ent:GetModel() or ""
	local parent = ent:GetBoneParent(bone)
	if not parent or parent < 0 then return false end
	local fit = FitOf(ent, mdl, parent, bone, GUESS[((limb == "larm" or limb == "rarm") and "arm" or "leg") .. (cut and "cut" or "")])
	if not fit then return false end

	local m = ent:GetBoneMatrix(parent)
	if not m then return true end
	local pos, ang = m:GetTranslation(), m:GetAngles()

	-- into the limb, so that the skin closes behind the wound
	local foldAt = fit.axis * fit.fold + fit.side * (fit.fx or fit.cx) + fit.up * (fit.fy or fit.cy)
	-- Off at the shoulder or the thigh: what is left of the bone is drawn as long as it still is, so it
	-- ends in the same measured stump, only further up
	local soakAt = m
	if high then
		local keep = hg.HighKeep[limb]
		local short = Vector(keep, 1, 1)
		if not fit.rest then
			fit.rest = {}
			local lost = {}
			for i = 1, #fit.gone do lost[fit.gone[i]] = true end
			for id in pairs(Below(ent, parent)) do if id ~= parent and not lost[id] then fit.rest[#fit.rest + 1] = id end end
		end
		local whole, inv = Matrix(m), m:GetInverseTR()
		soakAt = Matrix(m)
		soakAt:Scale(short)
		ent:SetBoneMatrix(parent, soakAt)
		for i = 1, #fit.rest do
			local bm = ent:GetBoneMatrix(fit.rest[i])
			if bm then
				local p = inv * bm:GetTranslation()
				p.x = p.x * keep
				bm:SetTranslation(whole * p)
				bm:Scale(short)
				ent:SetBoneMatrix(fit.rest[i], bm)
			end
		end
		foldAt.x = foldAt.x * keep
		-- (the wound itself keeps its shape)
		pos = whole * (fit.axis * (fit.stop * (keep - 1)))
	end
	local fold = LocalToWorld(foldAt, angle_zero, m:GetTranslation(), ang)
	for i = 1, #fit.gone do
		local id = fit.gone[i]
		local bm = ent:GetBoneMatrix(id)
		if bm then
			bm:SetTranslation(fold)
			bm:SetScale(NOTHING)
			ent:SetBoneMatrix(id, bm)
		end
	end

	local roll = floor(code % 200 / 10)
	DrawWound(ent, limb, mdl, fit, bone, bones, kind, roll, pos, ang, Matrix(soakAt))
	return true
end