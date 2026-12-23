--[[ Hands for fake models that use the Insurgency arm rig ("R Hand", "L Finger1", ...) without
	ValveBiped bones (TFA INS2 / ISMC viewmodels, and "Bip01 R Hand" Counter-Strike style ones).

	TPIK copies these hand and finger matrices straight onto the player's ValveBiped hands, but the
	Insurgency axes differ (palm and fingers are rolled ~180 degrees, thumbs only ~10), which twists the
	hands. The Z-City M9 (models/weapons/zcity/v_beretta.mdl) is the same rig with ValveBiped child bones
	added; the offsets below are exactly those children, so each Insurgency hand bone is turned into the
	ValveBiped bone TPIK expects before TPIK reads it.

	Usage, in the weapon:   function SWEP:ModelCreated(model) hg.FixIns2Hands(model) end
]]

hg = hg or {}

hg.Ins2ToValveBiped = {
	["R Hand"] = {Vector(-0.612, 0.049, 0.031), Angle(-1.02, -8.85, -179.32)},
	["R Finger0"] = {Vector(-0.123, -0.578, -0.049), Angle(0.47, 8.62, 9.74)},
	["R Finger01"] = {Vector(-0.159, -0.311, -0.068), Angle(-2.94, 4.18, 9.56)},
	["R Finger02"] = {Vector(-0.364, -0.099, -0.065), Angle(-13.24, 2.3, 12.2)},
	["R Finger1"] = {Vector(-0.06, -0.143, -0.015), Angle(-0.26, 10.98, 167.63)},
	["R Finger11"] = {Vector(0.121, 0.115, -0.008), Angle(1.85, -2.66, 167.71)},
	["R Finger12"] = {Vector(0.248, 0.003, -0.039), Angle(5.63, -1.27, 168.79)},
	["R Finger2"] = {Vector(-0.012, -0.173, -0.08), Angle(-2.33, 7.64, 179.7)},
	["R Finger21"] = {Vector(0.075, 0.002, -0.018), Angle(-1.58, 6.86, 178.84)},
	["R Finger22"] = {Vector(0.13, 0.098, 0.012), Angle(-1.22, -4.93, 178.71)},
	["R Finger3"] = {Vector(0.162, -0.212, -0.072), Angle(-3.45, 14.64, -178.32)},
	["R Finger31"] = {Vector(0.103, 0.105, 0.011), Angle(-3.76, 6.05, -179.22)},
	["R Finger32"] = {Vector(0.22, 0.18, 0.081), Angle(-3.84, 9.01, 179.87)},
	["R Finger4"] = {Vector(0.409, -0.001, 0.087), Angle(1.4, 27.55, 176.9)},
	["R Finger41"] = {Vector(0.529, 0.368, 0.058), Angle(1.88, 14.16, 177.16)},
	["R Finger42"] = {Vector(0.366, 0.457, 0.037), Angle(2.0, 3.67, 177.24)},

	["L Hand"] = {Vector(-0.612, 0.049, 0.102), Angle(1.01, -9.33, 179.78)},
	["L Finger0"] = {Vector(-0.184, -0.477, -0.012), Angle(-2.86, 5.28, -10.75)},
	["L Finger01"] = {Vector(-0.208, -0.293, 0.076), Angle(1.11, 2.85, -10.96)},
	["L Finger02"] = {Vector(-0.403, -0.084, 0.111), Angle(12.28, 2.39, -14.02)},
	["L Finger1"] = {Vector(-0.079, -0.152, 0.149), Angle(1.56, 10.92, -167.14)},
	["L Finger11"] = {Vector(0.099, 0.111, 0.107), Angle(-0.36, -3.24, -167.05)},
	["L Finger12"] = {Vector(0.223, -0.005, 0.113), Angle(-4.92, 0.92, -167.94)},
	["L Finger2"] = {Vector(-0.018, -0.19, 0.215), Angle(5.16, 8.22, -179.36)},
	["L Finger21"] = {Vector(0.062, 0.006, 0.077), Angle(4.2, 7.91, -177.42)},
	["L Finger22"] = {Vector(0.12, 0.125, -0.003), Angle(3.8, -4.24, -177.09)},
	["L Finger3"] = {Vector(0.161, -0.223, 0.208), Angle(5.05, 12.85, 176.55)},
	["L Finger31"] = {Vector(0.088, 0.052, 0.087), Angle(5.76, 4.62, 177.93)},
	["L Finger32"] = {Vector(0.19, 0.105, -0.021), Angle(6.11, 10.69, 179.67)},
	["L Finger4"] = {Vector(0.421, -0.019, 0.047), Angle(4.36, 30.91, -177.02)},
	["L Finger41"] = {Vector(0.522, 0.414, -0.042), Angle(4.02, 14.25, -176.59)},
	["L Finger42"] = {Vector(0.368, 0.505, -0.088), Angle(3.76, 5.55, -176.3)},
}

