-- hg_stiffening_test 0/1
-- Stiffens ragdolls only: unconscious bodies (org.otrub) and fresh corpses.
-- Never disables motion, because the player follows the ragdoll head while
-- faked/dead — freezing physics froze the player along with it. Damping is the
-- only lever here, and it is applied exclusively to ent:IsRagdoll() entities.
--
-- Unconscious living bodies additionally get ragdoll.power lowered in
-- homigrad/fake/sv_control.lua. Deaths roll 10-20 s, weighted towards 20.

local CVAR = "hg_stiffening_test"

local cv = ConVarExists(CVAR) and GetConVar(CVAR) or CreateConVar(CVAR, "0",
	FCVAR_ARCHIVE, "Stiffen unconscious and freshly dead ragdolls: 0 off, 1 on", 0, 1)

hg = hg or {}

function hg.StiffeningEnabled()
	return cv:GetBool()
end

local STIFF_LINEAR = 0
local STIFF_ANGULAR = 30

-- Neck-cut priority: its own pose cycles need a responsive ragdoll, so this
-- stiffener must not lock the body while the cut owns it.
local function NeckCutOwns(org)
	if not org then return false end
	if org.hgNeckSlashActive then return true end
	local at = org.hgNeckSlashAt
	return at ~= nil and (CurTime() - at) < 3
end

local DEATH_MIN, DEATH_MAX = 10, 20

-- rand^2 skews the result towards DEATH_MAX.
local function DeathStiffenTime()
	return DEATH_MAX - (DEATH_MAX - DEATH_MIN) * math.Rand(0, 1) ^ 2
end

-- ragdoll -> { owner = player, untilTime = number or nil }
local stiffened = {}

local function Apply(rag, owner, untilTime)
	if not IsValid(rag) or not rag:IsRagdoll() then return end

	local first = not rag.hgStiffened

	if first then
		rag.hgStiffened = true
		rag.hgStiffPrev = {}

		-- Stiffening must not kill momentum. Measure the body's momentum once,
		-- then hand every bone the same motion so it keeps falling at the same
		-- speed while the pose freezes.
		local mass, vel, angVel = 0, vector_origin, vector_origin
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local phys = rag:GetPhysicsObjectNum(i)
			if IsValid(phys) then
				local m = math.max(phys:GetMass(), 0.1)
				mass = mass + m
				vel = vel + phys:GetVelocity() * m
				angVel = angVel + phys:GetAngleVelocity() * m
			end
		end

		rag.hgStiffVel = mass > 0 and (vel / mass) or vector_origin
		rag.hgStiffAng = mass > 0 and (angVel / mass) or vector_origin
	end

	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then
			if first then
				local ok, lin, ang = pcall(phys.GetDamping, phys)
				rag.hgStiffPrev[i] = { ok and lin or 0, ok and ang or 0 }

				phys:SetVelocity(rag.hgStiffVel)
				phys:SetAngleVelocity(rag.hgStiffAng)
			end

			phys:SetDamping(STIFF_LINEAR, STIFF_ANGULAR)
		end
	end

	if rag.hgStiffVel then
		rag.hgStiffVel = nil
		rag.hgStiffAng = nil
	end

	if not stiffened[rag] then
		stiffened[rag] = { owner = owner, untilTime = untilTime }
	end
end

local function Relax(rag)
	stiffened[rag] = nil

	if not IsValid(rag) or not rag.hgStiffened then return end
	rag.hgStiffened = nil

	local prev = rag.hgStiffPrev or {}
	rag.hgStiffPrev = nil

	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then
			local old = prev[i]
			phys:SetDamping(old and old[1] or 0, old and old[2] or 0)
		end
	end
end

-- fractured: corpse_stiffening 0 (hg_euphoria.lua) turns corpse stiffening off
local function CorpseStiffOn()
	return not hg.CorpseStiffeningEnabled or hg.CorpseStiffeningEnabled()
end

cvars.AddChangeCallback("corpse_stiffening", function(_, _, new)
	if tonumber(new) == 1 then return end
	local list = {}
	for rag, info in pairs(stiffened) do
		local owner = info.owner
		if not (IsValid(owner) and owner:Alive() and owner.FakeRagdoll == rag) then list[#list + 1] = rag end
	end
	for _, rag in ipairs(list) do Relax(rag) end
end, "hg_stiffening_test_corpses")

hook.Add("RagdollDeath", "hg_stiffening_test", function(ply, rag)
	if not cv:GetBool() or not CorpseStiffOn() then return end

	-- Brain-caused only: a body that died of blood loss must not stiffen.
	local org = IsValid(ply) and ply.organism
	if NeckCutOwns(org) then return end
	if not (hg.HasHeadTrauma and hg.HasHeadTrauma(org)) then return end

	if not IsValid(rag) and IsValid(ply) then
		rag = ply.FakeRagdoll or ply:GetRagdollEntity()
	end
	if not IsValid(rag) or not rag:IsRagdoll() then return end

	Apply(rag, ply, CurTime() + DeathStiffenTime())
end)

hook.Add("Think", "hg_stiffening_test", function()
	local enabled = cv:GetBool()
	local now = CurTime()

	if enabled then
		for _, ply in ipairs(player.GetAll()) do
			local org = ply.organism
			if not org then continue end

			-- The neck cut keeps the ragdoll responsive for its procedural pose.
			if NeckCutOwns(org) then
				if IsValid(ply.FakeRagdoll) then Relax(ply.FakeRagdoll) end
				continue
			end

			-- Standalone head-hit stiffening: no unconsciousness, no brain
			-- damage. Only matters once the victim is in a ragdoll.
			if org.hgHeadHitAt and org.hgHeadHitAt ~= org.hgStiffenHandled then
				org.hgStiffenHandled = org.hgHeadHitAt

				if (org.hgHeadHitDmg or 0) >= 8
					and org.otrub ~= true and org.alive ~= false then
					if hg.ForceDown then hg.ForceDown(ply, 3, "stiffening") end

					local rag = ply.FakeRagdoll
					if IsValid(rag) and rag:IsRagdoll() then
						Apply(rag, ply, CurTime() + math.Rand(1.5, 3))
					end
				end
			end

			if org.otrub == true and org.alive ~= false
				and hg.HasHeadTrauma and hg.HasHeadTrauma(org) then
				if hg.ForceDown then hg.ForceDown(ply, 0.5, "stiffening") end

				local rag = ply.FakeRagdoll
				if IsValid(rag) and rag:IsRagdoll() then
					Apply(rag, ply, nil)
				end
			end
		end
	end

	for rag, state in pairs(stiffened) do
		if not IsValid(rag) then
			stiffened[rag] = nil
		else
			local keep = false

			if state.untilTime then
				keep = now < state.untilTime
			elseif enabled and IsValid(state.owner) and state.owner.organism
				and state.owner.organism.otrub == true
				and state.owner.organism.alive ~= false
				and state.owner.FakeRagdoll == rag then
				keep = true
			end

			if not keep then
				Relax(rag)
			end
		end
	end
end)
