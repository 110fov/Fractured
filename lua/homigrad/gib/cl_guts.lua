-- Intestines that come out of a belly (hg.AttachStomachGore, gib/init_sv.lua) and hang
-- out of a body torn in two (gib/sv_rip.lua). Ropes of gut: they slide out of the
-- hole, swing, pile up on the ground, drag behind whoever crawls away and lie still
-- once nothing moves them (then they cost next to nothing: one finished mesh).
-- What they hang on inside the body (a thin skin, shorter than they are) comes along: that is why
-- they lie in loops and folds and not like a hose.
-- Between the two halves of a torn body: a gut from one to the other, a thin one that goes soon, and
-- strings of flesh. The strings get thinner and snap one by one, the guts hold until the server lets go
-- (sv_rip.lua). Only a picture, every client has its own.

hg = hg or {}
local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local ROPE, HOLE = Material("models/fractured/gut_rope"), Material("models/fractured/gut_hole")
local WEB = Material("models/fractured/torn_web")
local FAR = 2600 * 2600
local MAX_AWAKE = 5 -- bodies that move at the same time, the nearest first
local all = {}
hg.Guts = all

-- nodes, how far apart, how thick; from/to: where on the hole the ends are (right, up),
-- no `to`: that end hangs free; no `from` either: a piece that is thrown out
-- fold: how short the skin holds it (1: not at all), it is different everywhere along it
local ROPES = {
	{ n = 44, len = 1.45, r = 1.02, fold = 0.72, from = { -0.9, -2.2 } },
	{ n = 26, len = 1.4, r = 0.92, from = { 1.9, -1.5 }, to = { -2.4, -1.2 } },
	{ n = 17, len = 1.35, r = 0.86, from = { 0.9, -2.4 }, to = { 2.8, -0.4 } },
	{ n = 15, len = 1.4, r = 0.95 },
}
-- out of the long cut of a sword (hg.AttachStomachGore with a side): more of them, one below the other.
-- Across is measured from the cut itself
local SLICED = {
	{ n = 48, len = 1.45, r = 1.0, fold = 0.72, from = { 0, -3.1 } },
	{ n = 34, len = 1.42, r = 0.94, fold = 0.8, from = { 0.35, 1.6 }, to = { -0.25, -2.2 } },
	{ n = 40, len = 1.4, r = 0.88, fold = 0.66, from = { -0.2, -0.7 } },
	{ n = 21, len = 1.35, r = 0.84, from = { 0.1, 3.6 }, to = { 0.15, 0.4 } },
	{ n = 14, len = 1.4, r = 0.92 },
}
-- link: ends in the other half; low: hangs on the other half; tear: how far apart until it goes by itself
local TORN = {
	{ n = 36, len = 1.4, r = 0.9, fold = 0.58, from = { -0.8, 1.6 } },
	{ n = 15, len = 1.3, r = 0.72, fold = 0.8, from = { 1.9, 0.9 }, to = { 2.6, -0.6 } },
	{ n = 44, len = 1.5, r = 0.82, fold = 0.6, from = { -1.9, 0.4 }, link = { -1.2, 0.9 } },
	{ n = 22, len = 1.35, r = 0.4, fold = 0.95, from = { 0.6, -0.5 }, link = { 0.4, -0.6 }, tear = 27 },
	{ n = 24, len = 1.4, r = 0.94, fold = 0.62, low = { 1.3, 1.5 } },
}

local floorTr = { mask = MASK_SOLID_BRUSHONLY }
local rand = math.Rand

local function PosOf(ent, name)
	local b = ent:LookupBone(B .. name)
	local m = b and ent:GetBoneMatrix(b)
	if m then return m:GetTranslation(), m:GetAngles() end
end

local Cut -- (further down)
-- the hole: where it is, out of the body, up along it, to its right
local function Anchor(S, ent)
	local pos, ang = PosOf(ent, "Spine")
	if not pos then return end
	local up, out = ang:Forward(), ang:Right() * -1
	if S.torn then
		local at, u, l, f = Cut(ent)
		if at then return at + u * 0.6, -u, f, l end
		return pos - up * 1.5 + out * 1, -up, out, ang:Up()
	end
	return pos + up * 1 + out * (S.deep or 6), out, up, up:Cross(out)
end

