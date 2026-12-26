-- Foam at the mouth: spit that has been beaten full of air. It wells up between the lips, stands
-- there in bubbles that swell, slide and burst, runs down whichever way is down (over the chin on somebody who is upright, over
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
local exp = math.exp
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
	local st = { k = 0, len = 0, seed = ply:EntIndex() * 7.31 + CurTime(), pts = {}, bub = {}, marks = 0, drip = CurTime() + 1.5 }
	for i = 1, RUNS do
		local side = i == 1 and -0.62 or i == 2 and 0.62 or i == 3 and rand(-0.3, -0.12) or rand(0.12, 0.3)
		st.pts[i] = { side = side * rand(0.9, 1.1), long = i < 3 and rand(0.45, 1) or rand(0.5, 0.95), n = 0 }
	end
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

-- The pictures of the bubbles are painted once, a few lines per frame, onto one sheet of four:
-- two clumps of small ones, a single bubble, and a big thin one
local SHEET, CELL_PX = 256, 128
local sheet = GetRenderTargetEx("hg_foam_sheet", SHEET, SHEET, RT_SIZE_NO_CHANGE, MATERIAL_RT_DEPTH_NONE, 0, 0, IMAGE_FORMAT_RGBA8888)
local BUBBLES = CreateMaterial("hg_foam_bubble_sheet", "UnlitGeneric", { ["$basetexture"] = sheet:GetName(), ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$nocull"] = 1 })
BUBBLES:SetTexture("$basetexture", sheet)
local clumps
local function Clump(seed)
	local list = {}
	local function R(i) local x = sin(seed * 91.7 + i * 127.1) * 43758.5453 return x - math.floor(x) end
	for i = 1, 120 do
		local far, turn = math.sqrt(R(i)) * 0.8, R(i + 150) * 6.283
		list[i] = { cos(turn) * far, sin(turn) * far, 0.06 + 0.15 * R(i + 300) ^ 2 * (1.15 - far), R(i + 450) * 0.1 }
	end
	return list
end
-- x, y: -1..1 in the picture. Back: how bright, how solid
local function Paint(cell, x, y)
	if cell < 2 then
		-- whichever bubble stands out furthest here is the one you see
		local top, own, nx, ny, edge = -1
		for _, c in ipairs(clumps[cell + 1]) do
			local dx, dy, r = x - c[1], y - c[2], c[3]
			local d = dx * dx + dy * dy
			if d < r * r then
				local h = math.sqrt(r * r - d) + c[4]
				if h > top then top, nx, ny, edge = h, dx / r, dy / r, math.sqrt(d) / r end
			end
		end
		if top < 0 then return 0, 0 end
		local light = clamp(0.5 - nx * 0.35 - ny * 0.5, 0, 1)
		local hx, hy = nx + 0.32, ny + 0.4
		local shine = exp(-(hx * hx + hy * hy) * 16)
		-- (a dark seam where two of them meet, the light shining through the skin just inside it)
		local seam = clamp((edge - 0.8) / 0.2, 0, 1)
		-- (thinner towards the edge, so that one clump runs into the next)
		local fade = clamp((0.98 - math.sqrt(x * x + y * y)) / 0.4, 0, 1)
		return clamp(0.76 + 0.18 * light + 0.26 * shine - 0.2 * seam, 0, 1), clamp(0.8 + 0.2 * edge, 0, 1) * (1 - 0.3 * seam * seam) * fade
	end
	local d = math.sqrt(x * x + y * y) / 0.94
	if d >= 1 then return 0, 0 end
	local thin = cell == 3
	local rim = d ^ (thin and 7 or 4)
	local soft = clamp((1 - d) / 0.06, 0, 1)
	local hx, hy = x + 0.36, y + 0.42
	local shine = exp(-(hx * hx * 1.6 + hy * hy * 2.6 - hx * hy * 1.6) * (thin and 34 or 24))
	-- the window seen again from the inside, low on the other side
	local arc = exp(-((d - 0.74) / 0.09) ^ 2) * clamp((x * 0.6 + y * 0.8) / max(d, 0.01) - 0.55, 0, 1) * 2
	return clamp(0.8 + 0.15 * rim + shine + 0.3 * arc - 0.12 * clamp(y, 0, 1), 0, 1), clamp((thin and 0.09 or 0.24) + 0.62 * rim + shine + 0.5 * arc, 0, 1) * soft
end
local painted = 0
local function PaintSome()
	clumps = clumps or { Clump(1.3), Clump(4.9) }
	render.PushRenderTarget(sheet)
	if painted == 0 then render.Clear(0, 0, 0, 0) end
	cam.Start2D()
	render.OverrideBlend(true, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD)
	render.OverrideAlphaWriteEnable(true, true)
	for py = painted, min(painted + 15, SHEET - 1) do
		for px = 0, SHEET - 1 do
			local cell = (px >= CELL_PX and 1 or 0) + (py >= CELL_PX and 2 or 0)
			local lit, solid = Paint(cell, (px % CELL_PX + 0.5) / CELL_PX * 2 - 1, (py % CELL_PX + 0.5) / CELL_PX * 2 - 1)
			-- (white all round, or the edges would come out dark)
			local c = solid > 0 and 255 * lit or 235
			surface.SetDrawColor(c, c, c, 255 * solid)
			surface.DrawRect(px, py, 1, 1)
		end
	end
	render.OverrideAlphaWriteEnable(false)
	render.OverrideBlend(false)
	cam.End2D()
	render.PopRenderTarget()
	painted = painted + 16
end
hook.Add("PostRender", "hg_foam_paint", function()
	if painted < SHEET then PaintSome() else hook.Remove("PostRender", "hg_foam_paint") end
end)

-- One bubble. i: which run it is on (0: between the lips), d: how far down it, lat: beside it,
-- r: how big it gets, life: until it bursts. The clumps are the body of the foam, they last
-- longer and only shrink away
local CLUMP, BUBBLE, BIG = 1, 2, 3
local function Fill(st, b, clump, anywhere)
	local lips = random() < (clump and 0.36 or 0.4)
	local long = min(st.len, STEPS * STEP)
	b.kind, b.age = clump and CLUMP or BUBBLE, 0
	b.cell = clump and random(0, 1) or 2
	b.turn, b.spin = rand(0, 6.28), clump and rand(-0.25, 0.25) or rand(-0.1, 0.1)
	b.wob, b.wobr = rand(0, 6.28), rand(2.5, 6)
	b.dead = nil
	if lips then
		b.i, b.lat = 0, rand(-0.95, 0.95)
		b.up = rand(-0.5, 0.32) * (1 - 0.35 * math.abs(b.lat))
		b.d = 0
	else
		b.i = random(RUNS)
		local mine = long * st.pts[b.i].long
		b.d = anywhere and rand(0, 1) ^ 1.3 * mine or rand(0, 1) ^ 2.2 * mine
		b.lat = rand(-1, 1) * (0.4 - 0.2 * b.d / (STEPS * STEP))
	end
	if clump then b.r, b.life = rand(0.24, 0.36) * (lips and 1.05 or 1 - 0.09 * b.d), rand(2.2, 5)
	else
		-- many small ones and a few big ones
		b.r, b.life = 0.045 + 0.14 * rand(0, 1) ^ 3, rand(0.5, 2.6)
	end
	return b
end

local function Live(st, dt, close, more)
	local list = st.bub
	local k = st.k
	-- (nobody breathes into it any more: it hardly moves)
	local go = st.dead and dt * 0.12 or dt
	-- (a whole room full of it shares them)
	local many = max(1 / (1 + 0.35 * max(table.Count(on) - 2, 0)), 0.3)
	local wantC, wantB = math.floor((close and 78 or 30) * min(k * 1.15, 1) * many), math.floor((close and 115 or 14) * k * many)
	local c, n = 0, 0
	for i = #list, 1, -1 do
		local b = list[i]
		b.age = b.age + go
		b.turn = b.turn + b.spin * go
		-- pushed on by what wells up behind it, slower the further down it is
		if b.i > 0 then b.d = b.d + go * (more and 0.42 or 0.2) * (b.kind == CLUMP and 0.5 or 1) * max(1 - b.d / max(st.len, 0.3), 0.12) end
		if b.age > b.life + (b.kind == CLUMP and 0.6 or 0.1) then
			if b.kind == BIG then
				-- it bursts into small ones
				for _ = 1, 7 do
					local s = Fill(st, {}, false)
					s.i, s.d, s.lat, s.up = 0, 0, clamp(b.lat + rand(-0.4, 0.4), -1, 1), b.up + rand(-0.25, 0.2)
					list[#list + 1] = s
				end
				b.kind = BUBBLE
			end
			local clump = b.kind == CLUMP
			if clump and c < wantC or not clump and n < wantB then Fill(st, b, clump)
			else table.remove(list, i) continue end
		end
		if b.kind == CLUMP then c = c + 1 else n = n + 1 end
	end
	-- it does not come all at once
	st.owe = min((st.owe or 0) + go * (close and 90 or 40), 12)
	while st.owe >= 1 and (c < wantC or n < wantB) do
		st.owe = st.owe - 1
		local clump = c < wantC and (n >= wantB or c * 1.4 < n)
		list[#list + 1] = Fill(st, {}, clump, true)
		if clump then c = c + 1 else n = n + 1 end
	end
	-- a breath through all of it blows up a big one between the lips
	if more and close and k > 0.35 then
		st.blow = st.blow or st.at + rand(1, 2.5)
		if st.at > st.blow then
			st.blow = st.at + rand(2.2, 5)
			local b = Fill(st, {}, false)
			b.kind, b.cell, b.i, b.d, b.lat, b.up = BIG, 3, 0, 0, rand(-0.45, 0.45), rand(-0.02, 0.2)
			b.r, b.life, b.spin = rand(0.42, 0.72), rand(0.9, 1.7), 0
			list[#list + 1] = b
		end
	end
end

local function Masked(ply)	local arm = ply.GetNetVar and ply:GetNetVar("Armor")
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

local order = {}
local function Deeper(a, b) return a.deep > b.deep end
local function Swell(x) x = clamp(x, 0, 1) return 1 - (1 - x) * (1 - x) * (1 - x) end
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
		local o, a = m:GetTranslation(), m:GetAngles()
		local R, U, S = a:Right(), a:Forward(), a:Up()
		if st.new then
			st.new = nil
			March(st, a, clamp(now - (st.moved or now - 0.1), 0, 0.2))
			Live(st, clamp(now - (st.moved or now), 0, 0.1), far < NEAR, (st.ends or 0) > now and not st.dead)
			st.moved = now
		end
		local close = far < NEAR
		local face = st.face
		local k = st.k
		local low, lowz
		for i = 1, RUNS do
			local run = st.pts[i]
			local p = run.over and run[run.n]
			if p then
				local w = o + R * p[1] + U * p[2] + S * p[3]
				if not low or w.z < lowz then low, lowz = w, w.z end
			end
		end

		-- where every bubble is and how big, then all of them in one go from the back to the front
		local view = EyeAngles()
		local vr, vu, vf = view:Right(), view:Up(), view:Forward()
		local breath = 1 + 0.05 * sin(now * 2.6 + st.seed) * (st.dead and 0 or 1)
		local n = 0
		-- a drop gathers on the end of the string, and small ones hold on where it hangs from
		local hang, tipAt = low and close and clamp((now - st.drip + 1.5) / 1.5, 0, 1)
		if hang then
			local long = 3.4 * hang * hang * k
			local sway = Vector(sin(now * 2.1 + st.seed), cos(now * 1.7), 0) * (0.05 * long)
			tipAt = low - UP * long + sway
			st.hang = st.hang or { { kind = CLUMP, cell = 0, turn = 1 }, { kind = BUBBLE, cell = 2 }, { kind = BUBBLE, cell = 2 }, { kind = BUBBLE, cell = 2 } }
			for i, b in ipairs(st.hang) do
				n = n + 1
				local w = order[n]
				if not w then w = { pos = Vector() } order[n] = w end
				w.pos:Set(i == 4 and tipAt or low)
				if i == 2 then w.pos:Add(vr * 0.13) elseif i == 3 then w.pos:Add(vr * -0.1 + UP * 0.1) end
				w.size = i == 4 and 0.05 + 0.1 * hang or i == 1 and 0.24 * min(k * 1.6, 1) or (0.09 + 0.015 * sin(now * 5 + i * 2)) * min(k * 1.6, 1)
				w.deep, w.alpha, w.b, w.dim = (w.pos - eye):Dot(vf), 1, b, 1
			end
		end
		for _, b in ipairs(st.bub) do
			local f, u, s, nf, nu, ns
			if b.i == 0 then
				u, s = face.u + b.up - 0.1 * math.abs(b.lat), face.s + b.lat * 0.95
				f, nf, nu, ns = Height(face, u, s), 1, 0, 0
			else
				local run = st.pts[b.i]
				local x = b.d / STEP
				local j = math.floor(x) + 1
				local p, q = run[j], run[j + 1]
				if j <= run.n and p then
					if j + 1 > run.n or not q then q = p end
					x = x - j + 1
					local du, ds = q[2] - p[2], q[3] - p[3]
					local l = math.sqrt(du * du + ds * ds)
					if l > 0.01 then du, ds = du / l, ds / l else du, ds = -1, 0 end
					local side = b.lat + 0.02 * sin(now * b.wobr + b.wob)
					u, s = p[2] + (q[2] - p[2]) * x - ds * side, p[3] + (q[3] - p[3]) * x + du * side
					f, nf, nu, ns = Height(face, u, s) or p[1] + (q[1] - p[1]) * x - 0.1, p[4], p[5], p[6]
				end
			end
			if not f then continue end
			-- up like a breath, then it quivers, then it is gone
			local size, alpha = b.r, 1
			local left = b.life - b.age
			if b.kind == CLUMP then
				size = size * Swell(b.age / 0.7) * breath * (1 + 0.05 * sin(now * b.wobr * 0.6 + b.wob))
				if left < 0 then size = size * (1 + left * 0.8) alpha = max(1 + left / 0.6, 0) end
			else
				local slow = b.kind == BIG and b.life or 0.3
				size = size * (0.12 + 0.88 * Swell(b.age / slow)) * (1 + 0.12 * b.age / b.life)
				size = size * (1 + (b.kind == BIG and 0.035 or 0.06) * sin(now * b.wobr * 2.4 + b.wob))
				if left < 0 then size = size * (1 - left * 4) alpha = max(1 + left / 0.1, 0) ^ 1.5 end
			end
			n = n + 1
			local out = size * (b.kind == CLUMP and 0.22 or b.kind == BIG and 0.72 or 0.5) + (b.kind == BUBBLE and 0.17 * min(k * 1.4, 1) or 0)
			local w = order[n]
			if not w then w = { pos = Vector() } order[n] = w end
			f, u, s = f + nf * out, u + nu * out, s + ns * out
			w.pos:SetUnpacked(o.x + R.x * f + U.x * u + S.x * s, o.y + R.y * f + U.y * u + S.y * s, o.z + R.z * f + U.z * u + S.z * s)
			w.deep = (w.pos - eye):Dot(vf)
			w.size, w.alpha, w.b = size, alpha, b
			-- further from the light where the others lie on top
			w.dim = b.kind == CLUMP and 0.9 + 0.1 * sin(b.wob) or 1
		end
		for i = n + 1, #order do order[i] = nil end
		if n > 0 and painted >= SHEET then
			table.sort(order, Deeper)
			local at = o + R * (face.f0 or 5)
			local l = render.ComputeLighting(at, R) + render.ComputeDynamicLighting(at, R)
			local up = render.ComputeLighting(at, UP)
			local lr, lg, lb = clamp((l.x * 0.7 + up.x * 0.3) * 1.45 + 0.02, 0, 1), clamp((l.y * 0.7 + up.y * 0.3) * 1.45 + 0.02, 0, 1), clamp((l.z * 0.7 + up.z * 0.3) * 1.45 + 0.02, 0, 1)
			lr, lg, lb = lr * 255, lg * 255 * (1 - 0.34 * st.pink), lb * 250 * (1 - 0.32 * st.pink)
			-- what has run down leaves the skin wet
			if close then
				render.SetMaterial(THREAD)
				local wet = Color(lr, lg, lb, 62 * min(k * 1.5, 1))
				for i = 1, RUNS do
					local run = st.pts[i]
					if run.n > 1 then
						render.StartBeam(run.n)
						for j = 1, run.n do
							local p = run[j]
							render.AddBeam(o + R * (p[1] + p[4] * 0.07) + U * (p[2] + p[5] * 0.07) + S * (p[3] + p[6] * 0.07), 0.42 - 0.22 * j / run.n, j, wet)
						end
						render.EndBeam()
					end
				end
			end
			render.SetMaterial(BUBBLES)
			mesh.Begin(MATERIAL_QUADS, n)
			for i = 1, n do
				local w = order[i]
				local b = w.b
				-- (the light stays on the same side of a single bubble, only the clumps turn)
				local turn = b.kind == CLUMP and b.turn or 0
				local c, s = cos(turn) * w.size, sin(turn) * w.size
				local ax, ay = vr * c + vu * s, vu * c - vr * s
				local u0, v0 = b.cell % 2 * 0.5 + 0.004, math.floor(b.cell / 2) * 0.5 + 0.004
				local u1, v1 = u0 + 0.492, v0 + 0.492
				local cr, cg, cb, ca = lr * w.dim, lg * w.dim, lb * w.dim, 255 * w.alpha
				mesh.Position(w.pos - ax + ay) mesh.TexCoord(0, u0, v0) mesh.Color(cr, cg, cb, ca) mesh.AdvanceVertex()
				mesh.Position(w.pos + ax + ay) mesh.TexCoord(0, u1, v0) mesh.Color(cr, cg, cb, ca) mesh.AdvanceVertex()
				mesh.Position(w.pos + ax - ay) mesh.TexCoord(0, u1, v1) mesh.Color(cr, cg, cb, ca) mesh.AdvanceVertex()
				mesh.Position(w.pos - ax - ay) mesh.TexCoord(0, u0, v1) mesh.Color(cr, cg, cb, ca) mesh.AdvanceVertex()
			end
			mesh.End()
		end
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
			render.AddBeam(low, 0.11, 0, c)
			render.AddBeam(low - UP * (long * 0.6) + sway * 0.5, 0.035, 0.5, c)
			render.AddBeam(low - UP * long + sway, 0.05, 1, c)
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