local MODE = MODE

-- Hide and seek, the second half of it:
--   five minutes in, supply drops with something to fight with come down for the hiders
--   the time is over: areas open. A hider who stands in one for long enough is out
--   everybody who was left got out: the police come for the seekers (cl_hns_escape.lua shows it)

util.AddNetworkString("hns_out")    -- s->c: 1 the areas are open, 2 somebody got out (name), 3 a drop is on its way (where)
util.AddNetworkString("hns_finale") -- s->c: where, which way, how much room, the seekers

local UP = Vector(0, 0, 1)
local ARMS = { "weapon_bat", "weapon_hg_crowbar", "weapon_hg_machete", "weapon_hatchet", "weapon_leadpipe", "weapon_hg_shovel", "weapon_kitchenknife", "weapon_sogknife", "weapon_hg_axe", "weapon_hg_fireaxe", "weapon_hammer", "weapon_pan", "weapon_hg_katana" }

local function Living(seekers)
	local t = {}
	for _, p in player.Iterator() do
		if p:Alive() and p:Team() ~= TEAM_SPECTATOR and (p.hnsSeeker == true) == seekers and (seekers or p:Team() == 1) then t[#t + 1] = p end
	end
	return t
end
local function Body(p) return IsValid(p.FakeRagdoll) and p.FakeRagdoll or p end
local function Tell(kind, to, fn)
	net.Start("hns_out")
	net.WriteUInt(kind, 2)
	if fn then fn() end
	if to then net.Send(to) else net.Broadcast() end
end

---------------------------------------------------------------------------
-- places: a few spawns, and what can be walked to from them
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
	if out[1] and navmesh.IsLoaded() then
		for _, a in ipairs(navmesh.Find(out[1], 3800, 400, 400) or {}) do
			if #out > 160 then break end
			if a:GetSizeX() > 120 and a:GetSizeY() > 120 and not a:IsUnderwater() then Put(a:GetCenter() + UP * 4) end
		end
	end
	return out
end
-- how much of a circle there is level and free (0..1), and its floor
local function Ground(pos, radius)
	local mid = util.TraceLine({ start = pos + UP * 40, endpos = pos - UP * 120, mask = MASK_SOLID_BRUSHONLY })
	if mid.StartSolid or not mid.Hit or mid.HitSky or mid.HitNormal.z < 0.9 or bit.band(util.PointContents(mid.HitPos + UP * 4), CONTENTS_WATER) ~= 0 then return 0 end
	local at, good, all = mid.HitPos, 0, 0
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
	if util.TraceLine({ start = at + UP * 10, endpos = at + UP * 84, mask = MASK_SOLID_BRUSHONLY }).Hit then return 0 end
	return good / all, at
end

---------------------------------------------------------------------------
-- supply drops
---------------------------------------------------------------------------
local function DropPlace(live)
	local hull = { mins = Vector(-22, -22, 0), maxs = Vector(22, 22, 40), mask = MASK_SOLID }
	local best, bestS
	for i = 1, 46 do
		-- within reach of a hider, but not on top of one: it gives nobody away
		local base = live[math.random(#live)]:GetPos()
		local out = Angle(0, math.Rand(0, 360), 0):Forward() * math.Rand(350, i > 26 and 2600 or 1300)
		local g = util.TraceLine({ start = base + out + UP * 160, endpos = base + out - UP * 900, mask = MASK_SOLID })
		if g.Hit and not g.StartSolid and g.HitNormal.z > 0.85 and bit.band(util.PointContents(g.HitPos + UP * 4), CONTENTS_WATER) == 0 then
			hull.start, hull.endpos = g.HitPos + UP * 8, g.HitPos + UP * 8
			if not util.TraceHull(hull).Hit then
				local up = util.TraceLine({ start = g.HitPos + UP * 40, endpos = g.HitPos + UP * 1500, mask = MASK_SOLID })
				local high = up.HitPos.z - g.HitPos.z
				local s = math.min(high, 1400) + (up.HitSky and 500 or 0) + math.Rand(0, 420)
				if high > 130 and (not bestS or s > bestS) then best, bestS = { g.HitPos, up.HitPos - UP * 60 }, s end
			end
		end
	end
	return best
end
function MODE:HNSDrop()
	local live = Living(false)
	if #live == 0 then return false end
	local at = DropPlace(live)
	if not at then return false end
	local yaw, wait = math.Rand(0, 360), 3.4
	-- (the plane: modes/beatdown/cl_beatdown_drop.lua)
	net.Start("bd_drop")
	net.WriteVector(at[1])
	net.WriteFloat(at[2].z)
	net.WriteFloat(yaw)
	net.Broadcast()
	Tell(3, live, function() net.WriteVector(at[1]) end)
	timer.Simple(wait, function()
		if not MODE.HNSActive() or zb.ROUND_STATE ~= 1 then return end
		local e = ents.Create("ent_hg_supplydrop")
		if not IsValid(e) then return end
		e.Inside = {}
		local pool = {}
		for _, c in ipairs(ARMS) do if weapons.GetStored(c) then pool[#pool + 1] = c end end
		for i = 1, math.Clamp(#live, 2, 4) do e.Inside[i] = table.remove(pool, math.random(#pool)) end
		e.Ground = at[1]
		e:SetPos(at[2])
		e:SetAngles(Angle(0, yaw, 0))
		e:Spawn()
	end)
	return true
end

---------------------------------------------------------------------------
-- the way out
---------------------------------------------------------------------------
local function Areas()
	local pool, got = Samples(70), {}
	local hunters, hidden = Living(true), Living(false)
	local want = math.Clamp(math.ceil(#hidden / 3) + 1, 2, 3)
	local fits = {}
	for _, p in ipairs(pool) do
		local flat, ground = Ground(p, MODE.HNS_OUT_R)
		if flat > 0.35 then fits[#fits + 1] = { ground, flat } end
	end
	for _ = 1, want do
		local best, at
		for _, f in ipairs(fits) do
			local s = f[2] * 700 + math.Rand(0, 500)
			for _, o in ipairs(got) do local d = o:Distance(f[1]) if d < 500 then s = s - 9000 elseif d < 1500 then s = s - (1500 - d) end end
			-- not where the seekers stand, and not where a hider lies already
			for _, p in ipairs(hunters) do local d = p:GetPos():Distance(f[1]) if d < 900 then s = s - (900 - d) * 1.4 end end
			for _, p in ipairs(hidden) do local d = p:GetPos():Distance(f[1]) if d < 600 then s = s - (600 - d) * 2 elseif d > 2800 then s = s - (d - 2800) * 0.5 end end
			if not best or s > best then best, at = s, f[1] end
		end
		if at and best > -5000 then got[#got + 1] = at end
	end
	if #got == 0 then got[1] = pool[1] end
	return got
end

function MODE:HNSEscapeOpen()
	local list = Areas()
	if #list == 0 then return false end
	MODE.HNSEscapeAt, MODE.HNSAreas = CurTime(), list
	-- the clock goes on
	hg.UpdateRoundTime(CurTime() - zb.ROUND_START + MODE.HNS_ESCAPE, zb.ROUND_START, zb.ROUND_BEGIN)
	SetGlobalFloat("hns_out_end", CurTime() + MODE.HNS_ESCAPE)
	for i = 1, 3 do SetGlobalVector("hns_out_" .. i, list[i] or vector_origin) end
	Tell(1)
	return true
end

local function Out(ply)
	ply.hnsEscaped = true
	ply:SetNWFloat("hns_out", 1)
	ply.hnsPursuer = nil
	local name = ply.GetPlayerName and ply:GetPlayerName() or ""
	Tell(2, nil, function() net.WriteString(name ~= "" and name or ply:Nick()) net.WriteEntity(ply) end)
	-- (the picture goes black first)
	timer.Simple(0.7, function()
		if not IsValid(ply) or not ply:Alive() or not MODE.HNSActive() then return end
		if IsValid(ply.FakeRagdoll) and hg.FakeUp then hg.FakeUp(ply, true) end
		ply:StripWeapons()
		ply:KillSilent()
	end)
end

-- how it ends: true now, false not yet, nil ask the usual way
function MODE:HNSEscapeRule()
	local now = CurTime()
	if MODE.HNSFinaleUntil then return now >= MODE.HNSFinaleUntil end
	if not MODE.HNSReleasedFlag then return end
	local hunters, hidden = Living(true), Living(false)
	if not MODE.HNSEscapeAt then
		if #hunters > 0 and #hidden > 0 and now >= zb.ROUND_START + zb.ROUND_TIME - 0.6 then
			if MODE:HNSEscapeOpen() then return false end
		end
		return
	end
	local got, going = 0, 0
	for _, p in player.Iterator() do if p.hnsEscaped then got = got + 1 if p:Alive() then going = going + 1 end end end
	if #hunters == 0 then return end
	if #hidden == 0 and got > 0 then
		-- (nobody was killed on the way there)
		if not MODE.HNSLostOne then MODE:HNSFinale(hunters) return false end
		return true
	end
	if going > 0 then return false end
	if now >= MODE.HNSEscapeAt + MODE.HNS_ESCAPE - 0.5 then return true end
	return false
end

function MODE:HNSEscapeTick()
	local now = CurTime()
	-- (asked more than once a tick)
	if now - (MODE.HNSEscapeTicked or 0) < 0.45 and now >= (MODE.HNSEscapeTicked or 0) then return end
	MODE.HNSEscapeTicked = now
	if zb.ROUND_STATE ~= 1 or not MODE.HNSReleasedFlag or MODE.HNSFinaleUntil then return end
	if not MODE.HNSEscapeAt then
		local began = MODE.HNSRoundStartAt
		if not began then return end
		MODE.HNSNextDrop = MODE.HNSNextDrop or began + MODE.HNS_DROP_AT
		if now >= MODE.HNSNextDrop then MODE.HNSNextDrop = now + (MODE:HNSDrop() and MODE.HNS_DROP_EVERY or 6) end
		return
	end
	local hunters = Living(true)
	local function In(p, at, more)
		local pos = Body(p):GetPos()
		local dz = pos.z - at.z
		return dz > -40 and dz < 90 and (pos - at):Length2DSqr() < (MODE.HNS_OUT_R + (more or 0)) ^ 2
	end
	for _, p in ipairs(Living(false)) do
		if not p.hnsEscaped then
			local at
			for _, a in ipairs(MODE.HNSAreas) do if In(p, a) then at = a break end end
			local held = false
			if at then for _, s in ipairs(hunters) do if In(s, at) and not (s.organism and s.organism.otrub) then held = true break end end end
			local k = p.hnsOutK or 0
			if at and not (p.organism and p.organism.otrub) then if not held then k = k + 0.5 / MODE.HNS_OUT_HOLD end else k = k - 0.5 / 3 end
			p.hnsOutK = math.Clamp(k, 0, 1)
			if p:GetNWFloat("hns_out", 0) ~= p.hnsOutK then p:SetNWFloat("hns_out", p.hnsOutK) end
			if p:GetNWBool("hns_out_held") ~= held then p:SetNWBool("hns_out_held", held) end
			if p.hnsOutK >= 1 then Out(p) end
		end
	end
end
hook.Add("PlayerDeath", "HNS_Escape", function(ply)
	if MODE.HNSActive() and MODE.HNSEscapeAt and not ply.hnsSeeker and not ply.hnsEscaped then MODE.HNSLostOne = true end
end)

---------------------------------------------------------------------------
-- the police
---------------------------------------------------------------------------
-- open ground for it: from where the seekers stand to where the police come from
local function Stage()
	local best
	for _, p in ipairs(Samples(26)) do
		local g = util.TraceLine({ start = p + UP * 30, endpos = p - UP * 90, mask = MASK_SOLID_BRUSHONLY })
		if g.Hit and not g.StartSolid and g.HitNormal.z > 0.9 then
			local at = g.HitPos
			local sky = util.TraceLine({ start = at + UP * 60, endpos = at + UP * 1500, mask = MASK_SOLID_BRUSHONLY }).HitSky and 260 or 0
			for i = 0, 11 do
				local f = Angle(0, i * 30, 0):Forward()
				local r = f:Angle():Right()
				local room = 900
				for _, side in ipairs({ -90, 0, 90 }) do
					local from = at + r * side + UP * 44
					if util.TraceLine({ start = at + UP * 44, endpos = from, mask = MASK_SOLID_BRUSHONLY }).Hit then room = 0 break end
					local tr = util.TraceLine({ start = from, endpos = from + f * 620, mask = MASK_SOLID_BRUSHONLY })
					room = math.min(room, tr.Fraction * 620)
				end
				-- the floor has to go on
				for d = 60, 420, 60 do
					local q = util.TraceLine({ start = at + f * d + UP * 40, endpos = at + f * d - UP * 60, mask = MASK_SOLID_BRUSHONLY })
					if not q.Hit or math.abs(q.HitPos.z - at.z) > 16 then room = math.min(room, d - 60) break end
				end
				local back = util.TraceLine({ start = at + UP * 44, endpos = at - f * 200 + UP * 44, mask = MASK_SOLID_BRUSHONLY }).Fraction * 200
				local s = room + back * 0.6 + sky + math.Rand(0, 60)
				if not best or s > best.s then best = { s = s, at = at, yaw = i * 30, room = room } end
			end
		end
	end
	return best
end
function MODE:HNSFinale(hunters)
	local st = Stage() or { at = hunters[1]:GetPos(), yaw = hunters[1]:EyeAngles().y, room = 300 }
	MODE.HNSOutAll = true
	MODE.HNSFinaleUntil = CurTime() + MODE.HNS_FINALE
	MODE.HNSStageAt = st.at
	net.Start("hns_finale")
	net.WriteFloat(CurTime())
	net.WriteVector(st.at)
	net.WriteFloat(st.yaw)
	net.WriteFloat(st.room)
	net.WriteUInt(math.min(#hunters, 6), 4)
	for i = 1, math.min(#hunters, 6) do
		local w = hunters[i]:GetActiveWeapon()
		if not IsValid(w) or w:GetClass() == "weapon_hands_sh" then
			for _, o in ipairs(hunters[i]:GetWeapons()) do if o.ismelee and o:GetClass() ~= "weapon_hands_sh" then w = o break end end
		end
		net.WriteEntity(hunters[i])
		net.WriteString(IsValid(w) and w.WorldModel or "")
	end
	net.Broadcast()
	for _, p in ipairs(hunters) do p:Freeze(true) p.hnsFrozen = true end
	-- they are out of it for real
	timer.Simple(8.5, function()
		for _, p in ipairs(hunters) do if IsValid(p) and p.hnsFrozen then p.hnsFrozen = nil p:Freeze(false) if p:Alive() and MODE.HNSFinaleUntil then p:KillSilent() end end end
	end)
end
hook.Add("SetupPlayerVisibility", "HNS_Finale", function()
	if MODE.HNSFinaleUntil and MODE.HNSStageAt then AddOriginToPVS(MODE.HNSStageAt + UP * 60) end
end)

function MODE:HNSEscapeReset()
	MODE.HNSEscapeAt, MODE.HNSAreas, MODE.HNSNextDrop, MODE.HNSOutAll, MODE.HNSFinaleUntil, MODE.HNSStageAt, MODE.HNSLostOne = nil
	SetGlobalFloat("hns_out_end", 0)
	for _, p in player.Iterator() do
		p.hnsEscaped, p.hnsOutK = nil, nil
		if p:GetNWFloat("hns_out", 0) ~= 0 then p:SetNWFloat("hns_out", 0) end
		if p:GetNWBool("hns_out_held") then p:SetNWBool("hns_out_held", false) end
	end
end

-- hns_drop_now, hns_escape_now, hns_finale_now: that part of it, now
for name, fn in pairs({
	hns_drop_now = function() MODE:HNSDrop() end,
	hns_escape_now = function() MODE:HNSEscapeOpen() end,
	hns_finale_now = function() local t = Living(true) if #t > 0 then MODE:HNSFinale(t) end end,
}) do
	concommand.Add(name, function(ply)
		if IsValid(ply) and not ply:IsAdmin() then return end
		if not MODE.HNSActive() then print("[hideandseek] no Hide and Seek round running") return end
		fn()
	end)
end