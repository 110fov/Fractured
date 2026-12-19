local MODE = MODE

--[[ Homicide See No Evil: everyone looks the same - one random model, face,
	outfit and name shared by every player, coloured white, no accessories.
	Living players can't use voice or text chat. One traitor, no accomplices.
	Otherwise standard homicide (loadouts, hero, police, win rules).
	Look + chat/voice block: sv_seenoevil.lua. ]]

MODE.base = "hmcd"
MODE.name = "seenoevil"
MODE.PrintName = "Homicide See No Evil"
MODE.Chance = 0.05
MODE.ForBigMaps = false

function MODE:AfterBaseInheritance()
	self.BaseClass = zb.modes[MODE.base]
	if not self.Types then return end -- built server side

	self.Types = {
		seenoevil = table.Copy(self.Types.standard),
	}
	local t = self.Types.seenoevil
	t.Chance = 0.05
	t.ChanceFunction = function()
		return zb.ModesChances and zb.ModesChances["seenoevil"] or 0.05
	end
	t.TraitorCount = function() return 1 end
	-- the shared look (sv_seenoevil.lua), applied in SpawnPlayers
	t.SpawnAppearance = function(ply) if MODE.SNE_Dress then MODE.SNE_Dress(ply) end end

	local roles = self.Roles and self.Roles.standard
	if roles then
		self.Roles = { seenoevil = table.Copy(roles) }
	end

	if self.BaseClass then
		self.BaseClass.Types = self.BaseClass.Types or {}
		self.BaseClass.Types.seenoevil = self.Types.seenoevil
		if self.Roles and self.BaseClass.Roles then
			self.BaseClass.Roles.seenoevil = self.Roles.seenoevil
		end
	end
end

function MODE:SubModes()
	return { "seenoevil" }
end
