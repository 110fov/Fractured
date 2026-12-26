local CurTime = CurTime
local mRandom = math.random
local mRand = math.Rand
local mClamp = math.Clamp
local mRound = math.Round
local mAbs = math.abs
local WorldToLocal = WorldToLocal
local VectorRand = VectorRand
local vector_up = vector_up

local hg_body_scrape = CreateConVar("hg_body_scrape", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_NOTIFY), "Ragdolls scraping on the ground get cuts, slashes and blood", 0, 1)

-- One limit for all of it: no sound, no pain and no cut below the speed that takes the skin
-- off. The sound used to start at 90, which is somebody shifting about on the floor. The whole
-- body has to go that fast (a flailing arm does not count) and keep going for a moment
-- (a landing or a bounce does not count either).
local cvSpeed = CreateConVar("hg_scrape_speed", "420", FCVAR_ARCHIVE, "How fast a body has to slide over the floor to be scraped open, sound included", 100, 2000)
local SLIDE_SUSTAIN = 0.05 -- (the floor takes about 65 off the speed every tick)
local SLIDE_GAP = 0.3
local SCRAPE_CUT_CHANCE = 0.4

-- Fractured: the loop file. The old path (rem_scrapeloop.mp3) never existed,
-- so the loop was silent. An mp3 has no loop points, so the manager below
-- restarts it when it runs out. Checked once; missing file = no loop sound
-- (and the client fallback loop in fake/cl_ragdoll_scrape.lua takes over).
local SCRAPE_LOOP = "fractured/scrapeloop.mp3"
local scrapeLoopOK = file.Exists("sound/" .. SCRAPE_LOOP, "GAME")
-- seconds the file runs at normal pitch: a sound patch never says that an mp3 is over, and
-- the server reads the length of an mp3 wrong (it says 1.9)
local LOOP_LEN = 5
local function Loud(speed) return mClamp(0.45 + ((speed or 0) - 400) / 900, 0.45, 0.95) end
local function Tone(speed) return mClamp(62 + (speed or 0) / 8, 70, 140) end
hg.ScrapeLoopSound = scrapeLoopOK and SCRAPE_LOOP or nil

local activeLoops = {}

local tr = {}

-- A getup animation drags the body across the floor on purpose. That is not a
-- real scrape: counting it added pain (which could cancel the getup) and
-- started the loud scrape loop on every stand-up.
local function IsGetupAnimating(rag)
	if not IsValid(rag) then return false end
	if rag.hgPoopSeizure then return true end
	if rag.hgGetupNoScrape then return true end
	if IsValid(rag.AnimModule) then return true end
	local owner = hg and hg.RagdollOwner and hg.RagdollOwner(rag)
	if IsValid(owner) then
		return IsValid(owner.GetupAnim)
			or (owner.GetupRaising and true)
			or (owner.GetNWFloat and owner:GetNWFloat("InGetup", 0) > CurTime())
	end
	return false
end

local ROUGH_MATS = { [MAT_CONCRETE] = true, [MAT_DIRT] = true, [MAT_SAND] = true, [MAT_GRASS] = true,
	[MAT_SNOW] = true, [MAT_TILE] = true, [MAT_METAL] = true, [MAT_GRATE] = true }

