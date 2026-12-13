-- Azkabath's Dynamic Fabric port: send the wrinkle texture to multiplayer
-- clients and make sure the client script is downloadable.
AddCSLuaFile("autorun/client/cl_fractured_dynamic_fabric.lua")

local files = {
    "materials/models/fractured/dynamic_fabric/azkabath/folds.vmt",
    "materials/models/fractured/dynamic_fabric/azkabath/folds_tex.vtf",
}

for _, path in ipairs(files) do
    if file.Exists(path, "GAME") then
        resource.AddFile(path)
    end
end

