-- The body during a vault (movement/sh_vaulting.lua). While you are taken over
-- something the speed is zero, so the animation underneath is just standing or
-- hanging in the air: everything that moves is put on top of it here.
-- Five ways over, picked by the server from the height and the speed:
--   SIDE   low: one hand on it, both legs swung past on the other side
--   KONG   waist high: both hands down, the knees through between them
--   DIVE   at a run: hands first, stretched out over it
--   STEP   up onto something low: a foot up, a hand to push off
--   CLIMB  up onto something high: hung on both hands, a knee up, stood up from it
-- hg.VaultBody is called before the arms are put on what they hold, hg.VaultArms after
-- (cl_move_pose.lua). A hand that holds something keeps it, the other one does the work.

hg = hg or {}

local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local clamp, sin = math.Clamp, math.sin
local cvOn = CreateClientConVar("hg_vault_pose", "1", true, false, "The whole body takes part in a vault (0 = only the old left arm)", 0, 1)

local SIDE, KONG, DIVE, STEP, CLIMB = 1, 2, 3, 4, 5
local TAIL = 0.3 -- seconds it takes to come out of it

local function Ease(x)
	x = clamp(x, 0, 1)
	return x * x * x * (x * (x * 6 - 15) + 10)
end

-- up over inn, down again over out
local function Hump(t, from, inn, back, out) return Ease((t - from) / inn) * (1 - Ease((t - back) / out)) end

-- a smooth line through { time, value, time, value ... }: it does not stop at every key
local function Along(k, t)
	local n = #k
	if t <= k[1] then return k[2] end
	if t >= k[n - 1] then return k[n] end
	local i = 1
	while t > k[i + 2] do i = i + 2 end
	local t0, v0, t1, v1 = k[i], k[i + 1], k[i + 2], k[i + 3]
	local d = t1 - t0
	local a = i > 1 and (v1 - k[i - 1]) / (t1 - k[i - 2]) or 0
	local b = i + 5 <= n and (k[i + 5] - v0) / (k[i + 4] - t0) or 0
	local u = (t - t0) / d
	local uu, uuu = u * u, u * u * u
	return (2 * uuu - 3 * uu + 1) * v0 + (uuu - 2 * uu + u) * d * a + (3 * uu - 2 * uuu) * v1 + (uuu - uu) * d * b
end

