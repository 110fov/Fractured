-- A kill cam that shows what really happened: the last seconds of a few people are kept
-- bone by bone (as they were posed on your screen, with what they held), and played
-- again by dolls while the real ones are left out of the picture.
--
-- KC.Watch = function() return { ply, ... } end   who is kept; nil = nobody. The first one
--                                                 is always kept, the others if they are near
-- KC.Mark(t)                                      hold on to the seconds around t (a hit)
-- KC.Start{ victim, killer, hit = t, death = t, shots = {{t, by, from, to}}, hits = {{t, pos, dir}} }
-- KC.Phase()                                      what is on right now, how far into it
-- KC.Stop()

if SERVER then return end
hg = hg or {}
local KC = hg.KillCam or {}
hg.KillCam = KC

local RATE, KEEP, NEAR, MOST = 1 / 22, 7, 2600, 6
local clamp, max, min, exp, sin, cos = math.Clamp, math.max, math.min, math.exp, math.sin, math.cos
local UP = Vector(0, 0, 1)
local B = "ValveBiped.Bip01_"

local buf, looks, clips = {}, {}, {}
local nextAt = 0
KC.Clips = clips

---------------------------------------------------------------------------
-- keeping
---------------------------------------------------------------------------
-- (somebody dead is the body on the floor. For a moment there may be none: then nothing
-- is kept, the player themself would be standing there as if it had not happened)
local function BodyOf(ply)
	local e = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply)
	e = IsValid(e) and e or ply
	if ply:Alive() then ply.hgKCBody = e return e end
	local r = ply:GetNWEntity("RagdollDeath")
	if IsValid(r) then return r end
	if e ~= ply then return e end
	r = ply.hgKCBody
	return IsValid(r) and r ~= ply and r or nil
end

