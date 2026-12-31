-- Reading a field of a player, a weapon or an entity (ply.something) goes through the
-- __index of its metatable, and that asks the engine for the Lua table of the entity every
-- single time. The mod reads such fields thousands of times a frame, so this one call was a
-- fifth of all the Lua time. Here the table is asked for once per entity and frame.
-- fractured_fast_index 0 (before the map starts) leaves everything as it was.
AddCSLuaFile()

local cv = CreateConVar("fractured_fast_index", "1", FCVAR_ARCHIVE, "Keep the Lua tables of entities at hand for a frame", 0, 1)
if not cv:GetBool() then return end

local ENTITY, PLAYER, WEAPON = FindMetaTable("Entity"), FindMetaTable("Player"), FindMetaTable("Weapon")
if not ENTITY or not PLAYER or not WEAPON then return end
local GetTable, GetOwner = ENTITY.GetTable, ENTITY.GetOwner

-- IsValid is asked more than anything else (9000 times a frame with twenty people): it read .IsValid
-- of the thing twice through the __index below. For what the engine knows it goes straight there now.
local EntValid = ENTITY.IsValid
local VALID = { [ENTITY] = EntValid, [PLAYER] = EntValid, [WEAPON] = EntValid }
for _, name in ipairs({ "NPC", "Vehicle", "NextBot", "CSEnt" }) do
	local meta = FindMetaTable(name)
	if meta then VALID[meta] = EntValid end
end
local PHYS = FindMetaTable("PhysObj")
if PHYS and PHYS.IsValid then VALID[PHYS] = PHYS.IsValid end
local getmetatable = getmetatable
function IsValid(object)
	if not object then return false end
	local known = VALID[getmetatable(object)]
	if known then return known(object) end
	local isvalid = object.IsValid
	if not isvalid then return false end
	return isvalid(object)
end

local kept = {}
local function Clear() kept = {} end
hook.Add("Think", "00_fast_index", Clear)
hook.Add("Tick", "00_fast_index", Clear)
hook.Add("OnEntityCreated", "00_fast_index", function(ent) kept[ent] = nil end)
hook.Add("NetworkEntityCreated", "00_fast_index", function(ent) kept[ent] = nil end)
hook.Add("EntityRemoved", "00_fast_index", function(ent) kept[ent] = nil end)

local SetTable = ENTITY.SetTable
if SetTable then
	function ENTITY:SetTable(tab)
		kept[self] = nil
		return SetTable(self, tab)
	end
end

function PLAYER:__index(key)
	local val = PLAYER[key]
	if val ~= nil then return val end
	val = ENTITY[key]
	if val ~= nil then return val end
	local tab = kept[self]
	if tab == nil then
		tab = GetTable(self)
		if tab == nil then return nil end
		kept[self] = tab
	end
	return tab[key]
end

function WEAPON:__index(key)
	local val = WEAPON[key]
	if val ~= nil then return val end
	val = ENTITY[key]
	if val ~= nil then return val end
	local tab = kept[self]
	if tab == nil then
		tab = GetTable(self)
		if tab ~= nil then kept[self] = tab end
	end
	if tab ~= nil then
		val = tab[key]
		if val ~= nil then return val end
	end
	if key == "Owner" then return GetOwner(self) end
	return nil
end

function ENTITY:__index(key)
	local val = ENTITY[key]
	if val ~= nil then return val end
	local tab = kept[self]
	if tab == nil then
		tab = GetTable(self)
		if tab ~= nil then kept[self] = tab end
	end
	if tab ~= nil then
		val = tab[key]
		if val ~= nil then return val end
	end
	if key == "Owner" then return GetOwner(self) end
	return nil
end