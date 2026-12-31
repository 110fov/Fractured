-- Several drugs at once. Each one by itself is where it always was (sv_opioid.lua, sh_frac_drugs.lua,
-- sh_alcohol.lua, sh_tzp.lua, cl_berserk.lua, cl_noradrenaline.lua); here is what they do to each other.
--
--   opioid + opioid          they add up. The strongest one says how soon it is too much
--   opioid + drink/ketamine  too much comes a good deal sooner, the legs go, bits of time are missing
--   opioid + a stimulant     the stimulant hides the overdose. When it wears off, all of it is there at once
--   stimulant + stimulant    the heart: racing, skipping, then a fit or worse. Drink and ketamine take some off
--   thebaine                 ketamine and drink calm the cramps, stimulants make them worse
--   ketamine + drink/TZP     out of the body sooner
--   drink + anything heavy   sick
-- (stimulants: the adrenaline needle, Fury-13, Fury-16, TZP and, a little, nicotine. The adrenaline
-- a fight gives them does not count)
--
-- On the screen every drug has a way of its own to move the picture and a colour. With more than one
-- of them it is a single picture that wanders from one to the next, never the same for long.
--
-- hg.DrugMix.Opioid(org, kind, much)    server: note that this much of it went in
-- drug_mix_test <drug> <0-1> [<drug> <0-1> ...] | off     only on your own screen:
--   opioid drink ketamine tzp thebaine adrenaline fury

hg = hg or {}
hg.DrugMix = hg.DrugMix or {}
local M = hg.DrugMix

local clamp, min, max, sin, cos, exp, floor, sqrt, pi = math.Clamp, math.min, math.max, math.sin, math.cos, math.exp, math.floor, math.sqrt, math.pi
local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

-- how far away ketamine has taken them: past 0.95 they are out of it. The rest helps
function M.Far(ply)
	local k = ply:GetNWFloat("hgKet", 0)
	if k < 0.4 then return k end
	return k * (1 + 0.3 * clamp(ply:GetNWFloat("hgBooze", 0) / 2.2, 0, 1) + 0.35 * clamp(ply:GetNWFloat("TZP", 0) / 8, 0, 1))
end

