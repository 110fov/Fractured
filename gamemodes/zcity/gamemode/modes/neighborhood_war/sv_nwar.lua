local MODE = MODE

MODE.ROUND_TIME = 420
MODE.start_time = 10
MODE.Chance = 0.04
MODE.ForBigMaps = false

util.AddNetworkString("nwar_start")
util.AddNetworkString("nwar_pickteam")
util.AddNetworkString("nwar_kill")

local function IsNWarRound()
	local round = CurrentRound()
	return round and round.name == "nwar"
end

function MODE.GuiltCheck(Attacker, Victim, add, harm, amt)
	-- killing the other blocks is the point; only friendly fire counts
	if IsValid(Attacker) and IsValid(Victim) and Attacker:Team() ~= Victim:Team() then return 0, false end
	return 1, true
end

function MODE:CanLaunch()
	return player.GetCount() >= 3
end

-- split everyone evenly over the three blocks (they can still switch in the team picker)
function MODE:OverrideBalance()
	local i = math.random(0, 2)
	for _, ply in RandomPairs(player.GetAll()) do
		if ply:Team() == TEAM_SPECTATOR then continue end
		ply:SetTeam(i)
		i = (i + 1) % 3
	end
	return true
end

-- the round core only knows two team spawns; the third block is placed by PlaceAtBlock below
function MODE:GetTeamSpawn()
	return zb.TranslatePointsToVectors(zb.GetMapPoints("NWAR_RED")), zb.TranslatePointsToVectors(zb.GetMapPoints("NWAR_BLUE"))
end

local function BlockSpawns(name)
	if not name then return nil end
	local ok, pts = pcall(function() return zb.TranslatePointsToVectors(zb.GetMapPoints(name)) end)
	return ok and pts and next(pts) and pts or nil
end

-- every block gathers around one of its points (or one random spot when the map has none)
function MODE:PlaceAtBlock(ply, index)
	local t = ply:Team()
	local block = self.Blocks[t]
	if not block then return end

	self.BlockBase = self.BlockBase or {}
	if not self.BlockBase[t] then
		-- maps set up before yellow replaced green keep working
		local pts = BlockSpawns(block.point) or BlockSpawns(block.oldpoint)
		self.BlockBase[t] = (pts and table.Random(pts)) or zb:GetRandomSpawn()
	end

	local base = self.BlockBase[t]
	if not base then return end

	local pos = index > 1 and hg.tpPlayer(base, ply, math.Clamp(index, 1, 24), 0) or base
	if pos then ply:SetPos(pos) end
end

local function TeamCounts()
	local counts = {[0] = 0, [1] = 0, [2] = 0}
	for _, ply in player.Iterator() do
		local t = ply:Team()
		if counts[t] then counts[t] = counts[t] + 1 end
	end
	return counts
end

function MODE:Intermission()
	game.CleanUpMap()
	self.BlockBase = {}

	local counts = {[0] = 0, [1] = 0, [2] = 0}
	for _, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR then continue end
		local t = ply:Team()
		if not self.Blocks[t] then
			t = math.random(0, 2)
		end

		ply:SetupTeam(t)
		ply.NWarStreak = 0
		ply.NWarKills = 0
		ply:SetNWInt("NWarStreak", 0)
		counts[t] = (counts[t] or 0) + 1
		self:PlaceAtBlock(ply, counts[t])
	end

	local pickUntil = CurTime() + (self.PickTime or 20)
	SetGlobalFloat("NWar_PickUntil", pickUntil)

	net.Start("nwar_start")
		net.WriteFloat(pickUntil)
	net.Broadcast()
end

-- own look, block colour (asked by the appearance system on every spawn)
function MODE:PlayerAppearance(ply, app)
	local block = self.Blocks[ply:Team()]
	if not block then return end
	app.AColor = Color(block.color.r, block.color.g, block.color.b)
	return app
end

-- the block's colour replaces the player's own clothes colour (and is kept on their ragdoll)
function MODE:ForceBlockColor(ply)
	local block = self.Blocks[ply:Team()]
	if not block then return end

	local c = block.color
	local vec = Vector(c.r / 255, c.g / 255, c.b / 255)
	ply:SetPlayerColor(vec)
	ply:SetNWVector("PlayerColor", vec)
	if ply.CurAppearance then
		ply.CurAppearance.AColor = Color(c.r, c.g, c.b)
	end
end

