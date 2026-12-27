
local MODE = MODE

MODE.base = "hmcd"
MODE.name = "disguised"
MODE.PrintName = "Homicide Disguised"

MODE.Events = MODE.Events or {}

-- In disguised homicide everyone gets a random appearance and everyone can
-- disguise (WALK+R on a ragdoll, copied 1:1 from the infiltrator traitor
-- subrole ability, see sv_disguised.lua).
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
		disguised = table.Copy(standard),
	}
	self.Types.disguised.Chance = 0.02
	self.Types.disguised.ChanceFunction = function()
		return zb.ModesChances["disguised"] or 0.02
	end

	if roles then
		self.Roles = {
			disguised = table.Copy(roles),
		}
	end

	if rct then
		self.RoleChooseRoundTypes = {
			disguised = table.Copy(rct),
		}
	end

	-- The base homicide spawn flow (SpawnPlayers) reads
	-- MODE.Types/MODE.Roles[MODE.Type] from the base mode's own table, so
	-- the base needs this key too or the traitor loadout call errors.
	if self.BaseClass then
		self.BaseClass.Types = self.BaseClass.Types or {}
		self.BaseClass.Types.disguised = self.Types.disguised

		if self.Roles and self.BaseClass.Roles then
			self.BaseClass.Roles.disguised = self.Roles.disguised
		end

		if self.RoleChooseRoundTypes and self.BaseClass.RoleChooseRoundTypes then
			self.BaseClass.RoleChooseRoundTypes.disguised = self.RoleChooseRoundTypes.disguised
		end
	end
end

function MODE:SubModes()
	return { "disguised" }
end
