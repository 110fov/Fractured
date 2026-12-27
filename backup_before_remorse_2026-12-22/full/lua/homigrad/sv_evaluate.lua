-- Evaluate (traitor radial option, homicide rounds). Unlocks once the round
-- has run 5 minutes; 30s cooldown. Tells the traitor how many people they've
-- killed this round, where the closest living player (not a traitor) is and
-- how long until the police come. The player looks over their palms and the
-- readout comes up out of them (cl_evaluate.lua).
--
-- Console: hg_evaluate (same as the radial option)
--          hg_evaluate_test (admin / singleplayer: ignores role, time and cooldown)

util.AddNetworkString("hg_evaluate")
util.AddNetworkString("hg_evaluate_result")
util.AddNetworkString("hg_evaluate_reset")
util.AddNetworkString("hg_evaluate_stop")

local cvVisible = CreateConVar("hg_evaluate_visible", "1", FCVAR_ARCHIVE,
	"Other players see a traitor looking over their palms while they evaluate", 0, 1)

local ANIM_LEN = 8.2 -- LOOK_IN + HOLD in cl_evaluate.lua
local UNLOCK_AFTER = 300
local COOLDOWN = 30
local CREDIT_WINDOW = 60 -- a death within this long of their last hit is credited to that attacker

hg = hg or {}
hg.Evaluate = hg.Evaluate or {}
local EV = hg.Evaluate
EV.UNLOCK_AFTER, EV.COOLDOWN = UNLOCK_AFTER, COOLDOWN

local function HomicideRound()
	local r = CurrentRound and CurrentRound()
	if not istable(r) then return false end
	return zb and zb.IsHomicideFamily and zb.IsHomicideFamily(r.name, r.base) or false
end

---------------------------------------------------------------------------
-- kill tracking (per round)
---------------------------------------------------------------------------
local function NoteHit(victim, attacker)
	if not IsValid(victim) or not victim:IsPlayer() then return end
	if not IsValid(attacker) or not attacker:IsPlayer() or attacker == victim then return end
	victim.hgEvalLastBy = attacker
	victim.hgEvalLastAt = CurTime()
end

hook.Add("EntityTakeDamage", "hg_evaluate_hits", function(ent, dmg)
	local victim = ent
	if ent:IsRagdoll() and hg.RagdollOwner then victim = hg.RagdollOwner(ent) end
	NoteHit(victim, dmg:GetAttacker())
end)
hook.Add("HomigradDamage", "hg_evaluate_hits", function(ply, dmgInfo)
	if dmgInfo then NoteHit(ply, dmgInfo:GetAttacker()) end
end)

hook.Add("PlayerDeath", "hg_evaluate_kills", function(victim, _, attacker)
	local killer = (IsValid(attacker) and attacker:IsPlayer() and attacker ~= victim) and attacker or nil
	if not killer and IsValid(victim.hgEvalLastBy) and CurTime() - (victim.hgEvalLastAt or 0) < CREDIT_WINDOW then
		killer = victim.hgEvalLastBy
	end
	victim.hgEvalLastBy = nil
	if not IsValid(killer) or not killer.isTraitor or victim.isTraitor then return end
	killer.hgEvalKills = (killer.hgEvalKills or 0) + 1
	-- the last three, latest first
	local list = killer.hgEvalVictims or {}
	killer.hgEvalVictims = list
	local name = victim.GetPlayerName and victim:GetPlayerName()
	if not isstring(name) or name == "" then name = victim:GetNWString("PlayerName", "") end
	if name == "" then name = victim:Nick() end
	table.insert(list, 1, name)
	list[4] = nil
end)

local function ResetRound()
	for _, p in player.Iterator() do
		p.hgEvalKills = 0
		p.hgEvalVictims = nil
		p.hgEvalNext = 0
		p.hgEvalLastBy = nil
		p:SetNWFloat("hgEvalEnd", 0)
	end
	net.Start("hg_evaluate_reset")
	net.Broadcast()
end
hook.Add("ZB_StartRound", "hg_evaluate_reset", ResetRound)
hook.Add("ZB_EndRound", "hg_evaluate_reset", ResetRound)

---------------------------------------------------------------------------
-- the request
---------------------------------------------------------------------------
-- police: 0 = not coming this round, 1 = on the way (policeAt: when), 2 = already here
local POLICE_NONE, POLICE_COMING, POLICE_HERE = 0, 1, 2

