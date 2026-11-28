-- Ragdoll High-Speed Kick Damage System
-- Handles damage when ragdoll calf/foot bones hit players/ragdolls at high speeds

if not SERVER then return end

-- Configuration
-- Ragdoll kicks are meant to be a nuisance, not a lethal weapon. Keep the
-- damage low so a couple of accidental flops cannot spike pain.
local KICK_SPEED_THRESHOLD = 500 -- Minimum speed for kick damage
local MAX_KICK_DAMAGE = 5 -- Maximum damage cap
local KICK_DAMAGE_MULTIPLIER = 0.008 -- Speed to damage conversion rate
local KICK_DAMAGE_COOLDOWN = 0.8 -- Cooldown between kick damage hits (seconds)

-- Hit tracking to prevent damage multiplication
local kickHitTracker = {}

-- Kick bones that can deal damage
local KICK_BONES = {
    ["ValveBiped.Bip01_L_Calf"] = true,
    ["ValveBiped.Bip01_R_Calf"] = true,
    ["ValveBiped.Bip01_L_Foot"] = true,
    ["ValveBiped.Bip01_R_Foot"] = true,
    ["ValveBiped.Bip01_L_Thigh"] = true, -- Added missing thigh bones
    ["ValveBiped.Bip01_R_Thigh"] = true, -- Added missing thigh bones
    ["ValveBiped.Bip01_Head1"] = true,
}

-- Leg bones only (subset of KICK_BONES, no head) - used for the extended-legs
-- door nudge
local LEG_BONES = {
    ["ValveBiped.Bip01_L_Calf"] = true,
    ["ValveBiped.Bip01_R_Calf"] = true,
    ["ValveBiped.Bip01_L_Foot"] = true,
    ["ValveBiped.Bip01_R_Foot"] = true,
    ["ValveBiped.Bip01_L_Thigh"] = true,
    ["ValveBiped.Bip01_R_Thigh"] = true,
}

-- Sound effects for different impact types. Use dry body thuds only: the old
-- "flesh" entry was the wet flesh_impact squelch set and "generic" was a
-- concrete impact, neither of which fits a body kick.
local KICK_SOUNDS = {
    flesh = {
        "physics/body/body_medium_impact_hard1.wav", "physics/body/body_medium_impact_hard2.wav",
        "physics/body/body_medium_impact_hard3.wav", "physics/body/body_medium_impact_hard4.wav",
        "physics/body/body_medium_impact_hard5.wav", "physics/body/body_medium_impact_hard6.wav"
    },
    body = {
        "physics/body/body_medium_impact_hard1.wav", "physics/body/body_medium_impact_hard2.wav",
        "physics/body/body_medium_impact_hard3.wav", "physics/body/body_medium_impact_hard4.wav",
        "physics/body/body_medium_impact_hard5.wav", "physics/body/body_medium_impact_hard6.wav"
    },
    -- hitting a prop/world surface: keep it a body-level thud, not concrete
    generic = "physics/body/body_medium_impact_hard3.wav",
}

-- Get the bone name from physics bone number
local function GetBoneNameFromPhysBone(ragdoll, physBone)
    local bone = ragdoll:TranslatePhysBoneToBone(physBone)
    if bone < 0 then return nil end
    return ragdoll:GetBoneName(bone)
end

-- Generate unique key for attacker-target pair
local function GetHitKey(attacker, target)
    local attackerID = IsValid(attacker) and attacker:SteamID() or "unknown"
    local targetID = ""
    
    if target:IsPlayer() then
        targetID = target:SteamID()
    elseif target:IsRagdoll() then
        local owner = hg.RagdollOwner(target)
        targetID = IsValid(owner) and owner:SteamID() or tostring(target:EntIndex())
    else
        targetID = tostring(target:EntIndex())
    end
    
    return attackerID .. "_" .. targetID
end

-- Check if kick damage is on cooldown
local function IsKickOnCooldown(attacker, target)
    local key = GetHitKey(attacker, target)
    local lastHit = kickHitTracker[key]
    
    if not lastHit then return false end
    
    return (CurTime() - lastHit) < KICK_DAMAGE_COOLDOWN
