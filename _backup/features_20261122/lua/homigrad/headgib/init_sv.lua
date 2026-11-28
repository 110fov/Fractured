-- Extra gore on top of the normal zcity gib system.
--
-- The stock gib code lives in lua/homigrad/gib/init_sv.lua and owns
-- Gib_Input / Gib_RemoveBone.  This file deliberately does NOT override them
-- any more: it only adds extra chunks, meat, eyes and the blood cloud that
-- come out of an exploded head, plus the tiny bits a headshot throws.

local net, hg, Vector, ents, IsValid, util = net, hg, Vector, ents, IsValid, util

local vecZero = Vector(0, 0, 0)
local VectorRand, ents_Create = VectorRand, ents.Create
local vector_up = Vector(0, 0, 1)

local mat, gamemod = "models/flesh", engine.ActiveGamemode()

-- same cleanup rule the stock gib code uses
local function shouldDespawn()
	return (zb and zb.CROUND and zb.CROUND ~= "hmcd") or gamemod == "sandbox"
end

local gibRemoveTime = 60 --120

-- small head bits always despawn quickly so headshot fights do not leave
-- hundreds of tiny props littering the map (performance)
-- (declared at the top: the gib functions below reference it, so a later
-- local would be out of scope for them)
local HEAD_BIT_LIFETIME = 5

-- ---------------------------------------------------------------------------
-- gore models
-- ---------------------------------------------------------------------------

-- Fallout gore pack meat bits when installed; otherwise fall back to
-- base-game HL2 gibs so meat chunks always appear.
local hasGoreBits = file.Exists("models/mosi/fnv/props/gore/meatbit01.mdl", "GAME")
local meatModels = hasGoreBits and {
	Model("models/mosi/fnv/props/gore/meatbit01.mdl"),
	Model("models/mosi/fnv/props/gore/meatbit02.mdl"),
	Model("models/mosi/fnv/props/gore/meatbit03.mdl"),
} or {
	Model("models/props_junk/watermelon01_chunk02a.mdl"),
	Model("models/Gibs/HGIBS_rib.mdl"),
	Model("models/Gibs/HGIBS_scapula.mdl"),
}
-- gore bits are small chunks, bring them up to gib size
local meatScaleMul = hasGoreBits and 1.6 or 1
-- only retexture the HL2 fallback chunks when the flesh material is actually mounted
local hasFleshMat = file.Exists("materials/models/flesh.vmt", "GAME")

-- Fallout gore pack: severed limb gibs, matched to the broken limb.
-- Legs use only the below-knee (calf) pieces - the 03 variants are feet and
-- the 01 variants / plain gorelegb are fat chunks, which looked wrong.
local goreLimbs = file.Exists("models/mosi/fnv/props/gore/goreleg.mdl", "GAME") and {
	["lleg"] = {
		"models/mosi/fnv/props/gore/goreleg02.mdl",
		"models/mosi/fnv/props/gore/gorelegb02.mdl",
	},
	["rleg"] = {
		"models/mosi/fnv/props/gore/goreleg02.mdl",
		"models/mosi/fnv/props/gore/gorelegb02.mdl",
	},
	["larm"] = {
		"models/mosi/fnv/props/gore/gorearm.mdl",
		"models/mosi/fnv/props/gore/gorearm01.mdl",
		"models/mosi/fnv/props/gore/gorearm02.mdl",
		"models/mosi/fnv/props/gore/gorearm03.mdl",
	},
	["rarm"] = {
		"models/mosi/fnv/props/gore/gorearm.mdl",
		"models/mosi/fnv/props/gore/gorearm01.mdl",
		"models/mosi/fnv/props/gore/gorearm02.mdl",
		"models/mosi/fnv/props/gore/gorearm03.mdl",
	},
} or {}

