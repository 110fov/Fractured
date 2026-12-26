-- The chokehold (server).
--
-- Crouch by the head of someone on the floor, hold Alt+E on it: they are pulled
-- up to sit against your chest with your arm round their neck. They kick, dig
-- their heels in and claw at the arm. Mashing E fills a meter; full, and they
-- punch you in the face over their shoulder and get out. The holder can squeeze
-- with LMB, which costs breath, and lets go with Alt+E or by jumping.
--
-- weapon_hands_sh starts it, the fiber wire uses the same hold standing up.
-- Everything that moves the held body is in here and goes through hg.BodyDrive:
-- there used to be three systems pulling on the same limbs at once, which is why
-- the body went wild.

hg = hg or {}
hg.Choke = hg.Choke or {}
local C = hg.Choke

local cvTime = CreateConVar("hg_choke_time", "16", FCVAR_ARCHIVE + FCVAR_NOTIFY, "Seconds in a chokehold until a healthy person passes out", 4, 90)
local cvEscape = CreateConVar("hg_choke_escape", "1", FCVAR_ARCHIVE + FCVAR_NOTIFY, "How much every E press helps to get out of a chokehold (0 = no escape)", 0, 5)
local cvTraitor = CreateConVar("hg_choke_traitor", "0.6", FCVAR_ARCHIVE + FCVAR_NOTIFY, "What an E press is still worth when a traitor / assassin holds them (1 = no difference)", 0, 1)
local cvBots = CreateConVar("hg_choke_bots", "1", FCVAR_ARCHIVE, "Bots struggle in a chokehold", 0, 1)
local cvBotsOut = CreateConVar("hg_choke_bots_escape", "0", FCVAR_ARCHIVE + FCVAR_NOTIFY, "Bots can get out of a chokehold (0 = they only struggle)", 0, 1)

local WUP, ZERO = Vector(0, 0, 1), Vector(0, 0, 0)
local sin, cos, clamp, min, max, rand, pi = math.sin, math.cos, math.Clamp, math.min, math.max, math.Rand, math.pi
local IsValid, CurTime = IsValid, CurTime

local held = C.held or {} -- [ragdoll] = session
C.held = held

local function Owner(rag)
	local ply = hg.RagdollOwner and hg.RagdollOwner(rag)
	return IsValid(ply) and ply:IsPlayer() and ply or nil
end

function C.Get(rag) return held[rag] end

-- the body someone is being held by, if any
function C.Holding(ply)
	for rag, S in pairs(held) do
		if S.by == ply then return rag, S end
	end
end

---------------------------------------------------------------------------
-- start / stop
---------------------------------------------------------------------------
-- kind: "arm" (chokehold) or "wire"
-- stand: both are on their feet (a brawler from behind)
function C.Begin(by, rag, kind, stand)
	if not IsValid(by) or not IsValid(rag) then return end
	local ply = Owner(rag)
	local now = CurTime()
	local S = {
		by = by, rag = rag, ply = ply, kind = kind or "arm", at = now,
		yaw = by:EyeAngles().y, energy = 1, meter = 0, squeeze = 0, phase = rand(0, 6), roll = rand(0, 6),
		stand = stand and true or false, vigor = 1,
		act = "thrash", actUntil = now + rand(0.6, 1.1), w = { claw = 0.6, backL = 0, backR = 0, heave = 0, thrash = 0.4, elbow = 0, plead = 0, slap = 0, eyes = 0, search = 0, tuck = 0, frenzy = 0, rigid = 0, twistout = 0 },
		doom = 0, burst = 0, bend = 1,
	}
	held[rag] = S
	rag.hgChoke = S

	-- whatever else was moving this body lets go of it
	if hg.StopRagdollStumble then hg.StopRagdollStumble(rag) end
	if hg.Motor and hg.Motor.Stop then hg.Motor.Stop(rag, 0.15) end
	if ply then
		if hg.CancelGetup then hg.CancelGetup(ply) end
		-- both hands are needed at the throat
		for _, key in ipairs({ "ConsLH", "ConsRH" }) do
			if IsValid(rag[key]) then rag[key]:Remove() end
			rag[key] = nil
		end
		ply:SetNWBool("BeingChoked", true)
		ply:SetNWFloat("ChokeMeter", 0)
		ply:SetNWFloat("ChokePanic", 0)
		ply:SetNWEntity("ChokedBy", by)
	end
	if by:IsPlayer() then
		by:SetNWFloat("ChokeMeter", 0)
		by:SetNWBool("ChokeStand", S.stand)
	end
	rag:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", 62, math.random(92, 104))
	return S
end

function C.End(rag)
	local S = held[rag]
	held[rag] = nil
	if IsValid(rag) then rag.hgChoke = nil end
	if not S then return end
	local ply = S.ply
	if IsValid(ply) then
		ply:SetNWBool("BeingChoked", false)
		ply:SetNWEntity("ChokedBy", NULL)
		if ply.organism then ply.organism.hgChoked = nil end
	end
end

-- end it whoever started it
function hg.BreakChoke(rag)
	if not IsValid(rag) then return end
	local by = rag.Strangler
	if IsValid(by) and by:IsPlayer() then
		for _, wep in ipairs(by:GetWeapons()) do
			if wep.GetStrangling and wep:GetStrangling() then
				local stop = wep.ForceStopStrangle or wep.BreakStrangle
				if stop then stop(wep) end
			end
			if wep.StopChoke and wep.GetIsChoking and wep:GetIsChoking() then wep:StopChoke() end
		end
	end
	rag.Strangler, rag.StrangleLocked = nil, nil
	if rag._oldCollisionGroup then
		rag:SetCollisionGroup(rag._oldCollisionGroup)
		rag._oldCollisionGroup = nil
	end
	C.End(rag)
