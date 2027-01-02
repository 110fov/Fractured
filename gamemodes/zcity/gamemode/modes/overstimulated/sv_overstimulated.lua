-- sv_overstimulated.lua
-- Server side of the Overstimulated round.
--
-- Flow:
--   Intermission: pick 1-3 threats (everything else is a victim), hide the
--                 threats and start their 20 second spawn timer.
--   Threat spawn: threats appear at HMCD_OVERSTIM_SHOOTER points (or a random
--                 spawn) and the SWAT countdown is armed.
--   SWAT timer:   only starts after a threat fires a gun, or 15 seconds after
--                 the threats spawned.  Victims get a red status message.
--   Arrival:      every dead non-threat player comes back as SWAT; if nobody
--                 died, the victims win by outlasting the threats. Players who
--                 die after SWAT arrives stay dead.

local MODE = MODE

if not SERVER then return end

util.AddNetworkString("overstimulated_round_start")
util.AddNetworkString("overstimulated_swat_intro")
util.AddNetworkString("overstimulated_round_report")
util.AddNetworkString("overstimulated_hallucination")
util.AddNetworkString("overstimulated_paranoid_minigame")
util.AddNetworkString("overstimulated_paranoid_press")
util.AddNetworkString("overstimulated_sound")

-- Sound cues. The round-start sting is threat-only; the win/lose stings are
-- heard by everyone.
local SOUND_ROUND_START = 1
local SOUND_THREAT_LOST = 2
local SOUND_THREAT_WON = 3

local function SendSoundCue(soundType, recipients)
	if recipients and #recipients == 0 then return end

	net.Start("overstimulated_sound")
		net.WriteUInt(soundType, 2)

	if recipients then
		net.Send(recipients)
	else
		net.Broadcast()
	end
end

