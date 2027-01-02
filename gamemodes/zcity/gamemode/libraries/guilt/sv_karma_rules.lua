-- What a blow costs, on top of sv_guilt.lua:
--   half of the karma somebody loses for hurting you is yours
--   somebody hurt you badly first: hitting back within two minutes is free, after that it
--     costs half. Whoever started it gets nothing out of being hit back
--   somebody who goes for another person can be stopped by anybody around for a while
--   a traitor and their assistant: 30 for killing the other one, some words about it, and the
--     round end tells everybody
--   a police officer who kills a bystander: 35. Somebody armed or attacking is not a bystander

local BAD = 0.15        -- of what it takes to kill somebody: from here on it is "badly"
local ANSWER = 120      -- seconds in which hitting back is free
local HELP = 30         -- seconds in which somebody who attacks can be stopped by anybody
local MATE, COP = 30, 35

util.AddNetworkString("frac_fumble") -- s->c: you, how it went, who (name), whom (name); at the end: all of them

local hurt = {}   -- [by][whom] = { big = when it was bad, answer = it was hitting back }
local back = {}   -- [victim][attacker] = what the victim got for it
local fumbles = {}

local function Family()
	local r = CurrentRound and CurrentRound()
	return istable(r) and (r.name == "hmcd" or zb.IsHomicideFamily and zb.IsHomicideFamily(r.name, r.base)) and r or nil
end
local function Mates(a, b)
	local r = a ~= b and a.isTraitor and b.isTraitor and Family()
	if not r then return false end
	local base = r.TraitorsApart and r or zb.modes.hmcd
	if base and base.TraitorsApart and base.TraitorsApart() then return false end
	-- (there everybody is one, and nobody knows)
	return r.Type ~= "confusion" and r.name ~= "confusion" and r.Type ~= "deception"
end
local function Armed(ply)
	local w = ply:GetActiveWeapon()
	return IsValid(w) and (ishgweapon and ishgweapon(w) or w.ismelee2) and true or false
end
local function Pair(a, b) hurt[a] = hurt[a] or {} hurt[a][b] = hurt[a][b] or {} return hurt[a][b] end

-- called for every hit. 0 it is free, 0.5 half, 1 all of it
function zb.KarmaRule(by, whom, total, now)
	whom = IsValid(whom) and (hg.RagdollOwner(whom) or whom) or whom
	if by == whom or not IsValid(whom) or not whom:IsPlayer() then return 1 end
	local t = CurTime()
	local mine, theirs = Pair(by, whom), hurt[whom] and hurt[whom][by]
	local k = 1
	local started = theirs and theirs.big and not theirs.answer
	if started and not mine.start then
		k = t - theirs.big <= ANSWER and 0 or 0.5
		if k == 0 and not mine.big then mine.answer = true end
	elseif not started and whom.hgAssault and t - whom.hgAssault <= HELP and whom.hgAssaulted ~= by then
		-- in the middle of going for somebody else
		k = 0
		if not mine.big then mine.answer = true end
	end
	if k > 0 and not started then mine.start = true end
	if total >= BAD and (now > 0 or not mine.big) then
		if not mine.big or k > 0 then mine.big = t end
		if k > 0 and not (Family() and whom.isTraitor) then by.hgAssault, by.hgAssaulted = t, whom end
	end
	-- what the officer saw at the last shot, for when it was the last one
	if zb.IsForce(by) then
		mine.harmless = not whom.isTraitor and not zb.IsForce(whom) and not Armed(whom) and not (whom.hgAssault and t - whom.hgAssault <= HELP) and k > 0
		if not mine.harmless and not zb.IsForce(whom) then return 0 end
	end
	return k
end

-- was `by` in the right about `whom`? (they started it, they were going for somebody else, or
-- an officer and somebody who was not harmless.) The XP asks this: sv_xp_stats.lua
function zb.KarmaFair(by, whom)
	local mine, theirs = hurt[by] and hurt[by][whom], hurt[whom] and hurt[whom][by]
	if theirs and theirs.big and not theirs.answer then return true end
	if not mine then return false end
	return mine.answer == true or mine.harmless == false
