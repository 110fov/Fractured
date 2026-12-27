-- Oil: it runs out of whatever has a hole in it, stays on the floor for the whole round and burns
-- along its own trail. (Replaces the two copies of the old gasoline code, which sent the whole
-- list to everybody every second.)
--
-- hg.gasolinePath[i] = { pos, state, owner, id, normal, size }
--   state: false = oil, a time = burning since then, true = burnt out. Others may set it (a match,
--   a lighter, vfire): it is noticed and spread from here.
-- hg.oil.Add(pos, normal, size)          server: a drop on the floor
-- hg.oil.Ignite(pos, radius, owner)      server: lights what lies there. true when something did
-- hg_oil_quality 0..3                    client: how many flames at once

hg.drums = hg.drums or {}
hg.drums2 = hg.drums2 or {}
hg.gasolinePath = hg.gasolinePath or {}
hg.oil = hg.oil or {}
local O = hg.oil

hg.gas_models = {
	["models/props_c17/oildrum001_explosive.mdl"] = true,
	["models/props_junk/gascan001a.mdl"] = true,
	["models/props_junk/metalgascan.mdl"] = true,
}

-- the open hole on top of the drum: matches go in here (from the middle of its top)
local HOLE = { ["models/props_c17/oildrum001_explosive.mdl"] = Vector(10, 0, 0) }

local CELL = 48
local MAX = 1800
local floor, random, rand, min, max = math.floor, math.random, math.Rand, math.min, math.max
local function Key(x, y, z) return floor(x / CELL) .. "," .. floor(y / CELL) .. "," .. floor(z / 64) end

