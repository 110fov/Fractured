-- A gun as a club. The middle mouse button turns it round in the hands: a pistol is held by its slide and the grip
-- comes down like a hammer, a long gun is held by the barrel with both hands and the stock is swung like a bat.
--   LMB            hits (one way, then the other)
--   RMB held       it goes up over the head, and LMB lets it fly. Straight to where they look, it finds nobody by itself
--   MMB or reload  back to shooting
-- What is thrown is the weapon itself, with whatever is in it, and it can be picked up again.
--   hg.GunClub.On(wep)   is it held like that right now?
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

-- seconds: when it hits, how long it takes, when the next one may start
C.TIME = {
	[false] = { hit = 0.2, len = 0.6, next = 0.58, reach = 60 },
	[true] = { hit = 0.3, len = 0.86, next = 0.84, reach = 76 },
}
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

	function C.Set(ply, wep, on)
		if not IsValid(wep) or wep:GetNWBool("hgClub", false) == on then return end
		wep:SetNWBool("hgClub", on)
		wep:SetNWFloat("hgClubUp", 0)
		wep:SetNWFloat("hgClubOut", 0)
		wep.hgClubHit, wep.hgClubWant, wep.hgClubNext = nil, nil, CurTime() + 0.35
		if IsValid(ply) then
			wep:SetNWBool("aiming", false)
			ply:EmitSound("weapons/universal/uni_ads_in_0" .. math.random(6) .. ".wav", 55, math.random(94, 104))
		end
	end

	hook.Add("PlayerButtonDown", "hg_gun_club", function(ply, button)
		if button ~= MOUSE_MIDDLE then return end
		local wep = ply:GetActiveWeapon()
		if not IsValid(wep) or not wep.ishgweapon or not wep.IsPistolHoldType then return end
		-- the same button lifts somebody up, and opens the powers in Beatdown
		if IsValid(ply:GetNWEntity("hgSlamWho")) or hg.InBeatdown and hg.InBeatdown() then return end
		if (ply.hgClubPress or 0) > CurTime() or not Can(ply, wep) then return end
		if wep:GetNWFloat("hgClubOut", 0) > 0 or (wep.hgClubEnd or 0) > CurTime() then return end
		ply.hgClubPress = CurTime() + 0.3
		C.Set(ply, wep, not C.On(wep))
	end)

	-- nothing else hears of these buttons meanwhile, no sights, no trigger, no reload (every gun has its own)
	hook.Add("StartCommand", "hg_gun_club", function(ply, cmd)
		local wep = ply:GetActiveWeapon()
		if not C.On(wep) then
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

	local function Hurt(ply, ent, tr, dmg, push, weight)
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
		ent:TakeDamageInfo(d)
		if hg.MeleeImpactFeedback then hg.MeleeImpactFeedback(ply, ent, tr.HitPos, tr.Normal, dmg, DMG_CLUB, weight, tr) end
		local phys = ent:GetPhysicsObject()
		if IsValid(phys) and not ent:IsPlayer() then phys:ApplyForceOffset(tr.Normal * push * 60, tr.HitPos) end
	end

	-- true: it has hit something
	local function Strike(ply, wep)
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
		local org = ply.organism
		if org then
			if org.superfighter then dmg = dmg * 3 end
			dmg = dmg * (1 - 0.35 * math.Clamp(org.rarm or 0, 0, 1))
			local s = org.stamina
			if s and s[1] then dmg = dmg * math.Clamp(0.55 + s[1] / 130, 0.6, 1) end
		end
		if Person(ent) then
			ply:EmitSound("weapons/tfa/melee_hit_world" .. math.random(1, 3) .. ".wav", 66, two and 92 or 104)
		else
			ply:EmitSound("physics/metal/weapon_impact_hard" .. math.random(1, 3) .. ".wav", 68, two and 90 or 106)
			if tr.HitWorld then util.Decal("Impact.Concrete", tr.HitPos + tr.HitNormal, tr.HitPos - tr.HitNormal) end
		end
		if IsValid(ent) or ent:IsWorld() then Hurt(ply, ent, tr, dmg, two and 160 or 80, two and 1.5 or 1) end
		-- (it stops dead in the hands)
		ply:ViewPunch(two and Angle(-3, 2.4, 1) or Angle(-2, 1, 0.6))
		return true
	end

	local flying = {}
	C.flying = flying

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
			if fast < 260 and now - o.at > 0.15 then flying[wep] = nil continue end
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
			if not IsValid(ent) or ent:IsWeapon() then continue end
			flying[wep] = nil
			tr.Normal = dir
			local k = math.Clamp(fast / math.max(o.speed, 1), 0.3, 1.1)
			local victim = ent:IsPlayer() and ent or hg.RagdollOwner and hg.RagdollOwner(ent) or nil
			Hurt(o.by, ent, tr, o.dmg * k, o.two and 170 or 90, o.two and 1.4 or 1)
			if Person(ent) then
				wep:EmitSound("weapons/tfa/melee_hit_world" .. math.random(1, 3) .. ".wav", 70, o.two and 90 or 104)
				if hg.WeaponBlood then hg.WeaponBlood(wep, 0.06) end
				-- on the head it puts them down
				if IsValid(victim) and victim:IsPlayer() and victim:Alive() and not IsValid(victim.FakeRagdoll) and hg.Fake then
					local b = victim:LookupBone(B .. "Head1")
					local head = b and victim:GetBonePosition(b)
					if head and head:DistToSqr(tr.HitPos) < 12 * 12 then hg.Fake(victim) end
				end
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
		local T, two = C.TIME[C.Two(wep)], C.Two(wep)
		local rate = wep.hgClubRate or 1
		-- the blow that is on its way
		local hit = wep.hgClubHit
		if hit then
			local t = (now - hit) * rate
			if t >= T.hit - 0.03 and Strike(ply, wep) or t > T.hit + 0.07 then wep.hgClubHit = nil end
		end
		if (wep.hgClubNext or 0) > now then return end
		local up = wep:GetNWFloat("hgClubUp", 0)
		if k.up then
			if up <= 0 then
				wep:SetNWFloat("hgClubUp", now)
				ply:EmitSound("weapons/universal/uni_ads_in_0" .. math.random(6) .. ".wav", 50, 90)
			elseif wep.hgClubWant and now - up >= READY then
				wep.hgClubWant = nil
				wep:SetNWFloat("hgClubOut", now)
			end
			return
		elseif up > 0 then
			wep:SetNWFloat("hgClubUp", 0)
			wep.hgClubNext = now + 0.2
			return
		end
		-- (pressed a little too early counts, and held down it goes on)
		local want = wep.hgClubWant and now - wep.hgClubWant < 0.4 or k.hit
		if not want then return end
		wep.hgClubWant = nil
		local org = ply.organism
		local s = org and org.stamina and org.stamina[1] or 180
		rate = C.Rate(wep) * math.Clamp(0.62 + s / 200, 0.7, 1)
		wep.hgClubRate = rate
		wep.hgClubHit, wep.hgClubNext, wep.hgClubEnd = now, now + T.next / rate, now + T.len / rate
		wep.hgClubWay = wep.hgClubWay == 1 and now - (wep.hgClubLast or 0) < 2.5 and 2 or 1
		wep.hgClubLast = now
		wep:SetNWFloat("hgClubRate", rate)
		wep:SetNWInt("hgClubWay", wep.hgClubWay)
		wep:SetNWFloat("hgClubAt", now)
		timer.Simple(T.hit * 0.5 / rate, function()
			if IsValid(ply) and ply:Alive() then ply:EmitSound("weapons/tfa/melee" .. math.random(1, 6) .. ".wav", 62, two and 86 or 104) end
		end)
		if org and org.stamina then org.stamina.subadd = (org.stamina.subadd or 0) + 3 + 1.6 * (wep.weight or 1) end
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
		idle = { 14.5, 6.2, -8, 0.3, -0.12, 0.94, 0, 1, 0, 0, 0 },
		-- over the shoulder and down
		Way({
			{ 0, 14.5, 6.2, -8, 0.3, -0.12, 0.94, 0, 1, 0, 0, 0 },
			{ 0.12, 5.5, 9.5, 0, -0.5, 0.2, 0.84, 0, -5, -14, 0.4, 2 },
			{ 0.2, 17, 2.5, -2.5, 0.76, -0.2, 0.6, 0, 9, 7, 1.2, 5 },
			{ 0.28, 16.5, -2.5, -10.5, 0.86, -0.42, -0.22, 0, 14, 16, 1.8, 5 },
			{ 0.42, 13.5, 2, -11.5, 0.62, -0.3, 0.6, 0, 6, 7, 0.8, 2 },
			{ 0.6, 14.5, 6.2, -8, 0.3, -0.12, 0.94, 0, 1, 0, 0, 0 },
		}),
		-- back again from the left
		Way({
			{ 0, 14.5, 6.2, -8, 0.3, -0.12, 0.94, 0, 1, 0, 0, 0 },
			{ 0.12, 8.5, -3.5, -3.5, -0.2, -0.62, 0.72, 50, 2, 17, 0.6, 0 },
			{ 0.2, 17, 3, -4, 0.84, 0.05, 0.42, 82, 7, -3, 1.2, 3 },
			{ 0.28, 13.5, 11, -7, 0.62, 0.7, 0.2, 80, 7, -15, 1.2, 3 },
			{ 0.42, 13.5, 9, -9, 0.45, 0.3, 0.74, 30, 3, -7, 0.5, 1 },
			{ 0.6, 14.5, 6.2, -8, 0.3, -0.12, 0.94, 0, 1, 0, 0, 0 },
		}),
		-- up over the head, ready to be thrown; and let go of
		ready = { -1, 8, 6.5, -0.62, 0.05, 0.62, 0, -7, -20, 0.6, 0 },
		throw = Way({
			{ 0, -1, 8, 6.5, -0.62, 0.05, 0.62, 0, -7, -20, 0.6, 0 },
			{ 0.05, -2.5, 8.5, 7.5, -0.72, 0.05, 0.5, 0, -10, -25, 0.8, 5 },
			{ 0.15, 17, 4.5, 4, 0.72, -0.05, 0.62, 0, 9, 8, 2, 12 },
			{ 0.3, 19, 0, -8, 0.9, -0.1, -0.2, 0, 16, 18, 2, 12 },
		}),
	},
	-- a long gun
	[true] = {
		idle = { 11.5, 4.5, -9.5, 0.18, 0.34, 0.92, 0, 2, -6, 0.5, 0 },
		-- round from the right like a bat
		Way({
			{ 0, 11.5, 4.5, -9.5, 0.18, 0.34, 0.92, 0, 2, -6, 0.5, 0 },
			{ 0.17, 4.5, 8.5, -4.5, -0.66, 0.44, 0.58, -20, 0, -28, 1.4, 1 },
			{ 0.3, 16, 1.5, -6, 0.86, 0.2, 0.3, -80, 9, 6, 2.6, 9 },
			{ 0.4, 13, -4.5, -8, 0.5, -0.82, 0.12, -86, 9, 27, 2.4, 9 },
			{ 0.58, 11, -1, -10, 0.35, -0.3, 0.8, -40, 5, 12, 1.2, 4 },
			{ 0.86, 11.5, 4.5, -9.5, 0.18, 0.34, 0.92, 0, 2, -6, 0.5, 0 },
		}),
		-- straight down on them
		Way({
			{ 0, 11.5, 4.5, -9.5, 0.18, 0.34, 0.92, 0, 2, -6, 0.5, 0 },
			{ 0.17, 5.5, 4, 3.5, -0.68, 0.12, 0.66, 0, -9, -12, 0.4, 2 },
			{ 0.3, 16.5, 1, -4, 0.8, -0.05, 0.5, 0, 12, 3, 2.4, 9 },
			{ 0.4, 14.5, 0, -13, 0.88, -0.1, -0.3, 0, 22, 6, 4, 9 },
			{ 0.58, 12, 2, -13, 0.6, 0.1, 0.55, 0, 11, 1, 1.8, 4 },
			{ 0.86, 11.5, 4.5, -9.5, 0.18, 0.34, 0.92, 0, 2, -6, 0.5, 0 },
		}),
		ready = { 3.5, 4, 5, -0.76, 0.08, 0.5, 0, -10, -10, 0.8, 0 },
		throw = Way({
			{ 0, 3.5, 4, 5, -0.76, 0.08, 0.5, 0, -10, -10, 0.8, 0 },
			{ 0.05, 2, 4, 6, -0.82, 0.08, 0.42, 0, -14, -13, 1, 6 },
			{ 0.15, 16.5, 2, 2.5, 0.72, 0, 0.62, 0, 11, 4, 2.4, 14 },
			{ 0.3, 17, 0, -9, 0.9, 0, -0.2, 0, 22, 8, 3, 14 },
		}),
	},
}

