-- Gas out of the cylinders people fight with (weapon_hg_propanecanister, weapon_hg_propanetank).
-- Hit something too often with one and the valve goes: it hisses, drags whoever holds it across
-- the room, and flies off by itself once nobody does. Now and then the valve jams instead, and a
-- few seconds later it bursts like any other tank (explosives/sv_propane.lua). A flame near the
-- jet has the same end.
--
-- server:
--   hg.PropGas.Start(ent, secs, fuse, owner)   ent: the weapon or the prop. fuse: it bursts at the end
--   hg.PropGas.Stop(ent)
--   hg.PropGas.Left(ent)                       seconds, fuse, owner; nil when it is quiet
hg = hg or {}
hg.PropGas = hg.PropGas or {}
local G = hg.PropGas
local STEP = 0.05
local rand = math.Rand

if SERVER then
	util.AddNetworkString("hg_prop_gas")
	local TOP = 700     -- no faster than this
	local PUSH = 105    -- and this much faster every step
	local live = {}

	local function Tell(ent, ends, fuse)
		net.Start("hg_prop_gas")
		net.WriteUInt(ent:EntIndex(), 13)
		net.WriteFloat(ends)
		net.WriteBool(fuse and true or false)
		net.Broadcast()
	end

	local function Holder(ent)
		if not ent:IsWeapon() then return end
		local ply = ent:GetOwner()
		return IsValid(ply) and ply:IsPlayer() and ply or nil
	end

	local function Done(ent, s)
		live[ent] = nil
		if not IsValid(ent) then return end
		Tell(ent, 0, false)
		if not s.fuse then
			if ent:IsWeapon() then ent.Empty = true else ent.hgGasEmpty, ent.babahnut = true, true end
			return
		end
		local prop, owner = ent, s.owner
		if ent:IsWeapon() then
			local ply = Holder(ent)
			local at = ply and hg.GetCurrentCharacter(ply):WorldSpaceCenter() or ent:GetPos()
			prop = hg.WeaponToProp(ent, at, ent:GetAngles(), ply)
			ent:Remove()
		end
		if IsValid(prop) and hg.Propane then hg.Propane.Burst(prop, owner) end
	end

	local function Pull(ply, s)
		local rag = ply.FakeRagdoll
		if not IsValid(rag) then
			-- nobody keeps on their feet with that in the hands
			if (s.nextFall or 0) < CurTime() and not ply:InVehicle() then
				s.nextFall = CurTime() + 0.4
				hg.Fake(ply)
			end
			return
		end
		local aim = ply:GetAimVector()
		aim.z = 0
		aim:Normalize()
		local push = (aim * -0.65 + vector_up * 0.36 + VectorRand() * 0.12) * PUSH
		if rag:GetVelocity():LengthSqr() > TOP * TOP then return end
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local phys = rag:GetPhysicsObjectNum(i)
			if IsValid(phys) then
				phys:Wake()
				phys:AddVelocity(push)
			end
		end
	end

	local function Fly(ent)
		local phys = ent:GetPhysicsObject()
		if not IsValid(phys) or not phys:IsMotionEnabled() then return end
		phys:Wake()
		if phys:GetVelocity():LengthSqr() > TOP * TOP * 1.4 then return end
		local up = ent:GetUp()
		phys:ApplyForceOffset((up * -1 + VectorRand() * 0.22) * phys:GetMass() * 80, ent:LocalToWorld(Vector(0, 0, ent:OBBMaxs().z)))
	end

	local function Think()
		local now = CurTime()
		for ent, s in pairs(live) do
			if not IsValid(ent) then live[ent] = nil continue end
			if now >= s.ends then Done(ent, s) continue end
			if not s.fuse then
				local ply = Holder(ent)
				if ply then
					if ply:Alive() and ply:GetActiveWeapon() == ent then
						if ply.organism and ply.organism.otrub then hg.drop(ply) else Pull(ply, s) end
					end
				elseif not ent:IsWeapon() then
					Fly(ent)
				end
			end
			-- a flame: that is the end of it
			if (s.nextLook or 0) < now then
				s.nextLook = now + 0.4
				local at = ent:IsWeapon() and Holder(ent) and Holder(ent):EyePos() or ent:GetPos()
				for _, e in ipairs(ents.FindInSphere(at, 60)) do
					if e:GetClass() == "vfire" and not s.fuse then
						s.fuse, s.ends = true, now + rand(0.3, 0.9)
						Tell(ent, s.ends, true)
						break
					end
				end
			end
		end
		if next(live) == nil then timer.Remove("hg_prop_gas") end
	end

	function G.Start(ent, secs, fuse, owner)
		if not IsValid(ent) or secs <= 0 then return end
		live[ent] = { ends = CurTime() + secs, fuse = fuse, owner = owner }
		if not timer.Exists("hg_prop_gas") then timer.Create("hg_prop_gas", STEP, 0, Think) end
		-- (a new thing is not there for the others yet)
		timer.Simple(0.1, function() if IsValid(ent) and live[ent] then Tell(ent, live[ent].ends, live[ent].fuse) end end)
	end

	function G.Stop(ent)
		if live[ent] then live[ent] = nil Tell(ent, 0, false) end
	end

	function G.Left(ent)
		local s = live[ent]
		if s then return math.max(s.ends - CurTime(), 0.05), s.fuse, s.owner end
	end

	-- they do not get up while it drags them along
	hook.Add("Should Fake Up", "hg_prop_gas", function(ply)
		if next(live) == nil then return end
		local wep = ply:GetActiveWeapon()
		local s = IsValid(wep) and live[wep]
		if s and not s.fuse then return false end
	end)

	hook.Add("PostCleanupMap", "hg_prop_gas", function() live = {} end)
	return
