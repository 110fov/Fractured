-- Hands and feet that come off on their own. A lost hand counts as a lost arm for everything a
-- body can still do (org.larmamputated), org.larmcut says that it was only the hand: the forearm
-- is still there. The same for a foot and its leg.
-- hg.organism.AmputateLimb(org, "lhand" | "rhand" | "lfoot" | "rfoot") takes one off.
-- "lshoulder" | "rshoulder" | "lthigh" | "rthigh": all of it, up to where the arm or the thigh begins
-- (org.larmhigh). What is left of the bone is drawn short, with the same measured stump at its end.

hg.LimbOfEnd = { lhand = "larm", rhand = "rarm", lfoot = "lleg", rfoot = "rleg" }
hg.LimbOfHigh = { lshoulder = "larm", rshoulder = "rarm", lthigh = "lleg", rthigh = "rleg" }
hg.HighOfLimb = { larm = "lshoulder", rarm = "rshoulder", lleg = "lthigh", rleg = "rthigh" }
-- how much of the upper arm or the thigh is still there then
hg.HighKeep = { larm = 0.4, rarm = 0.4, lleg = 0.46, rleg = 0.46 }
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
-- + 10 x how it is turned (0-11), + 200 when only the hand or the foot is gone, + 400 when it is
-- gone from the shoulder or the thigh on.
function hg.StumpCode(ent, ply, limb)
	local n = ent:GetNWInt("HG_Stump_" .. limb, 0)
	if n == 0 and IsValid(ply) and ply ~= ent then n = ply:GetNWInt("HG_Stump_" .. limb, 0) end
	return n
end

-- only the hand or the foot
function hg.LimbCut(ent, ply, limb)
	local code = hg.StumpCode(ent, ply, limb)
	return code >= 200 and code < 400
end
function hg.LimbHigh(ent, ply, limb)
	return hg.StumpCode(ent, ply, limb) >= 400
end