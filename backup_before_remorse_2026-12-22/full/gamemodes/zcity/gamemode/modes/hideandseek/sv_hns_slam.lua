local MODE = MODE

-- ============================================================================
-- Executions on a hider who is on the floor (fake ragdoll) and still alive:
-- a wrestling move that ends in their death. No weapon and no angle needed.
--   giant swing: the seeker stands at their feet and there is room to turn
--   powerbomb:   everywhere else, hauled up off the floor and driven down
-- The animations are the WWE ones (sv_matchup_base.lua, wwe_ragdoll_anim).
-- Times below are seconds into the animation.
-- ============================================================================

local MOVES = {
	giantswing = {
		attacker = "giantswing_zero", victim = "giantswing_one",
		start = 1.15,				-- they already lie there, legs in the seeker's hands
		hit = 4.35, up = 4.95,		-- head meets the floor / the seeker is free again
		flip = 180,					-- this animation faces backwards
		at = Vector(18, 1, 0),		-- where the victim's pelvis is at the start
		whoosh = { 2.0, 2.7, 3.35, 3.95 },
	},
	powerbomb = {
		attacker = "powerbomb_zero", victim = "powerbomb_one",
		start = 0, hit = 2.78, up = 4.7,
		flip = 0,
		at = Vector(26, -1, 0),
		whoosh = { 0.5, 2.5 },
	},
}
local BLEND = 0.45 -- the bodies ease into the first pose instead of snapping
local HANDS = "weapon_hands_sh"

util.AddNetworkString("mh_black")

local scenes = MODE.HNSSlams or {}
MODE.HNSSlams = scenes

local function SceneOf(ply)
	for _, s in pairs(scenes) do
		if s.killer == ply or s.victim == ply then return s end
	end
end

local function Solid(e)
	return not (e:IsPlayer() or e:IsRagdoll() or e:IsWeapon())
end

-- on the floor, alive, not already in someone's hands
function MODE.HNSDowned(ply)
	if not IsValid(ply) or not ply:Alive() or ply:InVehicle() then return false end
	return IsValid(ply.FakeRagdoll)
end

local function BonePos(ent, name)
	local b = ent:LookupBone("ValveBiped.Bip01_" .. name)
	return b and ent:GetBonePosition(b) or ent:WorldSpaceCenter()
end

-- room to swing a body around, and to let go of it forwards
local function RoomToSwing(centre, dir)
	local mins, maxs = Vector(-8, -8, -8), Vector(8, 8, 8)
	for i = 0, 7 do
		local d = Angle(0, i * 45, 0):Forward()
		local tr = util.TraceHull({ start = centre, endpos = centre + d * 85, mins = mins, maxs = maxs, mask = MASK_SOLID, filter = Solid })
		if tr.Hit then return false end
	end
	local tr = util.TraceHull({ start = centre, endpos = centre + dir * 140, mins = mins, maxs = maxs, mask = MASK_SOLID, filter = Solid })
	return not tr.Hit
end

local function Hold(ply, sec)
	ply.hnsSlamUntil = CurTime() + sec
	-- the Manhunt hold: no input, no getting up, no looting, no prompt
	ply.MH_HoldUntil = CurTime() + sec
	ply:SetNWFloat("MH_Kill", CurTime() + sec)
end

local function Free(ply, rag)
	if IsValid(rag) then
		if IsValid(rag.AnimModule) then rag.AnimModule:Remove() end
		rag.AnimModule = nil
		rag.LootingDisabled = nil
	end
	if not IsValid(ply) then return end
	ply.hnsSlamUntil, ply.MH_HoldUntil, ply.WWE_HoldDownUntil = nil, nil, nil
	ply:SetNWFloat("MH_Kill", 0)
	ply:SetNWFloat("WWE_AnimUntil", 0)
end

