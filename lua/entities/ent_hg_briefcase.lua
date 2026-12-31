if SERVER then AddCSLuaFile() end
-- A thrown briefcase (weapon_hg_briefcase). Marked on somebody it follows their head round
-- corners: it flies to the last place on their way that it can see.
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Briefcase"
ENT.Category = "ZCity Other"
ENT.Spawnable = false
ENT.Model = "models/fractured/briefcase.mdl"

ENT.Damage = 17 -- what a baseball bat to the head comes to (weapon_bat: 25 / 1.5)
ENT.BreakBoneMul = 0.5 -- as the bat
ENT.PainMultiplier = 0.85
ENT.Penetration = 4

local SPEED = 1020
local LIFE = 6 -- seconds of following before it gives up
local CRUMB = 0.07

function ENT:SetupDataTables()
	self:NetworkVar("Bool", 0, "Homing")
end

if CLIENT then
	function ENT:Draw() self:DrawModel() end
	return
end

util.PrecacheModel(ENT.Model)

function ENT:Initialize()
	self:SetModel(self.Model)
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)
	self:SetUseType(SIMPLE_USE)
	self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
	local phys = self:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetMass(5)
		phys:Wake()
	end
	self.born = CurTime()
end

local function HeadOf(who)
	local body = hg.GetCurrentCharacter(who)
	if not IsValid(body) then body = who end
	local bone = body:LookupBone("ValveBiped.Bip01_Head1")
	local pos, ang = nil, nil
	if bone then pos, ang = body:GetBonePosition(bone) end
	if not pos then return body:WorldSpaceCenter(), body end
	return pos + ang:Forward() * 3, body
end
ENT.HeadOf = HeadOf

-- thrown: dir and speed; mark = whose head it goes for
function ENT:Launch(owner, dir, speed, mark)
	self.owner = owner
	self:SetOwner(owner)
	self.live = true
	self.last = self:GetPos()
	local phys = self:GetPhysicsObject()
	if not IsValid(phys) then return end
	self.dir = dir
	phys:SetVelocity(dir * speed)
	phys:SetAngleVelocity(Vector(0, speed * 0.9, 0))
	if IsValid(mark) then
		self.mark, self.crumbs, self.since = mark, {}, CurTime()
		self:SetHoming(true)
		phys:EnableGravity(false)
		phys:EnableDrag(false)
	end
	self.sound = CreateSound(self, "fractured/briefcase/fly.wav")
	self.sound:SetSoundLevel(68)
	self.sound:PlayEx(0.8, 100)
end

function ENT:EndFlight()
	self.live = false
	if self:GetHoming() then self:SetHoming(false) end
	self.mark, self.crumbs = nil, nil
	if self.sound then self.sound:Stop() self.sound = nil end
	local phys = self:GetPhysicsObject()
	if IsValid(phys) then
		phys:EnableGravity(true)
		phys:EnableDrag(true)
	end
	timer.Simple(0.4, function() if IsValid(self) then self:SetOwner() end end)
end

function ENT:OnRemove()
	if self.sound then self.sound:Stop() end
end

local HULL, WIDE = Vector(4, 4, 4), Vector(9, 9, 7)
local function Solid(ent) -- people and what they carry are not walls
	return not (ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll() or ent:IsWeapon() or ent:GetClass() == "ent_hg_briefcase" or ent.hgEmptyCan)
end
local function Clear(self, to)
	return not util.TraceHull({ start = self:GetPos(), endpos = to, mins = -WIDE, maxs = WIDE, filter = Solid, mask = MASK_SOLID }).Hit
end

local function Person(ent)
	if not IsValid(ent) then return end
	local who = ent:IsPlayer() and ent or hg.RagdollOwner(ent)
	if IsValid(who) then return ent, who end
	if ent:IsNPC() or ent:IsNextBot() or ent.organism then return ent end
end

