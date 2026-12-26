-- Spitting out a tooth that was knocked loose earlier (server: organism/tier_1/modules/
-- sv_teeth.lua). The tongue pushes at it, the head goes back a little, and out it comes: on
-- the floor, or into the left hand, to be looked at and let go.

hg = hg or {}

local sin, clamp, pi = math.sin, math.Clamp, math.pi
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function K(t, a, b) return E((t - a) / (b - a)) end

local SPIT = 1.42
local LEN = { [true] = 3.9, [false] = 2.9 }
local DROP = 3.35
local MODEL = "models/phobias/general/teeth.mdl"
local tooth

net.Receive("hg_toothspit", function()
	local ply, hand = net.ReadEntity(), net.ReadBool()
	if not IsValid(ply) then return end
	ply.hgTooth = { at = CurTime(), hand = hand }
end)

-- the state of it, or nothing
local function Get(ply)
	local s = ply.hgTooth
	if not s then return end
	local t = CurTime() - s.at
	if t < 0 or t > LEN[s.hand] or not ply:Alive() then ply.hgTooth = nil return end
	return s, t
end

-- how far the head is down, and to the side. Also the view of whoever does it
local function Head(s, t)
	-- working at it with the tongue
	local work = K(t, 0.1, 0.4) * (1 - K(t, 1.0, 1.2))
	local down = 7 * work + 1.5 * sin(t * 9) * work
	local tilt = 6 * sin(t * 5.2) * work
	-- drawn back, and out
	down = down - 7 * K(t, 1.05, 1.32) * (1 - K(t, 1.34, SPIT + 0.03))
	local out = K(t, 1.34, SPIT + 0.04)
	if s.hand then
		down = down + 20 * out * (1 - K(t, 1.7, 2.1)) + 27 * K(t, 1.7, 2.1) * (1 - K(t, 3.1, 3.7))
		tilt = tilt - 7 * K(t, 1.8, 2.2) * (1 - K(t, 3, 3.5))
	else
		down = down + 25 * out * (1 - K(t, 1.75, 2.6))
	end
	return down, tilt
end

local function Turn(ply, name, axis, deg)
	local b = ply:LookupBone(name)
	local m = b and ply:GetBoneMatrix(b)
	if not m then return end
	local ang, scale = m:GetAngles(), m:GetScale()
	ang:RotateAroundAxis(axis, deg)
	m:SetAngles(ang)
	m:SetScale(scale)
	hg.bone_apply_matrix(ply, b, m)
end

-- (called from hg.BodyDip, cl_item_hands.lua)
function hg.ToothHead(ply)
	local s, t = Get(ply)
	if not s or not hg.bone_apply_matrix then return end
	local down, tilt = Head(s, t)
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local right, fwd = yaw:Right(), yaw:Forward()
	Turn(ply, "ValveBiped.Bip01_Neck1", right, -down * 0.45)
	Turn(ply, "ValveBiped.Bip01_Head1", right, -down * 0.55)
	if tilt ~= 0 then Turn(ply, "ValveBiped.Bip01_Head1", fwd, tilt) end
end

-- (called from hg_pain_face_cl.lua) an expression, how much of it, how far the jaw is open
function hg.ToothFace(ply)
	local s, t = Get(ply)
	if not s then return end
	if t < 1.15 then return "probe", K(t, 0.1, 0.35) * (0.75 + 0.25 * sin(t * 11)), 0.1 * (0.5 + 0.5 * sin(t * 8)) end
	if t < 1.75 then return "spit", K(t, 1.15, 1.32) * (1 - K(t, 1.5, 1.75)), 0.2 * K(t, 1.36, 1.42) * (1 - K(t, 1.45, 1.6)) end
	return "grimace", 0.45 * (1 - K(t, 2, LEN[s.hand])), 0.05
end

