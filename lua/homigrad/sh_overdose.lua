-- Overdosing on opioids, for as long as they are on their feet (what the drug does inside:
-- organism/tier_1/modules/sv_opioid.lua; on the floor: fake/sv_overdose_anim.lua; the body:
-- cl_overdose_pose.lua; what they see: cl_overdose_screen.lua).
--
--   standing still   they fold at the waist and hang there with bent knees, sink, catch
--                    themselves and sink again. Fentanyl the most, heroin and morphine less
--   walking          half walking, half stumbling: where to is still theirs, but the legs take
--                    side steps of their own, and now and then they go down
--   led by the arm   somebody with bare hands holds the right mouse button on them: both hands
--                    on their arm, and they stumble after them. By the legs they fall over
--
-- How bad it is goes to everybody as NWFloat hgOD (0..1); the same sums run on the server
-- and on the client who is walking, so the steps are not corrected afterwards.
--
-- overdose_pose_test <0-1|off> [fentanyl|heroin|morphine] [player]   (admin) at once
-- hg_overdose_stumble 0/1   (server) the legs' own steps

hg = hg or {}
hg.Overdose = hg.Overdose or {}
local O = hg.Overdose

local IsValid, CurTime = IsValid, CurTime
local sin, cos, floor, pi, clamp, min, max, abs = math.sin, math.cos, math.floor, math.pi, math.Clamp, math.min, math.max, math.abs
local cvStumble = CreateConVar("hg_overdose_stumble", "1", { FCVAR_REPLICATED, FCVAR_ARCHIVE, FCVAR_NOTIFY }, "Overdosing players stumble about", 0, 1)

O.KINDS = { "fentanyl", "heroin", "morphine" }
-- how far they fold over
local FOLD = { 1, 0.62, 0.45 }

function O.Of(ply) return ply:GetNWFloat("hgOD", 0) end
function O.Kind(ply) return ply:GetNWInt("hgODKind", 1) end
function O.Leader(ply) local by = ply:GetNWEntity("hgLeadBy") return IsValid(by) and by or nil end

local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
O.Smooth = Smooth
-- the same "random" number everywhere: n is which one, 0..1
local function Hash(ply, n) local x = sin(n * 12.9898 + ply:EntIndex() * 78.233) * 43758.5453 return x - floor(x) end
O.Hash = Hash

function O.Standing(ply)
	return ply:Alive() and not ply:InVehicle() and ply:GetMoveType() == MOVETYPE_WALK
		and not IsValid(ply:GetNWEntity("FakeRagdoll")) and not (SERVER and IsValid(ply.FakeRagdoll))
end

-- the slow rhythm of it: 0 up .. 1 as far down as it goes. They sink for seconds, the head
-- drops, they catch themselves and start again. Second: just being caught (0..1)
function O.Nod(ply, now)
	local seed = ply:EntIndex() * 3.7
	local T = 9.5
	local x = (now + seed) / T
	local i = floor(x)
	local u = x - i
	local long = 0.72 + 0.2 * Hash(ply, i)
	if u < long then return 0.3 + 0.7 * Smooth(u / long) ^ 0.8, 0 end
	local c = (u - long) / (1 - long)
	return 1 - 0.7 * Smooth(c / 0.45), sin(min(c / 0.8, 1) * pi)
end

