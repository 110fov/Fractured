-- Shootout server logic: two bank robbers against LAPD, with dead cops coming
-- back as SWAT after two minutes.

local MODE = MODE

if not SERVER then return end

local TEAM_SWAT = MODE.TEAM_SWAT
local TEAM_COP = MODE.TEAM_COP
local TEAM_ROBBER = MODE.TEAM_ROBBER

local ROBBER_ARMOR = "eq_nh_robber_suit"
local ROBBER_COUNT = 2
local SPARE_MAGS = 5 -- five spare magazines plus the loaded one = six.
local SWAT_DELAY = MODE.SWATDelay or 120
local STALEMATE_DELAY = MODE.StalemateDelay or 120
local ROUND_END_DELAY = 8

util.AddNetworkString("shootout_round_start")
util.AddNetworkString("shootout_swat_intro")
util.AddNetworkString("shootout_round_report")
util.AddNetworkString("shootout_hud_loaded")

-- Clients that have the fancy Shootout HUD report in; everyone else gets the
-- server-driven notification fallback below.
MODE.ClientHUD = MODE.ClientHUD or {}

net.Receive("shootout_hud_loaded", function(_, ply)
	if not IsValid(ply) then return end
	MODE.ClientHUD[ply] = true
end)

hook.Add("PlayerDisconnected", "shootout_hud_leave", function(ply)
	MODE.ClientHUD[ply] = nil
end)

local function NeedsFallback(ply)
	return not (MODE.ClientHUD and MODE.ClientHUD[ply])
end

local function shuffle(tbl)
	for i = #tbl, 2, -1 do
		local j = math.random(i)
		tbl[i], tbl[j] = tbl[j], tbl[i]
	end
end

-- Give a weapon and six whole magazines. The optional AP subtype switches the
-- gun to its armour-piercing round before the reserve is handed out. The
-- engine's per-calibre ammo cap still applies, so drum-mag rifles end up with
-- less reserve than five full magazines.
local function GiveWeaponWithReserve(ply, class, spareMags, apIndex)
	local wep = ply:Give(class)
	if not IsValid(wep) then return nil end

	timer.Simple(0.25, function()
		if not IsValid(ply) or not IsValid(wep) then return end
		if wep.GetOwner and wep:GetOwner() ~= ply then return end

		if apIndex and wep.ApplyAmmoChanges and wep.AmmoTypes and wep.AmmoTypes[apIndex] then
			wep:ApplyAmmoChanges(apIndex)
		end

		local clip = wep.GetMaxClip1 and wep:GetMaxClip1() or 0
		local ammoType = wep.GetPrimaryAmmoType and wep:GetPrimaryAmmoType() or -1
		if clip > 0 and ammoType and ammoType >= 0 then
			local mags = spareMags or SPARE_MAGS
			-- Raise the per-call cap so the whole reserve fits; without this
			-- the engine trims drum-mag rifles to the calibre's carry limit.
			ply:GiveAmmo(clip * mags, ammoType, true, clip * (mags + 1))
		end
	end)

	return wep
end

local function GiveBasics(ply)
	ply:Give("weapon_hands_sh")
	ply:Give("weapon_bandage_sh")
	ply:Give("weapon_tourniquet")
	ply:SelectWeapon("weapon_hands_sh")

	-- Everyone may keep spare guns holstered; the robbers rely on it to carry
	-- both of their primaries.
	if ply.organism then
		ply.organism.allowholster = true
	end

	-- The sling is what lets the game draw and keep a second primary on the
	-- body. Write it to the server-side inventory as well as the netvar.
	local inv = ply.inventory or ply:GetNetVar("Inventory")
	if istable(inv) then
		inv.Weapons = inv.Weapons or {}
		inv.Weapons.hg_sling = true
		ply.inventory = inv
		ply:SetNetVar("Inventory", inv)
	end
end

-- The default weapon wheel allows one primary (category 1). Robbers and SWAT
-- both carry two, so give them a second main slot before the guns are handed
-- out.
local function AllowTwoMains(ply)
	if not istable(ply.weaponInv) then return end

	local slot = ply.weaponInv[1]
	if not istable(slot) then
		slot = {limit = 2}
		ply.weaponInv[1] = slot
	end

	slot.limit = 2
