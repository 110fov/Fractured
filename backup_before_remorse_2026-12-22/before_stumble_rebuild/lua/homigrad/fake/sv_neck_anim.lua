-- What a body does on the floor with its throat open. Blood, sounds, screen and
-- the standing part are in autorun/sh_neck_slash.lua; this only moves the ragdoll.
--
-- Every part is steered towards a pose, and the poses are blended: nothing here
-- shoves the body with random forces. The old version did, and it gave the
-- turning force in world directions to a function that takes them along the
-- part's own axes, so every "turn" was really a spin around a random axis.
--
--   acts     what the body is busy with (ACTS), picked by how much it hurts
--   roll     one slow turn at a time, always to the other side than the last
--   legs     where each foot should be, seen from the hip (LEG); the knee follows
--   arms     where each hand should be; the elbow follows
--   twitch   short jerks on top, tense = shaking, breath = chest and head
--
-- Bone axes are the same on every ValveBiped model:
--   pelvis X left, Y up, Z front   spine X up, Y front, Z left
--   head X up, Z right             limbs X along the bone, Z the hinge

hg.NeckAnim = hg.NeckAnim or {}
local NA = hg.NeckAnim

local WUP = Vector(0, 0, 1)
local rand, sin, cos, clamp, exp, pi = math.Rand, math.sin, math.cos, math.Clamp, math.exp, math.pi

local function Smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
-- starts and stops without any jerk
local function Smoother(x)
	x = clamp(x, 0, 1)
	return x * x * x * (x * (x * 6 - 15) + 10)
end
local function Near(dt, rate) return 1 - exp(-dt * rate) end
local function Flat(v, axis) return v - axis * v:Dot(axis) end

---------------------------------------------------------------------------
-- steering
---------------------------------------------------------------------------
local ZERO, delta = Vector(0, 0, 0), Matrix()

-- turn a part towards an angle: gain = how eager, top = degrees a second,
-- k = how much of its own motion is overruled this tick
local function AngTo(part, ang, gain, top, k)
	if not part or part.limp or k <= 0.001 then return end
	local p = part.phys
	local _, d = WorldToLocal(ZERO, ang, ZERO, p:GetAngles())
	delta:Identity()
	delta:SetAngles(d)
	local turn = math.acos(clamp((delta:GetField(1, 1) + delta:GetField(2, 2) + delta:GetField(3, 3) - 1) / 2, -1, 1))
	local want = Vector(0, 0, 0)
	if turn > 0.004 then
		local axis = Vector(delta:GetField(3, 2) - delta:GetField(2, 3), delta:GetField(1, 3) - delta:GetField(3, 1),
			delta:GetField(2, 1) - delta:GetField(1, 2))
		if axis:LengthSqr() > 1e-8 then
			axis:Normalize()
			want = axis * math.min(math.deg(turn) * gain, top)
		end
	end
	p:Wake()
	p:AddAngleVelocity((want - p:GetAngleVelocity()) * math.min(k, 1))
end

local function PosTo(part, target, base, gain, top, k)
	if not part or part.limp or k <= 0.001 then return end
	local p = part.phys
	local want = (target - p:GetPos()) * gain
	if want:LengthSqr() > top * top then
		want:Normalize()
		want:Mul(top)
	end
	p:Wake()
	p:AddVelocity((base + want - p:GetVelocity()) * math.min(k, 1))
end

---------------------------------------------------------------------------
-- setup
---------------------------------------------------------------------------
local NAMES = {
	pelvis = "Pelvis", spine = "Spine2", head = "Head1",
	upR = "R_UpperArm", upL = "L_UpperArm", foR = "R_Forearm", foL = "L_Forearm", haR = "R_Hand", haL = "L_Hand",
	thR = "R_Thigh", thL = "L_Thigh", caR = "R_Calf", caL = "L_Calf", ftR = "R_Foot", ftL = "L_Foot",
}

local function Length(a, b, low, high, default)
	if not a or not b then return default end
	return clamp(a.phys:GetPos():Distance(b.phys:GetPos()), low, high)
end