end
-- nothing is left pulling on the body any more once a hold ends
function hg.ReleaseChokeShadow(rag) C.End(rag) end

---------------------------------------------------------------------------
-- moving the body
---------------------------------------------------------------------------
local function Turned(from, to, k)
	-- opposite directions have no way between them: go round the side
	if from:Dot(to) < -0.85 then from = from + from:Cross(math.abs(from.z) < 0.9 and WUP or Vector(1, 0, 0)):GetNormalized() * 0.8 end
	local v = from + (to - from) * k
	if v:LengthSqr() < 0.0001 then return Vector(to) end
	v:Normalize()
	return v
end

local PULL = { gain = 9, top = 230, spin = 420, push = 2600 }
local HOLD = { gain = 13, top = 340, spin = 720, push = 5200 }
local GRIP = { "claw", "backL", "backR", "heave", "thrash", "elbow", "plead", "slap", "eyes", "search", "tuck", "frenzy", "rigid", "twistout" }

-- What they try next, and how likely each is: while there is strength and hope, once they
-- have understood that the arm will not come off, and when next to nothing is left
local FRESH = { claw = 20, heave = 16, thrash = 20, elbow = 15, backL = 9, backR = 9, eyes = 9, twistout = 14, tuck = 6, slap = 5 }
local DOOMED = { claw = 16, slap = 20, eyes = 13, frenzy = 16, search = 13, tuck = 11, twistout = 9, rigid = 9, plead = 8, heave = 5 }
local SPENT = { claw = 24, plead = 30, slap = 16, search = 20, rigid = 8 }

local function Pick(list, not_this)
	local all = 0
	for k, n in pairs(list) do if k ~= not_this then all = all + n end end
	local at = rand(0, all)
	for k, n in pairs(list) do
		if k ~= not_this then
			at = at - n
			if at <= 0 then return k end
		end
	end
	return "claw"
end

local function NextAct(S, now, heat)
	local v = S.vigor or 1
	S.act = S.burst > 0.55 and S.act ~= "frenzy" and "frenzy" or Pick(v < 0.34 and SPENT or S.doom > 0.45 and DOOMED or FRESH, S.act)
	S.side = math.random(2) == 1 and "L" or "R"
	S.bend = math.random(2) == 1 and 1 or -1
	S.actUntil = now + rand(0.6, 1.4) * (1.9 - 0.7 * heat - 0.5 * v)
	if S.act == "frenzy" then S.actUntil = now + rand(0.8, 1.3)
	elseif S.act == "rigid" then S.actUntil = now + rand(0.7, 1.1) end
end

-- how tall the holder's shoulders are right now
local function Shoulder(by)
	if not by:IsPlayer() then return 34 end
	local eye = by:GetCurrentViewOffset().z
	return clamp(eye * 0.62 + 17, 32, 58)
end

