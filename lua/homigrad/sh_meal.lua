-- Eating and drinking with the whole body, seen by everybody. Runs on the clock of
-- sh_craft_hands.lua, with the hands of sh_inject.lua.
--
--   bite   held against the palm (burger, sandwich, apple): both hands bring it up, the head
--          comes down to meet it, a bite is torn off, and it is chewed over the food
--   stick  held in the fist, bitten at the top (banana, chocolate, bread)
--   drink  the cap comes off, the head goes back, and the bottle is tipped further the emptier it is
--   dip    the right hand holds a tin or a bag, the left one goes in and to the mouth (spoon: with one)
--
-- As long as attack is held the next bite follows. What was eaten so far stays eaten: the
-- weapon counts it (SWEP:GetBites()) and the model shows it.

hg = hg or {}
hg.Eating = hg.Eating or {}
local EA = hg.Eating
local C, I = hg.Craft, hg.Inject -- (this file has to come after sh_inject.lua in the alphabet)
if not C or not I then return end
local S = C.Scenes

local IsValid, CurTime, FrameNumber = IsValid, CurTime, FrameNumber
local sin, cos, clamp, pi, min, max, abs, floor = math.sin, math.cos, math.Clamp, math.pi, math.min, math.max, math.abs, math.floor
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function Bump(t, a, l) return sin(clamp((t - a) / l, 0, 1) * pi) end

local CLASSES = { weapon_bigconsumable = true, weapon_smallconsumable = true }
local F = "models/fractured/food_"

-- off: the model from the middle of the fist (out of the palm, back along the fingers, up)
-- m: where the mouth goes, one for every bite. left: what is thrown away in the end (its bodygroups)
local ITEMS = {
	[F .. "burger.mdl"] = { kind = "bite", off = Vector(2.2, 0, 0), m = { Vector(2.8), Vector(1.8), Vector(1.4), Vector(0.4), Vector(-0.1) } },
	[F .. "sandwich.mdl"] = { kind = "bite", off = Vector(1.9, 0, 0), m = { Vector(4.4), Vector(1.9), Vector(1.0), Vector(-0.4), Vector(-1.2) } },
	[F .. "apple.mdl"] = { kind = "bite", off = Vector(1.3, 0, 0), m = { Vector(1.9), Vector(1.2), Vector(0.9), Vector(0.5) }, left = "4", one = true, snd = 112 },
	[F .. "banana.mdl"] = { kind = "stick", off = Vector(0.2, 0, 2.3), m = { Vector(0.9, 0, 4.7), Vector(0.5, 0, 3.2), Vector(0.15, 0, 1.8), Vector(0, 0, 0.5) }, left = "4", snd = 90 },
	[F .. "chocolate.mdl"] = { kind = "stick", off = Vector(0.3, 0, 2.4), m = { Vector(0, 0, 4.1), Vector(0, 0, 2.4), Vector(0, 0, 1.2), Vector(0, 0, 0.1) }, left = "4", snd = 106 },
	[F .. "tin.mdl"] = { kind = "dip", spoon = true, off = Vector(1.2, 0, -2.8), m = { Vector(0.3, 0, 5.1), Vector(0.3, 0, 4.1), Vector(0.3, 0, 3.1), Vector(0.3, 0, 2) }, rim = 5.4, left = "4", snd = 92 },
	[F .. "water.mdl"] = { kind = "drink", open = "cap", off = Vector(0.9, 0, -3.4), n = 5, m = { Vector(0, 0, 10.7) }, left = "51" },
	[F .. "coffee.mdl"] = { kind = "drink", hot = true, off = Vector(1.3, 0, -2.8), n = 4, m = { Vector(1.7, 0, 6.3) }, still = true },
	[F .. "can.mdl"] = { kind = "drink", open = "tab", off = Vector(1, 0, -3.6), n = 4, m = { Vector(1.2, 0, 7.8) }, still = true },
}
EA.Items = ITEMS

-- (what was there before: they have no bites in them)
local SPOON = { ["models/jordfood/canned_burger.mdl"] = true, ["models/jordfood/can.mdl"] = true, ["models/jordfood/atun.mdl"] = true }
local STICK = { ["models/foodnhouseholditems/bagette.mdl"] = true }
local other = {}
function EA.Of(wep)
	local mdl = wep.GetCurModel and wep:GetCurModel() or ""
	if mdl == "" then return end
	local it = ITEMS[mdl] or other[mdl]
	if not it then
		local drink = wep.WaterModel and wep.WaterModel[mdl]
		it = { kind = drink and "drink" or STICK[mdl] and "stick" or "dip", spoon = SPOON[mdl], n = drink and 4 or 5, old = true,
			open = drink and (mdl:find("can", 1, true) and "tab" or "cap") or nil, still = true }
		other[mdl] = it
	end
	it.n = it.n or #it.m
	return it
