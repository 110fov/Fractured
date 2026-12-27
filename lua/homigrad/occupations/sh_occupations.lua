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

-- tiers[1..4] = base, T1, T2, T3 (short lines, used in lists)
-- about       = what the role is, shown on its base box
-- details     = the long explanation for each box in the skill tree
O.Info = {
	doctor = {
		name = "Doctor",
		desc = "Healing, medication, dislocation fixing and CPR.",
		about = "You know your way around an injury. Where everyone else fumbles with a bandage, you make every bit of a med kit count, and you can put people back together when it matters.",
		tiers = {
			"Better med administration, dislocation fixes and CPR.",
			"Better med usage; spawn with painkillers and a bandage.",
			"Easier dislocation fixes; check a pulse by grabbing the head and pressing R; spawn with a scalpel and medkit.",
			"Big bandage, tourniquet, scissors and epi pen; hear their heartbeat and see detailed damage info when checking a pulse.",
		},
		details = {
			base = "Bandages, pills and medkits last far longer in your hands: at full power each use takes about 60% less of the item. Popping dislocated joints back in is much more reliable and never goes wrong, and your CPR is around 60% stronger without the risk of hurting the person you're working on.",
			t1 = "Your med use gets better again on top of the base bonus. You also start every round with painkillers and a bandage, so you're never caught with nothing.",
			t2 = "Dislocations become easy to fix. Grab someone's head and press R to read their pulse for as long as you hold on. You start with a scalpel and a full medkit as well.",
			t3 = "The full kit: a big bandage, a tourniquet, scissors and an epi pen on spawn. Checking someone's pulse now lets you hear their heartbeat and tells you how much they're bleeding, how many wounds they have and how much pain they're in.",
		},
	},
	huntsman = {
		name = "Huntsman",
		desc = "Endurance, stamina and tracking footsteps.",
		about = "You've spent your life tracking things that didn't want to be found. You last longer on your feet, and nobody walks past you without leaving a trail.",
		tiers = {
			"More endurance and visible footsteps.",
			"More stamina and slightly faster movement.",
			"Spawn with a bayonet.",
			"Spawn with a bear trap; footsteps show names.",
		},
		details = {
			gate = "The way to the Huntsman. Needs the Doctor base first. This checkpoint is what keeps the strongest roles for players who've put the time in.",
			base = "Your stamina comes back faster and you can keep running for longer. Everyone else leaves footprints on the ground that only you can see. At full power they show in each person's colour and stay for a while; share the power with other abilities and they turn grey, dim and fade quickly.",
			t1 = "Even more stamina and you move a little faster than everyone else.",
			t2 = "You start every round with a bayonet.",
			t3 = "You start with a bear trap to set for anyone you're following. The freshest footprint of each person now shows their name above it, so you always know whose trail it is.",
		},
	},
	cook = {
		name = "Cook",
		desc = "Smell cyanide and recognise poisoned items.",
		about = "Years in a kitchen trained your nose. You can tell when something has been tampered with before it ever reaches your mouth.",
		tiers = {
			"Can smell cyanide.",
			"Notified when looking at laced or poisoned items.",
			"Spawn with a kitchen knife, consumables and a bandage.",
			"Spawn with a pot helmet; stronger, longer-range cyanide smell.",
		},
		details = {
			base = "You have a chance to smell cyanide when it's used near you, a bitter almond smell that gives the poisoner away. The chance is highest when Cook is your only ability turned on.",
			t1 = "Look at any food, drink or item and you'll get a warning if it's been laced or poisoned.",
			t2 = "You start the round with a kitchen knife, some food and drink, and a bandage.",
			t3 = "You start with a pot on your head as a helmet. Smelling cyanide gets far more reliable and works from further away.",
		},
	},
	builder = {
		name = "Builder",
		desc = "Nails, duct tape and crafting.",
		about = "You build things for a living. Nails, tape and anything you throw all work better for you, and you can turn scrap into something useful.",
		tiers = {
			"Nails hit harder, duct tape is cheaper and faster, stronger throws.",
			"Craft simple items such as Molotovs and pipebombs.",
			"Better duct tape efficiency; 50% chance nails are not used.",
			"Stronger throws and faster nail/tape work.",
		},
		details = {
			base = "Nails do around 30% more damage, duct tape goes on faster and you use less of the roll, and you throw things about 20% harder. Good for barricading a door shut, or for whatever comes through it.",
			t1 = "You can craft simple things out of what you find, such as Molotovs and pipebombs.",
			t2 = "Duct tape goes even further. Every nail you hammer has a 50% chance of not being used up.",
			t3 = "You throw harder again, and pulling nails and tape back off is quicker.",
		},
	},
	engineer = {
		name = "Engineer",
		desc = "Crafting and improvised devices.",
		about = "You understand how things work, and how to make them work for you. Junk is never just junk.",
		tiers = {
			"Can craft improvised items.",
			"Spawn with a screwdriver, nails and random ammo.",
			"Always spawn with a pot helmet; 5% chance of a shit IED.",
			"Radial crafting recipe menu showing recipes and requirements.",
		},
		details = {
			gate = "The way to the Engineer. Needs the Builder base first. This checkpoint is what keeps the strongest roles for players who've put the time in.",
			base = "You can craft improvised items from scrap, batteries, cables and the other junk lying around the map.",
			t1 = "You start every round with a screwdriver, a handful of nails and some random ammo.",
			t2 = "You always start with a pot helmet, and there's a 5% chance you'll also have a cheap homemade IED.",
			t3 = "A new menu in your radial shows every crafting recipe and exactly what you need to make it.",
		},
	},
}

