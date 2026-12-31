-- A cyanide capsule for somebody who is out cold (weapon_traitor_poison_consumable.lua, LMB on them).
-- One movement from beginning to end: down on the knees beside the head, the left hand takes the chin and opens the
-- mouth, the right one comes over it with the capsule, tips it slowly until all of it is in, and goes away again
-- while the left one shuts the mouth. That is all of it, nothing is shaken, rubbed or thrown.
--   a few seconds   foam comes out of the mouth
--   then            a fit, foaming all through it
--   after the fit   dead, or out cold for good: bleeding inside until that is the end of it
--
-- It runs on the clock of sh_craft_hands.lua ("feed_kcn"). Getting down there is hg.BodyDip with
-- hgKneel (cl_item_hands.lua). The one it is done to: hg.Fed.Pose (called from fake/sh_render.lua)
-- and hg.Fed.Face (hg_pain_face_cl.lua).
--
-- hg.Fed.Person(ply)              who is in front of them, awake or not
-- hg.Fed.Target(ply)              the same, only if it can be done to them
-- hg.Fed.Begin(wep, who)          server: start doing it. true: taken care of
-- hg.Fed.Dose(ply, by, ending)    server: only what it does to them. ending: "die", "coma" or nil
-- hg_feed_test [me] [die|coma]    (admin) whoever you look at, or you

hg = hg or {}
hg.Fed = hg.Fed or {}
local F, C, I = hg.Fed, hg.Craft, hg.Inject
if not C or not I then return end

local IsValid, CurTime = IsValid, CurTime
local sin, cos, clamp, pi, max, min, abs = math.sin, math.cos, math.Clamp, math.pi, math.max, math.min, math.abs
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
-- (no jerk at either end: for the heavy things, the body going down and the head coming up)
local function Q(x) x = clamp(x, 0, 1) return x * x * x * (x * (6 * x - 15) + 10) end
local function Bump(t, a, l) return sin(clamp((t - a) / l, 0, 1) * pi) end

local CLASS = "weapon_traitor_poison_consumable"
local T = {
	down = 0.85,  -- on the knees
	hold = 0.95,  -- the left hand is on the chin
	open = 1.0,   -- the mouth is opened
	come = 0.8,   -- the right one sets out
	pop = 1.45,   -- the thumb has the lid off, on the way
	tip = 2.05,   -- it runs
	pour = 2.6,   -- enough of it is in: from here on it is done
	gag = 3.15,   -- the body does something about it on its own
	up = 3.2,     -- empty
	shut = 3.35,  -- the mouth is shut
	gulp = 3.85,  -- it goes down
	rest = 3.95,  -- the chin is let go of
	off = 4.05,   -- up again
	toss = 4.45,  -- the empty shell falls out of the hand
	len = 4.95,
}
local REACH, GAP = 84, 25 -- how far away it starts, how far from the head the knees are

local SC = C.Scenes.feed_kcn or {}
C.Scenes.feed_kcn = SC
SC.len, SC.always, SC.holds = T.len, true, { [CLASS] = true }
local CLOTH, LID = "player/clothes_generic_foley_0", "physics/plastic/plastic_box_impact_soft"
SC.sounds = { { 0.12, CLOTH .. "1.wav", 58, 92 }, { 0.55, CLOTH .. "4.wav", 56, 84 }, { T.open, CLOTH .. "5.wav", 46, 112 },
	{ T.pop, LID .. "2.wav", 50, 150 }, { T.tip + 0.1, LID .. "1.wav", 40, 172 }, { T.shut + 0.05, CLOTH .. "3.wav", 48, 108 }, { T.off + 0.2, CLOTH .. "2.wav", 54, 88 } }
SC.body = function() return 0, 0 end

-- how much of it there is: on the knees, the head tipped back, the mouth open
local function Knee(t) return Q(t / T.down) * (1 - Q((t - T.off) / (T.len - T.off))) end
local function Pull(t) return Q((t - T.hold + 0.1) / 0.8) * (1 - Q((t - T.shut) / 0.8)) end
local function Open(t) return Q((t - T.open) / 0.6) * (1 - Q((t - T.shut + 0.05) / 0.42)) end
-- the capsule on its way over the mouth, tipped over, and away
local function Tipped(t) return Q((t - T.come - 0.55) / 0.85) * (1 - Q((t - T.up) / 0.8)) end
-- something over the mouth that nothing gets past
local function Covered(ply)
	local arm = ply.GetNetVar and ply:GetNetVar("Armor")
	local face = istable(arm) and arm.face
	local what = face and hg.armor and hg.armor.face and hg.armor.face[face]
	return what and what.voice_change and true or false
end

local function Body(ply)
	local rag = hg.GetCurrentCharacter(ply)
	return IsValid(rag) and rag or ply
