AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

util.AddNetworkString("HG_PoopSplat")
util.AddNetworkString("HG_PoopSplash")

local POOP_IMPACT_SOUND = "poop_impact.mp3"
local POOP_MATERIAL = "zcity/poop_brown"
if SERVER then
	resource.AddFile("sound/" .. POOP_IMPACT_SOUND)
	resource.AddFile("materials/" .. POOP_MATERIAL .. ".vmt")
	util.PrecacheSound(POOP_IMPACT_SOUND)
end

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

-- sound.Play silently did nothing in some dedicated/listen-server cases
-- (see sh_artery_cut_sounds.lua). The addon's global EmitSound wrapper
-- broadcasts from a world position and works with the mp3 impact file.
local function PlayPoopSound(path, pos, level, pitch)
	if isfunction(EmitSound) then
		EmitSound(path, pos, 0, CHAN_AUTO, 1, level, 0, pitch)
	elseif sound and sound.Play then
		sound.Play(path, pos, level, pitch)
	end
end

local POOP_SPLAT_TIME = 5

-- Impact sounds are real world sounds: everyone nearby hears the splat, and a
-- player hit gets a fleshy thud on top of it.
local BODY_HIT_SOUNDS = {
	"physics/body/body_medium_impact_soft1.wav",
	"physics/body/body_medium_impact_soft2.wav",
	"physics/body/body_medium_impact_soft3.wav",
	"physics/body/body_medium_impact_soft4.wav",
	"physics/body/body_medium_impact_soft5.wav",
	"physics/body/body_medium_impact_soft6.wav",
	"physics/body/body_medium_impact_soft7.wav",
}

local function SplashPoop(pos, thrower, victim)
	-- Only the player the poop actually hit gets the screen overlay. Landing
	-- on the ground or splashing near someone must not blind them.
	if not IsValid(victim) or not victim:IsPlayer() or not victim:Alive() then return end

	-- Send the length instead of an absolute CurTime: the client clock can be
	-- a frame or two apart, and an absolute end time could leave the overlay
	-- stuck on screen if the server clock was ahead.
	net.Start("HG_PoopSplat")
		net.WriteFloat(POOP_SPLAT_TIME)
		net.WriteEntity(IsValid(thrower) and thrower or NULL)
	net.Send(victim)
end

local POOP_SEIZURE_TIME = 2
local POOP_SEIZURE_STEP = 0.08

local function ShakePoopRagdoll(rag)
	if not IsValid(rag) or not rag.GetPhysicsObjectCount then return end
	local count = rag:GetPhysicsObjectCount()
	if not count or count < 1 then return end

	local flip = (math.floor(CurTime() * 7) % 2 == 0) and 1 or -1
	for i = 0, count - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then
			phys:Wake()
			local pelvis = (i == 0)
			phys:ApplyForceCenter(Vector(
				math.Rand(90, 220) * flip,
				math.Rand(-170, 170),
				math.Rand(60, 190) + (pelvis and 100 or 0)
			))
			phys:AddAngleVelocity(Vector(
				math.Rand(-280, 280),
				math.Rand(-280, 280),
				math.Rand(-240, 240)
			))
		end
	end
end

-- A direct poop hit knocks the victim over and gives them the same kind of
-- convulsion as the Indian War poison zone, but only for two seconds and with
-- no damage. The ragdoll is flagged so collision/scrape damage systems leave
-- the seizure alone.
local function PoopSeizure(victim, thrower, hitPos)
	if not IsValid(victim) or not victim:IsPlayer() or not victim:Alive() then return end

	local now = CurTime()
	if (victim.HG_PoopSeizureUntil or 0) > now then return end
	if victim.organism and (victim.organism.indianWarSeizureUntil or 0) > now then return end

	local org = victim.organism
	if not org then return end

	victim.HG_PoopSeizureUntil = now + POOP_SEIZURE_TIME
	victim.HG_PoopSeizureToken = (victim.HG_PoopSeizureToken or 0) + 1
	victim.HG_PoopOldStun = org.stun or 0
	local token = victim.HG_PoopSeizureToken

	-- Knockback away from the impact.
	local dir = victim:GetPos() - (hitPos or victim:GetPos())
	dir.z = 0
	if dir:LengthSqr() < 1 then
		dir = IsValid(thrower) and thrower:GetAimVector() or victim:GetForward()
		dir.z = 0
	end
	if dir:LengthSqr() < 1 then dir = Vector(1, 0, 0) end
	dir:Normalize()

	victim:SetVelocity(dir * 320 + Vector(0, 0, 140))

	org.stun = math.max(org.stun or 0, now + POOP_SEIZURE_TIME)
	if hg.StunPlayer then pcall(hg.StunPlayer, victim, POOP_SEIZURE_TIME) end
	org.stun = math.max(org.stun or 0, now + POOP_SEIZURE_TIME)

	if hook.Run then pcall(hook.Run, "HG_SeizureStart", victim) end

	if not IsValid(victim.FakeRagdoll) and hg.Fake then
		pcall(hg.Fake, victim)
	end

	local rag = victim.FakeRagdoll
	if IsValid(rag) then
		rag.hgPoopSeizure = true
		rag.hgGetupNoScrape = true
		local phys = rag:GetPhysicsObject()
		if IsValid(phys) then
			phys:ApplyForceCenter(dir * 900 + Vector(0, 0, 450))
		end
		ShakePoopRagdoll(rag)
	end

	local steps = math.max(1, math.floor(POOP_SEIZURE_TIME / POOP_SEIZURE_STEP))
	timer.Create("HG_PoopSeizure" .. victim:EntIndex(), POOP_SEIZURE_STEP, steps, function()
		if not IsValid(victim) or not victim:Alive() or victim.HG_PoopSeizureToken ~= token then return end
		local live = victim.FakeRagdoll
		if not IsValid(live) and hg.GetCurrentCharacter then
			live = hg.GetCurrentCharacter(victim)
		end
		if IsValid(live) then
			if live ~= victim then
				live.hgPoopSeizure = true
				live.hgGetupNoScrape = true
			end
			ShakePoopRagdoll(live)
		end
	end)

	timer.Simple(POOP_SEIZURE_TIME, function()
		if not IsValid(victim) or victim.HG_PoopSeizureToken ~= token then return end

		victim.HG_PoopSeizureUntil = nil
		local current = victim.organism
		if current then
			if (current.stun or 0) <= CurTime() + 0.25 then
				current.stun = victim.HG_PoopOldStun or 0
			end
		end
		victim.HG_PoopOldStun = nil

		local body = victim.FakeRagdoll
		if IsValid(body) then
			body.hgPoopSeizure = nil
			body.hgGetupNoScrape = nil
			if IsValid(body.AnimModule) and body.AnimModule.Remove then
				pcall(body.AnimModule.Remove, body.AnimModule)
				body.AnimModule = nil
			end
		end

		if victim:Alive() and hg.FakeUp then
			pcall(hg.FakeUp, victim, true)
		end
	end)
