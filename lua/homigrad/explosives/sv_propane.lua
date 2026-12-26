-- Gas tanks. A hole in one lets a jet of burning gas out. The jet pushes the tank around and keeps
-- growing until the tank bursts, and then its walls fly off as shrapnel (entities/ent_hg_shard.lua).
-- More holes: more jets, and it is over sooner.
--
-- hg.Propane.Leak(ent, pos, normal, owner)   opens a hole
-- hg.Propane.Shards(ent, n, owner)           the pieces, called by hg.PropExplosion

util.AddNetworkString("hg_propane")
hg.Propane = hg.Propane or {}
local P = hg.Propane

-- pieces, seconds from the first hole to the end, how hard the jet pushes, colour of the walls
local TANK = {
	["models/props_junk/propane_tank001a.mdl"] = { 10, 5.2, 1, Color(255, 255, 255) },
	["models/props_junk/propanecanister001a.mdl"] = { 11, 5.6, 1, Color(235, 225, 205) },
	["models/props_c17/canister01a.mdl"] = { 13, 6.4, 0.8, Color(170, 180, 175) },
	["models/props_c17/canister02a.mdl"] = { 13, 6.4, 0.8, Color(200, 150, 120) },
	["models/props_c17/canister_propane01a.mdl"] = { 16, 7.5, 0.55, Color(225, 225, 220) },
}
local MAX_JETS = 4
local rand, random = math.Rand, math.random
local live = {}

local function Kind(ent) return IsValid(ent) and TANK[string.lower(ent:GetModel() or "")] end
P.Kind = Kind

