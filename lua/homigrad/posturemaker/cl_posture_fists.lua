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

-- Only share complete skeletons. A model still streaming in can have
-- missing bones, so retry partial lookups on the next update.
local fingers, byModel = {}, {}
for _, side in ipairs({ "L", "R" }) do
	for _, f in ipairs(FINGERS) do
		fingers[#fingers + 1] = {
			name = "ValveBiped.Bip01_" .. side .. "_" .. f[1],
			curl = f[3] and THUMB_CURL[side] or FINGER_CURL,
			amount = f[2],
		}
	end
end

local function SetFist(rag, on)
	local model = rag:GetModel()
	local bones = byModel[model]
	if not bones then
		bones = {}
		local complete = true
		for i, finger in ipairs(fingers) do
			local bone = rag:LookupBone(finger.name)
			if bone and bone >= 0 then bones[i] = bone else complete = false end
		end
		if complete and model and model ~= "" then byModel[model] = bones end
	end
	for i, finger in ipairs(fingers) do
		if bones[i] then
			local ang = on > 0 and finger.curl * (finger.amount * on) or Angle(0, 0, 0)
			rag:ManipulateBoneAngles(bones[i], ang)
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
		-- a dead hand draws together a little while it sets (fake/sv_rigor.lua)
		local want = rag:GetNWInt("hgPostureClench", 0) == 1 and 1 or 0.42 * rag:GetNWFloat("hgRigorHand", 0)
		local is = clenched[rag] or 0
		if want == 1 or is == 1 and want > 0 then
			SetFist(rag, want)
			clenched[rag] = want
		elseif is ~= want then
			-- (nothing is sent to the bones once it is there)
			is = want == 0 and 0 or math.Approach(is, want, 0.01)
			SetFist(rag, is)
			clenched[rag] = is > 0 and is or nil
		end
	end
end)
