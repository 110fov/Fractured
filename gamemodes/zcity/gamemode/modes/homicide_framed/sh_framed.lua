local MODE = MODE

--[[ Homicide Framed: a homicide round where the police are already on the street when it starts,
	and the traitor has a list of targets to eliminate. The traitor doesn't know who they are:
	the F4 traitor panel gives one clue per target (gender, face model, clothes color, an accessory
	they wear or the first letter of their name), and every clue switches to a different kind every
	minute. Killing every target wins the round for the traitor. ]]

MODE.base = "hmcd"
MODE.name = "framed"
MODE.PrintName = "Homicide Framed"
MODE.GuiltDisabled = false
MODE.Chance = 0.05
MODE.ForBigMaps = false

MODE.HintInterval = 60 -- seconds before each target's clue changes to another kind

function MODE:AfterBaseInheritance()
	self.BaseClass = zb.modes[MODE.base]
	if not self.Types then return end

	local standard = self.Types.standard
	local roles = self.Roles and self.Roles.standard

	self.Types = {
		framed = table.Copy(standard),
	}
	self.Types.framed.Chance = 0.05
	self.Types.framed.ChanceFunction = function()
		return zb.ModesChances and zb.ModesChances["framed"] or 0.05
	end
	self.Types.framed.Messages = {
		[3] = "Everyone died.",
		[1] = "The killer has killed everyone.",
		[0] = "The killer was",
	}
	self.Types.framed.Message = "The killer was "
	-- the police are placed by this mode at round start, not by the base timer
	self.Types.framed.PoliceAllowed = false
	self.Types.framed.PoliceTime = 999999

	if roles then
		self.Roles = {
			framed = table.Copy(roles),
		}
	end

	-- inherited homicide functions read the base table's Types/Roles with the current type name
	if self.BaseClass then
		self.BaseClass.Types = self.BaseClass.Types or {}
		self.BaseClass.Types.framed = self.Types.framed
		if self.Roles and self.BaseClass.Roles then
			self.BaseClass.Roles.framed = self.Roles.framed
		end
	end
end

function MODE:SubModes()
	return { "framed" }
end
