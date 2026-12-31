-- What an overdose looks like on somebody who is still on their feet (sh_overdose.lua says
-- how bad it is, when they sink and where the legs want to go), and what it does to the
-- faces around you when it is yours.
--
--   the feet     every foot stands where it was put down until the body has gone too far from
--                it, then it is flung after it: to wherever the push takes them, wide, late,
--                sometimes across the other one. So they never slide and never walk in step
--   the body     hangs over at the waist, deeper and deeper, catches itself; swings after the
--                feet like a weight on a pole
--   the arms     hang and swing. When they are about to fall the arms fly out
--   led          one arm up in the two hands of the other one, who pulls
--
-- hg.OverdoseBody  from hg.MoveBody    hg.OverdoseArms from hg.MoveArms    hg.LeadHands from
-- hg.MainTPIKFunction    hg.OverdoseWarp from DrawPlayerRagdoll (what only you see)

hg = hg or {}
-- (loaded before sh_overdose.lua: its functions are only asked for when they are needed)
hg.Overdose = hg.Overdose or {}
local O = hg.Overdose

local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local IsValid, CurTime = IsValid, CurTime
local sin, cos, pi, clamp, min, max, abs, exp = math.sin, math.cos, math.pi, math.Clamp, math.min, math.max, math.abs, math.exp
local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function Hash(ply, n) return O.Hash(ply, n) end
local FAR = 2400 * 2400

local function Near(x, want, rate, dt) return x + (want - x) * (1 - exp(-rate * dt)) end
local function BoneAt(ent, name)
	local b = ent:LookupBone(name)
	local m = b and ent:GetBoneMatrix(b)
	if m then return m, b end
end
local function Bare(wep) return IsValid(wep) and hg.FracHands and hg.FracHands.EMPTY[wep:GetClass()] and not (wep.GetFists and wep:GetFists()) end

-- how the foot of that model lies when it stands flat, seen from the way it points
local flat = {}
local function FlatFoot(ent)
	local mdl = ent:GetModel() or ""
	local n = flat[mdl]
	if n == nil then
		n = false
		local cs = ClientsideModel(mdl)
		if IsValid(cs) then
			cs:SetNoDraw(true)
			cs:SetPos(vector_origin)
			cs:SetAngles(angle_zero)
			cs:ResetSequence(0)
			cs:SetCycle(0)
			cs:SetupBones()
			n = {}
			for _, side in ipairs({ "L", "R" }) do
				local foot, toe = BoneAt(cs, B .. side .. "_Foot"), BoneAt(cs, B .. side .. "_Toe0")
				if foot then
					-- (turned so that the toes point straight on)
					local yaw = toe and (toe:GetTranslation() - foot:GetTranslation()):Angle().y or 0
					n[side] = select(2, WorldToLocal(vector_origin, foot:GetAngles(), vector_origin, Angle(0, yaw, 0)))
					local z = foot:GetTranslation().z
					n[side .. "z"] = z > 2 and z < 7 and z or 3.6
				end
			end
			cs:Remove()
			if not n.L or not n.R then n = false end
		end
		flat[mdl] = n
	end
	return n
end

---------------------------------------------------------------------------
-- once a frame
---------------------------------------------------------------------------
local tr = { mins = Vector(-1.5, -1.5, 0), maxs = Vector(1.5, 1.5, 1), mask = MASK_PLAYERSOLID }
local function Floor(ply, at, z)
	tr.start, tr.endpos, tr.filter = Vector(at.x, at.y, z + 18), Vector(at.x, at.y, z - 24), ply
	local t = util.TraceHull(tr)
	return t.Hit and not t.StartSolid and t.HitPos.z or z
end

-- something in the eyes makes the same legs (sh_eyes_hurt.lua), but they are wide awake
local function Hurt(ply) return hg.EyesHurt and hg.EyesHurt.K(ply) or 0 end
-- and so does drink (sh_alcohol.lua)
local function Merry(ply) return hg.Drunk and hg.Drunk(ply) or 0 end
local function Eyes(ply) return max(Hurt(ply), 1.25 * Merry(ply)) end

