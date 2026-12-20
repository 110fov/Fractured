--[[ Knockdown stagger.
	When ZCity knocks a standing player down from damage (pain, shock from a
	hit, blood loss), they do not drop on the spot: they stagger first, then
	go down the way they were stumbling. How it plays depends on the damage
	taken in the last moments:
	  * light damage / no hit (blood loss, pain): a long, dazed, wandering
	    stagger with uneven steps
	  * heavy damage: a short, violent stagger, thrown away from the hit
	  * a huge burst: straight down, no stagger
	Unconsciousness, spine/leg loss, stuns, vehicles, water, mid-air and
	every non-damage knockdown (ragdoll key, grabs, chokes, traps, kicks,
	explosions) still ragdoll instantly: only ZCity's damage knockdown paths
	call hg.KnockdownFake.

	hg_knockdown_stagger 0/1   master switch ]]

hg = hg or {}

local NW_ON, NW_VEL = "HG_KDStagger", "HG_KDStaggerVel"

-- The stagger owns the legs on both server and client (prediction): the
-- player still looks around, but walks only where the stagger carries them.
hook.Add("StartCommand", "HG_KnockdownStagger", function(ply, cmd)
	-- runs for every player's every command: the server checks a plain Lua
	-- field (no networked-var lookup) and only staggering players go further
	if SERVER then
		if not ply.hgKDStagger then return end
	elseif not ply:GetNWBool(NW_ON, false) then
		return
	end
	if not ply:Alive() then return end
	local v = ply:GetNWVector(NW_VEL, vector_origin)
	local yaw = Angle(0, cmd:GetViewAngles().y, 0)
	cmd:ClearMovement()
	cmd:ClearButtons()
	cmd:SetForwardMove(v:Dot(yaw:Forward()))
	cmd:SetSideMove(v:Dot(yaw:Right()))
end)

if CLIENT then return end

local cv = ConVarExists("hg_knockdown_stagger") and GetConVar("hg_knockdown_stagger")
	or CreateConVar("hg_knockdown_stagger", "1", FCVAR_ARCHIVE,
		"Stagger on the feet before a damage knockdown: 0 off, 1 on", 0, 1)
-- Master switch shared with hg_stumble.lua (fractured: back ON by default;
-- while off, damage knockdowns just ragdoll on the spot).
local cvEnable = GetConVar("hg_stumble_enable") or CreateConVar("hg_stumble_enable", "1", FCVAR_ARCHIVE,
	"Ragdoll stumbling and the knockdown stagger: 0 off, 1 on", 0, 1)
local cvRagdoll = CreateConVar("hg_knockdown_stagger_ragdoll", "1", FCVAR_ARCHIVE,
	"1: a damage knockdown drops into fake at once and the ragdoll stumbles; 0: the old stagger on the feet first", 0, 1)

local CFG = {
	WINDOW      = 1.5,           -- damage within this many seconds shapes the stagger
	HEAVY_DMG   = 70,            -- damage at which the stagger is at its shortest
	INSTANT_DMG = 140,           -- one burst this big drops the player at once
	LEN_LIGHT   = { 1.6, 2.6 },  -- seconds on the feet with almost no damage
	LEN_HEAVY   = { 0.8, 1.2 },  -- ...with HEAVY_DMG or more (0.35-0.6 was too quick to even see)
	SHOVE       = { 35, 240 },   -- initial throw away from the hit, light..heavy (u/s)
	WALK        = { 60, 28 },    -- lurching walk speed, light..heavy (u/s)
	WANDER      = { 80, 25 },    -- how fast the heading drifts, light..heavy (deg/s)
	TOPPLE      = { 70, 170 },   -- push over the feet when the legs go
	AIR_GRACE   = 0.35,          -- off the ground this long ends the stagger
	COOLDOWN    = 1.0,           -- no second stagger right after one
	REHIT_DOWN  = 0.5,           -- hit again mid-stagger: down within this long
	DAZED_LEN   = 1.3,           -- head hit: stagger lasts longer...
	DAZED_WANDER = 1.8,          -- ...and the heading wanders much more
	LIMP_WALK   = 0.75,          -- leg hit: slower lurch...
	LIMP_SAG    = 0.35,          -- ...dragged toward the hurt leg
}

