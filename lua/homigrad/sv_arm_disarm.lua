-- Fractured: heavy hits to the arms can knock the held item out of the hand
-- (gun, melee weapon, bandage / medkit - anything but bare hands).
--
-- The chance depends on:
--   * how hard the arm was hit (damage over hg_disarm_mindamage),
--   * where: the hand itself > forearm > upper arm (distance from the hit to
--     the hand bone),
--   * which arm: the right hand holds everything; the left only matters for
--     two-handed weapons (rifles, shotguns, two-handed melee),
--   * a broken arm makes it much more likely.
-- Shotgun pellets in one tick are added up and rolled once.
--
-- cvars: hg_disarm (0/1), hg_disarm_mindamage (12), hg_disarm_mul (1)
-- test:  disarm_test [right|left] [damage] [hand|forearm|upper]

local cvEnable = CreateConVar("hg_disarm", "1", FCVAR_ARCHIVE, "Heavy arm hits can disarm", 0, 1)
local cvMin = CreateConVar("hg_disarm_mindamage", "12", FCVAR_ARCHIVE, "Arm damage below this never disarms", 0, 200)
local cvMul = CreateConVar("hg_disarm_mul", "1", FCVAR_ARCHIVE, "Disarm chance multiplier", 0, 5)

local DMG_TYPES = DMG_BULLET + DMG_BUCKSHOT + DMG_CLUB + DMG_SLASH + DMG_CRUSH
local MAX_CHANCE = 0.85
local SPAN = 55 -- damage above the minimum for full chance

local LOC_MUL = { hand = 1, forearm = 0.6, upper = 0.3 }
local TWO_HANDED = { ar2 = true, shotgun = true, rpg = true, smg = true, crossbow = true, physgun = true, melee2 = true, passive = true }

local DROP_LINES = {
	"My hand gave out. I dropped it.",
	"It flew right out of my hand.",
	"I can't hold on to it...",
	"My fingers just let go.",
}

local function HeldItem(ply)
	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) or wep.NoDrop then return end
	local class = wep:GetClass()
	if class == "weapon_hands_sh" or class == "weapon_physgun" or class == "gmod_tool" then return end
	return wep
end

local function IsTwoHanded(wep)
	if wep.IsPistolHoldType and wep:IsPistolHoldType() then return false end
	local ht = wep.GetHoldType and wep:GetHoldType() or ""
	return TWO_HANDED[ht] == true
end

-- where on the arm: compare the hit with the hand / elbow bone positions
local function HitLocation(ent, side, pos)
	if not (IsValid(ent) and pos) then return "forearm" end
	local s = side == "right" and "R" or "L"
	local hand = ent:LookupBone("ValveBiped.Bip01_" .. s .. "_Hand")
	local fore = ent:LookupBone("ValveBiped.Bip01_" .. s .. "_Forearm")
	local hp = hand and ent:GetBonePosition(hand)
	local fp = fore and ent:GetBonePosition(fore)
	if hp and pos:DistToSqr(hp) < 7 * 7 then return "hand" end
	if hp and fp then
		-- closer to the wrist half than the elbow: forearm, else upper arm
		local dh, df = pos:DistToSqr(hp), pos:DistToSqr(fp)
		if dh < df * 1.6 then return "forearm" end
		if df < 9 * 9 then return "forearm" end
	end
	return "upper"
end

-- chance for one (combined) hit
local function Chance(ply, wep, side, dmg, loc)
	local over = dmg - cvMin:GetFloat()
	if over <= 0 then return 0 end
	local c = math.Clamp(over / SPAN, 0, 1) * MAX_CHANCE
	c = c * (LOC_MUL[loc] or 0.5)
	if side == "left" then
		c = c * (IsTwoHanded(wep) and 0.5 or 0.1)
	end
	local org = ply.organism
	if org and org[side == "right" and "rarm" or "larm"] == 1 then c = c + 0.25 end
	return math.Clamp(c * cvMul:GetFloat(), 0, 0.95)
end

local function Disarm(ply, wep)
	if not hg.drop then return false end
	hg.drop(ply, wep, nil, 60)
	if ply.Notify and (ply.hgDisarmMsg or 0) < CurTime() then
		ply.hgDisarmMsg = CurTime() + 6
		ply:Notify(DROP_LINES[math.random(#DROP_LINES)], 2, "disarmed", 1)
	end
	return true
end

local function Resolve(ply)
	local acc = ply.hgDisarmAcc
	ply.hgDisarmAcc = nil
	if not (acc and IsValid(ply) and ply:Alive()) then return end
	local org = ply.organism
	if org and org.otrub then return end -- unconscious: it already falls out
	local wep = HeldItem(ply)
	if not wep then return end

	for side, a in pairs(acc) do
		local c = Chance(ply, wep, side, a.dmg, a.loc)
		if c > 0 and math.random() < c then
			Disarm(ply, wep)
			return
		end
	end
end

local LOC_RANK = { upper = 1, forearm = 2, hand = 3 }

hook.Add("HomigradDamage", "FracArmDisarm", function(victim, dmgInfo, hitgroup, ent, harm)
	if not cvEnable:GetBool() then return end
	if hitgroup ~= HITGROUP_RIGHTARM and hitgroup ~= HITGROUP_LEFTARM then return end
	if not dmgInfo:IsDamageType(DMG_TYPES) then return end

	local ply = victim
	if IsValid(victim) and not victim:IsPlayer() then
		ply = hg.RagdollOwner and hg.RagdollOwner(victim) or victim:GetNWEntity("ply")
	end
	if not (IsValid(ply) and ply:IsPlayer() and ply:Alive()) then return end

	local dmg = (tonumber(harm) or 0) * 100
	if dmg <= 0 then dmg = dmgInfo:GetDamage() end
	local side = hitgroup == HITGROUP_RIGHTARM and "right" or "left"
	local loc = HitLocation(IsValid(ent) and ent or victim, side, dmgInfo:GetDamagePosition())

	local first = ply.hgDisarmAcc == nil
	ply.hgDisarmAcc = ply.hgDisarmAcc or {}
	local a = ply.hgDisarmAcc[side]
	if a then
		a.dmg = a.dmg + dmg
		if LOC_RANK[loc] > LOC_RANK[a.loc] then a.loc = loc end
	else
		ply.hgDisarmAcc[side] = { dmg = dmg, loc = loc }
	end
	if first then
		timer.Simple(0, function() if IsValid(ply) then Resolve(ply) end end)
	end
end)

concommand.Add("disarm_test", function(ply, _, args)
	if not IsValid(ply) then return end
	if not ply:IsAdmin() and not game.SinglePlayer() then return end
	local side = args[1] == "left" and "left" or "right"
	local dmg = tonumber(args[2]) or 40
	local loc = LOC_MUL[args[3] or ""] and args[3] or "hand"
	local wep = HeldItem(ply)
	if not wep then ply:ChatPrint("disarm_test: hold something first") return end
	local c = Chance(ply, wep, side, dmg, loc)
	local hit = math.random() < c
	ply:ChatPrint(string.format("disarm_test: %s %s, %d dmg, %s -> %.0f%% chance: %s",
		side, loc, dmg, wep:GetClass(), c * 100, hit and "DROPPED" or "kept"))
	if hit then Disarm(ply, wep) end
end)
