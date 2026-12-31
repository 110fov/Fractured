AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

-- Point-first thrown weapons -------------------------------------------------
--
-- Knife world models do not share one blade axis: some point along +X, some
-- along +Z (kitchen knives/screwdrivers), some along -Z and the Buck knife
-- along -Y. The throw code marks a projectile with `ent.PointFirst = true`
-- (or a Vector for a custom tip direction); the entity then keeps the local
-- tip axis aimed along its current velocity, so gravity curves the blade
-- instead of tumbling it end over end.
local POINT_FIRST_TIPS = {
	["models/weapons/combatknife/tactical_knife_iw7_wm.mdl"] = Vector(1, 0, 0),
	["models/weapons/combatknife/tactical_knife_iw7_vm.mdl"] = Vector(1, 0, 0),
	["models/zcity/weapons/custom_knife/buck.mdl"] = Vector(0, -1, 0),
	["models/weapons/tfa_ins2/w_marinebayonet.mdl"] = Vector(-1, 0, 0),
	["models/surgeon simulator 2013/scalpel_1.mdl"] = Vector(-1, 0, 0),
	["models/weapons/w_knife_swch.mdl"] = Vector(0, 0, 1),
	["models/weapons/mw22/att_p33_me_tac_knife03_v0.mdl"] = Vector(0, 0, -1),
	["models/zcity/weapons/w_sog_knife.mdl"] = Vector(1, 0, 0),
	["models/props/tier/screwdriver.mdl"] = Vector(0, 0, 1),
	["models/fractured/scissors.mdl"] = Vector(0, 0, 1),
	["models/weapons/fc5/throwingknife.mdl"] = Vector(0, 0, 1),
	["models/weapons/tfa_nmrih/w_me_kitknife.mdl"] = Vector(0, 0, 1),
	["models/weapons/tfa_ins2/w_gurkha.mdl"] = Vector(-1, -1, 0),
}

-- Spears keep their original physics throw. The point-first/close-range
-- direct-lodge helpers in this file are for knives and other short thrown
-- weapons; applying them to spears changed the spear's flight and made it
-- stick instantly at close range.
local SPEAR_MODELS = {
	["models/distac/spear_wood.mdl"] = true,
	["models/distac/spear_wood_knife.mdl"] = true,
	["models/distac/pro_spear.mdl"] = true,
}

local function IsSpearThrowable(ent)
	if not IsValid(ent) then return false end
	if ent.wep and string.find(ent.wep, "spear", 1, true) then return true end
	return SPEAR_MODELS[string.lower(ent:GetModel() or "")] == true
end

-- Other knives can land handle-first. On those hits the knife does not cut or
-- lodge: it thuds into the target, deals a little blunt damage, and bounces
-- away. The dedicated throwing knife is intentionally excluded; it is balanced
-- separately as a fast, aerodynamic, high-knockback throw.
local GRIP_BOUNCE_KNIVES = {
	weapon_buck200knife = true,
	weapon_bayonet = true,
	weapon_scalpel = true,
	weapon_pocketknife = true,
	weapon_hg_boxcutter = true, weapon_hg_swissknife = true, weapon_hg_pushdagger = true,
	weapon_kitchenknife = true,
	weapon_sogknife = true,
	weapon_screwdriver = true, weapon_hg_scissors = true,
	weapon_hg_kukri = true,
	weapon_melee = true,
}
local GRIP_BOUNCE_CHANCE = 0.20

local function IsGripBounceKnife(ent)
	if not IsValid(ent) then return false end
	return ent.wep and GRIP_BOUNCE_KNIVES[ent.wep] == true and not ent.noGripBounce
end

local function IsPersonHit(ent)
	if not IsValid(ent) then return false end
	if ent:IsPlayer() or ent:IsRagdoll() then return true end
	if ent.organism then return true end
	if hg.RagdollOwner and hg.RagdollOwner(ent) then return true end
	return false
end