end

local function Out(ply)
	local org = ply.organism
	if SERVER then return org and org.otrub or false end
	return ply:GetNWBool("HG_FaceOut", false) or org and org.otrub or false
end
-- out cold and lying there: the only ones who let it be done to them
local function Limp(ply) return Out(ply) and Body(ply) ~= ply end

-- (a head on the floor is a small thing to aim at: whoever lies there out cold also counts when the
-- eyes go close past the head or the chest)
local function Beside(ply, tr)
	local from, best, near = ply:GetShootPos(), nil, 10
	local way = (tr.HitPos - from):GetNormalized()
	for _, v in player.Iterator() do
		if v ~= ply and v:Alive() and v:GetPos():DistToSqr(from) < 260 * 260 and Limp(v) then
			local body = Body(v)
			for _, name in ipairs({ "Head1", "Spine2" }) do
				local b = body:LookupBone("ValveBiped.Bip01_" .. name)
				local m = b and body:GetBoneMatrix(b)
				if m then
					local d = m:GetTranslation() - from
					local along = d:Dot(way)
					local off = (d - way * along):Length()
					if along > 0 and d:Length() < REACH and off < near then best, near = v, off end
				end
			end
		end
	end
	return best
end

function F.Person(ply)
	local tr = hg.eyeTrace(ply)
	if not tr then return end
	local ent = tr.Entity
	if not IsValid(ent) or not (ent:IsPlayer() or ent:IsRagdoll()) then return Beside(ply, tr) end
	local who = ent:IsPlayer() and ent or hg.RagdollOwner and hg.RagdollOwner(ent)
	if not IsValid(who) or not who:IsPlayer() or who == ply or not who:Alive() or who:InVehicle() then return end
	if tr.HitPos:Distance(ply:GetShootPos()) > REACH then return end
	return who
end
function F.Target(ply)
	local who = F.Person(ply)
	return who and Limp(who) and who or nil
end

-- down there, and not going anywhere, while it lasts
local function Feeds(ply)
	local at = ply:GetNWFloat("hgFeedAt", 0)
	return at > 0 and CurTime() - at
end
hook.Add("SetupMove", "hg_poison_feed", function(ply, mv)
	if not Feeds(ply) then return end
	mv:SetMaxClientSpeed(1) mv:SetMaxSpeed(1)
	mv:SetButtons(bit.band(mv:GetButtons(), bit.bnot(IN_JUMP)))
end)
hook.Add("StartCommand", "hg_poison_feed", function(ply, cmd)
	local t = Feeds(ply)
	if t and t < T.off + 0.25 then cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_DUCK)) end
end)