-- the wound of a half, as it was drawn this frame: middle, up the body, to its left, forward
function Cut(ent)
	if ent.hgCutAt and FrameNumber() - (ent.hgCutFrame or 0) < 3 then return ent.hgCutAt, ent.hgCutUp, ent.hgCutLeft, ent.hgCutFwd end
	-- (out of sight: about there)
	local pel, ang = PosOf(ent, "Pelvis")
	local chest, cang = PosOf(ent, "Spine2")
	if not pel or not chest then return end
	if ent:GetNWBool("hgTorsoLower", false) then
		local up = ang:Right() * -1
		return pel + up * 5, up, ang:Forward(), ang:Up()
	end
	return chest - cang:Forward() * 7, cang:Forward(), cang:Up() * -1, cang:Right() * -1
end

local function Legs(S)
	if not S.torn or not IsValid(S.ent) then return end
	local l = S.ent:GetNWEntity("hgLegs")
	return IsValid(l) and not l:IsDormant() and l or nil
end

local function Start(S, ent)
	local pos, out, up, right = Anchor(S, ent)
	if not pos then return false end
	S.deep = hg.Belly and hg.Belly.Deep(ent) or ThatPlyIsFemale and ThatPlyIsFemale(ent) and 5.6 or 6.3
	if hg.Belly then hg.Belly.Free(S) end
	local side = not S.torn and S.ent:GetNW2Int("hgGutsCut", 0) or 0
	S.cut = side ~= 0 and hg.Belly and hg.Belly.CutX and side or nil
	local small = ThatPlyIsFemale and ThatPlyIsFemale(ent) and 0.86 or 1
	S.x, S.y, S.z, S.px, S.py, S.pz, S.r, S.fl, S.rope, S.pin = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
	S.fold, S.w1, S.w2 = {}, {}, {}
	S.ropes, S.n, S.decals, S.awake, S.still = {}, 0, 0, true, 0
	S.skin, S.fresh = nil, true
	local other = Legs(S)
	for k, R in ipairs(S.torn and TORN or S.cut and SLICED or ROPES) do
		if not R.link and not R.low or other then
			local first = S.n + 1
			local pos, out, up, right = pos, out, up, right
			if R.low then
				local at, u, l, f = Cut(other)
				if at then pos, out, up, right = at, u, f, l end
			end
			-- wanders up and down along the way, never twice the same
			local fat, fatTo, fold, foldTo, w1, w2 = 0, rand(-0.16, 0.16), 1, R.fold or 1, 0, 0
			local pinch = math.random(4, 8)
			for i = 1, R.n do
				local n = S.n + 1
				S.n = n
				-- all of it is still inside, crumpled up behind the hole
				local p = pos + right * rand(-1.6, 1.6) + up * rand(-1.6, 1.6) + out * rand(-0.5, 0.8)
				S.x[n], S.y[n], S.z[n] = p.x, p.y, p.z
				local v = (R.from or R.low) and vector_origin or out * rand(150, 210) + UP * 60 + right * rand(-50, 50)
				S.px[n], S.py[n], S.pz[n] = p.x - v.x / 60, p.y - v.y / 60, p.z - v.z / 60
				-- thicker and thinner along the way
				if math.random(3) == 1 then fatTo = rand(-0.17, 0.2) end
				if math.random(5) == 1 then foldTo = math.min((R.fold or 1) * rand(0.75, 1.5), 1) end
				fat, fold = fat + (fatTo - fat) * 0.45, fold + (foldTo - fold) * 0.4
				w1, w2 = w1 * 0.55 + rand(-0.13, 0.13), w2 * 0.55 + rand(-0.13, 0.13)
				local thick = R.r * (1 + fat)
				pinch = pinch - 1
				if pinch <= 0 then thick, pinch = thick * 0.8, math.random(4, 10) end
				-- torn off: it draws together and stays a little open
				if i == R.n and not R.to and not R.link or i == 1 and not R.from and not R.low then thick = R.r * 0.3
				elseif i == R.n - 1 and not R.to and not R.link or i == 2 and not R.from and not R.low then thick = thick * 0.82 end
				S.fold[n], S.w1[n], S.w2[n] = fold, w1, w2
				S.r[n], S.rope[n], S.fl[n] = thick, k, -1e9
			end
			local from, to = R.from, R.to
			if S.cut then
				from = from and { hg.Belly.CutX(S.cut, small, from[2]) + from[1], from[2] }
				to = to and { hg.Belly.CutX(S.cut, small, to[2]) + to[1], to[2] }
			end
			S.ropes[#S.ropes + 1] = { a = first, b = S.n, len = R.len, r = R.r, from = from, to = to, link = R.link, low = R.low, tear = R.tear and R.tear * rand(0.8, 1.3), folds = R.fold, off = rand(0, 1), k = k }
		end
	end
	return true
end

-- the parts of the body it slides off
local caps, kept = {}, {}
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

-- it gives way somewhere in the middle, and both ends stay where they were
local function Snap(S, R)
	R.cut = math.floor(Lerp(rand(0.35, 0.65), R.a, R.b))
	for i = -2, 2 do
		local n = R.cut + i
		S.r[n] = S.r[n] * (math.abs(i) < 2 and 0.5 or 0.75)
		-- it whips back
		S.pz[n], S.px[n], S.py[n] = S.pz[n] - rand(0.3, 1.2), S.px[n] + rand(-1, 1), S.py[n] + rand(-1, 1)
	end
	local at = Vector(S.x[R.cut], S.y[R.cut], S.z[R.cut])
	sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(2, 4) .. ".wav", at, 70, math.random(105, 125), 0.7)
	if hg.addBloodPart then for _ = 1, 7 do hg.addBloodPart(at, VectorRand(-60, 60) + UP * 40, nil, 1.5, 1.5, false) end end