local function ApplyThrowKnockback(ent, victim, dir, power)
	if not IsValid(victim) or not power or power <= 0 then return end
	if not isvector(dir) then return end
	if dir:LengthSqr() < 0.01 then dir = Vector(0, 0, 1) end
	dir = dir:GetNormalized()

	local ownerPly = victim:IsPlayer() and victim or (hg.RagdollOwner and hg.RagdollOwner(victim)) or nil
	local rag = victim:IsRagdoll() and victim or (IsValid(ownerPly) and ownerPly.FakeRagdoll) or nil
	local impulse = dir * power + Vector(0, 0, math.min(power * 0.25, 90))

	if IsValid(rag) then
		local phys = rag:GetPhysicsObject()
		if IsValid(phys) then
			phys:ApplyForceCenter(impulse * 30)
			phys:Wake()
		end
	elseif IsValid(ownerPly) and ownerPly:Alive() then
		ownerPly:SetVelocity(ownerPly:GetVelocity() + impulse)
	end
end

local function atan2(y, x)
	if x > 0 then return math.atan(y / x) end
	if x < 0 then return math.atan(y / x) + (y >= 0 and math.pi or -math.pi) end
	if y > 0 then return math.pi / 2 end
	if y < 0 then return -math.pi / 2 end
	return 0
end

-- Source transforms local model coordinates with rows [forward, right, up],
-- and local +Y maps to right. Convert the desired world direction to that
-- mirrored space, build the minimal rotation that puts the tip there, then
-- read the Source angles back out of the resulting rows.
local function PointFirstAngles(tip, dir)
	tip = tip:GetNormalized()
	dir = dir:GetNormalized()

	-- Z-axis tips (screwdrivers, switchblades, kitchen knives, throwing
	-- knives) cannot use the generic matrix-to-angle path: at the pitch
	-- singularity it points the tip 180 degrees away from the velocity.
	-- Solve those directly by making the entity's Up axis follow the throw.
	if math.abs(tip.z) > 0.995 then
		local d = dir
		if tip.z < 0 then d = -d end
		local a = d:Angle()
		return Angle(math.NormalizeAngle(a.p + 90), a.y, a.r)
	end

	local target = Vector(dir.x, -dir.y, dir.z):GetNormalized()
	local v = tip:Cross(target)
	local c = math.Clamp(tip:Dot(target), -1, 1)
	local F, L, U

	if c <= -0.9999 then
		local axis = tip:Cross(Vector(0, 0, 1))
		if axis:LengthSqr() < 1e-8 then axis = tip:Cross(Vector(1, 0, 0)) end
		axis:Normalize()

		F = axis * (2 * axis.x) - Vector(1, 0, 0)
		L = axis * (2 * axis.y) - Vector(0, 1, 0)
		U = axis * (2 * axis.z) - Vector(0, 0, 1)
	else
		local s = 1 / (1 + c)

		F = Vector(c + s * v.x * v.x, s * v.x * v.y - v.z, s * v.x * v.z + v.y)
		L = Vector(s * v.y * v.x + v.z, c + s * v.y * v.y, s * v.y * v.z - v.x)
		U = Vector(s * v.z * v.x - v.y, s * v.z * v.y + v.x, c + s * v.z * v.z)
	end

	local pitch = math.deg(math.asin(math.Clamp(-F.z, -1, 1)))
	local yaw, roll

	-- At straight up/down the yaw/roll split is singular; pick yaw 0 and take
	-- the roll from the right/up rows so the tip still lands on the velocity.
	if math.abs(F.z) > 0.9999 then
		yaw = 0
		if F.z < 0 then
			roll = math.deg(atan2(L.x, U.x))
		else
			roll = math.deg(atan2(-L.x, -U.x))
		end
	else
		yaw = math.deg(atan2(F.y, F.x))
		roll = math.deg(atan2(L.z, U.z))
	end

	return Angle(pitch, yaw, roll)
end

function ENT:GetPointFirstAngle(dir)
	if not self.PointFirst then return nil end
	if not isvector(dir) or dir:LengthSqr() < 0.01 then return nil end

	local tip = isvector(self.PointFirst) and self.PointFirst or nil
	if not tip then
		tip = POINT_FIRST_TIPS[string.lower(self:GetModel() or "")]
	end
	if not tip then tip = Vector(1, 0, 0) end

	return PointFirstAngles(tip, dir)
end