local function doScrape(rag, boneIndex, hitPos, hitNormal, vel, matType)
	if not hg_body_scrape:GetBool() then return end
	if IsGetupAnimating(rag) then return end
	if not IsValid(rag) or rag.welds then return end
	if not vel then return end

	local normal = hitNormal or vector_up
	local normalVel = vel:Dot(normal)
	local tangential = vel - normal * normalVel
	local speed = tangential:Length()

	-- a slide: moving along the floor, not into it (landings / bounces)
	local need = cvSpeed:GetFloat()
	if speed < need or speed * 0.7 < mAbs(normalVel) or rag:GetVelocity():Length() < need * 0.75 then return end

	local time = CurTime()
	if time - (rag.hgSlideLast or 0) > SLIDE_GAP then rag.hgSlideStart = time end
	rag.hgSlideLast = time
	if time - (rag.hgSlideStart or time) < SLIDE_SUSTAIN then return end

	rag.scrapeuntil = time + 0.25
	rag.scrapespeed = speed
	if matType then rag.scraperough = ROUGH_MATS[matType] or false end
	activeLoops[rag] = true

	if (rag.nextscrape or 0) > time then return end
	rag.nextscrape = time + 0.6 - mClamp(speed / 2000, 0, 1) * 0.15 + mRand(0, 0.2)

	if boneIndex < 0 or boneIndex == nil then boneIndex = 0 end

	local boneName = rag:GetBoneName(boneIndex) or ""
	if boneName == "" or not boneName:find("Bip01") then return end

	local org = rag.organism
	if not org then
		local ply = hg.RagdollOwner(rag)
		if IsValid(ply) and ply.organism then
			org = ply.organism
			rag.organism = org
		end
	end

	local cuts = 0

	if org and org.wounds and not org.superfighter and not hg.BoneLost(org, boneName) then
		local bonePos, boneAng = rag:GetBonePosition(boneIndex)

		if bonePos then
			local roll = mRandom()

			if roll < SCRAPE_CUT_CHANCE then
				cuts = mRandom(1, mClamp(mRound(speed / 250), 1, 3))
				local bleed = speed * mRand(0.025, 0.055)
				local _, localAng = WorldToLocal(bonePos, (-normal):Angle(), bonePos, boneAng)

				for _ = 1, cuts do
					local cut = {bleed * mRand(0.7, 1.3) / 2, VectorRand(-3, 3), localAng, boneName, CurTime()}
					cut.scrape = true

					if #org.wounds < 30 then
						table.insert(org.wounds, cut)
					else
						if org.wounds[1] then org.wounds[1][1] = org.wounds[1][1] + bleed / 2 end
					end
				end

				table.sort(org.wounds, function(a, b) return a[1] > b[1] end)

				local owner = org.owner
				if IsValid(owner) then
					timer.Create("WoundsSend" .. owner:EntIndex(), 0.1, 1, function()
						if IsValid(owner) then
							owner:SetNetVar("wounds", org.wounds)
							if IsValid(owner.RagdollDeath) then owner.RagdollDeath:SetNetVar("wounds", org.wounds) end
						end
					end)
				end

				org.slashwounds = org.slashwounds + cuts
			else
				org.bruises = (org.bruises or 0) + 1
			end

			org.painadd = (org.painadd or 0) + mClamp(speed * 0.01, 0, 8)
			org.fearadd = (org.fearadd or 0) + 0.1
		else
			cuts = 0
		end

		if cuts > 0 then
			local decalpos = math.Round(hitPos[1]) .. ":" .. math.Round(hitPos[2]) .. ":" .. math.Round(hitPos[3])
			if rag.lastscrapedecal ~= decalpos then
				rag.lastscrapedecal = decalpos
				util.Decal("Normal.Blood2" .. mRandom(1, 5), hitPos + normal * 2, hitPos - normal * 2)
			end
		end
	end

	hook.Run("Ragdoll Scrape", rag, boneIndex, hitPos, normal, speed, cuts)
end

local function onCollide(rag, data)
	if not data.HitEntity:IsWorld() then return end
	-- (nearly every touch is far too slow for it: no need to find out which part it was)
	local fast, need = data.OurOldVelocity, cvSpeed:GetFloat()
	if fast and fast:LengthSqr() < need * need then return end

	local phys = data.PhysObj1
	if not (IsValid(phys) and phys:GetEntity() == rag) then
		phys = data.PhysObj2
		if not (IsValid(phys) and phys:GetEntity() == rag) then phys = nil end
	end

	-- PhysObj has no GetID (that call errored on every collision): find
	-- the physics object's index by comparison instead
	local physIdx
	if phys then
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			if rag:GetPhysicsObjectNum(i) == phys then physIdx = i break end
		end
	end
	local boneIndex = physIdx and rag:TranslatePhysBoneToBone(physIdx) or mRandom(0, math.max(rag:GetPhysicsObjectCount() - 1, 0))

	doScrape(rag, boneIndex, data.HitPos, data.HitNormal, data.OurOldVelocity or rag:GetVelocity())
end

hook.Add("OnEntityCreated", "BodyScrapeInit", function(ent)
	if ent:GetClass() ~= "prop_ragdoll" then return end

	timer.Simple(0, function()
		if not IsValid(ent) then return end
		ent:AddCallback("PhysicsCollide", onCollide)
		-- A scrape loop is owned by the ragdoll. When the body is removed (getup,
		-- cleanup, map change), CreateSound can otherwise keep playing at the
		-- last position forever. Stop it explicitly on removal.
		ent:CallOnRemove("hg_scrape_stop", function(rag)
			if rag.scrapeloop then
				pcall(function() rag.scrapeloop:Stop() end)
				rag.scrapeloop = nil
			end
			activeLoops[rag] = nil
		end)
	end)
end)

local nextscrapethink = 0

