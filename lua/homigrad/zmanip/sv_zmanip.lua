util.AddNetworkString("RunZManipAnim")

function hg.RunZManipAnim(ply, anim, revers, timeOveride, additionalTbl)
	net.Start("RunZManipAnim")
		net.WritePlayer(ply)
		net.WriteString(anim or "")
		net.WriteBool(revers or false)
		net.WriteFloat(timeOveride or 0)
		net.WriteTable(additionalTbl or {})
	net.SendPVS(ply:GetPos())
end

-- The old PlayerUse hook ("ZManipUseAnim") played the left-arm "use"/"interact"
-- reach animation every time E was used or held. Removed on request: E now
-- interacts without any first-person arm animation.


hook.Add("Player Think", "ZManipSwimAnim", function(ply, time, dtime)
	if ply:WaterLevel() > 0 and !ply:IsOnGround() and ply:GetVelocity():LengthSqr() > 3000 and (!ply.ZManipSwimCD or ply.ZManipSwimCD < CurTime()) then
		ply.ZManipSwimCD = CurTime() + 0.95
		if not (ply:WaterLevel() > 2) then
			local snd = math.random(1,11)
			ply:EmitSound("zcitysnd/player/footsteps/wade" .. ( snd ) .. ".wav")
		end
		if IsValid(ply:GetActiveWeapon()) and ishgweapon(ply:GetActiveWeapon()) then
			if ply:KeyDown(IN_FORWARD) or ply:KeyDown(IN_MOVERIGHT) then
				hg.RunZManipAnim(ply, "swimforward")
			else
				hg.RunZManipAnim(ply, "swimleft")
			end
		end
	end
end)

local gestures = {
	["fuckyou"] = {"fuckyou", false},
	["thumb_up"] = {"thump_up", false},
	["point"] = {"point", false},
	--["door_open_back"] = {"door_open_back", false},
	--["door_open_forward"] = {"door_open_forward", false},
	--["usedoor"] = "usedoor",
	--["visordown"] = "visordown"
}

concommand.Add("hg_hand_gesture",function( ply, cmd, args )
	ply.handGestureCD = ply.handGestureCD or 0
	if ply.handGestureCD > CurTime() then return end

	if args[1] and gestures[args[1]] then
		hg.RunZManipAnim( ply, gestures[args[1]][1], gestures[args[1]][2] )
	elseif not args[1] then
		local gestur = table.Random(gestures)
		hg.RunZManipAnim( ply, gestur[1], gestur[2] )
	end

	ply.handGestureCD = CurTime() + 2
end)