local MODE = MODE

-- the tracks live in the "fractured sound content" addon; also offered for fastdl
if resource and resource.AddFile then
	resource.AddFile("sound/fractured/hideandseek.mp3")
	resource.AddFile("sound/fractured/hns_ongoing.mp3")
	resource.AddFile("sound/fractured/hns_pursuit.mp3")
	resource.AddFile("sound/fractured/hns_ending.ogg")
end

util.AddNetworkString("hns_start")    -- s->c: role, hide time
util.AddNetworkString("hns_released") -- s->c: the seekers are in
util.AddNetworkString("hns_end")      -- s->c: winner (0 seekers, 1 hiders, 3 nobody) + roster
util.AddNetworkString("hns_melee")    -- c->s: seeker melee choice
util.AddNetworkString("hns_ping")     -- s->c: hider positions, for everyone
util.AddNetworkString("hns_pursuit")  -- s->c: a seeker is on you (true) / you got away (false)
util.AddNetworkString("hns_popup")    -- s->c: someone died (kind, name, killer)

local hidetime = CreateConVar("hg_hns_hidetime", "60", FCVAR_ARCHIVE + FCVAR_NOTIFY, "Hide and Seek: seconds the hiders get before the seekers spawn", 10, 300)

local ROLE_HIDER, ROLE_SEEKER, ROLE_LEAD = MODE.HNS_ROLE_HIDER, MODE.HNS_ROLE_SEEKER, MODE.HNS_ROLE_LEAD
local MASKS = { "mask1", "mask3" } -- ballistic mask, welding helmet (no gas mask)
local SEEKER_MEDS = { "weapon_bandage_sh", "weapon_painkillers", "weapon_tourniquet" }

local POPUP_HIDER, POPUP_SEEKER = 1, 2

local OwnerOf = MODE.HNSOwnerOf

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
	{0.7, "weapon_fentanyl"}, {0.6, "weapon_heroin"}, {0.8, "weapon_ketamine"}, {0.6, "weapon_thebaine"}, {0.6, "weapon_oxymorphone"}, {0.7, "weapon_naloxone"},
	{2, "weapon_tzp"},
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

-- true once the seekers have been let out (ReleaseSeekers), and for the rest of the round.
-- Never by the clock alone: the round check can run in the very tick the time is up, before
-- they are spawned. It found every seeker dead then, and the hiders won on the spot
local function Released()
	return MODE.HNSReleasedFlag == true
end

local function NameOf(ply)
	if not IsValid(ply) then return "" end
	local n = ply.GetPlayerName and ply:GetPlayerName() or ""
	return n ~= "" and n or ply:Nick()
end

local function Unfreeze(ply)
	if ply.hnsFrozen then
		ply.hnsFrozen = nil
		if IsValid(ply) then ply:Freeze(false) end
	end
end

local function EndPursuit(ply, send)
	if not ply.hnsPursuer then return end
	ply.hnsPursuer, ply.hnsPursuitSeen = nil, nil
	if send and IsValid(ply) then
		net.Start("hns_pursuit")
			net.WriteBool(false)
		net.Send(ply)
	end
end

local function Reset()
	timer.Remove("HNS_ReleaseSeekers")
	timer.Remove("HNS_Ping")
	timer.Remove("HNS_PingClock")
	MODE.HNSReleaseAt = nil
	MODE.HNSReleasedFlag = nil
	MODE.HNSOutAt = nil
	MODE.HNSRoundStartAt = nil
	MODE.HNSPingUntil = nil
	MODE.HNSNextPing = nil
	SetGlobalFloat("hns_release_at", 0)
	SetGlobalFloat("hns_next_ping", 0)
	for _, ply in player.Iterator() do
		Unfreeze(ply)
		ply.hnsPursuer, ply.hnsPursuitSeen = nil, nil
	end
	if MODE.StopCine then MODE:StopCine() end
end

-- team clothes: red formal wear for the seekers, blue plaid or stripes for the
-- hiders, over whatever character, face and accessories they picked. Same
-- result as the appearance system would give, so the ragdoll keeps it too.
local function Outfit(ply, col)
	local AP = hg.Appearance
	local cur = ply.CurAppearance
	if not AP or not AP.ForceApplyAppearance or not istable(cur) or not istable(cur.AClothes) or not cur.AColor then return end
	if ply.PlayerClassName == "homer" or ply.PlayerClassName == "bart" then return end
	local def = AP.PlayerModels[1][cur.AModel] or AP.PlayerModels[2][cur.AModel]
	if not istable(def) or string.lower(def.mdl or "") ~= string.lower(ply:GetModel() or "") then return end -- not a character with these clothes
	local style = "formal"
	if not ply.hnsSeeker then
		ply.hnsStyle = ply.hnsStyle or (math.random(2) == 1 and "plaid" or "striped")
		style = ply.hnsStyle
	end
	local c = cur.AClothes
	if c.main == style and c.pants == style and c.boots == style and cur.hnsWorn == ply:GetModel() then return end
	local look = table.Copy(cur)
	look.AClothes = { main = style, pants = style, boots = style }
	look.AColor = Color(col.r, col.g, col.b)
	hg.Cloth.Team(look, col)
	look.hnsWorn = ply:GetModel()
	AP.ForceApplyAppearance(ply, look, true)
end

-- the clothes take the player colour (kept on their ragdoll too)
local function Dress(ply, col)
	if not IsValid(ply) then return end
	local ok, err = pcall(Outfit, ply, col)
	if not ok then ErrorNoHalt("[hideandseek] clothes failed: " .. tostring(err) .. "\n") end
	local vec = Vector(col.r / 255, col.g / 255, col.b / 255)
	ply:SetPlayerColor(vec)
	ply:SetNWVector("PlayerColor", vec)
	if ply.CurAppearance then ply.CurAppearance.AColor = Color(col.r, col.g, col.b) end
