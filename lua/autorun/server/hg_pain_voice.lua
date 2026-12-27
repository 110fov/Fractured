-- Pain voice cleanup + face trigger.
--
-- PM pain/grunt samples are one-shots but can outlive the state that caused
-- them (the player goes unconscious or dies while the clip is still playing).
-- Stop them immediately on those transitions and reject new pain sounds from
-- a downed/dead body.
--
-- Every vocal sound a player (or their fake ragdoll) makes is also sent to
-- nearby clients as HG_FaceSound, with what KIND of sound it is and how long
-- it lasts, so hg_pain_face_cl.lua can move the face to match: a scream
-- opens the mouth wide with the brows knitted, a cough squeezes the eyes
-- shut in bursts, a moan droops, speech chatters the jaw.

hg = hg or {}

util.AddNetworkString("HG_FaceSound")

-- kinds (must match hg_pain_face_cl.lua)
local KIND_PAIN, KIND_SCREAM, KIND_MOAN, KIND_COUGH, KIND_BREATH, KIND_SPEECH = 1, 2, 3, 4, 5, 6

-- never a voice, whatever folder it came from
local NOT_VOICE = {
	"footstep", "weapon", "physics/", "impact", "bullet", "flesh", "gore",
	"blood", "cloth", "foley", "shell", "gib", "break", "heart", "drip",
	"splat", "squish", "bone", "punch", "swing", "whoosh", "melee", "door",
	"items/", "ambient/levels", "music", "ui/", "buttons", "tinnitus",
	"land", "jump", "ricochet", "explode", "fire", "spray", "squirt", "water",
}

local KIND_WORDS = {
	{ KIND_SCREAM, { "scream", "yell", "shout", "agony", "shriek", "panic", "death", "die", "burn", "peak", "aaa" } },
	{ KIND_COUGH,  { "cough", "gurgle", "choke", "choki", "vomit", "drown", "gag", "spit", "throat" } },
	{ KIND_BREATH, { "breath", "wheeze", "gasp", "pant", "inhale", "exhale" } },
	{ KIND_MOAN,   { "moan", "groan", "whimper", "sob", "cry", "weep" } },
	{ KIND_PAIN,   { "pain", "hurt", "ouch", "grunt", "ugh", "mygut", "myarm", "myleg", "hit" } },
}

-- folders that only ever hold voices (phrases, pain packs, ...)
local VOICE_HINTS = {
	"vo/", "voice", "phrase", "/male/", "/female/", "male_", "female_",
	"/male", "/female", "npc/", "player/pl_", "armartery/", "legartery/",
	"neckslash/", "zcitysnd/",
}

local cache = {}

local function Classify(name, channel)
	if not name then return end
	local s = string.lower(tostring(name))
	local hit = cache[s]
	if hit ~= nil then return hit or nil end

	local kind = false
	local blocked = false
	for _, w in ipairs(NOT_VOICE) do
		if s:find(w, 1, true) then blocked = true break end
	end

	if not blocked then
		for _, entry in ipairs(KIND_WORDS) do
			for _, w in ipairs(entry[2]) do
				if s:find(w, 1, true) then kind = entry[1] break end
			end
			if kind then break end
		end
		if not kind then
			for _, w in ipairs(VOICE_HINTS) do
				if s:find(w, 1, true) then kind = KIND_SPEECH break end
			end
		end
	end

	cache[s] = kind
	if kind then return kind end
	-- unknown file on the voice channel: still a voice
	if not blocked and channel == CHAN_VOICE then return KIND_SPEECH end
end
hg.ClassifyVoiceSound = Classify