-- Fallout gore pack: the severed head chunks, tumbling away
local goreHeads = file.Exists("models/mosi/fnv/props/gore/gorehead.mdl", "GAME") and {
	"models/mosi/fnv/props/gore/gorehead.mdl",
	"models/mosi/fnv/props/gore/gorehead01.mdl",
	"models/mosi/fnv/props/gore/gorehead02.mdl",
	"models/mosi/fnv/props/gore/gorehead03.mdl",
	"models/mosi/fnv/props/gore/gorehead04.mdl",
	"models/mosi/fnv/props/gore/gorehead05.mdl",
	"models/mosi/fnv/props/gore/gorehead06.mdl",
} or nil

-- Precache every gore model up front: SetModel on a model the engine has
-- never seen parses it mid-frame, which was a big visible hitch on the first
-- amputation / decapitation.
for _, models in pairs(goreLimbs) do
	for _, mdl in ipairs(models) do util.PrecacheModel(mdl) end
end

if goreHeads then
	for _, mdl in ipairs(goreHeads) do util.PrecacheModel(mdl) end
end

-- ---------------------------------------------------------------------------
-- blood
-- ---------------------------------------------------------------------------

-- "Blood" is the stock HL2 decal group, always available.  The zcity
-- "Normal.Blood*" decals only exist when the zcity content is mounted, and
-- util.Decal silently fails (with console spam) when the name is missing.
local BLOOD_DECAL = "Normal.Blood1" -- zcity decal group (shitdecals.lua), not the stock HL2 one

-- zcity droplet groups ("new blood" in shitdecals.lua) - small drops, used for
-- the bleeding phase once a gib has landed
local BLOOD_DROP_DECALS = {
	"Normal.Blood21",
	"Normal.Blood22",
	"Normal.Blood23",
	"Normal.Blood24",
	"Normal.Blood25",
}

-- global budget so a pile of flying gibs cannot spawn hundreds of particle
-- effects per second
local fxBudget, fxBudgetTime = 0, 0

-- sound budget for the same reason (see PhysCallback below)
local sndBudget, sndBudgetTime = 0, 0

local function bloodImpact(pos, normal, scale, important)
	if not important then
		if fxBudgetTime < CurTime() then
			fxBudgetTime = CurTime() + 0.1
			fxBudget = 0
		end
		if fxBudget >= 2 then return end
		fxBudget = fxBudget + 1
	end

	local fx = EffectData()
	fx:SetOrigin(pos)
	fx:SetNormal(normal or vector_up)
	fx:SetScale(scale or 0.4)
	fx:SetMagnitude(1)
	util.Effect("BloodImpact", fx, true, true)
end

local function PhysCallback(ent, data)
	if not IsValid(ent) then return end
	if data.DeltaTime < 0.2 then return end

	-- fleshly impact sounds: the addon's own flesh1-10.wav pack, not the stock
	-- squishy set. Globally budgeted like the FX above: a dozen gibs hitting
	-- the floor in the same tick cannot machine-gun the sound engine.
	if sndBudgetTime < CurTime() then
		sndBudgetTime = CurTime() + 0.1
		sndBudget = 0
	end
	if sndBudget < 3 then
		sndBudget = sndBudget + 1
		ent:EmitSound("flesh" .. math.random(1, 10) .. ".wav", 70, math.random(90, 110), 0.7)
	end

	if data.HitWorld ~= false then
		util.Decal(BLOOD_DECAL, data.HitPos - data.HitNormal * 1, data.HitPos + data.HitNormal * 1)
	end
end

