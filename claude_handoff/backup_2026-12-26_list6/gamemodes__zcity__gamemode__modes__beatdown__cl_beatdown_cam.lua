local MODE = MODE

-- Beatdown: what the dead are shown, and the three seconds in which somebody loses it.

local K = hg and hg.Kit
if not K then return end
local S = MODE.BeatUI or { feed = {}, num = {} }
MODE.BeatUI = S
local clamp, sin, cos, max, min, exp = math.Clamp, math.sin, math.cos, math.max, math.min, math.exp
local UP = Vector(0, 0, 1)
local B = "ValveBiped.Bip01_"

---------------------------------------------------------------------------
-- cameras for the dead. Each: where from (f, r, u from the chest), at u = 0..1 of
-- its time, t seconds. They go round your own people; nobody steers them
---------------------------------------------------------------------------
local SHOTS = {
	-- round them
	function(u, t, s) local a = math.rad(s.seed * 360 + 95 * u * s.way) return cos(a) * 92, sin(a) * 92, 12 + 10 * u, 62 end,
	-- low, from in front, coming closer
	function(u, t, s) return Lerp(u, 104, 68), 26 * s.way, Lerp(u, -30, -24), 58 end,
	-- over the shoulder
	function(u, t, s) return Lerp(u, -74, -58), 24 * s.way, Lerp(u, 26, 20), 68 end,
	-- down from above
	function(u, t, s) local e = 1 - (1 - u) ^ 2 return Lerp(e, -40, -84), 30 * s.way, Lerp(e, 200, 34), 66 end,
	-- past them
	function(u, t, s) return Lerp(u, 72, -64), 84 * s.way, 4, 60 end,
	-- from far away, like somebody with a long lens
	function(u, t, s) return Lerp(u, 150, 110), 190 * s.way, 26, 34 end,
}
local BOX = Vector(6, 6, 6)
local function Free(from, to, filter)
	local tr = util.TraceHull({ start = from, endpos = to, mins = -BOX, maxs = BOX, mask = MASK_SOLID_BRUSHONLY, filter = filter })
	return tr.StartSolid and 0 or tr.Fraction, tr.HitPos
end
local function Axes(yaw) local a = Angle(0, yaw, 0) return a:Forward(), a:Right() end

local C
local function Next(who, chest, yaw)
	local best, bestF
	local f, r = Axes(yaw)
	-- the first one with room for it, never the same twice
	local tryout = {}
	for i = 1, #SHOTS do if not C or C.i ~= i then table.insert(tryout, math.random(#tryout + 1), i) end end
	for _, i in ipairs(tryout) do
		for _, way in ipairs({ 1, -1 }) do
			local s = { i = i, way = way, seed = math.Rand(0, 1) }
			local x, y, z = SHOTS[i](0.1, 0, s)
			local x2, y2, z2 = SHOTS[i](0.9, 0, s)
			local fr = min((Free(chest, chest + f * x + r * y + UP * z)), (Free(chest, chest + f * x2 + r * y2 + UP * z2)))
			if not bestF or fr > bestF then best, bestF = s, fr end
			if fr > 0.97 then break end
		end
		if bestF > 0.97 then break end
	end
	C = { i = best.i, way = best.way, seed = best.seed, who = who, at = RealTime(), len = math.Rand(4.2, 5.4), chest = Vector(chest), yaw = yaw }
	S.cutAt = RealTime()
end

local function Chest(e)
	local b = e:LookupBone(B .. "Spine2")
	local m = b and e:GetBoneMatrix(b)
	return m and m:GetTranslation() or e:WorldSpaceCenter()
end

