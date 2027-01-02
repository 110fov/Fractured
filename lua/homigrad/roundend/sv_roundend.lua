-- Homicide round end: per-player round stats for the card screen
-- (cl_roundend.lua). Based on the MVP polaroid addon: kills come from
-- zb.HarmDone (whoever did the most harm to a victim), shots/hits per bullet,
-- favourite weapon by damage dealt (so melee counts too).
util.AddNetworkString("frac_roundend")
util.AddNetworkString("frac_roundend_log")

local R = {
	kills = {}, shots = {}, hits = {}, weaponDmg = {}, killedBy = {}, recorded = {},
	traitor = {}, gunner = {}, dealt = {}, taken = {}, karmaStart = {}, deaths = {}, log = {}, lastWep = {},
}

local function InHomicide()
	if not zb or not zb.ROUND_STATE then return false end
	local mode = CurrentRound and CurrentRound()
	local seen = {}
	for _ = 1, 8 do
		if not istable(mode) or seen[mode] then break end
		if mode.name == "hmcd" then return true end
		seen[mode] = true
		mode = mode.base and zb.modes[mode.base] or mode.BaseClass
	end
	return (zb.CROUND_MAIN or zb.CROUND) == "hmcd"
end

-- every mode gets the card screen now
local function InRound()
	return zb and zb.ROUND_STATE ~= nil
end

local function ModeTitle()
	local mode = CurrentRound and CurrentRound()
	local name = istable(mode) and (mode.PrintName or mode.name) or (zb.CROUND or "")
	if InHomicide() then name = "Homicide" end
	return tostring(name or "")
end

-- what was really played, for the big letters behind the screen: the kind of homicide too
local KINDS = { fragile = "Fragile", suicidelunatic = "Suicide Lunatic", wildwest = "Wild West", supermario = "Super Mario", deception = "Deception" }
local function FullTitle()
	local mode = CurrentRound and CurrentRound()
	if not istable(mode) then return ModeTitle() end
	local name = tostring(mode.PrintName or mode.name or "")
	if mode.name == "hmcd" then
		local kind = tostring(mode.Type or zb.CROUND or "")
		local own = zb.modes[kind]
		name = KINDS[kind] and "Homicide " .. KINDS[kind] or kind ~= "hmcd" and istable(own) and own.PrintName or "Homicide"
	end
	-- (notes to ourselves, like "WIP DONT PLAY", stay behind)
	return string.Trim((string.gsub(name, "%s*%b()", "")))
end

local function Reset()
	-- only the per-round tables; plain values (the nextRoleScan timestamp) are
	-- cleared, not turned into tables ("attempt to compare number with table"
	-- every tick, which also stopped the traitor/hero role scan)
	for k, v in pairs(R) do
		if istable(v) then R[k] = {} else R[k] = nil end
	end
end

-- reset when a round goes live; remember roles while it runs (EndRound clears
-- the flags before anything else can read them)
local lastState
hook.Add("Think", "FracRoundEnd_State", function()
	if not zb then return end
	local state = zb.ROUND_STATE
	if state ~= lastState then
		lastState = state
		if state == 1 then
			Reset()
			for _, ply in player.Iterator() do R.karmaStart[ply] = ply.Karma or 100 end
		end
	end
	if state ~= 1 then return end
	if (R.nextRoleScan or 0) > CurTime() then return end
	R.nextRoleScan = CurTime() + 1
	for _, ply in player.Iterator() do
		if ply.isTraitor then R.traitor[ply] = true end
		if ply.isGunner then R.gunner[ply] = true end
	end
end)

local function WeaponName(wep)
	if not IsValid(wep) or not wep.IsWeapon or not wep:IsWeapon() then return nil end
	local class = wep:GetClass()
	local name = wep.PrintName
	if isstring(name) and string.sub(name, 1, 1) == "#" then name = language and language.GetPhrase and language.GetPhrase(string.sub(name, 2)) or string.sub(name, 2) end
	-- weapons that never set a name inherit their base's ("Scripted Weapon",
	-- "tpik base", "... Base"): make one from the class instead
	local low = string.lower(isstring(name) and name or "")
	if low == "" or low == "scripted weapon" or string.find(low, "base", 1, true) or low == class then
		local c = string.lower(class)
		c = c:gsub("^weapon_", ""):gsub("^hg_", ""):gsub("^tpik_", ""):gsub("_tpik$", ""):gsub("_sh$", ""):gsub("_", " ")
		name = c ~= "" and string.gsub(c, "(%a)([%w']*)", function(a, b) return string.upper(a) .. b end) or class
	end
	return name, class
end

