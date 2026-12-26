-- Female burning scream.
-- Uses plain EmitSound (re-emitted while the fire continues) instead of a
-- server sound patch, so it is audible on every server build. Stops on death,
-- unconsciousness, or when the fire goes out.

local SOUND = "female_burning.mp3"
local CHECK_RATE = 0.2
local REPLAY_TIME = 2.5

if SERVER then
	resource.AddFile("sound/" .. SOUND)
	util.PrecacheSound(SOUND)
end

local cvEnabled = CreateConVar("hg_female_burn_sound", "1", FCVAR_ARCHIVE, "Play the female burning scream", 0, 1)
local cvVolume = CreateConVar("hg_female_burn_volume", "0.35", FCVAR_ARCHIVE, "Female burning scream volume", 0.1, 1)

local function IsFemale(ply)
	if not IsValid(ply) then return false end
	if ThatPlyIsFemale then
		local ok, res = pcall(ThatPlyIsFemale, ply)
		if ok and res == true then return true end
	end
	return string.find(string.lower(ply:GetModel() or ""), "female", 1, true) ~= nil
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
	-- A faked body transfers the fire to its ragdoll; follow that too.
	local rag = ply.FakeRagdoll
	return IsValid(rag) and rag:IsOnFire()
end

local function Stop(ply)
	if not IsValid(ply) then return end
	if ply.hgFemaleBurnActive then
		ply:StopSound(SOUND)
		ply.hgFemaleBurnActive = nil
	end
	ply.hgFemaleBurnNext = nil
end

local function Play(ply, volume)
	ply:EmitSound(SOUND, 70, math.random(96, 104), math.min(volume, 0.4), CHAN_AUTO)
end

local function Drive(ply)
	local now = CurTime()
	if not ply.hgFemaleBurnActive then
		ply.hgFemaleBurnActive = true
		ply.hgFemaleBurnNext = now + REPLAY_TIME
		Play(ply, cvVolume:GetFloat())
		print("[fire] female burning scream started for " .. ply:Name())
		return
	end
	if now >= (ply.hgFemaleBurnNext or 0) then
		ply.hgFemaleBurnNext = now + REPLAY_TIME
		Play(ply, cvVolume:GetFloat())
	end
end

timer.Create("HG_FemaleBurnSound", CHECK_RATE, 0, function()
	if not cvEnabled:GetBool() then
		for _, ply in ipairs(player.GetAll()) do Stop(ply) end
		return
	end

	for _, ply in ipairs(player.GetAll()) do
		if not IsValid(ply) then continue end

		if not ply:Alive()
			or IsUnconscious(ply)
			or not IsFemale(ply)
			or not IsBurning(ply) then
			Stop(ply)
			continue
		end

		Drive(ply)
	end
end)

hook.Add("PlayerDeath", "HG_FemaleBurnSoundStop", function(ply)
	Stop(ply)
end)

hook.Add("PlayerSpawn", "HG_FemaleBurnSoundReset", function(ply)
	Stop(ply)
end)

concommand.Add("female_burn_test", function(ply)
	if not IsValid(ply) then return end
	Play(ply, 0.8)
	ply:ChatPrint("[fire] female burn sound test")
end)

print("[fire] female burning sound v2 loaded")
