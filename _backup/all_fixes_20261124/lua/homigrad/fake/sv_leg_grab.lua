-- Physical leg grab during a getup.
-- A player can hold +use while looking at the leg of a faked body that is
-- currently standing up. That cancels the getup, knocks the body down, and
-- lets the leg be pulled toward the grabber. Fake bodies also hook their
-- existing hand-weld grab into the same path, so the leg is a real physical
-- constraint while it is held.

if not SERVER then return end

if SERVER then print("[meleecity] physical leg grab loaded") end

local GRAB_DIST = 120
local PULL_DIST = 46
local HOLD_MAX = 6
local KNOCK_TIME = 2.5

local grabs = {}

local function IsGettingUp(ply)
	if hg.IsGettingUp then return hg.IsGettingUp(ply) end
	if not IsValid(ply) then return false end
	if IsValid(ply.GetupAnim) or ply.GetupRaising then return true end
	return (ply.GetNWFloat and (ply:GetNWFloat("InGetup", 0) or 0) > CurTime()) or false
end

local function LegBoneName(rag, physBone)
	if not IsValid(rag) or not isnumber(physBone) or physBone < 0 then return end
	local bone = rag:TranslatePhysBoneToBone(physBone)
	if not bone or bone < 0 then return end
	local name = rag:GetBoneName(bone)
	if not name then return end
	if name:find("Thigh", 1, true)
		or name:find("Calf", 1, true)
		or name:find("Foot", 1, true) then
		return name
	end
end

-- A trace can land on the still-standing player collider instead of the fake
-- ragdoll during the getup. Resolve that back to the animated body.
local function ResolveTargetRagdoll(ent)
	if not IsValid(ent) then return end
	if ent:IsRagdoll() then return ent end
	if ent:IsPlayer() then
		local rag = IsValid(ent.FakeRagdoll) and ent.FakeRagdoll or ent:GetNWEntity("FakeRagdoll")
		if IsValid(rag) then return rag end
	end
end

-- The player collider reports a hitgroup, not a ragdoll physics object. Find
-- the matching leg physics object nearest the hit point.
local function ResolveLegPhys(rag, tr)
	if not IsValid(rag) or not tr then return end

	if tr.Entity == rag and isnumber(tr.PhysicsBone) and LegBoneName(rag, tr.PhysicsBone) then
		return tr.PhysicsBone
	end

	local sides
	local legGroup = false
	if tr.HitGroup == HITGROUP_LEFTLEG then
		sides = { "L" }
		legGroup = true
	elseif tr.HitGroup == HITGROUP_RIGHTLEG then
		sides = { "R" }
		legGroup = true
	else
		sides = { "L", "R" }
	end

	local hitPos = tr.HitPos or rag:GetPos()
	local bestPhys, bestDist
	for _, side in ipairs(sides) do
		for _, part in ipairs({ "Thigh", "Calf", "Foot" }) do
			local bone = rag:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. part)
			if bone and bone >= 0 then
				local physNum = rag:TranslateBoneToPhysBone(bone)
				local phys = physNum and rag:GetPhysicsObjectNum(physNum)
				if IsValid(phys) then
					local dist = phys:GetPos():DistToSqr(hitPos)
					if not bestDist or dist < bestDist then
						bestPhys, bestDist = physNum, dist
					end
				end
			end
		end
	end

	-- A player-collider hit can be a few units off the physical leg; if the
	-- trace hit the player entity rather than the ragdoll, accept the side's
	-- nearest leg without a tight distance check.
	if bestPhys and (tr.Entity ~= rag and legGroup or (bestDist and bestDist <= 40 * 40)) then
		return bestPhys
	end
end

local function ReleaseControl(phys)
	if not IsValid(phys) then return end
	local release = {
		secondstoarrive = 0.01,
		pos = phys:GetPos(),
		angle = phys:GetAngles(),
		maxangular = 0,
		maxangulardamp = 0,
		maxspeed = 0,
		maxspeeddamp = 0,
		teleportdistance = 0,
	}
	phys:ComputeShadowControl(release)
	phys:Wake()
end

-- A faked body dragged by the leg must not keep holding the world with a
-- welded hand (or it would just anchor itself in place).
local function ReleaseHands(rag)
	if not IsValid(rag) then return end
	for _, key in ipairs({ "ConsLH", "ConsRH", "envConsLH_auto", "envConsRH_auto" }) do
		local cons = rag[key]
		if IsValid(cons) then cons:Remove() end
		rag[key] = nil
	end
	for _, key in ipairs({ "envAnchorLH", "envAnchorRH" }) do
		local anchor = rag[key]
		if IsValid(anchor) then anchor:Remove() end
		rag[key] = nil
	end
	rag.envGrabEndTime = 0
	rag.LHHoldStart = nil
	rag.RHHoldStart = nil