-- where to fly: the head, or the last place on their way that can be seen from here
function ENT:Goal(now)
	local head, body = HeadOf(self.mark)
	if (self.nextCrumb or 0) <= now then
		self.nextCrumb = now + CRUMB
		if Clear(self, head) then
			self.crumbs = { head }
			self.seen = true
		else
			self.seen = false
			local c = self.crumbs
			c[#c + 1] = head
			while #c > 1 and (c[1]:DistToSqr(self:GetPos()) < 900 or Clear(self, c[2])) do table.remove(c, 1) end
		end
	end
	return self.seen and head or self.crumbs[1] or head, head, body
end

function ENT:Think()
	if not self.live then return end
	local now = CurTime()
	local phys = self:GetPhysicsObject()
	if not IsValid(phys) then return end
	local pos = self:GetPos()

	if self:GetHoming() then
		local mark = self.mark
		if not IsValid(mark) or mark:IsPlayer() and not mark:Alive() or now - self.since > LIFE then
			self:EndFlight()
			return
		end
		local goal, head, body = self:Goal(now)
		local dt = math.min(now - (self.tick or now), 0.1)
		self.tick = now
		local want = (goal - pos):GetNormalized()
		-- the longer it flies the tighter it turns
		local off = math.acos(math.Clamp(self.dir:Dot(want), -1, 1))
		local tight = 2.6 * SPEED * math.sin(math.min(off, 1.57)) / math.max(goal:Distance(pos), 20) -- the circle that still meets it
		local rate = math.max(math.rad(120 + 700 * (now - self.since)), tight) * dt
		if off > 0.001 then
			local w = math.min(rate / off, 1)
			local d = LerpVector(w, self.dir, want)
			if d:LengthSqr() < 0.01 then d = want + VectorRand(-0.2, 0.2) end
			self.dir = d:GetNormalized()
		end
		phys:SetVelocity(self.dir * SPEED)
		phys:SetAngleVelocity(Vector(0, 900, 0))
		local reach = SPEED * engine.TickInterval() + 9
		if self.seen and pos:DistToSqr(head) < reach * reach then
			self:Strike(body, head - self.dir * 5, self.dir)
			return
		end
	else
		self.dir = phys:GetVelocity():GetNormalized()
	end

	-- somebody in the way since the last tick
	local tr = util.TraceHull({ start = self.last, endpos = pos, mins = -HULL, maxs = HULL, mask = MASK_SHOT, filter = { self, self.owner, IsValid(self.owner) and self.owner.FakeRagdoll or nil } })
	self.last = pos
	local ent, who = Person(tr.Entity)
	if ent and (not self:GetHoming() or (who or ent) ~= self.mark) then
		self:Strike(ent, tr.HitPos, self.dir)
		return
	end
	self:NextThink(now)
	return true
end

-- off their feet: the head goes back, the legs carry on
local function Topple(rag, dir, k)
	local n = rag:GetPhysicsObjectCount()
	local low, high = math.huge, -math.huge
	for i = 0, n - 1 do
		local p = rag:GetPhysicsObjectNum(i)
		if IsValid(p) then
			local z = p:GetPos().z
			low, high = math.min(low, z), math.max(high, z)
		end
	end
	local tall = math.max(high - low, 1)
	if tall < 30 then k = k * 0.5 end -- down already
	local flat = Vector(dir.x, dir.y, 0):GetNormalized()
	for i = 0, n - 1 do
		local p = rag:GetPhysicsObjectNum(i)
		if IsValid(p) then
			local h = (p:GetPos().z - low) / tall
			p:AddVelocity(flat * (-130 + 330 * h) * k + Vector(0, 0, 125 - 45 * h) * k)
		end
	end
	local head = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, 10))
	if IsValid(head) then
		head:AddVelocity(dir * 170 * k + Vector(0, 0, 40))
		head:AddAngleVelocity(VectorRand(-500, 500))
	end
end

