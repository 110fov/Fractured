-- Bloods and Crips. They hold a pistol sideways, and that is how they hit something: any
-- other way of holding it is worse for them than for everybody else.
-- (the players' own choice of how to hold it stays: it only starts out sideways with every pistol)
hg = hg or {}
local GANG = { bloodz = true, groove = true }

-- how much the gun wanders and kicks, 1 is normal. The two poses count double for everybody else
function hg.PoseAim(ply, wep)
	if not IsValid(ply) or not ply:IsPlayer() then return 1 end
	local p = ply.posture or 0
	if not GANG[ply.PlayerClassName or ""] or not wep:IsPistolHoldType() then return (p == 7 or p == 8) and 2 or 1 end
	if p == 7 then return 0.55 end
	if p == 8 then return 0.9 end
	return 1.9
end

if CLIENT then return end

local function Pose(ply, n)
	ply.posture = n
	net.Start("change_posture")
	net.WriteEntity(ply)
	net.WriteInt(n, 9)
	net.Broadcast()
end
timer.Create("hg_gang_pose", 0.25, 0, function()
	for _, ply in player.Iterator() do
		if GANG[ply.PlayerClassName or ""] and ply:Alive() then
			local wep = ply:GetActiveWeapon()
			if wep ~= ply.hgPoseGun then
				ply.hgPoseGun = wep
				if IsValid(wep) and wep.ishgweapon and wep.IsPistolHoldType and wep:IsPistolHoldType() and ply.posture ~= 7 then Pose(ply, 7) end
			end
		elseif ply.hgPoseGun then
			ply.hgPoseGun = nil
			if ply.posture == 7 then Pose(ply, 0) end
		end
	end
end)