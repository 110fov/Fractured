-- High-speed falls ragdoll the player and add a short frantic flail.
-- Noclip/vehicles/spectators are excluded: this is for actual falling bodies,
-- not for sandbox movement.

local FALL_SPEED = 650
local FALL_MIN_AIR_TIME = 0.35
local FLAIL_TIME = 0.85
local flails = {}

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

		local ok = pcall(hg.Fake, ply)
		if not ok then continue end

		local rag = ply.FakeRagdoll
		if IsValid(rag) then
			flails[rag] = CurTime() + FLAIL_TIME
			rag.hgHighFall = true
		end
	end
end)

timer.Create("HG_HighFallFlail", 0.12, 0, function()
	local now = CurTime()

	for rag, untilTime in pairs(flails) do
		if not IsValid(rag) or now > untilTime then
			flails[rag] = nil
			if IsValid(rag) then rag.hgHighFall = nil end
			continue
		end

		-- Arms and legs only; the torso fall is already believable. Small
		-- random impulses read as the body trying to catch itself.
		for _, physIndex in ipairs({ 5, 7, 13, 14 }) do
			local phys = rag:GetPhysicsObjectNum(physIndex)
			if IsValid(phys) then
				phys:Wake()
				phys:ApplyForceCenter(VectorRand(-45, 45) + Vector(0, 0, math.Rand(10, 35)))
				phys:AddAngleVelocity(VectorRand(-80, 80))
			end
		end
	end
end)
