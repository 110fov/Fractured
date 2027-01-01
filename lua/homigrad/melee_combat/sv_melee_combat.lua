-- Melee combat, server part: block tiers, parries, clashes, effects and kick catching.
-- See sh_melee_combat.lua for how it all works and the tuning values.

hg.MeleeCombat = hg.MeleeCombat or {}
local MC = hg.MeleeCombat

util.AddNetworkString("hg_meleefx")

local hg_melee_debug = CreateConVar("hg_melee_debug", "0", FCVAR_NONE, "Print how every melee block was decided", 0, 1)

-- ── effects (particles and weapon recoil are done by cl_melee_combat.lua) ───────

-- stumbles: 0 nobody, 1 the blocker, 2 the attacker steps back out of balance
function MC.Fx(tier, pos, normal, blockerMat, attackerMat, blockerWep, attackerWep, stumbles)
	net.Start("hg_meleefx", true)
		net.WriteVector(pos)
		net.WriteNormal(normal)
		net.WriteUInt(MC.TIER[tier] or 1, 3)
		net.WriteUInt(MC.MAT[blockerMat] or MC.MAT.flesh, 3)
		net.WriteUInt(MC.MAT[attackerMat] or MC.MAT.flesh, 3)
		net.WriteEntity(IsValid(blockerWep) and blockerWep or NULL)
		net.WriteEntity(IsValid(attackerWep) and attackerWep or NULL)
		net.WriteUInt(stumbles or 0, 2)
	net.SendPVS(pos)
end

-- A step or two backwards, on the feet: three pushes that get weaker, so the legs walk it
-- off. The body's part of it is drawn by the clients (cl_item_hands.lua: BodyDip)
function MC.StumbleBack(ply, from, power)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:InVehicle() then return false end
	if not ply:OnGround() or (ply.hgStumbledAt or 0) > CurTime() - 0.7 or hg.StaysUp(ply) then return false end
	ply.hgStumbledAt = CurTime()
	local dir = ply:GetPos() - from
	dir.z = 0
	if dir:LengthSqr() < 1 then dir = -ply:GetForward() end
	dir:Normalize()
	for i = 0, 2 do
		timer.Simple(i * 0.1, function()
			if not IsValid(ply) or not ply:Alive() or IsValid(ply.FakeRagdoll) or not ply:OnGround() then return end
			ply:SetVelocity(dir * (power or 1) * (190 - i * 50))
		end)
	end
	return true
end
-- roughly where the blocking weapon is: in front of the blocker's face
local function guardPos(ply)
	local pos, aim = hg.eye(ply)
	pos = pos or ply:EyePos()
	aim = aim or ply:GetAimVector()
	return pos + aim * 18 - vector_up * 6
end

-- ── stagger: cut the attacker's swing short and stop them swinging again for a moment ──

function MC.Stagger(ply, wep, time)
	if hg.StaysUp(ply) then time = time * 0.5 end
	if IsValid(wep) then
		if wep.SetInAttack and wep.GetInAttack and wep:GetInAttack() then
			wep:SetInAttack(false)
			-- reset the swing bookkeeping next tick (the swing code is still using it this tick)
			timer.Simple(0, function()
				if not IsValid(wep) then return end
				wep.HitEnts = nil
				wep.FirstAttackTick = false
				wep.AttackHitPlayed = false
			end)
		end

		if wep.SetLastAttack and wep.SetAttackWait then
			wep:SetLastAttack(CurTime())
			wep:SetAttackWait(time)
		end

		if wep.SetNextPrimaryFire then
			wep:SetNextPrimaryFire(CurTime() + time)
		end
	end

	if IsValid(ply) and ply:IsPlayer() then
		ply:ViewPunch(Angle(-6, math.Rand(-5, 5), math.Rand(-6, 6)))
	end
end

-- ── block resolution ────────────────────────────────────────────────────────────

-- how hard this hit pushes on the guard; a charged swing pushes harder
local function chargeMul(wep)
	return IsValid(wep) and wep.hgSwing and wep.GetInAttack and wep:GetInAttack() and wep.hgSwing.dmg or 1
end

local function hitForce(wep)
	return (MC.SizeForce[MC.GetSize(wep)] or 15) * chargeMul(wep)
end

local KICK = {parry = 2, strong = 4, weak = 9, broken = 11, smash = 14}

