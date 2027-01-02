-- Crash protection for the server. It watches what usually takes a Garry's Mod server down: bodies and
-- props flying out of the world or with broken numbers, physics that cannot keep up any more, the
-- entity limit of the engine, and players who flood the server with net messages.
-- What it did is written to data/fractured_crashguard.txt. hg_crashguard 0 turns it off.
if not SERVER then return end
hg = hg or {}

local cv = CreateConVar("hg_crashguard", "1", FCVAR_ARCHIVE, "Crash protection for the server", 0, 1)
local cvNet = CreateConVar("hg_crashguard_net", "2000", FCVAR_ARCHIVE, "Most net messages a second from one player, the rest is ignored (0 = no limit)", 0, 100000)
local cvEdicts = CreateConVar("hg_crashguard_edicts", "7000", FCVAR_ARCHIVE, "From this many entities on the oldest leftovers go (the engine stops at 8192)", 2000, 8000)

local LOG, STATE = "fractured_crashguard.txt", "fractured_crashguard_state.txt"
local EDICTS_LAST = 7600  -- from here on fire and spawned props go too
local SLOW_STEP = 0.15    -- seconds one step of the physics may take before it counts as slow
local SLOW_SUM = 1.5      -- this many seconds of slow steps close together: something has to rest
local FAR = 40000         -- further out than any map goes
local KEEP_BODIES = 5

-- ---------------------------------------------------------------- log
local said = {}
local function Log(kind, text)
	local now = SysTime()
	local s = said[kind]
	if s and now - s.at < 10 then s.more = s.more + 1 return end
	if s and s.more > 0 then text = text .. " (and " .. s.more .. " more like it before)" end
	said[kind] = { at = now, more = 0 }
	MsgN("[crash guard] " .. text)
	if (file.Size(LOG, "DATA") or 0) > 200000 then file.Delete(LOG) end
	file.Append(LOG, os.date("%Y-%m-%d %H:%M:%S") .. "  " .. game.GetMap() .. "  " .. tostring(zb and zb.CROUND or engine.ActiveGamemode()) .. "  " .. text .. "\n")
end
hg.CrashGuardLog = Log

local function Name(ent)
	if not IsValid(ent) then return "something" end
	if ent:IsPlayer() then return ent:Nick() .. " (" .. ent:SteamID() .. ")" end
	return ent:GetClass() .. " " .. tostring(ent:GetModel())
end

-- ---------------------------------------------------------------- broken numbers
local LengthSqr = FindMetaTable("Vector").LengthSqr
-- (written this way round: every comparison with nan is false)
local function GoodPos(v) return LengthSqr(v) < FAR * FAR end
local function GoodSpeed(v) return LengthSqr(v) < 1e14 end

-- One nan in a force or a speed is enough to bring the physics engine down. The step is left out.
local PHYS = FindMetaTable("PhysObj")
hg.CrashGuardPhys = hg.CrashGuardPhys or {}
local original = hg.CrashGuardPhys
if cv:GetBool() then
	for name, limit in pairs({
		SetVelocity = 1e14, SetVelocityInstantaneous = 1e14, AddVelocity = 1e14,
		SetAngleVelocity = 1e14, SetAngleVelocityInstantaneous = 1e14, AddAngleVelocity = 1e14,
		ApplyForceCenter = 1e26, ApplyForceOffset = 1e26, ApplyTorqueCenter = 1e26,
		SetPos = 1e12,
	}) do
		local real = original[name] or PHYS[name]
		if real then
			original[name] = real
			local two = name == "ApplyForceOffset"
			PHYS[name] = function(self, a, b)
				if LengthSqr(a) < limit and (not two or LengthSqr(b) < 1e12) then return real(self, a, b) end
				Log("number " .. name, name .. " with a broken number on " .. Name(self:GetEntity()) .. debug.traceback("", 2):gsub("%s*\n%s*", " | "))
			end
		end
	end
end

hook.Add("EntityTakeDamage", "hg_crashguard", function(ent, dmg)
	if not cv:GetBool() then return end
	local n = dmg:GetDamage()
	if not (n > -1e9 and n < 1e9) then
		dmg:SetDamage(n == n and n > 0 and 1e6 or 0)
		Log("damage", "damage with a broken number on " .. Name(ent))
	end
	if not (LengthSqr(dmg:GetDamageForce()) < 1e20) then
		dmg:SetDamageForce(Vector(0, 0, 0))
		Log("force", "damage force with a broken number on " .. Name(ent))
	end
end)