local function State(ply)
	local st = ply.hgODPose
	local now = CurTime()
	local k, eyes = O.Of(ply), Eyes(ply)
	local awake = eyes * 0.6 > k
	if awake then k = eyes * 0.6 end
	local led = O.Leader(ply)
	if not st then
		if k < 0.04 and not led then return end
		st = { at = now, k = 0, on = 0, fold = 0, vel = Vector(), lean = Vector(), leanV = Vector(), feet = {}, dip = 0, led = 0, hard = 0, low = 0, seed = ply:EntIndex() * 2.3 }
		ply.hgODPose = st
	end
	local frame = FrameNumber()
	if st.frame == frame then return st end
	st.frame = frame
	if now - st.at > 0.5 or now < st.at then st.feet, st.at = {}, now end
	local dt = min(now - st.at, 0.1)
	st.at, st.dt = now, dt
	st.k = Near(st.k, k, 1.6, dt)
	local up = O.Standing(ply) and ply:WaterLevel() < 2 and ply:GetNWString("hg_CustomAnim", "") == "" and ply:GetNWFloat("InLegKick", 0) <= now
		and not (ply.IsPlayingTaunt and ply:IsPlayingTaunt())
	local ground = up and ply:IsOnGround()
	st.on = Near(st.on, ground and 1 or 0, ground and 6 or 12, dt)
	st.low = Near(st.low, ply:Crouching() and 1 or 0, 8, dt)
	st.led = Near(st.led, led and 1 or 0, led and 7 or 5, dt)
	st.by = led or st.led > 0.02 and st.by or nil
	if (k < 0.02 and not led and st.k < 0.02 and st.led < 0.02) or not ply:Alive() then ply.hgODPose = nil return end

	local vel = ply:GetVelocity()
	vel.z = 0
	local speed = vel:Length()
	st.speed = Near(st.speed or speed, speed, 8, dt)
	st.fold = Near(st.fold, awake and max(0.26 * Hurt(ply), 0.1 * Merry(ply)) or O.Fold(ply, now, O.Of(ply)), awake and 6 or 2.6, dt)
	local nod, caught = O.Nod(ply, now)
	if awake then nod, caught = 0.15, 0 end
	st.nod, st.caught = nod, caught
	st.still = 1 - Smooth((st.speed - 12) / 60)
	-- acid: it drives them. The pain comes in blows, and each one doubles them up or throws
	-- them back; in between they shake their head and cannot keep a foot on the ground
	local acid = awake and hg.EyesHurt and hg.EyesHurt.Kind(ply) == hg.EyesHurt.ACID and Hurt(ply) or 0
	st.acid = Near(st.acid or 0, acid, 5, dt)
	local blow = 0
	if st.acid > 0.02 then
		local x = now / 1.05 + st.seed
		local n, u = math.floor(x), x % 1
		if Hash(ply, n * 1.7) > 0.28 then blow = sin(u * pi) ^ 1.6 * (Hash(ply, n * 1.7 + 4.3) > 0.4 and 1 or -1) * (0.55 + 0.45 * Hash(ply, n + 2.2)) end
	end
	st.blow = Near(st.blow or 0, blow * st.acid, 13, dt)
	if st.acid > 0.02 then st.fold = min(st.fold, 0.26 * eyes) end

	-- a weight on a pole: it goes over with the push, swings back, and is never quite still
	local kk = max(st.k, 0.25 * st.led)
	local want = vel * (0.05 + 0.06 * kk)
	local r1, r2 = now * 0.9 + st.seed, now * 1.37 + st.seed * 1.9
	want = want + Vector(sin(r1) + 0.5 * sin(r2 * 1.7), cos(r2) + 0.5 * sin(r1 * 2.1), 0) * (3.4 * kk)
	if st.by and IsValid(st.by) then
		local d = st.by:GetPos() - ply:GetPos()
		d.z = 0
		if d:LengthSqr() > 1 then d:Normalize() want = want + d * (9 * st.led) end
	end
	local steps = max(math.ceil(dt / 0.012), 1)
	local h = dt / steps
	for _ = 1, steps do
		st.leanV = st.leanV + ((want - st.lean) * 24 - st.leanV * 3.1) * h
		st.lean = st.lean + st.leanV * h
	end
	local n = st.lean:Length()
	if n > 24 then st.lean:Mul(24 / n) end
	-- how near they are to falling
	st.hard = Near(st.hard, clamp((st.leanV:Length() - 9) / 34, 0, 1) * min(kk * 1.8, 1), 7, dt)
	st.dip = Near(st.dip, 0, 7, dt)

	-- the feet
	if dt > 0 and st.on > 0.02 then
		local pos = ply:GetPos()
		local yaw = Angle(0, ply:EyeAngles().y, 0)
		local f, r = yaw:Forward(), yaw:Right()
		local hot = st.acid or 0
		local thr = (5.5 + clamp(speed * 0.055, 0, 9) + 2 * kk) * (1 - 0.3 * hot)
		local worst, far
		for i, side in ipairs({ "L", "R" }) do
			local s = side == "R" and 1 or -1
			local foot = st.feet[side]
			local wide = 4.4 + 2.6 * kk
			-- where it would stand if it could choose
			local home = pos + r * (s * wide) + f * ((i == 1 and 1.6 or -1) * (1 + kk))
			if not foot or foot.pos:DistToSqr(home) > 55 * 55 then
				foot = { pos = Vector(home.x, home.y, Floor(ply, home, pos.z)), yaw = yaw.y - s * (8 + 8 * kk), u = 1, count = 0 }
				st.feet[side] = foot
			end
			if foot.u < 1 then
				foot.u = min(foot.u + dt / foot.long, 1)
				if foot.u >= 1 then
					foot.pos = foot.to
					st.dip = max(st.dip, 0.5 + 0.5 * min(speed / 110, 1))
					foot.down = now
				end
			else
				-- the way the body is going counts most
				local off = home + vel * 0.1 + st.lean * 0.25 - foot.pos
				off.z = 0
				local e = off:Length() + abs(math.AngleDifference(yaw.y - s * 10, foot.yaw)) * 0.12
				-- (standing about they shift their feet now and then as well)
				e = e + 1.6 * kk * (1 + sin(now * 0.7 + st.seed + i * 2.6))
				-- stamping on the spot, one and then the other
				if hot > 0.05 then e = e + 5.5 * hot * max(sin(now * 5.2 + st.seed + i * pi), 0) * (0.35 + 0.65 * st.still) end
				if not far or e > far then worst, far = side, e end
			end
		end
		local other = worst and st.feet[worst == "R" and "L" or "R"]
		-- (whoever is awake is quicker on their feet: shorter steps, and never both in the air for long)
		if worst and far > thr and (other.u >= 1 or other.u > (awake and 0.86 or 0.62) and speed > 70) then
			local foot = st.feet[worst]
			local s = worst == "R" and 1 or -1
			foot.count = foot.count + 1
			local h1, h2, h3 = Hash(ply, foot.count + s * 0.5), Hash(ply, foot.count + s * 0.5 + 7.1), Hash(ply, foot.count + s * 0.5 + 3.3)
			local long = clamp(0.46 - speed * (awake and 0.0018 or 0.0013), awake and 0.14 or 0.2, 0.46) * (0.88 + 0.3 * h1) * (1 - 0.24 * hot)
			-- as far in front as the body will be by the time it is stood on, and a little beside it
			local to = pos + vel * (long + 0.16) + st.lean * 0.3 + r * (s * (4.2 + 2.4 * kk) + (h2 - 0.5) * 13 * kk) + f * ((h3 - 0.4) * 9 * kk)
			-- one foot in front of the other: it crosses over
			if h1 > 0.86 and kk > 0.3 and speed > 25 then to = to - r * (s * 7.5) end
			foot.from, foot.to = Vector(foot.pos), Vector(to.x, to.y, Floor(ply, to, pos.z))
			foot.yawFrom, foot.yawTo = foot.yaw, yaw.y - s * (4 + 24 * h2 * kk)
			foot.long, foot.u = long, 0
			foot.high = 1.7 + 2.6 * h3 + min(speed, 160) * 0.014 + (1.6 + 2.4 * h2) * hot
			foot.drag = h2
		end
	end
	return st
