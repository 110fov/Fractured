-- Pulling somebody up with both hands (the way it is nearly always done, sh_help_up.lua): the one
-- above goes down at the edge and takes them by the shoulders. Two heaves, a step backwards, and
-- their belly lies on the edge. Then one hand after the other goes down to their hips, and with
-- the legs under it they are lifted and walked backwards: one knee over the edge, the other, one
-- foot, the other, and they stand.
--
-- The one below is a ragdoll that is steered (fake/sv_body_drive.lua), so whatever is in the way
-- counts. Here: how the body goes, and the one above: feet, back, hands.

hg = hg or {}
hg.HelpUp = hg.HelpUp or {}
local HU = hg.HelpUp
local IsValid, CurTime = IsValid, CurTime
local clamp, max, min, abs, sin, pi = math.Clamp, math.max, math.min, math.abs, math.sin, math.pi
local WUP = Vector(0, 0, 1)

local REACH, PULL, BACK, LAID, GRIP = 1, 2, 3, 4, 5
HU.GRIP = GRIP
local NEAR, BELLY = 11, 20            -- how far from the edge the one above stands: at first, and with them on it
local HEAVE, CHANGE, LIFT = 1.55, 0.8, 1.85 -- seconds: the pull, the hands going down, the way back
HU.LiftLen = HEAVE

local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

-- how far up they are, 0..1: a heave, a breath in which they sink a little, the second heave
function HU.LiftHaul(t)
	return 0.5 * Smooth(t / 0.6) - 0.06 * Smooth((t - 0.58) / 0.24) + 0.56 * Smooth((t - 0.8) / (HEAVE - 0.8))
end
-- where the walk backwards ends
function HU.LiftEnd(o) return 14 + clamp(o.back - 12, 14, 34) end

-- the feet of the one above: how far from the edge, how fast, crouched or not
function HU.LiftFeet(o, t)
	if o.stage == REACH then return NEAR, 120, true end
	if o.stage == PULL then
		-- a step back with every heave
		return NEAR + 3 * Smooth((t - 0.2) / 0.35) + (BELLY - NEAR - 3) * Smooth((t - 0.95) / 0.4), 40, true
	elseif o.stage == GRIP then return BELLY, 30, true
	elseif o.stage == BACK then
		if t < 0.3 then return BELLY, 20, true end
		return HU.LiftEnd(o), 25 + 13 * sin((t - 0.3) * 8.5), t < 0.42
	end
	return HU.LiftEnd(o) + 16, 66, false
end

