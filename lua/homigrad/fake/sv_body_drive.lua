-- Steers a whole ragdoll towards a pose.
--
-- Turning one limb at a time does next to nothing: a thigh that is told to swing
-- has to drag the calf, the foot and half the hips with it, and all of them were
-- told something else, so the joints eat the movement and the body just lies
-- there. Here the pose is worked out from the hips to the fingertips first, and
-- then every part gets the speed AND the spin that belong to it. They all agree,
-- so no joint has anything to resist, and the floor and walls still push back.
--
-- Bone axes are the same on every ValveBiped model:
--   pelvis X left, Y up, Z front   spine X up, Y front, Z left
--   head X up, Z right             limbs X along the bone, Z the hinge (left)
--   hand X fingers, -Y palm

hg = hg or {}
hg.BodyDrive = hg.BodyDrive or {}
local BD = hg.BodyDrive

local ZERO, NOANG, WUP = Vector(0, 0, 0), Angle(0, 0, 0), Vector(0, 0, 1)
local sin, cos, clamp, exp, sqrt = math.sin, math.cos, math.Clamp, math.exp, math.sqrt
local max, min, acos, RAD = math.max, math.min, math.acos, math.pi / 180
local LocalToWorld, WorldToLocal, IsValid = LocalToWorld, WorldToLocal, IsValid

local PARTS = {
	{ "pelvis", { "Pelvis" } },
	{ "spine", { "Spine2", "Spine4", "Spine1", "Spine" }, "pelvis" },
	{ "head", { "Head1" }, "spine" },
	{ "upR", { "R_UpperArm" }, "spine" }, { "foR", { "R_Forearm" }, "upR" }, { "haR", { "R_Hand" }, "foR" },
	{ "upL", { "L_UpperArm" }, "spine" }, { "foL", { "L_Forearm" }, "upL" }, { "haL", { "L_Hand" }, "foL" },
	{ "thR", { "R_Thigh" }, "pelvis" }, { "caR", { "R_Calf" }, "thR" }, { "ftR", { "R_Foot" }, "caR" },
	{ "thL", { "L_Thigh" }, "pelvis" }, { "caL", { "L_Calf" }, "thL" }, { "ftL", { "L_Foot" }, "caL" },
}
local ORDER = {}
for i, def in ipairs(PARTS) do ORDER[i] = def[1] end
BD.Order = ORDER

local function Smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function Near(dt, rate) return 1 - exp(-dt * rate) end
local function Flat(v, axis) return v - axis * v:Dot(axis) end
BD.Smooth, BD.Near, BD.Flat = Smooth, Near, Flat

---------------------------------------------------------------------------
-- the body
---------------------------------------------------------------------------
function BD.Build(rag)
	if not IsValid(rag) then return end
	local parts, taken = {}, {}
	for i = 1, #PARTS do
		local def = PARTS[i]
		for _, name in ipairs(def[2]) do
			local bone = rag:LookupBone("ValveBiped.Bip01_" .. name)
			local id = bone and rag:TranslateBoneToPhysBone(bone)
			if id and id >= 0 and not taken[id] and rag:TranslatePhysBoneToBone(id) == bone then
				local phys = rag:GetPhysicsObjectNum(id)
				if IsValid(phys) then
					taken[id] = true
					local part = { phys = phys, id = id, key = def[1], up = parts[def[3]], com = phys:GetMassCenter() }
					if part.up then
						-- where it hangs on its parent: the same whatever pose the body is in
						part.off = WorldToLocal(phys:GetPos(), NOANG, part.up.phys:GetPos(), part.up.phys:GetAngles())
					end
					parts[def[1]] = part
					break
				end
			end
		end
	end
	if not parts.pelvis or not parts.spine then return end

	local function Len(a, b, low, high, default)
		if not a or not b or not b.off or b.up ~= a then return default end
		return clamp(b.off:Length(), low, high)
	end
	local body = {
		rag = rag, parts = parts, nextLimp = 0,
		thigh = Len(parts.thR, parts.caR, 13, 24, 17.8), calf = Len(parts.caR, parts.ftR, 12, 23, 16.5),
		upper = Len(parts.upR, parts.foR, 7, 16, 11.7), fore = Len(parts.foR, parts.haR, 7, 16, 11.5),
		ankle = 3.7, seed = math.Rand(0, 100),
	}
	body.leg = body.thigh + body.calf
	body.arm = body.upper + body.fore
	body.hip = body.leg + body.ankle -- standing with straight legs
	return body
