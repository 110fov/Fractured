-- hg_zoom eye growth, server side.
-- Only the zoom state is networked; every client draws the eyes in 3D so
-- other players, cameras and third-person views see them. The owner's own
-- client hides them in first person.

util.AddNetworkString("HG_ZoomEyes")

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
