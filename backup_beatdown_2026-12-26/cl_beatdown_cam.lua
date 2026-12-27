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
			hg.PlayImpactFrames(1, VectorRand())
			util.ScreenShake(EyePos(), 12, 30, 0.8, 400)
		elseif hg.ShotCamera then
			-- low in front of you, closer and closer, thrown back when it goes off
			local way = math.random(2) == 1 and 1 or -1
			local at
			hg.ShotCamera(MODE.BD_CHARGE + 1.25, function(p, view, t)
				local f, r = Axes(p:EyeAngles().y)
				local k = clamp(t / MODE.BD_CHARGE, 0, 1)
				local out = clamp((t - MODE.BD_CHARGE) / 0.5, 0, 1)
				out = 1 - (1 - out) ^ 3
				local a = math.rad(Lerp(k ^ 1.4, 52, 6) * way)
				local dist = Lerp(k ^ 1.6, 104, 62) + 74 * out
				-- it stays on the chest, wherever that goes
				local e = hg.GetCurrentCharacter(p)
				local chest = IsValid(e) and Chest(e) or p:GetPos() + UP * 44
				at = at and LerpVector(1 - exp(-min(RealFrameTime(), 0.1) * 9), at, chest) or chest
				local want = at + (f * cos(a) + r * sin(a)) * dist + UP * Lerp(k, -12, -17) + UP * 10 * out
				local _, pos = Free(at, want)
				local j = k ^ 3 * (1 - out) * 1.1 + max(0, 1 - out * 1.4) * (out > 0 and 3 or 0)
				view.origin = pos + VectorRand() * j
				view.angles = (at - UP * Lerp(k, 0, 5) - pos):Angle()
				view.angles.r = Lerp(k, 7 * way, -3 * way)
				view.fov = Lerp(k ^ 2, 66, 54) + 22 * out
			end)
		end
	end
	if go then ply:EmitSound("ambient/explosions/explode_" .. math.random(7, 9) .. ".wav", 85, 128, 0.7) else ply:EmitSound("ambient/levels/labs/electric_explosion5.wav", 78, 46, 0.55) end
end)

local em
local nextAura = 0
hook.Add("Think", "Beatdown_Aura", function()
	if RealTime() < nextAura then return end
	nextAura = RealTime() + 0.05
	if not MODE.BDActive() then if em then em:Finish() em = nil end return end
	for _, p in player.Iterator() do
		if p:Alive() then
			local ch, fury = hg.BeatdownCharge(p), p:GetNWFloat("bd_fury", 0) - CurTime()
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

-- the body: down into the knees, everything pulled in, and then it all comes out
local function Ease(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function Charge(ply)
	local t = hg.BeatdownCharge(ply)
	if not t then return end
	local C0 = MODE.BD_CHARGE
	local st = { t = t }
	st.on = Ease(t / 0.4) * (1 - Ease((t - C0 - 0.95) / 0.5))
	st.blow = Ease((t - C0 + 0.03) / 0.1)
	st.deep = Lerp(st.blow, 0.72 + 0.12 * sin(t * 2.2) + 0.28 * Ease((t - C0 + 0.6) / 0.5), 0.35)
	st.shake = (0.15 + (t / C0) ^ 2) * (1 - st.blow) + 0.5 * st.blow
	return st
end
local function BoneAt(e, name) local b = e:LookupBone(name) if b then return e:GetBoneMatrix(b), b end end

function hg.BeatdownBody(ent, ply)
	if ent ~= ply or ply:GetNWFloat("bd_charge", 0) <= 0 then return end
	local st, T = Charge(ply), hg.PoseTools
	if not st or not T or st.on < 0.02 then return end
	local pelvis = T.PosOf(ent, B .. "Pelvis")
	if not pelvis then return end
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local now, w = CurTime(), st.on
	local j = st.shake * w
	local jit = Vector(sin(now * 47), sin(now * 53 + 1), sin(now * 41 + 2)) * 0.35 * j
	local feet = {}
	for _, side in ipairs({ "L", "R" }) do
		local m, b = BoneAt(ent, B .. side .. "_Foot")
		if m then feet[side] = { m:GetTranslation(), m:GetAngles(), b } end
	end
	local fold = Lerp(st.blow, 1, -0.75) * st.deep * w
	T.TurnBone(ent, B .. "Pelvis", pelvis, r, -13 * fold, 0, UP * (-11.5 * st.deep * w) - f * (4 * max(fold, 0)) + jit, false, f, 0)
	local function Turn(name, pitch, yw, rl)
		local at = T.PosOf(ent, B .. name)
		if at then T.TurnBone(ent, B .. name, at, r, pitch, yw or 0, vector_origin, false, f, rl or 0) end
	end
	Turn("Spine", -11 * fold, 0, 1.5 * j * sin(now * 39))
	Turn("Spine1", -13 * fold)
	Turn("Spine2", -12 * fold, 0, 1.5 * j * sin(now * 44 + 2))
	Turn("Neck1", Lerp(st.blow, -6, 14) * w)
	Turn("Head1", Lerp(st.blow, -8, 20) * w, 2 * j * sin(now * 51))
	-- the feet stay, set wide
	for side, was in pairs(feet) do
		local s = side == "R" and 1 or -1
		local to = was[1] + r * (s * 5.5 * w) + f * (s * 2.5 * w)
		hg.ReachLimb(ent, B .. side .. "_Thigh", B .. side .. "_Calf", B .. side .. "_Foot", to, f + r * (s * 0.55), 0.985)
		local m, b = BoneAt(ent, B .. side .. "_Foot")
		if m then m:SetAngles(was[2]) hg.bone_apply_matrix(ent, b, m) end
	end
end

local CLOSED = { -58, -72, -46, w = 1, tuck = 0.9 }
function hg.BeatdownArms(ent, ply, wep)
	if ent ~= ply or ply:GetNWFloat("bd_charge", 0) <= 0 then return end
	local st, L, H = Charge(ply), hg.LimpKit, hg.FracHands
	if not st or not L or not H or st.on < 0.02 then return end
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local now = CurTime()
	local rise = Ease(st.t / MODE.BD_CHARGE)
	for _, side in ipairs({ "R", "L" }) do
		local s = side == "R" and 1 or -1
		local sm = BoneAt(ent, B .. side .. "_UpperArm")
		if sm and not (hg.ArmLimp and hg.ArmLimp(ply, side)) then
			local sh = sm:GetTranslation()
			local jit = Vector(sin(now * 57 + s), sin(now * 49 + s * 2), sin(now * 61)) * 0.5 * st.shake
			-- at the hips with the palms up, then thrown open
			local hold = sh + f * Lerp(rise, 11, 7) + r * (s * Lerp(rise, 5, 7)) - UP * Lerp(rise, 13, 11) + jit
			local open = sh + r * (s * 16.5) - UP * 10.5 + f * -1 + jit
			local a1 = H.PalmAngle(f + UP * 0.35 - r * (s * 0.25), UP - f * 0.3)
			local a2 = H.PalmAngle(r * (s * 0.55) - UP * 0.75 + f * 0.3, f + r * (s * -0.2))
			L.PutArm(ent, side, LerpVector(st.blow, hold, open), LerpAngle(st.blow, a1, a2), f * -1 + r * (s * 0.55) - UP * 0.35, st.on)
			H.Curl(ent, side, CLOSED)
		end
	end
end