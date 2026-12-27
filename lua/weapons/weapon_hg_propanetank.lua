if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Propane Tank"
SWEP.Instructions = "A tank of compressed propane.\n\nLMB to attack, hold it for a heavy blow.\nRMB to block.\nRMB + LMB for a second blow, hold them to throw it.\nR to open the valve, then LMB lets the gas out. There are about five seconds of it, and it pushes you back."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_junk/propane_tank001a.mdl"
SWEP.WorldModelReal = "models/weapons/tfa_nmrih/v_tool_extinguisher.mdl"
SWEP.WorldModelExchange = "models/props_junk/propane_tank001a.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/propanet.png")
	SWEP.IconOverride = "melgun/propanet.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "Idle",
	deploy = "Draw",
	attack = "Attack_Quick",
	attack2 = "HoseSpray",
	equip = "HoseEquip",
	holster = "HoseUnquip",
}

SWEP.HoldType = "revolver"
SWEP.HoldPos = Vector(-15, 1, 2)
SWEP.HoldAng = Angle(0, 0, 0)
SWEP.basebone = 93
SWEP.weaponPos = Vector(0.7, 0, 0.3)
SWEP.weaponAng = Angle(-110, 10, -90)
SWEP.modelscale = 0.9
SWEP.setlh = true
SWEP.TwoHanded = true
SWEP.weight = 4