end

function BD.Alive(body)
	if not IsValid(body.rag) then return false end
	for _, part in pairs(body.parts) do
		if not IsValid(part.phys) then return false end
	end
	return true
end

-- broken and cut limbs hang loose
function BD.Limp(body, now)
	if now < body.nextLimp then return end
	body.nextLimp = now + 0.35
	for _, part in pairs(body.parts) do
		part.limp = hg.IsFloppyPhys and hg.IsFloppyPhys(body.rag, part.id, true) or false
	end
end

---------------------------------------------------------------------------
-- directions and angles
---------------------------------------------------------------------------
function BD.PelvisAng(up, front) return up:Cross(front):AngleEx(front) end
function BD.SpineAng(up, front) return up:AngleEx(up:Cross(front)) end
function BD.HeadAng(up, front) return up:AngleEx(front:Cross(up)) end

-- up, front, left
function BD.PelvisFrame(body)
	local a = body.parts.pelvis.phys:GetAngles()
	return -a:Right(), a:Up(), a:Forward()
end
function BD.SpineFrame(body)
	local a = body.parts.spine.phys:GetAngles()
	return a:Forward(), -a:Right(), a:Up()
end

function BD.Turn(v, axis, deg)
	local r = math.rad(deg)
	local c, s = cos(r), sin(r)
	return v * c + axis:Cross(v) * s + axis * (axis:Dot(v) * (1 - c))
end
local Turn = BD.Turn

-- a leg from the hip to where the ankle should be. toe: which way the foot points
function BD.Leg(body, ang, side, hip, ankle, front, left, toe)
	local dir = ankle - hip
	local dist = dir:Length()
	if dist < 1 then return end
	dir:Div(dist)
	dist = clamp(dist, body.leg * 0.34, body.leg * 0.992)
	local bend = Flat(front, dir)
	if bend:LengthSqr() < 0.02 then bend = Flat(dir:Cross(left), dir) end
	if bend:LengthSqr() < 0.001 then return end
	bend:Normalize()
	local a, b = body.thigh, body.calf
	local c = clamp((a * a + dist * dist - b * b) / (2 * a * dist), -1, 1)
	local upper = dir * c + bend * sqrt(1 - c * c)
	local lower = dir * dist - upper * a
	lower:Normalize()
	-- the hinge is square to the plane the knee bends in
	local hinge = dir:Cross(bend)
	hinge:Normalize()
	if hinge:Dot(left) < 0 then hinge = -hinge end
	ang["th" .. side] = upper:AngleEx(hinge)
	ang["ca" .. side] = lower:AngleEx(hinge)
	if toe then
		local h = Flat(hinge, toe)
		if h:LengthSqr() > 0.01 then
			h:Normalize()
			ang["ft" .. side] = toe:AngleEx(h)
		end
	end
	return hip + dir * dist
end

-- an arm from the shoulder to where the wrist should be; out = where the elbow goes
function BD.Arm(body, ang, side, shoulder, wrist, out, palm, fingers)
	local dir = wrist - shoulder
	local dist = dir:Length()
	if dist < 0.5 then return end
	dir:Div(dist)
	dist = clamp(dist, body.arm * 0.3, body.arm * 0.985)
	local pole = Flat(out, dir)
	if pole:LengthSqr() < 0.01 then pole = Flat(WUP, dir) end
	if pole:LengthSqr() < 0.001 then return end
	pole:Normalize()
	local a, b = body.upper, body.fore
	local c = clamp((a * a + dist * dist - b * b) / (2 * a * dist), -1, 1)
	local upper = dir * c + pole * sqrt(1 - c * c)
	local lower = dir * dist - upper * a
	lower:Normalize()
	local hinge = lower:Cross(upper)
	if hinge:LengthSqr() < 0.002 then hinge = dir:Cross(pole) end
	hinge:Normalize()
	ang["up" .. side] = upper:AngleEx(hinge)
	ang["fo" .. side] = lower:AngleEx(hinge)
	fingers = fingers or lower
	palm = Flat(palm or -hinge, fingers)
	if palm:LengthSqr() > 0.01 then
		palm:Normalize()
		ang["ha" .. side] = fingers:AngleEx(palm:Cross(fingers))
	end
end

