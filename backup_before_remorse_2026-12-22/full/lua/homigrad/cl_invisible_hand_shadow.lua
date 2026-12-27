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

-- The engine caches a model's shadow and only re-renders it when the model's
-- own (server) animation changes. Homigrad poses the body client-side while
-- drawing it (TPIK arms, melee swings, weapon holds, leaning), so the cached
-- shadow stayed in the idle pose. Mark visible players' shadows dirty every
-- frame so the shadow is redrawn with the pose actually on screen.
local player_Iterator = player.Iterator
hook.Add("PreRender", "HG_PlayerShadowFollowPose", function()
	for _, ply in player_Iterator() do
		if ply:IsDormant() or not ply:Alive() then continue end
		if IsValid(ply.FakeRagdoll) then continue end -- ragdoll physics already updates its shadow
		ply:MarkShadowAsDirty()
	end
end)
