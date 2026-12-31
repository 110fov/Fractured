hg = hg or {}

local vpang = Angle(1,-2,1)
local function drop(ply, wep, newWeapon, vel)
	-- let go of on purpose (the command, the chat, switching to something else),
	-- not knocked out of the hand
	local meant = isstring(wep) or (isentity(newWeapon) and IsValid(newWeapon))
	local wep = isentity(wep) and wep or ply:GetActiveWeapon()
	if not IsValid(wep) or wep.NoDrop then return end
	if ply:GetNWFloat("willsuicide", 0) > 0 then return end -- you cant escape.
	local eyeAngles = ply:LocalEyeAngles()
	local isWep = wep.ismelee2 or ishgweapon(wep)
	if not meant then ply:ViewPunch(vpang) end
	timer.Simple(isWep and 0.0 or 0.0,function()
		if not IsValid(ply) or not IsValid(wep) then return end
		local pos, ang
		-- a wheelbarrow is let go of, not thrown: nothing for the arms to do
		if wep.IsWheelbarrow then meant = false end
		
		if wep.WorldModel_Transform then
			pos, ang = wep:WorldModel_Transform(true)
		end
		
		if not IsValid(newWeapon) then
			ply:SelectWeapon("weapon_hands_sh")
			ply:SetActiveWeapon(ply:GetWeapon("weapon_hands_sh"))
		else
			ply:SelectWeapon(newWeapon:GetClass())
			ply:SetActiveWeapon(newWeapon)
		end

		local speed
		if not IsValid(wep.fakeGun) then
			if meant and hg.TossSpeed then
				speed = hg.TossSpeed(ply, IsValid(newWeapon) and 60 or 130)
			else
				speed = eyeAngles:Forward() * (isnumber(vel) and vel or 250) + ply:GetVelocity()
			end
		end
		local both = not IsValid(newWeapon) and wep.weaponInvCategory == 1
		if meant and hg.TossAnim then hg.TossAnim(ply, wep, both) end
		ply:DropWeapon(wep, nil, speed)
		if not IsValid(wep) then return end
		
		wep.init = true
		wep.IsSpawned = true

		timer.Simple(0,function()
			if not IsValid(wep) or not IsValid(ply) then return end
			if meant and hg.TossRelease and ply:Alive() and not IsValid(ply.FakeRagdoll) then
				-- thrown from the hand (sv_item_hands.lua)
				if ang then wep:SetAngles(ang) end
				hg.TossRelease(ply, wep, both, IsValid(newWeapon) and 60 or 130, 70)
				if wep.fracHeld then return end
			end
			if pos and ang then
				local tr = {}
				tr.start = ply:EyePos()
				tr.endpos = pos
				tr.filter = {ply,wep}
				tr.mask = MASK_SOLID
				local tr = util.TraceLine(tr)
				if tr.Hit then pos = ply:EyePos() end
				wep:SetPos(pos)
				wep:SetAngles(ang)
			end
		end)

		if not wep.IsWheelbarrow then ply:ViewPunch(meant and Angle(0.6,-0.8,0.5) or Angle(-1,5,-2)) end
		wep:SetOwner()
		if IsValid(wep.fakeGun) then wep:RemoveFake() end	
	end)
end

hg.drop = drop

concommand.Add("drop", drop)
concommand.Add("dropweapon", drop)
concommand.Add("-drop", drop)
concommand.Add("-dropweapon", drop)
local whitelist = {
	["*drop"] = true,
	["/drop"] = true,
	["!drop"] = true
}

hook.Add("HG_PlayerSay", "homigrad-drop-weapons", function(ply, txtTbl, text)
	if whitelist[text] then
		drop(ply, "drop")
		txtTbl[1] = ""
	end
end)