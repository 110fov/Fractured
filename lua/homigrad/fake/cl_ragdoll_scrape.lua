-- Continuous drag-scrape audio for faked players.
-- sv_ragdoll_fall_sounds.lua marks a moving fake body with HG_PlayerScrape,
-- its speed and rough/smooth choice. Audio is client-side so each player
-- hears a spatially positioned loop without one Sound() per server tick.

if not CLIENT then return end

local SCRAPE_ROUGH = "physics/body/body_medium_scrape_rough_loop1.wav"
local SCRAPE_SMOOTH = "physics/body/body_medium_scrape_smooth_loop1.wav"

local function IsRagdollEntity(ent)
	if not IsValid(ent) then return false end
	return ent:IsRagdoll() or ent:GetClass() == "prop_ragdoll"
end

-- The engine's own full-volume physics body impact is what makes a ragdoll
-- explode with a loud thud the instant it touches the floor. All ragdoll
-- physics/impact audio is swallowed on the client as well as the server.
-- Scrape loops are the only ragdoll floor audio kept.
-- Engine scrape loops can arrive with the world as the emitter. Catch those by
-- position so they cannot loop at the body's contact point.
local function NearRagdoll(pos)
	if not isvector(pos) then return false end

	for _, rag in ipairs(ents.FindInSphere(pos, 90)) do
		if IsRagdollEntity(rag) then return true end
	end

	return false
end

-- Supersede the standalone copy if it loaded first.
hook.Remove("EntityEmitSound", "HG_BlockRagdollPhysicsAudio")
hook.Add("EntityEmitSound", "HG_BlockRagdollBodyImpact", function(data)
	if hg.hitSoundOpen then return end -- a punch or a kick (hg.HitSound)
	local ent = data.Entity
	local body = IsRagdollEntity(ent)
	if not body and IsValid(ent) and not ent:IsWorld() then return end
	local snd = string.lower(tostring(data.SoundName or "")):gsub("\\", "/")

	-- Engine scrape loops can arrive with the world as the emitter. Catch those
	-- by position so they cannot loop at the body's contact point.
	local nearWorldPhysics = not body
		and snd:find("physics/", 1, true)
		and NearRagdoll(data.Pos)

	if not body and not nearWorldPhysics then return end
	if snd:find("fractured/scrapeloop", 1, true) then return end -- our own loop (sv_scrape.lua)
	-- Engine surface scrape loops can get stuck repeating forever when a body
	-- wedges on the floor. The custom drag loop below is played with
	-- sound.Play, so blocking these does not remove the intended scrape audio.
	if snd:find("physics/", 1, true) then return false end
	if snd:find("scrape", 1, true) then return false end
	if snd:find("impact", 1, true) then return false end
	if snd:find("body_medium", 1, true)
		or snd:find("flesh_impact", 1, true)
		or snd:find("concrete_impact", 1, true)
		or snd:find("plastic_impact", 1, true)
		or snd:find("boulder_impact", 1, true) then
		return false
	end
end)

local channels = {}
local owners = {}
local pending = {}
local retryAt = {}
local stillSince = {}
local stalled = {}
local startedAt = {}

local function stopChannel(id)
	local chan = channels[id]
	channels[id] = nil
	owners[id] = nil
	pending[id] = nil
	retryAt[id] = nil
	stillSince[id] = nil
	startedAt[id] = nil
	if not chan then return end

	-- Mute first. Some IGModAudioChannel stops silently fail, and a failed Stop
	-- used to orphan the channel: it kept looping forever at the last position
	-- with no handle left to stop it. Muting guarantees silence either way.
	pcall(function() chan:SetVolume(0) end)
	pcall(function() chan:Stop() end)
end

local function isPlaying(chan)
	if not chan then return false end
	-- IGModAudioChannel has no IsPlaying (that call always failed): use GetState
	local ok, playing = pcall(function() return IsValid(chan) and chan:GetState() == GMOD_CHANNEL_PLAYING end)
	return ok and playing
end

local function updateChannel(chan, pos, volume, pitch)
	if not chan then return end
	pcall(function() chan:SetPos(pos) end)
	pcall(function() chan:SetVolume(volume) end)
	-- IGModAudioChannel exposes SetPlaybackRate rather than SetPitch on
	-- some branches; rate 1.0 is the original pitch.
	pcall(function() chan:SetPlaybackRate(pitch / 100) end)
end

-- Fractured: the server scrape loop (sv_scrape.lua, sound/fractured/
-- scrapeloop.mp3) covers every ragdoll now. When that file is installed this
-- client loop stands down, so faked players don't get two scrape sounds.
local serverLoopFile = file.Exists("sound/fractured/scrapeloop.mp3", "GAME")