if SERVER then
	local rand, random = math.Rand, math.random

	function M.Opioid(org, kind, much)
		if not istable(org) or not isnumber(much) or much <= 0 then return end
		local p = org.hgPool or {}
		org.hgPool = p
		p[kind] = min((p[kind] or 0) + much, 4)
	end

	-- all the opioids that are in the blood, as if they were one: how much, and its limits.
	-- (org.analgesia is the relief there is from anything at all: drink and ketamine are in there too)
	local PILLS = { start = 2.6, max = 5, sedate = 1 }
	function M.OpioidDose(org, DRUGS)
		local p, kind = org.hgPool, org.opioidType
		local taken, coming = org.analgesia or 0, max(org.analgesiaAdd or 0, 0)
		if not p and kind and kind ~= "oxymorphone" and DRUGS[kind] and taken + coming > 0.02 then
			p = { [kind] = min(taken + coming, 4) }
			org.hgPool = p
		end
		local sum, real = 0, (org.hgOxy or 0) > 0
		if p then
			for name, k in pairs(p) do sum = sum + k if name ~= "pills" then real = true end end
			-- it goes as the relief goes (that is where time and naloxone take it away)
			local left = sum > 0 and min((taken + coming) / sum, 1) or 0
			for name, k in pairs(p) do
				k = k * left
				p[name] = k > 0.004 and k or nil
			end
			sum = sum * left
			if next(p) == nil then org.hgPool = nil p = nil end
		end
		if not real then return 0, (org.opioidOverdose or 0) > 0.01 and (DRUGS[kind] or DRUGS.heroin) or nil end
		local now = sum > 0 and min(taken / sum, 1) or 0
		local all, inv, most, sedate, top, topK = 0, 0, 0, 0, nil, 0
		local function Add(name, k)
			local d = DRUGS[name] or name == "pills" and PILLS
			if not d or k <= 0 then return end
			all, inv, most, sedate = all + k, inv + k / d.start, most + k * d.max, sedate + k * d.sedate
			if name ~= "pills" and k / d.start > topK then top, topK = name, k / d.start end
		end
		for name, k in pairs(p or {}) do Add(name, k * now) end
		Add("oxymorphone", org.hgOxy or 0)
		if all <= 0 then return 0, DRUGS[kind] or DRUGS.heroin end
		if top then org.opioidType = top end
		return all, { start = all / inv, max = most / all, sedate = sedate / all }
	end

	-- how much of everything there is, 0..1 (and a little over)
	local L = {}
	local function Levels(ply, org)
		L.op = clamp((org.hgOpDose or 0) / 1.5, 0, 1.4)
		L.drink = clamp((org.hgBooze or 0) / 2.2, 0, 1.2)
		L.ket = clamp(org.hgKet or 0, 0, 1.4)
		L.theb = clamp(((org.hgTheb or 0) - 0.3) / 0.9, 0, 1.4)
		L.epi = clamp(org.hgEpi or 0, 0, 1.5)
		L.fury = clamp((org.berserk or 0) / 2, 0, 1.3)
		L.nor = clamp((org.noradrenaline or 0) / 1.25, 0, 1.3)
		L.tzp = clamp(ply:GetNWFloat("TZP", 0) / 8, 0, 1.5)
		L.nic = clamp(org.hgNic or 0, 0, 1)
		return L
	end
	local function Up(l) return clamp(max(l.epi, l.fury, l.nor, 0.7 * l.tzp), 0, 1) end

	-- (sv_opioid.lua) how many times as strong an opioid is with the rest of it, and how much of the overdose
	-- does not show
	function M.OnOpioid(ply, org)
		if not ply:IsPlayer() then return 1, 0 end
		local l = Levels(ply, org)
		return 1 + 0.42 * min(l.drink, 1) + 0.32 * min(l.ket, 1), 0.65 * Up(l)
	end
	-- (sh_frac_drugs.lua) what the rest does to the cramps of thebaine
	function M.Nerves(ply, org)
		local l = Levels(ply, org)
		return 0.25 * Up(l) - 0.65 * min(l.drink * 0.8 + l.ket, 1.2)
	end

	local GONE = { "Where was I?", "Wait. How did I get here?", "I think I missed something.", "How long was that?" }
	local HEAVY = { "It's all mixing together.", "My tongue is too big for my mouth.", "I can't tell which way is up.", "Everything is so... slow... and warm." }
	local RACE = { "My heart is skipping.", "I can feel it in my teeth.", "Too fast. Everything's too fast.", "My chest is so tight." }
	local EVEN = { "I'm tired and I'm wide awake.", "Up and down at the same time.", "I feel perfect. Why do I feel perfect?" }
	local CRASH = { "Oh no. It's all hitting me now.", "It's wearing off. The other one isn't.", "My whole body just let go." }
	local TRIP = { "The walls are breathing with me.", "I can hear the colours.", "I'm the ceiling. I'm the ceiling now.", "Which one of these am I?" }
	local CALM = { "The twitching is letting up.", "My jaw lets go a little." }
	local SICK = { "That did not mix well...", "Ugh... too much of everything...", "It's all coming back up..." }
	local told = setmetatable({}, { __mode = "k" })
	local function Tell(ply, org, id, every, list)
		if not ply.Notify or org.otrub then return end
		local b, now = told[ply] or {}, CurTime()
		told[ply] = b
		if (b.any or 0) > now or (b[id] or 0) > now then return end
		b.any, b[id] = now + 7, now + every * rand(0.8, 1.3)
		ply:Notify(list[random(#list)], 6, "drugmix", 0)
	end
	local function Send(ply, key, v)
		v = math.Round(v * 25) / 25
		if (ply[key .. "Sent"] or 0) ~= v then ply[key .. "Sent"] = v ply:SetNWFloat(key, v) end
	end

	hook.Add("Org Clear", "hg_drug_mix", function(org)
		org.hgPool, org.hgOpDose, org.hgEpi, org.hgHid, org.hgCrash = nil, nil, nil, nil, nil
		org.hgMixGone, org.hgMixSick, org.hgMixFit = nil, nil, nil
		local ply = org.owner
		if IsValid(ply) and ply:IsPlayer() then Send(ply, "hgMixLegs", 0) Send(ply, "hgTheb", 0) Send(ply, "hgEpi", 0) end
	end)

	hook.Add("Org Think", "hg_drug_mix", function(ply, org, dt)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		if not ply:Alive() then Send(ply, "hgMixLegs", 0) return end
		dt = clamp(dt or 0, 0, 0.5)
		-- (whatever makes them slur keeps it up; without that it goes)
		if (org.slur or 0) > 0 then org.slur = max(org.slur - dt * 0.04, 0) end
		if org.hgEpi then
			org.hgEpi = org.hgEpi - dt / 100
			if org.hgEpi <= 0 then org.hgEpi = nil end
		end
		Send(ply, "hgTheb", org.hgTheb or 0)
		Send(ply, "hgEpi", org.hgEpi or 0)
		local l = Levels(ply, org)
		local n = 0
		for _, k in pairs(l) do if k > 0.08 then n = n + 1 end end
		if n < 2 then
			Send(ply, "hgMixLegs", 0)
			org.hgHid = nil
			return
		end
		local now = CurTime()

		-- relief: the best of them, and some of the rest
		local a, b, c = min((org.hgBooze or 0) * 0.34, 0.8), min(org.hgTheb or 0, 0.7) * 1.15, min((org.hgKet or 0) * 1.5, 1.3)
		local best = max(a, b, c)
		if best > 0 and org.analgesia then org.analgesia = max(org.analgesia, min(best + 0.4 * (a + b + c - best), 1.45)) end

		local up = Up(l)
		-- what weighs them down: everything but the heaviest
		local down = l.op + l.drink + l.ket
		down = (down - max(l.op, l.drink, l.ket)) * (1 - 0.6 * up)
		local high = min(l.tzp, 1) * min(l.drink + l.ket, 1)

		Send(ply, "hgMixLegs", clamp(max(Smooth(down / 0.35) * (0.22 + 0.8 * down), 0.65 * high), 0, 1))
		local dizzy = 0.9 * down + 0.8 * high + 0.4 * min(l.theb, 1) * min(l.drink + l.ket + l.tzp, 1)
		if dizzy > 0.1 then org.disorientation = max(org.disorientation or 0, min(0.5 + dizzy, 2.6)) end
		if down > 0.25 then
			org.slur = max(org.slur or 0, min(0.35 + 0.6 * down, 1))
			Tell(ply, org, "heavy", 40, HEAVY)
		end
		-- time that is missing
		if down > 0.5 then
			org.hgMixGone = org.hgMixGone or now + rand(12, 24)
			if now > org.hgMixGone then
				org.hgMixGone = now + rand(26, 48) / (0.5 + down)
				local long = rand(1, 1.4 + 1.6 * min(down, 1))
				org.unconUntil = max(org.unconUntil or 0, now + long)
				timer.Simple(long + 1.2, function() if IsValid(ply) and ply:Alive() and ply.organism == org then Tell(ply, org, "gone", 20, GONE) end end)
			end
		else org.hgMixGone = nil end
		-- and it comes back up
		if l.drink > 0.4 and max(l.op, l.ket, l.tzp) > 0.4 then
			org.hgMixSick = org.hgMixSick or now + rand(20, 40)
			if now > org.hgMixSick then
				org.hgMixSick = now + rand(50, 95)
				if hg.QueueVomit then hg.QueueVomit(ply, rand(0.4, 1.4), hg.PUKE_FOOD, rand(0.4, 0.8), SICK) end
			end
		else org.hgMixSick = nil end

		-- hidden, until it is not
		if up > 0.3 and l.op > 0.35 then
			org.hgHid = max(org.hgHid or 0, up * min(l.op, 1))
			Tell(ply, org, "even", 50, EVEN)
		elseif org.hgHid and up < 0.15 then
			if org.hgHid > 0.3 and l.op > 0.3 then
				org.hgCrash = now + 20
				if told[ply] then told[ply].any = 0 end
				Tell(ply, org, "crash", 1, CRASH)
				if org.stamina and org.stamina[1] then org.stamina[1] = org.stamina[1] * 0.4 end
				ply:ViewPunch(Angle(9, rand(-5, 5), rand(-8, 8)))
			end
			org.hgHid = nil
		end

		-- the heart
		local e, f, g, h, i = l.epi, 0.9 * l.fury, 0.9 * l.nor, 0.7 * l.tzp, 0.5 * l.theb
		local race = e + f + g + h + i - max(e, f, g, h, i) + 0.12 * l.nic * up + 0.25 * up * min(l.op, 1)
		race = race * (1 - 0.4 * min(l.ket + 0.6 * l.drink, 1))
		if race > 0.28 then
			Tell(ply, org, "race", 30, RACE)
			if org.heartbeat and not org.heartstop and not org.fibrillation then org.heartbeat = max(org.heartbeat, math.Approach(org.heartbeat, min(130 + 60 * race, 215), dt * 14)) end
			if hg.organism and hg.organism.AddCardiacStress then hg.organism.AddCardiacStress(org, dt * (0.011 + 0.03 * (race - 0.28))) end
		end
		if race > 0.8 then
			org.hgMixFit = org.hgMixFit or now + rand(10, 18)
			if now > org.hgMixFit then
				org.hgMixFit = now + rand(24, 45)
				if race > 1.25 and random(3) == 1 and hg.organism and hg.organism.StartFibrillation then hg.organism.StartFibrillation(org)
				elseif not org.seizureActive then hg.StartSeizure(ply, rand(4, 7)) end
			end
		else org.hgMixFit = nil end

		if min(l.ket, 1) + min(l.tzp, 1) > 0.9 and l.ket > 0.25 and l.tzp > 0.25 then Tell(ply, org, "trip", 26, TRIP) end
		if l.theb > 0.4 and l.ket + l.drink > 0.6 then Tell(ply, org, "calm", 70, CALM) end
	end)
	return
end

---------------------------------------------------------------------------
-- the picture
---------------------------------------------------------------------------
-- col: its colour. sat: what it does to the colours
local WAYS = {
	{ id = "opioid", col = Vector(1, 0.62, 0.3), sat = -0.1 },
	{ id = "drink", col = Vector(1, 0.8, 0.35), sat = 0.2 },
	{ id = "ketamine", col = Vector(0.3, 0.5, 1), sat = -0.35 },
	{ id = "tzp", col = Vector(0.85, 0.4, 1), sat = 0.4 },
	{ id = "thebaine", col = Vector(0.55, 0.95, 0.35), sat = -0.15 },
	{ id = "adrenaline", col = Vector(0.55, 0.95, 1), sat = 0.15 },
	{ id = "fury", col = Vector(1, 0.15, 0.18), sat = -0.1 },
}
local P, W = {}, {} -- how much of each there is; how much of the picture is its own just now
for i = 1, #WAYS do P[i], W[i] = 0, 0 end
local want = {}
local A, twitch, far3 = 0, 0, 0
local test, cvFx, frame, trail, tw, th, fresh
M.Self = 0

-- (the pictures of the single ones step back a little, or it is only mud)
function M.Tame() return 1 - 0.3 * A end

local function Want(ply)
	for i = 1, #WAYS do want[i] = 0 end
	if test then
		for i, w in ipairs(WAYS) do want[i] = test[w.id] or 0 end
		return
	end
	if not ply:Alive() then return end
	local org = ply.new_organism or ply.organism
	if istable(org) then
		if org.otrub then return end
		if org.opioidType and isnumber(org.analgesia) then want[1] = clamp((org.analgesia - 0.3) / 1.5, 0, 1) end
	end
	want[1] = max(want[1], ply:GetNWFloat("hgOD", 0))
	want[2] = hg.Booze and hg.Booze.Level and hg.Booze.Level(ply) or 0
	want[3] = clamp(ply:GetNWFloat("hgKet", 0), 0, 1)
	want[4] = clamp(ply:GetNWFloat("TZP", 0) / 9, 0, 1)
	want[5] = clamp((ply:GetNWFloat("hgTheb", 0) - 0.3) / 0.9, 0, 1)
	want[6] = max(clamp(ply:GetNWFloat("hgEpi", 0), 0, 1), hg.undernoradrenaline and clamp((hg.noradrenalineClamped or 0) / 1.25, 0, 1) or 0)
	want[7] = hg.underberserk2 and clamp((hg.berserkClamped or 0) / 2, 0, 1) or 0
end

local FRONT = CreateMaterial("hg_mix_front", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$vertexcolor"] = 1, ["$ignorez"] = 1 })
local GHOST = CreateMaterial("hg_mix_ghost", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$ignorez"] = 1 })
local SPLIT = CreateMaterial("hg_mix_split", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$additive"] = 1, ["$ignorez"] = 1 })
local BEHIND = CreateMaterial("hg_mix_behind", "UnlitGeneric", { ["$basetexture"] = "color/black", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$ignorez"] = 1 })
local GLOW = Material("fractured/od/soft_add")

-- the picture on a net. Every drug pulls at the knots in its own way, all of them at the same time;
-- the rim stays where it is
local GX, GY = 26, 15
local px, py, pu, pv, knot = {}, {}, {}, {}, Vector()
local function Net(w, h, k, t, beat)
	local op, dr, ke, tz, tb, ad, fu = W[1] * k, W[2] * k, W[3] * k, W[4] * k, W[5] * k, W[6] * k, W[7] * k
	local breath = 0.5 + 0.5 * sin(t * 0.9)
	-- (nerves: nothing for a while, then a shiver)
	local burst = max(sin(t * 1.9 + 2 * sin(t * 0.7)), 0) ^ 5 + twitch
	local tick, step = floor(t * 24), floor(t * 9)
	local turn = tz * (0.6 * sin(t * 0.41) + 0.2 * sin(t * 1.07)) + ke * 0.3 * sin(t * 0.23) + dr * 0.12 * sin(t * 0.5)
	-- where two of them meet they make something neither has: ketamine's rings start to turn, drink runs down
	local rings, run = (ke * tz) * 5, (op * dr) * 4
	local n, ratio = 0, w / h
	for j = 0, GY do
		local v = j / GY
		local side = dr * (0.036 * sin(v * 3.3 + t * 0.8) + 0.013 * sin(v * 8 - t * 1.3)) + tb * burst * 0.022 * sin(v * 60 + tick * 2.1)
			+ fu * (0.25 + beat) * 0.018 * sin(floor(v * 15) * 12.9 + step * 7.7)
		for i = 0, GX do
			local u = i / GX
			local dx, dy = (u - 0.5) * ratio, v - 0.5
			local r = sqrt(dx * dx + dy * dy)
			local rim = (1 - (2 * u - 1) ^ 2) * (1 - (2 * v - 1) ^ 2)
			rim = rim * (2 - rim)
			local wave = sin(r * 9 - t * 1.25)
			local a = (turn * (0.4 + r) + rings * 0.35 * wave) * rim
			local c, s = cos(a), sin(a)
			local zoom = 1 - rim * (ke * 0.15 * wave + op * 0.07 * breath + ad * 0.1 * beat + fu * 0.13 * beat)
			local x, y = (dx * c - dy * s) * zoom, (dx * s + dy * c) * zoom
			x = x / ratio + 0.5 + rim * (side + run * 0.02 * sin(v * 14 + t * 1.6 + u * 3))
			local strand = 0.5 + 0.5 * sin(u * 19 + 1.7 * sin(u * 7.3 + 1) + 0.3 * t)
			y = y + 0.5 + rim * (dr * 0.022 * sin(u * 4 + t * 0.6) + tz * 0.018 * sin(u * 6 + t * 1.1) - (op + run) * 0.1 * strand * strand * strand * v)
			n = n + 1
			px[n], py[n] = u * w, v * h
			pu[n], pv[n] = clamp(x, 0.001, 0.999), clamp(y, 0.001, 0.999)
		end
	end
	render.SetMaterial(FRONT)
	mesh.Begin(MATERIAL_QUADS, GX * GY)
	local row = GX + 1
	for j = 0, GY - 1 do
		for i = 1, GX do
			local a = j * row + i
			for q = 1, 4 do
				local id = q == 1 and a or q == 2 and a + 1 or q == 3 and a + 1 + row or a + row
				knot:SetUnpacked(px[id], py[id], 0)
				mesh.Position(knot)
				mesh.TexCoord(0, pu[id], pv[id])
				mesh.Color(255, 255, 255, 255)
				mesh.AdvanceVertex()
			end
		end
	end
	mesh.End()
end

local function Rect(mat, x, y, w, h, r, g, b, a, turn)
	surface.SetMaterial(mat)
	surface.SetDrawColor(r, g, b, a)
	surface.DrawTexturedRectRotated(x + w / 2, y + h / 2, w, h, turn or 0)
end

local MOD = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1, ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }

-- (after all the others, before the HUD)
hook.Add("PreDrawHUD", "hg_drug_mix", function()
	local ply = LocalPlayer()
	if not IsValid(ply) or frame == FrameNumber() then return end
	frame = FrameNumber()
	if test and CurTime() > test.till then test = nil end
	Want(ply)
	local ft, t = min(FrameTime(), 0.1), CurTime()
	local sum, one, two, three = 0, 0, 0, 0
	local ease = 1 - exp(-ft * (test and 2 or 0.8))
	for i = 1, #WAYS do
		P[i] = P[i] + (want[i] - P[i]) * ease
		local p = P[i]
		sum = sum + p
		if p > one then one, two, three = p, one, two elseif p > two then two, three = p, two elseif p > three then three = p end
	end
	if not ply:Alive() and not test then for i = 1, #WAYS do P[i] = 0 end sum, one, two, three = 0, 0, 0, 0 end
	cvFx = cvFx or GetConVar("hg_overdose_fx")
	local fx = cvFx and cvFx:GetFloat() or 1
	-- one alone has its own picture already; but thebaine has none
	local mix = Smooth((sum - one) / 0.7)
	A = max(mix, 0.4 * Smooth(P[5])) * fx
	far3 = Smooth((three - 0.1) / 0.5) * fx
	M.Self = A
	twitch = max(twitch - ft * 5, 0)
	if A < 0.01 then fresh = nil return end
	if P[5] > 0.2 and math.random() < ft * 0.5 * P[5] then twitch = 1 end

	-- whose turn it is: it goes round, slowly, and is never quite one of them
	local all = 0
	for i = 1, #WAYS do
		local s = 0.5 + 0.5 * sin(t * 0.29 + i * 2.4 + 0.8 * sin(t * 0.11 + i))
		W[i] = P[i] * (0.22 + 1.6 * s * s)
		all = all + W[i]
	end
	local r, g, b, sat, first, second = 0, 0, 0, 0, 1, 1
	for i, way in ipairs(WAYS) do
		W[i] = all > 0 and W[i] / all or 0
		local k, c = W[i], way.col
		r, g, b, sat = r + c.x * k, g + c.y * k, b + c.z * k, sat + way.sat * k
		if k > W[first] then first = i end
	end
	if first == 1 then second = 2 end
	for i = 1, #WAYS do if i ~= first and W[i] > W[second] then second = i end end

	local org = ply.new_organism or ply.organism
	local last = ply.organism and ply.organism.lastpulse or 0
	local since = t - last
	if since < 0 or since > 2 then since = t % 0.9 end
	local beat = exp(-since * 8) + 0.5 * exp(-max(since - 0.2, 0) * 10) * (since > 0.2 and 1 or 0)
	-- awake and asleep at once: with every stroke of the heart it is clear for a moment
	local k = A * (1 - 0.6 * min(max(P[6], P[7]), P[1]) * min(beat, 1))

	local w, h = ScrW(), ScrH()
	local grey = (r + g + b) / 3
	MOD["$pp_colour_addr"], MOD["$pp_colour_addg"], MOD["$pp_colour_addb"] = (r - grey) * 0.1 * k, (g - grey) * 0.1 * k, (b - grey) * 0.1 * k
	MOD["$pp_colour_colour"] = 1 + (sat + 0.25 * sin(t * 0.37)) * k
	MOD["$pp_colour_contrast"] = 1 + (0.05 + 0.05 * sin(t * 0.53)) * k
	MOD["$pp_colour_brightness"] = -0.012 * k
	render.UpdateScreenEffectTexture()
	DrawColorModify(MOD)

	if not trail or tw ~= w or th ~= h then
		trail = GetRenderTarget("hg_mix_trail_" .. w .. "x" .. h, w, h)
		tw, th, fresh = w, h, nil
		BEHIND:SetTexture("$basetexture", trail)
	end
	surface.SetAlphaMultiplier(1)
	render.UpdateScreenEffectTexture()
	cam.Start2D()
	Net(w, h, k, t, beat)

	-- what was there stays, and goes off the way that whoever has the picture takes it
	if fresh then
		local stay = clamp(exp(-ft / (0.03 + 0.2 * mix * fx)) * 0.92, 0, 0.9)
		local grow = 1 + (0.25 * W[1] + 0.55 * W[3] + 0.2 * W[4] + 1.6 * beat * (W[6] + W[7])) * k * ft
		local spin = (14 * W[4] * sin(t * 0.33) + 5 * W[3] * sin(t * 0.21) + 3 * W[2] * sin(t * 0.6)) * k * ft
		local sx, sy = w * 0.05 * W[2] * sin(t * 0.7) * k * ft, h * 0.06 * W[1] * k * ft
		Rect(BEHIND, w * (1 - grow) / 2 + sx, h * (1 - grow) / 2 + sy, w * grow, h * grow, 236 + 19 * r, 236 + 19 * g, 236 + 19 * b, 255 * stay, spin)
	end
	render.CopyRenderTargetToTexture(trail)
	fresh = true

	-- two pictures come apart, each in the colour of one of the two that are strongest just now
	local c1, c2 = WAYS[first].col, WAYS[second].col
	local off = w * (0.004 + 0.012 * mix + 0.006 * beat) * k
	local ox, oy = cos(t * 0.47) * off, sin(t * 0.63) * off * 0.6
	local z = off + 3
	Rect(SPLIT, ox - z, oy - z, w + 2 * z, h + 2 * z, 255 * c1.x, 255 * c1.y, 255 * c1.z, 40 * k * mix)
	Rect(SPLIT, -ox - z, -oy - z, w + 2 * z, h + 2 * z, 255 * c2.x, 255 * c2.y, 255 * c2.z, 40 * k * mix)
	surface.SetDrawColor(0, 0, 0, 38 * k * mix)
	surface.DrawRect(0, 0, w, h)

	-- three and more: it looks back at you, the wrong way round
	if far3 > 0.02 then
		local s = 0.5 + 0.5 * sin(t * 0.31)
		local big = 1.05 + 0.12 * s
		local x, y = w * (1 - big) / 2, h * (1 - big) / 2
		surface.SetMaterial(GHOST)
		surface.SetDrawColor(255, 255, 255, 74 * far3 * s)
		surface.DrawTexturedRectUV(x, y, w * big, h * big, 1, 0, 0, 1)
		surface.SetDrawColor(255, 255, 255, 40 * far3 * (1 - s))
		surface.DrawTexturedRectUV(x, y, w * big, h * big, 1, 1, 0, 0)
	end

	-- their colours, like oil on water: round the edges, into each other and apart again
	if not GLOW:IsError() then
		for i, way in ipairs(WAYS) do
			local p = P[i]
			if p > 0.05 then
				local c = way.col
				for q = 0, 1 do
					local a = i * 2.1 + q * pi + t * (0.13 + 0.02 * i) + 0.7 * sin(t * 0.19 + i)
					local dist = 0.47 + 0.09 * sin(t * 0.27 + i * 1.7 + q)
					local big = h * (0.3 + 0.13 * sin(t * 0.41 + i + q * 2) + 0.12 * W[i] + 0.03 * beat)
					Rect(GLOW, w * (0.5 + dist * cos(a)) - big * 1.2, h * (0.5 + dist * sin(a)) - big, big * 2.4, big * 2, 255 * c.x, 255 * c.y, 255 * c.z, (22 + 60 * W[i]) * k * p, t * 7 + i * 50)
				end
			end
		end
	end
	-- what pulls down, together: the dark comes in from the sides like a tide
	if hg.PainVignette then
		local low = P[1] + P[2] + P[3]
		low = min(low - max(P[1], P[2], P[3]), 1) * fx
		if low > 0.05 then hg.PainVignette(150 * low * (0.62 + 0.38 * sin(t * 0.36)), 6, 4, 14, 0.3 + 0.14 * low * (0.5 + 0.5 * sin(t * 0.36))) end
	end
	cam.End2D()
end)

hook.Add("PostHGCalcView", "hg_drug_mix", function(ply, view)
	if ply ~= LocalPlayer() or not view or not view.angles or A < 0.02 then return end
	if hg.ThroughOwnEyes and not hg.ThroughOwnEyes() then return end
	local t, a = CurTime(), view.angles
	local jerk = twitch * twitch * P[5]
	view.angles = Angle(clamp(a.p + 1.6 * jerk * sin(t * 61) + 0.8 * A * sin(t * 0.33), -89, 89), a.y + 1.4 * jerk * sin(t * 47) + 1.1 * A * sin(t * 0.27 + 1), a.r + 2.6 * jerk * sin(t * 53) + 2 * A * sin(t * 0.21 + 2))
	if view.fov then view.fov = view.fov * (1 + 0.03 * A * sin(t * 0.44)) end
end)

concommand.Add("drug_mix_test", function(_, _, args)
	if not args[1] or args[1] == "off" then test = nil return end
	test = { till = CurTime() + 30 }
	for i = 1, #args, 2 do test[string.lower(args[i])] = clamp(tonumber(args[i + 1]) or 0.8, 0, 1) end
end)