end

local function Shown(ent, ply)
	return ent == ply and (ply.hgODPose or ply:GetNWFloat("hgOD", 0) > 0.04 or Eyes(ply) > 0.04 or IsValid(ply:GetNWEntity("hgLeadBy"))) and EyePos():DistToSqr(ply:GetPos()) < FAR
end

-- the walking and limping poses leave the legs alone then
function hg.OverdoseLegs(ply)
	local st = ply.hgODPose
	return st ~= nil and st.on > 0.05
end

---------------------------------------------------------------------------
-- body and legs
---------------------------------------------------------------------------
function hg.OverdoseBody(ent, ply, wep)
	if not Shown(ent, ply) then return end
	local st = State(ply)
	local T = hg.PoseTools
	if not st or not T or st.on < 0.02 then return end
	local pelvis = T.PosOf(ent, B .. "Pelvis")
	if not pelvis then return end
	local own = ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes()
	local bare = Bare(wep)
	st.bare = Near(st.bare or (bare and 1 or 0), bare and 1 or 0, 5, st.dt)
	local w = st.on * (1 - 0.75 * st.low)
	local k = max(st.k, 0.25 * st.led)
	-- with something in the hands they are not let hang all the way
	local fold = st.fold * Lerp(st.bare, 0.42, 1) * w
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local lf, lr = st.lean:Dot(f) * w, st.lean:Dot(r) * w
	local now = CurTime()
	local wave = sin(now * 1.1 + st.seed)
	local down = (9.5 * fold + 1.2 * k + 2.6 * st.dip * min(k * 1.6, 1) + 2.4 * st.hard) * w - 2.2 * st.caught * fold
	local roll = 5 * fold * sin(now * 0.47 + st.seed)
	local twist = (7 * wave * k + 9 * fold * sin(now * 0.31 + st.seed * 2)) * w
	local hot, blow = (st.acid or 0) * w, (st.blow or 0) * w
	local bend, rear = max(blow, 0), max(-blow, 0)
	if hot > 0.01 then
		-- the shoulders are wrenched from one side to the other, the knees give at every blow
		twist = twist + (9 * sin(now * 3.1 + st.seed) + 7 * sin(now * 1.7 + st.seed * 2)) * hot * (0.6 + 0.8 * abs(blow))
		roll = roll + 8 * sin(now * 2.3 + st.seed * 1.3) * hot
		down = down + 2.2 * hot + 4.2 * bend + 1.4 * rear
	end

	-- (about the right hand side: below zero is forward. The last one: to the left)
	T.TurnBone(ent, B .. "Pelvis", pelvis, r, -20 * fold - lf * 0.45 - 13 * bend + 7 * rear, twist * 0.5, UP * -down - f * (6.5 * fold + 3.4 * bend - 2.6 * rear) + st.lean * (0.16 * w), false, f, -lr * 0.5 - roll * 0.3)
	local function Turn(name, pitch, yw, rl)
		local at = T.PosOf(ent, B .. name)
		if at then T.TurnBone(ent, B .. name, at, r, pitch, yw, vector_origin, false, f, rl) end
	end
	Turn("Spine", -20 * fold - lf * 0.15 - 13 * bend + 8 * rear, twist * 0.2, -lr * 0.2 - roll * 0.25)
	Turn("Spine1", -23 * fold - lf * 0.2 - 4 * st.hard - 14 * bend + 9 * rear, twist * 0.2, -lr * 0.15 - roll * 0.25)
	Turn("Spine2", -17 * fold - lf * 0.1 - 8 * bend + 7 * rear, -twist * 0.3, lr * 0.1 - roll * 0.2)
	-- the head only hangs there; it lolls about, late for everything
	local loll = st.loll or Vector()
	loll = loll + (Vector(lf, lr, 0) - loll) * (1 - exp(-st.dt * 2.4))
	st.loll = loll
	local drop = (10 + 20 * k) * Smooth(k * 2) * (0.35 + 0.65 * st.nod) * w * (1 - 0.5 * hot) + 10 * bend - 34 * rear
	-- and the head is shaken as if it could be shaken off
	local no = sin(now * 9.5 + st.seed) * hot * (0.35 + 0.65 * Smooth(sin(now * 1.3 + st.seed) * 1.6))
	Turn("Neck1", -drop * 0.45 - (lf - loll.x) * -0.9, 4 * wave * k + 9 * no, (lr - loll.y) * 1.1 - 7 * k * sin(now * 0.6 + st.seed))
	Turn("Head1", -drop * 0.6 - (lf - loll.x) * -1.1 + 14 * st.caught * w, 9 * k * sin(now * 0.43 + st.seed * 3) + 13 * no, (lr - loll.y) * 1.3 - 9 * k * sin(now * 0.6 + st.seed + 0.5))

	-- the legs, bent under it
	local rest = FlatFoot(ent)
	for _, side in ipairs({ "L", "R" }) do
		local foot = st.feet[side]
		local m, b = BoneAt(ent, B .. side .. "_Foot")
		if foot and m then
			local s = side == "R" and 1 or -1
			local ankle = rest and rest[side .. "z"] or 3.6
			local pos, yw, tip = foot.pos, foot.yaw, 0
			if foot.u < 1 then
				local u = foot.u
				-- let go of late, thrown, and set down with a slap
				pos = LerpVector(Smooth(u) * 0.4 + 0.6 * u, foot.from, foot.to)
				pos = pos + UP * (sin(u * pi) * foot.high)
				yw = foot.yawFrom + math.AngleDifference(foot.yawTo, foot.yawFrom) * Smooth(u)
				tip = 26 * (1 - Smooth(u / 0.45)) * (0.6 + foot.drag) - 14 * Smooth((u - 0.6) / 0.25) * (1 - Smooth((u - 0.92) / 0.08))
			else
				if foot.yawTo then foot.yaw = foot.yawTo end
				yw = foot.yaw
				-- the heels come up when they hang far over
				tip = 5 * fold
			end
			local want = Vector(pos.x, pos.y, pos.z + ankle + max(tip, 0) * 0.05)
			local is, ia, scale = m:GetTranslation(), m:GetAngles(), m:GetScale()
			local ang
			if rest then
				ang = select(2, LocalToWorld(vector_origin, rest[side], vector_origin, Angle(0, yw, 0)))
				ang:RotateAroundAxis(Angle(0, yw, 0):Right(), -tip)
			else
				ang = Angle(ia)
			end
			if w < 1 then want, ang = LerpVector(w, is, want), LerpAngle(w, ia, ang) end
			-- the knees go apart a little, and give inwards when it is about to go wrong
			hg.ReachLimb(ent, B .. side .. "_Thigh", B .. side .. "_Calf", B .. side .. "_Foot", want, f + r * (s * (0.3 - 0.5 * st.hard)), 0.996)
			m = BoneAt(ent, B .. side .. "_Foot")
			if m then
				m:SetAngles(ang)
				m:SetScale(scale)
				hg.bone_apply_matrix(ent, b, m)
			end
		end
	end

	-- your own eyes are in that head
	if own then
		local hm = BoneAt(ent, B .. "Neck1")
		if hm then
			local a = math.rad(clamp(60 * fold + lf * 0.7, -20, 85))
			hg.dipEye = hm:GetTranslation() + f * (7.5 * cos(a) + 5 * sin(a)) + UP * (5.5 * cos(a) - 7 * sin(a))
			hg.dipHow, hg.dipViewAt = clamp(fold * 1.7 + st.hard * 0.5, 0, 1) * Lerp(st.bare, 0.3, 0.95), FrameNumber()
		end
	end