end

local drips = {}
local function Step(S, pos, out, up, right, dt, now)
	local lat, lup, lleft, lfwd
	local legs = S.legs
	if IsValid(legs) then lat, lup, lleft, lfwd = Cut(legs) end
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
	for _, R in ipairs(S.ropes) do
		if R.link and not R.cut then
			-- whole: as long as it has to be, and thinner when it is pulled long
			local d = lat and lat:Distance(pos) or 0
			R.now = math.max(R.len * slide, d / (R.b - R.a) * 0.99)
			R.thin = math.Clamp(math.sqrt(R.len / R.now), 0.55, 1)
			R.tight = math.min(d / ((R.b - R.a) * R.now), 1)
			if not lat or S.ent:GetNWBool("hgLinkCut", false) or R.tear and d > R.tear or d > (R.b - R.a) * R.len * 1.75 then R.now, R.tight = nil, nil Snap(S, R) end
		end
	end
	-- somebody has hold of the first one (gib/sv_gut_pull.lua): more and more of it comes out
	local hold, H1 = S.hold, S.ropes[1]
	if H1 and IsValid(S.ent) then
		if hold and not H1.cut then
			local n = H1.b - H1.a
			local want = math.max((S.pullOut or 0) * 1.03 / n, H1.len)
			H1.now = math.Approach(H1.now or H1.len, want, dt * 1.6)
			H1.now = math.max(H1.now, hold:Distance(pos) / n * 0.99)
			H1.tight = math.min(hold:Distance(pos) / (n * H1.now), 1)
		elseif H1.now and not H1.link then H1.tight = nil end
	end
	for _ = 1, hold and 11 or 7 do
		for _, R in ipairs(S.ropes) do
			local len = R.now or R.len * ((R.from or R.low) and slide or 1)
			if hold and R == H1 then
				local b = R.b
				X[b], Y[b], Z[b] = hold.x, hold.y, hold.z
			end
			local cut = R.cut
			if R.link and lat then
				local p = lat + lleft * R.link[1] + lfwd * R.link[2]
				local b = R.b
				X[b], Y[b], Z[b] = p.x - lup.x, p.y - lup.y, p.z - lup.z
				X[b - 1], Y[b - 1], Z[b - 1] = p.x + lup.x * 0.7, p.y + lup.y * 0.7, p.z + lup.z * 0.7
			end
			if R.from then
				local p = pos + right * R.from[1] + up * R.from[2]
				local a = R.a
				X[a], Y[a], Z[a] = p.x - out.x, p.y - out.y, p.z - out.z
				X[a + 1], Y[a + 1], Z[a + 1] = p.x + out.x * 0.7, p.y + out.y * 0.7, p.z + out.z * 0.7
			end
			if R.low and lat then
				local p = lat + lleft * R.low[1] + lfwd * R.low[2]
				local a = R.a
				X[a], Y[a], Z[a] = p.x - lup.x, p.y - lup.y, p.z - lup.z
				X[a + 1], Y[a + 1], Z[a + 1] = p.x + lup.x * 0.7, p.y + lup.y * 0.7, p.z + lup.z * 0.7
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
				if d > 0.001 and i ~= cut then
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
				if d2 < far * far and d2 > 0.0001 and i ~= cut and i + 1 ~= cut then
					local d = math.sqrt(d2)
					local k = (d - far) / d * 0.3
					X[i], Y[i], Z[i] = X[i] + dx * k, Y[i] + dy * k, Z[i] + dz * k
					X[j], Y[j], Z[j] = X[j] - dx * k, Y[j] - dy * k, Z[j] - dz * k
				end
			end
			-- the skin it hangs on is shorter: it draws it into folds (and gives when it is pulled)
			if R.folds then
				local least = (R.tight or 0) * 1.12
				for i = R.a, R.b - 5 do
					local j = i + 5
					if not cut or j <= cut or i > cut then
						local f = S.fold[i + 2]
						far = len * 5 * (f > least and f or least)
						local dx, dy, dz = X[j] - X[i], Y[j] - Y[i], Z[j] - Z[i]
						local d2 = dx * dx + dy * dy + dz * dz
						if d2 > far * far then
							local d = math.sqrt(d2)
							local k = (d - far) / d * 0.14
							X[i], Y[i], Z[i] = X[i] + dx * k, Y[i] + dy * k, Z[i] + dz * k
							X[j], Y[j], Z[j] = X[j] - dx * k, Y[j] - dy * k, Z[j] - dz * k
						end
					end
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
			if S.decals < (S.torn and 12 or 6) and i % 9 == 0 and not S.pin[i] then
				S.pin[i], S.decals = true, S.decals + 1
				-- (onto the ground itself: a decal that looks for something to land on found the legs)
				local mat = util.DecalMaterial("Blood")
				if mat then
					drips[mat] = drips[mat] or Material(mat)
					pcall(util.HG_RawDecalEx or util.DecalEx, drips[mat], game.GetWorld(), Vector(X[i], Y[i], FL[i]), UP, color_white, 1, 1)
				end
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
for _, n in ipairs({ 4, 5, 7 }) do
	COS[n], SIN[n] = {}, {}
	for i = 0, n do COS[n][i], SIN[n][i] = math.cos(i / n * math.pi * 2), math.sin(i / n * math.pi * 2) end
