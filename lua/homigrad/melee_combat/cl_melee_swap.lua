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
	weapon_kitchenknife = true, weapon_pocketknife = true, weapon_scalpel = true, weapon_tridagger = true, weapon_hg_scissors = true,
	weapon_hg_boxcutter = true, weapon_hg_swissknife = true, weapon_hg_pushdagger = true,
}
-- the blade comes out of the knuckles: these are punched with, and never turned over
local PUSH = { weapon_hg_pushdagger = true }
-- Turned over end for end, the edge looks at the wrist: to slash, such a knife is rolled half round
-- its own length as well, so that it is the edge that goes first. (true: it is, false: it is not, nil: as said)
local ROLL = { weapon_hg_boxcutter = true, weapon_hg_swissknife = true, weapon_buck200knife = false }
-- (the left one of two: homigrad/sh_dual_wield.lua)
function MS.Roll(class) return ROLL[class] end
-- Held for a thrust a knife leans towards the fingers. Leaning about the middle of the palm the handle of this
-- one came out through the first two of them: it leans less, and about the top of the fist, between the first
-- finger and the thumb. { how much of the lean, how far up the fist }. Only the stab; the slash stays as it is
local LEAN = { weapon_pocketknife = { 0.7, 1.8 } }
-- (the left one of two: homigrad/sh_dual_wield.lua)
function MS.Lean(class) return LEAN[class] end
local function Slant(s)
	local l = s.lean
	return s.cur.slant * (l and Lerp(s.slash, l[1], 1) or 1)
end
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
	if PUSH[wep:GetClass()] and not (wep.CanSuicide and owner.suiciding) and wep:GetBlocking() then return false end
	return wep.CanSuicide and owner.suiciding or wep.cutthroat and wep.cutthroat + 1 > CurTime() or (wep.hgTossHand or 0) > CurTime()
		or (wep.hgThrowForceUntil or 0) > CurTime() or wep.GetBlocking and wep:GetBlocking() or owner:GetNWFloat("InLegKick", 0) > CurTime()
end

-- How a knife moves. All of it before the eyes: where the fist is (forward, left, up), where the
-- blade points, where the palm faces, and how far the blade leans over in the hand towards the
-- fingers. rest -> wind -> hit -> past, and home again. A charged one is wound further and
-- goes further, by the same way. b: what the body does with it: lean, twist, step, roll
local function P(x, y, z, bf, bl, bu, pf, pl, pu, slant)
	return { at = Vector(x, y, z), to = Vector(bf, bl, bu):GetNormalized(), palm = Vector(pf, pl, pu):GetNormalized(), slant = slant or 0 }
