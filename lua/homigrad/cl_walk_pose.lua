-- What the feet do on top of the walking animations: turning on the spot is done in
-- steps instead of sliding round, you lean into a corner, walking backwards sits back
-- with the feet feeling for the ground, and the slow walk (alt) is a crouched creep
-- with the hands left on whatever they hold. Nothing here plays an animation: it bends
-- the one that is playing. hg.WalkBody is called for every drawn player from
-- DrawPlayerRagdoll (fake/sh_render.lua), before the arms are put on what they hold.

hg = hg or {}

local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local sin, cos, abs, clamp = math.sin, math.cos, math.abs, math.Clamp
local cvOn = CreateClientConVar("hg_walk_pose", "1", true, false, "Steps while turning, leaning into corners, walking backwards and creeping", 0, 1)

local function Smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function Near(x, want, rate, dt) return x + (want - x) * (1 - math.exp(-rate * dt)) end

local function May(ent, ply)
	return ent == ply and cvOn:GetBool() and ply:Alive() and EyePos():DistToSqr(ply:GetPos()) < 6250000 and ply:IsOnGround() and ply:GetMoveType() == MOVETYPE_WALK
		and ply:WaterLevel() < 2 and not ply:InVehicle() and not IsValid(ply:GetNWEntity("FakeRagdoll"))
		and ply:GetNWString("hg_CustomAnim", "") == "" and ply:GetNWFloat("InLegKick", 0) <= CurTime()
		and not (ply.IsPlayingTaunt and ply:IsPlayingTaunt())
end

-- one foot of a turn on the spot: it stays where it was put down until the body has
-- turned too far away from it, then it is lifted round and put down again
local STEP = 0.36
-- up off the floor and down again, without a jerk at either end
local function Lift(u) return 16 * u * u * (1 - u) * (1 - u) end

local function State(ply, yaw)
	local st = ply.hgWalk
	if not st or CurTime() - st.seen > 0.3 or CurTime() < st.seen then
		st = { seen = CurTime(), yaw = yaw, rate = 0, back = 0, creep = 0, lean = 0, turn = 0, last = 0, w = 0, down = 0, step = 0, push = 0, fast = 0, low = 0, ahead = 0, aside = 0, speed = 0,
			L = { yaw = yaw, u = 1 }, R = { yaw = yaw, u = 1 } }
		ply.hgWalk = st
	end
	return st
end

local function Turning(st, yaw, standing, now, dt)
	for i = 1, 2 do
		local foot = i == 1 and st.L or st.R
		local other = i == 1 and st.R or st.L
		if not standing then
			foot.yaw, foot.u = yaw, 1
		elseif foot.u < 1 then
			foot.u = math.min(foot.u + dt / foot.len, 1)
			-- it is put down a little further on than the body is now: there is more to come
			foot.to = yaw + clamp(st.rate * 0.11, -26, 26)
			local k = Smooth(foot.u)
			foot.now = foot.from + math.AngleDifference(foot.to, foot.from) * k
			if foot.u >= 1 then foot.yaw = foot.to st.last = i st.put = now end
		else
			foot.now = foot.yaw
			local off = math.AngleDifference(yaw, foot.yaw)
			-- the inside foot goes first; never both at once
			local first = (off < 0) == (i == 2)
			local limit = abs(st.rate) < 8 and now - (st.put or 0) > 0.45 and 13 or first and 30 or 34
			if abs(off) > limit and other.u >= 1 and (st.last ~= i or now - (st.put or 0) > 0.12) then
				foot.u, foot.from = 0, foot.yaw
				-- a quick turn takes quick steps
				foot.len = STEP * clamp(1.12 - abs(st.rate) / 620, 0.42, 1)
			elseif abs(off) > 75 then
				-- whipped round: no leg can follow that
				foot.yaw = yaw - 75 * (off > 0 and 1 or -1)
				foot.now = foot.yaw
			end
		end
		foot.now = foot.now or yaw
	end
end

