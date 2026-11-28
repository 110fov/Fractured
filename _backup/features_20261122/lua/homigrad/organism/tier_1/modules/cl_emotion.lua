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

    -- Receive emotional thought from server - now using notify
    net.Receive("emotion_thought", function()
        local thoughtText = net.ReadString()
        local shakeIntensity = net.ReadFloat()
        local duration = net.ReadUInt(8)
        notification.AddLegacy(thoughtText, NOTIFY_GENERIC, math.Clamp(duration or 5, 3, 10))
    end)

    -- Receive ambient sound control from server
    -- (removed with the depression features)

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
        
        -- Modify existing blink system
        if org.Blinking and blinkRateIncrease > 0 then
            -- Increase blink frequency
            local baseBlinkTime = org.BlinkTime or 3
            local modifiedBlinkTime = baseBlinkTime / (1 + blinkRateIncrease * 0.5)
            
            -- Force more frequent blinks when anxious
            if blinkRateIncrease > 1 and org.Blinking < CurTime() then
                org.Blinking = CurTime() + math.Rand(1, 2)
                org.BlinkTime = modifiedBlinkTime
            end
        end
    end)

    -- Enhanced thought display removed - now using notify system

    -- Enhanced stamina and movement effects
    hook.Add("CreateMove", "EmotionMovementEffects", function(cmd)
        local ply = LocalPlayer()
        if not IsValid(ply) or not ply:Alive() then return end
        
        local org = ply.organism
        if not org then return end
        
        local emotionalIntensity = ply:GetNetVar("emotionalIntensity", 0)
        
        if emotionalIntensity > 0.1 then
            -- Reduce movement speed based on emotional state
            local speedMultiplier = 1 - (emotionalIntensity * 0.3) -- Max 30% reduction
            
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

    -- Console command to test emotional effects
    concommand.Add("hg_test_emotion_effects", function()
        print("Emotional effects test - use server command hg_emotion instead")
        print("Client-side testing is not available for safety reasons")
    end)

    -- Console command to reset emotional effects
    concommand.Add("hg_reset_emotion_effects", function()
        print("Emotional effects reset - use server commands to reset emotions")
    end)

end
