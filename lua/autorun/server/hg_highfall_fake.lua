-- High-speed falls ragdoll the player. The flailing and covering up while falling
-- are done by homigrad/fake/sv_control.lua.
-- Noclip/vehicles/spectators are excluded: this is for actual falling bodies,
-- not for sandbox movement.

local FALL_SPEED = 450
local FALL_MIN_AIR_TIME = 0.25

local function getMoveType(ply)
	if ply.GetMoveType then return ply:GetMoveType() end
end

timer.Create("HG_HighFallFakeCheck", 0.1, 0, function()
	if not hg or not hg.Fake then return end

	for _, ply in ipairs(player.GetAll()) do
		if not IsValid(ply) or not ply:Alive() then continue end
		if ply:InVehicle() or IsValid(ply.FakeRagdoll) then continue end
		if getMoveType(ply) == MOVETYPE_NOCLIP then continue end
		if ply:WaterLevel() >= 2 then
			ply.hgHighFallAirStart = nil
			continue
		end
		if ply:IsOnGround() then
			ply.hgHighFallAirStart = nil
			continue
		end

		local org = ply.organism
		if org and (org.otrub or org.incapacitated or org.canmove == false) then continue end

		local vel = ply:GetVelocity()
		if vel.z > -FALL_SPEED then
			ply.hgHighFallAirStart = nil
			continue
		end

		ply.hgHighFallAirStart = ply.hgHighFallAirStart or CurTime()
		if CurTime() - ply.hgHighFallAirStart < FALL_MIN_AIR_TIME then continue end
		if (ply.hgHighFallCooldown or 0) > CurTime() then continue end

		ply.hgHighFallCooldown = CurTime() + 4
		ply.hgHighFallAirStart = nil

		pcall(hg.Fake, ply)
	end
end)