local function SendThreatSound(soundType)
	local threats = {}

	for _, ply in ipairs(team.GetPlayers(MODE.TEAM_THREAT)) do
		if IsValid(ply) and ply:IsPlayer() then
			threats[#threats + 1] = ply
		end
	end

	SendSoundCue(soundType, threats)
end

-- The client round intro (victim / threat screens) runs for 8.5 seconds from
-- ROUND_START. The threat timer starts after that, so threats arrive a full
-- 20 seconds after the intro is gone.
local ROUND_INTRO_TIME = 10
local THREAT_SPAWN_DELAY = 20
local SWAT_TRIGGER_DELAY = 15
local DETONATION_DELAY = 120
local ROUND_END_DELAY = 8
local ATTACHMENT_CHANCE = 0.55

-- SWAT arrival scales smoothly from 1:30 in small lobbies up to 2:30 in
-- larger ones. The delay is counted from the gunshot/natural trigger.
local SWAT_ARRIVAL_MIN = 90
local SWAT_ARRIVAL_MAX = 150
local SWAT_ARRIVAL_MIN_PLAYERS = 4
local SWAT_ARRIVAL_MAX_PLAYERS = 16

-- Messianic-only hallucinations, rolled once every ten seconds while the
-- threat is alive. Sound and image rolls are independent 50% chances.
local HALLUCINATION_INTERVAL = 10
local HALLUCINATION_CHANCE = 0.50

-- Paranoid hears a random Messianic hallucination sound on a 30% roll every
-- ten seconds, but never sees any of the images.
local PARANOID_AUDIO_INTERVAL = 10
local PARANOID_AUDIO_CHANCE = 0.30

-- Every thirty seconds Paranoid also has a 50% chance of being forced into a
-- five second suicide-resist minigame. Twenty E presses are needed to resist.
local PARANOID_MINIGAME_INTERVAL = 30
local PARANOID_MINIGAME_CHANCE = 0.50
local PARANOID_MINIGAME_DURATION = 5
local PARANOID_MINIGAME_PRESSES = 20

-- Decrepit is built like a fragile, shaky addict: a third of the normal
-- durability and much worse weapon control without changing real karma.
local DECREPIT_DEFENSE = 0.30
local DECREPIT_STAMINA_MUL = 0.80
local DECREPIT_RECOIL_MUL = 2.0

-- Test override for admins: 0 = normal 50% roll, 1+ = force a full
-- hallucination (audio and images together) every 10s. FCVAR_SERVER_CAN_EXECUTE
-- lets an admin change it from the in-game console; without RCON a protected
-- convar silently refuses the change, which makes the feature look broken.
local cvForceHallucination = CreateConVar("overstimulated_force_hallucination", "0",
	FCVAR_SERVER_CAN_EXECUTE, "Force Messianic hallucinations for testing (0 off, 1+ force audio and images)", 0, 3)

local cvHallucinationDebug = CreateConVar("overstimulated_hallucinations_debug", "0",
	FCVAR_SERVER_CAN_EXECUTE, "Print every Messianic hallucination tick to global chat (0 off, 1 on)", 0, 1)

local cvSwatDebug = CreateConVar("overstimulated_swat_debug", "0",
	FCVAR_SERVER_CAN_EXECUTE, "Print SWAT countdown and arrival diagnostics to global chat (0 off, 1 on)", 0, 1)

-- All of these live in addons/content/sound/hallucination, so the paths must
-- include that folder. The earlier bare filenames never resolved at runtime.
local hallucinationSounds = {
	"hallucination/whisper1.mp3", "hallucination/whisper2.mp3",
	"hallucination/whisper3.mp3", "hallucination/whisper4.mp3",
	"hallucination/whisper5.mp3", "hallucination/whisper6.mp3",
	"hallucination/whisper7.mp3", "hallucination/whisper8.mp3",
	"hallucination/whisper9.mp3", "hallucination/whisper10.mp3",
	"hallucination/1.mp3", "hallucination/2.mp3", "hallucination/3.mp3",
	"hallucination/4.mp3", "hallucination/6.mp3", "hallucination/7.mp3",
	"hallucination/10.mp3", "hallucination/11.mp3", "hallucination/12.mp3",
	"hallucination/14.mp3",
	"hallucination/radio1.wav", "hallucination/radio2.wav",
	"hallucination/radio3.wav", "hallucination/radio4.wav",
	"hallucination/radio5.wav", "hallucination/radio6.wav",
	"hallucination/radio7.wav", "hallucination/radio8.wav",
	"hallucination/radio9.wav", "hallucination/radio10.wav",
	"hallucination/mumbling.wav", "hallucination/Enraged_Lurker.ogg",
	"hallucination/lurker_scream.wav", "hallucination/schizowhisper.mp3",
	"hallucination/scream1.wav", "hallucination/scream2.wav",
}

-- todayistheday is reserved for the threat intro. The shipped hallucination
-- folder also contains copies of it, so pick through a helper that rejects any
-- path containing that name instead of trusting the list to stay clean.
local function PickHallucinationSound()
	for _ = 1, 32 do
		local path = hallucinationSounds[math.random(#hallucinationSounds)]
		if not string.find(path:lower(), "todayistheday", 1, true) then
			return path
		end
	end

	return "hallucination/whisper1.mp3"
end

local hallucinationImages = {
	"effects/crazed", "effects/crazed2", "effects/crazed4",
	"effects/crazed5", "effects/crazed6", "effects/crazed7",
	"effects/crazed8", "effects/crazed9", "effects/crazed10",
	"effects/crazed11",
}

-- Randomized threat loadouts. One item is picked from every listed category,
-- so each threat gets a different kit every round.
local threatLoadouts = {
	Messianic = {
		primary = {"weapon_m4a1", "weapon_m16a2", "weapon_m590a1"},
		secondary = {"weapon_glock17", "weapon_m9beretta"},
		throwables = {"weapon_hg_pipebomb_tpik", "weapon_hg_molotov_tpik"},
		throwableCount = 1,
	},
	Decrepit = {
		primary = {"weapon_mini14", "weapon_ak74u", "weapon_vpo136", "weapon_handmadesmg", "weapon_tumbera"},
		secondary = {"weapon_revolver357", "weapon_px4beretta"},
		throwables = {"weapon_hg_pipebomb_tpik", "weapon_hg_molotov_tpik", "weapon_hg_rgd_tpik", "weapon_breachcharge"},
		throwableCount = 2,
	},
	Paranoid = {
		primary = {"weapon_m590a1", "weapon_mp5", "weapon_akm"},
		secondary = {"weapon_revolver2", "weapon_p22", "weapon_m1911"},
		throwables = {"weapon_hg_pipebomb_tpik", "weapon_hg_molotov_tpik"},
		throwableCount = 1,
		heals = {"weapon_medkit_sh", "weapon_fentanyl"},
		healCount = 1,
	},
}

local swatWeapons = {
	{"weapon_m4a1", {"holo15", "grip3", "laser4"}},
	{"weapon_hk416", {"holo15", "grip3", "laser4"}},
	{"weapon_p90", {}},
	{"weapon_mp7", {"holo14"}},
	{"weapon_m4a1", {"optic2", "grip3", "supressor7"}}
}

local swatItems = {
	"weapon_medkit_sh",
	"weapon_tourniquet",
	"weapon_walkie_talkie",
	"weapon_melee",
	"weapon_handcuffs",
	"weapon_handcuffs_key",
	"weapon_hg_flashbang_tpik"
}

local swatArmor = {
	"ent_armor_vest8",
	"ent_armor_helmet6",
	"ent_armor_mask1"
}

local function shuffle(tbl)
	for i = #tbl, 2, -1 do
		local j = math.random(i)
		tbl[i], tbl[j] = tbl[j], tbl[i]
	end
end

local function pickRandom(tbl)
	if not istable(tbl) or #tbl == 0 then return nil end

	return tbl[math.random(#tbl)]
end

local function pickRandomUnique(tbl, count)
	if not istable(tbl) then return {} end

	local pool = table.Copy(tbl)
	local picked = {}

	for i = 1, math.min(count or 1, #pool) do
		local index = math.random(#pool)
		picked[#picked + 1] = pool[index]
		table.remove(pool, index)
	end

	return picked
end

-- Threat weapons never roll suppressors, and pistols never roll grips or any
-- sight/optic at all. The addon spells "suppressor" as "supressor" in most
-- places, so catch both spellings.
local function IsPistol(wepTable)
	if wepTable.weaponInvCategory == 2 then return true end
	if isstring(wepTable.Category) and wepTable.Category:lower():find("pistol", 1, true) then return true end
	return wepTable.HoldType == "revolver" or wepTable.HoldType == "pistol"
end

local function IsAllowedThreatAttachment(name, placement, isPistol)
	if not isstring(name) then return false end

	local lower = name:lower()
	if lower:find("supressor", 1, true) or lower:find("suppressor", 1, true) then return false end
	if isPistol and (placement == "grip" or lower:find("grip", 1, true) or lower:find("foregrip", 1, true)) then return false end

	local data = hg.attachments[placement] and hg.attachments[placement][name]
	if not istable(data) or data.valid == false then return false end

	if placement == "sight" then
		-- Threats never get big magnifying optics. Those are exactly the sight
		-- entries that define a scope material or a scoped field of view.
		if data.scopemat or data.FOVScoped or data.FOVMin then return false end

		-- No optics of any kind on threat pistols: not just scopes, but every
		-- sight attachment. This keeps their sidearms completely iron-sighted.
		if isPistol then return false end
	end

	return true
end

-- Mirrors the mount checks in hg.AddAttachmentForce so the picker only offers
-- attachments the game will actually install on this specific weapon.
local function AttachmentFitsSlot(wepTable, placement, name)
	local available = wepTable.availableAttachments and wepTable.availableAttachments[placement]
	if not istable(available) then return false end

	local attData = hg.attachments[placement] and hg.attachments[placement][name]
	if not istable(attData) then return false end

	local slotMount = available.mountType
	local attMount = attData.mountType

	-- A listed attachment still needs matching mount types, because the addon
	-- checks them even for entries in availableAttachments.
	local listed = false
	for _, entry in pairs(available) do
		if istable(entry) and entry[1] == name then
			listed = true
			break
		end
	end

	if not listed and (not slotMount or not attMount) then return false end

	if istable(slotMount) then
		return isstring(attMount) and table.HasValue(slotMount, attMount)
	end

	return slotMount == attMount
end

-- Collect every attachment this weapon can actually mount in a slot. Weapons
-- can list explicit entries and/or allow a mount type (picatinny, dovetail, ...).
local function GetAttachmentCandidates(wepTable, placement)
	local available = wepTable.availableAttachments and wepTable.availableAttachments[placement]

	if not istable(available) then return {} end

	local isPistol = IsPistol(wepTable)
	local candidates = {}
	local seen = {}

	local function consider(name)
		if not isstring(name) or name == "empty" or seen[name] then return end
		if not IsAllowedThreatAttachment(name, placement, isPistol) then return end
		if not AttachmentFitsSlot(wepTable, placement, name) then return end

		seen[name] = true
		candidates[#candidates + 1] = name
	end

	for _, entry in ipairs(available) do
		consider(istable(entry) and entry[1])
	end

	-- Also consider valid attachments that share one of the slot's mount types,
	-- even when the weapon does not list them explicitly.
	if available.mountType then
		for name in pairs(hg.validattachments[placement] or {}) do
			consider(name)
		end
	end

	return candidates
end

-- Give a weapon a randomized set of compatible attachments. Every slot is
-- independent, so a gun can end up fully kitted, partially kitted, or bare.
-- Each pick is verified against the weapon's live attachment table, because
-- the addon's force-equip function silently rejects incompatible mounts.
local function ApplyRandomAttachments(ply, wep)
	if not IsValid(ply) or not IsValid(wep) then return end

	local wepTable = weapons.Get(wep:GetClass())

	if not wepTable or not istable(wepTable.availableAttachments) then return end

	for _, placement in ipairs({"sight", "barrel", "underbarrel", "grip", "magwell"}) do
		if math.Rand(0, 1) <= ATTACHMENT_CHANCE then
			local candidates = GetAttachmentCandidates(wepTable, placement)

			for i = #candidates, 2, -1 do
				local j = math.random(i)
				candidates[i], candidates[j] = candidates[j], candidates[i]
			end

			for _, name in ipairs(candidates) do
				hg.AddAttachmentForce(ply, wep, name)

				local applied = wep.attachments and wep.attachments[placement]
				if IsValid(wep) and istable(applied) and applied[1] == name then break end
			end
		end
	end
end

local function activePlayerCount()
	local count = 0

	for _, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR then continue end
		count = count + 1
	end

	return count
end

function MODE:GetThreatCount(playerCount)
	if playerCount >= 18 then
		return 3
	end

	if playerCount >= 13 then
		return 2
	end

	return 1
end

function MODE:GetCopArrivalDelay(playerCount)
	local span = SWAT_ARRIVAL_MAX_PLAYERS - SWAT_ARRIVAL_MIN_PLAYERS
	local t = math.Clamp((playerCount - SWAT_ARRIVAL_MIN_PLAYERS) / span, 0, 1)

	return math.Round(SWAT_ARRIVAL_MIN + (SWAT_ARRIVAL_MAX - SWAT_ARRIVAL_MIN) * t)
end

function MODE:AssignTeams()
	local players = {}

	for _, ply in player.Iterator() do
		if not IsValid(ply) then continue end
		if ply:Team() == TEAM_SPECTATOR then continue end

		players[#players + 1] = ply
	end

	local playerCount = #players

	self.ThreatIndex = {}
	self.ThreatCount = 0

	if playerCount == 0 then return end

	shuffle(players)

	local threatCount = math.min(self:GetThreatCount(playerCount), playerCount)
	self.ThreatCount = threatCount

	local index = 1

	for i = 1, threatCount do
		local ply = players[index]
		index = index + 1

		if not IsValid(ply) then continue end

		ply:SetTeam(MODE.TEAM_THREAT)
		ply:SetNWString("OverstimulatedRole", MODE.ThreatNames[i] or MODE.ThreatNames[1])

		ply.isTraitor = false
		ply.isGunner = false
		ply.isPolice = false

		self.ThreatIndex[ply] = i
	end

	for i = index, playerCount do
		local ply = players[i]

		if not IsValid(ply) then continue end

		ply:SetTeam(MODE.TEAM_VICTIM)
		ply:SetNWString("OverstimulatedRole", "")

		ply.isTraitor = false
		ply.isGunner = false
		ply.isPolice = false
	end
end

MODE.ParanoidMinigames = MODE.ParanoidMinigames or {}

local function CancelParanoidMinigame(ply)
	if not MODE.ParanoidMinigames[ply] then return end

	MODE.ParanoidMinigames[ply] = nil
	timer.Remove("OverstimulatedParanoidMinigameActive")

	if IsValid(ply) then
		ply.suiciding = false
		ply:SetNWFloat("willsuicide", 0)

		net.Start("overstimulated_paranoid_minigame")
			net.WriteBool(false)
		net.Send(ply)
	end
end

local function clearRoundTimers()
	timer.Remove("OverstimulatedThreatSpawn")
	timer.Remove("OverstimulatedSwatTimeout")
	timer.Remove("OverstimulatedSwatArrival")
	timer.Remove("OverstimulatedMessianicHallucinations")
	timer.Remove("OverstimulatedParanoidAudio")
	timer.Remove("OverstimulatedParanoidMinigameRoll")
	timer.Remove("OverstimulatedParanoidMinigameActive")
	timer.Remove("OverstimulatedDetonation")
	timer.Remove("OverstimulatedRoundEnd")

	for ply in pairs(MODE.ParanoidMinigames) do
		CancelParanoidMinigame(ply)
	end
end

local function FindThreatByRole(role)
	for _, ply in ipairs(team.GetPlayers(MODE.TEAM_THREAT)) do
		if IsValid(ply) and ply:GetNWString("OverstimulatedRole", "") == role then
			return ply
		end
	end

	return nil
end

local function FindMessianic()
	return FindThreatByRole("Messianic")
end

local function SendMessianicHallucination(ply, token)
	if not IsValid(ply) or not ply:Alive() or ply:Team() ~= MODE.TEAM_THREAT then return end
	if ply:GetNWString("OverstimulatedRole", "") ~= "Messianic" then return end
	if not MODE.ThreatsActivated or MODE.RoundToken ~= token then return end
	if zb.ROUND_STATE ~= 1 then return end

	local soundPath
	local images
	local forceMode = cvForceHallucination:GetInt()
	local hallucinate = forceMode > 0 or math.random() <= HALLUCINATION_CHANCE

	-- Audio and visuals are one event: either both happen or neither does.
	if hallucinate then
		soundPath = PickHallucinationSound()

		local pool = table.Copy(hallucinationImages)
		shuffle(pool)

		images = {}
		for i = 1, math.min(math.random(1, 4), #pool) do
			images[i] = pool[i]
		end
	end

	-- Debug reports every tick (even a "none" roll), so you can tell whether
	-- the timer is firing at all. This is global chat; the actual sound and
	-- images are still only net-sent to the Messianic player below.
	if cvHallucinationDebug:GetBool() then
		local parts = {}

		if soundPath then
			parts[#parts + 1] = "sound=" .. soundPath
		end

		if images then
			parts[#parts + 1] = "images=" .. table.concat(images, ", ")
		end

		local line = "[Overstimulated] Hallucination tick (" .. ply:Nick() .. ") force=" .. forceMode .. ": "
			.. (#parts > 0 and table.concat(parts, " | ") or "none")

		PrintMessage(HUD_PRINTTALK, line)
		print(line)
	end

	if not soundPath and not images then return end

	net.Start("overstimulated_hallucination")
		net.WriteString(soundPath or "")
		net.WriteUInt(images and #images or 0, 3)

		if images then
			for _, image in ipairs(images) do
				net.WriteString(image)
			end
		end
	net.Send(ply)
end

local function SendParanoidAudio(ply, token)
	if not IsValid(ply) or not ply:Alive() or ply:Team() ~= MODE.TEAM_THREAT then return end
	if ply:GetNWString("OverstimulatedRole", "") ~= "Paranoid" then return end
	if not MODE.ThreatsActivated or MODE.RoundToken ~= token then return end
	if zb.ROUND_STATE ~= 1 then return end
	if math.random() > PARANOID_AUDIO_CHANCE then return end

	local soundPath = PickHallucinationSound()

	net.Start("overstimulated_hallucination")
		net.WriteString(soundPath)
		net.WriteUInt(0, 3)
	net.Send(ply)

	if cvHallucinationDebug:GetBool() then
		PrintMessage(HUD_PRINTTALK, "[Overstimulated] Paranoid audio (" .. ply:Nick() .. "): " .. soundPath)
	end
end

local function FindSuicideWeapon(ply)
	local active = ply:GetActiveWeapon()

	if IsValid(active) and active.CanSuicide and (not active.Clip1 or active:Clip1() > 0) then
		return active
	end

	for _, wep in ipairs(ply:GetWeapons()) do
		if IsValid(wep) and wep.CanSuicide and (not wep.Clip1 or wep:Clip1() > 0) then
			return wep
		end
	end

	return nil
end

function MODE:EndParanoidMinigame(ply, resisted)
	local state = self.ParanoidMinigames[ply]
	if not state then return end

	self.ParanoidMinigames[ply] = nil
	timer.Remove("OverstimulatedParanoidMinigameActive")

	if not IsValid(ply) then return end

	ply.suiciding = resisted == false
	ply:SetNWFloat("willsuicide", 0)

	net.Start("overstimulated_paranoid_minigame")
		net.WriteBool(false)
	net.Send(ply)

	if resisted or not ply:Alive() then
		ply.suiciding = false
		return
	end

	-- Failure fires the equipped gun into the player's head through the normal
	-- suicide bullet path. The delayed kill is a safety net for empty weapons.
	local wep = FindSuicideWeapon(ply)

	if IsValid(wep) and wep.Shoot then
		ply.suiciding = true
		wep:Shoot(true)

		net.Start("hgwep shoot")
			net.WriteEntity(wep)
			net.WriteBool(true)
			net.WriteBool(true)
		net.Broadcast()
	end

	timer.Simple(0.5, function()
		if not IsValid(ply) or not ply:Alive() or MODE.RoundToken ~= state.token then return end
		ply.suiciding = false
		ply:Kill()
	end)
end

function MODE:StartParanoidMinigame(ply)
	if self.ParanoidMinigames[ply] then return end
	if not IsValid(ply) or not ply:Alive() then return end
	if ply:Team() ~= MODE.TEAM_THREAT then return end
	if ply:GetNWString("OverstimulatedRole", "") ~= "Paranoid" then return end
	if zb.ROUND_STATE ~= 1 then return end

	local wep = FindSuicideWeapon(ply)
	if IsValid(wep) then ply:SelectWeapon(wep:GetClass()) end

	local token = self.RoundToken

	self.ParanoidMinigames[ply] = {
		presses = 0,
		endAt = CurTime() + PARANOID_MINIGAME_DURATION,
		token = token
	}

	-- willsuicide forces suicide mode on and blocks switching/dropping. It is
	-- set slightly past our own five second check so the weapon never fires
	-- before the player's E presses have been counted.
	ply.suiciding = true
	ply:SetNWFloat("willsuicide", CurTime() + PARANOID_MINIGAME_DURATION + 0.1)

	net.Start("overstimulated_paranoid_minigame")
		net.WriteBool(true)
		net.WriteFloat(PARANOID_MINIGAME_DURATION)
	net.Send(ply)

	timer.Create("OverstimulatedParanoidMinigameActive", PARANOID_MINIGAME_DURATION, 1, function()
		if MODE.RoundToken ~= token then return end

		local state = MODE.ParanoidMinigames[ply]
		if not state or state.token ~= token then return end

		MODE:EndParanoidMinigame(ply, state.presses >= PARANOID_MINIGAME_PRESSES)
	end)

	if cvHallucinationDebug:GetBool() then
		PrintMessage(HUD_PRINTTALK, "[Overstimulated] Paranoid minigame started for " .. ply:Nick())
	end
end

net.Receive("overstimulated_paranoid_press", function(_, ply)
	local state = MODE.ParanoidMinigames[ply]
	if not state then return end
	if not IsValid(ply) or not ply:Alive() then return end
	if CurTime() > state.endAt then return end

	state.presses = math.min(state.presses + 1, 255)
end)

function MODE:Intermission()
	game.CleanUpMap()
	hg.UpdateRoundTime(self.ROUND_TIME)

	self.RoundToken = (self.RoundToken or 0) + 1

	self:AssignTeams()

	clearRoundTimers()

	self.CopsArrived = false
	self.ThreatsActivated = false

	-- Admin tab menu: apply "next round" threat changes.
	if hg.ApplyAdminPendingThreats then hg.ApplyAdminPendingThreats(self) end

	self.ThreatsSpawnedAt = nil
	self.WhatWasThatSent = false
	self.SwatCountdownStarted = false
	self.SwatArrivalAt = 0
	self.CopsArrivalDelay = 0
	self.DetonationStarted = false
	self.DetonationAt = 0
	self.EndDelayActive = false
	self.EndDelayAt = nil
	self.PendingWinner = nil

	local introStart = math.max(zb.ROUND_START or CurTime(), CurTime() - 1)
	self.ThreatSpawnAt = introStart + ROUND_INTRO_TIME + THREAT_SPAWN_DELAY

	SetGlobalFloat("overstimulated_threat_spawn_at", self.ThreatSpawnAt)
	SetGlobalFloat("overstimulated_swat_timer_started", 0)
	SetGlobalFloat("overstimulated_swat_arrival_at", 0)
	SetGlobalFloat("overstimulated_arrival_delay", 0)
	SetGlobalFloat("overstimulated_detonation_timer_started", 0)
	SetGlobalFloat("overstimulated_detonation_at", 0)

	for _, ply in player.Iterator() do
		if not IsValid(ply) then continue end
		if ply:Team() == TEAM_SPECTATOR then continue end

		if ply:Team() == MODE.TEAM_THREAT then
			ply:KillSilent()
			continue
		end

		ply:SetupTeam(ply:Team())
	end
end

function MODE:CheckAlivePlayers()
	local cops = {}
	local victims = {}
	local threats = {}

	for _, ply in ipairs(team.GetPlayers(MODE.TEAM_SWAT)) do
		if ply:Alive() and not ply:GetNetVar("handcuffed", false) then
			cops[#cops + 1] = ply
		end
	end

	for _, ply in ipairs(team.GetPlayers(MODE.TEAM_VICTIM)) do
		if ply:Alive() and not ply:GetNetVar("handcuffed", false) then
			victims[#victims + 1] = ply
		end
	end

	for _, ply in ipairs(team.GetPlayers(MODE.TEAM_THREAT)) do
		if ply:Alive() and not ply:GetNetVar("handcuffed", false) then
			threats[#threats + 1] = ply
		end
	end

	return {cops, victims, threats}
end

-- Splits a team into active (alive and not cuffed), cuffed and dead members.
-- Dead and cuffed have different victory meanings in this mode, so the plain
-- alive check in CheckAlivePlayers is not enough on its own.
function MODE:CountTeam(teamID)
	local active, cuffed, dead, total = 0, 0, 0, 0

	for _, ply in ipairs(team.GetPlayers(teamID)) do
		if IsValid(ply) then
			total = total + 1

			if not ply:Alive() then
				dead = dead + 1
			elseif ply:GetNetVar("handcuffed", false) then
				cuffed = cuffed + 1
			else
				active = active + 1
			end
		end
	end

	return active, cuffed, dead, total
end

function MODE:BuildRoundReport(winnerTeam)
	local deceased = {}
	local survivors = {}

	for _, ply in player.Iterator() do
		if not IsValid(ply) or ply:Team() == TEAM_SPECTATOR then continue end

		if ply:Alive() then
			survivors[#survivors + 1] = ply:Name()
		else
			deceased[#deceased + 1] = ply:Name()
		end
	end

	local winnerText = "No one"

	if winnerTeam == MODE.TEAM_SWAT then
		winnerText = "SWAT"
	elseif winnerTeam == MODE.TEAM_VICTIM then
		winnerText = "Victims"
	elseif winnerTeam == MODE.TEAM_THREAT then
		winnerText = "Overstimulated"
	end

	return {
		title = "Incident Report",
		winner = "Outcome: " .. winnerText,
		deceased = deceased,
		survivors = survivors
	}
end

local function indexToTeam(winnerIndex)
	if winnerIndex == 1 then return MODE.TEAM_SWAT end
	if winnerIndex == 2 then return MODE.TEAM_VICTIM end
	if winnerIndex == 3 then return MODE.TEAM_THREAT end

	return nil
end

-- Single place that arms the delayed round end. Both the per-frame win check
-- and the death hook use it, so a last threat dying cannot be missed by the
-- polling in ShouldRoundEnd.
function MODE:BeginRoundEnd(winner)
	if winner == nil or self.EndDelayActive then return end
	if zb.ROUND_STATE ~= 1 then return end

	self.EndDelayActive = true
	self.EndDelayAt = CurTime() + ROUND_END_DELAY
	self.PendingWinner = winner

	net.Start("overstimulated_round_report")
		net.WriteTable(self:BuildRoundReport(winner))
	net.Broadcast()

	if winner == MODE.TEAM_THREAT then
		SendSoundCue(SOUND_THREAT_WON)
	elseif winner == MODE.TEAM_VICTIM or winner == MODE.TEAM_SWAT then
		SendSoundCue(SOUND_THREAT_LOST)
	end

	-- Drive the actual end from a dedicated timer as well as ShouldRoundEnd.
	-- The generic roundsystem only polls once a second, and its winner wrapper
	-- can swallow our result, so this guarantees the round closes on time.
	local token = self.RoundToken

	timer.Create("OverstimulatedRoundEnd", ROUND_END_DELAY, 1, function()
		if token ~= MODE.RoundToken then return end
		if zb.ROUND_STATE ~= 1 then return end
		if not MODE.EndDelayActive then return end

		zb:EndRound()
	end)

	if cvSwatDebug:GetBool() then
		PrintMessage(HUD_PRINTTALK, "[Overstimulated] Round end armed in "
			.. ROUND_END_DELAY .. "s, winner=" .. tostring(winner))
	end
end

function MODE:ShouldRoundEnd()
	if not self.ThreatsActivated then
		-- If the threat slots somehow emptied out, don't stall the round.
		if (self.ThreatSpawnAt or math.huge) <= CurTime() and #team.GetPlayers(MODE.TEAM_THREAT) == 0 then
			self.ThreatsActivated = true
		else
			return false
		end
	end

	if self.EndDelayActive then
		return CurTime() >= (self.EndDelayAt or 0)
	end

	-- Let the normal boring-round timer close a round where nobody finds
	-- anybody.
	if (zb.ROUND_START or CurTime()) + (self.ROUND_TIME or 900) < CurTime() then
		return nil
	end

	local _, vCuffed, vDead, vTotal = self:CountTeam(MODE.TEAM_VICTIM)
	local tActive = self:CountTeam(MODE.TEAM_THREAT)
	local winner

	-- SWAT and victims are one faction. Every threat dead or cuffed ends the
	-- round as a victim-side win, whether SWAT is present or not.
	if tActive == 0 then
		winner = MODE.TEAM_VICTIM
	-- All victims dead before SWAT can save them: the threats win.
	elseif vTotal > 0 and vDead == vTotal then
		winner = MODE.TEAM_THREAT
	-- Only SWAT carry handcuffs, so a fully cuffed victim team means SWAT is
	-- already on site and SWAT takes the win.
	elseif vTotal > 0 and vCuffed == vTotal then
		winner = MODE.TEAM_SWAT
	end

	if winner == nil then
		return false
	end

	self:BeginRoundEnd(winner)

	return false
end

function MODE:ScheduleThreatSpawn()
	-- The round intro is anchored to zb.ROUND_START and lasts ROUND_INTRO_TIME
	-- seconds, so threats arrive a full 20 seconds after that screen is gone.
	local introEnd = (zb.ROUND_START or CurTime()) + ROUND_INTRO_TIME
	self.ThreatSpawnAt = introEnd + THREAT_SPAWN_DELAY

	SetGlobalFloat("overstimulated_threat_spawn_at", self.ThreatSpawnAt)

	local token = self.RoundToken
	local delay = math.max(self.ThreatSpawnAt - CurTime(), 0)

	timer.Create("OverstimulatedThreatSpawn", delay, 1, function()
		if MODE.RoundToken ~= token then return end

		MODE:ActivateThreats()
	end)
end

function MODE:RoundStart()
	-- The very first round after a map load reaches RoundStart without
	-- Intermission() having run, so teams and timers would not exist yet.
	if not self.ThreatSpawnAt then
		self:Intermission()
		self:GiveEquipment()
	end

	-- Intermission normally runs after zb:KillPlayers() respawned everyone.
	-- On the very first round nothing did, so put the victims in the world.
	for _, ply in player.Iterator() do
		if not IsValid(ply) then continue end
		if ply:Team() == TEAM_SPECTATOR or ply:Team() == MODE.TEAM_THREAT then continue end

		local team = ply:Team()

		-- Someone who joined between team assignment and round start is still
		-- on the unassigned/spectator team; treat them as a victim.
		if team ~= MODE.TEAM_SWAT and team ~= MODE.TEAM_VICTIM then
			team = MODE.TEAM_VICTIM
			ply:SetTeam(team)
		end

		if ply:Alive() then continue end

		-- The join-flow spectator spawn consumes initialspawn; the round is
		-- really starting, so don't let it steal this spawn.
		ply.initialspawn = nil
		if ply.UnSpectate then ply:UnSpectate() end
		ply:Spawn()
		if ply.UnSpectate then ply:UnSpectate() end
		ply:SetMoveType(MOVETYPE_WALK)

		if ply:Team() ~= team then ply:SetTeam(team) end
		ply:SetupTeam(team)
	end

	-- Anchor the threat timer to the end of the round intro instead of the
	-- intermission, and make sure it is exactly 20 seconds long.
	self:ScheduleThreatSpawn()

	net.Start("overstimulated_round_start")
	net.Broadcast()
end

function MODE:RoundThink()
	if self.ThreatSpawnAt and not self.ThreatsActivated and self.ThreatSpawnAt <= CurTime() then
		self:ActivateThreats()
	end

	-- Belt-and-braces fallback: if the timeout timer was ever lost, the
	-- countdown must still begin 15 seconds after the threat spawn.
	if self.ThreatsActivated and not self.SwatCountdownStarted and not self.CopsArrived
		and (self.ThreatsSpawnedAt or math.huge) + SWAT_TRIGGER_DELAY <= CurTime() then
		self:BeginSwatCountdown("timeout")
	end

	if self.SwatCountdownStarted and not self.CopsArrived and (self.SwatArrivalAt or 0) <= CurTime() then
		self:DoSwatArrival()
	end
end

MODE.LootTable = {
	{100, {
		{2,"weapon_ducttape"},
		{10,"weapon_matches"},
		{10,"weapon_zippo_tpik"},
		{10,"weapon_bigconsumable"},
		{10,"weapon_smallconsumable"},
		{8,"weapon_painkillers"},
		{2,"weapon_tzp"},
		{0.8,"weapon_morphine"}, {0.6,"weapon_fentanyl"}, {0.5,"weapon_heroin"}, {0.7,"weapon_ketamine"}, {0.5,"weapon_thebaine"}, {0.5,"weapon_oxymorphone"}, {0.7,"weapon_adrenaline"}, {0.6,"weapon_naloxone"},
		{8,"weapon_bandage_sh"},
		{5,"weapon_medkit_sh"},
		{5,"weapon_pocketknife"}, {4,"weapon_hg_scissors"},
		{5,"weapon_bat"},
		{5,"weapon_leadpipe"},
		{1,"weapon_hammer"},
		{5,"weapon_hg_bottle"},
	}}
}

function MODE:CanLaunch()
	return true
end

function MODE:GiveVictimLoadout(ply)
	if not IsValid(ply) then return end
	if not ply:Alive() then return end

	ply:SetSuppressPickupNotices(true)
	ply.noSound = true

	ply:SetPlayerClass("default")
	zb.GiveRole(ply, "Victim", Color(255, 255, 255))

	ply:StripWeapons()
	ply:Give("weapon_hands_sh")
	ply:SelectWeapon("weapon_hands_sh")

	ply:SetSuppressPickupNotices(false)
	ply.noSound = false
end

local function GiveWeaponWithReserve(ply, class, reserveMags)
	local wep = ply:Give(class)

	if not IsValid(wep) or not wep.GetMaxClip1 or not wep.GetPrimaryAmmoType then
		return nil
	end

	local maxClip = wep:GetMaxClip1()
	local ammoType = wep:GetPrimaryAmmoType()

	if maxClip and maxClip > 0 and ammoType and ammoType >= 0 then
		ply:GiveAmmo(maxClip * (reserveMags or 3), ammoType, true)
	end

	return wep
end

local function SetMaskMaterial(ply, materialPath)
	if not IsValid(ply) or not materialPath then return end

	ply:SetNWString("ArmorMaterialsmask1", materialPath)
end

local function toVector(v)
	if isvector(v) then return v end

	if istable(v) then
		return Vector(v.x or v[1] or 0, v.y or v[2] or 0, v.z or v[3] or 0)
	end

	return nil
end

function MODE:GetThreatSpawnData(index)
	local points = zb.GetMapPoints and zb.GetMapPoints("HMCD_OVERSTIM_SHOOTER") or nil

	if not istable(points) or #points <= 0 then
		return nil
	end

	local point = points[((index or 1) - 1) % #points + 1]

	if not point then return nil end

	if isvector(point) then
		return {pos = point}
	end

	if not istable(point) then return nil end

	return {
		pos = toVector(point.pos),
		ang = point.ang
	}
end

function MODE:SpawnThreat(ply)
	if not IsValid(ply) or ply:Team() ~= MODE.TEAM_THREAT then return end

	-- Same spectator caveat as SpawnCop: a threat killed during intermission
	-- may have been put into spectator mode, and OverrideSpawn skips the
	-- normal UnSpectate inside GM:PlayerSpawn.
	ply.initialspawn = nil
	if ply.UnSpectate then ply:UnSpectate() end

	ply:Spawn()

	if ply.UnSpectate then ply:UnSpectate() end
	ply:SetMoveType(MOVETYPE_WALK)

	ply:SetSuppressPickupNotices(true)
	ply.noSound = true

	ply:SetupTeam(MODE.TEAM_THREAT)
	ply:SetPlayerClass("default")

	local shooterIndex = (self.ThreatIndex and self.ThreatIndex[ply]) or 1
	local roleName = MODE.ThreatNames[shooterIndex] or MODE.ThreatNames[1]

	zb.GiveRole(ply, roleName, Color(190, 0, 0))
	ply:SetNWString("OverstimulatedRole", roleName)

	-- Reset role stats first so an admin swapping a Decrepit to another threat
	-- does not leave the old stamina/recoil penalties behind.
	if ply.organism then
		if istable(ply.organism.stamina) then
			ply.organism.stamina.range = 180
			ply.organism.stamina.max = 180
			ply.organism.stamina[1] = 180
		end

		ply.organism.recoilmul = 1
	end

	if roleName == "Decrepit" then
		if ply.organism and istable(ply.organism.stamina) then
			ply.organism.stamina.range = 180 * DECREPIT_STAMINA_MUL
			ply.organism.stamina.max = 180 * DECREPIT_STAMINA_MUL
			ply.organism.stamina[1] = 180 * DECREPIT_STAMINA_MUL
		end

		if ply.organism then
			ply.organism.recoilmul = DECREPIT_RECOIL_MUL
		end
	end

	local spawnData = self:GetThreatSpawnData(shooterIndex)

	if spawnData and spawnData.pos then
		ply:SetPos(spawnData.pos)

		if isangle(spawnData.ang) then
			ply:SetEyeAngles(Angle(0, spawnData.ang.y, 0))
		end
	else
		local pos = zb:GetRandomSpawn()

		if pos then
			ply:SetPos(pos)
		end
	end

	ply:StripWeapons()

	-- Every threat carries one of the two combat knives, picked at random.
	ply:Give(math.random(1, 2) == 1 and "weapon_buck200knife" or "weapon_sogknife")

	local loadout = threatLoadouts[roleName]

	if loadout then
		local primaryClass = pickRandom(loadout.primary)

		if primaryClass then
			local primary = GiveWeaponWithReserve(ply, primaryClass, 3)

			if IsValid(primary) then
				ApplyRandomAttachments(ply, primary)
			end
		end

		local secondaryClass = pickRandom(loadout.secondary)

		if secondaryClass then
			local secondary = GiveWeaponWithReserve(ply, secondaryClass, 3)

			if IsValid(secondary) then
				ApplyRandomAttachments(ply, secondary)
			end
		end

		for _, throwable in ipairs(pickRandomUnique(loadout.throwables, loadout.throwableCount or 1)) do
			ply:Give(throwable)
		end

		if loadout.heals then
			for _, heal in ipairs(pickRandomUnique(loadout.heals, loadout.healCount or 1)) do
				ply:Give(heal)
			end
		end
	end

	if shooterIndex == 1 then
		hg.AddArmor(ply, {"ent_armor_mask1", "ent_armor_vest3"})
		SetMaskMaterial(ply, "napas/models/ballistic_mask_smiley")
	elseif shooterIndex == 2 then
		hg.AddArmor(ply, {"ent_armor_mask1", "ent_armor_vest4", "ent_armor_helmet7"})
		SetMaskMaterial(ply, "napas/models/ballistic_mask_hockey")
	else
		hg.AddArmor(ply, {"ent_armor_mask1", "ent_armor_vest3"})
		SetMaskMaterial(ply, "griggs/models/ballistic_mask_collector")
	end

	ply:Give("weapon_hands_sh")
	ply:SelectWeapon("weapon_hands_sh")

	ply:SetSuppressPickupNotices(false)
	ply.noSound = false
end

function MODE:SpawnCop(ply)
	if not IsValid(ply) or ply:Team() ~= MODE.TEAM_SWAT then return end

	-- GM:PlayerDeath puts dead players into spectator mode, and because this
	-- mode sets OverrideSpawn the GM:PlayerSpawn UnSpectate call is skipped.
	-- A plain Spawn() leaves them spectating, so SWAT never really arrives and
	-- the class equipment does not activate. Leave spectator explicitly.
	ply.initialspawn = nil
	if ply.UnSpectate then ply:UnSpectate() end

	ply:Spawn()

	-- GM:PlayerSpawn normally does both of these, but OverrideSpawn skips it.
	if ply.UnSpectate then ply:UnSpectate() end
	ply:SetMoveType(MOVETYPE_WALK)

	ply:SetSuppressPickupNotices(true)
	ply.noSound = true

	ply:SetupTeam(MODE.TEAM_SWAT)
	ply:SetPlayerClass("swat")

	-- Some death/class hooks run a frame later and reset the class to "none".
	-- Reassert it once the spawn hooks are done so the SWAT model, name and
	-- class events stay active.
	local token = self.RoundToken

	timer.Simple(0, function()
		if not IsValid(ply) or MODE.RoundToken ~= token then return end
		if ply:Team() ~= MODE.TEAM_SWAT then return end
		if ply.PlayerClassName ~= "swat" then ply:SetPlayerClass("swat") end
	end)

	local inv = ply:GetNetVar("Inventory")

	if istable(inv) and istable(inv.Weapons) then
		inv.Weapons.hg_sling = true
		inv.Weapons.hg_flashlight = true
		ply:SetNetVar("Inventory", inv)
	end

	hg.AddArmor(ply, swatArmor)
	zb.GiveRole(ply, "SWAT", Color(0, 0, 190))

	local wepData = swatWeapons[math.random(#swatWeapons)]
	local gun = ply:Give(wepData[1])

	if IsValid(gun) and gun.GetMaxClip1 then
		hg.AddAttachmentForce(ply, gun, wepData[2])
		ply:GiveAmmo(gun:GetMaxClip1() * 3, gun:GetPrimaryAmmoType(), true)
	end

	local sidearm = ply:Give("weapon_glock17")

	if IsValid(sidearm) and sidearm.GetMaxClip1 then
		ply:GiveAmmo(sidearm:GetMaxClip1() * 3, sidearm:GetPrimaryAmmoType(), true)
	end

	for _, item in ipairs(swatItems) do
		ply:Give(item)
	end

	local taser = ply:Give("weapon_taser")

	if IsValid(taser) and taser.GetMaxClip1 then
		ply:GiveAmmo(taser:GetMaxClip1() * 3, taser:GetPrimaryAmmoType(), true)
	end

	if ply.organism then
		ply.organism.recoilmul = 0.6
	end

	ply:Give("weapon_hands_sh")
	ply:SelectWeapon("weapon_hands_sh")

	ply:SetSuppressPickupNotices(false)
	ply.noSound = false
end

function MODE:GiveEquipment()
	local token = self.RoundToken

	timer.Simple(0.5, function()
		if MODE.RoundToken ~= token then return end

		for _, ply in player.Iterator() do
			if ply:Team() == MODE.TEAM_VICTIM then
				MODE:GiveVictimLoadout(ply)
			end
		end
	end)
end

-- Re-armed whenever the role assignment changes, so an admin-set Messianic or
-- Paranoid gets working abilities immediately instead of waiting for the next
-- round.
local function FindThreatInSlot(index, ignore, ignore2)
	for ply, i in pairs(MODE.ThreatIndex or {}) do
		if IsValid(ply) and ply ~= ignore and ply ~= ignore2 and i == index then
			return ply
		end
	end

	return nil
end

local function ThreatIndexForRole(roleName)
	for i, name in ipairs(MODE.ThreatNames) do
		if name == roleName then return i end
	end

	return nil
end

local function BroadcastAdminRole(target)
	net.Start("ZB_ScoreboardAdminRole")
		net.WriteEntity(target)
		net.WriteBool(target.isTraitor == true)
		net.WriteBool(target.MainTraitor == true)
		net.WriteString(target.Profession or "")
		net.WriteString(target:GetNWString("OverstimulatedRole", ""))
	net.Broadcast()
end

-- Used by the scoreboard's "Set Threat" option. Keeps the named threat slots
-- consistent and, for an instant change in a live round, actually converts the
-- player into a spawned/equipped threat instead of only changing his team.
function MODE:AdminSetThreat(target, roleName, instant)
	if not IsValid(target) or not target:IsPlayer() then return false end
	if target:Team() == TEAM_SPECTATOR then return false end

	local index = ThreatIndexForRole(roleName)
	if not index then return false end

	self.ThreatIndex = self.ThreatIndex or {}

	local oldIndex = self.ThreatIndex[target]
	local oldRole = target:GetNWString("OverstimulatedRole", "")
	local occupant = FindThreatInSlot(index, target)

	if IsValid(occupant) then
		local occupantRole = occupant:GetNWString("OverstimulatedRole", "")

		self.ThreatIndex[occupant] = nil

		local swapIndex = oldIndex
		if swapIndex and FindThreatInSlot(swapIndex, target, occupant) then
			swapIndex = nil
		end

		if not swapIndex then
			for i = 1, #MODE.ThreatNames do
				if i ~= index and not FindThreatInSlot(i, target, occupant) then
					swapIndex = i
					break
				end
			end
		end

		if swapIndex then
			self.ThreatIndex[occupant] = swapIndex
			occupant:SetNWString("OverstimulatedRole", MODE.ThreatNames[swapIndex])

			if self.ThreatsActivated and zb.ROUND_STATE == 1 then
				self:SpawnThreat(occupant)
			end
		else
			occupant:SetTeam(MODE.TEAM_VICTIM)
			occupant:SetNWString("OverstimulatedRole", "")

			if self.ThreatsActivated and zb.ROUND_STATE == 1 and occupant:Alive() then
				self:GiveVictimLoadout(occupant)
			end
		end

		if occupantRole == "Paranoid" then
			self:EndParanoidMinigame(occupant, true)
		end

		BroadcastAdminRole(occupant)
	end

	self.ThreatIndex[target] = index

	target:SetTeam(MODE.TEAM_THREAT)
	target:SetNWString("OverstimulatedRole", roleName)
	target:SetNetVar("handcuffed", false)
	target.isTraitor = false
	target.MainTraitor = false
	target.isGunner = false
	target.isPolice = false

	if oldRole == "Paranoid" and oldRole ~= roleName then
		self:EndParanoidMinigame(target, true)
	end

	local count = 0
	for ply in pairs(self.ThreatIndex) do
		if IsValid(ply) and ply:Team() == MODE.TEAM_THREAT then
			count = count + 1
		end
	end
	self.ThreatCount = count

	if self.ThreatsActivated and zb.ROUND_STATE == 1 and instant then
		self:SpawnThreat(target)
	elseif target:Alive() then
		-- Threats stay hidden until the normal 20 second spawn window ends.
		target:KillSilent()
	end

	if self.ThreatsActivated then
		self:ArmHallucinationTimers()
	end

	BroadcastAdminRole(target)

	return true
end

function MODE:ArmHallucinationTimers()
	timer.Remove("OverstimulatedMessianicHallucinations")
	timer.Remove("OverstimulatedParanoidAudio")
	timer.Remove("OverstimulatedParanoidMinigameRoll")

	local token = self.RoundToken
	local messianic = FindMessianic()

	if IsValid(messianic) then
		timer.Create("OverstimulatedMessianicHallucinations", HALLUCINATION_INTERVAL, 0, function()
			if MODE.RoundToken ~= token then
				timer.Remove("OverstimulatedMessianicHallucinations")
				return
			end

			SendMessianicHallucination(messianic, token)
		end)

		if cvHallucinationDebug:GetBool() then
			PrintMessage(HUD_PRINTTALK, "[Overstimulated] Hallucination timer armed for " .. messianic:Nick())
		end
	elseif cvHallucinationDebug:GetBool() then
		PrintMessage(HUD_PRINTTALK, "[Overstimulated] Hallucination timer not armed: no living Messianic found")
	end

	local paranoid = FindThreatByRole("Paranoid")

	if IsValid(paranoid) then
		timer.Create("OverstimulatedParanoidAudio", PARANOID_AUDIO_INTERVAL, 0, function()
			if MODE.RoundToken ~= token then
				timer.Remove("OverstimulatedParanoidAudio")
				return
			end

			SendParanoidAudio(paranoid, token)
		end)

		timer.Create("OverstimulatedParanoidMinigameRoll", PARANOID_MINIGAME_INTERVAL, 0, function()
			if MODE.RoundToken ~= token then
				timer.Remove("OverstimulatedParanoidMinigameRoll")
				return
			end

			if MODE.ParanoidMinigames[paranoid] then return end
			if math.random() > PARANOID_MINIGAME_CHANCE then return end

			MODE:StartParanoidMinigame(paranoid)
		end)
	end
end

function MODE:ActivateThreats()
	if self.ThreatsActivated then return end

	self.ThreatsActivated = true
	self.ThreatsSpawnedAt = CurTime()

	for _, ply in ipairs(team.GetPlayers(MODE.TEAM_THREAT)) do
		self:SpawnThreat(ply)
	end

	-- The intro sting fires when the threats actually enter the round, not
	-- when they are picked during intermission.
	SendThreatSound(SOUND_ROUND_START)

	-- Notification timing is handled by the gunshot and countdown triggers:
	-- "What was that?" only on a threat's first shot, "It's not safe here."
	-- only when the countdown starts naturally.

	-- Force the SWAT countdown 15 seconds after the spawn if no gunshot
	-- started it first. RoundThink repeats the check as a safety net.
	timer.Create("OverstimulatedSwatTimeout", SWAT_TRIGGER_DELAY, 1, function()
		if not MODE.ThreatsActivated or MODE.SwatCountdownStarted then return end

		MODE:BeginSwatCountdown("timeout")
	end)

	self:ArmHallucinationTimers()
end

function MODE:BeginSwatCountdown(reason)
	if self.SwatCountdownStarted then return end

	self.SwatCountdownStarted = true

	local delay = self:GetCopArrivalDelay(activePlayerCount())
	self.CopsArrivalDelay = delay
	self.SwatArrivalAt = CurTime() + delay

	SetGlobalFloat("overstimulated_swat_timer_started", 1)
	SetGlobalFloat("overstimulated_arrival_delay", delay)
	SetGlobalFloat("overstimulated_swat_arrival_at", self.SwatArrivalAt)

	-- "It's not safe here." belongs only to the natural (timeout) start. A
	-- gunshot starts the countdown early without giving the victims a warning.
	if reason == "timeout" then
		for _, ply in ipairs(team.GetPlayers(MODE.TEAM_VICTIM)) do
			if IsValid(ply) then
				ply:Notify("It's not safe here.", 0, nil, 0, nil, Color(220, 40, 40))
			end
		end
	end

	if cvSwatDebug:GetBool() then
		PrintMessage(HUD_PRINTTALK, "[Overstimulated] SWAT countdown started (" .. tostring(reason)
			.. "): arrival in " .. delay .. "s")
	end

	timer.Create("OverstimulatedSwatArrival", delay, 1, function()
		MODE:DoSwatArrival()
	end)
end

function MODE:DoSwatArrival()
	if self.CopsArrived then return end

	self.CopsArrived = true

	local candidates = {}

	for _, ply in player.Iterator() do
		if not IsValid(ply) then continue end
		if ply:Team() == MODE.TEAM_THREAT or ply:Team() == TEAM_SPECTATOR then continue end
		if ply:Team() == MODE.TEAM_SWAT then continue end

		-- Only players who died before SWAT arrived can come back as SWAT.
		if not ply:Alive() then
			candidates[#candidates + 1] = ply
		end
	end

	shuffle(candidates)

	if cvSwatDebug:GetBool() then
		PrintMessage(HUD_PRINTTALK, "[Overstimulated] SWAT arrival: " .. #candidates
			.. " dead candidate(s)")
	end

	-- Nobody died before the timer ran out. The victims win by outlasting the
	-- threats; do not drag a random living player in as SWAT.
	if #candidates == 0 then
		if cvSwatDebug:GetBool() then
			PrintMessage(HUD_PRINTTALK, "[Overstimulated] No dead players to promote to SWAT - victims win")
		end

		self:BeginRoundEnd(MODE.TEAM_VICTIM)
		return
	end

	local token = self.RoundToken

	for _, ply in ipairs(candidates) do
		ply:SetTeam(MODE.TEAM_SWAT)
		self:SpawnCop(ply)

		net.Start("overstimulated_swat_intro")
		net.Send(ply)

		timer.Simple(0, function()
			if not IsValid(ply) or MODE.RoundToken ~= token then return end
			if not cvSwatDebug:GetBool() then return end

			PrintMessage(HUD_PRINTTALK, "[Overstimulated] SWAT " .. ply:Nick()
				.. ": class=" .. tostring(ply.PlayerClassName)
				.. " team=" .. tostring(ply:Team())
				.. " alive=" .. tostring(ply:Alive()))
		end)
	end

	self:BeginDetonationCountdown()
end

-- Once SWAT is in, the threats' planted charges start a two minute fuse. The
-- white countdown is shown to everyone and the round ends in a victim win when
-- it reaches zero.
function MODE:BeginDetonationCountdown()
	if self.DetonationStarted then return end

	self.DetonationStarted = true
	self.DetonationAt = CurTime() + DETONATION_DELAY

	SetGlobalFloat("overstimulated_detonation_timer_started", 1)
	SetGlobalFloat("overstimulated_detonation_at", self.DetonationAt)

	local token = self.RoundToken

	timer.Create("OverstimulatedDetonation", DETONATION_DELAY, 1, function()
		if MODE.RoundToken ~= token or zb.ROUND_STATE ~= 1 then return end

		MODE:DetonateThreats()
	end)

	if cvSwatDebug:GetBool() then
		PrintMessage(HUD_PRINTTALK, "[Overstimulated] Detonation fuse armed: " .. DETONATION_DELAY .. "s")
	end
end

function MODE:DetonateThreats()
	local exploded = 0

	for _, ply in ipairs(team.GetPlayers(MODE.TEAM_THREAT)) do
		if IsValid(ply) and ply:Alive() then
			local pos = ply:GetPos() + Vector(0, 0, 24)

			local effect = EffectData()
			effect:SetOrigin(pos)
			effect:SetScale(2)
			util.Effect("Explosion", effect)

			util.BlastDamage(game.GetWorld(), game.GetWorld(), pos, 160, 900)
			if ply:Alive() then ply:Kill() end

			exploded = exploded + 1
		end
	end

	SetGlobalFloat("overstimulated_detonation_timer_started", 0)
	SetGlobalFloat("overstimulated_detonation_at", 0)

	if cvSwatDebug:GetBool() then
		PrintMessage(HUD_PRINTTALK, "[Overstimulated] Detonation: " .. exploded .. " threat(s) exploded")
	end

	self:BeginRoundEnd(MODE.TEAM_VICTIM)
end

-- A player who joins while a round is already running has no team assigned by
-- Intermission().  Put them on the victim side (or SWAT once it has arrived)
-- instead of leaving them on the default team.
hook.Add("PlayerInitialSpawn", "overstimulated_join", function(ply)
	timer.Simple(0.5, function()
		if not IsValid(ply) then return end

		local mode = CurrentRound and CurrentRound()

		if not mode or mode.name ~= "overstimulated" then return end
		if zb.ROUND_STATE == 3 then return end
		if ply:Team() == MODE.TEAM_THREAT then return end

		if zb.ROUND_STATE == 1 and MODE.CopsArrived then
			ply:SetTeam(MODE.TEAM_SWAT)
			MODE:SpawnCop(ply)

			net.Start("overstimulated_swat_intro")
			net.Send(ply)
		else
			ply:SetTeam(MODE.TEAM_VICTIM)
			ply:SetNWString("OverstimulatedRole", "")

			if zb.ROUND_STATE == 1 then
				if not ply:Alive() then
					ply.initialspawn = nil
					ply:Spawn()
				end

				MODE:GiveVictimLoadout(ply)
			end
		end
	end)
end)

function MODE:EntityFireBullets(ent, data)
	if not IsValid(ent) then return end
	if zb.ROUND_STATE ~= 1 then return end
	if not self.ThreatsActivated then return end
	if self.SwatCountdownStarted then return end

	-- Homigrad's custom bullet system fires this hook with the weapon SWEP as
	-- the first argument (see FireLuaBullets in sh_luabullets.lua), not the
	-- shooter. Resolve the actual player from the bullet data or the weapon's
	-- owner, otherwise no gunshot is ever detected.
	local ply = data and data.Attacker
	if not IsValid(ply) or not ply:IsPlayer() then
		ply = ent
		if not ply:IsPlayer() and isfunction(ent.GetOwner) then
			ply = ent:GetOwner()
		end
	end
	if not IsValid(ply) or not ply:IsPlayer() then return end

	-- Only the threat's first shot startles the victims, and only while the
	-- SWAT timer is still unstarted. Any gunshot still brings SWAT in early.
	if ply:Team() == MODE.TEAM_THREAT and not self.WhatWasThatSent then
		self.WhatWasThatSent = true

		for _, victim in ipairs(team.GetPlayers(MODE.TEAM_VICTIM)) do
			if IsValid(victim) then
				victim:Notify("What was that?", 0, nil, 0, nil, Color(220, 40, 40))
			end
		end
	end

	self:BeginSwatCountdown("gunfire")
end

function MODE:PlayerDisconnected(ply)
	self:EndParanoidMinigame(ply, true)
end

-- Decrepit's defense is 0.3x a normal threat's, so incoming damage is scaled
-- by the reciprocal. This is role-only and never touches the victim team.
function MODE:EntityTakeDamage(target, dmginfo)
	if not IsValid(target) or not target:IsPlayer() then return end
	if target:Team() ~= MODE.TEAM_THREAT then return end
	if target:GetNWString("OverstimulatedRole", "") ~= "Decrepit" then return end

	dmginfo:ScaleDamage(1 / DECREPIT_DEFENSE)
end

function MODE:PlayerDeath(ply)
	if not IsValid(ply) then return end
	if zb.ROUND_STATE ~= 1 then return end

	if ply:GetNWString("OverstimulatedRole", "") == "Messianic" then
		timer.Remove("OverstimulatedMessianicHallucinations")
	elseif ply:GetNWString("OverstimulatedRole", "") == "Paranoid" then
		self:EndParanoidMinigame(ply, true)
	end

	-- A threat dying ends the round immediately on the victim side, even when
	-- SWAT has not arrived yet. Do it here instead of waiting for the next
	-- ShouldRoundEnd poll so the result cannot be lost to timing or a missing
	-- activation flag.
	if self.ThreatsActivated and not self.EndDelayActive then
		local tActive = self:CountTeam(MODE.TEAM_THREAT)

		if tActive == 0 then
			self:BeginRoundEnd(MODE.TEAM_VICTIM)
		end
	end

	-- Dead players do not respawn. Only those who died before SWAT arrived
	-- were already promoted in DoSwatArrival; anyone who dies after that stays
	-- dead for the rest of the round.
end

function MODE:GetTeamSpawn()
	return {zb:GetRandomSpawn()}, {zb:GetRandomSpawn()}
end

function MODE:EndRound()
	clearRoundTimers()

	local winner = self.PendingWinner

	if winner == nil then
		local _, vCuffed, vDead, vTotal = self:CountTeam(MODE.TEAM_VICTIM)
		local tActive = self:CountTeam(MODE.TEAM_THREAT)

		if tActive == 0 then
			winner = MODE.TEAM_VICTIM
		elseif vTotal > 0 and vDead == vTotal then
			winner = MODE.TEAM_THREAT
		elseif vTotal > 0 and vCuffed == vTotal then
			winner = MODE.TEAM_SWAT
		end
	end

	-- Victims and SWAT share the victory when the threats are neutralized, so
	-- both teams are rewarded (SWAT may not have arrived yet, in which case
	-- there simply are no SWAT players to reward). A fully cuffed victim team
	-- is a SWAT-only win and is handled by the fallback below.
	local function isWinner(ply)
		if winner == MODE.TEAM_VICTIM then
			return ply:Team() == MODE.TEAM_VICTIM or ply:Team() == MODE.TEAM_SWAT
		end

		return ply:Team() == winner
	end

	if winner ~= nil then
		for _, ply in player.Iterator() do
			if not IsValid(ply) then continue end

			if isWinner(ply) then
				ply:GiveExp(math.random(15, 30))
				ply:GiveSkill(math.Rand(0.1, 0.15))
			else
				ply:GiveSkill(-math.Rand(0.05, 0.1))
			end
		end
	end

	self.EndDelayActive = false
	self.EndDelayAt = nil
	self.PendingWinner = nil
end

function MODE.GuiltCheck(attacker, victim, add, harm, amt)
	if not IsValid(attacker) or not IsValid(victim) then
		return 1, false
	end

	if attacker == victim then
		return 1, false
	end

	if attacker:Team() == victim:Team() and attacker:Team() ~= TEAM_SPECTATOR then
		return 4, false
	end

	return 1, false
end
