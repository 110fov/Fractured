-- The scream of somebody on fire, or hanging in the air on a physgun
-- (homigrad/fake/sv_physgun_panic.lua).
--
-- One voice, one line at a time: the next starts when the last is over. (Two
-- files used to do this side by side, the looping *_burning.mp3 and a
-- death_burn* line on every burn, and both could be heard at once.)
-- Everything else the mouth could do waits meanwhile (hgVoiceBusy), and it all
-- stops when the fire is out, under water, passing out, dying or a cut throat.
--
-- hg_burn_scream 0/1    hg_burn_scream_volume 0.1-1
-- hg_burn_scream_test [female|male]   admins: five seconds of it

hg = hg or {}

-- how long each really is, in seconds: SoundDuration is wrong for mp3s
local FEMALE, MALE = "zcitysnd/female/burn/death_burn%d.mp3", "zcitysnd/male/burn/death_burn%d.mp3"
local LINES = { female = { { "female_burning.mp3", 4.83 } }, male = { { "male_burning.mp3", 55.27 } } }
for i, len in ipairs({ 9.12, 8.88, 6.66, 8.46, 7.37, 6.74, 8.72, 7.71, 4.31, 4.47 }) do
	table.insert(LINES.female, { string.format(FEMALE, i), len })
end
for i, len in ipairs({ 19.2, 8.44, 6.5, 5.72, 5.85, 5.83, 5.04, 5.15, 7.03, 16.64, 11.81, 9.48, 7.11, 6.95 }) do
	table.insert(LINES.male, { string.format(MALE, i), len })
end
local LENGTH = {}
for _, set in pairs(LINES) do
	for _, line in ipairs(set) do
		util.PrecacheSound(line[1])
		LENGTH[line[1]] = line[2]
	end
end

local cvOn = CreateConVar("hg_burn_scream", "1", FCVAR_ARCHIVE, "Burning players scream", 0, 1)
local cvVolume = CreateConVar("hg_burn_scream_volume", "0.6", FCVAR_ARCHIVE, "How loud burning players scream", 0.1, 1)

local screaming = {} -- [ply] = { patch, ends, body }

local function Female(ply)
	if ThatPlyIsFemale then
		local ok, res = pcall(ThatPlyIsFemale, ply)
		if ok and res ~= nil then return res == true end
	end
	return string.find(string.lower(ply:GetModel() or ""), "female", 1, true) ~= nil
end

local function Mute(ply)
	if not ply:Alive() then return true end
	local org = ply.organism
	if not org or org.otrub or org.incapacitated or org.canmove == false or org.alive == false or org.hgNeckSlashActive then return true end
	if ply.ZC_Neck or ply:GetNWBool("ZC_NeckActive", false) then return true end
	local body = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
	return body:WaterLevel() >= 3
end

local function Reason(ply)
	if (ply.hgTerrorScream or 0) > CurTime() then return "terror" end
	local rag = ply.FakeRagdoll
	if ply:IsOnFire() or (IsValid(rag) and rag:IsOnFire()) then return "fire" end
end

local function Stop(ply, fade)
	local s = screaming[ply]
	if not s then return end
	screaming[ply] = nil
	if s.patch then
		if fade and s.patch:IsPlaying() then s.patch:FadeOut(fade) else s.patch:Stop() end
	end
	if IsValid(ply) then
		if (ply.hgVoiceBusy or 0) <= CurTime() + 0.8 then ply.hgVoiceBusy = nil end
		if hg.FaceSound and ply:Alive() then hg.FaceSound(ply, 2, 0.1, 0.4) end
	end
end

local function Line(ply, why)
	local set = Female(ply) and LINES.female or LINES.male
	-- the long takes are for burning, not for dangling in the air
	local pick
	for _ = 1, 8 do
		pick = set[math.random(#set)]
		if pick[1] ~= ply.hgBurnLast and (why == "fire" or pick[2] < 10) then break end
	end
	ply.hgBurnLast = pick[1]
	-- classes with a voice of their own (playerclass/classes)
	local who, own = hook.Run("HG_ReplaceBurnPhrase", ply, pick[1])
	local name = who ~= nil and isstring(own) and own or pick[1]
	local len = LENGTH[name]
	if not len then
		len = SoundDuration(name) or 0
		if len < 0.5 then len = 3 end
	end
	return name, len
end

local function Speak(ply, s, why)
	if s.patch then s.patch:Stop() end
	local name, len = Line(ply, why)
	local pitch, vol = math.random(97, 103), cvVolume:GetFloat()
	s.patch = CreateSound(ply, name)
	s.patch:SetSoundLevel(78)
	s.patch:PlayEx(vol, pitch)
	s.ends = CurTime() + len * 100 / pitch + 0.1
	s.name, s.vol, s.pitch = name, vol, pitch
	if hg.FaceSound then hg.FaceSound(ply, 2, len, 1, nil, name, 1, pitch) end
end

timer.Create("HG_BurnScream", 0.1, 0, function()
	local on, now = cvOn:GetBool(), CurTime()
	for _, ply in player.Iterator() do
		local why = on and not Mute(ply) and Reason(ply)
		local s = screaming[ply]
		if not why then
			if s then Stop(ply, ply:Alive() and not Mute(ply) and 0.35 or nil) end
			continue
		end
		if not s then
			s = {}
			screaming[ply] = s
			-- whatever they were shouting is over
			if hg.StopVoice then hg.StopVoice(ply) end
			local body = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply) or ply
			if IsValid(body) and ply.lastPhr then body:StopSound(ply.lastPhr) end
		end
		if now >= (s.ends or 0) then Speak(ply, s, why) end
		ply.hgVoiceBusy = math.max(ply.hgVoiceBusy or 0, now + 0.35)
		ply.phrCld = math.max(ply.phrCld or 0, now + 0.5)
	end
	for ply in pairs(screaming) do
		if not IsValid(ply) then screaming[ply] = nil end
	end
end)

function hg.IsBurnScreaming(ply) return screaming[ply] ~= nil end

hook.Add("PlayerDeath", "HG_BurnScream", function(ply) Stop(ply) end)
hook.Add("HG_OnOtrub", "HG_BurnScream", function(ply) Stop(ply) end)
hook.Add("PlayerSpawn", "HG_BurnScream", function(ply) if not OverrideSpawn then Stop(ply) ply.hgTerrorScream = nil end end)
hook.Add("PlayerDisconnected", "HG_BurnScream", function(ply) Stop(ply) end)

concommand.Add("hg_burn_scream_test", function(ply, _, args)
	if not IsValid(ply) or not ply:IsAdmin() then return end
	ply.hgTerrorScream = CurTime() + 5
end)
