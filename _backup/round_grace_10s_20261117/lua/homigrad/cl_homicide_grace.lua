if CLIENT then
    -- For the first 7 seconds of a homicide round: hide the chat text box
    -- and disable the weapon wheel.
    local HOMICIDE_ROUNDS = {
        ["hmcd"] = true,
        ["homicide_disguised"] = true,
        ["homicide_confusion"] = true,
        ["homicide_meleecity"] = true,
        ["homicide_fractured"] = true,
    }

    local function InHomicideGrace()
        if not zb then return false end
        local cround = zb.CROUND_MAIN or zb.CROUND
        if not cround or not HOMICIDE_ROUNDS[cround] then return false end
        local begin = zb.ROUND_START or 0
        if begin <= 0 then return false end
        return CurTime() < (begin + 7)
    end

    hook.Add("StartChat", "HomicideGrace_HideChat", function()
        if InHomicideGrace() then
            return true -- suppress the chat text box
        end
    end)

    hook.Add("PlayerBindPress", "HomicideGrace_BlockWeaponWheel", function(ply, bind, pressed)
        if not InHomicideGrace() then return end
        if not pressed then return end
        local b = string.lower(bind or "")
        if b == "invnext" or b == "invprev" or b == "lastinv" then return true end
        if string.sub(b, 1, 4) == "slot" then return true end
        if b == "+menu" or b == "+menu_context" then return true end
    end)
end