end

local mPos, mNor, mUV, mUser, mNext = mesh.Position, mesh.Normal, mesh.TexCoord, mesh.UserData, mesh.AdvanceVertex
local sqrt, abs, sin, cos = math.sqrt, math.abs, math.sin, math.cos
-- the skin round all the ropes: worked out only after they moved, eight places for each node
local function Round(S, sides)
	if not S.skin then
		S.skin, S.nor, S.dir, S.along = {}, {}, {}, {}
		for i = 1, S.n * 8 do S.skin[i], S.nor[i] = Vector(), Vector() end
		for i = 1, S.n do S.dir[i] = {} end
	end
	local C, N, P, Q = COS[sides], SIN[sides], S.skin, S.nor
	local X, Y, Z, Rd = S.x, S.y, S.z, S.r
	for _, R in ipairs(S.ropes) do
		local sx, sy, sz
		local thin = R.thin or 1
		for i = R.a, R.b do
			local a, b = i > R.a and i - 1 or i, i < R.b and i + 1 or i
			local dx, dy, dz = X[b] - X[a], Y[b] - Y[a], Z[b] - Z[a]
			local l = sqrt(dx * dx + dy * dy + dz * dz)
			if l < 0.0001 then dx, dy, dz, l = 0, 0, 1, 1 end
			dx, dy, dz = dx / l, dy / l, dz / l
			-- carried along, so that it never twists
			if sx then
				local d = sx * dx + sy * dy + sz * dz
				sx, sy, sz = sx - dx * d, sy - dy * d, sz - dz * d
			end
			l = sx and sx * sx + sy * sy + sz * sz or 0
			if l < 0.001 then
				if abs(dz) > 0.9 then sx, sy, sz = 0, dz, -dy else sx, sy, sz = dy, -dx, 0 end
				l = sx * sx + sy * sy + sz * sz
			end
			l = sqrt(l)
			sx, sy, sz = sx / l, sy / l, sz / l
			local ox, oy, oz = dy * sz - dz * sy, dz * sx - dx * sz, dx * sy - dy * sx
			local r = Rd[i] * thin
			-- never quite straight, not even when it is dragged along
			local w1, w2 = S.w1[i] * r, S.w2[i] * r
			local cx, cy, cz = X[i] + sx * w1 + ox * w2, Y[i] + sy * w1 + oy * w2, Z[i] + sz * w1 + oz * w2 + 0.1
			local D = S.dir[i]
			D[1], D[2], D[3] = dx, dy, dz
			S.along[i] = (i - R.a) * R.len / 10.5 + R.off
			local at = i * 8 - 7
			for s = 0, sides do
				local c, n = C[s], N[s]
				local nx, ny, nz = sx * c + ox * n, sy * c + oy * n, sz * c + oz * n
				Q[at + s]:SetUnpacked(nx, ny, nz)
				P[at + s]:SetUnpacked(cx + nx * r, cy + ny * r, cz + nz * r)
			end
		end
	end
	S.round, S.fresh = sides, false
