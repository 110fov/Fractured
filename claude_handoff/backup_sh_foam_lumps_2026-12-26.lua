-- Foam at the mouth: spit that has been beaten full of air. It wells up between the lips, stands
-- there in lumps, runs down whichever way is down (over the chin on somebody who is upright, over
-- both cheeks to the ears on somebody on their back) and drips off.
--   a fit                                 more often than not
--   cyanide, an overdose, too much TZP    always
--   before somebody throws up             now and then (TZP: always)
--   sick while flat on the back           only this comes out: the rest stays down (sh_puke.lua)
--
-- hg.Foam.Start(ply, secs, much, pink)    server. much 0..1, pink 0..1: blood in it
-- hg.Foam.Stop(ply)                       server: no more of it, what is there runs off
-- foam_test [secs] [much] [pink]          (admin) you, or whoever you look at

hg = hg or {}
hg.Foam = hg.Foam or {}
local F = hg.Foam
local CurTime, IsValid = CurTime, IsValid
local clamp, max, min, sin, cos, rand, random = math.Clamp, math.max, math.min, math.sin, math.cos, math.Rand, math.random
local B = "ValveBiped.Bip01_"

if SERVER then
	local FELT = { "There's foam coming out of my mouth.", "My mouth is full of froth. I can't swallow.", "I can't stop the spit. It just keeps coming." }

	function F.Start(ply, secs, much, pink)
		if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
		local org = ply.organism
		if not org or org.headamputated then return false end
		local now = CurTime()
		much, pink = clamp(much or 0.7, 0, 1), clamp(pink or 0, 0, 1)
		if ply:GetNWFloat("hgFoamEnd", 0) < now then
			ply:SetNWFloat("hgFoamAt", now)
			ply:SetNWFloat("hgFoam", much)
			if ply.Notify and not org.otrub and (ply.hgFoamTold or 0) < now then
				ply.hgFoamTold = now + 60
				ply:Notify(FELT[random(#FELT)], 5, "foam", 1.5)
			end
		else
			ply:SetNWFloat("hgFoam", max(ply:GetNWFloat("hgFoam", 0), much))
		end
		ply:SetNWFloat("hgFoamPink", max(pink, (org.internalBleed or 0) > 0.6 and 0.6 or 0))
		ply:SetNWFloat("hgFoamEnd", max(ply:GetNWFloat("hgFoamEnd", 0), now + (secs or 6)))
		return true
	end

	function F.Stop(ply)
		if IsValid(ply) and ply:GetNWFloat("hgFoamEnd", 0) > CurTime() then ply:SetNWFloat("hgFoamEnd", CurTime()) end
	end
	function F.Of(ply) return ply:GetNWFloat("hgFoamEnd", 0) > CurTime() end

	hook.Add("HG_SeizureStart", "hg_foam", function(ply)
		local org = IsValid(ply) and ply.organism
		if not org or random() > 0.6 then return end
		local long = max((org.seizureEnd or 0) - CurTime(), 3)
		timer.Simple(rand(1, 2.4), function()
			if IsValid(ply) and ply.organism == org and org.seizureActive then F.Start(ply, long - 1, rand(0.55, 1)) end
		end)
	end)

	-- cyanide (weapon_traitor_poison_consumable.lua, the canister) and heroin in what was injected
	timer.Create("hg_foam", 1, 0, function()
		local now = CurTime()
		for _, ply in player.Iterator() do
			local org = ply:Alive() and ply.organism
			if not org or F.Of(ply) then continue end
			local kcn = org.Poison_KCN and now - (org.Poison_KCN.StartTime or now) > 18
			local gas = org.poison3 and now - org.poison3 > 12
			local od = ply:GetNWFloat("hgOD", 0)
			if kcn or gas then F.Start(ply, 5, 1, kcn and 0.15 or 0)
			elseif od > 0.5 then F.Start(ply, 3, clamp((od - 0.35) * 1.5, 0.3, 1), 0.1) end
		end
	end)

	hook.Add("PlayerSpawn", "hg_foam", function(ply)
		if OverrideSpawn then return end
		ply:SetNWFloat("hgFoamEnd", 0)
	end)

	concommand.Add("foam_test", function(ply, _, args)
		if not IsValid(ply) or not (game.SinglePlayer() or ply:IsAdmin()) then return end
		local who = ply
		local tr = ply:GetEyeTrace()
		if IsValid(tr.Entity) and tr.HitPos:DistToSqr(ply:EyePos()) < 200 * 200 then
			who = tr.Entity:IsPlayer() and tr.Entity or hg.RagdollOwner and hg.RagdollOwner(tr.Entity) or ply
		end
		F.Start(IsValid(who) and who or ply, tonumber(args[1] or "") or 8, tonumber(args[2] or "") or 1, tonumber(args[3] or "") or 0)
	end)
	return
end

---------------------------------------------------------------------------
-- client
---------------------------------------------------------------------------
local cv = CreateClientConVar("hg_foam_effects", "1", true, false, "Foam at the mouth is drawn", 0, 1)
local MODEL = "models/fractured/froth.mdl"
local THREAD = CreateMaterial("hg_foam_thread", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1 })
local BLOB = Material("fractured/puke/blob1")
local FLOOR = Material("fractured/puke/foam_floor")
local FAR, NEAR = 520 * 520, 190 * 190
local UP = Vector(0, 0, 1)

local on = {} -- [ply] = state
F.on = on

-- the skin of the face, read from the model once: how far out it is (f) for every place on it,
-- up (u) and to the side (s), in the head's own directions. And where its mouth is
local GU, GS, CELL, LOW, WIDE = 36, 30, 0.25, -4.5, -3.75
local faces = {}
local function Read(name)
	local out = { ok = false }
	faces[name] = out
	local e = ClientsideModel(name)
	if not IsValid(e) then return out end
	e:SetNoDraw(true)
	e:SetupBones()
	local hb, at = e:LookupBone(B .. "Head1"), e:LookupAttachment("mouth")
	local hm = hb and e:GetBoneMatrix(hb)
	local mouth = at and at > 0 and e:GetAttachment(at)
	if hm and mouth then
		local l = WorldToLocal(mouth.Pos, mouth.Ang, hm:GetTranslation(), hm:GetAngles())
		out.u, out.s = l.x, l.z
	end
	e:Remove()
	local meshes, binds = util.GetModelMeshes(name)
	local bind = binds and hb and binds[hb] and binds[hb].matrix
	if not out.u or not meshes or not bind then return out end
	local grid = {}
	for _, me in ipairs(meshes) do
		local mat = me.material:lower()
		if mat:find("eyeball", 1, true) or mat:find("mouth", 1, true) or mat:find("teeth", 1, true) or mat:find("hair", 1, true) or mat:find("glass", 1, true) then continue end
		local tri = me.triangles
		for i = 1, #tri - 2, 3 do
			local p = {}
			for j = 0, 2 do
				local v = tri[i + j]
				local mine = 0
				for _, w in ipairs(v.weights or {}) do if w.bone == hb then mine = w.weight end end
				if mine < 0.4 then p = nil break end
				local l = bind * v.pos
				p[j + 1] = { (l.x - LOW) / CELL, (l.z - WIDE) / CELL, -l.y }
			end
			if not p or p[1][3] < 0 and p[2][3] < 0 and p[3][3] < 0 then continue end
			local a, b, c = p[1], p[2], p[3]
			local det = (b[1] - a[1]) * (c[2] - a[2]) - (c[1] - a[1]) * (b[2] - a[2])
			if math.abs(det) < 0.0001 then continue end
			for x = max(math.ceil(min(a[1], b[1], c[1])), 0), min(math.floor(max(a[1], b[1], c[1])), GU) do
				for y = max(math.ceil(min(a[2], b[2], c[2])), 0), min(math.floor(max(a[2], b[2], c[2])), GS) do
					local k1 = ((x - a[1]) * (c[2] - a[2]) - (c[1] - a[1]) * (y - a[2])) / det
					local k2 = ((b[1] - a[1]) * (y - a[2]) - (x - a[1]) * (b[2] - a[2])) / det
					if k1 >= -0.01 and k2 >= -0.01 and k1 + k2 <= 1.01 then
						local f = a[3] + (b[3] - a[3]) * k1 + (c[3] - a[3]) * k2
						local key = x * 64 + y
						if f > (grid[key] or 0) then grid[key] = f end
					end
				end
			end
		end
	end
	-- the slit between the lips and whatever else is open: from beside it
	for _ = 1, 3 do
		local add = {}
		for x = 0, GU do for y = 0, GS do
			local key = x * 64 + y
			if not grid[key] then
				local sum, n = 0, 0
				for _, q in ipairs({ key - 64, key + 64, key - 1, key + 1 }) do if grid[q] then sum, n = sum + grid[q], n + 1 end end
				if n >= 2 then add[key] = sum / n end
			end
		end end
		for key, f in pairs(add) do grid[key] = f end
	end
	out.grid, out.ok = grid, true
	return out
end
F.Read = Read

local function Height(face, u, s)
	local x, y = clamp((u - LOW) / CELL, 0, GU - 0.001), clamp((s - WIDE) / CELL, 0, GS - 0.001)
	local i, j = math.floor(x), math.floor(y)
	x, y = x - i, y - j
	local g, k = face.grid, i * 64 + j
	local a, b, c, d = g[k], g[k + 64], g[k + 1], g[k + 65]
	if not (a and b and c and d) then return end -- off the edge of the face
	return (a * (1 - x) + b * x) * (1 - y) + (c * (1 - x) + d * x) * y
end
-- which way the skin looks there
local function Out(face, u, s, f)
	local du = (Height(face, u + 0.35, s) or f - 0.35) - (Height(face, u - 0.35, s) or f - 0.35)
	local ds = (Height(face, u, s + 0.35) or f - 0.35) - (Height(face, u, s - 0.35) or f - 0.35)
	local y, z = -du / 0.7, -ds / 0.7
	local l = math.sqrt(1 + y * y + z * z)
	return 1 / l, y / l, z / l
end

local STEPS, RUNS = 13, 4
local STEP = 0.34

local function BodyOf(ply)
	if not ply:Alive() then
		local dead = ply:GetNWEntity("RagdollDeath")
		return IsValid(dead) and dead or nil
	end
	local rag = ply:GetNWEntity("FakeRagdoll")
	return IsValid(rag) and rag or ply
end

local function New(ply)
	local st = { k = 0, len = 0, seed = ply:EntIndex() * 7.31 + CurTime(), pts = {}, bits = {}, marks = 0, drip = CurTime() + 1.5, turn = {} }
	for i = 1, RUNS do
		local side = i == 1 and -0.82 or i == 2 and 0.82 or i == 3 and rand(-0.4, -0.15) or rand(0.15, 0.4)
		st.pts[i] = { side = side * rand(0.9, 1.1), long = i < 3 and rand(0.75, 1) or rand(0.35, 0.65), n = 0 }
	end
	for i = 1, 40 do st.bits[i] = { s = rand(0.72, 1.3), a = AngleRand(), r = rand(1.2, 4), p = rand(0, 7), x = rand(-0.16, 0.16), y = rand(-0.12, 0.12) } end
	return st
end

-- who has it: looked up now and then, everything else only happens for them
timer.Create("hg_foam", 0.25, 0, function()
	if not cv:GetBool() then
		if next(on) then table.Empty(on) end
		return
	end
	local now = CurTime()
	for _, ply in player.Iterator() do
		local ends = ply:GetNWFloat("hgFoamEnd", 0)
		if ends > now and not on[ply] and ply:Alive() then on[ply] = New(ply) end
		local st = on[ply]
		if st then
			st.ends = ends
			local body = BodyOf(ply)
			local name = IsValid(body) and body:GetModel()
			if name and st.name ~= name then st.name, st.face = name, faces[name] or Read(name) end
			-- (bubbling)
			if ends > now and ply:Alive() and IsValid(body) and not ply:IsDormant() and (st.noise or 0) < now and body:GetPos():DistToSqr(EyePos()) < 500 * 500 then
				st.noise = now + rand(1.6, 2.7)
				body:EmitSound("fractured/foam/gurgle" .. random(3) .. ".wav", 58, random(88, 112), 0.35 + 0.35 * st.k, CHAN_AUTO)
			end
		end
	end
end)

-- where the lumps lie: marched over the face along whatever is down now. In the head's own
-- directions, and it only creeps towards that: turn them over and it runs the other way
local function March(st, a, dt)
	local face = st.face
	local gf, gu, gs = -UP:Dot(a:Right()), -UP:Dot(a:Forward()), -UP:Dot(a:Up())
	local e = 1 - math.exp(-dt * 2.6)
	for i = 1, RUNS do
		local run = st.pts[i]
		local u, s = face.u - 0.12, face.s + run.side
		local f = Height(face, u, s)
		local n = 0
		local long = min(st.len * run.long, STEPS * STEP)
		run.over = nil
		for j = 1, STEPS do
			if not f or (j - 1) * STEP > long then break end
			local nf, nu, ns = Out(face, u, s, f)
			local p = run[j]
			if not p then p = { f, u, s, nf, nu, ns } run[j] = p end
			p[1], p[2], p[3] = p[1] + (f - p[1]) * e, p[2] + (u - p[2]) * e, p[3] + (s - p[3]) * e
			p[4], p[5], p[6] = nf, nu, ns
			n = j
			local d = gf * nf + gu * nu + gs * ns
			if d > 0.75 then run.over = true break end -- nothing under it any more: it hangs
			local tf, tu, ts = gf - nf * d, gu - nu * d, gs - ns * d
			local l = math.sqrt(tf * tf + tu * tu + ts * ts)
			if l < 0.1 then break end -- it lies level: a puddle
			-- (not all of them in one line)
			local w = 0.32 * sin(st.seed + i * 2.1 + j * 0.9)
			local du, ds = tu / l + w * ts / l, ts / l - w * tu / l
			u, s = u + du * STEP, s + ds * STEP
			f = Height(face, u, s)
			if not f then run.over = true end -- past the jaw
		end
		run.n = n
	end
end

local mdl
local function Lump()
	if IsValid(mdl) then return mdl end
	if not file.Exists(MODEL, "GAME") then return end
	mdl = ClientsideModel(MODEL, RENDERGROUP_OPAQUE)
	if IsValid(mdl) then mdl:SetNoDraw(true) end
	return mdl
end

local function Masked(ply)
	local arm = ply.GetNetVar and ply:GetNetVar("Armor")
	local face = istable(arm) and arm.face
	local what = face and hg.armor and hg.armor.face and hg.armor.face[face]
	return what and what.voice_change and true or false
end

local function Drip(st, pos, lit, ent)
	local em = ParticleEmitter(pos)
	if not em then return end
	for i = 1, random(1, 2) do
		local p = em:Add(BLOB, pos)
		if p then
			local c = 236 * lit
			p:SetColor(c, c * (1 - 0.3 * st.pink), c * (0.97 - 0.28 * st.pink))
			p:SetVelocity(ent:GetVelocity() * 0.8 + Vector(rand(-2, 2), rand(-2, 2), -4 * i))
			p:SetGravity(Vector(0, 0, -560))
			p:SetDieTime(1.6)
			p:SetStartAlpha(225) p:SetEndAlpha(200)
			local s = rand(0.28, 0.5) / i
			p:SetStartSize(s) p:SetEndSize(s)
			p:SetStartLength(s * 2.2) p:SetEndLength(s * 3)
			p:SetCollide(true)
			p:SetCollideCallback(function(part, at, n)
				part:SetDieTime(0)
				if st.marks < 14 then
					st.marks = st.marks + 1
					local z = rand(0.1, 0.24)
					pcall(util.HG_RawDecalEx or util.DecalEx, FLOOR, game.GetWorld(), at, n, color_white, z, z)
				end
			end)
		end
	end
	em:Finish()
end

local ang, scale = Angle(), Vector()
hook.Add("PostDrawOpaqueRenderables", "hg_foam", function(depth, sky, sky3)
	if depth or sky or sky3 or next(on) == nil then return end
	local now, eye, frame = CurTime(), EyePos(), FrameNumber()
	for ply, st in pairs(on) do
		if not IsValid(ply) then on[ply] = nil continue end
		local body = BodyOf(ply)
		-- alive again after having been dead: that was another mouth
		if ply:Alive() then if st.dead then on[ply] = nil continue end else st.dead = true end
		if not IsValid(body) then if st.dead and now > (st.ends or 0) + 12 then on[ply] = nil end continue end
		if st.frame ~= frame then
			st.frame = frame
			local dt = clamp(now - (st.at or now), 0, 0.1)
			st.at = now
			local more = (st.ends or 0) > now and not st.dead
			st.pink = ply:GetNWFloat("hgFoamPink", 0)
			local want = more and ply:GetNWFloat("hgFoam", 0.7) or 0
			-- (on the dead it stays; on everybody else it runs off and goes flat)
			local gone = ply.hgPuke and now - ply.hgPuke.at > 0.45 -- (washed away)
			st.k = math.Approach(st.k, st.dead and st.k or gone and 0.12 or want, dt * (gone and 1.1 or more and 0.42 or 0.11))
			st.len = math.Approach(st.len, 4.7 * st.k + 0.3, dt * (more and 0.85 or 0.3))
			if not more and st.k <= 0.01 then on[ply] = nil continue end
			st.new = true
		end
		if body:IsDormant() or st.k <= 0.01 then continue end
		-- your own is never in your way, standing or on the floor: only the others see it
		if ply == LocalPlayer() then continue end
		local far = body:GetPos():DistToSqr(eye)
		if far > FAR or hg.HeadGone and hg.HeadGone(body, ply) then continue end
		local id = body:LookupBone(B .. "Head1")
		local m = id and body:GetBoneMatrix(id)
		if not m then continue end
		if (st.masked or 0) < now then st.masked, st.mask = now + 1, Masked(ply) end
		if st.mask or not st.face or not st.face.ok then continue end
		local e = Lump()
		if not e then return end
		local o, a = m:GetTranslation(), m:GetAngles()
		local R, U, S = a:Right(), a:Forward(), a:Up()
		if st.new then
			st.new = nil
			March(st, a, clamp(now - (st.moved or now - 0.1), 0, 0.2))
			st.moved = now
		end
		local close = far < NEAR
		local n = 0
		local face = st.face
		local function At(f, u, s, nf, nu, ns, size, bit)
			n = n + 1
			local sink = -0.22 * size
			local live = size * bit.s * (1 + 0.08 * sin(now * bit.r + bit.p))
			e:SetModelScale(live)
			local at = o + R * (f + nf * sink + bit.y * size) + U * (u + nu * sink + bit.x * size) + S * (s + ns * sink)
			ang:Set(bit.a)
			ang:RotateAroundAxis(UP, a.y)
			e:SetRenderOrigin(at)
			e:SetRenderAngles(ang)
			e:SetupBones()
			e:DrawModel()
		end
		render.SetColorModulation(1, 1 - 0.34 * st.pink, 1 - 0.32 * st.pink)
		-- what stands between the lips
		local k = st.k
		local lips = close and 9 or 4
		for i = 1, lips do
			local x = (i - 0.5) / lips * 2 - 1
			local u, s = face.u - 0.1 - 0.08 * math.abs(x) + (i % 2 == 0 and 0.12 or -0.12), face.s + x * 0.92
			local f = Height(face, u, s)
			if f then At(f, u, s, 1, 0, 0, (0.3 + 0.15 * (1 - math.abs(x))) * min(k * 1.7, 1) * (0.75 + 0.25 * k), st.bits[i]) end
		end
		local low, lowz
		for i = 1, RUNS do
			local run = st.pts[i]
			for j = 1, run.n do
				local p = run[j]
				if close or j % 2 == 1 then
					local thin = 1 - 0.6 * (j - 1) / STEPS
					local tip = j == run.n and 1.22 or 1 -- (it gathers where it stops)
					At(p[1], p[2], p[3], p[4], p[5], p[6], 0.34 * thin * tip * (0.55 + 0.45 * k) * (i > 2 and 0.85 or 1), st.bits[(i * 11 + j) % 40 + 1])
				end
				if j == run.n and run.over then
					local w = o + R * p[1] + U * p[2] + S * p[3]
					if not low or w.z < lowz then low, lowz = w, w.z end
				end
			end
		end
		render.SetColorModulation(1, 1, 1)
		-- a string of it from the lowest one, longer and longer until it lets go
		if low and close then
			local born = st.drip - 1.5
			local u = clamp((now - born) / 1.5, 0, 1)
			local l = render.ComputeLighting(low, UP) + render.ComputeDynamicLighting(low, UP)
			local lit = clamp((l.x + l.y + l.z) / 3 * 1.5 + 0.08, 0.1, 1)
			local long = 3.4 * u * u * k
			local sway = Vector(sin(now * 2.1 + st.seed), cos(now * 1.7), 0) * (0.05 * long)
			local c = Color(232 * lit, 232 * lit * (1 - 0.3 * st.pink), 226 * lit * (1 - 0.28 * st.pink), 190)
			render.SetMaterial(THREAD)
			render.StartBeam(3)
			render.AddBeam(low, 0.2, 0, c)
			render.AddBeam(low - UP * (long * 0.6) + sway * 0.5, 0.08, 0.5, c)
			render.AddBeam(low - UP * long + sway, 0.13, 1, c)
			render.EndBeam()
			if u >= 1 then
				st.drip = now + 1.5 + rand(0, 0.7) / max(k, 0.3)
				st.drops = { low - UP * long + sway, lit, body }
			elseif now < born then st.drip = math.min(st.drip, now + 1.5) end
		end
	end
end)

-- (nothing may be made while the picture is being drawn)
hook.Add("Think", "hg_foam", function()
	if next(on) == nil then return end
	for ply, st in pairs(on) do
		local d = st.drops
		if d then
			st.drops = nil
			if IsValid(d[3]) then Drip(st, d[1], d[2], d[3]) end
		end
	end
end)