end

-- Team assignment ------------------------------------------------------------

function MODE:OverrideBalance()
	return true
end

function MODE:AssignTeams()
	-- Every player is drafted, including last round's cops (team 1 is also
	-- GMod's TEAM_SPECTATOR id, so it cannot be used as a filter here).
	local players = {}
	for _, ply in player.Iterator() do
		if IsValid(ply) then
			players[#players + 1] = ply
		end
	end

	self.RobberIndex = {}
	shuffle(players)

	-- Two robbers whenever possible, but never leave the cops empty-handed.
	local robberCount = math.min(ROBBER_COUNT, math.max(1, #players - 1))
	for i = 1, robberCount do
		local ply = players[i]
		ply:SetTeam(TEAM_ROBBER)
		ply.ShootoutRobberIndex = i
		self.RobberIndex[ply] = i
	end

	local cops = {}
	for i = robberCount + 1, #players do
		local ply = players[i]
		ply:SetTeam(TEAM_COP)
		cops[#cops + 1] = ply
	end

	-- LAPD special weapons: at most two AR-15s and at most 20% shotguns, of
	-- which at most two semi-auto XM-1014s. Everyone else gets a sidearm.
	shuffle(cops)

	local copCount = #cops
	local arCount = math.min(2, copCount)
	local shotgunCount = math.min(math.floor(copCount * 0.20), math.max(copCount - arCount, 0))
	local xmCount = math.min(2, shotgunCount)

	for i, ply in ipairs(cops) do
		if i <= arCount then
			ply.ShootoutCopWeapon = "weapon_ar15"
		elseif i <= arCount + shotgunCount then
			ply.ShootoutCopWeapon = (i - arCount <= xmCount) and "weapon_xm1014" or "weapon_remington870"
		else
			ply.ShootoutCopWeapon = math.random(2) == 1 and "weapon_m9beretta" or "weapon_revolver2"
		end
	end
end

function MODE:Intermission()
	game.CleanUpMap()
	hg.UpdateRoundTime(self.ROUND_TIME)

	self.RoundToken = (self.RoundToken or 0) + 1
	self:AssignTeams()

	self.Started = false
	self.CopsArrived = false
	self.Stalemate = false
	self.SwatAt = 0
	self.StalemateAt = 0
	self.EndDelayActive = false
	self.EndDelayAt = nil
	self.PendingWinner = nil

	timer.Remove("ShootoutRoundEnd")

	SetGlobalFloat("shootout_swat_timer_started", 0)
	SetGlobalFloat("shootout_swat_arrival_at", 0)
	SetGlobalFloat("shootout_stalemate_timer_started", 0)
	SetGlobalFloat("shootout_stalemate_at", 0)
end

-- Loadouts -------------------------------------------------------------------

function MODE:GiveLoadout(ply)
	if not IsValid(ply) or not ply:Alive() then return end

	ply:StripWeapons()
	GiveBasics(ply)

	local team = ply:Team()

	if team == TEAM_ROBBER then
		ply:SetPlayerClass("terrorist")
		zb.GiveRole(ply, "Bank Robber", Color(190, 30, 30))

		AllowTwoMains(ply)

		-- 7.62x39 BP, 7.62x51 M993, 9x19 PBP and 5.56 M995 are the AP rounds.
		-- (akm_nh1997, g3_nh1997 and xm15_dissipator_nh1997 belong here: no model for now)
		GiveWeaponWithReserve(ply, "weapon_akm", SPARE_MAGS, 3)

		local index = ply.ShootoutRobberIndex or 1
		local second = index == 1 and "weapon_sr25" or "weapon_m4a1"

		if index == 1 then
			GiveWeaponWithReserve(ply, second, SPARE_MAGS, 2)
			GiveWeaponWithReserve(ply, "weapon_m9beretta", SPARE_MAGS, 4)
		else
			GiveWeaponWithReserve(ply, second, SPARE_MAGS, 4)
		end

		-- Anything that eats a primary during the equip pass gets one retry.
		timer.Simple(0.5, function()
			if not IsValid(ply) or not ply:Alive() then return end

			if not ply:HasWeapon("weapon_akm") then
				GiveWeaponWithReserve(ply, "weapon_akm", SPARE_MAGS, 3)
			end

			if not ply:HasWeapon(second) then
				GiveWeaponWithReserve(ply, second, SPARE_MAGS, index == 1 and 2 or 4)
			end
		end)

		hg.AddArmor(ply, ROBBER_ARMOR)

	elseif team == TEAM_COP then
		ply:SetPlayerClass("police")
		zb.GiveRole(ply, "LAPD", Color(30, 120, 220))

		local primary = ply.ShootoutCopWeapon or "weapon_m9beretta"

		if primary == "weapon_ar15" then
			GiveWeaponWithReserve(ply, "weapon_ar15", SPARE_MAGS, 4)
			GiveWeaponWithReserve(ply, "weapon_m9beretta", SPARE_MAGS, 4)
		elseif primary == "weapon_xm1014" or primary == "weapon_remington870" then
			GiveWeaponWithReserve(ply, primary, SPARE_MAGS)
			if math.random(2) == 1 then
				GiveWeaponWithReserve(ply, "weapon_m9beretta", SPARE_MAGS, 4)
			else
				GiveWeaponWithReserve(ply, "weapon_revolver2", SPARE_MAGS)
			end
		elseif primary == "weapon_revolver2" then
			GiveWeaponWithReserve(ply, "weapon_revolver2", SPARE_MAGS)
		else
			GiveWeaponWithReserve(ply, "weapon_m9beretta", SPARE_MAGS, 4)
		end

		hg.AddArmor(ply, math.random(2) == 1 and "vest2" or "vest3")

		ply:Give("weapon_handcuffs")
		ply:Give("weapon_handcuffs_key")

	elseif team == TEAM_SWAT then
		ply:SetPlayerClass("swat")
		zb.GiveRole(ply, "SWAT", Color(30, 80, 220))

		AllowTwoMains(ply)

		GiveWeaponWithReserve(ply, "weapon_m16a2", SPARE_MAGS, 4)
		GiveWeaponWithReserve(ply, "weapon_mp5", SPARE_MAGS, 4)
		GiveWeaponWithReserve(ply, "weapon_m1911", SPARE_MAGS, 3)

		hg.AddArmor(ply, {"vest8", "helmet6", "mask1"})

		ply:Give("weapon_handcuffs")
		ply:Give("weapon_handcuffs_key")
	end
end

-- Spawning -------------------------------------------------------------------

function MODE:SpawnPlayer(ply)
	if not IsValid(ply) then return end

	-- Dead players are left spectating by GM:PlayerDeath, and OverrideSpawn
	-- skips the normal un-spectate inside GM:PlayerSpawn.
	ply.initialspawn = nil
	if ply.UnSpectate then ply:UnSpectate() end

	ply:Spawn()

	if ply.UnSpectate then ply:UnSpectate() end
	ply:SetMoveType(MOVETYPE_WALK)

	ply:SetSuppressPickupNotices(true)
	ply.noSound = true

	ply:SetupTeam(ply:Team())

	local token = self.RoundToken
	timer.Simple(0.1, function()
		if not IsValid(ply) or MODE.RoundToken ~= token then return end

		MODE:GiveLoadout(ply)
		ply:SetSuppressPickupNotices(false)
		ply.noSound = false
	end)
end

function MODE:RoundStart()
	if not self.RobberIndex then
		pcall(self.Intermission, self)
	end

	-- Start the timers and HUD before spawning. A failure spawning one player
	-- must never leave the round without its countdown.
	self.Started = true
	self.CopsArrived = false
	self.Stalemate = false
	self.EndDelayActive = false
	self.EndDelayAt = nil
	self.PendingWinner = nil
	self.SwatAt = CurTime() + SWAT_DELAY
	self.StalemateAt = 0

	-- Team names are set per round and restored by EndRound so they do not
	-- leak into other modes.
	team.SetUp(TEAM_SWAT, "SWAT", Color(30, 80, 220))
	team.SetUp(TEAM_COP, "LAPD", Color(30, 120, 220))
	team.SetUp(TEAM_ROBBER, "Bank Robbers", Color(190, 30, 30))

	SetGlobalFloat("shootout_swat_timer_started", 1)
	SetGlobalFloat("shootout_swat_arrival_at", self.SwatAt)
	SetGlobalFloat("shootout_stalemate_timer_started", 0)
	SetGlobalFloat("shootout_stalemate_at", 0)

	net.Start("shootout_round_start")
	net.Broadcast()

	-- Play the intro through the existing client sound handler so it does not
	-- depend on the mode's client file being loaded.
	net.Start("hg_play_client_sound_file")
	net.WriteString("northhollyintro.mp3")
	net.Broadcast()

	print("[shootout] round started; SWAT in " .. SWAT_DELAY .. "s")

	-- Server-driven intro line for clients that do not run the HUD.
	for _, ply in player.Iterator() do
		if not IsValid(ply) or not NeedsFallback(ply) then continue end

		local intro = "North Hollywood, Los Angeles, California, U.S.\nBank of America\nFebruary 28, 1997. 9:16 AM"
		ply:Notify(intro, 10, "shootout_intro", 0, nil, Color(180, 220, 180))
	end

	for _, ply in player.Iterator() do
		if not IsValid(ply) then continue end

		local ok, err = pcall(function()
			local team = ply:Team()
			if team ~= TEAM_SWAT and team ~= TEAM_COP and team ~= TEAM_ROBBER then
				team = TEAM_COP
				ply:SetTeam(team)
			end

			self:SpawnPlayer(ply)
		end)

		if not ok then
			ErrorNoHalt("[shootout] spawn failed for " .. tostring(ply) .. ": " .. tostring(err) .. "\n")
		end
	end
end

-- Round end ------------------------------------------------------------------

function MODE:CountTeam(teamID, countIncapacitated)
	local active, cuffed, dead, total = 0, 0, 0, 0

	for _, ply in ipairs(team.GetPlayers(teamID)) do
		if not IsValid(ply) then continue end

		total = total + 1

		local org = ply.organism
		local incapacitated = countIncapacitated and org and (org.otrub or org.incapacitated)

		if not ply:Alive() then
			dead = dead + 1
		elseif ply:GetNetVar("handcuffed", false) or incapacitated then
			cuffed = cuffed + 1
		else
			active = active + 1
		end
	end

	return active, cuffed, dead, total
end

function MODE:BuildRoundReport(winnerTeam)
	local deceased = {}
	local survivors = {}

	for _, ply in player.Iterator() do
		if not IsValid(ply) then continue end

		if ply:Alive() then
			survivors[#survivors + 1] = ply:Name()
		else
			deceased[#deceased + 1] = ply:Name()
		end
	end

	local winnerText = "No one"

	if winnerTeam == TEAM_SWAT then
		winnerText = "SWAT"
	elseif winnerTeam == TEAM_COP then
		winnerText = "LAPD"
	elseif winnerTeam == TEAM_ROBBER then
		winnerText = "Bank Robbers"
	elseif winnerTeam == 3 then
		winnerText = "Stalemate"
	end

	return {
		title = "Shootout",
		winner = "Outcome: " .. winnerText,
		deceased = deceased,
		survivors = survivors,
	}
end

function MODE:BeginRoundEnd(winner)
	if winner == nil or self.EndDelayActive then return end
	if zb.ROUND_STATE ~= 1 then return end

	self.EndDelayActive = true
	self.EndDelayAt = CurTime() + ROUND_END_DELAY
	self.PendingWinner = winner

	net.Start("shootout_round_report")
	net.WriteTable(self:BuildRoundReport(winner))
	net.Broadcast()

	-- Chat fallback for clients without the HUD.
	local report = self:BuildRoundReport(winner)
	for _, ply in player.Iterator() do
		if not IsValid(ply) or not NeedsFallback(ply) then continue end

		ply:PrintMessage(HUD_PRINTCENTER, "SHOOTOUT\n" .. (report.winner or "Round over"))
		ply:ChatPrint("[Shootout] " .. (report.winner or "Round over"))
		ply:ChatPrint("[Shootout] Deceased: " .. table.concat(report.deceased, ", "))
		ply:ChatPrint("[Shootout] Survivors: " .. table.concat(report.survivors, ", "))
	end

	-- Win/lose sting through the existing client sound handler.
	local sting = (winner == TEAM_ROBBER)
		and "overstimulated/overstimthreatwon.mp3"
		or "overstimulated/overstimthreatlost.mp3"

	net.Start("hg_play_client_sound_file")
	net.WriteString(sting)
	net.Broadcast()

	local token = self.RoundToken

	timer.Create("ShootoutRoundEnd", ROUND_END_DELAY, 1, function()
		if token ~= MODE.RoundToken then return end
		if zb.ROUND_STATE ~= 1 then return end
		if not MODE.EndDelayActive then return end

		zb:EndRound()
	end)
end

function MODE:CheckWinner()
	local rActive, _, _, rTotal = self:CountTeam(TEAM_ROBBER)
	local cActive, _, _, cTotal = self:CountTeam(TEAM_COP, true)
	local sActive, _, _, sTotal = self:CountTeam(TEAM_SWAT, true)

	-- Every cop and SWAT officer dead, cuffed or incapacitated - before or
	-- after the SWAT arrival - is a robber victory.
	if (cTotal + sTotal) > 0 and (cActive + sActive) == 0 then
		return TEAM_ROBBER
	end

	-- Every robber dead or cuffed: the police side wins.
	if rTotal > 0 and rActive == 0 then
		return sTotal > 0 and TEAM_SWAT or TEAM_COP
	end

	-- Stalemate fuse burnt down.
	if self.Stalemate then
		return 3
	end

	return nil
end

function MODE:ShouldRoundEnd()
	if not self.Started then return false end

	if self.EndDelayActive then
		return CurTime() >= (self.EndDelayAt or 0)
	end

	local winner = self:CheckWinner()
	if winner then
		self:BeginRoundEnd(winner)
	end

	return false
end

-- Ending the round the moment the winning condition is met, instead of
-- waiting for the once-a-second round poll.
function MODE:PlayerDeath(ply)
	if not self.Started or self.EndDelayActive then return end
	if zb.ROUND_STATE ~= 1 then return end

	local winner = self:CheckWinner()
	if winner then
		self:BeginRoundEnd(winner)
	end
end

function MODE:DoSwatArrival()
	if self.CopsArrived or self.EndDelayActive then return end

	self.CopsArrived = true
	self.StalemateAt = CurTime() + STALEMATE_DELAY

	SetGlobalFloat("shootout_swat_timer_started", 0)
	SetGlobalFloat("shootout_stalemate_timer_started", 1)
	SetGlobalFloat("shootout_stalemate_at", self.StalemateAt)

	-- Every cop who died before the timer ran out suits up; survivors stay LAPD.
	for _, ply in ipairs(team.GetPlayers(TEAM_COP)) do
		if IsValid(ply) and not ply:Alive() then
			ply:SetTeam(TEAM_SWAT)
			self:SpawnPlayer(ply)
		end
	end

	-- Always tell clients the SWAT phase began, even if nobody was dead, so
	-- the arrival sting can play.
	net.Start("shootout_swat_intro")
	net.Broadcast()

	for _, ply in player.Iterator() do
		if not IsValid(ply) or not NeedsFallback(ply) then continue end
		ply:Notify("SWAT IS ON SCENE", 5, "shootout_swat", 0, nil, Color(80, 140, 255))
	end
end

function MODE:RoundThink()
	if not self.Started then return end

	if not self.CopsArrived and self.SwatAt > 0 and self.SwatAt <= CurTime() then
		self:DoSwatArrival()
	end

	-- Once SWAT is on scene the clock runs down to a stalemate.
	if self.CopsArrived and not self.Stalemate and self.StalemateAt > 0 and self.StalemateAt <= CurTime() then
		self.Stalemate = true
	end

	-- Live countdown through the notification HUD for clients that do not run
	-- the mode's client file.
	if self.EndDelayActive then return end

	local now = CurTime()
	local text, clr

	if not self.CopsArrived and self.SwatAt > 0 then
		local remain = self.SwatAt - now
		if remain <= 0 then return end
		text = "SWAT ARRIVAL IN: " .. string.FormattedTime(remain, "%02i:%02i")
		clr = Color(255, 80, 80)
	elseif self.CopsArrived and not self.Stalemate and self.StalemateAt > 0 then
		local remain = self.StalemateAt - now
		if remain <= 0 then return end
		text = "TIME UNTIL STALEMATE: " .. string.FormattedTime(remain, "%02i:%02i")
		clr = color_white
	end

	if not text then return end

	for _, ply in player.Iterator() do
		if not IsValid(ply) or not NeedsFallback(ply) then continue end
		ply:Notify(text, 0, "shootout_timer", 1.1, nil, clr)
	end
end

function MODE:EndRound()
	self.Started = false
	self.EndDelayActive = false
	self.EndDelayAt = nil
	self.PendingWinner = nil

	timer.Remove("ShootoutRoundEnd")

	team.SetUp(TEAM_SWAT, "Players", Color(255, 0, 0))
	team.SetUp(TEAM_COP, "Players2", Color(0, 0, 255))
	team.SetUp(TEAM_ROBBER, "Players3", Color(0, 255, 0))

	SetGlobalFloat("shootout_swat_timer_started", 0)
	SetGlobalFloat("shootout_swat_arrival_at", 0)
	SetGlobalFloat("shootout_stalemate_timer_started", 0)
	SetGlobalFloat("shootout_stalemate_at", 0)
end

-- The robbers wear heavy improvised armour and are twice as tough against
-- gunfire: half damage from bullets and buckshot.
function MODE:EntityTakeDamage(target, dmginfo)
	if not IsValid(target) or not dmginfo then return end
	if not dmginfo:IsDamageType(DMG_BULLET) and not dmginfo:IsDamageType(DMG_BUCKSHOT) then return end

	local ply = target
	if not ply:IsPlayer() and hg.RagdollOwner then ply = hg.RagdollOwner(target) end
	if not IsValid(ply) or not ply:IsPlayer() then return end
	if ply:Team() ~= TEAM_ROBBER then return end

	dmginfo:ScaleDamage(0.5)
end

-- Karma: teammates and cops/SWAT shooting each other cost extra karma. Enemy
-- fire is normal. Guilt only asks about same-team pairs unless the mode marks
-- two teams as one faction, so declare cop/SWAT friendly for the check above.
function MODE:IsFriendlyTeam(a, b)
	return (a == TEAM_COP and b == TEAM_SWAT) or (a == TEAM_SWAT and b == TEAM_COP)
end

function MODE.GuiltCheck(attacker, victim, add, harm, amt)
	if not IsValid(attacker) or not IsValid(victim) or attacker == victim then
		return 1, false
	end

	local a, v = attacker:Team(), victim:Team()

	if a == v
		or (a == TEAM_COP and v == TEAM_SWAT)
		or (a == TEAM_SWAT and v == TEAM_COP) then
		return 4, false
	end

	return 1, false
end

-- Joiners --------------------------------------------------------------------

-- Global floats set before a client connected are not replayed to it, so
-- re-broadcast the current phase whenever someone joins mid-round.
local function ResyncTimerGlobals()
	if not MODE.Started then return end

	SetGlobalFloat("shootout_swat_timer_started", MODE.CopsArrived and 0 or 1)
	SetGlobalFloat("shootout_swat_arrival_at", MODE.SwatAt or 0)
	SetGlobalFloat("shootout_stalemate_timer_started", (MODE.CopsArrived and not MODE.Stalemate) and 1 or 0)
	SetGlobalFloat("shootout_stalemate_at", MODE.StalemateAt or 0)
end

hook.Add("PlayerInitialSpawn", "shootout_join", function(ply)
	timer.Simple(0.5, function()
		if not IsValid(ply) then return end

		local mode = CurrentRound and CurrentRound()
		if not mode or mode.name ~= "shootout" then return end
		if zb.ROUND_STATE == 3 then return end

		if MODE.CopsArrived then
			ply:SetTeam(TEAM_SWAT)
		else
			ply:SetTeam(TEAM_COP)
		end

		if MODE.Started then
			MODE:SpawnPlayer(ply)
		end

		ResyncTimerGlobals()
	end)
end)

resource.AddFile("sound/northhollyintro.mp3")
resource.AddFile("sound/mw_intro/cod_write.mp3")
resource.AddFile("sound/mw_intro/cod_dissapear.mp3")