---------------------------------------------------------------------------
-- server
---------------------------------------------------------------------------
if SERVER then
	local rand, random = math.Rand, math.random
	local feeding = {} -- [who does it] = { who = whom, wep = , given = }

	local function Female(ply) return ThatPlyIsFemale and ThatPlyIsFemale(ply) end
	-- where the head is, where the face looks, where the crown is
	local function Head(ent)
		local b = ent:LookupBone("ValveBiped.Bip01_Head1")
		local m = b and ent:GetBoneMatrix(b)
		if not m then return end
		local a = m:GetAngles()
		return m:GetTranslation(), a:Right(), a:Forward()
	end
	local function Free(ply, pos)
		return not util.TraceHull({ start = ply:GetPos(), endpos = pos, mins = ply:OBBMins(), maxs = ply:OBBMaxs(), filter = function(e) return not e:IsPlayer() and not e:IsRagdoll() end, mask = MASK_PLAYERSOLID }).Hit
	end
	local function Say(ply, text)
		if (ply.hgFedTold or 0) > CurTime() then return end
		ply.hgFedTold = CurTime() + 1.6
		ply:Notify(text, 2.5)
	end

	-- it is over, one way or the other. Once it is in them there is nothing left in the capsule
	local function Over(ply)
		local f = feeding[ply]
		feeding[ply] = nil
		if IsValid(ply) then ply:SetNWFloat("hgFeedAt", 0) end
		if not f then return end
		if IsValid(f.who) then f.who:SetNWFloat("hgFedAt", 0) end
		if not f.given or not IsValid(f.wep) then return end
		f.wep:Remove()
		if IsValid(ply) and ply:Alive() and ply:HasWeapon("weapon_hands_sh") then ply:SelectWeapon("weapon_hands_sh") end
	end

	-- Where to kneel, as an angle from the crown: at the side of the head with the crown to the left
	-- (the left hand has the hair), or else behind the head
	local function Around(ply, at, crown)
		local d = ply:GetPos() - at
		d.z, crown = 0, Vector(crown.x, crown.y, 0)
		local yaw = d:LengthSqr() > 1 and d:Angle().y or ply:EyeAngles().y + 180
		if crown:Length() < 0.35 then return yaw, yaw, d:Length() end
		local mid = crown:Angle().y
		local a = math.AngleDifference(yaw, mid)
		local left = crown:Dot(Angle(0, yaw + 180, 0):Right()) < 0
		local far = left and clamp(abs(a), 50, 100) or clamp(abs(a), 8, 45)
		return yaw, mid + (a < 0 and -far or far), d:Length()
	end

	function F.Begin(wep, who)
		local ply = wep:GetOwner()
		if not IsValid(ply) or not ply:IsPlayer() or not IsValid(who) or who == ply then return false end
		if ply.hgCraft or feeding[ply] or (wep.hgPourNext or 0) > CurTime() or (wep.hgFeedNext or 0) > CurTime() then return true end
		if not Limp(who) then Say(ply, "They have to be unconscious for that.") return true end
		if who:GetNWFloat("hgFedAt", 0) > 0 or who:GetNWFloat("hgTFAt", 0) > 0 or not ply:OnGround() or not C.Fit(ply, wep) then return true end
		local org, body = who.organism, Body(who)
		if not org or org.headamputated or body.noHead or body.headexploded then return true end
		if Covered(who) then Say(ply, "There's a mask over their mouth.") return true end
		local at, front, crown = Head(body)
		if not at then return true end
		local d = at - ply:GetPos()
		if abs(d.z) > 34 then Say(ply, "I can't reach their head from here.") return true end
		d.z = 0
		if d:Length() > 58 then Say(ply, "I have to get closer to their head.") return true end
		if front.z < -0.45 then Say(ply, "They're lying on their face. I have to turn them over first.") return true end

		local now = CurTime()
		ply:SetNWEntity("hgFeed", who)
		who:SetNWEntity("hgFedBy", ply)
		local f = { who = who, wep = wep }
		feeding[ply] = f
		if not C.Start(ply, "feed_kcn", Over, Over, wep) then feeding[ply] = nil return true end
		local c = ply.hgCraft
		c.f, c.target, c.body, c.head = f, who, body, at
		c.yaw, c.to, c.far = Around(ply, at, crown)
		ply:SetNWFloat("hgFeedAt", now)
		who:SetNWFloat("hgFedAt", now)
		wep.hgFeedNext = now + T.len + 0.4
		return true
	end

	SC.think = function(ply, c, t)
		local v, wep = c.target, c.wep
		if not IsValid(v) then
			-- (the very first tick of it: Begin has not said yet who it is)
			if t > 0.2 then C.Stop(ply) end
			return
		end
		if not v:Alive() or v:InVehicle() or Body(v) ~= c.body or not Out(v) or not IsValid(wep) then C.Stop(ply) return end
		local at = Head(c.body)
		-- (dragged off by somebody)
		if not at or at:DistToSqr(c.head) > 26 * 26 then C.Stop(ply) return end

		-- round to the side of the head, on the way down
		if t < T.down + 0.1 then
			local k = Q(t / T.down)
			local yaw = c.yaw + math.AngleDifference(c.to, c.yaw) * k
			local to = c.head + Angle(0, yaw, 0):Forward() * Lerp(k, c.far, GAP)
			to.z = ply:GetPos().z
			if to:DistToSqr(ply:GetPos()) > 0.1 and Free(ply, to) then ply:SetPos(to) end
			if ply:IsBot() then ply:SetEyeAngles(Angle(50 * k, yaw + 180, 0)) end
		end
		ply:SetLocalVelocity(Vector(0, 0, min(ply:GetVelocity().z, 0)))

		if not c.given and t >= T.pour then
			c.given, c.f.given = true, true
			wep:SetUsesLeft(0)
			F.Dose(v, ply)
			if hg.PoisonDone then hg.PoisonDone(ply, c.body, "Fed cyanide") end
		end
		if not c.gagged and t >= T.gag then
			c.gagged = true
			c.body:EmitSound("zcitysnd/real_sonar/" .. (Female(v) and "female" or "male") .. "_cough" .. random(4) .. ".mp3", 58, random(82, 88), 0.4)
		end
		if not c.gulped and t >= T.gulp then
			c.gulped = true
			c.body:EmitSound("snd_jack_hmcd_pillsuse.wav", 58, 94, 0.8)
		end
	end

	-- (whoever leaves in the middle of it)
	hook.Add("PlayerDisconnected", "hg_poison_feed", function(ply)
		if feeding[ply] then Over(ply) end
	end)
	hook.Add("PlayerSpawn", "hg_poison_feed", function(ply)
		if OverrideSpawn then return end
		ply:SetNWFloat("hgFedAt", 0) ply:SetNWFloat("hgFeedAt", 0)
	end)

	-----------------------------------------------------------------------
	-- what it does
	-----------------------------------------------------------------------
	local FOAM, DOWN = 2.9, 6 -- seconds until there is foam, and until the fit
	local BLEED, DRY = 30, 75 -- how badly they bleed inside, and how long until there is too little left

	-- it counts as theirs, whatever it is that ends it
	local function Credit(ply, by)
		if not zb or not istable(zb.HarmDone) or not IsValid(by) or by == ply then return end
		local harm = zb.HarmDone[ply] or {}
		zb.HarmDone[ply] = harm
		local most = 0
		for p, amt in pairs(harm) do if p ~= by and isnumber(amt) and amt > most then most = amt end end
		harm[by] = max(harm[by] or 0, most + 1, zb.MaximumHarm or 10)
	end

	function F.Dose(ply, by, ending)
		local org = IsValid(ply) and ply:IsPlayer() and ply:Alive() and ply.organism
		if not org or org.godmode or hg.IsChemist and hg.IsChemist(ply) then return false end
		if org.hgFedKCN then return true end
		org.hgFedKCN = { at = CurTime(), by = by, ending = ending or random(2) == 1 and "die" or "coma" }
		return true
	end

	hook.Add("Org Clear", "hg_poison_feed", function(org) org.hgFedKCN = nil end)

	hook.Add("Org Think", "hg_poison_feed", function(ply, org)
		local k = org.hgFedKCN
		if not k or not ply:IsPlayer() or not ply:Alive() then return end
		if org.godmode or hg.IsChemist and hg.IsChemist(ply) then org.hgFedKCN = nil return end
		local now = CurTime()
		local t = now - k.at
		-- whatever is done for them, they do not wake up from this
		org.unconUntil = max(org.unconUntil or 0, now + 5)

		-- the fit is over: it goes on bleeding inside
		if k.coma then
			local u = now - k.coma
			org.internalBleed = max(org.internalBleed or 0, BLEED)
			org.internalBleedHeal = 0
			org.blood = min(org.blood, Lerp(clamp(u / DRY, 0, 1), k.blood, 2300))
			if u > (k.foam or 0) then
				k.foam = u + 12
				if hg.Foam then hg.Foam.Start(ply, 10, 0.55, 0.7) end
			end
			-- (kept going by somebody all that time: it still ends)
			if u > DRY + 60 then
				org.hgFedKCN = nil
				Credit(ply, k.by)
				ply:Kill()
			end
			return
		end

		if t < DOWN then
			if t > FOAM and not k.foamed then
				k.foamed = true
				if hg.Foam then hg.Foam.Start(ply, 8, 1, 0.2) end
			end
			return
		end

		if not k.fit then
			local long = rand(12, 16)
			k.fit = now + long
			Body(ply):EmitSound("vo/npc/" .. (Female(ply) and "female" or "male") .. "01/moan0" .. random(5) .. ".wav", 62, random(84, 92), 0.7)
			if not IsValid(ply.FakeRagdoll) and not ply:InVehicle() then hg.Fake(ply) end
			if hg.StartSeizure then hg.StartSeizure(ply, long, "general") end
			-- (thicker, and there is blood in it by now)
			if hg.Foam then hg.Foam.Start(ply, long + 4, 1, 0.4) end
			return
		end
		org.internalBleed = max(org.internalBleed or 0, 6)
		if now < k.fit then return end

		Credit(ply, k.by)
		if k.ending == "die" then
			org.hgFedKCN = nil
			ply:Kill()
			return
		end
		k.coma, k.blood = now, org.blood
		if org.seizureActive and hg.StopSeizure then hg.StopSeizure(org) end
	end)

	concommand.Add("hg_feed_test", function(ply, _, args)
		if not IsValid(ply) or not ply:IsAdmin() then return end
		local who, ending = F.Person(ply), nil
		for _, a in ipairs(args) do
			if a == "me" then who = ply elseif a == "die" or a == "coma" then ending = a end
		end
		if not IsValid(who) then ply:ChatPrint("Look at somebody close by, or say: hg_feed_test me") return end
		ply:ChatPrint(F.Dose(who, ply, ending) and "Cyanide: " .. who:Nick() or who:Nick() .. " is immune.")
	end)
	return
