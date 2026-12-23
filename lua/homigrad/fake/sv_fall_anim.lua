-- Falling from a height as a ragdoll: tips over onto the back, arms going round,
-- legs kicking for something to stand on, and tucks up right before the floor.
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
local DRIVE = {gain = 6, top = 260, spin = 420, push = 3600}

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

local function Start(ply, rag)
	local body = hg.BodyDrive.Build(rag)
	if not body then return end
	local _, front = hg.BodyDrive.SpineFrame(body)
	local style = random() < 0.82 and "back" or "belly"
	-- already well on the front: stays that way more often
	if front.z < -0.7 and random() < 0.5 then style = "belly" end
	local st = {ply = ply, body = body, at = CurTime(), style = style, seed = rand(0, 50),
		beat = rand(6.5, 9), legs = rand(5.5, 8.5), roll = rand(-22, 22), w = 0}
	falling[rag] = st
	rag.hgFalling = true
	return st
end

local function Stop(rag)
	falling[rag] = nil
	if IsValid(rag) then rag.hgFalling = nil end
end

local function Drive(rag, st, dt)
	local BD, body, ply = hg.BodyDrive, st.body, st.ply
	if not BD.Alive(body) then return false end
	BD.Limp(body, CurTime())
	local P = body.parts
	local at, vel = P.pelvis.phys:GetPos(), P.pelvis.phys:GetVelocity()
	local t = CurTime() - st.at
	local gap = Under(rag, at, max(-vel.z, 200) * 0.45)
	-- the last bit: arms and legs come in
	local brace = gap and clamp(1.25 - gap / max(-vel.z * 0.35, 60), 0, 1) or 0
	st.brace = (st.brace or 0) + (brace - (st.brace or 0)) * BD.Near(dt, 12)
	st.w = min(st.w + dt / 0.35, 1)

	-- lying in the air, rocking; the head end a little lower or higher all the time
	local up0 = BD.SpineFrame(body)
	local flat = Vector(up0.x, up0.y, 0)
	if flat:LengthSqr() < 0.02 then flat = st.flat or ply:GetForward() end
	flat.z = 0
	flat:Normalize()
	st.flat = st.flat and LerpVector(BD.Near(dt, 2), st.flat, flat):GetNormalized() or flat
	local face = st.style == "back" and WUP or -WUP
	local pitch = (st.style == "back" and 24 or 10) + 14 * sin(t * 1.7 + st.seed)
	local side = st.flat:Cross(WUP)
	local up = BD.Turn(st.flat, side, pitch)
	local front = BD.Turn(BD.Flat(face, up):GetNormalized(), up, st.roll + 16 * sin(t * 2.3 + st.seed * 2))
	local left = up:Cross(front)
	-- folded at the waist: on the back the seat hangs lowest
	local bend = (st.style == "back" and 26 or -14) + 40 * st.brace
	local pup = BD.Turn(up, left, -bend * 0.55)
	local pfront = BD.Flat(front, pup):GetNormalized()

	local ang, k = {}, {}
	ang.pelvis, ang.spine = BD.PelvisAng(pup, pfront), BD.SpineAng(up, front)
	local hup = BD.Turn(up, left, st.style == "back" and 22 or -18)
	ang.head = BD.HeadAng(hup, BD.Flat(front, hup):GetNormalized())
	local tk = 0.5 * st.w
	k.pelvis, k.spine, k.head = tk, tk, tk * 0.8
	BD.Place(body, at, ang)

	for i = 1, 2 do
		local s = i == 1 and "R" or "L"
		local m = i == 1 and -1 or 1
		-- pedalling at nothing, not quite evenly
		local a = t * st.legs * (1 + 0.12 * m) + st.seed + (i == 1 and 0 or math.pi * 0.9)
		local down, ahead = 0.66 + 0.2 * cos(a), 0.36 + 0.36 * sin(a)
		down, ahead = Lerp(st.brace, down, 0.5), Lerp(st.brace, ahead, 0.55)
		local hip = body.pos["th" .. s]
		if hip then
			local ankle = hip + (-pup * down + pfront * ahead + left * (m * 0.12)) * body.leg
			BD.Leg(body, ang, s, hip, ankle, pfront, pup:Cross(pfront), (pfront * 0.5 - pup * 0.6):GetNormalized())
			local w = 0.4 * st.w
			k["th" .. s], k["ca" .. s], k["ft" .. s] = w, w, w * 0.7
		end
		-- arms: big circles, one ahead of the other, grabbing at the air
		local key = s == "L" and IN_ATTACK or IN_ATTACK2
		if not ply:KeyDown(key) then
			local b = t * st.beat * (1 - 0.1 * m) + st.seed * 1.3 + (i == 1 and 0 or 2.4)
			local raise = (st.style == "back" and 88 or 118) + 46 * sin(b)
			local out = 42 + 30 * cos(b * 0.93)
			local elbow = 30 + 26 * sin(b * 1.31 + m)
			raise, out, elbow = Lerp(st.brace, raise, 70), Lerp(st.brace, out, 22), Lerp(st.brace, elbow, 96)
			BD.ArmPose(ang, s, up, front, left, raise, out, 0, elbow)
			local w = 0.42 * st.w
			k["up" .. s], k["fo" .. s], k["ha" .. s] = w, w, w * 0.6
		end
	end
	BD.Follow(body, nil, ang, k, dt, DRIVE)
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
			or rag:GetVelocity().z > -120 or not Free(ply, rag) then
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
