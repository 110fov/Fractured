if CLIENT then
    -- Client-side blinking and eyes overlay
    local eye = {
        frac = 0, -- 0=open, 1=closed
        target = 0,
        nextBlink = 0,
        blinkCloseTime = 0.1,
        blinkOpenTime = 0.1,
        blinkHoldTime = 0.15, -- base hold; dynamically extended by fear/adrenaline
        lastUpdate = 0,
        forceClosed = false,
        blinkActive = false,
        aimFrac = 0,        -- smoothed aim squint amount
        aimSquint = 0.7,   -- target squint when aiming (editable)
        aimMoveFrac = 0,    -- opening offset when moving mouse while aiming
        aimMoveOpenMax = 0.25, -- maximum opening caused by mouse movement
        _lastAngP = nil,    -- last pitch to measure mouse movement
        _lastAngY = nil,    -- last yaw to measure mouse movement
        _lastAngR = nil,    -- last roll (unused, tracked for completeness)
        shootFrac = 0,      -- brief closure pulse when shooting
        shootPulseMax = 0.18, -- max additional closure applied on shot
        shootDecayRate = 10,  -- how quickly the pulse decays back to 0
        _attackPrev = false,  -- track IN_ATTACK rising edge
        shootPulseInterval = 0.10, -- default interval between pulses when auto firing
        shootPulseIntervalMin = 0.035,
        shootPulseIntervalMax = 0.20,
        _nextShootPulse = 0,  -- next time we allow a pulse while holding attack
        _lastClip1 = nil,     -- track magazine changes for reliable shot detection
        consFrac = 0,      -- eyelid droop from consciousness level
        waterFrac = 0,     -- heavy closure baseline when head submerged
        waterStutter = 0,  -- short pulses to full closure when submerged
dazedUntil = 0,    -- dazed blinking after wake/head hit
dazedFrac = 0,     -- baseline droop while dazed
_prevKnockedOut = false, -- track unconscious transition
        _wasAiming = false, -- track aim state transitions for rescheduling
        windFrac = 0,      -- closure from movement speed (wind simulation)
        windMax = 0.80,    -- more squint at high speed
        windMaxBhop = 0.32, -- the most of it while bunnyhopping
        windSpeedMin = 200, -- only start squinting at running speed
        windSpeedMax = 500, -- saturate at sprinting speed
        windCurve = 1.4,   -- gentle start at running speed, ramps up at high speed
        _disabled = false,  -- global switch to disable eye systems via command; default enabled
        _blinkEnabled = false, -- blinking disabled by default; enable via trigger
    }

    local BLINK_INTERVAL_BASE = 12
