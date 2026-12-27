-- A wheelbarrow: a real, hollow one. Whatever is thrown into it lies in it and is driven about,
-- somebody who jumps into it sits down in it. Pushed with weapon_hg_wheelbarrow (E on it), and let
-- go of it is simply left standing there.
AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Wheelbarrow"
ENT.Category = "ZCity Other"
ENT.Spawnable = true
ENT.IsWheelbarrowEnt = true

-- in the model: forward is where the wheel is
ENT.GRIP = Vector(-38, 16.5, 14)
ENT.AXLE = Vector(30, 0, -7)
ENT.WHEEL = 9.3
local MODEL = "models/props_junk/wheebarrow01a.mdl"
local clamp = math.Clamp

function ENT:Holder() local p = self:GetNWEntity("hgHolder") return IsValid(p) and p or nil end
function ENT:Rider() local s = self:GetNWEntity("hgSeat") return IsValid(s) and IsValid(s:GetDriver()) and s:GetDriver() or nil end

-- the two handles in the world
function ENT:Grips()
	local g = self.GRIP
	return self:LocalToWorld(Vector(g.x, -g.y, g.z)), self:LocalToWorld(g)
end

if CLIENT then
	function ENT:Draw() self:DrawModel() end
	-- somebody who sits in it has the legs out over the front, not through the bottom
	-- (homigrad/cl_move_pose.lua)
	local B = "ValveBiped.Bip01_"
	function hg.BarrowBody(ent, ply)
		if not ply:InVehicle() then return end -- (in a vehicle what is drawn is their ragdoll)
		local w = ply:GetVehicle():GetParent()
		local P = hg.PoseTools
		if not P or not IsValid(w) or not w.IsWheelbarrowEnt then return end
		local pelvis = P.PosOf(ent, B .. "Pelvis")
		if not pelvis then return end
		local jolt = math.sin(CurTime() * 15) * math.Clamp(w:GetVelocity():Length2D() / 250, 0, 1)
		-- leaning back against the tub, shaken about in it
		P.TurnBone(ent, B .. "Spine", pelvis, w:GetRight(), 7 + jolt * 1.5, jolt, vector_origin)
		for side, s in pairs({ R = -1, L = 1 }) do
			local foot = w:LocalToWorld(Vector(33 + s * 1.5, s * 6.5, 21 + jolt * s))
			hg.ReachLimb(ent, B .. side .. "_Thigh", B .. side .. "_Calf", B .. side .. "_Foot", foot, w:GetUp() * 2 + w:GetRight() * -s * 0.5, 0.99)
			local b = ent:LookupBone(B .. side .. "_Foot")
			-- toes up
			if b then P.TurnFoot(ent, b, w:LocalToWorldAngles(Angle(-58, s * 12, s * -90 + 90 * s - 90))) end
		end
	end	return
end

-- pieces of the hull: eight corners each
local function Slab(a, b, c, d, thick)
	local n = (b - a):Cross(c - a):GetNormalized() * thick
	return { a, b, c, d, a + n, b + n, c + n, d + n }