-- the legs' own ideas. k: how bad. Returns a push (flat vector), how much their own steps
-- count and how far those are turned (degrees)
function O.Stagger(ply, now, k, dir)
	-- (the legs are the first to go: one whole needle already has them all over the place)
	k = k ^ 0.65
	local seed = ply:EntIndex() * 1.7
	local T = 1.55 - 0.45 * k
	local x = now / T + seed
	local i = floor(x)
	local u = (x - i) * T
	local push = Vector(0, 0, 0)
	local moving = dir and dir:LengthSqr() > 0.01
	local hard = 0
	if Hash(ply, i) < (moving and 0.3 + 0.55 * k or k > 0.3 and 0.3 * k or 0) then
		local side = Hash(ply, i + 0.37) < 0.5 and -1 or 1
		local a = moving and math.deg(math.atan2(dir.y, dir.x)) + side * (55 + 60 * Hash(ply, i + 0.71)) or 360 * Hash(ply, i + 0.71)
		hard = sin(clamp(u / (0.62 + 0.25 * k), 0, 1) * pi) * (0.55 + 0.45 * Hash(ply, i + 0.13))
		push = Angle(0, a, 0):Forward() * ((50 + 105 * k) * hard)
	end
	local own = (1 - 0.5 * k) * (1 - 0.3 * k * (0.5 + 0.5 * sin(now * 2.7 + 1.3 * sin(now * 1.1 + seed))))
	local turn = k * (24 * sin(now * 0.83 + seed) + 15 * sin(now * 2.17 + seed * 2.3))
	return push, own, turn, hard
end

local KEEP = 33 -- how far behind they are when they are led
-- how fast and where to, after somebody who has them by the arm
function O.Follow(ply, by, now, k)
	local d = by:GetPos() - ply:GetPos()
	d.z = 0
	local l = d:Length()
	if l < 1 then return Vector(0, 0, 0), 0 end
	d:Mul(1 / l)
	local pull = l - KEEP
	local pace = by:GetVelocity():Length2D()
	-- (as fast as the one in front, and the rest to close up)
	local v = clamp(pull * 5.5 + max(by:GetVelocity():Dot(d), 0) * clamp(1 + pull / 12, 0, 1), -40, min(pace + 55, 190))
	if abs(pull) < 3 then v = 0 end
	-- pulled along, but the feet still go where they like
	local side = Vector(-d.y, d.x, 0) * (sin(now * 3.1 + ply:EntIndex()) * 26 * k * clamp(pace / 60, 0, 1))
	return d * v + side, l
end

local function Put(mv, want, most)
	local yaw = Angle(0, mv:GetMoveAngles().y, 0)
	mv:SetForwardSpeed(want:Dot(yaw:Forward()))
	mv:SetSideSpeed(want:Dot(yaw:Right()))
	mv:SetMaxSpeed(most)
	mv:SetMaxClientSpeed(most)
end

-- (after the walking code, which makes full steps out of whatever it is given)
hook.Add("Move", "hg_overdose", function(ply, mv)
	-- you can't run with somebody hanging on your hands
	if (CLIENT or ply.hgLeadingOf) and IsValid(ply:GetNWEntity("hgLeads")) then
		mv:SetMaxClientSpeed(min(mv:GetMaxClientSpeed(), 118))
		mv:SetMaxSpeed(min(mv:GetMaxSpeed(), 118))
	end
	local k = ply:GetNWFloat("hgOD", 0)
	-- (the same legs, but wide awake: sh_drunk.lua)
	local drunk = hg.Drunk and hg.Drunk(ply) * 0.8 or 0
	local merry = drunk > k
	if merry then k = drunk end
	local by = O.Leader(ply)
	if k < 0.06 and not by or not cvStumble:GetBool() or not ply:IsOnGround() or not O.Standing(ply) or ply:WaterLevel() > 1 then return end
	local now = CurTime()
	local yaw = Angle(0, mv:GetMoveAngles().y, 0)
	local own = yaw:Forward() * mv:GetForwardSpeed() + yaw:Right() * mv:GetSideSpeed()
	local top = mv:GetMaxClientSpeed()
	local l = own:Length()
	if l > top and l > 0 then own:Mul(top / l) l = top end
	if by then
		local v = O.Follow(ply, by, now, max(k, 0.3))
		-- (and a little of their own will)
		v = v + own * 0.15
		Put(mv, v, max(v:Length(), 1))
		return
	end
	local push, much, turn = O.Stagger(ply, now, k, l > 15 and own or nil)
	own:Rotate(Angle(0, turn, 0))
	own:Mul(merry and 0.4 + 0.6 * much or much)
	own:Add(push)
	local n = own:Length()
	if n < 2 and l < 2 then return end
	Put(mv, own, max(n, 1))
end)

