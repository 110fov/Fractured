
local MODE = MODE

MODE.base = "hmcd"
MODE.name = "confusion"
MODE.PrintName = "Homicide Confusion"

-- In confusion homicide no real traitor is assigned: everyone is told they are
-- the traitor, the traitor loadout items leak into the loot pool and karma
-- loss is halved (see sv_homicide.lua "confusion" gates).
function MODE:AfterBaseInheritance()
	-- BaseClass reference so mode functions can call the homicide originals.
	self.BaseClass = zb.modes[MODE.base]

	-- Types/Roles/LootTableStandard are built server side (sv_homicide.lua);
	-- on the client there is nothing to inherit, so skip the type setup.
	if not self.Types then return end

	-- self.Types resolves through the inheritance metatable (table.Inherit)
	-- to the BASE homicide's Types table: wiping it deleted homicide's own
	-- standard/fragile/wildwest/... types, so every homicide round then failed
	-- with "attempt to index a nil value" in SpawnPlayers. Detach instead:
	-- give this mode its own Types/Roles tables built from copies.
	local standard = self.Types.standard
	local roles = self.Roles and self.Roles.standard

	self.Types = {
		confusion = table.Copy(standard),
	}
	self.Types.confusion.Chance = 0.02
	self.Types.confusion.ChanceFunction = function()
		return zb.ModesChances["confusion"] or 0.02
	end
	self.Types.confusion.Messages = {
		[3] = "Everyone died.",
		[1] = "The murderer has killed everyone.",
		[0] = "The murderer was",
	}
	self.Types.confusion.Message = "There was no traitor among us."
	self.Types.confusion.TraitorLoot = function(ply)
		-- Nobody is actually a traitor in confusion mode
	end
	self.Types.confusion.GunManLoot = function(ply)
		-- No gunman in confusion mode
	end
	self.Types.confusion.PoliceTime = 220
	self.Types.confusion.SkillIssue = 4
	self.Types.confusion.PoliceAllowed = true

	-- Every item from the traitor loadout menu joins the loot pool. This list
	-- mirrors the MenuUnit "traitor" items table in cl_menu_traitor.lua 1:1
	-- (addons/weapon_p22_silencer and weapon_p22_ammo are loadout addons, not
	-- standalone weapons, so they are not loot entries).
	local confusionTraitorLoot = {
		{5, "weapon_mp-80"},
		{5, "weapon_tranquilizer"},
		{5, "weapon_p22"},
		{5, "weapon_taser"},
		{5, "weapon_buck200knife"},
		{5, "weapon_sogknife"},
		{5, "weapon_hg_rgd_tpik"},
		{5, "weapon_adrenaline"},
		{5, "weapon_hg_shuriken"},
		{5, "weapon_hg_smokenade_tpik"},
		{5, "weapon_hg_beartrap"},
		{5, "weapon_traitor_ied"},
		{5, "weapon_traitor_ied_shitty"},
		{5, "weapon_traitor_poison1"},
		{5, "weapon_traitor_poison2"},
		{5, "weapon_traitor_poison3"},
		{5, "weapon_traitor_poison4"},
		{5, "weapon_traitor_poison_consumable"},
		{5, "weapon_traitor_suit"},
		{5, "weapon_hg_jam"},
		{5, "weapon_walkie_talkie"},
	}

	-- A heavy tier weight (on top of every item's own high weight) makes the
	-- traitor gear a common find rather than a rare one.
	local confusionLoot = table.Copy(MODE.LootTableStandard)
	table.insert(confusionLoot, {70, confusionTraitorLoot})
	self.Types.confusion.LootTable = confusionLoot

	if roles then
		self.Roles = {
			confusion = table.Copy(roles),
		}
	end

	-- The base homicide spawn flow (SpawnPlayers) reads
	-- MODE.Types/MODE.Roles[MODE.Type] from the base mode's own table, so
	-- the base needs this key too or the traitor loadout call errors.
	if self.BaseClass then
		self.BaseClass.Types = self.BaseClass.Types or {}
		self.BaseClass.Types.confusion = self.Types.confusion

		if self.Roles and self.BaseClass.Roles then
			self.BaseClass.Roles.confusion = self.Roles.confusion
		end

		if self.RoleChooseRoundTypes and self.BaseClass.RoleChooseRoundTypes then
			self.BaseClass.RoleChooseRoundTypes.confusion = self.RoleChooseRoundTypes.confusion
		end
	end
end

function MODE:SubModes()
	return { "confusion" }
end
