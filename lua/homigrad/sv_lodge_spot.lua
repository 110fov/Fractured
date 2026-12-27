-- Where something that flies or is swung into a person really goes in.
-- Somebody on their feet is one big box to everything that moves by itself, so what hit them was
-- left on the wall of that box, a hand's width in front of them, and hung in the air there.
-- hg.LodgeSpot(body, where it met them, which way it went) gives the place on the body and its bone.
hg = hg or {}

local B = "ValveBiped.Bip01_"
-- from, to, half as thick as it is
local PARTS = {
	{ "Head1", nil, 4.2 }, { "Neck1", "Head1", 3 }, { "Spine2", "Neck1", 6 }, { "Spine1", "Spine2", 6.4 }, { "Spine", "Spine1", 6.2 }, { "Pelvis", "Spine", 6.2 },
	{ "R_UpperArm", "R_Forearm", 2.6 }, { "R_Forearm", "R_Hand", 2.1 }, { "L_UpperArm", "L_Forearm", 2.6 }, { "L_Forearm", "L_Hand", 2.1 },
	{ "R_Thigh", "R_Calf", 3.8 }, { "R_Calf", "R_Foot", 2.8 }, { "L_Thigh", "L_Calf", 3.8 }, { "L_Calf", "L_Foot", 2.8 },
}

-- the nearest two points of the flight and the limb
local function Near(p, d, a, b)
	local ab = b - a
	local len = ab:LengthSqr()
	if len < 0.01 then return math.max((a - p):Dot(d), 0), a end
	local r = p - a
	local e, f, c = ab:Dot(d), ab:Dot(r), d:Dot(r)
	local den = len - e * e
	local t = den > 0.01 and math.Clamp((f - e * c) / den, 0, 1) or 0
	local on = a + ab * t
	return math.max((on - p):Dot(d), 0), on
end

function hg.LodgeSpot(body, at, dir)
	if not IsValid(body) or not isvector(at) or not isvector(dir) or dir:LengthSqr() < 0.01 then return at end
	dir = dir:GetNormalized()
	local from = at - dir * 14
	local best, bestBone, bestScore
	for _, l in ipairs(PARTS) do
		local b1 = body:LookupBone(B .. l[1])
		local m1 = b1 and body:GetBoneMatrix(b1)
		if m1 then
			local a, b = m1:GetTranslation(), nil
			local b2 = l[2] and body:LookupBone(B .. l[2])
			local m2 = b2 and body:GetBoneMatrix(b2)
			b = m2 and m2:GetTranslation() or a + m1:GetAngles():Forward() * 5
			local along, on = Near(from, dir, a, b)
			if along < 70 then
				local p = from + dir * along
				local off = p:Distance(on)
				-- how far beside it the flight goes by; of those it meets, the first one
				local score = math.max(off - l[3], 0) * 10 + along * 0.2 + off * 0.1
				if not bestScore or score < bestScore then
					bestScore, bestBone = score, b1
					local r = math.min(off, l[3] * 0.8)
					local side = off > 0.01 and (p - on) / off or vector_origin
					best = on + side * r - dir * math.sqrt(math.max(l[3] * l[3] - r * r, 0)) * 0.85
				end
			end
		end
	end
	return best or at, bestBone
end