-- Time runs 0..1 over the vault and on past it. lean: forward from the hips. chest: the
-- back on top of that. roll: onto the left side. x/z: the hips. Feet: forward, out, up
-- from the hip joint. plant: when the hands are on it. on/off: when the first and the
-- second foot go up onto the ledge
local STYLES = {
	[SIDE] = {
		lean = { 0, 0, 0.22, 15, 0.5, 13, 0.8, 12, 1, 5, 1.2, 0 },
		chest = { 0, 0, 0.25, 10, 0.6, 6, 1, 6, 1.2, 0 },
		roll = { 0, 0, 0.2, 9, 0.5, 33, 0.78, 15, 1.05, 0 },
		yaw = { 0, 0, 0.3, -8, 0.6, -16, 1, 0 },
		x = { 0, 0, 1, 0 },
		z = { 0, 0, 0.25, -2, 0.5, 4, 0.9, 0 },
		R = { x = { 0, 2, 0.24, 0, 0.5, 16, 0.76, 20, 1, 10 }, y = { 0, 2, 0.24, 9, 0.5, 21, 0.76, 9, 1, 2 }, z = { 0, -34, 0.24, -25, 0.5, -6, 0.76, -22, 1, -33 } },
		L = { x = { 0, -6, 0.24, -17, 0.5, 6, 0.76, 12, 1, 4 }, y = { 0, 1, 0.24, -4, 0.5, -20, 0.76, -5, 1, 2 }, z = { 0, -33, 0.24, -27, 0.5, -11, 0.76, -27, 1, -34 } },
		plant = { 0, 0.2, 0.55, 0.22 }, one = true,
	},
	[KONG] = {
		lean = { 0, 0, 0.2, 24, 0.42, 46, 0.62, 30, 0.85, 4, 1.05, -3, 1.25, 0 },
		chest = { 0, 0, 0.3, 12, 0.6, 16, 0.9, 4, 1.2, 0 },
		roll = { 0, 0, 1, 0 },
		yaw = { 0, 0, 1, 0 },
		x = { 0, 0, 1, 0 },
		z = { 0, 0, 0.2, -2, 0.45, 6, 0.8, 1, 1, 0 },
		R = { x = { 0, -4, 0.22, -20, 0.48, 2, 0.72, 20, 1, 8 }, y = { 0, 2, 0.5, 0, 1, 2 }, z = { 0, -34, 0.22, -25, 0.48, -12, 0.72, -17, 1, -33 } },
		L = { x = { 0, 2, 0.22, -14, 0.52, 3, 0.76, 17, 1, 2 }, y = { 0, 2, 0.5, 0, 1, 2 }, z = { 0, -34, 0.22, -28, 0.52, -13, 0.76, -21, 1, -34 } },
		plant = { 0, 0.2, 0.52, 0.2 },
	},
	[DIVE] = {
		lean = { 0, 0, 0.18, 30, 0.42, 74, 0.6, 66, 0.82, 22, 1, 6, 1.25, 0 },
		chest = { 0, 0, 0.2, 6, 0.42, -8, 0.65, 10, 0.9, 12, 1.2, 0 },
		roll = { 0, 0, 0.45, 5, 1, 0 },
		yaw = { 0, 0, 0.45, 5, 1, 0 },
		x = { 0, 0, 0.45, -5, 1, 0 },
		z = { 0, 0, 0.18, -3, 0.45, 2, 0.8, 1, 1, 0 },
		R = { x = { 0, -6, 0.2, -23, 0.45, -32, 0.62, -20, 0.8, 5, 1, 8 }, y = { 0, 2, 0.45, 2, 1, 2 }, z = { 0, -33, 0.2, -24, 0.45, -4, 0.62, -13, 0.8, -26, 1, -33 } },
		L = { x = { 0, 3, 0.2, -14, 0.45, -29, 0.66, -22, 0.84, -2, 1, 0 }, y = { 0, 2, 0.45, 4, 1, 2 }, z = { 0, -34, 0.2, -29, 0.45, -9, 0.66, -15, 0.84, -27, 1, -34 } },
		plant = { 0, 0.18, 0.58, 0.2 },
	},
	[STEP] = {
		lean = { 0, 0, 0.25, 20, 0.55, 25, 0.85, 9, 1.1, 0 },
		chest = { 0, 0, 0.3, 11, 0.6, 12, 1, 0 },
		roll = { 0, 0, 0.4, 5, 0.9, 0 },
		yaw = { 0, 0, 0.35, 8, 0.75, -4, 1.1, 0 },
		x = { 0, 0, 0.3, 2, 0.8, 0 },
		z = { 0, 0, 0.3, -6, 0.55, -9, 0.85, -3, 1.1, 0 },
		on = { 0.2, 0.32, 0.95, 0.3 }, off = { 0.54, 0.36, 1.02, 0.25 },
		plant = { 0.02, 0.24, 0.52, 0.28 }, one = true,
	},
	[CLIMB] = {
		lean = { 0, 0, 0.16, 6, 0.4, 34, 0.62, 44, 0.86, 18, 1.1, 0 },
		chest = { 0, 0, 0.16, -5, 0.4, 14, 0.65, 18, 0.95, 5, 1.2, 0 },
		roll = { 0, 0, 0.3, -6, 0.55, 7, 0.85, 0 },
		yaw = { 0, 0, 0.35, 8, 0.6, -7, 0.95, 0 },
		x = { 0, 0, 0.25, -4, 0.5, 0, 1, 0 },
		z = { 0, 0, 0.12, -7, 0.35, -21, 0.6, -20, 0.85, -8, 1.12, 0 },
		on = { 0.3, 0.28, 0.98, 0.3 }, off = { 0.58, 0.32, 1.02, 0.25 },
		plant = { 0, 0.12, 0.68, 0.24 }, hang = true,
	},
}

