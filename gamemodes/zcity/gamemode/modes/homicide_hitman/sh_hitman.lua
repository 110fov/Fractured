local MODE = MODE

--[[ Homicide Hitman: one traitor, the hitman, spawns with nothing (no loadout,
	no traitor kit). They get up to 4 named targets - 1 per 3 other players -
	listed in the F4 traitor panel where the accomplice names normally go.
	Killing every target wins the round for the hitman; otherwise the round
	plays like standard homicide (hero, police, usual win rules).
	Targets: sv_hitman.lua. Panel: cl_hitman.lua. ]]

MODE.base = "hmcd"
MODE.name = "hitman"
MODE.PrintName = "Homicide Hitman"
MODE.Chance = 0.05
MODE.ForBigMaps = false

MODE.HitmanMaxTargets = 4

function MODE:AfterBaseInheritance()
	self.BaseClass = zb.modes[MODE.base]
	if not self.Types then return end -- built server side

	self.Types = {
		hitman = table.Copy(self.Types.standard),
	}
	local t = self.Types.hitman
	t.Chance = 0.05
	t.ChanceFunction = function()
		return zb.ModesChances and zb.ModesChances["hitman"] or 0.05
	end
	t.Messages = {
		[3] = "Everyone died.",
		[1] = "The hitman killed everyone.",
		[0] = "The hitman was",
	}
	t.Message = "The hitman was "
	t.TraitorLoot = function() end -- spawns with nothing
	t.TraitorCount = function() return 1 end

	local roles = self.Roles and self.Roles.standard
	if roles then
		self.Roles = { hitman = table.Copy(roles) }
		self.Roles.hitman.traitor.name = "Hitman"
		self.Roles.hitman.traitor.objective = "You came with nothing but a list. Eliminate your targets."
	end

	-- no role choosing: the hitman must not get the custom traitor loadout
	self.RoleChooseRoundTypes = {}

	-- inherited homicide functions read the base table's Types/Roles with the current type name
	if self.BaseClass then
		self.BaseClass.Types = self.BaseClass.Types or {}
		self.BaseClass.Types.hitman = self.Types.hitman
		if self.Roles and self.BaseClass.Roles then
			self.BaseClass.Roles.hitman = self.Roles.hitman
		end
	end
end

function MODE:SubModes()
	return { "hitman" }
end
