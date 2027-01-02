local MODE = MODE

util.AddNetworkString("lun_start") -- s->c: side, who they can be, and what each of those carries
util.AddNetworkString("lun_pick")  -- c->s: which of them
util.AddNetworkString("lun_say")   -- s->c: 1 an announcement, 2 somebody went mad, 3 only one left, 4 the crate at the start
util.AddNetworkString("lun_out")   -- s->c: the doors are open
util.AddNetworkString("lun_end")   -- s->c: who won and how it went

if resource and resource.AddSingleFile then resource.AddSingleFile("sound/fractured/music/lunatics.mp3") end

local SANE, LUNATIC = 1, 2
local KNIVES = { "weapon_kitchenknife", "weapon_pocketknife", "weapon_buck200knife", "weapon_sogknife", "weapon_hg_cleaver", "weapon_hg_machete" }
local BOMBS = { "weapon_hg_pipebomb_tpik", "weapon_hg_molotov_tpik", "weapon_hg_rgd_tpik", "weapon_hg_f1_tpik", "weapon_hg_hl2nade_tpik", "weapon_hg_slam", "weapon_claymore", "weapon_traitor_ied_shitty" }
local VESTS = { "vest1", "vest2", "vest3", "vest4", "vest5", "vest6", "vest7", "vest8" }
local HELMETS = { "helmet1", "helmet2", "helmet3", "helmet4", "helmet5", "helmet6", "helmet7" }
local MASKS = { "mask1", "mask2", "mask3" }
local LAUGHS = {}
for i = 1, 4 do LAUGHS[i] = "vo/ravenholm/madlaugh0" .. i .. ".wav" end

-- what lies around for the ones who are searching
local LOOT = {
	{ 16, "ent_ammo_nails" }, { 14, "weapon_ducttape" }, { 10, "weapon_hammer" }, { 12, "weapon_bandage_sh" }, { 6, "weapon_bigbandage_sh" },
	{ 6, "weapon_tourniquet" }, { 6, "weapon_painkillers" }, { 4, "weapon_medkit_sh" }, { 2, "weapon_tzp" }, { 6, "weapon_smallconsumable" }, { 4, "weapon_bigconsumable" }, { 3, "hg_flashlight" },
	{ 0.9, "weapon_morphine" }, { 0.7, "weapon_fentanyl" }, { 0.6, "weapon_heroin" }, { 0.8, "weapon_ketamine" }, { 0.6, "weapon_thebaine" }, { 0.6, "weapon_oxymorphone" }, { 0.8, "weapon_adrenaline" }, { 0.7, "weapon_naloxone" },
}
function MODE:GetLootTable() return LOOT end

