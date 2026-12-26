-- Modes that may use the default (selected/random) player appearance even
-- when the mode's OverrideSpawn is set. Modes with OverrideSpawn but without
-- a class that applies its own appearance are listed here. Non-OverrideSpawn
-- modes always get the normal appearance pass.
hg = hg or {}

local DEFAULT_APPEARANCE_MODES = {
    -- Homicide and every top-level homicide variant. Subtypes such as
    -- standard/fragile/wildwest resolve to "hmcd" through zb:GetMode, but the
    -- variants registered in their own mode folder keep their own name.
    hmcd = true,
    fractured = true,
    fear = true,
    meleecity = true,
    confusion = true,
    disguised = true,
    tension = true,
    framed = true,
    hitman = true,
    undercover = true,
    rivals = true,
    seenoevil = true, -- its shared look comes from MODE:PlayerAppearance

    brawl = true,
    dm = true,
    dm_melee = true,
    shooter = true,
    strange = true,
    slasher = true,
}

function hg.ShouldApplyDefaultAppearance()
    local modeName = nil
    if CurrentRound then
        local ok, modeTbl, roundName = pcall(CurrentRound)
        if ok then
            if istable(modeTbl) and isstring(modeTbl.name) then
                modeName = modeTbl.name
            elseif isstring(roundName) then
                modeName = roundName
            end
        end
    end
    if not modeName and zb then
        modeName = zb.CROUND_MAIN
    end
    if not modeName then return false end
    return DEFAULT_APPEARANCE_MODES[modeName] == true
end