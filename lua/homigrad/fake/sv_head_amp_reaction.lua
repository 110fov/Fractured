-- What the body does when its head comes off. The moves are the "behead" program
-- in sv_body_motor.lua: the spine still has reflexes of its own for a while.
--   shaking arms and legs that slow down / the arms lift, cross and fall /
--   one heel drawn in, hands to the chest / everything stretched out, then slack
-- A body that was standing goes down first: the legs stop, or it takes a moment
-- to notice and folds forward.

local function StartReaction(rag, mode)
	if not IsValid(rag) or not rag:IsRagdoll() or not hg.Motor or rag.hgHeadAmpDone then return end
	local ply = rag.ply
	if not IsValid(ply) or not ply:IsPlayer() then return end
	rag.hgHeadAmpDone = true

	-- stretchy joints let the jerks pull the whole body off the floor
	rag.hgStretchDisabled = true
	pcall(function() rag:SetSaveValue("m_ragdoll.allowStretch", false) end)

	-- one body in five is simply dead
	if not mode and math.random(5) == 1 then
		hg.Motor.Start(rag, "fold", { crumple = true, prio = 8 })
		return
	end

	local time = math.Rand(7, 13)
	local falling = hg.Motor.Start(rag, "fold", { crumple = math.random(4) > 1, prio = 8 })
	local data = { time = time, mode = mode, wait = true, prio = 8 }
	if falling then
		local m = hg.Motor.Get(rag)
		m.next = { "behead", data }
		time = time + m.ends - CurTime()
	else
		hg.Motor.Start(rag, "behead", data)
	end
	-- clients keep the fists closed for as long
	ply:SetNWFloat("ZC_HeadAmpUntil", CurTime() + time * 0.55)
end

hg.StartHeadAmpReaction = StartReaction

hook.Add("hg_head_amputated", "HG_HeadAmpReaction", function(rag)
	-- a standing player is passed as the player, the body comes a tick later
	if IsValid(rag) and rag:IsPlayer() then
		timer.Simple(0.05, function()
			if not IsValid(rag) then return end
			local death = rag:GetNWEntity("RagdollDeath")
			if not IsValid(death) then death = rag.FakeRagdoll end
			if IsValid(death) then
				death.ply = death.ply or rag
				StartReaction(death)
			end
		end)
	else
		StartReaction(rag)
	end
end)