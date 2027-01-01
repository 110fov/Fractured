-- How the big two-handed ones are swung (sh_heavy_swing.lua: which, when and what it does).
-- The poses are those of the mace (cl_mace_pose.lua): where the upper hand is, where the head
-- points. On top of that the upper hand slides down the handle to the other one as the blow comes
-- round, the side it strikes with always leads, and whoever has the left hand on top (sledgehammer,
-- pickaxe) does all of it the other way round.
--
-- Between the blows it lies in the hands the way its own model has it. So everything here is
-- weighed against that: 0 as the model has it, 1 as it is posed.
--
-- heavy_pose_test <right|left|over|low|chop> <0..2> [full] | off   holds one moment of a swing

hg = hg or {}
hg.HeavySwing = hg.HeavySwing or {}
local V = hg.HeavySwing
local H, K -- hg.FracHands, hg.MacePose.Kit
local IsValid, CurTime, FrameNumber = IsValid, CurTime, FrameNumber

local PALM = Vector(3.5, -1.52, 0) -- the middle of the closed fist, in the hand

local function Smooth(x)
	x = math.Clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

---------------------------------------------------------------------------
-- the swings, once for the right hand on top and once for the left
---------------------------------------------------------------------------
local SETS
local EX, EY, EZ = 20, 21, 22

-- the side it strikes with looks where the head is going
local function Edges(keys, first)
	local a, b, last = {}, {}, nil
	for i, k in ipairs(keys) do
		if k.t <= 1.2 or not last then
			local h = first and i == 1 and 0.2 or 0.04
			local t0, t1 = math.max(k.t - (i == 1 and 0 or h), keys[1].t), k.t + h
			K.Along(keys, t0, a)
			K.Along(keys, t1, b)
			local v = Vector(b[1] - a[1], b[2] - a[2], b[3] - a[3]) + Vector(b[4] - a[4], b[5] - a[5], b[6] - a[6]) * 20
			local d = Vector(k[4], k[5], k[6])
			v = v - d * v:Dot(d)
			if v:Length() > 0.05 or not last then
				v:Normalize()
				last = v
			end
		end
		k[EX], k[EY], k[EZ] = last.x, last.y, last.z
	end
	-- the first moment of a short one is still how it is held: as it will be when it is wound up
	if not first then keys[1][EX], keys[1][EY], keys[1][EZ] = keys[2][EX], keys[2][EY], keys[2][EZ] end
end

local FLIP = { [2] = true, [5] = true, [9] = true, [12] = true, [17] = true, [EY] = true }
local function Mirror(keys, step)
	local out = {}
	for i, k in ipairs(keys) do
		local q = { t = k.t }
		for j = 1, K.N do q[j] = FLIP[j] and -k[j] or k[j] end
		if step then q[K.ST] = -q[K.ST] end
		out[i] = q
	end
	return out
end

