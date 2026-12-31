-- Fists while ragdolled, what both sides need to know (server: sv_fakefists.lua, what
-- it looks like: cl_fakefists.lua). The punches themselves are the ordinary ones of
-- weapon_hands_sh.lua: jab, cross, hook and overhand, the right hook that is drawn
-- back, the uppercut, the guard and the push.
hg = hg or {}

-- the bare hands, if that is what they are holding
function hg.FistsOf(ply)
	local wep = ply:GetActiveWeapon()
	if IsValid(wep) and wep.GetFists and wep.FistHitThink then return wep end
end

-- whoever is ragdolled holds nothing at all with empty hands (homigrad_base/sv_fake.lua):
-- the hands are only taken up again to fight with
function hg.FistsFree(ply)
	local wep = ply:GetActiveWeapon()
	if IsValid(wep) then return hg.FistsOf(ply) end
	wep = ply:GetWeapon("weapon_hands_sh")
	return IsValid(wep) and wep.FistHitThink and wep or nil
end

-- ragdolled with the fists up: returns the weapon
function hg.FakeFists(ply)
	if not IsValid(ply) or not IsValid(ply.FakeRagdoll) then return end
	local wep = hg.FistsOf(ply)
	if wep and wep:GetFists() then return wep end
end

-- The buttons as the player holds them. While the fists are up the ragdoll must not
-- grab with them, so the server takes them out of the command. (The game also adds the
-- crouch key later on for everyone in a ragdoll: this is before that.)
function hg.FistKey(ply, key)
	if ply.hgFistKeys and IsValid(ply.FakeRagdoll) then return bit.band(ply.hgFistKeys, key) ~= 0 end
	return ply:KeyDown(key)
end

hook.Add("PlayerButtonDown", "zc_fakepush", function(ply, button)
	if button ~= MOUSE_MIDDLE or not IsValid(ply.FakeRagdoll) or ply.hgSlamBy then return end
	if CLIENT and not IsFirstTimePredicted() then return end
	local wep = hg.FakeFists(ply)
	if wep and wep.FakePush then wep:FakePush(ply) end
end)

hook.Add("StartCommand", "zc_fakepunch", function(ply, cmd)
	if not IsValid(ply.FakeRagdoll) or not hg.FakeFists(ply) then
		ply.hgFistKeys = nil
		return
	end
	local keys = cmd:GetButtons()
	if hg.StumbleArm and hg.StumbleArm.On(ply) then
		-- on their feet, more or less: nothing to kick with
		keys = bit.band(keys, bit.bnot(IN_DUCK))
	elseif bit.band(keys, IN_DUCK) ~= 0 then
		-- with CTRL the mouse is the kicks', like with every melee weapon: the keys stay in
		-- the command for sv_input.lua / sv_control.lua and the fists see none of them
		ply.hgFistKeys = bit.band(keys, bit.bnot(IN_ATTACK + IN_ATTACK2))
		return
	end
	ply.hgFistKeys = keys
	if CLIENT then return end
	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)
end)