if SERVER then
	local random = math.random
	local STEER = { gain = 12, top = 300, spin = 720, push = 9500 }
	local function Foley(ent, level) ent:EmitSound("player/clothes_generic_foley_0" .. random(1, 5) .. ".wav", level or 62, random(92, 106)) end
	local function Thud(ent, level, vol) ent:EmitSound("physics/body/body_medium_impact_soft" .. random(1, 7) .. ".wav", level or 60, random(100, 116), vol or 0.6) end
	-- once for every pull
	local function Once(o, key) if o[key] then return false end o[key] = true return true end

	-- returns why it is over, or nothing
	function HU.LiftStep(o, now, dt, Go)
		local BD, h, rag = hg.BodyDrive, o.helper, o.rag
		o.body = o.body or BD.Build(rag)
		local body = o.body
		if not body or not BD.Alive(body) then return "gone" end
		BD.Limp(body, now)

		local P, t, lip, n = body.parts, now - o.at, o.lip, o.n
		local inn = -n
		local left = WUP:Cross(inn)
		local right = -left
		local fd = (h:GetPos() - lip):Dot(inn)
		local stage = o.stage
		local u = stage == REACH and 0 or stage == PULL and HU.LiftHaul(t) or 1
		local g = stage == GRIP and clamp(t / CHANGE, 0, 1) or (stage == BACK or stage == LAID) and 1 or 0
		local b = stage == LAID and 1 or 0
		if stage == BACK then
			local way = clamp((fd - BELLY) / max(HU.LiftEnd(o) - BELLY, 1), 0, 1)
			-- (somebody or something behind them: slower, and it ends nearer to the edge)
			o.b = max(o.b or 0, min(t / LIFT, way + 0.28 + max(t - 1.1, 0) * 0.45))
			b = min(o.b, 1)
		end

		-- the trunk: up the wall, bent over the edge, and upright again on its own legs
		local lean = Lerp(Smooth(u), 5, 22) + 9 * Smooth(g) - 20 * Smooth((b - 0.12) / 0.6)
		local hang = Lerp(Smooth(u), 2, 12) + 14 * Smooth(g) - 20 * Smooth((b - 0.1) / 0.5)
		local up = BD.Turn(WUP, left, lean)
		local pup = BD.Turn(WUP, left, hang)
		-- (it swings a little from side to side with every step)
		local rock = stage == PULL and 3.5 * sin(t * 7) * (1 - u) or stage == BACK and 3 * sin(t * 8.5 * 0.5) * (1 - b) or 0
		up = BD.Turn(up, left:Cross(up), rock)
		local ang, k = {}, {}
		ang.spine, ang.pelvis = BD.SpineAng(up, left:Cross(up)), BD.PelvisAng(pup, left:Cross(pup))
		BD.Place(body, vector_origin, ang)
		local pos = body.pos
		if not (pos.upR and pos.upL) then return "gone" end
		local shoulder = (pos.upR + pos.upL) / 2

		-- up to the belly it is the shoulders that are pulled, after that the hips
		local out = Lerp(Smooth((u - 0.25) / 0.75), 8, -3) - 2 * Smooth(g)
		local high = Lerp(u, 4, 21) - 1.6 * (sin(clamp((t - 0.08) / 0.3, 0, 1) * pi) + sin(clamp((t - 0.42) / 0.3, 0, 1) * pi)) * (stage == GRIP and 1 or 0)
		local want = lip + n * out + WUP * high
		local root = want - shoulder
		if b > 0 or stage == BACK then
			local hips = lip + inn * Lerp(Smooth(b / 0.35), 0.5, max(fd - 19, 0.5))
			hips.z = lip.z + 2.5 + 18.5 * Smooth((b - 0.02) / 0.42) + 13 * Smooth((b - 0.5) / 0.45)
			if stage == LAID then hips = LerpVector(1, hips, lip + inn * max(min(HU.LiftEnd(o), fd + 1) - 18, 8)) hips.z = lip.z + 36 end
			root = LerpVector(Smooth(b / 0.12), root, hips)
		end
		root = root + right * 3.4 -- (the heads go past each other)
		if stage == REACH then
			o.from = o.from or P.pelvis.phys:GetPos()
			root = LerpVector(Smooth(t / 0.55), o.from, root)
		end
		o.root = o.root and stage ~= REACH and LerpVector(1 - math.exp(-dt * 16), o.root, root) or root
		root = Vector(o.root)
		-- the weight drags it down and the wall holds it back: as much more as it takes
		if o.fix then root = root + o.fix * (1 - Smooth((b - 0.4) / 0.4)) end
		local clear = Lerp(Smooth((root.z - lip.z + 5) / 8), 9, -60)
		local away = (root - lip):Dot(n)
		if away < clear then root = root + n * (clear - away) end
		BD.Place(body, root, ang)

		k.pelvis, k.spine, k.head = 0.65, 0.65, 0.4
		local hup = BD.Turn(up, left, -24 * (1 - u) - 6)
		hup = BD.Turn(hup, left:Cross(hup), 7 * u * (1 - Smooth((b - 0.7) / 0.3)))
		ang.head = BD.HeadAng(hup, left:Cross(hup))

		local is = (P.upR.phys:GetPos() + P.upL.phys:GetPos()) / 2
		local err = (pos.upR + pos.upL) / 2 - is
		if stage ~= LAID and (stage ~= REACH or t > 0.45) then
			o.fix = (o.fix or Vector()) + err * (dt * 3)
			local l = o.fix:Length()
			if l > 18 then o.fix = o.fix * (18 / l) end
		end

		-- their hands: on the edge and pushing, then round the shoulders of the one above
		for i, side in ipairs({ "R", "L" }) do
			local s = side == "R" and 1 or -1
			local sh = pos["up" .. side]
			local hold = Smooth((u - (i == 1 and 0.46 or 0.62)) / 0.3)
			local edge = lip + right * (9.5 * s) + inn * (3 + 3 * u) + WUP * 1.6
			local hug = sh + left:Cross(up) * 13 + up * (5 - 5 * Smooth(b / 0.12) * (1 - Smooth((b - 0.25) / 0.2)) + 6 * Smooth((b - 0.4) / 0.3)) - right * (1.5 * s)
			local at = LerpVector(hold, edge, hug) + WUP * (4 * sin(hold * pi))
			if stage == REACH and o.hands then at = LerpVector(Smooth((t - 0.06 * i) / 0.35), o.hands[side], at) end
			local elbow = LerpVector(hold, right * s - WUP * 0.35 + WUP * (0.9 * u), right * (s * 0.3) - WUP)
			BD.Arm(body, ang, side, sh, at, elbow, LerpVector(hold, -WUP, -WUP * 0.7 - inn * 0.5), LerpVector(hold, inn - WUP * 0.15, inn - WUP * 0.45):GetNormalized())
			local firm = stage == LAID and 0.35 or 0.6
			k["up" .. side], k["fo" .. side], k["ha" .. side] = firm, firm, firm
		end

		-- the legs: up the wall, then one knee, the other, one foot, the other
		local stop = lip + inn * max(min(HU.LiftEnd(o), fd + (1 - b) * 26) - 19, 7)
		for i, side in ipairs({ "R", "L" }) do
			local m = i == 1 and 1 or -1
			local hip = pos["th" .. side]
			if hip then
				local a = (stage == PULL and t * 7.5 or o.seed) + i * pi
				local step = 0.5 + 0.5 * sin(a)
				local ankle = hip - pup * (body.leg * (0.94 - 0.27 * step * (1 - g * 0.6))) + left:Cross(pup) * (body.leg * (0.08 + 0.2 * step)) + right * (m * 2)
				if ankle.z < lip.z + 2 then
					local d = (ankle - lip):Dot(n)
					if d < 3.4 then ankle = ankle + n * (3.4 - d) end
				end
				local front = left:Cross(pup)
				local knee = Smooth((b - (i == 1 and 0.03 or 0.2)) / 0.28)
				local foot = Smooth((b - (i == 1 and 0.46 or 0.7)) / 0.26)
				if knee > 0 then
					local kp = Vector(hip.x, hip.y, lip.z + 3) + right * (m * 1.5) + inn * 3
					local kneel = kp - inn * 15 + WUP * 1.6
					-- (up and over the edge, not through it)
					ankle = LerpVector(knee, ankle, kneel) + (WUP * 9 + n * 4) * sin(knee * pi)
					front = (inn - WUP * (0.8 * knee) + right * (m * 0.25)):GetNormalized()
				end
				local toe
				if foot > 0 then
					local stand = stop + inn * (i == 1 and 5 or -4) + right * (m * 5) + WUP * (body.ankle + 0.4)
					ankle = LerpVector(foot, ankle, stand) + WUP * (8 * sin(foot * pi))
					front = (inn + right * (m * 0.2)):GetNormalized()
					if foot > 0.5 then toe = (inn + right * (m * 0.25) - WUP * 0.35):GetNormalized() end
				end
				BD.Leg(body, ang, side, hip, ankle, front, left, toe)
				local firm = b > 0 and 0.65 or 0.42
				k["th" .. side], k["ca" .. side], k["ft" .. side] = firm, firm, 0.35
			end
		end
		BD.Follow(body, root, ang, k, dt, STEER)

		-- what is heard of it, and what comes next
		if stage == REACH then
			if not o.hands then
				o.hands = { R = P.haR and P.haR.phys:GetPos() or lip, L = P.haL and P.haL.phys:GetPos() or lip }
			end
			local far, off = abs(fd - NEAR), err:Length()
			if t > 0.62 and far < 6 and off < 9 or t > 1.1 and far < 11 and off < 16 then
				Foley(h) Thud(h, 58, 0.5)
				Go(o, PULL)
			elseif t > 2.2 then return "missed" end
			return
		end
		if stage ~= LAID then
			o.over = err:Length() > 24 and o.over + dt or 0
			if o.over > 0.35 then return "slipped" end
		end
		if stage == PULL then
			if t > 0.8 and Once(o, "s2") then Foley(h, 64) end
			if u > 0.5 and Once(o, "s3") then Thud(rag, 62) rag:EmitSound("physics/body/body_medium_scrape_smooth_loop1.wav", 58, 100, 0.4) o.scrape = true end
			if t >= HEAVE then Go(o, GRIP) end
		elseif stage == GRIP then
			if o.scrape and t > 0.1 then o.scrape = nil rag:StopSound("physics/body/body_medium_scrape_smooth_loop1.wav") end
			if t > 0.22 and Once(o, "g1") then Foley(h, 60) end
			if t > 0.56 and Once(o, "g2") then Foley(h, 62) end
			if t >= CHANGE then Go(o, BACK) end
		elseif stage == BACK then
			if b > 0.28 and Once(o, "k1") then Thud(rag, 62) end
			if b > 0.45 and Once(o, "k2") then Thud(rag, 60, 0.5) Foley(rag, 58) end
			if b > 0.7 and Once(o, "f1") then rag:EmitSound("physics/body/body_medium_impact_soft" .. random(1, 7) .. ".wav", 58, 130, 0.4) end
			if b >= 1 or t > 3.4 then Go(o, LAID) end
		elseif stage == LAID and t > 0.42 then return "up" end
	end

	-- On their feet inside of each other the game makes one of them crouch and holds them there: a
	-- little further apart then, where there is room and floor
	function HU.LiftApart(h, v, n)
		local hp, at = h:GetPos(), v:GetPos()
		local mins, maxs = Vector(-10, -10, 4), Vector(10, 10, 60)
		for d = 0, 22, 2 do
			local p = at + n * d
			if abs(p.x - hp.x) > 22 or abs(p.y - hp.y) > 22 then
				if d == 0 then return end
				local free = util.TraceHull({ start = p, endpos = p, mins = mins, maxs = maxs, mask = MASK_PLAYERSOLID, filter = { v, h } })
				local floor = util.TraceLine({ start = p + WUP * 10, endpos = p - WUP * 10, mask = MASK_PLAYERSOLID, filter = { v, h } })
				if not free.Hit and floor.Hit then v:SetPos(p) end
				return
			end
		end
	end
	return