--[[ Resolve a hit that a blocking player's guard caught. Returns the damage multiplier (1 = full damage)
	and the tier ("parry" / "strong" / "weak", or "broken" / "smash" when the weapon was too big to block).
	attacker, attackerWep: who swung and with what (attacker may be an NPC)
	victim, victimWep: the blocking player and their weapon (must be blocking and have GetStartedBlocking)
	opts.mul: the attack's damage multiplier so far (scales the stamina cost) ]]
function MC.ResolveBlock(attacker, attackerWep, victim, victimWep, hitPos, opts)
	opts = opts or {}

	local timing, held = MC.GetBlockTier(victimWep)
	local strength = MC.GuardStrength(held)
	local stumbles = 0
	local fails, sizeDiff = MC.GuardFails(attackerWep, victimWep)
	local tier = fails or timing
	local now = CurTime()
	local org = victim.organism
	local stamina = org and org.stamina
	local isFists = MC.IsFists(victimWep)

	local blockerMat = MC.GetMaterial(victimWep)
	local attackerMat = MC.GetMaterial(attackerWep, true)

	-- how much of the hit the guard stops
	local stop = 1
	if tier ~= "parry" then
		if fails then
			stop = (fails == "smash" and MC.SmashStop or MC.BrokenStop)[timing]
		else
			stop = Lerp(strength, MC.WeakStop, MC.StrongStop)
			-- a bigger weapon pushes more of the hit through
			if sizeDiff > 0 then stop = stop * 0.8 end
		end

		-- a tired blocker holds the guard worse
		if stamina and stamina[1] then
			local frac = math.Clamp(stamina[1] / ((stamina.max or 180) * 0.66), 0, 1)
			stop = stop * Lerp(frac, 0.5, 1)
		end

		-- and so does one facing a charged swing
		stop = stop / math.sqrt(math.Clamp(chargeMul(attackerWep), 1, 2.5))
	end
	local dmgMul = math.Clamp(1 - stop, 0, 1)

	-- stamina and guard
	if tier == "parry" then
		if stamina and stamina[1] then
			stamina[1] = math.min(stamina[1] + 8, stamina.max or 180)
		end
		if org then
			org.adrenalineAdd = math.min((org.adrenalineAdd or 0) + 0.15, 4)
		end

		MC.Stagger(attacker, attackerWep, MC.ParryStagger)
		if MC.StumbleBack(attacker, victim:GetPos(), 1) then stumbles = 2 end
	else
		victim.hgGuardedAt = now
		if isFists and victimWep.HandleBlockStamina then
			victimWep:HandleBlockStamina(attacker, hitForce(attackerWep))
		elseif stamina then
			local cost = hitForce(attackerWep) * 0.2 * (fails and 1.4 or Lerp(strength, 1.4, 0.6)) * (opts.mul or 1)
			stamina.subadd = (stamina.subadd or 0) + cost
		end

		-- a weak block (or a guard that couldn't hold) drops the guard for a while; a strong one keeps it up
		if tier ~= "strong" then
			if victimWep.SetLastBlocked then
				-- melee weapons keep the guard down while LastBlocked + 3 > CurTime()
				victimWep:SetLastBlocked(now)
			elseif isFists and victimWep.SetNextSecondaryFire then
				victimWep:SetNextSecondaryFire(now + 1)
				if victimWep.SetBlocking then victimWep:SetBlocking(false) end
			end
		end

		-- too big to hold: the blocker is driven back, and thrown off balance by a smash
		if fails then
			if fails == "smash" then MC.Stagger(victim, victimWep, MC.SmashStagger) end
			if IsValid(attacker) and MC.StumbleBack(victim, attacker:GetPos(), fails == "smash" and 1.15 or 0.8) then stumbles = 1 end
		elseif IsValid(attacker) and math.random() < MC.WeakStumble * (1 - strength) * (0.7 + 0.15 * MC.GetSize(attackerWep)) then
			-- tired arms: it goes through to the body and takes them back a step
			if MC.StumbleBack(victim, attacker:GetPos(), 0.8) then stumbles = 1 end
		end
	end

	-- feedback
	local kick = KICK[tier] or 4
	victim:ViewPunch(Angle(-kick, math.Rand(-kick, kick) * 0.5, 0))
	if tier ~= "parry" and not fails and IsValid(attacker) and attacker:IsPlayer() then
		attacker:ViewPunch(Angle(-2, math.Rand(-2, 2), 0))
	end

	local pos = guardPos(victim)
	if hitPos and hitPos:DistToSqr(pos) < 30 * 30 then pos = (pos + hitPos) * 0.5 end
	local normal = IsValid(attacker) and (attacker:EyePos() - pos):GetNormalized() or victim:GetAimVector()

	MC.ImpactSound(tier, pos, blockerMat, attackerMat, math.max(MC.GetSize(attackerWep), MC.GetSize(victimWep)))
	if victimWep.BlockImpactSound and tier ~= "parry" then
		sound.Play(victimWep.BlockImpactSound, pos, 60, math.random(95, 105), 1)
	end

	MC.Fx(tier, pos, normal, blockerMat, attackerMat, victimWep, attackerWep, stumbles)

	if victimWep.SetLastBlockTime then victimWep:SetLastBlockTime(now) end
	hook.Run("HG_MeleeBlocked", attacker, victim, tier, dmgMul)

	if hg_melee_debug:GetBool() then
		print(string.format("[melee block] %s (size %d, %s) hit %s (size %d, %s): timing %s after %.2f s, result %s, %d%% of the damage goes through, stumble %d",
			IsValid(attackerWep) and attackerWep:GetClass() or "?", MC.GetSize(attackerWep), attackerMat,
			victimWep:GetClass(), MC.GetSize(victimWep, true), blockerMat, timing, held, tier, math.Round(dmgMul * 100), stumbles))
	end

	return dmgMul, tier
end
--[[ A punch (fists) or other attack that isn't a melee trace: is the victim blocking towards the
	attacker? If so resolve it and return the damage multiplier, otherwise 1. ]]
function MC.BlockFromFront(attacker, attackerWep, victim, hitPos, opts)
	if not (IsValid(victim) and victim:IsPlayer()) then return 1 end
	local wep = victim:GetActiveWeapon()
	if not (IsValid(wep) and wep.GetBlocking and wep:GetBlocking() and wep.GetStartedBlocking) then return 1 end

	local toAttacker = attacker:GetPos() - victim:GetPos()
	toAttacker.z = 0
	toAttacker:Normalize()
	local aim = victim:GetAimVector()
	aim.z = 0
	aim:Normalize()
	if aim:Dot(toAttacker) < 0.3 then return 1 end

	return MC.ResolveBlock(attacker, attackerWep, victim, wep, hitPos, opts)
end

-- ── clash ───────────────────────────────────────────────────────────────────────

--[[ Two melee swings meeting: the victim is mid-swing (about to land) and both face each other.
	Both swings stop, nobody takes damage. Returns true when it was a clash. ]]
function MC.TryClash(attacker, attackerWep, victim, victimWep, hitPos)
	if not (IsValid(attacker) and attacker:IsPlayer() and IsValid(victim) and victim:IsPlayer()) then return false end
	if not (IsValid(attackerWep) and IsValid(victimWep)) then return false end
	if MC.IsFists(attackerWep) or MC.IsFists(victimWep) then return false end
	if not (victimWep.GetInAttack and victimWep:GetInAttack() and victimWep.GetLastAttack) then return false end
	if victimWep.GetBlocking and victimWep:GetBlocking() then return false end
	if victimWep:GetLastAttack() - CurTime() > MC.ClashLead then return false end
	if not MC.FacingEachOther(attacker, victim, 0.35) then return false end
	-- a knife doesn't stop a sledgehammer: both swings go on
	if MC.cvBlockSize:GetBool() and math.abs(MC.GetSize(attackerWep) - MC.GetSize(victimWep)) >= 2 then return false end

	local now = CurTime()
	if (attacker.hg_lastClash or 0) > now - 0.3 or (victim.hg_lastClash or 0) > now - 0.3 then return true end
	attacker.hg_lastClash, victim.hg_lastClash = now, now

	MC.Stagger(attacker, attackerWep, MC.ClashStagger)
	MC.Stagger(victim, victimWep, MC.ClashStagger)

	-- push both apart
	local dir = victim:GetPos() - attacker:GetPos()
	dir.z = 0
	dir:Normalize()
	attacker:SetVelocity(-dir * 140)
	victim:SetVelocity(dir * 140)

	local pos = (guardPos(attacker) + guardPos(victim)) * 0.5
	local matA, matB = MC.GetMaterial(victimWep, true), MC.GetMaterial(attackerWep, true)
	MC.ImpactSound("clash", pos, matA, matB, math.max(MC.GetSize(attackerWep), MC.GetSize(victimWep)))

	MC.Fx("clash", pos, -dir, matA, matB, victimWep, attackerWep)
	hook.Run("HG_MeleeClash", attacker, victim)

	return true
end

-- ── kick catch ──────────────────────────────────────────────────────────────────

MC.Holds = MC.Holds or {}

local function canAct(ply)
	return IsValid(ply) and ply:Alive() and not IsValid(ply.FakeRagdoll)
		and not (ply.organism and (ply.organism.otrub or ply.organism.fake))
end

local function setLegPose(kicker, on)
	local thigh = kicker:LookupBone("ValveBiped.Bip01_R_Thigh")
	local calf = kicker:LookupBone("ValveBiped.Bip01_R_Calf")
	if thigh then kicker:ManipulateBoneAngles(thigh, on and MC.LegThighAng or angle_zero) end
	if calf then kicker:ManipulateBoneAngles(calf, on and MC.LegCalfAng or angle_zero) end
end

function MC.StartCatchAttempt(ply)
	if not canAct(ply) then return end

	-- already holding a leg: throw now
	if MC.Holds[ply] then
		MC.ThrowKicker(ply)
		return
	end

	local now = CurTime()
	if (ply.hg_catchCD or 0) > now then return end

	local stamina = ply.organism and ply.organism.stamina
	if stamina and stamina[1] and stamina[1] < MC.CatchStamina * 2 then return end
	if stamina and stamina[1] then stamina[1] = math.max(stamina[1] - MC.CatchStamina, 0) end

	ply.hg_catchUntil = now + MC.CatchWindow
	ply.hg_catchCD = now + MC.CatchCooldown
	ply:DoCustomAnimEvent(PLAYERANIMEVENT_ATTACK_GRENADE, MC.ANIM_CATCH_READY)
end

hook.Add("PlayerButtonDown", "hg_kickcatch_input", function(ply, button)
	if button == MC.CatchButton then MC.StartCatchAttempt(ply) end
end)

--[[ Called by the kick (MFHit) when it hits something. Returns true when the victim caught the kick,
	in which case the kick does nothing else. ]]
function MC.TryCatchKick(kicker, ent, trace)
	if not (IsValid(ent) and ent:IsPlayer() and ent ~= kicker) then return false end
	-- with the fists up in time the leg is caught as well, no button needed for it
	local fists = false
	if (ent.hg_catchUntil or 0) < CurTime() then
		local wep = ent:GetActiveWeapon()
		if not (IsValid(wep) and MC.IsFists(wep) and wep.GetBlocking and wep:GetBlocking() and wep.GetStartedBlocking) then return false end
		local up = CurTime() - wep:GetStartedBlocking()
		if up > MC.FistCatch and math.random() > MC.FistCatchLate then return false end
		fists = true
	end
	if not canAct(ent) or not canAct(kicker) then return false end
	if MC.Holds[ent] or MC.GetCaughtBy(kicker) then return false end

	-- the catcher has to face the kick
	local toKicker = kicker:GetPos() - ent:GetPos()
	toKicker.z = 0
	toKicker:Normalize()
	local aim = ent:GetAimVector()
	aim.z = 0
	aim:Normalize()
	if aim:Dot(toKicker) < 0.2 then return false end

	MC.BeginLegHold(ent, kicker, fists)
	return true
end

function MC.BeginLegHold(catcher, kicker, pull)
	local now = CurTime()
	local holdEnd = now + (pull and MC.FistHold or MC.HoldTime)

	catcher.hg_catchUntil = 0
	MC.Holds[catcher] = {kicker = kicker, ends = holdEnd, pull = pull}

	catcher:SetNW2Entity("hg_catchLeg", kicker)
	catcher:SetNW2Float("hg_catchEnd", holdEnd)
	kicker:SetNW2Entity("hg_legCaughtBy", catcher)
	kicker:SetNW2Float("hg_catchEnd", holdEnd)

	setLegPose(kicker, true)

	-- the kicker can't kick again straight away and loses some stamina
	kicker.MFNextKick = math.max(kicker.MFNextKick or 0, holdEnd + 0.5)
	local stamina = kicker.organism and kicker.organism.stamina
	if stamina and stamina[1] then stamina[1] = math.max(stamina[1] - 15, 0) end

	catcher:DoCustomAnimEvent(PLAYERANIMEVENT_ATTACK_GRENADE, MC.ANIM_CATCH_HOLD)
	catcher:ViewPunch(Angle(5, 0, 0))
	kicker:ViewPunch(Angle(-8, 0, math.Rand(-4, 4)))

	local foot = kicker:LookupBone("ValveBiped.Bip01_R_Foot")
	local pos = foot and kicker:GetBonePosition(foot) or kicker:WorldSpaceCenter()
	sound.Play("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", pos, 70, math.random(95, 105), 1)
	sound.Play("weapons/nmrih/items/shove_0" .. math.random(1, 5) .. ".wav", pos, 65, math.random(90, 100), 1)

	hook.Run("HG_KickCaught", catcher, kicker)
end

function MC.ReleaseLeg(catcher)
	local hold = MC.Holds[catcher]
	MC.Holds[catcher] = nil
	if IsValid(catcher) then
		catcher:SetNW2Entity("hg_catchLeg", NULL)
		catcher:SetNW2Float("hg_catchEnd", 0)
	end

	local kicker = hold and hold.kicker
	if IsValid(kicker) then
		kicker:SetNW2Entity("hg_legCaughtBy", NULL)
		kicker:SetNW2Float("hg_catchEnd", 0)
		setLegPose(kicker, false)
	end

	return kicker
end

-- throw the kicker down by the held leg
function MC.ThrowKicker(catcher)
	local pull = MC.Holds[catcher] and MC.Holds[catcher].pull
	local kicker = MC.ReleaseLeg(catcher)
	if not (canAct(catcher) and canAct(kicker)) then return end

	catcher:DoCustomAnimEvent(PLAYERANIMEVENT_ATTACK_GRENADE, MC.ANIM_CATCH_THROW)
	catcher:ViewPunch(Angle(-4, math.Rand(-3, 3), 0))
	sound.Play("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", kicker:WorldSpaceCenter(), 75, math.random(90, 105), 1)

	if kicker.organism then
		kicker.organism.painadd = (kicker.organism.painadd or 0) + 15
	end

	local dir = catcher:GetAimVector()
	dir.z = 0
	dir:Normalize()
	dir = (dir + catcher:GetRight() * 0.6 + Vector(0, 0, 0.25)):GetNormalized()

	if pull then kicker.hgNoStumble = CurTime() + 1.5 end
	hg.Fake(kicker, nil, nil, pull)

	timer.Simple(0, function()
		if not IsValid(kicker) then return end
		local rag = kicker.FakeRagdoll
		if IsValid(rag) and pull and IsValid(catcher) then
			-- drawn in by the foot: the legs come up and towards them, the seat drops
			local to = catcher:GetPos() - kicker:GetPos()
			to.z = 0
			to:Normalize()
			for i = 0, rag:GetPhysicsObjectCount() - 1 do
				local phys = rag:GetPhysicsObjectNum(i)
				local bone = rag:GetBoneName(rag:TranslatePhysBoneToBone(i)) or ""
				local v
				if bone:find("R_Calf") or bone:find("R_Foot") then v = to * 330 + vector_up * 170
				elseif bone:find("Thigh") or bone:find("Calf") or bone:find("Foot") then v = to * 190 + vector_up * 40
				elseif bone:find("Pelvis") then v = to * 130 - vector_up * 60
				else v = to * 10 - vector_up * 50 end
				phys:Wake()
				phys:SetVelocity(v)
			end
		elseif IsValid(rag) then
			local phys = rag:GetPhysicsObject()
			if IsValid(phys) then
				phys:ApplyForceCenter(dir * phys:GetMass() * 300)
				phys:SetVelocity(phys:GetVelocity() + dir * 220)
			end
		elseif kicker:Alive() then
			kicker:SetVelocity(dir * 300)
		end
	end)

	hook.Run("HG_KickCatchThrow", catcher, kicker)
end

hook.Add("Think", "hg_kickcatch_hold", function()
	if next(MC.Holds) == nil then return end
	local now = CurTime()

	for catcher, hold in pairs(MC.Holds) do
		local kicker = hold.kicker
		if not (canAct(catcher) and canAct(kicker)) or catcher:GetPos():DistToSqr(kicker:GetPos()) > MC.HoldMaxDist * MC.HoldMaxDist then
			MC.ReleaseLeg(catcher)
		elseif hold.ends <= now then
			MC.ThrowKicker(catcher)
		end
	end
end)

local function clearPlayer(ply)
	if MC.Holds[ply] then MC.ReleaseLeg(ply) end
	local catcher = ply:GetNW2Entity("hg_legCaughtBy")
	if IsValid(catcher) and MC.Holds[catcher] then MC.ReleaseLeg(catcher) end
	ply.hg_catchUntil = 0
end

hook.Add("PlayerDeath", "hg_kickcatch_clear", clearPlayer)
hook.Add("PlayerSpawn", "hg_kickcatch_clear", clearPlayer)
hook.Add("PlayerDisconnected", "hg_kickcatch_clear", clearPlayer)
