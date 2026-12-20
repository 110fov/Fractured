local MODE = MODE

-- the track lives in the "fractured sound content" addon; also offered for fastdl
if resource and resource.AddFile then resource.AddFile("sound/fractured/hideandseek.mp3") end

util.AddNetworkString("hns_start")   -- s->c: role, hide time
util.AddNetworkString("hns_released") -- s->c: the seekers are in
util.AddNetworkString("hns_end")      -- s->c: winner (0 seekers, 1 hiders, 3 nobody)
util.AddNetworkString("hns_melee")    -- c->s: seeker melee choice

local hidetime = CreateConVar("hg_hns_hidetime", "60", FCVAR_ARCHIVE + FCVAR_NOTIFY, "Hide and Seek: seconds the hiders get before the seekers spawn", 10, 300)

local ROLE_HIDER, ROLE_SEEKER, ROLE_LEAD = MODE.HNS_ROLE_HIDER, MODE.HNS_ROLE_SEEKER, MODE.HNS_ROLE_LEAD
local MASKS = { "mask1", "mask2", "mask3" } -- ballistic mask, M40 gas mask, welding helmet

-- ============================================================================
-- Loot: heals, hammers, nails and duct tape to help the hiders
-- ============================================================================

local LOOT = {
	{14, "weapon_bandage_sh"},
	{8, "weapon_bigbandage_sh"},
	{8, "weapon_painkillers"},
	{6, "weapon_tourniquet"},
	{5, "weapon_medkit_sh"},
	{3, "weapon_bloodbag"},
	{1, "weapon_morphine"},
	{1, "weapon_adrenaline"},
	{6, "weapon_smallconsumable"},
	{4, "weapon_bigconsumable"},
	{12, "weapon_hammer"},
	{14, "ent_ammo_nails"},
	{12, "weapon_ducttape"},
	{3, "hg_flashlight"},
}

-- sv_lootspawn takes an item list from GetLootTable
function MODE:GetLootTable()
	return LOOT
end

-- ============================================================================
-- Round state
-- ============================================================================

