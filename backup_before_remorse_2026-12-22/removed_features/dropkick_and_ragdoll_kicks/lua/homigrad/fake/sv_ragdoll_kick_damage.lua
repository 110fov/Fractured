-- Ragdoll High-Speed Kick Damage System
-- Handles damage when ragdoll calf/foot bones hit players/ragdolls at high speeds

if not SERVER then return end

-- Configuration
-- Ragdoll kicks are meant to be a nuisance, not a lethal weapon. Keep the
-- damage low so a couple of accidental flops cannot spike pain past the
-- depression threshold.
local KICK_SPEED_THRESHOLD = 500 -- Minimum speed for kick damage
local MAX_KICK_DAMAGE = 5 -- Maximum damage cap
local KICK_DAMAGE_MULTIPLIER = 0.008 -- Speed to damage conversion rate
local KICK_DAMAGE_COOLDOWN = 0.8 -- Cooldown between kick damage hits (seconds)

-- Deliberate mid-air extended-leg kick. Straightening a leg in the air so it
-- leads into a player is a real kick, not a passive flop, so it deals much
-- heavier blunt trauma. Severity scales with impact speed. It only counts when
-- the leg was already extended before contact (never on the first collision
-- right after entering ragdoll) and the body is airborne at the moment of hit.
local AIR_KICK_SPEED_THRESHOLD = 300 -- Minimum speed for the heavy kick
local AIR_KICK_MIN_DAMAGE = 22 -- Floor damage once above the threshold
local AIR_KICK_DAMAGE_MULTIPLIER = 0.08 -- Speed to damage conversion rate (no upper cap)
local AIR_KICK_MAX_EXTEND_TIME = 0.15 -- Held out longer than this before contact is a flop
local AIR_KICK_KNOCKBACK = 900 -- Stronger shove than a passive flop
local AIR_KICK_MAX_KNOCKBACK = 320 -- Cap so the body cannot tunnel out of the map
local AIR_KICK_FORCE_MULTIPLIER = 40 -- Physics push scales slower than damage
-- The push was tuned when the air kick capped at 45 damage. Keep the physics
-- force at that level while the blunt damage itself goes higher.
local AIR_KICK_FORCE_DAMAGE_CAP = 45
-- Extra shove applied directly to the limb that was actually hit, on top of
-- the shared impact force. Makes the struck arm/leg/torso snap back harder
-- without increasing the damage or the body-wide knockback.
local LIMB_PUSH_MULTIPLIER = 4.0
-- Max spine integrity a single dropkick can remove, regardless of speed. The
-- organ trace otherwise fed ~6x this per chest kick and snapped the spine.
-- 0.2 means ~5 chest dropkicks to break the spine (neck is 0.5, so ~3 kicks).
local AIR_KICK_SPINE_CAP = 0.2

-- Debug: print each kick's hit area, damage and dropkick timing to chat.
local cvDropkickDebug = GetConVar("hg_dropkick_debug")
    or CreateConVar("hg_dropkick_debug", "0", FCVAR_ARCHIVE,
        "Print dropkick hit area, damage and timing to chat")

-- Safety net: a dropkick may not launch a body or limb out of the map. Physics
-- speeds above these are clamped for a second after the hit.
local KICKED_RAGDOLL_MAX_SPEED = 1400
local KICKED_RAGDOLL_MAX_ANGULAR = 1400
local kickedRagdollClampUntil = {}

