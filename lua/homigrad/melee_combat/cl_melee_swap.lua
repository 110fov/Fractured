-- Changing how a melee weapon is held (R + LMB). A knife is let go of for a moment, turns
-- over in the palm and is caught again; a hammer's handle is spun half round so that the
-- claw or the face looks forward. Everybody sees it: the mode itself is networked.
-- Called from weapon_melee.lua (drawing) and hg.MainTPIKFunction in cl_tpik.lua (fingers).

hg = hg or {}
hg.MeleeSwap = hg.MeleeSwap or {}
local MS = hg.MeleeSwap

local LEN = 0.52
local TURN_FROM, TURN_TO = 0.14, 0.76 -- the part of it in which the weapon turns

local function Ease(x)
	x = math.Clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- the mode it is in: knives a bool, the hammer 1 or 2
local function Mode(wep)
	if wep.ModePoses then return wep:GetNetVar("AttackMode", 1) == 2 end
	return wep:GetNetVar("mode") and true or false
end

-- 0..1 through the swap, nil when there is none
function MS.Progress(wep)
	local at = wep.hgSwapAt
	if not at then return end
	local x = (CurTime() - at) / LEN
	if x >= 1 or x < 0 then wep.hgSwapAt = nil return end
	return x
end

-- once a frame, while it is drawn in somebody's hand
function MS.Check(wep, owner)
	local mode = Mode(wep)
	if wep.hgSwapOwner ~= owner then
		wep.hgSwapOwner, wep.hgSwapMode = owner, mode
		return
	end
	if wep.hgSwapMode == mode then return end
	wep.hgSwapMode, wep.hgSwapAt = mode, CurTime()
	if not wep.ModePoses then
		sound.Play("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", owner:EyePos(), 52, math.random(118, 128), 0.35)
	end
end

-- the hand comes in and tips over a little, and gives when the handle lands in it
function MS.Pose(wep, owner, pos, ang)
	local x = MS.Progress(wep)
	if not x then return pos, ang end
	local k = Ease(x / 0.3) * (1 - Ease((x - 0.55) / 0.45))
	local catch = math.sin(math.Clamp((x - 0.68) / 0.32, 0, 1) * math.pi)
	local eye = owner:EyeAngles()
	pos = pos - eye:Forward() * (2.2 * k) - eye:Right() * (1.6 * k) + eye:Up() * (1.5 * k - 0.9 * catch)
	ang:RotateAroundAxis(eye:Forward(), -16 * k)
	ang:RotateAroundAxis(eye:Right(), 11 * k - 5 * catch)
	return pos, ang
end

-- where the handle lies in the hand, and the axis it turns over
local function Palm(hand)
	local a = hand:GetAngles()
	return hand:GetTranslation() + a:Forward() * 3.4 + a:Right() * 1.1, a:Right()
end

local function Turned(wep)
	local x = MS.Progress(wep)
	if not x or wep.ModePoses then return end
	local k = Ease((x - TURN_FROM) / (TURN_TO - TURN_FROM))
	if k <= 0 or k >= 1 then return end
	return k * (wep.hgSwapMode and 360 or -360)
end

-- a knife that is its own model: every bone that is not the hand goes round
function MS.TurnBones(wep, model)
	local deg = Turned(wep)
	if not deg then return end
	local b = model:LookupBone("ValveBiped.Bip01_R_Hand")
	local hand = b and model:GetBoneMatrix(b)
	if not hand then return end
	local at, axis = Palm(hand)
	local turn = Angle()
	turn:RotateAroundAxis(axis, deg)
	for i = 0, model:GetBoneCount() - 1 do
		if not string.find(model:GetBoneName(i) or "", "Bip01", 1, true) then
			local m = model:GetBoneMatrix(i)
			if m then
				local a, off, scale = m:GetAngles(), m:GetTranslation() - at, m:GetScale()
				a:RotateAroundAxis(axis, deg)
				off:Rotate(turn)
				m:SetTranslation(at + off)
				m:SetAngles(a)
				m:SetScale(scale)
				model:SetBoneMatrix(i, m)
			end
		end
	end
end

-- a knife drawn as another model in the hand of this one
function MS.TurnModel(wep, model, pos, ang)
	local deg = Turned(wep)
	if not deg then return pos, ang end
	local b = model:LookupBone("ValveBiped.Bip01_R_Hand")
	local hand = b and model:GetBoneMatrix(b)
	if not hand then return pos, ang end
	local at, axis = Palm(hand)
	local off, turn = pos - at, Angle()
	turn:RotateAroundAxis(axis, deg)
	off:Rotate(turn)
	ang = Angle(ang)
	ang:RotateAroundAxis(axis, deg)
	return at + off, ang
end

-- a turned as little as possible until what points along dir points along aim
local function Tip(a, dir, aim)
	local axis = dir:Cross(aim)
	local s = axis:Length()
	local out = Angle(a)
	if s > 0.001 then
		axis:Mul(1 / s)
		out:RotateAroundAxis(axis, math.deg(math.atan2(s, dir:Dot(aim))))
	end
	return out
end

-- The hammer: from the one way it lies in the hand (weapon_hammer.lua: ModePoses) round its
-- own handle (its Y) to the other. mat: the bone both are written down for
function MS.HammerPose(wep, mat)
	local x = MS.Progress(wep)
	local to = wep.ModePoses[wep.hgSwapMode and 2 or 1]
	local bp, ba = mat:GetTranslation(), mat:GetAngles()
	local p2, a2 = LocalToWorld(to[1], to[2], bp, ba)
	if not x then return p2, a2 end
	local k = Ease((x - TURN_FROM) / (TURN_TO - TURN_FROM))
	if k >= 1 then return p2, a2 end
	local from = wep.ModePoses[wep.hgSwapMode and 1 or 2]
	local p1, a1 = LocalToWorld(from[1], from[2], bp, ba)
	if k <= 0 then return p1, a1 end

	local h1, h2 = -a1:Right(), -a2:Right()
	local h = LerpVector(k, h1, h2)
	h:Normalize()
	local f1, f2 = Tip(a1, h1, h2):Forward(), a2:Forward()
	local by = math.deg(math.atan2(f1:Cross(f2):Dot(h2), f1:Dot(f2)))
	local out = Tip(a1, h1, h)
	out:RotateAroundAxis(h, by * k)
	return LerpVector(k, p1, p2), out
end

-- the fingers let it turn and close on it again
function MS.Hands(ply, wpn)
	local x = wpn.hgSwapAt and MS.Progress(wpn)
	local H = hg.FracHands
	if not x or not H or not hg.CanUseRightHand(ply) then return end
	local w = Ease(x / 0.16) * (1 - Ease((x - 0.7) / 0.2))
	if w <= 0 then return end
	H.Fingers(ply, "R", { -14, -24, -14, w = w * 0.85, thumb = Angle(0, 8, 0) })
end