end

-- the new ones that are really there, for the lists of the weapons
function EA.Add(list, names)
	for _, name in ipairs(names) do
		local mdl = F .. name .. ".mdl"
		if file.Exists(mdl, "GAME") then
			list[#list + 1] = mdl
			util.PrecacheModel(mdl)
		end
	end
end

-- at: the mouth is on it. bite: it counts. loop: from here back to from. len: put down again
local T = { open = 0.44, from = 1.02, at = 1.4, bite = 1.48, off = 1.62, loop = 2.36, len = 3.05 }
local EAT = S.eat or {}
S.eat = EAT
EAT.len, EAT.always, EAT.holds = T.len, true, CLASSES
EAT.body = function() return 0, 0 end

---------------------------------------------------------------------------
-- server
---------------------------------------------------------------------------
if SERVER then
	local anims
	local NM = "weapons/nmrih/items/"

	-- one bite. true: that was the last one
	local function Bite(wep, ply, it)
		local org = ply.organism
		local n = wep:GetBites() + 1
		wep:SetBites(n)
		org.satiety = org.satiety + (wep.Feeds or 30) / it.n
		hg.organism.FeedStamina(org, (wep.Breath or 100) / it.n)
		ply:ViewPunch(it.kind == "drink" and Angle(-1.2, 0, 0) or Angle(1.6, math.Rand(-0.6, 0.6), 0))
		ply:EmitSound(it.kind == "drink" and "snd_jack_hmcd_drink" .. math.random(3) .. ".wav" or "snd_jack_hmcd_eat" .. math.random(4) .. ".wav", 60, (it.snd or 100) + math.random(-5, 5))
		if wep.PostHeal then wep:PostHeal(ply, wep.mode) end -- (what somebody put into it)
		return n >= it.n
	end

	EAT.think = function(ply, c, t)
		local wep = c.wep
		local it = EA.Of(wep)
		if not it or not ply.organism then C.Stop(ply) return end
		if it.open and not c.opened and wep:GetBites() == 0 and t >= T.open + 0.2 then
			c.opened = true
			ply:EmitSound(it.open == "tab" and "weapons/pistol/pistol_empty.wav" or "weapons/eft/pills/item_pillsbottle_01_open.wav", 58, it.open == "tab" and 150 or 92, 0.7)
		end
		if not c.bit and t >= T.bite then
			c.bit = true
			c.empty = Bite(wep, ply, it)
			if not ply:Alive() or not IsValid(wep) then return end
		end
		-- the key is still down: the next one
		if c.bit and not c.empty and t >= T.loop and t < T.loop + 0.3 and c.up == false then
			c.bit = nil
			C.Jump(ply, T.from + (t - T.loop))
		end
	end

	-- true: it is taken care of here
	function EA.Begin(wep)
		local ply = wep:GetOwner()
		if not IsValid(ply) or not ply:IsPlayer() or not wep.GetBites then return false end
		if ply.hgCraft then return true end
		anims = anims or GetConVar("hg_healanims")
		local it = CLASSES[wep:GetClass()] and EA.Of(wep)
		if not it or not anims or not anims:GetBool() or not ply.organism or not C.Fit(ply, wep) then return false end
		if (wep.hgEatNext or 0) > CurTime() then return true end
		local run
		local function Over()
			if not IsValid(wep) then return end
			wep.hgEatNext = CurTime() + 0.15
			if not run or not run.empty then return end
			-- the rest of it goes over the shoulder; nothing is left of a sandwich
			if (it.left or it.still) and not (wep.DoNotDropModels and wep.DoNotDropModels[wep:GetCurModel()]) then wep:SpawnGarbage(wep:GetCurModel(), nil, nil, color_white, it.left) end
			if IsValid(ply) and ply:Alive() and ply:GetActiveWeapon() == wep then ply:SelectWeapon("weapon_hands_sh") end
			wep:Remove()
		end
		local ok = C.Start(ply, "eat", Over, Over, wep, wep:GetBites() == 0 and it.open or "")
		run = ok and ply.hgCraft or nil
		return ok
	end

	-- where there is no room for that (lying about, in a car, one arm): the old way, on the same count
	function EA.Before(wep)
		local it = wep.GetBites and EA.Of(wep)
		if it then wep.Eating = max(wep.Eating or 0, floor(wep:GetBites() / it.n * 6)) end
	end
	function EA.After(wep)
		local it = wep.GetBites and EA.Of(wep)
		if it then wep:SetBites(min(it.n, math.ceil((wep.Eating or 0) / 6 * it.n - 0.001))) end
		return it and it.left
	end
	return
end

---------------------------------------------------------------------------
-- client
---------------------------------------------------------------------------
local X = I.Hands
local Right, Left, Pose, Dir, At, MouthOf, Lit = X.Right, X.Left, X.Pose, X.Dir, X.At, X.MouthOf, X.Lit

-- the model as it lies in the right hand (pos, ang: the hand)
function EA.Place(wep, it, pos, ang)
	if it.old then return LocalToWorld(wep.offsetVec, wep.offsetAng, pos, ang) end
	local side = ang:Right()
	return LocalToWorld(it.off, angle_zero, pos + ang:Forward() * 3.5 + side * 1.25, side:AngleEx(-ang:Up()))
end

-- how much is gone, on the model
function EA.Show(m, it, bites, capped)
	if it.old then return end
	m:SetBodygroup(0, bites)
	if it.open == "cap" then m:SetBodygroup(1, capped and 0 or 1) end
end

-- where the mouth goes, from the fist: out of the palm and up
local function Spot(it, wep, bites)
	if it.old then
		if not it.top then
			local m = IsValid(wep.model) and wep.model
			if not m then return 0.55, 4 end
			local _, hi = m:GetModelBounds()
			it.top = hi.z * (wep.ModelScale or 1)
		end
		return 0.55, 2 + it.top
	end
	local p = it.m[min(bites + 1, #it.m)]
	-- (the fingers stay out of the face with the last of it)
	return it.kind == "bite" and max(it.off.x + p.x, 2.6) or it.off.x + p.x, it.off.z + p.z
end

-- a fist turned back by a: 0 upright, 90 lying with the top to the face
local function Tilt(fr, a, roll)
	a = math.rad(a)
	return Dir(fr, -sin(a), -(roll or 0.08), cos(a)):GetNormalized(), Dir(fr, 0.75 * cos(a), -0.65, 0.75 * sin(a))
end
local function SideOf(b, f)
	f = (f - b * f:Dot(b)):GetNormalized()
	return f:Cross(-b)
end

local function Blend(k, a, b) return LerpVector(k, a, b) end

EAT.hands = function(ply, wpn, c, t, fr, H)
	local it = EA.Of(wpn)
	if not it or not wpn.GetBites then return end
	if c.jumped then c.jumped, c.fx, c.again = nil, nil, true end
	local now = CurTime()
	c.n, c.wpn, c.it = FrameNumber(), wpn, it
	local w = E(t / 0.34) * (1 - E((t - T.len + 0.42) / 0.4))
	c.w = w
	local bites = wpn:GetBites()
	-- (the hand stays where the bite was taken until it is off the mouth)
	if t <= T.at or not c.was then c.was = bites end
	local mx, mz = Spot(it, wpn, c.was)
	if c.was ~= bites and t > T.off then
		local x2, z2 = Spot(it, wpn, bites)
		local k = E((t - T.off) / 0.3)
		mx, mz = Lerp(k, mx, x2), Lerp(k, mz, z2)
	end
	local mouth = MouthOf(ply, fr)
	c.mouthAt = mouth
	local breath = 0.18 * sin(now * 2.3)
	local drink, dip = it.kind == "drink", it.kind == "dip"
	local stay = drink and 0.38 or 0
	local up = E((t - T.from) / (T.at - T.from)) * (1 - E((t - T.off - stay) / 0.34))
	local tear = Bump(t, T.bite, 0.24)
	local more = bites < it.n
	c.chew = math.Approach(c.chew or 0, t > T.off and t < T.len - 0.3 and 1 or 0, FrameTime() * 4)
	local chew = c.chew
	c.up2 = up
	-- (how much is gone, without a jerk as it is counted)
	c.level = math.Approach(c.level or bites / it.n, bites / it.n, FrameTime() * 0.6)
	-- (the next one is on its way: the end of one bite runs into the start of another)
	c.next = more and t > T.off and E((t - T.loop + 0.3) / 0.26) * (1 - E((t - T.loop - 0.14) / 0.3)) or 0

	local pose, lp, lf, ln, curl, help
	if drink then
		local k = clamp(c.level, 0, 1)
		local gulp = sin(clamp((t - T.at) / 0.6, 0, 1) * pi * 3)
		local tip = 100 + 34 * k + 7 * E((t - T.at) / 0.6)
		if it.hot then tip = 58 + 34 * k + 5 * E((t - T.at) / 0.6) end
		local b, f = Tilt(fr, tip * up)
		local side = SideOf(b, f)
		local low = At(fr, 12.6, 3.2, -8.4 + breath)
		local g = Blend(up, low, mouth - side * mx - b * (mz - 0.25 * abs(gulp)) - fr.up * 0.2)
		pose = Pose(g, -b, f)
		-- the left one takes the cap off, or pulls the tab, and hangs
		local top = g + side * mx + b * mz
		local op = c.info ~= "" and E((t - T.open + 0.22) / 0.2) * (1 - E((t - T.open - 0.4) / 0.26)) or 0
		local turn = E((t - T.open) / 0.3)
		lp = Blend(op, At(fr, 8.6, -8.4, -13.6 + breath), top + b * (1.2 + 1.1 * E((t - T.open - 0.26) / 0.14)) + fr.fwd * 0.3)
		lf = Blend(op, Dir(fr, 0.85, 0.2, -0.45), Dir(fr, 0.6 - 0.5 * turn, 0.8, 0.05))
		ln = Blend(op, Dir(fr, 0, 0.95, -0.2), c.info == "tab" and Dir(fr, -0.3, 0.1, -0.95) or -b)
		curl = Lerp(op, 0.4, c.info == "tab" and 0.45 or 0.66)
	elseif dip then
		-- the tin a little towards the face, lifted as it empties
		local b, f = Tilt(fr, 13 + 14 * clamp(c.level, 0, 1))
		local side = SideOf(b, f)
		local dig = max(E((t - T.from + 0.36) / 0.22) * (1 - E((t - T.from - 0.02) / 0.16)), c.next)
		local g = At(fr, 12, 3.6, -9.6 + breath + 0.9 * up)
		pose = Pose(g, -b, f)
		local top = g + side * mx + b * mz
		local over = g + side * mx + b * ((it.rim and it.off.z + it.rim or mz) + 1.6)
		-- after the last one there is nothing to go back for
		local into = max(c.next, more and t > T.off and E((t - T.loop + 0.42) / 0.3) * (1 - E((t - T.loop - 0.14) / 0.3)) or 0)
		if t < T.from then into = E((t - 0.2) / 0.4) end
		local reach = it.spoon and 5 or 3.4
		local d1, d2 = Dir(fr, 0.22, 0.42, -0.88):GetNormalized(), Dir(fr, -0.78, 0.42, 0.24):GetNormalized()
		local aim = Blend(up, d1, d2):GetNormalized()
		local stir = Dir(fr, 0.55 * sin(now * 19), 0.4 * cos(now * 19), 0) * dig
		local at = Blend(dig, over, top - b * 0.5 + stir)
		at = Blend(up, at, mouth + Dir(fr, 0.4, 0, -0.1))
		local rest = At(fr, 9.4, -7.6, -10.5 + breath)
		local busy = max(up, into, t > T.from and t < T.at and 1 or 0)
		local rd = Dir(fr, 0.6, 0.45, 0.65):GetNormalized()
		aim = Blend(busy, rd, aim):GetNormalized()
		at = Blend(busy, rest + rd * reach, at)
		c.scoop = (t > T.from - 0.04 and t < T.bite + 0.03) and 1 or 0
		if it.spoon then
			-- out of the fist on the side of the thumb
			lf = Blend(up, Dir(fr, 0.75, 0.6, 0.45), Dir(fr, 0.15, 0.75, -0.55))
			lf = (lf - aim * lf:Dot(aim)):GetNormalized()
			ln = lf:Cross(aim)
			lp, curl = at - aim * reach, 0.95
			c.spoonAim = aim
		else
			lf = aim
			ln = Blend(up, Dir(fr, -0.75, 0.35, -0.2), Dir(fr, -0.3, -0.35, -0.8))
			lp, curl = at - aim * reach, 0.42 + 0.3 * (c.scoop or 0)
		end
	else
		local stick = it.kind == "stick"
		-- looked at, then to the mouth, and torn off to one side and down
		local wag = tear * (c.was % 2 == 0 and 1 or -1)
		local b0, f0 = Dir(fr, -0.12 + (stick and -0.2 or 0.16), -0.1, 1):GetNormalized(), Dir(fr, 0.12, -0.96, 0.1)
		local b1, f1 = Dir(fr, stick and -0.8 or 0.1, -0.12 + 0.3 * wag, stick and 0.58 or 1):GetNormalized(), Dir(fr, stick and -0.2 or -0.05, -0.94, stick and -0.22 or 0.12)
		local b, f = Blend(up, b0, b1):GetNormalized(), Blend(up, f0, f1)
		local side = SideOf(b, f)
		local look = c.again and 0 or E(t / 0.3) * (1 - E((t - T.from) / 0.3))
		local low = At(fr, 12.4, 1.8, -8.2 + breath + 2.2 * look + 0.25 * sin(now * 13) * chew)
		local g = Blend(up, low, mouth + Dir(fr, 0.25 + 1.5 * tear, 0.7 * wag, -0.2 - 0.8 * tear) - side * mx - b * mz)
		pose = Pose(g, -b, f)
		if stick or it.one then
			-- one hand is enough: the other hangs, and wipes the mouth in the end
			local wipe = Bump(t, T.loop + 0.14, T.len - T.loop - 0.2)
			lp = Blend(wipe, At(fr, 8.4, -8.2, -13.8 + breath), mouth + Dir(fr, 2.6, -1.1, -1.4))
			lf = Blend(wipe, Dir(fr, 0.85, 0.2, -0.45), Dir(fr, -0.1, 0.9, 0.4))
			ln = Blend(wipe, Dir(fr, 0, 0.95, -0.2), Dir(fr, -0.95, -0.1, 0.2))
			curl = 0.4 + 0.2 * wipe
		else
			local mid = g + side * (it.off.x + 0.1)
			lp = mid + Dir(fr, 1.1, -2.7, -0.2)
			lf, ln = Dir(fr, 0.05, 0.94, 0.22), Dir(fr, -0.86, 0.42, 0.05)
			curl, help = 0.46, true
		end
	end
	C.Fx(c, t, T.bite + 0.02, (drink or it.spoon) and "spit" or "wood", mouth - fr.up * 0.6, fr.fwd * 0.4)
	if it.hot then C.Fx(c, t, 0.4, "breath", mouth, fr.fwd) end
	C.Watch(c, fr, pose.g, help and lp or pose.g)
	Left(ply, wpn, fr, H, lp, lf, ln, w, curl)
	Right(ply, wpn, fr, H, pose, w, it.kind == "bite" and 0.5 or 0.74, nil, nil, drink and 0.45 * up or 0.15)
end

EAT.whole = function(t, c)
	local x = {}
	local it = c.it
	if not it then return x end
	local up, chew = c.up2 or 0, c.chew or 0
	local tear = Bump(t, T.bite, 0.26)
	local now = CurTime()
	local jaw = sin(now * 13) * chew
	if it.kind == "drink" then
		local gulp = sin(clamp((t - T.at) / 0.6, 0, 1) * pi * 3)
		local tw = c.info ~= "" and Bump(t, T.open - 0.05, 0.4) or 0
		local back = it.hot and 0.45 or 1
		x.lean = -9 * up * back + 3 * tw + 2 * chew
		x.nod = -34 * up * back + 5 * abs(gulp) * up + 7 * tw + 4 * chew
		x.twist, x.roll, x.step, x.drop = -4 * up + 7 * tw, 2 * up, -1.4 * up * back, 0.4 * tw + 0.3 * chew
	elseif it.kind == "dip" then
		local dig = max(E((t - T.from + 0.4) / 0.26) * (1 - E((t - T.from - 0.05) / 0.2)), c.next or 0)
		x.lean = 7 + 4 * dig + 5 * up
		x.nod = 9 + 9 * dig - 6 * up + 2.2 * jaw + 3 * chew
		x.twist, x.roll, x.drop = -5 * dig + 6 * up, 2 * dig - 1.5 * up, 0.5 + 0.5 * dig
		x.look = 5 * up + 1.6 * sin(now * 6.5) * chew
	else
		-- the head comes down to it, and jerks away with the bite
		local side = (c.was or 0) % 2 == 0 and 1 or -1
		x.lean = 3 + 8 * up - 6 * tear + 2 * chew
		x.nod = 4 + 6 * up - 13 * tear + 2.6 * jaw + 6 * chew
		x.twist, x.roll, x.look = 5 * tear * side, -3 * tear * side, 11 * tear * side + 1.8 * sin(now * 6.5) * chew
		x.drop, x.step = 0.35 + 0.5 * up, 0.9 * up - 1.2 * tear
	end
	return x
end

local mien = {}
EAT.face = function(t, c)
	for n in pairs(mien) do mien[n] = nil end
	local w, up, chew = c.w or 0, c.up2 or 0, c.chew or 0
	local drink = c.it and c.it.kind == "drink"
	-- open just before it is there, shut on it, then the jaw goes round
	local open = E((t - T.at + 0.2) / 0.16) * (1 - E((t - T.bite + 0.03) / 0.07))
	if drink then open = 0.22 * up end
	local jaw = drink and 0 or 0.26 * abs(sin(CurTime() * 6.5)) * chew
	mien.probe = 0.3 * w * (1 - up)
	mien.grimace = 0.3 * Bump(t, T.bite - 0.03, 0.22) * w
	mien.squint = (drink and 0.6 * up or 0) * w
	return mien, max((drink and open or 0.85 * open), jaw) * w, (drink and 0.55 * up or 0.2 * chew) * w
end

local function HandOf(ply, side)
	local b = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	local m = b and ply:GetBoneMatrix(b)
	if m then return m:GetTranslation(), m:GetAngles() end
end

local function Put(m, pos, ang)
	m:SetPos(pos) m:SetAngles(ang)
	m:SetRenderOrigin(pos) m:SetRenderAngles(ang)
	m:SetupBones()
	m:DrawModel()
end

EAT.draw = function(ply, c, t)
	local wep, it = c.wpn, c.it
	if not it or not IsValid(wep) or not c.n or FrameNumber() - c.n > 1 then return end
	local pos, ang = HandOf(ply, "R")
	local bites = wep:GetBites()
	-- (all of it is in the mouth)
	if pos and not (bites >= it.n and not it.left and not it.still) then
		local m = wep.FoodModel and wep:FoodModel()
		if IsValid(m) then
			EA.Show(m, it, min(bites, it.n), c.info ~= "" and t < T.open + 0.3)
			Put(m, EA.Place(wep, it, pos, ang))
		end
	end
	if it.kind ~= "dip" then return end
	local lp, la = HandOf(ply, "L")
	if not lp then return end
	local grip, up, side = lp + la:Forward() * 3.7 + la:Right() * 1.15, la:Up(), la:Right()
	if it.spoon then
		local m = C.Model(c, "spoon", F .. "spoon.mdl")
		if m then Put(m, grip, side:AngleEx(up)) end
		local load = (c.scoop or 0) > 0 and C.Model(c, "load", F .. "spoonful.mdl")
		if load then Put(load, grip + up * 4.9 + side * 0.05, side:AngleEx(up)) end
	elseif (c.scoop or 0) > 0 then
		local at = lp + la:Forward() * 6.6 + side * 1.1
		render.SetColorMaterial()
		local lit = Lit(at, 222, 172, 82)
		render.DrawSphere(at, 0.42, 8, 8, lit) render.DrawSphere(at + up * 0.35, 0.34, 8, 8, lit)
	end
end

-- is it drawn by this just now, and not by the weapon?
function EA.Draws(ply)
	local c = ply.hgCraft
	return c ~= nil and c.name == "eat" and c.n ~= nil and FrameNumber() - c.n <= 1 and (c.w or 0) > 0
end

-- the own eyes go along with the head, but stay free
local function Along(ply, view)
	local c = ply.hgCraft
	if not c or c.name ~= "eat" or not c.it or not view.angles then return end
	if hg.ThroughOwnEyes and not hg.ThroughOwnEyes() then return end
	local t, w = CurTime() - c.at, c.w or 0
	local up, chew, tear = c.up2 or 0, c.chew or 0, Bump(t, T.bite, 0.28)
	local p, y, r = 0, 0, 0
	if c.it.kind == "drink" then
		p = (c.it.hot and -5 or -13) * up + 1.4 * sin(clamp((t - T.at) / 0.6, 0, 1) * pi * 3) * up
	else
		local side = (c.was or 0) % 2 == 0 and 1 or -1
		p = 3 * up - 3 * tear + 0.3 * sin(CurTime() * 13) * chew
		if c.it.kind ~= "dip" then y, r = 1.8 * tear * side, 1.6 * tear * side end
	end
	view.angles.p = clamp(view.angles.p + p * w, -89, 89)
	view.angles.y = view.angles.y + y * w
	view.angles.r = view.angles.r + r * w
end
hook.Add("PostHGCalcView", "hg_eating", Along)
hook.Add("PostPostHGCalcView", "hg_eating", Along)
