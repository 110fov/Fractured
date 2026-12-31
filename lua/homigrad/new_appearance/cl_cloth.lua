-- fractured: cloth that hangs, the skirt of a qamis and the corners of a keffiyeh.
-- The models have a few rows of bones in the loose parts. Those are swung here: chains of
-- four points that fall, drag behind, hold on to their neighbours and are kept outside the
-- legs, the chest and the floor. Plain numbers only, nothing is made anew while it runs, and
-- it is worked out once a frame however often the body is drawn in it
hg = hg or {}
hg.Cloth = hg.Cloth or {}
local C = hg.Cloth

local on = CreateClientConVar("hg_cloth_physics", "1", true, false, "Qamis and keffiyeh swing with the body (0: they hang still)", 0, 1)
local sqrt, min, max, abs = math.sqrt, math.min, math.max, math.abs
local band, rshift = bit.band, bit.rshift

local FAR = 1700 -- beyond this it hangs still
local MID = 700 -- beyond this it is worked out more roughly
local FOLLOW = 0.72 -- how much of your own way it simply goes along with
local PULL = { 0, 0.1, 0.035, 0.02 } -- back to how it was cut, row by row
local DROP = 700 -- how fast it falls
local BIG, SMALL = 5.5, 4.7 -- how thick a leg in trousers is: at the hip, at the ankle
local KNEE = 5.3
local LIE = 0.42 -- the same while it lies on bent legs
local EASE = 1.1 -- a leg that comes in from the side pushes a little at first, not all at once
local SOAK = 0.92 -- how much of a push is only a push, and does not fling it away
local SHOVE = 100 -- how fast a leg can push it aside, each time round
local QUICK = 460 -- no point ever moves faster than this past the body

---------------------------------------------------------------------------
-- what is known about each model (cl_cloth_shapes.lua), made ready the first time
---------------------------------------------------------------------------
local B = "ValveBiped.Bip01_"
-- a point and a direction as seen from a bone. b: three rows of four, as it was bound
local function ToLocal(b, x, y, z)
	x, y, z = x - b[4], y - b[8], z - b[12]
	return b[1] * x + b[5] * y + b[9] * z, b[2] * x + b[6] * y + b[10] * z, b[3] * x + b[7] * y + b[11] * z
end
local function Turn(b, x, y, z)
	return b[1] * x + b[5] * y + b[9] * z, b[2] * x + b[6] * y + b[10] * z, b[3] * x + b[7] * y + b[11] * z
end
local function Unit(x, y, z)
	local l = sqrt(x * x + y * y + z * z)
	if l < 1e-6 then return 0, 0, 1 end
	return x / l, y / l, z / l
end

