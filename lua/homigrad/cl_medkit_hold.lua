-- The first aid kit in the hands (the scenes with it: sh_medscenes.lua, bandages: sh_dress.lua).
--
--   both hands   in front of the belly: the left one under it, the right one through the strap on its side
--   running      clamped under the left arm, the right one is free
--   one hand     (a torch in the other one, or no other one): it hangs from its strap next to the leg
--   R            the lid goes up, the hand goes in and shows what it found
--
-- It comes off the left hip and goes back there when the hands need to be empty.
--
-- hg.MedKit.Carry(ply, wpn)        every frame, before the arms are solved
-- hg.MedKit.DrawCarried(ply, wpn)  true: it is drawn
-- hg.MedKit.Open(m, pos, ang, scale, open, values, out, kit)  the bag with its lid up. out: what a hand has just now

if SERVER then return end
hg = hg or {}
hg.MedKit = hg.MedKit or {}
local KIT = hg.MedKit

local IsValid, CurTime, FrameNumber, Vector, Lerp, LerpVector = IsValid, CurTime, FrameNumber, Vector, Lerp, LerpVector
local sin, cos, clamp, min, max, abs, exp, pi = math.sin, math.cos, math.Clamp, math.min, math.max, math.abs, math.exp, math.pi
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function Bump(t, a, l) return sin(clamp((t - a) / l, 0, 1) * pi) end

-- how big it is in the hands and on the hip. The model: x to the right strap, y out of the front, z up, from the middle of its bottom
local SIZE, HIP = 0.84, 0.7
KIT.Size, KIT.HipSize = SIZE, HIP
-- (that is how everything here counts. The model itself lies a quarter turn round)
function KIT.Lies(ang) return ang:Right():AngleEx(ang:Up()) end
local CUT = 6.2 -- where the lid starts
local STRAP, HIGH = 6.0, 4.0 -- the strap on its side: how far out, how high up

---------------------------------------------------------------------------
-- the open bag
---------------------------------------------------------------------------
-- its edge at the lid
local EDGE = { -4.43, -2.06, -3.4, -2.3, -1.8, -2.54, 0.06, -2.56, 1.34, -2.4, 3.49, -2.3, 4.47, -2.08, 5.04, -1.66, 5.26, -0.9, 5.22, 0, 4.95, 1.06, 4.41, 1.82,
	3.6, 2.12, 1.4, 2.11, 0.14, 2.06, -0.85, 2.34, -2.09, 2.48, -3.5, 2.4, -4.35, 2.22, -4.78, 1.75, -5.04, 0.65, -5.2, -0.6, -4.94, -1.67 }
local N = #EDGE / 2
local cloth = CreateMaterial("hg_kit_lining", "UnlitGeneric", { ["$basetexture"] = "vgui/white", ["$vertexcolor"] = 1, ["$nocull"] = 1 })
local things = {}
local function Thing(mdl)
	local m = things[mdl]
	if not IsValid(m) then
		m = ClientsideModel(mdl, RENDERGROUP_OPAQUE)
		if not IsValid(m) then return end
		m:SetNoDraw(true)
		things[mdl] = m
	end
	return m
end
local function Put(mdl, pos, ang, scale)
	local m = Thing(mdl)
	if not m then return end
	m:SetModelScale(scale)
	m:SetPos(pos) m:SetAngles(ang) m:SetRenderOrigin(pos) m:SetRenderAngles(ang)
	m:SetupBones()
	m:DrawModel()
end

local function Lining(pos, x, y, z, s, lit, lid)
	local r, g, b = lit.r, lit.g, lit.b
	local floor = lid and 1.15 or -3.1 -- (the lid is a shallow one)
	local function P(i, k, h) i = (i - 1) % N return pos + x * (EDGE[i * 2 + 1] * k * s) + y * (EDGE[i * 2 + 2] * k * s) + z * ((CUT + h) * s) end
	local function V(p, k) mesh.Position(p) mesh.Color(r * k, g * k, b * k, 255) mesh.AdvanceVertex() end
	local mid = pos + z * ((CUT + floor) * s)
	render.SetMaterial(cloth)
	mesh.Begin(MATERIAL_TRIANGLES, N * 5)
	for i = 1, N do
		local a, c = P(i, 1, 0), P(i + 1, 1, 0)
		local a1, c1 = P(i, 0.94, 0), P(i + 1, 0.94, 0)
		local a2, c2 = P(i, 0.9, floor), P(i + 1, 0.9, floor)
		-- the hem, the side, the bottom: darker the deeper
		V(a, 0.5) V(c, 0.5) V(c1, 0.34) V(a, 0.5) V(c1, 0.34) V(a1, 0.34)
		local low = lid and 0.5 or 0.16
		V(a1, 0.62) V(c1, 0.62) V(c2, low) V(a1, 0.62) V(c2, low) V(a2, low)
		V(a2, low) V(c2, low) V(mid, lid and 0.66 or 0.24)
	end
	mesh.End()