local function Drive(S, now, dt)
	local BD = hg.BodyDrive
	local rag, by, ply = S.rag, S.by, S.ply
	local body = S.body
	if not body then
		body = BD.Build(rag)
		if not body then return end
		S.body = body
		local P = body.parts
		S.from = P.pelvis.phys:GetPos() - by:GetPos()
		S.fromUp, S.fromFront = BD.PelvisFrame(body)
		S.fromChest, S.fromChestFront = BD.SpineFrame(body)
	end
	if not BD.Alive(body) then return end
	BD.Limp(body, now)
	local P = body.parts
	local org = IsValid(ply) and ply.organism or nil
	local out = not org or org.otrub or not org.alive or (IsValid(ply) and not ply:Alive())
	local broken = org and (org.spine3 or 0) >= (hg.organism and hg.organism.fake_spine3 or 1)
	local legsDead = out or broken or org and (org.spine1 or 0) >= (hg.organism and hg.organism.fake_spine1 or 1)

	-- the holder turns, the body comes round after them
	local yaw = by:EyeAngles().y
	S.yaw = math.ApproachAngle(S.yaw, yaw, dt * clamp(math.abs(math.AngleDifference(yaw, S.yaw)) * 4, 0, 130))
	local aim = Angle(0, S.yaw, 0)
	local fwd, left = aim:Forward(), -aim:Right()

	-- strength: runs out with the air
	local air = org and org.o2 and org.o2[1] or 0
	-- strength: the air that is left, and how awake, how hurt and how tired they are.
	-- (org.pain about 60 is somebody who can hardly move)
	local energy = 0
	if not out then
		energy = clamp((air - 2) / 14, 0.07, 1)
		if org then
			energy = energy * clamp(0.15 + 0.9 * (org.consciousness or 1), 0.15, 1) * (1 - 0.5 * clamp((org.pain or 0) / 80, 0, 1))
			local stam = org.stamina and org.stamina[1]
			if stam then energy = energy * (0.6 + 0.4 * clamp(stam / 90, 0, 1)) end
		end
		energy = max(energy, 0.06)
	end
	S.vigor = S.vigor + (energy - S.vigor) * BD.Near(dt, out and 6 or 2.5)
	S.energy = S.vigor
	-- slower and slower as the hope goes; a rush of panic brings all of it back for a moment
	local burst = S.burst
	energy = clamp(S.vigor * (1 - 0.5 * S.doom) + 0.55 * burst * min(S.vigor * 1.6, 1), 0, 1)
	-- the first moment is pure panic
	local shock = clamp(1.25 - (now - S.at) / 2.2, 0, 1)
	local heat = clamp(max(S.heat or 0, 0.42 - 0.2 * S.doom, shock, burst), 0, 1) * energy -- nobody just sits there
	local rate = (0.75 + 1.35 * heat + 0.7 * burst) * (0.16 + 0.84 * energy)
	S.phase = (S.phase + dt * rate * pi * 2) % (pi * 200)
	S.roll = (S.roll + dt * (1.6 + 3 * heat + 3.2 * burst) * (0.3 + 0.7 * energy)) % (pi * 200)
	if now >= S.actUntil then NextAct(S, now, heat) end
	local w = S.w
	for i = 1, #GRIP do
		local k = GRIP[i]
		w[k] = w[k] + ((k == S.act and not out and 1 or 0) - w[k]) * BD.Near(dt, 3 + 4 * energy)
	end
	local heave = (w.heave + 0.4 * w.twistout) * energy
	local thrash = min(w.thrash + 0.8 * w.frenzy, 1) * energy
	local tuck, rigid, wring = w.tuck * energy, w.rigid * energy, w.twistout * energy * (S.bend or 1)

	-- the seat: hips on the floor, back against the holder's chest. Standing up
	-- (the wire) the same pose just hangs higher, with the heels on the floor.
	local e = BD.Smooth((now - S.at) / (S.kind == "wire" and 0.45 or 0.85))
	local base = by:GetPos()
	local squeeze = S.squeeze
	local lean = math.rad((S.kind == "wire" and 5 or 17) + 5 * sin(S.roll * 0.7) * energy + 9 * heave + 3 * squeeze - 22 * tuck + 8 * rigid)
	local torso = 23
	local wag = sin(S.roll) * (3 + 11 * heat + 9 * thrash) * energy * (1 - rigid) + 21 * wring     -- side to side
	local twist = sin(S.roll * 0.61 + 1) * (4 + 13 * heat) * energy + sin(S.roll * 1.45) * 24 * thrash + 46 * wring
	if S.punch then
		-- winds up away from the fist and comes round with it
		local t = (now - S.punch.at) / C.PUNCH
		local s = S.punch.side == "L" and 1 or -1
		twist = twist * 0.3 + s * (-30 * BD.Smooth(t / 0.42) + 64 * BD.Smooth((t - 0.5) / 0.3))
		lean = lean - 0.2 * sin(clamp(t / 0.55, 0, 1) * pi)
	end
	local chest = BD.Turn(WUP * cos(lean) - fwd * sin(lean), fwd, wag)
	local chestFront = BD.Turn(BD.Flat(fwd, chest):GetNormalized(), chest, twist)

	local out1 = S.stand and 13 or S.kind == "wire" and 23 or 20
	local root = base + fwd * (out1 + 3 * heave) + left * (wag * 0.16)
	local seat = BD.Floor(root.x, root.y, base.z, 30, 45) or base.z
	local tall = Shoulder(by)
	-- their head under the holder's chin, not in front of the holder's eyes
	local hips = max(seat + 5.6, base.z + tall - (S.kind == "wire" and 15 or 13) - torso * cos(lean))
	if S.stand then
		-- on their toes against the holder; lower as the legs stop helping
		local want = clamp(tall - 25, 14, 33) * clamp(0.45 + 0.75 * energy, 0.45, 1)
		S.high = S.high and S.high + (want - S.high) * BD.Near(dt, 1.8) or want
		hips = max(seat + 6, base.z + S.high + 1.5 * sin(S.roll * 1.3) * heat)
	end
	root.z = hips + heave * 5.5

	local pup = BD.Turn(chest, chestFront, -wag * 0.5)
	pup = (pup + chestFront * (0.12 - 0.35 * heave)):GetNormalized()
	local pf = BD.Flat(chestFront, pup):GetNormalized()

	local o = HOLD
	if e < 1 then
		o = PULL
		root = LerpVector(e, base + S.from, root)
		-- over the ground, not through it
		root.z = max(root.z, (BD.Floor(root.x, root.y, base.z, 34, 45) or seat) + 5)
		pup, pf = Turned(S.fromUp, pup, e), Turned(S.fromFront, pf, e)
		pf = BD.Flat(pf, pup):GetNormalized()
		chest, chestFront = Turned(S.fromChest, chest, e), Turned(S.fromChestFront, chestFront, e)
		chestFront = BD.Flat(chestFront, chest):GetNormalized()
	end
	local pleft = pup:Cross(pf)
	local cleft = chest:Cross(chestFront)

	local ang, k = S.ang or {}, S.k or {}
	S.ang, S.k = ang, k
	for key in pairs(ang) do ang[key] = nil end
	for key in pairs(k) do k[key] = nil end
	ang.pelvis, ang.spine = BD.PelvisAng(pup, pf), BD.SpineAng(chest, chestFront)

	-- the arm under the chin tips the head back; out cold it hangs over the arm
	local nod = out and 34 or -10 - 6 * squeeze + 5 * sin(S.roll * 1.7) * energy
	local shake = out and 0 or sin(S.roll * 1.3) * (6 + 12 * heat) * energy + sin(S.roll * 2.2) * 15 * burst - 14 * wring
	local hup = BD.Turn(BD.Turn(chest, cleft, nod), chest, shake)
	local hfront = BD.Turn(BD.Turn(chestFront, cleft, nod), chest, shake)
	ang.head = BD.HeadAng(hup, BD.Flat(hfront, hup):GetNormalized())

	k.pelvis = S.kind == "wire" and 0.4 or out and 0.35 or 0.5
	k.spine, k.head = 0.75, 0.6

	local pos = BD.Place(body, root, ang)

	-- legs: pedalling, heels digging in; both planted to heave the hips up
	if not legsDead and e > 0.25 then
		for i = 1, 2 do
			local side, s = i == 1 and "R" or "L", i == 1 and -1 or 1
			local hip = pos["th" .. side]
			if hip and P["ca" .. side] then
				local p = S.phase + (i == 1 and 0 or pi)
				local push, lift = 0.5 - 0.5 * cos(p), max(sin(p), 0)
				-- out along the floor with the heel down, back with the knee up
				local far = Lerp(heave, 0.5 + (0.3 + 0.14 * heat) * push, 0.6)
				if S.stand then far = Lerp(heave, 0.05 + (0.12 + 0.22 * heat) * push, 0.42) + 0.3 * (1 - clamp(energy * 1.6, 0, 1)) end
				far = Lerp(tuck, far, 0.36)
				far = Lerp(rigid, far, 0.93)
				local up = (2 + (5 + 9 * heat) * lift + 7 * tuck) * (1 - heave) * (0.4 + 0.6 * energy)
				local way = BD.Turn(BD.Flat(pf, WUP):GetNormalized(), WUP, s * (7 + 5 * heat * sin(S.roll * 0.83 + i)))
				local ankle = hip + way * (body.leg * far) + pleft * (s * 1.5)
				local ground = BD.Floor(ankle.x, ankle.y, base.z, 26, 40) or seat
				ankle.z = ground + body.ankle + up
				if S.kick and S.kick.side == side then
					-- every press of E is a real kick
					local t = (now - S.kick.at) / 0.3
					if t < 1 then
						local f = sin(t * pi)
						ankle = ankle + way * (body.leg * 0.35 * f) + WUP * (8 * f)
					end
				end
				local toe = (way * 0.45 + WUP * 0.9):GetNormalized()
				BD.Leg(body, ang, side, hip, ankle, (WUP * 0.9 + way * 0.3 + pleft * (s * 0.22)):GetNormalized(), pleft, toe)
				local n = 0.4 + 0.35 * energy
				k["th" .. side], k["ca" .. side], k["ft" .. side] = n, n, n * 0.8
			end
		end
	end

	-- arms: fingers under the arm at the throat, prying; now and then one of them
	-- reaches back for the holder's face
	if not out and not broken and e > 0.15 then
		local head = pos.head or (pos.spine + chest * 11)
		local throat = head - chest * 2 + chestFront * 3.4
		for i = 1, 2 do
			local side, s = i == 1 and "R" or "L", i == 1 and -1 or 1
			local shoulder = pos["up" .. side]
			if shoulder and P["fo" .. side] and not org[(i == 1 and "rarm" or "larm") .. "amputated"] then
				local pry = max(sin(S.roll * 2.1 + (i == 1 and 0 or pi)), 0) * (1.5 + 3 * heat) * energy
				local claw = throat + cleft * (s * (3.6 + pry * 0.7)) + chestFront * (1.2 + pry) - chest * (1.4 + (1 - energy) * 7)
				local back = shoulder + chest * (body.arm * 0.66) - chestFront * (body.arm * (0.3 + 0.08 * sin(S.roll * 2.6)))
					+ cleft * (s * (1 + 3 * sin(S.roll * 1.9)))
				local r = max(w["back" .. side], w.eyes * (0.72 + 0.28 * sin(S.roll * 2.3 + i * 1.7))) * energy
				-- the fingers slip off and find the arm again
				if energy < 0.5 then claw = claw - chest * (max(sin(S.roll * 1.1 + i * 2), 0) * 9 * (0.5 - energy) * 2) end
				local wrist = LerpVector(r, claw, back)
				if S.side == side then
					if w.elbow > 0.02 then
						-- into the ribs behind them: drawn forward, driven back
						local b = 0.5 + 0.5 * sin(S.roll * 2.4)
						local at = shoulder + chestFront * Lerp(b * b, 11, 1) - chest * Lerp(b * b, 5, 10) + cleft * (s * 3)
						wrist = LerpVector(w.elbow * min(energy * 2, 1), wrist, at)
					end
					if w.slap > 0.02 then
						-- slapping at the arm with the flat of the hand, harder and harder, for them to stop
						local b = max(sin(S.roll * 2.9), 0) ^ 0.7
						local at = throat + chestFront * (2.5 + 9 * b) + cleft * (s * (3 + 6 * b)) - chest * (2 + 3 * b)
						wrist = LerpVector(w.slap * min(energy * 2.2, 1), wrist, at)
					end
					if w.search > 0.02 then
						-- a hand goes over the floor beside them for something, anything
						local at = shoulder + cleft * (s * (body.arm * 0.5 + 4 * sin(S.roll * 1.3))) + chestFront * (body.arm * (0.32 + 0.3 * sin(S.roll * 0.8)))
						at.z = max(shoulder.z - body.arm * 0.86, seat + 1.6 + 3 * max(sin(S.roll * 2.1), 0))
						wrist = LerpVector(w.search * min(energy * 2.5, 1), wrist, at)
					end
					if w.plead > 0.02 then
						local at = shoulder + chestFront * (body.arm * 0.78) + chest * (2 + 3 * sin(S.roll * 1.7)) + cleft * (s * (2 + 3 * sin(S.roll)))
						wrist = LerpVector(w.plead * 0.9, wrist, at)
					end
				end
				if w.frenzy > 0.02 then
					-- no plan any more: both arms at once, at the arm, the air, the face behind them
					local a, b = sin(S.roll * 2.7 + i * 2.1), sin(S.roll * 1.9 + i * 1.3)
					local at = shoulder + chestFront * (body.arm * (0.42 + 0.3 * a)) + chest * (body.arm * (0.18 + 0.42 * b)) + cleft * (s * (3 + 7 * a * b))
					wrist = LerpVector(w.frenzy * min(energy * 1.7, 1) * 0.85, wrist, at)
				end
				if rigid > 0.02 then
					-- everything locks: arms out in front of them, shaking
					local q = VectorRand(-0.7, 0.7)
					local at = shoulder + chestFront * (body.arm * 0.74) + cleft * (s * body.arm * 0.3) + chest * 1.5 + q
					wrist = LerpVector(rigid, wrist, at)
				end
				local palm, fingers = nil, nil				if S.punch and S.punch.side == side then
					-- drawn in front of the chest, then over the shoulder into the face
					local t = (now - S.punch.at) / C.PUNCH
					local cock = shoulder + chestFront * 12 - chest * 5 - cleft * (s * 4)
					local face = S.punch.face or back
					if t < 0.52 then wrist = LerpVector(BD.Smooth(t / 0.42), wrist, cock)
					else wrist = LerpVector(BD.Smooth((t - 0.52) / 0.3), cock, face) end
				elseif r < 0.5 and w.frenzy < 0.4 and rigid < 0.4 and (S.side ~= side or w.search < 0.4) then
					palm = throat - wrist
					fingers = (cleft * -s + chest * 0.5):GetNormalized()
				end
				local pole = cleft * (s * 0.8) + chestFront * 0.5 - chest * (0.35 - 0.7 * r)
				BD.Arm(body, ang, side, shoulder, wrist, pole, palm, fingers)
				local n = (0.35 + 0.35 * energy) * (S.punch and S.punch.side == side and 1.5 or 1)
				k["up" .. side], k["fo" .. side], k["ha" .. side] = min(n, 0.95), min(n, 0.95), min(n * 0.9, 0.9)
			end
		end
	end

	BD.Follow(body, root, ang, k, dt, o)

	-- stuck behind something, or the holder has walked away from it
	local real = P.spine.phys:GetPos()
	local far = real:DistToSqr(pos.spine) > 34 * 34
	S.lost = far and e >= 1 and (S.lost or 0) + dt or 0
	return S.lost < 0.9
