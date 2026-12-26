-- How a bullet goes through things, by calibre.
--
-- Every bullet has its real weight and speed in the ammo table (sh_ammostuff.lua), so its
-- energy is known. What it can go through follows from its Penetration and that energy,
-- how much is in its way from the material and from how solid the thing really is (a crate
-- is mostly air). What gets through has lost speed: it hits softer, goes less deep, and a
-- light one leaves crooked. The next wall takes its share of what is left.
-- In a body the energy that stays there decides how hard they react (hg.BulletBlow).
--
-- hg_penetration 0-3     how easily bullets go through things (1 = normal, 0 = never)
-- hg_penetration_debug   prints what every bullet went through

hg.Penetration = hg.Penetration or {}
local P = hg.Penetration

local cvMul = CreateConVar("hg_penetration", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "How easily bullets go through walls and props (0 = never)", 0, 3)
local cvDebug = CreateConVar("hg_penetration_debug", "0", 0, "Prints what bullets went through", 0, 1)

local IsValid, clamp, min, max, sqrt, rand = IsValid, math.Clamp, math.min, math.max, math.sqrt, math.Rand

-- how hard an inch of it is to go through
local HARD = {
	[MAT_METAL] = 1, [MAT_COMPUTER] = 0.6, [MAT_VENT] = 0.6, [MAT_GRATE] = 0.4,
	[MAT_FLESH] = 0.5, [MAT_ALIENFLESH] = 0.4, [MAT_SAND] = 0.9, [MAT_DIRT] = 0.9,
	[74] = 0.4, [85] = 0.9, [MAT_WOOD] = 0.5, [MAT_FOLIAGE] = 0.12, [MAT_CONCRETE] = 0.9,
	[MAT_TILE] = 0.8, [MAT_SLOSH] = 0.08, [MAT_PLASTIC] = 0.3, [MAT_GLASS] = 0.3,
}
-- kilograms in a cubic metre of it
local DENSE = {
	[MAT_METAL] = 7800, [MAT_COMPUTER] = 3000, [MAT_VENT] = 7800, [MAT_GRATE] = 7800, [MAT_WOOD] = 650,
	[MAT_CONCRETE] = 2300, [MAT_TILE] = 2200, [MAT_PLASTIC] = 950, [MAT_GLASS] = 2500,
}
local CUBE = 0.01905 ^ 3 -- cubic metres in a cubic unit

local energy = {}
-- joules of one bullet, or one pellet, as it leaves the barrel
function P.Energy(ammo)
	local e = energy[ammo or ""]
	if e then return e end
	local def = ammo and hg.ammotypeshuy and hg.ammotypeshuy[ammo]
	local set = def and def.BulletSettings
	if not set then return 500 end
	local mass, speed = tonumber(set.Mass), tonumber(set.Speed)
	e = mass and speed and mass * speed * speed / 2000 / max(tonumber(set.NumBullet) or 1, 1) or (tonumber(set.Damage) or 25) * 25
	energy[ammo] = e
	return e
end
hook.Add("InitPostEntity", "hg_penetration", function() energy = {} end)

-- 0 a small round .. 1 a heavy machine gun's: what does not care what is in its way
function P.Heavy(bullet) return clamp(P.Energy(bullet.AmmoType) / 12000, 0, 1) end

-- the inches of a material it can get through at most
function P.Depth(bullet, mat)
	local pen = tonumber(bullet.Penetration) or 5
	local e = P.Energy(bullet.AmmoType) * (bullet.speed or 1) ^ 2
	return min(pen * 1.2 / (HARD[mat] or 0.5) * (0.8 + 0.5 * clamp(e / 3500, 0, 1.4)), 160) * cvMul:GetFloat()
end

-- how much of the thing is really there: 1 = solid through and through
function P.Solid(ent, mat)
	if not IsValid(ent) or ent:IsWorld() then return 1 end
	local dense = DENSE[mat]
	local phys = dense and ent:GetPhysicsObject()
	if not phys or not IsValid(phys) or string.sub(ent:GetModel() or "*", 1, 1) == "*" then return 1 end
	local volume = phys:GetVolume()
	if not volume or volume < 1 then return 1 end
	return clamp(phys:GetMass() / (volume * CUBE) / dense, 0.07, 1)