end

local ROLL, BAND, BOTTLE = "models/fractured/bandage.mdl", "models/fractured/tourniquet_roll.mdl", "models/bloocobalt/l4d/items/w_eq_pills.mdl"
local SPOT = { -3.3, -0.5, 2.5, 1.1, 3.9 } -- where each of them has its place in the bag
KIT.Spot = SPOT
local function Supplies(pos, x, y, z, s, v, out)
	local X = hg.Inject and hg.Inject.Hands
	local function At(a, b, h) return pos + (x * a + y * b + z * (CUT + h)) * s end
	local function Has(i) return out ~= i and (not istable(v) or (tonumber(v[i]) or 0) > 0) end
	-- two rolls on their side, the bottle, the rubber band, the two needles in their packets
	if Has(1) then
		Put(ROLL, At(-3.3, 0.85, -0.7), x:AngleEx(y), 0.84 * s)
		if not istable(v) or (tonumber(v[1]) or 0) > 40 then Put(ROLL, At(-3.2, -1.0, -0.9), (x * 0.9 + z * 0.4):GetNormalized():AngleEx(y), 0.84 * s) end
	end
	if Has(2) then Put(BOTTLE, At(-0.5, -0.5, -3.5), (x * 0.8 + y * 0.6):AngleEx((z + y * 0.12):GetNormalized()), 0.72 * s) end
	if Has(4) then Put(BAND, At(1.3, 0.95, -0.7), x:AngleEx((y + z * 0.5):GetNormalized()), 0.9 * s) end
	if X then
		if Has(3) then
			local a, b = At(2.3, -1.35, -1.6), At(2.9, -1.1, 0.5)
			X.Rod(a, b, 0.36 * s, 0.36 * s, 214, 220, 224)
			X.Rod(b, b + (b - a):GetNormalized() * (0.8 * s), 0.24 * s, 0.17 * s, 236, 118, 36)
		end
		if Has(5) then
			local a, b = At(3.6, 0.2, -1.6), At(4.0, 0.6, 0.35)
			X.Rod(a, b, 0.3 * s, 0.3 * s, 196, 204, 210)
			X.Rod(b, b + (b - a):GetNormalized() * (0.7 * s), 0.34 * s, 0.3 * s, 60, 120, 200)
		end
	end
end

function KIT.Open(m, pos, ang, s, open, v, out)
	local x, y, z = ang:Forward(), -ang:Right(), ang:Up()
	local X = hg.Inject and hg.Inject.Hands
	if not X then m:DrawModel() return end
	local cut = pos + z * (CUT * s)
	local lit = X.Lit(cut, 150, 44, 42)
	X.Clipped(m, -z, cut, function() m:DrawModel() end)
	Lining(pos, x, y, z, s, lit)
	Supplies(pos, x, y, z, s, v, out)
	-- the lid turns over its front edge, away from the one who looks in
	local hinge = pos + (y * 2.3 + z * CUT) * s
	local la = Angle(ang)
	la:RotateAroundAxis(x, -128 * open)
	local lx, ly, lz = la:Forward(), -la:Right(), la:Up()
	local lp = hinge - (ly * 2.3 + lz * CUT) * s
	local lies = KIT.Lies(la)
	m:SetPos(lp) m:SetAngles(lies) m:SetRenderOrigin(lp) m:SetRenderAngles(lies)
	m:SetupBones()
	X.Clipped(m, lz, lp + lz * (CUT * s), function() m:DrawModel() end)
	Lining(lp, lx, ly, lz, s, lit, true)
	lies = KIT.Lies(ang)
	m:SetPos(pos) m:SetAngles(lies) m:SetRenderOrigin(pos) m:SetRenderAngles(lies)
	m:SetupBones()
end

---------------------------------------------------------------------------
-- held
---------------------------------------------------------------------------
local all = setmetatable({}, { __mode = "k" })
function KIT.State(ply) return all[ply] end
local function Clear(ply)
	local st = all[ply]
	if st then for _, m in pairs(st.models) do SafeRemoveEntity(m) end end
	all[ply] = nil
end
timer.Create("hg_medkit_hold", 3, 0, function()
	for ply, st in pairs(all) do if not IsValid(ply) or CurTime() - st.at > 2 then Clear(ply) end end
end)

