-- High-speed falls ragdoll the player and add a short frantic flail.
-- Noclip/vehicles/spectators are excluded: this is for actual falling bodies,
-- not for sandbox movement.

local FALL_SPEED = 450
local FALL_MIN_AIR_TIME = 0.25
local FLAIL_TIME = 1.15
local flails = {}

local FLAIL_BONES = {
	"ValveBiped.Bip01_R_UpperArm",
	"ValveBiped.Bip01_L_UpperArm",
	"ValveBiped.Bip01_R_Thigh",
	"ValveBiped.Bip01_L_Thigh",
	"ValveBiped.Bip01_R_Forearm",
	"ValveBiped.Bip01_L_Forearm",
}

local function getMoveType(ply)
	if ply.GetMoveType then return ply:GetMoveType() end
end

local function getFlailPhys(rag)
	if rag.hgFlailPhys then return rag.hgFlailPhys end

	local list = {}
	for _, boneName in ipairs(FLAIL_BONES) do
		local bone = rag:LookupBone(boneName)
		if not bone or bone < 0 then continue end
		local physNum = rag:TranslateBoneToPhysBone(bone)
		if not physNum or physNum < 0 then continue end
		local phys = rag:GetPhysicsObjectNum(physNum)
		if IsValid(phys) then list[#list + 1] = phys end
	end
	rag.hgFlailPhys = list
	return list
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
	-- Fractured: homigrad/fake/sv_frantic_fall.lua does the falling flail now
	local frantic = hg and hg.FranticFall
	if frantic and frantic:GetBool() then
		for rag in pairs(flails) do
			if IsValid(rag) then rag.hgHighFall = nil end
		end
		flails = {}
		return
	end

	for rag, untilTime in pairs(flails) do
		if not IsValid(rag) or now > untilTime then
			flails[rag] = nil
			if IsValid(rag) then rag.hgHighFall = nil end
			continue
		end

		-- Arms and legs only; the torso fall is already believable. Strong
		-- enough random impulses read as the body trying to catch itself.
		for _, phys in ipairs(getFlailPhys(rag)) do
			if IsValid(phys) then
				phys:Wake()
				phys:ApplyForceCenter(VectorRand(-140, 140) + Vector(0, 0, math.Rand(40, 110)))
				phys:AddAngleVelocity(VectorRand(-260, 260))
			end
		end
	end
end)