local function Think(ply)
	local frame = FrameNumber()
	local yaw = ply:EyeAngles().y
	local st = State(ply, yaw)
	if st.frame == frame then return st end
	st.frame = frame
	local now = CurTime()
	local dt = clamp(now - st.seen, 0, 0.1)
	st.seen = now
	-- (the first look at somebody: nothing is worked out yet, and the arms and feet ask for these)
	st.way, st.stride, st.speed = st.way or 0, st.stride or 30, st.speed or 0
	st.ahead, st.aside = st.ahead or 0, st.aside or 0
	if dt <= 0 then return st end

	local vel = ply:GetVelocity()
	local speed = vel:Length2D()
	local rate = clamp(math.AngleDifference(yaw, st.yaw) / dt, -720, 720)
	st.yaw = yaw
	st.rate = Near(st.rate, rate, 14, dt)
	st.speed = speed

	local flat = Angle(0, yaw, 0)
	local ahead, aside = 0, 0
	if speed > 12 then
		ahead, aside = vel:Dot(flat:Forward()) / speed, vel:Dot(flat:Right()) / speed
	end
	st.ahead, st.aside = Near(st.ahead or ahead, ahead, 9, dt), Near(st.aside or aside, aside, 9, dt)

	local crouch = ply:Crouching()
	local standing = speed < 14 -- crouched as well
	st.low = Near(st.low or 0, crouch and 1 or 0, 8, dt)
	st.w = Near(st.w, standing and 1 or 0, standing and 9 or 16, dt)
	Turning(st, yaw, standing, now, dt)

	local moves = Smooth((speed - 14) / 50)
	st.step = Near(st.step or 0, moves, 10, dt)
	-- sideways the hips and the feet turn part of the way to where it goes (backwards: away
	-- from it), and one foot passes in front of the other instead of through it
	local to = speed > 14 and math.deg(math.atan2(st.aside, st.ahead)) or 0
	if abs(to) > 105 then to = to - 180 * (to > 0 and 1 or -1) end
	st.square = Near(st.square or 0, clamp(to * -0.42, -36, 36) * moves * (1 - 0.35 * st.low), 6, dt)
	-- setting off you lean into it, stopping you lean back
	local along = vel:Dot(flat:Forward())
	st.push = Near(st.push or 0, clamp((along - (st.along or along)) / dt, -900, 900), 6, dt)
	st.along = along
	st.back = Near(st.back, crouch and 0 or moves * Smooth((-st.ahead - 0.25) / 0.5), 8, dt)
	st.fast = Near(st.fast or 0, Smooth((speed - 150) / 100), 6, dt)
	-- into the corner, as a bicycle does; the hips look where you go, the chest where you look
	st.lean = Near(st.lean, crouch and 0 or clamp(st.rate * speed * 0.00011, -9, 9) * (st.ahead < -0.3 and -0.6 or 1), 7, dt)
	st.turn = Near(st.turn, clamp(st.rate * 0.05, -14, 14) * moves, 9, dt)
	-- turning on the spot: the shoulders go first, and swing out a little when you stop
	do
		local want = clamp(st.rate * 0.05, -9, 9) * st.w
		local x, v = st.spin or 0, st.spinV or 0
		for _ = 1, 2 do
			v = v + ((want - x) * 80 - v * 16) * dt * 0.5
			x = x + v * dt * 0.5
		end
		st.spin, st.spinV = clamp(x, -20, 20), clamp(v, -400, 400)
	end
	-- the weight goes over the foot that stands (right = above zero)
	local over = ((st.L.u < 1 and Lift(st.L.u) or 0) - (st.R.u < 1 and Lift(st.R.u) or 0)) * st.w
	st.over = Near(st.over or 0, over, 11, dt)
	local creep = hg.WalkCreeps and hg.WalkCreeps(ply, speed) or false
	st.creep = Near(st.creep, creep and 1 or 0, 7, dt)
	-- the way it has gone, for the steps of the creep: they keep to the ground covered
	st.stride = 30 + 24 * math.min(speed / 55, 1.1)
	st.way = ((st.way or 0) + speed * dt / st.stride) % 1
	return st
end

local feet = { L = {}, R = {} }
local function Feet(ent)
	for side, foot in pairs(feet) do
		local b = ent:LookupBone(B .. side .. "_Foot")
		local m = b and ent:GetBoneMatrix(b)
		if not m then return end
		foot.bone, foot.pos, foot.ang = b, m:GetTranslation(), m:GetAngles()
	end
	return true
end

local function SetFoot(ent, side, pos, ang, f, r, out)
	local foot = feet[side]
	hg.ReachLimb(ent, B .. side .. "_Thigh", B .. side .. "_Calf", B .. side .. "_Foot", pos, f + r * out, 0.995)
	local m = ent:GetBoneMatrix(foot.bone)
	if not m then return end
	m:SetAngles(ang)
	hg.bone_apply_matrix(ent, foot.bone, m)
end

-- the arms, when there is nothing in them (what is held is put back into the hands after
-- this). ahead: degrees the arm goes forward, out: away from the body, elbow: how far it bends
local function Arm(ent, side, f, r, ahead, out, elbow, yaw)
	local T = hg.PoseTools
	local s = side == "R" and 1 or -1
	local shoulder = T.PosOf(ent, B .. side .. "_UpperArm")
	if not shoulder then return end
	T.TurnBone(ent, B .. side .. "_UpperArm", shoulder, r, ahead, yaw or 0, vector_origin, false, f, -out * s)
	local at = T.PosOf(ent, B .. side .. "_Forearm")
	if at and elbow ~= 0 then T.TurnBone(ent, B .. side .. "_Forearm", at, r, elbow, 0, vector_origin) end
end