-- ===== recent damage =====
hook.Add("HomigradDamage", "HG_KnockdownStaggerDmg", function(ply, dmgInfo, hitgroup)
	if not IsValid(ply) or not ply:IsPlayer() or not dmgInfo then return end
	local amt = dmgInfo:GetDamage()
	if not amt or amt <= 0 then return end

	local now = CurTime()
	local kd = ply.hgKDDmg
	if not kd or now - kd.t > CFG.WINDOW then
		kd = { dmg = 0, t = now, best = 0, legDmg = 0 }
		ply.hgKDDmg = kd
	end
	kd.dmg = kd.dmg + amt
	kd.t = now

	-- where it hit shapes the stagger: a leg hit limps to that side,
	-- a head hit leaves them dazed and wandering
	if hitgroup == HITGROUP_HEAD then
		kd.head = true
	elseif (hitgroup == HITGROUP_LEFTLEG or hitgroup == HITGROUP_RIGHTLEG) and amt >= kd.legDmg then
		kd.legDmg = amt
		kd.leg = hitgroup == HITGROUP_RIGHTLEG and 1 or -1
	end

	-- the push direction follows the biggest hit
	if amt >= kd.best then
		kd.best = amt
		local dir = dmgInfo:GetDamageForce()
		if not dir or dir:LengthSqr() < 1 then
			local att = dmgInfo:GetAttacker()
			dir = IsValid(att) and (ply:GetPos() - att:GetPos()) or Vector(0, 0, 0)
		end
		dir = Vector(dir.x, dir.y, 0)
		if dir:LengthSqr() > 0.01 then
			dir:Normalize()
			kd.dir = dir
		end
	end
end)

local function RecentDamage(ply)
	local kd = ply.hgKDDmg
	if kd and CurTime() - kd.t <= CFG.WINDOW then return kd.dmg, kd.dir, kd end
	return 0, nil, nil
end

-- ===== state =====
local staggering = {}

local function SetNW(ply, on, vel)
	ply:SetNWBool(NW_ON, on)
	ply:SetNWVector(NW_VEL, vel or vector_origin)
end

local function Clear(ply)
	if not IsValid(ply) then return end
	if ply.hgKDStagger then
		ply.hgKDStagger = nil
		staggering[ply] = nil
		SetNW(ply, false)
		if ply.SetViewPunchAngles then pcall(ply.SetViewPunchAngles, ply, angle_zero) end
	end
end
hg.ClearKnockdownStagger = Clear

-- Stagger decisions go to the same data log as the wound clutch
-- (garrysmod/data/zc_woundclutch_log.txt), so one test shows both.
local function KLog(ply, msg)
	if not hg.WoundClutchLog or not IsValid(ply) then return end
	local key = msg
	local now = CurTime()
	local seen = ply.hgKDLogT
	-- (messages carry numbers, so the throttle table is emptied now and then
	-- instead of growing for the whole session)
	if not seen or (ply.hgKDLogReset or 0) < now then
		seen = {}
		ply.hgKDLogT = seen
		ply.hgKDLogReset = now + 30
	end
	if (seen[key] or 0) > now then return end
	seen[key] = now + 1
	hg.WoundClutchLog("[stagger] " .. ply:Nick() .. ": " .. msg)
end

-- Standing on something? OnGround() flickers off for a tick when a hit or
-- the hurt flinch nudges the player, which used to cancel the stagger and
-- drop them on the spot. A short trace under the feet is what counts.
local groundTr = { mask = MASK_PLAYERSOLID, mins = Vector(-8, -8, 0), maxs = Vector(8, 8, 4) }
local FEET_UP, FEET_DOWN = Vector(0, 0, 4), Vector(0, 0, 18)
local function OnFeet(ply)
	if ply:OnGround() then return true end
	local pos = ply:GetPos()
	groundTr.start = pos + FEET_UP
	groundTr.endpos = pos - FEET_DOWN
	groundTr.filter = ply
	return util.TraceHull(groundTr).Hit
end

-- returns true, or false and the reason
local function CanStagger(ply)
	local org = ply.organism
	if not org then return false, "no organism" end
	if org.otrub then return false, "unconscious" end
	if org.incapacitated or org.alive == false then return false, "incapacitated" end
	if not org.canmove or not org.canmovehead then return false, "spine damage" end
	if (org.stun or 0) > CurTime() then return false, "already stunned" end
	if org.llegamputated or org.rlegamputated then return false, "leg amputated" end
	if org.choking then return false, "choking" end
	if ply.ZC_Neck then return false, "neck cut runs its own stagger" end
	if (ply.hgKDCooldown or 0) > CurTime() then return false, "cooldown after a stagger" end
	if ply:InVehicle() then return false, "in a vehicle" end
	if ply:GetMoveType() ~= MOVETYPE_WALK then return false, "not walking (movetype " .. ply:GetMoveType() .. ")" end
	if ply:WaterLevel() >= 2 then return false, "in water" end
	if not OnFeet(ply) then return false, "in the air" end
	return true
