-- Who counts as an owner / co-owner, for "hide owners" in the admin menus.
-- By account, plus anyone whose ULX rank is owner or co-owner.
hg = hg or {}

local IDS = {
	["76561199122973900"] = true, -- owner
	["76561199289442396"] = true, -- co-owner (STEAM_0:0:664588334)
}
local RANKS = { owner = true, coowner = true }

local function RankIs(group)
	return RANKS[(string.gsub(string.lower(tostring(group or "")), "[^%a]", ""))] == true
end

function hg.IsOwnerAccount(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return false end
	return IDS[ply:SteamID64() or ""] == true or RankIs(ply:GetUserGroup())
end

if CLIENT then
	CreateClientConVar("frac_admin_hide_owners", "0", true, false, "Leave the owner and co-owner out of the admin menus and logs", 0, 1)
	return
end

-- every owner SteamID64 the server knows of, online or not
function hg.OwnerAccounts()
	local out = table.Copy(IDS)
	for _, p in player.Iterator() do
		if not p:IsBot() and hg.IsOwnerAccount(p) then out[p:SteamID64()] = true end
	end
	local users = ULib and ULib.ucl and ULib.ucl.users
	if istable(users) then
		for id, u in pairs(users) do
			if isstring(id) and string.find(id, "^STEAM_%d:%d:%d+$") and istable(u) and RankIs(u.group) then
				out[util.SteamIDTo64(id)] = true
			end
		end
	end
	return table.GetKeys(out)
end