end

-- Record kick damage hit
local function RecordKickHit(attacker, target)
    local key = GetHitKey(attacker, target)
    kickHitTracker[key] = CurTime()
end

-- Clean up old entries from hit tracker (called periodically)
local function CleanupHitTracker()
    local currentTime = CurTime()
    for key, lastHit in pairs(kickHitTracker) do
        if (currentTime - lastHit) > KICK_DAMAGE_COOLDOWN * 2 then
            kickHitTracker[key] = nil
        end
    end
end

-- Check if entity can take kick damage
local function CanTakeKickDamage(ent)
    if not IsValid(ent) then return false end
    
    -- Players can take damage
    if ent:IsPlayer() then return true end
    
    -- Ragdolls can take damage if they have a valid owner
    if ent:IsRagdoll() then
        local owner = hg.RagdollOwner(ent)
        return IsValid(owner) and owner:IsPlayer()
    end
    
    return false
end

-- Calculate kick damage based on speed
local function CalculateKickDamage(speed)
    if speed < KICK_SPEED_THRESHOLD then return 0 end
    
    -- Linear scaling from threshold to max damage
    local damage = (speed - KICK_SPEED_THRESHOLD) * KICK_DAMAGE_MULTIPLIER
    return math.min(damage, MAX_KICK_DAMAGE)
end

-- Get appropriate sound for the target
local function GetKickSound(target)
    if target:IsPlayer() then
        return table.Random(KICK_SOUNDS.flesh)
    elseif target:IsRagdoll() then
        return table.Random(KICK_SOUNDS.body)
    else
        return KICK_SOUNDS.generic
    end
end

-- Apply kick damage to target
local function ApplyKickDamage(attacker, target, damage, hitPos, force, physBone)
    if damage <= 0 then return end

    -- Impact sound for the kick (flesh on players, bones on ragdolls). The
    -- GetKickSound helper existed but was never wired up, so hits were silent.
    sound.Play(GetKickSound(target), hitPos, 75, math.random(95, 105), 1)

    -- Create damage info similar to weapon_melee
    local dmginfo = DamageInfo()
    dmginfo:SetAttacker(attacker)
    dmginfo:SetInflictor(attacker.FakeRagdoll or attacker) -- Use ragdoll as inflictor if available
    dmginfo:SetDamage(damage)
    dmginfo:SetDamageForce(force)
    dmginfo:SetDamageType(DMG_CLUB) -- Blunt damage like melee weapons
    dmginfo:SetDamagePosition(hitPos)
    
    -- Apply damage. TakeDamageInfo already runs the HomigradDamage hook, so do
    -- not run it a second time here (that doubled pain/bleeding effects).
    target:TakeDamageInfo(dmginfo)

    -- Add knockback effect similar to weapon_melee
    if target:IsPlayer() or target:IsRagdoll() then
        local targetPlayer = hg.RagdollOwner(target) or target
        if IsValid(targetPlayer) and targetPlayer:IsPlayer() then
            -- velocity scales with the kick force (and thus the distance the
            -- kicked body travels), not with the (capped) damage value
            local forceDir = force:GetNormalized()
            targetPlayer:ViewPunch(Angle(damage * 0.15, 0, 0))
            targetPlayer:SetVelocity(forceDir * (kickForce or 800) * 0.4)
        end
    end
    
    -- Apply physics force to ragdolls
    -- Apply physics force to the specific kicked limb, not the torso
    if target:IsRagdoll() then
        local phys = nil
        if physBone and type(physBone) == 'number' and physBone >= 0 and physBone < target:GetPhysicsObjectCount() then
            phys = target:GetPhysicsObjectNum(physBone)
        end
        if not IsValid(phys) then phys = target:GetPhysicsObject() end
        if IsValid(phys) then
            phys:ApplyForceOffset(force, hitPos)
        end
    end
    -- Add adrenaline to attacker like weapon_melee
    if IsValid(attacker) and attacker.organism then
        local adrenalineGain = math.Clamp(damage * 0.005, 0.02, 0.1)
        attacker.organism.adrenalineAdd = math.min(attacker.organism.adrenalineAdd + adrenalineGain, 4)
    end