-- the server says when; the picture of somebody else runs a little behind that
-- o: style, from, to, top (height of the ledge), dist (how far it is), height, dur
function hg.StartVaultPose(ply, o)
	if not cvOn:GetBool() or not STYLES[o.style] then return false end
	local dir = Vector(o.to.x - o.from.x, o.to.y - o.from.y, 0)
	if dir:LengthSqr() < 1 then dir = Angle(0, ply:EyeAngles().y, 0):Forward() end
	dir:Normalize()
	o.f, o.r = dir, dir:Angle():Right()
	o.edge = o.from + dir * o.dist
	o.edge.z = o.top
	o.at = CurTime() + (ply == LocalPlayer() and 0 or 0.08)
	o.born = CurTime()
	o.far = math.Distance(o.from.x, o.from.y, o.to.x, o.to.y)
	o.up = o.to.z - o.from.z
	ply.hgVaultPose = o
	return true
end

-- Where they are drawn says how far along they really are (that lags behind the server by
-- a different amount for everybody): the clock is kept to that
local function Clock(o, ply)
	if o.frame == FrameNumber() then return end
	o.frame = FrameNumber()
	local now = CurTime()
	local dt = clamp(now - (o.seen or now), 0, 0.1)
	o.seen = now
	local at = ply:GetPos() - o.from
	local gone
	if o.style >= STEP then
		-- (the way up is out by a cubic ease, see Move in sh_vaulting.lua)
		local k = o.up > 8 and at.z / o.up or 1
		if k > 0.02 and k < 0.97 then gone = (1 - (1 - k) ^ (1 / 3)) / 1.5 end
		if k <= 0.02 then gone = 0 end
	else
		local k = at:Dot(o.f) / math.max(o.far, 1)
		if k < 0.66 then gone = math.max(k, 0) end
	end
	if not gone or ply:ZCVaultState() == 0 and now - o.born > 0.4 then return end
	local off = now - gone * o.dur - o.at
	-- held at the start until they move, then only pulled into step
	if gone < 0.02 then
		if off > 0.02 and (o.held or 0) < 0.4 then o.held = (o.held or 0) + dt o.at = now - 0.02 end
	else
		o.at = o.at + clamp(off, -0.25, 0.25) * (1 - math.exp(-dt * 14))
	end
end

local function Playing(ent, ply)
	local o = ply.hgVaultPose
	if not o or ent ~= ply then return end
	Clock(o, ply)
	local t = CurTime() - o.at
	if t > o.dur + TAIL or t < -1 or CurTime() - o.born > o.dur + TAIL + 0.6 or not ply:Alive() or IsValid(ply:GetNWEntity("FakeRagdoll")) then
		ply.hgVaultPose = nil
		return
	end
	if t < 0 or not hg.PoseTools or not hg.ReachLimb then return end
	-- how much of it is on the body: in quickly, out once the feet are down
	return o, t / o.dur, Ease(t / math.min(0.12, o.dur * 0.3)) * (1 - Ease((t - o.dur * 0.92) / (TAIL + o.dur * 0.08)))
end

local function Own(ply) return ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes() end

