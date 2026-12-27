-- Something is being pulled out of somebody (sh_pullout.lua): how it looks.
-- The victim's hands: the server's forces bring them there, here they close round the thing.
-- The one pulling: in to it, then the weight thrown back until the arms are straight, one foot
-- against the body. Both faces, both views.

if not CLIENT then return end
hg = hg or {}
hg.Pullout = hg.Pullout or {}
local PO = hg.Pullout
local clamp, exp, sin, min, max = math.Clamp, math.exp, math.sin, math.min, math.max
local UP = Vector(0, 0, 1)
local B = "ValveBiped.Bip01_"
local H

-- how much of the last pull is still in the body: 0..1
-- (slow: how fast it goes, the face takes longer than the body)
local function Jerk(body, slow)
	local t = CurTime() - body:GetNWFloat("hg_pull_jerk", 0)
	if t < 0 or t > 3 then return 0 end
	return body:GetNWFloat("hg_pull_hard", 1) * (t < 0.1 and t / 0.1 or exp(-(t - 0.1) * (slow or 2.6)))
end

---------------------------------------------------------------------------
-- the one pulling: the parts of one heave
---------------------------------------------------------------------------
-- wind: in to it, back: thrown back, strain: held, free: it came out
local function Heave(ply, st)
	local now = CurTime()
	if st.hn == FrameNumber() then return st.wind, st.back, st.strain, st.free end
	st.hn = FrameNumber()
	local dt = clamp(now - (st.hat or now), 0, 0.1)
	st.hat = now
	local h = now - ply:GetNWFloat("hg_pull_heave", 0)
	local p = 0.45 + 0.55 * ply:GetNWFloat("hg_pull_power", 1)
	st.wind = h < 0 and 0 or h < 0.17 and H.Ease(h / 0.17) or 1 - H.Ease((h - 0.17) / 0.11)
	st.back = (h < 0.17 and 0 or h < 0.31 and H.Ease((h - 0.17) / 0.14) or exp(-(h - 0.31) * 2.3)) * p
	st.strain = math.Approach(st.strain or 0, ply:GetNWFloat("hg_pull_strain", 0), dt * 3)
	local f = ply:GetNWFloat("hg_pull_free", 0)
	st.free = f > 0 and max(now - f, 0) or nil
	return st.wind, st.back, st.strain, st.free
end

-- for hg.BodyDip (cl_item_hands.lua): lean, drop, twist, roll, across, nod, look, stepF, stepU
function PO.Body(ply)
	H = H or hg.FracHands
	local st = ply.hgPull
	if not st or not H then
		if ply:GetNWInt("hg_pull_id", 0) ~= 0 and ply:GetNWBool("hg_pull_awake", false) then return PO.VictimBody(ply) end
		return
	end
	local w = H.Ease(st.w or 0)
	local wind, back, strain, free = Heave(ply, st)
	local now = CurTime()
	local two = ply:GetNWBool("hg_pull_two", false)
	-- no further back than the arms are long
	local most = free and 34 or clamp(6 + (st.slack or 4) * 4.2, 6, 34)
	local lean = 13 + 12 * wind - min(36 * back + 16 * strain, most + 12)
	local drop = 3 + 2.5 * wind + 3.5 * back + 3 * strain
	local shake = strain * sin(now * 36) + 0.7 * back * sin(now * 29)
	-- one shoulder goes back with the hand that pulls; with both hands they take turns
	local turn = two and (ply:GetNWInt("hg_pull_count", 0) % 2 == 0 and 1 or -1) or -1
	local twist = turn * (13 * back + 6 * strain - 7 * wind) + shake * 1.1
	local roll = turn * (4 * back + 3 * strain) + 2.5 * sin(now * 1.7) * strain
	local nod = 9 + 5 * wind - 24 * back - 9 * strain + shake
	local look = -turn * 5 * strain
	local stepF, stepU = 0, 0
	if free then
		-- it lets go all at once: back they go with it, and catch themselves
		local k = free < 0.14 and H.Ease(free / 0.14) or 1 - H.Ease((free - 0.14) / 0.5)
		lean, drop, twist, nod = lean - 20 * k, drop + 5 * k, twist + turn * 14 * k, nod - 8 * k
		stepF = -9 * k
	elseif st.foot then
		-- a foot on them, to pull against
		local f = H.Ease(((st.w or 0) - 0.4) / 0.6)
		stepF, stepU = st.foot.x * f, st.foot.y * f
	else
		stepF = 6
	end
	return lean * w, drop * w, twist * w, roll * w, 0, nod * w, look * w, stepF * w, stepU * w, (3 * wind - 5 * back * clamp((st.slack or 0) / 6, 0, 1) - 2.5 * strain) * w
