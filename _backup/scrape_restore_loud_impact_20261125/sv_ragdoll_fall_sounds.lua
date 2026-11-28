 
if not SERVER then return end

-- Player/model ragdolls can inherit a model surfaceprop of concrete or
-- plastic. A fake body being dragged across the floor then plays stock
-- concrete/plastic scrape sounds under the custom body audio. Silence only
-- player-owned ragdolls, and block any late engine surface event that still
-- escapes after the material change.
local function IsPlayerRagdoll(rag)
	if not IsValid(rag) or rag:GetClass() ~= "prop_ragdoll" then return false end
	local owner = rag.ply
	if not IsValid(owner) and rag.GetNWEntity then owner = rag:GetNWEntity("ply") end
	return IsValid(owner) and owner:IsPlayer()
end

-- Only the fake body (not the death ragdoll) gets the living-player touches:
-- the continuous drag scrape and the occasional fall grunt.
local function IsFakePlayerRagdoll(rag)
	if not IsPlayerRagdoll(rag) then return false end
	local owner = rag.ply
	if not IsValid(owner) and rag.GetNWEntity then owner = rag:GetNWEntity("ply") end
	return IsValid(owner) and owner.FakeRagdoll == rag
end

local function SilenceRagdollSurfaces(rag)
	if not IsPlayerRagdoll(rag) then return end
	-- The both-legs slide intentionally swaps the leg bones to "ice"; the
	-- periodic silence pass must not stomp that temporary friction.
	if rag.hgLegsSlick then return end
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then phys:SetMaterial("gmod_silent") end
	end
end

hook.Add("OnEntityCreated", "hg_silence_player_ragdoll_surface", function(ent)
	if not IsValid(ent) or ent:GetClass() ~= "prop_ragdoll" then return end
	for _, delay in ipairs({0, 0.1, 0.5, 1.5}) do
		timer.Simple(delay, function() SilenceRagdollSurfaces(ent) end)
	end
end)

timer.Create("hg_player_ragdoll_surface_silence", 1, 0, function()
	for _, ragdoll in ipairs(ents.FindByClass("prop_ragdoll")) do
		SilenceRagdollSurfaces(ragdoll)
	end
end)

hook.Add("EntityEmitSound", "hg_block_player_ragdoll_surface_sound", function(data)
	local ent = data.Entity
	if not IsValid(ent) then return end
	if not (ent:IsRagdoll() or ent:GetClass() == "prop_ragdoll") then return end
	if not IsPlayerRagdoll(ent) then return end

	local snd = string.lower(tostring(data.SoundName or ""))
	-- Keep body/flesh impacts (including the custom fall/slide sounds); drop
	-- every other physics surface impact from a player body. This catches
	-- concrete, plastic, metal, wood, stone, and custom model surfaceprops.
	if snd:find("physics/", 1, true)
		and not snd:find("physics/body", 1, true)
		and not snd:find("physics/flesh", 1, true) then
		return false
	end

	-- Explicit fallbacks for non-physics-prefixed stock surface sounds.
	if snd:find("concrete_impact", 1, true)
		or snd:find("plastic_impact", 1, true)
		or snd:find("plastic_box", 1, true)
		or snd:find("boulder_impact", 1, true) then
		return false
	end
end)

-- Configuration
local FALL_SOUND_THRESHOLD = 45
local FALL_SOUND_COOLDOWN = 3.5 
local MIN_HEIGHT_FOR_SOUND = 2 

-- ConVars for easy configuration
CreateConVar("hg_fallsounds_enabled", "1", FCVAR_REPLICATED, "Enable ragdoll fall impact sounds", 0, 1)
CreateConVar("hg_fallsounds_threshold", "50", FCVAR_REPLICATED, "Minimum speed for fall sounds (lower = more sensitive)", 25, 500)
CreateConVar("hg_fallsounds_volume", "1.0", FCVAR_REPLICATED, "Volume multiplier for fall sounds", 0.1, 2.0)

