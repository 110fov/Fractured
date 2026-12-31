-- What is left on a face that threw up: it runs down over the lips and the chin, and strings of it
-- hang from the mouth, swing with the head, get longer and thinner and tear off (sh_puke.lua starts
-- it, blood that is coughed up does as well). The face itself is read by sh_foam.lua.
--   hg.MouthDrips(ply, kind, amount)   kind: hg.PUKE_FOOD, _BLOOD, _BILE, 3 = plain blood, 4 = spit
--   mouth_drips_test [kind] [amount]   on the one you look at
local cv = CreateClientConVar("hg_mouth_drips", "2", true, false, "Strings hanging from the mouth: 0 off, 1 near only, 2 everywhere", 0, 2)
hg.Foam = hg.Foam or {}
local F = hg.Foam
local clamp, max, min, rand, random, sin = math.Clamp, math.max, math.min, math.Rand, math.random, math.sin
local B, UP = "ValveBiped.Bip01_", Vector(0, 0, 1)
local BLOB = Material("fractured/puke/blob1")
local SLIME, WET = Material("fractured/puke/slime"), Material("fractured/puke/slime_wet")

-- thick, thin, how much you can see through it
local TONE = {
	[0] = { Color(150, 122, 66), Color(184, 166, 112), 205 },
	{ Color(96, 27, 16), Color(122, 40, 22), 235 },
	{ Color(160, 154, 82), Color(190, 186, 122), 180 },
	{ Color(84, 6, 6), Color(112, 10, 10), 240 },
	{ Color(205, 210, 212), Color(225, 230, 232), 95 },
}
local on = {}
hg.MouthDripsOn = on
local LIP = 0.28 -- (the mouth attachment sits under the lip, on the men a good deal)
local NODES, STEP, MAXRUN = 9, 0.3, 12

local function NewString(st, late)
	local side = rand(-0.7, 0.7)
	return { side = side, from = CurTime() + (late or 0), grow = rand(0.9, 2.6), long = (random(3) == 1 and rand(6, 11) or rand(2, 7)) * (0.5 + 0.5 * st.much), w = rand(0.07, 0.19), life = rand(2.2, 6.5), p = {}, tilt = rand(-0.12, 0.2), chin = random() < 0.3 }
end

function hg.MouthDrips(ply, kind, much)
	if cv:GetInt() < 1 or GetConVar("hg_mouth_drips_sv") and not GetConVar("hg_mouth_drips_sv"):GetBool() or not F or not F.Read or not IsValid(ply) or not TONE[kind] then return end
	local st = on[ply]
	if not st then
		st = { much = 0, str = {}, runs = {}, seed = rand(0, 90), wet = 0 }
		on[ply] = st
		for i = 1, 5 do
			local side = (i - 3) * 0.33 + rand(-0.1, 0.1)
			st.runs[i] = { side = side, long = rand(0.35, 1) * (math.abs(side) > 0.5 and 0.75 or 1), w = rand(0.2, 0.36), n = 0, len = 0, lumps = {} }
			for j = 1, 3 do st.runs[i].lumps[j] = { at = rand(0.05, 1), off = rand(-0.13, 0.13), size = rand(0.05, 0.12) } end
		end
	end
	st.kind, st.much, st.last = kind, max(st.much, much or 0.7), CurTime()
	st.wet = max(st.wet, st.much)
	st.lasts = (kind == 4 and 5 or 14 + 10 * st.much)
end

local function Masked(ply)
	local a = ply.armors or ply.GetNetVar and ply:GetNetVar("Armor", {})
	local face = istable(a) and a.face
	local d = face and hg.armor and hg.armor.face and hg.armor.face[face]
	return d and d.voice_change
end