local PEEK = { dig = 0.24, grab = 0.5, up = 0.62, show = 0.86, back = 1.3, shut = 1.5, len = 1.85 }
KIT.Peek = PEEK
local NM, CLOTH = "weapons/nmrih/items/medkit/", "npc/footsteps/softshoe_generic6.wav"

-- a bag somewhere: the middle of its bottom, to its right strap, up
local function Bag(p, x, z) return { p = p, x = x:GetNormalized(), z = z:GetNormalized() } end
local function Blend(k, a, b)
	if k <= 0 then return a elseif k >= 1 then return b end
	return Bag(LerpVector(k, a.p, b.p), LerpVector(k, a.x, b.x), LerpVector(k, a.z, b.z))
end
function KIT.Angles(b) return b.x:AngleEx(b.z) end

function KIT.Carry(ply, wpn)
	local H, X, G = hg.FracHands, hg.Inject and hg.Inject.Hands, hg.Give
	local fr = H and X and KIT.HipOf and H.Frame(ply)
	if not fr then return end
	local now, st = CurTime(), all[ply]
	if st and (st.wpn ~= wpn or now - st.at > 0.4 or now < st.at) then Clear(ply) st = nil end
	if not st then
		st = { models = {}, wpn = wpn, at = now, k = 0, run = 0, one = 0, step = 0, yaw = ply:EyeAngles().y, sway = 0, swayV = 0, dz = 0, dv = 0, vz = 0, mode = wpn.mode or 1, modeAt = -9, t0 = now }
		all[ply] = st
	end
	local dt = clamp(now - st.at, 0, 0.1)
	st.at, st.n = now, FrameNumber()
	local Dir, At, Pose, Mix = X.Dir, X.At, X.Pose, X.Mix

	-- is it in the hands? (kit_open takes it from here and hangs it on the hip)
	local c = ply.hgCraft
	local opening = c and c.name == "kit_open" and now - c.at < 1.4
	if c and c.name == "kit_open" and not opening then st.k = 0 end
	local busy = c and not opening or G and G.Gives and G.Gives(ply)
	st.k = math.Approach(st.k, busy and 0 or 1, dt / (busy and 0.28 or 0.55))
	local right, left = hg.CanUseRightHand(ply), hg.CanUseLeftHand(ply)
	if not right and not left then st.k = 0 end
	if st.k <= 0 then st.bag = nil return end
	local k = E(st.k)

	-- what the body does with it
	local vel = ply:GetVelocity()
	local speed, ground = vel:Length2D(), ply:OnGround()
	local own = ply == LocalPlayer() and (not hg.ThroughOwnEyes or hg.ThroughOwnEyes())
	st.run = math.Approach(st.run, left and (not right or not opening and speed > 215) and 1 or 0, dt / 0.34)
	st.one = math.Approach(st.one, right and not left and 1 or 0, dt / 0.36)
	local run, one = E(st.run), E(st.one)
	st.step = st.step + dt * (ground and speed > 12 and 4.4 + speed / 46 or 0)
	local walk = ground and clamp(speed / 150, 0, 1) or 0
	st.walk = Lerp(1 - exp(-dt * 6), st.walk or 0, walk)
	walk = st.walk
	local beat, side = abs(sin(st.step)), sin(st.step)
	local breath = sin(now * 1.55 + ply:EntIndex())
	-- it has a weight: it comes after when you turn, goes on when you stop, and down when you land
	local eye = ply:EyeAngles().y
	local turn = math.AngleDifference(eye, st.yaw) / max(dt, 0.001)
	st.yaw = eye
	local across = dt > 0 and clamp(turn * 0.05 + vel:Dot(fr.right) * 0.045, -15, 15) or 0
	st.swayV = st.swayV + ((across - st.sway) * 95 - st.swayV * 11) * min(dt, 0.04)
	st.sway = clamp(st.sway + st.swayV * min(dt, 0.04), -20, 20)
	st.dv = st.dv + clamp((st.vz - vel.z) * 0.045, -9, 9) + (-st.dz * 150 - st.dv * 15) * min(dt, 0.04)
	st.dz, st.vz = clamp(st.dz + st.dv * min(dt, 0.04), -2.6, 1.6), vel.z
	-- now and then it is hitched up
	local cyc = (now - st.t0 + ply:EntIndex() * 1.7) % 12
	local hitch = (Bump(cyc, 9, 0.5) - 0.35 * Bump(cyc, 9.45, 0.4)) * (1 - 0.6 * walk)
	st.hitch = hitch

	-- another thing chosen: the lid up, in, and a look at it
	local mode = wpn.mode or 1
	if mode ~= st.mode then
		st.mode = mode
		if right and left and not opening and not busy and st.k > 0.6 then
			local m = now - st.modeAt
			-- (again while the hand is in there: it goes on from where it is)
			st.modeAt = m < PEEK.back and now - min(m, PEEK.dig) or m < PEEK.len and now - PEEK.dig * 0.6 or now
			if m >= PEEK.len then ply:EmitSound(NM .. "medkit_unzip_01.wav", 52, 122, 0.55) else ply:EmitSound(CLOTH, 50, 124, 0.7) end
			st.heard = nil
		end
	end
	local t = now - st.modeAt
	if opening or busy then st.modeAt, t = -9, 99 end
	local peek = E(t / 0.22) * (1 - E((t - PEEK.back) / 0.3))
	local dig = E((t - PEEK.dig) / 0.14) * (1 - E((t - PEEK.up) / 0.12))
	st.peek, st.dig, st.t = peek, dig, t
	st.open = E((t - 0.06) / 0.22) * (1 - E((t - PEEK.shut) / 0.24))
	st.out = t > PEEK.grab and t < PEEK.back + 0.14 and mode or nil
	if st.out and not st.heard then st.heard = true ply:EmitSound(mode == 2 and NM .. "medpills_shake_02.wav" or CLOTH, 50, mode == 2 and 108 or 132, 0.6) end

	-- the places for it ------------------------------------------------------
	local lift = -0.45 * beat * walk + 0.16 * breath + 0.9 * hitch + st.dz + 1.3 * peek
	local a = math.rad(-st.sway * 0.55 + 1.6 * side * walk)
	local roll = 0.05 * side * walk - st.sway * 0.006
	local fx = (Dir(fr, -sin(a), cos(a), 0) + fr.up * roll)
	local lean = -0.1 - 0.16 * peek - 0.02 * breath -- (the top comes towards you)
	local front = Bag(At(fr, (own and 17.2 or 12.6) - 1.0 * peek, (own and 1.2 or 0.4) - 0.05 * st.sway + 0.35 * side * walk, (own and -5.4 or -15.6) + lift),
		fx, Dir(fr, lean, 0, 1))
	local bag = front
	if run > 0 then
		local pump = side * walk
		bag = Blend(run, bag, Bag(At(fr, 5.6 + 0.9 * pump, -10.6, -15.2 + 0.5 * beat * walk + st.dz), Dir(fr, 1, 0.16, 0.16 + 0.05 * pump), Dir(fr, -0.14, 0.13, 1)))
	end
	-- from its strap: the hand first, the bag hangs from that
	local hangR
	if one > 0 then
		local swing = 0.2 * side * walk - st.sway * 0.004
		local f = Dir(fr, swing, 0.05 + st.sway * 0.012, -1)
		hangR = Pose(At(fr, (own and 9 or 3.2) + 4 * swing, (own and 10.5 or 8.8) + 0.15 * breath, (own and -13.5 or -19.6) + 0.5 * beat * walk + 1.5 * hitch + st.dz), Dir(fr, -1, 0.08, -swing), f)
		local hx, hz = -f:GetNormalized(), -hangR.u
		hz = (hz - hx * hz:Dot(hx)):GetNormalized()
		bag = Blend(one, bag, Bag(hangR.g - hx * (STRAP * SIZE) - hz * (HIGH * SIZE), hx, hz))
	end
	-- off the hip and up, in an arc round the side
	local hp, ha = KIT.HipOf(ply, fr)
	st.scale = SIZE
	if k < 1 and hp then
		local hip = Bag(hp - ha:Up() * (4 * HIP), ha:Forward(), ha:Up())
		bag = Blend(k, hip, bag)
		bag.p = bag.p + Dir(fr, 2.5, -3.5, 0) * sin(k * pi)
		st.scale = Lerp(k, HIP, SIZE)
	end
	st.bag = bag
	local s = st.scale
	local p, x, z = bag.p, bag.x, bag.z
	z = (z - x * z:Dot(x)):GetNormalized()
	local y = z:Cross(x)
	local function On(i, j, h) return p + (x * i + y * j + z * h) * s end

	-- the left hand: under it, or round it against the ribs ------------------------------------
	local lw = E(st.k / 0.45) * (1 - one)
	if left and lw > 0 then
		local lp = LerpVector(run, On(-2.6, 0.3, -0.45), On(2.7, 1.9, 0.5))
		local lf = LerpVector(run, x * 0.72 + y * 0.66 + z * 0.06, x * 0.86 - y * 0.05 - z * 0.34)
		local ln = LerpVector(run, z - y * 0.1, -y * 0.9 + z * 0.45)
		-- (a scene that runs already has a memory of its own for where this hand is)
		ply.hgCraft = nil
		X.Left(ply, wpn, fr, H, lp, lf, ln, lw, Lerp(run, 0.3 + 0.1 * hitch, 0.62))
		ply.hgCraft = c
	end

	-- the right one: through the strap, or looking for something -------------------------------
	local rw = E((st.k - 0.35) / 0.5) * (1 - run)
	if right and rw > 0 then
		local pose = Pose(On(STRAP + 0.25, 0.15, HIGH), -z - y * 0.12, y - x * 0.18)
		local grip = 0.86
		if t < PEEK.len then
			local i = SPOT[mode] or 0
			local over = Pose(On(i * 0.5 + 2.4, -0.6, CUT + 4.4), Dir(fr, 0.75, 0.5, -0.1), x * -0.3 - z + y * 0.1)
			local inside = Pose(On(i + 0.5 * sin(t * 21) * (1 - E((t - PEEK.grab) / 0.1)), -0.1, CUT + 1.7 - 0.5 * abs(sin(t * 15))), Dir(fr, 0.8, 0.5, 0.1), y * 0.12 - x * 0.3 - z)
			local show = Pose(On(1.6, -0.2, CUT + 7.4) + fr.up * (0.25 * breath), Dir(fr, 0.3, -0.34, -0.88), Dir(fr, 0.76, -0.6, 0.12))
			local q = Mix(E(t / 0.2), pose, over)
			q = Mix(E((t - PEEK.dig + 0.04) / 0.18), q, inside)
			q = Mix(E((t - PEEK.up) / 0.24), q, show)
			q = Mix(E((t - PEEK.back) / 0.2), q, inside)
			pose = Mix(E((t - PEEK.shut + 0.02) / 0.3), q, pose)
			grip = Lerp(E(t / 0.12), grip, 0.36)
			grip = Lerp(E((t - PEEK.grab) / 0.1), grip, 0.78)
			grip = Lerp(E((t - PEEK.back - 0.12) / 0.1), grip, 0.4)
			grip = Lerp(E((t - PEEK.shut - 0.08) / 0.2), grip, 0.86)
		end
		if one > 0 then pose = Mix(one, pose, hangR) end
		X.Right(ply, wpn, fr, H, pose, rw, grip, nil, 0.35 * (1 - peek) * (1 - one), nil, true)
	end
