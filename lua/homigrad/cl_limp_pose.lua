-- Broken and dislocated limbs on somebody who is still standing.
--   a broken leg: a limp with the whole body. The bad foot is dragged out and round and
--     only stood on for a moment, the hips sink over it and the good leg catches them;
--     the hand of that side goes to the thigh, the other arm swings out for the balance
--   a dislocated leg: the same, less of it, the knee turned in
--   a broken arm: broken at the elbow. The forearm only hangs there and swings about, and what the hand still
--     has hold of swings with it. With nothing else to do the good hand takes it by the wrist,
--     lifts it up in front of the belly and carries it there; running, or as soon as that
--     hand is needed, it drops and dangles again. The whole body is bent round it: that
--     shoulder hangs, the back is hunched over it, they look down at it and flinch
--   a dislocated arm: the shoulder hangs and the elbow stays bent, but it can be used
-- Bends the animation that is playing, like cl_walk_pose.lua. hg.LimpBody is called from
-- hg.MoveBody (before the hands are put on what they hold), hg.LimpArms from hg.MoveArms
-- (after it), hg.LimpGun from the guns (weapons/homigrad_base/sh_worldmodel.lua).
-- hg.ArmLimp (sh_utility.lua) says which arm it is.
--
-- limp_pose_test <legs|arms|off> [L|R] [broken|dislocated]   only seen by you, on you

hg = hg or {}
local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local sin, cos, abs, clamp, exp, max = math.sin, math.cos, math.abs, math.Clamp, math.exp, math.max
local cvOn = CreateClientConVar("hg_limp_pose", "1", true, false, "Limping on a broken leg and a broken arm that hangs", 0, 1)

local function Smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function Near(x, want, rate, dt) return x + (want - x) * (1 - exp(-rate * dt)) end

local test = {}
-- 0 fine, 0.5 dislocated, 1 broken
local function Bad(ply, limb)
	if test[limb] and ply == LocalPlayer() then return test[limb] end
	local org = ply.organism
	if not istable(org) or org[limb .. "amputated"] then return 0 end
	local v = tonumber(org[limb]) or 0
	local bad = v >= 1 and 1 or org[limb .. "dislocation"] and 0.5 or 0
	-- a cut artery in it, or so much pain that one leg is spared (autorun/server/sv_walk_state.lua)
	if limb == "lleg" or limb == "rleg" then bad = max(bad, ply:GetNWFloat(limb == "lleg" and "hg_LimpL" or "hg_LimpR", 0)) end
	return bad
end

local function May(ent, ply)
	return ent == ply and cvOn:GetBool() and ply:Alive() and EyePos():DistToSqr(ply:GetPos()) < 6250000 and not ply:InVehicle()
		and not IsValid(ply:GetNWEntity("FakeRagdoll"))
end

---------------------------------------------------------------------------
-- legs
---------------------------------------------------------------------------
local function LegState(ply)
	local st = ply.hgLimp
	if not st or CurTime() - st.at > 0.4 or CurTime() < st.at then
		st = { at = CurTime(), L = 0, R = 0, w = 0, way = 0, speed = 0, ahead = 1, aside = 0, sink = 0, still = 1, floor = {} }
		ply.hgLimp = st
	end
	return st
end

local function LegThink(ply)
	local l, r = Bad(ply, "lleg"), Bad(ply, "rleg")
	if l == 0 and r == 0 and not ply.hgLimp then return end
	local st = LegState(ply)
	local frame = FrameNumber()
	if st.frame == frame then return st end
	st.frame = frame
	local now = CurTime()
	local dt = clamp(now - st.at, 0, 0.1)
	st.at = now
	local ground = ply:IsOnGround() and ply:GetMoveType() == MOVETYPE_WALK and ply:WaterLevel() < 2
		and ply:GetNWString("hg_CustomAnim", "") == "" and ply:GetNWFloat("InLegKick", 0) <= now and not (ply.IsPlayingTaunt and ply:IsPlayingTaunt())
	st.L, st.R = Near(st.L, l, 5, dt), Near(st.R, r, 5, dt)
	st.on = Near(st.on or 0, ground and 1 or 0, ground and 9 or 16, dt)
	st.low = Near(st.low or 0, ply:Crouching() and 1 or 0, 8, dt)
	local vel = ply:GetVelocity()
	local speed = vel:Length2D()
	st.speed = Near(st.speed, speed, 10, dt)
	local flat = Angle(0, ply:EyeAngles().y, 0)
	if speed > 12 then
		st.ahead = Near(st.ahead, vel:Dot(flat:Forward()) / speed, 9, dt)
		st.aside = Near(st.aside, vel:Dot(flat:Right()) / speed, 9, dt)
	end
	st.still = Near(st.still, speed < 14 and 1 or 0, speed < 14 and 6 or 12, dt)
	-- one round is two steps: short ones, quicker rather than longer
	st.stride = clamp(17 + st.speed * 0.24, 20, 56)
	st.way = (st.way + speed * dt / st.stride) % 1
	if st.L < 0.01 and st.R < 0.01 and l == 0 and r == 0 then ply.hgLimp = nil return end
	return st
