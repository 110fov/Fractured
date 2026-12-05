if SERVER then AddCSLuaFile() end
ENT.Type = "anim"
ENT.Author = "Sadsalat"
ENT.Category = "ZCity Other"
ENT.PrintName = "Projectile NoneExplosive Base"
ENT.Spawnable = false
ENT.AdminOnly = true

ENT.Model = ""
ENT.HitSound = "weapons/crossbow/hit1.wav"
ENT.FleshHit = "weapons/crossbow/bolt_skewer1.wav"

ENT.Damage = 200
ENT.Force = 0.2

-- pluv

function hg.BestArrowToTake(ent)
	local org = ent.organism
	
	if !IsValid(ent) or !org or !org.LodgedEntities or #org.LodgedEntities == 0 then return end

	-- glass shards have their own "Remove glass shard" radial action and
	-- removal command; don't also offer them as a "take arrow" option
	local function IsGlassShard(settings)
		if settings.GlassShard then return true end
		if settings.takeent == "weapon_hg_glassshard" or settings.takeent == "weapon_hg_glassshard_taped" then return true end
		return isstring(settings.model) and string.find(settings.model, "glass", 1, true) != nil
	end

	-- last entry that is neither a crossbow bolt nor a glass shard
	for i = #org.LodgedEntities, 1, -1 do
		local settings = org.LodgedEntities[i]

		if istable(settings) and !settings.CrossbowBolt and !settings.StuckMelee and !IsGlassShard(settings) then
			return i
		end
	end
end