-- Realistic blink counts: reduce to 2-4 blinks per minute baseline
local BLINK_COUNT_MIN = 2
local BLINK_COUNT_MAX = 4
    local BLINK_HOLD_CAP = 2.5 -- cap hold to avoid extreme closures


    -- DSP profiles (can be tuned if you prefer a different muffled preset)
    local DSP_NORMAL = 0
    local DSP_MUFFLED = 26

    -- Effective speed helper: uses fake/ragdoll entity velocity when present
    local function getEffectiveSpeed()
        local lp = LocalPlayer()
        if not IsValid(lp) then return 0 end

        -- Prefer homigrad helper if available (returns ragdoll or player)
        if hg and hg.GetCurrentCharacter then
            local ent = hg.GetCurrentCharacter(lp)
            if IsValid(ent) then
                local vel = ent:GetVelocity() or Vector(0,0,0)
                return vel:Length()
            end
        end

        -- Fallbacks: direct fields/NW for fake ragdoll integrations
        local rag = lp.FakeRagdoll or lp.GlideFakeRagdoll or lp:GetNWEntity("FakeRagdoll")
        if IsValid(rag) then
            local vel = rag:GetVelocity() or Vector(0,0,0)
            return vel:Length()
        end

        -- Default to player velocity
        local vel = lp:GetVelocity() or Vector(0,0,0)
        return vel:Length()
    end

    local function getDynamicBlinkInterval()
        -- Target 2-4 blinks per minute: 60s / 2..4 = 15..30s between blinks
        local targetBlinks = math.random(BLINK_COUNT_MIN, BLINK_COUNT_MAX)
        local base = 60 / targetBlinks
        local lp = LocalPlayer()
        local org = lp and lp.organism or nil
        local fear = org and org.fear or 0
        local adrenaline = org and org.adrenaline or 0
        local wl = (IsValid(lp) and lp:WaterLevel()) or 0

        -- Fear/adrenaline lengthen the time between blinks
        local fearMul = 1 + math.max(fear, 0) * 1.5      -- stronger impact to reach ~3x cap
        local adrMul  = 1 + math.Clamp(adrenaline / 2, 0, 1) * 1.0 -- adrenaline up to +100%
        local lengthen = math.min(fearMul * adrMul, 3.0)  -- cap at 3x of base

        -- Sleepiness shortens the interval (more frequent blinks)
        -- local shorten = math.Clamp(eye.drowsyMultiplier or 1, 1, 3) -- up to 3x faster when very sleepy

        local interval = base * lengthen
        return math.Clamp(interval, 15, 30 * 3.0) -- keep within realistic blink range
    end

    local TOOL_DISABLE_CLASSES = {
        weapon_physgun = true,
        gmod_tool = true,
        gmod_camera = true,
    }

    local function scheduleBlink()
        -- Blinking disabled by default; set nextBlink to infinity unless triggered
        eye.nextBlink = math.huge
    end

    -- Smoothly approach target using frame time (per-blink realized times)
    local function lerpFrac(ft)
        local closeT = (eye.blinkActive and eye._phase == "closing") and (eye._blinkCloseTime or eye.blinkCloseTime) or eye.blinkCloseTime
        local openT  = (eye.blinkActive and eye._phase == "opening") and (eye._blinkOpenTime or eye.blinkOpenTime) or eye.blinkOpenTime
        local speed = (eye.target > eye.frac) and (1 / closeT) or (1 / openT)
        eye.frac = math.Approach(eye.frac, eye.target, ft * speed)
    end

    -- Toggle eyes via console command; sends to server for NW state
    concommand.Add("hg_teye", function()
        -- Block manual eye closure when unconscious (otrub)
        local lp = LocalPlayer()
        if not IsValid(lp) or not lp:Alive() then
            return
        end
        local org = lp and lp.organism or nil
        if org and org.otrub then
            return
        end

        eye.forceClosed = not eye.forceClosed
        local val = eye.forceClosed and 1 or 0
        net.Start("hg_teye")
            net.WriteUInt(val, 2)
        net.SendToServer()
    end)

    -- Command to enable/disable the entire eye system locally
    local function setEyesDisabled(state)
        local val = not not state
        eye._disabled = val
        if val then
            -- Reset transient states so nothing lingers visually
            eye.forceClosed = false
            eye.blinkActive = false
            eye.target = 0
            eye.frac = 0
            eye.shootFrac = 0
            eye.windFrac = 0
            eye.waterStutter = 0
            eye._nextShootPulse = CurTime()
            eye._lastClip1 = nil
        end
    end

    concommand.Add("hg_eyepmo", function(ply, cmd, args)
        local arg = args and args[1]
        if arg == nil then
            setEyesDisabled(not eye._disabled)
        else
            arg = string.lower(tostring(arg))
            if arg == "toggle" then
                setEyesDisabled(not eye._disabled)
            elseif arg == "1" or arg == "true" or arg == "on" then
                setEyesDisabled(false)
            elseif arg == "0" or arg == "false" or arg == "off" then
                setEyesDisabled(true)
            else
                local n = tonumber(arg)
                setEyesDisabled(not (n and n > 0))
            end
        end
        local msg = eye._disabled and "Eye systems disabled" or "Eye systems enabled"
        if chat and chat.AddText then
            chat.AddText(Color(255,255,255), "[Eyes] ", Color(200,200,200), msg)
        else
            print("[Eyes] " .. msg)
        end
    end)

    -- Receive sleepiness to modulate blink frequency
    -- net.Receive("hg_sleepiness_client", function()
    --     local sleepiness = net.ReadFloat() or 0
    --     -- More sleepy -> blink more frequently
    --     eye.drowsyMultiplier = 1 + math.Clamp(sleepiness / 100, 0, 2)
    -- end)
    -- Note: blink count reduced to 2-4 per minute baseline (see BLINK_COUNT_MIN/MAX)

    hook.Add("Think", "hg_client_eyes_think", function()
        local ft = FrameTime()
        local now = CurTime()

        -- Dynamically extend hold time based on fear/adrenaline
        do
            local org = LocalPlayer() and LocalPlayer().organism or nil
            local fear = org and org.fear or 0
            local adrenaline = org and org.adrenaline or 0
            local fearMul = 1 + math.max(fear, 0) * 0.8 -- up to +80% from fear
            local adrMul = 1 + math.Clamp(adrenaline / 2, 0, 1) * 0.6 -- up to +60% from adrenaline (at 2+)
            local dynamicHold = eye.blinkHoldTime * fearMul * adrMul
            eye._effectiveHold = math.min(dynamicHold, BLINK_HOLD_CAP)
        end

        -- If unconscious (otrub) or dead, prevent blinking and manual closure
        local lp = LocalPlayer()
        local org = lp and lp.organism or nil
        local knockedOut = org and org.otrub or false
        local alive = IsValid(lp) and lp:Alive()

        -- Track wake from unconscious: trigger dazed blinking
        if eye._prevKnockedOut and not knockedOut and alive then
            eye.dazedUntil = CurTime() + 6
        end
        eye._prevKnockedOut = knockedOut

        if knockedOut or not alive then
            eye.forceClosed = false
            eye.target = 0
            eye._phase = nil
            eye._phaseEnd = nil
            eye.blinkActive = false
            eye._holdUntil = nil
            scheduleBlink()
        -- Forced closed from toggle/NW state
        elseif eye.forceClosed or lp:GetNWBool("hg_eye_closed", false) then
            eye.target = 1
            eye._phase = nil
            eye._phaseEnd = nil
            eye.blinkActive = false
            eye._holdUntil = nil
            scheduleBlink()
        else
            -- Ensure we have a scheduled blink
            if eye.nextBlink <= 0 then
                scheduleBlink()
            end
            -- Start a blink when scheduled and not already active
            if not eye.blinkActive and now >= eye.nextBlink then
                eye.blinkActive = true
                eye._phase = "closing"
                -- Realistic per-blink timing variation (slightly slower, smoother)
                eye._blinkCloseTime = math.Rand(0.09, 0.16)
                eye._blinkHoldTime = math.Rand(0.08, (eye._effectiveHold or eye.blinkHoldTime))
                eye._blinkOpenTime = math.Rand(0.12, 0.22)
                eye._phaseEnd = now + eye._blinkCloseTime
                eye._holdUntil = nil
            end

            if eye.blinkActive then
                if eye._phase == "closing" then
                    eye.target = 1
                    if now >= eye._phaseEnd then
                        eye._phase = "holding"
                        eye._phaseEnd = now + eye._blinkHoldTime
                    end
                elseif eye._phase == "holding" then
                    eye.target = 1
                    if now >= eye._phaseEnd then
                        eye._phase = "opening"
                        eye._phaseEnd = now + eye._blinkOpenTime
                    end
                elseif eye._phase == "opening" then
                    eye.target = 0
                    if now >= eye._phaseEnd then
                        eye._phase = nil
                        eye._phaseEnd = nil
                        eye._holdUntil = nil
                        eye.blinkActive = false
                        -- Schedule next blink using dynamic interval with jitter
                        scheduleBlink()
                    end
                else
                    -- Safety reset
                    eye.target = 0
                    eye._phase = nil
                    eye._phaseEnd = nil
                    eye._holdUntil = nil
                    eye.blinkActive = false
                    scheduleBlink()
                end
            else
                eye.target = 0
                eye._holdUntil = nil
            end
        end

        -- Dazed blinking: frequent blinks and droop after waking/head hit
        do
            local now = CurTime()
            -- sync from global head-hit trigger
            if hg and hg.dazedUntil and hg.dazedUntil > (eye.dazedUntil or 0) then
                eye.dazedUntil = hg.dazedUntil
            end
            local dazed = now < (eye.dazedUntil or 0)
            if dazed then
                -- frequent blink scheduling
                if eye.nextBlink == math.huge or eye.nextBlink > now + 1 then
                    eye.nextBlink = now + math.Rand(0.4, 1.0)
                end
                -- droop baseline
                local k = math.Clamp(ft * 4, 0, 1)
                eye.dazedFrac = Lerp(k, eye.dazedFrac, 0.35)
            else
                local k = math.Clamp(ft * 4, 0, 1)
                eye.dazedFrac = Lerp(k, eye.dazedFrac, 0.0)
            end
        end

        lerpFrac(ft)

        -- Smooth aim squint: lerp toward target based on current aim state
        do
            local lp = LocalPlayer()
            local aiming = false
            if IsValid(lp) and lp:Alive() then
                if IsAiming then aiming = IsAiming(lp) end
                if not aiming and IsAimingNoScope then aiming = IsAimingNoScope(lp) end
            end
            local target = 0  -- aim squint disabled; squinting only from speed/water
            local k = math.Clamp(ft * 10, 0, 1) -- fast but smooth (~0.1s)
            eye.aimFrac = Lerp(k, eye.aimFrac, target)

            -- While aiming, open lids slightly when mouse is moving (view angle changes)
            do
                local ang = IsValid(lp) and lp:EyeAngles() or Angle(0, 0, 0)
                local dp = eye._lastAngP and math.AngleDifference(ang.p, eye._lastAngP) or 0
                local dy = eye._lastAngY and math.AngleDifference(ang.y, eye._lastAngY) or 0
                local dr = eye._lastAngR and math.AngleDifference(ang.r, eye._lastAngR) or 0
                eye._lastAngP, eye._lastAngY, eye._lastAngR = ang.p, ang.y, ang.r

                -- Aggregate angular change magnitude; normalize to [0,1]
                local dmag = math.abs(dp) + math.abs(dy) + math.abs(dr)
                local norm = math.Clamp(dmag / 4, 0, 1) -- ~4 deg yields full relax
                local relaxTarget = aiming and (eye.aimMoveOpenMax * norm) or 0

                local kRelax = math.Clamp(ft * 12, 0, 1) -- responsive but smooth
                eye.aimMoveFrac = Lerp(kRelax, eye.aimMoveFrac, relaxTarget)
            end

            -- Reschedule blinks when entering/exiting aiming, and enforce min gap while aiming
            local now = CurTime()
            if aiming and not eye._wasAiming then
                eye.nextBlink = now + math.Rand(10, 20)
            elseif not aiming and eye._wasAiming then
                -- On leaving aim, ensure the next blink resumes dynamic cadence
                scheduleBlink()
            end
            eye._wasAiming = aiming

            if aiming then
                local tl = eye.nextBlink - now
                if tl < 10 then
                    eye.nextBlink = now + math.Rand(10, 20)
                end
            else
                -- Resume dynamic cadence with no water-based enforcement
            end
        end

        -- Consciousness-based eyelid droop (partial closure as awareness decreases)
        do
            local lp = LocalPlayer()
            local targetDroop = 0
            if IsValid(lp) and lp:Alive() then
                local org = lp and lp.organism or nil
                local cons = org and (org.consciousness or 1) or 1
                cons = math.Clamp(cons, 0, 1)
                local knockedOut = org and org.otrub or false
                if knockedOut then
                    -- Heavier droop when fully unconscious, but not fully shut
                    targetDroop = 0.6
                else
                    -- Map lower consciousness to increasing droop; emphasize near 0
                    local deficit = 1 - cons
                    targetDroop = math.Clamp(deficit ^ 1.5 * 0.35, 0, 0.35)
                end
            end
            local k = math.Clamp(ft * 2.5, 0, 1) -- slower smoothing (~0.4s)
            eye.consFrac = Lerp(k, eye.consFrac, targetDroop)
        end

        -- Water-driven heavy closure baseline and dynamic stutter when head submerged
        do
            local lp = LocalPlayer()
            local alive = IsValid(lp) and lp:Alive()
            local wl = (alive and lp:WaterLevel()) or 0
            local headSub = wl >= 3
            -- Heavy baseline close (not fully) when submerged
            local targetClose = headSub and 0.65 or 0.0
            local kClose = math.Clamp(ft * 2.5, 0, 1)
            eye.waterFrac = Lerp(kClose, eye.waterFrac, targetClose)

            -- Stutter pulses that briefly push toward full closure
            if headSub then
                local now = CurTime()
                if not eye._waterStutterUntil or now >= eye._waterStutterUntil then
                    local on = math.random() < 0.6 -- more likely to engage than not
                    eye._waterStutterOn = on
                    local dur = on and math.Rand(0.06, 0.14) or math.Rand(0.12, 0.35)
                    eye._waterStutterUntil = now + dur
                end
                local targetStutter = eye._waterStutterOn and 0.40 or 0.0
                local kStutter = math.Clamp(ft * 20.0, 0, 1)
                eye.waterStutter = Lerp(kStutter, eye.waterStutter, targetStutter)
            else
                eye._waterStutterOn = false
                eye._waterStutterUntil = nil
                local kStutter = math.Clamp(ft * 10.0, 0, 1)
                eye.waterStutter = Lerp(kStutter, eye.waterStutter, 0.0)
            end
        end

        -- Wind-driven closure from player velocity (never fully closes by itself)
        do
            local lp = LocalPlayer()
            local alive = IsValid(lp) and lp:Alive()
            -- no squinting while no-clipping (flying around should not close the eyes)
            -- while bhopping it is held back: they narrow and flutter, but you still see where you land
            local noclipping = alive and (lp:GetMoveType() == MOVETYPE_NOCLIP)
            local bhopping = alive and hg and hg.BhopActive and hg.BhopActive(lp)
            local vlen = 0
            if alive and not noclipping then
                vlen = getEffectiveSpeed()
            end
            local minS = eye.windSpeedMin or 120
            local maxS = eye.windSpeedMax or 480
            local t = 0
            if (not noclipping) and maxS > minS then
                t = math.Clamp((vlen - minS) / (maxS - minS), 0, 1); t = t ^ (eye.windCurve or 1.4) -- gentle start, ramps up at high speed
            end
            -- drugs that make you fast (Fury-13, Fury-16) keep the eyes open at any speed
            local org = alive and lp.organism
            local drugged = org and ((org.noradrenaline or 0) > 0.05 or (org.berserk or 0) > 0.05)
            local targetWind = (noclipping or drugged) and 0 or ((eye.windMax or 0.35) * t)
            if bhopping then
                local gust = math.sin(now * 23) * math.sin(now * 7.3) * 0.5 + math.sin(now * 3.1) * 0.5
                targetWind = math.min(targetWind, eye.windMaxBhop) * (1 + 0.22 * gust)
            end
            local kWind = math.Clamp(ft * 3.0, 0, 1) -- slower, smoother easing
            eye.windFrac = Lerp(kWind, eye.windFrac, targetWind)
        end

        -- Apply muffled DSP after 5s of sleeping or trying to sleep (eyes closed)
        do
            local lp = LocalPlayer()
            local alive = IsValid(lp) and lp:Alive()
            if alive then
                local sleeping = lp:GetNWBool("hg_is_sleeping", false)
                local eyesClosed = lp:GetNWBool("hg_eye_closed", false)
                local resting = sleeping or eyesClosed
                if resting then
                    eye._sleepStart = eye._sleepStart or now
                    if not eye._sleepDSPActive and (now - eye._sleepStart) >= 5 then
                        lp:SetDSP(DSP_MUFFLED, true)
                        eye._sleepDSPActive = true
                    end
                else
                    eye._sleepStart = nil
                    if eye._sleepDSPActive then
                        lp:SetDSP(DSP_NORMAL, true)
                        eye._sleepDSPActive = false
                    end
                end
            else
                eye._sleepStart = nil
                if eye._sleepDSPActive and IsValid(lp) then
                    lp:SetDSP(DSP_NORMAL, true)
                end
                eye._sleepDSPActive = false
            end
        end

        -- Shooting micro-squint removed: no eye closure on left click / firing
    end)

    -- Feathered eyelid shapes without screen blur
    local function drawFeatheredLids(W, H, lidH, alpha)
        if lidH <= 0 then return end
        local edgeH = math.min(math.floor(math.Clamp(lidH * 0.3, 8, 64)), lidH)
        local interiorAlpha = alpha
        local edgeStartTop = lidH - edgeH
        local edgeStartBottom = H - lidH + 1
        local centerY = math.floor(H * 0.5)

        -- Top lid interior (excluding feather edge)
        if edgeStartTop > 0 then
            surface.SetDrawColor(0, 0, 0, interiorAlpha)
            surface.DrawRect(0, 0, W, edgeStartTop)
        end
        -- Top lid feather edge: flipped so alpha is stronger away from center
        for i = 0, edgeH - 1 do
            local a = interiorAlpha * math.max(1 - (i + 1) / edgeH, 0.25)
            surface.SetDrawColor(0, 0, 0, a)
            surface.DrawRect(0, edgeStartTop + i, W, 1)
        end

        -- Bottom lid interior (excluding feather edge)
        if lidH > edgeH then
            surface.SetDrawColor(0, 0, 0, interiorAlpha)
            surface.DrawRect(0, edgeStartBottom + edgeH, W, lidH - edgeH)
        end
        -- Bottom lid feather edge: flipped and never fully transparent at center
        for i = 0, edgeH - 1 do
            local a = interiorAlpha * math.max((i + 1) / edgeH, 0.25)
            surface.SetDrawColor(0, 0, 0, a)
            surface.DrawRect(0, edgeStartBottom + i, W, 1)
        end

        -- Hard center seal when visual gap gets small (eliminate bright seam)
        local gap = math.max(H - 2 * lidH, 0)
        if gap <= 12 then
            local bandHalf = math.ceil(gap / 2) + 60 -- add a small overlap
            surface.SetDrawColor(0, 0, 0, 255)
            surface.DrawRect(0, centerY - bandHalf, W, bandHalf * 2)
        end
    end

    local function drawOverlay(frac, extra)
        local f = math.Clamp((frac or 0) + (extra or 0), 0, 1)
        -- Smoothstep curve so early closure is subtle and motion eases in/out
        f = f * f * (3 - 2 * f)
        local W, H = ScrW(), ScrH()
        local lidH = (H * 0.5) * f
        -- Progressive inset so lids go in a bit more when closed
        local inset = math.floor(math.Clamp(f * 8, 0, 24))
        lidH = math.min(lidH + inset, math.floor(H * 0.5) + inset)
        if lidH <= 0 then return end

        -- Fully opaque interior; feathering controls edge only
        local alpha = 255
        drawFeatheredLids(W, H, lidH, alpha)
    end

    -- Draw the overlay during screenspace effects so HUD/effects painted later appear above it
    hook.Add("RenderScreenspaceEffects", "hg_client_eyes_overlay", function()
        local lp = LocalPlayer()
        local wep = IsValid(lp) and lp:GetActiveWeapon() or nil
        local cls = IsValid(wep) and wep:GetClass() or ""
        if eye._disabled then return end
        if TOOL_DISABLE_CLASSES[cls] then return end
        cam.Start2D()
            -- Mouse movement relax reduces the aim squint when aiming
            -- high on TZP the eyes stay wide open: only a blink or closing them on purpose is left
            local org = lp.organism
            local high = lp:Alive() and lp:GetNWFloat("TZP", 0) > 0.3 and not (org and org.otrub)
            eye.tzp = math.Approach(eye.tzp or 0, high and 1 or 0, FrameTime() * 2)
            drawOverlay(eye.frac, (eye.consFrac + eye.waterFrac + eye.waterStutter + eye.windFrac + eye.dazedFrac) * (1 - eye.tzp))
        cam.End2D()
    end)

    -- (shoot pulse removed: no eye closure when firing)

    -- Client-side movement slowdown based on sleepiness for consistent feel
    hook.Add("HG_MovementCalc_2", "hg_client_sleepiness_movement_penalty", function(mul, ply, cmd)
        if ply ~= LocalPlayer() then return end
        local s = LocalPlayer():GetNWFloat("hg_sleepiness", 0)
        local frac = math.Clamp((s - 40) / 60, 0, 1)
        -- Mirror server logic: suppress slowdown under high adrenaline
        local org = LocalPlayer() and LocalPlayer().organism or nil
        local adrenaline = org and (org.adrenaline or 0) or 0
        local adrFrac = math.Clamp(adrenaline / 2, 0, 1)
        local amplitude = 0.35 * (1 - 0.9 * adrFrac)
        local penalty = 1 - amplitude * frac
        mul[1] = mul[1] * penalty
    end)

    -- Initialize blink timing on load
    timer.Simple(0, function()
        scheduleBlink()
    end)
end