end

---------------------------------------------------------------------------
-- arms
---------------------------------------------------------------------------
local LOOSE = { -13, -21, -15, w = 1 }
local OPENED = { -5, -8, -6, w = 1 }

-- where the wrist of somebody who is led is held
local function Grip(ent, side, by)
	local up = BoneAt(ent, B .. side .. "_UpperArm")
	if not up then return end
	local from = up:GetTranslation()
	local to = by:GetPos() + UP * (by:Crouching() and 34 or 53)
	local d = to - from
	local l = d:Length()
	if l < 1 then return end
	d:Mul(1 / l)
	return from + d * min(l * 0.56, 21) + UP * 2.5, from, d
end

local function LedSide(ply) return ply:GetNWInt("hgLeadArm", 0) == 1 and "L" or "R" end

function hg.OverdoseArms(ent, ply, wep)
	local st = ply.hgODPose
	if not st or ent ~= ply or st.on < 0.02 or not hg.LimpKit or EyePos():DistToSqr(ply:GetPos()) > FAR then return end
	local L, H = hg.LimpKit, hg.FracHands
	if not H then return end
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local ledSide = LedSide(ply)
	local k = st.k
	-- somebody busy with their hands gets on with it as well as they can
	local busy = ply.hgDress or ply.hgCraft or ply.hgPull or ply.hgGesture or ply.hgPuke or ply.fracItem or ply.hgTooth or ply:GetNetVar("handcuffed", false) or IsValid(ply:GetNetVar("carryent"))
	local loose = st.bare * (busy and 0 or 1)
	st.loose = Near(st.loose or loose, loose, 5, st.dt)
	local w = st.loose * st.on * Smooth(k * 3.2) * (1 - 0.6 * st.low)
	for _, side in ipairs({ "R", "L" }) do
		local s = side == "R" and 1 or -1
		local held = side == ledSide and st.led or 0
		local sm = BoneAt(ent, B .. side .. "_UpperArm")
		local hm = BoneAt(ent, B .. side .. "_Hand")
		if sm and hm and w > 0.01 and held < 0.99 and not hg.ArmLimp(ply, side) then
			local shoulder = sm:GetTranslation()
			local hang = L.Hang(ply, side, shoulder, hm:GetTranslation(), "hgODArm")
			local p, ang = L.HandOf(ply, hang, side, shoulder)
			-- out for the balance
			local fly = Smooth(st.hard * 1.25)
			if fly > 0.01 then
				local t = CurTime() * 5.2 + st.seed + (side == "R" and 0 or 2.4)
				local out = shoulder + r * (s * (15 + 2 * sin(t))) + f * (5 + 5 * cos(t)) + UP * (-4 + 7 * sin(t * 0.8) - s * st.lean:Dot(r) * 0.35)
				p, ang = LerpVector(fly, p, out), LerpAngle(fly, ang, H.PalmAngle(r * s + f * 0.4 + UP * 0.15, -UP + f * 0.3))
			end
			L.PutArm(ent, side, p, ang, f * -0.8 + r * (s * 0.6) - UP * (0.6 * fly), w * (1 - held))
			H.Curl(ent, side, fly > 0.5 and OPENED or LOOSE)
		end
		if held > 0.01 and IsValid(st.by) then
			local g, from, d = Grip(ent, side, st.by)
			if g then
				-- the hand itself has no strength: it droops out of the grip
				local ang = H.PalmAngle(d * 0.75 - UP * 0.7, -UP * 0.6 - d * 0.5 + r * (s * -0.3))
				L.PutArm(ent, side, g, ang, -UP + r * (s * 0.55), Smooth(held))
				H.Curl(ent, side, LOOSE)
			end
		end
	end
	if w < 0.01 then ply.hgODArm = nil end
