-- CPR: hold somebody by the chest and hold the middle mouse button. The left button is only for
-- throwing now. Once it has begun the right button may be let go, the middle one keeps the hold.
-- (called from the hands: weapons/weapon_hands_sh.lua, weapons/weapon_hg_coolhands)
hg = hg or {}
local CHEST = "ValveBiped.Bip01_Spine2"

hook.Add("PlayerButtonDown", "hg_cpr", function(ply, button) if button == MOUSE_MIDDLE then ply.hgCPRKey = true end end)
hook.Add("PlayerButtonUp", "hg_cpr", function(ply, button) if button == MOUSE_MIDDLE then ply.hgCPRKey = nil end end)

local function Chest(wep)
	local ent = wep.CarryEnt
	if not IsValid(ent) or not ent:IsRagdoll() or not wep.CarryBone then return false end
	local bone = ent:TranslatePhysBoneToBone(wep.CarryBone)
	return bone and bone >= 0 and ent:GetBoneName(bone) == CHEST
end

-- the middle button alone keeps hold of them, as long as it is CPR
function hg.CPRHold(wep, ply)
	return ply.hgCPRKey and wep.hgCPRTill and wep.hgCPRTill > CurTime() and Chest(wep) or false
end

if CLIENT then return end

local floor = { mask = MASK_SOLID }
-- every tick while somebody is carried: phys is what is held, at where the hand is on it
function hg.CPR(wep, ply, phys, at)
	if not ply.hgCPRKey or not Chest(wep) or wep.GetIsChoking and wep:GetIsChoking() then
		wep.hgCPRTold = nil
		return
	end
	local body = wep.CarryEnt
	local org = body.organism
	if not org then return end

	floor.start, floor.endpos, floor.filter = at, at - vector_up * 24, { body, wep, ply }
	local down = util.TraceLine(floor).Hit
	local told = body.noHead and "I dont think CPR would help here..." or down and "You are beginning to perform CPR." or "They have to lie on the ground for CPR."
	if wep.hgCPRTold ~= told then
		wep.hgCPRTold = told
		ply:ChatPrint(told)
	end
	if not down then return end
	wep.hgCPRTill = CurTime() + 0.5

	if (wep.CPRThink or 0) >= CurTime() then return end
	wep.CPRThink = CurTime() + 0.5
	if org.alive then
		local mul = hg.occs and hg.occs.DoctorCPRMul(ply) or 1
		org.pulse = math.min(org.pulse + 5 * mul, 70)
		org.CO = math.Approach(org.CO, 0, mul)
		org.COregen = math.Approach(org.COregen, 0, mul)
		if math.random(3) == 1 then org.lungsfunction = true end
		-- a rib may go
		if math.random(50) == 1 and not (hg.occs and hg.occs.Active(ply, "doctor")) then
			local dmg = DamageInfo()
			dmg:SetDamageType(DMG_CRUSH)
			dmg:SetInflictor(wep)
			hg.organism.input_list.chest(org, 1, 5, dmg)
		end
		if org.pulse > 15 then org.heartstop = false end
	end
	phys:ApplyForceCenter(-vector_up * 6000)
end