include("shared.lua")

function ENT:Draw() self:DrawModel() end

-- it is open: what is in it comes out on the way
function ENT:Think()
	local now = CurTime()
	if now < (self.nextDrop or 0) or self:GetVelocity():LengthSqr() < 2500 then return end
	self.nextDrop = now + 0.02
	if hg.Acid and hg.Acid.Drops then hg.Acid.Drops(self:GetPos() + self:GetUp() * 6.5, self:GetUp() * 40 + self:GetVelocity() * 0.55, 1, 25) end
end