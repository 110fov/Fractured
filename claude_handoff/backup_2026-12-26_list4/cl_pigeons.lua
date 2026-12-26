-- The birds of sv_pigeons.lua. They exist only here: a dozen models that are put where the
-- body is each frame, no entities, no physics, and none at all for somebody far away.

local BIRD = "models/pigeon.mdl"
local PER = { 3, 3, 3, 3, 2 } -- on each arm, on each leg, the rest on the head and back
local BONES = { "L_Hand", "R_Hand", "L_Foot", "R_Foot", "Spine4" }
local GRAB = 2.4
local groups = {}

local function E(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end

local function Clear(s)
	for _, b in ipairs(s.birds) do if IsValid(b.mdl) then b.mdl:Remove() end end
	s.birds = {}
end

local function Hatch(s)
	local n = 0
	for part, many in ipairs(PER) do
		for i = 1, many do
			n = n + 1
			local mdl = ClientsideModel(BIRD, RENDERGROUP_OPAQUE)
			if not IsValid(mdl) then return end
			local seq = mdl:LookupSequence("Fly01")
			if seq and seq >= 0 then mdl:ResetSequence(seq) end
			mdl:SetModelScale(math.Rand(0.95, 1.25))
			local dir = Angle(-math.Rand(28, 80), math.Rand(0, 360), 0):Forward()
			-- from as far up as can be seen (indoors: out of the ceiling and the walls)
			local tr = util.TraceLine({ start = s.hold, endpos = s.hold + dir * 1500, mask = MASK_SOLID_BRUSHONLY })
			local from = s.hold + dir * (1500 * tr.Fraction - 12)
			mdl:SetPos(from)
			s.birds[n] = { mdl = mdl, part = part, from = from, pos = from, at = from, seed = math.Rand(0, 99), late = math.Rand(0, 0.5),
				rate = math.Rand(2.6, 3.6), side = VectorRand():GetNormalized(), turn = math.random() < 0.5 and -1 or 1, lunge = 0 }
		end
	end
end

net.Receive("hg_pigeons", function()
	local what, id = net.ReadUInt(3), net.ReadUInt(8)
	local s = groups[id]
	if what == 0 then
		local ply, at, hold = net.ReadEntity(), net.ReadFloat(), net.ReadVector()
		if s and s.at == at then s.hold = hold return end
		if s then Clear(s) end
		groups[id] = nil
		if not IsValid(ply) or EyePos():DistToSqr(hold) > 4500 * 4500 then return end
		s = { ply = ply, at = at, hold = hold, birds = {}, gone = {}, nextFlap = 0, nextCoo = 0 }
		groups[id] = s
		Hatch(s)
		return
	end
	local n = net.ReadUInt(3)
	if not s then return end
	if what == 1 then
		-- one of them drives its beak in
		local b = s.birds[math.random(math.max(#s.birds, 1))]
		if b then b.lunge = 1 end
	elseif what == 2 then
		s.tug, s.tugAt = n, CurTime()
	elseif what == 3 then
		s.gone[n], s.tug = true, nil
		-- those birds go for what is left
		local left = {}
		for p = 1, 5 do if not s.gone[p] then left[#left + 1] = p end end
		for _, b in ipairs(s.birds) do if b.part == n then b.part = left[math.random(#left)] or 5 b.lunge = 0 end end
	elseif what == 4 then
		s.off = CurTime()
		for _, b in ipairs(s.birds) do
			b.vel = (VectorRand() * 0.7 + Vector(0, 0, 0.9)):GetNormalized() * math.Rand(330, 520)
			b.wait = math.Rand(0, 0.35)
		end
	end
end)

local function BodyOf(ply)
	local r = ply:GetNWEntity("FakeRagdoll")
	if IsValid(r) then return r end
	if not ply:Alive() then
		r = ply:GetNWEntity("RagdollDeath")
		if IsValid(r) then return r end
	end
	return ply
end

local function Feather(em, pos)
	local p = em:Add("effects/fleck_tile" .. math.random(2), pos)
	if not p then return end
	p:SetVelocity(VectorRand() * 45 + Vector(0, 0, 20))
	p:SetAirResistance(120)
	p:SetGravity(Vector(math.Rand(-14, 14), math.Rand(-14, 14), -38))
	p:SetDieTime(math.Rand(1.6, 3))
	p:SetStartAlpha(235)
	p:SetEndAlpha(0)
	p:SetStartSize(math.Rand(0.9, 1.9))
	p:SetEndSize(0.6)
	p:SetRoll(math.Rand(0, 360))
	p:SetRollDelta(math.Rand(-5, 5))
	local c = math.random(105, 200)
	p:SetColor(c, c, c + 8)
	p:SetCollide(true)
end

hook.Add("Think", "hg_pigeons", function()
	if next(groups) == nil then return end
	local now, dt = CurTime(), math.min(FrameTime(), 0.1)
	for id, s in pairs(groups) do
		local t = now - s.at
		if #s.birds == 0 or t > 22 or s.off and now - s.off > 3.6 then
			Clear(s)
			groups[id] = nil
			continue
		end
		local body = IsValid(s.ply) and BodyOf(s.ply)
		if IsValid(body) then s.body = body end
		body = IsValid(s.body) and s.body or nil
		local mid = body and body:WorldSpaceCenter() or s.hold
		local spots = {}
		for i, name in ipairs(BONES) do
			local b = body and body:LookupBone("ValveBiped.Bip01_" .. name)
			local m = b and body:GetBoneMatrix(b)
			spots[i] = m and m:GetTranslation() or mid
		end
		local tug = s.tug and E((now - s.tugAt) / 0.4) or 0

		for i, b in ipairs(s.birds) do
			if not IsValid(b.mdl) then continue end
			local look
			if s.off and now - s.off > b.wait then
				-- away, in all directions, up and out of sight
				local a = now - s.off - b.wait
				b.pos = b.pos + b.vel * dt * E(a / 0.5 + 0.2) + Vector(0, 0, math.sin(now * 9 + b.seed) * 14 * dt)
				look = b.vel
				if a > 2 then b.mdl:SetModelScale(b.mdl:GetModelScale() * math.max(1 - dt * 3, 0)) end
			else
				local spot = spots[b.part]
				local out = spot - mid
				if out:LengthSqr() < 1 then out = Vector(b.side) end
				out:Normalize()
				local w = Vector(math.sin(now * 7.3 + b.seed), math.cos(now * 6.1 + b.seed * 2), math.sin(now * 8.7 + b.seed * 3))
				b.lunge = math.max(b.lunge - dt * 6, 0)
				local reach = 8 - 6 * math.sin(b.lunge * math.pi) + (s.tug == b.part and 7 * tug or 0)
				local want = spot + (out * 0.9 + b.side * 0.75 + Vector(0, 0, 0.55)):GetNormalized() * reach + w * 1.7
				local k = E((t - b.late) / (GRAB - 0.5))
				if k < 1 then
					-- round and round on the way down
					local a = b.seed + (1 - k) * 7 * b.turn
					want = LerpVector(k, b.from, want) + Vector(math.cos(a), math.sin(a), 0) * (150 * math.sin(k * math.pi) * (1 - k * 0.5))
					look = want - b.pos
					b.pos = want
				else
					b.pos = LerpVector(1 - math.exp(-dt * 14), b.pos, want)
					-- pulling, it leans away from it; else it looks at what it is eating
					look = s.tug == b.part and out + Vector(0, 0, 0.4) or spot - b.pos
				end
			end
			if look and look:LengthSqr() > 0.01 then
				local a = look:Angle()
				a.r = math.sin(now * 11 + b.seed) * 14
				b.ang = LerpAngle(1 - math.exp(-dt * 12), b.ang or a, a)
			end
			b.mdl:SetPos(b.pos)
			b.mdl:SetAngles(b.ang or angle_zero)
			b.mdl:SetCycle((now * b.rate * (s.tug == b.part and 1.4 or 1) + b.seed) % 1)
			b.mdl:SetupBones()
		end

		if now >= s.nextFlap then
			s.nextFlap = now + math.Rand(0.09, 0.2)
			local b = s.birds[math.random(#s.birds)]
			sound.Play("npc/crow/flap2.wav", b.pos, 70, math.random(110, 145), 0.45)
			if t > GRAB and not s.off and EyePos():DistToSqr(b.pos) < 1400 * 1400 then
				local em = ParticleEmitter(b.pos)
				if em then
					Feather(em, b.pos)
					if math.random() < 0.4 then Feather(em, b.pos) end
					em:Finish()
				end
			end
		end
		if now >= s.nextCoo then
			s.nextCoo = now + math.Rand(0.35, 0.9)
			sound.Play("ambient/creatures/pigeon_idle" .. math.random(4) .. ".wav", s.birds[math.random(#s.birds)].pos, 75, math.random(70, 125), 0.9)
		end
	end
end)
hook.Add("PostCleanupMap", "hg_pigeons", function() for id, s in pairs(groups) do Clear(s) groups[id] = nil end end)