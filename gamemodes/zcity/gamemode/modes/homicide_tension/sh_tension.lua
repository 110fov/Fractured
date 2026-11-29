local MODE = MODE

MODE.base = "hmcd"
MODE.name = "tension"
MODE.PrintName = "Homicide Tension"
MODE.GuiltDisabled = false
MODE.DelayedTraitorSelection = true
MODE.Chance = 0.05
MODE.ForBigMaps = false

-- Shared by the server timer and the client HUD so the countdown and the
-- actual traitor selection can never drift apart.
MODE.TensionDelay = 180
MODE.TensionTimerText = "The traitors are chosen in: "

-- Everyone spawns innocent. One minute in, the mode rolls the actual
-- traitor(s) and sends the private role splash.
function MODE:AfterBaseInheritance()
	self.BaseClass = zb.modes[MODE.base]
	if not self.Types then return end

	local standard = self.Types.standard
	local roles = self.Roles and self.Roles.standard

	self.Types = {
		tension = table.Copy(standard),
	}
	self.Types.tension.Chance = 0.05
	self.Types.tension.ChanceFunction = function()
		return zb.ModesChances["tension"] or 0.05
	end
	-- Tension traitors get no special kit at all, including on respawn/late
	-- spawn paths that call the type's TraitorLoot.
	self.Types.tension.TraitorLoot = function() end
	self.Types.tension.Messages = {
		[3] = "Everyone died. The tension won.",
		[1] = "The traitor has killed everyone.",
		[0] = "The traitor was",
	}
	self.Types.tension.Message = "There was no traitor among us."
	self.Types.tension.GunManLoot = function() end
	self.Types.tension.PoliceAllowed = false
	self.Types.tension.PoliceTime = 999999

	if roles then
		self.Roles = {
			tension = table.Copy(roles),
		}
	end

	if self.BaseClass then
		self.BaseClass.Types = self.BaseClass.Types or {}
		self.BaseClass.Types.tension = self.Types.tension
		if self.Roles and self.BaseClass.Roles then
			self.BaseClass.Roles.tension = self.Roles.tension
		end
	end
end

function MODE:SubModes()
	-- The round system treats a mode with SubModes as a container and lists
	-- the returned names; this top-level mode must return itself.
	return { "tension" }
end