end

-- Forward declaration: the helper is defined below but used by the two
-- door-opening functions above it.
local OpenAwayFrom

-- Function to open door faster and restore original speed
local function OpenDoorFaster(door, ragdoll)
    if not IsValid(door) then return end

    -- Play door breaking sounds for normal kicks
    sound.Play("Wood_Crate.Break", door:GetPos(), 60, 100)
    sound.Play("Wood_Furniture.Break", door:GetPos(), 60, 100)

    -- Set faster speed temporarily
    door:SetKeyValue("speed", "400")
    OpenAwayFrom(door, ragdoll)

    -- Restore original speed after 2 seconds
    timer.Simple(2, function()
        if IsValid(door) then
            door:SetKeyValue("speed", "100") -- Default door speed
        end
    end)
end

-- Gentle open for extended legs: the door just swings open (no break sounds).
-- Fire("open") no-ops on already-open doors, so this can never close one.
local function OpenDoorGently(door, ragdoll)
    if not IsValid(door) then return end

    -- Set faster speed temporarily
    door:SetKeyValue("speed", "400")
    OpenAwayFrom(door, ragdoll)

    -- Restore original speed after 2 seconds
    timer.Simple(2, function()
        if IsValid(door) then
            door:SetKeyValue("speed", "100") -- Default door speed
        end
    end)
end

-- Swing a door open AWAY from the kicking body. Plain Fire("open") has no
-- activator here, so a prop_door_rotating can swing into the kicker's face;
-- the openawayfrom input (named-entity trick as in the legkick anim) always
-- opens it the correct way. Brush doors only have Open, so keep that.
OpenAwayFrom = function(door, ragdoll)
    if not IsValid(door) then return end

    if door:GetClass() == "prop_door_rotating" and IsValid(ragdoll) then
        local oldname = ragdoll:GetName()
        ragdoll:SetName((oldname or "") .. ragdoll:EntIndex())
        door:Fire("openawayfrom", ragdoll:GetName(), 0, ragdoll, ragdoll)
        ragdoll:SetName(oldname)
    else
        door:Fire("open", "", 0)
    end
end