end

-- the one who leads: both hands round that arm, one at the wrist, the other below the elbow
function hg.LeadHands(ply, ent, wpn)
	if ent ~= ply then return end
	local who = ply:GetNWEntity("hgLeads")
	local st = ply.hgLeadPose
	if not IsValid(who) and not st then return end
	if not st then st = { w = 0, at = CurTime() } ply.hgLeadPose = st end
	if IsValid(who) then st.who = who end
	local now = CurTime()
	st.w = math.Approach(st.w, IsValid(who) and 1 or 0, clamp(now - st.at, 0, 0.1) / 0.24)
	st.at = now
	-- (zero on the very first frame is not the end of it)
	if not IsValid(st.who) or st.w <= 0 and not IsValid(who) then ply.hgLeadPose = nil return end
	local H = hg.FracHands
	local fr = H and H.Frame(ply)
	if not fr then return end
	local side = LedSide(st.who)
	local fm, hm = BoneAt(st.who, B .. side .. "_Forearm"), BoneAt(st.who, B .. side .. "_Hand")
	if not fm or not hm then return end
	local elbow, wrist = fm:GetTranslation(), hm:GetTranslation()
	local arm = (wrist - elbow):GetNormalized()
	local w = Smooth(st.w)
	-- behind their back only the nearer hand gets there
	local at = (wrist - fr.mid):GetNormalized()
	local turned = at:Dot(fr.fwd)
	local near = at:Dot(fr.right) > 0 and "R" or "L"
	for _, mine in ipairs({ "R", "L" }) do
		local s = mine == "R" and 1 or -1
		local can = mine == "R" and hg.CanUseRightHand(ply) or mine == "L" and hg.CanUseLeftHand(ply)
		if can and (turned > -0.15 or mine == near) then
			-- the right one goes nearer to the hand
			local on = LerpVector(mine == "R" and 0.86 or 0.42, elbow, wrist)
			-- from its own side and a little from above, the fingers over the top
			local n = -fr.right * (s * 0.75) - fr.up * 0.55
			n = n - arm * n:Dot(arm)
			n:Normalize()
			local over = -fr.right * (s * 0.35) + fr.up * 0.2 + fr.fwd * 0.9
			over = over - arm * over:Dot(arm) - n * over:Dot(n)
			if over:LengthSqr() < 0.01 then over = arm:Cross(n) end
			over:Normalize()
			if over:Dot(fr.fwd) < 0 and turned > 0 then over = -over end
			local ang = H.PalmAngle(over, n)
			local pos = H.Reach(fr, mine, H.WristFor(on - n * 1.9 - over * 1.4, ang), 22)
			if mine == "R" then ply.lerp_rh = 1 else ply.lerp_lh = 1 end
			local pole = H.ElbowFor(fr, mine, pos, ang)
			ang = H.Bend((pos - H.Elbow(ply, fr[mine], pole, pos)):GetNormalized(), ang, 58, 38)
			H.Pole(ply, mine, pole, w)
			H.Place(ply, wpn, mine, pos, ang, w)
			H.Fingers(ply, mine, { -34, -52, -36, w = w, tuck = 0.7 })
		end
	end
