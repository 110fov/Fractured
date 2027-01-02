-- Discoveries: every weapon starts unknown. Inspecting it (or just picking it
-- up, for melee weapons and those that have no inspect) learns it for good. Until then its
-- name shows as gibberish in the weapon wheel, pickup feed and so on.
--
-- Saved per player on the server (sqlite hg_discoveries), sent to the owner.

hg = hg or {}
hg.Discoveries = hg.Discoveries or {}

local NET_SYNC = "hg_disc_sync"
local NET_ADD = "hg_disc_add"
local NET_INSPECT = "hg_disc_inspect"

-- things that are tools, not weapons: always known, never listed
local EXEMPT = {
	weapon_hands_sh = true, weapon_physgun = true, weapon_physcannon = true,
	gmod_tool = true, gmod_camera = true, weapon_hg_coolhands = true,
	weapon_airstriketool = true, weapon_airstriketool2 = true, weapon_airstriketool3 = true,
	glide_instant_repair = true,
}

local function ClassOf(wep)
	if isstring(wep) then return wep end
	if IsValid(wep) then return wep:GetClass() end
end

-- can this class be discovered at all
function hg.IsDiscoverable(class)
	class = ClassOf(class)
	if not class or EXEMPT[class] then return false end
	if string.find(class, "hands", 1, true) then return false end
	local stored = weapons.GetStored(class)
	if not stored or stored.hgNoModel then return false end
	return true
end

-- guns with an inspect are discovered by inspecting, everything else on pickup
function hg.IsInspectable(class)
	class = ClassOf(class)
	local stored = class and weapons.GetStored(class)
	if not stored or stored.AllowedInspect == false then return false end
	if class == "weapon_melee" or weapons.IsBasedOn(class, "weapon_melee") then return false end
	return weapons.IsBasedOn(class, "homigrad_base") or class == "homigrad_base"
end

function hg.DiscoveryRealName(class)
	class = ClassOf(class)
	if not class then return "" end
	local phrase = language and language.GetPhrase(class)
	if phrase and phrase ~= class then return phrase end
	local stored = weapons.GetStored(class)
	local name = stored and stored.PrintName or class
	return language and language.GetPhrase(name) or name
end

function hg.DiscoveryDescription(class)
	local stored = weapons.GetStored(ClassOf(class) or "")
	local desc = stored and (stored.Instructions or stored.Description or stored.Purpose) or ""
	if not isstring(desc) then desc = "" end
	desc = string.Trim(string.gsub(desc, "<[^>]*>", ""))
	return desc ~= "" and desc or "No notes on this one."
end

-- What can really turn up in a round: everything the modes hand out or put in their
-- loot, the loot boxes, the traitor and class loadouts, the occupations. Read out of
-- those files themselves once per map on the server, so a weapon added to a mode is in
-- here without anybody keeping a list. The Fractured homicide pool does not count.
local NET_FOUND = "hg_disc_found"
hg.DiscoveryFound = hg.DiscoveryFound or {}

