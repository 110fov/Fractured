-- Loud things people do (shots, screams, blows), told to those close by so that eyes can turn
-- to them (cl_frac_eyes.lua): a client isn't told about sounds that the server plays.
util.AddNetworkString("Frac_Eyes")
local nextFor = {}
hook.Add("EntityEmitSound", "Frac_EyesFollow", function(d)
	if (d.SoundLevel or 0) < 75 or (d.Volume or 1) < 0.35 then return end
	local e = d.Entity
	if not IsValid(e) then return end
	local ply = e:IsPlayer() and e or e:IsWeapon() and e:GetOwner() or e:IsRagdoll() and hg.RagdollOwner and hg.RagdollOwner(e)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	local now = CurTime()
	if (nextFor[ply] or 0) > now then return end
	nextFor[ply] = now + 0.7
	net.Start("Frac_Eyes", true)
	net.WriteEntity(ply)
	net.WriteBool(d.SoundLevel > 95)
	net.SendPAS(ply:GetPos())
end)
hook.Add("PlayerDisconnected", "Frac_EyesFollow", function(ply) nextFor[ply] = nil end)