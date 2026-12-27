-- A bare mesh that is lit like any model: what a stump is made of (homigrad/cl_stumps.lua).
AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.Spawnable = false
ENT.RenderGroup = RENDERGROUP_OTHER

if SERVER then
	function ENT:Initialize() self:Remove() end
	return
end

function ENT:Initialize()
	self:SetModel("models/hunter/plates/plate.mdl")
	self:SetNoDraw(true)
	self:DrawShadow(false)
end

function ENT:GetRenderMesh() return self.part end
function ENT:Draw() if self.part then self:DrawModel() end end