if SERVER then
	util.AddNetworkString(NET_FOUND)
	local SKIP = { homicide_fractured = true, eventhandler = true }
	local packed

	local function Read(path, out)
		local s = file.Read(path, "GAME")
		if not s then return end
		s = string.gsub(s, "%-%-%[%[.-%]%]", "")
		s = string.gsub(s, "/%*.-%*/", "")
		s = string.gsub(s, "[^\n]+", function(line) return (string.gsub(line, "%-%-.*$", "")) end)
		for class in string.gmatch(s, "[\"'\"]([%w_]+)[\"'\"]") do
			if out[class] == nil then out[class] = weapons.GetStored(class) and hg.IsDiscoverable(class) and true or false end
		end
	end

	local function Folder(path, out, skip)
		local files, dirs = file.Find(path .. "/*", "GAME")
		for _, f in ipairs(files or {}) do
			if string.EndsWith(f, ".lua") then Read(path .. "/" .. f, out) end
		end
		for _, d in ipairs(dirs or {}) do
			if not (skip and skip[d]) then Folder(path .. "/" .. d, out) end
		end
	end

	function hg.DiscoveryScan()
		local out = {}
		local gm = "gamemodes/zcity/gamemode/"
		Folder(gm .. "modes", out, SKIP)
		Read(gm .. "libraries/sv_lootspawn.lua", out)
		Read("lua/homigrad/sh_prop_weapons.lua", out) -- what lies about on the maps
		Folder("lua/homigrad/playerclass/classes", out)
		Folder("lua/homigrad/occupations", out)
		Read("lua/initpost/menu-n-derma/derma/cl_menu_traitor.lua", out)
		-- and what those turn into: a smashed bottle, a broken spear
		for _ = 1, 2 do
			for class, ok in pairs(table.Copy(out)) do
				local s = ok and file.Read("lua/weapons/" .. class .. ".lua", "GAME")
				for made in string.gmatch(s or "", "Give%(%s*[\"'\"]([%w_]+)[\"'\"]") do
					if out[made] == nil then out[made] = weapons.GetStored(made) and hg.IsDiscoverable(made) and true or false end
				end
			end
		end
		local list = {}
		for class, ok in pairs(out) do if ok then list[#list + 1] = class end end
		table.sort(list)
		hg.DiscoveryFound = {}
		for _, class in ipairs(list) do hg.DiscoveryFound[class] = true end
		packed = util.Compress(table.concat(list, " "))
		return list
	end

	function hg.DiscoverySendFound(ply)
		if not packed then hg.DiscoveryScan() end
		net.Start(NET_FOUND)
			net.WriteUInt(#packed, 16)
			net.WriteData(packed, #packed)
		net.Send(ply)
	end
else
	net.Receive(NET_FOUND, function()
		local s = util.Decompress(net.ReadData(net.ReadUInt(16)))
		hg.DiscoveryFound = {}
		for class in string.gmatch(s or "", "%S+") do hg.DiscoveryFound[class] = true end
	end)
end

-- every discoverable weapon class, sorted by name
function hg.DiscoveryAll()
	local out = {}
	local filtered = next(hg.DiscoveryFound) ~= nil
	for _, t in ipairs(weapons.GetList()) do
		local class = t.ClassName
		if class and hg.IsDiscoverable(class) and (not filtered or hg.DiscoveryFound[class]) and (filtered or t.Spawnable ~= false or weapons.IsBasedOn(class, "homigrad_base")) then
			out[#out + 1] = class
		end
	end
	table.sort(out, function(a, b) return hg.DiscoveryRealName(a) < hg.DiscoveryRealName(b) end)
	return out
end

---------------------------------------------------------------------------
if SERVER then
	util.AddNetworkString(NET_SYNC)
	util.AddNetworkString(NET_ADD)
	util.AddNetworkString(NET_INSPECT)

	sql.Query("CREATE TABLE IF NOT EXISTS hg_discoveries (steamid TEXT NOT NULL, class TEXT NOT NULL, PRIMARY KEY (steamid, class))")

	local cache = {}

	local function Key(ply) return ply:IsBot() and ("BOT_" .. ply:Nick()) or ply:SteamID64() end

	local function Load(ply)
		local key = Key(ply)
		if cache[key] then return cache[key] end
		local set = {}
		local rows = sql.Query("SELECT class FROM hg_discoveries WHERE steamid = " .. sql.SQLStr(key))
		if istable(rows) then
			for _, r in ipairs(rows) do set[r.class] = true end
		end
		cache[key] = set
		return set
	end

	local function Count(set)
		local n = 0
		for _ in pairs(set) do n = n + 1 end
		return n
	end

	local function PushCount(ply, set)
		if XP and XP.SetDiscoveries then XP.SetDiscoveries(ply, Count(set)) end
	end

	function hg.PlayerDiscovered(ply, class)
		return Load(ply)[class] == true
	end

	function hg.Discover(ply, class)
		if not IsValid(ply) or not ply:IsPlayer() or ply:IsBot() then return false end
		if not hg.IsDiscoverable(class) then return false end
		local set = Load(ply)
		if set[class] then return false end
		set[class] = true
		sql.Query("INSERT OR IGNORE INTO hg_discoveries (steamid, class) VALUES (" .. sql.SQLStr(Key(ply)) .. ", " .. sql.SQLStr(class) .. ")")
		net.Start(NET_ADD)
			net.WriteString(class)
		net.Send(ply)
		PushCount(ply, set)
		hook.Run("HG_WeaponDiscovered", ply, class)
		return true
	end

	local function SyncAll(ply)
		local set = Load(ply)
		local list = table.GetKeys(set)
		net.Start(NET_SYNC)
			net.WriteUInt(#list, 12)
			for _, c in ipairs(list) do net.WriteString(c) end
		net.Send(ply)
		PushCount(ply, set)
	end

	hook.Add("PlayerInitialSpawn", "hg_discoveries_load", function(ply)
		timer.Simple(2, function()
			if not IsValid(ply) or ply:IsBot() then return end
			SyncAll(ply)
			hg.DiscoverySendFound(ply)
		end)
	end)

	hook.Add("PlayerDisconnected", "hg_discoveries_free", function(ply)
		cache[Key(ply)] = nil
	end)

	-- the client says it inspected the gun it's holding
	net.Receive(NET_INSPECT, function(_, ply)
		if (ply.hgDiscNext or 0) > CurTime() then return end
		ply.hgDiscNext = CurTime() + 0.5
		local class = net.ReadString()
		local wep = ply:GetActiveWeapon()
		if not IsValid(wep) or wep:GetClass() ~= class then return end
		hg.Discover(ply, class)
	end)

	-- melee weapons and those with no inspect are learned as soon as they're picked up
	hook.Add("WeaponEquip", "hg_discoveries_pickup", function(wep, ply)
		if not IsValid(wep) or not IsValid(ply) then return end
		local class = wep:GetClass()
		if hg.IsInspectable(class) then return end
		timer.Simple(0, function()
			if IsValid(ply) then hg.Discover(ply, class) end
		end)
	end)

	concommand.Add("hg_discoveries_reset", function(ply, _, args)
		if IsValid(ply) and not ply:IsSuperAdmin() then return end
		local target = IsValid(ply) and ply or nil
		if args[1] then
			for _, p in ipairs(player.GetAll()) do
				if string.find(string.lower(p:Nick()), string.lower(args[1]), 1, true) then target = p end
			end
		end
		if not IsValid(target) then return end
		sql.Query("DELETE FROM hg_discoveries WHERE steamid = " .. sql.SQLStr(Key(target)))
		cache[Key(target)] = nil
		SyncAll(target)
	end)
	return
end

---------------------------------------------------------------------------
-- CLIENT
---------------------------------------------------------------------------
hg.DiscoveriesReady = hg.DiscoveriesReady or false

---------------------------------------------------------------------------
-- Weapon preview models: the model the player actually holds, not the old
-- placeholder SWEP.WorldModel (guns use a CSS w_ model there, knives a combat
-- knife). Used by the loadout and discoveries previews.
--   melee with a custom blade  -> WorldModelExchange (bonemerged into the hand)
--   guns                       -> WorldModelFake + FakeBodyGroups (arms hidden)
--   meds / poisons             -> SWEP.Model
--   other melee                -> its own world model, or WorldModelReal
---------------------------------------------------------------------------
-- util.IsValidModel is false on the client for a model nothing has loaded yet
-- (the bow, bandages, pills...), so a model whose file is mounted counts too.
-- Cached: this runs for every row of the loadout and discoveries lists.
local validCache = {}
local function ValidMdl(m)
	if not isstring(m) or m == "" then return false end
	local ok = validCache[m]
	if ok == nil then
		ok = util.IsValidModel(m) or file.Exists(m, "GAME")
		validCache[m] = ok
	end
	return ok
end
hg.WeaponPreviewValidModel = ValidMdl

-- shared placeholder world models that don't look like the weapon
local PLACEHOLDER = {
	["models/weapons/combatknife/tactical_knife_iw7_wm.mdl"] = true,
	["models/weapons/tfa_ins2/upgrades/phy_optic_eotech.mdl"] = true,
	["models/weapons/w_357.mdl"] = true, -- weapon_base default, inherited by SWEPs that never set one
}

hg.WeaponPreviewOverride = hg.WeaponPreviewOverride or {}
hg.WeaponPreviewOverride.weapon_kar98 = "models/weapons/zcity/gleb/w_kar98k.mdl"
-- preview-only stand-ins where the SWEP's own model is the wrong object (all
-- base-game models, so every client has them; a missing one falls through):
hg.WeaponPreviewOverride.weapon_bombvest = "models/dynamite/dynamite.mdl"            -- world model is a cardboard box
hg.WeaponPreviewOverride.weapon_traitor_poison2 = "models/healthvial.mdl"            -- VX vial (was a pop can)
hg.WeaponPreviewOverride.weapon_traitor_poison4 = "models/healthvial.mdl"            -- curare vial (was a pop can)
hg.WeaponPreviewOverride.weapon_traitor_poison_consumable = "models/props_lab/jar01b.mdl" -- cyanide capsule (was a flare)

function hg.WeaponHandModel(class)
	-- armour (ent_armor_<name>): the model worn on the player
	local armorName = string.match(class, "^ent_armor_(.+)$")
	if armorName and hg.armor then
		for _, slot in pairs(hg.armor) do
			local a = istable(slot) and slot[armorName]
			if istable(a) then
				if ValidMdl(a[2]) then return a[2], nil, false end
				if ValidMdl(a.model) then return a.model, nil, false end
			end
		end
		return
	end
	local swep = weapons.Get(class) -- includes the base's fields
	if not swep then return end
	-- fractured: weapons whose in-hand model isn't shipped; use their real
	-- world model from the fractured content addon instead
	local fixed = hg.WeaponPreviewOverride and hg.WeaponPreviewOverride[class]
	if fixed and ValidMdl(fixed) then return fixed, nil, false end
	if ValidMdl(swep.WorldModelExchange) then return swep.WorldModelExchange, nil, false end
	if ValidMdl(swep.WorldModelFake) then return swep.WorldModelFake, swep.FakeBodyGroups, true end
	if ValidMdl(swep.Model) then return swep.Model, nil, false end
	-- melee with no separate blade: its own world model is the knife on its own;
	-- the in-hand c_ model has the blade parented to the hand
	if ValidMdl(swep.WorldModel) and not PLACEHOLDER[swep.WorldModel] and ValidMdl(swep.WorldModelReal) then
		return swep.WorldModel, nil, false
	end
	if ValidMdl(swep.WorldModelReal) then return swep.WorldModelReal, nil, true end
	-- IEDs draw this phone bomb themselves and leave WorldModel unset
	local ied = "models/saraphines/insurgency explosives/ied/insurgency_ied_phone.mdl"
	if string.find(class, "ied", 1, true) and ValidMdl(ied) then return ied, nil, false end
	if ValidMdl(swep.WorldModel) and not PLACEHOLDER[swep.WorldModel] then return swep.WorldModel, nil, false end
end

-- the model a 3D preview should show for a class: the held-weapon model,
-- else the plain world / view model. Used by the discoveries menu and the
-- loadout menus, so both always show the same thing.
-- what draws itself instead of a model: class -> { draw = function(ent), size, center }
hg.WeaponPreviewDraw = hg.WeaponPreviewDraw or {}
function hg.WeaponPreviewModel(class)
	if hg.WeaponPreviewDraw[class] then return "models/props_junk/PopCan01a.mdl", "own:" .. class, false end
	local mdl, bodygroups, hideArms = hg.WeaponHandModel(class)
	if mdl then return mdl, bodygroups, hideArms end
	local stored = weapons.GetStored(class)
	local m = stored and stored.WorldModel
	if not isstring(m) or m == "" then m = stored and stored.ViewModel end
	if ValidMdl(m) then return m, nil, false end
end

-- arm / hand bones of viewmodel-style models (not gun parts like "handle",
-- "handguard" or "charging_handle")
local ARM_WORDS = { "bip01", "clavicle", "finger", "wrist", "forearm", "upperarm", "uparm", "loarm", "thumb", "palm" }
local function IsArmBone(name)
	name = string.lower(name or "")
	for _, w in ipairs(ARM_WORDS) do
		if string.find(name, w, 1, true) then return true end
	end
	if string.find(name, "hand", 1, true) and not string.find(name, "handl", 1, true) and not string.find(name, "handg", 1, true) then return true end
	if string.find(name, "arm", 1, true) and (string.find(name, "[%._ ]arm") or string.find(name, "^arm") or string.find(name, "arm[%._ lr]")) then return true end
	return false
end

-- a bone can only be shrunk away if nothing under it stays visible, because
-- scaling a bone scales everything parented to it
local function KeepParents(ent, hide)
	local changed = true
	while changed do
		changed = false
		for b in pairs(hide) do
			for _, c in ipairs(ent:GetChildBones(b) or {}) do
				if not hide[c] then hide[b] = nil changed = true break end
			end
		end
	end
end

local function Grow(box, p)
	if not box[1] then box[1], box[2] = Vector(p), Vector(p) return end
	local mn, mx = box[1], box[2]
	mn.x, mn.y, mn.z = math.min(mn.x, p.x), math.min(mn.y, p.y), math.min(mn.z, p.z)
	mx.x, mx.y, mx.z = math.max(mx.x, p.x), math.max(mx.y, p.y), math.max(mx.z, p.z)
end

local function Touch(a, b, m)
	return a[1].x - m <= b[2].x and b[1].x - m <= a[2].x
		and a[1].y - m <= b[2].y and b[1].y - m <= a[2].y
		and a[1].z - m <= b[2].z and b[1].z - m <= a[2].z
end

local fitCache = {}

-- Works out what to hide and where the weapon sits. Needs real bone matrices,
-- so it runs while the model panel is drawing (hg.WeaponPreviewPreDraw).
local function ComputeFit(ent, mdl, hideArms)
	ent:SetupBones()
	local hide = {}
	if hideArms then
		for b = 0, ent:GetBoneCount() - 1 do
			if IsArmBone(ent:GetBoneName(b)) then hide[b] = true end
		end
		KeepParents(ent, hide)
	end

	-- posed mesh points per bone
	local boxes, counts = {}, {}
	local ok, meshes, binds = pcall(util.GetModelMeshes, mdl, 0)
	if ok and istable(meshes) and istable(binds) then
		for _, m in ipairs(meshes) do
			local verts = m.verticies or m.triangles or {}
			local step = math.max(1, math.floor(#verts / 1500))
			for i = 1, #verts, step do
				local v = verts[i]
				local bone, best = 0, -1
				for _, w in ipairs(v.weights or {}) do
					if w.weight > best then best, bone = w.weight, w.bone end
				end
				if not hide[bone] then
					local bm = ent:GetBoneMatrix(bone)
					local bp = binds[bone] and binds[bone].matrix
					if bm and bp then
						local p = (bm * bp) * v.pos
						boxes[bone] = boxes[bone] or {}
						Grow(boxes[bone], p)
						counts[bone] = (counts[bone] or 0) + 1
					end
				end
			end
		end
	end

	-- the weapon is the biggest piece plus everything touching it; parts
	-- floating apart from it (spare mags, speedloaders) are hidden
	local main, most = nil, 0
	for bone, n in pairs(counts) do if n > most then main, most = bone, n end end
	local mins, maxs
	if main then
		local box = { Vector(boxes[main][1]), Vector(boxes[main][2]) }
		local inside = { [main] = true }
		local grew = true
		while grew do
			grew = false
			local margin = math.max(1, (box[2] - box[1]):Length() * 0.03)
			for bone, bx in pairs(boxes) do
				if not inside[bone] and Touch(box, bx, margin) then
					inside[bone] = true
					Grow(box, bx[1]) Grow(box, bx[2])
					grew = true
				end
			end
		end
		for bone in pairs(boxes) do
			if not inside[bone] then hide[bone] = true end
		end
		KeepParents(ent, hide)
		mins, maxs = box[1], box[2]
	end

	-- nothing usable (no mesh data, or a silly result): plain render bounds
	if not mins or (maxs - mins):Length() < 1 or (maxs - mins):Length() > 400 then
		mins, maxs = ent:GetRenderBounds()
		hide = {}
		if hideArms then
			for b = 0, ent:GetBoneCount() - 1 do
				if IsArmBone(ent:GetBoneName(b)) then hide[b] = true end
			end
			KeepParents(ent, hide)
		end
	end

	local list = {}
	for b in pairs(hide) do list[#list + 1] = b end
	return { center = (mins + maxs) * 0.5, size = math.max((maxs - mins):Length(), 6), hide = list, mins = mins, maxs = maxs }
end

local function ApplyFit(panel, ent, fit)
	for _, b in ipairs(fit.hide) do ent:ManipulateBoneScale(b, Vector(0, 0, 0)) end
	panel.center = fit.center
	panel.dist = math.max(fit.size, 8) * (panel.fitMul or 1.6)
	panel.previewFit = fit
end

-- Call after panel:SetModel(mdl). Poses the entity like the held weapon
-- (bodygroups, idle pose); the camera is fitted on the first draw.
function hg.SetupWeaponPreview(panel, mdl, bodygroups, hideArms, idle)
	local ent = panel.Entity
	if not IsValid(ent) then return end
	local own = isstring(bodygroups) and string.match(bodygroups, "^own:(.+)$")
	own = own and hg.WeaponPreviewDraw[own]
	if own then
		ent.hgFit, ent.hgOwnDraw = nil, own.draw
		panel.center = own.center or Vector()
		panel.dist = own.size * (panel.fitMul or 1.6)
		return
	end
	if isstring(bodygroups) and bodygroups ~= "" then ent:SetBodyGroups(bodygroups) end
	if hg.FixArmorSkin then hg.FixArmorSkin(ent, mdl) end
	if hideArms then
		local seq = ent:LookupSequence(idle or "idle")
		if not seq or seq < 0 then seq = ent:LookupSequence("idle") end
		if not seq or seq < 0 then seq = ent:LookupSequence("idle1") end
		if seq and seq >= 0 then ent:ResetSequence(seq) end
		ent:SetCycle(0)
		ent:SetPlaybackRate(0)
	end
	local key = mdl .. "|" .. tostring(bodygroups) .. "|" .. tostring(hideArms) .. "|" .. tostring(idle) .. "|" .. ent:GetModelScale()
	if fitCache[key] then
		ApplyFit(panel, ent, fitCache[key])
		ent.hgFit = nil
	else
		-- rough framing until the real fit is ready
		local mins, maxs = ent:GetRenderBounds()
		panel.center = (mins + maxs) * 0.5
		panel.dist = math.max((maxs - mins):Length(), 8) * (panel.fitMul or 1.6)
		ent.hgFit = { key = key, mdl = mdl, hideArms = hideArms, tries = 0 }
	end
end

-- Use as the panel's PreDrawModel. Skips drawing until the fit is done so the
-- model never flashes in the wrong place.
function hg.WeaponPreviewPreDraw(panel, ent)
	if IsValid(ent) and ent.hgOwnDraw then ent.hgOwnDraw(ent) return false end
	local job = IsValid(ent) and ent.hgFit
	if not job then return true end
	job.tries = job.tries + 1
	ent:SetupBones()
	if not ent:GetBoneMatrix(0) and job.tries < 10 then return false end
	local fit = ComputeFit(ent, job.mdl, job.hideArms)
	fitCache[job.key] = fit
	ApplyFit(panel, ent, fit)
	ent.hgFit = nil
	return false
end
net.Receive(NET_SYNC, function()
	local set = {}
	for _ = 1, net.ReadUInt(12) do set[net.ReadString()] = true end
	hg.Discoveries = set
	hg.DiscoveriesReady = true
	hook.Run("HG_DiscoveriesUpdated")
end)

net.Receive(NET_ADD, function()
	local class = net.ReadString()
	local fresh = not hg.Discoveries[class]
	hg.Discoveries[class] = true
	hg.DiscoveryJustLearned = hg.DiscoveryJustLearned or {}
	if fresh then hg.DiscoveryJustLearned[class] = RealTime() end
	hook.Run("HG_DiscoveriesUpdated", class)
end)

function hg.IsDiscovered(class)
	class = ClassOf(class)
	if not class then return true end
	if not hg.IsDiscoverable(class) then return true end
	return hg.Discoveries[class] == true
end

-- a stable string of gibberish the same length as the name, so an unknown
-- weapon keeps the same "shape" and doesn't flicker
local GLYPHS = { "#", "%", "&", "?", "/", "\\", "*", "+", "=", "~", "^", "<", ">", "|", "§", "¤", "Ø", "Ξ", "∆", "¥" }
local unknownCache = {}
function hg.DiscoveryUnknownName(class, animate)
	local real = hg.DiscoveryRealName(class)
	local len = math.Clamp(utf8.len(real) or #real, 4, 18)
	local seed = util.CRC(class)
	local step = animate and math.floor(RealTime() * 8) or 0
	local key = class .. ":" .. step
	if unknownCache[key] then return unknownCache[key] end
	local out = {}
	for i = 1, len do
		local n = (tonumber(seed) + i * 7919 + step * (i % 3 == 0 and 31 or 0)) % #GLYPHS
		out[i] = GLYPHS[n + 1]
	end
	local s = table.concat(out)
	if table.Count(unknownCache) > 400 then unknownCache = {} end
	unknownCache[key] = s
	return s
end

-- what to show for a weapon anywhere in the HUD
function hg.DiscoveryDisplayName(wep, animate)
	local class = ClassOf(wep)
	if not class then return "" end
	if hg.IsDiscovered(class) then
		if not isstring(wep) and IsValid(wep) and wep.GetPrintName then
			return language.GetPhrase(wep:GetPrintName())
		end
		return hg.DiscoveryRealName(class)
	end
	return hg.DiscoveryUnknownName(class, animate)
end

-- called by the inspect HUD when an inspect starts
function hg.ReportDiscovery(wep)
	if not IsValid(wep) then return end
	local class = wep:GetClass()
	if hg.IsDiscovered(class) then return end
	net.Start(NET_INSPECT)
		net.WriteString(class)
	net.SendToServer()
end

concommand.Add("hg_discoveries", function()
	if hg.OpenDiscoveriesMenu then hg.OpenDiscoveriesMenu() end
end)