-- ---------------------------------------------------------------- bodies and props gone wild
local lastGood = setmetatable({}, { __mode = "k" })
local crazy = setmetatable({}, { __mode = "k" })

-- the player who is in this body right now
local function Living(ent)
	local ply = hg.RagdollOwner and hg.RagdollOwner(ent)
	return ply and ply:IsPlayer() and ply:Alive() and ply
end

local function EachPhys(ent, fn)
	for i = 0, ent:GetPhysicsObjectCount() - 1 do
		local phys = ent:GetPhysicsObjectNum(i)
		if IsValid(phys) then fn(phys) end
	end
end

local function Stop(ent)
	EachPhys(ent, function(phys)
		phys:SetVelocity(Vector(0, 0, 0))
		phys:SetAngleVelocity(Vector(0, 0, 0))
	end)
end

local function Lost(ent)
	if not GoodPos(ent:GetPos()) then return true end
	local bad = false
	EachPhys(ent, function(phys) if not GoodPos(phys:GetPos()) then bad = true end end)
	return bad
end

-- Never while the engine is in the middle of its physics, and never the body of somebody who lives:
-- they die first, and it is the corpse that goes (see hg.Disintegrate)
local function Away(ent)
	if not IsValid(ent) or ent.hgGuardGone or ent:IsPlayer() then return end
	ent.hgGuardGone = true
	EachPhys(ent, function(phys)
		phys:EnableMotion(false)
		phys:Sleep()
	end)
	timer.Simple(0, function()
		if not IsValid(ent) then return end
		local ply = Living(ent)
		if ply then
			local at = lastGood[ply]
			if at then EachPhys(ent, function(phys) phys:SetPos(at) end) end
			if hg.StopRagdollStumble then hg.StopRagdollStumble(ent, "crashguard") end
			ply:Kill()
			timer.Simple(0.1, function() if IsValid(ent) and not Living(ent) then ent:Remove() end end)
			return
		end
		if ent:IsVehicle() and IsValid(ent:GetDriver()) then ent:GetDriver():ExitVehicle() end
		ent:Remove()
	end)
end

local function Rescue(ply)
	timer.Simple(0, function()
		if not IsValid(ply) then return end
		ply:SetLocalVelocity(Vector(0, 0, 0))
		if not GoodPos(ply:GetPos()) and lastGood[ply] then ply:SetPos(lastGood[ply]) end
	end)
end

-- the engine noticed something with an impossible place or speed (sh_physhandler.lua)
function hg.CrazyPhysics(ent, physobj)
	if not cv:GetBool() then return false end
	if IsValid(physobj) then
		physobj:SetVelocity(Vector(0, 0, 0))
		physobj:SetAngleVelocity(Vector(0, 0, 0))
	end
	if not IsValid(ent) or ent.hgGuardGone then return true end
	if ent:IsPlayer() then
		Log("crazy player", "stopped " .. Name(ent))
		Rescue(ent)
		return true
	end

	local ply = Living(ent)
	if ply and not Lost(ent) then
		-- somebody who is only too fast is stopped. Again and again: there is no saving that body
		Stop(ent)
		local c = crazy[ent]
		if not c or CurTime() - c.at > 3 then c = { at = CurTime(), n = 0 } crazy[ent] = c end
		c.n = c.n + 1
		if c.n < 60 then
			Log("crazy body", "stopped the body of " .. Name(ply))
			return true
		end
	end

	Log("crazy", "removed " .. Name(ent) .. (ply and " of " .. Name(ply) or "") .. ", its physics went wild")
	-- what hangs on it goes too, but nothing of the map and nobody who lives
	for _, other in pairs(constraint.GetAllConstrainedEntities(ent) or {}) do
		if other ~= ent and IsValid(other) and not other:IsPlayer() and not other:CreatedByMap() and not Living(other) then Away(other) end
	end
	Away(ent)
	return true
end

