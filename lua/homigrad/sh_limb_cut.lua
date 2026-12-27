-- Hands and feet that come off on their own. A lost hand counts as a lost arm for everything a
-- body can still do (org.larmamputated), org.larmcut says that it was only the hand: the forearm
-- is still there. The same for a foot and its leg.
-- hg.organism.AmputateLimb(org, "lhand" | "rhand" | "lfoot" | "rfoot") takes one off.

hg.LimbOfEnd = { lhand = "larm", rhand = "rarm", lfoot = "lleg", rfoot = "rleg" }
hg.EndOfLimb = { larm = "lhand", rarm = "rhand", lleg = "lfoot", rleg = "rfoot" }
hg.LimbRootBone = {
	larm = "ValveBiped.Bip01_L_Forearm", rarm = "ValveBiped.Bip01_R_Forearm",
	lleg = "ValveBiped.Bip01_L_Calf", rleg = "ValveBiped.Bip01_R_Calf",
}
hg.LimbEndBone = {
	larm = "ValveBiped.Bip01_L_Hand", rarm = "ValveBiped.Bip01_R_Hand",
	lleg = "ValveBiped.Bip01_L_Foot", rleg = "ValveBiped.Bip01_R_Foot",
}

local ROOT, END = {}, {}
for limb, bone in pairs(hg.LimbRootBone) do ROOT[bone] = limb end
for limb, bone in pairs(hg.LimbEndBone) do END[bone] = limb end
hg.EndBoneLimb = END

-- is this bone on a part that is not there any more
function hg.BoneLost(org, bone)
	if not org or not bone then return false end
	local limb = ROOT[bone]
	if limb then return org[limb .. "amputated"] and not org[limb .. "cut"] or false end
	limb = END[bone]
	return limb and org[limb .. "amputated"] or false
end

-- What a stump looks like goes round as one number: 1-3 the kind (cut clean, torn, blown apart),
-- + 10 x how it is turned (0-11), + 200 when only the hand or the foot is gone.
function hg.StumpCode(ent, ply, limb)
	local n = ent:GetNWInt("HG_Stump_" .. limb, 0)
	if n == 0 and IsValid(ply) and ply ~= ent then n = ply:GetNWInt("HG_Stump_" .. limb, 0) end
	return n
end

-- only the hand or the foot
function hg.LimbCut(ent, ply, limb)
	return hg.StumpCode(ent, ply, limb) >= 200
end