end
zb.KarmaMates = Mates

function zb.KarmaBack(victim, by, lost)
	if not IsValid(victim) or not victim:IsPlayer() or not lost or lost <= 0 then return end
	local got = math.min(lost * 0.5, zb.MaxKarma - (victim.Karma or 100))
	if got <= 0 then return end
	victim.Karma = (victim.Karma or 100) + got
	victim:SetNetVar("Karma", victim.Karma)
	back[victim] = back[victim] or {}
	back[victim][by] = (back[victim][by] or 0) + got
end
-- forgiven: then it was never owed (two friends could make karma out of nothing with it)
function zb.KarmaForgiven(victim, by)
	local got = back[victim] and back[victim][by]
	if not got then return end
	back[victim][by] = nil
	victim.Karma = math.Clamp((victim.Karma or 100) - got, 1, zb.MaxKarma)
	victim:SetNetVar("Karma", victim.Karma)
end

function zb.KarmaRulesReset()
	hurt, back, fumbles = {}, {}, {}
	for _, p in player.Iterator() do p.hgAssault, p.hgAssaulted = nil, nil end
end

-- the whole price of it, whatever the blows before it cost already
local function Price(by, victim, cost)
	local done = zb.HarmDoneKarma[victim] and zb.HarmDoneKarma[victim][by] or 0
	local more = cost - done
	if math.abs(more) < 0.1 then return end
	by.Karma = math.Clamp((by.Karma or 100) - more, 1, zb.MaxKarma)
	by:SetNetVar("Karma", by.Karma)
	zb.HarmDoneKarma[victim] = zb.HarmDoneKarma[victim] or {}
	zb.HarmDoneKarma[victim][by] = cost
	if more > 0 then zb.KarmaBack(victim, by, more) end
end
local function KillerOf(victim, attacker)
	if IsValid(attacker) and attacker:IsPlayer() and attacker ~= victim then return attacker end
	-- bled out, burnt, fell: whoever did the most
	local best, most
	for p, h in pairs(zb.HarmDone[victim] or {}) do
		if IsValid(p) and p:IsPlayer() and p ~= victim and h >= zb.MaximumHarm * 0.35 and (not most or h > most) then best, most = p, h end
	end
	return best
end
local function NameOf(p) local n = p.GetPlayerName and p:GetPlayerName() or "" return n ~= "" and n or p:Nick() end

hook.Add("PlayerDeath", "zb_karma_rules", function(victim, _, attacker)
	if zb.ROUND_STATE ~= 1 or victim.hgFumbled == CurTime() then return end
	local r = CurrentRound and CurrentRound()
	if not r or r.GuiltDisabled then return end
	local by = KillerOf(victim, attacker)
	if not IsValid(by) then return end
	if Mates(by, victim) then
		victim.hgFumbled = CurTime()
		Price(by, victim, MATE)
		local f = { by = NameOf(by), whom = NameOf(victim), boss = by.MainTraitor == true, she = ThatPlyIsFemale and ThatPlyIsFemale(victim) or false }
		fumbles[#fumbles + 1] = f
		net.Start("frac_fumble")
		net.WriteUInt(1, 6)
		net.WriteBool(true)
		net.WriteString(f.by) net.WriteString(f.whom) net.WriteBool(f.boss) net.WriteBool(f.she)
		net.Send({ by, victim })
	elseif zb.IsForce(by) and Family() and hurt[by] and hurt[by][victim] and hurt[by][victim].harmless then
		Price(by, victim, COP)
		if by.Notify then by:Notify("That was a bystander.", 8, "zb_cop", 0.6) end
	end
end)

hook.Add("ZB_EndRound", "zb_karma_fumbles", function()
	if #fumbles == 0 then return end
	net.Start("frac_fumble")
	net.WriteUInt(math.min(#fumbles, 8), 6)
	for i = 1, math.min(#fumbles, 8) do
		local f = fumbles[i]
		net.WriteBool(false)
		net.WriteString(f.by) net.WriteString(f.whom) net.WriteBool(f.boss) net.WriteBool(f.she)
	end
	net.Broadcast()
	fumbles = {}
end)