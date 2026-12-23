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
local STEP = 0.26

local function State(ply, yaw)
	local st = ply.hgWalk
	if not st or CurTime() - st.seen > 0.3 or CurTime() < st.seen then
		st = { seen = CurTime(), yaw = yaw, rate = 0, back = 0, creep = 0, lean = 0, turn = 0, last = 0, w = 0, down = 0,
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
			foot.to = yaw + clamp(st.rate * 0.1, -24, 24)
			foot.now = foot.from + math.AngleDifference(foot.to, foot.from) * Smooth(foot.u)
			if foot.u >= 1 then foot.yaw = foot.to st.last = i st.put = now end
		else
			foot.now = foot.yaw
			local off = math.AngleDifference(yaw, foot.yaw)
			-- the inside foot goes first; never both at once
			local first = (off < 0) == (i == 2)
			local limit = abs(st.rate) < 8 and now - (st.put or 0) > 0.35 and 9 or first and 26 or 38
			if abs(off) > limit and other.u >= 1 and (st.last ~= i or now - (st.put or 0) > 0.12) then
				foot.u, foot.from = 0, foot.yaw
				-- a quick turn takes quick steps
				foot.len = STEP * clamp(1.15 - abs(st.rate) / 700, 0.5, 1)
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
	local standing = speed < 14 and not crouch
	st.w = Near(st.w, standing and 1 or 0, standing and 9 or 16, dt)
	Turning(st, yaw, standing, now, dt)

	local moves = Smooth((speed - 14) / 50)
	st.back = Near(st.back, crouch and 0 or moves * Smooth((-st.ahead - 0.25) / 0.5), 8, dt)
	st.fast = Near(st.fast or 0, Smooth((speed - 150) / 100), 6, dt)
	-- into the corner, as a bicycle does; the hips look where you go, the chest where you look
	st.lean = Near(st.lean, crouch and 0 or clamp(st.rate * speed * 0.00011, -9, 9) * (st.ahead < -0.3 and -0.6 or 1), 7, dt)
	st.turn = Near(st.turn, clamp(st.rate * 0.05, -14, 14) * moves, 9, dt)
	local creep = hg.WalkCreeps and hg.WalkCreeps(ply, speed) or false
	st.creep = Near(st.creep, creep and 1 or 0, 7, dt)
	-- the way it has gone, for the steps of the creep: they keep to the ground covered
	st.way = ((st.way or 0) + speed * dt / 58) % 1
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

-- the hips and the back, before the hands are put on what they hold
function hg.WalkBody(ent, ply)
	if not hg.PoseTools or not May(ent, ply) then return end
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

	local busy = st.creep > 0.02 or st.back > 0.02 or abs(st.lean) > 0.25 or abs(st.turn) > 0.4
	local steps = st.w > 0.05 and (abs(math.AngleDifference(body, st.L.now or body)) > 1.5 or abs(math.AngleDifference(body, st.R.now or body)) > 1.5 or st.L.u < 1 or st.R.u < 1)
	if not busy and not steps then return end
	st.posed = true

	-- how far the hips go down, and forward or back
	local creep, back = st.creep, st.back
	local down = 5.2 * creep + (1.6 + 1.2 * st.fast) * back
	local lift = 0
	if steps then
		for _, side in ipairs({ "L", "R" }) do
			local u = st[side].u
			if u < 1 then lift = math.max(lift, sin(u * math.pi)) end
		end
		down = down + 0.7 * lift * st.w
	end
	-- the hips stay between the feet while the head is already round
	local hips = 0
	if steps then
		local a = math.AngleDifference(st.L.now, body) + math.AngleDifference(st.R.now, body)
		hips = clamp(a * 0.5 * 0.55, -28, 28) * st.w
	end
	hips = hips + st.turn * 0.5 + st.aside * -10 * creep
	-- (turning about the right hand side: below zero is forward, toes down)
	local pitch = -7 * creep + (3.5 + 3 * st.fast) * back
	if own then
		-- your camera sits on this body: only what is below it moves
		T.TurnBone(ent, B .. "Pelvis", pelvis, f, 0, hips * 0.5, UP * -(down * 0.35))
		local waist = T.PosOf(ent, B .. "Spine1")
		if waist then T.TurnBone(ent, B .. "Spine1", waist, f, 0, -hips * 0.5, UP * (down * 0.35)) end
	else
		T.TurnBone(ent, B .. "Pelvis", pelvis, r, pitch * 0.5, hips, UP * -down + r * (st.lean * 0.12), false, f, st.lean * 0.6)
		local waist = T.PosOf(ent, B .. "Spine1")
		-- creeping: the chest comes over the knees and the shoulders swing against the hips
		local swing = sin(st.way * math.pi * 2) * 5 * creep
		if waist then T.TurnBone(ent, B .. "Spine1", waist, r, pitch, -hips * 0.6 + swing, vector_origin, false, f, st.lean * 0.4) end
		local chest = T.PosOf(ent, B .. "Spine2")
		if chest then T.TurnBone(ent, B .. "Spine2", chest, r, -9 * creep, -hips * 0.4 - swing * 0.4, vector_origin) end
		local neck = T.PosOf(ent, B .. "Neck1")
		-- the head stays up and level, and it looks into the turn first
		if neck then T.TurnBone(ent, B .. "Neck1", neck, r, -pitch * 1.4 + 9 * creep, st.turn * 0.35, vector_origin, false, f, -st.lean * 0.7) end
	end

	-- the legs again: the hips have moved and the feet have their own places
	for side, foot in pairs(feet) do
		local s = side == "R" and 1 or -1
		local mine = st[side]
		local pos, ang = Vector(foot.pos), Angle(foot.ang)
		local bend = 0.25 * s
		if steps then
			local off = math.AngleDifference(mine.now, body) * st.w
			local rel = pos - origin
			rel:Rotate(Angle(0, off, 0))
			pos = origin + rel
			ang:RotateAroundAxis(UP, off)
			if mine.u < 1 then
				local h = sin(mine.u * math.pi)
				pos.z = pos.z + 3.4 * h * st.w
				-- off the ball of the foot, down on the heel
				ang:RotateAroundAxis(r, (mine.u < 0.5 and -16 or 9) * h * st.w)
			end
		end
		if creep > 0.02 and st.speed > 8 then
			-- lifted high and set down slowly, toes first: a foot on the ground goes back
			-- just as fast as you go forward
			local u = (st.way + (side == "R" and 0.5 or 0)) % 1
			local dir = f * st.ahead + r * st.aside
			local x, z, tip
			if u < 0.58 then
				local k = u / 0.58
				x, z, tip = 15 - 30 * k, 0, 14 * Smooth((k - 0.72) / 0.28)
			else
				local k = (u - 0.58) / 0.42
				x, z, tip = -15 + 30 * Smooth(k), sin(k * math.pi) ^ 1.3 * 7.5, 14 * (1 - Smooth(k / 0.35)) + 10 * Smooth((k - 0.45) / 0.3) * (1 - Smooth((k - 0.86) / 0.14))
			end
			local stride = clamp(st.speed / 55, 0.35, 1.1)
			local want = origin + dir * (x * stride) + r * (s * 4.4) + UP * (3.6 + z * clamp(stride, 0.6, 1))
			-- on the ground that is really there (stairs, slopes)
			local tr = util.TraceLine({ start = want + UP * (16 - z), endpos = want - UP * (22 + z), filter = ply, mask = MASK_PLAYERSOLID })
			local floor = tr.Hit and not tr.StartSolid and clamp(tr.HitPos.z - origin.z, -14, 14) or 0
			mine.floor = Lerp(0.25, mine.floor or floor, floor)
			want.z = want.z + mine.floor
			pos = LerpVector(creep, pos, want)
			ang:RotateAroundAxis(r, -tip * creep)
			bend = Lerp(creep, bend, 0.42 * s)
		elseif back > 0.02 then
			-- the toes come down first and the heel after them
			local high = clamp((foot.pos.z - origin.z - 5) / 6, 0, 1)
			ang:RotateAroundAxis(r, -13 * high * back)
			pos.z = pos.z + (1.2 + 1.5 * st.fast) * high * back
			pos:Add(r * (s * 1.1 * back))
		end
		SetFoot(ent, side, pos, ang, f, r, bend)
	end
end
