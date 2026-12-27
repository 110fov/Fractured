-- Dead Realm Human movement compatibility for ZCity / wOS DynaBase.
--
-- Workshop addon 2903472153 ("xdR Dead Realm Human") is animation slot 039.
-- The pack's clips originally duplicated base labels (idle_all_01 / run_all_01)
-- and used walk_all_01 / cwalk_all_01 for walk/crouch. Duplicate labels always
-- resolved to the base ZCity clip first. Fractured ships patched copies whose
-- movement sequences have unique dr_* labels and no activities, so they never
-- replace ZCity's own animations. Only dr_walk_all is used, for the alt-walk
-- (see lua/homigrad/movement/sh_anims.lua). The patched copy still points at the original
-- .ani files under models/xdreanims, so animation data is shared, not copied.

local DEADREAL_MALE = "models/fractured/deadrealm/m_anm_slot_039.mdl"
local DEADREAL_FEMALE = "models/fractured/deadrealm/f_anm_slot_039.mdl"
local DEADREAL_OLD_MALE = "models/xdreanims/m_anm_slot_039.mdl"
local DEADREAL_OLD_FEMALE = "models/xdreanims/f_anm_slot_039.mdl"
local DEADREAL_MISSING_ZOMBIE = "models/xdreanims/z_anm_slot_039.mdl"

-- Multiplayer clients need the patched models and their .ani data. The base
-- animation addon is sent via resource.AddWorkshop in loader.lua.
if SERVER then
	local deadrealmFiles = {
		DEADREAL_MALE,
		DEADREAL_FEMALE,
		-- Original slot models too (DynaBase may still reference them).
		DEADREAL_OLD_MALE,
		DEADREAL_OLD_FEMALE,
		"models/xdreanims/m_anm_slot_039.ani",
		"models/xdreanims/f_anm_slot_039.ani",
		-- xdReanims base dependencies (workshop addon 2143558752). These are
		-- kept locally as well so a server without the Workshop copy still has
		-- the base skeleton/animation data the slot models expect.
		"models/m_xda.mdl",
		"models/m_xda.ani",
		"models/f_xda.mdl",
		"models/f_xda.ani",
		"models/z_xda.mdl",
		"models/z_xda.ani",
		"models/m_anm.mdl",
		"models/m_anm.ani",
		"models/f_anm.mdl",
		"models/f_anm.ani",
		"models/z_anm.mdl",
		"models/z_anm.ani",
		"models/xdreanims/atlas_anm_base.mdl",
		"models/xdreanims/f_anm_base.mdl",
		"models/xdreanims/krall_anm_base.mdl",
		"models/xdreanims/m_anm_base.mdl",
		"models/xdreanims/pbody_anm_base.mdl",
		"models/xdreanims/vortigaunt_anm_base.mdl",
		"models/xdreanims/z_anm_base.mdl",
		"models/player/wiltos/anim_base.mdl",
		"models/player/wiltos/anim_base_female.mdl",
		"models/player/wiltos/anim_base_male.mdl",
		"models/player/wiltos/anim_base_zombie.mdl",
	}
	for _, path in ipairs(deadrealmFiles) do
		if file.Exists(path, "GAME") then
			resource.AddFile(path)
		end
	end
end

local function DeadRealmEnabled()
	-- Must match the convar in lua/homigrad/movement/sh_anims.lua. The old
	-- hg_deadrealm_anims name is intentionally not read: a stale archived 0
	-- under that name disabled the replacement before it could ever load.
	local cvar = GetConVar("hg_deadrealm_movement")
	return not cvar or cvar:GetBool()
end

local function PinDeadRealmMovement(typ, added)
	if not added then return end

	-- The pack only ships a male and a female set. The legacy table marks it
	-- as zombie-compatible, which would add a nonexistent z_ slot to the
	-- zombie pointer model; strip it out instead of asking the engine to load
	-- a missing animation model.
	table.RemoveByValue(added, DEADREAL_MISSING_ZOMBIE)

	-- Remove the unpatched workshop path. Its walk/crouch labels duplicate the
	-- base activities and can win the weighted activity selection at random.
	table.RemoveByValue(added, DEADREAL_OLD_MALE)
	table.RemoveByValue(added, DEADREAL_OLD_FEMALE)

	if not DeadRealmEnabled() then return end

	local path
	if typ == WOS_DYNABASE.MALE then
		path = DEADREAL_MALE
	elseif typ == WOS_DYNABASE.FEMALE then
		path = DEADREAL_FEMALE
	else
		return
	end

	if not file.Exists(path, "GAME") then return end

	local oldPath = typ == WOS_DYNABASE.MALE and DEADREAL_OLD_MALE or DEADREAL_OLD_FEMALE

	-- Respect an explicit server blacklist if one is configured. Check both
	-- the patched path and the original workshop path so an admin blacklisting
	-- slot 039 disables the replacement too.
	local blacklist = wOS.DynaBase.FilteredBlacklist and wOS.DynaBase.FilteredBlacklist[typ]
	if blacklist and (table.HasValue(blacklist, path) or table.HasValue(blacklist, oldPath)) then
		table.RemoveByValue(added, path)
		return
	end

	-- Respect DynaBase's strict server mount-order enforcement. When content is
	-- restricted to the enforced list, do not inject a source that the server
	-- did not put in that list. Accept either the patched or original path.
	if WOS_DYNABASE_ENFORCECONTENT_CVAR and WOS_DYNABASE_ENFORCECONTENT_CVAR:GetInt() >= 2 then
		local reference = wOS.DynaBase.FilteredLoadOrder and wOS.DynaBase.FilteredLoadOrder[typ]
		if reference and not table.HasValue(reference, path) and not table.HasValue(reference, oldPath) then return end
	end

	table.RemoveByValue(added, path)
	table.insert(added, 1, path)
end

hook.Add("PreLoadAnimations", "ZCity.DeadRealmMovementInclude", function(gender)
	if not DeadRealmEnabled() then return end

	local path
	if gender == WOS_DYNABASE.MALE then
		path = DEADREAL_MALE
	elseif gender == WOS_DYNABASE.FEMALE then
		path = DEADREAL_FEMALE
	else
		return
	end

	if path and file.Exists(path, "GAME") then
		IncludeModel(path)
	end
end)

-- If the old workshop slot was added through DynaBase's legacy "Create User
-- Mounts" button, it also lives in data/wos/dynabase/local_male.dat. Strip it
-- there too, otherwise its walk_all_01/cwalk_all_01 labels would be appended
-- after the patched model and reintroduce the duplicate activities.
hook.Add("PreCreateLocalAnimation", "ZCity.DeadRealmRemoveOldLocal", function(typ, added)
	if not added then return end
	table.RemoveByValue(added, DEADREAL_OLD_MALE)
	table.RemoveByValue(added, DEADREAL_OLD_FEMALE)
end)

hook.Add("PreMountAnimation", "ZCity.DeadRealmMovementPriority", PinDeadRealmMovement)