end

---------------------------------------------------------------------------
-- client: the one above
---------------------------------------------------------------------------
local H
local B = "ValveBiped.Bip01_"

-- lean, drop, twist, roll, across, nod, and how far the left foot is set back (its knee goes down to
-- the floor), for hg.BodyDip (cl_item_hands.lua)
function HU.LiftBody(o)
	local t = CurTime() - o.at
	local lean, drop, twist, roll, across, nod, foot = 0, 0, 0, 0, 0, 0, 0
	if o.stage == REACH then
		local k = Smooth(t / 0.5)
		lean, drop, nod, across, foot = 44 * k, 8 * k, -14 * k, 1.5 * k, -10 * k
	elseif o.stage == PULL then
		local u = HU.LiftHaul(t)
		-- the back straightens with every heave, and goes past it
		local one, two = sin(clamp(t / 0.6, 0, 1) * pi), sin(clamp((t - 0.8) / 0.75, 0, 1) * pi)
		lean, drop, foot = Lerp(u, 44, 14) - 7 * one - 12 * two, Lerp(Smooth(u * 1.4), 8, 3), -10 * (1 - Smooth((t - 0.75) / 0.3))
		roll, across, nod = 4 * one - 4 * two, 1.5 + 3 * u, -14 * (1 - u) - 8 * (one + two)
	elseif o.stage == GRIP then
		-- down one side, then the other
		local r, l = Smooth(t / 0.34), Smooth((t - 0.32) / 0.34)
		lean, drop = Lerp((r + l) / 2, 14, 40), Lerp((r + l) / 2, 3, 8)
		twist, roll, across, nod = -16 * r + 16 * l, 9 * r - 5 * l, 4.5 + 0.5 * r, 10 * r
	elseif o.stage == BACK then
		-- the legs lift, then it goes in steps, the weight on one leg and then on the other
		local up = Smooth((t - 0.08) / 0.75)
		local s = sin((t - 0.3) * 4.25) * up * (1 - Smooth((t - LIFT + 0.2) / 0.3))
		lean, drop = Lerp(up, 40, 6) - 6 * sin(clamp(t / 0.7, 0, 1) * pi), Lerp(up, 8, 3)
		twist, roll, across, nod = 6 * s, 4 * (1 - up) + 5 * s, Lerp(up, 4.5, 3) + 1.6 * s, 10 * (1 - up) - 4 * up
	else
		local k = 1 - Smooth(t / 0.45)
		lean, drop, across = 6 * k + 9 * sin(clamp(t / 0.45, 0, 1) * pi), 4 * k, 3 * k
	end
	return lean, drop, twist, roll, across, nod, foot
