if not SERVER then return end

-- ============================================================================
-- Ragdoll impact and scrape audio: REMOVED.
--
-- No custom scrape loops, no body-impact layers, no fall-pain sounds and no
-- engine surface scrape/impact audio on ragdolls. Ragdoll physics surfaces are
-- silenced and any engine physics sound that still tries to play is blocked.
-- ============================================================================

local function IsRagdoll(ent)
	return IsValid(ent) and (ent:IsRagdoll() or ent:GetClass() == "prop_ragdoll")
end

local function SilenceRagdollSurfaces(rag)
	if not IsRagdoll(rag) then return end

	if rag.hgLegsSlick then return end -- sliding on both legs (sv_ragdoll_kicks.lua)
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

local function NearRagdoll(pos)
	if not isvector(pos) then return false end

	for _, rag in ipairs(ents.FindInSphere(pos, 90)) do
		if IsRagdoll(rag) then return true end
	end

	return false
end

hook.Add("EntityEmitSound", "hg_block_ragdoll_impact_sounds", function(data)
	if hg.hitSoundOpen then return end -- a punch or a kick (hg.HitSound)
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
	if snd:find("fractured/scrapeloop", 1, true) then return end -- our own loop (sv_scrape.lua)

	-- All engine physics audio on ragdolls is blocked, including surface scrape
	-- loops and body impacts.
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

print("[ragdoll] physics and scrape audio disabled")
