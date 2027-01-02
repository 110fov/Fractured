local MODE = MODE

for _, n in ipairs({
	"vip_start", -- s->c: your side, who you are up against, what you carry
	"vip_perk",  -- s->c: the three things to pick from; c->s: which
	"vip_got",   -- s->c: what it was
	"vip_eyes",  -- s->c: where the assassins are (only to those who may know)
	"vip_seen",  -- s->c: where the VIP was seen (to the assassins)
	"vip_call",  -- c->s, s->c: somebody calls something out
	"vip_down",  -- s->c: a bodyguard or an assassin is out of it
	"vip_hit",   -- s->c: the VIP was hit (the kill cam keeps that moment)
	"vip_end",   -- s->c: how it went
}) do util.AddNetworkString(n) end

local VIP, GUARD, KILLER = 1, 2, 3
local PISTOLS = { "weapon_cz75", "weapon_fn45", "weapon_glock17", "weapon_hk_usp", "weapon_m1911", "weapon_m9beretta", "weapon_p22", "weapon_p99", "weapon_pl15", "weapon_px4beretta", "weapon_tokarev", "weapon_hardballer" }
local RIFLES = { "weapon_ar15", "weapon_mini14", "weapon_sr25", "weapon_sok94", "weapon_vpo136", "weapon_vpo209" }
local SHOTGUNS = { "weapon_remington870", "weapon_m590a1", "weapon_nova" }
local GREYS = { Color(26, 26, 28), Color(44, 44, 47), Color(74, 75, 78), Color(112, 113, 115), Color(158, 158, 158), Color(212, 211, 207) }
local BLUE = Color(24, 116, 255)

-- lies around for the ones who look for it: nothing that shoots
local LOOT = {
	{ 16, "weapon_bandage_sh" }, { 8, "weapon_bigbandage_sh" }, { 8, "weapon_tourniquet" }, { 8, "weapon_painkillers" }, { 4, "weapon_medkit_sh" },
	{ 8, "weapon_smallconsumable" }, { 5, "weapon_bigconsumable" }, { 6, "hg_flashlight" }, { 5, "weapon_ducttape" }, { 4, "weapon_hg_smokenade_tpik" }, { 4, "weapon_pocketknife" },
	{ 0.9, "weapon_morphine" }, { 0.7, "weapon_fentanyl" }, { 0.6, "weapon_heroin" }, { 0.8, "weapon_ketamine" }, { 0.6, "weapon_thebaine" }, { 0.6, "weapon_oxymorphone" }, { 0.8, "weapon_adrenaline" }, { 0.7, "weapon_naloxone" },
}
function MODE:GetLootTable() return LOOT end

local cvGuards = CreateConVar("zb_vip_guards_end", "0", FCVAR_ARCHIVE + FCVAR_NOTIFY, "VIP mode: 1 = the round is over once all bodyguards are dead (the VIP being alive, their side wins). 0 = it goes on for as long as the VIP lives", 0, 1)

local S = {} -- this round

