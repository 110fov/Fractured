-- Player hurt animations (port of "PlayerHurtAnimation" by XN, made for ZCity).
--
-- Plays a real flinch sequence (flinch_head_01, flinch_shoulder_l ...) on a
-- standing player that gets hurt, picked by WHERE they were hit.
--
-- What is different from the original addon, and why:
--   * Triggered from ZCity's HomigradDamage hook, not (Post)EntityTakeDamage.
--     ZCity routes damage through the organism and often lets the engine see
--     0 damage, so the original almost never fired; HomigradDamage also
--     carries ZCity's own hitgroup (its bone trace), which LastHitGroup()
--     does not have for melee, kicks, fiberwire...
--   * Skipped while the player is a fake ragdoll, unconscious, dead or doing
--     the suicide animation, and for drug injections (they report "damage"
--     to the right arm through the same hook).
--   * Legs and the neck get their own flinches.
--   * Small hits flinch softly, big hits fully (gesture weight), and a big
--     hit can interrupt the cooldown.
--   * Replaces ZCity's old ScalePlayerDamage flinch (sv_util.lua), which
--     fired on every bullet with no cooldown.
--   * Fixed the original's bugs (server gesture used a nil player, the max
--     interval read the min convar).
-- The original convars are kept, so its settings still work.

local NET = "HG_HurtFlinch"

local HEAD = { "flinch_head_01", "flinch_head_02", "flinch_phys_01", "flinch_phys_02", "flinch_02" }
local SEQ_BY_GROUP = {
	[HITGROUP_HEAD]     = HEAD,
	[HITGROUP_CHEST]    = { "flinch_phys_01", "flinch_phys_02", "flinch_02" },
	[HITGROUP_STOMACH]  = { "flinch_stomach_01", "flinch_stomach_02" },
	[HITGROUP_LEFTARM]  = { "flinch_shoulder_l" },
	[HITGROUP_RIGHTARM] = { "flinch_shoulder_r" },
	[HITGROUP_LEFTLEG]  = { "flinch_01", "flinch_02" },
	[HITGROUP_RIGHTLEG] = { "flinch_01", "flinch_02" },
}
if HITGROUP_NECK then SEQ_BY_GROUP[HITGROUP_NECK] = HEAD end
local OTHER = { "flinch_01", "flinch_back_01", "flinch_stomach_02" }

