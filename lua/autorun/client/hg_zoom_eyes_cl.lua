-- Eye-zoom eyeballs, using the Live Eye Gore models and their exact head
-- attachment offsets. This replaces the old additive sprites with actual
-- eyeball geometry that pops out of the "eyes" attachment.

local EYE_R = "models/gore/head_eye01.mdl"
local EYE_L = "models/gore/head_eye02.mdl"
local OFFSET_R = Vector(-4, 0.25, -2)
local OFFSET_L = Vector(-4, 0, -2)
local EYE_ANG = Angle(10, 0, 0)
local FULL_SCALE = 1.35

local eyeModels = {}

local function IsThirdPerson(ply)
	if ply:ShouldDrawLocalPlayer() then return true end
	local view = ply:GetViewEntity()
	return IsValid(view) and view ~= ply
end

local function GetEyeModel(path)
	local model = eyeModels[path]
	if IsValid(model) then return model end

	model = ClientsideModel(path, RENDERGROUP_OPAQUE)
	if IsValid(model) then
		model:SetNoDraw(true)
		eyeModels[path] = model
	end
	return IsValid(model) and model or nil
end

local function DrawEye(att, path, offset, scale)
	local model = GetEyeModel(path)
	if not IsValid(model) then return end

	local pos, ang = LocalToWorld(offset, EYE_ANG, att.Pos, att.Ang)
	model:SetPos(pos)
	model:SetAngles(ang)
	model:SetModelScale(math.max(scale, 0.01), 0)
	model:SetupBones()
	model:DrawModel()
end

hook.Add("PostDrawOpaqueRenderables", "hg_zoom_eyes_draw", function(bDepth, bSkybox)
	if bDepth or bSkybox then return end

	local lply = LocalPlayer()

	for _, ply in ipairs(player.GetAll()) do
		if not IsValid(ply) or not ply:Alive() then continue end
		if not ply:GetNWBool("HG_Zooming", false) then continue end
		if ply == lply and not IsThirdPerson(lply) then continue end

		-- Faked players are rendered through their ragdoll.
		local ent = (hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply)) or ply
		if not IsValid(ent) then ent = ply end
		if ent.SetupBones then ent:SetupBones() end

		local attID = ent:LookupAttachment("eyes")
		if not attID or attID <= 0 then continue end
		local att = ent:GetAttachment(attID)
		if not att then continue end

		local at = ply:GetNWFloat("HG_ZoomingAt", 0)
		local grow = math.Clamp((CurTime() - at) / 0.22, 0, 1)
		local scale = grow * FULL_SCALE

		DrawEye(att, EYE_R, OFFSET_R, scale)
		DrawEye(att, EYE_L, OFFSET_L, scale)
	end
end)
