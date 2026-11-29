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
	local phraseFaces = setmetatable({}, { __mode = "k" })

	local function StopPhraseFor(ent)
		if not IsValid(ent) then return end
		local channel = phraseChannels[ent]
		if IsValid(channel) then channel:Stop() end
		phraseChannels[ent] = nil

		local face = phraseFaces[ent]
		if face then
			for _, id in ipairs(face.flexes or {}) do
				pcall(ent.SetFlexWeight, ent, id, 0)
			end
			pcall(ent.SetFlexScale, ent, 1.45)
			phraseFaces[ent] = nil
		end
	end

	local function FaceFlexes(ent)
		local ids = {}
		if not IsValid(ent) then return ids end
		local ok, count = pcall(ent.GetFlexNum, ent)
		if not ok or not isnumber(count) then return ids end
		for i = 0, count - 1 do
			local name = ent.GetFlexName and ent:GetFlexName(i)
			name = isstring(name) and string.lower(name) or ""
			if name:find("jaw", 1, true) or name:find("mouth", 1, true)
				or name:find("chin", 1, true) or name:find("lip", 1, true)
				or name:find("open", 1, true) then
				ids[#ids + 1] = i
			end
		end
		return ids
	end

	local function StartFaceAnim(ent, channel)
		if not IsValid(ent) then return end
		local length = 0
		if IsValid(channel) and channel.GetLength then
			local ok, len = pcall(channel.GetLength, channel)
			if ok then length = tonumber(len) or 0 end
		end
		if length <= 0 then
			local ok, dur = pcall(SoundDuration, path)
			length = ok and tonumber(dur) or 0
		end
		if length <= 0 then length = 3 end

		phraseFaces[ent] = {
			channel = channel,
			untilTime = CurTime() + math.max(length, 0.5) + 0.15,
			flexes = FaceFlexes(ent),
			phase = math.Rand(0, math.pi * 2),
		}

		pcall(ent.SetFlexScale, ent, 1.45)
		if ent:IsPlayer() and ent.AnimRestartGesture and ACT_GMOD_IN_CHAT then
			pcall(ent.AnimRestartGesture, ent, GESTURE_SLOT_VCD, ACT_GMOD_IN_CHAT, true)
		end
	end

	hook.Add("Think", "HG_IndianPhraseFaceAnim", function()
		if next(phraseFaces) == nil then return end
		local now = CurTime()
		for ent, data in pairs(phraseFaces) do
			if not IsValid(ent) or now >= data.untilTime then
				if IsValid(ent) then
					for _, id in ipairs(data.flexes) do
						pcall(ent.SetFlexWeight, ent, id, 0)
					end
					pcall(ent.SetFlexScale, ent, 1.45)
					if ent:IsPlayer() and ent.AnimRestartGesture and ACT_GMOD_IN_CHAT then
						pcall(ent.AnimRestartGesture, ent, GESTURE_SLOT_VCD, ACT_GMOD_IN_CHAT, true)
					end
				end
				phraseFaces[ent] = nil
			else
				local level = 0
				if IsValid(data.channel) and data.channel.GetLevel then
					local ok, l, r = pcall(data.channel.GetLevel, data.channel)
					if ok then level = ((tonumber(l) or 0) + (tonumber(r) or 0)) * 0.5 end
				end

				-- Follow the actual audio level; fall back to a fast lip flap if
				-- the decoder reports silence for this channel.
				local mouth = math.Clamp(0.10 + level * 3.2
					+ math.abs(math.sin(now * 16 + data.phase)) * 0.22, 0, 1)
				for _, id in ipairs(data.flexes) do
					pcall(ent.SetFlexWeight, ent, id, mouth)
				end
				pcall(ent.SetFlexScale, ent, 1.45)

				local yaw = ent.LookupPoseParameter and ent:LookupPoseParameter("head_yaw")
				if yaw and yaw >= 0 then
					pcall(ent.SetPoseParameter, ent, yaw, math.sin(now * 2.7 + data.phase) * 12)
				end
				local pitch = ent.LookupPoseParameter and ent:LookupPoseParameter("head_pitch")
				if pitch and pitch >= 0 then
					pcall(ent.SetPoseParameter, ent, pitch, math.sin(now * 4.2 + data.phase) * 4)
				end
			end
		end
	end)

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
			StartFaceAnim(ent, channel)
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

	print("[indian_war] phrase audio/face v3 loaded")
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

	-- Exaggerated facial features are part of the Indian War caricature.
	-- Reapply here because appearance resets can overwrite the scale.
	if ply.SetFlexScale then pcall(ply.SetFlexScale, ply, 1.45) end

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
			if ply.SetFlexScale then pcall(ply.SetFlexScale, ply, 1.45) end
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
	if ply.SetFlexScale then pcall(ply.SetFlexScale, ply, 1.45) end
end

hg = hg or {}
hg.ApplyIndianAppearance = ApplyIndianAppearance

function CLASS.Off(self)
	if CLIENT then return end
end

function CLASS.On(self)
	if CLIENT then
		if IsValid(self) and self.SetFlexScale then pcall(self.SetFlexScale, self, 1.45) end
		return
	end
	ApplyIndianAppearance(self)
end

return CLASS