hook.Add("Think", "BodyScrapeThink", function()
	if not hg_body_scrape:GetBool() then return end

	local time = CurTime()
	if nextscrapethink > time then return end
	nextscrapethink = time + 0.03

	local checked = {}

	local function checkRag(rag)
		if not IsValid(rag) or checked[rag] then return end
		checked[rag] = true
		if IsGetupAnimating(rag) then return end

		local vellen = rag:GetVelocity():Length()
		if vellen < cvSpeed:GetFloat() * 0.75 then return end

		local mins, maxs = rag:OBBMins(), rag:OBBMaxs()
		local obbheight = maxs[3] - mins[3]
		local pelvis = rag:GetPhysicsObjectNum(0)
		local pelvisUp = IsValid(pelvis) and pelvis:GetAngles():Up() or vector_up
		if math.abs(pelvisUp:Dot(vector_up)) > 0.75 and obbheight > 45 then return end

		local physCount = rag:GetPhysicsObjectCount()
		if physCount < 1 then return end

		-- the hips first, they are what lies on the floor; then another part, a new one each time
		local idx = (rag.scrapeidx or 0) % math.max(physCount - 1, 1) + 1
		rag.scrapeidx = idx
		for i = 1, 2 do
			local part = i == 1 and 0 or idx
			local phys = rag:GetPhysicsObjectNum(part)
			local vel = IsValid(phys) and phys:GetVelocity()
			if vel and vel:Length() >= cvSpeed:GetFloat() then
				local pos = phys:GetPos()
				tr.start = pos + vector_up * 2
				tr.endpos = pos - vector_up * 12
				tr.filter = rag
				local result = util.TraceLine(tr)
				if result.HitWorld and 14 * result.Fraction <= 12 then
					local hitNormal = result.HitNormal
					if hitNormal:IsZero() then hitNormal = vector_up end
					doScrape(rag, rag:TranslatePhysBoneToBone(part), result.HitPos, hitNormal, vel, result.MatType)
				end
			end
		end
	end

	for _, ply in ipairs(player.GetAll()) do
		local rag = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply:GetNWEntity("RagdollDeath")
		if IsValid(rag) then checkRag(rag) end
	end

	for ent in pairs(hg.organism.list) do
		if ent:IsRagdoll() then checkRag(ent) end
	end
end)

timer.Create("hg_scrapeloopmanager", 0.05, 0, function()
	local time = CurTime()

	for rag in pairs(activeLoops) do
		if not IsValid(rag) then
			-- The ragdoll is gone, but its CSoundPatch may still be alive and
			-- stuck at the last scrape position. Stop it before dropping it.
			if rag.scrapeloop then
				pcall(function() rag.scrapeloop:Stop() end)
				rag.scrapeloop = nil
			end
			activeLoops[rag] = nil
			continue
		end

		local snd = rag.scrapeloop

		-- A ragdoll can spin or wobble with a high reported velocity while
		-- staying in the same spot; the scrape Think then renews scrapeuntil
		-- every tick and the loop replays forever at one point. Watch the
		-- pelvis position, not velocity, and cut it off when it is stuck.
		local phys0 = rag:GetPhysicsObject()
		local pos0 = IsValid(phys0) and phys0:GetPos() or nil
		if pos0 then
			local lastPos = rag.hgScrapePos
			if lastPos and pos0:DistToSqr(lastPos) < 4 then
				rag.hgScrapeStill = rag.hgScrapeStill or time
				if time - rag.hgScrapeStill > 0.6 then rag.scrapeuntil = 0 end
			else
				rag.hgScrapeStill = nil
			end
			rag.hgScrapePos = pos0
		end

		if not scrapeLoopOK then
			-- no loop file installed: flag the body for the client loop
			-- (fake/cl_ragdoll_scrape.lua plays the HL2 body scrape loops).
			-- Networked only when something changes.
			local on = (rag.scrapeuntil or 0) > time
			if on ~= (rag.hgScrapeNW or false) then
				rag.hgScrapeNW = on
				rag:SetNWBool("HG_PlayerScrape", on)
			end
			if on then
				local spd = mRound((rag.scrapespeed or 0) / 25) * 25
				if spd ~= rag.hgScrapeNWSpeed then
					rag.hgScrapeNWSpeed = spd
					rag:SetNWFloat("HG_PlayerScrapeSpeed", spd)
				end
				local rough = rag.scraperough ~= false
				if rough ~= rag.hgScrapeNWRough then
					rag.hgScrapeNWRough = rough
					rag:SetNWBool("HG_PlayerScrapeRough", rough)
				end
			else
				activeLoops[rag] = nil
			end
		elseif (rag.scrapeuntil or 0) > time then
			if not snd then
				snd = CreateSound(rag, SCRAPE_LOOP)
				snd:SetSoundLevel(75)
				rag.scrapevol = Loud(rag.scrapespeed) * 0.7
				snd:PlayEx(rag.scrapevol, Tone(rag.scrapespeed))
				rag.scrapeloop = snd
				rag.scrapeplayed = 0
			end

			-- louder the faster it goes
			rag.scrapevol = math.Approach(rag.scrapevol or 0, Loud(rag.scrapespeed), 0.125)
			local tone = Tone(rag.scrapespeed)
			-- the end of the file: from the start again
			rag.scrapeplayed = (rag.scrapeplayed or 0) + 0.05 * tone / 100
			if rag.scrapeplayed >= LOOP_LEN - 0.06 then
				rag.scrapeplayed = 0
				snd:Stop()
				snd:PlayEx(rag.scrapevol, tone)
			end
			snd:ChangeVolume(rag.scrapevol, 0)
			snd:ChangePitch(tone, 0.1)
		else
			if snd then
				rag.scrapevol = (rag.scrapevol or 0) - 0.1

				if rag.scrapevol <= 0 then
					snd:Stop()
					rag.scrapeloop = nil
					activeLoops[rag] = nil
				else
					snd:ChangeVolume(rag.scrapevol, 0)
				end
			else
				activeLoops[rag] = nil
			end
		end
	end
end)