local function Side(n)
	local t = {}
	for _, ply in player.Iterator() do if ply.lunSide == n and ply:Team() ~= TEAM_SPECTATOR then t[#t + 1] = ply end end
	return t
end
local function Alive(list)
	local n = 0
	for _, ply in ipairs(list) do if ply:Alive() then n = n + 1 end end
	return n
end
local function Out() return MODE.LunOut == true end

local function SetSide(ply, n)
	ply.lunSide = n
	ply:SetNWInt("lun_side", n)
end
local function SetLives(ply, n)
	ply.lunLives = n
	ply:SetNWInt("lun_lives", n)
end
local function SetBack(ply, t)
	ply.lunBack = t
	ply:SetNWFloat("lun_back", t or 0)
end

local function Unfreeze(ply)
	if ply.lunFrozen then ply.lunFrozen = nil ply:Freeze(false) end
end

local function Reset()
	timer.Remove("Lunatics_Tick")
	MODE.LunOut, MODE.LunOutAt, MODE.LunNext, MODE.LunBag, MODE.LunLast, MODE.LunGift = nil, nil, nil, nil, nil, nil
	SetGlobalFloat("lun_out_at", 0)
	for _, k in ipairs({ "dark", "moon", "visit" }) do SetGlobalFloat("lun_" .. k, 0) end
	for _, e in ipairs(ents.FindByClass("ent_hg_supplydrop")) do if e.lunDrop then e:Remove() end end
	for _, ply in player.Iterator() do
		Unfreeze(ply)
		SetSide(ply, 0)
		SetBack(ply, nil)
		ply.lunKit, ply.lunPicks, ply.lunBlown, ply.lunHitBy = nil, nil, 0, nil
		ply:SetNWInt("lun_mind", 0)
	end
end
hook.Add("ZB_PreRoundStart", "Lunatics_Reset", Reset)

local function Exists(list)
	local out = {}
	for _, c in ipairs(list) do if weapons.GetStored(c) then out[#out + 1] = c end end
	return out
end

-- one roll of the dice for somebody who thinks they are n: a knife, different bombs, some armour
local function Roll(n)
	n = n or math.random(#MODE.LUN_MINDS)
	local mind, kit = MODE.LUN_MINDS[n], {}
	local knives, bombs = Exists(KNIVES), Exists(BOMBS)
	for _, c in ipairs(Exists(mind.weps or {})) do
		kit[#kit + 1] = c
		table.RemoveByValue(bombs, c)
	end
	if mind.knife and #knives > 0 then table.insert(kit, 1, knives[math.random(#knives)]) end
	for _ = 1, mind.bombs or 1 do
		if #bombs > 0 then kit[#kit + 1] = table.remove(bombs, math.random(#bombs)) end
	end
	kit[#kit + 1] = "weapon_bombvest"
	kit[#kit + 1] = "weapon_hg_bugbait"
	local worn = {}
	if math.random() < 0.8 then worn[#worn + 1] = VESTS[math.random(#VESTS)] end
	if math.random() < 0.75 then worn[#worn + 1] = HELMETS[math.random(#HELMETS)] end
	if math.random() < 0.35 then worn[#worn + 1] = MASKS[math.random(#MASKS)] end
	if #worn == 0 then worn[1] = VESTS[math.random(#VESTS)] end
	if mind.armor == 1 then worn = { VESTS[math.random(#VESTS)], HELMETS[math.random(#HELMETS)], MASKS[math.random(#MASKS)] }
	elseif mind.armor == -1 then worn = {} end
	return { mind = n, weps = kit, armor = worn }
end

-- three of them to choose from; the first one it is if they do not
local function Offer(ply)
	local all, picks = {}, {}
	for i = 1, #MODE.LUN_MINDS do if i ~= ply.lunWas then all[#all + 1] = i end end
	for i = 1, 3 do picks[i] = Roll(table.remove(all, math.random(#all))) end
	ply.lunPicks, ply.lunKit = picks, picks[1]
end
net.Receive("lun_pick", function(_, ply)
	local kit = ply.lunPicks and ply.lunPicks[net.ReadUInt(2)]
	if kit and MODE.LunActive() and not ply:Alive() then ply.lunKit = kit end
end)

local function Say(what, n, who, to)
	net.Start("lun_say")
	net.WriteUInt(what, 3)
	net.WriteUInt(n or 0, 4)
	net.WriteEntity(who or NULL)
	if to then net.Send(to) else net.Broadcast() end
end

local function TellSide(ply)
	local picks = ply.lunSide == LUNATIC and ply.lunPicks or {}
	net.Start("lun_start")
	net.WriteUInt(ply.lunSide or 0, 2)
	net.WriteUInt(#picks, 2)
	for _, kit in ipairs(picks) do
		net.WriteUInt(kit.mind, 4)
		net.WriteUInt(math.min(#kit.weps, 15), 4)
		for i = 1, math.min(#kit.weps, 15) do net.WriteString(kit.weps[i]) end
	end
	net.Send(ply)
end

-- the stock limits (one melee, one grenade...) would push things out onto the floor
local function Room(ply)
	if not istable(ply.weaponInv) then return end
	for _, slot in pairs(ply.weaponInv) do
		if istable(slot) and isnumber(slot.limit) then slot.limit = math.max(slot.limit, 5) end
	end
	if hg.weaponInv and hg.weaponInv.Sync then hg.weaponInv.Sync(ply) end
end

local function Quiet(ply, fn)
	ply:SetSuppressPickupNotices(true)
	ply.noSound = true
	local ok, err = pcall(fn)
	if not ok then ErrorNoHalt("[lunatics] " .. tostring(err) .. "\n") end
	ply:SetSuppressPickupNotices(false)
	timer.Simple(0.2, function() if IsValid(ply) then ply.noSound = false end end)
end

local function InHand(ply, class)
	ply:SelectWeapon(class)
	timer.Simple(0.3, function() if IsValid(ply) and ply:Alive() and ply:HasWeapon(class) then ply:SelectWeapon(class) end end)
end

local function SaneKit(ply)
	Quiet(ply, function()
		Room(ply)
		ply:Give("weapon_hands_sh")
		local gun = ply:Give("weapon_p22")
		if IsValid(gun) then ply:GiveAmmo(gun:GetMaxClip1(), gun:GetPrimaryAmmoType(), true) end
		ply:Give("weapon_hammer")
		ply:Give("weapon_ducttape")
		ply:GiveAmmo(18, "Nails", true)
		InHand(ply, "weapon_hammer")
	end)
	zb.GiveRole(ply, "Sane", Color(120, 160, 190))
end

-- what they wear in there: the same white from head to foot
local function Gown(ply)
	if not IsValid(ply) or not ply:Alive() or ply.lunSide ~= LUNATIC then return end
	local AP, cur = hg.Appearance, ply.CurAppearance
	if AP and AP.ForceApplyAppearance and istable(cur) and istable(cur.AClothes) and cur.lunWorn ~= ply:GetModel() then
		local def = AP.PlayerModels and (AP.PlayerModels[1][cur.AModel] or AP.PlayerModels[2][cur.AModel])
		if istable(def) and string.lower(def.mdl or "") == string.lower(ply:GetModel() or "") then
			local look = table.Copy(cur)
			look.AClothes = { main = "normal", pants = "normal", boots = "normal" }
			look.AColor = Color(236, 232, 220)
			look.lunWorn = ply:GetModel()
			pcall(AP.ForceApplyAppearance, ply, look, true)
		end
	end
	if hg.PlainCloth then hg.PlainCloth(ply) end
	local v = Vector(0.93, 0.91, 0.86)
	ply:SetPlayerColor(v)
	ply:SetNWVector("PlayerColor", v)
end

local function LunaticKit(ply)
	local kit = ply.lunKit or Roll()
	local mind = MODE.LUN_MINDS[kit.mind]
	ply.lunWas, ply.lunAgain = kit.mind, nil
	ply:SetNWInt("lun_mind", kit.mind)
	Quiet(ply, function()
		ply:SetPlayerClass()
		Room(ply)
		ply:Give("weapon_hands_sh")
		for _, c in ipairs(kit.weps) do
			local w = ply:Give(c)
			if IsValid(w) then w.DontEquipInstantly = true end
		end
		hg.AddArmor(ply, kit.armor)
		if ply.SyncArmor then ply:SyncArmor() end
		InHand(ply, kit.weps[1] or "weapon_hands_sh")
	end)
	timer.Simple(0.5, function()
		local org = IsValid(ply) and ply:Alive() and ply.organism
		if not org or not mind then return end
		if mind.numb then org.analgesia = math.max(org.analgesia or 0, mind.numb) end
		if mind.wind and istable(org.stamina) and org.stamina.range then org.stamina[1] = math.max(org.stamina[1] or 0, org.stamina.range) end
	end)
	zb.GiveRole(ply, mind and "Lunatic: " .. mind.name or "Lunatic", Color(196, 120, 40))
	for _, t in ipairs({ 0, 0.3, 1.2 }) do timer.Simple(t, function() Gown(ply) end) end
	ply.lunLaugh = CurTime() + math.Rand(0.4, 1.4)
end

-- a spot far from the sane, and out of their sight if there is one
local function LunaticSpot()
	local sane = {}
	for _, p in ipairs(Side(SANE)) do if p:Alive() then sane[#sane + 1] = p end end
	local best, score
	for _ = 1, 24 do
		local pos = zb:GetRandomSpawn()
		if isentity(pos) then pos = IsValid(pos) and pos:GetPos() or nil end
		if pos then
			local near, seen = 1e9, false
			for _, p in ipairs(sane) do
				near = math.min(near, p:GetPos():Distance(pos))
				if not seen and not util.TraceLine({ start = p:EyePos(), endpos = pos + Vector(0, 0, 50), mask = MASK_SOLID_BRUSHONLY }).Hit then seen = true end
			end
			local s = math.min(near, 3500) - (seen and 1400 or 0) + math.Rand(0, 250)
			if not score or s > score then best, score = pos, s end
		end
	end
	return best
end

-- whoever waits sees somebody who is at work, not the floor they fell on. (Left and
-- right click and R go through people and views as always)
local function Watch(ply)
	if ply:Alive() or ply.viewmode == 3 then return end
	local cur = ply.chosenSpectEntity
	if IsValid(cur) and cur ~= ply and cur:Alive() then return end
	local list, sane = zb:CheckAlive(), {}
	for i, p in ipairs(list) do if p.lunSide == SANE then sane[#sane + 1] = i end end
	local i = sane[math.random(math.max(#sane, 1))] or (#list > 0 and 1)
	if not i then return end
	ply.viewmode = ply.viewmode or 1
	ply.chosenspect, ply.chosenSpectEntity = i, list[i]
end
local function WatchAll()
	for _, ply in ipairs(Side(LUNATIC)) do Watch(ply) end
end

local function LetOut(ply, spot, i)
	if ply:Alive() then ply:KillSilent() end
	ply.chosenSpectEntity = nil
	ply:Spawn()
	if spot then hg.tpPlayer(spot, ply, i, 0) end
	ply.lunKit = ply.lunKit or Roll()
	LunaticKit(ply)
	ply.lunKit, ply.lunPicks = nil, nil
	SetBack(ply, nil)
end

-- floor near somebody with room for a crate, and as much air above it as there is
local function DropSpot(from)
	local best, high
	for i = 1, 36 do
		local at = from + Angle(0, math.Rand(0, 360), 0):Forward() * math.Rand(60, 130 + i * 12)
		local g = util.TraceLine({ start = at + Vector(0, 0, 50), endpos = at - Vector(0, 0, 400), mask = MASK_SOLID })
		if g.Hit and not g.StartSolid and g.HitNormal.z > 0.85 and bit.band(util.PointContents(g.HitPos + Vector(0, 0, 4)), CONTENTS_WATER) == 0 then
			local o = g.HitPos + Vector(0, 0, 8)
			if not util.TraceHull({ start = o, endpos = o, mins = Vector(-22, -22, 0), maxs = Vector(22, 22, 40), mask = MASK_SOLID }).Hit then
				local up = util.TraceLine({ start = o, endpos = o + Vector(0, 0, 900), mask = MASK_SOLID })
				local z = up.HitPos.z - g.HitPos.z
				if z > 84 and (not high or z > high) then best, high = g.HitPos, z end
			end
		end
	end
	return best, high
end

local function Crate(ply, inside)
	local at, high = DropSpot(ply:GetPos())
	if not at then return end
	local e = ents.Create("ent_hg_supplydrop")
	if not IsValid(e) then return end
	e.Inside, e.Ground, e.lunDrop = inside, at, true
	e:SetPos(at + Vector(0, 0, math.max(high - 60, 24)))
	e:SetAngles(Angle(0, math.Rand(0, 360), 0))
	e:Spawn()
	return true
end
local function SomeSane()
	local list = {}
	for _, p in ipairs(Side(SANE)) do if p:Alive() then list[#list + 1] = p end end
	return list[math.random(math.max(#list, 1))]
end

local CARE = { "weapon_bandage_sh", "weapon_bigbandage_sh", "weapon_tourniquet", "weapon_painkillers", "weapon_medkit_sh", "weapon_morphine", "weapon_hg_scissors", "weapon_adrenaline" }
local TOOLS = { "ent_ammo_nails", "ent_ammo_nails", "weapon_ducttape", "weapon_hg_crowbar", "weapon_bandage_sh" }

function MODE:LunEvent(n)
	local now = CurTime()
	if not n then
		-- each of them once before one comes again, and never the same twice in a row
		if not MODE.LunBag or #MODE.LunBag == 0 then
			MODE.LunBag = {}
			for i = 1, #MODE.LUN_EVENTS do MODE.LunBag[i] = i end
		end
		repeat n = MODE.LunBag[math.random(#MODE.LunBag)] until n ~= MODE.LunHad or #MODE.LunBag == 1
		table.RemoveByValue(MODE.LunBag, n)
	end
	local ev = MODE.LUN_EVENTS[n]
	if not ev then return end
	MODE.LunHad = n
	if ev.id == "meds" then
		local who, inside = SomeSane(), Exists(CARE)
		for i = #inside, 2, -1 do local j = math.random(i) inside[i], inside[j] = inside[j], inside[i] end
		local kit = { "weapon_bandage_sh", inside[1], inside[2] }
		if not IsValid(who) or not Crate(who, kit) then return end
		-- (and a few rounds for everybody who still holds out)
		for _, p in ipairs(Side(SANE)) do if p:Alive() then p:GiveAmmo(8, ".22 Long Rifle", true) end end
	else
		SetGlobalFloat("lun_" .. ev.id, now + ev.long)
		if ev.id == "moon" then for _, p in ipairs(Side(LUNATIC)) do if p:Alive() then p.lunLaugh = now + math.Rand(0.2, 1.6) end end end
	end
	Say(1, n)
end

-- boards for the windows, lying next to where the sane start
local BOARDS = { "models/props_debris/wood_board04a.mdl", "models/props_debris/wood_board05a.mdl", "models/props_debris/wood_board06a.mdl", "models/props_debris/wood_board03a.mdl" }
local function Boards(at, n)
	for i = 1, n do
		local out = at + Angle(0, i * 137, 0):Forward() * math.Rand(40, 100)
		local g = util.TraceLine({ start = at + Vector(0, 0, 40), endpos = out + Vector(0, 0, 40), mask = MASK_SOLID_BRUSHONLY })
		local e = ents.Create("prop_physics")
		if IsValid(e) then
			e:SetModel(BOARDS[(i - 1) % #BOARDS + 1])
			e:SetPos(at + Vector(0, 0, 40) + (g.HitPos - at - Vector(0, 0, 40)) * 0.8 + Vector(0, 0, i * 3))
			e:SetAngles(Angle(90, math.Rand(0, 360), 0))
			e:Spawn()
		end
	end
end

-- a sane one who dies while others hold out wakes up on the other side of the door, with one life
local function GoMad(ply)
	if not IsValid(ply) or ply:Alive() or ply.lunSide ~= SANE or not MODE.LunActive() or zb.ROUND_STATE ~= 1 or Alive(Side(SANE)) == 0 then return end
	SetSide(ply, LUNATIC)
	SetLives(ply, 1)
	ply.lunMax = 1
	ply:SetTeam(0)
	Offer(ply)
	if Out() then SetBack(ply, CurTime() + MODE.LUN_BACK) end
	TellSide(ply)
	Say(2, 0, ply)
end

function MODE:CanLaunch()
	local n = 0
	for _, ply in player.Iterator() do if ply:Team() ~= TEAM_SPECTATOR then n = n + 1 end end
	return n >= 2
end

function MODE:Intermission()
	game.CleanUpMap()
	Reset()
	local pool = {}
	for _, ply in player.Iterator() do if ply:Team() ~= TEAM_SPECTATOR then pool[#pool + 1] = ply end end
	for i = #pool, 2, -1 do local j = math.random(i) pool[i], pool[j] = pool[j], pool[i] end
	-- (lunatics_side: asked for beforehand by an admin)
	table.sort(pool, function(a, b) return (a.lunWant or 1.5) < (b.lunWant or 1.5) end)
	local sane = math.Clamp(math.Round(#pool / 3), 1, math.max(#pool - 1, 1))
	local base = zb:GetRandomSpawn()
	if isentity(base) then base = IsValid(base) and base:GetPos() or nil end

	for i, ply in ipairs(pool) do
		ply.lunWant = nil
		local ok = i <= sane
		SetSide(ply, ok and SANE or LUNATIC)
		SetLives(ply, ok and 1 or MODE.LUN_LIVES)
		ply.lunMax, ply.lunWas = MODE.LUN_LIVES, nil
		ply:SetupTeam(ok and 1 or 0)
		if ok then
			if not ply:Alive() then ply:Spawn() end
			ply:SetPlayerClass()
			if base then hg.tpPlayer(base, ply, i, 0) end
			ply:Give("weapon_hands_sh")
			ply:Freeze(true)
			ply.lunFrozen = true
		else
			Offer(ply)
			if ply:Alive() then ply:KillSilent() end
			ply.viewmode, ply.chosenSpectEntity = 1, nil
		end
		TellSide(ply)
	end
	MODE.LunSane, MODE.LunSpent = sane, 0
	timer.Simple(0.3, WatchAll)
end

function MODE:GiveEquipment() end

function MODE:RoundStart()
	MODE.LunOutAt = CurTime() + MODE.LUN_PREP
	MODE.LunBegan = CurTime()
	SetGlobalFloat("lun_out_at", MODE.LunOutAt)
	for i, ply in ipairs(Side(SANE)) do
		if not ply:Alive() then ply:Spawn() ply:SetPlayerClass() end
		Unfreeze(ply)
		SaneKit(ply)
		if i == 1 then Boards(ply:GetPos(), math.Clamp(#Side(SANE) * 3 + 3, 6, 18)) end
	end
	MODE.LunGift = CurTime() + 24
	for _, ply in ipairs(Side(LUNATIC)) do if ply:Alive() then ply:KillSilent() end end
	timer.Create("Lunatics_Tick", 0.25, 0, function() MODE:LunTick() end)
end

function MODE:OpenDoors()
	if Out() then return end
	MODE.LunOut, MODE.LunOutAt, MODE.LunNext = true, CurTime(), CurTime() + MODE.LUN_FIRST
	SetGlobalFloat("lun_out_at", MODE.LunOutAt)
	local spot = LunaticSpot()
	for i, ply in ipairs(Side(LUNATIC)) do LetOut(ply, spot, i) end
	net.Start("lun_out")
	net.Broadcast()
end

function MODE:LunTick()
	if not MODE.LunActive() or zb.ROUND_STATE ~= 1 then timer.Remove("Lunatics_Tick") return end
	local now = CurTime()
	-- somebody who joined after it began: one more lunatic
	-- (the gamemode leaves them in no team at all, so that is nothing to wait for)
	for _, ply in player.Iterator() do
		if (ply.lunSide or 0) == 0 and not ply.initialspawn and ply:Team() ~= TEAM_SPECTATOR and ply:Team() ~= TEAM_CONNECTING then
			SetSide(ply, LUNATIC)
			SetLives(ply, MODE.LUN_LIVES)
			ply.lunMax = MODE.LUN_LIVES
			Offer(ply)
			if ply:Alive() then ply:KillSilent() end
			if Out() then SetBack(ply, now + 3) end
			TellSide(ply)
		end
	end
	WatchAll()
	if not Out() then
		-- one crate for the work, before anybody knocks
		if MODE.LunGift and now >= MODE.LunGift then
			MODE.LunGift = nil
			local who = SomeSane()
			if IsValid(who) and Crate(who, Exists(TOOLS)) then Say(4) end
		end
		if now >= (MODE.LunOutAt or 0) then self:OpenDoors() end
		return
	end
	if MODE.LunNext and now >= MODE.LunNext then
		MODE.LunNext = now + math.Rand(36, 48)
		self:LunEvent()
	end
	-- the last one: a full magazine and a heart that will not calm down
	if not MODE.LunLast and (MODE.LunSane or 1) > 1 and Alive(Side(SANE)) == 1 then
		local who = SomeSane()
		if IsValid(who) then
			MODE.LunLast = true
			who:GiveAmmo(16, ".22 Long Rifle", true)
			if who.organism then who.organism.adrenalineAdd = math.max(who.organism.adrenalineAdd or 0, 2) end
			Say(3, 0, who)
		end
	end
	local spot, n
	for _, ply in ipairs(Side(LUNATIC)) do
		if ply:Alive() then
			-- (the appearance can be put back on a while after a spawn)
			if (ply.lunGown or 0) < now and istable(ply.CurAppearance) and ply.CurAppearance.lunWorn ~= ply:GetModel() then
				ply.lunGown = now + 2
				Gown(ply)
			end
			-- (whoever burns or paints finds another one after a while)
			local mind = MODE.LUN_MINDS[ply:GetNWInt("lun_mind", 0)]
			if mind and mind.again then
				if ply:HasWeapon(mind.again) then ply.lunAgain = nil
				else
					ply.lunAgain = ply.lunAgain or now + 14
					if now >= ply.lunAgain and weapons.GetStored(mind.again) then
						ply.lunAgain = nil
						local w = ply:Give(mind.again)
						if IsValid(w) then w.DontEquipInstantly = true end
					end
				end
			end
			if now >= (ply.lunLaugh or 0) then
				ply.lunLaugh = now + (GetGlobalFloat("lun_moon", 0) > now and math.Rand(2, 5) or math.Rand(7, 18))
				local org = ply.organism
				if not (org and org.otrub) then
					hg.GetCurrentCharacter(ply):EmitSound(LAUGHS[math.random(#LAUGHS)], 78, math.random(92, 122), 0.9, CHAN_VOICE)
				end
			end
		elseif ply.lunBack and now >= ply.lunBack then
			spot, n = spot or LunaticSpot(), (n or 0) + 1
			LetOut(ply, spot, n)
		end
	end
end

hook.Add("HomigradDamage", "Lunatics_Hit", function(ply, dmg)
	if not MODE.LunActive() or not IsValid(ply) or ply.lunSide ~= LUNATIC then return end
	local by = dmg:GetAttacker()
	if IsValid(by) and by:IsPlayer() and by.lunSide == SANE then ply.lunHitBy, ply.lunHitAt = by, CurTime() end
end)

hook.Add("PlayerDeath", "Lunatics_Death", function(ply, _, by)
	if not MODE.LunActive() or zb.ROUND_STATE ~= 1 then return end
	if ply.lunSide == SANE then timer.Simple(2.5, function() GoMad(ply) end) return end
	if ply.lunSide ~= LUNATIC or not Out() then return end
	SetLives(ply, math.max((ply.lunLives or 1) - 1, 0))
	MODE.LunSpent = (MODE.LunSpent or 0) + 1
	-- whoever put them down finds a few rounds and nails on them
	local who = IsValid(by) and by:IsPlayer() and by ~= ply and by or ply.lunHitBy and CurTime() - (ply.lunHitAt or 0) < 20 and ply.lunHitBy
	if IsValid(who) and who.lunSide == SANE and who:Alive() then
		who:GiveAmmo(4, ".22 Long Rifle", true)
		who:GiveAmmo(2, "Nails", true)
	end
	ply.lunHitBy = nil
	local wep = ply:GetActiveWeapon()
	if by == ply or IsValid(wep) and wep:GetClass() == "weapon_bombvest" then MODE.LunBlown = (MODE.LunBlown or 0) + 1 end
	if ply.lunLives > 0 then
		Offer(ply)
		SetBack(ply, CurTime() + MODE.LUN_BACK)
		TellSide(ply)
	end
end)

function MODE:CheckAlivePlayers() return { [0] = Alive(Side(LUNATIC)), [1] = Alive(Side(SANE)) } end

function MODE:ShouldRoundEnd()
	local sane, mad = Side(SANE), Side(LUNATIC)
	if #sane == 0 or #mad == 0 then return true end
	if Alive(sane) == 0 then return true end
	if Out() and Alive(mad) == 0 then
		for _, ply in ipairs(mad) do if (ply.lunLives or 0) > 0 then return end end
		return true
	end
end

function MODE:EndRound()
	local sane, mad = Side(SANE), Side(LUNATIC)
	local left = {}
	for _, ply in ipairs(sane) do if ply:Alive() then left[#left + 1] = ply end end
	local won = #left > 0 and SANE or LUNATIC
	local spent = MODE.LunSpent or 0
	net.Start("lun_end")
	net.WriteUInt(won, 2)
	net.WriteUInt(math.min(MODE.LunSane or #sane, 127), 7)
	net.WriteUInt(math.min(spent, 1023), 10)
	net.WriteUInt(math.min(MODE.LunBlown or 0, 1023), 10)
	net.WriteUInt(math.Clamp(math.Round(CurTime() - (MODE.LunOutAt or CurTime())), 0, 4095), 12)
	net.WriteUInt(math.min(#left, 127), 7)
	for i = 1, math.min(#left, 127) do net.WriteEntity(left[i]) end
	net.Broadcast()
	MODE.LunBlown = 0
	timer.Remove("Lunatics_Tick")
	for _, ply in ipairs(won == SANE and sane or mad) do
		ply:GiveExp(math.random(15, 30))
		ply:GiveSkill(math.Rand(0.1, 0.15))
	end
	for _, ply in player.Iterator() do SetBack(ply, nil) end
end

-- lunatics_side sane|lunatic [name]: what somebody is in the next round (admins)
concommand.Add("lunatics_side", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local target = ply
	if args[2] and args[2] ~= "" then
		target = nil
		for _, v in player.Iterator() do if string.find(string.lower(v:Nick()), string.lower(args[2]), 1, true) then target = v break end end
	end
	local want = ({ sane = 1, lunatic = 2 })[args[1] or ""]
	if IsValid(target) and want then target.lunWant = want end
	local msg = IsValid(target) and want and (target:Nick() .. " will be " .. args[1] .. " in the next Lunatic Invasion.") or "lunatics_side sane | lunatic [player name]"
	if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, msg) else print(msg) end
end)
-- lunatics_event [dark | meds | moon | visit]: the next announcement now (admins)
concommand.Add("lunatics_event", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	if not MODE.LunActive() or zb.ROUND_STATE ~= 1 or not Out() then return end
	local n
	for i, ev in ipairs(MODE.LUN_EVENTS) do if ev.id == args[1] then n = i end end
	MODE:LunEvent(n)
end)
-- lunatics_out: opens the doors now (admins)
concommand.Add("lunatics_out", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end
	if MODE.LunActive() and zb.ROUND_STATE == 1 and not Out() then MODE.LunOutAt = CurTime() SetGlobalFloat("lun_out_at", CurTime()) end
end)