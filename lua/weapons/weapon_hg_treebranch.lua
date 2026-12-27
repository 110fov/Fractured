if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_bat"
SWEP.PrintName = "Tree Branch"
SWEP.Instructions = "A thick branch off a tree. Heavy, and it will not last: after a few hits it starts to crack, and when it goes, it goes in splinters.\n\nLMB to attack.\nRMB to block."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true

SWEP.WorldModel = "models/fractured/tree_branch.mdl"
SWEP.WorldModelExchange = "models/fractured/tree_branch.mdl"
SWEP.weight = 1.7

SWEP.MeleeMaterial = "wood"
SWEP.MeleeSize = 4

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/fractured/tree_branch.png")
	SWEP.IconOverride = "vgui/fractured/tree_branch.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.DamagePrimary = 23
SWEP.StaminaPrimary = 22
SWEP.AnimTime1 = 1.4
SWEP.WaitTime1 = 1.02

-- a few hits do nothing to it. After that every one may be its last, each more likely than the one before
SWEP.SoundHits = 4
SWEP.BreakStep = 0.07
SWEP.CutChance = 0.12

SWEP.AttackHit = "physics/wood/wood_plank_impact_hard1.wav"
SWEP.DeploySnd = "physics/wood/wood_plank_impact_soft2.wav"

if CLIENT then return end

local SPLINTERS = { "models/fractured/wood_splinter1.mdl", "models/fractured/wood_splinter2.mdl", "models/fractured/wood_splinter3.mdl" }
for _, m in ipairs(SPLINTERS) do util.PrecacheModel(m) end
util.PrecacheModel("models/fractured/tree_branch_a.mdl")
util.PrecacheModel("models/fractured/tree_branch_b.mdl")

-- a cut at the place it hit, through the same door as a knife's: it bleeds and it shows
local function Cut(wep, owner, ent, pos, dir, dmg)
	local d = DamageInfo()
	d:SetAttacker(owner)
	d:SetInflictor(wep)
	d:SetDamage(dmg)
	d:SetDamageType(DMG_SLASH)
	d:SetDamageForce(dir * dmg)
	d:SetDamagePosition(pos)
	wep:DealMeleeDamage(ent, d)
end

function SWEP:PrimaryAttackAdd(ent, trace)
	local owner = self:GetOwner()
	if not IsValid(owner) then return end
	local soft = IsValid(ent) and self:IsEntSoft(ent)
	-- a stub or a loose piece of bark catches skin now and then
	if soft and math.Rand(0, 1) < self.CutChance then Cut(self, owner, ent, trace.HitPos, trace.Normal, 9) end
	self:Wear(soft and 1 or 1.4, ent, trace)
end

function SWEP:Wear(much, ent, trace)
	if self.broken then return end
	self.worn = (self.worn or 0) + much
	local past = self.worn - self.SoundHits
	if past <= 0 then return end
	local owner = self:GetOwner()
	if math.Rand(0, 1) < past * self.BreakStep then return self:Shatter(ent, trace) end
	self:EmitSound("physics/wood/wood_strain" .. math.random(2, 4) .. ".wav", 62, math.random(112, 128), 0.75)
	if not self.told and IsValid(owner) and owner.Notify then
		self.told = true
		owner:Notify("The branch is cracking. It won't take much more.", 10)
	end
end

local function Half(model, pos, ang, vel)
	local p = ents.Create("prop_physics")
	if not IsValid(p) then return end
	p:SetModel(model)
	p:SetPos(pos)
	p:SetAngles(ang)
	p:Spawn()
	p:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	local phys = p:GetPhysicsObject()
	if IsValid(phys) then phys:SetVelocity(vel) phys:AddAngleVelocity(VectorRand() * 260) end
	SafeRemoveEntityDelayed(p, 60)
end

function SWEP:Shatter(ent, trace)
	if self.broken then return end
	self.broken = true
	local owner = self:GetOwner()
	local at = trace and trace.HitPos or IsValid(owner) and owner:GetShootPos() + owner:GetAimVector() * 24 or self:GetPos()
	local dir = trace and trace.Normal or IsValid(owner) and owner:GetAimVector() or vector_up
	local back = -dir

	sound.Play("physics/wood/wood_plank_break" .. math.random(1, 4) .. ".wav", at, 82, math.random(88, 98))
	sound.Play("physics/wood/wood_furniture_break" .. math.random(1, 2) .. ".wav", at, 74, math.random(108, 118), 0.7)
	local fx = EffectData()
	fx:SetOrigin(at)
	fx:SetNormal(back)
	util.Effect("hg_branch_burst", fx, true, true)

	if IsValid(owner) and owner:IsPlayer() then
		-- whoever it broke on is full of splinters
		if IsValid(ent) and self:IsEntSoft(ent) then
			local side = dir:Cross(vector_up)
			for i = 1, math.random(2, 4) do
				Cut(self, owner, ent, at + side * math.Rand(-3.5, 3.5) + vector_up * math.Rand(-4, 4), dir, math.random(6, 10))
			end
		end
		-- and sometimes whoever held it
		if owner.organism and math.random(3) == 1 then
			hg.organism.AddWoundManual(owner, 9, vector_origin, angle_zero, "ValveBiped.Bip01_R_Hand", CurTime() + 900)
			owner:Notify("Splinters went into my hand!", 10)
		end
		if owner.ViewPunch then owner:ViewPunch(Angle(-4, 2, 0)) end
	end

	local ang = dir:Angle()
	ang:RotateAroundAxis(ang:Right(), 90)
	local push = IsValid(owner) and owner:GetVelocity() or vector_origin
	Half("models/fractured/tree_branch_a.mdl", at + back * 14, ang, push + back * 40 + vector_up * 60)
	Half("models/fractured/tree_branch_b.mdl", at + back * 4, ang, push + dir * 90 + vector_up * 130 + VectorRand() * 40)
	for i = 1, math.random(2, 4) do
		local s = ents.Create("weapon_hg_splinter")
		if IsValid(s) then
			s:SetPos(at + back * 6 + VectorRand() * 4)
			s:SetAngles(AngleRand())
			s:Spawn()
			s.IsSpawned = true
			s.init = true
			local phys = s:GetPhysicsObject()
			if IsValid(phys) then phys:SetVelocity(back * math.Rand(20, 90) + vector_up * math.Rand(60, 160) + VectorRand() * 90) phys:AddAngleVelocity(VectorRand() * 500) end
			-- they do not lie there for the rest of the night
			timer.Simple(180, function() if IsValid(s) and not IsValid(s:GetOwner()) then s:Remove() end end)
		end
	end

	-- (out of the hands first: what is swung is still being worked on this tick)
	if IsValid(owner) and owner:IsPlayer() then owner:SelectWeapon("weapon_hands_sh") end
	timer.Simple(0, function() if IsValid(self) then self:Remove() end end)
end

-- it wears as well when it stops another weapon, or is stopped by one
hook.Add("HG_MeleeBlocked", "hg_treebranch", function(attacker, victim)
	for _, ply in ipairs({ attacker, victim }) do
		local wep = IsValid(ply) and ply:IsPlayer() and ply:GetActiveWeapon()
		if IsValid(wep) and wep:GetClass() == "weapon_hg_treebranch" then
			timer.Simple(0, function() if IsValid(wep) and wep:GetOwner() == ply then wep:Wear(1.2) end end)
		end
	end
end)