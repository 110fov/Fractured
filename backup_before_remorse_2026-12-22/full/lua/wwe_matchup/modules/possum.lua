-- possum
local CFG = {
	ANIM_ATTACKER = "possum_zero",
	ANIM_TARGET = "possum_one",
	COOLDOWN = 5,
}

WWE.RegisterMove("possum", {
	Cooldown = CFG.COOLDOWN,
	Condition = WWE.IsGrounded,
	Execute = function(ply, target)
		local aId, aDur = WWE.GetSequence(ply, CFG.ANIM_ATTACKER)
		local tId, tDur = WWE.GetSequence(target, CFG.ANIM_TARGET)
		if not aId or not tId or aDur <= 0 or tDur <= 0 then
			ply:ChatPrint("[WWE] Possum animations are not loaded on this model.")
			return false
		end

		local dur = math.max(aDur, tDur)
		local originPos = hg.GetCurrentCharacter(ply):GetPos()
		local originAng = Angle(0, ply:EyeAngles().yaw, 0)

		target:SetPos(originPos)
		target:SetEyeAngles(originAng)

		local ragA = WWE.RagdollDown(ply, ply:GetModel(), CFG.ANIM_ATTACKER, dur, { pos = originPos, angles = originAng })
		local ragT = WWE.RagdollDown(target, target:GetModel(), CFG.ANIM_TARGET, dur, { pos = originPos, angles = originAng })
		if not IsValid(ragA) or not IsValid(ragT) then
			if IsValid(ragA) then WWE.StandUp(ply) end
			return false
		end

		timer.Simple(3, function()
			if not IsValid(ragA) then return end
			local finger = ragA:LookupBone("ValveBiped.Bip01_R_Finger01")
			if finger then
				ragA:ManipulateBoneAngles(finger, Angle(30, 90, 0))
			end
			for i = 4, 1, -1 do
				local bone = ragA:LookupBone("ValveBiped.Bip01_R_Finger" .. tostring(i) .. "1")
				if bone then
					ragA:ManipulateBoneAngles(bone, Angle(0, -90, 0))
				end
			end
		end)

		timer.Simple(math.max(dur - 3, 0.1), function()
			if IsValid(ply) then WWE.StandUp(ply) end
			if IsValid(target) and target.organism then
				target.organism.disorientation = 2
			end
		end)

		constraint.NoCollide(ragA, ragT, 0, 0)
	end,
})