end

---------------------------------------------------------------------------
-- the fight
---------------------------------------------------------------------------
C.PUNCH = 0.68

local function Fitness(ply)
	local org = IsValid(ply) and ply.organism
	if not org then return 1 end
	local stam = org.stamina and org.stamina[1] and clamp(org.stamina[1] / 180, 0, 1) or 1
	local pain = clamp((org.pain or 0) / 90, 0, 1)
	local blood = clamp((org.blood or 5000) / 5000, 0, 1)
	return clamp(0.35 + 0.35 * stam + 0.3 * blood - 0.35 * pain, 0.25, 1)
end

local function Press(S, now)
	if S.punch or not IsValid(S.ply) then return end
	local org = S.ply.organism
	if not org or org.otrub then return end
	if now - (S.pressed or 0) < 0.06 then return end
	S.pressed = now
	S.heat = min((S.heat or 0) + 0.2, 1)
	S.kick = { side = S.kick and S.kick.side == "R" and "L" or "R", at = now }
	local fair = clamp(Fitness(S.ply) / Fitness(S.by), 0.55, 1.6)
	if S.kind == "arm" and S.by.isTraitor then fair = fair * cvTraitor:GetFloat() end -- they know how to hold somebody
	S.meter = min(S.meter + 0.062 * cvEscape:GetFloat() * fair * (0.35 + 0.65 * (S.energy or 1)), 1)
	if S.ply:IsBot() and not cvBotsOut:GetBool() then S.meter = min(S.meter, 0.55) end
	if org.stamina and org.stamina.subadd ~= nil then org.stamina.subadd = org.stamina.subadd + 0.8 end
	if now > (S.rustle or 0) then
		S.rustle = now + 0.28
		S.rag:EmitSound("player/clothes_generic_foley_0" .. math.random(1, 5) .. ".wav", 60, math.random(95, 115), 0.5)
	end
	if S.meter >= 1 then
		S.punch = { at = now, side = math.random(3) == 1 and "L" or "R" }
	end