end

-- is somebody limping: cl_walk_pose.lua leaves the legs alone then
function hg.Limping(ply)
	if hg.OverdoseLegs and hg.OverdoseLegs(ply) then return true end -- (cl_overdose_pose.lua)
	return cvOn:GetBool() and (Bad(ply, "lleg") > 0 or Bad(ply, "rleg") > 0)
end

-- one foot: how far in front of the hips, how high, toes down (degrees), out to the side.
-- bad: how bad this leg is, other: the other one. u: 0 it is put down
local function Foot(u, C, bad, other)
	-- the good leg stands for most of it, the bad one only as long as it has to
	local S = 0.6 + 0.15 * other - 0.24 * bad
	local front = C * S * (0.56 - 0.03 * bad)
	if u < S then
		local k = u / S
		return front - k * S * C, 0, (12 - 6 * bad) * Smooth((k - 0.7) / 0.3), 0, sin(k * math.pi)
	end
	local k = (u - S) / (1 - S)
	-- the bad one comes round the outside with the toes on the floor, stiff in the knee
	local x = front - S * C + S * C * Smooth(k)
	local z = sin(k * math.pi) * Lerp(bad, 4.6, 1.1)
	local tip = Lerp(bad, 14 * (1 - Smooth(k / 0.35)) - 8 * Smooth((k - 0.55) / 0.35), 21 * (1 - Smooth((k - 0.7) / 0.3)))
	return x, z, tip, sin(k * math.pi) * 2.8 * bad, 0
end

local feet = { L = {}, R = {} }
function hg.LimpBody(ent, ply)
	if not May(ent, ply) then return end
	local st = LegThink(ply)
	if not st then return end
	local T = hg.PoseTools
	local w = st.on * (1 - 0.65 * st.low)
	if not T or w < 0.02 then return end
	local pelvis = T.PosOf(ent, B .. "Pelvis")
	if not pelvis then return end
	for side, foot in pairs(feet) do
		local b = ent:LookupBone(B .. side .. "_Foot")
		local m = b and ent:GetBoneMatrix(b)
		if not m then return end
		foot.bone, foot.pos, foot.ang = b, m:GetTranslation(), m:GetAngles()
	end
	local own = ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes()
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	local origin = ply:GetPos()
	local bad = math.max(st.L, st.R)
	-- 1 the right one, -1 the left one, in between when it is both
	local way = (st.R - st.L) / math.max(bad, 0.01)
	local move, still = w * (1 - st.still), w * st.still
	local C = st.stride

	-- both legs. The round starts as the worse one is put down
	local first = way >= 0 and "R" or "L"
	local gait = {}
	for side in pairs(feet) do
		local mine, other = side == "R" and st.R or st.L, side == "R" and st.L or st.R
		local lag = side == first and 0 or 1 - (0.3 + 0.2 * math.min(other, mine))
		local u = (st.way + lag) % 1
		local x, z, tip, out, load = Foot(u, C, mine, other)
		gait[side] = { x = x, z = z, tip = tip, out = out, load = load * mine, mine = mine, other = other, u = u }
	end

	-- on the bad leg everything sinks and is thrown forward over it; the good one pushes it up again
	local sink = (gait.R.load + gait.L.load) * move
	local over = (gait.R.load - gait.L.load) * move
	local lift = 0
	for side, g in pairs(gait) do if g.mine < 0.3 and g.load == 0 then lift = math.max(lift, sin(clamp((g.u - 0.1) / 0.5, 0, 1) * math.pi) * bad) end end
	lift = lift * move
	local breath = sin(CurTime() * 1.9 + ply:EntIndex())
	local down = 2.9 * sink - 0.7 * lift + (1.5 * bad + 0.3 * breath * bad) * still + 0.6 * bad * move
	local pitch = -(5 * bad * w + 6 * sink) + 0.6 * breath * still * bad -- (below zero: forward)
	-- standing, the weight hangs on the good leg
	local shift = -way * 1.9 * bad * still + over * 0.9 - way * 0.5 * bad * move
	local roll = -way * 4 * bad * still + over * 8.5 - way * 2.2 * bad * move
	local yaw = way * 5 * bad * still - over * 6 + way * 3 * sin((st.way - 0.1) * math.pi * 2) * bad * move
	st.dip, st.roll = sink, over
	if own then
		T.TurnBone(ent, B .. "Pelvis", pelvis, f, 0, yaw * 0.4, UP * (-down * 0.35))
		local waist = T.PosOf(ent, B .. "Spine1")
		if waist then T.TurnBone(ent, B .. "Spine1", waist, f, 0, -yaw * 0.4, UP * (down * 0.35)) end
	else
		-- the hip of the bad side drops, the back bends over it
		T.TurnBone(ent, B .. "Pelvis", pelvis, r, pitch * 0.35, yaw, UP * -down + r * shift + f * (1.2 * sink), false, f, roll * 0.55)
		local waist = T.PosOf(ent, B .. "Spine1")
		if waist then T.TurnBone(ent, B .. "Spine1", waist, r, pitch * 0.7, -yaw * 1.3, vector_origin, false, f, roll * 0.5) end
		local chest = T.PosOf(ent, B .. "Spine2")
		if chest then T.TurnBone(ent, B .. "Spine2", chest, r, pitch * 0.35, -yaw * 0.4, vector_origin, false, f, roll * 0.25) end
		local neck = T.PosOf(ent, B .. "Neck1")
		-- the head is kept up, and jerks down a little with every bad step
		if neck then T.TurnBone(ent, B .. "Neck1", neck, r, -pitch * 1.05 - 7 * sink, yaw * 0.5, vector_origin, false, f, -roll * 0.9) end
	end

	for side, foot in pairs(feet) do
		local s = side == "R" and 1 or -1
		local g = gait[side]
		local pos, ang = Vector(foot.pos), Angle(foot.ang)
		-- walking
		if move > 0.02 then
			local dir = f * st.ahead + r * st.aside
			local want = origin + dir * g.x + r * (s * (4 + g.out + 0.8 * g.mine)) + UP * (3.6 + g.z)
			local tr = util.TraceLine({ start = want + UP * 16, endpos = want - UP * 22, filter = ply, mask = MASK_PLAYERSOLID })
			local floor = tr.Hit and not tr.StartSolid and clamp(tr.HitPos.z + 3.6 + g.z - want.z, -14, 14) or 0
			st.floor[side] = Lerp(0.25, st.floor[side] or floor, floor)
			want.z = want.z + st.floor[side]
			pos = LerpVector(move, pos, want)
			local flatFoot = Angle(ang)
			ang:RotateAroundAxis(UP, -s * (5 + 17 * g.mine) * move)
			ang:RotateAroundAxis(r, -g.tip * move * (st.ahead < -0.3 and -0.5 or 1))
		end
		-- standing: the bad one is only set down on its toes, a little in front and to the side
		if still > 0.02 and g.mine > 0.02 then
			local rest = foot.pos + f * (4.4 * g.mine) + r * (s * 2.2 * g.mine) + UP * (1.9 * g.mine)
			pos = pos + (rest - foot.pos) * still
			ang:RotateAroundAxis(UP, -s * 14 * g.mine * still)
			ang:RotateAroundAxis(r, -19 * g.mine * still)
		end
		-- a knee that is out of its joint looks inwards
		local inward = g.mine > 0.2 and g.mine < 0.8 and -0.35 or 0.22 + 0.16 * g.mine
		hg.ReachLimb(ent, B .. side .. "_Thigh", B .. side .. "_Calf", B .. side .. "_Foot", pos, f + r * (s * inward), 0.997)
		local m = ent:GetBoneMatrix(foot.bone)
		if m then
			m:SetAngles(ang)
			hg.bone_apply_matrix(ent, foot.bone, m)
		end
	end
