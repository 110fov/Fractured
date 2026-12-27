if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_hg_prop"
SWEP.PrintName = "Teapot"
SWEP.Instructions = "A teapot, sometimes with water in it, sometimes the water is still boiling.\n\nLMB to attack.\nRMB to block.\nRMB + LMB to throw.\nLook straight down to pour it out."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.WorldModel = "models/props_interiors/pot01a.mdl"
SWEP.WorldModelReal = "models/weapons/tfa_nmrih/v_me_hatchet.mdl"
SWEP.WorldModelExchange = "models/props_interiors/pot01a.mdl"

if CLIENT then
	SWEP.WepSelectIcon = Material("melgun/teapot.png")
	SWEP.IconOverride = "melgun/teapot.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.AnimList = {
	idle = "Idle",
	deploy = "Draw",
	attack = "Attack_Quick",
	attack2 = "Shove",
}

SWEP.HoldType = "melee"
SWEP.HoldPos = Vector(-12, 0, 5)
SWEP.HoldAng = Angle(0, 0, 0)
SWEP.basebone = 94
SWEP.weaponPos = Vector(4, 0, -5)
SWEP.weaponAng = Angle(0, -270, -85)
SWEP.setlh = false
SWEP.TwoHanded = false
SWEP.weight = 1.5

SWEP.AttackTime = 0.4
SWEP.AnimTime1 = 1
SWEP.WaitTime1 = 1
SWEP.ViewPunch1 = Angle(0, -5, 3)
SWEP.attack_ang = Angle(0, 0, 0)
SWEP.sprint_ang = Angle(15, 0, 0)

SWEP.DamageType = DMG_CLUB
SWEP.DamagePrimary = 14
SWEP.DamageSecondary = 8
SWEP.PenetrationPrimary = 1.3
SWEP.PenetrationSecondary = 0.9
SWEP.MaxPenLen = 4
SWEP.PenetrationSizePrimary = 1
SWEP.PenetrationSizeSecondary = 2
SWEP.BleedMultiplier = 1
SWEP.PainMultiplier = 0.5
SWEP.BreakBoneMul = 0.26
SWEP.StaminaPrimary = 15
SWEP.StaminaSecondary = 7
SWEP.AttackLen1 = 45
SWEP.AttackLen2 = 35

SWEP.AttackHit = "SolidMetal.ImpactHard"
SWEP.Attack2Hit = "SolidMetal.ImpactHard"
SWEP.AttackHitFlesh = "Flesh.ImpactHard"
SWEP.Attack2HitFlesh = "Flesh.ImpactHard"
SWEP.DeploySnd = "SolidMetal.ImpactHard"

SWEP.AttackPos = Vector(0, 0, 0)
SWEP.AttackTimeLength = 0.15
SWEP.Attack2TimeLength = 0.1
SWEP.AttackRads = 30
SWEP.AttackRads2 = 65
SWEP.SwingAng = -90
SWEP.SwingAng2 = 0
SWEP.BlockTier = 2

SWEP.ArmThrow = true
SWEP.HolsterLarge = true
SWEP.NoBelt = true
SWEP.InspectKind = "pan"
SWEP.MeleeMaterial = "metal"
SWEP.MeleeSize = 2
SWEP.ThrowSpeed = 950
SWEP.WaterTime = 6
SWEP.PourPitch = 80
SWEP.SpoutPos = Vector(5, -7, 1)

local function Victim(ent)
	if not IsValid(ent) then return end
	local ply = ent:IsPlayer() and ent or hg.RagdollOwner and hg.RagdollOwner(ent)
	if IsValid(ply) and ply:IsPlayer() and ply:Alive() and ply.organism then return ply end
end

