local MODE = MODE

--[[ Hide and Seek camera intros.
	seekers (released) : they stand in a triangle behind the lead seeker, the
	                     camera falls out of the sky and settles in front of
	                     them, then it flies round into
	                     your own head and you get control.
	hiders (round start): the same, faster, while they all walk forward.

	sv_hns_cinematic.lua puts the group in formation and starts it,
	cl_hns_cinematic.lua is the camera, this file holds everyone's input still. ]]

MODE.HNSCineCvar = CreateConVar("hg_hns_cinematics", "1", FCVAR_ARCHIVE + FCVAR_NOTIFY + FCVAR_REPLICATED, "Hide and Seek: camera intros for the seekers and the hiders", 0, 1)

MODE.HNS_CINE_HIDER, MODE.HNS_CINE_SEEKER = 0, 1

-- len = the whole thing; fall = the way down; flyAt = when it leaves for your head
MODE.HNS_CINE = {
	[MODE.HNS_CINE_SEEKER] = { len = 6.8, fall = 4.0, flyAt = 5.2 },
	[MODE.HNS_CINE_HIDER] = { len = 4.2, fall = 2.7, flyAt = 2.8 },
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
		cmd:SetForwardMove(ply:GetWalkSpeed())
	end
end)
