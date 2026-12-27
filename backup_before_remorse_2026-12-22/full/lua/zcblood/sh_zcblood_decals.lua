ZCBlood = ZCBlood or {}

local dropShapes = {1, 2, 3, 4, 6, 7, 8, 9, 10, 11}
local arterialShapes = {1, 2, 3, 4, 6, 7, 8, 9, 10, 11, 12, 13}

-- Head-gib impacts and the small bleed after a chunk lands must read as round
-- droplets. Several Wiley shapes (4, 7, 9, 11) are long splashes/streaks and
-- looked like red wires lying around the corpse.
local gibDropShapes = {1, 2, 3, 6, 8, 10}

ZCBlood.DecalMap = {}

for tier = 1, 5 do
	local normal, arterial, gibDrops = {}, {}, {}
	for _, shape in ipairs(dropShapes) do normal[#normal + 1] = "zcblood/drops/drop" .. shape .. "_" .. tier end
	for _, shape in ipairs(arterialShapes) do arterial[#arterial + 1] = "zcblood/drops/adrop" .. shape .. "_" .. tier end
	for _, shape in ipairs(gibDropShapes) do gibDrops[#gibDrops + 1] = "zcblood/drops/drop" .. shape .. "_" .. tier end

	game.AddDecal("ZCBlood.Normal" .. tier, normal)
	game.AddDecal("ZCBlood.Arterial" .. tier, arterial)
	game.AddDecal("ZCBlood.GibDrop" .. tier, gibDrops)
	-- Small droplet hits (the usual head-gib spray) use round drops. Only the
	-- biggest stack tiers keep the full splash set, where a long shape reads as
	-- a proper splatter rather than a stray wire.
	ZCBlood.DecalMap["Normal.Blood2" .. tier] = (tier <= 3 and "ZCBlood.GibDrop" .. tier)
		or ("ZCBlood.Normal" .. tier)
	-- Arterial floor decals use Wiley's arterial atlas as well. The old
	-- Arterial.Blood1 group is the bright ZCity splat set, which made arterial
	-- trails stand out from the rest of the blood.
	ZCBlood.DecalMap["Arterial.Blood2" .. tier] = "ZCBlood.Arterial" .. tier
end

-- Replace the old/stock blood decal paths with the new ZCBlood groups. Normal
-- Blood1 was the old big-splatter group, so it maps to the biggest tier; the
-- same applies to the old arterial splat group.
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

-- Drop decal sizes: gibs, head gibs and map removal use these groups directly.
if CLIENT then
	local dropFit = {0.1289, 0.1875, 0.1836, 0.2305, nil, 0.1289, 0.3203, 0.1406, 0.1211, 0.1016, 0.1875}
	local dropTierScale = 0.07
	local function scaleDrops()
		for tier = 1, 5 do
			for shape, fit in pairs(dropFit) do
				local mat = Material("zcblood/drops/drop" .. shape .. "_" .. tier)
				if mat then mat:SetFloat("$decalscale", tier * dropTierScale * fit) end
			end
		end
	end
	scaleDrops()
	hook.Add("InitPostEntity", "zcblood_dropscale", scaleDrops)
	if not ZCBlood.IsInPool then
		function ZCBlood.IsInPool() return false end
	end
end

-- util.Decal calls from the server (gibs, head gibs, map removal) also need the
-- mapping; the client wrapper in cl_zcblood.lua only covers client calls.
if SERVER and util and util.Decal and not util.ZCBloodServerMapped then
	util.ZCBloodServerMapped = true
	local engineDecal = util.Decal
	function util.Decal(name, startPos, endPos, filter)
		return engineDecal(ZCBlood.DecalMap[name] or name, startPos, endPos, filter)
	end
end