end
local STYLE = {
	-- from the right shoulder across and down to the left
	slash = {
		rest = P(10.5, -6.6, -6, 0.2, 0.86, 0.42, 0.25, 0.25, -0.65), wind = P(6.8, -12, -1.2, -0.3, -0.2, 0.92, 0.6, 0.75, 0.35),
		hit = P(17.6, -1, -4.6, 0.55, 0.64, 0.45, 0.05, 0.6, -0.7, 14), past = P(10.5, 8, -9, 0.15, 0.88, 0.2, -0.8, 0.2, -0.45),
		b = { 9, 24, 4, -5 },
	},
	-- the arm across the body, out to the right with the back of the hand first
	cross = {
		rest = P(10.5, -6.6, -6, 0.2, 0.86, 0.42, 0.25, 0.25, -0.65), wind = P(8.4, 6, -3.6, -0.15, 0.8, 0.55, -0.8, 0.1, -0.4),
		hit = P(17.6, -2.4, -4.6, 0.6, 0.55, 0.5, 0, 0.62, -0.7, 14), past = P(10.5, -13.4, -6.4, 0.78, 0.15, 0.5, 0.2, 0.6, -0.7, 10),
		b = { 7, -24, 3, 5 },
	},
	-- the fist up beside the head, down into them
	stab = {
		rest = P(10.8, -4.6, -4, 0.3, 0.42, -0.86, -0.45, 0.8, 0.22), wind = P(7.4, -7.4, 4.6, 0.72, 0.2, -0.64, -0.17, 0.93, 0.1),
		hit = P(17, -2.6, -2.4, 0.6, 0.16, -0.78, -0.14, 0.94, 0.08), past = P(16, -1, -9.6, 0.24, 0.14, -0.96, -0.25, 0.92, 0.1),
		b = { 15, 15, 5, -3 },
	},
	-- held low, the point on them: back to the ribs, then the whole arm and the shoulder behind it
	thrust = {
		rest = P(10.8, -5.8, -6.2, 0.8, 0.38, 0.46, -0.3, 0.8, 0.3, 34), wind = P(0.6, -9.6, -10, 0.94, 0.22, 0.26, -0.25, 0.9, 0.2, 40),
		hit = P(18, -2.6, -6.8, 0.97, 0.12, 0.22, -0.15, 0.95, -0.2, 46), past = P(20.6, -1.6, -6, 0.98, 0.08, 0.16, -0.1, 0.9, -0.4, 50),
		b = { 15, 27, 9, -4 },
	},
	-- from above the right shoulder steeply down to the left hip
	chop = {
		rest = P(10.5, -6.6, -6, 0.2, 0.86, 0.42, 0.25, 0.25, -0.65), wind = P(6.2, -9.6, 5.4, -0.35, 0.1, 0.93, 0.6, 0.75, 0.2),
		hit = P(17.4, -1.6, -3, 0.62, 0.42, 0.62, 0, 0.72, -0.6, 14), past = P(11.5, 5.6, -14, 0.5, 0.74, -0.4, -0.5, 0.35, -0.75),
	},
	-- from low at the right hip up past the left shoulder
	rise = {
		rest = P(10.5, -6.6, -6, 0.2, 0.86, 0.42, 0.25, 0.25, -0.65), wind = P(6.8, -11.6, -13, 0.5, -0.4, 0.3, 0.25, 0.9, 0.35),
		hit = P(17.4, -2.2, -5.4, 0.62, 0.5, 0.5, 0.1, 0.75, -0.55, 14), past = P(11.4, 6.4, 2.6, -0.1, 0.75, 0.62, -0.6, 0.55, -0.3),
	},
	-- the point down: from wide out on the right, round into the side of them
	hook = {
		rest = P(10.8, -4.6, -4, 0.3, 0.42, -0.86, -0.45, 0.8, 0.22), wind = P(7.4, -14, -0.6, 0.55, 0.32, -0.74, -0.12, 0.92, 0.34),
		hit = P(17.2, -1.8, -3, 0.5, 0.62, -0.56, -0.2, 0.76, 0.6), past = P(14.4, 4.4, -5.4, 0.16, 0.82, -0.5, -0.5, 0.6, 0.6),
	},
	-- the point down, up from beside the hip under the ribs
	under = {
		rest = P(10.8, -4.6, -4, 0.3, 0.42, -0.86, -0.45, 0.8, 0.22), wind = P(5.6, -11, -14, 0.62, 0.1, -0.78, -0.1, 0.98, 0.05),
		hit = P(17, -2.8, -6.4, 0.93, 0.14, 0.34, -0.12, 0.98, -0.06), past = P(15.4, -1.4, 0.4, 0.62, 0.12, 0.78, -0.12, 0.98, -0.06),
	},
	-- the point down: from the left shoulder back out to the right
	back = {
		rest = P(10.8, -4.6, -4, 0.3, 0.42, -0.86, -0.45, 0.8, 0.22), wind = P(8.2, 6.4, -0.4, 0.35, -0.3, -0.86, -0.3, 0.76, -0.5),
		hit = P(17.4, -3, -3, 0.65, -0.44, -0.6, -0.1, 0.7, -0.66), past = P(12.2, -11.6, -5.2, 0.55, -0.64, -0.52, 0.2, 0.62, -0.7),
	},
	-- thrusts from other places: wide from the right, from the left hip, down over the guard, up under it
	thrustright = {
		rest = P(10.8, -5.8, -6.2, 0.8, 0.38, 0.46, -0.3, 0.8, 0.3, 34), wind = P(2.4, -13.6, -7.6, 0.8, 0.5, 0.26, -0.45, 0.82, 0.2, 38),
		hit = P(17.8, -2.4, -6, 0.86, 0.44, 0.2, -0.42, 0.88, -0.1, 44), past = P(19.4, 0.6, -5.6, 0.84, 0.5, 0.14, -0.46, 0.84, -0.2, 48),
	},
	thrustleft = {
		rest = P(10.8, -5.8, -6.2, 0.8, 0.38, 0.46, -0.3, 0.8, 0.3, 34), wind = P(5.2, 4.4, -9.4, 0.9, -0.26, 0.3, 0.2, 0.7, -0.6, 36),
		hit = P(18, -2, -6.4, 0.94, -0.2, 0.22, 0.14, 0.72, -0.62, 42), past = P(20.2, -3.8, -5.8, 0.94, -0.26, 0.16, 0.2, 0.7, -0.64, 46),
	},
	thrustdown = {
		rest = P(10.8, -5.8, -6.2, 0.8, 0.38, 0.46, -0.3, 0.8, 0.3, 34), wind = P(6.4, -10.6, -1.8, 0.9, 0.2, -0.3, -0.2, 0.95, 0.05, 40),
		hit = P(17.6, -2.4, -5, 0.84, 0.12, -0.5, -0.15, 0.96, -0.05, 46), past = P(18.4, -1.6, -8.4, 0.8, 0.1, -0.58, -0.12, 0.96, -0.05, 48),
	},
	thrustup = {
		rest = P(10.8, -5.8, -6.2, 0.8, 0.38, 0.46, -0.3, 0.8, 0.3, 34), wind = P(2.8, -9, -14, 0.84, 0.22, 0.46, -0.25, 0.92, 0.1, 38),
		hit = P(17.6, -2.6, -6.6, 0.8, 0.12, 0.58, -0.15, 0.96, 0, 42), past = P(18.6, -1.8, -3, 0.72, 0.1, 0.68, -0.12, 0.96, 0, 44),
	},

	-- a blade out of the fist. straight out from the chin, the fist turning over on the way
	jab = {
		rest = P(10.2, -5.4, -5.2, 0.84, 0.4, 0.36, -0.35, 0.62, -0.7), wind = P(5.6, -7.6, -4.4, 0.92, 0.26, 0.2, -0.2, 0.9, 0.1),
		hit = P(19.6, -1.8, -3.2, 0.99, 0.08, 0.02, 0, 0.12, -1), past = P(20.6, -1, -3.6, 0.99, 0.12, -0.04, 0, 0.02, -1),
		b = { 15, 27, 7, -4 },
	},
	-- round from wide on the right, the elbow up
	jabhook = {
		rest = P(10.2, -5.4, -5.2, 0.84, 0.4, 0.36, -0.35, 0.62, -0.7), wind = P(4.8, -14, -5.4, 0.9, -0.12, 0.3, 0.1, 0.85, -0.5),
		hit = P(16.6, -3.4, -3.2, 0.56, 0.82, 0.06, -0.3, 0.2, -0.92), past = P(11.6, 5.6, -3.8, -0.1, 0.98, -0.04, -0.5, -0.05, -0.85),
	},
	-- from the left shoulder, backhanded
	jabback = {
		rest = P(10.2, -5.4, -5.2, 0.84, 0.4, 0.36, -0.35, 0.62, -0.7), wind = P(8, 6.4, -3.4, 0.3, 0.86, 0.36, -0.9, 0.24, -0.3),
		hit = P(18.2, -1.8, -3.4, 0.98, -0.16, 0.06, -0.12, -0.3, -0.95), past = P(15.6, -8.6, -4.4, 0.78, -0.62, -0.02, -0.5, -0.6, -0.6),
	},
	-- over the guard and down behind the collar bone
	jabdown = {
		rest = P(10.2, -5.4, -5.2, 0.84, 0.4, 0.36, -0.35, 0.62, -0.7), wind = P(5.8, -8, 3.6, 0.62, 0.16, 0.76, 0.5, 0.8, -0.2),
		hit = P(17.6, -2.2, -0.6, 0.78, 0.14, -0.6, -0.5, 0.4, -0.76), past = P(16.6, -1, -8.4, 0.42, 0.14, -0.9, -0.84, 0.3, -0.4),
	},
	-- up under the ribs
	jabup = {
		rest = P(10.2, -5.4, -5.2, 0.84, 0.4, 0.36, -0.35, 0.62, -0.7), wind = P(4.4, -8.4, -14.6, 0.9, 0.16, -0.3, 0.1, 0.5, 0.84),
		hit = P(16.4, -2.8, -8.4, 0.6, 0.1, 0.8, -0.8, 0.2, 0.55), past = P(15, -2, -0.6, 0.2, 0.08, 0.98, -0.97, 0.1, 0.2),
	},
	-- raked across with one edge, back with the other, down over the face, up over it
	rake = {
		rest = P(10.4, -6.4, -5.4, 0.7, 0.62, 0.36, -0.3, 0.3, -0.9), wind = P(7.2, -12.6, -3, 0.84, -0.36, 0.4, 0.25, 0.4, -0.88),
		hit = P(17.6, -1.6, -3.6, 0.88, 0.46, 0.06, -0.1, 0.1, -0.98), past = P(10.4, 7.6, -7, 0.1, 0.98, -0.1, -0.35, 0, -0.94),
	},
	rakeback = {
		rest = P(10.4, -6.4, -5.4, 0.7, 0.62, 0.36, -0.3, 0.3, -0.9), wind = P(8.4, 6.8, -4, 0.2, 0.95, 0.2, -0.35, -0.05, -0.93),
		hit = P(17.8, -2.2, -3.8, 0.92, 0.34, 0.1, -0.1, 0.1, -0.98), past = P(10.8, -13.4, -5.4, 0.72, -0.68, 0.04, 0.1, 0.1, -0.98),
	},
	rakedown = {
		rest = P(10.4, -6.4, -5.4, 0.7, 0.62, 0.36, -0.3, 0.3, -0.9), wind = P(6.6, -7.4, 5, 0.45, 0.1, 0.88, 0.2, 0.96, 0),
		hit = P(17.6, -2, -2.4, 0.92, 0.14, 0.3, 0, 0.98, -0.1), past = P(12.4, 1.6, -13, 0.56, 0.3, -0.76, -0.2, 0.92, 0.2),
	},
	rakeup = {
		rest = P(10.4, -6.4, -5.4, 0.7, 0.62, 0.36, -0.3, 0.3, -0.9), wind = P(6, -9, -14, 0.72, 0.1, -0.66, 0, 0.98, 0),
		hit = P(17.4, -2, -5.4, 0.96, 0.12, 0.2, 0, 0.98, 0), past = P(11.6, 1.4, 3.8, 0.3, 0.14, 0.94, 0.1, 0.96, 0.1),
	},
	-- behind the forearm, the blade across in front of the face
	jabguard = {
		rest = P(10.6, -2.6, -1.4, 0.2, 0.76, 0.62, -0.92, -0.1, 0.3), wind = P(10.6, -2.6, -1.4, 0.2, 0.76, 0.62, -0.92, -0.1, 0.3),
		hit = P(10.6, -2.6, -1.4, 0.2, 0.76, 0.62, -0.92, -0.1, 0.3), past = P(10.6, -2.6, -1.4, 0.2, 0.76, 0.62, -0.92, -0.1, 0.3),
	},
}
-- which one it is: by the way the eyes go (sh_heavy_swing.lua: V.Knife; 1 from the right, 2 from the
-- left, 3 from above, 4 from below), and what the body does behind it (cl_melee_body.lua)
local SLASHES, STABS, POINTS = { "slash", "cross", "chop", "rise" }, { "hook", "back", "stab", "under" }, { "thrustright", "thrustleft", "thrustdown", "thrustup" }
local BODY = { slash = 1, cross = 2, chop = 5, rise = 4, hook = 1, back = 2, stab = 3, under = 7, thrust = 6, thrustright = 6, thrustleft = 10, thrustdown = 5, thrustup = 7,
	jab = 6, jabhook = 1, jabback = 2, jabdown = 5, jabup = 7, rake = 1, rakeback = 2, rakedown = 5, rakeup = 4 }
