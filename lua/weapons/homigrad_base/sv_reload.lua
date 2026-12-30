--
local CurTime = CurTime
util.AddNetworkString("hgwep reload")
function SWEP:Reload(time)
	if self.reload then return end
	if hg.Dual and hg.Dual.NoReload(self) then return end
	if IsValid(self:GetOwner().FakeRagdoll) and self:GetOwner().FakeRagdoll.ConsLH then return end
	if not self:CanUse() or not self:CanReload() then self:OnCantReload() return end
	self.LastReload = CurTime()
	self:ReloadStart()
	self:ReloadStartPost()
	local org = self:GetOwner().organism
	self.StaminaReloadMul = (org and ((2 - (self:GetOwner().organism.stamina[1] / 180)) + ((org.pain / 40) + (org.larm / 3) + (org.rarm / 5)) - (1 - math.Clamp(org.recoilmul or 1,0.45,1.4))) or 1)
	self.StaminaReloadMul = math.Clamp(self.StaminaReloadMul,0.65,1.5)
	self.StaminaReloadTime = self.ReloadTime * self.StaminaReloadMul
	self.StaminaReloadTime = (self.StaminaReloadTime + (self:Clip1() > 0 and -self.StaminaReloadTime/3 or 0 ))
	self.reload = self.LastReload + self.StaminaReloadTime
	self.dwr_reverbDisable = true
	net.Start("hgwep reload")
		net.WriteEntity(self)
		net.WriteFloat(self.LastReload)
		net.WriteInt(self:Clip1(),10)
		net.WriteFloat(self.StaminaReloadTime)
		net.WriteFloat(self.StaminaReloadMul)
	net.Broadcast()
end

function SWEP:OnCantReload()

end

function SWEP:ReloadStart()
	self:SetHold(self.ReloadHold or self.HoldType)
	hook.Run("HGReloading", self)
	--if self.ReloadSound then self:GetOwner():EmitSound(self.ReloadSound, 60, 100, 0.8, CHAN_AUTO) end
end

local randomgovno = {
	"Shit.. I missed...",
	"Fuck.. I dropped it...",
}

local function FailSafe(ply)
	if not IsValid(ply) then return end
	local job = ply.hgFloorReload
	ply.hgFloorReload = nil
	ply:SetNW2Bool("FloorReloading", false)
	if not job then return end
	timer.Remove(job.timer)
	if IsValid(job.weapon) and ply:GetNetVar("carryent2") == job.weapon then
		hg.SetCarryEnt2(ply)
	end
end

local function SafeCheck(ply, job)
	-- Sound timers can fire after cancellation, even during a new reload.
	if not IsValid(ply) or ply.hgFloorReload ~= job then return false end
	local ent, org = job.weapon, ply.organism
	if not ply:Alive() or not org or org.otrub or (org.rarmamputated and org.larmamputated)
		or not IsValid(ent) or IsValid(ent:GetOwner())
		or ent:GetPos():DistToSqr(ply:GetPos()) > 6000
		or (ply:GetNetVar("carryent2") ~= ent and not IsValid(ply.FakeRagdoll))
		or not ply:GetNW2Bool("FloorReloading", false) then
		FailSafe(ply)
		return false
	end
	return true
end

local mRandom, mRand, mClamp = math.random, math.Rand, math.Clamp

concommand.Add("hg_reloadfloorweapon", function(ply, cmd, args)
	if not IsValid(ply) or not ply:Alive() then return end
	local org = ply.organism
	if not org or org.otrub or (org.pain or 0) > 50 or (org.rarmamputated and org.larmamputated) then return end
	if ply.hgFloorReload and SafeCheck(ply, ply.hgFloorReload) then return end

	local trace = hg.eyeTrace(ply)
	local ent = trace and IsValid(trace.Entity) and trace.Entity or ply:GetNetVar("carryent")
	if not IsValid(ent) or not ishgweapon(ent) or IsValid(ent:GetOwner()) then return end
	if ent:GetPos():DistToSqr(ply:GetPos()) > 6000 then return end
	local held = heldents and heldents[ent:EntIndex()]
	if held and held[2] ~= ply then return end

	local isshotgun = (ent.Base == "weapon_m4super" or ent:GetClass() == "weapon_m4super")
	local clip, maxclip, ammocount = ent:Clip1(), ent:GetMaxClip1(), ply:GetAmmoCount(ent.Primary.Ammo)

	if clip >= maxclip then return end

	local pump = isshotgun and clip > 0 and not ent.drawBullet and ammocount <= 0
	if ammocount > 0 or pump then
		local phys = ent:GetPhysicsObject()
		if not IsValid(phys) then return end
		local job = {weapon = ent, timer = "FloorReload_" .. ply:EntIndex()}
		ply.hgFloorReload = job
		hg.SetCarryEnt2(ply, ent, 0, phys:GetMass(), vector_origin, ply:GetAimVector() * 10 + ply:GetUp() * -25 + ply:GetShootPos(), ply:EyeAngles())
		if ply:GetNetVar("carryent2") ~= ent then FailSafe(ply) return end
		ply:EmitSound("physics/body/body_medium_impact_soft"..mRandom(7)..".wav", 55)
		ply:ViewPunch(AngleRand(-2, 2))
		ply:SetNW2Bool("FloorReloading", true)

		if ent.FakeReloadSounds ~= nil then
			for i, snd in pairs(ent.FakeReloadSounds) do
				if isnumber(i) then
					timer.Simple(i * mRand(3.2, 3.6) * (pump and 0.5 or 1), function()
						if not SafeCheck(ply, job) then return end

						local consciousness = ply.organism.consciousness or 1
						if consciousness <= 0 or mRandom(math.max(1, math.floor(10 * consciousness))) == 5 * consciousness then
							ent:EmitSound("physics/metal/weapon_impact_hard"..mRandom(3)..".wav", 65)
							ply:Notify(randomgovno[mRandom(#randomgovno)], 10)
							ply:EmitSound("physics/body/body_medium_impact_soft"..mRandom(7)..".wav", 55)
							ply:ViewPunch(AngleRand(-3, 3))
							FailSafe(ply)

							return
						end

						ent:EmitSound(snd)
						local mul = mClamp(i * 2, 0.2, 1.1)
						ply:ViewPunch(AngleRand(-3 * mul, 3 * mul))
					end)
				end
			end
		end

		timer.Create(job.timer, (ent.ReloadTime or 4) + mRand(0.8, 1.8) * (pump and 0.5 or 1), 1, function()
			if not SafeCheck(ply, job) then return end

			ply:EmitSound("physics/body/body_medium_impact_soft"..mRandom(7)..".wav", 55)
			ply:ViewPunch(AngleRand(-2, 2))
			FailSafe(ply)
			ply:PickupWeapon(ent)
			if not IsValid(ent) or ent:GetOwner() ~= ply then return end
			ply:SetActiveWeapon(ent)
			ent:ReloadEnd()
		end)
	end
end)

hook.Add("PlayerDeath", "fixgovno", FailSafe)
hook.Add("PlayerDisconnected", "hg_cancel_floor_reload", FailSafe)
