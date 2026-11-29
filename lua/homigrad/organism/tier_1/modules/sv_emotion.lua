if SERVER then
    hg = hg or {}
    hg.organism = hg.organism or {}
    hg.organism.module = hg.organism.module or {}

    -- Network strings for client communication
    util.AddNetworkString("emotion_thought")
    util.AddNetworkString("emotion_ambient")
    util.AddNetworkString("emotion_music")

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

    local sorrowThoughts = {
        "Everything feels pointless...",
        "I miss how things used to be...",
        "What's the point anymore?",
        "I feel so empty inside...",
        "Nothing brings me joy...",
        "I'm so tired of feeling this way...",
        "I just want to disappear...",
        "Why does everything hurt so much?"
    }

    local combinedThoughts = {
        "I FUCKING DONT MATTER...",
        "WHY.. WHY?",
        "I'm drowning in my own thoughts...",
        "This pain is unbearable...",
        "I just want it all to stop...",
        "Why can't I be normal?",
        "I'm broken beyond repair...",
        "There's no escape from this..."
    }

    -- Thought display function with shaking effect
    local function ShowEmotionalThought(ply, thought, intensity)
        if not IsValid(ply) or not ply:Alive() then return end
        
        -- Add some randomness to avoid spam
        if math.random() > 0.3 then return end
        
        -- Calculate shake intensity based on emotional intensity
        local shakeIntensity = math.min(intensity * 2, 3)
        local duration = math.random(8, 15)
        
        -- Send network message to client for thought display
        net.Start("emotion_thought")
        net.WriteString(thought)
        net.WriteFloat(shakeIntensity)
        net.WriteUInt(duration, 8)
        net.Send(ply)
    end

    -- Crying function
    local function StartCrying(ply)
        if not IsValid(ply) or not ply:Alive() then return end
        
        local org = ply.organism
        if not org then return end
        
        -- Check if enough time has passed since last cry
        local cryCooldown = 60 -- 1 minute cooldown
        if (org.lastCryTime or 0) + cryCooldown > CurTime() then return end
        
        -- Check if player has enough sorrow to cry
        if org.sorrow < 0.3 then return end
        
        -- Start crying
        org.isCrying = true
        org.lastCryTime = CurTime()
        org.cryDuration = math.random(8, 15)
        org.cryEndTime = CurTime() + org.cryDuration
        
        -- Apply viewpunch (similar to vomiting)
        local punchIntensity = 0.5
        ply:ViewPunch(Angle(punchIntensity * 5, 0, 0))
        
        -- Play crying sound based on gender
        local gender = ThatPlyIsFemale(ply) and "female" or "male"
        local crySound = gender .. "cry.mp3"
        
        -- Emit sound that can be heard from medium range
        ply:EmitSound(crySound, 70, 100, 0.8, CHAN_VOICE)
        
        -- Reduce sorrow over time during crying
        org.sorrowReductionRate = 0.02 -- Reduces sorrow by 2% per second while crying
        
        -- Notify player
        ply:Notify("You can't hold back the tears...", 10, "crying")
        
        -- Network the crying state
        ply:SetNetVar("isCrying", true)
    end

    -- Module initialization
    module[1] = function(org)
        -- Initialize emotional states
        org.emotionalIntensity = 0
        org.lastCryTime = 0
        org.isCrying = false
        org.cryDuration = 0
        org.cryEndTime = 0
        org.sorrowReductionRate = 0
        org.lastThoughtTime = 0
        org.thoughtInterval = math.random(15, 30)
        org.movementPenalty = 0
        org.staminaPenalty = 0
        org.blinkRateIncrease = 0
        org.blurIntensity = 0
        org.grayscaleIntensity = 0
        org.ambientSadPlaying = false
        org.emotionalMusicPlaying = false
    end

    -- Module tick function
    module[2] = function(owner, org, mulTime)
        if not org.alive or (owner:IsPlayer() and not owner:Alive()) then
            org.isCrying = false
            org.ambientSadPlaying = false
            org.emotionalMusicPlaying = false
            if IsValid(owner) then
                owner:SetNetVar("isCrying", false)
                owner:SetNetVar("ambientSadPlaying", false)
                owner:SetNetVar("emotionalMusicPlaying", false)
            end
            return
        end

        -- Calculate overall emotional intensity (0-1)
        local anxietyWeight = org.anxiety or 0
        local sorrowWeight = org.sorrow or 0
        local despairWeight = org.despair or 0
        local fearWeight = org.fear or 0
        local guiltWeight = org.guilt or 0
        
        -- Calculate weighted emotional intensity
        org.emotionalIntensity = math.min(
            (anxietyWeight * 0.25 + 
             sorrowWeight * 0.35 + 
             despairWeight * 0.25 + 
             fearWeight * 0.1 + 
             guiltWeight * 0.05), 1)
        
        -- Handle crying state
        if org.isCrying then
            if CurTime() > org.cryEndTime then
                -- Stop crying
                org.isCrying = false
                org.sorrowReductionRate = 0
                if IsValid(owner) then
                    owner:SetNetVar("isCrying", false)
                end
            else
                -- Continue crying - reduce sorrow
                org.sorrow = math.max(org.sorrow - org.sorrowReductionRate * mulTime, 0)
                org.sorrowadd = (org.sorrowadd or 0) - org.sorrowReductionRate * mulTime
                
                -- Apply crying effects
                org.blurIntensity = math.min((org.blurIntensity or 0) + 0.1 * mulTime, 0.5)
                org.blinkRateIncrease = math.min((org.blinkRateIncrease or 0) + 0.2 * mulTime, 2)
                
                -- Occasional viewpunch while crying
                if math.random() < 0.1 then
                    owner:ViewPunch(Angle(math.random(-2, 2), math.random(-1, 1), 0))
                end
            end
        end
        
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
            
            -- Play emotional music when fully grayscale (theyouthinmyblood.mp3)
            if (org.grayscaleIntensity or 0) >= 0.8 and not org.emotionalMusicPlaying then
                org.emotionalMusicPlaying = true
                if IsValid(owner) then
                    owner:SetNetVar("emotionalMusicPlaying", true)
                    -- Play emotional music to client (mutes dynamic music)
                    net.Start("emotion_music")
                    net.WriteBool(true)
                    net.Send(owner)
                end
            elseif (org.grayscaleIntensity or 0) < 0.8 and org.emotionalMusicPlaying then
                org.emotionalMusicPlaying = false
                if IsValid(owner) then
                    owner:SetNetVar("emotionalMusicPlaying", false)
                    -- Stop emotional music
                    net.Start("emotion_music")
                    net.WriteBool(false)
                    net.Send(owner)
                end
            end

            -- Ambient despair loop control based on sorrow/despair
            local ambientShouldPlay = (org.sorrow or 0) >= 0.6 or (org.despair or 0) >= 0.6
            if ambientShouldPlay and not org.ambientSadPlaying then
                org.ambientSadPlaying = true
                if IsValid(owner) then
                    owner:SetNetVar("ambientSadPlaying", true)
                    net.Start("emotion_ambient")
                    net.WriteBool(true)
                    net.Send(owner)
                end
            elseif (not ambientShouldPlay) and org.ambientSadPlaying then
                org.ambientSadPlaying = false
                if IsValid(owner) then
                    owner:SetNetVar("ambientSadPlaying", false)
                    net.Start("emotion_ambient")
                    net.WriteBool(false)
                    net.Send(owner)
                end
            end
            
            -- Show emotional thoughts
            if CurTime() > org.lastThoughtTime + org.thoughtInterval then
                org.lastThoughtTime = CurTime()
                org.thoughtInterval = math.random(15, 30)
                
                local thoughtIntensity = org.emotionalIntensity
                local selectedThought
                
                -- Use the actual emotion values from the organism
                local currentAnxiety = org.anxiety or 0
                local currentSorrow = org.sorrow or 0
                
                if currentAnxiety > 0.5 and currentSorrow > 0.5 then
                    -- Combined anxiety and sorrow thoughts
                    selectedThought = table.Random(combinedThoughts)
                elseif currentAnxiety > currentSorrow then
                    -- Anxiety-dominant thoughts
                    selectedThought = table.Random(anxietyThoughts)
                elseif currentSorrow > 0.3 then
                    -- Sorrow-dominant thoughts
                    selectedThought = table.Random(sorrowThoughts)
                end
                
                if selectedThought and IsValid(owner) then
                    ShowEmotionalThought(owner, selectedThought, thoughtIntensity)
                end
            end
            
            -- Auto-cry when sorrow is very high
            if org.sorrow > 0.7 and not org.isCrying and math.random() < 0.03 then
                StartCrying(owner)
            end
        else
            -- Reset effects when emotional intensity is low
            -- Ensure variables exist before using math.Approach
            org.movementPenalty = math.Approach(org.movementPenalty or 0, 0, mulTime * 0.1)
            org.staminaPenalty = math.Approach(org.staminaPenalty or 0, 0, mulTime * 0.1)
            org.blinkRateIncrease = math.Approach(org.blinkRateIncrease or 0, 0, mulTime * 0.2)
            org.blurIntensity = math.Approach(org.blurIntensity or 0, 0, mulTime * 0.1)
            org.grayscaleIntensity = math.Approach(org.grayscaleIntensity or 0, 0, mulTime * 0.02)
            
            -- Stop emotional music if playing
            if org.emotionalMusicPlaying then
                org.emotionalMusicPlaying = false
                if IsValid(owner) then
                    owner:SetNetVar("emotionalMusicPlaying", false)
                    net.Start("emotion_music")
                    net.WriteBool(false)
                    net.Send(owner)
                end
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
            
            -- Base emotional response to killing
            local killSorrow = 0.25
            local killAnxiety = 0.20
            local killGuilt = 0.15
            
            -- Reduce emotional impact for traitors (they are desensitized to killing)
            if isTraitor then
                killSorrow = killSorrow * 0.1 -- 90% reduction in sorrow for traitors
                killAnxiety = killAnxiety * 0.7 -- 30% reduction in anxiety
                killGuilt = killGuilt * 0.2 -- 80% reduction in guilt
            end
            
            -- Increase sorrow and anxiety from killing (but much less for traitors)
            org.sorrow = math.min(org.sorrow + killSorrow, 1)
            org.anxiety = math.min(org.anxiety + killAnxiety, 1)
            org.guilt = math.min(org.guilt + killGuilt, 1)
            
            -- Additional sorrow if victim was teammate (but reduced for traitors)
            if attacker:Team() == victim:Team() then
                local teammateMultiplier = isTraitor and 0.3 or 0.5
                org.sorrow = math.min(org.sorrow + killSorrow * teammateMultiplier, 1)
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
                            -- Increase anxiety and sorrow from witnessing death
                            local emotionIntensity = math.min(distance / 2000, 1) -- Closer = more intense
                            local baseIncrease = (1 - emotionIntensity) * 0.2 -- Inverse relationship with distance
                            
                            org.anxiety = math.min(org.anxiety + baseIncrease, 1)
                            org.sorrow = math.min(org.sorrow + baseIncrease * 0.8, 1)
                            
                            -- Additional sorrow if victim was a friend/teammate
                            if witness:IsPlayer() and victim:IsPlayer() and witness:Team() == victim:Team() then
                                org.sorrow = math.min(org.sorrow + baseIncrease * 0.5, 1)
                            end
                            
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
            ply:ChatPrint("hg_emotion cry - Trigger crying with moderate sorrow/anxiety")
            ply:ChatPrint("hg_emotion set <emotion> <intensity> - Set specific emotion (0-1)")
            ply:ChatPrint("  Emotions: anxiety, sorrow, despair, fear, guilt, all")
            ply:ChatPrint("hg_emotion extreme <type> - Maximum emotional states")
            ply:ChatPrint("  Types: panic, depression, trauma, all")
            ply:ChatPrint("hg_emotion buildup - Gradually increase emotions over time")
            ply:ChatPrint("hg_emotion clear - Reset all emotions to zero")
            ply:ChatPrint("Examples:")
            ply:ChatPrint("  hg_emotion set anxiety 0.5")
            ply:ChatPrint("  hg_emotion extreme panic")
            return
        end
        
        if mode == "cry" then
            -- Trigger crying with moderate emotional state
            ply.organism.sorrow = 0.8
            ply.organism.anxiety = 0.6
            StartCrying(ply)
            ply:ChatPrint("Crying activated - sorrow: 0.8, anxiety: 0.6")
            
        elseif mode == "set" then
            -- Set specific emotion
            local emotion = args[2] or "anxiety"
            local value = math.Clamp(tonumber(args[3]) or 0.8, 0, 1)
            
            if emotion == "anxiety" then
                ply.organism.anxiety = value
            elseif emotion == "sorrow" then
                ply.organism.sorrow = value
            elseif emotion == "despair" then
                ply.organism.despair = value
            elseif emotion == "fear" then
                ply.organism.fear = value
            elseif emotion == "guilt" then
                ply.organism.guilt = value
            elseif emotion == "all" then
                ply.organism.anxiety = value
                ply.organism.sorrow = value * 1.2
                ply.organism.despair = value * 0.8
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
                ply.organism.despair = 0.3
                ply:ChatPrint("PANIC MODE: Maximum anxiety and fear!")
            elseif extremeType == "depression" then
                ply.organism.sorrow = 1.0
                ply.organism.despair = 0.9
                ply.organism.guilt = 0.7
                ply:ChatPrint("DEPRESSION MODE: Maximum sorrow and despair!")
            elseif extremeType == "trauma" then
                ply.organism.anxiety = 0.8
                ply.organism.sorrow = 0.9
                ply.organism.despair = 0.8
                ply.organism.fear = 0.6
                ply.organism.guilt = 0.5
                ply:ChatPrint("TRAUMA MODE: High intensity across all emotions!")
            else -- "all" or default
                ply.organism.anxiety = 1.0
                ply.organism.sorrow = 1.0
                ply.organism.despair = 1.0
                ply.organism.fear = 1.0
                ply.organism.guilt = 1.0
                ply:ChatPrint("MAXIMUM OVERLOAD: All emotions at maximum!")
            end
            
        elseif mode == "buildup" then
            -- Gradual emotional buildup
            ply.organism.anxiety = 0.2
            ply.organism.sorrow = 0.1
            ply.organism.despair = 0.1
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
                ply.organism.sorrow = math.min(ply.organism.sorrow + 0.03, 0.7)
                ply.organism.despair = math.min(ply.organism.despair + 0.04, 0.6)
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
            ply.organism.sorrow = 0
            ply.organism.despair = 0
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
