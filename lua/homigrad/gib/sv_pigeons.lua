-- Pigeons. A flock comes down out of the sky, takes one person by the arms and legs,
-- carries them up and takes them apart: both arms and both legs first, then the head. What is
-- left is dropped; they go after it, take it up again and whirl it about in the air until it
-- has come down in pieces.
-- The birds themselves are only drawn (cl_pigeons.lua):
-- one message starts them, a tiny one goes out for every tug, nothing else is sent.
-- Used by Homicide Fractured (autorun/sh_frac_chaos.lua), the F6 menu and the ULX vote.
--
-- hg.Pigeons(ply, by)       by: who gets the kill (optional)
-- pigeons_test [name]       admins

hg = hg or {}
util.AddNetworkString("hg_pigeons")

local LIST = {}
hg.PigeonList = LIST
local MOST = 3 -- people at once
local GRAB, UP = 2.4, 2.0 -- they are on you; you are up there
local EAT = 2.4 -- how long they leave it on the floor
local FLY = 10 -- and how long it lasts up there

-- which limb hangs on which bones; the second row of numbers is where it is pulled to
-- (right, forward, up from the chest)
local PARTS = {
	{ limb = "larm", bone = "L_Hand", also = "L_Forearm", at = Vector(-27, 4, 15) },
	{ limb = "rarm", bone = "R_Hand", also = "R_Forearm", at = Vector(27, 4, 15) },
	{ limb = "lleg", bone = "L_Foot", also = "L_Calf", at = Vector(-19, 0, -30) },
	{ limb = "rleg", bone = "R_Foot", also = "R_Calf", at = Vector(19, 0, -30) },
}