-- Swords: not a weight that is thrown round but an edge that is drawn through. The hilt beside the
-- cheek or behind the hip, the arms go long, the point leads far round and the blade ends low at the
-- other side, where the next cut begins
local function SwordKeys()
	local function P(t, p, d)
		local len = math.sqrt(d[1] ^ 2 + d[2] ^ 2 + d[3] ^ 2)
		local k = { t = t, p[1], p[2], p[3], d[1] / len, d[2] / len, d[3] / len, K.WIND[1][1][7], 1 }
		for j = 9, K.N do k[j] = 0 end
		return k
	end
	local short = {
		-- level, from the right cheek
		{
			P(0.02, { 10, 7, -7 }, { 0.35, 0.15, 0.92 }), P(0.46, { 4.5, 9.5, 0.5 }, { -0.35, 0.3, 0.89 }), P(0.8, { 12.5, 8, -2.5 }, { 0.35, 0.9, 0.28 }),
			P(1, { 18, 2, -6 }, { 0.97, 0.22, -0.06 }), P(1.12, { 15.5, -4.5, -9 }, { 0.55, -0.8, -0.22 }), P(1.3, { 9, -9, -10.5 }, { -0.35, -0.92, -0.15 }), P(1.62, { 9.5, -3, -9 }, { 0.2, -0.5, 0.84 }),
		},
		-- and back, from the left one
		{
			P(0.02, { 9.5, 0, -7 }, { 0.3, -0.35, 0.89 }), P(0.46, { 5.5, -5.5, -1 }, { -0.4, -0.45, 0.8 }), P(0.8, { 12.5, -4, -3 }, { 0.4, -0.9, 0.2 }),
			P(1, { 18, 5, -6.5 }, { 0.97, -0.2, -0.06 }), P(1.12, { 15, 10.5, -8 }, { 0.5, 0.84, -0.2 }), P(1.3, { 8.5, 13, -8.5 }, { -0.3, 0.94, -0.15 }), P(1.62, { 9.5, 9, -9 }, { 0.2, 0.5, 0.84 }),
		},
		-- down the middle, both arms out
		{
			P(0.02, { 10, 5, -5 }, { 0.3, 0.1, 0.95 }), P(0.46, { 6, 4, 5 }, { -0.72, 0.06, 0.69 }), P(0.8, { 14, 3, 4.5 }, { 0.35, 0.03, 0.94 }),
			P(1, { 19.5, 2, -4.5 }, { 0.99, 0, 0.12 }), P(1.12, { 18, 1.5, -10 }, { 0.92, -0.02, -0.4 }), P(1.32, { 15.5, 1.5, -13 }, { 0.86, -0.03, -0.5 }), P(1.64, { 12, 4, -11 }, { 0.8, 0.06, 0.6 }),
		},
		-- up from the left hip to the right shoulder
		{
			P(0.02, { 9.5, -2, -10 }, { 0.2, -0.6, 0.4 }), P(0.46, { 6, -6, -13 }, { -0.5, -0.6, -0.62 }), P(0.8, { 12.5, -3, -12 }, { 0.5, -0.6, -0.62 }),
			P(1, { 18.5, 4, -6 }, { 0.96, -0.02, 0.28 }), P(1.12, { 15.5, 9, 0.5 }, { 0.45, 0.5, 0.74 }), P(1.3, { 9, 12, 3.5 }, { -0.35, 0.55, 0.76 }), P(1.62, { 9.5, 8.5, -6 }, { 0.15, 0.3, 0.94 }),
		},
		-- from the right shoulder through them to the left hip
		{
			P(0.02, { 9.5, 8, -4 }, { 0.2, 0.25, 0.94 }), P(0.46, { 4, 9, 4 }, { -0.55, 0.3, 0.78 }), P(0.8, { 12, 7.5, 3 }, { 0.4, 0.5, 0.77 }),
			P(1, { 18, 2, -5.5 }, { 0.96, 0, -0.22 }), P(1.12, { 14.5, -4, -12 }, { 0.5, -0.55, -0.67 }), P(1.3, { 9, -8, -14.5 }, { -0.1, -0.72, -0.69 }), P(1.62, { 10, -2, -11 }, { 0.35, -0.4, 0.85 }),
		},
		-- the point: the hilt back to the ribs on the right, then both arms and the shoulder behind it
		{
			P(0.02, { 10, 5, -8 }, { 0.6, 0.1, 0.8 }), P(0.46, { 4.5, 8.5, -7 }, { 0.96, -0.2, 0.08 }), P(0.8, { 12.5, 5, -6.4 }, { 0.98, -0.1, 0.04 }),
			P(1, { 20, 2, -5.5 }, { 0.995, 0, 0.02 }), P(1.12, { 21, 1.6, -5.4 }, { 0.995, 0, 0 }), P(1.3, { 14, 4, -7 }, { 0.97, -0.05, 0.14 }), P(1.62, { 10, 5.5, -9 }, { 0.6, 0.02, 0.8 }),
		},
		-- from the left shoulder through them to the right hip
		{
			P(0.02, { 9.5, -1, -4 }, { 0.2, -0.3, 0.93 }), P(0.46, { 5, -5, 3 }, { -0.55, -0.4, 0.74 }), P(0.8, { 12.5, -2.5, 2.5 }, { 0.4, -0.55, 0.74 }),
			P(1, { 18, 4.5, -6 }, { 0.96, 0, -0.22 }), P(1.12, { 14.5, 10, -11 }, { 0.5, 0.6, -0.62 }), P(1.3, { 9, 13, -13.5 }, { -0.1, 0.76, -0.64 }), P(1.62, { 10, 8, -10.5 }, { 0.35, 0.4, 0.85 }),
		},
	}
	local full = {
		{
			P(0, { 2, 11.5, -2 }, { -0.85, 0.35, 0.4 }), P(0.45, { 6.5, 13, -3.5 }, { -0.3, 0.94, 0.15 }), P(0.78, { 13.5, 10, -5 }, { 0.5, 0.86, 0.05 }),
			P(1, { 19, 1.5, -6 }, { 0.98, -0.14, -0.04 }), P(1.13, { 14, -7.5, -8 }, { 0.2, -0.97, -0.08 }), P(1.34, { 6.5, -10, -8.5 }, { -0.75, -0.65, 0 }), P(1.68, { 8.5, -5, -9 }, { 0, -0.6, 0.8 }),
		},
		{
			P(0, { 3, -7.5, -2 }, { -0.85, -0.4, 0.36 }), P(0.45, { 8, -7.5, -3.5 }, { -0.25, -0.95, 0.15 }), P(0.78, { 14, -3, -5 }, { 0.55, -0.83, 0.05 }),
			P(1, { 19, 5.5, -6 }, { 0.98, 0.16, -0.04 }), P(1.13, { 13.5, 13, -8 }, { 0.2, 0.97, -0.08 }), P(1.34, { 6.5, 14.5, -8 }, { -0.65, 0.75, 0.05 }), P(1.68, { 8.5, 10.5, -9 }, { 0.05, 0.6, 0.8 }),
		},
		{
			P(0, { 1.5, 4.5, 6.5 }, { -0.93, 0.05, 0.35 }), P(0.5, { 10, 4, 8 }, { -0.3, 0.04, 0.95 }), P(0.78, { 17, 3, 5 }, { 0.55, 0.02, 0.83 }),
			P(1, { 19.5, 2, -4 }, { 0.99, 0, -0.1 }), P(1.14, { 16.5, 1.5, -12.5 }, { 0.7, -0.03, -0.71 }), P(1.38, { 14, 1.5, -16 }, { 0.42, -0.05, -0.9 }), P(1.72, { 12, 4.5, -12 }, { 0.9, 0.2, 0.3 }),
		},
		{
			P(0, { 1.5, 10.5, -14 }, { -0.86, 0.3, -0.4 }), P(0.45, { 6.5, 10.5, -16.5 }, { -0.1, 0.45, -0.88 }), P(0.78, { 13.5, 7, -13.5 }, { 0.8, 0.2, -0.56 }),
			P(1, { 18.5, 3.5, -6.5 }, { 0.9, -0.05, 0.42 }), P(1.13, { 15.5, 0, 2 }, { 0.3, -0.25, 0.92 }), P(1.34, { 9.5, -2.5, 5.5 }, { -0.45, -0.4, 0.8 }), P(1.7, { 9.5, 1, -5 }, { 0.1, -0.1, 0.99 }),
		},
	}
	for _, keys in ipairs(short) do Edges(keys, false) end
	for _, keys in ipairs(full) do Edges(keys, true) end
	-- a thrust has no way it cuts: the edge is down
	local function Down(keys)
		for _, k in ipairs(keys) do
			local d = Vector(k[4], k[5], k[6])
			local e = Vector(0, 0, -1) + d * d.z
			if e:LengthSqr() < 0.01 then e = Vector(1, 0, 0) - d * d.x end
			e:Normalize()
			k[EX], k[EY], k[EZ] = e.x, e.y, e.z
		end
		return keys
	end
	Down(short[6])
	local own = {}
	for i, w in ipairs(K.WIND) do own[i] = w.own end
	-- (these two are put in after the others: Build)
	local stab = Down({
		P(0, { 1.5, 9.5, -6 }, { 0.96, -0.22, 0.08 }), P(0.45, { 5, 9, -6.2 }, { 0.97, -0.17, 0.07 }), P(0.78, { 14, 5, -6 }, { 0.985, -0.08, 0.04 }),
		P(1, { 21.5, 2, -5 }, { 0.995, 0, 0.01 }), P(1.13, { 23, 1.5, -5 }, { 0.995, 0, 0 }), P(1.34, { 17, 3.5, -6.5 }, { 0.98, -0.04, 0.1 }), P(1.7, { 10.5, 5.5, -9 }, { 0.6, 0.02, 0.8 }),
	})
	-- the blood is flicked off: up beside the head, down to the right with a snap, held there, and back
	local flick = {
		P(0.02, { 10, 6, -8 }, { 0.35, 0.15, 0.92 }), P(0.5, { 8.5, 8, -1.5 }, { -0.2, 0.35, 0.9 }), P(0.8, { 12, 10.5, -6 }, { 0.6, 0.55, 0.55 }),
		P(1, { 12.5, 12.5, -12 }, { 0.55, 0.62, -0.56 }), P(1.12, { 12.2, 13, -12.8 }, { 0.5, 0.6, -0.64 }), P(1.34, { 12, 12.8, -12.6 }, { 0.52, 0.6, -0.61 }), P(1.7, { 10.5, 8, -10 }, { 0.4, 0.2, 0.88 }),
	}
	Edges(flick, false)
	return { short = short, full = full, own = own, stab = stab, flick = flick }
