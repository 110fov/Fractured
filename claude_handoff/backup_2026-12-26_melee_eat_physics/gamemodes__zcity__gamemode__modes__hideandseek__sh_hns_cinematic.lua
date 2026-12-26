local MODE = MODE

--[[ Hide and Seek camera intros, cut like a film.
	seekers (released) : they stand in a triangle behind the lead seeker. Boots and
	                     blades from the floor, past them from the side, up at all of
	                     them, the lead's face, black, your own eyes.
	hiders (round start): they run. Along with their feet, ahead of them looking back,
	                     then from above into your own head without a cut.

	sv_hns_cinematic.lua puts the group in formation and starts it,
	cl_hns_cinematic.lua is the camera, this file holds everyone's input still. ]]

MODE.HNSCineCvar = CreateConVar("hg_hns_cinematics", "1", FCVAR_ARCHIVE + FCVAR_NOTIFY + FCVAR_REPLICATED, "Hide and Seek: camera intros for the seekers and the hiders", 0, 1)

MODE.HNS_CINE_HIDER, MODE.HNS_CINE_SEEKER = 0, 1

-- len = the whole thing; flyAt = when the last shot starts; cuts = when each shot starts
MODE.HNS_CINE = {
	[MODE.HNS_CINE_SEEKER] = { len = 7.6, flyAt = 6.3, cuts = { 0, 2.0, 3.8, 6.3 } },
	[MODE.HNS_CINE_HIDER] = { len = 5.4, flyAt = 3.5, cuts = { 0, 1.7, 3.5 } },
}

-- both realms, so the client predicts the same walk the server does
hook.Add("StartCommand", "HNS_CineLock", function(ply, cmd)
	local now = CurTime()
	local untilT = ply:GetNWFloat("hns_cine_until", 0)
	local yaw = ply:GetNWFloat("hns_cine_yaw", 0)
	local walk = ply:GetNWFloat("hns_cine_walk", 0)
	-- your own client knows from the start message, before the networked values land
	local mine = CLIENT and ply == LocalPlayer() and MODE.HNSCineLocal
	if mine then untilT, yaw, walk = mine.untilT, mine.yaw, mine.walk end
	if untilT <= now or not ply:Alive() then return end

	cmd:ClearButtons()
	cmd:ClearMovement()
	cmd:SetViewAngles(Angle(0, yaw, 0))
	if walk > now then
		cmd:AddKey(IN_FORWARD)
		cmd:AddKey(IN_SPEED)
		cmd:SetForwardMove(ply:GetRunSpeed())
	end
end)