end

-- push the fresh ragdoll over its feet, the way the body was going
local TOPPLE_BONES = {
	["ValveBiped.Bip01_Head1"] = 1.0,
	["ValveBiped.Bip01_Spine2"] = 0.8,
	["ValveBiped.Bip01_Spine1"] = 0.6,
	["ValveBiped.Bip01_Pelvis"] = 0.25,
	["ValveBiped.Bip01_L_UpperArm"] = 0.65,
	["ValveBiped.Bip01_R_UpperArm"] = 0.65,
}

local function Topple(ply, dir, power)
	timer.Simple(0.05, function()
		local rag = IsValid(ply) and ply.FakeRagdoll
		if not IsValid(rag) then return end
		for bone, m in pairs(TOPPLE_BONES) do
			local b = rag:LookupBone(bone)
			local pb = b and rag:TranslateBoneToPhysBone(b)
			local p = pb and pb >= 0 and rag:GetPhysicsObjectNum(pb)
			if IsValid(p) then
				p:Wake()
				p:AddVelocity(dir * power * m)
			end
		end
	end)
end

-- A stagger started by a heavy impact carries that impact's stun; it starts
-- when the body actually hits the ground, exactly like the original
-- StunPlayer / LightStunPlayer call would have done at the moment of the hit.
local function ApplyPendingStun(ply, st)
	if not st or not IsValid(ply) or not ply:Alive() then return end
	if st.stun and hg.StunPlayer then hg.StunPlayer(ply, st.stun) end
	if st.light and hg.LightStunPlayer then hg.LightStunPlayer(ply, st.light) end
end

-- the legs give out: go down for real
--   launch: velocity to fall with (ragdoll stumble), instead of the old slowdown
local function Finish(ply, launch)
	local st = ply.hgKDStagger
	Clear(ply)
	if not IsValid(ply) or not ply:Alive() then return end
	if IsValid(ply.FakeRagdoll) then ApplyPendingStun(ply, st) return end
	ply.hgKDCooldown = CurTime() + CFG.COOLDOWN
	KLog(ply, launch and "going down stumbling (ragdoll)" or "legs gave out, going down")

	-- fractured: ply:SetVelocity() only lands on the player's next move, after
	-- hg.Fake has already copied the old velocity onto the bones (so every
	-- knockdown ragdoll started at a standstill and never stumbled). The
	-- velocity is handed to the ragdoll directly instead.
	local v = ply:GetVelocity()
	-- launch: hg_stumble.lua steps the legs under this momentum until it falls
	-- otherwise keep only a little of the stagger speed (a full-speed stagger would launch it)
	local want = launch and Vector(launch.x, launch.y, math.min(v.z, 0))
		or Vector(v.x * 0.35, v.y * 0.35, math.min(v.z, 0))
	if hg.SetFakeLaunch then
		hg.SetFakeLaunch(ply, want)
	else
		ply:SetVelocity(want - v) -- hg_stumble.lua missing: the old way
	end

	hg.Fake(ply, nil, st and st.nofree)
	ApplyPendingStun(ply, st)

	-- (no extra topple for a ragdoll stumble: shoving the chest down would end
	-- the leg stepping before it starts)
	if not launch and st and st.lastDir then
		Topple(ply, st.lastDir, st.topple)
	end
end

