-- Fractured: kicks while ragdolled, on top of the Remorse fake.
--
--   CTRL + LMB            left leg
--   CTRL + RMB            right leg
--   on the ground         hold to charge, release to kick. One leg has half
--                         the power; both legs together have all of it but take
--                         longer to wind up
--   in the air            the leg snaps out at once: a dropkick. The hit itself
--                         comes from the body flying into someone, see
--                         sv_ragdoll_kick_damage.lua
--   CTRL + LMB + RMB      in the air or at speed: both legs out, the body slides
--
-- sv_control.lua calls hg.RagdollKicks.Think every tick for each body under
-- control and leaves the legs and arms alone while it returns true. hg_kick
-- (hg.FakeLegAttack) is Remorse's own kick and has priority over these.
-- The charge is shown by autorun/client/cl_frac_kick_charge.lua.

hg = hg or {}
hg.RagdollKicks = hg.RagdollKicks or {}
local Kicks = hg.RagdollKicks

local KICK_FORCE = 800
local KICK_DAMP = 600
local KICK_DAMAGE = 12
local HIT_COOLDOWN = 2

-- power grows with the hold: damage x1 .. x2.5, push x1 .. x2.2
-- MAX / MAX_BOTH: seconds to full power. ONE: what a single leg is worth.
local KC = hg.FakeKickCharge or { MIN = 0.08, MAX = 1.0, MAX_BOTH = 1.8, FIRE = 0.35, DMG = 1.5, PUSH = 1.2 }
KC.MAX_BOTH = KC.MAX_BOTH or 1.8
KC.ONE = KC.ONE or 0.5
hg.FakeKickCharge = KC

local SIDES = {
	{ name = "left", key = IN_ATTACK, other = IN_ATTACK2, leg = "lleg", bones = { 11, 12, 13 }, up = 1, hitgroup = HITGROUP_LEFTLEG },
	{ name = "right", key = IN_ATTACK2, other = IN_ATTACK, leg = "rleg", bones = { 8, 9, 14 }, up = -1, hitgroup = HITGROUP_RIGHTLEG },
}

for _, side in ipairs(SIDES) do
	side.start = side.name .. "KickStartTime"
	side.dealt = side.name .. "KickDamageDealt"
	side.charge = side.name .. "KickCharge"
	side.fireEnd = side.name .. "KickFireEnd"
	side.power = side.name .. "KickPower"
end

local SLIDE_SPEED = 170 -- faster than this both legs slide instead of charging
local SLICK_BONES = { 0, 8, 9, 11, 12, 13, 14 }

local kickSounds = {
	"homigrad/fakekick/fakekick1.mp3",
	"homigrad/fakekick/fakekick2.mp3",
}

local hullMins, hullMaxs = Vector(-4, -4, -4), Vector(4, 4, 4)