end

local function DressLater(ply, col)
	Dress(ply, col)
	-- the appearance can be put back on just after a spawn: dress again
	timer.Simple(0.3, function() if IsValid(ply) and ply:Alive() then Dress(ply, col) end end)
	timer.Simple(1.2, function() if IsValid(ply) and ply:Alive() then Dress(ply, col) end end)
end

local function SetupHider(ply)
	MODE.HNSPlace(ply, MODE.HNS_CINE_HIDER)
	ply:SetSuppressPickupNotices(true)
	if not ply:HasWeapon("weapon_hands_sh") then ply:Give("weapon_hands_sh") end
	ply:SetSuppressPickupNotices(false)
	DressLater(ply, MODE.HNS_COL_HIDER)
end

function MODE:CanLaunch()
	local n = 0
	for _, ply in player.Iterator() do
		if ply:Team() ~= TEAM_SPECTATOR then n = n + 1 end
	end
	return n >= 2
end

-- ============================================================================
-- Waiting seekers can't spectate (the server ignores their spectate keys and
-- keeps their camera on themselves); once released, a dead seeker spectates
-- like anyone else
-- ============================================================================

local function Waiting(ply)
	return ply.hnsSeeker and not Released() and (MODE.HNSActive() or zb.ROUND_STATE == 0)
end

local function WrapSpectate()
	local recv = net.Receivers and net.Receivers["zb_choosespecply"]
	if not recv or recv == MODE.HNSSpecWrapper then return end
	local orig = recv
	MODE.HNSSpecWrapper = function(len, ply, ...)
		local round = CurrentRound and CurrentRound()
		if IsValid(ply) and round and round.name == "hideandseek" and Waiting(ply) then return end
		return orig(len, ply, ...)
	end
	net.Receivers["zb_choosespecply"] = MODE.HNSSpecWrapper
end

-- ============================================================================
-- No team damage. Every EntityTakeDamage hook (homigrad's organism damage,
-- explosives, burns...) is wrapped so a hit between two seekers or two hiders
-- is zeroed whichever hook would run first.
-- ============================================================================

local function SameSide(a, b)
	if a.hnsSeeker and b.hnsSeeker then return true end
	if not a.hnsSeeker and not b.hnsSeeker and a:Team() == 1 and b:Team() == 1 then return true end
	return false
end

local function TeamBlocked(ent, dmg)
	if not MODE.HNSActive() or not dmg then return false end
	local victim = OwnerOf(ent)
	if not IsValid(victim) or not victim:IsPlayer() then return false end
	if (victim.hnsCineUntil or 0) > CurTime() then return true end -- held still by the camera intro
	if (victim.hnsSlamUntil or 0) > CurTime() then return true end -- in a floor execution (sv_hns_slam.lua)
	local atk = dmg:GetAttacker()
	local attacker = OwnerOf(atk)
	if (not IsValid(attacker) or not attacker:IsPlayer()) and IsValid(atk) and atk.GetOwner then attacker = OwnerOf(atk:GetOwner()) end
	if not IsValid(attacker) or not attacker:IsPlayer() or attacker == victim then return false end
	return SameSide(attacker, victim)
end

-- seekers take less (the lead seeker least of all, who deals more as well), hiders deal
-- less. Only on the hook that turns damage into injuries, so a hit is never counted twice
local MELEE_DMG = bit.bor(DMG_CLUB, DMG_SLASH, DMG_CRUSH)
local function SideDamage(ent, dmg)
	if not MODE.HNSActive() or not dmg then return end
	-- somebody on the floor: the hit is handed on to their body and comes by here again
	if ent:IsPlayer() and IsValid(ent.FakeRagdoll) and (ent:GetRenderMode() == RENDERMODE_NONE or ent:GetMoveType() == MOVETYPE_NOCLIP) then return end
	local atk = dmg:GetAttacker()
	local victim, attacker = OwnerOf(ent), OwnerOf(atk)
	if not IsValid(victim) or not victim:IsPlayer() then return end
	if not IsValid(attacker) and IsValid(atk) and atk.GetOwner then attacker = OwnerOf(atk:GetOwner()) end
	if victim.hnsSeeker then
		dmg:ScaleDamage((victim.hnsLead and MODE.HNS_LEAD or MODE.HNS_SEEKER).taken)
		if IsValid(attacker) and attacker:IsPlayer() and attacker ~= victim and not attacker.hnsSeeker then dmg:ScaleDamage(MODE.HNS_HIDER_DEALT) end
	end
	if IsValid(attacker) and attacker ~= victim and attacker.hnsLead and dmg:IsDamageType(MELEE_DMG) then dmg:ScaleDamage(MODE.HNS_LEAD.dealt) end
end

MODE.HNSWrapped = MODE.HNSWrapped or setmetatable({}, { __mode = "k" })
local function WrapDamageHooks()
	local all = hook.GetTable().EntityTakeDamage
	if not all then return end
	local todo = {}
	for name, fn in pairs(all) do
		if isstring(name) and isfunction(fn) and not MODE.HNSWrapped[fn] then todo[name] = fn end
	end
	for name, fn in pairs(todo) do
		local wrapped = function(ent, dmg, ...)
			if TeamBlocked(ent, dmg) then
				dmg:SetDamage(0)
				dmg:ScaleDamage(0)
				return true
			end
			if name == "homigrad-damage" then SideDamage(ent, dmg) end
			return fn(ent, dmg, ...)
		end
		MODE.HNSWrapped[wrapped] = true
		hook.Add("EntityTakeDamage", name, wrapped)
	end
end