function NA.Setup(st, ply, rag)
	local parts = {}
	for key, name in pairs(NAMES) do
		local bone = rag:LookupBone("ValveBiped.Bip01_" .. name)
		local id = bone and rag:TranslateBoneToPhysBone(bone)
		if id and id >= 0 and rag:TranslatePhysBoneToBone(id) == bone then
			local phys = rag:GetPhysicsObjectNum(id)
			if IsValid(phys) then parts[key] = { phys = phys, id = id } end
		end
	end

	local old = st.anim
	st.anim = {
		rag = rag, parts = parts, nextLimp = 0,
		thigh = Length(parts.thR, parts.caR, 14, 22, 17.8), calf = Length(parts.caR, parts.ftR, 13, 21, 16.6),
		upper = Length(parts.upR, parts.foR, 8, 15, 11.5), fore = Length(parts.foR, parts.haR, 8, 15, 11.5),
		-- a new ragdoll goes on with what the old one was doing
		phase = old and old.phase or rand(0, 6.28), breath = old and old.breath or 0,
		legW = {}, arch = 0, curl = 0, tense = 0, rate = 0,
		arm = { R = { neck = 1, swim = 0, reach = 0, floor = 0 }, L = { neck = 1, swim = 0, reach = 0, floor = 0 } },
		twitch = {}, nextTwitch = 0, side = old and old.side or (math.random(2) == 1 and 1 or -1),
		wind = 0, nextWind = CurTime() + rand(5, 9), seed = rand(0, 100),
	}
	if parts.pelvis and parts.spine and parts.head then return true end
	st.anim = nil
	return false
end

-- directions from the parts themselves
local function SpineFrame(part)
	local a = part.phys:GetAngles()
	return a:Forward(), -a:Right(), a:Up() -- up, front, left
end
local function PelvisFrame(part)
	local a = part.phys:GetAngles()
	return -a:Right(), a:Up(), a:Forward()
end

---------------------------------------------------------------------------
-- acts
---------------------------------------------------------------------------
-- pain: from, to    weight    len: seconds    roll: back / side / over / front
-- legs: blend of LEG    rate: kicks a second    arms: neck unless it says otherwise
local ACTS = {
	-- on the side around the wound, knees creeping up
	clutch  = { 0, 0.8, weight = 3, len = { 2.4, 4.2 }, roll = "side", legs = { draw = 1 }, curl = 0.7, arch = 0, rate = 0.45 },
	-- on the back, heels dragging along the floor
	drag    = { 0, 0.65, weight = 3, len = { 2.2, 4 }, roll = "back", legs = { stomp = 0.6, draw = 0.4 }, curl = 0.25, arch = 0, rate = 0.5 },
	-- over from one side to the other and back
	roll    = { 0.12, 1, weight = 4, len = { 4, 6.5 }, roll = "over", legs = { draw = 0.6, stomp = 0.4 }, curl = 0.35, arch = 0, rate = 0.7 },
	-- riding a bike that isn't there
	pedal   = { 0.42, 1, weight = 4, len = { 2.6, 4.4 }, roll = "back", legs = { pedal = 1 }, curl = 0.2, arch = 0, rate = 1.5 },
	-- heels hammering the floor
	stomp   = { 0.32, 1, weight = 5, len = { 2.4, 4.2 }, roll = "back", legs = { stomp = 1 }, curl = 0, arch = 0.3, rate = 1.35 },
	-- one leg pulled in and shot out, again and again
	kick    = { 0.3, 0.95, weight = 3, len = { 1.8, 3 }, roll = "side", legs = { kick = 1 }, curl = 0.3, arch = 0, rate = 1.1 },
	-- up on heels and shoulders, head thrown back
	arch    = { 0.55, 1, weight = 2, len = { 1.2, 2 }, roll = "back", legs = { dig = 1 }, curl = 0, arch = 1, rate = 0.6, tense = 0.35 },
	-- too much of it: swimming on dry land
	swim    = { 0.82, 1, weight = 5, len = { 2.8, 4.6 }, roll = "front", legs = { scissor = 1 }, curl = 0, arch = 0.45, rate = 1.6, swim = true },
	-- everything locks and shakes
	spasm   = { 0.6, 1, weight = 3, len = { 0.6, 1.3 }, roll = "stay", legs = { stiff = 1 }, curl = 0.1, arch = 0.5, rate = 1, tense = 1 },
	-- the hit itself (bullets)
	brace   = { 9, 9, weight = 0, len = { 0.5, 0.9 }, roll = "stay", legs = { stiff = 1 }, curl = 0, arch = 0.65, rate = 1, tense = 1 },
}