-- one leg: to a place given from its hip, or onto the ledge
local function Leg(ent, side, o, S, u, w)
	local T = hg.PoseTools
	local hip, foot = T.PosOf(ent, B .. side .. "_Thigh"), T.PosOf(ent, B .. side .. "_Foot")
	if not hip or not foot then return end
	local s = side == "R" and 1 or -1
	local f, r = o.f, o.r
	local want, bend, on
	if S.on then
		local first = side == "R"
		local g = first and S.on or S.off
		on = Ease((u - g[1]) / g[2])
		w = w * (1 - Ease((u - g[3]) / g[4]))
		-- until it goes up it hangs, or stays on the floor it pushes off from
		local down
		if S.hang then
			down = hip + f * (first and -3 or -8 - 6 * Hump(u, 0.35, 0.2, 0.55, 0.2)) + r * (s * 1.5) - UP * (32 - 9 * Hump(u, 0, 0.15, 0.2, 0.25))
			local over = (down - o.edge):Dot(f) + 4.5
			if over > 0 then down = down - f * over end
		else
			down = o.from + f * (first and 2 or -5) + r * (s * 4) + UP * 4
		end
		local arc = sin(on * math.pi)
		-- over the edge, not through it
		want = LerpVector(on, down, o.edge + f * (first and 7 or 11) + r * (s * 4.5) + UP * 4.2)
			+ UP * (arc * (S.hang and 7 or 9)) - f * (arc * (S.hang and 9 or 5))
		bend = f + r * (s * 0.55) + UP * 0.35
	else
		local L = S[side]
		want = hip + f * Along(L.x, u) + r * (s * Along(L.y, u)) + UP * Along(L.z, u)
		-- never through what is underneath
		if (want - o.edge):Dot(f) > -5 and u < 0.8 then want.z = math.max(want.z, o.edge.z + 4) end
		bend = f + UP * 0.5 + r * (s * 0.25)
	end
	local b = ent:LookupBone(B .. side .. "_Foot")
	local m = on and on > 0.5 and ent:GetBoneMatrix(b)
	local flat = m and m:GetAngles()
	hg.ReachLimb(ent, B .. side .. "_Thigh", B .. side .. "_Calf", B .. side .. "_Foot", LerpVector(w, foot, want), bend, 0.985)
	-- the sole on the ledge, not hanging from the shin
	if flat then
		m = ent:GetBoneMatrix(b)
		m:SetAngles(LerpAngle(Ease((on - 0.5) * 2) * w, m:GetAngles(), flat))
		hg.bone_apply_matrix(ent, b, m)
	end
end

local function Fingers(ply, o, side, bend, w)
	local H = hg.FracHands
	if not H or not H.Fingers or w < 0.05 then return end
	local key = side == "L" and "fingersL" or "fingersR"
	local c = o[key] or {}
	o[key] = c
	c[1], c[2], c[3], c.w = -bend, -bend * 0.8, -bend * 0.4, w
	H.Fingers(ply, side, c)
end

function hg.VaultBody(ent, ply)
	local o, u, w = Playing(ent, ply)
	if not o then return end
	local S, T = STYLES[o.style], hg.PoseTools
	local pelvis = T.PosOf(ent, B .. "Pelvis")
	if not pelvis then return end
	local f, r = o.f, o.r

	-- fingers (put on after the arms): open and flat while they push
	local g = S.plant
	local grip = Hump(u, g[1], g[2], g[3], g[4]) * w
	local curl = S.hang and Lerp(Ease((u - 0.3) / 0.2), 38, 8) or 6
	if o.left then Fingers(ply, o, "L", curl, grip) end
	if o.right and not S.one then Fingers(ply, o, "R", curl, grip) end

	if Own(ply) then
		-- your camera sits on this body: only the legs move. Over something it is the
		-- legs in front of the camera (sh_vaulting.lua: StartViewLegs) that do
		if not o.viewlegs then
			Leg(ent, "R", o, S, u, w * 0.9)
			Leg(ent, "L", o, S, u, w * 0.9)
		end
		return
	end

	local lean, chest = Along(S.lean, u) * w, Along(S.chest, u) * w
	local roll, yaw = Along(S.roll, u) * w, Along(S.yaw, u) * w
	-- over something high the hips have to clear it
	local lift = Along(S.z, u)
	if not S.on then lift = lift + clamp(o.height - 38, 0, 18) * 0.35 * Hump(u, 0.1, 0.3, 0.55, 0.3) end
	-- (leaning about "right" by a positive angle tips backwards)
	T.TurnBone(ent, B .. "Pelvis", pelvis, r, -lean, yaw, f * (Along(S.x, u) * w) + UP * (lift * w), false, f, roll)
	local waist = T.PosOf(ent, B .. "Spine1")
	if waist then T.TurnBone(ent, B .. "Spine1", waist, r, -chest * 0.55, -yaw * 0.5, vector_origin, false, f, -roll * 0.25) end
	local back = T.PosOf(ent, B .. "Spine2")
	if back then T.TurnBone(ent, B .. "Spine2", back, r, -chest * 0.45, -yaw * 0.4, vector_origin, false, f, -roll * 0.2) end
	-- the eyes stay on where you are going
	local neck = T.PosOf(ent, B .. "Neck1")
	if neck then T.TurnBone(ent, B .. "Neck1", neck, r, (lean + chest) * 0.35, 0, vector_origin, false, f, -roll * 0.3) end
	local head = T.PosOf(ent, B .. "Head1")
	if head then T.TurnBone(ent, B .. "Head1", head, r, (lean + chest) * 0.3, 0, vector_origin, false, f, -roll * 0.2) end

	Leg(ent, "R", o, S, u, w)
	Leg(ent, "L", o, S, u, w)
