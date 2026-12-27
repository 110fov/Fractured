-- Male burning scream.
-- Plain EmitSound (the supplied clip is long) with a hard stop on death,
-- unconsciousness, or when the fire goes out.

local SOUND = "male_burning.mp3"
local CHECK_RATE = 0.2

if SERVER then
	resource.AddFile("sound/" .. SOUND)
	util.PrecacheSound(SOUND)
end

local cvEnabled = CreateConVar("hg_male_burn_sound", "1", FCVAR_ARCHIVE, "Play the male burning scream", 0, 1)
local cvVolume = CreateConVar("hg_male_burn_volume", "0.35", FCVAR_ARCHIVE, "Male burning scream volume", 0.1, 1)

local function IsFemale(ply)
	if not IsValid(ply) then return false end
	if ThatPlyIsFemale then
		local ok, res = pcall(ThatPlyIsFemale, ply)
		if ok and res == true then return true end
	end
	return string.find(string.lower(ply:GetModel() or ""), "female", 1, true) ~= nil
end

local function IsMale(ply)
	return not IsFemale(ply)
end

local function IsUnconscious(ply)
	local org = ply.organism
	if not org then return false end
	return org.otrub == true
		or org.incapacitated == true
		or org.canmove == false
		or org.alive == false
end

local function IsBurning(ply)
	if ply:IsOnFire() then return true end
	local rag = ply.FakeRagdoll
	return IsValid(rag) and rag:IsOnFire()
end

local function Stop(ply)
	if not IsValid(ply) then return end
	if ply.hgMaleBurnActive then
		ply:StopSound(SOUND)
		ply.hgMaleBurnActive = nil
	end
end

local function Play(ply, volume)
	ply:EmitSound(SOUND, 70, math.random(96, 104), math.min(volume, 0.4), CHAN_AUTO)
end

timer.Create("HG_MaleBurnSound", CHECK_RATE, 0, function()
	if not cvEnabled:GetBool() then
		for _, ply in ipairs(player.GetAll()) do Stop(ply) end
		return
	end

	for _, ply in ipairs(player.GetAll()) do
		if not IsValid(ply) then continue end

		if not ply:Alive()
			or IsUnconscious(ply)
			or not IsMale(ply)
			or not IsBurning(ply) then
			Stop(ply)
			continue
		end

		if not ply.hgMaleBurnActive then
			ply.hgMaleBurnActive = true
			Play(ply, cvVolume:GetFloat())
			print("[fire] male burning scream started for " .. ply:Name())
		end
	end
end)

hook.Add("PlayerDeath", "HG_MaleBurnSoundStop", function(ply)
	Stop(ply)
end)

hook.Add("PlayerSpawn", "HG_MaleBurnSoundReset", function(ply)
	Stop(ply)
end)

concommand.Add("male_burn_test", function(ply)
	if not IsValid(ply) then return end
	Play(ply, 0.8)
	ply:ChatPrint("[fire] male burn sound test")
end)

print("[fire] male burning sound v2 loaded")
