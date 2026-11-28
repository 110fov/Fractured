-- giantswing
local CFG = {
	ANIM_ATTACKER = "giantswing_zero",
	ANIM_TARGET = "giantswing_one",
	COOLDOWN = 5,
}

WWE.RegisterMove("giantswing", {
	Cooldown = CFG.COOLDOWN,
	Condition = WWE.IsStanding,
	Execute = function(ply, target)
		local aId, aDur = WWE.GetSequence(ply, CFG.ANIM_ATTACKER)
		local tId, tDur = WWE.GetSequence(target, CFG.ANIM_TARGET)
		if not aId or not tId or aDur <= 0 or tDur <= 0 then
			ply:ChatPrint("[WWE] giantswing animations are not loaded on this model.")
			return false
		end

		local dur = math.max(aDur, tDur)
		local originPos = ply:GetPos()
		local originAng = Angle(0, ply:EyeAngles().yaw + 180, 0)

		target:SetPos(originPos)
		target:SetEyeAngles(originAng)

		local ragA = WWE.RagdollDown(ply, ply:GetModel(), CFG.ANIM_ATTACKER, dur, { pos = originPos, angles = originAng })
		local ragT = WWE.RagdollDown(target, target:GetModel(), CFG.ANIM_TARGET, dur, { pos = originPos, angles = originAng })
		if not IsValid(ragA) or not IsValid(ragT) then
			if IsValid(ragA) then WWE.StandUp(ply) end
			return false
		end

		constraint.NoCollide(ragA, ragT, 0, 0)

		timer.Simple(math.max(dur - 0.5, 0.1), function()
			if IsValid(ply) then WWE.StandUp(ply) end
			if IsValid(ragT) then ragT.WWE_FakeVel = Vector(0, 0, 351) end
		end)

		timer.Simple(math.max(dur - 1.3, 0.1), function()
			if IsValid(ragT) then
				local anmT = ragT.AnimModule
				if IsValid(anmT) then anmT:Remove() end
			end
		end)

		timer.Simple(dur + 1, function()
			if IsValid(ragT) and not WWE.OverVoid(target) then
				ragT.WWE_FakeVel = Vector(0, 0, 0)
			end
		end)

		timer.Simple(15, function()
			if IsValid(ragT) then ragT.WWE_FakeVel = Vector(0, 0, 0) end
		end)
	end,
})
