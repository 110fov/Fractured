local MODE = MODE
local Blocks = MODE.Blocks

MODE.FightTime = 420 -- seconds of fighting
MODE.start_time = MODE.PickTime
MODE.ROUND_TIME = MODE.PickTime + MODE.FightTime
MODE.Chance = 0.04
MODE.ForBigMaps = false
MODE.GoalPerPlayer = 8 -- points to win (kills, and the corners: sv_nwar_turf.lua) = this x players, inside the two limits below
MODE.GoalMin, MODE.GoalMax = 30, 120
MODE.DownTime = 12 -- unconscious this long in a row = dead, so that nobody lies out of the game (0 = off)
MODE.MaxBodies = 12 -- oldest bodies go first, everyone keeps coming back

util.AddNetworkString("nwar_start")
util.AddNetworkString("nwar_pickteam")
util.AddNetworkString("nwar_loadout")
util.AddNetworkString("nwar_ready")
util.AddNetworkString("nwar_note")
util.AddNetworkString("nwar_kill")
util.AddNetworkString("nwar_end")

local function IsNWarRound()
	local round = CurrentRound()
	return round and round.name == "nwar"
end

local function Picking() return GetGlobalFloat("NWar_PickUntil", 0) > CurTime() end

local function Hidden(ply) return hg.IsHidden and hg.IsHidden(ply) end

local function Note(ply, text, t)
	net.Start("nwar_note")
		net.WriteString(text)
		net.WriteUInt(t or 3, 2)
	net.Send(ply)
end
MODE.Note = Note

function MODE.GuiltCheck(Attacker, Victim, add, harm, amt)
	-- killing the other blocks is the point; only friendly fire counts
	if IsValid(Attacker) and IsValid(Victim) and Attacker:Team() ~= Victim:Team() then return 0, false end
	return 1, true
end

function MODE:CanLaunch()
	return player.GetCount() >= 2
end