SWEP.AttackTime = 0.45
SWEP.AnimTime1 = 1.9
SWEP.WaitTime1 = 1.3
SWEP.ViewPunch1 = Angle(1, 2, 0)
SWEP.Attack2Time = 0.25
SWEP.AnimTime2 = 1
SWEP.WaitTime2 = 0.8
SWEP.ViewPunch2 = Angle(0, 0, -2)
SWEP.attack_ang = Angle(0, 0, -15)
SWEP.sprint_ang = Angle(15, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 38
SWEP.DamageSecondary = 15
SWEP.PenetrationPrimary = 6
SWEP.PenetrationSecondary = 4
SWEP.MaxPenLen = 5
SWEP.PenetrationSizePrimary = 3
SWEP.PenetrationSizeSecondary = 1.25
SWEP.StaminaPrimary = 45
SWEP.StaminaSecondary = 15
SWEP.AttackLen1 = 65
SWEP.AttackLen2 = 30

SWEP.AttackHit = "Canister.ImpactHard"
SWEP.Attack2Hit = "Canister.ImpactHard"
SWEP.AttackHitFlesh = "Flesh.ImpactHard"
SWEP.Attack2HitFlesh = "Flesh.ImpactHard"
SWEP.DeploySnd = "physics/metal/metal_grenade_impact_soft1.wav"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.01
SWEP.AttackRads = 60
SWEP.AttackRads2 = 0
SWEP.SwingAng = -30
SWEP.SwingAng2 = 0
SWEP.MinSensivity = 0.75

SWEP.bloodID = 3

SWEP.HoldToThrow = true
SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.InspectKind = "shake"
SWEP.MeleeMaterial = "metal"
SWEP.MeleeSize = 5
SWEP.ThrowSpeed = 480
SWEP.GasTime = 5
SWEP.GasPush = 75
SWEP.GasReach = 256

function SWEP:CustomBlockAnim(pos, ang)
	if self:GetBlocking() then
		pos.z, pos.y = pos.z - 5, pos.y - 5
		ang.y, ang.r = ang.y + 30, ang.r - 60
	end
	return true
end

function SWEP:GasMode()
	return self:GetNetVar("gasmode", false)
end

function SWEP:Reload()
	local ply = self:GetOwner()
	if not ply:KeyPressed(IN_RELOAD) or (self.nextMode or 0) > CurTime() or self:GetInAttack() then return end
	self.nextMode = CurTime() + 0.8
	if CLIENT then return end
	self:SetNetVar("gasmode", not self:GasMode())
	self:SetNetVar("gasflow", false)
	self:PlayAnim(self:GasMode() and "equip" or "holster", 1, false, nil, false, true)
	self:EmitSound("buttons/lever7.wav", 60, self:GasMode() and 130 or 110, 0.6)
end

function SWEP:PrimaryAttack()
	if self:GasMode() then return end
	return baseclass.Get("weapon_hg_prop").PrimaryAttack(self)
end

local function Cool(org, step)
	if org.temperature then org.temperature = math.max(org.temperature - step, math.min(org.temperature, 26)) end
	if org.holdingbreath or not org.o2 then return end
	org.o2[1] = math.max(0, org.o2[1] - 0.8 * step)
	org.is_sprayed_at = true
	return true
end

function SWEP:PropThink(ply)
	self.gasLean = Lerp(math.min(FrameTime() * 6, 1), self.gasLean or 0, self:GasMode() and 1 or 0)
	if CLIENT then return end
	local on = self:GasMode() and hg.KeyDown(ply, IN_ATTACK) and not hg.KeyDown(ply, IN_ATTACK2) and ply:GetActiveWeapon() == self
	self.Gas = self.Gas or self.GasTime
	if on and self.Gas <= 0 then
		on = false
		if (self.nextClick or 0) < CurTime() then
			self.nextClick = CurTime() + 0.5
			self:EmitSound("buttons/lever1.wav", 55, 140, 0.5)
		end
	end
	if on ~= self:GetNetVar("gasflow", false) then self:SetNetVar("gasflow", on) end
	if not on or (self.nextGas or 0) > CurTime() then return end
	self.nextGas = CurTime() + 0.1
	self.Gas = self.Gas - 0.1

	local aim = ply:GetAimVector()
	local push = Vector(-aim.x, -aim.y, -aim.z * 0.3) * self.GasPush
	local body = hg.GetCurrentCharacter(ply)
	if IsValid(ply.FakeRagdoll) then
		local phys = body:GetPhysicsObject()
		if IsValid(phys) then phys:AddVelocity(push) end
	else
		ply:SetVelocity(push)
	end

	local tr = hg.eyeTrace(ply, self.GasReach)
	local done = {}
	for _, ent in ipairs(ents.FindInSphere(tr.HitPos, 32)) do
		local hit = ent:IsPlayer() and ent or hg.RagdollOwner and hg.RagdollOwner(ent)
		if IsValid(hit) and hit:IsPlayer() and hit ~= ply and hit:Alive() and hit.organism and not done[hit] then
			done[hit] = true
			if Cool(hit.organism, 0.1) and not hit.organism.otrub and math.random(1, 8) == 1 then
				hit:Notify("", 5, "coughing", nil, function() hg.organism.module.random_events.TriggerRandomEvent(hit, "Cough") end, color_white)
			end
		elseif ent:GetClass() == "vfire" and self.Gas > 0 then
			-- into a flame: the fire comes back along the jet
			self:SetNetVar("gasflow", false)
			hg.PropGas.Start(self, math.Rand(0.8, 1.6), true, ply)
			self.Gas = 0.1
			return
		end
	end
end

function SWEP:ModelAnimAdd(model, pos, ang)
	local k = self.gasLean or 0
	if k < 0.01 then return pos, ang end
	pos = pos + (ang:Up() * -11 + ang:Forward() * 3 + ang:Right() * -1) * k
	ang:RotateAroundAxis(ang:Forward(), 7 * k)
	ang:RotateAroundAxis(ang:Up(), 3 * k)
	ang:RotateAroundAxis(ang:Right(), 10 * k)
	return pos, ang
end

if CLIENT then
	local function Hush(self)
		if self.gasSound then self.gasSound:Stop() self.gasSound = nil end
	end

	function SWEP:DrawPostWorldModel()
		if not self:GetNetVar("gasflow", false) then Hush(self) return end
		if not self.gasSound then
			self.gasSound = CreateSound(self, "ambient/gas/steam_loop1.wav")
			self.gasSound:SetSoundLevel(82)
			self.gasSound:PlayEx(1, 95)
		end
		if (self.nextPuff or 0) > CurTime() then return end
		self.nextPuff = CurTime() + 0.02
		local held, ply = self.worldModel2, self:GetOwner()
		if not IsValid(held) or not IsValid(ply) then return end
		local eye = ply:EyeAngles()
		local at = held:GetPos() + eye:Forward() * 11 + eye:Right() * 6 - eye:Up() * 0.5
		local to = hg.eyeTrace(ply, self.GasReach)
		local dir = (to and to.HitPos or at + eye:Forward() * 200) - at
		dir:Normalize()
		local em = ParticleEmitter(at)
		if not em then return end
		for i = 1, 2 do hg.PropGas.Puff(em, at, dir, math.Rand(700, 1000), math.Rand(26, 46), math.Rand(0.28, 0.5), 120) end
		em:Finish()
	end

	function SWEP:Holster(...)
		Hush(self)
		return baseclass.Get("weapon_hg_prop").Holster(self, ...)
	end

	function SWEP:OnRemove(...)
		Hush(self)
		local base = baseclass.Get("weapon_hg_prop").OnRemove
		if base then return base(self, ...) end
	end
end

function SWEP:SaveProp(prop)
	local left, fuse, owner = hg.PropGas.Left(self)
	if left then
		hg.PropGas.Stop(self)
		hg.PropGas.Start(prop, left, fuse, owner)
	end
	if self.Gas and self.Gas <= 0 or self.Empty then prop.hgGasEmpty, prop.babahnut = true, true end
	return { gas = self.Gas }
end

function SWEP:LoadProp(prop, state)
	self.Gas = prop.hgGasEmpty and 0 or state.gas
end