end

function C.Squeeze(by)
	local rag, S = C.Holding(by)
	if not S or S.punch then return end
	local now = CurTime()
	if now - (S.squeezed or 0) < 0.12 then return end
	local org = by.organism
	if org and org.stamina and org.stamina[1] then
		if org.stamina[1] < 25 then return end
		org.stamina[1] = max(org.stamina[1] - 2.4, 0)
	end
	S.squeezed = now
	S.squeeze = min(S.squeeze + 0.45, 1)
	S.meter = max(S.meter - 0.02, 0)
end

-- the punch lands
local function Out(S)
	local by, ply, rag = S.by, S.ply, S.rag
	hg.BreakChoke(rag)
	if IsValid(ply) then ply:SetNWFloat("ChokeEscapedAt", CurTime()) end
	if not IsValid(by) or not by:IsPlayer() or not by:Alive() then return end

	local away = by:GetPos() - rag:GetPos()
	away.z = 0
	away:Normalize()
	local head = by:GetPos() + Vector(0, 0, Shoulder(by) + 8)
	sound.Play("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", head, 76, math.random(100, 112))
	local org = by.organism
	if org then
		org.painadd = (org.painadd or 0) + 14
		org.disorientation = max(org.disorientation or 0, 1.4)
	end
	if hg.StartNosebleed then hg.StartNosebleed(by, 1, 25) end -- right on the nose
	by:ViewPunch(Angle(-14, math.Rand(-7, 7), math.Rand(-9, 9)))

	-- over backwards off their heels
	if not IsValid(by.FakeRagdoll) then
		hg.AddForceRag(by, 10, away * 900 + WUP * 150, 0.3)
		if by:Crouching() then
			-- from the haunches there is nothing to stumble on: flat on their back
			by.hgVoluntaryFakeAt = CurTime() + 0.05
		elseif hg.NoteKnock then
			hg.NoteKnock(by, away, 48, "head", "punch", nil, ply)
		end
		timer.Simple(0, function()
			if IsValid(by) and by:Alive() and not IsValid(by.FakeRagdoll) then hg.Fake(by) end
		end)
	end
	-- and the one who got out rolls clear
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then phys:AddVelocity(away * -90 + WUP * 25) end
	end
end