end

-- The normal fake control writes shadow controls on every limb. Those persist
-- after a Think iteration, so a grabbed body must explicitly release them or
-- it would stay stiff and fight the leg pull.
local function ReleaseBody(rag)
	if not IsValid(rag) then return end
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		ReleaseControl(rag:GetPhysicsObjectNum(i))
	end
end

local function ClearGrab(ply)
	local g = grabs[ply]
	if not g then return end
	grabs[ply] = nil

	if IsValid(g.shadowPhys) then ReleaseControl(g.shadowPhys) end

	local rag = g.rag
	if IsValid(rag) then
		if rag.hgLegGrab == ply then rag.hgLegGrab = nil end
		local owner = IsValid(g.owner) and g.owner or (hg.RagdollOwner and hg.RagdollOwner(rag))
		if IsValid(owner) then
			owner.GetupKnockdownUntil = math.max(owner.GetupKnockdownUntil or 0, CurTime() + 0.8)
			owner.fakecd = math.max(owner.fakecd or 0, CurTime() + 0.8)
		end
	end
end

local function Begin(ply, rag, physBone, cons)
	if not IsValid(ply) or not IsValid(rag) then return false end

	local existing = grabs[ply]
	if existing then ClearGrab(ply) end

	local owner = (hg.RagdollOwner and hg.RagdollOwner(rag)) or (IsValid(rag.ply) and rag.ply)
	if not IsValid(owner) or not owner:IsPlayer() or owner == ply then return false end
	if not IsGettingUp(owner) then return false end
	if not LegBoneName(rag, physBone) then return false end
	if IsValid(rag.hgLegGrab) and rag.hgLegGrab ~= ply then return false end

	local leg = rag:GetPhysicsObjectNum(physBone)
	if not IsValid(leg) then return false end

	-- Flag the body before cancelling: cancel/remove callbacks must already see
	-- that a leg grab owns it, so a finish callback cannot stand the player up.
	owner.GetupKnockdownUntil = math.max(owner.GetupKnockdownUntil or 0, CurTime() + KNOCK_TIME)
	owner.fakecd = math.max(owner.fakecd or 0, CurTime() + KNOCK_TIME)
	rag.hgLegGrab = ply

	if hg.KnockdownGetup then hg.KnockdownGetup(owner, ply, "leg grab") end
	owner.GetupKnockdownUntil = math.max(owner.GetupKnockdownUntil or 0, CurTime() + KNOCK_TIME)
	owner.fakecd = math.max(owner.fakecd or 0, CurTime() + KNOCK_TIME)
	ReleaseHands(rag)
	-- The getup animator's OnRemove releases all of its shadow controls when
	-- KnockdownGetup cancels it. Do not re-stamp a zeroed shadow here: on some
	-- builds that reads as a position hold and keeps the body from falling.
	local mainPhys = rag:GetPhysicsObject()
	if IsValid(mainPhys) then
		mainPhys:Wake()
		mainPhys:EnableMotion(true)
		mainPhys:ApplyForceCenter(Vector(0, 0, -140))
	end

	local g = {
		rag = rag,
		owner = owner,
		phys = leg,
		bone = physBone,
		cons = cons,
		untilTime = CurTime() + HOLD_MAX,
	}
	if not cons then g.shadowPhys = leg end
	grabs[ply] = g

	rag:EmitSound("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav",
		55, math.random(95, 115), 0.65)
	if math.random() < 0.5 then
		local org = owner.organism
		if owner:Alive() and not (org and (org.otrub or org.incapacitated or org.alive == false)) then
			local pain = math.random() < 0.5 and "1" or "3"
			rag:EmitSound("player/pl_fallpain" .. pain .. ".wav", 55, math.random(95, 110), 0.5)
		end
	end
	return true
end

-- Hook used by the fake-hand weld grab in sv_control.lua.
function hg.LegGrabFromWeld(ply, rag, physBone, cons)
	if not IsValid(ply) or not IsValid(rag) or not cons then return false end
	rag = ResolveTargetRagdoll(rag) or rag
	if not LegBoneName(rag, physBone) then return false end
	local g = grabs[ply]
	if g and g.cons == cons then return true end
	return Begin(ply, rag, physBone, cons)
end

