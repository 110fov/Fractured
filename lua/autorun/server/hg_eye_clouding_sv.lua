-- Death eye clouding: stamp the corpse with the time of death so the client
-- can fade the grey eye overlay in from 60 s to 90 s.

if not SERVER then return end

hook.Add("RagdollDeath", "hg_eye_clouding", function(ply, rag)
	local body = IsValid(rag) and rag or nil

	if not IsValid(body) and IsValid(ply) then
		body = ply.FakeRagdoll or ply:GetRagdollEntity()
	end

	if IsValid(body) and body:GetNWFloat("HG_DeathAt", 0) <= 0 then
		body:SetNWFloat("HG_DeathAt", CurTime())
	end
end)