function MODE:SetupBlockPlayer(ply)
	local block = self.Blocks[ply:Team()]
	if not block then return end

	zb.GiveRole(ply, block.name, block.color)
	self:ForceBlockColor(ply)

	-- each block talks on its own band
	for _, wep in ipairs(ply:GetWeapons()) do
		if wep:GetClass() == "weapon_walkie_talkie" and wep.Frequencies then
			wep.Frequency = math.min(1 + ply:Team() * 2, #wep.Frequencies)
		end
	end
end

local pistols = {"weapon_glock17", "weapon_m9beretta", "weapon_hk_usp", "weapon_browninghp", "weapon_m1911"}
local primaries = {"weapon_mp5", "weapon_ump", "weapon_ak74", "weapon_m4a1", "weapon_remington870"}

local function GiveWithAmmo(ply, class, mags)
	local gun = ply:Give(class)
	if IsValid(gun) and gun.GetMaxClip1 and gun:GetMaxClip1() > 0 then
		ply:GiveAmmo(gun:GetMaxClip1() * mags, gun:GetPrimaryAmmoType(), true)
	end
	return gun
end

-- one player's kit (the round's pistol + primary, the same for everyone)
function MODE:EquipPlayer(ply)
	if not IsValid(ply) or not ply:Alive() or not self.Blocks[ply:Team()] then return end
	local kit = self.Kit or {pistol = pistols[1], primary = primaries[1]}

	ply:SetSuppressPickupNotices(true)
	ply.noSound = true

	local inv = ply:GetNetVar("Inventory") or {}
	inv["Weapons"] = inv["Weapons"] or {}
	inv["Weapons"]["hg_sling"] = true
	ply:SetNetVar("Inventory", inv)

	GiveWithAmmo(ply, kit.pistol, 3)
	GiveWithAmmo(ply, kit.primary, 3)
	ply:Give("weapon_melee")
	ply:Give("weapon_bandage_sh")
	ply:Give("weapon_tourniquet")
	ply:Give("weapon_walkie_talkie")

	ply:Give("weapon_hands_sh")
	ply:SelectWeapon("weapon_hands_sh")

	self:SetupBlockPlayer(ply)

	timer.Simple(0.1, function()
		if IsValid(ply) then ply.noSound = false end
	end)
	ply:SetSuppressPickupNotices(false)
end