-- Sneaking: both hands are carried in front of the chest, open and ready, the elbows down.
-- They feel the way: each comes forward and up with the other leg. fwd: 1 the left foot in front
local function Sneak(ent, side, f, r, fwd, breath, w)
	local T = hg.PoseTools
	local s = side == "R" and 1 or -1
	local shoulder, hand = T.PosOf(ent, B .. side .. "_UpperArm"), T.PosOf(ent, B .. side .. "_Hand")
	if not shoulder or not hand then return end
	local swing = fwd * s
	local lead = side == "R" and 1 or 0
	local want = shoulder + f * (6.5 + 2.5 * lead + 4 * swing) - r * (s * (0.5 + 0.8 * swing)) - UP * (14 - 3 * lead - 2.2 * swing - 0.5 * breath)
	hg.ReachLimb(ent, B .. side .. "_UpperArm", B .. side .. "_Forearm", B .. side .. "_Hand", LerpVector(w, hand, want), r * (s * 0.75) - UP - f * 0.45, 0.97)
end

-- The same out of your own eyes: they are held up in front of you where you can see them, feel
-- ahead one after the other and draw back again as the foot is put down
local LOOSE = { -9, -15, -11, w = 1 }
local function SneakOwn(ent, ply, side, f, r, st, breath, w)
	local kit, H = hg.LimpKit, hg.FracHands
	local T = hg.PoseTools
	local shoulder = T.PosOf(ent, B .. side .. "_UpperArm")
	if not kit or not H or not shoulder then return end
	local s = side == "R" and 1 or -1
	local round = st.way * math.pi * 2
	local moves = clamp((st.speed - 8) / 20, 0, 1)
	-- out quickly, back slowly
	local swing = (cos(round) * s + 0.22 * sin(round * 2)) * moves
	local look = Angle(clamp(ply:EyeAngles().p, -55, 60) * 0.8, ply:EyeAngles().y, 0)
	local vf, vu = look:Forward(), look:Up()
	local feel = sin(CurTime() * 2.3 + s * 1.4) * 0.35
	local at = LerpVector(0.5, shoulder, T.PosOf(ent, B .. (side == "R" and "L" or "R") .. "_UpperArm") or shoulder) + r * (s * (6.6 - 0.9 * swing + feel))
	at = at + vf * (13.5 + 3.6 * swing + (side == "R" and 0.9 or 0)) + vu * (-4.2 + 1.9 * swing + 0.45 * breath + feel * 0.6)
	local ang = H.PalmAngle(vf + vu * (0.42 + 0.2 * swing) - r * (s * 0.3), -vu * 0.9 + vf * (0.35 + 0.25 * swing) - r * (s * 0.25))
	kit.PutArm(ent, side, H.WristFor and H.WristFor(at, ang) or at, ang, r * (s * 0.8) - UP - f * 0.3, w)
	LOOSE.w = w
	if H.Curl then H.Curl(ent, side, LOOSE) end
end

-- nothing in the hands and nothing else doing something with them
local function FreeArms(ply)
	local wep = ply:GetActiveWeapon()
	if ply.fracItem or ply.hgPut then return false end
	return not IsValid(wep) or wep:GetClass() == "weapon_hands_sh" and not (wep.GetFists and wep:GetFists()) and not (wep.GetCarrying and IsValid(wep:GetCarrying()))
end

-- bunnyhopping: one knee drawn up in front, the other leg left behind, changed over with
-- every hop; the body leans into the strafe
local function InAir(ent, ply)
	local at = ply.hgHopAt
	local w = ply.hgHopW or 0
	local on = at and CurTime() - at < 1.2 and ply:Alive() and not ply:IsOnGround() and ply:GetMoveType() == MOVETYPE_WALK and not IsValid(ply:GetNWEntity("FakeRagdoll"))
	if not on and w < 0.01 then return end
	if ply.hgHopFrame ~= FrameNumber() then
		ply.hgHopFrame = FrameNumber()
		w = Near(w, on and 1 or 0, on and 11 or 20, math.min(FrameTime(), 0.05))
		ply.hgHopW = w
	end
	if ent ~= ply or not cvOn:GetBool() or EyePos():DistToSqr(ply:GetPos()) > 6250000 then return end
	local T = hg.PoseTools
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	local vel = ply:GetVelocity()
	local run = math.max(ply:GetRunSpeed(), 200)
	local aside = clamp(vel:Dot(r) / run, -1.2, 1.2)
	local rising = clamp(vel.z / 200, -1, 1)
	local own = ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes()
	local odd = ply:GetNWInt("hgBhopSeq", 0) % 2 == 0
	if not own then
		local waist = T.PosOf(ent, B .. "Spine1")
		if waist then T.TurnBone(ent, B .. "Spine1", waist, r, -9 * w, (odd and 8 or -8) * w, vector_origin, false, f, aside * 13 * w) end
		local neck = T.PosOf(ent, B .. "Neck1")
		if neck then T.TurnBone(ent, B .. "Neck1", neck, r, 8 * w, (odd and -8 or 8) * w, vector_origin, false, f, -aside * 10 * w) end
		if FreeArms(ply) then
			Arm(ent, odd and "R" or "L", f, r, 34 * w, 22 * w, 40 * w)
			Arm(ent, odd and "L" or "R", f, r, -30 * w, 30 * w, 34 * w)
		end
	end
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local lead = (side == "L") == odd
		local hip = T.PosOf(ent, B .. side .. "_Thigh")
		if hip then
			-- drawn up on the way up, reaching for the ground on the way down
			T.TurnBone(ent, B .. side .. "_Thigh", hip, r, (lead and 30 + 12 * rising or -12 + 4 * rising) * w, 0, vector_origin, false, f, aside * 7 * w)
			local knee = T.PosOf(ent, B .. side .. "_Calf")
			if knee then T.TurnBone(ent, B .. side .. "_Calf", knee, r, (lead and -34 - 20 * rising or -46 - 16 * rising) * w, 0, vector_origin) end
		end
	end