local function BoneOf(ent, name)
	local b = ent:LookupBone(B .. name)
	return b and ent:GetBoneMatrix(b)
end

-- the shortest turn from one to the other
local function Slerp(k, a, b)
	if k <= 0 then return a elseif k >= 1 then return b end
	local _, rel = WorldToLocal(vector_origin, b, vector_origin, a)
	local f, l, u = rel:Forward(), -rel:Right(), rel:Up()
	local deg = math.deg(math.acos(math.Clamp((f.x + l.y + u.z - 1) / 2, -1, 1)))
	if deg < 0.05 then return b end
	local axis = Vector(l.z - u.y, u.x - f.z, f.y - l.x)
	if axis:LengthSqr() < 0.0001 then axis = f.x > 0 and Vector(1, 0, 0) or u.z > 0 and Vector(0, 0, 1) or Vector(0, 1, 0) end
	axis:Normalize()
	axis:Rotate(a)
	local out = Angle(a.p, a.y, a.r)
	out:RotateAroundAxis(axis, deg * k)
	return out
end

local function Read(way, t)
	local At = hg.ItemMoves.At
	local a, b, c = At(way.hand, t)
	local d, e, f = At(way.axis, t)
	local roll, drop, foot = At(way.more, t)
	local lean, twist = At(way.back, t)
	return { a, b, c, d, e, f, roll, lean, twist, drop, foot }
