-- Fractured: a volume and a mute for every kind of sound (settings, Sound).
--
-- hg.SoundKind(name, chan, ent)  which kind a sound belongs to, nil = none of them
-- hg.SoundGain(kind)             client: how loud that kind is for you, 0..1
--
-- What the client plays itself is turned down right here. What the server plays goes out
-- to each listener at their own volume (sv_wallmuffle.lua), so everyone tells the server
-- which kinds they have turned down; at full volume nothing is sent and nothing is checked.
if SERVER then AddCSLuaFile() end

hg = hg or {}

-- key, title, description, in the order of the menu
hg.SoundKinds = {
	{"all",    "Everything",             "All of the sounds below at once."},
	{"music",  "Music",                  "Round music, themes and the music of the modes."},
	{"menu",   "Menu music",             "The songs of the main menu, the settings and the end of the round."},
	{"ui",     "Buttons and clicks",     "The sounds of the menus themselves."},
	{"talk",   "Voice chat",             "How loud other players talk."},
	{"voice",  "Screams and voices",     "Screams, moans, phrases and everything else that comes from a throat."},
	{"breath", "Breathing",              "Panting and gasping, yours and that of others."},
	{"heart",  "Heartbeat",              "Your own heart when it goes wrong."},
	{"ring",   "Ringing ears",           "The ringing after a bang or a blow to the head."},
	{"guns",   "Gunshots",               "Shots, reloads and bullets going by."},
	{"boom",   "Explosions",             "Grenades, bombs and what falls down after."},
	{"hits",   "Blows and wounds",       "Punches, kicks, blades, breaking bones and blood."},
	{"steps",  "Footsteps",              "Everybody's steps, and yours."},
	{"cars",   "Vehicles",               "Engines, tyres and horns."},
	{"things", "Doors and objects",      "Doors, and things that are thrown, dropped or broken."},
	{"amb",    "Surroundings",           "Wind, rain, fire and the rest of the map."},
}

local find, lower, IsValid = string.find, string.lower, IsValid

-- the first line that fits decides
local WORDS = {
	{"ring",   "tinnitus", "headhit", "ear_ring", "earring", "execution_static"},
	{"heart",  "/heartbeat", "^heartbeat", "heart_beat", "flatline"},
	{"music",  "^music", "/music", "_ost/", "dyna_music", "_theme", "theme_", "soundtrack", "stinger", "roundend", "roundwin", "round_start", "hns_", "overstim", "^mw_intro", "zbattle/criresp", "zbattle/briefing"},
	{"cars",   "^glide/", "^vehicles/", "^simulated_vehicles", "^gtav/", "^simfphys", "engine_", "thrusters", "^gredwitch"},
	{"breath", "breath", "exhaust", "gasp", "panting", "cough", "choke", "wheez", "agonal", "vomit", "suffocation"},
	{"boom",   "explo", "/bomb", "bombfalling", "detonat", "^ied/", "blast", "debris", "splode", "wtfboom", "mortar_strike", "firework"},
	{"steps",  "footstep", "player/pl_", "/step", "npc_step"},
	{"voice",  "^vo/", "/vo/", "scream", "/pain", "pain/", "moan", "laugh", "voice", "vocal", "^npc/.*/idle", "^npc/.*alert", "^npc/.*/die", "death", "phrase", "radiovoice", "mercenary", "specops", "national_guard", "rebelinc", "_burning", "_falling", "^cry", "mygut", "whisper", "mumbling", "^hallucination", "/dialogue/", "radio/ghetto", "^n51/", "zbattle/furry", "mewo", "^s_crush"},
	{"hits",   "flesh", "bone", "blood", "gore", "gib", "slash", "stab", "swing", "punch", "kick", "bodyimpact", "body_medium", "body_soft", "neckslash", "armartery", "melee", "knife", "swoosh", "whoosh", "crowbar", "headshot", "decap", "organ", "_cut", "cut_", "/cut", "shovel", "sledgehit", "hammerhit", "axehit", "cinderhit", "neck_snap", "drillhit", "parry", "grapple/hard", "needleprick"},
	{"guns",   "^weapons", "^pwb", "^arc9", "^m9", "^zcitysnd", "bullet", "ricochet", "nearmiss", "fly_?by", "gunsounds", "homigrad/weapons", "gunshot", "gunfire", "reload", "magout", "magin", "boltback", "boltcycle", "_fp%.", "_tp%.", "_dist%.", "supp?ressed", "supp?ressor", "tumbera", "shell%-insert", "beretta", "asval", "ez_weapons", "sounds_zcity", "tazer", "silencedshot"},
	{"amb",    "^ambient", "^amb/", "wind", "rain", "thunder", "lightning", "fire_", "^fire", "policesiren", "_heli"},
	{"things", "^physics", "^doors", "door", "impact", "drop", "glass", "wood", "metal", "^items", "^buttons", "cloth"},
}
local cache = {}
local function ByName(name)
	local kind = cache[name]
	if kind ~= nil then return kind end
	local n = lower(name)
	n = string.gsub(n, "\\", "/")
	n = string.gsub(n, "^[%*#@<>%^%)%(}%$!%?&~`%+]+", "")
	n = string.gsub(n, "^sound/", "")
	kind = false
	for i = 1, #WORDS do
		local w = WORDS[i]
		for k = 2, #w do
			if find(n, w[k]) then kind = w[1] break end
		end
		if kind then break end
	end
	-- soldiers, police and the like mostly talk
	if not kind and find(n, "^npc/") then kind = "voice" end
	cache[name] = kind
	return kind