if SERVER then
	-- one in four is empty, one in four boils
	function SWEP:Roll()
		if self.Water then return end
		local roll = math.random()
		self.Water = roll < 0.25 and 0 or self.WaterTime
		self.Boils = roll >= 0.25 and roll < 0.5
		self:SetNWBool("steam", self.Boils and self.Water > 0)
	end

	function SWEP:Initialize()
		baseclass.Get("weapon_hg_prop").Initialize(self)
		timer.Simple(0.1, function() if IsValid(self) then self:Roll() end end)
	end

	function SWEP:SaveProp(prop)
		self:Roll()
		-- (it runs out where it lies)
		return { water = self.Water, boils = self.Boils, at = CurTime() }
	end

	function SWEP:LoadProp(prop, state)
		if state.water then
			self.Water, self.Boils = state.water, state.boils and CurTime() - state.at < 90
			self:SetNWBool("steam", self.Boils and self.Water > 0)
		end
	end

	-- k: 1 for a whole swing of it
	function SWEP:Scald(ply, k, at)
		local org, L = ply.organism, hg.Liquid
		local face = L.HeadAt(ply, at, 14) == ply
		org.painadd = (org.painadd or 0) + 30 * k * (face and 1.4 or 1)
		org.temperature = math.min((org.temperature or 36.7) + 1.2 * k, 42)
		org.adrenalineAdd = (org.adrenalineAdd or 0) + 0.3 * k
		org.fearadd = math.max(org.fearadd or 0, 1)
		local now = CurTime()
		if (ply.hgScaldNext or 0) < now then
			ply.hgScaldNext = now + 0.5
			org.burns = (org.burns or 0) + 1
			sound.Play("ambient/levels/canals/toxic_slime_sizzle2.wav", at, 70, math.random(105, 118), 0.7)
			if face then L.Face(ply, L.HOT, 1, 60) end
		end
		if (ply.hgScaldCry or 0) < now and not org.otrub then
			ply.hgScaldCry = now + 1.3
			local female = ThatPlyIsFemale and ThatPlyIsFemale(ply)
			hg.GetCurrentCharacter(ply):EmitSound("vo/npc/" .. (female and "female" or "male") .. "01/pain0" .. math.random(7, 9) .. ".wav", 85, math.random(96, 104))
		end
	end

	function SWEP:OnPropHit(ent, trace)
		self:Roll()
		if self.Water <= 0 then return true end
		local ply, L = self:GetOwner(), hg.Liquid
		self.Water = math.max(self.Water - 1.5, 0)
		self:SetNWBool("steam", self.Boils and self.Water > 0)
		L.Splash(ply:EyePos() + ply:GetAimVector() * 14 - vector_up * 6, trace.HitPos, L.WATER)
		local hit = Victim(ent)
		if self.Boils and hit then self:Scald(hit, 1, trace.HitPos) end
		return true
	end

	function SWEP:PropThink(ply)
		local now = CurTime()
		local pour = (self.Water or 0) > 0 and ply:EyeAngles().p >= self.PourPitch and ply:GetActiveWeapon() == self and not IsValid(ply.FakeRagdoll) and not self:GetInAttack()
		if pour ~= self:GetNWBool("pour", false) then
			self:SetNWBool("pour", pour)
			self.pouredAt = now
		end
		if not pour or now - self.pouredAt < 0.25 then return end
		local step = now - self.pouredAt
		self.pouredAt = now
		self.Water = math.max(self.Water - step, 0)
		if not self.Boils then return end
		if self.Water <= 0 then self:SetNWBool("steam", false) end
		local tr = hg.eyeTrace(ply, 150)
		local done = {}
		for _, ent in ipairs(ents.FindInSphere(tr.HitPos, 28)) do
			local hit = Victim(ent)
			if hit and hit ~= ply and not done[hit] then
				done[hit] = true
				self:Scald(hit, 0.75 * step, tr.HitPos)
			end
		end
	end
else
	local WATER = { "effects/splash1", "effects/splash2", "effects/splash4" }
	local rand = math.Rand

	local function Hush(self)
		if self.pourSound then self.pourSound:Stop() self.pourSound = nil end
	end

	function SWEP:DrawPostWorldModel()
		local pour, steam = self:GetNWBool("pour", false), self:GetNWBool("steam", false)
		if not pour then Hush(self) end
		local held = self.worldModel2
		if not pour and not steam or not IsValid(held) then return end
		if (self.nextDrop or 0) > CurTime() then return end
		self.nextDrop = CurTime() + (pour and 0.02 or 0.1)
		local at = held:LocalToWorld(self.SpoutPos)
		local em = ParticleEmitter(at)
		if not em then return end
		if steam and math.random() < (pour and 0.5 or 1) then
			local p = em:Add("particle/smokesprites_000" .. math.random(4), at)
			if p then
				p:SetVelocity(Vector(0, 0, 32) + VectorRand() * 7)
				p:SetAirResistance(40)
				p:SetGravity(Vector(0, 0, 14))
				p:SetDieTime(rand(0.8, 1.4))
				p:SetStartAlpha(62) p:SetEndAlpha(0)
				p:SetStartSize(rand(1.5, 3)) p:SetEndSize(rand(9, 15))
				p:SetRoll(rand(0, 6)) p:SetRollDelta(rand(-1, 1))
				p:SetColor(240, 240, 240)
				p:SetLighting(true)
			end
		end
		if pour then
			if not self.pourSound then
				self.pourSound = CreateSound(self, "ambient/water/water_flow_loop1.wav")
				self.pourSound:PlayEx(0.55, 118)
			end
			for i = 1, 3 do
				local p = em:Add(WATER[math.random(3)], at + VectorRand() * 0.4)
				if p then
					p:SetVelocity(Vector(0, 0, -45) + VectorRand() * 8)
					p:SetGravity(Vector(0, 0, -600))
					p:SetDieTime(0.8)
					p:SetStartAlpha(190) p:SetEndAlpha(120)
					p:SetStartSize(rand(0.7, 1.4)) p:SetEndSize(rand(0.6, 1))
					p:SetStartLength(3) p:SetEndLength(8)
					p:SetColor(205, 228, 255)
					p:SetCollide(true)
					-- where it lands it jumps up again, in small drops
					p:SetCollideCallback(function(me, _, normal)
						if me.jumped then me:SetDieTime(0) return end
						me.jumped = true
						me:SetVelocity(normal * rand(30, 70) + VectorRand() * 28)
						me:SetLifeTime(0) me:SetDieTime(0.22)
						me:SetStartLength(1) me:SetEndLength(1)
					end)
				end
			end
		end
		em:Finish()
	end

	function SWEP:Holster(...)
		Hush(self)
		return baseclass.Get("weapon_hg_prop").Holster(self, ...)
	end

	function SWEP:OnRemove(...)
		Hush(self)
		return baseclass.Get("weapon_hg_prop").OnRemove(self, ...)
	end
end
