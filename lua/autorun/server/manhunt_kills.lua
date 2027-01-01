-- пошла поехала ебатория
if !SERVER then return end

MH = MH or {}

AddCSLuaFile("autorun/manhunt_kills_data.lua")
AddCSLuaFile("autorun/manhunt_kills_data2.lua")
AddCSLuaFile("autorun/client/cl_manhunt_kills.lua")
AddCSLuaFile("entities/mh_anim/shared.lua")
AddCSLuaFile("entities/mh_anim/cl_init.lua")
util.AddNetworkString("mh_close_sound")
util.AddNetworkString("mh_black")
util.AddNetworkString("mh_damned") -- who one of the Damned could execute now (told to nobody else)
util.AddNetworkString("mh_static_hit") -- a blow landed: the static surges (cl_execution_static.lua)

local IsValid, CurTime, random = IsValid, CurTime, math.random

local gore_cv = CreateConVar("mh_gore", "1", FCVAR_ARCHIVE + FCVAR_NOTIFY,
	"Let heads come off (0 keeps them on)")

local debug_cv = CreateConVar("mh_debug", "0", FCVAR_ARCHIVE,
	"Print which execution started")

local npc_cv = CreateConVar("mh_npc", "1", FCVAR_ARCHIVE + FCVAR_NOTIFY,
	"Allow executions on NPCs")

local RANGE = 200
local BEHIND = -0.4		-- бууэээ
local live = {}

-- Cleared on spawn; ApplyTraitorLoadout sets it back only for the Damned.
hook.Add("PlayerSpawn", "manhunt_kills_damned_reset", function(ply)
	if OverrideSpawn then return end -- (getting up off the floor is a spawn too, and every execution ends with that)
	ply.HG_DamnedSkillset = false
end)

local FLESH = {
	"physics/flesh/flesh_squishy_impact_hard1.wav",
	"physics/flesh/flesh_squishy_impact_hard2.wav",
	"physics/flesh/flesh_squishy_impact_hard3.wav",
	"physics/flesh/flesh_squishy_impact_hard4.wav",
	"snd_jack_hmcd_knifestab.wav",
	"weapons/awoi/melee/knife_hitflesh.wav",
	"snd_jack_hmcd_knifestab.wav",
	"weapons/awoi/melee/knife_hitflesh.wav"
}

local BLUNT = {
	"physics/body/body_medium_impact_hard1.wav",
	"physics/body/body_medium_impact_hard3.wav",
	"physics/body/body_medium_impact_hard5.wav",
	"physics/body/body_medium_impact_hard6.wav"
}

MH.Sounds = {
	Cleaver = { impacts = { FLESH[1], FLESH[2], FLESH[3], FLESH[4], "physics/flesh/flesh_bloody_break.wav" } },
	Knife = { impacts = { FLESH[1], FLESH[2], FLESH[3], FLESH[4] } },
	IceAxe = { impacts = { "weapons/crowbar/crowbar_impact1.wav", FLESH[2], "physics/flesh/flesh_bloody_break.wav" } },
	Bat = { impacts = { BLUNT[1], BLUNT[2], BLUNT[3], BLUNT[4], "physics/flesh/flesh_bloody_break.wav" } },
	Hammer = { impacts = { BLUNT[2], BLUNT[3], "physics/flesh/flesh_bloody_break.wav" } },
	Crowbar = { impacts = { "weapons/crowbar/crowbar_impact1.wav", "weapons/crowbar/crowbar_impact2.wav", BLUNT[1] } },
	BlackJack = { impacts = { BLUNT[1], BLUNT[2] } }
}