end

function hg.SoundKind(name, chan, ent)
	local kind = name and ByName(name) or nil
	if kind == "guns" and IsValid(ent) then
		-- the same folder holds the sounds of clubs and blades
		local wep = ent:IsWeapon() and ent or ent:IsPlayer() and ent:GetActiveWeapon()
		if IsValid(wep) and (wep.ismelee or wep.ismelee2 or wep:GetClass() == "weapon_hands_sh") then return "hits" end
	end
	if kind then return kind end
	if chan == CHAN_VOICE then return "voice" end
end

if SERVER then
	util.AddNetworkString("frac_audio")
	-- [player] = {kind = 0..1}, only of those who turned something down
	hg.SoundGains = hg.SoundGains or {}
	local known = {}
	for _, k in ipairs(hg.SoundKinds) do known[k[1]] = true end

	net.Receive("frac_audio", function(_, ply)
		if (ply.hgAudioAt or 0) > CurTime() then return end
		ply.hgAudioAt = CurTime() + 0.2
		local n, t = net.ReadUInt(5), nil
		for _ = 1, math.min(n, #hg.SoundKinds) do
			local k = hg.SoundKinds[net.ReadUInt(5)]
			local v = net.ReadUInt(7)
			if k and known[k[1]] then
				t = t or {}
				t[k[1]] = math.Clamp(v / 100, 0, 1)
			end
		end
		hg.SoundGains[ply] = t
	end)
	hook.Add("PlayerDisconnected", "frac_audio", function(ply) hg.SoundGains[ply] = nil end)
	return
end

---------------------------------------------------------------------------
-- Client: the settings
---------------------------------------------------------------------------
local vol, mute, gains = {}, {}, {}
local Changed

for i, k in ipairs(hg.SoundKinds) do
	local id = k[1]
	vol[id] = CreateClientConVar("hg_vol_" .. id, "1", true, false, k[2] .. ": how loud, 0 to 1", 0, 1)
	mute[id] = CreateClientConVar("hg_mute_" .. id, "0", true, false, k[2] .. ": not at all", 0, 1)
	cvars.AddChangeCallback("hg_vol_" .. id, function() Changed() end, "frac_audio")
	cvars.AddChangeCallback("hg_mute_" .. id, function() Changed() end, "frac_audio")
end

local listed
local function Register()
	if listed then return true end
	if not (hg.settings and hg.settings.Add) then return false end
	listed = true
	for i, k in ipairs(hg.SoundKinds) do
		hg.settings:Add({category = "Sound", convar = "hg_vol_" .. k[1], title = k[2], desc = k[3], type = "volume", mute = "hg_mute_" .. k[1],
			min = 0, max = 1, decimals = 2, order = 100 + i, group = "How loud"})
	end
	return true
end
if not Register() then
	hook.Add("InitPostEntity", "frac_audio_menu", function() Register() end)
	timer.Simple(2, Register)
end

local function Refresh()
	local all = mute.all:GetBool() and 0 or vol.all:GetFloat()
	for _, k in ipairs(hg.SoundKinds) do
		local id = k[1]
		gains[id] = id == "all" and all or all * (mute[id]:GetBool() and 0 or vol[id]:GetFloat())
	end
end
Refresh()

function hg.SoundGain(kind)
	return kind and gains[kind] or gains.all or 1
end
local Gain = hg.SoundGain

local function Send()
	if not IsValid(LocalPlayer()) then return end
	local out = {}
	for i, k in ipairs(hg.SoundKinds) do
		local v = math.Round((gains[k[1]] or 1) * 100)
		if v < 100 then out[#out + 1] = {i, v} end
	end
	if #out == 0 and not hg.AudioTold then return end
	hg.AudioTold = true
	net.Start("frac_audio")
	net.WriteUInt(#out, 5)
	for _, o in ipairs(out) do
		net.WriteUInt(o[1], 5)
		net.WriteUInt(o[2], 7)
	end
	net.SendToServer()
end
hook.Add("InitPostEntity", "frac_audio", function() timer.Simple(3, Send) end)

---------------------------------------------------------------------------
-- Streams: music, menu songs
---------------------------------------------------------------------------
hg.AudioStreams = hg.AudioStreams or setmetatable({}, {__mode = "k"}) -- stream -> {kind, volume it asked for}
local streams = hg.AudioStreams
local meta = FindMetaTable("IGModAudioChannel")

local function StreamGain(chan, s)
	local M = hg.settingsUI and hg.settingsUI.Music
	if M and M.ours and M.ours[chan] then return Gain("menu") end
	return Gain(s.kind)
end

if meta and not meta.FracMixSetVolume then
	meta.FracMixSetVolume, meta.FracMixGetVolume = meta.SetVolume, meta.GetVolume
	meta.SetVolume = function(self, v)
		local s = hg.AudioStreams[self]
		if not s then return meta.FracMixSetVolume(self, v) end
		s.vol = v
		return meta.FracMixSetVolume(self, v * hg.AudioStreamGain(self, s))
	end
	meta.GetVolume = function(self)
		local s = hg.AudioStreams[self]
		return s and s.vol or meta.FracMixGetVolume(self)
	end
end
hg.AudioStreamGain = StreamGain

function hg.AudioTrackStream(chan, path)
	if not IsValid(chan) or streams[chan] then return end
	local ok, is3d = pcall(chan.Is3D, chan)
	local kind = hg.SoundKind(path or "")
	-- a stream in the world is a radio or an effect; one without a place is music unless its name says otherwise
	if ok and is3d then if not kind then return end
	elseif not kind or kind == "guns" or kind == "things" then kind = "music" end
	local s = {kind = kind, vol = meta.FracMixGetVolume(chan)}
	streams[chan] = s
	meta.FracMixSetVolume(chan, s.vol * StreamGain(chan, s))
end

if not sound.FracMixPlayFile then
	sound.FracMixPlayFile, sound.FracMixPlayURL = sound.PlayFile, sound.PlayURL
	sound.PlayFile = function(path, flags, cb, ...)
		return sound.FracMixPlayFile(path, flags, function(chan, ...)
			hg.AudioTrackStream(chan, path)
			if cb then return cb(chan, ...) end
		end, ...)
	end
	sound.PlayURL = function(url, flags, cb, ...)
		return sound.FracMixPlayURL(url, flags, function(chan, ...)
			hg.AudioTrackStream(chan, "music/url")
			if cb then return cb(chan, ...) end
		end, ...)
	end
end

---------------------------------------------------------------------------
-- Loops made with CreateSound
---------------------------------------------------------------------------
hg.AudioLoops = hg.AudioLoops or setmetatable({}, {__mode = "k"}) -- patch -> {kind, volume it asked for}
local patch = FindMetaTable("CSoundPatch")
if patch and not patch.FracMixPlay then
	patch.FracMixPlay, patch.FracMixPlayEx, patch.FracMixVolume = patch.Play, patch.PlayEx, patch.ChangeVolume
	patch.Play = function(self)
		local s = hg.AudioLoops[self]
		if not s then return patch.FracMixPlay(self) end
		s.vol = 1
		local g = hg.SoundGain(s.kind)
		if g >= 1 then return patch.FracMixPlay(self) end
		return patch.FracMixPlayEx(self, g, 100)
	end
	patch.PlayEx = function(self, v, p)
		local s = hg.AudioLoops[self]
		if s then
			s.vol = v
			v = v * hg.SoundGain(s.kind)
		end
		return patch.FracMixPlayEx(self, v, p)
	end
	patch.ChangeVolume = function(self, v, ...)
		local s = hg.AudioLoops[self]
		if s then
			s.vol = v
			v = v * hg.SoundGain(s.kind)
		end
		return patch.FracMixVolume(self, v, ...)
	end
	local create = CreateSound
	CreateSound = function(ent, name, ...)
		local snd = create(ent, name, ...)
		if snd and name then hg.AudioLoops[snd] = {kind = hg.SoundKind(name) or "amb", vol = 1} end
		return snd
	end
end

---------------------------------------------------------------------------
-- Everything else the client plays
---------------------------------------------------------------------------
local ours = false
hook.Add("EntityEmitSound", "FracAudio", function(data)
	if ours then return end
	local g = Gain(hg.SoundKind(data.SoundName, data.Channel, data.Entity))
	if g >= 1 then return end
	data.Volume = (data.Volume or 1) * g
	data.fracMix = true
end, -2) -- before the ones that end it by saying yes

hook.Add("EntityEmitSound", "FracAudio_Done", function(data)
	if not data.fracMix then return end
	if data.Volume <= 0.004 then return false end
	return true
end, 1)

if not surface.FracMixPlaySound then
	surface.FracMixPlaySound = surface.PlaySound
	surface.PlaySound = function(name, ...)
		local g = hg.SoundGain and hg.SoundGain(hg.AudioUIKind(name)) or 1
		if g >= 1 or not isstring(name) then return surface.FracMixPlaySound(name, ...) end
		if g <= 0.004 then return end
		hg.AudioQuiet(name, g)
	end
end
function hg.AudioUIKind(name)
	local kind = isstring(name) and hg.SoundKind(name)
	-- a whole song played as a plain sound: the start of a round
	if not kind then return isstring(name) and find(name, "%.mp3$") and "music" or "ui" end
	if kind == "things" or kind == "guns" or kind == "amb" then return "ui" end
	return kind
end
function hg.AudioQuiet(name, g)
	ours = true
	EmitSound(name, vector_origin, -2, CHAN_STATIC, g, 0)
	ours = false
end

-- voice chat: whoever sets how loud somebody is (scoreboard, distance) keeps doing so
local plym = FindMetaTable("Player")
if not plym.FracMixVoice then
	plym.FracMixVoice = plym.SetVoiceVolumeScale
	plym.SetVoiceVolumeScale = function(self, v)
		self.hgVoiceAsked = v
		return plym.FracMixVoice(self, v * hg.SoundGain("talk"))
	end
end

Changed = function()
	Refresh()
	for chan, s in pairs(streams) do
		if IsValid(chan) then meta.FracMixSetVolume(chan, s.vol * StreamGain(chan, s)) else streams[chan] = nil end
	end
	for snd, s in pairs(hg.AudioLoops) do
		if snd:IsPlaying() then patch.FracMixVolume(snd, s.vol * Gain(s.kind)) end
	end
	for _, ply in player.Iterator() do
		if ply ~= LocalPlayer() then plym.FracMixVoice(ply, (ply.hgVoiceAsked or 1) * Gain("talk")) end
	end
	-- dragging a slider changes it many times a second: only where it ends up is sent
	timer.Create("frac_audio_send", 0.3, 1, Send)
end