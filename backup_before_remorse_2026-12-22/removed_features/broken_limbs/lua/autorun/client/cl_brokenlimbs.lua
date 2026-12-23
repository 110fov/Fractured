if not CLIENT then return end

-- ============================================================================
-- Z-City broken limbs, client visual (ported from "ZCITY Broken limbs")
--
-- While a player is standing, a broken limb is deformed like a real fracture:
-- the shin / forearm is kinked sideways (a way the joint can't bend) and twisted,
-- and the foot / hand below it hangs and rolls. It sways more while moving.
-- Once the player is faked, the server-side loose ragdoll joint takes over and
-- this stops touching the standing model.
--
-- ValveBiped calf / forearm axes: X runs down the bone, Y points back, Z to the
-- body's left. In ManipulateBoneAngles that makes pitch the sideways kink, yaw
-- the knee / elbow bend and roll the twist along the bone. Foot / hand: yaw
-- drops the toes / bends the wrist, roll rolls it. Right side kinks and turns
-- outward with +pitch / +roll, the left side with the opposite signs.
-- ============================================================================

local LIMBS = {
	lleg = {
		{bone = "ValveBiped.Bip01_L_Calf", ang = Angle(-24, 22, -38), sway = 1},
		{bone = "ValveBiped.Bip01_L_Foot", ang = Angle(0, 34, -26)},
	},
	rleg = {
		{bone = "ValveBiped.Bip01_R_Calf", ang = Angle(24, 22, 38), sway = 1},
		{bone = "ValveBiped.Bip01_R_Foot", ang = Angle(0, 34, 26)},
	},
	larm = {
		{bone = "ValveBiped.Bip01_L_Forearm", ang = Angle(-26, -30, -45), sway = 1},
		{bone = "ValveBiped.Bip01_L_Hand", ang = Angle(0, 48, -32)},
	},
	rarm = {
		{bone = "ValveBiped.Bip01_R_Forearm", ang = Angle(26, -30, 45), sway = 1},
		{bone = "ValveBiped.Bip01_R_Hand", ang = Angle(0, 48, 32)},
	},
}

local LERP_SPEED = 8
local SWAY_AMP, SWAY_FREQ = 9, 9 -- degrees of extra sideways kink while moving
local ZERO_ANGLE = Angle(0, 0, 0)

-- 1 = broken. The client's ply.organism is eased towards the server values every frame (cl_main.lua
-- LerpVariables), so it creeps up to 1 without ever being exactly 1 and the "== 1" check never fired:
-- read the live values (new_organism) and allow for rounding.
local function IsBroken(org, key)
	local v = org ~= nil and tonumber(org[key])
	return v ~= nil and v >= 0.99 and not org[key .. "amputated"]
end

local function Apply(ent, org)
	ent.BL_Cur = ent.BL_Cur or {}
	local moving = math.Clamp(ent:GetVelocity():Length() / 250, 0, 1)

	for key, bones in pairs(LIMBS) do
		local broken = IsBroken(org, key)
		local prev = ent.BL_Cur[key] or 0

		if broken or prev ~= 0 then
			local cur = Lerp(FrameTime() * LERP_SPEED, prev, broken and 1 or 0)
			if not broken and cur < 0.01 then cur = 0 end

			for i, part in ipairs(bones) do
				local id = ent:LookupBone(part.bone)
				if id and id >= 0 then
					if cur == 0 then
						ent:ManipulateBoneAngles(id, ZERO_ANGLE)
					else
						local ang = part.ang * cur
						if part.sway then
							-- the broken part swings on the fracture while walking / running
							local swing = math.sin(CurTime() * SWAY_FREQ + id) * SWAY_AMP * moving * cur
							ang = Angle(ang[1] + swing * (ang[1] >= 0 and 1 or -1), ang[2], ang[3])
						end
						ent:ManipulateBoneAngles(id, ang)
					end
				end
			end

			ent.BL_Cur[key] = cur
		end
	end
end

local function Reset(ply)
	if not IsValid(ply) or not ply.BL_Cur then return end
	for key, bones in pairs(LIMBS) do
		for _, part in ipairs(bones) do
			local id = ply:LookupBone(part.bone)
			if id and id >= 0 then ply:ManipulateBoneAngles(id, ZERO_ANGLE) end
		end
		ply.BL_Cur[key] = 0
	end
end

hook.Add("Think", "BrokenLimbs_Apply", function()
	for _, ply in ipairs(player.GetAll()) do
		local org = IsValid(ply) and (ply.new_organism or ply.organism)
		if org and ply:Alive() and not IsValid(ply.FakeRagdoll) then
			Apply(ply, org)
		end
	end
end)

hook.Add("PlayerSpawn", "BrokenLimbs_Reset", function(ply)
	Reset(ply)
end)

print("[brokenlimbs] client v2 loaded")
