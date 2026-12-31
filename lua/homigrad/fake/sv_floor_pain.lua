-- In pain on the floor: curled up round it, rolling slowly from one side to the other.
--
-- With a limb cut off that is all they can do: into a ball, both hands round the stump,
-- over and back again, until the pain is down, a tourniquet is on it or they pass out.
-- With other bad wounds it is less of it: on the side, knees drawn up as far as the
-- place needs it, and any key of their own gives them the body back.
-- The hands are sv_wound_hold.lua, a cut throat has its own (sv_neck_anim.lua).
--
-- hg_floor_pain 0/1

hg = hg or {}
hg.FloorPain = hg.FloorPain or {}
local FP = hg.FloorPain
FP.run = FP.run or {}
local run = FP.run -- [rag] = state

local cvOn = CreateConVar("hg_floor_pain", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "People on the floor curl up around bad wounds and stumps", 0, 1)

FP.StumpStart, FP.StumpEnd = 38, 26 -- pain, 0-100: where it takes over, where they get themselves back
FP.WoundPain = 10

local IsValid, CurTime = IsValid, CurTime
local rand, random, sin, cos, abs, max, min, clamp, rad, pi = math.Rand, math.random, math.sin, math.cos, math.abs, math.max, math.min, math.Clamp, math.rad, math.pi
local NOANG = Angle(0, 0, 0)
local function Near(dt, rate) return 1 - math.exp(-dt * rate) end
local function Flat(v, axis) return v - axis * v:Dot(axis) end
local function Smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function Smoother(x)
	x = clamp(x, 0, 1)
	return x * x * x * (x * (x * 6 - 15) + 10)
end

local LIMBS = { "lleg", "rleg", "larm", "rarm" }
local KEYS = { IN_FORWARD, IN_BACK, IN_MOVELEFT, IN_MOVERIGHT, IN_USE, IN_JUMP, IN_ATTACK, IN_ATTACK2, IN_SPEED, IN_WALK, IN_RELOAD }

-- a stump that nobody has tied off yet
function FP.Stump(ply)
	local org, P = ply.organism, hg.Prosthetics
	if not org then return end
	for _, limb in ipairs(LIMBS) do
		if org[limb .. "amputated"] and not org[limb .. "prosthetic"] and not (P and P.HasTourniquet and P.HasTourniquet(ply, limb)) then return limb end
	end
end

local function Moving(ply)
	for i = 1, #KEYS do if ply:KeyDown(KEYS[i]) then return true end end
	return false
end

-- can this body be posed by anybody at all right now
local function Free(ply, rag, now)
	local org = ply.organism
	if not org or org.otrub or org.canmove == false or (org.consciousness or 1) < 0.3 or org.seizureActive then return false end
	if (org.spine1 or 0) >= (hg.organism and hg.organism.fake_spine1 or 1) then return false end
	if (org.stun or 0) - now > 1.5 or ply.ZC_Neck or org.hgNeckSlashActive then return false end
	if hg.IsStumbling and hg.IsStumbling(ply) then return false end
	if IsValid(rag.AnimModule) or IsValid(ply.GetupAnim) or ply.GetupRaising or (ply.WWE_HoldDownUntil or 0) > now or (ply.MH_HoldUntil or 0) > now then return false end
	if IsValid(rag.Strangler) or rag.StrangleLocked or rag.hgChoke or rag.fracKicking or rag.hgFalling or rag.hgLedge or rag.hgTumble then return false end
	if hg.Motor and hg.Motor.Busy and hg.Motor.Busy(rag, 1) then return false end
	local E = hg.Euphoria
	if E and (E.Stiffened and E.Stiffened[rag] or E.Get and E.Get(rag)) then return false end
	if hg.RagdollCombatInUse and hg.RagdollCombatInUse(ply) then return false end
	return not rag:IsPlayerHolding() and not rag:IsOnFire() and rag:WaterLevel() < 2 and not ply:InVehicle()
end
FP.Free = Free

