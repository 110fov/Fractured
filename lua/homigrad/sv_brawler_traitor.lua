-- Brawler traitor skillset (traitor Loadout menu, 20 points, level 8).
-- A traitor whose ply.SubRole is "traitor_brawler" gets a little more of:
--   endurance (stamina, set in sh_homicide.lua ApplyTraitorLoadout)
--   throw strength on props and bodies (weapon_hands_sh.lua)
--   push force (weapon_hands_sh.lua)
--   kick force (sh_mightyfootengaged.lua)
--   blunt melee damage (below)
--   strength in a body slam (movement/sh_bodyslam.lua)
-- (admin) hg_brawler [name / me / all] [on / off]: gives anybody all of it without being a traitor. On its
-- own it switches yours on and off. It stays through death and new rounds until it is switched off
-- Tune the numbers here.

hg = hg or {}

hg.Brawler = {
	stamina = 260, -- other traitors 220, assassin 300
	throw = 1.25,
	push = 1.5,
	kick = 1.2,
	blunt = 1.15,
	slam = 1.22, -- every press in the struggle of a body slam, lifting or held (movement/sh_bodyslam.lua)
}

function hg.IsBrawler(ply)
	return IsValid(ply) and ply:IsPlayer() and (ply.SubRole == "traitor_brawler" or ply.hgBrawlerGiven == true)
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


---------------------------------------------------------------------------
-- handed out by an admin
---------------------------------------------------------------------------
-- (stamina.max is worked out anew from stamina.range all the time: sv_stamina.lua)
local function Endurance(ply)
	local st = ply.organism and ply.organism.stamina
	if not istable(st) or not st.range then return end
	if ply.hgBrawlerGiven then
		if st.range >= hg.Brawler.stamina then return end
		st.hgWas, st.range = st.range, hg.Brawler.stamina
		st[1] = math.max(st[1] or 0, st.range)
	elseif st.hgWas then
		st.range, st.hgWas = st.hgWas, nil
		st[1] = math.min(st[1] or 0, st.range)
	end
end

function hg.GiveBrawler(ply, on)
	ply.hgBrawlerGiven = on or nil
	ply:SetNWBool("hg_Brawler", hg.IsBrawler(ply))
	Endurance(ply)
end

-- a new life starts with a new body
timer.Create("hg_brawler_given", 1, 0, function()
	for _, ply in player.Iterator() do
		if ply.hgBrawlerGiven and ply:Alive() then Endurance(ply) end
	end
end)

concommand.Add("hg_brawler", function(admin, _, args)
	local console = not IsValid(admin)
	if not console and not admin:IsAdmin() then return end
	local function Say(text) if console then print(text) else admin:ChatPrint(text) end end

	local who, set = string.lower(args[1] or "me"), string.lower(args[2] or "")
	-- (1 and 0 are on and off, not somebody with that number in their name)
	local SWITCH = { ["1"] = "on", ["0"] = "off" }
	who, set = SWITCH[who] or who, SWITCH[set] or set
	if who == "on" or who == "off" then who, set = "me", who end
	local list = {}
	if who == "me" then
		if console then Say("hg_brawler <name / all> [on / off]") return end
		list[1] = admin
	else
		for _, ply in player.Iterator() do
			if who == "all" or string.find(string.lower(ply:Nick()), who, 1, true) then list[#list + 1] = ply end
		end
		-- (the whole name wins over a part of a longer one)
		for _, ply in ipairs(list) do if string.lower(ply:Nick()) == who then list = { ply } break end end
		if not list[1] then Say("Nobody here is called \"" .. args[1] .. "\".") return end
		if who ~= "all" and list[2] then Say("More than one player fits \"" .. args[1] .. "\". Type more of the name.") return end
	end
	for _, ply in ipairs(list) do
		local on = set == "on" or set ~= "off" and not ply.hgBrawlerGiven
		hg.GiveBrawler(ply, on)
		Say(ply:Nick() .. (on and " has the brawler powers now." or " does not have the brawler powers any more."))
	end
end)