end

---------------------------------------------------------------------------
-- arms
---------------------------------------------------------------------------
local function BoneAt(ent, name)
	local b = ent:LookupBone(name)
	local m = b and ent:GetBoneMatrix(b)
	if m then return m, b end
end

-- the hand hangs from the shoulder on a string as long as the arm: it swings when the
-- body moves, falls against the side and is late for everything
local LENGTH = 21.8
local function Hang(ply, side, shoulder, start, key, long, ribs)
	local LENGTH, RIBS = long or LENGTH, ribs or 2.6
	key = key or "hgLimpArm"
	local all = ply[key]
	if not all then all = {} ply[key] = all end
	local st = all[side]
	local now, frame = CurTime(), FrameNumber()
	if st and (now - st.at > 0.4 or now < st.at) then st = nil end
	if not st then
		st = { at = now, w = 0, p = start and Vector(start) or shoulder - UP * LENGTH, v = Vector(), s = Vector(shoulder), tilt = 0, tiltV = 0, roll = 0, rollV = 0, born = now }
		all[side] = st
	end
	if st.frame == frame then return st end
	st.frame = frame
	local dt = clamp(now - st.at, 0, 0.1)
	st.at = now
	st.w = math.Approach(st.w, 1, dt / 0.3)
	if dt <= 0 then return st end
	local s = side == "R" and 1 or -1
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	-- (teleported or first drawn)
	if st.s:DistToSqr(shoulder) > 3600 then st.p:Add(shoulder - st.s) st.s = Vector(shoulder) end
	local steps = math.ceil(dt / 0.012)
	local h = dt / steps
	local from, was = st.s, Vector(st.v)
	for i = 1, steps do
		local at = LerpVector(i / steps, from, shoulder)
		local move = (shoulder - from) / dt
		st.v.z = st.v.z - 520 * h
		-- the joint is not oiled: it takes a few swings to come to rest, moving along
		local d = 1 - exp(-1.7 * h)
		st.v = st.v + (move - st.v) * d
		st.p = st.p + st.v * h
		local off = st.p - at
		-- the ribs and the hip are in the way
		local out, front = off:Dot(r) * s, off:Dot(f)
		local least = RIBS - math.min(abs(front) * 0.16, 2.2)
		if out < least then
			st.p = st.p + r * (s * (least - out))
			local vr = (st.v - move):Dot(r) * s
			if vr < 0 then st.v = st.v - r * (s * vr * 1.25) end
			off = st.p - at
		end
		local len = off:Length()
		if len > LENGTH then
			off:Mul(1 / len)
			st.p = at + off * LENGTH
			local vr = (st.v - move):Dot(off)
			if vr > 0 then st.v = st.v - off * vr end
		elseif len < LENGTH * 0.69 and len > 0.1 then
			st.p = at + off * (LENGTH * 0.69 / len)
		end
	end
	st.s = Vector(shoulder)
	-- the wrist: what it holds goes on swinging when the arm stops
	local push = (st.v - was) / dt
	local a, bb = clamp(push:Dot(f), -900, 900), clamp(push:Dot(r), -900, 900)
	local n = math.ceil(dt / 0.012)
	h = dt / n
	for _ = 1, n do
		st.tiltV = st.tiltV + (-st.tilt * 70 - st.tiltV * 2.6 - a * 1.1) * h
		st.rollV = st.rollV + (-st.roll * 60 - st.rollV * 2.6 + bb * 1.1) * h
		st.tilt = clamp(st.tilt + st.tiltV * h, -52, 52)
		st.roll = clamp(st.roll + st.rollV * h, -45, 45)
	end
	return st
