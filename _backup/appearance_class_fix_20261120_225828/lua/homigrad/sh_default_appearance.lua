-- Modes where the default (random) player appearance should be applied.
-- On every other gamemode, leave appearance to Z-City / the gamemode itself.
hg = hg or {}

local DEFAULT_APPEARANCE_MODES = {
    hmcd = true,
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
    return DEFAULT_APPEARANCE_MODES[modeName] == true
end