hook.Add("InitPostEntity", "HNS_Wraps", function()
	WrapSpectate()
	WrapDamageHooks()
end)
timer.Simple(1, function()
	WrapSpectate()
	WrapDamageHooks()
end)

-- ============================================================================
-- Round flow
-- ============================================================================

-- hns_role lead|seeker|hider|any [name]: what someone is in the next Hide and Seek
-- round (admins; once, then it is random again). Without a word it opens the menu.
util.AddNetworkString("hns_role")
local ROLE_WORD = { lead = "the lead seeker", seeker = "a seeker", hider = "a hider", any = "picked at random" }
function MODE.HNSWantRole(admin, target, want)
	if IsValid(admin) and not admin:IsAdmin() then return end
	if not IsValid(target) or not target:IsPlayer() or not ROLE_WORD[want] then return end
	if want == "lead" then -- there is only one
		for _, ply in player.Iterator() do if ply.hnsWant == "lead" then ply.hnsWant = nil end end
	end
	target.hnsWant = want ~= "any" and want or nil
	local msg = target:Nick() .. " will be " .. ROLE_WORD[want] .. " in the next Hide and Seek round."
	if IsValid(admin) then admin:ChatPrint(msg) else print(msg) end
end
concommand.Add("hns_role", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local want = string.lower(args[1] or "")
	if want == "" and IsValid(ply) then
		net.Start("hns_role")
		net.WriteString(ply.hnsWant or "any")
		net.Send(ply)
		return
	end
	local target = ply
	if args[2] and args[2] ~= "" then
		target = nil
		for _, v in player.Iterator() do if string.find(string.lower(v:Nick()), string.lower(args[2]), 1, true) then target = v break end end
	end
	if not ROLE_WORD[want] or not IsValid(target) then
		local msg = "hns_role lead | seeker | hider | any [player name]"
		if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, msg) else print(msg) end
		return
	end
	MODE.HNSWantRole(ply, target, want)
end)