local function Start(ply, nofree, minHeavy, stunTime, lightTime)
	local dmg, hitDir, kd = RecentDamage(ply)
	local t = math.max(math.Clamp(dmg / CFG.HEAVY_DMG, 0, 1), minHeavy or 0)
	local now = CurTime()
	local dazed = kd and kd.head or false
	local limp = kd and kd.leg or nil

	local heading
	if hitDir then
		heading = hitDir:Angle().y + math.Rand(-20, 20)
	else
		heading = ply:EyeAngles().y + math.Rand(-60, 60)
	end

	local wander = Lerp(t, CFG.WANDER[1], CFG.WANDER[2]) * (dazed and CFG.DAZED_WANDER or 1)
	local st = {
		start = now,
		len = Lerp(t, math.Rand(CFG.LEN_LIGHT[1], CFG.LEN_LIGHT[2]),
			math.Rand(CFG.LEN_HEAVY[1], CFG.LEN_HEAVY[2])) * (dazed and CFG.DAZED_LEN or 1),
		dmg = dmg,
		heavy = t,
		hitDir = hitDir or Angle(0, heading, 0):Forward(),
		shove = Lerp(t, CFG.SHOVE[1], CFG.SHOVE[2]),
		shoveT = now,
		walk = Lerp(t, CFG.WALK[1], CFG.WALK[2]) * (limp and CFG.LIMP_WALK or 1),
		wander = wander,
		topple = Lerp(t, CFG.TOPPLE[1], CFG.TOPPLE[2]),
		heading = heading,
		turn = math.Rand(-1, 1) * wander * 0.5,
		side = (math.random(2) == 1) and 1 or -1,
		limp = limp,      -- 1 right leg hurt, -1 left leg, nil none
		dazed = dazed,
		stepStart = now, stepLen = 0.35, nextStep = now, stepPow = 1,
		nofree = nofree,
		lastT = now,
	}
	st.untilT = now + st.len
	st.stun, st.light = stunTime, lightTime

	-- Stumble in fake: go down at once, carried along the hit / stagger
	-- heading, and let the ragdoll's legs stumble (hg_stumble.lua) instead of
	-- walking around on the feet first.
	if cvRagdoll:GetBool() then
		local push = st.hitDir * st.shove + Angle(0, heading, 0):Forward() * st.walk
		push.z = 0
		local spd = math.Clamp(push:Length(), 90, 200)
		if push:LengthSqr() < 1 then push = Angle(0, heading, 0):Forward() end
		push:Normalize()
		ply.hgKDStagger = st
		KLog(ply, string.format("stumble in fake (damage %.0f, speed %.0f)", dmg, spd))
		Finish(ply, push * spd)
		return
	end

	ply.hgKDStagger = st
	staggering[ply] = true
	SetNW(ply, true)
	KLog(ply, string.format("staggering %.2fs (damage %.0f, violence %.2f%s%s)", st.len, dmg, t,
		limp and (limp > 0 and ", limping right" or ", limping left") or "", dazed and ", dazed" or ""))
	-- (the visible flinch on the hit comes from sh_hurt_flinch.lua)
end

--\\ Called by ZCity's damage knockdown paths instead of hg.Fake.
function hg.KnockdownFake(ply, huyragdoll, no_freemove, force)
	if not cvEnable:GetBool() or not cv:GetBool() or not IsValid(ply) or not ply:IsPlayer()
		or IsValid(huyragdoll) or force then
		return hg.Fake(ply, huyragdoll, no_freemove, force)
	end
	if IsValid(ply.FakeRagdoll) or not ply:Alive() then
		return hg.Fake(ply, huyragdoll, no_freemove, force)
	end

	local st = ply.hgKDStagger
	if st then
		-- already staggering: stay up until the legs give out
		if CurTime() < st.untilT then return end
		return Finish(ply)
	end

	local dmg = RecentDamage(ply)
	local ok, why = CanStagger(ply)
	if dmg >= CFG.INSTANT_DMG then ok, why = false, string.format("%.0f damage at once, straight down", dmg) end
	if not ok then
		KLog(ply, "knockdown without stagger - " .. why)
		return hg.Fake(ply, huyragdoll, no_freemove, force)
	end

	Start(ply, no_freemove)
end

