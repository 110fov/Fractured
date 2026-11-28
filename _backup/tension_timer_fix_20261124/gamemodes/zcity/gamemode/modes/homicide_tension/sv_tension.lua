local MODE = MODE

local DELAY = 60
local SPLASH_TIME = 7

util.AddNetworkString("HG_TensionRole")

local function SendRole(ply, isTraitor)
	net.Start("HG_TensionRole")
		net.WriteBool(isTraitor)
		net.WriteFloat(SPLASH_TIME)
	net.Send(ply)
end

local function ChooseTraitors()
	local round = CurrentRound()
	if not round or round.name ~= "tension" then return end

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

	local base = zb.modes["hmcd"]
	local traitorLoot = base and base.Types and base.Types.tension
		and base.Types.tension.TraitorLoot
		or (base and base.Types and base.Types.standard and base.Types.standard.TraitorLoot)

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

		if isfunction(traitorLoot) then
			pcall(traitorLoot, ply)
		end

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
	if self.BaseClass and self.BaseClass.RoundStart then
		self.BaseClass.RoundStart(self)
	end

	local start = zb.ROUND_START or CurTime()
	local endTime = start + DELAY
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

hook.Add("ZB_PreRoundStart", "HG_TensionClear", function()
	timer.Remove("HG_TensionChoose")
	for _, ply in ipairs(player.GetAll()) do
		ply:SetNWFloat("HG_TensionEnd", 0)
		ply:SetNWBool("HG_TensionTraitor", false)
	end
end)
