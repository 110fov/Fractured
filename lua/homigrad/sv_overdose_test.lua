-- overdose_test [analgesia]  (admin / singleplayer)
-- Sets your analgesia so the overdose visuals (cl_analgesia_prism.lua) can be
-- checked. Visuals start above 1.5 and peak at 4. This is the real organism
-- value: above 1.5 breathing also starts failing, so it can kill you, and it
-- wears off on its own like a real dose. overdose_test 0 clears it.
concommand.Add("overdose_test", function(ply, _, args)
	if not IsValid(ply) or (not game.SinglePlayer() and not ply:IsAdmin()) then return end
	local org = ply.organism
	if not org then return end
	local v = math.Clamp(tonumber(args[1]) or 2.5, 0, 4)
	org.analgesia = v
	ply:ChatPrint("overdose_test: analgesia set to " .. v)
end)