end

-- A broken arm is broken at the elbow: the upper arm is held away from the body and a bit
-- forward, and from there on nothing is held any more. The forearm hangs straight down from
-- it, past where an elbow can go, and swings by itself
local UPPER, FORE = 11.7, 11.2
local function Elbow(ply, side, shoulder)
	local s = side == "R" and 1 or -1
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local breath = sin(CurTime() * 2.2 + ply:EntIndex()) * 0.03
	local dir = flat:Forward() * (0.62 + breath) + flat:Right() * (s * 0.4) - UP * 0.74
	dir:Normalize()
	return shoulder + dir * UPPER
end
local function HangFore(ply, side, shoulder, start)
	local elbow = Elbow(ply, side, shoulder)
	return Hang(ply, side, elbow, start, nil, FORE, -3), elbow
end

-- where that hand is and how it hangs
local function HandOf(ply, st, side, shoulder)
	local s = side == "R" and 1 or -1
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	local along = (st.p - shoulder):GetNormalized()
	-- the fingers point down and a bit forward, the palm lies at the thigh
	local fingers = along + f * 0.16
	local ang = hg.FracHands.PalmAngle(fingers, r * -s - f * 0.35)
	ang:RotateAroundAxis(r, st.tilt)
	ang:RotateAroundAxis(f, st.roll)
	return st.p, ang
end

-- a gun (or anything else placed from the eyes) in a hand like that. pos, ang: where it
-- would be held. rel: the hand on it
local function HandOnGun(wep)
	if wep.ShouldUseFakeModel and wep:ShouldUseFakeModel() then
		local model = wep:GetWM()
		local m = IsValid(model) and BoneAt(model, B .. "R_Hand")
		if not m or not wep.handPos then return end
		return WorldToLocal(m:GetTranslation(), m:GetAngles(), wep.handPos, wep.handAng)
	end
	return LocalToWorld(wep.RHPosOffset or vector_origin, wep.RHAngOffset or angle_zero, Vector(0, 0, -1), angle_zero)
end

local gripOf = {} -- class -> where the hand has it when nothing is being done with it
function hg.LimpGun(wep, ply, pos, ang)
	if not cvOn:GetBool() or IsValid(ply.FakeRagdoll) or ply:InVehicle() or ply.suiciding or not hg.ArmLimp or not hg.ArmLimp(ply, "R") then
		if wep.hgLimpRel then wep.hgLimpRel = nil end
		if (wep.hgGripAt or 0) < CurTime() then
			wep.hgGripAt = CurTime() + 2
			local lp, la = HandOnGun(wep)
			if lp and lp:LengthSqr() < 36 then gripOf[wep:GetClass()] = { lp, la } end
		end
		return pos, ang
	end
	local shoulder = BoneAt(ply, B .. "R_UpperArm")
	if not shoulder or not hg.FracHands then return pos, ang end
	shoulder = shoulder:GetTranslation()
	-- (every frame: the hand moves on it while it is being drawn)
	local rel = wep.hgLimpRel
	if not rel or rel.frame ~= FrameNumber() then
		local class = wep:GetClass()
		local lp, la = HandOnGun(wep)
		-- (a hand on its way to the gun, or on the magazine, is not where it is held)
		if lp and lp:LengthSqr() < 36 then gripOf[class] = { lp, la } elseif gripOf[class] then lp, la = gripOf[class][1], gripOf[class][2] end
		if lp and lp:LengthSqr() <= 2500 then
			-- the gun as the hand has it
			local gp, ga = WorldToLocal(vector_origin, angle_zero, lp, la)
			rel = { gp, ga, lp, la, frame = FrameNumber() }
			wep.hgLimpRel = rel
		elseif not rel then return pos, ang end
	end
	local st, elbow = HangFore(ply, "R", shoulder, (LocalToWorld(rel[3], rel[4], pos, ang)))
	local hp, ha = HandOf(ply, st, "R", elbow)
	local gp, ga = LocalToWorld(rel[1], rel[2], hp, ha)
	local w = Smooth(st.w)
	return LerpVector(w, pos, gp), LerpAngle(w, ang, ga)