local function PainOwner(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	if hg.RagdollOwner then
		local owner = hg.RagdollOwner(ent)
		if IsValid(owner) and owner:IsPlayer() then return owner end
	end
end

local function Down(ply)
	local org = ply.organism
	if ply:Alive() and ply.hgPigeons then return false end
	return not ply:Alive() or (org and (org.otrub or org.incapacitated or org.alive == false))
end

-- Send one face event. Also usable by other scripts (hg.FaceSound).
-- soundName / loud / pitch are optional (Fractured): with them, clients open
-- the jaw from the file's real loudness, scaled by how loud it was emitted.
function hg.FaceSound(ply, kind, duration, intensity, ent, soundName, loud, pitch)
	if not IsValid(ply) then return end
	local pos = IsValid(ent) and ent:GetPos() or ply:GetPos()
	net.Start("HG_FaceSound", true)
	net.WriteEntity(ply)
	net.WriteUInt(kind or KIND_PAIN, 3)
	net.WriteUInt(math.Clamp(math.floor((duration or 0.8) * 100), 1, 1000), 10)
	net.WriteUInt(math.Clamp(math.floor((intensity or 0.7) * 255), 0, 255), 8)
	net.WriteString(isstring(soundName) and #soundName < 200 and soundName or "")
	net.WriteUInt(math.Clamp(math.floor((loud or intensity or 0.7) * 255), 0, 255), 8)
	net.WriteUInt(math.Clamp(math.floor(pitch or 100), 1, 255), 8)
	net.SendPVS(pos)
end

-- how loud a sound was emitted: volume x sound level (dB). 60 dB murmur ->
-- ~0.5, 75 dB normal voice -> ~0.72, 90+ dB scream -> 1
local function Loudness(data)
	local lvl = tonumber(data.SoundLevel) or 75
	local f = math.Clamp(0.45 + (lvl - 55) / 40 * 0.55, 0.3, 1)
	return math.Clamp((tonumber(data.Volume) or 1) * f, 0.2, 1)
end

local pending = {}

hook.Add("EntityEmitSound", "HG_PainVoice", function(data)
	local ent = data.Entity
	if not IsValid(ent) then return end
	if not (ent:IsPlayer() or ent:GetClass() == "prop_ragdoll") then return end

	local kind = Classify(data.SoundName, data.Channel)
	if not kind then return end

	local ply = PainOwner(ent)
	if not IsValid(ply) then return end

	if Down(ply) and kind ~= KIND_BREATH and kind ~= KIND_COUGH then
		-- Do not let a dead/unconscious body start another pain line.
		if kind == KIND_PAIN or kind == KIND_SCREAM or kind == KIND_MOAN then return false end
		return
	end

	local duration = 0.8
	local d = SoundDuration and SoundDuration(data.SoundName)
	if d and d > 0.05 then duration = math.Clamp(d / ((data.Pitch or 100) / 100), 0.2, 8) end

	local org = ply.organism
	local intensity = 0.7
	if org then intensity = math.Clamp(0.5 + (org.pain or 0) / 160, 0.5, 1) end
	if kind == KIND_SCREAM then intensity = math.max(intensity, 0.9) end
	intensity = intensity * math.Clamp(data.Volume or 1, 0.4, 1)

	-- EntityEmitSound can run several times for one sound (hooks returning
	-- true re-emit); one event per player per tick is plenty.
	local key = ply:EntIndex()
	if pending[key] == CurTime() then return end
	pending[key] = CurTime()

	local loud = Loudness(data)
	if kind == KIND_SCREAM then loud = math.max(loud, 0.85) end
	hg.FaceSound(ply, kind, duration, intensity, ent, data.SoundName, loud, data.Pitch)
end)

-- Pain level and consciousness for everyone else's face (the organism table
-- is only sent to its owner). Throttled; only writes when it changes.
timer.Create("HG_FacePainNW", 0.4, 0, function()
	for _, ply in ipairs(player.GetAll()) do
		local org = ply.organism
		local pain = 0
		local fear = 0
		local out = false
		if org and ply:Alive() then
			pain = math.Clamp((org.pain or 0) / 100, 0, 1)
			out = (org.otrub or org.incapacitated) and true or false
			local blood = org.blood or 5000
			fear = math.Clamp((4500 - blood) / 2000, 0, 1)
			-- scared out of their mind (homigrad/fake/sv_physgun_panic.lua)
			if (ply.hgTerror or 0) > CurTime() then fear = 1 end
		end
		pain = math.Round(pain, 2)
		fear = math.Round(fear, 2)
		if math.abs(ply:GetNWFloat("HG_FacePain", 0) - pain) >= 0.04 then ply:SetNWFloat("HG_FacePain", pain) end
		if math.abs(ply:GetNWFloat("HG_FaceFear", 0) - fear) >= 0.04 then ply:SetNWFloat("HG_FaceFear", fear) end
		if ply:GetNWBool("HG_FaceOut", false) ~= out then ply:SetNWBool("HG_FaceOut", out) end
		-- broken / dislocated jaw shows on the face (hg_pain_face_cl). Only
		-- updated while alive, so the corpse's death face still knows.
		if org and ply:Alive() then
			local jaw = (org.jaw == 1 or org.jawdislocation) and true or false
			if ply:GetNWBool("HG_JawBroken", false) ~= jaw then ply:SetNWBool("HG_JawBroken", jaw) end
		end
	end
end)

local function StopPain(ply)
	if not IsValid(ply) then return end

	-- Stop the current voice/pain channel.
	pcall(function() ply:StopSounds() end)
	local rag = ply.FakeRagdoll
	if not IsValid(rag) and ply.GetNWEntity then rag = ply:GetNWEntity("FakeRagdoll") end
	if IsValid(rag) then pcall(function() rag:StopSounds() end) end
end

hook.Add("PlayerDeath", "HG_PainVoiceStop", function(ply)
	StopPain(ply)
	ply:SetNWFloat("HG_DeathTime", CurTime())
end)

hook.Add("HG_OnOtrub", "HG_PainVoiceStop", function(ply)
	StopPain(ply)
end)

hook.Add("HG_SeizureStart", "HG_PainVoiceStop", function(ply)
	StopPain(ply)
end)

hook.Add("PlayerSpawn", "HG_PainVoiceStop", function(ply)
	if IsValid(ply) then
		ply.hgInjuryThoughtNext = 0
		ply:SetNWFloat("HG_FacePain", 0)
		ply:SetNWFloat("HG_FaceFear", 0)
		ply:SetNWBool("HG_FaceOut", false)
		ply:SetNWBool("HG_JawBroken", false)
	end
end)

-- mouth_test [volume 0.1-1] [level 60-100]: emit a stock pain line from your
-- own player to check the jaw follows loudness (watch in third person or ask
-- someone else to look). Defaults: volume 1, level 75.
concommand.Add("mouth_test", function(ply, _, args)
	if not IsValid(ply) or not ply:Alive() then return end
	if not game.SinglePlayer() and not ply:IsAdmin() then return end
	local vol = math.Clamp(tonumber(args[1]) or 1, 0.1, 1)
	local lvl = math.Clamp(tonumber(args[2]) or 75, 60, 100)
	local lines = { "vo/npc/male01/pain07.wav", "vo/npc/male01/pain08.wav", "vo/npc/male01/help01.wav", "vo/npc/male01/runforyourlife01.wav" }
	local snd = lines[math.random(#lines)]
	local body = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
	body:EmitSound(snd, lvl, 100, vol, CHAN_VOICE)
	ply:ChatPrint(string.format("[mouth_test] %s  volume %.2f  level %d", snd, vol, lvl))
end)

-- jaw_test [0|1]: break (or heal) your own jaw to check the broken-jaw face
concommand.Add("jaw_test", function(ply, _, args)
	if not IsValid(ply) or not ply:Alive() or not ply.organism then return end
	if not game.SinglePlayer() and not ply:IsAdmin() then return end
	local on = args[1] ~= "0"
	ply.organism.jaw = on and 1 or 0
	ply.organism.jawdislocation = nil
	ply:SetNWBool("HG_JawBroken", on)
	ply:ChatPrint("[jaw_test] jaw " .. (on and "broken" or "healed"))
end)
