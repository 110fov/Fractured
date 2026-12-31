-- A cyanide capsule for somebody who is out cold (weapon_traitor_poison_consumable.lua, LMB on them).
-- Down on the knees beside the head. The left hand takes them by the hair, lifts them a little and
-- pulls the head back, the right one pushes the jaw open, flicks the lid off and shakes all of it
-- in. The jaw is pushed shut, the throat stroked until it goes down, and the empty shell is thrown away.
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
	down = 0.7,   -- on the knees
	grab = 0.72,  -- the hand is in the hair
	lift = 0.85,  -- the head comes up and back
	jaw = 1.5,    -- the right hand is on the chin and pushes it open
	pop = 2.12,   -- the lid is off
	tip = 2.6,    -- it is tipped over
	pour = 3.1,   -- enough of it is in: from here on it is done
	gag = 3.7,    -- the body does something about it on its own
	up = 4.1,     -- empty
	shut = 4.35,  -- the jaw is pushed shut
	rub = 4.7,    -- down the throat, twice
	gulp = 5.45,  -- it goes down
	rest = 5.7,   -- the head is let down again
	toss = 6.0,   -- the shell is thrown away
	off = 6.1,    -- up again
	len = 6.85,
}
local REACH, GAP = 84, 25 -- how far away it starts, how far from the head the knees are

local SC = C.Scenes.feed_kcn or {}
C.Scenes.feed_kcn = SC
SC.len, SC.always, SC.holds = T.len, true, { [CLASS] = true }
local CLOTH, LID = "player/clothes_generic_foley_0", "physics/plastic/plastic_box_impact_soft"
SC.sounds = { { 0.12, CLOTH .. "1.wav", 58, 92 }, { 0.5, CLOTH .. "4.wav", 56, 84 }, { T.lift, CLOTH .. "2.wav", 56, 98 }, { T.jaw + 0.1, CLOTH .. "5.wav", 48, 118 },
	{ T.pop, LID .. "2.wav", 50, 150 }, { T.tip + 0.12, LID .. "1.wav", 44, 172 }, { T.tip + 0.62, LID .. "3.wav", 44, 164 }, { T.tip + 1.12, LID .. "1.wav", 46, 156 },
	{ T.shut + 0.05, CLOTH .. "3.wav", 50, 112 }, { T.rub + 0.05, CLOTH .. "5.wav", 44, 128 }, { T.rest + 0.12, CLOTH .. "2.wav", 52, 88 }, { T.toss + 0.38, LID .. "4.wav", 52, 142 } }
SC.body = function() return 0, 0 end

-- how much of it there is: on the knees, the head held up, pulled back, the mouth open
local function Knee(t) return Q(t / T.down) * (1 - Q((t - T.off) / (T.len - T.off))) end
local function Lift(t) return Q((t - T.lift) / 0.75) * (1 - Q((t - T.rest) / 0.42)) end
local function Pull(t) return Q((t - T.lift - 0.12) / 0.7) * (1 - 0.45 * E((t - T.shut) / 0.4)) * (1 - Q((t - T.rest) / 0.42)) end
local function Open(t) return (0.22 * E((t - T.lift - 0.35) / 0.4) + 0.78 * E((t - T.jaw - 0.1) / 0.36)) * (1 - E((t - T.shut - 0.05) / 0.2)) end
-- two strokes down the throat: 0 at the chin, 1 at the collar
local function Stroke(t)
	local x = (t - T.rub) / 0.46
	if x <= 0 or x >= 2 then return 0 end
	x = x % 1
	return x < 0.68 and E(x / 0.68) or 1 - E((x - 0.68) / 0.32)