function ENT:UpdatePointFirst(dir)
	if not self.PointFirst then return end

	local phys = self:GetPhysicsObject()
	if not IsValid(phys) then return end

	local vel
	if isvector(dir) then
		vel = dir
	else
		vel = phys:GetVelocity()
		if vel:LengthSqr() < 250 * 250 then return end
	end

	local ang = self:GetPointFirstAngle(vel)
	if not ang then return end
	-- SetAngles on a physics object can clear its linear velocity in Source.
	-- Re-apply the velocity we were already flying with, or knives lose all
	-- momentum on the first point-first orientation tick.
	local savedVel = phys:GetVelocity()
	self:SetAngles(ang)
	phys:SetAngles(ang)
	phys:SetVelocity(savedVel)
	phys:SetAngleVelocity(Vector(0, 0, 0))
end

function ENT:Initialize()
	hg.lastThrowable = self -- (weapon_melee.lua)
	self:SetModel(self.WorldModel)
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)
	self:SetCollisionGroup(COLLISION_GROUP_NONE)
	self:SetUseType(USE_TOGGLE)
	self:DrawShadow(true)
	self:SetModelScale(self.modelscale or 1)
	local phys = self:GetPhysicsObject()
	if not IsValid(phys) and self.WorldModelFallback and self.WorldModelFallback ~= self.WorldModel then
		-- The chosen visual model may have no .phy (attachment/view models).
		-- Fall back to the weapon's real world model so the projectile falls
		-- and collides instead of hanging in midair.
		self:SetModel(self.WorldModelFallback)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:SetSolid(SOLID_VPHYSICS)
		phys = self:GetPhysicsObject()
	end
	if not IsValid(phys) then
		-- (made without anything to collide with, like the syringe: a box as big as it is, or it hangs in the air)
		local lo, hi = self:GetModelBounds()
		local s = self.modelscale or 1
		lo, hi = (lo or Vector(-1, -1, -1)) * s, (hi or Vector(1, 1, 1)) * s
		for i = 1, 3 do if hi[i] - lo[i] < 1.5 then local mid = (hi[i] + lo[i]) / 2 lo[i], hi[i] = mid - 0.75, mid + 0.75 end end
		self:PhysicsInitBox(lo, hi)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:SetSolid(SOLID_VPHYSICS)
		phys = self:GetPhysicsObject()
	end
	if IsValid(phys) then
		phys:SetMass(tonumber(self.mass) or 2)
		if self.dragcoef then
			pcall(phys.SetDragCoefficient, phys, self.dragcoef)
		end
		phys:Wake()
		phys:EnableMotion(true)
	end
	self.created = CurTime()

	timer.Simple(0, function()
		if not IsValid(self) then return end

		self:SetModelScale(self.modelscale or 1)
	end)

	timer.Simple(0.5,function()
		if not IsValid(self) then return end
		
		self:SetOwner()
	end)
end

