AddCSLuaFile()
AddCSLuaFile("zcblood/sh_zcblood_decals.lua")
AddCSLuaFile("zcblood/cl_zcblood.lua")
AddCSLuaFile("zcblood/cl_zcblood_physics.lua")
include("zcblood/sh_zcblood_decals.lua")

-- Wiley's blood (ZCBlood) is the blood renderer:
--   * cl_zcblood_physics.lua replaces Z-City's droplet draw/physics
--     (bloodparticles_hook[1]/[2]) with Wiley's streams, wall runs and splashes
--   * cl_zcblood.lua maps Z-City's decal names to Wiley's decals, grows blood
--     pools under still bleeding bodies and leaves bloody footprints
--   * sv_zcblood.lua networks each body's bleed rate (zcbBleed) for the pools

if SERVER then
	include("zcblood/sv_zcblood.lua")
else
	include("zcblood/cl_zcblood.lua")
	include("zcblood/cl_zcblood_physics.lua")
end
