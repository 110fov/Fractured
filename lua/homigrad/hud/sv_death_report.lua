-- Per-round stats and wound data for the death report (cl_death_report.lua).
-- The victim receives one frac_deathreport payload when they die. Works in
-- every mode; the client only shows it when "Always play on death" is on.

util.AddNetworkString("frac_deathreport")

local R = {
	kills = {}, headshots = {}, shots = {}, hits = {}, weaponDmg = {},
	dealtTo = {}, takenFrom = {}, recorded = {}, karmaPrev = {},
	karmaEarned = {}, karmaLost = {}, lifeHarm = {}, lastHit = {}, wounds = {},
}

local DMG_BUCKSHOT = rawget(_G, "DMG_BUCKSHOT") or 0

local function Reset()
	for k, v in pairs(R) do
		if istable(v) then R[k] = {} end
	end
end

local function TracePlayer(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	if IsValid(ent.ply) and ent.ply:IsPlayer() then return ent.ply end
	if hg and hg.RagdollOwner then
		local owner = hg.RagdollOwner(ent)
		if IsValid(owner) and owner:IsPlayer() then return owner end
	end
end

local function PlayerDisplayName(ply)
	local name = (ply.GetPlayerName and ply:GetPlayerName()) or ""
	if name == "" then name = ply:Nick() end
	return name
end

local function WeaponName(wep)
	if not IsValid(wep) or not wep.IsWeapon or not wep:IsWeapon() then return nil end
	local class = wep:GetClass()
	local name = wep.PrintName
	if isstring(name) and string.sub(name, 1, 1) == "#" then
		name = language and language.GetPhrase and language.GetPhrase(string.sub(name, 2)) or string.sub(name, 2)
	end
	local low = string.lower(isstring(name) and name or "")
	if low == "" or low == "scripted weapon" or string.find(low, "base", 1, true) or low == class then
		local c = string.lower(class)
		c = c:gsub("^weapon_", ""):gsub("^hg_", ""):gsub("^tpik_", ""):gsub("_tpik$", ""):gsub("_sh$", ""):gsub("_", " ")
		name = c ~= "" and string.gsub(c, "(%a)([%w']*)", function(a, b) return string.upper(a) .. b end) or class
	end
	return name, class
end

local function WeaponEntry(ply, wep)
	if not IsValid(ply) then return end
	local name, class = WeaponName(wep)
	if not name then return end
	R.weaponDmg[ply] = R.weaponDmg[ply] or {}
	local t = R.weaponDmg[ply]
	t[class] = t[class] or { name = name, dmg = 0, use = 0 }
	return t[class]
end

local function WeaponOf(attacker, dmg)
	local wep = dmg and dmg:GetInflictor()
	if IsValid(wep) and wep.IsWeapon and wep:IsWeapon() then return wep end
	return attacker.GetActiveWeapon and attacker:GetActiveWeapon() or nil
end

local function Favourite(ply)
	local best, bestDmg, bestUse = nil, 0, 0
	for class, w in pairs(R.weaponDmg[ply] or {}) do
		if w.dmg > bestDmg or (bestDmg == 0 and w.dmg == 0 and (w.use or 0) > bestUse) then
			best, bestDmg, bestUse = { class = class, name = w.name }, w.dmg, w.use or 0
		end
	end
	return best
end

local HITGROUP_REGION = {
	[HITGROUP_HEAD] = true, [HITGROUP_CHEST] = true, [HITGROUP_STOMACH] = true,
	[HITGROUP_LEFTARM] = true, [HITGROUP_RIGHTARM] = true,
	[HITGROUP_LEFTLEG] = true, [HITGROUP_RIGHTLEG] = true,
}

local function NormalizeHitgroup(gm)
	if HITGROUP_REGION[gm] then return gm end
	return HITGROUP_CHEST
end

local function DamageKind(dmg)
	if not dmg then return "other" end
	if dmg:IsDamageType(DMG_BURN) then return "fire" end
	if dmg:IsDamageType(DMG_BLAST) then return "blast" end
	if dmg:IsDamageType(DMG_BULLET) or (DMG_BUCKSHOT ~= 0 and dmg:IsDamageType(DMG_BUCKSHOT)) then return "bullet" end
	if dmg:IsDamageType(DMG_SLASH) then return "slash" end
	if dmg:IsDamageType(DMG_CLUB) or dmg:IsDamageType(DMG_CRUSH) or dmg:IsDamageType(DMG_VEHICLE) then return "blunt" end
	if dmg:IsDamageType(DMG_FALL) then return "fall" end
	if dmg:IsDamageType(DMG_DROWN) then return "drown" end
	if dmg:IsDamageType(DMG_SHOCK) or dmg:IsDamageType(DMG_ENERGYBEAM) then return "shock" end
	return "other"
end

---------------------------------------------------------------------------
-- Real hit locations (for the silhouette dots) and real organ/bone injuries
---------------------------------------------------------------------------

-- silhouette design units (torso centre x = 590, body spans y 60..732); each
-- hitgroup is clamped to the matching region so a dot can never leave its limb
local DOT_BOUNDS = {
	[HITGROUP_HEAD] = { 556, 624, 64, 150 },
	[HITGROUP_CHEST] = { 536, 644, 176, 336 },
	[HITGROUP_STOMACH] = { 524, 656, 340, 430 },
	[HITGROUP_LEFTARM] = { 468, 535, 180, 452 },
	[HITGROUP_RIGHTARM] = { 645, 712, 180, 452 },
	[HITGROUP_LEFTLEG] = { 529, 584, 438, 728 },
	[HITGROUP_RIGHTLEG] = { 596, 651, 438, 728 },
}
local DOT_KINDS = { bullet = true, blast = true, slash = true, blunt = true, fall = true, shock = true }
local DOT_CENTRE_X, PELVIS_Y, HEAD_Y = 590, 412, 114

local AMP_FIELDS = {
	larmamputated = HITGROUP_LEFTARM, rarmamputated = HITGROUP_RIGHTARM,
	llegamputated = HITGROUP_LEFTLEG, rlegamputated = HITGROUP_RIGHTLEG,
}

local ORGAN_FIELDS = { "heart", "liver", "stomach", "intestines", "brain", "eyeL", "eyeR", "skull", "jaw", "spine1", "spine2", "spine3", "chest", "pelvis", "larm", "rarm", "lleg", "rleg" }
local ORGAN_FLAGS = { "headOpened", "headArteryPopped", "neckBroken", "jawdislocation", "larmdislocation", "rarmdislocation", "llegdislocation", "rlegdislocation", "larmamputated", "rarmamputated", "llegamputated", "rlegamputated" }

local preSnap = setmetatable({}, { __mode = "k" })

local function OrgOf(ent, ent2)
	local victim = TracePlayer(ent)
	if not IsValid(victim) then victim = TracePlayer(ent2) end
	local org = victim and victim.organism
	if not istable(org) and IsValid(ent) and istable(ent.organism) then org = ent.organism end
	if not istable(org) and IsValid(ent2) and istable(ent2.organism) then org = ent2.organism end
	return org, victim
end

local function SnapshotOrgans(org)
	if not istable(org) then return end
	local s = { vals = {}, flags = {}, lungsL = 0, lungsR = 0, arteries = 0, ribs = tonumber(org.brokenribs) or 0 }
	for _, f in ipairs(ORGAN_FIELDS) do s.vals[f] = tonumber(org[f]) or 0 end
	for _, f in ipairs(ORGAN_FLAGS) do s.flags[f] = org[f] and true or false end
	if istable(org.lungsL) then s.lungsL = tonumber(org.lungsL[1]) or 0 end
	if istable(org.lungsR) then s.lungsR = tonumber(org.lungsR[1]) or 0 end
	s.arteries = istable(org.arterialwounds) and #org.arterialwounds or 0
	return s
end

hook.Add("PreHomigradDamage", "FracDeathReport_Pre", function(ent, dmg, hitgroup, ent2)
	local org = OrgOf(ent, ent2)
	if istable(org) then preSnap[org] = { snap = SnapshotOrgans(org), time = CurTime() } end
end)

local function BonePos(ent, name)
	if not IsValid(ent) or not ent.LookupBone then return end
	local id = ent:LookupBone(name)
	if not id then return end
	local m = ent:GetBoneMatrix(id)
	return m and m:GetTranslation()
end

-- Converts the world-space hit point into a spot on the 2D silhouette using
-- the body's own up/right axes, clamped to the hitgroup's region.
local function HitToDesign(char, hitPos, gm)
	local b = DOT_BOUNDS[gm] or DOT_BOUNDS[HITGROUP_CHEST]
	local dx, dy
	if IsValid(char) and isvector(hitPos) and hitPos:LengthSqr() > 1 then
		local pelvis = BonePos(char, "ValveBiped.Bip01_Pelvis")
		local head = BonePos(char, "ValveBiped.Bip01_Head1")
		local larm = BonePos(char, "ValveBiped.Bip01_L_UpperArm")
		local rarm = BonePos(char, "ValveBiped.Bip01_R_UpperArm")
		if pelvis and head and larm and rarm and pelvis:DistToSqr(hitPos) < 180 * 180 then
			local up = head - pelvis
			local upLen = up:Length()
			if upLen > 1 then
				up:Div(upLen)
				local right = rarm - larm
				right:Sub(up * right:Dot(up))
				if right:LengthSqr() > 0.01 then
					right:Normalize()
					local rel = hitPos - pelvis
					local scale = (PELVIS_Y - HEAD_Y) / upLen
					local vf = rel:Dot(up) / upLen
					dy = PELVIS_Y - vf * (PELVIS_Y - HEAD_Y)
					dx = DOT_CENTRE_X + rel:Dot(right) * scale
				end
			end
		end
	end
	if not dx or dx ~= dx then dx = (b[1] + b[2]) * 0.5 end
	if not dy or dy ~= dy then dy = (b[3] + b[4]) * 0.5 end
	dx = math.Clamp(dx, b[1], b[2])
	dy = math.Clamp(dy, b[3], b[4])
	return math.Round(dx, 1), math.Round(dy, 1)
end

-- the same for others who show where somebody was hit (the VIP mode)
function hg.DeathReportSpot(char, pos, hitgroup)
	local ok, x, y = pcall(HitToDesign, char, pos, NormalizeHitgroup(hitgroup))
	if ok then return x, y end
end

-- round lifecycle: reset everything when a round goes live, sample karma each quarter second
local lastState
hook.Add("Think", "FracDeathReport_State", function()
	if zb then
		local state = zb.ROUND_STATE
		if state ~= lastState then
			lastState = state
			if state == 1 then
				Reset()
				for _, ply in player.Iterator() do R.karmaPrev[ply] = ply.Karma or 100 end
			end
		end
	end
	-- sample karma always: sandbox / warmup have no round state, rounds reset on state 1
	if (R.nextKarma or 0) > CurTime() then return end
	R.nextKarma = CurTime() + 0.25
	for _, ply in player.Iterator() do
		local k = ply.Karma or 100
		local prev = R.karmaPrev[ply]
		if prev then
			local d = k - prev
			if d > 0 then
				R.karmaEarned[ply] = (R.karmaEarned[ply] or 0) + d
			elseif d < 0 then
				R.karmaLost[ply] = (R.karmaLost[ply] or 0) - d
			end
		end
		R.karmaPrev[ply] = k
	end
end)

-- fresh life: clear the per-life wound and kill bookkeeping, keep round totals
hook.Add("Player Spawn", "FracDeathReport_Spawn", function(ply)
	-- outside a running round (sandbox, warmup) each life starts from a clean slate
	if not (zb and zb.ROUND_STATE == 1) then Reset() end
	R.lifeHarm[ply] = nil
	R.lastHit[ply] = nil
	R.wounds[ply] = nil
	R.recorded[ply] = nil
	R.karmaPrev[ply] = ply.Karma or 100
	if istable(ply.organism) then preSnap[ply.organism] = nil end
end)

hook.Add("EntityFireBullets", "FracDeathReport_Shots", function(ent, data)
	local attacker = data and data.Attacker
	if not IsValid(attacker) and IsValid(ent) and ent.GetOwner then attacker = ent:GetOwner() end
	if not IsValid(attacker) or not attacker:IsPlayer() then return end
	R.shots[attacker] = (R.shots[attacker] or 0) + math.max(1, (data and data.Num) or 1)
	local wep = (IsValid(ent) and ent.IsWeapon and ent:IsWeapon()) and ent or attacker:GetActiveWeapon()
	local e = WeaponEntry(attacker, wep)
	if e then e.use = e.use + 1 end
end)

hook.Add("PostEntityFireBullets", "FracDeathReport_Hits", function(ent, bullet)
	local attacker = bullet and bullet.Attacker
	if not IsValid(attacker) and IsValid(ent) and ent.GetOwner then attacker = ent:GetOwner() end
	if not IsValid(attacker) or not attacker:IsPlayer() then return end
	local victim = TracePlayer(bullet.Trace and bullet.Trace.Entity)
	if not IsValid(victim) or victim == attacker or not victim:Alive() then return end
	R.hits[attacker] = (R.hits[attacker] or 0) + 1
end)

hook.Add("EntityTakeDamage", "FracDeathReport_WeaponUse", function(target, dmg)
	local victim = TracePlayer(target)
	if not IsValid(victim) then return end
	local attacker = dmg:GetAttacker()
	if not IsValid(attacker) or not attacker:IsPlayer() or attacker == victim then return end
	local e = WeaponEntry(attacker, WeaponOf(attacker, dmg))
	if e then e.use = e.use + 1 end
end)

hook.Add("HomigradDamage", "FracDeathReport_Damage", function(ent, dmg, hitgroup, ent2, harm)
	if not dmg then return end
	local org, victim = OrgOf(ent, ent2)
	if not IsValid(victim) then return end
	local amount = (isnumber(harm) and harm > 0) and harm * 100 or math.max(dmg:GetDamage(), 0)
	if amount <= 0 then return end

	local gm = NormalizeHitgroup(hitgroup)
	local kind = DamageKind(dmg)
	local h = isnumber(harm) and harm or (amount / 100)

	local w = R.wounds[victim]
	if not w then w = {} R.wounds[victim] = w end
	local rec = w[gm]
	if not rec then rec = { hits = 0, harm = 0, maxHit = 0, types = {}, organs = {}, dots = {} } w[gm] = rec end
	rec.organs = rec.organs or {}
	rec.dots = rec.dots or {}
	rec.hits = rec.hits + 1
	rec.harm = rec.harm + h
	if h > rec.maxHit then rec.maxHit = h end
	rec.types[kind] = (rec.types[kind] or 0) + 1

	-- where on the silhouette this hit landed
	local snapRec = org and preSnap[org]
	if snapRec then preSnap[org] = nil end
	local dx, dy
	if DOT_KINDS[kind] and amount > 0.5 and #rec.dots < 12 then
		local char = IsValid(ent2) and ent2 or (hg.GetCurrentCharacter and hg.GetCurrentCharacter(victim)) or nil
		local ok, hx, hy = pcall(HitToDesign, char, dmg:GetDamagePosition(), gm)
		if ok and hx then dx, dy = hx, hy end
		if not dx then
			local b = DOT_BOUNDS[gm] or DOT_BOUNDS[HITGROUP_CHEST]
			dx, dy = (b[1] + b[2]) * 0.5, (b[3] + b[4]) * 0.5
		end
		rec.dots[#rec.dots + 1] = { x = dx, y = dy }
	end

	-- real organ / bone injuries: what actually changed in the organism during this hit
	if org and snapRec and (CurTime() - (snapRec.time or -99)) < 0.5 then
		local before = snapRec.snap
		local recOrg = rec.organs
		local function add(key) recOrg[key] = (recOrg[key] or 0) + 1 end
		local function grew(f, eps) return (tonumber(org[f]) or 0) > (before.vals[f] or 0) + (eps or 0.0005) end
		local function newFlag(f) return org[f] and not before.flags[f] end
		local splitArm = (dy or 300) >= 345
		local splitLeg = (dy or 500) >= 585
		if grew("brain") then add("brain") end
		if grew("skull") then add("skull") end
		if grew("jaw") or newFlag("jawdislocation") then add("jaw") end
		if grew("spine3") or newFlag("neckBroken") then add("spine3") end
		if grew("spine2") then add("spine2") end
		if grew("spine1") then add("spine1") end
		if grew("chest") then add("chest") end
		if (tonumber(org.brokenribs) or 0) > (before.ribs or 0) then add("chest") end
		if grew("pelvis") then add("pelvis") end
		if grew("heart") then add("heart") end
		if grew("liver") then add("liver") end
		if grew("stomach") then add("stomach") end
		if grew("intestines") then add("intestines") end
		if grew("eyeL") then add("eyeL") end
		if grew("eyeR") then add("eyeR") end
		if istable(org.lungsL) and (tonumber(org.lungsL[1]) or 0) > before.lungsL + 0.0005 then add("lungsL") end
		if istable(org.lungsR) and (tonumber(org.lungsR[1]) or 0) > before.lungsR + 0.0005 then add("lungsR") end
		if grew("larm") or newFlag("larmdislocation") then add(splitArm and "larmup" or "larmdown") end
		if grew("rarm") or newFlag("rarmdislocation") then add(splitArm and "rarmup" or "rarmdown") end
		if grew("lleg") or newFlag("llegdislocation") then add(splitLeg and "llegup" or "llegdown") end
		if grew("rleg") or newFlag("rlegdislocation") then add(splitLeg and "rlegup" or "rlegdown") end
		if istable(org.arterialwounds) then
			local n = #org.arterialwounds
			for i = (before.arteries or 0) + 1, n do
				local wound = org.arterialwounds[i]
				local artery = istable(wound) and wound[7] or nil
				if isstring(artery) then add(artery) end
			end
		end
	end

	-- actual amputations (organism flags) mark the matching limb's wound record
	if org then
		for field, limbGm in pairs(AMP_FIELDS) do
			if org[field] then
				if not w[limbGm] then
					w[limbGm] = { hits = 1, harm = 0, maxHit = 0, types = {}, organs = {}, dots = {} }
				end
				w[limbGm].amputated = true
			end
		end
	end

	local attacker = TracePlayer(dmg:GetAttacker())
	if IsValid(attacker) and attacker ~= victim then
		local lh = R.lifeHarm[victim]
		if not lh then lh = {} R.lifeHarm[victim] = lh end
		lh[attacker] = (lh[attacker] or 0) + h
		R.lastHit[victim] = { hitgroup = gm, time = CurTime(), attacker = attacker }

		R.dealtTo[attacker] = R.dealtTo[attacker] or {}
		R.dealtTo[attacker][victim] = (R.dealtTo[attacker][victim] or 0) + amount

		R.takenFrom[victim] = R.takenFrom[victim] or {}
		R.takenFrom[victim][attacker] = (R.takenFrom[victim][attacker] or 0) + amount

		local e = WeaponEntry(attacker, WeaponOf(attacker, dmg))
		if e then e.dmg = e.dmg + amount end
	else
		R.lastHit[victim] = { hitgroup = gm, time = CurTime(), attacker = IsValid(attacker) and victim or nil }
	end
end)

local function BuildReport(ply, killer, suicide)
	local fav = Favourite(ply)

	local wounds = {}
	for gm, rec in pairs(R.wounds[ply] or {}) do
		wounds[#wounds + 1] = {
			group = gm,
			hits = rec.hits,
			harm = rec.harm,
			maxHit = rec.maxHit,
			types = rec.types,
			organs = rec.organs or {},
			dots = rec.dots or {},
			amputated = rec.amputated == true,
		}
	end

	local dealt, taken = {}, {}
	for victim, amt in pairs(R.dealtTo[ply] or {}) do
		if IsValid(victim) and amt > 0 then
			dealt[#dealt + 1] = { name = PlayerDisplayName(victim), dmg = math.Round(amt) }
		end
	end
	for attacker, amt in pairs(R.takenFrom[ply] or {}) do
		if IsValid(attacker) and amt > 0 then
			taken[#taken + 1] = { name = PlayerDisplayName(attacker), dmg = math.Round(amt) }
		end
	end
	table.sort(dealt, function(a, b) return a.dmg > b.dmg end)
	table.sort(taken, function(a, b) return a.dmg > b.dmg end)

	local killerInfo
	if IsValid(killer) and killer:IsPlayer() then
		killerInfo = {
			name = PlayerDisplayName(killer),
			nick = killer:Nick(),
			steamid = killer:SteamID64() or killer:SteamID() or "",
		}
	end

	return {
		kills = R.kills[ply] or 0,
		headshots = R.headshots[ply] or 0,
		weapon = fav and fav.name or "",
		shots = R.shots[ply] or 0,
		hits = R.hits[ply] or 0,
		karma = math.Round(ply.Karma or 100),
		karmaEarned = math.Round(R.karmaEarned[ply] or 0),
		karmaLost = math.Round(R.karmaLost[ply] or 0),
		dealtTo = dealt,
		takenFrom = taken,
		killer = killerInfo,
		suicide = suicide == true,
		wounds = wounds,
	}
end

local function SendReport(ply, killer, suicide)
	local data = BuildReport(ply, killer, suicide)
	net.Start("frac_deathreport")
		net.WriteTable(data)
	net.Send(ply)
end

local function RecordKill(victim, fallback)
	if not IsValid(victim) or not victim:IsPlayer() or R.recorded[victim] then return end
	R.recorded[victim] = true

	local killer, most = nil, 0
	for who, amt in pairs(R.lifeHarm[victim] or {}) do
		if IsValid(who) and who:IsPlayer() and amt > most then killer, most = who, amt end
	end
	local lh = R.lastHit[victim]
	if not IsValid(killer) and lh and (CurTime() - (lh.time or 0)) <= 5 and IsValid(lh.attacker) then
		killer = lh.attacker
	end
	if not IsValid(killer) and IsValid(fallback) and fallback:IsPlayer() then killer = fallback end

	local suicide = IsValid(killer) and killer == victim
	if suicide then killer = nil end

	if IsValid(killer) then
		R.kills[killer] = (R.kills[killer] or 0) + 1
		if lh and lh.hitgroup == HITGROUP_HEAD and (CurTime() - (lh.time or 0)) <= 3 and lh.attacker == killer then
			R.headshots[killer] = (R.headshots[killer] or 0) + 1
		end
	end

	SendReport(victim, killer, suicide)
end

-- delay a hair so the fatal hit's HomigradDamage data is already recorded
local function OnDeath(ply, inflictor, attacker)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	timer.Simple(0.1, function()
		if IsValid(ply) and ply:IsPlayer() and not ply:Alive() then RecordKill(ply, attacker) end
	end)
end
hook.Add("PlayerDeath", "FracDeathReport_Kill", OnDeath)
hook.Add("Player_Death", "FracDeathReport_Kill", OnDeath)
