local MODE = MODE

--[[ Homicide Rivals: two traitors who are not a team. Both have their own loadout,
	neither knows who the other one is, and whoever kills more people wins. Killing
	the other one counts double. The hero gets a Beretta on top of what they bring.

	Clues about the other one come in over time (F4, open from the start), and one
	more every time the other one kills somebody. Everybody dead and it is a tie:
	they are shown to each other and finish it.

	Rules, score, clues: sv_rivals.lua. Intros, F4 page, the end: cl_rivals.lua.
	What keeps the base mode from telling them about each other: TraitorsApart. ]]

MODE.base = "hmcd"
MODE.name = "rivals"
MODE.PrintName = "Homicide Rivals"
MODE.Chance = 0.05
MODE.ForBigMaps = false

MODE.RIVAL_WORTH = 2     -- what killing the other one counts
MODE.RIVAL_FIRST = 35    -- seconds until the first clue
MODE.RIVAL_EVERY = 45    -- and between the next ones
MODE.RIVAL_SHOWDOWN = 75 -- how long they have when it is a tie

function MODE:AfterBaseInheritance()
	self.BaseClass = zb.modes[MODE.base]
	local base = self.BaseClass

	-- the same loadouts and abilities as in a normal round (both realms ask for this)
	local pick = base and base.RoleChooseRoundTypes or self.RoleChooseRoundTypes
	if pick and pick.standard then
		pick.rivals = pick.standard
		self.RoleChooseRoundTypes = pick
	end

	if not self.Types then return end -- built server side
	self.Types = { rivals = table.Copy(self.Types.standard) }
	local t = self.Types.rivals
	t.Chance = 0.05
	t.ChanceFunction = function()
		if player.GetCount() < 4 then return 0 end
		return zb.ModesChances and zb.ModesChances["rivals"] or 0.05
	end
	t.Messages = {
		[3] = "Everyone died.",
		[1] = "There is nobody left to count.",
		[0] = "Both murderers were",
	}
	t.Message = "One of the murderers was "
	t.TraitorCount = function() return 2 end
	t.TraitorsApart = true

	local roles = self.Roles and self.Roles.standard
	if roles then self.Roles = { rivals = table.Copy(roles) } end

	-- inherited homicide functions read the base table's Types/Roles with the current type name
	if base then
		base.Types = base.Types or {}
		base.Types.rivals = self.Types.rivals
		if self.Roles and base.Roles then base.Roles.rivals = self.Roles.rivals end
	end
end

function MODE:SubModes()
	return { "rivals" }
end