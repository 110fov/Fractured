-- Draw hg_zoom eyes for every zooming player in the world. This is a
-- world-space draw, so mirrors, cameras and third-person views all see them;
-- only the owner's normal first-person view hides its own pair.

-- effects/glow is not shipped with GMod/HL2, so the old eye sprite drew the
-- error material (an opaque black square). These two stock sprites are always
-- available and both are soft/additive, so the eyes read as glowing orbs.
local matEye = Material("sprites/glow04_noz")
local matCore = Material("particle/particle_glow_05_additive")

local function IsThirdPerson(ply)
	if ply:ShouldDrawLocalPlayer() then return true end
	local view = ply:GetViewEntity()
	return IsValid(view) and view ~= ply
end

hook.Add("PostDrawTranslucentRenderables", "hg_zoom_eyes_draw", function(bDepth, bSkybox)
	if bSkybox or bDepth then return end
	local lply = LocalPlayer()

	for _, ply in ipairs(player.GetAll()) do
		if not IsValid(ply) or not ply:Alive() or not ply:GetNWBool("HG_Zooming", false) then continue end
		if ply == lply and not IsThirdPerson(lply) then continue end

		-- A faked player's visible head belongs to the fake ragdoll, not the
		-- hidden player entity. Drawing on ply put the "eyes" beside the body
		-- (the two lights on the right of the head).
		local ent = (hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply)) or ply
		if not IsValid(ent) then ent = ply end
		if ent.SetupBones then ent:SetupBones() end

		local head = ent:LookupBone("ValveBiped.Bip01_Head1")
		local m = head and ent:GetBoneMatrix(head)
		if not m then continue end

		local pos, ang = m:GetTranslation(), m:GetAngles()
		local right, forward, up = ang:Right(), ang:Forward(), ang:Up()
		local at = ply:GetNWFloat("HG_ZoomingAt", 0)
		local grow = math.Clamp((CurTime() - at) / 0.22, 0, 1)
		local emerge = 3.0 - (1 - grow) * 4.0
		local size = 9.0 * grow

		for side = -1, 1, 2 do
			local eyePos = pos + right * (2.7 * side) + forward * emerge + up * 1.2

			render.SetMaterial(matEye)
			render.DrawSprite(eyePos, size, size, Color(255, 245, 225, 255))

			render.SetMaterial(matCore)
			render.DrawSprite(eyePos + forward * 0.4, size * 0.72, size * 0.72, color_white)
		end
	end
end)