-- Sound tracking to prevent sound spam
local fallSoundTracker = {}

-- per-ragdoll cooldown for the floor-movement rustle sounds
local moveTracker = {}

-- Keep the file lists resilient: a dedicated server may not have every
-- optional stock sound, and an empty list would make math.random(0) throw.
local function ExistingSounds(list)
    local out = {}
    for _, path in ipairs(list) do
        if file.Exists("sound/" .. path, "GAME") then out[#out + 1] = path end
    end
    return #out > 0 and out or list
end

-- Body-on-floor sounds: the soft set for medium/light contacts and the hard
-- set for slams. The lovely_ragdoll_sounds pack supplies soft1-7 and hard1-6.
local BODY_SOUNDS_SOFT = ExistingSounds({
    "physics/body/body_medium_impact_soft1.wav",
    "physics/body/body_medium_impact_soft2.wav",
    "physics/body/body_medium_impact_soft3.wav",
    "physics/body/body_medium_impact_soft4.wav",
    "physics/body/body_medium_impact_soft5.wav",
    "physics/body/body_medium_impact_soft6.wav",
    "physics/body/body_medium_impact_soft7.wav"
})

-- separate, softer set for bodies sliding along the floor: quiet low-pitched
-- shifts so it reads as a body rustling, not repeated thuds or squelching
local BODY_SOUNDS_SLIDE = ExistingSounds({
    "physics/body/body_medium_impact_soft1.wav",
    "physics/body/body_medium_impact_soft2.wav",
    "physics/body/body_medium_impact_soft3.wav",
    "physics/body/body_medium_impact_soft4.wav",
    "physics/body/body_medium_impact_soft5.wav",
    "physics/body/body_medium_impact_soft6.wav",
    "physics/body/body_medium_impact_soft7.wav"
})

-- Hard slams: the hard body impacts plus a restrained flesh layer for
-- critical-bone hits, so heavy landings have more weight without turning
-- every collision into a wet squelch.
local BODY_SOUNDS_HARD = ExistingSounds({
    "physics/body/body_medium_impact_hard1.wav",
    "physics/body/body_medium_impact_hard2.wav",
    "physics/body/body_medium_impact_hard3.wav",
    "physics/body/body_medium_impact_hard4.wav",
    "physics/body/body_medium_impact_hard5.wav",
    "physics/body/body_medium_impact_hard6.wav"
})

local BODY_SOUNDS_FLESH = ExistingSounds({
    "physics/flesh/flesh_impact_hard1.wav",
    "physics/flesh/flesh_impact_hard2.wav"
})

-- Faked players are alive; a heavy landing can make them grunt. Keep this
-- sparse and only for fake ragdolls, not every corpse that hits the floor.
local FALL_PAIN_SOUNDS = ExistingSounds({
    "player/pl_fallpain1.wav",
    "player/pl_fallpain3.wav"
})


-- Critical hit bones that should trigger more dramatic sounds
local CRITICAL_BONES = {
    ["ValveBiped.Bip01_Head1"] = true,
    ["ValveBiped.Bip01_Spine1"] = true,
    ["ValveBiped.Bip01_Spine2"] = true,
    ["ValveBiped.Bip01_Pelvis"] = true,
    ["ValveBiped.Bip01_Spine"] = true
}

-- Get the bone name from physics bone number
local function GetBoneNameFromPhysBone(ragdoll, physBone)
    local bone = ragdoll:TranslatePhysBoneToBone(physBone)
    if not bone or bone < 0 then return nil end
    return ragdoll:GetBoneName(bone)
end

-- Check if entity is the ground/world
local function IsGroundEntity(ent)
    if not IsValid(ent) then return true end -- Hit skybox/nothing counts as ground
    if ent:IsWorld() then return true end
    
    -- Check for common ground materials
    local mat = ent:GetMaterial()
    if mat and (string.find(mat:lower(), "concrete") or 
               string.find(mat:lower(), "dirt") or 
               string.find(mat:lower(), "grass") or 
               string.find(mat:lower(), "metal") or 
               string.find(mat:lower(), "wood")) then
        return true
    end
    
    -- Check surface props from physics object if available
    local phys = ent:GetPhysicsObject()
    if IsValid(phys) then
        -- guard: some phys objects may lack GetMaterialIndex
        local getMat = phys.GetMaterialIndex
        if getMat then
            local ok, matIndex = pcall(getMat, phys)
            if ok and matIndex and matIndex > 0 then
                local surfaceProp = util.GetSurfacePropName(matIndex)
                if surfaceProp and (surfaceProp == "concrete" or 
                                   surfaceProp == "dirt" or 
                                   surfaceProp == "grass" or 
                                   surfaceProp == "metal" or 
                                   surfaceProp == "wood") then
                    return true
                end
            end
        end
    end
    
    -- Check if it's a common ground entity type
    local class = ent:GetClass()
    if class and (string.find(class:lower(), "prop_") or 
                 string.find(class:lower(), "func_") or 
                 class == "worldspawn") then
        return true
    end
    
    return false
end

-- Check if ragdoll is falling/impacting from a height
local function GetFallHeight(ragdoll)
    if not ragdoll.LastGroundPos then
        -- First time tracking, set initial ground position
        ragdoll.LastGroundPos = ragdoll:GetPos()
        ragdoll.LastGroundTime = CurTime()
        return 0
    end
    
    local currentPos = ragdoll:GetPos()
    local timeSinceLastGround = CurTime() - (ragdoll.LastGroundTime or 0)
    
    -- If we've been in air for more than a brief moment, calculate fall height
    if timeSinceLastGround > 0.1 then
        local heightDiff = ragdoll.LastGroundPos.z - currentPos.z
        return math.max(0, heightDiff)
    end
    
    return 0
end

-- Update ground position tracking
local function UpdateGroundPosition(ragdoll)
    local currentPos = ragdoll:GetPos()
    local groundPos = currentPos
    
    -- Trace down to find actual ground
    local trace = util.TraceLine({
        start = currentPos + Vector(0, 0, 10),
        endpos = currentPos - Vector(0, 0, 100),
        filter = ragdoll
    })
    
    if trace.Hit then
        groundPos = trace.HitPos
    end
    
    -- Update tracking if we're close to ground or moving slowly - more sensitive for simple falls
    local phys = ragdoll:GetPhysicsObject()
    if IsValid(phys) then
        local velocity = phys:GetVelocity()
        if velocity:Length() < 50 or (currentPos.z - groundPos.z) < 30 then
            ragdoll.LastGroundPos = groundPos
            ragdoll.LastGroundTime = CurTime()
        end
    end
end

-- Check if this ragdoll is on cooldown for fall sounds
local function IsFallSoundOnCooldown(ragdoll)
    local ragdollID = ragdoll:EntIndex()
    local lastSound = fallSoundTracker[ragdollID]
    
    if not lastSound then return false end
    
    return (CurTime() - lastSound) < FALL_SOUND_COOLDOWN
end

-- Record fall sound to prevent spam
local function RecordFallSound(ragdoll)
    local ragdollID = ragdoll:EntIndex()
    fallSoundTracker[ragdollID] = CurTime()
end

-- Clean up old entries from sound tracker (called periodically)
local function CleanupFallSoundTracker()
    local currentTime = CurTime()
    for ragdollID, lastSound in pairs(fallSoundTracker) do
        if (currentTime - lastSound) > FALL_SOUND_COOLDOWN * 3 then
            fallSoundTracker[ragdollID] = nil
        end
    end

    for ragdollID, nextSound in pairs(moveTracker) do
        if (currentTime - (nextSound or 0)) > 5 then
            moveTracker[ragdollID] = nil
        end
    end
end

-- Determine impact intensity based on speed and hit location
local function GetImpactIntensity(speed, boneName)
    if speed > 400 then
        return "heavy"
    elseif speed > 200 then
        return CRITICAL_BONES[boneName] and "heavy" or "medium"
    elseif speed > FALL_SOUND_THRESHOLD then
        return CRITICAL_BONES[boneName] and "medium" or "light"
    end
    return "light"
end

-- Play appropriate fall sound based on impact intensity
local function PlayFallSound(ragdoll, hitPos, intensity)
    local volumeMultiplier = math.Clamp(GetConVar("hg_fallsounds_volume"):GetFloat(), 0.1, 0.7)
    local owner = hg.RagdollOwner(ragdoll)
    local fake = IsValid(owner) and owner.FakeRagdoll == ragdoll
    local soundFile
    local volume
    local pitch

    if intensity == "heavy" then
        soundFile = BODY_SOUNDS_HARD[math.random(#BODY_SOUNDS_HARD)]
        volume = math.Rand(0.28, 0.42) * volumeMultiplier
        pitch = math.Rand(90, 100)

        -- A restrained flesh layer on heavy landings gives the body impact
        -- more weight. Keep it dry: low volume and no squelch-only files.
        if fake and #BODY_SOUNDS_FLESH > 0 and math.random() < 0.35 then
            local flesh = BODY_SOUNDS_FLESH[math.random(#BODY_SOUNDS_FLESH)]
            sound.Play(flesh, hitPos, 60, math.Rand(86, 100), volume * 0.28)
        end
    elseif intensity == "medium" then
        soundFile = BODY_SOUNDS_SOFT[math.random(#BODY_SOUNDS_SOFT)]
        volume = math.Rand(0.22, 0.32) * volumeMultiplier
        pitch = math.Rand(92, 100)
    else
        soundFile = BODY_SOUNDS_SOFT[math.random(#BODY_SOUNDS_SOFT)]
        volume = math.Rand(0.14, 0.24) * volumeMultiplier
        pitch = math.Rand(100, 112)
    end

    if soundFile then
        if fake then volume = volume * 0.55 end
        sound.Play(soundFile, hitPos, 65, pitch, volume)
    end

    -- A faked player is conscious. A hard landing can produce a short grunt,
    -- but never while they are unconscious or downed.
    if fake and intensity == "heavy" and IsValid(owner) and owner:Alive() then
        local org = owner.organism
        if not (org and (org.otrub or org.incapacitated)) then
            if (ragdoll.hgFallPainNext or 0) <= CurTime() then
                ragdoll.hgFallPainNext = CurTime() + 6
                if #FALL_PAIN_SOUNDS > 0 then
                    ragdoll:EmitSound(FALL_PAIN_SOUNDS[math.random(#FALL_PAIN_SOUNDS)],
                        60, math.Rand(94, 106), 0.35)
                end
            end
        end
    end

    -- Debug output for developers
    if GetConVar("developer"):GetInt() == 1 then
        local ownerName = IsValid(owner) and owner:GetName() or "Unknown"
        print(string.format("[FALL SOUND] %s hit ground, intensity: %s, sound: %s",
            ownerName, intensity, soundFile or "none"))
    end
end

-- Main collision hook for ragdoll fall sounds - using Ragdoll Collide like other systems.
-- Applies to every player ragdoll: real ragdolls and faked players (their fake
-- ragdoll is a prop_ragdoll too).
hook.Add("Ragdoll Collide", "RagdollFallSounds", function(ragdoll, data)
    -- Check if system is enabled
    if not GetConVar("hg_fallsounds_enabled"):GetBool() then return end
    if not data then return end
    
    -- Only process ragdolls
    if not IsValid(ragdoll) or ragdoll:GetClass() ~= "prop_ragdoll" then return end

    -- Getup / scrape animations drive the body by bone; their own sounds and
    -- decals must not be doubled by the regular floor-thud pass.
    if IsValid(ragdoll.AnimModule) or (ragdoll.scrapeuntil or 0) > CurTime() then return end

    -- Check if we're hitting the ground or a solid surface
    if not IsGroundEntity(data.HitEntity) then return end
    
    -- Get current threshold from ConVar
    local currentThreshold = GetConVar("hg_fallsounds_threshold"):GetInt()
    
    -- Get collision speed from OurOldVelocity (like kick damage system)
    local collisionSpeed = data.OurOldVelocity and data.OurOldVelocity:Length() or 0
    
    -- Check speed threshold
    if collisionSpeed < currentThreshold then return end
    
    -- Check cooldown to prevent spam
    if IsFallSoundOnCooldown(ragdoll) then return end
    
    -- Find which physics bone hit (data.PhysObject is already the physics object)
    local physBone = nil
    for i = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local physObj = ragdoll:GetPhysicsObjectNum(i)
        if physObj == data.PhysObject then
            physBone = i
            break
        end
    end
    
    if not physBone then return end
    
    -- Get bone name to determine impact intensity
    local boneName = GetBoneNameFromPhysBone(ragdoll, physBone)
    if not boneName then return end
    
    -- Check fall height - much more lenient for simple falls
    local fallHeight = GetFallHeight(ragdoll)
    -- Only require height for very low speed impacts (under 100)
    if fallHeight < MIN_HEIGHT_FOR_SOUND and collisionSpeed < 100 then return end
    
    -- Determine impact intensity
    local intensity = GetImpactIntensity(collisionSpeed, boneName)
    
    -- Play the appropriate sound
    PlayFallSound(ragdoll, data.HitPos or ragdoll:GetPos(), intensity)

    -- quick flash for head-ground impacts on falls (only on hard impacts)
    if boneName == "ValveBiped.Bip01_Head1" and intensity == "heavy" then
        local owner = hg.RagdollOwner(ragdoll)
        if IsValid(owner) and owner:IsPlayer() then
            local hitpos = data.HitPos or ragdoll:GetPos()
            owner:PlayCustomTinnitus("headhit.mp3")
            net.Start("headtrauma_flash")
                net.WriteVector(hitpos)
                net.WriteFloat(0.6)
                net.WriteInt(2200, 20)
            net.Send(owner)
        end
    end
    
    -- Record this sound to prevent rapid successive sounds
    RecordFallSound(ragdoll)
    
    -- Update ground position tracking after impact
    UpdateGroundPosition(ragdoll)
end)

-- Bodies moving along the floor: periodic quiet body shifts (soft low-pitched
-- thuds with random pitch and timing so it reads as a body sliding/rustling,
-- not squelching or scraping) plus the client-side continuous scrape loop.
-- Applies to faked players' bodies.
local MOVE_SPEED_MIN = 40

-- Clears the client-side scrape loop state for a body that stopped, entered
-- an animation, or is no longer the player's fake ragdoll.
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

timer.Create("RagdollBodyMoveSounds", 0.2, 0, function()
    if not GetConVar("hg_fallsounds_enabled"):GetBool() then
        -- Make sure a client loop cannot keep running after the feature is
        -- toggled off.
        for _, ragdoll in ipairs(ents.FindByClass("prop_ragdoll")) do
            if IsValid(ragdoll) then ClearScrapeState(ragdoll) end
        end
        return
    end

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

        -- Drive the continuous scrape loop on the client. Rough for a fast
        -- drag, smooth for a slow one.
        ragdoll:SetNWBool("HG_PlayerScrape", true)
        ragdoll:SetNWFloat("HG_PlayerScrapeSpeed", math.min(speed, 600))
        ragdoll:SetNWBool("HG_PlayerScrapeRough", speed > 140)

        local id = ragdoll:EntIndex()
        if CurTime() < (moveTracker[id] or 0) then continue end

        -- faster movement = louder, more frequent shifts
        moveTracker[id] = CurTime() + math.Rand(0.35, 0.6) * math.Clamp(120 / speed, 0.6, 1.6)

        local volumeMultiplier = math.Clamp(GetConVar("hg_fallsounds_volume"):GetFloat(), 0.1, 0.7)
        local volume = math.Clamp(speed / 900, 0.08, 0.22) * volumeMultiplier
        local pitch = math.Rand(74, 88)

        local bone = ragdoll:LookupBone("ValveBiped.Bip01_Pelvis")
        local pos = (bone and bone >= 0) and ragdoll:GetBonePosition(bone) or ragdoll:GetPos()
        sound.Play(BODY_SOUNDS_SLIDE[math.random(#BODY_SOUNDS_SLIDE)], pos, 60, pitch, volume * 0.35)
    end
end)

-- Head impact flash for non-ground crush-like collisions
hook.Add("Ragdoll Collide", "RagdollHeadFlashImpact", function(ragdoll, data)
    if not IsValid(ragdoll) or ragdoll:GetClass() ~= "prop_ragdoll" then return end
    if not data then return end
    if IsValid(ragdoll.AnimModule) or (ragdoll.scrapeuntil or 0) > CurTime() then return end
    local owner = hg.RagdollOwner(ragdoll)
    if not IsValid(owner) or not owner:IsPlayer() then return end

    -- small cooldown to prevent spam
    ragdoll.HeadFlashCooldown = ragdoll.HeadFlashCooldown or 0
    if ragdoll.HeadFlashCooldown > CurTime() then return end

    -- map phys object to phys bone
    local physBone = nil
    for i = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local physObj = ragdoll:GetPhysicsObjectNum(i)
        if physObj == data.PhysObject then
            physBone = i
            break
        end
    end
    if not physBone then return end

    local boneName = GetBoneNameFromPhysBone(ragdoll, physBone)
    if boneName ~= "ValveBiped.Bip01_Head1" then return end

    local speed = (data.OurOldVelocity and data.OurOldVelocity:Length()) or data.Speed or 0
    local threshold = GetConVar("hg_fallsounds_threshold"):GetInt()
    if speed < math.max(threshold, 200) then return end

    local hitpos = data.HitPos or ragdoll:GetPos()
    owner:PlayCustomTinnitus("headhit.mp3")
    net.Start("headtrauma_flash")
        net.WriteVector(hitpos)
        net.WriteFloat(0.6)
        net.WriteInt(2200, 20)
    net.Send(owner)

    ragdoll.HeadFlashCooldown = CurTime() + 0.4
end)

-- Periodic cleanup of sound tracker to prevent memory leaks
timer.Create("FallSoundCleanup", 10, 0, function()
    CleanupFallSoundTracker()
end)

-- Console command to test fall sounds
concommand.Add("hg_testfallsound", function(ply, cmd, args)
    if not IsValid(ply) then return end
    
    local intensity = args[1] or "medium"
    local testSounds = {
        heavy = BODY_SOUNDS_HARD[math.random(#BODY_SOUNDS_HARD)],
        medium = BODY_SOUNDS_SOFT[math.random(#BODY_SOUNDS_SOFT)],
        light = BODY_SOUNDS_SOFT[math.random(#BODY_SOUNDS_SOFT)]
    }
    
    local soundFile = testSounds[intensity] or testSounds.medium
    local volumeMultiplier = math.Clamp(GetConVar("hg_fallsounds_volume"):GetFloat(), 0.1, 0.7)
    local volume = (intensity == "heavy" and 0.9 or intensity == "medium" and 0.7 or 0.5) * volumeMultiplier
    
    ply:EmitSound(soundFile, 75, 100, volume)
end)

-- Console command to test if sound files work
concommand.Add("hg_testfallsound_direct", function(ply, cmd, args)
    if not IsValid(ply) then return end
    
    local soundNum = tonumber(args[1]) or math.random(1, 8)
    local soundFile
    if soundNum <= 6 then
        soundFile = BODY_SOUNDS_HARD[soundNum] or BODY_SOUNDS_HARD[1]
    else
        soundFile = BODY_SOUNDS_SOFT[(soundNum - 6)] or BODY_SOUNDS_SOFT[1]
    end

    local volume = GetConVar("hg_fallsounds_volume"):GetFloat()
    
    if soundFile then
        ply:EmitSound(soundFile, 75, 100, volume)
    end
end)

