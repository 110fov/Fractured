-- Death eye clouding, client side.
--
-- After 60 s the eyes begin to cloud; the grey overlay fades in over 30 s and
-- is fully grey at 90 s. The overlay uses the same eyeball models and head
-- attachment as the zoom-eye effect, so it sits on the actual eye sockets.

if not CLIENT then return end

local EYE_R = "models/gore/head_eye01.mdl"
local EYE_L = "models/gore/head_eye02.mdl"
local OFFSET_R = Vector(-4, 0.25, -2)
local OFFSET_L = Vector(-4, 0, -2)
local EYE_ANG = Angle(10, 0, 0)

local FADE_START = 60
local FADE_END = 90

local CLOUD_GREY = 145

local eyeModels = {}

CreateMaterial("hg_eye_cloud", "UnlitGeneric", {
	["$basetexture"] = "vgui/white",
	["$vertexcolor"] = 1,
	["$vertexalpha"] = 1,
	["$nolod"] = 1,
})

local function GetEyeModel(path)
	local model = eyeModels[path]
	if IsValid(model) then return model end

	model = ClientsideModel(path, RENDERGROUP_TRANSLUCENT)
	if IsValid(model) then
		model:SetNoDraw(true)
		model:SetMaterial("hg_eye_cloud")
		model:SetRenderMode(RENDERMODE_TRANSALPHA)
		eyeModels[path] = model
	end

	return IsValid(model) and model or nil
end

local function DrawEye(att, path, offset, alpha)
	local model = GetEyeModel(path)
	if not IsValid(model) then return end

	local pos, ang = LocalToWorld(offset, EYE_ANG, att.Pos, att.Ang)
	model:SetPos(pos)
	model:SetAngles(ang)
	model:SetModelScale(1, 0)
	model:SetupBones()
	model:SetColor(Color(CLOUD_GREY, CLOUD_GREY, CLOUD_GREY, math.floor(alpha * 255)))

	render.SetColorModulation(CLOUD_GREY / 255, CLOUD_GREY / 255, CLOUD_GREY / 255)
	render.SetBlend(alpha)
	model:DrawModel()
	render.SetBlend(1)
	render.SetColorModulation(1, 1, 1)
end

local function IsDeadCorpse(rag)
	local owner = rag.GetNWEntity and rag:GetNWEntity("ply") or nil
	if not IsValid(owner) then owner = rag.ply end

	if IsValid(owner) and owner:IsPlayer() and owner:Alive() then
		return false
	end

	return true
end

-- fractured: off by default. It drew the zoom eyeball models at the zoom's
-- popped-out offset on every corpse ("zoom eyeballs on dead players"); the
-- eyes are meant to come out only for players using hg_zoom.
local cvClouding = CreateClientConVar("hg_eye_clouding", "0", true, false, "Grey clouded eyeballs on corpses after a minute (draws eyeball models): 0 off, 1 on", 0, 1)

hook.Add("PostDrawTranslucentRenderables", "hg_eye_clouding_draw", function(bDepth, bSkybox)
	if bDepth or bSkybox or not cvClouding:GetBool() then return end

	local now = CurTime()

	for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
		if not IsValid(rag) then continue end
		if rag.noHead or rag:GetNWBool("HG_NoHead", false) then continue end
		if not IsDeadCorpse(rag) then continue end

		local deathAt = rag:GetNWFloat("HG_DeathAt", 0)
		if deathAt <= 0 then continue end

		local elapsed = now - deathAt
		if elapsed < FADE_START then continue end

		local alpha = math.Clamp((elapsed - FADE_START) / (FADE_END - FADE_START), 0, 1)
		if alpha <= 0 then continue end

		local attID = rag:LookupAttachment("eyes")
		if not attID or attID <= 0 then continue end

		local att = rag:GetAttachment(attID)
		if not att then continue end

		DrawEye(att, EYE_R, OFFSET_R, alpha)
		DrawEye(att, EYE_L, OFFSET_L, alpha)
	end
end)