end

---------------------------------------------------------------------------
-- client: the one who does it
---------------------------------------------------------------------------
local X = I.Hands
local Right, Left, Pose, Mix, Dir, Lit, Rod = X.Right, X.Left, X.Pose, X.Mix, X.Dir, X.Lit, X.Rod
local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)

local function Bone(ent, name)
	local b = IsValid(ent) and ent:LookupBone(B .. name)
	local m = b and ent:GetBoneMatrix(b)
	if m then return m:GetTranslation(), m:GetAngles() end
end

-- the head as it is drawn: where it is, where the face looks, the crown
local function HeadOf(body)
	local id = body:LookupBone(B .. "Head1")
	local m = id and (hg.DrawnHead and hg.DrawnHead(body, id) or body:GetBoneMatrix(id))
	if not m then return end
	local a = m:GetAngles()
	return m:GetTranslation(), a:Right(), a:Forward()
end

-- the chest where the bent back has it (the hands reach from there, and not from where they stood)
local function Bent(ply, fr)
	local by = ply.hgBentBy
	if not by or CurTime() - by.at > 0.2 then return fr end
	return { mid = fr.mid + (by.R + by.L) * 0.5, fwd = fr.fwd, right = fr.right, up = fr.up, R = fr.R + by.R, L = fr.L + by.L }