end

---------------------------------------------------------------------------
-- what is seen and heard of it
---------------------------------------------------------------------------
local live = {}
local STEAM = {}
for i = 1, 4 do STEAM[i] = "particle/smokesprites_000" .. i end

-- one puff of gas along dir (the tank uses it as well)
function G.Puff(em, at, dir, speed, size, life, alpha)
	local p = em:Add(STEAM[math.random(4)], at)
	if not p then return end
	p:SetVelocity(dir * speed + VectorRand() * speed * 0.09)
	p:SetAirResistance(140)
	p:SetDieTime(life)
	p:SetStartAlpha(alpha) p:SetEndAlpha(0)
	p:SetStartSize(1.5) p:SetEndSize(size)
	p:SetRoll(rand(0, 6)) p:SetRollDelta(rand(-2, 2))
	p:SetColor(232, 238, 244)
	p:SetLighting(true)
	p:SetCollide(true)
end

local function Top(ent)
	local held = ent:IsWeapon() and ent.worldModel2
	local body = IsValid(held) and held or ent
	if ent:IsWeapon() and not IsValid(held) then return end
	local scale = body:GetModelScale() or 1
	return body:LocalToWorld(Vector(0, 0, body:OBBMaxs().z * scale)), body:GetUp()
end

local function Quiet(s)
	if s.sound then s.sound:Stop() s.sound = nil end
end

local function Draw()
	local now = CurTime()
	for index, s in pairs(live) do
		local ent = Entity(index)
		if now > s.ends then Quiet(s) live[index] = nil continue end
		if not IsValid(ent) or ent:IsDormant() then Quiet(s) continue end
		local at, dir = Top(ent)
		if not at then continue end
		local left = s.ends - now
		if not s.sound then
			s.sound = CreateSound(ent, "ambient/gas/steam_loop1.wav")
			s.sound:SetSoundLevel(80)
			s.sound:PlayEx(s.fuse and 0.35 or 0.9, 90)
		end
		if (s.nextPuff or 0) > now then continue end
		s.nextPuff = now + 0.02
		if s.fuse then
			-- it cannot get out: higher and higher
			local f = 1 - math.Clamp(left / s.len, 0, 1)
			s.sound:ChangePitch(80 + 90 * f, 0.05)
			s.sound:ChangeVolume(0.35 + 0.65 * f, 0.05)
			if math.random() > 0.35 + 0.5 * f then continue end
		else
			s.sound:ChangeVolume(math.min(0.9, left * 0.6), 0.1)
		end
		local em = ParticleEmitter(at)
		if em then
			for i = 1, s.fuse and 1 or 2 do G.Puff(em, at, dir, s.fuse and rand(60, 140) or rand(380, 620), s.fuse and 9 or rand(22, 38), rand(0.35, 0.8), s.fuse and 90 or 130) end
			em:Finish()
		end
	end
	if next(live) == nil then hook.Remove("Think", "hg_prop_gas") end
end

net.Receive("hg_prop_gas", function()
	local index, ends, fuse = net.ReadUInt(13), net.ReadFloat(), net.ReadBool()
	if live[index] then Quiet(live[index]) end
	live[index] = nil
	if ends <= CurTime() then return end
	live[index] = { ends = ends, fuse = fuse, len = math.max(ends - CurTime(), 0.1) }
	hook.Add("Think", "hg_prop_gas", Draw)
end)