end

---------------------------------------------------------------------------
-- the view: it swims, rolls over with the body and drops when they nod off
---------------------------------------------------------------------------
hook.Add("PostHGCalcView", "hg_overdose", function(ply, view)
	if ply ~= LocalPlayer() or not view or not view.angles then return end
	local st = ply.hgODPose
	local k = O.SelfK or 0
	if k < 0.01 and not st then return end
	if not (hg.ThroughOwnEyes and hg.ThroughOwnEyes()) then return end
	local now = CurTime()
	local a = view.angles
	local p, y, r = 0, 0, 0
	if st and st.on > 0.01 then
		local yaw = Angle(0, a.y, 0)
		local w = st.on
		r = st.lean:Dot(yaw:Right()) * 0.75 * w + 5 * k * sin(now * 0.6 + st.seed) * w
		p = st.lean:Dot(yaw:Forward()) * 0.4 * w + 1.8 * st.dip * k + (24 * st.fold * (0.3 + 0.7 * st.nod) * Lerp(st.bare or 1, 0.35, 1) - 6 * st.caught * st.fold) * w
	end
	-- it is never quite where they left it
	p = p + k * (1.7 * sin(now * 0.77) + 0.8 * sin(now * 1.9 + 1))
	y = y + k * (2.3 * sin(now * 0.61 + 2) + 0.9 * sin(now * 1.53))
	view.angles = Angle(clamp(a.p + min(p, max(80 - a.p, 0)), -89, 89), a.y + y, a.r + r)
	if view.fov then
		-- the walls come closer and go away again with every breath
		view.fov = view.fov * (1 - 0.13 * k + 0.055 * k * sin(now * 0.95) - 0.05 * k * sin(now * 0.95) * (st and st.nod or 0))
	end
end)

