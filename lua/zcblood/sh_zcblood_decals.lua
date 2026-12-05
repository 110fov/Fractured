ZCBlood = ZCBlood or {}

local dropShapes = {1, 2, 3, 4, 6, 7, 8, 9, 10, 11}
local arterialShapes = {1, 2, 3, 4, 6, 7, 8, 9, 10, 11, 12, 13}

ZCBlood.DecalMap = {}

for tier = 1, 5 do
	local normal, arterial = {}, {}
	for _, shape in ipairs(dropShapes) do normal[#normal + 1] = "zcblood/drops/drop" .. shape .. "_" .. tier end
	for _, shape in ipairs(arterialShapes) do arterial[#arterial + 1] = "zcblood/drops/adrop" .. shape .. "_" .. tier end

	game.AddDecal("ZCBlood.Normal" .. tier, normal)
	game.AddDecal("ZCBlood.Arterial" .. tier, arterial)
	ZCBlood.DecalMap["Normal.Blood2" .. tier] = "ZCBlood.Normal" .. tier
	ZCBlood.DecalMap["Arterial.Blood2" .. tier] = "ZCBlood.Arterial" .. tier
end

-- Replace every old/stock blood decal path with the new ZCBlood groups.
-- Blood1 was the old big-splatter group, so it maps to the biggest tier.
ZCBlood.DecalMap["Normal.Blood1"] = "ZCBlood.Normal5"
ZCBlood.DecalMap["Arterial.Blood1"] = "ZCBlood.Arterial5"
ZCBlood.DecalMap["Normal.Blood"] = "ZCBlood.Normal5"
ZCBlood.DecalMap["Arterial.Blood"] = "ZCBlood.Arterial5"
ZCBlood.DecalMap["Blood"] = "ZCBlood.Normal3"
ZCBlood.DecalMap["Impact.Flesh"] = "ZCBlood.Normal2"
-- ZBase NPCs use their own red-blood group; alien groups stay their colour.
ZCBlood.DecalMap["ZBaseBloodRed"] = "ZCBlood.Normal3"

game.AddDecal("ZCBlood.PrintLeft", "zcblood/footprints/left")
game.AddDecal("ZCBlood.PrintRight", "zcblood/footprints/right")

-- util.Decal calls from the server (gibs, head gibs, map removal) also need the
-- mapping; the client wrapper in cl_zcblood.lua only covers client calls.
if SERVER and util and util.Decal and not util.ZCBloodServerMapped then
	util.ZCBloodServerMapped = true
	local engineDecal = util.Decal
	function util.Decal(name, startPos, endPos, filter)
		return engineDecal(ZCBlood.DecalMap[name] or name, startPos, endPos, filter)
	end
end
