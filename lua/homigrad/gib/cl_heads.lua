-- How a head that came off looks and how it is held (gib/sh_heads.lua says what this is).
-- It is the same body model once more with everything but the head folded away into it, so the face,
-- the hair, the eyes and all that was worn are the ones it had. Under it is the cut through the
-- neck, and from some of them a few bones hang down, one below the other, and swing.
-- What is worn, the bones and the cut are left out for somebody far away.

local B = "ValveBiped.Bip01_"
local HEAD = B .. "Head1"
local UP = Vector(0, 0, 1)
local FAR, MID, NEAR = 3500 * 3500, 1400 * 1400, 700 * 700
local STEP = 1.62 -- from one neck bone to the next
local sin, cos, clamp, max, min, exp = math.sin, math.cos, math.Clamp, math.max, math.min, math.exp
-- where the cut is, from the head bone: up, to the face, size
local CUT = { m = { -0.6, 0.35, 0.98 }, f = { -0.7, 0.3, 0.84 } }
hg.HeadCut = CUT

local function Ease(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

---------------------------------------------------------------------------
-- the head
---------------------------------------------------------------------------
local TINY = Vector(0.01, 0.01, 0.01)
local parts = {} -- which bones belong to the head, for each model

local function Parts(mdl, id)
	local name = mdl:GetModel()
	if parts[name] then return parts[name] end
	local on = {}
	for i = 0, mdl:GetBoneCount() - 1 do
		local p, n = i, 0
		while p and p >= 0 and p ~= id and n < 60 do p, n = mdl:GetBoneParent(p), n + 1 end
		on[i] = p == id
	end
	parts[name] = on
	return on
end

local LIDS = { "blink", "right_lid_closer", "left_lid_closer", "half_closed" }
local JAW = { "jaw_drop", "left_part", "right_part", "left_mouth_drop", "right_mouth_drop" }
local function Make(d)
	local mdl = ClientsideModel(d.m, RENDERGROUP_OPAQUE)
	if not IsValid(mdl) then return end
	local id = mdl:LookupBone(HEAD)
	if not id then mdl:Remove() return end
	mdl:SetNoDraw(true)
	mdl:DrawShadow(false)
	mdl:SetSkin(d.s)
	for _, g in ipairs(d.b) do mdl:SetBodygroup(g[1], g[2]) end
	if d.x ~= "" then mdl:SetMaterial(d.x) end
	for _, t in ipairs(d.t) do mdl:SetSubMaterial(t[1], t[2]) end
	local col = d.c or Vector(1, 1, 1)
	mdl.GetPlayerColor = function() return col end
	-- the eyes half shut, or open and staring, the jaw loose
	local shut = util.SharedRandom("hgHead", 0, 1, d.e)
	shut = shut < 0.35 and 0.12 or shut
	for _, n in ipairs(LIDS) do local f = mdl:GetFlexIDByName(n) if f then mdl:SetFlexWeight(f, shut * 0.8) end end
	local jaw = util.SharedRandom("hgHead", 0.15, 0.6, d.e + 1)
	for i, n in ipairs(JAW) do local f = mdl:GetFlexIDByName(n) if f then mdl:SetFlexWeight(f, i == 1 and jaw or jaw * 0.6) end end

	local S = { mdl = mdl, fem = ThatPlyIsFemale and ThatPlyIsFemale(mdl) and true or false, look = util.SharedRandom("hgHead", -1, 1, d.e + 2), worn = {} }
	mdl.hgClothColors = d.k
	for _, key in ipairs(d.a) do if hg.Accessories and hg.Accessories[key] then S.worn[#S.worn + 1] = key end end
	local on = Parts(mdl, id)
	local at, fold, size = Matrix(), Matrix(), Vector(1, 1, 1)
	mdl:AddCallback("BuildBonePositions", function(e, n)
		if not S.pos then return end
		if not S.list then
			-- once: where everything on the head is, seen from the head bone
			local hm = e:GetBoneMatrix(id)
			local inv = hm and hm:GetInverseTR()
			if not inv then return end
			S.list, S.rest = {}, {}
			for i = 0, n - 1 do
				local bm = e:GetBoneMatrix(i)
				if bm then
					if on[i] then S.list[#S.list + 1] = { i, inv * bm, Matrix() } else S.rest[#S.rest + 1] = i end
				end
			end
		end
		size.x, size.y, size.z = S.size, S.size, S.size
		at:Identity()
		at:SetTranslation(S.bone)
		at:SetAngles(S.boneAng)
		at:SetScale(size)
		for _, t in ipairs(S.list) do
			t[3]:Set(at)
			t[3]:Mul(t[2])
			e:SetBoneMatrix(t[1], t[3])
		end
		-- the rest is drawn in, up into the skull, where the cut hides it
		fold:Identity()
		fold:SetTranslation(S.bone + S.boneAng:Forward() * (1.6 * S.size))
		fold:SetAngles(S.boneAng)
		fold:SetScale(TINY)
		for _, i in ipairs(S.rest) do e:SetBoneMatrix(i, fold) end
	end)
	return S
end

function hg.FreeHead(ent)
	local S = ent.hgHeadS
	ent.hgHeadS = nil
	if S and IsValid(S.mdl) then
		for _, m in pairs(S.mdl.modelAccess or {}) do if IsValid(m) then m:Remove() end end
		S.mdl:Remove()
	end
end

-- the cut and the bones: one model of each for all the heads there are
local bits = {}
local function Bit(name, pos, ang, size)
	local m = bits[name]
	if not IsValid(m) then
		m = ClientsideModel("models/fractured/" .. name .. ".mdl", RENDERGROUP_OPAQUE)
		if not IsValid(m) then return end
		m:SetNoDraw(true)
		m:DrawShadow(false)
		bits[name] = m
	end
	if m.hgSize ~= size then m.hgSize = size m:SetModelScale(size) end
	m:SetPos(pos)
	m:SetRenderOrigin(pos)
	m:SetRenderAngles(ang)
	m:SetupBones()
	m:DrawModel()
end

---------------------------------------------------------------------------
-- the bones of the neck: points on a lead. Worked out only while the head moves
---------------------------------------------------------------------------
local tr = { mask = MASK_SOLID_BRUSHONLY }
local function Swing(S, n, top, down, now)
	local P, Q = S.P, S.Q
	local step = STEP * S.size * S.cut[3]
	if not P or P[0]:DistToSqr(top) > 900 then
		P, Q = {}, {}
		for i = 0, n do P[i] = top + down * (step * i) Q[i] = Vector(P[i]) end
		S.P, S.Q, S.still, S.swung = P, Q, 0, now
	end
	-- (more bones than before: they came out while this head was not seen)
	for i = #P + 1, n do P[i] = P[i - 1] + down * step Q[i] = Vector(P[i]) end
	if P[0]:DistToSqr(top) > 0.01 or not S.down or S.down:Dot(down) < 0.9998 then S.still = 0 end
	S.down = down
	local dt = min(now - S.swung, 0.05)
	if dt <= 0 or S.still > 20 then return P end
	S.swung = now
	if (S.floorAt or 0) < now then
		S.floorAt = now + 0.12
		tr.start, tr.endpos = top + UP * 6, top - UP * 26
		local t = util.TraceLine(tr)
		S.floor = t.Hit and not t.StartSolid and t.HitPos.z or nil
	end
	local fast = 0
	P[0] = top
	for i = 1, n do
		local v = (P[i] - Q[i]) * 0.93
		local l = v:LengthSqr()
		if l > 25 then v = v * (5 / math.sqrt(l)) end
		fast = max(fast, l)
		Q[i] = P[i]
		P[i] = P[i] + v - UP * (430 * dt * dt)
	end
	for _ = 1, 4 do
		for i = 1, n do
			-- the first is held by what is left of the muscle, the next ones less and less
			local want = P[i - 1] + (i == 1 and down or (P[i - 1] - P[i - 2]):GetNormalized()) * step
			P[i] = LerpVector(i == 1 and 0.3 or 0.12, P[i], want)
			local d = P[i] - P[i - 1]
			local len = d:Length()
			if len > 0.01 then P[i] = P[i - 1] + d * (step / len) end
			if S.floor and P[i].z < S.floor + 0.9 * S.size then P[i].z = S.floor + 0.9 * S.size Q[i] = LerpVector(0.4, Q[i], P[i]) end
		end
	end
	S.still = fast < 0.002 and S.still + 1 or 0
	return P
end

-- still joined to the body: held at both ends, the middle hangs
local CORD = CreateMaterial("hg_flesh_strand", "UnlitGeneric", { ["$basetexture"] = "models/fractured/torn_strand", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$nocull"] = 1 })
local function Joined(S, n, top, down, rag, now)
	local b = rag:LookupBone(B .. "Neck1")
	local m = b and rag:GetBoneMatrix(b)
	if not m then return end
	local stump, out = m:GetTranslation() + m:GetForward() * 0.6, m:GetForward()
	local step = STEP * S.size * S.cut[3]
	local J = S.J
	if not J or J.P[0]:DistToSqr(top) > 3600 then
		J = { P = {}, Q = {}, n = 0, at = now }
		S.J = J
		J.P[0], J.Q[0] = Vector(top), Vector(top)
	end
	local P, Q = J.P, J.Q
	-- a new one comes out of the neck (never with big gaps between them)
	n = max(n, min(17, math.floor(top:Distance(stump) / (step * 1.4))))
	while J.n < n do
		J.n = J.n + 1
		P[J.n] = J.n == 1 and Vector(stump) or P[J.n - 1] + (stump - P[J.n - 1]) * 0.5
		Q[J.n] = Vector(P[J.n])
	end
	n = J.n
	local dt = min(now - J.at, 0.05)
	if dt <= 0 then return P, n end
	J.at = now
	if (J.floorAt or 0) < now then
		J.floorAt = now + 0.12
		local mid = (top + stump) * 0.5
		tr.start, tr.endpos = mid + UP * 8, mid - UP * 60
		local t = util.TraceLine(tr)
		J.floor = t.Hit and not t.StartSolid and t.HitPos.z or nil
	end
	for i = 1, n - 1 do
		local v = (P[i] - Q[i]) * 0.92
		local l = v:LengthSqr()
		if l > 25 then v = v * (5 / math.sqrt(l)) end
		Q[i] = P[i]
		P[i] = P[i] + v - UP * (430 * dt * dt)
	end
	local len = max(step, top:Distance(stump) / n)
	for _ = 1, 10 do
		P[0], P[n] = top, stump
		P[1] = LerpVector(0.35, P[1], top + down * len)
		if n > 2 then P[n - 1] = LerpVector(0.35, P[n - 1], stump + out * len) end
		for i = 1, n do
			local d = P[i] - P[i - 1]
			local l = d:Length()
			if l > 0.01 then
				d:Mul((l - len) / l * 0.5)
				if i > 1 then P[i - 1] = P[i - 1] + d end
				if i < n then P[i] = P[i] - d end
			end
			-- bones do not fold up
			if i < n then
				local want = (P[i - 1] + P[i + 1]) * 0.5
				P[i] = LerpVector(0.12, P[i], want)
				if J.floor and P[i].z < J.floor + 0.9 then P[i].z = J.floor + 0.9 Q[i] = LerpVector(0.4, Q[i], P[i]) end
			end
		end
	end
	P[0], P[n] = top, stump
	return P, n
end

local function Cord(S, P, n, now)
	if (S.cordAt or 0) < now then
		S.cordAt = now + 0.2
		local l = render.ComputeLighting(P[0], UP) + render.ComputeDynamicLighting(P[0], UP)
		local r = render.ComputeLighting(P[0], UP * -1)
		local k = max((l.x + l.y + l.z + r.x + r.y + r.z) / 5, 0.04)
		S.cord = Color(min(255 * k, 255), min(205 * k, 220), min(195 * k, 215))
	end
	render.SetMaterial(CORD)
	for s = 1, 3 do
		render.StartBeam(n + 1)
		for i = 0, n do
			local a = i * 1.1 + s * 2.1
			render.AddBeam(P[i] + Vector(cos(a), sin(a), sin(a * 0.7)) * (s == 1 and 0 or 0.75), s == 1 and 1 or 0.45, i * 0.3 + s * 0.3, S.cord)
		end
		render.EndBeam()
	end
end

---------------------------------------------------------------------------
-- all of it
---------------------------------------------------------------------------
function hg.DrawHead(ent, pos, ang)
	local d = ent:GetNetVar("Head")
	if not d then return end
	local far = pos:DistToSqr(EyePos())
	if far > FAR then return end
	local S = ent.hgHeadS
	if S == nil or S and not IsValid(S.mdl) then
		S = Make(d) or false
		ent.hgHeadS = S
	end
	if not S then return end
	local size = ent:GetModelScale()
	if size < 0.03 then return end
	local now = CurTime()
	S.pos, S.size = pos, size
	S.bone, S.boneAng = hg.HeadToBone(pos, ang, size)
	local mdl, face, up = S.mdl, ang:Forward(), ang:Up()
	mdl:SetPos(pos)
	mdl:SetEyeTarget(pos + face * 60 + up * 26 + ang:Right() * (S.look * 14))
	mdl:SetupBones()
	local near = far < MID
	if near and #S.worn > 0 and hg.WriteWorn then hg.WriteWorn(mdl) end
	mdl:DrawModel()
	if not near then return end

	-- what is worn on it
	for i = #S.worn, 1, -1 do
		local key = S.worn[i]
		local ok, err = pcall(DrawAccesories, mdl, mdl, key, hg.Accessories[key], false, true)
		if not ok then
			table.remove(S.worn, i)
			render.SetColorModulation(1, 1, 1)
			print("[head] " .. tostring(key) .. " stays off: " .. tostring(err))
		end
	end
	if #S.worn > 0 and hg.WriteWorn then hg.WriteWorn() end

	-- the cut
	S.cut = S.fem and CUT.f or CUT.m
	local cut = S.bone + up * (S.cut[1] * size) + face * (S.cut[2] * size)
	S.cutAt = cut
	local side = up:Cross(face)
	Bit(d.n > 0 and "head_neck_open" or "head_neck", cut, side:AngleEx(up), size * S.cut[3])

	-- and what hangs out of it
	if d.n > 0 and far < NEAR * 2 then
		local top, count, P = cut + up * 0.2 * size - face * (1.05 * size), d.n, nil
		local rag = ent:GetNWEntity("hgStump")
		if IsValid(rag) and not rag:IsDormant() then
			P, count = Joined(S, ent:GetNWInt("hgSpine", 5), top, -up, rag, now)
			if P then Cord(S, P, count, now) end
		elseif S.J then
			-- drawn right out: from now on it only hangs from the head
			S.P, S.Q, S.still, S.swung = S.J.P, S.J.Q, 0, now
			for i = S.J.n + 1, d.n do S.P[i] = S.P[i - 1] - up * STEP S.Q[i] = Vector(S.P[i]) end
			S.J = nil
		end
		if not P then count = d.n P = Swing(S, count, top, -up, now) end
		for i = 1, count do
			local dir = P[i] - P[i - 1]
			dir:Normalize()
			local back = -face
			back = back - dir * back:Dot(dir)
			if back:LengthSqr() < 0.01 then back = side:Cross(dir) end
			back:Normalize()
			-- (z along the neck, y to the back)
			Bit(i == count and "head_vert_end" or "head_vert", P[i - 1], back:Cross(dir):AngleEx(dir), size * S.cut[3])
		end
	end

	-- it drips for a while
	local age = now - (d.at or now)
	if age < 75 and far < NEAR and (S.drip or 0) < now and hg.addBloodPart then
		S.drip = now + math.Rand(0.12, 0.3) + age * 0.02
		local from = d.n > 0 and not S.J and S.P and S.P[d.n] or cut
		hg.addBloodPart(from - up * 0.8 + VectorRand(-1.2, 1.2), VectorRand(-7, 7), nil, 1.3, 1.3, false)
	end
end

---------------------------------------------------------------------------
-- held: called for every body that is drawn (cl_move_pose.lua)
---------------------------------------------------------------------------
local function State(ply)
	local ent = ply:GetNWEntity("hgHead")
	local has = IsValid(ent)
	local st = ply.hgHeadPose
	if not has and not st then return end
	local now, frame = CurTime(), FrameNumber()
	if not st then st = { w = 0, k = 0, at = now, look = 0 } ply.hgHeadPose = st end
	if st.frame == frame then return st.on > 0.01 and st or nil end
	local dt = clamp(now - st.at, 0, 0.1)
	st.frame, st.at = frame, now
	st.ent = has and ent or nil
	st.w = math.Approach(st.w, has and 1 or 0, dt / (has and 0.22 or 0.4))
	st.on = Ease(st.w)
	st.t = has and max(now - ply:GetNWFloat("hgHeadAt", 0), 0) or 9
	-- picked up off the floor: bent down for it first
	st.bend = has and Ease(st.t / 0.12) * (1 - Ease((st.t - 0.16) / 0.42)) or 0
	st.got = Ease((st.t - 0.08) / 0.5)
	st.side = math.Approach(st.side or (ply:GetNWBool("hgHeadSide", false) and 1 or 0), ply:GetNWBool("hgHeadSide", false) and 1 or 0, dt / 0.35)
	local wind, throw = ply:GetNWFloat("hgHeadWind", 0), ply:GetNWFloat("hgHeadThrow", 0)
	local gone = throw > 0 and now - throw or 9
	if gone < 0.6 then
		st.k = st.k * exp(-dt * 26)
		st.go = Ease(gone / 0.14)
		st.after = 1 - Ease((gone - 0.2) / 0.35)
	else
		st.go, st.after = 0, 0
		st.k = has and wind > 0 and Ease((now - wind) / hg.HeadWind) or max(st.k - dt * 5, 0)
	end
	-- now and then a look at what they have there
	local slot = math.floor(now / 5.5 + ply:EntIndex() * 0.37)
	local gaze = has and util.SharedRandom("hgHeadLook" .. ply:EntIndex(), 0, 1, slot) > 0.55 and 1 or 0
	st.look = Lerp(1 - exp(-dt * 3), st.look, gaze * (1 - st.k))
	if not has and st.w <= 0 then ply.hgHeadPose = nil return end
	return st
end

function hg.HeadBody(ent, ply)
	if ent ~= ply then return end
	local st, T = State(ply), hg.PoseTools
	if not st or not T then return end
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	-- leaning back a little under it, bent down to pick it up, drawn back and thrown with the whole back
	local lean = -4 * st.on * (1 - st.side) + 58 * st.bend - 15 * st.k + 30 * st.go * st.after
	-- one hand takes it back over the shoulder: the chest turns away with it, then all of it comes round
	local twist = -34 * st.k + 30 * st.go * st.after
	-- (one arm hangs with the weight of it)
	twist = twist + 4 * st.side * st.on
	local breath = sin(CurTime() * 1.7 + ply:EntIndex()) * 0.7 * st.on
	local function Turn(name, k, extra)
		local at = T.PosOf(ent, B .. name)
		if at then T.TurnBone(ent, B .. name, at, r, -(lean * k + (extra or 0)), twist * k, vector_origin, false, f, 0) end
	end
	local own = ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes()
	-- the feet: the left one stands forward, the weight sinks onto the right one and is then thrown over the left
	local stand = ply:OnGround() and 1 - clamp(ply:GetVelocity():Length2D() / 70, 0, 1) or 0
	local put, over = max(st.k, st.go * st.after) * stand, st.go * st.after * stand
	if put > 0.01 and not ply:Crouching() then
		local lf, rf = T.PosOf(ent, B .. "L_Foot"), T.PosOf(ent, B .. "R_Foot")
		local hip = T.PosOf(ent, B .. "Pelvis")
		if lf and rf and hip then
			local la = ent:GetBoneMatrix(ent:LookupBone(B .. "L_Foot")):GetAngles()
			local ra = ent:GetBoneMatrix(ent:LookupBone(B .. "R_Foot")):GetAngles()
			T.TurnBone(ent, B .. "Pelvis", hip, r, 0, twist * 0.45 * stand, f * (-5 * st.k * stand + 9 * over) - UP * (4.5 * put), false, f, 0)
			lf, rf = lf + f * (9 * put) - r * put, rf - f * (11 * put - 5 * over) + r * (2 * put) + UP * (4 * over)
			hg.ReachLimb(ent, B .. "L_Thigh", B .. "L_Calf", B .. "L_Foot", lf, f * 30, 0.995)
			hg.ReachLimb(ent, B .. "R_Thigh", B .. "R_Calf", B .. "R_Foot", rf, f * 30, 0.995)
			ra:RotateAroundAxis(r, -38 * over)
			T.TurnFoot(ent, ent:LookupBone(B .. "L_Foot"), la)
			T.TurnFoot(ent, ent:LookupBone(B .. "R_Foot"), ra)
		end
	end
	Turn("Spine", 0.36)
	Turn("Spine1", 0.34, breath)
	Turn("Spine2", 0.3)
	if own then return end
	Turn("Neck1", -0.45, 10 * st.look * st.on)
	Turn("Head1", -0.5, 20 * st.look * st.on)
end

local HOLD = { -16, -24, -18, w = 1, spread = { 8, 2, -4, -11 } }
local OPEN = { 4, -8, -6, w = 1, spread = { 10, 4, -4, -11 } }
local function BoneAt(ent, name)
	local b = ent:LookupBone(B .. name)
	return b and ent:GetBoneMatrix(b)
end

-- where the head is held: in front of the belly, or on its way over the head and forwards
local function Place(ent, ply, st)
	local sm, cm, hm = BoneAt(ent, "Spine"), BoneAt(ent, "Spine2"), BoneAt(ent, "Head1")
	if not sm or not cm or not hm then return end
	local face = cm:GetRight() * -1
	local look = Angle(0, ply:EyeAngles().y, 0):Forward()
	if face:Dot(look) < 0 then face = -face end
	face.z = 0
	face:Normalize()
	local f = (face + look * 0.8):GetNormalized()
	local r = f:Cross(UP)
	local belly = sm:GetTranslation() + f * 12.5 + UP * 3.5
	local over = hm:GetTranslation() + UP * 10 - f * 11 + r * 11 -- (in the right hand, behind the ear)
	local front = cm:GetTranslation() + f * 27 + r * 2 + UP * 6
	local pos, tilt = belly, -6
	if st.k > 0.001 then
		-- round in front of the chest, not through the face
		local by = cm:GetTranslation() + f * 15 + r * 21 + UP * 3
		local k = st.k
		pos = LerpVector(k, LerpVector(k, belly, by), LerpVector(k, by, over))
		tilt = Lerp(k, tilt, -38)
	end
	if st.go > 0 and st.after > 0 then
		local via = hm:GetTranslation() + UP * 17 + f * 6 + r * 7
		local g = st.go
		pos = LerpVector(g, LerpVector(g, pos, via), LerpVector(g, via, front))
		tilt = Lerp(g, tilt, 40)
	end
	local ang = f:Angle()
	ang:RotateAroundAxis(r, -tilt)
	return pos, ang, f, r
end

-- With a weapon in the right hand: the head hangs from the left one by its hair, beside the thigh, and
-- swings with the steps. A weapon made for two hands hangs down the other side
local GRIP = { -48, -62, -38, w = 1 }
local function AtSide(ent, ply, st, L, H)
	local um, rm = BoneAt(ent, "L_UpperArm"), BoneAt(ent, "R_UpperArm")
	if not um or not rm then return end
	local r = rm:GetTranslation() - um:GetTranslation()
	r.z = 0
	r:Normalize()
	local f = UP:Cross(r)
	local v = ply:GetVelocity()
	local go = clamp(v:Length2D() / 200, 0, 1)
	local now, id = CurTime(), ply:EntIndex()
	local sway = sin(now * (2 + 6 * go) + id) * (0.6 + 3.2 * go)
	local low = ply:Crouching() and 15 or 21.5
	local w = st.on * Ease(st.side)
	local armOk = not (hg.ArmLimp and hg.ArmLimp(ply, "L"))
	local palmAt = um:GetTranslation() - UP * low - r * 5.5 + f * (3 + sway)
	-- it hangs behind its own movement
	st.lag = LerpVector(1 - exp(-FrameTime() * 9), st.lag or v, v)
	local hang = (UP * -1 - (v - st.lag) * 0.004 - f * (sway * 0.03)):GetNormalized()
	local up = hang * -1
	local pos = palmAt + hang * 7.4
	local ang = (f * 0.75 - r * 0.65):GetNormalized()
	ang = (ang - up * ang:Dot(up)):AngleEx(up)
	if st.got < 1 and st.ent then
		local k = st.got
		pos, ang = LerpVector(k, ply:GetNWVector("hgHeadFrom"), pos), LerpAngle(k, ply:GetNWAngle("hgHeadTurn"), ang)
		palmAt = pos + ang:Up() * 7.4
	end
	st.pos, st.ang = pos, ang
	if armOk then
		local palm = H.PalmAngle(UP * -1 + f * 0.12, r)
		L.PutArm(ent, "L", H.WristFor(palmAt, palm), palm, r * -0.6 - f * 0.7, w * (st.ent and Ease(st.t / 0.14) or 1))
		H.Curl(ent, "L", st.ent and GRIP or OPEN)
	end
	local wep = ply:GetActiveWeapon()
	if st.ent and hg.HeadTwoHanded(wep) and not (hg.ArmLimp and hg.ArmLimp(ply, "R")) and not wep.hgDraw then
		-- (the blade goes on along the thumb: forward and a little down)
		local palm = H.PalmAngle(UP * -0.93 - f * 0.36, r * -1)
		L.PutArm(ent, "R", H.WristFor(rm:GetTranslation() - UP * low + r * 5 + f * (2.5 - sway), palm), palm, r * 0.6 - f * 0.7, w)
	end
	return true
end

function hg.HeadArms(ent, ply)
	if ent ~= ply then return end
	local st, L, H = State(ply), hg.LimpKit, hg.FracHands
	if not st or not L or not H then return end
	if st.side > 0.5 and AtSide(ent, ply, st, L, H) then return end
	local pos, ang, f, r = Place(ent, ply, st)
	if not pos then return end
	if st.got < 1 and st.ent then
		local from, turn = ply:GetNWVector("hgHeadFrom"), ply:GetNWAngle("hgHeadTurn")
		pos, ang = LerpVector(st.got, from, pos), LerpAngle(st.got, turn, ang)
	end
	st.pos, st.ang = pos, ang
	local face, up, left = ang:Forward(), ang:Up(), ang:Right() * -1
	if st.got < 1 then face, up, left = f, UP, r * -1 end
	local w = st.on * (st.ent and Ease(st.t / 0.14) or 1)
	local free = 1 - (st.ent and 1 or 0)
	for _, side in ipairs({ "R", "L" }) do
		local s = side == "R" and 1 or -1
		if not (hg.ArmLimp and hg.ArmLimp(ply, side)) then
			-- the palms on the cheeks and under the jaw, the fingers up along the temples
			local fingers = face * 0.8 + up * 0.42 + left * (s * 0.1)
			local palm = H.PalmAngle(fingers, left * s + up * 0.28)
			local at = pos - left * (s * (3.5 + 2.5 * free)) - up * 1.7 - face * 0.4
			local pole = r * (s * 0.75) - UP * 0.75 - f * 0.25
			-- drawn back it lies in the right hand alone, the left one points where it is going
			local one = max(st.k, st.go * st.after)
			if one > 0.001 then
				local turn = Ease(one * 1.6)
				if s > 0 then
					local push = LerpVector(st.go, f * 0.75 + UP * 0.65, f * 0.35 - UP * 0.6)
					local grip = H.PalmAngle(LerpVector(st.go, UP * 0.7 - f * 0.65, f * 0.9 + UP * 0.2), push)
					palm = LerpAngle(turn, palm, grip)
					at = LerpVector(turn, at, pos - push:GetNormalized() * (4.6 * (1 - st.go)))
					pole = LerpVector(turn, pole, r * 0.9 - UP * 0.35 + f * 0.25)
				else
					local sm = BoneAt(ent, "L_UpperArm")
					local from = sm and sm:GetTranslation() or pos
					local out = LerpVector(st.go * st.after, from + f * 21 + UP * 5 - r * 2, from - f * 5 - UP * 14 - r * 9)
					turn = Ease((one - 0.12) * 1.9)
					at = LerpVector(turn, at, out)
					palm = LerpAngle(turn, palm, H.PalmAngle(LerpVector(st.go, f + UP * 0.15, f * 0.6 - UP), UP * -1 + r * 0.3))
					pole = LerpVector(turn, pole, r * -0.8 - UP * 0.6)
				end
			end
			local wrist = H.WristFor(at, palm)
			L.PutArm(ent, side, wrist, palm, pole, w)
			H.Curl(ent, side, (free > 0 or s < 0 and one > 0.3) and OPEN or HOLD)
		end
	end
end

-- drawn right after whoever holds it, so that it never lags behind the hands
hook.Add("PostDrawAppearance", "hg_heads", function(ent, ply)
	local st = ply.hgHeadPose
	if not st or not st.ent or not st.pos or not IsValid(st.ent) or st.frame ~= FrameNumber() then return end
	hg.DrawHead(st.ent, st.pos, st.ang)
end)

---------------------------------------------------------------------------
-- what the buttons do, said the first few times
---------------------------------------------------------------------------
local told, hint, since, aside = 0, nil, nil, nil
hook.Add("HUDPaint", "hg_heads", function()
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	if not IsValid(lp:GetNWEntity("hgHead")) then since = nil return end
	if not since then since = CurTime() told = told + 1 end
	local t = CurTime() - since
	if told > 3 or t > 6 or not hg.Tip("weapon") then return end
	local L = hg.L or function(s) return s end
	local function Key(k, text) return "<colour=215,210,205>" .. k .. "</colour><colour=140,135,130>  " .. L(text) .. "     </colour>" end
	hint = hint or markup.Parse("<font=ZCity_SuperTiny>" .. Key("LMB", "hold to draw back, let go to throw") .. Key("R", "put down") .. "</font>")
	aside = aside or markup.Parse("<font=ZCity_SuperTiny>" .. Key("R", "put the head down") .. "</font>")
	local hint = lp:GetNWBool("hgHeadSide", false) and aside or hint
	hint:Draw(ScrW() * 0.5, ScrH() * 0.86, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 255 * Ease(t / 0.4) * (1 - Ease((t - 5) / 1)))
end)

hook.Add("InitPostEntity", "hg_heads", function() for _, n in ipairs({ "head_neck", "head_neck_open", "head_vert", "head_vert_end" }) do util.PrecacheModel("models/fractured/" .. n .. ".mdl") end end)