local function processRagdoll(rag, now, volumeMul)
	local id = rag:EntIndex()
	if owners[id] and owners[id] ~= rag then
		stopChannel(id)
		stalled[id] = nil
	end
	if not rag:GetNWBool("HG_PlayerScrape", false) then
		if not owners[id] and not stalled[id] then return end
		stopChannel(id)
		stalled[id] = nil
		return
	end

	local speed = rag:GetNWFloat("HG_PlayerScrapeSpeed", 0)
	if speed < 20 then
		stopChannel(id)
		stalled[id] = nil
		return
	end

	-- Safety net: a looping audio channel that somehow keeps running after
	-- the body has stopped must not follow the player around forever.
	if startedAt[id] and now - startedAt[id] > 8 then
		stopChannel(id)
		stalled[id] = now + 1.5
		return
	end

	if (stalled[id] or 0) > now then
		if channels[id] then stopChannel(id) end
		return
	elseif stalled[id] then
		stalled[id] = nil
		stillSince[id] = now - 1
	end

	-- The networked scrape speed can stick for a tick or two after the
	-- body wedges itself on the floor. If the actual physics has stopped,
	-- kill the loop instead of leaving it repeating at the first contact
	-- point forever.
	-- fractured: measured from the pelvis bone. A server ragdoll's
	-- clientside physics object is not simulated (velocity 0), so the old
	-- check muted every loop after half a second.
	local pb = rag:LookupBone("ValveBiped.Bip01_Pelvis")
	local pp = pb and pb >= 0 and rag:GetBonePosition(pb) or rag:GetPos()
	local last = rag.hgScrapeLastPos
	local dtf = FrameTime()
	local moveSpeed = (last and dtf > 0) and (pp:Distance(last) / dtf) or speed
	rag.hgScrapeLastPos = pp
	if moveSpeed < 6 then
		stillSince[id] = stillSince[id] or now
		if now - stillSince[id] > 0.5 then
			stopChannel(id)
			stalled[id] = now + 1.5
			return
		end
	else
		stillSince[id] = nil
	end

	local pos = pp

	local path = rag:GetNWBool("HG_PlayerScrapeRough", false) and SCRAPE_ROUGH or SCRAPE_SMOOTH
	-- fractured: was 0.06-0.20, barely audible
	local volume = math.Clamp(0.3 + speed / 1500, 0.3, 0.75) * volumeMul
	local pitch = math.Clamp(105 - speed * 0.04, 85, 105)

	local chan = channels[id]
	-- Keep ownership during loading and retries, even without a live channel.
	owners[id] = rag
	if chan and not isPlaying(chan) then
		stopChannel(id)
		owners[id] = rag
		chan = nil
	end

	if not chan and not pending[id] and (retryAt[id] or 0) <= now then
		if not file.Exists("sound/" .. path, "GAME") then
			-- A client that does not have the sound pack should stay
			-- silent instead of spamming failed sound loads.
			channels[id] = nil
			chan = nil
			retryAt[id] = now + 2
		else
			-- Fractured fix: sound.Play returns nothing, so the old code
			-- never got a channel back, re-fired a looping wav every 2 s
			-- and could never stop any of them. PlayFile gives a real,
			-- stoppable IGModAudioChannel.
			local request = {}
			pending[id] = request
			retryAt[id] = now + 2
			sound.PlayFile("sound/" .. path, "3d noplay", function(newChan)
				if pending[id] ~= request then
					if IsValid(newChan) then newChan:Stop() end
					return
				end
				pending[id] = nil
				if not IsValid(newChan) then return end
				local enabled = GetConVar("hg_fallsounds_enabled")
				if (enabled and not enabled:GetBool()) or not IsValid(rag) or channels[id]
					or not rag:GetNWBool("HG_PlayerScrape", false) or rag:GetNWFloat("HG_PlayerScrapeSpeed", 0) < 20 then
					newChan:Stop()
					return
				end
				newChan:SetPos(pos)
				newChan:Set3DFadeDistance(150, 1200)
				newChan:SetVolume(volume)
				newChan:SetPlaybackRate(pitch / 100)
				newChan:EnableLooping(true)
				newChan:Play()
				channels[id] = newChan
				owners[id] = rag
				startedAt[id] = CurTime()
				retryAt[id] = nil
			end)
		end
	end

	updateChannel(chan, pos, volume, pitch)
end

hook.Add("Think", "HG_FakeRagdollScrapeLoop", function()
	local enabled = GetConVar("hg_fallsounds_enabled")
	if serverLoopFile or (enabled and not enabled:GetBool()) then
		for id in pairs(owners) do stopChannel(id) end
		return
	end

	local volumeCvar = GetConVar("hg_fallsounds_volume")
	local volumeMul = volumeCvar and math.Clamp(volumeCvar:GetFloat(), 0.1, 1.0) or 1
	local now = CurTime()

	for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
		processRagdoll(rag, now, volumeMul)
	end

	-- Drop channels whose ragdoll was removed, stopped moving, or stopped
	-- being a fake body. Hard-cap their lifetime too, so a channel that keeps
	-- getting renewed while the body jitters in place still dies.
	for id in pairs(owners) do
		local rag = Entity(id)
		if rag ~= owners[id] or not IsValid(rag) or not rag:GetNWBool("HG_PlayerScrape", false) then
			stopChannel(id)
		elseif startedAt[id] and now - startedAt[id] > 10 then
			stopChannel(id)
			stalled[id] = now + 2
		end
	end
end)

hook.Add("ShutDown", "HG_FakeRagdollScrapeStop", function()
	for id in pairs(owners) do stopChannel(id) end
end)

print("[scrape] client drag loop restored v2 loaded")
