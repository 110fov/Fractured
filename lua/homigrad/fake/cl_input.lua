-- Client-side entry point for the fake/getup toggle. The server command still
-- works from console/server console, but players need this replicated command
-- so a key bound to "fake" actually reaches the server.
concommand.Add("fake", function()
	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() then return end

	net.Start("HG_FakeToggle")
	net.SendToServer()
end)