---------------------------------------------------------------------------
-- spit that hangs from the mouth, foam once it is bad. Everybody sees that
---------------------------------------------------------------------------
-- (vgui/white is seen through everything)
local WHITE = CreateMaterial("hg_od_thread", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1 })
-- (the foam: sh_foam.lua)
hook.Add("PostDrawTranslucentRenderables", "hg_overdose", function(depth, sky)
	if depth or sky then return end
	local eye = EyePos()
	for _, ply in player.Iterator() do
		local k = ply:GetNWFloat("hgOD", 0)
		if k < 0.3 or not ply:Alive() or ply:IsDormant() then continue end
		if ply == LocalPlayer() and hg.InOwnEyes and hg.InOwnEyes(ply) then continue end
		local rag = ply:GetNWEntity("FakeRagdoll")
		local ent = IsValid(rag) and rag or ply
		if ent:GetPos():DistToSqr(eye) > 420 * 420 then continue end
		local m = BoneAt(ent, B .. "Head1")
		if not m then continue end
		local a = m:GetAngles()
		-- (head: up is forward, the face looks to the right of it)
		local mouth = m:GetTranslation() + a:Right() * 5.7 + a:Forward() * 0.7
		local lit = render.ComputeLighting(mouth, UP) + render.ComputeDynamicLighting(mouth, UP)
		local b = clamp((lit.x + lit.y + lit.z) / 3 * 1.6, 0.1, 1)
		local now = CurTime()
		-- a thread of it, longer and longer, then it breaks
		if a:Right().z < 0.35 then
			local T = 5.5
			local x = now / T + ply:EntIndex() * 0.37
			local u = x - math.floor(x)
			local long = 9 * Smooth(u / 0.75) * clamp((k - 0.25) * 2.4, 0.3, 1)
			local side = a:Up() * (Hash(ply, math.floor(x)) < 0.5 and 0.7 or -0.7)
			local from = mouth + side - a:Forward() * 0.75 - a:Right() * 0.15
			local breaks = clamp((u - 0.8) / 0.2, 0, 1)
			local sway = Vector(sin(now * 1.9), cos(now * 1.6), 0) * (0.07 * long)
			render.SetMaterial(WHITE)
			local c = Color(222 * b, 228 * b, 226 * b, 130 * (1 - breaks))
			local top = from - UP * (long * breaks)
			render.StartBeam(3)
			render.AddBeam(top, 0.16, 0, c)
			render.AddBeam(from - UP * (long * 0.55) + sway * 0.4, 0.09, 0.5, c)
			render.AddBeam(from - UP * (long + 22 * breaks * breaks) + sway, 0.2, 1, c)
			render.EndBeam()
			if long > 2 then render.DrawSphere(from - UP * (long + 22 * breaks * breaks) + sway, 0.17, 6, 6, c) end
		end
	end
end)

---------------------------------------------------------------------------
-- what you see in other people when it is you (nobody else does)
---------------------------------------------------------------------------
local HOLE, PIN = Material("fractured/od/soft"), Material("fractured/od/soft_add")
O.Sight = 0 -- how strong, cl_overdose_screen.lua
local warp = setmetatable({}, { __mode = "k" })

local function Warp(ent)
	local w = warp[ent]
	local now = CurTime()
	if not w then w = { look = 0, at = now, seed = ent:EntIndex() * 1.37, kind = 1, swap = now } warp[ent] = w end
	if w.frame ~= FrameNumber() then
		w.frame = FrameNumber()
		local dt = clamp(now - w.at, 0, 0.1)
		w.at = now
		-- the longer you look at them the worse it gets
		local d = ent:EyePos() - EyePos()
		local l = d:Length()
		local facing = l > 1 and EyeAngles():Forward():Dot(d) / l or 1
		w.look = math.Approach(w.look, facing > 0.94 and l < 700 and 1 or 0, dt / (facing > 0.94 and 1.7 or 2.6))
		if now > w.swap then w.swap, w.kind = now + math.Rand(2.5, 6), math.random(4) end
		for i = 1, 4 do w[i] = Near(w[i] or 0, w.kind == i and 1 or 0, 2.2, dt) end
	end
	return w