end

local function Corner(S, i, s, sides)
	local at, D = i * 8 - 7 + s, S.dir[i]
	mPos(S.skin[at]) mNor(S.nor[at]) mUV(0, s / sides, S.along[i]) mUser(D[1], D[2], D[3], 1) mNext()
end

-- one strip round and round from node a to node b
local function Strip(S, a, b, sides)
	if b <= a then return end
	mesh.Begin(MATERIAL_TRIANGLE_STRIP, (b - a) * (sides + 1) * 2 - 2)
	for i = a, b - 1 do
		for s = 0, sides do
			Corner(S, i, s, sides)
			Corner(S, i + 1, s, sides)
		end
	end
	mesh.End()
end

-- ends: only the bits of them that can still be in the wound
local function Skin(S, sides, target, ends)
	if S.fresh or S.round ~= sides or target then Round(S, sides) end
	if target then
		local faces = 0
		for _, R in ipairs(S.ropes) do faces = faces + (R.b - R.a - (R.cut and 1 or 0)) * sides end
		mesh.Begin(target, MATERIAL_TRIANGLES, faces * 2)
		for _, R in ipairs(S.ropes) do
			for i = R.a, R.b - 1 do
				if i ~= R.cut then
					for s = 0, sides - 1 do
						Corner(S, i, s, sides) Corner(S, i + 1, s, sides) Corner(S, i + 1, s + 1, sides)
						Corner(S, i, s, sides) Corner(S, i + 1, s + 1, sides) Corner(S, i, s + 1, sides)
					end
				end
			end
		end
		mesh.End()
		return
	end
	for _, R in ipairs(S.ropes) do
		if ends then
			if R.from then Strip(S, R.a, math.min(R.a + 4, R.b), sides) end
			if R.to then Strip(S, math.max(R.b - 4, R.a), R.b, sides) end
		elseif R.cut then
			Strip(S, R.a, R.cut, sides)
			Strip(S, R.cut + 1, R.b, sides)
		else
			Strip(S, R.a, R.b, sides)
		end
	end
end
-- the thin skin they hung on, still on one side of them: from the gut to the middle of its folds
local webP, webN, webBase = {}, {}, {}
local webDelta, webDir = Vector(), Vector()
local function Web(S, target)
	local X, Y, Z = S.x, S.y, S.z
	local count = 0
	for _, R in ipairs(S.ropes) do
		if R.folds then count = count + R.b - R.a - (R.cut and 1 or 0) end
	end
	if count < 1 then return end
	if target then mesh.Begin(target, MATERIAL_TRIANGLES, count * 2) else mesh.Begin(MATERIAL_TRIANGLES, count * 2) end
	for _, R in ipairs(S.ropes) do
		if R.folds then
			for i = R.a, R.b do
				local lo, hi = R.a, R.b
				if R.cut then if i <= R.cut then hi = R.cut else lo = R.cut + 1 end end
				local x, y, z, n = 0, 0, 0, 0
				for j = i - 6, i + 6, 2 do
					local q = j < lo and lo or j > hi and hi or j
					x, y, z, n = x + X[q], y + Y[q], z + Z[q], n + 1
				end
				-- (torn off somewhere on the way)
				local k = 0.62 + S.w1[i] * 1.6
				if not webBase[i] then webBase[i], webP[i] = Vector(), Vector() end
				webBase[i]:SetUnpacked(X[i], Y[i], Z[i])
				webP[i]:SetUnpacked(X[i] + (x / n - X[i]) * k, Y[i] + (y / n - Y[i]) * k, Z[i] + (z / n - Z[i]) * k + 0.12)
				local D = S.dir[i]
				webDelta:Set(webP[i])
				webDelta:Sub(webBase[i])
				webDir:SetUnpacked(D[1], D[2], D[3])
				local nn = webDelta:Cross(webDir)
				if nn:LengthSqr() < 0.001 then nn:Set(UP) end
				nn:Normalize()
				if nn.z < 0 then nn:Mul(-1) end
				webN[i] = nn
			end
			local function V(i, low)
				local D = S.dir[i]
				mPos(low and webP[i] or webBase[i])
				mNor(webN[i]) mUV(0, (i - R.a) * R.len / 9 + R.off, low and 0.02 or 0.9) mUser(D[1], D[2], D[3], 1) mNext()
			end
			for i = R.a, R.b - 1 do
				if i ~= R.cut then
					V(i) V(i + 1) V(i + 1, true)
					V(i) V(i + 1, true) V(i, true)
				end
			end
		end
	end
	mesh.End()
