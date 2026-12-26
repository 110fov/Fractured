-- Getting up off the floor, worked out part by part: the bodies of sv_getup_moves.lua.
-- (The other three, from a model, are clips: sv_getup.lua. entities/hg_ragdoll_anim plays both.)
--
-- A move is a set of tracks in seconds. The way they will face when they stand is x, their left is
-- y, the floor is z = 0; units, for legs of the usual length (it is scaled to the body).
--   hip = { {t, x, y, z}, ... }          the hips
--   pel = { {t, pitch, twist, yaw} }     how the hips lie: pitch 90 = head forward, -90 = head
--                                        back, twist = rolled about their own length. So
--                                        90/0 belly, 90/180 back, 90/90 on the right side (head
--                                        forward); -90/0 back, -90/-90 right side (head back)
--   ch  = { {t, bend, side, turn} }      the chest against the hips (+ forward, + left, + left)
--   hd  = { {t, nod, side, turn} }       the head against the chest
--   fR, fL = { {t, x, y, z, pitch, yaw, knee} }  the ankle; pitch of the toes below level
--                                        (26 = flat), yaw, how far the knee points outwards
--   hR, hL = { {t, kind, ...} }          the hands:
--     "a", raised, out, elbow turned, elbow bent   in the air
--     "f", x, y, yaw     palm on the floor      "e", x, y, yaw   the same on the forearm
--     "k", "R"/"L", up   on a knee (up the thigh)
--     "h", "belly"/"ribs"/"head"/"arm"/"leg"/"chest"
-- Mirrored for the other side. Everything goes through its points in one curve and never
-- past them, so a hand or a foot that is put down stays exactly where it is.
hg = hg or {}
hg.GetupMoves = hg.GetupMoves or {}
local GM = hg.GetupMoves
GM.List = GM.List or {}

local sin, cos, rad, abs, clamp, min, max = math.sin, math.cos, math.rad, math.abs, math.Clamp, math.min, math.max
local WUP = Vector(0, 0, 1)
local LEG = 34.3
local FLAT = 26

local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

---------------------------------------------------------------------------
-- tracks
---------------------------------------------------------------------------
-- slopes that never overshoot (Fritsch-Carlson)
local function Compile(keys)
	local n, cols = #keys, #keys[1] - 1
	keys.cols, keys.slope = cols, {}
	for i = 1, n do keys.slope[i] = {} end
	for c = 1, cols do
		for i = 1, n do
			local m = 0
			if i > 1 and i < n then
				local h0, h1 = keys[i][1] - keys[i - 1][1], keys[i + 1][1] - keys[i][1]
				local d0, d1 = (keys[i][c + 1] - keys[i - 1][c + 1]) / h0, (keys[i + 1][c + 1] - keys[i][c + 1]) / h1
				if d0 * d1 > 0 then
					local w0, w1 = 2 * h1 + h0, h1 + 2 * h0
					m = (w0 + w1) / (w0 / d0 + w1 / d1)
				end
			end
			keys.slope[i][c] = m
		end
	end
	return keys
end

local function At(keys, t)
	local n = #keys
	if t <= keys[1][1] then return keys[1], nil, 0 end
	if t >= keys[n][1] then return keys[n], nil, 0 end
	local i = 1
	while t > keys[i + 1][1] do i = i + 1 end
	return keys[i], keys[i + 1], (t - keys[i][1]) / (keys[i + 1][1] - keys[i][1]), i
end

local function Read(keys, t, c)
	local a, b, u, i = At(keys, t)
	if not b then return a[c + 1] end
	local h = b[1] - a[1]
	local u2, u3 = u * u, u * u * u
	return (2 * u3 - 3 * u2 + 1) * a[c + 1] + (u3 - 2 * u2 + u) * h * keys.slope[i][c]
		+ (3 * u2 - 2 * u3) * b[c + 1] + (u3 - u2) * h * keys.slope[i + 1][c]
end

-- def: from = "back" / "belly" / "side", len, w = function(s) how much it fits, the tracks
function GM.Add(name, def)
	def.name = name
	for _, key in ipairs({ "hip", "pel", "ch", "hd", "fR", "fL" }) do
		for i, k in ipairs(def[key]) do
			for c = #k + 1, (key == "fR" or key == "fL") and 7 or 4 do k[c] = c == 5 and FLAT or 0 end
		end
		Compile(def[key])
	end
	local old = GM.List[name]
	local at = #GM.List + 1
	for i = 1, old and #GM.List or 0 do if GM.List[i] == old then at = i end end
	GM.List[at], GM.List[name] = def, def
end

