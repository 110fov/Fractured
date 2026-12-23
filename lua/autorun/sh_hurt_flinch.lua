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
--   * The damage is the one the hit came in with (hg.RawHitDamage). What is
--     left in dmgInfo by then is close to zero, so hits used to count as
--     tiny: half strength, and never enough to cut the cooldown short.
--   * On top of the sequence the back, shoulders and head are knocked the way
--     the hit went (hg.HurtJolt): the sequences alone are small, and a weapon
--     in the hands hides most of them.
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

local KIND_OTHER, KIND_BULLET, KIND_SLASH, KIND_BLUNT = 0, 1, 2, 3

if CLIENT then
	local JOLT_LEN = 0.75

	net.Receive(NET, function()
		local ply = net.ReadEntity()
		local seq = net.ReadUInt(12)
		local power = net.ReadUInt(8) / 255
		local group = net.ReadUInt(5)
		local kind = net.ReadUInt(2)
		local dir = net.ReadNormal()
		local play = net.ReadBool()
		if not IsValid(ply) or not ply:IsPlayer() then return end

		-- your own screen. Melee has its own message (sv_meleefeedback.lua)
		if ply == LocalPlayer() and hg and kind ~= KIND_BLUNT and kind ~= KIND_SLASH then
			if hg.ZC_HitFrom then hg.ZC_HitFrom(dir, 0.3 + power * 0.9) end
			if hg.ZC_HitSnap and kind == KIND_BULLET then hg.ZC_HitSnap(0.35 + power * 0.65) end
		end

		if IsValid(ply.FakeRagdoll) then return end
		if play then PlayFlinch(ply, seq, 0.55 + 0.45 * power) end

		local list = ply.hgJolts or {}
		ply.hgJolts = list
		list[#list + 1] = { at = CurTime(), dir = dir, k = 0.35 + 0.85 * power, group = group,
			side = math.random(2) == 1 and 1 or -1 }
		if #list > 3 then table.remove(list, 1) end
	end)

	local function Turn(ent, name, axis, deg)
		if math.abs(deg) < 0.05 then return end
		local id = ent:LookupBone(name)
		local m = id and ent:GetBoneMatrix(id)
		if not m then return end
		local ang = m:GetAngles()
		ang:RotateAroundAxis(axis, deg)
		m:SetAngles(ang)
		hg.bone_apply_matrix(ent, id, m)
	end

	-- a sharp knock, a smaller swing back, then still
	local function Curve(t)
		if t < 0 then return 0 end
		if t < 0.055 then return math.ease.OutQuad(t / 0.055) end
		t = t - 0.055
		return math.exp(-t * 6.5) * math.cos(t * 9)
	end

	-- called while the body is drawn, before the arms are put on the weapon
	-- (homigrad/fake/sh_render.lua)
	local cvThird, cvGopro
	function hg.HurtJolt(ent, ply)
		local list = ply.hgJolts
		if not list then return end
		if ent ~= ply or not hg.bone_apply_matrix then ply.hgJolts = nil return end
		-- not on the body you are looking out of
		if ply == LocalPlayer() and GetViewEntity() == ply then
			cvThird, cvGopro = cvThird or GetConVar("hg_thirdperson"), cvGopro or GetConVar("hg_gopro")
			if not (cvThird and cvThird:GetBool()) and not (cvGopro and cvGopro:GetBool()) then return end
		end

		local up = Vector(0, 0, 1)
		for i = #list, 1, -1 do
			local j = list[i]
			local t = CurTime() - j.at
			if t > JOLT_LEN or t < -1 then
				table.remove(list, i)
			else
				local flat = Vector(j.dir.x, j.dir.y, 0)
				if flat:LengthSqr() < 0.01 then flat = -ply:GetAngles():Forward() end
				flat:Normalize()
				local bend = up:Cross(flat) -- turning around this leans the body the way it was hit
				local a, late = Curve(t) * j.k, Curve(t - 0.05) * j.k
				local g = j.group

				if g == HITGROUP_HEAD then
					Turn(ent, "ValveBiped.Bip01_Spine2", bend, 6 * late)
					Turn(ent, "ValveBiped.Bip01_Neck1", bend, 11 * a)
					Turn(ent, "ValveBiped.Bip01_Head1", bend, 16 * a)
					Turn(ent, "ValveBiped.Bip01_Head1", up, 9 * j.side * a)
				elseif g == HITGROUP_LEFTARM or g == HITGROUP_RIGHTARM then
					-- the shoulder is thrown back, the rest turns with it
					local s = g == HITGROUP_LEFTARM and 1 or -1
					if flat:Dot(ply:GetAngles():Forward()) > 0 then s = -s end
					Turn(ent, "ValveBiped.Bip01_Spine1", up, 9 * s * a)
					Turn(ent, "ValveBiped.Bip01_Spine2", up, 11 * s * a)
					Turn(ent, "ValveBiped.Bip01_Head1", up, -9 * s * late)
				elseif g == HITGROUP_STOMACH then
					-- folds over it
					local fold = up:Cross(ply:GetAngles():Forward())
					Turn(ent, "ValveBiped.Bip01_Spine", fold, 7 * a)
					Turn(ent, "ValveBiped.Bip01_Spine2", fold, 9 * a)
					Turn(ent, "ValveBiped.Bip01_Head1", fold, 6 * late)
				elseif g == HITGROUP_LEFTLEG or g == HITGROUP_RIGHTLEG then
					local s = g == HITGROUP_LEFTLEG and 1 or -1
					local fwd = ply:GetAngles():Forward()
					Turn(ent, "ValveBiped.Bip01_Spine", fwd, -6 * s * a)
					Turn(ent, "ValveBiped.Bip01_Spine2", up:Cross(fwd), 7 * a)
				else
					Turn(ent, "ValveBiped.Bip01_Spine1", bend, 6 * a)
					Turn(ent, "ValveBiped.Bip01_Spine2", bend, 8 * a)
					Turn(ent, "ValveBiped.Bip01_Spine2", up, 4 * j.side * a)
					Turn(ent, "ValveBiped.Bip01_Head1", bend, -9 * late) -- the head stays behind
				end
			end
		end
		if #list == 0 then ply.hgJolts = nil end
	end
	return
