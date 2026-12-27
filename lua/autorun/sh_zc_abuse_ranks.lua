-- ============================================================================
-- Who may do what in the F6 menu.
--   3  superadmin, owner, founder, developer: everything
--   2  admin:     moderation, healing, teleporting, rounds
--   1  operator:  mute, gag, kick, freeze, bring
-- Groups that inherit from one of these (ULX) count as well. The server asks the same
-- list for every single request, so hiding a button is not what stops anybody.
-- To let a rank do more, add the action to its list.
-- ============================================================================
AddCSLuaFile()
hg = hg or {}

local TOP = { superadmin = true, owner = true, founder = true, developer = true }

local OPERATOR = {
	self = { "noclip", "tpaim" },
	target = { "goto", "bring", "freeze", "mute", "gag", "kick", "extinguish" },
	round = { "decals" },
	menu = {},
}
-- (everything an operator can do, and this)
local ADMIN = {
	self = { "god", "invisible", "heal", "respawn", "reset" },
	target = { "heal", "fixbody", "wakeup", "unburn", "respawn", "slap", "ragdoll", "strip", "slay", "tpaim", "swap", "ban", "reset" },
	round = { "endround", "nextround", "playnow", "rerollqueue", "respawnall", "healall", "cleanup", "unfreezeall", "unmuteall", "announce" },
	menu = { "queue" },
}
-- done to somebody of the same rank or a higher one as well: it only helps them
local HELPS = { ["goto"] = true, heal = true, fixbody = true, wakeup = true, extinguish = true, unburn = true, respawn = true }

-- the longest ban an admin can give, in minutes (permanent ones are for superadmins)
hg.F6MaxBan = 10080

local CAN = { {}, {} }
for level, lists in ipairs({ { OPERATOR }, { OPERATOR, ADMIN } }) do
	for _, list in ipairs(lists) do
		for group, actions in pairs(list) do
			CAN[level][group] = CAN[level][group] or {}
			for _, action in ipairs(actions) do CAN[level][group][action] = true end
		end
	end
end

local function Inherits(group, from)
	if group == from then return true end
	if not CAMI or not CAMI.UsergroupInherits then return false end
	local ok, yes = pcall(CAMI.UsergroupInherits, group, from)
	return ok and yes == true
end

function hg.F6Level(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return 0 end
	local group = ply:GetUserGroup() or "user"
	if ply:IsSuperAdmin() or TOP[group] or Inherits(group, "superadmin") then return 3 end
	if ply:IsAdmin() or Inherits(group, "admin") then return 2 end
	if Inherits(group, "operator") then return 1 end
	return 0
end

-- group: self, target, round, or menu for the windows (stats, queue, test commands)
function hg.F6Can(ply, group, action)
	local level = hg.F6Level(ply)
	if level >= 3 then return true end
	local can = CAN[level]
	return can ~= nil and can[group] ~= nil and can[group][action] == true
end

-- is this somebody they may do it to?
function hg.F6CanTouch(ply, target, action)
	if ply == target or HELPS[action] then return true end
	local level = hg.F6Level(ply)
	if level >= 3 then return true end
	if hg.IsOwnerAccount and hg.IsOwnerAccount(target) then return false end
	return hg.F6Level(target) < level
end