end

local GRAB = { -40, -52, -34 }
local function Fingers(ply, side, w, k)
	H.Fingers(ply, side, { Lerp(k, 4, GRAB[1]), Lerp(k, -6, GRAB[2]), Lerp(k, -4, GRAB[3]), w = w, spread = { 5, 1, -2, -5 }, thumb = Angle(0, -10 * (1 - k), 0) })
end

-- the palms: on the shoulders first, then on the hips
function HU.LiftHands(ply, wpn, o, w)
	H = H or hg.FracHands
	local fr = H and H.Frame(ply)
	local v = o.victim
	if not fr or not IsValid(v) then return end
	local body = v:GetNWEntity("FakeRagdoll")
	body = IsValid(body) and body or v
	local t = CurTime() - o.at
	local stage = o.stage
	w = w * (stage == REACH and Smooth(t / 0.4) or stage == LAID and 1 - Smooth((t - 0.12) / 0.4) or stage == HU.BETRAY and 1 - Smooth((t - HU.BetrayLen + 0.06) / 0.2) or 1)
	if w <= 0.01 then return end
	local spine, pelvis = H.BoneMat(body, B .. "Spine2"), H.BoneMat(body, B .. "Pelvis")
	if not spine or not pelvis then return end
	-- up, front and right of their chest; of their hips
	local sa, pa = spine:GetAngles(), pelvis:GetAngles()
	local su, sf = sa:Forward(), -sa:Right()
	local pu, pf = -pa:Right(), pa:Up()
	local worst = 0
	for _, side in ipairs({ "R", "L" }) do
		local s = side == "R" and 1 or -1
		-- (face to face: the right hand is at their left side)
		local vs = side == "R" and "L" or "R"
		local can = side == "R" and hg.CanUseRightHand or hg.CanUseLeftHand
		local sm = H.BoneMat(body, B .. vs .. "_UpperArm")
		if sm and can(ply) then
			local side3 = sm:GetTranslation() - spine:GetTranslation()
			side3 = side3 - su * side3:Dot(su) - sf * side3:Dot(sf)
			side3:Normalize()
			local late = side == "R" and 0 or 0.32
			local go = stage == GRIP and Smooth((t - late) / 0.42) or (stage == BACK or stage == LAID) and 1 or stage == HU.BETRAY and Smooth((t - late * 0.5) / 0.35) or 0
			local open = stage == REACH and 1 - Smooth((t - 0.5) / 0.12) or stage == GRIP and sin(clamp((t - late) / 0.42, 0, 1) * pi) * 0.7 or stage == LAID and Smooth(t / 0.15) or 0
			-- round the shoulder: the fingers behind it, the heel of the hand in the armpit
			local at1 = sm:GetTranslation() + side3 * (2.6 + 2.5 * open) - su * 1.6 - sf * (0.4 - 3 * open)
			local f1, n1 = -sf * 0.9 + su * 0.35 - side3 * 0.1, -side3 + sf * 0.1
			-- round the hip: on the bone, the fingers to the back and down
			-- (and up to the waist when they stand)
			local tall = stage == BACK and Smooth((t / LIFT - 0.42) / 0.4) or stage == LAID and 1 or 0
			local at2 = pelvis:GetTranslation() + side3 * (6.2 - 0.7 * tall + 2.5 * open) + pu * (2.2 + 9 * tall) - pf * 0.6
			local f2, n2 = -pf * 0.85 - pu * 0.45, -side3
			-- (on the way it slides down the ribs)
			local at = LerpVector(go, at1, at2) + side3 * (1.6 * sin(go * pi))
			local fing, norm = LerpVector(go, f1, f2):GetNormalized(), LerpVector(go, n1, n2):GetNormalized()
			local wrist, ang, pole = H.Settle(ply, fr, side, at, H.PalmAngle(fing, norm), 23.2)
			-- too far for the arm: further down to it, or up to it
			local to = H.WristFor(at, ang) - fr[side]
			local far = to:Length() - 21.5
			if far > 0 and to.z > -9 then far = -far end
			if abs(far) > abs(worst) or worst == 0 then worst = far end
			ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
			H.Pole(ply, side, LerpVector(0.5, pole, fr[side] + fr.right * (9 * s) - fr.up * 11), w)
			H.Place(ply, wpn, side, wrist, ang, w)
			Fingers(ply, side, w, 1 - open)
		end
	end
	o.gap = worst
end

-- where the eyes of the one above go: pitch, or nothing for their face
function HU.LiftLook(o)
	local t = CurTime() - o.at
	if o.stage == GRIP then return 52 end
	if o.stage == BACK then return Lerp(Smooth(t / 0.8), 46, 8) end
	if o.stage == LAID then return 4 end
end