end

-- an ordinary jump: the arms are thrown up with it and the back stretches, coming down they
-- go out to the sides and the legs reach for the ground; it is taken with the knees (Landed)
local function Jumping(ent, ply)
	local J = ply.hgJump
	local ground = ply:IsOnGround()
	if ground and not J then return end
	if not J then J = { w = 0, up = 0, seen = CurTime(), from = CurTime() } ply.hgJump = J end
	local now = CurTime()
	if J.frame ~= FrameNumber() then
		J.frame = FrameNumber()
		local dt = clamp(now - J.seen, 0, 0.12)
		J.seen = now
		local on = not ground and ply:Alive() and ply:GetMoveType() == MOVETYPE_WALK and ply:WaterLevel() < 2 and not IsValid(ply:GetNWEntity("FakeRagdoll"))
			and not (ply.hgHopAt and now - ply.hgHopAt < 1.2) and not ply.hgVaultPose and not ply:InVehicle()
		if on then
			local vz = ply:GetVelocity().z
			J.fall = math.max(-vz, 0)
			J.up = Near(J.up, clamp(vz / 115, -1, 1), 14, dt)
			J.air = (J.air or 0) + dt
		elseif ground and (J.air or 0) > 0.12 then
			-- how hard it was: a hop off the kerb is nothing, two metres go into the knees
			J.landAt, J.pow, J.air = now, clamp(((J.fall or 0) - 60) / 330, 0.15, 1), 0
		else J.air = 0 end
		J.w = Near(J.w, on and (J.air or 0) > 0.03 and 1 or 0, on and 15 or 16, dt)
		if ground and J.w < 0.01 and now - (J.landAt or 0) > 0.7 then ply.hgJump = nil return end
	end
	local w = J.w
	if w < 0.01 or ent ~= ply or not cvOn:GetBool() or EyePos():DistToSqr(ply:GetPos()) > 6250000 then return end
	if ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes() then return end
	local T = hg.PoseTools
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	local up, down = clamp(J.up, 0, 1), clamp(-J.up, 0, 1)
	local waist = T.PosOf(ent, B .. "Spine1")
	if waist then T.TurnBone(ent, B .. "Spine1", waist, r, (5 * up - 9 * down) * w, 0, vector_origin) end
	local chest = T.PosOf(ent, B .. "Spine2")
	if chest then T.TurnBone(ent, B .. "Spine2", chest, r, (4 * up - 5 * down) * w, 0, vector_origin) end
	local neck = T.PosOf(ent, B .. "Neck1")
	if neck then T.TurnBone(ent, B .. "Neck1", neck, r, (-4 * up + 3 * down) * w, 0, vector_origin) end
	if FreeArms(ply) then
		for i = 1, 2 do
			local side, s = i == 1 and "R" or "L", i == 1 and 1 or -1
			local shoulder, hand = T.PosOf(ent, B .. side .. "_UpperArm"), T.PosOf(ent, B .. side .. "_Hand")
			if shoulder and hand then
				-- up: thrown forward and high, the right one a little behind; down: spread out for balance
				local rise = shoulder + f * (i == 1 and 15 or 18) + r * (s * 4) + UP * (i == 1 and -1 or 5)
				local spread = shoulder + f * 4 + r * (s * 17) - UP * (i == 1 and 7 or 4)
				local k = clamp(0.5 - J.up * 0.9, 0, 1)
				local want = LerpVector(k, rise, spread) + (f * 4 - UP * 3) * (sin(k * math.pi))
				hg.ReachLimb(ent, B .. side .. "_UpperArm", B .. side .. "_Forearm", B .. side .. "_Hand", LerpVector(w, hand, want), r * (s * 0.8) - UP - f * 0.4, 0.97)
			end
		end
	end
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local hip = T.PosOf(ent, B .. side .. "_Thigh")
		if hip and down > 0.02 then
			T.TurnBone(ent, B .. side .. "_Thigh", hip, r, -9 * down * w, 0, vector_origin)
			local knee = T.PosOf(ent, B .. side .. "_Calf")
			if knee then T.TurnBone(ent, B .. side .. "_Calf", knee, r, 13 * down * w, 0, vector_origin) end
		end
	end
end

-- the landing: down at once, up again slowly. 0-1
local function Landed(ply)
	local J = ply.hgJump
	local t = J and J.landAt and CurTime() - J.landAt
	if not t or t > 0.6 or t < 0 then return 0 end
	return (t < 0.09 and Smooth(t / 0.09) or 1 - Smooth((t - 0.09) / 0.45)) * J.pow
