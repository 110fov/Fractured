local CurTime = CurTime
local mRandom = math.random
local mRand = math.Rand
local mClamp = math.Clamp
local mRound = math.Round
local mAbs = math.abs
local WorldToLocal = WorldToLocal
local VectorRand = VectorRand
local vector_up = vector_up

local SCRAPE_SOUND = "scrapeloop.mp3"

if SERVER then
	resource.AddFile("sound/" .. SCRAPE_SOUND)
	util.PrecacheSound(SCRAPE_SOUND)
end

local hg_body_scrape = CreateConVar("hg_body_scrape", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_NOTIFY), "Ragdolls scraping on the ground get cuts, slashes and blood", 0, 1)

local minScrapeSpeed = 200

local activeLoops = {}

local function IsFakePlayerRagdoll(rag)
	local owner = (hg and hg.RagdollOwner and hg.RagdollOwner(rag)) or rag.ply
	return IsValid(owner) and owner:IsPlayer() and owner.FakeRagdoll == rag
end

local tr = {
	mask = MASK_SOLID,
}

local function startScrapeLoop(rag, speed)
	-- Fake players are alive and get the continuous client-side drag loop
	-- (cl_ragdoll_scrape). Do not set scrapeuntil for them: that marker was
	-- clearing HG_PlayerScrape and making their scrape audio disappear.
	-- Death bodies have no client loop, so they use the server scrapeloop.
	if IsFakePlayerRagdoll(rag) then return end

	rag.scrapeuntil = CurTime() + 0.4
	rag.scrapespeed = speed
	activeLoops[rag] = true
end

local function doScrape(rag, boneIndex, hitPos, hitNormal, vel)
	if not hg_body_scrape:GetBool() then return end
	if not IsValid(rag) or rag.welds then return end
	if IsValid(rag.AnimModule) then return end

	if not isvector(vel) then vel = rag:GetVelocity() end
	if not isvector(hitPos) then hitPos = rag:GetPos() end
	if not isvector(hitNormal) or hitNormal:IsZero() then hitNormal = vector_up end

	local normal = hitNormal
	local normalVel = vel:Dot(normal)
	local tangential = vel - normal * normalVel
	local speed = tangential:Length()

	if speed < minScrapeSpeed or speed * 0.7 < mAbs(normalVel) then return end

	if boneIndex == nil or boneIndex < 0 then boneIndex = 0 end

	local boneName = rag:GetBoneName(boneIndex) or ""
	if boneName == "" or not boneName:find("Bip01", 1, true) then return end

	local time = CurTime()
	if (rag.nextscrape or 0) > time then return end
	rag.nextscrape = time + 0.55 - mClamp(speed / 2000, 0, 1) * 0.15 + mRand(0, 0.15)

	startScrapeLoop(rag, speed)

	local org = rag.organism
	if not org then
		local ply = hg.RagdollOwner(rag) or (IsValid(rag.ply) and rag.ply)
		if IsValid(ply) and ply.organism then
			org = ply.organism
			rag.organism = org
		end
	end

	local cuts = 0

	if org then
		org.wounds = org.wounds or {}
		org.slashwounds = org.slashwounds or 0

		local amputationFlag = hg.amputeetable and hg.amputeetable[boneName]
		local amputated = amputationFlag and org[amputationFlag .. "amputated"]

		if not org.superfighter and not amputated then
			local bonePos, boneAng = rag:GetBonePosition(boneIndex)

			if bonePos then
				local roll = mRandom()

				if roll < 0.45 then
					cuts = mRandom(1, mClamp(mRound(speed / 250), 1, 3))
					local bleed = speed * mRand(0.025, 0.055)
					local _, localAng = WorldToLocal(bonePos, (-normal):Angle(), bonePos, boneAng or rag:GetAngles())

					for _ = 1, cuts do
						local cut = { bleed * mRand(0.7, 1.3) / 2, VectorRand(-3, 3), localAng, boneName, CurTime() }
						cut.scrape = true

						if #org.wounds < 30 then
							table.insert(org.wounds, cut)
						else
							if org.wounds[1] then org.wounds[1][1] = org.wounds[1][1] + bleed / 2 end
						end
					end

					table.sort(org.wounds, function(a, b) return a[1] > b[1] end)

					local owner = org.owner
					if not IsValid(owner) then owner = IsValid(rag.ply) and rag.ply or nil end
					if IsValid(owner) then
						timer.Create("WoundsSend" .. owner:EntIndex(), 0.1, 1, function()
							if IsValid(owner) then
								owner:SetNetVar("wounds", org.wounds)
								if IsValid(owner.RagdollDeath) then
									owner.RagdollDeath:SetNetVar("wounds", org.wounds)
								end
							end
						end)
					end

					org.slashwounds = org.slashwounds + cuts
				else
					org.bruises = (org.bruises or 0) + 1
				end

				org.painadd = (org.painadd or 0) + mClamp(speed * 0.01, 0, 8)
				org.fearadd = (org.fearadd or 0) + 0.1
			end
		end

		if cuts > 0 and isvector(hitPos) then
			local decalpos = mRound(hitPos[1]) .. ":" .. mRound(hitPos[2]) .. ":" .. mRound(hitPos[3])
			if rag.lastscrapedecal ~= decalpos then
				rag.lastscrapedecal = decalpos
				util.Decal("Normal.Blood2" .. mRandom(1, 5), hitPos + normal * 2, hitPos - normal * 2)
			end
		end
	end

	hook.Run("Ragdoll Scrape", rag, boneIndex, hitPos, normal, speed, cuts)
end

