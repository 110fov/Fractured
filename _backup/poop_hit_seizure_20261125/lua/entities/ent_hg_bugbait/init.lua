AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

util.AddNetworkString("HG_PoopSplat")
util.AddNetworkString("HG_PoopDecal")

local function PlayerFromEntity(ent)
	if not IsValid(ent) then return nil end
	if ent:IsPlayer() then return ent end

	if hg and hg.RagdollOwner then
		local ply = hg.RagdollOwner(ent)
		if IsValid(ply) and ply:IsPlayer() then return ply end
	end

	local ply = ent.ply
	if IsValid(ply) and ply:IsPlayer() then return ply end

	-- Only treat an owned entity as the player's body when it really is their
	-- fake ragdoll. A held prop or a grenade owned by the player is not a hit.
	local owner = ent.GetOwner and ent:GetOwner()
	if IsValid(owner) and owner:IsPlayer() and owner.FakeRagdoll == ent then
		return owner
	end
end

local function SplashPoop(pos, thrower, victim)
	local round = CurrentRound and CurrentRound()
	if not round or round.name ~= "indian_war" then return end

	-- Only the player the poop actually hit gets the screen overlay. Landing
	-- on the ground or splashing near someone must not blind them.
	if not IsValid(victim) or not victim:IsPlayer() or not victim:Alive() then return end

	net.Start("HG_PoopSplat")
		net.WriteFloat(CurTime() + 9)
		net.WriteEntity(thrower)
	net.Send(victim)
end

-- Brown poop splats on the floor around the impact. Client-side decals are
-- used so they can be tinted brown; the bird-poop decal shapes already look
-- like natural splatter rather than clean blood streaks.
local function SplashPoopDecals(pos, filter)
	local round = CurrentRound and CurrentRound()
	if not round or round.name ~= "indian_war" then return end

	for i = 1, math.random(6, 10) do
		local ang = math.Rand(0, math.pi * 2)
		local dist = math.Rand(16, 150)
		local start = pos + Vector(math.cos(ang) * dist, math.sin(ang) * dist, 42)
		local tr = util.TraceLine({
			start = start,
			endpos = start - Vector(0, 0, 180),
			filter = filter,
			mask = MASK_SOLID_BRUSHONLY,
		})

		if tr.Hit and tr.HitWorld then
			net.Start("HG_PoopDecal")
				net.WriteVector(tr.HitPos)
				net.WriteVector(tr.HitNormal)
				net.WriteFloat(math.Rand(1.1, 2.7))
				net.WriteUInt(math.random(4), 8)
			net.Broadcast()
		end
	end
end
function ENT:Initialize()
	self.spawnTime = CurTime()

	local model = "models/mmod/weapons/w_bugbait.mdl"
	if not file.Exists(model, "GAME") then
		model = "models/weapons/w_bugbait.mdl"
	end
	self:SetModel(model)
	self:SetColor(Color(145, 92, 40, 255))
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)
	self:SetTouch(true)
	self:DrawShadow(true)
	self:SetUseType(USE_TOGGLE)
	self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
	timer.Simple(0.1, function()
		if not IsValid(self) then return end
		self:SetCollisionGroup(COLLISION_GROUP_NONE)
	end)
	local phys = self:GetPhysicsObject()
	if phys:IsValid() then
		phys:SetMass(3)
		phys:Wake()
	end
end

function ENT:PhysicsCollide(data, physobj)
	if data.DeltaTime > .2 and data.Speed > 120 then self:Detonate(data) end
end

-- Direct player contact also detonates. Some body/prop collisions do not
-- report HitEntity through PhysicsCollide, so this guarantees that a poop
-- which actually hits someone triggers the overlay instead of only nearby
-- splash detection.
function ENT:Touch(ent)
	if self.Detonated then return end
	if CurTime() - (self.spawnTime or 0) < 0.2 then return end
	local victim = PlayerFromEntity(ent)
	if not IsValid(victim) then return end
	local owner = PlayerFromEntity(self:GetOwner())
	if victim == owner then return end

	self:Detonate({
		HitEntity = ent,
		HitPos = self:GetPos(),
		HitNormal = vector_up,
	})
end

function ENT:Use(ply)
	if self:IsPlayerHolding() then return end

	ply:PickupObject(self)
end

function ENT:OnTakeDamage(dmginfo)
	self:TakePhysicsDamage(dmginfo)
	local Dmg = dmginfo:GetDamage()
	if Dmg >= 1 then
		self:Detonate()
	end
end

function ENT:Think()
	if self:WaterLevel() > 0 then
		self:Detonate()
	end
	self:NextThink(CurTime() + 0.5)
	return true
end

function ENT:Detonate(data)
	if self.Detonated then return end
	self.Detonated = true

	local SelfPos, Owner = self:LocalToWorld(self:OBBCenter()), self:GetOwner() or self
	local thrower = PlayerFromEntity(Owner)
	local victim = PlayerFromEntity(data and data.HitEntity)
	if IsValid(victim) and victim == thrower and CurTime() - (self.spawnTime or 0) < 0.35 then
		victim = nil
	end
	SplashPoop(SelfPos, Owner, victim)
	SplashPoopDecals(SelfPos, self)
	timer.Simple(.01, function()
		if not IsValid(self) then return end
		for i = 0, 1 do
			if data then
				local effData = EffectData()
				effData:SetOrigin(SelfPos)
				effData:SetMagnitude(0.1)
				effData:SetScale(math.Rand(0.25, 0.65))
				effData:SetRadius(0.1)
				util.Effect("StriderBlood", effData)
				util.Decal("BeerSplash", data.HitPos + data.HitNormal, data.HitPos - data.HitNormal)
			end
		end
	end)

	hg.EmitAISound(SelfPos, 1024, 16, 512)

	for _, npc in ipairs(ents.FindInSphere(SelfPos, 1024)) do
		if IsValid(npc) and npc:IsNPC() and npc:GetClass() == "npc_antlion" then
			npc:AddRelationship("player D_LI 99")
			npc:SetLastPosition(self:GetPos())
			npc:SetSchedule(SCHED_FORCED_GO_RUN)
			npc:EmitSound("npc/antlion/distract1.wav", 100, math.random(80, 120))
			npc.SatisfactionEndTime = CurTime() + 60

			if not npc.SatisfactionEndTime then
				hook.Add("Think", npc:EntIndex(), function()
					if npc.SatisfactionEndTime < CurTime() or not IsValid(npc) then
						npc:AddRelationship("player D_HT 99")
						npc.SatisfactionEndTime = nil
						hook.Remove("Think", npc:EntIndex())
					end
				end)
			end

			for i, ent in ipairs(ents.FindInSphere(SelfPos, 512)) do
				if ent ~= self:GetOwner() and npc:Visible(ent) and ent:GetClass() ~= "npc_antlion" then
					npc:AddEntityRelationship(ent, D_HT, 99)
				end
			end
		end
	end

	timer.Simple(.02, function()
		if not IsValid(self) then return end
		sound.Play("snd_jack_hmcd_fart.wav", SelfPos, 80, math.random(90, 110))
	end)

	timer.Simple(.06, function()
		if not IsValid(self) then return end
		self:Remove()
	end)
end

print("[poop] bugbait direct-hit overlay, fart sounds, brown tint, floor decals v3 loaded")