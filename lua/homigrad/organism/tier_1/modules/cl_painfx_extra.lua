--[[ Extra injury visuals (client), on top of cl_painfx.lua
	  * breathing vignette when you're out of stamina
	  * involuntary flinches when the pain gets high
	  * broken bones throb every couple of seconds
	  * adrenaline: sharper, more saturated world
	Uses the same toggles as the other pain fx: hg_painfx / hg_painfx_scale
]]

hg = hg or {}

local hg_painfx = GetConVar("hg_painfx") or CreateClientConVar("hg_painfx", "1", true, false, "Enable the extra pain / injury screen effects", 0, 1)
local hg_painfx_scale = GetConVar("hg_painfx_scale") or CreateClientConVar("hg_painfx_scale", "1", true, false, "Strength of the extra pain effects", 0, 2)

local gradLeft = Material("gui/gradient")
local gradDown = Material("gui/gradient_down")
local gradUp = Material("gui/gradient_up")

local breath = 0
local throbNext = 0
local throb = 0
local flinchNext = 0
local adren = 0

local cmAdren = {
	["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0,
	["$pp_colour_brightness"] = 0, ["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1,
	["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0,
}

local function Edges(alpha, r, g, b, size)
	local w, h = ScrW(), ScrH()
	surface.SetDrawColor(r, g, b, alpha)
	surface.SetMaterial(gradLeft)
	surface.DrawTexturedRect(0, 0, w * size, h)
	surface.DrawTexturedRectUV(w - w * size, 0, w * size, h, 1, 0, 0, 1)
	surface.SetMaterial(gradDown)
	surface.DrawTexturedRect(0, 0, w, h * size)
	surface.SetMaterial(gradUp)
	surface.DrawTexturedRect(0, h - h * size, w, h * size)
end

hook.Add("Think", "zc_painfx2", function()
	if not hg_painfx:GetBool() then return end
	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() then return end

	local org = ply.organism
	if not org or org.otrub then return end
	local now = CurTime()

	-- high pain makes you flinch on your own
	local pain = org.pain or 0
	if pain > 40 and now > flinchNext then
		flinchNext = now + math.Rand(1.5, 5) * math.Clamp(80 / pain, 0.5, 2)
		if ViewPunch and not (org.analgesia and org.analgesia > 1) then
			local k = math.Clamp((pain - 40) / 40, 0.2, 1.2)
			ViewPunch(Angle(math.Rand(-2, 2) * k, math.Rand(-2, 2) * k, math.Rand(-3, 3) * k))
		end
	end

	-- broken bones throb
	local broken = 0
	for _, limb in ipairs({"larm", "rarm", "lleg", "rleg"}) do
		if (org[limb] or 0) >= 0.99 then broken = broken + 1 end
	end
	if broken > 0 and now > throbNext and (org.analgesia or 0) < 1 then
		throbNext = now + math.Rand(2, 3.5) / math.min(broken, 2)
		throb = 0.35 + broken * 0.1
	end
	throb = math.max(throb - FrameTime() * 1.2, 0)
end)

hook.Add("RenderScreenspaceEffects", "zc_painfx2", function()
	if not hg_painfx:GetBool() then return end
	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() then return end

	local org = ply.organism
	if not org or org.otrub then return end

	local scale = hg_painfx_scale:GetFloat()
	local ft = FrameTime()
	local now = CurTime()

	-- adrenaline: the world gets sharper and more vivid
	adren = Lerp(ft * 2, adren, math.Clamp((org.adrenaline or 0) / 1.5, 0, 1))
	if adren > 0.02 then
		cmAdren["$pp_colour_colour"] = 1 + adren * 0.35 * scale
		cmAdren["$pp_colour_contrast"] = 1 + adren * 0.08 * scale
		DrawColorModify(cmAdren)
		DrawSharpen(adren * 1.2 * scale, 0.8)
	end

	-- out of breath
	local stamina = org.stamina and org.stamina[1] or 180
	local maxst = org.stamina and org.stamina.max or 180
	breath = Lerp(ft * 2, breath, math.Clamp(1 - stamina / (maxst * 0.4), 0, 1))

	if breath <= 0.02 and throb <= 0.01 then return end

	cam.Start2D()
		if breath > 0.02 then
			-- Low stamina should be a slow, steady breath vignette, not a
			-- strobe. The old 2-4.5 Hz pulse with a 60-150 alpha swing read
			-- as a flashing screen; this keeps the edges soft and slow.
			local pulse = (math.sin(now * (0.8 + breath * 0.8)) + 1) * 0.5
			Edges((42 + pulse * 28) * breath * scale, 0, 0, 0, 0.16 + pulse * 0.035 * breath)
		end

		if throb > 0.01 then
			Edges(math.ease.OutQuad(math.min(throb, 1)) * 110 * scale, 110, 0, 0, 0.22)
		end
	cam.End2D()
end)
