-- Procedural wound holding for the fake ragdoll.
--
-- While a player is faked (on the floor) and conscious, they reach for the
-- most significant wound on their body with the nearest healthy arm. The
-- target is pulled into a half-space in front of the chest so the arms never
-- disappear behind the body. Pressing either mouse button releases the hold
-- and returns full control to the player. Unconscious/faked-out players do
-- not grab, and an amputated/paralysed arm is not used.

local BLOCK_AFTER_MOUSE = 1.6

local function BoneUsable(org, bone)
	if not bone then return false end
	if bone:find("_L_", 1, true) and org.larmamputated then return false end
	if bone:find("_R_", 1, true) and org.rarmamputated then return false end
	return true
end

local function WoundScore(wound, arterial)
	local size = tonumber(wound[1]) or 0
	local created = tonumber(wound[8] or wound[5]) or 0
	-- Significant first, with a mild bonus for recently-created wounds. The
	-- server updates [5] while bleeding, so this is only a tie-breaker.
	local recency = math.Clamp(1 - (CurTime() - created) / 90, 0, 1)
	return size * 10 + recency * 8 + (arterial and 25 or 0)
end

local function PickWound(ply, ent, org)
	local best, bestScore, bestArterial

	local function consider(list, arterial)
		for _, wound in ipairs(list or {}) do
			local bone = wound[4]
			if not bone or not BoneUsable(org, bone) then continue end
			if not ent:LookupBone(bone) then continue end
			local score = WoundScore(wound, arterial)
			if not best or score > bestScore then
				best, bestScore, bestArterial = wound, score, arterial
			end
		end
	end

	local wounds = (ent.wounds and #ent.wounds > 0) and ent.wounds or ply.wounds
	local arterial = (ent.arterialwounds and #ent.arterialwounds > 0) and ent.arterialwounds or ply.arterialwounds
	consider(arterial, true)
	consider(wounds, false)
	return best, bestArterial
end

local function WoundWorldPos(ent, wound)
	local boneIndex = ent:LookupBone(wound[4])
	if not boneIndex then return end
	local matrix = ent:GetBoneMatrix(boneIndex)
	if not matrix then return end
	local localPos = wound[2]
	if not localPos then return end
	local pos = LocalToWorld(localPos, wound[3] or angle_zero, matrix:GetTranslation(), matrix:GetAngles())
	return pos
end

local function PickArm(ply, ent, org, woundPos, chest, chestAng)
	-- Prefer the arm on the same side of the body as the wound; crossing the
	-- torso is what made the old custom slap look broken. If that arm is
	-- damaged/amputated, fall back to the other one.
	local right = chestAng:Right()
	local side = (woundPos - chest):Dot(right) >= 0 and "R" or "L"
	local damaged = {
		L = (org and (org.larmamputated or (org.larm or 0) >= 0.99)),
		R = (org and (org.rarmamputated or (org.rarm or 0) >= 0.99)),
	}
	if damaged[side] then
		side = side == "R" and "L" or "R"
	end
	if damaged[side] then return end
	if side == "R" and hg.CanUseRightHand and not hg.CanUseRightHand(ply) then return end
	if side == "L" and hg.CanUseLeftHand and not hg.CanUseLeftHand(ply) then return end
	return side
end

hook.Add("ZC_PostTPIK", "hg_wound_grab", function(ent, ply, wpn)
	if not IsValid(ply) or not IsValid(ent) then return end
	if not IsValid(ply.FakeRagdoll) or ent ~= ply.FakeRagdoll then return end
	if not hg.ZC_SolveArm then return end

	local org = ply.organism or ent.organism
	if not org then return end

	local block = ply.zc_woundgrab_block or 0
	if CurTime() < block then return end

	-- Mouse input means the player wants to punch/push/control themselves.
	if ply:KeyDown(IN_ATTACK) or ply:KeyDown(IN_ATTACK2) then
		ply.zc_woundgrab_block = CurTime() + BLOCK_AFTER_MOUSE
		ply.zc_woundgrab = nil
		return
	end
	if ply:KeyDown(IN_DUCK) then
		ply.zc_woundgrab = nil
		return
	end

	if org.otrub or org.incapacitated or (org.consciousness or 1) < 0.35 then
		ply.zc_woundgrab = nil
		return
	end
	if ent.noHead or ent.headexploded then
		ply.zc_woundgrab = nil
		return
	end

	local state = ply.zc_woundgrab
	if not state or (state.next or 0) < CurTime() then
		local wound, arterial = PickWound(ply, ent, org)
		if not wound then
			ply.zc_woundgrab = nil
			return
		end

		local pos = WoundWorldPos(ent, wound)
		if not pos then
			ply.zc_woundgrab = nil
			return
		end

		local spineBone = ent:LookupBone("ValveBiped.Bip01_Spine4")
			or ent:LookupBone("ValveBiped.Bip01_Spine2")
			or ent:LookupBone("ValveBiped.Bip01_Spine")
		if not spineBone then
			ply.zc_woundgrab = nil
			return
		end
		local spineMat = ent:GetBoneMatrix(spineBone)
		if not spineMat then
			ply.zc_woundgrab = nil
			return
		end

		local chest = spineMat:GetTranslation()
		local chestAng = spineMat:GetAngles()
		local forward = chestAng:Forward()

		-- Keep the target in front of the torso. A back wound is grabbed at
		-- the closest point the hand can reach in front instead of threading
		-- the arm through the body.
		local relative = pos - chest
		if relative:Dot(forward) < 4 then
			local side = relative:Dot(chestAng:Right())
			local up = relative:Dot(chestAng:Up())
			pos = chest + forward * 9 + chestAng:Right() * math.Clamp(side, -9, 9) + chestAng:Up() * math.Clamp(up, -8, 8)
		end

		local side = PickArm(ply, ent, org, pos, chest, chestAng)
		if not side then
			ply.zc_woundgrab = nil
			return
		end

		state = {
			side = side,
			pos = pos,
			ang = chestAng,
			next = CurTime() + 0.18,
			arterial = arterial,
		}
		ply.zc_woundgrab = state
	end

	if not state or not state.pos then return end

	local wm
	if IsValid(wpn) and wpn.GetWM then
		wm = wpn:GetWM()
		if not IsValid(wm) and wpn.DrawWorldModel then
			-- The SWEP creates its clientside reference arms lazily in
			-- DrawWorldModel; in fake that draw is often skipped, so GetWM
			-- stayed nil and wound grabbing silently returned.
			pcall(wpn.DrawWorldModel, wpn)
			wm = wpn.GetWM and wpn:GetWM() or nil
		end
	end

	-- Wound grabbing must not depend on the active weapon having built its
	-- world model. SolveArm only needs the arm model's hand/finger pose; the
	-- hand target is supplied by `extra`, so a plain arms model works.
	if not IsValid(wm) then
		if not IsValid(ply.zc_woundgrab_wm) then
			ply.zc_woundgrab_wm = ClientsideModel("models/weapons/c_arms_citizen.mdl", RENDERGROUP_OPAQUE)
			if IsValid(ply.zc_woundgrab_wm) then
				ply.zc_woundgrab_wm:SetNoDraw(true)
				local m = ply.zc_woundgrab_wm
				ply:CallOnRemove("zc_woundgrab_wm", function() if IsValid(m) then m:Remove() end end)
			end
		end
		wm = ply.zc_woundgrab_wm
	end
	if not IsValid(wm) then return end
	if wm:GetSequence() < 0 then
		local seq = wm:LookupSequence("fists_idle_01") or wm:LookupSequence("Idle")
		if seq and seq >= 0 then wm:SetSequence(seq) end
	end
	wm:SetupBones()
	local wh = wm:LookupBone("ValveBiped.Bip01_" .. state.side .. "_Hand")
	if not wh then return end
	local whM = wm:GetBoneMatrix(wh)
	if not whM then return end

	-- SolveArm takes an offset from the fists model's hand, then clamps the
	-- whole two-bone chain into reach. The hand therefore stays attached.
	local extra = state.pos - whM:GetTranslation()
	hg.ZC_SolveArm(ent, wm, state.side, state.ang or ent:GetAngles(), 1, extra, false)
end)

hook.Add("PlayerDeath", "hg_wound_grab_clear", function(ply)
	ply.zc_woundgrab = nil
end)
hook.Add("PlayerSpawn", "hg_wound_grab_clear", function(ply)
	ply.zc_woundgrab = nil
	ply.zc_woundgrab_block = nil
end)
