-- The screen of a Fractured round goes to pieces: cracks that stay and spread, torn pictures,
-- frames that hang, things that lose their textures, errors about you. How bad it is comes
-- from hg.FracDecay (autorun/sh_frac_decay.lua).
--
-- A crack is worked out once, when it appears, and kept as a finished mesh: after that all of
-- them together are a few dozen draw calls and no work for Lua.
--
-- hg_frac_cracks   0 none, 1 cracks, 2 cracks that also bend the picture behind them
-- hg_frac_glitches 0 off, 1 on
if SERVER then return end
hg = hg or {}

local cvCracks = CreateClientConVar("hg_frac_cracks", "2", true, false, "Cracks on the screen in Homicide Fractured: 0 off, 1 on, 2 with refraction", 0, 2)
local cvGlitch = CreateClientConVar("hg_frac_glitches", "1", true, false, "Torn and hanging pictures and errors in Homicide Fractured", 0, 1)

local rand, random, sin, cos, min, max, abs, clamp, pi = math.Rand, math.random, math.sin, math.cos, math.min, math.max, math.abs, math.Clamp, math.pi

local lineMat = CreateMaterial("FracCrackLine2", "UnlitGeneric", { ["$basetexture"] = "vgui/white", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$nocull"] = 1, ["$ignorez"] = 1 })
local bendMat = CreateMaterial("FracCrackBend2", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$vertexcolor"] = 1, ["$nocull"] = 1, ["$ignorez"] = 1 })

---------------------------------------------------------------------------
-- one place where the glass was hit
---------------------------------------------------------------------------
local RINGS = 5 -- it runs outwards in this many steps

local function V(t, x, y, a, c, u, v) t[#t + 1] = { pos = Vector(x, y, 0), color = Color(c, c, c, a), u = u or 0, v = v or 0 } end
-- a soft line: clear at both edges, a in the middle
local function Strip(t, ax, ay, bx, by, wa, wb, a1, a2, c)
	local dx, dy = bx - ax, by - ay
	local len = math.sqrt(dx * dx + dy * dy)
	if len < 0.4 then return end
	local nx, ny = -dy / len, dx / len
	for s = -1, 1, 2 do
		local x1, y1, x2, y2 = ax + nx * wa * s, ay + ny * wa * s, bx + nx * wb * s, by + ny * wb * s
		V(t, ax, ay, a1, c) V(t, bx, by, a2, c) V(t, x2, y2, 0, c)
		V(t, ax, ay, a1, c) V(t, x2, y2, 0, c) V(t, x1, y1, 0, c)
	end
end

local function Impact(x, y, size)
	local h = ScrH()
	local u = h / 1080
	local parts, spokes = {}, {}
	for i = 1, RINGS do parts[i] = {} end
	local function Seg(ax, ay, bx, by, d1, d2, w, a)
		local t = parts[clamp(math.ceil(d1 / size * RINGS), 1, RINGS)]
		local w1, w2 = w * max(1 - d1 / size * 0.75, 0.25), w * max(1 - d2 / size * 0.75, 0.25)
		local a1, a2 = a * clamp(1.25 - d1 / size, 0, 1), a * clamp(1.25 - d2 / size, 0, 1)
		-- the dark of the gap, the light on one edge of it
		Strip(t, ax, ay, bx, by, w1 * 2.6 * u, w2 * 2.6 * u, 150 * a1, 150 * a2, 6)
		local o = w1 * 0.55 * u
		Strip(t, ax + o, ay - o, bx + o, by - o, max(w1 * 0.8 * u, 0.9), max(w2 * 0.8 * u, 0.9), 215 * a1, 215 * a2, 236)
	end
	-- a crack that kinks its way outwards and throws off smaller ones
	local function Run(px, py, ang, d, len, w, a, depth)
		local pts, turn = { { px, py, d } }, 0
		local gone, step = 0, h * 0.022
		while gone < len do
			local l = step * rand(0.5, 1.5)
			turn = turn * 0.6 + rand(-0.17, 0.17)
			local aa = ang + turn
			local nx, ny = px + cos(aa) * l, py + sin(aa) * l
			Seg(px, py, nx, ny, d, d + l, w, a)
			px, py, d, gone = nx, ny, d + l, gone + l
			pts[#pts + 1] = { px, py, d }
			if depth > 0 and gone > len * 0.12 and random() < 0.17 then
				Run(px, py, ang + (random(2) == 1 and 1 or -1) * rand(0.35, 0.95), d, (len - gone) * rand(0.2, 0.6), w * 0.62, a * 0.8, depth - 1)
			end
		end
		return pts
	end
	local n, base = random(8, 12), rand(0, pi * 2)
	for i = 1, n do
		local a = base + (i - 1) / n * pi * 2 + rand(-0.24, 0.24)
		spokes[i] = Run(x + cos(a) * 3 * u, y + sin(a) * 3 * u, a, 0, size * rand(0.4, 1.1), rand(1, 1.7), rand(0.75, 1), 2)
		spokes[i].a = a
	end
	local function At(s, d)
		for k = 2, #s do if s[k][3] >= d then return s[k][1], s[k][2] end end
	end
	-- broken rings between them, and the pieces they cut out
	local cells = {}
	local last
	for r, f in ipairs({ 0.05, 0.13, 0.25, 0.42 }) do
		local here = {}
		for i = 1, n do local px, py = At(spokes[i], size * f * rand(0.85, 1.15)) here[i] = px and { px, py } or false end
		for i = 1, n do
			local p, q = here[i], here[i % n + 1]
			if p and q then
				if random() < 0.92 - r * 0.17 then
					local mx, my = (p[1] + q[1]) / 2 + rand(-6, 6) * u, (p[2] + q[2]) / 2 + rand(-6, 6) * u
					Seg(p[1], p[2], mx, my, size * f, size * f, 1, 0.75)
					Seg(mx, my, q[1], q[2], size * f, size * f, 1, 0.75)
				end
				local a, b = last and last[i], last and last[i % n + 1]
				if r == 1 then cells[#cells + 1] = { { x, y }, p, q } elseif a and b then cells[#cells + 1] = { a, p, q, b } end
			end
		end
		last = here
	end
	-- crushed where it was hit
	for _ = 1, 26 do
		local a, r1 = rand(0, pi * 2), rand(0, 9) * u
		local r2 = r1 + rand(4, 20) * u
		Seg(x + cos(a) * r1, y + sin(a) * r1, x + cos(a + rand(-0.4, 0.4)) * r2, y + sin(a) * r2, 0, 1, rand(0.6, 1.3), 1)
	end
	local out = { x = x, y = y, at = RealTime(), lines = {} }
	for i = 1, RINGS do
		if #parts[i] > 0 then
			local m = Mesh(lineMat)
			m:BuildFromTriangles(parts[i])
			out.lines[i] = m
		end
	end
	-- every piece shows the picture from a little beside where it is
	local w, bend = ScrW(), {}
	for _, c in ipairs(cells) do
		local cx, cy = 0, 0
		for _, p in ipairs(c) do cx, cy = cx + p[1] / #c, cy + p[2] / #c end
		local dx, dy = cx - x, cy - y
		local l = max(math.sqrt(dx * dx + dy * dy), 1)
		local by = rand(0.003, 0.012) * h
		local ox, oy, lit = dx / l * by + rand(-3, 3) * u, dy / l * by + rand(-3, 3) * u, rand(214, 255)
		for k = 2, #c - 1 do
			for _, p in ipairs({ c[1], c[k], c[k + 1] }) do V(bend, p[1], p[2], 255, lit, clamp((p[1] + ox) / w, 0, 1), clamp((p[2] + oy) / h, 0, 1)) end
		end
	end
	if #bend > 0 then out.bend = Mesh(bendMat) out.bend:BuildFromTriangles(bend) end
	return out
end

---------------------------------------------------------------------------
-- when and where
---------------------------------------------------------------------------
-- decay, x, y, how far it reaches. The corners first, the middle last
local PLACES = { { 0.05, 0.05, 0.9, 0.34 }, { 0.14, 0.96, 0.08, 0.42 }, { 0.24, 0.93, 0.95, 0.46 }, { 0.34, 0.03, 0.12, 0.55 }, { 0.45, 0.01, 0.5, 0.6 },
	{ 0.55, 0.6, 0.02, 0.66 }, { 0.65, 0.99, 0.46, 0.76 }, { 0.75, 0.36, 0.98, 0.8 }, { 0.84, 0.27, 0.3, 0.86 }, { 0.93, 0.72, 0.66, 1 } }
local hits, shown, nextHit = {}, -1, 0

local function Clear()
	for _, c in ipairs(hits) do
		for _, m in pairs(c.lines) do m:Destroy() end
		if c.bend then c.bend:Destroy() end
	end
	hits, nextHit = {}, 0
end
hook.Add("OnScreenSizeChanged", "FracDecay", Clear)

local decay, alive = 0, false
local G -- the glitch that runs

function hg.FracGlitch(k, len)
	if not cvGlitch:GetBool() then return end
	G = { at = RealTime(), len = len or 0.25, k = clamp(k or 0.6, 0, 1), seed = random(9999), hold = random() < 0.5 }
end

local function Crack(silent)
	local p = PLACES[#hits + 1]
	local flip = shown % 2 >= 1
	local x, y = p[2] + rand(-0.03, 0.03), p[3] + rand(-0.04, 0.04)
	if flip then x = 1 - x end
	hits[#hits + 1] = Impact(x * ScrW(), y * ScrH(), p[4] * ScrH())
	if silent then hits[#hits].at = 0 return end
	surface.PlaySound("physics/glass/glass_impact_bullet" .. random(4) .. ".wav")
	if #hits > 3 then surface.PlaySound("physics/glass/glass_strain" .. random(4) .. ".wav") end
	if ViewPunch then ViewPunch(Angle(rand(-1.2, 0.4), rand(-1, 1), rand(-1.4, 1.4))) end
	hg.FracGlitch(0.35 + 0.05 * #hits, 0.16)
end

---------------------------------------------------------------------------
-- errors: about you, not about the game
---------------------------------------------------------------------------
local ERRORS = {
	{ 0, "[you] eyes.lua:2: attempt to index global 'world' (a nil value)" },
	{ 0, "[you] memory.lua:1987: attempt to concatenate field 'yesterday' (a nil value)" },
	{ 0, "[you] hands.lua:10: bad argument #1 to 'Hold' (Warmth expected, got nil)" },
	{ 0.1, "[street] sky.lua:0: colour out of range" },
	{ 0.2, "[you] face.lua:44: attempt to call method 'GetName' (a nil value)" },
	{ 0.3, "[them] people.lua:7: attempt to compare number with nobody" },
	{ 0.3, "WARNING: more people here than there are people" },
	{ 0.4, "[you] wake_up.lua:1: attempt to call global 'wake_up' (a nil value)" },
	{ 0.5, "[behind you] : no such file or directory" },
	{ 0.6, "[you] body.lua:206: stack overflow (bones)" },
	{ 0.7, "[you] self.lua:1: attempt to index 'self' (a nil value)" },
	{ 0.8, "[god] : timed out" },
	{ 0.85, "it is still running" },
}
local texts, nextText = {}, 0
local function Say(k)
	local pick = {}
	for _, e in ipairs(ERRORS) do if e[1] <= decay then pick[#pick + 1] = e[2] end end
	if #pick == 0 then return end
	local t = pick[random(#pick)]
	local many = random() < k * 0.5 and random(3, 4 + math.floor(9 * k)) or 1
	texts[#texts + 1] = { t = t, n = many, x = rand(0.02, 0.6), y = rand(0.08, 0.8), at = RealTime(), len = rand(1.2, 2.6), warn = t:sub(1, 1) ~= "[" }
end

---------------------------------------------------------------------------
-- things that lose their textures for a moment
---------------------------------------------------------------------------
local missing, lost, nextLost = nil, {}, 0
local function Lose()
	missing = missing or CreateMaterial("FracMissing1", "UnlitGeneric", { ["$basetexture"] = "fractured/nothing_here", ["$model"] = 1 })
	local eye, fwd, near = EyePos(), EyeAngles():Forward(), {}
	for _, e in ipairs(ents.FindInSphere(eye, 900)) do
		local c = e:GetClass()
		if (c == "prop_physics" or c == "prop_dynamic" or c == "prop_door_rotating" or c == "prop_ragdoll" or c == "prop_physics_multiplayer") and not lost[e] and not e:IsDormant() and e:GetMaterial() == ""
			and (e:WorldSpaceCenter() - eye):GetNormalized():Dot(fwd) > 0.5 then near[#near + 1] = e end
	end
	for _ = 1, min(#near, random(1, 1 + math.floor(4 * decay))) do
		local e = table.remove(near, random(#near))
		lost[e] = RealTime() + rand(0.12, 0.4 + 1.6 * decay)
		e:SetMaterial("!FracMissing1")
	end
	if next(lost) then surface.PlaySound("ambient/energy/spark" .. random(6) .. ".wav") end
end

---------------------------------------------------------------------------
local nextGlitch, last = 0, 0
hook.Add("Think", "FracDecay", function()
	local now = RealTime()
	for e, t in pairs(lost) do
		if not IsValid(e) then lost[e] = nil elseif now > t then e:SetMaterial("") lost[e] = nil end
	end
	if now - last < 0.05 then return end
	last = now
	local lp = LocalPlayer()
	decay = hg.FracDecay and hg.FracDecay() or 0
	alive = IsValid(lp) and lp:Alive()
	-- another round: whole again
	local begin = GetGlobalFloat("FracBegin", 0)
	if decay <= 0 or begin ~= shown and GetGlobalFloat("FracDecaySet", -1) < 0 then
		if #hits > 0 then Clear() end
		shown, texts = begin, {}
		if decay <= 0 then nextGlitch, nextText, nextLost = now + 5, now + 8, now + 12 return end
	end
	if cvCracks:GetInt() > 0 then
		local want = 0
		for i, p in ipairs(PLACES) do if decay >= p[1] then want = i end end
		if want < #hits then Clear() end
		if #hits < want and now > nextHit and alive then
			-- (somebody who came back to life finds the glass as it is)
			Crack(want - #hits > 2)
			nextHit = now + 0.25
		end
	elseif #hits > 0 then Clear() end
	if not alive or not cvGlitch:GetBool() then return end
	if now > nextGlitch then
		nextGlitch = now + Lerp(decay, rand(14, 30), rand(1.6, 6))
		hg.FracGlitch(rand(0.2, 0.45 + 0.55 * decay), rand(0.08, 0.14 + 0.36 * decay))
		if random() < 0.55 then surface.PlaySound("ambient/energy/spark" .. random(6) .. ".wav") end
	end
	if now > nextText and decay > 0.08 then
		nextText = now + Lerp(decay, rand(20, 40), rand(3, 9))
		Say(decay)
	end
	if now > nextLost and decay > 0.15 then
		nextLost = now + Lerp(decay, rand(20, 40), rand(4, 11))
		Lose()
	end
end)

---------------------------------------------------------------------------
-- drawing
---------------------------------------------------------------------------
local held, heldMat
local function Hold()
	local w, h = ScrW(), ScrH()
	if not held or held:Width() ~= w or held:Height() ~= h then
		held = GetRenderTarget("frac_held_" .. w .. "x" .. h, w, h)
		heldMat = CreateMaterial("FracHeld_" .. w .. "x" .. h, "UnlitGeneric", { ["$basetexture"] = held:GetName(), ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$ignorez"] = 1 })
	end
	render.CopyRenderTargetToTexture(held)
end
local function Hash(a, b) return (sin(a * 12.9898 + b * 78.233) * 43758.5453) % 1 end

local grade = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_brightness"] = 0, ["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1,
	["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }

hook.Add("RenderScreenspaceEffects", "FracDecay", function()
	if decay <= 0 or not alive then return end
	local now, w, h = RealTime(), ScrW(), ScrH()
	-- the colours leave slowly; what is left is cold and hard
	grade["$pp_colour_colour"] = 1 - 0.42 * decay
	grade["$pp_colour_contrast"] = 1 + 0.13 * decay
	grade["$pp_colour_brightness"] = -0.028 * decay
	grade["$pp_colour_addb"] = 0.006 * decay
	DrawColorModify(grade)

	if cvCracks:GetInt() > 1 and #hits > 0 then
		render.UpdateScreenEffectTexture()
		cam.Start2D()
		render.SetMaterial(bendMat)
		for _, c in ipairs(hits) do if c.bend and now - c.at > 0.12 then c.bend:Draw() end end
		cam.End2D()
	end

	if G then
		local t = now - G.at
		if t > G.len then G = nil return end
		if not G.got then G.got = true Hold() end
		local step = math.floor(now * 22) + G.seed
		cam.Start2D()
		surface.SetMaterial(heldMat)
		-- a frame that hangs
		if G.hold and G.k > 0.5 then surface.SetDrawColor(255, 255, 255) surface.DrawTexturedRect(0, 0, w, h) end
		-- bands of it slide away, some of them in the wrong colour
		for i = 1, math.floor(2 + 13 * G.k) do
			local y, bh = Hash(step, i) * h, (0.006 + 0.09 * Hash(step, i + 40) ^ 2) * h
			local by = (Hash(step, i + 80) - 0.5) * 0.24 * G.k * w
			local c = Hash(step, i + 120)
			surface.SetDrawColor(c < 0.2 and 120 or 255, c > 0.2 and c < 0.36 and 130 or 255, c > 0.36 and c < 0.5 and 120 or 255, 255)
			surface.DrawTexturedRectUV(by, y, w, bh, 0, y / h, 1, (y + bh) / h)
		end
		-- blocks from somewhere else
		for i = 1, math.floor(9 * G.k * G.k) do
			local s = (0.02 + 0.07 * Hash(step, i + 200)) * h
			local x, y, u, v = Hash(step, i + 240) * w, Hash(step, i + 280) * h, Hash(step, i + 320) * 0.9, Hash(step, i + 360) * 0.9
			surface.SetDrawColor(255, 255, 255)
			surface.DrawTexturedRectUV(x, y, s * 2.4, s, u, v, u + s * 2.4 / w, v + s / h)
		end
		cam.End2D()
	end
end)

hook.Add("PostDrawHUD", "FracDecay", function()
	if decay <= 0 or not alive or #hits == 0 and #texts == 0 then return end
	local now = RealTime()
	cam.Start2D()
	if #hits > 0 then
		render.SetMaterial(lineMat)
		for _, c in ipairs(hits) do
			-- it does not appear, it runs
			local out = (now - c.at) / 0.045
			for i, m in pairs(c.lines) do if i <= out then m:Draw() end end
		end
	end
	for i = #texts, 1, -1 do
		local e = texts[i]
		local t = now - e.at
		if t > e.len then
			table.remove(texts, i)
		elseif Hash(math.floor(now * 16), i) > 0.06 then
			local x, y = e.x * ScrW(), e.y * ScrH()
			for k = 1, min(e.n, 1 + math.floor(t * 26)) do
				local jx = Hash(math.floor(now * 12), i + k) < 0.05 and rand(-14, 14) or 0
				draw.SimpleText(e.t, "BudgetLabel", x + jx + 1, y + (k - 1) * 14 + 1, Color(0, 0, 0, 200))
				draw.SimpleText(e.t, "BudgetLabel", x + jx, y + (k - 1) * 14, e.warn and Color(255, 222, 102) or Color(255, 92, 84))
			end
		end
	end
	cam.End2D()
end)