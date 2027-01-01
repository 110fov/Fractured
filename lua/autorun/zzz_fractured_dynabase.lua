--[[
	Fractured DynaBase include-table fix.

	The stock wOS DynaBase writer uses hardcoded offsets and only works for a
	specific include count/path-length layout. Adding the Dead Realm slot made
	it emit a truncated/misaligned include list, so the game never loaded the
	new animation model. This file replaces ReloadAnimations with a writer that
	rebuilds the include entry table and string pool correctly for any number
	of models.

	It is loaded from lua/autorun so it runs after wiltos_dynabase_loader.lua,
	then overrides wOS.DynaBase:ReloadAnimations before CreateTeams fires.
]]

if not wOS or not wOS.DynaBase then return end

local INCLUDE_MODEL_START = 737
local INCLUDE_MODEL_END_SHARED = 806
local INCLUDE_MODEL_END_MALE = INCLUDE_MODEL_END_SHARED + #"_male" * 2
local INCLUDE_MODEL_END_FEMALE = INCLUDE_MODEL_END_SHARED + #"_female" * 2
local INCLUDE_MODEL_END_ZOMBIE = INCLUDE_MODEL_END_SHARED + #"_zombie" * 2

local added = {}

function IncludeModel(mdl)
	if not mdl then return end
	if wOS.DynaBase.PreservedModels[mdl] then mdl = wOS.DynaBase.PreservedModels[mdl] end
	if table.HasValue(added, mdl) then return end
	table.insert(added, 1, mdl)
end

local function IntBytes(num)
	local t = {}
	t[1] = num % 256
	for i = 1, 3 do
		t[i + 1] = math.modf(num / (256 ^ i)) % 256
	end
	return string.char(t[1], t[2], t[3], t[4])
end

local function SetInt32(s, offset, num)
	local bytes = IntBytes(num)
	for i = 1, 4 do
		s = string.SetChar(s, offset + i, bytes:sub(i, i))
	end
	return s
end

local function ReadGameFile(path)
	local f = file.Open(path, "r", "GAME")
	if not f then return end

	local s = ""
	for i = 0, f:Size() do
		local byte = f:ReadByte()
		if byte then s = s .. string.char(byte) end
	end
	return s
end

