--[[ Fists while ragdolled ("fake") and while stumbling
	On the floor with empty hands:
	  R             raise / lower the fists
	  LMB           jab, cross, hook, overhand; held: the right hook is drawn back
	  LMB + RMB     uppercut
	  RMB           guard
	  middle mouse  push
	  hold CTRL     the mouse buttons are the leg kicks, like with every melee weapon; the
	                fists stay up
	Everything a blow does is done by weapon_hands_sh.lua, the same as standing.

	Whoever is knocked into a stumble with the fists up keeps them up. They go when the
	hands are needed to catch the balance and come back when it is caught, and they go
	for good when it hurts too much: then the hands hold the wound.

	hg_fakepunch 0/1
]]
local cvOn = CreateConVar("hg_fakepunch", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY, FCVAR_REPLICATED}, "Allow punching with R while ragdolled", 0, 1)

local IsValid, CurTime = IsValid, CurTime
local clamp = math.Clamp
local IDLE_LOWER = 15 -- on the floor they come down after this long without a punch
local PAIN = 58 -- that much and nobody keeps a guard up in a stumble

local function Anim(ply, now)
	return IsValid(ply.GetupAnim) or ply:GetNWFloat("InGetup", 0) > now or ply:GetNWFloat("WWE_AnimUntil", 0) > now or ply:GetNWFloat("HG_FallAnimUntil", 0) > now
end

local function Can(ply, now)
	if not cvOn:GetBool() or not ply:Alive() or not IsValid(ply.FakeRagdoll) or Anim(ply, now) then return false end
	local org = ply.organism
	if not org or org.otrub or org.canmove == false or (org.stun or 0) > now then return false end
	if org.rarmamputated and org.larmamputated then return false end
	if ply:GetNetVar("handcuffed", false) or ply.ZC_Neck or ply.suiciding then return false end
	return hg.FistsFree(ply) ~= nil
end

local function SetFakeFists(ply, up)
	local wep = hg.FistsFree(ply)
	if not wep then return end
	local rag = IsValid(ply.FakeRagdoll)
	if up then
		if ply:GetActiveWeapon() ~= wep then ply:SetActiveWeapon(wep) end
		if wep:GetFists() then return end
		wep:SetFists(true)
		wep:SetNextDown(CurTime() + 7)
		wep:SetNextPrimaryFire(CurTime() + 0.3)
		ply.hgFistsUsed = CurTime()
		return
	end
	if wep:GetFists() then
		wep:SetFists(false)
		wep:SetBlocking(false)
		wep:PowerStop()
		wep.hgFistHit = nil
	end
	-- a moment later: the arms are still on their way down
	if rag and ply:GetActiveWeapon() == wep then
		timer.Simple(0.35, function()
			if IsValid(ply) and IsValid(ply.FakeRagdoll) and IsValid(wep) and ply:GetActiveWeapon() == wep and not wep:GetFists() then ply:SetActiveWeapon(NULL) end
		end)
	end
end
hg.SetFakeFists = SetFakeFists

-- too much to go on fighting: the hands are needed on what hurts
local function TooHurt(ply, now)
	local org = ply.organism
	if (org.pain or 0) > PAIN then return true end
	local WH = hg.WoundHold
	local w = WH and WH.Worst and WH.Worst(ply)
	return w ~= nil and not w.blunt and w.power >= 0.75 and now - w.at < 5
end

-- R raises and lowers them
hook.Add("KeyPress", "zc_fakepunch", function(ply, key)
	if key ~= IN_RELOAD or not IsValid(ply.FakeRagdoll) then return end
	local now = CurTime()
	if not Can(ply, now) then return end
	ply.hgFistsBack = nil
	if hg.FakeFists(ply) then SetFakeFists(ply, false) return end
	local st = hg.GetStumbleState and hg.GetStumbleState(ply)
	if st then
		if TooHurt(ply, now) then
			ply:Notify("It hurts too much to get my hands up.", 4, "fists_hurt", 0)
			return
		end
		if st.teeter or st.fall or st.over then return end
	end
	ply.hgFistsFloor = not st
	SetFakeFists(ply, true)
end)

---------------------------------------------------------------------------
-- where the hands are, for the body that has to follow them. Eye space, { forward,
-- outward, up }: a short version of the poses in homigrad/cl_fist_pose.lua
---------------------------------------------------------------------------
local GUARD = { L = { 12, 5, -6 }, R = { 9.5, 5.2, -7.4 } }
local BLOCK = { L = { 9.5, 3.4, -2 }, R = { 7.5, 3.6, -3.4 } }
local COCK, LOW = { 6.6, 8.6, -5.6 }, { 8, 6.2, -11 }
local OUT = { straight = { 21, 1.4, -2.4 }, hook = { 15, 1, -1.4 }, upper = { 13, 1.6, 0 }, push = { 18, 4, -4 } }

