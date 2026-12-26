Go 'lua\homigrad\fake\cl_fake.lua' {
Sub-F 'hook.Add("Player Getup", "Fake", function(ply)' '-- (somebody who joined after you had nobody watching for their first fall: until they spawned
-- again everything done to the lying body went to where they had stood)
hook.Add("NetworkEntityCreated", "hg_watch_falls", function(ent)
	if not ent:IsPlayer() then return end
	ent:SetNWVarProxy("RagdollDeath", funcrag)
	ent:SetNWVarProxy("FakeRagdoll", funcrag)
end)
timer.Create("hg_watch_falls", 0.3, 0, function()
	for _, ply in player.Iterator() do
		local rag = ply:GetNWEntity("FakeRagdoll")
		if not IsValid(ply.FakeRagdoll) and IsValid(rag) and ply:Alive() and rag:GetNWEntity("ply") == ply then
			-- (twice in a row: it may be on its way)
			if ply.hgMissedFall == rag then funcrag(ply, "FakeRagdoll", nil, rag) else ply.hgMissedFall = rag end
		else ply.hgMissedFall = nil end
	end
end)

hook.Add("Player Getup", "Fake", function(ply)'
}