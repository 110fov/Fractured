-- Pulling somebody up and thinking better of it (sh_help_up.lua): E again while they are on the way
-- up. The one above gets under them, hoists them onto the shoulders like a sack, lifts them over the
-- head and slams them down, forwards and off the ledge.
--
-- The thrown one is the same steered ragdoll as before; after the slam it is only a body in the air.

hg = hg or {}
hg.HelpUp = hg.HelpUp or {}
local HU = hg.HelpUp
local clamp, sin, pi = math.Clamp, math.sin, math.pi
local WUP = Vector(0, 0, 1)

HU.BETRAY = 6
local HOIST, CARRY, RAISE, SLAM = 0.8, 1.25, 1.62, 1.9 -- seconds, when each of them is over
HU.BetrayLen = SLAM

local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

-- when it can still be done: with their weight on the arms, before they stand
function HU.CanBetray(o)
	return (o.stage == 2 or o.stage == 3 or o.stage == HU.GRIP) and CurTime() - o.born > 0.7
end

-- the feet of the one above: how far from the edge, how fast, crouched
function HU.BetrayFeet(t)
	if t < CARRY then return 22, 45, t < 0.3 end
	-- a step into it
	return t < RAISE and 24 or 13, 90, false
end

if SERVER then
	local random = math.random
	local STEER = { gain = 14, top = 420, spin = 900, push = 12000 }
	local HARD = { gain = 20, top = 900, spin = 1400, push = 26000 }
	local GRUNT = { "vo/npc/male01/pain0%d.wav", "vo/npc/female01/pain0%d.wav" }
	local SAID = { "What are you doing?!", "No, no, no, PUT ME DOWN!", "Wait, WAIT!", "You were supposed to help me!" }

	function HU.Betray(ply, Go)
		local o = ply.hgHelp
		if not o or o.helper ~= ply or not HU.CanBetray(o) then return false end
		o.from, o.fix, o.root = nil, nil, nil
		o.betrayed = true
		if o.scrape and IsValid(o.rag) then o.scrape = nil o.rag:StopSound("physics/body/body_medium_scrape_smooth_loop1.wav") end
		Go(o, HU.BETRAY)
		ply:EmitSound("player/clothes_generic_foley_0" .. random(1, 5) .. ".wav", 66, 88)
		if IsValid(o.victim) and o.victim.Notify and not o.victim:IsBot() then o.victim:Notify(SAID[random(#SAID)], 3, "help_betray", 0) end
		return true
	end

	function HU.BetrayStep(o, now, dt)
		local BD, h, rag = hg.BodyDrive, o.helper, o.rag
		o.body = o.body or BD.Build(rag)
		local body = o.body
		if not body or not BD.Alive(body) then return "gone" end
		BD.Limp(body, now)
		-- (their weight against the one who throws them never knocks that one down)
		o.victim.hgLastHitBy, o.victim.hgLastHitAt = h, now
		local P, t, n = body.parts, now - o.at, o.n
		local inn = -n
		local left = WUP:Cross(inn)
		local right = -left
		local hp = h:GetPos()
		o.from = o.from or P.pelvis.phys:GetPos()

		-- how the trunk lies: over the shoulder with the head behind, sat up over the head, then
		-- round and onto the back
		local up1, raise, slam = Smooth(t / HOIST), Smooth((t - CARRY) / (RAISE - CARRY)), clamp((t - RAISE) / (SLAM - RAISE), 0, 1)
		local fall = slam * slam
		local lean = Lerp(up1, 28, 112) + Lerp(raise, 0, -86) - 132 * fall
		local hips = Lerp(up1, 18, 62) + Lerp(raise, 0, -52) - 118 * fall
		local rock = t < CARRY and 5 * sin((t - 0.3) * 6) * up1 or 0
		local up = BD.Turn(WUP, left, lean)
		local pup = BD.Turn(WUP, left, hips)
		up = BD.Turn(up, left:Cross(up), rock)
		local ang, k = {}, {}
		ang.spine, ang.pelvis = BD.SpineAng(up, left:Cross(up)), BD.PelvisAng(pup, left:Cross(pup))

		-- where the hips are: up in front of the chest, on the shoulders, over the head, down
		local at = hp + n * (17 - 10 * up1) + WUP * Lerp(up1, 26, 66) - right * (13 * up1)
		at = at - n * (5 * raise) + WUP * (17 * raise) + right * (13 * raise)
		if slam > 0 then
			local a = math.rad(150 * fall)
			at = hp + WUP * 48 + (WUP * math.cos(a) + n * math.sin(a)) * (32 + 10 * fall) - n * 2
		end
		local root = LerpVector(Smooth(t / 0.5), o.from, at)
		-- not through the edge on the way up
		local lip = o.lip
		if t < HOIST and root.z < lip.z + 6 and (root - lip):Dot(n) < 9 then root = root + n * (9 - (root - lip):Dot(n)) end
		BD.Place(body, root, ang)
		local pos = body.pos
		k.pelvis, k.spine, k.head = 0.85, 0.85, slam > 0 and 0.25 or 0.35
		local hup = BD.Turn(up, left, -22 + 40 * fall)
		ang.head = BD.HeadAng(hup, left:Cross(hup))

		-- arms and legs: they kick and hit about
		for i, side in ipairs({ "R", "L" }) do
			local s = side == "R" and 1 or -1
			local wild = Smooth((t - 0.35) / 0.4)
			local a = now * 11 + o.seed + i * pi
			local sh, hip = pos["up" .. side], pos["th" .. side]
			if sh then
				local want = sh + (up * (6 + 7 * sin(a)) - WUP * 8 + left:Cross(up) * 7) * (1 - slam) + right * (s * (7 + 5 * slam)) + up * (13 * slam)
				BD.Arm(body, ang, side, sh, want, right * s - up * 0.3, nil)
				local firm = 0.3 + 0.2 * wild
				k["up" .. side], k["fo" .. side], k["ha" .. side] = firm, firm, 0.2
			end
			if hip then
				local front = left:Cross(pup)
				local ankle = hip - pup * (body.leg * (0.86 - 0.14 * sin(a + 1) * wild)) + front * (body.leg * (0.12 + 0.24 * sin(a) * wild * (1 - slam))) + right * (s * 4)
				BD.Leg(body, ang, side, hip, ankle, front, left)
				k["th" .. side], k["ca" .. side], k["ft" .. side] = 0.55, 0.5, 0.2
			end
		end
		BD.Follow(body, root, ang, k, dt, t > CARRY and HARD or STEER)

		if t > 0.32 and not o.b1 then o.b1 = true h:EmitSound("physics/body/body_medium_impact_soft" .. random(1, 7) .. ".wav", 64, 92, 0.8) end
		if t > CARRY and not o.b2 then o.b2 = true h:EmitSound(string.format(GRUNT[ThatPlyIsFemale and ThatPlyIsFemale(h) and 2 or 1], random(1, 6)), 72, 92) end
		if t > RAISE and not o.b3 then o.b3 = true h:EmitSound("weapons/slam/throw.wav", 66, 82) end
		if t >= SLAM then
			-- off with them: down and forwards
			local v = o.victim
			for i = 0, rag:GetPhysicsObjectCount() - 1 do
				local p = rag:GetPhysicsObjectNum(i)
				if IsValid(p) then p:Wake() p:SetVelocity(n * 380 - WUP * 520 + p:GetVelocity() * 0.15) end
			end
			rag:SetPhysicsAttacker(h, 8)
			v.hgBetrayedBy, v.hgBetrayedAt = h, now
			h:ViewPunch(Angle(9, 0, 0))
			-- where they land: the wind is out of them
			local id = "hg_betrayed" .. rag:EntIndex()
			local fell = 0
			timer.Create(id, 0.03, 120, function()
				if not IsValid(v) or not IsValid(rag) or v.FakeRagdoll ~= rag or not v:Alive() then timer.Remove(id) return end
				local z = rag:GetPhysicsObject():GetVelocity().z
				fell = math.min(fell, z)
				if fell > -200 or z < fell * 0.4 then return end
				timer.Remove(id)
				rag:EmitSound("physics/body/body_medium_break" .. random(2, 4) .. ".wav", 74, 88)
				local org = v.organism
				if not org then return end
				org.painadd = (org.painadd or 0) + clamp(-fell / 22, 12, 45)
				org.o2 = org.o2 or {}
				if org.o2[1] then org.o2[1] = math.max(org.o2[1] - 6, 4) end
				if hg.LightStunPlayer then hg.LightStunPlayer(v, 2.5) end
			end)
			return "betrayed"
		end
	end

	-- whoever dies of it was killed by the one who threw them
	hook.Add("HomigradDamage", "hg_help_betray", function(victim, dmgInfo)
		local ply = IsValid(victim) and (victim:IsPlayer() and victim or hg.RagdollOwner and hg.RagdollOwner(victim))
		if not IsValid(ply) or not ply.hgBetrayedAt or CurTime() - ply.hgBetrayedAt > 8 then return end
		local by = ply.hgBetrayedBy
		local att = dmgInfo:GetAttacker()
		if IsValid(by) and (not IsValid(att) or not att:IsPlayer() or att == ply) then dmgInfo:SetAttacker(by) end
	end)
	return
end

---------------------------------------------------------------------------
-- client: the one who does it
---------------------------------------------------------------------------
-- lean, drop, twist, roll, across, nod, foot (hg.BodyDip, like HU.LiftBody)
function HU.BetrayBody(t)
	local down = sin(clamp(t / 0.55, 0, 1) * pi)
	local up1, raise, slam = Smooth(t / HOIST), Smooth((t - CARRY) / (RAISE - CARRY)), Smooth((t - RAISE) / (SLAM - RAISE + 0.04))
	local sway = sin((t - 0.6) * 6) * up1 * (1 - raise)
	local lean = Lerp(up1, 16, -7) + 24 * down - 13 * raise + 74 * slam
	local drop = 10 * down + 2.5 * raise * (1 - slam) + 9 * slam
	return lean, drop, 9 * sin(clamp(t / HOIST, 0, 1) * pi) + 4 * sway, 5 * sway, 3 * up1 * (1 - raise), -10 * raise * (1 - slam) + 16 * slam, -9 * slam
end

function HU.BetrayLook(t)
	if t < HOIST then return Lerp(Smooth(t / HOIST), 40, 2) end
	if t < RAISE then return Lerp(Smooth((t - CARRY) / (RAISE - CARRY)), 2, -24) end
	return Lerp(Smooth((t - RAISE) / 0.3), -24, 48)
end