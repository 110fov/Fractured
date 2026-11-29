if not CLIENT then return end

-- Keep shadows off only while they would be wrong/misleading (cloaked or
-- invisible players and the extra first-person hands during fake-ragdoll
-- view). The old version only ever called DrawShadow(false) for melee/fists,
-- so after equipping fists once the viewmodel shadow stayed disabled forever
-- and never followed punches/swings again. Track what this script hid and
-- restore it when the condition ends.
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

	-- Cloaked player: no player-body shadow.
	local invisible = lp.cloak or lp:GetMaterial() == "NULL"
	SetShadow(lp, invisible, "HG_InvisibleShadowHidden")

	local fake = IsValid(lp.FakeRagdoll)

	-- Viewmodel shadow:
	--  * hidden while the body is invisible or the viewmodel material is NULL
	--  * hidden in fake-ragdoll view because the world-model arms are drawn
	--  * otherwise visible, including fists and melee, so the shadow follows
	--    the actual punch/swing instead of staying permanently disabled.
	local vm = lp:GetViewModel()
	if IsValid(vm) then
		local vmInvisible = vm:GetMaterial() == "NULL"
		SetShadow(vm, invisible or vmInvisible or fake, "HG_ViewmodelShadowHidden")
	end

	-- The fake ragdoll is the visible body while down, but it must not cast a
	-- shadow while the player is cloaked. Restore it when the cloak ends.
	if fake then
		SetShadow(lp.FakeRagdoll, invisible, "HG_InvisibleShadowHidden")
	end
end)
