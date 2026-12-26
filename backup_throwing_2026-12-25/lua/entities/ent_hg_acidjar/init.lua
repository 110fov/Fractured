AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

local BREAK_SOUNDS = {
	"physics/glass/glass_largesheet_break1.wav",
	"physics/glass/glass_largesheet_break2.wav",
	"physics/glass/glass_largesheet_break3.wav",
}

local IMPACT_SOUNDS = {
	"physics/glass/glass_impact_bullet1.wav",
	"physics/glass/glass_impact_bullet2.wav",
	"physics/glass/glass_impact_bullet3.wav",
	"physics/glass/glass_impact_bullet4.wav",
}

function ENT:Initialize()
	self:SetModel(self.Model)
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)
	self:SetUseType(USE_TOGGLE)
	self:DrawShadow(true)

	self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
	timer.Simple(0.1, function()
		if not IsValid(self) then return end
		self:SetCollisionGroup(COLLISION_GROUP_NONE)
	end)

	local phys = self:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetMass(2)
		phys:Wake()
		phys:EnableMotion(true)
	end

	self.CreateTime = CurTime()
end

function ENT:Use(ply)
	if self.Broken or self:IsPlayerHolding() then return end
	ply:PickupObject(self)
	self.owner = ply
end

function ENT:PhysicsCollide(data)
	if self.Broken then return end

	if data.Speed > self.BreakSpeed then
		-- Changing solid/collision inside a physics callback can crash the server,
		-- so shatter on the next Think frame instead.
		self.BreakQueued = true
		self:NextThink(CurTime())
	elseif data.Speed > 20 then
		self:EmitSound(IMPACT_SOUNDS[math.random(#IMPACT_SOUNDS)], 55, math.random(95, 105))
	end
end

function ENT:Explode()
	self:Shatter()
end

function ENT:Shatter()
	if self.Broken then return end
	self.Broken = true
	self.Exploded = true

	local pos = self:GetPos()

	self:EmitSound(BREAK_SOUNDS[math.random(#BREAK_SOUNDS)], 80, math.random(95, 105))
	hg.EmitAISound(pos, 512, 12, 1)

	local phys = self:GetPhysicsObject()
	if IsValid(phys) then
		phys:EnableMotion(false)
	end

	self:SetMoveType(MOVETYPE_NONE)
	self:SetSolid(SOLID_NONE)
	self:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	self:SetPos(pos)
	self:SetAngles(Angle(0, math.random(0, 360), 0))
	self:SetNWBool("broken", true)

	self.NextAcidTick = 0
	self:NextThink(CurTime())

	timer.Simple(self.AcidLife, function()
		if IsValid(self) then self:Remove() end
	end)
end

local acidTrace = {
	mask = MASK_SOLID_BRUSHONLY,
}

function ENT:ApplyAcidDamage()
	local pos = self:GetPos() + vector_up * 8
	local attacker = IsValid(self.owner) and self.owner or self
	local infl = self

	acidTrace.filter = self
	acidTrace.start = pos

	for _, ent in ipairs(ents.FindInSphere(pos, self.AcidRadius)) do
		local alive = (ent:IsPlayer() and ent:Alive()) or ((ent:IsNPC() or ent:IsNextBot()) and ent:Health() > 0)
		if alive then
			acidTrace.endpos = ent:WorldSpaceCenter()
			local tr = util.TraceLine(acidTrace)
			if not tr.Hit then
				local dmg = DamageInfo()
				dmg:SetDamage(self.AcidDamage)
				dmg:SetDamageType(DMG_ACID)
				dmg:SetAttacker(attacker)
				dmg:SetInflictor(infl)
				dmg:SetDamagePosition(ent:WorldSpaceCenter())
				ent:TakeDamageInfo(dmg)
			end
		end
	end
end

function ENT:Think()
	if CLIENT then return end

	if self.BreakQueued and not self.Broken then
		self:Shatter()
		return true
	end

	if not self.Broken then
		-- Thrown jars get self.timer from SWEP:Throw.
		if self.timer and (CurTime() - self.timer) >= self.timeToBoom then
			self:Shatter()
			return true
		end

		-- Dropped/unarmed jar safety net.
		if not self.timer and self.CreateTime and (CurTime() - self.CreateTime) > 90 then
			self:Shatter()
			return true
		end

		self:NextThink(CurTime() + 0.1)
		return true
	end

	local now = CurTime()
	if now >= (self.NextAcidTick or 0) then
		self.NextAcidTick = now + self.AcidTick
		self:ApplyAcidDamage()
	end

	self:NextThink(now + 0.1)
	return true
end
