-- Reserved slots: one place on the server is kept free for each account below.
--
-- A full server turns everybody away before Lua is asked, so the place has to stay empty: the
-- last free one is refused to others for as long as its owner is not on the server. Once they
-- are in, every place can be used.
-- Only on dedicated servers. Bans and the server password work as always.
if not SERVER then return end

local RESERVED = {
	["76561199289442396"] = true, -- Grandpapi, co-owner (STEAM_0:0:664588334)
}

local function Kept()
	local n = 0
	for sid in pairs(RESERVED) do
		if not IsValid(player.GetBySteamID64(sid)) then n = n + 1 end
	end
	return n
end

hook.Add("CheckPassword", "frac_reserved_slot", function(sid)
	if not game.IsDedicated() or RESERVED[sid] then return end
	-- (those still loading in have a place already)
	local taken = player.GetCount() + (player.GetCountConnecting and player.GetCountConnecting() or 0)
	if taken >= game.MaxPlayers() - Kept() then
		return false, "The server is full. The last slot is reserved."
	end
end)
