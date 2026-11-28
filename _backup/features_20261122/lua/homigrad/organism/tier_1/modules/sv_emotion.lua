if SERVER then
    hg = hg or {}
    hg.organism = hg.organism or {}
    hg.organism.module = hg.organism.module or {}

    -- Network strings for client communication
    util.AddNetworkString("emotion_thought")

    hg.organism.module.emotion = {}
    local module = hg.organism.module.emotion

    -- Emotional thoughts for different states
    local anxietyThoughts = {
        "My heart won't stop racing...",
        "Something bad is going to happen...",
        "I can't catch my breath...",
        "Why am I so nervous?",
        "I need to get out of here...",
        "Someone is looking at me...",
        "What if I mess this up?",
        "I feel like I'm losing control..."
    }

    -- Experience-based thoughts: reactions to what is actually happening
    -- to the body right now (blood loss, broken bones, hunger, cold)
    local bloodlossThoughts = {
        "I'm losing too much blood...",
        "My vision is going dark...",
        "So cold... so tired...",
        "I can feel myself fading...",
        "Everything sounds far away...",
        "I need to stop the bleeding...",
        "Not like this...",
        "My head is spinning..."
    }

    local injuryThoughts = {
        "My bones are shattered...",
        "It hurts to even move...",
        "I can't put any weight on it...",
        "Everything is broken...",
        "The pain won't stop...",
        "I'm falling apart...",
        "I can't do this anymore...",
        "Just breathe through it..."
    }

    local starvingThoughts = {
        "I'm so hungry...",
        "I need to find food...",
        "My stomach is killing me...",
        "I can't remember my last meal...",
        "I'm wasting away...",
        "I can't think straight..."
    }

    local freezingThoughts = {
        "I'm freezing...",
        "I can't stop shivering...",
        "I need to get warm...",
        "My fingers won't move...",
        "It's so cold...",
        "I can't feel my face..."
    }

    -- Thought colors by category
    local thoughtColors = {
        anxiety = Color(230, 200, 90, 255),
        sorrow = Color(120, 170, 230, 255),
        combined = Color(200, 120, 220, 255),
        experience = Color(255, 120, 90, 255),
    }

    -- Thought display with the same visible status-text style as the
    -- artery/limb thoughts, delayed and deduped through the notify system
    -- DISABLED: the mid-screen thought popups were unwanted (they read as
    -- bugs); the emotion system itself (pain penalties, crying) still runs
    local function ShowEmotionalThought(ply, thought, intensity, category)
        if true then return end

        --[[
        if not IsValid(ply) or not ply:Alive() then return end
        
        -- Add some randomness to avoid spam
        if math.random() > 0.75 then return end
        
        local clr = thoughtColors[category] or thoughtColors.combined

        if ply.Notify then
            -- (msg, dedup delay, msgKey, showTime, func, clr) — showTime 0 = immediate
            pcall(ply.Notify, ply, thought, 0.5, "emotion_thought_" .. (category or "combined"), 0, nil, clr)
        else
            local shakeIntensity = math.min(intensity * 2, 3)
            local duration = math.random(8, 15)
            
            -- Send network message to client for thought display
            net.Start("emotion_thought")
            net.WriteString(thought)
            net.WriteFloat(shakeIntensity)
            net.WriteUInt(duration, 8)
            net.Send(ply)
        end
        ]]
    end

    -- Module initialization
    module[1] = function(org)
        -- Initialize emotional states
        org.emotionalIntensity = 0
        org.lastThoughtTime = 0
        org.thoughtInterval = math.random(15, 30)
        org.movementPenalty = 0
        org.staminaPenalty = 0
        org.blinkRateIncrease = 0
        org.blurIntensity = 0
        org.grayscaleIntensity = 0
    end

    -- Module tick function
    module[2] = function(owner, org, mulTime)
        if not org.alive or (owner:IsPlayer() and not owner:Alive()) then
            return
        end

        -- Defensive initialization in case module[1] hasn't run yet
        org.lastThoughtTime = org.lastThoughtTime or 0
        org.thoughtInterval = org.thoughtInterval or math.random(15, 30)
        org.emotionalIntensity = org.emotionalIntensity or 0

        -- Calculate overall emotional intensity (0-1). Depression values
        -- (sorrow/despair) were removed, so this is anxiety/fear/guilt only.
        local anxietyWeight = org.anxiety or 0
        local fearWeight = org.fear or 0
        local guiltWeight = org.guilt or 0
        
        -- Calculate weighted emotional intensity
        org.emotionalIntensity = math.min(
            (anxietyWeight * 0.6 + 
             fearWeight * 0.3 + 
             guiltWeight * 0.1), 1)
        
        -- Apply emotional effects based on intensity
        if org.emotionalIntensity > 0.1 then
            -- Movement speed reduction
            org.movementPenalty = math.min(org.emotionalIntensity * 0.4, 0.3) -- Max 30% speed reduction
            
            -- Stamina reduction
            org.staminaPenalty = math.min(org.emotionalIntensity * 0.3, 0.25) -- Max 25% stamina penalty
            
            -- Increased blink rate
            org.blinkRateIncrease = math.min(org.emotionalIntensity * 3, 3) -- Max 3x blink rate
            
            -- Blurry vision
            org.blurIntensity = math.min(org.emotionalIntensity * 0.6, 0.5) -- Max 50% blur
            
            -- Grayscale vision (black and white)
            org.grayscaleIntensity = math.min(org.emotionalIntensity * 0.9, 0.9) -- Max 90% grayscale

            -- Ambient despair loop and auto-cry removed with the depression features.
        else
            -- Reset effects when emotional intensity is low
            -- Ensure variables exist before using math.Approach
            org.movementPenalty = math.Approach(org.movementPenalty or 0, 0, mulTime * 0.1)
            org.staminaPenalty = math.Approach(org.staminaPenalty or 0, 0, mulTime * 0.1)
            org.blinkRateIncrease = math.Approach(org.blinkRateIncrease or 0, 0, mulTime * 0.2)
            org.blurIntensity = math.Approach(org.blurIntensity or 0, 0, mulTime * 0.1)
            org.grayscaleIntensity = math.Approach(org.grayscaleIntensity or 0, 0, mulTime * 0.02)
        end

        -- Show emotional thoughts. Experiences (blood loss, broken bones,
        -- hunger, cold) trigger thoughts on their own — they shouldn't have
        -- to wait for the slow-building emotion values.
        if CurTime() > (org.lastThoughtTime or 0) + (org.thoughtInterval or 30) then
            org.lastThoughtTime = CurTime()
            org.thoughtInterval = math.random(15, 30)
            
            local thoughtIntensity = org.emotionalIntensity
            local selectedThought
            local category
            
            -- Use the actual emotion values from the organism
            local currentAnxiety = org.anxiety or 0
            
            -- Experiences first: reactions to the current state of the body
            local bloodLoss = (org.blood or 5000) < 2600
            local brokenBones = org.lleg == 1 or org.rleg == 1 or org.larm == 1 or org.rarm == 1
                or org.spine2 == 1 or org.spine3 == 1 or org.otrub
            local starving = (org.hungry or 0) > 75
            local freezing = org.temperature and org.temperature < 30

            if bloodLoss then
                category = "experience"
                selectedThought = table.Random(bloodlossThoughts)
            elseif brokenBones then
                category = "experience"
                selectedThought = table.Random(injuryThoughts)
            elseif starving then
                category = "experience"
                selectedThought = table.Random(starvingThoughts)
            elseif freezing then
                category = "experience"
                selectedThought = table.Random(freezingThoughts)
            elseif currentAnxiety > 0.2 then
                -- Anxiety-dominant thoughts
                category = "anxiety"
                selectedThought = table.Random(anxietyThoughts)
            end
            
            if selectedThought and IsValid(owner) then
                ShowEmotionalThought(owner, selectedThought, thoughtIntensity, category)
            end
        end
        
        -- Apply penalties to existing systems (with death check)
        if (org.movementPenalty or 0) > 0 and IsValid(owner) and owner:Alive() then
            org.immobilization = (org.immobilization or 0) + (org.movementPenalty or 0) * 0.5
        end
        
        -- Apply stamina penalty if stamina system exists (with death check and rate limiting)
        if (org.staminaPenalty or 0) > 0 and org.stamina and IsValid(owner) and owner:Alive() then
            -- Only apply stamina drain once per second to prevent instant passout
            org.lastStaminaDrain = org.lastStaminaDrain or 0
            if CurTime() - org.lastStaminaDrain >= 1.0 then
                local staminaReduction = org.staminaPenalty * 2 -- Reduced from 10 to 2
                org.stamina[1] = math.max(org.stamina[1] - staminaReduction, 0)
                org.lastStaminaDrain = CurTime()
            end
        end
        
        -- Network emotional state to client
        if IsValid(owner) then
            owner:SetNetVar("emotionalIntensity", org.emotionalIntensity or 0)
            owner:SetNetVar("grayscaleIntensity", org.grayscaleIntensity or 0)
            owner:SetNetVar("blurIntensity", org.blurIntensity or 0)
            owner:SetNetVar("blinkRateIncrease", org.blinkRateIncrease or 0)
        end
    end

    -- PlayerDeath hook for killing emotional response
    hook.Add("PlayerDeath", "EmotionKillingResponse", function(victim, inflictor, attacker)
        if not IsValid(attacker) or not attacker:IsPlayer() or attacker == victim then return end
        
        local org = attacker.organism
        if not org then return end
        
        -- Check if this was a player kill (not environmental, suicide, etc)
        if IsValid(inflictor) and (inflictor:IsWeapon() or (inflictor:IsPlayer() and inflictor == attacker)) then
            -- Check if attacker is a traitor in homicide mode (prevent sorrow for traitors)
            local isTraitor = attacker.isTraitor or false
            local isMainTraitor = attacker.MainTraitor or false
            
            -- Base emotional response to killing (depression systems removed).
            local killAnxiety = 0.05
            local killGuilt = 0.04
            
            -- Reduce emotional impact for traitors (they are desensitized to killing)
            if isTraitor then
                killAnxiety = killAnxiety * 0.7 -- 30% reduction in anxiety
                killGuilt = killGuilt * 0.2 -- 80% reduction in guilt
            end
            
            -- Increase anxiety and guilt from killing (but less for traitors)
            org.anxiety = math.min(org.anxiety + killAnxiety, 1)
            org.guilt = math.min(org.guilt + killGuilt, 1)
            
            -- Additional guilt if victim was teammate (but reduced for traitors)
            if attacker:Team() == victim:Team() then
                org.guilt = math.min(org.guilt + killGuilt * (isTraitor and 0.4 or 0.8), 1)
            end
            
            -- Notify player of emotional impact (only for non-traitors)
            if not isTraitor then
                attacker:Notify("The weight of your actions settles in...", 8, "killing")
            end
        end
    end)

    -- PlayerDeath hook for witnessing death
    hook.Add("PlayerDeath", "EmotionDeathWitness", function(victim, inflictor, attacker)
        if not IsValid(victim) or not victim:IsPlayer() then return end
        
        -- Find all players who can see the death
        for _, witness in ipairs(player.GetAll()) do
            if IsValid(witness) and witness:Alive() and witness ~= victim then
                local org = witness.organism
                if org then
                    -- Check if witness can see the death (within reasonable distance and line of sight)
                    local witnessPos = witness:GetPos()
                    local victimPos = victim:GetPos()
                    local distance = witnessPos:Distance(victimPos)
                    
                    -- Only affect witnesses within 2000 units who can see the victim
                    if distance < 2000 then
                        local trace = util.TraceLine({
                            start = witnessPos + witness:EyeAngles():Forward() * 50,
                            endpos = victimPos + Vector(0, 0, 30), -- Aim at head height
                            filter = {witness, victim},
                            mask = MASK_SOLID_BRUSHONLY
                        })
                        
                        -- If trace hit is close to victim or nothing blocked the view
                        if not trace.Hit or trace.HitPos:Distance(victimPos) < 100 then
                            -- Increase anxiety from witnessing death
                            local emotionIntensity = math.min(distance / 2000, 1) -- Closer = more intense
                            local baseIncrease = (1 - emotionIntensity) * 0.06 -- Inverse relationship with distance
                            
                            org.anxiety = math.min(org.anxiety + baseIncrease, 1)
                            
                            -- Fear response to violent deaths
                            if IsValid(inflictor) and (inflictor:IsWeapon() or inflictor:GetClass():find("weapon")) then
                                org.fear = math.min(org.fear + baseIncrease * 0.6, 1)
                            end
                        end
                    end
                end
            end
        end
    end)

    -- Unified emotion testing command
    concommand.Add("hg_emotion", function(ply, cmd, args)
        if not IsValid(ply) or not ply:IsPlayer() then return end
        
        local mode = args[1] or "help"
        local intensity = tonumber(args[2]) or 0.8
        
        if not ply.organism then
            ply:ChatPrint("Error: No organism system found!")
            return
        end
        
        if mode == "help" then
            ply:ChatPrint("=== EMOTION TEST COMMAND ===")
            ply:ChatPrint("hg_emotion set <emotion> <intensity> - Set specific emotion (0-1)")
            ply:ChatPrint("  Emotions: anxiety, fear, guilt, all")
            ply:ChatPrint("hg_emotion extreme <type> - Maximum emotional states")
            ply:ChatPrint("  Types: panic, trauma, all")
            ply:ChatPrint("hg_emotion buildup - Gradually increase emotions over time")
            ply:ChatPrint("hg_emotion clear - Reset all emotions to zero")
            ply:ChatPrint("Examples:")
            ply:ChatPrint("  hg_emotion set anxiety 0.5")
            ply:ChatPrint("  hg_emotion extreme panic")
            return
        end
        
        if mode == "set" then
            -- Set specific emotion
            local emotion = args[2] or "anxiety"
            local value = math.Clamp(tonumber(args[3]) or 0.8, 0, 1)
            
            if emotion == "anxiety" then
                ply.organism.anxiety = value
            elseif emotion == "fear" then
                ply.organism.fear = value
            elseif emotion == "guilt" then
                ply.organism.guilt = value
            elseif emotion == "all" then
                ply.organism.anxiety = value
                ply.organism.fear = value * 0.9
                ply.organism.guilt = value * 0.7
            else
                ply:ChatPrint("Invalid emotion: " .. emotion)
                return
            end
            ply:ChatPrint("Set " .. emotion .. " to " .. value)
            
        elseif mode == "extreme" then
            -- Maximum emotional states
            local extremeType = args[2] or "all"
            
            if extremeType == "panic" then
                ply.organism.anxiety = 1.0
                ply.organism.fear = 0.9
                ply:ChatPrint("PANIC MODE: Maximum anxiety and fear!")
            elseif extremeType == "trauma" then
                ply.organism.anxiety = 0.8
                ply.organism.fear = 0.6
                ply.organism.guilt = 0.5
                ply:ChatPrint("TRAUMA MODE: High intensity across all emotions!")
            else -- "all" or default
                ply.organism.anxiety = 1.0
                ply.organism.fear = 1.0
                ply.organism.guilt = 1.0
                ply:ChatPrint("MAXIMUM OVERLOAD: All emotions at maximum!")
            end
            
        elseif mode == "buildup" then
            -- Gradual emotional buildup
            ply.organism.anxiety = 0.2
            ply.organism.fear = 0.1
            ply.organism.guilt = 0.05
            
            ply:ChatPrint("BUILDUP: Emotions will increase over time...")
            
            -- Create timer for gradual increase
            local timerName = "emotion_buildup_" .. ply:SteamID()
            if timer.Exists(timerName) then timer.Remove(timerName) end
            
            timer.Create(timerName, 2, 0, function()
                if not IsValid(ply) or not ply.organism then
                    timer.Remove(timerName)
                    return
                end
                
                -- Gradually increase emotions
                ply.organism.anxiety = math.min(ply.organism.anxiety + 0.05, 0.8)
                ply.organism.fear = math.min(ply.organism.fear + 0.02, 0.5)
                ply.organism.guilt = math.min(ply.organism.guilt + 0.01, 0.3)
                
                -- Stop when reaching high intensity
                if ply.organism.anxiety >= 0.7 then
                    ply:ChatPrint("BUILDUP COMPLETE: High emotional intensity reached!")
                    timer.Remove(timerName)
                end
            end)
            
        elseif mode == "clear" then
            -- Reset all emotions
            ply.organism.anxiety = 0
            ply.organism.fear = 0
            ply.organism.guilt = 0
            ply.organism.happiness = 0
            ply.organism.anger = 0
            ply.organism.hope = 0
            ply.organism.rage = 0
            ply.organism.calm = 0
            ply.organism.relief = 0
            ply:ChatPrint("All emotions cleared!")
            
        else
            ply:ChatPrint("Unknown mode: " .. mode)
            ply:ChatPrint("Use 'hg_emotion help' for usage instructions")
        end
    end)

end
