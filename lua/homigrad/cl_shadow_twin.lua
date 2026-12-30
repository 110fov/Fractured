-- What throws the shadow of a body.
--
-- The game never asks our own drawing for a shadow: it takes the plain engine pose of the
-- player, so arms hung down while the person was swinging an axe, a missing arm still had a
-- shadow, and what they held had none at all. Every body near you has a stand-in now that is
-- never seen itself. It wears the bones exactly as they were on the screen, and so do the
-- models of whatever was drawn in its hands and on its back. The stand-in throws the shadow,
-- the body itself does not, so there is still only one.
if SERVER then return end

local S = hg.ShadowTwin or {}
hg.ShadowTwin = S
S.list = S.list or {}

local cvDist = GetConVar("hg_perf_shadow_dist") or CreateClientConVar("hg_perf_shadow_dist", "700", true, false, "Shadows of players show their exact pose up to this distance (0 = nobody's does)", 0, 4096)
local cvMax = CreateClientConVar("hg_shadow_max_exact", "16", true, false, "Most people at once whose shadow shows the exact pose, the nearest ones first", 0, 64)
local cvRate = CreateClientConVar("hg_shadow_fps", "0", true, false, "How often per second the shadows of people move (0 = as often as the picture, 60 at most)", 0, 120)
local cvHeld = CreateClientConVar("hg_shadow_weapons", "2", true, false, "Weapons in the shadows of people: 0 none, 1 what they hold, 2 what they carry on the back too", 0, 2)

local IsValid, FrameNumber, RealTime = IsValid, FrameNumber, RealTime
local EF_NOSHADOW = EF_NOSHADOW or 16
local KIDS = 10 -- models per person
local GONE = Vector(0.001, 0.001, 0.001)
local function Nothing() end