local JABS, RAKES = { "jabhook", "jabback", "jabdown", "jabup" }, { "rake", "rakeback", "rakedown", "rakeup" }
-- stab mode is a thrust with these, not from above
local THRUSTS = { weapon_buck200knife = true, weapon_pocketknife = true, weapon_hg_swissknife = true, weapon_hg_boxcutter = true, weapon_hg_scissors = true }

local function StyleOf(wep, slash, dir)
	if PUSH[wep:GetClass()] then
		local name = dir and dir > 0 and (slash and RAKES or JABS)[dir] or slash and "rake" or "jab"
		-- straight ahead it is straight out (every second one: from above)
		if name == "jabdown" and wep.hgJabbed then name = "jab" end
		return STYLE[name], name
	end
	local point = THRUSTS[wep:GetClass()]
	local name = dir and dir > 0 and (slash and SLASHES or point and POINTS or STABS)[dir]
	if not name then name = slash and (wep.ChargeCross and "cross" or "slash") or point and "thrust" or "stab" end
	return STYLE[name], name
end
local function DirOf(wep) return wep.GetSwingDir and wep:GetSwingDir() or 0 end

local function Turn(v, or_)
	if v:LengthSqr() < 0.01 then v = Vector(or_) end
	v:Normalize()
	return v
