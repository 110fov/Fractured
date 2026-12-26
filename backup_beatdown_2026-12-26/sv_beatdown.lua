local MODE = MODE

util.AddNetworkString("bd_start") -- s->c: the intro
util.AddNetworkString("bd_kill")  -- s->c: who has died to whom
util.AddNetworkString("bd_out")   -- s->c: a team is out
util.AddNetworkString("bd_fury")  -- s->c: somebody charges up / lets go
util.AddNetworkString("bd_drop")  -- s->c: a supply drop is on its way
util.AddNetworkString("bd_spawn") -- s->c: back in it
util.AddNetworkString("bd_end")   -- s->c: how it ended

local HEALS = { { 10, "weapon_painkillers" }, { 7, "weapon_morphine" }, { 5, "weapon_fentanyl" }, { 9, "weapon_bandage_sh" }, { 5, "weapon_bigbandage_sh" },
	{ 4, "weapon_medkit_sh" }, { 4, "weapon_tourniquet" }, { 4, "weapon_betablock" }, { 5, "weapon_smallconsumable" }, { 3, "weapon_bloodbag" } }
local MAY_CARRY = { weapon_hands_sh = true }
for _, h in ipairs(HEALS) do MAY_CARRY[h[2]] = true end

local function Players(n)
	local t = {}
	for _, ply in player.Iterator() do
		local k = ply.bdTeam or 0
		if k > 0 and (not n or k == n) and ply:Team() ~= TEAM_SPECTATOR then t[#t + 1] = ply end
	end
	return t
end
-- still in it: on their feet, or with a life to come back on
local function Left(ply) return ply:Alive() or (ply.bdLives or 0) > 0 end
local function InPlay() return MODE.BDActive() and zb.ROUND_STATE == 1 end

local function Set(ply, key, nw, v, float)
	ply[key] = v
	if float then ply:SetNWFloat(nw, v or 0) else ply:SetNWInt(nw, v or 0) end
end
local function SetTeam(ply, n) Set(ply, "bdTeam", "bd_team", n) end
local function SetLives(ply, n) Set(ply, "bdLives", "bd_lives", n) end
local function SetBack(ply, t) Set(ply, "bdBack", "bd_back", t, true) end
local function SetStreak(ply, n) Set(ply, "bdStreak", "bd_streak", n) end
local function SetOut(ply, t) Set(ply, "bdOutAt", "bd_outat", t, true) end
local function SetFury(ply, t) Set(ply, "bdFury", "bd_fury", t, true) end
local function SetCharge(ply, t) Set(ply, "bdCharge", "bd_charge", t, true) end

local function EndFury(ply)
	if ply.bdFury and ply.organism then ply.organism.berserk = 0 end
	if ply.bdFury and ply.MeleeDamageMul then ply.MeleeDamageMul = MODE.BD_FIST end
	SetFury(ply, nil)
	SetCharge(ply, nil)
	ply.bdOwed = nil
end

local function Reset()
	timer.Remove("Beatdown_Tick")
	MODE.Places, MODE.Gone, MODE.NextDrop = {}, {}, nil
	for _, e in ipairs(ents.FindByClass("ent_hg_supplydrop")) do e:Remove() end
	for _, ply in player.Iterator() do
		if ply.bdTeam and ply.bdTeam > 0 then
			EndFury(ply)
			ply.MeleeDamageMul = nil
		end
		if ply.bdFrozen then ply.bdFrozen = nil ply:Freeze(false) end
		SetTeam(ply, 0) SetLives(ply, 0) SetBack(ply, nil) SetStreak(ply, 0) SetOut(ply, nil)
		ply:SetNWInt("bd_kills", 0) ply:SetNWInt("bd_deaths", 0)
		ply.bdHit, ply.bdSpot, ply.bdKills, ply.bdDeaths = nil, nil, 0, 0
	end
end
hook.Add("ZB_PreRoundStart", "Beatdown_Reset", Reset)

---------------------------------------------------------------------------
-- places to start from: four of them, as far from each other as the map allows
---------------------------------------------------------------------------
local function Samples(n)
	local out, seen = {}, {}
	for _ = 1, n do
		local p = zb:GetRandomSpawn()
		if isentity(p) then p = IsValid(p) and p:GetPos() or nil end
		if p then
			local key = math.Round(p.x / 40) .. "_" .. math.Round(p.y / 40) .. "_" .. math.Round(p.z / 40)
			if not seen[key] then seen[key] = true out[#out + 1] = p end
		end
	end
	-- a map with one spawn room: its floors will do as well
	local mn, mx = out[1] and Vector(out[1]) or Vector(), out[1] and Vector(out[1]) or Vector()
	for _, p in ipairs(out) do
		for i = 1, 3 do mn[i] = math.min(mn[i], p[i]) mx[i] = math.max(mx[i], p[i]) end
	end
	if (#out < 4 or mn:Distance(mx) < 700) and out[1] and navmesh and navmesh.IsLoaded and navmesh.IsLoaded() then
		for _, a in ipairs(navmesh.Find(out[1], 2200, 300, 300) or {}) do
			if a:GetSizeX() > 90 and a:GetSizeY() > 90 and not a:IsUnderwater() then out[#out + 1] = a:GetCenter() + Vector(0, 0, 4) end
		end
	end
	return out
end

local function Corners()
	local pool = Samples(60)
	if #pool == 0 then return {} end
	local best, bestScore
	for _ = 1, 8 do
		local got = { pool[math.random(#pool)] }
		while #got < 4 do
			local far, d
			for _, p in ipairs(pool) do
				local near = 1e9
				for _, q in ipairs(got) do near = math.min(near, p:DistToSqr(q)) end
				if not d or near > d then far, d = p, near end
			end
			got[#got + 1] = far
		end
		local score = 1e9
		for i = 1, 4 do for j = i + 1, 4 do score = math.min(score, got[i]:DistToSqr(got[j])) end end
		if not bestScore or score > bestScore then best, bestScore = got, score end
	end
	return best
end

-- coming back: away from the others, out of their sight, near your own if they are not in trouble
local function BackSpot(ply)
	local best, score
	for _, p in ipairs(Samples(26)) do
		local near, seen, mate = 1e9, false, 1e9
		for _, o in ipairs(Players()) do
			if o:Alive() and o ~= ply then
				local d = o:GetPos():Distance(p)
				if o.bdTeam == ply.bdTeam then mate = math.min(mate, d)
				else
					near = math.min(near, d)
					if not seen and d < 3000 and not util.TraceLine({ start = o:EyePos(), endpos = p + Vector(0, 0, 50), mask = MASK_SOLID_BRUSHONLY }).Hit then seen = true end
				end
			end
		end
		local s = math.min(near, 2200) - (seen and 900 or 0) - math.min(mate, 3000) * 0.22 + math.Rand(0, 200)
		if not score or s > score then best, score = p, s end
	end
	return best
end

---------------------------------------------------------------------------
-- what they wear, and that they have nothing else
---------------------------------------------------------------------------
local function Wear(ply)
	if not IsValid(ply) or not ply:Alive() or (ply.bdTeam or 0) < 1 then return end
	local col = MODE.BD_TEAMS[ply.bdTeam].col
	local AP, cur = hg.Appearance, ply.CurAppearance
	if AP and AP.ForceApplyAppearance and istable(cur) and istable(cur.AClothes) and cur.bdWorn ~= ply:GetModel() .. ply.bdTeam then
		local def = AP.PlayerModels and (AP.PlayerModels[1][cur.AModel] or AP.PlayerModels[2][cur.AModel])
		if istable(def) and string.lower(def.mdl or "") == string.lower(ply:GetModel() or "") then
			local look = table.Copy(cur)
			look.AClothes = { main = "normal", pants = "normal", boots = "normal" }
			look.AColor = Color(col.r, col.g, col.b)
			look.bdWorn = ply:GetModel() .. ply.bdTeam
			pcall(AP.ForceApplyAppearance, ply, look, true)
		end
	end
	if hg.PlainCloth then hg.PlainCloth(ply) end
	local v = Vector(col.r / 255, col.g / 255, col.b / 255)
	ply:SetPlayerColor(v)
	ply:SetNWVector("PlayerColor", v)
end

local function Kit(ply)
	ply:SetSuppressPickupNotices(true)
	ply.noSound = true
	ply:SetPlayerClass()
	ply:StripWeapons()
	local hands = ply:Give("weapon_hands_sh")
	ply:SelectWeapon("weapon_hands_sh")
	ply:SetSuppressPickupNotices(false)
	-- fists up from the start
	timer.Simple(0.4, function()
		if not IsValid(ply) then return end
		ply.noSound = false
		if IsValid(hands) and hands.SetFists and ply:Alive() then hands:SetFists(true) end
	end)
	ply.MeleeDamageMul = MODE.BD_FIST
	local t = MODE.BD_TEAMS[ply.bdTeam]
	zb.GiveRole(ply, t.name, t.col)
	-- (their own look is put on again a moment after they come in: more than once, then)
	for _, s in ipairs({ 0, 0.3, 1.2, 2.2, 3.3, 4.6, 6.5 }) do timer.Simple(s, function() Wear(ply) end) end
	ply.bdHit, ply.bdBeat = nil, 0
	if ply.organism then ply.organism.unconUntil = nil end
	SetOut(ply, nil)
end

local function Burst(ply, kind)
	local col = MODE.BD_TEAMS[ply.bdTeam].col
	local fx = EffectData()
	fx:SetOrigin(ply:GetPos() + Vector(0, 0, 4))
	fx:SetStart(Vector(col.r, col.g, col.b))
	fx:SetScale(kind)
	fx:SetEntity(ply)
	util.Effect("hg_beatdown_burst", fx, true, true)
end

local function Back(ply)
	local spot = BackSpot(ply)
	ply.chosenSpectEntity = nil
	ply:Spawn()
	if spot then hg.tpPlayer(spot, ply, math.random(6), 0) end
	Kit(ply)
	SetBack(ply, nil)
	ply.bdSafe = CurTime() + 2.5
	timer.Simple(0.1, function() if IsValid(ply) and ply:Alive() then Burst(ply, 1) end end)
	net.Start("bd_spawn")
	net.WriteUInt(ply.bdLives or 0, 3)
	net.Send(ply)
end

---------------------------------------------------------------------------
-- the round
---------------------------------------------------------------------------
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
	-- (which colour gets the odd one out is dealt as well)
	local deal = { 1, 2, 3, 4 }
	for i = 4, 2, -1 do local j = math.random(i) deal[i], deal[j] = deal[j], deal[i] end
	local spots, count = Corners(), {}
	for i, ply in ipairs(pool) do
		local n = ply.bdWant or deal[(i - 1) % 4 + 1]
		ply.bdWant = nil
		count[n] = (count[n] or 0) + 1
		SetTeam(ply, n)
		SetLives(ply, MODE.BD_LIVES)
		ply:SetupTeam(0)
		if not ply:Alive() then ply:Spawn() end
		ply:SetPlayerClass()
		if spots[n] then hg.tpPlayer(spots[n], ply, count[n], 0) end
		ply.bdSpot = spots[n]
		Kit(ply)
		ply:Freeze(true)
		ply.bdFrozen = true
	end
	-- everybody looks at the middle of it
	local mid, n = Vector(), 0
	for i = 1, 4 do if spots[i] then mid:Add(spots[i]) n = n + 1 end end
	if n > 0 then
		mid:Mul(1 / n)
		for _, ply in ipairs(pool) do ply:SetEyeAngles(Angle(0, (mid - ply:GetPos()):Angle().y, 0)) end
	end
	net.Start("bd_start")
	net.Broadcast()
end

function MODE:GiveEquipment() end

function MODE:RoundStart()
	MODE.Began, MODE.NextDrop = CurTime(), CurTime() + 35
	for _, ply in ipairs(Players()) do
		if not ply:Alive() then ply:Spawn() Kit(ply) if ply.bdSpot then hg.tpPlayer(ply.bdSpot, ply, math.random(4), 0) end end
		if ply.bdFrozen then ply.bdFrozen = nil ply:Freeze(false) end
		Burst(ply, 1)
	end
	timer.Create("Beatdown_Tick", 0.1, 0, function() MODE:BeatTick() end)
end

---------------------------------------------------------------------------
-- hits: your own team is safe from you, and everybody sees them land
---------------------------------------------------------------------------
local function Who(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	local o = hg.RagdollOwner and hg.RagdollOwner(ent)
	if IsValid(o) and o:IsPlayer() then return o end
	o = ent.GetOwner and ent:GetOwner()
	if IsValid(o) and o:IsPlayer() then return o end
end

hook.Add("EntityTakeDamage", "Beatdown_Mates", function(target, dmg)
	if not InPlay() then return end
	local v = Who(target)
	if not v or (v.bdTeam or 0) == 0 then return end
	if v.bdCharge or (v.bdSafe or 0) > CurTime() then return true end
	local a = Who(dmg:GetAttacker())
	if a and a ~= v and a.bdTeam == v.bdTeam then return true end
	-- the punch as it was thrown: bones soak up most of it before Beatdown_Hits hears of it
	v.bdRaw, v.bdRawAt = dmg:GetDamage(), CurTime()
	-- whoever hits is no longer new here
	if a and a ~= v then a.bdSafe = nil end
end)

local function Frames(to, k, dir)
	net.Start("hg_impactframes")
	net.WriteFloat(k)
	net.WriteNormal(dir)
	net.Send(to)
end
hook.Add("HomigradDamage", "Beatdown_Hits", function(victim, dmg, hitgroup, _, harm)
	if not InPlay() or not dmg then return end
	local v, a = Who(victim), Who(dmg:GetAttacker())
	if not v or not a or a == v or (a.bdTeam or 0) == 0 or a.bdTeam == v.bdTeam then return end
	-- bodies knocking against each other are not a punch
	local with = dmg:GetInflictor()
	local now = CurTime()
	local hit = math.max(dmg:GetDamage(), v.bdRawAt == now and v.bdRaw * 0.8 or 0)
	if IsValid(with) and with:IsRagdoll() or hit < 0.5 then return end
	v.bdHit = { by = a, at = now }
	-- a beating adds up: about four to the head, seven to the body or ten that go
	-- through a raised guard and they are out cold. Less of it gets through a fury or a pain killer
	local vo = v.organism
	if vo and not vo.otrub then
		local k = hitgroup == HITGROUP_HEAD and 2.6 or (hitgroup == HITGROUP_CHEST or hitgroup == HITGROUP_STOMACH) and 1.5 or 1.15
		if v.bdFury then k = k * 0.5 elseif (vo.analgesia or 0) > 0.2 then k = k * 0.75 end
		v.bdBeat = (v.bdBeat or 0) + hit * k
		if v.bdBeat >= 100 then
			v.bdBeat = 0
			vo.unconUntil = now + MODE.BD_OUT + 3
		end
	end
	if (a.bdFrames or 0) > now then return end
	a.bdFrames = now + 0.1
	local dir = dmg:GetDamageForce():GetNormalized()
	local k = math.Clamp(0.2 + hit / 45 + (hitgroup == HITGROUP_HEAD and 0.15 or 0), 0.25, 1)
	hg.ImpactFrames(v, k, dir)
	hg.ImpactFrames(a, k * 0.55, -dir)
	local see = {}
	for _, p in ipairs(Players()) do if not p:Alive() and (p.chosenSpectEntity == v or p.chosenSpectEntity == a) then see[#see + 1] = p end end
	if #see > 0 then Frames(see, k * 0.5, dir) end
end)

---------------------------------------------------------------------------
-- dying
---------------------------------------------------------------------------
local function TeamOut(n)
	if MODE.Gone[n] then return end
	local list = Players(n)
	if #list == 0 then return end
	for _, p in ipairs(list) do if Left(p) then return end end
	MODE.Gone[n] = true
	table.insert(MODE.Places, 1, n)
	net.Start("bd_out")
	net.WriteUInt(n, 3)
	net.Broadcast()
end

hook.Add("PlayerDeath", "Beatdown_Death", function(ply, _, by)
	if not InPlay() or (ply.bdTeam or 0) == 0 or ply.bdDead == CurTime() then return end
	ply.bdDead = CurTime()
	-- whoever punched last; failing that, whoever the engine says
	local h = ply.bdHit
	local a = h and IsValid(h.by) and CurTime() - h.at < 20 and h.by or Who(by)
	if a and (a == ply or a.bdTeam == ply.bdTeam or (a.bdTeam or 0) == 0) then a = nil end
	ply.bdHit = nil
	EndFury(ply)
	SetOut(ply, nil)
	SetStreak(ply, 0)
	ply.bdRow = 0
	SetLives(ply, math.max((ply.bdLives or 1) - 1, 0))
	ply.bdDeaths = (ply.bdDeaths or 0) + 1
	ply:SetNWInt("bd_deaths", ply.bdDeaths)
	SetBack(ply, ply.bdLives > 0 and CurTime() + MODE.BD_BACK or nil)
	if a then
		a.bdKills = (a.bdKills or 0) + 1
		a.bdRow = (a.bdRow or 0) + 1
		a:SetNWInt("bd_kills", a.bdKills)
		if a:Alive() and not a.bdFury and not a.bdCharge then
			SetStreak(a, math.min((a.bdStreak or 0) + 1, MODE.BD_STREAK))
			if a.bdStreak >= MODE.BD_STREAK then a.bdOwed = CurTime() + 0.7 end
		end
	end
	net.Start("bd_kill")
	net.WriteEntity(a or NULL)
	net.WriteString(a and a:Nick() or "")
	net.WriteUInt(a and a.bdTeam or 0, 3)
	net.WriteEntity(ply)
	net.WriteString(ply:Nick())
	net.WriteUInt(ply.bdTeam, 3)
	net.WriteUInt(ply.bdLives, 3)
	net.WriteBool(ply.bdCounted == true)
	net.WriteUInt(math.min(a and a.bdRow or 0, 63), 6)
	net.Broadcast()
	ply.bdCounted = nil
	timer.Simple(0, function() if InPlay() then TeamOut(ply.bdTeam or 0) end end)
end)

---------------------------------------------------------------------------
-- three in a row
---------------------------------------------------------------------------
local function Fury(ply, on)
	net.Start("bd_fury")
	net.WriteEntity(ply)
	net.WriteBool(on)
	net.Broadcast()
end

local function StartCharge(ply)
	local org = ply.organism
	ply.bdOwed = nil
	SetStreak(ply, 0)
	SetCharge(ply, CurTime())
	-- whatever slowed them down
	org.pain, org.painadd, org.disorientation = math.min(org.pain or 0, 5), 0, 0
	org.noradrenaline = 0
	org.berserk = 1.4
	ply.MeleeDamageMul = MODE.BD_FIST * 2 -- furious fists
	ply:SetVelocity(-ply:GetVelocity())
	Fury(ply, false)
end

local function LetGo(ply)
	-- (the others still see it burst out of them: the time stays known a little longer)
	local from = ply.bdCharge
	ply.bdCharge = nil
	timer.Simple(1.5, function() if IsValid(ply) and not ply.bdCharge and ply:GetNWFloat("bd_charge", 0) == from then ply:SetNWFloat("bd_charge", 0) end end)
	SetFury(ply, CurTime() + MODE.BD_FURY)
	Burst(ply, 2)
	Fury(ply, true)
	util.ScreenShake(ply:GetPos(), 9, 22, 0.9, 700)
	-- whoever stands too close is thrown back
	for _, o in ipairs(Players()) do
		if o ~= ply and o.bdTeam ~= ply.bdTeam and o:Alive() and not IsValid(o.FakeRagdoll) then
			local d = o:GetPos() - ply:GetPos()
			local l = d:Length()
			if l < 190 then
				d.z = 0
				o:SetGroundEntity(NULL)
				o:SetVelocity(d:GetNormalized() * Lerp(l / 190, 420, 160) + Vector(0, 0, 170))
				hg.ImpactFrames(o, 0.7, d:GetNormalized())
			end
		end
	end
end

---------------------------------------------------------------------------
-- supply drops
---------------------------------------------------------------------------
local function Pick()
	local all = 0
	for _, h in ipairs(HEALS) do all = all + h[1] end
	local r = math.Rand(0, all)
	for _, h in ipairs(HEALS) do r = r - h[1] if r <= 0 then return h[2] end end
	return HEALS[1][2]
end

function MODE:SupplyDrop()
	local live = {}
	for _, p in ipairs(Players()) do if p:Alive() then live[#live + 1] = p end end
	if #live == 0 then return end
	local mid = Vector()
	for _, p in ipairs(live) do mid:Add(p:GetPos()) end
	mid:Mul(1 / #live)
	local hull = { mins = Vector(-22, -22, 0), maxs = Vector(22, 22, 40), mask = MASK_SOLID }
	local best, bestS
	for i = 1, 40 do
		-- round the middle of the fight, or round somebody in it
		local base = i % 3 == 0 and live[math.random(#live)]:GetPos() or i > 26 and Samples(1)[1] or mid
		local out = Angle(0, math.Rand(0, 360), 0):Forward() * math.Rand(120, 1100)
		local g = util.TraceLine({ start = base + out + Vector(0, 0, 120), endpos = base + out - Vector(0, 0, 900), mask = MASK_SOLID })
		if g.Hit and not g.StartSolid and g.HitNormal.z > 0.85 and bit.band(util.PointContents(g.HitPos + Vector(0, 0, 4)), CONTENTS_WATER) == 0 then
			hull.start, hull.endpos = g.HitPos + Vector(0, 0, 8), g.HitPos + Vector(0, 0, 8)
			if not util.TraceHull(hull).Hit then
				local up = util.TraceLine({ start = g.HitPos + Vector(0, 0, 40), endpos = g.HitPos + Vector(0, 0, 1500), mask = MASK_SOLID })
				local high = up.HitPos.z - g.HitPos.z
				local s = math.min(high, 1400) + (up.HitSky and 500 or 0) + math.Rand(0, 160)
				if high > 130 and (not bestS or s > bestS) then best, bestS = { g.HitPos, up.HitPos - Vector(0, 0, 60) }, s end
			end
		end
	end
	if not best then return end
	local e = ents.Create("ent_hg_supplydrop")
	if not IsValid(e) then return end
	e.Inside = {}
	for i = 1, math.random(3, 4) do e.Inside[i] = Pick() end
	e.Ground = best[1]
	e:SetPos(best[2])
	e:Spawn()
	net.Start("bd_drop")
	net.WriteEntity(e)
	net.WriteVector(best[1])
	net.Broadcast()
	return e
end

-- nothing gets into the hands but fists and what heals
hook.Add("PlayerCanPickupWeapon", "Beatdown_Fists", function(ply, wep)
	if MODE.BDActive() and (ply.bdTeam or 0) > 0 and not MAY_CARRY[wep:GetClass()] then return false end
end)

---------------------------------------------------------------------------
-- ten times a second
---------------------------------------------------------------------------
local function Watch(ply)
	local cur = ply.chosenSpectEntity
	ply.viewmode = 1
	local mates, others = {}, {}
	for _, p in ipairs(Players()) do
		if p:Alive() and p ~= ply then table.insert(p.bdTeam == ply.bdTeam and mates or others, p) end
	end
	local list = #mates > 0 and mates or others
	if table.HasValue(list, cur) and (ply.bdWatchTill or 0) > CurTime() or #list == 0 then return end
	-- the next one, and for how long
	local at = table.KeyFromValue(list, cur) or math.random(#list)
	ply.chosenSpectEntity = list[at % #list + 1]
	ply.chosenspect = 1
	ply.bdWatchTill = CurTime() + 7.5
end

function MODE:BeatTick()
	if not InPlay() then timer.Remove("Beatdown_Tick") return end
	local now = CurTime()
	for _, ply in player.Iterator() do
		-- somebody who joined after it began: where they are fewest, with one life less
		if (ply.bdTeam or 0) == 0 and ply:Team() ~= TEAM_SPECTATOR and ply:Team() ~= TEAM_CONNECTING and ply:Team() ~= TEAM_UNASSIGNED then
			local few, n
			for i = 1, 4 do local c = #Players(i) if not MODE.Gone[i] and c > 0 and (not n or c < n) then few, n = i, c end end
			if few then
				SetTeam(ply, few)
				SetLives(ply, 2)
				if ply:Alive() then ply:KillSilent() end
				SetBack(ply, now + 4)
			end
		end
	end
	for _, ply in ipairs(Players()) do
		if ply:Alive() then
			local org = ply.organism
			if (ply.bdWear or 0) < now and istable(ply.CurAppearance) and ply.CurAppearance.bdWorn ~= ply:GetModel() .. ply.bdTeam then
				ply.bdWear = now + 2
				Wear(ply)
			end
			if org then
				-- left alone they get over it
				if (ply.bdBeat or 0) > 0 and now - (ply.bdHit and ply.bdHit.at or 0) > 4 then
					ply.bdBeat = math.max(ply.bdBeat - ((org.analgesia or 0) > 0.2 and 1.4 or 0.5), 0)
				end
				-- out cold: five seconds
				if org.otrub then
					ply.bdAwake = nil
					if not ply.bdOutAt then SetOut(ply, now + MODE.BD_OUT)
					elseif now >= ply.bdOutAt then
						ply.bdCounted = true
						ply:Kill()
					end
				elseif ply.bdOutAt then
					ply.bdAwake = ply.bdAwake or now
					if now - ply.bdAwake > 0.25 then SetOut(ply, nil) ply.bdAwake = nil end
				end
				-- owed a fury: as soon as they stand
				if ply.bdOwed and now >= ply.bdOwed and not org.otrub and not IsValid(ply.FakeRagdoll) and ply:OnGround() then StartCharge(ply) end
				if ply.bdCharge and now - ply.bdCharge >= MODE.BD_CHARGE then LetGo(ply) end
				if ply.bdFury then
					org.berserk = math.Clamp(org.berserk or 0, 0.9, 2)
					if now >= ply.bdFury then EndFury(ply) end
				end
			end
		else
			Watch(ply)
			if ply.bdBack and now >= ply.bdBack then Back(ply) end
		end
	end
	if MODE.NextDrop and now >= MODE.NextDrop then
		MODE.NextDrop = now + math.Rand(38, 55)
		if #ents.FindByClass("ent_hg_supplydrop") < 3 then self:SupplyDrop() end
	end
end

function MODE:CheckAlivePlayers()
	local a = {}
	for i = 1, 4 do a[i] = 0 for _, p in ipairs(Players(i)) do if Left(p) then a[i] = a[i] + 1 end end end
	return a
end

local function InIt()
	local t = {}
	for i = 1, 4 do for _, p in ipairs(Players(i)) do if Left(p) then t[#t + 1] = i break end end end
	return t
end
function MODE:ShouldRoundEnd()
	if #InIt() <= 1 then return true end
end

function MODE:EndRound()
	-- who is still in it: by lives, then by kills
	local rest = {}
	for i = 1, 4 do
		local list = Players(i)
		if #list > 0 and not MODE.Gone[i] then
			local lives, kills, up = 0, 0, 0
			for _, p in ipairs(list) do
				lives, kills = lives + (p.bdLives or 0), kills + (p.bdKills or 0)
				if Left(p) then up = up + 1 end
			end
			rest[#rest + 1] = { i, up > 0 and lives * 100 + kills or kills - 1000 }
		end
	end
	table.sort(rest, function(a, b) return a[2] > b[2] end)
	local order = {}
	for _, r in ipairs(rest) do order[#order + 1] = r[1] end
	for _, n in ipairs(MODE.Places or {}) do order[#order + 1] = n end
	net.Start("bd_end")
	net.WriteUInt(#order, 3)
	for _, n in ipairs(order) do
		local list = Players(n)
		table.sort(list, function(a, b)
			if a.bdKills ~= b.bdKills then return a.bdKills > b.bdKills end
			return a.bdDeaths < b.bdDeaths
		end)
		net.WriteUInt(n, 3)
		net.WriteUInt(math.min(#list, 63), 6)
		for i = 1, math.min(#list, 63) do
			local p = list[i]
			net.WriteEntity(p)
			net.WriteString(p:Nick())
			net.WriteUInt(math.min(p.bdKills or 0, 255), 8)
			net.WriteUInt(math.min(p.bdDeaths or 0, 15), 4)
		end
	end
	net.WriteUInt(math.Clamp(math.Round(CurTime() - (MODE.Began or CurTime())), 0, 4095), 12)
	net.Broadcast()
	timer.Remove("Beatdown_Tick")
	for i, n in ipairs(order) do
		for _, ply in ipairs(Players(n)) do
			if i == 1 then
				ply:GiveExp(math.random(20, 35))
				ply:GiveSkill(math.Rand(0.1, 0.15))
			end
			EndFury(ply)
			SetBack(ply, nil)
			SetOut(ply, nil)
		end
	end
end

local function Admin(ply) return not IsValid(ply) or ply:IsAdmin() end
-- to look at things (admins): beatdown_drop, beatdown_fury
concommand.Add("beatdown_drop", function(ply) if Admin(ply) and InPlay() then MODE:SupplyDrop() end end)
concommand.Add("beatdown_fury", function(ply) if Admin(ply) and InPlay() and IsValid(ply) and ply:Alive() then ply.bdOwed = CurTime() end end)