-- an arm in degrees, seen from the chest: a raised forward (180 overhead), o out to
-- the side, r elbow turned outwards (-) or inwards (+), e elbow bent
function BD.ArmPose(ang, side, up, front, left, a, o, r, e)
	local s = side == "L" and 1 or -1
	a, o, r, e = math.rad(a), math.rad(o), math.rad(r), math.rad(clamp(e, 2, 145))
	local out = left * s
	local swing = up * sin(a) + front * cos(a)
	local upper = (front * sin(a) - up * cos(a)) * cos(o) + out * sin(o)
	local inward = Flat(-out, upper)
	if inward:LengthSqr() < 0.01 then inward = Flat(-up, upper) end
	inward:Normalize()
	local bend = Flat(swing, upper)
	if bend:LengthSqr() < 0.01 then bend = Flat(front, upper) end
	bend:Normalize()
	bend = Flat(bend * cos(r) + inward * sin(r), upper)
	bend:Normalize()
	local fore = upper * cos(e) + bend * sin(e)
	local hinge = bend:Cross(upper)
	hinge:Normalize()
	ang["up" .. side] = upper:AngleEx(hinge)
	ang["fo" .. side] = fore:AngleEx(hinge)
	-- loose wrist, palm facing in and a little down
	local palm = Flat(hinge * -s - up * 0.5, fore)
	if palm:LengthSqr() > 0.01 then
		palm:Normalize()
		ang["ha" .. side] = fore:AngleEx(palm:Cross(fore))
	end
end

---------------------------------------------------------------------------
-- where every part ends up when the hips are at root and the parts have these
-- angles. A part without an angle keeps the one it has.
-- from, to: only these of the list (1-3 trunk and head, 4-6 right arm, 7-9 left arm,
-- 10-15 legs), when nothing else changed since the last time
---------------------------------------------------------------------------
function BD.Place(body, root, ang, from, to)
	local P, pos = body.parts, body.pos or {}
	body.pos = pos
	for i = from or 1, to or #ORDER do
		local key = ORDER[i]
		local part = P[key]
		if part then
			if part.up then
				local up = part.up.key
				pos[key] = LocalToWorld(part.off, NOANG, pos[up], ang[up] or part.up.phys:GetAngles())
			else
				pos[key] = root
			end
		end
	end
	return pos
end

---------------------------------------------------------------------------
-- steering
---------------------------------------------------------------------------
-- how it has to spin to get to an angle: axis * degrees, along the part's own axes
local function Off(phys, ang)
	local _, d = WorldToLocal(ZERO, ang, ZERO, phys:GetAngles())
	-- the turning matrix of that angle, written out: this runs for every part on every
	-- tick, and asking the engine for the nine numbers one by one cost more than all the rest
	local p, y, r = d.p * RAD, d.y * RAD, d.r * RAD
	local sp, cp, sy, cy, sr, cr = sin(p), cos(p), sin(y), cos(y), sin(r), cos(r)
	local turn = acos(clamp((cp * cy + sr * sp * sy + cr * cy + cr * cp - 1) / 2, -1, 1))
	if turn < 0.003 then return Vector(0, 0, 0) end
	local x, y2, z = sr * cp - (cr * sp * sy - sr * cy), cr * sp * cy + sr * sy + sp, cp * sy - (sr * sp * cy - cr * sy)
	local n = x * x + y2 * y2 + z * z
	if n < 1e-8 then return Vector(0, 0, 0) end
	n = turn / RAD / sqrt(n)
	return Vector(x * n, y2 * n, z * n)
end
BD.Off = Off

-- Muscles push one part of the body off another. They can't lift the whole of it,
-- and they can't set it spinning: what the steering adds up to is measured and
-- taken out again, as one stiff body. A fall stays a fall, and nobody turns round
-- and round on the floor.
local function Momentum(body, angular)
	-- Reuse only the storage. Every sample reads the current mass and motion.
	local list, n, mass = body.momentum or {}, 0, 0
	body.momentum = list
	local mid = Vector(0, 0, 0)
	for i = 1, #ORDER do
		local part = body.parts[ORDER[i]]
		if part then
			local phys = part.phys
			local m, at = phys:GetMass(), phys:LocalToWorld(part.com)
			n = n + 1
			local p = list[n]
			if not p then p = {} list[n] = p end
			p[1], p[2], p[3], p[4] = phys, m, at, phys:GetVelocity()
			p[5] = angular and phys:GetAngleVelocity() or nil
			mass = mass + m
			mid:Add(at * m)
		end
	end
	for i = #list, n + 1, -1 do list[i] = nil end
	list.mass = mass
	mid:Mul(1 / mass)
	-- Both passes use the same offset from the centre of mass.
	for i = 1, n do list[i][3]:Sub(mid) end
	return list
