if CLIENT then
    hg = hg or {}

    -- For the first 10 seconds of every round the weapon wheel and the chat box
    -- are locked out.
    --
    -- The old version compared zb.ROUND_BEGIN (a server timestamp) with the
    -- local CurTime() and only blocked binds from PlayerBindPress. Neither
    -- actually held: the custom weapon wheel opens itself from its own
    -- PlayerBindPress hook (side effect runs even when the bind is later
    -- blocked), and the custom zchat box opens straight from PlayerBindPress
    -- and ignores the StartChat return value. So track the round locally and
    -- neutralise the UIs themselves instead of just the binds.
    local GRACE = 10

    local graceUntil = 0
    local lastState

    local function InRoundGrace()
        return CurTime() < graceUntil
    end

    -- exposed so other clientside files (optics zoom) can honor the grace
    hg.RoundGrace = InRoundGrace
    hg.RoundGraceLeft = function() return math.max(0, graceUntil - CurTime()) end

    -- zb.ROUND_STATE goes 3 -> 0 -> 1 around a round start and arrives over the
    -- RoundInfo net message, so the transition is what the client reliably sees.
    -- Only homicide and the modes built on it (base "hmcd") get the grace.
    local function IsHomicideMode()
        local name = zb and zb.CROUND
        if not name or name == "" then return false end
        if name == "hmcd" then return true end
        local mode = zb.modes and zb.modes[name]
        return mode ~= nil and mode.base == "hmcd"
    end

    local function TrackRound()
        local state = (zb and zb.ROUND_STATE) or 0

        if lastState == nil then
            -- Do not start a grace on the very first frame (a player joining in
            -- the middle of a round would get locked out for no reason).
            lastState = state
        elseif state == 1 and lastState ~= 1 then
            graceUntil = IsHomicideMode() and (CurTime() + GRACE) or 0
        end
        -- switched away from homicide mid-grace: drop it
        if graceUntil > 0 and state == 1 and not IsHomicideMode() then graceUntil = 0 end

        lastState = state
    end

    -- The wheel opens on its own bind hook, so keep its visible/select state
    -- cleared every frame while the grace runs. Think runs before rendering and
    -- before StartCommand picks a weapon, so it can never linger.
    local function SuppressWeaponWheel()
        local WS = hg.WeaponSelector
        if not WS then return end

        if (WS.Show or 0) > CurTime() then WS.Show = 0 end
        if (WS.Selected or 0) > CurTime() then WS.Selected = 0 end
    end

    -- The custom chat box opens from PlayerBindPress and its own SetActive -
    -- which runs hook.Run("StartChat") but ignores the result - so guard the
    -- panel method itself, then block the bind for good measure.
    local function GuardChat()
        local chat = hg.chat
        if not IsValid(chat) or chat.hgGraceGuarded then return end

        chat.hgGraceGuarded = true

        local setActive = chat.SetActive
        chat.SetActive = function(self, active, ...)
            if active and InRoundGrace() then return end
            return setActive(self, active, ...)
        end
    end

    hook.Add("Think", "HomicideGrace_Tick", function()
        TrackRound()
        GuardChat()

        if not InRoundGrace() then return end

        SuppressWeaponWheel()

        -- Close a box that was already open when the round started.
        local chat = hg.chat
        if IsValid(chat) and chat.GetActive and chat:GetActive() then
            chat:SetActive(false)
        end
    end)

    -- Vanilla chat box (not used by zchat, but keep it closed too).
    hook.Add("StartChat", "HomicideGrace_HideChat", function()
        if InRoundGrace() then
            return true -- suppress the chat text box
        end
    end)

    -- Kill the scroll wheel outright at the command level, so the weapon
    -- wheel can't be scrolled even if the wheel binds were changed.
    hook.Add("CreateMove", "HomicideGrace_KillScrollWheel", function(cmd)
        if InRoundGrace() then
            cmd:SetMouseWheel(0)
            SuppressWeaponWheel()
        end
    end)

    hook.Add("PlayerBindPress", "HomicideGrace_BlockBinds", function(ply, bind, pressed)
        if not InRoundGrace() then return end
        if not pressed then return end

        local b = string.lower(bind or "")

        -- weapon wheel / slot switching
        if b == "invnext" or b == "invprev" or b == "lastinv" then return true end
        if string.sub(b, 1, 4) == "slot" then return true end
        if b == "+menu" or b == "+menu_context" then return true end

        -- chat box (zchat binds messagemode/messagemode2)
        if string.find(b, "messagemode", 1, true) then return true end
    end)

    -- the countdown at the top once the round intro is over: how long until
    -- the weapon wheel opens
    local function GU(n) return math.max(1, math.floor(n * ScrH() / 1080)) end
    local function GraceFonts()
        surface.CreateFont("FracGrace_Cap", { font = "Georgia", size = GU(14), weight = 600, antialias = true, extended = true })
        surface.CreateFont("FracGrace_Num", { font = "Georgia", size = GU(38), weight = 500, antialias = true, extended = true })
    end
    GraceFonts()
    hook.Add("OnScreenSizeChanged", "FracGrace_Fonts", GraceFonts)

    local INTRO_END = 10 -- cl_round_intro.lua: the intro covers the screen until then

    hook.Add("HUDPaint", "FracGraceCountdown", function()
        local left = graceUntil - CurTime()
        if left <= 0 then return end
        if zb and (zb.CROUND == "indian_war" or zb.CROUND == "lunatics" or zb.CROUND == "vip" or zb.CROUND == "beatdown" or zb.CROUND == "overdrive") then return end -- has its own intro
        local start = zb and zb.ROUND_START
        if not start or CurTime() < start + INTRO_END then return end
        local ply = LocalPlayer()
        if not IsValid(ply) or not ply:Alive() then return end

        local shownFor = CurTime() - math.max(start + INTRO_END, graceUntil - GRACE)
        local a = math.Clamp(shownFor / 0.4, 0, 1) * math.Clamp(left / 0.35, 0, 1)
        local cx, y = ScrW() / 2, GU(46)
        draw.SimpleText("GRACE PERIOD", "FracGrace_Cap", cx, y, Color(165, 165, 165, 235 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
        local secs = math.ceil(left)
        draw.SimpleText(tostring(secs), "FracGrace_Num", cx + 1, y + GU(18) + 1, Color(0, 0, 0, 160 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
        draw.SimpleText(tostring(secs), "FracGrace_Num", cx, y + GU(18), Color(240, 240, 240, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
        -- a hairline that closes in towards the middle as it runs out
        local full = GU(220)
        local lw = math.Round(full * math.Clamp(left / GRACE, 0, 1))
        local ly = y + GU(66)
        surface.SetDrawColor(255, 255, 255, 30 * a)
        surface.DrawRect(cx - full / 2, ly, full, 1)
        surface.SetDrawColor(255, 255, 255, 200 * a)
        surface.DrawRect(cx - lw / 2, ly, lw, 1)
    end)
end