-- Fractured: draws the "headpour" wound that sv_headpour.lua puts on the body
-- of someone shot dead in the head. Blood wells out of the bullet hole and runs
-- down - no jet, no spray - heavy at first, then thinning to a drip until it is
-- dry. Uses the normal blood drops, so it joins into streams, runs over the
-- body and stains the floor like any other bleeding.

local KIND = "headpour"
local HEAD = "ValveBiped.Bip01_Head1"
local FULL, DRY = 9, 60 -- seconds at full flow / until it has run dry
local MAX_DIST = 1500 * 1500

hook.Add("Player-Ragdoll think", "hg_headpour", function(_, ent, time)
	if (ent.hgPourNext or 0) > time or not ent:IsRagdoll() then return end

	local wound
	for _, w in ipairs(ent:GetNetVar("arterialwounds") or {}) do
		if w[7] == KIND then wound = w break end
	end
	local age = wound and time - (wound[8] or 0)
	if not wound or age > DRY then
		ent.hgPourNext = time + 0.25 -- nothing to draw, look again shortly
		return
	end

	local fountains = GetNetVar("fountains")
	local bone = ent:LookupBone(HEAD)
	if not bone or ent:IsDormant() or not ent.shouldTransmit
		or (fountains and fountains[ent]) -- the head is gone, the stump bleeds instead
		or EyePos():DistToSqr(ent:GetPos()) > MAX_DIST then
		ent.hgPourNext = time + 0.25
		return
	end
	local mat = ent:GetBoneMatrix(bone)
	if not mat then return end

	local flow = age < FULL and 1 or (1 - (age - FULL) / (DRY - FULL)) ^ 2
	-- one drop every 1/30 s while it pours, about one a second at the end
	ent.hgPourNext = time + 1 / Lerp(flow, 1, 30)

	local ang = mat:GetAngles()
	local pos = LocalToWorld(wound[2], angle_zero, mat:GetTranslation(), ang)
	local out = LocalToWorld(wound[6], angle_zero, vector_origin, ang)

	if bit.band(util.PointContents(pos), CONTENTS_WATER) == CONTENTS_WATER then
		ent.hgPourNext = time + 1.5
		hg.addBloodPart2(pos, VectorRand(-5, 5), nil, nil, nil, nil, true)
		return
	end

	-- wells up and sags a little, slowly; barely any push of its own
	local well = 0.8 + 0.2 * math.sin(time * 2.4)
	local size = (0.9 + 1.2 * flow) * well
	hg.addBloodPart(pos + out * 0.5,
		out * (3 + 5 * flow * well) + Vector(math.Rand(-1, 1), math.Rand(-1, 1), -6) + ent:GetVelocity() * 0.6,
		nil, size, size, true, nil, ent)
end)