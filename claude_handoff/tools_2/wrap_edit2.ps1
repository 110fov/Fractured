Go 'lua\homigrad\cl_bandage_wraps.lua' {
Cut-F '-- the finished ones: built once for everybody with that body
local function Solid(m, name, turns, seed)' '		m.solid[key] = s
	end
	return s
end' '-- the finished ones: built once for everybody with that body. ph: which way round it ends, in
-- eighths. returns the cloth, and with a bandage what goes over it: { mesh, material, how much }
local function Solid(m, name, turns, ph, soaked)
	local rings = m.zones[name]
	if not rings then return end
	local band = ZONES[name].band
	ph = floor(ph) % 8
	local key = name .. turns .. "/" .. ph
	local s = m.solid[key]
	if s == nil then
		local function Build(mat, fill)
			local tris = {}
			fill(function(p, n, u, v, r, g, b, t) tris[#tris + 1] = { pos = p, normal = n, u = u, v = v, userdata = { t.x, t.y, t.z, 1 } } end)
			if #tris < 3 then return end
			local out = Mesh(mat)
			out:BuildFromTriangles(tris)
			return out
		end
		s = { Build(band and W.Rubber or W.Mat, function(fn) Emit(rings, 1, turns, ph / 8, fn) end), {} }
		if not band then
			local soak = math.Clamp((turns - 1) / 5, 0.2, 1)
			local size, top = Soaked(rings, soak)
			local mat = W.Blood[1 + ph % 2]
			local spot = (ph / 8 + 0.06) % 1
			local under = Build(mat, function(fn) Stain(rings, 1, turns - 1, turns, ph / 8, spot, size, fn) end)
			local over = Build(mat, function(fn) Stain(rings, turns, turns, turns, ph / 8, spot, size, fn) end)
			local tape = Build(W.Tape, function(fn) Tape(rings, turns, ph / 8, fn, 0, 1) end)
			if under then s[2][#s[2] + 1] = { under, mat, 1 } end
			if over then s[2][#s[2] + 1] = { over, mat, top } end
			if tape then s[2][#s[2] + 1] = { tape, W.Tape } end
		end
		m.solid[key] = s
	end
	return s
end'
Sub-F 'function W.Light(pos, k)' 'function W.Light(pos, k, cap)
	cap = cap or 1.6'
Sub-F 'min(l.x * (k or 1) + amb.x, 1.6), min(l.y * (k or 1) + amb.y, 1.6), min(l.z * (k or 1) + amb.z, 1.6))' 'min(l.x * (k or 1) + amb.x, cap), min(l.y * (k or 1) + amb.y, cap), min(l.z * (k or 1) + amb.z, cap))'
Sub-F 'return m * LerpVector(at - floor(at), ring.rows[2][j], ring.rows[2][j + 1]), ring' 'return m * LerpVector(at - floor(at), ring.mid[j], ring.mid[j + 1]), ring'
Cut-F '-- one that is being put on
function W.Part(ent, name, turns, phase, soak, base)' '	mesh.End()
	cam.PopModelMatrix()
	W.LightOff()
end' '-- triangles that are different every frame
local function Loose(mat, fill)
	local list, n = {}, 0
	fill(function(...) n = n + 1 list[n] = { ... } end)
	if n < 3 then return end
	render.SetMaterial(mat)
	mesh.Begin(MATERIAL_TRIANGLES, floor(n / 3))
	for i = 1, n do Vertex(unpack(list[i])) end
	mesh.End()
end

-- one that is being put on. tape: 0..1, the strips over its end
function W.Part(ent, name, turns, phase, soak, base, tape)
	local at, _, _, m, rings = W.Where(ent, name)
	if not m or turns <= 0.03 or Lost(ent, ZONES[name].bone) then return end
	-- (an arm held up to the face would fill the view with rubber)
	local band = ZONES[name].band
	if band and Inside(ent, at, 11) then return end
	local tris, strips = 0, #rings[1].rows - 1
	for i = 1, math.ceil(turns) do tris = tris + (i > turns and floor((turns - i + 1) * SEG + 0.5) or SEG) * strips * 2 end
	if tris < 1 then return end
	W.Light(m * rings[1].c, not band and 0.8 or nil, not band and 1.12 or nil)
	render.SetMaterial(band and W.Rubber or W.Mat)
	cam.PushModelMatrix(m)
	mesh.Begin(MATERIAL_TRIANGLES, tris)
	Emit(rings, 1, turns, phase, Vertex, base)
	mesh.End()
	if not band and soak > 0.03 then
		local size, top = Soaked(rings, soak)
		local mat = W.Blood[1 + floor(phase * 8 + 0.5) % 2]
		local spot, total = (phase + 0.06) % 1, math.ceil(turns)
		-- (under a new turn it is gone for a moment, and comes back through it)
		if total > 1 then mat:SetFloat("$alpha", 0.55) Loose(mat, function(fn) Stain(rings, total - 1, total - 1, turns, phase, spot, size, fn, base) end) end
		mat:SetFloat("$alpha", (total == 1 and 0.8 or top * 0.55) * math.Clamp((turns - total + 1) * 1.6, 0, 1))
		Loose(mat, function(fn) Stain(rings, total, total, turns, phase, spot, size, fn, base) end)
		mat:SetFloat("$alpha", 1)
	end
	if (tape or 0) > 0 then Loose(W.Tape, function(fn) Tape(rings, math.ceil(turns), phase, fn, base, tape) end) end
	cam.PopModelMatrix()
	W.LightOff()
end'
Cut-F '			local s = Solid(model, zone, math.Clamp(floor(turns), 2, KEEP), id)' '				cam.PopModelMatrix()
				W.LightOff()
			end' '			turns = math.Clamp(floor(turns), 2, KEEP)
			-- the way round it was put on, for whoever saw that; and it goes on coming through
			local who = IsValid(ply) and ply or ent
			local ph = who.hgWrapPhase and who.hgWrapPhase[zone] or id * 3 + #zone
			who.hgWrapAt = who.hgWrapAt or {}
			local since = who.hgWrapAt[zone]
			if not since or since[1] ~= turns then since = { turns, CurTime() } who.hgWrapAt[zone] = since end
			local s = Solid(model, zone, turns, ph)
			if s and s[1] then
				W.Light(m * model.zones[zone][1].c, 0.8, 1.12)
				cam.PushModelMatrix(m)
				render.SetMaterial(W.Mat)
				s[1]:Draw()
				if EyePos():DistToSqr(ent:GetPos()) < 1400 * 1400 then
					local grown = 0.55 + 0.45 * math.Clamp((CurTime() - since[2]) / 40, 0, 1)
					for _, o in ipairs(s[2]) do
						if o[3] then o[2]:SetFloat("$alpha", o[3] * grown) end
						render.SetMaterial(o[2])
						o[1]:Draw()
						if o[3] then o[2]:SetFloat("$alpha", 1) end
					end
				end
				cam.PopModelMatrix()
				W.LightOff()
			end'
Sub-F '			if s then
				W.Light(m * model.zones[zone][1].c)
				render.SetMaterial(W.Rubber)
				cam.PushModelMatrix(m)
				s:Draw()' '			if s and s[1] then
				W.Light(m * model.zones[zone][1].c)
				render.SetMaterial(W.Rubber)
				cam.PushModelMatrix(m)
				s[1]:Draw()'
Cut-F '-- a flat strip of the same cloth between two points. side: the way its width goes
function W.Strip(a, b, side, wide, slack, light, mat)' '		P(i, -1, true) P(i + 1, -1, true) P(i + 1, 1, true)
	end
	mesh.End()
	W.LightOff()
end' '-- a strip of the same cloth between two points. side: the way its width goes, from: how wide it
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
end'
}