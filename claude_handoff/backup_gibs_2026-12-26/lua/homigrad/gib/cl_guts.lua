-- Intestines that come out of a belly (hg.AttachStomachGore, gib/init_sv.lua) and hang
-- out of a body torn in two (gib/sv_rip.lua). Ropes of gut: they slide out of the
-- hole, swing, pile up on the ground, drag behind whoever crawls away and lie still
-- once nothing moves them (then they cost next to nothing: one finished mesh).
-- Only a picture, every client has its own.

hg = hg or {}
local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local ROPE, HOLE = Material("models/fractured/gut_rope"), Material("models/fractured/gut_hole")
local FAR = 2600 * 2600
local MAX_AWAKE = 5 -- bodies that move at the same time, the nearest first
local all = {}
hg.Guts = all

-- nodes, how far apart, how thick; from/to: where on the hole the ends are (right, up),
-- no `to`: that end hangs free; no `from` either: a piece that is thrown out
local ROPES = {
	{ n = 44, len = 1.45, r = 1.02, from = { -0.6, -1 } },
	{ n = 26, len = 1.4, r = 0.92, from = { 1.7, 0.7 }, to = { -1.9, -0.2 } },
	{ n = 17, len = 1.35, r = 0.86, from = { 1.2, -1.6 }, to = { -1.4, 1.2 } },
	{ n = 15, len = 1.4, r = 0.95 },
}

local floorTr = { mask = MASK_SOLID_BRUSHONLY }
local rand = math.Rand

local function PosOf(ent, name)
	local b = ent:LookupBone(B .. name)
	local m = b and ent:GetBoneMatrix(b)
	if m then return m:GetTranslation(), m:GetAngles() end
end

-- the hole: where it is, out of the body, up along it, to its right
local function Anchor(S, ent)
	local pos, ang = PosOf(ent, "Spine")
	if not pos then return end
	local up, out = ang:Forward(), ang:Right() * -1
	if S.torn then return pos - up * 1.5 + out * 1, -up, out, ang:Up() end
	return pos + up * 1 + out * (S.deep or 6), out, up, up:Cross(out)
end