local function Have(list)
	local out = {}
	for _, p in ipairs(list) do if file.Exists("sound/" .. p, "GAME") then out[#out + 1] = p end end
	return out
end
-- (no hallucination/lurker_scream.wav: that file has a loop in it and never ends by itself)
local GHOSTS = Have({
	"ambient/creatures/town_moan1.wav", "ambient/creatures/town_child_scream1.wav", "ambient/creatures/town_zombie_call1.wav",
	"ambient/creatures/town_scared_sob1.wav", "ambient/creatures/town_scared_sob2.wav", "ambient/creatures/town_muffled_cry1.wav",
	"npc/stalker/stalker_scream1.wav", "npc/stalker/stalker_scream2.wav", "npc/stalker/stalker_scream3.wav", "npc/stalker/go_alert2a.wav",
	"ambient/levels/citadel/strange_talk3.wav", "ambient/levels/citadel/strange_talk8.wav", "hallucination/scream1.wav",
	"ambient/voices/squeal1.wav", "npc/crow/pain1.wav", "npc/crow/die2.wav",
})

-- every cry is written down, so that none is left over when the flock is gone
local function Cry(s, rag, snd, level, pitch, vol, chan)
	if not snd then return end
	s.cries = s.cries or {}
	s.cries[rag] = s.cries[rag] or {}
	s.cries[rag][snd] = true
	rag:EmitSound(snd, level, pitch, vol, chan)
end
local function Quiet(s)
	for rag, list in pairs(s.cries or {}) do
		if IsValid(rag) then for snd in pairs(list) do rag:StopSound(snd) end end
	end
	s.cries = nil
end

local TELL = { start = 0, peck = 1, tug = 2, torn = 3, stop = 4, eat = 5, lift = 6 }
local function Tell(s, what, n)
	net.Start("hg_pigeons", what == "peck")
	net.WriteUInt(TELL[what], 3)
	net.WriteUInt(s.id, 8)
	if what == "start" then
		net.WriteEntity(s.ply)
		net.WriteFloat(s.at)
		net.WriteVector(s.hold)
	else
		net.WriteUInt(n or 0, 3)
		if what == "eat" then net.WriteEntity(s.rag) end
	end
	-- (whoever has walked off has to hear of the end as well)
	if what == "stop" then net.Broadcast() return end
	net.SendPVS(s.hold)
end

-- their body, before and after they have died in the air
local function Body(s)
	local ply = s.ply
	if IsValid(ply) and not s.newLife then
		local rag = ply.FakeRagdoll
		if not IsValid(rag) and not ply:Alive() then rag = ply:GetNWEntity("RagdollDeath") end
		if IsValid(rag) then s.rag = rag end
	end
	return IsValid(s.rag) and s.rag or nil
end

local function Phys(rag, name)
	local b = rag:LookupBone("ValveBiped.Bip01_" .. name)
	local n = b and rag:TranslateBoneToPhysBone(b)
	local p = n and n >= 0 and rag:GetPhysicsObjectNum(n)
	return IsValid(p) and p or nil
end

-- (somebody who came back to life meanwhile is left alone: the old body may still share theirs)
local function Own(s, rag)
	local org = IsValid(rag) and rag.organism or nil
	if org and s.newLife and IsValid(s.ply) and org == s.ply.organism then return end
	return org
end
local function Org(s, rag)
	return IsValid(s.ply) and not s.newLife and s.ply:Alive() and s.ply.organism or Own(s, rag) or IsValid(s.ply) and not s.newLife and s.ply.organism or nil
end

local function Blood(pos, dir, scale)
	local fx = EffectData()
	fx:SetOrigin(pos)
	fx:SetNormal(dir)
	fx:SetScale(scale)
	fx:SetMagnitude(1)
	util.Effect("BloodImpact", fx, true, true)
end

local PECKED = { "Head1", "Spine2", "Spine", "Pelvis", "L_UpperArm", "R_UpperArm", "L_Thigh", "R_Thigh" }
local function Peck(s, rag, hard)
	local name = PECKED[math.random(#PECKED)]
	local p = Phys(rag, name)
	if not p then return end
	local dir = VectorRand():GetNormalized()
	p:AddVelocity(dir * (hard and 260 or 130))
	p:AddAngleVelocity(VectorRand() * (hard and 420 or 180))
	Blood(p:GetPos() + dir * 4, dir, hard and 1.6 or 0.8)
	Cry(s, rag, GHOSTS[math.random(#GHOSTS)], 78, math.random(65, 150), 0.65, CHAN_AUTO)
	sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", p:GetPos(), 78, math.random(95, 130), 0.8)
	local org = Org(s, rag)
	if org and org.wounds and IsValid(org.owner) then
		pcall(hg.organism.AddWoundManual, org.owner, hard and 22 or 9, VectorRand(-2, 2), Angle(), "ValveBiped.Bip01_" .. name, CurTime())
		org.painadd = (org.painadd or 0) + (hard and 14 or 7)
		org.fearadd = (org.fearadd or 0) + 0.3
	end
	Tell(s, "peck", math.random(0, 4))
end

local function Scream(s, rag, now)
	local ply = s.ply
	if s.newLife or not IsValid(ply) or not ply:Alive() or now < s.nextScream then return end
	s.nextScream = now + math.Rand(1.1, 1.9)
	Cry(s, rag, "zcitysnd/" .. (ThatPlyIsFemale(ply) and "female" or "male") .. "/burn/death_burn" .. math.random(10) .. ".mp3", 88, hg.VoicePitch and hg.VoicePitch(ply) or 100, 1, CHAN_VOICE)
end

local function Tear(s, rag, n)
	local part = PARTS[n]
	local org = Org(s, rag)
	if not org or org[part.limb .. "amputated"] then return end
	local p = Phys(rag, part.also) or Phys(rag, part.bone)
	local at = p and p:GetPos() or rag:WorldSpaceCenter()
	local ok, err = pcall(hg.organism.AmputateLimb, org, part.limb)
	if not ok then ErrorNoHalt("[pigeons] " .. tostring(err) .. "\n") end
	local out = (at - rag:WorldSpaceCenter()):GetNormalized()
	if hg.BloodMist then hg.BloodMist(NULL, at, out, 22, false, 4) end
	for i = 1, 5 do Blood(at + VectorRand() * 5, (out + VectorRand() * 0.5):GetNormalized(), math.Rand(1.2, 2.4)) end
	sound.Play("physics/flesh/flesh_bloody_break.wav", at, 95, math.random(80, 105), 1)
	sound.Play("bones/bone" .. math.random(8) .. ".mp3", at, 90, math.random(80, 105), 1)
	Cry(s, rag, GHOSTS[math.random(#GHOSTS)], 88, math.random(60, 85), 1, CHAN_AUTO)
	-- what was pulling on it lets the rest swing away
	local chest = Phys(rag, "Spine2")
	if chest then chest:AddVelocity(out * -210) chest:AddAngleVelocity(VectorRand() * 350) end
	s.gone[n] = true
	s.nextScream = 0
	Tell(s, "torn", n)
end

-- the head: pulled off whole (who carries it away: cl_pigeons.lua)
local HEAD = 5
local function Behead(s, rag)
	local bone = rag:LookupBone("ValveBiped.Bip01_Head1")
	if not bone or rag.noHead then return end
	local at = rag:GetBonePosition(bone) or rag:WorldSpaceCenter()
	-- (the birds take it from where it is now)
	Tell(s, "torn", HEAD)
	local ply = s.ply
	local org = Org(s, rag)
	if org then org.headOpened = true end
	if IsValid(ply) and not s.newLife and ply:Alive() then ply:Kill() end
	rag.hgHeadCut, rag.hgHeadWhole = true, true
	Gib_Input(rag, bone, Vector(0, 0, 400))
	rag.headexploded = true
	org = Own(s, rag) or org
	if org then
		org.headamputated = true
		if IsValid(org.owner) then
			org.owner.fullsend = true
			hg.send_bareinfo(org)
		end
	end
	hook.Run("hg_head_amputated", rag, Own(s, rag))
	if hg.BloodMist then hg.BloodMist(NULL, at, Vector(0, 0, 1), 26, false, 4) end
	for i = 1, 8 do Blood(at + VectorRand() * 4, (Vector(0, 0, 1) + VectorRand() * 0.6):GetNormalized(), math.Rand(1.4, 2.6)) end
	sound.Play("physics/flesh/flesh_bloody_break.wav", at, 95, 74, 1)
	sound.Play("bones/bone" .. math.random(8) .. ".mp3", at, 95, 70, 1)
	Cry(s, rag, GHOSTS[math.random(#GHOSTS)], 90, 60, 1, CHAN_AUTO)
	local chest = Phys(rag, "Spine2")
	if chest then chest:AddVelocity(Vector(0, 0, -160)) chest:AddAngleVelocity(VectorRand() * 420) end
end

---------------------------------------------------------------------------
-- the second flight: they take the rest up once more, whirl it about and rip it to pieces,
-- which come down all over the place
---------------------------------------------------------------------------
local BITS = {}
for i = 1, 3 do BITS[i] = "models/mosi/fnv/props/gore/meatbit0" .. i .. ".mdl" util.PrecacheModel(BITS[i]) end
local GUTS = {}
for _, mdl in ipairs({ "models/noob_dev2323/gib/intestine.mdl", "models/mosi/fnv/props/gore/goreintestine.mdl" }) do
	if file.Exists(mdl, "GAME") then GUTS[#GUTS + 1] = mdl util.PrecacheModel(mdl) end
end

local function Splat(ent, data)
	if not IsValid(ent) or data.Speed < 70 or (ent.hgSplatAt or 0) > CurTime() then return end
	ent.hgSplatAt = CurTime() + 0.25
	ent:EmitSound("zcitysnd/player/footsteps/flesh" .. math.random(10) .. ".wav", 72, math.random(80, 110), 0.75)
	if data.HitWorld ~= false then util.Decal("Blood", data.HitPos - data.HitNormal, data.HitPos + data.HitNormal) end
end

-- size: how big it is to be (its radius), whatever the model is
local function Piece(mdl, at, vel, size, trail)
	if not mdl then return end
	local bit = ents.Create("prop_physics")
	if not IsValid(bit) then return end
	bit:SetModel(mdl)
	bit:SetPos(at)
	bit:SetAngles(AngleRand())
	bit:SetModelScale(math.Clamp(size / math.max(bit:GetModelRadius() or 1, 0.3), 0.2, 6))
	bit:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	bit:Spawn()
	local phys = bit:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetMaterial("flesh")
		phys:SetVelocity(vel)
		phys:AddAngleVelocity(VectorRand() * 500)
	end
	bit:AddCallback("PhysicsCollide", Splat)
	if trail and hg.MakeGibBloodTrail then hg.MakeGibBloodTrail(bit) end
	-- (these stay a good while, the others of a fight are gone sooner)
	if hg.TrackGib then hg.TrackGib(bit, 8) end
	return bit
end

local function Rain(at, vel, count, guts, power)
	for i = 1, hg.GibCount and hg.GibCount(count) or count do
		Piece(BITS[math.random(#BITS)], at + VectorRand() * 5, vel * 0.35 + VectorRand() * power, math.Rand(1.2, 3), i % 2 == 1)
	end
	for i = 1, hg.GibCount and hg.GibCount(guts) or guts do
		Piece(GUTS[math.random(math.max(#GUTS, 1))], at + VectorRand() * 4, vel * 0.3 + VectorRand() * power * 0.7, math.Rand(7, 11), true)
	end
end

local function Gush(at, count, mist)
	for i = 1, count do Blood(at + VectorRand() * 6, VectorRand():GetNormalized(), math.Rand(1.4, 3)) end
	if mist and hg.BloodMist then hg.BloodMist(NULL, at, VectorRand(), mist, false, 4) end
end

-- what is still on it after the arms, the legs and the head; the number is its place in
-- hgTorn (cl_pigeons.lua leaves it out of the body from then on)
local REST = { "L_UpperArm", "R_UpperArm", "L_Thigh", "R_Thigh", "Pelvis" }
local TRUNK = 5
local function RipOff(s, rag, n)
	local b = rag:LookupBone("ValveBiped.Bip01_" .. REST[n])
	local at = b and rag:GetBonePosition(b) or rag:WorldSpaceCenter()
	s.torn = bit.bor(s.torn or 0, bit.lshift(1, n - 1))
	rag:SetNWInt("hgTorn", s.torn)
	local vel = rag:GetVelocity()
	if n == TRUNK then
		if IsValid(rag.StomachGoreEnt) then rag.StomachGoreEnt:Remove() end
		Rain(at, vel, 8, 4, 190)
		Gush(at, 12, 31)
	else
		Rain(at, vel, 4, 0, 170)
		Gush(at, 7, 24)
	end
	sound.Play("physics/flesh/flesh_bloody_break.wav", at, 95, math.random(70, 100), 1)
	sound.Play("bones/bone" .. math.random(8) .. ".mp3", at, 92, math.random(75, 105), 1)
	Cry(s, rag, GHOSTS[math.random(#GHOSTS)], 88, math.random(55, 90), 1, CHAN_AUTO)
	local chest = Phys(rag, "Spine2")
	if chest then chest:AddVelocity(VectorRand() * 420) chest:AddAngleVelocity(VectorRand() * 900) end
end

-- the last of it bursts in the air. The things it carried come down with one of the pieces
local function Burst(rag)
	local at, vel = rag:WorldSpaceCenter(), rag:GetVelocity()
	Rain(at, vel, 16, 4, 260)
	Gush(at, 16, 31)
	for i = 1, 3 do if hg.BloodMist then hg.BloodMist(NULL, at + VectorRand() * 14, VectorRand(), 28, false, 4) end end
	local main = Piece(BITS[math.random(#BITS)], at, vel * 0.2, 3.2, true)
	if IsValid(main) and hg.MoveBodyItems then hg.MoveBodyItems(main, rag) end
	sound.Play("physics/flesh/flesh_bloody_break.wav", at, 100, 62, 1)
	sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", at, 95, 70, 1)
	sound.Play("bones/bone" .. math.random(8) .. ".mp3", at, 95, 65, 1)
	-- (it stays for whoever watches it as the dead, unseen: like in sv_implode.lua)
	if IsValid(rag.StomachGoreEnt) then rag.StomachGoreEnt:Remove() end
	rag.mapGibbed = true
	for _, c in ipairs(rag:GetChildren()) do c:SetNoDraw(true) end
	rag:SetNoDraw(true)
	rag:DrawShadow(false)
	rag:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then phys:EnableMotion(false) end
	end
	SafeRemoveEntityDelayed(rag, 14)
end

-- up again: as high as there is room, and how far out it can go to every side
local AROUND = 12
local function Lift(s, rag, now)
	local from = rag:WorldSpaceCenter()
	local mins, maxs = Vector(-12, -12, -8), Vector(12, 12, 8)
	local tr = util.TraceHull({ start = from, endpos = from + Vector(0, 0, 230), mins = mins, maxs = maxs, mask = MASK_SOLID_BRUSHONLY })
	local high = from + Vector(0, 0, math.max(tr.Fraction * 230 - 50, 8))
	s.room = {}
	for i = 1, AROUND do
		local out = Angle(0, (i - 1) * 360 / AROUND, 0):Forward()
		s.room[i] = math.max(util.TraceHull({ start = high, endpos = high + out * 130, mins = mins, maxs = maxs, mask = MASK_SOLID_BRUSHONLY }).Fraction * 130 - 20, 0)
	end
	s.fly, s.eat, s.from, s.high, s.hold = now, nil, from, high, high
	s.round, s.way, s.nextTurn, s.nextPeck = math.Rand(0, 6), 1, now + 2, now + 0.3
	s.swing = math.min(30, (high.z - from.z) * 0.4)
	s.order = { 1, 2, 3, 4 }
	for i = 4, 2, -1 do local j = math.random(i) s.order[i], s.order[j] = s.order[j], s.order[i] end
	s.order[5], s.rips = TRUNK, 0
	-- (nobody is to be run over by it)
	rag:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	Tell(s, "lift")
	Gush(from, 6, 20)
end

local RIPS = { 0.14, 0.27, 0.4, 0.53, 0.72 } -- when each of them goes
local function Fly(s, now, dt)
	local rag = s.rag
	if not IsValid(rag) or rag:GetNoDraw() then return false end
	local t = now - s.fly
	local e = t / FLY
	if e >= 1 then Burst(rag) return false end

	-- round and round, faster and faster, and all at once the other way
	if now >= s.nextTurn then s.way, s.nextTurn = -s.way, now + math.Rand(0.9, 2.2) end
	s.round = (s.round + s.way * dt * (3.2 + 3.4 * e)) % (math.pi * 2)
	local at = s.round / (math.pi * 2) * AROUND
	local i = math.floor(at) % AROUND
	local far = Lerp(at - math.floor(at), s.room[i + 1], s.room[(i + 1) % AROUND + 1])
	far = math.min(far, 95) * (0.7 + 0.3 * math.sin(t * 2.9))
	local out = Vector(math.cos(s.round), math.sin(s.round), 0)
	local rise = math.Clamp(t / 1.1, 0, 1)
	rise = rise * rise * (3 - 2 * rise)
	local to = LerpVector(rise, s.from, s.high + out * far + Vector(0, 0, math.sin(t * 4.3) * s.swing))
	local up = -physenv.GetGravity() * dt
	local function Pull(p, where, k, most)
		p:Wake()
		local d = (where - p:GetPos()) * k
		local l = d:Length()
		if l > most then d:Mul(most / l) end
		p:SetVelocity(LerpVector(0.5, p:GetVelocity(), d) + up)
	end
	local chest = Phys(rag, "Spine2")
	if chest then
		Pull(chest, to, 13, 850)
		chest:AddAngleVelocity(VectorRand() * 60)
	end
	-- the other end is dragged somewhere else all the time
	local hips = Phys(rag, "Pelvis")
	if hips then Pull(hips, to + (VectorRand() * 0.8 + Vector(-out.y, out.x, 0) * -s.way):GetNormalized() * 17, 13, 900) end

	-- the belly goes first, and what was in it hangs out
	if not s.belly and e > 0.07 then
		s.belly = true
		if hg.AttachStomachGore then pcall(hg.AttachStomachGore, rag) end
		local b = rag:LookupBone("ValveBiped.Bip01_Spine1")
		local from = b and rag:GetBonePosition(b) or rag:WorldSpaceCenter()
		Gush(from, 8, 26)
		Rain(from, rag:GetVelocity(), 2, 1, 120)
		sound.Play("physics/flesh/flesh_bloody_break.wav", from, 90, 88, 1)
	end
	if RIPS[s.rips + 1] and e >= RIPS[s.rips + 1] then
		s.rips = s.rips + 1
		RipOff(s, rag, s.order[s.rips])
	end

	-- and all the while bits of it come down
	if now >= s.nextPeck then
		s.nextPeck = now + math.Rand(0.1, 0.24) * (1.15 - 0.4 * e)
		s.bites = (s.bites or 0) + 1
		local from = (chest and chest:GetPos() or rag:WorldSpaceCenter()) + VectorRand() * 7
		Blood(from, VectorRand():GetNormalized(), math.Rand(1, 2.2))
		Blood(from, Vector(0, 0, -1), math.Rand(1.2, 2.4))
		sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", from, 82, math.random(90, 135), 0.8)
		if s.bites % 2 == 0 then Rain(from, rag:GetVelocity(), 1, 0, 110) end
		if s.bites % 3 == 0 and hg.BloodMist then hg.BloodMist(NULL, from, VectorRand(), math.random(12, 20), false, 4) end
		if s.bites % 11 == 0 then Rain(from, rag:GetVelocity(), 0, 1, 90) end
		if s.bites % 7 == 0 then sound.Play("bones/bone" .. math.random(8) .. ".mp3", from, 82, math.random(85, 120), 0.8) end
		if s.bites % 9 == 0 then Cry(s, rag, GHOSTS[math.random(#GHOSTS)], 82, math.random(60, 140), 0.8, CHAN_AUTO) end
		Tell(s, "peck", 0)
	end
	return true
end

-- on the floor, only for a moment: they come down on it, and take hold
local LEFT = { "Pelvis", "Spine", "Spine1", "Spine2", "Spine4", "L_UpperArm", "R_UpperArm", "L_Thigh", "R_Thigh" }
local function Eat(s, now)
	local rag = s.rag
	if not IsValid(rag) or rag:GetNoDraw() then return false end
	if now - s.eat > EAT then Lift(s, rag, now) return true end
	if now < s.nextPeck then return true end
	s.nextPeck = now + math.Rand(0.1, 0.26)
	local b = rag:LookupBone("ValveBiped.Bip01_" .. LEFT[math.random(#LEFT)])
	local at = b and rag:GetBonePosition(b) or rag:WorldSpaceCenter()
	local dir = (VectorRand() + Vector(0, 0, 0.8)):GetNormalized()
	Blood(at + dir * 3, dir, math.Rand(0.5, 1.1))
	sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", at, 68, math.random(110, 150), 0.55)
	local p = Phys(rag, "Spine2")
	if p then p:Wake() p:AddVelocity(dir * 14) p:AddAngleVelocity(VectorRand() * 40) end
	Tell(s, "peck", 0)
	return true
end

local function Finish(s)
	if s.done then return end
	s.done = true
	Quiet(s)
	Tell(s, "stop")
	local ply = s.ply
	if IsValid(ply) then ply.hgPigeons = nil end
	timer.Simple(6, function()
		if IsValid(ply) and not s.newLife and ply:Alive() then ply:Kill() end
	end)
end

local function Step(s, now, dt)
	local t = now - s.at
	local ply = s.ply
	if s.fly then return Fly(s, now, dt) end
	if s.eat then return Eat(s, now) end
	if t < GRAB then
		if not IsValid(ply) or not ply:Alive() then return false end
		-- they follow whoever runs
		local want = ply:GetPos()
		s.base = want
		return true
	end
	if not s.taken then
		s.taken = true
		if ply:InVehicle() then ply:ExitVehicle() end
		if hg.CancelGetup then hg.CancelGetup(ply) end
		hg.ForceDown(ply, 60, "pigeons")
		-- as high as there is room for it
		local from = ply:WorldSpaceCenter()
		local tr = util.TraceHull({ start = from, endpos = from + Vector(0, 0, 190), mins = Vector(-14, -14, 0), maxs = Vector(14, 14, 4), mask = MASK_SOLID_BRUSHONLY })
		s.from = from
		s.hold = from + Vector(0, 0, math.max(tr.Fraction * 190 - 42, 6))
		s.yaw = ply:EyeAngles().y
		Tell(s, "start")
	end
	local rag = Body(s)
	if not rag then return t < GRAB + 0.5 end
	if not s.panic then
		s.panic = true
		if hg.StopRagdollStumble then hg.StopRagdollStumble(rag, "pigeons") end
		if hg.Motor then pcall(hg.Motor.Start, rag, "panic", { time = 12, prio = 20 }) end
	end

	local h = t - GRAB
	if h > s.drop then
		-- let go: it falls, and they are down there with it before it has come to rest
		if not s.falls then
			s.falls = now
			s.drops = rag:WorldSpaceCenter().z
			if IsValid(ply) and not s.newLife then
				ply.hgPigeons = nil
				if ply:Alive() then ply:Kill() end
			end
		end
		if now - s.falls > 0.5 and rag:GetVelocity():Length() < 40 or now - s.falls > 3 then
			s.eat, s.nextPeck = now, now + 0.9
			Tell(s, "eat")
		end
		return true
	end
	Scream(s, rag, now)

	-- held up by whatever is still there
	local rise = math.Clamp(h / UP, 0, 1)
	rise = rise * rise * (3 - 2 * rise)
	local mid = LerpVector(rise, s.from, s.hold) + Vector(math.sin(now * 2.3) * 5, math.cos(now * 1.7) * 5, math.sin(now * 5.1) * 3)
	local yaw = Angle(0, s.yaw + math.sin(now * 0.7) * 25, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local g = -physenv.GetGravity() * dt
	local function Pull(p, to, k, most)
		p:Wake()
		local d = (to - p:GetPos()) * k
		local l = d:Length()
		if l > most then d:Mul(most / l) end
		p:SetVelocity(LerpVector(0.4, p:GetVelocity(), d) + g)
	end
	local chest = Phys(rag, "Spine2")
	if chest then Pull(chest, mid, 6, 330) end
	for n, part in ipairs(PARTS) do
		if not s.gone[n] then
			local p = Phys(rag, part.bone) or Phys(rag, part.also)
			if p then
				local tug = s.tug == n and 1 or 0
				local at = part.at * (1 + 0.75 * tug)
				local shake = VectorRand() * (3 + 9 * tug)
				Pull(p, mid + r * at.x + f * at.y + Vector(0, 0, at.z) + shake, 9 + 6 * tug, 420 + 300 * tug)
			end
		end
	end

	if now >= s.nextPeck and h > 0.4 then
		s.nextPeck = now + math.Rand(0.22, 0.5) * s.pace
		Peck(s, rag, math.random() < 0.3)
	end

	local step = s.plan[s.n]
	-- (the head sits tighter)
	if step and h >= step.at - (step.part == HEAD and 1 or 0.55) and s.tug ~= step.part then
		s.tug = step.part
		Tell(s, "tug", step.part)
	end
	if step and h >= step.at then
		s.tug = nil
		s.n = s.n + 1
		if step.part == HEAD then Behead(s, rag) else Tear(s, rag, step.part) end
	end
	if s.tug == HEAD then
		local p = Phys(rag, "Head1")
		if p then Pull(p, mid + Vector(0, 0, 34) + VectorRand() * 9, 14, 620) end
	end
	return true
end

local last = 0
hook.Add("Think", "hg_pigeons", function()
	if #LIST == 0 then last = CurTime() return end
	local now = CurTime()
	local dt = math.Clamp(now - last, 0, 0.1)
	last = now
	for i = #LIST, 1, -1 do
		local s = LIST[i]
		local ok, on = pcall(Step, s, now, dt)
		if not ok then ErrorNoHalt("[pigeons] " .. tostring(on) .. "\n") end
		if not ok or not on then
			table.remove(LIST, i)
			Finish(s)
		end
	end
end)

local ids = 0
function hg.Pigeons(ply, by)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or ply.hgPigeons or ply.hgImploding or #LIST >= MOST then return false end
	ids = ids % 250 + 1
	local s = { id = ids, ply = ply, at = CurTime(), hold = ply:WorldSpaceCenter(), gone = {}, n = 1, nextPeck = 0, nextScream = 0, plan = {}, pace = 1 }
	-- everything comes off, in any order, and the head last
	local order = { 1, 2, 3, 4 }
	for i = 4, 2, -1 do local j = math.random(i) order[i], order[j] = order[j], order[i] end
	local at = UP + 0.7
	for i = 1, 4 do
		s.plan[i] = { at = at, part = order[i] }
		at = at + math.Rand(0.75, 1.25)
	end
	s.plan[5] = { at = at + 0.5, part = HEAD }
	s.drop = at + 1.3
	ply.hgPigeons = s
	if IsValid(by) and by ~= ply and ply.organism then ply.organism.lastAttacker = by end
	LIST[#LIST + 1] = s
	Tell(s, "start")
	return true
end

hook.Add("PlayerSpawn", "hg_pigeons", function(ply)
	if OverrideSpawn then return end
	for _, s in ipairs(LIST) do if s.ply == ply then s.newLife = true end end
	ply.hgPigeons = nil
end)
hook.Add("PreCleanupMap", "hg_pigeons", function()
	for i = #LIST, 1, -1 do Quiet(LIST[i]) Tell(LIST[i], "stop") LIST[i].done = true LIST[i] = nil end
	for _, p in player.Iterator() do p.hgPigeons = nil end
end)

concommand.Add("pigeons_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local target = ply
	if args[1] and args[1] ~= "" then
		target = nil
		for _, v in player.Iterator() do
			if string.find(string.lower(v:Nick()), string.lower(args[1]), 1, true) then target = v break end
		end
	end
	if not hg.Pigeons(target, ply) and IsValid(ply) then ply:ChatPrint("[pigeons] no living player found") end
end)