end
local function At(fr, x, y, z) return fr.mid + Dir(fr, x, y, z) end

-- fingers for a palm that lies on something: on from the arm, `way` as far as it asks for that
local function Along(from, palm, n, way, k)
	local f = (palm - from):GetNormalized() * (1 - k) + way * k
	f = f - n * f:Dot(n)
	if f:LengthSqr() < 0.01 then f = way - n * way:Dot(n) end
	return f:GetNormalized()
end

-- held in the fist with the opening past the thumb; b: where the opening looks, o: where it is
local LONG = 2.9
local function Held(o, b, f)
	b = b:GetNormalized()
	return Pose(o - b * LONG, -b, f)
end

SC.hands = function(ply, wpn, c, t, fr, H)
	local v = ply:GetNWEntity("hgFeed")
	if not IsValid(v) or not v:IsPlayer() then return end
	local hp, front, up = HeadOf(Body(v))
	if not hp then return end
	c.n, c.wpn, c.class = FrameNumber(), wpn, wpn:GetClass()
	local knee = Knee(t)
	c.knee, wpn.hgKneel = knee, knee
	fr = Bent(ply, fr)
	local w = E(t / 0.3) * (1 - E((t - T.len + 0.42) / 0.4))
	c.w = w
	local mouth = hp + front * 5 + up * 0.7
	c.mouth, c.front, c.up = mouth, front, up
	-- (towards the one who does it, over the ground)
	local near = Vector(fr.mid.x - mouth.x, fr.mid.y - mouth.y, 0):GetNormalized()

	-- THE LEFT ONE. The chin lies in it: down with it, and up again when it is over. It never lets go in between
	local open = Open(t)
	local ln = (up * 0.85 - front * 0.4):GetNormalized()
	local lp = hp + front * 4.2 - up * (2.3 + 1.2 * open)
	local lf = Along(fr.L, lp, ln, -near, 0.35)
	-- it comes from the thigh and goes back there
	local on = Q((t - 0.1) / (T.hold - 0.1)) * (1 - Q((t - T.rest) / 0.75))
	lp = LerpVector(on, At(fr, 10, -7, -15), lp) + UP * (1.8 * sin(on * pi))
	ln = LerpVector(on, Dir(fr, 0.1, 0.35, -0.9), ln):GetNormalized()
	lf = LerpVector(on, Dir(fr, 0.9, 0.2, -0.2), lf):GetNormalized()
	Left(ply, wpn, fr, H, lp, lf, ln, w, Lerp(on, 0.22, 0.46))

	-- THE RIGHT ONE. In one curve from the side over the mouth, turning as it comes, and the same way back
	c.shake = 0
	local breath = 0.12 * sin(t * 2.1)
	local rest = Held(At(fr, 13, 6.5, -11 + breath), Dir(fr, 0.25, -0.2, 0.95), Dir(fr, 0.85, -0.5, 0))
	local over = Held(mouth + UP * (5.4 + breath) + near * 1.8 + fr.right * 1.2, UP * 0.9 + near * 0.25 - fr.right * 0.3, Along(fr.R, mouth, UP, -near - fr.right * 0.3, 0.5))
	-- (a little further over all the time it runs)
	local more = E((t - T.tip) / (T.up - T.tip))
	local pour = Held(mouth + front * 0.5 + UP * (2.5 + breath * 0.5) + near * 0.5 + fr.right * 0.2, UP * Lerp(more, -0.55, -0.9) + fr.right * -0.52 - near * 0.2, Along(fr.R, mouth, UP, -near, 0.55) + UP * 0.25)
	local tipped = Tipped(t)
	local pose = Mix(Q((t - T.come) / 1.05) * (1 - Q((t - T.up - 0.1) / 0.95)), rest, over)
	pose = Mix(tipped, pose, pour)
	C.Watch(c, fr, pose.g, lp)
	local gone = E((t - T.toss) / 0.2)
	Right(ply, wpn, fr, H, pose, w, 0.82 - 0.5 * gone, nil, nil, 0.55 * tipped)
	c.lid = E((t - T.pop) / 0.22)
	c.gone = gone

	-- the fine dust of it round the mouth
	C.Fx(c, t, T.tip + 0.15, "dust", mouth + UP * 0.8, front)
	C.Fx(c, t, T.gag + 0.02, "breath", mouth, front)