end
local function Mix(k, a, b)
	return {
		at = a.at + (b.at - a.at) * k, slant = a.slant + (b.slant - a.slant) * k,
		to = Turn(a.to + (b.to - a.to) * k, b.to), palm = Turn(a.palm + (b.palm - a.palm) * k, b.palm),
	}
end
-- from a to c through b
local function Arc(k, a, b, c)
	local i = 1 - k
	local wa, wb, wc = i * i - i * k, 4 * i * k, k * k - i * k
	return {
		at = a.at * wa + b.at * wb + c.at * wc, slant = a.slant * wa + b.slant * wb + c.slant * wc,
		to = Turn(a.to * wa + b.to * wb + c.to * wc, b.to), palm = Turn(a.palm * wa + b.palm * wb + c.palm * wc, b.palm),
	}
end
local LEAD, STROKE = 0.07, 0.2 -- the strike starts so long before the blow can land, and takes so long

-- once a frame: where it is in all of that
function MS.Stance(wep, owner)
	if not KNIFE[wep:GetClass()] or wep.ModePoses then return end
	local down = Down(wep)
	if down == nil then return end
	local s = wep.hgStance
	local now = CurTime()
	local slash = Mode(wep) and 1 or 0
	if not s then
		s = { slash = slash, on = 1, held = 1, cw = 0, calm = 1, b = 0, g = 0, at = now, hitAt = wep.GetLastAttack and wep:GetLastAttack() or 0 }
		wep.hgStance = s
	end
	if s.n == FrameNumber() then return s end
	s.n = FrameNumber()
	local dt = math.Clamp(now - s.at, 0, 0.1)
	s.at = now
	local x = MS.Progress(wep)
	if x then s.slash = Lerp(Ease((x - 0.05) / 0.85), 1 - slash, slash) else s.slash = slash end
	s.down = down
	-- the blade is up out of the fist for a slash and a thrust, down for a stab: turned over if the model has it the other way
	local thrust = THRUSTS[wep:GetClass()]
	s.t0, s.t1 = ((not thrust) == not down) and 1 or 0, down and 1 or 0 -- stab mode, slash mode
	if PUSH[wep:GetClass()] then s.t0, s.t1 = 0, 0 end

	s.lean = LEAN[wep:GetClass()]
	s.roll = ROLL[wep:GetClass()]
	if s.roll == nil then s.roll = down end

	local base = Mix(s.slash, StyleOf(wep, false).rest, StyleOf(wep, true).rest)

	if PUSH[wep:GetClass()] then
		s.block = math.Approach(s.block or 0, wep:GetBlocking() and 1 or 0, dt / 0.16)
		if s.block > 0 then base = Mix(Ease(s.block), base, STYLE.jabguard.rest) end
	end

	-- drawn back
	local CH = hg.MeleeCharge
	local kind, start = 0, 0
	if CH and CH.Read then kind, start = CH.Read(wep) end
	local prof = kind ~= 0 and CH.GetProfile(wep)
	if prof then
		s.cs, s.kind = StyleOf(wep, kind == 2 or slash == 1, DirOf(wep))
		local t = math.Clamp((now - start) / prof.wind, 0, 1)
		-- most of it quickly, the last bit slowly
		s.cw, s.cwAt = math.max(s.cw, Ease(math.min(t * 1.25, 1)) * 0.86 + 0.14 * Ease(t)), now
	elseif s.cw > 0 and now - (s.cwAt or 0) > 0.2 then
		s.cw = math.Approach(s.cw, 0, dt * 4)
	end
	if s.cw > 0 and s.cs then
		-- (brought over to another side while it is held back)
		s.wp = s.wp and Mix(1 - math.exp(-dt * 13), s.wp, s.cs.wind) or s.cs.wind
		base = Mix(s.cw * 1.22, base, s.wp)
	else s.wp = nil end

	-- a blow was started
	local hitAt = wep.GetLastAttack and wep:GetLastAttack() or 0
	if s.hitAt ~= hitAt then
		s.hitAt, s.beganAt, s.struckAt = hitAt, now, nil
		s.from, s.wound, s.power = s.cur or base, s.cw > 0.15, s.cw > 0.15 and s.cw or 0
		wep.hgJabbed = not wep.hgJabbed
		s.style, s.kind = StyleOf(wep, wep.GetAttackType and wep:GetAttackType() == 2, DirOf(wep))
		s.run, s.cw = hitAt > now - 0.3, 0
	end
	local p, b, go = base, s.cw * 1.2, 0
	local body, how = s.cw > 0.02 and 0.5 * s.cw or nil, 0.75 + 0.35 * s.cw
	if s.run then
		local st = s.style
		if wep.hgStruck and not s.struckAt then
			s.struckAt = now
			-- (a point goes in and comes out again the way it came; so does all that met something hard)
			s.back = s.kind == "stab" or s.kind == "under" or s.kind == "jab" or string.find(s.kind, "thrust", 1, true) ~= nil or wep.hgStruckHard
			s.stop = math.max(Ease((now - hitAt + LEAD) / STROKE), 0.5)
		end
		local t, hold = now - hitAt, wep.hgStruckHard and 0.1 or 0.065
		if s.struckAt then t = now < s.struckAt + hold and s.struckAt - hitAt or t - hold end
		local wound = s.wound and 1 or Ease((now - s.beganAt) / math.max((hitAt - s.beganAt) * 0.64, 0.05))
		local from = s.wound and s.from or Mix(wound, s.from, st.wind)
		local e = Ease((t + LEAD) / STROKE)
		if s.struckAt then e = s.back and s.stop or math.max(e, s.stop) end
		p = e > 0 and Arc(e, from, st.hit, s.power > 0 and Mix(1 + 0.22 * s.power, st.hit, st.past) or st.past) or from
		local home = s.struckAt and s.back and s.struckAt - hitAt + 0.01 or 0.15
		local h = Ease((t - home) / (s.back and s.struckAt and 0.3 or 0.38))
		b, go = (s.wound and 1.2 or 0.85 * wound) * (1 - e), e * (1 - h) * (0.8 + 0.45 * s.power)
		body, how = (s.wound and 0.5 or 0.5 * wound) + (e < 0.5 and e or 0.5 + (e - 0.5) * 0.6), 0.75 + 0.35 * s.power
		if h > 0 then body = body + (2 - body) * h end
		if h >= 1 then s.run = nil p = base else p = Mix(h, p, base) end
		s.cs = st
	end
	s.cur, s.b, s.g = p, b, go
	hg.MeleeBody.Follow(s, body and BODY[s.kind or "slash"], body or 0, how * s.on, dt)

	local other = Other(wep, owner)
	local busy = s.run or s.cw > 0.05
	s.on = math.Approach(s.on, other and 0 or 1, dt / 0.24)
	s.held = math.Approach(s.held, other and 0 or 1, dt / 0.2)
	s.calm = math.Approach(s.calm, busy and 0 or 1, dt / (busy and 0.08 or 0.3))
	return s
