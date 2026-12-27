-- hg_zoom eye growth, server side.
-- Only the zoom state is networked; every client draws the eyes in 3D so
-- other players, cameras and third-person views see them. The owner's own
-- client hides them in first person.

util.AddNetworkString("HG_ZoomEyes")

-- Eyeball models/materials used by the zoom effect. The files live in the
-- Fractured content pack; these entries make sure clients without the pack
-- still receive them.
local EYE_ASSETS = {
	"models/gore/head_eye01.mdl",
	"models/gore/head_eye01.vvd",
	"models/gore/head_eye01.dx80.vtx",
	"models/gore/head_eye01.dx90.vtx",
	"models/gore/head_eye01.phy",
	"models/gore/head_eye02.mdl",
	"models/gore/head_eye02.vvd",
	"models/gore/head_eye02.dx80.vtx",
	"models/gore/head_eye02.dx90.vtx",
	"models/gore/head_eye02.phy",
	"materials/models/gore/gorehumanhead.vmt",
	"materials/models/gore/gorehumanhead_d.vtf",
	"materials/models/gore/gorehumanhead_exp.vtf",
	"materials/models/gore/gorehumanhead_n.vtf",
}

for _, path in ipairs(EYE_ASSETS) do
	if resource and resource.AddFile then resource.AddFile(path) end
	if util and util.PrecacheModel and string.EndsWith(path, ".mdl") then
		util.PrecacheModel(path)
	end
end

net.Receive("HG_ZoomEyes", function(_, ply)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local on = net.ReadBool()
	ply:SetNWBool("HG_Zooming", on)
	ply:SetNWFloat("HG_ZoomingAt", CurTime())
end)

hook.Add("PlayerDeath", "hg_zoom_state_death", function(ply)
	if IsValid(ply) then
		ply:SetNWBool("HG_Zooming", false)
	end
end)

hook.Add("PlayerSpawn", "hg_zoom_state_spawn", function(ply)
	if IsValid(ply) then
		ply:SetNWBool("HG_Zooming", false)
	end
end)