hook.Add("Think", "HG_DropkickRagdollSpeedClamp", function()
    local now = CurTime()
    for rag, untilTime in pairs(kickedRagdollClampUntil) do
        if not IsValid(rag) or now > untilTime then
            kickedRagdollClampUntil[rag] = nil
        else
            for i = 0, rag:GetPhysicsObjectCount() - 1 do
                local phys = rag:GetPhysicsObjectNum(i)
                if IsValid(phys) then
                    local v = phys:GetVelocity()
                    if v:LengthSqr() > KICKED_RAGDOLL_MAX_SPEED * KICKED_RAGDOLL_MAX_SPEED then
                        phys:SetVelocity(v:GetNormalized() * KICKED_RAGDOLL_MAX_SPEED)
                    end
                    local a = phys:GetAngleVelocity()
                    if a:LengthSqr() > KICKED_RAGDOLL_MAX_ANGULAR * KICKED_RAGDOLL_MAX_ANGULAR then
                        phys:SetAngleVelocity(a:GetNormalized() * KICKED_RAGDOLL_MAX_ANGULAR)
                    end
                end
            end
        end
    end
end)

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

-- The mid-air kick only counts when the leg that hit is the leg the player
-- intentionally extended (LMB = left, RMB = right, both = either).
local LEFT_LEG_BONES = {
    ["ValveBiped.Bip01_L_Thigh"] = true,
    ["ValveBiped.Bip01_L_Calf"] = true,
    ["ValveBiped.Bip01_L_Foot"] = true,
}

local RIGHT_LEG_BONES = {
    ["ValveBiped.Bip01_R_Thigh"] = true,
    ["ValveBiped.Bip01_R_Calf"] = true,
    ["ValveBiped.Bip01_R_Foot"] = true,
}

-- Readable names for the debug chat output.
local KICK_AREA_NAMES = {
    ["ValveBiped.Bip01_L_Thigh"] = "left thigh",
    ["ValveBiped.Bip01_L_Calf"] = "left calf",
    ["ValveBiped.Bip01_L_Foot"] = "left foot",
    ["ValveBiped.Bip01_R_Thigh"] = "right thigh",
    ["ValveBiped.Bip01_R_Calf"] = "right calf",
    ["ValveBiped.Bip01_R_Foot"] = "right foot",
    ["ValveBiped.Bip01_Head1"] = "head",
}

-- Readable names for the body part of the VICTIM that was hit.
local BODY_AREA_NAMES = {
    ["ValveBiped.Bip01_Head1"] = "head",
    ["ValveBiped.Bip01_Neck1"] = "neck",
    ["ValveBiped.Bip01_Spine4"] = "upper chest",
    ["ValveBiped.Bip01_Spine2"] = "chest",
    ["ValveBiped.Bip01_Spine1"] = "torso",
    ["ValveBiped.Bip01_Spine"] = "stomach",
    ["ValveBiped.Bip01_Pelvis"] = "pelvis",
    ["ValveBiped.Bip01_L_Clavicle"] = "left shoulder",
    ["ValveBiped.Bip01_R_Clavicle"] = "right shoulder",
    ["ValveBiped.Bip01_L_UpperArm"] = "left upper arm",
    ["ValveBiped.Bip01_R_UpperArm"] = "right upper arm",
    ["ValveBiped.Bip01_L_Forearm"] = "left forearm",
    ["ValveBiped.Bip01_R_Forearm"] = "right forearm",
    ["ValveBiped.Bip01_L_Hand"] = "left hand",
    ["ValveBiped.Bip01_R_Hand"] = "right hand",
    ["ValveBiped.Bip01_L_Thigh"] = "left thigh",
    ["ValveBiped.Bip01_R_Thigh"] = "right thigh",
    ["ValveBiped.Bip01_L_Calf"] = "left calf",
    ["ValveBiped.Bip01_R_Calf"] = "right calf",
    ["ValveBiped.Bip01_L_Foot"] = "left foot",
    ["ValveBiped.Bip01_R_Foot"] = "right foot",
}

-- Organism injury tracking for the debug output. A limb is broken when its
-- organ value reaches 1; dislocations are their own booleans; broken ribs are
-- counted in org.brokenribs.
local INJURY_LIMBS = {
    {key = "lleg", label = "left leg"},
    {key = "rleg", label = "right leg"},
    {key = "larm", label = "left arm"},
    {key = "rarm", label = "right arm"},
}