end

-- the weight behind it, for hg.BodyDip (cl_item_hands.lua): lean, twist, knees, roll, step, nod
function MS.Moving(wep)
	local s = wep.hgStance
	return s and s.body and s.bw > 0.01 and s.on > 0
end
-- the model's own clip stands still under it, and the knife hangs on the hand (weapon_melee.lua)
function MS.Still(wep)
	local s = wep.hgStance
	return s and s.on > 0 and (s.run or s.cw > 0.02) and true or false
end
function MS.Body(wep)
	return hg.MeleeBody.Give(wep.hgStance.body, 1)
end

-- the other hand: up in front of them while the knife goes back, torn down to the ribs as it comes
local function Guard(ply, wpn, s)
	local H, MP = hg.FracHands, hg.MacePose and hg.MacePose.Kit
	if not H or not MP or not s.body then return end
	local free = MP.LeftFree(ply) and not ply.fracItem and not ply.hgGesture and not (ply.hgCraft or ply.hgDress or ply.hgGive or ply.hgPull or ply.hgPuke or ply.hgSneeze)
		and not IsValid(ply:GetNetVar("carryent2")) and (ply.ZC_AA_Ease or 0) < 0.01
	s.guard = math.Approach(s.guard or 0, free and 1 or 0, FrameTime() / 0.2)
	local w = Ease(math.min(math.max(s.b + s.g, s.block or 0), 1) * 1.2) * Ease(s.guard) * s.on * 0.92
	if w <= 0.01 then return end
	local fr = H.Frame(ply)
	if not fr then return end
	local k = math.Clamp(s.g * 1.15, 0, 1) -- 0 held out, 1 pulled in
	local palm = fr.mid + fr.fwd * Lerp(k, 15, 7.4) - fr.right * Lerp(k, 5.2, 7) + fr.up * Lerp(k, 2.4, -3.4)
	-- never through the other fist or its arm: it gives way, up to the shoulder and back
	local tr = ply.cachedeyetrace
	if s.cur and tr then
		local e = ply:EyeAngles()
		local fist = tr.StartPos + e:Forward() * s.cur.at.x - e:Right() * s.cur.at.y + e:Up() * s.cur.at.z
		local arm = fr.R - fist
		local len = math.max(arm:LengthSqr(), 1)
		for _ = 1, 2 do
			local near = fist + arm * math.Clamp((palm - fist):Dot(arm) / len, 0, 0.8)
			local gap = palm - near
			local d = gap:Length()
			if d < 9.5 then
				gap = gap + fr.up * 3 - fr.right * 2.5 - fr.fwd * 1.5
				gap:Normalize()
				palm = palm + gap * (9.5 - d)
			end
		end
		s.gaveWay = LerpVector(1 - math.exp(-FrameTime() * 18), s.gaveWay or vector_origin, WorldToLocal(palm, angle_zero, fr.mid, e))
		palm = LocalToWorld(s.gaveWay, angle_zero, fr.mid, e)
	end
	local fingers = fr.up * Lerp(k, 0.9, 0.62) + fr.fwd * Lerp(k, 0.35, 0.72) + fr.right * 0.12
	local ang = H.PalmAngle(fingers, fr.right * Lerp(k, 0.5, 0.95) + fr.fwd * Lerp(k, 0.8, -0.1))
	H.ElbowOut(ply, fr, "L", 8, 13, 1, w)
	ply.lerp_lh = 1
	H.Place(ply, wpn, "L", H.Reach(fr, "L", H.WristFor(palm, ang), 21), ang, w)
	H.Fingers(ply, "L", { Lerp(k, -14, -48), Lerp(k, -20, -60), Lerp(k, -12, -40), w = w, tuck = 0.6 * k })
	wpn.lhandik = true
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

