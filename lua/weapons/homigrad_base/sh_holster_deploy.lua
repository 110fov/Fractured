AddCSLuaFile()
--
SWEP.CooldownHolster = 0.75
SWEP.HolsterSnd = {"homigrad/weapons/holster_rifle.mp3", 55, 100, 110}
SWEP.CooldownDeploy = 1
SWEP.DeploySnd = {"homigrad/weapons/draw_rifle.mp3", 65, 100, 110}

-- Seconds it takes to get it out. Assassins are quicker, with guns only: a blade that
-- jumps into the hand would give them away.
-- ply.hgDrawRate: a mode can hand out its own (1 is normal, 0.55 nearly twice as fast)
local ASSASSIN = { traitor_assasin = true, traitor_assassin = true }
function hg.DrawRate(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return 1 end
	return ply.hgDrawRate or ASSASSIN[ply.SubRole or ""] and 0.55 or 1
end
-- (sent along with the time it is ready, so that everybody sees it at the right speed)
function SWEP:DeployLen()
	local l = self.GetDeployTook and self:GetDeployTook() or 0
	return l > 0 and l or self.CooldownDeploy / self.Ergonomics
end
function SWEP:StartDeploy(time)
	local len = self.CooldownDeploy / self.Ergonomics * hg.DrawRate(self:GetOwner())
	self:SetDeployTook(len)
	self.deploy = time + len
	self:SetDeploy(self.deploy)
end

--!! fix ts shit
function SWEP:Step_HolsterDeploy(time)
	local deploy = self:GetDeploy()
	self.deploy = deploy ~= 0 and deploy or nil
	--self.holster = self:GetHolster() != 0 and self:GetHolster() or nil

	if self.deploy and self.deploy < time then if self.Deploy_End then self:Deploy_End() end end
	--if self.holster and self.holster < time then if self.Holster_End then self:Holster_End() end end
end

function SWEP:WeaponDeployPost()
end

if SERVER then return end

--SWEP.endedholster = false
function SWEP:Holster(wep)
	--[[if self.endedholster == true then
		input.SelectWeapon(wep)
		return true
	end]]

	--self.endedholster = false

	--if self.holster ~= nil then return false end

	if not IsFirstTimePredicted() then return end

	if self.deploy then
		self:SetDeploy(0)
		self.deploy = nil
	end
	self.reload = nil

	if self.WorldModelFake then self:PlayAnim("idle", 1, not self.NoIdleLoop) end

	do return true end --!!

	self:AttachAnim()

	local time = CurTime()
	if self.holster and self.holster - CurTime() < 0 then self:Holster_End() end

	wep = IsValid(wep) and wep or self:GetOwner():GetWeapon("weapon_hands_sh")
	self:SetHolsterWep(wep)

	self.holster = time + self.CooldownHolster / self.Ergonomics
	self:SetHolster(self.holster)

	--self.endedholster = true

	return true
end

function SWEP:Holster_End()
	if IsValid(self:GetHolsterWep()) then
		input.SelectWeapon(self:GetHolsterWep())
	end

	if not IsValid(self:GetOwner()) or self:GetOwner():GetActiveWeapon() ~= self then
		self:SetHolsterWep(NULL)
		self.holster = nil
		self:SetHolster(0)
	end

	--self.endedholster = false
end

function SWEP:Deploy()
	--if not IsFirstTimePredicted() then return end
	local time = CurTime()

	if self.MagIndex and IsValid(self:GetWM()) then
		self:GetWM():ManipulateBoneScale(self.MagIndex, vector_origin)
	end

	if self.WorldModelFake then self:PlayAnim("idle", 1, not self.NoIdleLoop) end

	--[[self.holster = nil
	self:SetHolster(0)]]

	self:StartDeploy(time)

	return true
end

function SWEP:Deploy_End()
	self.deploy = nil
	self:SetDeploy(0)
end