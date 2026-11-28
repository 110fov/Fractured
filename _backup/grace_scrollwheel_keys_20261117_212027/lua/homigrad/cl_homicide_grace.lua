if CLIENT then
    -- For the first 10 seconds of any round: hide the chat text box
    -- and disable the weapon wheel.
    local function InRoundGrace()
        if not zb then return false end
        -- ROUND_BEGIN is the actual round start; ROUND_START anchors at the
        -- intermission, which eats the whole window in modes with a longer
        -- pre-round (tdm, criresp, splinter etc).
        local begin = zb.ROUND_BEGIN or zb.ROUND_START or 0
        if begin <= 0 then return false end
        return CurTime() < (begin + 10)
    end

    hook.Add("StartChat", "HomicideGrace_HideChat", function()
        if InRoundGrace() then
            return true -- suppress the chat text box
        end
    end)

    hook.Add("PlayerBindPress", "HomicideGrace_BlockWeaponWheel", function(ply, bind, pressed)
        if not InRoundGrace() then return end
        if not pressed then return end
        local b = string.lower(bind or "")
        if b == "invnext" or b == "invprev" or b == "lastinv" then return true end
        if string.sub(b, 1, 4) == "slot" then return true end
        if b == "+menu" or b == "+menu_context" then return true end
    end)
end