end

local SPREAD = 14 -- a part's own resistance to turning: its size squared
local function Balance(body, list)
	local sum, turn = Vector(0, 0, 0), Vector(0, 0, 0)
	local xx, yy, zz, xy, xz, yz = 0, 0, 0, 0, 0, 0
	for i = 1, #list do
		local p = list[i]
		local phys, m, r = p[1], p[2], p[3]
		local dv = phys:GetVelocity() - p[4]
		dv:Mul(m)
		local dw = phys:LocalToWorldVector(phys:GetAngleVelocity() - p[5])
		dw:Mul(RAD * m * SPREAD)
		sum:Add(dv)
		turn:Add(r:Cross(dv))
		turn:Add(dw)
		xx, yy, zz = xx + m * (r.y * r.y + r.z * r.z + SPREAD), yy + m * (r.x * r.x + r.z * r.z + SPREAD), zz + m * (r.x * r.x + r.y * r.y + SPREAD)
		xy, xz, yz = xy - m * r.x * r.y, xz - m * r.x * r.z, yz - m * r.y * r.z
	end
	-- the spin a stiff body would have got from it
	local a, b, c = yy * zz - yz * yz, xz * yz - xy * zz, xy * yz - xz * yy
	local det = xx * a + xy * b + xz * c
	local w = Vector(0, 0, 0)
	if math.abs(det) > 1 then
		local d, e, f = xx * zz - xz * xz, xy * xz - xx * yz, xx * yy - xy * xy
		w = Vector((a * turn.x + b * turn.y + c * turn.z) / det, (b * turn.x + d * turn.y + e * turn.z) / det, (c * turn.x + e * turn.y + f * turn.z) / det)
	end
	local negV = sum * (-1 / list.mass)
	local deg = w * (180 / math.pi)
	for i = 1, #list do
		local p = list[i]
		p[1]:AddVelocity(negV - w:Cross(p[3]))
		p[1]:AddAngleVelocity(-p[1]:WorldToLocalVector(deg))
	end
end

-- Limbs that thrash against the floor push the body round and along it like a
-- beetle. On the ground nearly all of that is lost in clothes and skin: this takes
-- the turning about the upright axis and the slow creeping out, and nothing else
-- (rolling over, or being dragged, kicked and thrown, stay as they are).
function BD.Settle(body, dt, w)
	local rag, now = body.rag, CurTime()
	if now >= (body.nextSeat or 0) then
		body.nextSeat = now + 0.1
		local at = body.parts.pelvis.phys:GetPos()
		local z = BD.Floor(at.x, at.y, at.z, 4, 24)
		body.seated = z ~= nil and not rag:IsPlayerHolding()
	end
	if not body.seated then return end
	local list = Momentum(body)
	local spin, inertia, vx, vy = 0, 0, 0, 0
	for i = 1, #list do
		local p = list[i]
		local m, r, v = p[2], p[3], p[4]
		spin = spin + m * (r.x * v.y - r.y * v.x)
		inertia = inertia + m * (r.x * r.x + r.y * r.y + SPREAD)
		vx, vy = vx + m * v.x, vy + m * v.y
	end
	vx, vy = vx / list.mass, vy / list.mass
	local speed = sqrt(vx * vx + vy * vy)
	local yaw = spin / max(inertia, 1) -- rad/s
	-- Limbs that change shape against the floor walk the body round without it ever having any
	-- spin. So the way it lies is remembered, and a slow creep away from it is undone. A real
	-- shove, a roll or a pull is too fast for that and simply becomes the new way
	local want = 0
	local P = body.parts
	local a, b = P.caR or P.thR, P.caL or P.thL
	if a and b and P.spine then
		local h = P.spine.phys:GetPos() - (a.phys:GetPos() + b.phys:GetPos()) * 0.5
		if h.x * h.x + h.y * h.y > 100 then
			local dir = math.deg(math.atan2(h.y, h.x))
			local off = body.lies and math.AngleDifference(dir, body.lies) or 0
			if not body.lies or now - (body.liesAt or 0) > 0.5 or math.abs(off) > 24 or math.abs(yaw) > 1.6 or speed > 95 then
				body.lies, off = dir, 0
			end
			body.liesAt = now
			want = -math.Clamp(math.rad(off) * 4, -0.8, 0.8)
		else
			body.lies = nil
		end
	end
	local take = (yaw - want) * Near(dt, 9 * (w or 1))
	local slow = speed < 95 and Near(dt, 5 * (w or 1)) or 0
	-- (it used to let anything under 7 degrees a second go: they crept round for ever)
	if math.abs(yaw - want) < 0.004 and speed < 0.6 then return end
	local correction = Vector(0, 0, math.deg(take))
	for i = 1, #list do
		local p = list[i]
		local r = p[3]
		p[1]:AddVelocity(Vector(take * r.y - vx * slow, -take * r.x - vy * slow, 0))
		p[1]:AddAngleVelocity(-p[1]:WorldToLocalVector(correction))
	end
