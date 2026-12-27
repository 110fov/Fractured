-- rainmaker
local CFG = {
	ANIM_ATTACKER = "okada_rainmaker_zero.smd",
	ANIM_TARGET = "okada_rainmaker_one.smd",
	COOLDOWN = 5,
}

WWE.RegisterMove("rainmaker", {
	Cooldown = CFG.COOLDOWN,
	Condition = WWE.IsStanding,
	Execute = function(ply, target)
		local aId, aDur = WWE.GetSequence(ply, CFG.ANIM_ATTACKER)
		local tId, tDur = WWE.GetSequence(target, CFG.ANIM_TARGET)
		if not aId or not tId or aDur <= 0 or tDur <= 0 then
			ply:ChatPrint("[WWE] Rainmaker animations are not loaded on this model.")
			return false
		end

		local dur = math.max(aDur, tDur)
		local originPos = ply:GetPos()
		local originAng = Angle(0, ply:EyeAngles().yaw, 0)

		target:SetPos(originPos)
		target:SetEyeAngles(originAng)

		local ragA = WWE.RagdollDown(ply, ply:GetModel(), CFG.ANIM_ATTACKER, dur, { pos = originPos, angles = originAng })
		local ragT = WWE.RagdollDown(target, target:GetModel(), CFG.ANIM_TARGET, dur, { pos = originPos, angles = originAng })
		if not IsValid(ragA) or not IsValid(ragT) then
			if IsValid(ragA) then WWE.StandUp(ply) end
			return false
		end

		constraint.NoCollide(ragA, ragT, 0, 0)

		timer.Simple(math.max(dur - 3, 0.1), function()
			if IsValid(target) and target.organism then
				target.organism.disorientation = 5
			end
		end)

		timer.Simple(dur, function()
			if IsValid(ply) then WWE.StandUp(ply) end
		end)
	end,
})