local function CaptureInjuries(org)
    if not org then return nil end

    local state = {
        ribs = org.brokenribs or 0,
        jaw = org.jawdislocation == true,
        neck = (org.spine3 or 0) >= (hg.organism.fake_spine3 or 0.5),
        spine = (org.spine1 or 0) >= (hg.organism.fake_spine1 or 1)
            or (org.spine2 or 0) >= (hg.organism.fake_spine2 or 1),
        shock = org.shock or 0,
        pain = org.pain or 0,
        painadd = org.painadd or 0,
    }

    for _, limb in ipairs(INJURY_LIMBS) do
        state[limb.key] = (org[limb.key] == 1)
        state[limb.key .. "dislocation"] = org[limb.key .. "dislocation"] == true
    end

    return state
end

local function DescribeNewInjuries(before, after)
    if not before or not after then return "unknown" end

    local parts = {}

    for _, limb in ipairs(INJURY_LIMBS) do
        if after[limb.key] and not before[limb.key] then
            parts[#parts + 1] = limb.label .. " broken"
        end

        if after[limb.key .. "dislocation"] and not before[limb.key .. "dislocation"] then
            parts[#parts + 1] = limb.label .. " dislocated"
        end
    end

    if after.jaw and not before.jaw then
        parts[#parts + 1] = "jaw dislocated"
    end

    local ribsGained = (after.ribs or 0) - (before.ribs or 0)
    if ribsGained > 0 then
        parts[#parts + 1] = string.format("%d rib%s broken (%d total)",
            ribsGained, ribsGained == 1 and "" or "s", after.ribs or 0)
    end

    if after.neck and not before.neck then
        parts[#parts + 1] = "neck broken"
    end

    if after.spine and not before.spine then
        parts[#parts + 1] = "spine broken"
    end

    if #parts == 0 then
        return "no new dislocations or broken bones"
    end

    return table.concat(parts, ", ")
end

-- Sound effects for different impact types - the regular zcity base sets:
-- flesh hits use the HL2 flesh impacts (sv_control :762), ragdoll impacts use
-- the fake-player body impacts (ZBase.Melee2 / legkick).
local KICK_SOUNDS = {
    -- Match the real leg kick in sv_legkick.lua. The old bone/flesh impacts
    -- read as a snap rather than a boot connecting.
    flesh = {
        "weapons/melee/blunt_light1.wav", "weapons/melee/blunt_light2.wav",
        "weapons/melee/blunt_light3.wav", "weapons/melee/blunt_light4.wav",
        "weapons/melee/blunt_light5.wav", "weapons/melee/blunt_light6.wav",
        "weapons/melee/blunt_light7.wav", "weapons/melee/blunt_light8.wav"
    },
    body = {
        "weapons/melee/blunt_light1.wav", "weapons/melee/blunt_light2.wav",
        "weapons/melee/blunt_light3.wav", "weapons/melee/blunt_light4.wav",
        "weapons/melee/blunt_light5.wav", "weapons/melee/blunt_light6.wav",
        "weapons/melee/blunt_light7.wav", "weapons/melee/blunt_light8.wav"
    },
    -- hitting a prop/world surface: keep the surface's own impact sound
    generic = "physics/concrete/concrete_impact_hard3.wav",
}

-- Do not pick a stock flesh/body file a dedicated server does not have.
local function KeepExistingSounds(list)
    local out = {}
    for _, path in ipairs(list) do
        if file.Exists("sound/" .. path, "GAME") then out[#out + 1] = path end
    end
    return #out > 0 and out or list
end

KICK_SOUNDS.flesh = KeepExistingSounds(KICK_SOUNDS.flesh)
KICK_SOUNDS.body = KeepExistingSounds(KICK_SOUNDS.body)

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
    if IsValid(attacker) and attacker:IsPlayer() then
        attacker:SetNWFloat("FracKickHitPow", 1)
        attacker:SetNWFloat("FracKickHitAt", CurTime()) -- hit marker, cl_frac_kick_charge.lua
    end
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

-- A prone ragdoll often reports IsOnGround() as false because its physics root
-- is not a player foot. Prefer the fake controller's real pelvis-to-floor
-- distance and only fall back to a short trace.
local function RagdollGrounded(ragdoll)
    if not IsValid(ragdoll) then return false end
    if ragdoll:IsOnGround() then return true end

    if ragdoll.groundHit == true and (tonumber(ragdoll.groundDist) or 999) <= 40 then
        return true
    end

    local center = ragdoll:WorldSpaceCenter()
    local tr = util.TraceLine({
        start = center + Vector(0, 0, 4),
        endpos = center - Vector(0, 0, 96),
        filter = {ragdoll},
        mask = MASK_SOLID,
    })
    return tr.Hit and (center.z - tr.HitPos.z) <= 50
end

-- Heavy damage for a deliberate mid-air extended-leg kick.
local function CalculateAirKickDamage(speed)
    if speed < AIR_KICK_SPEED_THRESHOLD then return 0 end

    return AIR_KICK_MIN_DAMAGE
        + (speed - AIR_KICK_SPEED_THRESHOLD) * AIR_KICK_DAMAGE_MULTIPLIER
end

-- Was this specific leg deliberately extended before the impact?
-- Returns (isAirKick, flopReason).
local function IsExtendedLegKick(ragdoll, boneName, now)
    if not IsValid(ragdoll) or not boneName then
        return false, "invalid ragdoll or bone"
    end

    local leftStart = ragdoll.leftKickStartTime or 0
    local rightStart = ragdoll.rightKickStartTime or 0

    if LEFT_LEG_BONES[boneName] then
        if leftStart <= 0 then
            if rightStart > 0 then
                return false, "hit with the left leg but extended the right"
            end
            return false, "left leg was not extended"
        end

        local held = now - leftStart
        if held > AIR_KICK_MAX_EXTEND_TIME then
            return false, string.format("left leg extended too early: %.2fs before hit (max %.2fs)",
                held, AIR_KICK_MAX_EXTEND_TIME)
        end

        return true
    end

    if RIGHT_LEG_BONES[boneName] then
        if rightStart <= 0 then
            if leftStart > 0 then
                return false, "hit with the right leg but extended the left"
            end
            return false, "right leg was not extended"
        end

        local held = now - rightStart
        if held > AIR_KICK_MAX_EXTEND_TIME then
            return false, string.format("right leg extended too early: %.2fs before hit (max %.2fs)",
                held, AIR_KICK_MAX_EXTEND_TIME)
        end

        return true
    end

    return false, "hit with a non-extended bone (" .. tostring(boneName) .. ")"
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
local function ApplyKickDamage(attacker, target, damage, hitPos, force, physBone, knockback, victimPhys)
    if damage <= 0 then return end

    -- Impact sound for the kick (flesh on players, bones on ragdolls). The
    -- GetKickSound helper existed but was never wired up, so hits were silent.
    sound.Play(GetKickSound(target), hitPos, 75, math.random(95, 105), 0.40)

    -- Create damage info similar to weapon_melee
    local dmginfo = DamageInfo()
    dmginfo:SetAttacker(attacker)
    dmginfo:SetInflictor(attacker.FakeRagdoll or attacker) -- Use ragdoll as inflictor if available
    dmginfo:SetDamage(damage)
    dmginfo:SetDamageForce(force)
    dmginfo:SetDamageType(DMG_CLUB) -- Blunt damage like melee weapons
    dmginfo:SetDamagePosition(hitPos)
    
    -- Mark the attacker while the hit is processed so the organism's spine
    -- handler can cap how much spine damage this one dropkick may add.
    if knockback then
        attacker.DropkickSpineCap = AIR_KICK_SPINE_CAP
    end

    -- Apply damage. TakeDamageInfo already runs the HomigradDamage hook, so do
    -- not run it a second time here (that doubled pain/bleeding effects).
    target:TakeDamageInfo(dmginfo)

    if knockback then
        attacker.DropkickSpineCap = nil
    end

    -- Add knockback effect similar to weapon_melee
    if target:IsPlayer() or target:IsRagdoll() then
        local targetPlayer = hg.RagdollOwner(target) or target
        if IsValid(targetPlayer) and targetPlayer:IsPlayer() then
            -- velocity scales with the kick force (and thus the distance the
            -- kicked body travels), not with the (capped) damage value
            local forceDir = force:GetNormalized()
            -- Reference-style impact look: a stronger pitch punch plus a small
            -- roll and a short positional screen shake. No bone manipulation.
            local rollDir = (math.random(2) == 1) and 1 or -1
            targetPlayer:ViewPunch(Angle(damage * 0.3, 0, math.Clamp(damage * 0.04, 0, 3) * rollDir))
            util.ScreenShake(hitPos, math.Clamp(damage * 0.06, 0.6, 3), 1.5, 0.35, 150)

            local kbSpeed = (knockback or kickForce or 800) * 0.4

            if knockback then
                -- A dropkick from above points the impact direction at the
                -- floor. Shoving the victim straight down at full speed made
                -- them clip through the world and vanish. Keep the horizontal
                -- push, drop the downward part, and cap the speed.
                local kbDir = Vector(forceDir.x, forceDir.y, 0)
                if kbDir:LengthSqr() < 0.0001 then
                    kbDir = Vector(0, 0, 1)
                else
                    kbDir:Normalize()
                end

                kbSpeed = math.min(kbSpeed, AIR_KICK_MAX_KNOCKBACK)
                targetPlayer:SetVelocity(kbDir * kbSpeed)
            else
                targetPlayer:SetVelocity(forceDir * kbSpeed)
            end
        end
    end
    
    -- Apply physics force to ragdolls
    -- Push the exact limb that was hit (data.HitObject), not the attacker's
    -- limb index. Extra multiplier makes the struck limb snap back harder.
    if target:IsRagdoll() then
        local phys = IsValid(victimPhys) and victimPhys or nil
        if not IsValid(phys) then
            local fallback = target:GetPhysicsObject()
            if IsValid(fallback) then phys = fallback end
        end
        if IsValid(phys) then
            -- Do not hammer an already-ragdolled body down through the floor
            -- on a dropkick; keep the physics push horizontal.
            local push = force * LIMB_PUSH_MULTIPLIER
            if knockback and push.z < 0 then
                push = Vector(push.x, push.y, 0)
            end
            phys:ApplyForceOffset(push, hitPos)
        end

        -- Keep this body from being flung outside the world for the next
        -- second, which is what made victims seem to vanish into thin air.
        kickedRagdollClampUntil[target] = CurTime() + 1
    end
    -- Add adrenaline to attacker like weapon_melee
    if IsValid(attacker) and attacker.organism then
        local adrenalineGain = math.Clamp(damage * 0.005, 0.02, 0.1)
        attacker.organism.adrenalineAdd = math.min(attacker.organism.adrenalineAdd + adrenalineGain, 4)
    end
end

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
local function OpenAwayFrom(door, ragdoll)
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
    if data.DeltaTime < 0.25 then return end
    if not ragdoll:IsRagdoll() then return end
    if data.HitEntity:IsPlayerHolding() then return end

    -- Getup clips drag the body across the floor/walls. Those contacts are
    -- animation noise, not a kick: they must not break doors, cause injuries
    -- or add pain while the player is standing up.
    local anim = ragdoll.AnimModule
    if IsValid(anim) and anim.Seq and tostring(anim.Seq):find("wos_mma_", 1, true) then return end
    if ragdoll.hgPoopSeizure then return end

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
    
    -- Calculate speed first so the kick tier can be chosen.
    local speed = data.OurOldVelocity and data.OurOldVelocity:Length() or 0
    local now = CurTime()

    -- How long the hitting leg had already been extended before impact.
    local extendTime = 0
    if LEFT_LEG_BONES[boneName] and (ragdoll.leftKickStartTime or 0) > 0 then
        extendTime = now - ragdoll.leftKickStartTime
    elseif RIGHT_LEG_BONES[boneName] and (ragdoll.rightKickStartTime or 0) > 0 then
        extendTime = now - ragdoll.rightKickStartTime
    end

    -- A deliberate mid-air leg extension leading into a player is a real kick:
    -- heavier blunt trauma scaled by speed. Passive flops keep the small
    -- nuisance damage above.
    local airKick, flopReason = false, nil
    if RagdollGrounded(ragdoll) then
        flopReason = "ragdoll was on the ground"
    else
        airKick, flopReason = IsExtendedLegKick(ragdoll, boneName, now)
    end

    local damage
    if airKick then
        damage = CalculateAirKickDamage(speed)
    else
        damage = CalculateKickDamage(speed)
    end

    if damage <= 0 then return end

    -- Check if kick damage is on cooldown for this attacker-target pair
    if IsKickOnCooldown(attacker, target) then return end

    -- Calculate force direction and magnitude. The air kick's damage goes up,
    -- but its physics push is capped at the old tuned level so the kick hits
    -- harder without launching bodies further.
    local forceDir = data.OurOldVelocity and data.OurOldVelocity:GetNormalized() or Vector(0, 0, 1)
    local forceMul = airKick and AIR_KICK_FORCE_MULTIPLIER or 150
    local forceDamage = airKick and math.min(damage, AIR_KICK_FORCE_DAMAGE_CAP) or damage
    local force = forceDir * forceDamage * forceMul

    -- A dropkick from above points the damage force into the floor, and the
    -- organism applies that force to the body directly. That let victims get
    -- driven through the world and disappear. Keep only the horizontal part of
    -- the force (or a straight-up fallback for a purely vertical hit), without
    -- rescaling it stronger than before.
    if airKick and force.z < 0 then
        local horizontal = Vector(force.x, force.y, 0)

        if horizontal:LengthSqr() < 1 then
            horizontal = Vector(0, 0, forceDamage * forceMul)
        end

        force = horizontal
    end

    -- Resolve the victim's own physics object that was struck. The old code
    -- reused the attacker's leg index on the victim, which could shove an
    -- unrelated bone and made the hit limb feel disconnected.
    local victimPhys, victimBoneName = nil, nil
    if target:IsRagdoll() and IsValid(data.HitObject) then
        for i = 0, target:GetPhysicsObjectCount() - 1 do
            if target:GetPhysicsObjectNum(i) == data.HitObject then
                victimPhys = data.HitObject
                local bone = target:TranslatePhysBoneToBone(i)
                if bone and bone >= 0 then victimBoneName = target:GetBoneName(bone) end
                break
            end
        end
    end

    -- Capture organ injuries before the hit when the debug output is on, so
    -- the chat line can report exactly what this kick caused.
    local injuriesBefore = cvDropkickDebug:GetBool() and CaptureInjuries(target.organism) or nil

    -- Apply the damage
    ApplyKickDamage(attacker, target, damage, data.HitPos, force, physBone,
        airKick and AIR_KICK_KNOCKBACK or nil, victimPhys)
    
    -- Record this hit to prevent rapid successive hits
    RecordKickHit(attacker, target)

    -- A connected air kick is not a miss, so the stamina penalty for a flopped
    -- dropkick must not fire later when the kick keys are released. Both legs
    -- count as landed: the dropkick connected even if only one leg touched.
    if airKick and hg.Dropkick then
        hg.Dropkick.Landed(ragdoll)
    end
    
    -- Debug: print the hit area, damage and the timing that decided the kick.
    if cvDropkickDebug:GetBool() then
        local victimPlayer = hg.RagdollOwner(target) or target
        local attackerName = IsValid(attacker) and attacker:Nick() or "?"
        local victimName

        if IsValid(victimPlayer) and victimPlayer:IsPlayer() then
            victimName = victimPlayer:Nick()
        elseif IsValid(target) then
            victimName = target:GetClass()
        else
            victimName = "?"
        end

        local kickLimbName = KICK_AREA_NAMES[boneName] or boneName
        local victimAreaName = BODY_AREA_NAMES[victimBoneName] or victimBoneName or "body"

        local ragdollAge = (ragdoll.hgFakeStartTime and (now - ragdoll.hgFakeStartTime)) or -1
        local kickLabel = airKick and "AIR KICK"
            or ("flop: " .. (flopReason or "unknown reason"))

        local hpText = ""
        if IsValid(victimPlayer) and victimPlayer:IsPlayer() then
            hpText = string.format(", victim hp %d", victimPlayer:Health())
        end

        local injuriesAfter = CaptureInjuries(target.organism)
        local injuryText = DescribeNewInjuries(injuriesBefore, injuriesAfter)

        local shock, shockGain = 0, 0
        local pain, painGain = 0, 0

        if injuriesAfter then
            shock = injuriesAfter.shock or 0
            pain = injuriesAfter.pain or 0
        end

        if injuriesBefore and injuriesAfter then
            shockGain = (injuriesAfter.shock or 0) - (injuriesBefore.shock or 0)
            painGain = (injuriesAfter.painadd or 0) - (injuriesBefore.painadd or 0)
        end

        local msg = string.format(
            "[DROP KICK] %s hit %s's %s with %s for %.1f blunt%s | shock %.1f (+%.1f), pain %.1f (+%.1f pending) | legs out %.2fs before hit, ragdoll age %.2fs, %.0f u/s, %s | injuries: %s",
            attackerName, victimName, victimAreaName, kickLimbName, damage, hpText,
            shock, shockGain, pain, painGain,
            extendTime, ragdollAge, speed, kickLabel,
            injuryText)

        PrintMessage(HUD_PRINTTALK, msg)
        print(msg)
    end
end)

-- Periodic cleanup of hit tracker to prevent memory leaks
timer.Create("KickDamageCleanup", KICK_DAMAGE_COOLDOWN * 2, 0, function()
    CleanupHitTracker()
end)

-- ---------------------------------------------------------------------------
-- dropkick_selftest <limb> [u/s]
-- Applies one perfectly executed air dropkick to yourself at the chosen limb,
-- bypassing the collision/timing checks, so the damage can be inspected
-- without a second player. The speed argument is the impact speed in u/s; when
-- omitted it uses the hg_dropkick_selftest_speed convar (default 450).
-- Admin only; it deals the real damage to you.
-- ---------------------------------------------------------------------------
local SELFTEST_DEFAULT_SPEED = 450

local cvSelftestSpeed = GetConVar("hg_dropkick_selftest_speed")
    or CreateConVar("hg_dropkick_selftest_speed", tostring(SELFTEST_DEFAULT_SPEED),
        FCVAR_ARCHIVE, "Impact speed in u/s used by dropkick_selftest when no speed argument is given")

local SELFTEST_LIMBS = {
    leftleg = {bone = "ValveBiped.Bip01_L_Calf", label = "left leg"},
    rightleg = {bone = "ValveBiped.Bip01_R_Calf", label = "right leg"},
    leftarm = {bone = "ValveBiped.Bip01_L_Forearm", label = "left arm"},
    rightarm = {bone = "ValveBiped.Bip01_R_Forearm", label = "right arm"},
    chest = {bone = "ValveBiped.Bip01_Spine2", label = "chest"},
    stomach = {bone = "ValveBiped.Bip01_Spine", label = "stomach"},
    head = {bone = "ValveBiped.Bip01_Head1", label = "head"},
}

local SELFTEST_ALIASES = {
    lleg = "leftleg",
    rleg = "rightleg",
    larm = "leftarm",
    rarm = "rightarm",
    torso = "chest",
    ribs = "chest",
    gut = "stomach",
    abdomen = "stomach",
}

local function SelftestIsAdmin(ply)
    if not IsValid(ply) then return false end
    if ply.IsSuperAdmin and ply:IsSuperAdmin() then return true end
    if ply.IsAdmin and ply:IsAdmin() then return true end
    if ply.IsListenServerHost and ply:IsListenServerHost() then return true end
    return false
end

concommand.Add("dropkick_selftest", function(ply, cmd, args)
    if not IsValid(ply) then
        print("[DROP KICK SELFTEST] Run this from your client console as a player.")
        return
    end

    if not SelftestIsAdmin(ply) then
        ply:ChatPrint("[DROP KICK SELFTEST] Admin only.")
        return
    end

    if not ply:Alive() then
        ply:ChatPrint("[DROP KICK SELFTEST] You must be alive.")
        return
    end

    local key = string.lower(args[1] or ""):gsub("[%s_%-]", "")
    key = SELFTEST_ALIASES[key] or key
    local info = SELFTEST_LIMBS[key]

    if not info then
        ply:ChatPrint("[DROP KICK SELFTEST] usage: dropkick_selftest <leftleg|rightleg|leftarm|rightarm|chest|stomach|head> [u/s]")
        ply:ChatPrint("[DROP KICK SELFTEST] default u/s is hg_dropkick_selftest_speed (" .. tostring(SELFTEST_DEFAULT_SPEED) .. ")")
        return
    end

    -- Explicit second argument wins; otherwise use the persistent convar.
    local speed = tonumber(args[2]) or cvSelftestSpeed:GetFloat()
    speed = math.max(speed, 0)

    local damage = CalculateAirKickDamage(speed)

    if damage <= 0 then
        ply:ChatPrint("[DROP KICK SELFTEST] Speed too low for a dropkick.")
        return
    end

    local boneIdx = ply:LookupBone(info.bone)
    local hitPos = boneIdx and ply:GetBonePosition(boneIdx) or ply:WorldSpaceCenter()

    local forceDir = ply:GetAimVector()
    local forceDamage = math.min(damage, AIR_KICK_FORCE_DAMAGE_CAP)
    local force = forceDir * forceDamage * AIR_KICK_FORCE_MULTIPLIER

    local org = ply.organism
    local injuriesBefore = CaptureInjuries(org)

    ApplyKickDamage(ply, ply, damage, hitPos, force, nil, AIR_KICK_KNOCKBACK)

    local injuriesAfter = CaptureInjuries(org)
    local injuryText = DescribeNewInjuries(injuriesBefore, injuriesAfter)

    local shock, shockGain = 0, 0
    local pain, painGain = 0, 0

    if injuriesAfter then
        shock = injuriesAfter.shock or 0
        pain = injuriesAfter.pain or 0
    end

    if injuriesBefore and injuriesAfter then
        shockGain = (injuriesAfter.shock or 0) - (injuriesBefore.shock or 0)
        painGain = (injuriesAfter.painadd or 0) - (injuriesBefore.painadd or 0)
    end

    local hpText = string.format(", hp %d", ply:Health())

    local msg = string.format(
        "[DROP KICK SELFTEST] dropkicked own %s for %.1f blunt at %.0f u/s%s | shock %.1f (+%.1f), pain %.1f (+%.1f pending) | injuries: %s",
        info.label, damage, speed, hpText,
        shock, shockGain, pain, painGain, injuryText)

    PrintMessage(HUD_PRINTTALK, msg)
    print(msg)
end, function(cmd, args)
    if #args <= 1 then
        return {"leftleg", "rightleg", "leftarm", "rightarm", "chest", "stomach", "head"}
    end
end)

print("[RAGDOLL KICK DAMAGE] System loaded successfully with simplified door kicking")