function MODE:GiveEquipment()
	-- everyone gets the same random kit, so no block starts with an edge
	self.Kit = {pistol = pistols[math.random(#pistols)], primary = primaries[math.random(#primaries)]}

	timer.Simple(0.1, function()
		for _, ply in player.Iterator() do
			self:EquipPlayer(ply)
		end
	end)

	-- appearance can still be (re)applied right after spawning: force the colours once more
	timer.Simple(1.5, function()
		if not IsNWarRound() then return end
		for _, ply in player.Iterator() do
			if ply:Alive() then self:ForceBlockColor(ply) end
		end
	end)
end

-- team picker: switch block while the pick window is open
net.Receive("nwar_pickteam", function(len, ply)
	local t = net.ReadUInt(2)
	if not IsNWarRound() or not MODE.Blocks[t] then return end
	if GetGlobalFloat("NWar_PickUntil", 0) < CurTime() then return end
	if not ply:Alive() or ply:Team() == TEAM_SPECTATOR or ply:Team() == t then return end
	if (ply.NWarNextPick or 0) > CurTime() then return end
	ply.NWarNextPick = CurTime() + 0.5

	-- keep it fair: a block can't get more than one player ahead of the smallest block
	local counts = TeamCounts()
	counts[ply:Team()] = counts[ply:Team()] - 1
	local smallest = math.min(counts[0], counts[1], counts[2])
	if counts[t] > smallest then
		ply:ChatPrint("The " .. MODE.Blocks[t].name .. " block is full.")
		return
	end

	ply:SetTeam(t)
	MODE:PlaceAtBlock(ply, counts[t] + 1)
	MODE:SetupBlockPlayer(ply)
end)

function MODE:RoundStart()
	for _, ply in player.Iterator() do
		ply:Freeze(false)
	end
end

function MODE:CheckAlivePlayers()
	return zb:CheckAliveTeams(true)
end

-- players respawn, so deaths never end the round: it only ends when the round timer runs out
-- (nil lets the round system end it on time, false would keep it going forever)
function MODE:ShouldRoundEnd()
	if GetGlobalFloat("NWar_PickUntil", 0) + 2 > CurTime() then return false end
	return nil
end

MODE.RespawnDelay = 5

function MODE:ScheduleRespawn(ply)
	timer.Create("NWar_Respawn_" .. ply:EntIndex(), self.RespawnDelay, 1, function()
		if not IsValid(ply) or ply:Alive() or not IsNWarRound() or zb.ROUND_STATE ~= 1 then return end
		if not self.Blocks[ply:Team()] then return end

		ply.NWarRespawning = true
		ply:Spawn()
		ply.NWarRespawning = nil
		if not ply:Alive() then return end

		-- spawn hooks can still move or re-dress the player: place and equip them right after
		timer.Simple(0.2, function()
			if not IsValid(ply) or not ply:Alive() or not IsNWarRound() then return end
			self:PlaceAtBlock(ply, math.random(2, 24))
			ply:SetLocalVelocity(vector_origin)
			self:EquipPlayer(ply)
		end)
		timer.Simple(1.5, function()
			if IsValid(ply) and ply:Alive() and IsNWarRound() then self:ForceBlockColor(ply) end
		end)
	end)
end

-- the round just ends: no winner announcement; the block with the most kills gets the exp
function MODE:EndRound()
	SetGlobalFloat("NWar_PickUntil", 0)

	local kills = {[0] = 0, [1] = 0, [2] = 0}
	for _, ply in player.Iterator() do
		timer.Remove("NWar_Respawn_" .. ply:EntIndex())
		if kills[ply:Team()] then kills[ply:Team()] = kills[ply:Team()] + (ply.NWarKills or 0) end
	end

	local winner, best = nil, 0
	for t, k in pairs(kills) do
		if k > best then winner, best = t, k end
	end

	for _, ply in player.Iterator() do
		if winner and ply:Team() == winner then
			ply:GiveExp(math.random(15, 30))
			ply:GiveSkill(math.Rand(0.1, 0.15))
		end
		ply.NWarKills = 0
	end
end

-- ============================================================================
-- kill feed + killstreaks
-- ============================================================================

-- a player, their fake ragdoll, or anything else -> the player behind it (or nil)
local function PlayerOf(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	if hg and hg.RagdollOwner then
		local owner = hg.RagdollOwner(ent)
		if IsValid(owner) then return owner end
	end
	if IsValid(ent.ply) and ent.ply:IsPlayer() then return ent.ply end
	local owner = ent.GetOwner and ent:GetOwner()
	if IsValid(owner) and owner:IsPlayer() then return owner end
end

local function WeaponName(killer, inflictor)
	local wep = IsValid(inflictor) and inflictor:IsWeapon() and inflictor
		or (IsValid(killer) and killer:GetActiveWeapon())
	if IsValid(wep) then
		local name = wep.PrintName
		if not isstring(name) or name == "" or name:sub(1, 1) == "#" then name = wep:GetClass() end
		return name
	end
	if IsValid(inflictor) and not inflictor:IsPlayer() then return inflictor:GetClass() end
	return ""
end

-- homigrad kills through the organism (owner:Kill()), so PlayerDeath's attacker is the victim
-- itself; remember who last hurt each player and with what instead
local function NoteDamage(target, dmg)
	if not IsNWarRound() then return end
	local victim = PlayerOf(target)
	if not IsValid(victim) then return end

	local attacker = PlayerOf(dmg:GetAttacker())
	if not IsValid(attacker) or attacker == victim then return end

	victim.NWarLastAttacker = attacker
	victim.NWarLastWeapon = WeaponName(attacker, dmg:GetInflictor())
	victim.NWarLastHit = CurTime()
end

hook.Add("EntityTakeDamage", "NWar_TrackAttacker", function(ent, dmg) NoteDamage(ent, dmg) end)
hook.Add("HomigradDamage", "NWar_TrackAttacker", function(ent, dmg) NoteDamage(ent, dmg) end)

local function KillerOf(victim, attacker, inflictor)
	attacker = PlayerOf(attacker)
	if IsValid(attacker) and attacker ~= victim then
		return attacker, WeaponName(attacker, inflictor)
	end

	-- bled out / organ failure / finished off later: whoever hurt them last (within a minute)
	local last = victim.NWarLastAttacker
	if IsValid(last) and CurTime() - (victim.NWarLastHit or 0) < 60 then
		return last, victim.NWarLastWeapon or ""
	end

	local best = victim.ZBestAttacker
	if IsValid(best) and best:IsPlayer() and best ~= victim then
		return best, WeaponName(best, nil)
	end
end

function MODE:PlayerDeath(victim, inflictor, attacker)
	if not IsValid(victim) then return end

	local killer, weapon = KillerOf(victim, attacker, inflictor)
	victim.NWarLastAttacker = nil
	victim.NWarLastHit = nil

	victim.NWarStreak = 0
	victim:SetNWInt("NWarStreak", 0)

	if IsValid(killer) and killer:Team() ~= victim:Team() then
		killer.NWarStreak = (killer.NWarStreak or 0) + 1
		killer:SetNWInt("NWarStreak", killer.NWarStreak)
		killer.NWarKills = (killer.NWarKills or 0) + 1
	end

	if zb.ROUND_STATE == 1 then self:ScheduleRespawn(victim) end

	local dist = IsValid(killer) and math.Round(killer:GetPos():Distance(victim:GetPos()) * 0.01905) or 0

	net.Start("nwar_kill")
		net.WriteEntity(IsValid(killer) and killer or NULL)
		net.WriteEntity(victim)
		net.WriteString(IsValid(killer) and (weapon or "") or "")
		net.WriteUInt(math.min(dist, 65535), 16)
	net.Broadcast()
end

function MODE:CanSpawn()
end