end
local V = Vector
local HULL = {
	-- floor of the tub
	{ V(-11, -13, 1), V(-11, 13, 1), V(21, 7, -1), V(21, -7, -1), V(-11, -13, 3), V(-11, 13, 3), V(21, 7, 1.5), V(21, -7, 1.5), V(9, 13, 3), V(9, -13, 3), V(9, 13, 0), V(9, -13, 0) },
	-- sides
	Slab(V(-11, 12.5, 2), V(-20, 17.5, 16.3), V(14, 17.5, 16.3), V(9, 12.5, 2), 1.2),
	Slab(V(-11, -12.5, 2), V(-20, -17.5, 16.3), V(14, -17.5, 16.3), V(9, -12.5, 2), -1.2),
	Slab(V(9, 12.5, 2), V(14, 17.5, 16.3), V(29, 11, 16.3), V(20, 7, 1), 1.2),
	Slab(V(9, -12.5, 2), V(14, -17.5, 16.3), V(29, -11, 16.3), V(20, -7, 1), -1.2),
	-- back and front
	Slab(V(-11, 12.5, 2), V(-11, -12.5, 2), V(-20, -17.5, 16.3), V(-20, 17.5, 16.3), 1.2),
	Slab(V(20, 7, 1), V(20, -7, 1), V(30, -10.5, 16.3), V(30, 10.5, 16.3), -1.2),
	-- wheel
	{ V(39.3, 1.6, -7), V(36.6, 1.6, -13.6), V(30, 1.6, -16.3), V(23.4, 1.6, -13.6), V(20.7, 1.6, -7), V(23.4, 1.6, -0.4), V(36.6, 1.6, -0.4),
	  V(39.3, -1.6, -7), V(36.6, -1.6, -13.6), V(30, -1.6, -16.3), V(23.4, -1.6, -13.6), V(20.7, -1.6, -7), V(23.4, -1.6, -0.4), V(36.6, -1.6, -0.4) },
	-- legs, and the shafts with the handles
	{ V(-6, 10.5, -16), V(-4, 10.5, -16), V(-6, 12.5, -16), V(-4, 12.5, -16), V(-6, 10.5, 1), V(-1, 10.5, 1), V(-6, 12.5, 1), V(-1, 12.5, 1) },
	{ V(-6, -10.5, -16), V(-4, -10.5, -16), V(-6, -12.5, -16), V(-4, -12.5, -16), V(-6, -10.5, 1), V(-1, -10.5, 1), V(-6, -12.5, 1), V(-1, -12.5, 1) },
	{ V(-42, 15.5, 13.5), V(-42, 17.5, 13.5), V(-42, 15.5, 15.5), V(-42, 17.5, 15.5), V(-12, 13, 3), V(-12, 15, 3), V(-12, 13, 5), V(-12, 15, 5) },
	{ V(-42, -15.5, 13.5), V(-42, -17.5, 13.5), V(-42, -15.5, 15.5), V(-42, -17.5, 15.5), V(-12, -13, 3), V(-12, -15, 3), V(-12, -13, 5), V(-12, -15, 5) },
}

function ENT:SpawnFunction(ply, tr, class)
	if not tr.Hit then return end
	local e = ents.Create(class)
	e:SetPos(tr.HitPos + V(0, 0, 18))
	e:SetAngles(Angle(0, ply:EyeAngles().y, 0))
	e:Spawn()
	return e
end

function ENT:Initialize()
	self:SetModel(MODEL)
	if not self:PhysicsInitMultiConvex(HULL) then self:PhysicsInit(SOLID_VPHYSICS) end
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)
	self:EnableCustomCollisions(true)
	self:SetCustomCollisionCheck(true)
	self:SetUseType(SIMPLE_USE)
	local phys = self:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetMass(45)
		phys:SetMaterial("metal")
		phys:SetInertia(V(9, 14, 14) * 1)
		phys:Wake()
	end
	self:StartMotionController()
	self.shadow = { secondstoarrive = 0.06, maxangular = 900, maxangulardamp = 5000, maxspeed = 900, maxspeeddamp = 5000, dampfactor = 0.9, teleportdistance = 0 }
end

---------------------------------------------------------------------------
-- held by the handles: the wheel rolls on what is under it, the handles are in the hands
---------------------------------------------------------------------------
function ENT:Want(ply)
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local fwd = yaw:Forward()
	local feet = ply:GetPos()
	local grip = feet + fwd * 14 + V(0, 0, 37)
	local g, x = self.GRIP, self.AXLE
	local dx, dz = x.x - g.x, x.z - g.z
	local long = math.sqrt(dx * dx + dz * dz)
	local at = grip + fwd * dx
	local tr = util.TraceHull({ start = at + V(0, 0, 14), endpos = at - V(0, 0, 90), mins = V(-3, -3, 0), maxs = V(3, 3, 4), mask = MASK_SOLID_BRUSHONLY })
	local wheel = (tr.Hit and not tr.StartSolid and tr.HitPos.z or feet.z) + self.WHEEL
	-- (no steeper than arms allow)
	local down = clamp(wheel - grip.z, -long * 0.75, long * 0.35)
	local pitch = math.deg(math.asin(-down / long)) - math.deg(math.atan2(-dz, dx))
	local ang = Angle(pitch, yaw.y, 0)
	return grip - LocalToWorld(V(g.x, 0, g.z), angle_zero, vector_origin, ang), ang
end