function MODE:Intermission()
	game.CleanUpMap()
	Reset()
	WrapSpectate()
	WrapDamageHooks()

	local pool = {}
	for _, ply in player.Iterator() do
		ply.hnsSeeker, ply.hnsLead, ply.hnsAnnounced, ply.hnsStyle = false, false, nil, nil
		ply.hnsFate, ply.hnsFound, ply.hnsExecDone, ply.hnsPlan, ply.hnsPlanKey = nil, 0, 0, nil, nil
		ply:SetNWBool("hns_lead", false)
		if ply:Team() ~= TEAM_SPECTATOR then pool[#pool + 1] = ply end
	end

	-- a quarter of the players seek (at least 1, never everyone)
	local count = math.Clamp(math.Round(#pool / 4), 1, math.max(#pool - 1, 1))
	for i = #pool, 2, -1 do
		local j = math.random(i)
		pool[i], pool[j] = pool[j], pool[i]
	end

	-- asked for beforehand (hns_role): the lead comes first, seekers next, hiders last
	local rank = { lead = 1, seeker = 2, hider = 4 }
	local place = {}
	for i, ply in ipairs(pool) do place[ply] = (rank[ply.hnsWant or ""] or 3) * 1000 + i end
	table.sort(pool, function(a, b) return place[a] < place[b] end)
	-- someone who only wants to be a seeker does not have to lead
	if #pool > 1 and count > 1 and pool[1].hnsWant == "seeker" and pool[2].hnsWant ~= "seeker" and pool[2].hnsWant ~= "hider" then
		pool[1], pool[2] = pool[2], pool[1]
	end

	-- the hiders start together (see HNSPlace)
	MODE.HNSStart = MODE.HNSFindStart(#pool - count)

	for i, ply in ipairs(pool) do
		ply.hnsWant = nil
		local seeker = i <= count
		ply.hnsSeeker = seeker
		ply.hnsLead = (i == 1)
		ply:SetNWBool("hns_lead", i == 1)
		ply:SetupTeam(seeker and 0 or 1)

		-- the round system has just respawned everyone at the shared spawns.
		-- During the intro nobody may walk around or see who goes where:
		-- seekers start waiting (dead, behind the waiting screen) right away,
		-- hiders are put on their own spawn and held still until the round
		-- starts, so the intro opens straight onto their hiding start.
		if seeker then
			if ply:Alive() then ply:KillSilent() end
			ply.chosenSpectEntity = ply
			ply.viewmode = 1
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

	-- one ticker for the whole round: waiting seekers' cameras, pursuits
	timer.Create("HNS_Tick", 0.5, 0, function() MODE:Tick() end)
end

function MODE:GiveEquipment()
end

function MODE:RoundStart()
	WrapDamageHooks()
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
			else
				DressLater(ply, MODE.HNS_COL_HIDER)
			end
			Unfreeze(ply)
			zb.GiveRole(ply, "Hider", MODE.HNS_COL_HIDER)
		end
	end

	local t = hidetime:GetInt()
	MODE.HNSRoundStartAt = CurTime()
	MODE.HNSReleaseAt = CurTime() + t
	SetGlobalFloat("hns_release_at", MODE.HNSReleaseAt)
	timer.Create("HNS_ReleaseSeekers", t, 1, function() MODE:ReleaseSeekers() end)
end

-- room for everything: the stock limits (one melee, one heavy melee) made the
-- second weapon push the first out onto the floor
local function RaiseWeaponLimits(ply)
	if not istable(ply.weaponInv) then return end
	for _, slot in pairs(ply.weaponInv) do
		if istable(slot) and isnumber(slot.limit) then slot.limit = math.max(slot.limit, 4) end
	end
	if hg.weaponInv and hg.weaponInv.Sync then hg.weaponInv.Sync(ply) end
end

local function GiveIf(ply, class)
	if not weapons.GetStored(class) then return end
	if ply:HasWeapon(class) then return ply:GetWeapon(class) end
	return ply:Give(class)
end

local function WearVest(ply)
	local vest = ents.Create("ent_new_armor_vest1")
	if not IsValid(vest) then return end
	vest:SetPos(ply:GetPos() + Vector(0, 0, 40))
	vest:Spawn()
	if vest.Wear then
		vest:Wear(ply)
	else
		vest:Remove()
	end
end

local function GiveSeekerKit(ply)
	ply.hnsWas = nil -- (what they had to bear in the last round)
	ply:SetSuppressPickupNotices(true)
	ply.noSound = true
	ply:SetPlayerClass()
	RaiseWeaponLimits(ply)

	ply:Give("weapon_hands_sh")

	local inHand
	if ply.hnsLead then
		-- the picked weapon goes in the inventory, the sledgehammer in hand
		local list = MODE.HNS_LEAD_MELEE
		local choice = list[ply.hnsLeadMelee or 1] or list[1]
		if not GiveIf(ply, choice.class) then GiveIf(ply, list[1].class) end
		inHand = GiveIf(ply, "weapon_hg_sledgehammer")
		GiveIf(ply, "offpv_tablet")
		GiveIf(ply, "weapon_hg_rgd_tpik")
		GiveIf(ply, "weapon_hg_smokenade_tpik")
		GiveIf(ply, "weapon_medkit_sh")
	else
		local choice = MODE.HNS_MELEE[ply.hnsMelee or 1] or MODE.HNS_MELEE[1]
		inHand = GiveIf(ply, choice.class) or GiveIf(ply, MODE.HNS_MELEE[1].class)
	end
	for _, class in ipairs(SEEKER_MEDS) do GiveIf(ply, class) end

	-- the lead seeker never gets the gas mask: ballistic mask + police helmet + plate vest
	local armor = ply.hnsLead and { "mask1", "helmet1" } or { MASKS[math.random(#MASKS)] }
	hg.AddArmor(ply, armor)
	if ply.SyncArmor then ply:SyncArmor() end
	if ply.hnsLead then
		local ok, err = pcall(WearVest, ply)
		if not ok then ErrorNoHalt("[hideandseek] plate vest failed: " .. tostring(err) .. "\n") end
	end

	local inv = ply:GetNetVar("Inventory") or {}
	inv["Weapons"] = inv["Weapons"] or {}
	inv["Weapons"]["hg_sling"] = true
	inv["Weapons"]["hg_melee_belt"] = true -- the big melee weapons go on the back
	ply:SetNetVar("Inventory", inv)

	ply:SetSuppressPickupNotices(false)
	local p = ply
	timer.Simple(0.2, function() if IsValid(p) then p.noSound = false end end)

	if IsValid(inHand) then
		ply:SelectWeapon(inHand:GetClass())
		-- some weapons pick themselves on equip: make sure the right one is out
		local cls = inHand:GetClass()
		timer.Simple(0.3, function() if IsValid(p) and p:Alive() and p:HasWeapon(cls) then p:SelectWeapon(cls) end end)
	end

	DressLater(ply, MODE.HNS_COL_SEEKER)

	if ply.hnsLead then
		zb.GiveRole(ply, "Lead Seeker", Color(200, 30, 30))
	else
		zb.GiveRole(ply, "Seeker", Color(170, 40, 40))
	end
end

-- one seeker into the round. Whatever fails for one of them never keeps the others out
local function SpawnSeeker(ply)
	local ok, err = pcall(function()
		if ply:Alive() then ply:KillSilent() end
		ply.chosenSpectEntity = nil
		ply:Spawn()
	end)
	if not ok then ErrorNoHalt("[hideandseek] seeker spawn failed: " .. tostring(err) .. "\n") end
	ok, err = pcall(MODE.HNSPlace, ply, MODE.HNS_CINE_SEEKER)
	if not ok then ErrorNoHalt("[hideandseek] seeker place failed: " .. tostring(err) .. "\n") end
	ok, err = pcall(GiveSeekerKit, ply)
	if not ok then ErrorNoHalt("[hideandseek] seeker kit failed: " .. tostring(err) .. "\n") end
end

-- a seeker who is dead right after they were let out never got to play: again, a few times.
-- True while there is still somebody to wait for
local BRING_IN = 6
function MODE:HNSBringIn()
	if not MODE.HNSOutAt or CurTime() > MODE.HNSOutAt + BRING_IN then return false end
	local wait = false
	for _, ply in ipairs(Seekers()) do
		if not ply:Alive() and (ply.hnsTries or 0) < 4 then
			ply.hnsTries = (ply.hnsTries or 0) + 1
			print("[hideandseek] seeker was not in, spawning again: " .. NameOf(ply))
			SpawnSeeker(ply)
			wait = true
		end
	end
	return wait
end

function MODE:ReleaseSeekers()
	if not MODE.HNSActive() then return end
	OverrideSpawn = nil -- (left behind by a get up that failed, it spoils every spawn)
	timer.Remove("HNS_ReleaseSeekers")
	MODE.HNSReleasedFlag = true
	MODE.HNSOutAt = CurTime()
	MODE.HNSReleaseAt = math.min(MODE.HNSReleaseAt or CurTime(), CurTime())
	SetGlobalFloat("hns_release_at", MODE.HNSReleaseAt)

	local group = Seekers()
	for i, ply in ipairs(group) do
		if ply.hnsLead then group[1], group[i] = group[i], group[1] break end -- the lead seeker stands in front
	end
	for _, ply in ipairs(group) do
		ply.hnsTries = 0
		SpawnSeeker(ply)
	end

	-- into formation, and the camera falls (before hns_released, so the
	-- waiting screen gives way straight to it)
	local ok, err = pcall(MODE.StageCine, MODE, group)
	if not ok then ErrorNoHalt("[hideandseek] seeker intro failed: " .. tostring(err) .. "\n") end

	net.Start("hns_released")
	net.Broadcast()

	MODE:SchedulePing(MODE.HNS_PING_EVERY)
end

-- the next ping is a networked time, so kills can pull it closer
function MODE:SchedulePing(sec)
	MODE.HNSNextPing = CurTime() + sec
	SetGlobalFloat("hns_next_ping", MODE.HNSNextPing)
	-- its own clock, so nothing else in the round can stop the pings
	timer.Create("HNS_PingClock", 0.25, 0, function()
		if not MODE.HNSActive() or not MODE.HNSNextPing then timer.Remove("HNS_PingClock") return end
		if not Released() or CurTime() < MODE.HNSNextPing then return end
		MODE.HNSNextPing = CurTime() + MODE.HNS_PING_EVERY
		SetGlobalFloat("hns_next_ping", MODE.HNSNextPing)
		local ok, err = pcall(MODE.Ping, MODE)
		if not ok then ErrorNoHalt("[hideandseek] ping failed: " .. tostring(err) .. "\n") end
	end)
end

-- an execution takes 10 s off the wait, any other kill of a hider by a seeker 5 s
function MODE:CutPing(sec)
	if not MODE.HNSNextPing then return end
	MODE.HNSNextPing = math.max(CurTime() + 1, MODE.HNSNextPing - sec)
	SetGlobalFloat("hns_next_ping", MODE.HNSNextPing)
end

function MODE:CheckAlivePlayers()
	return { [0] = CountAlive(Seekers()), [1] = CountAlive(Hiders()) }
end

-- nil = keep going (the round timer still applies), true = end now
function MODE:ShouldRoundEnd()
	-- (sv_hns_escape.lua: the areas to get out by, and what comes after them)
	local esc = MODE.HNSEscapeRule and MODE:HNSEscapeRule()
	if esc ~= nil then return esc end
	local seekers, hiders = Seekers(), Hiders()
	if #seekers == 0 or #hiders == 0 then return true end -- someone left
	if CountAlive(hiders) == 0 then return true end
	if CountAlive(seekers) == 0 then
		if not Released() then
			-- still waiting to be let out. Long overdue: let them out, it is no win for the hiders
			if MODE.HNSReleaseAt and CurTime() > MODE.HNSReleaseAt + 5 then MODE:ReleaseSeekers() end
			return
		end
		if MODE:HNSBringIn() then return end
		print("[hideandseek] every seeker is dead: round over")
		return true
	end
end

function MODE:EndRound()
	local seekers, hiders = Seekers(), Hiders()
	local hidersAlive = CountAlive(hiders)
	local released = Released()
	local seekersAlive = released and CountAlive(seekers) or #seekers

	-- hiders win when any of them is still alive (time ran out or the seekers died)
	local winner = hidersAlive > 0 and 1 or (seekersAlive > 0 and 0 or 3)
	-- the areas were open: only whoever got to one is out of it
	local how = 0
	if MODE.HNSEscapeAt and seekersAlive > 0 or MODE.HNSOutAll then
		local got = 0
		for _, ply in ipairs(hiders) do if ply.hnsEscaped then got = got + 1 end end
		winner = got > 0 and 1 or 0
		how = MODE.HNSOutAll and 1 or got > 0 and 2 or hidersAlive > 0 and 3 or 0
	end
	-- the clock of the round, for the round end: how long it went on, and how much
	-- of it was only hiding
	local began = MODE.HNSRoundStartAt or CurTime()
	local lasted = math.max(CurTime() - began, 1)
	local wait = MODE.HNSReleaseAt and math.Clamp(MODE.HNSReleaseAt - began, 0, lasted) or 0
	Reset()
	timer.Remove("HNS_Tick")

	-- who was who, for the round end (the flags are cleared below)
	local roster = {}
	for _, ply in ipairs(seekers) do roster[#roster + 1] = { ply = ply, seeker = true, lead = ply.hnsLead == true, alive = (not released) or ply:Alive() and not MODE.HNSOutAll } end
	for _, ply in ipairs(hiders) do roster[#roster + 1] = { ply = ply, seeker = false, lead = false, alive = ply:Alive() or ply.hnsEscaped == true, out = ply.hnsEscaped == true } end

	net.Start("hns_end")
		net.WriteUInt(winner, 2)
		net.WriteUInt(how, 2)
		net.WriteUInt(math.Clamp(math.Round(lasted), 0, 4095), 12)
		net.WriteUInt(math.Clamp(math.Round(wait), 0, 511), 9)
		net.WriteUInt(math.min(#roster, 255), 8)
		for i = 1, math.min(#roster, 255) do
			local r = roster[i]
			net.WriteEntity(r.ply)
			net.WriteBool(r.seeker)
			net.WriteBool(r.lead)
			net.WriteBool(r.alive)
			if r.seeker then
				net.WriteUInt(math.min(r.ply.hnsFound or 0, 255), 8)
				net.WriteUInt(math.min(r.ply.hnsExecDone or 0, 255), 8)
			else
				net.WriteBool(r.out)
				local f = r.ply.hnsFate
				net.WriteBool(f ~= nil)
				if f then
					net.WriteUInt(math.Clamp(math.Round(f.t), 0, 4095), 12)
					net.WriteString(f.by)
					net.WriteBool(f.exec)
					net.WriteString(f.how)
				end
			end
		end
	net.Broadcast()
	if MODE.HNSEscapeReset then MODE:HNSEscapeReset() end

	for _, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR then continue end
		local won = (winner == 0 and ply.hnsSeeker) or (winner == 1 and not ply.hnsSeeker and ply:Team() == 1)
		if won then
			ply:GiveExp(math.random(15, 30))
			ply:GiveSkill(math.Rand(0.1, 0.15))
		end
		ply.hnsSeeker, ply.hnsLead, ply.chosenSpectEntity = false, false, nil
		ply:SetNWBool("hns_lead", false)
	end
end

hook.Add("ZB_PreRoundStart", "HNS_Reset", function()
	Reset()
	if MODE.HNSEscapeReset then MODE:HNSEscapeReset() end
end)

-- ============================================================================
-- Ticker: waiting seekers' cameras stay on themselves; pursuits end when the
-- seeker loses the hider (out of sight / far away for a while, or dead)
-- ============================================================================

local PURSUIT_LOSE = 9    -- seconds out of sight to get away
local PURSUIT_NEAR = 900  -- within this and in sight = still chased

local function CharPos(ply)
	local c = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply) or ply
	if not IsValid(c) then c = ply end
	return c:WorldSpaceCenter()
end

local function CanSee(seeker, hider)
	local from, to = seeker:EyePos(), CharPos(hider)
	if from:DistToSqr(to) > PURSUIT_NEAR * PURSUIT_NEAR then return false end
	local tr = util.TraceLine({ start = from, endpos = to, mask = MASK_VISIBLE, filter = { seeker, hider } })
	return not tr.Hit
end

function MODE:Tick()
	local round = CurrentRound and CurrentRound()
	if not round or round.name ~= "hideandseek" then timer.Remove("HNS_Tick") return end

	-- watchdog: the hiding time is over but the seekers were never let out
	-- (release timer lost): let them out now instead of leaving them stuck
	if MODE.HNSActive() and not MODE.HNSReleasedFlag and not timer.Exists("HNS_ReleaseSeekers")
		and MODE.HNSReleaseAt and CurTime() > MODE.HNSReleaseAt + 3 then
		print("[hideandseek] release timer missing: releasing the seekers now")
		MODE:ReleaseSeekers()
	end

	if MODE.HNSActive() and Released() then MODE:HNSBringIn() end
	if MODE.HNSEscapeTick then MODE:HNSEscapeTick() end

	for _, ply in player.Iterator() do
		if ply.hnsSeeker and not ply:Alive() and not Released() then
			ply.chosenSpectEntity = ply
			ply.viewmode = 1 -- no free-roam camera while waiting
		end
		if ply.hnsPursuer then
			local s = ply.hnsPursuer
			if not ply:Alive() then
				ply.hnsPursuer, ply.hnsPursuitSeen = nil, nil
			elseif not IsValid(s) or not s:Alive() then
				EndPursuit(ply, true)
			else
				if CanSee(s, ply) then ply.hnsPursuitSeen = CurTime() end
				if CurTime() - (ply.hnsPursuitSeen or 0) > PURSUIT_LOSE then EndPursuit(ply, true) end
			end
		end
	end
end

-- a seeker hurting a hider starts the chase music for that hider, and so does a hider who
-- goes for a seeker. Nobody else hears it
hook.Add("EntityTakeDamage", "HNS_Pursuit", function(ent, dmg)
	if not MODE.HNSActive() then return end
	local victim, attacker = OwnerOf(ent), OwnerOf(dmg:GetAttacker())
	if not IsValid(victim) or not victim:IsPlayer() or not IsValid(attacker) or not attacker:IsPlayer() then return end
	-- (from here on: victim is the hider, attacker the seeker)
	if victim.hnsSeeker and not attacker.hnsSeeker then victim, attacker = attacker, victim end
	if victim.hnsSeeker or not attacker.hnsSeeker or victim:Team() ~= 1 or not victim:Alive() then return end
	local fresh = not victim.hnsPursuer
	victim.hnsPursuer = attacker
	victim.hnsPursuitSeen = CurTime()
	if fresh then
		net.Start("hns_pursuit")
			net.WriteBool(true)
		net.Send(victim)
	end
end)

-- ============================================================================
-- Ping: every 45 s everyone sees where every hider is for 5 s
-- ============================================================================

function MODE:Ping()
	if not MODE.HNSActive() or not Released() then return end
	local list = {}
	for _, ply in ipairs(Hiders()) do
		if ply:Alive() then list[#list + 1] = ply end
	end
	print(string.format("[hideandseek] ping: %d hider(s) shown, next in %ds", #list, math.Round((MODE.HNSNextPing or CurTime()) - CurTime())))
	if #list == 0 then return end
	MODE.HNSPingUntil = CurTime() + MODE.HNS_PING_LEN

	net.Start("hns_ping")
		net.WriteFloat(MODE.HNS_PING_LEN)
		net.WriteUInt(math.min(#list, 255), 8)
		for i = 1, math.min(#list, 255) do
			net.WriteEntity(list[i])
			net.WriteVector(CharPos(list[i]))
		end
	net.Broadcast()
end

-- while a ping is up everyone's client gets the hiders (for the outline)
hook.Add("SetupPlayerVisibility", "HNS_PingPVS", function(ply)
	if not MODE.HNSActive() then return end
	-- from a second before the ping until it ends, so the hiders are already
	-- networked (not dormant) when the outline comes up
	local soon = MODE.HNSNextPing and CurTime() >= MODE.HNSNextPing - 1.5
	local up = MODE.HNSPingUntil and CurTime() <= MODE.HNSPingUntil
	if not soon and not up then return end
	for _, h in ipairs(Hiders()) do
		if h:Alive() then AddOriginToPVS(CharPos(h)) end
	end
end)

-- ============================================================================
-- Death popups: a hider found (and by whom), a seeker down
-- ============================================================================

local function KillerOf(victim, attacker)
	local who = OwnerOf(attacker)
	if IsValid(who) and who:IsPlayer() and who ~= victim then return who end
	local harm = zb.HarmDone and zb.HarmDone[victim]
	local most, best = 0, nil
	for p, amt in pairs(harm or {}) do
		if IsValid(p) and p:IsPlayer() and p ~= victim and amt > most then most, best = amt, p end
	end
	return best
end

local function OnDeath(victim, inflictor, attacker)
	if not IsValid(victim) or not victim:IsPlayer() or victim.hnsAnnounced then return end
	if not MODE.HNSActive() then return end
	local seeker = victim.hnsSeeker
	if seeker and not Released() then return end
	if not seeker and victim:Team() ~= 1 then return end
	victim.hnsAnnounced = true
	EndPursuit(victim, false)
	local diedAt = CurTime() - (MODE.HNSRoundStartAt or CurTime())
	-- how they went, for the round end; who did it is only settled a moment later
	local function Settle(count)
		local by = victim.hnsExecBy
		local exec = IsValid(by) and CurTime() - (victim.hnsExecAt or 0) < 20
		local killer = exec and by or KillerOf(victim, attacker)
		if not IsValid(killer) then killer = nil end
		if not seeker then
			victim.hnsFate = { t = math.max(diedAt, 0), by = killer and NameOf(killer) or "", exec = exec or false, how = exec and victim.hnsExecHow or "" }
			if count and killer and killer.hnsSeeker then
				killer.hnsFound = (killer.hnsFound or 0) + 1
				if exec then killer.hnsExecDone = (killer.hnsExecDone or 0) + 1 end
			end
		end
		return killer
	end
	Settle(false)

	-- after the guilt / harm bookkeeping of the kill has landed
	timer.Simple(0.15, function()
		if not IsValid(victim) then return end
		local killer = Settle(true)
		if not seeker and IsValid(killer) and killer.hnsSeeker and Released() then
			local exec = victim.hnsExecBy == killer and CurTime() - (victim.hnsExecAt or 0) < 20
			MODE:CutPing(exec and 10 or 5)
		end
		victim.hnsExecBy, victim.hnsExecAt = nil, nil
		net.Start("hns_popup")
			net.WriteUInt(seeker and POPUP_SEEKER or POPUP_HIDER, 2)
			net.WriteString(NameOf(victim))
			net.WriteString(IsValid(killer) and NameOf(killer) or "")
		net.Broadcast()
	end)
end
hook.Add("PlayerDeath", "HNS_DeathPopup", OnDeath)
hook.Add("Player_Death", "HNS_DeathPopup", function(ply) OnDeath(ply) end)
hook.Add("PlayerSpawn", "HNS_DeathPopupReset", function(ply) ply.hnsAnnounced = nil end)

-- ============================================================================
-- Seeker melee choice (waiting screen)
-- ============================================================================

net.Receive("hns_melee", function(_, ply)
	local idx = net.ReadUInt(4)
	local lead = net.ReadBool()
	if (ply.hnsMeleeNext or 0) > CurTime() then return end
	ply.hnsMeleeNext = CurTime() + 0.2
	if lead then
		if MODE.HNS_LEAD_MELEE[idx] then ply.hnsLeadMelee = idx end
	elseif MODE.HNS_MELEE[idx] then
		ply.hnsMelee = idx
	end
end)

-- ============================================================================
-- Executions: seekers, ALT + E on a hider (Manhunt executions)
-- ============================================================================

hook.Add("MH_CanExecute", "HNS_SeekerExecutions", function(ply, target)
	if not MODE.HNSActive() then return end
	if not ply.hnsSeeker then return false end
	if target == nil then return true end
	local victim = OwnerOf(target)
	if not IsValid(victim) or not victim:IsPlayer() or victim.hnsSeeker then return false end
	return true
end)

-- seekers never tire: topped up every tick, so no sprint, jump or swing costs them
local BORNE = { "painadd", "shock", "disorientation", "immobilization" }
hook.Add("PlayerPostThink", "HNS_SeekerStamina", function(ply)
	if not ply.hnsSeeker or not ply:Alive() or not MODE.HNSActive() then return end
	local st = ply.organism and ply.organism.stamina
	if not istable(st) then return end
	st[1] = st.max or st[1]
	st.sub, st.subadd = 0, 0
	-- they shrug off part of everything new that would slow them down or put them out
	local org, tough = ply.organism, ply.hnsLead and MODE.HNS_LEAD or MODE.HNS_SEEKER
	local was = ply.hnsWas
	if not was then was = {} ply.hnsWas = was end
	for i = 1, #BORNE do
		local key = BORNE[i]
		local now = org[key]
		if isnumber(now) then
			local old = was[key] or 0
			if now > old then
				now = old + (now - old) * tough.pain
				org[key] = now
			end
			was[key] = now
		end
	end
	local blood = org.blood
	if isnumber(blood) then
		if was.blood and blood < was.blood then
			blood = was.blood - (was.blood - blood) * tough.blood
			org.blood = blood
		end
		was.blood = blood
	end
	local wake, time = org.unconUntil or 0, CurTime()
	if wake > time and wake > (was.wake or 0) + 0.05 then
		wake = time + (wake - time) * tough.out
		org.unconUntil = wake
	end
	was.wake = wake
end)

-- which execution it would be: decided while they stand there, so the prompt can
-- say it and ALT + E does exactly that one
local function PlanExecution(ply, victim)
	if not IsValid(victim) then ply.hnsPlan, ply.hnsPlanKey = nil, nil return "" end
	if MODE.HNSDowned(victim) then ply.hnsPlan, ply.hnsPlanKey = nil, nil return "Finish them on the floor" end
	if not MH or not MH.Pick then return "" end
	local wep = ply:GetActiveWeapon()
	local key = (IsValid(wep) and wep:GetClass() or "") .. victim:EntIndex()
	if key ~= ply.hnsPlanKey or (ply.hnsPlanCheck or 0) < CurTime() then
		ply.hnsPlanCheck = CurTime() + 0.4
		if key ~= ply.hnsPlanKey or not ply.hnsPlan or not MH.Fits(ply, ply.hnsPlan) then ply.hnsPlan = MH.Pick(ply) end
		ply.hnsPlanKey = key
	end
	local k = ply.hnsPlan and MH.Kills[ply.hnsPlan]
	return k and (k.title or (MH.Titles and MH.Titles[ply.hnsPlan])) or ""
end

hook.Add("PlayerPostThink", "HNS_SeekerExecute", function(ply)
	-- the server tells each seeker who they could execute right now; the
	-- client draws the prompt on that, so prompt and ALT + E always agree
	if (ply.hnsExecScan or 0) < CurTime() then
		ply.hnsExecScan = CurTime() + 0.1
		local tgt = NULL
		if ply.hnsSeeker and ply:Alive() and MODE.HNSActive() and Released() then
			local v = MODE.HNSExecTarget(ply, 130)
			if IsValid(v) and v ~= ply and not v.hnsSeeker then tgt = v end
		end
		if ply:GetNWEntity("hns_exec") ~= tgt then ply:SetNWEntity("hns_exec", tgt) end
		if ply.hnsSeeker then
			local title = PlanExecution(ply, tgt)
			if title ~= "" and ply:GetNWString("hns_exec_name") ~= title then ply:SetNWString("hns_exec_name", title) end
		end
	end

	if not ply.hnsSeeker or not ply:Alive() then return end
	if not (ply:KeyDown(IN_WALK) and ply:KeyPressed(IN_USE)) then return end
	if not MODE.HNSActive() or not Released() then return end
	if (ply.hnsExecNext or 0) > CurTime() then return end
	if ply:GetNWFloat("MH_Kill", 0) > CurTime() then return end
	ply.hnsExecNext = CurTime() + 0.5

	local victim = MODE.HNSExecTarget(ply, 130)
	if not IsValid(victim) or victim == ply or victim.hnsSeeker then return end
	-- on the floor and alive: a wrestling move (sv_hns_slam.lua), no weapon and
	-- no angle needed; standing: the Manhunt execution
	local done
	local planned, standing = ply.hnsPlan, not MODE.HNSDowned(victim)
	if not standing then
		local ok, res = pcall(MODE.HNSSlam, MODE, ply, victim)
		if not ok then ErrorNoHalt("[hideandseek] floor execution failed: " .. tostring(res) .. "\n") end
		done = ok and res or MODE:HNSStomp(ply, victim)
		if not done then print("[hideandseek] floor execution refused: " .. NameOf(ply) .. " on " .. NameOf(victim)) end
	else
		done = MH and MH.TryKill and MH.TryKill(ply, ply.hnsPlan, victim)
	end
	-- remembered so the kill counts as an execution (-10 s off the next ping)
	if done then
		victim.hnsExecHow = standing and planned and MH.Kills[planned] and (MH.Kills[planned].title or MH.Titles[planned]) or ""
		ply.hnsPlan, ply.hnsPlanKey = nil, nil
	end
	if done then victim.hnsExecBy, victim.hnsExecAt = ply, CurTime() end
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

-- way out of a stuck round: end it now (the normal round end runs)
concommand.Add("hns_end_now", function(ply)
	if not Admin(ply) then return end
	if not MODE.HNSActive() then print("[hideandseek] no Hide and Seek round running") return end
	print("[hideandseek] round ended by " .. (IsValid(ply) and ply:Nick() or "console"))
	zb:EndRound()
end)

concommand.Add("hns_ping_now", function(ply)
	if not Admin(ply) then return end
	if not MODE.HNSActive() then print("[hideandseek] no Hide and Seek round running") return end
	MODE:SchedulePing(MODE.HNS_PING_EVERY)
	MODE:Ping()
end)

-- hns_pursuit_test [0/1]: start / stop the chase music on yourself
concommand.Add("hns_pursuit_test", function(ply, _, args)
	if not IsValid(ply) or not ply:IsAdmin() then return end
	net.Start("hns_pursuit")
		net.WriteBool(args[1] ~= "0")
	net.Send(ply)
end)

-- hns_popup_test: both death popups
concommand.Add("hns_popup_test", function(ply)
	if not Admin(ply) then return end
	local n = IsValid(ply) and NameOf(ply) or "Somebody"
	net.Start("hns_popup") net.WriteUInt(POPUP_HIDER, 2) net.WriteString(n) net.WriteString("The Lead Seeker") net.Broadcast()
	timer.Simple(1.5, function()
		net.Start("hns_popup") net.WriteUInt(POPUP_SEEKER, 2) net.WriteString(n) net.WriteString("") net.Broadcast()
	end)
end)

concommand.Add("hns_status", function(ply)
	if not Admin(ply) then return end
	local out = IsValid(ply) and function(s) ply:PrintMessage(HUD_PRINTCONSOLE, s) end or print
	out(("[hideandseek] active %s, released %s, ping until %s"):format(tostring(MODE.HNSActive()), tostring(Released()), tostring(MODE.HNSPingUntil)))
	for _, p in player.Iterator() do
		out(("  %s: %s%s, alive %s, melee %s, lead melee %s, chased by %s"):format(p:Name(), p.hnsSeeker and "seeker" or "hider", p.hnsLead and " (lead)" or "", tostring(p:Alive()), tostring(p.hnsMelee or 1), tostring(p.hnsLeadMelee or 1), IsValid(p.hnsPursuer) and p.hnsPursuer:Name() or "-"))
	end
end)