end

function hg.OverdoseWarp(ent, ply)
	local s = O.Sight
	if s < 0.02 or ply == LocalPlayer() or hg.InShadowPass then return end
	if ent:GetPos():DistToSqr(EyePos()) > 900 * 900 or hg.HeadGone and hg.HeadGone(ent, ply) then return end
	local T = hg.PoseTools
	local m, b = BoneAt(ent, B .. "Head1")
	if not m or not T then return end
	local w = Warp(ent)
	local x = s * (0.3 + 0.7 * Smooth(w.look))
	local now, q = CurTime(), w.seed
	-- the neck is too long, and the face comes round to you wherever they are looking
	local head = m:GetTranslation()
	local a = m:GetAngles()
	local to = EyePos() - head
	to.z = 0
	local face = Vector(a:Right().x, a:Right().y, 0)
	if to:LengthSqr() > 1 and face:LengthSqr() > 0.01 then
		local by = math.AngleDifference(to:Angle().y, face:Angle().y)
		by = clamp(by, -150, 150) * Smooth(w.look * 1.2) * s * (0.25 + 0.75 * w[1])
		local up = a:Forward()
		T.TurnBone(ent, B .. "Head1", head, a:Up(), 0, by, up * (x * (1.4 + 4.2 * w[2] + 0.8 * sin(now * 1.3 + q))), false, a:Right(), x * (26 * sin(now * 0.8 + q) * (0.4 + w[3]) + 5 * sin(now * 3.1 + q)))
	end
	-- and not the shape it should be
	m = BoneAt(ent, B .. "Head1")
	if not m then return end
	local t = now * 1.7 + q
	m:SetScale(Vector(1 + x * (0.16 * sin(t) + 0.42 * w[2] + 0.1), 1 + x * (0.13 * sin(t * 1.3 + 1) + 0.12 * w[4]), 1 + x * (0.17 * sin(t * 0.8 + 2) + 0.34 * w[4] - 0.18 * w[2])))
	hg.bone_apply_matrix(ent, b, m)
	w.drawn = FrameNumber()
	w.x = x
	w.ent = ent
end

-- no eyes, only holes with a point of light in them; a mouth that is too wide
hook.Add("PostDrawTranslucentRenderables", "hg_overdose_holes", function(depth, sky)
	if depth or sky or O.Sight < 0.05 or HOLE:IsError() then return end
	local n = FrameNumber()
	for ent, w in pairs(warp) do
		if not IsValid(ent) or w.drawn ~= n or (w.x or 0) < 0.12 then continue end
		local m = BoneAt(ent, B .. "Head1")
		if not m then continue end
		local a, sc, at = m:GetAngles(), m:GetScale(), m:GetTranslation()
		local front, up, right = a:Right(), a:Forward(), a:Up()
		if front:Dot((EyePos() - at):GetNormalized()) < 0.15 then continue end
		local x = w.x
		local flick = 0.85 + 0.15 * sin(CurTime() * 23 + w.seed)
		local alpha = 255 * clamp((x - 0.1) * 1.7, 0, 1) * clamp(0.35 + w[3] + w[1] + 0.5 * w[2], 0, 1)
		render.SetMaterial(HOLE)
		for s = -1, 1, 2 do
			local p = at + front * (5.1 * sc.y) + up * (3.75 * sc.x) + right * (1.32 * s * sc.z)
			local big = (1.7 + 1.5 * x) * (1 + 0.2 * sin(CurTime() * 2.1 + s + w.seed))
			render.DrawSprite(p, big, big * (1.05 + 0.5 * w[2]), Color(0, 0, 0, alpha))
			render.DrawSprite(p - up * (1.1 * x), big * 0.55, big * 1.5, Color(0, 0, 0, alpha * 0.55))
		end
		local mouth = at + front * (5.6 * sc.y) + up * (0.35 * sc.x)
		render.DrawSprite(mouth, (2 + 3.4 * w[4] + 1.2 * w[1]) * x + 0.6, (0.8 + 3.6 * w[2] + 1.2 * w[1]) * x + 0.3, Color(6, 0, 0, alpha * 0.9))
		render.SetMaterial(PIN)
		for s = -1, 1, 2 do
			local p = at + front * (5.5 * sc.y) + up * (3.75 * sc.x) + right * (1.32 * s * sc.z)
			render.DrawSprite(p, 0.5 * flick, 0.5 * flick, Color(255, 240, 225, alpha * 0.8 * flick))
		end
	end
end)