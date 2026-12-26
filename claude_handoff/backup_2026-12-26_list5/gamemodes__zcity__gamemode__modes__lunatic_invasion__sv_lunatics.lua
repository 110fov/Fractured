local MODE = MODE

util.AddNetworkString("lun_start") -- s->c: side, lives, what they will carry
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
	MODE.LunOut, MODE.LunOutAt = nil, nil
	SetGlobalFloat("lun_out_at", 0)
	for _, ply in player.Iterator() do
		Unfreeze(ply)
		SetSide(ply, 0)
		SetBack(ply, nil)
		ply.lunKit, ply.lunBlown = nil, 0
	end
end
hook.Add("ZB_PreRoundStart", "Lunatics_Reset", Reset)

local function Exists(list)
	local out = {}
	for _, c in ipairs(list) do if weapons.GetStored(c) then out[#out + 1] = c end end
	return out
end

-- one roll of the dice: a knife, two or three different bombs, some armour
local function Roll()
	local kit = {}
	local knives, bombs = Exists(KNIVES), Exists(BOMBS)
	if #knives > 0 then kit[1] = knives[math.random(#knives)] end
	for _ = 1, math.random(2, 3) do
		if #bombs > 0 then kit[#kit + 1] = table.remove(bombs, math.random(#bombs)) end
	end
	kit[#kit + 1] = "weapon_bombvest"
	kit[#kit + 1] = "weapon_hg_bugbait"
	local worn = {}
	if math.random() < 0.8 then worn[#worn + 1] = VESTS[math.random(#VESTS)] end
	if math.random() < 0.75 then worn[#worn + 1] = HELMETS[math.random(#HELMETS)] end
	if math.random() < 0.35 then worn[#worn + 1] = MASKS[math.random(#MASKS)] end
	if #worn == 0 then worn[1] = VESTS[math.random(#VESTS)] end
	return { weps = kit, armor = worn }
end

local function TellSide(ply)
	local kit = ply.lunKit
	net.Start("lun_start")
	net.WriteUInt(ply.lunSide or 0, 2)
	net.WriteUInt(kit and #kit.weps or 0, 4)
	if kit then for _, c in ipairs(kit.weps) do net.WriteString(c) end end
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
	zb.GiveRole(ply, "Lunatic", Color(196, 120, 40))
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
	ply.lunKit = nil
	SetBack(ply, nil)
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
		ply:SetupTeam(ok and 1 or 0)
		if ok then
			if not ply:Alive() then ply:Spawn() end
			ply:SetPlayerClass()
			if base then hg.tpPlayer(base, ply, i, 0) end
			ply:Give("weapon_hands_sh")
			ply:Freeze(true)
			ply.lunFrozen = true
		else
			ply.lunKit = Roll()
			if ply:Alive() then ply:KillSilent() end
			ply.viewmode, ply.chosenSpectEntity = 1, nil
		end
		TellSide(ply)
	end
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
	end
	for _, ply in ipairs(Side(LUNATIC)) do if ply:Alive() then ply:KillSilent() end end
	timer.Create("Lunatics_Tick", 0.25, 0, function() MODE:LunTick() end)
end

function MODE:OpenDoors()
	if Out() then return end
	MODE.LunOut, MODE.LunOutAt = true, CurTime()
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
	for _, ply in player.Iterator() do
		if (ply.lunSide or 0) == 0 and ply:Team() ~= TEAM_SPECTATOR and ply:Team() ~= TEAM_CONNECTING and ply:Team() ~= TEAM_UNASSIGNED then
			SetSide(ply, LUNATIC)
			SetLives(ply, MODE.LUN_LIVES)
			ply.lunKit = Roll()
			if ply:Alive() then ply:KillSilent() end
			if Out() then SetBack(ply, now + 3) end
			TellSide(ply)
		end
	end
	WatchAll()
	if not Out() then
		if now >= (MODE.LunOutAt or 0) then self:OpenDoors() end
		return
	end
	local spot, n
	for _, ply in ipairs(Side(LUNATIC)) do
		if ply:Alive() then
			-- (the appearance can be put back on a while after a spawn)
			if (ply.lunGown or 0) < now and istable(ply.CurAppearance) and ply.CurAppearance.lunWorn ~= ply:GetModel() then
				ply.lunGown = now + 2
				Gown(ply)
			end
			if now >= (ply.lunLaugh or 0) then
				ply.lunLaugh = now + math.Rand(7, 18)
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

hook.Add("PlayerDeath", "Lunatics_Death", function(ply, _, by)
	if not MODE.LunActive() or zb.ROUND_STATE ~= 1 or ply.lunSide ~= LUNATIC or not Out() then return end
	SetLives(ply, math.max((ply.lunLives or 1) - 1, 0))
	local wep = ply:GetActiveWeapon()
	if by == ply or IsValid(wep) and wep:GetClass() == "weapon_bombvest" then MODE.LunBlown = (MODE.LunBlown or 0) + 1 end
	if ply.lunLives > 0 then
		ply.lunKit = Roll()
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
	local spent = 0
	for _, ply in ipairs(mad) do spent = spent + MODE.LUN_LIVES - (ply.lunLives or 0) end
	net.Start("lun_end")
	net.WriteUInt(won, 2)
	net.WriteUInt(math.min(#sane, 127), 7)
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
-- lunatics_out: opens the doors now (admins)
concommand.Add("lunatics_out", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end
	if MODE.LunActive() and zb.ROUND_STATE == 1 and not Out() then MODE.LunOutAt = CurTime() SetGlobalFloat("lun_out_at", CurTime()) end
end)