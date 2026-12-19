local MODE = MODE

if language and language.Add then
	language.Add("weapon_bugbait", "Poop")
	language.Add("weapon_bugbait_desc", "A warm handful of poop. Throw it at people.")
	language.Add("weapon_hg_bugbait", "Poop")
	language.Add("weapon_hg_bugbait_desc", "A warm handful of poop. Throw it at people.")
	-- The stock HL2 SWEP's PrintName is "#HL2_Bugbait"; renaming only the
	-- class key left "Bugbait" in the pickup prompt and weapon selector.
	language.Add("HL2_Bugbait", "Poop")
	language.Add("HL2_Bugbait_desc", "A warm handful of poop. Throw it at people.")
end

-- Both the HL2 bugbait and Z-City's poop SWEP can be used as the Indian War
-- "Poop" weapon. Rename them before the loadout is built so the weapon
-- selector, pickup prompt and death notices never show Bugbait.
local function RenamePoopWeapons()
	for _, class in ipairs({ "weapon_bugbait", "weapon_hg_bugbait" }) do
		local wep = weapons.GetStored(class)
		if wep then
			wep.PrintName = "Poop"
			wep.Instructions = "A warm handful of poop. Throw it at people."
			wep.Category = "Weapons - Other"
			-- Poop must never steal the active slot from the promised melee.
			wep.AutoSwitchTo = false
			wep.AutoSwitchFrom = false
			wep.Weight = 0
		end
	end
end
RenamePoopWeapons()
timer.Simple(0, RenamePoopWeapons)

local MELEE = {
	"weapon_chair_leg",
	"weapon_hg_bottle",
	"weapon_brick",
	"weapon_hg_cinderblock",
	"weapon_hg_metalpot",
	"weapon_table_leg",
	"weapon_leadpipe",
	"weapon_hg_cuestick",
	"weapon_hg_cleaver",
	"weapon_hg_shovel",
}

local MEDICINE = {
	{ "weapon_fentanyl", 0.35 },
	{ "weapon_mannitol", 0.35 },
	{ "weapon_morphine", 0.35 },
	{ "weapon_naloxone", 0.35 },
	{ "weapon_heroin", 0.35 },
}

resource.AddSingleFile("sound/indianwar/indian_war.mp3")
for i = 1, 10 do
	resource.AddSingleFile("sound/indianwar/phrases/indian_phrase_" .. i .. ".mp3")
end

local function StripCombat(ply)
	if not IsValid(ply) or not ply:Alive() then return end
	ply:StripWeapons()
	ply:RemoveAllAmmo()
	ply:SetArmor(0)
	ply.armors = {}
	if ply.SyncArmor then pcall(ply.SyncArmor, ply) end
	ply:SetHealth(math.max(ply:Health(), 100))

	-- Drop deathmatch inventory equipment flags (sling, holster, etc.) so the
	-- Indian round really starts with only its own loadout.
	local inv = ply:GetNetVar("Inventory")
	if istable(inv) then
		inv["Weapons"] = {}
		ply:SetNetVar("Inventory", inv)
	end
end

local function HasPoopWeapon(ply)
	return IsValid(ply:GetWeapon("weapon_hg_bugbait")) or IsValid(ply:GetWeapon("weapon_bugbait"))
end

local function SelectIndianMelee(ply)
	if not IsValid(ply) or not ply:Alive() then return false end

	local class = ply.IndianWarMeleeClass
	if not class then return false end

	local melee = ply:GetWeapon(class)
	if not IsValid(melee) then return false end

	if ply:GetActiveWeapon() == melee then return true end

	-- SelectWeapon can be swallowed while another weapon is deploying (Poop
	-- used to be given last and stole the active slot). SetActiveWeapon is the
	-- hard fallback that puts the promised melee in the player's hands.
	ply:SelectWeapon(class)
	if ply:GetActiveWeapon() ~= melee then
		ply:SetActiveWeapon(melee)
	end

	return ply:GetActiveWeapon() == melee
end

local function ScheduleIndianMelee(ply, loadoutKey, spawnToken)
	for _, delay in ipairs({ 0, 0.1, 0.3, 0.65 }) do
		timer.Simple(delay, function()
			if not IsValid(ply) or not ply:Alive() then return end
			if ply.IndianWarLoadoutKey ~= loadoutKey then return end
			if spawnToken ~= nil and ply.IndianWarSpawnToken ~= spawnToken then return end
			SelectIndianMelee(ply)
		end)
	end
