
local vecZero = Vector(0,0,0)
local vecInf = Vector(0,0,0) / 0

local function removeBone(rag,bone,phys_bone)
	if not bone then return end

	rag:ManipulateBoneScale(bone,vecZero)
	--rag:ManipulateBonePosition(bone,vecInf) -- Thanks Rama (only works on certain graphics cards!)

	if rag.gibRemove[phys_bone] then return end

	local phys_obj = rag:GetPhysicsObjectNum(phys_bone)
	if IsValid(phys_obj) then
		phys_obj:EnableCollisions(false)
		phys_obj:SetMass(0.1)
		--rag:RemoveInternalConstraint(phys_bone)

		constraint.RemoveAll(phys_obj)
		rag.gibRemove[phys_bone] = phys_obj
	else
		-- no physics object for this bone on this model; still remember it was
		-- removed so the gib pass does not try again every hit
		rag.gibRemove[phys_bone] = true
	end
end

local function recursive_bone(rag,bone,list)
	for i,bone in pairs(rag:GetChildBones(bone)) do
		if bone == 0 then continue end--wtf

		list[#list + 1] = bone

		recursive_bone(rag,bone,list)
	end

end

function Gib_RemoveBone(rag,bone,phys_bone)
	rag.gibRemove = rag.gibRemove or {}

	removeBone(rag,bone,phys_bone)

	local list = {}
	recursive_bone(rag,bone,list)
	for i,bone in pairs(list) do
		removeBone(rag,bone,rag:TranslateBoneToPhysBone(bone))
	end
end

concommand.Add("removebone",function(ply)
	local trace = ply:GetEyeTrace()
	local ent = trace.Entity
	if not IsValid(ent) then return end

	local phys_bone = trace.PhysicsBone
	if not phys_bone or phys_bone == 0 then return end

	Gib_RemoveBone(ent,ent:TranslatePhysBoneToBone(phys_bone),phys_bone)
end)

gib_ragdols = gib_ragdols or {}
local gib_ragdols = gib_ragdols

local validHitGroup = {
	[HITGROUP_LEFTARM] = true,
	[HITGROUP_RIGHTARM] = true,
	[HITGROUP_LEFTLEG] = true,
	[HITGROUP_RIGHTLEG] = true,
}

local Rand = math.Rand

local validBone = {
	["ValveBiped.Bip01_R_UpperArm"] = true,
	["ValveBiped.Bip01_R_Forearm"] = true ,
	["ValveBiped.Bip01_R_Hand"] = true,
	["ValveBiped.Bip01_L_UpperArm"] = true,
	["ValveBiped.Bip01_L_Forearm"] = true,
	["ValveBiped.Bip01_L_Hand"] = true,

	["ValveBiped.Bip01_L_Thigh"] = true,
	["ValveBiped.Bip01_L_Calf"] = true,
	["ValveBiped.Bip01_L_Foot"] = true,
	["ValveBiped.Bip01_R_Thigh"] = true,
	["ValveBiped.Bip01_R_Calf"] = true,
	["ValveBiped.Bip01_R_Foot"] = true
}

local SetupHeadGibPhysics

function SpawnGore(ent, pos, headpos)
	local owner = ent

	if owner.gibRemove and not owner.gibRemove[owner:TranslateBoneToPhysBone(owner:LookupBone("ValveBiped.Bip01_Head1"))] then
		local gib = ents.Create("prop_physics")
		gib:SetModel("models/Gibs/HGIBS.mdl")
		gib:SetPos(headpos or pos)
		gib:SetVelocity(VectorRand(-100, 100))
		gib:Spawn()
		SetupHeadGibPhysics(gib, owner)
	end

	for i = 1, 2 do
		local gib = ents.Create("prop_physics")
		gib:SetModel("models/Gibs/HGIBS_spine.mdl")
		gib:SetPos(pos)
		gib:SetVelocity(VectorRand(-100, 100))
		gib:Spawn()
		SetupHeadGibPhysics(gib, owner)
		
		gib = ents.Create("prop_physics")
		gib:SetModel("models/Gibs/HGIBS_scapula.mdl")
		gib:SetPos(pos)
		gib:SetVelocity(VectorRand(-100, 100))
		gib:Spawn()
		SetupHeadGibPhysics(gib, owner)

		gib = ents.Create("prop_physics")
		gib:SetModel("models/Gibs/HGIBS_rib.mdl")
		gib:SetPos(pos)
		gib:SetVelocity(VectorRand(-100, 100))
		gib:Spawn()
		SetupHeadGibPhysics(gib, owner)
	end
end

local headpos_male, headpos_female, headang = Vector(0,0,5), Vector(-2,0,4), Angle(0,0,-0)

-- Модели кусков головы (можно добавлять свои модели)
-- (no plain gorehead.mdl: it is a whole neck/spine/jaw lump, not a head piece)
local headGibModels = {
	"models/mosi/fnv/props/gore/gorehead02.mdl",
	"models/mosi/fnv/props/gore/gorehead03.mdl",
	"models/mosi/fnv/props/gore/gorehead06.mdl",
	"models/mosi/fnv/props/gore/gorehead04.mdl",
	"models/mosi/fnv/props/gore/gorehead05.mdl",
	"models/mosi/fnv/props/gore/gorehead01.mdl",
}

-- loaded with the map: the first head to come apart stopped the server for a tenth of a second
for _, mdl in ipairs(headGibModels) do util.PrecacheModel(mdl) end
util.PrecacheModel("models/gleb/zcity/headboom.mdl")

-- what is left of the neck: the old model in five shapes. 1 cut off clean, 2 the neck bones
-- pulled out of it, 3 the lower jaw is still there, 4 torn off with the skin hanging down,
-- 5 blown away, the back of the skull still on. (admin) head_stump_test <1-5|0> [explode the
-- head of whoever you look at]
local STUMP_OLD = "models/gleb/zcity/headboom.mdl"
local STUMPS, STUMP_CUT, STUMP_BLOWN = {}, { 1, 1, 1, 2, 4 }, { 2, 3, 3, 4, 4, 5, 5 }
local STUMP_PULLED = { 1, 4 } -- (the bones went with the head: gib/sv_heads.lua)
for i = 1, 5 do
	STUMPS[i] = "models/fractured/headboom_" .. i .. ".mdl"
	util.PrecacheModel(STUMPS[i])
end
local stumpForced
local function StumpModel(rag)
	local list = rag.hgNeckOut and STUMP_PULLED or rag.hgHeadCut and STUMP_CUT or STUMP_BLOWN
	local mdl = STUMPS[stumpForced or list[math.random(#list)]]
	return util.IsValidModel(mdl) and mdl or STUMP_OLD
end
concommand.Add("head_stump_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local n = tonumber(args[1]) or 0
	stumpForced = STUMPS[n] and n or nil
	if not args[2] or not IsValid(ply) then return end
	local ent = ply:GetEyeTrace().Entity
	if IsValid(ent) and (ent:IsRagdoll() or ent:IsPlayer() or ent:IsNPC()) then hg.ExplodeHead(ent) end
end)

-- Wiley's ZCBlood decals (materials/zcblood, registered in
-- lua/zcblood/sh_zcblood_decals.lua). Normal1/2 are the smallest droplet
-- tiers, which is what little head gibs should leave when they hit.
local GORE_DECALS = {
	"ZCBlood.GibDrop1",
	"ZCBlood.GibDrop2",
}

local goreDecalBudget, goreDecalTime = 0, 0

local function LeaveBloodDecal(pos, normal, owner)
	-- A decapitation can bounce a dozen chunks in the same tick. Each call
	-- writes two decals, so cap the burst; later bounces still paint blood.
	if goreDecalTime < CurTime() then
		goreDecalTime = CurTime() + 0.1
		goreDecalBudget = 0
	end
	if goreDecalBudget >= 3 then return end
	goreDecalBudget = goreDecalBudget + 1

	local offset = normal * 2
	local decal = GORE_DECALS[math.random(#GORE_DECALS)]
	util.Decal(decal, pos + offset, pos - offset, owner)
	util.Decal(decal, pos + offset + VectorRand(-2, 2), pos - offset + VectorRand(-2, 2), owner)
end

local function SpawnBloodImpact(pos, normal)
	local fx = EffectData()
	fx:SetOrigin(pos)
	fx:SetNormal(normal)
	fx:SetScale(1)
	fx:SetMagnitude(1)
	util.Effect("BloodImpact", fx, true, true)
end

-- fleshly impact sounds (the addon's own flesh1-10.wav pack), globally
-- budgeted so a dozen flying gibs cannot machine-gun the sound engine
local gibSndBudget, gibSndTime = 0, 0
local function PlayGibFleshSound(pos, speed)
	if speed < 60 then return end

	if gibSndTime < CurTime() then
		gibSndTime = CurTime() + 0.1
		gibSndBudget = 0
	end
	if gibSndBudget >= 3 then return end
	gibSndBudget = gibSndBudget + 1

	-- "flesh1-10.wav" does not exist, so this was silent (sv_headgib_sound.lua)
	if hg.GibChunkSound then hg.GibChunkSound(pos) end
end

-- Stuck head gibs drip for a short while and then release themselves. This
-- used to create two timers per gib (a drip timer and a release timer), so a
-- single decapitation with a dozen chunks left dozens of live timers running
-- for seconds. One shared timer walks the small active list instead.
hg.StuckHeadGibs = hg.StuckHeadGibs or {}
local stuckHeadGibs = hg.StuckHeadGibs
local STUCK_GIB_MAX = 96

local function ReleaseStuckGib(ent, now)
	if not IsValid(ent) then return end
	ent._hgStuck = nil

	local phys = ent:GetPhysicsObject()
	if IsValid(phys) then
		phys:EnableMotion(true)
		phys:Wake()
		local normal = ent._hgStickNormal or vector_up
		phys:SetVelocity((ent._hgStoredVelocity or vector_origin) * 0.2 + normal * 80)
	end
end

local function RegisterStuckGib(ent, owner, normal)
	-- cap the list so a pathological pile of gibs can not grow forever
	while #stuckHeadGibs >= STUCK_GIB_MAX do
		local old = table.remove(stuckHeadGibs, 1)
		ReleaseStuckGib(old, CurTime())
	end

	ent._hgOwner = owner
	ent._hgStickNormal = normal
	ent._hgDripsLeft = math.random(2, 3)
	ent._hgNextDrip = CurTime() + math.Rand(0.5, 0.8)
	ent._hgReleaseAt = CurTime() + math.Rand(3, 6)
	stuckHeadGibs[#stuckHeadGibs + 1] = ent
end

timer.Create("hg_headgib_stuck", 0.25, 0, function()
	local now = CurTime()

	for i = #stuckHeadGibs, 1, -1 do
		local ent = stuckHeadGibs[i]

		if not IsValid(ent) or not ent._hgStuck then
			table.remove(stuckHeadGibs, i)
			continue
		end

		if now >= (ent._hgReleaseAt or 0) then
			table.remove(stuckHeadGibs, i)
			ReleaseStuckGib(ent, now)
			continue
		end

		if (ent._hgDripsLeft or 0) > 0 and now >= (ent._hgNextDrip or 0) then
			ent._hgDripsLeft = ent._hgDripsLeft - 1
			ent._hgNextDrip = now + math.Rand(0.5, 0.8)

			local startPos = ent:GetPos()
			local tr = util.TraceLine({
				start = startPos,
				endpos = startPos + Vector(0, 0, -96),
				filter = ent,
				mask = MASK_SOLID_BRUSHONLY
			})

			if tr.Hit then
				local owner = IsValid(ent._hgOwner) and ent._hgOwner or nil
				LeaveBloodDecal(tr.HitPos, tr.HitNormal, owner)
				SpawnBloodImpact(tr.HitPos, tr.HitNormal)
			end
		end
	end
end)

SetupHeadGibPhysics = function(gib, owner)
	if not IsValid(gib) then return end

	gib:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	if hg.TrackGib then hg.TrackGib(gib) end -- goes away on its own (headgib/init_sv.lua)

	local phys = gib:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetMaterial("flesh")
	end

	-- blood trail from the extra gore module (adds to the stock behaviour,
	-- does not replace it)
	if hg.MakeGibBloodTrail then hg.MakeGibBloodTrail(gib) end

	gib:AddCallback("PhysicsCollide", function(ent, data)
		if not IsValid(ent) then return end
		PlayGibFleshSound(data.HitPos, data.Speed)
		if ent._hgStuck then return end
		if data.Speed < 35 then return end
		if not data.HitWorld then return end

		local hitPos = data.HitPos
		local normal = data.HitNormal

		ent._hgStuck = true
		ent._hgLastStick = CurTime()
		ent._hgStoredVelocity = data.OurOldVelocity or vector_origin

		LeaveBloodDecal(hitPos, normal, IsValid(owner) and owner or nil)
		SpawnBloodImpact(hitPos, normal)

		local physObj = ent:GetPhysicsObject()
		if IsValid(physObj) then
			physObj:EnableMotion(false)
			physObj:Sleep()
		end

		ent:SetPos(hitPos + normal * 2)

		local ang = normal:Angle()
		ang:RotateAroundAxis(ang:Right(), 90)
		ang:RotateAroundAxis(ang:Up(), math.Rand(-180, 180))
		ent:SetAngles(ang)

		RegisterStuckGib(ent, owner, normal)
	end)
end

util.AddNetworkString("addfountain")

hg.fountains = hg.fountains or {}
-- quiet = decapitation without the explosion sound/model (used by the
-- hg_funbantest sniper ban shot)
function Gib_Input(rag, bone, force, quiet)
	if not IsValid(rag) then return end
	
	local gibRemove = rag.gibRemove

	if not gibRemove then
		rag.gibRemove = {}
		gibRemove = rag.gibRemove

		gib_ragdols[rag] = true
	end

	local headBone = rag:LookupBone("ValveBiped.Bip01_Head1")
	if not headBone or headBone < 0 then return end
	if not bone then bone = headBone end

	local phys_bone = rag:TranslateBoneToPhysBone(bone)
	local phys_obj = rag:GetPhysicsObjectNum(phys_bone)
	
	if (not gibRemove[phys_bone]) and (bone == headBone) then
		-- (pulled off in one piece: gib/sv_pigeons.lua)
		if not quiet and not rag.hgHeadWhole and hg.HeadGibSound then
			hg.HeadGibSound(rag)
		end

		Gib_RemoveBone(rag, bone, phys_bone)
		
		local neckBone = rag:LookupBone("ValveBiped.Bip01_Neck1")
		--rag:ManipulateBoneScale(neckBone,vecZero)
		if neckBone and neckBone >= 0 then
			rag:ManipulateBonePosition(neckBone,Vector(-1,0,0))
		end

		-- The head position always comes from the head bone.  Attachment 3 is a
		-- head attachment on stock player models, but custom models move it to
		-- hands/knees, which made the stump and the head gibs appear on another
		-- limb.  Only trust the attachment when it sits on the head.
		local headBonePos, headBoneAng = rag:GetBonePosition(headBone)

		-- same for the head physics object: on the physics-shadow fake ragdoll
		-- it can drift away from the body, so only use it while it is still
		-- where the visible head is
		local headPos = headBonePos
		if IsValid(phys_obj) then
			local physPos = phys_obj:GetPos()
			if not headPos or physPos:DistToSqr(headPos) < 24 * 24 then
				headPos = physPos
			end
		end

		local att = rag:GetAttachment(3)
		if att and (not headBonePos or att.Pos:DistToSqr(headBonePos) > 32 * 32) then
			att = nil
		end

		if not att and not headBonePos then
			return
		end

		local pos, ang
		if att then
			pos, ang = LocalToWorld(ThatPlyIsFemale(rag) and headpos_female or headpos_male, headang, att.Pos, att.Ang)
		else
			pos, ang = LocalToWorld(ThatPlyIsFemale(rag) and headpos_female or headpos_male, headang, headBonePos, headBoneAng)
		end

		if not quiet then
			local ent = ents.Create("prop_dynamic")
			ent:SetModel(StumpModel(rag))
			ent:SetPos(pos)
			ent:SetAngles(ang)
			if att then
				-- stock path: the attachment keeps the stump on the neck
				ent:SetParent(rag, 3)
			else
				-- this model's attachment 3 is not on the head; parent to the body
				-- only, so the stump can never be pulled onto another limb
				ent:SetParent(rag)
			end
			ent:Spawn()
		end

		-- Создаем куски головы
		local headGibPos = headPos or pos
		-- 6 stock chunks + the extra layer was a large one-frame prop/physics
		-- spike on every decapitation. Four still reads as an exploded head.
		-- every head piece once, in random order, so the head clearly comes apart
		local order = {}
		for i = 1, #headGibModels do order[i] = headGibModels[i] end
		for i = #order, 2, -1 do
			local j = math.random(i)
			order[i], order[j] = order[j], order[i]
		end
		local numGibs = rag.hgHeadWhole and 0 or math.min(hg.GibCount and hg.GibCount(6) or 6, #order)
		for i = 1, numGibs do
			local gib = ents.Create("prop_physics")
			if #order > 0 then
				gib:SetModel(order[i])
			else
				gib:SetModel("models/mosi/fnv/props/gore/gorehead06.mdl")
			end
			gib:SetPos(headGibPos + VectorRand(-5, 5))
			gib:Spawn()
			SetupHeadGibPhysics(gib, rag)

			-- SetVelocity before Spawn did nothing (no physics object yet), so
			-- the chunks just dropped at the stump. Give them a proper burst
			-- through the physics object instead.
			local gibPhys = gib:GetPhysicsObject()
			if IsValid(gibPhys) then
				-- each chunk flies off independently in its own direction
				-- instead of clustering along the hit force
				local spread = Vector(math.Rand(-1, 1), math.Rand(-1, 1), math.Rand(0.15, 1))
				spread:Normalize()
				gibPhys:SetVelocity(spread * math.Rand(160, 300) + (force or vector_origin) * 0.15)
				gibPhys:AddAngleVelocity(VectorRand(-240, 240))
			end
		end

		local armors = rag:GetNetVar("Armor",{})

		if armors["head"] and !hg.armor["head"][armors["head"]].nodrop then
			local armorEnt = hg.DropArmorForce(rag, armors["head"])
			if IsValid(armorEnt) then armorEnt:SetPos(headGibPos) end
		end
		
		if armors["face"] and !hg.armor["face"][armors["face"]].nodrop then
			local armorEnt = hg.DropArmorForce(rag, armors["face"])
			if IsValid(armorEnt) then armorEnt:SetPos(headGibPos) end
		end

		rag.noHead = true
		-- Network the beheading so a client whose organism copy is stale can
		-- never scale the head back to full size (and re-show hats/accessories).
		rag:SetNWBool("HG_HeadAmputated", true)
		rag:SetNWBool("HG_NoHead", true)
		rag:SetNWBool("HG_Amputated_head", true)
		-- only the player this body belongs to right now. An old corpse still knows
		-- its player: shooting its head off marked the respawned player as headless,
		-- and their next body lay there without a head.
		local owner = rag.ply
		if IsValid(owner) and owner:IsPlayer()
			and (owner.FakeRagdoll == rag or (not owner:Alive() and owner:GetNWEntity("RagdollDeath") == rag)) then
			owner:SetNWBool("HG_HeadAmputated", true)
			owner:SetNWBool("HG_NoHead", true)
			owner:SetNWBool("HG_Amputated_head", true)
		end
		rag:SetNWString("PlayerName", "Beheaded body")

		-- Every decapitation throws a big blood cloud out of the neck, whichever
		-- path cut the head off (headshot, admin amputation, mode kills...).
		-- hg.SpawnExtraHeadGibs skips its own cloud when this one just fired.
		if hg.SpawnBloodCloud then
			local cloudDir = (force and force:LengthSqr() > 0.0001) and force:GetNormalized() or vector_up
			cloudDir = Vector(cloudDir.x, cloudDir.y, math.max(cloudDir.z, 0) + 0.6)
			cloudDir:Normalize()
			rag.hgDecapCloudAt = CurTime()
			pcall(hg.SpawnBloodCloud, (headPos or pos) + VectorRand(-3, 3), cloudDir, 1.8, 3)
			if hg.DarkCloud then hg.DarkCloud(headPos or pos, cloudDir, 1.15) end
		end

		-- The stump spews arterial blood: an initial burst (addfountain) and then
		-- a main stream plus a side stream, each pulsing with the heartbeat on
		-- the client (cl_main.lua). Pulse runs down as the body bleeds out.
		net.Start("addfountain")
		net.WriteEntity(rag)
		net.WriteVector(force or vector_origin)
		net.Broadcast()

		local stumpBone = (neckBone and neckBone >= 0) and neckBone or headBone
		local lposMain = ThatPlyIsFemale(rag) and Vector(4, 0, 0) or Vector(5, 0, 0)
		-- one stream, straight out of the middle of the neck
		hg.fountains[rag] = {
			{bone = stumpBone, lpos = lposMain, lang = Angle(0, 0, 0)},
		}

		rag:CallOnRemove("removefountain", function()
			hg.fountains[rag] = nil
			SetNetVar("fountains", hg.fountains)
		end)

		SetNetVar("fountains", hg.fountains)
	end

end

local stomachGoreModel = "models/noob_dev2323/gib/intestine.mdl"
-- The main zcity content pack may not be installed; then the intestine
-- above renders as a black octagon and disembowels look broken. Fall back
-- to the gore pack's intestine (the same model sv_mapremoval's gut pool
-- uses) and precache it so the first disembowel doesn't hitch.
if not file.Exists(stomachGoreModel, "GAME") then
    stomachGoreModel = "models/mosi/fnv/props/gore/goreintestine.mdl"
end
util.PrecacheModel(stomachGoreModel)

local intestineChunkModels = {
    "models/mosi/fnv/props/gore/meatbit02.mdl",
    "models/mosi/fnv/props/gore/meatbit03.mdl",
    "models/mosi/fnv/props/gore/meatbit01.mdl",
}

-- Same lifetime the stock gib/headgib cleanup uses. This used to reference an
-- undefined global, so SafeRemoveEntityDelayed received nil and every
-- disembowel threw a Lua error while spawning the chunks.
local GIB_LIFETIME = 60

local function SpawnIntestineChunks(parentEnt, basePos)
    if not basePos then return end
    -- Belt-and-braces: an old hot-loaded closure could still hold a nil
    -- lifetime, which SafeRemoveEntityDelayed rejects. Always hand it a number.
    local life = tonumber(GIB_LIFETIME) or 60
    for _, mdl in ipairs(intestineChunkModels) do
        local chunk = ents.Create("prop_physics")
        chunk:SetModel(mdl)
        chunk:SetPos(basePos + VectorRand(-6, 6))
        chunk:SetAngles(AngleRand())
        chunk:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
        chunk:Spawn()
        local phys = chunk:GetPhysicsObject()
        if IsValid(phys) then
            phys:SetMaterial("flesh")
            phys:SetVelocity((IsValid(parentEnt) and parentEnt:GetVelocity() or vector_origin) + VectorRand(-150, 150) + Vector(0, 0, 80))
            phys:AddAngleVelocity(VectorRand(-200, 200))
        end

        -- same blood trail the small head gibs get
        if hg.MakeGibBloodTrail then hg.MakeGibBloodTrail(chunk) end

        -- loose gut chunks are added on top of the stock gibs; expire them so
        -- a long round cannot accumulate hundreds of permanent physics props
        if hg.TrackGib then hg.TrackGib(chunk) else SafeRemoveEntityDelayed(chunk, life) end
    end
end

-- The intestines themselves are drawn by every client (gib/cl_guts.lua). What hangs on the
-- body here only says whose they are: the old lump of a model is not seen any more
local gutsId = 0
local function MarkGuts(gore, id, cut)
    if not id then gutsId = gutsId + 1 id = gutsId end
    gore:SetNWInt("hgGuts", id)
    if cut then gore.hgCut = cut gore:SetNW2Int("hgGutsCut", cut) end
    gore:SetNW2Int("hgGuts", id) -- (this one is there the moment the thing is)
    gore:SetRenderMode(RENDERMODE_NONE)
    gore:DrawShadow(false)
end

-- cut: opened by a sword, one long cut from the ribs down across the belly (1 or -1: from which side);
-- otherwise it is a torn hole
function hg.AttachStomachGore(target, cut)
    if not IsValid(target) then return end
    if target.StomachGoreEnt and IsValid(target.StomachGoreEnt) then return end

    local attachEnt = target
    if attachEnt:IsPlayer() and IsValid(attachEnt.FakeRagdoll) then
        attachEnt = attachEnt.FakeRagdoll
    end

    local gore = ents.Create("prop_dynamic")
    gore:SetModel(stomachGoreModel)
    gore:SetParent(attachEnt)
    local attachments = attachEnt:GetAttachments()
    local Attachment = nil
    for _, att in pairs(attachments) do
        Attachment = att.name
    end
    if Attachment then
        gore:Fire("SetParentAttachment", Attachment)
        gore:AddEffects(EF_BONEMERGE)
        gore:SetSolid(SOLID_NONE)
    else
        -- fallback to pelvis follow if no attachments are available
        local bone = attachEnt:LookupBone("ValveBiped.Bip01_Pelvis") or 0
        if bone and bone ~= 0 then
            local pos, ang = attachEnt:GetBonePosition(bone)
            if pos and ang then
                gore:SetPos(pos)
                gore:SetAngles(ang)
            end
            gore:FollowBone(attachEnt, bone)
        end
    end
    cut = isnumber(cut) and (cut < 0 and -1 or 1) or nil
    gore:Spawn()
    MarkGuts(gore, nil, cut)

    do
        if not gore._hgStomachExploded then
            local bone = attachEnt:LookupBone("ValveBiped.Bip01_Spine1") or attachEnt:LookupBone("ValveBiped.Bip01_Spine") or attachEnt:LookupBone("ValveBiped.Bip01_Pelvis") or 0
            local basePos = attachEnt:GetBonePosition(bone) or gore:GetPos()
            net.Start("blood particle explode")
            net.WriteVector(basePos)
            net.Broadcast()
            -- it all comes out at once: a big dark cloud, and you hear it
            local spine = attachEnt:GetBoneMatrix(bone)
            local front = spine and spine:GetAngles():Right() * -1 or attachEnt:GetForward()
            if hg.SpawnBloodCloud then hg.SpawnBloodCloud(basePos + front * 7, front, 1.5, 3) end
            if hg.DarkCloud then hg.DarkCloud(basePos + front * 6, front, 1) end
            sound.Play("physics/flesh/flesh_bloody_break.wav", basePos, 82, math.random(82, 92), 1)
            sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", basePos, 80, math.random(66, 78), 1)
            timer.Simple(0.25, function() if IsValid(gore) then gore:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(1, 4) .. ".wav", 74, math.random(58, 70), 0.8) end end)
            if not cut then SpawnIntestineChunks(attachEnt, basePos) end
            gore._hgStomachExploded = true
        end
    end

    do
        local bonename = (attachEnt:LookupBone("ValveBiped.Bip01_Spine1") and "ValveBiped.Bip01_Spine1")
            or (attachEnt:LookupBone("ValveBiped.Bip01_Spine") and "ValveBiped.Bip01_Spine")
            or "ValveBiped.Bip01_Pelvis"
        local bone = attachEnt:LookupBone(bonename)
        local mat = attachEnt:GetBoneMatrix(bone)
        if mat then
            local pos = mat:GetTranslation() + mat:GetAngles():Forward() * 3
            local dir = mat:GetAngles():Right() * -2
            attachEnt:SetNWBool("NoVomitView", true)
            net.Start("bloodsquirt2")
                net.WriteEntity(gore)
                net.WriteString(bonename)
                net.WriteMatrix(mat)
                net.WriteVector(pos)
                net.WriteVector(dir)
            net.Broadcast()

            local timerID = "hg_stomach_squirt_" .. gore:EntIndex()
            timer.Create(timerID, 0.2, 30, function()
                if not IsValid(attachEnt) or not IsValid(gore) then
                    timer.Remove(timerID)
                    return
                end
                local mat2 = attachEnt:GetBoneMatrix(bone)
                if not mat2 then return end
                local pos2 = mat2:GetTranslation() + mat2:GetAngles():Forward() * 3
                local dir2 = mat2:GetAngles():Right() * -2
                attachEnt:SetNWBool("NoVomitView", true)
                net.Start("bloodsquirt2")
                    net.WriteEntity(gore)
                    net.WriteString(bonename)
                    net.WriteMatrix(mat2)
                    net.WriteVector(pos2)
                    net.WriteVector(dir2)
                net.Broadcast()
            end)
        end
    end

    -- short-range dismember sound; the dismember wavs come from the main
    -- zcity content pack, so fall back to the flesh impacts (the same ones
    -- the head gibs use) when they are missing
    local snd = "dismember" .. math.random(1,3) .. ".wav"
    if not file.Exists("sound/" .. snd, "GAME") then snd = "zcitysnd/player/footsteps/flesh" .. math.random(1,10) .. ".wav" end
    gore:EmitSound(snd, 75, 100, 0.9)

    -- simple drip effect similar to head gib
    gore:CallOnRemove("hg_stomachgore_cleanup", function(ent) end)

    -- store on the actual parent entity to avoid clearing ragdoll gore on player respawn
    attachEnt.StomachGoreEnt = gore
end

-- stomach gore attach is handled directly in torso damage accounting

hook.Add("Player Spawn", "HG_ClearStomachGoreOnSpawn", function(ply)
    if IsValid(ply.StomachGoreEnt) and ply.StomachGoreEnt:GetParent() == ply then
        ply.StomachGoreEnt:Remove()
        ply.StomachGoreEnt = nil
    end
end)

local function ReparentStomachGore(fromEnt, toEnt)
    if not IsValid(fromEnt) or not IsValid(toEnt) then return end
    local gore = fromEnt.StomachGoreEnt
    if not IsValid(gore) then return end

    gore:SetParent(toEnt)
    local attachments = toEnt:GetAttachments()
    local Attachment = nil
    for _, att in pairs(attachments) do
        Attachment = att.name
    end
    if Attachment then
        gore:Fire("SetParentAttachment", Attachment)
        gore:AddEffects(EF_BONEMERGE)
        gore:SetSolid(SOLID_NONE)
    else
        local bone = toEnt:LookupBone("ValveBiped.Bip01_Pelvis") or 0
        if bone and bone ~= 0 then
            local pos, ang = toEnt:GetBonePosition(bone)
            if pos and ang then
                gore:SetPos(pos)
                gore:SetAngles(ang)
            end
            gore:FollowBone(toEnt, bone)
        end
    end

    toEnt.StomachGoreEnt = gore
    if fromEnt ~= toEnt then
        fromEnt.StomachGoreEnt = nil
    end
end

hook.Add("Fake", "HG_ReparentStomachGoreToRag", function(ply, rag)
    if not IsValid(ply) or not IsValid(rag) then return end
    if IsValid(ply.StomachGoreEnt) then
        ReparentStomachGore(ply, rag)
    end
end)

hook.Add("Player Getup", "HG_ReparentStomachGoreToPlayer", function(ply)
    local rag = ply.FakeRagdoll
    if IsValid(rag) and IsValid(rag.StomachGoreEnt) then
        ReparentStomachGore(rag, ply)
    end
end)

hook.Add("Fake Up", "HG_ReparentStomachGoreBack_Early", function(ply, rag)
    if not IsValid(ply) then return end
    local r = rag or ply.FakeRagdoll
    if IsValid(r) and IsValid(r.StomachGoreEnt) then
        ReparentStomachGore(r, ply)
    end
end)
concommand.Add("hg_disembowel", function(ply, cmd, args)
    local target
    if args and args[1] and string.lower(args[1]) == "self" then
        target = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
    else
        local tr = ply:GetEyeTrace()
        if IsValid(tr.Entity) then
            target = tr.Entity
        end
    end
    if not IsValid(target) then return end
    hg.AttachStomachGore(target)

    local owner = target
    if target:IsRagdoll() then
        owner = hg.RagdollOwner(target) or owner
    end
    if IsValid(owner) and owner.organism then
        local boneId = owner:LookupBone("ValveBiped.Bip01_Spine1") or owner:LookupBone("ValveBiped.Bip01_Spine") or owner:LookupBone("ValveBiped.Bip01_Pelvis") or 0
        hg.organism.AddWoundManual(owner, 80, vector_origin, Angle(0,0,0), boneId, CurTime())
        owner.organism.painadd = (owner.organism.painadd or 0) + 25
        owner.organism.shock = math.min((owner.organism.shock or 0) + 12, 70)
        owner:SetNetVar("wounds", owner.organism.wounds)
    end
end)
local function CreateStomachGoreOnRagdoll(rag, old)
    if not IsValid(rag) then return end
    local gore = ents.Create("prop_physics")
    gore:SetModel(stomachGoreModel)
    gore:SetParent(rag)
    local attachments = rag:GetAttachments()
    local Attachment = nil
    for _, att in pairs(attachments) do
        Attachment = att.name
    end
    if Attachment then
        gore:Fire("SetParentAttachment", Attachment)
        gore:AddEffects(EF_BONEMERGE)
        gore:SetSolid(SOLID_NONE)
    else
        local bone = rag:LookupBone("ValveBiped.Bip01_Pelvis") or 0
        if bone and bone ~= 0 then
            local pos, ang = rag:GetBonePosition(bone)
            if pos and ang then
                gore:SetPos(pos)
                gore:SetAngles(ang)
            end
            gore:FollowBone(rag, bone)
        end
    end
    gore:Spawn()
    MarkGuts(gore, IsValid(old) and old:GetNWInt("hgGuts", 0) or nil, IsValid(old) and old.hgCut or nil)

    rag.StomachGoreEnt = gore
end

hook.Add("RagdollDeath", "HG_ConvertStomachGoreToPhysics", function(ply, rag)
    if not IsValid(ply) or not IsValid(rag) then return end
    if IsValid(ply.StomachGoreEnt) then
        local old = ply.StomachGoreEnt
        CreateStomachGoreOnRagdoll(rag, old)
        old:Remove()
        ply.StomachGoreEnt = nil
        return
    end
    if IsValid(rag.StomachGoreEnt) then
        local old = rag.StomachGoreEnt
        CreateStomachGoreOnRagdoll(rag, old)
        old:Remove()
        return
    end
end)