function MODE:SpectView(ply, pos, ang, fov)
	if zb.ROUND_STATE ~= 1 or S.intro and S.intro < 9 then return end
	local now, dt = RealTime(), min(RealFrameTime(), 0.1)
	local d = S.died
	-- first your own body on the floor
	if d and now - d.at < 3 then
		C = nil
		local body = ply:GetNWEntity("RagdollDeath")
		if not IsValid(body) then body = hg.GetCurrentCharacter(ply) end
		local at = IsValid(body) and body ~= ply and body:WorldSpaceCenter() or d.pos + UP * 20
		d.look = d.look and LerpVector(1 - exp(-dt * 5), d.look, at) or at
		d.turn = d.turn or math.Rand(0, 360)
		local t = now - d.at
		local a = math.rad(d.turn + t * 16)
		local want = d.look + Vector(cos(a), sin(a), 0) * Lerp(t / 3, 60, 104) + UP * Lerp(t / 3, 22, 66)
		local _, p = Free(d.look + UP * 6, want)
		S.watch = nil
		return { origin = p, angles = (d.look - p):Angle(), fov = 70, drawviewer = true }
	end
	local who = ply:GetNWEntity("spect")
	if not IsValid(who) or who == ply or not who:Alive() then return C and C.view end
	ply:SetPos(who:GetPos())
	local e = hg.GetCurrentCharacter(who)
	if not IsValid(e) then return C and C.view end
	local chest = Chest(e)
	local yaw = who:EyeAngles().y
	if not C or C.who ~= who or now - C.at > C.len then Next(who, chest, yaw) end
	S.watch = who
	-- the camera has weight: it follows late
	C.chest = LerpVector(1 - exp(-dt * 7), C.chest, chest)
	if C.chest:DistToSqr(chest) > 200 * 200 then C.chest = Vector(chest) end
	C.yaw = LerpAngle(1 - exp(-dt * 1.6), Angle(0, C.yaw, 0), Angle(0, yaw, 0)).y
	local t = now - C.at
	local u = clamp(t / C.len, 0, 1)
	u = u * 0.6 + (u * u * (3 - 2 * u)) * 0.4
	local x, y, z, fv = SHOTS[C.i](u, t, C)
	local f, r = Axes(C.yaw)
	local off = f * x + r * y + UP * z
	local fr = Free(C.chest, C.chest + off)
	C.pull = C.pull and Lerp(1 - exp(-dt * (fr < C.pull and 18 or 3)), C.pull, fr) or fr
	-- a hand holds it
	local breathe = Vector(sin(now * 0.9), cos(now * 1.13), sin(now * 1.37)) * 0.8
	local p = C.chest + off * max(C.pull * 0.96, 0.12) + breathe
	local a = (C.chest + UP * 5 - p):Angle()
	a.r = sin(now * 0.7) * 1.2 + (C.i == 2 and 5 * C.way or 0)
	C.view = { origin = p, angles = a, fov = fv, drawviewer = true }
	return C.view
end

-- one picture to the next: ink wiped over the cut
function S.CutPaint(w, h)
	if LocalPlayer():Alive() then C = nil return end
	local t = RealTime() - (S.cutAt or -9)
	if t > 0.34 then return end
	local U = K.U
	local k = t / 0.34
	for i = 1, 5 do
		local y = (i - 1) / 5 * h - U(20)
		local go = clamp(k * 1.5 - i * 0.05, 0, 1)
		local x0, x1 = w * (go ^ 2) * 1.15 - U(30), w * min(0.55 + go, 1) * 1.15
		if x1 > x0 then
			surface.SetDrawColor(8, 7, 7, 255 * (1 - k * 0.4))
			K.Stroke(x0, y, (x1 - x0) * 1.05, h / 5 + U(46), 1, 8, 7, 7, 255 * (1 - k * k))
		end
	end
end

