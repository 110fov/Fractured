-- Player removed by the map (fell out of the world / kill volume) explodes
-- into a bloody pile at the last valid spot instead of just disappearing:
-- head/arm/leg/torso gibs with blood trails, meaty sounds, fleshly impact
-- sounds, a blood cloud and z-city blood decals.
--
-- The same full-body treatment applies when a player LEAVES the game
-- (disconnect / kick / ban): the body bursts into gibs so a lone ragdoll
-- does not just sit there for the rest of the round.

local vecZero = Vector(0, 0, 0)
local vector_up = Vector(0, 0, 1)

-- the world kill plane: anything below this is gone for good
local KILL_Z = -8000

-- the blood cloud uses the custom client spray system (cl_input.lua). Those
-- strings are normally registered by organism/tier_1/sv_input.lua, but this
-- file can load before it - register defensively (idempotent).
util.AddNetworkString("hg_bloodimpact")
util.AddNetworkString("blood particle explode")

-- Wiley's ZCBlood decals (registered in lua/zcblood/sh_zcblood_decals.lua).
-- Normal1/2 are the smallest droplet tiers.
local GORE_DECALS = {
	"ZCBlood.GibDrop1",
	"ZCBlood.GibDrop2",
}

local function LeaveBloodDecal(pos, normal)
	local offset = normal * 2
	local decal = GORE_DECALS[math.random(#GORE_DECALS)]
	util.Decal(decal, pos + offset, pos - offset)
	util.Decal(decal, pos + offset + VectorRand(-3, 3), pos - offset + VectorRand(-3, 3))
end

-- ---------------------------------------------------------------------------
-- gib model pools
-- ---------------------------------------------------------------------------

-- Preference order:
-- 1) the Fallout-style gore pack shipped with this addon (severed
--    head/torso/arm/leg/guts pieces, always present here)
-- 2) the Z-City content addon's HGIBS pieces (only when that content is
--    mounted - without it the old pile was spawning invisible props)
-- 3) raw meat chunks (always present) so the pile never comes out empty
local GORE = "models/mosi/fnv/props/gore/"
local GIBS = "models/Gibs/"

local headPool, torsoPool, armPool, legPool, gutPool
-- loose debris is only ever the little meat balls (no intestine strands, ribs
-- or spines flying out)
local meatBits = { GORE .. "meatbit01.mdl", GORE .. "meatbit02.mdl", GORE .. "meatbit03.mdl" }
-- Whole-body gibs: meat balls only, no head/torso/arm/leg pieces either.
-- Flip this to true to bring the gore-pack body-part pieces back.
local USE_BODY_PART_PIECES = false
if USE_BODY_PART_PIECES and file.Exists(GORE .. "gorehead.mdl", "GAME") then
	headPool = {
		GORE .. "gorehead.mdl",
		GORE .. "gorehead01.mdl",
		GORE .. "gorehead02.mdl",
		GORE .. "gorehead03.mdl",
		GORE .. "gorehead04.mdl",
		GORE .. "gorehead05.mdl",
		GORE .. "gorehead06.mdl",
	}
	torsoPool = {
		GORE .. "goretorso.mdl",
		GORE .. "goretorso01.mdl",
		GORE .. "goretorso02.mdl",
		GORE .. "goretorso03.mdl",
		GORE .. "goretorso04.mdl",
		GORE .. "goretorso05.mdl",
		GORE .. "goretorsob.mdl",
	}
	armPool = {
		GORE .. "gorearm.mdl",
		GORE .. "gorearm01.mdl",
		GORE .. "gorearm02.mdl",
		GORE .. "gorearm03.mdl",
	}
	legPool = {
		GORE .. "goreleg.mdl",
		GORE .. "goreleg01.mdl",
		GORE .. "goreleg02.mdl",
		GORE .. "gorelegb.mdl",
		GORE .. "gorelegb01.mdl",
		GORE .. "gorelegb02.mdl",
	}
	gutPool = meatBits
else
	headPool, torsoPool, armPool, legPool, gutPool = meatBits, meatBits, meatBits, meatBits, meatBits
end

-- same cleanup rule the other gib systems use: outside hmcd rounds (and in
-- sandbox) gibs shrink away after a while, otherwise they persist
local gamemod = engine.ActiveGamemode()
local GIB_LIFETIME = 60
local function gibsDespawn()
	return (zb and zb.CROUND and zb.CROUND ~= "hmcd") or gamemod == "sandbox"
end

-- global budget: a dozen gibs hitting the floor in the same tick cannot
-- machine-gun the sound engine
local squelchBudget, squelchBudgetTime = 0, 0

