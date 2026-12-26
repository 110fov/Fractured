-- The birds of sv_pigeons.lua. They exist only here: a dozen models that are put where the
-- body is each frame, no entities, no physics, and none at all for somebody far away.
-- They pull off the arms and the legs, then the head, which some of them carry off; the rest
-- goes down after the body, takes it up again and rips it to pieces in the air (hg.EatenBody:
-- what is still there of it).

local BIRD = "models/pigeon.mdl"
local PER = { 3, 3, 3, 3, 2 } -- on each arm, on each leg, the rest on the head and back
local BONES = { "L_Hand", "R_Hand", "L_Foot", "R_Foot", "Spine4" }
local HEAD, CARRIED = 5, 6 -- the last thing they pull at; those who have the head
local GRAB = 2.4
local groups = {}

local function E(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end

local function Clear(s)
	s.over = true
	if IsValid(s.wing) then s.wing:Stop() end
	s.wing = nil
	if s.em then s.em:Finish() s.em = nil end
	if IsValid(s.skull) then s.skull:Remove() end
	for _, b in ipairs(s.birds) do if IsValid(b.mdl) then b.mdl:Remove() end end
	s.birds = {}
end

-- a way for them to stand, walk about and eat
local function Play(b, name)
	if b.plays == name or not IsValid(b.mdl) then return end
	b.plays = name
	local seq = b.mdl:LookupSequence(name)
	if not seq or seq < 0 then seq = b.mdl:LookupSequence("Idle01") end
	if seq and seq >= 0 then b.mdl:ResetSequence(seq) b.long = math.max(b.mdl:SequenceDuration(seq), 0.2) end
end

-- the head itself: the same body once more with everything but the head folded away into the neck
local function Skull(s, body)
	if IsValid(s.skull) or not IsValid(body) then return end
	local id = body:LookupBone("ValveBiped.Bip01_Head1")
	local m = id and body:GetBoneMatrix(id)
	if not m then return end
	local mdl = ClientsideModel(body:GetModel(), RENDERGROUP_OPAQUE)
	if not IsValid(mdl) then return end
	mdl:SetSkin(body:GetSkin() or 0)
	for i = 0, body:GetNumBodyGroups() - 1 do mdl:SetBodygroup(i, body:GetBodygroup(i)) end
	mdl:SetMaterial(body:GetMaterial() or "")
	for i = 0, #body:GetMaterials() - 1 do
		local sub = body:GetSubMaterial(i)
		if sub and sub ~= "" then mdl:SetSubMaterial(i, sub) end
	end
	local col = body.GetPlayerColor and body:GetPlayerColor()
	mdl.GetPlayerColor = function() return col or Vector(1, 1, 1) end
	s.skull, s.skullPos, s.skullAng, s.skullSize = mdl, m:GetTranslation(), m:GetAngles(), 1
	s.skullVel, s.skullAt = Vector(0, 0, 0), CurTime()
	-- the head and what is on it: the eyes, the jaw
	local of = {}
	for i = 0, mdl:GetBoneCount() - 1 do
		local p, n = i, 0
		while p and p >= 0 and p ~= id and n < 40 do p, n = mdl:GetBoneParent(p), n + 1 end
		of[i] = p == id
	end
	local tiny = Vector(0.01, 0.01, 0.01)
	mdl:AddCallback("BuildBonePositions", function(e, n)
		local hm = e:GetBoneMatrix(id)
		if not hm or not s.skullPos then return end
		local size = Vector(s.skullSize, s.skullSize, s.skullSize)
		local neck = s.skullPos - s.skullAng:Forward() * (1.5 * s.skullSize)
		local from, fromAng = hm:GetTranslation(), hm:GetAngles()
		for i = 0, n - 1 do
			local bm = e:GetBoneMatrix(i)
			if bm then
				if of[i] then
					local lp, la = WorldToLocal(bm:GetTranslation(), bm:GetAngles(), from, fromAng)
					local wp, wa = LocalToWorld(lp * s.skullSize, la, s.skullPos, s.skullAng)
					bm:SetTranslation(wp)
					bm:SetAngles(wa)
					bm:SetScale(size)
				else
					bm:SetTranslation(neck)
					bm:SetScale(tiny)
				end
				e:SetBoneMatrix(i, bm)
			end
		end
	end)
end

-- carried up and away between them, let slip, and it rolls to where they can get at it
local function SkullThink(s, now, dt)
	local mdl = s.skull
	if not IsValid(mdl) then return end
	local t = now - s.skullAt
	if s.off then
		-- it leaves with those who have it
		s.skullPos = s.skullPos + s.skullFly * dt * E((now - s.off) / 0.6 + 0.15)
		s.skullAng = s.skullAng + Angle(90, 60, 40) * dt
		if now - s.off > 2 then s.skullSize = math.max(s.skullSize * (1 - dt * 3), 0.01) end
	elseif s.lift then
		-- fought over, up beside the rest of it
		local a = now * 2.1
		local want = s.hold + Vector(math.cos(a) * 26, math.sin(a) * 26, 14 + math.sin(now * 5) * 6)
		s.skullPos = LerpVector(1 - math.exp(-dt * 2.6), s.skullPos, want)
		s.skullAng = s.skullAng + Angle(math.sin(now * 8) * 160, 150, math.cos(now * 7) * 160) * dt
	elseif t < 1.5 then
		local k = E(t / 0.5)
		s.skullTo = s.skullTo or s.skullPos + Vector(math.Rand(-1, 1), math.Rand(-1, 1), 0):GetNormalized() * 38 + Vector(0, 0, 16)
		local want = s.skullTo + Vector(math.sin(now * 6) * 4, math.cos(now * 5) * 4, math.sin(now * 9) * 3)
		s.skullVel = (want - s.skullPos) * (5 * k)
		s.skullAng = s.skullAng + Angle(math.sin(now * 8) * 60, 50, math.cos(now * 7) * 60) * dt
		s.skullPos = s.skullPos + s.skullVel * dt
	elseif not s.skullLies then
		s.skullVel = s.skullVel - Vector(0, 0, 600) * dt
		local tr = util.TraceHull({ start = s.skullPos, endpos = s.skullPos + s.skullVel * dt, mins = Vector(-4, -4, -4), maxs = Vector(4, 4, 4), mask = MASK_SOLID_BRUSHONLY })
		s.skullPos = tr.HitPos
		s.skullAng = s.skullAng + Angle(s.skullVel:Length2D() * 5, 30, 40) * dt
		if tr.Hit then
			local into = s.skullVel:Dot(tr.HitNormal)
			if into < -60 then
				sound.Play("physics/flesh/flesh_impact_hard" .. math.random(6) .. ".wav", s.skullPos, 72, math.random(85, 100), 0.8)
				util.Decal("Blood", tr.HitPos + tr.HitNormal * 6, tr.HitPos - tr.HitNormal * 6)
			end
			s.skullVel = (s.skullVel - tr.HitNormal * (into * 1.35)) * 0.72
			if s.skullVel:Length() < 26 and tr.HitNormal.z > 0.6 then s.skullLies = true end
		end
	end
	mdl:SetPos(s.skullPos)
	mdl:SetNoDraw(s.skullSize < 0.05)
	mdl:SetupBones()
end

-- What is still there of a body that is being ripped apart up there (hgTorn, sv_pigeons.lua):
-- what has come off is folded away into the place where it was, and raw meat closes the hole.
-- Called when it is drawn (fake/sh_render.lua)
local OF = { L_UpperArm = 1, R_UpperArm = 2, L_Thigh = 3, R_Thigh = 4, Pelvis = 5, Spine = 5, Spine1 = 5, Spine2 = 0, Spine4 = 0 }
local PLACE = { "L_UpperArm", "R_UpperArm", "L_Thigh", "R_Thigh", "Spine2" }
local WIDE = { 4.2, 4.2, 5.5, 5.5, 7.5 }
local LIMB = { larm = 1, rarm = 2, lleg = 3, rleg = 4 }
local TINY = Vector(0.01, 0.01, 0.01)
local owns, meat = {}, nil

function hg.TornOff(ent, limb)
	local torn = ent:GetNWInt("hgTorn", 0)
	return torn > 0 and LIMB[limb] and bit.band(torn, bit.lshift(1, LIMB[limb] - 1)) ~= 0 or false
end

function hg.EatenBody(ent)
	local torn = ent:GetNWInt("hgTorn", 0)
	if torn == 0 then return end
	local mdl = ent:GetModel() or ""
	local own = owns[mdl]
	if not own then
		own = {}
		for i = 0, ent:GetBoneCount() - 1 do
			local p, n = i, 0
			while p and p >= 0 and n < 40 do
				local of = OF[string.gsub(ent:GetBoneName(p) or "", "ValveBiped.Bip01_", "")]
				if of then own[i] = of break end
				p, n = ent:GetBoneParent(p), n + 1
			end
		end
		owns[mdl] = own
	end
	local trunk = bit.band(torn, 16) ~= 0
	local place = {}
	for n = 1, 5 do
		if bit.band(torn, bit.lshift(1, n - 1)) ~= 0 then
			-- (without the belly there are no hips for it to be at)
			local b = ent:LookupBone("ValveBiped.Bip01_" .. (trunk and n > 2 and "Spine2" or PLACE[n]))
			local m = b and ent:GetBoneMatrix(b)
			if m then place[n] = { m:GetTranslation(), m:GetAngles() } end
		end
	end
	for i = 0, ent:GetBoneCount() - 1 do
		local at = place[own[i] or 0]
		local m = at and ent:GetBoneMatrix(i)
		if m then
			m:SetTranslation(at[1])
			m:SetScale(TINY)
			ent:SetBoneMatrix(i, m)
		end
	end
	if not IsValid(meat) then
		meat = ClientsideModel("models/mosi/fnv/props/gore/meatbit02.mdl", RENDERGROUP_OPAQUE)
		if not IsValid(meat) then return end
		meat:SetNoDraw(true)
	end
	local radius = math.max(meat:GetModelRadius() or 1, 0.3)
	for n, at in pairs(place) do
		if n == 5 or n < 3 or not trunk then
			meat:SetModelScale(WIDE[n] / radius)
			meat:SetRenderOrigin(at[1])
			meat:SetRenderAngles(at[2])
			meat:SetupBones()
			meat:DrawModel()
		end
	end
end

-- The wings. The crow's sound goes round and round by itself: started for every beat with
-- sound.Play it could never be stopped again. One for the whole flock, which ends with it
local function Wings(s, pos, much, now)
	if not s.wingAsked then
		s.wingAsked = true
		sound.PlayFile("sound/npc/crow/flap2.wav", "3d noplay noblock", function(ch)
			if not IsValid(ch) then return end
			if s.over then ch:Stop() return end
			ch:EnableLooping(true)
			ch:Set3DFadeDistance(180, 3000)
			ch:SetVolume(0)
			ch:SetPos(pos)
			ch:Play()
			s.wing = ch
		end)
	end
	if not IsValid(s.wing) then return end
	s.wingLoud = math.Approach(s.wingLoud or 0, much, FrameTime() * 2)
	s.wing:SetPos(pos)
	s.wing:SetVolume(s.wingLoud)
	s.wing:SetPlaybackRate((s.lift and 1.5 or 1.25) + math.sin(now * 3.1) * 0.12)
end

-- blood that comes down in drops all the way round
local function Drip(s, pos, now)
	if now < (s.nextDrip or 0) or EyePos():DistToSqr(pos) > 2500 * 2500 then return end
	s.nextDrip = now + 0.025
	if not s.em then s.em = ParticleEmitter(pos) end
	if not s.em then return end
	s.em:SetPos(pos)
	for i = 1, 3 do
		local p = s.em:Add("effects/blood_drop", pos + VectorRand() * 8)
		if p then
			p:SetVelocity(VectorRand() * 130)
			p:SetGravity(Vector(0, 0, -600))
			p:SetDieTime(1.6)
			p:SetStartAlpha(255)
			p:SetEndAlpha(255)
			p:SetStartSize(math.Rand(0.7, 1.9))
			p:SetEndSize(0.5)
			p:SetStartLength(math.Rand(3, 8))
			p:SetEndLength(9)
			p:SetColor(120, 4, 4)
			p:SetCollide(true)
			p:SetCollideCallback(function(self, at, normal)
				self:SetDieTime(0)
				if math.random() < 0.12 then util.Decal("Blood", at + normal * 4, at - normal * 4) end
			end)
		end
	end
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
			mdl:SetupBones()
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
	elseif what == 3 and n == HEAD then
		-- three of them have the head, the others make for what falls
		s.gone[n], s.tug, s.fixed = true, nil, true
		Skull(s, s.body)
		for i, b in ipairs(s.birds) do b.part, b.lunge = i % 5 == 0 and CARRIED or 5, 0 end
	elseif what == 5 then
		local rag = net.ReadEntity()
		if IsValid(rag) then s.body = rag end
		s.fixed, s.eat = true, CurTime()
		for i, b in ipairs(s.birds) do
			b.lands, b.spot = CurTime() + math.Rand(0, 0.8), nil
		end
	elseif what == 6 then
		-- up with it again: all over what is left
		s.eat, s.lift, s.tug = nil, CurTime(), nil
		if IsValid(s.body) then
			local up = util.TraceLine({ start = s.body:WorldSpaceCenter(), endpos = s.body:WorldSpaceCenter() + Vector(0, 0, 230), mask = MASK_SOLID_BRUSHONLY })
			s.hold = s.body:WorldSpaceCenter() + Vector(0, 0, math.max(up.Fraction * 230 - 58, 8))
		end
		for _, b in ipairs(s.birds) do b.spot, b.lunge = nil, 0 end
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
		s.skullFly = (VectorRand() * 0.7 + Vector(0, 0, 0.9)):GetNormalized() * 400
		for _, b in ipairs(s.birds) do if b.part == CARRIED then b.vel, b.wait = s.skullFly, 0 end end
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
		if #s.birds == 0 or t > 50 or s.off and now - s.off > 3.6 then
			Clear(s)
			groups[id] = nil
			continue
		end
		local body = not s.fixed and IsValid(s.ply) and BodyOf(s.ply)
		if IsValid(body) then s.body = body end
		body = IsValid(s.body) and s.body or nil
		local mid = body and body:WorldSpaceCenter() or s.hold
		local spots = {}
		for i, name in ipairs(BONES) do
			local b = body and body:LookupBone("ValveBiped.Bip01_" .. name)
			local m = b and body:GetBoneMatrix(b)
			spots[i] = m and m:GetTranslation() or mid
		end
		if s.tug == HEAD and body then
			local b = body:LookupBone("ValveBiped.Bip01_Head1")
			local m = b and body:GetBoneMatrix(b)
			if m then spots[5] = m:GetTranslation() + Vector(0, 0, 4) end
		end
		SkullThink(s, now, dt)
		local flying = 0
		spots[CARRIED] = IsValid(s.skull) and s.skullPos or mid
		local tug = s.tug and E((now - s.tugAt) / 0.4) or 0

		for i, b in ipairs(s.birds) do
			if not IsValid(b.mdl) then continue end
			local look
			local walks
			if s.off and now - s.off > b.wait then
				Play(b, "Fly01")
				-- away, in all directions, up and out of sight
				local a = now - s.off - b.wait
				b.pos = b.pos + b.vel * dt * E(a / 0.5 + 0.2) + Vector(0, 0, math.sin(now * 9 + b.seed) * 14 * dt)
				look = b.vel
				if a > 2 then b.mdl:SetModelScale(b.mdl:GetModelScale() * math.max(1 - dt * 3, 0)) end
			elseif s.eat and now > b.lands and (b.part ~= CARRIED or s.skullLies) then
				-- down among it, on the floor or on the body itself: a few bites, a few steps, and
				-- off to another place when somebody else wants this one
				local head = b.part == CARRIED
				local at = head and spots[CARRIED] or mid
				if not b.spot or now > b.moves or b.spot:DistToSqr(at) > 60 * 60 then
					b.moves = now + math.Rand(1.6, 4.2)
					local a = math.Rand(0, math.pi * 2)
					local far = head and math.Rand(8, 12) or math.Rand(7, 24)
					local from = Vector(at.x + math.cos(a) * far, at.y + math.sin(a) * far, at.z + 22)
					local tr = util.TraceLine({ start = from, endpos = from - Vector(0, 0, 90), filter = s.ply })
					-- a hop, or only a step or two
					b.old, b.spot, b.goes = b.pos, tr.Hit and tr.HitPos or from - Vector(0, 0, 22), now
					b.trip = math.Clamp(b.old:Distance(b.spot) / 95, 0.3, 1.1)
				end
				local k = (now - b.goes) / b.trip
				if k < 1 then
					local high = math.min(b.old:Distance(b.spot) * 0.22, 14)
					b.pos = LerpVector(E(k), b.old, b.spot) + Vector(0, 0, math.sin(k * math.pi) * high)
					look = b.spot - b.old
					look.z = 0
					if look:LengthSqr() < 1 then look = at - b.pos look.z = 0 end
					Play(b, high > 4 and "Fly01" or "Walk")
				else
					b.pos = b.spot
					look = at - b.pos
					look.z = 0
					Play(b, (now * 0.7 + b.seed) % 1 < 0.82 and "Eat_A" or "Idle01")
				end
				walks = b.plays ~= "Fly01"
			else
				Play(b, "Fly01")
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
					b.pos = LerpVector(1 - math.exp(-dt * (s.lift and b.part ~= CARRIED and 34 or 14)), b.pos, want)
					-- pulling, it leans away from it; else it looks at what it is eating
					look = s.tug == b.part and out + Vector(0, 0, 0.4) or spot - b.pos
				end
			end
			if not walks then flying = flying + 1 end
			if look and look:LengthSqr() > 0.01 then
				local a = look:Angle()
				a.r = walks and 0 or math.sin(now * 11 + b.seed) * 14
				b.ang = LerpAngle(1 - math.exp(-dt * 12), b.ang or a, a)
			end
			b.mdl:SetPos(b.pos)
			b.mdl:SetAngles(b.ang or angle_zero)
			b.mdl:SetCycle(walks and (now * 1.25 / (b.long or 1) + b.seed) % 1 or (now * b.rate * (s.tug == b.part and 1.4 or 1) + b.seed) % 1)
			b.mdl:SetupBones()
		end

		Wings(s, s.off and s.birds[1].pos or mid, 0.75 * math.min(flying / 8, 1) * (s.off and math.Clamp(1 - (now - s.off) / 2.5, 0, 1) or 1), now)
		if s.lift and not s.off and body and not body:GetNoDraw() then Drip(s, mid, now) end

		if now >= s.nextFlap then
			s.nextFlap = now + math.Rand(0.09, 0.2) * (s.eat and not s.off and 3 or s.lift and 0.5 or 1)
			local b = s.birds[math.random(#s.birds)]
			if t > GRAB and not s.off and EyePos():DistToSqr(b.pos) < 1400 * 1400 then
				local em = ParticleEmitter(b.pos)
				if em then
					Feather(em, b.pos)
					if math.random() < 0.4 then Feather(em, b.pos) end
					em:Finish()
				end
			end
		end
		if now >= s.nextCoo and not (s.off and now - s.off > 2) then
			s.nextCoo = now + math.Rand(0.35, 0.9)
			sound.Play("ambient/creatures/pigeon_idle" .. math.random(4) .. ".wav", s.birds[math.random(#s.birds)].pos, 75, math.random(70, 125), 0.9)
		end
	end
end)
hook.Add("PostCleanupMap", "hg_pigeons", function() for id, s in pairs(groups) do Clear(s) groups[id] = nil end end)