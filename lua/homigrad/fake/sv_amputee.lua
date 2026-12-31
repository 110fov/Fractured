-- Losing an arm or a leg. Nobody staggers on through that: the hand flies to the
-- stump, a step or two at most, and they go down on the side that is still whole
-- (or, with a leg gone, over the side that has nothing left to stand on).
-- The feet and the fall are the stumble's (autorun/server/hg_stumble.lua, kind
-- "stump"), what happens on the floor is sv_floor_pain.lua.
--
-- hg_amputate_test <larm|rarm|lleg|rleg|lhand|rhand|lfoot|rfoot|lshoulder|rshoulder|lthigh|rthigh>    whoever you look at, or you. admins

hg = hg or {}
hg.Amputee = hg.Amputee or {}
local AM = hg.Amputee

local rand = math.Rand
local STUMP = { larm = "upL", rarm = "upR", lleg = "thL", rleg = "thR" }
-- only the hand or the foot
local STUMP_CUT = { larm = "foL", rarm = "foR", lleg = "caL", rleg = "caR" }
local BELOW_CUT = { larm = { "haL" }, rarm = { "haR" }, lleg = { "ftL" }, rleg = { "ftR" } }
local BELOW = { larm = { "foL", "haL" }, rarm = { "foR", "haR" }, lleg = { "caL", "ftL" }, rleg = { "caR", "ftR" } }

local function Owner(org)
	local own = org.owner
	if IsValid(own) and not own:IsPlayer() then own = hg.RagdollOwner and hg.RagdollOwner(own) end
	return IsValid(own) and own:IsPlayer() and own or nil
end

-- the stumble asks this when somebody has just gone down
function AM.Fall(ply, rag)
	local org = ply.organism
	local limb = org and org.hgLastStump
	if not limb or org.hgStumpFell == limb or CurTime() - (org.hgStumpAt and org.hgStumpAt[limb] or 0) > 1.5 then return false end
	org.hgStumpFell = limb
	local arm = limb == "larm" or limb == "rarm"
	local s = string.sub(limb, 1, 1) == "l" and 1 or -1
	local hit = ply.hgStumbleHit
	-- the blow took the arm along: they are turned by it and pushed away from it
	local dir = hit and CurTime() - hit.time < 1 and hit.dir or ply:GetRight() * s
	return hg.RagdollStumble(ply, rag, nil, nil, true, arm and rand(0.55, 1.15) or rand(0.12, 0.45), {
		amputee = limb, noRecover = true, skill = arm and 0.55 or 0.35,
		hit = { part = arm and (s == 1 and "armL" or "armR") or "body", kind = "stump", dir = dir, damage = 45, speed = arm and 70 or 45 },
	})
end

hook.Add("OnAmputateLimb", "hg_amputee", function(org, _, limb, cut, high)
	if not STUMP[limb] then return end
	local ply = Owner(org)
	if not ply or not ply:Alive() then return end
	org.hgStumpAt = org.hgStumpAt or {}
	org.hgStumpAt[limb], org.hgLastStump, org.hgStumpFell = CurTime(), limb, nil

	local list = ply.hgHoldWounds
	if list then -- nothing to hold on a limb that lies over there
		for i = #list, 1, -1 do
			if table.HasValue(cut and BELOW_CUT[limb] or BELOW[limb], list[i].key) then table.remove(list, i) end
		end
	end
	if hg.WoundHold then hg.WoundHold.Note(ply, cut and STUMP_CUT[limb] or STUMP[limb], cut and Vector((limb == "larm" or limb == "rarm") and 10 or 15, 0, 0) or Vector(high and 7 or 16, -1, 0), 1.6, { stump = true, secs = 900 }) end

	timer.Simple(0, function()
		if not IsValid(ply) or not ply:Alive() or ply.organism ~= org or org.otrub then return end
		if not IsValid(ply.FakeRagdoll) then
			if not ply:InVehicle() then hg.Fake(ply, nil, nil, true) end
		elseif hg.StumbleLoseLimb then
			hg.StumbleLoseLimb(ply, limb) -- was stumbling already
		end
	end)
end)

hook.Add("Org Clear", "hg_amputee", function(org)
	org.hgStumpAt, org.hgLastStump, org.hgStumpFell = nil, nil, nil
end)

concommand.Add("hg_amputate_test", function(ply, _, args)
	if not IsValid(ply) or not ply:IsAdmin() then return end
	local limb = string.lower(args[1] or "larm")
	if not STUMP[limb] and not hg.LimbOfEnd[limb] and not hg.LimbOfHigh[limb] then return end
	local who = ply:GetEyeTrace().Entity
	if IsValid(who) and who:IsRagdoll() and hg.RagdollOwner then who = hg.RagdollOwner(who) end
	if not IsValid(who) or not who:IsPlayer() then who = ply end
	if who:Alive() and who.organism then hg.organism.AmputateLimb(who.organism, limb, args[2]) end
end)