end
local function Mix(k, a, b)
	local out = {}
	for i = 1, 11 do out[i] = a[i] + (b[i] - a[i]) * k end
	return out
end

-- once a frame: where it is in all that. nil: it is held like a gun
local function State(wep, ply)
	local on = C.On(wep)
	local st = wep.hgClubSt
	if not st then
		if not on then return end
		st = { w = 0, up = 0, at = CurTime(), step = 0, run = 0 }
		wep.hgClubSt = st
	end
	if st.frame == FrameNumber() then return st.w > 0 and st or nil end
	st.frame = FrameNumber()
	local now = CurTime()
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at = now
	st.w = math.Approach(st.w, on and 1 or 0, dt / (on and 0.44 or 0.36))
	if st.w <= 0 and not on then wep.hgClubSt = nil return end
	local W = WAYS[C.Two(wep)]
	local up, out = wep:GetNWFloat("hgClubUp", 0), wep:GetNWFloat("hgClubOut", 0)
	st.up = math.Approach(st.up, (up > 0 or out > 0) and 1 or 0, dt / (up > 0 and READY or 0.24))

	-- just held: with the breath, and with the steps
	local speed = ply:GetVelocity():Length2D()
	st.run = Lerp(1 - math.exp(-dt * 7), st.run, ply:OnGround() and math.Clamp(speed / 230, 0, 1) or 0)
	st.step = st.step + dt * (3 + speed * 0.034)
	local s, c = math.sin(st.step), math.cos(st.step * 2)
	local pose = Mix(0, W.idle, W.idle)
	pose[1] = pose[1] - 2 * st.run + 0.9 * s * st.run
	pose[2] = pose[2] + 0.7 * c * st.run
	pose[3] = pose[3] + 0.18 * math.sin(now * 1.6 + ply:EntIndex()) + (0.8 * c - 0.6) * st.run
	pose[4] = pose[4] + 0.1 * s * st.run
	pose[8] = pose[8] + 3 * st.run

	-- a blow
	local hitAt = wep:GetNWFloat("hgClubAt", 0)
	local t = (now - hitAt) * wep:GetNWFloat("hgClubRate", 1)
	local way = W[wep:GetNWInt("hgClubWay", 1)] or W[1]
	if hitAt > 0 and t >= 0 and t < way.len and on then
		if st.hitAt ~= hitAt then st.hitAt, st.from = hitAt, st.last or pose end
		-- (out of whatever it was doing, and back into the walk)
		pose = Mix(Ease((t - way.len + 0.2) / 0.2), Read(way, t), pose)
		if t < 0.1 then pose = Mix(Ease(t / 0.1), st.from, pose) end
		st.busy = true
	else st.busy = false end

	if st.up > 0 then pose = Mix(Ease(st.up), pose, W.ready) end
	if out > 0 then pose = Mix(Ease(st.up), pose, Read(W.throw, math.min(now - out, W.throw.len))) end
	st.last, st.pose = pose, pose
	return st
