if not SERVER then return end

-- ============================================================================
-- Ragdoll impact audio: REMOVED.
--
-- No custom fall thuds, no body-impact layers, no fall-pain sounds and no
-- engine surface impacts on ragdolls. The only ragdoll floor audio left is the
-- scrape loop: sv_scrape.lua (death bodies) and cl_ragdoll_scrape.lua (fake
-- players). Do not add impact sounds back here.
-- ============================================================================

local function IsRagdoll(ent)
	return IsValid(ent) and (ent:IsRagdoll() or ent:GetClass() == "prop_ragdoll")
end

local function IsPlayerRagdoll(rag)
	if not IsRagdoll(rag) then return false end
	local owner = rag.ply
	if not IsValid(owner) and rag.GetNWEntity then owner = rag:GetNWEntity("ply") end
	return IsValid(owner) and owner:IsPlayer()
end

local function IsFakePlayerRagdoll(rag)
	if not IsPlayerRagdoll(rag) then return false end
	local owner = rag.ply
	if not IsValid(owner) and rag.GetNWEntity then owner = rag:GetNWEntity("ply") end
	return IsValid(owner) and owner.FakeRagdoll == rag
end

local function SilenceRagdollSurfaces(rag)
	-- Player bodies and organism NPCs both emit stock surface scrape loops.
	-- There is no reason to keep their physics surface audio: the custom scrape
	-- loop is played separately. Silence every ragdoll body.
	if not IsRagdoll(rag) then return end
	-- The both-legs slide intentionally swaps the leg bones to "ice"; the
	-- periodic silence pass must not stomp that temporary friction.
	if rag.hgLegsSlick then return end
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then phys:SetMaterial("gmod_silent") end
	end
end

hook.Add("OnEntityCreated", "hg_silence_ragdoll_surfaces", function(ent)
	if not IsRagdoll(ent) then return end
	for _, delay in ipairs({ 0, 0.1, 0.5, 1.5 }) do
		timer.Simple(delay, function() SilenceRagdollSurfaces(ent) end)
	end
end)

timer.Create("hg_ragdoll_surface_silence", 1, 0, function()
	for _, ragdoll in ipairs(ents.FindByClass("prop_ragdoll")) do
		SilenceRagdollSurfaces(ragdoll)
	end
end)

-- Diagnostic switch: prints every sound this hook blocks, so an unknown loud
-- loop can be named from the console instead of guessed at.
local cvSoundDebug = ConVarExists("hg_ragdoll_sound_debug") and GetConVar("hg_ragdoll_sound_debug")
	or CreateConVar("hg_ragdoll_sound_debug", "0", FCVAR_ARCHIVE,
		"Print ragdoll sound events that get blocked", 0, 1)

local function NearRagdoll(pos)
	if not isvector(pos) then return false end

	for _, rag in ipairs(ents.FindInSphere(pos, 90)) do
		if IsRagdoll(rag) then return true end
	end

	return false
end

local lastBlockedPrint = {}

hook.Add("EntityEmitSound", "hg_block_ragdoll_impact_sounds", function(data)
	local ent = data.Entity
	local snd = string.lower(tostring(data.SoundName or "")):gsub("\\", "/")

	-- Engine physics audio can arrive with the world as the emitter when a body
	-- wedges on the floor. Treat those as ragdoll audio when they start next to
	-- a body, so they are blocked like the body's own.
	local nearWorldPhysics = not IsRagdoll(ent)
		and snd:find("physics/", 1, true)
		and (not IsValid(ent) or ent:IsWorld())
		and NearRagdoll(data.Pos)

	if not IsRagdoll(ent) and not nearWorldPhysics then return end

	-- All engine physics audio on ragdolls is blocked, including the surface
	-- scrape loops. They can get stuck looping forever when a body wedges on
	-- the floor. The custom scrape loop in sv_scrape / cl_ragdoll_scrape is a
	-- separate sound and is not affected by this hook.
	if snd:find("physics/", 1, true) then return false end
	if snd:find("scrape", 1, true) then return false end
	if snd:find("impact", 1, true) then return false end
	if snd:find("body_medium", 1, true)
		or snd:find("flesh_impact", 1, true)
		or snd:find("concrete_impact", 1, true)
		or snd:find("plastic_impact", 1, true)
		or snd:find("boulder_impact", 1, true) then
		return false
	end
end)

-- The client scrape loop reads these NW values. This is the only remaining
-- per-tick ragdoll "movement" audio state; it does not play impact sounds.
local MOVE_SPEED_MIN = 40

local function ClearScrapeState(ragdoll)
	if ragdoll:GetNWBool("HG_PlayerScrape", false) then
		ragdoll:SetNWBool("HG_PlayerScrape", false)
	end
end

hook.Add("Fake Up", "HG_ClearRagdollScrape", function(ply, rag)
	local body = rag or (IsValid(ply) and ply.FakeRagdoll)
	if IsValid(body) then ClearScrapeState(body) end
end)

hook.Add("PlayerDeath", "HG_ClearRagdollScrape", function(ply)
	if IsValid(ply) and IsValid(ply.FakeRagdoll) then
		ClearScrapeState(ply.FakeRagdoll)
	end
end)

timer.Create("RagdollScrapeState", 0.2, 0, function()
	for _, ragdoll in ipairs(ents.FindByClass("prop_ragdoll")) do
		if not IsValid(ragdoll) then continue end

		if not IsFakePlayerRagdoll(ragdoll) then
			ClearScrapeState(ragdoll)
			continue
		end

		local owner = ragdoll.ply
		if not IsValid(owner) and ragdoll.GetNWEntity then owner = ragdoll:GetNWEntity("ply") end
		if IsValid(owner) then
			local org = owner.organism
			if not owner:Alive() or (org and (org.otrub or org.incapacitated)) then
				ClearScrapeState(ragdoll)
				continue
			end
		end

		if IsValid(ragdoll.AnimModule) or (ragdoll.scrapeuntil or 0) > CurTime() then
			ClearScrapeState(ragdoll)
			continue
		end

		local phys = ragdoll:GetPhysicsObject()
		if not IsValid(phys) then
			ClearScrapeState(ragdoll)
			continue
		end

		local vel = phys:GetVelocity()
		vel.z = 0
		local speed = vel:Length()
		local grounded = ragdoll:IsOnGround()
			or (ragdoll.groundHit and (tonumber(ragdoll.groundDist) or 999) <= 40)
		if speed < MOVE_SPEED_MIN or not grounded then
			ClearScrapeState(ragdoll)
			continue
		end

		-- Rough for a fast drag, smooth for a slow one.
		ragdoll:SetNWBool("HG_PlayerScrape", true)
		ragdoll:SetNWFloat("HG_PlayerScrapeSpeed", math.min(speed, 600))
		ragdoll:SetNWBool("HG_PlayerScrapeRough", speed > 140)
	end
end)

print("[ragdoll] impact sounds disabled; scrape state preserved v4")