-- Rebuild the include model group array at offset 676 and the following string
-- block. The original writer only adjusted a handful of hardcoded positions;
-- this version writes every entry's name offset explicitly.
local function WriteIncludeDat(outPath, templatePath, models, blockStart, blockEnd)
	local template = ReadGameFile(templatePath)
	if not template then return end

	local includeIndex = 676
	local prefix = template:sub(1, includeIndex)
	local middle = template:sub(includeIndex + 8 + 1, blockStart)
	local suffix = template:sub(blockEnd + 2)

	local stringStart = includeIndex + #models * 8 + #middle
	local entries = {}
	local strings = {}
	local cursor = stringStart

	for i, path in ipairs(models) do
		local entryOffset = includeIndex + (i - 1) * 8
		local nameOffset = cursor - entryOffset
		entries[#entries + 1] = string.char(0, 0, 0, 0) .. IntBytes(nameOffset)
		strings[#strings + 1] = path .. "\0"
		cursor = cursor + #path + 1
	end

	local dat = prefix .. table.concat(entries) .. middle .. table.concat(strings) .. suffix
	dat = SetInt32(dat, 336, #models) -- numincludemodels
	dat = SetInt32(dat, 76, #dat)     -- studiohdr_t.length

	file.Write(outPath, dat)
end

local function AdjustMountOrder(tbl, typ)
	if not tbl then return end

	local reference = wOS.DynaBase.FilteredLoadOrder[typ]
	local blacklist = wOS.DynaBase.FilteredBlacklist[typ]
	local plyref = wOS.DynaBase.FilteredPlayerOrder[typ]
	local plyblacklist = wOS.DynaBase.FilteredPlayerBlacklist[typ]

	local new_tbl = {}

	if WOS_DYNABASE_ENFORCECONTENT_CVAR:GetInt() > 0 then
		local cust_mount = wOS.DynaBase:GetSource("Local Player Animations")
		if cust_mount then
			if typ == WOS_DYNABASE.MALE then
				table.RemoveByValue(tbl, cust_mount.Male)
			elseif typ == WOS_DYNABASE.FEMALE then
				table.RemoveByValue(tbl, cust_mount.Female)
			elseif typ == WOS_DYNABASE.ZOMBIE then
				table.RemoveByValue(tbl, cust_mount.Zombie)
			else
				table.RemoveByValue(tbl, cust_mount.Shared)
			end
		end
	end

	if reference then
		for _, path in ipairs(reference) do
			path = wOS.DynaBase.PreservedModels[path] or path
			if not table.HasValue(tbl, path) then continue end
			table.insert(new_tbl, path)
			table.RemoveByValue(tbl, path)
		end
	end

	if WOS_DYNABASE_ENFORCECONTENT_CVAR:GetInt() >= 2 and reference then return new_tbl end

	if plyref then
		for _, path in ipairs(plyref) do
			path = wOS.DynaBase.PreservedModels[path] or path
			if not table.HasValue(tbl, path) then continue end
			table.insert(new_tbl, path)
			table.RemoveByValue(tbl, path)
		end
	end

	if plyblacklist then
		for _, path in ipairs(plyblacklist) do
			path = wOS.DynaBase.PreservedModels[path] or path
			table.RemoveByValue(tbl, path)
		end
	end

	table.Add(new_tbl, tbl)

	if blacklist then
		for _, path in ipairs(blacklist) do
			path = wOS.DynaBase.PreservedModels[path] or path
			table.RemoveByValue(new_tbl, path)
		end
	end

	return new_tbl
end

function wOS.DynaBase:ReloadAnimations()
	if self.LIVE_RELOAD then
		local seq = LocalPlayer():LookupSequence("_dynamic_wiltos_enabled_")
		if seq <= 0 then
			chat.AddText(Color(255, 0, 0), "[wOS-Dynabase] Dynamic Animation Base failed due to conflicting animation base. Enter wos_dynabase_help into console to find the conflict, unsubscribe from the addon, and restart Garry's Mod.\n\nIf you are on someone's server, contact the owner to ensure they do not have a conflicting animation addon as required content.")
			return
		end
	end

	added = table.Copy(self.DefaultTable.Male)
	hook.Call("PreLoadAnimations", nil, WOS_DYNABASE.MALE, added)
	local ntable = AdjustMountOrder(added, WOS_DYNABASE.MALE)
	added = ntable or added
	hook.Call("PreMountAnimation", nil, WOS_DYNABASE.MALE, added)
	WriteIncludeDat("wos/dynabase/anim_dynamic_male.dat", "models/player/wiltos/anim_dynamic_maleptr.mdl", added, INCLUDE_MODEL_START, INCLUDE_MODEL_END_MALE)
	hook.Call("PostMountAnimation", nil, WOS_DYNABASE.MALE, added)

	added = table.Copy(wOS.DynaBase.DefaultTable.Female)
	hook.Call("PreLoadAnimations", nil, WOS_DYNABASE.FEMALE, added)
	ntable = AdjustMountOrder(added, WOS_DYNABASE.FEMALE)
	added = ntable or added
	hook.Call("PreMountAnimation", nil, WOS_DYNABASE.FEMALE, added)
	WriteIncludeDat("wos/dynabase/anim_dynamic_female.dat", "models/player/wiltos/anim_dynamic_femaler.mdl", added, INCLUDE_MODEL_START, INCLUDE_MODEL_END_FEMALE)
	hook.Call("PostMountAnimation", nil, WOS_DYNABASE.FEMALE, added)

	added = table.Copy(wOS.DynaBase.DefaultTable.Zombie)
	hook.Call("PreLoadAnimations", nil, WOS_DYNABASE.ZOMBIE, added)
	ntable = AdjustMountOrder(added, WOS_DYNABASE.ZOMBIE)
	added = ntable or added
	hook.Call("PreMountAnimation", nil, WOS_DYNABASE.ZOMBIE, added)
	WriteIncludeDat("wos/dynabase/anim_dynamic_zombie.dat", "models/player/wiltos/anim_dynamic_zombier.mdl", added, INCLUDE_MODEL_START, INCLUDE_MODEL_END_ZOMBIE)
	hook.Call("PostMountAnimation", nil, WOS_DYNABASE.ZOMBIE, added)

	added = table.Copy(wOS.DynaBase.DefaultTable.Shared)
	hook.Call("PreLoadAnimations", nil, WOS_DYNABASE.SHARED, added)
	ntable = AdjustMountOrder(added, WOS_DYNABASE.SHARED)
	added = ntable or added
	hook.Call("PreMountAnimation", nil, WOS_DYNABASE.SHARED, added)
	WriteIncludeDat("wos/dynabase/anim_dynamic.dat", "models/player/wiltos/anim_dynamic_pointer.mdl", added, INCLUDE_MODEL_START, INCLUDE_MODEL_END_SHARED)
	hook.Call("PostMountAnimation", nil, WOS_DYNABASE.SHARED, added)

	if SERVER then
		hook.Call("PostLoadAnimations")
		return
	end

	if wOS.DynaBase.InitCompleted and not WOS_DYNABASE_SHOULDHOTLOAD_CVAR:GetBool() then return end
	wOS.DynaBase.ReloadModelBool = true
end

-- The xdReanims base (workshop 2143558752) replaces m_anm.mdl too. Its copy pulls in the old
-- Dead Realm walk (models/xdreanims/*_slot_039), whose clips have the same names as the ordinary
-- ones: with nothing in the hands you then walk as if you carried a rifle. Our server does not
-- send it any more, but people can be subscribed to it themselves. Whoever ends up with that
-- m_anm.mdl gets the one of DynaBase put on top of it, for this session.
if CLIENT then
	local DYNABASE = "2916561591"

	local function WrongBase()
		for _, path in ipairs({"models/m_anm.mdl", "models/f_anm.mdl"}) do
			local data = file.Read(path, "GAME")
			if data and string.find(data, "models/xdreanims/", 1, true) then return true end
		end
		return false
	end

	local function Repair()
		if not WrongBase() then return end
		steamworks.DownloadUGC(DYNABASE, function(path)
			if path then game.MountGMA(path) end
			if not path or WrongBase() then
				print("[Fractured] Your walking animations are replaced by another addon (xdReanims base, 2143558752). Unsubscribe from it and restart the game.")
				return
			end
			-- load the models again, without the chat message of the menu
			wOS.DynaBase.FIRST_TIME_LOADED = nil
			wOS.DynaBase.ReloadModelBool = true
			print("[Fractured] Walking animations repaired (xdReanims base was in the way)")
		end)
	end

	-- after DynaBase has tried to put its own on top
	hook.Add("InitPostEntity", "Fractured.RepairWalkAnimations", function() timer.Simple(1, Repair) end)
end

print("[Fractured] DynaBase include writer override loaded")
