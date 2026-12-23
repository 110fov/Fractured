-- Brawler traitor skillset (traitor Loadout menu, 20 points, level 8).
-- A traitor whose ply.SubRole is "traitor_brawler" gets a little more of:
--   endurance (stamina, set in sh_homicide.lua ApplyTraitorLoadout)
--   throw strength on props and bodies (weapon_hands_sh.lua)
--   push force (weapon_hands_sh.lua)
--   kick force (sh_mightyfootengaged.lua)
--   blunt melee damage (below)
-- Tune the numbers here.

hg = hg or {}

hg.Brawler = {
	stamina = 260, -- other traitors 220, assassin 300
	throw = 1.25,
	push = 1.5,
	kick = 1.2,
	blunt = 1.15,
}

function hg.IsBrawler(ply)
	return IsValid(ply) and ply:IsPlayer() and ply.SubRole == "traitor_brawler"
end

-- multiplier for one of the keys above, 1 for everyone else
function hg.BrawlerMul(ply, key)
	if not hg.IsBrawler(ply) then return 1 end
	return hg.Brawler[key] or 1
end

local KICK_CUSTOM = 67 -- sh_mightyfootengaged.lua marks kicks with this (kick force is handled there)

hook.Add("EntityTakeDamage", "HG_BrawlerBlunt", function(target, dmg)
	if not dmg:IsDamageType(DMG_CLUB) or dmg:GetDamageCustom() == KICK_CUSTOM then return end
	local attacker = dmg:GetAttacker()
	if not hg.IsBrawler(attacker) then return end
	dmg:ScaleDamage(hg.Brawler.blunt)
end)
