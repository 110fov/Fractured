-- Changing how a melee weapon is held (R + LMB). A knife is let go of for a moment, turns
-- over in the palm and is caught again; a hammer's handle is spun half round so that the
-- claw or the face looks forward. Everybody sees it: the mode itself is networked.
-- Called from weapon_melee.lua (drawing) and hg.MainTPIKFunction in cl_tpik.lua (fingers).

hg = hg or {}
hg.MeleeSwap = hg.MeleeSwap or {}
local MS = hg.MeleeSwap

local LEN = 0.6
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

---------------------------------------------------------------------------
-- The two ways a knife is held. To slash it is out at the side, point forward of the
-- thumb; to stab the fist is up and the blade hangs down out of it. Models come one way or
-- the other, so for one of the two it is turned over in the hand.
---------------------------------------------------------------------------
local KNIFE = {
	weapon_melee = true, weapon_kabar = true, weapon_bayonet = true, weapon_buck200knife = true, weapon_sogknife = true,
	weapon_kitchenknife = true, weapon_pocketknife = true, weapon_scalpel = true, weapon_tridagger = true,
}
local downward = {} -- class -> the model is made blade down
local function Down(wep)
	local c = wep:GetClass()
	if downward[c] ~= nil and wep.hgMeasure then return downward[c] end
	local MI = hg.MeleeInspect
	if not MI or not MI.Measure then return end
	local m = wep.hgMeasure or MI.Measure(wep)
	if not m then return end
	wep.hgMeasure = m
	downward[c] = m.axis.z > 0.3
	return downward[c]
end

-- something else is being done with it: then it is held as the model has it
local function Other(wep, owner)
	return wep.CanSuicide and owner.suiciding or wep.cutthroat and wep.cutthroat + 1 > CurTime() or wep.hgCharge or (wep.hgTossHand or 0) > CurTime()
		or wep.GetBlocking and wep:GetBlocking() or owner:GetNWFloat("InLegKick", 0) > CurTime()
end

function MS.Stance(wep, owner)
	if not KNIFE[wep:GetClass()] or wep.ModePoses then return end
	local down = Down(wep)
	if down == nil then return end
	local s = wep.hgStance
	local slash = Mode(wep) and 1 or 0
	if not s then
		s = { slash = slash, on = 1, held = 1 }
		wep.hgStance = s
	end
	local x = MS.Progress(wep)
	if x then s.slash = Lerp(Ease((x - 0.05) / 0.85), 1 - slash, slash) else s.slash = slash end
	local now = CurTime()
	local hitAt = wep.GetLastAttack and wep:GetLastAttack() or 0
	if s.hitAt ~= hitAt then s.hitAt, s.beganAt = hitAt, now end
	local since = now - hitAt
	-- a thrust with a knife that is made for it is turned into a stab from above. All other
	-- swings have moves of their own
	s.stab = not down and slash == 0 and since < 0.5 and wep.GetAttackType and wep:GetAttackType() == 1
	if s.stab then
		local wind = math.max(hitAt - s.beganAt, 0.12)
		s.raise = since < 0 and Ease((now - s.beganAt) / (wind * 0.7)) or 1 - Ease(since / 0.05)
		s.drive = since < 0 and 0 or Ease(since / 0.06) * (1 - Ease((since - 0.14) / 0.34))
	end
	local swing = not s.stab and (wep.GetInAttack and wep:GetInAttack() or since > -0.7 and since < 0.22)
	local other = Other(wep, owner)
	s.on = math.Approach(s.on, (swing or other) and 0 or 1, FrameTime() / (swing and 0.09 or 0.24))
	s.held = math.Approach(s.held, other and 0 or 1, FrameTime() / 0.2)
	s.turned = down and s.slash or 1 - s.slash
	s.down = down
	return s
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

-- Before the eyes: where the fist is (forward, left, up) and where the blade points. Both are
-- given outright, so a knife made one way and a knife made the other end up held alike
local SLASH_AT, SLASH_TO = Vector(10.5, -6.6, -6), Vector(0.2, 0.86, 0.42)
local STAB_AT, STAB_TO = Vector(10.8, -4.6, -4), Vector(0.3, 0.42, -0.86)