---------------------------------------------------------------------------
-- a body in it
---------------------------------------------------------------------------
-- o: mirror, hurt 0..1, seed
function GM.New(rag, def, o)
	local BD = hg.BodyDrive
	local body = BD and BD.Build(rag)
	if not body then return end
	for _, key in ipairs({ "head", "thR", "caR", "thL", "caL" }) do if not body.parts[key] then return end end
	o = o or {}
	return { body = body, def = def, m = o.mirror and -1 or 1, hurt = o.hurt or 0, seed = o.seed or math.Rand(0, 60), scale = clamp(body.leg / LEG, 0.75, 1.3), ground = {} }
end

-- which way the head lies from the hips in its first moment, seen in its own frame
function GM.Axis(play)
	local pitch = play.def.pel[1][2]
	return pitch >= 0 and 0 or 180
end
function GM.Hips(play)
	local k = play.def.hip[1]
	return Vector(k[2], k[3] * play.m, k[4]) * play.scale
end

local function Other(side) return side == "R" and "L" or "R" end

local HOLD = { -- on the chest: up, forward, to their own side; where the fingers go; the palm
	belly = { -5.5, 7.2, 4.5, 0, 0.1, -1, 0, -1, 0 },
	ribs = { -1.5, 7, -1.5, -0.1, -0.35, -1, 0, -0.8, 0.6 },
	chest = { 4.5, 7.4, 3.5, 0.35, 0.1, -1, 0, -1, 0 },
	arm = { 5.5, 6.2, -5.4, 0.1, -0.25, -1, 0, -0.5, 0.8 },
}

local function Hand(play, k, side, shoulder, C, H, F, L, pos)
	local body = play.body
	local s = side == "L" and 1 or -1
	local kind = k[2]
	local out = C.left * s
	if kind == "f" or kind == "e" then
		local yaw = rad((k[5] or 0) * play.m)
		local fingers = F * cos(yaw) + L * sin(yaw)
		local at = play.W(k[3], k[4], 0)
		at.z = play.Ground(side .. "h", at) + 1.7
		if kind == "e" then return at, out * 0.35 - WUP, -WUP, fingers end
		return at, out * 0.75 - fingers * 0.5 - WUP * 0.1, -WUP, fingers
	elseif kind == "k" then
		local leg = k[3]
		if play.m < 0 then leg = Other(leg) end
		local knee, hip, foot = pos["ca" .. leg], pos["th" .. leg], pos["ft" .. leg]
		local th = (knee - hip) th:Normalize()
		local top = knee - (hip + (foot or hip)) * 0.5
		top = top - th * top:Dot(th)
		if top:LengthSqr() < 0.5 then top = C.front - th * C.front:Dot(th) end
		top:Normalize()
		local fingers = th * 0.85 - out * 0.35 - top * 0.1
		fingers:Normalize()
		return knee - th * (2.6 + (k[4] or 0)) + top * 3 - fingers * 3.2 + out * 0.8, out * 0.9 + top * 0.3, -top, fingers
	elseif kind == "h" then
		local where = k[3]
		if where == "head" then
			local h = pos.head
			local fingers = (H.up * 0.75 + H.front * 0.25 - out * 0.35):GetNormalized()
			return h + H.up * 1.5 + H.front * 1.5 + out * 4.6, out * 0.6 + C.front * 0.8, -out * 0.9 - H.front * 0.1, fingers
		elseif where == "leg" then
			local leg = k[4] or "R"
			if play.m < 0 then leg = Other(leg) end
			local knee, hip = pos["ca" .. leg], pos["th" .. leg]
			local th = (knee - hip) th:Normalize()
			local top = C.front * 0.6 + WUP * 0.8
			top = top - th * top:Dot(th) top:Normalize()
			return knee - th * 7 + top * 3.2 + out * 1.2, out, -top, (th * 0.4 - out * 0.8):GetNormalized()
		end
		local h = HOLD[where] or HOLD.belly
		return pos.spine + C.up * h[1] + C.front * h[2] + out * h[3], out * 0.8 - C.up * 0.7, C.up * h[7] + C.front * h[8] + out * h[9],
			(C.up * h[4] + C.front * h[5] + out * h[6]):GetNormalized()
	end
	-- in the air: the same four numbers as BodyDrive.ArmPose
	local a, o, r, e = rad(k[3]), rad(k[4]), rad(k[5]), rad(clamp(k[6], 2, 145))
	local up, front = C.up, C.front
	local upper = (front * sin(a) - up * cos(a)) * cos(o) + out * sin(o)
	local inward = -out - upper * (-out):Dot(upper)
	if inward:LengthSqr() < 0.01 then inward = -up - upper * (-up):Dot(upper) end
	inward:Normalize()
	local swing = up * sin(a) + front * cos(a)
	local bend = swing - upper * swing:Dot(upper)
	if bend:LengthSqr() < 0.01 then bend = front - upper * front:Dot(upper) end
	bend:Normalize()
	bend = bend * cos(r) + inward * sin(r)
	bend = bend - upper * bend:Dot(upper)
	bend:Normalize()
	local fore = upper * cos(e) + bend * sin(e)
	local hinge = bend:Cross(upper)
	return shoulder + upper * body.upper + fore * body.fore, -bend, hinge * -s - up * 0.5, fore