local ready = {}
function C.Shape(path)
	local S = ready[path]
	if S ~= nil then return S end
	local raw = C.Shapes and C.Shapes[path]
	if not raw then ready[path] = false return false end
	S = { chains = {}, legs = {}, hold = {}, knees = {}, n = 0 }
	ready[path] = S
	S.skirt = raw.bones[B .. "Pelvis"] ~= nil
	S.anchor = S.skirt and B .. "Pelvis" or B .. "Spine4"
	S.need = { S.anchor }
	local A = raw.bones[S.anchor]
	-- up, as the body sees it while it stands: hanging straight down is how it was cut
	S.ux, S.uy, S.uz = Turn(A, 0, 0, 1)
	if S.skirt then
		for i, side in ipairs({ "L_", "R_" }) do
			local t, c, f = B .. side .. "Thigh", B .. side .. "Calf", B .. side .. "Foot"
			S.need[#S.need + 1], S.need[#S.need + 2], S.need[#S.need + 3] = t, c, f
			S.legs[i] = { raw.bones[t], raw.bones[c], raw.bones[f] }
		end
	end
	for c, ch in ipairs(raw.chains) do
		local o, p = ch[2], { ch[3], ch[4], ch[5], ch[6] }
		local H = { name = ch[1], rest = {}, len = {} }
		H.ox, H.oy, H.oz = Turn(A, o[1], o[2], o[3])
		-- the way round the body: the pieces are never turned about it by mistake
		local dx, dy, dz = Unit(p[4][1] - p[1][1], p[4][2] - p[1][2], p[4][3] - p[1][3])
		H.tx, H.ty, H.tz = Turn(A, Unit(o[2] * dz - o[3] * dy, o[3] * dx - o[1] * dz, o[1] * dy - o[2] * dx))
		for i = 1, 4 do
			local x, y, z = ToLocal(A, p[i][1], p[i][2], p[i][3])
			H.rest[i] = { x, y, z }
			if i < 4 then
				local a, b = p[i], p[i + 1]
				H.len[i] = sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
			end
			-- which bit of each leg this point must stay in front of, and which way "in front" is there
			for s, leg in ipairs(S.legs) do
				local hip, knee, foot = leg[1], leg[2], leg[3]
				local low = p[i][3] < knee[12]
				local from, to = low and knee or hip, low and foot or knee
				local f = math.Clamp((from[12] - p[i][3]) / (from[12] - to[12]), 0, 1)
				local cx, cy, cz = from[4] + (to[4] - from[4]) * f, from[8] + (to[8] - from[8]) * f, from[12] + (to[12] - from[12]) * f
				local lx, ly, lz = Unit(to[4] - from[4], to[8] - from[8], to[12] - from[12])
				local k = o[1] * lx + o[2] * ly + o[3] * lz
				local nx, ny, nz = Unit(o[1] - lx * k, o[2] - ly * k, o[3] - lz * k)
				local tx, ty, tz = ny * lz - nz * ly, nz * lx - nx * lz, nx * ly - ny * lx
				local rx, ry, rz = p[i][1] - cx, p[i][2] - cy, p[i][3] - cz
				local out, across = rx * nx + ry * ny + rz * nz, rx * tx + ry * ty + rz * tz
				local r = low and SMALL + (1 - f) * 0.7 or BIG - f * 0.8
				-- (never more than it has while you just stand there)
				local need = across * across < r * r and sqrt(r * r - across * across) or 0
				if need > out - 0.1 then r = sqrt(max(out - 0.1, 0) ^ 2 + across * across) end
				local bone = from
				local a1, a2, a3 = Turn(bone, nx, ny, nz)
				local b1, b2, b3 = Turn(bone, tx, ty, tz)
				local len = sqrt((to[4] - from[4]) ^ 2 + (to[8] - from[8]) ^ 2 + (to[12] - from[12]) ^ 2) * f
				S.hold[#S.hold + 1] = { (c - 1) * 4 + i, ((s - 1) * 3 + (low and 3 or 2) - 1) * 16, len, a1, a2, a3, b1, b2, b3, r * r }
			end
		end
		-- the knee sticks out between two points
		for s, leg in ipairs(S.legs) do
			local hip, knee = leg[1], leg[2]
			local a, b = p[2], p[3]
			local k = math.Clamp((a[3] - knee[12]) / (a[3] - b[3]), 0, 1)
			local rx, ry, rz = a[1] + (b[1] - a[1]) * k - knee[4], a[2] + (b[2] - a[2]) * k - knee[8], a[3] + (b[3] - a[3]) * k - knee[12]
			local out, across = rx * o[1] + ry * o[2] + rz * o[3], rx * -o[2] + ry * o[1]
			local r, need = KNEE, across * across < KNEE * KNEE and sqrt(KNEE * KNEE - across * across) or 0
			if need > out - 0.1 then r = sqrt(max(out - 0.1, 0) ^ 2 + across * across) end
			local q = { k, ((s - 1) * 3 + 1) * 16, r * r }
			q[4], q[5], q[6] = Turn(hip, o[1], o[2], o[3])
			q[7], q[8], q[9] = Turn(knee, o[1], o[2], o[3])
			q[10], q[11], q[12] = Turn(hip, -o[2], o[1], 0)
			q[13] = (c - 1) * 4 + 2
			q[14] = o[2] < 0 and -o[2] * 0.6 or o[2] * -0.6 -- (behind, the hollow of the knee is the other way)
			S.knees[#S.knees + 1] = q
		end
		-- where it lies on the legs: seen from each thigh and shin, and how much each of them has to say
		if S.skirt then
			H.lie = {}
			local left = math.Clamp(0.5 + o[1] * 0.75, 0, 1)
			H.front = math.Clamp(0.55 - o[2], 0, 1) -- (behind it simply hangs)
			for i = 2, 4 do
				local shin = i == 2 and 0 or i == 3 and 0.7 or 1
				local L = {}
				for s, leg in ipairs(S.legs) do
					local side = (s == 1 and left or 1 - left) * H.front
					for k = 1, 2 do
						local w = side * (k == 1 and 1 - shin or shin)
						if w > 0.001 then
							local x, y, z = ToLocal(leg[k], p[i][1], p[i][2], p[i][3])
							L[#L + 1] = { ((s - 1) * 3 + k) * 16, w, x, y, z }
						end
					end
				end
				H.lie[i] = L
			end
		end
		S.chains[c] = H
	end
	-- who hangs next to whom. The skirt goes all the way round
	S.ring = {}
	local function Tie(a, b)
		for i = 2, 4 do
			local x, y = raw.chains[a][i + 2], raw.chains[b][i + 2]
			S.ring[#S.ring + 1] = { (a - 1) * 4 + i, (b - 1) * 4 + i, sqrt((x[1] - y[1]) ^ 2 + (x[2] - y[2]) ^ 2 + (x[3] - y[3]) ^ 2) }
		end
	end
	for c = 1, #raw.chains do
		local nxt = c + 1
		if S.skirt then Tie(c, c % #raw.chains + 1)
		elseif raw.chains[nxt] and string.sub(raw.chains[nxt][1], 1, -3) == string.sub(raw.chains[c][1], 1, -3) then Tie(c, nxt) end
	end
	S.at, S.piece, S.lie, S.front = {}, {}, {}, {}
	for c = 1, #S.chains do
		for i = 1, 4 do
			S.at[#S.at + 1] = S.chains[c].rest[i]
			S.front[#S.at] = i > 1 and S.chains[c].front or 0
			for _, l in ipairs(S.chains[c].lie and S.chains[c].lie[i] or {}) do S.lie[#S.lie + 1] = { #S.at, l[1], l[2], l[3], l[4], l[5] } end
		end
		for i = 1, 3 do S.piece[#S.piece + 1] = { (c - 1) * 4 + i, S.chains[c].len[i] } end
	end
	S.n = #raw.chains * 4
	return S
end

---------------------------------------------------------------------------
-- one step. M: the bones as rows of numbers, 16 for each of S.need, one after the other
---------------------------------------------------------------------------
function C.New(S)
	local st = { x = {}, y = {}, z = {}, px = {}, py = {}, pz = {}, rx = {}, ry = {}, rz = {}, tx = {}, ty = {}, tz = {}, M = {}, dt = 0 }
	for i = 1, S.n do st.x[i], st.y[i], st.z[i] = 0, 0, 0 end
	return st
end

-- where everything would hang if it did not move
local function Rest(S, st)
	local M, rx, ry, rz = st.M, st.rx, st.ry, st.rz
	local a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12 = M[1], M[2], M[3], M[4], M[5], M[6], M[7], M[8], M[9], M[10], M[11], M[12]
	local at = S.at
	for n = 1, S.n do
		local p = at[n]
		local x, y, z = p[1], p[2], p[3]
		rx[n], ry[n], rz[n] = a1 * x + a2 * y + a3 * z + a4, a5 * x + a6 * y + a7 * z + a8, a9 * x + a10 * y + a11 * z + a12
	end
end

function C.Reset(S, st)
	Rest(S, st)
	for i = 1, S.n do
		st.x[i], st.y[i], st.z[i] = st.rx[i], st.ry[i], st.rz[i]
		st.px[i], st.py[i], st.pz[i] = st.rx[i], st.ry[i], st.rz[i]
	end
	st.ax, st.ay, st.az, st.dt = st.M[4], st.M[8], st.M[12], 0
end

-- outside the legs. A point that a leg went right through comes back out on the side it was on
local function Legs(S, st, X, Y, Z, PX, PY, PZ, free, shove)
	local M, ease = st.M, PX and EASE or EASE * 3
	local hold, knees = S.hold, S.knees
	for k = 1, #hold do
			local L = hold[k]
			local i, b = L[1], L[2]
			local m1, m2, m3, m5, m6, m7, m9, m10, m11 = M[b + 1], M[b + 2], M[b + 3], M[b + 5], M[b + 6], M[b + 7], M[b + 9], M[b + 10], M[b + 11]
			-- (x of a bone runs along it)
			local len = L[3]
			local dx, dy, dz = X[i] - M[b + 4] - m1 * len, Y[i] - M[b + 8] - m5 * len, Z[i] - M[b + 12] - m9 * len
			local u, v, w = L[7], L[8], L[9]
			local across = dx * (m1 * u + m2 * v + m3 * w) + dy * (m5 * u + m6 * v + m7 * w) + dz * (m9 * u + m10 * v + m11 * w)
			local room = L[10] - across * across
			if room > 0 then
				u, v, w = L[4], L[5], L[6]
				local nx, ny, nz = m1 * u + m2 * v + m3 * w, m5 * u + m6 * v + m7 * w, m9 * u + m10 * v + m11 * w
				local push = min(sqrt(room) - (dx * nx + dy * ny + dz * nz), room * ease, shove) * free
				if push > 0 then
					nx, ny, nz = nx * push, ny * push, nz * push
					X[i], Y[i], Z[i] = X[i] + nx, Y[i] + ny, Z[i] + nz
					if PX then PX[i], PY[i], PZ[i] = PX[i] + nx * SOAK, PY[i] + ny * SOAK, PZ[i] + nz * SOAK end
				end
			end
	end
	for s = 1, #knees do
			local q = knees[s]
			local h, a = q[2], q[13]
			local k, b, e = q[1], a + 1, h + 16
			local dx, dy, dz = X[a] + (X[b] - X[a]) * k - M[e + 4], Y[a] + (Y[b] - Y[a]) * k - M[e + 8], Z[a] + (Z[b] - Z[a]) * k - M[e + 12]
			local u, v, w = q[10], q[11], q[12]
			local across = dx * (M[h + 1] * u + M[h + 2] * v + M[h + 3] * w) + dy * (M[h + 5] * u + M[h + 6] * v + M[h + 7] * w) + dz * (M[h + 9] * u + M[h + 10] * v + M[h + 11] * w)
			local room = q[3] - across * across
			if room > 0 then
				-- (half way between the front of the thigh and the front of the shin. The two cancel out
				-- where the knee is folded right up: there it is wherever the knee points)
				u, v, w = q[4], q[5], q[6]
				local nx, ny, nz = M[h + 1] * u + M[h + 2] * v + M[h + 3] * w, M[h + 5] * u + M[h + 6] * v + M[h + 7] * w, M[h + 9] * u + M[h + 10] * v + M[h + 11] * w
				u, v, w = q[7], q[8], q[9]
				local fold = q[14]
				nx, ny, nz = Unit(nx + M[e + 1] * u + M[e + 2] * v + M[e + 3] * w + (M[h + 1] - M[e + 1]) * fold,
					ny + M[e + 5] * u + M[e + 6] * v + M[e + 7] * w + (M[h + 5] - M[e + 5]) * fold,
					nz + M[e + 9] * u + M[e + 10] * v + M[e + 11] * w + (M[h + 9] - M[e + 9]) * fold)
				local push = min(sqrt(room) - (dx * nx + dy * ny + dz * nz), room * ease, shove) * free
				if push > 0 then
					push = push / ((1 - k) * (1 - k) + k * k)
					local g, i = push * (1 - k), push * k
					X[a], Y[a], Z[a] = X[a] + nx * g, Y[a] + ny * g, Z[a] + nz * g
					X[b], Y[b], Z[b] = X[b] + nx * i, Y[b] + ny * i, Z[b] + nz * i
					if PX then
						g, i = g * SOAK, i * SOAK
						PX[a], PY[a], PZ[a] = PX[a] + nx * g, PY[a] + ny * g, PZ[a] + nz * g
						PX[b], PY[b], PZ[b] = PX[b] + nx * i, PY[b] + ny * i, PZ[b] + nz * i
					end
				end
			end
	end
end

-- where the skirt lies while the legs are bent: over the thighs and the knees in front, straight
-- down behind, spread out where it reaches the floor. Worked out afresh from the legs every time,
-- so it cannot shake
local function Drape(S, st, bent, floor)
	local M, RX, RY, RZ, TX, TY, TZ = st.M, st.rx, st.ry, st.rz, st.tx, st.ty, st.tz
	local n, lie, at, chains, piece = S.n, S.lie, S.front, S.chains, S.piece
	for i = 1, n do
		local off = 1 - at[i] * bent
		TX[i], TY[i], TZ[i] = RX[i] * off, RY[i] * off, RZ[i] * off
	end
	for k = 1, #lie do
		local l = lie[k]
		local i, b, q, x, y, z = l[1], l[2], l[3] * bent, l[4], l[5], l[6]
		TX[i] = TX[i] + (M[b + 1] * x + M[b + 2] * y + M[b + 3] * z + M[b + 4]) * q
		TY[i] = TY[i] + (M[b + 5] * x + M[b + 6] * y + M[b + 7] * z + M[b + 8]) * q
		TZ[i] = TZ[i] + (M[b + 9] * x + M[b + 10] * y + M[b + 11] * z + M[b + 12]) * q
	end
	for r = 1, 3 do
		if floor then
			for c = 1, #chains do
				local H, base = chains[c], (c - 1) * 4
				local ox, oy = M[1] * H.ox + M[2] * H.oy + M[3] * H.oz, M[5] * H.ox + M[6] * H.oy + M[7] * H.oz
				for i = base + 2, base + 4 do
					local under = floor - TZ[i]
					if under > 0 then TX[i], TY[i], TZ[i] = TX[i] + ox * under * 0.3, TY[i] + oy * under * 0.3, floor end
				end
			end
		end
		Legs(S, st, TX, TY, TZ, nil, nil, nil, 1, 99)
		if r < 3 then
			for k = 1, #piece do
				local p = piece[k]
				local a = p[1]
				local b = a + 1
				local dx, dy, dz = TX[b] - TX[a], TY[b] - TY[a], TZ[b] - TZ[a]
				local d = sqrt(dx * dx + dy * dy + dz * dz)
				if d > p[2] then
					d = p[2] / d
					TX[b], TY[b], TZ[b] = TX[a] + dx * d, TY[a] + dy * d, TZ[a] + dz * d
				end
			end
		end
	end
	for i = 1, n do
		RX[i], RY[i], RZ[i] = RX[i] + (TX[i] - RX[i]) * bent, RY[i] + (TY[i] - RY[i]) * bent, RZ[i] + (TZ[i] - RZ[i]) * bent
	end
end

function C.Step(S, st, dt, rounds, floor)
	local M, X, Y, Z, PX, PY, PZ, RX, RY, RZ = st.M, st.x, st.y, st.z, st.px, st.py, st.pz, st.rx, st.ry, st.rz
	local mx, my, mz = M[4] - st.ax, M[8] - st.ay, M[12] - st.az
	-- somewhere else all of a sudden
	if mx * mx + my * my + mz * mz > 6400 then C.Reset(S, st) return end
	st.ax, st.ay, st.az = M[4], M[8], M[12]
	mx, my, mz = mx * FOLLOW, my * FOLLOW, mz * FOLLOW
	Rest(S, st)
	local f = dt * 60
	-- crouched down it lies on the legs, and what lies on something does not swing
	local air, bent = 0.91, 0
	if S.skirt then
		local ux, uy, uz = S.ux, S.uy, S.uz
		ux, uy, uz = M[1] * ux + M[2] * uy + M[3] * uz, M[5] * ux + M[6] * uy + M[7] * uz, M[9] * ux + M[10] * uy + M[11] * uz
		-- (a thigh runs along x of its bone: down while you stand)
		bent = 1 + max(ux * M[17] + uy * M[21] + uz * M[25], ux * M[65] + uy * M[69] + uz * M[73])
		-- (or a shin that is kicked up behind)
		bent = max(bent, 0.8 * (1 + max(ux * M[33] + uy * M[37] + uz * M[41], ux * M[81] + uy * M[85] + uz * M[89])))
		bent = min(max(bent - 0.08, 0) * 2.2, 1)
		bent = bent * bent * (3 - 2 * bent)
		air = 0.91 - 0.41 * bent
		-- sitting on your heels it goes where the legs go, like something that lies on them. Left to
		-- the pushing alone it was thrown from one leg to the other
		if bent > 0.001 then Drape(S, st, bent, floor) end
	end
	-- it hangs down to the floor and no further
	if floor then for i = 1, S.n do if RZ[i] < floor then RZ[i] = floor end end end
	local free, shove = 1 - bent, SHOVE * dt -- (what lies on the legs already need not be pushed off them)
	local keep = air ^ f * (st.dt > 0 and min(dt / st.dt, 2) or 1)
	st.dt = dt
	-- it only falls as far as you are not upright
	local fall, ux, uy, uz = DROP * dt * dt, S.ux, S.uy, S.uz
	local gx, gy = (M[1] * ux + M[2] * uy + M[3] * uz) * fall, (M[5] * ux + M[6] * uy + M[7] * uz) * fall
	local gz = (M[9] * ux + M[10] * uy + M[11] * uz - 1) * fall
	local n = S.n
	for i = 1, n do
		local row = (i - 1) % 4 + 1
		if row == 1 then
			X[i], Y[i], Z[i] = RX[i], RY[i], RZ[i]
		else
			local x, y, z = X[i] + mx, Y[i] + my, Z[i] + mz
			local vx, vy, vz = (x - PX[i] - mx) * keep, (y - PY[i] - my) * keep, (z - PZ[i] - mz) * keep
			PX[i], PY[i], PZ[i] = x, y, z
			local k = 1 - (1 - PULL[row] - (LIE - PULL[row]) * bent) ^ f
			X[i] = x + vx + (RX[i] - x) * k + gx
			Y[i] = y + vy + (RY[i] - y) * k + gy
			Z[i] = z + vz + (RZ[i] - z) * k + gz
		end
	end
	local ring, chains, piece = S.ring, S.chains, S.piece
	for r = 1, rounds do
		-- neighbours: it does not stretch, and only folds up so far
		for k = 1, #ring do
			local t = ring[k]
			local a, b, d0 = t[1], t[2], t[3]
			local dx, dy, dz = X[b] - X[a], Y[b] - Y[a], Z[b] - Z[a]
			local d = sqrt(dx * dx + dy * dy + dz * dz)
			local want = d > d0 * 1.1 and d0 * 1.1 or d < d0 * 0.75 and d0 * 0.75 or nil
			if want and d > 0.01 then
				local q = (d - want) / d * 0.4 * free
				dx, dy, dz = dx * q, dy * q, dz * q
				X[a], Y[a], Z[a] = X[a] + dx, Y[a] + dy, Z[a] + dz
				X[b], Y[b], Z[b] = X[b] - dx, Y[b] - dy, Z[b] - dz
			end
		end
		if S.skirt then
			if free > 0.01 then Legs(S, st, X, Y, Z, PX, PY, PZ, free, shove) end
		else
			-- the corners lie on the chest and the back, never in them
			for c = 1, #chains do
				local H, base = chains[c], (c - 1) * 4
				local ox, oy, oz = M[1] * H.ox + M[2] * H.oy + M[3] * H.oz, M[5] * H.ox + M[6] * H.oy + M[7] * H.oz, M[9] * H.ox + M[10] * H.oy + M[11] * H.oz
				for i = base + 2, base + 4 do
					local d = (RX[i] - X[i]) * ox + (RY[i] - Y[i]) * oy + (RZ[i] - Z[i]) * oz - 0.25
					if d > 0 then X[i], Y[i], Z[i] = X[i] + ox * d, Y[i] + oy * d, Z[i] + oz * d end
				end
			end
		end
		if floor then
			for i = 1, n do
				if Z[i] < floor then
					Z[i] = floor
					-- it drags over the ground
					PX[i], PY[i] = PX[i] + (X[i] - PX[i]) * 0.5, PY[i] + (Y[i] - PY[i]) * 0.5
				end
			end
		end
		-- and it is as long as it is
		for k = 1, #piece do
			local p = piece[k]
			local a = p[1]
			local b = a + 1
			local dx, dy, dz = X[b] - X[a], Y[b] - Y[a], Z[b] - Z[a]
			local d = max(sqrt(dx * dx + dy * dy + dz * dz), 0.01)
			-- (what reaches the floor piles up there instead of being pushed through it)
			local q = p[2] / d
			if q > 1 then
				if floor then q = 1 + (q - 1) * min(max(Z[b] - floor - 4, 0) * 0.25, 1) end
				q = 1 + (q - 1) * (1 - bent)
			elseif bent > 0 then q = min(q * (1 + 0.25 * bent), 1) end
			if q ~= 1 then
				X[b], Y[b], Z[b] = X[a] + dx * q, Y[a] + dy * q, Z[a] + dz * q
			end
		end
	end
	if S.skirt and free > 0.01 then Legs(S, st, X, Y, Z, PX, PY, PZ, free, shove) end
	-- (px is where it was, moved along with the body)
	local most = QUICK * dt
	for i = 1, n do
		if (i - 1) % 4 > 0 then
			local dx, dy, dz = X[i] - PX[i], Y[i] - PY[i], Z[i] - PZ[i]
			local d = dx * dx + dy * dy + dz * dz
			if d > most * most then
				d = most / sqrt(d)
				X[i], Y[i], Z[i] = PX[i] + dx * d, PY[i] + dy * d, PZ[i] + dz * d
			end
		end
	end
end

-- piece i of chain c as twelve numbers: which way it runs, and where it starts
function C.Piece(S, st, c, i)
	local H, M = S.chains[c], st.M
	local a = (c - 1) * 4 + i
	local b = a + 1
	local X, Y, Z = st.x, st.y, st.z
	local xx, xy, xz = Unit(X[b] - X[a], Y[b] - Y[a], Z[b] - Z[a])
	local tx, ty, tz = M[1] * H.tx + M[2] * H.ty + M[3] * H.tz, M[5] * H.tx + M[6] * H.ty + M[7] * H.tz, M[9] * H.tx + M[10] * H.ty + M[11] * H.tz
	local zx, zy, zz = Unit(xy * tz - xz * ty, xz * tx - xx * tz, xx * ty - xy * tx)
	return xx, zy * xz - zz * xy, zx, X[a], xy, zz * xx - zx * xz, zy, Y[a], xz, zx * xy - zy * xx, zz, Z[a]
end

---------------------------------------------------------------------------
-- in the game: called while the bones of the garment are being put in place
---------------------------------------------------------------------------
local down, tr = Vector(0, 0, -70), {}
local trace = { output = tr, mask = MASK_SOLID_BRUSHONLY }

-- the bones of the body it has to know about (cl_init.lua writes these down with the rest)
function C.Need(model)
	local S = C.Shape(string.lower(model:GetModel() or ""))
	return S and S.need
end

local function Read(M, k, m)
	local b = (k - 1) * 16
	M[b + 1], M[b + 2], M[b + 3], M[b + 4], M[b + 5], M[b + 6], M[b + 7], M[b + 8], M[b + 9], M[b + 10], M[b + 11], M[b + 12] = m:Unpack()
end

-- laid: the bones of the body as they were written down, or nil
function C.Lay(model, ent, laid, token)
	local mdl = model:GetModel() or ""
	if model.hgClothFor ~= mdl then
		model.hgClothFor = mdl
		model.hgClothS = C.Shape(string.lower(mdl))
		model.hgCloth = nil
	end
	local S = model.hgClothS
	if not S then return end
	local st = model.hgCloth
	if not st then
		st = C.New(S)
		st.ids, st.mats = {}, {}
		for c = 1, #S.chains do
			for i = 1, 3 do
				st.ids[(c - 1) * 3 + i] = model:LookupBone(S.chains[c].name .. "_" .. (i - 1))
				st.mats[(c - 1) * 3 + i] = Matrix()
			end
		end
		st.own = model:LookupBone(S.anchor)
		model.hgCloth = st
	end
	if not st.own then return end
	if st.token ~= token or st.ent ~= ent then
		local anchor = model:GetBoneMatrix(st.own)
		if not anchor then return end
		local M = st.M
		Read(M, 1, anchor)
		if st.ent ~= ent then
			st.of = {}
			for k = 2, #S.need do st.of[k] = ent:LookupBone(S.need[k]) end
		end
		-- (a leg that is gone, or a body without these bones, holds nothing up)
		local whole = true
		for k = 2, #S.need do
			local id = st.of[k]
			local m = id and (laid and laid[id] or ent:GetBoneMatrix(id))
			if m then Read(M, k, m) else whole = false end
		end
		local size = M[1] * M[1] + M[5] * M[5] + M[9] * M[9]
		-- a head that was cut off: there is no chest left for it to hang from
		st.gone = size < 0.25
		local now = CurTime()
		local eye = EyePos()
		local far = max(abs(M[4] - eye.x), abs(M[8] - eye.y), abs(M[12] - eye.z))
		st.idle = st.gone or not whole or far > FAR or not on:GetBool()
		if not st.idle then
			if st.at == nil or st.ent ~= ent and not st.ax or now - st.at > 0.5 then
				C.Reset(S, st)
				C.Step(S, st, 0.015, 3)
			elseif now > st.at then
				if (st.look or 0) < now then
					st.look = now + 0.2 + (ent:EntIndex() % 7) * 0.01
					trace.start = Vector(M[4], M[8], M[12])
					trace.endpos = trace.start + down
					trace.filter = ent
					util.TraceLine(trace)
					st.floor = tr.Hit and not tr.StartSolid and tr.HitNormal.z > 0.9 and tr.HitPos.z + 0.4 or nil
				end
				C.Step(S, st, min(now - st.at, 0.05), far > MID and 1 or 2, st.floor)
			end
			st.at = now
			local n = 0
			for c = 1, #S.chains do
				for i = 1, 3 do
					n = n + 1
					local a, b, d, e, f, g, h, k, l, m, o, p = C.Piece(S, st, c, i)
					st.mats[n]:SetUnpacked(a, b, d, e, f, g, h, k, l, m, o, p, 0, 0, 0, 1)
				end
			end
		end
		st.token, st.ent = token, ent
	end
	if st.gone then
		local m = model:GetBoneMatrix(st.own)
		if m then for n = 1, #S.chains * 3 do if st.ids[n] then model:SetBoneMatrix(st.ids[n], m) end end end
		return
	end
	if st.idle then st.at = nil return end
	for n = 1, #S.chains * 3 do
		if st.ids[n] then model:SetBoneMatrix(st.ids[n], st.mats[n]) end
	end
end

---------------------------------------------------------------------------
-- the colours: the cloth first, then the same thing again with only the pattern on it
---------------------------------------------------------------------------
local function Pick(t, part)
	return istable(t) and istable(t.colors) and t.colors[part] or nil
end
-- the colour somebody gave this part, or nothing
function C.Own(ent, ply, list, part)
	local own = ent.hgClothColors
	return Pick(list, part) or istable(own) and own[part] or not own and (Pick(ent.PredictedAccessories, part)
		or ent.GetNetVar and Pick(ent:GetNetVar("Accessories"), part) or ply ~= ent and ply.GetNetVar and Pick(ply:GetNetVar("Accessories"), part)) or nil
end
local function Modulate(n)
	render.SetColorModulation(band(rshift(n, 16), 255) / 255, band(rshift(n, 8), 255) / 255, band(n, 255) / 255)
end
local function Tint(ent, ply, list, part)
	Modulate(C.Own(ent, ply, list, part) or C.Default[part] or 0xFFFFFF)
end
function C.Draw(model, dye, ent, ply, list)
	model:SetSkin(0)
	Tint(ent, ply, list, dye[1])
	model:DrawModel()
	if dye[2] then
		Tint(ent, ply, list, dye[2])
		model:SetSkin(1)
		model:DrawModel()
		model:SetSkin(0)
	end
	render.SetColorModulation(1, 1, 1)
end

---------------------------------------------------------------------------
-- a colour on everything else that is worn. A black hat times red is still black, so whatever
-- gets a colour is first copied in grey, about as light as white cloth, and the colour goes on
-- that. A copy is made once for each picture, the first time somebody wears it coloured
---------------------------------------------------------------------------
local greys, queue = {}, {} -- picture -> "!material", or false where only a plain tint is possible
local SEE_THROUGH = 0x200000 + 0x100 + 0x80 -- $translucent, $alphatest, $additive
local LIGHT = 0.68
local look, copy, grey

local function Tools()
	if grey then return end
	look = GetRenderTargetEx("frac_dye_look", 64, 64, RT_SIZE_LITERAL, MATERIAL_RT_DEPTH_NONE, 0, 0, IMAGE_FORMAT_RGB888)
	copy = CreateMaterial("frac_dye_copy", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$ignorez"] = 1 })
	grey = CreateMaterial("frac_dye_grey", "g_colourmodify", { ["$fbtexture"] = "color/white", ["$ignorez"] = 1,
		["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_brightness"] = 0,
		["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 0, ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 })
end

-- how light a picture is, 0 to 1. What is quite black is mostly the empty part of the sheet
local function Lightness(base)
	copy:SetTexture("$basetexture", base)
	local sum, n = 0, 0
	render.PushRenderTarget(look)
	render.Clear(0, 0, 0, 255)
	cam.Start2D()
		surface.SetMaterial(copy)
		surface.SetDrawColor(255, 255, 255, 255)
		surface.DrawTexturedRect(0, 0, 64, 64)
	cam.End2D()
	render.CapturePixels()
	for y = 1, 63, 3 do
		for x = 1, 63, 3 do
			local r, g, b = render.ReadPixel(x, y)
			local v = r * 0.3 + g * 0.59 + b * 0.11
			if v > 5 then sum, n = sum + v, n + 1 end
		end
	end
	render.PopRenderTarget()
	return n > 0 and sum / n / 255 or 0.02
end

local function Print(name, sheet, base)
	local k = math.Clamp(LIGHT / Lightness(base), 0.8, 9)
	grey:SetTexture("$fbtexture", base)
	grey:SetFloat("$pp_colour_contrast", k)
	grey:SetFloat("$pp_colour_colour", 0)
	render.PushRenderTarget(sheet)
	render.Clear(128, 128, 128, 255)
	render.SetMaterial(grey)
	render.DrawScreenQuad()
	render.PopRenderTarget()
end

local sheets = {}
local function Make(name)
	greys[name] = false
	local src = Material(name)
	if not src or src:IsError() then return end
	local flags = src:GetInt("$flags") or 0
	if band(flags, SEE_THROUGH) ~= 0 then return end
	local base = src:GetTexture("$basetexture")
	if not base or base:IsError() then return end
	Tools()
	local id = "frac_dye_" .. util.CRC(name)
	local size = max(base:Width(), base:Height()) >= 512 and 512 or 256
	local sheet = GetRenderTargetEx(id .. "_t", size, size, RT_SIZE_LITERAL, MATERIAL_RT_DEPTH_NONE, 0, 0, IMAGE_FORMAT_RGB888)
	Print(name, sheet, base)
	local kv = { ["$basetexture"] = sheet:GetName(), ["$model"] = 1 }
	if band(flags, 0x2000) ~= 0 then kv["$nocull"] = 1 end
	if band(flags, 0x8000000) ~= 0 then kv["$halflambert"] = 1 end
	local bump = src:GetTexture("$bumpmap")
	if bump and not bump:IsError() then
		kv["$bumpmap"] = bump:GetName()
		if src:GetInt("$phong") == 1 then
			kv["$phong"], kv["$phongexponent"], kv["$phongboost"] = 1, max(src:GetFloat("$phongexponent") or 0, 5), src:GetFloat("$phongboost") or 1
			local f = src:GetVector("$phongfresnelranges")
			if f then kv["$phongfresnelranges"] = string.format("[%f %f %f]", f.x, f.y, f.z) end
		end
	end
	CreateMaterial(id, src:GetShader() == "UnlitGeneric" and "UnlitGeneric" or "VertexLitGeneric", kv)
	sheets[name] = { sheet, base }
	greys[name] = "!" .. id
end

-- between two frames, one a frame
hook.Add("PostRender", "FracDyeCopies", function()
	local name = queue[1]
	if not name then return end
	table.remove(queue, 1)
	if name.again then Print(name[1], name[2], name[3]) return end
	if greys[name[1]] == nil or greys[name[1]] == "wait" then Make(name[1]) end
end)
-- (another resolution empties them)
hook.Add("OnScreenSizeChanged", "FracDyeCopies", function()
	for name, s in pairs(sheets) do queue[#queue + 1] = { name, s[1], s[2], again = true } end
end)

local function Pictures(model, data)
	local list = model:GetMaterials() or {}
	if data.SubMat then list[1] = data.SubMat end
	return list
end

-- the next thing drawn is this model in colour n
function C.Paint(model, data, n)
	Modulate(n)
	-- (what takes the colour of your clothes is white already)
	if data.bSetColor or model.hgPainted then return end
	local list = model.hgPictures
	if not list then
		list = Pictures(model, data)
		model.hgPictures = list
	end
	local ready = true
	for i = 1, #list do
		local g = greys[list[i]]
		if g == nil then
			greys[list[i]] = "wait"
			queue[#queue + 1] = { list[i] }
			ready = false
		elseif g == "wait" then
			ready = false
		end
	end
	if not ready then return end
	model.hgPainted = true
	for i = 1, #list do
		if greys[list[i]] then model:SetSubMaterial(i - 1, greys[list[i]]) end
	end
end

-- and back to how it was made
function C.Bare(model, data)
	model.hgPainted = nil
	model:SetSubMaterial()
	if data.SubMat then model:SetSubMaterial(0, data.SubMat) end
end

-- the copies for all that is on this list, at once. Not while something is being drawn
function C.Ready(list, colors)
	if not istable(list) or not istable(colors) then return end
	for _, key in ipairs(list) do
		local a = colors[key] and hg.Accessories[key]
		if a and a.model and not a.dye and not a.bSetColor then
			for _, path in ipairs({ a.model, a.femmodel }) do
				local m = ClientsideModel(path, RENDERGROUP_OTHER)
				if IsValid(m) then
					m:SetNoDraw(true)
					for _, name in ipairs(Pictures(m, a)) do
						if greys[name] == nil or greys[name] == "wait" then Make(name) end
					end
					m:Remove()
				end
			end
		end
	end
end