local function BonesOf(ent)
	local mdl = ent:GetModel()
	if ent.hgKCModel ~= mdl then
		local list = {}
		for i = 0, ent:GetBoneCount() - 1 do
			if ent:GetBoneName(i) ~= "__INVALIDBONE__" and ent:BoneHasFlag(i, BONE_USED_BY_VERTEX_LOD0) then list[#list + 1] = i end
		end
		ent.hgKCModel, ent.hgKCBones = mdl, list
	end
	return ent.hgKCBones
end

local function LookOf(ent, m)
	local l = { model = ent:GetModel(), skin = ent:GetSkin() or 0, groups = {}, subs = {}, scale = m and ent:GetModelScale() or 1, mat = ent:GetMaterial() }
	for i = 0, ent:GetNumBodyGroups() - 1 do l.groups[i] = ent:GetBodygroup(i) end
	for i = 0, 31 do local s = ent:GetSubMaterial(i) if s and s ~= "" then l.subs[i] = s end end
	return l
end

local there = {} -- which models this game has
local function Take(ply, now)
	local ent = BodyOf(ply)
	if not ent or not IsValid(ent) or ent:IsDormant() then return end
	-- posed as it is drawn, whether or not you can see it
	if ply.shouldTransmit ~= false and DrawPlayerRagdoll and ent:GetPos():DistToSqr(EyePos()) > 1 then
		render.OverrideColorWriteEnable(true, false)
		render.OverrideDepthEnable(true, false)
		pcall(DrawPlayerRagdoll, ent, ply)
		render.OverrideDepthEnable(false)
		render.OverrideColorWriteEnable(false)
	end
	local f = { pos = ent:GetPos(), p = {}, a = {} }
	for _, i in ipairs(BonesOf(ent)) do
		local m = ent:GetBoneMatrix(i)
		if m then f.p[i], f.a[i] = m:GetTranslation(), m:GetAngles() end
	end
	if not next(f.p) then return end
	f.gone = hg.HeadGone and hg.HeadGone(ent, ply) or nil
	-- how they look can change (blood, a helmet knocked off): looked at again now and then
	local l = looks[ply]
	if not l or l.model ~= ent:GetModel() or now - l.at > 1.5 then
		l = LookOf(ent)
		l.at = now
		local col = ply:GetNWVector("PlayerColor", vector_origin)
		l.col = col ~= vector_origin and col or ply:GetPlayerColor()
		local acc = ply.GetNetVar and ply:GetNetVar("Accessories")
		l.acc = istable(acc) and table.Copy(acc) or acc and { acc } or {}
		local arm = ply.GetNetVar and ply:GetNetVar("Armor")
		l.armor = istable(arm) and table.Copy(arm) or {}
		looks[ply] = l
	end
	f.look = l
	-- what is in the hands
	local w = ply:Alive() and ply:GetActiveWeapon()
	if IsValid(w) then
		f.wep = w:GetClass()
		local parts = {}
		local function Part(id, e)
			if not IsValid(e) or not e.GetModel or not e:GetModel() then return end
			local mdl = e:GetModel()
			if there[mdl] == nil then there[mdl] = file.Exists(mdl, "GAME") end
			if not there[mdl] then return end
			w.hgKCLooks = w.hgKCLooks or {}
			local pl = w.hgKCLooks[id]
			if not pl or pl.model ~= e:GetModel() then pl = LookOf(e, true) w.hgKCLooks[id] = pl end
			local o = { id = id, look = pl, pos = e:GetRenderOrigin() or e:GetPos(), ang = e:GetRenderAngles() or e:GetAngles() }
			-- (the gun is an animated model: the slide, the magazine, and where its idle holds it)
			if id == "gun" then
				o.p, o.a, o.s = {}, {}, {}
				for _, i in ipairs(BonesOf(e)) do
					local m = e:GetBoneMatrix(i)
					if m then
						o.p[i], o.a[i] = m:GetTranslation(), m:GetAngles()
						local s = m:GetScale()
						if math.abs(s.x - 1) > 0.01 or math.abs(s.y - 1) > 0.01 then o.s[i] = s end
					end
				end
			end
			parts[#parts + 1] = o
		end
		Part("gun", w.worldModel or w.model)
		if istable(w.modelAtt) then for k, e in pairs(w.modelAtt) do if k ~= "mountex" then Part("att" .. k, e) end end end
		f.parts = parts
	end
	return f
end

hook.Add("PostDrawOpaqueRenderables", "hg_killcam_keep", function(depth, sky)
	if depth or sky or KC.play or hg.InShadowPass then return end
	local list = KC.Watch and KC.Watch()
	if not list then
		if #buf > 0 then buf, looks = {}, {} end
		return
	end
	local now = CurTime()
	if now < nextAt then return end
	nextAt = now + RATE
	local first = list[1]
	if not IsValid(first) then return end
	local at = (BodyOf(first) or first):GetPos()
	local s = { t = now, who = {} }
	local near = {}
	for i, p in ipairs(list) do
		if IsValid(p) then
			local d = p == first and -1 or (BodyOf(p) or p):GetPos():DistToSqr(at)
			if d < NEAR * NEAR then near[#near + 1] = { p, d } end
		end
	end
	table.sort(near, function(a, b) return a[2] < b[2] end)
	for i = 1, min(#near, MOST) do
		local f = Take(near[i][1], now)
		if f then s.who[near[i][1]] = f end
	end
	buf[#buf + 1] = s
	while buf[1] and buf[1].t < now - KEEP do table.remove(buf, 1) end
end)

-- the seconds around a hit stay, even if the end comes much later
function KC.Mark(t)
	timer.Create("hg_killcam_mark" .. math.Round(t * 10), 1.25, 1, function()
		if KC.play then return end
		local c = { t = t }
		for _, s in ipairs(buf) do if s.t > t - 3.2 and s.t < t + 1.2 then c[#c + 1] = s end end
		if #c > 4 then
			clips[#clips + 1] = c
			while #clips > 7 do table.remove(clips, 1) end
		end
	end)
end
function KC.Clear() buf, looks = {}, {} table.Empty(clips) end

---------------------------------------------------------------------------
-- the dolls
---------------------------------------------------------------------------
local dolls = {}
local function Drop()
	for _, d in pairs(dolls) do
		for _, list in ipairs({ d.ent.modelArmor or {}, d.ent.modelAccess or {}, d.parts }) do for _, e in pairs(list) do if IsValid(e) then e:Remove() end end end
		if IsValid(d.ent) then d.ent:Remove() end
	end
	dolls = {}
end

local function Model(l)
	local e = ClientsideModel(l.model, RENDERGROUP_OTHER)
	if not IsValid(e) then return end
	e:SetNoDraw(true)
	e:SetSkin(l.skin)
	for i, v in pairs(l.groups) do e:SetBodygroup(i, v) end
	for i, v in pairs(l.subs) do e:SetSubMaterial(i, v) end
	if l.mat ~= "" then e:SetMaterial(l.mat) end
	if l.scale ~= 1 then e:SetModelScale(l.scale, 0) end
	return e
end

local function Doll(ply, l)
	local d = dolls[ply]
	if d and d.look.model == l.model and IsValid(d.ent) then return d end
	if d and IsValid(d.ent) then d.ent:Remove() end
	local e = Model(l)
	if not e then return end
	e.GetPlayerColor = function() return l.col end
	e:SetNWVector("PlayerColor", l.col)
	d = { ent = e, look = l, parts = {} }
	dolls[ply] = d
	return d
end

-- the two moments around t, and how far between them
local function Around(list, t)
	local n = #list
	if n == 0 then return end
	local lo, hi = 1, n
	while lo < hi do
		local m = math.floor((lo + hi) / 2)
		if list[m].t < t then lo = m + 1 else hi = m end
	end
	local b, a = list[lo], list[max(lo - 1, 1)]
	if a == b then return a, b, 0 end
	return a, b, clamp((t - a.t) / max(b.t - a.t, 0.001), 0, 1)
end

local function DrawDoll(ply, fa, fb, k)
	local d = Doll(ply, fa.look)
	if not d then return end
	local e = d.ent
	if fb.pos:DistToSqr(fa.pos) > 200 * 200 or fb.look.model ~= fa.look.model then fb = fa end
	e:SetPos(LerpVector(k, fa.pos, fb.pos))
	e:SetupBones()
	d.at = d.at or {}
	for i, p in pairs(fa.p) do
		local q = fb.p[i]
		local m = Matrix()
		local at = q and LerpVector(k, p, q) or p
		m:SetTranslation(at)
		m:SetAngles(q and LerpAngle(k, fa.a[i], fb.a[i]) or fa.a[i])
		if fa.gone and i == e:LookupBone(B .. "Head1") then m:SetScale(Vector(0.01, 0.01, 0.01)) end
		e:SetBoneMatrix(i, m)
		d.at[i] = at
	end
	e:DrawModel()
	if next(fa.look.armor) and DrawArmors then pcall(DrawArmors, e, fa.look.armor, e) end
	if DrawAccesories and hg.Accessories and not fa.gone then
		e.PredictedAccessories = fa.look.acc
		for _, key in ipairs(fa.look.acc) do
			if hg.Accessories[key] then pcall(DrawAccesories, e, e, key, hg.Accessories[key], false, true) end
		end
	end
	local other = {}
	for _, o in ipairs(fb.parts or {}) do other[o.id] = o end
	for _, o in ipairs(fa.parts or {}) do
		local id = (fa.wep or "") .. o.id
		local pe = d.parts[id]
		if not IsValid(pe) then pe = Model(o.look) d.parts[id] = pe end
		if IsValid(pe) then
			local q = other[o.id]
			local at, an = o.pos, o.ang
			if q and fa.wep == fb.wep then at, an = LerpVector(k, at, q.pos), LerpAngle(k, an, q.ang) end
			pe:SetPos(at) pe:SetAngles(an)
			pe:SetRenderOrigin(at) pe:SetRenderAngles(an)
			pe:SetupBones()
			if o.p then
				local same = q and q.p and fa.wep == fb.wep
				for i, p in pairs(o.p) do
					local m = pe:GetBoneMatrix(i)
					if m then
						local a = o.a[i]
						if same and q.p[i] then p, a = LerpVector(k, p, q.p[i]), LerpAngle(k, a, q.a[i]) end
						m:SetTranslation(p) m:SetAngles(a)
						if o.s[i] then m:SetScale(o.s[i]) end
						pe:SetBoneMatrix(i, m)
					end
				end
			end
			pe:DrawModel()
		end
	end
end

local function At(ply, bone)
	local d = dolls[ply]
	if not d or not IsValid(d.ent) or not d.at then return end
	local i = d.ent:LookupBone(B .. bone)
	return i and d.at[i]
end
KC.At = At

---------------------------------------------------------------------------
-- playing
---------------------------------------------------------------------------
local BOX = Vector(4, 4, 4)
local function Free(from, to)
	local tr = util.TraceHull({ start = from, endpos = to, mins = -BOX, maxs = BOX, mask = MASK_SOLID_BRUSHONLY })
	return tr.StartSolid and 0 or tr.Fraction, tr.HitPos
end
local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

function KC.Stop()
	if not KC.play then return end
	KC.play = nil
	Drop()
	if IsValid(KC.watcher) then KC.watcher:Remove() end
	KC.watcher = nil
	hg.SceneView = nil
end

function KC.Start(o)
	KC.Stop()
	if not IsValid(o.victim) or #buf < 5 then return false end
	local live = table.Copy({ n = #buf })
	local tape = {}
	for i, s in ipairs(buf) do tape[i] = s end
	local last = tape[#tape].t
	-- the hit may be out of reach by now: then it is on a clip of its own
	local hit = o.hit and o.hit > 0 and o.hit or o.death
	local clip = tape
	if hit < tape[1].t + 1.2 then
		clip = nil
		for _, c in ipairs(clips) do if math.abs(c.t - hit) < 0.6 then clip = c end end
	end
	local shot
	for _, s in ipairs(o.shots or {}) do
		if s.by == o.killer and math.abs(s.t - hit) < 0.12 and s.from:DistToSqr(s.to) > 60 * 60 then shot = s end
	end
	local killerSeen = false
	if clip and IsValid(o.killer) then for _, s in ipairs(clip) do if s.who[o.killer] and math.abs(s.t - hit) < 0.3 then killerSeen = true end end end
	local P = { o = o, segs = {}, at = RealTime(), fired = {}, way = math.random(2) == 1 and 1 or -1, shot = shot }
	local late = o.death - hit > 2.4
	local function Seg(name, tp, from, to, len) P.segs[#P.segs + 1] = { name = name, tape = tp, from = from, to = to, len = max(len, 0.05) } end
	if clip then
		local from = max(hit - 2.4, clip[1].t)
		if killerSeen then Seg("killer", clip, from, hit - 0.1, (hit - 0.1 - from) * 1.02) else Seg("before", clip, from, hit - 0.1, hit - 0.1 - from) end
		if shot then Seg("bullet", clip, hit - 0.1, hit - 0.03, clamp(shot.from:Distance(shot.to) / 700, 0.7, 1.5)) end
		Seg("hit", clip, hit - 0.03, min(hit + 0.42, clip[#clip].t), 2.3)
		if late then Seg("hurt", clip, min(hit + 0.42, clip[#clip].t), clip[#clip].t, 1.1) end
	end
	if late or not clip then
		P.later = clip and math.Round(o.death - hit) or nil
		Seg("death", tape, max(o.death - 1.7, tape[1].t), last, max(last - max(o.death - 1.7, tape[1].t), 0.6))
	else
		Seg("fall", tape, min(hit + 0.42, last), last, max((last - hit - 0.42) / 0.7, 0.6))
	end
	P.len = 0
	for _, s in ipairs(P.segs) do s.at = P.len P.len = P.len + s.len end
	KC.play = P
	KC.watcher = ClientsideModel("models/props_junk/popcan01a.mdl", RENDERGROUP_OTHER)
	if IsValid(KC.watcher) then KC.watcher:SetNoDraw(true) end
	hg.SceneView = KC.View
	return true, P.len
end

-- phase, seconds into it, its length, seconds since the start, how long all of it takes
function KC.Phase()
	local P = KC.play
	if not P then return end
	local e = RealTime() - P.at
	local cur = P.segs[1]
	for _, s in ipairs(P.segs) do if e >= s.at then cur = s end end
	return cur.name, e - cur.at, cur.len, e, P.len, P.later
end

local function Now()
	local P = KC.play
	local e = RealTime() - P.at
	local cur, n = P.segs[1], 1
	for i, s in ipairs(P.segs) do if e >= s.at then cur, n = s, i end end
	return cur, clamp((e - cur.at) / cur.len, 0, 1), e - cur.at, n
end

local function Side(at, dir, dist)
	local right = dir:Cross(UP)
	if right:LengthSqr() < 0.01 then right = Vector(0, 1, 0) end
	right:Normalize()
	local a, b = Free(at, at + right * dist), Free(at, at - right * dist)
	if math.abs(a - b) < 0.1 then return right * KC.play.way end
	return a > b and right or -right
end

function KC.View()
	local P = KC.play
	if not P then return end
	local seg, k, t, n = Now()
	local v, a = P.o.victim, P.o.killer
	local head, chest = At(v, "Head1"), At(v, "Spine2")
	if not chest then
		-- nothing drawn yet: stand where the first moment is
		local s = seg.tape[1]
		local f = s and s.who[v]
		if not f then return end
		chest, head = f.pos + UP * 45, f.pos + UP * 60
	end
	head = head or chest + UP * 14
	if P.seg ~= n then
		P.seg, P.cam, P.look, P.side = n, nil, nil, nil
		P.cutAt = RealTime()
	end
	local pos, look, fov, roll = nil, chest, 60, 0
	if seg.name == "killer" then
		local kh = At(a, "Head1")
		if kh then
			local dir = (chest - kh)
			dir:Normalize()
			local right = dir:Cross(UP) right:Normalize()
			local want = kh - dir * Lerp(Smooth(k), 74, 40) + right * 19 + UP * 7
			local _, p = Free(kh + UP * 3, want)
			pos, look, fov = p, kh + dir * 160, Lerp(Smooth(k), 66, 46)
		end
	elseif seg.name == "bullet" and P.shot then
		local s = P.shot
		local dir = s.to - s.from
		local len = dir:Length()
		dir:Normalize()
		local u = k ^ 1.25
		local at = s.from + dir * (len * u)
		P.bullet = { at, dir }
		local right = dir:Cross(UP) right:Normalize()
		pos = at - dir * Lerp(k, 15, 26) + right * Lerp(k, 5, -8) + UP * Lerp(k, 2.6, 5)
		look = at + dir * 34
		fov, roll = 74, Lerp(k, -5, 7)
	elseif seg.name == "hit" then
		local at = P.hitAt or chest
		local dir = P.hitDir or (IsValid(a) and At(a, "Head1") and (at - At(a, "Head1")):GetNormalized()) or Vector(1, 0, 0)
		local flat = Vector(dir.x, dir.y, 0) flat:Normalize()
		P.side = P.side or Side(at, flat, 70)
		local ang = math.rad(Lerp(k, 12, 52))
		local out = P.side * cos(ang) + flat * -sin(ang)
		local mid = LerpVector(0.5, at, chest)
		local rise = Lerp(k, 2, 9)
		-- somebody on the floor: from over the end that was hit, or the rest of the body is in the way
		local hip = At(v, "Pelvis")
		local lie = hip and chest - hip
		local face = head:DistToSqr(at) < 15 * 15
		if not face then
			-- (a body is wide: from further off, and always from above as it goes down)
			mid = LerpVector(0.6, at, chest)
			rise = Lerp(k, 14, 40)
		elseif lie and math.abs(lie.z) < lie:Length() * 0.6 then
			local far = (at - hip):Dot(lie) > 0 and 1 or -1
			lie.z = 0 lie:Normalize()
			out = (lie * far * 0.85 + P.side * Lerp(k, 0.15, 0.6)):GetNormalized()
			mid = LerpVector(0.3, at, chest)
			rise = Lerp(k, 24, 34)
		end
		local _, p = Free(mid + UP * 6, mid + out * (face and Lerp(Smooth(k), 50, 62) or Lerp(Smooth(k), 84, 96)) + UP * rise)
		pos, look, fov, roll = p, mid, Lerp(k, 46, 52), 3
	end
	if not pos then
		local a0 = P.turn or math.Rand(0, 360)
		P.turn = a0
		local e = RealTime() - P.at
		local ang = math.rad(a0 + e * 9)
		local rise = min(t / 4, 1)
		local best = chest + Vector(cos(ang), sin(ang), 0) * 92 + UP * Lerp(rise, 30, 48)
		local f, p = Free(chest + UP * 12, best)
		P.pull = P.pull and Lerp(1 - exp(-min(RealFrameTime(), 0.1) * (f < P.pull and 14 or 2)), P.pull, f) or f
		pos, look, fov = chest + UP * 12 + (best - chest - UP * 12) * max(P.pull - 0.03, 0.2), chest + UP * 2, 58
	end
	-- held by somebody, and it takes a moment to follow
	local dt = min(RealFrameTime(), 0.1)
	local stiff = seg.name == "bullet" and 60 or 11
	P.cam = P.cam and LerpVector(1 - exp(-dt * stiff), P.cam, pos) or pos
	P.look = P.look and LerpVector(1 - exp(-dt * stiff), P.look, look) or look
	local e = RealTime()
	local ang = (P.look - P.cam):Angle()
	ang.r = roll + sin(e * 0.8) * 0.7
	ang.p = ang.p + sin(e * 1.3) * 0.25
	ang.y = ang.y + sin(e * 0.9 + 1) * 0.3
	if IsValid(KC.watcher) then KC.watcher:SetPos(P.cam) end
	return { origin = P.cam, angles = ang, fov = fov, znear = 2, drawviewer = true }
end

local shell = Material("effects/spark")
local trail = Material("trails/smoke")
local function Burst(h, slow)
	local em = ParticleEmitter(h.pos)
	if not em then return end
	local dir = h.dir and h.dir:LengthSqr() > 0.1 and h.dir or VectorRand()
	for i = 1, 26 do
		local p = em:Add("effects/blood_core", h.pos + VectorRand() * 1.5)
		if p then
			local out = (dir * math.Rand(0.4, 1.7) + VectorRand() * 0.45) * (i % 4 == 0 and -0.6 or 1)
			p:SetVelocity(out * 90 / slow)
			p:SetGravity(Vector(0, 0, -260 / (slow * slow)))
			p:SetDieTime(math.Rand(0.35, 0.8) * slow)
			p:SetStartAlpha(230) p:SetEndAlpha(0)
			p:SetStartSize(math.Rand(0.6, 2.2)) p:SetEndSize(math.Rand(0.4, 3.4))
			p:SetRoll(math.Rand(0, 360))
			p:SetColor(118, 6, 4)
			p:SetCollide(true)
		end
	end
	em:Finish()
end

hook.Add("PostDrawOpaqueRenderables", "hg_killcam_play", function(depth, sky)
	local P = KC.play
	if not P or depth or sky then return end
	local seg, k = Now()
	local t = Lerp(k, seg.from, seg.to)
	local a, b, f = Around(seg.tape, t)
	if not a then return end
	P.drawing = true
	for ply, fa in pairs(a.who) do
		if IsValid(ply) then DrawDoll(ply, fa, b.who[ply] or fa, f) end
	end
	P.drawing = nil
	local frame = FrameNumber()
	if P.frame == frame then return end
	P.frame = frame
	-- what went off on the way
	local slow = clamp(seg.len / max(seg.to - seg.from, 0.02), 1, 6)
	local lp = LocalPlayer()
	for i, h in ipairs(P.o.hits or {}) do
		if not P.fired["h" .. i] and t >= h.t and t - h.t < 0.6 and seg.name ~= "bullet" then
			P.fired["h" .. i] = true
			P.hitAt, P.hitDir = h.pos, h.dir
			Burst(h, slow)
			lp:EmitSound("physics/flesh/flesh_impact_bullet" .. math.random(5) .. ".wav", 75, slow > 2 and 58 or 96, 1, CHAN_STATIC)
			if h.final or slow > 2 then lp:EmitSound("ambient/explosions/explode_9.wav", 75, 52, 0.22, CHAN_STATIC) end
		end
	end
	for i, s in ipairs(P.o.shots or {}) do
		if not P.fired["s" .. i] and (t >= s.t - (s == P.shot and 0.101 or 0)) and t - s.t < 0.5 then
			P.fired["s" .. i] = true
			local fr = a.who[s.by]
			local w = fr and fr.wep and weapons.Get(fr.wep)
			local snd = w and (w.SupressedSound or w.Primary and w.Primary.SoundFP or w.Primary and w.Primary.Sound)
			if istable(snd) then snd = snd[1] end
			if istable(snd) then snd = snd[1] end
			if isstring(snd) then lp:EmitSound(snd, 75, s == P.shot and 62 or 100, 0.9, CHAN_STATIC) end
			P.flash = { s.from, RealTime() }
		end
	end
	if P.flash and RealTime() - P.flash[2] < 0.07 then
		render.SetMaterial(shell)
		render.DrawSprite(P.flash[1], 11, 11, Color(255, 214, 150))
	end
	if seg.name == "bullet" and P.bullet then
		local at, dir = P.bullet[1], P.bullet[2]
		render.SetMaterial(trail)
		render.DrawBeam(at - dir * min(at:Distance(P.shot.from), 90), at, 2.2, 0, 1, Color(210, 210, 210, 70))
		if not IsValid(P.slug) then
			P.slug = ClientsideModel("models/Items/AR2_Grenade.mdl", RENDERGROUP_OTHER)
			if IsValid(P.slug) then P.slug:SetNoDraw(true) P.slug:SetModelScale(0.24, 0) P.slug:SetMaterial("models/shiny") dolls.slug = { ent = P.slug, parts = {} } end
		end
		if IsValid(P.slug) then
			local an = dir:Angle()
			an:RotateAroundAxis(an:Forward(), RealTime() * 900 % 360)
			P.slug:SetPos(at) P.slug:SetAngles(an)
			P.slug:SetupBones()
			render.SetColorModulation(0.72, 0.44, 0.2)
			P.slug:DrawModel()
			render.SetColorModulation(1, 1, 1)
		end
	end
end)

-- the real ones are not in this picture (homigrad/sh_utility.lua asks)
function KC.Hides() return KC.play ~= nil and not KC.play.drawing end

hook.Add("ShouldDrawLocalPlayer", "hg_killcam", function() if KC.play then return false end end)