end

-- after the arms are solved: where the right hand ended up, that is what holds the thing it found
function KIT.AfterIK(ply)
	local st = all[ply]
	if not st or st.n ~= FrameNumber() or not st.out or not hg.Give.GripOf then return end
	hg.Give.GripOf(ply, st, st.t, nil)
end

-- lean, twist, knees, roll, step, head: the back holds it up, and bends over it when something is looked for
function KIT.Body(ply)
	local st = all[ply]
	if not st or not st.bag or CurTime() - st.at > 0.1 or ply.hgCraft or ply.hgDress or ply.hgGive then return end
	local k = E(st.k) * (1 - 0.5 * E(st.run))
	local peek, dig, walk, side = st.peek or 0, st.dig or 0, st.walk or 0, sin(st.step)
	local one = E(st.one)
	local come = sin(E(st.k) * pi) -- (it is taken off the hip)
	return (-1.6 + 6.5 * peek + 2.5 * dig - 1.2 * (st.hitch or 0) - st.dz * 1.5) * k + 3 * come,
		(2.2 * side * walk - 0.22 * st.sway + 5 * dig * sin((st.t or 0) * 12) - 4 * peek) * k + 9 * come,
		(0.25 + 0.5 * peek + 0.35 * dig - 0.25 * (st.hitch or 0) - 0.5 * st.dz) * k + 0.5 * come,
		(1.1 * side * walk + 3.2 * one + 2 * dig) * k - 2.5 * come, 0,
		(13 * peek + 3 * dig - 9 * E(((st.t or 99) - PEEK.up) / 0.25) * peek) * k + 7 * come
end

function KIT.DrawCarried(ply, wpn)
	local st = all[ply]
	if not st or not st.bag or st.wpn ~= wpn or FrameNumber() - st.n > 1 then return false end
	local c = ply.hgCraft
	if c and c.name == "kit_open" and (c.w or 0) > 0 then return true end -- (drawn by the scene)
	local v = wpn.modeValues or wpn:GetNetVar("modeValues")
	KIT.Draw(ply, st.bag.p, KIT.Angles(st.bag), st.scale, st.open or 0, v, st.out)
	if st.out and st.grip and KIT.Item then KIT.Item(st, st.out, wpn) end
	return true
end