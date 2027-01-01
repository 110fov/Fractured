-- The radio in the hands (the music itself: weapons/weapon_radio.lua).
--
--   nothing on    it hangs from its handle next to the right leg
--   music on      up on the right shoulder, the hand round its front end. The head goes with the beat
--   used          in front of the belly, the left hand under it, the right one on the keys and the knobs
--   no right hand it hangs from the left one
--
-- It comes off the back and goes back there when the hands need to be empty.
--
-- hg.Boombox.Carry(ply, wpn)  every frame, before the arms are solved
-- hg.Boombox.Draw(wpn)        true: it is drawn
-- hg.Boombox.Lights(wpn, pos, ang, scale)  the dial, the level and the tape while it plays

if SERVER then return end
hg = hg or {}
hg.Boombox = hg.Boombox or {}
local BB = hg.Boombox

local CurTime, FrameNumber, Vector, Lerp, LerpVector, IsValid = CurTime, FrameNumber, Vector, Lerp, LerpVector, IsValid
local sin, cos, clamp, max, min, abs, exp, pi = math.sin, math.cos, math.Clamp, math.max, math.min, math.abs, math.exp, math.pi
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function Bump(t, a, l) return sin(clamp((t - a) / l, 0, 1) * pi) end

-- the model: x across (to the left when you look at its front), y out of its front, z up, from the middle of the box
local SIZE, BACK = 0.92, 0.84
BB.Size, BB.BackSize = SIZE, BACK
-- (the compiled model lies a quarter turn round: its front is where its angle looks away from)
function BB.Angles(b) return b.x:Cross(b.z):AngleEx(b.z) end
local HANDLE = 5.22 -- the handle over the middle
local UP = 1.0 -- seconds from hanging to the shoulder
local BEAT = pi * 1.7 -- how fast the head goes
-- where the finger goes for each of them: x and y on its top
local KEYS = { { 1.85, 1.28 }, { 1.11, 1.28 }, { -0.37, 1.28 }, { -1.85, 1.28 }, { 3.9, 0.75, true }, { 5.2, 0.75, true } }
BB.Keys = KEYS -- 1 stop, 2 play, 3 pause, 4 loop, 5 volume, 6 along the song

---------------------------------------------------------------------------
-- does it play
---------------------------------------------------------------------------
function BB.Playing(wpn)
	local st = hg.RadioList and hg.RadioList[isnumber(wpn) and wpn or wpn:EntIndex()]
	return st and not st.paused and not st.over and not st.dead and st or nil
end