-- "stump", "wound" or nil; the limb or the wound
local function Mode(ply, rag, A, now)
	if not Free(ply, rag, now) then return end
	local org = ply.organism
	local pain = org.pain or 0
	local limb = FP.Stump(ply)
	if limb then
		-- (it takes a moment until it hurts as much as it is going to)
		local at = org.hgStumpAt and org.hgStumpAt[limb]
		if at and now - at < 4 or pain > (A and A.mode == "stump" and FP.StumpEnd or FP.StumpStart) then return "stump", limb end
	end
	if not hg.WoundHold or pain < FP.WoundPain or Moving(ply) then return end
	local w, score = hg.WoundHold.Worst(ply)
	if w and not w.stump and score > 0.3 then return "wound", w end
end

local FLOOR = { gain = 9, top = 200, spin = 520, push = 4200 }

local function Turn(A, now, to, secs)
	A.from, A.to, A.turnAt, A.turnLen = A.roll, to, now, secs
end

local function Drive(A, ply, rag, now, dt)
	local BD, body, P = hg.BodyDrive, A.body, A.parts
	BD.Limp(body, now)
	local org = ply.organism
	local low, upright = hg.NeckAnim.Lie(A, dt)
	if not low or low > 20 then A.blend, A.roll = 0, nil return end

	local pain = clamp((org.pain or 0) / 70, 0.25, 1)
	local strong = (0.45 + 0.55 * clamp(((org.blood or 5000) - 2400) / 2200, 0.15, 1)) * clamp(org.consciousness or 1, 0.4, 1)
	local stump = A.mode == "stump"
	-- their own keys: they fight through it, the body still wants to curl up
	A.will = A.will + ((Moving(ply) and 1 or 0) - A.will) * Near(dt, 7)

	local _, front = BD.SpineFrame(body)
	local real = math.deg(math.atan2(front:Dot(A.left0), front:Dot(A.front0)))
	if not A.roll then
		A.roll, A.lag, A.side = real, real, real >= 0 and 1 or -1
		A.X = nil
		BD.Reset(body)
		Turn(A, now, A.side * rand(48, 66), 0.8 + abs(abs(real) - 55) / 70)
		A.nextTurn = now + rand(1.6, 2.8)
	end
	if now >= A.nextTurn then
		if stump or random() < 0.35 then A.side = -A.side end
		-- slowly over the back to the other side; quicker when it is at its worst
		local secs = rand(1.5, 2.3) * (1.35 - 0.35 * pain) / (0.6 + 0.4 * strong)
		Turn(A, now, A.side * rand(stump and 46 or 34, stump and 70 or 62), secs)
		A.nextTurn = now + secs + (stump and rand(0.5, 1.6) or rand(3, 6.5)) * (1.4 - 0.4 * pain)
	end
	local was = A.roll
	A.roll = Lerp(Smoother((now - A.turnAt) / A.turnLen), A.from, A.to)
	local off = math.NormalizeAngle(A.roll - real)
	if abs(off) > 70 then -- held by a wall or a foot: wait for the body
		A.roll = real + (off > 0 and 70 or -70)
		Turn(A, now, A.to, max(abs(A.to - A.roll) / 60, 0.6))
	end
	local turned = clamp(math.NormalizeAngle(A.roll - was), -10, 10)

	-- how far they fold up
	local key = stump and "" or A.wound.key
	local kind = string.sub(key, 1, 2)
	local leg = kind == "th" or kind == "ca" or kind == "ft"
	local want = stump and 1 or key == "pelvis" and 0.8 or key == "spine" and (A.wound.spot.x < 1 and 0.75 or 0.45) or leg and 0.65 or 0.4
	A.curl = A.curl + (want * (stump and 0.85 + 0.15 * pain or 0.6 + 0.4 * pain) - A.curl) * Near(dt, 2.6)
	A.breath = A.breath + dt * (0.5 + 0.55 * pain) * 2 * pi
	A.phase = A.phase + dt * (0.32 + 0.3 * pain) * strong * 2 * pi * (1 + 0.3 * sin(now * 0.9 + A.seed))
	local breath = sin(A.breath) + 0.3 * sin(A.breath * 2.2 + A.seed)
	local shake = sin(now * 52 + A.seed) * 0.9 * pain * strong
	-- a wave of it comes and goes: tighter, then a little looser again
	local wave = 0.5 + 0.5 * sin(now * 1.15 + A.seed * 2)
	local curl = A.curl * (0.84 + 0.2 * wave)

	local at = P.pelvis.phys:GetPos()
	A.X = A.X or Vector(at.x, at.y, 0)
	A.X = A.X + A.left0 * (-rad(turned) * 5)
	A.X = A.X + (Vector(at.x, at.y, 0) - A.X) * Near(dt, 7)
	A.lag = A.lag + math.NormalizeAngle(A.roll - A.lag) * Near(dt, 6)

	local function Belly(deg)
		local r = rad(deg)
		return A.front0 * cos(r) + A.left0 * sin(r)
	end
	-- the hips stay in line with the body: bent the other way they would turn it round
	local pup, pf = A.flat, Belly(A.lag)
	local pleft = pup:Cross(pf)
	local f = Belly(A.roll + 5 * sin(now * 1.9 + A.seed) * pain)
	local bend = rad(40 * curl + 2.5 * breath + shake)
	local up = pup * cos(bend) + f * sin(bend)
	up.z = max(up.z, -0.12)
	up:Normalize()
	local cf = Flat(f, up)
	cf:Normalize()
	local cl = up:Cross(cf)
	local ang, k = {}, {}
	ang.pelvis, ang.spine = BD.PelvisAng(pup, pf), BD.SpineAng(up, cf)
	-- the chin goes to the chest, and the head is thrown back when it gets too much
	local cry = Smooth((sin(now * 0.7 + A.seed * 3) - 0.72) / 0.2) * pain
	local hup = BD.Turn(BD.Turn(up, cl, 24 * curl - 34 * cry - 3 * breath), cf, 9 * sin(now * 1.3 + A.seed))
	local hf = Flat(BD.Turn(cf, up, 12 * sin(now * 0.8 + A.seed)), hup)
	hf:Normalize()
	ang.head = BD.HeadAng(hup, hf)

	local root = Vector(A.X.x, A.X.y, A.floor + 5.3 + 2.6 * abs(sin(rad(A.lag))))
	BD.Place(body, root, ang)

	A.blend = min(A.blend + dt / 0.6, 1)
	local on = Smooth(A.blend) * (1 - Smooth((upright - 0.6) / 0.35)) * A.fade * strong
	local trunk = on * (1 - 0.8 * A.will)
	k.pelvis, k.spine, k.head = 0.32 * trunk, 0.36 * trunk, 0.36 * trunk

	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local m = i == 1 and -1 or 1
		if P["th" .. side] then
			local mine = stump and A.limb == (side == "L" and "lleg" or "rleg") or leg and string.sub(key, 3) == side
			-- drawn up to the belly; the other foot scrapes along the floor, out and in again
			local c = mine and min(curl + 0.35, 1) or min(curl * (stump and 0.98 or 0.85) + 0.13 * sin(A.phase + i * 2.2), 1)
			local push = mine and 0 or max(sin(A.phase + i * pi), 0) ^ 2 * 0.2 * pain
			local s, h = Lerp(c, 0.8, 0.3) + push, Lerp(c, 0.16, 0.41) - push * 0.5
			local hip = LocalToWorld(P["th" .. side].off, NOANG, root, ang.pelvis)
			local ankle = hip + (pup * -s + pf * h) * body.leg + pleft * (m * 1.6)
			ankle.z = max(ankle.z, A.floor + 2.6)
			local lower = (ankle - hip):GetNormalized()
			local toe = (lower * 0.5 + Flat(pf, lower):GetNormalized() * 0.6):GetNormalized()
			BD.Leg(body, ang, side, hip, ankle, pf, pleft, toe)
			local w = (mine and 0.44 or 0.34) * on * (1 - 0.7 * A.will)
			k["th" .. side], k["ca" .. side], k["ft" .. side] = w, w, w * 0.6
		end
		-- arms in, fists at the chest, until they have something to hold
		if P["up" .. side] and not ply:KeyDown(side == "L" and IN_ATTACK or IN_ATTACK2) then
			local gone = org[(side == "L" and "larm" or "rarm") .. "amputated"]
			BD.ArmPose(ang, side, up, cf, cl, (gone and 40 or 44) + 5 * wave, gone and 4 or 9, 24, 96 + 8 * wave + shake)
			local w = (gone and 0.36 or 0.26) * on
			if side == "R" and not gone and hg.WoundHold and not hg.WoundHold.Usable(ply, rag, "R") then w = 0 end
			k["up" .. side], k["fo" .. side], k["ha" .. side] = w, w, w * 0.6
		end
	end
	if hg.WoundHold then hg.WoundHold.Arms(body, ang, k, { strong = 0.8 * on }) end
	BD.Follow(body, root, ang, k, dt, FLOOR)
	BD.Settle(body, dt)
