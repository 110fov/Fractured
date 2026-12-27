-- What all the things from homigrad/sh_prop_weapons.lua share: they break after some hits, are
-- thrown as the real prop, and are the real prop again when they are let go of.
--
-- HitSounds = { ... }          one of them for every blow
-- BreakHits = { from, to }     so many blows and it is in pieces; BreakSounds, Chunks
-- BreakInto = class            what is left in the hand
-- HoldToThrow = true           RMB + LMB tapped: the second blow, held: thrown (big things)
--                              without it RMB + LMB throws at once (bottles)
-- ThrowSpeed                   and hg.ThrownPropDamage does the rest by its weight
-- OnPropHit(ent, trace)        true: it does not count as a blow
-- PropThink()                  every tick in their hands
-- SaveProp(prop) / LoadProp(prop, state)   what it remembers on the floor
if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_melee"
SWEP.PrintName = "Prop"
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = false
SWEP.AdminOnly = false

SWEP.IsPropWeapon = true
SWEP.ViewModel = ""
SWEP.NoHolster = true
SWEP.HolsterIgnored = true
SWEP.Ignorebelt = true
SWEP.Concealed = false
SWEP.setrh = true
SWEP.DamageType = DMG_CLUB
SWEP.AttackPos = Vector(0, 0, 0)
SWEP.ThrowSpeed = 700
SWEP.HOLD = 0.3

local function Base() return baseclass.Get("weapon_melee") end

function SWEP:InitAdd()
	for _, list in ipairs({ self.HitSounds or {}, self.BreakSounds or {} }) do
		for _, s in ipairs(list) do util.PrecacheSound(s) end
	end
end

function SWEP:CanSecondaryAttack()
	return true
end

function SWEP:PrimaryAttack()
	local ply = self:GetOwner()
	local list = self.HitSounds
	if list then self.AttackHit = list[math.random(#list)] end
	if self.HoldToThrow and IsValid(ply) and ply:IsPlayer() and hg.KeyDown(ply, IN_ATTACK2) then
		if not self.propAt and IsFirstTimePredicted() and not self:GetInAttack() then self.propAt = CurTime() end
		return
	end
	return Base().PrimaryAttack(self)
end

function SWEP:ThinkAdd()
	if not IsValid(self:GetOwner()) then return end
	local at = self.propAt
	if at and (SERVER or IsFirstTimePredicted()) then
		local ply = self:GetOwner()
		if not hg.KeyDown(ply, IN_ATTACK2) then
			self.propAt, self.propDone = nil, nil
		elseif not hg.KeyDown(ply, IN_ATTACK) then
			self.propAt = nil
			if not self.propDone then self:SecondaryAttack(true) end
			self.propDone = nil
		elseif not self.propDone and CurTime() - at > self.HOLD and not self:GetInAttack() then
			self.propThrow, self.ArmThrow = CurTime() + 1.5, true
			self:SecondaryAttack(true)
			self.ArmThrow = nil
			self.propDone = self:GetInAttack()
		end
	end
	if self.PropThink then self:PropThink(self:GetOwner()) end
end

-- (server: the hand is all the way forward)
function SWEP:CustomAttack2()
	if self.HoldToThrow and (self.propThrow or 0) < CurTime() then
		if self.SecondBlow then self:SecondBlow(self:GetOwner()) end
		return
	end
	self.propThrow = nil
	local ply = self:GetOwner()
	local eye = select(1, hg.eye(ply, 60, hg.GetCurrentCharacter(ply)))
	local aim = ply:GetAimVector()
	local ang = ply:EyeAngles()
	local prop = hg.WeaponToProp(self, eye - aim * 2, ang, ply)
	if not IsValid(prop) then return end
	local phys = prop:GetPhysicsObject()
	if IsValid(phys) then
		phys:Wake()
		phys:SetVelocity(aim * self.ThrowSpeed)
		phys:AddAngleVelocity(VectorRand() * 320)
	end
	prop:SetPhysicsAttacker(ply, 5)
	prop.owner = ply
	-- (the caller moves it into the hand: weapon_melee.lua, hg.ThrownFromHand)
	hg.lastThrowable = prop
	ply.hgThrownEnt, ply.hgThrewAt = prop, CurTime()
	timer.Simple(0, function() if IsValid(prop) and hg.NoteThrownProp then hg.NoteThrownProp(prop, ply) end end)
	ply:ViewPunch(Angle(2, 0, -7))
	ply:EmitSound("weapons/slam/throw.wav", 55, self.HoldToThrow and math.random(78, 88) or math.random(95, 105))
	ply:SelectWeapon("weapon_hands_sh")
	self:Remove()
	return true
end

function SWEP:PropHit(ent, trace)
	if CLIENT or self.propGone or not trace or not trace.Hit then return end
	if (self.nextPropHit or 0) > CurTime() then return end
	self.nextPropHit = CurTime() + 0.5
	if self.OnPropHit and self:OnPropHit(ent, trace) then return end
	if not self.BreakHits then return end
	self.hitsLeft = (self.hitsLeft or math.random(self.BreakHits[1], self.BreakHits[2])) - 1
	if self.hitsLeft <= 0 then self:BreakProp(trace) end
end

function SWEP:PrimaryAttackAdd(ent, trace)
	self:PropHit(ent, trace)
end

function SWEP:SecondaryAttackAdd(ent, trace)
	self:PropHit(ent, trace)
end

function SWEP:BreakProp(trace)
	if CLIENT or self.propGone then return end
	self.propGone = true
	local owner = self:GetOwner()
	local pos, normal = trace.HitPos, trace.HitNormal or vector_up
	for _, s in ipairs(self.BreakSounds or {}) do sound.Play(s, pos, 78, math.random(94, 106)) end
	hg.PropChunks(self.Chunks, pos + normal * 5, normal * 50, 25)
	if self.OnBreak then self:OnBreak(trace) end
	if IsValid(owner) and owner:IsPlayer() then
		if self.BreakInto then owner:Give(self.BreakInto) end
		owner:SelectWeapon(self.BreakInto or "weapon_hands_sh")
	end
	self:Remove()
end

function SWEP:SaveProp(prop)
	return { hits = self.hitsLeft, fill = self.Fill }
end

function SWEP:LoadProp(prop, state)
	self.hitsLeft, self.Fill = state.hits, state.fill
end