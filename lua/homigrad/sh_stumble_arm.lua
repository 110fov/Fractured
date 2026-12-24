-- Fractured: a weapon in the hands of someone who stumbles (autorun/server/hg_stumble.lua).
--
-- They keep hold of it, as in the view model, and everything the body does goes
-- through the weapon: it swings with the steps, tips with the chest and never sits
-- still. The same sums run on the server and on every client, so blows and bullets
-- go where the weapon is seen to point.
--
-- hg.StumbleArm.On(ply)              holding a weapon up through a stumble right now
-- hg.StumbleArm.Turn(ply, ang, mul)  where a weapon that should point along ang points
-- hg.StumbleArm.Shift(ply, ang)      how far the hands are off their place
-- hg.StumbleArm.OneHand(wep)         is it held in one hand then
if SERVER then AddCSLuaFile() end

hg = hg or {}
hg.StumbleArm = hg.StumbleArm or {}
local SA = hg.StumbleArm

local IsValid, CurTime = IsValid, CurTime
local sin, exp, clamp, abs = math.sin, math.exp, math.Clamp, math.abs
local KEY = "hg_StumbleHold" -- 0 = no, otherwise how badly it goes, 0..1
local MAX_TURN = 75 -- how far from the front of the chest the arms still reach

function SA.On(ply)
	return IsValid(ply) and ply:IsPlayer() and IsValid(ply.FakeRagdoll) and ply:GetNWFloat(KEY, 0) > 0
end

-- pistols and whatever is small enough to be carried that way; the rest needs both hands
function SA.OneHand(wep)
	if not wep.IsPistolHoldType then return not wep.TwoHanded end
	if wep:IsPistolHoldType() then return true end
	return wep.CanEpicRun == true and not string.find(wep:GetClass(), "rpg", 1, true)
end

-- glides: nothing jumps when a stumble starts or ends
local function Strength(ply)
	local want = SA.On(ply) and ply:GetNWFloat(KEY, 0) or 0
	local now, s = CurTime(), ply.hgStumbleArm
	if not s then
		if want <= 0 then return 0 end
		s = {v = 0, at = now}
		ply.hgStumbleArm = s
	end
	local dt = now - s.at
	if dt > 0.5 or dt < -0.5 then
		s.v = want
		s.at = now
	elseif dt > 0 then
		s.v = s.v + (want - s.v) * (1 - exp(-dt * 7))
		s.at = now
	end
	if want <= 0 and s.v < 0.01 then
		ply.hgStumbleArm = nil
		return 0
	end
	return s.v
end
SA.Strength = Strength

-- which way the chest faces and stands
local function Chest(ply)
	local rag = ply.FakeRagdoll
	if not IsValid(rag) then return end
	local bone = rag:LookupBone("ValveBiped.Bip01_Spine2")
	local mat = bone and rag:GetBoneMatrix(bone)
	if not mat then return end
	local a = mat:GetAngles()
	return -a:Right(), a:Forward()
end

function SA.Turn(ply, ang, mul)
	local k = Strength(ply)
	if k <= 0 then return ang end
	mul = (mul or 1) * k
	local out = Angle(ang.p, ang.y, ang.r)
	local front, up = Chest(ply)
	local tipF, tipS = 0, 0
	if front then
		if SA.On(ply) and front.x * front.x + front.y * front.y > 0.05 then
			local yaw = front:Angle().y
			local d = math.AngleDifference(out.y, yaw)
			if abs(d) > MAX_TURN then out.y = yaw + (d > 0 and MAX_TURN or -MAX_TURN) end
		end
		tipF, tipS = clamp(up:Dot(out:Forward()), -0.6, 0.6), clamp(up:Dot(out:Right()), -0.6, 0.6)
	end
	-- waves that never line up: no loop to see, and nothing to learn by heart
	local t, s = CurTime(), ply:EntIndex() * 1.73
	local p = 5.2 * sin(t * 2.6 + s) + 3.4 * sin(t * 5.3 + s * 2.1) + 1.4 * sin(t * 9.1 + s * 0.7)
	local y = 6.4 * sin(t * 2.1 + s * 1.6) + 3.8 * sin(t * 4.4 + s) + 1.6 * sin(t * 8.3 + s * 2.6)
	local r = 7 * sin(t * 2.9 + s * 0.4) + 4 * sin(t * 6.1 + s * 1.9)
	local fwd = out:Forward()
	out:RotateAroundAxis(out:Up(), (y - tipS * 14) * mul)
	out:RotateAroundAxis(out:Right(), -(p + tipF * 16) * mul)
	out:RotateAroundAxis(fwd, (r + tipS * 24) * mul)
	return out
end

local still = Vector(0, 0, 0)
function SA.Shift(ply, ang)
	local k = Strength(ply)
	if k <= 0 then return still end
	local t, s = CurTime(), ply:EntIndex() * 2.31
	return ang:Forward() * ((1.1 * sin(t * 3.1 + s) - 0.8) * k)
		+ ang:Right() * ((1.6 * sin(t * 2.4 + s * 1.3) + 0.7 * sin(t * 5.7 + s)) * k)
		+ ang:Up() * ((1.5 * sin(t * 3.7 + s * 0.6) + 0.7 * sin(t * 6.6 + s * 1.8) - 0.9) * k)
end

if not SERVER then return end

-- sent only when it really changes
function SA.Set(ply, k)
	if not IsValid(ply) then return end
	local old, now = ply:GetNWFloat(KEY, 0), CurTime()
	if k <= 0 then
		if old ~= 0 then ply:SetNWFloat(KEY, 0) end
		return
	end
	k = clamp(k, 0.05, 1)
	if old > 0 and (abs(k - old) < 0.1 or now < (ply.hgStumbleArmSent or 0)) then return end
	ply.hgStumbleArmSent = now + 0.2
	ply:SetNWFloat(KEY, k)
end

-- the weapon they are holding if it is one to hold up: a gun or something to hit with
function SA.Weapon(ply)
	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) or wep:GetClass() == "weapon_hands_sh" or wep.RagdollFunc then return end
	if not (ishgweapon(wep) or wep.ismelee2) then return end
	local org = ply.organism
	if not org or org.rarmamputated or (org.rarm or 0) >= 1 or ply.suiciding then return end
	return wep
end

-- where the wrists go for it: which way it points, right wrist, left wrist (nil = free)
function SA.Hold(ply, wep, head)
	local gun = ishgweapon(wep)
	local one = SA.OneHand(wep)
	local ang = ply:EyeAngles()
	ang.p, ang.r = clamp(ang.p, -50, 50), 0
	ang = SA.Turn(ply, ang, gun and (one and 1 or 0.7) or 1.5)
	local F, R, U = ang:Forward(), ang:Right(), ang:Up()
	local at = head + SA.Shift(ply, ang)
	if gun then
		if one then return ang, at + F * 19 + R * 3 - U * 4 end
		return ang, at + F * 11 + R * 4 - U * 6.5, at + F * 21 + R * 0.5 - U * 6
	end
	local out = wep.GetInAttack and wep:GetInAttack() and 9 or 0
	if one then return ang, at + F * (13 + out) + R * 5.5 - U * 7 end
	return ang, at + F * (12 + out) + R * 4.5 - U * 7, at + F * (13 + out) - R * 1 - U * 12
end

local function Clear(ply) SA.Set(ply, 0) end
hook.Add("PlayerSpawn", "hg_stumble_arm", Clear)
hook.Add("PlayerDeath", "hg_stumble_arm", Clear)