local function RecordKill(victim, fallback)
	if not IsValid(victim) or R.recorded[victim] or not InRound() then return end
	if zb.ROUND_STATE ~= 1 and zb.ROUND_STATE ~= 3 then return end
	R.deaths[victim] = true
	local harm = zb.HarmDone and zb.HarmDone[victim]
	local most, attacker = 0, nil
	for who, amt in pairs(harm or {}) do
		if IsValid(who) and who:IsPlayer() and amt > most then most, attacker = amt, who end
	end
	-- modes that don't go through the guilt system: whoever the engine says
	if not IsValid(attacker) and IsValid(fallback) and fallback:IsPlayer() then attacker = fallback end
	if not IsValid(attacker) then return end
	R.recorded[victim] = true
	R.killedBy[victim] = attacker
	if attacker ~= victim then R.kills[attacker] = (R.kills[attacker] or 0) + 1 end
end

local function ShownName(ply)
	local n = ply.GetPlayerName and ply:GetPlayerName() or ""
	return n ~= "" and n or ply:Nick()
end
-- the order people died in, for "How it went"
local lastLogged = setmetatable({}, { __mode = "k" })
local function LogDeath(ply)
	if not IsValid(ply) or not zb or zb.ROUND_STATE ~= 1 or #R.log >= 40 then return end
	if CurTime() - (lastLogged[ply] or -10) < 2 then return end
	lastLogged[ply] = CurTime()
	local e = { t = CurTime() - (zb.ROUND_START or CurTime()), who = ShownName(ply), by = "", wep = "" }
	R.log[#R.log + 1] = e
	-- who did it is only settled a moment later
	timer.Simple(0.25, function()
		if not IsValid(ply) then return end
		local killer = R.killedBy[ply]
		if killer == ply then e.own = true return end
		if not IsValid(killer) then return end
		e.by = ShownName(killer)
		local w = R.lastWep[ply]
		if w and w.by == killer then e.wep = w.name end
	end)
end

local function OnDeath(ply, inflictor, attacker)
	RecordKill(ply)
	timer.Simple(0.1, function() RecordKill(ply, attacker) end)
	LogDeath(ply)
end
hook.Add("PlayerDeath", "FracRoundEnd_Kill", OnDeath)
hook.Add("Player_Death", "FracRoundEnd_Kill", OnDeath)

-- per-weapon tally for the favourite weapon: damage dealt with it, and how
-- much it was used (shots fired / hits landed)
local function WeaponEntry(ply, wep)
	local name, class = WeaponName(wep)
	if not name then return end
	R.weaponDmg[ply] = R.weaponDmg[ply] or {}
	local t = R.weaponDmg[ply]
	t[class] = t[class] or { name = name, dmg = 0, use = 0 }
	return t[class]
end

local function WeaponOf(attacker, dmg)
	local wep = dmg and dmg:GetInflictor()
	if IsValid(wep) and wep.IsWeapon and wep:IsWeapon() then return wep end
	-- thrown / projectile kills: whatever the owner holds is the best guess
	return attacker.GetActiveWeapon and attacker:GetActiveWeapon() or nil
end

hook.Add("EntityFireBullets", "FracRoundEnd_Shots", function(ent, data)
	if not zb or zb.ROUND_STATE ~= 1 then return end
	local attacker = data and data.Attacker
	if not IsValid(attacker) and IsValid(ent) and ent.GetOwner then attacker = ent:GetOwner() end
	if not IsValid(attacker) or not attacker:IsPlayer() then return end
	R.shots[attacker] = (R.shots[attacker] or 0) + math.max(1, (data and data.Num) or 1)
	local wep = (IsValid(ent) and ent.IsWeapon and ent:IsWeapon()) and ent or attacker:GetActiveWeapon()
	local e = WeaponEntry(attacker, wep)
	if e then e.use = e.use + 1 end
end)

local function TracePlayer(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	if IsValid(ent.ply) and ent.ply:IsPlayer() then return ent.ply end
	if hg and hg.RagdollOwner then
		local owner = hg.RagdollOwner(ent)
		if IsValid(owner) and owner:IsPlayer() then return owner end
	end
end

hook.Add("PostEntityFireBullets", "FracRoundEnd_Hits", function(ent, bullet)
	if not zb or zb.ROUND_STATE ~= 1 then return end
	local attacker = bullet and bullet.Attacker
	if not IsValid(attacker) and IsValid(ent) and ent.GetOwner then attacker = ent:GetOwner() end
	if not IsValid(attacker) or not attacker:IsPlayer() then return end
	local victim = TracePlayer(bullet.Trace and bullet.Trace.Entity)
	if not IsValid(victim) or victim == attacker or not victim:Alive() then return end
	R.hits[attacker] = (R.hits[attacker] or 0) + 1
end)

hook.Add("EntityTakeDamage", "FracRoundEnd_WeaponDamage", function(target, dmg)
	if not zb or zb.ROUND_STATE ~= 1 then return end
	local victim = TracePlayer(target)
	if not IsValid(victim) then return end
	local attacker = dmg:GetAttacker()
	if not IsValid(attacker) or not attacker:IsPlayer() or attacker == victim then return end
	-- engine damage is zeroed by homigrad, so this only counts the hit as use;
	-- the real damage is added from HomigradDamage below
	local e = WeaponEntry(attacker, WeaponOf(attacker, dmg))
	if e then e.use = e.use + 1 end
end)

-- damage dealt / received: homigrad zeroes the engine damage and runs its own
-- organism damage, so count it from HomigradDamage (harm is damage / 100)
hook.Add("HomigradDamage", "FracRoundEnd_Damage", function(ent, dmg, hitgroup, ent2, harm)
	if not zb or zb.ROUND_STATE ~= 1 or not dmg then return end
	local victim = TracePlayer(ent)
	if not IsValid(victim) then return end
	local amount = (isnumber(harm) and harm > 0) and harm * 100 or math.max(dmg:GetDamage(), 0)
	if amount <= 0 then return end
	R.taken[victim] = (R.taken[victim] or 0) + amount
	local attacker = TracePlayer(dmg:GetAttacker())
	if not IsValid(attacker) or attacker == victim then return end
	R.dealt[attacker] = (R.dealt[attacker] or 0) + amount
	local e = WeaponEntry(attacker, WeaponOf(attacker, dmg))
	if e then
		e.dmg = e.dmg + amount
		R.lastWep[victim] = { by = attacker, name = e.name }
	end
end)

local function Favourite(ply)
	-- the weapon that did the most damage this round; if nothing landed, the
	-- one used the most
	local best, bestDmg, bestUse = nil, 0, 0
	for class, w in pairs(R.weaponDmg[ply] or {}) do
		if w.dmg > bestDmg or (bestDmg == 0 and w.dmg == 0 and (w.use or 0) > bestUse) then
			best, bestDmg, bestUse = { class = class, name = w.name }, w.dmg, w.use or 0
		end
	end
	return best
end

local function SendStats()
	local list = {}
	for _, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR then continue end
		local fav = Favourite(ply)
		local killer = R.killedBy[ply]
		local org = ply.organism
		list[#list + 1] = {
			ply = ply,
			kills = R.kills[ply] or 0,
			shots = R.shots[ply] or 0,
			hits = R.hits[ply] or 0,
			favName = fav and fav.name or "",
			favClass = fav and fav.class or "",
			alive = ply:Alive() and not (org and org.otrub),
			killedBy = IsValid(killer) and killer ~= ply and ((killer.GetPlayerName and killer:GetPlayerName() ~= "" and killer:GetPlayerName()) or killer:Nick()) or "",
			suicide = killer == ply,
			traitor = R.traitor[ply] == true,
			gunner = R.gunner[ply] == true,
			dealt = math.Round(R.dealt[ply] or 0),
			taken = math.Round(R.taken[ply] or 0),
			karma = (ply.Karma or 100) - (R.karmaStart[ply] or ply.Karma or 100),
		}
	end

	-- MVP: most kills, ties to the better shot; nobody with no kills
	local mvp, mk, ma = nil, 0, -1
	for i, s in ipairs(list) do
		local acc = s.shots > 0 and s.hits / s.shots or 0
		if s.kills > 0 and (s.kills > mk or (s.kills == mk and acc > ma)) then mvp, mk, ma = i, s.kills, acc end
	end

	local casualties = 0
	for victim in pairs(R.deaths) do casualties = casualties + 1 end

	net.Start("frac_roundend")
		net.WriteString(ModeTitle())
		net.WriteBool(InHomicide())
		net.WriteFloat(zb.END_TIME or (CurTime() + 20))
		net.WriteFloat(R.duration or 0)
		net.WriteUInt(math.min(casualties, 255), 8)
		net.WriteUInt(mvp or 0, 8)
		net.WriteUInt(#list, 8)
		for _, s in ipairs(list) do
			net.WriteEntity(s.ply)
			net.WriteUInt(math.min(s.kills, 255), 8)
			net.WriteUInt(math.min(s.shots, 65535), 16)
			net.WriteUInt(math.min(s.hits, 65535), 16)
			net.WriteString(s.favName)
			net.WriteString(s.favClass)
			net.WriteBool(s.alive)
			net.WriteString(s.killedBy)
			net.WriteBool(s.suicide)
			net.WriteBool(s.traitor)
			net.WriteBool(s.gunner)
			net.WriteUInt(math.Clamp(s.dealt, 0, 65535), 16)
			net.WriteUInt(math.Clamp(s.taken, 0, 65535), 16)
			net.WriteFloat(s.karma)
		end
		net.WriteString(FullTitle())
	net.Broadcast()

	net.Start("frac_roundend_log")
		net.WriteUInt(#R.log, 6)
		for _, e in ipairs(R.log) do
			net.WriteUInt(math.Clamp(math.floor(e.t), 0, 65535), 16)
			net.WriteString(e.who)
			net.WriteString(e.by)
			net.WriteString(e.wep)
			net.WriteBool(e.own == true)
		end
	net.Broadcast()
end

hook.Add("ZB_EndRound", "FracRoundEnd_Send", function()
	if not InRound() then return end
	R.duration = CurTime() - (zb.ROUND_START or CurTime())
	-- let the last kill's delayed harm attribution land first
	timer.Simple(0.4, SendStats)
end)
