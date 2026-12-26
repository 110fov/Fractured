-- The two halves of a body that was torn apart at the waist (homigrad/gib/sv_rip.lua).
-- The bones that belong to the other half are folded away inside the wound, and the wound itself is
-- put over the hole.

local TOP, LEGS = "models/fractured/waist_top.mdl", "models/fractured/waist_legs.mdl"
local gone = Vector(0.001, 0.001, 0.001)
local caps = {}
local plans = {}

-- which bones go, for one model. Bones do not change, so this is worked out once.
local function Plan(ent, legs)
	local mdl = ent:GetModel()
	local key = mdl .. (legs and "|l" or "|t")
	local p = plans[key]
	if p ~= nil then return p end
	local cut = ent:LookupBone("ValveBiped.Bip01_Spine1") or ent:LookupBone("ValveBiped.Bip01_Spine2")
	local spine = ent:LookupBone("ValveBiped.Bip01_Spine2")
	local hip = ent:LookupBone("ValveBiped.Bip01_Pelvis")
	if not cut or not spine or not hip then plans[key] = false return false end
	local hide = {}
	for i = 0, ent:GetBoneCount() - 1 do
		local b, above = i, false
		for _ = 1, 64 do
			if b == cut then above = true break end
			b = ent:GetBoneParent(b)
			if not b or b < 0 then break end
		end
		if above == (legs and true or false) then hide[#hide + 1] = i end
	end
	p = {
		cut = cut, spine = spine, hip = hip, hide = hide,
		l = ent:LookupBone(legs and "ValveBiped.Bip01_L_Thigh" or "ValveBiped.Bip01_L_UpperArm"),
		r = ent:LookupBone(legs and "ValveBiped.Bip01_R_Thigh" or "ValveBiped.Bip01_R_UpperArm"),
	}
	plans[key] = p
	return p
end

local function Cap(mdl)
	local c = caps[mdl]
	if IsValid(c) then return c end
	if not util.IsValidModel(mdl) then return end
	c = ClientsideModel(mdl, RENDERGROUP_OTHER)
	if not IsValid(c) then return end
	c:SetNoDraw(true)
	caps[mdl] = c
	return c
end

-- called with the bones of this frame ready and before the body is drawn
function hg.TorsoCut(ent, legs)
	local p = Plan(ent, legs)
	if not p then return end
	local mc, ms, mh = ent:GetBoneMatrix(p.cut), ent:GetBoneMatrix(p.spine), ent:GetBoneMatrix(p.hip)
	local ml, mr = p.l and ent:GetBoneMatrix(p.l), p.r and ent:GetBoneMatrix(p.r)
	if not mc or not ms or not mh or not ml or not mr then return end

	local at = mc:GetTranslation()
	-- the way the bones of this half run
	local up = legs and at - (ml:GetTranslation() + mr:GetTranslation()) * 0.5 or ms:GetTranslation() - at
	if up:LengthSqr() < 0.01 then return end
	up:Normalize()
	local left = ml:GetTranslation() - mr:GetTranslation()
	left:Sub(up * left:Dot(up))
	if left:LengthSqr() < 0.01 then return end
	left:Normalize()
	local fwd = left:Cross(up)

	-- (the strings and guts between the halves start here: gib/cl_guts.lua)
	ent.hgCutAt, ent.hgCutUp, ent.hgCutLeft, ent.hgCutFwd, ent.hgCutFrame = at, up, left, fwd, FrameNumber()

	local fold = at + up * (legs and -2.2 or 2.2)
	for i = 1, #p.hide do
		local id = p.hide[i]
		local m = ent:GetBoneMatrix(id)
		if m then
			m:SetTranslation(fold)
			m:SetScale(gone)
			ent:SetBoneMatrix(id, m)
		end
	end

	local cap = Cap(legs and LEGS or TOP)
	if not cap then return end
	local ang = fwd:AngleEx(up)
	local female = ThatPlyIsFemale and ThatPlyIsFemale(ent)
	cap:SetModelScale(female and 0.86 or 1)
	cap:SetPos(at)
	cap:SetRenderOrigin(at + fwd * 0.4)
	cap:SetRenderAngles(ang)
	cap:SetupBones()
	cap:DrawModel()
end

local function DrawLegs(self, flags)
	self:SetupBones()
	hg.TorsoCut(self, true)
	self:DrawModel(flags)
end

local function Dress(ent)
	if ent.hgLegsDrawn then return end
	ent.hgLegsDrawn = true
	ent.RenderOverride = DrawLegs
end

net.Receive("hg_rip", function()
	local body, legs = net.ReadEntity(), net.ReadEntity()
	if IsValid(legs) then Dress(legs) end
	if IsValid(body) then body.hgCutNow = CurTime() + 2 end
end)

function hg.TorsoGone(ent)
	return ent:GetNWBool("hgTorsoSevered", false) or (ent.hgCutNow or 0) > CurTime()
end

-- for whoever comes along later
timer.Create("hg_rip_find", 0.5, 0, function()
	for _, ent in ipairs(ents.FindByClass("prop_ragdoll")) do
		if not ent.hgLegsDrawn and ent:GetNWBool("hgTorsoLower", false) then Dress(ent) end
	end
end)