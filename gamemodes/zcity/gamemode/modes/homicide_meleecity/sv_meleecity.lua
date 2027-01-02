
local MODE = MODE

-- Sub-homicide mode: karma is never deducted here (same rule as fear).
MODE.GuiltDisabled = true

-- Melee-only loot pool: every registered weapon in the "Weapons - Melee"
-- category (the melee tab), excluding admin-locked ones. Built lazily because
-- weapons are registered after the mode files load.
local meleeLootTable

local function BuildMeleeLoot()
	if meleeLootTable then return meleeLootTable end

	meleeLootTable = {}

	for _, wep in ipairs(weapons.GetList()) do
		local classname = isstring(wep) and wep or wep.ClassName
		local stored = weapons.GetStored(classname)

		if stored and stored.Category == "Weapons - Melee"
			and stored.Spawnable ~= false and not stored.AdminOnly then
			table.insert(meleeLootTable, {1, classname})
		end
	end

	-- (not a weapon of its own: worn on the fists)
	table.insert(meleeLootTable, {0.5, "hg_brassknuckles"})

	return meleeLootTable
end

function MODE:GetLootTable()
	return { {30, BuildMeleeLoot()} }
end
