AddCSLuaFile()
AddCSLuaFile("zcblood/sh_zcblood_decals.lua")
include("zcblood/sh_zcblood_decals.lua")

if SERVER then
	AddCSLuaFile("zcblood/cl_zcblood.lua")
	AddCSLuaFile("zcblood/cl_zcblood_physics.lua")
	include("zcblood/sv_zcblood.lua")
else
	include("zcblood/cl_zcblood.lua")
	include("zcblood/cl_zcblood_physics.lua")
end
--yes bro