local function KickSound(ragdoll)
	ragdoll:EmitSound(kickSounds[math.random(#kickSounds)], 52, math.random(96, 104), 0.55)
end

local function PhysOf(ragdoll, num)
	local phys = ragdoll:GetPhysicsObjectNum(hg.realPhysNum(ragdoll, num) or 0)
	if IsValid(phys) then return phys end
end

--\\ both legs out: ice-like contact, so momentum carries the body
local function StartSlick(ragdoll)
	ragdoll.hgLegsSlick = true
	ragdoll.hgLegsSlickMats = {}

	for i, num in ipairs(SLICK_BONES) do
		local phys = PhysOf(ragdoll, num)
		if phys then
			ragdoll.hgLegsSlickMats[i] = phys:GetMaterial()
			phys:SetMaterial("ice")
			phys:Wake()
		end
	end
end

function hg.RestoreLegsSlick(ragdoll)
	if not IsValid(ragdoll) or not ragdoll.hgLegsSlick then return end
	ragdoll.hgLegsSlick = false

	for i, num in ipairs(SLICK_BONES) do
		local phys = PhysOf(ragdoll, num)
		if phys then
			phys:SetMaterial(ragdoll.hgLegsSlickMats and ragdoll.hgLegsSlickMats[i] or "gmod_silent")
			phys:Wake()
		end
	end

	ragdoll.hgLegsSlickMats = nil
end
--//

-- the owner's screen shows the charge; only real changes are networked
local function SendCharge(ragdoll, charge)
	local sent = ragdoll.fracKickChargeSent or 0
	if charge == sent then return end
	if charge > 0 and charge < 1 and math.abs(sent - charge) < 0.05 then return end
	ragdoll.fracKickChargeSent = charge
	ragdoll:SetNWFloat("FracKickCharge", charge)
end

-- ends every kick at once (control lost, stood up, died)
function Kicks.Stop(ragdoll)
	if not IsValid(ragdoll) or not ragdoll.fracKicking then return end
	ragdoll.fracKicking = nil
	ragdoll.fracBothWind = nil

	for _, side in ipairs(SIDES) do
		ragdoll[side.start] = 0
		ragdoll[side.dealt] = false
		ragdoll[side.charge] = nil
		ragdoll[side.fireEnd] = nil
	end

	if hg.Dropkick then hg.Dropkick.Reset(ragdoll) end
	SendCharge(ragdoll, 0)
	hg.RestoreLegsSlick(ragdoll)
end

-- pull 0..1 = chambered (knee to chest, shin folded back), nil = extended
-- extra: degrees added to the thigh
local function LegPose(ragdoll, side, angles, arrive, force, damp, pull, extra)
	local thigh, calf, foot = Angle(angles), Angle(angles), Angle(angles)
	local right, up = angles:Right(), angles:Up()
	extra = extra or 0

	if pull then
		thigh:RotateAroundAxis(right, 8 + 52 * pull + extra)
		calf:RotateAroundAxis(right, 25 - 120 * pull)
		foot:RotateAroundAxis(right, 18 - 100 * pull)
	else
		thigh:RotateAroundAxis(right, 8 + extra)
		calf:RotateAroundAxis(right, 25 - extra * 0.5)
		foot:RotateAroundAxis(right, 18 - extra * 0.3)
	end

	thigh:RotateAroundAxis(up, 3 * side.up)
	calf:RotateAroundAxis(up, 2 * side.up)
	foot:RotateAroundAxis(up, side.up)

	hg.ShadowControl(ragdoll, side.bones[1], arrive, thigh, force, damp)
	hg.ShadowControl(ragdoll, side.bones[2], arrive, calf, force * 1.2, damp)
	hg.ShadowControl(ragdoll, side.bones[3], arrive, foot, force * 0.8, damp)
end

local function DamageDoor(door, trace, aim, damage)
	if door:GetNoDraw() then return end -- already broken
	door.HP = (door.HP or 200) - damage * (trace.MatType == MAT_METAL and 1 or 2)
	door:EmitSound("physics/wood/wood_crate_impact_hard" .. math.random(1, 4) .. ".wav")
	if door.HP <= 0 then hgBlastThatDoor(door, aim * 125) end
end

-- One kick from the ground. The leg itself has to touch them. A leg in the air
-- is a dropkick and deals its damage on collision instead.
local function KickHit(ply, ragdoll, side, mul, push)
	if not hg.Dropkick.Grounded(ragdoll) then return false end
	local foot, calf = PhysOf(ragdoll, side.bones[3]), PhysOf(ragdoll, side.bones[2])
	if not foot or not calf then return false end

	local footPos, shin = foot:GetPos(), calf:GetPos()
	local aim = ply:GetAimVector()
	aim.z = 0
	if aim:LengthSqr() < 0.0001 then aim = Vector(1, 0, 0) end
	aim:Normalize()

	local along = footPos - shin
	if along:LengthSqr() < 1 then along = Vector(aim) end
	along:Normalize()

	-- along the shin to just past the sole, then the way the foot came
	local reach = {
		start = shin,
		endpos = footPos + along * 9,
		filter = { ragdoll, ply },
		mins = hullMins,
		maxs = hullMaxs,
		mask = MASK_SHOT, -- hitboxes, not the big box around a player
	}
	local trace = util.TraceHull(reach)
	if not IsValid(trace.Entity) then
		reach.start = footPos - foot:GetVelocity() * engine.TickInterval() * 1.5
		reach.endpos = footPos + along * 5
		trace = util.TraceHull(reach)
	end

	local ent = trace.Entity
	if not IsValid(ent) then return false end

	local force = KICK_FORCE * push
	local dmginfo = DamageInfo()
	dmginfo:SetDamage(KICK_DAMAGE * mul)
	dmginfo:SetAttacker(ply)
	dmginfo:SetInflictor(ragdoll)
	dmginfo:SetDamageType(DMG_CLUB)
	dmginfo:SetDamageForce(aim * force * 15)
	dmginfo:SetDamagePosition(trace.HitPos)

	-- a kick must not reuse the last bullet's penetration
	PenetrationGlobal = 1
	MaxPenLenGlobal = 1
	-- into the legs: one leg takes them down three times out of four, both always
	local both = ragdoll.fracKickBoth or (ragdoll.leftKickStartTime or 0) > 0 and (ragdoll.rightKickStartTime or 0) > 0
	if hg.NoteHitKind then hg.NoteHitKind(ent:IsPlayer() and ent or hg.RagdollOwner(ent), "legs", both and 1 or 0.75) end
	ent:TakeDamageInfo(dmginfo)
	if not IsValid(ent) then return true end

	if hgIsDoor(ent) then
		DamageDoor(ent, trace, aim, KICK_DAMAGE * mul)
	elseif not ent:IsPlayer() then
		local phys = ent:GetPhysicsObjectNum(math.max(trace.PhysicsBone or 0, 0))
		if IsValid(phys) then phys:ApplyForceOffset(aim * force * 8, trace.HitPos) end
	end

	-- anyone kicked in the legs stumbles; whether they stay up is decided there
	if ent:IsPlayer() and ent:Alive() and not IsValid(ent.FakeRagdoll)
		and not (hg.NeckCutStanding and hg.NeckCutStanding(ent)) then
		local low = ent:Crouching() and not ent:InVehicle()
		timer.Simple(0, function()
			if IsValid(ent) and ent:Alive() and not IsValid(ent.FakeRagdoll) then hg.Fake(ent, nil, nil, low) end
		end)
	end

	-- the circle on the kicker's screen turns red (cl_frac_kick_charge.lua)
	if ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot() or ent:IsRagdoll() then
		ply:SetNWFloat("FracKickHitAt", CurTime())
	end

	ragdoll.kickCooldownEnd = CurTime() + HIT_COOLDOWN
	ragdoll:EmitSound("weapons/melee/blunt_light" .. math.random(1, 8) .. ".wav", 70, math.random(90, 110), 0.5)
	return true
end

local function TryHit(ply, ragdoll, side, mul, push)
	if ragdoll[side.dealt] or (ragdoll.kickCooldownEnd or 0) > CurTime() then return end
	if KickHit(ply, ragdoll, side, mul, push) then
		ragdoll[side.dealt] = true
		hg.Dropkick.Landed(ragdoll)
	end
end

-- held on the ground: the leg chambers and winds up; near full it trembles
local function Charge(ragdoll, side, angles, time, full)
	ragdoll[side.charge] = ragdoll[side.charge] or time
	ragdoll[side.fireEnd] = nil

	local held = time - ragdoll[side.charge]
	local pull = 1 - (1 - math.min(held / 0.35, 1)) ^ 3
	local tension = math.Clamp((held - 0.35) / math.max(full - 0.35, 0.01), 0, 1)
	local tremble = tension > 0.6 and math.sin(time * 38) * 2.5 * (tension - 0.6) / 0.4 or 0

	LegPose(ragdoll, side, angles, 0.001, KICK_FORCE * (1 + 0.3 * tension), KICK_DAMP, pull, 14 * tension + tremble)
	return math.Clamp((held - KC.MIN) / (full - KC.MIN), 0, 1)
end

-- both legs let go together, even if one key came up first
local function FireBoth(ragdoll, time)
	local held = time - ragdoll.fracBothWind
	ragdoll.fracBothWind = nil
	ragdoll.fracKickArmed = false -- both keys up before the next one

	local power = math.Clamp((held - KC.MIN) / (KC.MAX_BOTH - KC.MIN), 0, 1)
	for _, side in ipairs(SIDES) do
		ragdoll[side.charge] = nil
		if held >= KC.MIN then
			ragdoll[side.power] = power
			ragdoll[side.fireEnd] = time + KC.FIRE
			ragdoll[side.dealt] = false
		end
	end
	if held < KC.MIN then return end

	ragdoll.fracKickBoth = true
	KickSound(ragdoll)
	ragdoll:SetNWFloat("FracKickFiredPow", power)
	ragdoll:SetNWFloat("FracKickFired", time)
end

-- key let go: fires a charged kick and drives it. True while that kick runs.
local function Release(ply, ragdoll, side, angles, time, canAct)
	local began = ragdoll[side.charge]
	if began then
		ragdoll[side.charge] = nil
		local held = time - began
		if canAct and held >= KC.MIN then
			local power = math.Clamp((held - KC.MIN) / (KC.MAX - KC.MIN), 0, 1)
			ragdoll[side.power] = power
			ragdoll[side.fireEnd] = time + KC.FIRE
			ragdoll[side.dealt] = false
			ragdoll.fracKickBoth = nil
			KickSound(ragdoll)
			ragdoll:SetNWFloat("FracKickFiredPow", power)
			ragdoll:SetNWFloat("FracKickFired", time)
		end
	end

	local fireEnd = ragdoll[side.fireEnd]
	if not fireEnd then return false end
	if time >= fireEnd or not canAct then
		ragdoll[side.fireEnd] = nil
		return false
	end

	-- the first 0.08 s overshoots, then the leg settles into the extension
	local power = ragdoll[side.power] or 0
	local since = time - (fireEnd - KC.FIRE)
	local snap = since < 0.08 and (1 - since / 0.08) or 0
	LegPose(ragdoll, side, angles, 0.001, KICK_FORCE * (1 + 1.4 * power + 0.8 * snap * power), KICK_DAMP, nil, 12 * snap * power)
	if since >= 0.05 then
		local legs = ragdoll.fracKickBoth and 1 or KC.ONE
		TryHit(ply, ragdoll, side, (1 + KC.DMG * power) * legs, (1 + KC.PUSH * power) * legs)
	end
	return true
end

-- uncharged: in the air, or both legs
local function Extend(ply, ragdoll, side, angles, time, both)
	local held = time - ragdoll[side.start]
	local arrive, force, damp = 0.001, KICK_FORCE, KICK_DAMP

	-- both legs held longer relax to a loose hold, so the body can still roll
	-- and slide instead of going rigid
	if both and held >= 0.35 then
		local k = 1 - math.Clamp((held - 0.35) / 0.25, 0, 1) * 0.75
		arrive, force, damp = 0.001 + (1 - k) * 0.25, KICK_FORCE * k, KICK_DAMP * k
	end

	LegPose(ragdoll, side, angles, arrive, force, damp)
	if held >= 0.12 then TryHit(ply, ragdoll, side, both and 1 or KC.ONE, both and 1 or KC.ONE) end
end

-- busy: something else moves the body (standing up, hg_kick)
-- a loaded gun in the hands: CTRL and the mouse belong to the gun, no kicks. Empty (nothing
-- in the magazine, nothing in the chamber), it is only something in the way and you may kick
function Kicks.GunInHand(ply)
	local wep = ply:GetActiveWeapon()
	if not ishgweapon(wep) or not wep.Clip1 then return false end
	return wep:Clip1() > 0 or wep.drawBullet == true
end

-- returns true while a kick uses the legs
function Kicks.Think(ply, ragdoll, org, angles, busy)
	local time = CurTime()
	local attack, attack2 = ply:KeyDown(IN_ATTACK), ply:KeyDown(IN_ATTACK2)

	-- attack keys still held from before going down must not start a kick
	if not ragdoll.fracKickArmed then
		ragdoll.fracKickArmed = not attack and not attack2
	end

	local canAct = not Kicks.GunInHand(ply) and org.canmove and not org.otrub and not busy and not ply:InVehicle()
		-- a click that moves an arm must not end a stumble
		and not (hg.IsStumbling and hg.IsStumbling(ply))
	local wants = canAct and ragdoll.fracKickArmed and ply:KeyDown(IN_DUCK) and (attack or attack2)
	if not wants and not ragdoll.fracKicking then return false end
	ragdoll.fracKicking = true

	local both = attack and attack2
	local onGround = wants and hg.Dropkick.Grounded(ragdoll)
	local cooling = (ragdoll.kickCooldownEnd or 0) > time
	local active, charge = false, 0

	local legs = {}
	for i, side in ipairs(SIDES) do
		legs[i] = (org[side.leg] or 0) < 1 and not org[side.leg .. "dislocation"] and not org[side.leg .. "amputated"]
	end
	-- a broken leg stays down: the good one kicks alone
	both = both and legs[1] and legs[2]

	-- two legs on the floor: one wind-up for both
	local wind = ragdoll.fracBothWind
	if wind and not canAct then
		ragdoll.fracBothWind, wind = nil, nil
	elseif wind and not (wants and both) then
		FireBoth(ragdoll, time)
		wants, wind = false, nil
	elseif wind and not onGround then
		ragdoll.fracBothWind, wind = nil, nil -- came off the ground: a dropkick
	elseif not wind and wants and both and onGround and not cooling and not ragdoll.hgLegsSlick then
		local pelvis = PhysOf(ragdoll, 0)
		if pelvis and pelvis:GetVelocity():Length() < SLIDE_SPEED then
			wind = time
			ragdoll.fracBothWind = time
			for _, side in ipairs(SIDES) do ragdoll[side.charge] = time end
		end
	end

	for i, side in ipairs(SIDES) do
		local legOk = legs[i]

		if wants and legOk and ply:KeyDown(side.key) then
			if cooling then
				hg.Dropkick.Resolve(ragdoll, org, side.name, time)
				ragdoll[side.start] = 0
				ragdoll[side.charge] = nil
				ragdoll[side.fireEnd] = nil
			else
				local charging = onGround and (not both or wind)

				if (ragdoll[side.start] or 0) == 0 then
					ragdoll[side.start] = time
					ragdoll[side.dealt] = false
					hg.Dropkick.Begin(ragdoll, side.name)
					if not charging then KickSound(ragdoll) end -- charged: on release
				end

				active = true
				if charging then
					charge = math.max(charge, Charge(ragdoll, side, angles, time, wind and KC.MAX_BOTH or KC.MAX))
				else
					ragdoll[side.charge] = nil
					ragdoll[side.fireEnd] = nil
					Extend(ply, ragdoll, side, angles, time, both)
				end
			end
		elseif Release(ply, ragdoll, side, angles, time, canAct and legOk) then
			active = true
		else
			hg.Dropkick.Resolve(ragdoll, org, side.name, time)
			ragdoll[side.start] = 0
			ragdoll[side.dealt] = false
		end
	end

	SendCharge(ragdoll, charge)

	local slide = wants and both and not wind and (ragdoll.leftKickStartTime or 0) > 0 and (ragdoll.rightKickStartTime or 0) > 0
	if slide and not ragdoll.hgLegsSlick then
		StartSlick(ragdoll)
	elseif not slide then
		hg.RestoreLegsSlick(ragdoll)
	end

	if not active and not wants then ragdoll.fracKicking = nil end
	return active
end

hook.Add("Fake Up", "FRAC_RagdollKicks", function(ply, ragdoll)
	Kicks.Stop(ragdoll)
end)

hook.Add("PlayerDeath", "FRAC_RagdollKicks", function(ply)
	Kicks.Stop(ply.FakeRagdoll)
end)
