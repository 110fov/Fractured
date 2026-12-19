-- ============================================================================
-- Fractured emotion system (client). The server (sv_emotion.lua) runs the
-- meters and thoughts; this only draws:
--   * the screen tint: grey from isolation, blue-grey from sadness, eased in
--     and out slowly so regrouping brings the colour back gradually
--   * paranoia hallucinations: a dark figure appears somewhere in view, and
--     fades away once you look straight at it (it never moves or attacks)
-- ============================================================================
if not CLIENT then return end

local Approach, Clamp = math.Approach, math.Clamp

-- ---------------------------------------------------------------------------
-- screen tint
-- ---------------------------------------------------------------------------
local tgtG, tgtB = 0, 0
local curG, curB = 0, 0

net.Receive("hg_emo_fx", function()
	tgtG = net.ReadUInt(7) / 100
	tgtB = net.ReadUInt(7) / 100
end)

local tab = {
	["$pp_colour_addr"] = 0,
	["$pp_colour_addg"] = 0,
	["$pp_colour_addb"] = 0,
	["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1,
	["$pp_colour_colour"] = 1,
	["$pp_colour_mulr"] = 0,
	["$pp_colour_mulg"] = 0,
	["$pp_colour_mulb"] = 0,
}

hook.Add("RenderScreenspaceEffects", "HG_EmotionTint", function()
	local lp = LocalPlayer()
	local alive = IsValid(lp) and lp:Alive()
	local g, b = alive and tgtG or 0, alive and tgtB or 0
	local ft = FrameTime()
	-- in over ~10 s, out over ~8 s
	curG = Approach(curG, g, ft * (g > curG and 0.08 or 0.1))
	curB = Approach(curB, b, ft * (b > curB and 0.08 or 0.1))
	if not alive then curG, curB = 0, 0 end
	if curG < 0.005 and curB < 0.005 then return end

	tab["$pp_colour_colour"] = Clamp(1 - curG * 0.85 - curB * 0.55, 0.15, 1)
	tab["$pp_colour_brightness"] = -(curG * 0.04 + curB * 0.03)
	tab["$pp_colour_contrast"] = 1 - curG * 0.08
	tab["$pp_colour_addb"] = curB * 0.035
	tab["$pp_colour_addr"] = -curB * 0.01
	DrawColorModify(tab)
end)

-- ---------------------------------------------------------------------------
-- hallucinations
-- ---------------------------------------------------------------------------
local FIGURE_MDL = "models/player/charple.mdl"
local white = Material("models/debug/debugwhite")
local figure -- { ent, born, alpha, seenAt }

local function RemoveFigure()
	if figure and IsValid(figure.ent) then figure.ent:Remove() end
	figure = nil
end

local function FindSpot(lp)
	local eye = lp:EyePos()
	local yaw = lp:EyeAngles().y
	for _ = 1, 10 do
		local side = math.random() < 0.5 and -1 or 1
		local a = Angle(0, yaw + side * math.Rand(18, 40), 0)
		local dist = math.Rand(300, 750)
		local tr = util.TraceLine({ start = eye, endpos = eye + a:Forward() * dist, filter = lp, mask = MASK_SOLID_BRUSHONLY })
		if tr.Fraction < 0.5 then continue end
		local spot = tr.HitPos - a:Forward() * 24
		local ground = util.TraceLine({ start = spot, endpos = spot - Vector(0, 0, 300), mask = MASK_SOLID_BRUSHONLY })
		if not ground.Hit then continue end
		local feet = ground.HitPos
		-- head must be in view
		if util.TraceLine({ start = eye, endpos = feet + Vector(0, 0, 64), filter = lp, mask = MASK_SOLID_BRUSHONLY }).Hit then continue end
		return feet
	end
end

net.Receive("hg_emo_halluc", function()
	local lp = LocalPlayer()
	if not IsValid(lp) or not lp:Alive() then return end
	RemoveFigure()
	local pos = FindSpot(lp)
	if not pos then return end
	local ent = ClientsideModel(FIGURE_MDL, RENDERGROUP_TRANSLUCENT)
	if not IsValid(ent) then return end
	ent:SetNoDraw(true)
	ent:SetPos(pos)
	local face = (lp:GetPos() - pos):Angle()
	ent:SetAngles(Angle(0, face.y, 0))
	local seq = ent:LookupSequence("idle_all_01")
	if seq and seq >= 0 then ent:ResetSequence(seq) end
	figure = { ent = ent, born = CurTime(), alpha = 0 }
end)

hook.Add("Think", "HG_EmotionHalluc", function()
	if not figure then return end
	local lp = LocalPlayer()
	local ent = figure.ent
	if not IsValid(ent) or not IsValid(lp) or not lp:Alive() then RemoveFigure() return end
	local now, ft = CurTime(), FrameTime()

	local head = ent:GetPos() + Vector(0, 0, 60)
	local eye = lp:EyePos()
	local looking = lp:GetAimVector():Dot((head - eye):GetNormalized()) > 0.975
	if looking and not figure.seenAt then figure.seenAt = now end

	if figure.seenAt and now - figure.seenAt > 0.35 then
		figure.alpha = Approach(figure.alpha, 0, ft * 0.9) -- fades once looked at
		if figure.alpha <= 0 then RemoveFigure() end
	elseif now - figure.born > 9 then
		figure.alpha = Approach(figure.alpha, 0, ft * 0.5) -- never looked at: drifts away
		if figure.alpha <= 0 then RemoveFigure() end
	else
		figure.alpha = Approach(figure.alpha, 0.8, ft * 1.2)
	end
end)

hook.Add("PostDrawTranslucentRenderables", "HG_EmotionHalluc", function(depth, skybox)
	if skybox or not figure or not IsValid(figure.ent) or figure.alpha <= 0 then return end
	render.MaterialOverride(white)
	render.SetColorModulation(0.02, 0.02, 0.025)
	render.SetBlend(figure.alpha)
	figure.ent:DrawModel()
	render.SetBlend(1)
	render.SetColorModulation(1, 1, 1)
	render.MaterialOverride(nil)
end)

hook.Add("ShutDown", "HG_EmotionHalluc", RemoveFigure)