end

-- What the body does with every step, read off the feet of the animation that plays, so it
-- can never be out of time with them. p: 1 the left foot in front, -1 the right one;
-- q: 1 all the weight on the left leg, -1 on the right one
local function Gait(st, f)
	local d = (feet.L.pos - feet.R.pos):Dot(f)
	local now = CurTime()
	local dt = now - (st.gaitAt or 0)
	local p = clamp(d / Lerp(st.fast or 0, 23, 33), -1, 1)
	if dt > 0.2 or dt < 0 then st.p, st.q, st.gaitAt = p, 0, now
	elseif dt > 0 then
		local was = st.p
		st.p, st.gaitAt = Near(st.p, p, 30, dt), now
		st.q = Near(st.q, clamp((was - st.p) / dt / Lerp(st.fast or 0, 4.5, 9), -1, 1), 13, dt)
	end
	-- sideways the legs cross and there is little to swing
	local g = st.step * (0.35 + 0.65 * abs(st.ahead or 0)) * (1 - st.creep)
	return st.p, st.q, g
end

local Slouch -- (below)
-- the more people walk about in front of you, the nearer they have to be for all of this
local count, counted, reach = 0, 0, 1200
local function Seen(ply)
	local frame = FrameNumber()
	if counted ~= frame then
		reach = Lerp(0.1, reach, clamp(1200 - math.max(count - 6, 0) * 80, 420, 1200))
		counted, count = frame, 0
	end
	local d = EyePos():Distance(ply:GetPos())
	if d > reach then return 0 end
	count = count + 1
	return clamp((reach - d) / (reach * 0.2), 0, 1)
end

-- Out of breath: the back is bent and heaves with every breath, the shoulders hang forward and
-- go up and down, the head droops and comes up for air; empty arms dangle. Walking it sways
-- over the leg that stands
function Slouch(ent, ply)
	local st = ply.hgWinded
	local want = ply:GetNWFloat("hg_Winded", 0)
	if want <= 0 and not st then return end
	if ent ~= ply or IsValid(ply:GetNWEntity("FakeRagdoll")) or ply:InVehicle() then ply.hgWinded = nil return end
	local now = CurTime()
	if not st then st = { at = now, w = 0, way = math.Rand(0, 6), swing = 0 } ply.hgWinded = st end
	if st.frame ~= FrameNumber() then
		st.frame = FrameNumber()
		local dt = clamp(now - st.at, 0, 0.1)
		st.at = now
		local speed = ply:GetVelocity():Length2D()
		-- (somebody who runs or fights pulls themself together)
		local busy = speed > 230 or not ply:IsOnGround() or ply:GetNWFloat("InLegKick", 0) > now
		st.w = Near(st.w, busy and want * 0.3 or want, 2.2, dt)
		st.way = st.way + dt * (4.2 + 2.6 * st.w)
		st.step = Near(st.step or 0, clamp(speed / 90, 0, 1), 5, dt)
		st.swing = st.swing + dt * clamp(speed * 0.062, 0, 9)
	end
	local w = st.w
	if w < 0.02 then if want <= 0 then ply.hgWinded = nil end return end
	if ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes() then return end
	local T = hg.PoseTools
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	-- in is quicker than out
	local breath = sin(st.way + 0.5 * sin(st.way))
	local free = FreeArms(ply)
	local k = w * (free and 1 or 0.55)
	local side = sin(st.swing) * st.step * w
	local at = T.PosOf(ent, B .. "Spine1")
	if at then T.TurnBone(ent, B .. "Spine1", at, r, -11 * k + 1.6 * breath * w, side * 4, r * (side * 0.9), false, f, side * 3.4) end
	at = T.PosOf(ent, B .. "Spine2")
	if at then T.TurnBone(ent, B .. "Spine2", at, r, -10 * k + 3.4 * breath * w, -side * 3, UP * (0.5 * breath * w), false, f, side * 1.6) end
	at = T.PosOf(ent, B .. "Neck1")
	if at then T.TurnBone(ent, B .. "Neck1", at, r, (free and 6 or 11) * k + (2.5 * breath - 1.5) * w, -side * 2, vector_origin, false, f, -side * 3) end
	if free then
		-- the shoulders come up with the breath, the arms hang straight down in front of them
		for i, s in ipairs({ "L", "R" }) do
			local lag = sin(st.swing - 0.9) * st.step * (i == 1 and 1 or -1)
			Arm(ent, s, f, r, (7 + 5 * lag + 1.5 * breath) * w, (2 + breath) * w, (9 - 3 * breath) * w)
		end
	end
end

