hg.organism = hg.organism or {}
--local Organism = hg.organism
hg.organism.list = hg.organism.list or {}
local hook_Run = hook.Run
function hg.organism.EnsureO2(org)
	if not istable(org) then return end

	local o2 = org.o2
	if istable(o2) then
		if not isnumber(o2.range) then o2.range = 30 end
		if not isnumber(o2.regen) then o2.regen = 4 end
		if not isnumber(o2.k) then o2.k = 0.5 end
		if not isnumber(o2[1]) then o2[1] = o2.range end
		o2.range = math.Clamp(o2.range, 1, 100)
		o2.regen = math.Clamp(o2.regen, 0, 30)
		o2.k = math.Clamp(o2.k, 0, 1)
		o2[1] = math.Clamp(o2[1], 0, o2.range)
		o2.curregen = math.Clamp(isnumber(o2.curregen) and o2.curregen or o2.regen, 0, 30)
		return o2
	end

	o2 = {
		[1] = isnumber(o2) and o2 or 30,
		range = 30,
		regen = 4,
		k = 0.5,
		curregen = 4
	}
	org.o2 = o2
	return o2
end

function hg.organism.Add(ent)
	ent.organism = {
		owner = ent
	}

	local org = ent.organism
	org.owner = ent
	hg.organism.list[ent] = org
	return org
end

function hg.organism.Clear(org)
	if not istable(org) then return end
	hook_Run("Org Clear", org)//.owner.organism_internal)
	if IsValid(org.owner) then org.owner.fullsend = true end
	hg.send_organism(org)
end

function hg.organism.Remove(ent)
	local org = hg.organism.list[ent]
	if org then org.owner = nil end
	hg.organism.list[ent] = nil
end

hook.Add("PlayerInitialSpawn", "homigrad-organism", function(ply) hg.organism.Add(ply) end)
hook.Add("Player Spawn", "homigrad-organism", function(ply) hg.organism.Clear(ply.organism) end)
hook.Add("PlayerDisconnected", "homigrad-organism", function(ply) hg.organism.Remove(ply) end)
hook.Add("PostPlayerDeath", "homigrad-organism", function(ply)
	local ragdoll = ply:GetNWEntity("RagdollDeath")
	
	if not IsValid(ragdoll) then ragdoll = ply.FakeRagdoll end

	if IsValid(ragdoll) then
		local newOrg = hg.organism.Add(ragdoll)
		-- fractured: a deep copy, or the corpse and the respawned player share
		-- their wound / lung / oxygen tables and shooting the corpse hurts the player
		local orgCopy = table.Copy(ply.organism)
		orgCopy.owner = nil
		table.Merge(newOrg, orgCopy)

		hook.Run("RagdollDeath", ply, ragdoll)

		if zb.net.list[ragdoll] and zb.net.list[ply] then table.Merge(zb.net.list[ragdoll], zb.net.list[ply]) end

		newOrg.alive = false
		newOrg.owner = ragdoll
		ragdoll:CallOnRemove("organism", hg.organism.Remove, ragdoll)
		newOrg.owner.fullsend = true
		hg.send_bareinfo(newOrg)
	end

	hg.organism.Clear(ply.organism)

	hook.Run("PostPostPlayerDeath", ply, ragdoll)
end)

local tickrate = 1 / 10
local CurTime = CurTime
local SysTime = SysTime
timer.Remove("homigrad-organism")

-- fractured: every organism still thinks 10 times a second, but they no longer
-- all do it in the same tick. With 14+ players (and their corpses) that one tick
-- took longer than a tick lasts, so the server stuttered 10 times a second. Now
-- each tick takes only its share of whoever is due; the time since that
-- organism's own last think is passed on, so nothing heals or bleeds faster.
-- Bodies that have been dead for a while think twice a second.
local CORPSE_AFTER, CORPSE_RATE = 30, 0.5
local cvSpread = CreateConVar("hg_organism_spread", "1", FCVAR_ARCHIVE, "Spread organism updates over ticks (0 = everyone in the same tick, as before)", 0, 1)
local due = {}

local function ThinkRate(owner, org, time)
	if org.alive or org.fakePlayer or org.posturing or org.hgNeckSlashActive
		or not IsValid(owner) or not owner:IsRagdoll() then
		org.hgDeadAt = nil
		return tickrate
	end
	org.hgDeadAt = org.hgDeadAt or time
	return time - org.hgDeadAt > CORPSE_AFTER and CORPSE_RATE or tickrate
end

hook.Add("Think", "homigrad-organism", function()
	local time = CurTime()
	local count, n = 0, 0
	for owner, org in pairs(hg.organism.list) do
		count = count + 1
		if not IsValid(owner) or org.owner ~= owner then hg.organism.list[owner] = nil continue end
		if org.godmode then org.hgOrgLast = nil continue end
		if (org.hgOrgNext or 0) <= time then
			n = n + 1
			due[n] = owner
		end
	end
	if n == 0 then return end

	-- enough for everyone to get a turn within one cycle
	local budget = n
	if cvSpread:GetBool() then
		budget = math.min(n, math.ceil(count / math.max(math.floor(tickrate / engine.TickInterval()), 1)))
	end

	local timescale = game.GetTimeScale()
	for i = 1, budget do
		local owner = due[i]
		local org = hg.organism.list[owner]
		if org then -- an earlier think may have removed it
			local now = SysTime()
			local last = org.hgOrgLast
			org.hgOrgLast = now
			org.hgOrgNext = time + ThinkRate(owner, org, time)
			if not istable(org.o2) then hg.organism.EnsureO2(org) end
			if last then hook_Run("Org Think", owner, org, math.Clamp((now - last) * timescale, 0, 1)) end
		end
	end
	for i = 1, n do due[i] = nil end
end)

local lastcall = SysTime()
hook.Add("Org Think Call", "homigrad-organism", function(owner, org)
	if not IsValid(owner) or not org or org.owner ~= owner then return end
	local sysTime = SysTime()
	if (sysTime - lastcall) < tickrate then return end
	lastcall = sysTime
	if not istable(org.o2) then hg.organism.EnsureO2(org) end
	hook_Run("Org Think", owner, org, 0.00001)
end)


hook.Add("Fake", "organism", function(ply, ragdoll)
	ragdoll.organism = ply.organism
	--zb.net.list[ragdoll] = zb.net.list[ply]
end)
