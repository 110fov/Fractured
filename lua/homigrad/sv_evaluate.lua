-- Evaluate (traitor radial option, homicide rounds). Unlocks once the round
-- has run 5 minutes; 30s cooldown. Tells the traitor how many people they've
-- killed this round and where the closest living bystander / hero is.
-- The client looks down at its hands and the readout comes up out of them
-- (cl_evaluate.lua).
--
-- Console: hg_evaluate (same as the radial option)
--          hg_evaluate_test (admin / singleplayer: ignores role, time and cooldown)

util.AddNetworkString("hg_evaluate")
util.AddNetworkString("hg_evaluate_result")
util.AddNetworkString("hg_evaluate_reset")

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
end)

local function ResetRound()
	for _, p in player.Iterator() do
		p.hgEvalKills = 0
		p.hgEvalNext = 0
		p.hgEvalLastBy = nil
	end
	net.Start("hg_evaluate_reset")
	net.Broadcast()
end
hook.Add("ZB_StartRound", "hg_evaluate_reset", ResetRound)
hook.Add("ZB_EndRound", "hg_evaluate_reset", ResetRound)

---------------------------------------------------------------------------
-- the request
---------------------------------------------------------------------------
local function Reply(ply, ok, reason, kills, target, label, nextAt)
	net.Start("hg_evaluate_result")
		net.WriteBool(ok)
		net.WriteString(reason or "")
		net.WriteUInt(math.Clamp(kills or 0, 0, 255), 8)
		net.WriteBool(target ~= nil)
		if target then net.WriteVector(target) end
		net.WriteString(label or "")
		net.WriteFloat(nextAt or 0)
	net.Send(ply)
end

local function Closest(ply)
	local best, bestD, label
	local from = ply:GetPos()
	for _, p in player.Iterator() do
		if p ~= ply and p:Alive() and not p.isTraitor and p:Team() ~= TEAM_SPECTATOR then
			local body = hg.GetCurrentCharacter and hg.GetCurrentCharacter(p) or p
			local pos = IsValid(body) and body:GetPos() or p:GetPos()
			local d = from:DistToSqr(pos)
			if not bestD or d < bestD then
				best, bestD = pos, d
				label = (p.isGunner or p.isPolice) and "HERO" or "BYSTANDER"
			end
		end
	end
	return best, label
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
			return Reply(ply, false, "Again in " .. math.ceil(ply.hgEvalNext - now) .. "s.", nil, nil, nil, ply.hgEvalNext)
		end
	end
	ply.hgEvalNext = now + COOLDOWN
	local pos, label = Closest(ply)
	Reply(ply, true, nil, ply.hgEvalKills or 0, pos, label, ply.hgEvalNext)
end

net.Receive("hg_evaluate", function(_, ply) EV.Run(ply, false) end)
-- (hg_evaluate itself is a client command: cl_evaluate.lua sends the request)
concommand.Add("hg_evaluate_test", function(ply)
	if not IsValid(ply) or (not game.SinglePlayer() and not ply:IsAdmin()) then return end
	EV.Run(ply, true)
end)
