-- An arm or a leg that lies about on its own (entities/ent_hg_limb.lua). It is the same body model
-- once more with everything else folded away into the cut, so it is their sleeve, their skin and their
-- shoe. The end is closed with the same wound the stump has (cl_stumps.lua), as thick as that one.
local TINY = Vector(0.01, 0.01, 0.01)
local FAR, NEAR = 3000 * 3000, 900 * 900
local GUESS = { arm = 2.1, leg = 3.1, armend = 1.3, legend = 2.2 }
local parts, bits = {}, {}

local function Make(d)
	local mdl = ClientsideModel(d.m, RENDERGROUP_OPAQUE)
	if not IsValid(mdl) then return end
	local id = mdl:LookupBone((d.cut and hg.LimbEndBone or hg.LimbRootBone)[d.l] or "")
	if not id then mdl:Remove() return end
	mdl:SetNoDraw(true)
	mdl:DrawShadow(false)
	mdl:SetSkin(d.s)
	for _, g in ipairs(d.b) do mdl:SetBodygroup(g[1], g[2]) end
	if d.x ~= "" then mdl:SetMaterial(d.x) end
	for _, t in ipairs(d.t) do mdl:SetSubMaterial(t[1], t[2]) end
	local col = d.c or Vector(1, 1, 1)
	mdl.GetPlayerColor = function() return col end

	local tip = not d.cut and d.no and mdl:LookupBone(hg.LimbEndBone[d.l]) or nil
	local key = d.m .. id .. (tip and "x" or "")
	-- (asked only once the bones are there: a model just made does not know its parents yet)
	local on, up
	local function Sort(e)
		up = e:GetBoneParent(id)
		on = parts[key]
		if on then return end
		on = {}
		for i = 0, e:GetBoneCount() - 1 do
			local p, n, off = i, 0, false
			while p and p >= 0 and p ~= id and n < 60 do
				if p == tip then off = true end
				p, n = e:GetBoneParent(p), n + 1
			end
			on[i] = p == id and (off and 2 or 1) or 0
		end
		parts[key] = on
	end
	local S = { mdl = mdl, id = id }
	local at, fold, size = Matrix(), Matrix(), Vector(1, 1, 1)
	mdl:AddCallback("BuildBonePositions", function(e, n)
		if not S.pos then return end
		if not S.list then
			local hm = e:GetBoneMatrix(id)
			local inv = hm and hm:GetInverseTR()
			if not inv then return end
			Sort(e)
			S.list, S.rest, S.ends = {}, {}, {}
			for i = 0, n - 1 do
				local bm = e:GetBoneMatrix(i)
				if bm then
					if on[i] == 1 then S.list[#S.list + 1] = { i, inv * bm, Matrix() }
					elseif on[i] == 2 then S.ends[#S.ends + 1] = i S.endAt = i == tip and (inv * bm:GetTranslation()) or S.endAt
					else S.rest[#S.rest + 1] = i end
				end
			end
			-- which way the rest of them was
			local pm = up and up >= 0 and e:GetBoneMatrix(up)
			S.out = pm and (inv * pm:GetTranslation()):GetNormalized() or Vector(-1, 0, 0)
		end
		size.x, size.y, size.z = S.size, S.size, S.size
		at:Identity()
		at:SetTranslation(S.pos)
		at:SetAngles(S.ang)
		at:SetScale(size)
		for _, t in ipairs(S.list) do
			t[3]:Set(at)
			t[3]:Mul(t[2])
			e:SetBoneMatrix(t[1], t[3])
		end
		-- drawn in through the cut, a bit inside of it
		fold:Identity()
		fold:SetTranslation(at * (S.out * -(S.r * 0.9)))
		fold:SetAngles(S.ang)
		fold:SetScale(TINY)
		for _, i in ipairs(S.rest) do e:SetBoneMatrix(i, fold) end
		if S.endAt then
			fold:SetTranslation(at * (S.endAt * 0.9))
			for _, i in ipairs(S.ends) do e:SetBoneMatrix(i, fold) end
		end
	end)
	return S
end

function hg.FreeLimb(ent)
	local S = ent.hgLimbS
	ent.hgLimbS = nil
	if S and IsValid(S.mdl) then S.mdl:Remove() end
end

local function Cap(bones, kind, pos, dir, side, scale)
	local key = bones * 10 + kind
	local m = bits[key]
	if not IsValid(m) then
		m = ClientsideModel(("models/fractured/limb_stump_%d_%d.mdl"):format(bones, kind), RENDERGROUP_OPAQUE)
		if not IsValid(m) then return end
		m:SetNoDraw(true)
		m:DrawShadow(false)
		bits[key] = m
	end
	-- (out of the wound is the left-hand side of the model)
	local up = side - dir * side:Dot(dir)
	up:Normalize()
	local ang = up:Cross(dir):AngleEx(up)
	if m.hgSize ~= scale then m.hgSize = scale m:SetModelScale(scale) end
	m:SetPos(pos)
	m:SetRenderOrigin(pos)
	m:SetRenderAngles(ang)
	m:SetupBones()
	m:DrawModel()
end

function hg.DrawLimb(ent)
	local d = ent:GetNetVar("Limb")
	if not d then return end
	local pos, ang = ent:GetPos(), ent:GetAngles()
	local far = pos:DistToSqr(EyePos())
	if far > FAR then return end
	local S = ent.hgLimbS
	if S == nil or S and not IsValid(S.mdl) then
		S = Make(d) or false
		ent.hgLimbS = S
	end
	if not S then return end
	local size = ent:GetModelScale()
	if size < 0.03 then return end
	if not S.r then
		local fit = hg.StumpFits and hg.StumpFits[d.m]
		fit = fit and fit[S.id]
		S.r = math.Clamp(fit and fit.r or GUESS[string.sub(d.l, 2) .. (d.cut and "end" or "")] or 2, 0.9, 5)
	end
	S.pos, S.ang, S.size = pos, ang, size
	S.mdl:SetPos(pos)
	S.mdl:SetupBones()
	S.mdl:DrawModel()
	if far > NEAR or not S.out then return end
	local dir = LocalToWorld(S.out, angle_zero, vector_origin, ang)
	dir:Normalize()
	Cap(d.cut and 2 or 1, d.k or 1, pos - dir * (S.r * 0.2 * size), dir, ang:Up(), S.r / 2 * 1.04 * size)
	if S.endAt then
		local tip = LocalToWorld(S.endAt * size, angle_zero, pos, ang)
		Cap(2, 1, tip, (tip - pos):GetNormalized(), ang:Up(), S.r * 0.32 * size)
	end
end