local function Seekers()
	local t = {}
	for _, ply in player.Iterator() do
		if ply.hnsSeeker and ply:Team() ~= TEAM_SPECTATOR then t[#t + 1] = ply end
	end
	return t
end

local function Hiders()
	local t = {}
	for _, ply in player.Iterator() do
		if ply:Team() == 1 and not ply.hnsSeeker then t[#t + 1] = ply end
	end
	return t
end

local function CountAlive(list)
	local n = 0
	for _, ply in ipairs(list) do
		if ply:Alive() then n = n + 1 end
	end
	return n
end

local function Released()
	return MODE.HNSReleaseAt and CurTime() >= MODE.HNSReleaseAt
end

local function Unfreeze(ply)
	if ply.hnsFrozen then
		ply.hnsFrozen = nil
		if IsValid(ply) then ply:Freeze(false) end
	end
end

local function Reset()
	timer.Remove("HNS_ReleaseSeekers")
	MODE.HNSReleaseAt = nil
	SetGlobalFloat("hns_release_at", 0)
	for _, ply in player.Iterator() do Unfreeze(ply) end
end

local function SetupHider(ply)
	if ply.GetRandomSpawn then ply:GetRandomSpawn() end
	ply:SetSuppressPickupNotices(true)
	if not ply:HasWeapon("weapon_hands_sh") then ply:Give("weapon_hands_sh") end
	ply:SetSuppressPickupNotices(false)
end

function MODE:CanLaunch()
	local n = 0
	for _, ply in player.Iterator() do
		if ply:Team() ~= TEAM_SPECTATOR then n = n + 1 end
	end
	return n >= 2
end

function MODE:Intermission()
	game.CleanUpMap()
	Reset()

	local pool = {}
	for _, ply in player.Iterator() do
		ply.hnsSeeker, ply.hnsLead = false, false
		if ply:Team() ~= TEAM_SPECTATOR then pool[#pool + 1] = ply end
	end

	-- a quarter of the players seek (at least 1, never everyone)
	local count = math.Clamp(math.Round(#pool / 4), 1, math.max(#pool - 1, 1))
	for i = #pool, 2, -1 do
		local j = math.random(i)
		pool[i], pool[j] = pool[j], pool[i]
	end

	for i, ply in ipairs(pool) do
		local seeker = i <= count
		ply.hnsSeeker = seeker
		ply.hnsLead = (i == 1)
		ply:SetupTeam(seeker and 0 or 1)

		-- the round system has just respawned everyone at the shared spawns.
		-- During the intro nobody may walk around or see who goes where:
		-- seekers start waiting (dead, behind the waiting screen) right away,
		-- hiders are put on their own spawn and held still until the round
		-- starts, so the intro opens straight onto their hiding start.
		if seeker then
			if ply:Alive() then ply:KillSilent() end
		else
			if not ply:Alive() then
				ply:Spawn()
				if ply.SetPlayerClass then ply:SetPlayerClass() end
			end
			SetupHider(ply)
			ply:Freeze(true)
			ply.hnsFrozen = true
		end

		net.Start("hns_start")
			net.WriteUInt(seeker and (i == 1 and ROLE_LEAD or ROLE_SEEKER) or ROLE_HIDER, 2)
			net.WriteUInt(hidetime:GetInt(), 9)
		net.Send(ply)
	end
end

function MODE:GiveEquipment()
end

function MODE:RoundStart()
	for _, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR then continue end

		if ply.hnsSeeker then
			-- seekers wait dead (waiting screen) until they are released
			if ply:Alive() then ply:KillSilent() end
		else
			-- already on their spawn since the intro began: just let them go
			-- (respawn only someone who died or joined during the intro)
			if not ply:Alive() then
				ply:Spawn()
				ply:SetPlayerClass()
				SetupHider(ply)
			end
			Unfreeze(ply)
			zb.GiveRole(ply, "Hider", Color(0, 140, 200))
		end
	end

	local t = hidetime:GetInt()
	MODE.HNSReleaseAt = CurTime() + t
	SetGlobalFloat("hns_release_at", MODE.HNSReleaseAt)
	timer.Create("HNS_ReleaseSeekers", t, 1, function() MODE:ReleaseSeekers() end)
end

local function GiveSeekerKit(ply)
	ply:SetSuppressPickupNotices(true)
	ply.noSound = true
	ply:SetPlayerClass()

	ply:Give("weapon_hands_sh")

	local choice = MODE.HNS_MELEE[ply.hnsMelee or 1] or MODE.HNS_MELEE[1]
	local melee = ply:Give(choice.class)
	if not IsValid(melee) then melee = ply:Give(MODE.HNS_MELEE[1].class) end

	local armor = { MASKS[math.random(#MASKS)] }
	if ply.hnsLead then
		ply:Give("weapon_hg_sledgehammer")
		if weapons.GetStored("offpv_tablet") then ply:Give("offpv_tablet") end
		armor[#armor + 1] = "vest2"   -- police vest
		armor[#armor + 1] = "helmet1" -- police helmet
	end
	hg.AddArmor(ply, armor)
	if ply.SyncArmor then ply:SyncArmor() end

	if IsValid(melee) then ply:SelectWeapon(melee:GetClass()) end

	local inv = ply:GetNetVar("Inventory") or {}
	inv["Weapons"] = inv["Weapons"] or {}
	inv["Weapons"]["hg_sling"] = true
	ply:SetNetVar("Inventory", inv)

	ply:SetSuppressPickupNotices(false)
	local p = ply
	timer.Simple(0.2, function() if IsValid(p) then p.noSound = false end end)

	if ply.hnsLead then
		zb.GiveRole(ply, "Lead Seeker", Color(200, 30, 30))
	else
		zb.GiveRole(ply, "Seeker", Color(170, 40, 40))
	end
end

function MODE:ReleaseSeekers()
	if not MODE.HNSActive() then return end

	for _, ply in ipairs(Seekers()) do
		if ply:Alive() then ply:KillSilent() end
		ply:Spawn()
		if ply.GetRandomSpawn then ply:GetRandomSpawn() end
		local ok, err = pcall(GiveSeekerKit, ply)
		if not ok then ErrorNoHalt("[hideandseek] seeker kit failed: " .. tostring(err) .. "\n") end
	end

	net.Start("hns_released")
	net.Broadcast()
end

function MODE:CheckAlivePlayers()
	return { [0] = CountAlive(Seekers()), [1] = CountAlive(Hiders()) }
end

-- nil = keep going (the round timer still applies), true = end now
function MODE:ShouldRoundEnd()
	local seekers, hiders = Seekers(), Hiders()
	if #seekers == 0 or #hiders == 0 then return true end -- someone left
	if CountAlive(hiders) == 0 then return true end
	if Released() and CountAlive(seekers) == 0 then return true end
end

function MODE:EndRound()
	local seekers, hiders = Seekers(), Hiders()
	local hidersAlive = CountAlive(hiders)
	local seekersAlive = Released() and CountAlive(seekers) or #seekers

	-- hiders win when any of them is still alive (time ran out or the seekers died)
	local winner = hidersAlive > 0 and 1 or (seekersAlive > 0 and 0 or 3)
	Reset()

	net.Start("hns_end")
		net.WriteUInt(winner, 2)
	net.Broadcast()

	for _, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR then continue end
		local won = (winner == 0 and ply.hnsSeeker) or (winner == 1 and not ply.hnsSeeker and ply:Team() == 1)
		if won then
			ply:GiveExp(math.random(15, 30))
			ply:GiveSkill(math.Rand(0.1, 0.15))
		end
		ply.hnsSeeker, ply.hnsLead = false, false
	end
end

hook.Add("ZB_PreRoundStart", "HNS_Reset", Reset)

-- ============================================================================
-- Seeker melee choice (waiting screen)
-- ============================================================================

net.Receive("hns_melee", function(_, ply)
	local idx = net.ReadUInt(2)
	if (ply.hnsMeleeNext or 0) > CurTime() then return end
	ply.hnsMeleeNext = CurTime() + 0.2
	if not MODE.HNS_MELEE[idx] then return end
	ply.hnsMelee = idx
end)

-- ============================================================================
-- Executions: seekers, ALT + E on a hider (Manhunt executions)
-- ============================================================================

local function OwnerOf(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	return hg.RagdollOwner and hg.RagdollOwner(ent) or nil
end

hook.Add("MH_CanExecute", "HNS_SeekerExecutions", function(ply, target)
	if not MODE.HNSActive() then return end
	if not ply.hnsSeeker then return false end
	if target == nil then return true end
	local victim = OwnerOf(target)
	if not IsValid(victim) or not victim:IsPlayer() or victim.hnsSeeker then return false end
	return true
end)

hook.Add("PlayerPostThink", "HNS_SeekerExecute", function(ply)
	if not ply.hnsSeeker or not ply:Alive() then return end
	if not (ply:KeyDown(IN_WALK) and ply:KeyPressed(IN_USE)) then return end
	if not MODE.HNSActive() or not MH or not MH.TryKill then return end
	if (ply.hnsExecNext or 0) > CurTime() then return end
	ply.hnsExecNext = CurTime() + 0.5

	local tr = ply:GetEyeTrace()
	local victim = OwnerOf(tr.Entity)
	if not IsValid(victim) or victim == ply or victim.hnsSeeker then return end
	MH.TryKill(ply, nil, victim)
end)

-- ============================================================================
-- Console tests (admin / listen host)
-- ============================================================================

local function Admin(ply) return not IsValid(ply) or ply:IsAdmin() end

concommand.Add("hns_release_now", function(ply)
	if not Admin(ply) then return end
	if not MODE.HNSActive() then print("[hideandseek] no Hide and Seek round running") return end
	timer.Remove("HNS_ReleaseSeekers")
	MODE.HNSReleaseAt = CurTime()
	SetGlobalFloat("hns_release_at", MODE.HNSReleaseAt)
	MODE:ReleaseSeekers()
end)

concommand.Add("hns_status", function(ply)
	if not Admin(ply) then return end
	local out = IsValid(ply) and function(s) ply:PrintMessage(HUD_PRINTCONSOLE, s) end or print
	out(("[hideandseek] active %s, released %s"):format(tostring(MODE.HNSActive()), tostring(Released())))
	for _, p in player.Iterator() do
		out(("  %s: %s%s, alive %s, melee %s"):format(p:Name(), p.hnsSeeker and "seeker" or "hider", p.hnsLead and " (lead)" or "", tostring(p:Alive()), tostring(p.hnsMelee or 1)))
	end
end)