function ENT:Think()
	if not IsValid(self:GetPhysicsObject()) then return end

	-- Close-range throws can spawn inside the target hull and stop above the
	-- visible body. Resolve the first tick as a direct hit instead. Spears are
	-- deliberately excluded: their original throw must fly and collide
	-- normally, so they keep the pre-change behavior. Blunt throws are also
	-- excluded: this branch removes the projectile after resolving the hit,
	-- which made thrown pipes/hammers vanish at point-blank range. Blunt
	-- objects bounce clear through their normal PhysicsCollide instead.
	-- (what is blunt says so itself, or its damage does: bricks, mugs, pans)
	if not self.hgBluntAsked then
		self.hgBluntAsked = true
		self.hgBlunt = self.BluntThrow or self.noStuck or self.shouldntlodge or bit.band(self.DamageType or DMG_SLASH, DMG_SLASH) == 0
	end
	if not IsSpearThrowable(self) and not self.hgBlunt and not self.hgCloseChecked then
		self.hgCloseChecked = true
		local vel = self:GetPhysicsObject():GetVelocity()
		if vel:LengthSqr() > 400 * 400 then
			local aim = vel:GetNormalized()
			local tr = util.TraceLine({
				start = self:GetPos(),
				endpos = self:GetPos() + aim * 90,
				filter = {self, self.owner},
				mask = MASK_SHOT,
			})
			local hit = tr.Hit and IsValid(tr.Entity) and tr.Entity or nil
			local rag = hit and (hit:IsRagdoll() and hit or (hit:IsPlayer() and (IsValid(hit.FakeRagdoll) and hit.FakeRagdoll or hit))) or nil
			if IsValid(rag) and rag.organism then
				self:SetPos(tr.HitPos - aim * 6)
				if self.PointFirst then self:UpdatePointFirst(aim) end
				self:PhysicsCollide({
					HitEntity = rag,
					HitPos = tr.HitPos,
					Speed = vel:Length(),
					OurOldVelocity = aim * vel:Length(),
					HitNormal = tr.Normal,
				}, self:GetPhysicsObject())
				-- (it did not stay in them: it falls down in front of them, it is not gone)
				local own = IsValid(self) and not self.removed and self:GetPhysicsObject()
				if IsValid(own) and not self.hgGripBounced then own:SetVelocity(aim * -90 + Vector(0, 0, 40)) end
				self.hgGripBounced = nil
				return
			end
		end
	end

	local speed = self:GetPhysicsObject():GetVelocity():LengthSqr()
	if self.constrained then return end
	if self.PointFirst and not self.removed then self:UpdatePointFirst() end
	if self.AeroDrag then
		AeroDrag(self, self:GetAngles():Forward(), 10)
	end
	self:SetCollisionGroup(speed < 220000 and COLLISION_GROUP_WEAPON or COLLISION_GROUP_NONE)

	-- Anti-tunnelling for blunt throws (pipes, hammers): a long thin rod
	-- spinning at ~950 u/s can pass through a brush or displacement between two
	-- physics steps. Sweep the path since the last tick against the world; on
	-- a crossing, put it back on the near side and bounce it off the surface.
	if self.BluntThrow then
		local pos = self:WorldSpaceCenter()
		local last = self.hgSweepLast
		self.hgSweepLast = pos
		if last and speed > 250 * 250 then
			local tr = util.TraceLine({
				start = last,
				endpos = pos,
				mask = MASK_SOLID_BRUSHONLY,
				filter = self,
			})
			if tr.Hit and not tr.StartSolid and tr.HitWorld then
				local phys = self:GetPhysicsObject()
				local vel = phys:GetVelocity()
				local n = tr.HitNormal
				local out = (vel - 2 * vel:Dot(n) * n) * 0.35
				self:SetPos(self:GetPos() + (tr.HitPos + n * 6 - pos))
				phys:SetVelocity(out)
				self.hgSweepLast = self:WorldSpaceCenter()
				sound.Play("physics/metal/metal_solid_impact_hard" .. math.random(1, 5) .. ".wav", tr.HitPos, 70, math.random(95, 105))
			end
		end
		if speed > 250 * 250 then
			self:NextThink(CurTime())
			return true
		end
	end
end

local function closestBone(ent, pos)
	local best, bestDist
	for i = 0, ent:GetBoneCount() - 1 do
		local bonePos = ent:GetBonePosition(i)
		if bonePos then
			local dist = bonePos:DistToSqr(pos)
			if not bestDist or dist < bestDist then
				best, bestDist = i, dist
			end
		end
	end
	return best
end

function ENT:GripBounce(data, phys)
	self.hgGripBounced = true
	self.gripBounceUntil = CurTime() + 0.35

	local hitPos = data.HitPos or self:GetPos()
	local normal = data.HitNormal
	if not isvector(normal) or normal:LengthSqr() < 0.01 then
		normal = self:GetPos() - hitPos
		if normal:LengthSqr() < 0.01 then normal = Vector(0, 0, 1) end
	end
	normal = normal:GetNormalized()

	if IsValid(data.HitEntity) then
		local center = data.HitEntity.WorldSpaceCenter and data.HitEntity:WorldSpaceCenter()
		if center then
			local outward = hitPos - center
			if outward:LengthSqr() > 1 then
				outward:Normalize()
				if normal:Dot(outward) < 0 then normal = outward end
			end
		end
	end

	local oldvel = data.OurOldVelocity
	if not isvector(oldvel) then
		oldvel = IsValid(phys) and phys:GetVelocity() or Vector(0, 0, 0)
	end

	-- Reflect the throw off the body and push it clear so it cannot re-lodge
	-- inside the same victim on the next physics tick.
	local bounce = oldvel - 2 * oldvel:Dot(normal) * normal
	if bounce:LengthSqr() < 400 then bounce = normal * 240 end
	bounce = bounce * 0.4 + normal * 220 + Vector(0, 0, 50)

	self:SetPos(hitPos + normal * 4)
	if IsValid(phys) then
		phys:SetVelocity(bounce)
		phys:SetAngleVelocity(VectorRand() * 300)
		phys:Wake()
	end

	local victim = data.HitEntity
	if IsValid(victim) then
		local dmginfo = DamageInfo()
		dmginfo:SetAttacker(self.owner)
		dmginfo:SetInflictor(self)
		dmginfo:SetDamage((self.damage or 20) * 0.2)
		dmginfo:SetDamageType(DMG_CLUB)
		dmginfo:SetDamagePosition(hitPos)
		dmginfo:SetDamageForce(normal * (self.gripKnockback or 180))
		victim:TakeDamageInfo(dmginfo)
		self:EmitSound("Flesh.ImpactHard", 60, math.random(95, 105), 0.6)
	else
		self:EmitSound(self.AttackHit or "Canister.ImpactHard", 60)
	end

	ApplyThrowKnockback(self, victim, normal, self.gripKnockback or 180)