end

-- slanting down from the shoulder with everything behind it: half from the side, half from above
local function Slant(a, b)
	local out, x, y = {}, {}, {}
	for i, t in ipairs({ 0, 0.45, 0.78, 1, 1.13, 1.34, 1.7 }) do
		K.Along(a, t, x)
		K.Along(b, t, y)
		local k = { t = t }
		for j = 1, K.N do k[j] = ((x[j] or 0) + (y[j] or 0)) * 0.5 end
		local len = math.sqrt(k[4] ^ 2 + k[5] ^ 2 + k[6] ^ 2)
		if len > 0.01 then for j = 4, 6 do k[j] = k[j] / len end end
		out[i] = k
	end
	Edges(out, true)
	return out
end

local function Build()
	K = hg.MacePose and hg.MacePose.Kit
	if not K then return end
	H = hg.FracHands
	for _, keys in ipairs(K.SWING) do Edges(keys, false) end
	for _, keys in ipairs(K.FULL) do Edges(keys, true) end
	local right = { short = K.SWING, full = K.FULL, own = {} }
	for i, w in ipairs(K.WIND) do right.own[i] = w.own end
	-- (from the right with the left hand on top is from the left with the right one on top)
	local left = { short = {}, full = {}, own = {} }
	local as = { 2, 1, 3, 4 }
	for i = 1, 3 do left.short[i] = Mirror(K.SWING[as[i]], as[i] < 3) end
	-- (the chop from the right shoulder and the rising one from the left hip stay on their side)
	left.short[4], left.short[5] = K.SWING[4], K.SWING[5]
	for i = 1, 4 do
		left.full[i] = Mirror(K.FULL[as[i]], as[i] < 3)
		local o = right.own[as[i]]
		left.own[i] = { o[1], -o[2], o[3] }
	end
	SETS = { R = right, L = left, sword = SwordKeys() }
	for _, set in pairs(SETS) do
		local full, own = {}, set.own
		for i = 1, 4 do full[i] = set.full[i] end
		full[5] = Slant(full[1], full[3])
		set.full = full
		own[5] = { (own[1][1] + own[3][1]) / 2, (own[1][2] + own[3][2]) / 2, (own[1][3] + own[3][3]) / 2 }
		if set.stab then
			full[6], full[7] = set.stab, Slant(full[2], full[3])
			own[6], own[7] = { 6, -1, 0.5 }, { 8, 0.5, -4 }
		end
	end
	return true