local function Start(S, ent)
	local pos, out, up, right = Anchor(S, ent)
	if not pos then return false end
	S.deep = ThatPlyIsFemale and ThatPlyIsFemale(ent) and 5.6 or 6.3
	S.x, S.y, S.z, S.px, S.py, S.pz, S.r, S.fl, S.rope, S.pin = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
	S.ropes, S.n, S.decals, S.awake, S.still = {}, 0, 0, true, 0
	for k, R in ipairs(ROPES) do
		if not (S.torn and k == 4) then
			local first = S.n + 1
			for i = 1, R.n do
				local n = S.n + 1
				S.n = n
				-- all of it is still inside, crumpled up behind the hole
				local p = pos + right * rand(-1.6, 1.6) + up * rand(-1.6, 1.6) + out * rand(-0.5, 0.8)
				S.x[n], S.y[n], S.z[n] = p.x, p.y, p.z
				local v = R.from and vector_origin or out * rand(150, 210) + UP * 60 + right * rand(-50, 50)
				S.px[n], S.py[n], S.pz[n] = p.x - v.x / 60, p.y - v.y / 60, p.z - v.z / 60
				-- thicker and thinner along the way
				local thick = R.r * (1 + 0.13 * math.sin(i * 1.9 + k) + 0.07 * math.sin(i * 0.7 + k * 2))
				if i == R.n and not R.to or i == 1 and not R.from then thick = thick * 0.45 end
				S.r[n], S.rope[n], S.fl[n] = thick, k, -1e9
			end
			S.ropes[#S.ropes + 1] = { a = first, b = S.n, len = R.len, r = R.r, from = R.from, to = R.to, k = k }
		end
	end
	return true
end

-- the parts of the body it slides off
local caps = {}
local function Capsules(ent, torn)
	for i = #caps, 1, -1 do caps[i] = nil end
	local function Add(a, b, r) if a and b then caps[#caps + 1] = { a.x, a.y, a.z, b.x - a.x, b.y - a.y, b.z - a.z, r } end end
	local pelvis, chest = PosOf(ent, "Pelvis"), PosOf(ent, "Spine2")
	Add(not torn and pelvis or PosOf(ent, "Spine1"), chest, 5)
	if torn then return end
	for _, s in ipairs({ "L_", "R_" }) do
		local hip, knee, foot = PosOf(ent, s .. "Thigh"), PosOf(ent, s .. "Calf"), PosOf(ent, s .. "Foot")
		Add(hip, knee, 3.9)
		Add(knee, foot, 2.9)
	end
end

local function Step(S, pos, out, up, right, dt, now)
	local X, Y, Z, PX, PY, PZ, Rd, FL, rope = S.x, S.y, S.z, S.px, S.py, S.pz, S.r, S.fl, S.rope
	local g = 480 * dt * dt
	local fast = 0
	for i = 1, S.n do
		local x, y, z = X[i], Y[i], Z[i]
		local vx, vy, vz = (x - PX[i]) * 0.975, (y - PY[i]) * 0.975, (z - PZ[i]) * 0.985
		local sp = vx * vx + vy * vy + vz * vz
		if sp > 36 then local k = 6 / math.sqrt(sp) vx, vy, vz = vx * k, vy * k, vz * k end
		if sp > fast then fast = sp end
		PX[i], PY[i], PZ[i] = x, y, z
		X[i], Y[i], Z[i] = x + vx, y + vy, z + vz - g
	end
	-- it does not come out all at once
	local slide = math.Clamp((now - S.at) / 1.9, 0, 1)
	slide = 0.1 + 0.9 * slide * slide * (3 - 2 * slide)
	for _ = 1, 7 do
		for _, R in ipairs(S.ropes) do
			local len = R.len * (R.from and slide or 1)
			if R.from then
				local p = pos + right * R.from[1] + up * R.from[2]
				local a = R.a
				X[a], Y[a], Z[a] = p.x - out.x, p.y - out.y, p.z - out.z
				X[a + 1], Y[a + 1], Z[a + 1] = p.x + out.x * 0.7, p.y + out.y * 0.7, p.z + out.z * 0.7
			end
			if R.to then
				local p = pos + right * R.to[1] + up * R.to[2]
				local b = R.b
				X[b], Y[b], Z[b] = p.x - out.x, p.y - out.y, p.z - out.z
				X[b - 1], Y[b - 1], Z[b - 1] = p.x + out.x * 0.7, p.y + out.y * 0.7, p.z + out.z * 0.7
			end
			for i = R.a, R.b - 1 do
				local dx, dy, dz = X[i + 1] - X[i], Y[i + 1] - Y[i], Z[i + 1] - Z[i]
				local d = math.sqrt(dx * dx + dy * dy + dz * dz)
				if d > 0.001 then
					local k = (d - len) / d * 0.5
					X[i], Y[i], Z[i] = X[i] + dx * k, Y[i] + dy * k, Z[i] + dz * k
					X[i + 1], Y[i + 1], Z[i + 1] = X[i + 1] - dx * k, Y[i + 1] - dy * k, Z[i + 1] - dz * k
				end
			end
			-- a gut does not kink: every other node keeps its distance
			local far = len * 1.82
			for i = R.a, R.b - 2 do
				local j = i + 2
				local dx, dy, dz = X[j] - X[i], Y[j] - Y[i], Z[j] - Z[i]
				local d2 = dx * dx + dy * dy + dz * dz
				if d2 < far * far and d2 > 0.0001 then
					local d = math.sqrt(d2)
					local k = (d - far) / d * 0.3
					X[i], Y[i], Z[i] = X[i] + dx * k, Y[i] + dy * k, Z[i] + dz * k
					X[j], Y[j], Z[j] = X[j] - dx * k, Y[j] - dy * k, Z[j] - dz * k
				end
			end
		end
	end
	-- they lie next to and on each other, not in each other
	if slide > 0.4 then
		for i = 1, S.n - 1 do
			local x, y, z, ri, ro = X[i], Y[i], Z[i], Rd[i], rope[i]
			for j = i + 1, S.n do
				local dx = X[j] - x
				if dx < 2.4 and dx > -2.4 then
					local dy = Y[j] - y
					if dy < 2.4 and dy > -2.4 and (rope[j] ~= ro or j - i > 3) then
						local dz = Z[j] - z
						local want = (ri + Rd[j]) * 0.92
						local d2 = dx * dx + dy * dy + dz * dz
						if d2 < want * want and d2 > 0.0001 then
							local d = math.sqrt(d2)
							local k = (d - want) / d * 0.22
							x, y, z = x + dx * k, y + dy * k, z + dz * k
							X[j], Y[j], Z[j] = X[j] - dx * k, Y[j] - dy * k, Z[j] - dz * k
						end
					end
				end
			end
			X[i], Y[i], Z[i] = x, y, z
		end
	end
	-- off the body
	for c = 1, #caps do
		local C = caps[c]
		local ax, ay, az, bx, by, bz = C[1], C[2], C[3], C[4], C[5], C[6]
		local l2 = math.max(bx * bx + by * by + bz * bz, 0.01)
		for i = 1, S.n do
			local dx, dy, dz = X[i] - ax, Y[i] - ay, Z[i] - az
			local t = (dx * bx + dy * by + dz * bz) / l2
			t = t < 0 and 0 or t > 1 and 1 or t
			dx, dy, dz = dx - bx * t, dy - by * t, dz - bz * t
			local want = C[7] + Rd[i] * 0.8
			local d2 = dx * dx + dy * dy + dz * dz
			if d2 < want * want and d2 > 0.01 then
				local k = (want / math.sqrt(d2) - 1) * 0.6
				X[i], Y[i], Z[i] = X[i] + dx * k, Y[i] + dy * k, Z[i] + dz * k
				-- it sticks to the cloth a little
				PX[i], PY[i], PZ[i] = PX[i] + (X[i] - PX[i]) * 0.12, PY[i] + (Y[i] - PY[i]) * 0.12, PZ[i] + (Z[i] - PZ[i]) * 0.12
			end
		end
	end
	-- and on the ground, where it drags
	for i = 1, S.n do
		local low = FL[i] + Rd[i] * 0.8
		if Z[i] < low then
			Z[i] = low
			PX[i], PY[i], PZ[i] = PX[i] + (X[i] - PX[i]) * 0.55, PY[i] + (Y[i] - PY[i]) * 0.55, low
			if S.decals < 6 and i % 9 == 0 and not S.pin[i] then
				S.pin[i], S.decals = true, S.decals + 1
				util.Decal("Blood", Vector(X[i], Y[i], Z[i] + 4), Vector(X[i], Y[i], Z[i] - 6))
			end
		end
	end
	return fast
end

-- a few of the nodes ask where the ground under them is, each frame others
local function Floors(S, share)
	local n = S.n
	local from = S.ask or 0
	local count = math.max(math.ceil(n * share), 1)
	for k = 1, count do
		local i = (from + k - 1) % n + 1
		local x, y, z = S.x[i], S.y[i], S.z[i]
		floorTr.start, floorTr.endpos = Vector(x, y, z + 9), Vector(x, y, z - 70)
		local tr = util.TraceLine(floorTr)
		if not tr.StartSolid then S.fl[i] = tr.Hit and tr.HitPos.z or -1e9 end
	end
	S.ask = (from + count) % n
end

local COS, SIN = {}, {}
for _, n in ipairs({ 4, 7 }) do
	COS[n], SIN[n] = {}, {}
	for i = 0, n do COS[n][i], SIN[n][i] = math.cos(i / n * math.pi * 2), math.sin(i / n * math.pi * 2) end
end

local mPos, mNor, mUV, mUser, mNext = mesh.Position, mesh.Normal, mesh.TexCoord, mesh.UserData, mesh.AdvanceVertex
local rings = {}
-- the skin round all the ropes; every: 1 each node, 2 every other one
local function Skin(S, sides, target)
	local C, N = COS[sides], SIN[sides]
	local faces = 0
	for _, R in ipairs(S.ropes) do faces = faces + (R.b - R.a) * sides end
	if target then mesh.Begin(target, MATERIAL_TRIANGLES, faces * 2) else mesh.Begin(MATERIAL_TRIANGLES, faces * 2) end
	for _, R in ipairs(S.ropes) do
		local side
		local prev
		for i = R.a, R.b do
			local a, b = math.max(i - 1, R.a), math.min(i + 1, R.b)
			local dir = Vector(S.x[b] - S.x[a], S.y[b] - S.y[a], S.z[b] - S.z[a])
			dir:Normalize()
			-- carried along, so that it never twists
			side = side and side - dir * side:Dot(dir) or dir:Cross(math.abs(dir.z) > 0.9 and Vector(1, 0, 0) or UP)
			if side:LengthSqr() < 0.001 then side = dir:Cross(Vector(0.6, 0.8, 0)) end
			side:Normalize()
			local other = dir:Cross(side)
			local ring = rings[i - R.a] or {}
			rings[i - R.a] = ring
			local c, r = Vector(S.x[i], S.y[i], S.z[i]), S.r[i]
			ring.v, ring.dir = (i - R.a) * R.len / 10.5 + R.k * 0.37, dir
			for s = 0, sides do
				local nor = side * C[s] + other * N[s]
				ring[s] = nor
				ring[s + 20] = c + nor * r
			end
			if prev then
				for s = 0, sides - 1 do
					local u1, u2 = s / sides, (s + 1) / sides
					local d1, d2 = prev.dir, ring.dir
					local function V(q, k, u, d)
						mPos(q[k + 20]) mNor(q[k]) mUV(0, u, q.v) mUser(d.x, d.y, d.z, 1) mNext()
					end
					V(prev, s, u1, d1) V(ring, s, u1, d2) V(ring, s + 1, u2, d2)
					V(prev, s, u1, d1) V(ring, s + 1, u2, d2) V(prev, s + 1, u2, d1)
				end
			end
			prev = ring
		end
	end
	mesh.End()
end

local function Hole(S, pos, out, up, right)
	local W, H, G = 5.6, 5, 6
	mesh.Begin(MATERIAL_TRIANGLES, G * G * 2)
	local function V(i, j)
		local a, b = i / G * 2 - 1, j / G * 2 - 1
		local x, y = a * W, b * H
		mPos(pos + right * x + up * y + out * (0.3 - x * x * 0.045 - y * y * 0.004))
		mNor((out + right * (a * 0.7)):GetNormalized())
		mUV(0, i / G, j / G)
		mUser(right.x, right.y, right.z, 1)
		mNext()
	end
	for i = 0, G - 1 do
		for j = 0, G - 1 do
			V(i, j) V(i + 1, j) V(i + 1, j + 1)
			V(i, j) V(i + 1, j + 1) V(i, j + 1)
		end
	end
	mesh.End()
end

local BOX = { [BOX_FRONT] = Vector(1, 0, 0), [BOX_BACK] = Vector(-1, 0, 0), [BOX_RIGHT] = Vector(0, -1, 0), [BOX_LEFT] = Vector(0, 1, 0), [BOX_TOP] = Vector(0, 0, 1), [BOX_BOTTOM] = Vector(0, 0, -1) }
local function Light(S, at, now)
	if (S.lightAt or 0) < now then
		S.lightAt, S.light = now + 0.2, S.light or {}
		at = at + UP * 3
		for k, d in pairs(BOX) do S.light[k] = render.ComputeLighting(at, d) + render.ComputeDynamicLighting(at, d) end
	end
	for k, c in pairs(S.light) do render.SetModelLighting(k, c.x, c.y, c.z) end
end

-- whose they are and where they hang now
local function BodyOf(S)
	if S.torn then return IsValid(S.ent) and S.ent end
	local gore = S.ent
	if not IsValid(gore) then return end
	local ent = gore:GetParent()
	if not IsValid(ent) then return end
	if ent:IsPlayer() then
		local rag = ent:GetNWEntity("FakeRagdoll")
		if IsValid(rag) then return rag end
	end
	return ent
end

local function Find()
	for _, class in ipairs({ "prop_dynamic", "prop_physics" }) do
		for _, e in ipairs(ents.FindByClass(class)) do
			local id = e:GetNWInt("hgGuts", 0)
			if id ~= 0 then
				local S = all[id]
				if not S then S = { at = CurTime() } all[id] = S end
				S.ent = e
			end
		end
	end
	for _, e in ipairs(ents.FindByClass("prop_ragdoll")) do
		if e:GetNWBool("hgTorsoSevered", false) then
			local id = "torn" .. e:EntIndex()
			if not all[id] or all[id].ent ~= e then all[id] = { at = CurTime(), torn = true, ent = e } end
		end
	end
end
hook.Add("EntityNetworkedVarChanged", "hg_guts", function(_, name) if name == "hgGuts" or name == "hgTorsoSevered" then timer.Simple(0, Find) end end)
timer.Create("hg_guts", 1.5, 0, Find)

local function Drop(id, S)
	if S.mesh then S.mesh:Destroy() end
	all[id] = nil
end

local order = {}
hook.Add("PostDrawOpaqueRenderables", "hg_guts", function(depth, sky, sky3d)
	if sky or sky3d or not next(all) then return end
	local now, eye = CurTime(), EyePos()
	local frame = FrameNumber()
	for i = #order, 1, -1 do order[i] = nil end
	for id, S in pairs(all) do
		local ent = BodyOf(S)
		if not IsValid(S.ent) then
			-- (the thing they hang on is made anew when somebody dies: it gets a moment)
			S.gone = S.gone or now + 1
			if S.gone < now then Drop(id, S) end
		elseif ent and not ent:IsDormant() then
			S.gone = nil
			S.d = ent:GetPos():DistToSqr(eye)
			S.body = ent
			if S.d < FAR then order[#order + 1] = S end
		end
	end
	if #order == 0 then return end
	table.sort(order, function(a, b) return a.d < b.d end)

	render.SuppressEngineLighting(true)
	for k, S in ipairs(order) do
		local ent = S.body
		if S.x or Start(S, ent) then
			local pos, out, up, right = Anchor(S, ent)
			if pos then
				local moved = not S.lastPos or S.lastPos:DistToSqr(pos) > 0.05 or S.lastOut:Dot(out) < 0.9995
				if moved then S.awake, S.still = true, 0 end
				-- carried off somewhere else at once (a teleport): they come along
				if S.lastPos and S.lastPos:DistToSqr(pos) > 10000 then
					local by = pos - S.lastPos
					for i = 1, S.n do
						S.x[i], S.y[i], S.z[i] = S.x[i] + by.x, S.y[i] + by.y, S.z[i] + by.z
						S.px[i], S.py[i], S.pz[i] = S.px[i] + by.x, S.py[i] + by.y, S.pz[i] + by.z
					end
				end
				if S.awake and k <= MAX_AWAKE and S.frame ~= frame then
					local dt = math.Clamp(now - (S.frame and S.seen or now), 0, 0.066)
					S.frame, S.seen = frame, now
					S.lastPos, S.lastOut = pos, out
					S.rest = (S.rest or 0) + dt
					if S.rest >= 1 / 60 then
						Capsules(ent, S.torn)
						Floors(S, 0.34)
						local fast = 0
						while S.rest >= 1 / 60 do
							S.rest = S.rest - 1 / 60
							fast = Step(S, pos, out, up, right, 1 / 60, now)
						end
						S.still = fast < 0.02 and S.still + 1 or 0
						if S.still > 25 and now - S.at > 3 then
							S.awake = false
							if S.mesh then S.mesh:Destroy() end
							S.mesh = Mesh(ROPE)
							Skin(S, 7, S.mesh)
						end
					end
				end
				Light(S, pos, now)
				if not S.torn then
					render.SetMaterial(HOLE)
					Hole(S, pos, out, up, right)
				end
				render.SetMaterial(ROPE)
				if S.awake or not S.mesh then Skin(S, S.d < 250000 and 7 or 4) else S.mesh:Draw() end
			end
		end
	end
	render.SuppressEngineLighting(false)
end)