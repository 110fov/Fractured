if CLIENT then
    -- Emotional visual effects
    local emotionTab = {
        ["$pp_colour_addr"] = 0,
        ["$pp_colour_addg"] = 0,
        ["$pp_colour_addb"] = 0,
        ["$pp_colour_brightness"] = 0,
        ["$pp_colour_contrast"] = 1,
        ["$pp_colour_colour"] = 1,
        ["$pp_colour_mulr"] = 0,
        ["$pp_colour_mulg"] = 0,
        ["$pp_colour_mulb"] = 0
    }

    -- Emotional thought display removed - using notify instead

    -- Ambient sound handling
    local ambientSadSound = nil
    local ambientSadVolume = 0

    -- Emotional thoughts used to pop up as light-bulb notifications; those
    -- popups are removed. The message is still read so the net stream stays in step.
    net.Receive("emotion_thought", function()
        net.ReadString()
        net.ReadFloat()
        net.ReadUInt(8)
    end)

    -- Receive ambient sound control from server
    net.Receive("emotion_ambient", function()
        local shouldPlay = net.ReadBool()
        do return end -- emotions silenced for now (to be remade)

        if shouldPlay and not ambientSadSound then
            -- Create ambient sound
            ambientSadSound = CreateSound(LocalPlayer(), "scav/despair.ogg")
            ambientSadVolume = 0
            if ambientSadSound then
                ambientSadSound:Play()
                ambientSadSound:ChangeVolume(0)
            end
        elseif not shouldPlay and ambientSadSound then
            -- Fade out and stop ambient sound
            ambientSadVolume = 0
            if ambientSadSound then
                ambientSadSound:ChangeVolume(0)
                ambientSadSound:Stop()
                ambientSadSound = nil
            end
        end
    end)

    -- Enhanced color modification hook
    hook.Add("RenderScreenspaceEffects", "EmotionColorModification", function()
        local ply = LocalPlayer()
        if not IsValid(ply) or not ply:Alive() then return end
        
        local org = ply.organism
        if not org then 
            -- Reset to normal if no organism
            emotionTab["$pp_colour_colour"] = 1
            emotionTab["$pp_colour_brightness"] = 0
            emotionTab["$pp_colour_contrast"] = 1
            DrawColorModify(emotionTab)
            return 
        end
        
        -- Get emotional values from network variables
        local emotionalIntensity = ply:GetNetVar("emotionalIntensity", 0)
        local grayscaleIntensity = ply:GetNetVar("grayscaleIntensity", 0)
        local blurIntensity = ply:GetNetVar("blurIntensity", 0)
        
        -- Apply grayscale effect based on emotional intensity
        local colorAmount = 1 - grayscaleIntensity
        emotionTab["$pp_colour_colour"] = colorAmount
        
        -- Slight brightness reduction for sadness
        local brightnessAdjust = -grayscaleIntensity * 0.2
        emotionTab["$pp_colour_brightness"] = brightnessAdjust
        
        -- Slight contrast reduction for emotional haze
        local contrastAdjust = 1 - grayscaleIntensity * 0.5
        emotionTab["$pp_colour_contrast"] = contrastAdjust
        
        -- Apply the color modification
        DrawColorModify(emotionTab)
        
        -- Apply blur effect if intensity is high
        if blurIntensity > 0 then
            DrawToyTown(2, blurIntensity * 10)
        end
    end)

    -- Enhanced blink rate based on emotional state
    hook.Add("Think", "EmotionBlinkEnhancement", function()
        local ply = LocalPlayer()
        if not IsValid(ply) or not ply:Alive() then return end
        
        local org = ply.organism
        if not org then return end
        
        local blinkRateIncrease = ply:GetNetVar("blinkRateIncrease", 0)
        local isCrying = ply:GetNetVar("isCrying", false)
        
        -- Modify existing blink system
        if org.Blinking and blinkRateIncrease > 0 then
            -- Increase blink frequency
            local baseBlinkTime = org.BlinkTime or 3
            local modifiedBlinkTime = baseBlinkTime / (1 + blinkRateIncrease * 0.5)
            
            -- Force more frequent blinks when anxious/crying
            if isCrying and org.Blinking < CurTime() then
                org.Blinking = CurTime() + math.Rand(0.5, 1.5)
                org.BlinkTime = modifiedBlinkTime
            elseif blinkRateIncrease > 1 and org.Blinking < CurTime() then
                org.Blinking = CurTime() + math.Rand(1, 2)
                org.BlinkTime = modifiedBlinkTime
            end
        end
    end)

    -- Enhanced thought display removed - now using notify system

    -- Emotional music management (theyouthinmyblood.mp3)
    local emotionalMusicSound = nil
    local emotionalMusicVolume = 0
    local originalDynamicMusicState = nil
    
    -- Network receiver for emotional music
    net.Receive("emotion_music", function()
        local shouldPlay = net.ReadBool()
        local ply = LocalPlayer()
        do return end -- emotions silenced for now (to be remade)

        if shouldPlay and not emotionalMusicSound then
            -- Stop dynamic music and save its state
            if hg.DynaMusic and hg.DynaMusic.Stop then
                originalDynamicMusicState = hg.DynaMusic:IsPlaying()
                hg.DynaMusic:Stop()
            end
            
            -- Play emotional music once
            emotionalMusicSound = CreateSound(ply, "theyouthinmyblood.mp3")
            emotionalMusicSound:PlayEx(0, 100)
            emotionalMusicVolume = 0
            
        elseif not shouldPlay and emotionalMusicSound then
            -- Fade out and stop emotional music
            emotionalMusicVolume = math.max(emotionalMusicVolume - FrameTime() * 2, 0)
            if emotionalMusicSound then
                emotionalMusicSound:ChangeVolume(emotionalMusicVolume)
                if emotionalMusicVolume <= 0 then
                    emotionalMusicSound:Stop()
                    emotionalMusicSound = nil
                    
                    -- Restore dynamic music if it was playing
                    if originalDynamicMusicState and hg.DynaMusic and hg.DynaMusic.Start then
                        -- Restore previous dynamic music state after a short delay
                        timer.Simple(0.5, function()
                            if IsValid(ply) and hg.DynaMusic and hg.DynaMusic.Start then
                                hg.DynaMusic:Start("default") -- Use default or last known music
                            end
                        end)
                    end
                    originalDynamicMusicState = nil
                end
            end
        end
    end)
    
    -- Think hook for emotional music volume management
    hook.Add("Think", "EmotionMusicVolume", function()
        if emotionalMusicSound then
            local ply = LocalPlayer()
            if not IsValid(ply) or not ply:Alive() then
                -- Fade out and stop
                emotionalMusicVolume = math.max(emotionalMusicVolume - FrameTime() * 2, 0)
                if emotionalMusicSound then
                    emotionalMusicSound:ChangeVolume(emotionalMusicVolume)
                    if emotionalMusicVolume <= 0 then
                        emotionalMusicSound:Stop()
                        emotionalMusicSound = nil
                        
                        -- Restore dynamic music
                        if originalDynamicMusicState and hg.DynaMusic and hg.DynaMusic.Start then
                            timer.Simple(0.5, function()
                                if IsValid(ply) and hg.DynaMusic and hg.DynaMusic.Start then
                                    hg.DynaMusic:Start("default")
                                end
                            end)
                        end
                        originalDynamicMusicState = nil
                    end
                end
                return
            end
            
            -- Get emotional intensity for volume
            local emotionalIntensity = ply:GetNetVar("emotionalIntensity", 0)
            local targetVolume = math.min(emotionalIntensity * 0.7, 0.8) -- Max 80% volume
            
            -- Smooth volume transition
            emotionalMusicVolume = math.Approach(emotionalMusicVolume, targetVolume, FrameTime() * 0.3)
            
            if emotionalMusicSound then
                emotionalMusicSound:ChangeVolume(emotionalMusicVolume)
            end
        end
    end)

    -- Enhanced stamina and movement effects
    hook.Add("CreateMove", "EmotionMovementEffects", function(cmd)
        local ply = LocalPlayer()
        if not IsValid(ply) or not ply:Alive() then return end
        
        local org = ply.organism
        if not org then return end
        
        local emotionalIntensity = ply:GetNetVar("emotionalIntensity", 0)
        local isCrying = ply:GetNetVar("isCrying", false)
        
        if emotionalIntensity > 0.1 then
            -- Reduce movement speed based on emotional state
            local speedMultiplier = 1 - (emotionalIntensity * 0.3) -- Max 30% reduction
            
            -- Additional penalty when crying
            if isCrying then
                speedMultiplier = speedMultiplier * 0.8 -- Additional 20% reduction when crying
            end
            
            -- Apply to movement commands
            local forwardMove = cmd:GetForwardMove()
            local sideMove = cmd:GetSideMove()
            
            cmd:SetForwardMove(forwardMove * speedMultiplier)
            cmd:SetSideMove(sideMove * speedMultiplier)
            
            -- Add slight randomness to movement (trembling)
            if emotionalIntensity > 0.5 then
                local trembleIntensity = (emotionalIntensity - 0.5) * 2
                local time = CurTime() * 5
                
                local trembleX = math.sin(time) * trembleIntensity * 5
                local trembleY = math.cos(time * 1.3) * trembleIntensity * 5
                
                cmd:SetForwardMove(cmd:GetForwardMove() + trembleX)
                cmd:SetSideMove(cmd:GetSideMove() + trembleY)
            end
        end
    end)

    -- Cleanup on death
    hook.Add("PlayerDeath", "EmotionCleanup", function(victim)
        if victim == LocalPlayer() then
            if emotionalMusicSound then
                emotionalMusicSound:Stop()
                emotionalMusicSound = nil
                emotionalMusicVolume = 0
                
                -- Restore dynamic music if it was playing
                if originalDynamicMusicState and hg.DynaMusic and hg.DynaMusic.Start then
                    timer.Simple(0.5, function()
                        if IsValid(LocalPlayer()) and hg.DynaMusic and hg.DynaMusic.Start then
                            hg.DynaMusic:Start("default")
                        end
                    end)
                end
                originalDynamicMusicState = nil
            end
        end
    end)

    -- Console command to test emotional effects
    concommand.Add("hg_test_emotion_effects", function()
        print("Emotional effects test - use server commands hg_test_emotion or hg_test_cry instead")
        print("Client-side testing is not available for safety reasons")
    end)

    -- Console command to reset emotional effects
    concommand.Add("hg_reset_emotion_effects", function()
        print("Emotional effects reset - use server commands to reset emotions")
    end)

end
