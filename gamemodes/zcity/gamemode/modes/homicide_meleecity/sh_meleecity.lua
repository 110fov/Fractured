
local MODE = MODE

MODE.base = "hmcd"
MODE.name = "meleecity"
MODE.PrintName = "Homicide Melee City"

-- In meleecity homicide the loot pool only contains melee weapons (everything
-- under the "Weapons - Melee" category that is not admin-locked), there is no
-- hero/gunman and traitors spawn with nothing.
function MODE:AfterBaseInheritance()
	-- BaseClass reference so mode functions can call the homicide originals.
	self.BaseClass = zb.modes[MODE.base]

	-- Types/Roles are built server side (sv_homicide.lua); on the client there
	-- is nothing to inherit, so skip the type setup.
	if not self.Types then return end

	-- self.Types resolves through the inheritance metatable (table.Inherit)
	-- to the BASE homicide's Types table: wiping it deleted homicide's own
	-- standard/fragile/wildwest/... types, so every homicide round then failed
	-- with "attempt to index a nil value" in SpawnPlayers. Detach instead:
	-- give this mode its own Types/Roles tables built from copies.
	local standard = self.Types.standard
	local roles = self.Roles and self.Roles.standard
	local rct = self.RoleChooseRoundTypes and self.RoleChooseRoundTypes.standard

	self.Types = {
		meleecity = table.Copy(standard),
	}
	self.Types.meleecity.Chance = 0.04
	self.Types.meleecity.ChanceFunction = function()
		return zb.ModesChances["meleecity"] or 0.04
	end
	self.Types.meleecity.TraitorLoot = function(ply)
		-- Traitors spawn with nothing in meleecity mode
	end
	self.Types.meleecity.GunManLoot = function(ply)
		-- No gunman in meleecity mode
	end
	self.Types.meleecity.PoliceAllowed = false

	if roles then
		self.Roles = {
			meleecity = table.Copy(roles),
		}
	end

	-- The base homicide spawn flow (SpawnPlayers) reads
	-- MODE.Types/MODE.Roles[MODE.Type] from the base mode's own table, so
	-- the base needs this key too or the traitor loadout call errors.
	if self.BaseClass then
		self.BaseClass.Types = self.BaseClass.Types or {}
		self.BaseClass.Types.meleecity = self.Types.meleecity

		if self.Roles and self.BaseClass.Roles then
			self.BaseClass.Roles.meleecity = self.Roles.meleecity
		end
	end
end

function MODE:SubModes()
	return { "meleecity" }
end