function ENT:PhysicsSimulate(phys, dt)
	local ply = self:Holder()
	if not ply then return SIM_NOTHING end
	phys:Wake()
	local pos, ang = self:Want(ply)
	self.wantAt = pos
	local s = self.shadow
	-- it leans into the turn and rattles a little as it rolls
	local v = phys:GetVelocity():Length2D()
	local t = CurTime()
	ang.r = clamp(-phys:GetAngleVelocity().z * 0.05, -9, 9) + math.sin(t * 13) * clamp(v / 250, 0, 1) * 1.1
	pos.z = pos.z + math.abs(math.sin(t * 17)) * clamp(v / 300, 0, 1) * 0.5
	-- (it is always a moment behind: where they will be by then)
	local lead = ply:GetVelocity() * 0.115
	lead.z = 0
	s.pos, s.angle, s.deltatime = pos + lead, ang, dt
	phys:ComputeShadowControl(s)
	return SIM_NOTHING
end

function ENT:Grab(ply)
	if self:Holder() or IsValid(self:Rider()) and self:Rider() == ply then return false end
	self:SetNWEntity("hgHolder", ply)
	self.heldAt = CurTime()
	self:CollisionRulesChanged()
	local phys = self:GetPhysicsObject()
	if IsValid(phys) then phys:SetMaterial("gmod_ice") phys:EnableMotion(true) phys:Wake() end
	return true
end

function ENT:LetGo()
	local ply = self:Holder()
	if self:GetNWEntity("hgHolder") ~= NULL then self:SetNWEntity("hgHolder", NULL) end
	self:CollisionRulesChanged()
	if self.roll then self.roll:Stop() self.roll = nil end
	local phys = self:GetPhysicsObject()
	if IsValid(phys) then phys:SetMaterial("metal") phys:Wake() end
	-- (they stand in the shafts of it)
	self.leftBy, self.leftAt = ply, CurTime()
	timer.Simple(0.8, function() if IsValid(self) then self.leftBy = nil self:CollisionRulesChanged() end end)
end

hook.Add("ShouldCollide", "hg_wheelbarrow_ent", function(a, b)
	local w = a.IsWheelbarrowEnt and a or b.IsWheelbarrowEnt and b
	if not w then return end
	local o = w == a and b or a
	local p = w:GetNWEntity("hgHolder")
	if IsValid(p) and (o == p or o == p.FakeRagdoll) or o == w.leftBy and IsValid(o) then return false end
	-- scooped up: the legs get past the rim of it first
	if o == w.scoop and (w.scoopIn or 0) > CurTime() then return false end
	local r = w:Rider()
	if IsValid(r) and (o == r or o == r.FakeRagdoll) then return false end
end)

---------------------------------------------------------------------------
-- sitting in it
---------------------------------------------------------------------------
function ENT:Seat()
	if IsValid(self.seat) then return self.seat end
	local s = ents.Create("prop_vehicle_prisoner_pod")
	if not IsValid(s) then return end
	s:SetModel("models/nova/airboat_seat.mdl")
	s:SetKeyValue("vehiclescript", "scripts/vehicles/prisoner_pod.txt")
	s:SetKeyValue("limitview", "0")
	s:SetPos(self:LocalToWorld(V(-7, 0, 1)))
	s:SetAngles(self:LocalToWorldAngles(Angle(0, -90, 8)))
	s:SetMoveType(MOVETYPE_NONE)
	s:SetOwner(self)
	s:Spawn()
	s:Activate()
	s:SetNoDraw(true)
	s:SetNotSolid(true)
	s:DrawShadow(false)
	s:SetParent(self)
	-- (with a body of its own it stays behind)
	s:PhysicsDestroy()
	s.PhysgunDisabled = true
	s.hgBarrow = self
	self.seat = s
	self:SetNWEntity("hgSeat", s)
	self:DeleteOnRemove(s)
	return s
end

function ENT:Ride(ply)
	if not IsValid(ply) or not ply:Alive() or ply:InVehicle() or IsValid(ply.FakeRagdoll) or self:Holder() == ply or self:Rider() then return false end
	if (ply.hgRideNext or 0) > CurTime() or self:GetUp().z < 0.7 then return false end
	local s = self:Seat()
	if not s then return false end
	ply.hgRideNext = CurTime() + 1
	ply:EnterVehicle(s)
	self:EmitSound("physics/metal/metal_barrel_impact_soft" .. math.random(4) .. ".wav", 68, math.random(88, 100), 0.7)
	return true
end