-- one hand: its place, and how hard it goes there (0-1: resting, 1: that is the blow)
local function HandAt(wep, side, eye, ang, now)
	local p, hard = GUARD[side], 0
	if wep:GetBlocking() then p, hard = BLOCK[side], 0.25 end
	local start = wep.GetUpperStart and wep:GetUpperStart() or 0
	local kind = wep:GetFistKind()
	if start > 0 and (side == "R" or kind == 2) then p, hard = kind == 1 and LOW or COCK, 0.3 end
	local act = wep.hgFistAct
	if act then
		local t = now - act.at
		if t < act.hit + 0.16 and (act.push or act.right == (side == "R")) then
			if t < act.hit * 0.45 then p, hard = act.kind == "upper" and LOW or COCK, 0.5
			else p, hard = OUT[act.kind], 1 end
		end
	end
	local s = side == "R" and 1 or -1
	return eye + ang:Forward() * p[1] + ang:Right() * (p[2] * s) + ang:Up() * p[3], hard
end

-- for the stumble (autorun/server/hg_stumble.lua): both wrists, or nil if the fists are down
function hg.FistGuard(ply, head)
	local wep = hg.FakeFists(ply)
	if not wep then return end
	local now = CurTime()
	local ang = ply:EyeAngles()
	ang.p, ang.r = clamp(ang.p, -45, 45), 0
	local SA = hg.StumbleArm
	if SA then ang = SA.Turn(ply, ang, 0.8) head = head + SA.Shift(ply, ang) * 0.7 end
	local R, hardR = HandAt(wep, "R", head, ang, now)
	local L, hardL = HandAt(wep, "L", head, ang, now)
	return { ang = ang, R = R, L = L, hardR = hardR, hardL = hardL }
end

-- a blow goes through all of whoever throws it: the shoulder goes in with it
hook.Add("HG_FistThrown", "zc_fakepunch", function(ply, wep, act)
	local rag = ply.FakeRagdoll
	if not IsValid(rag) then return end
	ply.hgFistsUsed = CurTime()
	local aim = ply:GetAimVector()
	local side = act.push and 0 or act.right and 1 or -1
	local much = act.push and 1.5 or (act.kind == "straight" and 1 or 1.5)
	local st = hg.GetStumbleState and hg.GetStumbleState(ply)
	if st then
		local flat = Vector(aim.x, aim.y, 0)
		flat:Normalize()
		st.twistV = st.twistV + side * 120 * much
		-- back with the push, forward after the fist: a wild one costs them their balance
		st.leanV = st.leanV + flat * ((act.push and -0.7 or 0.55) * much)
		st.V = st.V + flat * ((act.push and -28 or 14) * much)
		return
	end
	timer.Simple(act.hit * 0.5, function()
		if not IsValid(ply) or not IsValid(rag) or ply.FakeRagdoll ~= rag then return end
		local BD = hg.realPhysNum
		local chest, hips = rag:GetPhysicsObjectNum(BD(rag, 1)), rag:GetPhysicsObjectNum(0)
		if not IsValid(chest) or not IsValid(hips) then return end
		-- as much back into the hips as goes into the chest: it moves nobody along the floor
		local push = (aim + ply:EyeAngles():Right() * (-side * 0.35)) * (chest:GetMass() * 55 * much)
		chest:ApplyForceCenter(push)
		hips:ApplyForceCenter(-push)
	end)
end)

-- a blow caught on the guard still goes into the legs
hook.Add("HG_MeleeBlocked", "zc_fakepunch", function(attacker, victim, tier)
	local st = IsValid(victim) and hg.GetStumbleState and hg.GetStumbleState(victim)
	if not st or not IsValid(attacker) then return end
	local dir = victim:GetPos() - attacker:GetPos()
	dir.z = 0
	dir:Normalize()
	local k = tier == "strong" and 0.4 or tier == "parry" and 0.15 or 0.8
	st.V, st.leanV = st.V + dir * (60 * k), st.leanV + dir * (1.4 * k)
end)

---------------------------------------------------------------------------
-- every tick: up or down, and on the floor the arms go where the fists are
---------------------------------------------------------------------------
local ARM = { R = 7, L = 5 }
local free = {}
local function Release(rag, side)
	if not IsValid(rag) then return end
	local hand = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, ARM[side]))
	if not IsValid(hand) then return end
	free.secondstoarrive, free.pos, free.angle = 0.01, hand:GetPos(), hand:GetAngles()
	free.maxangular, free.maxangulardamp, free.maxspeed, free.maxspeeddamp, free.teleportdistance = 0, 0, 0, 0, 0
	hand:ComputeShadowControl(free)
	hand:Wake()
end

local function Drop(ply, rag)
	if not ply.hgFistsDrive then return end
	ply.hgFistsDrive = nil
	Release(rag, "R")
	Release(rag, "L")
end