-- Function to apply bleeding and random dislocation to ragdoll
local function ApplyInjuriesToRagdoll(ragdoll)
    local owner = hg.RagdollOwner(ragdoll)
    if not IsValid(owner) or not owner.organism then return end
    
    -- Add bleeding (15-25 points)
    owner.organism.bleed = (owner.organism.bleed or 0) + math.random(15, 25)
    
    -- Apply random dislocation (leg, arm, or jaw)
    local dislocations = {
        "llegdislocation",
        "rlegdislocation", 
        "larmdislocation",
        "rarmdislocation",
        "jawdislocation"
    }
    
    local randomDislocation = dislocations[math.random(1, #dislocations)]
    owner.organism[randomDislocation] = true
    
    -- Debug output
    if GetConVar("developer"):GetInt() == 1 then
        print(string.format("[DOOR BREAK] %s suffered %d bleeding and %s from door impact", 
            owner:GetName(), 
            owner.organism.bleed or 0, 
            randomDislocation))
    end
end

-- Main kick damage handler
hook.Add("Ragdoll Collide", "RagdollKickDamage", function(ragdoll, data)
    if ragdoll == data.HitEntity then return end
    if IsValid(ragdoll.AnimModule) then return end
    if data.DeltaTime < 0.25 then return end
    if not ragdoll:IsRagdoll() then return end
    if data.HitEntity:IsPlayerHolding() then return end

    -- Door handling with two different behaviors
    if hgIsDoor(data.HitEntity) then
        if data.Speed > 700 then
            -- High-speed impact: Break door + bleeding + dislocation
            -- Play fire axe door breaking sounds
            sound.Play("Wood_Crate.Break", data.HitEntity:GetPos(), 60, 100)
            sound.Play("Wood_Furniture.Break", data.HitEntity:GetPos(), 60, 100)
            -- The collision HitNormal points back at the kicker, so blasting
            -- along it sent the door flying into the kicker's face. Negate it
            -- so the door flies away from the kick like every other breach
            -- (weapons blast along the aim vector, breach charges along the
            -- charge->door direction).
            hgBlastThatDoor(data.HitEntity, data.HitNormal * -200)
            ApplyInjuriesToRagdoll(ragdoll)
        elseif data.Speed > 400 then
            -- Normal speed impact: Just open door faster
            OpenDoorFaster(data.HitEntity, ragdoll)
        else
            -- Extended legs (kick pose) or the both-legs-extended slide pushing
            -- against a door: swing it open even at walking speed. Leg bones
            -- only, cooldown-gated per door so a body resting against it cannot
            -- spam the input.
            local legsOut = (ragdoll.leftKickStartTime or 0) > 0
                or (ragdoll.rightKickStartTime or 0) > 0
                or ragdoll.hgLegsSlick == true

            if legsOut and data.HitBone then
                local boneName = GetBoneNameFromPhysBone(ragdoll, data.HitBone)
                if boneName and LEG_BONES[boneName] then
                    local door = data.HitEntity
                    local now = CurTime()
                    if (door.hgLegOpenCd or 0) < now then
                        door.hgLegOpenCd = now + 1.5
                        OpenDoorGently(door, ragdoll)
                    end
                end
            end
        end
        return
    end

    -- Get the ragdoll owner for kick damage
    local attacker = hg.RagdollOwner(ragdoll)
    if not IsValid(attacker) or not attacker:IsPlayer() then return end
    
    local target = data.HitEntity
    
    -- Only process if we hit something that can take damage
    if not CanTakeKickDamage(target) then return end
    
    -- Don't damage yourself
    local targetPlayer = hg.RagdollOwner(target) or target
    if attacker == targetPlayer then return end
    
    -- Find which physics bone hit
    local physBone = nil
    for i = 0, ragdoll:GetPhysicsObjectCount() - 1 do
        local phys = ragdoll:GetPhysicsObjectNum(i)
        if phys == data.PhysObject then
            physBone = i
            break
        end
    end
    
    if not physBone then return end
    
    -- Check if it's a kick bone
    local boneName = GetBoneNameFromPhysBone(ragdoll, physBone)
    if not boneName or not KICK_BONES[boneName] then return end
    
    -- Calculate speed and damage
    local speed = data.OurOldVelocity:Length()
    local damage = CalculateKickDamage(speed)
    
    if damage <= 0 then return end
    
    -- Check if kick damage is on cooldown for this attacker-target pair
    if IsKickOnCooldown(attacker, target) then return end
    
    -- Calculate force direction and magnitude
    local forceDir = data.OurOldVelocity:GetNormalized()
    local force = forceDir * damage * 150 -- Similar to weapon_melee force
    
    -- Apply the damage
    ApplyKickDamage(attacker, target, damage, data.HitPos, force, physBone)
    
    -- Record this hit to prevent rapid successive hits
    RecordKickHit(attacker, target)
    
    -- Debug output for developers
    if GetConVar("developer"):GetInt() == 1 then
        local targetPlayer = hg.RagdollOwner(target) or target
        print(string.format("[KICK DAMAGE] %s kicked %s with %s for %.1f damage (speed: %.1f)", 
            attacker:GetName(), 
            targetPlayer:GetName(), 
            boneName, 
            damage, 
            speed))
    end
end)

-- Periodic cleanup of hit tracker to prevent memory leaks
timer.Create("KickDamageCleanup", KICK_DAMAGE_COOLDOWN * 2, 0, function()
    CleanupHitTracker()
end)

print("[RAGDOLL KICK DAMAGE] System loaded successfully with simplified door kicking")