end

function ENT:PhysicsCollide(data, phys)
	if self.removed then return end
	-- (a bottle breaks on softer hits than most things hurt: homigrad/sh_bottle_break.lua)
	if data.Speed < 400 then
		if hg.BottleHit and hg.BottleHit(self, data) then self.removed = true end
		return
	end
	if self.gripBounceUntil and self.gripBounceUntil > CurTime() then return end

	-- Blunt thrown weapons (pipes/hammers) bounce around inside a victim's
	-- multiple ragdoll/hitbox physics objects. Without throttling, every bone
	-- contact runs damage, organism processing, sounds and fake checks, which
	-- turns a thrown pipe into a lag spike. Only the first contact per victim
	-- and one contact per short window deal damage; physics still bounces.
	if self.BluntThrow then
		local now = CurTime()
		local victim = data.HitEntity
		self.hgBluntHitTimes = self.hgBluntHitTimes or {}
		if self.hgBluntNextHit and self.hgBluntNextHit > now then return end
		if IsValid(victim) and self.hgBluntHitTimes[victim] and self.hgBluntHitTimes[victim] > now then return end
		self.hgBluntNextHit = now + 0.12
		if IsValid(victim) then self.hgBluntHitTimes[victim] = now + 0.6 end
	end

	if IsGripBounceKnife(self) and IsPersonHit(data.HitEntity) and math.random() < GRIP_BOUNCE_CHANCE then
		self:GripBounce(data, phys)
		return
	end

	local pos,_ = LocalToWorld(self.localshit,angle_zero,self:GetPos(),self:GetAngles())
	local tr = {}
	tr.start = pos
	tr.endpos = pos + data.OurOldVelocity:GetNormalized() * 32
	tr.filter = self
	--if util.TraceLine(tr).Entity != data.HitEntity and not self.dont_account_for_placement then return end
	
	self.Penetration = self.penetration or 1
	local dmginfo = DamageInfo()
	dmginfo:SetAttacker(self.owner)
	dmginfo:SetInflictor(self)
	dmginfo:SetDamage((self.damage or 20) * math.Clamp((data.Speed / self.MaxSpeed), 0, 1))
	dmginfo:SetDamageForce(data.OurOldVelocity)
	dmginfo:SetDamageType(self.DamageType or DMG_SLASH)
	dmginfo:SetDamagePosition(data.HitPos)
	data.HitEntity:TakeDamageInfo(dmginfo)

	if self.knockback and IsPersonHit(data.HitEntity) then
		local kdir = data.OurOldVelocity
		if isvector(kdir) and kdir:LengthSqr() > 0.01 then
			ApplyThrowKnockback(self, data.HitEntity, kdir:GetNormalized(), self.knockback)
		end
	end

	-- Blunt thrown weapons knock a living target down on a head hit.
	if self.BluntThrow and SERVER then
		local victim = data.HitEntity:IsPlayer() and data.HitEntity
			or (hg.RagdollOwner and hg.RagdollOwner(data.HitEntity)) or nil
		if IsValid(victim) and victim:IsPlayer() and victim:Alive() and not IsValid(victim.FakeRagdoll) then
			local head = victim:LookupBone("ValveBiped.Bip01_Head1")
			local headPos = head and victim:GetBonePosition(head) or nil
			if headPos and headPos:DistToSqr(data.HitPos) < 16 * 16 and hg.Fake then
				hg.Fake(victim)
			end
		end
	end

	-- Blunt thrown weapons should not remain buried inside a player's ragdoll,
	-- continuously generating collision pairs. Push them clear and bounce them
	-- away on the first contact.
	if self.BluntThrow then
		local hitPos = data.HitPos or self:GetPos()
		local normal = data.HitNormal
		if not isvector(normal) or normal:LengthSqr() < 0.01 then
			normal = self:GetPos() - hitPos
			if normal:LengthSqr() < 0.01 then normal = Vector(0, 0, 1) end
		end
		normal = normal:GetNormalized()

		if IsValid(data.HitEntity) then
			local center = data.HitEntity.WorldSpaceCenter and data.HitEntity:WorldSpaceCenter()
			if center then
				local outward = hitPos - center
				if outward:LengthSqr() > 1 then
					outward:Normalize()
					if normal:Dot(outward) < 0 then normal = outward end
				end
			end
		end

		self:SetPos(hitPos + normal * 6)
		if IsValid(phys) then
			local vel = phys:GetVelocity()
			local bounce = vel - 2 * vel:Dot(normal) * normal
			phys:SetVelocity(bounce * 0.35 + normal * 220 + Vector(0, 0, 40))
			phys:SetAngleVelocity(VectorRand() * 120)
			phys:Wake()
		end
	end

	if data.HitEntity.organism then
		self:EmitSound(self.AttackHitFlesh, 65)
	end
	if hg.BottleHit and hg.BottleHit(self, data) then self.removed = true return end
	-- what breaks on its own terms (mugs)
	if self.func then self.func(data) return end

	-- Never lodge/remove blunt projectiles (lead pipe/hammer); they must stay
	-- in the world and bounce instead of vanishing into the victim.
	if (data.HitEntity.organism) and not self.BluntThrow and ((self.DamageType or DMG_SLASH) == DMG_SLASH) and !self.shouldntlodge then

		local pos, ang = self:GetPos(), self:GetAngles()
		local isSpear = IsSpearThrowable(self)
		if self.PointFirst and not isSpear then
			local pointAng = self:GetPointFirstAngle(data.OurOldVelocity)
			if pointAng then ang = pointAng end
		end

		-- The Buck 120's authored thrown model has its handle/blade reversed
		-- relative to the flight transform. The knife flies point-first, but
		-- when lodged the blade ended up outside the body. Flip only the stored
		-- lodge angle for this model so the blade sits inside the wound.
		if self.wep == "weapon_buck200knife" then
			ang:RotateAroundAxis(ang:Up(), 180)
		end

		local hitent = data.HitEntity

		local tr = {}
		tr.start = pos
		tr.endpos = pos + data.OurOldVelocity
		tr.filter = self
		local tr = util.TraceLine(tr)
		local bone = -1
		local mat, lodge

		if isSpear then
			-- Pre-change spear lodging: use the physics bone the spear actually
			-- hit. Only fall back if that mapping is unusable, so spears keep
			-- the same stick point they had before the knife/lodge rework.
			-- (somebody standing has no such bone: the one nearest to the hit)
			bone = not hitent:IsPlayer() and tr.PhysicsBone or -1
			if bone >= 0 and hitent.TranslatePhysBoneToBone then
				local translated = hitent:TranslatePhysBoneToBone(bone)
				if translated and translated >= 0 then
					mat = hitent:GetBoneMatrix(translated)
					lodge = translated
				end
			end
			if not mat then
				local fallback = closestBone(hitent, tr.HitPos)
				if fallback and fallback >= 0 then
					bone, lodge = fallback, fallback
					mat = hitent:GetBoneMatrix(fallback)
				end
			end
		else
			if tr.PhysicsBone and tr.PhysicsBone >= 0 and hitent.TranslatePhysBoneToBone then
				bone = hitent:TranslatePhysBoneToBone(tr.PhysicsBone)
			end
			-- A standing player has hitboxes but no meaningful physics-bone mapping;
			-- use the bone nearest to the actual hit so the knife renders on the
			-- chest/back instead of dropping to the root bone.
			if hitent:IsPlayer() then bone = closestBone(hitent, tr.HitPos) or bone end
			if not bone or bone < 0 then bone = closestBone(hitent, tr.HitPos) end
			mat = bone and hitent:GetBoneMatrix(bone) or nil
			lodge = bone
		end
		if not mat then return end
		-- somebody on their feet: not on the box around them but in the body (homigrad/sv_lodge_spot.lua)
		local at = tr.HitPos
		if hitent:IsPlayer() and hg.LodgeSpot then
			local spot, b = hg.LodgeSpot(hitent, data.HitPos or tr.HitPos, data.OurOldVelocity)
			local m = b and hitent:GetBoneMatrix(b)
			if m then at, lodge, mat = spot, b, m end
		end

		-- how it sits and comes out again: homigrad/sh_pullout.lua
		local into = data.OurOldVelocity:GetNormalized()
		local kind = hg.Pullout and hg.Pullout.STICK[self.wep] and hg.Pullout.Geo(self:GetModel()) and hg.Pullout.STICK[self.wep]
		if kind then
			ang = into:Angle()
			ang:RotateAroundAxis(into, kind.chop and math.Rand(-35, 35) or math.Rand(-180, 180))
		end
		local lpos, lang = WorldToLocal(at, ang, mat:GetTranslation(), mat:GetAngles())

		local org = hitent.organism
		local isGlass = self.wep == "weapon_hg_glassshard" or self.wep == "weapon_hg_glassshard_taped"
		org.LodgedEntities = org.LodgedEntities or {}
		org.LodgedEntities[#org.LodgedEntities + 1] = {
			PhysBoneID = tr.PhysicsBone,
			LodgedBone = lodge and hitent:GetBoneName(lodge) or nil,
			OffsetPos = lpos,
			OffsetAng = lang,
			model = self:GetModel(),
			takeent = self.wep,
			-- glass shards are drawn smaller and have their own removal
			GlassShard = isGlass or nil,
			scale = (isGlass or kind) and self.modelscale or nil,
			Into = kind and true or nil, Chop = kind and kind.chop, Two = kind and kind.two, Need = kind and kind.need,
			OutDir = WorldToLocal(-into, angle_zero, vector_origin, mat:GetAngles()),
		}

		net.Start("organism_send")

		local tbl = {}
		tbl.LodgedEntities = org.LodgedEntities
		tbl.owner = org.owner
	
		net.WriteTable(tbl)
		net.WriteBool(true)
		net.WriteBool(false)
		net.WriteBool(false)
		net.WriteBool(true)
		net.Broadcast()

		self:Remove()
		self.removed = true
	end