-- blood trail that actually follows a flying gib: a visible spray along the
-- flight path, decals painted on the floor below it, and a bleeding phase once
-- it lands that keeps dropping blood onto the floor.
local function MakeGibBloodTrail(ent)
	local index = ent:EntIndex()
	local nextFx = 0
	local nextDecal = 0
	local bleedUntil = 0
	timer.Create("gibblood" .. index, 0.15, 0, function()
		if not IsValid(ent) then timer.Remove("gibblood" .. index) return end

		local phys = ent:GetPhysicsObject()
		if not IsValid(phys) then timer.Remove("gibblood" .. index) return end

		local vel = phys:GetVelocity()
		local speed = vel:Length()
		local pos = ent:GetPos()
		local now = CurTime()

		if speed >= 90 then
			-- flying: keep the bleed window open for after the landing
			bleedUntil = now + 2

			-- visible spray that follows the gib through the air
			if nextFx <= now then
				nextFx = now + (speed > 260 and 0.15 or 0.3)
				bloodImpact(pos, -vel:GetNormalized(), 0.35)
			end

			-- trail on the floor below: long trace downwards/along the velocity
			-- so the ground gets painted along the whole flight path, not just
			-- whatever happens to be 20 units further.
			-- throttled: a decapitation can put a dozen gibs in the air at once
			if nextDecal <= now then
				nextDecal = now + 0.25

				local tr = util.TraceLine({
					start = pos,
					endpos = pos + vel * 0.2 + vector_up * -260,
					filter = ent,
					mask = MASK_SOLID_BRUSHONLY,
				})

				if tr.Hit and tr.HitPos:DistToSqr(pos) > 9 then
					util.Decal(BLOOD_DECAL, tr.HitPos + tr.HitNormal * 2, tr.HitPos - tr.HitNormal * 2)
				end
			end
		elseif speed >= 30 then
			-- slowly rolling: stretch the bleed window a little
			bleedUntil = math.max(bleedUntil, now + 1.5)
		elseif bleedUntil > now then
			-- landed: bleed out, dropping blood onto the floor below the gib.
			-- drops are scattered slightly so they form a splatter instead of
			-- stacking in one spot. no particle FX here - decals only, this
			-- phase is about being cheap.
			if nextDecal <= now then
				nextDecal = now + math.Rand(0.35, 0.6)

				local tr = util.TraceLine({
					start = pos,
					endpos = pos + vector_up * -140,
					filter = ent,
					mask = MASK_SOLID_BRUSHONLY,
				})

				if tr.Hit and tr.HitPos:DistToSqr(pos) > 9 then
					local dropPos = tr.HitPos
					dropPos.x = dropPos.x + math.Rand(-14, 14)
					dropPos.y = dropPos.y + math.Rand(-14, 14)
					local decal = BLOOD_DROP_DECALS[math.random(#BLOOD_DROP_DECALS)]
					util.Decal(decal, dropPos + tr.HitNormal * 2, dropPos - tr.HitNormal * 2)
				end
			end
		else
			timer.Remove("gibblood" .. index)
		end
	end)
end

-- exposed so the stock gib code can give its own head gibs the same trail
hg.MakeGibBloodTrail = MakeGibBloodTrail

-- ---------------------------------------------------------------------------
-- shared spawn helpers
-- ---------------------------------------------------------------------------

-- put a spawned prop into motion + give it the shared physical behaviour
local function newProp(model, pos, scale)
	local ent = ents_Create("prop_physics")
	ent:SetModel(model)
	ent:SetPos(pos)
	ent:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	if scale then ent:SetModelScale(scale) end
	ent:SetAngles(AngleRand(-180, 180))
	ent:Activate()
	ent:Spawn()
	return ent
end

-- ---------------------------------------------------------------------------
-- public API
-- ---------------------------------------------------------------------------

-- meat chunks (used by limb amputation and organ damage)
function SpawnMeatGore(mainent, pos, count, force, scale)
	force = force or vecZero
	count = count or math.random(8, 10)

	-- all chunks spawn instantly, in the same frame as the blood cloud; the
	-- old per-frame stagger (up to 0.2s) made the gibs visibly pop out after
	-- the cloud, and the current counts (3-10 props) are too small to spike
	for i = 1, count do
		local ent = ents_Create("prop_physics")
		ent:SetModel(meatModels[math.random(#meatModels)])
		if hasFleshMat and not hasGoreBits then
			ent:SetSubMaterial(0, mat)
		end
		ent:SetPos(pos + VectorRand(-4, 4))
		ent:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
		ent:SetModelScale(math.Rand(0.8, 1.1) * (scale or 1) * meatScaleMul)
		ent:SetAngles(AngleRand(-180, 180))
		ent:Activate()
		ent:Spawn()

		local phys = ent:GetPhysicsObject()
		if IsValid(phys) then
			phys:SetVelocity((IsValid(mainent) and mainent:GetVelocity() or vecZero) + VectorRand(-65, 65) + force / 10)
			phys:AddAngleVelocity(VectorRand(-65, 65))
		end

		if shouldDespawn() then
			ent:DrawShadow(false)
			ent:SetModelScale(0, gibRemoveTime)
			SafeRemoveEntityDelayed(ent, gibRemoveTime)
		end

		ent:AddCallback("PhysicsCollide", PhysCallback)
		-- same blood trail the small head gibs get: spray along the flight
		-- path, floor decals while flying, bleeding once it lands
		MakeGibBloodTrail(ent)
	end
end

-- spawn the matching severed limb as a physics prop, right where the limb was
function hg.SpawnLimbGib(ent, limb, pos)
	local models = goreLimbs[limb]
	if not models or #models == 0 then return end

	local gib = ents_Create("prop_physics")
	gib:SetModel(models[math.random(#models)])
	gib:SetPos(pos)
	gib:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	gib:Activate()
	gib:Spawn()

	local phys = gib:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetVelocity((IsValid(ent) and ent:GetVelocity() or vecZero) + VectorRand(-45, 45) + vector_up * 45)
		phys:AddAngleVelocity(VectorRand(-90, 90))
	end

	gib:AddCallback("PhysicsCollide", PhysCallback)
	MakeGibBloodTrail(gib)

	if shouldDespawn() then
		gib:DrawShadow(false)
		gib:SetModelScale(0, gibRemoveTime)
		SafeRemoveEntityDelayed(gib, gibRemoveTime)
	end
end

-- Called by hg.ExplodeHead right after the stock Gib_Input ran, so the normal
-- zcity head gibs / neck stump / fountain stay exactly as they are and we only
-- add the extras.
function hg.SpawnExtraHeadGibs(rag, bone, force)
	if not IsValid(rag) then return end

	bone = bone or rag:LookupBone("ValveBiped.Bip01_Head1")
	if not bone then return end

	local phys_bone = rag:TranslateBoneToPhysBone(bone)
	-- the stock pass removes the head bone and sets rag.noHead; accept either
	-- so a later hiccup in Gib_Input cannot silently swallow the extra gore
	if not (rag.noHead or (rag.gibRemove and rag.gibRemove[phys_bone])) then return end

	local phys_obj = phys_bone and rag:GetPhysicsObjectNum(phys_bone)

	-- prefer the visible head bone: on the physics-shadow fake ragdoll the head
	-- physics object can drift somewhere else entirely
	local headPos = rag:GetBonePosition(bone)
	if phys_obj and IsValid(phys_obj) then
		local physPos = phys_obj:GetPos()
		if not headPos or physPos:DistToSqr(headPos) < 24 * 24 then
			headPos = physPos
		end
	end
	if not headPos then return end

	force = force or vecZero
	local dir = force:LengthSqr() > 0.0001 and force:GetNormalized() or vector_up
	local baseVel = rag:GetVelocity()

	-- 2-3 extra head chunks bursting out along the hit direction
	if goreHeads then
		for i = 1, math.random(2, 3) do
			local chunk = newProp(goreHeads[math.random(#goreHeads)], headPos + VectorRand(-6, 6), math.Rand(0.45, 0.8))
			local cphys = chunk:GetPhysicsObject()
			if IsValid(cphys) then
				cphys:SetVelocity(baseVel + dir * math.Rand(160, 320) + vector_up * math.Rand(30, 90) + VectorRand(-90, 90))
				cphys:AddAngleVelocity(VectorRand(-260, 260))
			end
			chunk:AddCallback("PhysicsCollide", PhysCallback)
			MakeGibBloodTrail(chunk)

			-- small head gib: always despawn quickly (performance)
			chunk:DrawShadow(false)
			chunk:SetModelScale(0, HEAD_BIT_LIFETIME)
			SafeRemoveEntityDelayed(chunk, HEAD_BIT_LIFETIME)
		end

		-- 1-2 eyes pop out too; the gore pack has no standalone eyeball model
		-- (they're baked into the head meshes), so small tinted meatbits read
		-- as eyeballs
		for i = 1, math.random(1, 2) do
			local eye = newProp(meatModels[1], headPos + VectorRand(-4, 4), 0.35)
			eye:SetColor(Color(232, 226, 214, 255))
			local ephys = eye:GetPhysicsObject()
			if IsValid(ephys) then
				ephys:SetVelocity(baseVel + dir * math.Rand(60, 150) + vector_up * math.Rand(75, 115) + VectorRand(-120, 120))
				ephys:AddAngleVelocity(VectorRand(-260, 260))
			end
			eye:AddCallback("PhysicsCollide", PhysCallback)
			MakeGibBloodTrail(eye)

			-- small head gib: always despawn quickly (performance)
			eye:DrawShadow(false)
			eye:SetModelScale(0, HEAD_BIT_LIFETIME)
			SafeRemoveEntityDelayed(eye, HEAD_BIT_LIFETIME)
		end
	end

	-- meaty splash that matches the stock head gib size
	SpawnMeatGore(rag, headPos, math.random(6, 8), force, 1)

	-- the big blood cloud: the spray renderer needs a valid sprite material,
	-- see modules/particles/input/cl_input.lua
	-- amt kept small: each unit here fans out into several tiny red dots and
	-- the separate "blood particle explode" below already provides the cloud
	local cloudPos = headPos + VectorRand(-4, 4)
	for i = 1, 2 do
		net.Start("hg_bloodimpact")
		net.WriteVector(cloudPos)
		net.WriteVector(dir * 0.8 + vector_up * math.Rand(0.4, 1.0) + VectorRand(-0.35, 0.35))
		net.WriteFloat(math.Rand(1.8, 2.8))
		net.WriteInt(3, 8)
		net.Broadcast()
	end

	-- extra cloud of blood spray particles (registered in sv_input.lua)
	net.Start("blood particle explode")
	net.WriteVector(cloudPos)
	net.Broadcast()

	-- solid blood burst that doesn't depend on any custom material
	bloodImpact(cloudPos, dir, 1.5, true)
	bloodImpact(cloudPos + VectorRand(-5, 5), vector_up, 1.2, true)
end

-- Tiny chunks flying out of the head along the bullet path on a headshot.
-- Called from the damage code, hence the per-ragdoll cooldown.
-- The spawned bits are tracked so a long fight cannot turn into thousands of
-- tiny props (they never despawn in hmcd).
local headBits = {MAX_HEAD_BITS = 48}

-- Repeated heavy hits on the same head tire the wound out: the first 1-2 bit
-- bursts shoot out at full force, hits 3-4 get weaker, and from the 5th on the
-- bits only dribble out and fall down. The count resets after a quiet spell,
-- so a head left alone goes back to full force.
local HEAD_BIT_FULL_HITS = 2
local HEAD_BIT_FADE_HITS = 5
local HEAD_BIT_RESET_TIME = 12

local function headBitForce(rag)
	local now = CurTime()
	if (rag.hgHeadBitTime or 0) + HEAD_BIT_RESET_TIME < now then
		rag.hgHeadBitHits = 0
	end

	rag.hgHeadBitTime = now
	rag.hgHeadBitHits = (rag.hgHeadBitHits or 0) + 1
	local hits = rag.hgHeadBitHits

	if hits <= HEAD_BIT_FULL_HITS then return 1 end
	if hits >= HEAD_BIT_FADE_HITS then return 0 end

	-- hits 3 and 4: ~0.65 then ~0.3
	return 1 - (hits - HEAD_BIT_FULL_HITS) * 0.35
end

local function trackHeadBit(ent)
	for i = #headBits, 1, -1 do
		if not IsValid(headBits[i]) then table.remove(headBits, i) end
	end

	while #headBits >= headBits.MAX_HEAD_BITS do
		local old = table.remove(headBits, 1)
		if IsValid(old) then old:Remove() end
	end

	headBits[#headBits + 1] = ent
end

function hg.SpawnHeadShotBits(rag, dir, pos)
	if not IsValid(rag) then return end
	if rag.noHead then return end
	if (rag.hgHeadBitCd or 0) > CurTime() then return end
	rag.hgHeadBitCd = CurTime() + 0.22

	dir = dir or vector_up
	dir = dir:LengthSqr() > 0.0001 and dir:GetNormalized() or vector_up

	if not pos then
		local bone = rag:LookupBone("ValveBiped.Bip01_Head1")
		pos = bone and rag:GetBonePosition(bone) or rag:GetPos()
	end

	-- the reported impact point is not always on the head (fake ragdoll poses,
	-- penetrating shots); never spray head bits from somewhere else on the body
	local headBone = rag:LookupBone("ValveBiped.Bip01_Head1")
	if headBone and headBone >= 0 then
		local headPos = rag:GetBonePosition(headBone)
		if headPos and pos:DistToSqr(headPos) > 24 * 24 then
			pos = headPos
		end
	end

	local baseVel = rag:GetVelocity()

	-- wound wear: full force for the first bursts, then fading, then the bits
	-- just fall out of the head
	local forceMul = headBitForce(rag)

	-- bits burst back OUT of the head towards the attacker (against the bullet
	-- travel direction) and upwards, not along the bullet path into the body
	local outDir = -dir + vector_up * 0.6
	outDir:Normalize()

	for i = 1, math.random(2, 4) do
		local bitEnt = ents_Create("prop_physics")
		bitEnt:SetModel(meatModels[math.random(#meatModels)])
		if hasFleshMat and not hasGoreBits then
			bitEnt:SetSubMaterial(0, mat)
		end
		bitEnt:SetPos(pos + VectorRand(-2, 2))
		bitEnt:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
		bitEnt:SetModelScale(math.Rand(0.35, 0.6))
		bitEnt:SetAngles(AngleRand(-180, 180))
		bitEnt:Activate()
		bitEnt:Spawn()

		local phys = bitEnt:GetPhysicsObject()
		if IsValid(phys) then
			if forceMul > 0 then
				phys:SetVelocity(baseVel + outDir * math.Rand(240, 460) * forceMul + vector_up * math.Rand(120, 260) * forceMul + VectorRand(-45, 45))
			else
				-- wound worn out: the bit just falls out of the head
				phys:SetVelocity(baseVel + VectorRand(-25, 25) + vector_up * math.Rand(15, 35))
			end
			phys:AddAngleVelocity(VectorRand(-220, 220))
		end

		bitEnt:AddCallback("PhysicsCollide", PhysCallback)
		MakeGibBloodTrail(bitEnt)
		trackHeadBit(bitEnt)

		-- always despawn quickly (performance): the old rule only removed bits
		-- outside the hmcd gamemode, so they piled up forever here
		bitEnt:DrawShadow(false)
		bitEnt:SetModelScale(0, HEAD_BIT_LIFETIME)
		SafeRemoveEntityDelayed(bitEnt, HEAD_BIT_LIFETIME)
	end

	-- small spray back out of the head towards the attacker
	local fx = EffectData()
	fx:SetOrigin(pos)
	fx:SetNormal(outDir)
	fx:SetScale(0.25)
	fx:SetMagnitude(1)
	util.Effect("BloodImpact", fx, true, true)
end
