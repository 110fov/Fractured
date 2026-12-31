AddCSLuaFile()
-- An empty can somebody threw (homigrad/sh_empty_throw.lua). It flies like the briefcase, but there
-- is nothing in it: a bruise, a step back, and it rolls away
ENT.Type = "anim"
ENT.Base = "ent_hg_briefcase"
ENT.PrintName = "Empty can"
ENT.Category = "ZCity Other"
ENT.Spawnable = false
ENT.Model = "models/fractured/pepperspray.mdl"
ENT.Damage = 3 -- (the briefcase: 17)
ENT.BreakBoneMul = 0
ENT.PainMultiplier = 0.6
ENT.Penetration = 0
ENT.hgEmptyCan = true

if CLIENT then return end

function ENT:Initialize()
	self.BaseClass.Initialize(self)
	local phys = self:GetPhysicsObject()
	if IsValid(phys) then phys:SetMass(1) phys:SetMaterial("metal") end
	SafeRemoveEntityDelayed(self, 60)
end

function ENT:Launch(...)
	self.BaseClass.Launch(self, ...)
	if self.sound then self.sound:SetSoundLevel(56) self.sound:ChangeVolume(0.25) self.sound:ChangePitch(150) end
end

local SAY = { "Ow! Did they just throw a can at me?", "What the- a can?!", "Ow, my head!" }

function ENT:Strike(ent, at, dir)
	if self.struck and self.struck > CurTime() - 0.3 then return end
	self.struck = CurTime()
	local owner = self.owner
	local who = ent:IsPlayer() and ent or hg.RagdollOwner(ent)
	who = IsValid(who) and who:IsPlayer() and who or nil
	local onHead = self.HeadOf(who or ent):DistToSqr(at) < 14 * 14
	self:EndFlight()

	-- (a can never takes anybody off their feet: hg_stumble.lua)
	if who then who.hgNoStumble = CurTime() + 1 end
	local info = DamageInfo()
	info:SetAttacker(IsValid(owner) and owner or self)
	info:SetInflictor(self)
	info:SetDamage(onHead and self.Damage or self.Damage * 0.5)
	info:SetDamageType(DMG_CLUB)
	info:SetDamageForce(dir * self.Damage)
	info:SetDamagePosition(at)
	ent:TakeDamageInfo(info)
	self:EmitSound("physics/metal/soda_can_impact_hard" .. math.random(3) .. ".wav", 74, math.random(94, 106), 1, CHAN_AUTO)

	if who and who:Alive() and onHead then
		who:ViewPunch(Angle(-6, math.Rand(-5, 5), math.Rand(-4, 4)))
		local org = who.organism
		if org and not org.otrub then
			org.painadd = (org.painadd or 0) + 6
			org.disorientation = math.max(org.disorientation or 0, 0.5)
			who:Notify(SAY[math.random(#SAY)], 6, "can_hit", 0)
		end
		if not IsValid(who.FakeRagdoll) then
			local MC = hg.MeleeCombat
			if MC and MC.StumbleBack and MC.StumbleBack(who, who:GetPos() - dir * 40, 0.6) then
				net.Start("hg_can_hit") net.WriteEntity(who) net.WriteBool(math.random(2) == 1) net.SendPVS(who:GetPos())
			end
		end
	end

	-- off the skull and up, spinning
	local phys = self:GetPhysicsObject()
	if IsValid(phys) then
		self:SetPos(at - dir * 7 + Vector(0, 0, 3))
		phys:SetVelocity(dir * math.Rand(-150, -90) + dir:Cross(vector_up) * math.Rand(-80, 80) + Vector(0, 0, math.Rand(170, 230)))
		phys:SetAngleVelocity(VectorRand() * 1100)
	end
end

function ENT:PhysicsCollide(data, phys)
	self.nextThud = math.huge -- (the briefcase's own thud)
	self.BaseClass.PhysicsCollide(self, data, phys)
	if data.Speed > 40 and (self.nextTin or 0) < CurTime() then
		self.nextTin = CurTime() + 0.09
		local hard = data.Speed > 220
		self:EmitSound("physics/metal/soda_can_impact_" .. (hard and "hard" or "soft") .. math.random(3) .. ".wav", hard and 68 or 60, math.random(94, 108), math.Clamp(data.Speed / 300, 0.3, 1), CHAN_AUTO)
	end
end

function ENT:Use() end