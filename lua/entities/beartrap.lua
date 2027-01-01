AddCSLuaFile()

-- Deployed beartrap (spawned by weapon_hg_beartrap).
-- The entity script was missing from this build, which is why the traps never
-- appeared: ents.Create("beartrap") returned NULL and nothing happened.
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Beartrap"
ENT.Instructions = "Heavy steel bear trap. Stepping into it clamps a limb and pins you in place until someone opens it (E) or 30 seconds pass."
ENT.Author = "MeleeCorp"
ENT.Category = "Homigrad"
ENT.Spawnable = false
ENT.AdminSpawnable = false

if SERVER then
	local MODEL = "models/stiffy360/beartrap.mdl"
	local LOOK = 60 -- how far around it bodies are looked at (their middle can be far from the foot)
	-- the jaws themselves, open: a foot or a hand has to be in them. (The model is 11 wide, the rest
	-- of its length is chain.)
	local JAW, JAW_LOW, JAW_HIGH = 6.5, -4, 6
	local RELEASE_TIME = 30 -- auto open after this long
	local REARM_TIME = 5 -- cannot snap again for this long after opening
	local TRAP_MASS = 40
	local TRAPPED_MASS = 5000

	local LIMB_BONES = {
		["ValveBiped.Bip01_L_Foot"] = { limb = "lleg", input = "lleglow", foot = true },
		["ValveBiped.Bip01_R_Foot"] = { limb = "rleg", input = "rleglow", foot = true },
		["ValveBiped.Bip01_L_Hand"] = { limb = "larm", input = "larmlow" },
		["ValveBiped.Bip01_R_Hand"] = { limb = "rarm", input = "rarmlow" },
	}

	-- how far from the middle of the jaws the line a-b passes, nil when it is not in them
	function ENT:InJaws(a, b)
		a, b = self:WorldToLocal(a), self:WorldToLocal(b)
		local best
		for i = 0, 4 do
			local p = LerpVector(i / 4, a, b)
			if p.z > JAW_LOW and p.z < JAW_HIGH then
				local far = p.x * p.x + p.y * p.y
				if far < JAW * JAW and (not best or far < best) then best = far end
			end
		end
		return best
	end

	local function playSeq(ent, names, nextNames)
		for _, name in ipairs(names) do
			local seq = ent:LookupSequence(name)
			if seq and seq >= 0 then
				ent:ResetSequence(seq)
				ent:SetPlaybackRate(1)
				ent.AnimUntil = CurTime() + math.max(ent:SequenceDuration(seq), 0.05)
				ent.AnimNext = nextNames
				return true
			end
		end
		return false
	end

	function ENT:Initialize()
		self:SetModel(MODEL)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:SetSolid(SOLID_VPHYSICS)
		self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
		self:SetUseType(SIMPLE_USE)

		local phys = self:GetPhysicsObject()
		if IsValid(phys) then
			phys:Wake()
			phys:SetMass(TRAP_MASS)
		end

		self.Armed = true
		self.IsTrapped = false
		self.RearmAt = CurTime() + 1 -- small arming delay so it can't snap on the deployer
		self.NextBite = 0
		self.AnimUntil = 0

		playSeq(self, { "open", "Open" }, { "openidle", "OpenIdle" })
	end

	function ENT:OnRemove()
		timer.Remove("BeartrapRelease_" .. self:EntIndex())
		self:ReleaseTrap(true)
	end

	-- The foot or hand of ent that is in the jaws. Returns limb key and bone.
	function ENT:GetClosestLimb(ent)
		local best, bestLimb, bestBone
		local standing = ent:IsPlayer()
		-- over it in the air is not in it
		if standing and not ent:IsOnGround() then return end
		for boneName, data in pairs(LIMB_BONES) do
			-- (the hands of somebody on their feet hang beside them: near is not in it)
			if standing and not data.foot then continue end
			local boneID = ent:LookupBone(boneName)
			local m = boneID and ent:GetBoneMatrix(boneID)
			if m then
				local a, b = m:GetTranslation(), nil
				if standing then
					-- on the sole: from the heel to the toes, at the height they stand on. (Bones of a
					-- walking player can be old on the server: not used when they are somewhere else.)
					if math.abs(a.x - ent:GetPos().x) > 26 or math.abs(a.y - ent:GetPos().y) > 26 then continue end
					local up = a.z - ent:GetPos().z
					if up > 9 then continue end -- lifted for a step
					local toe = ent:LookupBone((string.gsub(boneName, "Foot", "Toe0")))
					local tm = toe and ent:GetBoneMatrix(toe)
					b = tm and tm:GetTranslation() or a + ent:GetForward() * 6
					a.z, b.z = ent:GetPos().z + 1, ent:GetPos().z + 1
				else
					b = a + m:GetForward() * (data.foot and 6 or 5)
				end
				local far = self:InJaws(a, b)
				if far and (not best or far < best) then best, bestLimb, bestBone = far, data, boneID end
			end
		end
		-- right on top of it with both feet: whichever is on its side
		if not bestLimb and standing and self:InJaws(ent:GetPos() + vector_up, ent:GetPos() + vector_up) then
			local name = (self:GetPos() - ent:GetPos()):Dot(ent:GetRight()) >= 0 and "ValveBiped.Bip01_R_Foot" or "ValveBiped.Bip01_L_Foot"
			bestLimb, bestBone = LIMB_BONES[name], ent:LookupBone(name)
		end
		return bestLimb, bestBone
	end
	function ENT:CanCatch(ent)
		if not IsValid(ent) or ent == self then return false end
		if ent:IsPlayer() then
			-- already ragdolled players are handled through their ragdoll
			return ent:Alive() and not IsValid(ent.FakeRagdoll) and not (hg.StaysUp and hg.StaysUp(ent))
		end
		return ent:IsRagdoll()
	end

	function ENT:TryTrap()
		if not self.Armed or self.IsTrapped then return end
		if CurTime() < (self.RearmAt or 0) then return end
		local pos = self:GetPos()
		for _, ent in ipairs(ents.FindInSphere(pos, LOOK)) do
			if self:CanCatch(ent) then
				local data, boneID = self:GetClosestLimb(ent)
				if data then
					self:TriggerTrap(ent, data, boneID)
					return
				end
			end
		end
	end

	function ENT:ApplyOrganismDamage(victim, data, dmgInfo)
		if not IsValid(victim) or not victim.organism then return end
		local input = hg.organism and hg.organism.input_list and hg.organism.input_list[data.input]
		if input then
			-- dmg 1.0 is already enough to reach 1.0 on the limb (legs()/arms() multiply it)
			input(victim.organism, 0, 1.0, dmgInfo)
		end
		if self.poisoned2 and victim.organism then
			victim.organism.poison4 = CurTime()
			self.poisoned2 = nil
		end
	end

	-- Welds the caught ragdoll limb to the trap so the victim is pinned.
	function ENT:AttachVictim()
		local victim = self.TrappedEntity
		local data = self.TrappedLimb
		if not self.IsTrapped or not data then return end

		local rag
		if IsValid(victim) and victim:IsPlayer() then
			rag = victim.FakeRagdoll
		else
			rag = victim
		end
		if not IsValid(rag) or not rag:GetPhysicsObjectCount() or rag:GetPhysicsObjectCount() < 1 then return end

		local boneID = rag:LookupBone(self.TrappedBoneName or "")
		if not boneID then
			boneID = rag:LookupBone(data.limb == "lleg" and "ValveBiped.Bip01_L_Foot"
				or data.limb == "rleg" and "ValveBiped.Bip01_R_Foot"
				or data.limb == "larm" and "ValveBiped.Bip01_L_Hand"
				or "ValveBiped.Bip01_R_Hand")
		end
		if not boneID then return end

		local physID = rag:TranslateBoneToPhysBone(boneID)
		if not physID or physID < 0 then return end
		local phys = rag:GetPhysicsObjectNum(physID)
		if not IsValid(phys) then return end

		if IsValid(self.WeldConstraint) then self.WeldConstraint:Remove() end
		phys:Wake()
		local trapPhys = self:GetPhysicsObject()
		if IsValid(trapPhys) then
			trapPhys:Wake()
			trapPhys:SetMass(TRAPPED_MASS)
		end

		self.WeldConstraint = constraint.Weld(rag, self, physID, 0, 0, false, false)
	end

	function ENT:TriggerTrap(ent, data, boneID)
		self.Armed = false
		self.IsTrapped = true
		self.TrappedEntity = ent
		self.TrappedLimb = data
		self.TrappedBoneName = nil
		for name, d in pairs(LIMB_BONES) do
			if d == data then
				self.TrappedBoneName = name
				break
			end
		end

		playSeq(self, { "snap", "Snap", "close" }, { "closedidle", "ClosedIdle" })
		self:EmitSound("physics/metal/metal_solid_impact_hard4.wav", 80, 95)
		self:EmitSound("physics/flesh/flesh_impact_bullet1.wav", 75, 90)

		local dmg = DamageInfo()
		dmg:SetDamage(80)
		dmg:SetDamageType(DMG_SLASH)
		dmg:SetAttacker(IsValid(self.owner) and self.owner or self)
		dmg:SetInflictor(self)
		dmg:SetDamagePosition(self:GetPos())

		if ent:IsPlayer() then
			hg.Fake(ent)
			timer.Simple(0, function()
				if not IsValid(self) or not self.IsTrapped then return end
				local victim = self.TrappedEntity
				if not IsValid(victim) then return end
				self:AttachVictim()
				self:ApplyOrganismDamage(victim, data, dmg)
				if victim.organism then
					victim.organism.painadd = (victim.organism.painadd or 0) + 50
				end
			end)
		else
			self:AttachVictim()
			local owner = hg.RagdollOwner(ent)
			self:ApplyOrganismDamage(IsValid(owner) and owner or ent, data, dmg)
		end

		timer.Create("BeartrapRelease_" .. self:EntIndex(), RELEASE_TIME, 1, function()
			if IsValid(self) then self:ReleaseTrap() end
		end)
	end

	function ENT:ReleaseTrap(silent)
		timer.Remove("BeartrapRelease_" .. self:EntIndex())

		if IsValid(self.WeldConstraint) then
			self.WeldConstraint:Remove()
		end
		self.WeldConstraint = nil

		local phys = self:GetPhysicsObject()
		if IsValid(phys) then
			phys:SetMass(TRAP_MASS)
			phys:Wake()
		end

		self.IsTrapped = false
		self.TrappedEntity = nil
		self.TrappedLimb = nil
		self.TrappedBoneName = nil
		self.NextBite = 0
		self.Armed = true
		self.RearmAt = CurTime() + REARM_TIME

		playSeq(self, { "open", "Open" }, { "openidle", "OpenIdle" })
		if not silent then
			self:EmitSound("physics/metal/metal_solid_impact_soft2.wav", 75, 115)
		end
	end

	function ENT:Use(activator)
		if not self.IsTrapped then return end
		if not IsValid(activator) or not activator:IsPlayer() then return end
		if activator == self.TrappedEntity then return end
		self:ReleaseTrap()
	end

	function ENT:Think()
		-- anim (scripted) entities only advance their sequence when asked to
		self:FrameAdvance()

		-- sequence chaining (open -> openidle, snap -> closedidle)
		if self.AnimNext and CurTime() >= (self.AnimUntil or 0) then
			local nextNames = self.AnimNext
			self.AnimNext = nil
			playSeq(self, nextNames, nil)
		end

		if self.IsTrapped then
			local victim = self.TrappedEntity
			if not IsValid(victim) or (victim:IsPlayer() and not victim:Alive()) then
				-- A dead victim must be let go: the player entity outlives the
				-- death, and holding on to it re-faked the RESPAWNED player and
				-- welded their new body back to the trap from across the map.
				self:ReleaseTrap()
			else
				-- pin the player: no getting up while the trap holds them
				local ply = victim:IsPlayer() and victim or hg.RagdollOwner(victim)
				if IsValid(ply) and ply:IsPlayer() and ply:Alive() then
					ply.fakecd = CurTime() + 1
					if not IsValid(ply.FakeRagdoll) then
						hg.Fake(ply)
						timer.Simple(0, function()
							if IsValid(self) and self.IsTrapped then self:AttachVictim() end
						end)
					end

					-- slow bleeding / crushing damage (on the ragdoll when faked,
					-- that is what the damage hooks forward to the player)
					if CurTime() >= (self.NextBite or 0) then
						self.NextBite = CurTime() + 2
						local dmg = DamageInfo()
						dmg:SetDamage(2)
						dmg:SetDamageType(DMG_SLASH)
						dmg:SetAttacker(IsValid(self.owner) and self.owner or self)
						dmg:SetInflictor(self)
						dmg:SetDamagePosition(self:GetPos())
						local rag = ply.FakeRagdoll
						dmg:SetDamageForce(vector_up * 4)
						if IsValid(rag) then
							rag:TakeDamageInfo(dmg)
						else
							ply:TakeDamageInfo(dmg)
						end
					end
				end
			end
		else
			self:TryTrap()
		end

		self:NextThink(CurTime())
		return true
	end
end