local function FreeKiller(s)
	if s.killerFree then return end
	s.killerFree = true
	local killer, yaw, wep = s.killer, s.yaw, s.wep
	Free(killer, s.krag)
	if not IsValid(killer) or not killer:Alive() or killer.FakeRagdoll ~= s.krag then return end

	local was = killer.LastFakeUp
	hg.FakeUp(killer, true)
	local t = "hns_slam_face_" .. killer:EntIndex()
	timer.Create(t, 0.05, 40, function()
		if not IsValid(killer) or not killer:Alive() then timer.Remove(t) return end
		if killer.LastFakeUp == was and IsValid(killer.FakeRagdoll) then
			-- still down after a second: up without the animation
			if timer.RepsLeft(t) == 20 then hg.FakeUp(killer, true, true) end
			return
		end
		killer:SetEyeAngles(Angle(0, yaw, 0))
		if wep and killer:HasWeapon(wep) then killer:SelectWeapon(wep) end
		timer.Remove(t)
	end)
end

local function Drop(s)
	scenes[s.id] = nil
	for _, t in ipairs(s.timers) do timer.Remove(t) end
	if IsValid(s.nocollide) then s.nocollide:Remove() end
	FreeKiller(s)
end

-- called off: the victim lives and can get up again
local function Abort(s)
	if not s.landed then Free(s.victim, s.vrag) end
	Drop(s)
end

-- the seeker gets the kill, whoever hurt the hider before
local function Credit(killer, victim)
	if not zb.HarmDone or not IsValid(killer) then return end
	local harm = zb.HarmDone[victim] or {}
	zb.HarmDone[victim] = harm
	local most = 0
	for p, amt in pairs(harm) do
		if p ~= killer and p ~= victim then most = math.max(most, amt) end
	end
	harm[killer] = math.max(harm[killer] or 0, most + 1)
end

local function Finish(killer, victim, rag, life)
	local function Still() return IsValid(victim) and victim:Alive() and victim.hnsSlamLife == life end
	if not Still() then return end
	Credit(killer, victim)

	local into = IsValid(rag) and rag or victim
	local dmg = DamageInfo()
	dmg:SetAttacker(IsValid(killer) and killer or game.GetWorld())
	dmg:SetInflictor(IsValid(killer) and killer or game.GetWorld())
	dmg:SetDamage(90)
	dmg:SetDamageType(DMG_CLUB)
	dmg:SetDamagePosition(BonePos(into, "Head1"))
	into:TakeDamageInfo(dmg)

	local function Out()
		if not Still() then return end
		local org = victim.organism
		if not org then return end
		org.spine1 = 1 -- neck
		org.otrub = true
		org.blood = 0
		if org.o2 then org.o2[1] = 0 end
	end
	Out()
	timer.Simple(0.4, Out)
	-- nobody walks away from this
	timer.Simple(1.2, function()
		if Still() then
			Credit(killer, victim)
			victim:Kill()
		end
	end)
end

local function Land(s)
	if s.landed or not IsValid(s.victim) then return end
	s.landed = true
	local killer, victim, rag = s.killer, s.victim, s.vrag
	Free(victim, rag)
	-- the round ended during the move: it no longer counts
	if not MODE.HNSActive() then return end

	local body = IsValid(rag) and rag or victim
	if not IsValid(body) then return end
	local pos = BonePos(body, "Head1")
	sound.Play("physics/body/body_medium_break" .. math.random(2, 3) .. ".wav", pos, 80, math.random(88, 98), 1)
	sound.Play("physics/body/body_medium_impact_hard" .. math.random(1, 6) .. ".wav", pos, 80, math.random(80, 90), 1)
	sound.Play("bones/bone7.mp3", pos, 74, math.random(94, 102), 0.7)
	util.ScreenShake(pos, 9, 40, 0.6, 420)
	local ed = EffectData()
	ed:SetOrigin(pos)
	ed:SetScale(6)
	ed:SetFlags(3)
	util.Effect("BloodImpact", ed)
	util.Decal("Blood", pos + Vector(0, 0, 8), pos - Vector(0, 0, 40), body)

	if not victim:Alive() then return end
	net.Start("mh_black")
		net.WriteFloat(2.5)
	net.Send(victim)
	Finish(killer, victim, rag, s.life)