local CLOTH = {}
for i = 1, 8 do
	CLOTH[#CLOTH + 1] = string.format("fzk/cloth_movement_sneak_%02d.wav", i)
	CLOTH[#CLOTH + 1] = string.format("fzk/cloth_movement_walk_%02d.wav", i)
end
for i = 1, 5 do
	CLOTH[#CLOTH + 1] = string.format("fzk/me_cloth_sidestep%d.wav", i)
end

local BLADE = { Knife = true, Cleaver = true, IceAxe = true,
	cleaver = true, katana = true, fireaxe = true, shard = true, sickle = true, razor = true }

local function famOf(name)
	local k = MH.Kills[name]
	return (k and k.fam) or string.match(name, "^(%a+)_") or "Bat"
end

local HEAVY = 2
local EXTRA = 0.15

local function costOf(ply, wep, k)
	local per = (IsValid(wep) and wep.StaminaPrimary) or 10
	local cost = per * HEAVY * (1 + EXTRA * (#(k.blows or k.hits or {}) - 1))

	local org = ply.organism
	local max = org and org.stamina and org.stamina.max
	return max and math.min(cost, max * 0.6) or cost
end

local function stamina(ply)
	local org = ply.organism
	return org and org.stamina and org.stamina[1]
end

local function drain(ply, cost)
	local org = ply.organism
	if !org or !org.stamina then return end
	org.stamina.subadd = (org.stamina.subadd or 0) + cost
end

hook.Add("Should Fake Up", "manhunt_kills_hold", function(ply)
	if (ply.MH_HoldUntil or 0) > CurTime() then return false end
end)

hook.Add("CanControlFake", "manhunt_kills_hold", function(ply)
	if (ply.MH_HoldUntil or 0) > CurTime() then return false end
end)

hook.Add("StartCommand", "manhunt_kills_lock", function(ply, cmd)
	if (ply.MH_HoldUntil or 0) > CurTime() then cmd:ClearButtons() end
end)

local function busy(ent)
	if !IsValid(ent) then return false end

	local ply = ent
	if !ent:IsPlayer() then
		ply = (isfunction(hg.RagdollOwner) and hg.RagdollOwner(ent)) or ent.ply or ent
	end
	return IsValid(ply) and ((ply.MH_HoldUntil or 0) > CurTime() or live[ply] != nil)
end

hook.Add("ZB_CanLootInventory", "manhunt_kills_noloot", function(ply, ent, canloot)
	if busy(ply) or busy(ent) then return ply, ent, false end
end)

hook.Add("PlayerUse", "manhunt_kills_nouse", function(ply, ent)
	if busy(ply) or busy(ent) then return false end
end)

-- посреди казни парочку не расстрелять :P
hook.Add("EntityTakeDamage", "manhunt_kills_nodamage", function(target, dmginfo)
	if !IsValid(target) then return end
	local ply = target:IsPlayer() and target or (IsValid(target.ply) and target.ply) or target
	if IsValid(ply) and (ply.MH_HoldUntil or 0) > CurTime() then
		local scene = live[ply] or live[target]
		if scene and scene.finishing then return end
		return true
	end
end)

local function validSound(s)
	if !isstring(s) or s == "" then return end
	if file.Exists("sound/" .. s, "GAME") or file.Exists(s, "GAME") then return s end
	if string.find(s, "/") and !string.find(s, "hmcd") then return s end
end

local function hitSound(wep, fam)
	if IsValid(wep) then
		local s = validSound(wep.AttackHitFlesh) or validSound(wep.AttackHit)
		if s then return s end
	end
	local set = MH.Sounds[fam] and MH.Sounds[fam].impacts
	if set then return set[random(#set)] end
	return (BLADE[fam] and FLESH or BLUNT)[random(#set or BLUNT)]
end

local function close(scene, snd, pitch)
	local who = {}
	if IsValid(scene.killer) then who[#who + 1] = scene.killer end
	if IsValid(scene.victim) and scene.victim:IsPlayer() then who[#who + 1] = scene.victim end
	if #who == 0 then return end

	net.Start("mh_close_sound")
		net.WriteString(snd)
		net.WriteUInt(pitch or 100, 8)
	net.Send(who)
end

local function rustle(scene)
	local ent = IsValid(scene.vbody) and scene.vbody or scene.victim
	if !IsValid(ent) then return end

	local snd, pitch = CLOTH[random(#CLOTH)], random(95, 105)
	close(scene, snd, pitch)
	sound.Play(snd, ent:GetPos() + Vector(0, 0, 40), 72, pitch, 0.55)
end

local NECK_SND = "bones/bone7.mp3"
local BONES = {}
for i = 1, 8 do BONES[i] = "bones/bone" .. i .. ".mp3" end

local BLUNT_FAM = { Hammer = true }

local function orgOf(scene)
	return IsValid(scene.victim) and scene.victim.organism
end

local function spot(scene, bone)
	local ent = IsValid(scene.vbody) and scene.vbody or scene.victim
	if !IsValid(ent) then return end

	local b = ent:LookupBone("ValveBiped.Bip01_" .. (bone or "Head1"))
	return (b and ent:GetBonePosition(b)) or (ent:GetPos() + Vector(0, 0, 55)), ent
end

local function snap(scene, bone, snd)
	local at, ent = spot(scene, bone)
	if !at then return end

	local pitch = random(94, 102)
	snd = snd or BONES[random(#BONES)]
	-- One positional bone snap. The old code played the same file twice at
	-- sound level 100 (sound.Play + EmitSound), which was painfully loud.
	sound.Play(snd, at, 72, pitch, 0.6)
	close(scene, snd, pitch)
end

local function gore(scene, bone, scale)
	local at, ent = spot(scene, bone)
	if !at then return end

	local ed = EffectData()
	ed:SetOrigin(at)
	ed:SetScale(scale or 4)
	ed:SetFlags(3)
	util.Effect("BloodImpact", ed)
	util.Decal("Blood", at, at - Vector(random(-20, 20), random(-20, 20), 80), ent)
end

-- The neck is really cut: the artery is open from here on, and once the scene lets go of
-- them the neck slash system has them (hands on the throat, choking, bleeding out).
local THROAT = { mh_shard4 = "Spine4" } -- its throat cut is written down one bone lower
local function slitNeck(scene)
	local v = scene.victim
	if scene.slit or !IsValid(v) or !v:IsPlayer() or !v:Alive() or !v.organism then return end
	if !isfunction(hg.organism.ForceCarotid) or !isfunction(ZC_NeckSlash) then return end
	scene.slit = true

	local at = spot(scene, "Neck1") or v:GetPos()
	local killer = scene.killer
	local dmg = DamageInfo()
	dmg:SetDamage(10)
	dmg:SetDamageType(DMG_SLASH)
	dmg:SetAttacker(IsValid(killer) and killer or game.GetWorld())
	dmg:SetInflictor(IsValid(killer) and killer or game.GetWorld())
	dmg:SetDamagePosition(at)
	hg.organism.ForceCarotid(v.organism, 16, dmg, IsValid(killer) and killer:GetAimVector() or Vector(0, 0, -1), at)
	v:SetNWFloat("ZC_NeckSlitAt", CurTime())
	v:SetNetVar("arterialwounds", v.organism.arterialwounds)
end

-- The weapon meeting the body. Everything here belongs to the moment of contact:
-- blood thrown along the blow, a mark on whatever is behind it, a short stop in
-- the motion and a knock to both cameras. power: 0.8 a scratch, 1 a hit, 1.5 a heavy one
local function strike(scene, bone, power)
	local now = CurTime()
	if (scene.nextStrike or 0) > now then return end
	scene.nextStrike = now + 0.06

	local at, ent = spot(scene, bone)
	if !at then return end

	net.Start("mh_static_hit", true)
		net.WriteEntity(scene.killer)
		net.WriteEntity(scene.victim)
	net.SendPVS(at)

	local head = bone == "Head1"
	if head then
		-- the bone sits at the base of the skull
		local b = ent:LookupBone("ValveBiped.Bip01_Head1")
		local _, ang = ent:GetBonePosition(b or 0)
		if ang then at = at + ang:Forward() * 4 end
	end

	local dir = Vector(0, 0, 0)
	local kb = IsValid(scene.kbody) and scene.kbody:LookupBone("ValveBiped.Bip01_R_Hand")
	local hand = kb and scene.kbody:GetBonePosition(kb)
	if hand then dir = at - hand end
	if dir:LengthSqr() < 1 then dir = Vector(math.Rand(-1, 1), math.Rand(-1, 1), 0.3) end
	dir:Normalize()

	local blade = BLADE[famOf(scene.name)]
	if blade and (bone == "Neck1" or THROAT[scene.name] == bone) then slitNeck(scene) end
	if head or blade then
		net.Start("hg_bloodimpact")
			net.WriteVector(at)
			-- the client sprays against the vector it gets
			net.WriteVector(-(dir * 0.45 + Vector(0, 0, head and 0.4 or 0.2)))
			net.WriteFloat((head and 1.5 or 1) * power)
			net.WriteInt(math.Clamp(math.Round((head and 5 or 3) * power), 1, 10), 8)
		net.SendPVS(at)

		local ed = EffectData()
		ed:SetOrigin(at)
		ed:SetNormal(dir)
		ed:SetScale(power * (head and 1.2 or 0.8))
		ed:SetMagnitude(1)
		util.Effect("BloodImpact", ed, true, true)

		-- on the floor under them, and on whatever stood behind the blow
		local skip = { ent, scene.kbody, scene.killer, scene.victim }
		local function mark(to)
			local tr = util.TraceLine({ start = at, endpos = to, filter = skip, mask = MASK_SOLID })
			if tr.Hit then util.Decal("Blood", tr.HitPos + tr.HitNormal, tr.HitPos - tr.HitNormal, skip) end
		end
		mark(at + Vector(random(-16, 16), random(-16, 16), -90))
		if head then mark(at + dir * 95 + Vector(random(-20, 20), random(-20, 20), -14)) end
	end

	-- a head that was hit keeps bleeding
	if head and IsValid(scene.victim) and scene.victim.organism and isfunction(hg.organism.AddWoundManual)
		and (scene.headWounds or 0) < 4 then
		scene.headWounds = (scene.headWounds or 0) + 1
		hg.organism.AddWoundManual(scene.victim, random(12, 22) * power, Vector(3, 0, 0), angle_zero,
			"ValveBiped.Bip01_Head1", now)
	end

	if power >= 1 then
		for _, e in ipairs(scene.anims) do
			if IsValid(e) then e:HitStop(0.03 + 0.03 * power) end
		end
	end

	util.ScreenShake(at, 2.2 * power, 14, 0.22, 170)
	local side = random(2) == 1 and 1 or -1
	if IsValid(scene.killer) then scene.killer:ViewPunch(Angle(1.6 * power, 0.8 * side * power, 0)) end
	local v = scene.victim
	if IsValid(v) and v:IsPlayer() then v:ViewPunch(Angle((head and 6 or 3) * power, 4 * side * power, 3 * side * power)) end
end

local function hurt(scene, amount, dtype, bone)
	local body, victim = scene.vbody, scene.victim
	if !IsValid(victim) or !victim:Alive() then return end

	local into = victim
	if victim:IsPlayer() and IsValid(body) then into = body end

	if !victim:IsPlayer() then amount = math.min(amount, math.max(victim:Health() - 1, 0)) end

	local killer = scene.killer
	local dmg = DamageInfo()
	dmg:SetAttacker(IsValid(killer) and killer or game.GetWorld())
	dmg:SetInflictor(IsValid(killer) and killer or game.GetWorld())
	dmg:SetDamage(amount)
	dmg:SetDamageType(dtype or DMG_CLUB)
	dmg:SetDamagePosition(spot(scene, bone) or into:GetPos())

	scene.letpass = true
	into:TakeDamageInfo(dmg)
	scene.letpass = nil
end

local KNOCK = { weapon_hg_sledgehammer = true }

local function knockout(scene)
	local org = orgOf(scene)
	if !org then return end

	org.otrub = true
	org.disorientation = math.max(org.disorientation or 0, 15)
end

local function wound(scene, bone)
	local victim = scene.victim
	if !IsValid(victim) or !victim.organism then return end

	local fam = famOf(scene.name)
	local blade = BLADE[fam]

	if !BLUNT_FAM[fam] and isfunction(hg.organism.AddWoundManual) then
		hg.organism.AddWoundManual(victim, blade and random(30, 60) or random(4, 10),
			vector_origin, angle_zero, "ValveBiped.Bip01_" .. bone, CurTime())
	end

	hurt(scene, blade and 12 or 18, blade and DMG_SLASH or DMG_CLUB, bone)
end

local EV = {}

EV.black = function(scene)
	local v = scene.victim
	if !IsValid(v) or !v:IsPlayer() or scene.blacked then return end

	scene.blacked = true
	net.Start("mh_black")
		net.WriteFloat(math.max((v.MH_HoldUntil or 0) - CurTime(), 0) + 2)
	net.Send(v)
end

EV.stun = knockout

-- шею свернули :(
EV.neck = function(scene)
	snap(scene, "Neck1", NECK_SND)

	local org = orgOf(scene)
	if org then org.spine1 = 1 end

	knockout(scene)
end

-- the kill belongs to the one holding the weapon, whoever hurt them before
local function credit(scene)
	local killer, victim = scene.killer, scene.victim
	if !zb or !istable(zb.HarmDone) or !IsValid(killer) or !IsValid(victim) or !victim:IsPlayer() then return end
	local harm = zb.HarmDone[victim] or {}
	zb.HarmDone[victim] = harm
	local most = 0
	for p, amt in pairs(harm) do
		if p != killer and isnumber(amt) and amt > most then most = amt end
	end
	harm[killer] = math.max(harm[killer] or 0, most + 1)
end

-- the head comes off through the project's own head gib code
local function headOff(scene)
	local v, body = scene.victim, scene.vbody
	if !gore_cv:GetBool() or !isfunction(hg.ExplodeHead) then return false end
	if !IsValid(v) or !IsValid(body) or body.noHead or body.headexploded then return false end

	credit(scene)
	local kb = IsValid(scene.kbody) and scene.kbody:LookupBone("ValveBiped.Bip01_R_Hand")
	local hand = kb and scene.kbody:GetBonePosition(kb)
	local at = spot(scene, "Head1")
	-- (always with something sharp: the head stays whole, gib/sv_heads.lua)
	hg.ExplodeHead(body, hand and (at - hand) or nil, true)
	return true
end

EV.behead = function(scene)
	snap(scene, "Neck1")
	snap(scene, "Neck1", "physics/flesh/flesh_bloody_break.wav")
	gore(scene, "Neck1", 14)

	local org = orgOf(scene)
	if org then org.spine1 = 1 end

	if !headOff(scene) then knockout(scene) end
end

EV.gib = function(scene)
	if IsValid(scene.vbody) and scene.vbody.noHead then return end
	if !headOff(scene) then knockout(scene) return end
	snap(scene, "Head1", "physics/flesh/flesh_bloody_break.wav")
end

EV.skull = function(scene)
	snap(scene, "Head1")
	snap(scene, "Head1", "physics/flesh/flesh_bloody_break.wav")
	gore(scene, "Head1", 6)

	-- лом сидит в мозгах, тут уже не организм решает, а лом))
	local org = orgOf(scene)
	if org then
		org.skull = 1
		org.brain = 1
	end

	knockout(scene)
end

EV.jaw = function(scene)
	snap(scene, "Head1")

	local org = orgOf(scene)
	if org then
		local broke = (org.jaw or 0) < 1
		org.jaw = 1
		if broke and hg.organism.JawBreak then hg.organism.JawBreak(org) end
	end
	hurt(scene, 20, DMG_CLUB, "Head1")
end

EV.spine = function(scene)
	snap(scene, "Spine2")

	local org = orgOf(scene)
	if org then org.spine2 = 1 end

	knockout(scene)
	hurt(scene, 25, DMG_CLUB, "Spine2")
end

EV.chest = function(scene)
	snap(scene, "Spine2")

	local org = orgOf(scene)
	if org then
		org.chest = 1
		if random(2) == 1 then org.spine2 = 1 end		-- иногда прилет и по хребту
	end

	hurt(scene, 30, DMG_CLUB, "Spine2")
end

EV.gut = function(scene)
	local org = orgOf(scene)
	if org then org.internalBleed = (org.internalBleed or 0) + 12 end

	hurt(scene, 20, DMG_CLUB, "Spine1")
end

EV.bleed = function(scene, ev)
	local bone = ev.bone or "Neck1"
	local v = scene.victim
	if IsValid(v) and v.organism and isfunction(hg.organism.AddWoundManual) then
		hg.organism.AddWoundManual(v, random(70, 110), vector_origin, angle_zero,
			"ValveBiped.Bip01_" .. bone, CurTime())
	end

	if bone == "Neck1" then slitNeck(scene) end
	sound.Play(FLESH[random(4)], spot(scene, bone) or vector_origin, 70, random(90, 105), 0.7)
	gore(scene, bone, 8)
end

EV.tear = function(scene, ev)
	local bone = ev.bone or "Neck1"
	if bone == "Neck1" then slitNeck(scene) end
	local dur = math.max((ev.till or 0) - ev.t, 0.3)
	local t = "mh_tear_" .. scene.killer:EntIndex()

	timer.Create(t, 0.25, math.max(math.ceil(dur / 0.25), 1), function()
		local v = scene.victim
		if !IsValid(v) or !v.organism then timer.Remove(t) return end

		if isfunction(hg.organism.AddWoundManual) then
			hg.organism.AddWoundManual(v, random(25, 45), vector_origin, angle_zero,
				"ValveBiped.Bip01_" .. bone, CurTime())
		end

		sound.Play(FLESH[random(#FLESH)], spot(scene, bone) or vector_origin, 70,
			random(85, 100), 0.6)
		gore(scene, bone, 5)
	end)

	scene.timers[#scene.timers + 1] = t
end

EV.choke = function(scene, ev)
	local org = orgOf(scene)
	if !org or !org.o2 then return end

	local from = org.o2[1] or 0
	local dur = math.max((ev.till or 0) - ev.t, 0.5)
	local start = CurTime()
	local t = "mh_choke_" .. scene.killer:EntIndex()

	timer.Create(t, 0.1, math.ceil(dur / 0.1) + 1, function()
		local o = orgOf(scene)
		if !o or !o.o2 then timer.Remove(t) return end

		local f = math.Clamp((CurTime() - start) / dur, 0, 1)
		o.o2[1] = math.min(o.o2[1] or from, from * (1 - f))
		o.o2.regen = 0
		o.o2.curregen = 0
	end)

	scene.timers[#scene.timers + 1] = t
end

local function fire(scene, ev)
	if ev.chance and math.Rand(0, 1) > ev.chance then
		local alt = ev.alt and EV[ev.alt]
		if alt then alt(scene, ev) end
		return
	end

	local f = EV[ev.k]
	if f then f(scene, ev) end
end

local function thud(scene, swing, bone, ev)
	if ev then fire(scene, ev) return end

	local ent = IsValid(scene.vbody) and scene.vbody or scene.victim
	if !IsValid(ent) then return end

	local pos = ent:GetPos() + Vector(0, 0, 45)
	local b = ent:LookupBone("ValveBiped.Bip01_" .. (bone or "Spine2"))
	if b then pos = ent:GetBonePosition(b) or pos end

	local wep = IsValid(scene.killer) and scene.killer:GetActiveWeapon()
	local fam = famOf(scene.name)

	if swing then
		local snd = (IsValid(wep) and validSound(wep.SwingSound)) or "weapons/iceaxe/iceaxe_swing1.wav"
		sound.Play(snd, pos, 68, random(95, 105), 0.7)
		return
	end

	local snd = hitSound(wep, fam)
	-- One positional impact, not the same file layered through sound.Play and
	-- EmitSound at full volume.
	sound.Play(snd, pos, 72, random(92, 108), 0.7)

	if BLADE[fam] then
		sound.Play(FLESH[random(#FLESH)], pos, 68, random(90, 110), 0.6)
	end

	strike(scene, bone or "Spine2", scene.knock and 1.6 or (BLADE[fam] and 1.1 or 1.3))

	wound(scene, bone or "Spine2")
	if scene.knock then knockout(scene) end
end

-- a contact of one of the newer scenes: they carry their own sound track, so
-- only the effects and the injury belong here
local function contact(scene, bone, power)
	strike(scene, bone, power)

	local left = scene.hurtLeft or 55
	local amount = math.min(8 * power, left)
	if amount > 0 then
		scene.hurtLeft = left - amount
		hurt(scene, amount, BLADE[famOf(scene.name)] and DMG_SLASH or DMG_CLUB, bone)
	end
	if !scene.track then sound.Play(hitSound(IsValid(scene.killer) and scene.killer:GetActiveWeapon(), famOf(scene.name)), spot(scene, bone) or vector_origin, 72, random(92, 108), 0.7) end
end

local function loose(rag, on)
	if !IsValid(rag) then return end

	-- ТЫ ЧЕ ОБОСРАЛСЯ ЧТО-ЛИ МУДАК БЛЯТЬ, НАЧАЛЬНИК ОН ОБОСРАЛСЯ
	rag.LootingDisabled = on or nil

	if on then
		rag.MH_Group = rag.MH_Group or rag:GetCollisionGroup()
		rag:SetCollisionGroup(COLLISION_GROUP_WORLD)
	else
		rag:SetCollisionGroup(rag.MH_Group or COLLISION_GROUP_WEAPON)
		rag.MH_Group = nil
	end
end

-- начальник, я обосрался
local function down(ply, pos, ang, dur)
	ply:SetPos(pos)
	ply:SetEyeAngles(ang)
	ply.illbeback = ply.illbeback or 0

	ply.hg_no_fake_until = nil
	ply.MH_HoldUntil = CurTime() + dur -- before going down: nothing is dropped for it
	ply.hgOwnFakeAt = CurTime()
	if !IsValid(ply.FakeRagdoll) then hg.Fake(ply) end
	ply:SetNWFloat("MH_Kill", CurTime() + dur)

	if isfunction(hg.SetFreemove) then
		hg.SetFreemove(ply, false)
	else
		ply:SetMoveType(MOVETYPE_NOCLIP)
	end
	loose(ply.FakeRagdoll, true)

	return ply.FakeRagdoll
end

local function humanoid(ent)
	return IsValid(ent) and ent:IsNPC() and ent:LookupBone("ValveBiped.Bip01_Spine") != nil
end

local function downNPC(npc, pos, ang, dur)
	local rag = ents.Create("prop_ragdoll")
	if !IsValid(rag) then return end

	rag:SetModel(npc:GetModel())
	rag:SetSkin(npc:GetSkin())
	rag:SetPos(pos)
	rag:SetAngles(ang)
	rag:Spawn()

	for i = 0, #rag:GetBodyGroups() - 1 do
		rag:SetBodygroup(i, npc:GetBodygroup(i))
	end

	npc.MH_HoldUntil = CurTime() + dur
	npc:SetNoDraw(true)
	npc:SetSolid(SOLID_NONE)
	npc:SetMoveType(MOVETYPE_NONE)
	npc:AddFlags(FL_NOTARGET)
	if npc.SetSchedule then npc:SetSchedule(SCHED_NONE) end

	loose(rag, true)
	return rag
end

local function animator(pos, ang, seq, rag, model, pose)
	local e = ents.Create("mh_anim")
	e:SetPos(pos)
	e:SetAngles(ang)
	e:Spawn()
	if !e:Play(seq, model) then e:Remove() return end
	if pose then e:BlendFrom(pose) end
	e:Drive(rag)
	return e
end

-- where every bone is right now, so a scene can ease in from it
local function poseOf(ent)
	local src = IsValid(ent.FakeRagdoll) and ent.FakeRagdoll or ent
	local out = {}
	for i = 0, src:GetBoneCount() - 1 do
		local name = src:GetBoneName(i)
		local pos, ang = src:GetBonePosition(i)
		if name and string.StartWith(name, "ValveBiped") and pos and pos:DistToSqr(src:GetPos()) < 14400 then out[name] = { pos, ang } end
	end
	return out
end

local function finish(scene, kill)
	scene.finishing = true

	for _, e in ipairs(scene.anims) do
		if IsValid(e) then e:Remove() end
	end
	if IsValid(scene.nocollide) then scene.nocollide:Remove() end
	if !kill and scene.track then scene.track:Stop() end
	for _, t in ipairs(scene.timers) do timer.Remove(t) end
	for who, s in pairs(live) do
		if s == scene then live[who] = nil end
	end

	local killer = scene.killer
	if IsValid(killer) then
		killer.MH_HoldUntil = nil
		killer:SetNWFloat("MH_Kill", 0)
		loose(scene.kbody, false)

		if killer:Alive() then
			local want, was = scene.ang, killer.LastFakeUp
			hg.FakeUp(killer)

			local t = "mh_face_" .. killer:EntIndex()
			timer.Create(t, 0.05, 40, function()
				if !IsValid(killer) then timer.Remove(t) return end
				if killer.LastFakeUp != was then
					killer:SetEyeAngles(want)
					timer.Remove(t)
				end
			end)
		end
	end

	local victim = scene.victim
	if !IsValid(victim) then return end
	victim.MH_HoldUntil = nil

	if !victim:IsPlayer() then
		loose(scene.vbody, false)
		if !kill then
			if IsValid(scene.vbody) then scene.vbody:Remove() end
			victim:SetNoDraw(false)
			victim:SetSolid(SOLID_BBOX)
			victim:SetMoveType(MOVETYPE_STEP)
			victim:RemoveFlags(FL_NOTARGET)
			return
		end

		local wep = IsValid(killer) and killer:GetActiveWeapon()
		local dmg = DamageInfo()
		dmg:SetAttacker(IsValid(killer) and killer or game.GetWorld())
		dmg:SetInflictor(IsValid(wep) and wep or (IsValid(killer) and killer or game.GetWorld()))
		dmg:SetDamage(1000)
		dmg:SetDamageType(DMG_SLASH)
		dmg:SetDamagePosition(IsValid(scene.vbody) and scene.vbody:GetPos() or victim:GetPos())

		scene.letpass = true
		victim:TakeDamageInfo(dmg)
		scene.letpass = nil

		local own = victim.GetRagdollEntity and victim:GetRagdollEntity()
		if IsValid(own) then own:Remove() end
		if IsValid(victim) then victim:Remove() end
		return
	end

	victim:SetNWFloat("MH_Kill", 0)
	loose(scene.vbody, false)

	if !kill then
		if victim:Alive() then hg.FakeUp(victim) end
		return
	end

	credit(scene)
	local k = MH.Kills[scene.name]
	local body, parts = scene.vbody, k and k.parts
	local blade = BLADE[famOf(scene.name)]

	local function finisher(into)
		if !IsValid(victim) or !victim:Alive() or !IsValid(into) then return end

		local wep = IsValid(killer) and killer:GetActiveWeapon()
		local dmg = DamageInfo()
		dmg:SetAttacker(IsValid(killer) and killer or game.GetWorld())
		dmg:SetInflictor(IsValid(wep) and wep or (IsValid(killer) and killer or game.GetWorld()))
		dmg:SetDamage(blade and 60 or 90)
		dmg:SetDamageType(blade and DMG_SLASH or DMG_CLUB)

		local last = parts and parts[#parts] or "Neck1"
		local b = into:LookupBone("ValveBiped.Bip01_" .. last)
		dmg:SetDamagePosition(b and into:GetBonePosition(b) or into:GetPos())

		scene.letpass = true
		into:TakeDamageInfo(dmg)
		scene.letpass = nil
	end

	local function bleedout()
		if !IsValid(victim) or !victim:Alive() then return end

		local org = victim.organism
		if !org then
			finisher(victim)
			return
		end

		org.blood = 0
		if org.o2 then org.o2[1] = 0 end
		org.otrub = true
	end

	-- an open throat takes its time: nothing else finishes them off for a few seconds
	local slit = scene.slit and victim:Alive() and !(IsValid(body) and body.noHead)
	if slit then
		local wep = IsValid(killer) and killer:GetActiveWeapon()
		ZC_NeckSlash(victim, IsValid(wep) and wep:GetClass() or nil, false, 0.9)
	else
		timer.Simple(0.1, function() finisher(IsValid(body) and body or victim) end)
	end
	if k and k.soft then return end
	local wait = slit and 5 or 0

	timer.Simple(0.4 + wait, bleedout)
	-- without blood the heart and the brain ran on for minutes: an execution ends in death
	timer.Simple(1.5 + wait, function()
		bleedout()
		if IsValid(victim) and victim:Alive() and victim.organism then victim.organism.brain = 1 end
	end)
	local org = victim.organism
	timer.Simple(2.5 + wait, function()
		if IsValid(victim) and victim:Alive() and victim.organism == org and IsValid(victim.FakeRagdoll) then
			credit(scene)
			victim:Kill()
		end
	end)
end

hook.Add("PlayerDeath", "manhunt_kills_dead", function(ply)
	local scene = live[ply]
	if !scene then return end
	-- the one doing it dropped dead: whoever was in their hands is let go
	if scene.killer == ply then
		timer.Simple(0, function() if live[ply] == scene then finish(scene, false) end end)
		return
	end

	timer.Simple(0.05, function()
		if live[ply] != scene then return end

		local ours = scene.victim == ply and scene.vbody or scene.kbody
		local now = isfunction(hg.GetCurrentCharacter) and hg.GetCurrentCharacter(ply)
		if IsValid(now) and IsValid(ours) and now != ours then finish(scene, false) end
	end)
end)

-- spawned again, or the map is being cleaned: nothing may be left holding on
hook.Add("PlayerSpawn", "manhunt_kills_spawn", function(ply)
	local scene = live[ply]
	if scene and IsValid(scene.kbody) and IsValid(scene.vbody)
		and (scene.kbody == ply.FakeRagdoll or scene.vbody == ply.FakeRagdoll) then return end -- getting up counts as a spawn
	if scene then finish(scene, false) end
end)

function MH.StopAll()
	local done = {}
	for _, scene in pairs(live) do done[scene] = true end
	for scene in pairs(done) do finish(scene, false) end
end
hook.Add("PreCleanupMap", "manhunt_kills_clean", function() MH.StopAll() end)
hook.Add("ZB_PreRoundStart", "manhunt_kills_clean", function() MH.StopAll() end)

-- is there floor and air where this one takes them?
local function solid(e) return !(e:IsPlayer() or e:IsRagdoll() or e:IsWeapon() or e:IsNPC()) end
function MH.Fits(killer, name)
	local k = MH.Kills[name]
	if !k or !k.path then return true end
	local base = killer:GetPos()
	local from = base + Vector(0, 0, 38)
	local yaw = Angle(0, killer:EyeAngles().yaw, 0)
	for _, p in ipairs(k.path) do
		local at = Vector(p[1], p[2], 0)
		at:Rotate(yaw)
		local tr = util.TraceHull({ start = from, endpos = from + at, mins = Vector(-9, -9, -9), maxs = Vector(9, 9, 9), mask = MASK_SOLID, filter = solid })
		if tr.Hit then return false end
		tr = util.TraceLine({ start = from + at, endpos = from + at - Vector(0, 0, 62), mask = MASK_SOLID, filter = solid })
		if !tr.Hit then return false end
	end
	return true
end

function MH.Play(killer, victim, name)
	local k = MH.Kills[name]
	if !k then return false, "no such kill: " .. tostring(name) end
	if !IsValid(killer) or !IsValid(victim) then return false, "invalid target" end
	if live[killer] or busy(killer) then return false, "already busy with someone" end
	if live[victim] or busy(victim) then return false, "he is already in an execution" end
	if !isfunction(hg.Fake) then return false, "this gamemode has no hg.Fake" end
	if hg.StaysUp and hg.StaysUp(victim) then return false, "nobody does that to this one" end

	for _, s in pairs(live) do
		if s.victim == victim or s.killer == victim then return false, "he is already in an execution" end
		if s.victim == killer or s.killer == killer then return false, "already busy with someone" end
	end

	local wep = killer:GetActiveWeapon()
	local cost = costOf(killer, wep, k)
	local have = stamina(killer)
	if have and have < cost then return false, "out of breath" end

	local ang = Angle(0, killer:EyeAngles().yaw, 0)
	local pos = killer:GetPos()
	local dur = k.len + 0.5

	-- the newer scenes do not start at their own origin: turn and shift them so
	-- the killer begins where they stand, facing where they look
	local sang, spos, vpos = ang, pos, pos
	if k.m2 then
		sang = Angle(0, ang.yaw - k.yaw, 0)
		local off = Vector(k.at[1], k.at[2], 0)
		off:Rotate(sang)
		spos = pos - off
		vpos = Vector(k.vat[1], k.vat[2], 0)
		vpos:Rotate(sang)
		vpos = spos + vpos
	end
	local kpose, vpose = poseOf(killer), poseOf(victim)

	local kbody = down(killer, pos, ang, dur)
	local vbody = victim:IsPlayer() and down(victim, vpos, ang, dur)
		or downNPC(victim, vpos, ang, dur)
	if !IsValid(kbody) or !IsValid(vbody) then
		-- one of them would not go down: let go of whoever did
		finish({ killer = killer, victim = victim, kbody = kbody, vbody = vbody, anims = {}, timers = {}, name = name, ang = ang }, false)
		return false, "could not put them down"
	end

	local nocollide = constraint.NoCollide(kbody, vbody, 0, 0)
	local ka = animator(spos, sang, name, kbody, k.m2 and MH.MODEL_K or MH.MODEL, kpose)
	local va = animator(spos, sang, k.m2 and name or ("Damage_" .. name), vbody, k.m2 and MH.MODEL_V or MH.MODEL, vpose)

	if !ka or !va then
		if IsValid(nocollide) then nocollide:Remove() end
		if IsValid(ka) then ka:Remove() end
		if IsValid(va) then va:Remove() end
		finish({ killer = killer, victim = victim, kbody = kbody, vbody = vbody, anims = {}, timers = {}, name = name, ang = ang }, false)
		return false, "no sequences in " .. MH.MODEL
	end

	local id = killer:EntIndex()
	local scene = {
		killer = killer, victim = victim,
		kbody = kbody, vbody = vbody,
		anims = { ka, va }, nocollide = nocollide,
		name = name, ang = Angle(0, ang.yaw + (k.turn or 0), 0),
		knock = KNOCK[IsValid(wep) and wep:GetClass() or ""],
		timers = { "mh_hit_" .. id, "mh_end_" .. id }
	}
	live[killer] = scene
	live[victim] = scene
	drain(killer, cost)

	killer:SetNWString("MH_Name", name)
	-- for the camera (client/cl_execution_cam.lua)
	killer:SetNWEntity("MH_With", vbody)
	if victim:IsPlayer() then
		victim:SetNWString("MH_Name", name)
		victim:SetNWEntity("MH_By", kbody)
	end
	killer:SetNWEntity("MH_By", NULL)
	timer.Create(scene.timers[2], k.len, 1, function() finish(scene, true) end)

	if k.m2 then
		local path = "miaushow/manhunt/" .. k.snd .. ".mp3"
		if file.Exists("sound/" .. path, "GAME") then
			scene.track = CreateSound(vbody, path)
			scene.track:SetSoundLevel(72)
			scene.track:PlayEx(0.8, 100)
		end
		local marks, last = {}, 0
		for _, c in ipairs(k.hits) do
			marks[#marks + 1] = { t = c[1], bone = c[2], ev = c[3] }
			last = math.max(last, c[1])
		end
		if k.gib then
			marks[#marks + 1] = { t = k.gib, ev = { k = "gib" } }
			last = math.max(last, k.gib)
		end
		-- a scene without blows (a strangling) goes dark as it ends
		marks[#marks + 1] = { t = last > 0 and math.min(last + 0.05, k.len - 0.1) or k.len - 0.6, ev = { k = "black" } }
		ka:HitsAt(marks, function(_, _, bone, ev)
			if istable(ev) then fire(scene, ev) else contact(scene, bone, ev) end
		end)
		if k.cloth then ka:ClothAt(k.cloth, function() rustle(scene) end) end
		return true
	end

	timer.Create(scene.timers[1], k.hit, 1, function()
		if IsValid(va) then va:Play("Die_" .. name) end
	end)

	local marks = {}
	for i, at in ipairs(k.blows) do
		local bone = k.parts and k.parts[i] or "Spine2"
		marks[#marks + 1] = { t = math.max(at - 0.15, 0.05), swing = true, bone = bone }
		marks[#marks + 1] = { t = at, swing = false, bone = bone }
	end
	local dark = k.blows[#k.blows] or 0
	for _, ev in ipairs(k.events or {}) do
		marks[#marks + 1] = { t = ev.t, ev = ev }
		dark = math.max(dark, ev.till or ev.t)
	end
	marks[#marks + 1] = { t = dark, ev = { k = "black" } }

	ka:HitsAt(marks, function(_, swing, bone, ev) thud(scene, swing, bone, ev) end)
	if k.cloth then ka:ClothAt(k.cloth, function() rustle(scene) end) end

	return true
end

local function pick(ply, want)
	if want and want != "" then
		if MH.Kills[want] then return want end
		for _, n in ipairs(table.GetKeys(MH.Kills)) do
			if string.find(string.lower(n), string.lower(want), 1, true) then return n end
		end
		return nil, "no kill matching " .. want
	end

	local wep = ply:GetActiveWeapon()
	if !IsValid(wep) then return nil, "nothing in your hands" end

	local cls = wep:GetClass()
	local set = {}

	for _, n in ipairs((MH.KillsFor and MH.KillsFor[cls]) or {}) do
		if MH.Kills[n] then set[#set + 1] = n end
	end

	if #set == 0 then
		local fams = MH.ByWeapon[cls]
		if !fams and !(MH.NewFor and MH.NewFor[cls]) then return nil, "you cannot finish anyone with that" end

		for _, fam in ipairs(fams or {}) do
			for n in pairs(MH.Kills) do
				if string.StartWith(n, fam .. "_") then set[#set + 1] = n end
			end
		end
	end
	-- the newer ones for this weapon, where there is room for them
	for _, n in ipairs(MH.NewFor and MH.NewFor[cls] or {}) do
		if MH.Kills[n] and MH.Fits(ply, n) then set[#set + 1] = n end
	end
	if #set == 0 then return nil, "no kills compiled for that weapon" end

	local have = stamina(ply)
	if have then
		local can = {}
		for _, n in ipairs(set) do
			if costOf(ply, wep, MH.Kills[n]) <= have then can[#can + 1] = n end
		end
		if #can == 0 then return nil, "out of breath" end
		set = can
	end

	return set[random(#set)]
end
MH.Pick = pick

local function aimAt(ply)
	local function whois(e)
		if !IsValid(e) then return end
		if !e:IsPlayer() and isfunction(hg.RagdollOwner) then e = hg.RagdollOwner(e) or e end
		if IsValid(e) and e != ply and (e:IsPlayer() or humanoid(e)) then return e end
	end

	local hit = whois(ply:GetEyeTrace().Entity)
	if hit then return hit end

	local eye, aim = ply:EyePos(), ply:GetAimVector()
	local best, dot = nil, 0.75

	for _, e in ipairs(ents.FindInSphere(eye, RANGE)) do
		local who = whois(e)
		if who then
			local d = who:WorldSpaceCenter() - eye
			local len = d:Length()
			if len > 1 and aim:Dot(d / len) > dot then best, dot = who, aim:Dot(d / len) end
		end
	end

	return best
end

-- Exposed for modes (fractured: Hide and Seek seekers, Alt+E).
-- target: optional, already chosen victim (skips aim assist).
function MH.TryKill(ply, want, target)
	if !IsValid(ply) or !ply:Alive() then return end

	-- Manhunt executions are reserved for the Damned skillset, unless a mode allows it
	-- (hook "MH_CanExecute"(ply, target) returning true)
	if not ply.HG_DamnedSkillset and hook.Run("MH_CanExecute", ply, target) ~= true then
		ply:ChatPrint("Only the Damned skillset can execute.")
		return
	end

	if busy(ply) or live[ply] then return end

	target = IsValid(target) and target or aimAt(ply)
	if !IsValid(target) then ply:ChatPrint("aim at a player") return end
	if hook.Run("MH_CanExecute", ply, target) == false then return end

	if busy(target) or live[target] then
		ply:ChatPrint("he is already in an execution")
		return
	end

	local isnpc = humanoid(target)
	if isnpc and !npc_cv:GetBool() then ply:ChatPrint("NPC executions are off") return end
	if target == ply or target:GetPos():Distance(ply:GetPos()) > RANGE then
		ply:ChatPrint("too far")
		return
	end

	-- лежачего не бьют, суки!
	local org = target.organism
	if !target:Alive() or (org and org.otrub) then
		ply:ChatPrint("he is out cold already")
		return
	end

	local behind = ply:GetPos() - target:GetPos()
	behind.z = 0
	if behind:GetNormalized():Dot(Angle(0, target:EyeAngles().yaw, 0):Forward()) > BEHIND then
		ply:ChatPrint("get behind him")
		return
	end

	local name, why = pick(ply, want)
	-- the one that was promised (gone by now: too little room, another weapon)
	if !name and want then name, why = pick(ply) end
	if !name then ply:ChatPrint(why or "no kill") return end

	local ok, err = MH.Play(ply, target, name)
	if !ok then ply:ChatPrint(err) return end
	if debug_cv:GetBool() then ply:ChatPrint(name) end
	return true
end

-- The Damned: Alt + E behind somebody, with a prompt beside them (drawn with the one of the seekers,
-- modes/hideandseek/cl_hideandseek.lua). What is missing is said there too.
local READY, BEHIND_, TAKE_OUT, FIND, BREATH = 1, 2, 3, 4, 5
local REACH = 130

local function usable(cls)
	return (MH.ByWeapon[cls] or MH.KillsFor and MH.KillsFor[cls] or MH.NewFor and MH.NewFor[cls]) and true or false
end

-- whoever they look at and really can see: nobody is given away through a wall
local function damnedTarget(ply)
	local eye, aim = ply:EyePos(), ply:GetAimVector()
	local best, most = nil, 0.8
	for _, v in player.Iterator() do
		if v ~= ply and v:Alive() and not v.isTraitor and not IsValid(v.FakeRagdoll) and not live[v] and not busy(v) then
			local to = v:WorldSpaceCenter() - eye
			local flat = aim:Dot(to:GetNormalized())
			local up = aim:Dot((v:EyePos() - eye):GetNormalized())
			local dot = math.max(flat, up)
			if to:Length() <= REACH and dot > most
				and not util.TraceLine({ start = eye, endpos = v:WorldSpaceCenter(), mask = MASK_SOLID, filter = solid }).Hit then
				best, most = v, dot
			end
		end
	end
	return best
end

local function damnedState(ply, victim)
	local back = ply:GetPos() - victim:GetPos()
	back.z = 0
	local behind = back:GetNormalized():Dot(Angle(0, victim:EyeAngles().yaw, 0):Forward()) <= BEHIND
	local wep = ply:GetActiveWeapon()
	local cls = IsValid(wep) and wep:GetClass() or ""
	if not usable(cls) then
		ply.mhPlan = nil
		if not behind then return end -- (not for everybody they walk past)
		for _, w in ipairs(ply:GetWeapons()) do if usable(w:GetClass()) then return TAKE_OUT, "" end end
		return FIND, ""
	end
	if not behind then return BEHIND_, "" end
	if not ply.mhPlan or ply.mhPlanFor ~= cls .. victim:EntIndex() or not MH.Fits(ply, ply.mhPlan) then
		ply.mhPlan, ply.mhPlanFor = pick(ply), cls .. victim:EntIndex()
	end
	local k = ply.mhPlan and MH.Kills[ply.mhPlan]
	if not k then return BREATH, "" end
	return READY, k.title or MH.Titles and MH.Titles[ply.mhPlan] or ""
end

hook.Add("PlayerPostThink", "manhunt_kills_damned", function(ply)
	if not ply.HG_DamnedSkillset and not ply.mhTold then return end
	if (ply.mhScan or 0) > CurTime() then return end
	ply.mhScan = CurTime() + 0.1
	local victim, state, title
	if ply.HG_DamnedSkillset and ply:Alive() and not IsValid(ply.FakeRagdoll) and not live[ply] and not busy(ply) then
		victim = damnedTarget(ply)
		if victim then state, title = damnedState(ply, victim) end
	end
	local key = state and (victim:EntIndex() .. " " .. state .. " " .. title) or nil
	if key == ply.mhTold then return end
	ply.mhTold = key
	net.Start("mh_damned")
	net.WriteUInt(state or 0, 3)
	if state then net.WriteEntity(victim) net.WriteString(title) end
	net.Send(ply)
end)

hook.Add("KeyPress", "manhunt_kills_damned", function(ply, key)
	if key ~= IN_USE or not ply.HG_DamnedSkillset or not ply:KeyDown(IN_WALK) or not ply:Alive() or IsValid(ply.FakeRagdoll) then return end
	if (ply.mhNext or 0) > CurTime() then return end
	local victim = damnedTarget(ply)
	if not victim then return end
	ply.mhNext = CurTime() + 0.5
	-- (the prompt says what is missing)
	if damnedState(ply, victim) == READY and MH.TryKill(ply, ply.mhPlan, victim) then ply.mhPlan = nil end
end)

concommand.Add("mh_kill", function(ply, _, args)
	MH.TryKill(ply, args[1])
end)

concommand.Add("mh_kill_list", function(ply)
	for _, n in ipairs(table.GetKeys(MH.Kills)) do
		if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, n) else print(n) end
	end
end)

hook.Add("Initialize", "manhunt_kills_check", function()
	if !file.Exists(MH.MODEL, "GAME") then
		ErrorNoHalt("[manhunt] missing " .. MH.MODEL .. " - addon is not mounted, check the models folder\n")
	end
end)

hook.Add("PlayerDisconnected", "manhunt_kills_cleanup", function(ply)
	for who, scene in pairs(live) do
		if who == ply or scene.victim == ply or scene.killer == ply then finish(scene, false) end
	end
end)
