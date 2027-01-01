-- Shared helpers for the fragile homicide submode.
--
-- Fragile is picked as a homicide round type, so `zb.CROUND` carries the name
-- for the whole round ("hmcd" otherwise).  The registered mode table also
-- stores the active type, which is used as a fallback for the brief window
-- where the round name and the mode table are out of sync.  Several unrelated
-- modules need to ask the same question, so keep the check in one place
-- instead of repeating the zb/mode-table plumbing everywhere.

hg = hg or {}

function hg.IsFragileRound()
    if not zb then return false end
    if zb.CROUND == "fragile" then return true end

    local name = zb.CROUND_MAIN or zb.CROUND
    local mode = name and zb.modes and zb.modes[name]
    return mode ~= nil and mode.Type == "fragile"
end

-- Heads and limbs come off easily: in a Fragile round, and in any mode that says
-- MODE.FragileBodies = true (gib/sv_heads.lua, organism/tier_1/sv_input.lua)
function hg.FragileBodies()
    if hg.IsFragileRound() then return true end
    local mode = zb and zb.modes and zb.modes[zb.CROUND_MAIN or zb.CROUND or ""]
    return mode ~= nil and mode.FragileBodies == true
end

if SERVER then
    -- Fragile unconsciousness: when a player goes unconscious (otrub), their
    -- head falls off and they die.  Also apply extra bleeding/pain in fragile rounds.
    local pending = {}

    local function FragileSnap(ply)
        if not IsValid(ply) or not ply:IsPlayer() then return end
        if pending[ply] then return end
        if not (hg and hg.ExplodeHead) then return end
        pending[ply] = true

        -- boost bleeding / pain / shock on unconscious (fragile tuning)
        local org = ply.organism
        if org then
            org.bleed = (org.bleed or 0) + 8
            org.internalBleed = (org.internalBleed or 0) + 4
            org.painadd = (org.painadd or 0) + 30
            org.shock = (org.shock or 0) + 15
            org.fearadd = (org.fearadd or 0) + 1
        end

        -- the head falls off in one piece (ExplodeHead resolves the death
        -- ragdoll, takes the head off it and marks headexploded)
        hg.ExplodeHead(ply, nil, true)

        timer.Simple(0.5, function() pending[ply] = nil end)
    end

    hook.Add("Think", "HG_FragileOtrubWatch", function()
        if not hg.IsFragileRound() then return end

        for _, ply in ipairs(player.GetAll()) do
            local org = ply.organism
            if not org then continue end

            local was = org.HG_FragileWasOtrub
            local now = org.otrub and true or false

            if was ~= nil and now and not was then
                FragileSnap(ply)
            end

            org.HG_FragileWasOtrub = now
        end
    end)
end
