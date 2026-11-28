if SERVER then
    -- The ffv lightning files ship with another addon; only ship the ones that
    -- actually exist or AddCSLuaFile spams "Couldn't find" errors at startup.
    local files = {
        "effects/ffvlightningbolt.lua",
        "weapons/gmod_tool/stools/ffvlightningrod.lua",
        "weapons/gmod_tool/stools/ffvsmite.lua",
        "entities/ffv_lightningrod.lua",
    }

    for _, path in ipairs(files) do
        if file.Exists(path, "LUA") then
            AddCSLuaFile(path)
        end
    end
end
