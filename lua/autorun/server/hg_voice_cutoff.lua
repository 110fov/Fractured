-- Pain / scream voice cut-off.
--
-- Every pain sound, pain phrase, burn scream and falling scream a player makes
-- goes through here (EntityEmitSound sees them all, whichever file plays them
-- and whichever body - player, fake ragdoll or corpse - they are played on):
--   * dead or unconscious: none start, and the ones already playing stop the
--     moment the player dies or passes out
--   * throat slashed: pain sounds stop and stay silenced until respawn (the
--     neck slash's own gurgle/slash sounds are left alone)

local PAIN = {
	"vo/npc/male01/pain", "vo/npc/female01/pain",
	"vo/episode_1/npc/male01/cit_pain", "vo/episode_1/npc/female01/cit_pain",
	"/mygut", "/myarm", "/myleg", "/moan0",
	"player/pl_pain", "player/pl_fallpain", "player/pl_burnpain",
	"/pain_",            -- zcitysnd/<sex>/pain_N.mp3
	"/burn/death_burn",  -- burn scream
	"female_falling",    -- falling scream
	"scream",
}

local function IsPainSound(name)
	name = string.lower(name or "")
	if name == "" or string.find(name, "neckslash/", 1, true) then return false end
	for _, p in ipairs(PAIN) do
		if string.find(name, p, 1, true) then return true end
	end
	return false
end

-- With the throat cut there is no voice at all: on top of the pain list,
-- every vocal sound is silenced (agony screams from sv_pain, coughs, sneezes,
-- burps, hunger groans, crying, phrases, breathing, agonal gasps...).
local VOCAL = {
	"agony", "agonal", "breath", "cough", "sneeze", "burp", "hungry", "stomach",
	"cry", "sob", "gasp", "moan", "groan", "whimper", "wheez", "choke", "yell",
	"vo/", "/voice/", "zcitysnd/male", "zcitysnd/female", "homigrad/player/",
	"male_", "female_", "vomit/",
}
local NOT_VOCAL = { "weapons/", "physics/", "player/footsteps", "footstep", "items/", "ambient/" }

local function IsVocalSound(data)
	local name = string.lower(data.SoundName or "")
	if name == "" or string.find(name, "neckslash/", 1, true) then return false end
	for _, p in ipairs(NOT_VOCAL) do
		if string.find(name, p, 1, true) then return false end
	end
	if data.Channel == CHAN_VOICE then return true end
	for _, p in ipairs(VOCAL) do
		if string.find(name, p, 1, true) then return true end
	end
	return false
end

local function OwnerOf(ent)
	if not IsValid(ent) then return nil end
	if ent:IsPlayer() then return ent end
	if ent:IsRagdoll() and hg and hg.RagdollOwner then
		local o = hg.RagdollOwner(ent)
		if IsValid(o) and o:IsPlayer() then return o end
	end
	return nil
end

local function NeckSlashed(ply)
	if ply.ZC_Neck then return true end
	local org = ply.organism
	if not org then return false end
	if org.hgNeckSlashActive then return true end
	-- the release stamp only covers the hand-over to death: a survivor (or a
	-- respawn with the same organism table) gets their voice back
	return org.hgNeckSlashAt ~= nil and CurTime() - org.hgNeckSlashAt < 3
end

local function Silenced(ply)
	if not ply:Alive() then return true end
	-- (whoever the pigeons have does not get to pass out of it quietly: homigrad/gib/sv_pigeons.lua)
	if ply.hgPigeons then return false end
	local org = ply.organism
	if org and (org.otrub or org.alive == false) then return true end
	return NeckSlashed(ply)
end

-- what is playing right now, per player: { {ent, sound}, ... }
local playing = {}

local function StopAll(ply)
	local list = playing[ply]
	if not list then return end
	for _, s in ipairs(list) do
		if IsValid(s[1]) then s[1]:StopSound(s[2]) end
	end
	playing[ply] = nil
	ply.hgVoiceBusy = nil
end

function hg.StopVoice(ply) StopAll(ply) end

hook.Add("EntityEmitSound", "HG_VoiceCutoff", function(data)
	local ply = OwnerOf(data.Entity)
	if not ply then return end
	if NeckSlashed(ply) and IsVocalSound(data) then return false end
	if not IsPainSound(data.SoundName) then return end
	if Silenced(ply) then return false end

	-- one voice at a time: a scream still playing blocks the next one
	-- (pain sounds come from many files at once and used to overlap)
	local now = CurTime()
	if (ply.hgVoiceBusy or 0) > now then return false end
	local dur = SoundDuration(data.SoundName) or 0
	if dur <= 0 or string.find(string.lower(data.SoundName), ".mp3", 1, true) then
		-- mp3s (and unknowns) report a wrong or zero length
		dur = math.max(dur, 2.5)
	end
	ply.hgVoiceBusy = now + math.min(dur, 6) * 100 / math.max(data.Pitch or 100, 50)

	local list = playing[ply] or {}
	playing[ply] = list
	list[#list + 1] = { data.Entity, data.SoundName }
	if #list > 12 then table.remove(list, 1) end
end)

hook.Add("PlayerDeath", "HG_VoiceCutoff", StopAll)
hook.Add("HG_OnOtrub", "HG_VoiceCutoff", function(ply) if IsValid(ply) and not ply.hgPigeons then StopAll(ply) end end)
hook.Add("PlayerSpawn", "HG_VoiceCutoff", function(ply) playing[ply] = nil end)
hook.Add("PlayerDisconnected", "HG_VoiceCutoff", function(ply) playing[ply] = nil end)

-- catches unconsciousness / a throat slash that no hook reports
timer.Create("HG_VoiceCutoff", 0.2, 0, function()
	for ply in pairs(playing) do
		if not IsValid(ply) then
			playing[ply] = nil
		elseif Silenced(ply) then
			StopAll(ply)
		end
	end
end)
