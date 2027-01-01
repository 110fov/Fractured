-- Fractured: ragdoll stumbling. Someone who is knocked down tries to stay up first.
--
-- The body is an upside down pendulum: the hips fall away from the foot they stand
-- on, and the only way to stop that is to put the other foot where they are falling
-- to. Every step here is worked out from that, on the ground that is really there,
-- so nobody plays an animation: how they stagger follows from where they were hit,
-- how hard, how fast they were moving and what shape they are in. The pose is
-- then handed to homigrad/fake/sv_body_drive.lua, which moves the ragdoll.
--
-- stumbling_enabled 0/1      master switch
-- hg_stumble_chance 0-1      share of knockdowns that stumble (1 = every one)
-- hg_stumble_recover 0-1     how often good balance ends in staying on their feet
-- hg_stumble_legshots 0/1    shots in the legs make people stumble
-- hg_stumble_debug 0/1       prints why a stumble started, did not start, ended
-- hg_stumble_test [speed] [front|back|left|right] [head|chest|gut|legl|legr]
--                 [blunt|sharp|punch|kick|drop|legs|bullet|shove]             admins
-- hg_stumble_trip 0/1        they fall over props and bodies in their way
-- hg_trip_test [body|crate|low|tall] [front|back|left|right]                 admins
-- hg_stumble_steer 0/1       the view turns them, W/S push on or hold back
-- hg_stumble_balance 0/1     A and D keep the balance (homigrad/sh_balance.lua)
-- hg_manual_stumble 0/1      pressing the fake key twice quickly stumbles
if not SERVER then return end

hg = hg or {}