-- everyone else still alive (not traitors): how many, out cold, carrying a gun
local function Others(ply)
	local n, down, armed = 0, 0, 0
	for _, p in player.Iterator() do
		if p ~= ply and p:Alive() and not p.isTraitor and p:Team() ~= TEAM_SPECTATOR then
			n = n + 1
			if p.organism and p.organism.otrub then down = down + 1 end
			for _, w in ipairs(p:GetWeapons()) do
				if w.ishgweapon then armed = armed + 1 break end
			end
		end
	end
	return n, down, armed
end

local function Reply(ply, ok, reason, nextAt, kills, target, police, policeAt)
	net.Start("hg_evaluate_result")
		net.WriteBool(ok)
		net.WriteString(reason or "")
		net.WriteFloat(nextAt or 0)
		if ok then
			net.WriteUInt(math.Clamp(kills or 0, 0, 255), 8)
			net.WriteBool(target ~= nil)
			if target then net.WriteVector(target) end
			net.WriteUInt(police or POLICE_NONE, 2)
			net.WriteFloat(policeAt or 0)
			local others, down, armed = Others(ply)
			net.WriteUInt(others, 8)
			net.WriteUInt(down, 8)
			net.WriteUInt(armed, 8)
			local list = ply.hgEvalVictims or {}
			net.WriteUInt(math.min(#list, 3), 2)
			for i = 1, math.min(#list, 3) do net.WriteString(list[i]) end
		end
	net.Send(ply)
end

local function Closest(ply)
	local best, bestD
	local from = ply:GetPos()
	for _, p in player.Iterator() do
		if p ~= ply and p:Alive() and not p.isTraitor and p:Team() ~= TEAM_SPECTATOR then
			local body = hg.GetCurrentCharacter and hg.GetCurrentCharacter(p) or p
			local pos = IsValid(body) and body:GetPos() or p:GetPos()
			local d = from:DistToSqr(pos)
			if not bestD or d < bestD then best, bestD = pos, d end
		end
	end
	return best
end

-- the same conditions the round itself uses (homicide/sv_homicide.lua, RoundThink)
local function Police()
	local r = CurrentRound and CurrentRound()
	if not istable(r) or not r.PoliceAllowed then return POLICE_NONE end
	if r.PoliceSpawned then return POLICE_HERE end
	local typ = istable(r.Types) and r.Types[r.Type]
	local at = istable(r.saved) and tonumber(r.saved.PoliceTime)
	if not typ or not typ.PoliceAllowed or not at or at - CurTime() > 3600 then return POLICE_NONE end
	return POLICE_COMING, at
end

function EV.Run(ply, force)
	if not IsValid(ply) then return end
	local now = CurTime()
	if not force then
		if (ply.hgEvalAsk or 0) > now then return end -- net spam guard
		ply.hgEvalAsk = now + 0.5
		if not ply:Alive() or not ply.isTraitor or not HomicideRound() then
			return Reply(ply, false, "You have nothing to evaluate.")
		end
		if ply.organism and ply.organism.otrub then return end
		local since = now - (zb and zb.ROUND_START or now)
		if since < UNLOCK_AFTER then
			return Reply(ply, false, "Too early. " .. math.ceil(UNLOCK_AFTER - since) .. "s.")
		end
		if (ply.hgEvalNext or 0) > now then
			return Reply(ply, false, "Again in " .. math.ceil(ply.hgEvalNext - now) .. "s.", ply.hgEvalNext)
		end
	end
	ply.hgEvalNext = now + COOLDOWN
	-- the arm pose other players see
	if cvVisible:GetBool() then
		ply:SetNWFloat("hgEvalStart", now)
		ply:SetNWFloat("hgEvalEnd", now + ANIM_LEN)
	end
	Reply(ply, true, nil, ply.hgEvalNext, ply.hgEvalKills or 0, Closest(ply), Police())
end

net.Receive("hg_evaluate", function(_, ply) EV.Run(ply, false) end)
-- put the hands down early (attacked, jumped)
net.Receive("hg_evaluate_stop", function(_, ply)
	local now = CurTime()
	if ply:GetNWFloat("hgEvalEnd", 0) > now then ply:SetNWFloat("hgEvalEnd", now) end
end)
-- (hg_evaluate itself is a client command: cl_evaluate.lua sends the request)
concommand.Add("hg_evaluate_test", function(ply)
	if not IsValid(ply) or (not game.SinglePlayer() and not ply:IsAdmin()) then return end
	EV.Run(ply, true)
end)
