local MODE = MODE

util.AddNetworkString("bd_start") -- s->c: the intro
util.AddNetworkString("bd_kill")  -- s->c: who has died to whom
util.AddNetworkString("bd_out")   -- s->c: a team is out
util.AddNetworkString("bd_fury")  -- s->c: somebody charges up / lets go
util.AddNetworkString("bd_drop")  -- s->c: a supply drop is on its way
util.AddNetworkString("bd_spawn") -- s->c: back in it
util.AddNetworkString("bd_end")   -- s->c: how it ended
util.AddNetworkString("bd_hit")   -- s->c: you have hit somebody (and how many times in a row)
util.AddNetworkString("bd_say")   -- s->c: something everybody, or one of them, should know
util.AddNetworkString("bd_power") -- c->s: use that one now. s->c: something about it to see and hear
util.AddNetworkString("bd_look")  -- c->s: a dead one is turning the camera: stay with whoever it is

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
-- how much of a beating somebody has had, 0..100 (for the bars on the screen)
local function ShowBeat(ply)
	-- (below 0: what the bubble gave them on top)
	local v = math.Clamp(math.ceil((ply.bdBeat or 0) / 2) * 2, -100, 100)
	if v ~= ply.bdBeatShown then ply.bdBeatShown = v ply:SetNWInt("bd_beat", v) end
end
local function SetSafe(ply, t) Set(ply, "bdSafe", "bd_safe", t, true) end
local function Fists(ply)
	return MODE.BD_FIST * ((ply.bdFury or ply.bdCharge) and MODE.BD_FURY_POWER or 1) * (ply.bdLast and MODE.BD_LAST or 1) * (ply.bdRally and 1.35 or 1)
end
-- what: 1 the last one of a team (n: the team)   2 the last minute   3 first one down   4 somebody was helped up
local function Say(what, who, n, to)
	net.Start("bd_say")
	net.WriteUInt(what, 3)
	net.WriteEntity(who or NULL)
	net.WriteUInt(n or 0, 3)
	if to then net.Send(to) else net.Broadcast() end
end

local function EndFury(ply)
	if ply.bdFury and ply.organism then ply.organism.berserk = 0 end
	local was = ply.bdFury
	SetFury(ply, nil)
	SetCharge(ply, nil)
	if was and ply.MeleeDamageMul then ply.MeleeDamageMul = Fists(ply) end
	ply.bdOwed = nil
end

-- the ones that last: rush, iron, rally
local LASTS = { rush = "bdRush", iron = "bdIron", rally = "bdRally" }
local function Give(ply, id, secs)
	Set(ply, LASTS[id], "bd_" .. id, secs and CurTime() + secs or nil, true)
	if id == "rally" and ply.MeleeDamageMul then ply.MeleeDamageMul = Fists(ply) end
end
local function SetPower(ply, n)
	ply.bdAct = n and { n = n, id = MODE.BD_POWERS[n].id, at = CurTime(), step = 0 } or nil
	ply:SetNWInt("bd_power", n or 0)
	ply:SetNWFloat("bd_powerat", n and CurTime() or 0)
	ply:SetNWFloat("bd_powerz", ply:GetPos().z)
	ply:SetNWFloat("bd_landed", 0)
end
local function NoPowers(ply)
	if ply.bdAct then SetPower(ply, nil) end
	for id, key in pairs(LASTS) do if ply[key] then Give(ply, id, nil) end end
end

local function Reset()
	timer.Remove("Beatdown_Tick")
	hook.Remove("Think", "Beatdown_Raise")
	MODE.OutAt = {}
	MODE.Places, MODE.Gone, MODE.NextDrop, MODE.Late, MODE.Blood = {}, {}, nil, nil, nil
	for _, e in ipairs(ents.FindByClass("ent_hg_supplydrop")) do e:Remove() end
	for _, ply in player.Iterator() do
		if ply.bdTeam and ply.bdTeam > 0 then
			EndFury(ply)
			NoPowers(ply)
			ply.MeleeDamageMul = nil
		end
		if ply.bdFrozen then ply.bdFrozen = nil ply:Freeze(false) end
		SetTeam(ply, 0) SetLives(ply, 0) SetBack(ply, nil) SetStreak(ply, 0) SetOut(ply, nil)
		ply:SetNWInt("bd_kills", 0) ply:SetNWInt("bd_deaths", 0)
		ply.bdHit, ply.bdSpot, ply.bdKills, ply.bdDeaths = nil, nil, 0, 0
	ply.bdSum = { hits = 0, heads = 0, dealt = 0, took = 0, best = 0, used = 0, raised = 0 } -- for the end
		ply.bdNemesis, ply.bdLast, ply.bdBeat, ply.bdCombo, ply.bdHelp = nil, nil, 0, nil, nil
		ply:SetNWBool("bd_last", false) ply:SetNWEntity("bd_helps", NULL) ply:SetNWFloat("bd_help", 0)
		SetSafe(ply, nil) ShowBeat(ply)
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