function ENT:ThrowOut(push)
	local ply = self:Rider()
	if not IsValid(ply) then return end
	ply.hgRideNext = CurTime() + 2
	ply:ExitVehicle()
	local at = self:LocalToWorld(V(20, 0, 26))
	ply:SetPos(at)
	ply:SetVelocity(push)
	timer.Simple(0, function()
		if not IsValid(ply) or not ply:Alive() then return end
		if hg.Fake then hg.Fake(ply, nil, nil, true) end
		timer.Simple(0.05, function()
			local rag = IsValid(ply) and ply.FakeRagdoll
			if not IsValid(rag) then return end
			for i = 0, rag:GetPhysicsObjectCount() - 1 do
				local p = rag:GetPhysicsObjectNum(i)
				if IsValid(p) then p:SetVelocity(push) end
			end
		end)
	end)
end

-- out of it at the side, not in the wheel
hook.Add("PlayerLeaveVehicle", "hg_wheelbarrow_ent", function(ply, seat)
	local w = seat.hgBarrow
	if not IsValid(w) then return end
	ply.hgRideNext = CurTime() + 1.2
	for _, o in ipairs({ V(0, 40, 4), V(0, -40, 4), V(62, 0, 4), V(-66, 0, 4) }) do
		local at = w:LocalToWorld(o)
		at.z = w:GetPos().z - 12
		local tr = util.TraceHull({ start = at + V(0, 0, 14), endpos = at, mins = V(-16, -16, 0), maxs = V(16, 16, 70), filter = { ply, w, seat }, mask = MASK_PLAYERSOLID })
		if not tr.StartSolid then ply:SetPos(tr.HitPos) return end
	end
end)

function ENT:Use(ply)
	if not IsValid(ply) or not ply:IsPlayer() or ply:InVehicle() or IsValid(ply.FakeRagdoll) then return end
	if self:Holder() then
		if self:Holder() ~= ply then self:Ride(ply) end
		return
	end
	if (ply.hgPropNext or 0) > CurTime() then return end
	ply.hgPropNext = CurTime() + 0.6
	-- lying on its side: up with it first
	if self:GetUp().z < 0.6 then
		local yaw = Angle(0, self:GetAngles().y, 0)
		self:SetPos(self:GetPos() + V(0, 0, 16))
		self:SetAngles(yaw)
		local phys = self:GetPhysicsObject()
		if IsValid(phys) then phys:SetVelocity(vector_origin) phys:SetAngleVelocity(vector_origin) phys:Wake() end
		self:EmitSound("physics/metal/metal_barrel_impact_soft2.wav", 65, 90)
		return
	end
	hg.PushWheelbarrow(ply, self)
end

-- somebody takes it by the handles
function hg.PushWheelbarrow(ply, w)
	local org = ply.organism
	if not ply:Alive() or org and (org.otrub or org.canmove == false or org.rarmamputated or org.larmamputated) or ply:GetNetVar("handcuffed", false) then return false end
	if ply:HasWeapon("weapon_hg_wheelbarrow") then ply:StripWeapon("weapon_hg_wheelbarrow") end
	-- round to the handles
	local at = w:LocalToWorld(V(w.GRIP.x - 14, 0, 0))
	at.z = ply:GetPos().z
	local tr = util.TraceHull({ start = at + V(0, 0, 18), endpos = at - V(0, 0, 20), mins = V(-16, -16, 0), maxs = V(16, 16, 70), filter = { ply, w }, mask = MASK_PLAYERSOLID })
	if not tr.StartSolid and at:DistToSqr(ply:GetPos()) < 120 * 120 then
		ply:SetPos(tr.HitPos)
		ply:SetEyeAngles(Angle(10, w:GetAngles().y, 0))
	end
	w:Grab(ply)
	local wep = ply:Give("weapon_hg_wheelbarrow")
	if not IsValid(wep) then w:LetGo() return false end
	wep:SetNWEntity("hgBarrow", w)
	ply:SelectWeapon("weapon_hg_wheelbarrow")
	return true
end

