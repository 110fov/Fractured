-- Continuous drag-scrape audio for faked players.
-- sv_ragdoll_fall_sounds.lua marks a moving fake body with HG_PlayerScrape,
-- its speed and rough/smooth choice. Audio is client-side so each player
-- hears a spatially positioned loop without one Sound() per server tick.

if not CLIENT then return end

local SCRAPE_ROUGH = "physics/body/body_medium_scrape_rough_loop1.wav"
local SCRAPE_SMOOTH = "physics/body/body_medium_scrape_smooth_loop1.wav"

local channels = {}
local owners = {}
local retryAt = {}
local stillSince = {}
local stalled = {}

local function stopChannel(id)
	local chan = channels[id]
	channels[id] = nil
	owners[id] = nil
	retryAt[id] = nil
	stillSince[id] = nil
	if not chan then return end
	pcall(function() chan:Stop() end)
end

local function isPlaying(chan)
	if not chan then return false end
	local ok, playing = pcall(function() return chan:IsPlaying() end)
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

hook.Add("Think", "HG_FakeRagdollScrapeLoop", function()
	local enabled = GetConVar("hg_fallsounds_enabled")
	if enabled and not enabled:GetBool() then
		for id in pairs(channels) do stopChannel(id) end
		return
	end

	local volumeCvar = GetConVar("hg_fallsounds_volume")
	local volumeMul = volumeCvar and math.Clamp(volumeCvar:GetFloat(), 0.1, 0.7) or 1
	local now = CurTime()

	for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
		local id = rag:EntIndex()
		if not rag:GetNWBool("HG_PlayerScrape", false) then
			if channels[id] then stopChannel(id) end
			continue
		end

		local speed = rag:GetNWFloat("HG_PlayerScrapeSpeed", 0)
		if speed < 20 then
			stopChannel(id)
			stalled[id] = nil
			continue
		end

		if (stalled[id] or 0) > now then
			if channels[id] then stopChannel(id) end
			continue
		elseif stalled[id] then
			stalled[id] = nil
			stillSince[id] = now - 1
		end

		-- The networked scrape speed can stick for a tick or two after the
		-- body wedges itself on the floor. If the actual physics has stopped,
		-- kill the loop instead of leaving it repeating at the first contact
		-- point forever.
		local phys = rag:GetPhysicsObject()
		local moveSpeed = IsValid(phys) and phys:GetVelocity():Length() or 0
		if moveSpeed < 6 then
			stillSince[id] = stillSince[id] or now
			if now - stillSince[id] > 0.5 then
				stopChannel(id)
				stalled[id] = now + 1.5
				continue
			end
		else
			stillSince[id] = nil
		end

		local pos
		local bone = rag:LookupBone("ValveBiped.Bip01_Pelvis")
		if bone and bone >= 0 then pos = rag:GetBonePosition(bone) end
		pos = pos or rag:GetPos()

		local path = rag:GetNWBool("HG_PlayerScrapeRough", false) and SCRAPE_ROUGH or SCRAPE_SMOOTH
		local volume = math.Clamp(speed / 1800, 0.015, 0.07) * volumeMul
		local pitch = math.Clamp(105 - speed * 0.04, 85, 105)

		local chan = channels[id]
		if owners[id] ~= rag then
			stopChannel(id)
			chan = nil
		end

		if not isPlaying(chan) and (retryAt[id] or 0) <= now then
			if not file.Exists("sound/" .. path, "GAME") then
				-- A client that does not have the sound pack should stay
				-- silent instead of spamming failed sound loads.
				channels[id] = nil
				owners[id] = nil
				chan = nil
				retryAt[id] = now + 2
			else
				local ok, newChan = pcall(sound.Play, path, pos, 60, pitch, volume)
				if ok and newChan then
					channels[id] = newChan
					owners[id] = rag
					chan = newChan
					retryAt[id] = nil
				else
					channels[id] = nil
					owners[id] = nil
					chan = nil
					retryAt[id] = now + 2
				end
			end
		end

		updateChannel(chan, pos, volume, pitch)
	end

	-- Drop channels whose ragdoll was removed, stopped moving, or stopped
	-- being a fake body.
	for id in pairs(channels) do
		local rag = Entity(id)
		if not IsValid(rag) or not rag:GetNWBool("HG_PlayerScrape", false) then
			stopChannel(id)
		end
	end
end)

hook.Add("ShutDown", "HG_FakeRagdollScrapeStop", function()
	for id in pairs(channels) do stopChannel(id) end
end)