-- shown on every box in the detail panel
O.HowAbilities = "Turn on any number of abilities you own. One on works at full strength; with all five on, each works at 20%."
O.HowTree = "Tier bonuses and loadouts only count for the one tree you play. Tiers stack: T3 includes T1 and T2."
-- Tree layout (see the skill tree menu):
--   Doctor, Cook and Builder are open from the start: BASE -> T1 -> T2 -> T3.
--   Huntsman and Engineer are the strongest roles and sit behind a checkpoint
--   that hangs off Doctor / Builder: CHECKPOINT -> BASE -> T1 -> T2 -> T3.
-- Every box costs a level and Fracture$. Tier benefits stack (T3 = T1+T2+T3).
local function Open(baseP, lv1, p1, lv2, p2, lv3, p3)
	return {
		{ key = "base", label = "BASE", level = 1, price = baseP },
		{ key = "t1", label = "T1", level = lv1, price = p1 },
		{ key = "t2", label = "T2", level = lv2, price = p2 },
		{ key = "t3", label = "T3", level = lv3, price = p3 },
	}
end
local function Gated(needRole, gLv, gP, bLv, bP, lv1, p1, lv2, p2, lv3, p3)
	return {
		{ key = "gate", label = "CHECKPOINT", level = gLv, price = gP, checkpoint = true, requires = { needRole, "base" } },
		{ key = "base", label = "BASE", level = bLv, price = bP },
		{ key = "t1", label = "T1", level = lv1, price = p1 },
		{ key = "t2", label = "T2", level = lv2, price = p2 },
		{ key = "t3", label = "T3", level = lv3, price = p3 },
	}
end

O.RoleNodes = {
	doctor = Open(5000, 4, 1200, 9, 3000, 15, 7000),
	cook = Open(2000, 4, 1000, 9, 2500, 15, 6000),
	builder = Open(5000, 4, 1200, 9, 3000, 15, 7000),
	huntsman = Gated("doctor", 8, 3000, 10, 2500, 13, 4000, 17, 6500, 22, 12000),
	engineer = Gated("builder", 8, 3000, 10, 2500, 13, 4000, 17, 6500, 22, 12000),
}

-- display order top to bottom in the tree
O.TreeOrder = { "huntsman", "doctor", "cook", "builder", "engineer" }

function O.NodesFor(role)
	return O.RoleNodes[role] or {}
end

function O.NodeOf(role, key)
	for i, node in ipairs(O.NodesFor(role)) do
		if node.key == key then return node, i end
	end
end

-- what has to be owned before this box can be bought
function O.PrereqOf(role, key)
	local node, i = O.NodeOf(role, key)
	if not node then return end
	if node.requires then return node.requires[1], node.requires[2] end
	local prev = O.NodesFor(role)[i - 1]
	if prev then return role, prev.key end
end
function O.Data(ply)
	if not IsValid(ply) then return nil end
	-- the client keeps its own copy too, in case it arrived before LocalPlayer existed
	if CLIENT and not ply.hgOccupation and ply == LocalPlayer() and O.ClientData then
		ply.hgOccupation = O.ClientData
	end
	return ply.hgOccupation
end

function O.IsTraitor(ply)
	return IsValid(ply) and (ply.isTraitor == true or ply:GetNWBool("isTraitor", false))
end

-- the hero carries the hidden gun instead of an occupation kit
function O.IsHero(ply)
	return IsValid(ply) and ply.isGunner == true
end

-- no occupation kit or abilities this life.
-- Traitors DO keep their occupation: its kit is their cover. Leaving them
-- without one gave them away, since every innocent visibly carried theirs
-- (the cook's pot helmet, the doctor's medkit...).
function O.NoOccupation(ply)
	return O.IsHero(ply)
end

function O.Owned(ply, role, node)
	local data = O.Data(ply)
	if not data or not data.owned then return false end
	if data.owned[role .. "_" .. node] then return true end
	-- anyone who bought a gated role before checkpoints existed keeps it
	if node == "gate" and data.owned[role .. "_base"] then return true end
	return false
end

-- "owned" / "available" / "locked", plus a reason when it can't be bought
function O.NodeState(ply, role, key, level, money)
	if O.Owned(ply, role, key) then return "owned" end
	local node = O.NodeOf(role, key)
	if not node then return "locked", "Unknown box." end
	local pr, pk = O.PrereqOf(role, key)
	if pr and not O.Owned(ply, pr, pk) then
		local n = O.NodeOf(pr, pk)
		if pr == role then return "locked", "Unlock " .. ((n and n.label) or pk) .. " first." end
		return "locked", "Unlock the " .. O.Info[pr].name .. " base first."
	end
	if (level or 1) < node.level then return "locked", "Requires level " .. node.level .. "." end
	if (money or 0) < node.price then return "locked", "Requires " .. node.price .. " Fracture$." end
	return "available"
end

function O.Toggled(ply, role)
	local data = O.Data(ply)
	return data and data.abilities and data.abilities[role] == true
end

function O.CountToggled(ply)
	if O.NoOccupation(ply) then return 0 end
	local count = 0
	for _, role in ipairs(O.Roles) do
		if O.Owned(ply, role, "base") and O.Toggled(ply, role) then count = count + 1 end
	end
	return count
end

-- Power of a single role. One active role = 100%, all five = 20%.
function O.Power(ply, role)
	if O.NoOccupation(ply) then return 0 end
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
	for _, node in ipairs(O.NodesFor(role)) do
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
		O.ClientData = data
		local ply = LocalPlayer()
		if not IsValid(ply) then return end
		ply.hgOccupation = data
		if O.RefreshMenu then O.RefreshMenu() end
	end)
end
