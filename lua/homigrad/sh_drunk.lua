-- Drunk: how much of it is in the legs. From drinking (sh_alcohol.lua) or for a time:
-- hg.MakeDrunk(ply, seconds) on the server; it wears off over the last third of it.
-- (used when the dead come back in Homicide Fractured, autorun/sh_frac_chaos.lua)
-- The steps they do not want to make: sh_overdose.lua. How the body follows them: cl_overdose_pose.lua
-- hg_drunk [seconds]   makes you drunk (admin)

hg = hg or {}

local clamp = math.Clamp

local function Timed(ply)
	local left = ply:GetNWFloat("hgDrunkTill", 0) - CurTime()
	if left <= 0 then return 0 end
	return clamp(left / math.max(ply:GetNWFloat("hgDrunkFade", 30), 1), 0, 1) * ply:GetNWFloat("hgDrunkK", 1)
end
-- 0 sober .. 1
function hg.Drunk(ply)
	if not ply:Alive() then return 0 end
	return math.max(Timed(ply), hg.Booze and hg.Booze.Legs(ply) or 0, ply:GetNWFloat("hgMixLegs", 0)) -- (the last: sh_drug_mix.lua)
end

if CLIENT then return end

function hg.MakeDrunk(ply, secs)
	if not IsValid(ply) then return end
	secs = secs or 100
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
		local org, timed = ply.organism, Timed(ply)
		-- (it goes down by itself all the time: kept up for as long as it lasts)
		if org and timed > 0 then org.disorientation = math.max(tonumber(org.disorientation) or 0, 4.4 * timed) end
		-- now and then the legs lose it, the more so in a hurry
		if now >= (ply.hgDrunkTrip or 0) then
			ply.hgDrunkTrip = now + math.Rand(10, 22) / math.max(k, 0.4)
			local v = ply:GetVelocity():Length2D()
			if k > 0.3 and v > 90 and ply:IsOnGround() and not IsValid(ply.FakeRagdoll) and not IsValid(ply:GetNWEntity("hgLeadBy")) and hg.NoteKnock and hg.LightStunPlayer and math.random() < (v > 190 and 0.7 or 0.25) then
				hg.NoteKnock(ply, ply:GetRight() * (math.random(2) == 1 and 1 or -1) + ply:GetForward() * 0.6, 34, "body", "shove", 0.3)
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