if SERVER then
	util.AddNetworkString("gas particle")
	util.AddNetworkString("hg_oil")

	local cells, dirty, queue = {}, {}, {}
	local nextId, freeIds = 1, {}
	local up, zero = Vector(0, 0, 1), Angle(0, 0, 0)

	local function Near(pos, radius, fn)
		local r2 = radius * radius
		for x = -1, 1 do for y = -1, 1 do for z = -1, 1 do
			local c = cells[Key(pos.x + x * CELL, pos.y + y * CELL, pos.z + z * 64)]
			if c then
				for p in pairs(c) do
					if p[1]:DistToSqr(pos) <= r2 and fn(p) then return true end
				end
			end
		end end end
	end
	O.Near = Near

	local function Forget(i)
		local p = table.remove(hg.gasolinePath, i)
		if not p then return end
		local c = cells[p.cell]
		if c then c[p] = nil if not next(c) then cells[p.cell] = nil end end
		freeIds[#freeIds + 1] = p[4]
	end

	local function Later(p, at, owner)
		if p.due and p.due <= at then return end
		p.due = at
		p.lighter = owner
		queue[p] = at
	end

	-- a burning drop lights its neighbours, the further away the later: the fire runs
	local function Lit(p)
		p.lit = p[2]
		p.ends = p[2] + 20 + p[6] * 0.9 + rand(0, 6)
		dirty[p] = true
		Near(p[1], 46, function(q)
			if q[2] == false then Later(q, CurTime() + 0.04 + q[1]:Distance(p[1]) / 190, p[3]) end
		end)
	end

	function O.Add(pos, normal, size)
		normal = normal or up
		local grown
		Near(pos, 10, function(p)
			if p[2] == false and p[5]:Dot(normal) > 0.8 then
				if p[6] < 22 then p[6] = min(p[6] + 0.8, 22) dirty[p] = true end
				grown = p
				return true
			end
		end)
		if grown then return grown end
		if #hg.gasolinePath >= MAX then
			-- the oldest that is burnt out, else the oldest
			local gone = 1
			for i, p in ipairs(hg.gasolinePath) do if p[2] == true then gone = i break end end
			Forget(gone)
		end
		local id = table.remove(freeIds)
		if not id then id = nextId nextId = nextId + 1 end
		local p = { Vector(pos), false, nil, id, Vector(normal), size or 9 }
		p.cell = Key(pos.x, pos.y, pos.z)
		cells[p.cell] = cells[p.cell] or {}
		cells[p.cell][p] = true
		hg.gasolinePath[#hg.gasolinePath + 1] = p
		dirty[p] = true
		-- poured into the fire
		Near(pos, 46, function(q)
			if isnumber(q[2]) then Later(p, CurTime() + 0.15, q[3]) return true end
		end)
		return p
	end

	function O.Ignite(pos, radius, owner)
		local any = false
		if not hg.gasolinePath[1] then return any end
		for _, p in ipairs(hg.gasolinePath) do
			if p[2] == false and p[1]:DistToSqr(pos) <= radius * radius then
				p[2], p[3] = CurTime(), IsValid(owner) and owner or p[3]
				Lit(p)
				any = true
			end
		end
		return any
	end

	-- a shot into the oil
	hook.Add("PostEntityFireBullets", "hg_oil", function(ent, data)
		if not hg.gasolinePath[1] then return end
		local tr = data and data.Trace
		if not (tr and tr.HitPos) then return end
		-- (the gun can be gone by the time its bullet comes out of somebody)
		local by = data.Attacker
		if IsValid(ent) then by = ent:IsPlayer() and ent or ent:GetOwner() end
		O.Ignite(tr.HitPos, 20, by)
	end)

	local function Send(list, who)
		for from = 1, #list, 120 do
			local n = min(#list - from + 1, 120)
			net.Start("hg_oil")
			net.WriteBool(false)
			net.WriteUInt(n, 8)
			for i = from, from + n - 1 do
				local p = list[i]
				net.WriteUInt(p[4], 12)
				net.WriteVector(p[1])
				net.WriteNormal(p[5])
				net.WriteUInt(min(floor(p[6]), 31), 5)
				net.WriteUInt(p[2] == false and 0 or p[2] == true and 2 or 1, 2)
				if isnumber(p[2]) then net.WriteFloat(p[2]) end
			end
			if who then net.Send(who) else net.Broadcast() end
		end
	end
	hook.Add("PlayerInitialSpawn", "hg_oil", function(ply)
		timer.Simple(6, function() if IsValid(ply) and hg.gasolinePath[1] then Send(hg.gasolinePath, ply) end end)
	end)

	local nextFast, nextBurn = 0, 0
	hook.Add("Think", "path_think", function()
		local now = CurTime()
		for p, at in pairs(queue) do
			if at <= now then
				queue[p] = nil
				p.due = nil
				if p[2] == false then p[2], p[3] = now, p.lighter Lit(p) end
			end
		end
		if now < nextFast then return end
		nextFast = now + 0.1
		if not hg.gasolinePath[1] then return end
		local burning = false
		for _, p in ipairs(hg.gasolinePath) do
			if isnumber(p[2]) then
				burning = true
				if p.lit ~= p[2] then Lit(p) end
				if p.ends < now then p[2] = true dirty[p] = true end
			end
		end
		if next(dirty) then
			local list = {}
			for p in pairs(dirty) do list[#list + 1] = p end
			dirty = {}
			Send(list)
		end
		-- whoever stands in it
		if not burning or now < nextBurn then return end
		nextBurn = now + 0.3
		local function Burn(ent)
			if not IsValid(ent) or ent:WaterLevel() >= 1 then return end
			local at = ent:GetPos()
			Near(at, 42, function(p)
				if not isnumber(p[2]) or math.abs(p[1].z - at.z) > 40 then return end
				if hg.expItems and hg.expItems[ent:GetModel()] then
					local d = DamageInfo()
					d:SetDamage(55) d:SetDamageType(DMG_BURN)
					d:SetAttacker(IsValid(p[3]) and p[3] or game.GetWorld()) d:SetInflictor(game.GetWorld()) d:SetDamagePosition(at)
					ent.owner = IsValid(p[3]) and p[3] or ent.owner
					ent:TakeDamageInfo(d)
				elseif not ent:IsOnFire() then
					CreateVFire(ent, at, -up, 100, p[3])
				end
				return true
			end)
		end
		for _, ply in player.Iterator() do
			if ply:Alive() and ply:GetMoveType() ~= MOVETYPE_NOCLIP and not IsValid(ply.FakeRagdoll) then Burn(ply) end
		end
		for _, e in ipairs(ents.FindByClass("prop_ragdoll")) do Burn(e) end
		for _, e in ipairs(ents.FindByClass("prop_physics*")) do Burn(e) end
	end)

	local function Clear()
		hg.gasolinePath = {}
		cells, dirty, queue, freeIds, nextId = {}, {}, {}, {}, 1
		net.Start("hg_oil") net.WriteBool(true) net.Broadcast()
	end
	hook.Add("PostCleanupMap", "removetrailsofevidence", function()
		hg.drums, hg.drums2 = {}, {}
		Clear()
		for _, e in ipairs(ents.GetAll()) do O.AddDrum(e) end
	end)

	-- the containers ---------------------------------------------------------------------------
	function O.AddDrum(ent)
		if not IsValid(ent) or not hg.gas_models[ent:GetModel() or ""] or hg.drums[ent:EntIndex()] then return end
		local maxs, mins = ent:OBBMaxs(), ent:OBBMins()
		local hole = HOLE[ent:GetModel()]
		local pos = hole and (maxs + mins + hole)
		hg.drums[ent:EntIndex()] = {
			Entity = ent,
			Volume = hole and random(1, pos[3]) or maxs[3] * 0.8,
			high_point = { [1] = hole and { pos, CurTime() } or nil },
			hatch = pos,
		}
		table.insert(hg.drums2, ent)
	end
	hook.Add("OnEntityCreated", "drum_spawn", function(ent) timer.Simple(0, function() O.AddDrum(ent) end) end)

	hook.Add("EntityRemoved", "drum_removed", function(ent)
		local drum = hg.drums[ent:EntIndex()]
		if drum and drum.Entity == ent then
			if drum.loopsound then drum.loopsound:Stop() end
			hg.drums[ent:EntIndex()] = nil
		end
		table.RemoveByValue(hg.drums2, ent)
	end)

	-- where the stream comes down. A drum that stands still makes a puddle that grows, on a slope it runs down
	local function Pour(drum, ent, from, out)
		local tr = util.TraceLine({ start = from + out * 2, endpos = from + out * (6 + drum.Volume * 0.3) - up * 300, filter = ent, mask = MASK_SOLID })
		if not tr.Hit then return end
		if not tr.HitWorld then
			if IsValid(tr.Entity) then
				tr.Entity.shouldburn = (tr.Entity.shouldburn or 0) + 1
				tr = util.TraceLine({ start = tr.HitPos, endpos = tr.HitPos - up * 300, mask = MASK_SOLID_BRUSHONLY })
			end
			if not tr.HitWorld then return end
		end
		if bit.band(util.PointContents(tr.HitPos), CONTENTS_WATER) ~= 0 then return end
		if not drum.spot or drum.spot:DistToSqr(tr.HitPos) > 24 * 24 then drum.spot, drum.drops = tr.HitPos, 0 end
		drum.drops = drum.drops + 1
		local n = tr.HitNormal
		local wide = min(math.sqrt(drum.drops) * 6, 85)
		local a, r = rand(0, 6.283), wide * math.sqrt(rand(0, 1))
		local side = n:Angle()
		local off = side:Right() * math.cos(a) * r + side:Up() * math.sin(a) * r
		if n.z < 0.985 then
			local down = Vector(n.x, n.y, 0):GetNormalized()
			off = off * 0.4 + down * rand(0, min(drum.drops * 4, 220))
		end
		local mid = tr.HitPos + n * 6
		local tw = util.TraceLine({ start = mid, endpos = mid + off, mask = MASK_SOLID_BRUSHONLY })
		local td = util.TraceLine({ start = tw.HitPos + tw.HitNormal, endpos = tw.HitPos - up * 90, mask = MASK_SOLID_BRUSHONLY })
		if td.Hit and not td.StartSolid then O.Add(td.HitPos, td.HitNormal, rand(8, 12)) end
	end

	local function DrumThink(i, drum)
		local ent = drum.Entity
		if not IsValid(ent) then hg.drums[i] = nil return end
		local vel = ent:GetVelocity()
		local last = drum.lastvel or vel
		if math.abs(last:LengthSqr() - vel:LengthSqr()) > 75 * 75 and drum.Volume > 1 then
			drum.lastvel = vel
			ent:EmitSound("player/footsteps/wade3.wav", 65, random(55, 75) * math.Clamp(2 - drum.Volume * 0.1, 1, 2))
		end
		ent.Volume = drum.Volume
		if not drum.high_point[1] and not next(drum.high_point) then return end

		local pos, ang, center = ent:GetPos(), ent:GetAngles(), ent:OBBCenter()
		local level = LocalToWorld(center, zero, pos, ang).z + drum.Volume - center.z + vel.z / 8
		local leaking = false
		for _, point in pairs(drum.high_point) do
			local at = LocalToWorld(point[1], zero, pos, ang)
			if at.z < level + 1 and drum.Volume > 0.5 then
				leaking = true
				drum.Volume = max(drum.Volume - 0.1, 0)
				local mid = LocalToWorld(Vector(center.x, center.y, point[1].z), zero, pos, ang)
				local out = at - mid
				if out:LengthSqr() < 1 then out = ent:GetUp() else out:Normalize() end
				if (point.pour or 0) < CurTime() then
					point.pour = CurTime() + 0.2
					Pour(drum, ent, at, out)
				end
				net.Start("gas particle", true)
				net.WriteVector(at)
				net.WriteVector(vel + VectorRand(-9, 9) + out * (45 + drum.Volume * 1.6))
				net.WriteEntity(ent)
				net.SendPVS(at)
			end
		end
		if leaking ~= (drum.leaking or false) then
			drum.leaking = leaking
			if leaking then
				drum.loopsound = drum.loopsound or CreateSound(ent, "ambient/water/leak_1.wav")
				drum.loopsound:Play()
			elseif drum.loopsound then drum.loopsound:Stop() end
		end
		if drum.Volume <= 0.5 then
			if drum.loopsound then drum.loopsound:Stop() drum.loopsound = nil end
			ent.Volume = 0
			ent:SetNWBool("EmptyBarrel", true)
			hg.drums[i] = nil
		end
	end
	local nextDrum = 0
	hook.Add("Think", "drum_think", function()
		if nextDrum > CurTime() then return end
		nextDrum = CurTime() + 0.1
		for i, drum in pairs(hg.drums) do DrumThink(i, drum) end
	end)

	hook.Add("ExplosivesTakeDamage", "drum_damage", function(ent, dmgInfo)
		local drum = hg.drums[ent:EntIndex()]
		local bullet = dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_SNIPER)
		if not (bullet or dmgInfo:IsDamageType(DMG_SLASH) and dmgInfo:GetDamage() >= 25) then return end
		local dmgPos = dmgInfo:GetDamagePosition()

		-- into the little hole on top: the spark finds the fumes
		local hole = HOLE[ent:GetModel()]
		if hole and bullet and not ent.babahnut then
			local at = ent:LocalToWorld(ent:OBBMaxs() + ent:OBBMins() + hole)
			local by = dmgInfo:GetAttacker()
			local close = at:Distance(dmgPos)
			if IsValid(by) and by:IsPlayer() then
				-- the way the bullet really came
				local eye = by:GetShootPos()
				local d = (dmgPos - eye):GetNormalized()
				close = min(close, (at - (eye + d * d:Dot(at - eye))):Length() + max(math.abs(ent:WorldToLocal(dmgPos).z - ent:WorldToLocal(at).z) - 2, 0))
			end
			if close < 3.6 then
				ent.babahnut = true
				ent.owner = by
				local tbl = hg.expItems[ent:GetModel()]
				timer.Simple(0, function()
					if IsValid(ent) then hg.PropExplosion(ent, tbl.ExpType, max(ent.Volume or tbl.Force, 25) * 2, ent:GetPhysicsObject():GetMass()) end
				end)
				return
			end
		end
		if not drum or #drum.high_point >= 6 then return end
		local tr = util.QuickTrace(dmgPos, ent:LocalToWorld(ent:OBBCenter()) - dmgPos)
		if tr.Entity == ent then dmgPos = tr.HitPos end
		drum.high_point[#drum.high_point + 1] = { (ent:WorldToLocal(dmgPos)), CurTime() }
	end)

	-- what was left inside goes everywhere, burning
	function O.Splash(pos, amount, owner)
		for i = 1, math.Clamp(floor(amount / 2), 4, 26) do
			local a, r = rand(0, 6.283), 30 + 200 * math.sqrt(rand(0, 1))
			local tw = util.TraceLine({ start = pos + up * 12, endpos = pos + up * 12 + Vector(math.cos(a) * r, math.sin(a) * r, 0), mask = MASK_SOLID_BRUSHONLY })
			local td = util.TraceLine({ start = tw.HitPos + tw.HitNormal * 2, endpos = tw.HitPos - up * 200, mask = MASK_SOLID_BRUSHONLY })
			if td.Hit then
				local p = O.Add(td.HitPos, td.HitNormal, rand(10, 16))
				if p and p[2] == false then Later(p, CurTime() + r / 700, owner) end
			end
		end
	end

	hook.Add("Player Think", "uratushimpodvodoy", function(ply)
		local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
		if ent:WaterLevel() >= 2 then
			ent:Extinguish()
			ent:RemoveAllDecals()
		end
	end)
	return
end

-- client -----------------------------------------------------------------------------------------
local cvFlames = CreateClientConVar("hg_oil_quality", "2", true, false, "How many oil flames are shown at once", 0, 3)
local BUDGET = { [0] = 10, 24, 46, 80 }

local puddle = {}
for i = 1, 3 do puddle[i] = Material("fractured/oil/puddle" .. i .. ".png", "smooth mips nocull") end
local scorch = Material("fractured/oil/scorch.png", "smooth mips nocull")

local points, count = {}, 0
local chunks, stale = {}, {}
local CHUNK = 512
O.points = points

local function Corners(p)
	local ang = p.n:Angle()
	local r, u = ang:Right(), ang:Up()
	local a = p.id * 2.399
	local c, s = math.cos(a), math.sin(a)
	return r * c + u * s, u * c - r * s
end

-- how lit it is there, and how big it may be before it hangs over an edge
local function Settle(p)
	if p.lightAt and p.lightAt > CurTime() then return end
	p.lightAt = CurTime() + 20
	local l = render.GetLightColor(p.pos + p.n * 3)
	p.lit = math.Clamp((l.x + l.y + l.z) / 3 * 1.5, 0.07, 1)
	local r, u = Corners(p)
	p.fit = 1
	for _, d in ipairs({ r, -r, u, -u }) do
		local from = p.pos + p.n * 3 + d * p.size
		if not util.TraceLine({ start = from, endpos = from - p.n * 6, mask = MASK_SOLID_BRUSHONLY }).Hit then p.fit = 0.5 break end
	end
end

local function Quad(p, size, k)
	local r, u = Corners(p)
	r, u = r * size, u * size
	-- never two at the same height
	local at = p.pos + p.n * (0.12 + (p.id % 23) * 0.012)
	local g = 255 * (p.state == 2 and 0.6 or p.lit)
	local a = 255 * (k or 1)
	local function V(pos, x, y)
		mesh.Position(pos) mesh.TexCoord(0, x, y) mesh.Color(g, g, g, a) mesh.AdvanceVertex()
	end
	V(at - r + u, 0, 0) V(at + r + u, 1, 0) V(at + r - u, 1, 1)
	V(at - r + u, 0, 0) V(at + r - u, 1, 1) V(at - r - u, 0, 1)
end

local function Mat(p) return p.state == 2 and 4 or p.id % 3 + 1 end
local function MatOf(k) return k == 4 and scorch or puddle[k] end

local function ChunkOf(p)
	return floor(p.pos.x / CHUNK) .. "," .. floor(p.pos.y / CHUNK) .. "," .. floor(p.pos.z / CHUNK)
end

local function Rebuild(key)
	local c = chunks[key]
	if not c then return end
	for _, m in pairs(c.mesh or {}) do m:Destroy() end
	c.mesh = {}
	local sets = {}
	local lo, hi
	for p in pairs(c.points) do
		if p.settled then
			Settle(p)
			local k = Mat(p)
			sets[k] = sets[k] or {}
			table.insert(sets[k], p)
			lo = lo and Vector(min(lo.x, p.pos.x), min(lo.y, p.pos.y), min(lo.z, p.pos.z)) or Vector(p.pos)
			hi = hi and Vector(max(hi.x, p.pos.x), max(hi.y, p.pos.y), max(hi.z, p.pos.z)) or Vector(p.pos)
		end
	end
	c.lo, c.hi = lo, hi
	for k, set in pairs(sets) do
		table.sort(set, function(a, b) return a.id < b.id end)
		local m = Mesh()
		mesh.Begin(m, MATERIAL_TRIANGLES, #set * 2)
		local ok, err = pcall(function() for _, p in ipairs(set) do Quad(p, p.size * p.fit * 1.9) end end)
		mesh.End()
		if not ok then ErrorNoHalt(err .. "\n") end
		c.mesh[k] = m
	end
end

local fresh = {}
local function Wipe()
	for _, c in pairs(chunks) do for _, m in pairs(c.mesh or {}) do m:Destroy() end end
	for _, p in pairs(points) do if p.fire and p.fire:IsValid() then p.fire:StopEmissionAndDestroyImmediately() end end
	table.Empty(points)
	chunks, stale, fresh, count = {}, {}, {}, 0
	hg.gasolinePath = {}
end

net.Receive("hg_oil", function()
	if net.ReadBool() then Wipe() return end
	for _ = 1, net.ReadUInt(8) do
		local id, pos, n, size, state = net.ReadUInt(12), net.ReadVector(), net.ReadNormal(), net.ReadUInt(5), net.ReadUInt(2)
		local since = state == 1 and net.ReadFloat() or nil
		local p = points[id]
		if p and p.pos:DistToSqr(pos) > 1 then
			-- the number was given to another drop
			local c = chunks[p.chunk]
			if c then c.points[p] = nil stale[p.chunk] = true end
			if p.fire and p.fire:IsValid() then p.fire:StopEmission() end
			points[id], p = nil, nil
		end
		if not p then
			p = { id = id, pos = pos, n = n, size = size, shown = size * 0.25, born = CurTime() }
			p.chunk = ChunkOf(p)
			chunks[p.chunk] = chunks[p.chunk] or { points = {} }
			chunks[p.chunk].points[p] = true
			points[id] = p
			fresh[p] = true
		end
		if p.size ~= size then p.size = size fresh[p] = true p.lightAt = nil end
		if p.state ~= state then
			local was = p.state
			p.state, p.since = state, since
			if was == 1 and state == 2 then stale[p.chunk] = true end
		end
	end
	-- for whoever reads the old list
	local list = {}
	for _, p in pairs(points) do list[#list + 1] = { p.pos, p.state == 0 and false or p.state == 2 and true or p.since or CurTime() } end
	hg.gasolinePath = list
end)
hook.Add("PostCleanupMap", "removetrailsofevidence", Wipe)

local nextBuild = 0
hook.Add("PostDrawOpaqueRenderables", "hg_oil", function(depth, sky)
	if sky or depth or not next(points) then return end
	local ft = FrameTime()
	if nextBuild < CurTime() then
		nextBuild = CurTime() + 0.25
		local key = next(stale)
		if key then stale[key] = nil Rebuild(key) end
	end
	local eye = EyePos()
	for _, c in pairs(chunks) do
		if c.lo and eye:DistToSqr((c.lo + c.hi) / 2) < 4200 * 4200 then
			for k, m in pairs(c.mesh) do
				render.SetMaterial(MatOf(k))
				m:Draw()
			end
		end
	end
	-- the ones still running out
	local sets = {}
	for p in pairs(fresh) do
		if points[p.id] ~= p then fresh[p] = nil continue end
		Settle(p)
		p.shown = p.shown + (p.size - p.shown) * min(ft * 2.2, 1)
		if not p.settled or p.shown > p.size * 0.97 then
			if p.shown > p.size * 0.97 then p.shown = p.size fresh[p] = nil p.settled = true stale[p.chunk] = true end
		end
		if not p.settled or fresh[p] == nil then
			local k = Mat(p)
			sets[k] = sets[k] or {}
			table.insert(sets[k], p)
		end
	end
	for k, set in pairs(sets) do
		render.SetMaterial(MatOf(k))
		mesh.Begin(MATERIAL_TRIANGLES, #set * 2)
		for _, p in ipairs(set) do Quad(p, p.shown * p.fit * 1.9, min((CurTime() - p.born) * 4, 1)) end
		mesh.End()
	end
end)

-- the flames: the nearest ones, never two in the same spot
local nextFire = 0
local loop, loopAt
hook.Add("Think", "hg_oil_flames", function()
	if nextFire > CurTime() then return end
	nextFire = CurTime() + 0.08
	if not next(points) then if loop then loop:Stop() loop = nil end return end
	local eye = EyePos()
	local list = {}
	for _, p in pairs(points) do
		if p.state == 1 then
			p.d = p.pos:DistToSqr(eye)
			if p.d < 3000 * 3000 then list[#list + 1] = p end
		elseif p.fire then
			if p.fire:IsValid() then p.fire:StopEmission() end
			p.fire = nil
		end
	end
	-- (a flame that is there already keeps its spot)
	table.sort(list, function(a, b) return a.d * (a.fire and 0.6 or 1) < b.d * (b.fire and 0.6 or 1) end)
	local budget = BUDGET[math.Clamp(cvFlames:GetInt(), 0, 3)] or 46
	-- a big fire: fewer, larger ones, all over it
	local wide = math.floor(22 * math.sqrt(#list / budget) / 12) * 12
	local taken = {}
	local lights = 0
	for i = 1, #list do
		local p = list[i]
		-- further away they stand further apart
		local gap = p.d < 700 * 700 and 23 or p.d < 1500 * 1500 and 44 or 80
		if wide > gap then gap = wide end
		local key = floor(p.pos.x / gap) .. "," .. floor(p.pos.y / gap) .. "," .. floor(p.pos.z / 64)
		if not taken[key] and budget > 0 then
			taken[key] = p
			budget = budget - 1
			if not p.fire or not p.fire:IsValid() then
				local age = CurTime() - (p.since or CurTime())
				p.fire = CreateParticleSystemNoEntity(gap > 50 and "vFire_Flames_Big" or (p.id % 3 == 0) and "vFire_Flames_Medium" or (p.id % 3 == 1) and "vFire_Base_Medium" or "vFire_Flames_Small", p.pos + p.n * 1, Angle(0, p.id * 47 % 360, 0))
			end
			if lights < 3 and p.d < 1200 * 1200 and i % 3 == 1 then
				lights = lights + 1
				local dl = DynamicLight(7400 + lights)
				if dl then
					dl.pos = p.pos + p.n * 24
					dl.r, dl.g, dl.b = 255, 130, 40
					dl.brightness = 2.2 + math.sin(CurTime() * 13 + lights) * 0.4
					dl.decay, dl.size, dl.dietime = 900, 260, CurTime() + 0.25
				end
			end
		elseif p.fire then
			if p.fire:IsValid() then p.fire:StopEmission() end
			p.fire = nil
		end
	end
	-- one sound, where the nearest flame is
	local first = list[1]
	if first and first.d < 1100 * 1100 then
		if not loop then loop = CreateSound(LocalPlayer(), "ambient/fire/fire_med_loop1.wav") loop:PlayEx(0, 100) end
		loop:ChangeVolume(math.Clamp(1 - math.sqrt(first.d) / 1100, 0, 1) ^ 2 * min(0.35 + #list / 40, 1), 0.2)
	elseif loop then loop:Stop() loop = nil end
end)