-- the angle that takes a onto wa and, as well as it can, b onto wb
local function Basis(a, b, wa, wb)
	b = b - a * a:Dot(b)
	wb = wb - wa * wa:Dot(wb)
	b:Normalize()
	wb:Normalize()
	local m, w = Matrix(), Matrix()
	m:SetForward(a) m:SetRight(-b) m:SetUp(a:Cross(b))
	w:SetForward(wa) w:SetRight(-wb) w:SetUp(wa:Cross(wb))
	return (w * m:GetInverseTR()):GetAngles()
end

local PALM = Vector(0, -1, 0)
local function Move(wep, pos, ang, eye, w, add, tilt, side)
	local model = wep.worldModel
	local b = IsValid(model) and model:LookupBone("ValveBiped.Bip01_R_Hand")
	local hold = wep.hgHold and wep.hgHoldAt and wep.hgHold[b]
	local mat = b and (hold or model:GetBoneMatrix(b))
	if not mat or w <= 0 then return pos, ang end
	-- (hung on the hand it is somewhere else than it was posed)
	local off, turn = WorldToLocal(mat:GetTranslation(), mat:GetAngles(), hold and wep.hgHoldAt or model:GetPos(), hold and wep.hgHoldTurn or model:GetAngles())
	local tr = wep:GetOwner().cachedeyetrace -- just made by ModelAnim
	if off:LengthSqr() > 70 * 70 or not tr then return pos, ang end
	local from = tr.StartPos
	-- in the eyes' own frame from here
	local lp, la = WorldToLocal(pos, ang, from, eye)
	local hp, ha = LocalToWorld(off, turn, lp, la)
	local s = wep.hgStance
	local cur = s.cur
	-- where the blade points out of the hand, as it is turned in there now
	local blade, over = Vector(wep.hgMeasure.axis), Angle()
	over:RotateAroundAxis(PALM, 180 * Lerp(s.slash, s.t0, s.t1) + Slant(s))
	blade:Rotate(over)
	local h = Basis(blade, PALM, cur.to, cur.palm)
	h:RotateAroundAxis(Vector(0, 1, 0), tilt)
	h:RotateAroundAxis(Vector(1, 0, 0), side)
	h = LerpAngle(w, ha, h)
	-- the hand carries on what it was doing (walking, turning, breathing) about that place
	local rest = s.rest or Vector(hp)
	if s.calm >= 1 then rest = LerpVector(math.min(FrameTime() * 1.6, 1), rest, hp) end
	s.rest = rest
	local p = LerpVector(w, hp, cur.at + (hp - rest) * (s.calm * s.calm) + add)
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
		-- held back: it trembles
		local sh = wep.hgChargeShake or 0
		if sh > 0.01 then
			add = add + Vector(math.sin(now * 34) * 0.05, math.cos(now * 42) * 0.06, math.sin(now * 30) * 0.05) * sh
			tilt, side = tilt + math.sin(now * 38) * 0.6 * sh, side + math.cos(now * 33) * 0.6 * sh
		end
		-- it struck something (SWEP:HitStop)
		local ht = wep.hgStopAt and now - wep.hgStopAt or -1
		if ht >= 0 and ht < 0.45 then
			local k = wep.hgStopPow * math.exp(-ht * 11)
			add = add + Vector(-0.6 * k * math.exp(-ht * 6), 0, math.sin(ht * 95) * 0.16 * k)
			tilt, side = tilt + math.sin(ht * 80) * 2.4 * k, side + math.sin(ht * 62 + 0.6) * 1.6 * k
		end
		-- the change itself
		if x then
			local k = Bell(x, 0, 0.42, 0.9)
			local catch = Bell(x, 0.66, 0.8, 1)
			add = add + Vector(-1.5 * k, 1.8 * k, 2.4 * k - 1.7 * catch)
			tilt, side = tilt - 16 * k + 10 * catch, side - 16 * k
		end
		return Move(wep, pos, ang, eye, w, add, tilt, side)
	end	if not x then return pos, ang end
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
	if s and s.t0 and s.cur then
		local look = wep.hgLook and 1 - Ease(wep.hgLook.w or 0) or 1
		if not x then
			local deg = (180 * Lerp(s.slash, s.t0, s.t1) + Slant(s)) * look * s.held
			if deg == 0 then return end
			return deg, 0
		end
		-- over in the air: once round, and half as far again if it ends the other way; up out of the palm a little
		local k = Ease((x - TURN_FROM) / (TURN_TO - TURN_FROM))
		local was, to = s.t1, s.t0
		if wep.hgSwapMode then was, to = to, was end
		return was * 180 + (was == to and 360 or 540) * k + Slant(s), 2.4 * math.sin(k * math.pi)
	end
	if not x then return end
	local k = Ease((x - TURN_FROM) / (TURN_TO - TURN_FROM))
	if k <= 0 or k >= 1 then return end
	return k * (wep.hgSwapMode and 360 or -360), 0