local function fixIns2Hands(ent, numbones)
	local bones = ent.ins2HandBones
	if not bones then
		bones = {}
		local map = hg.Ins2ToValveBiped
		for i = 0, numbones - 1 do
			-- Counter-Strike style viewmodels use the same rig with a "Bip01 " prefix ("Bip01 R Hand")
			local name = string.gsub(ent:GetBoneName(i) or "", "^Bip01 ", "")
			local fix = map[name]
			if fix then bones[#bones + 1] = {i, fix[1], fix[2]} end
		end
		ent.ins2HandBones = bones
	end

	-- each bone is corrected from its own animated matrix, so the order doesn't matter
	for i = 1, #bones do
		local b = bones[i]
		local mat = ent:GetBoneMatrix(b[1])
		if mat then
			mat:Translate(b[2])
			mat:Rotate(b[3])
			ent:SetBoneMatrix(b[1], mat)
		end
	end
end

function hg.FixIns2Hands(model)
	if not IsValid(model) or model.hg_ins2HandsFixed then return end
	model.hg_ins2HandsFixed = true
	model:AddCallback("BuildBonePositions", fixIns2Hands)
end

--[[ CS:GO style arm rig ("r_wrist", "r_index_low/mid/tip", ...). TPIK doesn't know these names, so they
	are added to its hand dictionaries here, and each bone is turned into the ValveBiped one.
	Measured against a ValveBiped playermodel (finger layout fit, error ~0.07): the hands and the index to
	pinky fingers are rolled ~90 degrees about their length. The thumbs don't follow that; each thumb bone is
	set to sit against the hand the way the Z-City M9's ValveBiped thumb does in its idle grip (an estimate
	from the curl plane was off by 120-170 degrees and twisted the thumbs). ]]
local csgoFingers = {thumb = "0", index = "1", middle = "2", ring = "3", pinky = "4"}
local csgoSegments = {low = "", mid = "1", tip = "2"}
local csgoHandAng = {R = Angle(4.16, 3.55, 80.99), L = Angle(3.37, -2.16, 93.84)}
local csgoThumbAng = {
	R = {low = Angle(14.93, 15.66, 157.62), mid = Angle(9.84, -3.5, -171.39), tip = Angle(21.52, -52.43, -178.91)},
	L = {low = Angle(2.59, -15.18, -7.1), mid = Angle(17.29, -10.11, -4.97), tip = Angle(17.25, 50.34, 2.97)},
}
local csgoFingerAng = Angle(0, 0, 90)

hg.CsgoToValveBiped = {}
for side, s in pairs({R = "r", L = "l"}) do
	hg.CsgoToValveBiped[s .. "_wrist"] = {"ValveBiped.Bip01_" .. side .. "_Hand", csgoHandAng[side]}
	for finger, f in pairs(csgoFingers) do
		for segment, seg in pairs(csgoSegments) do
			hg.CsgoToValveBiped[s .. "_" .. finger .. "_" .. segment] = {
				"ValveBiped.Bip01_" .. side .. "_Finger" .. f .. seg,
				finger == "thumb" and csgoThumbAng[side][segment] or csgoFingerAng,
			}
		end
	end
end

local function registerCsgoNames()
	if not (hg.TPIKBonesRHDict and hg.TPIKBonesLHDict) then return false end
	for name, fix in pairs(hg.CsgoToValveBiped) do
		local dict = string.find(fix[1], "_R_", 1, true) and hg.TPIKBonesRHDict or hg.TPIKBonesLHDict
		dict[name] = fix[1]
	end
	return true
end

local function fixCsgoHands(ent, numbones)
	local bones = ent.csgoHandBones
	if not bones then
		bones = {}
		for i = 0, numbones - 1 do
			local fix = hg.CsgoToValveBiped[ent:GetBoneName(i) or ""]
			if fix then bones[#bones + 1] = {i, fix[2]} end
		end
		ent.csgoHandBones = bones
	end

	for i = 1, #bones do
		local b = bones[i]
		local mat = ent:GetBoneMatrix(b[1])
		if mat then
			mat:Rotate(b[2])
			ent:SetBoneMatrix(b[1], mat)
		end
	end
end

function hg.FixCsgoHands(model)
	if not IsValid(model) or model.hg_csgoHandsFixed then return end
	-- cl_tpik.lua creates the dictionaries; it loads after this file, so register when a model needs it
	if not hg.CsgoNamesRegistered then hg.CsgoNamesRegistered = registerCsgoNames() end
	model.hg_csgoHandsFixed = true
	model:AddCallback("BuildBonePositions", fixCsgoHands)
end