---------------------------------------------------------------------------
-- charging up
---------------------------------------------------------------------------
net.Receive("bd_fury", function()
	local ply, go = net.ReadEntity(), net.ReadBool()
	if not IsValid(ply) then return end
	if ply == LocalPlayer() then
		if go then
			hg.PlayImpactFrames(0.3, VectorRand())
			S.Tint(Color(200, 20, 10), 0.5, 1.6)
			util.ScreenShake(EyePos(), 12, 30, 0.8, 400)
		elseif hg.ShotCamera then
			-- the face first, then down to the fist on the ground, round you while you come
			-- up, right up to you - and thrown back when it goes off
			local way = math.random(2) == 1 and 1 or -1
			local at
				--  time, how far round (deg), distance, height, looks at (above the chest), zoom, tilt
			local PATH = {
				{ 0, 38, 74, 12, 2, 62, 5 }, { 1.2, 14, 60, 6, 3, 56, -3 }, { 1.7, 64, 82, -16, -14, 64, -8 }, { 2.7, 104, 74, -14, -9, 58, -4 },
				{ 3.5, 30, 78, -18, -2, 60, 3 }, { 3.92, 6, 54, -14, 0, 52, 0 }, { 4.1, 4, 92, -20, 0, 78, -2 }, { 4.8, 10, 100, -18, -2, 70, 0 }, { 5.3, 14, 128, 4, -4, 74, 0 },
			}
			hg.ShotCamera(MODE.BD_CHARGE + 1.25, function(p, view, t)
				local f, r = Axes(p:EyeAngles().y)
				local a, b, k = PATH[#PATH], PATH[#PATH], 0
				for i = 1, #PATH - 1 do if t < PATH[i + 1][1] then a, b = PATH[i], PATH[i + 1] k = clamp((t - a[1]) / (b[1] - a[1]), 0, 1) k = k * k * (3 - 2 * k) break end end
				local v = {}
				for i = 2, 7 do v[i] = Lerp(k, a[i], b[i]) end
				local e = hg.GetCurrentCharacter(p)
				local chest = IsValid(e) and Chest(e) or p:GetPos() + UP * 44
				at = at and LerpVector(1 - exp(-min(RealFrameTime(), 0.1) * 10), at, chest) or chest
				local rad = math.rad(v[2] * way)
				local _, pos = Free(at, at + (f * cos(rad) + r * sin(rad)) * v[3] + UP * v[4])
				-- never under the floor
				pos.z = max(pos.z, p:GetPos().z + 7)
				local hit = max(0, 1 - math.abs(t - 1.74) / 0.22) * (t > 1.68 and 1 or 0)
				local off = max(0, 1 - (t - MODE.BD_CHARGE) / 0.7) * (t > MODE.BD_CHARGE and 1 or 0)
				local j = 0.55 * clamp((t - 2.9) / 1, 0, 1) * (t < MODE.BD_CHARGE and 1 or 0) + 2.4 * hit + 3.2 * off
				view.origin = pos + VectorRand() * j
				view.angles = (at + UP * v[5] - pos):Angle()
				view.angles.r = v[7] * way
				view.fov = v[6]
			end)
		end
	end
	if go then ply:EmitSound("ambient/explosions/explode_" .. math.random(7, 9) .. ".wav", 85, 128, 0.7) else ply:EmitSound("ambient/levels/labs/electric_explosion5.wav", 78, 46, 0.55) end
end)

local em
local STRIKE = 1.70
local nextAura = 0
hook.Add("Think", "Beatdown_Aura", function()
	if RealTime() < nextAura then return end
	nextAura = RealTime() + 0.05
	if not MODE.BDActive() then if em then em:Finish() em = nil end return end
	for _, p in player.Iterator() do
		if p:Alive() then
			local ch, fury = hg.BeatdownCharge(p), p:GetNWFloat("bd_fury", 0) - CurTime()
				-- the fist goes into the ground
				if ch and ch >= STRIKE and ch < STRIKE + 0.4 and p.bdStruck ~= p:GetNWFloat("bd_charge", 0) then
					p.bdStruck = p:GetNWFloat("bd_charge", 0)
					local f = Angle(0, p:EyeAngles().y, 0)
					local at = p:GetPos() + f:Forward() * 17 + f:Right() * 4
					local fx = EffectData()
					fx:SetOrigin(at)
					util.Effect("hg_supply_land", fx)
					util.Decal("Impact.Concrete", at + UP * 8, at - UP * 12, p)
					sound.Play("physics/concrete/boulder_impact_hard" .. math.random(1, 4) .. ".wav", at, 82, 92, 0.8)
					util.ScreenShake(at, 9, 26, 0.5, 500)
				end
			if (ch and ch < MODE.BD_CHARGE or fury > 0) and p:GetPos():DistToSqr(EyePos()) < 2200 * 2200 then
				em = em or ParticleEmitter(p:GetPos())
				em:SetPos(p:GetPos())
				local own = p == LocalPlayer() and fury > 0
				if ch and ch < MODE.BD_CHARGE then
					-- drawn in along the floor, and up round them
					local k = ch / MODE.BD_CHARGE
					for _ = 1, 2 + math.floor(k * 4) do
						local a = math.Rand(0, math.pi * 2)
						local out = Vector(cos(a), sin(a), 0)
						local q = em:Add("particle/particle_smokegrenade", p:GetPos() + out * math.Rand(50, 90) + UP * 3)
						if q then
							q:SetVelocity(out * -math.Rand(120, 210) + Vector(-out.y, out.x, 0) * 90)
							q:SetDieTime(0.45) q:SetStartAlpha(0) q:SetEndAlpha(110 * k + 30)
							q:SetStartSize(12) q:SetEndSize(4) q:SetRoll(math.Rand(0, 360))
							q:SetColor(120, 104, 88)
						end
						local z = em:Add("particle/particle_smokegrenade", p:GetPos() + out * 15 + UP * math.Rand(0, 20))
						if z then
							z:SetVelocity(UP * math.Rand(60, 130 + 120 * k) + out * 8)
							z:SetDieTime(math.Rand(0.35, 0.7)) z:SetStartAlpha(20 + 70 * k) z:SetEndAlpha(0)
							z:SetStartSize(6) z:SetEndSize(math.Rand(10, 20)) z:SetRoll(math.Rand(0, 360))
							z:SetColor(214, 26, 14)
						end
					end
				elseif not own then
					local e = hg.GetCurrentCharacter(p)
					local at = IsValid(e) and e:WorldSpaceCenter() or p:WorldSpaceCenter()
					local q = em:Add("particle/particle_smokegrenade", at + VectorRand() * 10)
					if q then
						q:SetVelocity(UP * math.Rand(40, 90) + p:GetVelocity() * 0.4)
						q:SetDieTime(math.Rand(0.3, 0.6)) q:SetStartAlpha(80) q:SetEndAlpha(0)
						q:SetStartSize(8) q:SetEndSize(math.Rand(12, 20)) q:SetRoll(math.Rand(0, 360))
						q:SetColor(210, 22, 12)
					end
				end
			end
		end
	end
end)

-- the body. It gets into the head first (both hands on it, reeling), then a knee and a fist go
-- to the ground, it heaves for breath down there, comes up shaking with every muscle tight,
-- pulls everything in - and throws it all open.
local function Ease(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function BoneAt(e, name) local b = e:LookupBone(name) if b then return e:GetBoneMatrix(b), b end end

--  time  drop fold twist roll head kneel wide shake
local KEYS = {
	{ 0.00,  0,   0,   0,  0,   0, 0,    0,    0 },
	{ 0.30,  5,  16,  13,  6,  16, 0,    0.5,  0.35 },
	{ 0.72,  7,  25, -15, -8,  26, 0,    0.8,  0.4 },
	{ 1.12,  6,  17,  12,  7,  12, 0.1,  0.9,  0.4 },
	{ 1.48, 11,   4, -24, -3,  -8, 0.5,  1,    0.5 },
	{ 1.70, 21,  45,  16,  2,  10, 1,    1,    0.9 },
	{ 2.10, 21.5,47,  10,  0,  34, 1,    1,    0.45 },
	{ 2.62, 20.5,42,   8,  0,  26, 1,    1,    0.6 },
	{ 3.10, 12,  34,  -5, -3,  24, 0.3,  1.1,  0.9 },
	{ 3.50,  8,  20,   4,  2,  12, 0,    1.2,  1.1 },
	{ 3.86, 14,  38,   0,  0,  24, 0,    1.3,  1.6 },
	{ 4.00,  4, -26,   0,  0, -30, 0,    1.4,  1.2 },
	{ 4.75,  6, -21,   3,  1, -22, 0,    1.4,  0.7 },
	{ 5.10,  5,  -4,   0,  0,  -2, 0,    1,    0.3 },
	{ 5.45,  0,   0,   0,  0,   0, 0,    0,    0 },
}
-- where the hands are: right, left
local HANDS = {
	{ 0.00, "head", "head" }, { 1.10, "head", "head" }, { 1.46, "up", "knee" }, { 1.70, "ground", "knee" }, { 2.62, "ground", "knee" },
	{ 3.12, "sides", "sides" }, { 3.52, "flex", "flex" }, { 3.84, "cross", "cross" }, { 4.00, "open", "open" }, { 4.80, "open", "open" }, { 5.15, "sides", "sides" },
}

local function At(keys, t)
	for i = 1, #keys - 1 do
		if t < keys[i + 1][1] then return keys[i], keys[i + 1], Ease((t - keys[i][1]) / (keys[i + 1][1] - keys[i][1])) end
	end
	return keys[#keys], keys[#keys], 0
end

-- the one on their knees over somebody of their own: how far down they are
local function HelpK(ply)
	local on = IsValid(ply:GetNWEntity("bd_helps"))
	local k = ply.bdHelpK or 0
	if not on and k <= 0 then return 0 end
	local f = FrameNumber()
	if ply.bdHelpF ~= f then
		ply.bdHelpF = f
		k = math.Approach(k, on and 1 or 0, FrameTime() * (on and 3.2 or 4))
		ply.bdHelpK = k
		if on then ply.bdHelpWho = ply:GetNWEntity("bd_helps") end
	end
	return Ease(k)
end

-- what the body does right now, or nil
local function State(ply)
	local t = ply:GetNWFloat("bd_charge", 0) > 0 and hg.BeatdownCharge(ply)
	if t then
		local a, b, k = At(KEYS, t)
		local v = {}
		for i = 2, 9 do v[i] = Lerp(k, a[i], b[i]) end
		-- heavy breathing down there
		local heave = Ease((t - 1.8) / 0.3) * (1 - Ease((t - 3) / 0.4)) * sin((t - 1.8) * 6.4)
		return { t = t, on = Ease(t / 0.18) * (1 - Ease((t - 5.05) / 0.4)), drop = v[2] - heave * 0.8, fold = v[3] - heave * 5, twist = v[4], roll = v[5], head = v[6] + heave * 6, kneel = v[7], wide = v[8], shake = v[9] }
	end
	local h = HelpK(ply)
	if h > 0.01 then
		local s = sin(CurTime() * 8.5)
		return { help = true, on = h, drop = 20, fold = 58 + 4 * s, twist = 3 * s, roll = 0, head = 10, kneel = 1, wide = 0.9, shake = 0 }
	end
end

function hg.BeatdownBody(ent, ply)
	if ent ~= ply then return end
	local st, T = State(ply), hg.PoseTools
	if not st or not T or st.on < 0.02 then return end
	local pelvis = T.PosOf(ent, B .. "Pelvis")
	if not pelvis then return end
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local now, w = CurTime(), st.on
	local j = st.shake * w
	local jit = Vector(sin(now * 47), sin(now * 53 + 1), sin(now * 41 + 2)) * 0.3 * j
	local feet = {}
	for _, side in ipairs({ "L", "R" }) do
		local m, b = BoneAt(ent, B .. side .. "_Foot")
		if m then feet[side] = { m:GetTranslation(), m:GetAngles(), b } end
	end
	local fold = -st.fold * w
	T.TurnBone(ent, B .. "Pelvis", pelvis, r, fold * 0.3, st.twist * w * 0.25, UP * (-st.drop * w) - f * (max(st.fold, 0) * 0.09 * w) + r * (st.roll * 0.35 * w) + jit, false, f, st.roll * w * 0.4)
	local function Turn(name, pitch, yw, rl)
		local at = T.PosOf(ent, B .. name)
		if at then T.TurnBone(ent, B .. name, at, r, pitch, yw or 0, vector_origin, false, f, rl or 0) end
	end
	Turn("Spine", fold * 0.24, st.twist * w * 0.25, st.roll * w * 0.2 + 1.3 * j * sin(now * 39))
	Turn("Spine1", fold * 0.25, st.twist * w * 0.25, st.roll * w * 0.2)
	Turn("Spine2", fold * 0.21, st.twist * w * 0.25, st.roll * w * 0.2 + 1.3 * j * sin(now * 44 + 2))
	Turn("Neck1", -st.head * w * 0.45, 0, st.roll * w * 0.3)
	Turn("Head1", -st.head * w * 0.55, 2.4 * j * sin(now * 51), 1.8 * j * sin(now * 43))
	-- the feet stay where they are, set wide; the right knee goes to the ground
	for side, was in pairs(feet) do
		local s = side == "R" and 1 or -1
		local kn = st.kneel * w
		local to = was[1] + r * (s * 5 * st.wide * w)
		local pole = f + r * (s * 0.5)
		if side == "R" then
			to = to - f * (15 * kn) + UP * (2.6 * kn)
			pole = LerpVector(kn, pole, f * 0.55 - UP + r * 0.15)
		else to = to + f * (7 * kn) + r * (-1.5 * kn) end
		hg.ReachLimb(ent, B .. side .. "_Thigh", B .. side .. "_Calf", B .. side .. "_Foot", to, pole, 0.985)
		local m, b = BoneAt(ent, B .. side .. "_Foot")
		if m then
			local a = Angle(was[2])
			if side == "R" and kn > 0.01 then a:RotateAroundAxis(r, -58 * kn) end
			m:SetAngles(a)
			hg.bone_apply_matrix(ent, b, m)
		end
	end
end

local FIST = { -62, -78, -50, w = 1, tuck = 0.9 }
local NONE = { 0, 0, 0, 0 }
local CLAW = { -20, -44, -34, w = 1, spread = { 9, 3, -3, -10 } }
local FLAT = { -10, -20, -14, w = 1, spread = { 7, 2, -3, -8 } }
local GRIP = { -34, -44, -26, w = 1 }
local function Spot(kind, c)
	local s, f, r = c.s, c.f, c.r
	if kind == "head" then
		-- on the temples, fingers in the hair
		return c.head + c.hr * (s * 5.4) - c.hu * 1.5 + c.hf * 2.4, c.H.PalmAngle(c.hu * 0.85 - c.hf * 0.45, c.hr * -s), f * 0.8 + r * (s * 0.75) - UP * 0.5, CLAW
	elseif kind == "up" then
		return c.sh + UP * 12 + r * (s * 7) - f * 5, c.H.PalmAngle(UP * 0.8 - f * 0.5, f * 0.6 - r * (s * 0.7)), r * s - f * 0.6, FIST
	elseif kind == "ground" then
		return c.floor + f * 17 + r * (s * 4) + UP * 5, c.H.PalmAngle(UP * -1 + f * 0.12, f * -1), r * s - f * 0.35 + UP * 0.2, FIST
	elseif kind == "knee" then
		return c.knee + UP * 3 - f * 1.2 + r * (s * 0.8), c.H.PalmAngle(f * 0.8 - UP * 0.45 - r * (s * 0.35), UP * -1), r * s - f * 0.3, FLAT
	elseif kind == "sides" then
		return c.sh - UP * 16 + r * (s * 5) + f * 5, c.H.PalmAngle(UP * -0.8 + f * 0.5, r * -s), f * -1 + r * (s * 0.5), FIST
	elseif kind == "flex" then
		return c.sh - UP * 10.5 + r * (s * 7) + f * 10, c.H.PalmAngle(f * 0.75 - r * (s * 0.8) + UP * 0.25, UP * 0.9 - f * 0.2), r * s - UP * 0.35 - f * 0.2, FIST
	elseif kind == "cross" then
		return c.chest + c.cf * (8 + s * 1.3) + c.cu * 3 - r * (s * 3.6), c.H.PalmAngle(c.cu * 0.8 - r * (s * 0.75), c.cf * -1), UP * -1 + r * (s * 0.8), FIST
	end
	-- open
	return c.sh + r * (s * 16) - UP * 8.5 - f * 4, c.H.PalmAngle(r * (s * 0.75) - UP * 0.6 + f * 0.15, f + UP * 0.35), f * -1 + r * (s * 0.4) - UP * 0.4, CLAW
end

local function Mix(a, b, k)
	if a == b or k <= 0 then return a end
	local s, q = a.spread or NONE, b.spread or NONE
	return { Lerp(k, a[1], b[1]), Lerp(k, a[2], b[2]), Lerp(k, a[3], b[3]), w = 1, tuck = Lerp(k, a.tuck or 0, b.tuck or 0),
		spread = { Lerp(k, s[1], q[1]), Lerp(k, s[2], q[2]), Lerp(k, s[3], q[3]), Lerp(k, s[4], q[4]) } }
end

function hg.BeatdownArms(ent, ply, wep)
	if ent ~= ply then return end
	local st, L, H = State(ply), hg.LimpKit, hg.FracHands
	if not st or not L or not H or st.on < 0.02 then return end
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local now = CurTime()
	local hm, cm = BoneAt(ent, B .. "Head1"), BoneAt(ent, B .. "Spine2")
	if not hm or not cm then return end
	local c = { H = H, f = f, r = r, floor = ply:GetPos(), head = hm:GetTranslation() + hm:GetForward() * 3.5, hu = hm:GetForward(), hf = hm:GetRight(), chest = cm:GetTranslation(), cu = cm:GetForward(), cf = cm:GetRight() * -1 }
	if c.hf:Dot(f) < -0.3 then c.hf = -c.hf end
	if c.cf:Dot(f) < -0.3 then c.cf = -c.cf end
	c.hr = c.hf:Cross(c.hu)
	local ka, kb, k
	if not st.help then ka, kb, k = At(HANDS, st.t) end
	local mate = st.help and ply.bdHelpWho
	local me = IsValid(mate) and hg.GetCurrentCharacter(mate)
	for i, side in ipairs({ "R", "L" }) do
		local s = side == "R" and 1 or -1
		local sm = BoneAt(ent, B .. side .. "_UpperArm")
		if sm and not (hg.ArmLimp and hg.ArmLimp(ply, side)) then
			c.s, c.sh = s, sm:GetTranslation()
			local km = BoneAt(ent, B .. side .. "_Calf")
			c.knee = km and km:GetTranslation() or c.floor
			local pos, ang, pole, curl
			if st.help then
				-- both hands on their shoulders, shaking them
				local um = IsValid(me) and BoneAt(me, B .. side .. "_UpperArm")
				local um2 = IsValid(me) and BoneAt(me, B .. (side == "R" and "L" or "R") .. "_UpperArm")
				if um and um2 then
					-- (whichever shoulder lies on that side)
					local a, b = um:GetTranslation(), um2:GetTranslation()
					if (b - a):Dot(r) * s > 0 then a = b end
					pos = a + UP * (4.2 + sin(now * 17) * 0.8) - f * 2.5
				else pos = c.floor + f * 24 + r * (s * 7) + UP * 8 end
				ang, pole, curl = H.PalmAngle(f * 0.85 - UP * 0.5 - r * (s * 0.2), UP * -1), r * s - f * 0.2 + UP * 0.2, GRIP
			else
				local p1, a1, o1, c1 = Spot(ka[i + 1], c)
				pos, ang, pole, curl = p1, a1, o1, c1
				if k > 0 and kb[i + 1] ~= ka[i + 1] then
					local p2, a2, o2, c2 = Spot(kb[i + 1], c)
					pos, ang, pole, curl = LerpVector(k, p1, p2), LerpAngle(k, a1, a2), LerpVector(k, o1, o2), Mix(c1, c2, k)
				end
				pos = pos + Vector(sin(now * 57 + s), sin(now * 49 + s * 2), sin(now * 61)) * 0.42 * st.shake
			end
			L.PutArm(ent, side, pos, ang, pole, st.on)
			H.Curl(ent, side, curl)
		end
	end
end

-- the face that goes with it (autorun/client/hg_pain_face_cl.lua)
function hg.BeatdownFace(ply)
	local t = ply:GetNWFloat("bd_charge", 0) > 0 and hg.BeatdownCharge(ply)
	if not t then return end
	local on = Ease(t / 0.2) * (1 - Ease((t - 5) / 0.4))
	local roar = Ease((t - 3.9) / 0.1) * (1 - Ease((t - 4.85) / 0.35))
	local down = Ease((t - 1.5) / 0.2) * (1 - Ease((t - 2.9) / 0.5))
	return { agony = on * (1 - roar) * (1 - down * 0.4), grimace = on * down * 0.8, scream = roar }, max(roar, 0.35 * on * down * (0.6 + 0.4 * sin(t * 6.4))), on * (1 - roar) * (t < 1.3 and 1 or 0.35)
end