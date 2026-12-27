-- Clenched fists for posture 2. Fingers are not physics bones, so the pose is
-- applied on the client. The server marks the ragdoll with hgPostureClench.
if not CLIENT then return end

local FINGERS = {
	{ "Finger0", 0.5, true }, { "Finger01", 0.6, true }, { "Finger02", 0.5, true },
	{ "Finger1", 1.0 }, { "Finger11", 1.1 }, { "Finger12", 0.55 },
	{ "Finger2", 1.0 }, { "Finger21", 1.1 }, { "Finger22", 0.55 },
	{ "Finger3", 0.95 }, { "Finger31", 1.05 }, { "Finger32", 0.55 },
	{ "Finger4", 0.9 }, { "Finger41", 1.0 }, { "Finger42", 0.5 },
}

local FINGER_CURL = Angle(0, -72, 0)
local THUMB_CURL = { R = Angle(0, 0, 80), L = Angle(0, 0, -80) }
local clenched = {}

local function SetFist(rag, on)
	for _, side in ipairs({ "L", "R" }) do
		for _, f in ipairs(FINGERS) do
			local bone = rag:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. f[1])
			if bone and bone >= 0 then
				local ang = Angle(0, 0, 0)
				if on then
					local curl = f[3] and THUMB_CURL[side] or FINGER_CURL
					ang = curl * f[2]
				end
				rag:ManipulateBoneAngles(bone, ang)
			end
		end
	end
end

hook.Add("Think", "hg_posture_fists", function()
	local now = CurTime()
	if (hg._hgFistNext or 0) > now then return end
	hg._hgFistNext = now + 0.1

	for rag in pairs(clenched) do
		if not IsValid(rag) then clenched[rag] = nil end
	end

	for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
		if rag:GetNWInt("hgPostureClench", 0) == 1 then
			SetFist(rag, true)
			clenched[rag] = true
		elseif clenched[rag] then
			SetFist(rag, false)
			clenched[rag] = nil
		end
	end
end)