local function AimTrace(ply)
	local source = (hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply)) or ply
	if not IsValid(source) then source = ply end

	local start = source:GetPos()
	local head = source.LookupBone and source:LookupBone("ValveBiped.Bip01_Head1")
	if head and head >= 0 then
		local headPos = source:GetBonePosition(head)
		if headPos then start = headPos end
	end

	local dir = ply:GetAimVector()
	local filter = { ply }
	if IsValid(ply.FakeRagdoll) then filter[#filter + 1] = ply.FakeRagdoll end
	if IsValid(ply.OldRagdoll) then filter[#filter + 1] = ply.OldRagdoll end
	if source ~= ply and IsValid(source) then filter[#filter + 1] = source end

	local tr = util.TraceHull({
		start = start,
		endpos = start + dir * GRAB_DIST,
		mins = Vector(-3, -3, -3),
		maxs = Vector(3, 3, 3),
		filter = filter,
		mask = MASK_SOLID,
	})
	return tr, start, dir
end

local function TryStart(ply)
	if grabs[ply] then return end
	if not IsValid(ply) or not ply:Alive() then return end
	if (ply.hgLegGrabNext or 0) > CurTime() then return end
	ply.hgLegGrabNext = CurTime() + 0.1

	local tr = AimTrace(ply)
	if not tr or not tr.Hit or not IsValid(tr.Entity) then return end

	local rag = ResolveTargetRagdoll(tr.Entity)
	if not IsValid(rag) then return end
	local owner = hg.RagdollOwner and hg.RagdollOwner(rag)
	if not IsValid(owner) or owner == ply or not IsGettingUp(owner) then return end
	local physBone = ResolveLegPhys(rag, tr)
	if not physBone then return end
	if IsValid(rag.hgLegGrab) and rag.hgLegGrab ~= ply then return end

	Begin(ply, rag, physBone, nil)
end

hook.Add("KeyPress", "HG_PhysicalLegGrabPress", function(ply, key)
	if key == IN_USE then TryStart(ply) end
end)

hook.Add("Think", "HG_PhysicalLegGrab", function()	for ply, g in pairs(grabs) do
		if not IsValid(ply) then
			ClearGrab(ply)
			continue
		end
		if not ply:Alive() or not ply:KeyDown(IN_USE) then
			ClearGrab(ply)
			continue
		end
		if CurTime() > (g.untilTime or 0) then
			ClearGrab(ply)
			continue
		end
		if not IsValid(g.rag) or not IsValid(g.owner) or not g.owner:Alive() then
			ClearGrab(ply)
			continue
		end

		if g.cons then
			-- The existing hand weld is the drag. It also means the grabbing
			-- fake hand physically follows the leg.
			if not IsValid(g.cons) then
				ClearGrab(ply)
				continue
			end
		elseif IsValid(g.phys) then
			local _, start, dir = AimTrace(ply)
			local targetPos = start + dir * PULL_DIST - vector_up * 8
			local legPos = g.phys:GetPos()
			-- Pull the leg sideways/down; do not hoist the whole body by the
			-- leg when the grabber is looking straight ahead.
			if targetPos.z > legPos.z + 8 then targetPos.z = legPos.z + 8 end

			local shadow = {
				secondstoarrive = 0.1,
				pos = targetPos,
				maxangular = 0,
				maxangulardamp = 0,
				maxspeed = 450,
				maxspeeddamp = 100,
				teleportdistance = 0,
			}
			g.phys:Wake()
			g.phys:ComputeShadowControl(shadow)

			local pelvisNum = hg.realPhysNum and hg.realPhysNum(g.rag, 0) or 0
			local pelvis = pelvisNum and g.rag:GetPhysicsObjectNum(pelvisNum)
			if IsValid(pelvis) then
				local pull = targetPos - pelvis:GetPos()
				local horiz = Vector(pull.x, pull.y, 0)
				local force = Vector(0, 0, -80)
				if horiz:LengthSqr() > 1 then
					force = force + horiz:GetNormalized() * 120
				end
				pelvis:ApplyForceCenter(force)
			end
		else
			ClearGrab(ply)
			continue
		end

		-- Keep them from instantly retrying the getup while the leg is held.
		g.owner.GetupKnockdownUntil = math.max(g.owner.GetupKnockdownUntil or 0, CurTime() + 0.5)
		g.owner.fakecd = math.max(g.owner.fakecd or 0, CurTime() + 0.5)
	end

	for _, ply in ipairs(player.GetAll()) do
		if not grabs[ply] and IsValid(ply) and ply:Alive() and ply:KeyDown(IN_USE) then
			TryStart(ply)
		end
	end
end)

hook.Add("PlayerDeath", "HG_PhysicalLegGrab", function(ply)
	ClearGrab(ply)
end)

hook.Add("PlayerDisconnected", "HG_PhysicalLegGrab", function(ply)
	ClearGrab(ply)
end)

hook.Add("PlayerSpawn", "HG_PhysicalLegGrab", function(ply)
	ClearGrab(ply)
	for attacker, g in pairs(grabs) do
		if g.owner == ply then ClearGrab(attacker) end
	end
end)
