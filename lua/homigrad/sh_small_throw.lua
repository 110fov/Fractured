-- Small things that are thrown and never swung (the throwing knife, the shuriken): how they are
-- held and the throw. The hand is placed in front of the chest every frame, so walking and
-- running cannot swing the arm into the body.
-- hg.SmallThrow(SWEP, { fingers = {..}, release = function(self, ply) .. end })

if SERVER then AddCSLuaFile() end
hg = hg or {}

function hg.SmallThrow(SWEP, o)
	SWEP.HoldType = "normal"
	function SWEP:Animation() self:SetHold(self.HoldType) end

	function SWEP:PrimaryAttack()
		if CLIENT then return end
		if self.cooldowndeploy and self.cooldowndeploy > CurTime() then return end
		local ply = self:GetOwner()
		if not IsValid(ply) or not ply:Alive() then return end
		if self.hgNextThrow and self.hgNextThrow > CurTime() then return end
		-- NPCs throw at once
		if not ply:IsPlayer() then self:ReleaseThrow(ply) return end
		if ply.organism and (ply.organism.otrub or ply.organism.rarmamputated and ply.organism.larmamputated) then return end
		self.hgNextThrow = CurTime() + 1.1
		local arm = not IsValid(ply.FakeRagdoll) and not ply:InVehicle()
		if arm then hg.WeaponToss(ply, self, 1) else hg.SendHatchetThrowGesture(ply) end
		timer.Simple(arm and hg.TOSS_WINDUP or 0.28, function()
			if not IsValid(self) then return end
			if not IsValid(ply) or not ply:Alive() or self:GetOwner() ~= ply or ply:GetActiveWeapon() ~= self then return end
			local kind = self.fracToss
			hg.lastThrowable = nil
			self:ReleaseThrow(ply)
			if arm then
				hg.ThrownFromHand(ply, self, hg.lastThrowable, kind)
				ply:ViewPunch(Angle(2.4, 0.8, -3))
			end
		end)
	end

	if SERVER then return end

	-- drawn after the arms are where they belong (fake/sh_render.lua calls the second one)
	function SWEP:DrawWorldModel()
		local owner = self:GetOwner()
		if not IsValid(owner) or not owner:IsPlayer() then self:DrawWorldModel2() end
	end
	function SWEP:DrawWorldModel2()
		if not IsValid(self.model) then self.model = ClientsideModel(self.WorldModel) end
		local mdl, owner = self.model, self:GetOwner()
		if not IsValid(mdl) then return end
		mdl:SetNoDraw(true)
		mdl:SetModelScale(self.ModelScale or 1)
		local pos, ang = self:GetPos(), self:GetAngles()
		if IsValid(owner) then
			local body = owner:IsPlayer() and hg.GetCurrentCharacter(owner) or owner
			local left = owner.organism and owner.organism.rarmamputated
			local b = body:LookupBone("ValveBiped.Bip01_" .. (left and "L" or "R") .. "_Hand")
			local m = b and body:GetBoneMatrix(b)
			if not m then return end
			pos, ang = LocalToWorld(self.offsetVec, self.offsetAng, m:GetTranslation(), m:GetAngles())
		end
		mdl:SetPos(pos)
		mdl:SetAngles(ang)
		mdl:SetupBones()
		mdl:DrawModel()
	end
	local gone = SWEP.OnRemove
	function SWEP:OnRemove()
		if gone then gone(self) end
		if IsValid(self.model) then self.model:Remove() end
	end

	function SWEP:FracHold(ply, ent)
		if ent ~= ply then return end
		local H = hg.FracHands
		local fr = H.Frame(ply)
		if not fr or not hg.CanUseRightHand(ply) then return end
		-- the throw takes the arm over from here (cl_item_hands.lua)
		local toss = ply.fracItem
		if toss and toss.toss and CurTime() - toss.at > 0.14 then self.hgHeldW = 0 return end
		local now = CurTime()
		local dt = math.Clamp(now - (self.hgHeldAt or now), 0, 0.1)
		self.hgHeldAt = now
		self.hgHeldW = math.Approach(self.hgHeldW or 0, 1, dt / 0.3)
		local speed = ply:GetVelocity():Length2D()
		self.hgRun = Lerp(1 - math.exp(-dt * 7), self.hgRun or 0, math.Clamp((speed - 90) / 160, 0, 1))
		self.hgWalk = Lerp(1 - math.exp(-dt * 7), self.hgWalk or 0, math.Clamp(speed / 90, 0, 1))
		-- in step with the legs
		self.hgStep = (self.hgStep or 0) + dt * (3.2 + speed * 0.036)
		local run, walk = self.hgRun, self.hgWalk * (1 - self.hgRun)
		local s, c = math.sin(self.hgStep), math.cos(self.hgStep * 2)
		local breath = math.sin(now * 1.5 + ply:EntIndex())
		local f, r, z = fr.fwd, fr.right, fr.up
		-- ready beside the chest; running it is pumped along, still out to the side
		local at = fr.mid + f * (Lerp(run, 12.5, 9) + 0.7 * s * walk + 4 * s * run)
			+ r * (Lerp(run, 8, 10.5) - 0.8 * s * run)
			+ z * (Lerp(run, -5, -8.5) + 0.22 * breath + 0.45 * c * walk + (1.2 * c + 2.4 * s) * run)
		local fingers = f * Lerp(run, 0.62, 0.8) + z * Lerp(run, 0.72, 0.42) - r * 0.2
		local ang = H.PalmAngle(fingers, -r * 0.9 + z * 0.1 - f * 0.3)
		H.ElbowOut(ply, fr, "R", 8, 11, Lerp(run, -1, -5))
		H.Place(ply, self, "R", H.Reach(fr, "R", H.WristFor(at, ang), 22), ang, H.Ease(self.hgHeldW))
		local k = o.fingers or { -30, -46, -30 }
		H.Fingers(ply, "R", { k[1], k[2], k[3], w = self.hgHeldW, pinch = 1.4, pinchw = 1 })
	end
end