local function Move(wep, pos, ang, eye, slash, w, add, tilt, side)
	local model = wep.worldModel
	local b = IsValid(model) and model:LookupBone("ValveBiped.Bip01_R_Hand")
	local mat = b and (wep.hgHold and wep.hgHold[b] or model:GetBoneMatrix(b))
	if not mat or w <= 0 then return pos, ang end
	local off, turn = WorldToLocal(mat:GetTranslation(), mat:GetAngles(), model:GetPos(), model:GetAngles())
	local tr = wep:GetOwner().cachedeyetrace -- just made by ModelAnim
	if off:LengthSqr() > 70 * 70 or not tr then return pos, ang end
	local from = tr.StartPos
	-- in the eyes' own frame from here
	local lp, la = WorldToLocal(pos, ang, from, eye)
	local hp, ha = LocalToWorld(off, turn, lp, la)
	local ax = wep.hgMeasure.axis
	local up, down = ax, Vector(-ax.x, ax.y, -ax.z)
	if wep.hgStance.down then up, down = down, up end
	local as = Tip(ha, (LocalToWorld(up, angle_zero, vector_origin, ha)), SLASH_TO:GetNormalized())
	if not wep.hgStance.down then as:RotateAroundAxis(SLASH_TO:GetNormalized(), 34) end -- the side of the blade is seen
	local at = Tip(ha, (LocalToWorld(down, angle_zero, vector_origin, ha)), STAB_TO:GetNormalized())
	local h = LerpAngle(slash, at, as)
	h:RotateAroundAxis(Vector(0, 1, 0), tilt)
	h:RotateAroundAxis(Vector(1, 0, 0), side)
	h = LerpAngle(w, ha, h)
	-- the hand carries on what it was doing (walking, turning, breathing) about that place
	local rest = wep.hgStance.rest or Vector(hp)
	rest = LerpVector(math.min(FrameTime() * 1.6, 1), rest, hp)
	if not wep.hgStance.stab then wep.hgStance.rest = rest end
	local want = LerpVector(slash, STAB_AT, SLASH_AT) + (hp - rest) * (wep.hgStance.stab and 0.2 or 1) + add
	local p = LerpVector(w, hp, want)
	-- and the model hung from the eyes so that its hand is there
	local mp, ma = WorldToLocal(vector_origin, angle_zero, off, turn)
	mp, ma = LocalToWorld(mp, ma, p, h)
	return LocalToWorld(mp, ma, from, eye)
end

local function Bell(x, from, top, to)
	if x <= from or x >= to then return 0 end
	return x < top and Ease((x - from) / (top - from)) or 1 - Ease((x - top) / (to - top))
end

-- where the hand is for it, and what it does while the weapon turns over
function MS.Pose(wep, owner, pos, ang)
	local x = MS.Progress(wep)
	local eye = owner:EyeAngles()
	local s = MS.Stance(wep, owner)
	if s then
		local look = wep.hgLook and 1 - Ease(wep.hgLook.w or 0) or 1
		local w = s.on * look
		local now = CurTime()
		local add, tilt, side = Vector(0, 0, math.sin(now * 1.7) * 0.2), math.sin(now * 1.3 + 1) * 2, math.sin(now * 1.1) * 2.4
		local slash = s.slash
		if s.stab then
			-- from above: the fist goes up beside the head and comes down into them
			local raise, drive = s.raise, s.drive
			add = add + Vector(-2.5 * raise + 8 * drive, 1.6 * drive, 6.5 * raise - 4.5 * drive)
			tilt = tilt - 34 * raise + 26 * drive
		end
		-- the change itself
		if x then
			local k = Bell(x, 0, 0.42, 0.9)
			local catch = Bell(x, 0.66, 0.8, 1)
			add = add + Vector(-1.5 * k, 1.8 * k, 2.4 * k - 1.7 * catch)
			tilt, side = tilt - 16 * k + 10 * catch, side - 16 * k
		end
		return Move(wep, pos, ang, eye, slash, w, add, tilt, side)
	end
	if not x then return pos, ang end
	local k = Ease(x / 0.3) * (1 - Ease((x - 0.55) / 0.45))
	local catch = math.sin(math.Clamp((x - 0.68) / 0.32, 0, 1) * math.pi)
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
	if wep.ModePoses or not IsValid(wep:GetOwner()) then return end
	local x, s = MS.Progress(wep), wep.hgStance
	if s and s.turned then
		local look = wep.hgLook and 1 - Ease(wep.hgLook.w or 0) or 1
		if not x then
			if s.turned * look * s.held <= 0 then return end
			return 180 * s.turned * look * s.held, 0
		end
		-- over in the air: once round and half as far again, and up out of the palm a little
		local k = Ease((x - TURN_FROM) / (TURN_TO - TURN_FROM))
		local to = wep.hgSwapMode == s.down -- it ends turned
		return (to and 0 or 180) + 540 * k, 2.4 * math.sin(k * math.pi)
	end
	if not x then return end
	local k = Ease((x - TURN_FROM) / (TURN_TO - TURN_FROM))
	if k <= 0 or k >= 1 then return end
	return k * (wep.hgSwapMode and 360 or -360), 0
end

-- a knife that is its own model: every bone that is not the hand goes round
function MS.TurnBones(wep, model)
	local deg, lift = Turned(wep)
	if not deg then return end
	local b = model:LookupBone("ValveBiped.Bip01_R_Hand")
	local hand = b and model:GetBoneMatrix(b)
	if not hand then return end
	local at, axis = Palm(hand)
	local turn, float = Angle(), Vector(0, 0, lift)
	turn:RotateAroundAxis(axis, deg)
	for i = 0, model:GetBoneCount() - 1 do
		if not string.find(model:GetBoneName(i) or "", "Bip01", 1, true) then
			local m = model:GetBoneMatrix(i)
			if m then
				local a, off, scale = m:GetAngles(), m:GetTranslation() - at, m:GetScale()
				a:RotateAroundAxis(axis, deg)
				off:Rotate(turn)
				m:SetTranslation(at + off + float)
				m:SetAngles(a)
				m:SetScale(scale)
				model:SetBoneMatrix(i, m)
			end
		end
	end
end

-- a knife drawn as another model in the hand of this one
function MS.TurnModel(wep, model, pos, ang)
	local deg, lift = Turned(wep)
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
	off.z = off.z + lift
	return at + off, ang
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