local function onCollide(rag, data)
	if not IsValid(rag) or not data then return end
	if IsValid(rag.AnimModule) then return end

	local hit = data.HitEntity
	if not IsValid(hit) or not hit:IsWorld() then return end

	local phys = data.PhysObject
	if not (IsValid(phys) and phys:GetEntity() == rag) then
		phys = data.PhysObj1
		if not (IsValid(phys) and phys:GetEntity() == rag) then
			phys = data.PhysObj2
			if not (IsValid(phys) and phys:GetEntity() == rag) then phys = nil end
		end
	end

	local boneIndex = 0
	if IsValid(phys) then
		local index = rag:TranslatePhysBoneToBone(phys:GetID())
		if index and index >= 0 then boneIndex = index end
	end

	local vel = data.OurOldVelocity
	if not isvector(vel) then vel = rag:GetVelocity() end

	doScrape(rag, boneIndex, data.HitPos or (IsValid(phys) and phys:GetPos()), data.HitNormal, vel)
end

hook.Add("OnEntityCreated", "BodyScrapeInit", function(ent)
	if ent:GetClass() ~= "prop_ragdoll" then return end
	if ent.BodyScrapeCallback then return end
	ent.BodyScrapeCallback = true

	timer.Simple(0, function()
		if not IsValid(ent) or not ent:IsRagdoll() then return end
		ent:AddCallback("PhysicsCollide", onCollide)
	end)
end)

local nextscrapethink = 0

hook.Add("Think", "BodyScrapeThink", function()
	if not hg_body_scrape:GetBool() then return end

	local time = CurTime()
	if nextscrapethink > time then return end
	nextscrapethink = time + 0.1

	local checked = {}

	local function checkRag(rag)
		if not IsValid(rag) or checked[rag] then return end
		checked[rag] = true
		if rag.welds or IsValid(rag.AnimModule) then return end

		local pelvis = rag:GetPhysicsObjectNum(0)
		local vellen = IsValid(pelvis) and pelvis:GetVelocity():Length() or rag:GetVelocity():Length()
		if vellen < minScrapeSpeed then return end

		local mins, maxs = rag:OBBMins(), rag:OBBMaxs()
		local obbheight = maxs[3] - mins[3]
		local pelvisUp = IsValid(pelvis) and pelvis:GetAngles():Up() or vector_up
		if math.abs(pelvisUp:Dot(vector_up)) > 0.75 and obbheight > 45 then return end

		local physCount = rag:GetPhysicsObjectCount()
		if physCount < 1 then return end

		local idx = (rag.scrapeidx or 0) + 1
		if idx >= physCount then idx = 0 end
		rag.scrapeidx = idx

		local phys = rag:GetPhysicsObjectNum(idx)
		if not IsValid(phys) then return end

		local pos = phys:GetPos()

		tr.start = pos + vector_up * 2
		tr.endpos = pos - vector_up * 12
		tr.filter = rag
		local result = util.TraceLine(tr)

		if not result.HitWorld or 14 * result.Fraction > 9 then return end

		local hitNormal = result.HitNormal
		if hitNormal:IsZero() then hitNormal = vector_up end

		local vel = phys:GetVelocity()
		local normalVel = vel:Dot(hitNormal)
		local tangential = vel - hitNormal * normalVel
		local tangSpeed = tangential:Length()

		if tangSpeed < minScrapeSpeed or tangSpeed * 0.7 < mAbs(normalVel) then return end

		doScrape(rag, rag:TranslatePhysBoneToBone(idx), result.HitPos, hitNormal, vel)
	end

	for _, ply in ipairs(player.GetAll()) do
		local rag = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply:GetNWEntity("RagdollDeath")
		if IsValid(rag) then checkRag(rag) end
	end

	for ent in pairs(hg.organism.list or {}) do
		if IsValid(ent) and ent:IsRagdoll() then checkRag(ent) end
	end
end)

timer.Create("hg_scrapeloopmanager", 0.05, 0, function()
	local time = CurTime()

	for rag in pairs(activeLoops) do
		if not IsValid(rag) then
			activeLoops[rag] = nil
			continue
		end

		if IsValid(rag.AnimModule) then
			rag.scrapeuntil = 0
		end

		local snd = rag.scrapeloop

		-- Fake players already have the quieter client-side body-drag loop
		-- (cl_ragdoll_scrape). Playing this older scrapeloop.mp3 on top of it
		-- doubled the drag and was the "giant concrete" sound.
		if IsFakePlayerRagdoll(rag) then
			if snd then
				snd:Stop()
				rag.scrapeloop = nil
			end
			rag.scrapevol = 0
			activeLoops[rag] = nil
			continue
		end

		if (rag.scrapeuntil or 0) > time then
			if not snd then
				snd = CreateSound(rag, SCRAPE_SOUND)
				if not snd then
					activeLoops[rag] = nil
					continue
				end
				snd:SetSoundLevel(60)
				snd:Play()
				rag.scrapeloop = snd
				rag.scrapevol = 0
			elseif not snd:IsPlaying() then
				snd:Stop()
				snd:Play()
			end

			local target = mClamp(0.08 + (rag.scrapespeed or 0) / 2600, 0.08, 0.25)
			rag.scrapevol = math.Approach(rag.scrapevol or 0, target, 0.08)
			snd:ChangeVolume(rag.scrapevol, 0)
			snd:ChangePitch(mClamp(70 + (rag.scrapespeed or 0) / 10, 75, 120), 0.1)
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
				rag.scrapeloop = nil
				activeLoops[rag] = nil
			end
		end
	end
end)
print("[scrape] server corpse loop restored v2 loaded")