-- one gore piece: flesh physics, tumbling velocity, squelching impact sound,
-- blood decals on landing, a blood trail while it flies, shared despawn rule
local function spawnGibPiece(pool, pos, vel, scale, spread, up, angleSpin)
	if #pool == 0 then return end

	local gib = ents.Create("prop_physics")
	if not IsValid(gib) then return end

	gib:SetModel(pool[math.random(#pool)])
	gib:SetPos(pos + VectorRand(-8, 8))
	gib:SetAngles(AngleRand(-180, 180))
	if scale then gib:SetModelScale(scale) end
	gib:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	gib:Spawn()

	local phys = gib:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetMaterial("flesh")
		spread = spread or 100
		angleSpin = angleSpin or 180
		phys:SetVelocity(vel * 0.3 + VectorRand(-spread, spread) + vector_up * (up or math.Rand(80, 180)))
		phys:AddAngleVelocity(VectorRand(-angleSpin, angleSpin))
	end

	gib:AddCallback("PhysicsCollide", function(ent, data)
		if not IsValid(ent) then return end
		if data.Speed < 60 then return end

		if squelchBudgetTime < CurTime() then
			squelchBudgetTime = CurTime() + 0.1
			squelchBudget = 0
		end
		if squelchBudget < 4 then
			squelchBudget = squelchBudget + 1
			ent:EmitSound("zcitysnd/player/footsteps/flesh" .. math.random(1, 10) .. ".wav", 70, math.random(90, 110), 0.7)
		end

		if data.HitWorld then
			LeaveBloodDecal(data.HitPos, data.HitNormal)
		end
	end)

	if hg.MakeGibBloodTrail then hg.MakeGibBloodTrail(gib) end

	if gibsDespawn() then
		gib:DrawShadow(false)
		gib:SetModelScale(0, GIB_LIFETIME)
		SafeRemoveEntityDelayed(gib, GIB_LIFETIME)
	end

	return gib
end

-- Full-body gib set: the head, two torso pieces, both arms, both legs,
-- spilling guts and a scatter of meat chunks. Every piece gets a blood
-- trail and squelching impact sounds; the burst itself plays meaty sounds,
-- throws a blood cloud and paints z-city blood decals on the ground.
-- Returns the main torso piece (the pile anchor) so the caller can hand it
-- the owner's inventory.
function hg.SpawnFullBodyGibs(pos, vel)
	pos = pos + vector_up * 4
	vel = vel or vecZero

	-- meaty burst on the pile itself
	hg.PlaySound("physics/flesh/flesh_bloody_break.wav", pos, 90, 85, 1)
	hg.PlaySound("physics/flesh/flesh_squishy_impact_hard" .. math.random(2, 4) .. ".wav", pos, 85, 95, 1)
	hg.PlaySound("zcitysnd/player/footsteps/flesh" .. math.random(1, 10) .. ".wav", pos, 80, math.random(90, 110), 1)

	local main = spawnGibPiece(torsoPool, pos, vel, 1.0, 120, math.Rand(60, 140))
	spawnGibPiece(torsoPool, pos, vel, math.Rand(0.8, 1.0), 120, math.Rand(40, 100))
	spawnGibPiece(headPool, pos, vel, math.Rand(0.9, 1.1), 90, math.Rand(200, 320), 260)
	spawnGibPiece(armPool, pos, vel, math.Rand(0.8, 0.95), 100, math.Rand(80, 150))
	spawnGibPiece(armPool, pos, vel, math.Rand(0.8, 0.95), 100, math.Rand(80, 150))
	spawnGibPiece(legPool, pos, vel, math.Rand(0.52, 0.64), 100, math.Rand(60, 120))
	spawnGibPiece(legPool, pos, vel, math.Rand(0.52, 0.64), 100, math.Rand(60, 120))
	-- the guts spill out of the torso slowly
	if #gutPool > 0 then
		for i = 1, 2 do
			spawnGibPiece(gutPool, pos + VectorRand(-6, 6), vel, 0.7, 40, math.Rand(20, 70))
		end
	end

	-- extra meat chunks (the shared headgib spawner: its own blood trails
	-- and collision sounds)
	if SpawnMeatGore then SpawnMeatGore(NULL, pos, 8) end

	-- blood cloud: solid stock bursts that work on any client, plus the
	-- custom spray system from the ZCity client
	for i = 1, 5 do
		local fx = EffectData()
		fx:SetOrigin(pos + VectorRand(-8, 8))
		fx:SetNormal(VectorRand(-1, 1):GetNormalized())
		fx:SetScale(math.Rand(0.8, 1.6))
		fx:SetMagnitude(1)
		util.Effect("BloodImpact", fx, true, true)
	end

	for i = 1, 2 do
		net.Start("hg_bloodimpact")
		net.WriteVector(pos + VectorRand(-6, 6))
		net.WriteVector(-(VectorRand(-0.5, 0.5) + vector_up * math.Rand(0.4, 0.9))) -- client flips it
		net.WriteFloat(math.Rand(2.0, 3.0))
		net.WriteInt(math.random(4, 6), 8)
		net.Broadcast()
	end

	net.Start("blood particle explode")
	net.WriteVector(pos)
	net.Broadcast()

	-- z-city blood decals on the ground below the pile
	local tr = util.TraceLine({ start = pos, endpos = pos - vector_up * 256, mask = MASK_SOLID_BRUSHONLY })
	if tr.Hit then
		for i = 1, 6 do
			LeaveBloodDecal(tr.HitPos + VectorRand(-30, 30), tr.HitNormal)
		end
	end

	return main
end

-- kept for the kill-plane path below; the old implementation hardcoded the
-- content addon's HGIBS models, which are missing on most installs (the pile
-- came out invisible)
function hg.SpawnBloodyPile(pos, vel)
	return hg.SpawnFullBodyGibs(pos, vel)
end

-- watch every player's body: remember the last valid position, and the moment
-- the map takes it (below the kill plane) explode into the pile once
hook.Add("Think", "hg_MapRemovalGibs", function()
	for _, ply in player.Iterator() do
		local rag = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll
			or (IsValid(ply:GetNWEntity("RagdollDeath", NULL)) and ply:GetNWEntity("RagdollDeath", NULL))
		if not IsValid(rag) or rag.mapGibbed then continue end

		local phys = rag:GetPhysicsObject()
		if not IsValid(phys) then continue end

		local pos = phys:GetPos()
		if pos.z > KILL_Z then
			rag.lastValidBodyPos = pos
		elseif rag.lastValidBodyPos then
			rag.mapGibbed = true
			hg.SpawnBloodyPile(rag.lastValidBodyPos, phys:GetVelocity())
			print(string.format("[MAP REMOVAL] %s's body fell out of the world; spawned a pile at the last valid spot.",
				IsValid(ply) and ply:Nick() or "?"))
		end
	end
end)

-- ---------------------------------------------------------------------------
-- full-body gibs when a player is removed from the game
-- ---------------------------------------------------------------------------

-- Normally "hg-killniers" (fake/sv_tier_0.lua) kills leavers that were still
-- alive before this hook runs, so the body to gib is an existing corpse.
-- If this hook happens to run first the leaver is still alive: when the body
-- is the live fake the items are moved to the pile and the player is killed
-- synchronously (with the Removed flag set, so DoPlayerDeath does not spawn
-- a second, intact corpse). A leaver without any body is killed here too.
local function moveItemsTo(main, from)
	main.inventory = from.inventory or from:GetNetVar("Inventory", {})
	main:SetNetVar("Inventory", main.inventory)
	main.armors = from.armors
	main:SetNetVar("Armor", from:GetNetVar("Armor", {}))
	main:SetNetVar("HideArmorRender", from:GetNetVar("HideArmorRender", false))

	-- equipped gear is currently worn on the body; re-wear it on the pile
	-- piece so it stays lootable instead of being orphaned
	local equipment = from:GetNetVar("zc_equipment", {})
	if equipment and #equipment > 0 then
		for i = 1, #equipment do
			local equip = Entity(equipment[i])
			if IsValid(equip) and equip.Unwear and equip.Wear then
				equip:Unwear(from, true, true)
				equip:Wear(main, true, true)
			end
		end
		main:SetNetVar("zc_equipment", equipment)
		main:SetNetVar("zc_equipment_slot", from:GetNetVar("zc_equipment_slot", {}))
		from:SetNetVar("zc_equipment", {})
		from:SetNetVar("zc_equipment_slot", {})
	end
end

hg.MoveBodyItems = moveItemsTo

hook.Add("PlayerDisconnected", "hg_RemovalGibs", function(ply)
	local death = ply:GetNWEntity("RagdollDeath", NULL)
	local rag, fromFake
	if IsValid(death) then
		rag = death
	elseif IsValid(ply.FakeRagdoll) then
		-- still alive with a live fake (this hook ran before the kill hook)
		rag, fromFake = ply.FakeRagdoll, true
	elseif IsValid(ply) and ply:Alive() and not ply.zc_joinkill then
		-- no body at all: the synchronous kill creates the corpse
		ply:Kill()
		death = ply:GetNWEntity("RagdollDeath", NULL)
		if IsValid(death) then rag = death end
	end

	if not IsValid(rag) then return end
	-- already consumed by the kill-plane path: do not gib it twice
	if rag.mapGibbed then return end
	rag.mapGibbed = true

	local pos = rag:GetPos()
	local vel = rag:GetVelocity()

	-- the main torso piece takes over the role of the corpse: the leaver's
	-- items and gear move with it so other players can still take them from
	-- the pile (the take-item code reads the "Inventory"/"zc_equipment" of
	-- the entity it targets)
	local main = hg.SpawnFullBodyGibs(pos, vel)
	if IsValid(main) then
		if fromFake and IsValid(ply) then
			moveItemsTo(main, ply)
			-- kill with the flag set: DoPlayerDeath skips corpse creation
			-- and the PostPlayerDeath cleanup (hand grabs, shadow control,
			-- inventory) still runs against this fake before it is removed
			ply.Removed = true
			ply:Kill()
			ply.Removed = false
		else
			moveItemsTo(main, rag)
		end
	end

	-- the original body is gone; CallOnRemove callbacks (organism cleanup,
	-- blood fountain removal, hand-grab release) all fire with the removal
	rag:Remove()
end)