end

local function SetOf(wep) local geo = wep.HeavyGeo return SETS[geo.sword and "sword" or geo.lead or "R"] end

---------------------------------------------------------------------------
-- when it is ours
---------------------------------------------------------------------------
function V.Can(wep, owner)
	owner = owner or wep:GetOwner()
	if not wep.HeavyGeo or not IsValid(owner) or not owner:IsPlayer() or not owner:Alive() then return false end
	if hg.GetCurrentCharacter(owner) ~= owner or owner:InVehicle() or owner.suiciding or hg.ArmLimp(owner, "R") then return false end
	if (wep.hgTossHand or 0) > CurTime() or owner:GetNWFloat("MH_Kill", 0) > CurTime() then return false end
	return owner:GetActiveWeapon() == wep and not owner.hgPull and (SETS or Build()) and true or false
end

-- there is something of it to see now
function V.On(wep, owner)
	local st = wep.hvSt
	if not st then return false end
	if not V.Can(wep, owner) then wep.hvSt = nil return false end
	return (st.act or st.w > 0.004 or CurTime() - (st.busyAt or 0) < 0.1) and true or false
end

local function State(wep)
	local st = wep.hvSt
	if st and CurTime() - st.at > 0.5 and FrameNumber() - st.frame > 3 then st = nil end
	if not st then
		st = { at = CurTime(), frame = FrameNumber(), w = 0, left = 1, seed = math.Rand(0, 100) }
		wep.hvSt = st
	end
	return st
