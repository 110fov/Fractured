local CLASS = player.RegClass("dm_africa")

-- Deathmatch Africa fighter ("Warrior" role). Dresses the player in one of
-- four set models with a matching random outfit/face, no accessories, and a
-- real first name + surname. The mode gives the weapon.

local MODELS = { "Male 01", "Male 03", "Female 03", "Female 06" }

local FIRST = {
	male = { "Kwame", "Kofi", "Chidi", "Tendai", "Sipho", "Jabari", "Themba", "Kagiso", "Bongani", "Abebe", "Juma", "Tunde" },
	female = { "Amara", "Zola", "Ayana", "Nia", "Thandiwe", "Adaeze", "Makena", "Wanjiru", "Imani", "Folake", "Lerato", "Nomvula" },
}
local LAST = { "Mensah", "Okafor", "Moyo", "Dlamini", "Kamau", "Banda", "Diallo", "Tesfaye", "Nkosi", "Osei", "Mwangi", "Adeyemi" }

function CLASS.Off(self)
end

function CLASS.On(self)
	if CLIENT then return end
	local AP = hg.Appearance
	if not AP or not AP.PlayerModels or not AP.GetRandomAppearance then return end

	local app = AP.GetRandomAppearance()

	-- keep only the set models that are installed
	local options = {}
	for _, key in ipairs(MODELS) do
		if AP.PlayerModels[1][key] or AP.PlayerModels[2][key] then options[#options + 1] = key end
	end

	if #options > 0 then
		local key = options[math.random(#options)]
		local female = AP.PlayerModels[2][key] ~= nil
		local sex = female and 2 or 1
		local info = AP.PlayerModels[sex][key]
		app.AModel = key

		-- outfit and face must belong to the chosen model's sex / model
		if AP.Clothes and AP.Clothes[sex] then
			local _, cloth = table.Random(AP.Clothes[sex])
			app.AClothes = { main = cloth, pants = cloth, boots = cloth }
		end
		local slots = info and info.mdl and AP.FacemapsModels and AP.FacemapsSlots
			and AP.FacemapsSlots[AP.FacemapsModels[info.mdl]]
		if slots then
			local _, face = table.Random(slots)
			app.AFacemap = face
		else
			app.AFacemap = "Default"
		end

		local first = FIRST[female and "female" or "male"]
		app.AName = first[math.random(#first)] .. " " .. LAST[math.random(#LAST)]
	end

	app.AAttachments = {}
	self:SetNetVar("Accessories", "")

	-- validated apply (falls back to a random look if anything is off)
	ApplyAppearance(self, app, false, true)
end

return CLASS