end

-- after the hands are placed: how much arm is left, and where the foot goes
function PO.Brace(ply, body, fr, st, entry, axisAt)
	local slack = 9
	for _, side in ipairs({ "R", "L" }) do
		local h = st[side]
		if h and (side == "R" or entry.Two) then slack = min(slack, 23.5 - fr[side]:Distance(H.WristFor(h[1], h[2]))) end
	end
	local dt = FrameTime()
	st.slack = Lerp(1 - exp(-dt * 14), st.slack or 4, slack)
	if not entry.Two or body:IsPlayer() or ply:GetNWBool("hg_pull_low", false) then st.foot = nil return end
	if CurTime() < (st.footAt or 0) then return end
	st.footAt = CurTime() + 0.25
	-- the nearest place on their trunk that a foot gets to
	local pos, to, near = ply:GetPos(), nil, 10
	local last
	for _, name in ipairs({ "Pelvis", "Spine1", "Spine2", "Neck1" }) do
		local id = body:LookupBone(B .. name)
		local p = id and body:GetBonePosition(id)
		if p and last then
			for i = 0, 2 do
				local at = LerpVector(i / 2, last, p) - pos
				local d, side, z = at:Dot(fr.fwd), math.abs(at:Dot(fr.right) + 4), at.z
				if d > 9 and d < 26 and side < near and z < 14 then to, near = Vector(d - 3, max(z, 4) + 4.5, 0), side end
			end
		end
		last = p
	end
	if to and st.foot then st.foot = LerpVector(0.4, st.foot, to) else st.foot = to end
end

---------------------------------------------------------------------------
-- the victim
---------------------------------------------------------------------------
-- on their feet with it: doubled over it, pulled about
function PO.VictimBody(ply)
	local now, j = CurTime(), Jerk(ply)
	local s = ply:EntIndex()
	ply.hgVicW = math.Approach(ply.hgVicW or 0, 1, FrameTime() * 3)
	local w = H.Ease(ply.hgVicW)
	return (24 - 34 * j + 3 * sin(now * 2.3 + s)) * w, (6 + 3 * j + 1.5 * sin(now * 1.7 + s)) * w, (12 * sin(now * 1.9 + s) + 16 * j * sin(now * 9)) * w,
		(7 * sin(now * 1.3 + s)) * w, 2.5 * sin(now * 1.5 + s) * w, (12 - 40 * j) * w, (15 * sin(now * 2.7 + s) + 9 * j * sin(now * 12)) * w, 0, 0
end

local function BodyFrame(ent)
	local l, r = ent:LookupBone(B .. "L_UpperArm"), ent:LookupBone(B .. "R_UpperArm")
	local sp = ent:LookupBone(B .. "Spine2")
	local ml, mr, ms = l and ent:GetBoneMatrix(l), r and ent:GetBoneMatrix(r), sp and ent:GetBoneMatrix(sp)
	if not (ml and mr and ms) then return end
	local fr = { L = ml:GetTranslation(), R = mr:GetTranslation() }
	fr.right = (fr.R - fr.L):GetNormalized()
	fr.up = ms:GetForward()
	fr.fwd = fr.up:Cross(fr.right)
	fr.mid = (fr.L + fr.R) * 0.5
	return fr
end