end

-- the arm is put there after everything else has had its way with it
local function PutArm(ent, side, hand, ang, bend, w)
	local fm, fb = BoneAt(ent, B .. side .. "_Forearm")
	local hm, hb = BoneAt(ent, B .. side .. "_Hand")
	if not fm or not hm then return end
	-- (a hand that was put on something may have come off its arm)
	local len = ent:BoneLength(hb)
	local wrist = fm:GetTranslation() + fm:GetAngles():Forward() * (len > 1 and len or 11.5)
	if w < 1 then hand, ang = LerpVector(w, hm:GetTranslation(), hand), LerpAngle(w, hm:GetAngles(), ang) end
	hm:SetTranslation(wrist)
	hg.bone_apply_matrix(ent, hb, hm)
	hg.ReachLimb(ent, B .. side .. "_UpperArm", B .. side .. "_Forearm", B .. side .. "_Hand", hand, bend, 0.985)
	hm = BoneAt(ent, B .. side .. "_Hand")
	if hm then
		hm:SetAngles(ang)
		hg.bone_apply_matrix(ent, hb, hm)
	end
end

-- somebody busy with something that needs that arm grits the teeth and uses it
local function Busy(ply)
	return ply.hgDress or ply.hgCraft or ply.hgPull or ply:GetNetVar("handcuffed", false) or ply:GetNWFloat("MH_Kill", 0) > CurTime()
end

-- (cl_overdose_pose.lua hangs arms on it as well)
hg.LimpKit = { Hang = Hang, HandOf = HandOf, PutArm = PutArm }

-- What it does to the rest of them. Called from hg.MoveBody (cl_move_pose.lua)
local function Rand(ply, n) return util.SharedRandom("hgArm" .. ply:EntIndex(), 0, 1, n) end
local function Pang(ply, now)
	-- a stab of pain now and then: 0-1, up at once and slowly away
	local x = now / 3.4 + ply:EntIndex() * 0.37
	local n, u = math.floor(x), x % 1
	local t = (u - 0.25 * Rand(ply, n)) * 3.4
	if t < 0 or Rand(ply, n + 500) < 0.3 then return 0 end
	return (t < 0.09 and Smooth(t / 0.09) or exp(-(t - 0.09) * 3.2)) * (0.5 + 0.5 * Rand(ply, n + 900))
end

function hg.BrokenArmBody(ent, ply)
	local bl, br = Bad(ply, "larm"), Bad(ply, "rarm")
	local g = ply.hgGuard
	if bl == 0 and br == 0 and not g then return end
	if not May(ent, ply) or not hg.PoseTools then return end
	local now = CurTime()
	if not g or now - g.at > 0.5 or now < g.at then g = { at = now, L = 0, R = 0, glance = 0, pang = 0, up = 0 } ply.hgGuard = g end
	if g.frame ~= FrameNumber() then
		g.frame = FrameNumber()
		local dt = clamp(now - g.at, 0, 0.1)
		g.at = now
		local on = Busy(ply) and 0.35 or 1
		g.L, g.R = Near(g.L, bl * on, 4, dt), Near(g.R, br * on, 4, dt)
		g.pang = Near(g.pang, math.max(bl, br) >= 1 and Pang(ply, now) or 0, 26, dt)
		-- a look at it every few seconds
		local x = now / 4.6 + ply:EntIndex() * 0.61
		local n, u = math.floor(x), x % 1
		local wep = ply:GetActiveWeapon()
		local calm = (not IsValid(wep) or hg.FracHands and hg.FracHands.EMPTY[wep:GetClass()]) and ply:GetVelocity():Length2D() < 190
		g.glance = Near(g.glance, calm and Rand(ply, n + 77) > 0.35 and u > 0.2 and u < 0.62 and 1 or 0, 5, dt)
		if g.L < 0.01 and g.R < 0.01 and bl == 0 and br == 0 then ply.hgGuard = nil return end
	end
	if ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes() then return end
	local T = hg.PoseTools
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	local much = math.max(g.L, g.R)
	local s = g.R - g.L -- the side it is on: right above zero, both: none
	local held = ply.hgCradle or 0
	local breath = sin(now * 2.2 + ply:EntIndex())
	local bent = much * (6 + 5 * held + 1.2 * breath) + 11 * g.pang
	local wep = ply:GetActiveWeapon()
	-- somebody who aims has to keep the gun where it is
	if IsValid(wep) and hg.FracHands and not hg.FracHands.EMPTY[wep:GetClass()] then bent = bent * 0.3 end
	local function Turn(name, pitch, yaw, rl)
		local at = T.PosOf(ent, B .. name)
		if at then T.TurnBone(ent, B .. name, at, r, pitch, yaw, vector_origin, false, f, rl) end
	end
	-- (about the right hand side: below zero is forward; yaw to the left; the last one to the left)
	Turn("Spine", -bent * 0.35, -s * 2.5, -s * 2.4)
	Turn("Spine1", -bent * 0.45, -s * 3.5, -s * (3.2 + 1.5 * g.pang))
	Turn("Spine2", -bent * 0.4, -s * 2, -s * 1.6)
	for _, side in ipairs({ "L", "R" }) do
		local m = side == "R" and 1 or -1
		local mine = side == "R" and g.R or g.L
		local at = T.PosOf(ent, B .. side .. "_Clavicle")
		-- it hangs with the weight of the arm; carried, both shoulders are drawn up
		if at then T.TurnBone(ent, B .. side .. "_Clavicle", at, f, 0, 0, f * (0.8 * mine), false, f, m * (4 * mine * (1 - held) - 7 * mine * held - 5 * much * held - 10 * g.pang)) end
	end
	local down = g.glance * much
	Turn("Neck1", bent * 0.55 - 9 * down - 5 * g.pang, -s * 11 * down, s * 1.5 - s * 4 * much)
	Turn("Head1", bent * 0.3 - 13 * down - 7 * g.pang, -s * 13 * down + 5 * g.pang * sin(now * 13), -s * 5 * much)
