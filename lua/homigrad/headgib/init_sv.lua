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

-- Every loose piece of a body goes through here (this file and gib/init_sv.lua): it
-- shrinks away after a while, and the oldest go first when there are too many.
local cvGibMax = CreateConVar("hg_gib_max", "40", FCVAR_ARCHIVE, "Most loose body pieces on the map, the oldest go first", 0, 200)
local cvGibLife = CreateConVar("hg_gib_life", "25", FCVAR_ARCHIVE, "Seconds a loose body piece stays (0 = until there are too many)", 0, 300)
local cvGibAmount = CreateConVar("hg_gib_amount", "1", FCVAR_ARCHIVE, "How many pieces fly out: 0 none, 1 normal", 0, 2)
hg.LiveGibs = hg.LiveGibs or {}
local liveGibs = hg.LiveGibs
local GIB_SHRINK = 1.5

function hg.GibCount(n) return math.floor(n * cvGibAmount:GetFloat() + 0.5) end

-- mul: stays this many times longer (a whole arm or leg)
function hg.TrackGib(ent, mul)
	if not IsValid(ent) or ent.hgGibAt then return end
	ent.hgGibAt, ent.hgGibMul = CurTime(), mul or 1
	ent:DrawShadow(false)
	liveGibs[#liveGibs + 1] = ent
end

-- where people come back again and again, whole arms, legs and heads pile up: there they go after
-- QUICK_LIFE seconds, and only the last QUICK_MOST of them stay
local QUICK = { beatdown = true, overdrive = true, brawl = true, gungame = true, nwar = true }
local QUICK_LIFE, QUICK_MOST = 10, 8
function hg.QuickBodies()
	local round = CurrentRound and CurrentRound()
	return round and QUICK[round.name] and QUICK_LIFE or nil
end

-- nothing of it is taken along into the next round
hook.Add("ZB_PreRoundStart", "hg_gib_wipe", function()
	for _, ent in ipairs(liveGibs) do
		if IsValid(ent) then
			if IsValid(ent.hgBy) and hg.LetHeadGo then hg.LetHeadGo(ent.hgBy) end
			ent:Remove()
		end
	end
	table.Empty(liveGibs)
end)

timer.Create("hg_gib_cleanup", 0.5, 0, function()
	local n = #liveGibs
	if n == 0 then return end
	local now, life, kept = CurTime(), cvGibLife:GetFloat(), 0
	local over = n - cvGibMax:GetInt()
	local quick, big = hg.QuickBodies(), 0
	if quick then
		for i = 1, n do if IsValid(liveGibs[i]) and liveGibs[i].hgGibMul >= 3 then big = big + 1 end end
		big = big - QUICK_MOST
	end
	for i = 1, n do
		local ent = liveGibs[i]
		if not IsValid(ent) then
			over = over - 1
		elseif quick and ent.hgGibMul >= 3 and not IsValid(ent.hgBy) and (big > 0 or now - ent.hgGibAt > quick) then
			big, over = big - 1, over - 1
			ent:SetModelScale(0, GIB_SHRINK)
			SafeRemoveEntityDelayed(ent, GIB_SHRINK)
		-- (a whole arm or leg is not pushed out by little bits, only by its age)
		elseif over > 0 and (life <= 0 or ent.hgGibMul < 5) or life > 0 and now - ent.hgGibAt > life * ent.hgGibMul then
			over = over - 1
			ent:SetModelScale(0, GIB_SHRINK)
			SafeRemoveEntityDelayed(ent, GIB_SHRINK)
		else
			kept = kept + 1
			if kept ~= i then liveGibs[kept] = ent end
		end
	end
	for i = kept + 1, n do liveGibs[i] = nil end
end)

local function FadeBit(ent) hg.TrackGib(ent) end

-- ---------------------------------------------------------------------------
-- gore models
-- ---------------------------------------------------------------------------

-- The custom Fallout gore models are opt-in. They were the remaining
-- model-cache crash suspect on headshots; stock HL2 gibs are stable.
local hg_custom_gore = CreateConVar("hg_custom_gore", "0", FCVAR_ARCHIVE,
    "Use the custom Fallout gore models. Disable if headshots crash.")
-- The Fallout gore pack ships in "fractured content", so the head, arm and
-- leg gibs are always on now (the convar is kept only so old configs that
-- set it do not error).
local useCustomGore = true

-- Fallout gore pack meat bits when installed; otherwise fall back to
-- base-game HL2 gibs so meat chunks always appear.
-- Only the little meat balls come out of gibs. The meat bits are small and
-- already used unconditionally elsewhere (gut chunks, stump), so they do not
-- depend on hg_custom_gore. The old HL2 fallback threw ribs and scapulas
-- retextured with flesh, which showed up as red hooked sticks.
local hasGoreBits = file.Exists("models/mosi/fnv/props/gore/meatbit01.mdl", "GAME")
local meatModels = hasGoreBits and {
	Model("models/mosi/fnv/props/gore/meatbit01.mdl"),
	Model("models/mosi/fnv/props/gore/meatbit02.mdl"),
	Model("models/mosi/fnv/props/gore/meatbit03.mdl"),
} or {
	Model("models/props_junk/watermelon01_chunk02a.mdl"),
}
-- gore bits are small chunks, bring them up to gib size
local meatScaleMul = hasGoreBits and 1.6 or 1
-- only retexture the HL2 fallback chunks when the flesh material is actually mounted
local hasFleshMat = file.Exists("materials/models/flesh.vmt", "GAME")

-- Fallout gore pack: severed limb gibs, matched to the broken limb.
-- Legs use only the below-knee (calf) pieces - the 03 variants are feet and
-- the 01 variants / plain gorelegb are fat chunks, which looked wrong.
local goreLimbs = (useCustomGore and file.Exists("models/mosi/fnv/props/gore/goreleg.mdl", "GAME")) and {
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

-- a hand or a foot on its own (sh_limb_cut.lua); l / r, two of each
local endGibs = {}
for limb, name in pairs({ larm = "hand_l", rarm = "hand_r", lleg = "foot_l", rleg = "foot_r" }) do
	endGibs[limb] = { "models/fractured/gib_" .. name .. "1.mdl", "models/fractured/gib_" .. name .. "2.mdl" }
	for _, mdl in ipairs(endGibs[limb]) do util.PrecacheModel(mdl) end
end
-- the faces with a darker skin
local DARK = { male_01 = 0.5, male_03 = 0.55, female_03 = 0.6, male_05 = 0.85, female_07 = 0.85 }
local function SkinShade(ent)
	local mdl = IsValid(ent) and string.lower(ent:GetModel() or "") or ""
	for face, k in pairs(DARK) do if string.find(mdl, face, 1, true) then return k end end
	return 1
end

-- Precache every gore model up front: SetModel on a model the engine has
-- never seen parses it mid-frame, which was a big visible hitch on the first
-- amputation / decapitation.
for _, models in pairs(goreLimbs) do
	for _, mdl in ipairs(models) do util.PrecacheModel(mdl) end
end

-- ---------------------------------------------------------------------------
-- blood
-- ---------------------------------------------------------------------------

-- Wiley's ZCBlood droplet group (registered in lua/zcblood/sh_zcblood_decals.lua
-- and shipped in the content pack). Normal1 is the smallest tier, used for
-- little head-gib impacts.
local BLOOD_DECAL = "ZCBlood.GibDrop1"

-- Round-droplet tiers used for the bleeding phase once a gib has landed.
-- The full ZCBlood.Normal sets also contain long splash shapes, which made the
-- head gibs look like they were leaking thin red wires.
local BLOOD_DROP_DECALS = {
	"ZCBlood.GibDrop1",
	"ZCBlood.GibDrop2",
	"ZCBlood.GibDrop3",
}

-- global budget so a pile of flying gibs cannot spawn hundreds of particle
-- effects per second
local fxBudget, fxBudgetTime = 0, 0

-- sound budget for the same reason (see PhysCallback below)
local sndBudget, sndBudgetTime = 0, 0
-- gib impacts can paint a lot of decals in one frame; cap the writes too
local decalBudget, decalBudgetTime = 0, 0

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

-- One shared blood cloud for decapitation and every limb amputation. The
-- spray renderer needs a valid sprite material, so the stock BloodImpact
-- burst is kept as a fallback on clients missing the custom particles.
-- The position is intentionally passed through unchanged: callers randomize
-- it a little so two amputations in the same frame do not overlap exactly.
function hg.SpawnBloodCloud(pos, dir, scale, bursts)
	if not isvector(pos) then return end

	scale = tonumber(scale) or 1
	bursts = math.Clamp(tonumber(bursts) or 2, 1, 4)

	local d
	if isvector(dir) and dir:LengthSqr() > 0.0001 then
		d = Vector(dir.x, dir.y, dir.z)
		d:Normalize()
	else
		d = Vector(0, 0, 1)
	end

	for i = 1, bursts do
		net.Start("hg_bloodimpact")
		net.WriteVector(pos)
		-- (the client sprays opposite to the vector it gets, so send it negated)
		net.WriteVector(-(d * 0.8 + vector_up * math.Rand(0.4, 1.0) + VectorRand(-0.35, 0.35)))
		net.WriteFloat(math.Rand(1.8, 2.8) * scale)
		net.WriteInt(2, 8)
		net.Broadcast()
	end

	-- extra cloud of blood spray particles (registered in sv_input.lua)
	net.Start("blood particle explode")
	net.WriteVector(pos)
	net.Broadcast()

	-- solid blood burst that doesn't depend on any custom material
	bloodImpact(pos, d, 1.5 * scale, true)
	bloodImpact(pos + VectorRand(-5, 5), vector_up, 1.2 * scale, true)
end

-- A big dark one on top of it, for a head that comes off or a torso that is opened (gib/cl_dark_cloud.lua)
util.AddNetworkString("hg_dark_cloud")
function hg.DarkCloud(pos, dir, scale)
	if not isvector(pos) then return end
	dir = isvector(dir) and dir:LengthSqr() > 0.0001 and dir:GetNormalized() or vector_up
	net.Start("hg_dark_cloud")
	net.WriteVector(pos)
	net.WriteNormal(dir)
	net.WriteFloat(tonumber(scale) or 1)
	net.SendPVS(pos)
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
		ent:EmitSound("zcitysnd/player/footsteps/flesh" .. math.random(1, 10) .. ".wav", 70, math.random(90, 110), 0.7)
	end

	if data.HitWorld ~= false then
		if decalBudgetTime < CurTime() then
			decalBudgetTime = CurTime() + 0.1
			decalBudget = 0
		end
		if decalBudget < 2 then
			decalBudget = decalBudget + 1
			util.Decal(BLOOD_DECAL, data.HitPos - data.HitNormal * 1, data.HitPos + data.HitNormal * 1)
		end
	end
end

-- Blood trail that follows a flying gib: a visible spray along the flight
-- path, decals on the floor below it, and a short bleed after landing.
-- All trails share one timer. The old implementation created a 0.15s timer
-- per chunk, so a head explosion with a dozen chunks immediately produced a
-- dozen repeating timers/traces. A single walk over the active trail list is
-- much cheaper and scales with the number of live gibs, not lifetime * count.
hg.GibBloodTrails = hg.GibBloodTrails or {}
local gibBloodTrails = hg.GibBloodTrails
local GIB_TRAIL_MAX = 96

local function StepGibBloodTrail(ent, now)
	local phys = ent:GetPhysicsObject()
	if not IsValid(phys) then return false end

	local vel = phys:GetVelocity()
	local speed = vel:Length()
	local pos = ent:GetPos()

	if speed >= 90 then
		ent.hgGibBleedUntil = now + 2

		if (ent.hgGibNextFx or 0) <= now then
			ent.hgGibNextFx = now + (speed > 260 and 0.25 or 0.5)
			bloodImpact(pos, -vel:GetNormalized(), 0.35)
		end

		if (ent.hgGibNextDecal or 0) <= now then
			ent.hgGibNextDecal = now + 0.5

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
		ent.hgGibBleedUntil = math.max(ent.hgGibBleedUntil or 0, now + 1.5)
	elseif (ent.hgGibBleedUntil or 0) > now then
		if (ent.hgGibNextDecal or 0) <= now then
			ent.hgGibNextDecal = now + math.Rand(0.6, 1.0)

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
		return false
	end

	return true
end

function hg.MakeGibBloodTrail(ent)
	if not IsValid(ent) then return end
	if #gibBloodTrails >= GIB_TRAIL_MAX then
		local old = table.remove(gibBloodTrails, 1)
		if IsValid(old) then old.hgGibTrail = nil end
	end
	ent.hgGibTrail = true
	ent.hgGibNextFx = 0
	ent.hgGibNextDecal = 0
	ent.hgGibBleedUntil = 0
	-- The old server trail (puffs + a decal stamped below the piece every
	-- 0.5s) made a second stream on the ground next to the client drop
	-- stream; only the client stream from the piece itself is used now.
	-- gibBloodTrails[#gibBloodTrails + 1] = ent

	-- visible stream of blood drops following the piece (cl_gibtrail.lua).
	-- Sent a tick later so the entity exists on the clients.
	local idx = ent:EntIndex()
	timer.Simple(0, function()
		if not IsValid(ent) then return end
		net.Start("hg_gibtrail")
		net.WriteUInt(idx, 13)
		net.Broadcast()
	end)
end
util.AddNetworkString("hg_gibtrail")

timer.Create("hg_gib_blood_trails", 0.15, 0, function()
	local now = CurTime()
	for i = #gibBloodTrails, 1, -1 do
		local ent = gibBloodTrails[i]
		if not IsValid(ent) or not ent.hgGibTrail or not StepGibBloodTrail(ent, now) then
			table.remove(gibBloodTrails, i)
		end
	end
end)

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
	count = hg.GibCount(count or math.random(6, 8))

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

		hg.TrackGib(ent)

		ent:AddCallback("PhysicsCollide", PhysCallback)
		-- same blood trail the small head gibs get: spray along the flight
		-- path, floor decals while flying, bleeding once it lands
		hg.MakeGibBloodTrail(ent)
	end
end

-- small meat nuggets thrown out of a wound along dir (decapitation, amputation)
local nuggets, MAX_NUGGETS = {}, 80
function SpawnNuggets(mainent, pos, count, dir, power)
	dir = (isvector(dir) and dir:LengthSqr() > 0.0001) and dir:GetNormalized() or vector_up
	power = power or 1
	local baseVel = IsValid(mainent) and mainent:GetVelocity() or vecZero
	local amount = hg.GibCount(count)
	if amount < 1 then return end
	-- These pieces all spawn synchronously. Clear expired entries once
	-- per burst, keeping the oldest-first limit on each individual spawn.
	for j = #nuggets, 1, -1 do
		if not IsValid(nuggets[j]) then table.remove(nuggets, j) end
	end
	for i = 1, amount do
		while #nuggets >= MAX_NUGGETS do
			local old = table.remove(nuggets, 1)
			if IsValid(old) then old:Remove() end
		end

		local ent = newProp(meatModels[math.random(#meatModels)], pos + VectorRand(-2, 2), math.Rand(0.3, 0.55))
		if hasFleshMat and not hasGoreBits then ent:SetSubMaterial(0, mat) end
		local phys = ent:GetPhysicsObject()
		if IsValid(phys) then
			-- a cone around the wound direction, not a random puff
			local cone = (dir + VectorRand(-0.45, 0.45)):GetNormalized()
			phys:SetVelocity(baseVel + cone * math.Rand(120, 300) * power + vector_up * math.Rand(30, 110))
			phys:AddAngleVelocity(VectorRand(-300, 300))
		end
		ent:AddCallback("PhysicsCollide", PhysCallback)
		if i <= 4 then hg.MakeGibBloodTrail(ent) end -- trails on a few, not all (perf)
		FadeBit(ent)
		nuggets[#nuggets + 1] = ent
	end
end
hg.SpawnNuggets = SpawnNuggets

-- spawn the matching severed limb as a physics prop, right where the limb was
function hg.SpawnLimbGib(ent, limb, pos, cut)
	-- the very arm or leg it was, with the sleeve, the skin and the shoe it had (gib/cl_limbs.lua)
	local root = IsValid(ent) and ent:LookupBone(cut and hg.LimbEndBone[limb] or hg.LimbRootBone[limb])
	local at, turn
	if root and hg.BodyLook then at, turn = ent:GetBonePosition(root) end
	if at and at:DistToSqr(pos) < 40 * 40 then
		local piece = ents_Create("ent_hg_limb")
		if IsValid(piece) then
			piece.hgPart = limb .. (cut and "end" or "")
			piece:SetPos(at)
			piece:SetAngles(turn)
			piece:Spawn()
			local data = hg.BodyLook(ent)
			data.l, data.cut, data.k = limb, cut or nil, math.random(1, 2)
			-- (an arm whose hand was gone already)
			local org = ent.organism
			if not cut and org and org.hgHandless and org.hgHandless[limb] then data.no = true end
			if cut and org then org.hgHandless = org.hgHandless or {} org.hgHandless[limb] = true end
			piece:SetNetVar("Limb", data)
			local phys = piece:GetPhysicsObject()
			if IsValid(phys) then
				local out = (at - ent:WorldSpaceCenter()):GetNormalized()
				phys:SetVelocity(ent:GetVelocity() * 0.7 + out * math.Rand(30, 90) + VectorRand(-25, 25) + vector_up * math.Rand(30, 80))
				phys:AddAngleVelocity(VectorRand(-160, 160))
			end
			hg.MakeGibBloodTrail(piece)
			hg.TrackGib(piece, 5)
			return piece
		end
	end
	local models = cut and endGibs[limb] or goreLimbs[limb]
	if not models or #models == 0 then return end

	local gib = ents_Create("prop_physics")
	gib:SetModel(models[math.random(#models)])
	gib:SetPos(pos)
	if cut then
		-- it starts where it was a moment ago, the way it was turned
		local id = IsValid(ent) and ent:LookupBone(hg.LimbEndBone[limb])
		local _, ang = nil, nil
		if id then _, ang = ent:GetBonePosition(id) end
		gib:SetAngles((limb == "larm" or limb == "rarm") and ang or Angle(0, IsValid(ent) and ent:GetAngles().y or 0, 0))
		local k = SkinShade(ent)
		if k < 1 and (limb == "larm" or limb == "rarm") then gib:SetColor(Color(255 * k, 255 * k * 0.97, 255 * k * 0.94)) end
	end
	gib:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	gib:Activate()
	gib:Spawn()
	-- The Fallout leg pieces are modelled at roughly full thigh-to-foot size.
	-- A severed below-knee calf should read much smaller next to a body, so
	-- shrink only the leg gibs; arms/heads keep their existing scale.
	if (limb == "lleg" or limb == "rleg") and not cut then
		gib:SetModelScale(0.62, 0)
	end

	local phys = gib:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetVelocity((IsValid(ent) and ent:GetVelocity() or vecZero) + VectorRand(-45, 45) + vector_up * 45)
		phys:AddAngleVelocity(VectorRand(-90, 90))
	end

	gib:AddCallback("PhysicsCollide", PhysCallback)
	hg.MakeGibBloodTrail(gib)

	hg.TrackGib(gib, 3)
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

	-- The stock gib pass already creates the severed head chunks on this tick.
	-- Defer the add-on layer by one tick so a decapitation does not spawn 10+
	-- physics props in the same frame (a visible hitch on the server and every
	-- client). The blood cloud still appears immediately.
	timer.Simple(0, function()
		if not IsValid(rag) then return end

		-- meaty splash: a few chunks, then a spray of small nuggets out of the neck.
		-- (Ten more shrunken head pieces came out here too, every one with its own pair
		-- of eyes: that was the pile of little eyeballs.)
		SpawnMeatGore(rag, headPos, math.random(3, 4), force, 1)
	end)
	timer.Simple(0.04, function()
		if IsValid(rag) then SpawnNuggets(rag, headPos, math.random(6, 8), dir, 1) end
	end)

	-- Gib_Input (gib/init_sv.lua) already threw the decapitation cloud this tick
	if (rag.hgDecapCloudAt or 0) + 0.5 < CurTime() then
		hg.SpawnBloodCloud(headPos + VectorRand(-4, 4), dir, 1, 1)	end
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

-- fractured: the head "nugget" chunks on hard head hits are off by request
local cvNuggets = CreateConVar("hg_head_nuggets", "0", FCVAR_ARCHIVE, "Brain/meat chunks fly out on hard hits to an opened head: 0 off, 1 on", 0, 1)
function hg.HeadNuggetsEnabled() return cvNuggets:GetBool() end

function hg.SpawnHeadShotBits(rag, dir, pos)
	if not IsValid(rag) then return end
	if rag.noHead then return end

	-- An intact skull does not throw brain/meat nuggets. The first head cloud
	-- (or a fully broken skull) is what opens it; only later hits spray bits.
	local org = rag.organism
	local owner = hg.RagdollOwner and hg.RagdollOwner(rag) or (IsValid(rag.ply) and rag.ply)
	local ownerOrg = IsValid(owner) and owner.organism
	local opened = rag.hgHeadClouded
		or (org and (org.headOpened or (org.skull or 0) >= 1))
		or (ownerOrg and (ownerOrg.headOpened or (ownerOrg.skull or 0) >= 1))
	if not opened then return end

	if (rag.hgHeadBitCd or 0) > CurTime() then return end
	rag.hgHeadBitCd = CurTime() + 0.3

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

	-- one headshot bit instead of 1-2; repeated headshots were doubling the
	-- per-hit prop, trail and decal load
	for i = 1, 1 do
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
		hg.MakeGibBloodTrail(bitEnt)
		trackHeadBit(bitEnt)

		-- despawn after a while (capped at 48 by trackHeadBit too)
		FadeBit(bitEnt)
	end

	-- A burst of tiny bits should still read as a head hit: add the same
	-- wet spray/sound feedback the larger chunks get, scaled down so repeated
	-- headshots do not flood the screen.
	local sprayDir = outDir
	net.Start("hg_bloodimpact")
		net.WriteVector(pos)
		net.WriteVector(-(sprayDir * 0.7 + vector_up * 0.5)) -- client flips it
		net.WriteFloat(1.2)
		net.WriteInt(1, 8)
	net.Broadcast()

	bloodImpact(pos, sprayDir, 0.5, true)
	if hg.PlayFleshHitSound then
		hg.PlayFleshHitSound(rag, "physics/flesh/flesh_impact_hard" .. math.random(1, 6) .. ".wav", pos, 0.18)
	else
		hg.PlaySound("zcitysnd/player/footsteps/flesh" .. math.random(1, 10) .. ".wav", pos, 70, math.random(90, 115), 0.8)
	end

	-- small spray back out of the head towards the attacker
	local fx = EffectData()
	fx:SetOrigin(pos)
	fx:SetNormal(outDir)
	fx:SetScale(0.25)
	fx:SetMagnitude(1)
	util.Effect("BloodImpact", fx, true, true)
end