-- the hand under the mouth, then held up to look at
function hg.ToothHands(ply, ent, wpn)
	local s, t = Get(ply)
	if not s or ent ~= ply or not IsValid(wpn) then return end
	local H = hg.FracHands
	local fr = H and H.Frame(ply)
	if not fr or not hg.CanUseLeftHand(ply) then return end
	local hm = H.BoneMat(ply, "ValveBiped.Bip01_Head1")
	if not hm then return end
	local mouth = hm:GetTranslation() + fr.fwd * 5.4 - fr.up * 0.4
	if s.hand then
		local under = mouth + fr.fwd * 2.4 - fr.up * 3.6
		local see = fr.mid + fr.fwd * 13.5 - fr.right * 4.5 - fr.up * (4.6 + 0.3 * sin(t * 2.2))
		local go = K(t, 1.6, 2.05)
		-- tipped out at the end
		local tip = K(t, DROP - 0.28, DROP + 0.05)
		local palm = LerpVector(go, under, see) - fr.right * (2 * tip)
		local f = LerpVector(go, fr.right * 0.9 + fr.fwd * 0.25, fr.right * 0.55 + fr.fwd * 0.8 + fr.up * 0.1)
		local n = LerpVector(tip, fr.up * 0.95 - fr.fwd * 0.2, -fr.right * 0.85 - fr.up * 0.35 + fr.fwd * 0.2)
		local ang = H.PalmAngle(f, n)
		local w = K(t, 0.85, 1.25) * (1 - K(t, DROP + 0.1, LEN[true]))
		local pos = H.Reach(fr, "L", H.WristFor(palm, ang), 21)
		local pole = H.ElbowFor(fr, "L", pos, ang)
		ang = H.Bend((pos - H.Elbow(ply, fr.L, pole, pos)):GetNormalized(), ang)
		ply.lerp_lh = 1
		H.Pole(ply, "L", pole, w)
		H.Place(ply, wpn, "L", pos, ang, w)
		-- a hollow hand; it opens to let it fall
		H.Fingers(ply, "L", { Lerp(tip, -20, -6), Lerp(tip, -24, -10), Lerp(tip, -14, -6), w = w, thumb = Angle(0, -8, 0) })
		s.palm = w > 0.8 and t > SPIT + 0.05 and t < DROP and palm or nil
		return
	end
	-- the back of the hand across the lips, when there is one free
	if t < 1.75 or not (hg.EMPTY and hg.EMPTY[wpn:GetClass()] or H.EMPTY[wpn:GetClass()]) or wpn.GetFists and wpn:GetFists() then return end
	local pass = K(t, 2.05, 2.35)
	local press = K(t, 1.95, 2.07) * (1 - K(t, 2.3, 2.42))
	local palm = mouth + fr.fwd * (3 - 1.3 * press) + fr.right * Lerp(pass, 2.6, -5) - fr.up * 0.6
	local ang = H.PalmAngle(fr.right * Lerp(pass, 0.95, 0.6) + fr.fwd * Lerp(pass, 0.1, 0.7) + fr.up * 0.12, fr.fwd * 0.9 - fr.up * 0.4)
	local w = K(t, 1.75, 2.05) * (1 - K(t, 2.35, 2.8))
	ply.lerp_lh = 1
	H.ElbowOut(ply, fr, "L", 16, 3, 1)
	H.Place(ply, wpn, "L", H.Reach(fr, "L", H.WristFor(palm, ang), 21), ang, w)
	H.Fingers(ply, "L", { -70, -90, -56, w = w, tuck = 1 })
end

-- the tooth on the palm
hook.Add("PostPlayerDraw", "hg_toothspit", function(ply)
	local s, t = Get(ply)
	if not s or not s.hand then return end
	if t > SPIT and not s.wet then
		s.wet = true
		local m = ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_Head1") or 0)
		if m and hg.addBloodPart then
			local fwd = Angle(0, ply:EyeAngles().y, 0):Forward()
			for _ = 1, 3 do hg.addBloodPart(m:GetTranslation() + fwd * 6 + VectorRand(-0.5, 0.5), fwd * 20 + Vector(0, 0, -50) + VectorRand(-10, 10), nil, 0.5, 0.5, false, false, ply) end
		end
	end
	if not s.palm then return end
	if not IsValid(tooth) then
		tooth = ClientsideModel(MODEL)
		if not IsValid(tooth) then return end
		tooth:SetNoDraw(true)
	end
	local b = ply:LookupBone("ValveBiped.Bip01_L_Hand")
	local m = b and ply:GetBoneMatrix(b)
	if not m then return end
	local ang = m:GetAngles()
	local pos = m:GetTranslation() + ang:Forward() * 3.6 + ang:Right() * 1.35
	-- it drops into the hand first
	local fall = 1 - clamp((t - SPIT) / 0.12, 0, 1)
	pos = pos + Vector(0, 0, 3 * fall)
	ang:RotateAroundAxis(ang:Right(), 40)
	tooth:SetPos(pos)
	tooth:SetAngles(ang)
	tooth:SetupBones()
	tooth:DrawModel()
end)

-- your own eyes go with the head
hook.Add("PostHGCalcView", "hg_toothspit", function(ply, view)
	local s, t = Get(ply)
	if not s or not view.angles or IsValid(ply.FakeRagdoll) then return end
	if hg.ThroughOwnEyes and not hg.ThroughOwnEyes() then return end
	local down, tilt = Head(s, t)
	view.angles.p = clamp(view.angles.p + down * (s.hand and 0.9 or 0.45), -89, 89)
	view.angles.r = view.angles.r + tilt * 0.25
end)