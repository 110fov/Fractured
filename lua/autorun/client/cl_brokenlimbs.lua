if not CLIENT then return end

-- ============================================================================
-- Z-City broken limbs, client visual (ported from "ZCITY Broken limbs")
--
-- While a player is standing, broken limbs get a permanent knee/elbow bend.
-- Once the player is faked, the server-side loose ragdoll joint takes over and
-- this stops touching the standing model.
-- ============================================================================

local LIMBS = {
	{ key = "lleg", bone = "ValveBiped.Bip01_L_Calf",    axis = 2, bend = 70  },
	{ key = "rleg", bone = "ValveBiped.Bip01_R_Calf",    axis = 2, bend = 70  },
	{ key = "larm", bone = "ValveBiped.Bip01_L_Forearm", axis = 2, bend = -75 },
	{ key = "rarm", bone = "ValveBiped.Bip01_R_Forearm", axis = 2, bend = -75 },
}

local LERP_SPEED, WOBBLE_AMP, WOBBLE_FREQ = 8, 20, 9
local ZERO_ANGLE = Angle(0, 0, 0)

local function IsBroken(org, key)
	return org ~= nil and org[key] == 1 and not org[key .. "amputated"]
end

local function Apply(ent, org)
	ent.BL_Cur = ent.BL_Cur or {}
	local wobble = math.Clamp(ent:GetVelocity():Length() / 250, 0, 1)

	for _, limb in ipairs(LIMBS) do
		local id = ent:LookupBone(limb.bone)
		if id and id >= 0 then
			local broken = IsBroken(org, limb.key)
			local prev = ent.BL_Cur[limb.key] or 0

			if broken or prev ~= 0 then
				local target = broken
					and (limb.bend + math.sin(CurTime() * WOBBLE_FREQ + id) * WOBBLE_AMP * wobble)
					or 0
				local cur = Lerp(FrameTime() * LERP_SPEED, prev, target)

				if not broken and math.abs(cur) < 0.05 then
					cur = 0
					ent:ManipulateBoneAngles(id, ZERO_ANGLE)
				else
					local ang = Angle(0, 0, 0)
					ang[limb.axis] = cur
					ent:ManipulateBoneAngles(id, ang)
				end

				ent.BL_Cur[limb.key] = cur
			end
		end
	end
end

local function Reset(ply)
	if not IsValid(ply) or not ply.BL_Cur then return end
	for _, limb in ipairs(LIMBS) do
		local id = ply:LookupBone(limb.bone)
		if id and id >= 0 then ply:ManipulateBoneAngles(id, ZERO_ANGLE) end
		ply.BL_Cur[limb.key] = 0
	end
end

hook.Add("Think", "BrokenLimbs_Apply", function()
	for _, ply in ipairs(player.GetAll()) do
		if IsValid(ply) and ply:Alive() and ply.organism and not IsValid(ply.FakeRagdoll) then
			Apply(ply, ply.organism)
		end
	end
end)

hook.Add("PlayerSpawn", "BrokenLimbs_Reset", function(ply)
	Reset(ply)
end)

print("[brokenlimbs] client v1 loaded")