local function FindFlinch(ent, group)
	if not (IsValid(ent) and ent.LookupSequence) then return -1 end
	local list = SEQ_BY_GROUP[group] or OTHER
	-- try the list in a random order, then the generic ones
	local start = math.random(#list)
	for i = 0, #list - 1 do
		local id = ent:LookupSequence(list[(start + i - 1) % #list + 1])
		if id and id >= 0 then return id end
	end
	for _, name in ipairs(OTHER) do
		local id = ent:LookupSequence(name)
		if id and id >= 0 then return id end
	end
	-- custom models without the named sequences: use the flinch activity
	local id = ent.SelectWeightedSequence and ent:SelectWeightedSequence(ACT_FLINCH_PHYSICS)
	return (id and id >= 0) and id or -1
end

local function PlayFlinch(ply, seq, weight)
	if not IsValid(ply) or seq < 0 then return end
	if CLIENT and not ply:Alive() then return end
	ply:AddVCDSequenceToGestureSlot(GESTURE_SLOT_FLINCH, seq, 0, true)
	if ply.AnimSetGestureWeight then ply:AnimSetGestureWeight(GESTURE_SLOT_FLINCH, weight or 1) end
end

if CLIENT then
	net.Receive(NET, function()
		local ply = net.ReadEntity()
		local seq = net.ReadUInt(12)
		local weight = net.ReadUInt(8) / 255
		if not IsValid(ply) or not ply:IsPlayer() then return end
		if IsValid(ply.FakeRagdoll) then return end
		PlayFlinch(ply, seq, weight)
	end)
	return
end

-- ================= server =================
util.AddNetworkString(NET)

local cvEnable   = CreateConVar("XN_PlayerHurtAnimation", 1, FCVAR_ARCHIVE, "Flinch animations on hurt players")
local cvMin      = CreateConVar("XN_HurtAnimation_MinimumInterval", 1, FCVAR_ARCHIVE, "Min seconds between flinches")
local cvMax      = CreateConVar("XN_HurtAnimation_MaximumInterval", 3, FCVAR_ARCHIVE, "Max seconds between flinches")
local cvNextbot  = CreateConVar("XN_NextbotHurtAnimation", 1, FCVAR_ARCHIVE, "Flinch animations on hurt nextbots")

local BIG_HIT = 25      -- damage that may cut the cooldown short
local BIG_GAP = 0.3     -- ...but never closer together than this

local IGNORED = bit.bor(DMG_BURN, DMG_SLOWBURN, DMG_FALL, DMG_RADIATION, DMG_PARALYZE,
	DMG_POISON, DMG_DROWN, DMG_DROWNRECOVER, DMG_NERVEGAS)

local function IgnoredType(dmg)
	return bit.band(dmg:GetDamageType(), IGNORED) ~= 0
end

local function Owner(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	if hg and hg.RagdollOwner then
		local o = hg.RagdollOwner(ent)
		if IsValid(o) and o:IsPlayer() then return o end
	end
end

local function CanFlinch(ply)
	if not ply:Alive() then return false end
	if IsValid(ply.FakeRagdoll) then return false end -- the ragdoll physics reacts instead
	if ply.suiciding then return false end
	local org = ply.organism
	if org and (org.otrub or org.incapacitated or org.alive == false) then return false end
	return true
end

hook.Add("HomigradDamage", "HG_HurtFlinch", function(victim, dmgInfo, hitgroup, ent, harm)
	if not cvEnable:GetBool() then return end
	local ply = Owner(victim)
	if not IsValid(ply) or not CanFlinch(ply) then return end
	if not dmgInfo or IgnoredType(dmgInfo) then return end

	local dmg = tonumber(dmgInfo:GetDamage()) or 0
	harm = tonumber(harm) or 0
	-- injections (morphine, fentanyl ...) come through here with no damage
	if dmg <= 0 and harm <= 0 then return end
	if dmgInfo:GetDamageType() == 0 and dmg <= 0 then return end

	local now = CurTime()
	local nextOk = ply.NextHurtAnimation_XN or 0
	local lastAt = ply.LastHurtAnimation_XN or 0
	local big = dmg >= BIG_HIT
	if now < nextOk and not (big and now - lastAt >= BIG_GAP) then return end

	local lo = math.max(cvMin:GetFloat(), 0)
	local hi = math.max(cvMax:GetFloat(), lo)
	ply.NextHurtAnimation_XN = now + math.Rand(lo, hi)
	ply.LastHurtAnimation_XN = now

	local seq = FindFlinch(ply, hitgroup)
	if seq < 0 then return end
	local weight = math.Clamp(0.5 + math.max(dmg, harm * 40) / 40, 0.5, 1)

	PlayFlinch(ply, seq, weight) -- server copy (hitboxes follow the flinch)
	net.Start(NET, true)
	net.WriteEntity(ply)
	net.WriteUInt(seq, 12)
	net.WriteUInt(math.floor(weight * 255), 8)
	net.SendPVS(ply:GetPos())
end)

-- nextbots (ZBase NPCs are not nextbots, they keep their own pain anims)
hook.Add("PostEntityTakeDamage", "HG_HurtFlinchNextbot", function(ent, dmgInfo, took)
	if not took or not cvNextbot:GetBool() then return end
	if not (IsValid(ent) and ent:IsNextBot() and ent.AddGestureSequence) then return end
	if (ent.Health and ent:Health() or 1) <= 0 or IgnoredType(dmgInfo) then return end
	local now = CurTime()
	if (ent.NextHurtAnimation_XN or 0) > now then return end
	local lo = math.max(cvMin:GetFloat(), 0)
	ent.NextHurtAnimation_XN = now + math.Rand(lo, math.max(cvMax:GetFloat(), lo))
	local groups = { HITGROUP_HEAD, HITGROUP_CHEST, HITGROUP_STOMACH, HITGROUP_LEFTARM, HITGROUP_RIGHTARM }
	local seq = FindFlinch(ent, groups[math.random(#groups)])
	if seq >= 0 then ent:AddGestureSequence(seq, true) end
end)

-- ZCity's old flinch (sv_util.lua) is switched off at its source; this also
-- removes it in case an older copy of that file is loaded.
timer.Simple(0, function() hook.Remove("ScalePlayerDamage", "FlinchPlayersOnHit") end)