if SERVER then
	local rand, random = math.Rand, math.random
	local leads = O.leads or {} -- [who is led] = { by, wep, at }
	O.leads = leads

	local function Set(ply, k, kind)
		k = k < 0.015 and 0 or math.Round(k, 2)
		if ply.hgODSent ~= k then ply.hgODSent = k ply:SetNWFloat("hgOD", k) end
		if kind and ply.hgODKindSent ~= kind then ply.hgODKindSent = kind ply:SetNWInt("hgODKind", kind) end
	end

	---------------------------------------------------------------------------
	-- by the arm
	---------------------------------------------------------------------------
	function O.LetGo(ply)
		local s = leads[ply]
		leads[ply] = nil
		if IsValid(ply) then ply:SetNWEntity("hgLeadBy", NULL) end
		if s and IsValid(s.by) then s.by:SetNWEntity("hgLeads", NULL) s.by.hgLeadingOf = nil end
	end

	local function Fits(ply) return IsValid(ply) and O.Standing(ply) and ply.organism and not ply.organism.otrub end
	local function ArmOf(ply, by)
		local org = ply.organism
		local at = by:GetPos() - ply:GetPos()
		local r = at:Dot(Angle(0, ply:EyeAngles().y, 0):Right()) > 0
		if org[(r and "rarm" or "larm") .. "amputated"] then r = not r end
		if org[(r and "rarm" or "larm") .. "amputated"] then return end
		return r and 0 or 1
	end

	-- (the legs of somebody who stands there are further from the eyes than hands get, but not
	-- for somebody who bends down for them)
	function O.TryGrab(by, wep)
		local from = select(1, hg.eye(by))
		local tr = util.QuickTrace(from, by:GetAimVector() * 86, { by })
		local ply = tr.Entity
		if not IsValid(ply) or not ply:IsPlayer() or (ply:GetPos() - by:GetPos()):Length2D() > 56 then return false end
		return O.Grab(by, ply, tr.HitPos, wep)
	end

	-- somebody with bare hands takes hold of them where he is looking. true: that is all there is to it
	function O.Grab(by, ply, at, wep)
		if not IsValid(ply) or not ply:IsPlayer() or O.Of(ply) < 0.12 and hg.Drunk(ply) < 0.25 or leads[ply] or by.hgLeadingOf or not Fits(ply) or not Fits(by) or O.Leader(by) then return false end
		if at.z - ply:GetPos().z < 28 then
			-- the legs are pulled away from under them
			hg.Fake(ply, nil, true)
			ply.organism.lightstun = CurTime() + 2.5
			timer.Simple(0, function()
				if not IsValid(ply) or not IsValid(by) or not IsValid(wep) or by:GetActiveWeapon() ~= wep then return end
				local rag = ply.FakeRagdoll
				if not IsValid(rag) or not by:KeyDown(IN_ATTACK2) then return end
				local bone, pos = 0, at
				if hg.ResolveGrabBone then bone, pos = hg.ResolveGrabBone(by, rag, at) end
				if bone then wep:SetCarrying(rag, bone, pos, (by:EyePos() - at):Length()) end
				for _, name in ipairs({ "Pelvis", "Spine2" }) do
					local b = rag:LookupBone("ValveBiped.Bip01_" .. name)
					local phys = b and rag:GetPhysicsObjectNum(rag:TranslateBoneToPhysBone(b))
					if IsValid(phys) then phys:AddVelocity((ply:GetPos() - by:GetPos()):GetNormalized() * (name == "Pelvis" and 20 or 75) - Vector(0, 0, 40)) end
				end
			end)
			return true
		end
		local arm = ArmOf(ply, by)
		if not arm or not hg.CanUseRightHand(by) and not hg.CanUseLeftHand(by) then return false end
		leads[ply] = { by = by, wep = wep, at = CurTime() }
		by.hgLeadingOf = ply
		ply:SetNWInt("hgLeadArm", arm)
		ply:SetNWEntity("hgLeadBy", by)
		by:SetNWEntity("hgLeads", ply)
		ply:EmitSound("player/clothes_generic_foley_0" .. random(5) .. ".wav", 60, random(92, 104))
		return true
	end

	hook.Add("Think", "hg_overdose_lead", function()
		if next(leads) == nil then return end
		for ply, s in pairs(leads) do
			local by = s.by
			local ok = Fits(ply) and Fits(by) and by:KeyDown(IN_ATTACK2) and by:GetActiveWeapon() == s.wep and not (s.wep.GetFists and s.wep:GetFists())
				and (O.Of(ply) > 0.05 or hg.Drunk(ply) > 0.15) and by:GetPos():DistToSqr(ply:GetPos()) < 105 * 105
			if not ok then O.LetGo(ply) end
		end
	end)
	for _, name in ipairs({ "PlayerDeath", "PlayerDisconnected", "PlayerSpawn" }) do
		hook.Add(name, "hg_overdose_lead", function(ply)
			if leads[ply] then O.LetGo(ply) end
			if ply.hgLeadingOf then O.LetGo(ply.hgLeadingOf) end
		end)
	end

	---------------------------------------------------------------------------
	-- going down, being sick, the sound of it
	---------------------------------------------------------------------------
	local BREATH = {}
	for i = 1, 13 do BREATH[i] = "breathing/agonalbreathing_" .. i .. ".wav" end
	local DOWN = { "My legs...", "I can't... feel the floor...", "Just... need to sit down...", "Everything is... so heavy..." }
	local SICK = { "Ugh... everything's spinning...", "I'm gonna... throw...", "My stomach..." }

	-- called by sv_opioid.lua on every think of somebody with something in them
	function O.Think(owner, org, dt, k)
		if not owner:IsPlayer() then return end
		local kind = table.KeyFromValue(O.KINDS, org.opioidType) or 1
		Set(owner, k, kind)
		if k < 0.05 or not owner:Alive() then return end
		local now = CurTime()
		local body = hg.GetCurrentCharacter(owner)
		if not IsValid(body) then return end
		local down = body ~= owner

		-- a wet snore, further and further apart, and quieter
		if k > 0.22 and now >= (org.hgODBreath or 0) then
			org.hgODBreath = now + rand(3.2, 4.6) + 5.5 * k * k
			if not org.vomitInThroat and (org.hgPukeBusy or 0) < now and not owner:GetNWBool("ZC_NeckActive", false) then
				body:EmitSound(BREATH[random(#BREATH)], down and 62 or 56, random(80, 92) + (ThatPlyIsFemale and ThatPlyIsFemale(body) and 12 or 0), clamp(0.35 + 0.5 * k, 0, 0.8), CHAN_STATIC)
			end
		end

		-- the stomach
		if k > 0.18 then
			org.opioidVomitNext = org.opioidVomitNext or now + rand(7, 16)
			if now >= org.opioidVomitNext then
				org.opioidVomitNext = now + rand(14, 30) * (1 - 0.35 * k)
				if hg.QueueVomit then hg.QueueVomit(owner, rand(0.2, 1), k > 0.6 and random(3) == 1 and hg.PUKE_BILE or hg.PUKE_FOOD, rand(0.4, 0.55 + 0.4 * k), SICK) end
			end
		end

		-- the legs give way: seldom when they stand, more often when they walk, and more often the worse it is
		if not down and k > 0.3 and not leads[owner] and now >= (org.hgODFall or 0) then
			org.hgODFall = now + 0.5
			local speed = owner:GetVelocity():Length2D()
			local _, _, _, hard = O.Stagger(owner, now, k, speed > 15 and owner:GetVelocity() or nil)
			local chance = (k - 0.3) * (speed > 170 and 0.24 or speed > 25 and 0.085 or 0.018) * (hard > 0.4 and 2 or 1)
			if owner:IsOnGround() and random() < chance and not owner:InVehicle() and (owner.hgODUp or 0) < now then
				hg.Fake(owner)
				org.lightstun = now + 1.5 + 3 * k
				if owner.Notify and not org.otrub then owner:Notify(DOWN[random(#DOWN)], 8, "od_fall", 0) end
			end
		end

		-- on the floor the body does things of its own
		local M = hg.Motor
		if down and k > 0.2 and M and body:IsRagdoll() and body == owner.FakeRagdoll then
			local still = org.otrub
			if not still then
				for _, key in ipairs({ IN_ATTACK, IN_ATTACK2, IN_FORWARD, IN_BACK, IN_MOVELEFT, IN_MOVERIGHT, IN_JUMP }) do
					if owner:KeyDown(key) then org.hgODMoved = now end
				end
				still = now - (org.hgODMoved or 0) > 1.6 / (0.5 + k)
			end
			local m = M.Get(body)
			if still and not m then
				M.Start(body, "overdose", { org = org })
			elseif not still and m and m.name == "overdose" then
				M.Stop(body, 0.5)
			end
		end
	end

	hook.Add("Fake Up", "hg_overdose", function(ply) ply.hgODUp = CurTime() + 4 end)
	hook.Add("Org Clear", "hg_overdose", function(org)
		org.hgODBreath, org.hgODFall, org.hgODMoved = nil, nil, nil
		if IsValid(org.owner) and org.owner:IsPlayer() then Set(org.owner, 0) end
	end)

	-- the hitboxes hang over with the body; ten times a second is enough for that
	hook.Add("Player Think", "hg_overdose_hitboxes", function(ply, now)
		if now < (ply.hgODBones or 0) then return end
		local k = ply:GetNWFloat("hgOD", 0)
		if k < 0.06 and not ply.hgODBent then return end
		ply.hgODBones = now + 0.1
		local a = 0
		if k >= 0.06 and O.Standing(ply) then a = O.Fold(ply, now, k) * 21 end
		ply.hgODFoldNow = Lerp(0.3, ply.hgODFoldNow or 0, a)
		ply.hgODBent = ply.hgODFoldNow > 0.2
		local turn = Angle(0, ply.hgODBent and ply.hgODFoldNow or 0, 0)
		for _, name in ipairs({ "spine", "spine1", "spine2" }) do hg.bone.Set(ply, name, vector_origin, turn, "overdose", nil, 0.1) end
	end)

	concommand.Add("overdose_pose_test", function(ply, _, args)
		if IsValid(ply) and not ply:IsAdmin() then return end
		local target = ply
		if args[3] then
			target = nil
			for _, v in ipairs(player.GetAll()) do if string.find(string.lower(v:Nick()), string.lower(args[3]), 1, true) then target = v break end end
		end
		if not IsValid(target) or not target.organism then return end
		local org = target.organism
		if args[1] == "off" then
			org.analgesia, org.opioidOverdose, org.opioidOdSince, org.hgODHold = 0, 0, nil, nil
			org.consciousness = 1
			Set(target, 0)
			return
		end
		local kind = string.lower(args[2] or "fentanyl")
		if not table.HasValue(O.KINDS, kind) then kind = "fentanyl" end
		org.opioidType = kind
		org.hgODHold = clamp(tonumber(args[1]) or 0.5, 0, 1) -- (sv_opioid.lua keeps it there)
	end)
end

-- how far they are bent over right now, 0..1 (1: the chest hangs level with the hips)
function O.Fold(ply, now, k)
	local kind = FOLD[O.Kind(ply)] or 1
	local most = Smooth((k - 0.05) / 0.45) * kind
	local speed = ply:GetVelocity():Length2D()
	local still = 1 - Smooth((speed - 12) / 70)
	local nod = O.Nod(ply, now)
	-- walking they are only pitched forward; somebody holding their arm keeps them up
	return most * Lerp(still, 0.24, (0.5 + 0.5 * nod) * (O.Leader(ply) and 0.45 or 1))
end