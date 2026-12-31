-- Bottles that break (thrown ones, and the loose ones in the world that hit something hard).
--
-- hg.BreakBottle(ent, hit, pos, vel, by) shatters it where it is. On a person it cuts: a few small
-- cuts and a little bleeding where it hit; in the face a piece of it stays in as well (an ordinary
-- lodged shard, fake/sv_glass_shards.lua: it hurts until somebody pulls it out). What covers the
-- place keeps the glass out. The neck is often left in one piece and is a weapon then.

hg = hg or {}

local BREAK_SPEED = 230 -- a bottle that was thrown
local PROP_SPEED = 330 -- one that was lying about: not when it falls off a table

local BOTTLES = {
	["models/props_junk/glassbottle01a.mdl"] = true,
	["models/props_junk/garbage_glassbottle001a.mdl"] = true,
	["models/props_junk/garbage_glassbottle002a.mdl"] = true,
	["models/props_junk/garbage_glassbottle003a.mdl"] = true,
	["models/props_junk/glassjug01.mdl"] = true,
}
-- what is left of them now and then: the neck, a weapon
local NECKS = {
	["models/props_junk/glassbottle01a.mdl"] = "models/props_junk/glassbottle01a_chunk01a.mdl",
	["models/props_junk/garbage_glassbottle003a.mdl"] = "models/props_junk/garbage_glassbottle003a_chunk01.mdl",
	["models/props_junk/garbage_glassbottle001a.mdl"] = "models/props_junk/garbage_glassbottle001a_chunk01.mdl",
	["models/props_junk/garbage_glassbottle002a.mdl"] = "models/props_junk/garbage_glassbottle002a_chunk02.mdl",
	["models/props_junk/glassjug01.mdl"] = "models/props_junk/glassjug01_chunk02.mdl",
}
for _, n in ipairs({ "beer", "wine", "whiskey" }) do
	local m = "models/fractured/drink_" .. n
	BOTTLES[m .. ".mdl"], BOTTLES[m .. "_empty.mdl"] = true, true
	NECKS[m .. ".mdl"], NECKS[m .. "_empty.mdl"] = m .. "_broken.mdl", m .. "_broken.mdl"
end
hg.BOTTLES = BOTTLES