end

-- The 72 triangles share 49 positions and seven normals. Compute each
-- once per draw and emit the same triangle order, UVs and tangent data.
local G = 6
local grid, normals, rows, columns = {}, {}, {}, {}
local offset = Vector()
for i = 0, G do
	local a = i / G * 2 - 1
	rows[i], columns[i], normals[i] = Vector(), Vector(), Vector()
	for j = 0, G do
		local x, y = a * 5.6, (j / G * 2 - 1) * 5
		grid[i * (G + 1) + j] = { pos = Vector(), depth = 0.3 - x * x * 0.045 - y * y * 0.004 }
	end
end

local function Hole(S, pos, out, up, right)
	for i = 0, G do
		local a = i / G * 2 - 1
		offset:Set(right)
		offset:Mul(a * 5.6)
		rows[i]:Set(pos)
		rows[i]:Add(offset)
		columns[i]:Set(up)
		columns[i]:Mul(a * 5)
		normals[i]:Set(right)
		normals[i]:Mul(a * 0.7)
		normals[i]:Add(out)
		normals[i]:Normalize()
	end
	for i = 0, G do
		for j = 0, G do
			local point = grid[i * (G + 1) + j]
			point.pos:Set(rows[i])
			point.pos:Add(columns[j])
			offset:Set(out)
			offset:Mul(point.depth)
			point.pos:Add(offset)
		end
	end
	mesh.Begin(MATERIAL_TRIANGLES, G * G * 2)
	local function V(i, j)
		mPos(grid[i * (G + 1) + j].pos)
		mNor(normals[i])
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