end

function ENT:Use(ply)
	if self.created + 0.5 > CurTime() then return end
	if self.removed then return end
	if self.wep then
		local wep = ents.Create(self.wep)
		wep:Spawn()
		wep:SetPos(self:GetPos())
		wep:SetAngles(self:GetAngles())
		wep.poisoned2 = self.poisoned2
		wep:SetNWFloat("hgBlood", self:GetNWFloat("hgBlood", 0))
		self:Remove()

		if constraint.FindConstraint( self, "Weld" ) then
			local tbl = constraint.FindConstraint( self, "Weld" )
			if tbl.Ent2:IsPlayer() or tbl.Ent2:IsRagdoll() then
				local dmginfo = DamageInfo()
				dmginfo:SetAttacker(self.owner)
				dmginfo:SetInflictor(self)
				dmginfo:SetDamage(self.returndamage or 10)
				dmginfo:SetDamagePosition(self:GetPos())
				dmginfo:SetDamageType(DMG_SLASH)
				self.PainMultiplier = 0.5
				tbl.Ent2:TakeDamageInfo(dmginfo)
				hg.organism.AddWoundManual(tbl.Ent2,self.returnblood or 10,vector_origin,angle_zero,tbl["Bone2"] or 0,CurTime())
			end
		end

		if not hook.Run("PlayerCanPickupWeapon",ply,wep) then wep.IsSpawned = true wep.init = true return end

		ply:PickupWeapon(wep)
	end
end