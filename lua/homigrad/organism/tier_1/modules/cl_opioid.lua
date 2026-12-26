-- Client-side opioid presentation: heroin aim shake and fentanyl's progressive
-- loss of awareness. Fentanyl effects stage in with the analgesia level:
--   0.05+  tunnel vision and the rest of the screen (cl_overdose_screen.lua)
--   0.35+  muffled audio (DSP is applied in cl_main) and dimmed HUD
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

hg.FentanylAwareness = GetFentanylAwareness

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

-- (the view and the screen: homigrad/cl_overdose_pose.lua and cl_overdose_screen.lua)
hook.Remove("CalcView", "hg_opioid_fov")
hook.Remove("RenderScreenspaceEffects", "hg_fentanyl_screen")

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