if SERVER then
	function ENT:Initialize()
		self:SetModel(self.Model)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:SetSolid(SOLID_VPHYSICS)
		self:DrawShadow(true)
		self:SetUseType(SIMPLE_USE)
		local phys = self:GetPhysicsObject()
		if phys:IsValid() then
			phys:SetMass(1)
			phys:Wake()
		end
	end

	ENT.Hit = false

	function ENT:Hit(ent, hit_pos, phys_bone_id, normal)
		local ply = hg.RagdollOwner(ent) or ent
		local rag = IsValid(ply) and (IsValid(ply:GetNWEntity("RagdollDeath", ply.FakeRagdoll)) and ply:GetNWEntity("RagdollDeath", ply.FakeRagdoll)) or ent:IsRagdoll() and ent or IsValid(ent.FakeRagdoll) and ent.FakeRagdoll
		local org = rag and rag.organism or ent.organism
		rag = rag or ent
		
		if !org then
			self:SetPos(hit_pos)
			self:SetAngles((normal):Angle())
			constraint.Weld(self, rag, 0, rag:IsPlayer() and 0 or phys_bone_id, 0, true, false)
		end

		local mat = ent:GetBoneMatrix(ent:TranslatePhysBoneToBone(phys_bone_id))
		local offset_pos = Vector()
		local offset_ang = Angle()
		
		if(mat)then
			offset_pos, offset_ang = WorldToLocal(hit_pos, (normal):Angle(), mat:GetTranslation(), mat:GetAngles())
		end
		
		local phys = ent:GetPhysicsObjectNum(phys_bone_id or 0)
		if IsValid(phys) then
			phys:ApplyForceOffset(-normal * self.Damage * 200, hit_pos)
		end

		self.HitEntity = ent
		self.phys_bone_id = phys_bone_id
		self.Hit = true

		if org then
			org.LodgedEntities = org.LodgedEntities or {}
			org.LodgedEntities[#org.LodgedEntities + 1] = {
				PhysBoneID = self.phys_bone_id,
				OffsetPos = offset_pos,
				OffsetAng = offset_ang,
				CrossbowBolt = self:GetClass() == "crossbow_projectile",
				model = self:GetModel()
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
		end

		if org then
			SafeRemoveEntity(self)
		end
	end

	function ENT:PhysicsCollide(data, physobj)
		if data.DeltaTime > .2 and data.Speed > 200 and !self.Hit then
            local dir = data.HitPos - (data.HitPos + self:GetAngles():Forward() * -5)
            --print(dir:GetNormalized())
            local hitNormal = data.HitNormal
            local ApproachAngle = math.deg(math.asin(hitNormal:DotProduct(dir:GetNormalized())))
	        local MaxRicAngle = 10
            --print(ApproachAngle)

            --if ApproachAngle < MaxRicAngle * 1 then 
            --        --[[local effectpoint = self:GetPos()
            --        timer.Simple(.1,function()
            --            local effectdata = EffectData()
            --            effectdata:SetOrigin( effectpoint )
            --            effectdata:SetScale(1)
            --            effectdata:SetMagnitude(2)
            --            effectdata:SetRadius(0.1)
            --            util.Effect( "Sparks", effectdata )
            --        end)
            --        local NewVec = dir:Angle()
            --        NewVec:RotateAroundAxis(hitNormal, 180)
            --        NewVec = NewVec:Forward()
            --        self:SetVelocity(self:GetAngles():Forward() * -1000)]]--
--
            --    return 
            --end

            timer.Simple(.1,function()
                local effectdata = EffectData()
                effectdata:SetOrigin( data.HitPos )
                effectdata:SetScale(0.1)
                effectdata:SetMagnitude(2)
                effectdata:SetRadius(0.1)
                util.Effect( "Sparks", effectdata )
            end)
			self:Hit(data.HitEntity, data.HitPos, 0, data.OurOldVelocity:GetNormalized())
            self:DamagePly(data.HitEntity, data.HitObject:GetMaterial(), data.HitPos) 
            return 
		end
	end

	function AeroDrag(ent, forward, mult, spdReq)
		if(constraint.HasConstraints(ent))then
			return
		end
		
		if ent:IsPlayerHolding() then return end
		local Phys = ent:GetPhysicsObject()
		if not IsValid(Phys) then return end
		local Vel = Phys:GetVelocity()
		local Spd = Vel:Length()
	
		if not spdReq then
			spdReq = 300
		end
	
		if Spd < spdReq then return end
		mult = mult or 1
		local Pos, Mass = Phys:LocalToWorld(Phys:GetMassCenter()), Phys:GetMass()
		Phys:ApplyForceOffset(Vel * Mass / 6 * mult, Pos + forward)
		Phys:ApplyForceOffset(-Vel * Mass / 6 * mult, Pos - forward)
		Phys:AddAngleVelocity(-Phys:GetAngleVelocity() * Mass / 1000)
	end

    local vecSmoke = Vector(255,255,255)
    function ENT:Think()
		AeroDrag(self, self:GetAngles():Forward(), .6)
        self:NextThink(CurTime() + 0.1)
    end

	function ENT:Use(ply)
	end

	function ENT:OnTakeDamage(dmginfo)
	end
    local fleshmats = {
        ["flesh"] = true,
        ["player"] = true
    }
	function ENT:DamagePly(ent,mat,hitpos)
		if self.Exploded then return end
		self.Exploded = true
		local SelfPos, Owner = self:LocalToWorld(self:OBBCenter()), self
        local DmgInfo = DamageInfo()
        DmgInfo:SetDamage(self.Damage)
        DmgInfo:SetDamageForce(self:GetAngles():Forward() * self.Force)
        DmgInfo:SetDamagePosition(hitpos)
        DmgInfo:SetDamageType(DMG_BULLET)
        DmgInfo:SetInflictor(self)
        DmgInfo:SetAttacker(self)
        ent:TakeDamageInfo(DmgInfo)
        --print(mat)
        self:EmitSound( fleshmats[mat] and self.FleshHit or self.HitSound)
        util.Decal( fleshmats[mat] and "Impact.Flesh" or "Impact.Concrete", SelfPos + self:GetAngles():Forward() * -5, SelfPos + self:GetAngles():Forward() * 500, self )
        self:Remove()
	end

	function hg.TakeArrow(ent, ply)
		local org = ent.organism
		
		if !IsValid(ent) or !org or !org.LodgedEntities or #org.LodgedEntities == 0 then return end
		
		local i = hg.BestArrowToTake(ent)
		
		if !i or i == 0 then return end

		local tbl = table.remove(org.LodgedEntities, i)

		local mat = ent:GetBoneMatrix(ent:TranslatePhysBoneToBone(tbl.PhysBoneID or 0))
		
		if mat then
			local lpos, lang = tbl.OffsetPos, tbl.OffsetAng
			local woundBone = ent:GetBoneName(ent:TranslatePhysBoneToBone(tbl.PhysBoneID or 0))
			
			for i = 1, 5 do
				hg.organism.AddWoundManual(org.owner, 50, vector_origin, AngleRand(-180, 180), woundBone, CurTime() + math.Rand(0, 2))
			end
		end

		if tbl.takeent then
			if ply:HasWeapon(tbl.takeent) then
				local ent = ents.Create(tbl.takeent)
				ent:SetPos(ply:EyePos())
				ent.IsSpawned = true
				ent:Spawn()
			else
				ply:Give(tbl.takeent)
			end
		else
			ply:GiveAmmo(1, "Arrow", true)
			ply:EmitSound("weapons/bow_deerhunter/arrow_load_0"..math.random(3)..".wav", 55)	
		end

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

		ent:EmitSound("arrow_tear.wav")
	end

	concommand.Add("hg_takearrow", function(ply, cmd, args)
		if ply.organism and ply.organism.LodgedEntities and ply.organism.canmove then
			hg.TakeArrow(ply, ply)
		end
	end)

	hook.Add("Player Think", "takeArrowFunc", function(ply, ent)
		if ply.organism and ply.organism.canmove and ply:KeyPressed(IN_USE) then
			if (ply.GetNWFloat and (ply:GetNWFloat("HG_StuckPullUntil", 0) or 0) > CurTime()) then return end

			local tr = hg.eyeTrace(ply)

			local ent = tr.Entity
			if hg.TryStartLodgedPull and hg.TryStartLodgedPull(ply, ent) then return end
			if not IsValid(ent) then return end
			if ent ~= ply and hg.IsStandingBody and hg.IsStandingBody(ent) then return end

			hg.TakeArrow(ent, ply)
		end
	end)
elseif CLIENT then
	hook.Add("radialOptions", "takearrow", function()
		local ply = LocalPlayer()
		
		if ply.organism and ply.organism.canmove and ply.organism.LodgedEntities and #ply.organism.LodgedEntities > 0 then
			local i = hg.BestArrowToTake(ply)

			if !i or i == 0 then return end

			if i and ply.organism.LodgedEntities[i] then
				local class = ply.organism.LodgedEntities[i].takeent
				local ent = weapons.GetStored(class)
				local tbl = {
					function()
						RunConsoleCommand("hg_takearrow")
					end,
					"Take "..(ent and ent.PrintName or "arrow").." from yourself"
				}
				hg.radialOptions[#hg.radialOptions + 1] = tbl
			end
		end
	end)

	hg.lodgedmodels = hg.lodgedmodels or {}

	function hg.ProjectilesDraw(ent, ply)
		if !IsValid(arrowasdasd) then
			arrowasdasd = ClientsideModel("models/z_city/nmrih/items/arrow/ammo_arrow_single.mdl")
			arrowasdasd:SetNoDraw(true)
		end

		if ent.organism and ent.organism.LodgedEntities then
			for i, settings in ipairs(ent.organism.LodgedEntities) do				
				-- Held hides the lodged copy while the weapon is still in the
				-- attacker's hand or while the pull minigame draws the actual
				-- weapon at the wound. When it becomes a free lodged blade the
				-- field is nil and this model is the visible blade.
				if settings.Held then continue end

				local arrow = hg.lodgedmodels[settings.model] or arrowasdasd
				
				if settings.model then
					if !IsValid(hg.lodgedmodels[settings.model]) then
						local model = ClientsideModel(settings.model)
						model:SetNoDraw(true)
						
						hg.lodgedmodels[settings.model] = model
					end
					
					arrow = hg.lodgedmodels[settings.model]
				end

				if !IsValid(arrow) then continue end

				-- Stuck melee weapons store the actual bone name: the hit may
				-- have happened on a standing player hitbox (no physics bone),
				-- so PhysBoneID alone is not enough.
				local mat
				if settings.LodgedBone then
					local bone = ent.LookupBone and ent:LookupBone(settings.LodgedBone)
					mat = bone and bone >= 0 and ent:GetBoneMatrix(bone) or nil
				end
				if not mat then
					mat = ent:GetBoneMatrix(ent:TranslatePhysBoneToBone(settings.PhysBoneID))
				end
				if !mat then continue end -- bone not set up yet (or invalid phys bone)
				local pos, ang = LocalToWorld(settings.OffsetPos, settings.OffsetAng, mat:GetTranslation(), mat:GetAngles())

				-- Per-press tug: the lodged model is pulled slightly out of the
				-- wound and rattles around, then settles again.
				if settings.StuckMelee then
					local jiggleUntil = ent.GetNWFloat and ent:GetNWFloat("HG_StuckJiggle", 0) or 0
					local left = jiggleUntil - CurTime()
					if left > 0 then
						local amp = math.Clamp(left / 0.4, 0, 1)
						local outward = -ang:Forward()
						pos = pos + outward * (1.8 * amp)
						pos = pos + ang:Right() * (math.sin(CurTime() * 78) * 1.2 * amp)
						ang:RotateAroundAxis(ang:Up(), math.sin(CurTime() * 63) * 5 * amp)
						ang:RotateAroundAxis(ang:Right(), math.cos(CurTime() * 71) * 3.5 * amp)
					end
				end
	
				arrow:SetPos(pos)
				arrow:SetAngles(ang)

				-- glass shards stick at a smaller size (settings.scale)
				local scale = settings.scale or 1
				if arrow:GetModelScale() != scale then arrow:SetModelScale(scale, 0) end

				arrow:SetupBones()
				arrow:DrawModel()
			end

		end
	end

	function ENT:Draw()
		self:DrawModel()
		
		if(self.PostDraw)then
			self:PostDraw()
		end
	end
end