-- the bones that move something you can see: the engine sets up no others for a shadow
local USED = {}
local function Used(e)
	local model = e:GetModel()
	local list = USED[model]
	if list then return list end
	list = {}
	for i = 0, e:GetBoneCount() - 1 do
		if e:GetBoneName(i) ~= "__INVALIDBONE__" and e:BoneHasFlag(i, BONE_USED_BY_VERTEX_LOD0) then list[#list + 1] = i end
	end
	if #list > 0 then USED[model] = list end
	return list
end

-- The engine does not always set up all of them (only those with attachments, or those of a
-- coarser shadow), and writing one it has left out is an error. Bones with the same uses are
-- set up together or not at all, so asking for one of each kind is enough.
local GROUPS = {}
local function Groups(e)
	local model = e:GetModel()
	local groups = GROUPS[model]
	if groups then return groups end
	local by, list = {}, Used(e)
	groups = {}
	for i = 1, #list do
		local uses = 0
		for f = 8, 18 do -- BONE_USED_BY_HITBOX to BONE_USED_BY_BONE_MERGE
			if e:BoneHasFlag(list[i], 2 ^ f) then uses = uses + 2 ^ f end
		end
		local g = by[uses]
		if not g then g = {} by[uses] = g groups[#groups + 1] = g end
		g[#g + 1] = list[i]
	end
	if #groups > 0 then GROUPS[model] = groups end
	return groups
end

local function Wear(self)
	local m = self.hgBones
	if not m then return end
	local groups = Groups(self)
	for i = 1, #groups do
		local g = groups[i]
		if self:GetBoneMatrix(g[1]) then
			for j = 1, #g do
				local b = m[g[j]]
				if b then self:SetBoneMatrix(g[j], b) end
			end
		end
	end
end

-- (making one costs 5 to 40 ms: never more than one a frame, the others wait for the next)
local madeAt
local function Later() return madeAt == FrameNumber() end
local function Stand(model, group)
	madeAt = FrameNumber()
	local e = ClientsideModel(model, group or RENDERGROUP_OPAQUE)
	if not IsValid(e) then return end
	e.RenderOverride = Nothing
	e.hgShadowTwin = true
	e:SetLOD(0)
	e:AddCallback("BuildBonePositions", Wear)
	e:DrawShadow(true)
	e:CreateShadow()
	return e
end

-- the size of its shadow is the size of the pose, so it stays as sharp as it was
local function Bounds(e, at)
	local m = e.hgBones
	local x1, y1, z1, x2, y2, z2 = math.huge, math.huge, math.huge, -math.huge, -math.huge, -math.huge
	local list = Used(e)
	for i = 1, #list do
		local b = m[list[i]]
		if b then
			local p = b:GetTranslation()
			local x, y, z = p.x - at.x, p.y - at.y, p.z - at.z
			if x * x + y * y + z * z < 22500 then
				if x < x1 then x1 = x end if x > x2 then x2 = x end
				if y < y1 then y1 = y end if y > y2 then y2 = y end
				if z < z1 then z1 = z end if z > z2 then z2 = z end
			end
		end
	end
	if x1 > x2 then return end
	e:SetRenderBounds(Vector(x1 - 8, y1 - 8, z1 - 8), Vector(x2 + 8, y2 + 8, z2 + 8))
end

local function Drop(t)
	for _, k in ipairs(t.kids) do if IsValid(k) then k:Remove() end end
	if IsValid(t.e) then t.e:Remove() end
	t.kids, t.e = {}, nil
end

-- back to the shadow of the game
local function Release(ent, t)
	Drop(t)
	if IsValid(ent) then
		if ent.hgShadowByTwin then
			-- the player behind a body on the ground still stands there, unseen: no shadow of that
			if ent:IsPlayer() and (not ent:Alive() or IsValid(ent.FakeRagdoll)) then ent.hgShadowOwed = true
			else ent:DrawShadow(true) end
		end
		ent.hgShadowByTwin = nil
	end
	S.list[ent] = nil
end
S.Release = Release

-- who gets one -----------------------------------------------------------------------
local function Unseen(ent) return ent:IsDormant() or ent:GetNoDraw() or ent:GetMaterial() == "NULL" or ent.hgShadowOff end

function S.Pick()
	for _, ply in player.Iterator() do
		if ply.hgShadowOwed and ply:Alive() and not IsValid(ply.FakeRagdoll) then
			ply.hgShadowOwed = nil
			if not ply.hgShadowOff then ply:DrawShadow(true) end
		end
	end
	local d, at = cvDist:GetFloat(), hg.viewAt or EyePos()
	local near = {}
	-- (without real outlines everything has a round spot anyway)
	if d > 0 and GetConVar("r_shadows"):GetBool() and GetConVar("r_shadowrendertotexture"):GetBool() then
		local own = LocalPlayer()
		local function Try(ent)
			if not IsValid(ent) or Unseen(ent) then return end
			local far = ent:GetPos():DistToSqr(at)
			if ent == own or ent == own.FakeRagdoll then far = 0 end
			if far < d * d then near[#near + 1] = { ent, far } end
		end
		for _, ply in player.Iterator() do
			if ply:Alive() and not IsValid(ply.FakeRagdoll) then Try(ply) end
		end
		for _, rag in ipairs(hg.ragdolls or {}) do Try(rag) end
		table.sort(near, function(a, b) return a[2] < b[2] end)
	end
	local keep = {}
	for i = 1, math.min(#near, cvMax:GetInt()) do
		local ent = near[i][1]
		keep[ent] = true
		local t = S.list[ent]
		if not t then t = { kids = {}, at = 0, frame = 0 } S.list[ent] = t end
		t.far = near[i][2]
	end
	for ent, t in pairs(S.list) do if not keep[ent] then Release(ent, t) end end
end
timer.Create("hg_shadow_twin", 0.25, 0, S.Pick)

-- while the body is drawn --------------------------------------------------------------
local now
local metas = {}
for _, name in ipairs({ "Entity", "CSEnt", "Weapon", "Player" }) do
	local m = FindMetaTable(name)
	local f = m and rawget(m, "DrawModel")
	if f and not (S.metas and S.metas[name]) then metas[name] = { m, f } end
end
S.metas = S.metas or metas
metas = S.metas

local function Seen(e)
	if not now or e == now.ent or now.had[e] or e.hgShadowTwin or #now.new >= KIDS then return end
	now.had[e] = true
	now.new[#now.new + 1] = e
end

-- everything that is drawn between Watch and Rest is something in the hands or on the back
function S.Watch()
	if not now then return end
	for _, m in pairs(metas) do
		local f = m[2]
		m[1].DrawModel = function(e, ...) Seen(e) return f(e, ...) end
	end
end
function S.Rest() for _, m in pairs(metas) do m[1].DrawModel = m[2] end end

-- is it time to look at this body again?
function S.Begin(ent)
	now = nil
	local t = S.list[ent]
	if not t or t.frame == FrameNumber() then return false end
	local gap, set = 1 / 70, cvRate:GetFloat()
	if set > 0 then gap = 1 / set end
	if t.far > 160000 then gap = math.max(gap, 1 / 30) end -- from ten metres on nobody can tell
	if ent:IsRagdoll() and ent:GetVelocity():LengthSqr() < 4 then gap = math.max(gap, 0.2) end
	local time = RealTime()
	if time - t.at < gap then return false end
	t.at, t.frame, t.ent, t.new, t.had = time, FrameNumber(), ent, {}, {}
	now = t
	return true
end

local ARM = { "arm", "hand", "finger", "clavicle", "wrist", "ulna", "thumb" }
-- models made for the first person carry a pair of arms, painted away for the eye but not
-- for a shadow
-- (the two-handed ones call theirs something else again)
local OTHER = { "fps_arms", "spheregizmo", "^thumb%d", "^index%d", "^middle%d", "^ring%d", "^pinky%d" }
local function Arms(e, model)
	local hidden
	for i = 0, 31 do
		local m = e:GetSubMaterial(i)
		if m and m:lower() == "null" then hidden = true break end
	end
	if not hidden then return end
	local out
	for i = 0, e:GetBoneCount() - 1 do
		local name = (e:GetBoneName(i) or ""):lower()
		if name:find("bip01", 1, true) or name:find("^[lr][_%s%.]") or name:find("[_%s%.][lr]$") then
			for _, a in ipairs(ARM) do if name:find(a, 1, true) then out = out or {} out[i] = true break end end
		else
			for _, a in ipairs(OTHER) do if name:find(a) then out = out or {} out[i] = true break end end
		end
	end
	return out
end

local function Kid(t, i, src)
	local model = src:GetModel()
	if not model or model == "" then return end
	local k = t.kids[i]
	if not IsValid(k) then
		if Later() then return end
		k = Stand(model)
		if not k then return end
		k:SetParent(t.e)
		t.kids[i] = k
		k.hgModel = nil
	end
	if k.hgModel ~= model or k.hgSrc ~= src then
		if k:GetModel() ~= model then k:SetModel(model) end
		k.hgModel, k.hgSrc, k.hgArms, k.hgLook = model, src, Arms(src, model), 0
	end
	local time = RealTime()
	if k.hgLook < time then
		k.hgLook = time + 0.4
		for b = 0, src:GetNumBodyGroups() - 1 do
			local v = src:GetBodygroup(b)
			if k:GetBodygroup(b) ~= v then k:SetBodygroup(b, v) end
		end
		local s = src:GetModelScale()
		if k:GetModelScale() ~= s then k:SetModelScale(s) end
	end
	local pos, ang = src:GetRenderOrigin() or src:GetPos(), src:GetRenderAngles() or src:GetAngles()
	k:SetPos(pos)
	k:SetAngles(ang)
	local bones = k.hgBones or {}
	k.hgBones = bones
	local list = Used(src)
	for i = 1, #list do
		local b = list[i]
		local m = src:GetBoneMatrix(b)
		if m and k.hgArms and k.hgArms[b] then m:SetScale(GONE) end
		bones[b] = m
	end
	k:DrawShadow(true)
	k:MarkShadowAsDirty()
end

-- the body is finished: remember it
function S.End(ent, ply)
	local t = now
	now = nil
	if not t or t.ent ~= ent then return end
	local model = ent:GetModel()
	if IsValid(t.e) and t.e:GetModel() ~= model then Drop(t) end
	if not IsValid(t.e) then
		t.fresh = true
		t.want = model -- nothing can be made in the middle of drawing
	end
	local bones = t.bones or {}
	t.bones = bones
	local list = Used(ent)
	for i = 1, #list do bones[list[i]] = ent:GetBoneMatrix(list[i]) end
	-- your own head is folded away for your own eyes only
	if ply == LocalPlayer() and not hg.HeadGone(ent, ply) then
		local h = ent:LookupBone("ValveBiped.Bip01_Head1")
		local pose = hg.Perf and hg.Perf.GetPose and hg.Perf.GetPose(ent)
		local whole = h and pose and hg.Perf.Token and pose.frame == hg.Perf.Token() and pose.bones[h]
		if h and bones[h] and bones[h]:GetScale().x < 0.1 then
			if whole then bones[h] = Matrix(whole:ToTable()) end
			bones[h]:SetScale(Vector(1, 1, 1))
		end
	end
	t.pos = ent:GetPos()
	t.ready = true
end

-- once a frame, before anything is drawn --------------------------------------------------
hook.Add("PreRender", "hg_shadow_twin", function()
	S.Rest() -- a weapon that broke while drawing must not leave this on
	local time = RealTime()
	for ent, t in pairs(S.list) do
		if not IsValid(ent) or Unseen(ent) or (ent:IsPlayer() and (not ent:Alive() or IsValid(ent.FakeRagdoll))) then
			Release(ent, t)
		elseif t.ready and not IsValid(t.e) and Later() then
			-- its turn comes
		elseif t.ready then
			t.ready = nil
			if not IsValid(t.e) then
				t.e = Stand(t.want or ent:GetModel())
				if IsValid(t.e) then t.e.hgBones = t.bones end
			end
			local e = t.e
			if IsValid(e) then
				e.hgBones = t.bones
				e:SetPos(t.pos)
				e:SetAngles(angle_zero)
				Bounds(e, t.pos)
				local i = 0
				for _, src in ipairs(t.new) do
					if IsValid(src) then i = i + 1 Kid(t, i, src) end
				end
				for j = #t.kids, i + 1, -1 do
					if IsValid(t.kids[j]) then t.kids[j]:Remove() end
					t.kids[j] = nil
				end
				e:DrawShadow(true)
				e:MarkShadowAsDirty()
				t.shown = time
				if not ent:IsEffectActive(EF_NOSHADOW) then ent:DrawShadow(false) end
				ent.hgShadowByTwin = true
			end
		elseif IsValid(t.e) and time - (t.shown or 0) > 0.4 and not ent:IsRagdoll() then
			-- out of your sight, nobody poses it: the plain one until it is back
			Drop(t)
			if ent.hgShadowByTwin then ent:DrawShadow(true) ent.hgShadowByTwin = nil end
		elseif ent.hgShadowByTwin and not ent:IsEffectActive(EF_NOSHADOW) then
			ent:DrawShadow(false)
		end
	end
end)

function S.Held() return cvHeld:GetInt() end