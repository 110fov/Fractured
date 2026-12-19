local MODE = MODE

util.AddNetworkString("HG_HitmanTargets")
util.AddNetworkString("HG_HitmanClear")

MODE.HitmanTargets = {}
MODE.HitmanDone = false

local function IsHitmanRound()
	local round = CurrentRound()
	return round and round.name == "hitman" and zb.ROUND_STATE == 1
end

local function Traitors()
	local list = {}
	for _, ply in player.Iterator() do
		if ply.isTraitor and ply:Team() ~= TEAM_SPECTATOR then list[#list + 1] = ply end
	end
	return list
end

-- the name other players see (character name), falling back to the Steam name
local function TargetName(ply)
	local name = ply.CurAppearance and ply.CurAppearance.AName
	if not isstring(name) or string.Trim(name) == "" then name = ply:Name() end
	return name
end

-- only the hitman receives the list
local function SendTargets(recipients)
	recipients = recipients or Traitors()
	if #recipients == 0 then return end

	net.Start("HG_HitmanTargets")
		net.WriteUInt(#MODE.HitmanTargets, 3)
		for _, t in ipairs(MODE.HitmanTargets) do
			net.WriteString(t.name)
			net.WriteBool(t.dead)
		end
	net.Send(recipients)
end

local function Clear()
	timer.Remove("HG_HitmanSetup")
	MODE.HitmanTargets = {}
	MODE.HitmanDone = false
	net.Start("HG_HitmanClear")
	net.Broadcast()
end

local function SetupRound(tries)
	if not IsHitmanRound() then return end

	local traitors, others = 0, {}
	for _, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR or not ply:Alive() then continue end
		if ply.isTraitor then
			traitors = traitors + 1
		else
			others[#others + 1] = ply
		end
	end

	-- the base round may still be spawning people: try again shortly
	if traitors == 0 or #others == 0 then
		if tries < 40 then
			timer.Create("HG_HitmanSetup", 1, 1, function() SetupRound(tries + 1) end)
		end
		return
	end

	-- 1 target per 3 other players: 2-3 -> 1, 4-6 -> 2, 7-9 -> 3, 10+ -> 4
	local amount = math.Clamp(math.ceil(#others / 3), 1, math.min(MODE.HitmanMaxTargets or 4, #others))
	MODE.HitmanTargets = {}
	for i = 1, amount do
		local ply = table.remove(others, math.random(#others))
		MODE.HitmanTargets[i] = {ply = ply, name = TargetName(ply), dead = false}
	end
	SendTargets()

	for _, ply in ipairs(Traitors()) do
		ply:ChatPrint("You have " .. amount .. " target" .. (amount == 1 and "" or "s") .. " to eliminate. Press F4 to see them.")
	end
end

function MODE:RoundStart()
	Clear()

	if self.BaseClass and self.BaseClass.RoundStart then
		local ok, err = pcall(self.BaseClass.RoundStart, self)
		if not ok then ErrorNoHalt("[hitman] base RoundStart failed: " .. tostring(err) .. "\n") end
	end

	timer.Create("HG_HitmanSetup", 1.5, 1, function() SetupRound(0) end)
end

function MODE:ShouldRoundEnd()
	if MODE.HitmanDone then return true end
	return self.BaseClass.ShouldRoundEnd(self)
end

function MODE:EndRound()
	if MODE.HitmanDone then
		PrintMessage(HUD_PRINTTALK, "Every target was eliminated. The hitman got the job done.")
		for _, ply in ipairs(Traitors()) do
			ply:GiveExp(math.random(25, 40))
			ply:GiveSkill(math.Rand(0.1, 0.3))
			ply:SetPData("zb_hmcd_t_wins", ply:GetPData("zb_hmcd_t_wins", 0) + 1)
		end
	end

	local ok, err = pcall(self.BaseClass.EndRound, self)
	Clear()
	if not ok then error(err) end
end

-- a target that dies (by anyone's hand) or leaves is crossed off
local function MarkTarget(victim)
	if not IsHitmanRound() then return end

	for _, t in ipairs(MODE.HitmanTargets) do
		if t.ply == victim and not t.dead then
			t.dead = true

			local left = 0
			for _, o in ipairs(MODE.HitmanTargets) do
				if not o.dead then left = left + 1 end
			end
			if left == 0 then MODE.HitmanDone = true end

			SendTargets()
			for _, ply in ipairs(Traitors()) do
				if ply:Alive() then ply:ChatPrint("Target eliminated: " .. t.name .. (left > 0 and (" (" .. left .. " left)") or "")) end
			end
			return
		end
	end
end

hook.Add("PlayerDeath", "HG_HitmanTargetDeath", function(victim) MarkTarget(victim) end)
hook.Add("PlayerDisconnected", "HG_HitmanTargetLeft", function(ply) MarkTarget(ply) end)

-- a hitman who respawns or gets their client reset still needs the list
hook.Add("PlayerSpawn", "HG_HitmanResync", function(ply)
	if not IsHitmanRound() or #MODE.HitmanTargets == 0 then return end
	timer.Simple(1, function()
		if IsValid(ply) and ply.isTraitor then SendTargets({ply}) end
	end)
end)

hook.Add("ZB_PreRoundStart", "HG_HitmanClear", Clear)

-- console test (admin / listen-server host): print the current targets
concommand.Add("hitman_targets_test", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local out = IsValid(ply) and function(s) ply:PrintMessage(HUD_PRINTCONSOLE, s) end or print
	out("[hitman] round active: " .. tostring(IsHitmanRound()) .. ", done: " .. tostring(MODE.HitmanDone))
	for i, t in ipairs(MODE.HitmanTargets) do
		out(("  %d. %s (%s)%s"):format(i, t.name, IsValid(t.ply) and t.ply:Name() or "left", t.dead and " DEAD" or ""))
	end
end)