end

local LOOSE = { -14, -22, -16, w = 1 }
local LIMP = { -18, -27, -19, w = 1 }
local GRIP = { -26, -38, -26, w = 1 }

function hg.LimpArms(ent, ply, wep)
	local bl, br = Bad(ply, "larm"), Bad(ply, "rarm")
	local legs = ply.hgLimp
	if bl == 0 and br == 0 and not legs then
		if ply.hgLimpArm then ply.hgLimpArm = nil end
		return
	end
	if not May(ent, ply) or Busy(ply) or not hg.FracHands or not hg.PoseTools then return end
	local own = ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes()
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	local H = hg.FracHands
	local class = IsValid(wep) and wep:GetClass() or ""
	local hands = not IsValid(wep) or H.EMPTY[class]
	local fists = hands and IsValid(wep) and wep.GetFists and wep:GetFists()

	-- the good hand: does it carry the broken one?
	local now = CurTime()
	local worse = br >= 1 and bl < 1 and "R" or bl >= 1 and br < 1 and "L" or nil
	local helps = worse == "R" and "L" or worse == "L" and "R" or nil
	local canCarry = helps and hands and not fists and not ply.fracItem and not ply.hgTooth and not ply.hgGesture and not ply.hgODPose
		and (helps == "L" and hg.CanUseLeftHand(ply) or helps == "R" and hg.CanUseRightHand(ply)) and not IsValid(ply:GetNetVar("carryent")) and not IsValid(ply:GetNetVar("carryent2"))
	-- (not where it was left when they fell over)
	if now - (ply.hgCradleAt or now) > 0.4 then ply.hgCradle = nil end
	ply.hgCradleAt = now
	local carry = ply.hgCradle or 0
	if ply.hgCradleFrame ~= FrameNumber() then
		ply.hgCradleFrame = FrameNumber()
		-- (running as well: then it is pressed against the ribs)
		local yes = canCarry and ply:GetVelocity():Length2D() < 420 and ply:IsOnGround()
		if not yes then ply.hgCradleWait = now + 0.7 end
		yes = yes and now > (ply.hgCradleWait or 0)
		carry = clamp(carry + FrameTime() * (yes and 1 / 1.15 or -1 / 0.3), 0, 1)
		ply.hgCradle = carry > 0 and carry or nil
		if carry > 0 then ply.hgCradleSide = worse or ply.hgCradleSide end
	end
	-- first to the wrist, then up with it
	local take, lift = Smooth(carry / 0.42), Smooth((carry - 0.36) / 0.64)
	local cr = carry > 0 and ply.hgCradleSide or nil
	local breath = sin(now * 2.2 + ply:EntIndex())
	local pang = ply.hgGuard and ply.hgGuard.pang or 0
	local haste = Near(ply.hgCradleRun or 0, Smooth((ply:GetVelocity():Length2D() - 170) / 90), 5, FrameTime())
	if carry > 0 then ply.hgCradleRun = haste end
	local bob = ply.hgWalk and (ply.hgWalk.p or 0) * (ply.hgWalk.step or 0) or 0

	for _, side in ipairs({ "R", "L" }) do
		local s = side == "R" and 1 or -1
		local bad = side == "R" and br or bl
		if bad >= 1 then
			local shoulder = BoneAt(ent, B .. side .. "_UpperArm")
			local hand = BoneAt(ent, B .. side .. "_Hand")
			if shoulder and hand then
				shoulder = shoulder:GetTranslation()
				local st, elbow = HangFore(ply, side, shoulder, hand:GetTranslation())
				local p, ang = HandOf(ply, st, side, elbow)
				-- (the elbow stays where the upper arm holds it)
				local bend = elbow - (shoulder + p) * 0.5
				if cr == side and lift > 0 then
					-- As in a sling: the elbow at the side, the forearm level across the belly, the hand
					-- drooping off the end of it. It trembles, goes up and down with the breath, gives
					-- a little at every step and is pulled in tight by a stab of pain or a run
					local tight = max(pang, haste)
					local up = own and 2 or 0
					local want = shoulder + f * ((own and 14.5 or 9.3) + 0.3 * breath - (own and 0 or 1.1) * tight) - r * (s * (7.7 + 0.6 * tight - 0.5 * bob))
						- UP * (11.6 - up - 0.4 * breath + (0.5 + 0.5 * haste) * abs(bob) - 1.5 * tight) + VectorRand() * (0.02 + 0.05 * pang)
					local limp = H.PalmAngle(-r * s * 0.85 + f * 0.3 - UP * (0.55 + 0.05 * breath + 0.12 * abs(bob)), -f * 0.8 - UP * 0.45 - r * (s * 0.1))
					-- on a curve, away from the body
					p = LerpVector(lift, p, want) + f * (1.8 * sin(lift * math.pi))
					ang = LerpAngle(lift, ang, limp)
					bend:Normalize()
					bend = LerpVector(lift, bend, r * (s * 0.35) - UP - f * 0.4)
					-- (so that it falls from here when it is let go)
					st.p, st.v = LerpVector(lift, st.p, p), LerpVector(lift, st.v, ply:GetVelocity())
				end
				ply.hgBadHand = Vector(p)
				PutArm(ent, side, p, ang, bend, Smooth(st.w))
				if H.Curl then
					-- the fingers are not quite dead: they twitch
					local tw = cr == side and lift or 0
					local q = 5 * max(sin(now * 3.7 + s) * sin(now * 1.3 + s * 2), 0) + 12 * pang
					LIMP[1], LIMP[2], LIMP[3] = -16 - 4 * tw - q, -24 - 6 * tw - q * 1.3, -17 - 4 * tw - q * 0.8
					H.Curl(ent, side, side == "R" and not hands and GRIP or LIMP)
				end
			end
		else
			if ply.hgLimpArm then ply.hgLimpArm[side] = nil end
			if bad > 0 and not own then
				-- out of its joint: the shoulder hangs, the arm stands off and won't straighten
				local clav = hg.PoseTools.PosOf(ent, B .. side .. "_Clavicle")
				local keep = not hands and BoneAt(ent, B .. side .. "_Hand")
				if clav then hg.PoseTools.TurnBone(ent, B .. side .. "_Clavicle", clav, f, 0, 0, f * 0.6, false, f, s * 11) end
				if keep then
					PutArm(ent, side, keep:GetTranslation(), keep:GetAngles(), f * -0.6 + r * (s * 0.9) - UP * 0.5, 1)
				elseif not fists then
					local at = BoneAt(ent, B .. side .. "_UpperArm")
					if at then
						at = at:GetTranslation()
						local shake = sin(CurTime() * 2.1 + s) * 0.3 + sin(CurTime() * 17) * 0.05
						local p = at + f * (7.5 + shake) - UP * (15.5 - shake * 0.5) + r * (s * -0.6)
						PutArm(ent, side, p, H.PalmAngle(f * 0.75 - UP * 0.55 - r * (s * 0.35), r * -s + UP * 0.2), f * -1 + r * (s * 0.9), 0.85)
					end
				end
			end
		end
	end

	-- the good hand: from below, the forearm lies in it just behind the wrist
	if cr and helps == (cr == "R" and "L" or "R") and carry > 0 then
		local em, wm = BoneAt(ent, B .. cr .. "_Forearm"), BoneAt(ent, B .. cr .. "_Hand")
		if em and wm then
			local s = cr == "R" and 1 or -1
			local elbow, wrist = em:GetTranslation(), wm:GetTranslation()
			local arm = (wrist - elbow):GetNormalized()
			-- hanging it is taken from the front, carried from underneath
			local n = LerpVector(lift, -f * 0.9 + r * (s * 0.35), UP * 0.85 - f * 0.5)
			n = n - arm * n:Dot(arm)
			n:Normalize()
			local along = LerpVector(lift, r * (s * 0.9) - UP * 0.35 + f * 0.1, f * 0.35 + r * (s * 0.85) + UP * 0.05)
			along = along - n * along:Dot(n)
			along:Normalize()
			local ang = H.PalmAngle(along, n)
			-- (in the middle of it, the wrist would only bend the break)
			local palm = LerpVector(Lerp(lift, 0.86, 0.62), elbow, wrist) - n * 2.1 - along * 0.9
			PutArm(ent, helps, H.WristFor(palm, ang), ang, -UP * 1 - r * (s * 0.45) - f * 0.3, take)
			if H.Curl then H.Curl(ent, helps, { -24 - 8 * pang, -36 - 8 * pang, -24, w = take }) end
		end
	end

	-- with something in the bad hand: round the arm, above the elbow
	local bad = br >= 1 and bl < 1 and "R" or bl >= 1 and br < 1 and "L" or nil
	local good = bad == "R" and "L" or bad == "L" and "R" or nil
	-- (with the right one broken nothing is left for the left hand on whatever hangs there)
	local free = good and not hands and bad == "R" and not ply.fracItem and not ply.hgTooth and (good == "L" and hg.CanUseLeftHand(ply) or good == "R" and hg.CanUseRightHand(ply))
	local hold = ply.hgLimpHold or 0
	if ply.hgLimpHoldFrame ~= FrameNumber() then
		ply.hgLimpHoldFrame = FrameNumber()
		local slow = ply:GetVelocity():Length2D() < 190
		hold = math.Approach(hold, free and slow and 1 or 0, FrameTime() / 0.45)
		ply.hgLimpHold = hold
	end
	if hold > 0.01 and bad then
		local elbow, up = BoneAt(ent, B .. bad .. "_Forearm"), BoneAt(ent, B .. bad .. "_UpperArm")
		if elbow and up then
			local s = bad == "R" and 1 or -1
			elbow, up = elbow:GetTranslation(), up:GetTranslation()
			local arm = (elbow - up):GetNormalized()
			-- over the front of it, the fingers round the outside
			local n = -f * 0.9 + r * (s * 0.25)
			n = n - arm * n:Dot(arm)
			n:Normalize()
			local around = r * s - arm * (r * s):Dot(arm)
			local ang = H.PalmAngle(around, n)
			local palm = LerpVector(0.72, up, elbow) - n * 2.1 - around * 1.2
			PutArm(ent, good, H.WristFor(palm, ang), ang, -UP * 1 + f * 0.35 - r * (s * 0.5), Smooth(hold))
			if H.Curl then H.Curl(ent, good, { -26, -40, -26, w = Smooth(hold) }) end
		end
	end

	-- limping: a hand on the bad thigh, the other arm out for the balance
	if legs and hands and not fists and not own and legs.on > 0.1 and not ply.fracItem and not ply.hgTooth and hold < 0.01 and not cr then
		local lb = math.max(legs.L, legs.R)
		local both = math.min(legs.L, legs.R) > 0.4
		local side = legs.R >= legs.L and "R" or "L"
		local w = Smooth(lb * 1.4) * legs.on * (1 - legs.low)
		for _, k in ipairs({ side, side == "R" and "L" or "R" }) do
			local s = k == "R" and 1 or -1
			if (k == "R" and br or bl) == 0 and (k == "L" and hg.CanUseLeftHand(ply) or k == "R" and hg.CanUseRightHand(ply)) then
				if (k == side or both) and lb > 0.7 then
					local hip, knee = BoneAt(ent, B .. k .. "_Thigh"), BoneAt(ent, B .. k .. "_Calf")
					if hip and knee then
						hip, knee = hip:GetTranslation(), knee:GetTranslation()
						local thigh = (knee - hip):GetNormalized()
						local n = -f * 0.8 - r * (s * 0.45)
						n = n - thigh * n:Dot(thigh)
						n:Normalize()
						local fingers = thigh * 0.9 - r * (s * 0.45)
						local ang = H.PalmAngle(fingers, n)
						-- pressing down harder while it carries
						local palm = LerpVector(0.34 + 0.05 * (legs.dip or 0), hip, knee) - n * (3.5 - 0.3 * (legs.dip or 0))
						PutArm(ent, k, H.WristFor(palm, ang), ang, r * (s * 1) - f * 0.7, w * 0.95)
						if H.Curl then H.Curl(ent, k, { -10, -20, -14, w = w }) end
					end
				else
					local at = BoneAt(ent, B .. k .. "_UpperArm")
					if at then
						at = at:GetTranslation()
						-- flung out as the bad leg takes the weight
						local dip, move = legs.dip or 0, 1 - legs.still
						local swing = sin((legs.way + 0.05) * math.pi * 2) * move
						local p = at + r * (s * (5.5 + 6.5 * dip + 1.5 * move)) - UP * (19 - 4.5 * dip) + f * (2.5 + 6 * swing)
						PutArm(ent, k, p, H.PalmAngle(-UP * 0.8 + f * 0.35 + r * (s * (0.25 + 0.3 * dip)), r * -s - UP * 0.2 * dip), -f + r * (s * 0.6), w * 0.85)
						if H.Curl then H.Curl(ent, k, { -10 + 6 * dip, -18 + 8 * dip, -12, w = w }) end
					end
				end
			end
		end
	end
end

-- your eyes go down with every bad step
hook.Add("PostHGCalcView", "hg_limp", function(ply, view)
	local st = ply.hgLimp
	if not st or not view or not view.origin or not (hg.ThroughOwnEyes and hg.ThroughOwnEyes()) or CurTime() - st.at > 0.2 then return end
	st.eye = Near(st.eye or 0, (st.dip or 0) * st.on, 18, FrameTime())
	st.eyeRoll = Near(st.eyeRoll or 0, (st.roll or 0) * st.on, 14, FrameTime())
	view.origin = view.origin - UP * (1.9 * st.eye)
	view.angles = Angle(view.angles.p + 0.9 * st.eye, view.angles.y, view.angles.r + 1.7 * st.eyeRoll)
end)

concommand.Add("limp_pose_test", function(_, _, args)
	test = {}
	local side = args[2] == "L" and "l" or "r"
	local v = args[3] == "dislocated" and 0.5 or 1
	if args[1] == "legs" then test[side .. "leg"] = v elseif args[1] == "arms" then test[side .. "arm"] = v end
	hg.LimpTest = test
end)