---------------------------------------------------------------------------
-- what it does on its way
---------------------------------------------------------------------------
function ENT:Ram(ply, vel, speed)
	local dir = V(vel.x, vel.y, 0):GetNormalized()
	if dir:Dot(self:GetForward()) < 0.5 then return end
	local from = self:LocalToWorld(V(20, 0, 8))
	local tr = util.TraceHull({ start = from, endpos = from + dir * 26, mins = V(-13, -13, -12), maxs = V(13, 13, 34), filter = { ply, self, self:Rider() } })
	local hit = tr.Entity
	if not IsValid(hit) or not (hit:IsPlayer() and hit:Alive() or hit:IsNPC()) or (hit.hgRammed or 0) > CurTime() or hit:InVehicle() then return end
	hit.hgRammed = CurTime() + 1.2
	-- the legs are taken from under them: they come down over the front of it, into the tub
	local push = vel * 0.42 + vector_up * 235
	local dmg = DamageInfo()
	dmg:SetAttacker(ply)
	dmg:SetInflictor(self)
	dmg:SetDamage(clamp(speed / 12, 8, 26))
	dmg:SetDamageType(DMG_CRUSH)
	dmg:SetDamagePosition(tr.HitPos)
	dmg:SetDamageForce(push)
	hit:TakeDamageInfo(dmg)
	self:EmitSound("physics/metal/metal_barrel_impact_hard" .. math.random(3) .. ".wav", 72, math.random(90, 110))
	hit:EmitSound("physics/body/body_medium_impact_hard" .. math.random(6) .. ".wav", 70)
	ply:SetVelocity(ply:GetVelocity() * -0.3)
	ply:ViewPunch(Angle(-2.5, 0, 0))
	if not hit:IsPlayer() then return end
	if hg.NoteKnock then hg.NoteKnock(hit, dir, 90) end
	if hg.LightStunPlayer then hg.LightStunPlayer(hit, 2) end
	timer.Simple(0.05, function()
		local rag = IsValid(hit) and hit.FakeRagdoll
		if not IsValid(rag) or not IsValid(self) then return end
		if speed > 175 and not self:Rider() and self.load < 40 then
			self.scoop, self.scoopIn, self.scoopTill = rag, CurTime() + 0.8, CurTime() + 1.1
			rag:SetCustomCollisionCheck(true)
			rag:CollisionRulesChanged()
			self:CollisionRulesChanged()
		end
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local p = rag:GetPhysicsObjectNum(i)
			if IsValid(p) then
				local low = clamp((self:GetPos().z + 22 - p:GetPos().z) / 24, 0, 1)
				-- feet on ahead, the rest stays behind them
				p:Wake()
				p:SetVelocity(push + dir * (95 * low - 75) + vector_up * 70 * low)
			end
		end
	end)
end

function ENT:PhysicsCollide(data)
	local ply = self:Holder()
	if data.Speed < 130 or (self.nextBump or 0) > CurTime() then return end
	local o = data.HitEntity
	if IsValid(o) and (o:IsRagdoll() or o:IsPlayer()) then return end
	if math.abs(data.HitNormal.z) > 0.55 then return end
	self.nextBump = CurTime() + 0.5
	self:EmitSound("physics/metal/metal_barrel_impact_hard" .. math.random(3) .. ".wav", 74, math.random(92, 108))
	local vel = data.OurOldVelocity
	timer.Simple(0, function()
		if not IsValid(self) then return end
		if vel:Length2D() > 190 then self:ThrowOut(V(vel.x, vel.y, 0) * 1.1 + vector_up * 150) end
		if IsValid(ply) and self:Holder() == ply and ply:Alive() and vel:Length2D() > 120 then
			local back = -V(vel.x, vel.y, 0):GetNormalized()
			ply:SetVelocity(-ply:GetVelocity() + back * clamp(vel:Length2D(), 140, 300) + vector_up * 60)
			ply:ViewPunch(Angle(-4, math.random(-3, 3), 0))
			-- the handles in the stomach
			local org = ply.organism
			if org and vel:Length2D() > 210 then org.painadd = (org.painadd or 0) + 6 end
		end
	end)
end