function ENT:Strike(ent, at, dir)
	if self.struck and self.struck > CurTime() - 0.3 then return end
	self.struck = CurTime()
	local owner = self.owner
	local who = ent:IsPlayer() and ent or hg.RagdollOwner(ent)
	local head = HeadOf(who or ent)
	local onHead = head:DistToSqr(at) < 14 * 14
	self:EndFlight()

	local dmg = self.Damage + math.Rand(-2, 2)
	local info = DamageInfo()
	info:SetAttacker(IsValid(owner) and owner or self)
	info:SetInflictor(self)
	info:SetDamage(dmg)
	info:SetDamageType(DMG_CLUB)
	info:SetDamageForce(dir * dmg)
	info:SetDamagePosition(at)
	if onHead and who then
		if hg.NoteHitKind then hg.NoteHitKind(who, "drop", 1) end
		who.hgNoStumble = CurTime() + 1.5 -- (hg_stumble.lua) nobody keeps their feet after that
	end
	ent:TakeDamageInfo(info)
	if hg.MeleeImpactFeedback then hg.MeleeImpactFeedback(owner, ent, at, dir, dmg, DMG_CLUB, 1.5) end
	self:EmitSound("fractured/briefcase/hit" .. math.random(3) .. ".wav", 80, math.random(95, 106), 1, CHAN_AUTO)

	if onHead and who then
		timer.Simple(0, function()
			if not IsValid(who) then return end
			local dead = not who:Alive()
			if not dead and not IsValid(who.FakeRagdoll) then hg.Fake(who, nil, nil, true) end
			if not dead then hg.LightStunPlayer(who, 3) end
			local rag = who.FakeRagdoll
			if not IsValid(rag) and dead and who.GetRagdollEntity then rag = who:GetNWEntity("RagdollDeath") end
			if IsValid(rag) then Topple(rag, dir, 1) end
		end)
	end

	-- off the skull and up, turning over
	local phys = self:GetPhysicsObject()
	if IsValid(phys) then
		self:SetPos(at - dir * 10 + Vector(0, 0, 4))
		local side = dir:Cross(vector_up) * math.Rand(-60, 60)
		phys:SetVelocity(dir * math.Rand(-170, -110) + side + Vector(0, 0, math.Rand(190, 240)))
		phys:SetAngleVelocity(Vector(math.Rand(-220, 220), math.Rand(-620, -380), math.Rand(-160, 160)))
	end
end

function ENT:PhysicsCollide(data, phys)
	if self.live then
		local ent = Person(data.HitEntity)
		if ent and data.HitEntity ~= self.owner then
			local at, dir = data.HitPos, data.OurOldVelocity:GetNormalized()
			timer.Simple(0, function() if IsValid(self) and IsValid(ent) and self.live then self:Strike(ent, at, dir) end end)
			return
		end
		-- following somebody it comes off a wall twice and goes on
		local n = data.HitNormal
		local into = self.dir and n:Dot(self.dir) or 1
		self.knocks = (self.knocks or 0) + (into > 0.45 and 1 or 0)
		if self:GetHoming() and self.knocks <= 2 then
			if into > 0 then self.dir = (self.dir - n * (1.7 * into)):GetNormalized() end
		else
			timer.Simple(0, function() if IsValid(self) and self.live then self:EndFlight() end end)
		end
	end
	if data.Speed > 90 and (self.nextThud or 0) < CurTime() then
		self.nextThud = CurTime() + 0.12
		self:EmitSound("fractured/briefcase/land" .. math.random(2) .. ".wav", 68, math.random(92, 108), math.Clamp(data.Speed / 420, 0.25, 1), CHAN_AUTO)
	end
	local other = data.HitEntity
	if self.live and IsValid(other) and other:GetClass() == "func_breakable_surf" then
		timer.Simple(0, function() if IsValid(other) then other:Fire("Shatter", "0.5 0.5 60", 0) end end)
	end
end

-- it has to be fetched
function ENT:Use(ply)
	if self.live or self.taken or self.born + 0.5 > CurTime() or not ply:IsPlayer() then return end
	if ply:HasWeapon("weapon_hg_briefcase") then return end
	local wep = ents.Create("weapon_hg_briefcase")
	if not IsValid(wep) then return end
	self.taken = true
	wep:SetPos(self:GetPos())
	wep:SetAngles(self:GetAngles())
	wep:Spawn()
	self:Remove()
	if not hook.Run("PlayerCanPickupWeapon", ply, wep) then
		wep.IsSpawned = true
		wep.init = true
		return
	end
	ply:PickupWeapon(wep)
end