---------------------------------------------------------------------------
-- lights
---------------------------------------------------------------------------
local WHITE = CreateMaterial("hg_radio_light", "UnlitGeneric", { ["$basetexture"] = "vgui/white", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1 })
local GLOW = CreateMaterial("hg_radio_glow", "UnlitGeneric", { ["$basetexture"] = "vgui/white", ["$vertexcolor"] = 1, ["$additive"] = 1 })
local warm, dark, spoke = Color(64, 42, 14), Color(30, 26, 24, 255), Color(220, 214, 200, 255)
local green, amber, red, off = Color(96, 220, 90, 255), Color(240, 176, 50, 255), Color(236, 66, 44, 255), Color(28, 34, 28, 255)
function BB.Lights(wpn, pos, ang, s)
	local st = BB.Playing(wpn)
	if not st or EyePos():DistToSqr(pos) > 360000 then return end
	local x, y, z = -ang:Right(), -ang:Forward(), ang:Up()
	if y:Dot(EyePos() - pos) < 0 then return end
	local function P(a, b, c) return pos + (x * a + y * b + z * c) * s end
	local function Quad(x0, x1, z0, z1, d, col) render.DrawQuad(P(x0, d, z1), P(x1, d, z1), P(x1, d, z0), P(x0, d, z0), col) end
	render.SetMaterial(GLOW)
	Quad(4.82, -4.82, 1.64, 2.76, 2.03, warm)
	-- how loud it is just now. (YouTube's player does not tell: it goes along by itself there)
	local now, lev = RealTime(), 0
	local c = st.chan
	if IsValid(c) and c.GetLevel then
		local a, b = c:GetLevel()
		lev = clamp(max(a or 0, b or 0) / max(c:GetVolume(), 0.05), 0, 1)
	elseif IsValid(c) then
		lev = 0.5 + 0.22 * sin(now * BEAT * 2) + 0.16 * sin(now * 17.3) + 0.1 * sin(now * 29.7)
	end
	st.meter = max(lev, (st.meter or 0) - FrameTime() * 1.6)
	render.SetMaterial(WHITE)
	for i = 0, 9 do
		local a = 0.93 - i * 0.19
		Quad(a, a - 0.14, 0.33, 0.47, 1.94, st.meter * 10 > i and (i > 7 and red or i > 5 and amber or green) or off)
	end
	-- the tape goes round
	if EyePos():DistToSqr(pos) > 40000 then return end
	for i = -1, 1, 2 do
		local cx, cz = 0.4375 * i, -1.209
		Quad(cx + 0.1, cx - 0.1, cz - 0.1, cz + 0.1, 2.1, dark)
		for k = 0, 2 do
			local a = now * 2.2 + k * pi / 3
			local u, v = cos(a), sin(a)
			local function Q(l, w) return P(cx + u * l - v * w, 2.11, cz + v * l + u * w) end
			render.DrawQuad(Q(-0.09, 0.016), Q(0.09, 0.016), Q(0.09, -0.016), Q(-0.09, -0.016), spoke)
			render.DrawQuad(Q(-0.09, -0.016), Q(0.09, -0.016), Q(0.09, 0.016), Q(-0.09, 0.016), spoke)
		end
	end
end

---------------------------------------------------------------------------
-- held
---------------------------------------------------------------------------
local all = setmetatable({}, { __mode = "k" })
function BB.State(ply) return all[ply] end
local function Box(p, x, z) return { p = p, x = x:GetNormalized(), z = z:GetNormalized() } end
local function Blend(k, a, b)
	if k <= 0 then return a elseif k >= 1 then return b end
	return Box(LerpVector(k, a.p, b.p), LerpVector(k, a.x, b.x), LerpVector(k, a.z, b.z))
end
-- flat on the back, its front outwards
function BB.BackOf(ent)
	local b = ent:LookupBone("ValveBiped.Bip01_Spine2")
	local m = b and ent:GetBoneMatrix(b)
	if not m then return end
	local a = m:GetAngles()
	local out = a:Right()
	return Box(m:GetTranslation() + out * 7.4 + a:Forward() * -3, a:Up(), a:Forward())
end

function BB.Carry(ply, wpn)
	local H, X, G = hg.FracHands, hg.Inject and hg.Inject.Hands, hg.Give
	local fr = H and X and H.Frame(ply)
	if not fr then return end
	local now, st = CurTime(), all[ply]
	if not st or st.wpn ~= wpn or now - st.at > 0.4 or now < st.at then
		st = { wpn = wpn, at = now, k = 0, up = 0, use = 0, left = 0, step = 0, yaw = ply:EyeAngles().y, sway = 0, swayV = 0, dz = 0, dv = 0, vz = 0, t0 = now, walk = 0, beat = 0 }
		all[ply] = st
	end
	local dt = clamp(now - st.at, 0, 0.1)
	st.at, st.n = now, FrameNumber()
	local Dir, At, Pose, Mix = X.Dir, X.At, X.Pose, X.Mix
	local right, left = hg.CanUseRightHand(ply), hg.CanUseLeftHand(ply)
	local busy = ply.hgCraft or ply.hgGive or ply.hgDress or G and G.Gives and G.Gives(ply)
	st.k = math.Approach(st.k, (busy or not right and not left) and 0 or 1, dt / (busy and 0.3 or 0.6))
	st.box = nil
	if st.k <= 0 then return end
	local k = E(st.k)

	local own = ply == LocalPlayer() and (not hg.ThroughOwnEyes or hg.ThroughOwnEyes())
	local playing = BB.Playing(wpn) and true or false
	local using = right and left and (wpn:GetUsing() or now - wpn:GetKeyAt() < 0.8)
	st.use = math.Approach(st.use, using and st.k >= 1 and 1 or 0, dt / 0.55)
	st.up = math.Approach(st.up, right and playing and not using and st.k >= 1 and 1 or 0, dt / UP)
	st.left = math.Approach(st.left, left and not right and 1 or 0, dt / 0.4)
	local use, up, other = E(st.use), E((st.up - 0.05) / 0.75), E(st.left)

	-- what the body does with it: it has a weight
	local vel = ply:GetVelocity()
	local speed, ground = vel:Length2D(), ply:OnGround()
	st.step = st.step + dt * (ground and speed > 12 and 4.4 + speed / 46 or 0)
	st.walk = Lerp(1 - exp(-dt * 6), st.walk, ground and clamp(speed / 150, 0, 1) or 0)
	local walk, side, bob, breath = st.walk, sin(st.step), abs(sin(st.step)), sin(now * 1.55 + ply:EntIndex())
	local eye = ply:EyeAngles().y
	local along = clamp(vel:Dot(fr.fwd) * -0.035 + math.AngleDifference(eye, st.yaw) / max(dt, 0.001) * 0.03, -14, 14)
	st.yaw = eye
	st.swayV = st.swayV + ((along - st.sway) * 80 - st.swayV * 9) * min(dt, 0.04)
	st.sway = clamp(st.sway + st.swayV * min(dt, 0.04), -20, 20)
	st.dv = st.dv + clamp((st.vz - vel.z) * 0.045, -9, 9) + (-st.dz * 150 - st.dv * 15) * min(dt, 0.04)
	st.dz, st.vz = clamp(st.dz + st.dv * min(dt, 0.04), -2.4, 1.5), vel.z
	local cyc = (now - st.t0 + ply:EntIndex() * 2.3) % 14
	local hitch = Bump(cyc, 11, 0.55) * (1 - 0.6 * walk)
	st.hitch = hitch
	-- the beat is for somebody who stands or walks, not for a run
	st.beat = Lerp(1 - exp(-dt * 2.5), st.beat, playing and speed < 190 and st.up >= 1 and 1 or 0)
	local pulse = sin(now * BEAT) * st.beat
	st.pulse = pulse

	-- hanging from its handle ------------------------------------------------
	local sgn = Lerp(other, 1, -1)
	local swing = 0.16 * side * walk + st.sway * 0.012
	local down = Dir(fr, swing, 0.03 * sgn, -1):GetNormalized()
	local grip = At(fr, (own and 4.5 or 1.6) + 3 * swing, ((own and 11 or 10.2) + 0.12 * breath) * sgn, (own and -22 or -23.6) + 0.5 * bob * walk + 1.5 * hitch + st.dz)
	local ahead = Dir(fr, 1, 0.05 * sgn, swing)
	local hang = Box(grip + down * (HANDLE * SIZE), -ahead * sgn, -down)
	local box = hang

	-- up on the shoulder, past the front of the chest --------------------------
	local tilt = 0.06 + 0.02 * pulse + 0.03 * side * walk
	local top = Box(At(fr, (own and 3.6 or 2.6) - 0.02 * st.sway, own and 10.6 or 9.3, (own and 4.2 or 5.0) + 0.35 * bob * walk + 0.25 * pulse + 0.12 * breath + 0.6 * st.dz),
		Dir(fr, -1, 0.07, -tilt), Dir(fr, -tilt, 0.1, 1))
	if up > 0 then
		box = Blend(up, box, top)
		box.p = box.p + Dir(fr, 7.5, 1.5, 0) * sin(up * pi)
	end

	-- in front, its face up to the one who looks at it ------------------------
	local t = now - wpn:GetKeyAt()
	local press = KEYS[wpn:GetKey()] and Bump(t, 0.16, 0.26) or 0
	if use > 0 then
		local front = Box(At(fr, own and 16.5 or 13, 0.4 + 0.3 * side * walk, (own and -8.6 or -13.5) + 0.3 * bob * walk + 0.16 * breath - 0.3 * press + st.dz), Dir(fr, 0.06, -1, 0.02 * side * walk), Dir(fr, 0.42, 0, 1))
		-- (it turns round on the way, in front of the belly)
		box = Blend(use, box, front)
		box.p = box.p + Dir(fr, 3, 2.5, 0) * sin(use * pi)
	end

	-- off the back, round the right side ---------------------------------------
	st.scale = SIZE
	local home = k < 1 and BB.BackOf(ply)
	if home then
		box = Blend(k, home, box)
		box.p = box.p + Dir(fr, 0, 9 * sgn, 2) * sin(k * pi)
		st.scale = Lerp(k, BACK, SIZE)
	end
	st.box = box
	local s, p, x, z = st.scale, box.p, box.x, box.z
	z = (z - x * z:Dot(x)):GetNormalized()
	local y = z:Cross(x)
	local function On(a, b, c) return p + (x * a + y * b + z * c) * s end
	if busy then return end

	-- the right hand -----------------------------------------------------------
	if right then
		local w = E((st.k - 0.25) / 0.5)
		local pose = Pose(On(0, 0, HANDLE + 0.15), x, -z)
		local hold, low, wide = 0.92, 0.7, 0
		-- it lets go of the handle when the box lies on the shoulder and goes to its front end
		local over = E((st.up - 0.62) / 0.36)
		if over > 0 then
			pose = Mix(over, pose, Pose(On(-6.9, 0.2, -1.9), -y + z * 0.1, z * 0.92 + x * 0.34))
			pose.g = pose.g + Dir(fr, 2.5, 3, 0) * sin(over * pi)
			hold, low = Lerp(over, hold, 0.34) - 0.3 * sin(over * pi) * (1 - over), Lerp(over, low, 0.5)
		end
		if use > 0 then
			local key = KEYS[wpn:GetKey()]
			st.kx = Lerp(1 - exp(-dt * 16), st.kx or -0.4, t < 0.8 and key and key[1] or -0.4 + 0.5 * sin(now * 0.9))
			st.ky = Lerp(1 - exp(-dt * 16), st.ky or 1.2, t < 0.8 and key and key[2] or 1.2)
			local turn = key and key[3] and t < 0.8 and sin(clamp(t / 0.6, 0, 1) * pi * 2) * 0.35 or 0
			local f = Dir(fr, 0.5, -0.42, -0.72):GetNormalized()
			local tip = On(st.kx, st.ky, 3.75) + z * (1.1 * (1 - press))
			local there = Pose(tip - f * 2.7, Dir(fr, 0.3 + turn, 0.95, -0.28), f)
			pose = Mix(E((st.use - 0.35) / 0.6), pose, there) -- (the tip of the finger, not the fist)
			hold, low, wide = Lerp(use, hold, key and key[3] and t < 0.8 and 0.62 or 0.42), Lerp(use, low, 0.15), 0.25 * use
		end
		X.Right(ply, wpn, fr, H, pose, w, hold, nil, low, wide > 0 and wide or nil, true)
	end

	-- the left one: under it, and it helps it up on the shoulder ------------------------------
	if left then
		if other > 0 then
			X.Left(ply, wpn, fr, H, On(0, 0, HANDLE - 0.35), -z + y * 0.05, Dir(fr, 0, 1, 0), E((st.k - 0.25) / 0.5) * other, 0.95)
		else
			local help = E(st.up / 0.3) * (1 - E((st.up - 0.66) / 0.3)) * (1 - use)
			local w = max(help, E(st.use / 0.6))
			if w > 0 then
				-- (x points back on the shoulder and to the left in front: it is under the near end of it)
				local a, f = Lerp(use, -3.4, 4.2), LerpVector(use, Dir(fr, 0.35, 0.94, 0), Dir(fr, 0.86, 0.5, 0.1))
				X.Left(ply, wpn, fr, H, On(a, 0, -3.65), f, LerpVector(use, fr.up, z), w, 0.34)
			end
		end
	end
end

-- lean, twist, knees, roll, step, head: away from the weight, and along with the music
function BB.Body(ply)
	local st = all[ply]
	if not st or not st.box or CurTime() - st.at > 0.1 or ply.hgCraft or ply.hgDress or ply.hgGive then return end
	local k, walk, side = E(st.k), st.walk, sin(st.step)
	local use, up, other = E(st.use), E((st.up - 0.05) / 0.75), E(st.left)
	local rise = sin(up * pi) -- (the back and the knees lift it)
	local come = sin(k * pi)
	local p = st.pulse or 0
	local hang = (1 - use) * (1 - up) * (1 - 2 * other)
	return (1.2 * hang - 2 * up + 4.5 * use + 5 * rise - 1.2 * (st.hitch or 0) - st.dz * 1.5 + 0.7 * p) * k,
		(1.8 * side * walk + 7 * rise - 2.5 * up + 1.2 * p) * k + 8 * come,
		(0.2 + 0.7 * rise + 0.25 * use - 0.3 * (st.hitch or 0) - 0.5 * st.dz + 0.14 * abs(p)) * k + 0.4 * come,
		(-3.4 * hang - 2.6 * up + 0.8 * side * walk + 0.9 * sin(CurTime() * BEAT * 0.5) * (st.beat or 0)) * k, 0,
		(10 * use + 3.6 * p + 4 * rise) * k + 4 * come
end

-- put away: on the back, for everybody (the weapon itself is not sent to others then: NWInt fracRadio is its number)
local worn
function BB.Worn(ent, ply, wep)
	if IsValid(wep) and wep:GetClass() == "weapon_radio" then return end
	if ent == ply and ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes() then return end
	if EyePos():DistToSqr(ent:GetPos()) > 9000000 then return end
	local b = BB.BackOf(ent)
	if not b then return end
	if not IsValid(worn) then
		worn = ClientsideModel(weapons.GetStored("weapon_radio").WorldModel, RENDERGROUP_OPAQUE)
		if not IsValid(worn) then return end
		worn:SetNoDraw(true)
		worn:SetModelScale(BACK)
	end
	local a = BB.Angles(b)
	worn:SetPos(b.p) worn:SetAngles(a) worn:SetRenderOrigin(b.p) worn:SetRenderAngles(a)
	worn:SetupBones()
	worn:DrawModel()
	BB.Lights(ply:GetNWInt("fracRadio", 0), b.p, a, BACK)
end

function BB.Draw(wpn, m)
	local ply = wpn:GetOwner()
	local st = all[ply]
	if not st or not st.box or st.wpn ~= wpn or FrameNumber() - st.n > 1 then return false end
	local a = BB.Angles(st.box)
	m:SetModelScale(st.scale)
	m:SetPos(st.box.p) m:SetAngles(a) m:SetRenderOrigin(st.box.p) m:SetRenderAngles(a)
	m:SetupBones()
	m:DrawModel()
	BB.Lights(wpn, st.box.p, a, st.scale)
	return true
end