end

-- where the barrel is on it, seen from the hand that shoots: how far out it ends, and beside and above that hand
local function Barrel(wep)
	local g = wep.hgClubGeo
	if g then return g end
	if not wep.handPos or not wep.desiredPos then return end
	local _, muzzle = wep:GetTrace(nil, nil, nil, true)
	if not muzzle then return end
	local p = WorldToLocal(muzzle, Angle(), wep.handPos, wep.handAng)
	if p.x ~= p.x or p.x < 2 or p.x > 80 then p = Vector(C.Two(wep) and 24 or 6.5, 0, -2) end
	local two = C.Two(wep)
	g = { y = p.y, z = p.z, two = two and p.x > 11, len = p.x }
	-- where each hand has it
	if two then
		g.R = math.Clamp(p.x - 13, p.x * 0.46, 26)
		g.L = math.min(g.R + 9.5, p.x - 2)
	else g.R = math.max(p.x - 2.4, 2.6) end
	wep.hgClubGeo = g
	return g
end

-- (sh_worldmodel.lua: PosAngChanges.) The gun itself; the hands go to where it is
function C.Place(wep, ply, pos, ang)
	if IsValid(ply.FakeRagdoll) or not wep.fuckingfuckpos then return pos, ang end
	-- (measured while it is still held like a gun)
	local st = State(wep, ply)
	if not st then return pos, ang end
	local g = Barrel(wep)
	if not g then return pos, ang end
	local look = ply:EyeAngles()
	local f, r, u = look:Forward(), look:Right(), look:Up()
	local p = st.pose
	local hold = wep.fuckingfuckpos + f * p[1] + r * p[2] + u * p[3]
	local U = f * p[4] + r * p[5] + u * p[6]
	U:Normalize()
	-- the side that strikes
	local S = U:Cross(r)
	if S:LengthSqr() < 0.001 then S = Vector(f) end
	S:Normalize()
	local roll = math.rad(p[7])
	S = S * math.cos(roll) + S:Cross(U) * math.sin(roll)
	local at = (U * -1):AngleEx(S)
	local off = Vector(g.R, g.y, g.z)
	off:Rotate(at)
	local w = Ease(st.w)
	if C.Two(wep) == false or st.w > 0.5 then wep.setlhik = false end
	st.hold, st.U, st.S = hold, U, S
	if w >= 1 then return hold - off, at end
	-- turned round in the hands: a little up and to the front meanwhile
	local mid = math.sin(w * math.pi)
	return LerpVector(w, pos, hold - off) + f * (2.5 * mid) + u * (1.5 * mid), Slerp(w, ang, at)