local GRIP = { -50, -62, -40, tuck = 0.5 }
local OVER = { -34, -46, -30 }
local PRESS = { -14, -18, -12 }
-- (sh_render.lua, after everything else has posed this body)
function PO.VictimHands(ent, ply)
	local v = ent.hgVic
	local id = ent:GetNWInt("hg_pull_id", 0)
	local on = id ~= 0 and ent:GetNWBool("hg_pull_awake", false) and ply:Alive()
	if not on and not v then return end
	H = H or hg.FracHands
	if not H or not hg.ReachLimb or not PO.FindEntry then return end
	local now = CurTime()
	if not v then v = { w = 0, at = now } ent.hgVic = v end
	local dt = clamp(now - v.at, 0, 0.1)
	v.at = now
	v.w = math.Approach(v.w, on and 1 or 0, dt / (on and 0.45 or 0.6))
	if v.w <= 0 and not on then ent.hgVic = nil return end
	local fr = BodyFrame(ent)
	if not fr then return end
	local entry = on and PO.FindEntry(ent)
	if entry then
		local b = PO.BoneOf(ent, entry)
		local m = b and ent:GetBoneMatrix(b)
		if not m then return end
		local pos, ang = LocalToWorld(entry.OffsetPos, entry.OffsetAng, m:GetTranslation(), m:GetAngles())
		if ent == ply then ent.hgVicS = { fr.L, fr.R } end
		if ent == ply then ent.hgVicM, ent.hgVicB, ent.hgVicAt = Matrix(m), b, FrameNumber() end
		local s = PO.Seat(ent, entry, pos, ang)
		if not s then return end
		local name = string.gsub(ent:GetBoneName(b) or "", B, "")
		local side, part = string.match(name, "^([LR])_(%a+)")
		v.not_ = (part == "UpperArm" or part == "Forearm" or part == "Hand") and side or nil
		-- from behind they only get to it with luck: the arms stay with the floor
		v.behind = not side and s.out:Dot(fr.fwd) < -0.3
		local along = max((s.butt - s.wound):Dot(s.axis), 4)
		local at = {}
		if entry.Two then at[1], at[2] = min(4, along * 0.3), min(12, along * 0.6)
		else at[1], at[2] = clamp((s.neck - s.wound):Dot(s.axis) * 0.8 + 0.6, 1.4, 5), along - 2.4 end
		-- the hand that is nearer to the hole has the lower place
		if v.low == nil then v.low = fr.R:Distance(s.wound) < fr.L:Distance(s.wound) and "R" or "L" end
		for _, sd in ipairs({ "R", "L" }) do
			local low = sd == v.low
			local a, p = PO.Fist(fr, sd, s.wound + s.axis * at[low and 1 or 2], s.axis, v, (low or entry.Two) and 1.15 or 2.7)
			v[sd] = { p, a, low or entry.Two }
			-- as it was seen from the hole: when it is out the hands stay there
			local lp, la = WorldToLocal(p, a, m:GetTranslation(), m:GetAngles())
			v[sd].lp, v[sd].la, v[sd].b = lp, la, b
		end
	elseif v.R then
		for _, sd in ipairs({ "R", "L" }) do
			local m = ent:GetBoneMatrix(v[sd].b)
			if m then v[sd][1], v[sd][2] = LocalToWorld(v[sd].lp, v[sd].la, m:GetTranslation(), m:GetAngles()) end
		end
	else return end
	if v.behind then return end

	local w = H.Ease(v.w)
	local tense = 0.6 * Jerk(ent)
	for _, sd in ipairs({ "R", "L" }) do
		if v.not_ ~= sd and not (hg.IsLimbGone and hg.IsLimbGone(ent, ply, sd)) then
			local g, s = v[sd], sd == "R" and 1 or -1
			local hb = ent:LookupBone(B .. sd .. "_Hand")
			local hm = hb and ent:GetBoneMatrix(hb)
			if hm then
				local wrist = H.WristFor(g[1], g[2])
				-- too far for this arm: it reaches for it and does not get there
				local far = fr[sd]:Distance(wrist)
				local k = w * clamp((34 - far) / 8, 0, 1)
				if k > 0.01 then
					local to = LerpVector(k, hm:GetTranslation(), wrist)
					hg.ReachLimb(ent, B .. sd .. "_UpperArm", B .. sd .. "_Forearm", B .. sd .. "_Hand", to, fr.right * (s * 0.9) - fr.up * 0.7 - fr.fwd * 0.15, 0.985)
					local m = ent:GetBoneMatrix(hb)
					if m then
						local scale = m:GetScale()
						m:SetAngles(LerpAngle(k, m:GetAngles(), g[2]))
						m:SetScale(scale)
						hg.bone_apply_matrix(ent, hb, m)
						local f = entry and (g[3] and GRIP or OVER) or PRESS
						H.Curl(ent, sd, { f[1] - 6 * tense, f[2] - 6 * tense, f[3], w = k, tuck = f.tuck })
					end
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- the faces (autorun/client/hg_pain_face_cl.lua): list, jaw, eyes shut
---------------------------------------------------------------------------
function PO.Face(ply)
	local st = ply.hgPull
	if st and H then
		local wind, back, strain = Heave(ply, st)
		local k = max(back, strain, wind * 0.5) * H.Ease(st.w or 0)
		if k < 0.03 then return end
		return { grimace = 0.75 * k, holdbreath = 0.5 * strain, squint = 0.6 * k }, 0.1 * back, 0.35 * back
	end
	local body = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
	if body:GetNWInt("hg_pull_id", 0) == 0 or not body:GetNWBool("hg_pull_awake", false) then return end
	local j = min(Jerk(body, 1) * 1.35, 1)
	local wave = 0.5 + 0.5 * sin(CurTime() * 2.4 + ply:EntIndex())
	return { agony = 0.55 + 0.45 * j, scream = j, grimace = 0.5 + 0.3 * wave }, 0.12 + 0.16 * wave + 0.75 * j, 0.35 * wave + 0.6 * j
