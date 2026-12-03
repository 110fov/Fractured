-- Occupation trees and ability helpers.
-- One shared definition used by both the server and the menu.

hg = hg or {}
hg.occs = hg.occs or {}
local O = hg.occs

O.Roles = {
	"doctor",
	"huntsman",
	"cook",
	"builder",
	"engineer",
}

O.Info = {
	doctor = {
		name = "Doctor",
		desc = "Healing, medication, dislocation fixing and CPR.",
		tiers = {
			"Better med administration, dislocation fixes and CPR.",
			"Better painkiller and bandage use.",
			"Easier dislocation fixes, scalpel and medkit.",
			"Big bandage, tourniquet, epi pen and detailed pulse info.",
		},
	},
	huntsman = {
		name = "Huntsman",
		desc = "Endurance, stamina and tracking footsteps.",
		tiers = {
			"More endurance and visible footsteps.",
			"More stamina and slightly faster movement.",
			"Spawn with a bayonet.",
			"Spawn with a bear trap; footsteps show names.",
		},
	},
	cook = {
		name = "Cook",
		desc = "Smell cyanide and recognise poisoned items.",
		tiers = {
			"Can smell cyanide.",
			"Notified when looking at laced or poisoned items.",
			"Spawn with a kitchen knife, consumables and a bandage.",
			"Spawn with a pot helmet; stronger, longer-range cyanide smell.",
		},
	},
	builder = {
		name = "Builder",
		desc = "Nails, duct tape and crafting.",
		tiers = {
			"Nails hit harder, duct tape is cheaper and faster, stronger throws.",
			"Craft simple items such as Molotovs and pipebombs.",
			"Better duct tape efficiency; 50% chance nails are not used.",
			"Stronger throws and faster nail/tape work.",
		},
	},
	engineer = {
		name = "Engineer",
		desc = "Crafting and improvised devices.",
		tiers = {
			"Can craft improvised items.",
			"Spawn with a screwdriver, nails and random ammo.",
			"Always spawn with a pot helmet; 5% chance of a shit IED.",
			"Radial crafting recipe menu showing recipes and requirements.",
		},
	},
}

-- Node order: base -> cp1 -> t1 -> cp2 -> t2 -> cp3 -> t3
O.Nodes = {
	{ key = "base", label = "BASE", level = 1, price = 0 },
	{ key = "cp1", label = "CP1", level = 3, price = 1000, checkpoint = true },
	{ key = "t1", label = "T1", level = 5, price = 1500 },
	{ key = "cp2", label = "CP2", level = 8, price = 2500, checkpoint = true },
	{ key = "t2", label = "T2", level = 12, price = 4000 },
	{ key = "cp3", label = "CP3", level = 17, price = 7000, checkpoint = true },
	{ key = "t3", label = "T3", level = 20, price = 10000 },
}

O.NodeByKey = O.NodeByKey or {}
for _, node in ipairs(O.Nodes) do O.NodeByKey[node.key] = node end

function O.Data(ply)
	return IsValid(ply) and ply.hgOccupation
end

function O.IsTraitor(ply)
	return IsValid(ply) and (ply.isTraitor == true or ply:GetNWBool("isTraitor", false))
end

function O.Owned(ply, role, node)
	local data = O.Data(ply)
	return data and data.owned and data.owned[role .. "_" .. node] or false
end

function O.Toggled(ply, role)
	local data = O.Data(ply)
	return data and data.abilities and data.abilities[role] == true
end

function O.CountToggled(ply)
	if O.IsTraitor(ply) then return 0 end
	local count = 0
	for _, role in ipairs(O.Roles) do
		if O.Owned(ply, role, "base") and O.Toggled(ply, role) then count = count + 1 end
	end
	return count
end

-- Power of a single role. One active role = 100%, all five = 20%.
function O.Power(ply, role)
	if O.IsTraitor(ply) then return 0 end
	if not O.Owned(ply, role, "base") or not O.Toggled(ply, role) then return 0 end

	local count = O.CountToggled(ply)
	if count <= 0 then return 0 end
	return 1 / count
end

-- Tree tier only applies to the selected tree, and only while that role is on.
function O.Tier(ply, role)
	local data = O.Data(ply)
	if not data or data.tree ~= role or O.Power(ply, role) <= 0 then return 0 end

	for tier = 3, 1, -1 do
		if O.Owned(ply, role, "t" .. tier) then return tier end
	end
	return 0
end

function O.Active(ply, role)
	return O.Power(ply, role) > 0
end

function O.SelectedTree(ply)
	local data = O.Data(ply)
	return data and data.tree
end

function O.DisplayName(ply)
	local names = {}
	local tree = O.SelectedTree(ply)
	for _, role in ipairs(O.Roles) do
		if O.Power(ply, role) > 0 then
			local name = O.Info[role].name
			if role == tree then name = name .. " (tree)" end
			names[#names + 1] = name
		end
	end
	if #names == 0 then return nil end
	return table.concat(names, ", ")
end

function O.NextNode(ply, role)
	for _, node in ipairs(O.Nodes) do
		if not O.Owned(ply, role, node.key) then return node end
	end
end

function O.DoctorMedCost(ply)
	local power = O.Power(ply, "doctor")
	if power <= 0 then return 1 end
	local tier = O.Tier(ply, "doctor")
	return math.Clamp(1 - (0.6 + 0.08 * tier) * power, 0.12, 1)
end

function O.DoctorDislocationBonus(ply)
	local power = O.Power(ply, "doctor")
	if power <= 0 then return 0 end
	return (35 + O.Tier(ply, "doctor") * 20) * power
end

function O.DoctorCPRMul(ply)
	local power = O.Power(ply, "doctor")
	if power <= 0 then return 1 end
	return 1 + (0.6 + O.Tier(ply, "doctor") * 0.15) * power
end

function O.CookSmellChance(ply)
	local power = O.Power(ply, "cook")
	if power <= 0 then return 0 end
	return math.Clamp((0.25 + O.Tier(ply, "cook") * 0.18) * power, 0.05, 0.9)
end

function O.HuntsmanStaminaMul(ply)
	local power = O.Power(ply, "huntsman")
	if power <= 0 then return 1 end
	return 1 + (0.12 + O.Tier(ply, "huntsman") * 0.08) * power
end

function O.HuntsmanSpeedMul(ply)
	local power = O.Power(ply, "huntsman")
	if power <= 0 then return 1 end
	return 1 + (0.02 + O.Tier(ply, "huntsman") * 0.025) * power
end

function O.BuilderPower(ply)
	return O.Power(ply, "builder")
end

function O.BuilderThrowMul(ply)
	local power = O.BuilderPower(ply)
	if power <= 0 then return 1 end
	return 1 + (0.2 + 0.1 * O.Tier(ply, "builder")) * power
end

function O.BuilderNailMul(ply)
	local power = O.BuilderPower(ply)
	if power <= 0 then return 1 end
	return 1 + (0.3 + 0.1 * O.Tier(ply, "builder")) * power
end

function O.EngineerPower(ply)
	return O.Power(ply, "engineer")
end

if CLIENT then
	net.Receive("hg_occ_sync", function()
		local data = net.ReadTable()
		local ply = LocalPlayer()
		if not IsValid(ply) then return end
		ply.hgOccupation = data
		if O.RefreshMenu then O.RefreshMenu() end
	end)
end
