-- An arm or a leg that lies about on its own (entities/ent_hg_limb.lua). It is the same body model
-- once more with everything else folded away into the cut, so it is their sleeve, their skin and their
-- shoe. The end is closed the way the stump is (cl_stumps.lua): the wound is bent onto the outline
-- that this very piece has where it ends.
local TINY = Vector(0.01, 0.01, 0.01)
local FAR, NEAR = 3000 * 3000, 900 * 900
local GUESS = { arm = 2.1, leg = 3.1, armend = 1.3, legend = 2.2 }
local parts = {}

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
	local S = { mdl = mdl, id = id, tip = tip }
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
		fold:SetTranslation(at * (S.foldAt or S.out * -(S.r * 0.9)))
		fold:SetAngles(S.ang)
		fold:SetScale(TINY)
		for _, i in ipairs(S.rest) do e:SetBoneMatrix(i, fold) end
		if S.endAt then
			fold:SetTranslation(at * (S.tipFold or S.endAt * 0.9))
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
	local kind = string.sub(d.l, 2)
	S.r = S.r or GUESS[kind .. (d.cut and "end" or "")] or 2
	-- the end it came off at and, when the hand or the foot was gone before, the other one too
	if S.list and hg.LimbFit then
		if not S.fit then S.fit, S.foldAt = hg.LimbFit(S.mdl, S.id, S.r, true) end
		if S.tip and not S.tipFit and S.mdl:GetBoneParent(S.tip) == S.id then S.tipFit, S.tipFold = hg.LimbFit(S.mdl, S.tip, GUESS[kind .. "end"] or 1.3) end
	end
	S.pos, S.ang, S.size = pos, ang, size
	S.mdl:SetPos(pos)
	S.mdl:SetupBones()
	S.mdl:DrawModel()
	if far > NEAR or not S.list then return end
	S.name = S.name or S.mdl:GetModel()
	if S.fit then hg.DrawLimbWound(ent, S.name, S.fit, S.id, true, d.cut and 2 or 1, d.k or 1, ent:EntIndex() % 12, pos, ang, size) end
	if S.tipFit then hg.DrawLimbWound(ent, S.name, S.tipFit, S.tip, false, 2, 1, 0, pos, ang, size) end
end