--\\ Heavy bullet impacts (organism sv_input) used to call StunPlayer /
-- LightStunPlayer, which ragdoll on the spot. They now stagger first like any
-- damage knockdown - short and violent, thrown along the hit - and the stun
-- itself is applied when the body goes down.
--   minHeavy: 0..1 floor for how violent the stagger is (impact strength)
function hg.KnockdownStun(ply, stunTime, lightTime, minHeavy)
	local function Instant()
		if stunTime and hg.StunPlayer then hg.StunPlayer(ply, stunTime) end
		if lightTime and hg.LightStunPlayer then hg.LightStunPlayer(ply, lightTime) end
		-- a plain knockdown (hg.ForceDown: seizures) carries no stun
		if not stunTime and not lightTime and IsValid(ply) and ply:IsPlayer()
			and ply:Alive() and not IsValid(ply.FakeRagdoll) then
			hg.Fake(ply)
		end
	end
	if not cvEnable:GetBool() or not cv:GetBool() or not IsValid(ply) or not ply:IsPlayer() or not ply:Alive()
		or IsValid(ply.FakeRagdoll) then
		return Instant()
	end

	local now = CurTime()
	local st = ply.hgKDStagger
	if st then
		-- hit again while already staggering: shoved hard and down sooner
		st.stun = math.max(st.stun or 0, stunTime or 0)
		if st.stun <= 0 then st.stun = nil end
		st.light = math.max(st.light or 0, lightTime or 0)
		if st.light <= 0 then st.light = nil end
		-- (a pain stun, minHeavy 0, just rides along with the current stagger)
		if (minHeavy or 0) > 0 then
			local _, dir = RecentDamage(ply)
			if dir then st.hitDir = dir end
			st.shove = math.max(Lerp(minHeavy, CFG.SHOVE[1], CFG.SHOVE[2]), st.shove * 0.5)
			st.shoveT = now
			st.heavy = math.max(st.heavy, minHeavy)
			st.topple = math.max(st.topple, Lerp(st.heavy, CFG.TOPPLE[1], CFG.TOPPLE[2]))
			st.untilT = math.min(st.untilT, now + CFG.REHIT_DOWN)
		end
		return
	end

	local dmg = RecentDamage(ply)
	local ok, why = CanStagger(ply)
	if dmg >= CFG.INSTANT_DMG then ok, why = false, string.format("%.0f damage at once, straight down", dmg) end
	if not ok then
		KLog(ply, "stun knockdown without stagger - " .. why)
		return Instant()
	end

	Start(ply, not stunTime, minHeavy, stunTime, lightTime)
	st = ply.hgKDStagger
	if st then
		st.stun = stunTime
		st.light = lightTime
	end
end

-- ===== the stagger itself =====
hook.Add("Think", "HG_KnockdownStagger", function()
	if next(staggering) == nil then return end
	local now = CurTime()

	for ply in pairs(staggering) do
		if not IsValid(ply) then staggering[ply] = nil continue end
		local st = ply.hgKDStagger
		if not st then staggering[ply] = nil continue end

		-- someone else ragdolled / killed them: the stagger is over
		if not ply:Alive() or IsValid(ply.FakeRagdoll) then Clear(ply) continue end

		local org = ply.organism
		if org and (org.otrub or not org.canmove) then Finish(ply) continue end

		local onFeet = OnFeet(ply)
		if onFeet then
			st.airSince = nil
		else
			st.airSince = st.airSince or now
		end
		if now >= st.untilT or ply:WaterLevel() >= 2
			or (st.airSince and now - st.airSince > CFG.AIR_GRACE) then
			Finish(ply)
			continue
		end

		local dt = math.Clamp(now - st.lastT, 0, 0.1)
		st.lastT = now
		local e = now - st.start
		local u = math.Clamp(e / st.len, 0, 1)
		local k = 1 - u                                    -- strength left in the legs
		local buckle = math.Clamp((u - 0.7) / 0.3, 0, 1)   -- knees going

		-- uneven steps: each throws the weight to one side, the next catches it
		if now >= st.nextStep then
			st.side = -st.side
			st.stepLen = math.Rand(0.3, 0.5) * (1 + 0.6 * buckle)
			st.stepStart = now
			st.nextStep = now + st.stepLen
			st.stepPow = math.Rand(0.7, 1.25)
			-- the hurt leg can't take the weight: a quick, weak step
			if st.limp and st.side == st.limp then
				st.stepLen = st.stepLen * 0.7
				st.nextStep = now + st.stepLen
				st.stepPow = st.stepPow * 0.45
			end
		end
		local s = math.Clamp((now - st.stepStart) / st.stepLen, 0, 1)
		local surge = math.sin(s * math.pi) * st.stepPow

		-- the heading drifts and changes its mind (more when dazed)
		st.turn = math.Clamp(st.turn + math.Rand(-1, 1) * st.wander * 2 * dt, -st.wander, st.wander)
		st.heading = st.heading + st.turn * dt
		local hd = Angle(0, st.heading, 0)
		local fwd, right = hd:Forward(), hd:Right()

		local dir = fwd * (0.8 + 0.2 * surge) + right * (st.side * 0.5 * surge)
		if st.limp then dir = dir + right * (st.limp * CFG.LIMP_SAG) end
		dir:Normalize()
		local walk = st.walk * (0.45 + 0.55 * surge) * (0.4 + 0.6 * k)
		local shove = st.shove * math.exp(-(now - st.shoveT) * 3.5)
		local vel = dir * walk + st.hitDir * shove
		vel.z = 0
		if vel:LengthSqr() > 1 then st.lastDir = vel:GetNormalized() end

		if onFeet then
			local cur = ply:GetVelocity()
			ply:SetVelocity(Vector(vel.x - cur.x, vel.y - cur.y, 0))
		end

		local want = Vector(math.Round(vel.x), math.Round(vel.y), 0)
		if want ~= st.netVel then
			st.netVel = want
			ply:SetNWVector(NW_VEL, want)
		end

		-- the head rolls with each step and sinks as the legs go
		if ply.SetViewPunchAngles and now >= (st.nextView or 0) then
			st.nextView = now + 0.03
			local sway = math.sin(s * math.pi) * st.side * (st.dazed and 1.6 or 1)
			local lean = st.limp and st.limp * 5 * (0.5 + 0.5 * k) or 0
			pcall(ply.SetViewPunchAngles, ply, Angle(
				2 + 3 * st.heavy * math.exp(-(now - st.shoveT) * 4) + buckle * 12,
				sway * 3 * k,
				sway * (4 + 4 * (1 - st.heavy)) * k + lean + buckle * 8 * (st.limp or st.side)))
		end
	end
end)

