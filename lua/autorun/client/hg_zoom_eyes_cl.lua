-- Eye-zoom eyeballs, using the Live Eye Gore models and their exact head
-- attachment offsets. This replaces the old additive sprites with actual
-- eyeball geometry that pops out of the "eyes" attachment.

local EYE_R = "models/gore/head_eye01.mdl"
local EYE_L = "models/gore/head_eye02.mdl"
local OFFSET_R = Vector(-4, 0.25, -2)
local OFFSET_L = Vector(-4, 0, -2)
local EYE_ANG = Angle(10, 0, 0)
local FULL_SCALE = 1.2
local PULL_BACK = 1.35
local UP_OFFSET = 0.4
local GROW_TIME = 0.22
local RETRACT_TIME = 0.28
local RETRACT_DISTANCE = 4.0

local hg_thirdperson = ConVarExists("hg_thirdperson") and GetConVar("hg_thirdperson") or nil
local hg_gopro = ConVarExists("hg_gopro") and GetConVar("hg_gopro") or nil
local eyeModels = {}
local eyeStates = setmetatable({}, { __mode = "k" })

-- Z-City always draws the first-person body, so ShouldDrawLocalPlayer() is
-- always true here. Match the same condition used to hide the local head:
-- first person (or GoPro) hides it, third person keeps it visible.
local function IsLocalFirstPerson(ply)
	if not IsValid(ply) then return false end
	if hg.LensOn and hg.LensOn() then return false end
	if hg_thirdperson and hg_thirdperson:GetBool() then return false end
	return GetViewEntity() == ply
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

-- Where the eyes are on the head as it is drawn. An attachment only knows the plain
-- animation, not the turned and leaning body, so its place on the head bone is
-- measured once per model and carried along with that bone.
-- (Hats and the like put the bones back once the body is drawn, so the head is written down
-- while it is still posed.)
local onHead = {}
local posed = setmetatable({}, { __mode = "k" })
hook.Add("CoolPostDrawAppearance", "hg_zoom_eyes_head", function(ent, ply)
	if not IsValid(ply) or not eyeStates[ply] and not ply:GetNWBool("HG_Zooming", false) then return end
	local b = ent:LookupBone("ValveBiped.Bip01_Head1")
	local m = b and ent:GetBoneMatrix(b)
	if not m then return end
	local p = posed[ent]
	if not p then p = {} posed[ent] = p end
	p.at, p.pos, p.ang = FrameNumber(), m:GetTranslation(), m:GetAngles()
end)
local function HeadNow(ent, b)
	local p = posed[ent]
	if p and FrameNumber() - p.at <= 1 then return p.pos, p.ang end
	local m = ent:GetBoneMatrix(b)
	if m then return m:GetTranslation(), m:GetAngles() end
end
local function EyePlace(ent)
	local b = ent:LookupBone("ValveBiped.Bip01_Head1")
	local att = ent:LookupAttachment("eyes")
	if not b or not att or att <= 0 then return end
	local name = ent:GetModel()
	local rel = onHead[name]
	if not rel then
		ent:SetupBones()
		local m, a = ent:GetBoneMatrix(b), ent:GetAttachment(att)
		if not m or not a then return end
		rel = {WorldToLocal(a.Pos, a.Ang, m:GetTranslation(), m:GetAngles())}
		if rel[1]:LengthSqr() > 400 then return a end
		onHead[name] = rel
	end
	local hpos, hang = HeadNow(ent, b)
	if not hpos then return end
	local pos, ang = LocalToWorld(rel[1], rel[2], hpos, hang)
	return {Pos = pos, Ang = ang}
end

local function DrawEye(att, path, offset, scale, ent, retract)
	local model = GetEyeModel(path)
	if not IsValid(model) then return end

	local pos, ang = LocalToWorld(offset, EYE_ANG, att.Pos, att.Ang)

	-- Pull the eyeball toward the head bone origin (into the socket). The
	-- attachment's own axes are not guaranteed to line up with the face, so
	-- use the actual head bone position instead of assuming a forward axis.
	local headBone = ent and ent.LookupBone and ent:LookupBone("ValveBiped.Bip01_Head1")
	local headPos = headBone and HeadNow(ent, headBone)
	if headPos then
		local inward = headPos - att.Pos
		if inward:LengthSqr() > 0.001 then
			pos = pos + inward:GetNormalized() * (PULL_BACK + RETRACT_DISTANCE * (retract or 0))
		end
	end

	pos = pos + att.Ang:Up() * UP_OFFSET

	model:SetPos(pos)
	model:SetAngles(ang)
	model:SetModelScale(math.max(scale, 0.01), 0)
	model:SetupBones()
	model:DrawModel()
end

hook.Add("PostDrawOpaqueRenderables", "hg_zoom_eyes_draw", function(bDepth, bSkybox)
	if bDepth or bSkybox then return end

	local lply = LocalPlayer()
	local now = CurTime()

	for _, ply in ipairs(player.GetAll()) do
		if not IsValid(ply) or not ply:Alive() then continue end
		if ply == lply and IsLocalFirstPerson(lply) then continue end

		local zooms = ply:GetNWBool("HG_Zooming", false)
		-- (you are high on TZP: everybody else has them out. homigrad/cl_tzp_faces.lua)
		local zooming = zooms or hg.TZP and hg.TZP.Goofy and hg.TZP.Goofy(ply) > 0.1 or false		local st = eyeStates[ply]

		if zooming then
			if not st or not st.zooming then
				local startAt = zooms and ply:GetNWFloat("HG_ZoomingAt", now) or now
				if not startAt or startAt <= 0 then startAt = now end
				st = { zooming = true, start = startAt }
				eyeStates[ply] = st
			end
		else
			if st and st.zooming then
				st.retractFrom = math.Clamp((now - st.start) / GROW_TIME, 0, 1)
				st.zooming = false
				st.retractStart = now
			end
			if not st or not st.retractStart then continue end
			if now - st.retractStart >= RETRACT_TIME then
				eyeStates[ply] = nil
				continue
			end
		end

		-- Faked players are rendered through their ragdoll.
		local ent = (hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply)) or ply
		if not IsValid(ent) then ent = ply end
		local att = EyePlace(ent)
		if not att then continue end

		local grow, retract
		if st.zooming then
			grow = math.Clamp((now - st.start) / GROW_TIME, 0, 1)
			retract = 0
		else
			local t = math.Clamp((now - st.retractStart) / RETRACT_TIME, 0, 1)
			grow = (st.retractFrom or 1) * (1 - t)
			retract = t
			if grow <= 0 then
				eyeStates[ply] = nil
				continue
			end
		end

		local scale = grow * FULL_SCALE

		DrawEye(att, EYE_R, OFFSET_R, scale, ent, retract)
		DrawEye(att, EYE_L, OFFSET_L, scale, ent, retract)
	end
end)