-- down the face along whatever is down now
local function March(st, face, a, dt)
	local gf, gu, gs = -UP:Dot(a:Right()), -UP:Dot(a:Forward()), -UP:Dot(a:Up())
	local e = 1 - math.exp(-dt * 3.2)
	for i, run in ipairs(st.runs) do
		local u, s = face.u + st.lip - 0.05 * math.abs(run.side), face.s + run.side
		local f, n = F.Height(face, u, s), 0
		run.over = nil
		for j = 1, MAXRUN do
			if not f or (j - 1) * STEP > run.len then break end
			local nf, nu, ns = F.Out(face, u, s, f)
			local p = run[j]
			if not p then p = { f, u, s, nf, nu, ns } run[j] = p end
			p[1], p[2], p[3] = p[1] + (f - p[1]) * e, p[2] + (u - p[2]) * e, p[3] + (s - p[3]) * e
			p[4], p[5], p[6] = nf, nu, ns
			n = j
			local d = gf * nf + gu * nu + gs * ns
			if d > 0.8 then run.over = true break end
			local tf, tu, ts = gf - nf * d, gu - nu * d, gs - ns * d
			local l = math.sqrt(tf * tf + tu * tu + ts * ts)
			if l < 0.1 then break end
			local w = 0.26 * sin(st.seed + i * 2.7 + j * 1.1)
			u, s = u + (tu / l + w * ts / l) * STEP, s + (ts / l - w * tu / l) * STEP
			f = F.Height(face, u, s)
			if not f then run.over = true end
		end
		run.n = n
	end
end

local col, lit = Color(0, 0, 0), Vector()
local function Tint(c, a, k) col.r, col.g, col.b, col.a = min(c.r * lit.x * k, 255), min(c.g * lit.y * k, 255), min(c.b * lit.z * k, 255), a return col end

