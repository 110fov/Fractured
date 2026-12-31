local MODE = MODE

--[[ The seekers' camera intro in Hide and Seek, cut like a film, when they are let out:
	they stand in a triangle behind the lead seeker. Boots and blades from the floor,
	past them from the side, up at all of them, the lead's face, black, your own eyes.
	(The hiders' intro is only a few words, in cl_hideandseek.lua.)

	sv_hns_cinematic.lua puts the group in formation and starts it,
	cl_hns_cinematic.lua is the camera, this file holds everyone's input still. ]]

MODE.HNSCineCvar = CreateConVar("hg_hns_cinematics", "1", FCVAR_ARCHIVE + FCVAR_NOTIFY + FCVAR_REPLICATED, "Hide and Seek: camera intro for the seekers", 0, 1)

MODE.HNS_CINE_HIDER, MODE.HNS_CINE_SEEKER = 0, 1

-- len = the whole thing; flyAt = when the last shot starts; cuts = when each shot starts
MODE.HNS_CINE = { len = 7.6, flyAt = 6.3, cuts = { 0, 2.0, 3.8, 6.3 } }

-- both realms, so the client holds still like the server does
hook.Add("StartCommand", "HNS_CineLock", function(ply, cmd)
	local now = CurTime()
	local untilT = ply:GetNWFloat("hns_cine_until", 0)
	local yaw
	-- your own client knows from the start message, before the networked values land
	local mine = CLIENT and ply == LocalPlayer() and MODE.HNSCineLocal
	if mine then untilT, yaw = mine.untilT, mine.yaw end
	if untilT <= now or not ply:Alive() then return end
	yaw = yaw or ply:GetNWFloat("hns_cine_yaw", 0)

	cmd:ClearButtons()
	cmd:ClearMovement()
	cmd:SetViewAngles(Angle(0, yaw, 0))
end)