end
-- how far it is rolled round its own length, and that axis
local function Rolled(wep, hand)
	local s = wep.hgStance
	if wep.ModePoses or not s or not s.roll or not wep.hgMeasure then return end
	local look = wep.hgLook and 1 - Ease(wep.hgLook.w or 0) or 1
	local x, k = MS.Progress(wep), wep.hgSwapMode and 1 or 0
	if x then
		k = Ease((x - TURN_FROM) / (TURN_TO - TURN_FROM))
		if not wep.hgSwapMode then k = 1 - k end
	end
	local deg = 180 * k * look * s.held
	if deg == 0 then return end
	local axis = Vector(wep.hgMeasure.axis)
	axis:Rotate(hand:GetAngles())
	axis:Normalize()
	return deg, axis
end

-- a knife that is its own model: all of it goes round for the drawing (its bones are set up anew as
-- it is drawn, turning them does nothing), and is back where the hand reads it from afterwards
function MS.TurnedDraw(wep, model)
	local b = Turned(wep) and model:LookupBone("ValveBiped.Bip01_R_Hand")
	local hand = b and model:GetBoneMatrix(b)
	if not hand then return end
	hand = Matrix(hand)
	local p0, a0 = model:GetPos(), model:GetAngles()
	local keep = {}
	for i = 0, model:GetBoneCount() - 1 do keep[i] = model:GetBoneMatrix(i) end
	local function Put(p, a)
		model:SetRenderOrigin(p) model:SetRenderAngles(a)
		model:SetPos(p) model:SetAngles(a)
		model:SetupBones()
	end
	Put(p0, a0)
	local raw = model:GetBoneMatrix(b)
	if not raw then return end
	local lp, la = WorldToLocal(p0, a0, raw:GetTranslation(), raw:GetAngles())
	local p, a = LocalToWorld(lp, la, hand:GetTranslation(), hand:GetAngles())
	p, a = MS.TurnModel(wep, model, p, a, hand)
	Put(p, a)
	model:DrawModel()
	if hg.DrawWeaponBlood then hg.DrawWeaponBlood(wep, model) end
	Put(p0, a0)
	for i, m in pairs(keep) do model:SetBoneMatrix(i, m) end
	return true