-- the hips and the back, before the hands are put on what they hold
function hg.WalkBody(ent, ply)
	if not hg.PoseTools then return end
	if ply.hgHopAt then InAir(ent, ply) end
	if ply.hgJump or not ply:IsOnGround() then Jumping(ent, ply) end
	Slouch(ent, ply)
	if hg.Limping and hg.Limping(ply) then return end -- (cl_limp_pose.lua)
	if not May(ent, ply) then return end
	local st = Think(ply)
	local own = ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes()
	st.own = own
	if not Feet(ent) then return end
	local T = hg.PoseTools
	local pelvis = T.PosOf(ent, B .. "Pelvis")
	if not pelvis then return end
	local origin = ply:GetPos()
	-- the body is drawn a little behind your eyes as you turn
	local body = ply:GetRenderAngles()
	body = body and body.y or st.yaw
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	st.posed = nil

	local square = (st.square or 0) * (1 - st.creep)
	local busy = abs(square) > 0.4 or st.creep > 0.02 or st.back > 0.02 or abs(st.lean) > 0.25 or abs(st.turn) > 0.4
	local steps = st.w > 0.05 and (abs(math.AngleDifference(body, st.L.now or body)) > 1.5 or abs(math.AngleDifference(body, st.R.now or body)) > 1.5 or st.L.u < 1 or st.R.u < 1)
	local spin, over = st.spin or 0, st.over or 0
	local twisting = abs(spin) > 0.4 or abs(over) > 0.03
	-- (your own camera sits on this body: your walk is in the view already)
	local gaits = not own and (st.step > 0.03 or abs(st.push or 0) > 40)
	local seen = gaits and Seen(ply) or 0
	if seen <= 0 then gaits = false end
	local land = not own and Landed(ply) or 0
	if not busy and not steps and not twisting and not gaits and land < 0.01 then return end
	st.posed = true

	-- how far each leg is stretched in the animation itself
	for side, foot in pairs(feet) do
		local hip = T.PosOf(ent, B .. side .. "_Thigh")
		foot.long = hip and hip:Distance(foot.pos) or 0
	end

	-- how far the hips go down, and forward or back
	local creep, back = st.creep, st.back
	local down = 2.6 * creep - 0.5 * back
	local lift = 0
	if steps then
		for _, side in ipairs({ "L", "R" }) do
			local u = st[side].u
			if u < 1 then lift = math.max(lift, Lift(u)) end
		end
		-- (hardly: hips that sink as the foot comes up make the knee stick out like a hen's)
		down = down + 0.45 * lift * st.w
	end
	-- the hips stay between the feet while the head is already round
	local hips = 0
	if steps then
		local a = math.AngleDifference(st.L.now, body) + math.AngleDifference(st.R.now, body)
		hips = clamp(a * 0.5 * 0.55, -28, 28) * st.w
	end
	hips = hips + st.turn * 0.5 + st.aside * -10 * creep + square
	-- Creeping: all the weight goes over one leg before the other one is put forward, up over the
	-- one that stands and down between them; the hip of the front foot goes with it
	local walks = creep * clamp((st.speed - 8) / 20, 0, 1)
	local round = st.way * math.pi * 2
	local sway = -cos(round - 1.85) * 2.1 * walks + over * 1.15
	down = down - (cos(round * 2 - 3.7) * 1.1 - 0.2) * walks
	hips = hips - cos(round) * 7 * walks
	-- walking and running
	local p, q, g, low, free = 0, 0, 0, st.low or 0, not own and FreeArms(ply)
	local fast, nod, gswing = st.fast, 0, 0
	if gaits then
		p, q, g = Gait(st, f)
		g = g * seen
		-- up over the leg that stands, down when both are apart
		-- (all of this only a little: the animation walks well by itself, and hips that go
		-- down with every step make bent knees)
		down = down + (0.4 + 0.5 * fast) * (abs(p) - 0.7) * g
		hips = hips - p * (3.2 + 2 * fast - 0.8 * low) * g
		sway = sway - q * (0.7 + 0.3 * low - 0.2 * fast) * g
		-- (with both hands on something the shoulders can only go so far)
		gswing = p * (5 + 4 * fast) * g * (free and 1 or 0.7)
		nod = -clamp((st.push or 0) * 0.01, -4.5, 4.5) * seen - (0.7 + 0.8 * fast) * g * (st.ahead or 0) + (abs(p) - 0.5) * 0.8 * g
	end
	down = down + 7.5 * land
	nod = nod - 11 * land
	-- slow breath, a little deeper bent down like this
	local breath = sin(CurTime() * 1.7 + ply:EntIndex()) * creep
	-- (turning about the right hand side: below zero is forward, toes down)
	-- (with a gun up only a little: it stays before the eyes, and the shoulder has to stay behind it)
	local bent = free and 1 or 0.4
	local pitch = -17 * bent * creep + (2 + 2 * st.fast) * back + nod
	if own then
		-- your camera sits on this body: only what is below it moves
		T.TurnBone(ent, B .. "Pelvis", pelvis, f, 0, hips * 0.5, UP * -(down * 0.35))
		local waist = T.PosOf(ent, B .. "Spine1")
		if waist then T.TurnBone(ent, B .. "Spine1", waist, f, 0, -hips * 0.5, UP * (down * 0.35)) end
		st.eyeSway, st.eyeDown, st.eyeAt = sway * creep, (down + 1.4 * creep) * creep, FrameNumber()
		if creep > 0.02 and FreeArms(ply) then
			for _, side in ipairs({ "L", "R" }) do SneakOwn(ent, ply, side, f, r, st, breath, creep) end
		end
	else
		T.TurnBone(ent, B .. "Pelvis", pelvis, r, pitch * 0.5, hips, UP * -down + r * (st.lean * 0.12 + sway) + f * (2.2 * bent * creep), false, f, st.lean * 0.6 + spin * 0.1 - sway * 0.9)
		local waist = T.PosOf(ent, B .. "Spine1")
		-- creeping: the back is bent forward from the hips, the shoulders swing against them
		local swing = cos(round) * 13 * walks + spin * 0.75 + gswing
		if waist then T.TurnBone(ent, B .. "Spine1", waist, r, pitch, -hips * 0.6 + swing, vector_origin, false, f, st.lean * 0.4 + sway * 1.3) end
		local chest = T.PosOf(ent, B .. "Spine2")
		if chest then T.TurnBone(ent, B .. "Spine2", chest, r, -10 * bent * creep + breath * 1.1, -hips * 0.4 + swing * 0.25, vector_origin) end
		local neck = T.PosOf(ent, B .. "Neck1")
		-- the head stays up and level, and it looks into the turn first; creeping, it keeps
		-- looking about, slowly, one side and then the other
		local look = (sin(CurTime() * 0.83 + ply:EntIndex()) * 11 + sin(CurTime() * 0.31) * 6) * creep
		if neck then T.TurnBone(ent, B .. "Neck1", neck, r, -pitch * 1.4 + 5 * bent * creep - breath * 0.8, st.turn * 0.35 + spin * 0.3 - swing * 1.1 + look, vector_origin, false, f, -st.lean * 0.7 - sway * 0.5) end
		if land > 0.02 and free then
			Arm(ent, "L", f, r, 10 * land, 15 * land, 20 * land)
			Arm(ent, "R", f, r, 4 * land, 17 * land, 20 * land)
		end
		if gaits and g > 0.02 and free then
			-- each arm goes with the other leg; the one that comes forward bends, the one that
			-- goes back is let hang. Crouched they are carried a little up and out
			local far = Lerp(low, 5, 7)
			local bend = 2.5 + 7 * low + 3 * fast
			Arm(ent, "L", f, r, (-p * far + 5 * low) * g, (1.4 + 3.6 * low) * g, (bend - p * (bend * 0.9)) * g, -spin * 0.4)
			Arm(ent, "R", f, r, (p * far + 5 * low) * g, (1.4 + 3.6 * low) * g, (bend + p * (bend * 0.9)) * g, -spin * 0.4)
		elseif twisting and free and creep < 0.98 then
			local trail = clamp(spin * 0.9, -9, 9) -- they hang after the body as it turns
			-- and swing against the foot that is just being put round, like in walking
			local still = 1 - creep
			local step = over * 7 * still * (1 - 0.6 * (st.low or 0))
			Arm(ent, "L", f, r, -step, abs(trail) * 0.35 * still, abs(trail) * 0.5 * still + abs(step) * 0.7, -trail)
			Arm(ent, "R", f, r, step, abs(trail) * 0.35 * still, abs(trail) * 0.5 * still + abs(step) * 0.7, -trail)
		end
		if creep > 0.02 and free then
			local fwd = cos(round) * walks
			Sneak(ent, "L", f, r, fwd, breath, creep)
			Sneak(ent, "R", f, r, fwd, breath, creep)
		end
	end

	-- the legs again: the hips have moved and the feet have their own places
	for side, foot in pairs(feet) do
		local s = side == "R" and 1 or -1
		local mine = st[side]
		local pos, ang = Vector(foot.pos), Angle(foot.ang)
		local bend = 0.25 * s
		local face, side2 = f, r
		if abs(square) > 0.4 then
			local turn = Angle(0, square, 0)
			local home = r * (s * 4.4)
			local now = Vector(home)
			now:Rotate(turn)
			pos:Add(now - home + r * (s * 0.02 * abs(square)))
			ang:RotateAroundAxis(UP, square)
			face, side2 = Angle(0, flat.y + square * 0.9, 0):Forward(), Angle(0, flat.y + square * 0.9, 0):Right()
		end
		if steps then
			local off = math.AngleDifference(mine.now, body) * st.w
			local rel = pos - origin
			rel:Rotate(Angle(0, off, 0))
			pos = origin + rel
			ang:RotateAroundAxis(UP, off)
			-- the knee goes where its own toes go, not where the eyes look
			local own = Angle(0, body + off * 0.85, 0)
			face, side2 = own:Forward(), own:Right()
			if mine.u < 1 then
				local h = Lift(mine.u) * (1 - 0.3 * (st.low or 0)) * st.w
				local quick = clamp(abs(st.rate) / 400, 0, 1)
				pos.z = pos.z + (1.3 + 1.1 * quick) * h
				-- round the other foot, not through it
				pos:Add(side2 * (s * 1.3 * h))
				-- the heel comes up first and the toes are down last
				ang:RotateAroundAxis(side2, (-15 * Lift(clamp(mine.u * 1.5, 0, 1)) + 6 * Lift(clamp(mine.u * 1.6 - 0.6, 0, 1))) * st.w)
			end
		end
		if creep > 0.02 and st.speed > 8 then
			-- The feet go one in front of the other. The heel peels off the floor first, the foot
			-- passes low and close, waits just above the ground, and is set down ball first, the
			-- heel after it. A foot on the ground goes back just as fast as you go forward
			local u = (st.way + (side == "R" and 0.5 or 0)) % 1
			local dir = f * st.ahead + r * st.aside
			local half = st.stride * 0.3
			local x, z, tip
			if u < 0.6 then
				local k = u / 0.6
				x, z = half - 2 * half * k, 0
				tip = 9 * (1 - Smooth(k / 0.16)) + 27 * Smooth((k - 0.62) / 0.38)
			else
				local k = (u - 0.6) / 0.4
				local there = Smooth(k / 0.92)
				x, z = -half + 2 * half * there, 4.6 * sin(clamp(k / 0.8, 0, 1) * math.pi) ^ 0.9 + 1.1 * Smooth(k / 0.6) * (1 - Smooth((k - 0.8) / 0.2))
				tip = 27 * (1 - Smooth(k / 0.5)) + 9 * Smooth((k - 0.5) / 0.4)
			end
			-- (it turns over the ball: the ankle comes up with the heel)
			z = z + 5.5 * sin(math.rad(tip))
			local want = origin + dir * x + r * (s * 2.7) + UP * (3.6 + z)
			-- on the ground that is really there (stairs, slopes)
			local tr = util.TraceLine({ start = want + UP * (16 - z), endpos = want - UP * (22 + z), filter = ply, mask = MASK_PLAYERSOLID })
			local floor = tr.Hit and not tr.StartSolid and clamp(tr.HitPos.z - origin.z, -14, 14) or 0
			mine.floor = Lerp(0.25, mine.floor or floor, floor)
			-- (cl_stairs_pose.lua puts them there itself)
			local own = ply.hgStairs
			want.z = want.z + mine.floor * (1 - (own and own.weight or 0))
			pos = LerpVector(creep, pos, want)
			ang:RotateAroundAxis(r, -tip * creep)
			bend = Lerp(creep, bend, 0.09 * s)
		elseif back > 0.02 then
			-- the toes come down first and the heel after them
			local high = clamp((foot.pos.z - origin.z - 5) / 6, 0, 1)
			ang:RotateAroundAxis(r, -9 * high * back)
			pos.z = pos.z + (0.4 + 0.8 * st.fast) * high * back
			pos:Add(r * (s * 1.1 * back))
		end
		foot.to, foot.turn, foot.face, foot.side, foot.bend = pos, ang, face, side2, bend
	end

	-- a leg that stands is as straight as the animation has it: with the feet drawn together
	-- under them the hips come up, or both knees would give at every turn
	if steps and not own then
		local need
		for side, foot in pairs(feet) do
			local hip = st[side].u >= 1 and T.PosOf(ent, B .. side .. "_Thigh")
			if hip then
				local d = hip - foot.to
				local flat2 = d.x * d.x + d.y * d.y
				local up = math.sqrt(math.max(foot.long * foot.long - flat2, 1)) - d.z
				need = need and math.min(need, up) or up
			end
		end
		if st.roseAt ~= FrameNumber() then
			st.roseAt = FrameNumber()
			st.rose = Near(st.rose or 0, clamp(need or 0, -2, 2.5) * st.w, 14, math.min(FrameTime(), 0.05))
		end
		if abs(st.rose) > 0.03 then T.TurnBone(ent, B .. "Pelvis", pelvis, r, 0, 0, UP * st.rose) end
	else st.rose = 0 end

	for side, foot in pairs(feet) do SetFoot(ent, side, foot.to, foot.turn, foot.face, foot.side, foot.bend) end
end

-- creeping seen from your own eyes: down into every step and over the foot that stands
hook.Add("PostHGCalcView", "hg_walk_creep", function(ply, view)
	local st = ply.hgWalk
	if not st or not view or not view.origin or not (hg.ThroughOwnEyes and hg.ThroughOwnEyes()) then return end
	local dt = math.min(FrameTime(), 0.1)
	local on = (st.eyeAt or 0) >= FrameNumber() - 2
	st.vSway = Near(st.vSway or 0, on and st.eyeSway or 0, 10, dt)
	st.vDown = Near(st.vDown or 0, on and st.eyeDown or 0, 10, dt)
	if abs(st.vSway) + abs(st.vDown) < 0.01 then return end
	local a = view.angles
	view.origin = view.origin + Angle(0, a.y, 0):Right() * (st.vSway * 0.75) - UP * (st.vDown * 0.8)
	view.angles = Angle(a.p + 0.35 * st.vDown, a.y, a.r + 0.75 * st.vSway)
end)