local IN_LOW, IN_HIGH = V(-24, -19, 0), V(33, 19, 40)
function ENT:Carry(dt)
	local phys = self:GetPhysicsObject()
	if not IsValid(phys) then return end
	self.load = 0
	-- run over from the front: they sit down backwards into it
	local rag = self.scoop
	if IsValid(rag) and (self.scoopTill or 0) > CurTime() then
		local high = (self.scoopIn or 0) > CurTime()
		-- solid again as soon as both feet are over the rim
		local over = true
		for bone, at in pairs({ ["ValveBiped.Bip01_Pelvis"] = V(4, 0, high and 17 or 8), ["ValveBiped.Bip01_Spine2"] = V(-9, 0, high and 26 or 19), ["ValveBiped.Bip01_R_Calf"] = V(23, -7, 26), ["ValveBiped.Bip01_L_Calf"] = V(23, 7, 26), ["ValveBiped.Bip01_R_Foot"] = V(37, -7, 23), ["ValveBiped.Bip01_L_Foot"] = V(37, 7, 23) }) do
			local b = rag:LookupBone(bone)
			local p = b and rag:GetPhysicsObjectNum(rag:TranslateBoneToPhysBone(b))
			if IsValid(p) then
				local go = self:LocalToWorld(at) - p:GetPos()
				local leg = at.x > 20
				if leg and self:WorldToLocal(p:GetPos()).z < 15 then over = false end
				local want = phys:GetVelocity() + go * (leg and 13 or 9)
				p:SetVelocity(LerpVector(clamp(dt * (leg and 30 or 16), 0, 1), p:GetVelocity(), want))
			end
		end
		if high and (over or self.scoopIn - CurTime() < 0.06) then
			self.scoopIn = 0
			self.scoopTill = CurTime() + 0.3
			rag:CollisionRulesChanged()
			self:CollisionRulesChanged()
		end
	else self.scoop = nil end
	for _, e in ipairs(ents.FindInSphere(self:LocalToWorld(V(5, 0, 12)), 60)) do
		if e == self then continue end
		if e:IsRagdoll() then
			for i = 0, e:GetPhysicsObjectCount() - 1 do
				local p = e:GetPhysicsObjectNum(i)
				local l = IsValid(p) and self:WorldToLocal(p:GetPos())
				if l and l:WithinAABox(IN_LOW, IN_HIGH) then
					self.load = self.load + p:GetMass()
					-- it goes where the tub goes
					local at = phys:GetVelocityAtPoint(p:GetPos())
					local d = at - p:GetVelocity()
					d.z = d.z * 0.25
					p:ApplyForceCenter(d * p:GetMass() * math.min(dt * 11, 0.8))
				end
			end
		elseif e:IsPlayer() and e:Alive() and e ~= self:Holder() and not e:InVehicle() and e:GetMoveType() == MOVETYPE_WALK then
			-- jumped into it
			local l = self:WorldToLocal(e:GetPos())
			if l.x > -18 and l.x < 28 and math.abs(l.y) < 16 and l.z > -1 and l.z < 24 and e:GetVelocity().z <= 20 then self:Ride(e) end
		end
	end
	if self:Rider() then self.load = self.load + 75 end
	self:SetNWFloat("hgLoad", math.Round(self.load))
end

function ENT:Think()
	local now = CurTime()
	self:NextThink(now)
	local ply = self:Holder()
	local dt = clamp(now - (self.lastThink or now), 0, 0.1)
	self.lastThink = now
	self:Carry(dt)
	if self:GetNWEntity("hgHolder") ~= NULL or ply then
		local wep = IsValid(ply) and ply:GetActiveWeapon()
		if not IsValid(ply) or not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:InVehicle() or now - (self.heldAt or 0) > 0.7 and (not IsValid(wep) or not wep.IsWheelbarrow) then
			self:LetGo()
			if IsValid(ply) and ply:HasWeapon("weapon_hg_wheelbarrow") then ply:StripWeapon("weapon_hg_wheelbarrow") end
			return true
		end
		-- stuck behind something: out of the hands with it
		local off = self.wantAt and self.wantAt:Distance(self:GetPos()) or 0
		self.off = off > 38 and now - (self.heldAt or 0) > 1 and (self.off or 0) + dt or 0
		if self.off > 0.7 then
			self.off = 0
			ply:StripWeapon("weapon_hg_wheelbarrow")
			if ply:HasWeapon("weapon_hands_sh") then ply:SelectWeapon("weapon_hands_sh") end
			self:LetGo()
			return true
		end
		local vel = self:GetVelocity()
		local speed = vel:Length2D()
		if speed > 35 then
			if not self.roll then
				self.roll = CreateSound(self, "physics/metal/metal_box_scrape_smooth_loop1.wav")
				self.roll:PlayEx(0, 70)
			end
			local f = clamp(speed / 250, 0, 1)
			self.roll:ChangeVolume(f * 0.35, 0.1)
			self.roll:ChangePitch(62 + f * 45, 0.1)
			-- the axle wants oil
			if now > (self.squeak or 0) then
				self.squeak = now + 75 / math.max(speed, 60)
				self:EmitSound("ambient/materials/squeekyfloor1.wav", 56, math.random(150, 165), 0.13)
			end
		elseif self.roll then self.roll:Stop() self.roll = nil end
		if speed > 135 then self:Ram(ply, vel, speed) end
	elseif self.roll then self.roll:Stop() self.roll = nil end
	return true
end

function ENT:OnRemove() if self.roll then self.roll:Stop() end end