end

local function PutArm(ent, side, pos, ang, bend, w)
	if w <= 0 then return end
	if w < 1 then
		local m = BoneOf(ent, side .. "_Hand")
		if not m then return end
		pos, ang = LerpVector(w, m:GetTranslation(), pos), Slerp(w, m:GetAngles(), ang)
	end
	hg.LimpKit.PutArm(ent, side, pos, ang, bend, 1)
end

-- a fist round the barrel. The way the arm comes decides how the hand lies round it
local function Fist(ent, side, wep, g, far, S, w, bend)
	local H = hg.FracHands
	local U = wep.handAng:Forward() * -1
	local at = LocalToWorld(Vector(far, g.y, g.z), angle_zero, wep.handPos, wep.handAng)
	local sh = BoneOf(ent, side .. "_UpperArm")
	if not sh then return end
	local arm = (at - sh:GetTranslation()):GetNormalized()
	local round = arm - U * arm:Dot(U) + S * 0.55
	round = round - U * round:Dot(U)
	if round:LengthSqr() < 0.001 then round = Vector(S) end
	round:Normalize()
	local fingers = (round + arm * 0.55):GetNormalized()
	local palm = U:Cross(fingers) * (side == "R" and 1 or -1)
	palm:Normalize()
	local ang = H.PalmAngle(fingers, palm)
	PutArm(ent, side, H.WristFor(at - palm * 0.7, ang), ang, bend, w)
	local open = math.sin(math.Clamp(w, 0, 1) * math.pi)
	H.Curl(ent, side, { -50 + 34 * open, -62 + 40 * open, -40 + 26 * open, w = math.min(w * 1.6, 1), tuck = 0.5 * w })
