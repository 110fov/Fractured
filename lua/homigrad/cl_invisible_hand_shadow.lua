if not CLIENT then return end

-- Shadows for the local player.
--
-- Viewmodel: always no shadow. The real arms you see (and their swings) are the
-- player body posed by TPIK; the viewmodel is only an invisible helper, so its
-- shadow showed up as a second pair of arms next to the body's.
--
-- Body: cloaked / invisible players cast no shadow; otherwise they do.
local function SetShadow(ent, hide, key)
	if not IsValid(ent) then return end

	if hide then
		if not ent[key] then
			ent[key] = true
			ent:DrawShadow(false)
		end
	elseif ent[key] then
		ent[key] = nil
		ent:DrawShadow(true)
	end
end

hook.Add("Think", "InvisibleHandShadow", function()
	local lp = LocalPlayer()
	if not IsValid(lp) then return end

	local invisible = lp.cloak or lp:GetMaterial() == "NULL"
	SetShadow(lp, invisible, "HG_InvisibleShadowHidden")

	for i = 0, 2 do
		local vm = lp:GetViewModel(i)
		if IsValid(vm) then
			SetShadow(vm, true, "HG_ViewmodelShadowHidden")
		end
	end

	if IsValid(lp.FakeRagdoll) then
		SetShadow(lp.FakeRagdoll, invisible, "HG_InvisibleShadowHidden")
	end
end)

-- The engine only draws a body's shadow again when the (server) animation changes. Whoever is
-- near has a stand-in with the exact pose (cl_shadow_twin.lua); of the others the plain shadow
-- is refreshed a few times a second, a part of them each frame. It used to be everybody,
-- every frame, however far away.
local player_GetAll = player.GetAll
local FAR = 3000 * 3000
hook.Add("PreRender", "HG_PlayerShadowFollowPose", function()
	local frame, time, at = FrameNumber(), RealTime(), hg.viewAt or EyePos()
	for i, ply in ipairs(player_GetAll()) do
		if (frame + i) % 2 == 0 and not ply.hgShadowByTwin and (ply.hgShadowNext or 0) < time then
			ply.hgShadowNext = time + 0.066
			if not ply:IsDormant() and ply:Alive() and not IsValid(ply.FakeRagdoll) and ply:GetPos():DistToSqr(at) < FAR then
				ply:MarkShadowAsDirty()
			end
		end
	end
end)