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
	function ENT:Draw()
		local M = hg.Mines
		if self:GetPfm() or not M or not M.Dress then self:DrawModel() return end
		-- the plate goes down with the foot, at once, and trembles as long as it is there
		local on = IsValid(self:GetOn())
		self.down = math.Approach(self.down or 0, on and 1 or 0, FrameTime() * (on and 11 or 4))
		M.Dress(self, self.down * (0.94 + 0.06 * math.sin(CurTime() * 31)), nil, true)
		self:DrawModel()
		M.Earth(self, self:GetPos() + self:GetUp() * M.DEEP, self:GetAngles(), 1)
	end
	return
end

function ENT:Initialize()
	local pfm = self:GetPfm()
	self:SetModel(pfm and "models/fractured/pfm1.mdl" or "models/fractured/landmine.mdl")
	self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
	self:SetUseType(SIMPLE_USE)
	self.armAt = CurTime() + (pfm and 1.5 or 1.8)
	if pfm then
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		local o = self:GetPhysicsObject()
		if IsValid(o) then o:SetMass(2) o:Sleep() end
	else
		self:SetSolid(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_NONE)
	end
end

function ENT:Armed() return not self:GetCut() and CurTime() >= (self.armAt or 0) end

-- kicked against something hard
function ENT:PhysicsCollide(data)
	if data.Speed > 420 and self:Armed() then timer.Simple(0, function() if IsValid(self) then hg.Mines.Boom(self) end end) end
end

function ENT:OnTakeDamage(dmg)
	if dmg:GetDamage() < 4 or self:GetCut() then return end
	timer.Simple(math.Rand(0, 0.06), function() if IsValid(self) then hg.Mines.Boom(self) end end)
end

-- picked up with the bare hand
function ENT:Use(ply)
	if self:GetPfm() and self:Armed() and IsValid(ply) and ply:IsPlayer() and ply:Alive() then hg.Mines.Boom(self, ply, "rhand") end
end

-- which end of them lies on it, and what comes off
local B = "ValveBiped.Bip01_"
local ENDS = {
	[B .. "Head1"] = "head", [B .. "Neck1"] = "head",
	[B .. "L_Hand"] = "lhand", [B .. "R_Hand"] = "rhand",
	[B .. "L_Forearm"] = "larm", [B .. "R_Forearm"] = "rarm", [B .. "L_UpperArm"] = "larm", [B .. "R_UpperArm"] = "rarm",
	[B .. "L_Foot"] = "lfoot", [B .. "R_Foot"] = "rfoot", [B .. "L_Toe0"] = "lfoot", [B .. "R_Toe0"] = "rfoot",
	[B .. "L_Calf"] = "lleg", [B .. "R_Calf"] = "rleg",
}

-- how far a part of a body is from a point (its box, not its middle)
local function Away(o, pos)
	local mins, maxs = o:GetAABB()
	if not mins then return o:GetPos():Distance(pos) - 3 end
	local p = o:WorldToLocal(pos)
	return p:Distance(Vector(math.Clamp(p.x, mins.x, maxs.x), math.Clamp(p.y, mins.y, maxs.y), math.Clamp(p.z, mins.z, maxs.z)))
end

function ENT:Touched(rag, pos, reach)
	-- (something of them has to move on it: only a mine laid against a body lying still finds nothing
	-- that does. What comes off is whatever is closest, the moving part or not)
	local best, near, moves
	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local o = rag:GetPhysicsObjectNum(i)
		if IsValid(o) and o:GetPos():DistToSqr(pos) < 900 then
			local d = Away(o, pos)
			if d < reach then
				local go = o:GetVelocity():LengthSqr() > 64
				moves = moves or go
				if go then d = d - 0.4 end
				if not near or d < near then best, near = i, d end
			end
		end
	end
	return moves and (ENDS[rag:GetBoneName(rag:TranslatePhysBoneToBone(best)) or ""] or "body")
end

function ENT:Think()
	local now, M = CurTime(), hg.Mines
	self:NextThink(now + 0.05)
	if not M or not self:Armed() then return true end
	local pos, pfm = self:GetPos(), self:GetPfm()
	local on = self:GetOn()
	if IsValid(on) then
		-- only the foot that never moved keeps it quiet
		local gone = not on:Alive() or IsValid(on.FakeRagdoll) or on:InVehicle()
		if not gone and now > (self.settle or 0) then
			if self.settle then
				-- they have come to a stand on it: from here on every inch counts
				self.settle = nil
				if on:GetPos():Distance(self.at or pos) < 12 then self.at = on:GetPos() end
			end
			gone = on:GetPos():Distance(self.at or pos) > 9
			if not gone and not on:IsOnGround() then self.airAt = self.airAt or now gone = now - self.airAt > 0.12 else self.airAt = nil end
		end
		if gone then M.Boom(self, on) end
		return true
	end
	if pfm then
		-- in somebody's hand
		local o = self:GetPhysicsObject()
		if self:IsPlayerHolding() or IsValid(o) and o:GetVelocity():LengthSqr() > 200 then
			for _, p in player.Iterator() do
				local w = p:GetActiveWeapon()
				if IsValid(w) and w.CarryEnt == self then M.Boom(self, p, "rhand") return true end
			end
		end
	end
	local reach = pfm and 9 or 11
	local top = pos + self:GetUp() * (pfm and 0.3 or 2.1)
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
			local limb = self:Touched(e, top, pfm and 3 or 2.4)
			if limb then
				local who = hg.RagdollOwner and hg.RagdollOwner(e)
				who = IsValid(who) and who:IsPlayer() and who:Alive() and who.FakeRagdoll == e and who or nil
				M.Boom(self, who, limb, e)
				return true
			end
		elseif e:IsNPC() and e:GetPos():DistToSqr(pos) < 200 then M.Boom(self) return true end
	end
	return true
end