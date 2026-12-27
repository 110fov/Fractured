-- Acid in the face (the jar: weapon_hg_acidjar, ent_hg_acidjar).
--
--   0 s        it hits: a scream, both hands over the eyes, stumbling about. Where to is theirs
--   20 s       the pain is too much, out cold
--   afterwards awake again, the eyes stay gone until the next round (they respawn)
--
-- A kick while they stumble about puts them on the floor (Acid.KickDown, called by the kick).
-- The chemist traitor feels nothing of it.
--
-- hg.Acid.Shatter(pos, normal, dir, hitEntity, owner, jar)   server: the jar breaks there
-- hg.Acid.Burn(ply, by, power, from)                         server: 1 = in the face
-- acid_test [player]                                          admins
-- The eyes themselves: sh_eyes_hurt.lua / cl_eyes_hurt.lua

if SERVER then AddCSLuaFile() end
hg = hg or {}
hg.Acid = hg.Acid or {}
local A = hg.Acid
A.OUT_AFTER = 20    -- seconds until they pass out
A.SPLASH = 78       -- this close to somebody who is hit: the same for them
A.FLOOR = 46        -- broke on the floor or a wall: the same for whoever stands on it ...
A.FLOOR_FAR = 95    -- ... and only drops of it out to here

local IsValid, CurTime = IsValid, CurTime
local rand, random, clamp = math.Rand, math.random, math.Clamp

