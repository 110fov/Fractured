-- Small burn marks where burn damage landed (server: sv_burnmarks.lua).
-- Marks are kept bone-local per player and painted on the player's current
-- body: standing model, fake ragdoll, then the corpse. A decal wipe on that
-- body (hg_burn_dw bump, see sv_burn.lua) paints them again.

local MARK_SETS = {
	"decals/hgburn/scorch1", "decals/hgburn/scorch2", "decals/hgburn/scorch3",
	"decals/hgburn/wound1", "decals/hgburn/wound2",
}
local mats = {}
local function Mat(i)
	local m = mats[i]
	if m == nil then
		m = Material(MARK_SETS[i])
		if not m or m:IsError() then m = false end
		mats[i] = m
	end
	return m or nil
end

local color_mark = Color(255, 255, 255, 230)

-- same order as sv_burnmarks.lua MARK_BONES (the slot number is the index)
local BONES = {
	"ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Spine1", "ValveBiped.Bip01_Pelvis",
	"ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Neck1",
	"ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_L_UpperArm",
	"ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_L_Forearm",
	"ValveBiped.Bip01_R_Hand", "ValveBiped.Bip01_L_Hand",
	"ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_L_Thigh",
	"ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_L_Calf",
	"ValveBiped.Bip01_R_Foot", "ValveBiped.Bip01_L_Foot",
}

-- [ply] = { marks = { {slot, lpos, size, mat}... }, body = ent, dw = n }
local store = setmetatable({}, { __mode = "k" })

local function BodyOf(ply)
	if ply:Alive() then
		local fake = ply:GetNWEntity("FakeRagdoll")
		if IsValid(fake) then return fake end
		return ply
	end
	local corpse = ply:GetNWEntity("RagdollDeath")
	if IsValid(corpse) then return corpse end
	return nil
end

local function Paint(body, m)
	local name = BONES[m[1]]
	if not name then return end
	local b = body:LookupBone(name)
	if not b then return end
	local bp, ba = body:GetBonePosition(b)
	if not bp then return end
	local pos = LocalToWorld(m[2], angle_zero, bp, ba)
	-- shoot the decal onto the skin from outside the limb
	local out = pos - bp
	if out:LengthSqr() < 1 then out = VectorRand() end
	out:Normalize()
	local tr = util.TraceLine({
		start = pos + out * 10,
		endpos = pos - out * 6,
		mask = MASK_SHOT,
		ignoreworld = true,
		filter = function(e) return e == body end,
	})
	if not tr.Hit or tr.Entity ~= body then return end
	local mat = Mat(m[4])
	if not mat then return end
	util.DecalEx(mat, body, tr.HitPos + tr.HitNormal, tr.HitNormal, color_mark, m[3], m[3])
end

local function PaintAll(st, body)
	for _, m in ipairs(st.marks) do Paint(body, m) end
	st.body = body
	st.dw = body:GetNW2Int("hg_burn_dw", 0)
end

net.Receive("hg_burnmark", function()
	local ply = net.ReadEntity()
	local slot = net.ReadUInt(5)
	local lpos = net.ReadVector()
	local step = net.ReadUInt(4)
	if not IsValid(ply) then return end
	if slot == 31 then
		-- respawned: the new life starts clean
		store[ply] = nil
		if hg.Burn and hg.Burn.ResetBody then hg.Burn.ResetBody(ply) end
		ply:RemoveAllDecals()
		return
	end

	local st = store[ply]
	if not st then st = { marks = {} } store[ply] = st end
	if #st.marks >= 12 then table.remove(st.marks, 1) end
	-- small marks: a third to a half the size of the heat system's decals;
	-- blistered (wound) marks are a little rarer than plain scorches
	local m = { slot, lpos, 0.35 + step / 15 * 0.3, math.random() < 0.7 and math.random(1, 3) or math.random(4, 5) }
	st.marks[#st.marks + 1] = m
	local body = BodyOf(ply)
	if IsValid(body) and not body:IsDormant() then
		if st.body == body then Paint(body, m) else PaintAll(st, body) end
	end
end)

-- follow the player to a new body, and repaint after a decal wipe
local nextCheck = 0
hook.Add("Think", "hg_burnmarks", function()
	local now = RealTime()
	if now < nextCheck then return end
	nextCheck = now + 0.5
	for ply, st in pairs(store) do
		if not IsValid(ply) then
			store[ply] = nil
		else
			local body = BodyOf(ply)
			if IsValid(body) then
				if body:IsDormant() then
					st.wasDormant = true -- its client-side decals can go with it
				elseif st.wasDormant or body ~= st.body or body:GetNW2Int("hg_burn_dw", 0) ~= st.dw then
					st.wasDormant = nil
					PaintAll(st, body)
				end
			end
		end
	end
end)
