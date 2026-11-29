local MODE = MODE

if SERVER and resource and resource.AddFile then
	resource.AddFile("sound/tension.mp3")
end

local DELAY = MODE.TensionDelay or 180
local SPLASH_TIME = 7

util.AddNetworkString("HG_TensionRole")

local function SendRole(ply, isTraitor)
	net.Start("HG_TensionRole")
		net.WriteBool(isTraitor)
		net.WriteFloat(SPLASH_TIME)
	net.Send(ply)
end

local function ChooseTraitors()
	zb.KarmaLossMultiplier = 1
	local round = CurrentRound()
	if not round or round.name ~= "tension" then
		MODE.TensionEnd = 0
		return
	end

	-- The countdown is over. Clear the HUD deadline before roles are handed
	-- out so the "chosen in" timer can never linger after selection.
	MODE.TensionEnd = 0
	-- Roles are out: karma penalties go back to normal from this point.
	zb.KarmaLossMultiplier = 1

	local candidates = {}
	for _, ply in ipairs(player.GetAll()) do
		if ply:Team() ~= TEAM_SPECTATOR and ply:Alive() then
			candidates[#candidates + 1] = ply
		end
	end

	for i = #candidates, 2, -1 do
		local j = math.random(i)
		candidates[i], candidates[j] = candidates[j], candidates[i]
	end

	local count = math.Clamp(math.ceil(#candidates / 8), 1, math.max(#candidates - 1, 1))
	if #candidates < 2 then count = 0 end

	local traitors = {}
	for i = 1, count do
		local ply = candidates[i]
		if not IsValid(ply) then continue end
		ply.isTraitor = true
		ply.isGunner = false
		ply.MainTraitor = (i == 1)
		ply:SetNWBool("HG_TensionTraitor", true)
		ply:SetNWFloat("HG_TensionEnd", 0)
		traitors[ply] = true

		-- Tension deliberately does NOT hand out the traitor loot kit. The
		-- role is social/paranoia pressure only; everyone keeps their normal
		-- round equipment.

		zb.GiveRole(ply, "Traitor", Color(220, 35, 35))
		SendRole(ply, true)
	end

	for _, ply in ipairs(player.GetAll()) do
		if ply:Team() == TEAM_SPECTATOR then continue end
		if not traitors[ply] then
			ply.isTraitor = false
			ply.isGunner = false
			ply.MainTraitor = false
			ply:SetNWBool("HG_TensionTraitor", false)
			ply:SetNWFloat("HG_TensionEnd", 0)
			zb.GiveRole(ply, "Bystander", Color(215, 215, 215))
			SendRole(ply, false)
		end
	end

	MODE.TraitorExpectedAmt = count
end

function MODE:RoundStart()
	-- Tension is still a normal homicide round underneath; make sure the base
	-- round only runs once even if RoundStart is reached from more than one
	-- path.
	local roundToken = zb and zb.ROUND_BEGIN
	if roundToken ~= nil and self.RoundStartToken == roundToken then return end
	self.RoundStartToken = roundToken

	-- A previous countdown must not leak into this round's spawns or HUD.
	self.TensionEnd = 0
	timer.Remove("HG_TensionChoose")
	for _, ply in ipairs(player.GetAll()) do
		if ply:Team() == TEAM_SPECTATOR then continue end
		ply:SetNWFloat("HG_TensionEnd", 0)
		ply:SetNWBool("HG_TensionTraitor", false)
		ply.isTraitor = false
		ply.isGunner = false
		ply.MainTraitor = false
	end

	-- Let homicide spawn/equip everyone first. If this errors, the countdown
	-- should still be armed instead of leaving the round with no timer.
	if self.BaseClass and self.BaseClass.RoundStart then
		local ok, err = pcall(self.BaseClass.RoundStart, self)
		if not ok then
			ErrorNoHalt("[zcity] Tension base RoundStart failed: " .. tostring(err) .. "\n")
		end
	end

	-- Start the countdown from the actual round start, not zb.ROUND_START:
	-- that timestamp is written when the intermission begins, which made the
	-- displayed 60 seconds silently lose the whole intermission/spawn time.
	local start = CurTime()
	local endTime = start + DELAY
	self.TensionEnd = endTime
	-- Until roles are dealt, harm costs twice the normal karma. ChooseTraitors
	-- and every round-end path reset this to 1.
	zb.KarmaLossMultiplier = 2

	for _, ply in ipairs(player.GetAll()) do
		if ply:Team() == TEAM_SPECTATOR then continue end
		ply:SetNWFloat("HG_TensionEnd", endTime)
		ply:SetNWBool("HG_TensionTraitor", false)
		ply.isTraitor = false
		ply.isGunner = false
		ply.MainTraitor = false
	end

	timer.Remove("HG_TensionChoose")
	timer.Create("HG_TensionChoose", math.max(endTime - CurTime(), 0.1), 1, ChooseTraitors)
end

-- Late joiners and respawns need the current deadline too; otherwise they
-- see no countdown at all while everyone else does.
hook.Add("PlayerSpawn", "HG_TensionSyncTimer", function(ply)
	if not IsValid(ply) or ply:Team() == TEAM_SPECTATOR then return end

	local round = CurrentRound()
	if not round or round.name ~= "tension" then return end

	local endTime = tonumber(MODE.TensionEnd) or 0
	ply:SetNWFloat("HG_TensionEnd", endTime > CurTime() and endTime or 0)
end)

hook.Add("ZB_PreRoundStart", "HG_TensionClear", function()
	MODE.TensionEnd = 0
	zb.KarmaLossMultiplier = 1
	timer.Remove("HG_TensionChoose")
	for _, ply in ipairs(player.GetAll()) do
		ply:SetNWFloat("HG_TensionEnd", 0)
		ply:SetNWBool("HG_TensionTraitor", false)
	end
end)

hook.Add("ZB_EndRound", "HG_TensionKarmaReset", function()
	zb.KarmaLossMultiplier = 1
end)

print("[tension] round start/timer v2 loaded")