end

---------------------------------------------------------------------------
-- your own view: with the weight, and what it does to the one it sticks in
---------------------------------------------------------------------------
local at, turn = Vector(), Angle()
local function View(ply, view)
	local st = ply.hgPull
	local want, a = Vector(), Angle()
	if st and H and (st.w or 0) > 0 then
		local w = H.Ease(st.w)
		local wind, back, strain, free = Heave(ply, st)
		local yaw = Angle(0, view.angles.y, 0)
		local k = free and max(0, 1 - free / 0.6) or 0
		local now = CurTime()
		want = yaw:Forward() * ((3 * wind - 0.8 * back) * w) - UP * ((1.2 * wind + 1.4 * back + strain) * w)
		a = Angle((3 * wind - 8 * back - 2 * strain - 6 * k + 0.35 * strain * sin(now * 31)) * w, 0.3 * strain * sin(now * 27) * w, (2.6 * back + 0.5 * strain * sin(now * 24)) * w)
	end
	local e = 1 - exp(-RealFrameTime() * 26)
	at, turn = LerpVector(e, at, want), LerpAngle(e, turn, a)
	if at:LengthSqr() < 0.0004 and math.abs(turn.p) < 0.01 then return end
	local tr = util.TraceHull({ start = view.origin, endpos = view.origin + at, mins = Vector(-3, -3, -3), maxs = Vector(3, 3, 3), filter = ply, mask = MASK_SOLID_BRUSHONLY })
	view.origin = tr.HitPos
	view.angles = view.angles + turn
end
hook.Add("PostHGCalcView", "hg_pullout_view", View)
hook.Add("PostPostHGCalcView", "hg_pullout_view", View)

local felt = 0
hook.Add("Think", "hg_pullout_feel", function()
	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() then return end
	local body = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
	if body:GetNWInt("hg_pull_id", 0) == 0 or not body:GetNWBool("hg_pull_awake", false) then return end
	local t = body:GetNWFloat("hg_pull_jerk", 0)
	local p = body:GetNWFloat("hg_pull_hard", 1)
	if t > felt and CurTime() - t < 0.4 then
		felt = t
		if ViewPunch then ViewPunch(Angle(-7 * p, math.Rand(-4, 4) * p, math.Rand(-6, 6) * p)) end
	end
	local j = Jerk(body)
	if j > 0.02 and hg.PainVignette then hg.PainVignette(150 * j, 90, 0, 0, 0.9) end
end)