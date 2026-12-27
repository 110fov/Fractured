local MODE = MODE

--[[ Homicide Undercover Cop: no loadouts this round.
	The murderers are 1 or 2 undercover cops (2 from 8 players up), each with a
	suppressed Walther P22 and a spare magazine, a shitty IED, a big bandage and
	a tetrodotoxin syringe. The hero is replaced by the Peacekeeper: a revolver
	with two spare cylinders, handcuffs, a bandage and a big bandage.
	Everyone also carries a pocket knife.
	Kits: sv_undercover.lua. Traitor count + "everyone" kit hook: sv_homicide.lua. ]]

MODE.base = "hmcd"
MODE.name = "undercover"
MODE.PrintName = "Homicide Undercover Cop"
MODE.Chance = 0.05
MODE.ForBigMaps = false

function MODE:AfterBaseInheritance()
	self.BaseClass = zb.modes[MODE.base]
	if not self.Types then return end -- built server side

	local standard = self.Types.standard

	self.Types = {
		undercover = table.Copy(standard),
	}
	local t = self.Types.undercover
	t.Chance = 0.05
	t.ChanceFunction = function()
		return zb.ModesChances and zb.ModesChances["undercover"] or 0.05
	end
	t.Messages = {
		[3] = "Everyone died.",
		[1] = "The undercover cops killed everyone.",
		[0] = "The undercover cop was",
	}
	t.Message = "The undercover cop was "
	-- kits are given in sv_undercover.lua (MODE.UndercoverKits)
	t.TraitorLoot = function(ply) if MODE.UndercoverKits then MODE.UndercoverKits.Cop(ply) end end
	t.GunManLoot = function(ply) if MODE.UndercoverKits then MODE.UndercoverKits.Peacekeeper(ply) end end
	t.EveryoneLoot = function(ply) if MODE.UndercoverKits then MODE.UndercoverKits.Everyone(ply) end end
	t.TraitorCount = function(playerCount) return playerCount >= 8 and 2 or 1 end

	self.Roles = {
		undercover = {
			traitor = {
				objective = "You're an undercover cop gone bad. Kill everyone here.",
				name = "Undercover Cop",
				color = Color(190, 0, 0),
			},
			gunner = {
				name = "Peacekeeper",
				color = Color(158, 0, 190),
			},
			innocent = {
				name = "Bystander",
				color = Color(0, 120, 190),
			},
		},
	}

	-- no role choosing (that path hands out the hero loadout)
	self.RoleChooseRoundTypes = {}

	-- inherited homicide functions read the base table's Types/Roles with the current type name
	if self.BaseClass then
		self.BaseClass.Types = self.BaseClass.Types or {}
		self.BaseClass.Types.undercover = self.Types.undercover
		if self.BaseClass.Roles then
			self.BaseClass.Roles.undercover = self.Roles.undercover
		end
	end
end

function MODE:SubModes()
	return { "undercover" }
end