local function Pick(A, pain, energy)
	local tired = energy < 0.3
	local total, list = 0, {}
	for name, a in pairs(ACTS) do
		if name ~= A.act and pain >= a[1] and pain <= a[2] then
			local w = a.weight
			if tired and (a.rate > 1.2 or a.tense) then w = w * 0.2 end
			total = total + w
			list[#list + 1] = { name, w }
		end
	end
	local at = rand(0, total)
	for _, v in ipairs(list) do
		at = at - v[2]
		if at <= 0 then return v[1] end
	end
	return "clutch"
end

local ROLL_TO = { back = { 8, 32 }, side = { 62, 84 }, over = { 60, 86 }, front = { 138, 162 } }

local function StartRoll(A, now, to, speed)
	-- the short way round
	to = A.roll + math.NormalizeAngle(to - A.roll)
	A.rollFrom, A.rollTo, A.rollAt = A.roll, to, now
	A.rollLen = math.max(math.abs(to - A.roll) / speed, 0.8)
end

local function NextRoll(A, now, kind, pain, energy)
	local r = ROLL_TO[kind]
	if not r then return end
	A.side = -A.side -- never the same way twice
	StartRoll(A, now, A.side * rand(r[1], r[2]), (42 + 48 * pain) * (0.55 + 0.45 * energy))
	A.rollNext = now + A.rollLen + rand(0.5, 1.4) + (1 - pain) * rand(0.4, 1.4)
end

local function StartAct(A, now, name, pain, energy)
	local a = ACTS[name]
	A.act, A.def = name, a
	A.actUntil = now + rand(a.len[1], a.len[2]) * (1.35 - 0.35 * energy)
	A.kickLeg = math.random(2)
	NextRoll(A, now, a.roll, pain, energy)
end

---------------------------------------------------------------------------
-- legs: a foot, seen from the hip, in leg lengths: down along the body, out to
-- the front. fz = how much the belly faces the ceiling (1 on the back).
---------------------------------------------------------------------------
local LEG = {}

function LEG.pedal(a) return 0.60 + 0.27 * cos(a), 0.36 + 0.25 * sin(a) end

-- the push goes along the floor, the way back is lifted off it
function LEG.stomp(a, fz)
	local p = (a / (2 * pi)) % 1
	local floor = -0.13 * fz
	if p < 0.38 then return Lerp(Smooth(p / 0.38), 0.40, 0.98), floor end
	local u = Smooth((p - 0.38) / 0.62)
	return Lerp(u, 0.98, 0.40), floor + 0.24 * sin(u * pi)
end

function LEG.draw(a) return 0.50 + 0.11 * sin(a * 0.5), 0.32 + 0.07 * cos(a * 0.5) end

function LEG.dig(a, fz) return 0.56 + 0.04 * sin(a), -0.13 * fz end

function LEG.scissor(a) return 0.88 + 0.05 * cos(a * 2), 0.31 * sin(a) end

function LEG.stiff() return 0.98, 0.03 end

function LEG.kick(a, fz, mine)
	if not mine then return LEG.stomp(a * 0.5, fz) end
	local p = (a / (2 * pi)) % 1
	if p < 0.5 then
		local u = Smooth(p / 0.5)
		return Lerp(u, 0.9, 0.34), Lerp(u, 0.1, 0.34)
	end
	local u = Smooth((p - 0.5) / 0.16)
	return Lerp(u, 0.34, 0.98), Lerp(u, 0.34, 0.12)
end

-- knees giving way under a body that is still upright
function LEG.buckle(_, _, _, A) return Lerp(A.buckle or 0, 0.97, 0.5), Lerp(A.buckle or 0, 0.05, 0.12) end

local function DriveLeg(A, key, phase, fz, up, front, left, base, k, jerk)
	local P = A.parts
	local thigh, calf, foot = P["th" .. key], P["ca" .. key], P["ft" .. key]
	if not thigh or not calf then return end
	local side = key == "L" and 1 or -1

	local s, h, total = 0, 0, 0
	for name, w in pairs(A.legW) do
		if w > 0.01 then
			local a, b = LEG[name](phase, fz, (key == "L") == (A.kickLeg == 1), A)
			s, h, total = s + a * w, h + b * w, total + w
		end
	end
	if total < 0.05 then return end
	local len = A.thigh + A.calf
	s, h = (s / total + jerk) * len, h / total * len

	local target = up * -s + front * h + left * (side * len * (0.07 + 0.05 * (1 - k)))
	local dist = target:Length()
	if dist < 1 then return end
	local dir = target / dist
	dist = clamp(dist, len * 0.32, len * 0.985)
	local bend = Flat(front, dir)
	if bend:LengthSqr() < 0.01 then bend = Flat(up, dir) end
	bend:Normalize()

	local c = clamp((A.thigh ^ 2 + dist ^ 2 - A.calf ^ 2) / (2 * A.thigh * dist), -1, 1)
	local upper = dir * c + bend * math.sqrt(1 - c * c)
	local lower = (dir * dist - upper * A.thigh):GetNormalized()

	local hinge = Flat(left, upper)
	hinge:Normalize()
	local shake = A.tense * 3.5 * sin(A.shake * 1.13 + side)
	local top = 150 + 420 * k
	local ka = 0.2 + 0.6 * k
	local ang = upper:AngleEx(hinge)
	if shake ~= 0 then ang:RotateAroundAxis(hinge, shake) end
	AngTo(thigh, ang, 9, top, ka)
	hinge = Flat(left, lower)
	hinge:Normalize()
	AngTo(calf, lower:AngleEx(hinge), 10, top * 1.15, ka)

	if foot then
		-- toes point when the leg is out, and pull up when it is in
		local ext = clamp((dist / len - 0.45) / 0.5, 0, 1)
		local toe = (lower * Lerp(ext, 0.25, 0.8) + Flat(front, lower):GetNormalized()):GetNormalized()
		hinge = Flat(left, toe)
		hinge:Normalize()
		AngTo(foot, toe:AngleEx(hinge), 9, 320, 0.4)
		PosTo(foot, thigh.phys:GetPos() + dir * dist, base, 8, 50 + 210 * k, 0.15 + 0.35 * k)
	end
end

---------------------------------------------------------------------------
-- arms
---------------------------------------------------------------------------
-- hand: where the wrist goes. grip: 0..1, how much the palm is on the throat
local function DriveArm(A, key, target, pole, base, k, neck, grip, fast)
	local P = A.parts
	local upper, fore, hand = P["up" .. key], P["fo" .. key], P["ha" .. key]
	if not upper or not fore or k <= 0.01 then return end

	local shoulder = upper.phys:GetPos()
	local dir = target - shoulder
	local dist = dir:Length()
	if dist < 1 then return end
	dir:Div(dist)
	local len = A.upper + A.fore
	dist = clamp(dist, len * 0.3, len * 0.985)
	local out = Flat(pole, dir)
	if out:LengthSqr() < 0.01 then out = Flat(WUP, dir) end
	out:Normalize()

	local c = clamp((A.upper ^ 2 + dist ^ 2 - A.fore ^ 2) / (2 * A.upper * dist), -1, 1)
	local a = dir * c + out * math.sqrt(1 - c * c)
	local b = (dir * dist - a * A.upper):GetNormalized()
	local hinge = b:Cross(a)
	if hinge:LengthSqr() < 0.002 then hinge = dir:Cross(out) end
	hinge:Normalize()

	local top = (fast and 460 or 320) * (0.45 + 0.55 * k)
	AngTo(upper, a:AngleEx(hinge), 9, top, 0.2 + 0.45 * k)
	AngTo(fore, b:AngleEx(hinge), 10, top, 0.2 + 0.45 * k)
	if not hand then return end

	local at = shoulder + dir * dist
	PosTo(hand, at, base, fast and 11 or 13, (fast and 260 or 230) * (0.4 + 0.6 * k), 0.2 + 0.5 * k)
	if grip > 0.3 and neck then
		-- palm on the throat, fingers round the far side of it
		local palm = neck - hand.phys:GetPos()
		if palm:LengthSqr() > 1 then
			palm:Normalize()
			local s = key == "R" and 1 or -1
			local fingers = Flat(A.left * s + A.up * 0.4, palm)
			if fingers:LengthSqr() > 0.01 then
				fingers:Normalize()
				AngTo(hand, fingers:AngleEx(fingers:Cross(-palm)), 10, 380, 0.45 * grip)
			end
		end
	end
end

---------------------------------------------------------------------------
-- twitches
---------------------------------------------------------------------------
local WHERE = { "R", "L", "R", "L", "head", "torso", "haR", "haL" }
local function Twitch(A, now, name)
	local t = A.twitch[name]
	if not t then return 0 end
	local x = now - t.at
	if x > 0.7 then A.twitch[name] = nil return 0 end
	return t.k * (x < 0.05 and x / 0.05 or exp(-(x - 0.05) * 9))
end
local function NewTwitch(A, now, k)
	A.twitch[WHERE[math.random(#WHERE)]] = { at = now, k = k * rand(0.5, 1) * (math.random(2) == 1 and 1 or -1) }
end

-- what the fingers do is drawn by the clients (cl_neck_anim.lua)
local LOOSE, NECK, GRASP, FIST, SPLAY, LIMP = 0, 1, 2, 3, 4, 5
local function Fingers(ply, right, left, pain)
	local v = right * 8 + left
	if ply.hgNeckFingers ~= v then
		ply.hgNeckFingers = v
		ply:SetNWInt("ZC_NeckHands", v)
	end
	pain = math.Round(pain, 1)
	if ply.hgNeckPain ~= pain then
		ply.hgNeckPain = pain
		ply:SetNWFloat("ZC_NeckPain", pain)
	end
end
NA.Fingers = Fingers

-- the victim of a smaller cut keeps some say over their own body
function NA.HasControl(ply, st)
	if not st or not st.fallen or not st.profile or st.out or st.otrubSince then return false end
	if st.profile.name ~= "small" or (st.pain or 0) > 0.72 then return false end
	return st.floorTime ~= nil and CurTime() > st.floorTime + 1
end

-- pain and what is left in the body
local function State(st, org, now)
	local pain = clamp(st.pain or 0.5, 0, 1) * (1 - 0.5 * clamp(org.analgesia or 0, 0, 1))
	local blood = clamp(((org.blood or 5000) - 2400) / 2400, 0, 1)
	local since = now - (st.floorTime or st.fallTime or now)
	local last = st.profile.name == "small" and 24 or 17
	return pain, blood, since, clamp((0.3 + 0.7 * blood) * (1 - 0.72 * Smooth(since / last)), 0.1, 1)
end

---------------------------------------------------------------------------
-- awake: falling and on the floor
---------------------------------------------------------------------------
function NA.Awake(ply, st, rag, now, dt)
	local A, org = st.anim, ply.organism
	if not A or A.rag ~= rag or not A.parts.spine then return end
	local P = A.parts
	for _, part in pairs(P) do if not IsValid(part.phys) then return end end
	if now >= A.nextLimp then
		A.nextLimp = now + 0.4
		for _, part in pairs(P) do part.limp = hg.IsFloppyPhys and hg.IsFloppyPhys(rag, part.id, true) or false end
	end

	local pain, blood, since, energy = State(st, org, now)
	-- a second wind now and then, before it runs down again
	if now >= A.nextWind then
		A.wind, A.nextWind = 0.4 * blood, now + rand(5, 9)
	end
	A.wind = math.max(A.wind - dt * 0.22, 0)
	energy = math.min(energy + A.wind, 1)

	local up, front, left = SpineFrame(P.spine)
	A.up, A.front, A.left = up, front, left
	local pup, pfront, pleft = PelvisFrame(P.pelvis)
	local base = P.pelvis.phys:GetVelocity()
	if base:LengthSqr() > 160 * 160 then base = base:GetNormalized() * 160 end
	base.z = math.min(base.z, 40)

	A.shake = (A.shake or 0) + dt * 62
	A.breath = A.breath + dt * (0.55 + 0.5 * pain) * (0.6 + 0.4 * energy) * pi * 2
	local breath = sin(A.breath) + 0.35 * sin(A.breath * 2.3 + A.seed)

	local axis = P.spine.phys:GetPos() - P.pelvis.phys:GetPos()
	if axis:LengthSqr() < 1 then axis = Vector(up) end
	axis:Normalize()
	local upright = math.abs(axis.z)
	local falling = not st.air and not st.floorTime and now - st.fallTime < 1.8

	------------------------------------------------------------- what to do
	if falling or st.air then
		if A.act ~= "fall" then
			A.act, A.def = "fall", nil
			A.legW = st.air and { pedal = 1 } or { buckle = 1 }
		end
		if st.air then A.legW = { pedal = 1 } end
		A.roll = nil
	else
		-- how the body lies right now, measured around its own length
		local flat = Vector(axis.x, axis.y, axis.z * 0.25)
		flat:Normalize()
		local front0 = Flat(WUP, flat)
		if front0:LengthSqr() < 0.02 then front0 = Flat(front, flat) end
		front0:Normalize()
		local left0 = flat:Cross(front0)
		local real = math.deg(math.atan2(front:Dot(left0), front:Dot(front0)))
		A.flat, A.front0, A.left0 = flat, front0, left0

		if not A.roll then
			A.roll, A.rollLag, A.rollTo = real, real, real
			A.rollAt, A.rollLen, A.rollFrom = now, 1, real
			A.side = real >= 0 and 1 or -1
			A.act = nil
			local first = st.isBullet and st.profile.caliber ~= "light" and "brace" or Pick(A, pain, energy)
			StartAct(A, now, first, pain, energy)
		end
		if now >= A.actUntil then StartAct(A, now, Pick(A, pain, energy), pain, energy) end
		if A.def.roll ~= "stay" and now >= (A.rollNext or 0) then
			NextRoll(A, now, A.def.roll == "side" and "over" or A.def.roll, pain, energy)
		end
		A.roll = Lerp(Smoother((now - A.rollAt) / A.rollLen), A.rollFrom, A.rollTo)
		-- held back by a wall or someone's foot: wait for the body, don't wind up
		local off = math.NormalizeAngle(A.roll - real)
		if math.abs(off) > 75 then
			A.roll = real + (off > 0 and 75 or -75)
			StartRoll(A, now, A.rollTo, 60)
		end
	end

	------------------------------------------------------------- blend to it
	local def = A.def
	local soft = Near(dt, 3.6)
	if def then
		for name in pairs(LEG) do
			local w = Lerp(soft, A.legW[name] or 0, def.legs[name] or 0)
			A.legW[name] = w > 0.005 and w or nil
		end
	end
	A.arch = Lerp(soft, A.arch, def and def.arch * (0.5 + 0.5 * energy) or 0)
	A.curl = Lerp(soft, A.curl, def and def.curl or (falling and 0.5 or 0.2))
	A.tense = Lerp(Near(dt, 8), A.tense, (def and def.tense or st.isBullet and falling and 1 or 0) * (0.35 + 0.65 * pain) * energy)
	-- the legs run down: slower and slower, never at one steady beat
	local rate = (def and def.rate or (st.air and 2.2 or 1)) * (0.55 + 0.45 * pain) * (0.28 + 0.72 * energy)
		* (1 + 0.16 * sin(now * 1.3 + A.seed) + 0.1 * sin(now * 3.1 + A.seed * 2))
	A.rate = Lerp(Near(dt, 3), A.rate, rate)
	A.phase = A.phase + dt * A.rate * pi * 2

	if now >= A.nextTwitch and not falling then
		A.nextTwitch = now + rand(0.35, 1.5) / (0.35 + 0.9 * pain)
		NewTwitch(A, now, 0.35 + 0.65 * pain)
	end

	-- their own keys, when the cut leaves them any strength
	local torsoK, armR, armL, legMul = 1, 1, 1, 1
	if NA.HasControl(ply, st) then
		local use = ply:KeyDown(IN_USE) or ply:KeyDown(IN_FORWARD) or ply:KeyDown(IN_BACK)
			or ply:KeyDown(IN_MOVELEFT) or ply:KeyDown(IN_MOVERIGHT)
		if use then torsoK, legMul = 0.1, 0.45 end
		if ply:KeyDown(IN_ATTACK2) then armR, torsoK = 0, 0.2 end
		if ply:KeyDown(IN_ATTACK) then armL, torsoK = 0, 0.2 end
	end

	------------------------------------------------------------- torso
	if falling then
		-- the knees go, then the body tips over the way it was walking. Slowed,
		-- not held: it is always on its way down
		local len = st.fallLen or 0.8
		local t = clamp((now - st.fallTime) / len, 0, 1)
		A.buckle = Smooth(t * 1.4)
		if t < 1 and st.wasOnGround then
			local cap = -(Lerp(len, 170, 80) + 340 * t * t)
			local lean = st.stumbleDir or ZERO
			local tip = Smooth((t - 0.35) / 0.5)
			for name, amount in pairs({ pelvis = 0.15, spine = 0.7, head = 1 }) do
				local phys = P[name] and P[name].phys
				if phys then
					local v = phys:GetVelocity()
					if v.z < cap then v.z = Lerp(0.6, v.z, cap) end
					local goal = lean * (85 * tip * amount)
					v.x, v.y = Lerp(Near(dt, 7), v.x, goal.x), Lerp(Near(dt, 7), v.y, goal.y)
					phys:SetVelocity(v)
				end
			end
		end
	elseif not st.air and A.roll then
		local lie = 1 - Smooth((upright - 0.55) / 0.35)
		local k = torsoK * (0.25 + 0.75 * lie) * (0.35 + 0.65 * energy)
		A.rollLag = A.rollLag + math.NormalizeAngle(A.roll - A.rollLag) * Near(dt, 4.5)

		local shake = A.tense * sin(A.shake)
		local jerk = Twitch(A, now, "torso")
		-- shoulders lead, hips follow
		local r = math.rad(A.roll + 7 * jerk + 2.5 * shake)
		local f = A.front0 * cos(r) + A.left0 * sin(r)
		local l = A.flat:Cross(f)
		local bend = math.rad(A.curl * 34 - A.arch * 30 + 3.2 * breath * (0.4 + 0.6 * energy) + 3 * shake)
		local sup = A.flat * cos(bend) + f * sin(bend)
		AngTo(P.spine, sup:AngleEx(l), 5, 120 + 70 * pain, Near(dt, 15) * k)

		r = math.rad(A.rollLag - 4 * jerk)
		f = A.front0 * cos(r) + A.left0 * sin(r)
		l = A.flat:Cross(f)
		bend = math.rad(A.curl * 20 - A.arch * 16)
		local pf = f * cos(bend) + A.flat * sin(bend)
		AngTo(P.pelvis, l:AngleEx(pf), 5, 110 + 60 * pain, Near(dt, 12) * k)

		-- arched up: the hips really leave the floor
		if A.arch > 0.3 and front.z > 0.4 then
			local v = P.pelvis.phys:GetVelocity()
			if v.z < 32 then P.pelvis.phys:AddVelocity(Vector(0, 0, (A.arch - 0.3) * 34 * energy)) end
		end
		-- turning over is fine, sliding across the room is not
		for _, name in ipairs({ "spine", "pelvis" }) do
			local phys = P[name].phys
			local v = phys:GetVelocity()
			local keep = exp(-dt * (now < A.rollAt + A.rollLen and 2.6 or 6) * torsoK)
			v.x, v.y = v.x * keep, v.y * keep
			v.z = math.min(v.z, 70)
			phys:SetVelocity(v)
		end
	end

	------------------------------------------------------------- head
	do
		local jerk = Twitch(A, now, "head")
		-- thrown back for air, tucked in over the hands, rocking from side to side
		local nod = math.rad(12 * A.curl - 26 * A.arch - 7 * math.max(breath, 0) - 14 * jerk)
		local rock = math.rad(9 * sin(now * (1.1 + pain) + A.seed) * (0.4 + 0.6 * pain) + 3 * A.tense * sin(A.shake * 0.9))
		local hup = up * cos(nod) + front * sin(nod)
		hup = (hup + left * math.tan(rock)):GetNormalized()
		local hright = Flat(-left, hup)
		hright:Normalize()
		AngTo(P.head, hup:AngleEx(hright), 6, 190, Near(dt, 11) * (0.4 + 0.6 * energy) * torsoK)
	end

	------------------------------------------------------------- legs
	local legK = clamp(energy * (0.3 + 0.7 * pain) * (falling and 0.6 or 1) * legMul, 0.08, 1)
	local fz = clamp(pfront.z, -1, 1)
	DriveLeg(A, "R", A.phase, fz, pup, pfront, pleft, base, legK, 0.16 * Twitch(A, now, "R"))
	DriveLeg(A, "L", A.phase + pi, fz, pup, pfront, pleft, base, legK, 0.16 * Twitch(A, now, "L"))

	------------------------------------------------------------- arms
	-- one hand held out to whoever is near, once
	local reach = st.reach
	if not reach and st.floorTime then
		reach = { from = st.floorTime + rand(2.5, 6), hand = math.random(2) == 1 and "R" or "L" }
		reach.to = reach.from + rand(2.2, 3.6)
		reach.dir = (Vector(rand(-1, 1), rand(-1, 1), 0.7)):GetNormalized()
		st.reach = reach
	end
	local reaching = false
	if reach and now >= reach.from and now < reach.to and not st.air then
		if reach.go == nil then
			local helper = st.findHelper and st.findHelper(ply)
			reach.helper = helper
			reach.go = (IsValid(helper) or math.random() < 0.45) and not (def and def.swim)
			if reach.go and st.sayHelp then st.sayHelp() end
		end
		reaching = reach.go
		if reaching and IsValid(reach.helper) and reach.helper:Alive() then
			local him = IsValid(reach.helper.FakeRagdoll) and reach.helper.FakeRagdoll or reach.helper
			reach.dir = (him:WorldSpaceCenter() - P.spine.phys:GetPos()):GetNormalized()
			reach.dir.z = math.max(reach.dir.z, 0.15)
		end
	end

	local neck = LerpVector(0.32, P.head.phys:GetPos(), P.spine.phys:GetPos()) + front * 0.6
	local armLen = A.upper + A.fore
	local grip = clamp((st.profile.holdGrip or 0.9) * (0.35 + 0.65 * blood) + 0.15, 0.3, 1)
	local hold = {}
	for _, key in ipairs({ "R", "L" }) do
		local w, s = A.arm[key], key == "L" and 1 or -1
		local armed = key == "R" and not st.dropped
		local swim = def and def.swim and (key ~= (A.kickLeg == 1 and "R" or "L") or pain > 0.93)
		local want = reaching and reach.hand == key and "reach" or swim and "swim"
			or (falling and st.stumbleDir and key == "R" and (st.fallLen or 0) > 0.7 and A.buckle and A.buckle > 0.55) and "floor" or "neck"
		for name in pairs(w) do w[name] = Lerp(Near(dt, name == want and 7 or 5), w[name], name == want and 1 or 0) end

		local upper = P["up" .. key]
		if upper then
			local shoulder = upper.phys:GetPos()
			-- the grip slips on the blood and is taken again
			local slip = math.max(sin(now * (1.5 + pain) + (key == "L" and 0 or 2.2) + A.seed), 0) ^ 6 * (0.5 + pain)
			local tight = 0.5 + 0.5 * sin(now * 3.1 + s)
			local onNeck = neck + front * (3.3 - 0.5 * tight + 2.6 * slip) + left * (s * (3.9 + 1.4 * slip)) - up * (1.4 + 1.8 * slip)
			local a = A.phase * 0.62 + (key == "L" and pi or 0)
			local stroke = shoulder + up * (armLen * (0.28 + 0.62 * cos(a))) + front * (armLen * 0.55 * sin(a)) + left * (s * armLen * (0.34 + 0.2 * sin(a)))
			local out = shoulder + (reach and reach.dir or up) * (armLen * 0.95) + left * (sin(now * 9) * 0.8) + WUP * (sin(now * 7.3) * 0.8)
			local down = shoulder + (st.stumbleDir or front) * (armLen * 0.55) - WUP * (armLen * 0.75)
			local total = w.neck + w.swim + w.reach + w.floor
			local target = (onNeck * w.neck + stroke * w.swim + out * w.reach + down * w.floor) / math.max(total, 0.01)
			local jerk = Twitch(A, now, "ha" .. key)
			target = target + front * (3 * jerk) + left * (A.tense * 0.5 * sin(A.shake * 1.3 + s))

			local pole = left * (s * 0.75) - up * 0.65 + front * (0.25 + 0.3 * w.swim)
			local k = (key == "R" and armR or armL) * grip * (armed and 0 or 1)
			DriveArm(A, key, target, pole, base, k, neck, w.neck, w.swim > 0.5)
		end
		hold[key] = armed and LOOSE or A.tense > 0.45 and (w.neck > 0.5 and NECK or FIST)
			or w.neck > 0.55 and NECK or w.reach > 0.5 and SPLAY or GRASP
	end
	Fingers(ply, hold.R, hold.L, pain)
end

---------------------------------------------------------------------------
-- under: a posture that locks and slowly lets go, a few last twitches, nothing
---------------------------------------------------------------------------
function NA.Out(ply, st, rag, now, dt, since)
	local A = st.anim
	if not A or A.rag ~= rag or not A.parts.spine then return end
	local P = A.parts
	for _, part in pairs(P) do if not IsValid(part.phys) then return end end

	local o = A.out
	if not o then
		local hard = st.isBullet and 0.75 or 0.25 + 0.45 * (st.sev or 0.5)
		local kinds = { "fencing", "flexed", "straight" }
		o = { kind = not st.air and math.random() < hard and kinds[math.random(#kinds)] or "limp", hold = rand(1.1, 2.6), arm = math.random(2) == 1 and "R" or "L",
			last = rand(4, 8) }
		A.out = o
		A.twitch = {}
		for name in pairs(A.legW) do A.legW[name] = nil end
		A.legW.stiff = 1
	end

	local k = o.kind == "limp" and 0 or Smooth(since / 0.4) * (1 - Smooth((since - o.hold) / 1.6))
	A.shake = (A.shake or 0) + dt * 55
	A.tense = k * 0.8
	local up, front, left = SpineFrame(P.spine)
	A.up, A.front, A.left = up, front, left

	if k > 0.02 then
		local pup, pfront, pleft = PelvisFrame(P.pelvis)
		local base = P.pelvis.phys:GetVelocity()
		if base:LengthSqr() > 90 * 90 then base = base:GetNormalized() * 90 end
		DriveLeg(A, "R", 0, 1, pup, pfront, pleft, base, 0.55 * k, 0)
		DriveLeg(A, "L", 0, 1, pup, pfront, pleft, base, 0.55 * k, 0)

		local nod = math.rad(-16 * k)
		local hup = up * cos(nod) + front * sin(nod)
		local turn = o.kind == "fencing" and (o.arm == "L" and 1 or -1) * 0.5 or 0
		local hright = Flat(-left + front * turn, hup)
		hright:Normalize()
		AngTo(P.head, hup:AngleEx(hright), 5, 120, Near(dt, 8) * k)

		local len = A.upper + A.fore
		for _, key in ipairs({ "R", "L" }) do
			local s = key == "L" and 1 or -1
			local upper = P["up" .. key]
			if upper then
				local at = upper.phys:GetPos()
				local target
				if o.kind == "straight" then
					target = at - up * (len * 0.95) + left * (s * len * 0.22) - front * 1.5
				elseif o.kind == "fencing" and key == o.arm then
					target = at + front * (len * 0.72) + left * (s * len * 0.55) + up * (len * 0.2)
				elseif o.kind == "fencing" then
					target = at + up * (len * 0.3) + left * (s * len * 0.28) + front * (len * 0.2)
				else
					target = at + front * (len * 0.36) - left * (s * len * 0.26) - up * (len * 0.1)
				end
				DriveArm(A, key, target, left * (s * 0.8) - up * 0.5, base, 0.75 * k, nil, 0, false)
			end
		end
	elseif since < o.last then
		-- a foot, a hand, less and less
		if now >= A.nextTwitch then
			local fade = 1 - since / o.last
			A.nextTwitch = now + rand(0.5, 1.6) / (0.4 + fade)
			local part = P[({ "ftR", "ftL", "haR", "haL", "caR", "caL" })[math.random(6)]]
			if part and not part.limp then
				part.phys:Wake()
				part.phys:AddAngleVelocity(Vector(0, 0, rand(120, 260) * fade * (math.random(2) == 1 and 1 or -1)))
			end
		end
	end

	-- comes to rest where it is
	if since < o.last then
		for _, name in ipairs({ "spine", "pelvis", "head" }) do
			local phys = P[name] and P[name].phys
			if phys then
				local v = phys:GetVelocity()
				local keep = exp(-dt * 5)
				phys:SetVelocity(Vector(v.x * keep, v.y * keep, v.z))
				phys:AddAngleVelocity(phys:GetAngleVelocity() * (exp(-dt * 4) - 1))
			end
		end
	end
	local f = k > 0.3 and (o.kind == "fencing" and FIST or o.kind == "straight" and SPLAY or FIST) or LIMP
	Fingers(ply, f, f, k > 0.3 and 0.6 or 0)
end