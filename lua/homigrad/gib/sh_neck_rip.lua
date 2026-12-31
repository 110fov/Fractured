-- The pose of somebody who pulls with the whole body (the chain, weapon_hg_chain.lua). Heads, arms
-- and legs do not come off by hand any more.

local B = "ValveBiped.Bip01_"

if SERVER then return end

---------------------------------------------------------------------------
-- the one who pulls: feet planted wide, hips back and down, the whole back and the head thrown
-- into it, arms straight, all of it shaking with the effort
---------------------------------------------------------------------------
local ZERO = Vector(0, 0, 0)
local cvThird

function hg.NeckPullPose(ent, ply)
	if ent ~= ply then return end
	local want = ply:GetNWBool("hgNeckPull", false) and 1 or 0
	local k = ply.hgNeckK or 0
	if want == 0 and k <= 0 then return end
	local now = RealTime()
	if ply.hgNeckAt ~= now then
		k = math.Approach(k, want, math.min(now - (ply.hgNeckAt or now), 0.05) * 3.2)
		ply.hgNeckAt, ply.hgNeckK = now, k
	end
	k = k * k * (3 - 2 * k)
	local T = hg.PoseTools
	if k <= 0 or not T or not hg.ReachLimb then return end
	cvThird = cvThird or GetConVar("hg_thirdperson")
	if ply == LocalPlayer() and not (cvThird and cvThird:GetBool()) then return end
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	local t = CurTime() + ply:EntIndex() * 3.1
	local heave = math.sin(t * 3.4) * 0.5 + 0.5       -- pull, breathe, pull
	local shake = math.sin(t * 41) * 0.5 + math.sin(t * 57) * 0.5
	local feet, hands = {}, {}
	for _, n in ipairs({ "L", "R" }) do
		feet[n], hands[n] = T.PosOf(ent, B .. n .. "_Foot"), T.PosOf(ent, B .. n .. "_Hand")
	end
	local hip = T.PosOf(ent, B .. "Pelvis")
	if hip and feet.L and feet.R then
		T.TurnBone(ent, B .. "Pelvis", hip, r, (5 + 4 * heave) * k, 0, (f * -(5 + 3 * heave) - Vector(0, 0, 5.5 + 1.5 * heave)) * k, nil, f, shake * 0.5 * k)
		for _, n in ipairs({ "L", "R" }) do
			local s = n == "R" and 1 or -1
			hg.ReachLimb(ent, B .. n .. "_Thigh", B .. n .. "_Calf", B .. n .. "_Foot", feet[n] + (r * (s * 3.5) + f * (n == "L" and 7 or -5)) * k, f + r * (s * 0.35), 0.998)
		end
	end
	for i, b in ipairs({ "Spine", "Spine2", "Neck1" }) do
		local at = T.PosOf(ent, B .. b)
		if at then T.TurnBone(ent, B .. b, at, r, ((i == 3 and 9 or 6) + 5 * heave + shake * 0.7) * k, 0, ZERO, false, f, shake * k) end
	end
	-- the hands stay on it
	for _, n in ipairs({ "L", "R" }) do
		if hands[n] then
			local s = n == "R" and 1 or -1
			hg.ReachLimb(ent, B .. n .. "_UpperArm", B .. n .. "_Forearm", B .. n .. "_Hand", hands[n] + VectorRand(-0.12, 0.12) * k, r * (0.6 * s) - f * 0.4 - Vector(0, 0, 0.6))
		end
	end
end