end

function C.Arms(ent, ply, wep)
	if ent ~= ply or not IsValid(wep) or not wep.hgClubSt or not wep.ishgweapon or not hg.LimpKit or not hg.FracHands then return end
	local st, g = wep.hgClubSt, wep.hgClubGeo
	if not g or not wep.handPos or st.w <= 0 or not st.S then return end
	local look = ply:EyeAngles()
	local f, r, u = look:Forward(), look:Right(), look:Up()
	local high = Ease(st.up)
	-- the gun turns first, then the hand goes over to the other end
	local w = Ease((st.w - 0.2) / 0.8)
	Fist(ent, "R", wep, g, g.R, st.S, w, r * 0.85 - u * Lerp(high, 0.75, -0.1))
	if not hg.CanUseLeftHand(ply) then return end
	if g.two then
		Fist(ent, "L", wep, g, g.L, st.S, w, r * -0.8 - u * Lerp(high, 0.7, 0))
		return
	end
	-- the free one: up in front of the chest, and it points the way when the other goes back for a throw
	if ply.hgSmoke then return end
	local H = hg.FracHands
	local p = st.pose
	local eye = wep.fuckingfuckpos
	local yaw = Angle(0, look.y, 0)
	local fy, ry = yaw:Forward(), yaw:Right()
	local twist = p[9] * 0.12
	local guard = eye + fy * (8.5 - twist) - ry * (6.5 + math.abs(twist) * 0.5) - vector_up * 12.5
	local gAng = H.PalmAngle(fy * 0.55 + vector_up * 0.75 + ry * 0.3, ry * 0.9 - fy * 0.2)
	local aim = eye + f * 17 - ry * 3.5 - vector_up * 6
	local aAng = H.PalmAngle(f * 0.9 + vector_up * 0.35, ry * 0.35 - vector_up * 0.9)
	if wep:GetNWFloat("hgClubOut", 0) > 0 then high = 1 - Ease((CurTime() - wep:GetNWFloat("hgClubOut", 0)) / 0.14) end
	PutArm(ent, "L", LerpVector(high, guard, aim), Slerp(high, gAng, aAng), ry * -0.85 - vector_up * 0.75, w)
	H.Curl(ent, "L", { Lerp(high, -42, -12), Lerp(high, -54, -16), Lerp(high, -34, -10), w = w })
end

-- the body behind it, for hg.BodyDip (cl_item_hands.lua)
function C.Moving(ply, wep)
	return IsValid(wep) and wep.hgClubSt and wep.hgClubSt.pose and not IsValid(ply.FakeRagdoll)
end
function C.Body(wep)
	local st = wep.hgClubSt
	if not st or not st.pose then return 0, 0, 0 end
	local w, p = Ease(st.w), st.pose
	return p[8] * w, p[9] * w, p[10] * w, 0, p[11] * w
end

-- what the buttons do, for a moment after it was turned round
local shown, last, since = 0, false, 0
hook.Add("HUDPaint", "hg_gun_club", function()
	local me, K = LocalPlayer(), hg.Kit
	if not IsValid(me) or not K then return end
	local wep = me:GetActiveWeapon()
	local on = C.On(wep) and me:Alive()
	if on ~= last then last, since = on, CurTime() end
	shown = math.Approach(shown, on and CurTime() - since < 3.2 and 1 or 0, FrameTime() * 5)
	if shown <= 0 then return end
	local a = 255 * K.InOut(shown)
	local y = ScrH() * 0.8 + K.U(20) * (1 - K.Out(shown))
	surface.SetFont("FracK_Text")
	local items = { { "LMB", "hit" }, { "RMB", "raise, then LMB throws" }, { "MMB", "back" } }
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