if SERVER then
	util.AddNetworkString("hg_acid")
	resource.AddFile("sound/fractured/acid/inside.wav")

	local function OwnerOf(ent)
		if not IsValid(ent) then return end
		if ent:IsPlayer() then return ent end
		if ent:IsRagdoll() and hg.RagdollOwner then
			local o = hg.RagdollOwner(ent)
			if IsValid(o) and o:IsPlayer() then return o end
		end
	end

	local function EyesOf(ply)
		local body = hg.GetCurrentCharacter(ply)
		local id = IsValid(body) and body:LookupAttachment("eyes")
		local a = id and id > 0 and body:GetAttachment(id)
		if a then return a.Pos, a.Ang, body end
		return ply:EyePos(), ply:EyeAngles(), body
	end

	local STING = { "Something's burning my skin!", "Ah! It burns!", "What is that stuff?!" }

	function A.Burn(ply, by, power, from)
		if not IsValid(ply) or not ply:Alive() or ply:HasGodMode() then return false end
		if hg.IsChemist and hg.IsChemist(ply) then
			if ply.Notify then ply:Notify("Acid. It does nothing to me.", 4, "acid_immune", 0) end
			return false
		end
		local org = ply.organism
		if not org then return false end
		local eye, ang, body = EyesOf(ply)
		-- the skin, and who did it
		local dmg = DamageInfo()
		dmg:SetDamage(power >= 1 and 4 or 1)
		dmg:SetDamageType(DMG_BURN)
		dmg:SetAttacker(IsValid(by) and by or game.GetWorld())
		dmg:SetInflictor(IsValid(by) and by or game.GetWorld())
		dmg:SetDamagePosition(eye)
		ply:TakeDamageInfo(dmg)
		if not ply:Alive() then return true end
		body:EmitSound("ambient/levels/canals/toxic_slime_sizzle" .. random(2, 4) .. ".wav", 68, random(105, 120), 0.7)
		if power < 1 then
			org.painadd = (org.painadd or 0) + 22 * power
			if hg.AddBurnMark then hg.AddBurnMark(ply, from) end
			if ply.Notify and not org.otrub then ply:Notify(STING[random(#STING)], 4, "acid_sting", 0) end
			return true
		end
		-- the face
		if hg.AddBurnMark then
			for _, o in ipairs({ { 0.4, 0, -0.6 }, { 0.2, 2, -1.8 }, { 0.2, -2, -1.6 }, { 0, 0.6, -3.4 } }) do
				hg.AddBurnMark(ply, eye + ang:Forward() * o[1] + ang:Right() * o[2] + ang:Up() * o[3])
			end
		end
		local now = CurTime()
		org.fearadd = (org.fearadd or 0) + 1
		org.disorientation = math.max(org.disorientation or 0, 2)
		org.painadd = (org.painadd or 0) + 55
		if not ply.hgAcidOut then ply.hgAcidOut = now + A.OUT_AFTER end
		ply:SetNWBool("hgBlind", true)
		hg.HurtEyes(ply, hg.EyesHurt.ACID, 1, A.OUT_AFTER + 1)
		-- lying down, both hands go to the eyes (fake/sv_wound_hold.lua, sv_floor_pain.lua)
		for i, s in ipairs({ -1, 1 }) do
			timer.Simple(i * 0.2, function()
				if not IsValid(ply) or not ply:Alive() or not hg.WoundHold then return end
				local p, a, b = EyesOf(ply)
				local id = b:LookupBone("ValveBiped.Bip01_Head1")
				local hp, ha = b:GetBonePosition(id or 0)
				if hp then hg.WoundHold.Note(ply, "head", (WorldToLocal(p + a:Right() * 2.2 * s, angle_zero, hp, ha)), 1.6, { secs = 60 }) end
			end)
		end
		return true
	end

	local function Seen(pos, ply)
		local eye = EyesOf(ply)
		return not util.TraceLine({ start = pos, endpos = eye, mask = MASK_SOLID_BRUSHONLY }).Hit
	end

	function A.Shatter(pos, normal, dir, hit, owner, jar)
		local who = OwnerOf(hit)
		sound.Play("physics/glass/glass_bottle_break" .. random(2) .. ".wav", pos, 82, random(92, 100))
		sound.Play("ambient/levels/canals/toxic_slime_sizzle" .. random(2, 4) .. ".wav", pos, 72, random(90, 105), 0.8)
		if hg.EmitAISound then hg.EmitAISound(pos, 512, 12, 1) end
		-- the stain: under where it broke, or on the wall
		local out = pos + normal * 4
		local tr = util.TraceLine({ start = out, endpos = out - (who and vector_up or normal) * 100, mask = MASK_SOLID_BRUSHONLY })
		net.Start("hg_acid")
			net.WriteVector(pos)
			net.WriteNormal(dir or vector_up)
			net.WriteBool(tr.Hit)
			if tr.Hit then net.WriteVector(tr.HitPos) net.WriteNormal(tr.HitNormal) end
		net.Broadcast()
		local at = IsValid(who) and EyesOf(who) or pos
		if IsValid(who) then A.Burn(who, owner, 1, pos) end
		for _, ply in player.Iterator() do
			if ply == who or not ply:Alive() then continue end
			local body = hg.GetCurrentCharacter(ply)
			if not IsValid(body) then continue end
			-- to the nearest part of them, from the floor it goes up
			local far = body:NearestPoint(at):Distance(at)
			local full = who and A.SPLASH or A.FLOOR
			if far > (who and full or A.FLOOR_FAR) or not Seen(out, ply) then continue end
			A.Burn(ply, owner, far <= full and 1 or 0.6, pos)
		end
		for _, ent in ipairs(ents.FindInSphere(pos, 70)) do
			if (ent:IsNPC() or ent:IsNextBot()) and ent:Health() > 0 then
				ent:TakeDamage(45, IsValid(owner) and owner or game.GetWorld(), IsValid(owner) and owner or game.GetWorld())
			end
		end
		hook.Run("HG_AcidShatter", pos, owner, who)
	end

	local WAKE = { "I can't see... I can't see anything...", "Why is it so dark? WHY IS IT SO DARK?!", "My eyes... they're gone..." }
	timer.Create("hg_acid", 0.1, 0, function()
		local now = CurTime()
		for _, ply in player.Iterator() do
			local out = ply.hgAcidOut
			if not out then continue end
			local org = ply.organism
			if not ply:Alive() or not org then ply.hgAcidOut = nil continue end
			if ply.hgAcidSlept then
				-- (awake again)
				if not org.otrub and now > ply.hgAcidSlept + 1 then
					ply.hgAcidOut, ply.hgAcidSlept = nil, nil
					if ply.Notify then ply:Notify(WAKE[random(#WAKE)], 7, "acid_wake", 0) end
				end
				continue
			end
			if org.otrub and now < out then continue end
			if now < out then
				-- one long scream, and pain that does not get less
				ply.hgTerrorScream = now + 0.5
				if (org.pain or 0) < 92 then org.painadd = math.max(org.painadd or 0, 9) end
				org.adrenalineAdd = math.max(org.adrenalineAdd or 0, 0.05)
			else
				ply.hgAcidSlept = now
				org.unconUntil = math.max(org.unconUntil or 0, now + rand(18, 28))
				hg.EyesHurt.Clear(ply)
			end
		end
	end)

	-- kicked while they stumble about. true: it has been dealt with
	function A.KickDown(ply, dir, by)
		local E = hg.EyesHurt
		if not ply:Alive() or IsValid(ply.FakeRagdoll) or E.Kind(ply) ~= E.ACID or E.K(ply) < 0.3 then return false end
		dir = Vector(dir.x, dir.y, 0)
		dir:Normalize()
		hg.Fake(ply)
		local rag = ply.FakeRagdoll
		if not IsValid(rag) then return false end
		hg.ForceDown(ply, 4.5, "acid")
		-- a step or two that no longer catch them, hands out, down
		if hg.RagdollStumble then hg.RagdollStumble(ply, rag, dir, 170, true, 0.5, { kind = "kick", noRecover = true }) end
		rag:EmitSound("physics/body/body_medium_impact_hard" .. random(6) .. ".wav", 70, random(95, 105), 0.8)
		return true
	end

	local function Heal(ply)
		ply.hgAcidOut, ply.hgAcidSlept = nil, nil
		ply:SetNWBool("hgBlind", false)
	end
	for _, name in ipairs({ "PlayerSpawn", "PlayerDeath" }) do
		hook.Add(name, "hg_acid", function(ply) if not OverrideSpawn then Heal(ply) end end)
	end

	concommand.Add("acid_test", function(ply, _, args)
		if IsValid(ply) and not ply:IsAdmin() then return end
		local target = ply
		if args[1] then
			for _, v in player.Iterator() do if string.find(string.lower(v:Nick()), string.lower(args[1]), 1, true) then target = v break end end
		end
		if IsValid(target) then A.Burn(target, ply, 1, target:EyePos()) end
	end)
	return
end

---------------------------------------------------------------------------
-- client: glass, drops, the stain, fumes
---------------------------------------------------------------------------
local litter = {}
-- a small thing that falls and lies there for a while
function A.Litter(model, pos, ang, vel, secs)
	if #litter > 60 then local old = table.remove(litter, 1) if IsValid(old) then old:Remove() end end
	local e = ents.CreateClientProp(model)
	if not IsValid(e) then return end
	e:SetPos(pos) e:SetAngles(ang)
	e:Spawn()
	e:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	local phys = e:GetPhysicsObject()
	if IsValid(phys) then phys:SetVelocity(vel) phys:SetAngleVelocity(VectorRand() * 500) end
	litter[#litter + 1] = e
	timer.Simple(secs, function() if IsValid(e) then e:Remove() end table.RemoveByValue(litter, e) end)
	return e
end

local em
local function Emitter(pos)
	if not IsValid(em) then em = ParticleEmitter(pos) end
	em:SetPos(pos)
	return em
end

function A.Drops(pos, vel, n, spread)
	local e = Emitter(pos)
	for _ = 1, n do
		local p = e:Add("effects/slime1", pos + VectorRand() * 1.2)
		if not p then return end
		p:SetVelocity(vel + VectorRand() * spread)
		p:SetGravity(Vector(0, 0, -600))
		p:SetDieTime(rand(0.5, 0.9))
		p:SetStartAlpha(210) p:SetEndAlpha(120)
		local s = rand(0.35, 1)
		p:SetStartSize(s) p:SetEndSize(s * 0.6)
		p:SetStartLength(s * 3) p:SetEndLength(s * 5)
		p:SetColor(200, 190, 110)
		p:SetCollide(true)
		p:SetCollideCallback(function(q) q:SetDieTime(0) end)
	end
end

function A.Fume(pos, n, size, vel)
	local e = Emitter(pos)
	local l = render.ComputeLighting(pos, vector_up)
	local g = clamp((l.x + l.y + l.z) / 3, 0.05, 1)
	for _ = 1, n do
		local p = e:Add("particle/smokesprites_000" .. random(9), pos + VectorRand() * size * 0.25)
		if not p then return end
		p:SetVelocity((vel or vector_origin) + VectorRand() * 5 + Vector(0, 0, rand(7, 16)))
		p:SetAirResistance(30)
		p:SetDieTime(rand(0.9, 1.8))
		p:SetStartAlpha(rand(26, 48)) p:SetEndAlpha(0)
		p:SetStartSize(size * 0.35) p:SetEndSize(size * rand(1.3, 2))
		p:SetRoll(rand(0, 6)) p:SetRollDelta(rand(-0.6, 0.6))
		p:SetColor(60 + 180 * g, 60 + 178 * g, 50 + 150 * g)
	end
end

local stains, PUDDLE = {}, {}
for i = 1, 3 do PUDDLE[i] = Material("fractured/oil/puddle" .. i .. ".png", "smooth mips nocull") end
local STAY, GONE = 100, 20

net.Receive("hg_acid", function()
	local pos, dir = net.ReadVector(), net.ReadNormal()
	local spot, normal
	if net.ReadBool() then spot, normal = net.ReadVector(), net.ReadNormal() end
	local lp = LocalPlayer()
	local far = IsValid(lp) and lp:EyePos():Distance(pos) or 0
	if spot then
		stains[#stains + 1] = { pos = spot + normal * 0.35, normal = normal, at = CurTime(), size = rand(38, 46), turn = random(360), mat = PUDDLE[random(3)], fumeUntil = CurTime() + 14 }
		if #stains > 24 then table.remove(stains, 1) end
	end
	if far > 2500 then return end
	A.Drops(pos, -dir * 40 + Vector(0, 0, 70), far > 1200 and 14 or 40, 130)
	A.Fume(pos, 6, 9)
	for i = 1, far > 1200 and 5 or 12 do
		A.Litter("models/fractured/acid_shard" .. random(4) .. ".mdl", pos - dir * 3 + VectorRand() * 2, AngleRand(), -dir * rand(10, 60) + VectorRand() * 90 + Vector(0, 0, 60), rand(25, 40))
	end
end)

hook.Add("PostDrawOpaqueRenderables", "hg_acid", function(depth, sky, sky3)
	if depth or sky or sky3 or #stains == 0 then return end
	local now, eye = CurTime(), EyePos()
	for i = #stains, 1, -1 do
		local s = stains[i]
		local t = now - s.at
		if t > STAY + GONE then table.remove(stains, i) continue end
		if eye:DistToSqr(s.pos) > 1800 * 1800 then continue end
		local a = 1 - clamp((t - STAY) / GONE, 0, 1)
		local grow = 0.35 + 0.65 * (1 - math.exp(-t * 3.5))
		if not s.light or now > s.lightAt then
			local l = render.ComputeLighting(s.pos + s.normal * 2, s.normal)
			s.light, s.lightAt = clamp((l.x + l.y + l.z) / 3 * 1.3, 0.04, 1), now + 1
		end
		local g = s.light
		render.SetMaterial(s.mat)
		-- eaten and dark at the edge, wet in the middle
		render.DrawQuadEasy(s.pos, s.normal, s.size * grow * 1.12, s.size * grow * 1.12, Color(74 * g, 62 * g, 26 * g, 170 * a), s.turn)
		render.DrawQuadEasy(s.pos + s.normal * 0.06, s.normal, s.size * grow * 0.86, s.size * grow * 0.86, Color(168 * g, 156 * g, 82 * g, 120 * a), s.turn + 40)
	end
end)

-- it goes on burning: on the floor and in the face
hook.Add("Think", "hg_acid", function()
	local now = CurTime()
	if now < (A.nextFume or 0) then return end
	A.nextFume = now + 0.12
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	local eye = EyePos()
	for _, s in ipairs(stains) do
		if now < s.fumeUntil and random(3) == 1 and eye:DistToSqr(s.pos) < 1200 * 1200 then
			A.Fume(s.pos + VectorRand() * s.size * 0.25 * Vector(1, 1, 0), 1, 7)
		end
	end
	local E = hg.EyesHurt
	if not E or not E.K then return end
	for _, ply in player.Iterator() do
		if ply:IsDormant() or not ply:Alive() or E.Kind(ply) ~= E.ACID or E.K(ply) < 0.1 then continue end
		if ply == lp and not ply:ShouldDrawLocalPlayer() then continue end
		local t = now - ply:GetNWFloat("hgEyesAt", 0)
		if random() > 1 - t / 24 then continue end
		local body = hg.GetCurrentCharacter(ply)
		local id = IsValid(body) and body:LookupAttachment("eyes")
		local a = id and id > 0 and body:GetAttachment(id)
		if a and eye:DistToSqr(a.Pos) < 900 * 900 then A.Fume(a.Pos + a.Ang:Forward() * 1.5 - vector_up * 1.5, 1, 4, body:GetVelocity() * 0.5) end
	end
end)

hook.Add("PostCleanupMap", "hg_acid", function()
	stains = {}
	for _, e in ipairs(litter) do if IsValid(e) then e:Remove() end end
	litter = {}
end)