function P.Leak(ent, pos, normal, owner)
	local t = Kind(ent)
	if not t or ent.HasExploded or ent.hgGasEmpty then return end -- (nothing left in it: sh_prop_gas.lua)
	local now = CurTime()
	local s = live[ent]
	if not s then
		s = { from = now, ends = now + t[2] * rand(0.85, 1.15), jets = {}, kind = t }
		live[ent] = s
		s.sound = CreateSound(ent, "thrusters/jet01.wav")
		s.sound:SetSoundLevel(82)
		s.sound:PlayEx(0.6, 70)
		ent:EmitSound("ambient/fire/ignite.wav", 82, random(95, 115))
		local phys = ent:GetPhysicsObject()
		if IsValid(phys) then phys:Wake() end
	else
		s.ends = math.max(s.ends - 1.1, now + 0.7)
	end
	if IsValid(owner) then ent.owner = owner end
	if #s.jets < MAX_JETS then
		s.jets[#s.jets + 1] = { ent:WorldToLocal(pos), (ent:WorldToLocal(ent:GetPos() + normal)) }
	end
	net.Start("hg_propane")
	net.WriteEntity(ent)
	net.WriteFloat(s.from)
	net.WriteFloat(s.ends)
	net.WriteUInt(#s.jets, 3)
	for _, j in ipairs(s.jets) do net.WriteVector(j[1]) net.WriteNormal(j[2]) end
	net.Broadcast()
end

hook.Add("ExplosivesTakeDamage", "hg_propane", function(ent, dmg)
	if not Kind(ent) or ent.HasExploded then return end
	if not (dmg:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_SNIPER) or dmg:IsDamageType(DMG_SLASH) and dmg:GetDamage() >= 25) then return end
	local pos, mid = dmg:GetDamagePosition(), ent:LocalToWorld(ent:OBBCenter())
	-- out of the side it was hit on, square to the long way of the tank
	local up = ent:GetUp()
	local n = pos - mid
	n = n - up * n:Dot(up) * 0.75
	if n:LengthSqr() < 1 then n = VectorRand() end
	n:Normalize()
	local tr = util.TraceLine({ start = pos + n * 12, endpos = mid, filter = function(e) return e == ent end })
	if tr.Entity == ent then pos = tr.HitPos end
	P.Leak(ent, pos, n, dmg:GetAttacker())
end)

-- there is a hole in it and it burns
function P.Leaking(ent) return live[ent] ~= nil end

local function Burst(ent, s)
	if s and s.sound then s.sound:Stop() end
	live[ent] = nil
	if not IsValid(ent) or ent.HasExploded then return end
	local tbl = hg.expItems[ent:GetModel()] or hg.expItems[string.lower(ent:GetModel())]
	local phys = ent:GetPhysicsObject()
	ent.babahnut = true
	hg.PropExplosion(ent, tbl and tbl.ExpType or "Sharpnel", (tbl and tbl.Force or 40) * 2, IsValid(phys) and phys:GetMass() or 40)
end

-- at once
function P.Burst(ent, owner)
	if IsValid(owner) then ent.owner = owner end
	Burst(ent, live[ent])
end

local nextThink = 0
hook.Add("Think", "hg_propane", function()
	local now = CurTime()
	if now < nextThink then return end
	nextThink = now + 0.05
	for ent, s in pairs(live) do
		if not IsValid(ent) or ent.HasExploded then
			if s.sound then s.sound:Stop() end
			live[ent] = nil
			continue
		end
		if now >= s.ends then Burst(ent, s) continue end
		local f = math.Clamp((now - s.from) / (s.ends - s.from), 0, 1)
		s.sound:ChangePitch(70 + 110 * f * f, 0.05)
		s.sound:ChangeVolume(0.6 + 0.4 * f, 0.05)
		local phys = ent:GetPhysicsObject()
		local reach = Lerp(f ^ 1.3, 34, 190)
		local burn = (s.nextBurn or 0) < now
		if burn then s.nextBurn = now + 0.2 end
		for _, j in ipairs(s.jets) do
			local at = ent:LocalToWorld(j[1])
			local dir = (ent:LocalToWorld(j[2]) - ent:GetPos()):GetNormalized()
			if IsValid(phys) and phys:IsMotionEnabled() then
				phys:Wake()
				local push = phys:GetMass() * (9 + 26 * f) * s.kind[3] / #s.jets
				phys:ApplyForceOffset(-dir * push + VectorRand() * push * 0.35 * f, at)
			end
			if burn then
				local tr = util.TraceLine({ start = at + dir, endpos = at + dir * reach, filter = ent, mask = MASK_SHOT })
				local len = tr.Fraction * reach
				if hg.oil then hg.oil.Ignite(tr.HitPos, 26, ent.owner) end
				for _, e in ipairs(ents.FindInSphere(at + dir * len * 0.55, len * 0.6)) do
					if e == ent or not (e:IsPlayer() and e:Alive() and not IsValid(e.FakeRagdoll) or e:IsRagdoll() or e:IsNPC() and e:GetClass() ~= "npc_bullseye" or hg.expItems[e:GetModel() or ""]) then continue end
					-- how far it stands off the middle of the flame
					local mid = e:NearestPoint(at + dir * math.Clamp(dir:Dot(e:WorldSpaceCenter() - at), 0, len))
					local along = dir:Dot(mid - at)
					if along < -4 or along > len + 14 or (mid - (at + dir * along)):Length() > 7 + along * 0.22 then continue end
					if hg.expItems[e:GetModel() or ""] then
						local d = DamageInfo()
						d:SetDamage(40) d:SetDamageType(DMG_BURN) d:SetDamagePosition(mid)
						d:SetAttacker(IsValid(ent.owner) and ent.owner or ent) d:SetInflictor(ent)
						e.owner = ent.owner
						e:TakeDamageInfo(d)
					elseif not e:IsOnFire() then
						CreateVFire(e, mid, -dir, 60 + 60 * f, IsValid(ent.owner) and ent.owner or nil)
					end
				end
				-- what it blows against catches fire
				if tr.Hit and tr.HitWorld and f > 0.45 and random(5) == 1 then CreateVFire(game.GetWorld(), tr.HitPos, tr.HitNormal, 8 + 14 * f, ent) end
			end
		end
	end
end)
hook.Add("PostCleanupMap", "hg_propane", function() for _, s in pairs(live) do if s.sound then s.sound:Stop() end end live = {} end)

local flying = {}
function P.Shards(ent, n, owner)
	local t = Kind(ent)
	if not t then return end
	local mid, vel = ent:LocalToWorld(ent:OBBCenter()), ent:GetVelocity()
	local blast = {}
	for i = #flying, 1, -1 do if not IsValid(flying[i]) then table.remove(flying, i) end end
	for i = 1, n or t[1] do
		local e = ents.Create("ent_hg_shard")
		if not IsValid(e) then return end
		local a = (i + rand(-0.4, 0.4)) / (n or t[1]) * 360
		-- most fly low, over the ground
		local dir = Angle(-(random(3) == 1 and rand(25, 70) or rand(-2, 22)), a, 0):Forward()
		e:SetPos(mid + dir * 7)
		e:SetAngles(AngleRand())
		e.kind = random(4)
		e.owner = IsValid(owner) and owner or ent.owner
		e.blast = blast
		e:Spawn()
		e:SetColor(t[4])
		local phys = e:GetPhysicsObject()
		if IsValid(phys) then
			phys:SetVelocity(vel + dir * rand(1050, 1900))
			phys:AddAngleVelocity(VectorRand() * 1500)
		end
		flying[#flying + 1] = e
	end
	while #flying > 60 do SafeRemoveEntity(table.remove(flying, 1)) end
end