local cvDebug = CreateConVar("hg_stumble_debug", "0", 0, "Print why stumbles start, fail and end", 0, 1)
local cvEnabled = CreateConVar("stumbling_enabled", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Ragdoll stumbling on (1) / off (0)", 0, 1)
local cvChance = CreateConVar("hg_stumble_chance", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Share of knockdowns that stumble", 0, 1)
local cvRecover = CreateConVar("hg_stumble_recover", "0.55", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "How often someone who gets their balance back stays on their feet", 0, 1)
local cvLegs = CreateConVar("hg_stumble_legshots", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Shots in the legs make people stumble", 0, 1)
local cvManual = CreateConVar("hg_manual_stumble", "0", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Pressing the fake key twice quickly stumbles", 0, 1)

-- An older version was saved as off in the server's settings, and a saved 0 beats the
-- default above: switched on once. After that, whatever the owner sets stays.
local function TurnOnOnce()
	if cookie.GetNumber("hg_stumble_build", 0) >= 5 then return end
	cookie.Set("hg_stumble_build", "5")
	cvEnabled:SetBool(true)
	cvChance:SetFloat(1)
end
TurnOnOnce()

local function SDebug(msg)
	if cvDebug:GetBool() then print("[hg_stumble] " .. msg) end
end

local IsValid, CurTime, hook_Run = IsValid, CurTime, hook.Run
local rand, random, clamp, min, max, abs = math.Rand, math.random, math.Clamp, math.min, math.max, math.abs
local sin, cos, sqrt, exp, pi = math.sin, math.cos, math.sqrt, math.exp, math.pi
local WUP, ZERO = Vector(0, 0, 1), Vector(0, 0, 0)

hg.RagdollReactions = hg.RagdollReactions or {}
hg.RagdollReactions.Stumble = {
	Cooldown = 0.8,          -- after a stumble, same body
	Duration = {1.7, 4.4},   -- how long they fight for it
	DoubleFakeWindow = 0.5,
	MaxStartSpeed = 700,     -- faster than this the body was thrown
	RunSpeed = 250,          -- what the feet can keep up with: slowed to this at the start
	InstantDamage = 140,     -- a hit this big drops the body on the spot
	DisruptMax = 85,         -- damage during a stumble that ends it
	Fall = {kick = 0.75, legs = 0.75, drop = 1},   -- how often these end on the floor
	MinDamage = 15,          -- what counts as a real hit
	Reach = 25,              -- longest step, seen from the hips
	Gravity = 520,           -- how fast they lose their balance
	LegRunning = 0.92,       -- shot in the leg while running: chance to stumble
	LegStanding = 0.45,      -- the same while walking or standing
	RunningFrom = 165,       -- units a second
}

local Cfg = hg.RagdollReactions.Stumble
local stumbling = setmetatable({}, {__mode = "k"})
local asking = false

local function Flat2(v) return Vector(v.x, v.y, 0) end
local function Smooth(x)
	x = clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function Near(dt, rate) return 1 - exp(-dt * rate) end
local function Finite(v) return v.x == v.x and v.y == v.y and v.z == v.z end
local function Other(side) return side == "R" and "L" or "R" end

local function GetBonePhys(rag, boneName)
	local boneID = rag:LookupBone(boneName)
	if not boneID then return end
	local pb = rag:TranslateBoneToPhysBone(boneID)
	if not pb or pb < 0 or pb >= rag:GetPhysicsObjectCount() then return end
	return rag:GetPhysicsObjectNum(pb)
end

---------------------------------------------------------------------------
-- may they stumble at all
---------------------------------------------------------------------------
local function LegGone(org, side)
	local leg = side == "L" and "lleg" or "rleg"
	return org[leg .. "amputated"] or (org[leg] or 0) >= 1 or org[leg .. "dislocation"] or false
end

-- Kicking from the floor (homigrad/fake/sv_ragdoll_kicks.lua). Its two timers are 0, not nil, on every
-- body that is not kicking, and 0 counts as true in Lua: compare them, never just test them.
local function FloorKick(rag)
	return rag.fracKicking or (rag.leftKickStartTime or 0) > 0 or (rag.rightKickStartTime or 0) > 0
end

-- Is something else moving this body, or can it not stand at all? Returns why.
local function BodyBusy(ply, rag, amputee)
	local time = CurTime()
	local org = ply.organism

	if not org then return "no organism" end
	if org.otrub then return "unconscious" end
	-- (caught their balance would stand them up by force, out of a body that is being deleted)
	if rag:IsFlagSet(FL_DISSOLVING) then return "disintegrating" end
	if not org.canmove or (org.spine1 or 0) >= (hg.organism and hg.organism.fake_spine1 or 1) then return "paralysed" end
	if (org.llegamputated or org.rlegamputated) and not amputee then return "leg amputated" end
	if LegGone(org, "L") and LegGone(org, "R") then return "both legs broken" end
	if org.seizureActive then return "seizure" end
	if hg.IsForcedDown and hg.IsForcedDown(ply) then return "forced down" end
	if ply:InVehicle() then return "in a vehicle" end
	if ply:WaterLevel() >= 2 or rag:WaterLevel() >= 2 then return "in water" end
	if IsValid(rag.AnimModule) or IsValid(ply.GetupAnim) or ply.GetupRaising or (ply.WWE_HoldDownUntil or 0) > time then return "an animation has the body" end
	if (ply.MH_HoldUntil or 0) > time then return "execution" end
	if IsValid(rag.Strangler) or rag.StrangleLocked or rag.hgChoke then return "being choked" end
	if FloorKick(rag) or ply:GetNWFloat("InLegKick", 0) > time or ply:GetNWFloat("InDropkick", 0) > time then return "kicking" end
	if hg.RagdollCombatInUse and hg.RagdollCombatInUse(ply) then return "ragdoll combat" end
	if hg.Motor and hg.Motor.Busy and hg.Motor.Busy(rag, 4) then return "a reflex has the body" end

	local E = hg.Euphoria
	if E then
		if E.Stiffened and E.Stiffened[rag] then return "stiffened" end
		if E.Get and E.Get(rag) then return "posture" end
	end

	-- a bullet's half second stun does not lock the legs, a taser does; every
	-- other blocked control means another system owns the body
	local stun = (org.stun or 0) - time
	if stun > 1.5 then return "stunned" end
	if stun <= 0 and not ply.ZC_Neck then
		asking = true
		local ok, taken = pcall(hook_Run, "CanControlFake", ply, rag)
		asking = false
		if ok and taken ~= nil then return "another system has the body" end
	end
end

-- who is carrying what: asked once for all bodies, not by every one of them for itself
local carried, carriedAt = {}, -1
local function BeingCarried(rag)
	if rag:IsPlayerHolding() then return true end
	local now = CurTime()
	if now - carriedAt > 0.08 or now < carriedAt then
		carried, carriedAt = {}, now
		for _, p in player.Iterator() do
			local wep = p:GetActiveWeapon()
			if IsValid(wep) and wep.GetCarrying then
				local ok, what = pcall(wep.GetCarrying, wep)
				if ok and IsValid(what) then carried[what] = true end
			end
		end
	end
	return carried[rag] == true
end

-- 0 (barely standing) to 1.1 (fresh)
local function Shape(org)
	local s = 1.05
	s = s - 0.45 * clamp((org.pain or 0) / 70, 0, 1)
	s = s - 0.45 * clamp((4600 - (org.blood or 5000)) / 2200, 0, 1)
	s = s - 0.4 * clamp(1 - (org.consciousness or 1), 0, 1)
	s = s - 0.3 * clamp((org.disorientation or 0) / 4, 0, 1)
	s = s + 0.18 * clamp((org.adrenaline or 0) / 1.5, 0, 1)
	return clamp(s, 0.25, 1.1)
end

---------------------------------------------------------------------------
-- the hit: what it does to the balance
---------------------------------------------------------------------------
-- hit = {part = "head"|"chest"|"gut"|"legL"|"legR"|"armL"|"armR"|"body", dir, damage, bullet}
-- most speed a blow can give, whatever it was: nobody flies off a tap on the head
local SHOVE = {blunt = 105, sharp = 80, punch = 95, kick = 150, drop = 215, legs = 85, bullet = 110, shove = 190, stump = 80}
local function TakeHit(st, hit)
	local dir = hit.dir and Flat2(hit.dir) or ZERO
	if dir:LengthSqr() > 0.0001 then dir:Normalize() st.push = dir end
	local d = clamp(hit.damage or 30, 0, 120)
	local shove = min(hit.speed or (hit.bullet and 40 + d * 0.8 or 34 + d * 1.5), SHOVE[hit.kind or "blunt"] or 120)
	local part = hit.part or "body"
	local lean = d / 60
	local across = dir:Dot(st.left) -- + = pushed to their left
	local now = CurTime()

	-- Met on the way: whoever goes one way and is hit from there is stopped dead and sent
	-- back. Hit from behind it throws them on. A kick does it for sure, the rest has to be hard
	local into = dir:Dot(st.V)
	if dir ~= ZERO and part ~= "legL" and part ~= "legR" and not st.neck and not st.fire
		and (hit.kind == "kick" or (hit.kind == "blunt" or hit.kind == "punch" or hit.kind == "shove" or hit.kind == "drop") and d >= 22) then
		local kick = hit.kind == "kick" or hit.kind == "drop"
		if into < -15 then
			st.V = st.V - dir * (into * (kick and 1 or 0.75))
			if st.carry then st.carry = st.carry - dir * min(st.carry:Dot(dir), 0) end
			st.go = (st.go or ZERO) - dir * min((st.go or ZERO):Dot(dir), 0)
			-- the chest was ahead of the feet: now it is behind them
			st.lean = st.lean - dir * (min(st.lean:Dot(dir), 0) * 0.8)
			st.leanV = st.leanV + dir * clamp(-into * 0.016, 0.4, 2.6)
			st.nodV = st.nodV + 170 * (dir:Dot(st.front) >= 0 and -1 or 1)
			shove = min(shove * (kick and 1.12 or 1), 190)
			st.flung = kick and "flung" or random() < 0.6 and "flung" or nil
			st.look = nil
		elseif into > 70 and kick then
			st.leanV = st.leanV + dir * 1.9
			st.flung = "lurch"
		end
	end
	-- where it came from decides how they go: from behind, from the side, from below
	if not st.flung and dir ~= ZERO and not st.neck and not st.fire and d >= 8 and (hit.kind == "punch" or hit.kind == "blunt" or hit.kind == "kick") then
		local along = dir:Dot(st.front)
		if part == "head" and (hit.dir.z or 0) > 0.4 and along < 0 then
			st.flung = "heels"
			st.nodV = st.nodV - 160
		elseif part == "head" and along > 0.55 then
			st.flung = "pitch"
			st.leanV = st.leanV + st.front * 1.6
			st.nodV = st.nodV + 190
		elseif part == "head" and abs(across) > 0.72 and random() < 0.65 then
			st.flung = "spinout"
			st.twistV = st.twistV + (across > 0 and 1 or -1) * 120
		elseif (part == "body" or part == "chest" or part == "gut") and along > 0.55 then
			st.flung = "arch"
			st.leanV = st.leanV - st.front * 0.9
			st.nodV = st.nodV - 170
		end
	end
	st.slopeKick = hit.kind == "kick" and st.slope and st.slope:Dot(dir) > 0.06 or st.slopeKick
	if st.slopeKick and hit.kind == "kick" then st.flung = "downhill" end

	-- from the side: the feet have to cross over to get under them
	if abs(across) > 0.72 and part ~= "legL" and part ~= "legR" and not st.neck and not st.fire then
		st.side = {s = across > 0 and 1 or -1, at = now, till = now + rand(1, 1.7), kicked = hit.kind == "kick"}
		-- ribs first: they bend towards the side it came from
		if part ~= "head" then st.fold = {dir = -dir, at = now, k = 0.3 + 0.2 * lean} end
	end

	if hit.kind == "stump" then
		-- the shoulder is wrenched round with the arm; the rest of them folds up over it
		st.V = st.V + dir * shove
		st.twistV = st.twistV + (part == "armL" and 1 or part == "armR" and -1 or 0) * (dir:Dot(st.front) < 0.2 and 1 or -1) * rand(190, 270)
		st.leanV = st.leanV + st.front * 3.2 + dir * 1.5
		st.nodV = st.nodV + 220
		st.tuck = 1
	elseif hit.kind == "kick" and part ~= "legL" and part ~= "legR" then
		-- a foot in the body: the middle is driven away and everything else stays
		-- behind for a moment, so they fold round the place that was hit
		-- (nobody folds backwards as far as forwards)
		if dir ~= ZERO then st.fold = {dir = -dir, at = now, k = (part == "head" and 0.4 or 0.85) * rand(0.9, 1.1) * (dir:Dot(st.front) > 0.5 and 0.42 or 1)} end
		st.V = st.V + dir * shove
		st.tuck, st.short = 1, 1
		st.twistV = st.twistV + clamp(hit.turn or rand(-50, 50), -90, 90) * 0.5
		if part == "head" then
			st.nodV = st.nodV + 260 * (dir:Dot(st.front) >= 0 and 1 or -1)
			st.daze, st.headHit = min(st.daze + 0.35, 1), true
		end
	elseif part == "head" then
		-- the head goes first and takes the shoulders with it, the feet have to catch up
		st.leanV = st.leanV + dir * (1.8 + 4.2 * lean)
		st.nodV = st.nodV + 420 * (0.4 + lean) * (dir:Dot(st.front) >= 0 and 1 or -1)
		st.V = st.V + dir * shove * 0.75
		st.daze = min(st.daze + 0.25 + 0.5 * lean, 1)
		st.headHit = true
		-- the lights flicker: a few steps, then the floor
		if d > 30 then st.endTime = min(st.endTime, CurTime() + rand(0.9, 2.6) * (1.25 - 0.4 * lean)) end
	elseif part == "gut" then
		-- folds over the place that hurts, whichever way it came from
		st.leanV = st.leanV + dir * (0.8 * lean) + st.front * (2.2 + 1.6 * lean)
		st.V = st.V + dir * shove
	elseif part == "legL" or part == "legR" then
		local side = part == "legL" and "L" or "R"
		st.weak[side] = max(st.weak[side], clamp(0.7 + 0.5 * lean, 0, 1.2))
		st.V = st.V + dir * shove * 0.35
		-- the upper body carries on while the leg stays behind
		st.leanV = st.leanV + st.V * 0.008 + st.left * (side == "L" and 1.1 or -1.1)
	elseif part == "armL" or part == "armR" then
		st.twistV = st.twistV + (part == "armL" and 1 or -1) * (dir:Dot(st.front) < 0 and 1 or -1) * (160 + 160 * lean)
		st.V = st.V + dir * shove * 0.6
		st.leanV = st.leanV + dir * (0.8 * lean)
	else
		-- off the middle it turns them as well
		st.leanV = st.leanV + dir * (2.4 + 2.6 * lean)
		st.twistV = st.twistV + (hit.turn or rand(-60, 60)) * (0.6 + lean)
		st.V = st.V + dir * shove
	end
	st.skill = clamp(st.skill - d * (hit.bullet and 0.0016 or 0.0024), 0.2, 1.15)
	if hg.Balance then hg.Balance.Hit(st, dir, lean) end

	-- (the hands go where it hurts by themselves: homigrad/fake/sv_wound_hold.lua)
	-- and they look round for who it was, more often when it came from behind
	local att = hit.from
	if IsValid(att) and hg.StumbleMoves then
		local to = Flat2(att:GetPos() - st.X)
		if to:LengthSqr() > 100 then
			to:Normalize()
			local seen = to:Dot(st.front)
			if seen < 0.75 and random() < (seen < -0.3 and 0.6 or 0.45) * (st.neck and 0.7 or 1) then hg.StumbleMoves.LookAt(st, att, CurTime()) end
		end
	end
end

---------------------------------------------------------------------------
-- was that punch expected
---------------------------------------------------------------------------
-- Who is in a fight, and sees it coming, has their feet set for it: they are pushed about less
-- and mostly stay up. A punch out of nowhere, or from behind, does all it ever did.
local FIGHT = 8           -- seconds a fight goes on after the last blow between the two
local READY = {
	hit = 0.65,           -- what the punch does to their balance
	fall = 0.35,          -- times how often it ends on the floor
	skill = 0.2,          -- better feet
	time = 0.75,          -- and they have it back sooner
	disrupt = 0.5,
}

-- ply was hit by from: from now on they both know
local function NoteFight(ply, from, time)
	local mine, theirs = ply.hgFoes, from.hgFoes
	if not mine then mine = setmetatable({}, {__mode = "k"}) ply.hgFoes = mine end
	if not theirs then theirs = setmetatable({}, {__mode = "k"}) from.hgFoes = theirs end
	local a = mine[from]
	if not a or time - a.last > FIGHT then a = {first = time} mine[from] = a end
	a.last = time
	-- (whoever hit first has been at it from the start)
	local b = theirs[ply]
	if not b or time - b.last > FIGHT then b = {} theirs[ply] = b end
	b.first, b.last = 0, time
end

local function Expected(ply, from, time)
	if not IsValid(from) then return false end
	local rag = ply.FakeRagdoll
	local st = IsValid(rag) and stumbling[rag]
	local a = IsValid(rag) and rag or ply
	local b = from:IsPlayer() and IsValid(from.FakeRagdoll) and from.FakeRagdoll or from
	local to = Flat2(b:GetPos() - a:GetPos())
	if to:LengthSqr() > 1 then
		to:Normalize()
		-- (thrown round by the last one, they still know where the other is)
		if Angle(0, ply:EyeAngles().y, 0):Forward():Dot(to) < (st and st.ready and -0.3 or 0.2) then return false end
	end
	-- the two are at it already; the first blow itself does not count, nor what comes right with it
	local foe = ply.hgFoes and ply.hgFoes[from]
	if foe and time - foe.last < FIGHT and time - foe.first > 0.5 then return true end
	-- or they stand there with their fists or their guard up
	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) then return false end
	return wep.GetFists and wep:GetFists() or wep.GetBlocking and wep:GetBlocking() or false
end

---------------------------------------------------------------------------
-- start
---------------------------------------------------------------------------
-- which way tilted ground goes down, as long as it is steep; nil = level enough
local function Tilt(normal)
	if normal and normal.z < 0.985 and normal.z > 0.55 then return Vector(normal.x, normal.y, 0) end
end

local function TryStart(rag, ply, hit, force, duration, o)
	local BD = hg.BodyDrive
	if not cvEnabled:GetBool() then return false, "stumbling_enabled is 0" end
	local SM = hg.StumbleMoves
	if not BD or not SM then return false, "sv_body_drive.lua or sv_stumble_moves.lua did not load" end
	if not IsValid(rag) or not IsValid(ply) or not ply:Alive() then return false, "no body" end
	if ply.FakeRagdoll ~= rag then return false, "not this player's body" end
	if stumbling[rag] then return false, "already stumbling" end

	local time = CurTime()
	if not force and (rag.stumbleCD or 0) > time then return false, "cooldown" end
	local busy = BodyBusy(ply, rag, o and o.amputee)
	if busy then return false, busy end
	if BeingCarried(rag) then return false, "being carried" end

	local body = BD.Build(rag)
	if not body or not (body.parts.thR and body.parts.caR and body.parts.thL and body.parts.caL and body.parts.ftR and body.parts.ftL) then
		return false, "this model's ragdoll has no hips, chest or legs"
	end

	local P = body.parts
	local at, vel = P.pelvis.phys:GetPos(), P.pelvis.phys:GetVelocity()
	if abs(vel.z) > 260 or vel:Length2D() > Cfg.MaxStartSpeed then return false, "thrown or falling" end
	local floor = BD.Floor(at.x, at.y, at.z, 0, 70)
	if not floor then return false, "no ground under the hips" end
	-- somebody who was crouching starts from down there; anybody else that low is lying
	local crouch = ply.hgFakeCrouched and time - (ply.hgFakedAt or 0) < 1.5
	if at.z - floor < body.hip * (crouch and 0.2 or 0.55) then return false, "already down" end
	crouch = crouch and at.z - floor < body.hip * 0.8

	local org = ply.organism
	local pup, front = BD.PelvisFrame(body)
	front = Flat2(front)
	if front:LengthSqr() < 0.05 then front = ply:GetForward() front.z = 0 end
	if front:LengthSqr() < 0.0001 then front = Vector(1, 0, 0) end
	front:Normalize()

	o = o or {}
	local st = {
		ply = ply, rag = rag, body = body, startTime = time,
		endTime = time + (duration or rand(Cfg.Duration[1], Cfg.Duration[2])),
		disrupt = 0, nextBusyCheck = time + 0.1,
		X = Flat2(at), V = Flat2(vel), front = front, left = WUP:Cross(front),
		z = at.z, zv = clamp(vel.z, -60, 20), floor = floor,
		lean = Flat2(pup) * 0.7, leanV = Vector(0, 0, 0), twist = 0, twistV = 0, nod = 0, nodV = 0, turn = 0,
		amputee = o.amputee, worn = 0, level = 1, short = 0, tuck = 0, bent = Vector(0, 0, 0),
		weak = {L = LegGone(org, "L") and 1.2 or (org.lleg or 0) * 0.5, R = LegGone(org, "R") and 1.2 or (org.rleg or 0) * 0.5},
		gone = {L = LegGone(org, "L"), R = LegGone(org, "R")},
		skill = o.skill or Shape(org) * rand(0.5, 0.95), daze = 0, bad = 0,
		low = 0, lowTo = 0, crouch = crouch, fire = o.fire,
		hopsLeft = random(1, 3), neck = o.neck, noRecover = o.noRecover, seed = rand(0, 100), swingSide = 0,
		arm = {L = {a = 20, o = 14, r = 0, e = 30}, R = {a = 20, o = 14, r = 0, e = 30}},
	}
	-- the blow throws the ragdoll about; what counts is how fast they were going
	local over, most = st.V:Length(), Cfg.RunSpeed
	if ply.hgFakeSpeed and time - (ply.hgFakedAt or 0) < 0.5 then most = min(most, ply.hgFakeSpeed + 45) end
	if o.vel then st.V = Flat2(o.vel) over = st.V:Length() most = Cfg.RunSpeed end
	if over > most then st.V = st.V * (most / over) end

	-- the feet start where they are; one that is off the ground is on its way down
	st.feet = {}
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local ank = P["ft" .. side].phys:GetPos()
		local z = BD.Floor(ank.x, ank.y, at.z, 0, 80) or floor
		st.feet[side] = {side = side, pos = Vector(ank.x, ank.y, z), at = Vector(ank), front = Vector(front), up = ank.z - z - body.ankle, planted = true, since = time - 0.2, lift = 0}
	end
	local a, b = st.feet.R, st.feet.L
	if max(a.up, b.up) > 5 then
		local f = a.up > b.up and a or b
		f.planted = false
		f.swing = {from = Vector(f.at), t = 0.35, time = 0.28, to = Vector(f.pos)}
	end

	-- on a hill it is a different matter from the first blow on
	local _, ground = BD.Floor(at.x, at.y, at.z, 0, 90)
	st.slope = Tilt(ground)

	-- what hit them, and whether they will still be standing at the end of it
	local kind = o.fire and "fire" or o.neck and (st.V:Length() > 130 and "neckrun" or "neck") or hit and hit.kind or "shove"
	-- shot in the leg: that is a limp, whatever it was
	if (kind == "bullet" or kind == "sharp") and hit and (hit.part == "legL" or hit.part == "legR") then kind = "legs" st.limpLeg = hit.part == "legL" and "L" or "R" end
	SM.Begin(st, kind, time)
	-- they saw it coming (Expected)
	st.ready = hit and hit.ready and kind == "punch" or nil
	if hit then TakeHit(st, st.ready and setmetatable({damage = (hit.damage or 30) * READY.hit}, {__index = hit}) or hit) st.nextMove, st.flung = st.flung, nil end
	if st.ready then st.skill = min(st.skill + READY.skill, 1.15) end
	local odds = hit and hit.fall or Cfg.Fall[kind]
	st.willFall = o.noRecover or st.neck or st.gone.L or st.gone.R
		or random() < (odds or 1 - cvRecover:GetFloat() * clamp(st.skill * 1.25, 0.25, 1.2) * (st.headHit and 0.6 or 1)) * (st.ready and READY.fall or 1)
	if st.ready and not st.willFall and not duration then st.endTime = time + (st.endTime - time) * READY.time end
	if crouch then
		-- up out of the crouch while they try to catch it, but seldom all the way
		st.low = clamp(1 - (at.z - floor) / body.hip, 0, 0.6)
		st.lowTo = st.low * rand(0.2, 0.65)
		if kind == "kick" or kind == "legs" or kind == "drop" then
			-- no stance to speak of: a kick always puts them on the floor
			st.willFall, st.kickedLow, st.lowTo = true, true, st.low * rand(0.8, 1)
			st.endTime = time + (random() < 0.45 and rand(0.06, 0.18) or rand(0.4, 1))
		elseif o.neck then
			st.endTime = time + (st.endTime - time) * 0.7
		elseif not o.fire and not duration then
			st.endTime = min(st.endTime, time + rand(0.8, 2.4))
			st.willFall = st.willFall or random() < (st.ready and 0.15 or 0.4)
		end
	end
	stumbling[rag] = st
	st.odd = rag:EntIndex() % 2
	rag.stumbleCD = time + Cfg.Duration[2] + Cfg.Cooldown

	-- hands off whatever they were holding on to: the legs are busy enough
	for _, grip in ipairs({"ConsLH", "ConsRH"}) do
		if IsValid(rag[grip]) then rag[grip]:Remove() rag[grip] = nil end
	end
	return true
end

local function StartStumble(rag, ply, ...)
	-- a charged kick (homigrad/sh_kick_charge.lua) puts them on the floor
	if IsValid(ply) and (ply.hgNoStumble or 0) > CurTime() then return false, "kicked down" end
	if hg.StaysUp and hg.StaysUp(ply) then return false, "nothing makes this one stumble" end
	local ok, why = TryStart(rag, ply, ...)
	local who = IsValid(ply) and ply:Nick() or "?"
	if ok then
		local st = stumbling[rag]
		SDebug(string.format("%s: stumble started (hit: %s, speed %d, balance %.2f%s%s)", who, (...) and (...).part or "none", st.V:Length(), st.skill, st.ready and ", expected" or "", st.willFall and ", will fall" or ""))
	else
		SDebug(who .. ": no stumble: " .. tostring(why))
	end
	return ok, why
end

local function EndStumble(rag, why)
	local st = stumbling[rag]
	if not st then return end
	stumbling[rag] = nil
	if hg.Balance then hg.Balance.Stop(st) end
	if hg.StumbleArm then hg.StumbleArm.Set(st.ply, 0) end
	if IsValid(rag) then rag.stumbleCD = CurTime() + Cfg.Cooldown end
	SDebug(string.format("%s: stumble ended after %.1fs, %d steps: %s", IsValid(st.ply) and st.ply:Nick() or "?", CurTime() - st.startTime, st.steps or 0, why or "stopped"))
end

-- the balance is gone: from here on it is a fall, with the hands out
-- trip: what they fell over (fake/sv_stumble_trip.lua)
local function StartFall(st, time, why, trip, wall)
	if st.fall then return end
	if hg.Balance then hg.Balance.Stop(st) end
	-- losing it with a wall there anyway: down along that
	wall = wall or not trip and not st.neck and not st.over and (st.wallHeld or 0) > 0.15 and st.wallAt or nil
	-- hurt on the way down is one thing, standing still and then dropping another:
	-- it goes where they are already going
	local dir = st.V + st.lean * 110 + (st.go or ZERO) * 0.6
	if dir:LengthSqr() < 400 then dir = st.front * (random(3) == 1 and -1 or 1) + st.left * rand(-0.8, 0.8) end
	dir.z = 0
	dir:Normalize()
	-- on a hill that is down the hill
	local hill = st.slope and st.slope:Length() > 0.2 and not trip and not st.neck
	if hill then dir = dir + st.slope:GetNormalized() * 1.6 dir:Normalize() end
	local name, path, secs
	if trip then
		dir = trip.dir
		name, path, secs = hg.StumbleTrip.Fall(st, trip)
	else
		name, path, secs = hg.StumbleMoves.PickFall(st, dir)
	end
	if st.amputee and not trip then
		local arm = st.amputee == "larm" or st.amputee == "rarm"
		local s = string.sub(st.amputee, 1, 1) == "l" and 1 or -1
		dir = arm and st.front * 0.5 - st.left * (s * 0.85) or st.left * (s * 0.9) + st.front * 0.35
		dir:Normalize()
		name = arm and "stump" or "topple"
		path, secs = hg.StumbleMoves.Falls[name].f, rand(unpack(hg.StumbleMoves.Falls[name].secs))
	end
	if hill and (name == "knees" or name == "kneel") then name, path = "topple", hg.StumbleMoves.Falls.topple.f secs = rand(unpack(hg.StumbleMoves.Falls.topple.secs)) end
	if st.kind == "legs" and name == "dive" and random() < 0.5 then name, path = "knees", hg.StumbleMoves.Falls.knees.f end
	st.fall = {at = time, dir = dir, why = why, name = name, path = path, secs = secs * (1.1 - 0.15 * st.daze) * (name ~= "kneel" and 1 - 0.45 * st.low or 1), z0 = max(st.z - st.floor, st.crouch and 15 or 20), off = 0,
		roll = rand(-32, 32), sink = clamp(st.weak.L + st.weak.R + st.daze * 0.6, 0, 1), side = random(2) == 1 and "L" or "R", hand = random(3) > 1 and (random(2) == 1 and "L" or "R") or nil}
	st.fall.trip = trip
	if wall then
		local F = hg.StumbleMoves.Falls.wall
		local along = WUP:Cross(wall)
		if along:Dot(st.V) < 0 then along = -along end
		wall = Flat2(wall) wall:Normalize()
		st.fall.name, st.fall.path, st.fall.secs = "wall", F.f, rand(unpack(F.secs))
		st.fall.dir, st.fall.wall = (along - wall * 0.45):GetNormalized(), wall
		st.fall.roll = clamp(math.AngleDifference(wall:Angle().y, st.front:Angle().y), -120, 120)
		st.V = st.V * 0.25
		st.rag:EmitSound("physics/body/body_medium_scrape_smooth_loop1.wav", 58, 88, 0.35)
		local rag = st.rag
		timer.Simple(st.fall.secs * 0.75, function() if IsValid(rag) then rag:StopSound("physics/body/body_medium_scrape_smooth_loop1.wav") end end)
	end
	-- one hand may stay on a bad wound all the way down, the other one meets the floor
	local WH = hg.WoundHold
	if WH then
		local hold = random(2) == 1 and "R" or "L"
		if not WH.Claim(st.rag, hold) then hold = Other(hold) end
		local w = WH.Claim(st.rag, hold)
		if w and (w.stump or w.power > 0.7 and random() < 0.6) then st.keep, st.fall.hand = hold, Other(hold) end
	end
	SDebug(string.format("%s: losing it: %s (%s)", IsValid(st.ply) and st.ply:Nick() or "?", why, name))
end

-- something in the way
local function StartTrip(st, time, trip)
	local dir, v = trip.dir, trip.speed
	st.rag:EmitSound("physics/body/body_medium_impact_soft" .. random(1, 7) .. ".wav", 66, random(94, 106), 0.8)
	st.mv.wild, st.mv.run = 1, 0
	if trip.tall then
		-- into it and off it again
		st.leanV = st.leanV + dir * 2.5
		st.nodV = st.nodV + 160 * (dir:Dot(st.front) >= 0 and 1 or -1)
		st.V = dir * -min(v * 0.55, 95)
		StartFall(st, time, "ran into something")
		return
	end
	-- the foot stops, the chest does not
	local side = (st.feet.L.at - st.feet.R.at):Dot(dir) > 0 and "L" or "R"
	trip.caught = side
	st.leanV = st.leanV + dir * (1 + v * 0.011)
	st.twistV = st.twistV + (side == "L" and 1 or -1) * rand(50, 130)
	st.V = dir * clamp(v * 0.5, 30, 85)
	for _, foot in pairs(st.feet) do
		if foot.swing then
			foot.pos = Vector(foot.at.x, foot.at.y, st.floor)
			foot.lift = clamp(foot.at.z - st.floor - st.body.ankle, 0, trip.top)
			foot.swing, foot.planted = nil, true
		end
	end
	StartFall(st, time, trip.body and "tripped over a body" or "tripped over something", trip)
end

---------------------------------------------------------------------------
-- for other systems
---------------------------------------------------------------------------
-- force skips the chance roll and the cooldown, never the "can they stand" checks.
-- o: neck = both hands stay on the throat, skill, noRecover, hit
function hg.RagdollStumble(ply, rag, pushDir, speed, force, duration, o)
	if not force and random() >= cvChance:GetFloat() then
		SDebug((IsValid(ply) and ply:Nick() or "?") .. ": no stumble: chance roll")
		return false, "chance roll"
	end
	local hit = o and o.hit
	if not hit and isvector(pushDir) and Finite(pushDir) then
		hit = {part = "body", kind = o and o.kind or "shove", dir = pushDir, speed = clamp(speed or 90, 0, 220), damage = clamp((speed or 90) * 0.3, 0, 60)}
	end
	return StartStumble(rag, ply, hit, force, duration, o)
end

function hg.StopRagdollStumble(rag, why) EndStumble(rag, why or "stopped by another system") end

function hg.GetStumbleState(ply)
	local rag = IsValid(ply) and ply.FakeRagdoll
	return IsValid(rag) and stumbling[rag] or nil
end
function hg.IsStumbling(ply) return hg.GetStumbleState(ply) ~= nil end

-- an arm or a leg came off in the middle of it (homigrad/fake/sv_amputee.lua)
function hg.StumbleLoseLimb(ply, limb)
	local st = hg.GetStumbleState(ply)
	if not st then return end
	local time = CurTime()
	st.amputee, st.willFall, st.noRecover = limb, true, true
	if limb == "lleg" or limb == "rleg" then st.gone[limb == "lleg" and "L" or "R"] = true end
	if st.fall then return end
	TakeHit(st, {part = limb == "larm" and "armL" or limb == "rarm" and "armR" or "body", kind = "stump", dir = st.push, damage = 45, speed = 40})
	st.endTime = min(st.endTime, time + rand(0.15, 0.8))
	hg.StumbleMoves.Hit(st, "stump", time)
end

-- Something shoved this player (a push, a thrown thing) and they are about to go
-- down: which way, and how hard (0-100). No damage is needed for a stumble.
-- kind: what it was (StumbleMoves.Decks), fall: how likely it ends on the floor (0-1)
function hg.NoteKnock(ply, dir, power, part, kind, fall, from)
	if not IsValid(ply) or not isvector(dir) then return end
	dir = Flat2(dir)
	if dir:LengthSqr() < 0.0001 then return end
	ply.hgStumbleHit = {damage = clamp(power or 40, 0, 100), biggest = 0, dir = dir:GetNormalized(), time = CurTime(), part = part or "body", kind = kind or "shove", fall = fall, from = from}
end

-- the damage of the next hit is a kick, a dropkick, ...: call right before TakeDamage
function hg.NoteHitKind(ply, kind, fall)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	if ply:Crouching() and not IsValid(ply.FakeRagdoll) then fall = 1 end -- kicked over out of a crouch, always
	ply.hgHitKind = {kind = kind, fall = fall, time = CurTime()}
end

-- The fake key while already down (fake/sv_input.lua). True = key used here.
function hg.FakeDoubleStumble(ply)
	local rag = IsValid(ply) and ply.FakeRagdoll
	if not IsValid(rag) then return false end
	local st = stumbling[rag]
	if st then
		-- lets go and drops; the first second is ignored so that mashing the
		-- key on the way down does not cancel every stumble
		if CurTime() - st.startTime > 1 then StartFall(st, CurTime(), "let go (fake key)") end
		return true
	end
	if not cvManual:GetBool() or CurTime() - (ply.hgFakedAt or 0) > Cfg.DoubleFakeWindow then return false end
	return (hg.RagdollStumble(ply, rag, ply:GetForward(), 90, true))
end

---------------------------------------------------------------------------
-- walking
---------------------------------------------------------------------------
-- where the ankle of a standing foot is, and which way its toes point. The heel
-- comes up when the leg gets too short for it, like at the end of a real step.
local function Planted(body, foot)
	local lift = foot.lift
	local pitch = math.rad(min(24 + lift * 9, 70))
	local toe = foot.front * cos(pitch) - WUP * sin(pitch)
	local on = min(lift, 6) * 0.35
	return Vector(foot.pos.x + foot.front.x * on, foot.pos.y + foot.front.y * on, foot.pos.z + body.ankle + lift), toe
end

local function Hip(st, side)
	return st.X + st.left * ((side == "L" and 1 or -1) * 3.9)
end

-- the ground for a step; nil = there is none
-- (a foot in the air aims at nearly the same spot tick after tick: looked at again when
-- that has moved, or after a moment)
local function StepGround(st, x, y)
	local had, time = st.ground, CurTime()
	if had and time - had.at < 0.07 and had.floor - st.floor < 1 and st.floor - had.floor < 1 and (had.x - x) ^ 2 + (had.y - y) ^ 2 < 2.2 then return had.z, had.normal end
	local z, normal = hg.BodyDrive.Floor(x, y, st.floor, 26, 46, true)
	if not z then z, normal = hg.BodyDrive.Floor(x, y, st.floor, 26, 46) end
	if z and normal.z > 0.65 then
		st.ground = {at = time, x = x, y = y, z = z, normal = normal, floor = st.floor}
		return z, normal
	end
end

local function StartStep(st, side, time)
	local foot = st.feet[side]
	local ank = Planted(st.body, foot)
	local v = st.V:Length()
	-- in a hurry when it is going fast, and off a leg that hurts
	local t = clamp(0.33 - v * 0.0008, 0.15, 0.33) * (st.weak[Other(side)] > 0.4 and 0.72 or 1) * (1 + 0.25 * st.daze)
	t = t * (1 - 0.2 * (st.short or 0))
	foot.planted = false
	foot.swing = {from = ank, t = 0, time = t, to = Vector(foot.pos), high = (rand(2.6, 5.2) + v * 0.012 + st.mv.high * rand(0.6, 1.3)) * (1 - 0.45 * (st.short or 0)),
		sloppy = Vector(rand(-1, 1), rand(-1, 1), 0) * (1.5 + 5 * (1.1 - st.skill) + 4 * st.daze + 2.5 * st.worn + 3 * max(st.haste or 0, 0)) * (1 + 0.4 * min(st.haste or 0, 0))}
	-- going sideways the foot behind has to pass the other one: in front of it, next time behind it
	local over = st.V:Dot(st.left)
	if (st.side or st.move and st.move.def.cross) and abs(over) > 28 and (over > 0) == (side == "R") then
		st.crossed = -(st.crossed or (random(2) == 1 and 1 or -1))
		foot.swing.cross = st.crossed
		foot.swing.high = foot.swing.high + 1.5
	end
	foot.lift = 0
	st.lastStep, st.steps = side, (st.steps or 0) + 1
end

-- the point the next foot has to be on for the body to come to rest over it
local function Aim(st, foot, other, w, left)
	local s = other.pos
	local rel = Vector(st.X.x - s.x, st.X.y - s.y, 0)
	local ch, sh = math.cosh(w * left), math.sinh(w * left)
	local x = rel * ch + st.V * (sh / w)
	local v = rel * (w * sh) + st.V * ch
	local n = x:Length()
	if n > 44 then x = x * (44 / n) end
	local body = Vector(s.x, s.y, 0) + x

	-- how well they judge it. Short of the mark means the next step has to follow
	local judge = 0.4 + 0.42 * st.skill - 0.14 * st.daze - 0.09 * (st.haste or 0)
	-- somebody who wants to go on puts the foot down short of where it would stop them
	local pace = foot.swing.time + 0.05
	local half = st.go * (pace * 0.5)
	local arrive = half * (w / math.tanh(max(w * pace * 0.5, 0.05)))
	local cross = foot.swing.cross
	local step = (v - arrive) * (judge / w) + half + (foot.swing.sloppy or ZERO)
	if cross then step = step + st.front * (cross * 6.5)
	else step = step + st.left * ((foot.side == "L" and 1 or -1) * (4.2 + st.mv.wide)) end
	n = step:Length()
	local reach = Cfg.Reach * (st.weak[foot.side] > 0.4 and 0.72 or 1) * (1 - 0.25 * (st.short or 0))
	if n > reach then step = step * (reach / n) end
	local to = body + step

	-- not on top of the other foot: past it, on the side this leg belongs to
	local gap = Vector(to.x - s.x, to.y - s.y, 0)
	if cross then
		local clear = gap:Dot(st.front) * cross
		if clear < 6 and abs(gap:Dot(st.left)) < 9 then to = to + st.front * (cross * (6 - clear)) end
	elseif gap:LengthSqr() < 8 * 8 then
		local side = st.left * (foot.side == "L" and 1 or -1)
		to = to + side * (8 - min(gap:Dot(side), 8)) * 0.8
	end
	return to
end

-- pushing on is a gamble, holding back pays off. Per second, so it is the same
-- however long they do it and whatever the server runs at
local function Gamble(st, time, dt)
	local haste, v = st.haste or 0, st.V:Length()
	if time - st.startTime < 0.5 or st.teeter or st.settleAt then return end
	if haste > 0.2 and v > 45 then
		local risk = 0.2 * haste * (1.3 - 0.7 * st.skill) * clamp(v / 100, 0.6, 1.7)
		if random() < risk * dt then StartFall(st, time, "tripped over their own feet") end
	elseif haste < -0.2 and st.willFall and not (st.noRecover or st.neck or st.kickedLow or st.gone.L or st.gone.R) then
		if random() < -haste * (0.15 + 0.35 * st.skill) * dt then
			st.willFall = false
			SDebug((IsValid(st.ply) and st.ply:Nick() or "?") .. ": slowed down, they may stay up")
		end
	end
end

-- Over the edge of something high: they tip round the foot that is still on it,
-- slowly and then quicker, throwing the arms about, and when that foot comes off
-- they are falling (homigrad/fake/sv_fall_anim.lua). Nothing carries them outwards.
local OVER_FROM = 110 -- how far down it has to go
local function StartOver(st, time, dir)
	if not (hg.FallAnim and hg.FallAnim.Begin) then return false end
	local BD = hg.BodyDrive
	-- the foot nearest to it is the one that stays
	local side = st.feet.R.pos:Dot(dir) > st.feet.L.pos:Dot(dir) and "R" or "L"
	if not st.feet[side].planted then side = Other(side) end
	local foot = st.feet[side].pos
	local gone = foot + dir * 30
	if BD.Floor(gone.x, gone.y, st.floor, 4, OVER_FROM) then return false end
	local len = max(st.z - st.floor, 28)
	local out = (st.X - Flat2(foot)):Dot(dir)
	st.over = {at = time, dir = Vector(dir), side = side, foot = Vector(foot.x, foot.y, st.floor), len = len,
		off = Flat2(st.X - Flat2(foot)) - dir * out, th = clamp(math.atan2(out, len), 0.1, 0.7),
		w = clamp(st.V:Dot(dir) / len, 0.9, 3.4), seed = rand(0, 6), twist = rand(-28, 28)}
	SDebug((IsValid(st.ply) and st.ply:Nick() or "?") .. ": over the edge")
	return true
end

local OVER = {gain = 12, top = 460, spin = 820, push = 7500}
-- Scratch pose belongs to this stumble. Clear both maps: an uncommanded
-- limb must never inherit a target from the previous step.
local function BeginPose(st)
	if not st.poseAngles then
		st.poseAngles, st.poseWeights = {}, {}
	else
		for key in pairs(st.poseAngles) do st.poseAngles[key] = nil end
		for key in pairs(st.poseWeights) do st.poseWeights[key] = nil end
	end
	return st.poseAngles, st.poseWeights
end

local function Over(rag, st, time, dt)
	local o, body, BD = st.over, st.body, hg.BodyDrive
	local d, t = o.dir, time - o.at
	o.w = o.w + Cfg.Gravity / o.len * sin(o.th) * dt
	o.th = o.th + o.w * dt
	local deg = math.deg(o.th)
	local u = clamp(deg / 62, 0, 1)
	local axis = WUP:Cross(d)
	-- the knees give a little, the hips go first and the chest tries to stay behind
	local up = BD.Turn(WUP, axis, deg)
	local root = o.foot + o.off * (1 - u) + up * (o.len * (1 - 0.1 * u))
	local pelvisUp = BD.Turn(WUP, axis, deg * 0.85)
	local chestUp = BD.Turn(WUP, axis, deg - 30 * sin(u * pi) + 14 * u * u)
	local front = BD.Turn(st.front, WUP, o.twist * u)
	local f = d:Dot(front)
	local pf = BD.Flat(front, pelvisUp) if pf:LengthSqr() < 0.05 then pf = BD.Flat(-WUP * (f >= 0 and 1 or -1), pelvisUp) end pf:Normalize()
	local cf = BD.Flat(front, chestUp) if cf:LengthSqr() < 0.05 then cf = BD.Flat(-WUP * (f >= 0 and 1 or -1), chestUp) end cf:Normalize()
	local left = chestUp:Cross(cf)
	local ang, k = BeginPose(st)
	ang.pelvis, ang.spine = BD.PelvisAng(pelvisUp, pf), BD.SpineAng(chestUp, cf)
	-- eyes on the way down in front of them, or on the ledge they are leaving
	local headUp = BD.Turn(chestUp, left, 30)
	ang.head = BD.HeadAng(headUp, BD.Flat(cf, headUp):GetNormalized())
	k.pelvis, k.spine, k.head = 0.6, 0.55, 0.45

	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local s = side == "L" and 1 or -1
		local thigh = body.parts["th" .. side]
		local hip = thigh and LocalToWorld(thigh.off, angle_zero, root, ang.pelvis)
		if hip then
			local ankle
			if side == o.side then
				ankle = o.foot + WUP * (body.ankle + 5 * u) -- up on the toes
			else
				-- the other leg comes up to weigh against it, then runs on into nothing
				local swing = 0.42 * f + 0.3 * sin(t * 13 + o.seed)
				ankle = hip + (-pelvisUp * (0.8 - 0.2 * u) + pf * swing + left * (s * 0.16)) * body.leg
			end
			BD.Leg(body, ang, side, hip, ankle, pf, pelvisUp:Cross(pf), (pf - pelvisUp * 0.35):GetNormalized())
			k["th" .. side], k["ca" .. side], k["ft" .. side] = 0.55, 0.55, 0.4
		end
		if not st.ply:KeyDown(side == "L" and IN_ATTACK or IN_ATTACK2) then
			-- both arms round, backwards when they go forwards
			local p = t * 13 * (f > 0 and 1 or -1) + o.seed + (s == 1 and 0 or 0.7)
			BD.ArmPose(ang, side, chestUp, cf, left, 98 + 78 * sin(p), 50 + 38 * cos(p), 0, 18 + 14 * sin(p * 1.2))
			k["up" .. side], k["fo" .. side], k["ha" .. side] = 0.62, 0.62, 0.4
		end
	end
	BD.Follow(body, root, ang, k, dt, OVER)
	st.X, st.V = Flat2(root), Flat2(d) * (o.w * o.len * cos(o.th))

	if deg > 62 or t > 1.6 then
		local ply = st.ply
		-- what a body that tipped this fast really has, no more
		local turn = axis * math.min(o.w, 4.2)
		for _, part in pairs(body.parts) do
			local r = part.phys:LocalToWorld(part.com) - o.foot
			part.phys:SetVelocity(turn:Cross(r) * 0.8)
		end
		EndStumble(rag, "over the edge")
		hg.FallAnim.Begin(ply, rag, {dir = d, edge = o.foot, spin = math.deg(math.min(o.w, 4.2))})
	end
end

local function Walk(st, time, dt)	local body = st.body
	local R, L = st.feet.R, st.feet.L
	local h = max(st.z - st.floor, 18)
	local w = sqrt(Cfg.Gravity / h)

	-- swinging foot
	for i = 1, 2 do
		local foot = i == 1 and R or L
		local sw = foot.swing
		if sw then
			local other = i == 1 and L or R
			sw.t = sw.t + dt / sw.time
			local left = max((1 - sw.t) * sw.time, 0)
			if sw.t < 0.85 then
				local to = Aim(st, foot, other, w, left)
				local z = StepGround(st, to.x, to.y)
				if not z then
					-- nothing there: try shorter, else the step goes into thin air
					local short = LerpVector(0.45, to, st.X)
					z = StepGround(st, short.x, short.y)
					if z then to = short
					else
						-- over the edge: the foot looks for ground that is not there
						to = Vector(other.pos) + st.left * ((foot.side == "L" and 1 or -1) * 6)
						if not st.teeter then
							local over = Vector(short.x - other.pos.x, short.y - other.pos.y, 0)
							if over:LengthSqr() < 1 then over = Vector(st.V) end
							over:Normalize()
							st.teeter = {at = time, dir = over, till = time + (st.V:Length() > 150 and rand(0.12, 0.25) or rand(0.45, 1.1)), seed = rand(0, 6)}
							st.V = st.V * 0.3
						end
					end
				end
				to.z = z or st.floor
				sw.to = sw.aimed and LerpVector(Near(dt, 26), sw.to, to) or to
				sw.aimed = true
			end
			if sw.t >= 1 then
				foot.swing, foot.planted, foot.since, foot.lift = nil, true, time, 0
				foot.pos = Vector(sw.to)
				foot.front = Vector(st.front)
				-- the load comes on a leg that can't take it
				if st.weak[foot.side] > 0.3 then st.zv = st.zv - 60 * st.weak[foot.side] end
				-- a broken one holds for a hop or two, lower every time
				if st.gone[foot.side] then
					st.hops = (st.hops or 0) + 1
					st.weak[foot.side] = 1.2
					if st.hops > st.hopsLeft then StartFall(st, time, "the leg gives way") end
				end
				st.rag:EmitSound("player/footsteps/concrete" .. random(4) .. ".wav", 62, random(86, 100), 0.55)
			end
		end
	end

	-- the balance: hips are pushed away from what they stand on
	local cap = st.X + st.V / w
	-- the same, for someone who means to keep moving
	local aim = cap - st.go * (0.8 / w)
	local stand
	if R.planted and L.planted then
		-- both feet down: the weight can be anywhere between them
		local a, b = Flat2(R.pos), Flat2(L.pos)
		local ab = b - a
		local len = ab:LengthSqr()
		local want = st.X + ((st.V - st.go) / w) * (1.15 + 0.5 * st.skill)
		local t = len > 1 and clamp((want - a):Dot(ab) / len, 0, 1) or 0.5
		stand = a + ab * t
		-- heel and toe give a little more, along the feet
		local rest = want - stand
		stand = stand + st.front * clamp(rest:Dot(st.front), -2.5, 5.5)
		st.miss = (aim - stand):Length()

		if st.miss > 3.4 or st.V:LengthSqr() > 50 * 50 or st.go:LengthSqr() > 30 * 30 or st.turnStep then
			-- the foot that is left behind comes along
			local ra, la = (cap - a):LengthSqr(), (cap - b):LengthSqr()
			local side = ra > la and "R" or "L"
			if abs(sqrt(ra) - sqrt(la)) < 3 and st.lastStep then side = Other(st.lastStep) end
			if st.weak[Other(side)] > 0.9 and st.weak[side] < 0.5 then side = Other(side) end
			if time - min(R.since, L.since) > 0.03 then StartStep(st, side, time) end
		end
	else
		local s = R.planted and R or L
		stand = Flat2(s.pos)
		local rest = cap - stand
		stand = stand + st.front * clamp(rest:Dot(st.front), -2, 5) + st.left * clamp(rest:Dot(st.left), -1.2, 1.2)
		st.miss = (aim - stand):Length()
	end
	st.V = st.V + (st.X - stand) * (w * w * dt)
	-- the standing leg pushes off towards where they want to be
	if st.go:LengthSqr() > 15 * 15 and not st.teeter then
		local push = (R.planted and L.planted) and 2.6 or 4.2
		st.V = st.V + (st.go * 1.12 - st.V) * Near(dt, push * (0.6 + 0.5 * st.skill))
	end
	-- knees and ankles take some of it out with every step
	st.V = st.V * exp(-dt * (0.35 + 0.75 * st.skill) * (1 - 0.5 * st.daze))
	-- legs only go so fast, and backwards a good deal slower: what is too much is lost
	-- in the next steps instead of being skated away
	local v = st.V:Length()
	if v > 1 then
		local f = st.V:Dot(st.front) / v
		local most = f > 0.3 and 245 or f > -0.3 and 150 or 125
		if v > most then st.V = st.V * ((most + (v - most) * exp(-dt * 7)) / v) end
	end
	if st.teeter then st.V = st.V * exp(-dt * 5) end
	st.X = st.X + st.V * dt

	-- too far gone for the legs they have
	local lost = st.miss > 36 + 18 * st.skill and time - st.startTime > 0.3
	st.bad = max(st.bad + (lost and dt or -dt * 0.7), 0)
	if st.teeter then
		-- arms going round on the edge, and then the edge wins
		-- (out over it, back, and out a little further)
		local tt = time - st.teeter.at
		st.leanV = st.leanV + st.teeter.dir * (dt * (9 + 30 * sin(tt * 9)))
		if time > st.teeter.till then
			if not StartOver(st, time, st.teeter.dir) then
				st.V = st.teeter.dir * 105
				StartFall(st, time, "over the edge")
				st.fall.dir, st.fall.edge = Vector(st.teeter.dir), true
			end
		end
	elseif st.bad > 0.3 then StartFall(st, time, "too fast for the feet") end

	return w
end

---------------------------------------------------------------------------
-- the pose
---------------------------------------------------------------------------
local ARM_KEYS = {"a", "o", "r", "e"}

-- what an arm does for the balance. fw / sd = speed forwards / to the left, -1..1
local function ArmGoal(st, side, time, fw, sd, need)
	local s = side == "L" and 1 or -1
	local a, o, r, e = 20, 16, 0, 38
	local out = sd * s -- going to this arm's side
	local ph = time * 8.5 + st.seed + (s == 1 and 0 or pi)
	if fw > 0 then
		-- ahead of the body, ready for the floor
		a, o, e, r = a + 52 * fw, o + 8 * fw, e - 6 * fw, r - 10 * fw
	else
		-- backwards they go up and round, for something to push against
		local b = -fw
		a, o, e = a + (50 + 30 * sin(ph)) * b, o + (17 + 17 * cos(ph)) * b, e + 4 * b
	end
	if out > 0 then o, e, a = o + 24 * out, e - 6 * out, a + 8 * out
	else o, a, e = o - 62 * out, a - 26 * out, e + 6 * out end
	-- against the legs, as in walking
	local step = 0
	for _, foot in pairs(st.feet) do
		if foot.swing then step = (foot.side == side and -1 or 1) * sin(foot.swing.t * pi) end
	end
	a = a + 17 * step * (0.4 + abs(fw))
	local mv = st.mv
	if mv.wild > 0.05 then
		-- fighting for balance: each arm on its own beat, never the same circle twice
		local p1 = time * (5.2 + 1.4 * sin(st.seed + s)) + st.seed * s
		local p2 = time * 3.7 + st.seed * 1.7 - s
		a = a + mv.wild * (26 * sin(p1) + 12 * sin(p2 * 1.9))
		o = o + mv.wild * (13 + 15 * cos(p1 * 0.9) + 8 * sin(p2))
		e = e + mv.wild * (12 + 14 * sin(p2))
	end
	if st.teeter then
		-- on the edge: both arms round and round, for all they are worth
		local tt = time - st.teeter.at
		local p = tt * 13 * (st.teeter.dir:Dot(st.front) > 0 and 1 or -1) + st.teeter.seed + (s == 1 and 0 or 0.7)
		local g = Smooth(tt / 0.12)
		return Lerp(g, a, 98 + 78 * sin(p)), Lerp(g, o, 50 + 38 * cos(p)), 0, Lerp(g, e, 18 + 14 * sin(p * 1.2))
	end
	if mv.run > 0.05 then
		-- still running: elbows bent, pumping with the legs, and coming apart at it
		local loose = 9 * sin(time * 4.3 + st.seed + s)
		a, o, e = Lerp(mv.run, a, 12 + 46 * step + loose), Lerp(mv.run, o, 16 + loose), Lerp(mv.run, e, 82 - 20 * step)
		need = max(need, mv.run)
	end
	-- kicked, or knocked over sideways: nobody spreads their arms then. They come in and
	-- down in front, ready for the floor, going against the short steps
	local from = st.side
	local sideways = from and 1 - Smooth((time - from.till + 0.5) / 0.5) or 0
	local tuck = max(st.tuck, sideways)
	if tuck > 0.02 then
		local ta, tout, tr, te = 42 + 9 * sin(ph * 0.5) + 14 * step + 22 * max(fw, 0), 9 + 4 * sin(ph * 0.37 + s), 15, 58 - 14 * step
		if sideways > 0 then
			local ga, go, gr, ge = 6 + 7 * step, 5 + 3 * sin(ph * 0.4), 8, from.kicked and 68 or 26 -- the side that was hit
			-- low and out over there, where the floor is going to be
			if from.s == s then ga, go, gr, ge = 22 + 10 * step, 21 + 7 * sin(ph * 0.45), -4, 42 end
			ta, tout, tr, te = Lerp(sideways, ta, ga), Lerp(sideways, tout, go), Lerp(sideways, tr, gr), Lerp(sideways, te, ge)
		end
		a, o, r, e = Lerp(tuck, a, ta), Lerp(tuck, o, tout), Lerp(tuck, r, tr), Lerp(tuck, e, te)
		need = max(need, tuck)
	end
	local g = 0.35 + 0.65 * max(need, mv.wild * 0.8)
	return 20 + (a - 20) * g, 14 + (o - 14) * g, r * g, 34 + (e - 34) * g
end

-- a gun or a melee weapon is held up in front of them instead of waved about
-- (homigrad/sh_stumble_arm.lua). Not with a cut throat, on fire, or when the hands
-- are needed for the floor
-- What they do with it goes through the whole body, as on their feet: a swing winds the
-- chest up, then pulls them round and after it, and every shot shoves them back
local function Work(st, wep)
	local ply, now, w = st.ply, CurTime(), st.work
	if not w or w.wep ~= wep then
		w = {wep = wep, clip = wep.Clip1 and wep:Clip1() or 0}
		st.work = w
	end
	local aim = ply:GetAimVector()
	aim.z = 0
	aim:Normalize()

	if ishgweapon(wep) then
		local clip = wep:Clip1()
		if clip < w.clip then
			local pri = wep.Primary or {}
			local k = clamp((pri.Damage or 25) * math.max(wep.NumBullet or 1, 1) / 45, 0.25, 2.6)
			if hg.StumbleArm.OneHand(wep) then k = k * 0.8 end
			st.V = st.V - aim * (13 * k)
			st.leanV = st.leanV - aim * (0.42 * k)
			st.twistV = st.twistV - 34 * k -- the shoulder the stock sits in goes first
		end
		w.clip = clip
		return
	end

	local on = wep.GetInAttack and wep:GetInAttack() or false
	if on and not w.on then
		local both = hg.StumbleArm.OneHand(wep) and 1 or 1.45
		w.k = both * clamp((tonumber(wep.weight) or 1.2) / 1.6, 0.7, 1.4)
		w.at = wep.GetLastAttack and max(wep:GetLastAttack(), now) or now + 0.15
		-- drawn back over the right shoulder
		st.twistV = st.twistV - 150 * w.k
		st.leanV = st.leanV - aim * (0.35 * w.k)
	end
	w.on = on
	if w.at and now >= w.at then
		w.at = nil
		st.twistV = st.twistV + 330 * w.k
		st.leanV = st.leanV + aim * (1.05 * w.k)
		st.V = st.V + aim * (24 * w.k)
	end
end

local function Armed(st, need, spineAt, spineAng)
	local SA, head = hg.StumbleArm, st.body.parts.head
	st.armed = nil
	if not SA then return end
	local wep = head and not st.neck and not st.fire and not (st.fall and st.fall.reach) and SA.Weapon(st.ply)
	if not wep then return end
	SA.Set(st.ply, 0.3 + 0.4 * need + 0.35 * st.mv.wild + 0.35 * st.daze + 0.2 * st.worn)
	local ang, right, left = SA.Hold(st.ply, wep, LocalToWorld(head.off, angle_zero, spineAt, spineAng))
	if left and (st.ply.organism.larmamputated or (st.ply.organism.larm or 0) >= 1) then left = nil end
	Work(st, wep)
	-- nearly over: the left hand lets go of it to catch the balance, and comes back after
	local lean = st.lean:Length()
	st.letGo = lean > (st.letGo and 0.36 or 0.52) or nil
	if st.letGo then left = nil end
	st.armed = {ang = ang, R = right, L = left}
	return st.armed
end

-- bare fists that were up when it began stay up (homigrad/fake/sv_fakefists.lua)
local function Fists(st, spineAt, spineAng)
	local head, SA = st.body.parts.head, hg.StumbleArm
	if not hg.FistGuard or not head or st.neck or st.fire or st.teeter or st.fall and st.fall.reach then return end
	local at = LocalToWorld(head.off, angle_zero, spineAt, spineAng)
	local g = hg.FistGuard(st.ply, at)
	if not g then return end
	if SA then SA.Set(st.ply, 0.2 + 0.9 * st.lean:Length() + 0.35 * st.mv.wild + 0.35 * st.daze + 0.2 * st.worn) end
	local org = st.ply.organism
	if org.larmamputated or (org.larm or 0) >= 1 then g.L = nil end
	if org.rarmamputated or (org.rarm or 0) >= 1 then g.R = nil end
	g.fists = true
	return g
end

local BOTH, ONLY_L, ONLY_R = {R = true, L = true}, {L = true}, {R = true}
local function Arms(st, ang, k, time, dt, up, front, left, strong)
	local body, ply, org = st.body, st.ply, st.ply.organism or {}
	local P, BD = body.parts, hg.BodyDrive
	local spineAt = body.pos and body.pos.spine or P.spine.phys:GetPos()
	-- where they are going and where the chest is hanging: that is where the hands go
	local fw = clamp(st.V:Dot(front) / 120 + max(st.lean:Dot(front) - 0.12, 0) * 1.6, -1, 1)
	local sd = clamp(st.V:Dot(left) / 110 + st.lean:Dot(left) * 0.9, -1, 1)
	local need = clamp((st.miss or 0) / 13 + st.lean:Length() * 1.2, 0, 1)
	local fall = st.fall
	local spineAng = ang.spine
	local armed = Armed(st, need, spineAt, spineAng) or Fists(st, spineAt, spineAng)
	if not armed and hg.StumbleArm then hg.StumbleArm.Set(ply, 0) end

	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local s = side == "L" and 1 or -1
		local up_ = P["up" .. side]
		if up_ then
			local bone = side == "L" and "larm" or "rarm"
			local key = side == "L" and IN_ATTACK or IN_ATTACK2
			local free = (armed or not ply:KeyDown(key)) and not org[bone .. "amputated"]
			local power = free and ((org[bone] or 0) >= 1 and 0.12 or 1) or 0
			local shoulder = LocalToWorld(up_.off, angle_zero, spineAt, spineAng)
			local w = 0.42 * strong

			if st.neck and not (fall and fall.reach and fall.hand == side) and not (st.wallHand == side and st.wall and st.wall.dist < 26) then
				-- the throat comes first, whatever the feet are doing
				local armed = side == "R" and IsValid(ply:GetActiveWeapon()) and ply:GetNWBool("ZC_NeckBoth", false) == false and ply:GetActiveWeapon():GetClass() ~= "weapon_hands_sh"
				if not armed then
					local head = LocalToWorld(P.head.off, angle_zero, spineAt, spineAng)
					local neck = head - up * 2.2 + front * 0.8
					local wrist = neck + front * (2.6 + 0.5 * sin(time * 3 + s)) + left * (s * 3.7) - up * 1.6
					BD.Arm(body, ang, side, shoulder, wrist, left * (s * 0.8) - up * 0.6 + front * 0.25, neck - wrist, left * s * -1 + up * 0.45)
					w = 0.6
				else
					-- the weapon hangs at their side and swings with the steps
					local a, o, _, e = ArmGoal(st, side, time, fw * 0.4, sd * 0.5, need * 0.5)
					BD.ArmPose(ang, side, up, front, left, clamp(a * 0.55, -25, 55), clamp(o * 0.6, 8, 45), 0, clamp(e * 0.7, 14, 60))
				end
			elseif st.fire and not (fall and fall.reach) then
				-- beating at the flames, throwing the arms about, both at once
				hg.BurnAnim.StandArm(st, ang, side, shoulder, spineAt, up, front, left, time)
				w = 0.52
			elseif fall and fall.reach then
				-- for the ground, on the side it comes from
				local d = fall.dir
				local f, l = d:Dot(front), d:Dot(left) * s
				if f < -0.35 or l > -0.75 then
					local to = shoulder + d * (body.arm * (f < -0.35 and 0.5 or 0.72)) + left * (s * (f < -0.35 and 6 or 3.5))
					to.z = max(st.floor + 1.2, shoulder.z - body.arm * 0.94)
					BD.Arm(body, ang, side, shoulder, to, left * s * 0.7 + (f < -0.35 and -d or d) * 0.2 + WUP * 0.15, -WUP, (d * (f < -0.35 and -1 or 1) + left * s * 0.3 - WUP * 0.35):GetNormalized())
					w = 0.55 * fall.arms
				else
					BD.ArmPose(ang, side, up, front, left, 60, 50, 0, 50)
					w = 0.3 * fall.arms
				end
			elseif armed and armed[side] then
				-- elbows down and a little out, the palm round the grip
				local F, R, U = armed.ang:Forward(), armed.ang:Right(), armed.ang:Up()
				if armed.fists then
					local hard = armed["hard" .. side]
					BD.Arm(body, ang, side, shoulder, armed[side], left * (s * (0.5 + 0.4 * hard)) - up * (1 - 0.4 * hard), side == "R" and -R or R, F * (0.7 + 0.3 * hard) + U * (0.6 * (1 - hard)))
					w = 0.6 + 0.25 * hard
				else
					BD.Arm(body, ang, side, shoulder, armed[side], left * (s * 0.7) - up * 0.9, side == "R" and -R or R * 0.6 + U * 0.8, F)
					w = 0.6
				end
			elseif st.wall and (st.wall.to - shoulder):LengthSqr() < (body.arm * 1.25) ^ 2 then
				local to = st.wall.to + st.wall.along * (s * 7 * (st.wall.along:Dot(left) >= 0 and 1 or -1)) + st.wall.normal * 1.5
				BD.Arm(body, ang, side, shoulder, to, left * s * 0.6 - WUP * 0.5, -st.wall.normal, (WUP - st.wall.normal * 0.2 + left * s * 0.2):GetNormalized())
				w = 0.5
			else
				local arm = st.arm[side]
				local a, o, r, e = ArmGoal(st, side, time, fw, sd, need)
				local n = Near(dt, st.teeter and 26 or 9)
				arm.a, arm.o, arm.r, arm.e = arm.a + (a - arm.a) * n, arm.o + (o - arm.o) * n, arm.r + (r - arm.r) * n, arm.e + (e - arm.e) * n
				BD.ArmPose(ang, side, up, front, left, arm.a, arm.o, arm.r, arm.e)
			end
			k["up" .. side], k["fo" .. side], k["ha" .. side] = w * power, w * power, w * 0.8 * power
		end
	end
	-- hands on what hurts, as far as the balance and the floor leave them any
	local WH = hg.WoundHold
	if WH and not st.fire then
		local busy
		if st.teeter then busy = BOTH
		elseif fall and fall.reach then busy = st.keep == "R" and ONLY_L or st.keep == "L" and ONLY_R or BOTH
		elseif armed then busy = armed.L and (armed.R and BOTH or ONLY_L) or ONLY_R end
		WH.Arms(body, ang, k, {neck = st.neck, busy = busy, strong = strong * (fall and fall.arms or 1)})
	end
	if st.neck and hg.NeckAnim and hg.NeckAnim.Fingers then
		hg.NeckAnim.Fingers(ply, ply:GetNWBool("ZC_NeckBoth", false) and 1 or 0, 1, ply.ZC_Neck and ply.ZC_Neck.pain or 0.6)
	end
end

local function Lean(st, up, amount)
	local v = up + st.lean * amount
	v:Normalize()
	return v
end

local GRIP = {gain = 13, top = 460, spin = 1000, push = 7000}
local SINKING = {gain = 10, top = 430, spin = 760, push = 6000}
local FALLING = {gain = 9, top = 420, spin = 700, push = 5200, up = false, lift = 0.25}

local function Update(rag, st, time, dt)
	local body, BD = st.body, hg.BodyDrive
	local P = body.parts
	if not BD.Alive(body) then return "bones gone" end
	BD.Limp(body, time)

	local at, vel = P.pelvis.phys:GetPos(), P.pelvis.phys:GetVelocity()
	if not Finite(at) then return "bad position" end

	-- what really happened to the body counts: a wall, a prop, someone in the way
	local err = Flat2(at) - st.X
	local far = err:Length()
	st.X = st.X + err * Near(dt, far > 9 and 14 or 5)
	local dv = Flat2(vel) - st.V
	-- (going over something, the speed is that of the fall itself: counted twice it would fly)
	if dv:LengthSqr() > 60 * 60 and not (st.fall and st.fall.trip) then st.V = st.V + dv * Near(dt, 7) end

	if st.over then return Over(rag, st, time, dt) end
	local floor, ground = BD.Floor(at.x, at.y, at.z, 0, 90)
	if floor then
		st.airSince = nil
		-- (over the top of a prop the floor is still the floor)
		if not (st.fall and st.fall.trip) then st.floor = st.floor + (floor - st.floor) * Near(dt, 12) end
	else
		st.airSince = st.airSince or time
		if time - st.airSince > 0.12 then return "off the ground" end
	end

	-- tilted ground: it pulls them down it, the steps come out wrong, and sooner or
	-- later they go over. Worse when they were kicked down it
	st.slope = Tilt(ground)
	if st.slope and not st.fall then
		local steep = st.slope:Length()
		local down = st.slope / steep
		local bad = st.slopeKick and 1.7 or 1
		if st.V:Dot(down) < 235 then st.V = st.V + down * (430 * steep * bad * dt) end
		st.leanV = st.leanV + down * (3.2 * steep * bad * dt)
		st.skill = max(st.skill - 0.55 * steep * bad * dt, 0.2)
		local going = clamp(st.V:Dot(down) / 120, 0, 1.4)
		if time - st.startTime > 0.35 and random() < steep * going * bad * 2.1 * dt then
			StartFall(st, time, "lost it on the slope")
		end
	end

	-- folded round the place that was hit, and slowly out of it again
	local fold = st.fold
	if fold then
		local t = time - fold.at
		st.bent = LerpVector(Near(dt, 20), st.bent, fold.dir * (fold.k * Smooth(t / 0.12) * exp(-max(t - 0.3, 0) * 1.8)))
		if t > 2.4 then st.fold = nil end
	else
		st.bent = st.bent * exp(-dt * 4)
	end
	if st.side and time > st.side.till then st.side = nil end
	st.short = max(st.short - dt * 0.6, 0)
	st.tuck = max(st.tuck - dt * 0.2, st.kind == "kick" and 0.6 or 0)
	local downTo, sideTo = 0, 0
	if hg.WoundHold and not st.fire then downTo, sideTo = hg.WoundHold.Bend(rag) end

	-- springs: chest, twist, head. The chest is thrown by hits and by the feet stopping
	-- The target is constant across the two integration steps.
	do
		local h = dt / 2
		local fw = st.V:Dot(st.front)
		-- they bend forward whichever way they go: backwards the seat goes first
		local goal = st.V * 0.0013 + st.front * (0.06 + (fw < 0 and -fw * 0.0032 or 0) + 0.12 * st.daze)
		if st.neck then goal = goal + st.front * 0.2 end
		goal = goal + st.front * (st.low * 0.6)
		goal = goal + st.mv.lean * 1.5 + st.front * (st.mv.bend * 1.3 + downTo * 0.5) + st.left * (sideTo * 0.3)
		if st.tip then goal = goal + st.tip * 0.34 end
		if st.side and not st.fold then goal = goal + st.left * (st.side.s * 0.12) end
		-- nobody stands like a post with their head ringing or their legs going
		local sway = 0.03 + 0.18 * st.daze + 0.08 * (1.1 - st.skill) + st.mv.sway * 1.15 + 0.12 * st.worn
		goal = goal + st.left * (sin(time * 2.3 + st.seed) * sway) + st.front * (sin(time * 1.7 + st.seed * 2) * sway)
		for _ = 1, 2 do
			st.leanV = st.leanV + ((goal - st.lean) * 46 - st.leanV * (7.5 - 2.5 * st.daze)) * h
			st.lean = st.lean + st.leanV * h
			st.twistV = st.twistV + (-st.twist * 55 - st.twistV * 8) * h
			st.twist = st.twist + st.twistV * h
			st.nodV = st.nodV + ((14 * st.daze + (st.neck and 16 or 0) - st.nod) * 60 - st.nodV * 9) * h
			st.nod = clamp(st.nod + st.nodV * h, -40, 50)
		end
	end
	local n = st.lean:Length()
	if n > 1.05 then st.lean = st.lean * (1.05 / n) end
	-- hits that turn them turn the feet too, slower
	-- and they face what they want to face; feet that are both down turn little
	local want = clamp(st.twist * 1.4, -90, 90)
	-- the player looks somewhere: chest and head go first, the feet step round after them
	local steer, lead = not st.fall and st.steer, 0
	st.turnStep = nil
	if steer then
		local off = math.AngleDifference(steer.yaw, st.front:Angle().y)
		local grip = st.feet.R.planted and st.feet.L.planted and 0.4 or 1
		local most = 25 + 185 * steer.ctl
		lead = clamp(off, -38, 38) * (0.4 + 0.6 * steer.ctl)
		st.turnStep = abs(off) > 28
		want = clamp(want + clamp(off * 3.6 * grip * steer.ctl, -most, most), -210, 210)
	end
	st.lead = (st.lead or 0) + (lead - (st.lead or 0)) * Near(dt, steer and 2 + 5 * steer.ctl or 4)
	if st.faceTo and not steer and not st.fall then
		local grip = st.feet.R.planted and st.feet.L.planted and 0.4 or 1
		want = clamp(want + math.AngleDifference(st.faceTo, st.front:Angle().y) * 3.2 * grip, -210, 210)
	end
	st.turn = st.turn + (want - st.turn) * Near(dt, 9)
	st.front = BD.Turn(st.front, WUP, st.turn * dt)
	st.front.z = 0
	st.front:Normalize()
	st.left = WUP:Cross(st.front)
	st.daze = max(st.daze - dt * 0.12, 0)

	local ang, k = BeginPose(st)
	local trip = not st.fall and hg.StumbleTrip and hg.StumbleTrip.Find(st, time)
	if trip then StartTrip(st, time, trip) end
	-- steps going down that way: one of them is missed
	local stairs = not st.fall and hg.StairsFall and hg.StairsFall.Find(st, time)
	if stairs then
		st.V = stairs.dir * clamp(stairs.speed, 85, 170)
		st.leanV = st.leanV + stairs.dir * 2.5
		StartFall(st, time, "missed a step")
		st.fall.dir, st.fall.edge, st.fall.stairs = stairs.dir, true, true
	end
	local fall = st.fall
	if not fall then
		hg.StumbleMoves.Think(st, time, dt)
		Gamble(st, time, dt)
		-- the player keeps their balance, or does not (homigrad/sh_balance.lua)
		local gone = not st.fall and not st.teeter and hg.Balance and hg.Balance.Think(st, time, dt)
		if gone then StartFall(st, time, gone) end
		fall = st.fall
	end

	------------------------------------------------------------- going down
	if fall then
		local t = time - fall.at
		local d = fall.dir
		local u = clamp(t / fall.secs, 0, 1)
		local high, deg, off = fall.path(u, fall.z0)
		-- well over by now: the rest is up to the steps
		if fall.stairs and (deg > 38 or u > 0.6) then
			local ply = st.ply
			EndStumble(rag, "down the stairs")
			hg.StairsFall.Tumble(ply, rag, d)
			return
		end
		local tip = clamp(deg / 80, 0, 1)
		-- (leaning on it all the way down)
		if fall.wall and u < 0.8 then st.V = st.V - fall.wall * (260 * dt) end
		-- the way they were going carries on under it
		st.V = st.V * exp(-dt * (fall.edge and 0.2 or fall.name == "dive" and 1.6 or 2.8))
		st.X = st.X + st.V * dt + d * (off - fall.off)
		fall.off = off
		local axis = WUP:Cross(d)
		local pelvisUp = BD.Turn(Lean(st, WUP, 0.4 * (1 - tip)), axis, deg * 0.88)
		local chestUp = BD.Turn(Lean(st, WUP, 0.8 * (1 - tip)), axis, deg)
		-- turns over a shoulder rather than landing flat on its side
		local front = BD.Turn(st.front, WUP, fall.roll * Smooth(u))
		local f = d:Dot(front)
		local pf = BD.Flat(front, pelvisUp) if pf:LengthSqr() < 0.05 then pf = BD.Flat(-WUP * (f >= 0 and 1 or -1), pelvisUp) end pf:Normalize()
		local cf = BD.Flat(front, chestUp) if cf:LengthSqr() < 0.05 then cf = BD.Flat(-WUP * (f >= 0 and 1 or -1), chestUp) end cf:Normalize()
		ang.pelvis, ang.spine = BD.PelvisAng(pelvisUp, pf), BD.SpineAng(chestUp, cf)
		-- the chin comes in on the way back, the face goes up on the way forward
		local headUp = BD.Turn(chestUp, chestUp:Cross(cf), (f < -0.3 and -26 or f > 0.3 and 24 or 0) * tip * -1)
		ang.head = BD.HeadAng(headUp, BD.Flat(cf, headUp):GetNormalized())

		-- the muscles let go only when the floor is there
		local s = 1 - Smooth((u - 0.78) / 0.22)
		k.pelvis, k.spine, k.head = 0.08 + 0.46 * s, 0.1 + 0.4 * s, 0.1 + 0.3 * s
		local root = Vector(st.X.x, st.X.y, st.floor + high)
		-- Arms needs the chest. Follow places the limbs after solving their angles.
		BD.Place(body, root, ang, 1, 3)
		-- knees fold, one before the other; the feet stay behind as long as they can
		for i = 1, 2 do
			local side = i == 1 and "R" or "L"
			local foot = st.feet[side]
			local hip = LocalToWorld(P["th" .. side].off, angle_zero, root, ang.pelvis)
			if (fall.name == "knees" or fall.name == "kneel" or fall.name == "stump") and u > (fall.name == "kneel" and 0.05 or 0.12) then
				-- onto the knees: the feet slide back behind them, on the toes
				local s2 = side == "L" and 1 or -1
				local to = Flat2(hip) - pf * 13 + st.left * (s2 * 1.5)
				foot.pos = foot.pos + Flat2(to - foot.pos) * Near(dt, side == fall.side and 9 or 5)
				foot.lift = min(foot.lift + dt * 10, 3)
			elseif fall.trip then
				-- stuck behind it at first, then up and over after the rest of them
				local high = hg.StumbleTrip.Lift(fall.trip, fall.name, u, side ~= fall.trip.caught)
				foot.lift = foot.lift + (high - foot.lift) * Near(dt, 14)
			end
			local ank, toe = Planted(body, foot)
			local drag = hip - ank
			if drag:Length() > body.leg * 0.97 then
				foot.pos = foot.pos + Flat2(drag) * Near(dt, 9)
				foot.lift = max(foot.lift, min(foot.lift + dt * 14, 4))
				ank, toe = Planted(body, foot)
			end
			BD.Leg(body, ang, side, hip, ank, pf, st.left, toe)
			local g = 0.12 + 0.42 * s * (1 - fall.sink * 0.5) * (side == fall.side and 0.7 or 1)
			k["th" .. side], k["ca" .. side], k["ft" .. side] = g, g, g
		end
		fall.reach = deg > 14 or u > 0.55
		fall.arms = 1 - 0.75 * Smooth((u - 0.85) / 0.15)
		Arms(st, ang, k, time, dt, chestUp, cf, chestUp:Cross(cf), 1)
		BD.Follow(body, u < 0.86 and root or nil, ang, k, dt, u < 0.86 and SINKING or FALLING)

		local low = at.z - st.floor < 14 and P.spine.phys:GetPos().z - st.floor < 18
		fall.low = low and (fall.low or time) or nil
		-- a hill does not let them lie: it goes over into the roll while they still come down
		if st.slope and u > 0.72 and hg.SlopeRoll and hg.SlopeRoll.Start(st.ply, rag, d, st.V:Length()) then return "rolls down: " .. fall.why end
		if (fall.low and time - fall.low > 0.25 and u > 0.8) or t > fall.secs + 0.6 then
			-- fell right at the top of a flight of stairs
			if st.V:Length() > 45 and hg.StairsFall and hg.StairsFall.Ahead(at.x, at.y, st.floor, d) then hg.StairsFall.Tumble(st.ply, rag, d) end
			-- or on a slope: nothing to get up on, they roll to the bottom
			if hg.SlopeRoll then hg.SlopeRoll.Start(st.ply, rag, d, st.V:Length()) end
			return "down: " .. fall.why
		end
		return
	end

	------------------------------------------------------------- on the feet
	local w = Walk(st, time, dt)

	-- a wall is something to lean on
	if time >= (st.nextWall or 0) then
		st.nextWall = time + 0.08
		local v = st.V:Length()
		st.wall = nil
		if v > 25 then
			local dir = st.V / v
			local from = P.spine.phys:GetPos()
			local tr = util.TraceLine({start = from, endpos = from + dir * (22 + v * 0.08), filter = BD.Ground, mask = MASK_SOLID})
			if tr.Hit and not tr.StartSolid and abs(tr.HitNormal.z) < 0.35 then
				st.wall = {to = tr.HitPos + WUP * 4, normal = tr.HitNormal, along = WUP:Cross(tr.HitNormal), dist = tr.Fraction * (22 + v * 0.08)}
			end
		end
	end
	if st.wall then
		local into = -st.V:Dot(st.wall.normal)
		if into > 0 then st.V = st.V + st.wall.normal * (into * Near(dt, st.wall.dist < 18 and 16 or 5)) end
		if st.wall.dist < 30 then st.wallAt = st.wallAt or st.wall.normal end
	end
	-- Against it for longer than a second there is no getting off it any more: the back comes
	-- round to the wall and they slide down it
	if st.wallAt and time >= (st.wallLook or 0) then
		st.wallLook = time + 0.1
		local from = P.spine.phys:GetPos()
		local tr = util.TraceLine({start = from, endpos = from - st.wallAt * 33, filter = BD.Ground, mask = MASK_SOLID})
		if tr.Hit and not tr.StartSolid and abs(tr.HitNormal.z) < 0.35 then
			st.wallAt, st.wallHeld = tr.HitNormal, (st.wallHeld or 0) + 0.1
			if st.wallHeld > 1 and not st.neck then
				StartFall(st, time, "slid down the wall", nil, st.wallAt)
				return
			end
		else
			st.wallHeld = max((st.wallHeld or 0) - 0.15, 0)
			if st.wallHeld <= 0 then st.wallAt = nil end
		end
	end

	-- how high the hips can be: weak knees, tired legs, and never higher than the legs reach
	local life = clamp((time - st.startTime) / (st.endTime - st.startTime), 0, 1)
	local sag = 1.8 + 3.5 * st.worn + 3 * st.bent:Length() + st.mv.sag + st.V:Length() * 0.012 + 3.5 * st.daze + 5 * max(life - 0.6, 0) / 0.4 * (1.15 - st.skill)
	st.low = st.low + (st.lowTo - st.low) * Near(dt, 2.4)
	local goal = max(st.floor + body.hip * (1 - st.low) - sag, st.floor + 15)
	for _, foot in pairs(st.feet) do
		if foot.planted then
			local wk = st.weak[foot.side]
			if wk > 0 then goal = goal - 7.5 * wk * (st.feet[Other(foot.side)].planted and 0.5 or 1) end
			local hip = Hip(st, foot.side)
			local delta = Vector(hip.x - foot.pos.x, hip.y - foot.pos.y, 0)
			local d = delta:Length()
			local reach = body.leg * 0.985
			-- heel up before the hips go down
			local lift = clamp(sqrt(max(goal - foot.pos.z - body.ankle, 0) ^ 2 + d * d) - reach, 0, 4.5)
			foot.lift = foot.lift + (lift - foot.lift) * Near(dt, 18)
			-- too far behind to stand on: it drags along on its toes instead of pulling the hips down
			local low = max(goal - body.hip * 0.13 - foot.pos.z - body.ankle - foot.lift, 10)
			local most = sqrt(max(reach * reach - low * low, 4))
			if d > most then
				delta:Mul((d - most) / d)
				foot.pos = foot.pos + delta
				d = most
			end
			goal = min(goal, foot.pos.z + body.ankle + foot.lift + sqrt(max(reach * reach - d * d, 60)))
		end
	end
	for side, wk in pairs(st.weak) do
		if not st.gone[side] then st.weak[side] = max(wk - dt * 0.28, 0) end
	end
	st.zv = st.zv + ((goal - st.z) * 130 - st.zv * 19) * dt
	st.z = min(st.z + st.zv * dt, goal + 3)
	if st.z - st.floor < body.hip * max(0.62 - st.low * 1.15, 0.2) then StartFall(st, time, "the knees go") end

	-- hips: over the standing foot, tilting with the lean, turning with the steps
	local swing, side = 0, 0
	for _, foot in pairs(st.feet) do
		if foot.swing then
			side = foot.side == "L" and 1 or -1
			swing = sin(clamp(foot.swing.t, 0, 1) * pi)
		end
	end
	local pelvisUp = Lean(st, WUP, 0.42) - st.left * (side * swing * 0.12) - st.bent * 0.28
	pelvisUp:Normalize()
	local pf = BD.Flat(BD.Turn(st.front, WUP, st.twist * 0.25 - side * swing * 7 + st.lead * 0.35), pelvisUp)
	pf:Normalize()
	local chestUp = Lean(st, WUP, 1) + st.left * (side * swing * 0.05) + st.bent
	chestUp:Normalize()
	local cf = BD.Flat(BD.Turn(st.front, WUP, st.twist + side * swing * 9 + st.lead), chestUp)
	cf:Normalize()
	ang.pelvis, ang.spine = BD.PelvisAng(pelvisUp, pf), BD.SpineAng(chestUp, cf)
	-- the head keeps itself level when it can
	local headUp = (chestUp * (0.45 + 0.55 * st.daze) + WUP * (0.55 - 0.55 * st.daze)):GetNormalized()
	headUp = BD.Turn(headUp, WUP:Cross(st.front), st.nod)
	local hf = BD.Flat(BD.Turn(st.front, WUP, st.twist * 0.5 + st.lead * 1.25), headUp)
	hf:Normalize()
	ang.head = BD.HeadAng(headUp, hf)
	k.pelvis, k.spine, k.head = 0.62, 0.55, 0.42

	local root = Vector(st.X.x, st.X.y, st.z)
	BD.Place(body, root, ang, 1, 3) -- (the limbs: when they are known, in Follow)

	for i = 1, 2 do
		local s = i == 1 and "R" or "L"
		local foot = st.feet[s]
		local hip = LocalToWorld(P["th" .. s].off, angle_zero, root, ang.pelvis)
		local ank, toe
		if foot.swing then
			local sw = foot.swing
			local t = clamp(sw.t, 0, 1)
			local u = Smooth(t)
			local to = Vector(sw.to.x, sw.to.y, sw.to.z + body.ankle)
			ank = LerpVector(u, sw.from, to)
			ank.z = ank.z + (sw.high or 4) * sin(clamp(t * 1.05, 0, 1) * pi) + max(sw.to.z + body.ankle - sw.from.z, 0) * sin(t * pi) * 0.6
			if sw.cross then ank = ank + st.front * (sw.cross * 5 * sin(t * pi)) end -- round the other shin
			-- toes hang at first and come up for the landing
			local pitch = math.rad(24 + 30 * (1 - u) * sin(min(t * 2, 1) * pi * 0.5) - 12 * u * (1 - Smooth((t - 0.8) / 0.2)))
			toe = st.front * cos(pitch) - WUP * sin(pitch)
		else
			ank, toe = Planted(body, foot)
		end
		foot.at = BD.Leg(body, ang, s, hip, ank, st.front + st.left * ((s == "L" and 1 or -1) * 0.12), st.left, toe) or ank
		local g = foot.swing and 0.6 or 0.8
		k["th" .. s], k["ca" .. s], k["ft" .. s] = g * 0.92, g, foot.swing and 0.6 or 0.92
	end

	Arms(st, ang, k, time, dt, chestUp, cf, chestUp:Cross(cf), 1)
	BD.Follow(body, root, ang, k, dt, GRIP)

	------------------------------------------------------------- how it ends
	local v = st.V:Length()
	if time >= st.endTime and not st.teeter then
		if st.willFall then
			-- no pause: it goes on from the step they are in
			StartFall(st, time, st.neck and "bled out of strength" or "worn out")
			return
		end
		-- they have it: feet under the hips, back straight, and up
		hg.StumbleMoves.Settle(st, time)
		local still = v < 26 and st.lean:Length() < 0.24 and st.feet.R.planted and st.feet.L.planted
		st.still = still and (st.still or 0) + dt or 0
		if st.still > 0.16 or (time - st.settleAt > 1.3 and v < 60) then
			local ply = st.ply
			EndStumble(rag, "caught their balance")
			ply.hgGetupFaceYaw = nil
			-- not at once: the body they leave is held in its last pose while the
			-- player fades over to standing from it (SmoothUnfake, fake/sh_render.lua)
			if hg.FakeUp then
				hg.FakeUp(ply, true, nil, true)
				if IsValid(rag) and ply.FakeRagdoll ~= rag then
					rag:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
					for i = 0, rag:GetPhysicsObjectCount() - 1 do
						local phys = rag:GetPhysicsObjectNum(i)
						if IsValid(phys) then phys:EnableMotion(false) end
					end
				end
			end
		elseif time - st.settleAt > 1.8 then
			StartFall(st, time, "could not stop")
		end
	end
end

-- hit again while they stumble: it does not start over, it gets worse. Lower, wider,
-- less and less control, and after a few of them the floor
local LEVEL_FALL = {0, 0.1, 0.35, 0.65, 0.88, 1}
local LEVEL_FALL_READY = {0, 0.03, 0.1, 0.22, 0.38, 0.55, 0.75} -- by punches they expected
local function Worsen(st, time, dmg, heavy, ready)
	local much = ready and 0.5 or 1
	st.level = st.level + 1
	st.worn = min(st.worn + (0.16 + dmg * 0.002 + (heavy and 0.08 or 0)) * much, 1)
	st.lowTo = min(st.lowTo + (0.05 + dmg * 0.0006) * much, 0.32)
	st.skill = max(st.skill * (ready and 0.94 or 0.86), 0.2)
	st.daze = min(st.daze + 0.1 * much, 1)
	local odds = ((ready and LEVEL_FALL_READY or LEVEL_FALL)[st.level] or 1) + (heavy and 0.15 or 0)
	if random() < odds then
		-- that one was too much: a step or two, and down
		st.willFall = true
		st.endTime = min(st.endTime, time + rand(0.15, 0.7))
	elseif st.level < 4 and not st.headHit then
		st.endTime = max(st.endTime, time + rand(0.6, 1.4))
	end
	SDebug(string.format("%s: hit again, stage %d, worn %.2f%s", IsValid(st.ply) and st.ply:Nick() or "?", st.level, st.worn, st.willFall and ", will fall" or ""))
end

-- Slashed while they stumble: every slash keeps them going for longer, again and again. They
-- are flung about and get lower and worse at it, but a slash never ends it.
local SLASH_MORE, SLASH_MOST = 1.7, 14 -- seconds each one adds, and how far ahead it can get
local function Slashed(st, time, dmg, had)
	st.combo = (st.combo or 0) + 1
	st.slashAt = time
	st.endTime = min(max(had, time + 0.4) + SLASH_MORE, time + SLASH_MOST)
	st.worn = min(st.worn + 0.07 + dmg * 0.001, 0.85)
	st.lowTo = min(st.lowTo + 0.025, 0.24)
	st.skill = max(st.skill * 0.94, 0.3)
	-- (somebody who had lost it already is torn back out of the fall)
	if not (st.noRecover or st.neck or st.kickedLow or st.gone.L or st.gone.R) then st.willFall = st.combo > 3 end
	SDebug(string.format("%s: slashed again (%d), stumbles on for %.1fs", IsValid(st.ply) and st.ply:Nick() or "?", st.combo, st.endTime - time))
end

-- Pushed while they stumble: there is nothing left to catch it with. A step or two the way they
-- were pushed, and down. (A push does no damage, so the damage hook below never hears of it.)
-- power: 0-100. Returns true if it took them down
function hg.ShoveStumbler(ply, dir, power, from)
	local st = hg.GetStumbleState(ply)
	if not st or st.fall or st.over or not isvector(dir) or not Finite(dir) then return false end
	dir = Flat2(dir)
	if dir:LengthSqr() < 0.0001 then return false end
	dir:Normalize()
	local time = CurTime()
	power = clamp(power or 40, 25, 100)
	TakeHit(st, {part = "body", kind = "shove", dir = dir, damage = power, speed = clamp(power * 3, 120, 190), from = from})
	hg.StumbleMoves.Hit(st, "shove", time)
	st.carry = dir * max(st.V:Dot(dir), 90)
	st.settleAt, st.still = nil, nil
	st.willFall, st.noRecover = true, true
	st.endTime = min(st.endTime, time + rand(0.12, 0.35))
	if st.teeter then
		-- on an edge: over it, or back from it onto the floor
		if dir:Dot(st.teeter.dir) > 0 then st.teeter.till = time else st.teeter = nil end
	end
	SDebug((IsValid(ply) and ply:Nick() or "?") .. ": pushed while stumbling, goes down")
	return true
end

local function EndReason(rag, st, time)
	local ply = st.ply
	if not IsValid(ply) or not ply:Alive() or ply.FakeRagdoll ~= rag then return "died or got up" end
	if time >= st.nextBusyCheck then
		st.nextBusyCheck = time + 0.1
		-- (no crouch key here: the game holds it down by itself for everyone in a
		-- ragdoll, which ended every stumble after 0.3 seconds)
		return BodyBusy(ply, rag, st.amputee) or (BeingCarried(rag) and "picked up") or nil
	end
end

-- One stumble is worked out on every tick. From the second one on, or when the server is behind
-- anyway, they take turns: each on every other tick, over the time of both. The body keeps the speed
-- it was given in between, so nothing of it is seen
local broken, late, lastThink, turn = 0, 0, 0, 0
hook.Add("Think", "hg_ragdollreactions_stumble", function()
	local sys = SysTime()
	local took = sys - lastThink
	lastThink = sys
	if next(stumbling) == nil then return end
	local time, tick = CurTime(), FrameTime()
	if tick <= 0 then return end
	if took < 1 then late = late + (took / tick - late) * 0.1 end
	turn = turn + 1
	local halves = late > 1.25 or next(stumbling, (next(stumbling))) ~= nil

	for rag, st in pairs(stumbling) do
		if not IsValid(rag) then
			stumbling[rag] = nil
			if hg.Balance then hg.Balance.Stop(st) end
			if hg.StumbleArm then hg.StumbleArm.Set(st.ply, 0) end
		elseif halves and (st.owed or 0) == 0 and (st.odd or 0) ~= turn % 2 then
			st.owed = tick
		else
			local dt = min(tick + (st.owed or 0), 0.05)
			st.owed = 0
			local why = EndReason(rag, st, time)
			if not why then
				local ok, result = pcall(Update, rag, st, time, dt)
				why = result
				if not ok then
					why = "error"
					if time > broken then
						broken = time + 10
						ErrorNoHalt("[hg_stumble] " .. tostring(result) .. "\n")
					end
				end
			end
			if why and stumbling[rag] == st then
				EndStumble(rag, why)
				-- walked or fell clean off something high: straight into the fall
				if why == "off the ground" and hg.FallAnim and IsValid(st.ply) and st.ply.FakeRagdoll == rag then
					local at = rag:GetPos()
					if not hg.BodyDrive.Floor(at.x, at.y, at.z, 0, 150) then
						local dir = st.V:LengthSqr() > 100 and Flat2(st.V):GetNormalized() or Vector(st.front)
						hg.FallAnim.Begin(st.ply, rag, {dir = dir, spin = 70})
					end
				end
			end
		end
	end
end)

---------------------------------------------------------------------------
-- what starts and ends one
---------------------------------------------------------------------------
hook.Add("Should Fake Up", "hg_reactions_stumble", function(ply)
	if hg.IsStumbling(ply) then return false end
end)

-- the feet belong to the stumble; the arms are still the player's when they use them
hook.Add("CanControlFake", "hg_reactions_stumble", function(ply, rag)
	if asking or not stumbling[rag] then return end
	-- (with a weapon up they stay with the stumble: the weapon itself does the rest)
	if not stumbling[rag].armed and (ply:KeyDown(IN_ATTACK) or ply:KeyDown(IN_ATTACK2)) then return end
	return false
end)

hook.Add("Fake", "hg_reactions_stumble", function(ply, rag)
	if not IsValid(ply) or not IsValid(rag) or ply.FakeRagdoll ~= rag then return end

	local time = CurTime()
	ply.hgFakedAt = time
	ply.hgFakeSpeed = ply:GetVelocity():Length2D()
	ply.hgFakeCrouched = ply:Crouching()
	if not cvEnabled:GetBool() then return end
	if time - (ply.hgVoluntaryFakeAt or -1) < 0.1 then
		SDebug(ply:Nick() .. ": no stumble: went down on purpose")
		return
	end

	-- a tick later: whatever knocked them down has set its stun / animation by then
	timer.Simple(0, function()
		if not IsValid(ply) or not IsValid(rag) or ply.FakeRagdoll ~= rag then return end
		if rag.hgStumbleTest or ply.ZC_Neck then return end -- the neck cut starts its own
		if CurTime() - (ply.hgPulledAt or 0) < 0.4 then return end -- somebody has them by the weapon in them (sh_pullout.lua)
		if hg.Amputee and hg.Amputee.Fall(ply, rag) then return end

		local hit = ply.hgStumbleHit
		if hit and CurTime() - hit.time > 1 then hit = nil end
		if hit and (hit.blast or hit.damage >= Cfg.InstantDamage and hit.kind ~= "drop" and hit.kind ~= "kick") then
			SDebug(ply:Nick() .. ": no stumble: hit too hard")
			return
		end

		if hit and hit.dir then
			hg.RagdollStumble(ply, rag, nil, nil, false, nil, {hit = hit})
		else
			-- tripped, or just lost their feet: on in the direction they were going
			local vel = rag:GetVelocity()
			local dir = vel:Length2D() > 30 and vel or Angle(0, rand(-180, 180), 0):Forward()
			hg.RagdollStumble(ply, rag, dir, vel:Length2D() > 30 and 45 or 105)
		end
	end)
end)

-- which part of the body a hit landed on
local GROUPS = {[HITGROUP_HEAD or 1] = "head", [HITGROUP_CHEST or 2] = "chest", [HITGROUP_STOMACH or 3] = "gut",
	[HITGROUP_LEFTARM or 4] = "armL", [HITGROUP_RIGHTARM or 5] = "armR", [HITGROUP_LEFTLEG or 6] = "legL", [HITGROUP_RIGHTLEG or 7] = "legR"}

local function PartHit(ply, dmgInfo, hitgroup)
	if GROUPS[hitgroup or -1] then return GROUPS[hitgroup] end
	local pos = dmgInfo:GetDamagePosition()
	if not pos or pos:LengthSqr() < 1 then return "body" end
	local up = pos.z - ply:GetPos().z
	local tall = ply:Crouching() and 46 or 70
	if up > tall * 0.86 then return "head" end
	if up < tall * 0.42 and up > 0 then
		local side = (pos - ply:GetPos()):Dot(ply:GetRight())
		return side > 0 and "legR" or "legL"
	end
	return "body"
end

local FISTS = {weapon_hands_sh = true, weapon_hg_coolhands = true}
-- what kind of hit this was, and how likely it ends on the floor (nil = their balance decides)
local function KindOf(ply, dmgInfo, bullet, time)
	local note = ply.hgHitKind
	if note and time - note.time < 0.1 then return note.kind, note.fall end
	if bullet then return "bullet" end
	if dmgInfo:IsDamageType(DMG_SLASH) then return "sharp" end
	local att, inf = dmgInfo:GetAttacker(), dmgInfo:GetInflictor()
	if IsValid(att) and att:IsPlayer() then
		if IsValid(inf) and inf == att then inf = att:GetActiveWeapon() end
		if att:GetNWFloat("InLegKick", 0) > time or att:GetNWFloat("InDropkick", 0) > time then return "kick" end
		local rag = att.FakeRagdoll
		if IsValid(rag) and FloorKick(rag) then return "legs" end
		if IsValid(inf) and FISTS[inf:GetClass()] then return "punch" end
	end
	return "blunt"
end

hook.Add("HomigradDamage", "hg_reactions_damage", function(victim, dmgInfo, hitgroup)
	if not IsValid(victim) or not dmgInfo or not cvEnabled:GetBool() then return end

	-- the organ code spends the damage before this hook runs
	local dmg = hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage()
	if not dmg or dmg <= 0 then return end

	local ply = victim
	if not victim:IsPlayer() then
		ply = victim:IsRagdoll() and hg.RagdollOwner and hg.RagdollOwner(victim) or nil
	end
	if not IsValid(ply) or not ply:IsPlayer() then return end

	local time = CurTime()
	local blast = dmgInfo:IsDamageType(DMG_BLAST)
	local bullet = dmgInfo:IsBulletDamage() or dmgInfo:IsDamageType(DMG_BUCKSHOT)
	-- a heavy calibre throws them further, a small one or one that came through a wall less
	if bullet and hg.BulletBlow then dmg = dmg * hg.BulletBlow(victim) end
	local rag = ply.FakeRagdoll
	local dir = Flat2(dmgInfo:GetDamageForce())
	if dir:LengthSqr() < 1 then
		local att = dmgInfo:GetAttacker()
		if IsValid(att) and att ~= ply then dir = Flat2(ply:GetPos() - att:GetPos()) end
	end
	dir = dir:LengthSqr() >= 1 and dir:GetNormalized() or nil
	local part = PartHit(ply, dmgInfo, hitgroup)
	local kind, odds = KindOf(ply, dmgInfo, bullet, time)
	local from = dmgInfo:GetAttacker()
	if not IsValid(from) or from == ply or not (from:IsPlayer() or from:IsNPC()) then from = nil end
	local ready = kind == "punch" and Expected(ply, from, time)
	if from then NoteFight(ply, from, time) end
	-- a kick from the floor takes the legs away
	if kind == "legs" and part ~= "legL" and part ~= "legR" then part = random(2) == 1 and "legL" or "legR" end

	if not IsValid(rag) then
		-- still standing: remembered for the fall that may follow
		local hit = ply.hgStumbleHit
		if not hit or time - hit.time > 1 then
			hit = {damage = 0, biggest = 0}
			ply.hgStumbleHit = hit
		end
		hit.time = time
		hit.damage = hit.damage + dmg
		hit.blast = hit.blast or (blast and dmg >= Cfg.MinDamage)
		if dmg >= hit.biggest then
			hit.biggest, hit.part, hit.bullet, hit.kind, hit.from = dmg, part, bullet, kind, from
			hit.fall = odds or hit.fall
			hit.ready = ready
			hit.dir = dir or hit.dir
			-- a hit beside the middle of the body turns them round it
			local pos = dmgInfo:GetDamagePosition()
			if dir and pos and pos:LengthSqr() > 1 then
				local arm = Flat2(pos - ply:WorldSpaceCenter())
				hit.turn = clamp((arm.x * dir.y - arm.y * dir.x) * 16, -170, 170)
			end
		end

		-- a shot leg folds under a runner; someone standing may keep it together
		if bullet and (part == "legL" or part == "legR") and cvLegs:GetBool() and ply:Alive() and ply:OnGround()
			and not ply:InVehicle() and dmg >= 6 and time > (ply.hgLegShotAt or 0) then
			ply.hgLegShotAt = time + 0.9
			local running = ply:GetVelocity():Length2D() > Cfg.RunningFrom
			if random() < (running and Cfg.LegRunning or Cfg.LegStanding) then
				timer.Simple(0, function()
					if IsValid(ply) and ply:Alive() and not IsValid(ply.FakeRagdoll) and hg.Fake then hg.Fake(ply) end
				end)
			end
		end
		return
	end

	local st = stumbling[rag]
	if not st then return end
	-- the same bullet reaches this hook once for every organ it went through
	local fresh = st.hitAt == time -- nothing new, only more of the same blow
	if fresh and st.hitPart == part then dmg = dmg * 0.3 end
	st.hitAt, st.hitPart = time, part
	if dmg < 2 then return end

	if st.fall then return end
	local kicked = kind == "kick" or kind == "legs" or kind == "drop"
	local slash, had = kind == "sharp", st.endTime
	if dir then
		TakeHit(st, {part = part, dir = dir, damage = kicked and max(dmg, 45) or ready and dmg * READY.hit or dmg, bullet = bullet, kind = kind, from = from})
		-- a light tap only shakes them, a real one makes it worse
		if dmg > 8 or kicked then
			hg.StumbleMoves.Hit(st, kind, time)
			st.settleAt, st.still = nil, nil
			if slash then
				-- (one swing goes through several organs)
				if time - (st.slashAt or 0) > 0.12 then Slashed(st, time, dmg, had) else st.endTime = max(st.endTime, had) end
			elseif not fresh then Worsen(st, time, dmg, kicked, ready) end
			if ready then st.ready = true end
			if kicked and st.crouch then st.willFall = true end
		end
	end
	if slash then return end
	st.disrupt = st.disrupt + dmg * (dmgInfo:IsDamageType(DMG_CLUB) and 1.2 or 1) * (ready and READY.disrupt or 1)
	if (st.disrupt >= Cfg.DisruptMax and not st.neck) or (blast and dmg >= 30) then StartFall(st, time, "hit again") end
end)

hook.Add("PlayerDeath", "hg_reactions_stumble", function(ply)
	EndStumble(ply.FakeRagdoll or NULL, "died")
	ply.hgStumbleHit, ply.hgFoes = nil, nil
end)

---------------------------------------------------------------------------
-- settings and test
---------------------------------------------------------------------------
cvars.AddChangeCallback("stumbling_enabled", function(_, _, new)
	local on = tonumber(new) == 1
	if not on then
		local list = {}
		for rag in pairs(stumbling) do list[#list + 1] = rag end
		for _, rag in ipairs(list) do EndStumble(rag, "stumbling disabled") end
	end
	print("[hg_stumble] stumbling " .. (on and "enabled" or "disabled"))
end, "hg_stumble_master")

hook.Add("InitPostEntity", "hg_stumble_setup", function()

	print("[hg_stumble] stumbling is " .. (cvEnabled:GetBool() and "on" or "OFF (stumbling_enabled 1 turns it on)"))

	-- the workshop Fedhoria takes over every ragdoll and fights this
	if ConVarExists("fedhoria_enabled") and GetConVar("fedhoria_enabled"):GetBool() then
		if not pcall(function() GetConVar("fedhoria_enabled"):SetBool(false) end) then RunConsoleCommand("fedhoria_enabled", "0") end
		print("[hg_stumble] workshop Fedhoria switched off (it fights the fake ragdoll)")
	end
end)

local PARTNAMES = {head = "head", chest = "chest", gut = "gut", legl = "legL", legr = "legR", arml = "armL", armr = "armR"}
concommand.Add("hg_stumble_test", function(ply, _, args)
	if not IsValid(ply) or not ply:IsAdmin() then return end
	-- on whoever is being looked at, else on yourself
	local who = ply:GetEyeTrace().Entity
	if not IsValid(who) or not who:IsPlayer() then who = ply end
	if not who:Alive() then ply:ChatPrint("[stumble test] dead") return end
	if IsValid(who.FakeRagdoll) then ply:ChatPrint("[stumble test] stand up first") return end

	local speed, way, part, kind = 140, "front", "body", "blunt"
	for _, a in ipairs(args) do
		a = string.lower(a)
		if tonumber(a) then speed = tonumber(a)
		elseif PARTNAMES[a] then part = PARTNAMES[a]
		elseif hg.StumbleMoves.Decks[a] then kind = a
		else way = a end
	end
	hg.Fake(who, nil, nil, true)
	local rag = who.FakeRagdoll
	if not IsValid(rag) then ply:ChatPrint("[stumble test] could not go down") return end
	rag.hgStumbleTest = true -- no random roll on top

	timer.Simple(0, function()
		if not IsValid(who) or not IsValid(rag) then return end
		local yaw = Angle(0, who:EyeAngles().y, 0)
		local dir = way == "back" and -yaw:Forward() or way == "left" and -yaw:Right() or way == "right" and yaw:Right() or yaw:Forward()
		local ok, why = hg.RagdollStumble(who, rag, dir, speed, true, nil, {hit = {part = part, kind = kind, from = ply ~= who and ply or nil, dir = dir, damage = clamp(speed / 3, 5, 80), speed = speed}})
		if IsValid(ply) then ply:ChatPrint("[stumble test] " .. (ok and "started" or "did not start: " .. tostring(why))) end
	end)
end)

-- puts something in the way and stumbles into it
local TRIPS = {crate = "models/props_junk/wood_crate001a.mdl", low = "models/props_junk/cardboard_box001a.mdl", tall = "models/props_c17/FurnitureDresser001a.mdl"}
concommand.Add("hg_trip_test", function(ply, _, args)
	if not IsValid(ply) or not ply:IsAdmin() then return end
	local who = ply:GetEyeTrace().Entity
	if not IsValid(who) or not who:IsPlayer() then who = ply end
	if not who:Alive() or IsValid(who.FakeRagdoll) then ply:ChatPrint("[trip test] stand up first") return end
	local what, way = "body", "front"
	for _, a in ipairs(args) do
		a = string.lower(a)
		if a == "body" or TRIPS[a] then what = a else way = a end
	end
	local yaw = Angle(0, who:EyeAngles().y, 0)
	local dir = way == "back" and -yaw:Forward() or way == "left" and -yaw:Right() or way == "right" and yaw:Right() or yaw:Forward()
	local at = who:GetPos() + dir * 62
	local ent = ents.Create(what == "body" and "prop_ragdoll" or "prop_physics")
	ent:SetModel(TRIPS[what] or "models/Humans/Group01/male_07.mdl")
	ent:SetPos(at + WUP * 12)
	ent:SetAngles(Angle(what == "body" and 90 or 0, dir:Angle().y + 90, 0))
	ent:Spawn()
	if what ~= "body" then ent:SetPos(at - WUP * ent:OBBMins().z + WUP) end
	SafeRemoveEntityDelayed(ent, 15)
	timer.Simple(what == "body" and 1.5 or 0.5, function()
		if not IsValid(who) or not who:Alive() or IsValid(who.FakeRagdoll) then return end
		hg.Fake(who, nil, nil, true)
		local rag = who.FakeRagdoll
		if not IsValid(rag) then return end
		rag.hgStumbleTest = true
		timer.Simple(0, function()
			if not IsValid(who) or not IsValid(rag) then return end
			hg.RagdollStumble(who, rag, dir, 170, true, 4, {vel = dir * 150, hit = {part = "body", kind = "shove", dir = dir, damage = 40, speed = 170}})
		end)
	end)
end)