end

-- Where it comes out on the other side: the trace of the far face and the inches between.
-- Only the thing that was hit counts, whoever stands behind it is still there for the bullet
local only
local back = { mask = MASK_SHOT, filter = function(ent) return ent == only end }
function P.Exit(tr, dir, most)
	local ent, from = tr.Entity, tr.HitPos
	local world = not IsValid(ent)
	only = not world and ent or nil
	back.ignoreworld = not world
	back.endpos = from
	local d, step = 3, 3
	while d <= most + step do
		back.start = from + dir * d
		local out = util.TraceLine(back)
		if not out.StartSolid and out.Hit then return out, max(out.HitPos:Distance(from), 0.5) end
		if d > 24 then step = 6 end
		d = d + step
	end
end

-- Tries it. Returns nil when it stays in there, else where and which way it goes on and
-- what is left of it (0..1 of its energy)
function P.Through(bullet, tr, dir)
	if tr.HitNonWorld and not IsValid(tr.Entity) then
		-- it broke to pieces: hardly anything to stop a bullet
		return { HitPos = tr.HitPos, HitNormal = dir }, dir, 0.85, bullet.tumble or 0
	end
	local most = P.Depth(bullet, tr.MatType)
	if most < 0.5 then return end
	local solid = P.Solid(tr.Entity, tr.MatType)
	local out, thick = P.Exit(tr, dir, min(most / solid, 160))
	if not out then return end
	-- (however light a wall is, there are its two boards to get through)
	local share = max(thick * solid, min(thick, 1.6)) / most
	-- easily through, or only with luck, or not at all
	local chance = clamp((1.1 - share) / 0.55, 0, 1)
	local ok = math.random() < chance
	if cvDebug:GetBool() then
		print(string.format("[penetration] %s: %.1f in of %s (%.0f%% solid), can do %.1f, chance %d%% -> %s", bullet.AmmoType or "?", thick,
			IsValid(tr.Entity) and tr.Entity:GetClass() or "map", solid * 100, most, chance * 100, ok and "through" or "stopped"))
	end
	if not ok then return end
	local left = clamp(1 - share * 0.9, 0.08, 1)
	local light = 1 - P.Heavy(bullet)
	local way = Vector(dir)
	local off = share * light * 0.09
	if off > 0.002 then
		way = way + VectorRand() * rand(0, off)
		way:Normalize()
	end
	return out, way, left, min((bullet.tumble or 0) + share * 0.6 * light, 1)
end

-- What it does to a body: 0.7 (a small round, or one with the go out of it) .. 1 .. 2.2.
-- kept = the part of its speed it leaves the body with again, nil when it stays inside
function P.Blow(bullet, kept)
	local e = P.Energy(bullet.AmmoType) * (bullet.speed or 1) ^ 2
	if kept then e = e * (1 - min(kept, 1) ^ 2 * 0.8) end
	return clamp((e / 900) ^ 0.35, 0.7, 2.2)
end

-- for everything that reacts to being shot: how hard the bullet that just hit them was
function hg.BulletBlow(body)
	local org = IsValid(body) and body.organism
	return org and org.hgBlowAt == CurTime() and org.hgBlow or 1
end

concommand.Add("hg_penetration_list", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local list = {}
	for name, def in pairs(hg.ammotypeshuy or {}) do
		local set = def.BulletSettings
		if set and set.Penetration then list[#list + 1] = { name, P.Energy(name), P.Depth({ AmmoType = name, Penetration = set.Penetration }, MAT_WOOD), P.Depth({ AmmoType = name, Penetration = set.Penetration }, MAT_CONCRETE) } end
	end
	table.sort(list, function(a, b) return a[2] > b[2] end)
	local lines = {}
	for _, v in ipairs(list) do lines[#lines + 1] = string.format("%-32s %6d J   wood %5.1f in   concrete %5.1f in", v[1], v[2], v[3], v[4]) end
	if IsValid(ply) then for _, l in ipairs(lines) do ply:PrintMessage(HUD_PRINTCONSOLE, l .. "\n") end else print(table.concat(lines, "\n")) end
end)