local function Stumbling(ply, st, now)
	ply.hgFistsStum, ply.hgFistsFloor = true, nil
	local up = hg.FakeFists(ply) ~= nil
	-- going over, or a blink before it: they feel it coming
	local lean = st.lean:Length()
	local lost = st.teeter or st.fall or st.over or st.willFall and now > st.endTime - 0.45
	if TooHurt(ply, now) then
		-- hold the wound instead
		if up then SetFakeFists(ply, false) end
		ply.hgFistsBack = nil
	elseif lost or lean > 0.55 then
		ply.hgFistsBad = ply.hgFistsBad or now
		if up and (lost or now - ply.hgFistsBad > 0.12) then
			SetFakeFists(ply, false)
			ply.hgFistsBack = true
		end
		ply.hgFistsGood = nil
	else
		ply.hgFistsBad = nil
		if ply.hgFistsBack and not up and lean < 0.4 then
			ply.hgFistsGood = ply.hgFistsGood or now
			if now - ply.hgFistsGood > 0.3 then
				ply.hgFistsBack, ply.hgFistsGood = nil, nil
				SetFakeFists(ply, true)
			end
		else
			ply.hgFistsGood = nil
		end
	end
end

hook.Add("Think", "zc_fakepunch", function()
	local now = CurTime()
	for _, ply in player.Iterator() do
		local rag = ply.FakeRagdoll
		if not IsValid(rag) then
			if ply.hgFistsDrive then ply.hgFistsDrive = nil end
			continue
		end
		local st = hg.GetStumbleState and hg.GetStumbleState(ply)
		local wep = hg.FakeFists(ply)
		if st then
			Drop(ply, rag)
			if (wep or ply.hgFistsBack) and not Can(ply, now) then
				SetFakeFists(ply, false)
				ply.hgFistsBack = nil
			else
				Stumbling(ply, st, now)
			end
			continue
		end
		if not wep then Drop(ply, rag) continue end

		if not Can(ply, now) then
			SetFakeFists(ply, false)
			continue
		end
		-- knocked down with them up, and it did not become a stumble: they are gone
		if not ply.hgFistsFloor and (ply.hgFistsStum or now - (ply.hgFistsFell or now) > 0.3)
			or now - (ply.hgFistsUsed or now) > IDLE_LOWER then
			SetFakeFists(ply, false)
			continue
		end
		if wep:GetBlocking() or hg.FistKey(ply, IN_DUCK) then ply.hgFistsUsed = now end

		if hg.Motor and hg.Motor.Busy and hg.Motor.Busy(rag, 3) then Drop(ply, rag) continue end
		local head = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, 10))
		if not IsValid(head) then continue end
		ply.hgFistsDrive = true
		local org, ang = ply.organism, ply:EyeAngles()
		for side, num in pairs(ARM) do
			local arm = side == "R" and "rarm" or "larm"
			if not org[arm .. "amputated"] and (org[arm] or 0) < 1 then
				local to, hard = HandAt(wep, side, head:GetPos(), ang, now)
				hg.ShadowControl(rag, num, hard >= 1 and 0.02 or 0.09, nil, nil, nil, to, 260 + 1700 * hard, 90 + 160 * hard)
			end
		end
	end
end)

hook.Add("Fake", "zc_fakepunch", function(ply)
	ply.hgFistsFell, ply.hgFistsFloor, ply.hgFistsStum, ply.hgFistsBad, ply.hgFistsGood, ply.hgFistsBack = CurTime(), nil, nil, nil, nil, nil
	-- the hands were just taken off them; not if they were up
	local wep = ply:GetWeapon("weapon_hands_sh")
	if not IsValid(wep) or not wep.GetFists or not wep:GetFists() then return end
	timer.Simple(0, function()
		if not IsValid(ply) or not IsValid(wep) or not IsValid(ply.FakeRagdoll) then return end
		if IsValid(ply:GetActiveWeapon()) and ply:GetActiveWeapon() ~= wep or not Can(ply, CurTime()) then wep:SetFists(false) return end
		ply:SetActiveWeapon(wep)
	end)
end)

local function Clear(ply)
	ply.hgFistsBack, ply.hgFistsFloor, ply.hgFistsDrive, ply.hgFistKeys = nil, nil, nil, nil
end
hook.Add("PlayerDeath", "zc_fakepunch", Clear)
hook.Add("PlayerSpawn", "zc_fakepunch", Clear)

-- back on their feet: fists that were up stay up, and so do the ones that were only
-- lowered to catch the balance
hook.Add("Fake Up", "zc_fakepunch", function(ply)
	local back = ply.hgFistsBack or hg.FakeFists(ply) ~= nil or hg.FistsOf(ply) and hg.FistsOf(ply):GetFists()
	Clear(ply)
	if not back then return end
	timer.Simple(0, function()
		if not IsValid(ply) or not ply:Alive() or IsValid(ply.FakeRagdoll) then return end
		local wep = hg.FistsOf(ply)
		if wep then wep:SetFists(true) wep:SetNextDown(CurTime() + 7) end
	end)
end)