AddCSLuaFile()
if CLIENT then
	net.Receive("hgwep shoot", function()
		local self = net.ReadEntity()
		local shoot = net.ReadBool()
		local broadcastAnyways = net.ReadBool()
		
		if not IsValid(self) then return end
		if !broadcastAnyways and self:GetOwner() == LocalPlayer() and !game.SinglePlayer() then return end
		
		if self.Shoot then
			self:Shoot(shoot)
		end
	end)
end

function SWEP:IsClient()
	return CLIENT and self:GetOwner() == LocalPlayer()
end

function SWEP:KeyDown(key)
	-- used as a club: no trigger, no sights, no reload (homigrad/sh_gun_melee.lua)
	if (key == IN_ATTACK or key == IN_ATTACK2 or key == IN_RELOAD) and hg.GunClub and hg.GunClub.Blocks(self) then return false end
	-- a gun in each hand: every one has its own button (homigrad/sh_dual_wield.lua)
	local D = hg.Dual
	local side = D and (key == IN_ATTACK or key == IN_ATTACK2 or key == IN_RELOAD) and D.Side(self)
	if side then return D.Key(self, side, key) end
	return hg.KeyDown(self:GetOwner(),key)
end