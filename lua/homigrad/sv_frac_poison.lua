-- Tells a poisoner that something was laced (drawn in hud/cl_frac_look_ui.lua).
util.AddNetworkString("frac_poison_done")

-- kind: short text, e.g. "Laced with cyanide"
function hg.PoisonDone(ply, ent, kind)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	net.Start("frac_poison_done")
		net.WriteEntity(IsValid(ent) and ent or NULL)
		net.WriteString(kind)
	net.Send(ply)
end