local function Corners(want)
	want = want or 4
	local pool = Samples(60)
	if #pool == 0 then return {} end
	local best, bestScore
	for _ = 1, 8 do
		local got = { pool[math.random(#pool)] }
		while #got < want do
			local far, d
			for _, p in ipairs(pool) do
				local near = 1e9
				for _, q in ipairs(got) do near = math.min(near, p:DistToSqr(q)) end
				if not d or near > d then far, d = p, near end
			end
			got[#got + 1] = far
		end
		local score = 1e9
		for i = 1, want do for j = i + 1, want do score = math.min(score, got[i]:DistToSqr(got[j])) end end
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
			hg.Cloth.Team(look, col)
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
	ply.MeleeDamageMul = Fists(ply)
	local t = MODE.BD_TEAMS[ply.bdTeam]
	zb.GiveRole(ply, t.name, t.col)
	-- (their own look is put on again a moment after they come in: more than once, then)
	for _, s in ipairs({ 0, 0.3, 1.2, 2.2, 3.3, 4.6, 6.5 }) do timer.Simple(s, function() Wear(ply) end) end
	ply.bdHit, ply.bdBeat, ply.bdCombo, ply.bdHelp = nil, 0, nil, nil
	ShowBeat(ply)
	if ply.organism then ply.organism.unconUntil = nil end
	SetOut(ply, nil)
	if MODE.KitMore then MODE.KitMore(ply) end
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
	OverrideSpawn = nil -- (left behind by somebody getting up, it makes this half a spawn: fake/sv_tier_0.lua)
	ply:Spawn()
	if not ply:Alive() then return end
	if spot then hg.tpPlayer(spot, ply, math.random(6), 0) end
	Kit(ply)
	SetBack(ply, nil)
	SetSafe(ply, CurTime() + 2.5)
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
	if hg.OverdriveRules then hg.OverdriveRules(self.name == "overdrive") end
	game.CleanUpMap()
	Reset()
	local pool = {}
	for _, ply in player.Iterator() do if ply:Team() ~= TEAM_SPECTATOR then pool[#pool + 1] = ply end end
	for i = #pool, 2, -1 do local j = math.random(i) pool[i], pool[j] = pool[j], pool[i] end
	-- (which colour gets the odd one out is dealt as well)
	local deal = MODE.BD_DEAL and table.Copy(MODE.BD_DEAL) or { 1, 2, 3, 4 }
	for i = #deal, 2, -1 do local j = math.random(i) deal[i], deal[j] = deal[j], deal[i] end
	local spots, count = Corners(#deal), {}
	if MODE.BD_DEAL then
		local at = {}
		for i, n in ipairs(deal) do at[n] = spots[i] end
		spots = at
	end
	for i, ply in ipairs(pool) do
		local n = ply.bdWant or deal[(i - 1) % #deal + 1]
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
	MODE.Began, MODE.NextDrop, MODE.NextClean = CurTime(), CurTime() + 35, nil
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
	-- a fury takes five times as much to bring down (a body on the floor is asked once more for its own)
	local once = not (target:IsPlayer() and IsValid(target.FakeRagdoll))
	if v.bdFury and once then dmg:ScaleDamage(1 / MODE.BD_FURY_LIFE) end
	if v.bdIron and once then
		dmg:ScaleDamage(0.2)
		if (v.bdClang or 0) < CurTime() then
			v.bdClang = CurTime() + 0.08
			v:EmitSound("physics/metal/metal_solid_impact_hard" .. math.random(4, 5) .. ".wav", 78, math.random(118, 134), 0.8)
			local fx = EffectData()
			fx:SetOrigin(dmg:GetDamagePosition())
			fx:SetNormal(-dmg:GetDamageForce():GetNormalized())
			fx:SetMagnitude(2) fx:SetScale(1) fx:SetRadius(2)
			util.Effect("Sparks", fx, true, true)
		end
	elseif (v.bdBeat or 0) < 0 and once then dmg:ScaleDamage(0.45) end
	-- whoever hits is no longer new here
	if a and a ~= v and a.bdSafe then SetSafe(a, nil) end
end, HOOK_HIGH) -- (before the others: some of them end it for everybody after them)

-- somebody hit by a fury: five times as far. hard: a charged blow or a kick, off their feet
-- k: how much of that (kicks and the earthshaker have less than a fury)
local function Thrown(v, dir, hard, k)
	if v.bdIron then return end
	k = k or 1
	local flat = Vector(dir.x, dir.y, 0)
	if flat:LengthSqr() < 0.01 then return end
	flat:Normalize()
	-- (after the blow itself, and after whatever a kick does to them: sh_kick_charge.lua)
	timer.Simple(hard and 0.05 or 0, function()
		if not IsValid(v) or not v:Alive() then return end
		if not IsValid(v.FakeRagdoll) then
			if not hard then
				v:SetGroundEntity(NULL)
				v:SetVelocity(flat * (260 * k) + Vector(0, 0, 190 * k))
				return
			end
			v.hgNoStumble = CurTime() + 1.5 -- (hg_stumble.lua) nobody keeps their feet after that
			hg.Fake(v, nil, nil, true)
		end
		local body = v.FakeRagdoll
		if not IsValid(body) or not hard then return end
		if hg.IsStumbling and hg.IsStumbling(v) and hg.StopRagdollStumble then hg.StopRagdollStumble(body, "thrown") end
		local go = flat * (720 * k) + Vector(0, 0, 250 * k)
		for i = 0, body:GetPhysicsObjectCount() - 1 do
			local phys = body:GetPhysicsObjectNum(i)
			if IsValid(phys) then phys:Wake() phys:SetVelocity(go) end
		end
	end)
end

-- a kick sends them away from you, whoever kicks. charge: 0..1 for the held one, nil for the quick one
local function Kicked(v, dir, charge, drop)
	if v.bdIron then return end
	if charge then return Thrown(v, dir, true, 0.62 + 0.34 * charge) end
	if drop then return Thrown(v, dir, true, 0.72) end
	local flat = Vector(dir.x, dir.y, 0)
	if flat:LengthSqr() < 0.01 then return end
	flat:Normalize()
	-- three out of five fly, the others go stumbling backwards as fast as their feet can
	if math.random() < 0.6 then return Thrown(v, dir, true, 0.56) end
	if not IsValid(v.FakeRagdoll) then v:SetGroundEntity(NULL) v:SetVelocity(flat * 330 + Vector(0, 0, 130)) end
	timer.Simple(0.05, function()
		if not IsValid(v) or not v:Alive() then return end
		local st = hg.GetStumbleState and hg.GetStumbleState(v)
		if st then st.V = st.V + flat * 170
		elseif IsValid(v.FakeRagdoll) then Thrown(v, dir, true, 0.5) end
	end)
end

-- the head is met: by the hitgroup, or close enough to it (a chin, a body on the floor)
local function AtHead(v, ent, dmg, hitgroup)
	if hitgroup == HITGROUP_HEAD then return true end
	ent = IsValid(v.FakeRagdoll) and v.FakeRagdoll or IsValid(ent) and ent or v
	local b = ent:LookupBone("ValveBiped.Bip01_Head1")
	local at = b and ent:GetBonePosition(b)
	return at ~= nil and at:DistToSqr(dmg:GetDamagePosition()) < 81
end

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
	if a.bdSum then a.bdSum.dealt = a.bdSum.dealt + hit end
	if v.bdSum then v.bdSum.took = v.bdSum.took + hit end
	if IsValid(with) and with:IsRagdoll() or hit < 0.5 then return end
	v.bdHit = { by = a, at = now }
	local ko
	if a.bdFury and (a.bdThrew ~= now or a.bdThrewWho ~= v) then
		a.bdThrew, a.bdThrewWho = now, v
		local way = dmg:GetDamageForce():GetNormalized()
		-- (set by whatever landed: weapon_hands_sh.lua, sh_kick_charge.lua)
		local hard = a.hgChargedHit
		if hard and (a.hgChargedHead or AtHead(v, victim, dmg, hitgroup)) then
			-- a charged one to the head: there is no head any more
			if not IsValid(v.FakeRagdoll) then v:SetVelocity(Vector(way.x, way.y, 0):GetNormalized() * 420 + Vector(0, 0, 180)) end
			timer.Simple(0, function()
				if not IsValid(v) or not v:Alive() then return end
				hg.ExplodeHead(IsValid(v.FakeRagdoll) and v.FakeRagdoll or v, way)
			end)
		else Thrown(v, way, hard) end
	elseif not a.bdFury and v.hgHitKind and v.hgHitKind.time == now and (v.bdKickAt ~= now) then
		local kind = v.hgHitKind.kind
		if kind == "kick" or kind == "drop" or kind == "legs" then
			v.bdKickAt = now
			Kicked(v, dmg:GetDamageForce():GetNormalized(), a.hgChargedHit, kind == "drop")
		end
	end
	if v.bdFury then
		-- nothing short of a whole beating puts a fury out
		local o = v.organism
		local out, need = o and o.unconUntil, o and o.needotrub
		timer.Simple(0, function()
			if not o or not IsValid(v) or not v:Alive() or not v.bdFury or v.bdBeaten == now then return end
			o.unconUntil, o.needotrub = out, need
		end)
	end
	-- a beating adds up: about five to the head, nine to the body or twelve that go
	-- through a raised guard and they are out cold. Less of it gets through a fury or a pain killer
	local vo = v.organism
	if vo and not vo.otrub then
		local k = hitgroup == HITGROUP_HEAD and 2.6 or (hitgroup == HITGROUP_CHEST or hitgroup == HITGROUP_STOMACH) and 1.5 or 1.15
		if MODE.BD_SOAK then k = k * MODE.BD_SOAK(v, hitgroup, a) end
		if v.bdIron then k = k * 0.2 end
		if v.bdFury then k = k / MODE.BD_FURY_LIFE elseif (vo.analgesia or 0) > 0.2 then k = k * 0.75 end
		v.bdBeat = (v.bdBeat or 0) + hit * k * MODE.BD_TOUGH
		if v.bdBeat >= 100 then
			v.bdBeat, ko = 0, true
			v.bdBeaten = now
			vo.unconUntil = now + MODE.BD_OUT + 3
		end
		ShowBeat(v)
	end
	if (a.bdFrames or 0) > now then return end
	a.bdFrames = now + 0.1
	-- one after the other, without a break: they are counted
	local c = a.bdCombo
	if not c or now - c.at > MODE.BD_COMBO then c = { n = 0 } a.bdCombo = c end
	c.n, c.at = c.n + 1, now
	if a.bdSum then
		a.bdSum.hits, a.bdSum.best = a.bdSum.hits + 1, math.max(a.bdSum.best, c.n)
		if hitgroup == HITGROUP_HEAD then a.bdSum.heads = a.bdSum.heads + 1 end
	end
	net.Start("bd_hit")
	net.WriteEntity(v)
	net.WriteUInt(math.min(c.n, 255), 8)
	net.WriteUInt(ko and 100 or math.Clamp(math.floor(v.bdBeat or 0), 0, 100), 7)
	net.WriteBool(hitgroup == HITGROUP_HEAD)
	net.WriteBool(ko or false)
	net.Send(a)
	local dir = dmg:GetDamageForce():GetNormalized()
	local k = math.Clamp(0.2 + hit / 45 + (hitgroup == HITGROUP_HEAD and 0.15 or 0), 0.25, 1)
	hg.ImpactFrames(v, k, dir)
	hg.ImpactFrames(a, k * 0.55, -dir)
	local see = {}
	for _, p in ipairs(Players()) do if not p:Alive() and (p.chosenSpectEntity == v or p.chosenSpectEntity == a) then see[#see + 1] = p end end
	if #see > 0 then Frames(see, k * 0.5, dir) end
end, HOOK_HIGH)

-- slammed onto the floor (homigrad/movement/sh_bodyslam.lua): a good part of a beating at once, on top of
-- what the blow itself counted for. broken: their back is, and then they are out (whoever wakes them mends it: Awake)
MODE.BD_SLAM = 40
function hg.BeatdownSlam(a, v, broken)
	if not InPlay() or not IsValid(a) or not IsValid(v) or not v:Alive() or (a.bdTeam or 0) == 0 or a.bdTeam == v.bdTeam then return end
	local now, vo = CurTime(), v.organism
	v.bdHit = { by = a, at = now }
	if not vo then return end
	if broken then v.bdSpine = true end
	if vo.otrub then return end
	v.bdBeat = (v.bdBeat or 0) + MODE.BD_SLAM / (v.bdFury and MODE.BD_FURY_LIFE or 1)
	if broken or v.bdBeat >= 100 then
		v.bdBeat, v.bdBeaten = 0, now
		vo.unconUntil = now + MODE.BD_OUT + 3
	end
	ShowBeat(v)
end

---------------------------------------------------------------------------
-- dying
---------------------------------------------------------------------------
local function NoHelp(ply)
	local o = ply.bdHelper
	ply.bdHelper = nil
	if IsValid(o) and o:GetNWEntity("bd_helps") == ply then o:SetNWEntity("bd_helps", NULL) end
	if ply.bdHelp then ply.bdHelp = nil ply:SetNWFloat("bd_help", 0) end
end

local function TeamOut(n)
	if MODE.Gone[n] then return end
	local list = Players(n)
	if #list == 0 then return end
	for _, p in ipairs(list) do if Left(p) then return end end
	MODE.Gone[n] = true
	MODE.OutAt = MODE.OutAt or {}
	MODE.OutAt[n] = CurTime()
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
	NoPowers(ply)
	SetOut(ply, nil)
	SetStreak(ply, 0)
	ply.bdRow = 0
	SetLives(ply, math.max((ply.bdLives or 1) - 1, 0))
	ply.bdDeaths = (ply.bdDeaths or 0) + 1
	ply:SetNWInt("bd_deaths", ply.bdDeaths)
	SetBack(ply, ply.bdLives > 0 and CurTime() + MODE.BD_BACK or nil)
	ply.bdCombo = nil
	NoHelp(ply)
	-- whoever put you down last time is yours to get back at
	local even = a ~= nil and a.bdNemesis == ply
	if a then
		if even then a.bdNemesis = nil end
		ply.bdNemesis = a
		if not MODE.Blood then MODE.Blood = true Say(3, a) end
		a.bdKills = (a.bdKills or 0) + 1
		a.bdRow = (a.bdRow or 0) + 1
		a:SetNWInt("bd_kills", a.bdKills)
		if a:Alive() and not a.bdFury and not a.bdCharge then
			SetStreak(a, math.min((a.bdStreak or 0) + 1, MODE.BD_STREAK))
		end
	end
	if MODE.Killed then MODE.Killed(a, ply) end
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
	net.WriteBool(even)
	net.Broadcast()
	ply.bdCounted = nil
	timer.Simple(0, function() if InPlay() then TeamOut(ply.bdTeam or 0) end end)
end)

---------------------------------------------------------------------------
-- the fury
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
	SetCharge(ply, CurTime())
	-- whatever slowed them down
	org.pain, org.painadd, org.disorientation = math.min(org.pain or 0, 5), 0, 0
	org.noradrenaline = 0
	org.berserk = 1.4
	ply.MeleeDamageMul = Fists(ply) -- furious fists
	ply:SetVelocity(-ply:GetVelocity())
	Fury(ply, false)
end

-- it comes out of the throat as well
local function Roar(ply)
	local she = ThatPlyIsFemale and ThatPlyIsFemale(ply)
	ply.hgVoiceBusy = CurTime() + 1.6
	local v = CreateSound(ply, string.format("zcitysnd/%s/burn/death_burn%d.mp3", she and "female" or "male", she and math.random(3, 6) or math.random(4, 8)))
	if not v then return end
	v:SetSoundLevel(88)
	v:PlayEx(1, 88)
	timer.Simple(0.95, function() if v then v:FadeOut(0.45) end end)
end

local function LetGo(ply)
	-- (the others still see it burst out of them: the time stays known a little longer)
	local from = ply.bdCharge
	ply.bdCharge = nil
	timer.Simple(1.5, function() if IsValid(ply) and not ply.bdCharge and ply:GetNWFloat("bd_charge", 0) == from then ply:SetNWFloat("bd_charge", 0) end end)
	SetFury(ply, CurTime() + MODE.BD_FURY)
	Burst(ply, 2)
	Roar(ply)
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
-- the other powers: picked by hand (cl_beatdown_power.lua), and it is done when they say so
---------------------------------------------------------------------------
-- what: 1 rush  2 war cry  3 landed  4 iron  5 the bubble bursts  6 the ball leaves the hand
local function Show(ply, what, at)
	net.Start("bd_power")
	net.WriteEntity(ply)
	net.WriteUInt(what, 3)
	net.WriteVector(at or ply:GetPos())
	net.SendPVS(at or ply:GetPos())
end

local function Whole(ply)
	-- all of it: wounds, bones, blood, breath, pain
	if ply.organism and hg.organism.Clear then pcall(hg.organism.Clear, ply.organism) end
	ply:SetHealth(ply:GetMaxHealth())
	ply:Extinguish()
end

local function Awake(ply)
	local org = ply.organism
	if not org then return end
	org.unconUntil, org.needotrub, org.otrub = nil, false, false
	org.consciousness, org.shock, org.painadd, org.disorientation = 1, 0, 0, 0
	org.pain = math.min(org.pain or 0, 25)
	-- (a back that a body slam broke: hg.BeatdownSlam)
	if ply.bdSpine then
		ply.bdSpine = nil
		org.spine1, org.spine2 = math.min(org.spine1 or 0, 0.3), math.min(org.spine2 or 0, 0.3)
	end
	ply.bdAwake = nil
	SetOut(ply, nil)
end

local STEPS = {}
STEPS.rush = { { 0.5, function(ply) Give(ply, "rush", MODE.BD_POWERS[1].secs) Show(ply, 1) end } }
STEPS.iron = { { 0.42, function(ply) Show(ply, 4) end }, { 0.62, function(ply) Give(ply, "iron", MODE.BD_POWERS[4].secs) Show(ply, 4) end } }
STEPS.rally = { { 0.5, function(ply)
	Roar(ply)
	Show(ply, 2)
	util.ScreenShake(ply:GetPos(), 6, 20, 0.7, 900)
	for _, o in ipairs(Players(ply.bdTeam)) do
		if o:Alive() and (o == ply or o:GetPos():DistToSqr(ply:GetPos()) < 1100 * 1100) then
			local org = o.organism
			local down = org and org.otrub
			if org then
				if down then Awake(o) end
				org.pain, org.painadd, org.shock = (org.pain or 0) * 0.35, 0, (org.shock or 0) * 0.3
				if org.stamina then org.stamina[1] = org.stamina.max or org.stamina[1] end
			end
			o.bdBeat = math.min(o.bdBeat or 0, math.max((o.bdBeat or 0) - 55, 0))
			ShowBeat(o)
			Give(o, "rally", MODE.BD_POWERS[2].secs)
			if o ~= ply then Say(5, ply, 0, o) end
			if down then timer.Simple(0.3, function() if IsValid(o) and o:Alive() and IsValid(o.FakeRagdoll) and hg.FakeUp then hg.FakeUp(o, true) end end) end
		end
	end
end } }
STEPS.bubble = {
	{ 0.5, function(ply) Show(ply, 6) end },
	{ 1.9, function(ply) ply:EmitSound("items/medshot4.wav", 66, 92, 0.6) end },
	{ 2.6, function(ply)
		Whole(ply)
		ply.bdBeat = 0
		ShowBeat(ply)
	end },
	{ 4.55, function(ply)
		ply.bdBeat = -MODE.BD_EXTRA
		ShowBeat(ply)
		Show(ply, 5, ply:WorldSpaceCenter())
		-- whoever waited for it to end is pushed off
		for _, o in ipairs(Players()) do
			if o.bdTeam ~= ply.bdTeam and o:Alive() and not IsValid(o.FakeRagdoll) then
				local d = o:GetPos() - ply:GetPos()
				if d:Length() < 170 then Thrown(o, d, false, 1.1) end
			end
		end
	end },
}

-- down with both fists
local function Quake(ply)
	local at = ply:GetPos()
	Show(ply, 3, at)
	util.ScreenShake(at, 16, 30, 0.9, 1100)
	local hands = ply:GetWeapon("weapon_hands_sh")
	for _, o in ipairs(Players()) do
		if o ~= ply and o.bdTeam ~= ply.bdTeam and o:Alive() then
			local e = hg.GetCurrentCharacter(o)
			local d = (IsValid(e) and e:WorldSpaceCenter() or o:WorldSpaceCenter()) - at
			local l = d:Length()
			if l < 310 and math.abs(d.z) < 120 and not util.TraceLine({ start = at + Vector(0, 0, 30), endpos = at + d, mask = MASK_SOLID_BRUSHONLY }).Hit then
				local k = 1 - l / 310
				local info = DamageInfo()
				info:SetAttacker(ply)
				info:SetInflictor(IsValid(hands) and hands or ply)
				info:SetDamage(8 + 16 * k)
				info:SetDamageType(DMG_CLUB)
				info:SetDamageForce(d:GetNormalized() * 40)
				info:SetDamagePosition(at + d)
				o:TakeDamageInfo(info)
				if o:Alive() then Thrown(o, d, true, 0.5 + 0.45 * k) end
			end
		end
	end
	for _, e in ipairs(ents.FindInSphere(at, 260)) do
		local phys = not e:IsPlayer() and not e:IsRagdoll() and e:GetPhysicsObject()
		if IsValid(phys) and phys:IsMotionEnabled() then
			phys:Wake()
			phys:AddVelocity(((e:WorldSpaceCenter() - at):GetNormalized() * 260 + Vector(0, 0, 180)))
		end
	end
end

local function May(ply, n)
	local P = MODE.BD_POWERS[n]
	if not P or not InPlay() or not ply:Alive() or (ply.bdTeam or 0) == 0 or (ply.bdStreak or 0) < P.cost then return end
	if ply.bdAct or ply.bdCharge or ply.bdFury and P.id == "fury" or IsValid(ply.FakeRagdoll) or not ply:OnGround() or ply:InVehicle() then return end
	if ply.organism and ply.organism.otrub or ply.hgHelp or ply.hgSlam or ply.hgSlamBy or IsValid(ply:GetNWEntity("bd_helps")) then return end
	return P
end
local function UsePower(ply, n)
	local P = May(ply, n)
	if not P then return false end
	SetStreak(ply, ply.bdStreak - P.cost)
	if ply.bdSum then ply.bdSum.used = ply.bdSum.used + 1 end
	if P.id == "fury" then StartCharge(ply) return true end
	SetPower(ply, n)
	ply.hg_no_fake_until = math.max(ply.hg_no_fake_until or 0, CurTime() + P.len + 0.2)
	-- (nothing gets at them in the air or in the bubble)
	if P.id == "bubble" or P.id == "slam" or P.safe then SetSafe(ply, CurTime() + P.len + 0.5) end
	ply:SetVelocity(-ply:GetVelocity())
	return true
end
net.Receive("bd_power", function(_, ply) UsePower(ply, net.ReadUInt(3)) end)

-- every frame, for whoever is busy with one
hook.Add("Think", "Beatdown_Power", function()
	for _, ply in player.Iterator() do
		local a = ply.bdAct
		if a then
			local t, P = CurTime() - a.at, MODE.BD_POWERS[a.n]
			if not InPlay() or not ply:Alive() or t >= P.len then SetPower(ply, nil)
			else
				local list = STEPS[a.id]
				local s = list and list[a.step + 1]
				if s and t >= s[1] then a.step = a.step + 1 s[2](ply) end
				if a.id == "slam" and not a.landed and t > 0.75 and (ply:OnGround() or t > 1.9) then
					a.landed = true
					ply:SetNWFloat("bd_landed", CurTime())
					ply:SetVelocity(-ply:GetVelocity())
					Quake(ply)
					-- a moment down there, then up again
					a.at = CurTime() - (P.len - 0.75)
					SetSafe(ply, CurTime() + 0.8)
				end
			end
		end
	end
end)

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

-- the team that is worst off: a crate now and then comes down where they are
local function Weakest(live)
	local lives, low, who = {}, nil, nil
	for _, p in ipairs(Players()) do lives[p.bdTeam] = (lives[p.bdTeam] or 0) + (p.bdLives or 0) end
	for _, p in ipairs(live) do
		local v = lives[p.bdTeam]
		if not low or v < low or v == low and math.random(2) == 1 then low, who = v, p end
	end
	return who
end

function MODE:SupplyDrop()
	local live = {}
	for _, p in ipairs(Players()) do if p:Alive() then live[#live + 1] = p end end
	if #live == 0 then return end
	local weak = math.random(3) == 1 and Weakest(live)
	local mid = Vector()
	for _, p in ipairs(live) do mid:Add(p:GetPos()) end
	mid:Mul(1 / #live)
	local hull = { mins = Vector(-22, -22, 0), maxs = Vector(22, 22, 40), mask = MASK_SOLID }
	local best, bestS
	for i = 1, 40 do
		-- round the middle of the fight, or round somebody in it
		local base = weak and i <= 26 and weak:GetPos() or i % 3 == 0 and live[math.random(#live)]:GetPos() or i > 26 and Samples(1)[1] or mid
		local out = Angle(0, math.Rand(0, 360), 0):Forward() * math.Rand(120, weak and 500 or 1100)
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
	-- first the plane is heard, and when it is over the place the crate leaves it
	local yaw = math.Rand(0, 360)
	net.Start("bd_drop")
	net.WriteVector(best[1])
	net.WriteFloat(best[2].z)
	net.WriteFloat(yaw)
	net.Broadcast()
	timer.Simple(MODE.BD_PLANE, function()
		if not InPlay() then return end
		local e = ents.Create("ent_hg_supplydrop")
		if not IsValid(e) then return end
		e.Inside = {}
		for i = 1, math.random(3, 4) do e.Inside[i] = Pick() end
		if MODE.BD_LOOT then MODE.BD_LOOT(e) end
		e.Ground = best[1]
		e:SetPos(best[2])
		e:SetAngles(Angle(0, yaw, 0))
		e:Spawn()
	end)
	return true
end

---------------------------------------------------------------------------
-- your own can bring you round: E on them, and the count stops meanwhile
---------------------------------------------------------------------------
local StartRaise
local function Helper(ply, e)
	local at = e:WorldSpaceCenter()
	for _, o in ipairs(Players(ply.bdTeam)) do
		if o ~= ply and o:Alive() and not o.bdCharge and not o.bdAct and not o.bdRaise and o:KeyDown(IN_USE) and not IsValid(o.FakeRagdoll) and not (o.organism and o.organism.otrub) then
			local d = at - o:EyePos()
			local l = d:Length()
			if l < 105 and d:Dot(o:GetAimVector()) > l * 0.55 then return o end
		end
	end
end
-- what the one on the floor feels of it (the ways: BD_BEATS)
local function Push(rag, bone, v, spin)
	local b = rag:LookupBone("ValveBiped.Bip01_" .. bone)
	local n = b and rag:TranslateBoneToPhysBone(b)
	local phys = n and n >= 0 and rag:GetPhysicsObjectNum(n)
	if IsValid(phys) then phys:Wake() phys:AddVelocity(v) if spin then phys:AddAngleVelocity(spin) end end
end
local function Felt(ply, o, now)
	local rag = ply.FakeRagdoll
	local way, t = o:GetNWInt("bd_helpway", 1), now - ply.bdHelp
	local list, i = MODE.BD_BEATS[way] or MODE.BD_BEATS[1], (ply.bdHelpBeat or 0) + 1
	if not IsValid(rag) or not list[i] or t < list[i] then return end
	ply.bdHelpBeat = i
	local r = Angle(0, o:EyeAngles().y, 0):Right() * (i % 2 == 0 and 1 or -1)
	if way == 2 then
		Push(rag, "Head1", r * 125 + Vector(0, 0, 35))
		rag:EmitSound("physics/body/body_medium_impact_hard" .. math.random(6) .. ".wav", 66, math.random(150, 165), 0.6)
	elseif way == 3 then
		Push(rag, "Spine2", Vector(0, 0, -90))
		Push(rag, "Head1", Vector(0, 0, 55))
		rag:EmitSound("physics/body/body_medium_impact_soft" .. math.random(7) .. ".wav", 62, 84, 0.7)
	else
		Push(rag, "Spine2", Vector(0, 0, i % 2 == 1 and 85 or -40))
		Push(rag, "Head1", r * 30 + Vector(0, 0, i % 2 == 1 and -30 or 40))
		if i % 2 == 1 then rag:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 62, 100, 0.8) end
	end
end

-- by the hand and up: the body is a ragdoll until it stands, steered by fake/sv_body_drive.lua
local raising = {}
local function Ease(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function RaiseStep(r, now, dt)
	local BD, o, v, rag = hg.BodyDrive, r.by, r.who, r.rag
	if not BD or not IsValid(o) or not o:Alive() or IsValid(o.FakeRagdoll) or not IsValid(v) or not v:Alive() or not IsValid(rag) or v.FakeRagdoll ~= rag then return "gone" end
	if v.organism and v.organism.otrub then return "gone" end
	r.body = r.body or BD.Build(rag)
	local body = r.body
	if not body or not BD.Alive(body) or not body.parts.pelvis or not body.parts.spine then return "gone" end
	local t = now - r.at
	local k = Ease((t - 0.2) / (MODE.BD_RAISE - 0.25))
	if t >= MODE.BD_RAISE then return "up" end
	BD.Limp(body, now)
	local WUP = Vector(0, 0, 1)
	local op = o:GetPos()
	r.from = r.from or body.parts.pelvis.phys:GetPos()
	r.dir = r.dir or (Vector(r.from.x, r.from.y, op.z) - op):GetNormalized()
	-- (dir: from the one who helps to the one on the floor; they come up facing each other)
	local face = -r.dir
	local left = WUP:Cross(face)
	local floor = BD.Floor(r.from.x, r.from.y, r.from.z, 20, 60) or op.z
	local stand = op + r.dir * 27
	-- sitting up first, then over the feet, then the knees straighten
	local back = 82 * (1 - Ease(k / 0.55)) - 20 * math.sin(math.Clamp(k, 0, 1) * math.pi)
	local up = BD.Turn(WUP, left, -back)
	local pup = BD.Turn(WUP, left, -back * 0.8)
	local ang, w = {}, {}
	ang.spine, ang.pelvis = BD.SpineAng(up, left:Cross(up)), BD.PelvisAng(pup, left:Cross(pup))
	local rise = Ease((k - 0.25) / 0.75)
	local root = LerpVector(Ease(k / 0.8), r.from, Vector(stand.x, stand.y, r.from.z))
	root.z = Lerp(rise, math.max(r.from.z, floor + 6), floor + (body.hip or 38) * 0.97)
	BD.Place(body, root, ang)
	local pos = body.pos
	ang.head = BD.HeadAng(BD.Turn(up, left, 14 * (1 - k)), left:Cross(up))
	w.pelvis, w.spine, w.head = 0.6, 0.6, 0.4
	-- their left hand in the right one of whoever pulls
	local sh = pos.upL
	if sh then
		local want = op + r.dir * Lerp(k, 21, 14) + WUP * Lerp(k, 21, 41) + o:GetRight() * 5
		BD.Arm(body, ang, "L", sh, want, left * 0.6 - WUP * 0.6, -left, (want - sh):GetNormalized())
		w.upL, w.foL, w.haL = 0.7, 0.7, 0.7
	end
	-- the other one pushes off the floor
	if pos.upR then
		local want = LerpVector(Ease((k - 0.35) / 0.4), Vector(root.x, root.y, floor + 3) - left * 13 - face * 8, pos.upR - WUP * 20 + face * 5)
		BD.Arm(body, ang, "R", pos.upR, want, -left * 0.6 - face * 0.6, left, (want - pos.upR):GetNormalized())
		w.upR, w.foR, w.haR = 0.45, 0.45, 0.35
	end
	for _, side in ipairs({ "L", "R" }) do
		local hip = pos["th" .. side]
		if hip then
			local s = side == "L" and 1 or -1
			local foot = Vector(stand.x, stand.y, floor + (body.ankle or 3)) + left * (5.5 * s) + face * (side == "L" and 3 or -4)
			-- (the soles are on the floor before the weight is)
			local on = LerpVector(Ease((k - 0.05) / 0.35), Vector(root.x, root.y, floor + 4) + face * 26 + left * (6 * s), foot)
			BD.Leg(body, ang, side, hip, on, (face + left * (0.3 * s)):GetNormalized(), left)
			w["th" .. side], w["ca" .. side], w["ft" .. side] = 0.55, 0.55, 0.35
		end
	end
	BD.Follow(body, root, ang, w, dt, { gain = 12, top = 320, spin = 760, push = 9500 })
end
local function EndRaise(r, why)
	raising[r.who] = nil
	if IsValid(r.by) and r.by.bdRaise == r then
		r.by.bdRaise = nil
		r.by:SetNWEntity("bd_helps", NULL)
		r.by:SetNWFloat("bd_raise", 0)
	end
	local v = r.who
	if IsValid(v) and v:Alive() and IsValid(v.FakeRagdoll) and hg.FakeUp then hg.FakeUp(v, true) end
end
function StartRaise(o, v)
	local rag = v.FakeRagdoll
	local r = { by = o, who = v, rag = rag, at = CurTime() }
	if not IsValid(rag) then o:SetNWEntity("bd_helps", NULL) return end
	o.bdRaise, raising[v] = r, r
	o:SetNWEntity("bd_helps", v)
	o:SetNWFloat("bd_raise", CurTime())
	o:EmitSound("physics/flesh/flesh_impact_hard" .. math.random(3) .. ".wav", 62, 130, 0.5) -- hand in hand
	hook.Add("Think", "Beatdown_Raise", function()
		local now, dt = CurTime(), math.min(FrameTime(), 0.05)
		if dt <= 0 then return end
		for _, q in pairs(raising) do
			local ok, why = pcall(RaiseStep, q, now, dt)
			if not ok then ErrorNoHalt("[beatdown] " .. tostring(why) .. "\n") end
			if not ok or why then EndRaise(q, why) end
		end
		if next(raising) == nil then hook.Remove("Think", "Beatdown_Raise") end
	end)
end

local function Helping(ply, now)
	local e = hg.GetCurrentCharacter(ply)
	local o = IsValid(e) and Helper(ply, e)
	local was = ply.bdHelper
	if was ~= o then
		if IsValid(was) and was:GetNWEntity("bd_helps") == ply then was:SetNWEntity("bd_helps", NULL) end
		ply.bdHelper = o or nil
		if o then
			-- another way of it every time
			o:SetNWInt("bd_helpway", o:GetNWInt("bd_helpway", math.random(3)) % 3 + 1)
			o:SetNWEntity("bd_helps", ply)
		end
	end
	if not o then
		if ply.bdHelp then ply.bdHelp = nil ply:SetNWFloat("bd_help", 0) end
		return
	end
	if not ply.bdHelp then ply.bdHelp, ply.bdHelpBeat = now, 0 ply:SetNWFloat("bd_help", now) end
	Felt(ply, o, now)
	SetOut(ply, ply.bdOutAt + 0.1)
	if now - ply.bdHelp < MODE.BD_HELP then return end
	-- they open their eyes, and are pulled onto their feet by the hand
	Awake(ply)
	ply.bdBeat = math.min(ply.bdBeat or 0, 35)
	ShowBeat(ply)
	SetSafe(ply, now + 1.9)
	if ply.bdHelper and ply.bdHelper.bdSum then ply.bdHelper.bdSum.raised = ply.bdHelper.bdSum.raised + 1 end
	ply.bdHelp, ply.bdHelper = nil, nil
	ply:SetNWFloat("bd_help", 0)
	ply:EmitSound("physics/body/body_medium_impact_soft" .. math.random(7) .. ".wav", 70, 110)
	Say(4, ply, 0, { ply, o })
	StartRaise(o, ply)
end

-- one of a team left, on the last life
local function LastOnes()
	for i = 1, 4 do
		local list, left, one = Players(i), 0, nil
		for _, p in ipairs(list) do if Left(p) then left = left + 1 one = p end end
		local on = #list > 1 and left == 1 and (one.bdLives or 0) <= 1
		for _, p in ipairs(list) do
			local now = on and p == one
			if (p.bdLast or false) ~= now then
				p.bdLast = now or nil
				p:SetNWBool("bd_last", now)
				if p.MeleeDamageMul then p.MeleeDamageMul = Fists(p) end
				if now then Say(1, p, i) end
			end
		end
	end
end

-- nothing stays in the hands but fists and what heals. Whoever takes a weapon (E) has it in
-- their hand for a moment, looks at it, and drops it
local FUMBLE = 0.7
hook.Add("PlayerCanPickupWeapon", "Beatdown_Fists", function(ply, wep)
	if MODE.BD_ARMED or not MODE.BDActive() or (ply.bdTeam or 0) == 0 or MAY_CARRY[wep:GetClass()] then return end
	if not ply:KeyDown(IN_USE) or (ply.bdFumble or 0) > CurTime() or ply.bdAct or ply.bdCharge or ply.organism and ply.organism.otrub then return false end
end)
hook.Add("WeaponEquip", "Beatdown_Fists", function(wep, ply)
	if MODE.BD_ARMED or not MODE.BDActive() or not IsValid(ply) or (ply.bdTeam or 0) == 0 or MAY_CARRY[wep:GetClass()] then return end
	ply.bdFumble = CurTime() + FUMBLE + 0.6
	ply:SetNWFloat("bd_fumble", CurTime() + FUMBLE)
	timer.Simple(0, function() if IsValid(ply) and IsValid(wep) and wep:GetOwner() == ply then ply:SelectWeapon(wep:GetClass()) end end)
	timer.Simple(FUMBLE, function()
		if not IsValid(ply) or not IsValid(wep) or wep:GetOwner() ~= ply then return end
		ply:DropWeapon(wep, nil, ply:GetAimVector() * 60 + ply:GetRight() * 45)
		ply:EmitSound("physics/metal/weapon_impact_soft" .. math.random(3) .. ".wav", 68, 100, 0.8)
		if ply:HasWeapon("weapon_hands_sh") then
			ply:SelectWeapon("weapon_hands_sh")
			local hands = ply:GetWeapon("weapon_hands_sh")
			timer.Simple(0.25, function() if IsValid(hands) and hands.SetFists and IsValid(ply) and ply:Alive() then hands:SetFists(true) end end)
		end
		if (ply.bdFumbleSaid or 0) < CurTime() then ply.bdFumbleSaid = CurTime() + 12 Say(6, ply, 0, ply) end
	end)
end)
-- (and not a shot out of it before that)
hook.Add("StartCommand", "Beatdown_Fumble", function(ply, cmd)
	if (ply.bdFumble or 0) > CurTime() then cmd:RemoveKey(bit.bor(IN_ATTACK, IN_ATTACK2, IN_RELOAD)) end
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

-- somebody turns the camera themself: whoever they look at stays the same until they let go of it
net.Receive("bd_look", function(_, ply)
	if ply:Alive() or (ply.bdLookAt or 0) > CurTime() then return end
	ply.bdLookAt = CurTime() + 0.4
	ply.bdWatchTill = math.max(ply.bdWatchTill or 0, CurTime() + 4.5)
end)

---------------------------------------------------------------------------
-- bodies: three lives each make a lot of them, and every one costs the server physics.
-- One goes after a while, as soon as nobody looks at it (or after twice the time);
-- when there are too many the oldest goes right away
---------------------------------------------------------------------------
local cvBodyTime = CreateConVar("hg_beatdown_body_time", "10", FCVAR_ARCHIVE, "Beatdown: seconds a dead body stays (0 = the whole round)", 0, 300)
local cvBodies = CreateConVar("hg_beatdown_bodies", "6", FCVAR_ARCHIVE, "Beatdown: most dead bodies at once, the oldest go first (0 = no limit)", 0, 60)
local BODY_LEAST = 4 -- (whoever has died looks at their own for three seconds)

local function Seen(rag, live)
	local at = rag:WorldSpaceCenter()
	for _, ply in ipairs(live) do
		local d = at - ply:EyePos()
		local l = d:Length()
		if l < 60 or l < 1800 and d:Dot(ply:GetAimVector()) > l * 0.5 and ply:VisibleVec(at) then return true end
	end
	return false
end

local function CleanBodies(now)
	local time, most = cvBodyTime:GetFloat(), cvBodies:GetInt()
	if time <= 0 and most <= 0 then return end
	local live, used = {}, {}
	for _, ply in player.Iterator() do
		if ply:Alive() then
			live[#live + 1] = ply
			-- somebody's body right now, or what they drag along
			for _, e in ipairs({ ply.FakeRagdoll or NULL, ply.OldRagdoll or NULL, ply:GetNWEntity("carryent") }) do
				if IsValid(e) then used[e] = true end
			end
		end
	end
	local dead = {}
	for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
		-- (only people, and the halves of them: a ragdoll that belongs to the map stays)
		if (rag.organism or IsValid(rag.ply) or rag.hgRipped) and not rag:CreatedByMap() then
			if used[rag] or IsValid(rag.Strangler) or rag.StrangleLocked or rag:IsPlayerHolding() then
				rag.bdDeadAt = nil
			else
				-- (it may have been lying there alive before: the time counts from now)
				rag.bdDeadAt = rag.bdDeadAt or now
				dead[#dead + 1] = rag
			end
		end
	end
	table.sort(dead, function(a, b)
		if a.bdDeadAt ~= b.bdDeadAt then return a.bdDeadAt < b.bdDeadAt end
		return a:EntIndex() < b:EntIndex()
	end)
	local over = most > 0 and #dead - most or 0
	for i, rag in ipairs(dead) do
		local age = now - rag.bdDeadAt
		if age >= BODY_LEAST and (i <= over or time > 0 and age >= time and (age >= time * 2 or not Seen(rag, live))) then rag:Remove() end
	end
end

-- (each of them on their own: something that goes wrong with one used to stop it for everybody after
-- them, nobody came back or was counted out any more, and the round waited for them without an end)
local function Safe(...) return zb.SafeCall(...) end
local One
function MODE:BeatTick()
	if not InPlay() then timer.Remove("Beatdown_Tick") return end
	local now = CurTime()
	if (MODE.NextClean or 0) <= now then
		MODE.NextClean = now + 1
		Safe("Beatdown bodies", CleanBodies, now)
	end
	for _, ply in player.Iterator() do
		-- somebody who joined after it began: where they are fewest, with one life less
		-- (the gamemode leaves them in no team at all, so that is nothing to wait for)
		if (ply.bdTeam or 0) == 0 and not ply.initialspawn and ply:Team() ~= TEAM_SPECTATOR and ply:Team() ~= TEAM_CONNECTING then
			local few, n
			for i = 1, 4 do local c = #Players(i) if not MODE.Gone[i] and c > 0 and (not n or c < n) then few, n = i, c end end
			if few then
				SetTeam(ply, few)
				SetLives(ply, 2)
				-- (counted from here on: without these the end screen could not put them in order, and nobody got one)
				ply.bdKills, ply.bdDeaths = 0, 0
				ply:SetNWInt("bd_kills", 0) ply:SetNWInt("bd_deaths", 0)
				ply.bdSum = { hits = 0, heads = 0, dealt = 0, took = 0, best = 0, used = 0, raised = 0 }
				if ply:Alive() then ply:KillSilent() end
				SetBack(ply, now + 4)
			end
		end
	end
	for _, ply in ipairs(Players()) do Safe("Beatdown player", One, ply, now) end
	Safe("Beatdown last ones", LastOnes)
	if MODE.MoreTick then Safe("Beatdown more", MODE.MoreTick, now) end
	if not MODE.Late and (zb.ROUND_START or now) + (MODE.ROUND_TIME or 720) - now <= MODE.BD_LATE then
		MODE.Late = true
		MODE.NextDrop = math.min(MODE.NextDrop or now, now + 3)
		Say(2)
	end
	if MODE.NextDrop and now >= MODE.NextDrop then
		MODE.NextDrop = now + (MODE.Late and math.Rand(13, 18) or math.Rand(38, 55))
		if #ents.FindByClass("ent_hg_supplydrop") < 3 then self:SupplyDrop() end
	end
end

function One(ply, now)
	if ply:Alive() then
		local org = ply.organism
		if (ply.bdWear or 0) < now and istable(ply.CurAppearance) and ply.CurAppearance.bdWorn ~= ply:GetModel() .. ply.bdTeam then
			ply.bdWear = now + 2
			Wear(ply)
		end
		if ply.bdSafe and ply.bdSafe <= now then SetSafe(ply, nil) end
		if org then
			-- left alone they get over it
			if (ply.bdBeat or 0) > 0 and now - (ply.bdHit and ply.bdHit.at or 0) > 4 then
				ply.bdBeat = math.max(ply.bdBeat - ((org.analgesia or 0) > 0.2 and 1.4 or 0.5), 0)
				ShowBeat(ply)
			end
			-- out cold: five seconds
			if org.otrub then
				ply.bdAwake = nil
				if not ply.bdOutAt then SetOut(ply, now + MODE.BD_OUT)
				elseif now >= ply.bdOutAt then
					ply.bdCounted = true
					ply:Kill()
				else Helping(ply, now) end
			elseif ply.bdOutAt then
				ply.bdAwake = ply.bdAwake or now
				if now - ply.bdAwake > 0.25 then SetOut(ply, nil) ply.bdAwake = nil NoHelp(ply) end
			end
			for id, key in pairs(LASTS) do if ply[key] and now >= ply[key] then Give(ply, id, nil) end end
			if ply.bdRush and org.stamina then org.stamina[1] = org.stamina.max or org.stamina[1] end
			if ply.bdIron then ply.hg_no_fake_until = math.max(ply.hg_no_fake_until or 0, now + 0.3) end
			-- (bots spend theirs as well)
			if ply:IsBot() and (ply.bdStreak or 0) > 0 and math.random(60) == 1 then UsePower(ply, math.random(#MODE.BD_POWERS)) end
			-- owed a fury: as soon as they stand
			if ply.bdOwed and now >= ply.bdOwed and not org.otrub and not IsValid(ply.FakeRagdoll) and ply:OnGround() then StartCharge(ply) end
			if ply.bdCharge and now - ply.bdCharge >= MODE.BD_CHARGE then LetGo(ply) end
			-- a real dose of Fury 13 does the same
			if not ply.bdFury and not ply.bdCharge and (org.berserk or 0) > 1.5 and not org.otrub then
				SetFury(ply, now + MODE.BD_FURY)
				ply.MeleeDamageMul = Fists(ply)
				LetGo(ply)
			end
			if ply.bdFury then
				org.berserk = math.Clamp(org.berserk or 0, 0.9, 2)
				if now >= ply.bdFury then EndFury(ply) end
			end
		end
	else
		Watch(ply)
		-- dead with lives left and no time to come back at (killed without the game saying so): that was a
		-- life like any other, or the round would wait for them for good
		if not ply.bdBack and (ply.bdLives or 0) > 0 and ply.bdDead ~= now then
			SetLives(ply, ply.bdLives - 1)
			if ply.bdLives > 0 then SetBack(ply, now + MODE.BD_BACK) else TeamOut(ply.bdTeam) end
		end
		if ply.bdBack and now >= ply.bdBack then
			SetBack(ply, now + 2) -- (did it not work: once more in a moment)
			Back(ply)
		end
	end
end

-- (once a second: the clock above is going, whatever happened to it)
function MODE:RoundThink()
	if InPlay() and not timer.Exists("Beatdown_Tick") then timer.Create("Beatdown_Tick", 0.1, 0, function() MODE:BeatTick() end) end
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
			local ak, bk = a.bdKills or 0, b.bdKills or 0
			if ak ~= bk then return ak > bk end
			return (a.bdDeaths or 0) < (b.bdDeaths or 0)
		end)
		net.WriteUInt(n, 3)
		net.WriteUInt(math.Clamp(math.Round((MODE.OutAt and MODE.OutAt[n] or CurTime()) - (MODE.Began or CurTime())), 0, 4095), 12)
		net.WriteUInt(math.min(#list, 63), 6)
		for i = 1, math.min(#list, 63) do
			local p = list[i]
			net.WriteEntity(p)
			net.WriteString(p:Nick())
			net.WriteUInt(math.min(p.bdKills or 0, 255), 8)
			net.WriteUInt(math.min(p.bdDeaths or 0, 15), 4)
			local s = p.bdSum or {}
			for _, key in ipairs(MODE.BD_SUMS) do net.WriteUInt(math.Clamp(math.floor(s[key] or 0), 0, 65535), 16) end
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

-- what Overdrive builds on (modes/overdrive/sv_overdrive.lua)
MODE.API = { Players = Players, Left = Left, InPlay = InPlay, SetStreak = SetStreak, SetSafe = SetSafe, SetPower = SetPower, SetOut = SetOut, ShowBeat = ShowBeat, Give = Give,
	LASTS = LASTS, STEPS = STEPS, Say = Say, Who = Who, Thrown = Thrown, Burst = Burst, Roar = Roar, Whole = Whole, Awake = Awake, Pick = Pick, MAY_CARRY = MAY_CARRY, UsePower = UsePower }

local function Admin(ply) return not IsValid(ply) or ply:IsAdmin() end
-- beatdown_power <1-6> [name]: that one, for nothing. beatdown_kills: as much to spend as there can be
concommand.Add("beatdown_power", function(ply, _, args)
	if not Admin(ply) or not InPlay() then return end
	local who = ply
	if args[2] then for _, p in player.Iterator() do if string.find(string.lower(p:Nick()), string.lower(args[2]), 1, true) then who = p end end end
	if not IsValid(who) then return end
	SetStreak(who, MODE.BD_STREAK)
	if not UsePower(who, tonumber(args[1]) or 5) and IsValid(ply) then ply:ChatPrint("[beatdown] not now") end
end)
concommand.Add("beatdown_kills", function(ply) if Admin(ply) and InPlay() and IsValid(ply) then SetStreak(ply, MODE.BD_STREAK) end end)
-- to look at things (admins): beatdown_drop, beatdown_fury
concommand.Add("beatdown_drop", function(ply) if Admin(ply) and InPlay() then MODE:SupplyDrop() end end)
concommand.Add("beatdown_fury", function(ply) if Admin(ply) and InPlay() and IsValid(ply) and ply:Alive() then ply.bdOwed = CurTime() end end)