end

local function Arm(ent, ply, side, o, S, u, w, own)
	local T = hg.PoseTools
	local shoulder, hand = T.PosOf(ent, B .. side .. "_UpperArm"), T.PosOf(ent, B .. side .. "_Hand")
	if not shoulder or not hand then return end
	local s = side == "R" and 1 or -1
	local f, r = o.f, o.r
	local k, want, bend, plant
	if S.one and side == "R" then
		-- nothing to push on: out for balance
		k = w * 0.95 * Hump(u, 0, 0.25, 0.85, 0.35)
		want = shoulder + f * (5 + 5 * u) + r * 17 + UP * (-7 + 9 * sin(clamp(u, 0, 1) * math.pi))
		bend = r * 0.4 - UP - f * 0.4
	else
		local g = S.plant
		plant = 1 - Ease((u - g[3]) / g[4])
		k = w * Ease((u - g[1]) / g[2]) * (1 - Ease((u - g[3] - g[4] * 0.8) / 0.3))
		local wide = S.one and (o.style == SIDE and 6 or 9) or 8.5
		local x = o.style == CLIMB and Lerp(Ease((u - 0.25) / 0.3), 1.5, 6) or o.style == DIVE and 12 or 6
		want = o.edge + f * x + r * (s * wide) + UP * 0.8
		if own then
			-- brought up to where you can see it while it goes there
			local eye = ply:EyePos()
			local ahead = (want - eye):Dot(f)
			local low = eye.z - 0.62 * math.max(ahead, 7) - 1
			if want.z < low then want.z = Lerp(clamp((ahead - 2) / 12, 0, 1), want.z, math.min(low, want.z + 17)) end
		end
		-- it stays where it was put; pushed off, it trails behind for a moment
		want = LerpVector(plant, shoulder - f * 6 + r * (s * 10) - UP * 15, want)
		bend = r * (s * 0.75) - f * 0.7 + UP * (S.hang and -0.2 or 0.25)
	end
	if k <= 0.01 then return end

	local H = hg.FracHands
	local flat
	if plant and H and H.PalmAngle then
		flat = H.PalmAngle(f + r * (-0.25 * s) - UP * 0.12, -UP)
		want = LerpVector(plant, want, H.WristFor(want, flat))
	end
	hg.ReachLimb(ent, B .. side .. "_UpperArm", B .. side .. "_Forearm", B .. side .. "_Hand", LerpVector(k, hand, want), bend, 0.985)
	if flat then
		local b = ent:LookupBone(B .. side .. "_Hand")
		local m = ent:GetBoneMatrix(b)
		if m then
			m:SetAngles(LerpAngle(k * plant, m:GetAngles(), flat))
			hg.bone_apply_matrix(ent, b, m)
		end
	end
end

function hg.VaultArms(ent, ply, wep)
	local o, u, w = Playing(ent, ply)
	if not o then return end
	local S, own = STYLES[o.style], Own(ply)
	local bare = not IsValid(wep) or wep.GetFists ~= nil or wep:GetClass() == "weapon_hg_coolhands"
	o.left = hg.CanUseLeftHand(ply) and not IsValid(ply:GetNetVar("carryent2"))
	o.right = bare and hg.CanUseRightHand(ply) and not IsValid(ply:GetNetVar("carryent"))
	if o.left then Arm(ent, ply, "L", o, S, u, w, own) end
	if o.right then Arm(ent, ply, "R", o, S, u, w, own) end
end