local function Loose(fn)
	for _, class in ipairs({ "prop_ragdoll", "prop_physics", "prop_physics_multiplayer" }) do
		for _, ent in ipairs(ents.FindByClass(class)) do fn(ent, class == "prop_ragdoll") end
	end
end

-- what the engine does not report by itself
local function Sweep()
	for _, ply in ipairs(player.GetAll()) do
		local pos = ply:GetPos()
		if not GoodPos(pos) then
			Log("lost player", "brought back " .. Name(ply))
			Rescue(ply)
		elseif ply:Alive() and util.IsInWorld(pos) then
			lastGood[ply] = pos
		end
	end
	Loose(function(ent)
		if ent.hgGuardGone then return end
		if Lost(ent) then
			Log("lost", "removed " .. Name(ent) .. ", it was outside of the world")
			Away(ent)
			return
		end
		EachPhys(ent, function(phys)
			if not GoodSpeed(phys:GetVelocity()) then phys:SetVelocity(Vector(0, 0, 0)) end
			if not GoodSpeed(phys:GetAngleVelocity()) then phys:SetAngleVelocity(Vector(0, 0, 0)) end
		end)
	end)
end

-- ---------------------------------------------------------------- leftovers
local function InUse(ent)
	if Living(ent) or ent:IsPlayerHolding() then return true end
	return hg.BodyInUse and hg.BodyInUse(ent) or false
end

local function Oldest(list)
	table.sort(list, function(a, b) return a:GetCreationTime() < b:GetCreationTime() end)
	return list
end