if SERVER then
	util.AddNetworkString("hg_bottle_break")

	local function Covered(ply, slot)
		local a = IsValid(ply) and ply.armors
		return istable(a) and a[slot] and a[slot] ~= "" and a[slot] ~= false
	end

	-- where on somebody it hit: the collision box of a person who stands is much wider than they are
	local function Where(ent, hit, pos, dir)
		local tr = util.TraceLine({ start = pos - dir * 10, endpos = pos + dir * 46, mask = MASK_SHOT, filter = ent })
		local at = tr.Entity == hit and tr.HitPos or pos + dir * 4
		local best, bone = math.huge, nil
		for i = 0, hit:GetBoneCount() - 1 do
			local name = hit:GetBoneName(i)
			if name and string.find(name, "ValveBiped.Bip01_", 1, true) and not string.find(name, "Finger", 1, true) and not string.find(name, "Toe", 1, true) then
				local m = hit:GetBoneMatrix(i)
				if m then
					local p = m:GetTranslation()
					if name == "ValveBiped.Bip01_Head1" then p = p + m:GetForward() * 3 end
					local d = p:DistToSqr(at)
					if d < best then best, bone = d, i end
				end
			end
		end
		if tr.Entity == hit and hit:IsRagdoll() and (tr.PhysicsBone or -1) >= 0 then bone = hit:TranslatePhysBoneToBone(tr.PhysicsBone) or bone
		elseif tr.Entity == hit and tr.HitGroup == HITGROUP_HEAD then bone = hit:LookupBone("ValveBiped.Bip01_Head1") or bone end
		return at, bone, bone and hit:GetBoneName(bone)
	end

	-- a splinter that sticks out of the skin at `at`, about half of it inside (the hit box is a bit larger than the
	-- face: whoever draws it puts it onto the skin, hg.OnHeadSkin)
	local function Splinter(hit, bone, name, at, dir)
		local m = hit:GetBoneMatrix(bone)
		local out = (-dir + VectorRand() * 0.45):GetNormalized()
		local scale = math.Rand(0.14, 0.19)
		-- (its length lies along its Y, about 11 to either side of the middle)
		local ang = out:Angle()
		ang:RotateAroundAxis(ang:Up(), -90)
		ang:RotateAroundAxis(ang:Right(), math.Rand(-180, 180))
		local lpos, lang = WorldToLocal(at + dir * 1.2, ang, m:GetTranslation(), m:GetAngles())
		return { bone = name, pos = lpos, ang = lang, scale = scale, out = WorldToLocal(out, angle_zero, vector_origin, m:GetAngles()) }
	end

	-- a small cut: a little blood, no more
	local function SmallCut(hit, org, bone, name, at, dir, size)
		local m = hit:GetBoneMatrix(bone)
		if not m then return end
		at = at + VectorRand() * 1.6
		local lpos = WorldToLocal(at, angle_zero, m:GetTranslation(), m:GetAngles())
		local ldir = WorldToLocal(dir, angle_zero, vector_origin, m:GetAngles())
		if size > 0 and hg.organism and hg.organism.AddWoundManual and IsValid(org.owner) then
			hg.organism.AddWoundManual(org.owner, size, lpos, ldir:Angle(), name, CurTime())
		end
		if ABL and ABL.AddCut then
			ABL.AddCut(hit, bone, lpos, (dir + VectorRand() * 0.8):GetNormalized(), 5 + size, math.max(size, 0.6), name == "ValveBiped.Bip01_Head1" and HITGROUP_HEAD or HITGROUP_GENERIC)
		end
	end

	local function CutPerson(ent, hit, pos, vel, by)
		local org = hit.organism
		if not org or org.godmode or org.superfighter then return false end
		local dir = vel:GetNormalized()
		local at, bone, name = Where(ent, hit, pos, dir)
		if not bone then return false end
		local ply = org.owner
		local alive = org.alive ~= false and IsValid(ply) and ply:IsPlayer() and ply:Alive()
		local head = name == "ValveBiped.Bip01_Head1" or name == "ValveBiped.Bip01_Neck1"
		local m = hit:GetBoneMatrix(bone)
		-- (the front of a head: the bone's right hand side)
		local face = head and (at - m:GetTranslation()):GetNormalized():Dot(m:GetRight()) > 0.1
		if head then
			if Covered(ply, "head") and not face then return true end
			if face and Covered(ply, "face") then return true end
		elseif string.find(name, "Spine", 1, true) and Covered(ply, "torso") then return true end

		if face then
			SmallCut(hit, org, bone, name, at, dir, math.Rand(1.2, 2.2))
			for _ = 1, math.random(1, 2) do SmallCut(hit, org, bone, name, at, dir, 0) end
			if alive then
				if hg.CutGlassShards then hg.CutGlassShards(hit, org, 130, at - dir * 6, math.random() < 0.3 and 2 or 1, Splinter(hit, bone, name, at, dir)) end
				if hg.SendBloodScreen then hg.SendBloodScreen(ply, 0.45) end
				ply:ViewPunch(Angle(math.Rand(-14, -8), math.Rand(-9, 9), math.Rand(-10, 10)))
				if isnumber(org.disorientation) then org.disorientation = math.min(org.disorientation + 1.4, 4) end
				if isnumber(org.fearadd) then org.fearadd = org.fearadd + 0.4 end
			end
		else
			SmallCut(hit, org, bone, name, at, dir, math.Rand(1, 2))
			if math.random() < 0.6 then SmallCut(hit, org, bone, name, at, dir, 0) end
			if alive and math.random() < 0.25 and hg.CutGlassShards then hg.CutGlassShards(hit, org, 130, at - dir * 6, 1, Splinter(hit, bone, name, at, dir)) end
			if head and alive and isnumber(org.disorientation) then org.disorientation = math.min(org.disorientation + 0.9, 4) end
		end
		return true
	end

	-- hit: what it flew into (or nothing), pos: where, vel: how it flew, by: who threw it
	function hg.BreakBottle(ent, hit, pos, vel, by)
		if not IsValid(ent) or ent.hgBroken then return end
		ent.hgBroken = true
		local model = string.lower(ent:GetModel() or "")
		local dir = vel:LengthSqr() > 1 and vel:GetNormalized() or vector_up * -1
		-- (the blow may have put them on the ground already, in this same moment)
		if IsValid(hit) and hit:IsPlayer() and IsValid(hit.FakeRagdoll) then hit = hit.FakeRagdoll end
		local person = IsValid(hit) and hit.organism ~= nil
		if person then ProtectedCall(function() CutPerson(ent, hit, pos, vel, by) end) end

		net.Start("hg_bottle_break")
			net.WriteVector(pos)
			net.WriteNormal(dir)
			net.WriteBool(person)
		net.SendPVS(pos)
		sound.Play("physics/glass/glass_bottle_break" .. math.random(2) .. ".wav", pos, 84, math.random(94, 108))
		sound.Play("physics/glass/glass_sheet_break" .. math.random(3) .. ".wav", pos, 66, math.random(118, 138), 0.5)

		-- the neck, now and then in one piece
		if math.random() < 0.45 and not person and NECKS[model] then
			local neck = ents.Create("prop_physics")
			if IsValid(neck) then
				neck:SetModel(NECKS[model])
				neck:SetPos(pos - dir * 5)
				neck:SetAngles(AngleRand())
				neck:Spawn()
				neck:SetCollisionGroup(COLLISION_GROUP_WEAPON)
				local phys = neck:GetPhysicsObject()
				if IsValid(phys) then
					phys:SetVelocity(dir * -70 + VectorRand() * 60 + Vector(0, 0, 60))
					phys:AddAngleVelocity(VectorRand() * 400)
				end
				SafeRemoveEntityDelayed(neck, 60)
			end
		end
		ent:Remove()
	end

	-- the thrown ones: called from ent_throwable. True: it is gone
	function hg.BottleHit(ent, data)
		if ent.hgBroken or data.Speed < BREAK_SPEED or not BOTTLES[string.lower(ent:GetModel() or "")] then return false end
		local hit, pos, vel, by = data.HitEntity, data.HitPos, Vector(data.OurOldVelocity), ent.owner
		timer.Simple(0, function() hg.BreakBottle(ent, hit, pos, vel, by) end)
		return true
	end

	-- the loose ones: carried and thrown, shot off a wall, kicked
	hook.Add("OnEntityCreated", "hg_bottle_break", function(ent)
		if ent:GetClass() ~= "prop_physics" then return end
		timer.Simple(0, function()
			if not IsValid(ent) or not BOTTLES[string.lower(ent:GetModel() or "")] then return end
			ent:AddCallback("PhysicsCollide", function(me, data)
				if me.hgBroken or data.Speed < PROP_SPEED then return end
				local hit, pos, vel = data.HitEntity, data.HitPos, Vector(data.OurOldVelocity)
				-- (somebody ran into a bottle that lay there: that does not break it)
				if vel:LengthSqr() < 200 * 200 then return end
				timer.Simple(0, function() if IsValid(me) then hg.BreakBottle(me, hit, pos, vel, me:GetPhysicsAttacker(5)) end end)
			end)
		end)
	end)
	return
end

local FLECKS = { "effects/fleck_glass1", "effects/fleck_glass2", "effects/fleck_glass3" }
local SHARD = "models/z_city/wep_glass_shard.mdl"
net.Receive("hg_bottle_break", function()
	local pos, dir, person = net.ReadVector(), net.ReadNormal(), net.ReadBool()
	local back = -dir
	local em = ParticleEmitter(pos)
	if em then
		for i = 1, 34 do
			local p = em:Add(FLECKS[math.random(3)], pos + VectorRand() * 1.5)
			if p then
				p:SetVelocity(back * math.Rand(20, 150) + VectorRand() * math.Rand(40, 190) + Vector(0, 0, math.Rand(10, 90)))
				p:SetGravity(Vector(0, 0, -620))
				p:SetDieTime(math.Rand(1.2, 3))
				p:SetStartAlpha(255) p:SetEndAlpha(0)
				local s = math.Rand(0.25, 1.1)
				p:SetStartSize(s) p:SetEndSize(s)
				p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-12, 12))
				p:SetColor(150, 190, 140)
				p:SetCollide(true) p:SetBounce(0.28)
				p:SetLighting(true)
			end
		end
		-- the fine glass, a short glitter in the air
		for i = 1, 3 do
			local p = em:Add("particle/smokesprites_000" .. math.random(9), pos)
			if p then
				p:SetVelocity(back * 25 + VectorRand() * 20)
				p:SetDieTime(math.Rand(0.35, 0.6))
				p:SetStartAlpha(46) p:SetEndAlpha(0)
				p:SetStartSize(3) p:SetEndSize(math.Rand(12, 18))
				p:SetColor(205, 215, 205) p:SetAirResistance(120) p:SetLighting(true)
				p:SetRoll(math.Rand(0, 360))
			end
		end
		em:Finish()
	end
	for i = 1, person and 4 or 7 do
		local e = ents.CreateClientProp(SHARD)
		if IsValid(e) then
			e:SetPos(pos + back * 2 + VectorRand() * 1.5)
			e:SetAngles(AngleRand())
			e:SetCollisionGroup(COLLISION_GROUP_WORLD)
			e:Spawn()
			-- (splinters: the model is one large shard)
			local s = math.Rand(0.05, 0.13)
			local small = Matrix()
			small:Scale(Vector(s, s * math.Rand(0.8, 1.5), s))
			e:EnableMatrix("RenderMultiply", small)
			e:PhysicsInitBox(Vector(-0.7, -0.7, -0.12), Vector(0.7, 0.7, 0.12))
			local phys = e:GetPhysicsObject()
			if IsValid(phys) then
				phys:SetVelocity(back * math.Rand(20, 110) + VectorRand() * 90 + Vector(0, 0, 70))
				phys:AddAngleVelocity(VectorRand() * 700)
			end
			SafeRemoveEntityDelayed(e, math.Rand(14, 22))
		end
	end
end)