end

local function GiveLoadout(ply, spawnToken)
	if not IsValid(ply) or not ply:Alive() or ply:Team() == TEAM_SPECTATOR then return end

	spawnToken = spawnToken or ply.IndianWarSpawnToken or 0
	local loadoutKey = tostring(MODE.LoadoutSerial or 0) .. ":" .. tostring(spawnToken)

	-- Spawn() and RoundStart fire right next to each other. The old delayed
	-- PlayerSpawn pass gave a second full loadout and re-rolled the melee,
	-- which looked exactly like the round starting twice. Reuse the loadout
	-- that was already applied to this life and only make sure the melee is
	-- still in hand.
	local currentMelee = ply.IndianWarMeleeClass
	if ply.IndianWarLoadoutKey == loadoutKey
		and currentMelee and IsValid(ply:GetWeapon(currentMelee))
		and HasPoopWeapon(ply) then
		SelectIndianMelee(ply)
		ScheduleIndianMelee(ply, loadoutKey, spawnToken)
		return
	end

	StripCombat(ply)

	-- The Indian class applies a normal Z-City appearance (zcity male model,
	-- clothes, facemap and bodygroups) with the Indian name/model mapping.
	-- Do not override it with the Half-Life NPC arms/humans models here:
	-- those are not player models and showed up T-posed with default clothes.
	-- Keep HG_IndianName/Gender/Model between respawns and fake-exits: the
	-- appearance is supposed to survive deaths and getups, and rerolling it
	-- here made players change identity after every fake.
	if ply.PlayerClassName ~= "indian" and ply.SetPlayerClass then
		pcall(ply.SetPlayerClass, ply, "indian")
	end
	if hg and hg.ApplyIndianAppearance then
		pcall(hg.ApplyIndianAppearance, ply)
	else
		ply:SetModel("models/zcity/m/male_01.mdl")
		ply:SetNWString("PlayerName", "poopjeet raaj ambatakum")
	end

	local hands = ply:Give("weapon_hands_sh")
	if IsValid(hands) then ply:SetActiveWeapon(hands) end

	-- Spawn with exactly one random melee from the Indian War loot pool. It is
	-- selected into the player's hands at the end of this function; the old
	-- world pickup loop that dropped spare melees on the floor is gone.
	local availableMelee = {}
	for _, class in ipairs(MELEE) do
		if weapons.GetStored(class) then availableMelee[#availableMelee + 1] = class end
	end
	local meleeClass
	if #availableMelee > 0 then
		meleeClass = availableMelee[math.random(#availableMelee)]
	else
		meleeClass = MELEE[math.random(#MELEE)] or "weapon_hands_sh"
	end
	local melee = ply:Give(meleeClass)
	if not IsValid(melee) and meleeClass ~= "weapon_hands_sh" then
		-- A class can still be registered by the engine even when GetStored was
		-- empty during an early spawn; try the rest of the pool before falling
		-- back to bare hands.
		for _, class in ipairs(MELEE) do
			if class ~= meleeClass then
				melee = ply:Give(class)
				if IsValid(melee) then
					meleeClass = class
					break
				end
			end
		end
	end
	if not IsValid(melee) then
		meleeClass = "weapon_hands_sh"
		melee = ply:GetWeapon(meleeClass) or ply:Give(meleeClass)
	end
	ply.IndianWarMeleeClass = meleeClass
	ply.IndianWarLoadoutKey = loadoutKey

	-- Medicine is rolled independently per item. A bad run must not leave the
	-- player with zero drugs: if every roll missed, hand out one random item.
	local gaveMedicine = false
	for _, med in ipairs(MEDICINE) do
		if math.random() < med[2] then
			local wep = ply:Give(med[1])
			if IsValid(wep) then
				gaveMedicine = true
				-- sh_utility's "pickupHuy" WeaponEquip hook force-selects every
				-- newly equipped weapon two ticks later; this flag opts out.
				wep.DontEquipInstantly = true
			end
		end
	end
	if not gaveMedicine then
		local wep = ply:Give(MEDICINE[math.random(#MEDICINE)][1])
		if IsValid(wep) then wep.DontEquipInstantly = true end
	end

	-- Poop is Z-City's own poop SWEP when it is available. The stock HL2
	-- bugbait is only a fallback, so the old Bugbait class name never appears
	-- in an Indian War loadout.
	RenamePoopWeapons()
	local poop = ply:Give("weapon_hg_bugbait")
	if not IsValid(poop) then
		poop = ply:Give("weapon_bugbait")
	end
	if IsValid(poop) then
		-- These are read from the entity table by the engine's switch logic.
		poop.AutoSwitchTo = false
		poop.AutoSwitchFrom = false
		poop.Weight = 0
		-- The real reason poop ended up in hand: "pickupHuy" (sh_utility)
		-- selects and deploys every equipped weapon two ticks after Give, and
		-- the poop is given last. AutoSwitchTo does not affect that hook.
		poop.DontEquipInstantly = true
	end

	if IsValid(melee) then
		ply:SelectWeapon(meleeClass)
	else
		ply:SelectWeapon("weapon_hands_sh")
	end
	ScheduleIndianMelee(ply, loadoutKey, spawnToken)

	ply:SetNetVar("CurPluv", "pluvboss")
	zb.GiveRole(ply, "Indian", Color(145, 95, 45))
end

local function SpawnWorldProps()
	local positions = {}
	for _, ply in ipairs(player.GetAll()) do
		if ply:Alive() then positions[#positions + 1] = ply:GetPos() end
	end
	if #positions == 0 then return end

	-- Indian War deliberately hands the melee to the player instead of
	-- spawning spare chair/table legs on the ground.
	if scripted_ents.GetStored("gtav_wolfsbane") then
		for i = 1, 2 do
			local base = positions[math.random(#positions)]
			local bike = ents.Create("gtav_wolfsbane")
			if IsValid(bike) then
				bike:SetPos(base + Vector(math.Rand(-160, 160), math.Rand(-160, 160), 24))
				bike:SetAngles(Angle(0, math.random(-180, 180), 0))
				local ok = pcall(function() bike:Spawn() end)
				if not ok and IsValid(bike) then bike:Remove() end
			end
		end
	end
end

util.AddNetworkString("dm_start")
util.AddNetworkString("HG_IndianWarStart")
util.AddNetworkString("HG_IndianWarRequestZone")

-- Indian War overrides RoundStart, so make sure the inherited deathmatch zone
-- data exists even if the base Intermission pass did not run for some reason.
local function EnsureZone()
	local positions = {}
	for _, ply in ipairs(player.GetAll()) do
		if ply:Team() ~= TEAM_SPECTATOR then
			positions[#positions + 1] = ply:GetPos()
		end
	end

	if #positions == 0 then
		for _, ent in ipairs(ents.FindByClass("info_player_start")) do
			positions[#positions + 1] = ent:GetPos()
		end
	end

	if #positions == 0 then return end

	local center = Vector(0, 0, 0)
	for _, pos in ipairs(positions) do center:Add(pos) end
	center:Div(#positions)

	local dist = 0
	for _, pos in ipairs(positions) do
		dist = math.max(dist, pos:Distance(center))
	end

	zonepoint = center
	zonedistance = dist

	-- Always broadcast this, even if Intermission already set the globals.
	-- That is what gives joining clients ZonePos for the visible boundary.
	net.Start("dm_start")
		net.WriteVector(zonepoint)
		net.WriteFloat(zonedistance)
	net.Broadcast()
end

local function SendZone(ply)
	if not IsValid(ply) or not zonepoint or not zonedistance then return end

	net.Start("dm_start")
		net.WriteVector(zonepoint)
		net.WriteFloat(zonedistance)
	net.Send(ply)
end

-- The client asks for the zone if it missed the RoundStart broadcast (or was
-- still loading when it happened). Without this a late joiner/reconnect could
-- have a working poison boundary server-side but no visible sphere.
net.Receive("HG_IndianWarRequestZone", function(_, ply)
	if not IsValid(ply) then return end
	local round = CurrentRound()
	if round and round.name == "indian_war" then SendZone(ply) end
end)

-- A client that joins after RoundStart missed the initial broadcast and
-- therefore had no ZonePos, so the death zone appeared not to exist.
hook.Add("PlayerInitialSpawn", "HG_IndianWarSendZone", function(ply)
	timer.Simple(1, function()
		if not IsValid(ply) then return end
		local round = CurrentRound()
		if round and round.name == "indian_war" then SendZone(ply) end
	end)
end)

-- DM's Intermission applies a random Z-City appearance and computes the zone.
-- Indian War still needs the zone, but must put the Indian class/appearance
-- back afterwards so players never spend the round looking like deathmatch
-- fighters.
function MODE:Intermission()
	if self.BaseClass and self.BaseClass.Intermission then
		self.BaseClass.Intermission(self)
	end

	for _, ply in ipairs(player.GetAll()) do
		if ply:Team() == TEAM_SPECTATOR then continue end
		if ply.SetPlayerClass then pcall(ply.SetPlayerClass, ply, "indian") end
		if hg and hg.ApplyIndianAppearance then pcall(hg.ApplyIndianAppearance, ply) end
	end
end

local poisonState = {}
local POISON_TIME = 10

local function ClearPoison(ply)
	local state = poisonState[ply]
	if not state then return end
	poisonState[ply] = nil

	if not IsValid(ply) then return end
	if ply.SetNetVar then ply:SetNetVar("vomiting", 0) end

	local org = ply.organism
	if org and org.indianWarSeizureUntil then
		-- Restore whatever stun the player had before the zone, instead of
		-- leaving them stunned after they step back inside.
		org.stun = org.indianWarOldStun or 0
		org.indianWarSeizureUntil = nil
		org.indianWarOldStun = nil
	end
end

local function ClearAllPoison()
	if next(poisonState) == nil then return end

	-- Collect first: ClearPoison removes entries from poisonState while it
	-- runs, which is not safe directly inside a pairs() loop.
	local players = {}
	for ply in pairs(poisonState) do players[#players + 1] = ply end
	for _, ply in ipairs(players) do ClearPoison(ply) end
	poisonState = {}
end

function MODE:RoundStart()
	-- The round system can reach a mode's RoundStart through more than one
	-- path (round start plus a late RoundInfo/spawn pass). Re-running it
	-- stacked loadouts, reset the intro/music and made the round look like it
	-- started twice. One RoundStart per zb.ROUND_BEGIN is enough.
	local roundToken = zb and zb.ROUND_BEGIN
	if roundToken ~= nil and self.RoundStartToken == roundToken then return end
	self.RoundStartToken = roundToken

	-- A new serial invalidates loadouts from the intermission/fake pass while
	-- still letting the normal PlayerSpawn path reuse a loadout it already
	-- applied to the same life.
	self.LoadoutSerial = (self.LoadoutSerial or 0) + 1

	EnsureZone()

	-- The zone is harmless during the round intro. Anchor the poison window
	-- to this RoundStart instead of reading zb.ROUND_BEGIN inside Think: if
	-- that global is ever missing, the old check evaluated to
	-- CurTime() + 6 > CurTime() and blocked the zone forever.
	MODE.ZoneActiveAt = CurTime() + (MODE.DefaultRoundStartTime or 6)
	ClearAllPoison()

	-- Indian War is a team-free deathmatch; keep a per-round personal kill
	-- tally for the persistent HUD counter.
	for _, ply in ipairs(player.GetAll()) do
		if ply:Team() ~= TEAM_SPECTATOR then
			ply.IndianWarKills = 0
			ply:SetNWInt("IndianWarKills", 0)
			ply.HG_LastAttacker = nil
			ply.HG_NoKillCredit = nil
		end
	end

	net.Start("HG_IndianWarStart")
	net.Broadcast()

	for _, ply in ipairs(player.GetAll()) do
		if ply:Team() == TEAM_SPECTATOR or not ply:Alive() then continue end
		ply.IndianWarSpawnToken = ply.IndianWarSpawnToken or 0
		local ok, err = pcall(GiveLoadout, ply, ply.IndianWarSpawnToken)
		if not ok then
			ErrorNoHalt("[indian_war] RoundStart loadout failed: " .. tostring(err) .. "\n")
		end
	end

	SpawnWorldProps()
end

local function ResolveKiller(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end

	-- A fake/downed player's ragdoll is the damage target. Its real owner is
	-- the player, not the ragdoll entity itself.
	if hg and hg.RagdollOwner then
		local owner = hg.RagdollOwner(ent)
		if IsValid(owner) and owner:IsPlayer() then return owner end
	end

	local owner = ent.ply
	if IsValid(owner) and owner:IsPlayer() then return owner end

	if ent.GetNWEntity then
		owner = ent:GetNWEntity("ply")
		if IsValid(owner) and owner:IsPlayer() then return owner end
	end

	if ent.GetOwner then
		owner = ent:GetOwner()
		if IsValid(owner) and owner:IsPlayer() then return owner end
	end
end

-- The custom damage system sometimes kills a downed player with a bare
-- ply:Kill() (no attacker argument), so PlayerDeath alone reported every kill
-- as a world death. Remember the last player who damaged the victim.
hook.Add("EntityTakeDamage", "HG_IndianWarLastAttacker", function(target, dmginfo)
	if not IsValid(target) or not dmginfo then return end
	local round = CurrentRound and CurrentRound()
	if not round or round.name ~= "indian_war" then return end

	local victim = target:IsPlayer() and target or ResolveKiller(target)
	if not IsValid(victim) or not victim:IsPlayer() then return end

	local killer = ResolveKiller(dmginfo:GetAttacker())
	if IsValid(killer) and killer:IsPlayer() and killer ~= victim then
		victim.HG_LastAttacker = killer
		victim.HG_LastAttackerTime = CurTime()
	end
end)

-- Personal kill tally for the Indian War HUD. Only players killed by a player
-- count, and suicides/world deaths are ignored.
hook.Add("PlayerDeath", "HG_IndianWarKills", function(victim, inflictor, attacker)
	local round = CurrentRound and CurrentRound()
	if not round or round.name ~= "indian_war" then return end

	ClearPoison(victim)
	if victim.HG_NoKillCredit then
		victim.HG_NoKillCredit = nil
		victim.HG_LastAttacker = nil
		return
	end

	local killer = ResolveKiller(attacker)
	if not IsValid(killer) then killer = ResolveKiller(inflictor) end

	if not IsValid(killer) or not killer:IsPlayer() or killer == victim then
		local last = victim.HG_LastAttacker
		if IsValid(last) and last:IsPlayer() and last ~= victim
			and (victim.HG_LastAttackerTime or 0) + 15 >= CurTime() then
			killer = last
		end
	end

	if not IsValid(killer) or not killer:IsPlayer() or killer == victim then return end

	killer.IndianWarKills = (killer.IndianWarKills or 0) + 1
	killer:SetNWInt("IndianWarKills", killer.IndianWarKills)
end)

hook.Add("Should Fake Up", "HG_IndianWarSeizure", function(ply)
	if not IsValid(ply) or not ply.organism then return end
	if (ply.organism.indianWarSeizureUntil or 0) > CurTime() then
		return false
	end
end)

hook.Add("PlayerInitialSpawn", "HG_IndianWarKillsInit", function(ply)
	ply.IndianWarKills = 0
	ply:SetNWInt("IndianWarKills", 0)
	ply.HG_LastAttacker = nil
	ply.HG_NoKillCredit = nil
end)

-- The normal deathmatch zone only disables/stuns players outside it. Indian
-- War makes the boundary lethal: scream + vomiting + a real tonic-clonic
-- seizure, then the player's head bursts exactly ten seconds after they first
-- step outside.
local function ForceSeizure(rag)
	if not IsValid(rag) then return end

	local count = rag:GetPhysicsObjectCount()
	if not count or count < 1 then return end

	-- Alternating whole-body flops instead of pure random jitter. The body
	-- arches one way, then the other, like a fish out of water. This is only
	-- used by Indian War's zone seizure.
	local t = CurTime()
	local flip = (math.floor(t * 7) % 2 == 0) and 1 or -1

	for i = 0, count - 1 do
		local phys = rag:GetPhysicsObjectNum(i)
		if IsValid(phys) then
			phys:Wake()

			local pelvis = (i == 0)
			local head = (i == 10)
			local force = Vector(
				math.Rand(100, 240) * flip,
				math.Rand(-190, 190),
				math.Rand(70, 220) + (pelvis and 130 or 0)
			)
			if head then
				force = force * 0.72
			end

			phys:ApplyForceCenter(force)
			phys:AddAngleVelocity(Vector(
				math.Rand(-320, 320),
				math.Rand(-320, 320),
				math.Rand(-280, 280)
			))
		end
	end
end

local function BeginPoison(ply, now)
	poisonState[ply] = {
		start = now,
		nextSeizure = now,
		nextVomit = now + math.Rand(3.5, 5),
		nextFake = now,
	}

	local org = ply.organism
	if org then
		org.pain = math.max(org.pain or 0, 70)

		-- A seizure is not just force jitter: stun the player for the whole
		-- countdown. The stun makes CanControlFake reject fake control, which
		-- is what lets the convulsion forces actually move the ragdoll.
		-- Remember the previous stun so stepping back inside the zone does not
		-- leave an unrelated stun behind.
		org.indianWarOldStun = org.stun or 0
		org.stun = math.max(org.stun or 0, now + POISON_TIME)
		org.indianWarSeizureUntil = now + POISON_TIME
	end

	-- StunPlayer also fake-ragdolls the player if they are still standing;
	-- this is the same route the normal guilt seizure uses.
	if hg.StunPlayer then pcall(hg.StunPlayer, ply, POISON_TIME) end

	ply:SetNetVar("vomiting", now + POISON_TIME)
	ply:EmitSound("npc/stalker/stalker_scream1.wav", 90, math.random(95, 110), 1, CHAN_VOICE)
	ply:Notify("Bradarr...", 0, "indian_zone_" .. math.floor(now), 0, nil, Color(205, 225, 120))

	-- Close the getup/wound systems that would otherwise fight the seizure.
	if hook and hook.Run then hook.Run("HG_SeizureStart", ply) end

	if hg.organism and hg.organism.Vomit then
		pcall(hg.organism.Vomit, ply)
	end

	-- hg.organism.Vomit only marks the player as vomiting for 1.5 seconds.
	-- The poison seizure lasts the full ten-second countdown, so overwrite
	-- that short timer again.
	ply:SetNetVar("vomiting", now + POISON_TIME)

	-- Get them on the ground immediately so the seizure has a ragdoll to act
	-- on. The old code waited 0.8s, which meant a standing player took no
	-- visible seizure at all until they were already faking.
	if hg.Fake and not IsValid(ply.FakeRagdoll)
		and not IsValid(ply.GetupAnim) and not ply.GetupRaising then
		pcall(hg.Fake, ply, nil, nil, true)
	end

	timer.Simple(0.05, function()
		if not IsValid(ply) or not poisonState[ply] then return end
		local character = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply) or ply
		ForceSeizure(character)
	end)
end

hook.Add("PlayerSpawn", "HG_IndianWarEarlyClass", function(ply)
	local round = CurrentRound()
	if not round or round.name ~= "indian_war" then return end
	if ply:Team() == TEAM_SPECTATOR then return end

	-- Run before the deferred default-appearance pass so it sees the Indian
	-- class and refuses to overwrite the model/name with a random citizen.
	if ply.PlayerClassName ~= "indian" then
		pcall(ply.SetPlayerClass, ply, "indian")
	end
end)

hook.Add("PlayerSpawn", "HG_IndianWarRespawn", function(ply)
	if ply.hg_fake_exiting then return end

	local round = CurrentRound()
	if not round or round.name ~= "indian_war" then return end
	if ply:Team() == TEAM_SPECTATOR then return end

	ClearPoison(ply)
	ply.HG_LastAttacker = nil
	ply.HG_NoKillCredit = nil

	-- Every real spawn gets a new token. The melee/loadout timers carry this
	-- token so a timer from an older life can never strip or re-roll a newer
	-- spawn.
	ply.IndianWarSpawnToken = (ply.IndianWarSpawnToken or 0) + 1
	local spawnToken = ply.IndianWarSpawnToken

	timer.Simple(0.25, function()
		local current = CurrentRound()
		if not current or current.name ~= "indian_war" then return end
		if not IsValid(ply) or not ply:Alive() or ply.hg_fake_exiting then return end
		if ply.IndianWarSpawnToken ~= spawnToken then return end

		-- RoundStart owns the loadout during the intermission spawn. Giving a
		-- second loadout here (and then a third at RoundStart) is what made the
		-- round look like it started twice and re-rolled the melee.
		if zb.ROUND_STATE ~= 1 then return end

		local ok, err = pcall(GiveLoadout, ply, spawnToken)
		if not ok then
			ErrorNoHalt("[indian_war] respawn loadout failed: " .. tostring(err) .. "\n")
		end
	end)
end)

-- Spawn() during fake-exit can reset the playermodel/submaterials. Apply the
-- Indian identity several times so no late default-appearance timer wins.
local function ApplyIndianClass(ply)
	if not IsValid(ply) then return end
	if ply.PlayerClassName ~= "indian" and ply.SetPlayerClass then
		pcall(ply.SetPlayerClass, ply, "indian")
	end
	if hg and hg.ApplyIndianAppearance then
		pcall(hg.ApplyIndianAppearance, ply)
	end
end

local function RestoreIndianLook(ply)
	if not IsValid(ply) then return end

	local token = (ply.HG_IndianRestoreToken or 0) + 1
	ply.HG_IndianRestoreToken = token

	for _, delay in ipairs({ 0.1, 0.4, 0.9, 1.8 }) do
		timer.Simple(delay, function()
			if ply.HG_IndianRestoreToken ~= token then return end

			local round = CurrentRound()
			if not round or round.name ~= "indian_war" then return end
			if not IsValid(ply) or not ply:Alive() then return end

			ApplyIndianClass(ply)
		end)
	end
end

hook.Add("Fake Up", "HG_IndianWarKeepLook", function(ply)
	RestoreIndianLook(ply)
end)
hook.Add("Player Getup", "HG_IndianWarKeepLook", function(ply)
	RestoreIndianLook(ply)
end)
hook.Add("HG_OnWakeOtrub", "HG_IndianWarKeepLook", function(ply)
	RestoreIndianLook(ply)
end)

hook.Add("PlayerDisconnected", "HG_IndianWarPoisonClear", function(ply)
	ClearPoison(ply)
end)

hook.Add("Think", "HG_IndianWarZone", function()
	local round = CurrentRound()
	if not round or round.name ~= "indian_war"
		or (zb.ROUND_STATE and zb.ROUND_STATE ~= 1) then
		ClearAllPoison()
		return
	end

	local nozone = GetConVar("deathmatch_nozone")
	if nozone and nozone:GetBool() then
		ClearAllPoison()
		return
	end

	if not zonepoint or not zonedistance then return end

	local now = CurTime()
	local startAt = MODE.ZoneActiveAt
	if not startAt then
		-- No RoundStart timestamp (e.g. a reload mid-round). Do not block the
		-- zone forever; start it immediately instead.
		startAt = (zb.ROUND_BEGIN or zb.ROUND_START or now) + (MODE.DefaultRoundStartTime or 6)
		MODE.ZoneActiveAt = startAt
	end
	if now < startAt then return end

	local ok, radius = pcall(MODE.GetZoneRadius, MODE)
	if not ok or not radius or radius ~= radius or radius <= 0 or radius > 10000000 then
		radius = (zonedistance or 0) + 2048
	end
	local radiusSqr = radius * radius

	for _, ply in ipairs(player.GetAll()) do
		if not IsValid(ply) or not ply:Alive() or ply:Team() == TEAM_SPECTATOR then
			ClearPoison(ply)
			continue
		end

		if ply:GetPos():DistToSqr(zonepoint) <= radiusSqr then
			ClearPoison(ply)
			continue
		end

		local state = poisonState[ply]
		if not state then
			BeginPoison(ply, now)
			state = poisonState[ply]
		end
		if not state then continue end

		-- Keep the seizure stun alive for the entire countdown. Other systems
		-- (the karma seizure, tasers, pain stuns) can write a shorter stun
		-- while we are inside the zone, which would hand fake control back to
		-- the player and cancel the convulsion.
		local org = ply.organism
		if org and org.indianWarSeizureUntil then
			org.stun = math.max(org.stun or 0, now + 1.5)
		end

		local character = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply) or ply
		if not IsValid(character) then character = ply end

		if now >= state.nextSeizure then
			state.nextSeizure = now + math.Rand(0.05, 0.10)
			ForceSeizure(character)
		end

		if now >= state.nextVomit and now < state.start + POISON_TIME - 1 then
			state.nextVomit = now + math.Rand(3.5, 5)
			if hg.organism and hg.organism.Vomit then
				pcall(hg.organism.Vomit, ply)
				ply:SetNetVar("vomiting", state.start + POISON_TIME)
			end
		end

		if now >= state.nextFake and not IsValid(ply.FakeRagdoll)
			and not IsValid(ply.GetupAnim) and not ply.GetupRaising then
			state.nextFake = now + 1.25
			if hg.Fake then pcall(hg.Fake, ply, nil, nil, true) end
		end

		if now >= state.start + POISON_TIME then
			ClearPoison(ply)
			ply.HG_NoKillCredit = true
			ply.HG_LastAttacker = nil

			local target = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply) or ply
			if IsValid(target) and hg.ExplodeHead then
				hg.ExplodeHead(target, VectorRand(-20, 20) + Vector(0, 0, 30))
			end
		end
	end
end)

print("[indian_war] loadout/poop/roundstart/seizure v3 loaded")