end

-- root: where the hips should be, or nil to leave them where they are
-- ang:  [part] = Angle    k: [part] = 0..1, how firmly (missing = left alone)
-- o:    gain (how eager, 1/s), top (fastest, units/s), spin (deg/s), push (most a
--       part may change speed in one second), up = false: never hold it against gravity
local NOTHING = {}
function BD.Follow(body, root, ang, k, dt, o)
	if dt <= 0 then return end
	o = o or NOTHING
	local P = body.parts
	local base = P.pelvis.phys
	local moving = root ~= nil
	local pos = BD.Place(body, root or base:GetPos(), ang)
	local carry = moving and ZERO or base:GetVelocity()

	local gain, top, spin = o.gain or 11, o.top or 420, o.spin or 900
	local most = (o.push or 9000) * dt
	local hold = o.up ~= false
	local last = body.last
	if not last then last = {} body.last = last end
	-- the target's own speed, so that the parts are not always a step behind
	local tick = engine.TickCount()
	local fresh = body.lastAt ~= nil and tick - body.lastAt > 0 and tick - body.lastAt <= 3
	body.lastAt = tick
	local before = o.neutral and Momentum(body, true) or nil
	-- (steered on every other tick, together with others: as firm as on both of them)
	local twice = body.twice
	for i = 1, #ORDER do
		local key = ORDER[i]
		local part, w = P[key], k[key]
		local a = ang[key]
		if part and w and w > 0.003 and not part.limp and a then
			local phys = part.phys
			phys:Wake()
			local firm = w
			if twice then w = 1 - (1 - min(w, 1)) ^ 2 end

			local at = LocalToWorld(part.com, NOANG, pos[key], a)
			local rel = moving and at or at - pos.pelvis
			local lead = ZERO
			local was = last[key]
			if fresh and was then
				lead = (rel - was) / dt
				local n = lead:Length()
				if n > top then lead:Mul(top / n) end
			end
			last[key] = rel

			local now = phys:LocalToWorld(part.com)
			-- at may also be last[key]. Only mutate the new difference vector.
			local change = at - now
			change:Mul(gain)
			local n = change:Length()
			if n > top then change:Mul(top / n) end
			change:Add(lead)
			change:Add(carry)
			change:Sub(phys:GetVelocity())
			change:Mul(w)
			if not hold and change.z > 0 then change.z = change.z * (o.lift or 0) end
			n = change:Length()
			if n > most * firm then change:Mul(most * firm / n) end
			phys:AddVelocity(change)

			local turn = Off(phys, a)
			turn:Mul(gain)
			n = turn:Length()
			if n > spin then turn:Mul(spin / n) end
			turn:Sub(phys:GetAngleVelocity())
			turn:Mul(w)
			phys:AddAngleVelocity(turn)
		else
			last[key] = nil
		end
	end

	if before then Balance(body, before) end
end
-- forget the last target (after a jump to another pose)
function BD.Reset(body) body.last, body.lastAt = nil, nil end

---------------------------------------------------------------------------
-- ground
---------------------------------------------------------------------------
-- what a body can stand or lie on: the map and props, never a person or a weapon
local never = setmetatable({}, { __mode = "k" }) -- what an entity is does not change
function BD.Ground(ent)
	local no = never[ent]
	if no == nil then
		no = ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll() or ent:IsWeapon()
		never[ent] = no
	end
	return not (no or IsValid(ent:GetParent()))
end

local down = { mask = MASK_SOLID, filter = BD.Ground, mins = Vector(-2, -2, 0), maxs = Vector(2, 2, 2) }
function BD.Floor(x, y, z, above, below, wide)
	down.start = Vector(x, y, z + above)
	down.endpos = Vector(x, y, z - below)
	local tr = wide and util.TraceHull(down) or util.TraceLine(down)
	if tr.Hit and not tr.StartSolid then return tr.HitPos.z, tr.HitNormal, tr end
end
