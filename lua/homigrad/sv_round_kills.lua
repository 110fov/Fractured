-- Who killed whom in Brawl and Gun Game, and what that makes them to each other.
-- The modes call it; hud/cl_round_kills.lua shows it.

hg = hg or {}
hg.RoundKills = hg.RoundKills or {}
local R = hg.RoundKills

util.AddNetworkString("hg_round_kill")

R.total = R.total or {} -- [a][b]: how often a killed b this round
R.row = R.row or {}     -- [a][b]: the same since b last killed a
R.streak = R.streak or {} -- kills since their own last death
R.last = R.last or {}

local function Get(t, a, b) return t[a] and t[a][b] or 0 end
local function Set(t, a, b, v)
	t[a] = t[a] or {}
	t[a][b] = v
end

function R.Reset()
	R.total, R.row, R.streak, R.last = {}, {}, {}, {}
	for _, ply in player.Iterator() do
		ply:SetNWInt("hgRoundStage", 0)
		ply:SetNWInt("hgRoundKills", 0)
	end
end

-- how far somebody is, for the list everybody sees
function R.Show(ply, stage, kills)
	if ply:GetNWInt("hgRoundStage") ~= stage then ply:SetNWInt("hgRoundStage", stage) end
	if ply:GetNWInt("hgRoundKills") ~= kills then ply:SetNWInt("hgRoundKills", kills) end
end

-- a kill puts the killer back together: the bleeding stops, a good part of the blood and
-- nearly all of the breath come back, the pain goes. Broken bones stay broken
local ARTERIES = { "larmartery", "rarmartery", "llegartery", "rlegartery" }
function R.Siphon(ply)
	local org = IsValid(ply) and ply:Alive() and ply.organism
	if not org or not org.blood or org.otrub or ply.ZC_Neck then return end
	org.blood = math.min(org.blood + 1300, math.max(org.blood, 5000))
	org.bleed, org.internalBleed = 0, 0
	org.wounds, org.arterialwounds = {}, {}
	for _, k in ipairs(ARTERIES) do if isnumber(org[k]) then org[k] = 0 end end
	ply:SetNetVar("wounds", org.wounds)
	ply:SetNetVar("arterialwounds", org.arterialwounds)
	org.avgpain, org.pain = (org.avgpain or 0) * 0.25, (org.pain or 0) * 0.25
	org.painadd, org.hurtadd = 0, 0
	org.hurt, org.shock = (org.hurt or 0) * 0.4, (org.shock or 0) * 0.3
	org.immobilization, org.disorientation = 0, (org.disorientation or 0) * 0.3
	if istable(org.stamina) then org.stamina[1] = math.max(org.stamina[1], (org.stamina.max or org.stamina.range or 180) * 0.9) end
	if istable(org.o2) and org.o2.range then org.o2[1] = math.max(org.o2[1], org.o2.range * 0.85) end
	ply:SetHealth(math.min(ply:Health() + 40, math.max(ply:GetMaxHealth(), ply:Health())))
	if hg.send_organism then hg.send_organism(org, ply) end
end

function R.Kill(killer, victim, class, bullet, headshot)	if not IsValid(victim) then return end
	if not IsValid(killer) or killer == victim then killer = nil end
	local revenge = false
	if killer then
		revenge = Get(R.row, victim, killer) >= 3
		Set(R.total, killer, victim, Get(R.total, killer, victim) + 1)
		Set(R.row, killer, victim, Get(R.row, killer, victim) + 1)
		Set(R.row, victim, killer, 0)
		R.streak[killer] = (R.streak[killer] or 0) + 1
		local l = R.last[killer]
		R.last[killer] = { at = CurTime(), n = l and CurTime() - l.at < 7 and l.n + 1 or 1 }
		R.Siphon(killer)
	end
	R.streak[victim] = 0
	net.Start("hg_round_kill")
		net.WriteEntity(killer or NULL)
		net.WriteEntity(victim)
		net.WriteString(killer and killer:Nick() or "")
		net.WriteString(victim:Nick())
		net.WriteString(class or "")
		net.WriteBool(bullet == true)
		net.WriteBool(headshot == true)
		net.WriteBool(revenge)
		net.WriteUInt(math.min(killer and Get(R.total, killer, victim) or 0, 255), 8)
		net.WriteUInt(math.min(killer and Get(R.total, victim, killer) or 0, 255), 8)
		net.WriteUInt(math.min(killer and Get(R.row, killer, victim) or 0, 255), 8)
		net.WriteUInt(math.min(killer and R.streak[killer] or 0, 255), 8)
		net.WriteUInt(math.min(killer and R.last[killer].n or 0, 15), 4)
	net.Broadcast()
end

hook.Add("PlayerDisconnected", "hg_round_kills", function(ply)
	for _, t in ipairs({ R.total, R.row }) do
		t[ply] = nil
		for _, with in pairs(t) do with[ply] = nil end
	end
	R.streak[ply], R.last[ply] = nil, nil
end)

-- looks at it alone: round_kill_test [1 a kill | 2 a headshot | 3 you die | 4 nobody's kill]
concommand.Add("round_kill_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsSuperAdmin() then return end
	if not IsValid(ply) then return end
	local other
	for _, p in player.Iterator() do if p ~= ply then other = p break end end
	other = other or ply
	local how = tonumber(args[1]) or 1
	local wep = args[2] or "weapon_hg_crowbar"
	if how == 3 then R.Kill(other, ply, wep)
	elseif how == 4 then R.Kill(nil, other, "")
	else R.Kill(ply, other, wep, how == 2, how == 2) end
end)