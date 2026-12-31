local MODE = MODE

util.AddNetworkString("od_weapon") -- s->c: what is in your hands now, and why
util.AddNetworkString("od_gear")   -- s->c: a shift
util.AddNetworkString("od_fx")     -- s->c: something to see and hear

local OD = hg.Overdrive
-- (Beatdown's own: the end of sv_beatdown.lua)
local A = setmetatable({}, { __index = function(_, k) return hg.BeatdownMode.API[k] end })
local HANDS = "weapon_hands_sh"

local function Ready() return OD.On() and A.InPlay() end
local function Fine(o) return IsValid(o) and o:Alive() and not o.odEaten and (o.bdSafe or 0) <= CurTime() end
local function Mid(o)
	local e = hg.GetCurrentCharacter(o)
	return IsValid(e) and e:WorldSpaceCenter() or o:WorldSpaceCenter()
end
local function Clear(a, b) return not util.TraceLine({ start = a, endpos = b, mask = MASK_SOLID_BRUSHONLY }).Hit end

-- kind: 1 dash  2 rewind  3 lightning  4 blades out  5 blades let go  6 ice  7 spat out  8 thrown (the hole)
local function Fx(ply, kind, at, list)
	net.Start("od_fx")
	net.WriteEntity(ply)
	net.WriteUInt(kind, 4)
	net.WriteVector(at)
	net.WriteUInt(math.min(#(list or {}), 31), 5)
	for i = 1, math.min(#(list or {}), 31) do net.WriteVector(list[i]) end
	net.SendPVS(at)
end

-- somebody is hurt by a power
local function Hurt(by, o, n, kind, at, dir)
	local w = by:GetActiveWeapon()
	local info = DamageInfo()
	info:SetAttacker(by)
	info:SetInflictor(IsValid(w) and w or by)
	info:SetDamage(n)
	info:SetDamageType(kind)
	info:SetDamageForce(dir * 40)
	info:SetDamagePosition(at)
	o:TakeDamageInfo(info)
end

---------------------------------------------------------------------------
-- what is in their hands
---------------------------------------------------------------------------
local function Pool(tier)
	local t = {}
	for _, c in ipairs(OD.TIERS[math.Clamp(tier, 1, OD.MAX)]) do if weapons.GetStored(c) then t[#t + 1] = c end end
	return t
end
local function Draw(tier, not1)
	local t = Pool(tier)
	-- (the big one is seldom)
	for _ = 1, 8 do
		local c = t[math.random(#t)]
		if c and c ~= not1 and (c ~= "weapon_hg_dragonslayer" or math.random(3) == 1) then return c end
	end
	return t[1] or "weapon_hg_crowbar"
end
local function Roll(ply, up)
	local g = OD.Gear()
	local r = math.random()
	return Draw(g + (up or 0) + (r < 0.18 and -1 or r > 0.85 and 1 or 0), ply.odClass)
end

local function Melee(w) return IsValid(w) and w.ismelee and w:GetClass() ~= HANDS end
local function Held(ply)
	for _, w in ipairs(ply:GetWeapons()) do if Melee(w) then return w end end
end
local function CanArm(ply)
	return ply:Alive() and not IsValid(ply.FakeRagdoll) and not (ply.organism and ply.organism.otrub) and not ply.bdAct and not ply.odEaten and not OD.Iced(ply) and not ply.bdRaise
end

local function Tell(ply, class, why)
	net.Start("od_weapon")
	net.WriteString(class)
	net.WriteUInt(why, 3)
	net.Send(ply)
end

-- why: 1 you come in  2 a shift  3 a kill  4 you had none  5 out of a crate
local function Arm(ply, class, why)
	ply.odOwe = nil
	for _, w in ipairs(ply:GetWeapons()) do if Melee(w) then w.NoDrop = false ply:StripWeapon(w:GetClass()) end end
	ply:SetSuppressPickupNotices(true)
	ply.odGiving = true
	local ok, w = pcall(ply.Give, ply, class)
	ply.odGiving = nil
	ply:SetSuppressPickupNotices(false)
	if not ok or not IsValid(w) then return end
	w.NoDrop, w.NoHolster = true, false
	w.IsSpawned, w.init = true, true
	ply:SelectWeapon(class)
	ply.odClass, ply.odKeep, ply.odGone = class, nil, nil
	ply:SetNWBool("od_keep", false)
	Tell(ply, class, why)
end
-- as soon as they can hold it
local function Owe(ply, why, wait) ply.odOwe = { why = why, at = CurTime() + (wait or 0) } end

local function KitMore(ply)
	ply.odKeep, ply.odGone, ply.odPast, ply.odEaten = nil, nil, {}, nil
	ply:SetNWBool("od_keep", false)
	Arm(ply, Roll(ply), 1)
end

hook.Add("PlayerCanPickupWeapon", "Overdrive_Hands", function(ply, wep)
	if not OD.On() or not MODE.BDActive() or (ply.bdTeam or 0) == 0 or ply.odGiving then return end
	local c = wep:GetClass()
	if A.MAY_CARRY[c] then return end
	-- only what came out of a crate, and only by hand
	if not Melee(wep) or not wep:GetNWBool("bd_loot") or not ply:KeyDown(IN_USE) or not CanArm(ply) or ply:HasWeapon(c) then return false end
end)
hook.Add("WeaponEquip", "Overdrive_Hands", function(wep, ply)
	if not OD.On() or not MODE.BDActive() or not IsValid(ply) or (ply.bdTeam or 0) == 0 or ply.odGiving or not Melee(wep) then return end
	timer.Simple(0, function()
		if not IsValid(ply) or not IsValid(wep) or wep:GetOwner() ~= ply then return end
		for _, w in ipairs(ply:GetWeapons()) do if w ~= wep and Melee(w) then w.NoDrop = false ply:StripWeapon(w:GetClass()) end end
		wep.NoDrop, wep.NoHolster = true, false
		wep:SetNWBool("bd_loot", false)
		ply:SelectWeapon(wep:GetClass())
		-- yours until you die
		ply.odClass, ply.odKeep, ply.odOwe, ply.odGone = wep:GetClass(), true, nil, nil
		ply:SetNWBool("od_keep", true)
		Tell(ply, wep:GetClass(), 5)
	end)
end)

---------------------------------------------------------------------------
-- the gears
---------------------------------------------------------------------------
local function Shift(n)
	local now = CurTime()
	OD.gear = n
	SetGlobalInt("od_gear", n)
	local left = (zb.ROUND_START or now) + MODE.ROUND_TIME - now
	local hot = n >= OD.MAX
	-- (an Overdrive this late does not end any more)
	OD.next = hot and left < OD.HOT + OD.LONG * 2 and math.huge or now + (hot and OD.HOT or OD.LONG)
	SetGlobalFloat("od_next", OD.next == math.huge and 0 or OD.next)
	-- back sooner, the higher it gets
	hg.BeatdownMode.BD_BACK = hot and 4 or OD.RULES.BD_BACK - (n - 1) * 0.5
	net.Start("od_gear")
	net.WriteUInt(n, 3)
	net.Broadcast()
end

function MODE:Intermission()
	hg.OverdriveRules(true)
	OD.gear, OD.next = 1, nil
	SetGlobalInt("od_gear", 1)
	SetGlobalFloat("od_next", 0)
	hg.BeatdownMode.Intermission(self)
end
function MODE:RoundStart()
	hg.BeatdownMode.RoundStart(self)
	hg.BeatdownMode.NextDrop = CurTime() + 24
	Shift(1)
	for _, ply in ipairs(A.Players()) do if ply:Alive() and not Held(ply) then Owe(ply, 1) end end
end

---------------------------------------------------------------------------
-- freeze frame: the body stops, the clock on it does not
---------------------------------------------------------------------------
local function Thaw(o)
	if not o.odIced then return end
	o.odIced = nil
	o:SetNWFloat("od_ice", 0)
	o:Freeze(false)
	for _, phys in ipairs(o.odIcePhys or {}) do if IsValid(phys) then phys:EnableMotion(true) phys:Wake() end end
	o.odIcePhys = nil
end
local function Ice(o, secs)
	Thaw(o)
	o.odIced = CurTime() + secs
	o:SetNWFloat("od_ice", o.odIced)
	o:Freeze(true)
	o:SetVelocity(-o:GetVelocity())
	local rag = o.FakeRagdoll
	if IsValid(rag) then
		o.odIcePhys = {}
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local phys = rag:GetPhysicsObjectNum(i)
			if IsValid(phys) and phys:IsMotionEnabled() then phys:EnableMotion(false) o.odIcePhys[#o.odIcePhys + 1] = phys end
		end
	end
end

---------------------------------------------------------------------------
-- the powers (the times are counted from the pick: cl_overdrive_power.lua has the bodies)
---------------------------------------------------------------------------
local function EndDash(ply)
	if not ply.odDash then return end
	ply.odDash = nil
	if ply:Alive() and not IsValid(ply.FakeRagdoll) and ply:GetCollisionGroup() == COLLISION_GROUP_WEAPON then ply:SetCollisionGroup(COLLISION_GROUP_PLAYER) end
end

local STEPS = {}
STEPS.slip = {
	{ 0.1, function(ply)
		ply.odDash = {}
		ply:SetCollisionGroup(COLLISION_GROUP_WEAPON)
		Fx(ply, 1, ply:GetPos())
	end },
	{ OD.DASH1 + 0.02, function(ply)
		EndDash(ply)
		A.Give(ply, "slip", OD.POWERS[1].secs)
	end },
}

STEPS.rewind = {
	{ 0.1, function(ply)
		local past = ply.odPast or {}
		local way, was = { ply:GetPos() }, nil
		for i = #past, 1, -1 do
			if CurTime() - past[i][1] > OD.BACK then break end
			way[#way + 1], was = past[i][2], past[i]
		end
		ply.odBack = { way = way, beat = was and was[3] or 0, yaw = was and was[4] }
		Fx(ply, 2, ply:GetPos(), way)
	end },
	{ 0.74, function(ply)
		local b = ply.odBack
		ply.odBack = nil
		if not b then return end
		ply:SetPos(b.way[#b.way] + Vector(0, 0, 1))
		ply:SetLocalVelocity(vector_origin)
		local beat = math.min(b.beat, ply.bdBeat or 0)
		A.Whole(ply)
		ply.bdBeat = beat
		A.ShowBeat(ply)
		ply.odPast = {}
	end },
}

STEPS.wire = { { 0.5, function(ply)
	local from, aim = ply:EyePos(), ply:GetAimVector()
	local first, best
	local all = {}
	for _, o in ipairs(A.Players()) do if o.bdTeam ~= ply.bdTeam and Fine(o) then all[#all + 1] = o end end
	for _, o in ipairs(all) do
		local d = Mid(o) - from
		local l = d:Length()
		-- whoever you look at rather than whoever is closest
		local s = l * (1.7 - d:GetNormalized():Dot(aim))
		if l < 900 and (not best or s < best) and Clear(from, from + d) then first, best = o, s end
	end
	if not first then
		-- nobody there: nothing lost
		A.SetStreak(ply, math.min((ply.bdStreak or 0) + OD.POWERS[3].cost, hg.BeatdownMode.BD_STREAK))
		Fx(ply, 3, ply:GetPos())
		return
	end
	local chain, used, at = { first }, { [first] = true }, Mid(first)
	while #chain < 5 do
		local nxt, near
		for _, o in ipairs(all) do
			if not used[o] then
				local l = Mid(o):Distance(at)
				if l < 480 and (not near or l < near) and Clear(at, Mid(o)) then nxt, near = o, l end
			end
		end
		if not nxt then break end
		chain[#chain + 1], used[nxt], at = nxt, true, Mid(nxt)
	end
	local spots = {}
	for i, o in ipairs(chain) do spots[i] = Mid(o) end
	Fx(ply, 3, ply:GetPos(), spots)
	for i, o in ipairs(chain) do
		timer.Simple((i - 1) * 0.07, function()
			if not Fine(o) or not IsValid(ply) or not Ready() then return end
			local dir = (Mid(o) - from):GetNormalized()
			Hurt(ply, o, 40 - 4 * i, DMG_CLUB, Mid(o), dir)
			if o:Alive() then A.Thrown(o, dir, true, 0.36) end
		end)
	end
end } }

STEPS.blades = { { 0.55, function(ply)
	A.Give(ply, "blades", OD.POWERS[4].secs)
	ply.odBlades = true
	Fx(ply, 4, ply:GetPos())
end } }
local function Blades(ply, now)
	local at = ply:WorldSpaceCenter()
	if ply.bdBlades then
		for _, o in ipairs(A.Players()) do
			if o.bdTeam ~= ply.bdTeam and Fine(o) and (o.odCut or 0) < now then
				local d = Mid(o) - at
				if d:Length2D() < 92 and math.abs(d.z) < 62 and Clear(at, at + d) then
					o.odCut = now + 0.42
					local dir = Vector(d.x, d.y, 0):GetNormalized()
					Hurt(ply, o, 20, DMG_SLASH, Mid(o) + Vector(0, 0, 8), dir)
					if not IsValid(o.FakeRagdoll) then o:SetVelocity(dir * 170) end
				end
			end
		end
	elseif ply.odBlades then
		-- the time is up: they fly at whoever is there
		ply.odBlades = nil
		local list = {}
		for _, o in ipairs(A.Players()) do if #list < 4 and o.bdTeam ~= ply.bdTeam and Fine(o) and Mid(o):Distance(at) < 520 and Clear(at, Mid(o)) then list[#list + 1] = o end end
		local spots = {}
		for i, o in ipairs(list) do
			spots[i] = Mid(o)
			timer.Simple(0.06 + Mid(o):Distance(at) / 1700, function()
				if Fine(o) and IsValid(ply) and Ready() then Hurt(ply, o, 30, DMG_SLASH, Mid(o), (Mid(o) - at):GetNormalized()) end
			end)
		end
		Fx(ply, 5, at, spots)
	end
end

STEPS.hole = { { 0.62, function(ply)
	local from = ply:EyePos()
	local tr = util.TraceHull({ start = from, endpos = from + ply:GetAimVector() * 430, mins = Vector(-14, -14, -14), maxs = Vector(14, 14, 14), mask = MASK_SOLID_BRUSHONLY })
	local at = tr.HitPos - tr.Normal * 22
	local low = util.TraceLine({ start = at, endpos = at - Vector(0, 0, 400), mask = MASK_SOLID_BRUSHONLY })
	at.z = math.min(math.max(at.z, low.HitPos.z + 62), low.HitPos.z + 90)
	local e = ents.Create("ent_od_hole")
	if not IsValid(e) then return end
	e.By, e.Team = ply, ply.bdTeam
	e:SetPos(from + ply:GetAimVector() * 26)
	e.To = at
	e:Spawn()
	Fx(ply, 8, ply:GetPos())
end } }

STEPS.freeze = { { 0.5, function(ply)
	local list = {}
	for _, o in ipairs(A.Players()) do
		if o.bdTeam ~= ply.bdTeam and Fine(o) and Mid(o):Distance(ply:GetPos()) < 1100 then
			Ice(o, OD.ICE)
			list[#list + 1] = Mid(o)
		end
	end
	if #list == 0 then A.SetStreak(ply, math.min((ply.bdStreak or 0) + OD.POWERS[6].cost, hg.BeatdownMode.BD_STREAK)) end
	Fx(ply, 6, ply:GetPos(), list)
end } }

for id, list in pairs(STEPS) do hg.BeatdownMode.API.STEPS[id] = list end
hg.BeatdownMode.API.LASTS.slip, hg.BeatdownMode.API.LASTS.blades = "bdSlip", "bdBlades"

hook.Add("Think", "Overdrive_Power", function()
	if not OD.On() then return end
	for _, ply in player.Iterator() do
		local a, d, b = ply.bdAct, ply.odDash, ply.odBack
		if a and a.at ~= ply.odActAt then
			-- bare hands for it, whatever it is
			ply.odActAt = a.at
			local h = ply:GetWeapon(HANDS)
			if IsValid(h) and ply:GetActiveWeapon() ~= h then ply:SetActiveWeapon(h) end
			ply.odPutAway = true
		elseif not a and ply.odPutAway then
			ply.odPutAway = nil
			local w = Held(ply)
			if IsValid(w) and ply:Alive() then ply:SelectWeapon(w:GetClass()) end
		end
		if d then
			if not a or a.id ~= "slip" or not ply:Alive() then EndDash(ply)
			else
				local at = ply:WorldSpaceCenter()
				for _, o in ipairs(A.Players()) do
					if o.bdTeam ~= ply.bdTeam and not d[o] and Fine(o) and Mid(o):DistToSqr(at) < 66 * 66 then
						d[o] = true
						local f = Angle(0, ply:EyeAngles().y, 0)
						local side = (Mid(o) - at):Dot(f:Right()) > 0 and 1 or -1
						local dir = (f:Forward() + f:Right() * side * 0.9):GetNormalized()
						Hurt(ply, o, 24, DMG_CLUB, Mid(o), dir)
						if o:Alive() then A.Thrown(o, dir, true, 0.5) end
					end
				end
			end
		end
		if b then
			if not a or a.id ~= "rewind" or not ply:Alive() then ply.odBack = nil
			else
				-- the way they came, backwards, all of it in half a second
				local k = math.Clamp((CurTime() - a.at - 0.1) / 0.6, 0, 1)
				k = k * k * (3 - 2 * k)
				local x = 1 + k * (#b.way - 1)
				local i = math.min(math.floor(x), #b.way - 1)
				if #b.way > 1 then
					ply:SetPos(LerpVector(x - i, b.way[i], b.way[i + 1]) + Vector(0, 0, 1))
					ply:SetLocalVelocity(vector_origin)
				end
			end
		end
	end
end)

-- (nobody stands up in the middle of a black hole: ent_od_hole.lua)
hook.Add("Should Fake Up", "Overdrive_Hole", function(ply)
	if (ply.odDragged or 0) > CurTime() or (ply.odIced or 0) > CurTime() then return false end
end)

---------------------------------------------------------------------------
-- ten times a second, after Beatdown's own
---------------------------------------------------------------------------
local nextLoose = 0
local function MoreTick(now)
	if OD.next and now >= OD.next then
		local n = (OD.gear or 1) % OD.MAX + 1
		Shift(n)
		for _, ply in ipairs(A.Players()) do if ply:Alive() and not ply.odKeep then Owe(ply, 2, math.Rand(0, 0.25)) end end
	end
	for _, ply in ipairs(A.Players()) do
		if ply:Alive() then
			-- where they have been
			local past = ply.odPast or {}
			ply.odPast = past
			if (ply.odPastAt or 0) <= now and not ply.bdAct and not ply.odEaten and not IsValid(ply.FakeRagdoll) and ply:OnGround() then
				ply.odPastAt = now + 0.2
				local last = past[#past]
				if not last or last[2]:DistToSqr(ply:GetPos()) > 400 or now - last[1] > 0.6 then past[#past + 1] = { now, ply:GetPos(), ply.bdBeat or 0, ply:EyeAngles().y } end
				while past[1] and now - past[1][1] > OD.BACK + 1 do table.remove(past, 1) end
			end
			if ply.odIced and now >= ply.odIced then Thaw(ply) end
			if ply.bdBlades or ply.odBlades then Blades(ply, now) end
			if ply.bdSlip and ply.organism and ply.organism.stamina then ply.organism.stamina[1] = ply.organism.stamina.max or ply.organism.stamina[1] end
			-- empty hands do not stay empty: thrown, or taken off them
			if not ply.odOwe and not ply.odEaten and not Held(ply) then
				ply.odGone = ply.odGone or now
				if now - ply.odGone > 1.4 then Owe(ply, 4) end
			elseif ply.odGone and Held(ply) then ply.odGone = nil end
			local o = ply.odOwe
			if o and now >= o.at and CanArm(ply) then Arm(ply, Roll(ply, o.why == 3 and math.random(3) == 1 and 1 or 0), o.why) end
		elseif ply.odIced then Thaw(ply) end
	end
	-- what lies about and did not come out of a crate goes
	if now >= nextLoose then
		nextLoose = now + 1
		for _, w in ipairs(ents.FindByClass("weapon_*")) do
			if Melee(w) and not IsValid(w:GetOwner()) and not w:GetNWBool("bd_loot") and not w:CreatedByMap() then
				w.odLoose = w.odLoose or now
				if now - w.odLoose > 7 then w:Remove() end
			else w.odLoose = nil end
		end
	end
end

local function Killed(a, v)
	Thaw(v)
	EndDash(v)
	v.odOwe, v.odBlades, v.odBack, v.odKeep = nil, nil, nil, nil
	-- a kill puts something else in your hands
	if a and a:Alive() and not a.odKeep then Owe(a, 3, 0.55) end
end

---------------------------------------------------------------------------
-- hits: what a weapon does to a body is held back a little (the count of the beating is not),
-- and what they found in a crate takes its share of that
---------------------------------------------------------------------------
hook.Add("EntityTakeDamage", "Overdrive_Soft", function(target, dmg)
	if not Ready() then return end
	local v, a = A.Who(target), A.Who(dmg:GetAttacker())
	if not v or not a or v == a or (v.bdTeam or 0) == 0 then return end
	if not (target:IsPlayer() and IsValid(target.FakeRagdoll)) then dmg:ScaleDamage(0.6) end
end)
local function Soak(v, hitgroup, a)
	-- (a slash is dealt in slices, each of them a fraction of the blow: alone they hardly counted)
	local w = IsValid(a) and a:GetActiveWeapon()
	local k = IsValid(w) and w.ismelee and w.slash and 3 or 1
	local worn = v.armors
	if not worn then return k end
	if hitgroup == HITGROUP_HEAD then return worn.head and k * 0.55 or k end
	if hitgroup == HITGROUP_CHEST or hitgroup == HITGROUP_STOMACH then return worn.torso and k * 0.55 or k end
	return k
end

---------------------------------------------------------------------------
-- crates
---------------------------------------------------------------------------
local VESTS, HELMETS = { "vest2", "vest3", "vest4", "vest7" }, { "helmet1", "helmet3", "helmet5", "helmet7" }
local function Loot(e)
	e.Big = OD.BIG
	e.Hue = true -- (cl: smoke in another colour)
	if OD.forceEat or math.random(OD.EAT) == 1 then e.Eats, OD.forceEat = true, nil end
	local g = OD.Gear()
	local t = {}
	local c1 = Draw(math.min(math.max(g + 2, 4), OD.MAX))
	t[1] = c1
	if math.random(3) > 1 then t[2] = Draw(math.min(math.max(g + 1, 4), OD.MAX), c1) end
	for _ = 1, math.random(1, 3) do t[#t + 1] = A.Pick() end
	if math.random(100) <= 40 then t[#t + 1] = "ent_armor_" .. VESTS[math.random(#VESTS)] end
	if math.random(100) <= 30 then t[#t + 1] = "ent_armor_" .. HELMETS[math.random(#HELMETS)] end
	e.Inside = t
end

-- out of the mouth again (ent_od_maw.lua): whole, and with something going
function OD.SpatOut(ply)
	A.Whole(ply)
	ply.bdBeat = -40
	A.ShowBeat(ply)
	A.SetStreak(ply, math.max(ply.bdStreak or 0, 3))
	A.Give(ply, "blades", 12)
	A.Give(ply, "slip", 9)
	ply.odBlades = true
	A.SetSafe(ply, CurTime() + 2)
	Fx(ply, 7, ply:GetPos())
end

local R = OD.RULES
R.KitMore, R.MoreTick, R.Killed, R.BD_SOAK, R.BD_LOOT = KitMore, MoreTick, Killed, Soak, Loot

local function Wipe()
	for _, c in ipairs({ "ent_od_hole", "ent_od_maw" }) do for _, e in ipairs(ents.FindByClass(c)) do e:Remove() end end
	for _, ply in player.Iterator() do
		Thaw(ply)
		EndDash(ply)
		ply.odOwe, ply.odKeep, ply.odBlades, ply.odBack, ply.odPast, ply.odClass, ply.odGone, ply.odEaten = nil, nil, nil, nil, nil, nil, nil, nil
		ply:SetNWBool("od_keep", false)
	end
end
hook.Add("ZB_PreRoundStart", "Overdrive_Wipe", Wipe)

function MODE:EndRound()
	-- (nobody stays stuck in something while the end is shown)
	for _, c in ipairs({ "ent_od_hole", "ent_od_maw" }) do for _, e in ipairs(ents.FindByClass(c)) do e:Remove() end end
	for _, ply in player.Iterator() do Thaw(ply) EndDash(ply) end
	hg.BeatdownMode.EndRound(self)
end

---------------------------------------------------------------------------
-- to look at things (admins): overdrive_gear <1-6>   overdrive_drop [1: the one that bites]
-- (beatdown_power <1-6> [name], beatdown_kills work here as well)
---------------------------------------------------------------------------
local function Admin(ply) return not IsValid(ply) or ply:IsAdmin() end
concommand.Add("overdrive_gear", function(ply, _, args)
	if not Admin(ply) or not Ready() then return end
	Shift(math.Clamp(math.floor(tonumber(args[1]) or OD.Gear() % OD.MAX + 1), 1, OD.MAX))
	for _, p in ipairs(A.Players()) do if p:Alive() and not p.odKeep then Owe(p, 2) end end
end)
concommand.Add("overdrive_drop", function(ply, _, args)
	if not Admin(ply) or not Ready() then return end
	OD.forceEat = args[1] == "1" or nil
	hg.BeatdownMode:SupplyDrop()
end)