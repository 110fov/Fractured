-- Client-side opioid presentation: heroin aim shake and fentanyl's progressive
-- loss of awareness. Fentanyl effects stage in with the analgesia level:
--   0.05+  tunnel vision (narrowing FOV + dark edges)
--   0.35+  muffled audio (DSP is applied in cl_main) and dimmed HUD
--   0.50+  motion blur and a slow view sway
--   0.65+  slower mouse look
local FENT_START = 1.2
local FENT_FULL = 3.2

local function GetFentanylAwareness()
	local ply = LocalPlayer()
	if not IsValid(ply) then return 0 end

	local org = ply.new_organism or ply.organism
	if not org or org.opioidType ~= "fentanyl" then return 0 end
	if not ply:Alive() then return 0 end

	local dose = math.max(org.analgesia or 0, 0)
	local overdose = math.Clamp(org.opioidOverdose or 0, 0, 1)
	local doseT = math.Clamp((dose - FENT_START) / (FENT_FULL - FENT_START), 0, 1)

	return math.Clamp(doseT * 0.8 + overdose * 0.7, 0, 1)
end

hook.Add("Think", "hg_opioid_aimshake", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end

	local org = ply.new_organism or ply.organism
	if not org or org.opioidType ~= "heroin" then return end

	local dose = org.analgesia or 0
	if dose < 1 then return end

	local intensity = math.Clamp((dose - 1) / 3 + (org.opioidOverdose or 0) * 0.5, 0, 1)
	if intensity <= 0 or not ViewPunch2 then return end

	ViewPunch2(AngleRand(-0.1, 0.1) * intensity * 2)
end)

local fentFov
local fentSway = 0

hook.Add("CalcView", "hg_opioid_fov", function(ply, pos, ang, fov)
	if not IsValid(ply) then return end

	local aware = GetFentanylAwareness()
	if aware <= 0.03 then
		fentFov = nil
		fentSway = 0
		return
	end

	-- Tunnel vision: never widen the player's current FOV, only pull it in.
	local target = Lerp(math.Clamp(aware * 1.35, 0, 1), fov, math.min(fov, 62))
	fentFov = fentFov or fov
	fentFov = Lerp(FrameTime() * 0.45, fentFov, target)

	-- Sway starts with the blur stage and gives the double-vision feel.
	local swayTarget = 0
	if aware > 0.5 then
		local s = (aware - 0.5) / 0.5
		swayTarget = math.sin(CurTime() * (1.1 + s)) * s * 1.1
	end
	fentSway = Lerp(FrameTime() * 2, fentSway or 0, swayTarget)

	local outAng = ang
	if math.abs(fentSway) > 0.001 then
		outAng = Angle(ang.p + fentSway * 0.35, ang.y + fentSway, ang.r + fentSway * 0.8)
	end

	return {
		origin = pos,
		angles = outAng,
		fov = math.min(fov, fentFov),
	}
end)

-- Dim the HUD as awareness drops. Alpha is restored after the HUD pass so it
-- cannot leak into later drawing.
hook.Add("PreDrawHUD", "hg_fentanyl_hud", function()
	local aware = GetFentanylAwareness()
	if aware <= 0.35 then return end

	local dim = math.Clamp((aware - 0.35) / 0.65, 0, 1)
	surface.SetAlphaMultiplier(1 - dim * 0.6)
end)

hook.Add("PostDrawHUD", "hg_fentanyl_hud", function()
	surface.SetAlphaMultiplier(1)
end)

local vignette
hook.Add("RenderScreenspaceEffects", "hg_fentanyl_screen", function()
	local aware = GetFentanylAwareness()
	if aware <= 0.03 then return end

	-- Edge darkening / tunnel vision. Drawn before the HUD so the alpha
	-- multiplier used by the HUD dim cannot weaken it.
	if aware > 0.08 then
		vignette = vignette or {
			l = hg.GradMat("vgui/gradient-l"),
			r = hg.GradMat("vgui/gradient-r"),
			u = hg.GradMat("vgui/gradient-u"),
			d = hg.GradMat("vgui/gradient-d"),
		}

		local w, h = ScrW(), ScrH()
		local strength = math.Clamp((aware - 0.08) / 0.92, 0, 1)
		local alpha = 40 + strength * 150
		local ew = math.max(w * (0.12 + strength * 0.22), 1)
		local eh = math.max(h * (0.10 + strength * 0.18), 1)

		surface.SetDrawColor(0, 0, 0, alpha)

		surface.SetMaterial(vignette.l)
		surface.DrawTexturedRect(0, 0, ew, h)
		surface.SetMaterial(vignette.r)
		surface.DrawTexturedRect(w - ew, 0, ew, h)
		surface.SetMaterial(vignette.u)
		surface.DrawTexturedRect(0, 0, w, eh)
		surface.SetMaterial(vignette.d)
		surface.DrawTexturedRect(0, h - eh, w, eh)
	end

	if aware > 0.5 then
		local s = math.Clamp((aware - 0.5) / 0.5, 0, 1)
		DrawMotionBlur(0.05 + s * 0.06, 1, 0.06 + s * 0.04)
	end
end)

hook.Add("CreateMove", "hg_fentanyl_look", function(cmd)
	local aware = GetFentanylAwareness()
	if aware <= 0.65 then return end

	local slow = 1 - math.Clamp((aware - 0.65) / 0.35, 0, 1) * 0.45
	if slow >= 0.999 then return end

	pcall(function()
		cmd:SetMouseX(math.Round(cmd:GetMouseX() * slow))
		cmd:SetMouseY(math.Round(cmd:GetMouseY() * slow))
	end)
end)
