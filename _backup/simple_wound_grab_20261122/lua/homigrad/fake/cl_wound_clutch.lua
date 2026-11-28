--[[ Wound clutching, client side (server: sv_wound_clutch.lua)
	The server eases a per-hand clench progress (0..1.2) for the hand that
	holds the worst wound and syncs it as the HG_WoundClutchFingers
	netwearable on the fake ragdoll. The server's own finger manipulations
	never reach a client's render (each client simulates the ragdoll and
	poses its bones itself), so the same clench is applied here: the digits
	fold into the palm and the thumb tucks across (the grip pose from the
	TPIK fists, ClenchHandC in sh_arm_artery.lua), sitting on top of
	whatever the ragdoll physics, TPIK or the fake fists already did to the
	hand. ]]

local FINGER_BONES = {
	{ "Finger0", 0.5, true }, { "Finger01", 0.6, true }, { "Finger02", 0.5, true },
	{ "Finger1", 1.0 }, { "Finger11", 1.1 }, { "Finger12", 0.55 },
	{ "Finger2", 1.0 }, { "Finger21", 1.1 }, { "Finger22", 0.55 },
	{ "Finger3", 0.95 }, { "Finger31", 1.05 }, { "Finger32", 0.55 },
	{ "Finger4", 0.9 }, { "Finger41", 1.0 }, { "Finger42", 0.5 },
}
local FINGER_CURL = Angle(0, -72, 0)  -- digits fold into the palm
local THUMB_CURL = Angle(-38, 35, 0)  -- thumb tucks across the fingers
local THUMB_SCALE = 0.62
local ZERO_ANGLE = Angle(0, 0, 0)

local function ApplyClench(rag, side, amount)
	amount = math.Clamp(amount, 0, 1.2)
	for _, f in ipairs(FINGER_BONES) do
		local id = rag:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. f[1])
		if id then
			if amount > 0.01 then
				local curl = f[3] and THUMB_CURL or FINGER_CURL
				local scale = f[3] and THUMB_SCALE or f[2]
				rag:ManipulateBoneAngles(id, curl * (amount * scale))
			else
				rag:ManipulateBoneAngles(id, ZERO_ANGLE)
			end
		end
	end
end

hook.Add("Think", "HG_WoundClutchFingers", function()
	for _, ply in ipairs(player.GetAll()) do
		local rag = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply:GetNWEntity("FakeRagdoll")
		if not IsValid(rag) then continue end

		local v = rag:GetNWVector("HG_WoundClutchFingers", vector_origin)
		local last = rag.hgWCFingers
		if v[1] > 0.005 or v[2] > 0.005 then
			-- apply while the clench moves; a settled grip is re-applied
			-- only when the synced value changes
			if last == nil or v ~= last then
				ApplyClench(rag, "L", v[1])
				ApplyClench(rag, "R", v[2])
				rag.hgWCFingers = v
			end
		elseif last ~= nil then
			-- the grip was released: open the hand once so no curl lingers
			ApplyClench(rag, "L", 0)
			ApplyClench(rag, "R", 0)
			rag.hgWCFingers = nil
		end
	end
end)
