-- sv_fractured.lua
-- Server-side code for "Homicide Fractured": every item in the game in every container, random
-- fear-style events (the killer himself, hallucination figures), random props,
-- vehicles and NPCs spawning through the round, uneasy contextual thoughts and
-- a 1-in-10 chance for your head to explode when you go unconscious.
-- Every feature here is gated on the fractured round being active.

local MODE = MODE

-- Sub-homicide mode: karma is never deducted here (same rule as fear).
MODE.GuiltDisabled = true

resource.AddSingleFile("sound/fractured.mp3")

--\\ Loot pool

-- The spawnmenu (the Tablet's order menu) whitelist: its exact allowed
-- categories and blacklist decide what counts as a spawnmenu item. Armor and
-- ammo entities live in their own categories and use the dedicated Armor/Ammo
-- loot paths, so they join the whitelist too.
local SpawnCategoresAllowed = {
	["Weapons - Pistols"] = true,
	["Weapons - Machineguns"] = true,
	["Weapons - Machine-Pistols"] = true,
	["Weapons - Assault Rifles"] = true,
	["Weapons - Carbines"] = true,
	["Weapons - Melee"] = true,
	["Weapons - Shotguns"] = true,
	["Weapons - Sniper Rifles"] = true,
	["Weapons - Explosive"] = true,
	["Weapons - Grenade Launchers"] = true,
	["Weapons - Other"] = true,
	["ARC9 - Makeshift Weapons"] = true,
	["Medicine"] = true,
	["ZCity Other"] = true,
	["HG Ammo"] = true,
	["HG Armor"] = true,
	["HG Attachments Grips"] = true,
	["HG Attachments Magwells"] = true,
	["HG Attachments Muzzles"] = true,
	["HG Attachments Sights"] = true,
	["HG Attachments Underbarrel"] = true,
	["Other"] = true,
	["ZCity Armor"] = true,
	["ZCity Ammo"] = true,
}

-- What is no item at all: tools, hands, bases and what does not work in somebody's hands.
-- Everything else that is in the game can be found, the things only admins can spawn as well
local SpawnBlackList = {
	["weapon_fists"] = true,
	["weapon_medkit"] = true,
	["gmod_tool"] = true,
	["gmod_camera"] = true,
	["weapon_flechettegun"] = true,
	["manhack_welder"] = true,
	["weapon_physgun"] = true,
	["npc_swarm"] = true,
	["hg_brassknuckles"] = true,
	["zbox_lootbox"] = true,
	["npc_swarm_mother"] = true,
	["npc_swarm_sentinel"] = true,
	["npc_swarm_sentry"] = true,
	["necrosis"] = true,
	["necrosisrange"] = true,
	["ent_hg_cyanide_plotnypih"] = true,
	["weapon_spawnmenu_pda"] = true,
	["weapon_thaumaturgic_arm"] = true,
	["weapon_airstriketool"] = true,
	["weapon_airstriketool2"] = true,
	["weapon_airstriketool3"] = true,
	["ent_hg_supplydrop"] = true,
}
local NO_ITEM = { "base", "hands", "^glide_", "^weapon_zb_", "^weapon_zbase", "simf", "^arc9_" }
-- Resolve an inherited flag so the pool matches the spawnmenu's exact
-- listing, including classes that only inherit it from their base (same
-- resolution dm_melee uses for its melee pool).
local function getRegisteredField(class, listedTable, field, getStored)
	if listedTable and listedTable[field] ~= nil then return listedTable[field] end
	local seen = {}
	for _ = 1, 12 do
		local stored = getStored(class)
		if not stored then break end
		if stored[field] ~= nil then return stored[field] end
		local base = stored.Base
		if not isstring(base) or base == "" or seen[base] then break end
		seen[base] = true
		class = base
	end
end

local function isLootWeapon(class, listed)
	if not class or SpawnBlackList[class] then return false end
	for _, p in ipairs(NO_ITEM) do if class:find(p) then return false end end
	return getRegisteredField(class, listed, "Spawnable", weapons.GetStored) ~= false
end
local function isSpawnMenuEntity(class, listedEntity)
	if SpawnBlackList[class] then return false end
	-- scripted_ents.Get returns the entity table itself, while GetStored returns
	-- the wrapper { t = entTable, class = name } – the inheritance walk below
	-- needs the raw table to read Base/Spawnable/Category.
	if getRegisteredField(class, listedEntity, "Spawnable", scripted_ents.Get) ~= true then return false end
	if getRegisteredField(class, listedEntity, "AdminOnly", scripted_ents.Get) then return false end
	local category = getRegisteredField(class, listedEntity, "Category", scripted_ents.Get)
	return SpawnCategoresAllowed[category] == true
end

-- Everything there is, once each: nothing is rarer than anything else and nothing depends on
-- the time or on who opens it. The kind is rolled first, then the item, or the hundreds of
-- sights would drown the rest
local KINDS = { { 68, "weapons" }, { 11, "armor" }, { 8, "ammo" }, { 7, "attachments" }, { 6, "things" } }
local everything
local function Everything()
	if everything then return everything end
	local e = { weapons = {}, armor = {}, ammo = { "*ammo*" }, attachments = { "*attachments*" }, things = {} }
	for _, w in ipairs(weapons.GetList()) do
		if isLootWeapon(w.ClassName, w) then e.weapons[#e.weapons + 1] = w.ClassName end
	end
	for class, t in pairs(scripted_ents.GetList()) do
		if string.StartsWith(class, "ent_armor_") then
			e.armor[#e.armor + 1] = class
		elseif not string.StartsWith(class, "ent_ammo_") and not string.StartsWith(class, "ent_att_") and isSpawnMenuEntity(class, t.t or t) then
			e.things[#e.things + 1] = class
		end
	end
	-- (asked before the weapons were registered: nothing to keep)
	if #e.weapons > 50 then everything = e end
	return e
end

-- one item out of the whole game (hg.GenerateLoot in libraries/sv_lootspawn.lua asks for every
-- crate, barrel, fridge, drawer and everything lying about)
local lately = {}
function hg.FracturedItem()
	local e = Everything()
	local roll = math.Rand(0, 100)
	local list
	for _, k in ipairs(KINDS) do
		roll = roll - k[1]
		if roll <= 0 then list = e[k[2]] break end
	end
	if not list or #list == 0 then list = e.weapons end
	if #list == 0 then return end
	-- never one of the last twenty again
	local item
	for _ = 1, 6 do
		item = list[math.random(#list)]
		if #list < 30 or not table.HasValue(lately, item) then break end
	end
	table.insert(lately, 1, item)
	lately[21] = nil
	return item
end

-- hg_frac_loot [n]: how many items there are, and n of them as the crates would give them
concommand.Add("hg_frac_loot", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local e, out = Everything(), {}
	for k, l in pairs(e) do out[#out + 1] = k .. " " .. #l end
	for _ = 1, tonumber(args[1]) or 12 do out[#out + 1] = tostring(hg.FracturedItem()) end
	local s = table.concat(out, "\n")
	if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, s .. "\n") else print(s) end
end)

-- the same as a table, for whoever wants one
local function BuildFracturedLoot()
	local all = {}
	for _, class in ipairs(Everything().weapons) do all[#all + 1] = { 1, class } end
	for _, class in ipairs(Everything().armor) do all[#all + 1] = { 1, class } end
	for _, class in ipairs(Everything().things) do all[#all + 1] = { 1, class } end
	all[#all + 1] = { math.max(#all * 0.08, 1), "*ammo*" }
	all[#all + 1] = { math.max(#all * 0.07, 1), "*attachments*" }
	return { { 100, all } }
end
--\\ Mode type

function MODE:AfterBaseInheritance()
	-- BaseClass reference so mode functions can call the homicide originals.
	self.BaseClass = zb.modes[MODE.base]

	-- Types/Roles/LootTableStandard are built server side (sv_homicide.lua);
	-- on the client there is nothing to inherit, so skip the type setup.
	if not self.Types then return end

	-- self.Types resolves through the inheritance metatable (table.Inherit)
	-- to the BASE homicide's Types table: wiping it deleted homicide's own
	-- standard/fragile/wildwest/... types, so every homicide round then failed
	-- with "attempt to index a nil value" in SpawnPlayers. Detach instead:
	-- give this mode its own Types/Roles tables built from copies.
	local standard = self.Types.standard
	local roles = self.Roles and self.Roles.standard

	self.Types = {
		fractured = table.Copy(standard),
	}
	self.Types.fractured.Chance = 0.08
	self.Types.fractured.ChanceFunction = function()
		return zb.ModesChances["fractured"] or 0.08
	end
	self.Types.fractured.Messages = {
		[3] = "Everyone died. Nobody remembers why.",
		[1] = "The murderer has killed everyone.",
		[0] = "The murderer was",
	}
	self.Types.fractured.Message = "The murderer was "
	self.Types.fractured.PoliceTime = 220
	self.Types.fractured.SkillIssue = 4
	self.Types.fractured.PoliceAllowed = true

	-- Every item there is (see Everything)
	self.Types.fractured.LootTable = BuildFracturedLoot()

	if roles then
		self.Roles = {
			fractured = table.Copy(roles),
		}
	end

	-- The base homicide spawn flow (SpawnPlayers) reads
	-- MODE.Types/MODE.Roles[MODE.Type] from the base mode's own table, so
	-- the base needs this key too or the traitor loadout call errors.
	if self.BaseClass then
		self.BaseClass.Types = self.BaseClass.Types or {}
		self.BaseClass.Types.fractured = self.Types.fractured

		if self.Roles and self.BaseClass.Roles then
			self.BaseClass.Roles.fractured = self.Roles.fractured
		end
	end
end

-- Refresh the unlimited pool whenever a round starts so weapons that were
-- registered after the gamemode loaded join the loot pool too.
function MODE:Intermission()
	if self.BaseClass and self.BaseClass.Intermission then
		self.BaseClass.Intermission(self)
	end

	if self.Types and self.Types.fractured then
		self.Types.fractured.LootTable = BuildFracturedLoot()
	end
end

-- Fractured inherits the homicide round-end code, but that code is driven by
-- the base roundStartType branches. Give the fractured round its own explicit
-- win check and round-time fallback so an unresolved traitor/innocent state
-- cannot leave the round running forever.
function MODE:ShouldRoundEnd()
	local begin = tonumber(zb.ROUND_BEGIN) or tonumber(zb.ROUND_START) or CurTime()
	if CurTime() < begin + 5 then return false end

	local endround = zb:CheckWinner(self:CheckAlivePlayers())
	if endround then return true end

	local roundTime = tonumber(self.ROUND_TIME) or tonumber(zb.ROUND_TIME) or 600
	if CurTime() >= begin + roundTime then return true end

	return nil
end

--\\ Uneasy thoughts

local AMBIENT_THOUGHTS = {
	"Nothing makes any sense anymore...",
	"What the fuck is happening?",
	"I am so confused",
	"Someone..",
	"Someone is watching me. I can feel it.",
	"Why is everything so... wrong?",
	"The walls are breathing. I swear they're breathing.",
	"I should not be here.",
	"Did you hear that too?",
	"My hands won't stop shaking.",
	"This city was never real.",
	"There is no way out. There never was.",
	"I don't remember how I got here.",
	"It's too quiet. Too quiet.",
	"I keep hearing footsteps behind me.",
	"Wake up. Wake up. WAKE UP.",
	"The faces... they all look the same.",
	"The sky is the wrong color today.",
	"I've walked this street before. Many times.",
	"Am I the murderer? No... no, I can't be.",
}

local KILL_THOUGHTS = {
	"I didn't mean to...",
	"It felt good. Why did it feel good?",
	"They deserved it. They all did.",
	"The blood won't wash off.",
	"Again. Again. AGAIN.",
}

local PAIN_THOUGHTS = {
	"It hurts. It shouldn't hurt this much.",
	"My body is not mine anymore.",
	"I can't feel my fingers.",
}

local CORPSE_THOUGHTS = {
	"They're not breathing. None of them are.",
	"Cold. So cold.",
	"Was he smiling a second ago?",
	"One more won't matter.",
}

local ALONE_THOUGHTS = {
	"Where did everyone go?",
	"Am I the only one left?",
	"Hello...? Anyone...?",
	"It knows I'm alone.",
}

-- Server-side thought display, same pattern as the artery thoughts.
function hg.FracThought(ply, text)
	if not IsValid(ply) or not text then return end

	-- No thoughts for the first minute of a round: let the intro settle.
	-- ROUND_START marks the intermission, ROUND_BEGIN is the real round start.
	local roundBegin = zb.ROUND_BEGIN or CurTime()
	if CurTime() - roundBegin < 60 then return end

	if ply.Notify then
		pcall(ply.Notify, ply, text, 0, nil, 1, nil, Color(255, 120, 120, 255))
	else
		ply:PrintMessage(HUD_PRINTCENTER, text)
	end
end

--\\ Hallucinating state

-- Seeing the black figure (or a fake player) marks the player as
-- hallucinating for a while. That state drives the Fury-13 laugh pool and
-- keeps new sightings coming without needing the player to be in pain or
-- shock first - the sighting itself is what breaks their mind.
function hg.FracHallucinate(ply, duration, laugh)
	if not IsValid(ply) then return end

	if hg.FracStartHallu then hg.FracStartHallu(ply, duration or 60) end

	-- Seeing something that isn't there is funny to a mind that is coming
	-- apart: the player laughs at their own hallucination.
	if laugh and hg.FracPlayerLaugh then
		timer.Simple(math.Rand(0.25, 0.9), function()
			if not IsValid(ply) or not ply:Alive() then return end
			hg.FracPlayerLaugh(ply, true)
		end)
	end
end

function hg.FracIsHallucinating(ply)
	if not IsValid(ply) or not ply.FracHallucinating then return false end
	return (ply.ZC_HalluUntil or 0) > CurTime()
end

-- (the clock lives in sh_weirdevents.lua: the director ends it)

local function FracNearCorpses(ply)
	for _, ent in ipairs(ents.FindInSphere(ply:GetPos(), 350)) do
		-- not one of your own making (sv_emotion.lua)
		if ent:GetClass() == "prop_ragdoll" and not (ent.hgEmoHurtBy and ent.hgEmoHurtBy[ply]) then return true end
	end

	return false
end

local function FracIsAlone(ply)
	for _, other in player.Iterator() do
		if other == ply or not IsValid(other) or not other:Alive() then continue end

		if other:GetPos():DistToSqr(ply:GetPos()) < 1500 * 1500 then return false end
	end

	return true
end

-- Contextual tracking: what you did and what was done to you.
hook.Add("PlayerDeath", "HGFrac_ThoughtKill", function(victim, inflictor, attacker)
	local _, CROUND = CurrentRound()
	if CROUND ~= "fractured" then return end

	if IsValid(attacker) and attacker:IsPlayer() and attacker ~= victim then
		attacker.FracLastKill = CurTime()
	end
end)

hook.Add("PostEntityTakeDamage", "HGFrac_ThoughtHurt", function(ent, dmg, took)
	local _, CROUND = CurrentRound()
	if CROUND ~= "fractured" then return end

	if took and IsValid(ent) and ent:IsPlayer() then
		ent.FracLastHurt = CurTime()
	end
end)

timer.Create("HGFrac_Thoughts", 24, 0, function()
	local _, CROUND = CurrentRound()
	if CROUND ~= "fractured" then return end

	for _, ply in player.Iterator() do
		if not IsValid(ply) or not ply:Alive() then continue end
		if math.random(100) > 34 + 36 * (hg.FracDecay and hg.FracDecay() or 0) then continue end

		local now = CurTime()
		local pool

		if (ply.FracLastKill or -9999) > now - 25 then
			ply.FracLastKill = nil
			pool = KILL_THOUGHTS
		elseif (ply.FracLastHurt or -9999) > now - 15 then
			ply.FracLastHurt = nil
			pool = PAIN_THOUGHTS
		elseif FracNearCorpses(ply) then
			pool = CORPSE_THOUGHTS
		elseif FracIsAlone(ply) then
			pool = ALONE_THOUGHTS
		else
			pool = AMBIENT_THOUGHTS
		end

		hg.FracThought(ply, table.Random(pool))
	end
end)

--\\ 1-in-10 exploding head on unconscious

-- This used to listen to the generic "Fake" hook, which also fires for manual
-- play-dead, knockdowns, beartraps, chokes and every other fake ragdoll. That
-- made heads pop at random during normal fights. Only roll on the actual
-- transition into unconsciousness (otrub).
hook.Add("HG_OnOtrub", "HGFrac_HeadBoom", function(ply)
	local _, CROUND = CurrentRound()
	if CROUND ~= "fractured" then return end

	if not IsValid(ply) or not ply:Alive() then return end
	-- One roll per unconscious episode. A brief needotrub flicker used to be
	-- able to fire HG_OnOtrub again and again on the same knockout.
	if ply.FracHeadBoomRolled then return end
	ply.FracHeadBoomRolled = true

	if math.random(10) ~= 1 then return end

	timer.Simple(math.Rand(0.3, 1), function()
		if not IsValid(ply) or not ply:Alive() then return end
		-- They got back up while we waited.
		if not ply.organism or not ply.organism.otrub then return end

		local ragdoll = ply.FakeRagdoll
		if not IsValid(ragdoll) then return end

		local headBone = ragdoll:LookupBone("ValveBiped.Bip01_Head1")
		if not headBone or headBone < 0 then return end

		Gib_Input(ragdoll, headBone)
		ply:Kill()
	end)
end)

hook.Add("HG_OnWakeOtrub", "HGFrac_HeadBoomReset", function(ply)
	if IsValid(ply) then ply.FracHeadBoomRolled = nil end
end)

hook.Add("PlayerSpawn", "HGFrac_HeadBoomReset", function(ply)
	ply.FracHeadBoomRolled = nil
end)

--\\ Random things spawning through the round

local SPAWNABLE_PROPS = {
	"models/props_c17/oildrum001.mdl",
	"models/props_junk/wood_crate001a.mdl",
	"models/props_c17/FurnitureDrawer001a.mdl",
	"models/props_c17/FurnitureCouch001a.mdl",
	"models/props_c17/FurnitureTable001a.mdl",
	"models/props_c17/FurnitureChair001a.mdl",
	"models/props_junk/TrafficCone001a.mdl",
	"models/props_c17/SuitCase001a.mdl",
	"models/props_junk/garbage_takeoutcart001a.mdl",
	"models/props_lab/filecabinet02.mdl",
	"models/props_c17/lampShade001a.mdl",
	"models/props_junk/sawblade001a.mdl",
	"models/props_c17/consolebox01a.mdl",
	"models/props_junk/MetalBucket01a.mdl",
	"models/props_junk/garbage_glassbottle001a.mdl",
	"models/props_c17/TrapPropeller_Engine.mdl",
	"models/props_junk/PopCan01a.mdl",
}

-- Wrecked cars from HL2. The drivable HL2/Simfphys/Glide vehicles now come
-- from the spawnmenu pools built below instead of a hardcoded jeep roll.
local SPAWNABLE_CARS = {
	"models/props_vehicles/car001a_physics.mdl",
	"models/props_vehicles/car002a_physics.mdl",
	"models/props_vehicles/car003a_physics.mdl",
	"models/props_vehicles/car004a_physics.mdl",
	"models/props_vehicles/car005a_physics.mdl",
	"models/props_vehicles/taxi001a_physics.mdl",
	"models/props_vehicles/van001a_physics.mdl",
	"models/props_vehicles/van002a_physics.mdl",
}

local fracSpawnedProps = {}

-- How often fractured litters the map with random props, vehicles and NPCs.
-- The old 45 second pace left long stretches with nothing new to find; the cap
-- has been raised alongside it so the round keeps producing spawns instead of
-- hitting the ceiling early and silently stopping.
local FRAC_PROP_INTERVAL = 20
local FRAC_PROP_CAP = 60

local function FracPickSpawnPos(ply, minDist, maxDist)
	minDist = minDist or 250
	maxDist = maxDist or 750

	local dir = Angle(0, math.random(0, 359), 0):Forward()
	local start = ply:GetPos() + dir * math.Rand(minDist, maxDist) + vector_up * 250

	local tr = util.TraceLine({
		start = start,
		endpos = start - vector_up * 600,
		filter = ply,
		mask = MASK_SOLID_BRUSHONLY,
	})

	if not tr.Hit or not tr.HitWorld then return nil end

	return tr.HitPos, tr.HitNormal
end

-- Vehicles are big. Spawning one half inside a wall looks broken and can shove
-- players through geometry, so give them a proper hull check first.
local function FracHullFits(ent, pos, ang)
	ent:SetPos(pos)
	ent:SetAngles(ang)

	local tr = util.TraceEntity({
		start = pos,
		endpos = pos,
		filter = ent,
		mask = MASK_SOLID_BRUSHONLY,
	}, ent)

	return not tr.Hit and not tr.StartSolid
end

local function FracRemoveIfStuck(ent)
	if not IsValid(ent) then return end

	local pos = ent:GetPos()
	local tr = util.TraceEntity({
		start = pos,
		endpos = pos,
		filter = ent,
		mask = MASK_SOLID_BRUSHONLY,
	}, ent)

	if tr.Hit or tr.StartSolid then
		ent:Remove()
		return nil
	end

	return ent
end

-- Everything the spawnmenu's Vehicles / NPCs tabs can create, plus every
-- Glide vehicle that registers itself with a GlideCategory. Built once (the
-- content is mounted by InitPostEntity) and reused for the whole session.
local fracSpawnPools = nil

local function BuildFracSpawnPools()
	if fracSpawnPools then return fracSpawnPools end

	local pools = {
		prop = {},
		car = {},
		glide = {},
		vehicle = {},
		simfphys = {},
		npc = {},
	}

	for _, model in ipairs(SPAWNABLE_PROPS) do
		pools.prop[#pools.prop + 1] = model
	end

	for _, model in ipairs(SPAWNABLE_CARS) do
		pools.car[#pools.car + 1] = model
	end

	-- Glide enumerates its vehicles exactly like the spawn tab does: any SENT
	-- carrying a string GlideCategory. Missiles / rotors / wheels have none.
	for class, data in pairs(scripted_ents.GetList()) do
		local t = data and data.t

		if isstring(class) and istable(t) and isstring(t.GlideCategory) and not t.AdminOnly then
			local chassis = t.ChassisModel

			-- A few vehicles may be listed without their content mounted.
			if not isstring(chassis) or file.Exists(chassis, "GAME") then
				pools.glide[#pools.glide + 1] = class
			end
		end
	end

	-- The Vehicles tab is list.Get("Vehicles"). Entries carry the model and
	-- entity class used by the sandbox vehicle spawner.
	for spawnname, data in pairs(list.Get("Vehicles") or {}) do
		if istable(data) and isstring(spawnname) and isstring(data.Class) and isstring(data.Model)
			and not data.AdminOnly and file.Exists(data.Model, "GAME") then
			pools.vehicle[#pools.vehicle + 1] = {spawnname = spawnname, data = data}
		end
	end

	-- Simfphys adds its own node to the Vehicles tab from this list and needs
	-- its spawn helper instead of a plain ents.Create.
	if simfphys and isfunction(simfphys.SpawnVehicleSimple) then
		for spawnname, data in pairs(list.Get("simfphys_vehicles") or {}) do
			if istable(data) and isstring(spawnname) and isstring(data.Class) and isstring(data.Model)
				and not data.AdminOnly and file.Exists(data.Model, "GAME") then
				pools.simfphys[#pools.simfphys + 1] = {spawnname = spawnname, data = data}
			end
		end
	end

	-- The NPCs tab is list.Get("NPC"). The key is the spawn name and the real
	-- entity class lives in data.Class; several tab entries are variants of
	-- the same class with their own model, skin and keyvalues.
	for spawnname, data in pairs(list.Get("NPC") or {}) do
		if istable(data) and isstring(spawnname) then
			local class = data.Class or spawnname

			if isstring(class) and not data.AdminOnly and not SpawnBlackList[class] and not SpawnBlackList[spawnname] then
				local model = data.Model
				local valid = true

				if istable(model) then
					valid = false

					for _, mdl in ipairs(model) do
						if isstring(mdl) and file.Exists(mdl, "GAME") then
							valid = true
							break
						end
					end
				elseif isstring(model) and not file.Exists(model, "GAME") then
					valid = false
				end

				if valid then
					pools.npc[#pools.npc + 1] = {spawnname = spawnname, data = data}
				end
			end
		end
	end

	fracSpawnPools = pools
	return pools
end

hook.Add("InitPostEntity", "HGFrac_BuildSpawnPools", function()
	BuildFracSpawnPools()
end)

local function FracPickModel(model)
	if isstring(model) then
		if file.Exists(model, "GAME") then return model end
		return
	elseif istable(model) then
		local valid = {}

		for _, mdl in ipairs(model) do
			if isstring(mdl) and file.Exists(mdl, "GAME") then
				valid[#valid + 1] = mdl
			end
		end

		if #valid > 0 then
			return valid[math.random(#valid)]
		end
	end
end

local function FracSpawnProp(model, pos)
	if not isstring(model) or not file.Exists(model, "GAME") then return end

	local ent = ents.Create("prop_physics")
	if not IsValid(ent) then return end

	ent:SetModel(model)
	ent:SetPos(pos + vector_up * 12)
	ent:SetAngles(Angle(0, math.random(0, 359), 0))
	ent:Spawn()

	return ent
end

local function FracSpawnListVehicle(entry, pos, normal)
	local data = entry.data

	local ent = ents.Create(data.Class)
	if not IsValid(ent) then return end

	ent:SetModel(data.Model)

	if istable(data.KeyValues) then
		for k, v in pairs(data.KeyValues) do
			ent:SetKeyValue(k, tostring(v))
		end
	end

	-- Same fallbacks the sandbox vehicle spawner uses for HL2 map models.
	if data.Model == "models/buggy.mdl" then
		ent:SetKeyValue("vehiclescript", "scripts/vehicles/jeep_test.txt")
	elseif data.Model == "models/vehicle.mdl" then
		ent:SetKeyValue("vehiclescript", "scripts/vehicles/jalopy.txt")
	end

	local spawnPos = pos + normal * (tonumber(data.Offset) or 0) + vector_up * 8
	local ang = Angle(0, math.random(0, 359), 0)

	if not FracHullFits(ent, spawnPos, ang) then
		ent:Remove()
		return
	end

	ent:Spawn()
	ent:Activate()

	local health = tonumber(data.Health)
	if health then
		ent:SetHealth(health)
		ent:SetMaxHealth(health)
	end

	if istable(data.Members) then
		table.Merge(ent, data.Members)
	end

	if isfunction(ent.SetVehicleClass) then
		ent:SetVehicleClass(entry.spawnname)
	end

	ent.VehicleName = entry.spawnname
	ent.ClassOverride = data.Class

	return ent
end

local function FracSpawnGlide(class, pos)
	local ent = ents.Create(class)
	if not IsValid(ent) then return end

	-- Glide sets its chassis model during Spawn; dropping it in from a little
	-- height gives the (often large) hull room to clear the floor and walls.
	ent:SetPos(pos + vector_up * 48)
	ent:SetAngles(Angle(0, math.random(0, 359), 0))
	ent:Spawn()
	ent:Activate()
	ent.init = true

	return FracRemoveIfStuck(ent)
end

local function FracSpawnSimfphys(entry, pos)
	if not (simfphys and isfunction(simfphys.SpawnVehicleSimple)) then return end

	local data = entry.data
	local ang = Angle(0, math.random(0, 359) + (data.SpawnAngleOffset or 0), 0)
	local spawnPos = pos + vector_up * 25 + (data.SpawnOffset or vector_origin)

	local ent = simfphys.SpawnVehicleSimple(entry.spawnname, spawnPos, ang)
	if not IsValid(ent) then return end

	return FracRemoveIfStuck(ent)
end

local function FracSpawnNPC(entry, pos, normal)
	local data = entry.data
	local class = data.Class or entry.spawnname

	local ent = ents.Create(class)
	if not IsValid(ent) then return end

	local offset = tonumber(data.Offset) or 32
	local skin = tonumber(data.Skin)

	ent:SetPos(pos + normal * offset)

	local ang = Angle(0, math.random(0, 359), 0)
	if data.Rotate then ang = ang + data.Rotate end
	if data.SnapToNormal then ang = normal:Angle() end
	ent:SetAngles(ang)

	local model = FracPickModel(data.Model)
	if model then
		ent:SetModel(model)
	end

	if data.Material then ent:SetMaterial(data.Material) end
	if skin then ent:SetSkin(skin) end

	local spawnflags = bit.bor(SF_NPC_FADE_CORPSE, SF_NPC_ALWAYSTHINK)
	if isnumber(data.SpawnFlags) then
		spawnflags = bit.bor(spawnflags, data.SpawnFlags)
	end
	if isnumber(data.TotalSpawnFlags) then
		spawnflags = data.TotalSpawnFlags
	end
	ent:SetKeyValue("spawnflags", spawnflags)
	ent.SpawnFlags = spawnflags

	if istable(data.KeyValues) then
		for k, v in pairs(data.KeyValues) do
			ent:SetKeyValue(k, tostring(v))
		end
	end

	-- Sandbox calls these before Spawn so turrets/cameras can set their
	-- orientation keyvalues in time.
	local onCeiling = data.OnCeiling and isfunction(data.OnCeiling) and normal.z < -0.5
	local onFloor = data.OnFloor and isfunction(data.OnFloor) and normal.z > 0.5

	if onCeiling then
		data.OnCeiling(ent)
	elseif onFloor then
		data.OnFloor(ent)
	end

	ent:Spawn()
	ent:Activate()

	-- Some NPCs pick / randomise their model during Spawn; re-apply the tab's.
	if isstring(model) and ent:GetModel():lower() ~= model:lower() then
		ent:SetModel(model)
	end
	if skin then ent:SetSkin(skin) end

	if not data.OnCeiling and not data.OnFloor and not data.NoDrop then
		ent:DropToFloor()
	end

	local health = tonumber(data.Health)
	if health then
		ent:SetHealth(health)
		ent:SetMaxHealth(health)
	end

	if istable(data.BodyGroups) then
		for k, v in pairs(data.BodyGroups) do
			ent:SetBodygroup(k, v)
		end
	end

	ent.NPCName = entry.spawnname
	ent._wasSpawnedOnCeiling = normal.z < -0.5

	return ent
end

-- How often each kind of spawn is picked. Props still dominate; the rest of
-- the Vehicles / NPC tabs share the remainder. Missing pools are skipped and
-- the weights renormalise themselves.
local FRAC_SPAWN_WEIGHTS = {
	{"prop", 40},
	{"car", 12},
	{"glide", 16},
	{"vehicle", 12},
	{"simfphys", 10},
	{"npc", 10},
}

local function FracPickSpawnKind(pools)
	local total = 0
	local choices = {}

	for _, entry in ipairs(FRAC_SPAWN_WEIGHTS) do
		local list = pools[entry[1]]

		if list and #list > 0 then
			total = total + entry[2]
			choices[#choices + 1] = {kind = entry[1], roof = total}
		end
	end

	if total == 0 then return end

	local roll = math.random(total)
	for _, choice in ipairs(choices) do
		if roll <= choice.roof then return choice.kind end
	end
end

local function FracSpawnOne(ply)
	local pools = BuildFracSpawnPools()
	local kind = FracPickSpawnKind(pools)
	if not kind then return end

	-- NPCs get a little more room so they do not materialise in a player's
	-- face; everything else keeps the normal prop radius.
	local npcSpawn = kind == "npc"
	local pos, normal = FracPickSpawnPos(ply, npcSpawn and 350 or nil, npcSpawn and 900 or nil)
	if not pos then return end

	local ent

	if kind == "prop" or kind == "car" then
		ent = FracSpawnProp(pools[kind][math.random(#pools[kind])], pos)
	elseif kind == "glide" then
		ent = FracSpawnGlide(pools.glide[math.random(#pools.glide)], pos)
	elseif kind == "vehicle" then
		ent = FracSpawnListVehicle(pools.vehicle[math.random(#pools.vehicle)], pos, normal)
	elseif kind == "simfphys" then
		ent = FracSpawnSimfphys(pools.simfphys[math.random(#pools.simfphys)], pos)
	elseif kind == "npc" then
		local entry = pools.npc[math.random(#pools.npc)]
		local npcPos, npcNormal = pos, normal
		local canSpawn = true

		-- Barnacles, ceiling turrets and cameras have to hang from a ceiling.
		if entry.data.OnCeiling then
			local tr = util.TraceLine({
				start = pos + vector_up * 8,
				endpos = pos + vector_up * 600,
				mask = MASK_SOLID_BRUSHONLY,
			})

			if not tr.Hit or tr.HitNormal.z > -0.7 then
				canSpawn = false
			else
				npcPos, npcNormal = tr.HitPos, tr.HitNormal
			end
		end

		if canSpawn then
			ent = FracSpawnNPC(entry, npcPos, npcNormal)
		end
	end

	-- If the chosen vehicle/NPC could not be placed, fall back to a prop so
	-- the spawn cadence is not wasted on a failed hull check.
	if not IsValid(ent) and #pools.prop > 0 then
		ent = FracSpawnProp(pools.prop[math.random(#pools.prop)], pos)
	end

	if not IsValid(ent) then return end

	fracSpawnedProps[#fracSpawnedProps + 1] = ent

	-- Small chance the nearby player gets a thought about it.
	if pos:DistToSqr(ply:GetPos()) < 1200 * 1200 and math.random(3) == 1 then
		hg.FracThought(ply, table.Random({"Was that always there?", "Where did that come from?", "That wasn't there a second ago."}))
	end
end

timer.Create("HGFrac_RandomSpawns", FRAC_PROP_INTERVAL, 0, function()
	local _, CROUND = CurrentRound()
	if CROUND ~= "fractured" then return end

	-- Prune removed props so the cap stays honest.
	local alive = {}
	for _, ent in ipairs(fracSpawnedProps) do
		if IsValid(ent) then alive[#alive + 1] = ent end
	end
	fracSpawnedProps = alive

	if #fracSpawnedProps >= FRAC_PROP_CAP then return end

	local targets = {}
	for _, ply in player.Iterator() do
		if IsValid(ply) and ply:Alive() then targets[#targets + 1] = ply end
	end
	if #targets == 0 then return end

	FracSpawnOne(targets[math.random(#targets)])
end)

--\\ Fractured reality: doors, flying props and sounds that aren't there

local HALLUCINATED_SOUNDS = {
	"mumbling.wav",
	"blow.mp3",
	"knock.mp3",
	"ambient/atmosphere/hole_hit1.wav",
	"ambient/atmosphere/hole_hit2.wav",
	"ambient/atmosphere/hole_hit3.wav",
	"ambient/atmosphere/hole_hit4.wav",
	"ambient/creatures/town_moan1.wav",
	"ambient/creatures/town_muffled_cry1.wav",
	"ambient/creatures/town_scared_breathing1.wav",
	"ambient/creatures/town_scared_breathing2.wav",
	"ambient/creatures/town_scared_sob1.wav",
	"ambient/creatures/town_scared_sob2.wav",
}

timer.Create("HGFrac_WeirdStuff", 32, 0, function()
	local _, CROUND = CurrentRound()
	if CROUND ~= "fractured" then return end

	for _, ply in player.Iterator() do
		if not IsValid(ply) or not ply:Alive() then continue end

		-- (from 101 on nothing happens; that becomes rarer)
		local roll = math.random(math.floor(Lerp(hg.FracDecay and hg.FracDecay() or 0, 130, 72)))

		if roll <= 16 then
			-- A door near the player opens or shuts on its own.
			local doors = {}
			for _, ent in ipairs(ents.FindInSphere(ply:GetPos(), 700)) do
				local class = ent:GetClass()
				if class == "prop_door_rotating" or class == "func_door" or class == "func_door_rotating" then
					doors[#doors + 1] = ent
				end
			end

			if #doors > 0 then
				local door = doors[math.random(#doors)]
				if IsValid(door) then
					door:Fire("Toggle", "", 0)
					door:EmitSound("doors/door_squeek1.wav", 60, 80)
				end
			end
		elseif roll <= 32 then
			-- A prop gets thrown across the room by nothing.
			local prop
			for _, ent in ipairs(ents.FindInSphere(ply:GetPos(), 700)) do
				if ent:GetClass() == "prop_physics" and IsValid(ent:GetPhysicsObject()) then
					prop = ent
					break
				end
			end

			if IsValid(prop) then
				prop:GetPhysicsObject():ApplyForceCenter(vector_up * math.Rand(6000, 14000) + VectorRand() * 2500)
			end
		elseif roll <= 55 then
			-- A sound from somewhere it shouldn't come from.
			local dir = Angle(0, math.random(0, 359), 0):Forward()
			local pos = ply:GetPos() + dir * math.Rand(200, 700) + vector_up * 40

			sound.Play(HALLUCINATED_SOUNDS[math.random(#HALLUCINATED_SOUNDS)], pos, 70, math.random(85, 115), 0.8)
		elseif roll <= 70 then
			-- Footsteps that belong to nobody, walking up from behind.
			local ang = ply:EyeAngles()
			ang.pitch = 0

			local behind = ply:GetPos() - ang:Forward() * math.Rand(250, 600) + vector_up * 4
			local steps = math.random(4, 8)

			for i = 1, steps do
				timer.Simple(i * math.Rand(0.35, 0.5), function()
					if not IsValid(ply) or not ply:Alive() then return end

					local stepPos = behind + ang:Forward() * i * 45
					sound.Play("player/footsteps/concrete" .. math.random(4) .. ".wav", stepPos, 70, math.random(90, 110), 0.85)
				end)
			end
		end
	end
end)

--\\ Staring: look at somebody for 10 seconds and your thoughts turn on them.

local STARE_THOUGHTS = {
	"Look at them. They don't deserve to be alive.",
	"You should kill them. You know you should.",
	"Nobody would notice. Nobody would care.",
	"Their neck looks so fragile from here.",
	"Stop looking at them. Or don't. Kill them.",
}

timer.Create("HGFrac_Stare", 0.5, 0, function()
	local _, CROUND = CurrentRound()
	if CROUND ~= "fractured" then return end

	for _, ply in player.Iterator() do
		if not IsValid(ply) or not ply:Alive() then continue end

		-- The player the stare is locked on, the one closest to the
		-- centre of the view.
		local target, bestDot = nil, 0

		for _, other in player.Iterator() do
			if other == ply or not IsValid(other) or not other:Alive() then continue end

			local pos = other:GetPos() + vector_up * 32
			local looking, dot = IsLookingAt(ply, pos, 0.75)
			if not looking then continue end

			-- Needs actual line of sight, not just aim direction.
			local tr = util.TraceLine({
				start = ply:EyePos(),
				endpos = pos,
				filter = {ply, other},
				mask = MASK_VISIBLE,
			})

			if tr.Fraction <= 0.95 then continue end

			if dot > bestDot then
				bestDot = dot
				target = other
			end
		end

		if not IsValid(target) then
			ply.FracStare = nil
			continue
		end

		-- Switching targets resets the stare.
		if ply.FracStare and ply.FracStare.target ~= target then
			ply.FracStare = nil
		end

		local stare = ply.FracStare or {target = target, time = 0, told = 0}
		stare.target = target
		stare.time = stare.time + 0.5
		ply.FracStare = stare

		-- 10 seconds of staring and the thoughts start telling you things.
		if stare.time >= 10 and CurTime() >= (stare.told or 0) then
			stare.told = CurTime() + 7

			hg.FracThought(ply, table.Random(STARE_THOUGHTS))
		end
	end
end)

--\\ Fear-style random events: the black figure, and people who are not there

timer.Create("HGFrac_Events", 25, 0, function()
	local mtable, CROUND = CurrentRound()
	if CROUND ~= "fractured" then return end
	if not mtable or not mtable.Events then return end

	-- Give the intro time to settle.
	if CurTime() - (zb.ROUND_BEGIN or CurTime()) < 20 then return end
	local decay = hg.FracDecay and hg.FracDecay() or 0

	for _, ply in player.Iterator() do
		if not IsValid(ply) or not ply:Alive() then continue end
		if (ply.FracEventCD or 0) > CurTime() then continue end

		-- Hallucinations reach players under stress, and anyone who has
		-- already seen the black figure or a fake player: that sighting is
		-- what starts the hallucinations in the first place.
		local hallucinating = hg.FracIsHallucinating(ply)
		local org = ply.organism

		local stressed = org and ((org.pain or 0) >= 20 or (org.shock or 0) >= 20 or (org.fear or 0) >= 20)

		-- Later on nobody needs a reason any more.
		if math.random(100) > (hallucinating and 45 or stressed and 22 or 0) + 40 * decay then continue end

		-- The killer himself does not show up before the round is a third gone, and then
		-- more and more. (Anybody can have a turn: it used to be one person each time)
		if decay > 0.3 and math.random() < 0.15 + 0.35 * decay and mtable.Events.scary_black_guy and mtable:StartEvent("scary_black_guy", ply) then
			ply.FracEventCD = CurTime() + Lerp(decay, 150, 80)
		elseif hg.FracGhost and hg.FracGhost(ply) then
			hg.FracHallucinate(ply, math.Rand(20, 30 + 35 * decay), math.random(3) == 1)
			ply.FracEventCD = CurTime() + Lerp(decay, 75, 40)
		end
	end
end)
