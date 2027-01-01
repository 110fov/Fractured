-- A gun as a club. The middle mouse button: it goes up out of the hand, turns over once in the air and is caught by
-- its barrel. A pistol is a hammer then, a long gun a bat for both hands. The same button throws it back round.
--   LMB            a quick blow (one way, then the other). Held down it is drawn back, and let go it comes down hard
--   RMB held       it goes up over the head, and LMB lets it fly. Straight to where they look, it finds nobody by itself
--                  (while a blow is drawn back: RMB calls it off)
--   MMB or reload  back to shooting
-- What is thrown is the weapon itself, with whatever is in it, and it can be picked up again.
--   hg.GunClub.On(wep)       is it held like that right now?
--   hg.GunClub.Blocks(wep)   no trigger, no sights: held like that, or in the air on its way back
if SERVER then AddCSLuaFile() end
hg = hg or {}
hg.GunClub = hg.GunClub or {}
local C = hg.GunClub
local B = "ValveBiped.Bip01_"

local function Ease(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end

function C.On(wep)
	return IsValid(wep) and wep.ishgweapon and wep:GetNWBool("hgClub", false)
end
function C.Two(wep) return not wep:IsPistolHoldType() end

-- seconds of the turn: it leaves the hand, it is caught, it lies still
local TURN = {
	[false] = { rel = 0.17, catch = 0.45, len = 0.76 },
	[true] = { rel = 0.22, catch = 0.57, len = 0.94 },
}
C.TURN = TURN
function C.Blocks(wep)
	if not IsValid(wep) or not wep.ishgweapon then return false end
	if wep:GetNWBool("hgClub", false) then return true end
	local at = wep:GetNWFloat("hgClubTurn", 0)
	return at > 0 and CurTime() - at < TURN[C.Two(wep)].len
end

-- seconds: when it hits, how long it takes, when the next one may start. 3: drawn back first
C.TIME = {
	[false] = { { hit = 0.2, len = 0.62, next = 0.5 }, { hit = 0.2, len = 0.62, next = 0.5 }, { hit = 0.16, len = 0.9, next = 0.72 }, reach = 60, wind = 0.6 },
	[true] = { { hit = 0.3, len = 0.9, next = 0.74 }, { hit = 0.3, len = 0.9, next = 0.74 }, { hit = 0.23, len = 1.12, next = 0.96 }, reach = 76, wind = 0.85 },
}
-- a press shorter than this is a quick blow
local TAP = 0.17
-- 0 to 1: how far it is drawn back
function C.Drawn(wep)
	local at = wep:GetNWFloat("hgClubLoad", 0)
	return at > 0 and math.Clamp((CurTime() - at - TAP) / C.TIME[C.Two(wep)].wind, 0, 1) or 0
end
local READY = 0.28 -- until it is far enough back to be thrown
local THROW = 0.15 -- from there until it leaves the hand
C.THROW = THROW
function C.Rate(wep)
	return math.Clamp(1.16 - 0.05 * (wep.weight or 1), 0.72, 1.1)
end

---------------------------------------------------------------------------
-- server
---------------------------------------------------------------------------
if SERVER then
	local function Can(ply, wep)
		if not IsValid(ply) or not ply:Alive() or ply:InVehicle() or IsValid(ply.FakeRagdoll) then return false end
		if ply:GetNetVar("handcuffed", false) or IsValid(ply:GetNWEntity("hgHead")) or ply.suiciding or ply.hgSlam or ply.hgSlamBy then return false end
		if hg.Dual and hg.Dual.Left(ply) then return false end
		local org = ply.organism
		if org and (org.otrub or org.canmove == false or org.rarmamputated) then return false end
		if hg.ArmLimp and hg.ArmLimp(ply, "R") then return false end
		return not wep.reload and not wep.deploy and not wep.holster
	end

	-- (without ply nobody turns it round: it is simply let go of)
	function C.Set(ply, wep, on)
		if not IsValid(wep) or wep:GetNWBool("hgClub", false) == on then return end
		local now, T = CurTime(), TURN[C.Two(wep)]
		wep:SetNWFloat("hgClubTurn", IsValid(ply) and now or 0)
		wep:SetNWBool("hgClub", on)
		wep:SetNWFloat("hgClubUp", 0)
		wep:SetNWFloat("hgClubOut", 0)
		wep:SetNWFloat("hgClubLoad", 0)
		wep.hgClubHit, wep.hgClubWant, wep.hgClubNext = nil, nil, now + T.len * 0.86
		if not IsValid(ply) then return end
		wep:SetNWBool("aiming", false)
		ply:EmitSound("weapons/universal/uni_ads_in_0" .. math.random(6) .. ".wav", 55, math.random(94, 104))
		timer.Simple(T.catch, function()
			if IsValid(ply) and ply:Alive() and IsValid(wep) and ply:GetActiveWeapon() == wep then
				ply:EmitSound("weapons/universal/uni_ads_in_0" .. math.random(6) .. ".wav", 60, math.random(80, 88))
				ply:ViewPunch(Angle(C.Two(wep) and 0.9 or 0.5, 0, 0))
			end
		end)
	end
	hook.Add("PlayerButtonDown", "hg_gun_club", function(ply, button)
		if button ~= MOUSE_MIDDLE then return end
		local wep = ply:GetActiveWeapon()
		if not IsValid(wep) or not wep.ishgweapon or not wep.IsPistolHoldType then return end
		-- the same button lifts somebody up, and opens the powers in Beatdown
		if IsValid(ply:GetNWEntity("hgSlamWho")) or hg.InBeatdown and hg.InBeatdown() then return end
		if (ply.hgClubPress or 0) > CurTime() or not Can(ply, wep) then return end
		if wep:GetNWFloat("hgClubOut", 0) > 0 or (wep.hgClubEnd or 0) > CurTime() then return end
		ply.hgClubPress = CurTime() + TURN[C.Two(wep)].len
		C.Set(ply, wep, not C.On(wep))
	end)

	-- nothing else hears of these buttons meanwhile, no sights, no trigger, no reload (every gun has its own)
	hook.Add("StartCommand", "hg_gun_club", function(ply, cmd)
		local wep = ply:GetActiveWeapon()
		if not C.Blocks(wep) then
			-- (the button that put it back is still down)
			if ply.hgClubKeys then
				if cmd:KeyDown(IN_ATTACK) or cmd:KeyDown(IN_ATTACK2) then cmd:RemoveKey(IN_ATTACK) cmd:RemoveKey(IN_ATTACK2) else ply.hgClubKeys = nil end
			end
			return
		end
		local k = ply.hgClubKeys or {}
		ply.hgClubKeys = k
		local hit = cmd:KeyDown(IN_ATTACK)
		if hit and not k.hit then wep.hgClubWant = CurTime() end
		k.hit, k.up, k.load = hit, cmd:KeyDown(IN_ATTACK2), cmd:KeyDown(IN_RELOAD)
		cmd:RemoveKey(IN_ATTACK)
		cmd:RemoveKey(IN_ATTACK2)
		cmd:RemoveKey(IN_RELOAD)
	end)

	local function Person(ent) return IsValid(ent) and (ent:IsPlayer() or ent:IsRagdoll() or ent:IsNPC()) end

	local function Hurt(ply, ent, tr, dmg, push, weight, drawn)
		local d = DamageInfo()
		d:SetDamage(dmg)
		d:SetDamageType(ent:GetClass() == "func_breakable_surf" and DMG_SLASH or DMG_CLUB)
		d:SetAttacker(IsValid(ply) and ply or game.GetWorld())
		-- (not the gun: that would count as shot)
		local hands = IsValid(ply) and ply:GetWeapon("weapon_hands_sh")
		d:SetInflictor(IsValid(hands) and hands or IsValid(ply) and ply or game.GetWorld())
		d:SetDamagePosition(tr.HitPos - tr.Normal * 2)
		d:SetDamageForce(tr.Normal * push)
		PenetrationGlobal, MaxPenLenGlobal = 5, 5
		-- (what a charged blow does to a grip or a crate: sh_neck_slash.lua)
		if drawn and IsValid(ply) then ply.hgChargedHit = drawn end
		ent:TakeDamageInfo(d)
		if drawn and IsValid(ply) then ply.hgChargedHit = nil end
		if hg.MeleeImpactFeedback then hg.MeleeImpactFeedback(ply, ent, tr.HitPos, tr.Normal, dmg, DMG_CLUB, weight, tr) end
		local phys = ent:GetPhysicsObject()
		if IsValid(phys) and not ent:IsPlayer() then phys:ApplyForceOffset(tr.Normal * push * 60, tr.HitPos) end
	end

	-- on the head it puts them down
	local function Down(ent, at)
		local v = ent:IsPlayer() and ent or hg.RagdollOwner and hg.RagdollOwner(ent) or nil
		if not IsValid(v) or not v:IsPlayer() or not v:Alive() or IsValid(v.FakeRagdoll) or not hg.Fake then return end
		local b = v:LookupBone(B .. "Head1")
		local head = b and v:GetBonePosition(b)
		if head and head:DistToSqr(at) < 12 * 12 then hg.Fake(v) end
	end

	-- true: it has hit something. drawn: how far it was drawn back (nil: a quick one)
	local function Strike(ply, wep, drawn)
		local two = C.Two(wep)
		local start, _, filter = hg.eye(ply, 60, ply)
		if not isvector(start) then return end
		ply:LagCompensation(true)
		local aim = ply:GetAimVector()
		local q = { start = start, endpos = start + aim * C.TIME[two].reach, filter = filter, mask = MASK_SHOT }
		local tr = util.TraceLine(q)
		if not tr.Hit or tr.HitWorld then
			q.mins, q.maxs = Vector(-5, -5, -5), Vector(5, 5, 5)
			local wide = util.TraceHull(q)
			if IsValid(wide.Entity) then tr = wide end
		end
		ply:LagCompensation(false)
		if not tr.Hit or tr.HitSky then return end
		local ent, w = tr.Entity, wep.weight or 1
		local dmg = two and math.Clamp(20 + 3.4 * w, 24, 40) or math.Clamp(13 + 4 * w, 15, 21)
		local hard = drawn or 0
		dmg = dmg * (1 + 1.05 * hard)
		local org = ply.organism
		if org then
			if org.superfighter then dmg = dmg * 3 end
			dmg = dmg * (1 - 0.35 * math.Clamp(org.rarm or 0, 0, 1))
			local s = org.stamina
			if s and s[1] then dmg = dmg * math.Clamp(0.55 + s[1] / 130, 0.6, 1) end
		end
		if Person(ent) then
			ply:EmitSound("weapons/tfa/melee_hit_world" .. math.random(1, 3) .. ".wav", 66 + 8 * hard, (two and 92 or 104) - 12 * hard)
		else
			ply:EmitSound("physics/metal/weapon_impact_hard" .. math.random(1, 3) .. ".wav", 68 + 8 * hard, (two and 90 or 106) - 12 * hard)
			if tr.HitWorld then util.Decal("Impact.Concrete", tr.HitPos + tr.HitNormal, tr.HitPos - tr.HitNormal) end
		end
		if IsValid(ent) or ent:IsWorld() then
			Hurt(ply, ent, tr, dmg, (two and 160 or 80) * (1 + hard), (two and 1.5 or 1) * (1 + 0.5 * hard), drawn)
			if hard > 0.85 and Person(ent) and IsValid(ent) then Down(ent, tr.HitPos) end
		end
		-- (it stops dead in the hands)
		ply:ViewPunch((two and Angle(-3, 2.4, 1) or Angle(-2, 1, 0.6)) * (1 + 0.8 * hard))
		return true
	end

	local flying = {}
	C.flying = flying

	-- what it runs into can set it off: once a throw, wherever the muzzle happens to look just then
	local MISFIRE = 0.1
	local function Knock(wep, o)
		if o.knocked then return end
		o.knocked = true
		if math.random() >= (C.Misfire or MISFIRE) or not wep.drawBullet or wep:Clip1() <= 0 then return end
		timer.Simple(0.03, function()
			if not IsValid(wep) or IsValid(wep:GetOwner()) or not wep.Shoot or wep:Clip1() <= 0 then return end
			-- (whoever threw it has done it)
			wep.hgThrownBy = o.by
			local ok = wep:Shoot(true) ~= false
			wep.hgThrownBy = nil
			-- (one round, not the whole magazine: sh_bullet.lua goes on with an automatic nobody holds)
			timer.Remove("ShootWeaponAfterDeath" .. wep:EntIndex())
			if not ok then return end
			net.Start("hgwep shoot", true)
			net.WriteEntity(wep)
			net.WriteBool(true)
			net.WriteBool(true)
			net.Broadcast()
		end)
	end

	-- out of the hand: the gun itself, as it would be dropped, only much faster
	local function Throw(ply, wep)
		if wep.NoDrop then C.Set(ply, wep, false) return end
		local two, w = C.Two(wep), wep.weight or 1
		local eye = select(1, hg.eye(ply, 60, ply))
		if not isvector(eye) then eye = ply:EyePos() end
		local ang = ply:EyeAngles()
		local aim, right = ply:GetAimVector(), ang:Right()
		local start = util.TraceHull({ start = eye, endpos = eye + aim * 14 + right * 4 + vector_up * 3, mins = Vector(-4, -4, -4), maxs = Vector(4, 4, 4), filter = { ply, wep }, mask = MASK_SOLID }).HitPos
		local to = util.TraceLine({ start = eye, endpos = eye + aim * 4000, filter = { ply, wep }, mask = MASK_SHOT }).HitPos
		local dir = to:DistToSqr(eye) > 110 * 110 and (to - start):GetNormalized() or aim
		local org = ply.organism
		local arm = org and math.Clamp(1 - (org.rarm or 0) * 0.35, 0.5, 1) or 1
		local speed = math.Clamp(1080 - 52 * w, 640, 1050) * arm
		local vel = dir * speed + vector_up * 40 + ply:GetVelocity() * 0.5

		C.Set(nil, wep, false)
		ply.hgClubKeys = {}
		ply:SelectWeapon("weapon_hands_sh")
		ply:SetActiveWeapon(ply:GetWeapon("weapon_hands_sh"))
		ply:DropWeapon(wep, nil, vel)
		if not IsValid(wep) then return end
		wep.init, wep.IsSpawned = true, true
		wep:SetOwner()
		if IsValid(wep.fakeGun) then wep:RemoveFake() end
		ply.hgThrownEnt, ply.hgThrewAt = wep, CurTime() -- brawl / gun game: no new weapon for a thrown one
		local function Send()
			if not IsValid(wep) or IsValid(wep:GetOwner()) then return end
			local phys = wep:GetPhysicsObject()
			-- the way it lay behind the head
			local turn = Angle(ang.p, ang.y, 0)
			turn:RotateAroundAxis(right, 60)
			wep:SetPos(start)
			wep:SetAngles(turn)
			if not IsValid(phys) then return end
			phys:EnableMotion(true)
			phys:Wake()
			phys:SetPos(start)
			phys:SetAngles(turn)
			phys:SetVelocity(vel)
			phys:SetAngleVelocity(phys:WorldToLocalVector(right) * (two and -430 or -820))
		end
		Send()
		timer.Simple(0, function()
			Send()
			if IsValid(wep) and not IsValid(wep:GetOwner()) then
				flying[wep] = { by = ply, last = wep:WorldSpaceCenter(), at = CurTime(), speed = speed, dmg = two and math.Clamp(18 + 3.6 * w, 24, 42) or math.Clamp(14 + 4 * w, 16, 24), two = two }
			end
		end)
		ply:EmitSound("weapons/slam/throw.wav", 60, two and 88 or 102)
		ply:ViewPunch(two and Angle(6, -2, -4) or Angle(4, -2, -4))
		if hg.ThrowFollow then hg.ThrowFollow(ply) end
		if org and org.stamina and org.stamina.subadd then org.stamina.subadd = org.stamina.subadd + 5 + 2 * w end
	end

	-- on its way: guns on the ground go through people, so whoever is on the path is looked for here
	hook.Add("Think", "hg_gun_club", function()
		if next(flying) == nil then return end
		local now = CurTime()
		for wep, o in pairs(flying) do
			local phys = IsValid(wep) and wep:GetPhysicsObject()
			if not phys or not IsValid(phys) or IsValid(wep:GetOwner()) or now - o.at > 4 then flying[wep] = nil continue end
			local vel = phys:GetVelocity()
			local fast = vel:Length()
			if fast < 260 and now - o.at > 0.15 then Knock(wep, o) flying[wep] = nil continue end
			local at = wep:WorldSpaceCenter()
			local dir = fast > 1 and vel / fast or vector_up
			local q = { start = o.last, endpos = at + dir * 6, filter = { wep, o.by, IsValid(o.by) and o.by.FakeRagdoll or nil }, mask = MASK_SHOT }
			local tr = util.TraceLine(q)
			if not IsValid(tr.Entity) then
				q.mins, q.maxs = Vector(-4, -4, -4), Vector(4, 4, 4)
				local wide = util.TraceHull(q)
				if IsValid(wide.Entity) then tr = wide end
			end
			o.last = at
			local ent = tr.Entity
			if tr.HitWorld and not tr.HitSky then Knock(wep, o) end
			if not IsValid(ent) or ent:IsWeapon() then continue end
			Knock(wep, o)
			flying[wep] = nil
			tr.Normal = dir
			local k = math.Clamp(fast / math.max(o.speed, 1), 0.3, 1.1)
			Hurt(o.by, ent, tr, o.dmg * k, o.two and 170 or 90, o.two and 1.4 or 1)
			if Person(ent) then
				wep:EmitSound("weapons/tfa/melee_hit_world" .. math.random(1, 3) .. ".wav", 70, o.two and 90 or 104)
				if hg.WeaponBlood then hg.WeaponBlood(wep, 0.06) end
				Down(ent, tr.HitPos)
			else wep:EmitSound("physics/metal/weapon_impact_hard" .. math.random(1, 3) .. ".wav", 70) end
			-- and falls down in front of them
			phys:SetVelocity(dir * -0.16 * fast + VectorRand() * 30 + vector_up * 70)
			phys:SetAngleVelocity(VectorRand() * 260)
		end
	end)

	hook.Add("Player Think", "hg_gun_club", function(ply)
		local wep = ply:GetActiveWeapon()
		if not C.On(wep) then return end
		local now = CurTime()
		local out = wep:GetNWFloat("hgClubOut", 0)
		if out > 0 then
			if not Can(ply, wep) then C.Set(ply, wep, false)
			elseif now - out >= THROW then Throw(ply, wep) end
			return
		end
		local k = ply.hgClubKeys
		if not Can(ply, wep) or k and k.load then C.Set(ply, wep, false) return end
		if not k then return end
		local two = C.Two(wep)
		local T = C.TIME[two]
		local rate = wep.hgClubRate or 1
		-- the blow that is on its way
		local hit = wep.hgClubHit
		if hit then
			local t, on = (now - hit) * rate, T[wep.hgClubWay or 1].hit
			if t >= on - 0.03 and Strike(ply, wep, wep.hgClubHard) or t > on + 0.07 then wep.hgClubHit = nil end
		end
		if (wep.hgClubNext or 0) > now then return end
		local org = ply.organism
		local load = wep:GetNWFloat("hgClubLoad", 0)
		local up = wep:GetNWFloat("hgClubUp", 0)
		if not k.hit then k.lock = nil end
		if k.up then
			-- (a blow that was drawn back is called off first)
			if load > 0 then wep:SetNWFloat("hgClubLoad", 0) wep.hgClubWant, k.lock, k.wait = nil, true, true return end
			if k.wait then return end
			if up <= 0 then
				wep:SetNWFloat("hgClubUp", now)
				ply:EmitSound("weapons/universal/uni_ads_in_0" .. math.random(6) .. ".wav", 50, 90)
			elseif wep.hgClubWant and now - up >= READY then
				wep.hgClubWant = nil
				wep:SetNWFloat("hgClubOut", now)
			end
			return
		end
		k.wait = nil
		if up > 0 then
			wep:SetNWFloat("hgClubUp", 0)
			wep.hgClubNext = now + 0.2
			return
		end
		-- (pressed a little too early counts)
		if load <= 0 then
			if k.lock then return end
			if k.hit then
				wep:SetNWFloat("hgClubLoad", now)
				wep.hgClubWant = nil
				return
			end
			if not wep.hgClubWant or now - wep.hgClubWant > 0.4 then return end
		elseif k.hit then
			-- held back: it gets heavy
			if C.Drawn(wep) > 0 and org and org.stamina then org.stamina.subadd = (org.stamina.subadd or 0) + FrameTime() * (two and 5 or 3) end
			return
		end
		local drawn = C.Drawn(wep)
		wep:SetNWFloat("hgClubLoad", 0)
		wep.hgClubWant = nil
		drawn = drawn > 0.22 and drawn or nil
		wep.hgClubHard = drawn
		local s = org and org.stamina and org.stamina[1] or 180
		rate = C.Rate(wep) * math.Clamp(0.62 + s / 200, 0.7, 1)
		wep.hgClubRate = rate
		if drawn then wep.hgClubWay = 3
		else wep.hgClubWay = wep.hgClubSide == 1 and now - (wep.hgClubLast or 0) < 2.5 and 2 or 1 wep.hgClubSide = wep.hgClubWay end
		local W = T[wep.hgClubWay]
		wep.hgClubHit, wep.hgClubNext, wep.hgClubEnd = now, now + W.next / rate, now + W.len / rate
		wep.hgClubLast = now
		wep:SetNWFloat("hgClubRate", rate)
		wep:SetNWInt("hgClubWay", wep.hgClubWay)
		wep:SetNWFloat("hgClubAt", now)
		timer.Simple(W.hit * 0.45 / rate, function()
			if IsValid(ply) and ply:Alive() then ply:EmitSound("weapons/tfa/melee" .. math.random(1, 6) .. ".wav", drawn and 68 or 62, (two and 86 or 104) - (drawn and 12 or 0)) end
		end)
		if org and org.stamina then org.stamina.subadd = (org.stamina.subadd or 0) + (3 + 1.6 * (wep.weight or 1)) * (1 + 0.8 * (drawn or 0)) end
	end)
	hook.Add("PlayerSwitchWeapon", "hg_gun_club", function(ply, old) if C.On(old) then C.Set(nil, old, false) end end)
	hook.Add("PlayerDroppedWeapon", "hg_gun_club", function(ply, wep) if C.On(wep) then C.Set(nil, wep, false) end end)
	return
end

---------------------------------------------------------------------------
-- client: how it is held and swung
---------------------------------------------------------------------------
-- { seconds, the (upper) hand seen from the eyes: forward, right, up,  where the heavy end points: the same way,
--   how far it is turned round itself (0: it strikes where it goes over, -90: to the left, 90: to the right),
--   the back: forward, to the left,  knees,  the front foot }
local function Way(rows)
	local hand, axis, more, back = {}, {}, {}, {}
	for i, r in ipairs(rows) do
		hand[i] = { r[1], r[2], r[3], r[4] }
		axis[i] = { r[1], r[5], r[6], r[7] }
		more[i] = { r[1], r[8], r[11], r[12] }
		back[i] = { r[1], r[9], r[10], 0 }
	end
	-- (the speed at every point: homigrad/sh_item_hands.lua reads them)
	for _, keys in ipairs({ hand, axis, more, back }) do
		for i, k in ipairs(keys) do
			local a, b = keys[i - 1], keys[i + 1]
			for c = 2, 4 do k[c + 3] = a and b and (b[c] - a[c]) / (b[1] - a[1]) or 0 end
		end
	end
	return { hand = hand, axis = axis, more = more, back = back, len = rows[#rows][1] }
end

local WAYS = {
	-- a pistol
	[false] = {
		idle = { 14, 6, -8.5, 0.32, -0.14, 0.93, 0, 1, -3, 0.3, 0 },
		-- over the shoulder and down
		Way({
			{ 0, 14, 6, -8.5, 0.32, -0.14, 0.93, 0, 1, -3, 0.3, 0 },
			{ 0.11, 7, 9, -1, -0.42, 0.16, 0.88, 0, -4, -15, 0.6, 2 },
			{ 0.2, 17, 2.5, -3, 0.74, -0.18, 0.64, 0, 8, 7, 1.3, 5 },
			{ 0.28, 16, -2.5, -10.5, 0.86, -0.42, -0.2, 0, 13, 16, 1.8, 5 },
			{ 0.42, 13.5, 0.5, -12, 0.68, -0.32, 0.5, 0, 7, 9, 1.1, 3 },
			{ 0.62, 14, 6, -8.5, 0.32, -0.14, 0.93, 0, 1, -3, 0.3, 0 },
		}),
		-- back again from the left
		Way({
			{ 0, 14, 6, -8.5, 0.32, -0.14, 0.93, 0, 1, -3, 0.3, 0 },
			{ 0.11, 10, -2, -4.5, -0.15, -0.55, 0.8, 40, 2, 15, 0.7, 0 },
			{ 0.2, 17, 3, -4.5, 0.84, 0, 0.45, 78, 7, -2, 1.3, 3 },
			{ 0.28, 14, 10, -7.5, 0.66, 0.66, 0.22, 80, 7, -15, 1.3, 3 },
			{ 0.42, 13.5, 9, -9, 0.48, 0.24, 0.8, 34, 3, -9, 0.7, 1 },
			{ 0.62, 14, 6, -8.5, 0.32, -0.14, 0.93, 0, 1, -3, 0.3, 0 },
		}),
		-- drawn back over the shoulder, and from there with everything there is
		Way({
			{ 0, 7.5, 9, 0.5, -0.46, 0.14, 0.86, 0, -5, -22, 1.4, 0 },
			{ 0.06, 6.5, 9.4, 2, -0.6, 0.14, 0.78, 0, -7, -26, 1.2, 4 },
			{ 0.16, 18, 1.5, -1.5, 0.78, -0.18, 0.58, 0, 12, 9, 2.2, 11 },
			{ 0.25, 16, -4, -12.5, 0.82, -0.48, -0.32, 0, 20, 24, 3.2, 12 },
			{ 0.43, 13, -2.5, -14.5, 0.76, -0.4, 0.3, 0, 14, 18, 2.4, 8 },
			{ 0.66, 13.4, 3.6, -10.8, 0.46, -0.22, 0.84, 0, 5, 4, 1, 3 },
			{ 0.9, 14, 6, -8.5, 0.32, -0.14, 0.93, 0, 1, -3, 0.3, 0 },
		}),
		load = { 7.5, 9, 0.5, -0.46, 0.14, 0.86, 0, -5, -22, 1.4, 0 },
		-- up over the head, ready to be thrown; and let go of
		ready = { 1.5, 8.5, 5.5, -0.62, 0.05, 0.62, 0, -7, -20, 0.8, 0 },
		throw = Way({
			{ 0, 1.5, 8.5, 5.5, -0.62, 0.05, 0.62, 0, -7, -20, 0.8, 0 },
			{ 0.05, 0, 8.8, 6.5, -0.72, 0.05, 0.5, 0, -10, -25, 0.9, 5 },
			{ 0.15, 17, 4.5, 4, 0.72, -0.05, 0.62, 0, 9, 8, 2, 12 },
			{ 0.3, 18, 0, -8, 0.9, -0.1, -0.2, 0, 16, 18, 2, 12 },
		}),
		-- how fast it follows
		stiff = 46,
	},
	-- a long gun
	[true] = {
		idle = { 12, 4.5, -8.5, 0.12, 0.36, 0.92, -18, 2, -8, 0.8, 0 },
		-- round from the right like a bat
		Way({
			{ 0, 12, 4.5, -8.5, 0.12, 0.36, 0.92, -18, 2, -8, 0.8, 0 },
			{ 0.17, 7, 7.5, -4.5, -0.6, 0.5, 0.62, -30, 0, -28, 1.6, 1 },
			{ 0.3, 16, 1.5, -6, 0.86, 0.2, 0.3, -80, 8, 6, 2.6, 8 },
			{ 0.4, 13, -4.5, -8, 0.5, -0.82, 0.12, -86, 9, 27, 2.4, 8 },
			{ 0.6, 11.5, -1, -10, 0.36, -0.26, 0.86, -50, 5, 11, 1.4, 4 },
			{ 0.9, 12, 4.5, -8.5, 0.12, 0.36, 0.92, -18, 2, -8, 0.8, 0 },
		}),
		-- straight down on them
		Way({
			{ 0, 12, 4.5, -8.5, 0.12, 0.36, 0.92, -18, 2, -8, 0.8, 0 },
			{ 0.17, 8.5, 4, 1.5, -0.62, 0.12, 0.74, 0, -8, -12, 0.6, 2 },
			{ 0.3, 16.5, 1, -4, 0.8, -0.05, 0.5, 0, 11, 3, 2.4, 8 },
			{ 0.4, 14.5, 0, -13, 0.88, -0.1, -0.3, 0, 20, 6, 3.8, 8 },
			{ 0.6, 12, 2, -12.5, 0.6, 0.1, 0.62, -4, 11, 0, 2, 4 },
			{ 0.9, 12, 4.5, -8.5, 0.12, 0.36, 0.92, -18, 2, -8, 0.8, 0 },
		}),
		-- wound up behind the shoulder, and through them
		Way({
			{ 0, 7, 7.5, -1.5, -0.62, 0.42, 0.66, -26, -4, -34, 2, 0 },
			{ 0.08, 5.8, 8.2, 0, -0.74, 0.42, 0.55, -26, -6, -39, 1.6, 4 },
			{ 0.23, 16.5, 1, -4.5, 0.84, 0.14, 0.4, -56, 13, 8, 3.2, 13 },
			{ 0.34, 13, -5, -11.5, 0.56, -0.76, -0.2, -62, 20, 32, 4, 14 },
			{ 0.56, 11.5, -4, -12.5, 0.5, -0.56, 0.5, -46, 14, 23, 2.8, 9 },
			{ 0.84, 11.8, 2, -10.2, 0.26, 0.06, 0.92, -26, 6, 1, 1.4, 3 },
			{ 1.12, 12, 4.5, -8.5, 0.12, 0.36, 0.92, -18, 2, -8, 0.8, 0 },
		}),
		load = { 7, 7.5, -1.5, -0.62, 0.42, 0.66, -26, -4, -34, 2, 0 },
		ready = { 6, 4, 4, -0.76, 0.08, 0.5, 0, -9, -10, 1, 0 },
		throw = Way({
			{ 0, 6, 4, 4, -0.76, 0.08, 0.5, 0, -9, -10, 1, 0 },
			{ 0.05, 4.5, 4, 5, -0.82, 0.08, 0.42, 0, -13, -13, 1.1, 6 },
			{ 0.15, 16.5, 2, 2.5, 0.72, 0, 0.62, 0, 11, 4, 2.4, 14 },
			{ 0.3, 17, 0, -9, 0.9, 0, -0.2, 0, 20, 8, 3, 14 },
		}),
		stiff = 38,
	},
}

-- The turn. { seconds, how far it is on its way across, how high above that, how far round, and the speed of each }.
-- Between letting go and catching it only falls: up as fast as it comes down again, turning evenly all the time
local PATH = {
	[false] = {
		{ 0, 0, 0, 0, 0, 0, 0 },
		{ 0.085, 0.02, -1.5, 0.005, 0.5, 0, 0.3 },
		{ 0.17, 0.11, 0.4, 0.08, 2.4, 72, 2.9 },
		{ 0.45, 0.9, 0.4, 0.93, 2.4, -72, 2.9 },
		{ 0.54, 1.01, -1.9, 1.035, 0.3, 0, 0 },
		{ 0.76, 1, 0, 1, 0, 0, 0 },
	},
	[true] = {
		{ 0, 0, 0, 0, 0, 0, 0 },
		{ 0.11, 0.02, -1.8, 0.005, 0.4, 0, 0.25 },
		{ 0.22, 0.11, 0.4, 0.08, 2, 74, 2.35 },
		{ 0.57, 0.9, 0.4, 0.93, 2, -74, 2.35 },
		{ 0.68, 1.01, -2.6, 1.03, 0.3, 0, 0 },
		{ 0.94, 1, 0, 1, 0, 0, 0 },
	},
}
-- the empty hand meanwhile: after it, not as high, and down again together with it
local function Follow(two)
	local T, p = TURN[two], PATH[two]
	return { { T.rel, 0, 0, 0, 0, 26, 0 }, { T.catch, 0, 0, 0, 0, p[4][6], 0 } }
end
local HAND = { [false] = Follow(false), [true] = Follow(true) }

local function BoneOf(ent, name)
	local b = ent:LookupBone(B .. name)
	return b and ent:GetBoneMatrix(b)
end

-- the turn from a to b as an axis (seen from a) and degrees. near: the axis it should be close to. There are always
-- two ways round, and without that it would take the other one in the middle of it
local function Between(a, b, near)
	local _, rel = WorldToLocal(vector_origin, b, vector_origin, a)
	local f, l, u = rel:Forward(), -rel:Right(), rel:Up()
	local w, x, y, z
	if f.x + l.y + u.z > 0 then
		local s = math.sqrt(1 + f.x + l.y + u.z) * 2
		w, x, y, z = s / 4, (l.z - u.y) / s, (u.x - f.z) / s, (f.y - l.x) / s
	elseif f.x > l.y and f.x > u.z then
		local s = math.sqrt(math.max(1 + f.x - l.y - u.z, 0.0001)) * 2
		w, x, y, z = (l.z - u.y) / s, s / 4, (l.x + f.y) / s, (u.x + f.z) / s
	elseif l.y > u.z then
		local s = math.sqrt(math.max(1 + l.y - f.x - u.z, 0.0001)) * 2
		w, x, y, z = (u.x - f.z) / s, (l.x + f.y) / s, s / 4, (u.y + l.z) / s
	else
		local s = math.sqrt(math.max(1 + u.z - f.x - l.y, 0.0001)) * 2
		w, x, y, z = (f.y - l.x) / s, (u.x + f.z) / s, (u.y + l.z) / s, s / 4
	end
	local axis = Vector(x, y, z)
	if near and axis:Dot(near) < 0 or not near and w < 0 then axis, w = axis * -1, -w end
	local len = axis:Length()
	if len < 0.0005 then return near or Vector(0, 0, 1), 0 end
	axis:Mul(1 / len)
	return axis, math.deg(math.atan2(len, w)) * 2
end
local function Turned(a, axis, deg)
	local way, out = Vector(axis), Angle(a.p, a.y, a.r)
	way:Rotate(a)
	out:RotateAroundAxis(way, deg)
	return out
end
local function Slerp(k, a, b)
	if k <= 0 then return a elseif k >= 1 then return b end
	local axis, deg = Between(a, b)
	return Turned(a, axis, deg * k)
end

local function Read(way, t)
	local At = hg.ItemMoves.At
	-- (the back goes first, then the hand, and the heavy end last)
	local a, b, c = At(way.hand, t)
	local d, e, f = At(way.axis, t - 0.008)
	local roll, drop, foot = At(way.more, t)
	local lean, twist = At(way.back, t + 0.03)
	return { a, b, c, d, e, f, roll, lean, twist, drop, foot }
end
local function Mix(k, a, b)
	local out = {}
	for i = 1, 11 do out[i] = a[i] + (b[i] - a[i]) * k end
	return out
end
-- everything it is told to do goes through this: it has a weight, so nothing starts or ends with a jerk
local function Heavy(st, pose, dt, stiff)
	local s = st.s
	if not s then
		s = { x = Mix(0, pose, pose), v = {} }
		for i = 1, 11 do s.v[i] = 0 end
		st.s = s
	end
	local e = math.exp(-stiff * dt)
	for i = 1, 11 do
		local d = s.x[i] - pose[i]
		local c = (s.v[i] + stiff * d) * dt
		s.x[i] = pose[i] + (d + c) * e
		s.v[i] = (s.v[i] - stiff * c) * e
	end
	return s.x
end

-- once a frame: where it is in all that. nil: it is held like a gun
local function State(wep, ply)
	local st, on = wep.hgClubSt, C.On(wep)
	if not st and not on then return end
	if st and st.frame == FrameNumber() then return not st.over and st or nil end
	local two, now = C.Two(wep), CurTime()
	local T, W = TURN[two], WAYS[two]
	local turn = wep:GetNWFloat("hgClubTurn", 0)
	if not st then
		-- (somebody who had it like that already when they came into sight)
		st = { on = true, at = turn > 0 and now - turn < T.len and turn or now - T.len, up = 0, load = 0, tick = now, step = 0, run = 0 }
		wep.hgClubSt = st
	elseif st.on ~= on then
		-- turned back in the middle of it: from there
		local was = now - st.at
		st.on, st.at = on, was >= T.len and (now - turn < 0.5 and turn or now) or now - (T.len - was)
		if not on and turn <= 0 then wep.hgClubSt = nil return end
	end
	st.frame, st.two = FrameNumber(), two
	st.t = math.max(now - st.at, 0)
	if not on and st.t >= T.len then st.over = true wep.hgClubSt = nil return end
	local dt = math.Clamp(now - st.tick, 0, 0.1)
	st.tick = now

	local up, out = wep:GetNWFloat("hgClubUp", 0), wep:GetNWFloat("hgClubOut", 0)
	st.up = math.Approach(st.up, (up > 0 or out > 0) and 1 or 0, dt / (up > 0 and READY or 0.26))

	-- just held: with the breath, and with the steps
	local speed = ply:GetVelocity():Length2D()
	st.run = Lerp(1 - math.exp(-dt * 7), st.run, ply:OnGround() and math.Clamp(speed / 230, 0, 1) or 0)
	st.step = st.step + dt * (3 + speed * 0.034)
	local s, c = math.sin(st.step), math.cos(st.step * 2)
	local pose = Mix(0, W.idle, W.idle)
	pose[1] = pose[1] - 1.6 * st.run + 0.9 * s * st.run
	pose[2] = pose[2] + 0.7 * c * st.run
	pose[3] = pose[3] + 0.2 * math.sin(now * 1.6 + ply:EntIndex()) + (0.8 * c - 0.6) * st.run
	pose[4] = pose[4] + 0.1 * s * st.run + 0.015 * math.sin(now * 1.1)
	pose[8] = pose[8] + 3 * st.run

	-- drawn back: most of it at once, the rest of the way as it is held. All the way it trembles
	local load = wep:GetNWFloat("hgClubLoad", 0)
	st.load = math.Approach(st.load, load > 0 and 1 or 0, dt / (load > 0 and 0.3 or 0.22))
	local drawn = C.Drawn(wep)
	st.drawn = Lerp(1 - math.exp(-dt * 10), st.drawn or 0, load > 0 and drawn or 0)
	if st.load > 0 then
		pose = Mix(Ease(st.load) * (0.72 + 0.28 * st.drawn), pose, W.load)
		local shake = math.max(st.drawn - 0.8, 0) * 5
		pose[3] = pose[3] + 0.1 * shake * math.sin(now * 37)
		pose[5] = pose[5] + 0.01 * shake * math.sin(now * 31)
	end

	-- a blow
	local hitAt = wep:GetNWFloat("hgClubAt", 0)
	local t = (now - hitAt) * wep:GetNWFloat("hgClubRate", 1) + 0.03
	local way = W[wep:GetNWInt("hgClubWay", 1)] or W[1]
	if hitAt > 0 and t >= 0 and t < way.len and on then
		if st.hitAt ~= hitAt then st.hitAt, st.from, st.load = hitAt, Mix(0, st.pose or pose, pose), 0 end
		-- (out of whatever it was doing, and back into the walk)
		pose = Mix(Ease((t - way.len + 0.24) / 0.24), Read(way, t), pose)
		if t < 0.09 then pose = Mix(Ease(t / 0.09), st.from, pose) end
	end

	if st.up > 0 then pose = Mix(Ease(st.up), pose, W.ready) end
	if out > 0 then pose = Mix(Ease(st.up), pose, Read(W.throw, math.min(now - out, W.throw.len))) end
	st.pose = Heavy(st, pose, dt, W.stiff * ((hitAt > 0 and t < 0.45 or out > 0) and 1.7 or 1))
	return st
end

-- Where the barrel is, seen from the place a gun is put at: its end, where it points, and which way the grip hangs.
-- Every gun lies there a little differently, so all that follows is reckoned from its own barrel
-- How much further out than the barrel that is drawn the muzzle was written down (the P99 has the numbers of the longer
-- P22): the fist closed in front of the gun. Measured on the models. Only for the hands, the bullets stay as they are
local SHORT = {
	weapon_p99 = 4.5, weapon_deagle = 4.8, weapon_osapb = 2.7, weapon_px4beretta = 2.4, weapon_fn45 = 1.4, weapon_glock26 = 1.3,
	weapon_svd = 7.4, weapon_doublebarrel = 6.8, weapon_doublebarrel_short = 4.6, weapon_pkm = 4.4, weapon_vpo136 = 3.9, weapon_vpo209 = 3.9,
	weapon_sr25 = 3.7, weapon_m60 = 3.3, weapon_akm = 3.2, weapon_ak203 = 3.2, weapon_asval = 3.1, weapon_xm1014 = 3, weapon_m249 = 2.1, weapon_ak74u = 1.7,
}
local function Barrel(wep)
	local g = wep.hgClubGeo
	if g then return g end
	if not wep.WorldPos or not wep.LocalMuzzlePos then return end
	local p, a = LocalToWorld(wep.WorldPos, wep.WorldAng + (wep.WorldAng2 or angle_zero), vector_origin, angle_zero)
	a:RotateAroundAxis(a:Forward(), 180)
	p, a = LocalToWorld(wep.LocalMuzzlePos, wep.LocalMuzzleAng or angle_zero, p, a)
	local two, d = C.Two(wep), a:Forward()
	p = p - d * (SHORT[wep.hgTwinOf or wep:GetClass()] or 0)
	-- (a few have no muzzle written down)
	if p.x ~= p.x or p.x < 2 or p.x > 80 or d.x < 0.8 then p, d = Vector(two and 24 or 6.5, 0, -2), Vector(1, 0, 0) end
	local len = p.x
	g = { cp = p, ca = d:AngleEx(Vector(0, 0, 1)), len = len, two = two and len > 13 }
	g.ip, g.ia = WorldToLocal(vector_origin, angle_zero, g.cp, g.ca)
	-- where each hand has it, from the muzzle back
	if g.two then g.L, g.R, g.off, g.thick = 3, math.min(9.4, len * 0.6), 0.2, 0.8
	else g.R, g.off, g.thick = math.Clamp(len * 0.36, 1.9, 2.6), 0.3, 0.75 end
	-- about where it balances: it turns over that
	g.mid = Vector(-len * (g.two and 0.72 or 0.6), 0, 0.6)
	wep.hgClubGeo = g
	return g
end

-- the barrel at a moment of the turn (between the two ways of holding it)
local function Flight(st, g, t)
	local k, high, round = hg.ItemMoves.At(PATH[st.two], t)
	if not st.on then k, round = 1 - k, 1 - round end
	local ang = Turned(st.Aa, st.axis, st.deg * round)
	local a, b = LocalToWorld(g.mid, angle_zero, st.Ap, st.Aa), LocalToWorld(g.mid, angle_zero, st.Bp, st.Ba)
	local T = TURN[st.two]
	local fly = math.sin(math.Clamp((t - T.rel * 0.5) / (T.catch - T.rel * 0.5), 0, 1) * math.pi)
	-- (a long one needs the room in front of the face)
	local at = LerpVector(k, a, b) + vector_up * high + st.f * (fly * (st.two and 7 or 1.5))
	local off = Vector(g.mid)
	off:Rotate(ang)
	return at - off, ang
end

-- (sh_worldmodel.lua: PosAngChanges.) The gun itself; the hands go to where it is
function C.Place(wep, ply, pos, ang)
	if IsValid(ply.FakeRagdoll) or not wep.fuckingfuckpos then wep.hgClubSt = nil return pos, ang end
	local st = State(wep, ply)
	if not st then return pos, ang end
	-- (asked for more than once a frame, and the eyes go with the bent back in between: the hands would miss it)
	if st.placed == FrameNumber() then return st.gp, st.ga end
	local g = Barrel(wep)
	if not g then return pos, ang end
	local look = ply:EyeAngles()
	local f, r, u = look:Forward(), look:Right(), look:Up()
	local p, eye = st.pose, wep.fuckingfuckpos
	local U = f * p[4] + r * p[5] + u * p[6]
	U:Normalize()
	-- the side that strikes
	local S = U:Cross(r)
	if S:LengthSqr() < 0.001 then S = Vector(f) end
	S:Normalize()
	local roll = math.rad(p[7])
	S = S * math.cos(roll) + S:Cross(U) * math.sin(roll)
	local hold = eye + f * p[1] + r * p[2] + u * p[3]
	-- never further away than the arms are long: else it would float in front of the fist
	if st.sR then
		local yaw, base = Angle(0, look.y, 0), ply:GetPos()
		for _ = 1, 2 do
			for _, o in ipairs({ { st.sR, 0 }, g.two and st.sL and { st.sL, g.R - g.L } or nil }) do
				local from = LocalToWorld(o[1], angle_zero, base, yaw) + U * o[2]
				local d = hold - from
				local l = d:Length()
				if l > 23.2 then hold = from + d * (23.2 / l) end
			end
		end
	end
	st.f = f
	st.Bp, st.Ba = hold - U * g.R - S * g.off, (U * -1):AngleEx(S)
	local T = TURN[st.two]
	local one = not g.two
	if st.on then
		if st.cap or st.t > 0.1 then if one or st.t > T.rel then wep.setlhik = false end end
		if st.t >= T.len then
			st.Cp, st.Ca = st.Bp, st.Ba
			st.placed, st.gp, st.ga = FrameNumber(), LocalToWorld(g.ip, g.ia, st.Cp, st.Ca)
			return st.gp, st.ga
		end
	elseif st.t < T.catch then wep.setlhik = false end
	st.Ap, st.Aa = LocalToWorld(g.cp, g.ca, pos, ang)
	-- (over sideways: the muzzle goes by in front, the grip comes round to the top)
	st.axis, st.deg = Between(st.Aa, st.Ba, st.axis or Vector(-0.7, 0, -0.7))
	st.Cp, st.Ca = Flight(st, g, st.t)
	st.placed, st.gp, st.ga = FrameNumber(), LocalToWorld(g.ip, g.ia, st.Cp, st.Ca)
	return st.gp, st.ga
end

-- a fist round the barrel d from its end: the wrist, and how the hand lies. It sits on the gun and does not slide
-- round it; only a little of it goes to where the arm comes from
local function FistAt(side, g, p, a, d, shoulder)
	local U, S = a:Forward() * -1, a:Up()
	local at = p + U * d + S * g.off
	local arm = (at - shoulder):GetNormalized()
	local b = arm - U * arm:Dot(U)
	local turn = 0
	if b:LengthSqr() > 0.01 then
		local much = math.min(b:Length() * 1.6, 1)
		b:Normalize()
		turn = 0.6 * much * math.sin(math.atan2(U:Dot(S:Cross(b)), S:Dot(b)))
	end
	local fingers = S * math.cos(turn) + U:Cross(S) * math.sin(turn) + U * math.Clamp(arm:Dot(U) * 0.45, -0.35, 0.35)
	fingers:Normalize()
	local palm = U:Cross(fingers) * (side == "R" and 1 or -1)
	palm:Normalize()
	local H = hg.FracHands
	local ang = H.PalmAngle(fingers, palm)
	return H.WristFor(at - palm * g.thick, ang), ang
end

local function Put(ent, side, pos, ang, bend, w)
	if w <= 0 then return end
	if w < 1 then
		local m = BoneOf(ent, side .. "_Hand")
		if not m then return end
		pos, ang = LerpVector(w, m:GetTranslation(), pos), Slerp(w, m:GetAngles(), ang)
	end
	hg.LimpKit.PutArm(ent, side, pos, ang, bend, 1)
end

-- one hand on the barrel, or on its way there and back
local function Grip(ent, side, st, g, bend)
	local H, T, t = hg.FracHands, TURN[st.two], st.t
	local sm = BoneOf(ent, side .. "_UpperArm")
	if not sm then return end
	local sh, d, rel = sm:GetTranslation(), g[side], g["h" .. side]
	-- where it holds a gun that is held like one
	local function Own(p, a)
		if not rel then
			local m = BoneOf(ent, side .. "_Hand")
			return m:GetTranslation(), m:GetAngles()
		end
		return LocalToWorld(rel[1], rel[2], p, a)
	end
	local function Fist(p, a) return FistAt(side, g, p, a, d, sh) end
	local pos, ang
	local w, shut, open = 1, 1, 0
	if st.on and t >= T.len then pos, ang = Fist(st.Cp, st.Ca)
	else
		local from, to = Own, Fist
		if not st.on then from, to = Fist, Own end
		if t < T.rel then pos, ang = from(st.Cp, st.Ca)
		elseif t >= T.catch then pos, ang = to(st.Cp, st.Ca)
		else
			-- let go of: the hand goes after it, opens, turns over underneath, and is there when it comes down
			local k = Ease((t - T.rel) / (T.catch - T.rel))
			local _, high = hg.ItemMoves.At(HAND[st.two], t)
			local p1, a1 = from(Flight(st, g, T.rel))
			local p2, a2 = to(Flight(st, g, T.catch))
			pos, ang = LerpVector(k, p1, p2) + vector_up * high, Slerp(k, a1, a2)
		end
		open = Ease((t - T.rel + 0.03) / 0.08) * (1 - Ease((t - T.catch + 0.035) / 0.07))
		if st.on then shut = Ease((t - T.rel + 0.04) / 0.06)
		else
			shut = 1 - Ease((t - T.catch + 0.02) / 0.1)
			w = 1 - Ease((t - T.len + 0.16) / 0.16)
		end
	end
	Put(ent, side, pos, ang, bend, w)
	if shut > 0 then
		H.Curl(ent, side, { Lerp(open, -50, -9), Lerp(open, -62, -16), Lerp(open, -42, -10), w = shut, tuck = 0.55 * (1 - open) })
	end
	st.tw = st.tw or { L = {}, R = {} }
	if H.Twist then H.Twist(ent, side, w, st.tw[side]) end
end

-- the free one with a pistol: it hangs, it goes along with the shoulders, and it reaches out in front when the other
-- one goes back
local function Free(ent, ply, st, g, f, r)
	local H, T, t = hg.FracHands, TURN[st.two], st.t
	local sm = BoneOf(ent, "L_UpperArm")
	if not sm then return end
	local sh, p, z = sm:GetTranslation(), st.pose, vector_up
	local high = math.max(Ease(st.up), Ease(st.load) * (0.35 + 0.45 * st.drawn))
	local out = CurTime() - ply:GetActiveWeapon():GetNWFloat("hgClubOut", 0)
	if out < 1 then high = 1 - Ease(out / 0.16) end
	high = Lerp(1 - math.exp(-FrameTime() * 16), st.high or high, high)
	st.high = high
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local fy, ry = yaw:Forward(), yaw:Right()
	local tw = (p[9] + 3) * 0.16
	local step = math.sin(st.step) * st.run
	local low = sh + fy * (4.5 - tw - 3.5 * step) - ry * (3 + math.abs(tw) * 0.8) - z * (19.6 - math.abs(tw) * 1.1 - 2.5 * st.run)
	local lowA = H.PalmAngle(fy * (0.45 + 0.25 * st.run) - z * 0.85 + ry * 0.12, ry * 0.92 - fy * 0.3)
	local far = sh + f * 18 + r * 1.5 + z * 1
	local farA = H.PalmAngle(f * 0.85 + z * 0.4 + r * 0.2, f * 0.45 - z * 0.75 + r * 0.3)
	local pos, ang = LerpVector(high, low, far), Slerp(high, lowA, farA)
	local w = 1
	if st.on then
		-- off the gun and down
		local k = Ease(t / 0.42)
		if k < 1 and st.wasL then
			local a, b = LocalToWorld(st.wasL[1], st.wasL[2], ply:EyePos(), yaw)
			pos, ang = LerpVector(k, a, pos) - ry * (2.5 * math.sin(k * math.pi)), Slerp(k, b, ang)
		end
	else
		-- and back to it once it was caught
		local k = Ease((t - T.catch + 0.12) / 0.3)
		if k > 0 and g.hL then
			local a, b = LocalToWorld(g.hL[1], g.hL[2], st.Cp, st.Ca)
			pos, ang = LerpVector(k, pos, a), Slerp(k, ang, b)
		end
		w = 1 - Ease((t - T.len + 0.14) / 0.14)
	end
	Put(ent, "L", pos, ang, LerpVector(high, fy * -0.75 - ry * 0.55, ry * -0.7 - z * 0.7), w)
	local cw = st.on and Ease(t / 0.25) or w * (1 - Ease((t - T.catch) / 0.2))
	H.Curl(ent, "L", { Lerp(high, -20, -8), Lerp(high, -28, -12), Lerp(high, -18, -8), w = cw })
	st.tw = st.tw or { L = {}, R = {} }
	if H.Twist then H.Twist(ent, "L", w, st.tw.L) end
end

function C.Arms(ent, ply, wep)
	if ent ~= ply or not IsValid(wep) or not wep.hgClubSt or not wep.ishgweapon or not hg.LimpKit or not hg.FracHands then return end
	local st, g = wep.hgClubSt, wep.hgClubGeo
	if not g or not st.Cp or not st.pose or st.frame ~= FrameNumber() then return end
	local look = ply:EyeAngles()
	local f, r, u = look:Forward(), look:Right(), look:Up()
	local base, yaw = ply:GetPos(), Angle(0, look.y, 0)
	local rm, lm = BoneOf(ent, "R_UpperArm"), BoneOf(ent, "L_UpperArm")
	if not rm or not lm then return end
	-- (for the next frame: how far the hands get)
	st.sR = WorldToLocal(rm:GetTranslation(), angle_zero, base, yaw)
	st.sL = WorldToLocal(lm:GetTranslation(), angle_zero, base, yaw)
	-- how both hands have it as a gun, taken while they still do
	if st.on and not st.cap and st.t < 0.1 then
		st.cap = true
		local a, b = BoneOf(ent, "R_Hand"), BoneOf(ent, "L_Hand")
		if a and b then
			local p, q = WorldToLocal(a:GetTranslation(), a:GetAngles(), st.Cp, st.Ca)
			if p:Length() < g.len + 14 then g.hR = { p, q } end
			p, q = WorldToLocal(b:GetTranslation(), b:GetAngles(), st.Cp, st.Ca)
			g.hL = p:Length() < g.len + 16 and { p, q } or nil
			p, q = WorldToLocal(b:GetTranslation(), b:GetAngles(), ply:EyePos(), yaw)
			st.wasL = { p, q }
		end
	end
	local high = math.max(Ease(st.up), Ease(st.load) * 0.8)
	Grip(ent, "R", st, g, r * 0.85 - u * Lerp(high, 0.8, 0.05) - f * 0.2 * high)
	if not hg.CanUseLeftHand(ply) then return end
	if g.two then Grip(ent, "L", st, g, r * -0.75 - u * Lerp(high, 0.75, 0.2)) return end
	if ply.hgSmoke then return end
	Free(ent, ply, st, g, f, r)
end

-- the body behind it, for hg.BodyDip (cl_item_hands.lua)
function C.Moving(ply, wep)
	local st = IsValid(wep) and wep.hgClubSt
	return st and st.pose and CurTime() - st.tick < 0.2 and not IsValid(ply.FakeRagdoll)
end
function C.Body(wep)
	local st = wep.hgClubSt
	if not st or not st.pose then return 0, 0, 0 end
	local p, T, t = st.pose, TURN[st.two], st.t
	local w = Ease(t / T.len)
	if not st.on then w = 1 - w end
	-- the knees give the throw its push, and take it up again
	local dip = 0
	if t < T.len then
		dip = math.sin(math.Clamp(t / T.rel, 0, 1) * math.pi) * 0.7 + math.sin(math.Clamp((t - T.catch + 0.03) / (T.len - T.catch), 0, 1) * math.pi) * 1.1
		dip = dip * (st.two and 1.5 or 1)
	end
	return p[8] * w + dip * 1.2, p[9] * w, p[10] * w + dip, 0, p[11] * w
end
-- what the buttons do, for a moment after it was turned round
local shown, last, since = 0, false, 0
hook.Add("HUDPaint", "hg_gun_club", function()
	local me, K = LocalPlayer(), hg.Kit
	if not IsValid(me) or not K then return end
	local wep = me:GetActiveWeapon()
	local on = C.On(wep) and me:Alive()
	if on ~= last then last, since = on, CurTime() end
	shown = math.Approach(shown, on and CurTime() - since < 4 and hg.Tip("weapon") and 1 or 0, FrameTime() * 5)
	if shown <= 0 then return end
	local a = 255 * K.InOut(shown)
	local y = ScrH() * 0.8 + K.U(20) * (1 - K.Out(shown))
	surface.SetFont("FracK_Text")
	local items = { { "LMB", "hit, hold it to strike harder" }, { "RMB", "raise, then LMB throws" }, { "MMB", "back" } }
	local wide = 0
	for _, i in ipairs(items) do i[3] = surface.GetTextSize(i[2]) wide = wide + K.U(62) + i[3] + K.U(24) end
	local x = ScrW() / 2 - wide / 2
	K.Grad("l", ScrW() / 2, y - K.U(18), wide / 2 + K.U(40), K.U(54), 0, 0, 0, a * 0.5)
	K.Grad("r", ScrW() / 2 - wide / 2 - K.U(40), y - K.U(18), wide / 2 + K.U(40), K.U(54), 0, 0, 0, a * 0.5)
	for _, i in ipairs(items) do
		K.Key(x, y - K.U(6), i[1], a, true)
		K.Text(i[2], "FracK_Text", x + K.U(62), y + K.U(8), Color(236, 228, 214, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		x = x + K.U(62) + i[3] + K.U(24)
	end
end)