end

hook.Add("Think", "hg_floor_pain", function()
	local BD = hg.BodyDrive
	if not BD or not hg.NeckAnim then return end
	local now, dt = CurTime(), min(FrameTime(), 0.05)
	if dt <= 0 then return end

	if now >= (FP.next or 0) then
		FP.next = now + 0.1
		local on = cvOn:GetBool()
		for _, ply in player.Iterator() do
			local rag = ply.FakeRagdoll
			if IsValid(rag) and ply:Alive() then
				local A, mode, what = run[rag], nil, nil
				if on then mode, what = Mode(ply, rag, A, now) end
				if mode then
					if not A then
						local body = BD.Build(rag)
						if body and body.parts.head then
							A = { ply = ply, body = body, parts = body.parts, curl = 0, blend = 0, fade = 0, will = 0, breath = 0, phase = rand(0, 6), seed = rand(0, 50) }
							run[rag] = A
						end
					end
					if A then A.mode, A.over, A.limb, A.wound = mode, nil, mode == "stump" and what or nil, mode == "wound" and what or nil end
				elseif A then
					A.over = true
				end
			end
		end
	end

	-- (several of them take turns, each on every other tick over the time of both, like a stumble)
	FP.turn = (FP.turn or 0) + 1
	local halves = next(run) ~= nil and next(run, (next(run))) ~= nil
	for rag, A in pairs(run) do
		local ply = A.ply
		if not IsValid(rag) or not IsValid(ply) or not ply:Alive() or ply.FakeRagdoll ~= rag or not BD.Alive(A.body) then
			run[rag] = nil
		elseif halves and not A.owed and (rag:EntIndex() + FP.turn) % 2 == 0 then
			A.owed = dt
		else
			local dt = min(dt + (A.owed or 0), 0.05)
			A.owed = nil
			-- comes and goes softly, but another system gets the body at once
			A.fade = clamp(A.fade + (A.over and -dt / 0.5 or dt / 0.4), 0, 1)
			if A.over and (A.fade <= 0 or not Free(ply, rag, now)) then
				run[rag] = nil
			else
				local ok, err = pcall(Drive, A, ply, rag, now, dt)
				if not ok then
					run[rag] = nil
					if now > (FP.said or 0) then FP.said = now + 20 ErrorNoHalt("[hg_floor_pain] " .. tostring(err) .. "\n") end
				end
			end
		end
	end
end)

function FP.State(ply)
	local A = IsValid(ply) and IsValid(ply.FakeRagdoll) and run[ply.FakeRagdoll]
	return A and not A.over and A.mode or nil
end

-- curled up round a stump nothing else works; pushing any key still moves them a little
hook.Add("CanControlFake", "hg_floor_pain", function(ply, rag)
	local A = run[rag]
	if A and A.mode == "stump" and not A.over and not Moving(ply) then return false end
end)
hook.Add("Should Fake Up", "hg_floor_pain", function(ply)
	if FP.State(ply) == "stump" then return false end
end)
hook.Add("EntityRemoved", "hg_floor_pain", function(ent) run[ent] = nil end)