---------------------------------------------------------------------------
-- who is who
---------------------------------------------------------------------------
local function Side(n)
	local t = {}
	for _, ply in player.Iterator() do if ply.vipSide == n and ply:Team() ~= TEAM_SPECTATOR then t[#t + 1] = ply end end
	return t
end
local function TeamOf(ply) local s = ply.vipSide or 0 return s == 0 and 0 or s == KILLER and 2 or 1 end
local function OfTeam(n)
	local t = {}
	for _, ply in player.Iterator() do if TeamOf(ply) == n and ply:Team() ~= TEAM_SPECTATOR then t[#t + 1] = ply end end
	return t
end
local function Alive(list)
	local n = 0
	for _, ply in ipairs(list) do if ply:Alive() then n = n + 1 end end
	return n
end
local function InPlay() return MODE.VipActive() and zb.ROUND_STATE == 1 end
local function Who(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	local o = hg.RagdollOwner and hg.RagdollOwner(ent)
	if IsValid(o) and o:IsPlayer() then return o end
	o = ent.GetOwner and ent:GetOwner()
	if IsValid(o) and o:IsPlayer() then return o end
end
local function Body(ply)
	local e = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply)
	return IsValid(e) and e or ply
end
local function ShownName(ply)
	local n = ply.GetPlayerName and ply:GetPlayerName() or ""
	return n ~= "" and n or ply:Nick()
end

local function SetSide(ply, n)
	ply.vipSide = n
	ply:SetNWInt("vip_side", n)
end
local function Unfreeze(ply)
	if ply.vipFrozen then ply.vipFrozen = nil ply:Freeze(false) end
end

local function Reset()
	timer.Remove("VIP_Tick")
	S = {}
	SetGlobalInt("vip_done", 0)
	SetGlobalFloat("vip_open", 0)
	SetGlobalFloat("vip_fill", 0)
	SetGlobalInt("vip_state", 0)
	SetGlobalVector("vip_spot", vector_origin)
	SetGlobalEntity("vip_vip", NULL)
	for _, ply in player.Iterator() do
		Unfreeze(ply)
		if ply.vipSide == KILLER then
			ply.hgDrawRate, ply.StaminaExhaustMul = nil, nil
			if ply.organism then ply.organism.recoilmul = 1 end
		end
		SetSide(ply, 0)
	end
end
hook.Add("ZB_PreRoundStart", "VIP_Reset", Reset)

---------------------------------------------------------------------------
-- places
---------------------------------------------------------------------------
local function Samples(n)
	local out, seen = {}, {}
	local function Put(p)
		local key = math.Round(p.x / 60) .. "_" .. math.Round(p.y / 60) .. "_" .. math.Round(p.z / 60)
		if not seen[key] then seen[key] = true out[#out + 1] = p end
	end
	for _ = 1, n do
		local p = zb:GetRandomSpawn()
		if isentity(p) then p = IsValid(p) and p:GetPos() or nil end
		if p then Put(p) end
	end
	-- a map with one room to start from: what can be walked to from there will do as well
	if out[1] and navmesh and navmesh.IsLoaded and navmesh.IsLoaded() then
		local mn, mx = Vector(out[1]), Vector(out[1])
		for _, p in ipairs(out) do for i = 1, 3 do mn[i] = math.min(mn[i], p[i]) mx[i] = math.max(mx[i], p[i]) end end
		if #out < 14 or mn:Distance(mx) < 1500 then
			for _, a in ipairs(navmesh.Find(out[1], 3800, 400, 400) or {}) do
				if a:GetSizeX() > 120 and a:GetSizeY() > 120 and not a:IsUnderwater() then Put(a:GetCenter() + Vector(0, 0, 4)) end
			end
		end
	end
	return out
end

-- the floor in a circle: how much of it is level and free (0..1), and its height
local UP = Vector(0, 0, 1)
local function Ground(pos, radius)
	local mid = util.TraceLine({ start = pos + UP * 40, endpos = pos - UP * 120, mask = MASK_SOLID_BRUSHONLY })
	if mid.StartSolid or not mid.Hit or mid.HitSky or mid.HitNormal.z < 0.9 or bit.band(util.PointContents(mid.HitPos + UP * 4), CONTENTS_WATER) ~= 0 then return 0 end
	local at = mid.HitPos
	local good, all = 0, 0
	for _, k in ipairs({ 0.5, 0.95 }) do
		for i = 0, 11 do
			local a = i / 12 * math.pi * 2
			local out = at + UP * 34 + Vector(math.cos(a), math.sin(a), 0) * radius * k
			all = all + 1
			if not util.TraceLine({ start = at + UP * 34, endpos = out, mask = MASK_SOLID_BRUSHONLY }).Hit then
				local d = util.TraceLine({ start = out, endpos = out - UP * 70, mask = MASK_SOLID_BRUSHONLY })
				if d.Hit and math.abs(d.HitPos.z - at.z) < 12 then good = good + 1 end
			end
		end
	end
	local head = util.TraceLine({ start = at + UP * 10, endpos = at + UP * 84, mask = MASK_SOLID_BRUSHONLY })
	if head.Hit then return 0 end
	return good / all, at
end

-- the two sides start as far from each other as is still fun, and out of sight
local function Starts()
	local pool = Samples(70)
	if #pool == 0 then return end
	local best, a, b
	for _ = 1, 260 do
		local p, q = pool[math.random(#pool)], pool[math.random(#pool)]
		local d = p:Distance(q)
		local s = d < 2600 and d or 2600 - (d - 2600) * 0.35
		if not util.TraceLine({ start = p + UP * 60, endpos = q + UP * 60, mask = MASK_SOLID_BRUSHONLY }).Hit then s = s - 1100 end
		if not best or s > best then best, a, b = s, p, q end
	end
	return a, b
end

local function NextSpot()
	local vip = S.vip
	local from = IsValid(vip) and Body(vip):GetPos() or S.home
	local pool = Samples(60)
	local best, at
	for _, p in ipairs(pool) do
		local flat, ground = Ground(p, MODE.VIP_RADIUS)
		if flat > 0.35 then
			local d = ground:Distance(from)
			-- a walk, not a journey
			local s = -math.abs(d - 1500) + flat * 700 + math.Rand(0, 420)
			if d < 420 then s = s - 1800 end
			for _, was in ipairs(S.spots) do if was:DistToSqr(ground) < 750 * 750 then s = s - 1500 end end
			if S.away and ground:DistToSqr(S.away) < 700 * 700 and #S.spots == 0 then s = s - 900 end
			if not best or s > best then best, at = s, ground end
		end
	end
	return at or pool[1] or from
end

---------------------------------------------------------------------------
-- what they wear and carry
---------------------------------------------------------------------------
local function Exists(list)
	-- (a gun whose model comes with an addon that is not here is a big red ERROR in the hand)
	local out, any = {}, {}
	for _, c in ipairs(list) do
		local w = weapons.GetStored(c)
		if w then
			any[#any + 1] = c
			local m = w.WorldModelFake or w.WorldModel
			if not isstring(m) or m == "" or file.Exists(m, "GAME") then out[#out + 1] = c end
		end
	end
	return #out > 0 and out or any
end
local function Quiet(ply, fn)
	ply:SetSuppressPickupNotices(true)
	ply.noSound = true
	local ok, err = pcall(fn)
	if not ok then ErrorNoHalt("[vip] " .. tostring(err) .. "\n") end
	ply:SetSuppressPickupNotices(false)
	timer.Simple(0.2, function() if IsValid(ply) then ply.noSound = false end end)
end
local function InHand(ply, class)
	for _, t in ipairs({ 0, 0.3 }) do
		timer.Simple(t, function() if IsValid(ply) and ply:Alive() and ply:HasWeapon(class) then ply:SelectWeapon(class) end end)
	end
end
local function Light(ply)
	local inv = ply:GetNetVar("Inventory", {}) or {}
	inv["Weapons"] = inv["Weapons"] or {}
	inv["Weapons"]["hg_flashlight"] = true
	inv["Weapons"]["hg_sling"] = true
	ply:SetNetVar("Inventory", inv)
end

-- the best silencer that fits it
local function Silence(ply, wep)
	local fits = IsValid(wep) and wep.availableAttachments and wep.availableAttachments.barrel
	if not istable(fits) then return end
	local got
	for _, d in pairs(fits) do
		if istable(d) and isstring(d[1]) and d[1]:StartWith("supressor") and (not got or d[1] == "supressor4") then got = d[1] end
	end
	if got then hg.AddAttachmentForce(ply, wep, got) end
end
local function Gun(ply, class, mags)
	local w = ply:Give(class)
	if IsValid(w) then ply:GiveAmmo(w:GetMaxClip1() * mags, w:GetPrimaryAmmoType(), true) end
	return w
end

-- plain cloth in one colour from head to foot
local function Wear(ply, col, masks)
	if not IsValid(ply) or not ply:Alive() then return end
	local AP, cur = hg.Appearance, ply.CurAppearance
	local key = ply:GetModel() .. tostring(col)
	if AP and AP.ForceApplyAppearance and istable(cur) and istable(cur.AClothes) and cur.vipWorn ~= key then
		local def = AP.PlayerModels and (AP.PlayerModels[1][cur.AModel] or AP.PlayerModels[2][cur.AModel])
		if istable(def) and string.lower(def.mdl or "") == string.lower(ply:GetModel() or "") then
			local look = table.Copy(cur)
			look.AClothes = { main = "normal", pants = "normal", boots = "normal" }
			look.AColor = Color(col.r, col.g, col.b)
			hg.Cloth.Team(look, col)
			look.vipWorn = key
			pcall(AP.ForceApplyAppearance, ply, look, true)
		end
	end
	if hg.PlainCloth then hg.PlainCloth(ply) end
	local v = Vector(col.r / 255, col.g / 255, col.b / 255)
	ply:SetPlayerColor(v)
	ply:SetNWVector("PlayerColor", v)
	if masks then ply:SetNetVar("Accessories", masks) end
end
local function Dress(ply)
	if ply.vipSide == VIP then
		Wear(ply, BLUE)
		-- no mask on the VIP, masks are how the assassins are told apart (glasses are fine)
		local worn, keep = ply:GetNetVar("Accessories"), {}
		if isstring(worn) then worn = { worn } end
		if istable(worn) then
			for _, n in ipairs(worn) do
				local d = hg.Accessories and hg.Accessories[n]
				local low = string.lower(tostring(n))
				local eyes = low:find("glass", 1, true) or low:find("aviator", 1, true)
				if d and (d.placement == "face" or d.placement == nil) and not eyes and n ~= "none" and not low:find("earmuff", 1, true) then else keep[#keep + 1] = n end
			end
			if #keep < #worn then ply:SetNetVar("Accessories", hg.Cloth.Worn(keep, worn.colors)) end
		end
	elseif ply.vipSide == KILLER then Wear(ply, ply.vipGrey or GREYS[1], { ply.vipMask or "arctic_balaclava" }) end
end

local function Kit(ply)
	local side = ply.vipSide
	Quiet(ply, function()
		ply:SetPlayerClass(side == GUARD and "police" or nil)
		ply:StripWeapons()
		ply:Give("weapon_hands_sh")
		local main
		if side == VIP then
			main = Gun(ply, ply.vipGun, 3)
			Silence(ply, main)
			for _, c in ipairs({ "weapon_medkit_sh", "weapon_bigbandage_sh", "weapon_fentanyl" }) do ply:Give(c) end
		elseif side == GUARD then
			main = Gun(ply, ply.vipGun, 4)
			for _, c in ipairs({ "weapon_medkit_sh", "weapon_bigbandage_sh", "weapon_painkillers", "weapon_bloodbag" }) do ply:Give(c) end
			for _, a in ipairs({ "vest2", "helmet3" }) do hg.AddArmor(ply, { a }) end
			if ply.SyncArmor then ply:SyncArmor() end
		else
			main = Gun(ply, ply.vipGun, 4)
			Silence(ply, main)
			for _, c in ipairs({ "weapon_bandage_sh", "weapon_painkillers" }) do ply:Give(c) end
		end
		Light(ply)
		if IsValid(main) then InHand(ply, main:GetClass()) end
	end)
	zb.GiveRole(ply, MODE.VIP_ROLES[side], side == VIP and BLUE or side == GUARD and Color(70, 104, 170) or Color(150, 150, 150))
	-- (their own look comes back a moment after a spawn)
	for _, t in ipairs({ 0, 0.3, 1.2, 2.5, 4.5 }) do timer.Simple(t, function() if IsValid(ply) and MODE.VipActive() then Dress(ply) end end) end
end

-- an assassin's body: kept up, other things write to it too
local function Assassin(ply)
	ply.hgDrawRate = 0.5
	ply.StaminaExhaustMul = 0.5
	if ply.organism then ply.organism.recoilmul = 0.5 end
end

---------------------------------------------------------------------------
-- the start
---------------------------------------------------------------------------
function MODE:CanLaunch()
	local n = 0
	for _, ply in player.Iterator() do if ply:Team() ~= TEAM_SPECTATOR then n = n + 1 end end
	return n >= (GetConVar("zb_dev"):GetBool() and 2 or 4)
end

local function Tell(ply)
	net.Start("vip_start")
	net.WriteUInt(ply.vipSide or 0, 2)
	net.WriteEntity(S.vip or NULL)
	net.WriteString(IsValid(S.vip) and ShownName(S.vip) or "")
	net.WriteString(ply.vipGun or "")
	net.WriteUInt(#Side(GUARD), 6)
	net.WriteUInt(#Side(KILLER), 6)
	net.Send(ply)
end

function MODE:Intermission()
	game.CleanUpMap()
	Reset()
	S = { spots = {}, hits = {}, dealt = {}, shots = {}, taken = 0, began = CurTime() }
	local pool = {}
	for _, ply in player.Iterator() do if ply:Team() ~= TEAM_SPECTATOR then pool[#pool + 1] = ply end end
	for i = #pool, 2, -1 do local j = math.random(i) pool[i], pool[j] = pool[j], pool[i] end
	-- (vip_side: asked for beforehand by an admin)
	table.sort(pool, function(a, b) return (a.vipWant or 1.5) < (b.vipWant or 1.5) end)
	-- always fewer around the VIP than there are assassins
	local n = #pool
	local team = n < 4 and 1 or n == 4 and 2 or math.floor((n - 1) / 2)
	if n == 3 and GetConVar("zb_dev"):GetBool() then team = 2 end
	local home, away = Starts()
	S.home, S.away = home, away
	local pistols, rifles, shotguns = Exists(PISTOLS), Exists(RIFLES), Exists(SHOTGUNS)
	for i, ply in ipairs(pool) do
		ply.vipWant = nil
		local side = i == 1 and VIP or i <= team and GUARD or KILLER
		SetSide(ply, side)
		ply:SetupTeam(side == KILLER and 0 or 1)
		if not ply:Alive() then ply:Spawn() end
		local list = side == VIP and shotguns or side == GUARD and rifles or pistols
		ply.vipGun = list[math.random(math.max(#list, 1))] or "weapon_glock17"
		if side == KILLER then
			ply.vipGrey = GREYS[math.random(#GREYS)]
			ply.vipMask = math.random(2) == 1 and "arctic_balaclava" or "phoenix_balaclava"
		end
		ply:SetPlayerClass(side == GUARD and "police" or nil)
		local spot = side == KILLER and away or home
		if spot then hg.tpPlayer(spot, ply, i, 0) end
		ply:Give("weapon_hands_sh")
		ply:Freeze(true)
		ply.vipFrozen = true
		if side == VIP then S.vip = ply SetGlobalEntity("vip_vip", ply) end
		for _, t in ipairs({ 0, 0.5, 1.5 }) do timer.Simple(t, function() if IsValid(ply) and MODE.VipActive() then Dress(ply) end end) end
	end
	for _, ply in ipairs(pool) do Tell(ply) end
end

function MODE:GiveEquipment() end

function MODE:RoundStart()
	S.began = CurTime()
	for _, n in ipairs({ VIP, GUARD, KILLER }) do
		for _, ply in ipairs(Side(n)) do
			if not ply:Alive() then ply:Spawn() end
			Unfreeze(ply)
			Kit(ply)
		end
	end
	S.guards = #Side(GUARD)
	S.fill = 0
	SetGlobalInt("vip_state", 1)
	SetGlobalFloat("vip_open", CurTime() + MODE.VIP_FIRST)
	timer.Create("VIP_Tick", 0.1, 0, function() MODE:VipTick() end)
end

---------------------------------------------------------------------------
-- the circles. vip_state: 1 the next one is on its way, 2 open, 3 all done
---------------------------------------------------------------------------
local function InCircle(ply, spot, more)
	if not ply:Alive() then return false end
	local p = Body(ply):GetPos()
	local dz = p.z - spot.z
	return dz > -40 and dz < 90 and (p - spot):Length2DSqr() < (MODE.VIP_RADIUS + (more or 0)) ^ 2
end

local function Bring(ply)
	if ply:Alive() then ply:KillSilent() end
	ply:Spawn()
	local vip = S.vip
	local at = IsValid(vip) and vip:GetPos() or S.home
	hg.tpPlayer(at, ply, math.random(2, 6), 0)
	Kit(ply)
end

local PERK = {
	vest = function(vip)
		hg.AddArmor(vip, { "vest1" })
		if vip.SyncArmor then vip:SyncArmor() end
	end,
	eyes = function() S.eyes = CurTime() + 20 end,
	back = function()
		local dead = {}
		for _, p in ipairs(Side(GUARD)) do if not p:Alive() then dead[#dead + 1] = p end end
		if #dead > 0 then Bring(dead[math.random(#dead)]) end
	end,
	heal = function()
		for _, p in ipairs(OfTeam(1)) do
			local o = p:Alive() and p.organism
			if o then
				o.wounds, o.arterialwounds = {}, {}
				p:SetNetVar("wounds", o.wounds)
				p:SetNetVar("arterialwounds", o.arterialwounds)
				o.internalBleed = 0
				o.blood = math.min((o.blood or 5000) + 1600, 5000)
				o.pain = (o.pain or 0) * 0.4
				o.painadd = 0
				if o.shock then o.shock = o.shock * 0.3 end
			end
		end
	end,
	ammo = function()
		for _, p in ipairs(OfTeam(1)) do
			local w = p:Alive() and p:GetWeapon(p.vipGun or "")
			if IsValid(w) then p:GiveAmmo(w:GetMaxClip1() * 2, w:GetPrimaryAmmoType(), true) end
		end
	end,
}
local FITS = {
	vest = function(vip) return not (vip:GetNetVar("Armor", {}) or {}).torso end,
	back = function() for _, p in ipairs(Side(GUARD)) do if not p:Alive() then return true end end end,
	heal = function()
		for _, p in ipairs(OfTeam(1)) do
			local o = p:Alive() and p.organism
			if o and ((o.blood or 5000) < 4700 or (o.bleed or 0) > 0 or (o.internalBleed or 0) > 0 or (o.pain or 0) > 25) then return true end
		end
	end,
}

local function Offer(vip)
	local list = {}
	for _, k in ipairs(MODE.VIP_PERK_KEYS) do if not FITS[k] or FITS[k](vip) then table.insert(list, math.random(#list + 1), k) end end
	-- somebody back from the dead, or help for the wounded, is always among them
	table.sort(list, function(a, b) return (a == "back" and 2 or a == "heal" and 1 or 0) > (b == "back" and 2 or b == "heal" and 1 or 0) end)
	S.offer = {}
	for i = 1, math.min(3, #list) do S.offer[i] = list[i] end
	S.offerEnd = CurTime() + MODE.VIP_NEXT
	net.Start("vip_perk")
	net.WriteUInt(#S.offer, 2)
	for _, k in ipairs(S.offer) do net.WriteString(k) end
	net.WriteFloat(S.offerEnd)
	net.Send(vip)
end
local function Take(i)
	local k = S.offer and S.offer[i]
	S.offer = nil
	if not k or not IsValid(S.vip) or not S.vip:Alive() then return end
	PERK[k](S.vip)
	net.Start("vip_got")
	net.WriteString(k)
	net.Send(OfTeam(1))
end
net.Receive("vip_perk", function(_, ply)
	if InPlay() and ply == S.vip and S.offer then Take(math.Clamp(net.ReadUInt(2), 1, #S.offer)) end
end)

local function Spotted(why)
	local vip = S.vip
	if not IsValid(vip) then return end
	net.Start("vip_seen")
	net.WriteVector(Body(vip):GetPos())
	net.WriteBool(why == true)
	net.Send(OfTeam(2))
end

function MODE:VipTick()
	if not InPlay() then timer.Remove("VIP_Tick") return end
	local now, vip = CurTime(), S.vip
	-- somebody who joined after it began: the assassins can use them, but only from the
	-- next round on. Until then they watch
	for _, ply in ipairs(Side(KILLER)) do if ply:Alive() then Assassin(ply) end end
	for _, ply in ipairs(OfTeam(1)) do
		if ply.vipSide == VIP and ply:Alive() and (ply.vipDress or 0) < now and istable(ply.CurAppearance) and not ply.CurAppearance.vipWorn then
			ply.vipDress = now + 2
			Dress(ply)
		end
	end
	if S.eyes and now < S.eyes and now >= (S.nextEyes or 0) then
		S.nextEyes = now + 0.25
		net.Start("vip_eyes", true)
		local list = {}
		for _, p in ipairs(Side(KILLER)) do if p:Alive() then list[#list + 1] = p end end
		net.WriteUInt(math.min(#list, 63), 6)
		for i = 1, math.min(#list, 63) do net.WriteUInt(list[i]:EntIndex(), 8) net.WriteVector(Body(list[i]):GetPos()) end
		net.Send(OfTeam(1))
	end
	-- how the VIP is doing, for the ones who look after them
	if IsValid(vip) and now >= (S.nextCond or 0) then
		S.nextCond = now + 0.4
		local o = vip.organism or {}
		local bled = (o.bleed or 0) > 0.2 or (o.internalBleed or 0) > 0.05 or istable(o.arterialwounds) and #o.arterialwounds > 0
		SetGlobalInt("vip_cond", not vip:Alive() and 4 or (o.blood or 5000) < 2600 and 4 or o.otrub and 3 or bled and 2 or ((o.pain or 0) > 12 or (o.blood or 5000) < 4300) and 1 or 0)
		SetGlobalFloat("vip_pulse", vip:Alive() and math.Round(o.heartbeat or o.pulse or 75) or 0)
	end
	if S.offer and now >= S.offerEnd then Take(math.random(#S.offer)) end
	if not IsValid(vip) or not vip:Alive() then return end

	local state = GetGlobalInt("vip_state", 0)
	if state == 1 then
		if now >= GetGlobalFloat("vip_open", 0) then
			local at = NextSpot()
			S.spots[#S.spots + 1] = at
			S.fill, S.seenAt = 0, now + MODE.VIP_IDLE
			SetGlobalVector("vip_spot", at)
			SetGlobalFloat("vip_fill", 0)
			SetGlobalInt("vip_state", 2)
		end
	elseif state == 2 then
		local at = GetGlobalVector("vip_spot")
		local dt = now - (S.last or now)
		local inside = InCircle(vip, at) and not (vip.organism and vip.organism.otrub)
		local foe = false
		for _, p in ipairs(Side(KILLER)) do if InCircle(p, at) and not (p.organism and p.organism.otrub) then foe = true break end end
		-- one of them in it as well: it stands still. Left alone it slowly empties
		if inside and not foe then
			-- people around you make it go a little faster
			local with = 0
			for _, p in ipairs(Side(GUARD)) do if InCircle(p, at, 60) then with = with + 1 end end
			S.fill = math.min(S.fill + dt / MODE.VIP_FILL * (1 + math.min(with, 3) * 0.12), 1)
			S.seenAt = now + MODE.VIP_IDLE
			if not S.warned then S.warned = true Spotted(true) end
		elseif not inside then
			S.fill = math.max(S.fill - dt / MODE.VIP_FILL * 0.35, 0)
		end
		SetGlobalFloat("vip_fill", math.Round(S.fill, 3))
		SetGlobalInt("vip_in", inside and (foe and 2 or 1) or foe and 3 or 0)
		if now >= S.seenAt then S.seenAt = now + 25 Spotted() end
		if S.fill >= 1 then
			local done = GetGlobalInt("vip_done", 0) + 1
			SetGlobalInt("vip_done", done)
			SetGlobalInt("vip_in", 0)
			S.warned = nil
			vip:GiveExp(8)
			if done >= MODE.VIP_SPOTS then
				S.safe = true
				SetGlobalInt("vip_state", 3)
			else
				SetGlobalInt("vip_state", 1)
				SetGlobalFloat("vip_open", now + MODE.VIP_NEXT)
				Offer(vip)
			end
		end
	end
	S.last = now
end

net.Receive("vip_call", function(_, ply)
	local what, pos, on = net.ReadUInt(3), net.ReadVector(), net.ReadEntity()
	if not InPlay() or not ply:Alive() or TeamOf(ply) == 0 or (ply.vipCall or 0) > CurTime() or not MODE.VIP_CALLS[what] then return end
	if ply.organism and ply.organism.otrub then return end
	ply.vipCall = CurTime() + 0.7
	net.Start("vip_call")
	net.WriteUInt(what, 3)
	net.WriteEntity(ply)
	net.WriteVector(pos)
	net.WriteEntity(on)
	net.Send(OfTeam(TeamOf(ply)))
end)

---------------------------------------------------------------------------
-- hits
---------------------------------------------------------------------------
hook.Add("EntityTakeDamage", "VIP_Mates", function(target, dmg)
	if not InPlay() then return end
	local v = Who(target)
	if not v or TeamOf(v) == 0 then return end
	local a = Who(dmg:GetAttacker())
	if a and a ~= v and TeamOf(a) == TeamOf(v) then return true end
end)

local KIND = {
	{ DMG_BURN, "Fire" }, { DMG_BLAST, "Explosion" }, { DMG_BULLET, "Shot" }, { DMG_BUCKSHOT, "Shot" }, { DMG_SLASH, "Cut" }, { DMG_FALL, "Fall" }, { DMG_CLUB, "Blow" }, { DMG_CRUSH, "Impact" }, { DMG_VEHICLE, "Run over" },
}
local function KindOf(dmg)
	for _, k in ipairs(KIND) do if dmg:IsDamageType(k[1]) then return k[2] end end
	return "Hurt"
end
local function WepName(a, dmg)
	local w = dmg:GetInflictor()
	if not IsValid(w) or not w:IsWeapon() then w = IsValid(a) and a:GetActiveWeapon() or nil end
	return IsValid(w) and (w.PrintName or w:GetClass()) or ""
end

hook.Add("HomigradDamage", "VIP_Hits", function(ent, dmg, hitgroup, ent2, harm)
	if not MODE.VipActive() or not dmg or not S.hits then return end
	local v = Who(ent) or Who(ent2)
	if not v then return end
	local a = Who(dmg:GetAttacker())
	-- what the weapon does, not what the organs make of it (that runs into thousands)
	local amount = math.max(hg.RawHitDamage and hg.RawHitDamage(dmg) or dmg:GetDamage(), 0)
	if amount <= 0.5 then return end
	amount = math.min(amount, 400)
	if a == S.vip and a ~= v and TeamOf(v) == 2 then S.dealt[v] = (S.dealt[v] or 0) + amount end
	if v ~= S.vip or S.died and CurTime() > S.died + 0.1 then return end
	S.taken = S.taken + amount
	local now = CurTime()
	local last = S.hits[#S.hits]
	if last and last.by == a and now - last.t < 0.04 and last.group == hitgroup then -- one shell, many pellets
		last.dmg, last.n = last.dmg + amount, last.n + 1
		return
	end
	local h = { t = now, by = a, name = IsValid(a) and a ~= v and ShownName(a) or "", group = hitgroup or 0, dmg = amount, n = 1, kind = KindOf(dmg), wep = IsValid(a) and a ~= v and WepName(a, dmg) or "", pos = dmg:GetDamagePosition(), dir = dmg:GetDamageForce():GetNormalized() }
	h.far = IsValid(a) and a ~= v and a:GetPos():Distance(v:GetPos()) or 0
	if hg.DeathReportSpot then h.x, h.y = hg.DeathReportSpot(IsValid(ent2) and ent2 or Body(v), h.pos, h.group) end
	S.hits[#S.hits + 1] = h
	if now >= (S.told or 0) then
		S.told = now + 0.25
		net.Start("vip_hit")
		net.WriteFloat(now)
		net.WriteEntity(IsValid(a) and a or NULL)
		net.Broadcast()
	end
end)

-- the shots of the last seconds, for the kill cam
hook.Add("PostEntityFireBullets", "VIP_Shots", function(ent, data)
	if not InPlay() or not S.shots then return end
	local a = Who(data and data.Attacker) or Who(ent)
	local tr = data and data.Trace
	if not a or TeamOf(a) == 0 or not tr then return end
	S.shots[#S.shots + 1] = { t = CurTime(), by = a, from = tr.StartPos, to = tr.HitPos }
	while #S.shots > 90 or S.shots[1] and S.shots[1].t < CurTime() - 9 do table.remove(S.shots, 1) end
end)

hook.Add("PlayerDeath", "VIP_Death", function(ply)
	if not InPlay() or (ply.vipSide or 0) == 0 then return end
	if ply == S.vip then
		if S.died then return end
		S.died = CurTime()
		return
	end
	net.Start("vip_down")
	net.WriteUInt(ply.vipSide, 2)
	net.WriteString(ShownName(ply))
	net.WriteUInt(math.min(Alive(Side(ply.vipSide)), 63), 6)
	net.Broadcast()
end)

-- everybody gets to know what goes on around the VIP: the kill cam is put together
-- from what your own game has seen
hook.Add("SetupPlayerVisibility", "VIP_KillCam", function()
	if not MODE.VipActive() or not IsValid(S.vip) then return end
	if zb.ROUND_STATE ~= 1 and zb.ROUND_STATE ~= 3 then return end
	local e = S.vip:Alive() and Body(S.vip) or S.vip:GetNWEntity("RagdollDeath")
	if not IsValid(e) then e = S.vip end
	AddOriginToPVS(e:WorldSpaceCenter())
end)

---------------------------------------------------------------------------
-- the end
---------------------------------------------------------------------------
function MODE:CheckAlivePlayers() return { [0] = Alive(Side(KILLER)), [1] = Alive(OfTeam(1)) } end

function MODE:ShouldRoundEnd()
	if not IsValid(S.vip) then S.gone = true return true end
	if S.died then return CurTime() > S.died + 1.9 and true or nil end
	if not S.vip:Alive() then S.died = CurTime() return end
	if S.safe or Alive(Side(KILLER)) == 0 then return true end
	if cvGuards:GetBool() and (S.guards or 0) > 0 and Alive(Side(GUARD)) == 0 then S.alone = true return true end
end

-- whoever landed the last blow; somebody who bled to death goes to the one who hurt them most
local function Killer()
	local n = #S.hits
	local last = S.hits[n]
	if not last then return end
	local final = n
	if S.died and S.died - last.t > 4 then
		local sum, most = {}, 0
		for i, h in ipairs(S.hits) do
			if IsValid(h.by) and h.by ~= S.vip then
				sum[h.by] = (sum[h.by] or 0) + h.dmg
				if sum[h.by] >= most then most, final = sum[h.by], i end
			end
		end
	elseif not IsValid(last.by) or last.by == S.vip then
		-- fell over, or into something, because of somebody
		for i = n, 1, -1 do
			local h = S.hits[i]
			if IsValid(h.by) and h.by ~= S.vip and (S.died or 0) - h.t < 12 then final = i break end
		end
	end
	return S.hits[final], final
end

function MODE:EndRound()
	timer.Remove("VIP_Tick")
	if not S.hits then return end -- ended before it had begun
	local vip, dead = S.vip, S.died ~= nil
	local won = (dead or S.gone) and 2 or 1
	local hit, final
	if dead then hit, final = Killer() end
	local by = hit and IsValid(hit.by) and hit.by ~= vip and hit.by or nil
	net.Start("vip_end")
	net.WriteUInt(won, 2)
	net.WriteUInt(S.gone and 5 or dead and 1 or S.safe and 2 or S.alone and 4 or Alive(Side(KILLER)) == 0 and 3 or 6, 3)
	net.WriteEntity(IsValid(vip) and vip or NULL)
	net.WriteString(IsValid(vip) and ShownName(vip) or "")
	net.WriteEntity(by or NULL)
	net.WriteString(by and ShownName(by) or "")
	net.WriteFloat(S.died or 0)
	net.WriteFloat(hit and hit.t or 0)
	net.WriteUInt(math.Clamp(math.Round(CurTime() - (S.began or CurTime())), 0, 4095), 12)
	net.WriteUInt(GetGlobalInt("vip_done", 0), 3)
	-- (the last forty: a flamethrower would fill the whole message)
	local first = math.max(#S.hits - 39, 1)
	net.WriteUInt(math.max(#S.hits - first + 1, 0), 6)
	for i = first, #S.hits do
		local h = S.hits[i]
		net.WriteUInt(math.Clamp(h.group, 0, 15), 4)
		net.WriteUInt(math.Clamp(math.Round(h.dmg), 0, 4095), 12)
		net.WriteUInt(math.min(h.n, 31), 5)
		net.WriteUInt(math.Clamp(math.Round(h.far / 52.5), 0, 255), 8) -- metres
		net.WriteUInt(math.Clamp(math.Round(h.x or 590), 0, 1023), 10)
		net.WriteUInt(math.Clamp(math.Round(h.y or 300), 0, 1023), 10)
		net.WriteString(h.kind)
		net.WriteString(h.name)
		net.WriteString(h.wep)
		net.WriteFloat(h.t)
		net.WriteVector(h.pos)
		net.WriteNormal(h.dir)
		net.WriteBool(i == final)
	end
	net.WriteUInt(math.Clamp(math.Round(S.taken or 0), 0, 65535), 16)
	local dealt = {}
	for p, d in pairs(S.dealt or {}) do if IsValid(p) then dealt[#dealt + 1] = { ShownName(p), math.Round(d), not p:Alive() } end end
	table.sort(dealt, function(a, b) return a[2] > b[2] end)
	net.WriteUInt(math.min(#dealt, 15), 4)
	for i = 1, math.min(#dealt, 15) do net.WriteString(dealt[i][1]) net.WriteUInt(math.min(dealt[i][2], 65535), 16) net.WriteBool(dealt[i][3]) end
	local shots = {}
	for _, s in ipairs(S.shots or {}) do if IsValid(s.by) and hit and s.t > hit.t - 4 then shots[#shots + 1] = s end end
	net.WriteUInt(math.min(#shots, 60), 6)
	for i = math.max(#shots - 59, 1), #shots do
		local s = shots[i]
		net.WriteFloat(s.t)
		net.WriteEntity(s.by)
		net.WriteVector(s.from)
		net.WriteVector(s.to)
	end
	net.Broadcast()
	for _, ply in ipairs(OfTeam(won)) do
		ply:GiveExp(math.random(15, 30))
		ply:GiveSkill(math.Rand(0.1, 0.15))
	end
	if by then by:GiveExp(20) end
end

-- vip_side vip|guard|assassin [name]: what somebody is in the next round (admins)
concommand.Add("vip_side", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local target = ply
	if args[2] and args[2] ~= "" then
		target = nil
		for _, v in player.Iterator() do if string.find(string.lower(v:Nick()), string.lower(args[2]), 1, true) then target = v break end end
	end
	local want = ({ vip = 0, guard = 1, assassin = 2 })[args[1] or ""]
	if IsValid(target) and want then target.vipWant = want end
	local msg = IsValid(target) and want and (target:Nick() .. " will be " .. args[1] .. " in the next VIP round.") or "vip_side vip | guard | assassin [player name]"
	if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, msg) else print(msg) end
end)