end

hook.Add("PlayerDeath", "HG_PoopSeizureClear", function(ply)
	if not IsValid(ply) then return end
	ply.HG_PoopSeizureUntil = nil
	ply.HG_PoopSeizureToken = nil
	ply.HG_PoopOldStun = nil
	local rag = ply.FakeRagdoll
	if IsValid(rag) then
		rag.hgPoopSeizure = nil
		rag.hgGetupNoScrape = nil
	end
end)

hook.Add("PlayerSpawn", "HG_PoopSeizureReset", function(ply)
	if not IsValid(ply) then return end
	ply.HG_PoopSeizureUntil = nil
	ply.HG_PoopSeizureToken = nil
	ply.HG_PoopOldStun = nil
end)

function ENT:Initialize()
	self.spawnTime = CurTime()

	local model = "models/mmod/weapons/w_bugbait.mdl"
	if not file.Exists(model, "GAME") then
		model = "models/weapons/w_bugbait.mdl"
	end
	self:SetModel(model)
	if file.Exists("materials/" .. POOP_MATERIAL .. ".vmt", "GAME") then
		self:SetMaterial(POOP_MATERIAL)
	end
	self:SetColor(Color(145, 92, 40, 255))
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_VPHYSICS)
	self:SetSolid(SOLID_VPHYSICS)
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
	local hit = data and data.HitEntity
	local hitPlayer = IsValid(hit) and (hit:IsPlayer() or (hg and hg.RagdollOwner and hg.RagdollOwner(hit)))
	if hitPlayer or (data.DeltaTime > .2 and data.Speed > 120) then
		self:Detonate(data)
	end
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

	-- Close-range throw: the physics projectile can pass through/stop inside
	-- the target before PhysicsCollide reports it. Trace once from the spawn
	-- point so the item actually hits the body.
	if not self.hgCloseChecked then
		self.hgCloseChecked = true
		local phys = self:GetPhysicsObject()
		local vel = IsValid(phys) and phys:GetVelocity() or vector_origin
		if vel:LengthSqr() > 120 * 120 then
			local aim = vel:GetNormalized()
			local tr = util.TraceLine({
				start = self:GetPos(),
				endpos = self:GetPos() + aim * 80,
				filter = {self, self:GetOwner()},
				mask = MASK_SHOT,
			})
			local hit = tr.Hit and IsValid(tr.Entity) and tr.Entity or nil
			local victim = hit and PlayerFromEntity(hit) or nil
			if IsValid(victim) and victim ~= PlayerFromEntity(self:GetOwner()) then
				self:Detonate({
					HitEntity = hit,
					HitPos = tr.HitPos,
					HitNormal = tr.Normal,
				})
				return
			end
		end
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

	-- Play the impact on the same frame the poop bursts, not from a timer: a
	-- timer could fire after the entity is removed and the sound would drop.
	PlayPoopSound(POOP_IMPACT_SOUND, SelfPos, 85, math.random(92, 108))
	if IsValid(victim) then
		local hitSound = BODY_HIT_SOUNDS[math.random(#BODY_HIT_SOUNDS)]
		PlayPoopSound(hitSound, SelfPos, 80, math.random(90, 110))
	end

	if IsValid(victim) then
		PoopSeizure(victim, thrower, SelfPos)
	end
	SplashPoop(SelfPos, Owner, victim)

	local hitPos = (data and data.HitPos) or SelfPos
	local hitNormal = (data and data.HitNormal) or vector_up
	net.Start("HG_PoopSplash")
		net.WriteVector(hitPos)
		net.WriteVector(hitNormal)
	net.Broadcast()

	timer.Simple(.01, function()
		if not data or not data.HitPos or not data.HitNormal then return end
		for i = 1, 3 do
			local jitter = VectorRand(-3, 3)
			util.Decal("BeerSplash", data.HitPos + data.HitNormal + jitter, data.HitPos - data.HitNormal + jitter)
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

	timer.Simple(.06, function()
		if not IsValid(self) then return end
		self:Remove()
	end)
end

print("[poop] bugbait indian-power impact v6 loaded")