end

function V.Swing(wep, dir, full, hit, len)
	local st = State(wep)
	local set = SetOf(wep)
	local keys = full and set.full[dir] or set.short[dir] or set.short[1]
	st.act = { keys = keys, dir = dir, full = full, t = 0, hit = hit, len = math.max(len, hit + 0.3), own = full and set.own[dir] or nil }
end

function V.Stop(wep)
	if wep.hvSt then wep.hvSt.act = nil end
end

-- it landed (your own client): bites and goes on, or jumps back off something hard
function V.Struck(wep, soft, thrown)
	local st = wep.hvSt
	local act = st and st.act
	if not act or not V.On(wep) then return end
	if act.hold then return true end
	local up = act.full and act.dir == V.LOW
	local pow = (act.full and 1.4 or 1) * math.Clamp(0.75 + (wep.weight or 1) * 0.12, 0.8, 1.2) * (up and 1.25 or 1)
	if soft then act.hold = 0.045 + 0.045 * pow else act.hold, act.back = thrown and 0.03 or 0.06, thrown and 0.3 or 0.2 end
	st.stopAt, st.stopPow = CurTime() + math.max(act.hit - act.t, 0) * 0.2, pow * (soft and 0.8 or 1.35)
	util.ScreenShake(wep:GetPos(), (soft and 2 or 3.5) + 2.5 * pow, 24, 0.24, 60)
	return true
end

-- 0..2 through the attack, 1 is on what it hits
-- (not even in time: drawn back, a moment of rest, then faster and faster, cl_melee_body.lua)
local function Phase(act)
	return hg.MeleeBody.Warp(act.t < act.hit and act.t / act.hit or 1 + (act.t - act.hit) / (act.len - act.hit), act.full)
end

local function Advance(act, dt)
	if act.hold then
		-- the blow counts from the moment it can land: the picture catches up at once
		if act.t < act.hit and not act.stopped then act.t = math.min(act.t + dt * 5, act.hit) return end
		act.stopped = true
		if act.hold > 0 then act.hold = act.hold - dt act.t = act.t + dt * 0.06 return end
		if act.back then
			act.back = act.back - dt
			act.t = math.max(act.t - dt * 0.85, 0)
			if act.back <= 0 then act.over = true end
			return
		end
	end
	act.t = act.t + dt
	if act.t >= act.len then act.over = true end
end

---------------------------------------------------------------------------
-- where it is now: a pose, and how much of it
---------------------------------------------------------------------------
local function Charge(wep)
	local CH = hg.MeleeCharge
	if not CH or not CH.Read then return end
	local kind, start = CH.Read(wep)
	if kind == 0 then return end
	return math.Clamp((CurTime() - start) / wep.MeleeCharge.wind, 0, 1)
end

-- blood on a sword after it cut somebody: a moment later it is flicked off
local function Wet(wep, ply)
	if not wep.HeavyGeo.sword then return end
	local wet, now = wep:GetNWFloat("hgWet", 0), CurTime()
	if wet == 0 or wep.hgFlicked == wet or now - wet > 9 or now - wet < 1.5 then return end
	if now - (wep.GetLastAttack and wep:GetLastAttack() or 0) < 1.5 or wep.GetBlocking and wep:GetBlocking() or wep.hgDraw or ply:GetVelocity():Length2D() > 230 or Charge(wep) then return end
	return wet