hook.Add("PostDrawTranslucentRenderables", "hg_mouth_drips", function(depth, sky, sky3)
	if depth or sky or sky3 or next(on) == nil then return end
	local now, eye, frame = CurTime(), EyePos(), FrameNumber()
	local far = cv:GetInt() < 2 and 260 or 750
	local dead
	for ply, st in pairs(on) do
		if not IsValid(ply) or cv:GetInt() < 1 then on[ply] = nil continue end
		local since = now - st.last
		if since > st.lasts or since < 0 then on[ply] = nil continue end
		local body = ply
		if ply:IsPlayer() then
			body = F.BodyOf(ply)
			if ply:Alive() then st.rag = body ~= ply and body or nil
			elseif not IsValid(body) then body = st.rag end
			-- whoever dies keeps what hangs there: from now on it belongs to the body that lies there,
			-- also when the player is somebody new
			if not ply:Alive() and IsValid(body) then
				dead = dead or {}
				dead[#dead + 1] = { ply, body, st }
			end
		end
		if not IsValid(body) or body:IsDormant() then continue end
		if ply == LocalPlayer() and (not hg.InOwnEyes or hg.InOwnEyes(ply)) then continue end
		local dist = body:GetPos():Distance(eye)
		if dist > far or hg.HeadGone and hg.HeadGone(body, ply) then continue end
		local name = body:GetModel()
		if st.name ~= name then st.name, st.face, st.lip = name, F.Read(name), string.find(string.lower(name), "/male_", 1, true) and 0.1 or LIP end
		local face = st.face
		if not face or not face.ok then continue end
		if (st.maskAt or 0) < now then st.maskAt, st.mask = now + 1, Masked(ply) end
		if st.mask then continue end
		local id = body:LookupBone(B .. "Head1")
		local m = id and hg.DrawnHead(body, id)
		if not m then continue end
		local o, a = m:GetTranslation(), m:GetAngles()
		local R, U, S = a:Right(), a:Forward(), a:Up()
		local tone = TONE[st.kind]
		local dry = clamp((st.lasts - since) / 4, 0, 1)
		if st.frame ~= frame then
			local dt = clamp(now - (st.at or now), 0, 0.05)
			st.frame, st.at = frame, now
			for _, run in ipairs(st.runs) do run.len = math.Approach(run.len, MAXRUN * STEP * run.long * st.much * (st.kind == 4 and 0.4 or 1), dt * 3.2) end
			March(st, face, a, dt)
			if (st.litAt or 0) < now then
				st.litAt = now + 0.15
				local at = o + R * 6
				local l = render.GetLightColor(at) + render.ComputeLighting(at, UP) + render.ComputeDynamicLighting(at, R)
				st.lit = Vector(clamp(l.x, 0.05, 1), clamp(l.y, 0.05, 1), clamp(l.z, 0.05, 1))
			end
			-- new strings as long as there is something to make them of
			local want = math.floor((2 + 5 * st.much) * clamp(1.15 - since / st.lasts, 0, 1) + 0.4)
			if #st.str < want and (st.strNext or 0) < now then st.strNext = now + rand(0.15, 0.7) st.str[#st.str + 1] = NewString(st) end
			local grav = UP * (-90 * dt * dt * 6)
			for i = #st.str, 1, -1 do
				local g = st.str[i]
				local age = now - g.from
				local f, u, s2
				local run = g.chin and st.runs[1 + i % 5]
				local tip = run and run.over and run[run.n]
				if tip then f, u, s2 = tip[1] + 0.04, tip[2], tip[3]
				else
					u, s2 = face.u + st.lip - 0.1 - 0.08 * math.abs(g.side), face.s + g.side
					f = (F.Height(face, u, s2) or 4.6) + 0.06
				end
				local root = o + R * f + U * u + S * s2
				local len = g.long * clamp(age / g.grow, 0.04, 1) + max(age - g.grow, 0) * 0.5
				local seg = len / (NODES - 1)
				if not g.p[1] or g.p[1]:DistToSqr(root) > 500 then for k = 1, NODES do g.p[k] = root - UP * (k * 0.02) g[k] = Vector(g.p[k]) end end
				g.p[1] = root
				for k = 2, NODES do
					local p, old = g.p[k], g[k]
					local v = (p - old) * 0.94
					g[k] = Vector(p)
					g.p[k] = p + v + grav + Vector(sin(now * 2.3 + g.side * 9 + k), sin(now * 1.9 + k), 0) * (0.004)
				end
				for _ = 1, 4 do for k = 2, NODES do
					local p, q = g.p[k - 1], g.p[k]
					local d = q - p
					local l = d:Length()
					if l > 0.0001 then
						local off = d * ((l - seg) / l)
						if k == 2 then g.p[k] = q - off else g.p[k - 1] = p + off * 0.5 g.p[k] = q - off * 0.5 end
					end
				end end
				-- (over the chin, not through it)
				for k = 2, NODES do
					local d = g.p[k] - o
					local u1, s1, f1 = d:Dot(U), d:Dot(S), d:Dot(R)
					local h = f1 > 0 and u1 > -4.4 and F.Height(face, u1, s1)
					if h and f1 < h + 0.07 and f1 > h - 2.4 then
						g.p[k] = g.p[k] + R * (h + 0.07 - f1)
						g[k] = Vector(g.p[k])
					end
				end
				g.age = age
				-- it tears: what hangs below falls
				if age > g.life or (g.p[1] - g.p[NODES]):Length() > len * 2 + 5 then
					if hg.PukeDrop and st.kind < 4 then
						local vel = (g.p[NODES] - g[NODES]) / max(dt, 0.005) * 0.5
						hg.PukeDrop({ kind = st.kind == 3 and 1 or st.kind, skip = { ply, body } }, g.p[NODES], vel, 0.3)
					end
					table.remove(st.str, i)
				end
			end
		end
		lit:Set(st.lit or Vector(0.5, 0.5, 0.5))
		local alpha = tone[3]
		-- on the skin
		local near = dist < 260
		local function P(p, out, side) return o + R * (p[1] + p[4] * out) + U * (p[2] + p[5] * out) + S * (p[3] + p[6] * out + (side or 0)) end
		for pass = 1, near and 2 or 1 do
			render.SetMaterial(pass == 1 and SLIME or WET)
			for ri, run in ipairs(st.runs) do
				if run.n < 2 then continue end
				local c = pass == 1 and Tint(tone[1]:Lerp(tone[2], (ri % 3) * 0.4), alpha * dry, 1) or Tint(color_white, 62 * dry, 1)
				render.StartBeam(run.n)
				for j = 1, run.n do
					local t = (j - 1) / max(run.n - 1, 1)
					-- wide at the lip, narrower on the way, a drop at the end of it
					local w = run.w * (1.35 - 0.8 * math.sqrt(t) + 0.75 * max(t - 0.75, 0) * 4) * (0.7 + 0.3 * st.much)
					render.AddBeam(P(run[j], pass == 1 and 0.05 or 0.075), w * (j == run.n and 0.5 or 1), j * 0.16 + ri * 0.37, c)
				end
				render.EndBeam()
			end
			-- along the lip itself
			render.StartBeam(5)
			for i = -2, 2 do
				local u, s = face.u + st.lip - 0.035 * i * i, face.s + i * 0.36
				local f = F.Height(face, u, s) or 4.6
				render.AddBeam(o + R * (f + 0.05) + U * u + S * s, (0.3 - 0.05 * i * i) * (0.6 + 0.4 * st.much), i * 0.2 + 0.5, pass == 1 and Tint(tone[1], alpha * dry, 1) or Tint(color_white, 55 * dry, 1))
			end
			render.EndBeam()
		end
		-- bits in it
		if near and st.kind < 2 then
			render.SetMaterial(BLOB)
			for _, run in ipairs(st.runs) do
				for _, c in ipairs(run.lumps) do
					local j = max(math.ceil(run.n * c.at), 1)
					if run[j] and j <= run.n then render.DrawSprite(P(run[j], 0.1, c.off), c.size * 1.7, c.size * 1.3, Tint(tone[1], 255 * dry, 0.62)) end
				end
			end
		end
		-- and what hangs off it
		for gi, g in ipairs(st.str) do
			if not g.p[NODES] or not g.age then continue end
			local stretch = clamp(1.25 - g.age / g.life, 0.3, 1)
			for pass = 1, near and 2 or 1 do
				render.SetMaterial(pass == 1 and SLIME or WET)
				render.StartBeam(NODES)
				for k = 1, NODES do
					local t = (k - 1) / (NODES - 1)
					-- wide where it comes from, a thread in the middle, heavy at the end
					local w = g.w * (0.8 + 2.4 * max(0.3 - t, 0) * 3 + 1.2 * max(t - 0.7, 0) * 3.3 * (1 - max(t - 0.84, 0) * 6)) * stretch * 1.5
					render.AddBeam(g.p[k], w, t * 0.8 + gi * 0.31, pass == 1 and Tint(tone[2], alpha, 1) or Tint(color_white, 70, 1))
				end
				render.EndBeam()
			end
		end
	end
	for _, d in ipairs(dead or {}) do
		local st = d[3]
		on[d[1]] = nil
		st.lasts = math.max(st.lasts, now - st.last + 45)
		if not on[d[2]] then on[d[2]] = st end
	end
end)
-- blood that is coughed or thrown up
hook.Add("OnNetVarSet", "hg_mouth_drips", function(index, key, var)
	if key ~= "vomiting" then return end
	local ply = Entity(index)
	timer.Simple(0.5, function() if IsValid(ply) and ply:IsPlayer() and not ply.hgPuke then hg.MouthDrips(ply, 3, 0.8) end end)
end)
hook.Add("EntityNetworkedVarChanged", "hg_mouth_drips", function(ent, name, _, new)
	if name == "hgMouthBlood" and isnumber(new) and math.abs(new - CurTime()) < 3 then hg.MouthDrips(ent, 3, 0.45) end
end)

concommand.Add("mouth_drips_test", function(ply, _, args)
	local e = ply:GetEyeTrace().Entity
	if not IsValid(e) or not e:IsPlayer() then e = ply end
	hg.MouthDrips(e, tonumber(args[1]) or 0, tonumber(args[2]) or 1)
end)