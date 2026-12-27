AddCSLuaFile()
-- A landmine or a PFM-1 lying there (homigrad/sh_frac_mines.lua)
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Mine"
ENT.Category = "Homigrad"
ENT.Spawnable = false

function ENT:SetupDataTables()
	self:NetworkVar("Bool", 0, "Pfm")
	self:NetworkVar("Bool", 1, "Cut")
	self:NetworkVar("Entity", 0, "On")
end

if CLIENT then
	function ENT:Draw() self:DrawModel() end
	return
end

function ENT:Initialize()
	local pfm = self:GetPfm()
	self:SetModel(pfm and "models/fractured/pfm1.mdl" or "models/fractured/landmine.mdl")
	self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
	self.armAt = CurTime() + (pfm and 1.2 or 2.5)
	if pfm then
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		local o = self:GetPhysicsObject()
		if IsValid(o) then o:SetMass(2) o:Wake() end
		self:StartMotionController()
		self.fly = true
	else
		self:SetSolid(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_NONE)
		self:SetColor(Color(206, 196, 176))
	end
end

-- comes down like a maple seed: round and round, slower than it should
function ENT:PhysicsSimulate(o, dt)
	if not self.fly then return SIM_NOTHING end
	local v = o:GetVelocity()
	local up = v.z < -120 and (-120 - v.z) * 6 or 0
	local spin = o:GetAngleVelocity()
	local ang = o:GetAngles()
	local tilt = ang:Up():Cross(vector_up)
	return Vector(0, 0, 1400 * 0 + 4200 * dt * 60 * 0.5 + spin.y * 4) * 0 + o:WorldToLocalVector(tilt) * 900, Vector(-v.x * 0.9, -v.y * 0.9, up + 260), SIM_GLOBAL_ACCELERATION
end

function ENT:PhysicsCollide(data, o)
	if not self.fly then
		if data.Speed > 420 then timer.Simple(0, function() if IsValid(self) then hg.Mines.Boom(self) end end) end
		return
	end
	if data.HitNormal.z > -0.4 then return end
	-- it jumps once more, turns over and lies there
	self.fly = nil
	self.armAt = CurTime() + 1.4
	self:EmitSound("physics/plastic/plastic_box_impact_soft" .. math.random(4) .. ".wav", 58, 135, 0.7)
	timer.Simple(0, function()
		if not IsValid(self) or not IsValid(o) then return end
		o:SetVelocity(Vector(o:GetVelocity().x * 0.35, o:GetVelocity().y * 0.35, math.Rand(95, 130)))
		o:AddAngleVelocity(Vector(math.Rand(-200, 200), math.random(2) == 1 and 720 or -720, 200))
		self:StopMotionController()
	end)
end

function ENT:OnTakeDamage(dmg)
	if dmg:GetDamage() < 4 or self:GetCut() then return end
	timer.Simple(math.Rand(0, 0.06), function() if IsValid(self) then hg.Mines.Boom(self) end end)
end

local ENDS = { { "ValveBiped.Bip01_L_Foot", "lfoot" }, { "ValveBiped.Bip01_R_Foot", "rfoot" }, { "ValveBiped.Bip01_L_Hand", "lhand" }, { "ValveBiped.Bip01_R_Hand", "rhand" } }

function ENT:Think()
	local now, M = CurTime(), hg.Mines
	self:NextThink(now + 0.05)
	if self:GetCut() or now < self.armAt or not M then return true end
	local pos, pfm = self:GetPos(), self:GetPfm()
	local on = self:GetOn()
	if IsValid(on) then
		-- only the foot that never moved keeps it quiet
		local gone = not on:Alive() or IsValid(on.FakeRagdoll) or on:GetPos():Distance(self.at or pos) > 9 or on:InVehicle()
		if not gone and not on:IsOnGround() then self.airAt = self.airAt or now gone = now - self.airAt > 0.08 else self.airAt = nil end
		if gone then M.Boom(self, on) end
		return true
	end
	local reach = pfm and 9 or 11
	for _, e in ipairs(ents.FindInSphere(pos, 40)) do
		if e:IsPlayer() and e:Alive() and e:GetMoveType() == MOVETYPE_WALK and e:IsOnGround() and not IsValid(e.FakeRagdoll) then
			local d = e:GetPos() - pos
			if math.abs(d.z) < 12 and d:Length2DSqr() < reach * reach and not (e == self.by and now < self.armAt + 1.5) then
				if pfm then
					local r = Angle(0, e:EyeAngles().y, 0):Right()
					M.Boom(self, e, (pos - e:GetPos()):Dot(r) > 0 and "rfoot" or "lfoot")
				else M.Step(self, e) end
				return true
			end
		elseif e:IsRagdoll() then
			local who = hg.RagdollOwner and hg.RagdollOwner(e)
			for i = 0, e:GetPhysicsObjectCount() - 1 do
				local o = e:GetPhysicsObjectNum(i)
				if IsValid(o) and o:GetPos():DistToSqr(pos + vector_up * 3) < 42 and o:GetVelocity():LengthSqr() > 400 then
					local name = e:GetBoneName(e:TranslatePhysBoneToBone(i))
					local limb
					for _, v in ipairs(ENDS) do if v[1] == name then limb = v[2] end end
					M.Boom(self, limb and IsValid(who) and who:IsPlayer() and who:Alive() and who or nil, limb)
					return true
				end
			end
		elseif e:IsNPC() and e:GetPos():DistToSqr(pos) < 200 then M.Boom(self) return true end
	end
	return true
end