local function Corpses()
	local list = {}
	for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
		if not rag.hgGuardGone and not rag:CreatedByMap() and not InUse(rag) then list[#list + 1] = rag end
	end
	return Oldest(list)
end

-- removes up to n of a list and says how many that were
local function Take(list, n)
	local gone = 0
	for _, ent in ipairs(list) do
		if gone >= n then break end
		if IsValid(ent) and not ent.hgGuardGone then
			Away(ent)
			gone = gone + 1
		end
	end
	return gone
end

local function Gibs()
	local list = {}
	for k, v in pairs(hg.LiveGibs or {}) do
		local ent = isentity(v) and v or isentity(k) and k
		if ent and IsValid(ent) then list[#list + 1] = ent end
	end
	return Oldest(list)
end

local function Edicts()
	local count, from = ents.GetEdictCount(), cvEdicts:GetInt()
	if count < from then return end
	local need = count - from + 300
	local gone = Take(Gibs(), need)
	local bodies = Corpses()
	if count < EDICTS_LAST then for _ = 1, KEEP_BODIES do bodies[#bodies] = nil end end
	gone = gone + Take(bodies, need - gone)
	if gone < need then
		local list = {}
		for _, wep in ipairs(ents.FindByClass("weapon_*")) do
			if wep.hgDropped and not IsValid(wep:GetOwner()) and not wep:IsPlayerHolding() then list[#list + 1] = wep end
		end
		gone = gone + Take(Oldest(list), need - gone)
	end
	if count >= EDICTS_LAST and gone < need then
		local list = {}
		for _, class in ipairs({ "vfire_ball", "vfire" }) do table.Add(list, ents.FindByClass(class)) end
		gone = gone + Take(Oldest(list), need - gone)
		-- props somebody spawned, the newest first: that is where the many come from
		list = {}
		Loose(function(ent, body)
			if not body and not ent:CreatedByMap() and not IsValid(ent:GetParent()) and not ent:IsPlayerHolding() then list[#list + 1] = ent end
		end)
		gone = gone + Take(table.Reverse(Oldest(list)), need - gone)
	end
	Log("edicts", count .. " of 8192 entities, removed " .. gone .. " leftovers")
end

-- ---------------------------------------------------------------- physics that cannot keep up
local load, calmAt, stage, stageAt = 0, 0, 0, 0
local frozen = {}

local function Settle(took)
	local now = CurTime()
	stage = now - stageAt < 15 and math.min(stage + 1, 3) or 1
	stageAt = now

	local slept, held = 0, 0
	Loose(function(ent)
		if ent.hgGuardGone or InUse(ent) or IsValid(ent:GetParent()) then return end
		EachPhys(ent, function(phys)
			if phys:IsAsleep() or not phys:IsMotionEnabled() then return end
			-- things stuck in each other are what costs the time: they hold still for a moment
			if phys:IsPenetrating() then
				phys:EnableMotion(false)
				frozen[#frozen + 1] = phys
				held = held + 1
			else
				phys:Sleep()
				slept = slept + 1
			end
		end)
	end)
	timer.Create("hg_crashguard_thaw", 3, 1, function()
		local list = frozen
		frozen = {}
		for _, phys in ipairs(list) do
			if IsValid(phys) then
				local ent = phys:GetEntity()
				if IsValid(ent) and not ent.hgGuardGone then
					phys:EnableMotion(true)
					phys:Sleep() -- (until something touches it)
				end
			end
		end
	end)

	local gone = 0
	if stage >= 2 then
		local bodies = Corpses()
		if stage == 2 then for _ = 1, KEEP_BODIES do bodies[#bodies] = nil end end
		gone = Take(Gibs(), 1000) + Take(bodies, 1000)
	end
	Log("lag " .. stage, string.format("physics took %d ms for one step: %d parts put to rest, %d held still, %d leftovers removed", took * 1000, slept, held, gone))
end

local SimTime = physenv.GetLastSimulationTime
if SimTime then
	hook.Add("Tick", "hg_crashguard", function()
		local took = SimTime()
		if took > SLOW_STEP then
			load = load + took
			local now = SysTime()
			if load > SLOW_SUM and now > calmAt and cv:GetBool() then
				load, calmAt = 0, now + 2
				local ok, err = pcall(Settle, took)
				if not ok then Log("error", tostring(err)) end
			end
		elseif load > 0 then
			load = math.max(load - 0.03, 0)
		end
	end)
end

-- ---------------------------------------------------------------- floods of net messages
local function GuardNet()
	if hg.CrashGuardNet then return end
	local Incoming = net.Incoming
	if not Incoming then return end
	hg.CrashGuardNet = true
	local from, second = {}, 0
	function net.Incoming(len, ply)
		local now = math.floor(SysTime())
		if now ~= second then from, second = {}, now end
		if ply then
			local n = (from[ply] or 0) + 1
			from[ply] = n
			local max = cvNet:GetInt()
			if max > 0 and n > max and cv:GetBool() then
				if n == max + 1 then Log("net " .. tostring(ply), Name(ply) .. " sent more than " .. max .. " net messages in a second, the rest is ignored") end
				return
			end
		end
		return Incoming(len, ply)
	end
end
-- (last of all, so that it stands in front of whatever else changed it)
hook.Add("InitPostEntity", "hg_crashguard_net", GuardNet)
if hg.CrashGuardStarted then GuardNet() end

-- ---------------------------------------------------------------- what was going on before a crash
local function Remember(clean)
	file.Write(STATE, util.TableToJSON({
		clean = clean, at = os.date("%Y-%m-%d %H:%M:%S"), map = game.GetMap(),
		mode = tostring(zb and zb.CROUND or engine.ActiveGamemode()),
		players = player.GetCount(), entities = ents.GetEdictCount(),
		bodies = #ents.FindByClass("prop_ragdoll"),
		physics = SimTime and math.Round(SimTime() * 1000, 1) or 0,
		memory = math.Round(collectgarbage("count") / 1024),
	}))
end

if not hg.CrashGuardStarted then
	hg.CrashGuardStarted = true
	local old = util.JSONToTable(file.Read(STATE, "DATA") or "")
	if old and old.clean == false then
		Log("crash", string.format("THE SERVER STOPPED WITHOUT SHUTTING DOWN LAST TIME. Last seen %s on %s, mode %s: %s players, %s entities, %s bodies, physics %s ms, Lua memory %s MB",
			tostring(old.at), tostring(old.map), tostring(old.mode), tostring(old.players), tostring(old.entities), tostring(old.bodies), tostring(old.physics), tostring(old.memory)))
	end
end
hook.Add("ShutDown", "hg_crashguard", function() Remember(true) end)

local ticks = 0
timer.Create("hg_crashguard", 1, 0, function()
	if not cv:GetBool() then return end
	ticks = ticks + 1
	for _, fn in ipairs({ Edicts, Sweep }) do
		local ok, err = pcall(fn)
		if not ok then Log("error", tostring(err)) end
	end
	if ticks % 15 == 1 then Remember(false) end
end)