end
local function Shaken(wep, ply)
	local ea = Angle(0, ply:EyeAngles().y, 0)
	local at = ply:EyePos() + ea:Forward() * 26 + ea:Right() * 24 - Vector(0, 0, 34)
	sound.Play("weapons/tfa_l4d_mw2019/katana/katana_swing_miss" .. math.random(2) .. ".wav", at, 60, math.random(112, 122), 0.5)
	timer.Simple(0.12, function() sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", at - Vector(0, 0, 24), 52, math.random(140, 165), 0.22) end)
	for i = 1, 3 do
		local way = ea:Forward() * math.Rand(0.1, 0.7) + ea:Right() * math.Rand(0.2, 0.9) - Vector(0, 0, 1)
		util.Decal("Blood", at, at + way * 90, ply)
	end
end

-- what the body does in it: the short one from below comes up from the left hip
local function BodyKind(dir, full) if dir == 7 then return hg.MeleeBody.CHOPLEFT end return not full and dir == V.LOW and hg.MeleeBody.LOWLEFT or dir end
local sum = {}
-- the pose is left in sum; w, a name for what is going on, how long it takes to come over to it
local function Target(wep, ply, st, dt, own)
	local now, N = CurTime(), K.N
	if V.Test and ply == LocalPlayer() then
		local set = SetOf(wep)
		local t = V.Test
		K.Along((t.full and set.full or set.short)[t.dir], t.t, sum)
		hg.MeleeBody.Follow(st, BodyKind(t.dir, t.full), t.full and t.t < 1 and 0.5 + 0.5 * t.t or t.t, t.full and 1.05 or 0.72, 1)
		return 1, "test", 0.15
	end
	local act = st.act
	if act then
		Advance(act, dt)
		if act.over then st.act, act = nil, nil end
	end
	if act then
		local ph = Phase(act)
		K.Along(act.keys, ph, sum)
		hg.MeleeBody.Whip(K.Along, act.keys, ph, sum, 4, 5, 6, EX, EY, EZ)
		hg.MeleeBody.Follow(st, BodyKind(act.dir, act.full), act.full and ph < 1 and 0.5 + 0.5 * ph or ph, act.flick and 0.34 or act.full and 1.05 or 0.72, dt)
		if act.flick and not act.done and act.t >= act.hit * 0.86 then act.done = true Shaken(wep, ply) end
		if own and act.own then
			local k = 1 - Smooth(ph / 0.7)
			for j = 1, 3 do sum[j] = sum[j] + act.own[j] * k end
		end
		local w = act.full and 1 or Smooth(ph / 0.32)
		return w * (1 - Smooth((ph - 1.42) / 0.58)), act, act.full and act.hit * 0.45 or 0.12
	end
	local x = Charge(wep)
	if x then
		local dir = math.Clamp(wep.GetSwingDir and wep:GetSwingDir() or 3, 1, wep.HeavyGeo.sword and 7 or 5)
		local set = SetOf(wep)
		local def, o = set.full[dir][1], set.own[dir]
		for j = 1, N do sum[j] = def[j] end
		if own then for j = 1, 3 do sum[j] = sum[j] + o[j] end end
		-- the weight of it: sinks a little further, sways, and begins to shake
		local k = Smooth(x)
		sum[3] = sum[3] + math.sin(now * 1.7 + st.seed) * 0.35
		sum[5] = sum[5] + math.sin(now * 1.1 + st.seed) * 0.03
		sum[4] = sum[4] - 0.1 * k
		local sh = k * k * 0.013
		for j = 4, 6 do sum[j] = sum[j] + (math.sin(now * (31 + j * 3)) + math.sin(now * (23 + j * 5) + j)) * sh end
		sum[2] = sum[2] + math.sin(now * 37) * sh * 4
		-- the body goes further round the longer it is held
		hg.MeleeBody.Follow(st, BodyKind(dir, true), 0.5 * Smooth(math.min(x * 1.35, 1)), 0.9 + 0.3 * k, dt)
		-- most of the way at once, the last of it slowly
		return Smooth(math.min(x * 1.35, 1)) * 0.92 + 0.08 * k, "wind" .. dir, 0.28
	end
	-- nothing: back into the hands
	hg.MeleeBody.Follow(st, nil, 0, 0, dt)
	-- (nothing shown yet, and perhaps nothing by any weapon: sum is empty the first time)
	for j = 1, N do sum[j] = st.shown and st.shown[j] or 0 end
	return 0, "none", 0.26
end

local function Show(wep, ply)
	local st = State(wep)
	local now, frame = CurTime(), FrameNumber()
	if st.shown and st.n == frame then return st.shown, st end
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at, st.frame, st.n = now, frame, frame
	local own = hg.InOwnEyes and hg.InOwnEyes(ply)
	local w, token, over = Target(wep, ply, st, dt, own)
	local N = K.N
	local shown = st.shown
	if token ~= st.token then
		-- whatever begins, begins from where the hands are
		if shown and st.w > 0.02 then
			st.off, st.offAt, st.offLen = {}, now, over
			for j = 1, N do st.off[j] = shown[j] - sum[j] end
			st.off.w = st.w - w
		else st.off = nil end
		st.token = token
	end
	if token ~= "none" then st.busyAt = now end
	if not shown then shown = {} st.shown = shown end
	local k = st.off and 1 - Smooth((now - st.offAt) / st.offLen) or 0
	if k <= 0 then st.off = nil end
	for j = 1, N do shown[j] = sum[j] + (st.off and st.off[j] * k or 0) end
	st.w = math.Clamp(w + (st.off and st.off.w * k or 0), 0, 1)
	-- the shudder after it struck something
	local at = st.stopAt
	if at then
		local t = now - at
		if t > 0.5 or t < -0.5 then st.stopAt = nil elseif t >= 0 then
			local p = (st.stopPow or 1) * math.exp(-t * 11)
			shown[1] = shown[1] - 0.7 * p * math.exp(-t * 6)
			shown[5] = shown[5] + math.sin(t * 78) * 0.045 * p
			shown[6] = shown[6] + math.sin(t * 92 + 0.6) * 0.05 * p
		end
	end
	return shown, st
end

-- lean, twist, drop, roll, step, nod for hg.BodyDip (cl_item_hands.lua)
function V.Body(wep)
	local st = wep.hvSt
	if not st or not st.shown or not st.body then return end
	return hg.MeleeBody.Give(st.body, 1)
end

---------------------------------------------------------------------------
-- onto the arms
---------------------------------------------------------------------------
-- the angle that takes a onto wa and, as well as it can, b onto wb
local function Basis(a, b, wa, wb)
	b = b - a * a:Dot(b)
	wb = wb - wa * wa:Dot(wb)
	b:Normalize()
	wb:Normalize()
	local m, w = Matrix(), Matrix()
	m:SetForward(a) m:SetRight(-b) m:SetUp(a:Cross(b))
	w:SetForward(wa) w:SetRight(-wb) w:SetUp(wa:Cross(wb))
	return w * m:GetInverseTR()
end

-- the same turn, only so much of it
local function Part(m, w)
	if w >= 1 then return m:GetAngles() end
	local f, l, u = m:GetForward(), -m:GetRight(), m:GetUp()
	local c = math.Clamp((f.x + l.y + u.z - 1) * 0.5, -1, 1)
	local axis = Vector(l.z - u.y, u.x - f.z, f.y - l.x)
	local out = Angle()
	if axis:LengthSqr() < 0.000001 then return out end
	axis:Normalize()
	out:RotateAroundAxis(axis, math.deg(math.acos(c)) * w)
	return out
end

-- a fist round a thin handle
local function Fist(ply, side, w)
	H.Fingers(ply, side, { -62, -76, -52, w = w, tuck = 0.85 })
end

-- where on the handle each hand is (inches towards the head from where the right hand lies at rest)
local function Grips(geo, c)
	c = math.Clamp(c, 0, 1)
	return Lerp(c, 0, geo.r), Lerp(c, geo.l, geo.l2)
end

function V.Hands(wep, ply, ent)
	if ent ~= ply or not V.Can(wep, ply) then return end
	local st = wep.hvSt
	local wet = not (st and (st.act or st.token ~= "none")) and Wet(wep, ply)
	if wet then
		wep.hgFlicked = wet
		st = State(wep)
		st.act = { keys = SetOf(wep).flick, dir = V.CHOP, flick = true, t = 0, hit = 0.42, len = 1.25 }
	end
	if not st and not (V.Test and ply == LocalPlayer()) and not Charge(wep) then return end
	local fr = H.Frame(ply)
	if not fr then return end
	local s
	s, st = Show(wep, ply)
	local w = st.w
	if w <= 0.004 then
		st.D = nil
		if not st.act and st.token == "none" then wep.hvSt = nil end
		return
	end
	local geo = wep.HeavyGeo

	local tr = hg.eyeTrace(ply, 36, ply)
	if not tr then return end
	local eye, ea = tr.StartPos, Angle(ply:EyeAngles())
	ea.r = 0
	ea.p = math.Clamp(ea.p, -60, 55)
	local f, r, u = ea:Forward(), ea:Right(), ea:Up()
	-- looking round, it comes along a little late
	if ply == LocalPlayer() and hg.InOwnEyes and hg.InOwnEyes(ply) and angle_difference then
		local a = angle_difference
		eye = eye + r * math.Clamp(a.y * 1.6, -2, 2) + u * math.Clamp(a.p * 1.6, -2, 2)
		local _, ang = LocalToWorld(vector_origin, Angle(math.Clamp(a.p * 4, -7, 7), math.Clamp(a.y * 4, -7, 7), 0), vector_origin, ea)
		f, r, u = ang:Forward(), ang:Right(), ang:Up()
	end

	local at = eye + f * s[1] + r * s[2] + u * s[3] -- the upper palm
	local d = f * s[4] + r * s[5] + u * s[6]
	d:Normalize()
	local e = f * s[EX] + r * s[EY] + u * s[EZ]
	e = e - d * e:Dot(d)
	if e:LengthSqr() < 0.01 then e = d:Cross(r) end
	e:Normalize()

	local gr, gl = Grips(geo, s[K.CL])
	local top = geo.lead == "L" and "L" or "R"
	local low = top == "R" and "L" or "R"
	local gap = math.abs(gr - gl)
	st.left = math.Approach(st.left, K.LeftFree(ply) and 1 or 0, FrameTime() / 0.22)
	local lw = Smooth(st.left)
	-- both hands have to get there: the whole of it comes nearer otherwise
	for _ = 1, 3 do
		local o = at - fr[top]
		local len = o:Length()
		if len > K.ARM then at = at - o * ((len - K.ARM) / len) end
		o = at - d * gap - fr[low]
		len = o:Length()
		if len > K.ARM then at = at - o * ((len - K.ARM) / len * 0.85) end
	end
	local pr = top == "R" and at or at - d * gap
	local pl = top == "R" and at - d * gap or at

	local left = r * -1
	local pos, ang = K.Hold(ply, fr, "R", pr, d, left, e)
	ply.lerp_rh = 1
	H.Place(ply, wep, "R", pos, ang, w)
	Fist(ply, "R", w)
	if lw > 0.01 then
		local lp, la = K.Hold(ply, fr, "L", pl, d, left, e)
		ply.lerp_lh = 1
		H.Place(ply, wep, "L", lp, la, w * lw)
		Fist(ply, "L", w * lw)
		wep.lhandik = true
	end

	-- how it lies in that hand, against how its model has it there
	local m = Matrix()
	m:SetAngles(ang)
	local inv = m:GetInverseTR()
	local mb = Matrix()
	mb:SetTranslation(d)
	local a1 = (inv * mb):GetTranslation()
	mb:SetTranslation(e)
	local e1 = (inv * mb):GetTranslation()
	st.turn = Basis(geo.axis, geo.edge, a1, e1)
	st.gr = gr
	st.D = true
end

-- the model hangs on the right hand as it always does; moved from there to how it is held now
-- (weapon_melee.lua, DrawWorldModel2)
function V.Model(wep, model, hand)
	local st, geo = wep.hvSt, wep.HeavyGeo
	if not st or not st.D or st.w <= 0.004 then return end
	local w = st.w
	-- the middle of the fist on the handle
	local rest = geo.line + geo.axis * (Vector(3.4, 0.9, 0):Dot(geo.axis))
	local from, to = rest + geo.axis * (st.gr * w), LerpVector(w, rest, PALM)
	local a, b, back = Matrix(), Matrix(), Matrix()
	a:SetTranslation(to)
	a:SetAngles(Part(st.turn, w))
	b:SetTranslation(-from)
	local h = Matrix()
	h:SetTranslation(hand:GetTranslation())
	h:SetAngles(hand:GetAngles())
	local x = h * a * b * h:GetInverseTR()
	for i = 0, model:GetBoneCount() - 1 do
		local bm = model:GetBoneMatrix(i)
		if bm then model:SetBoneMatrix(i, x * bm) end
	end
end

-- your eyes go a little with the head of it
function V.View(wep)
	local st = wep.hvSt
	local s = st and st.shown
	if not s or not V.On(wep) then return end
	local y, z = (s[2] + s[5] * 21) * st.w, (s[3] + s[6] * 21) * st.w
	local oy, oz = st.vy or y, st.vz or z
	st.vy, st.vz = y, z
	local dy, dz = math.Clamp(y - oy, -12, 12), math.Clamp(z - oz, -12, 12)
	local k = st.act and 0.05 or 0.022
	ViewPunch(Angle(-dz * k, -dy * k, dy * k * 0.4))
end

local NAMES = { right = 1, left = 2, over = 3, low = 4, chop = 5, stab = 6, chopleft = 7 }
concommand.Add("heavy_pose_test", function(_, _, args)
	local dir = NAMES[args[1] or ""]
	V.Test = dir and { dir = dir, t = tonumber(args[2]) or 1, full = args[3] == "full" } or nil
end)
