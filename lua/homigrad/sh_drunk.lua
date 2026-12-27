-- Drunk: the feet go where they like, the whole body swings after them, everything is doubled.
-- hg.MakeDrunk(ply, seconds) on the server; it wears off over the last third of it.
-- (used when the dead come back in Homicide Fractured, autorun/sh_frac_chaos.lua)
-- hg_drunk [seconds]   makes you drunk (admin)

hg = hg or {}

local sin, clamp = math.sin, math.Clamp

-- 0 sober .. 1
function hg.Drunk(ply)
	local till = ply:GetNWFloat("hgDrunkTill", 0)
	local left = till - CurTime()
	if left <= 0 or not ply:Alive() then return 0 end
	return clamp(left / math.max(ply:GetNWFloat("hgDrunkFade", 30), 1), 0, 1) * ply:GetNWFloat("hgDrunkK", 1)
end

-- which way they are being pulled right now: sideways and forwards, -1 .. 1
local function Swing(ply, t)
	local s = ply:EntIndex() * 7.3
	return sin(t * 1.25 + s) * 0.65 + sin(t * 0.53 + s * 2) * 0.5, sin(t * 0.94 + s * 3) * 0.6 + sin(t * 0.41 + s) * 0.4
end

-- the feet: worked out on both sides from the same clock, so nothing jerks
hook.Add("SetupMove", "hg_drunk", function(ply, mv)
	local k = hg.Drunk(ply)
	if k <= 0 or not ply:IsOnGround() or ply:InVehicle() then return end
	local v = mv:GetVelocity():Length2D()
	if v < 25 then return end
	local side, on = Swing(ply, CurTime())
	local most = clamp(v, 60, 200)
	mv:SetSideSpeed(mv:GetSideSpeed() + side * most * 0.75 * k)
	mv:SetForwardSpeed(mv:GetForwardSpeed() * (1 + on * 0.35 * k))
end)

if SERVER then
	function hg.MakeDrunk(ply, secs)
		if not IsValid(ply) then return end
		secs = secs or 100
		ply.hgDrunkKSent = nil
		ply:SetNWFloat("hgDrunkK", 1)
		ply:SetNWFloat("hgDrunkFade", secs / 3)
		ply:SetNWFloat("hgDrunkTill", CurTime() + secs)
		ply.hgDrunkTrip = CurTime() + math.Rand(8, 16)
	end

	timer.Create("hg_drunk", 0.5, 0, function()
		local now = CurTime()
		for _, ply in player.Iterator() do
			local k = hg.Drunk(ply)
			if k <= 0 then continue end
			local org = ply.organism
			-- (it goes down by itself all the time: kept up for as long as the drink lasts)
			if org then org.disorientation = math.max(tonumber(org.disorientation) or 0, 4.4 * k) end
			-- now and then the legs lose it, the more so in a hurry
			if now >= (ply.hgDrunkTrip or 0) then
				ply.hgDrunkTrip = now + math.Rand(9, 20) / math.max(k, 0.4)
				local v = ply:GetVelocity():Length2D()
				if v > 90 and ply:IsOnGround() and not IsValid(ply.FakeRagdoll) and hg.NoteKnock and hg.LightStunPlayer and math.random() < (v > 190 and 0.8 or 0.35) then
					local side = Swing(ply, now)
					hg.NoteKnock(ply, ply:GetRight() * (side >= 0 and 1 or -1) + ply:GetForward() * 0.6, 34, "body", "shove", 0.3)
					pcall(hg.LightStunPlayer, ply, 1)
				end
			end
		end
	end)

	hook.Add("PlayerDeath", "hg_drunk", function(ply) ply:SetNWFloat("hgDrunkTill", 0) end)

	concommand.Add("hg_drunk", function(ply, _, args)
		if not IsValid(ply) or not ply:IsAdmin() then return end
		hg.MakeDrunk(ply, tonumber(args[1]) or 60)
	end)
	return
end

---------------------------------------------------------------------------
-- what it looks like from outside: hips, back, shoulders, arms and head each a beat later
---------------------------------------------------------------------------
local B = "ValveBiped.Bip01_"
local ZERO = Vector(0, 0, 0)
local cvThird

function hg.DrunkPose(ent, ply, wep)
	if ent ~= ply then return end
	local k = hg.Drunk(ply)
	if k <= 0 or not hg.PoseTools or not hg.ReachLimb then return end
	cvThird = cvThird or GetConVar("hg_thirdperson")
	if ply == LocalPlayer() and not (cvThird and cvThird:GetBool()) then return end
	local T, now = hg.PoseTools, CurTime()
	local flat = Angle(0, ply:EyeAngles().y, 0)
	local f, r = flat:Forward(), flat:Right()
	-- the hips sail off first and sink into the knees, the feet stay behind and come down too wide
	local feet = {}
	for _, n in ipairs({ "L", "R" }) do feet[n] = T.PosOf(ent, B .. n .. "_Foot") end
	local hip = T.PosOf(ent, B .. "Pelvis")
	local hside, hon = Swing(ply, now + 0.14)
	local floor = ply:GetPos().z
	if hip and feet.L and feet.R and ply:IsOnGround() then
		local sink = 1.6 + 2.4 * math.abs(hside) + 1.2 * math.max(-hon, 0)
		T.TurnBone(ent, B .. "Pelvis", hip, r, -hon * 5 * k, hside * 9 * k, (r * (hside * 5.5) + f * (hon * 3) - Vector(0, 0, sink)) * k, nil, f, -hside * 6 * k)
		for _, n in ipairs({ "L", "R" }) do
			local s = n == "R" and 1 or -1
			-- the one in the air is thrown further out
			local air = clamp((feet[n].z - floor - 4) / 7, 0, 1)
			local to = feet[n] + (r * (s * (2.2 + 3.5 * air) + hside * (1 + 3 * air)) + Vector(0, 0, 1.5 * air)) * k
			hg.ReachLimb(ent, B .. n .. "_Thigh", B .. n .. "_Calf", B .. n .. "_Foot", to, f + r * (s * 0.3), 0.998)
		end
	end
	local late = { { "Spine", 0, 7 }, { "Spine2", 0.22, 11 }, { "Neck1", 0.45, 13 } }
	for _, b in ipairs(late) do
		local side, on = Swing(ply, now - b[2])
		local at = T.PosOf(ent, B .. b[1])
		if at then
			T.TurnBone(ent, B .. b[1], at, r, -(on * b[3] * 0.9 + (b[1] == "Neck1" and 9 or 3)) * k, side * b[3] * 0.4 * k, ZERO, false, f, side * b[3] * 1.25 * k)
		end
	end
	-- arms that are only there for the balance; hands that hold something stay on it
	if IsValid(wep) and not wep.GetFists or IsValid(wep) and wep:GetFists() then return end
	local side, on = Swing(ply, now - 0.35)
	for i = 1, 2 do
		local n, s = i == 1 and "R" or "L", i == 1 and 1 or -1
		local sh, hand = T.PosOf(ent, B .. n .. "_UpperArm"), T.PosOf(ent, B .. n .. "_Hand")
		if sh and hand then
			local up = math.max(-side * s, 0) -- the arm on the high side goes out
			local want = sh + r * (s * (8 + 13 * up)) + f * (4 + 8 * on) - Vector(0, 0, 18.5 - 15 * up)
			hg.ReachLimb(ent, B .. n .. "_UpperArm", B .. n .. "_Forearm", B .. n .. "_Hand", LerpVector(0.75 * k, hand, want), r * (0.5 * s) - f * 0.7 - Vector(0, 0, 0.3))
		end
	end
end