--[[ Severity-based pain shaders layered on top of cl_painfx.lua.
	  * moderate pain: ordered dither starts creeping in (vision graining out)
	  * severe pain: pulsing red/dark outline + desaturation/red pressure grade
	  * agony: all layers pulse with the heartbeat, heavier dither + outline
	Assets come from the 1800pain pack (pp/pp_ordered_dither, pp/vlazed/outline).
	Leaves the existing suppression hook (SIB_Suppresss) untouched.
	Toggles: hg_painfx / hg_painfx_shaders / hg_painfx_scale.
	Preview: hg_painfx_shader_test <pain 0-150|off>
]]

if SERVER then return end

hg = hg or {}

local cvEnabled = GetConVar("hg_painfx") or CreateClientConVar("hg_painfx", "1", true, false, "Enable the extra pain / injury screen effects", 0, 1)
local cvShaders = CreateClientConVar("hg_painfx_shaders", "1", true, false, "Enable the extra severity-based pain shaders", 0, 1)
local cvScale = GetConVar("hg_painfx_scale") or CreateClientConVar("hg_painfx_scale", "1", true, false, "Strength of the extra pain effects", 0, 2)

local matDither = Material("pp/pp_ordered_dither")
local matOutline = Material("pp/vlazed/outline")

local blitMat = CreateMaterial("zc_painfx_shader_blit", "UnlitGeneric", {
	["$basetexture"] = "_rt_FullFrameFB",
	["$translucent"] = "1",
	["$vertexcolor"] = "1",
	["$vertexalpha"] = "1",
	["$ignorez"] = "1",
})

local cm = {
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

local testPain = nil

local function MatUsable(mat)
	if not mat then return false end
	if mat.IsError then
		local ok, err = pcall(mat.IsError, mat)
		if ok and err then return false end
	end
	return true
end

local function BlitOriginal(alpha)
	if alpha <= 0 then return end
	blitMat:SetTexture("$basetexture", render.GetScreenEffectTexture())
	cam.Start2D()
		surface.SetMaterial(blitMat)
		surface.SetDrawColor(255, 255, 255, math.Clamp(alpha, 0, 255))
		surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
	cam.End2D()
end

local function DrawDither(w, mix, agony, beat)
	if mix <= 0.005 or not MatUsable(matDither) then return end

	-- Ordered dither: coarse pixels/palette as severity climbs, faint grey
	-- pulsing at agony. Blended over the captured frame so low severity is
	-- only a grain instead of a hard palette snap.
	matDither:SetFloat("$c0_x", 1)
	matDither:SetFloat("$c0_y", 1 + math.floor(w * 2 + 0.5))
	matDither:SetFloat("$c0_z", math.Clamp(agony * (0.15 + beat * 0.25), 0, 0.5))
	matDither:SetFloat("$c0_w", 0)
	matDither:SetFloat("$c1_x", ScrW())
	matDither:SetFloat("$c1_y", ScrH())
	matDither:SetFloat("$c1_z", math.Clamp(10 - math.floor(w * 5 + agony * 2), 2, 10))

	render.UpdateScreenEffectTexture()
	render.SetMaterial(matDither)
	render.DrawScreenQuad()
	BlitOriginal((1 - math.Clamp(mix, 0, 0.8)) * 255)
end

local function DrawOutline(w, mix, agony, beat)
	if mix <= 0.005 or not MatUsable(matOutline) then return end

	local red = math.Clamp(w * (0.55 + agony * 0.4) + beat * agony * 0.25, 0, 1)
	matOutline:SetFloat("$c0_x", 0.1)
	matOutline:SetFloat("$c0_y", 1 + math.floor(agony + 0.5))
	matOutline:SetFloat("$c0_z", 1.0)
	matOutline:SetFloat("$c0_w", 0.0)
	matOutline:SetFloat("$c1_x", 1.59)
	matOutline:SetFloat("$c2_x", 1 / math.max(ScrW(), 1))
	matOutline:SetFloat("$c2_y", 1 / math.max(ScrH(), 1))
	matOutline:SetFloat("$c2_z", 2.0)
	matOutline:SetFloat("$c2_w", 0)
	matOutline:SetFloat("$c3_x", red)
	matOutline:SetFloat("$c3_y", 0.02)
	matOutline:SetFloat("$c3_z", 0.02)
	matOutline:SetFloat("$c3_w", math.Clamp(0.45 + agony * 0.4 + beat * 0.15, 0, 1))

	render.UpdateScreenEffectTexture()
	render.SetMaterial(matOutline)
	render.DrawScreenQuad()
	BlitOriginal((1 - math.Clamp(mix, 0, 0.7)) * 255)
end

hook.Add("RenderScreenspaceEffects", "zc_painfx_shaders", function()
	if not cvEnabled:GetBool() or not cvShaders:GetBool() then return end

	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() then return end

	local org = ply.organism
	if org and org.otrub then return end

	local pain = testPain or (org and org.pain or 0)
	if pain < 15 then return end

	local scale = cvScale:GetFloat()
	if scale <= 0 then return end

	local time = CurTime()
	local pulse = math.max((org and org.pulse) or 70, 30)
	local beat = math.max(math.sin(time * pulse / 60 * math.pi * 2), 0) ^ 6

	-- Severity bands (Fractured pain is ~0-150, critical around 95).
	local ditherW = math.Clamp((pain - 35) / 60, 0, 1) * scale
	local outlineW = math.Clamp((pain - 55) / 45, 0, 1) * scale
	local gradeW = math.Clamp((pain - 45) / 60, 0, 1) * scale
	local agony = math.Clamp((pain - 90) / 45, 0, 1) * scale

	if gradeW > 0.01 then
		cm["$pp_colour_colour"] = math.Clamp(1 - gradeW * 0.3 - agony * (0.08 + beat * 0.08), 0, 1)
		cm["$pp_colour_contrast"] = 1 + gradeW * 0.1 + agony * 0.06
		cm["$pp_colour_brightness"] = -gradeW * 0.05 - agony * (0.03 + beat * 0.04)
		cm["$pp_colour_addr"] = gradeW * 0.04 + agony * (0.04 + beat * 0.06)
		cm["$pp_colour_mulr"] = gradeW * 0.18 + agony * (0.1 + beat * 0.12)
		DrawColorModify(cm)
	end

	local ditherMix = ditherW * (0.32 + agony * 0.28 + beat * agony * 0.1)
	DrawDither(ditherW, ditherMix, agony, beat)

	local outlineMix = outlineW * (0.28 + agony * 0.22 + beat * agony * 0.1)
	DrawOutline(outlineW, outlineMix, agony, beat)
end)

concommand.Add("hg_painfx_shader_test", function(ply, cmd, args)
	local arg = args and args[1]
	if not arg or string.lower(arg) == "off" or arg == "0" then
		testPain = nil
		print("[hg_painfx_shaders] test off")
		return
	end

	local value = tonumber(arg)
	if not value then
		print("[hg_painfx_shaders] usage: hg_painfx_shader_test <0-150|off>")
		return
	end

	testPain = math.Clamp(value, 0, 150)
	print("[hg_painfx_shaders] previewing pain " .. math.floor(testPain)
		.. " (hg_painfx_shader_test off to stop)")
end)