end

-- ================= server =================
util.AddNetworkString(NET)

local cvEnable   = CreateConVar("XN_PlayerHurtAnimation", 1, FCVAR_ARCHIVE, "Flinch animations on hurt players")
local cvMin      = CreateConVar("XN_HurtAnimation_MinimumInterval", 1, FCVAR_ARCHIVE, "Min seconds between flinches")
local cvMax      = CreateConVar("XN_HurtAnimation_MaximumInterval", 3, FCVAR_ARCHIVE, "Max seconds between flinches")
local cvNextbot  = CreateConVar("XN_NextbotHurtAnimation", 1, FCVAR_ARCHIVE, "Flinch animations on hurt nextbots")

local BIG_HIT = 12      -- damage that may cut the cooldown short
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

local function Kind(info)
	if info:IsDamageType(DMG_BULLET) or info:IsDamageType(DMG_BUCKSHOT) or info:IsDamageType(DMG_SNIPER) then return KIND_BULLET end
	if info:IsDamageType(DMG_SLASH) then return KIND_SLASH end
	if info:IsDamageType(DMG_CLUB) then return KIND_BLUNT end
	return KIND_OTHER
end

-- everything that hit in one tick (all the pellets of a shotgun) is one reaction
local function React(ply)
	local hit = ply.hgHurtHit
	ply.hgHurtHit = nil
	if not hit or not ply:Alive() then return end

	local now = CurTime()
	local standing = CanFlinch(ply)
	local power = math.Clamp(hit.dmg / 45, 0.08, 1)

	-- the sequence has a cooldown: restarting it over and over looks broken.
	-- The knock itself doesn't.
	local play, seq = false, 0
	if standing then
		local big = hit.dmg >= BIG_HIT
		if now >= (ply.NextHurtAnimation_XN or 0) or (big and now - (ply.LastHurtAnimation_XN or 0) >= BIG_GAP) then
			seq = FindFlinch(ply, hit.group)
			play = seq >= 0
			if play then
				local lo = math.max(cvMin:GetFloat(), 0)
				ply.NextHurtAnimation_XN = now + math.Rand(lo, math.max(cvMax:GetFloat(), lo))
				ply.LastHurtAnimation_XN = now
				PlayFlinch(ply, seq, 0.55 + 0.45 * power) -- server copy (hitboxes follow the flinch)
			end
		end
	end

	net.Start(NET, true)
	net.WriteEntity(ply)
	net.WriteUInt(math.max(seq, 0), 12)
	net.WriteUInt(math.floor(power * 255), 8)
	net.WriteUInt(math.Clamp(hit.group, 0, 31), 5)
	net.WriteUInt(hit.kind, 2)
	net.WriteNormal(hit.dir)
	net.WriteBool(play)
	if standing then net.SendPVS(ply:GetPos()) else net.Send(ply) end
end

hook.Add("HomigradDamage", "HG_HurtFlinch", function(victim, dmgInfo, hitgroup, ent, harm)
	if not cvEnable:GetBool() then return end
	local ply = Owner(victim)
	if not IsValid(ply) or not ply:Alive() then return end
	if not dmgInfo or IgnoredType(dmgInfo) then return end

	-- injections (morphine, fentanyl ...) come through here with no damage
	local dmg = hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage()
	dmg = tonumber(dmg) or 0
	if dmg < 0.5 or dmgInfo:GetDamageType() == 0 then return end

	local dir = dmgInfo:GetDamageForce()
	if dir:LengthSqr() < 1 then
		local att = dmgInfo:GetAttacker()
		dir = IsValid(att) and att ~= ply and ply:WorldSpaceCenter() - att:WorldSpaceCenter() or -ply:GetAimVector()
	end

	local hit = ply.hgHurtHit
	if not hit then
		hit = { dmg = 0, top = 0, dir = Vector() }
		ply.hgHurtHit = hit
		timer.Simple(0, function() if IsValid(ply) then React(ply) end end)
	end
	hit.dmg = hit.dmg + dmg
	if dmg > hit.top then
		hit.top, hit.group, hit.kind = dmg, tonumber(hitgroup) or 0, Kind(dmgInfo)
		hit.dir = dir:GetNormalized()
	end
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