-- It dawns on them that they are not getting out: quicker with somebody strong behind them (a
-- brawler holds them on their feet), quicker the less all their pulling does. From then on it
-- comes over them in waves, each weaker than the last, and they get slower in between
local DAWN = { "The arm won't move.", "I can't get out.", "It's not moving. It's not moving!", "No. No, no, no." }
local WAVE = { "I can't get out. I can't get out.", "Let go. Please let go.", "Not like this.", "Somebody. Anybody.", "Air. I need air." }
local LAST = { "I can't feel my hands.", "It's getting quiet.", "So tired.", "Everything is going dark." }
local function Say(S, list, len)
	local ply = S.ply
	if not ply.Notify or ply:IsBot() then return end
	ply:Notify(list[math.random(#list)], len or 2.6, "choke_panic", 0, nil, Color(255, 90, 90))
end

function C.Doom(S, now, dt)
	local strong = clamp(Fitness(S.by) / Fitness(S.ply), 0.7, 1.8)
	local grow = (S.stand and 0.14 or 0.085) * strong * (1 + 0.6 * S.squeeze)
	-- it is working after all: some of it goes again
	S.doom = clamp(S.doom + dt * (S.meter > 0.72 and -0.12 or grow), 0, 1)

	if S.doom > 0.45 and now >= (S.waveAt or 0) then
		S.waves = (S.waves or 0) + 1
		S.waveAt = now + rand(3.2, 4.8) + S.waves * 0.5
		S.waveEnd = now + max(2.4 - S.waves * 0.3, 1)
		S.act, S.actUntil = "frenzy", now + 0.9
		if S.vigor > 0.22 then
			Say(S, S.waves == 1 and DAWN or WAVE)
			local her = ThatPlyIsFemale and ThatPlyIsFemale(S.ply)
			S.rag:EmitSound(her and "breathing/inhale/female/inhale_0" .. math.random(5) .. ".wav" or "breathing/inhale/male/inhale_0" .. math.random(4) .. ".wav", 62, math.random(108, 118))
			S.gasp = now + 1
		end
	end
	local want = S.waveEnd and now < S.waveEnd and max(1 - (S.waves - 1) * 0.16, 0.35) or 0
	S.burst = math.Approach(S.burst, want, dt * (want > S.burst and 5 or 1.1))
	if S.vigor < 0.22 and not S.fading then
		S.fading = true
		Say(S, LAST, 3)
	end
	local p = math.Round(max(S.burst, S.doom * 0.6), 1)
	if S.panicSent ~= p then S.panicSent = p S.ply:SetNWFloat("ChokePanic", p) end
end

local function Step(S, now, dt)
	local rag, by, ply = S.rag, S.by, S.ply
	if not IsValid(by) or rag.StrangleLocked ~= true or rag.Strangler ~= by then C.End(rag) return end
	if by:IsPlayer() and not by:Alive() then hg.BreakChoke(rag) return end
	-- dead in the wire: the body still hangs in it until the one holding lets go
	if S.kind == "wire" and IsValid(ply) and not ply:Alive() then
		ply:SetNWBool("BeingChoked", false)
		ply:SetNWEntity("ChokedBy", NULL)
		if ply.organism then ply.organism.hgChoked = nil end
		S.ply, ply = nil, nil
	end
	if IsValid(ply) and ply.FakeRagdoll ~= rag then hg.BreakChoke(rag) return end

	S.heat = max((S.heat or 0) - dt * 0.55, 0)
	S.squeeze = max(S.squeeze - dt * 1.1, 0)

	local org = IsValid(ply) and ply:Alive() and ply.organism or nil
	if org then
		org.hgChoked = true -- no breath gets in (organism/tier_1/modules/sv_lungs.lua)
		local loss = 26 / cvTime:GetFloat() - 0.6
		loss = max(loss, 0.1) * (1 + 0.5 * S.squeeze)
		if now - S.at > 0.6 and org.o2 and org.o2[1] then org.o2[1] = max(org.o2[1] - loss * dt, 0) end
		if org.adrenalineAdd ~= nil then org.adrenalineAdd = min(org.adrenalineAdd + 0.05 * dt, 4) end
		local long = now - S.at
		if long > 12 and (org.trachea or 0) < 0.6 then org.trachea = min((org.trachea or 0) + dt * 0.008, 0.6) end
		-- held on after they have gone limp
		if org.otrub and org.o2 and (org.o2[1] or 0) < 2 then org.brain = min((org.brain or 0) + dt * 0.012, 1) end

		if by:IsPlayer() and zb and S.kind == "arm" and now >= (S.karma or 0) then
			S.karma = now + 0.5
			local dmg = DamageInfo()
			dmg:SetAttacker(by)
			hook.Run("HomigradDamage", ply, dmg, HITGROUP_RIGHTARM, rag, 0.5 * (zb.MaximumHarm or 10) / 50)
		end

		if org.otrub then
			if not S.gone then
				S.gone = true
				S.meter, S.punch = 0, nil
				if by:IsPlayer() and by.Notify then by:Notify("They've gone limp.", 5, "choke_limp", 0) end
			end
		else
			S.gone = nil
			if ply:IsBot() and cvBots:GetBool() and now >= (S.botNext or S.at + 1) then
				S.botNext = now + rand(0.12, 0.26)
				Press(S, now)
			end
			S.meter = max(S.meter - dt * (0.13 + 0.07 * S.squeeze), 0)
			C.Doom(S, now, dt)
			-- fighting for air
			if now >= (S.gasp or S.at + 1.2) then
				S.gasp = now + rand(1.6, 3)
				local her = ThatPlyIsFemale and ThatPlyIsFemale(ply)
				rag:EmitSound(S.energy and S.energy < 0.4 and "breathing/agonalbreathing_" .. math.random(13) .. ".wav"
					or her and "breathing/inhale/female/inhale_0" .. math.random(5) .. ".wav"
					or "breathing/inhale/male/inhale_0" .. math.random(4) .. ".wav", 55, 100)
			end
		end
		if now >= (S.sent or 0) then
			S.sent = now + 0.1
			local v = math.Round(S.vigor or 1, 1)
			if S.vigorSent ~= v then S.vigorSent = v ply:SetNWFloat("ChokeVigor", v) end
			local m = math.Round(S.meter, 2)
			if S.shown ~= m then
				S.shown = m
				ply:SetNWFloat("ChokeMeter", m)
				if by:IsPlayer() then by:SetNWFloat("ChokeMeter", m) end
			end
		end
	end

	if S.punch then
		if not S.punch.face then
			local aim = Angle(0, S.yaw, 0)
			S.punch.face = by:GetPos() + aim:Forward() * 8 + Vector(0, 0, Shoulder(by) + 8)
		end
		if now - S.punch.at >= C.PUNCH then Out(S) return end
	end

	if Drive(S, now, dt) == false then hg.BreakChoke(rag) end
end

local warned = false
hook.Add("Think", "hg_chokehold", function()
	if next(held) == nil then return end
	local now, dt = CurTime(), min(FrameTime(), 0.05)
	for rag, S in pairs(held) do
		if not IsValid(rag) then
			C.End(rag)
		else
			local ok, err = pcall(Step, S, now, dt)
			if not ok then
				hg.BreakChoke(rag)
				if not warned then warned = true ErrorNoHalt("[chokehold] " .. tostring(err) .. "\n") end
			end
		end
	end
end)

---------------------------------------------------------------------------
-- keys
---------------------------------------------------------------------------
hook.Add("KeyPress", "hg_chokehold", function(ply, key)
	if next(held) == nil or key ~= IN_ATTACK and key ~= IN_JUMP then return end
	local rag, S = C.Holding(ply)
	if not S or S.kind ~= "arm" then return end
	if key == IN_ATTACK then C.Squeeze(ply) else hg.BreakChoke(rag) end
end)

-- the one being held is a ragdoll and often stunned, so their raw keys are read
hook.Add("StartCommand", "hg_chokehold_fight", function(ply, cmd)
	if next(held) == nil then return end
	local rag = ply.FakeRagdoll
	local S = IsValid(rag) and held[rag]
	if not S or S.ply ~= ply then return end
	local use, hit = cmd:KeyDown(IN_USE), cmd:KeyDown(IN_ATTACK)
	if use and not S.useDown then Press(S, CurTime()) end
	if hit and not S.hitDown then C.Stab(S) end
	S.useDown, S.hitDown = use, hit
end)

-- a small blade in the hand of the one being held: into the arm that holds them
local SHARP = { "knife", "shard", "glass", "scalpel", "switchblade", "razor" }
function C.Blade(ply)
	local wep = IsValid(ply) and ply:GetActiveWeapon()
	if not IsValid(wep) then return end
	local class = wep:GetClass():lower()
	for i = 1, #SHARP do
		if class:find(SHARP[i], 1, true) then return wep end
	end
end

function C.Stab(S)
	local now, ply, by = CurTime(), S.ply, S.by
	if S.punch or now < (S.nextStab or 0) or not IsValid(by) or not by:IsPlayer() then return end
	if not ply.organism or ply.organism.otrub then return end
	local wep = C.Blade(ply)
	if not wep then return end
	S.nextStab = now + 0.8
	S.heat, S.act, S.actUntil = 1, "backR", now + 0.6
	local at = by:GetPos() + Vector(0, 0, Shoulder(by) - 2)
	sound.Play("weapons/knife/knife_slash1.wav", at, 70, math.random(95, 110), 0.7)
	if math.random() > 0.5 then return end
	local dmg = DamageInfo()
	dmg:SetDamage(8)
	dmg:SetDamageType(DMG_SLASH)
	dmg:SetAttacker(ply)
	dmg:SetInflictor(wep)
	dmg:SetDamagePosition(at)
	hg.BreakChoke(S.rag)
	by:TakeDamageInfo(dmg)
end

---------------------------------------------------------------------------
-- what someone in a hold can't do
---------------------------------------------------------------------------
hook.Add("CanControlFake", "hg_chokehold", function(_, rag)
	if IsValid(rag) and rag.StrangleLocked == true then return false end
end)
hook.Add("Should Fake Up", "hg_chokehold", function(ply)
	local rag = IsValid(ply) and ply.FakeRagdoll
	if IsValid(rag) and rag.StrangleLocked then return false end
end)
hook.Add("PlayerDeath", "hg_chokehold", function(ply)
	local rag = C.Holding(ply)
	if IsValid(rag) then hg.BreakChoke(rag) end
end)
hook.Add("PlayerDisconnected", "hg_chokehold", function(ply)
	local rag = C.Holding(ply)
	if IsValid(rag) then hg.BreakChoke(rag) end
end)
hook.Add("EntityRemoved", "hg_chokehold", function(ent)
	if held[ent] then C.End(ent) end
end)

-- Voice: the windpipe is shut, so there is none. They are told why, and whoever is near hears
-- what comes out instead
local MUTE = {
	"Your windpipe is pressed shut. Nothing comes out.",
	"You push for a word and the arm crushes it back down your throat.",
	"No air gets past the arm. You can't make a sound.",
	"Your mouth moves. Your throat doesn't let anything through.",
}
util.AddNetworkString("hg_choke_voice")
local function Mute(ply)
	if (ply.hgChokeMute or 0) > CurTime() then return end
	ply.hgChokeMute = CurTime() + 2.2
	ply:Notify(MUTE[math.random(#MUTE)], 3, "choke_no_voice", 0, nil, Color(255, 90, 90))
	local rag = ply.FakeRagdoll
	local S = IsValid(rag) and held[rag]
	if not S or ply.organism and ply.organism.otrub then return end
	S.heat = min((S.heat or 0) + 0.25, 1)
	S.gasp = CurTime() + 1.4
	rag:EmitSound("breathing/agonalbreathing_" .. math.random(13) .. ".wav", 60, math.random(100, 112), 0.8)
end
net.Receive("hg_choke_voice", function(_, ply)
	if ply:GetNWBool("BeingChoked", false) then Mute(ply) end
end)
hook.Add("HG_PlayerCanHearPlayersVoice", "hg_chokehold", function(_, speaker)
	if IsValid(speaker) and speaker:GetNWBool("BeingChoked", false) then return false end
end)
hook.Add("PlayerStartVoice", "hg_chokehold", function(ply)
	if IsValid(ply) and ply:GetNWBool("BeingChoked", false) then Mute(ply) end
end)
hook.Add("HG_CanDoPhrase", "hg_chokehold", function(ply)
	if IsValid(ply) and ply:GetNWBool("BeingChoked", false) then Mute(ply) return true end
end)

-- Typed chat goes through, but as what a squeezed throat makes of it. k: 0 fresh in the hold,
-- 1 about to pass out
local GAG = { "hhk", "gkh", "kkh", "hrk", "ghk", "khh", "hck", "gh" }
function hg.ChokedSpeech(txt, k)
	if not isstring(txt) or txt == "" then return txt end
	k = clamp(k or 0.4, 0, 1)
	local r = math.random
	local out = {}
	for word in string.gmatch(utf8.force(txt), "%S+") do
		if r() < 0.12 + 0.3 * k then out[#out + 1] = GAG[r(#GAG)] .. (r() < 0.5 and "-" or "..") end
		if r() < 0.3 * k then
			out[#out + 1] = GAG[r(#GAG)] -- this one does not make it at all
		else
			local chars = {}
			for _, c in utf8.codes(word) do chars[#chars + 1] = utf8.char(c) end
			local n = #chars
			-- it breaks off somewhere
			local stop = n > 2 and r() < 0.2 + 0.45 * k and r(math.ceil(n * 0.5), n) or n
			local w = {}
			for i = 1, stop do
				local c = chars[i]
				if i == 1 and r() < 0.22 + 0.3 * k then
					for _ = 1, r(1, 2) do w[#w + 1] = c .. "-" end
				end
				local vowel = string.find("aeiouAEIOU", c, 1, true)
				if vowel and r() < 0.25 + 0.4 * k then
					w[#w + 1] = r() < 0.5 and "h" or ""
				elseif i > 1 and r() < 0.06 + 0.16 * k then
					w[#w + 1] = r() < 0.5 and "k" or "g"
				else
					w[#w + 1] = c
				end
			end
			out[#out + 1] = table.concat(w) .. (stop < n and (r() < 0.5 and "-" or "...") or "")
		end
	end
	local s = table.concat(out, " ")
	if r() < 0.35 + 0.5 * k then s = s .. ".. " .. GAG[r(#GAG)] end
	return s
end

hook.Add("HG_PlayerSay", "hg_chokehold", function(ply, tbl, text)
	if not IsValid(ply) or not ply:Alive() or ply.ZC_Neck or not ply:GetNWBool("BeingChoked", false) then return end
	if not istable(tbl) or not isstring(text) or text == "" or string.find(text, "^[!/]") then return end
	local rag = ply.FakeRagdoll
	local S = IsValid(rag) and held[rag]
	local line = hg.ChokedSpeech(text, 1 - (S and S.vigor or 0.5))
	-- (the lack of air makes "..." of it otherwise: whatever is written here later is ignored)
	tbl[1] = nil
	setmetatable(tbl, { __index = function() return line end, __newindex = function() end })
end)
-- and it is still read by whoever is near, however little air is left
hook.Add("HG_PlayerCanSeePlayersChat", "hg_chokehold", function(listener, speaker)
	if not IsValid(speaker) or not IsValid(listener) or not speaker:Alive() or not speaker:GetNWBool("BeingChoked", false) then return end
	if speaker.organism and speaker.organism.otrub then return end
	if listener == speaker or listener:GetPos():DistToSqr(speaker:GetPos()) < 900 * 900 and listener:TestPVS(speaker) then return true end
end)

---------------------------------------------------------------------------
-- choke_test        a bot is dropped in front of you and you hold it
-- choke_test me     a bot holds you: mash E
-- choke_test stop
---------------------------------------------------------------------------
concommand.Add("choke_test", function(ply, _, args)
	if not IsValid(ply) or not ply:IsAdmin() then return end
	if args[1] == "stop" then
		for rag in pairs(held) do hg.BreakChoke(rag) end
		return
	end
	local bot
	for _, p in player.Iterator() do
		if p:IsBot() and p:Alive() and not IsValid(p.FakeRagdoll) then bot = p break end
	end
	if not bot then ply:ChatPrint("Needs a living, standing bot (type bot in the console).") return end
	local by, victim = ply, bot
	if args[1] == "me" then by, victim = bot, ply end
	local aim = Angle(0, ply:EyeAngles().y, 0)
	bot:SetPos(ply:GetPos() + aim:Forward() * 34 + WUP * 4)
	if by == bot then bot:SetEyeAngles(Angle(0, aim.y + 180, 0)) end
	timer.Simple(0.1, function()
		if not IsValid(by) or not IsValid(victim) then return end
		if not IsValid(victim.FakeRagdoll) then hg.Fake(victim, nil, nil, true) end
		timer.Simple(0.9, function()
			if not IsValid(by) or not IsValid(victim) or not IsValid(victim.FakeRagdoll) then return end
			local hands = by:GetWeapon("weapon_hands_sh")
			if not IsValid(hands) then hands = by:Give("weapon_hands_sh") end
			if not IsValid(hands) then ply:ChatPrint("No hands.") return end
			by:SelectWeapon("weapon_hands_sh")
			timer.Simple(0.1, function()
				if IsValid(hands) and IsValid(victim) and IsValid(victim.FakeRagdoll) then hands:StartChoke(victim.FakeRagdoll, true) end
			end)
		end)
	end)
end)