--\\ The stagger owns a staggering player. Any other ZCity knockdown that
-- arrives meanwhile (stuns, seizures, pain, bone breaks, ...) does not
-- ragdoll them on the spot: it is held until the legs give out, then the
-- body goes down normally and that system carries on from the ragdoll.
-- Only calls that hand over a ready ragdoll or pass force=true go through.
function hg.IsStaggering(ply)
	return IsValid(ply) and ply.hgKDStagger ~= nil
end

local function FakeGuard(ply, huyragdoll, no_freemove, force)
	local real = hg.KDRealFake
	-- seizures / posturing (hg.ForceDown) are left exactly as ZCity has them
	if IsValid(ply) and ply.hgKDStagger and not IsValid(huyragdoll) and not force
		and cv:GetBool() and ply:Alive()
		and not (hg.IsForcedDown and hg.IsForcedDown(ply)) then
		local st = ply.hgKDStagger
		if not st.deferred then
			st.deferred = true
			local info = debug.getinfo(2, "Sl")
			KLog(ply, "a knockdown during the stagger waits for it to end ("
				.. (info and ((info.short_src or "?"):match("([^/\\]+)$") or "?") .. ":" .. tostring(info.currentline) or "?") .. ")")
		end
		return
	end
	return real(ply, huyragdoll, no_freemove, force)
end

-- hg.Fake is defined by homigrad/fake/sv_tier_0.lua (and redefined if that
-- file is refreshed), so (re)install the guard whenever it is not in place.
local function InstallFakeGuard()
	if not isfunction(hg.Fake) or hg.Fake == FakeGuard then return end
	if hg.Fake ~= hg.KDFakeGuard then
		hg.KDRealFake = hg.Fake -- a fresh original (first load or file refresh)
	end
	hg.KDFakeGuard = FakeGuard
	hg.Fake = FakeGuard
end
InstallFakeGuard()
timer.Create("HG_KnockdownStaggerGuard", 1, 0, InstallFakeGuard)
hook.Add("InitPostEntity", "HG_KnockdownStaggerGuard", InstallFakeGuard)

-- something else ragdolled them mid-stagger: still owe them the impact's stun
hook.Add("Fake", "HG_KnockdownStagger", function(ply)
	local st = IsValid(ply) and ply.hgKDStagger
	Clear(ply)
	if st and (st.stun or st.light) then ApplyPendingStun(ply, st) end
end)
hook.Add("PlayerDeath", "HG_KnockdownStagger", Clear)
hook.Add("PlayerSpawn", "HG_KnockdownStagger", function(ply)
	Clear(ply)
	if IsValid(ply) then ply.hgKDDmg = nil end
end)
hook.Add("PlayerDisconnected", "HG_KnockdownStagger", function(ply) staggering[ply] = nil end)