end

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

	-- THE LEFT ONE. Into the hair above the forehead, and it has the weight of the head from then on
	local strain = Lift(t) * (0.1 * sin(t * 21) + 0.07 * sin(t * 33))
	local ln = (-up * 0.72 - front * 0.62):GetNormalized()
	local lp = hp + up * 6.5 + front * 3.5 - ln * (1.6 * (1 - E((t - T.grab + 0.18) / 0.2)))
	local lf = Along(fr.L, lp, ln, up * 0.5 - front * 0.8, 0.45)
	-- under the chin, and the jaw is pushed shut
	local chin, push = E((t - T.shut + 0.2) / 0.28), E((t - T.shut) / 0.16) * (1 - E((t - T.rub + 0.05) / 0.12))
	local n2 = (up * 0.85 - front * 0.4):GetNormalized()
	local p2 = hp + front * 4.1 - up * (3.3 - 1.1 * push)
	-- down the throat with the fingertips, twice
	local rub = E((t - T.rub + 0.08) / 0.16)
	local n3 = (-front * 0.95 + up * 0.1):GetNormalized()
	p2 = LerpVector(rub, p2, hp + front * 3.6 - up * (1.3 + 2.7 * Stroke(t)))
	n2 = LerpVector(rub, n2, n3):GetNormalized()
	if chin > 0 then
		-- (over the face in a little arc, not through it)
		lp = LerpVector(chin, lp, p2) + front * (3.2 * sin(chin * pi))
		ln = LerpVector(chin, ln, n2):GetNormalized()
		lf = LerpVector(chin, lf, Along(fr.L, p2, n2, -near, 0.35)):GetNormalized()
	end
	-- it comes from the thigh and goes back there
	local on = Q(t / T.grab) * (1 - Q((t - T.rest - 0.3) / 0.45))
	local idle = At(fr, 10, -7, -15)
	lp = LerpVector(on, idle, lp) + UP * (2.2 * sin(on * pi)) + UP * strain
	ln = LerpVector(on, Dir(fr, 0.1, 0.35, -0.9), ln):GetNormalized()
	lf = LerpVector(on, Dir(fr, 0.9, 0.2, -0.2), lf):GetNormalized()
	local grip = 0.9 * E((t - T.grab + 0.06) / 0.16)
	Left(ply, wpn, fr, H, lp, lf, ln, w, Lerp(chin, 0.22 + grip * 0.72, Lerp(rub, 0.5, 0.3)))

	-- THE RIGHT ONE. The capsule in the fist all the time
	local breath = 0.14 * sin(t * 2.1)
	local rest = Held(At(fr, 13, 6.5, -11 + breath), Dir(fr, 0.25, -0.2, 0.95), Dir(fr, 0.85, -0.5, 0))
	-- the knuckles on the chin: down with it
	local down = E((t - T.jaw) / 0.4)
	local chinAt = hp + front * (6.6 - 0.5 * down) - up * (2.2 + 1.5 * down) + UP * 1.1
	local open = Pose(chinAt, (UP * -0.8 - near * 0.5):GetNormalized(), Along(fr.R, chinAt, UP, -near, 0.4))
	-- up over the mouth, the thumb takes the lid off
	local ready = Held(mouth + UP * (7.2 + breath) + near * 2.4 + fr.right * 1.4, UP * 0.93 + near * 0.3, Along(fr.R, mouth, UP, -near - fr.right * 0.3, 0.5))
	-- tipped over: shaken three times, each time with a knock, until nothing comes out any more
	local shaking = E((t - T.tip - 0.04) / 0.1) * (1 - E((t - T.up + 0.1) / 0.12))
	local beat = (t - T.tip) * 2 % 1
	local shake = (0.55 * sin(t * 39) + 1.3 * math.exp(-beat * 9) * sin(beat * 30)) * shaking
	c.shake = shake
	local pour = Held(mouth + front * 0.5 + UP * (2.3 + 0.3 * shake) + near * (0.5 + 0.16 * shake) + fr.right * 0.2, -UP * 0.8 + fr.right * -0.52 - near * 0.2, Along(fr.R, mouth, UP, -near, 0.55) + UP * 0.25)

	local pose = Mix(Q((t - T.jaw + 0.42) / 0.42), rest, open)
	pose = Mix(Q((t - T.jaw - 0.42) / 0.3), pose, ready)
	pose = Mix(Q((t - T.tip + 0.28) / 0.34), pose, pour)
	pose = Mix(Q((t - T.up) / 0.45), pose, rest)
	-- and over the shoulder with the empty shell
	local wind, throw = Q((t - T.toss + 0.42) / 0.36), Q((t - T.toss + 0.06) / 0.2)
	if wind > 0 then
		pose = Mix(wind, pose, Held(At(fr, 12, 0.5, -6), Dir(fr, 0.2, -0.6, 0.75), Dir(fr, 0.6, -0.8, 0.1)))
		pose = Mix(throw, pose, Held(At(fr, 13, 14, -6), Dir(fr, 0.3, 0.7, 0.6), Dir(fr, 0.75, 0.6, 0.2)))
	end
	C.Watch(c, fr, pose.g, lp)
	local gone = E((t - T.toss) / 0.1)
	Right(ply, wpn, fr, H, pose, w, 0.82 - 0.6 * gone, nil, nil, 0.55 * Q((t - T.tip + 0.28) / 0.34) * (1 - Q((t - T.up) / 0.4)))
	c.lid = E((t - T.pop) / 0.1)
	c.gone = gone

	-- the fine dust of it round the mouth, at every knock
	for i = 0, 2 do C.Fx(c, t, T.tip + 0.1 + i * 0.5, "dust", mouth + UP * 0.8, front) end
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
		shells[#shells + 1] = { p = Vector(c.grip), v = side:Right() * 78 + side:Forward() * 16 + UP * 62, b = Vector(c.b), spin = side:Forward(), at = CurTime(), tick = CurTime() }
	end
end

-- The whole body goes with it: down on the knees, the back into it when the head comes up, over them
-- for the pour, the shoulder behind the hand on the jaw, and back on the heels at the end
SC.whole = function(t, c)
	local x = {}
	local k = c.knee or 0
	local lift, pull = Lift(t), Pull(t)
	local heave = Bump(t, T.lift, 0.8)
	local jaw = E((t - T.jaw + 0.2) / 0.3) * (1 - E((t - T.jaw - 0.45) / 0.3))
	local pour = Q((t - T.tip + 0.3) / 0.4) * (1 - Q((t - T.up) / 0.45))
	local push, rub = Bump(t, T.shut - 0.05, 0.4), E((t - T.rub) / 0.2) * (1 - E((t - T.rest) / 0.3))
	local throw = Bump(t, T.toss - 0.25, 0.55)
	local breath = sin(t * 2.1)
	x.lean = 38 * k - 6 * heave - 2 * pull + 6 * jaw + 7 * pour + 5 * push + (2 + 2.5 * Stroke(t)) * rub - 9 * throw + 0.6 * breath
	x.drop = 6.5 * k + 1.2 * heave + 0.8 * pour + 0.6 * push
	x.twist = -7 * lift + 9 * jaw + 7 * pour - 9 * push - 6 * rub - 16 * throw + 0.6 * (c.shake or 0)
	x.roll = -3 * heave + 3 * jaw + 4 * pour - 3 * rub + 0.7 * (c.shake or 0)
	x.shift = 0.8 * pour - 0.6 * rub
	x.nod = 4 * pour + 3 * jaw - 8 * throw + 1.5 * push
	x.look = 5 * pull - 8 * pour - 16 * throw + 2 * sin(t * 1.3) * k
	x.step = 6 * k
	return x
end

local mien = {}
SC.face = function(t, c)
	local w = c.w or 0
	for n in pairs(mien) do mien[n] = nil end
	mien.grimace = max(0.6 * Bump(t, T.lift, 0.8), 0.45 * Bump(t, T.jaw, 0.6), 0.6 * Bump(t, T.shut - 0.05, 0.4)) * w
	mien.probe = 0.65 * E((t - T.pop) / 0.3) * (1 - E((t - T.up) / 0.3)) * w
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

	-- the powder: out of it, down, and in between the teeth. More of it at every knock, less towards the end
	local run = mouthOf and E((t - T.tip) / 0.08) * (1 - E((t - T.up + 0.3) / 0.3)) or 0
	if run <= 0 then return end
	local beat = (t - T.tip) * 2 % 1
	run = run * (0.45 + 0.55 * math.exp(-beat * 2.6))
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
	if t > T.rest + 0.2 or t < 0 then return end
	local want = (c.mouth - EyePos()):Angle()
	want:Normalize()
	want.p = clamp(want.p, 15, 64)
	local a = cmd:GetViewAngles()
	local dp, dy = want.p - a.p, math.AngleDifference(want.y, a.y)
	-- (straight there at first, then only what is too far off)
	local free = 16 * E((t - 0.6) / 0.4)
	local function Past(x) return x > free and x - free or x < -free and x + free or 0 end
	local k = 1 - math.exp(-FrameTime() * (2 + 9 * E(t / 0.35)))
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
-- Everything hangs on the hand in the hair: the face comes round to the sky, the shoulders off the
-- floor, the head falls back over them. The arms stay lying where they are
function F.Pose(ent, ply)
	local st, t, w = State(ply)
	if not st or w <= 0 or ent == ply then return end
	local P, K = hg.PoseTools, hg.LimpKit
	if not P or not K then return end
	local head, neck = P.PosOf(ent, B .. "Head1"), P.PosOf(ent, B .. "Neck1")
	local hip = P.PosOf(ent, B .. "Pelvis")
	if not head or not neck or not hip then return end
	local lift, pull = Lift(t) * w, Pull(t) * w
	local grab = Q((t - T.grab + 0.05) / 0.5) * (1 - Q((t - T.rest) / 0.5)) * w
	-- taken hold of: a short tug before it comes up. The chest heaves when the powder gets into the throat
	local tug = Bump(t, T.grab - 0.04, 0.24) * w
	local gag = (Bump(t, T.gag, 0.2) + 0.6 * Bump(t, T.gag + 0.24, 0.22) + 0.3 * Bump(t, T.gag + 0.5, 0.25)) * w
	local gulp = Bump(t, T.gulp - 0.1, 0.36) * w
	-- how the hands on it move it
	local by = ply:GetNWEntity("hgFedBy")
	local c = IsValid(by) and by.hgCraft
	local shake = c and c.name == "feed_kcn" and (c.shake or 0) or 0
	local jaw = Bump(t, T.jaw + 0.02, 0.5) * w
	local shut = Bump(t, T.shut - 0.02, 0.34) * w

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
		local up = (15 * lift + 2.5 * tug + 6 * gag) * flat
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
		local back = o[3] * pull + 3 * tug - 5 * gag - 4 * gulp - 2.5 * jaw + 5 * shut + 0.8 * shake * pull
		P.TurnBone(ent, B .. o[1], at, front:Cross(up), back, 0, ZERO, false, up, -round + 1.5 * shake * pull)
	end
end

-- shapes, how far the mouth is open, how far the eyes are shut (hg_pain_face_cl.lua: out cold, only the jaw counts)
local look = {}
function F.Face(ply)
	if not ply.hgFedSt and ply:GetNWFloat("hgFedAt", 0) <= 0 then return end
	local st, t, w = State(ply)
	if not st then return end
	return look, (0.95 * Open(t) + 0.18 * Bump(t, T.gag, 0.24) + 0.1 * Bump(t, T.gulp - 0.1, 0.3)) * w, 1
end
hook.Remove("PostHGCalcView", "hg_poison_feed")
hook.Remove("PostPostHGCalcView", "hg_poison_feed")