-- ============================================================================
-- who is on which block. ply.NWarTeam is what counts: other code (the spawn, the
-- scoreboard's join button) puts people on teams 0 and 1 of its own accord
-- ============================================================================

local function TeamCounts(except)
	local counts = {[0] = 0, [1] = 0, [2] = 0}
	for _, ply in player.Iterator() do
		local t = ply.NWarNext or ply.NWarTeam
		if ply ~= except and counts[t] then counts[t] = counts[t] + 1 end
	end
	return counts
end

local function SmallestTeam(except)
	local counts = TeamCounts(except)
	local best, n = {}, math.min(counts[0], counts[1], counts[2])
	for t = 0, 2 do if counts[t] == n then best[#best + 1] = t end end
	return best[math.random(#best)]
end

-- split everyone evenly over the three blocks (they can still switch in the team picker)
function MODE:OverrideBalance()
	local i = math.random(0, 2)
	for _, ply in RandomPairs(player.GetAll()) do
		ply.NWarNext = nil
		if ply:Team() == TEAM_SPECTATOR or Hidden(ply) then ply.NWarTeam = nil continue end
		ply.NWarTeam = i
		ply:SetTeam(i)
		i = (i + 1) % 3
	end
	return true
end

-- the round core only knows two team spawns; everyone is placed by PlaceAtBlock below
function MODE:GetTeamSpawn()
	return zb.TranslatePointsToVectors(zb.GetMapPoints("NWAR_RED")), zb.TranslatePointsToVectors(zb.GetMapPoints("NWAR_BLUE"))
end

-- ============================================================================
-- the three blocks' places
-- ============================================================================

local HULL_MIN, HULL_MAX = Vector(-16, -16, 0), Vector(16, 16, 72)
local walk = {mins = HULL_MIN, maxs = HULL_MAX, mask = MASK_PLAYERSOLID}
local EYE = Vector(0, 0, 60)

-- players and doors do not stop the search
local function WalkFilter()
	local filter = player.GetAll()
	for _, class in ipairs({"prop_door_rotating", "func_door", "func_door_rotating"}) do
		table.Add(filter, ents.FindByClass(class))
	end
	return filter
end

local function Trace(a, b)
	walk.start, walk.endpos = a, b
	return util.TraceHull(walk)
end

-- one step on foot (up to a jump high, no long drops); nil when something is in the way
local function Step(from, dx, dy)
	for _, lift in ipairs({18, 46}) do
		local a = from + Vector(0, 0, lift)
		local tr = Trace(a, a + Vector(dx, dy, 0))
		if not tr.Hit then
			tr = Trace(tr.HitPos, tr.HitPos - Vector(0, 0, lift + 46))
			if tr.Hit and not tr.StartSolid and tr.HitNormal.z > 0.7 and bit.band(util.PointContents(tr.HitPos + Vector(0, 0, 8)), CONTENTS_WATER) == 0 then
				return tr.HitPos + Vector(0, 0, 1)
			end
		end
	end
end

-- every place that can be walked to from start, nearest first
local function Reach(start, step, max)
	local tr = Trace(start + Vector(0, 0, 20), start - Vector(0, 0, 200))
	local first = tr.Hit and not tr.StartSolid and tr.HitPos + Vector(0, 0, 1) or start
	local function Key(x, y, z)
		return math.Round((x - first.x) / step) .. "," .. math.Round((y - first.y) / step) .. "," .. math.Round(z / 100)
	end
	local list, seen = {first}, {[Key(first.x, first.y, first.z)] = true}
	local i = 1
	while list[i] and #list < max do
		local p = list[i]
		for d = 0, 3 do
			local dx = d == 0 and step or d == 1 and -step or 0
			local dy = d == 2 and step or d == 3 and -step or 0
			if not seen[Key(p.x + dx, p.y + dy, p.z)] then
				local q = Step(p, dx, dy)
				if q then
					local k = Key(q.x, q.y, q.z)
					if not seen[k] then
						seen[k] = true
						list[#list + 1] = q
					end
				end
			end
		end
		i = i + 1
	end
	return list
end

local SPAWN_CLASSES = {
	"info_player_start", "info_player_deathmatch", "info_player_combine", "info_player_rebel",
	"info_player_counterterrorist", "info_player_terrorist", "info_player_axis", "info_player_allies",
	"gmod_player_start", "info_player_teamspawn", "ins_spawnpoint", "info_player_coop",
}

local function MapSpawns()
	local out = {}
	for _, group in ipairs({"RandomSpawns", "Spawnpoint"}) do
		if zb.Points[group] then table.Add(out, zb.TranslatePointsToVectors(zb.GetMapPoints(group) or {})) end
	end
	for _, class in ipairs(SPAWN_CLASSES) do
		for _, ent in ipairs(ents.FindByClass(class)) do out[#out + 1] = ent:GetPos() end
	end
	return out
end

-- at most n of the places, spread as far from each other as they go
local function Spread(list, n)
	local out = {list[1]}
	local dist = {}
	for i = 1, #list do dist[i] = math.huge end
	while #out < math.min(n, #list) do
		local last, best, bd = out[#out], nil, 0
		for i, p in ipairs(list) do
			dist[i] = math.min(dist[i], p:DistToSqr(last))
			if dist[i] > bd then best, bd = p, dist[i] end
		end
		if not best then break end
		out[#out + 1] = best
	end
	return out
end

-- the best three of the places: far apart (beyond FAR it is only a longer walk),
-- about as far each way, out of each other's sight
local FAR = 3600
local function BestThree(list)
	local n = #list
	if n < 3 then return end
	local d, see = {}, {}
	for i = 1, n do
		d[i], see[i] = {}, {}
		for j = i + 1, n do
			d[i][j] = list[i]:Distance(list[j])
			see[i][j] = not util.TraceLine({start = list[i] + EYE, endpos = list[j] + EYE, mask = MASK_SOLID_BRUSHONLY}).Hit and 350 or 0
		end
	end
	local best, bs, bmin
	for i = 1, n - 2 do
		for j = i + 1, n - 1 do
			for k = j + 1, n do
				local a, b, c = d[i][j], d[j][k], d[i][k]
				local lo, hi = math.min(a, b, c), math.max(a, b, c)
				local s = math.min(lo, FAR) - 0.25 * (hi - lo) - see[i][j] - see[j][k] - see[i][k]
				if not bs or s > bs then best, bs, bmin = {list[i], list[j], list[k]}, s, lo end
			end
		end
	end
	return best, bmin
end

-- three places on a map nobody has set up, with room around them and a way on foot
-- between them (spawns can lie on roofs): its own spawns when they lie far enough
-- apart, otherwise anywhere that can be walked to
function MODE.FindBases()
	walk.filter = WalkFilter()
	local spawns = MapSpawns()
	if #spawns == 0 then spawns[1] = zb:GetRandomSpawn() end
	if not spawns[1] then return end

	-- the part of the map most spawns belong to
	local ground, there
	local left = Spread(spawns, 60)
	for _ = 1, 4 do
		if #left == 0 then break end
		local area = Reach(left[1], 88, 2600)
		local inside, outside = {left[1]}, {}
		for i = 2, #left do
			local near = false
			for _, p in ipairs(area) do
				if math.abs(p.z - left[i].z) < 90 and p:DistToSqr(left[i]) < 14400 then near = true break end
			end
			local list = near and inside or outside
			list[#list + 1] = left[i]
		end
		if not there or #inside > #there or (#inside == #there and #area > #ground) then ground, there = area, inside end
		left = outside
	end

	local function Roomy(list)
		local out = {}
		for _, p in ipairs(list) do
			if #Reach(p, 56, 24) >= 24 then out[#out + 1] = p end
		end
		return out
	end

	local best, dist = BestThree(Roomy(Spread(there, 40)))
	if not best or dist < 1400 then
		local far, fd = BestThree(Roomy(Spread(ground, 40)))
		if far and (not best or fd > dist) then best = far end
	end
	if not best then return end

	-- red in the east, blue in the west, yellow between them
	table.sort(best, function(a, b) return a.x > b.x end)
	return {[0] = best[1], [2] = best[2], [1] = best[3]}
end

local function BlockSpawns(name)
	if not name then return nil end
	local ok, pts = pcall(function() return zb.TranslatePointsToVectors(zb.GetMapPoints(name)) end)
	return ok and pts and next(pts) and pts or nil
end

MODE.BlockSpawns = BlockSpawns
MODE.Walk = { Reach = Reach, Filter = function() walk.filter = WalkFilter() end }

-- where each block lives this round, and the places to stand there
function MODE:SetupBases()
	self.BlockBase, self.BlockSpots = {}, {}
	local auto
	for t = 0, 2 do
		local block = Blocks[t]
		-- maps set up before yellow replaced green keep working
		local pts = BlockSpawns(block.point) or BlockSpawns(block.oldpoint)
		local base = pts and table.Random(pts)
		if not base then
			auto = auto or zb.NWarBases or self.FindBases() or {}
			zb.NWarBases = auto -- found once per map
			base = auto[t] or zb:GetRandomSpawn()
		end
		self.BlockBase[t] = base
		if base then
			walk.filter = WalkFilter()
			self.BlockSpots[t] = Reach(base, 56, 40)
			SetGlobalVector("NWar_Base" .. t, base)
		end
	end
end

-- a free place at the block, away from enemies who came to wait there
function MODE:PlaceAtBlock(ply)
	local t = ply.NWarTeam
	local spots = self.BlockSpots and self.BlockSpots[t]
	if not spots or not spots[1] then return end

	local best, bs
	for _ = 1, 12 do
		local pos = spots[math.random(#spots)]
		local s = 4000
		for _, other in player.Iterator() do
			if other == ply or not other:Alive() then continue end
			local d = other:GetPos():Distance(pos)
			if d < 40 then s = s - 5000 end
			if other.NWarTeam ~= t then s = math.min(s, d) end
		end
		if not bs or s > bs then best, bs = pos, s end
	end

	ply:SetPos(best)
	ply:SetLocalVelocity(vector_origin)

	-- look towards the middle of the fight
	local mid, n = Vector(), 0
	for i = 0, 2 do
		if i ~= t and self.BlockBase[i] then mid = mid + self.BlockBase[i] n = n + 1 end
	end
	if n > 0 then ply:SetEyeAngles(Angle(0, (mid / n - best):Angle().y, 0)) end
end

-- ============================================================================
-- clothes, kit, protection
-- ============================================================================

-- own look, block colour (asked by the appearance system on every spawn)
function MODE:PlayerAppearance(ply, app)
	local block = Blocks[ply:Team()]
	if not block then return end
	app.AColor = Color(block.color.r, block.color.g, block.color.b)
	hg.Cloth.Team(app, block.color)
	return app
end

-- the block's colour replaces the player's own clothes colour (and is kept on their ragdoll)
function MODE:ForceBlockColor(ply)
	local block = Blocks[ply:Team()]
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
	local block = Blocks[ply:Team()]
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

local function GiveWithAmmo(ply, class, mags)
	local gun = ply:Give(class)
	if IsValid(gun) and gun.GetMaxClip1 and gun:GetMaxClip1() > 0 then
		ply:GiveAmmo(gun:GetMaxClip1() * mags, gun:GetPrimaryAmmoType(), true)
	end
	return gun
end

-- what this player carries: their own choice; bots, and people who never chose, get a random one
local function LoadoutOf(ply)
	local load = ply.NWarLoad
	if not load then
		load = {}
		for slot, s in ipairs(MODE.LoadoutSlots) do load[slot] = math.random(#s.list) end
		if not ply:IsBot() then ply.NWarLoad = load end
	end
	local out = {}
	for slot, s in ipairs(MODE.LoadoutSlots) do
		out[slot] = MODE.LoadoutClass(slot, load[slot]) or MODE.LoadoutClass(slot, 1)
	end
	return out
end

function MODE:EquipPlayer(ply)
	if not IsValid(ply) or not ply:Alive() or not Blocks[ply:Team()] then return end
	local kit = LoadoutOf(ply)

	ply:SetSuppressPickupNotices(true)
	ply.noSound = true
	ply:StripWeapons()
	ply:RemoveAllAmmo()
	hg.CreateInv(ply)

	local inv = ply:GetNetVar("Inventory") or {}
	inv["Weapons"] = inv["Weapons"] or {}
	inv["Weapons"]["hg_sling"] = true
	inv["Weapons"]["hg_meleeholster"] = true -- without it a bat or an axe falls out of the hands
	ply:SetNetVar("Inventory", inv)

	ply:Give("weapon_hands_sh")
	if kit[1] then GiveWithAmmo(ply, kit[1], 4) end
	if kit[2] then GiveWithAmmo(ply, kit[2], 3) end
	if kit[3] then ply:Give(kit[3]) end
	if kit[4] then ply:Give(kit[4]) end
	ply:Give("weapon_bandage_sh")
	ply:Give("weapon_tourniquet")
	ply:Give("weapon_walkie_talkie")
	ply:SelectWeapon(kit[1] or "weapon_hands_sh")

	self:SetupBlockPlayer(ply)

	timer.Simple(0.1, function()
		if IsValid(ply) then ply.noSound = false end
	end)
	ply:SetSuppressPickupNotices(false)
end

-- full again: what goes with the guns they carry, and a bandage. true when something was missing
function MODE.Refill(ply)
	local kit, got = LoadoutOf(ply), false
	for slot, mags in ipairs({4, 3}) do
		local gun = kit[slot] and ply:GetWeapon(kit[slot])
		if IsValid(gun) and gun.GetMaxClip1 and gun:GetMaxClip1() > 0 then
			local kind, want = gun:GetPrimaryAmmoType(), gun:GetMaxClip1() * mags
			if ply:GetAmmoCount(kind) < want then ply:SetAmmo(want, kind) got = true end
		end
	end
	if not ply:HasWeapon("weapon_bandage_sh") then ply:Give("weapon_bandage_sh") got = true end
	return got
end

local function Protect(ply, untilTime)
	ply.NWarProtect = untilTime
	ply:SetNWFloat("NWarProtect", untilTime)
	if ply.organism and not ply.organism.godmode then
		ply.organism.godmode = true
		ply.NWarGod = ply.organism
	end
end

local function Unprotect(ply)
	if ply.NWarGod then ply.NWarGod.godmode = nil end
	ply.NWarGod = nil
	if not ply.NWarProtect then return end
	ply.NWarProtect = nil
	ply:SetNWFloat("NWarProtect", 0)
end

-- attacking gives it up
hook.Add("KeyPress", "NWar_Protect", function(ply, key)
	if key == IN_ATTACK and ply.NWarProtect and not Picking() then Unprotect(ply) end
end)

-- ============================================================================
-- the round
-- ============================================================================

local function AddScore(t, n)
	SetGlobalInt("NWar_Score" .. t, GetGlobalInt("NWar_Score" .. t, 0) + n)
end
MODE.AddScore = AddScore

local function ResetStats(ply)
	ply.NWarStreak, ply.NWarKills, ply.NWarDeaths = 0, 0, 0
	ply.NWarRespawnAt, ply.NWarReady, ply.NWarDown, ply.NWarQuit = nil, nil, nil, nil
	ply.NWarLastAttacker, ply.NWarLastHit = nil, nil
	ply:SetNWInt("NWarStreak", 0)
	ply:SetNWFloat("NWarRespawn", 0)
	ply:SetNWInt("NWarNext", -1)
	ply:SetNWBool("NWarJoin", false)
end

function MODE:Intermission()
	game.CleanUpMap()
	self.Bodies = {}
	self:SetupBases()
	self:SetupTurf()
	self.TurfReset()

	local pickUntil = CurTime() + self.PickTime
	SetGlobalFloat("NWar_PickUntil", pickUntil)
	zb.START_TIME = pickUntil - 1 -- the core looks once a second
	for t = 0, 2 do SetGlobalInt("NWar_Score" .. t, 0) end

	local playing = 0
	for _, ply in player.Iterator() do
		ResetStats(ply)
		if ply:Team() == TEAM_SPECTATOR or Hidden(ply) then ply.NWarTeam = nil continue end
		if not Blocks[ply.NWarTeam] then ply.NWarTeam = SmallestTeam(ply) end

		playing = playing + 1
		ply:SetupTeam(ply.NWarTeam)
		if ply:Alive() then
			self:PlaceAtBlock(ply)
			Protect(ply, pickUntil + self.ProtectTime)
		end
	end
	SetGlobalInt("NWar_Goal", math.Clamp(playing * self.GoalPerPlayer, self.GoalMin, self.GoalMax))

	net.Start("nwar_start")
		net.WriteFloat(pickUntil)
	net.Broadcast()
end

function MODE:GiveEquipment()
	timer.Simple(0.1, function()
		if not IsNWarRound() then return end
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

function MODE:RoundStart()
	SetGlobalFloat("NWar_PickUntil", CurTime())
	hg.UpdateRoundTime(self.FightTime, CurTime(), CurTime())
	for _, ply in player.Iterator() do
		ply:Freeze(false)
		if ply:Alive() and ply.NWarTeam then Protect(ply, CurTime() + self.ProtectTime) end
	end
end

function MODE:CheckAlivePlayers()
	return zb:CheckAliveTeams(true)
end

-- players respawn, so deaths never end the round: a block at the goal does, or the round timer
-- (nil lets the round system end it on time, false would keep it going forever)
function MODE:ShouldRoundEnd()
	if Picking() then return false end
	local goal = GetGlobalInt("NWar_Goal", 0)
	if goal <= 0 then return nil end
	for t = 0, 2 do
		if GetGlobalInt("NWar_Score" .. t, 0) >= goal then return true end
	end
	if self.InOver and self.Leader() then return true end
	return nil
end

-- the block with the most points wins; two blocks level at the top = nobody does
function MODE:EndRound()
	SetGlobalFloat("NWar_PickUntil", 0)

	local winner, best = nil, 0
	for t = 0, 2 do
		local s = GetGlobalInt("NWar_Score" .. t, 0)
		if s > best then winner, best = t, s elseif s == best then winner = nil end
	end

	local rows = {}
	for _, ply in player.Iterator() do
		Unprotect(ply)
		ply.NWarRespawnAt = nil
		ply:SetNWFloat("NWarRespawn", 0)
		ply:SetNWBool("NWarJoin", false)
		if not Blocks[ply.NWarTeam] then continue end
		rows[#rows + 1] = ply
		if winner and ply.NWarTeam == winner then
			ply:GiveExp(math.random(15, 30))
			ply:GiveSkill(math.Rand(0.1, 0.15))
		end
	end
	table.sort(rows, function(a, b)
		local ak, bk = a.NWarKills or 0, b.NWarKills or 0
		if ak ~= bk then return ak > bk end
		return (a.NWarDeaths or 0) < (b.NWarDeaths or 0)
	end)

	net.Start("nwar_end")
		net.WriteUInt(winner or 3, 2)
		for t = 0, 2 do net.WriteUInt(math.Clamp(GetGlobalInt("NWar_Score" .. t, 0), 0, 4095), 12) end
		net.WriteUInt(#rows, 7)
		for _, ply in ipairs(rows) do
			net.WriteEntity(ply)
			net.WriteUInt(ply.NWarTeam, 2)
			net.WriteUInt(math.min(ply.NWarKills or 0, 1023), 10)
			net.WriteUInt(math.min(ply.NWarDeaths or 0, 1023), 10)
		end
	net.Broadcast()
end

-- another mode took over: nothing of this one stays on anybody
hook.Add("ZB_PreRoundStart", "NWar_Cleanup", function()
	for _, ply in player.Iterator() do
		Unprotect(ply)
		if ply.NWarTeam == nil and ply.NWarRespawnAt == nil then continue end
		ResetStats(ply)
		ply.NWarTeam, ply.NWarNext = nil, nil
	end
	SetGlobalFloat("NWar_PickUntil", 0)
end)

-- ============================================================================
-- coming back
-- ============================================================================

local function BackIn(ply, delay)
	ply.NWarRespawnAt = CurTime() + delay
	ply:SetNWFloat("NWarRespawn", ply.NWarRespawnAt)
end

function MODE:RespawnPlayer(ply)
	if ply.NWarNext then
		ply.NWarTeam, ply.NWarNext = ply.NWarNext, nil
		ply:SetNWInt("NWarNext", -1)
	end
	ply:SetNWBool("NWarJoin", false)
	ply.NWarDown = nil
	ply:SetTeam(ply.NWarTeam)

	-- OverrideSpawn keeps the gamemode's own spawn from choosing a team
	self.OverrideSpawn = true
	local ok, err = pcall(ply.Spawn, ply)
	self.OverrideSpawn = nil
	if not ok then ErrorNoHalt("[nwar] spawn: " .. tostring(err) .. "\n") end
	if not ply:Alive() then return false end

	ply:SetTeam(ply.NWarTeam)
	if ApplyAppearance then pcall(ApplyAppearance, ply, nil, nil, nil, true) end
	self:PlaceAtBlock(ply)
	Protect(ply, CurTime() + self.ProtectTime)

	-- spawn hooks can still move or re-dress the player
	timer.Simple(0.1, function()
		if not IsValid(ply) or not ply:Alive() or not IsNWarRound() then return end
		self:EquipPlayer(ply)
		if ply.NWarProtect then Protect(ply, ply.NWarProtect) end
	end)
	timer.Simple(1.5, function()
		if IsValid(ply) and ply:Alive() and IsNWarRound() then self:ForceBlockColor(ply) end
	end)
	return true
end

-- a few times a second: puts everyone who should be playing on a block, and brings back the dead.
-- Whatever sent them here (late join, the scoreboard, an admin, a failed spawn) ends up in it
local function Look(ply)
	local now = CurTime()
	if Hidden(ply) then ply.NWarTeam, ply.NWarNext, ply.NWarRespawnAt = nil, nil, nil return end

	local t = ply:Team()
	if t == TEAM_SPECTATOR then
		if ply.NWarTeam then
			ply.NWarTeam, ply.NWarNext, ply.NWarRespawnAt = nil, nil, nil
			ply:SetNWFloat("NWarRespawn", 0)
			ply:SetNWBool("NWarJoin", false)
			Unprotect(ply)
		end
		return
	end

	if ply.initialspawn then return end -- still being let in
	if not ply.NWarTeam then
		-- just arrived: on the smallest block already, with time to choose another
		ply.NWarTeam = SmallestTeam(ply)
		ply:SetNWInt("NWarNext", -1)
		ply:SetTeam(ply.NWarTeam)
		if not ply:Alive() then
			ply:SetNWBool("NWarJoin", not ply:IsBot())
			BackIn(ply, Picking() and 1 or ply:IsBot() and 2 or 20)
		else
			MODE:PlaceAtBlock(ply)
			MODE:EquipPlayer(ply)
		end
		return
	end
	if t ~= ply.NWarTeam then ply:SetTeam(ply.NWarTeam) end

	if ply:Alive() then
		ply.NWarRespawnAt = nil
		if ply.NWarProtect and ply.NWarProtect < now and not Picking() then Unprotect(ply) end

		local org = ply.organism
		if org and org.otrub and MODE.DownTime > 0 and zb.ROUND_STATE == 1 then
			ply.NWarDown = ply.NWarDown or now
			if now - ply.NWarDown > MODE.DownTime then
				ply.NWarDown = nil
				ply:Kill()
			end
		else
			ply.NWarDown = nil
		end
	elseif not ply.NWarRespawnAt then
		BackIn(ply, Picking() and 1 or MODE.RespawnDelay)
	elseif ply.NWarRespawnAt <= now then
		if not MODE:RespawnPlayer(ply) then BackIn(ply, 2) end
	end
end

timer.Create("NWar_Look", 0.25, 0, function()
	if zb.ROUND_STATE ~= 0 and zb.ROUND_STATE ~= 1 then return end
	if not IsNWarRound() or not MODE.BlockSpots then return end
	if zb.ROUND_STATE == 0 and not Picking() then return end
	for _, ply in player.Iterator() do Look(ply) end
end)

-- ============================================================================
-- choices from the menu
-- ============================================================================

local function Limited(ply, key, t)
	if not IsNWarRound() or zb.ROUND_STATE == 3 or (ply[key] or 0) > CurTime() then return true end
	ply[key] = CurTime() + t
end

-- on another block at once: only while picking, or for the dead
local function PutOn(ply, t)
	ply.NWarTeam, ply.NWarNext = t, nil
	ply:SetNWInt("NWarNext", -1)
	ply:SetTeam(t)
	if ply:Alive() then
		MODE:PlaceAtBlock(ply)
		MODE:SetupBlockPlayer(ply)
	end
end

local function Choose(ply, t)
	if Hidden(ply) then return end
	local now = ply.NWarTeam

	if t == 3 then
		if not now and ply:Team() == TEAM_SPECTATOR then return end
		ply.NWarQuit = true -- not a death
		if ply:Alive() then ply:Kill() end
		ply.NWarQuit = nil
		ply:SetTeam(TEAM_SPECTATOR)
		return
	end

	if t == now then
		if ply.NWarNext then
			ply.NWarNext = nil
			ply:SetNWInt("NWarNext", -1)
		end
		return
	end

	-- keep it fair: a block can't get more than one player ahead of the smallest block.
	-- A bot makes room
	local counts = TeamCounts(ply)
	if counts[t] > math.min(counts[0], counts[1], counts[2]) then
		local bot
		for _, other in player.Iterator() do
			if other:IsBot() and (other.NWarNext or other.NWarTeam) == t then bot = other break end
		end
		if not bot then
			Note(ply, "The " .. Blocks[t].name .. " block is full.", t)
			return
		end
		local to = SmallestTeam(bot)
		if to == t then to = now or (t + 1) % 3 end
		if Picking() or not bot:Alive() then PutOn(bot, to) else bot.NWarNext = to end
	end

	if not now then
		-- back from the spectators
		PutOn(ply, t)
		if not ply:Alive() then BackIn(ply, Picking() and 1 or MODE.RespawnDelay) end
	elseif Picking() or not ply:Alive() then
		PutOn(ply, t)
	else
		ply.NWarNext = t
		ply:SetNWInt("NWarNext", t)
		Note(ply, Blocks[t].name .. " block when you come back.", t)
	end
end

net.Receive("nwar_pickteam", function(len, ply)
	local t = net.ReadUInt(2)
	if Limited(ply, "NWarNextPick", 0.4) then return end
	Choose(ply, t)
end)

net.Receive("nwar_loadout", function(len, ply)
	local load = {}
	for slot, s in ipairs(MODE.LoadoutSlots) do
		local i = net.ReadUInt(5)
		load[slot] = MODE.LoadoutClass(slot, i) and i or 1
	end
	if Limited(ply, "NWarNextLoad", 0.4) then return end

	local same = ply.NWarLoad ~= nil
	for slot, i in ipairs(load) do
		if same and ply.NWarLoad[slot] ~= i then same = false end
	end
	if same then return end
	ply.NWarLoad = load

	-- in your hands at once while picking or fresh back at the block, otherwise next time
	if not ply:Alive() or not ply.NWarTeam then return end
	local org = ply.organism
	if ply.NWarProtect and not (org and org.otrub) and not IsValid(ply.FakeRagdoll) then
		MODE:EquipPlayer(ply)
	else
		Note(ply, "New loadout when you come back.", ply.NWarTeam)
	end
end)

-- done choosing: everybody done starts the round early, and a late joiner comes in at once
net.Receive("nwar_ready", function(len, ply)
	if Limited(ply, "NWarNextReady", 0.4) or not ply.NWarTeam then return end
	ply.NWarReady = true

	if ply:GetNWBool("NWarJoin", false) then
		ply:SetNWBool("NWarJoin", false)
		if ply.NWarRespawnAt then BackIn(ply, 1) end
	end

	if zb.ROUND_STATE ~= 0 or GetGlobalFloat("NWar_PickUntil", 0) - CurTime() < 4 then return end
	for _, other in ipairs(player.GetHumans()) do
		if other.NWarTeam and not other.NWarReady then return end
	end
	SetGlobalFloat("NWar_PickUntil", CurTime() + 4)
	zb.START_TIME = CurTime() + 3
end)

-- ============================================================================
-- kills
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
	if not IsValid(victim) or victim.NWarQuit then return end
	if (victim.NWarDiedAt or 0) + 0.5 > CurTime() then return end
	victim.NWarDiedAt = CurTime()

	local killer, weapon = KillerOf(victim, attacker, inflictor)
	victim.NWarLastAttacker = nil
	victim.NWarLastHit = nil

	Unprotect(victim)
	local run = victim.NWarStreak or 0
	victim.NWarStreak = 0
	victim:SetNWInt("NWarStreak", 0)
	victim:SetNWEntity("NWarKiller", killer or NULL)

	local dist = IsValid(killer) and math.Round(killer:GetPos():Distance(victim:GetPos()) * 0.01905) or 0

	if zb.ROUND_STATE == 1 and victim.NWarTeam then
		victim.NWarDeaths = (victim.NWarDeaths or 0) + 1
		if IsValid(killer) and killer.NWarTeam and killer.NWarTeam ~= victim.NWarTeam then
			killer.NWarStreak = (killer.NWarStreak or 0) + 1
			killer:SetNWInt("NWarStreak", killer.NWarStreak)
			killer.NWarKills = (killer.NWarKills or 0) + 1
			self.Killed(killer, victim, run, dist)
		end
		BackIn(victim, self.RespawnDelay)
	end

	net.Start("nwar_kill")
		net.WriteEntity(IsValid(killer) and killer or NULL)
		net.WriteEntity(victim)
		net.WriteString(IsValid(killer) and (weapon or "") or "")
		net.WriteUInt(math.min(dist, 65535), 16)
	net.Broadcast()
end

-- people keep dying for minutes: only the latest bodies stay
hook.Add("RagdollDeath", "NWar_Bodies", function(ply, rag)
	if not IsNWarRound() or not IsValid(rag) then return end
	local list = MODE.Bodies or {}
	MODE.Bodies = list
	list[#list + 1] = rag
	while #list > MODE.MaxBodies do
		local old = table.remove(list, 1)
		if IsValid(old) and not IsValid(old.ply and old.ply.FakeRagdoll == old and old.ply) then old:Remove() end
	end
end)

function MODE:CanSpawn()
end