end

local shells = {} -- the empty ones, for a while

SC.after = function(ply, c, t, H)
	local pos, ang = Bone(ply, "R_Hand")
	if not pos then return end
	c.grip, c.b, c.f, c.r = pos + ang:Forward() * 3.5 + ang:Right() * 1.25, -ang:Up(), ang:Forward(), ang:Right()
	-- (the thumb on the lid, then along the side)
	if H and t < T.toss then H.ThumbTo(ply, "R", c.grip + c.r * 0.6 - c.f * 0.6 + c.b * Lerp(c.lid or 0, 2.5, 1.4), 0.9 * (c.w or 0), 1) end
	if t >= T.toss and not c.thrown then
		c.thrown = true
		if IsValid(c.wpn) then c.wpn.hgSpent = true end
		local side = Angle(0, ply:EyeAngles().y, 0)
		shells[#shells + 1] = { p = Vector(c.grip), v = side:Right() * 10 + side:Forward() * 6, b = Vector(c.b), spin = side:Forward(), at = CurTime(), tick = CurTime() }
	end
end

-- The whole body goes with it: down on the knees, over them for as long as it runs, and up again
SC.whole = function(t, c)
	local x = {}
	local k, open, tipped = c.knee or 0, Open(t), Tipped(t)
	local breath = sin(t * 2.1)
	x.lean = 38 * k + 3 * open + 6 * tipped + 0.5 * breath
	x.drop = 6.5 * k + 0.8 * tipped
	x.twist = -4 * open + 9 * tipped + 0.4 * breath
	x.roll = 1.5 * open + 3 * tipped
	x.shift = 0.8 * tipped
	x.nod = 2 * open + 4 * tipped
	x.look = -6 * tipped
	x.step = 6 * k
	return x
end
local mien = {}
SC.face = function(t, c)
	local w = c.w or 0
	for n in pairs(mien) do mien[n] = nil end
	mien.grimace = 0.3 * Open(t) * w
	mien.probe = 0.6 * Tipped(t) * w
	mien.squint = 0.3 * w
	return mien, 0, 0.12 * w
end

-- is the capsule drawn by this now, and not by the weapon itself?
function F.Draws(ply)
	local c = ply.hgCraft
	return c ~= nil and c.name == "feed_kcn" and (c.w or 0) > 0 and c.grip ~= nil
end
-- on their knees for it? (the weapon tells hg.BodyDip)
function F.Kneels(ply)
	local c = IsValid(ply) and ply.hgCraft
	return c and c.name == "feed_kcn" and (c.knee or 0) > 0 and CurTime() - c.at < T.len or false
end

local function Shell(g, b, r, f, lid)
	local mouthOf = g + b * LONG
	-- the shell, its rim, the dark inside of it
	Rod(g + b * 0.1, g + b * (LONG - 0.12), 0.42, 0.42, 196, 192, 186)
	Rod(g + b * (LONG - 0.2), mouthOf, 0.46, 0.46, 150, 146, 142)
	Rod(mouthOf - b * 0.02, mouthOf + b * 0.01, 0.36, 0.36, 34, 32, 30)
	-- the lid: flicked over to the side, it hangs on there
	local out = (r * -0.75 + f * 0.25):GetNormalized()
	local up = (b * (1 - lid) + out * lid):GetNormalized()
	local foot = mouthOf + out * (0.5 * lid) - b * (0.1 * lid)
	Rod(foot, foot + up * 0.95, 0.47, 0.4, 128, 34, 30)
	return mouthOf
end

local GRAINS, LEFT = 34, 16
SC.draw = function(ply, c, t)
	if not c.grip then return end
	local mouthOf = not c.thrown and Shell(c.grip, c.b, c.r, c.f, c.lid or 0)
	if not c.mouth then return end
	local front, up = c.front, c.up
	local side = front:Cross(up)

	-- what is in there already: on the tongue until the jaw is shut, a little of it stays on the lips
	local much = E((t - T.tip - 0.1) / 1.2)
	if much > 0 then
		local lit = Lit(c.mouth, 236, 234, 228)
		render.SetColorMaterial()
		local shut = E((t - T.shut - 0.05) / 0.2)
		for i = 1, LEFT do
			local lip = i % 4 == 0
			if i / LEFT <= much and (lip or shut < 0.6) and t < T.len - 0.3 then
				local a, d = sin(i * 12.9898), sin(i * 7.233 + 1)
				local p = lip and c.mouth + side * (a * 0.95) + up * (d > 0 and 0.55 or -0.75 + 0.5 * shut) + front * 0.05
					or c.mouth - front * (0.9 + 0.35 * abs(d)) + side * (a * 0.6) - up * (0.35 + 0.3 * d)
				render.DrawSphere(p, 0.06 + 0.035 * abs(a), 5, 5, lit)
			end
		end
	end

	-- the powder: out of it in a thin even line, down, and in between the teeth
	local run = mouthOf and E((t - T.tip) / 0.25) * (1 - E((t - T.up + 0.35) / 0.4)) * 0.85 or 0
	if run <= 0 then return end
	local to = c.mouth - front * 0.8
	local lit = Lit(mouthOf, 238, 236, 230)
	render.SetColorMaterial()
	for i = 1, GRAINS do
		local seed = i * 12.9898
		local ph = (t * 3.6 + i / GRAINS + 0.13 * sin(seed)) % 1
		if (i * 0.618) % 1 < run then
			local a, d = sin(seed) * 0.32, sin(seed * 1.7 + 2) * 0.32
			-- (it falls: slow out of the opening, fast at the lips)
			local p = LerpVector(ph * ph * 0.6 + ph * 0.4, mouthOf, to) + Vector(a, d, 0) * (0.5 + 0.6 * sin(ph * pi))
			render.DrawSphere(p, 0.045 + 0.04 * (0.5 + 0.5 * sin(seed * 3.1)), 5, 5, lit)
		end
	end
end

-- the empty shell: through the air, onto the floor, and there it stays for a while
hook.Add("PostDrawOpaqueRenderables", "hg_poison_feed", function(depth, sky)
	if depth or sky or not shells[1] then return end
	local now = CurTime()
	for i = #shells, 1, -1 do
		local s = shells[i]
		local dt = clamp(now - s.tick, 0, 0.05)
		s.tick = now
		if now - s.at > 40 or now < s.at then table.remove(shells, i)
		else
			if not s.still and dt > 0 then
				s.v.z = s.v.z - 600 * dt
				local to = s.p + s.v * dt
				local tr = util.TraceLine({ start = s.p, endpos = to - UP * 0.4, mask = MASK_SOLID_BRUSHONLY })
				local a = s.b:Angle()
				a:RotateAroundAxis(s.spin, 700 * dt)
				s.b = a:Forward()
				if tr.Hit then
					s.n = (s.n or 0) + 1
					s.p = tr.HitPos + tr.HitNormal * 0.45
					local into = s.v:Dot(tr.HitNormal)
					s.v = (s.v - tr.HitNormal * (1.35 * into)) * 0.5
					if s.n > 2 and tr.HitNormal.z > 0.6 then
						s.still = true
						s.b = (s.b - tr.HitNormal * s.b:Dot(tr.HitNormal)):GetNormalized()
						if s.b:LengthSqr() < 0.5 then s.b = s.spin end
					end
				else s.p = to end
			end
			if EyePos():DistToSqr(s.p) < 900 * 900 then
				local a = s.b:Angle()
				Shell(s.p - s.b * (LONG * 0.5), s.b, a:Right(), a:Up(), 1)
			end
		end
	end
end)

-- Your own eyes go to the face, and stay with it as far as you let them
hook.Add("CreateMove", "hg_poison_feed", function(cmd)
	local ply = LocalPlayer()
	local c = IsValid(ply) and ply.hgCraft
	if not c or c.name ~= "feed_kcn" or not c.mouth then return end
	local t = CurTime() - c.at
	if t > T.rest or t < 0 then return end
	-- (from the feet and not from the eyes: those hang right over the face, and every little turn of the back would send
	-- the look to the other side and the arms with it)
	local d = c.mouth - ply:GetPos()
	local far = math.sqrt(d.x * d.x + d.y * d.y)
	local want = Angle(clamp(math.deg(math.atan2(Lerp(Knee(t), 62, 40) - d.z, max(far * 0.8, 1))), 15, 62), far > 4 and math.deg(math.atan2(d.y, d.x)) or cmd:GetViewAngles().y, 0)
	local a = cmd:GetViewAngles()
	local dp, dy = want.p - a.p, math.AngleDifference(want.y, a.y)
	-- (straight there at first, then only what is too far off)
	local free = 16 * E((t - 0.6) / 0.4)
	local function Past(x) return x > free and x - free or x < -free and x + free or 0 end
	local k = 1 - math.exp(-FrameTime() * 5.5 * E(t / 0.45))
	a.p, a.y, a.r = a.p + Past(dp) * k, a.y + Past(dy) * k, 0
	cmd:SetViewAngles(a)
end)

---------------------------------------------------------------------------
-- client: the one it is done to
---------------------------------------------------------------------------
-- comes on with the grab, fades when it is over
local function State(ply)
	local at = ply:GetNWFloat("hgFedAt", 0)
	local st = ply.hgFedSt
	if at <= 0 and not st then return end
	local now = CurTime()
	if not st or at > 0 and st.at ~= at then st = { at = at, w = 0, tick = now } ply.hgFedSt = st end
	if st.n ~= FrameNumber() then
		st.n = FrameNumber()
		st.w = math.Approach(st.w, at > 0 and 1 or 0, clamp(now - st.tick, 0, 0.1) / (at > 0 and 0.2 or 0.35))
		st.tick = now
	end
	if at <= 0 and st.w <= 0 or now - st.at > T.len + 3 then ply.hgFedSt = nil return end
	return st, now - st.at, E(st.w)
end

local ZERO = Vector(0, 0, 0)
-- Called for the body as it is drawn, after everything else has posed it (fake/sh_render.lua).
-- Everything hangs on the hand under the chin: the face comes round to the sky and the head goes back a little. The arms
-- stay lying where they are
function F.Pose(ent, ply)
	local st, t, w = State(ply)
	if not st or w <= 0 or ent == ply then return end
	local P, K = hg.PoseTools, hg.LimpKit
	if not P or not K then return end
	local head, neck = P.PosOf(ent, B .. "Head1"), P.PosOf(ent, B .. "Neck1")
	local hip = P.PosOf(ent, B .. "Pelvis")
	if not head or not neck or not hip then return end
	local pull, open = Pull(t) * w, Open(t) * w
	local grab = Q((t - T.hold + 0.1) / 0.8) * (1 - Q((t - T.rest) / 0.8)) * w
	-- the chest heaves once when the powder gets into the throat, and it goes down
	local gag = Bump(t, T.gag, 0.45) * w
	local gulp = Bump(t, T.gulp - 0.1, 0.45) * w
	-- the arms, before the shoulders go anywhere
	local arms = {}
	for _, n in ipairs({ "L", "R" }) do
		local sh, el = P.PosOf(ent, B .. n .. "_UpperArm"), P.PosOf(ent, B .. n .. "_Forearm")
		local at, ang = Bone(ent, n .. "_Hand")
		if sh and el and at then arms[#arms + 1] = { n, at, ang, el - (sh + at) * 0.5 } end
	end

	-- the shoulders come up off the floor (less of it for somebody who sits against a wall)
	local along = (neck - hip):GetNormalized()
	local over = along:Cross(UP)
	local flat = over:Length()
	if flat > 0.2 then
		over:Mul(1 / flat)
		local up = (4 * pull + 4 * gag) * flat
		for _, o in ipairs({ { "Spine1", 0.45 }, { "Spine2", 0.55 } }) do
			local at = P.PosOf(ent, B .. o[1])
			if at then P.TurnBone(ent, B .. o[1], at, over, up * o[2], 0, ZERO) end
		end
		for _, a in ipairs(arms) do
			local bend = a[4]
			if bend:LengthSqr() < 0.25 then bend = UP end
			K.PutArm(ent, a[1], a[2], a[3], bend, 1)
		end
	end

	-- the face round to the sky, then back with the head
	for _, o in ipairs({ { "Neck1", 0.45, 13 }, { "Head1", 0.55, 21 } }) do
		local _, ha = Bone(ent, "Head1")
		local at = P.PosOf(ent, B .. o[1])
		if not ha or not at then return end
		local front, up = ha:Right(), ha:Forward()
		local sky = UP - up * UP:Dot(up)
		local round = 0
		if sky:Length() > 0.3 then
			if not st.round then st.round = clamp(math.deg(math.atan2(front:Cross(sky):Dot(up), front:Dot(sky))), -58, 58) end
			round = st.round * o[2] * grab
		end
		local back = o[3] * 0.8 * pull - 1.5 * open - 3 * gag - 3 * gulp
		P.TurnBone(ent, B .. o[1], at, front:Cross(up), back, 0, ZERO, false, up, -round)
	end
end

-- shapes, how far the mouth is open, how far the eyes are shut (hg_pain_face_cl.lua: out cold, only the jaw counts)
local look = {}
function F.Face(ply)
	if not ply.hgFedSt and ply:GetNWFloat("hgFedAt", 0) <= 0 then return end
	local st, t, w = State(ply)
	if not st then return end
	return look, (0.95 * Open(t) + 0.08 * Bump(t, T.gulp - 0.1, 0.45)) * w, 1
end
hook.Remove("PostHGCalcView", "hg_poison_feed")
hook.Remove("PostPostHGCalcView", "hg_poison_feed")