end
-- a knife drawn as another model in the hand of this one
function MS.TurnModel(wep, model, pos, ang, hand)
	local deg, lift = Turned(wep)
	if not deg then return pos, ang end
	-- (the hand it is really in: turned round the one the bare model has, it lay somewhere far off)
	if not hand then
		local b = model:LookupBone("ValveBiped.Bip01_R_Hand")
		hand = b and model:GetBoneMatrix(b)
	end
	if not hand then return pos, ang end
	local at, axis = Palm(hand)
	local s = wep.hgStance
	-- (up the fist, on the side of the thumb)
	if s and s.lean and not wep.ModePoses then at = at - hand:GetAngles():Up() * (s.lean[2] * (1 - s.slash)) end
	local off, turn = pos - at, Angle()
	local roll, along = Rolled(wep, hand)
	ang = Angle(ang)
	if roll then
		turn:RotateAroundAxis(along, roll)
		ang:RotateAroundAxis(along, roll)
	end
	turn:RotateAroundAxis(axis, deg)
	off:Rotate(turn)
	ang:RotateAroundAxis(axis, deg)
	off.z = off.z + lift
	return at + off, ang
end

-- The hammer: from the one way it lies in the hand (weapon_hammer.lua: ModePoses) round its
-- own handle (its Y) to the other. mat: the bone both are written down for
function MS.HammerPose(wep, mat)
	if hg.HammerKnife and hg.HammerKnife.Posing(wep:GetOwner()) then
		local pose = wep.ModePoses[1]
		return LocalToWorld(pose[1], pose[2], mat:GetTranslation(), mat:GetAngles())
	end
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
	local s = wpn.hgStance
	if s and not (hg.Dual and hg.Dual.Left(ply)) then Guard(ply, wpn, s) end
	-- a fist, always: the handle is inside of it
	if H and s and PUSH[wpn:GetClass()] and hg.CanUseRightHand(ply) then
		H.Fingers(ply, "R", { -74, -88, -60, w = s.on * s.held, tuck = 1 })
		return
	end
	-- turned over with the blade down: a fist round it, the thumb over the fingers
	if H and not x and s and s.t0 == 1 and not s.down and s.slash < 1 and hg.CanUseRightHand(ply) then
		local w = (1 - s.slash) * s.on * s.held
		if w > 0.01 then H.Fingers(ply, "R", { -56, -66, -44, w = w, tuck = 0.95 }) end
		return
	end
	if not x or not H or not hg.CanUseRightHand(ply) then return end
	local w = Ease(x / 0.16) * (1 - Ease((x - 0.7) / 0.2))
	if w <= 0 then return end
	H.Fingers(ply, "R", { -14, -24, -14, w = w * 0.85, thumb = Angle(0, 8, 0) })
end
