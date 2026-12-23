-- somebody looks over their melee weapon: everyone near sees it (cl_melee_inspect.lua)
util.AddNetworkString("hg_melee_inspect")

net.Receive("hg_melee_inspect", function(_, ply)
	if (ply.hgLookNext or 0) > CurTime() then return end
	ply.hgLookNext = CurTime() + 1
	local wep = ply:GetActiveWeapon()
	if not ply:Alive() or not IsValid(wep) or not wep.ismelee2 then return end
	local near = RecipientFilter()
	near:AddPVS(ply:EyePos())
	near:RemovePlayer(ply)
	if near:GetCount() == 0 then return end
	net.Start("hg_melee_inspect", true)
	net.WriteEntity(wep)
	net.Send(near)
end)