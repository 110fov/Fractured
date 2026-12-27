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
local EAT = 5.5 -- how long they are at it on the floor

-- which limb hangs on which bones; the second row of numbers is where it is pulled to
-- (right, forward, up from the chest)
local PARTS = {
	{ limb = "larm", bone = "L_Hand", also = "L_Forearm", at = Vector(-27, 4, 15) },
	{ limb = "rarm", bone = "R_Hand", also = "R_Forearm", at = Vector(27, 4, 15) },
	{ limb = "lleg", bone = "L_Foot", also = "L_Calf", at = Vector(-19, 0, -30) },
	{ limb = "rleg", bone = "R_Foot", also = "R_Calf", at = Vector(19, 0, -30) },
}

-- The only voice in this is theirs: the screams of a man or a woman being torn apart (Scream), and
-- after that nobody screams any more. No moans, whispers or monsters.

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

local TELL = { start = 0, peck = 1, tug = 2, torn = 3, stop = 4, eat = 5 }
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
	-- one voice, one scream at a time: a limb that goes cuts it off and starts the next (Tear sets
	-- nextScream to 0), otherwise it is let out to the end
	if s.nextScream > 0 and (ply.hgVoiceBusy or 0) > now or now - (s.screamed or 0) < 0.9 then return end
	if hg.StopVoice then hg.StopVoice(ply) end
	s.nextScream, s.screamed = now + math.Rand(1.1, 1.9), now
	local n = math.random(10)
	if n == s.lastScream then n = n % 10 + 1 end
	s.lastScream = n
	Cry(s, rag, "zcitysnd/" .. (ThatPlyIsFemale(ply) and "female" or "male") .. "/burn/death_burn" .. n .. ".mp3", 88, hg.VoicePitch and hg.VoicePitch(ply) or 100, 1, CHAN_VOICE)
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
	-- a head like any other that was cut off (sv_heads.lua): it lies there, and can be picked up
	local head = hg.SpawnHead and hg.SpawnHead(rag, Vector(0, 0, 300), 0)
	if IsValid(head) then s.head, s.headUntil = head, CurTime() + math.Rand(1.4, 2.2) end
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
	local chest = Phys(rag, "Spine2")
	if chest then chest:AddVelocity(Vector(0, 0, -160)) chest:AddAngleVelocity(VectorRand() * 420) end
end

---------------------------------------------------------------------------
-- what comes out of the belly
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


-- on the floor: they come down on it and open the belly. What they leave lying there is a trunk
-- without a head, arms or legs, torn open, for somebody to come across
local LEFT = { "Pelvis", "Spine", "Spine1", "Spine2", "Spine4", "L_UpperArm", "R_UpperArm", "L_Thigh", "R_Thigh" }
local function Eat(s, now)
	local rag = s.rag
	if not IsValid(rag) or rag:GetNoDraw() then return false end
	if now - s.eat > EAT then return false end
	if not s.belly and now - s.eat > EAT * 0.4 then
		s.belly = true
		if hg.AttachStomachGore then pcall(hg.AttachStomachGore, rag) end
		local b = rag:LookupBone("ValveBiped.Bip01_Spine1")
		local from = b and rag:GetBonePosition(b) or rag:WorldSpaceCenter()
		Gush(from, 8, 26)
		Rain(from, vector_origin, 4, 2, 130)
		sound.Play("physics/flesh/flesh_bloody_break.wav", from, 90, 82, 1)
	end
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

	-- some of them have it for a moment, then it slips out of their claws
	if IsValid(s.head) and now < s.headUntil and not IsValid(s.head.hgBy) then
		local p = s.head:GetPhysicsObject()
		if IsValid(p) then p:Wake() p:SetVelocity(LerpVector(0.3, p:GetVelocity(), (s.hold + Vector(0, 0, 34) + VectorRand() * 14 - p:GetPos()) * 6)) end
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