end

-- how far the middle of these is from the skin
local REST = { pelvis = 4.4, spine = 4.2, head = 3, upR = 2.8, upL = 2.8, caR = 2.3, caL = 2.3 }

-- how high the floor is under a hand or a foot, looked at again only when that has moved
local function Ground(play, ent, base)
	return function(key, at)
		if not ent then return base end
		local g = play.ground[key]
		if not g then g = { x = 1e9, y = 0, z = base, base = base } play.ground[key] = g end
		if (g.x - at.x) ^ 2 + (g.y - at.y) ^ 2 > 4 or abs(g.base - base) > 3 then
			local BD = hg.BodyDrive
			local z = BD.Floor and BD.Floor(at.x, at.y, base, 14, 16)
			g.x, g.y, g.to, g.base = at.x, at.y, z, base
		end
		-- (nothing there: as high as the rest of the floor)
		g.z = g.z + ((g.to or base) - g.z) * 0.25
		return g.z
	end
end

-- The whole body t seconds into it, standing on origin (floor height) and facing yaw.
-- shake: 0..1. Returns [part] = where, [part] = angle
function GM.Pose(play, t, origin, yaw, shake, real)
	local def, body, BD, m, sc = play.def, play.body, hg.BodyDrive, play.m, play.scale
	local F, L = Angle(0, yaw, 0):Forward(), -Angle(0, yaw, 0):Right()
	play.W = function(x, y, z) return origin + (F * x + L * (y * m) + WUP * z) * sc end
	play.Ground = Ground(play, real, origin.z)

	local since = t - (play.at or -1)
	play.at, play.pole, play.lift = t, play.pole or {}, play.lift or {}
	local function Turn(v, axis, deg) return deg == 0 and v or BD.Turn(v, axis, deg) end
	local function Rel(up, front, bend, side, turn)
		local left = up:Cross(front)
		front = Turn(front, up, turn)
		left = up:Cross(front)
		up = Turn(up, front, -side)
		left = up:Cross(front)
		up, front = Turn(up, left, bend), Turn(front, left, bend)
		return { up = up, front = front, left = up:Cross(front) }
	end

	local pitch, twist, turn = Read(def.pel, t, 1), rad(Read(def.pel, t, 2) * m), Read(def.pel, t, 3) * m
	local pf, pl = F * cos(twist) + L * sin(twist), nil
	local up = Turn(WUP, L, pitch)
	pf = Turn(pf, L, pitch)
	up, pf = Turn(up, WUP, turn), Turn(pf, WUP, turn)

	-- breath, and the shaking of somebody it costs a lot
	local now = t + play.seed
	local h = play.hurt
	local breath = sin(now * (2 + 1.6 * h)) * (0.8 + 1.6 * h)
	local tremble = (sin(now * 31) + sin(now * 23 + 1)) * 0.35 * h
	local roll = shake > 0 and (sin(now * 3.1) + 0.6 * sin(now * 5.3 + 2)) * 5 * shake or 0
	local rock = shake > 0 and (sin(now * 2.6 + 1) + 0.5 * sin(now * 4.7)) * 4 * shake or 0

	local C = Rel(up, pf, Read(def.ch, t, 1) + breath + rock + tremble, Read(def.ch, t, 2) * m + roll, Read(def.ch, t, 3) * m)
	local H = Rel(C.up, C.front, Read(def.hd, t, 1) - breath * 0.6 - rock * 0.5 + tremble, Read(def.hd, t, 2) * m - roll * 0.6, Read(def.hd, t, 3) * m)
	pl = up:Cross(pf)

	local ang = { pelvis = BD.PelvisAng(up, pf), spine = BD.SpineAng(C.up, C.front), head = BD.HeadAng(H.up, H.front) }
	local root = play.W(Read(def.hip, t, 1), Read(def.hip, t, 2), Read(def.hip, t, 3)) + L * (roll * 0.25) + F * (rock * 0.25)
	local pos = BD.Place(body, root, ang)

	local base = origin.z
	local function Leg(side)
		local from = m < 0 and Other(side) or side
		local s = side == "L" and 1 or -1
		local k = def["f" .. from]
		local at = play.W(Read(k, t, 1), Read(k, t, 2), 0)
		local z = Read(k, t, 3)
		local floor = play.Ground(side .. "f", at)
		at.z = floor + body.ankle + (z - 3.7) * sc
		local tp, ty = rad(Read(k, t, 4)), rad(Read(k, t, 5) * m)
		local toe = (F * cos(ty) + L * sin(ty)) * cos(tp) - WUP * sin(tp)
		-- up on the toes the ankle is as high as the foot is long
		at.z = max(at.z, floor + 7 * sin(tp) * sc + 0.3)
		-- a knee folds one way only: forwards under the hips, up when the leg points ahead, down when it
		-- points back. (The way the hips face says nothing any more once the leg points there too)
		local dir = at - pos["th" .. side]
		dir:Normalize()
		local knee = -Read(k, t, 6) * s
		local left = Turn(pl, dir, knee)
		BD.Leg(body, ang, side, pos["th" .. side], at, dir:Cross(left), left, toe)
	end
	Leg("R") Leg("L")
	BD.Place(body, root, ang, 10, 15)
	-- it rests on whatever is lowest, nothing goes into the floor
	-- (as quickly as a body can rise, not in one jump)
	local most = (since < 0 or since > 0.2) and 9 or (play.rest or 0) + 55 * since
	local rest = max((play.rest or 0) - 40 * max(min(since, 0.2), 0), 0)
	if rest > 0 then
		root = root + WUP * rest
		BD.Place(body, root, ang, 1, 15)
		Leg("R") Leg("L")
		BD.Place(body, root, ang, 10, 15)
	end
	for _ = 1, 3 do
		local deep = 0
		for key, r in pairs(REST) do if pos[key] then deep = max(deep, base + r * sc - pos[key].z) end end
		deep = min(deep, most - rest)
		if deep < 0.05 then break end
		rest = rest + deep
		root = root + WUP * deep
		BD.Place(body, root, ang, 1, 15)
		Leg("R") Leg("L")
		BD.Place(body, root, ang, 10, 15)
	end

	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		if body.parts["up" .. side] then
			local keys = def["h" .. (m < 0 and Other(side) or side)]
			local a, b, u = At(keys, t)
			local shoulder = pos["up" .. side]
			local wrist, out, palm, fingers = Hand(play, a, side, shoulder, C, H, F, L, pos)
			if b then
				local w2, o2, p2, f2 = Hand(play, b, side, shoulder, C, H, F, L, pos)
				local w = Smooth(u)
				local far = wrist:Distance(w2)
				wrist = LerpVector(w, wrist, w2)
				-- picked up and put down, not dragged
				if a[2] ~= "a" and b[2] ~= "a" and far > 3 then wrist = wrist + (WUP * 0.8 + C.left * (side == "L" and 0.25 or -0.25)) * (min(far * 0.3, 5) * sin(w * math.pi)) end
				out, palm, fingers = LerpVector(w, out, o2), LerpVector(w, palm, p2), LerpVector(w, fingers, f2)
				if fingers:LengthSqr() < 0.05 then fingers = wrist - shoulder end
			end
			fingers:Normalize()
			wrist.z = max(wrist.z, base + 1.5)
			local up_, fo, ha = "up" .. side, "fo" .. side, "ha" .. side
			-- not through their own shoulder on the way
			local short = body.arm * 0.5 - wrist:Distance(shoulder)
			if short > 0 then wrist = wrist + (C.front + C.left * (side == "L" and 0.35 or -0.35)) * short end
			wrist.z = max(wrist.z, base + 1.5)
			-- the elbow comes round, it never jumps to the other side
			local lift = play.lift[side] or 0
			out = out:GetNormalized() + WUP * lift
			local dir = (wrist - shoulder):GetNormalized()
			out = out - dir * out:Dot(dir)
			local had = play.pole[side]
			if had then
				had = had - dir * had:Dot(dir)
				if had:LengthSqr() > 0.01 then
					had:Normalize()
					if out:LengthSqr() < 0.01 then out = had end
					out:Normalize()
					local most = (since < 0 or since > 0.2) and 180 or 500 * since
					local off = math.deg(math.acos(clamp(had:Dot(out), -1, 1)))
					if off > most then
						local axis = dir * (had:Cross(out):Dot(dir) >= 0 and 1 or -1)
						out = Turn(had, axis, most)
					end
				end
			end
			play.pole[side] = Vector(out)
			BD.Arm(body, ang, side, shoulder, wrist, out, palm, fingers)
			-- the elbow stays off the floor
			if ang[up_] then
				local low = base + 1.8 - (shoulder.z + ang[up_]:Forward().z * body.upper)
				local dt = (since < 0 or since > 0.2) and 0.2 or since
				play.lift[side] = clamp(lift + (low > 0 and min(low, 4) * 9 or -1.5) * dt, 0, 2)
			end
			-- (a hand that is on its own shoulder has no direction: it keeps the last one)
			for _, key in ipairs({ up_, fo, ha }) do ang[key] = ang[key] or play.last and play.last[key] end
		end
	end
	play.last, play.rest = ang, rest
	BD.Place(body, root, ang, 4, 9)
	return pos, ang, H, C
end