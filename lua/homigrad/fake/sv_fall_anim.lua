-- Falling from a height as a ragdoll. How they came off decides how it goes:
--   back    on the back, folded at the waist, arms and legs up after them
--   belly   face down, spread out, looking at what is coming
--   run     feet first, still running, arms going round
--   tumble  head over heels
-- On a long way down one turns into another. The arms go for the ledge first
-- (FA.Begin, hg_stumble.lua), and everything comes in right before the floor.
-- (Someone who falls on their feet is posed on the client: homigrad/cl_fall_pose.lua.)
--
-- hg_fall_anim 0/1        on or off
-- hg_fall_test [height]   lifts whoever you look at (or you) up and lets go, admins

hg = hg or {}
hg.FallAnim = hg.FallAnim or {}
local FA = hg.FallAnim
local cvOn = CreateConVar("hg_fall_anim", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Falling animation for ragdolled players", 0, 1)

local WUP = Vector(0, 0, 1)
local sin, cos, rand, random, clamp, max, min = math.sin, math.cos, math.Rand, math.random, math.Clamp, math.max, math.min
local falling = {} -- [rag] = state
FA.Active = falling

local SPEED = 210  -- units/s down before it counts as a fall
local CLEAR = 105  -- and nothing under them for this far
local DRIVE = {gain = 9, top = 420, spin = 640, push = 6200}

local function Free(ply, rag)
	local org = ply.organism
	if not org or org.otrub or org.canmove == false then return false end
	if ply.ZC_Neck or org.seizureActive then return false end -- both have their own way of falling
	if (org.stun or 0) - CurTime() > 1.5 or (org.consciousness or 1) < 0.3 then return false end
	if hg.IsStumbling and hg.IsStumbling(ply) then return false end
	if IsValid(rag.AnimModule) or IsValid(ply.GetupAnim) or rag.hgChoke or rag.fracKicking or rag.hgLegsSlick or rag.hgLedge or rag.hgTumble then return false end
	if hg.Motor and hg.Motor.Busy and hg.Motor.Busy(rag, 4) then return false end
	return not rag:IsPlayerHolding() and rag:WaterLevel() < 1 and not ply:InVehicle()
		and not IsValid(rag.ConsLH) and not IsValid(rag.ConsRH)
end

local function Under(rag, at, far)
	local tr = util.TraceLine({start = at, endpos = at - WUP * far, filter = hg.BodyDrive.Ground, mask = MASK_SOLID})
	return tr.Hit and at.z - tr.HitPos.z or nil
end

-- which way they go down. up, front: where the chest points now
local function Style(up, front)
	local r = random()
	if up.z > 0.55 then return r < 0.55 and "run" or r < 0.8 and "back" or "tumble" end
	if front.z > 0 then return r < 0.62 and "back" or "tumble" end
	return r < 0.6 and "belly" or "tumble"
end

local function NewStyle(st, style, now)
	st.style = style
	st.styleEnds = now + (style == "tumble" and rand(1.1, 2.2) or rand(1.3, 2.8))
	st.spin = rand(150, 250) * (random(3) == 1 and -1 or 1)
end

-- o (from a ledge): dir = the way they went over, edge = the lip they stood on,
-- spin = how fast they were tipping, deg/s
local function Start(ply, rag, o)
	local body = hg.BodyDrive.Build(rag)
	if not body then return end
	local up, front = hg.BodyDrive.SpineFrame(body)
	local now = CurTime()
	local st = {ply = ply, body = body, at = now, seed = rand(0, 50), up = up, front = front,
		beat = rand(8.5, 11.5), legs = rand(8, 11.5), roll = rand(-20, 20), w = o and 0.6 or 0,
		edge = o and o.edge, tip = o and o.spin or 0, tipAxis = o and WUP:Cross(o.dir), grace = o and now + 0.7 or 0}
	NewStyle(st, Style(up, front), now)
	falling[rag] = st
	rag.hgFalling = true
	return st
end

function FA.Begin(ply, rag, o)
	if not cvOn:GetBool() or not IsValid(rag) or not Free(ply, rag) then return false end
	return Start(ply, rag, o) ~= nil
end

local function Stop(rag)
	falling[rag] = nil
	if IsValid(rag) then rag.hgFalling, rag.hgFellAt = nil, CurTime() end
end

-- the speed of the body as a whole: throwing their arms about never holds anyone up
local function Speed(body)
	local sum, mass = Vector(0, 0, 0), 0
	for _, part in pairs(body.parts) do
		local m = part.phys:GetMass()
		sum:Add(part.phys:GetVelocity() * m)
		mass = mass + m
	end
	return sum / max(mass, 1)
end

local function Drive(rag, st, dt)
	local BD, body, ply = hg.BodyDrive, st.body, st.ply
	if not BD.Alive(body) then return false end
	local now = CurTime()
	BD.Limp(body, now)
	local P = body.parts
	local at, vel = P.pelvis.phys:GetPos(), P.pelvis.phys:GetVelocity()
	local t = now - st.at
	local gap = Under(rag, at, max(-vel.z, 200) * 0.5)
	-- the last bit: arms and legs come in
	local brace = gap and clamp(1.35 - gap / max(-vel.z * 0.32, 60), 0, 1) or 0
	st.brace = (st.brace or 0) + (brace - (st.brace or 0)) * BD.Near(dt, 14)
	st.w = min(st.w + dt / 0.3, 1)
	if now > st.styleEnds and st.brace < 0.1 then
		local f = st.front.z
		NewStyle(st, st.style == "tumble" and (f > 0 and "back" or "belly") or "tumble", now)
	end

	-- which way the body lies, always coming from how it lay a moment ago
	local up, front = st.up, st.front
	local flat = Vector(up.x, up.y, 0)
	if flat:LengthSqr() < 0.03 or st.style == "run" then flat = st.flat or Vector(front.x, front.y, 0) end
	if flat:LengthSqr() < 0.01 then flat = ply:GetForward() end
	flat.z = 0
	flat:Normalize()
	st.flat = flat
	local side = flat:Cross(WUP)
	if st.style == "tumble" and st.brace < 0.5 then
		local axis = up:Cross(front)
		local turn = st.spin * dt * st.w * (0.75 + 0.35 * sin(t * 2.1 + st.seed))
		up, front = BD.Turn(up, axis, turn), BD.Turn(front, axis, turn)
	else
		local gu, gf
		if st.style == "run" then
			gu = BD.Turn(WUP, side, -16)
			gf = flat
		else
			local onBack = st.style == "back"
			gu = BD.Turn(flat, side, onBack and 20 or 8)
			gf = BD.Flat(onBack and WUP or -WUP, gu)
		end
		local n = BD.Near(dt, 2.6)
		-- (straight across from there: over the side, not through nothing)
		if up:Dot(gu) < -0.9 then gu = (gu + side * 0.5):GetNormalized() end
		if front:Dot(gf) < -0.9 then gf = (gf + side * 0.5):GetNormalized() end
		up, front = LerpVector(n, up, gu), LerpVector(n, front, gf)
	end
	if st.tipAxis then
		-- still tipping the way they went over
		local turn = st.tip * math.exp(-t * 2.4) * dt
		up, front = BD.Turn(up, st.tipAxis, turn), BD.Turn(front, st.tipAxis, turn)
	end
	up:Normalize()
	front = BD.Flat(front, up)
	if front:LengthSqr() < 0.01 then front = BD.Flat(WUP, up) end
	front:Normalize()
	st.up, st.front = up, front

	-- rocking about in the wind
	local left = up:Cross(front)
	up = BD.Turn(up, left, 13 * sin(t * 2.6 + st.seed))
	front = BD.Turn(front, left, 13 * sin(t * 2.6 + st.seed))
	front = BD.Turn(front, up, (st.roll + 24 * sin(t * 3.4 + st.seed * 2)) * st.w)
	left = up:Cross(front)
	-- folded at the waist on the back, arched on the belly
	local bend = st.style == "back" and 34 or st.style == "belly" and -24 or st.style == "tumble" and 40 or 8
	bend = Lerp(st.brace, bend + 14 * sin(t * 4.1 + st.seed), 62)
	st.bend = (st.bend or 0) + (bend - (st.bend or 0)) * BD.Near(dt, 7)
	local pup = BD.Turn(up, left, -st.bend * 0.6)
	local pfront = BD.Flat(front, pup):GetNormalized()

	local ang, k = {}, {}
	ang.pelvis, ang.spine = BD.PelvisAng(pup, pfront), BD.SpineAng(up, front)
	-- looking at the floor, or away from it at the very end
	local nod = st.style == "belly" and -32 or st.style == "run" and 30 or 8
	local hup = BD.Turn(up, left, Lerp(st.brace, nod, 42))
	local hfront = BD.Turn(BD.Flat(front, hup):GetNormalized(), hup, Lerp(st.brace, 26 * sin(t * 3.1 + st.seed), 45))
	ang.head = BD.HeadAng(hup, hfront)
	local tk = 0.5 * st.w
	k.pelvis, k.spine, k.head = tk, tk, tk * 0.8
	BD.Place(body, at, ang)

	-- the ledge is still within reach, or was
	local lip = st.edge and t < 0.6 and st.edge or nil
	for i = 1, 2 do
		local s = i == 1 and "R" or "L"
		local m = i == 1 and -1 or 1
		-- running on nothing, or treading it; never quite even
		local a = t * st.legs * (1 + 0.1 * m) + st.seed + (i == 1 and 0 or math.pi * 0.92)
		local down, ahead = 0.64 + 0.26 * cos(a), 0.3 + 0.52 * sin(a)
		if st.style == "belly" then down, ahead = 0.74 + 0.2 * cos(a), 0.4 * sin(a) - 0.08 end
		down, ahead = Lerp(st.brace, down, 0.42), Lerp(st.brace, ahead, 0.62)
		local wide = (st.style == "run" and 0.12 or 0.24 + 0.1 * sin(a * 0.6)) * (1 - st.brace * 0.6)
		local hip = body.pos["th" .. s]
		if hip then
			local ankle = hip + (-pup * down + pfront * ahead + left * (m * wide)) * body.leg
			BD.Leg(body, ang, s, hip, ankle, pfront, pup:Cross(pfront), (pfront * 0.5 - pup * 0.6):GetNormalized())
			local w = 0.62 * st.w
			k["th" .. s], k["ca" .. s], k["ft" .. s] = w, w, w * 0.7
		end
		-- arms: at the ledge, then big circles, one ahead of the other
		local key = s == "L" and IN_ATTACK or IN_ATTACK2
		if not ply:KeyDown(key) then
			local w = 0.62 * st.w
			local up_ = P["up" .. s]
			local shoulder = up_ and body.pos["up" .. s]
			if lip and shoulder then
				local to = lip + left * (m * 9) - shoulder
				to:Normalize()
				local late = i == 1 and 0 or 0.12 -- one hand first
				if t > late then
					BD.Arm(body, ang, s, shoulder, shoulder + to * body.arm * 0.96, left * m - WUP * 0.3, -WUP, to)
				end
			else
				local b = t * st.beat * (1 - 0.09 * m) + st.seed * 1.3 + (i == 1 and 0 or 2.2)
				local raise = (st.style == "belly" and 112 or 100) + 74 * sin(b)
				local out = 52 + 36 * cos(b)
				local elbow = 26 + 24 * sin(b * 1.31 + m)
				-- hands in front of the face
				raise, out, elbow = Lerp(st.brace, raise, 128), Lerp(st.brace, out, 14), Lerp(st.brace, elbow, 108)
				BD.ArmPose(ang, s, up, front, left, raise, out, 0, elbow)
			end
			k["up" .. s], k["fo" .. s], k["ha" .. s] = w, w, w * 0.6
		end
	end
	local before = Speed(body)
	BD.Follow(body, nil, ang, k, dt, DRIVE)
	local off = before - Speed(body)
	for _, part in pairs(P) do part.phys:AddVelocity(off) end
	return true
end

hook.Add("Think", "hg_fall_anim", function()
	if not hg.BodyDrive then return end
	local now, dt = CurTime(), min(FrameTime(), 0.05)
	if dt <= 0 then return end

	if now >= (FA.next or 0) then
		FA.next = now + 0.06
		if cvOn:GetBool() then
			for _, ply in player.Iterator() do
				local rag = ply.FakeRagdoll
				if IsValid(rag) and not falling[rag] and ply:Alive() then
					local vel = rag:GetVelocity()
					if vel.z < -SPEED and Free(ply, rag) and not Under(rag, rag:GetPos(), CLEAR) then Start(ply, rag) end
				end
			end
		end
	end

	for rag, st in pairs(falling) do
		local ply = st.ply
		if not IsValid(rag) or not IsValid(ply) or not ply:Alive() or ply.FakeRagdoll ~= rag
			or (rag:GetVelocity().z > -120 and CurTime() > st.grace) or not Free(ply, rag) then
			Stop(rag)
		else
			local ok, res = pcall(Drive, rag, st, dt)
			if not ok then ErrorNoHaltWithStack("[hg_fall_anim] " .. tostring(res) .. "\n") end
			if not ok or not res then Stop(rag) end
		end
	end
end)

concommand.Add("hg_fall_test", function(ply, _, args)
	if not IsValid(ply) or not ply:IsAdmin() then return end
	local who = ply:GetEyeTrace().Entity
	if not IsValid(who) or not who:IsPlayer() then who = ply end
	if not who:Alive() or IsValid(who.FakeRagdoll) then return end
	local high = clamp(tonumber(args[1]) or 900, 200, 4000)
	local tr = util.TraceHull({start = who:GetPos(), endpos = who:GetPos() + WUP * high, filter = who, mins = Vector(-16, -16, 0), maxs = Vector(16, 16, 72), mask = MASK_PLAYERSOLID})
	who:SetPos(tr.HitPos - WUP * 4)
	who.hgVoluntaryFakeAt = CurTime()
	hg.Fake(who, nil, nil, true)
end)
