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
local ready, painting, paintedAt = false, true, 0 -- the pictures of the bubbles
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
	local lu, ls, ln = 0, 0, 0
	for _, me in ipairs(meshes) do
		local mat = me.material:lower()
		-- the teeth say where the slit between the lips really is: the attachment is off on many heads
		if mat:find("mouth", 1, true) or mat:find("teeth", 1, true) then
			local front = 0
			local list = {}
			for _, v in ipairs(me.triangles) do
				local l = bind * v.pos
				list[#list + 1] = l
				front = max(front, -l.y)
			end
			for _, l in ipairs(list) do if -l.y > front - 0.5 then lu, ls, ln = lu + l.x, ls + l.z, ln + 1 end end
		end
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
	if ln > 0 then
		lu, ls = lu / ln, ls / ln
		if math.abs(lu - out.u) < 2 and math.abs(ls - out.s) < 1.2 then out.lu, out.ls = lu, ls end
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
F.Height, F.Out = Height, Out

local STEPS, RUNS = 13, 4
local STEP = 0.34

-- The head where it was drawn. Asked for later in the frame the engine can answer with the plain
-- animation again: upright, although they stand there bent over.
function hg.DrawnHead(ent, id)
	if ent.hgHeadDrawn and FrameNumber() - (ent.hgHeadDrawnAt or -9) <= 1 then return ent.hgHeadDrawn end
	return id and ent:GetBoneMatrix(id)
end

local function BodyOf(ply)
	if not ply:Alive() then
		local dead = ply:GetNWEntity("RagdollDeath")
		return IsValid(dead) and dead or nil
	end
	local rag = ply:GetNWEntity("FakeRagdoll")
	return IsValid(rag) and rag or ply
end

F.BodyOf = BodyOf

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
		if ends > now and not on[ply] and ply:Alive() then
			-- (Windows can take the sheet away behind the game's back: painted over again now and then)
			if ready and not painting and next(on) == nil and SysTime() - paintedAt > 180 then painting = true end
			on[ply] = New(ply)
		end
		local st = on[ply]
		if st then
			st.ends = ends
			local body = BodyOf(ply)
			local name = IsValid(body) and body:GetModel()
			if name and st.name ~= name then st.name, st.face = name, faces[name] or Read(name) end
			-- (foam makes no sound of its own: the strings of small pops were annoying)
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

-- The pictures are painted once, a little per frame, onto one sheet. All of it is see-through:
-- where bubbles lie on each other it gets whiter by itself, at the edge the skin shows
local SHEET = 512
local sheet = GetRenderTargetEx("hg_foam_sheet2", SHEET, SHEET, RT_SIZE_NO_CHANGE, MATERIAL_RT_DEPTH_NONE, 0, 0, IMAGE_FORMAT_RGBA8888)
local BUBBLES = CreateMaterial("hg_foam_bubble_sheet2", "UnlitGeneric", { ["$basetexture"] = sheet:GetName(), ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$nocull"] = 1 })
BUBBLES:SetTexture("$basetexture", sheet)

local function Clump(seed, many)
	local list = {}
	local function R(i) local x = sin(seed * 91.7 + i * 127.1) * 43758.5453 return x - math.floor(x) end
	for i = 1, many do
		local far, turn = math.sqrt(R(i)) * 0.82, R(i + 150) * 6.283
		list[i] = { cos(turn) * far, sin(turn) * far, 0.09 + 0.27 * R(i + 300) ^ 2.2 * (1.12 - far), R(i + 450) * 0.08 }
	end
	return list
end
-- x, y: -1..1 in the picture. Back: red, green, blue, how solid
local function Froth(x, y, list)
	-- whichever bubble stands out furthest here is the one you see; where two are level is the wall between them
	local top, next, nx, ny, edge = -1, -1
	for i = 1, #list do
		local c = list[i]
		local dx, dy, r = x - c[1], y - c[2], c[3]
		local d = dx * dx + dy * dy
		if d < r * r then
			local h = math.sqrt(r * r - d) + c[4]
			if h > top then next, top, nx, ny, edge = top, h, dx / r, dy / r, math.sqrt(d) / r
			elseif h > next then next = h end
		end
	end
	if top < 0 then return 1, 1, 1, 0 end
	local light = clamp(0.5 - nx * 0.35 - ny * 0.5, 0, 1)
	local hx, hy = nx + 0.34, ny + 0.42
	local shine = exp(-(hx * hx + hy * hy) * 22)
	local wall = next > 0 and clamp(1 - (top - next) / 0.022, 0, 1) or 0
	local rim = max(edge ^ 5, wall)
	-- (light that went through gathers low inside)
	local gx, gy = nx - 0.3, ny - 0.45
	local glow = exp(-(gx * gx + gy * gy) * 7)
	local c = clamp(0.8 + 0.16 * light + 0.1 * glow + 0.12 * wall + 0.4 * shine, 0, 1)
	local fade = clamp((1 - math.sqrt(x * x + y * y)) / 0.45, 0, 1)
	return c * 0.99, c, min(c * 1.01, 1), clamp(0.25 + 0.36 * rim + 0.2 * glow + 0.75 * shine, 0, 0.96) * fade
end
-- thin: 0 a small wet one, 1 a big one that is nearly only skin. kind moves the light about in it
local function Single(x, y, thin, kind)
	local d = math.sqrt(x * x + y * y) / 0.95
	if d >= 1 then return 1, 1, 1, 0 end
	local rim = d ^ (6 + 5 * thin)
	local soft = clamp((1 - d) / 0.05, 0, 1)
	-- what it mirrors: a window, bent with the skin, and the same upside down on the far wall
	local a, b = 0.4 + 0.05 * kind, 0.46 - 0.04 * kind
	local across, along = (x + a) * 0.75 - (y + b) * 0.66, (x + a) * 0.66 + (y + b) * 0.75
	across = across + 0.0
	along = along - across * across * 0.8
	local size = 0.9 + 0.35 * thin
	local shine = exp(-((across * 5.2 * size) ^ 4 + (along * 9 * size) ^ 4))
	local gx, gy = x - a * 0.95, y - b * 1.05
	local small = exp(-(gx * gx + gy * gy) * 90) * 0.7
	local arc = exp(-((d - 0.78) / 0.085) ^ 2) * clamp((x * 0.6 + y * 0.8) / max(d, 0.01) - 0.4, 0, 1) * 1.5
	-- a darker line just inside the rim, that is what makes it round
	local dark = exp(-((d - 0.87) / 0.05) ^ 2) * (0.75 - 0.35 * arc)
	local c = clamp(0.84 + 0.2 * rim - 0.42 * dark + 0.2 * arc, 0, 1)
	local alpha = 0.13 - 0.08 * thin + 0.62 * rim + 0.2 * dark + 0.4 * arc
	c, alpha = c + (1 - c) * clamp(shine + small, 0, 1), clamp(alpha + shine * 0.95 + small, 0, 0.97)
	-- the colours on soap
	local wave = d * d * (8 + 5 * thin) + sin(x * 3.1 + kind) * 1.1 + y * 2.3
	local tint = (0.05 + 0.13 * thin) * clamp(d * 1.5 - 0.35, 0, 1) * (1 - shine)
	return clamp(c + tint * sin(wave), 0, 1), clamp(c + tint * sin(wave + 2.1) * 0.8, 0, 1), clamp(c + tint * sin(wave + 4.2), 0, 1), alpha * soft
end
-- two that have grown together: the wall between them is flat
local function Pair(x, y)
	local ax, ay, bx, by = (x + 0.3) / 0.64, (y - 0.12) / 0.64, (x - 0.42) / 0.5, (y + 0.2) / 0.5
	local da, db = ax * ax + ay * ay, bx * bx + by * by
	if da > 1 and db > 1 then return 1, 1, 1, 0 end
	local first = (1 - da) * 0.41 > (1 - db) * 0.25
	local r, g, b, a = Single(first and ax or bx, first and ay or by, 0.1, first and 0 or 1)
	if da < 1 and db < 1 then a = max(a, 0.6 * clamp(1 - math.abs((1 - da) * 0.41 - (1 - db) * 0.25) / 0.035, 0, 1)) end
	return r, g, b, a
end
-- the spit the bubbles stand in
local function Film(x, y)
	local d = math.sqrt(x * x + y * y)
	if d >= 1 then return 1, 1, 1, 0 end
	local lump = sin(x * 7.3 + sin(y * 5.1) * 1.4) * sin(y * 6.7 + sin(x * 4.3) * 1.7)
	local fade = 1 - d * d
	local shine = clamp(lump * 2.4 - 1.75, 0, 1)
	local c = 0.9 + 0.1 * shine
	return c, c, c, fade * fade * (0.46 + 0.1 * lump + 0.2 * shine)
end
local function Shadow(x, y)
	local d = min(math.sqrt(x * x + y * y), 1)
	return 0, 0, 0, (1 - d * d) ^ 2
end

-- where on the sheet, how big, and what: small ones have a small picture, or they would flicker
local C = {}
local todo, uv = {}, {}
local function Cell(x, y, size, f, a, b)
	local i = #todo + 1
	todo[i] = { x, y, size, f, a, b }
	uv[i] = { (x + 0.5) / SHEET, (y + 0.5) / SHEET, (x + size - 0.5) / SHEET, (y + size - 0.5) / SHEET }
	return i
end
C.froth = { Cell(0, 0, 128, Froth, 1), Cell(128, 0, 128, Froth, 2), Cell(256, 0, 128, Froth, 3), Cell(384, 0, 128, Froth, 4) }
C.one = { Cell(0, 128, 128, Single, 0, 0), Cell(128, 128, 128, Single, 0.25, 1), Cell(256, 128, 128, Pair) }
C.big = Cell(0, 256, 256, Single, 1, 0)
C.film, C.shadow = Cell(256, 256, 128, Film), Cell(384, 256, 128, Shadow)
C.tiny = { Cell(256, 384, 32, Single, 0, 0), Cell(288, 384, 32, Single, 0.2, 1) }
C.far = { Cell(320, 384, 40, Froth, 1), Cell(384, 384, 40, Froth, 3) }
local clumps
local cellAt, rowAt = 1, 0
local function PaintSome()
	clumps = clumps or { Clump(1.3, 70), Clump(4.9, 85), Clump(7.7, 62), Clump(2.6, 78) }
	-- (the first time there is a menu or the welcome screen in front of it: quicker then)
	local lp = LocalPlayer()
	local hurry = not ready and (not IsValid(lp) or not lp:Alive() or vgui.CursorVisible())
	local stop = SysTime() + (hurry and 0.012 or 0.003)
	render.PushRenderTarget(sheet)
	if not ready and cellAt == 1 and rowAt == 0 then render.Clear(255, 255, 255, 0) end
	cam.Start2D()
	render.OverrideBlend(true, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD, BLEND_ONE, BLEND_ZERO, BLENDFUNC_ADD)
	render.OverrideAlphaWriteEnable(true, true)
	repeat
		local cell = todo[cellAt]
		local size, f, a = cell[3], cell[4], cell[5]
		if f == Froth then
			-- only the bubbles this row of the picture goes through: the others can't be seen in it
			local y, near = (rowAt + 0.5) / size * 2 - 1, {}
			for _, c in ipairs(clumps[a]) do
				if math.abs(y - c[2]) < c[3] + 1 / size then near[#near + 1] = c end
			end
			a = near
		end
		-- (several looks at every point, or the thin lines come out as steps)
		local fine = size < 64 and 4 or 2
		for px = 0, size - 1 do
			local r, g, b, s = 0, 0, 0, 0
			for i = 1, fine do for j = 1, fine do
				local r1, g1, b1, s1 = f((px + (i - 0.5) / fine) / size * 2 - 1, (rowAt + (j - 0.5) / fine) / size * 2 - 1, a, cell[6])
				r, g, b, s = r + r1 * s1, g + g1 * s1, b + b1 * s1, s + s1
			end end
			if s > 0.001 then surface.SetDrawColor(255 * r / s, 255 * g / s, 255 * b / s, 255 * s / (fine * fine))
			elseif f == Shadow then surface.SetDrawColor(0, 0, 0, 0)
			else surface.SetDrawColor(235, 235, 235, 0) end -- (white all round, or the edges would come out dark)
			surface.DrawRect(cell[1] + px, cell[2] + rowAt, 1, 1)
		end
		rowAt = rowAt + 1
		if rowAt >= size then cellAt, rowAt = cellAt + 1, 0 end
	until cellAt > #todo or SysTime() > stop
	render.OverrideAlphaWriteEnable(false)
	render.OverrideBlend(false)
	cam.End2D()
	render.PopRenderTarget()
	if cellAt > #todo then ready, painting, cellAt, rowAt, paintedAt = true, false, 1, 0, SysTime() end
end
hook.Add("PostRender", "hg_foam_paint", function() if painting then PaintSome() end end)
-- (a new window size can wipe it)
hook.Add("OnScreenSizeChanged", "hg_foam_paint", function() painting, ready, cellAt, rowAt = true, false, 1, 0 end)

-- One bubble. i: which run it is on (0: between the lips), d: how far down it, lat: beside it,
-- r: how big it gets, life: until it bursts. The clumps are the body of the foam, they last
-- longer and only shrink away
local CLUMP, BUBBLE, BIG = 1, 2, 3
local function Fill(st, b, clump, anywhere)
	local lips = random() < (clump and 0.38 or 0.42) + 0.25 * (st.talk or 0)
	local long = min(st.len, STEPS * STEP)
	b.kind, b.age = clump and CLUMP or BUBBLE, 0
	b.turn, b.spin = rand(0, 6.28), rand(-0.25, 0.25)
	b.wob, b.wobr = rand(0, 6.28), rand(2.5, 6)
	b.h = rand(0, 1)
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
	if clump then
		b.r, b.life = rand(0.24, 0.42) * (lips and 1.05 or 1 - 0.09 * b.d), rand(2.2, 5)
		b.cell, b.small = C.froth[random(4)], C.far[random(2)]
	else
		-- many small ones and a few big ones
		b.r, b.life = 0.035 + 0.2 * rand(0, 1) ^ 2.7, rand(0.5, 2.8)
		b.cell, b.small = b.r > 0.1 and random() < 0.25 and C.one[3] or C.one[random(2)], C.tiny[random(2)]
	end
	return b
end

local touch = {}
local function Live(st, dt, close, more)
	local list = st.bub
	local k, talk = st.k, st.talk or 0
	-- (nobody breathes into it any more: it hardly moves. Talking through it stirs all of it up)
	local go = st.dead and dt * 0.12 or dt
	local stir = go * (1 + 1.1 * talk)
	-- (a whole room full of it shares them)
	local many = max(1 / (1 + 0.35 * max(table.Count(on) - 2, 0)), 0.3)
	local wantC, wantB = math.floor((close and 50 or 24) * min(k * 1.15, 1) * many), math.floor((close and 120 or 16) * k * many * (1 + 0.35 * talk))
	local c, n, t = 0, 0, 0
	for i = #list, 1, -1 do
		local b = list[i]
		b.age = b.age + (b.kind == BUBBLE and stir or go)
		b.turn = b.turn + b.spin * go
		-- pushed on by what wells up behind it, slower the further down it is
		if b.i > 0 then b.d = b.d + go * (more and 0.42 + 0.2 * talk or 0.2) * (b.kind == CLUMP and 0.5 or 1) * max(1 - b.d / max(st.len, 0.3), 0.12) end
		if b.age > b.life + (b.kind == CLUMP and 0.6 or 0.1) then
			if b.kind == BIG then
				-- it bursts into small ones, and spits
				for _ = 1, 7 do
					local s = Fill(st, {}, false)
					s.i, s.d, s.lat, s.up = 0, 0, clamp(b.lat + rand(-0.4, 0.4), -1, 1), b.up + rand(-0.25, 0.2)
					list[#list + 1] = s
				end
				if b.at then st.burst = b.at end
				b.kind = BUBBLE
			end
			local clump = b.kind == CLUMP
			if clump and c < wantC or not clump and n < wantB then Fill(st, b, clump)
			else table.remove(list, i) continue end
		end
		if b.kind == CLUMP then c = c + 1 else
			n = n + 1
			if close and b.r > 0.085 then t = t + 1 touch[t] = b end
		end
	end
	-- the bigger ones have no room for each other: one that swells shoves the rest aside
	for i = 1, t do
		local a = touch[i]
		for j = i + 1, t do
			local b = touch[j]
			if a.i ~= b.i then continue end
			local lips = a.i == 0
			local x, y = a.lat - b.lat, lips and a.up - b.up or a.d - b.d
			local need = ((a.size or 0) + (b.size or 0)) * 0.86
			local far = x * x + y * y
			if far < need * need and far > 0.0001 then
				far = math.sqrt(far)
				local push = (need - far) / far * min(dt * 5, 0.5)
				local wa = b.r / (a.r + b.r)
				local wb = 1 - wa
				a.lat, b.lat = clamp(a.lat + x * push * wa, -1, 1), clamp(b.lat - x * push * wb, -1, 1)
				if lips then a.up, b.up = clamp(a.up + y * push * wa, -0.65, 0.42), clamp(b.up - y * push * wb, -0.65, 0.42)
				else a.d, b.d = max(a.d + y * push * wa, 0), max(b.d - y * push * wb, 0) end
			end
		end
	end
	for i = t + 1, #touch do touch[i] = nil end
	-- it does not come all at once
	st.owe = min((st.owe or 0) + stir * (close and 90 or 40), 12)
	while st.owe >= 1 and (c < wantC or n < wantB) do
		st.owe = st.owe - 1
		local clump = c < wantC and (n >= wantB or c * 2.2 < n)
		list[#list + 1] = Fill(st, {}, clump, true)
		if clump then c = c + 1 else n = n + 1 end
	end
	-- a breath through all of it blows up a big one between the lips; words blow more of them, smaller
	if more and close and k > 0.35 then
		st.blow = (st.blow or st.at + rand(1, 2.5)) - go * 2.2 * talk
		if st.at > st.blow then
			st.blow = st.at + rand(2.2, 5)
			local b = Fill(st, {}, false)
			b.kind, b.cell, b.small, b.i, b.d, b.lat, b.up = BIG, C.big, C.big, 0, 0, rand(-0.45, 0.45), rand(-0.02, 0.2)
			b.r, b.life = rand(0.4, 0.72) * (1 - 0.3 * talk), rand(0.9, 1.7) * (1 - 0.35 * talk)
			list[#list + 1] = b
		end
	end
end

-- how much is being said through it: the microphone, or a line of theirs (hg_pain_face_cl.lua)
local function Talk(ply, now)
	if not ply:Alive() or ply.organism and ply.organism.otrub then return 0 end
	local much = 0
	if ply:IsSpeaking() then
		local vol = ply:VoiceVolume()
		much = vol > 0 and clamp(0.25 + vol * 3, 0, 1) or 0.5
	end
	if now - (ply.hgVoicedAt or -1) < 0.15 then much = max(much, clamp((ply.hgVoiced or 0) * 1.3, 0, 1)) end
	return much
end

local V = Vector()
-- one picture: its middle, half of it to the right, half of it up. Lit from above
local function Quad(x, y, z, ax, ay, az, bx, by, bz, cell, r, g, b, a, grade)
	local t = uv[cell]
	local p, q = (az + bz) * grade, (bz - az) * grade
	local s = 1 + q
	V:SetUnpacked(x - ax + bx, y - ay + by, z - az + bz) mesh.Position(V) mesh.TexCoord(0, t[1], t[2]) mesh.Color(min(r * s, 255), min(g * s, 255), min(b * s, 255), a) mesh.AdvanceVertex()
	s = 1 + p
	V:SetUnpacked(x + ax + bx, y + ay + by, z + az + bz) mesh.Position(V) mesh.TexCoord(0, t[3], t[2]) mesh.Color(min(r * s, 255), min(g * s, 255), min(b * s, 255), a) mesh.AdvanceVertex()
	s = 1 - q
	V:SetUnpacked(x + ax - bx, y + ay - by, z + az - bz) mesh.Position(V) mesh.TexCoord(0, t[3], t[4]) mesh.Color(min(r * s, 255), min(g * s, 255), min(b * s, 255), a) mesh.AdvanceVertex()
	s = 1 - p
	V:SetUnpacked(x - ax - bx, y - ay - by, z - az - bz) mesh.Position(V) mesh.TexCoord(0, t[1], t[4]) mesh.Color(min(r * s, 255), min(g * s, 255), min(b * s, 255), a) mesh.AdvanceVertex()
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

-- a big one that bursts throws a few specks
local function Spit(st, pos, lit)
	local em = ParticleEmitter(pos)
	if not em then return end
	for _ = 1, random(4, 7) do
		local p = em:Add(BLOB, pos)
		if p then
			local c = 240 * lit
			p:SetColor(c, c * (1 - 0.3 * st.pink), c * (0.97 - 0.28 * st.pink))
			p:SetVelocity(VectorRand() * rand(5, 16) + Vector(0, 0, 8))
			p:SetGravity(Vector(0, 0, -260))
			p:SetDieTime(rand(0.25, 0.5))
			p:SetStartAlpha(170) p:SetEndAlpha(0)
			local s = rand(0.03, 0.08)
			p:SetStartSize(s) p:SetEndSize(s * 0.6)
		end
	end
	em:Finish()
end

local order, ground = {}, {}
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
			-- (quick to start, and it settles after the last word)
			local say = more and Talk(ply, now) or 0
			st.talk = math.Approach(st.talk or 0, say, dt * (say > (st.talk or 0) and 9 or 2.2))
		end
		if body:IsDormant() or st.k <= 0.01 then continue end
		-- your own is never in your way, standing or on the floor: only the others see it
		if ply == LocalPlayer() then continue end
		local far = body:GetPos():DistToSqr(eye)
		if far > FAR or hg.HeadGone and hg.HeadGone(body, ply) then continue end
		local id = body:LookupBone(B .. "Head1")
		local m = id and hg.DrawnHead(body, id)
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
		local talk = st.talk or 0
		local breath = 1 + (0.05 * sin(now * 2.6 + st.seed) + 0.05 * talk * sin(now * 17 + st.seed)) * (st.dead and 0 or 1)
		local n = 0
		-- a drop gathers on the end of the string, and small ones hold on where it hangs from
		local hang, tipAt = low and close and clamp((now - st.drip + 1.5) / 1.5, 0, 1)
		if hang then
			local long = 3.4 * hang * hang * k
			local sway = Vector(sin(now * 2.1 + st.seed), cos(now * 1.7), 0) * (0.05 * long)
			tipAt = low - UP * long + sway
			st.hang = st.hang or { { kind = CLUMP, cell = C.froth[2], small = C.far[1], turn = 1 }, { kind = BUBBLE, cell = C.one[1], small = C.tiny[1] }, { kind = BUBBLE, cell = C.one[2], small = C.tiny[2] }, { kind = BUBBLE, cell = C.one[1], small = C.tiny[1] } }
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
				u, s = face.u + b.up - 0.1 * math.abs(b.lat) - (b.up < -0.05 and 0.13 * talk or 0), face.s + b.lat * 0.95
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
					local side = b.lat + 0.02 * (1 + talk) * sin(now * b.wobr + b.wob)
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
				size = size * (1 + ((b.kind == BIG and 0.035 or 0.06) + 0.07 * talk) * sin(now * b.wobr * (2.4 + 2 * talk) + b.wob))
				if left < 0 then size = size * (1 - left * 4) alpha = max(1 + left / 0.1, 0) ^ 1.5 end
			end
			n = n + 1
			b.size = size
			-- it stands out furthest in the middle of the mouth, in layers
			local thick = (b.i == 0 and 0.34 * (1 - 0.7 * b.lat * b.lat) or 0.2 * max(1 - b.d / 4, 0.2)) * min(k * 1.3, 1)
			local out = size * (b.kind == CLUMP and 0.22 or b.kind == BIG and 0.72 or 0.5) + thick * (b.kind == CLUMP and b.h * 0.8 or b.kind == BIG and 0.5 or 0.35 + 0.65 * b.h)
			local w = order[n]
			if not w then w = { pos = Vector() } order[n] = w end
			f, u, s = f + nf * out, u + nu * out, s + ns * out
			w.pos:SetUnpacked(o.x + R.x * f + U.x * u + S.x * s, o.y + R.y * f + U.y * u + S.y * s, o.z + R.z * f + U.z * u + S.z * s)
			w.deep = (w.pos - eye):Dot(vf)
			w.size, w.alpha, w.b = size, alpha, b
			-- further from the light where the others lie on top
			w.dim = 0.84 + 0.16 * b.h
			if b.kind == BIG then b.at = b.at or Vector() b.at:Set(w.pos) end
		end
		for i = n + 1, #order do order[i] = nil end
		if n > 0 and ready then
			table.sort(order, Deeper)
			-- under all of it, flat on the skin: its shadow, and the spit it stands in
			local g = 0
			local function Under(f, u, s, nf, nu, ns, size, solid)
				g = g + 1
				local w = ground[g] or {}
				ground[g] = w
				w[1], w[2], w[3], w[4], w[5], w[6], w[7], w[8] = f, u, s, nf, nu, ns, size, solid
			end
			if close then
				for i = -2, 2 do
					local u, s = face.u - 0.1 - 0.03 * i * i, face.s + i * 0.4
					local f = Height(face, u, s)
					if f then
						local nf, nu, ns = Out(face, u, s, f)
						Under(f, u, s, nf, nu, ns, 0.55 + 0.03 * sin(now * 1.9 + i), 1)
					end
				end
				for i = 1, RUNS do
					local run = st.pts[i]
					for j = 1, run.n do
						local p = run[j]
						Under(p[1], p[2], p[3], p[4], p[5], p[6], 0.5 - 0.018 * j + 0.03 * sin(now * 1.6 + i + j), 0.62 - 0.3 * j / STEPS)
					end
				end
			end
			local at = o + R * (face.f0 or 5)
			local l = render.ComputeLighting(at, R) + render.ComputeDynamicLighting(at, R)
			local up = render.ComputeLighting(at, UP)
			local lr, lg, lb = clamp((l.x * 0.7 + up.x * 0.3) * 1.45 + 0.02, 0, 1), clamp((l.y * 0.7 + up.y * 0.3) * 1.45 + 0.02, 0, 1), clamp((l.z * 0.7 + up.z * 0.3) * 1.45 + 0.02, 0, 1)
			lr, lg, lb = lr * 255, lg * 255 * (1 - 0.34 * st.pink), lb * 250 * (1 - 0.32 * st.pink)
			render.SetMaterial(BUBBLES)
			mesh.Begin(MATERIAL_QUADS, n + g * 2)
			for pass = 1, 2 do
				for i = 1, g do
					local w = ground[i]
					local f, u, s, nf, nu, ns = w[1], w[2], w[3], w[4], w[5], w[6]
					-- (the shadow falls a little lower and further)
					local lift, size = pass == 1 and 0.05 or 0.09, w[7] * (pass == 1 and 1.25 or 1)
					local nx, ny, nz = R.x * nf + U.x * nu + S.x * ns, R.y * nf + U.y * nu + S.y * ns, R.z * nf + U.z * nu + S.z * ns
					local x, y, z = o.x + R.x * f + U.x * u + S.x * s + nx * lift, o.y + R.y * f + U.y * u + S.y * s + ny * lift, o.z + R.z * f + U.z * u + S.z * s + nz * lift - (pass == 1 and 0.1 or 0)
					local d = S.x * nx + S.y * ny + S.z * nz
					local ax, ay, az = S.x - nx * d, S.y - ny * d, S.z - nz * d
					local l = size / max(math.sqrt(ax * ax + ay * ay + az * az), 0.01)
					ax, ay, az = ax * l, ay * l, az * l
					local bx, by, bz = ny * az - nz * ay, nz * ax - nx * az, nx * ay - ny * ax
					local solid = w[8] * min(k * 1.4, 1)
					if pass == 1 then Quad(x, y, z, ax, ay, az, bx, by, bz, C.shadow, 255, 255, 255, 85 * solid, 0)
					else Quad(x, y, z, ax, ay, az, bx, by, bz, C.film, lr, lg, lb, 190 * solid, 0) end
				end
			end
			-- how many points of the screen one unit is, about, for which picture to take
			local points = ScrH() * 0.9 / max(math.sqrt(far), 8)
			for i = 1, n do
				local w = order[i]
				local b, size, at = w.b, w.size, w.pos
				-- (the light stays on the same side of a single bubble, only the clumps turn)
				local turn = b.kind == CLUMP and b.turn or 0
				local c, s = cos(turn) * size, sin(turn) * size
				Quad(at.x, at.y, at.z,
					vr.x * c + vu.x * s, vr.y * c + vu.y * s, vr.z * c + vu.z * s,
					vu.x * c - vr.x * s, vu.y * c - vr.y * s, vu.z * c - vr.z * s,
					size * points < 14 and b.small or b.cell, lr * w.dim, lg * w.dim, lb * w.dim, 255 * w.alpha, 0.12 / max(size, 0.02))
			end
			mesh.End()
			if st.burst then st.spit, st.burst = { st.burst, max(lr, lg, lb) / 255 }, nil end
		end
		-- a string of it from the lowest one, longer and longer until it lets go
		if low and close then
			local born = st.drip - 1.5
			local u = clamp((now - born) / 1.5, 0, 1)
			local l = render.ComputeLighting(low, UP) + render.ComputeDynamicLighting(low, UP)
			local lit = clamp((l.x + l.y + l.z) / 3 * 1.5 + 0.08, 0.1, 1)
			local long = 3.4 * u * u * k
			local sway = Vector(sin(now * 2.1 + st.seed), cos(now * 1.7), 0) * (0.05 * long)
			local c = Color(232 * lit, 232 * lit * (1 - 0.3 * st.pink), 226 * lit * (1 - 0.28 * st.pink), 85)
			local core = Color(c.r, c.g, c.b, 170)
			render.SetMaterial(THREAD)
			render.StartBeam(3)
			render.AddBeam(low, 0.11, 0, c)
			render.AddBeam(low - UP * (long * 0.6) + sway * 0.5, 0.035, 0.5, c)
			render.AddBeam(low - UP * long + sway, 0.05, 1, c)
			render.EndBeam()
			-- (clear at the sides, bright down the middle)
			render.StartBeam(3)
			render.AddBeam(low, 0.045, 0, core)
			render.AddBeam(low - UP * (long * 0.6) + sway * 0.5, 0.014, 0.5, core)
			render.AddBeam(low - UP * long + sway, 0.022, 1, core)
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
		local s = st.spit
		if s then
			st.spit = nil
			Spit(st, s[1], s[2])
		end
	end
end)