-- ---------------------------------------------------------------------------
-- the strings of flesh between two halves
-- ---------------------------------------------------------------------------
local STRING = CreateMaterial("hg_flesh_strand", "UnlitGeneric", { ["$basetexture"] = "models/fractured/torn_strand", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$nocull"] = 1 })
local STRINGS = 18
local function Strings(S)
	S.str = {}
	for i = 1, STRINGS do
		local a = i / STRINGS * math.pi * 2 + rand(-0.2, 0.2)
		local rim = rand(0.55, 1)
		S.str[i] = {
			x = math.cos(a) * 4.6 * rim, y = math.sin(a) * 3.4 * rim,
			x2 = math.cos(a + rand(-0.4, 0.4)) * 4.6 * rim, y2 = math.sin(a + rand(-0.4, 0.4)) * 3.4 * rim,
			-- (most of it goes at once, a few last a little longer)
			reach = 7 + 24 * ((i % 6 + rand(0, 1)) / 6) ^ 2, w = i % 3 == 0 and rand(1.3, 2.3) or rand(0.35, 0.9), stub = rand(1.4, 4.5), v = rand(0, 1),
		}
	end
end

local beam = render.AddBeam
-- one end of a snapped one: a point on a short lead, falling
local function Stub(s, key, at, out, len, dt, frame)
	local p = s[key]
	if not p then
		p = { at + out * len, nil }
		p[2] = Vector(p[1])
		s[key] = p
	end
	-- Multiple views can draw the same endpoint in a single frame.
	if p.frame == frame then return p[1] end
	p.frame = frame
	local v = p[1] - p[2]
	if v:LengthSqr() > 64 then v = v:GetNormalized() * 8 end
	p[2] = p[1]
	p[1] = p[1] + v * 0.94 - UP * (300 * dt * dt)
	local d = p[1] - at
	local l = d:Length()
	if l > len then p[1] = at + d * (len / l) end
	return p[1]
end

local function DrawStrings(S, dt, now, frame)
	local top, legs = S.body, S.legs
	local at, up, left, fwd = Cut(top)
	if not at then return end
	if not S.str then
		if not IsValid(legs) then return end
		Strings(S)
	end
	local lat, lup, lleft, lfwd
	if IsValid(legs) then lat, lup, lleft, lfwd = Cut(legs) end
	local l = S.light and S.light[BOX_TOP] or Vector(1, 1, 1)
	local m = S.light and S.light[BOX_FRONT] or l
	local lr, lg, lb = math.min((l.x + m.x) * 0.7 + 0.03, 1), math.min((l.y + m.y) * 0.7 + 0.03, 1), math.min((l.z + m.z) * 0.7 + 0.03, 1)
	local size = ThatPlyIsFemale and ThatPlyIsFemale(top) and 0.86 or 1
	render.SetMaterial(STRING)
	for i, s in ipairs(S.str) do
		local A = at + left * (s.x * size) + fwd * (s.y * size)
		local B = lat and lat + lleft * (s.x2 * size) + lfwd * (s.y2 * size)
		local c = 0.6 + 0.4 * s.v
		local col = Color(255 * lr * c, 235 * lg * c, 230 * lb * c, 255)
		local d = B and A:Distance(B) or 1e9
		if not s.snap and (d > s.reach or not B) then
			s.snap = now
			if B and d < 200 and (S.snapAt or 0) < now then
				S.snapAt = now + 0.12
				sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", A, 58, math.random(135, 165), 0.35)
			end
		end
		if not s.snap then
			local k = math.min(d / s.reach, 1)
			local sag = math.min(math.max(s.reach * 0.62 - d, 0) * 0.3, 2.5)
			local mid = s.w * (1 - 0.72 * k)
			render.StartBeam(8)
			for n = 0, 7 do
				local t = n / 7
				local e = math.abs(t * 2 - 1)
				local p = LerpVector(t, A, B)
				p.z = p.z - sag * 4 * t * (1 - t)
				beam(p, Lerp(e * e * e, mid, s.w * 1.35), t * math.max(d, 4) / 12 + s.v, col)
			end
			render.EndBeam()
		else
			for side = 1, 2 do
				local P, o = side == 1 and A or B, side == 1 and up * -1 or lup
				if P then
					local len = s.stub * (side == 1 and 1 or 0.7)
					local tip = Stub(s, side, P, o, len, dt, frame)
					local q = P + o * (len * 0.55)
					render.StartBeam(4)
					for n = 0, 3 do
						local t = n / 3
						beam(LerpVector(t, LerpVector(t, P, q), LerpVector(t, q, tip)), Lerp(t * t, s.w * 1.1, 0.12), t * len / 8 + s.v, col)
					end
					render.EndBeam()
				end
			end
		end
	end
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

local function Drop(id, S)
	if S.mesh then S.mesh:Destroy() end
	if S.web then S.web:Destroy() end
	if hg.Belly then hg.Belly.Free(S) end
	all[id] = nil
end

local queued
local function Find()
	for _, class in ipairs({ "prop_dynamic", "prop_physics" }) do
		for _, e in ipairs(ents.FindByClass(class)) do
			local id = e:GetNW2Int("hgGuts", 0)
			if id == 0 then id = e:GetNWInt("hgGuts", 0) end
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
			if all[id] and all[id].ent ~= e then Drop(id, all[id]) end
			if not all[id] then all[id] = { at = CurTime(), torn = true, ent = e } end
		end
	end
end
-- A burst can set several flags and create entities on the same tick.
-- One deferred scan sees all of them.
local function QueueFind()
	if queued then return end
	queued = true
	timer.Simple(0, function()
		queued = nil
		Find()
	end)
end
hook.Add("EntityNetworkedVarChanged", "hg_guts", function(_, name)
	if name == "hgGuts" or name == "hgTorsoSevered" then QueueFind() end
end)
-- (a new one is there with its number already, no waiting for it)
hook.Add("NetworkEntityCreated", "hg_guts", function(e) if e:GetClass() == "prop_dynamic" and e:GetNW2Int("hgGuts", 0) ~= 0 then QueueFind() end end)
timer.Create("hg_guts", 1.5, 0, Find)
hook.Add("PostCleanupMap", "hg_guts", function()
	for id, state in pairs(all) do
		if not IsValid(state.ent) then Drop(id, state) end
	end
end)

local order = {}
-- all of them that are near, the nearest first
local budgetFrame, remaining
local function DrawAll(now, frame)
	if budgetFrame ~= frame then
		budgetFrame, remaining = frame, MAX_AWAKE
	end
	for _, S in ipairs(order) do
		local ent = S.body
		if S.x or Start(S, ent) then
			local skin, out, up, right = Anchor(S, ent)
			-- (the belly bends, what hangs out of it goes along: cl_belly_wound.lua)
			local gone = skin and hg.Belly and hg.Belly.Gone and hg.Belly.Gone(S, out, up, right)
			local pos = gone and skin + gone or skin
			S.legs = Legs(S) or IsValid(S.legs) and S.legs or nil
			if pos then
				-- in somebody's hand
				local hand = S.ent:GetNWEntity("hgGutHand")
				if IsValid(hand) and not hand:IsDormant() then
					local torn = hand:GetNWBool("hgTorn", false)
					if torn and S.ropes[1] and not S.ropes[1].cut then
						Snap(S, S.ropes[1])
						S.ropes[1].cut = S.ropes[1].a + 3
						S.awake, S.still = true, 0
					end
					local at = hand:GetPos()
					if hand.hgGrip and FrameNumber() - (hand.hgGripAt or 0) < 4 then at = hand.hgGrip end
					hand.hgBelly = pos
					S.pullOut = hand:GetNWFloat("hgOut", 0)
					if not S.hold or S.hold:DistToSqr(at) > 0.02 then S.awake, S.still = true, 0 end
					S.hold = at
				elseif S.hold then S.hold, S.awake, S.still = nil, true, 0 end
				-- (the other half pulls at them too)
				if IsValid(S.legs) then
					local l = Cut(S.legs)
					if l and (not S.lastLegs or S.lastLegs:DistToSqr(l) > 0.05) then S.awake, S.still, S.lastLegs = true, 0, Vector(l) end
				end
				local distanceSq = S.lastPos and S.lastPos:DistToSqr(pos)
				local moved = not distanceSq or distanceSq > 0.05 or S.lastOut:Dot(out) < 0.9995
				if moved then S.awake, S.still = true, 0 end
				-- carried off somewhere else at once (a teleport): they come along
				if distanceSq and distanceSq > 10000 then
					local by = pos - S.lastPos
					for i = 1, S.n do
						S.x[i], S.y[i], S.z[i] = S.x[i] + by.x, S.y[i] + by.y, S.z[i] + by.z
						S.px[i], S.py[i], S.pz[i] = S.px[i] + by.x, S.py[i] + by.y, S.pz[i] + by.z
					end
					-- Consume the translation even if the simulation budget is exhausted.
					S.lastPos, S.lastOut, S.fresh = pos, out, true
				end
				if S.awake and remaining > 0 and S.frame ~= frame then
					remaining = remaining - 1
					local dt = math.Clamp(now - (S.frame and S.seen or now), 0, 0.066)
					S.frame, S.seen = frame, now
					S.lastPos, S.lastOut = pos, out
					S.rest = (S.rest or 0) + dt
					if S.rest >= 1 / 60 then
						Capsules(ent, S.torn)
						if IsValid(S.legs) then
							local n = #caps
							for q = 1, n do kept[q] = caps[q] end
							Capsules(S.legs, false)
							table.remove(caps, 1) -- (its chest is not there)
							for q = 1, n do caps[#caps + 1] = kept[q] end
						end
						Floors(S, 0.2)
						local fast = 0
						while S.rest >= 1 / 60 do
							S.rest = S.rest - 1 / 60
							fast = Step(S, pos, out, up, right, 1 / 60, now)
							S.fresh = true
						end
						S.still = fast < 0.02 and S.still + 1 or 0
						if S.still > 25 and now - S.at > 3 then
							S.awake = false
							if S.mesh then S.mesh:Destroy() end
							S.mesh = Mesh(ROPE)
							Skin(S, 7, S.mesh)
							if S.web then S.web:Destroy() end
							S.web = Mesh(WEB)
							Web(S, S.web)
						end
					end
				end
				Light(S, pos, now)
				local open = false
				if not S.torn then
					open = S.d < 1440000 and hg.Belly and hg.Belly.Draw(S, ent, skin, out, up, right, S.d < 360000)
					if not open then
						render.SetMaterial(HOLE)
						Hole(S, pos, out, up, right)
					end
				end
				render.SetMaterial(ROPE)
				local sides = S.d < 32000 and 7 or S.d < 160000 and 5 or 4
				if S.awake or not S.mesh then Skin(S, sides) else S.mesh:Draw() end
				if S.d < 250000 and S.dir then
					render.SetMaterial(WEB)
					if S.awake or not S.web then Web(S) else S.web:Draw() end
					render.SetMaterial(ROPE)
				end
				if open and S.d < 360000 then -- (the part of them that is still in the hole)
					hg.Belly.Inside(true)
					if S.awake or not S.mesh then Skin(S, sides, nil, true) else S.mesh:Draw() end
					hg.Belly.Inside(false)
				end
				if S.torn and S.d < 810000 then
					DrawStrings(S, math.Clamp(now - (S.strAt or now), 0, 0.05), now, frame)
					S.strAt = now
				end
			end
		end
	end
end
hook.Add("PostDrawOpaqueRenderables", "hg_guts", function(depth, sky, sky3d)
	if depth or sky or sky3d or not next(all) then return end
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
	-- (whatever goes wrong in there, the light comes back on)
	ProtectedCall(function() DrawAll(now, frame) end)
	render.DepthRange(0, 1)
	render.SetStencilEnable(false)
	render.SuppressEngineLighting(false)
end)
