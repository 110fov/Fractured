AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Animated Model"
ENT.Category = "ZCity Other"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.AutomaticFrameAdvance = true -- Must be set on client

-- figures dressed as somebody (sh_weirdevents.lua)
function ENT:GetPlayerColor() return self:GetNWVector("FracPlyCol", Vector(0.4, 0.4, 0.4)) end

function ENT:SetupDataTables()

	self:NetworkVar( "Bool", 0, "WhiteListToSee" )

	if SERVER then
		self:SetWhiteListToSee(false)
	end

end

function ENT:Think()
	self:NextThink( CurTime() )

	-- The one-person whitelist: everyone who is not the whitelisted player
	-- (including someone who joined after the figure spawned) never receives
	-- this entity, so nobody else can see it.
	if SERVER and self:GetWhiteListToSee() then
		local allowed = self:GetNetVar("CanSeeUserID", {})

		-- GMod has no Entity:GetPreventTransmit, so track the state we pushed
		-- ourselves and only call SetPreventTransmit when it changes.
		self.zcPreventState = self.zcPreventState or {}

		for _, other in player.Iterator() do
			local id = other:UserID()
			local shouldBlock = not allowed[id]

			if self.zcPreventState[id] ~= shouldBlock then
				self.zcPreventState[id] = shouldBlock
				self:SetPreventTransmit(other, shouldBlock)
			end
		end
	elseif SERVER and self.zcPreventState then
		-- the whitelist turned off: restore transmit for anyone we blocked
		for _, other in player.Iterator() do
			local id = other:UserID()

			if self.zcPreventState[id] then
				self.zcPreventState[id] = false
				self:SetPreventTransmit(other, false)
			end
		end
	end

	return true
end



function ENT:Draw( flags )
	local lply = LocalPlayer()

	if self:GetWhiteListToSee() and IsValid(lply) and lply:Alive() and not self:GetNetVar("CanSeeUserID", {})[lply:UserID()] then return end

	self:SetRenderBounds( self:GetModelBounds() )

	self:DrawModel( flags )

end

-- Translucent figures (the hallucination renders with RENDERMODE_TRANSALPHA)
-- come through DrawTranslucent instead of Draw: route them through the same
-- whitelist check or the engine just draws them for everyone.
function ENT:DrawTranslucent( flags )
	self:Draw( flags )
end