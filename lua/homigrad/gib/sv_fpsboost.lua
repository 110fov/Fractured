-- !fpsboost (written any way you like): does not boost anything. A pig with a banana jumps into
-- your face and screams (nobody else sees or hears it, cl_fpsboost.lua), your arms and legs come
-- off, and what is left of you implodes (sv_implode.lua), screaming.
--
-- It is the picture. One time in hg_fpsboost_rare (100) it is the pig head instead.
--
-- hg_fpsboost 0/1        hg_fpsboost_test [name]   admins        hg_fpsboost_model   see the head now

hg = hg or {}
util.AddNetworkString("hg_fpsboost")
resource.AddSingleFile("materials/fractured/fpsboost_pig.png")
resource.AddSingleFile("sound/fractured/pig_squeal.mp3")
for i = 1, 6 do resource.AddSingleFile("materials/fractured/pig/f" .. i .. ".png") end

local cvOn = CreateConVar("hg_fpsboost", "1", FCVAR_ARCHIVE, "Typing !FPSboost in the chat gives you the pig", 0, 1)

local cvRare = CreateConVar("hg_fpsboost_rare", "100", FCVAR_ARCHIVE, "One in how many times !FPSboost shows the pig head instead of the picture (0: never)", 0, 100000)
function hg.FPSBoostRare()
	local n = cvRare:GetInt()
	return n > 0 and math.random(n) == 1
end

local LIMBS = { "larm", "rleg", "rarm", "lleg" }
local FIRST, GAP = 0.35, 0.24 -- when the first one goes, and how long until the next
local IMPLODE = FIRST + GAP * #LIMBS + 0.25

-- awake until the end, or there would be no scream
local function KeepAwake(ply)
	local org = ply.organism
	if not org then return end
	org.pain, org.painadd, org.shock = math.min(org.pain or 0, 70), 0, math.min(org.shock or 0, 25)
	org.needotrub, org.unconUntil = false, nil
	ply.hgTerrorScream = CurTime() + 0.5
end

function hg.FPSBoost(ply)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or ply.hgFPSBoost or ply.hgImploding then return false end
	local org = ply.organism
	if not org or org.otrub then return false end
	ply.hgFPSBoost = true
	net.Start("hg_fpsboost")
	net.WriteBool(hg.FPSBoostRare())
	net.Send(ply)

	local id = "hg_fpsboost_" .. ply:EntIndex()
	local began = CurTime()
	timer.Create(id, 0.05, 0, function()
		if not IsValid(ply) or not ply:Alive() or not ply.hgFPSBoost or CurTime() - began > 6 then
			if IsValid(ply) then ply.hgFPSBoost = nil end
			timer.Remove(id)
			return
		end
		if CurTime() - began > FIRST - 0.1 then KeepAwake(ply) end
	end)
	for i, limb in ipairs(LIMBS) do
		timer.Simple(FIRST + GAP * (i - 1), function()
			if not IsValid(ply) or not ply:Alive() or not ply.hgFPSBoost then return end
			hg.organism.AmputateLimb(ply.organism, limb, "blast")
			KeepAwake(ply)
		end)
	end
	timer.Simple(IMPLODE, function()
		if not IsValid(ply) or not ply:Alive() or not ply.hgFPSBoost then return end
		KeepAwake(ply)
		hg.Implode(ply)
	end)
	return true
end

hook.Add("PlayerSpawn", "hg_fpsboost", function(ply) if not OverrideSpawn then ply.hgFPSBoost = nil end end)

-- (HG_PlayerSay: runs once for everything that is said, before it is passed on)
hook.Add("HG_PlayerSay", "hg_fpsboost", function(ply, _, text)
	if not cvOn:GetBool() or not isstring(text) then return end
	-- small letters, capitals, with a space, a full stop after it: all the same
	-- ("/fpsboost" is the real one: it opens the FPS Booster menu)
	if not string.find(text, "^%s*!") or string.lower((string.gsub(text, "[^%a]", ""))) ~= "fpsboost" then return end
	timer.Simple(0, function() hg.FPSBoost(ply) end)
end)

concommand.Add("hg_fpsboost_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local target = ply
	if args[1] and args[1] ~= "" then
		target = nil
		for _, v in player.Iterator() do
			if string.find(string.lower(v:Nick()), string.lower(args[1]), 1, true) then target = v break end
		end
	end
	hg.FPSBoost(target)
end)