end

-- true when the move started
function MODE:HNSSlam(killer, victim, want)
	if not WWE or not WWE.RagdollDown or not MODE.HNSDowned(victim) then return false end
	if not killer:Alive() or not WWE.IsStanding(killer) or killer:InVehicle() then return false end
	if SceneOf(killer) or SceneOf(victim) or (victim.MH_HoldUntil or 0) > CurTime() then return false end

	local vrag = victim.FakeRagdoll
	local pelvis = BonePos(vrag, "Pelvis")
	local floor = util.TraceLine({ start = pelvis + Vector(0, 0, 8), endpos = pelvis - Vector(0, 0, 60), mask = MASK_SOLID, filter = Solid })
	if not floor.Hit or floor.StartSolid then return false end -- still falling

	local dir = pelvis - killer:GetPos()
	dir.z = 0
	if dir:Length() < 8 then dir = Angle(0, killer:EyeAngles().yaw, 0):Forward() end
	dir:Normalize()

	local name = MOVES[want or ""] and want
	if not name then
		local body = BonePos(vrag, "Head1") - pelvis
		body.z = 0
		local atFeet = body:GetNormalized():Dot(dir) > 0.2
		name = atFeet and RoomToSwing(floor.HitPos - dir * 14 + Vector(0, 0, 36), dir) and "giantswing" or "powerbomb"
	end
	local move = MOVES[name]

	local _, aDur = WWE.GetSequence(killer, move.attacker)
	local _, vDur = WWE.GetSequence(victim, move.victim)
	if aDur <= 0 or vDur <= 0 then
		print("[hideandseek] " .. name .. ": animation missing on " .. killer:GetModel() .. " or " .. victim:GetModel())
		return false
	end

	-- a choke holds the head and would fight the animation: let go first
	if (vrag.StrangleLocked or vrag.Strangler) and hg.BreakChoke then hg.BreakChoke(vrag) end

	local yaw = dir:Angle().yaw
	local ang = Angle(0, yaw + move.flip, 0)
	local at = Vector(move.at.x, move.at.y, 0)
	at:Rotate(ang)
	local origin = floor.HitPos - at + Vector(0, 0, 1)

	local cur = killer:GetActiveWeapon()
	local wep = IsValid(cur) and cur:GetClass() or nil
	if wep ~= HANDS and killer:HasWeapon(HANDS) then killer:SelectWeapon(HANDS) else wep = nil end

	local function Down(ply, seq, dur)
		ply.WWE_HoldDownUntil = nil
		return WWE.RagdollDown(ply, ply:GetModel(), seq, dur - move.start, {
			pos = origin, angles = ang, cycleEnd = 1, startAt = move.start, blend = BLEND,
		})
	end
	local krag = Down(killer, move.attacker, aDur)
	local vragNow = IsValid(krag) and Down(victim, move.victim, vDur)

	local id = killer:EntIndex()
	local s = {
		id = id, killer = killer, victim = victim, krag = krag, vrag = vragNow or vrag,
		yaw = yaw, wep = wep, timers = { "hns_slam_hit_" .. id, "hns_slam_end_" .. id },
	}
	if not IsValid(krag) or not IsValid(vragNow) then
		Abort(s)
		return false
	end

	victim.hnsSlamLife = (victim.hnsSlamLife or 0) + 1
	s.life = victim.hnsSlamLife
	scenes[id] = s

	local hit, up = move.hit - move.start, move.up - move.start
	Hold(killer, up + 0.2)
	Hold(victim, hit + 0.5)
	krag.LootingDisabled, vragNow.LootingDisabled = true, true
	s.nocollide = constraint.NoCollide(krag, vragNow, 0, 0)

	timer.Create(s.timers[1], hit, 1, function() Land(s) end)
	timer.Create(s.timers[2], up, 1, function()
		Land(s)
		Drop(s)
	end)

	sound.Play("physics/body/body_medium_impact_soft" .. math.random(1, 7) .. ".wav", pelvis, 70, 95, 0.8)
	for i, t in ipairs(move.whoosh) do
		local n = "hns_slam_air" .. i .. "_" .. id
		s.timers[#s.timers + 1] = n
		timer.Create(n, math.max(t - move.start, 0.05), 1, function()
			if IsValid(vragNow) then sound.Play("weapons/iceaxe/iceaxe_swing1.wav", vragNow:GetPos(), 72, math.random(62, 74), 0.8) end
		end)
	end
	print("[hideandseek] floor execution: " .. name)
	return true
end

-- bare hands choke a downed player with ALT + E, the same keys: for seekers those
-- keys only ever execute, and nobody chokes someone who is in a move
hook.Add("HG_CanChoke", "HNS_Slam", function(ply, victim)
	if not MODE.HNSActive() then return end
	if ply.hnsSeeker or SceneOf(ply) or SceneOf(victim) then return false end
end)

-- the seeker dies, leaves or respawns, or the victim leaves: called off. A
-- victim who dies during the move just goes through the rest of it as a body.
local function Gone(ply)
	local s = SceneOf(ply)
	if not s then return end
	-- leaving or already in a new life: nothing to stand up
	if s.killer == ply then
		s.killerFree = true
		Free(ply, s.krag)
	end
	Abort(s)
end
hook.Add("PlayerDisconnected", "HNS_Slam", Gone)
hook.Add("PlayerSpawn", "HNS_Slam", function(ply)
	-- standing up out of a fake body can respawn the player: only a real
	-- new life counts, and that one has no fake body
	ply.hnsSlamLife = (ply.hnsSlamLife or 0) + (OverrideSpawn and 0 or 1)
	if not OverrideSpawn then Gone(ply) end
end)
hook.Add("PlayerDeath", "HNS_Slam", function(ply)
	local s = SceneOf(ply)
	if s and s.killer == ply then Abort(s) end
end)

-- when no wrestling move can start (too tight, on a slope, still sliding, the
-- animation is missing...): a plain finishing stomp
function MODE:HNSStomp(killer, victim)
	if not MODE.HNSDowned(victim) or not killer:Alive() or IsValid(killer.FakeRagdoll) then return false end
	if SceneOf(killer) or SceneOf(victim) or (victim.MH_HoldUntil or 0) > CurTime() then return false end
	local rag, life = victim.FakeRagdoll, victim.hnsSlamLife
	killer:ViewPunch(Angle(-8, 0, 0))
	killer:DoAnimationEvent(ACT_GMOD_GESTURE_MELEE_SHOVE_1HAND)
	sound.Play("weapons/slam/throw.wav", killer:GetPos(), 70, 80, 1)
	timer.Simple(0.35, function()
		if not IsValid(killer) or not killer:Alive() then return end
		Land({ killer = killer, victim = victim, vrag = rag, life = life })
	end)
	return true
end

-- hns_slam [giantswing|powerbomb]: puts the hider you look at on the floor and
-- runs the move on them (admin, during a Hide and Seek round, as a seeker)
concommand.Add("hns_slam", function(ply, _, args)
	if not IsValid(ply) or not ply:IsAdmin() then return end
	if not MODE.HNSActive() or not ply.hnsSeeker then ply:ChatPrint("Only as a seeker in a running Hide and Seek round.") return end
	local victim = MODE.HNSExecTarget(ply, 200)
	if not IsValid(victim) then ply:ChatPrint("Look at a hider.") return end
	local fresh = not IsValid(victim.FakeRagdoll)
	if fresh then hg.Fake(victim) end
	timer.Simple(fresh and 1.2 or 0, function()
		if not IsValid(ply) or not IsValid(victim) then return end
		if MODE:HNSSlam(ply, victim, args[1]) then
			victim.hnsExecBy, victim.hnsExecAt = ply, CurTime()
		else
			ply:ChatPrint("The move could not start, see the server console.")
		end
	end)
end)
