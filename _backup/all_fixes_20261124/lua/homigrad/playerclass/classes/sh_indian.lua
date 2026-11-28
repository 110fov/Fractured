local CLASS = player.RegClass("indian")

-- Indian War uses its own voice set, the same way the gang classes replace
-- the generic citizen phrase pool.
CLASS.CanUseDefaultPhrase = true
CLASS.CanEmitRNDSound = false

local INDIAN_PHRASES = {}
for i = 1, 10 do
	local path = "indianwar/phrases/indian_phrase_" .. i .. ".mp3"
	INDIAN_PHRASES[#INDIAN_PHRASES + 1] = path
	if util and util.PrecacheSound then pcall(util.PrecacheSound, path) end
end

if SERVER then
	util.AddNetworkString("HG_IndianPhrase")
else
	local phraseChannels = setmetatable({}, { __mode = "k" })

	local function StopPhraseFor(ent)
		if not IsValid(ent) then return end
		local channel = phraseChannels[ent]
		if IsValid(channel) then channel:Stop() end
		phraseChannels[ent] = nil
	end

	local function PlayIndianPhrase(ent, path, level)
		if not isstring(path) or path == "" then return end

		StopPhraseFor(ent)

		-- EmitSound on a custom/fake character can silently reject these mp3
		-- paths, which is why the phrase menu looked dead even after the files
		-- were installed. sound.PlayFile definitely decodes mp3; enable 3D on
		-- the channel so it still comes from the character.
		local volume = math.Clamp((tonumber(level) or 75) / 100, 0.35, 0.95)
		local ok = pcall(sound.PlayFile, "sound/" .. path, "noblock", function(channel, err)
			if not IsValid(channel) or err then
				surface.PlaySound(path)
				return
			end

			phraseChannels[ent] = channel
			channel:SetVolume(volume)
			if IsValid(ent) then
				pcall(function()
					channel:Set3DEnabled(true)
					channel:SetPos(ent:GetPos())
					channel:Set3DFadeDistance(150, 1600)
				end)
			end
			channel:Play()
		end)

		if not ok then
			surface.PlaySound(path)
		end
	end

	net.Receive("HG_IndianPhrase", function()
		local ent = net.ReadEntity()
		local path = net.ReadString()
		local level = net.ReadFloat()
		PlayIndianPhrase(ent, path, level)
	end)

	print("[indian_war] phrase audio v2 loaded")
end

if SERVER then
	local function IndianPhrase(ply, phrase, muffed, pitch)
		if not IsValid(ply) or ply.PlayerClassName ~= "indian" then return end
		return ply, INDIAN_PHRASES[math.random(#INDIAN_PHRASES)], muffed, pitch
	end

	hook.Add("HG_ReplacePhrase", "HG_IndianWarPhrases", IndianPhrase)
	hook.Add("HG_ReplaceBurnPhrase", "HG_IndianWarBurnPhrases", function(ply, phrase)
		if not IsValid(ply) or ply.PlayerClassName ~= "indian" then return end
		return ply, INDIAN_PHRASES[math.random(#INDIAN_PHRASES)]
	end)
end

local MALE_NAMES = {
	"poopjeet raaj ambatakum",
	"muhammed insaf rafiq",
	"rajesh koothrappali",
	"baljeet singh",
	"harpreet singh",
	"amitabh bachchan",
	"sanjay dutt",
	"arvind kejriwal",
	"pajeet patel",
	"vijay mallya",
	"dinesh karthik",
	"ravindra jadeja",
	"sunil shetty",
	"anil kapoor",
	"rajinikanth",
	"gurpreet singh",
	"manjeet kumar",
	"sandeep choudhary",
	"vikram malhotra",
	"arjun mehta",
	"ravi shankar",
	"deepak sharma",
	"mohammed asif",
	"abdul rashid",
	"jamal khan",
	"bilal ahmed",
	"suresh patel",
	"naveen reddy",
	"harbhajan singh",
	"jitendra kumar",
	"pankaj tiwari",
	"sanjay gupta",
	"chandresh patel",
	"bobby deol",
	"rinku bhai",
	"tunak tunak",
}

local FEMALE_NAMES = {
	"gurleen kaur",
	"simran kaur",
	"priya patel",
	"anjali sharma",
	"sunita kumari",
	"pooja singh",
	"neha gupta",
	"kavita devi",
	"aishwarya rai",
	"deepika padukone",
	"mandeep kaur",
	"harleen kaur",
	"jasleen kaur",
	"manpreet kaur",
	"rajeshwari",
	"lakshmi narayan",
	"shreya ghosh",
	"meena kumari",
	"fatima begum",
	"aisha khan",
	"zara ali",
	"nadia hussain",
	"poopjeeta kaur",
	"bindia patel",
	"sapna kumari",
	"rekha sharma",
	"alba rafiq",
}

local MALE_MODELS = {
	"Male 01",
	"Male 03",
}

local FEMALE_MODELS = {
	"Female 05",
}

local function IsFemale(ply)
	local app = hg and hg.Appearance
	local cached = ply.CurAppearance
	if app and app.PlayerModels and cached and cached.AModel then
		if app.PlayerModels[2] and app.PlayerModels[2][cached.AModel] then return true end
		if app.PlayerModels[1] and app.PlayerModels[1][cached.AModel] then return false end
	end

	if isfunction(ThatPlyIsFemale) then
		local ok, result = pcall(ThatPlyIsFemale, ply)
		if ok then return result and true or false end
	end

	local model = string.lower(ply:GetModel() or "")
	return model:find("/f/", 1, true) ~= nil or model:find("female", 1, true) ~= nil
end

local function RandomName(gender)
	local names = gender == 2 and FEMALE_NAMES or MALE_NAMES
	return names[math.random(#names)]
end

local function RandomIndianModel(gender)
	local models = gender == 2 and FEMALE_MODELS or MALE_MODELS
	return models[math.random(#models)]
end

local function RandomClothKey(app, gender)
	local clothes = app and app.Clothes and app.Clothes[gender == 2 and 2 or 1]
	if not clothes then return "normal" end

	local keys = {}
	for key in pairs(clothes) do
		keys[#keys + 1] = key
	end

	return keys[math.random(#keys)] or "normal"
end

local function ApplyIndianAppearance(ply)
	if not IsValid(ply) then return end

	-- Reapplying after a fake/getup must not reroll the identity. The full
	-- appearance table (name, model, clothes, facemap) is cached and reused.
	local gender = tonumber(ply.HG_IndianGender)
	if not gender then
		gender = IsFemale(ply) and 2 or 1
		ply.HG_IndianGender = gender
	end

	local name = ply.HG_IndianName
	if not name or name == "" then
		name = RandomName(gender)
		ply.HG_IndianName = name
	end

	local modelKey = ply.HG_IndianModel
	if not modelKey then
		modelKey = RandomIndianModel(gender)
		ply.HG_IndianModel = modelKey
	end

	local app = hg.Appearance
	local sexIndex = gender == 2 and 2 or 1

	-- Use the full Z-City appearance pass (model, clothes submaterials,
	-- facemap, bodygroups) so Indian War players look like normal Z-City
	-- citizens. Only the chosen Indian face model, clothes and name are forced.
	if app and app.ForceApplyAppearance and app.PlayerModels and app.PlayerModels[sexIndex]
		and app.PlayerModels[sexIndex][modelKey] then
		local appearance = ply.HG_IndianAppearance
		if not istable(appearance) then
			appearance = {
				AModel = modelKey,
				AName = name,
				AColor = Color(135, 88, 56),
				AClothes = {
					main = RandomClothKey(app, gender),
					pants = RandomClothKey(app, gender),
					boots = RandomClothKey(app, gender),
				},
				AAttachments = {},
				ABodygroups = {},
				AFacemap = "Default",
			}
			ply.HG_IndianAppearance = appearance
		else
			-- Keep the cached clothes/facemap, but make sure the identity
			-- fields still match if something outside changed them.
			appearance.AModel = modelKey
			appearance.AName = name
			appearance.AColor = appearance.AColor or Color(135, 88, 56)
			appearance.AClothes = appearance.AClothes or {
				main = RandomClothKey(app, gender),
				pants = RandomClothKey(app, gender),
				boots = RandomClothKey(app, gender),
			}
			appearance.AAttachments = appearance.AAttachments or {}
			appearance.ABodygroups = appearance.ABodygroups or {}
			appearance.AFacemap = appearance.AFacemap or "Default"
		end

		local ok = pcall(app.ForceApplyAppearance, ply, appearance)
		if ok then
			ply:SetNWString("PlayerName", name)
			return
		end
	end

	-- Fallback if the appearance module is not loaded yet.
	local model = app and app.PlayerModels and app.PlayerModels[sexIndex]
		and app.PlayerModels[sexIndex][modelKey]
		and app.PlayerModels[sexIndex][modelKey].mdl
		or (gender == 2 and "models/zcity/f/female_07.mdl" or "models/zcity/m/male_01.mdl")
	ply:SetModel(model)
	ply:SetNWString("PlayerName", name)
	ply:SetPlayerColor(Vector(0.53, 0.35, 0.22))
end

hg = hg or {}
hg.ApplyIndianAppearance = ApplyIndianAppearance

function CLASS.Off(self)
	if CLIENT then return end
end

function CLASS.On(self)
	if CLIENT then return end
	ApplyIndianAppearance(self)
end

return CLASS
